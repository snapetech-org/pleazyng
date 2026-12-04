#!/usr/bin/env python3
"""Sync the reviewed Apple listing copy to an editable or rejected App Store version."""

import argparse
import hashlib
import json
from pathlib import Path
import re
import tempfile
from urllib.parse import urlencode

from build_apple_store_archive import AppleProfileAPI, _apple_api_token
from stores.prepare_apple_review_draft import (
    APP_ID, MUTABLE_VERSION_STATES, exact_version, version_records, version_state,
)


COPY_PATH = Path(__file__).resolve().parents[2] / 'docs/maintainers/store-listing-copy.md'
PLATFORM_HEADINGS = {'IOS': '#### iPhone and iPad', 'TV_OS': '#### Apple TV', 'MAC_OS': '### macOS description'}
REVIEW_HEADING = '### App Review notes for the restricted build'
MAX_FIELD_LENGTH = 4000


def quoted_section(markdown: str, heading: str, *, stop_at_heading: bool = True) -> str:
    lines = markdown.splitlines()
    try:
        start = lines.index(heading) + 1
    except ValueError:
        raise ValueError(f'Missing listing-copy section: {heading}') from None
    section = []
    for line in lines[start:]:
        if stop_at_heading and line.startswith('#'):
            break
        if line.startswith('>'):
            section.append(line[1:].lstrip())
        elif section and not line.strip():
            section.append('')
        elif section:
            break
    text = '\n'.join(section).strip()
    if not text:
        raise ValueError(f'Listing-copy section is empty: {heading}')
    return text


def listing_copy(platform: str, source: str = None) -> tuple[str, str]:
    markdown = source if source is not None else COPY_PATH.read_text()
    description = quoted_section(markdown, PLATFORM_HEADINGS[platform])
    notes = quoted_section(markdown, REVIEW_HEADING)
    for name, value in (('description', description), ('review notes', notes)):
        if len(value) > MAX_FIELD_LENGTH:
            raise ValueError(f'Apple {name} exceeds {MAX_FIELD_LENGTH} characters')
    required = (
        'EPUB', 'audiobook',
        '31-day free trial', 'no subscription', 'one-time lifetime purchase', 'authorized to access',
        'M3U', 'Xtream Codes', 'Stalker/Ministra', 'Tunerr', 'Dispatcharr', 'recording', 'time-shift',
        'downloads are disabled', 'excludes game streaming and emulation', 'Steam', 'Moonlight/GameStream',
        'Stremio', 'debrid', 'torrent and magnet features',
    )
    if any(term.casefold() not in description.casefold() for term in required):
        raise ValueError(f'{platform} listing is missing a required disclosure or feature description')
    if platform in ('IOS', 'MAC_OS') and 'offline use' not in description.casefold():
        raise ValueError(f'{platform} listing is missing its offline-save disclosure')
    apple_trial_scope = 'paid features available in this apple version'
    if apple_trial_scope not in description.casefold() or 'includes all features' in description.casefold():
        raise ValueError(f'{platform} listing must describe trial scope for the restricted Apple version')
    reviewer_terms = (
        'Settings → Pleazyng lifetime access', 'free 31-day trial', 'no subscription',
        'one-time lifetime purchase', 'Restore lifetime purchase',
        'Steam', 'Moonlight', 'Stremio', 'debrid', 'torrent', 'emulator',
        'are excluded', 'cannot be enabled by reviewer accounts, remote flags or hidden routes',
        'no preset, catalog or suggested source', 'recording, scheduled recording, time-shift and downloads are disabled',
    )
    if any(term.casefold() not in notes.casefold() for term in reviewer_terms):
        raise ValueError(f'{platform} review notes are missing purchase or restore instructions')
    return description, notes


def sync(api, platform: str, version: str, description: str, notes: str) -> dict:
    version_record = exact_version(version_records(api, platform, version), platform, version)
    state = version_state(version_record)
    if state not in MUTABLE_VERSION_STATES:
        raise ValueError(f'Apple version cannot be edited ({state})')
    version_id = version_record['id']

    localization_records = api.items(f'/v1/appStoreVersions/{version_id}/appStoreVersionLocalizations')
    english = [item for item in localization_records
               if item.get('type') == 'appStoreVersionLocalizations'
               and item.get('attributes', {}).get('locale') == 'en-US']
    if len(english) != 1 or not re.fullmatch(r'[A-Za-z0-9-]{1,100}', english[0].get('id', '')):
        raise ValueError('Expected exactly one English (US) localization for this Apple version')
    localization_id = english[0]['id']
    localization_path = f'/v1/appStoreVersionLocalizations/{localization_id}'
    current_description = english[0].get('attributes', {}).get('description')
    description_changed = current_description != description
    if description_changed:
        api.request(localization_path, {'data': {
            'type': 'appStoreVersionLocalizations', 'id': localization_id,
            'attributes': {'description': description},
        }}, method='PATCH')
    saved_description = api.request(localization_path)['data']['attributes'].get('description')
    if saved_description != description:
        raise ValueError('Apple did not retain the English (US) listing description')

    query = urlencode({'include': 'appStoreReviewDetail',
                       'fields[appStoreVersions]': 'appStoreReviewDetail',
                       'fields[appStoreReviewDetails]': 'notes'})
    version_response = api.request(f'/v1/appStoreVersions/{version_id}?{query}')
    details = [item for item in version_response.get('included', [])
               if item.get('type') == 'appStoreReviewDetails']
    if len(details) != 1 or not re.fullmatch(r'[A-Za-z0-9-]{1,100}', details[0].get('id', '')):
        raise ValueError('Expected exactly one Apple App Review details record')
    detail_id = details[0]['id']
    current_notes = details[0].get('attributes', {}).get('notes')
    notes_changed = current_notes != notes
    if notes_changed:
        api.request(f'/v1/appStoreReviewDetails/{detail_id}', {'data': {
            'type': 'appStoreReviewDetails', 'id': detail_id, 'attributes': {'notes': notes},
        }}, method='PATCH')
    verify_query = urlencode({'fields[appStoreReviewDetails]': 'notes'})
    verified = api.request(f'/v1/appStoreReviewDetails/{detail_id}?{verify_query}')
    if verified.get('data', {}).get('attributes', {}).get('notes') != notes:
        raise ValueError('Apple did not retain the App Review notes')

    return {
        'app_id': APP_ID, 'platform': platform, 'version': version,
        'app_store_version_id': version_id, 'draft_state': state,
        'locale': 'en-US', 'description_characters': len(description),
        'review_notes_characters': len(notes),
        'description_sha256': hashlib.sha256(description.encode()).hexdigest(),
        'review_notes_sha256': hashlib.sha256(notes.encode()).hexdigest(),
        'description_changed': description_changed, 'review_notes_changed': notes_changed,
        'verified': True,
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--platform', choices=tuple(PLATFORM_HEADINGS), required=True)
    parser.add_argument('--version', required=True)
    parser.add_argument('--receipt', type=Path, required=True)
    args = parser.parse_args()
    if not re.fullmatch(r'\d+\.\d+\.\d+', args.version):
        parser.error('Expected a stable App Store version')
    description, notes = listing_copy(args.platform)
    with tempfile.TemporaryDirectory(prefix='pleazyng-apple-listing-') as directory:
        result = sync(AppleProfileAPI(_apple_api_token(Path(directory))),
                      args.platform, args.version, description, notes)
    previous = json.loads(args.receipt.read_text()) if args.receipt.exists() else {}
    previous['listing_sync'] = result
    args.receipt.write_text(json.dumps(previous, indent=2) + '\n')
    print(f"Verified Apple listing copy for {args.platform} {args.version} ({result['locale']})")


if __name__ == '__main__':
    main()
