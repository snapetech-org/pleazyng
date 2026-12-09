#!/usr/bin/env python3
"""Compare all CLDR values and compiled size against equivalent constant maps.

This is a standalone full-catalog Dart AOT proxy, not an iOS app measurement.
Both programs retain the same production decoder, already used by the app.
"""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import shutil
import subprocess
import zlib

from pack_locale_display_data import ROOT, SOURCE, render, validate


ENTRYPOINT = r"""import 'dart:convert';
import 'dart:io';
import 'locale_names.g.dart';
import 'locale_units.g.dart';
import 'locale_lists.g.dart';
import 'packed_asset.dart';
void main(List<String> args) {
  if (args.length == 2 && args[0] == '--decode') {
    final d=jsonDecode(File(args[1]).readAsStringSync());
    stdout.write(decodePackedAsset((PackedAsset(asset:d['asset'],length:d['length'],sha256Digest:d['sha256Digest'],packedLength:d['packedLength'],packedSha256Digest:d['packedSha256Digest']),base64Decode(d['encoded']))));
    return;
  }
  if (args.length == 2 && args[0] == '--cold') {
    final rssBefore=ProcessInfo.currentRss;
    final timer=Stopwatch()..start();
    final first=localizedLanguageNames[args[1]];
    timer.stop(); final cold=timer.elapsedMicroseconds;
    timer..reset()..start();final second=localizedLanguageNames[args[1]];timer.stop();
    stdout.writeln(jsonEncode({'locale':args[1],'cold_microseconds':cold,'warm_microseconds':timer.elapsedMicroseconds,'identity_retained':identical(first,second),'rss_increase_bytes':ProcessInfo.currentRss-rssBefore}));
    return;
  }
  final values={'endonyms':localeEndonyms,'locales':{for(final tag in localizedLanguageNames.keys) tag:{'languages':localizedLanguageNames[tag],'territories':localizedTerritoryNames[tag],'scripts':localizedScriptNames[tag],'units':localizedUnitPatterns[tag],'lists':localizedUnitLists[tag]}}};
  stdout.write(jsonEncode(values));
}
"""


def run(command: list[str], directory: Path, log: Path) -> None:
    with log.open('wb') as output:
        subprocess.run(command, cwd=directory, stdout=output, stderr=subprocess.STDOUT, check=True)


def literal(value: object) -> str:
    return json.dumps(value, ensure_ascii=False).replace('$', r'\$')


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--root', type=Path, default=ROOT)
    parser.add_argument('--output', type=Path, required=True)
    parser.add_argument('--packages', type=Path)
    parser.add_argument('--dart', default='dart')
    args = parser.parse_args()
    root = args.root.resolve()
    output = args.output.resolve()
    if output == root or root in output.parents:
        raise ValueError('Write comparison artifacts outside the app checkout')
    packages = (args.packages or root / '.dart_tool/package_config.json').resolve(strict=True)
    data = json.loads((root / SOURCE).read_text())
    locales = json.loads((root / 'lib/i18n/locale_catalog.json').read_text())['locales']
    validate(data, locales)
    packed_sources = render(data)
    for name, contents in packed_sources.items():
        if (root / 'lib/i18n' / name).read_text() != contents:
            raise ValueError(f'Regenerate the maintained packed catalog before measurement: {name}')
    baseline = 'const localeEndonyms = <String,String>' + literal(data['endonyms']) + ';\n'
    for name, field in (('localizedLanguageNames', 'languages'), ('localizedTerritoryNames', 'territories'),
                        ('localizedScriptNames', 'scripts')):
        baseline += 'const ' + name + ' = <String,Map<String,String>>' + literal({tag: row[field] for tag, row in data['locales'].items()}) + ';\n'
    baseline_sources = {
        'locale_names.g.dart': baseline,
        'locale_units.g.dart': 'const localizedUnitPatterns = <String,Map<String,Map<String,Map<String,String>>>>'
                              + literal({tag: row['units'] for tag, row in data['locales'].items()}) + ';\n',
        'locale_lists.g.dart': 'const localizedUnitLists = <String,Map<String,List<String>>>'
                              + literal({tag: row['lists'] for tag, row in data['locales'].items()}) + ';\n',
    }
    output.mkdir(parents=True, exist_ok=False)
    reports = {}
    outputs = {}
    observations = {}
    for mode, sources in (('baseline', baseline_sources), ('packed', packed_sources)):
        folder = output / mode
        folder.mkdir()
        for name, contents in sources.items():
            (folder / name).write_text(contents.replace("'../utils/packed_asset.dart'", "'packed_asset.dart'"))
        shutil.copyfile(root / 'lib/utils/packed_asset.dart', folder / 'packed_asset.dart')
        helper = (root / 'lib/i18n/packed_locale_data.dart').read_text().replace("'../utils/packed_asset.dart'", "'packed_asset.dart'")
        (folder / 'packed_locale_data.dart').write_text(helper)
        (folder / 'main.dart').write_text(ENTRYPOINT)
        executable = folder / 'probe'
        run([args.dart, 'compile', 'exe', f'--packages={packages}', str(folder / 'main.dart'), '-o', str(executable)],
            folder, folder / 'compile.log')
        values = subprocess.check_output([str(executable)])
        outputs[mode] = values
        (folder / 'values.json').write_bytes(values)
        binary = executable.read_bytes()
        reports[mode] = {'executable_bytes': len(binary), 'executable_deflate6_bytes': len(zlib.compress(binary, 6)) - 6,
                         'executable_sha256': hashlib.sha256(binary).hexdigest(), 'output_bytes': len(values),
                         'output_sha256': hashlib.sha256(values).hexdigest()}
        observations[mode] = [json.loads(subprocess.check_output([str(executable), '--cold', locale])) for locale in locales]
    expected = {'endonyms': data['endonyms'], 'locales': data['locales']}
    if outputs['baseline'] != outputs['packed'] or json.loads(outputs['packed']) != expected:
        raise ValueError('Packed locale display data differs from the original constant-map representation')
    def count_strings(value):
        if isinstance(value, dict):
            return sum(count_strings(v) for v in value.values())
        if isinstance(value, list):
            return sum(count_strings(v) for v in value)
        return int(isinstance(value, str))
    inputs = (SOURCE, 'lib/i18n/locale_catalog.json', 'lib/i18n/packed_locale_data.dart',
              'lib/utils/packed_asset.dart', 'pubspec.lock',
              'scripts/codegen/pack_locale_display_data.py',
              'scripts/codegen/measure_locale_display_data.py')
    report = {'schema': 1, 'measurement': __doc__.split('\n\n')[1].strip(),
              'dart_version': subprocess.check_output([args.dart, '--version'], text=True).strip(),
              'source_sha256': hashlib.sha256((root / SOURCE).read_bytes()).hexdigest(),
              'input_sha256': {path: hashlib.sha256((root / path).read_bytes()).hexdigest() for path in inputs},
              'entrypoint_sha256': hashlib.sha256(ENTRYPOINT.encode()).hexdigest(),
              'packages_sha256': hashlib.sha256(packages.read_bytes()).hexdigest(),
              'locale_count': len(locales), 'identical_string_values': count_strings(expected),
              'original_key_order_preserved': True, 'shared_decoder_retained_in_both': True,
              'binaries': reports, 'cold_getter_observations': observations,
              'first_use_note': 'Fresh process per locale; host observations only, not device measurements.'}
    report['saved_bytes'] = {key: reports['baseline'][key] - reports['packed'][key]
                            for key in ('executable_bytes', 'executable_deflate6_bytes')}
    (output / 'measurement.json').write_text(json.dumps(report, indent=2) + '\n')
    print(json.dumps({'saved_bytes': report['saved_bytes'], 'identical_string_values': report['identical_string_values']}, indent=2))
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
