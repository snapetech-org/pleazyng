import json
from datetime import datetime, timedelta, timezone
import unittest
from pathlib import Path
import yaml

from runner_pool import PLATFORMS, REPOSITORY, capacity_receipt, plan

NOW = datetime(2026, 12, 10, 12, 0, tzinfo=timezone.utc)


def receipt(**changes):
    return json.dumps({
        'schema_version': 1, 'repository': REPOSITORY, 'observed_at': NOW.isoformat(),
        'admitted_workflows': ['.github/workflows/build.yml', '.github/workflows/ci.yml', '.github/workflows/tizen.yml'],
        'platforms': {key: {'ready': True, 'slots': 1, 'free_disk_gib': 100} for key in PLATFORMS},
        'hosted': {'free_available': True, 'paid_available': False, 'remaining_budget_usd': 0},
        **changes,
    })


class RunnerPoolTests(unittest.TestCase):
    def plan(self, pool='hybrid', raw=None, **context):
        return plan(pool, receipt() if raw is None else raw, now=NOW, **context)

    def test_hybrid_uses_known_hosted_allowance_and_webos_overflow(self):
        result = self.plan()
        self.assertTrue(all(result['routes'][key] == 'public' for key in PLATFORMS))
        self.assertEqual(result['routes']['webos'], 'private')

    def test_hybrid_uses_fresh_compatible_jit_when_hosted_allowance_is_unknown(self):
        value = json.loads(receipt())
        value.pop('hosted')
        result = self.plan(raw=json.dumps(value))
        self.assertFalse(result['hosted_budget_known'])
        self.assertEqual(result['routes']['linux_x64'], 'private')
        self.assertEqual(result['routes']['macos_arm64'], 'private')
        self.assertEqual(result['routes']['linux_arm64'], 'public')
        self.assertEqual(result['routes']['windows_x64'], 'public')
        self.assertEqual(result['routes']['windows_arm64'], 'public')

    def test_hybrid_uses_fresh_compatible_jit_when_hosted_allowance_is_exhausted(self):
        raw = receipt(hosted={
            'free_available': False, 'paid_available': False, 'remaining_budget_usd': 0,
        })
        result = self.plan(raw=raw)
        self.assertEqual(result['routes']['linux_x64'], 'private')
        self.assertEqual(result['routes']['macos_arm64'], 'private')
        self.assertEqual(result['routes']['linux_arm64'], 'unavailable')
        self.assertEqual(result['routes']['windows_x64'], 'unavailable')
        self.assertEqual(result['routes']['windows_arm64'], 'unavailable')

    def test_missing_and_stale_capacity_fall_back_without_assuming_jit(self):
        for raw in ('', '{}', receipt(observed_at=(NOW - timedelta(minutes=4)).isoformat()),
                    receipt(observed_at=(NOW + timedelta(minutes=1)).isoformat())):
            with self.subTest(raw=raw):
                result = self.plan(raw=raw)
                self.assertTrue(all(result['routes'][key] == 'public' for key in PLATFORMS))
                self.assertEqual(result['routes']['webos'], 'unavailable')

    def test_jit_choice_does_not_queue_an_unverified_host(self):
        result = self.plan('private', '')
        self.assertTrue(all(result['routes'][key] == 'unavailable' for key in PLATFORMS))

    def test_each_platform_is_independent(self):
        platforms = json.loads(receipt())['platforms']
        platforms['macos_arm64']['ready'] = False
        result = self.plan(raw=receipt(platforms=platforms))
        self.assertEqual(result['routes']['macos_arm64'], 'public')
        self.assertEqual(result['routes']['linux_x64'], 'public')

    def test_public_preserves_only_the_verified_webos_storage_exception(self):
        result = self.plan('public')
        self.assertTrue(all(result['routes'][key] == 'public' for key in PLATFORMS))
        self.assertEqual(result['routes']['webos'], 'private')
        platforms = json.loads(receipt())['platforms']
        platforms['linux_x64']['free_disk_gib'] = 59.9
        self.assertEqual(self.plan(raw=receipt(platforms=platforms))['routes']['webos'], 'unavailable')

    def test_missing_workflow_admission_cannot_enable_jit(self):
        result = self.plan(raw=receipt(admitted_workflows=['.github/workflows/tizen.yml']))
        self.assertEqual(result['routes']['linux_x64'], 'public')
        self.assertEqual(result['routes']['webos'], 'unavailable')

    def test_known_exhausted_budget_never_selects_paid_hosted(self):
        platforms = {key: {'ready': False, 'slots': 0, 'free_disk_gib': 0} for key in PLATFORMS}
        raw = receipt(platforms=platforms, hosted={'free_available': False, 'paid_available': True, 'remaining_budget_usd': 0})
        self.assertTrue(all(value == 'unavailable' for value in self.plan(raw=raw)['routes'].values()))
        raw = receipt(platforms=platforms, hosted={'free_available': False, 'paid_available': True, 'remaining_budget_usd': 1})
        self.assertTrue(all(self.plan(raw=raw)['routes'][key] == 'public' for key in PLATFORMS))

    def test_untrusted_context_never_routes_to_jit(self):
        for context in ({'event': 'pull_request'}, {'event': 'pull_request_target'},
                        {'repository': 'someone/pleazyng'}, {'ref': 'refs/heads/topic'}, {'ref': 'refs/tags/v3.0.57'}, {'actor': 'someone'}):
            result = self.plan('private', **context)
            self.assertTrue(all(result['routes'][key] == 'public' for key in PLATFORMS))
            self.assertEqual(result['routes']['webos'], 'unavailable')

    def test_malformed_capacity_cannot_smuggle_truthy_values_or_labels(self):
        for entry in ({'ready': 'true', 'slots': 1, 'free_disk_gib': 100},
                      {'ready': True, 'slots': True, 'free_disk_gib': 100},
                      {'ready': True, 'slots': 1, 'free_disk_gib': float('inf')},
                      {'ready': True, 'slots': 1, 'free_disk_gib': 10 ** 1000},
                      {'ready': True, 'slots': -1, 'free_disk_gib': 100}):
            parsed, reason = capacity_receipt(receipt(platforms={'linux_x64': entry}), now=NOW, repository=REPOSITORY)
            self.assertIsNone(parsed)
            self.assertEqual(reason, 'capacity_receipt_invalid')

    def test_explicit_apple_pool_is_honored_independently(self):
        result = self.plan(apple_pool='hosted')
        self.assertEqual(result['routes']['macos_arm64'], 'public')
        self.assertEqual(result['routes']['linux_x64'], 'public')
        self.assertEqual(self.plan('public', apple_pool='private')['routes']['macos_arm64'], 'private')
        self.assertEqual(self.plan('public', '', apple_pool='private')['routes']['macos_arm64'], 'unavailable')
        with self.assertRaises(ValueError):
            self.plan(apple_pool='unknown')

    def test_browser_requires_hosted_capacity_without_relaxing_private_policy(self):
        ci = '.github/workflows/ci.yml'
        value = json.loads(receipt())
        del value['hosted']
        result = self.plan(raw=json.dumps(value), workflow=ci)
        self.assertEqual(result['routes']['linux_x64'], 'private')
        self.assertEqual(result['routes']['reader_browser'], 'public')
        self.assertEqual(self.plan('private', workflow=ci)['routes']['reader_browser'], 'unavailable')
        exhausted = receipt(hosted={'free_available': False, 'paid_available': False})
        self.assertEqual(self.plan(raw=exhausted, workflow=ci)['routes']['reader_browser'], 'unavailable')
        root = Path(__file__).resolve().parents[2]
        reader = yaml.safe_load((root / ci).read_text())['jobs']['reader-browser']
        self.assertEqual(reader['runs-on'], 'ubuntu-24.04')
        self.assertIn("outputs.reader_browser != 'public'", reader['steps'][0]['if'])

    def test_windows_keeps_its_native_hosted_route(self):
        result = self.plan()
        self.assertEqual(result['routes']['windows_x64'], 'public')
        self.assertEqual(result['routes']['windows_arm64'], 'public')
        private = self.plan('private')
        self.assertEqual(private['routes']['windows_x64'], 'unavailable')
        self.assertEqual(private['routes']['windows_arm64'], 'unavailable')
        blocked = self.plan(raw=receipt(hosted={
            'free_available': False, 'paid_available': False, 'remaining_budget_usd': 0,
        }))
        self.assertEqual(blocked['routes']['windows_x64'], 'unavailable')
        self.assertEqual(blocked['routes']['windows_arm64'], 'unavailable')

    def test_workflows_keep_native_architectures_and_fail_closed_on_missing_capacity(self):
        root = Path(__file__).resolve().parents[2]
        for workflow in ('build', 'ci', 'tizen'):
            jobs = yaml.safe_load((root / f'.github/workflows/{workflow}.yml').read_text())['jobs']
            controller = jobs['select-runners']
            self.assertEqual(controller['runs-on'], 'ubuntu-24.04')
            self.assertEqual(controller['permissions'], {'contents': 'read'})
            for jobid, job in jobs.items():
                if jobid == 'select-runners' or 'select-runners' not in str(job):
                    continue
                dependencies = job.get('needs', [])
                dependencies = [dependencies] if isinstance(dependencies, str) else dependencies
                self.assertIn('select-runners', dependencies, (workflow, jobid))
                if 'select-runners' in str(job.get('runs-on', '')):
                    if jobid == 'candidate-intel':
                        # The shared broker checks literal action and pool gates on the job itself.
                        self.assertEqual(job['if'], jobs['release-ci']['if'])
                        self.assertIn("inputs.action == 'release'", job['if'])
                        self.assertIn("inputs.runner_pool == 'hybrid'", job['if'])
                        # A caller prefix also matches its reusable workflow in broker admission.
                        for caller in jobs.values():
                            if 'uses' in caller and 'name' in caller:
                                self.assertFalse(job['name'].startswith(caller['name'] + ' / '))
                        self.assertIn("outputs.intel_rosetta == 'private'", job['runs-on'])
                        self.assertIn("|| 'xcode-27'", job['runs-on'])
                        self.assertIn("github.actor == 'snapetech'", job['runs-on'])
                        self.assertIn('capture-candidate', dependencies)
                        self.assertEqual(job['permissions'], {'contents': 'read'})
                        continue
                    self.assertEqual(job['steps'][0]['name'], 'Require available runner capacity', (workflow, jobid))
                    self.assertIn("== 'unavailable'", job['steps'][0]['if'])
        for jobid in ('build-windows', 'windows-store-native', 'windows-native-test'):
            if jobid in jobs:
                route = jobs[jobid]['runs-on']
                self.assertIn('windows-11-vs2026-arm', route)
                self.assertIn('windows-2025', route)
                self.assertNotIn('self-hosted', route)
                self.assertNotIn('packer-windows', route)

    def test_invalid_pool_is_not_silently_replaced(self):
        with self.assertRaises(ValueError):
            self.plan('anything')


if __name__ == '__main__':
    unittest.main()
