#!/usr/bin/env python3
"""Apply only individually approved, current-source AI translation entries.

All entries are checked before any catalog is written. This does not promote
unlisted model drafts, change English, or claim native-speaker/device review.
"""
from __future__ import annotations

import argparse
from datetime import date
import hashlib
import json
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'scripts/checks'))
from check_localizations import messages, validate_message  # noqa: E402


def apply(approvals: list[Path], report: Path, root: Path = ROOT) -> int:
    directory = root / 'lib/i18n'
    english = messages(json.loads((directory / 'en.i18n.json').read_text()))
    catalog = json.loads((directory / 'locale_catalog.json').read_text())
    raw = {}
    entries = []
    seen = set()
    reviewed_at = None
    source_commits = set()
    if not approvals:
        raise ValueError('At least one review input is required')
    for approval in approvals:
        record = json.loads(approval.read_text())
        if not isinstance(record, dict) or record.get('schemaVersion') != 1:
            raise ValueError(f'{approval}: invalid review record')
        record_date = record.get('reviewedAt')
        try:
            if not isinstance(record_date, str) or date.fromisoformat(record_date).isoformat() != record_date:
                raise ValueError('Invalid date')
        except ValueError:
            raise ValueError(f'{approval}: invalid review date') from None
        if reviewed_at is not None and record_date != reviewed_at:
            raise ValueError('Review dates differ; promote each dated batch separately')
        reviewed_at = record_date
        source_commit = record.get('sourceCommit')
        if source_commit is not None:
            if not isinstance(source_commit, str) or not re.fullmatch(r'[0-9a-f]{40}', source_commit):
                raise ValueError(f'{approval}: invalid source commit')
            source_commits.add(source_commit)
        if record.get('nativeSpeakerReviewed') is not False or record.get('deviceTested') is not False:
            raise ValueError(f'{approval}: expected explicit AI-only review metadata')
        rows = record.get('entries')
        if not isinstance(rows, list) or not rows:
            raise ValueError(f'{approval}: expected nonempty review entries')
        for row in rows:
            if not isinstance(row, dict):
                raise ValueError(f'{approval}: invalid review entry')
            locale, key = row.get('locale'), row.get('key')
            if (not isinstance(locale, str) or not isinstance(key, str)
                    or locale == catalog['base'] or locale not in catalog['locales']
                    or (locale, key) in seen):
                raise ValueError(f'Invalid or repeated review target {locale}:{key}')
            source = english.get(key)
            if (not isinstance(source, str)
                    or hashlib.sha256(source.encode()).hexdigest() != row.get('sourceSha256')
                    or ('source' in row and row['source'] != source)):
                raise ValueError(f'English changed after review: {locale}:{key}')
            if row.get('nativeSpeakerReviewed') is not False or row.get('deviceTested') is not False:
                raise ValueError(f'Invalid review provenance: {locale}:{key}')
            if (row.get('confidence') != 'high'
                    or not isinstance(row.get('reviewMethod'), str)
                    or not row['reviewMethod'].strip()):
                raise ValueError(f'Entry lacks a confident semantic review: {locale}:{key}')
            errors = validate_message(f'{locale}:{key}', source, row.get('translation'))
            if errors:
                raise ValueError('; '.join(errors))
            seen.add((locale, key))
            if locale not in raw:
                raw[locale] = json.loads((directory / f'{locale}.i18n.json').read_text())
            tree = raw[locale]
            parts = key.split('.')
            for part in parts[:-1]:
                tree = tree.setdefault(part, {})
            tree[parts[-1]] = row['translation']
            entries.append({**row, 'source': source})
    promoted = {
        'schemaVersion': 1,
        'reviewedAt': reviewed_at,
        'reviewMethod': 'AI direct semantic correction of individually listed exact-source messages',
        'nativeSpeakerReviewed': False,
        'deviceTested': False,
        'unlistedDraftsPromoted': False,
        'entries': entries,
    }
    if len(source_commits) == 1:
        promoted['sourceCommit'] = next(iter(source_commits))
    elif source_commits:
        promoted['sourceCommits'] = sorted(source_commits)
    for locale, content in raw.items():
        (directory / f'{locale}.i18n.json').write_text(json.dumps(content, ensure_ascii=False, indent=2) + '\n')
    report.write_text(json.dumps(promoted, ensure_ascii=False, indent=2) + '\n')
    return len(entries)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('approvals', nargs='+', type=Path)
    parser.add_argument('--report', required=True, type=Path)
    args = parser.parse_args()
    count = apply(args.approvals, args.report)
    print(f'Applied {count} individually reviewed exact-source messages; native/device review remains unverified.')


if __name__ == '__main__':
    main()
