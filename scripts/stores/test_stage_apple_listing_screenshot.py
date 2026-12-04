import hashlib
import json
from pathlib import Path
import struct
import sys
from tempfile import TemporaryDirectory
from types import SimpleNamespace
import unittest
from unittest.mock import Mock, patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from stores import stage_apple_listing_screenshot as screenshot


class AppleListingScreenshotTests(unittest.TestCase):
    def test_iphone_files_books_capture_targets_required_medium_iphone_group(self):
        source = 'a' * 40
        workflow_source = 'b' * 40
        defines = ['SUPPORTER_MODE=iap', 'APPLE_STORE_RESTRICTED=true', 'ENABLE_UPDATE_CHECK=false',
                   f'GIT_COMMIT={source}', 'PLEAZYNG_DISCORD_APPLICATION_ID=']
        dimensions = (1206, 2622)
        filename = screenshot.IPHONE_FILES_AND_BOOKS
        manifest = {'schema_version': 1, 'product': 'Pleazyng', 'product_version': '3.0.54',
                    'product_build': '213', 'source_tag': 'v3.0.54', 'source_sha': source,
                    'capture_tools_sha': workflow_source, 'platform': 'iOS and iPadOS',
                    'build_mode': 'App Store IAP', 'build_configuration': 'Debug Simulator', 'build_defines': defines}
        image = b'\x89PNG\r\n\x1a\n\x00\x00\x00\rIHDR' + struct.pack('>IIBB', *dimensions, 8, 2) + b'\0' * 7
        record = {'filename': filename, 'app_version': '3.0.54', 'app_build': '213', 'bundle_id': screenshot.BUNDLE,
                  'source_sha': source, 'source_tag': 'v3.0.54', 'capture_tools_sha': workflow_source,
                  'platform': 'iOS', 'build_configuration': 'Debug Simulator', 'build_defines': defines,
                  'capture_scene': 'Post-onboarding local Files and Books screen. Captured on an iPhone Simulator.',
                  'qualification': 'Exact product on an iPhone Simulator', 'app_bundle_sha256': 'c' * 64,
                  'dimensions': dimensions, 'capture_sha256': hashlib.sha256(image).hexdigest()}
        with TemporaryDirectory() as directory:
            directory = Path(directory)
            (directory / filename).write_bytes(image)
            (directory / 'capture-provenance.json').write_text(json.dumps({**manifest, 'captures': [record]}))
            selected = screenshot.read_capture(
                directory, 'IOS', '3.0.54', '213', source, '42', '1', workflow_source,
                iphone_files_and_books=True,
            )
        self.assertEqual(selected, (image, record['capture_sha256'], dimensions))
        self.assertEqual(screenshot.selected_listing('IOS', iphone_files_and_books=True).group,
                         'IPHONE_DYNAMIC_ISLAND_MEDIUM_PROFILE')

    def test_provenance_selects_the_exact_ipad_capture_and_rejects_alpha(self):
        source = 'a' * 40
        workflow_source = 'b' * 40
        defines = ['SUPPORTER_MODE=iap', 'APPLE_STORE_RESTRICTED=true', 'ENABLE_UPDATE_CHECK=false',
                   f'GIT_COMMIT={source}', 'PLEAZYNG_DISCORD_APPLICATION_ID=']
        dimensions = (2064, 2752)
        filename = 'ipad-01-files-and-books.png'
        manifest = {'schema_version': 1, 'product': 'Pleazyng', 'product_version': '3.0.51',
                    'product_build': '210', 'source_tag': 'v3.0.51', 'source_sha': source,
                    'capture_tools_sha': workflow_source, 'platform': 'iOS and iPadOS',
                    'build_mode': 'App Store IAP', 'build_configuration': 'Debug Simulator', 'build_defines': defines}
        record = {'filename': filename, 'app_version': '3.0.51', 'app_build': '210', 'bundle_id': screenshot.BUNDLE,
                  'source_sha': source, 'source_tag': 'v3.0.51', 'capture_tools_sha': workflow_source,
                  'platform': 'iOS', 'build_configuration': 'Debug Simulator', 'build_defines': defines,
                  'capture_scene': ('Post-onboarding local Files and Books screen after the real trial CTA completed '
                                    'one isolated Xcode StoreKitTest LOCALTEST purchase.'),
                  'qualification': 'Exact product on an iPad Simulator', 'app_bundle_sha256': 'c' * 64,
                  'dimensions': dimensions}
        with TemporaryDirectory() as directory:
            directory = Path(directory)
            args = (directory, 'IOS', '3.0.51', '210', source, '1', '1', workflow_source)
            for color_type in (2, 6):
                image = b'\x89PNG\r\n\x1a\n\x00\x00\x00\rIHDR' + struct.pack('>IIBB', *dimensions, 8, color_type) + b'\0' * 7
                record['capture_sha256'] = hashlib.sha256(image).hexdigest()
                (directory / filename).write_bytes(image)
                (directory / 'capture-provenance.json').write_text(json.dumps({**manifest, 'captures': [record]}))
                if color_type == 2:
                    self.assertEqual(screenshot.read_capture(*args), (image, record['capture_sha256'], dimensions))
                else:
                    with self.assertRaisesRegex(ValueError, 'PNG format'):
                        screenshot.read_capture(*args)
            image = b'\x89PNG\r\n\x1a\n\x00\x00\x00\rIHDR' + struct.pack('>IIBB', *dimensions, 8, 2) + b'\1' * 7
            digest = hashlib.sha256(image).hexdigest()
            form = {**record, 'filename': screenshot.IPAD_OPEN_MEDIA_FORM, 'capture_sha256': digest}
            (directory / screenshot.IPAD_OPEN_MEDIA_FORM).write_bytes(image)
            (directory / 'capture-provenance.json').write_text(json.dumps({**manifest, 'captures': [record, form]}))
            with self.assertRaisesRegex(ValueError, 'Unexpected iOS and iPadOS screenshot provenance'):
                screenshot.read_capture(*args, ipad_open_media=True)
            form['capture_scene'] = ('Post-onboarding Open media form after the real trial CTA completed '
                                     'one isolated Xcode StoreKitTest LOCALTEST purchase.')
            (directory / 'capture-provenance.json').write_text(json.dumps({**manifest, 'captures': [record, form]}))
            self.assertEqual(screenshot.read_capture(*args, ipad_open_media=True), (image, digest, dimensions))

    def test_asset_upload_refuses_untrusted_destinations(self):
        api = Mock()
        operation = {'url': 'https://blobstore.apple.com.example.invalid/asset', 'method': 'PUT',
                     'offset': 0, 'length': 3, 'requestHeaders': []}
        with self.assertRaisesRegex(ValueError, 'Unexpected Apple asset-upload operation'):
            screenshot.upload_parts(api, [operation], b'png')
        api.opener.open.assert_not_called()

    def test_asset_upload_uses_only_apple_operations_and_exact_bytes(self):
        api = Mock()
        response = Mock()
        response.__enter__ = Mock(return_value=SimpleNamespace(status=200))
        response.__exit__ = Mock(return_value=False)
        api.opener.open.return_value = response
        base = {'method': 'PUT', 'requestHeaders': []}
        screenshot.upload_parts(api, [
            {**base, 'url': 'https://store-030.blobstore.apple.com/asset', 'offset': 2, 'length': 1},
            {**base, 'url': 'https://northamerica-1.object-storage.apple.com/asset', 'offset': 0, 'length': 2},
        ], b'png')
        self.assertEqual([call.args[0].data for call in api.opener.open.call_args_list], [b'pn', b'g'])

    def test_existing_image_and_placement_are_reused_without_mutation(self):
        api = Mock()
        digest = 'a' * 64
        library = {'id': 'the-library', 'type': 'appAssetLibraries'}
        image = {'id': 'the-image', 'type': 'appAssetLibraryImages', 'attributes': {
            'referenceName': f'Pleazyng 3.0.51 Apple TV Open media {digest[:16]}',
            'fileName': 'pleazyng-3.0.51-tvos-open-media.png', 'fileSize': 3,
            'category': screenshot.CATEGORY, 'state': 'PREPARE_FOR_SUBMISSION', 'specId': 'the-spec',
        }}
        placement = {'id': 'the-placement', 'type': 'appAssetLibraryPlacements', 'attributes': {
            'placementGroup': 'TV_PROFILE', 'placementType': 'APP_SCREENSHOT', 'state': 'ACTIVE',
        }, 'relationships': {'image': {'data': {'type': 'appAssetLibraryImages', 'id': 'the-image'}}}}
        api.items.side_effect = [[image], [placement], [placement]]
        api.request.side_effect = [{'data': library}, {'data': image}, {'data': placement}, {'data': placement}]
        inspection = {'exact_build_attached': True, 'observed_draft_state': 'REJECTED',
                      'localizations': [{'id': 'en-localization', 'locale': 'en-US', 'screenshots': [
                          {'id': 'the-placement', 'group': 'TV_PROFILE', 'state': 'ACTIVE',
                           'image_reference': image['attributes']['referenceName']},
                      ]}]}
        with patch.object(screenshot, 'prepare', return_value=inspection), \
             patch.object(screenshot, 'screenshot_spec', return_value=({'the-spec'}, 10)):
            result = screenshot.stage(api, 'TV_OS', '3.0.51', '210', b'png', digest, (1920, 1080))
        self.assertEqual(result['placement_id'], 'the-placement')
        self.assertEqual(result['placement_state'], 'ACTIVE')
        self.assertFalse(any(call.args[0] == '/v1/appAssetLibraryPlacements/the-placement'
                             and call.kwargs.get('method') == 'DELETE'
                             for call in api.request.call_args_list))
        self.assertFalse(any(call.kwargs.get('method') == 'PATCH' for call in api.request.call_args_list))
        ordering = next(call for call in api.request.call_args_list
                        if call.args[0] == '/v1/appAssetLibraryPlacementOrderingRequests')
        self.assertEqual(ordering.args[1]['data']['relationships']['orderedPlacements']['data'], [
            {'type': 'appAssetLibraryPlacements', 'id': 'the-placement'}
        ])

    def test_replacement_creates_and_verifies_new_immutable_placement_before_deleting_stale(self):
        api = Mock()
        old = {'id': 'old-placement', 'type': 'appAssetLibraryPlacements', 'attributes': {
            'placementGroup': 'TV_PROFILE', 'placementType': 'APP_SCREENSHOT', 'state': 'ACTIVE',
        }, 'relationships': {'image': {'data': {'type': 'appAssetLibraryImages', 'id': 'old-image'}}}}
        new = {'id': 'new-placement', 'type': 'appAssetLibraryPlacements', 'attributes': {
            'placementGroup': 'TV_PROFILE', 'placementType': 'APP_SCREENSHOT',
            'state': 'PARENT_REJECTED',
        }, 'relationships': {'image': {'data': {'type': 'appAssetLibraryImages', 'id': 'new-image'}}}}
        api.items.side_effect = [[old], [{'id': 'new-placement', 'attributes': new['attributes']}]]
        api.request.side_effect = [
            {'data': new}, {'data': new}, {}, {},
        ]
        with patch.object(screenshot.time, 'sleep'):
            placement_id = screenshot.replace_screenshot_placements(
                api, 'en-localization', 'TV_PROFILE', 'new-image', [{'id': 'old-placement'}])
        self.assertEqual(placement_id, 'new-placement')
        calls = api.request.call_args_list
        create_index = next(i for i, call in enumerate(calls)
                            if call.args[0] == '/v1/appAssetLibraryPlacements')
        delete_index = next(i for i, call in enumerate(calls)
                            if call.args[0] == '/v1/appAssetLibraryPlacements/old-placement')
        self.assertLess(create_index, delete_index)
        self.assertEqual(calls[delete_index].kwargs['method'], 'DELETE')
        self.assertFalse(any(call.kwargs.get('method') == 'PATCH' for call in calls))

    def test_replacement_rejects_placement_linked_to_wrong_image(self):
        api = Mock()
        api.items.return_value = []
        api.request.side_effect = [
            {'data': {'id': 'new-placement'}},
            {'data': {'id': 'new-placement', 'attributes': {'state': 'PARENT_PREPARE_FOR_SUBMISSION'},
                      'relationships': {'image': {'data': {'id': 'wrong-image'}}}}},
        ]
        with self.assertRaisesRegex(ValueError, 'unexpected image'):
            screenshot.replace_screenshot_placements(
                api, 'en-localization', 'TV_PROFILE', 'new-image', [])
        self.assertFalse(any(call.kwargs.get('method') == 'DELETE' for call in api.request.call_args_list))
