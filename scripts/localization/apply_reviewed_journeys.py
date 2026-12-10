#!/usr/bin/env python3
"""Apply only individually approved, current-source AI translation entries.

All entries are checked before any catalog is written. This does not promote
unlisted model drafts, change English, or claim native-speaker/device review.
"""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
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
    for approval in approvals:
        record = json.loads(approval.read_text())
        if record.get('nativeSpeakerReviewed') is not False or record.get('deviceTested') is not False:
            raise ValueError(f'{approval}: expected explicit AI-only review metadata')
        for row in record['entries']:
            locale, key = row['locale'], row['key']
            if locale == catalog['base'] or locale not in catalog['locales'] or (locale, key) in seen:
                raise ValueError(f'Invalid or repeated review target {locale}:{key}')
            source = english.get(key)
            if not isinstance(source, str) or hashlib.sha256(source.encode()).hexdigest() != row['sourceSha256']:
                raise ValueError(f'English changed after review: {locale}:{key}')
            if row.get('nativeSpeakerReviewed') is not False or row.get('deviceTested') is not False:
                raise ValueError(f'Invalid review provenance: {locale}:{key}')
            if row.get('confidence') != 'high' or not row.get('reviewMethod'):
                raise ValueError(f'Entry lacks a confident semantic review: {locale}:{key}')
            errors = validate_message(f'{locale}:{key}', source, row['translation'])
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
            entries.append(row)
    for locale, content in raw.items():
        (directory / f'{locale}.i18n.json').write_text(json.dumps(content, ensure_ascii=False, indent=2) + '\n')
    report.write_text(json.dumps({
        'schemaVersion': 1,
        'reviewedAt': '2026-12-10',
        'reviewMethod': 'AI direct semantic correction of individually listed exact-source messages',
        'nativeSpeakerReviewed': False,
        'deviceTested': False,
        'unlistedDraftsPromoted': False,
        'entries': entries,
    }, ensure_ascii=False, indent=2) + '\n')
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
