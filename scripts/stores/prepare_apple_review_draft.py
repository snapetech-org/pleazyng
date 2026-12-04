#!/usr/bin/env python3
"""Prepare one valid, already uploaded App Store build for review."""

import argparse
import json
from pathlib import Path
import re
import tempfile
from urllib.parse import urlencode

from build_apple_store_archive import AppleProfileAPI, BUNDLE, _apple_api_token


APP_ID = '6826955231'
PLATFORMS = ('IOS', 'MAC_OS', 'TV_OS')
PURCHASES = {'pleazyng_7_day_trial', 'pleazyng_lifetime_unlock'}
REVIEWING_OR_RELEASED = {
    'WAITING_FOR_REVIEW', 'IN_REVIEW', 'ACCEPTED', 'PENDING_APPLE_RELEASE',
    'READY_FOR_DISTRIBUTION', 'READY_FOR_SALE', 'PROCESSING_FOR_DISTRIBUTION',
}
EDITABLE = {'PREPARE_FOR_SUBMISSION', 'READY_FOR_REVIEW'}
MUTABLE_VERSION_STATES = EDITABLE | {'REJECTED', 'DEVELOPER_REJECTED', 'METADATA_REJECTED'}
LIVE = {'READY_FOR_DISTRIBUTION', 'READY_FOR_SALE'}


REQUIRED_SCREENSHOT_GROUPS = {
    'IOS': {'IPHONE_DYNAMIC_ISLAND_MEDIUM_PROFILE', 'IPAD_13_PROFILE'},
    'MAC_OS': {'MAC_PROFILE'},
    'TV_OS': {'TV_PROFILE'},
}


def exact_record(records, kind, matches):
    selected = [record for record in records if record.get('type') == kind and matches(record['attributes'])]
    if len(selected) != 1 or not re.fullmatch(r'[A-Za-z0-9-]{1,100}', selected[0].get('id', '')):
        raise ValueError(f'Expected exactly one matching Apple {kind} resource')
    return selected[0]


def version_records(api, platform, version):
    # App Store Connect can return an empty filtered page for a version that is
    # already present on the platform. Filter the complete paginated platform
    # inventory locally so a rejected or otherwise noneditable version is never
    # mistaken for a missing version and recreated (which Apple rejects with 409).
    return [entry for entry in platform_versions(api, platform)
            if entry['attributes'].get('versionString') == version]


def exact_version(records, platform, version):
    return exact_record(records, 'appStoreVersions',
                        lambda attrs: attrs.get('platform') == platform and attrs.get('versionString') == version)


def version_state(draft):
    return draft['attributes'].get('appVersionState') or draft['attributes'].get('appStoreState')


def rollover_ready_review_draft(api, platform, draft):
    """Remove exactly one unsent review item so Apple can edit this version again."""
    version_link = {'type': 'appStoreVersions', 'id': draft['id']}
    submissions = api.items(f'/v1/apps/{APP_ID}/reviewSubmissions')
    matching = []
    blocked = []
    for submission in submissions:
        if submission.get('type') != 'reviewSubmissions':
            continue
        attributes = submission.get('attributes')
        if not isinstance(attributes, dict) or attributes.get('platform') != platform:
            continue
        submission_id = submission.get('id', '')
        if not re.fullmatch(r'[A-Za-z0-9-]{1,100}', submission_id):
            raise ValueError('Apple returned an invalid review submission resource')
        items = draft_review_items(api, submission_id)
        exact_items = [item for item in items
                       if item.get('relationships', {}).get('appStoreVersion', {}).get('data') == version_link]
        if not exact_items:
            continue
        if len(exact_items) != 1:
            raise ValueError('Apple returned multiple review items for the previous app version')
        item = exact_record(exact_items, 'reviewSubmissionItems', lambda attrs: True)
        eligible = (attributes.get('state') == 'READY_FOR_REVIEW'
                    and attributes.get('submittedDate') is None
                    and item['attributes'].get('state') == 'READY_FOR_REVIEW')
        if eligible:
            matching.append((submission, item))
        else:
            blocked.append((submission, item))
    if blocked:
        raise ValueError('The previous app version belongs to a submitted or non-ready Apple review submission')
    if len(matching) != 1:
        raise ValueError('Expected exactly one unsent platform review submission for the previous app version')

    submission, item = matching[0]
    item_path = f'/v1/reviewSubmissionItems/{item["id"]}'
    api.request(item_path, method='DELETE')
    remaining = draft_review_items(api, submission['id'])
    if any(entry.get('relationships', {}).get('appStoreVersion', {}).get('data') == version_link
           for entry in remaining):
        raise ValueError('Apple did not remove the exact previous review item')

    refreshed = api.request(f'/v1/appStoreVersions/{draft["id"]}')['data']
    refreshed = exact_version([refreshed], platform, draft['attributes']['versionString'])
    if version_state(refreshed) not in EDITABLE:
        raise ValueError('Apple did not return the previous app version to an editable review draft')
    return refreshed


def platform_versions(api, platform):
    filters = urlencode({'filter[platform]': platform})
    return [entry for entry in api.items(f'/v1/apps/{APP_ID}/appStoreVersions?{filters}')
            if entry.get('type') == 'appStoreVersions' and entry['attributes'].get('platform') == platform]


def version_key(version):
    if not re.fullmatch(r'[0-9]+(?:\.[0-9]+){0,2}', version):
        raise ValueError('Apple returned a nonnumeric app version')
    parts = tuple(map(int, version.split('.')))
    return parts + (0,) * (3 - len(parts))


def eligible_previous_version(api, platform, version):
    versions = platform_versions(api, platform)
    live_versions = [entry for entry in versions if version_state(entry) in LIVE]
    current = max(live_versions,
                  key=lambda entry: version_key(entry['attributes']['versionString']), default=None)
    if not current:
        if versions:
            raise ValueError('Update the existing rejected first-release version; App Store Connect will not create a newer version before one is live')
        return None
    if version_key(version) <= version_key(current['attributes']['versionString']):
        raise ValueError('Apple will only receive a release newer than the live version')
    return current


def prepare(api, platform, version, build_number, *, inspect_only=False, previous_draft=None,
            create_update=False):
    if previous_draft is not None and (
        inspect_only or not re.fullmatch(r'[0-9]+\.[0-9]+\.[0-9]+', previous_draft)
        or tuple(map(int, previous_draft.split('.'))) >= tuple(map(int, version.split('.')))
    ):
        raise ValueError('The previous draft must name an earlier stable version and request an attachment')

    app = api.request(f'/v1/apps/{APP_ID}').get('data', {})
    if (app.get('type') != 'apps' or app.get('id') != APP_ID
            or app.get('attributes', {}).get('bundleId') != BUNDLE):
        raise ValueError('App Store Connect returned an unexpected app')

    drafts = version_records(api, platform, version)
    replace_draft = not drafts and previous_draft is not None
    new_version = None
    create_version = False
    if not drafts and create_update:
        new_version = eligible_previous_version(api, platform, version)
        create_version = True
        draft = None
    elif replace_draft:
        draft = exact_version(version_records(api, platform, previous_draft), platform, previous_draft)
        if version_state(draft) not in {'PREPARE_FOR_SUBMISSION', 'READY_FOR_REVIEW'}:
            raise ValueError('Only an editable previous draft can be updated')
    else:
        draft = exact_version(drafts, platform, version)
    build_filters = urlencode({'filter[app]': APP_ID, 'filter[version]': build_number,
                               'filter[preReleaseVersion.version]': version})
    builds = []
    for candidate in api.items(f'/v1/builds?{build_filters}'):
        candidate_id = candidate.get('id', '')
        if candidate.get('type') != 'builds' or not re.fullmatch(r'[A-Za-z0-9-]{1,100}', candidate_id):
            raise ValueError('Unexpected build resource in the App Store Connect response')
        train = api.request(f'/v1/builds/{candidate_id}/preReleaseVersion')['data']
        if (train.get('type') == 'preReleaseVersions' and train['attributes'].get('platform') == platform
                and train['attributes'].get('version') == version):
            builds.append(candidate)
    build = exact_record(builds, 'builds', lambda data: data.get('version') == build_number)
    if build['attributes'].get('processingState') != 'VALID' or build['attributes'].get('expired') is not False:
        raise ValueError('The exact uploaded build must be VALID and unexpired')

    expected = {'type': 'builds', 'id': build['id']}
    if create_version:
        attributes = {'platform': platform, 'versionString': version, 'releaseType': 'AFTER_APPROVAL'}
        if new_version and (copyright_text := new_version['attributes'].get('copyright')):
            attributes['copyright'] = copyright_text
        resource = api.request('/v1/appStoreVersions', {'data': {
            'type': 'appStoreVersions', 'attributes': attributes,
            'relationships': {'app': {'data': {'type': 'apps', 'id': APP_ID}}},
        }})['data']
        draft = exact_version([resource], platform, version)
    draft_path = f'/v1/appStoreVersions/{draft["id"]}'
    relationship = f'{draft_path}/relationships/build'
    if replace_draft:
        if version_state(draft) == 'READY_FOR_REVIEW':
            draft = rollover_ready_review_draft(api, platform, draft)
        api.request(draft_path, {'data': {
            'type': 'appStoreVersions', 'id': draft['id'], 'attributes': {'versionString': version},
            'relationships': {'build': {'data': expected}},
        }}, method='PATCH')
        updated = exact_version([api.request(draft_path)['data']], platform, version)
        if updated['id'] != draft['id']:
            raise ValueError('Apple did not retain the updated version on the same draft')
        draft = updated
    attached = api.request(relationship)['data']
    if replace_draft and attached != expected:
        raise ValueError('Apple did not retain the exact build on the updated draft')
    state = version_state(draft)
    changed = attached != expected
    if changed and not inspect_only:
        if state not in MUTABLE_VERSION_STATES:
            raise ValueError('The exact store version is no longer an editable review draft')
        api.request(relationship, {'data': expected}, method='PATCH')
        if api.request(relationship)['data'] != expected:
            raise ValueError('Apple did not retain the exact draft build attachment')
    receipt = {'app_id': APP_ID, 'platform': platform, 'version': version, 'build_number': build_number,
               'app_store_version_id': draft['id'], 'asc_build_id': build['id'],
               'observed_draft_state': state, 'release_type': draft['attributes'].get('releaseType'),
               'changed': (changed or replace_draft or create_version) and not inspect_only}
    if replace_draft:
        receipt['previous_draft_version'] = previous_draft
    if inspect_only:
        receipt['exact_build_attached'] = not changed
        receipt.update(inspect_review(api, draft['id'], platform))
    return receipt


def inspect_review(api, draft_id, platform):
    contact_fields = ('contactFirstName', 'contactLastName', 'contactPhone', 'contactEmail')
    review_fields = (*contact_fields, 'demoAccountRequired', 'notes')
    query = urlencode({'include': 'appStoreReviewDetail', 'fields[appStoreVersions]': 'appStoreReviewDetail',
                       'fields[appStoreReviewDetails]': ','.join(review_fields)})
    version = api.request(f'/v1/appStoreVersions/{draft_id}?{query}')
    details = next((item['attributes'] for item in version.get('included', [])
                    if item['type'] == 'appStoreReviewDetails'), {})
    # Workflow receipts only record readiness. Keep contact information and notes in Apple.
    review_detail = {
        'contact_complete': all(bool(details.get(field)) for field in contact_fields),
        'demo_account_required': details.get('demoAccountRequired'),
        'notes_present': bool(details.get('notes')),
    }
    localizations = []
    for locale in api.items(f'/v1/appStoreVersions/{draft_id}/appStoreVersionLocalizations'):
        metadata = locale['attributes']
        placements = api.items(f'/v1/appStoreVersionLocalizations/{locale["id"]}/placements')
        screenshots = []
        for item in placements:
            if item['attributes'].get('placementType') != 'APP_SCREENSHOT':
                continue
            screenshot = {'group': item['attributes'].get('placementGroup'),
                          'state': item['attributes'].get('state')}
            if placement_id := item.get('id'):
                placement = api.request(f'/v1/appAssetLibraryPlacements/{placement_id}?include=image')
                image = next((entry['attributes'] for entry in placement.get('included', [])
                              if entry.get('type') == 'appAssetLibraryImages'), {})
                screenshot.update(id=placement_id, image_file=image.get('fileName'),
                                  image_reference=image.get('referenceName'))
            screenshots.append(screenshot)
        localizations.append({
            'id': locale['id'],
            'locale': metadata.get('locale'),
            'description_present': bool(metadata.get('description')),
            'support_url_present': bool(metadata.get('supportUrl')),
            'screenshots': screenshots,
        })
    purchases = api.items(f'/v1/apps/{APP_ID}/inAppPurchasesV2')
    purchase_states = [
        {key: product['attributes'].get(key) for key in ('productId', 'inAppPurchaseType', 'state')}
        for product in purchases
        if product['attributes'].get('productId') in PURCHASES
    ]
    submissions = []
    for submission in api.items(f'/v1/apps/{APP_ID}/reviewSubmissions'):
        attributes = submission['attributes']
        if attributes.get('platform') not in {None, platform}:
            continue
        summary = {key: attributes.get(key) for key in ('platform', 'state', 'submittedDate')}
        if summary['state'] == 'READY_FOR_REVIEW':
            validated = exact_record([submission], 'reviewSubmissions', lambda _: True)
            items = api.items(f'/v1/reviewSubmissions/{validated["id"]}/items?include=appStoreVersion')
            summary['items'] = [review_item_summary(item, draft_id) for item in items]
        submissions.append(summary)
    return {'localizations': localizations, 'app_review_detail': review_detail,
            'purchases': purchase_states, 'review_submissions': submissions}


def review_item_summary(item, draft_id):
    links = {key: value.get('data') for key, value in item.get('relationships', {}).items() if isinstance(value, dict)}
    return {'type': item.get('type'), 'state': item.get('attributes', {}).get('state'),
            'relations': sorted(links),
            'related_resources': {key: link.get('type') for key, link in links.items() if isinstance(link, dict)},
            'exact_app_version': links.get('appStoreVersion') == {'type': 'appStoreVersions', 'id': draft_id}}


def app_version_link(receipt):
    return {'type': 'appStoreVersions', 'id': receipt['app_store_version_id']}


def draft_review_items(api, submission_id):
    return api.items(f'/v1/reviewSubmissions/{submission_id}/items?include=appStoreVersion,inAppPurchaseVersion')


def release_rejected_app_version(api, platform, version_link):
    """Require App Store Connect to release a rejected item from its unresolved submission."""
    matches = []
    for submission in api.items(f'/v1/apps/{APP_ID}/reviewSubmissions'):
        attrs = submission.get('attributes', {})
        if attrs.get('platform') not in {None, platform} or attrs.get('state') != 'UNRESOLVED_ISSUES':
            continue
        items = draft_review_items(api, submission['id'])
        attached = [item for item in items
                    if item.get('attributes', {}).get('state') != 'REMOVED'
                    and item.get('relationships', {}).get('appStoreVersion', {}).get('data') == version_link]
        if len(attached) > 1:
            raise ValueError('Apple returned multiple rejected items for this exact app version')
        if attached:
            matches.append((submission, attached[0]))
    if not matches:
        return
    if len(matches) != 1:
        raise ValueError('This exact app version is attached to multiple unresolved Apple submissions')
    _, item = matches[0]
    if item.get('attributes', {}).get('state') not in {'REJECTED', 'UNRESOLVED_ISSUES'}:
        raise ValueError('The exact app version is attached to an unresolved submission but is not a rejected item')
    raise ValueError('Remove this rejected app version from its unresolved submission in App Store Connect '
                     '(App Review > Resolve > remove the app version item). The existing IAP draft will '
                     'then adopt the released version for combined resubmission.')


def select_review_draft(api, platform, version_link, version_state, purchase_versions=()):
    filters = urlencode({'filter[state]': 'READY_FOR_REVIEW'})
    existing = api.items(f'/v1/apps/{APP_ID}/reviewSubmissions?{filters}')
    eligible = []
    expected_purchase_ids = {entry['product_version_id'] for entry in purchase_versions}
    for entry in existing:
        if entry['attributes'].get('platform') not in {None, platform}:
            continue
        submission = exact_record([entry], 'reviewSubmissions', lambda attrs:
                                  attrs['state'] == 'READY_FOR_REVIEW' and attrs.get('submittedDate') is None)
        items = draft_review_items(api, submission['id'])
        versions = [item.get('relationships', {}).get('appStoreVersion', {}).get('data') for item in items]
        if version_link in versions:
            return submission, items, versions
        purchase_ids = {item.get('relationships', {}).get('inAppPurchaseVersion', {}).get('data', {}).get('id')
                        for item in items
                        if item.get('relationships', {}).get('inAppPurchaseVersion', {}).get('data')}
        if (not items or (expected_purchase_ids and not any(versions)
                          and purchase_ids == expected_purchase_ids)):
            eligible.append((submission, items, versions))
    if version_state == 'READY_FOR_REVIEW':
        raise ValueError('The version already belongs to a review submission that could not be identified')
    if len(eligible) == 1:
        return eligible[0]
    if len(eligible) > 1:
        raise ValueError('Multiple editable Apple review submissions could accept this version')
    submission = api.request('/v1/reviewSubmissions', {'data': {
        'type': 'reviewSubmissions', 'attributes': {'platform': platform},
        'relationships': {'app': {'data': {'type': 'apps', 'id': APP_ID}}},
    }})['data']
    submission = exact_record([submission], 'reviewSubmissions', lambda attrs:
                              attrs.get('platform') in {None, platform} and attrs['state'] == 'READY_FOR_REVIEW'
                              and attrs.get('submittedDate') is None)
    items = draft_review_items(api, submission['id'])
    if items:
        raise ValueError('Apple returned a new review submission that already contains items')
    return submission, [], []


def add_version_for_review(api, platform, version, build_number, *, receipt=None, purchase_versions=()):
    if receipt is None:
        receipt = prepare(api, platform, version, build_number, inspect_only=True)
    if not receipt['exact_build_attached'] or receipt['observed_draft_state'] not in EDITABLE:
        raise ValueError('The exact attached build must be available for a new review draft')
    listing = [locale for locale in receipt['localizations'] if locale['locale'] == 'en-US']
    if (len(listing) != 1 or not listing[0]['description_present'] or not listing[0]['support_url_present']
            or not receipt['app_review_detail']['contact_complete']):
        raise ValueError('Review contact, description and support URL are required')
    present_groups = {item['group'] for item in listing[0]['screenshots'] if item['state'] == 'ACTIVE'}
    missing_groups = REQUIRED_SCREENSHOT_GROUPS[platform] - present_groups
    if missing_groups:
        raise ValueError(f'Review requires active screenshots for {", ".join(sorted(missing_groups))}')

    version_link = app_version_link(receipt)
    release_rejected_app_version(api, platform, version_link)
    submission, items, version_links = select_review_draft(
        api, platform, version_link, receipt['observed_draft_state'], purchase_versions)
    if any(link and link != version_link for link in version_links):
        raise ValueError('The editable review submission already contains a different app version')
    if version_link not in version_links:
        api.request('/v1/reviewSubmissionItems', {'data': {
            'type': 'reviewSubmissionItems',
            'relationships': {'reviewSubmission': {'data': {'type': submission['type'], 'id': submission['id']}},
                              'appStoreVersion': {'data': version_link}},
        }})
        items = draft_review_items(api, submission['id'])
    matches = [entry for entry in items if entry.get('relationships', {}).get('appStoreVersion', {}).get('data')
               == version_link]
    item = exact_record(matches, 'reviewSubmissionItems', lambda attrs: attrs['state'] == 'READY_FOR_REVIEW')
    return {**receipt, 'review_submission_id': submission['id'], 'review_item_id': item['id'],
            'review_item_state': item['attributes']['state']}


def purchase_states(api):
    products = api.items(f'/v1/apps/{APP_ID}/inAppPurchasesV2')
    return {
        product_id: exact_record(products, 'inAppPurchases', lambda attrs:
                                 attrs.get('productId') == product_id
                                 and attrs.get('inAppPurchaseType') == 'NON_CONSUMABLE')['attributes']['state']
        for product_id in sorted(PURCHASES)
    }


def initial_purchase_versions(api, product_ids):
    """Return the editable version resources for first-time IAPs being reviewed with iOS."""
    products = api.items(f'/v1/apps/{APP_ID}/inAppPurchasesV2')
    versions = []
    for product_id in sorted(product_ids):
        product = exact_record(products, 'inAppPurchases', lambda attrs:
                               attrs.get('productId') == product_id
                               and attrs.get('inAppPurchaseType') == 'NON_CONSUMABLE')
        if product['attributes'].get('state') not in {'READY_TO_SUBMIT', 'PREPARE_FOR_SUBMISSION'}:
            raise ValueError(f'{product_id} is not ready for its first App Review submission')
        purchase_versions = [entry for entry in api.items(f'/v2/inAppPurchases/{product["id"]}/versions')
                             if entry.get('type') == 'inAppPurchaseVersions']
        drafts = [entry for entry in purchase_versions
                  if entry.get('attributes', {}).get('state') in {'PREPARE_FOR_SUBMISSION', 'READY_FOR_REVIEW'}]
        if not drafts and len(purchase_versions) == 1 and purchase_versions[0].get(
                'attributes', {}).get('state') in {'REJECTED', 'DEVELOPER_REJECTED'}:
            # App Store Connect versions are immutable. A withdrawn/rejected first
            # purchase needs a fresh draft, which Apple copies from the current
            # localized metadata and review image on the parent purchase.
            created = api.request('/v1/inAppPurchaseVersions', {'data': {
                'type': 'inAppPurchaseVersions',
                'relationships': {
                    'inAppPurchase': {'data': {'type': 'inAppPurchases', 'id': product['id']}},
                },
            }}, method='POST')['data']
            if (created.get('type') != 'inAppPurchaseVersions'
                    or not re.fullmatch(r'[A-Za-z0-9-]{1,100}', created.get('id', ''))
                    or created.get('attributes', {}).get('state') != 'PREPARE_FOR_SUBMISSION'):
                raise ValueError(f'Apple did not create a draft version for first-time purchase {product_id}')
            drafts = [created]
        if len(drafts) != 1 or not re.fullmatch(r'[A-Za-z0-9-]{1,100}', drafts[0].get('id', '')):
            states = sorted(str(entry.get('attributes', {}).get('state', 'UNKNOWN')) for entry in purchase_versions)
            raise ValueError(f'Expected one editable version for first-time purchase {product_id}; '
                             f'found {len(purchase_versions)} version(s) with states {states}')
        versions.append({'product_id': product_id, 'product_state': product['attributes']['state'],
                         'product_version_id': drafts[0]['id'], 'version_state': drafts[0]['attributes']['state']})
    return versions


def add_purchase_versions_for_review(api, submission_id, product_versions):
    """Add the first IAP versions to the same editable review submission as the iOS app version."""
    items = draft_review_items(api, submission_id)
    for purchase in product_versions:
        link = {'type': 'inAppPurchaseVersions', 'id': purchase['product_version_id']}
        matches = [item for item in items
                   if item.get('relationships', {}).get('inAppPurchaseVersion', {}).get('data') == link]
        if len(matches) > 1:
            raise ValueError(f'Apple returned duplicate review items for {purchase["product_id"]}')
        if not matches:
            api.request('/v1/reviewSubmissionItems', {'data': {
                'type': 'reviewSubmissionItems',
                'relationships': {
                    'reviewSubmission': {'data': {'type': 'reviewSubmissions', 'id': submission_id}},
                    'inAppPurchaseVersion': {'data': link},
                },
            }})
        items = draft_review_items(api, submission_id)
        ready = [item for item in items
                 if item.get('relationships', {}).get('inAppPurchaseVersion', {}).get('data') == link
                 and item.get('attributes', {}).get('state') == 'READY_FOR_REVIEW']
        if len(ready) != 1:
            raise ValueError(f'Apple did not retain the ready review item for {purchase["product_id"]}')
    return items


def write_update_notes(api, receipt, notes):
    english = [item for item in receipt['localizations'] if item['locale'] == 'en-US']
    if len(english) != 1:
        raise ValueError('The Apple update must inherit its English (US) listing')
    locale = english[0]
    resource = {'type': 'appStoreVersionLocalizations', 'id': locale['id']}
    path = f'/v1/appStoreVersionLocalizations/{locale["id"]}'
    api.request(path, {'data': {**resource, 'attributes': {'whatsNew': notes}}}, method='PATCH')
    if api.request(path)['data']['attributes'].get('whatsNew') != notes:
        raise ValueError('Apple did not retain the release notes')


def submit_for_review(api, platform, version, build_number, *, automatic_notes=None):
    # Apple requires the first In-App Purchases to be submitted with an app binary
    # through App Store Connect. After that submission is in review, other platform
    # versions can be submitted while the shared products are WAITING_FOR_REVIEW.
    submitted_purchase_states = {'WAITING_FOR_REVIEW', 'IN_REVIEW', 'APPROVED'}
    pending = {product: state for product, state in purchase_states(api).items()
               if state not in submitted_purchase_states}
    initial_purchases = []
    if pending:
        if platform != 'IOS' or any(state not in {'READY_TO_SUBMIT', 'PREPARE_FOR_SUBMISSION'}
                                    for state in pending.values()):
            states = ', '.join(f'{product} ({state})' for product, state in pending.items())
            raise ValueError(f'First-time in-app purchases must be submitted with the iOS app version: {states}')
        initial_purchases = initial_purchase_versions(api, pending)
    if automatic_notes is not None:
        if not version_records(api, platform, version):
            prepare(api, platform, version, build_number, create_update=True)
        else:
            # The exact version may have been created or staged by an earlier delivery attempt.
            prepare(api, platform, version, build_number)
    receipt = prepare(api, platform, version, build_number, inspect_only=True)
    if not receipt['exact_build_attached']:
        raise ValueError('Attach the exact processed Apple build before submitting')
    state = receipt['observed_draft_state']
    if state in REVIEWING_OR_RELEASED:
        return {**receipt, 'submission_outcome': 'already_submitted', 'verified_review_state': state}
    if state not in EDITABLE:
        raise ValueError(f'Apple version is not an editable review draft ({state})')
    if not receipt['app_review_detail']['notes_present']:
        raise ValueError('App Review notes are required for this listing')
    if automatic_notes and any(version_state(entry) in LIVE for entry in platform_versions(api, platform)):
        write_update_notes(api, receipt, automatic_notes)
    draft_path = f'/v1/appStoreVersions/{receipt["app_store_version_id"]}'
    if receipt['release_type'] != 'AFTER_APPROVAL':
        api.request(draft_path, {'data': {
            **app_version_link(receipt), 'attributes': {'releaseType': 'AFTER_APPROVAL'},
        }}, method='PATCH')
        updated = exact_version([api.request(draft_path)['data']], platform, version)
        if updated['attributes'].get('releaseType') != 'AFTER_APPROVAL':
            raise ValueError('Apple did not retain automatic release after approval')
        receipt['release_type'] = 'AFTER_APPROVAL'
    receipt = add_version_for_review(api, platform, version, build_number, receipt=receipt,
                                     purchase_versions=initial_purchases)
    submission_id = receipt['review_submission_id']
    submission = {'type': 'reviewSubmissions', 'id': submission_id}
    items = draft_review_items(api, submission_id)
    app_items = [item for item in items
                 if item.get('relationships', {}).get('appStoreVersion', {}).get('data') == app_version_link(receipt)
                 and item.get('attributes', {}).get('state') == 'READY_FOR_REVIEW']
    if len(app_items) != 1:
        raise ValueError('The review submission must contain the exact ready Apple app version once')
    if initial_purchases:
        items = add_purchase_versions_for_review(api, submission_id, initial_purchases)
    expected_purchase_ids = {item['product_version_id'] for item in initial_purchases}
    actual_purchase_ids = {
        item.get('relationships', {}).get('inAppPurchaseVersion', {}).get('data', {}).get('id')
        for item in items if item.get('relationships', {}).get('inAppPurchaseVersion', {}).get('data')
    }
    if (len(items) != 1 + len(initial_purchases)
            or actual_purchase_ids != expected_purchase_ids
            or any(item.get('attributes', {}).get('state') != 'READY_FOR_REVIEW' for item in items)):
        raise ValueError('Submit only the exact ready app version and first purchase versions')
    path = f'/v1/reviewSubmissions/{submission_id}'
    api.request(path, {'data': {**submission, 'attributes': {'submitted': True}}}, method='PATCH')
    acknowledged = exact_record([api.request(path)['data']], 'reviewSubmissions', lambda attrs:
                                attrs.get('platform') in {None, platform} and
                                (attrs.get('submittedDate') is not None or attrs['state'] != 'READY_FOR_REVIEW'))
    return {**receipt, 'submission_outcome': 'submitted_for_review',
            'verified_review_state': acknowledged['attributes']['state'],
            'initial_purchases_submitted': [item['product_id'] for item in initial_purchases],
            'review_submission_item_count': len(items)}


def update_notes(source, version):
    notes = []
    size = 0
    for raw in source.splitlines():
        if not raw.startswith('- '):
            continue
        line = re.sub(r'\[([^\]]+)\]\(https?://[^)]+\)', r'\1', raw)
        line = ' '.join(line.replace('`', '').split())
        if size + len(line) + 1 > 3900:
            break
        notes.append(line)
        size += len(line) + 1
    return '\n'.join(notes) or f'Pleazyng {version} is available. See the Pleazyng release notes on GitHub.'


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--platform', required=True, choices=PLATFORMS)
    parser.add_argument('--version', required=True)
    parser.add_argument('--build-number', required=True)
    parser.add_argument('--receipt', type=Path, required=True)
    parser.add_argument('--previous-draft', help='Earlier editable draft to update if the target version does not exist')
    parser.add_argument('--prepare-update-draft', action='store_true',
                        help='Create a new version from the latest live version and attach the exact build without submitting')
    modes = parser.add_mutually_exclusive_group()
    modes.add_argument('--inspect-only', action='store_true')
    modes.add_argument('--add-for-review', action='store_true')
    modes.add_argument('--submit-for-review', action='store_true')
    parser.add_argument('--automatic-notes', type=Path, help='Published GitHub release notes used for Apple updates')
    args = parser.parse_args()
    if not re.fullmatch(r'\d+\.\d+\.\d+', args.version) or not re.fullmatch(r'[1-9]\d*', args.build_number):
        parser.error('Expected a stable release version and positive numeric build')
    if args.previous_draft and (args.inspect_only or args.add_for_review or args.submit_for_review):
        parser.error('Updating a previous draft requires attachment mode')
    if args.prepare_update_draft and (args.inspect_only or args.add_for_review or args.submit_for_review
                                      or args.previous_draft or args.automatic_notes):
        parser.error('Preparing a new update draft cannot be combined with inspection, submission, or previous-draft options')
    if args.automatic_notes and not args.submit_for_review:
        parser.error('Automated preparation requires review submission mode')
    with tempfile.TemporaryDirectory(prefix='pleazyng-apple-review-') as directory:
        api = AppleProfileAPI(_apple_api_token(Path(directory)))
        if args.submit_for_review:
            notes = update_notes(args.automatic_notes.read_text(), args.version) if args.automatic_notes else None
            receipt = submit_for_review(api, args.platform, args.version, args.build_number, automatic_notes=notes)
        elif args.add_for_review:
            receipt = add_version_for_review(api, args.platform, args.version, args.build_number)
        elif args.prepare_update_draft:
            receipt = prepare(api, args.platform, args.version, args.build_number, create_update=True)
        else:
            receipt = prepare(api, args.platform, args.version, args.build_number,
                              inspect_only=args.inspect_only, previous_draft=args.previous_draft)
    args.receipt.write_text(json.dumps(receipt, indent=2) + '\n')
    if args.submit_for_review:
        action = f'Apple App Review {receipt["submission_outcome"]} for'
    elif args.add_for_review:
        action = 'Verified the app version in its draft review submission for'
    elif args.prepare_update_draft:
        action = 'Prepared the unsent App Store update draft for'
    else:
        action = 'Inspected the review draft for' if args.inspect_only else 'Verified the attached App Store build for'
    print(f'{action} {args.platform} {args.version} ({args.build_number})')


if __name__ == '__main__':
    main()
