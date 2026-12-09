#!/usr/bin/env python3
"""Verify the actual iOS codec registry, including stripped exported IPA bytes.

The Xcode check additionally proves which object supplied the five registry
functions. The exported-IPA check independently reads the pointer table and
FFCodec metadata; it does not trust an embedded receipt or a source-only list.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import plistlib
import re
import struct
import sys


LOCK = 'scripts/apple/ffmpeg-codec-registry.lock.json'
APIS = {
    '_av_codec_iterate', '_avcodec_find_decoder', '_avcodec_find_decoder_by_name',
    '_avcodec_find_encoder', '_avcodec_find_encoder_by_name',
}
FIELDS = ('name', 'long_name', 'media_type', 'codec_id', 'capabilities',
          'is_decoder', 'callback_type')
MAX_IMAGE = 1024 ** 3
MAX_RECORDS = 2048


class RegistryError(ValueError):
    pass


def require(value, message):
    if not value:
        raise RegistryError(message)


def digest(data):
    return hashlib.sha256(data).hexdigest()


def regular_bytes(path, limit):
    require(not path.is_symlink() and path.is_file(), f'Missing regular file: {path}')
    require(0 < path.stat().st_size <= limit, f'Invalid file size: {path}')
    data = path.read_bytes()
    require(0 < len(data) <= limit, f'File changed while reading: {path}')
    return data


def load_profile(source_root):
    raw = regular_bytes(source_root / LOCK, 2 * 1024 * 1024)
    try:
        lock = json.loads(raw)
        require(lock['schema_version'] == 1, 'Unknown codec registry lock schema')
        registry, profile = lock['registry'], lock['profile']
        require(set(registry['public_symbols']) == APIS
                and len(registry['public_symbols']) == len(APIS), 'Registry API contract changed')
        records, retained = registry['records'], registry['retained_symbols']
        require(isinstance(records, list) and 0 < len(records) <= MAX_RECORDS,
                'Invalid complete codec inventory')
        require(len({row['symbol'] for row in records}) == len(records),
                'Duplicate codec symbols in lock')
        require(len({(row['name'], row['is_decoder']) for row in records}) == len(records),
                'Duplicate codec identities in lock')
        for row in records:
            require(isinstance(row['symbol'], str) and row['symbol'].startswith('_ff_'),
                    'Invalid codec symbol')
            require(isinstance(row['name'], str) and re.fullmatch(r'[A-Za-z0-9_.]+', row['name']),
                    'Invalid codec name')
            require(row['long_name'] is None or isinstance(row['long_name'], str),
                    'Invalid codec description')
            require(type(row['is_decoder']) is bool, 'Invalid codec classification')
            require(all(type(row[key]) is int and 0 <= row[key] < 2 ** 32
                        for key in ('media_type', 'codec_id', 'capabilities', 'callback_type')),
                    'Invalid codec metadata')
            require(row['media_type'] in (0, 1, 3) and row['callback_type'] <= 5
                    and row['is_decoder'] == (row['callback_type'] < 3),
                    'Invalid codec callback classification')
        keep_ids = set(profile['retained_encoder_ids'].values())
        expected = [row for row in records if row['is_decoder'] or row['codec_id'] in keep_ids]
        require(retained == [row['symbol'] for row in expected],
                'Retained registry must preserve every decoder and required encoder in original order')
        require(sum(row['is_decoder'] for row in expected) == profile['decoder_count']
                and sum(not row['is_decoder'] for row in expected) == profile['encoder_count'],
                'Retained codec counts do not match the profile')
        require(profile['decoder_count'] > 0 and profile['encoder_count'] > 0,
                'Empty codec preservation profile')
    except (KeyError, TypeError, AttributeError) as exc:
        raise RegistryError('Malformed codec registry lock') from exc
    return lock, expected, digest(raw)


class Image:
    """Bounded reader for one arm64 Mach-O image and its rebase locations."""

    def __init__(self, raw):
        require(32 <= len(raw) <= MAX_IMAGE, 'Invalid Mach-O size')
        if raw[:4] == b'\xca\xfe\xba\xbe':
            require(struct.unpack_from('>I', raw, 4)[0] == 1, 'Expected one arm64 image')
            cpu, subtype, offset, size, _ = struct.unpack_from('>5I', raw, 8)
            require(cpu == 0x100000c and subtype == 0 and offset >= 28
                    and size >= 32 and offset + size <= len(raw), 'Invalid arm64 fat wrapper')
            raw = raw[offset:offset + size]
        self.raw = raw
        magic, cpu, subtype, self.filetype, count, command_bytes, _, _ = self.unpack('<8I', 0)
        require(magic == 0xfeedfacf and cpu == 0x100000c and subtype == 0,
                'Codec profile requires a little-endian arm64 image')
        require(self.filetype in (2, 6), 'Expected a linked Mach-O image')
        require(count <= 4096 and command_bytes <= len(raw) - 32, 'Invalid Mach-O commands')
        self.segments, self.sections, self.rebases = [], [], {}
        chained = legacy = None
        self.platform = None
        cursor = 32
        for _ in range(count):
            command, size = self.unpack('<II', cursor)
            require(size >= 8 and cursor + size <= 32 + command_bytes, 'Invalid Mach-O command bounds')
            if command == 0x19:
                require(size >= 72, 'Truncated segment command')
                name, address, vm_size, offset, file_size, _, protection, sections, _ = self.unpack(
                    '<16sQQQQiiII', cursor + 8)
                require(size == 72 + 80 * sections and file_size <= vm_size,
                        'Invalid segment layout')
                self.range(offset, file_size)
                segment = {'name': name.rstrip(b'\0').decode('ascii'), 'address': address,
                           'vm_size': vm_size, 'offset': offset, 'size': file_size,
                           'executable': bool(protection & 4)}
                self.segments.append(segment)
                for index in range(sections):
                    section, _, addr, length, off, _, _, _, flags, _, _, _ = self.unpack(
                        '<16s16sQQIIIIIIII', cursor + 72 + 80 * index)
                    require(address <= addr <= address + vm_size and length <= address + vm_size - addr,
                            'Section is outside its segment')
                    if flags & 0xff not in (1, 0xc, 0x12):
                        self.range(off, length)
                        require(offset <= off and off + length <= offset + file_size,
                                'Section file range is outside its segment')
                        self.sections.append({'name': section.rstrip(b'\0').decode('ascii'),
                                              'address': addr, 'size': length, 'offset': off,
                                              'executable': segment['executable'] and bool(flags & 0x80000400)})
            elif command == 0x80000034:
                require(size == 16 and chained is None, 'Invalid chained-fixup command')
                chained = self.unpack('<II', cursor + 8)
            elif command in (0x22, 0x80000022):
                require(size == 48 and legacy is None, 'Invalid dyld-info command')
                legacy = self.unpack('<II', cursor + 8)
            elif command == 0x32:
                require(size >= 24 and self.platform is None, 'Invalid build-version command')
                self.platform = self.unpack('<I', cursor + 8)[0]
            cursor += size
        require(cursor == 32 + command_bytes, 'Mach-O command size mismatch')
        text = [segment for segment in self.segments if segment['name'] == '__TEXT' and segment['size']]
        require(len(text) == 1, 'Expected one file-backed text segment')
        self.base = text[0]['address'] - text[0]['offset']
        for index, segment in enumerate(self.segments):
            if not segment['size']:
                continue
            for prior in self.segments[:index]:
                if prior['size']:
                    require(segment['offset'] + segment['size'] <= prior['offset']
                            or prior['offset'] + prior['size'] <= segment['offset'],
                            'Overlapping file-backed segments')
        if chained:
            self.chained_rebases(*chained)
        elif legacy and legacy[1]:
            self.legacy_rebases(*legacy)
        else:
            raise RegistryError('No supported rebase metadata in the linked image')

    def range(self, offset, size):
        require(0 <= offset <= len(self.raw) and 0 <= size <= len(self.raw) - offset,
                'Mach-O range is outside the image')
        return self.raw[offset:offset + size]

    def unpack(self, layout, offset):
        self.range(offset, struct.calcsize(layout))
        return struct.unpack_from(layout, self.raw, offset)

    def file_offset(self, address, size=1):
        matches = [segment for segment in self.segments
                   if segment['address'] <= address
                   and address + size <= segment['address'] + segment['size']]
        require(len(matches) == 1, 'Pointer is outside file-backed image memory')
        segment = matches[0]
        return segment['offset'] + address - segment['address']

    def address(self, offset):
        matches = [segment for segment in self.segments
                   if segment['offset'] <= offset < segment['offset'] + segment['size']]
        require(len(matches) == 1, 'Offset is outside file-backed image memory')
        segment = matches[0]
        return segment['address'] + offset - segment['offset']

    def executable(self, address):
        return any(section['executable'] and section['address'] <= address
                   < section['address'] + section['size'] for section in self.sections)

    def string(self, address, maximum=4096):
        if not address:
            return None
        offset = self.file_offset(address)
        end = self.raw.find(b'\0', offset, min(offset + maximum, len(self.raw)))
        require(end >= 0, 'Unterminated codec string')
        self.file_offset(address, end - offset + 1)
        try:
            return self.raw[offset:end].decode('utf-8')
        except UnicodeDecodeError as exc:
            raise RegistryError('Invalid codec string encoding') from exc

    def add_rebase(self, offset, target):
        require(offset not in self.rebases, 'Duplicate or cyclic rebase chain')
        require(len(self.rebases) < MAX_IMAGE // 8, 'Excessive rebases')
        self.rebases[offset] = target

    def chained_rebases(self, offset, size):
        self.range(offset, size)
        require(size >= 28, 'Truncated chained-fixup header')
        version, starts, _, _, _, _, _ = self.unpack('<7I', offset)
        require(version == 0 and 28 <= starts <= size - 4, 'Unknown chained-fixup header')
        root, end = offset + starts, offset + size
        count = self.unpack('<I', root)[0]
        require(count <= len(self.segments) and root + 4 + 4 * count <= end,
                'Invalid chained-fixup segment table')
        for index in range(count):
            relative = self.unpack('<I', root + 4 + 4 * index)[0]
            if not relative:
                continue
            start = root + relative
            require(start >= root + 4 + 4 * count and start + 22 <= end,
                    'Invalid chained-fixup segment offset')
            length, page, pointer_format, segment_offset, _, pages = self.unpack('<IHHQIH', start)
            require(page in (4096, 16384) and pointer_format in (2, 6),
                    'Unsupported chained pointer format or page size')
            require(length >= 22 + 2 * pages and start + length <= end,
                    'Truncated chained-fixup page table')
            segment = self.segments[index]
            require(self.base + segment_offset == segment['address'],
                    'Chained-fixup segment address mismatch')
            for page_index in range(pages):
                first = self.unpack('<H', start + 22 + page_index * 2)[0]
                if first == 0xffff:
                    continue
                # Multiple starts are specified by overflow entries after the
                # normal page table. Follow them with the same strict bounds.
                starts_for_page = [first]
                if first & 0x8000:
                    starts_for_page = []
                    overflow = first & 0x7fff
                    while True:
                        require(overflow >= pages and 22 + 2 * (overflow + 1) <= length,
                                'Invalid chained-fixup overflow table')
                        entry = self.unpack('<H', start + 22 + 2 * overflow)[0]
                        starts_for_page.append(entry & 0x7fff)
                        overflow += 1
                        if entry & 0x8000:
                            break
                page_address = self.base + segment_offset + page_index * page
                for first_offset in starts_for_page:
                    location = page_address + first_offset
                    while True:
                        require(page_address <= location and location + 8 <= page_address + page,
                                'Chained pointer crosses its page')
                        file_offset = self.file_offset(location, 8)
                        value = self.unpack('<Q', file_offset)[0]
                        if not value >> 63:
                            low = value & ((1 << 36) - 1)
                            target = (self.base + low if pointer_format == 6 else low)
                            target |= ((value >> 36) & 0xff) << 56
                            self.add_rebase(file_offset, target)
                        step = ((value >> 51) & 0xfff) * 4
                        if not step:
                            break
                        location += step

    def legacy_rebases(self, offset, size):
        stream = self.range(offset, size)
        cursor, segment_index, displacement, kind = 0, None, 0, 0

        def uleb():
            nonlocal cursor
            value = shift = 0
            while True:
                require(cursor < len(stream) and shift < 64, 'Invalid rebase ULEB128')
                byte = stream[cursor]
                cursor += 1
                value |= (byte & 0x7f) << shift
                if not byte & 0x80:
                    return value
                shift += 7

        def perform(count, skip=0):
            nonlocal displacement
            require(kind == 1 and segment_index is not None and count <= MAX_IMAGE // 8,
                    'Unsupported legacy rebase operation')
            segment = self.segments[segment_index]
            for _ in range(count):
                require(displacement + 8 <= segment['size'], 'Legacy rebase exceeds segment')
                at = segment['offset'] + displacement
                self.add_rebase(at, self.unpack('<Q', at)[0])
                displacement += 8 + skip

        while cursor < len(stream):
            operation, immediate = stream[cursor] & 0xf0, stream[cursor] & 0x0f
            cursor += 1
            if operation == 0:
                require(not any(stream[cursor:]), 'Unexpected bytes after rebase terminator')
                break
            if operation == 0x10:
                kind = immediate
            elif operation == 0x20:
                require(immediate < len(self.segments), 'Invalid legacy rebase segment')
                segment_index, displacement = immediate, uleb()
            elif operation == 0x30:
                displacement += uleb()
            elif operation == 0x40:
                displacement += immediate * 8
            elif operation == 0x50:
                perform(immediate)
            elif operation == 0x60:
                perform(uleb())
            elif operation == 0x70:
                skip = uleb()
                perform(1, skip)
            elif operation == 0x80:
                count, skip = uleb(), uleb()
                perform(count, skip)
            else:
                raise RegistryError('Unknown legacy rebase opcode')


def record_key(row):
    return tuple(row[field] for field in FIELDS)


def inspect_registry(raw, records, expected):
    image = Image(raw)
    require(image.filetype == 2 and image.platform == 2, 'Expected an iOS application executable')
    known = {(row['name'], row['is_decoder']): row for row in records}
    names = {row['name'] for row in records}
    structures = {}
    for offset, target in image.rebases.items():
        try:
            name = image.string(target, 128)
            if name not in names:
                continue
            image.range(offset, 176)
            media_type, codec_id, capabilities = image.unpack('<III', offset + 16)
            flags = image.unpack('<I', offset + 56)[0]
            row = {'name': name, 'long_name': image.string(image.rebases.get(offset + 8, 0)),
                   'media_type': media_type, 'codec_id': codec_id, 'capabilities': capabilities,
                   'is_decoder': bool(flags & (1 << 24)), 'callback_type': flags >> 29}
            original = known.get((name, row['is_decoder']))
            if original is None or record_key(row) != record_key(original):
                continue
            callback = image.rebases.get(offset + 96, 0)
            if not callback or not image.executable(callback):
                continue
            address = image.address(offset)
            image.file_offset(address, 176)
            if image.executable(address):
                continue
            structures[address] = row
        except RegistryError:
            continue
    runs, current = [], []
    for offset, target in sorted(image.rebases.items()):
        if target in structures:
            if current and offset != current[-1][0] + 8:
                runs.append(current)
                current = []
            current.append((offset, target))
        elif current:
            runs.append(current)
            current = []
    if current:
        runs.append(current)
    large = [run for run in runs if len(run) >= len(expected)]
    require(len(large) == 1 and len(large[0]) == len(expected),
            f'Expected one complete FFmpeg registry with {len(expected)} entries; '
            f'observed registry lengths: {[len(run) for run in large]}')
    registry = large[0]
    actual = [structures[target] for _, target in registry]
    require([record_key(row) for row in actual] == [record_key(row) for row in expected],
            'Final FFmpeg registry metadata or priority order changed')
    end = registry[-1][0] + 8
    require(end not in image.rebases and image.range(end, 8) == b'\0' * 8,
            'Final FFmpeg registry has no null terminator')
    require(len({target for _, target in registry}) == len(expected), 'Duplicate final codec records')
    return image, {'registry_address': image.address(registry[0][0]),
                   'registered_count': len(actual),
                   'decoder_count': sum(row['is_decoder'] for row in actual),
                   'encoder_count': sum(not row['is_decoder'] for row in actual),
                   'metadata_sha256': digest(json.dumps(actual, sort_keys=True, separators=(',', ':')).encode())}


def verify_link_map(path, object_path, image, registry):
    text = regular_bytes(path, 256 * 1024 * 1024).decode('utf-8')
    objects, symbols = {}, []
    section = None
    for line in text.splitlines():
        if line in ('# Object files:', '# Sections:', '# Symbols:', '# Dead Stripped Symbols:'):
            section = line
            continue
        if line.startswith('#'):
            continue
        if section == '# Object files:':
            match = re.fullmatch(r'\[\s*(\d+)\]\s+(.+)', line)
            if match:
                require(int(match[1]) not in objects, 'Duplicate linker object index')
                objects[int(match[1])] = match[2]
        elif section == '# Symbols:':
            match = re.fullmatch(r'(0x[0-9a-fA-F]+)\s+(0x[0-9a-fA-F]+)\s+\[\s*(\d+)\]\s+(.+)', line)
            if match:
                symbols.append((int(match[1], 16), int(match[2], 16), int(match[3]), match[4]))
    wanted = str(object_path.resolve(strict=True))
    owners = []
    for index, name in objects.items():
        # Link maps may spell /var through its /private/var symlink, or retain
        # another legitimate symlink in DerivedData. Archive member notation
        # is never a candidate for the explicit standalone object.
        if re.search(r'\([^()]+\)$', name):
            continue
        candidate = Path(name)
        if candidate.is_absolute() and candidate.is_file():
            if str(candidate.resolve(strict=True)) == wanted:
                owners.append(index)
    require(len(owners) == 1, 'Link map does not select the prepared codec registry object')
    owner = owners[0]
    require(not any(re.search(r'\([^()]*allcodecs\.o\)$', name) for name in objects.values()),
            'Vendor allcodecs.o was extracted despite the replacement registry')
    for api in APIS:
        definitions = [item for item in symbols if item[3] == api]
        require(len(definitions) == 1 and definitions[0][2] == owner
                and definitions[0][1] > 0 and image.executable(definitions[0][0]),
                f'Link map does not prove the replacement definition of {api}')
    tables = [item for item in symbols if item[3] == '_codec_list']
    require(len(tables) == 1 and tables[0][2] == owner
            and tables[0][0] == registry['registry_address']
            and tables[0][1] == (registry['registered_count'] + 1) * 8,
            'Link map registry does not match the table verified in the executable')
    return {'link_map_sha256': digest(text.encode()), 'registry_object_index': owner,
            'verified_api_count': len(APIS), 'vendor_registry_extracted': False}


def verify_bundle(app, source_root, *, prepared=None):
    lock, expected, lock_hash = load_profile(source_root)
    try:
        info = plistlib.loads(regular_bytes(app / 'Info.plist', 1024 * 1024))
        executable = info['CFBundleExecutable']
    except (KeyError, plistlib.InvalidFileException) as exc:
        raise RegistryError('Invalid application executable metadata') from exc
    require(isinstance(executable, str) and executable not in ('', '.', '..')
            and '/' not in executable and '\\' not in executable, 'Invalid executable name')
    raw = regular_bytes(app / executable, MAX_IMAGE)
    image, registry = inspect_registry(raw, lock['registry']['records'], expected)
    report = {'verified': True, 'lock_sha256': lock_hash, 'image_sha256': digest(raw), **registry}
    if prepared is not None:
        receipt = json.loads(regular_bytes(prepared / 'preparation.json', 2 * 1024 * 1024))
        object_path = prepared / 'allcodecs.o'
        require(receipt.get('status') == 'active' and receipt.get('lock_sha256') == lock_hash,
                'Codec registry preparation receipt does not match the active profile')
        require(receipt.get('object_sha256') == digest(regular_bytes(object_path, 4 * 1024 * 1024)),
                'Prepared codec registry object changed before verification')
        report.update(verify_link_map(prepared / 'Runner-LinkMap-arm64.txt', object_path, image, registry))
    return report


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--source-root', type=Path, default=Path(__file__).resolve().parents[2])
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument('--xcode-phase', action='store_true')
    mode.add_argument('--verify-bundle', type=Path)
    args = parser.parse_args()
    try:
        prepared = None
        if args.xcode_phase:
            if os.environ.get('CONFIGURATION') != 'Release' or os.environ.get('PLATFORM_NAME') != 'iphoneos':
                report = {'verified': False, 'reason': 'Codec profile applies only to Release iOS devices'}
                derived = Path(os.environ.get('DERIVED_FILE_DIR', ''))
                if derived.is_absolute():
                    destination = derived / 'pleazyng-codec-registry/verification.json'
                    destination.parent.mkdir(parents=True, exist_ok=True)
                    destination.write_text(json.dumps(report, indent=2) + '\n')
                print(json.dumps(report))
                return
            require(os.environ.get('ARCHS', '').split() == ['arm64'], 'Codec profile requires only arm64')
            derived = Path(os.environ.get('DERIVED_FILE_DIR', ''))
            require(derived.is_absolute(), 'Missing absolute Xcode derived directory')
            prepared = derived / 'pleazyng-codec-registry'
            target, product = os.environ.get('TARGET_BUILD_DIR'), os.environ.get('FULL_PRODUCT_NAME')
            require(target and product and Path(target).is_absolute()
                    and Path(product).name == product, 'Missing Xcode product location')
            app = Path(target) / product
        else:
            app = args.verify_bundle
        report = verify_bundle(app, args.source_root.resolve(strict=True), prepared=prepared)
        if prepared is not None:
            destination = prepared / 'verification.json'
            temporary = destination.with_suffix('.pending.json')
            temporary.write_text(json.dumps(report, indent=2) + '\n')
            temporary.replace(destination)
        print(json.dumps(report, sort_keys=True))
    except (RegistryError, OSError, ValueError, UnicodeError, struct.error) as exc:
        print(f'iOS FFmpeg registry verification failed: {exc}', file=sys.stderr)
        raise SystemExit(1)


if __name__ == '__main__':
    main()
