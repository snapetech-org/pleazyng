import sys
from pathlib import Path
import unittest
from unittest.mock import Mock

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from stores import inspect_apple_store_build_numbers as inventory


class InspectAppleStoreBuildNumbersTests(unittest.TestCase):
    def setUp(self):
        self.api = Mock()
        self.api.items.return_value = [
            {'type': 'builds', 'id': 'ios-12', 'attributes': {
                'version': '12', 'processingState': 'VALID', 'expired': False, 'uploadedDate': '2026-11-30T00:00:00Z'}},
            {'type': 'builds', 'id': 'tv-7', 'attributes': {
                'version': '7', 'processingState': 'VALID', 'expired': False, 'uploadedDate': '2026-11-29T00:00:00Z'}},
            {'type': 'builds', 'id': 'mac-3', 'attributes': {
                'version': '3', 'processingState': 'PROCESSING', 'expired': False, 'uploadedDate': '2026-11-28T00:00:00Z'}},
        ]
        self.platforms = {'ios-12': 'IOS', 'tv-7': 'TV_OS', 'mac-3': 'MAC_OS'}
        self.api.request.side_effect = lambda path: {
            'data': {'type': 'preReleaseVersions', 'attributes': {
                'version': '3.0.52', 'platform': self.platforms[path.split('/')[3]]}}
        }

    def test_returns_sorted_inventory_for_all_apple_platforms_without_writes(self):
        result = inventory.inspect(self.api, '3.0.52')
        self.assertTrue(result['read_only'])
        self.assertEqual(result['count'], 3)
        self.assertEqual([(build['platform'], build['build_number']) for build in result['builds']], [
            ('IOS', '12'), ('MAC_OS', '3'), ('TV_OS', '7'),
        ])
        self.api.items.assert_called_once()
        self.assertIn('filter%5Bapp%5D=', self.api.items.call_args.args[0])
        self.assertIn('filter%5BpreReleaseVersion.version%5D=3.0.52', self.api.items.call_args.args[0])
        self.assertTrue(all(call.kwargs.get('method') != 'PATCH' for call in self.api.request.call_args_list))

    def test_rejects_wrong_version_or_platform(self):
        self.api.request.side_effect = lambda path: {
            'data': {'type': 'preReleaseVersions', 'attributes': {'version': '9.9.9', 'platform': 'IOS'}}
        }
        with self.assertRaisesRegex(ValueError, 'different version or platform'):
            inventory.inspect(self.api, '3.0.52')

    def test_rejects_duplicate_build_number_for_same_platform(self):
        self.api.items.return_value = [
            {'type': 'builds', 'id': 'ios-a', 'attributes': {'version': '12'}},
            {'type': 'builds', 'id': 'ios-b', 'attributes': {'version': '12'}},
        ]
        self.api.request.side_effect = lambda _path: {
            'data': {'type': 'preReleaseVersions', 'attributes': {'version': '3.0.52', 'platform': 'IOS'}}
        }
        with self.assertRaisesRegex(ValueError, 'duplicate build numbers'):
            inventory.inspect(self.api, '3.0.52')


if __name__ == '__main__':
    unittest.main()
