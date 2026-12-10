#!/usr/bin/env python3
"""Measure an installed release APK without installing, launching or changing it.

Perform the named scenario on the device while this process records all app
processes. Installed bytes must match the supplied APK. Results are laboratory
observations, never Google Play production P90 or Apple/Windows qualification.
"""
from __future__ import annotations

import argparse
from datetime import datetime, timezone
import hashlib
import json
import math
from pathlib import Path
import re
import subprocess
import time
import zipfile

PACKAGE = 'org.snapetech.pleazyng'
SCENARIOS = ('cold-start', 'artwork-browse', 'hide-resume', 'background-audio',
             'uhd-playback', 'live-tv', 'multiple-players', 'reader-suspend',
             'picture-in-picture', 'low-memory-recovery')


def digest(path):
    with path.open('rb') as source:
        return hashlib.file_digest(source, 'sha256').hexdigest()


def parse_meminfo(text):
    """Parse explicit KiB counters; an absent RSS field is unknown, not PSS."""
    result = {}
    for name, label in (('pss_bytes', 'TOTAL PSS'), ('rss_bytes', 'TOTAL RSS'),
                        ('swap_pss_bytes', 'TOTAL SWAP PSS')):
        match = re.search(r'\b' + label + r':\s*([0-9]+)\b', text)
        result[name] = int(match[1]) * 1024 if match else None
    if result['pss_bytes'] is None:
        match = re.search(r'^\s*TOTAL\s+([0-9]+)\s', text, re.M)
        result['pss_bytes'] = int(match[1]) * 1024 if match else None
    return result


def processes(text):
    found = []
    for line in text.splitlines():
        match = re.fullmatch(r'\s*([1-9][0-9]*)\s+(\S+)\s*', line)
        if match and (match[2] == PACKAGE or match[2].startswith(PACKAGE + ':')):
            found.append({'pid': int(match[1]), 'name': match[2]})
    return sorted(found, key=lambda item: item['pid'])


def percentile(values, fraction):
    if not values:
        return None
    ordered = sorted(values)
    return ordered[max(0, math.ceil(len(ordered) * fraction) - 1)]


def summarize(samples):
    values = [item['total_pss_bytes'] for item in samples
              if item.get('state') == 'measured' and item.get('total_pss_bytes') is not None]
    recent = samples[-10:]
    settled = ([item['total_pss_bytes'] for item in recent]
               if recent and all(item.get('state') == 'measured' and item.get('total_pss_bytes') is not None
                                 for item in recent) else [])
    return {
        'samples': len(samples), 'measured_samples': len(values),
        'incomplete_or_absent_samples': len(samples) - len(values),
        'peak_total_pss_bytes': max(values) if values else None,
        'sample_p90_total_pss_bytes': percentile(values, 0.90),
        'settled_median_total_pss_bytes': percentile(settled, 0.50),
        'production_p90_compliance': 'not_measured',
    }


def collect(args, *, execute=subprocess.run, clock=time.monotonic, sleep=time.sleep):
    def adb(*arguments):
        result = execute(['adb', '-s', args.serial, *arguments], capture_output=True,
                         text=True, timeout=20, check=False)
        if result.returncode:
            # Do not write arbitrary device logs or package data into reports.
            raise RuntimeError(f'adb command failed: {arguments[0]}')
        return result.stdout.strip()

    with zipfile.ZipFile(args.apk) as archive:
        if not any(re.fullmatch(r'lib/[^/]+/libapp\.so', name) for name in archive.namelist()):
            raise ValueError('The APK has no Flutter AOT application runtime')
    expected = digest(args.apk)
    installed = adb('shell', 'pm', 'path', PACKAGE).splitlines()
    if len(installed) != 1 or not installed[0].startswith('package:'):
        raise ValueError('Use the exact standalone release APK; split installs need separate package-set qualification')
    installed_path = installed[0].removeprefix('package:')
    if not re.fullmatch(r'/[A-Za-z0-9_./+=:@~-]+\.apk', installed_path):
        raise ValueError('Unexpected installed APK path')
    installed_hash = adb('shell', 'sha256sum', installed_path).split()
    if not installed_hash or installed_hash[0] != expected:
        raise ValueError('Installed APK differs from the supplied release artifact')
    package = adb('shell', 'dumpsys', 'package', PACKAGE)
    flags = re.findall(r'(?:pkgFlags|flags)=\[([^]]*)\]', package)
    if not flags or any('DEBUGGABLE' in value.split() for value in flags):
        raise ValueError('Installed package must have verified non-debuggable flags')
    qemu = adb('shell', 'getprop', 'ro.kernel.qemu')
    if args.device_kind == 'physical' and qemu == '1':
        raise ValueError('An emulator cannot provide physical-device evidence')
    ram = re.search(r'^MemTotal:\s*([0-9]+)\s+kB$', adb('shell', 'cat', '/proc/meminfo'), re.M)
    version = re.search(r'^\s*versionName=([^\s]+)', package, re.M)
    result = {
        'schema_version': 1, 'kind': 'android_release_memory_observation',
        'collected_at': datetime.now(timezone.utc).isoformat(),
        'source_sha': args.source_sha,
        'source_binding': 'operator_declared_source_with_verified_installed_artifact',
        'apk': args.apk.name, 'apk_sha256': expected, 'apk_bytes': args.apk.stat().st_size,
        'package': PACKAGE, 'version': version[1] if version else None,
        'channel': args.channel, 'backend': args.backend, 'scenario': args.scenario,
        'scenario_control': 'operator_performs_scenario_during_collection',
        'device': {
            'identity_sha256': hashlib.sha256(args.serial.encode()).hexdigest(),
            'kind': args.device_kind, 'kind_source': 'operator_declared_with_qemu_check',
            'qemu_property': qemu,
            'model': adb('shell', 'getprop', 'ro.product.model'),
            'sdk': adb('shell', 'getprop', 'ro.build.version.sdk'),
            'abi': adb('shell', 'getprop', 'ro.product.cpu.abi'),
            'ram_bytes': int(ram[1]) * 1024 if ram else None,
        },
        'status': 'collecting', 'samples': [],
    }
    args.output.parent.mkdir(parents=True, exist_ok=True)

    def save():
        result['summary'] = summarize(result['samples'])
        temporary = args.output.with_name(args.output.name + '.tmp')
        temporary.write_text(json.dumps(result, indent=2) + '\n', encoding='utf-8')
        temporary.replace(args.output)

    started = clock()
    try:
        while clock() - started < args.seconds:
            sample = {'elapsed_seconds': round(clock() - started, 3), 'processes': []}
            running = processes(adb('shell', 'ps', '-A', '-o', 'PID,NAME'))
            for process in running:
                counters = parse_meminfo(adb('shell', 'dumpsys', 'meminfo', '-d', str(process['pid'])))
                sample['processes'].append({**process, **counters})
            complete = bool(running) and all(p['pss_bytes'] is not None for p in sample['processes'])
            sample['state'] = 'measured' if complete else 'partial' if running else 'process_absent'
            sample['total_pss_bytes'] = sum(p['pss_bytes'] for p in sample['processes']) if complete else None
            # Per-process RSS is retained separately: shared pages mean summed
            # RSS is not the same metric as unique application memory.
            result['samples'].append(sample)
            save()
            sleep(min(args.interval, max(0, args.seconds - (clock() - started))))
        result['status'] = 'recorded' if result['summary']['measured_samples'] else 'no_measurements'
    except (Exception, KeyboardInterrupt) as error:
        result['status'] = 'interrupted'
        result['error_type'] = type(error).__name__
        save()
        raise
    save()
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--apk', required=True, type=Path)
    parser.add_argument('--serial', required=True)
    parser.add_argument('--source-sha', required=True)
    parser.add_argument('--channel', required=True, choices=('developer', 'firetv', 'play'))
    parser.add_argument('--backend', required=True)
    parser.add_argument('--device-kind', required=True, choices=('physical', 'emulator'))
    parser.add_argument('--scenario', required=True, choices=SCENARIOS)
    parser.add_argument('--seconds', type=float, default=60)
    parser.add_argument('--interval', type=float, default=2)
    parser.add_argument('--output', required=True, type=Path)
    args = parser.parse_args()
    if (not re.fullmatch(r'[0-9a-f]{40}', args.source_sha) or not args.apk.is_file()
            or not 1 <= args.seconds <= 86400 or not 0.25 <= args.interval <= 60):
        parser.error('Require an existing APK, full source SHA, 1–86400 seconds and 0.25–60 second interval')
    result = collect(args)
    print(json.dumps({'status': result['status'], 'summary': result['summary'], 'output': str(args.output)}))
    return 0 if result['status'] == 'recorded' else 2


if __name__ == '__main__':
    raise SystemExit(main())
