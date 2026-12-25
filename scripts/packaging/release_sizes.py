#!/usr/bin/env python3
"""Apply checked-in per-format size policy to the final release inventory."""
from __future__ import annotations

from fnmatch import fnmatchcase
import json
from pathlib import Path

if __package__:
    from .report_package_size import compare, measure
else:
    from report_package_size import compare, measure

POLICY_PATH = Path(__file__).with_name('release_size_policy.json')
RUNTIME_SUFFIXES = ('.apk', '.aab', '.ipa', '.ipk', '.tpk', '.hap', '.vpk', '.vpkg', '.ffpfsc', '.dmg',
                    '.zip', '.tar.gz', '.tar.xz', '.7z', '.deb', '.rpm', '.snap', '.flatpak',
                    '.appimage', '.exe', '.msixbundle', '.nupkg', '.zst')


def policy_for(name, policy):
    selected = next((row for row in policy['profiles'] if fnmatchcase(name, row['pattern'])), {})
    kind = selected.get('kind', 'runtime' if name.lower().endswith(RUNTIME_SUFFIXES) else 'metadata')
    maximum = selected.get('maximum_archive_bytes')
    baseline = selected.get('baseline_archive_bytes')
    growth = selected.get('growth_percent', 5)
    if maximum is None and baseline is not None:
        maximum = baseline + max(1024**2, (baseline * growth + 99) // 100)
    if maximum is None and kind == 'runtime':
        maximum = policy['default_runtime_archive_ceiling']
    return {**selected, 'profile': selected.get('profile', name), 'kind': kind,
            'maximum_archive_bytes': maximum,
            'ceiling_basis': f'measured_release_plus_{growth}_percent' if baseline is not None
                else 'explicit_policy_ceiling_not_a_size_estimate' if maximum is not None else 'not_applicable'}


def measure_release(paths, *, policy=None, baseline=None):
    policy = policy or json.loads(POLICY_PATH.read_text())
    if policy.get('schema_version') != 1:
        raise ValueError('Unsupported release size policy')
    previous = {}
    if baseline is not None:
        if baseline.get('schema_version') != 2 or not isinstance(baseline.get('package_sizes'), list):
            raise ValueError('Baseline must be a complete schema 2 release size manifest')
        for item in baseline['package_sizes']:
            if item['artifact'] in previous:
                raise ValueError('Baseline contains duplicate artifact names')
            previous[item['artifact']] = item
    results, errors = [], []
    for path in paths:
        selection = policy_for(path.name, policy)
        if selection['kind'] == 'runtime':
            report = measure(path, profile=selection['profile'], expected_abis=selection.get('abis'))
        else:
            # Corresponding-source archives intentionally contain build inputs.
            # They are not device payloads, even when shipped beside installers.
            report = {'schema_version': 1, 'artifact': path.name, 'profile': selection['profile'],
                      'representation': 'archive_only', 'archive_bytes': path.stat().st_size,
                      'runtime_payload_bytes': None, 'upload_metadata_bytes': None, 'violations': []}
        report['distribution_kind'] = selection['kind']
        report['archive_ceiling_bytes'] = selection['maximum_archive_bytes']
        report['ceiling_basis'] = selection['ceiling_basis']
        if selection.get('baseline_archive_bytes') is not None:
            report['audited_baseline_archive_bytes'] = selection['baseline_archive_bytes']
        if selection['maximum_archive_bytes'] is not None and report['archive_bytes'] > selection['maximum_archive_bytes']:
            report['violations'].append(f"archive exceeds {selection['maximum_archive_bytes']} byte ceiling: {report['archive_bytes']}")
        if selection.get('require_compressed_jni') and report.get('stored_jni_bytes', 0):
            report['violations'].append(f"uncompressed APK native libraries: {report['stored_jni_bytes']} bytes")
        if 'maximum_payload_bytes' in selection:
            limit = report['payload_ceiling_bytes'] = selection['maximum_payload_bytes']
            if report['runtime_payload_bytes'] is None or report['runtime_payload_bytes'] > limit:
                report['violations'].append(f"runtime exceeds {limit} byte ceiling: {report['runtime_payload_bytes']}")
        if path.name in previous:
            report['violations'].extend(compare(report, previous[path.name]))
        for error in report['violations']:
            errors.append(f'{path.name}: {error}')
        results.append(report)
    return results, errors


def main():
    import argparse
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('packages', nargs='+', type=Path)
    parser.add_argument('--output', required=True, type=Path)
    parser.add_argument('--baseline', type=Path)
    parser.add_argument('--enforce', action='store_true')
    args = parser.parse_args()
    reports, errors = measure_release(args.packages, baseline=(json.loads(args.baseline.read_text()) if args.baseline else None))
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps({'schema_version': 2, 'package_sizes': reports, 'violations': errors}, indent=2) + '\n')
    for report in reports:
        print(f"{report['artifact']}: {report['archive_bytes']} archive bytes; {report['runtime_payload_bytes']} payload bytes")
    if errors:
        print('\n'.join(errors))
    return 1 if args.enforce and errors else 0


if __name__ == '__main__':
    raise SystemExit(main())
