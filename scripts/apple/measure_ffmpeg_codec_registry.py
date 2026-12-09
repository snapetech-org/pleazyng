#!/usr/bin/env python3
"""Measure codec-root reachability with exact vendor ARM64 objects and Mach-O LLD.

This is NOT a runtime registry builder. Apple's original registry machine code
contains the value 719. The measurement proxy keeps all 719 array slots and
aliases excluded encoder references to an already-retained encoder. Enumeration
therefore contains duplicates. Never ship the proxy or either linked component.

Both links keep all 174 public av*/avpriv* roots and allow unresolved external
symbols. All-retained object reconstruction must be byte-identical; the proxy
must keep every original section byte, every decoder root, and the reviewed
encoder roots. This measures linked reachability, not codec execution, an iOS
application, or an App Store download. Output must be a new scratch directory
outside the checkout. No SDK headers, ABI declarations, or code are fabricated.
"""

from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import re
import struct
import subprocess
import sys
import zipfile
import zlib


ROOT = Path(__file__).resolve().parents[2]
DEFAULT_LOCK = ROOT / 'scripts/apple/ffmpeg-codec-registry.lock.json'
ALIAS = '_ff_mjpeg_encoder'
PUBLIC_ROOTS = 174
ORIGINAL_RECORDS = 719
ZERO_FILL = {1, 12, 18}
SCOPE = (
    'NONRUNTIME ARM64 Mach-O codec-root reachability proxy; unresolved external '
    'symbols and duplicate registry entries. Not a source-built registry, an '
    'iOS runtime qualification, an app size, or an App Store download.'
)


def require(condition: bool, message: str) -> None:
    if not condition:
        raise ValueError(message)


def digest(raw: bytes) -> str:
    return hashlib.sha256(raw).hexdigest()


def file_digest(path: Path) -> str:
    value = hashlib.sha256()
    with path.open('rb') as source:
        for block in iter(lambda: source.read(1024 * 1024), b''):
            value.update(block)
    return value.hexdigest()


def fields(layout: str, raw: bytes, offset: int) -> tuple:
    size = struct.calcsize(layout)
    require(0 <= offset <= len(raw) and size <= len(raw) - offset, 'Native record extends beyond input')
    return struct.unpack_from(layout, raw, offset)


def macho(raw: bytes) -> dict:
    magic, cpu, subtype, kind, count, command_bytes, flags, _ = fields('<8I', raw, 0)
    require((magic, cpu, subtype) == (0xfeedfacf, 0x100000c, 0), 'Expected a little-endian arm64 Mach-O')
    require(kind in (1, 6) and count <= 4096, 'Expected an object or linked component')
    require(32 + command_bytes <= len(raw), 'Invalid load-command range')
    result = {'kind': kind, 'flags': flags, 'sections': [], 'symbols': [], 'commands': {}}
    at = 32
    for _ in range(count):
        command, size = fields('<II', raw, at)
        require(size >= 8 and at + size <= 32 + command_bytes, 'Invalid load command')
        require(command not in result['commands'] or command == 0x19, 'Repeated singleton load command')
        result['commands'][command] = at
        if command == 0x19:
            section_count, = fields('<I', raw, at + 64)
            require(72 + 80 * section_count <= size, 'Section headers exceed the segment')
            for index in range(section_count):
                section, segment, address, length, offset, align, reloc, nreloc, section_flags, *_ = fields(
                    '<16s16sQQIIIIIIII', raw, at + 72 + 80 * index)
                stored = 0 if section_flags & 255 in ZERO_FILL else length
                require(offset + stored <= len(raw) and reloc + 8 * nreloc <= len(raw), 'Invalid section range')
                result['sections'].append({
                    'name': segment.rstrip(b'\0').decode() + ',' + section.rstrip(b'\0').decode(),
                    'address': address, 'size': length, 'offset': offset, 'file_bytes': stored,
                    'reloc': reloc, 'nreloc': nreloc, 'flags': section_flags,
                })
        at += size
    require(at == 32 + command_bytes and 2 in result['commands'], 'Missing or malformed Mach-O symbol table')
    symoff, nsyms, stroff, strsize = fields('<4I', raw, result['commands'][2] + 8)
    require(symoff + 16 * nsyms <= len(raw) and stroff + strsize <= len(raw), 'Invalid symbol table range')
    for index in range(nsyms):
        name, symbol_kind, section, desc, value = fields('<IBBHQ', raw, symoff + 16 * index)
        require(name < strsize, 'Invalid symbol name offset')
        end = raw.find(b'\0', stroff + name, stroff + strsize)
        require(end >= 0, 'Unterminated symbol name')
        result['symbols'].append({
            'name': raw[stroff + name:end].decode(), 'kind': symbol_kind,
            'section': section, 'desc': desc, 'value': value,
        })
    return result


def thin_archive(raw: bytes) -> bytes:
    if raw[:4] == b'\xca\xfe\xba\xbe':
        count, = fields('>I', raw, 4)
        require(count == 1, 'Expected the reviewed single-arm64 device framework')
        cpu, subtype, offset, size, _ = fields('>5I', raw, 8)
        require((cpu, subtype) == (0x100000c, 0) and offset + size <= len(raw), 'Invalid arm64 archive slice')
        raw = raw[offset:offset + size]
    require(raw.startswith(b'!<arch>\n'), 'Expected a normal static archive')
    return raw


def archive_members(raw: bytes):
    require(raw.startswith(b'!<arch>\n'), 'Expected a thin normal archive')
    at = 8
    while at < len(raw):
        header = raw[at:at + 60]
        require(len(header) == 60 and header[58:] == b'`\n', 'Invalid archive member header')
        name, size = header[:16].decode().strip(), int(header[48:58])
        data = raw[at + 60:at + 60 + size]
        require(len(data) == size, 'Truncated archive member')
        if name.startswith('#1/'):
            name_length = int(name[3:])
            require(name_length <= size, 'Invalid extended archive member name')
            name, data = data[:name_length].rstrip(b'\0').decode(), data[name_length:]
        at += 60 + size + size % 2
        if data[:4] == b'\xcf\xfa\xed\xfe':
            yield name, data, macho(data)
        else:
            require(name.startswith('__.SYMDEF'), 'Unreviewed archive member format')
    require(at == len(raw), 'Archive has a trailing partial member')


def defined(symbol: dict) -> bool:
    return not symbol['kind'] & 0xe0 and bool(symbol['kind'] & 0x0e or symbol['value'])


def registry_table(raw: bytes) -> list[str]:
    parsed = macho(raw)
    section = parsed['sections'][1]
    require(section['name'] == '__DATA,__const', 'Unexpected registry data section')
    require(section['size'] == (ORIGINAL_RECORDS + 1) * 8 and section['nreloc'] == ORIGINAL_RECORDS,
            'Unexpected registry table shape')
    require(raw[section['offset']:section['offset'] + section['size']] == b'\0' * section['size'],
            'Registry pointer contents are not the reviewed zero-addend references')
    values = {}
    for index in range(section['nreloc']):
        address, word = fields('<II', raw, section['reloc'] + index * 8)
        require(word >> 28 == 0 and (word >> 25) & 3 == 3 and (word >> 27) & 1 == 1
                and not (word >> 24) & 1, 'Unexpected registry pointer relocation')
        symbol = word & 0xffffff
        require(symbol < len(parsed['symbols']) and address % 8 == 0 and address not in values,
                'Invalid registry pointer target')
        values[address] = parsed['symbols'][symbol]['name']
    require(sorted(values) == list(range(0, ORIGINAL_RECORDS * 8, 8)), 'Registry pointer slots are not contiguous')
    return [values[index] for index in sorted(values)]


def rewrite_root_references(raw: bytes, excluded: set[str]) -> bytes:
    """Only a reachability proxy: aliases removed roots, never compacts the array."""
    original = macho(raw)
    require(original['kind'] == 1 and len(original['sections']) == 4, 'Unreviewed registry object layout')
    symbols = original['symbols']
    names = [symbol['name'] for symbol in symbols]
    require(len(names) == len(set(names)) and ALIAS in names and ALIAS not in excluded,
            'Ambiguous symbols or removed alias target')
    require(excluded.issubset(names), 'Unknown excluded registry symbol')
    require(all(symbol['kind'] == 1 and symbol['section'] == 0 and symbol['value'] == 0
                for symbol in symbols if symbol['name'] in excluded), 'Excluded symbol is not an undefined reference')
    kept = [index for index, symbol in enumerate(symbols) if symbol['name'] not in excluded]
    remap = {old: new for new, old in enumerate(kept)}
    alias = names.index(ALIAS)
    result = bytearray(raw)
    symbol_command = original['commands'][2]
    require(11 in original['commands'], 'Missing dynamic symbol ranges')
    dynamic_command = original['commands'][11]
    symoff, nsyms, stroff, _ = fields('<4I', raw, symbol_command + 8)
    require(nsyms == len(symbols) and symoff + 16 * nsyms == stroff, 'Unreviewed symbol/string table layout')
    ranges = fields('<6I', raw, dynamic_command + 8)
    require(ranges == (0, 5, 5, 5, 10, 720), 'Unreviewed local/external/undefined symbol ranges')
    require(kept[:10] == list(range(10)), 'Defined symbols changed')
    records = b''.join(raw[symoff + index * 16:symoff + (index + 1) * 16] for index in kept)
    result[symoff:stroff] = records + b'\0' * (stroff - symoff - len(records))
    struct.pack_into('<I', result, symbol_command + 12, len(kept))
    struct.pack_into('<I', result, dynamic_command + 28, 720 - len(excluded))
    replacements = 0
    for section in original['sections']:
        for index in range(section['nreloc']):
            offset = section['reloc'] + index * 8
            address, word = fields('<II', raw, offset)
            require(not address & 0x80000000, 'Scattered relocations are not supported')
            if word & (1 << 27):
                symbol = word & 0xffffff
                require(symbol < len(names), 'Invalid external relocation index')
                replacement = symbol
                if names[symbol] in excluded:
                    require(section['name'] == '__DATA,__const', 'Excluded encoder has a non-table reference')
                    require(word >> 28 == 0 and (word >> 25) & 3 == 3 and not (word >> 24) & 1,
                            'Unexpected excluded encoder relocation type')
                    replacement = alias
                    replacements += 1
                require(replacement in remap, 'Removed symbol remains referenced')
                struct.pack_into('<I', result, offset + 4, (word & ~0xffffff) | remap[replacement])
    require(replacements == len(excluded), 'Excluded roots do not each have exactly one table reference')
    rewritten = macho(result)
    require(len(rewritten['symbols']) == len(symbols) - len(excluded), 'Rewritten symbol count mismatch')
    require(not excluded.intersection(symbol['name'] for symbol in rewritten['symbols']),
            'An excluded undefined symbol remains in the proxy')
    for section in original['sections']:
        start, end = section['offset'], section['offset'] + section['size']
        require(raw[start:end] == result[start:end], 'Registry machine code or section contents changed')
    require(len(raw) == len(result), 'Proxy object size changed')
    return bytes(result)


def link_component(linker: str, output: Path, mode: str, registry: Path, archive: Path,
                   public_roots: list[str], registry_apis: set[str], decoders: set[str], encoders: set[str],
                   original_encoder_metadata: set[str]) -> dict:
    image, mapping, log = output / (mode + '.dylib'), output / (mode + '.map'), output / (mode + '.log')
    command = [linker, '-dylib', '-arch', 'arm64', '-platform_version', 'ios', '14.0', '27.1',
               '-undefined', 'dynamic_lookup', '-dead_strip', '-no_uuid', '-no_adhoc_codesign',
               '-install_name', '@rpath/NONRUNTIME-codec-component-probe.dylib',
               '-exported_symbols_list', str(output / 'public-api-roots.txt')]
    for symbol in public_roots:
        command += ['-u', symbol]
    command += ['-map', str(mapping), '-why_load', '-o', str(image), str(registry), str(archive)]
    (output / (mode + '-command.json')).write_text(json.dumps(command, indent=2) + '\n')
    with log.open('wb') as stream:
        completed = subprocess.run(command, stdout=stream, stderr=subprocess.STDOUT)
    require(completed.returncode == 0, f'Component link failed; inspect {log}')
    raw = image.read_bytes()
    parsed = macho(raw)
    names = {symbol['name'] for symbol in parsed['symbols'] if defined(symbol)}
    require(set(public_roots).issubset(names), 'A public API root was removed')
    require(decoders.issubset(names), 'A decoder metadata root was removed')
    require(encoders.issubset(names), 'A retained encoder metadata root was removed')
    # A suffix is not a metadata type: e.g. ff_init_range_encoder is a helper
    # function. Compare only the exact metadata symbols from the verified
    # original registry, including every excluded codec root.
    linked_encoder_names = names.intersection(original_encoder_metadata)
    require(linked_encoder_names == encoders, 'Unexpected encoder metadata roots in the linked component')
    map_text, log_text = mapping.read_text(), log.read_text()
    require('libavcodec-verified-arm64.a(allcodecs.o)' not in map_text + log_text,
            'Vendor archive registry unexpectedly loaded')
    require(re.search(r'^\[\s*1\] ' + re.escape(str(registry)) + '$', map_text, re.M) is not None,
            'Explicit registry is not the first linked input object')
    live = map_text.split('# Dead Stripped Symbols:')[0]
    origins = {}
    for name in sorted(registry_apis):
        match = re.search(r'^0x[0-9A-Fa-f]+\s+0x[0-9A-Fa-f]+\s+\[\s*(\d+)\]\s+' + re.escape(name) + '$', live, re.M)
        require(match is not None and int(match[1]) == 1, 'Registry API did not come from the explicit object: ' + name)
        origins[name] = int(match[1])
    compressed = zlib.compressobj(level=6, wbits=-15)
    return {
        'file_bytes': len(raw), 'observed_deflate6_bytes': len(compressed.compress(raw)) + len(compressed.flush()),
        'sha256': digest(raw), 'public_api_roots_retained': len(public_roots),
        'decoder_metadata_symbols_retained': len(decoders), 'encoder_metadata_symbols_retained': len(encoders),
        'undefined_symbols': sum(symbol['kind'] == 1 and symbol['value'] == 0 for symbol in parsed['symbols']),
        'registry_api_object_origins': origins, 'vendor_registry_archive_member_absent': True,
        'sections': {section['name']: {'file_bytes': section['file_bytes'], 'vm_bytes': section['size']}
                     for section in parsed['sections']},
        'link_map_sha256': file_digest(mapping), 'link_log_sha256': file_digest(log),
    }


def measure(args: argparse.Namespace) -> dict:
    output = args.output.resolve()
    require(output != ROOT and ROOT not in output.parents, 'Output must be outside the app checkout')
    require(not output.exists(), 'Output must be a new scratch directory')
    lock = json.loads(args.lock.read_text())
    artifact = lock['artifacts']['Libavcodec']
    require(file_digest(args.artifact) == artifact['sha256'], 'Libavcodec XCFramework archive checksum mismatch')
    with zipfile.ZipFile(args.artifact) as bundle:
        require(bundle.namelist().count(artifact['device_path']) == 1, 'Device framework path is missing or repeated')
        device = bundle.read(artifact['device_path'])
    require(digest(device) == artifact['device_sha256'], 'Device framework checksum mismatch')
    archive = thin_archive(device)
    require(digest(archive) == artifact['thin_sha256'], 'Thin arm64 archive checksum mismatch')
    records = lock['registry']['records']
    original_names = [record['symbol'] for record in records]
    retained_names = lock['registry']['retained_symbols']
    require(len(original_names) == ORIGINAL_RECORDS and len(set(original_names)) == ORIGINAL_RECORDS,
            'Unexpected original registry inventory')
    require(len(retained_names) == len(set(retained_names)) and set(retained_names).issubset(original_names),
            'Invalid retained registry inventory')
    decoders = {record['symbol'] for record in records if record['is_decoder']}
    encoders = set(original_names) - decoders
    retained = set(retained_names)
    retained_encoders = retained - decoders
    require(all(name.endswith('_decoder') for name in decoders) and all(name.endswith('_encoder') for name in encoders),
            'Unreviewed encoder/decoder symbol naming')
    require(len(decoders) == lock['profile']['decoder_count'] == 530 and decoders.issubset(retained),
            'The proxy must retain every reviewed decoder')
    require(len(retained_encoders) == lock['profile']['encoder_count'] == 8 and ALIAS in retained_encoders,
            'Unexpected retained encoder inventory')
    require([name for name in original_names if name in retained] == retained_names, 'Retained registry order changed')
    eligible_ids = set(lock['profile']['retained_encoder_ids'].values())
    require([record['symbol'] for record in records if record['is_decoder'] or record['codec_id'] in eligible_ids] == retained_names,
            'Retained symbols disagree with the reviewed codec-ID policy')
    objects, public_roots, registry = 0, set(), None
    for name, raw, parsed in archive_members(archive):
        objects += 1
        public_roots.update(symbol['name'] for symbol in parsed['symbols']
                            if defined(symbol) and symbol['kind'] & 1 and symbol['name'].startswith('_av'))
        if name == 'allcodecs.o':
            require(registry is None, 'Repeated vendor registry object')
            registry = raw
    require(registry is not None and digest(registry) == artifact['registry_object_sha256'], 'Registry object checksum mismatch')
    require(objects == 1505 and len(public_roots) == PUBLIC_ROOTS, 'Archive public API/object inventory changed')
    require(registry_table(registry) == original_names, 'Manifest registry order differs from actual pointer relocations')
    registry_apis = set(lock['registry']['public_symbols'])
    require(len(registry_apis) == 5 and registry_apis.issubset(public_roots), 'Unexpected registry API roots')
    text_section = macho(registry)['sections'][0]
    baked_offsets = {4: 0xf10b3d3f, 68: 0xf10b3d3f, 152: 0xf10b3d3f, 256: 0xf10b3ebf, 376: 0xf10b3ebf}
    require(text_section['name'] == '__TEXT,__text', 'Unexpected registry code section')
    for offset, instruction in baked_offsets.items():
        require(fields('<I', registry, text_section['offset'] + offset)[0] == instruction,
                'Reviewed compiler-baked 719 comparison changed')
    full = rewrite_root_references(registry, set())
    require(full == registry, 'All-retained registry transformation is not byte-identical')
    excluded = set(original_names) - retained
    require(len(excluded) == 181, 'Unexpected excluded encoder count')
    proxy = rewrite_root_references(registry, excluded)
    require(registry_table(proxy) == [ALIAS if name in excluded else name for name in original_names],
            'Proxy reference substitution differs from the reviewed roots')
    require(set(registry_table(proxy)) == retained, 'Proxy reachability differs from retained roots')
    output.mkdir(parents=True, exist_ok=False)
    (output / 'DO_NOT_SHIP.txt').write_text(SCOPE + '\n\nThe proxy has 719 entries, including 181 duplicate MJPEG pointers.\n')
    archive_path = output / 'libavcodec-verified-arm64.a'
    archive_path.write_bytes(archive)
    full_path, proxy_path = output / 'vendor-registry-roundtrip.o', output / 'NONRUNTIME-registry-root-proxy.o'
    full_path.write_bytes(full)
    proxy_path.write_bytes(proxy)
    public_roots = sorted(public_roots)
    root_file = output / 'public-api-roots.txt'
    root_file.write_text('\n'.join(public_roots) + '\n')
    baseline = link_component(args.linker, output, 'vendor-full-component', full_path, archive_path,
                              public_roots, registry_apis, decoders, encoders, encoders)
    candidate = link_component(args.linker, output, 'NONRUNTIME-root-reachability-proxy', proxy_path, archive_path,
                               public_roots, registry_apis, decoders, retained_encoders, encoders)
    return {
        'schema_version': 1, 'scope': SCOPE,
        'linker_version': subprocess.check_output([args.linker, '--version'], text=True).strip(),
        'lock_sha256': file_digest(args.lock), 'artifact': artifact,
        'archive_object_members': objects, 'public_api_root_count': len(public_roots),
        'public_api_roots_sha256': file_digest(root_file),
        'registry_original_sha256': digest(registry), 'all_retained_roundtrip_sha256': digest(full),
        'nonruntime_proxy_sha256': digest(proxy), 'all_retained_roundtrip_byte_identical': True,
        'all_original_section_contents_byte_identical': True, 'baked_registry_length_unchanged': ORIGINAL_RECORDS,
        'proxy_duplicate_entries': len(excluded), 'proxy_alias_target': ALIAS,
        'removed_encoder_undefined_symbols': len(excluded), 'decoder_count': len(decoders),
        'retained_encoder_symbols': [name for name in retained_names if name in retained_encoders],
        'baseline': baseline, 'nonruntime_root_proxy': candidate,
        'file_bytes_difference': baseline['file_bytes'] - candidate['file_bytes'],
        'observed_deflate6_bytes_difference': baseline['observed_deflate6_bytes'] - candidate['observed_deflate6_bytes'],
        'qualification': {'native_arm64_linked_reachability': True, 'source_built_registry': False,
                          'codec_execution': False, 'apple_runtime': False, 'app_store_download': False},
    }


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--artifact', required=True, type=Path, help='Exact pinned Libavcodec XCFramework ZIP')
    parser.add_argument('--lock', type=Path, default=DEFAULT_LOCK)
    parser.add_argument('--linker', default='ld64.lld', help='LLVM Mach-O linker; no SDK is needed for this nonruntime proxy')
    parser.add_argument('--output', required=True, type=Path, help='New scratch directory outside the checkout')
    args = parser.parse_args(argv)
    try:
        result = measure(args)
        (args.output / 'measurement.json').write_text(json.dumps(result, indent=2) + '\n')
        print(json.dumps({'scope': SCOPE, 'file_bytes_difference': result['file_bytes_difference'],
                          'observed_deflate6_bytes_difference': result['observed_deflate6_bytes_difference']}, indent=2))
        return 0
    except (OSError, ValueError, KeyError, struct.error, zipfile.BadZipFile, subprocess.CalledProcessError) as error:
        print(f'FFmpeg NONRUNTIME reachability measurement failed: {error}', file=sys.stderr)
        return 1


if __name__ == '__main__':
    raise SystemExit(main())
