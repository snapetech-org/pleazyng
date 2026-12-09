import copy
from contextlib import redirect_stdout
import io
import json
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import Mock, patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from stores import apple_download_sizes as sizes


RECEIPT = {
    'schema_version': 1,
    'app_id': sizes.APP_ID,
    'bundle_id': sizes.BUNDLE,
    'platform': 'IOS',
    'marketing_version': '3.0.52',
    'build_number': '214',
    'asc_build_id': 'build-214',
    'processing_state': 'VALID',
    'asset_sha256': 'a' * 64,
    'github_run_id': 123,
    'reused_existing_build': False,
}
BUILD = '/v1/builds/build-214'
BUILD_WITH_BUNDLES = BUILD + '?include=buildBundles&limit%5BbuildBundles%5D=50'
VARIANTS = '/v1/buildBundles/main-app/buildBundleFileSizes?limit=200'


def variant(device='iPhone17,1', download=190_000_000, install=390_000_000, os_version='18.0'):
    return {'type': 'buildBundleFileSizes', 'id': device, 'attributes': {
        'deviceModel': device, 'osVersion': os_version,
        'downloadBytes': download, 'installBytes': install,
    }}


class FakeAppleAPI:
    def __init__(self):
        self.calls = []
        self.responses = {
            BUILD_WITH_BUNDLES: {'data': {'type': 'builds', 'id': 'build-214', 'attributes': {
                'version': '214', 'processingState': 'VALID'}, 'relationships': {
                    'buildBundles': {'data': [
                        {'type': 'buildBundles', 'id': 'main-app'},
                        {'type': 'buildBundles', 'id': 'watch-app'},
                    ]}}},
                'included': [
                    {'type': 'buildBundles', 'id': 'main-app', 'attributes': {
                        'bundleId': sizes.BUNDLE, 'bundleType': 'APP'}},
                    {'type': 'buildBundles', 'id': 'watch-app', 'attributes': {
                        'bundleId': sizes.BUNDLE + '.watch', 'bundleType': 'WATCH_APP'}},
                ]},
            BUILD + '/app': {'data': {'type': 'apps', 'id': sizes.APP_ID, 'attributes': {
                'bundleId': sizes.BUNDLE}}},
            BUILD + '/preReleaseVersion': {'data': {'type': 'preReleaseVersions', 'id': 'version-52',
                'attributes': {'version': '3.0.52', 'platform': 'IOS'}}},
            VARIANTS: {'data': [variant()]},
        }

    def request(self, path, *, method):
        if method != 'GET':
            raise AssertionError('Size checks must never mutate App Store Connect')
        self.calls.append(path)
        return copy.deepcopy(self.responses[path])


class AppleDownloadSizeTests(unittest.TestCase):
    def setUp(self):
        self.api = FakeAppleAPI()

    def test_records_worst_main_app_download_across_paginated_variants(self):
        next_page = '/v1/buildBundles/main-app/buildBundleFileSizes?cursor=2'
        self.api.responses[VARIANTS]['links'] = {
            'next': 'https://api.appstoreconnect.apple.com' + next_page}
        self.api.responses[next_page] = {'data': [variant('iPad16,3', 194_000_000, 500_000_000)]}
        result = sizes.collect(self.api, RECEIPT)
        self.assertEqual(result['state'], 'within_target')
        self.assertEqual(result['max_download_bytes'], 194_000_000)
        self.assertEqual(result['max_install_bytes'], 500_000_000)
        self.assertEqual(len(result['variants']), 2)
        self.assertTrue(result['metrics_complete'])
        self.assertTrue(result['within_cellular_limit'])
        self.assertFalse(result['final_distribution_size_confirmed'])
        self.assertNotIn('/v1/buildBundles/watch-app/buildBundleFileSizes?limit=200', self.api.calls)

    def test_uses_decimal_mb_and_inclusive_thresholds(self):
        for download, state, target, cellular in [
            (195_000_000, 'within_target', True, True),
            (195_000_001, 'over_target', False, True),
            (200_000_000, 'over_target', False, True),
            (200_000_001, 'over_cellular_limit', False, False),
        ]:
            with self.subTest(download=download):
                self.api.responses[VARIANTS]['data'] = [variant(download=download)]
                result = sizes.collect(self.api, RECEIPT)
                self.assertEqual(result['state'], state)
                self.assertIs(result['within_target'], target)
                self.assertIs(result['within_cellular_limit'], cellular)

    def test_empty_bundle_or_variant_data_is_unknown(self):
        for endpoint in [BUILD_WITH_BUNDLES, VARIANTS]:
            with self.subTest(endpoint=endpoint):
                api = FakeAppleAPI()
                if endpoint == BUILD_WITH_BUNDLES:
                    api.responses[endpoint]['included'] = []
                    api.responses[endpoint]['data']['relationships']['buildBundles']['data'] = []
                else:
                    api.responses[endpoint]['data'] = []
                result = sizes.collect(api, RECEIPT)
                self.assertEqual(result['state'], 'unknown')
                self.assertIsNone(result['within_target'])
                self.assertIsNone(result['within_cellular_limit'])
                self.assertIsNone(result['max_download_bytes'])
                self.assertFalse(result['metrics_complete'])

    def test_partial_metrics_cannot_qualify_an_under_budget_build(self):
        self.api.responses[VARIANTS]['data'] = [variant(), variant('iPad16,3', None)]
        result = sizes.collect(self.api, RECEIPT)
        self.assertEqual(result['state'], 'unknown')
        self.assertIsNone(result['within_target'])
        self.assertFalse(result['metrics_complete'])
        self.assertEqual(result['max_download_bytes'], 190_000_000)

    def test_known_over_budget_variant_fails_even_when_other_metrics_are_pending(self):
        self.api.responses[VARIANTS]['data'] = [variant(download=212_900_000), variant('iPad16,3', None)]
        result = sizes.collect(self.api, RECEIPT)
        self.assertEqual(result['state'], 'over_cellular_limit')
        self.assertFalse(result['within_target'])
        self.assertFalse(result['within_cellular_limit'])
        self.assertFalse(result['metrics_complete'])

    def test_missing_install_size_does_not_replace_the_download_size(self):
        self.api.responses[VARIANTS]['data'] = [variant(install=None, os_version=None)]
        result = sizes.collect(self.api, RECEIPT)
        self.assertEqual(result['state'], 'within_target')
        self.assertIsNone(result['max_install_bytes'])

    def test_rejects_different_build_app_version_or_platform_before_fetching_sizes(self):
        for endpoint, field, value in [
            (BUILD_WITH_BUNDLES, 'version', '215'),
            (BUILD_WITH_BUNDLES, 'processingState', 'PROCESSING'),
            (BUILD + '/app', 'bundleId', 'org.other.app'),
            (BUILD + '/preReleaseVersion', 'version', '3.0.53'),
            (BUILD + '/preReleaseVersion', 'platform', 'TV_OS'),
        ]:
            with self.subTest(endpoint=endpoint, field=field):
                api = FakeAppleAPI()
                api.responses[endpoint]['data']['attributes'][field] = value
                with self.assertRaisesRegex(ValueError, 'identity does not match'):
                    sizes.collect(api, RECEIPT)
                self.assertNotIn(VARIANTS, api.calls)

    def test_invalid_receipt_never_accesses_apple(self):
        for field, value in [('app_id', '123'), ('platform', 'TV_OS'),
                             ('processing_state', 'PROCESSING'), ('asc_build_id', '../other')]:
            with self.subTest(field=field), self.assertRaises(ValueError):
                sizes.collect(self.api, {**RECEIPT, field: value})
        self.assertEqual(self.api.calls, [])

    def test_duplicate_main_bundles_or_variants_cannot_pass(self):
        for endpoint in [BUILD_WITH_BUNDLES, VARIANTS]:
            with self.subTest(endpoint=endpoint):
                api = FakeAppleAPI()
                field = 'included' if endpoint == BUILD_WITH_BUNDLES else 'data'
                api.responses[endpoint][field].append(copy.deepcopy(api.responses[endpoint][field][0]))
                with self.assertRaises(ValueError):
                    sizes.collect(api, RECEIPT)

    def test_incomplete_included_bundle_relationship_never_qualifies(self):
        for missing_record in [True, False]:
            with self.subTest(missing_record=missing_record):
                api = FakeAppleAPI()
                response = api.responses[BUILD_WITH_BUNDLES]
                if missing_record:
                    response['included'].pop()
                else:
                    response['data']['relationships']['buildBundles']['meta'] = {'paging': {'total': 3}}
                result = sizes.collect(api, RECEIPT)
                self.assertEqual(result['state'], 'unknown')
                self.assertEqual(result['reason'], 'build_bundle_listing_incomplete')
                self.assertNotIn(VARIANTS, api.calls)

    def test_unlinked_bundle_is_rejected(self):
        self.api.responses[BUILD_WITH_BUNDLES]['included'][0]['id'] = 'unrelated-app'
        with self.assertRaisesRegex(ValueError, 'Malformed Apple build bundle'):
            sizes.collect(self.api, RECEIPT)

    def test_malformed_download_counts_cannot_pass(self):
        for value in [-1, 0, True, '194000000', 194_000_000.0]:
            with self.subTest(value=value):
                self.api.responses[VARIANTS]['data'] = [variant(download=value)]
                with self.assertRaises(ValueError):
                    sizes.collect(self.api, RECEIPT)

    def test_untrusted_or_unrelated_pagination_link_is_not_requested(self):
        for link in ['https://example.com/sizes', '/v1/apps',
                     'https://api.appstoreconnect.apple.com/v1/apps']:
            with self.subTest(link=link):
                api = FakeAppleAPI()
                api.responses[VARIANTS]['links'] = {'next': link}
                with self.assertRaisesRegex(ValueError, 'pagination destination'):
                    sizes.collect(api, RECEIPT)
                self.assertNotIn(link, api.calls)

    def test_pagination_is_bounded_even_with_unique_links(self):
        api = Mock()
        api.request.side_effect = lambda *_args, **_kwargs: {
            'data': [], 'links': {'next': f'/v1/buildBundles/main-app/buildBundleFileSizes?cursor={api.request.call_count}'}}
        with self.assertRaisesRegex(ValueError, 'budget exceeded'):
            sizes.ReadOnlySizesAPI(api).items(VARIANTS)
        self.assertEqual(api.request.call_count, sizes.MAX_REQUESTS)

    def test_no_request_starts_after_the_time_budget(self):
        clock = Mock(side_effect=[0, sizes.REQUEST_WINDOW_SECONDS])
        api = Mock()
        with self.assertRaisesRegex(ValueError, 'budget exceeded'):
            sizes.ReadOnlySizesAPI(api, clock=clock).get(BUILD)
        api.request.assert_not_called()

    def run_command(self, *, strict=False):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / 'processing-receipt.json'
            path.write_text(json.dumps(RECEIPT))
            arguments = ['--processing-receipt', str(path)] + (['--strict'] if strict else [])
            output = io.StringIO()
            with patch.object(sizes, '_apple_api_token', return_value='test-token'), \
                 patch.object(sizes, 'AppleProfileAPI', return_value=self.api), redirect_stdout(output):
                status = sizes.main(arguments)
            receipt = json.loads(path.read_text())
        for key, value in RECEIPT.items():
            self.assertEqual(receipt[key], value)
        return status, receipt['download_size_qualification'], output.getvalue()

    def test_normal_delivery_keeps_upload_success_when_metrics_are_pending(self):
        self.api.responses[VARIANTS]['data'] = []
        status, result, output = self.run_command()
        self.assertEqual(status, 0)
        self.assertEqual(result['state'], 'unknown')
        self.assertIn('unknown', output)

    def test_api_failure_records_unknown_without_exposing_error_body(self):
        self.api.request = Mock(side_effect=RuntimeError('private response body'))
        status, result, output = self.run_command()
        self.assertEqual(status, 0)
        self.assertEqual(result['state'], 'unknown')
        self.assertNotIn('private response body', output)

    def test_strict_gate_fails_unknown_and_over_target_but_passes_complete_sizes(self):
        for variants, expected in [([], 2), ([variant(download=196_000_000)], 2), ([variant()], 0)]:
            with self.subTest(expected=expected, variants=variants):
                self.api.responses[VARIANTS]['data'] = variants
                status, _, _ = self.run_command(strict=True)
                self.assertEqual(status, expected)


if __name__ == '__main__':
    unittest.main()
