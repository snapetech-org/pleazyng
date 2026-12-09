import json
from pathlib import Path
import plistlib
import re
import struct
import tempfile
import unittest

import apple_runtime_abi as abi


def uleb(value):
    result = bytearray()
    while True:
        byte, value = value & 127, value >> 7
        result.append(byte | (128 if value else 0))
        if not value:
            return bytes(result)


def trie(names):
    names = sorted(names)
    size = 0
    for _ in range(4):
        root = b'\0' + bytes([len(names)])
        for index, name in enumerate(names):
            root += name.encode() + b'\0' + uleb(size + index * 4)
        if len(root) == size:
            return root + b'\x02\0\0\0' * len(names)
        size = len(root)
    raise AssertionError('fixture trie offsets did not converge')


def macho(*, names=None, imports=(), image=abi.RUNTIME, cpu=0x0100000c, code=b'code'):
    names = abi.required_exports() if names is None else names
    exported = trie(names)
    strings = b'\0'
    nlist = b''
    for name in imports:
        nlist += struct.pack('<IBBHQ', len(strings), 1, 0, 0x0100, 0)
        strings += name.encode() + b'\0'

    def dylib(command, name):
        payload = name.encode() + b'\0'
        length = (24 + len(payload) + 7) & ~7
        return struct.pack('<6I', command, length, 24, 0, 0, 0) + payload.ljust(length - 24, b'\0')

    linkedit = exported + nlist + strings
    commands = [
        struct.pack('<II16sQQQQiiII', 0x19, 152, b'__TEXT', 4096, 4096, 0, 1024, 5, 5, 1, 0)
        + struct.pack('<16s16sQQ8I', b'__text', b'__TEXT', 4608, len(code), 512, 2, 0, 0, 0x80000400, 0, 0, 0),
        struct.pack('<II16sQQQQiiII', 0x19, 72, b'__LINKEDIT', 8192, 4096, 1024, len(linkedit), 1, 1, 0, 0),
        dylib(0xd, f'@rpath/{image}.framework/{image}'),
        struct.pack('<4I', 0x80000033, 16, 1024, len(exported)),
        struct.pack('<6I', 2, 24, 1024 + len(exported), len(imports),
                    1024 + len(exported) + len(nlist), len(strings)),
    ]
    if imports:
        commands.append(dylib(0xc, f'@rpath/{abi.RUNTIME}.framework/{abi.RUNTIME}'))
    commands = b''.join(commands)
    header = struct.pack('<8I', 0xfeedfacf, cpu, 0, 6, 6 if imports else 5, len(commands), 0, 0)
    assert len(header + commands) <= 512
    return (header + commands).ljust(512, b'\0') + code + b'\0' * (512 - len(code)) + linkedit


class AppleRuntimeABITest(unittest.TestCase):
    def test_real_host_dynamic_lookup_contract_matches_export_list(self):
        found = set()
        for name in ('MpvPlayerCoreBase.swift', 'SystemVideoPlugin.swift'):
            text = (abi.ROOT / 'shared/apple/MpvPlayer' / name).read_text()
            found.update('_' + name for name in re.findall(r'dlsym\(handle, "([^"]+)"\)', text))
        self.assertEqual(found, abi.required_exports())

    def test_release_exports_two_functions_and_accepts_only_matching_consumer_imports(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            runtime, consumer = root / abi.RUNTIME, root / 'Consumer'
            runtime.write_bytes(macho())
            consumer.write_bytes(macho(names=(), imports=abi.required_exports(), image='Consumer'))
            result = abi.verify_runtime(runtime, [consumer], release=True)
            self.assertEqual(result['slices'][0]['exports'], sorted(abi.required_exports()))
            self.assertEqual(result['export_policy'], abi.POLICY)
            consumer.write_bytes(macho(names=(), imports=('_AetherPrivateAPI',), image='Consumer'))
            with self.assertRaisesRegex(ValueError, 'unavailable Apple DV'):
                abi.verify_runtime(runtime, [consumer], release=True)

    def test_private_exports_are_allowed_only_in_debug_and_c_entry_points_are_required(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / abi.RUNTIME
            path.write_bytes(macho(names=abi.required_exports() | {'_UnusedAetherAPI'}))
            abi.verify_runtime(path, [], release=False)
            with self.assertRaisesRegex(ValueError, 'private implementation'):
                abi.verify_runtime(path, [], release=True)
            path.write_bytes(macho(names=('_PlezyNGDVRuntimeVersion',)))
            with self.assertRaisesRegex(ValueError, 'missing a required C'):
                abi.verify_runtime(path, [], release=False)

    def test_checks_each_universal_architecture(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / abi.RUNTIME
            arm = macho()
            intel = macho(cpu=0x01000007)
            header = struct.pack('>II', 0xcafebabe, 2)
            header += struct.pack('>5I', 0x0100000c, 0, 48, len(arm), 0)
            header += struct.pack('>5I', 0x01000007, 0, 48 + len(arm), len(intel), 0)
            path.write_bytes(header + arm + intel)
            result = abi.verify_runtime(path, [], release=True)
            self.assertEqual([item['architecture'] for item in result['slices']], ['arm64', 'x86_64'])

    def test_final_app_verification_rejects_changed_runtime_code(self):
        with tempfile.TemporaryDirectory() as directory:
            app = Path(directory) / 'Pleazyng.app'
            framework = app / 'Frameworks' / f'{abi.RUNTIME}.framework'
            framework.mkdir(parents=True)
            binary = framework / abi.RUNTIME
            binary.write_bytes(macho())
            (app / 'Pleazyng').write_bytes(macho(names=(), image='Pleazyng'))
            (app / 'Info.plist').write_bytes(plistlib.dumps({'CFBundleExecutable': 'Pleazyng'}))
            before = abi.verify_runtime(binary, [], release=True)
            (app / 'PlezyNGDVRuntime.provenance.json').write_text(json.dumps(
                {'schema_version': 2, 'configuration': 'Release', 'linkage': before}))
            abi.verify_app_bundle(app)
            binary.write_bytes(macho(code=b'edit'))
            with self.assertRaisesRegex(ValueError, 'linked-code receipt'):
                abi.verify_app_bundle(app)

    def test_rejects_cyclic_and_truncated_export_tries(self):
        for data in (b'\0\1x\0\0', b'\x80', b'\x05\0', b'\0\1x'):
            with self.subTest(data=data), self.assertRaises(ValueError):
                abi.export_names(data)


if __name__ == '__main__':
    unittest.main()
