#!/usr/bin/env python3
"""Exercise the source, consumer, Mach-O and FFCodec ABI preservation guards."""
import copy
from pathlib import Path
import shutil
import struct
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_ffmpeg_codec_registry as build


def object_fixture(sections, symbols, *, cpu=0x100000C, target=2, minimum=14 << 16, flags=0x2000):
    """Synthetic parser fixture only; never compiled or used as an app object."""
    segment_size = 72 + 80 * len(sections)
    command_size = segment_size + 24 + 24
    data_at = 32 + command_size
    contents, section_headers = bytearray(), []
    for name, segment, address, data, relocations in sections:
        offset = data_at + len(contents)
        contents.extend(data)
        reloc_at = data_at + len(contents)
        for relocation in relocations:
            contents.extend(struct.pack('<iI', *relocation))
        section_headers.append(struct.pack('<16s16sQQIIIIIIII', name.encode(), segment.encode(),
                                           address, len(data), offset, 3, reloc_at,
                                           len(relocations), 0, 0, 0, 0))
    symbol_at = data_at + len(contents)
    strings = bytearray(b'\0')
    symbol_data = bytearray()
    for name, kind, section, desc, address in symbols:
        symbol_data.extend(struct.pack('<IBBHQ', len(strings), kind, section, desc, address))
        strings.extend(name.encode() + b'\0')
    segment = struct.pack('<II16sQQQQiiII', 0x19, segment_size, b'', 0, 0, 0, 0,
                          7, 7, len(sections), 0) + b''.join(section_headers)
    version = struct.pack('<6I', 0x32, 24, target, minimum, 27 << 16, 0)
    table = struct.pack('<6I', 2, 24, symbol_at, len(symbols),
                        symbol_at + len(symbol_data), len(strings))
    header = struct.pack('<8I', 0xFEEDFACF, cpu, 0, 1, 3, command_size, flags, 0)
    return header + segment + version + table + contents + symbol_data + strings


def registry_fixture(lock, *, references=None, APIs=None, table_data=None, relocation_changes=None, **kwargs):
    references = list(lock['registry']['retained_symbols'] if references is None else references)
    APIs = list(lock['registry']['public_symbols'] if APIs is None else APIs)
    symbols = [('_codec_list', 0x0E, 2, 0, 0x100)]
    symbols += [(name, 0x0F, 1, 0, 4 * i) for i, name in enumerate(APIs)]
    symbols += [(name, 1, 0, 0, 0) for name in references + ['_strcmp']]
    relocations = [(i * 8, (1 << 27) | (3 << 25) | (1 + len(APIs) + i))
                   for i in range(len(references))]
    if relocation_changes:
        relocation_changes(relocations)
    data = bytes((len(references) + 1) * 8) if table_data is None else table_data
    return object_fixture([('__text', '__TEXT', 0, b'\xc0\x03\x5f\xd6' * len(APIs), []),
                           ('__const', '__DATA', 0x100, data, relocations)], symbols, **kwargs)


def abi_fixture(*, values=None, bitfields=build.ABI_FLAGS, extra=False):
    values = build.ABI_VALUES if values is None else values
    layout = bytearray(176)
    struct.pack_into('<II', layout, 56, bitfields, 0x12345678)
    data = struct.pack('<8Q', *values) + layout
    symbols = [('_pleazyng_ffmpeg_abi', 0x0F, 1, 0, 0),
               ('_pleazyng_ffmpeg_layout', 0x0F, 1, 0, 64)]
    if extra:
        symbols.append(('_unexpected_helper', 1, 0, 0, 0))
    return object_fixture([('__const', '__TEXT', 0, data, [])], symbols)


class CodecRegistryBuildTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.lock = build.load_lock()

    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)

    def test_checked_in_profile_preserves_every_decoder_and_reviewed_encoder_order(self):
        rows = self.lock['registry']['records']
        retained = self.lock['registry']['retained_symbols']
        decoders = [row['symbol'] for row in rows if row['is_decoder']]
        kept_decoders = [symbol for symbol in retained if symbol in set(decoders)]
        self.assertEqual(len(rows), 719)
        self.assertEqual(len(decoders), 530)
        self.assertEqual(len(retained), 538)
        self.assertEqual(kept_decoders, decoders)
        self.assertEqual({row['name'] for row in rows if not row['is_decoder'] and row['symbol'] in retained},
                         {'mjpeg', 'png', 'ac3', 'ac3_fixed', 'eac3', 'libjxl', 'libjxl_anim', 'av1_vulkan'})
        generated = build.generated_registry(self.lock)
        self.assertEqual(generated.count('    &ff_'), 538)
        self.assertTrue(generated.endswith('    NULL };\n'))

    def test_pinned_source_edits_fail_before_any_build(self):
        for relative in [build.LOCK, *self.lock['sources']]:
            target = self.root / relative
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(build.ROOT / relative, target)
        with patch.object(build, 'validate_consumers'):
            build.load_lock(self.root)
            source = self.root / build.SOURCE / 'allcodecs.c'
            source.write_text(source.read_text() + '\n/* changed source */\n')
            with self.assertRaisesRegex(ValueError, 'Pinned FFmpeg source changed'):
                build.load_lock(self.root)

    def consumer(self):
        path = self.root / 'ios/Runner/Player.swift'
        path.parent.mkdir(parents=True)
        path.write_text('class Player {\n  func initialize() {\n    mpv_initialize(ctx)\n  }\n  // UI text\n}\n')
        region = {'path': 'ios/Runner/Player.swift', 'start_line': '  func initialize() {', 'end_line': '  }'}
        region['sha256'] = build.digest(build.source_region(path.read_text(), region['start_line'], region['end_line']))
        lock = {'consumer_files': {}, 'consumer_regions': [region],
                'consumer_api_inventory': build.api_inventory(self.root)}
        return path, lock

    def test_unrelated_ui_text_does_not_change_consumer_contract(self):
        path, lock = self.consumer()
        path.write_text(path.read_text().replace('// UI text', '// A new localized UI label'))
        build.validate_consumers(self.root, lock)

    def test_changed_preinit_option_or_new_encoder_api_route_requires_review(self):
        path, lock = self.consumer()
        original = path.read_text()
        path.write_text(original.replace('    mpv_initialize', '    setProperty("o", "file.mp4")\n    mpv_initialize'))
        with self.assertRaisesRegex(ValueError, 'init/command consumer'):
            build.validate_consumers(self.root, lock)
        path.write_text(original)
        extra = self.root / 'lib/new_encoder.dart'
        extra.parent.mkdir()
        extra.write_text("final symbol = 'avcodec_find_encoder';\n")
        with self.assertRaisesRegex(ValueError, 'encoder/init API route'):
            build.validate_consumers(self.root, lock)

    def test_device_release_activation_and_inactive_cleanup_are_narrow(self):
        active = {'CONFIGURATION': 'Release', 'PLATFORM_NAME': 'iphoneos', 'ARCHS': 'arm64'}
        self.assertTrue(build.active(active))
        for changed in ({'CONFIGURATION': 'Debug'}, {'CONFIGURATION': 'Profile'},
                        {'PLATFORM_NAME': 'iphonesimulator'}, {'ARCHS': 'arm64 x86_64'}, {'ARCHS': 'arm64e'}):
            self.assertFalse(build.active(dict(active, **changed)))
        directory = self.root / 'DerivedFiles'
        output = directory / build.OUTPUT
        output.mkdir(parents=True)
        (output / 'allcodecs.o').write_bytes(b'stale')
        (output / 'unrelated').write_text('preserve')
        with patch.object(build, 'run', side_effect=AssertionError('Inactive build must not compile')):
            result = build.prepare(self.root, {'DERIVED_FILE_DIR': str(directory)})
        self.assertEqual(result['status'], 'inactive')
        self.assertFalse((output / 'allcodecs.o').exists())
        self.assertEqual((output / 'unrelated').read_text(), 'preserve')

    def test_derived_output_validation_precedes_writes_and_does_not_follow_task_symlinks(self):
        for value in ('', 'relative/DerivedFiles', '/', '/tmp'):
            with self.subTest(value=value), self.assertRaisesRegex(ValueError, 'absolute Xcode task output'):
                build.prepare(self.root, {'DERIVED_FILE_DIR': value})
        with self.assertRaisesRegex(ValueError, 'absolute Xcode task output'):
            build.prepare(self.root, {})
        output = self.root / build.OUTPUT
        elsewhere = self.root / 'elsewhere'
        elsewhere.mkdir()
        (elsewhere / 'allcodecs.o').write_bytes(b'preserve')
        output.symlink_to(elsewhere, target_is_directory=True)
        with self.assertRaisesRegex(ValueError, 'linked registry output'):
            build.prepare(self.root, {'DERIVED_FILE_DIR': str(self.root)})
        self.assertEqual((elsewhere / 'allcodecs.o').read_bytes(), b'preserve')

    def test_active_build_requires_actual_xcode_host(self):
        environment = {'DERIVED_FILE_DIR': str(self.root), 'CONFIGURATION': 'Release',
                       'PLATFORM_NAME': 'iphoneos', 'ARCHS': 'arm64'}
        with patch.object(build.platform, 'system', return_value='Linux'), self.assertRaisesRegex(ValueError, 'actual Xcode SDK'):
            build.prepare(self.root, environment)

    def test_source_packages_discovery_supports_both_existing_build_flows_and_rejects_ambiguity(self):
        packages = self.root / 'derived/SourcePackages'
        (packages / 'artifacts/mpv-build').mkdir(parents=True)
        self.assertEqual(build.source_packages(self.root, {'BUILD_DIR': str(self.root / 'derived/Build/Products')}), packages)
        self.assertEqual(build.source_packages(self.root, {'APPLE_DERIVED_DATA_PATH': str(packages.parent)}), packages)
        self.assertEqual(build.source_packages(self.root, {'APPLE_SOURCE_PACKAGES_DIR': str(packages),
                                                         'CLONED_SOURCE_PACKAGES_DIR_PATH': str(packages)}), packages)
        with self.assertRaisesRegex(ValueError, 'roots disagree'):
            build.source_packages(self.root, {'APPLE_SOURCE_PACKAGES_DIR': str(packages)}, self.root / 'other')
        (self.root / 'build/ios/SourcePackages/artifacts/mpv-build').mkdir(parents=True)
        with self.assertRaisesRegex(ValueError, 'ambiguous'):
            build.source_packages(self.root, {'APPLE_DERIVED_DATA_PATH': str(packages.parent)})

    def test_flat_header_manifest_rejects_nested_or_linked_includes(self):
        headers = self.root / 'Headers'
        headers.mkdir()
        (headers / 'codec.h').write_text('reviewed public header')
        expected = {'codec.h': build.digest(b'reviewed public header')}
        self.assertEqual(build.header_manifest(headers), expected)
        nested = headers / 'nested'
        nested.mkdir()
        with self.assertRaisesRegex(ValueError, 'regular input'):
            build.header_manifest(headers)
        nested.rmdir()
        linked = headers / 'linked.h'
        linked.symlink_to(headers / 'codec.h')
        with self.assertRaisesRegex(ValueError, 'regular input'):
            build.header_manifest(headers)
        linked.unlink()
        alias = self.root / 'linked-Headers'
        alias.symlink_to(headers, target_is_directory=True)
        with self.assertRaisesRegex(ValueError, 'regular flat'):
            build.header_manifest(alias)

    def test_staging_rechecks_headers_and_copies_only_pinned_sources(self):
        lock = copy.deepcopy(self.lock)
        frameworks = {}
        for name in ('codec', 'util'):
            framework = self.root / ('Libav' + name)
            (framework / 'Headers').mkdir(parents=True)
            content = ('reviewed ' + name).encode()
            (framework / 'Headers/public.h').write_bytes(content)
            lock['headers']['libav' + name] = {'public.h': build.digest(content)}
            frameworks['Libav' + name] = framework
        include = build.stage_sources(build.ROOT, frameworks, lock, self.root / 'candidate')
        self.assertEqual((include / 'libavcodec/codec_list.c').read_text(), build.generated_registry(lock))
        self.assertEqual(build.digest((include / 'libavcodec/codec_internal.h').read_bytes()),
                         lock['sources'][build.SOURCE + '/codec_internal.h'])
        (frameworks['Libavutil'] / 'Headers/extra.h').write_text('unreviewed')
        with self.assertRaisesRegex(ValueError, 'headers changed before staging'):
            build.stage_sources(build.ROOT, frameworks, lock, self.root / 'bad')

    def test_artifact_pins_bind_selected_revision_manifest_device_archives_and_headers(self):
        lock = copy.deepcopy(self.lock)
        source = self.root / 'SourcePackages'
        manifest = source / 'checkouts/mpv-build/Package.swift'
        manifest.parent.mkdir(parents=True)
        manifest.write_bytes(b'reviewed package manifest')
        lock['package_manifest_sha256'] = build.digest(manifest.read_bytes())
        binaries = {}
        for name, spec in lock['artifacts'].items():
            binary = source / 'artifacts/mpv-build' / name / spec['device_path']
            binary.parent.mkdir(parents=True)
            binary.write_bytes(('reviewed device archive ' + name).encode())
            spec['device_sha256'] = build.digest(binary.read_bytes())
            binaries[name] = binary
            if name.lower() in lock['headers']:
                headers = binary.parent / 'Headers'
                headers.mkdir()
                (headers / 'public.h').write_bytes(b'reviewed public header')
                lock['headers'][name.lower()] = build.header_manifest(headers)
        with patch.object(build.packages, 'package_revision', return_value=lock['mpv_build_revision']):
            self.assertEqual(set(build.validate_artifacts(source, self.root, lock)), set(binaries))
            manifest.write_bytes(b'changed package manifest')
            with self.assertRaisesRegex(ValueError, 'package manifest changed'):
                build.validate_artifacts(source, self.root, lock)
            manifest.write_bytes(b'reviewed package manifest')
            binary = binaries['Libavcodec']
            original = binary.read_bytes()
            binary.write_bytes(b'changed archive')
            with self.assertRaisesRegex(ValueError, 'actual Libavcodec device archive'):
                build.validate_artifacts(source, self.root, lock)
            binary.write_bytes(original)
            (binary.parent / 'Headers/public.h').write_bytes(b'changed public header')
            with self.assertRaisesRegex(ValueError, 'public headers changed'):
                build.validate_artifacts(source, self.root, lock)
        with patch.object(build.packages, 'package_revision', return_value='unreviewed revision'):
            with self.assertRaisesRegex(ValueError, 'package revision'):
                build.validate_artifacts(source, self.root, lock)

    def test_object_contract_accepts_exact_api_order_and_null_termination(self):
        result = build.verify_object(registry_fixture(self.lock), self.lock)
        self.assertEqual(result['registry_count'], 538)
        self.assertEqual(result['deployment_target'], '14.0')
        self.assertEqual(len(result['public_symbols']), 5)

    def test_object_contract_rejects_architecture_platform_floor_and_lto_changes(self):
        for changed in ({'cpu': 0x1000007}, {'target': 7}, {'minimum': 15 << 16}, {'flags': 0}):
            with self.subTest(changed=changed), self.assertRaises(ValueError):
                build.verify_object(registry_fixture(self.lock, **changed), self.lock)
        for bad in (b'BC\xc0\xde' + bytes(40), registry_fixture(self.lock)[:-50]):
            with self.assertRaises(ValueError):
                build.verify_object(bad, self.lock)

    def test_object_contract_rejects_removed_decoders_extra_encoders_and_changed_priority(self):
        symbols = self.lock['registry']['retained_symbols']
        removed = next(row['symbol'] for row in self.lock['registry']['records'] if row['symbol'] not in symbols)
        for bad in (symbols[1:], [*symbols, removed], list(reversed(symbols))):
            with self.subTest(shape=len(bad)), self.assertRaises(ValueError):
                build.verify_object(registry_fixture(self.lock, references=bad), self.lock)

    def test_object_contract_rejects_changed_api_relocations_or_null_addend(self):
        with self.assertRaisesRegex(ValueError, 'five C APIs'):
            build.verify_object(registry_fixture(self.lock, APIs=self.lock['registry']['public_symbols'][:-1]), self.lock)
        with self.assertRaisesRegex(ValueError, 'Repeated codec pointer'):
            build.verify_object(registry_fixture(self.lock, relocation_changes=lambda rows: rows.__setitem__(1, rows[0])), self.lock)
        with self.assertRaisesRegex(ValueError, 'Unexpected codec pointer relocation'):
            build.verify_object(registry_fixture(self.lock, relocation_changes=lambda rows: rows.__setitem__(0, (0, 0))), self.lock)
        data = bytearray((538 + 1) * 8)
        data[-1] = 1
        with self.assertRaisesRegex(ValueError, 'null terminator'):
            build.verify_object(registry_fixture(self.lock, table_data=data), self.lock)

    def test_compiled_abi_contract_checks_sizes_offsets_decoder_and_callback_bitfields(self):
        contract = build.verify_abi(abi_fixture())
        self.assertEqual(contract['layout_values'], [8, 56, 176, 0, 20, 24, 60, 96])
        for index in range(8):
            values = list(build.ABI_VALUES)
            values[index] += 8
            with self.subTest(offset=index), self.assertRaisesRegex(ValueError, 'structure ABI'):
                build.verify_abi(abi_fixture(values=values))
        for bit in (24, 29, 30, 31):
            with self.subTest(bit=bit), self.assertRaisesRegex(ValueError, 'bitfields'):
                build.verify_abi(abi_fixture(bitfields=build.ABI_FLAGS ^ (1 << bit)))
        with self.assertRaisesRegex(ValueError, 'unexpected dependencies'):
            build.verify_abi(abi_fixture(extra=True))


if __name__ == '__main__':
    unittest.main()
