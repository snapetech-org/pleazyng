#!/usr/bin/env python3
"""Reject stale translation-review claims without editing locale catalogs."""
from __future__ import annotations

import hashlib
import json
from datetime import date
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'scripts/checks'))
from check_localizations import messages, validate_message  # noqa: E402


def _verify_security(root: Path, english: dict) -> list[str]:
    reviews = root / 'docs/localization/reviews'
    catalogs = root / 'lib/i18n'
    if not reviews.exists():
        return []
    errors: list[str] = []
    for path in sorted(reviews.glob('security-completion-*.json')):
        record = json.loads(path.read_text(encoding='utf-8'))
        if not isinstance(record, dict):
            errors.append(f'{path.name}: invalid review records')
            continue
        locale = record.get('locale')
        if not isinstance(locale, str) or not re.fullmatch(r'[a-z]{2,3}(?:-[A-Za-z0-9]{2,8})*', locale):
            errors.append(f'{path.name}: invalid locale')
            continue
        reviewed_on = record.get('reviewedOn')
        try:
            if not isinstance(reviewed_on, str) or date.fromisoformat(reviewed_on).isoformat() != reviewed_on:
                raise ValueError('Invalid review date')
        except ValueError:
            errors.append(f'{path.name}: invalid review date')
            continue
        if (record.get('nativeSpeakerReviewed') is not False
                or not isinstance(record.get('reviewMethod'), str) or not record['reviewMethod'].strip()
                or not isinstance(record.get('sourceCommit'), str)
                or not re.fullmatch(r'[0-9a-f]{40}', record['sourceCommit'])):
            errors.append(f'{path.name}: assistant review requires explicit provenance without a native-speaker claim')
            continue
        target_path = catalogs / f'{locale}.i18n.json'
        provenance_path = root / f'docs/localization/provenance/{locale}.json'
        if not target_path.is_file() or not provenance_path.is_file():
            errors.append(f'{path.name}: catalog or provenance missing')
            continue
        translated = messages(json.loads(target_path.read_text(encoding='utf-8')))
        provenance = json.loads(provenance_path.read_text(encoding='utf-8')).get('messages', {})
        entries = record.get('entries')
        if record.get('schemaVersion') != 1 or not isinstance(entries, dict) or not entries:
            errors.append(f'{path.name}: invalid review records')
            continue
        for key, entry in entries.items():
            source = english.get(key)
            if not isinstance(entry, dict) or not isinstance(source, str):
                errors.append(f'{path.name}:{key}: unsupported source or review')
                continue
            if entry.get('source') != source or entry.get('sourceSha256') != hashlib.sha256(source.encode()).hexdigest():
                errors.append(f'{path.name}:{key}: English source changed after review')
            if entry.get('translation') != translated.get(key):
                errors.append(f'{path.name}:{key}: translation changed after review')
            translation = entry.get('translation')
            if not isinstance(translation, str) or not translation.strip():
                errors.append(f'{path.name}:{key}: an empty fallback is not a reviewed translation')
            else:
                errors.extend(validate_message(f'{path.name}:{key}', source, translation))
            if (entry.get('review') != 'assistant-authored-and-semantically-reviewed'
                    or provenance.get(key) != f'assistant-semantic-review-{reviewed_on}'):
                errors.append(f'{path.name}:{key}: provenance does not match review')
    return errors


def _canonical_date(value: object) -> bool:
    try:
        return isinstance(value, str) and date.fromisoformat(value).isoformat() == value
    except ValueError:
        return False


def _commit(value: object) -> bool:
    return isinstance(value, str) and re.fullmatch(r'[0-9a-f]{40}', value) is not None


def _nonempty_text(value: object) -> bool:
    return isinstance(value, str) and bool(value.strip())


def _read_record(path: Path, errors: list[str]) -> dict | None:
    try:
        value = json.loads(path.read_text(encoding='utf-8'))
    except (OSError, ValueError) as error:
        errors.append(f'{path.name}: cannot read review evidence ({error})')
        return None
    if not isinstance(value, dict):
        errors.append(f'{path.name}: invalid review record')
        return None
    return value


def _retired_sources(folder: Path, english: dict, errors: list[str]) -> dict:
    path = folder / 'retired-review-sources.json'
    if not path.exists():
        return {}
    record = _read_record(path, errors)
    if record is None:
        return {}
    sources = record.get('sources')
    if record.get('schemaVersion') != 1 or not isinstance(sources, dict):
        errors.append(f'{path.name}: invalid retired source ledger')
        return {}
    valid = {}
    for key, row in sources.items():
        if (not _nonempty_text(key) or not isinstance(row, dict)
                or not _nonempty_text(row.get('source'))
                or row.get('sourceSha256') != hashlib.sha256(row['source'].encode()).hexdigest()
                or not _commit(row.get('retiredInCommit'))
                or not _nonempty_text(row.get('reason'))):
            errors.append(f'{path.name}:{key}: invalid retired source identity')
        elif key in english:
            errors.append(f'{path.name}:{key}: retired source is still present in English')
        else:
            valid[key] = row
    return valid


def _verify_journeys(root: Path, english: dict) -> list[str]:
    folder = root / 'docs/localization'
    errors: list[str] = []
    retired = _retired_sources(folder, english, errors)
    provenance = {}
    records = {}
    # Promotion reports also live beside the old QA snapshots, rather than in
    # reviews/. Discover their explicit promotion marker and known file names.
    for path in sorted(folder.glob('*.json')):
        try:
            record = json.loads(path.read_text(encoding='utf-8'))
        except ValueError:
            if path.name.startswith(('account-', 'journey-semantic-review-', 'uzbek-account-playback-')):
                _read_record(path, errors)
            continue
        if (isinstance(record, dict) and 'unlistedDraftsPromoted' in record
                or path.name.startswith(('account-', 'journey-semantic-review-', 'uzbek-account-playback-'))):
            records[path.resolve()] = record
    # A removed or renamed report must not silently stop being checked while a
    # current locale still points to it as its review evidence.
    for path in sorted((folder / 'provenance').glob('*.json')):
        record = _read_record(path, errors)
        if record is None:
            continue
        provenance[path.stem] = record.get('messages', {})
        for field in ('journeyReview', 'accountJourneyReview'):
            if field not in record:
                continue
            reference = record[field]
            if not isinstance(reference, str):
                errors.append(f'{path.name}: invalid {field} reference')
                continue
            target = (path.parent / reference).resolve()
            if target.parent != folder.resolve() or target.suffix != '.json':
                errors.append(f'{path.name}: invalid {field} reference')
                continue
            if target not in records:
                referred = _read_record(target, errors)
                if referred is not None:
                    records[target] = referred
    input_paths = sorted((folder / 'inputs').glob('*.json'))
    for path in input_paths:
        record = _read_record(path, errors)
        if record is not None:
            records[path.resolve()] = record

    catalogs = {}
    promoted = set()
    input_claims = []
    for path, record in sorted(records.items()):
        label = str(path.relative_to(folder.resolve()))
        is_input = path.parent == (folder / 'inputs').resolve()
        if not isinstance(record, dict):
            errors.append(f'{label}: invalid journey review record')
            continue
        reviewed_at = record.get('reviewedAt')
        if not _canonical_date(reviewed_at):
            errors.append(f'{label}: invalid review date')
            continue
        rows = record.get('entries')
        if (record.get('schemaVersion') != 1 or not isinstance(rows, list) or not rows
                or record.get('nativeSpeakerReviewed') is not False
                or record.get('deviceTested') is not False
                or (not is_input and (record.get('unlistedDraftsPromoted') is not False
                                      or not _nonempty_text(record.get('reviewMethod'))))):
            errors.append(f'{label}: invalid journey review records or AI-only provenance')
            continue
        if ((is_input or 'sourceCommit' in record) and not _commit(record.get('sourceCommit'))
                or 'sourceCommits' in record and (
                    not isinstance(record['sourceCommits'], list) or not record['sourceCommits']
                    or not all(_commit(value) for value in record['sourceCommits']))):
            errors.append(f'{label}: invalid source commit provenance')
            continue
        seen = set()
        for row in rows:
            if not isinstance(row, dict):
                errors.append(f'{label}: invalid journey review entry')
                continue
            locale, key = row.get('locale'), row.get('key')
            if (not isinstance(locale, str)
                    or not re.fullmatch(r'[a-z]{2,3}(?:-[A-Za-z0-9]{2,8})*', locale)
                    or locale == 'en' or not _nonempty_text(key)):
                errors.append(f'{label}: invalid locale or review key')
                continue
            context = f'{label}:{locale}:{key}'
            if (locale, key) in seen:
                errors.append(f'{context}: duplicate review target')
                continue
            seen.add((locale, key))
            if (row.get('confidence') != 'high' or not _nonempty_text(row.get('reviewMethod'))
                    or row.get('nativeSpeakerReviewed') is not False
                    or row.get('deviceTested') is not False):
                errors.append(f'{context}: invalid AI-only semantic review provenance')
                continue
            if locale not in catalogs:
                catalog = _read_record(root / f'lib/i18n/{locale}.i18n.json', errors)
                if catalog is None:
                    continue
                catalogs[locale] = messages(catalog)
            translated = catalogs[locale]
            source = english.get(key)
            historical = key not in english
            if historical:
                retirement = retired.get(key)
                if retirement is None:
                    errors.append(f'{context}: source is missing without exact retirement evidence')
                    continue
                if key in translated:
                    errors.append(f'{context}: retired source remains in the current locale')
                    continue
                source = retirement['source']
            if (not isinstance(source, str)
                    or row.get('sourceSha256') != hashlib.sha256(source.encode()).hexdigest()
                    or ('source' in row and row['source'] != source)):
                errors.append(f'{context}: English source changed after review')
                continue
            translation = row.get('translation')
            errors.extend(validate_message(context, source, translation))
            if not historical:
                if translation != translated.get(key):
                    errors.append(f'{context}: translation changed after review')
                origins = provenance.get(locale)
                if (not isinstance(origins, dict)
                        or origins.get(key) != f'assistant-semantic-review-{reviewed_at}'):
                    errors.append(f'{context}: provenance does not match review')
            if isinstance(translation, str):
                claim = (locale, key, row['sourceSha256'], translation, reviewed_at)
                if is_input:
                    input_claims.append((context, claim))
                else:
                    promoted.add(claim)
    for context, claim in input_claims:
        if claim not in promoted:
            errors.append(f'{context}: review input has no matching promoted report')
    return errors


def verify(root: Path = ROOT) -> list[str]:
    if not (root / 'docs/localization').exists():
        return []
    english = messages(json.loads((root / 'lib/i18n/en.i18n.json').read_text(encoding='utf-8')))
    return _verify_security(root, english) + _verify_journeys(root, english)


if __name__ == '__main__':
    problems = verify()
    if problems:
        print('\n'.join(problems))
        sys.exit(1)
    print('Recorded translation reviews match current source, locales and provenance; exact retired sources remain historical only.')
