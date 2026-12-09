#!/usr/bin/env python3
"""Paired real Flutter product-kernel component measurement for widget dispatch.

Both variants retain every public Material/Cupertino localization member used by
the maintained differential test. This is a bounded Linux component measurement,
not the size of an app, an iOS binary, or an Apple-processed download.
"""

from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import subprocess
import urllib.parse
import zlib

from generate_widget_localizations import ROOT, OUTPUT, generate


def digest(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def compile_command(args: list[str], log: Path) -> None:
    result = subprocess.run(args, capture_output=True, text=True)
    log.write_text(result.stdout + result.stderr)
    if result.returncode:
        raise RuntimeError(f'Compiler failed; inspect {log}')


def locale_constructor(tag: str) -> str:
    if tag == 'zh':
        return "Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hans', countryCode: 'CN')"
    if tag == 'zh-Hant':
        return "Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant', countryCode: 'TW')"
    parts = tag.split('-')
    return f"Locale({', '.join(repr(part) for part in parts)})"


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--flutter-root', type=Path, required=True)
    parser.add_argument('--dart', type=Path, required=True)
    parser.add_argument('--packages', type=Path, required=True)
    parser.add_argument('--out', type=Path, required=True)
    args = parser.parse_args()
    sdk = args.flutter_root.resolve()
    out = args.out.resolve()
    if out == ROOT or ROOT in out.parents:
        parser.error('--out must be outside the repository')
    out.mkdir(parents=True, exist_ok=True)
    if (ROOT / OUTPUT).read_text() != generate(ROOT, sdk):
        raise ValueError('Production widget dispatch must match the pinned generator before measuring')
    package_source = args.packages.resolve()
    config = json.loads(package_source.read_text())
    for item in config['packages']:
        item['rootUri'] = urllib.parse.urljoin(package_source.as_uri(), item['rootUri'])
    packages = out / 'packages.json'
    packages.write_text(json.dumps(config))
    engine = sdk / 'bin/cache/artifacts/engine'
    frontend = engine / 'linux-x64/frontend_server_aot.dart.snapshot'
    snapshot = engine / 'linux-x64-release/gen_snapshot'
    platform = engine / 'common/flutter_patched_sdk_product'
    runtime = args.dart.resolve().with_name('dartaotruntime')
    surface = ROOT / 'test/i18n/widget_localization_surface.dart'
    tags = sorted(path.name.removesuffix('.i18n.json') for path in (ROOT / 'lib/i18n').glob('*.i18n.json'))
    template = '''import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'SURFACE';
EXTRA_IMPORT
Future<void> main() async {
  await initializeDateFormatting();
  final locales = <Locale>[LOCALES];
  final requested = Platform.environment['PROBE_LOCALE'];
  if (requested != null) locales.add(Locale(requested));
  for (final locale in locales) {
    final material = await MATERIAL.load(locale);
    final cupertino = await CUPERTINO.load(locale);
    print('${locale.toLanguageTag()} ${readMaterialSurface(material)} ${readCupertinoSurface(cupertino)}');
  }
  exit(0);
}
'''.replace('SURFACE', surface.as_uri()).replace('LOCALES', ','.join(map(locale_constructor, tags)))
    result = {'scope': __doc__.split('\n\n', 1)[1].strip(),
              'source_sha256': {'generated_dispatch': digest(ROOT / OUTPUT), 'surface': digest(surface),
                                'sdk_lock': digest(ROOT / 'scripts/localization/widget-localizations.lock.json')},
              'app_locale_tags': tags, 'variants': {}}
    for variant in ('upstream', 'app'):
        source = template.replace('EXTRA_IMPORT', f"import '{(ROOT / OUTPUT).as_uri()}';" if variant == 'app' else '')
        source = source.replace('MATERIAL', 'appMaterialLocalizationsDelegate' if variant == 'app'
                                else 'GlobalMaterialLocalizations.delegate')
        source = source.replace('CUPERTINO', 'appCupertinoLocalizationsDelegate' if variant == 'app'
                                else 'GlobalCupertinoLocalizations.delegate')
        main_file = out / f'{variant}.dart'
        main_file.write_text(source)
        dill = out / f'{variant}.dill'
        binary = out / f'{variant}.so'
        compile_command([str(runtime), str(frontend), '--sdk-root', str(platform), '--target=flutter',
                         '--aot', '--tfa', '--target-os', 'linux', '-Ddart.vm.product=true',
                         '--no-print-incremental-dependencies', '--packages', str(packages),
                         '--output-dill', str(dill), str(main_file)], out / f'{variant}-frontend.log')
        compile_command([str(snapshot), '--deterministic', '--snapshot_kind=app-aot-elf',
                         f'--elf={binary}', '--strip', str(dill)], out / f'{variant}-snapshot.log')
        data = binary.read_bytes()
        compressor = zlib.compressobj(6, zlib.DEFLATED, -15)
        compressed = compressor.compress(data) + compressor.flush()
        result['variants'][variant] = {'raw_bytes': len(data), 'deflate6_bytes': len(compressed),
                                       'sha256': digest(binary), 'harness_sha256': digest(main_file)}
    result['saved'] = {name: result['variants']['upstream'][name] - result['variants']['app'][name]
                       for name in ('raw_bytes', 'deflate6_bytes')}
    (out / 'measurement.json').write_text(json.dumps(result, indent=2) + '\n')
    print(json.dumps(result, indent=2))


if __name__ == '__main__':
    main()
