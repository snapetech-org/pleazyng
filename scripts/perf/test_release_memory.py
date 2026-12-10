from argparse import Namespace
import hashlib
import json
from pathlib import Path
import subprocess
import tempfile
import unittest
import zipfile

from release_memory import PACKAGE, collect, parse_meminfo, processes, summarize


class ReleaseMemoryTests(unittest.TestCase):
    def test_explicit_kib_counters_and_legacy_total_are_not_interchanged(self):
        values = parse_meminfo(' TOTAL PSS: 100 TOTAL RSS: 240 TOTAL SWAP PSS: 2')
        self.assertEqual(values, {'pss_bytes': 102400, 'rss_bytes': 245760, 'swap_pss_bytes': 2048})
        self.assertEqual(parse_meminfo(' TOTAL 80 20 5 0')['pss_bytes'], 81920)
        self.assertIsNone(parse_meminfo(' TOTAL 80 20 5 0')['rss_bytes'])
        self.assertIsNone(parse_meminfo('No process found')['pss_bytes'])

    def test_only_the_exact_package_and_its_worker_processes_are_counted(self):
        values = processes(f'PID NAME\n9 {PACKAGE}\n10 {PACKAGE}:worker\n11 {PACKAGE}.other\n12 android')
        self.assertEqual([entry['pid'] for entry in values], [9, 10])

    def test_process_absence_and_partial_samples_are_never_counted_as_zero(self):
        values = [{'state': 'measured', 'total_pss_bytes': n} for n in range(1, 11)]
        values += [{'state': 'process_absent'}, {'state': 'partial', 'total_pss_bytes': None}]
        result = summarize(values)
        self.assertEqual(result['sample_p90_total_pss_bytes'], 9)
        self.assertEqual(result['incomplete_or_absent_samples'], 2)
        self.assertIsNone(result['settled_median_total_pss_bytes'])
        self.assertEqual(result['production_p90_compliance'], 'not_measured')
        self.assertIsNone(summarize([])['peak_total_pss_bytes'])

    def test_collection_binds_the_installed_release_and_keeps_worker_pss(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            apk = root / 'release.apk'
            with zipfile.ZipFile(apk, 'w') as archive:
                archive.writestr('lib/arm64-v8a/libapp.so', b'fixture AOT')
            apk_hash = hashlib.sha256(apk.read_bytes()).hexdigest()
            args = Namespace(apk=apk, serial='fixture-device', source_sha='a' * 40,
                             channel='firetv', backend='mpv', device_kind='physical',
                             scenario='hide-resume', seconds=2, interval=1, output=root / 'memory.json')
            tick = [0.0]
            calls = []
            def execute(command, **kwargs):
                calls.append(command)
                tail = command[3:]
                if tail[:3] == ['shell', 'pm', 'path']:
                    value = 'package:/data/app/test/base.apk'
                elif tail[:2] == ['shell', 'sha256sum']:
                    value = apk_hash + ' /data/app/test/base.apk'
                elif tail[:3] == ['shell', 'dumpsys', 'package']:
                    value = 'flags=[ HAS_CODE ]\nversionName=3.0.57'
                elif tail[:3] == ['shell', 'getprop', 'ro.kernel.qemu']:
                    value = '0'
                elif tail[:2] == ['shell', 'cat']:
                    value = 'MemTotal: 2000000 kB'
                elif tail[:2] == ['shell', 'ps']:
                    value = f'PID NAME\n9 {PACKAGE}\n10 {PACKAGE}:worker'
                elif tail[:3] == ['shell', 'dumpsys', 'meminfo']:
                    value = 'TOTAL PSS: 100 TOTAL RSS: 150'
                else:
                    value = 'fixture'
                return subprocess.CompletedProcess(command, 0, value, '')
            def sleep(seconds):
                tick[0] += seconds
            result = collect(args, execute=execute, clock=lambda: tick[0], sleep=sleep)
            self.assertEqual(result['apk_sha256'], apk_hash)
            self.assertEqual(result['summary']['peak_total_pss_bytes'], 204800)
            self.assertEqual(result['summary']['measured_samples'], 2)
            self.assertEqual(json.loads(args.output.read_text())['status'], 'recorded')
            self.assertFalse(any('install' in command or 'am' in command for command in calls))

    def test_a_different_installed_artifact_cannot_receive_a_release_measurement(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            apk = root / 'release.apk'
            with zipfile.ZipFile(apk, 'w') as archive:
                archive.writestr('lib/arm64-v8a/libapp.so', b'fixture AOT')
            args = Namespace(apk=apk, serial='fixture-device', output=root / 'memory.json')
            def execute(command, **kwargs):
                value = ('package:/data/app/test/base.apk' if 'path' in command
                         else '0' * 64 + ' /data/app/test/base.apk')
                return subprocess.CompletedProcess(command, 0, value, '')
            with self.assertRaisesRegex(ValueError, 'differs'):
                collect(args, execute=execute)
            self.assertFalse(args.output.exists())


if __name__ == '__main__':
    unittest.main()
