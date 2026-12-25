"""Exercise the complete FFI boundary, source pins and device-only pod hook."""
import hashlib
import json
import os
from pathlib import Path
import plistlib
import shutil
import struct
import subprocess
import tempfile
import unittest
from unittest.mock import patch

import whisper_ios_exports as whisper
import qualify_whisper_exports as qualification


ROOT = Path(__file__).resolve().parents[2]


def uleb(value):
    out = bytearray()
    while True:
        byte, value = value & 127, value >> 7
        out.append(byte | (128 if value else 0))
        if not value:
            return bytes(out)


def fixture(names=(), imports=(), *, image=whisper.RUNTIME, platform=2, minimum=0x0f0500, cpu=0x100000c):
    names = sorted(names)
    length = 0
    for _ in range(8):
        head = b'\0' + bytes([len(names)])
        for index, name in enumerate(names):
            head += name.encode() + b'\0' + uleb(length + index * 4)
        if length == len(head):
            break
        length = len(head)
    else:
        raise AssertionError('Fixture export trie did not converge')
    trie = head + b'\x02\0\0\0' * len(names)
    symbols, strings = b'', b'\0'
    for name in imports:
        symbols += struct.pack('<IBBHQ', len(strings), 1, 0, 0x100, 0)
        strings += name.encode() + b'\0'

    def dylib(command, name):
        text = name.encode() + b'\0'
        size = (24 + len(text) + 7) & ~7
        return struct.pack('<6I', command, size, 24, 0, 0, 0) + text.ljust(size - 24, b'\0')

    linkedit = trie + symbols + strings
    commands = [
        struct.pack('<II16sQQQQiiII', 0x19, 152, b'__TEXT', 4096, 4096, 0, 2048, 5, 5, 1, 0)
        + struct.pack('<16s16sQQ8I', b'__text', b'__TEXT', 5120, 4, 1024, 2, 0, 0, 0x80000400, 0, 0, 0),
        struct.pack('<II16sQQQQiiII', 0x19, 72, b'__LINKEDIT', 8192, 4096, 2048, len(linkedit), 1, 1, 0, 0),
        dylib(0xd, f'@rpath/{image}.framework/{image}'),
        struct.pack('<4I', 0x80000033, 16, 2048, len(trie)),
        struct.pack('<6I', 2, 24, 2048 + len(trie), len(imports), 2048 + len(trie) + len(symbols), len(strings)),
        struct.pack('<6I', 0x32, 24, platform, minimum, minimum, 0),
    ]
    if imports:
        commands.append(dylib(0xc, f'@rpath/{whisper.RUNTIME}.framework/{whisper.RUNTIME}'))
    packed = b''.join(commands)
    header = struct.pack('<8I', 0xfeedfacf, cpu, 0, 6, len(commands), len(packed), 0, 0)
    assert len(header + packed) < 1024
    return (header + packed).ljust(1024, b'\0') + b'code' + bytes(1020) + linkedit


class WhisperExportTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.directory = Path(self.temporary.name)
        self.lock = whisper.read_policy(ROOT)
        self.binary = self.directory / whisper.RUNTIME

    def test_host_qualification_download_is_bounded_and_hash_verified(self):
        content = b'fixture input'
        target = self.directory / 'download.bin'
        response = unittest.mock.MagicMock()
        response.__enter__.return_value.read.return_value = content
        with patch.object(qualification.urllib.request, 'urlopen', return_value=response) as open_url:
            qualification.download('https://example.invalid/pinned', target,
                                   hashlib.sha256(content).hexdigest())
        self.assertEqual(target.read_bytes(), content)
        self.assertEqual(open_url.call_args.kwargs['timeout'], 60)
        self.assertEqual(response.__enter__.return_value.read.call_args.args, (qualification.MAX_DOWNLOAD_BYTES + 1,))

    def test_host_qualification_download_rejects_oversized_response_before_writing(self):
        target = self.directory / 'oversized.bin'
        response = unittest.mock.MagicMock()
        response.__enter__.return_value.read.return_value = b'abc'
        with patch.object(qualification, 'MAX_DOWNLOAD_BYTES', 2), \
                patch.object(qualification.urllib.request, 'urlopen', return_value=response), \
                self.assertRaisesRegex(ValueError, 'bounded input size'):
            qualification.download('https://example.invalid/pinned', target, '0' * 64)
        self.assertFalse(target.exists())

    def test_exact_complete_bridge_and_identity_exports_are_accepted(self):
        self.binary.write_bytes(fixture(self.lock['exports']))
        result = whisper.verify_binary(ROOT, self.binary, self.lock)
        self.assertTrue(result['verified'])
        self.assertEqual(len(result['exports']), 35)
        self.assertEqual(len([name for name in result['exports'] if name.startswith('_fw_')]), 31)

    def test_private_export_and_missing_bridge_api_are_both_rejected(self):
        for names in (self.lock['exports'] + ['_ggml_opt_fit'], self.lock['exports'][:-1]):
            with self.subTest(names=len(names)):
                self.binary.write_bytes(fixture(names))
                with self.assertRaisesRegex(ValueError, 'complete bridge'):
                    whisper.verify_binary(ROOT, self.binary, self.lock)

    def test_ordinal_bound_consumers_must_use_the_bridge(self):
        self.binary.write_bytes(fixture(self.lock['exports']))
        consumer = self.directory / 'Consumer'
        consumer.write_bytes(fixture(imports=['_fw_create'], image='Consumer'))
        result = whisper.verify_binary(ROOT, self.binary, self.lock, [consumer])
        self.assertEqual(result['linked_whisper_imports'], ['_fw_create'])
        consumer.write_bytes(fixture(imports=['_whisper_full'], image='Consumer'))
        with self.assertRaisesRegex(ValueError, 'private Whisper implementation'):
            whisper.verify_binary(ROOT, self.binary, self.lock, [consumer])

    def test_device_architecture_platform_and_support_floor_are_preserved(self):
        for options in ({'cpu': 0x1000007}, {'platform': 7}, {'minimum': 0x100000}):
            with self.subTest(options=options):
                self.binary.write_bytes(fixture(self.lock['exports'], **options))
                with self.assertRaises(ValueError):
                    whisper.verify_binary(ROOT, self.binary, self.lock)

    def test_final_bundle_inspects_the_executable_named_by_metadata(self):
        app = self.directory / 'Player.app'
        framework = app / 'Frameworks' / f'{whisper.RUNTIME}.framework'
        framework.mkdir(parents=True)
        (framework / 'Info.plist').write_bytes(plistlib.dumps({'CFBundleExecutable': whisper.RUNTIME}))
        (framework / whisper.RUNTIME).write_bytes(fixture(self.lock['exports']))
        (app / 'Info.plist').write_bytes(plistlib.dumps({'CFBundleExecutable': 'Player'}))
        (app / 'Player').write_bytes(fixture(image='Player', imports=['_fw_version']))
        self.assertEqual(whisper.verify_bundle(ROOT, app, self.lock)['checked_consumer_slices'], 1)
        (app / 'Player').write_bytes(fixture(image='Player', imports=['_ggml_backend_init_best']))
        with self.assertRaisesRegex(ValueError, 'private Whisper implementation'):
            whisper.verify_bundle(ROOT, app, self.lock)

    def test_non_release_or_non_device_builds_do_not_require_narrowed_outputs(self):
        for environment in ({}, {'CONFIGURATION': 'Debug', 'PLATFORM_NAME': 'iphoneos'},
                            {'CONFIGURATION': 'Profile', 'PLATFORM_NAME': 'iphoneos'},
                            {'CONFIGURATION': 'Release', 'PLATFORM_NAME': 'iphonesimulator'}):
            with self.subTest(environment=environment):
                self.assertFalse(whisper.verify_xcode(self.directory, self.lock, environment)['verified'])

    def source_fixture(self):
        source, package = self.directory / 'source', self.directory / 'package'
        source.mkdir()
        (source / 'lib').mkdir()
        (source / 'pubspec.lock').write_text(
            '  flutter_whisper_ggml:\n    description:\n      sha256: ' + self.lock['package']['pub_archive_sha256']
            + '\n    version: "0.0.2"\n')
        for relative in self.lock['package']['files']:
            path = package / relative
            path.parent.mkdir(parents=True, exist_ok=True)
            if path.name == 'flutter_whisper_bridge.h':
                path.write_text('\n'.join('FW_EXPORT void ' + name[1:] + '(void);'
                                          for name in self.lock['exports'] if name.startswith('_fw_')))
            else:
                path.write_text('pinned source\n')
        for relative in self.lock['package']['trees']:
            directory = package / relative
            directory.mkdir(parents=True, exist_ok=True)
            (directory / 'source.txt').write_text('upstream\n')
        lock = json.loads(json.dumps(self.lock))
        lock['package']['files'] = {p: whisper.sha256(package / p) for p in lock['package']['files']}
        lock['package']['trees'] = {p: whisper.tree_hash(package, p) for p in lock['package']['trees']}
        policy = source / 'scripts/apple' / whisper.LOCK_NAME
        policy.parent.mkdir(parents=True)
        policy.write_text(json.dumps(lock))
        return source, package, lock

    def test_pinned_native_and_ffi_source_trees_are_checked_without_mutation(self):
        source, package, lock = self.source_fixture()
        self.assertEqual(whisper.validate_inputs(source, lock, package)['package_version'], '0.0.2')
        for relative in ('ios', 'whisper/v1.9.2', 'lib'):
            path = package / relative / 'source.txt'
            path.write_text('changed\n')
            with self.assertRaisesRegex(ValueError, 'source tree changed'):
                whisper.validate_inputs(source, lock, package)
            path.write_text('upstream\n')
        header = package / 'windows/include/flutter_whisper/flutter_whisper_bridge.h'
        header.write_text(header.read_text() + '// changed ABI\n')
        with self.assertRaisesRegex(ValueError, 'Pinned Whisper input changed'):
            whisper.validate_inputs(source, lock, package)

    def test_new_dynamic_private_consumer_is_rejected_but_unrelated_text_is_allowed(self):
        source, package, lock = self.source_fixture()
        app = source / 'lib/example.dart'
        app.write_text("const directory = 'whisper_cpp'; const label = 'New subtitle label';")
        whisper.validate_inputs(source, lock, package)
        app.write_text("library.lookupFunction<Type, Type>('whisper_full');")
        with self.assertRaisesRegex(ValueError, 'direct Whisper implementation consumer'):
            whisper.validate_inputs(source, lock, package)
        app.unlink()
        native = source / 'native/example.c'
        native.parent.mkdir()
        native.write_text('#include <ggml.h>\n')
        with self.assertRaisesRegex(ValueError, 'native Whisper implementation consumer'):
            whisper.validate_inputs(source, lock, package)

    def test_changed_package_pin_or_symbol_source_link_settings_fail(self):
        source, package, lock = self.source_fixture()
        (source / 'pubspec.lock').write_text((source / 'pubspec.lock').read_text().replace('0.0.2', '0.0.3'))
        with self.assertRaisesRegex(ValueError, 'archive pin changed'):
            whisper.validate_inputs(source, lock, package)
        with patch.object(whisper, 'validate_inputs', return_value={'package_root': str(package)}):
            with self.assertRaisesRegex(ValueError, 'source-link settings'):
                whisper.verify_xcode(source, lock, {'CONFIGURATION': 'Release', 'PLATFORM_NAME': 'iphoneos'})

    def test_pods_hook_scopes_settings_and_keeps_a_single_linked_binary_guard(self):
        ruby = shutil.which('ruby')
        if ruby is None:
            self.skipTest('Ruby is required for the CocoaPods hook contract')
        result = subprocess.run([ruby, str(ROOT / 'scripts/apple/test_whisper_ios_pods.rb'), str(ROOT)],
                                text=True, capture_output=True, check=False)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(json.loads(result.stdout), {'release_device_only': True, 'guard_phases': 1})


if __name__ == '__main__':
    unittest.main()
