import sys
from pathlib import Path
import unittest
from unittest.mock import Mock, patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from stores import prepare_apple_review_draft as review


class PrepareAppleReviewDraftTests(unittest.TestCase):
    def setUp(self):
        self.api = Mock()
        self.relationship = '/v1/appStoreVersions/draft/relationships/build'
        self.exact = {'id': 'tv-build', 'type': 'builds'}
        self.wrong_platform = {'id': 'phone-build', 'type': 'builds'}
        self.relationships = {'data': {'id': 'previous-build', 'type': 'builds'}}
        self.draft = {'platform': 'TV_OS', 'versionString': '3.0.51',
                      'appVersionState': 'PREPARE_FOR_SUBMISSION'}
        self.build = {'version': '210', 'processingState': 'VALID', 'expired': False}
        self.expected_version = '3.0.51'
        self.api.items.side_effect = [
            [{'type': 'appStoreVersions', 'id': 'draft', 'attributes': self.draft}],
            [{**self.wrong_platform, 'attributes': self.build}, {**self.exact, 'attributes': self.build}],
        ]
        self.api.request.side_effect = self.request

    def request(self, path, body=None, *, method=None):
        if path == f'/v1/apps/{review.APP_ID}':
            return {'data': {'type': 'apps', 'id': review.APP_ID, 'attributes': {'bundleId': review.BUNDLE}}}
        if path == '/v1/appStoreVersions' and body is not None:
            self.assertEqual(body['data']['attributes'], {
                'platform': 'TV_OS', 'versionString': self.expected_version, 'releaseType': 'AFTER_APPROVAL',
            })
            return {'data': {'type': 'appStoreVersions', 'id': 'draft', 'attributes': {
                **self.draft, 'versionString': self.expected_version,
            }}}
        if path in ('/v1/builds/tv-build/preReleaseVersion', '/v1/builds/phone-build/preReleaseVersion'):
            platform = 'TV_OS' if 'tv-build' in path else 'IOS'
            return {'data': {'type': 'preReleaseVersions', 'attributes': {
                'platform': platform, 'version': self.expected_version,
            }}}
        if path.startswith('/v1/appStoreVersions/draft?include=appStoreReviewDetail&'):
            return {'included': [{'type': 'appStoreReviewDetails', 'attributes': {
                'contactFirstName': 'Example', 'contactLastName': 'Reviewer', 'contactPhone': '5550100',
                'contactEmail': 'test@example.invalid', 'demoAccountRequired': False, 'notes': 'Private review notes',
            }}]}
        self.assertEqual(path, self.relationship)
        if method == 'PATCH':
            self.assertEqual(body, {'data': self.exact})
            self.relationships = body
        return self.relationships

    def test_attach_exact_platform_and_read_back(self):
        receipt = review.prepare(self.api, 'TV_OS', '3.0.51', '210')
        self.assertEqual(receipt['asc_build_id'], 'tv-build')
        self.assertTrue(receipt['changed'])
        self.api.request.assert_called_with(self.relationship)

    def test_prepare_new_update_draft_from_live_version_without_submission(self):
        self.expected_version = '3.0.54'
        self.draft['versionString'] = self.expected_version
        live = {'type': 'appStoreVersions', 'id': 'live', 'attributes': {
            'platform': 'TV_OS', 'versionString': '3.0.52', 'appVersionState': 'READY_FOR_DISTRIBUTION',
        }}
        self.api.items.side_effect = [[], [live], [{**self.exact, 'attributes': self.build}]]

        receipt = review.prepare(self.api, 'TV_OS', self.expected_version, '210', create_update=True)

        self.assertEqual(receipt['app_store_version_id'], 'draft')
        self.assertEqual(receipt['version'], self.expected_version)
        self.assertTrue(receipt['changed'])
        self.assertEqual(
            [call.args[0] for call in self.api.request.call_args_list
             if call.args[0] == '/v1/appStoreVersions' and len(call.args) > 1 and call.args[1] is not None],
            ['/v1/appStoreVersions'],
        )
        self.assertEqual(
            [call.args[0] for call in self.api.request.call_args_list if call.kwargs.get('method') == 'PATCH'],
            [self.relationship],
        )
        self.assertFalse(any('reviewSubmission' in call.args[0] for call in self.api.request.call_args_list))

    def previous_draft(self, state='PREPARE_FOR_SUBMISSION'):
        record = {'type': 'appStoreVersions', 'id': 'draft', 'attributes': {
            'platform': 'TV_OS', 'versionString': '3.0.50', 'appVersionState': state,
        }}
        self.api.items.side_effect = [[], [record], [{**self.exact, 'attributes': self.build}]]

    def test_update_previous_draft_and_attach_build_in_one_request(self):
        self.previous_draft()
        draft_path = '/v1/appStoreVersions/draft'

        def request(path, body=None, *, method=None):
            if path != draft_path:
                return self.request(path, body, method=method)
            if method == 'PATCH':
                self.assertEqual(body, {'data': {
                    'type': 'appStoreVersions', 'id': 'draft', 'attributes': {'versionString': '3.0.51'},
                    'relationships': {'build': {'data': self.exact}},
                }})
                self.relationships = {'data': self.exact}
            return {'data': {'type': 'appStoreVersions', 'id': 'draft', 'attributes': self.draft}}

        self.api.request.side_effect = request
        receipt = review.prepare(self.api, 'TV_OS', '3.0.51', '210', previous_draft='3.0.50')
        self.assertEqual(receipt['app_store_version_id'], 'draft')
        self.assertEqual(receipt['previous_draft_version'], '3.0.50')
        self.assertTrue(receipt['changed'])
        patches = [call for call in self.api.request.call_args_list if call.kwargs.get('method') == 'PATCH']
        self.assertEqual([call.args[0] for call in patches], [draft_path])

    def test_previous_draft_in_review_is_preserved(self):
        self.previous_draft(state='WAITING_FOR_REVIEW')
        with self.assertRaisesRegex(ValueError, 'editable previous draft'):
            review.prepare(self.api, 'TV_OS', '3.0.51', '210', previous_draft='3.0.50')
        self.assert_no_patch()

    def test_previous_draft_is_preserved_until_new_build_is_valid(self):
        self.previous_draft()
        self.build['processingState'] = 'PROCESSING'
        with self.assertRaisesRegex(ValueError, 'VALID and unexpired'):
            review.prepare(self.api, 'TV_OS', '3.0.51', '210', previous_draft='3.0.50')
        self.assert_no_patch()

    def test_ready_previous_draft_rollover_removes_only_its_exact_review_item(self):
        record = {'type': 'appStoreVersions', 'id': 'draft', 'attributes': {
            'platform': 'TV_OS', 'versionString': '3.0.50', 'appVersionState': 'READY_FOR_REVIEW',
        }}
        submission = {'type': 'reviewSubmissions', 'id': 'review-id', 'attributes': {
            'platform': 'TV_OS', 'state': 'READY_FOR_REVIEW', 'submittedDate': None,
        }}
        item = {'type': 'reviewSubmissionItems', 'id': 'review-item',
                'attributes': {'state': 'READY_FOR_REVIEW'},
                'relationships': {'appStoreVersion': {'data': {'type': 'appStoreVersions', 'id': 'draft'}}}}
        self.api.items.side_effect = [[], [record], [{**self.exact, 'attributes': self.build}],
                                      [submission], [item], []]
        draft_path = '/v1/appStoreVersions/draft'
        updated = False

        def request(path, body=None, *, method=None):
            nonlocal updated
            if path == '/v1/reviewSubmissionItems/review-item':
                self.assertEqual(method, 'DELETE')
                return {}
            if path == draft_path and method == 'PATCH':
                self.assertEqual(body, {'data': {
                    'type': 'appStoreVersions', 'id': 'draft', 'attributes': {'versionString': '3.0.51'},
                    'relationships': {'build': {'data': self.exact}},
                }})
                updated = True
                self.relationships = {'data': self.exact}
                return {'data': {'type': 'appStoreVersions', 'id': 'draft', 'attributes': {
                    'platform': 'TV_OS', 'versionString': '3.0.51', 'appVersionState': 'PREPARE_FOR_SUBMISSION',
                }}}
            if path == draft_path and method is None:
                version = '3.0.51' if updated else '3.0.50'
                return {'data': {'type': 'appStoreVersions', 'id': 'draft', 'attributes': {
                    'platform': 'TV_OS', 'versionString': version, 'appVersionState': 'PREPARE_FOR_SUBMISSION',
                }}}
            return self.request(path, body, method=method)

        self.api.request.side_effect = request
        receipt = review.prepare(self.api, 'TV_OS', '3.0.51', '210', previous_draft='3.0.50')
        self.assertEqual(receipt['previous_draft_version'], '3.0.50')
        calls = self.api.request.call_args_list
        deletes = [call for call in calls if call.kwargs.get('method') == 'DELETE']
        self.assertEqual([call.args[0] for call in deletes], ['/v1/reviewSubmissionItems/review-item'])
        patches = [call for call in calls if call.kwargs.get('method') == 'PATCH']
        self.assertEqual([call.args[0] for call in patches], [draft_path])
        self.assertLess(calls.index(deletes[0]), calls.index(patches[0]))
        self.assertFalse(any(call.args[0] == draft_path and call.kwargs.get('method') == 'DELETE'
                             for call in calls))

    def test_ready_previous_draft_invalid_build_never_deletes_review_item(self):
        record = {'type': 'appStoreVersions', 'id': 'draft', 'attributes': {
            'platform': 'TV_OS', 'versionString': '3.0.50', 'appVersionState': 'READY_FOR_REVIEW',
        }}
        self.api.items.side_effect = [[], [record], [{**self.exact, 'attributes': {
            **self.build, 'processingState': 'PROCESSING'}}]]
        with self.assertRaisesRegex(ValueError, 'VALID and unexpired'):
            review.prepare(self.api, 'TV_OS', '3.0.51', '210', previous_draft='3.0.50')
        self.assertFalse(any(call.kwargs.get('method') == 'DELETE' for call in self.api.request.call_args_list))

    def test_ready_previous_draft_wrong_platform_build_never_deletes_review_item(self):
        record = {'type': 'appStoreVersions', 'id': 'draft', 'attributes': {
            'platform': 'TV_OS', 'versionString': '3.0.50', 'appVersionState': 'READY_FOR_REVIEW',
        }}
        wrong = {'id': 'phone-build', 'type': 'builds', 'attributes': self.build}
        self.api.items.side_effect = [[], [record], [wrong]]
        with self.assertRaisesRegex(ValueError, 'exactly one matching Apple builds resource'):
            review.prepare(self.api, 'TV_OS', '3.0.51', '210', previous_draft='3.0.50')
        self.assertFalse(any(call.kwargs.get('method') == 'DELETE' for call in self.api.request.call_args_list))

    def test_ready_previous_draft_nonmatching_item_never_deletes(self):
        record = {'type': 'appStoreVersions', 'id': 'draft', 'attributes': {
            'platform': 'TV_OS', 'versionString': '3.0.50', 'appVersionState': 'READY_FOR_REVIEW',
        }}
        submission = {'type': 'reviewSubmissions', 'id': 'review-id', 'attributes': {
            'platform': 'TV_OS', 'state': 'READY_FOR_REVIEW', 'submittedDate': None,
        }}
        item = {'type': 'reviewSubmissionItems', 'id': 'foreign-item',
                'attributes': {'state': 'READY_FOR_REVIEW'},
                'relationships': {'appStoreVersion': {'data': {'type': 'appStoreVersions', 'id': 'other'}}}}
        self.api.items.side_effect = [[], [record], [{**self.exact, 'attributes': self.build}], [submission], [item]]
        with self.assertRaisesRegex(ValueError, 'exactly one unsent platform review submission'):
            review.prepare(self.api, 'TV_OS', '3.0.51', '210', previous_draft='3.0.50')
        self.assertFalse(any(call.kwargs.get('method') == 'DELETE' for call in self.api.request.call_args_list))

    def test_ready_previous_draft_in_review_never_deletes(self):
        record = {'type': 'appStoreVersions', 'id': 'draft', 'attributes': {
            'platform': 'TV_OS', 'versionString': '3.0.50', 'appVersionState': 'READY_FOR_REVIEW',
        }}
        submission = {'type': 'reviewSubmissions', 'id': 'review-id', 'attributes': {
            'platform': 'TV_OS', 'state': 'IN_REVIEW', 'submittedDate': '2026-11-25T00:00:00Z',
        }}
        item = {'type': 'reviewSubmissionItems', 'id': 'review-item',
                'attributes': {'state': 'READY_FOR_REVIEW'},
                'relationships': {'appStoreVersion': {'data': {'type': 'appStoreVersions', 'id': 'draft'}}}}
        self.api.items.side_effect = [[], [record], [{**self.exact, 'attributes': self.build}], [submission], [item]]
        with self.assertRaisesRegex(ValueError, 'submitted or non-ready'):
            review.prepare(self.api, 'TV_OS', '3.0.51', '210', previous_draft='3.0.50')
        self.assertFalse(any(call.kwargs.get('method') == 'DELETE' for call in self.api.request.call_args_list))

    def test_existing_target_draft_takes_priority(self):
        self.relationships = {'data': self.exact}
        receipt = review.prepare(self.api, 'TV_OS', '3.0.51', '210', previous_draft='3.0.50')
        self.assertFalse(receipt['changed'])
        self.assertNotIn('previous_draft_version', receipt)
        self.assert_no_patch()

    def test_preserve_in_review_draft(self):
        self.draft['appVersionState'] = 'WAITING_FOR_REVIEW'
        with self.assertRaisesRegex(ValueError, 'no longer an editable review draft'):
            review.prepare(self.api, 'TV_OS', '3.0.51', '210')
        self.assert_no_patch()

    def test_refuse_build_still_processing(self):
        self.build['processingState'] = 'PROCESSING'
        with self.assertRaisesRegex(ValueError, 'VALID and unexpired'):
            review.prepare(self.api, 'TV_OS', '3.0.51', '210')
        self.assert_no_patch()

    def test_already_attached_does_not_change_relationship(self):
        self.relationships = {'data': self.exact}
        self.assertFalse(review.prepare(self.api, 'TV_OS', '3.0.51', '210')['changed'])
        self.assert_no_patch()

    def test_rejected_version_can_receive_a_replacement_build_without_submission(self):
        self.draft['appVersionState'] = 'REJECTED'
        receipt = review.prepare(self.api, 'TV_OS', '3.0.51', '210')
        self.assertEqual(receipt['observed_draft_state'], 'REJECTED')
        self.assertTrue(receipt['changed'])
        self.api.request.assert_any_call(self.relationship, {'data': self.exact}, method='PATCH')
        self.assertNotIn('submission_outcome', receipt)

    def test_inspect_reports_gaps_without_attaching_a_build(self):
        self.api.items.side_effect = [
            *tuple(self.api.items.side_effect),
            [{'id': 'en-id', 'attributes': {'locale': 'en-US', 'description': 'Media player'}}],
            [{'attributes': {'placementGroup': 'TV', 'placementType': 'APP_SCREENSHOT', 'state': 'APPROVED'}}],
            [{'attributes': {'productId': 'pleazyng_lifetime_unlock', 'state': 'READY_TO_SUBMIT'}}],
            [{'type': 'reviewSubmissions', 'id': 'review-id',
              'attributes': {'platform': 'TV_OS', 'state': 'READY_FOR_REVIEW', 'submittedDate': None}}],
            [{'type': 'reviewSubmissionItems', 'attributes': {'state': 'READY_FOR_REVIEW'},
              'relationships': {'appStoreVersion': {'data': {'type': 'appStoreVersions', 'id': 'draft'}}}}],
        ]
        receipt = review.prepare(self.api, 'TV_OS', '3.0.51', '210', inspect_only=True)
        self.assertFalse(receipt['exact_build_attached'])
        self.assertFalse(receipt['changed'])
        self.assertEqual(receipt['localizations'][0]['screenshots'], [{'group': 'TV', 'state': 'APPROVED'}])
        self.assertEqual(receipt['purchases'][0]['state'], 'READY_TO_SUBMIT')
        self.assertEqual(receipt['review_submissions'][0]['state'], 'READY_FOR_REVIEW')
        self.assertTrue(receipt['review_submissions'][0]['items'][0]['exact_app_version'])
        self.assertEqual(receipt['app_review_detail'], {
            'contact_complete': True, 'demo_account_required': False, 'notes_present': True,
        })
        self.assertNotIn('test@example.invalid', str(receipt))
        self.assert_no_patch()

    def assert_no_patch(self):
        self.assertFalse(any(call.kwargs.get('method') == 'PATCH' for call in self.api.request.call_args_list))


class AddVersionForReviewTests(unittest.TestCase):
    def setUp(self):
        self.api = Mock()
        self.version_link = {'type': 'appStoreVersions', 'id': 'tv-version'}
        self.item = {'type': 'reviewSubmissionItems', 'id': 'review-item',
                     'attributes': {'state': 'READY_FOR_REVIEW'},
                     'relationships': {'appStoreVersion': {'data': self.version_link}}}
        self.submission = {'type': 'reviewSubmissions', 'id': 'review-id',
                           'attributes': {'platform': 'TV_OS', 'state': 'READY_FOR_REVIEW', 'submittedDate': None}}
        self.listing = {'locale': 'en-US', 'description_present': True, 'support_url_present': True,
                        'screenshots': [{'group': 'TV_PROFILE', 'state': 'ACTIVE'}]}
        self.receipt = {'exact_build_attached': True, 'observed_draft_state': 'PREPARE_FOR_SUBMISSION',
                        'app_store_version_id': 'tv-version', 'localizations': [self.listing],
                        'app_review_detail': {'contact_complete': True}}

    def test_add_exact_version_to_editable_review_without_submitting(self):
        self.api.items.side_effect = [[], [], [self.item]]
        self.api.request.side_effect = [{'data': self.submission}, {'data': self.item}]
        with patch.object(review, 'prepare', return_value=self.receipt):
            receipt = review.add_version_for_review(self.api, 'TV_OS', '3.0.51', '210')
        self.assertEqual(receipt['review_item_state'], 'READY_FOR_REVIEW')
        creation, addition = self.api.request.call_args_list
        self.assertEqual(creation.args[0], '/v1/reviewSubmissions')
        self.assertEqual(addition.args[0], '/v1/reviewSubmissionItems')
        self.assertEqual(addition.args[1]['data']['relationships']['appStoreVersion']['data'], self.version_link)

    def test_existing_exact_review_item_is_reused(self):
        self.receipt['observed_draft_state'] = 'READY_FOR_REVIEW'
        self.api.items.side_effect = [[self.submission], [self.item]]
        with patch.object(review, 'prepare', return_value=self.receipt):
            receipt = review.add_version_for_review(self.api, 'TV_OS', '3.0.51', '210')
        self.assertEqual(receipt['review_item_id'], 'review-item')
        self.api.request.assert_not_called()

    def test_existing_empty_draft_without_platform_is_reused(self):
        self.submission['attributes']['platform'] = None
        self.api.items.side_effect = [[self.submission], [], [self.item]]
        self.api.request.return_value = {'data': self.item}
        with patch.object(review, 'prepare', return_value=self.receipt):
            receipt = review.add_version_for_review(self.api, 'TV_OS', '3.0.51', '210')
        self.assertEqual(receipt['review_submission_id'], 'review-id')
        self.assertEqual(self.api.request.call_args.args[0], '/v1/reviewSubmissionItems')
        self.api.request.assert_called_once()

    def test_stop_before_creating_a_draft_when_screenshot_missing(self):
        self.listing['screenshots'] = []
        with patch.object(review, 'prepare', return_value=self.receipt):
            with self.assertRaisesRegex(ValueError, 'requires active screenshots'):
                review.add_version_for_review(self.api, 'TV_OS', '3.0.51', '210')
        self.api.items.assert_not_called()
        self.api.request.assert_not_called()


    def test_occupied_unassigned_draft_is_left_alone(self):
        foreign = {**self.submission, 'id': 'foreign', 'attributes': {
            **self.submission['attributes'], 'platform': None,
        }}
        self.api.items.side_effect = [[foreign], [{'type': 'reviewSubmissionItems'}], [], [self.item]]
        self.api.request.side_effect = [{'data': self.submission}, {'data': self.item}]
        with patch.object(review, 'prepare', return_value=self.receipt):
            result = review.add_version_for_review(self.api, 'TV_OS', '3.0.51', '210')
        self.assertEqual(result['review_submission_id'], 'review-id')
        self.assertEqual(self.api.request.call_args_list[0].args[0], '/v1/reviewSubmissions')


class SubmitAppleReviewTests(unittest.TestCase):
    approved = {product: 'APPROVED' for product in review.PURCHASES}

    def test_submits_the_exact_app_version_after_first_purchase_approval(self):
        api = Mock()
        receipt = {'exact_build_attached': True, 'observed_draft_state': 'PREPARE_FOR_SUBMISSION',
                   'release_type': 'AFTER_APPROVAL', 'app_store_version_id': 'ios-version',
                   'app_review_detail': {'notes_present': True}}
        expected = {'type': 'appStoreVersions', 'id': 'ios-version'}
        item = {'type': 'reviewSubmissionItems', 'id': 'item',
                'attributes': {'state': 'READY_FOR_REVIEW'},
                'relationships': {'appStoreVersion': {'data': expected}}}
        api.items.return_value = [item]
        api.request.side_effect = [{}, {'data': {'type': 'reviewSubmissions', 'id': 'review-id',
            'attributes': {'platform': 'IOS', 'state': 'WAITING_FOR_REVIEW', 'submittedDate': 'date'}}}]
        with patch.object(review, 'prepare', return_value=receipt), \
             patch.object(review, 'add_version_for_review', return_value={**receipt, 'review_submission_id': 'review-id'}), \
             patch.object(review, 'purchase_states', return_value=self.approved):
            result = review.submit_for_review(api, 'IOS', '3.0.51', '210')
        self.assertEqual(result['verified_review_state'], 'WAITING_FOR_REVIEW')
        self.assertEqual(api.request.call_args_list[0].args[1]['data']['attributes'], {'submitted': True})

    def test_first_purchase_must_go_through_console(self):
        api = Mock()
        with patch.object(review, 'purchase_states', return_value={'pleazyng_7_day_trial': 'READY_TO_SUBMIT'}):
            with self.assertRaisesRegex(ValueError, 'submitted with the app version in App Store Connect'):
                review.submit_for_review(api, 'IOS', '3.0.51', '210')
        api.request.assert_not_called()

    def test_other_platform_can_submit_while_first_purchases_are_waiting_for_review(self):
        api = Mock()
        receipt = {'exact_build_attached': True, 'observed_draft_state': 'PREPARE_FOR_SUBMISSION',
                   'release_type': 'AFTER_APPROVAL', 'app_store_version_id': 'mac-version',
                   'app_review_detail': {'notes_present': True}}
        expected = {'type': 'appStoreVersions', 'id': 'mac-version'}
        item = {'type': 'reviewSubmissionItems', 'id': 'item',
                'attributes': {'state': 'READY_FOR_REVIEW'},
                'relationships': {'appStoreVersion': {'data': expected}}}
        api.items.return_value = [item]
        api.request.side_effect = [{}, {'data': {'type': 'reviewSubmissions', 'id': 'review-id',
            'attributes': {'platform': 'MAC_OS', 'state': 'WAITING_FOR_REVIEW', 'submittedDate': 'date'}}}]
        submitted_products = {product: 'WAITING_FOR_REVIEW' for product in review.PURCHASES}
        with patch.object(review, 'prepare', return_value=receipt), \
             patch.object(review, 'add_version_for_review', return_value={**receipt, 'review_submission_id': 'review-id'}), \
             patch.object(review, 'purchase_states', return_value=submitted_products):
            result = review.submit_for_review(api, 'MAC_OS', '3.0.52', '213')
        self.assertEqual(result['verified_review_state'], 'WAITING_FOR_REVIEW')
        self.assertEqual(api.request.call_args_list[0].args[1]['data']['attributes'], {'submitted': True})

    def test_other_platform_can_submit_before_first_ios_purchases(self):
        api = Mock()
        receipt = {'exact_build_attached': True, 'observed_draft_state': 'PREPARE_FOR_SUBMISSION',
                   'release_type': 'AFTER_APPROVAL', 'app_store_version_id': 'tv-version',
                   'app_review_detail': {'notes_present': True}}
        item = {'type': 'reviewSubmissionItems', 'id': 'item',
                'attributes': {'state': 'READY_FOR_REVIEW'},
                'relationships': {'appStoreVersion': {'data': {'type': 'appStoreVersions', 'id': 'tv-version'}}}}
        api.items.return_value = [item]
        api.request.side_effect = [{}, {'data': {'type': 'reviewSubmissions', 'id': 'review-id',
            'attributes': {'platform': 'TV_OS', 'state': 'WAITING_FOR_REVIEW', 'submittedDate': 'date'}}}]
        pending_products = {product: 'READY_TO_SUBMIT' for product in review.PURCHASES}
        with patch.object(review, 'prepare', return_value=receipt), \
             patch.object(review, 'add_version_for_review', return_value={**receipt, 'review_submission_id': 'review-id'}), \
             patch.object(review, 'purchase_states', return_value=pending_products):
            result = review.submit_for_review(api, 'TV_OS', '3.0.52', '214')
        self.assertEqual(result['verified_review_state'], 'WAITING_FOR_REVIEW')
        self.assertEqual(api.request.call_args_list[0].args[1]['data']['attributes'], {'submitted': True})

    def test_in_review_version_is_observed_without_additional_mutations(self):
        receipt = {'exact_build_attached': True, 'observed_draft_state': 'IN_REVIEW'}
        api = Mock()
        with patch.object(review, 'prepare', return_value=receipt), \
             patch.object(review, 'purchase_states', return_value=self.approved):
            self.assertEqual(review.submit_for_review(api, 'IOS', '3.0.51', '210')['submission_outcome'],
                             'already_submitted')
        api.request.assert_not_called()

    def test_new_version_is_rejected_when_first_release_is_still_rejected(self):
        api = Mock()
        api.items.return_value = [{'type': 'appStoreVersions', 'attributes': {
            'platform': 'TV_OS', 'versionString': '3.0.52', 'appVersionState': 'REJECTED',
        }}]
        with self.assertRaisesRegex(ValueError, 'existing rejected first-release version'):
            review.eligible_previous_version(api, 'TV_OS', '3.0.54')
        api.request.assert_not_called()

    def test_version_inventory_filters_all_platform_states_locally(self):
        rejected = {'id': 'rejected-version', 'type': 'appStoreVersions', 'attributes': {
            'platform': 'TV_OS', 'versionString': '3.0.54', 'appVersionState': 'REJECTED',
        }}
        other = {'id': 'other-version', 'type': 'appStoreVersions', 'attributes': {
            'platform': 'TV_OS', 'versionString': '3.0.52', 'appVersionState': 'REJECTED',
        }}
        api = Mock()
        api.items.return_value = [other, rejected]

        self.assertEqual(review.version_records(api, 'TV_OS', '3.0.54'), [rejected])
        self.assertEqual(api.items.call_args.args[0], f'/v1/apps/{review.APP_ID}/appStoreVersions?filter%5Bplatform%5D=TV_OS')

    def test_initial_version_is_allowed_when_platform_has_no_prior_versions(self):
        api = Mock()
        api.items.return_value = []
        self.assertIsNone(review.eligible_previous_version(api, 'TV_OS', '3.0.54'))

    def test_new_store_version_uses_latest_live_even_if_a_newer_version_was_rejected(self):
        live = {'id': 'live-version', 'type': 'appStoreVersions', 'attributes': {
            'platform': 'TV_OS', 'versionString': '3.0.51', 'appVersionState': 'READY_FOR_DISTRIBUTION',
            'copyright': '2026 Pleazyng',
        }}
        rejected = {'id': 'rejected-version', 'type': 'appStoreVersions', 'attributes': {
            'platform': 'TV_OS', 'versionString': '3.0.52', 'appVersionState': 'REJECTED',
        }}
        api = Mock()
        api.items.return_value = [live, rejected]

        self.assertIs(review.eligible_previous_version(api, 'TV_OS', '3.0.54'), live)

        api.request.assert_not_called()

    def test_withdrawn_first_purchase_version_can_be_resubmitted(self):
        product_id = 'pleazyng_7_day_trial'
        product = {'id': 'purchase-id', 'type': 'inAppPurchases', 'attributes': {
            'productId': product_id, 'inAppPurchaseType': 'NON_CONSUMABLE', 'state': 'READY_TO_SUBMIT',
        }}
        withdrawn = {'id': 'withdrawn-version', 'type': 'inAppPurchaseVersions', 'attributes': {
            'state': 'DEVELOPER_REJECTED',
        }}
        api = Mock()
        api.items.side_effect = [[product], [withdrawn]]

        result = review.initial_purchase_versions(api, [product_id])

        self.assertEqual(result, [{
            'product_id': product_id,
            'product_state': 'READY_TO_SUBMIT',
            'product_version_id': 'withdrawn-version',
            'version_state': 'DEVELOPER_REJECTED',
        }])
        api.request.assert_not_called()
