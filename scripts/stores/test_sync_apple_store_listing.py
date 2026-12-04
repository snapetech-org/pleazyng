import sys
from pathlib import Path
import unittest
from unittest.mock import Mock

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from stores import sync_apple_store_listing as listing


class SyncAppleStoreListingTests(unittest.TestCase):
    def setUp(self):
        self.description = 'Pleazyng supports EPUB, audiobook playback and excludes Steam, Moonlight, Stremio, debrid, torrent and emulator features.'
        self.notes = 'Steam and Moonlight are excluded. EPUB and audiobook playback are included.'
        self.api = Mock()
        self.localization = {
            'type': 'appStoreVersionLocalizations', 'id': 'locale-id',
            'attributes': {'locale': 'en-US', 'description': self.description, 'keywords': 'preserved'},
        }
        self.version = {'type': 'appStoreVersions', 'id': 'version-id', 'attributes': {
            'platform': 'IOS', 'versionString': '3.0.54', 'appVersionState': 'PREPARE_FOR_SUBMISSION',
        }}
        self.details = {'type': 'appStoreReviewDetails', 'id': 'review-id', 'attributes': {'notes': self.notes}}
        self.api.items.side_effect = self.items
        self.api.request.side_effect = self.request

    def items(self, path):
        if path.startswith('/v1/apps/'):
            return [self.version]
        if path == '/v1/appStoreVersions/version-id/appStoreVersionLocalizations':
            return [self.localization]
        self.fail(f'Unexpected Apple API list request: {path}')

    def request(self, path, body=None, *, method=None):
        if path.startswith('/v1/apps/'):
            self.fail('App version lookup should use the paginated collection API')
        if path == '/v1/appStoreVersions/version-id?include=appStoreReviewDetail&fields%5BappStoreVersions%5D=appStoreReviewDetail&fields%5BappStoreReviewDetails%5D=notes':
            return {'included': [self.details]}
        if path == '/v1/appStoreReviewDetails/review-id?fields%5BappStoreReviewDetails%5D=notes':
            return {'data': self.details}
        if path == '/v1/appStoreVersionLocalizations/locale-id':
            if method == 'PATCH':
                self.assertEqual(body['data']['attributes'], {'description': self.description})
                self.assertEqual(body['data']['id'], 'locale-id')
            return {'data': {'attributes': {'description': self.description, 'keywords': 'preserved'}}}
        if path == '/v1/appStoreReviewDetails/review-id':
            if method == 'PATCH':
                self.assertEqual(body['data']['attributes'], {'notes': self.notes})
                self.assertEqual(body['data']['id'], 'review-id')
                self.details['attributes']['notes'] = self.notes
            return {'data': self.details}
        self.fail(f'Unexpected Apple API request: {path}')

    def test_copy_parser_covers_platform_descriptions_and_reviewer_disclosures(self):
        for platform in listing.PLATFORM_HEADINGS:
            description, notes = listing.listing_copy(platform)
            self.assertTrue(description.startswith('Pleazyng'))
            for term in ('EPUB', 'audiobook'):
                self.assertIn(term.casefold(), description.casefold())
            self.assertIn('library', description.casefold())
            self.assertIn('IPTV', description)
            self.assertIn('recording', description.casefold())
            for term in ('31-day free trial', 'no subscription', 'one-time lifetime purchase',
                         'M3U', 'Xtream Codes', 'Stalker/Ministra', 'Tunerr', 'Dispatcharr',
                         'time-shift', 'downloads are disabled'):
                self.assertIn(term.casefold(), description.casefold())
            if platform in ('IOS', 'MAC_OS'):
                self.assertIn('offline use', description.casefold())
            self.assertIn('Steam Remote Play', notes)
            self.assertIn('cloud saves', notes.casefold())
            for excluded in ('Steam', 'Moonlight/GameStream', 'Stremio', 'debrid',
                             'torrent and magnet features'):
                self.assertIn(excluded.casefold(), description.casefold())
            self.assertIn('Media types', notes)
            self.assertIn('https://hiromot0.github.io/itv-test-media/playlist.m3u', notes)
            self.assertIn('https://creativecommons.org/licenses/by/3.0/', notes)
            self.assertIn('synthetic optional schedule', notes)
            self.assertIn('manifest.json', notes)
            for term in ('Settings → Pleazyng lifetime access', 'free 31-day trial', 'no subscription',
                         'one-time lifetime purchase', 'Restore lifetime purchase', 'Steam',
                         'Moonlight', 'Stremio', 'debrid', 'torrent', 'emulator'):
                self.assertIn(term.casefold(), notes.casefold())

    def test_listing_copy_rejects_missing_required_disclosure(self):
        with self.assertRaisesRegex(ValueError, 'missing a required disclosure'):
            listing.listing_copy('IOS', '#### iPhone and iPad\n\n> Only EPUB and audiobook.\n\n### App Review notes for the restricted build\n\n> Notes')

        source = listing.COPY_PATH.read_text().replace('one-time lifetime purchase', 'lifetime purchase', 1)
        with self.assertRaisesRegex(ValueError, 'missing a required disclosure'):
            listing.listing_copy('IOS', source)

    def test_sync_verifies_existing_copy_without_writes(self):
        result = listing.sync(self.api, 'IOS', '3.0.54', self.description, self.notes)
        self.assertTrue(result['verified'])
        self.assertFalse(result['description_changed'])
        self.assertFalse(result['review_notes_changed'])
        self.assertEqual(result['locale'], 'en-US')
        self.assertFalse(any(call.kwargs.get('method') == 'PATCH' for call in self.api.request.call_args_list))

    def test_sync_patches_only_description_and_reviewer_notes(self):
        self.localization['attributes']['description'] = 'old listing copy'
        self.details['attributes']['notes'] = 'old reviewer notes'
        result = listing.sync(self.api, 'IOS', '3.0.54', self.description, self.notes)
        patches = [call for call in self.api.request.call_args_list if call.kwargs.get('method') == 'PATCH']
        self.assertEqual([call.args[0] for call in patches], [
            '/v1/appStoreVersionLocalizations/locale-id', '/v1/appStoreReviewDetails/review-id',
        ])
        self.assertTrue(result['description_changed'])
        self.assertTrue(result['review_notes_changed'])

    def test_rejected_version_copy_can_be_updated_for_resubmission(self):
        self.version['attributes']['appVersionState'] = 'REJECTED'
        self.localization['attributes']['description'] = 'old listing copy'
        self.details['attributes']['notes'] = 'old reviewer notes'
        result = listing.sync(self.api, 'IOS', '3.0.54', self.description, self.notes)
        self.assertTrue(result['description_changed'])
        self.assertTrue(result['review_notes_changed'])

    def test_sync_refuses_noneditable_version_before_mutation(self):
        self.version['attributes']['appVersionState'] = 'WAITING_FOR_REVIEW'
        with self.assertRaisesRegex(ValueError, 'cannot be edited'):
            listing.sync(self.api, 'IOS', '3.0.54', self.description, self.notes)
        self.assertEqual(self.api.items.call_count, 1)
        self.assertFalse(any(call.kwargs.get('method') == 'PATCH' for call in self.api.request.call_args_list))

    def test_description_limit_is_enforced(self):
        source = ('#### iPhone and iPad\n\n> ' + 'x' * 4001 +
                  '\n\n### App Review notes for the restricted build\n\n> notes')
        with self.assertRaisesRegex(ValueError, 'exceeds 4000 characters'):
            listing.listing_copy('IOS', source)

    def test_draft_workflow_separates_product_version_from_store_override(self):
        workflow = (Path(__file__).resolve().parents[2]
                    / '.github/workflows/prepare-apple-review.yml').read_text()
        self.assertIn('apple_store_version:', workflow)
        self.assertIn('apple_store_build_number:', workflow)
        self.assertIn('[[ "$version_build" == "${RELEASE_TAG#v}"+* ]]', workflow)
        self.assertIn('VERSION: ${{ steps.release.outputs.version }}', workflow)
        self.assertIn('VERSION: ${{ steps.release.outputs.store_version }}', workflow)
        self.assertIn('BUILD_NUMBER: ${{ steps.release.outputs.store_build_number }}', workflow)
        self.assertIn('inputs.inspect_only != true && inputs.add_for_review != true && inputs.submit_for_review != true', workflow)
        self.assertIn('gh api --paginate --slurp', workflow)
        self.assertIn('select(.tag_name == $tag and .draft == true and .prerelease == false)', workflow)
        self.assertIn("(.draft == true and .published_at == null and $submit == false)", workflow)
        self.assertIn(".draft == false and .published_at != null", workflow)
        self.assertIn('prepare_update_draft:', workflow)
        self.assertIn('iphone_files_and_books:', workflow)
        self.assertIn('iphone_files_and_books=args.iphone_files_and_books',
                      (Path(__file__).resolve().parents[2] / 'scripts/stores/stage_apple_listing_screenshot.py').read_text())
        self.assertIn('PREPARE_UPDATE_DRAFT: ${{ inputs.prepare_update_draft }}', workflow)
        self.assertIn('"$PREPARE_UPDATE_DRAFT" != true || ( "$AUTOMATIC_UPDATE" != true && "$SUBMIT_FOR_REVIEW" != true', workflow)
        self.assertIn('if [[ "$PREPARE_UPDATE_DRAFT" == true ]]; then args+=(--prepare-update-draft); fi', workflow)

    def test_build_inventory_mode_skips_mutation_paths(self):
        workflow = (Path(__file__).resolve().parents[2]
                    / '.github/workflows/prepare-apple-review.yml').read_text()
        self.assertIn('inspect_build_numbers_only:', workflow)
        self.assertIn('Inspect App Store Connect build numbers (read-only)', workflow)
        self.assertIn('inspect_apple_store_build_numbers.py --version "$VERSION"', workflow)
        self.assertIn('if: inputs.inspect_build_numbers_only != true', workflow)
        self.assertIn('if: inputs.inspect_build_numbers_only != true && inputs.capture_run ==', workflow)
        self.assertIn('if: inputs.inspect_build_numbers_only != true && inputs.inspect_only != true', workflow)


if __name__ == '__main__':
    unittest.main()
