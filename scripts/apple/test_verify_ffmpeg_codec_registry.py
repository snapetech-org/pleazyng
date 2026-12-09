"""Exercise final linked bytes and the Xcode link-provider contract."""
import copy
import hashlib
import json
import os
from pathlib import Path
import plistlib
import re
import struct
import subprocess
import sys
import tempfile
import unittest

from verify_ffmpeg_codec_registry import (
    APIS, LOCK, RegistryError, inspect_registry, load_profile, verify_bundle, verify_link_map,
)


ROOT = Path(__file__).resolve().parents[2]
BASE = 0x100000000


def row(name, decoder, codec_id, callback=None):
    return {'symbol': '_ff_' + name + ('_decoder' if decoder else '_encoder'),
            'name': name, 'long_name': name + ' description', 'media_type': 1,
            'codec_id': codec_id, 'capabilities': 2, 'is_decoder': decoder,
            'callback_type': (0 if decoder else 3) if callback is None else callback}


RECORDS = [row('unused', False, 99), row('decoder_a', True, 1),
           row('ac3', False, 86019), row('decoder_b', True, 2)]
EXPECTED = RECORDS[1:]


def fixture(records=RECORDS, order=None, *, classic=False, pointer_format=6, duplicate=False):
    """A real arm64 executable layout, with either dyld rebase representation."""
    order = list(range(1, len(records))) if order is None else order
    strings, positions = bytearray(), {}
    for record in records:
        for value in (record['name'], record['long_name']):
            if value is not None and value not in positions:
                positions[value] = BASE + 0x1000 + len(strings)
                strings.extend(value.encode() + b'\0')
    align = lambda value: (value + 4095) // 4096 * 4096
    text_size = align(0x1000 + len(strings))
    table = text_size + 176 * len(records)
    table_size = 8 * (len(order) + 1)
    data_size = align(176 * len(records) + table_size * (2 if duplicate else 1))
    link_offset = text_size + data_size
    raw, pointers = bytearray(link_offset), {}
    raw[0x800:0x900] = b'\xc0\x03\x5f\xd6' * 64
    raw[0x1000:0x1000 + len(strings)] = strings
    for index, record in enumerate(records):
        offset = text_size + 176 * index
        pointers[offset] = positions[record['name']]
        if record['long_name'] is not None:
            pointers[offset + 8] = positions[record['long_name']]
        pointers[offset + 96] = BASE + 0x800
        struct.pack_into('<III', raw, offset + 16, record['media_type'], record['codec_id'], record['capabilities'])
        struct.pack_into('<I', raw, offset + 56,
                         (int(record['is_decoder']) << 24) | (record['callback_type'] << 29))
    for copy_index in range(2 if duplicate else 1):
        for index, record_index in enumerate(order):
            pointers[table + copy_index * table_size + index * 8] = BASE + text_size + 176 * record_index

    def uleb(value):
        result = bytearray()
        while value >= 128:
            result.append((value & 127) | 128)
            value >>= 7
        result.append(value)
        return result

    if classic:
        fixups = bytearray(b'\x11')
        for offset, target in sorted(pointers.items()):
            struct.pack_into('<Q', raw, offset, target)
            fixups.extend(b'\x22' + uleb(offset - text_size) + b'\x51')
        fixups.append(0)
        command = struct.pack('<12I', 0x80000022, 48, link_offset, len(fixups), *([0] * 8))
    else:
        pages = data_size // 4096
        starts = []
        for page in range(pages):
            addresses = sorted(offset for offset in pointers if text_size + page * 4096 <= offset
                               < text_size + (page + 1) * 4096)
            starts.append(addresses[0] - text_size - page * 4096 if addresses else 0xffff)
            for index, offset in enumerate(addresses):
                value = pointers[offset] - BASE if pointer_format == 6 else pointers[offset]
                if index + 1 < len(addresses):
                    value |= ((addresses[index + 1] - offset) // 4) << 51
                struct.pack_into('<Q', raw, offset, value)
        segment = struct.pack('<IHHQIH', 22 + pages * 2, 4096, pointer_format, text_size, 0, pages)
        fixups = (struct.pack('<7I', 0, 28, 0, 0, 0, 0, 0)
                  + struct.pack('<5I', 4, 0, 0, 20, 0) + segment
                  + struct.pack('<' + 'H' * pages, *starts))
        command = struct.pack('<4I', 0x80000034, 16, link_offset, len(fixups))
    raw.extend(fixups)

    def segment(name, address, length, offset, file_size, protection, sections=()):
        result = struct.pack('<II16sQQQQiiII', 0x19, 72 + len(sections) * 80,
                             name.encode(), address, length, offset, file_size,
                             protection, protection, len(sections), 0)
        for section_name, section_addr, section_size, section_off, flags in sections:
            result += struct.pack('<16s16sQQIIIIIIII', section_name.encode(), name.encode(),
                                  section_addr, section_size, section_off, 3, 0, 0, flags, 0, 0, 0)
        return result

    commands = [segment('__PAGEZERO', 0, BASE, 0, 0, 0),
                segment('__TEXT', BASE, text_size, 0, text_size, 5,
                        [('__text', BASE + 0x800, 0x100, 0x800, 0x80000400),
                         ('__cstring', BASE + 0x1000, len(strings), 0x1000, 2)]),
                segment('__DATA_CONST', BASE + text_size, data_size, text_size, data_size, 3,
                        [('__const', BASE + text_size, data_size, text_size, 0)]),
                segment('__LINKEDIT', BASE + link_offset, len(fixups), link_offset, len(fixups), 1),
                command, struct.pack('<6I', 0x32, 24, 2, 15 << 16, 27 << 16, 0)]
    header = struct.pack('<8I', 0xfeedfacf, 0x100000c, 0, 2, len(commands), sum(map(len, commands)), 0, 0)
    raw[:32 + sum(map(len, commands))] = header + b''.join(commands)
    return bytes(raw), {'table': table, 'structures': text_size, 'link_offset': link_offset}


def link_map(path, object_path, address, count, *, owner=1, vendor=False):
    text = '# Object files:\n[  0] linker synthesized\n[  1] ' + str(object_path) + '\n'
    if vendor:
        text += '[  2] /vendor/Libavcodec.framework/Libavcodec(allcodecs.o)\n'
    text += '# Sections:\n# Symbols:\n# Address\tSize\tFile\tName\n'
    for index, api in enumerate(sorted(APIS)):
        text += f'0x{BASE + 0x800 + index * 4:X}\t0x4\t[ {owner}]\t{api}\n'
    text += f'0x{address:X}\t0x{(count + 1) * 8:X}\t[ 1]\t_codec_list\n'
    text += '# Dead Stripped Symbols:\n'
    path.write_text(text)


class FinalCodecRegistryTests(unittest.TestCase):
    def test_chained_and_classic_final_bytes_agree(self):
        hashes = set()
        for options in ({}, {'pointer_format': 2}, {'classic': True}):
            with self.subTest(options=options):
                raw, locations = fixture(**options)
                image, report = inspect_registry(raw, RECORDS, EXPECTED)
                self.assertEqual(report['registered_count'], 3)
                self.assertEqual(report['decoder_count'], 2)
                self.assertEqual(report['encoder_count'], 1)
                self.assertEqual(report['registry_address'], BASE + locations['table'])
                hashes.add(report['metadata_sha256'])
                self.assertFalse(image.executable(BASE + 0x1000))
        self.assertEqual(len(hashes), 1)

    def test_actual_locked_profile_across_multiple_fixup_pages(self):
        lock, expected, _ = load_profile(ROOT)
        records = lock['registry']['records']
        order = [index for index, row in enumerate(records) if row['symbol'] in lock['registry']['retained_symbols']]
        for classic in (False, True):
            raw, _ = fixture(records, order, classic=classic)
            _, report = inspect_registry(raw, records, expected)
            self.assertEqual((report['decoder_count'], report['encoder_count']), (530, 8))

    def test_missing_extra_reordered_duplicate_or_unterminated_records_fail(self):
        for order in ([1, 2], [0, 1, 2, 3], [3, 2, 1], [1, 2, 2]):
            with self.subTest(order=order), self.assertRaises(RegistryError):
                inspect_registry(fixture(order=order)[0], RECORDS, EXPECTED)
        with self.assertRaisesRegex(RegistryError, 'registry lengths'):
            inspect_registry(fixture(duplicate=True)[0], RECORDS, EXPECTED)
        raw, locations = fixture()
        raw = bytearray(raw)
        struct.pack_into('<Q', raw, locations['table'] + len(EXPECTED) * 8, 1)
        with self.assertRaisesRegex(RegistryError, 'terminator'):
            inspect_registry(bytes(raw), RECORDS, EXPECTED)

    def test_changed_native_metadata_and_callback_are_rejected(self):
        for field, value in (('capabilities', 7), ('long_name', 'different'), ('codec_id', 77)):
            changed = copy.deepcopy(RECORDS)
            changed[1][field] = value
            with self.subTest(field=field), self.assertRaises(RegistryError):
                inspect_registry(fixture(changed)[0], RECORDS, EXPECTED)
        raw, locations = fixture(classic=True)
        raw = bytearray(raw)
        struct.pack_into('<Q', raw, locations['structures'] + 176 + 96, BASE + 0x1000)
        with self.assertRaises(RegistryError):
            inspect_registry(bytes(raw), RECORDS, EXPECTED)

    def test_bad_pointer_forms_and_bounds_fail_closed(self):
        with self.assertRaisesRegex(RegistryError, 'Unsupported chained'):
            inspect_registry(fixture(pointer_format=7)[0], RECORDS, EXPECTED)
        raw, locations = fixture()
        raw = bytearray(raw)
        struct.pack_into('<H', raw, locations['link_offset'] + 28 + 20 + 22, 4092)
        with self.assertRaisesRegex(RegistryError, 'crosses its page'):
            inspect_registry(bytes(raw), RECORDS, EXPECTED)
        with self.assertRaises(RegistryError):
            inspect_registry(fixture()[0][:-8], RECORDS, EXPECTED)

    def test_map_requires_exact_object_all_five_live_apis_and_matching_table(self):
        raw, _ = fixture()
        image, registry = inspect_registry(raw, RECORDS, EXPECTED)
        with tempfile.TemporaryDirectory() as temporary:
            directory = Path(temporary)
            obj = directory / 'allcodecs.o'
            obj.write_bytes(b'prepared object')
            mapping = directory / 'map.txt'
            link_map(mapping, obj, registry['registry_address'], 3)
            self.assertEqual(verify_link_map(mapping, obj, image, registry)['verified_api_count'], 5)
            for options in ({'owner': 2}, {'vendor': True}):
                link_map(mapping, obj, registry['registry_address'], 3, **options)
                with self.subTest(options=options), self.assertRaises(RegistryError):
                    verify_link_map(mapping, obj, image, registry)
            link_map(mapping, obj, registry['registry_address'] + 8, 3)
            with self.assertRaisesRegex(RegistryError, 'table verified'):
                verify_link_map(mapping, obj, image, registry)

    def test_map_accepts_symlink_directory_spelling_but_not_another_object(self):
        image, registry = inspect_registry(fixture()[0], RECORDS, EXPECTED)
        with tempfile.TemporaryDirectory() as temporary:
            directory = Path(temporary)
            real = directory / 'real'
            real.mkdir()
            obj = real / 'allcodecs.o'
            obj.write_bytes(b'prepared object')
            alias = directory / 'alias'
            alias.symlink_to(real, target_is_directory=True)
            mapping = directory / 'map.txt'
            link_map(mapping, alias / obj.name, registry['registry_address'], 3)
            self.assertEqual(verify_link_map(mapping, obj, image, registry)['registry_object_index'], 1)
            other = directory / 'allcodecs.o'
            other.write_bytes(obj.read_bytes())
            link_map(mapping, other, registry['registry_address'], 3)
            with self.assertRaisesRegex(RegistryError, 'select the prepared'):
                verify_link_map(mapping, obj, image, registry)

    def test_selected_lock_must_keep_all_decoders_and_encoder_variants_in_order(self):
        with tempfile.TemporaryDirectory() as temporary:
            source = Path(temporary)
            path = source / LOCK
            path.parent.mkdir(parents=True)
            lock = {'schema_version': 1, 'registry': {'public_symbols': sorted(APIS), 'records': RECORDS,
                    'retained_symbols': [row['symbol'] for row in EXPECTED]},
                    'profile': {'retained_encoder_ids': {'AC3': 86019}, 'decoder_count': 2, 'encoder_count': 1}}
            path.write_text(json.dumps(lock))
            self.assertEqual(len(load_profile(source)[1]), 3)
            app = source / 'App.app'
            app.mkdir()
            (app / 'Info.plist').write_bytes(plistlib.dumps({'CFBundleExecutable': 'App'}))
            (app / 'App').write_bytes(fixture()[0])
            self.assertEqual(verify_bundle(app, source)['registered_count'], 3)
            lock['registry']['retained_symbols'].reverse()
            path.write_text(json.dumps(lock))
            with self.assertRaisesRegex(RegistryError, 'original order'):
                load_profile(source)

    def test_inactive_xcode_contexts_need_no_object_or_lock(self):
        script = ROOT / 'scripts/apple/verify_ffmpeg_codec_registry.py'
        with tempfile.TemporaryDirectory() as temporary:
            for config, platform in (('Debug', 'iphoneos'), ('Profile', 'iphoneos'), ('Release', 'iphonesimulator')):
                environment = {**os.environ, 'CONFIGURATION': config, 'PLATFORM_NAME': platform,
                               'DERIVED_FILE_DIR': temporary}
                result = subprocess.run([sys.executable, str(script), '--xcode-phase', '--source-root', '/absent'],
                                        env=environment, capture_output=True, text=True)
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertFalse(json.loads(result.stdout)['verified'])
                self.assertTrue((Path(temporary) / 'pleazyng-codec-registry/verification.json').is_file())

    def test_xcode_phases_declare_link_dependency_and_device_only_complete_flags(self):
        text = (ROOT / 'ios/Runner.xcodeproj/project.pbxproj').read_text()
        phases = re.search(r'97C146ED1CF9000F007C117D /\* Runner \*/ = \{.*?buildPhases = \((.*?)\);', text, re.S)[1]
        self.assertLess(phases.index('Prepare iOS codec registry'), phases.index('/* Sources */'))
        self.assertLess(phases.index('Thin Binary'), phases.index('Verify linked iOS codec registry'))
        self.assertLess(phases.index('Verify linked iOS codec registry'), phases.index('Optimize iOS release bundle'))
        self.assertIn('outputPaths = ("$(PLEAZYNG_CODEC_PREPARED_OUTPUT)",);', text)
        self.assertIn('inputPaths = ("$(TARGET_BUILD_DIR)/$(EXECUTABLE_PATH)",', text)
        release = re.search(r'97C147071CF9000F007C117D /\* Release \*/ = \{(.*?)\n\t\t\};', text, re.S)[1]
        self.assertIn('PLEAZYNG_CODEC_REGISTRY_LINK_INPUT = "";', release)
        self.assertIn('"PLEAZYNG_CODEC_REGISTRY_LINK_INPUT[sdk=iphoneos*]" = "\\"$(DERIVED_FILE_DIR)/pleazyng-codec-registry/allcodecs.o\\"";', release)
        self.assertIn('OTHER_LDFLAGS = ("$(PLEAZYNG_CODEC_REGISTRY_LINK_INPUT)", "$(inherited)",', release)
        self.assertIn('"LD_GENERATE_MAP_FILE[sdk=iphoneos*]" = YES;', release)
        self.assertEqual(text.count('$(PLEAZYNG_CODEC_REGISTRY_LINK_INPUT)'), 1)


if __name__ == '__main__':
    unittest.main()
