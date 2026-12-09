#!/usr/bin/env python3
"""Reproduce the bounded Unicode-table AOT size and exact-behavior comparison.

Inputs are the pinned pub archive and Unicode normalization fixture. Compilation
uses isolated package configs; the shared pub cache and repository are read-only.
The exhaustive transcript and timing harness never enter the size call graph.
"""

from __future__ import annotations

import argparse
import base64
import hashlib
import json
from pathlib import Path
import statistics
import subprocess
import time
import zlib

from verify_unorm_vendor import ROOT, load_lock, sha256, upstream_files, verify


def command(args: list[str], **kwargs) -> subprocess.CompletedProcess:
    return subprocess.run(args, check=True, capture_output=True, text=True, **kwargs)


def digest_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open('rb') as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b''):
            digest.update(block)
    return digest.hexdigest()


def size(path: Path) -> dict:
    data = path.read_bytes()
    compressor = zlib.compressobj(6, zlib.DEFLATED, -15)
    compressed = compressor.compress(data) + compressor.flush()
    return {'raw_bytes': len(data), 'deflate6_bytes': len(compressed), 'sha256': sha256(data)}


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--dart', type=Path, required=True)
    parser.add_argument('--archive', type=Path, required=True)
    parser.add_argument('--unicode-test', type=Path, required=True)
    parser.add_argument('--out', type=Path, required=True)
    parser.add_argument('--timing-runs', type=int, default=21)
    parser.add_argument('--node', type=Path, help='Also compile and run exhaustive scalar parity with dart2js')
    args = parser.parse_args()
    if args.timing_runs < 1:
        parser.error('--timing-runs must be positive')
    out = args.out.resolve()
    if out == ROOT or ROOT in out.parents:
        parser.error('--out must be a task scratch directory outside the checkout')
    out.mkdir(parents=True, exist_ok=True)
    lock = load_lock()
    vendor = verify(archive=args.archive)
    if digest_file(args.unicode_test) != lock['unicode_test']['sha256']:
        raise ValueError('Unicode test corpus SHA-256 differs from the pinned version')
    original = out / 'upstream'
    for name, data in upstream_files(args.archive, lock).items():
        path = original / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(data)
    dart = args.dart.resolve()
    runtime = dart.with_name('dartaotruntime')
    if not runtime.is_file():
        raise ValueError(f'Missing paired AOT runtime: {runtime}')
    result = {'scope': 'Linux-host Dart component; not an app, iOS or Apple-processed size',
              'dart': command([str(dart), '--version']).stdout.strip(),
              'vendor': vendor, 'unicode_test_sha256': lock['unicode_test']['sha256'],
              'harness_sha256': {}, 'variants': {}}
    paths = {'upstream': original, 'const': ROOT / lock['vendor_path']}
    for variant, package in paths.items():
        config = out / f'{variant}.packages.json'
        config.write_text(json.dumps({'configVersion': 2, 'packages': [{
            'name': 'unorm_dart', 'rootUri': package.as_uri() + '/',
            'packageUri': 'lib/', 'languageVersion': '2.12'}]}))
        record = {'compilation_seconds': {}}
        for probe in ('size', 'qualify', 'timing'):
            source = ROOT / f'scripts/localization/probes/unorm_{probe}.dart'
            result['harness_sha256'][probe] = digest_file(source)
            destination = out / f'{variant}-{probe}.aot'
            started = time.perf_counter()
            command([str(dart), 'compile', 'aot-snapshot', f'--packages={config}',
                     str(source), '-o', str(destination)])
            record['compilation_seconds'][probe] = round(time.perf_counter() - started, 6)
        record['size'] = size(out / f'{variant}-size.aot')
        nominal = command([str(runtime), str(out / f'{variant}-size.aot')]).stdout
        record['nominal_output_sha256'] = sha256(nominal.encode())
        transcript = out / f'{variant}.utf16.bin'
        qualification = json.loads(command([
            str(runtime), str(out / f'{variant}-qualify.aot'),
            str(args.unicode_test.resolve()), str(transcript)]).stdout)
        qualification['table_json_sha256'] = sha256(qualification.pop('table_json').encode())
        qualification['transcript_bytes'] = transcript.stat().st_size
        qualification['transcript_sha256'] = digest_file(transcript)
        record['qualification'] = qualification
        result['variants'][variant] = record
    baseline, candidate = result['variants']['upstream'], result['variants']['const']
    if baseline['qualification'] != candidate['qualification']:
        raise ValueError('Unicode or internal-cache behavior changed; see scratch transcripts')
    if baseline['nominal_output_sha256'] != candidate['nominal_output_sha256']:
        raise ValueError('Nominal normalization results changed')
    timings = {variant: [] for variant in paths}
    for run in range(args.timing_runs):
        order = tuple(paths) if run % 2 == 0 else tuple(reversed(paths))
        for variant in order:
            timings[variant].append(json.loads(command([
                str(runtime), str(out / f'{variant}-timing.aot')]).stdout))
    for variant, samples in timings.items():
        result['variants'][variant]['timing'] = {
            'fresh_processes': len(samples),
            **{name: {'median': statistics.median([sample[name] for sample in samples]),
                      'min': min(sample[name] for sample in samples),
                      'max': max(sample[name] for sample in samples)}
               for name in ('cold_us', 'warm_40000_calls_us')},
            'result_length': samples[0]['result_length']}
    if len({sample['result_length'] for samples in timings.values() for sample in samples}) != 1:
        raise ValueError('Timing harness results changed')
    result['saved'] = {key: baseline['size'][key] - candidate['size'][key]
                       for key in ('raw_bytes', 'deflate6_bytes')}
    if args.node:
        source = ROOT / 'scripts/localization/probes/unorm_web.dart'
        result['harness_sha256']['web'] = digest_file(source)
        web = {'node': command([str(args.node.resolve()), '--version']).stdout.strip(), 'variants': {}}
        for variant in paths:
            nominal_javascript = out / f'{variant}-size.js'
            command([str(dart), 'compile', 'js', '-O4', '--no-source-maps',
                     f'--packages={out / (variant + ".packages.json")}',
                     str(ROOT / 'scripts/localization/probes/unorm_size.dart'), '-o', str(nominal_javascript)])
            nominal_output = command([str(args.node.resolve()), str(nominal_javascript)]).stdout
            if sha256(nominal_output.encode()) != result['variants'][variant]['nominal_output_sha256']:
                raise ValueError('Nominal web normalization differs from the native result')
            javascript = out / f'{variant}-web.js'
            command([str(dart), 'compile', 'js', '-O4', '--no-source-maps', f'--packages={out / (variant + ".packages.json")}',
                     str(source), '-o', str(javascript)])
            transcript = out / f'{variant}-web.base64.txt'
            with transcript.open('w') as stream:
                subprocess.run([str(args.node.resolve()), str(javascript)], stdout=stream, check=True, text=True)
            digest = hashlib.sha256()
            byte_count = 0
            summary = None
            with transcript.open() as stream:
                for line in stream:
                    if line.startswith('{'):
                        if summary is not None:
                            raise ValueError('Repeated web qualification summary')
                        summary = json.loads(line)
                    else:
                        if summary is not None:
                            raise ValueError('Unexpected output after web qualification summary')
                        data = base64.b64decode(line.strip(), validate=True)
                        digest.update(data)
                        byte_count += len(data)
            if summary is None:
                raise ValueError('Missing web qualification summary')
            web['variants'][variant] = {**summary, 'transcript_bytes': byte_count,
                                        'transcript_sha256': digest.hexdigest()}
        if web['variants']['upstream'] != web['variants']['const']:
            raise ValueError('dart2js normalization behavior changed')
        web['nominal_sizes'] = {variant: size(out / f'{variant}-size.js') for variant in paths}
        result['web'] = web
    (out / 'measurement.json').write_text(json.dumps(result, indent=2) + '\n')
    print(json.dumps(result, indent=2))


if __name__ == '__main__':
    main()
