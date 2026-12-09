#!/usr/bin/env python3
"""Reproduce the typed-catalog AOT comparison in an isolated scratch directory.

This deliberately accesses every generated getter and parameter method. It is
a full-access standalone Dart proxy, not a Flutter application/IPA measurement.
The same production XZ decoder is retained in both executables because fonts
and shaders already retain it in the real application. Flutter provider glue
is removed identically; actual Slang, intl and translation bodies remain.
"""

from __future__ import annotations

import argparse
import base64
import hashlib
import importlib.util
import json
from pathlib import Path
import platform
import re
import shutil
import subprocess
import sys
from urllib.parse import unquote, urlparse
import zlib

if __package__:
    from .pack_plain_translations import EXTRA_CATALOG, GETTER_NAME, blocks, input_fingerprint, transform, verify_processed
    from .postprocess_apple_store_l10n import process_source
else:
    from pack_plain_translations import EXTRA_CATALOG, GETTER_NAME, blocks, input_fingerprint, transform, verify_processed
    from postprocess_apple_store_l10n import process_source


ROOT = Path(__file__).resolve().parents[2]
METHOD = re.compile(r'(?m)^\t(?:@override )?String ([A-Za-z0-9_$]+)\(([^\n]*)\)\s*=>')


def run(command: list[str], directory: Path, log: Path) -> None:
    with log.open('wb') as output:
        result = subprocess.run(command, cwd=directory, stdout=output, stderr=subprocess.STDOUT)
    if result.returncode:
        raise ValueError(f'Command failed ({result.returncode}); see {log}')


def package_root(config_path: Path, name: str) -> Path:
    config = json.loads(config_path.read_text())
    matches = [item for item in config['packages'] if item['name'] == name]
    if len(matches) != 1:
        raise ValueError(f'Package configuration must resolve {name} exactly once')
    uri = urlparse(matches[0]['rootUri'])
    if uri.scheme not in ('', 'file'):
        raise ValueError(f'Expected a local resolved {name} package')
    path = Path(unquote(uri.path))
    return (config_path.parent / path).resolve() if not path.is_absolute() else path.resolve()


def standalone(source: str, name: str) -> str:
    source = source.replace("import 'package:flutter/widgets.dart';\n", '')
    source = source.replace("import 'package:plezy/i18n/locale_preferences.dart';", "import 'locale_preferences_stub.dart';")
    source = source.replace("import 'package:plezy/utils/apple_store_profile.dart';", "import 'apple_store_profile.dart';")
    source = source.replace('package:slang_flutter/slang_flutter.dart', 'package:slang/slang.dart')
    if name == 'strings.g.dart':
        source = source[:source.index('/// Method A: Simple')]
        source = source.replace('\tTranslations get translations => LocaleSettings.instance.getTranslations(this);\n', '')
    elif name == 'strings_en.g.dart':
        source = re.sub(r'^\tstatic Translations of\(BuildContext context\).+\n', '', source, flags=re.M)
    return source


def accessors(sources: dict[str, str]) -> tuple[str, str, str, list[tuple[str, str, str]], dict]:
    english = sources['strings_en.g.dart']
    class_paths = {}
    children = []
    getters = []
    methods = []
    for path, name, start, end in blocks(english):
        class_paths[name] = path
        body = english[start:end]
        getters += [(path, match[1]) for match in GETTER_NAME.finditer(body)]
        methods += [(path, match[1], match[2]) for match in METHOD.finditer(body)]
        children += [(path, match[1], match[2]) for match in re.finditer(r'late final ([\w$]+) ([\w$]+) = ', body)
                     if not match[2].startswith('_')]
    paths = {'<root>': ''}
    for _ in range(len(class_paths)):
        changed = False
        for parent, child, field in children:
            if parent in paths and child in class_paths and class_paths[child] not in paths:
                paths[class_paths[child]] = '.'.join(filter(None, (paths[parent], field)))
                changed = True
        if not changed:
            break
    if any(path not in paths for path, _ in getters):
        raise ValueError('Could not resolve every English typed getter')
    getter_calls = ['t.' + '.'.join(filter(None, (paths[path], name))) for path, name in getters]
    method_calls = []
    tracked_calls = []
    for path, name, parameters in methods:
        arguments = []
        tracked_arguments = []
        pattern = r'(?:required )?(Object|num|int) ([A-Za-z0-9_$]+)'
        for match in re.finditer(pattern, parameters):
            kind, parameter = match.groups()
            value = 'n' if kind == 'num' else 'n.toInt()' if kind == 'int' else json.dumps('ARG-' + parameter + '-日本語')
            arguments.append(f'{parameter}: {value}')
            tracked = value if kind != 'Object' else f'argument({json.dumps(parameter)})'
            tracked_arguments.append(f'{parameter}: {tracked}')
        if re.sub(pattern, '', parameters).strip('{}, '):
            raise ValueError(f'Unreviewed translation parameter signature: {parameters}')
        method_calls.append('t.' + '.'.join(filter(None, (paths[path], name))) + '(' + ', '.join(arguments) + ')')
        tracked_calls.append('() => t.' + '.'.join(filter(None, (paths[path], name))) + '(' + ', '.join(tracked_arguments) + ')')
    concrete = []
    for name, source in sources.items():
        if name in ('strings.g.dart', 'strings_en.g.dart'):
            continue
        class_name = next(cls for path, cls, _, _ in blocks(source) if path == '<root>')
        locale = re.search(r'locale: AppLocale\.([A-Za-z0-9_]+),', source)
        if locale is None:
            raise ValueError(f'No generated locale metadata in {name}')
        concrete.append((name, class_name, locale[1]))
    return (',\n'.join(getter_calls), ',\n'.join(method_calls), ',\n'.join(tracked_calls), concrete,
            {'getters': len(getters), 'parameter_methods': len(methods)})


def harness(sources: dict[str, str]) -> tuple[str, dict]:
    getters, methods, _, concrete, counts = accessors(sources)
    imports = '\n'.join(f"import '{name}' as direct_{index};" for index, (name, _, _) in enumerate(concrete))
    constructors = '\n'.join(f'AppLocale.{locale} => direct_{index}.{cls}(),'
                             for index, (_, cls, locale) in enumerate(concrete))
    template = '''import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'strings.g.dart';
import 'locale_preferences_stub.dart';
import 'packed_asset.dart';
IMPORTS
List<String> getters(Translations t) => [GETTERS];
List<String> methods(Translations t, num n) => [METHODS];
Translations direct(AppLocale locale) => switch(locale) {AppLocale.en => Translations(), CONSTRUCTORS};
String custom(num n, {String? zero, String? one, String? two, String? few, String? many, String? other}) => jsonEncode([n,zero,one,two,few,many,other]);
Future<void> main(List<String> args) async {
  // Keep the same production decoder in both AOT images. This optional mode
  // also lets a caller decode a separately supplied metadata/base64 fixture.
  if (args.length == 2 && args[0] == '--verify-shared-decoder') {
    final fixture=jsonDecode(File(args[1]).readAsStringSync());
    final value=decodePackedAsset((PackedAsset(asset:fixture['asset'], length:fixture['length'], sha256Digest:fixture['sha256Digest'], packedLength:fixture['packedLength'], packedSha256Digest:fixture['packedSha256Digest']),base64Decode(fixture['encoded'])));
    stdout.writeln(value.length);
    return;
  }
  final output=File(args[0]).openWrite();
  var count=0; final rows=<Map<String,Object>>[];
  final order=[AppLocale.frCa,...AppLocale.values.where((value)=>value!=AppLocale.frCa)];
  final start=Stopwatch()..start();
  void emit(String locale,String kind,List<String> values,[Object? detail]) {
    count+=values.length;
    output.writeln(jsonEncode([locale,kind,detail,values]));
  }
  for(final locale in order) {
    LocalePreferences.formattingLocaleName='en';
    final t=direct(locale);
    final timer=Stopwatch()..start();
    final first=getters(t);timer.stop();
    final cold=timer.elapsedMicroseconds;
    timer..reset()..start();final warm=getters(t);timer.stop();
    rows.add({'locale':locale.name,'cold_getters_microseconds':cold,'warm_getters_microseconds':timer.elapsedMicroseconds,'rss':ProcessInfo.currentRss});
    emit(locale.name,'direct',first);emit(locale.name,'warm',warm);
    final loaded=await locale.build();emit(locale.name,'async',getters(loaded));
    emit(locale.name,'sync',getters(locale.buildSync()));
    emit(locale.name,'copy',getters(t.$copyWith()));
    final mismatched=t.$copyWith(meta:TranslationMetadata<AppLocale,Translations>(locale:locale==AppLocale.en?AppLocale.fr:AppLocale.en,overrides:{},cardinalResolver:null,ordinalResolver:null));
    emit(locale.name,'copy-other-meta-locale',getters(mismatched));
    for(final format in ['en','de_DE','ar']) {
      LocalePreferences.formattingLocaleName=format;
      for(final n in <num>[0,1,2,5,11,101,1.5,1234.56]) {
        emit(locale.name,'parameters',methods(t,n),[format,n]);
      }
    }
    final changed=await locale.build(cardinalResolver:custom,ordinalResolver:custom);
    emit(locale.name,'custom-resolvers',methods(changed,12));
    await output.flush();
  }
  await output.close();
  final rss=ProcessInfo.currentRss;
  final digest=await sha256.bind(File(args[0]).openRead()).first;
  File(args[1]).writeAsStringSync(jsonEncode({'values':count,'elapsed_ms':start.elapsedMilliseconds,'sha256':digest.toString(),'rss_after_values':rss,'max_rss':ProcessInfo.maxRss,'locales':rows}));
}
'''
    for key, value in (('IMPORTS', imports), ('GETTERS', getters), ('METHODS', methods), ('CONSTRUCTORS', constructors)):
        template = template.replace(key, value)
    return template, counts


def conversion_harness(sources: dict[str, str]) -> str:
    """Exercise stateful and throwing Object conversions outside the size probe.

    Keeping these custom Object types in a separate executable preserves the
    original size probe's type flow and its comparability with earlier rounds.
    """
    _, _, tracked, concrete, _ = accessors(sources)
    imports = '\n'.join(f"import '{name}' as direct_{index};" for index, (name, _, _) in enumerate(concrete))
    constructors = '\n'.join(f'AppLocale.{locale} => direct_{index}.{cls}(),'
                             for index, (_, cls, locale) in enumerate(concrete))
    template = '''import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'strings.g.dart';
IMPORTS
List<String Function()> parameterCases(Translations t, num n, Object Function(String) argument) => [PARAMETER_CASES];
class TracedArgument {
  TracedArgument(this.name,this.trace,this.throwAt);
  final String name;final List<String> trace;final int throwAt;
  @override String toString(){
    trace.add(name);
    if(trace.length==throwAt) throw StateError('conversion:'+name);
    return name+'#'+trace.length.toString()+r' ${marker} [0] '+'日本語';
  }
}
Translations direct(AppLocale locale) => switch(locale) {AppLocale.en => Translations(), CONSTRUCTORS};
Future<void> main(List<String> args) async {
  final output=File(args[0]).openWrite();
  var count=0;
  for(final locale in AppLocale.values) {
    final t=direct(locale);
    for(final throwAt in [0,1,2]) {
      final trace=<String>[];
      final cases=parameterCases(t,12,(name)=>TracedArgument(name,trace,throwAt));
      for(var index=0;index<cases.length;index++) {
        trace.clear();String result;
        try {result=cases[index]();} catch(error) {result='error:'+error.toString();}
        output.writeln(jsonEncode([locale.name,throwAt,index,result,trace]));
        count++;
      }
    }
    await output.flush();
  }
  await output.close();
  final digest=await sha256.bind(File(args[0]).openRead()).first;
  File(args[1]).writeAsStringSync(jsonEncode({'cases':count,'sha256':digest.toString()}));
}
'''
    for key, value in (('IMPORTS', imports), ('PARAMETER_CASES', tracked), ('CONSTRUCTORS', constructors)):
        template = template.replace(key, value)
    return template


def measure_latency(dart: str, packages: Path, output: Path, sources: dict[str, str]) -> dict:
    """Time one actual plain getter in a fresh AOT process for each locale.

    Regional parents start cold too, rather than benefiting from the preceding
    locale's decode. These small executables are latency probes only; their
    code size is deliberately not used for the full-access size comparison.
    """
    _, _, _, concrete, _ = accessors(sources)
    imports = '\n'.join(f"import '{name}' as direct_{index};" for index, (name, _, _) in enumerate(concrete))
    constructors = '\n'.join(f'AppLocale.{locale} => direct_{index}.{cls}(),'
                             for index, (_, cls, locale) in enumerate(concrete))
    entrypoint = '''import 'dart:convert';
import 'dart:io';
import 'strings.g.dart';
IMPORTS
Translations direct(AppLocale locale) => switch(locale) {AppLocale.en => Translations(), CONSTRUCTORS};
void main(List<String> args) {
  final locale=AppLocale.values.singleWhere((value)=>value.name==args.single);
  final t=direct(locale);
  final rssBefore=ProcessInfo.currentRss;
  final timer=Stopwatch()..start();
  final first=t.mediaConveniences.readNext;timer.stop();
  final cold=timer.elapsedMicroseconds;
  final rssAfter=ProcessInfo.currentRss;
  timer..reset()..start();final warm=t.mediaConveniences.readNext;timer.stop();
  stdout.writeln(jsonEncode({'locale':locale.name,'value':first,'warm_value':warm,
    'cold_microseconds':cold,'warm_microseconds':timer.elapsedMicroseconds,
    'rss_before':rssBefore,'rss_after':rssAfter}));
}
'''.replace('IMPORTS', imports).replace('CONSTRUCTORS', constructors)
    results = {'getter': 'mediaConveniences.readNext', 'fresh_process_per_locale': True,
               'baseline_and_packed_interleaved_after_compilation': True,
               'note': 'Host timings; device latency is unmeasured. RSS includes the Dart runtime and allocator.',
               'baseline': [], 'packed': []}
    locales = ['en'] + [locale for _, _, locale in concrete]
    for mode in ('baseline', 'packed'):
        folder = output / mode
        (folder / 'latency.dart').write_text(entrypoint)
        executable = folder / 'latency'
        run([dart, 'compile', 'exe', f'--packages={packages}', 'latency.dart', '-o', str(executable)],
            folder, folder / 'compile-latency.log')
    for locale in locales:
        for mode in ('baseline', 'packed'):
            folder = output / mode
            observed = subprocess.check_output([str(folder / 'latency'), locale], cwd=folder, text=True)
            results[mode].append(json.loads(observed))
    if [(row['locale'], row['value'], row['warm_value']) for row in results['baseline']] != [
            (row['locale'], row['value'], row['warm_value']) for row in results['packed']]:
        raise ValueError('Fresh-process getter values differ')
    return results


def measure_template_latency(dart: str, packages: Path, output: Path, sources: dict[str, str]) -> dict:
    """Measure a real two-argument template, separately from the size probe."""
    _, _, _, concrete, _ = accessors(sources)
    imports = '\n'.join(f"import '{name}' as direct_{index};" for index, (name, _, _) in enumerate(concrete))
    constructors = '\n'.join(f'AppLocale.{locale} => direct_{index}.{cls}(),'
                             for index, (_, cls, locale) in enumerate(concrete))
    entrypoint = '''import 'dart:convert';
import 'dart:io';
import 'strings.g.dart';
IMPORTS
Translations direct(AppLocale locale) => switch(locale) {AppLocale.en => Translations(), CONSTRUCTORS};
void main(List<String> args) {
  final locale=AppLocale.values.singleWhere((value)=>value.name==args[0]);
  final t=direct(locale);
  final rssBefore=ProcessInfo.currentRss;
  final timer=Stopwatch()..start();
  final first=t.common.episodeNumberTitle(number:args[1],title:args[2]);timer.stop();
  final cold=timer.elapsedMicroseconds;
  final rssAfter=ProcessInfo.currentRss;
  timer..reset()..start();
  final warm=t.common.episodeNumberTitle(number:args[1],title:args[2]);timer.stop();
  final warmMicros=timer.elapsedMicroseconds;
  var length=0;
  timer..reset()..start();
  for(var index=0;index<10000;index++) {
    length+=t.common.episodeNumberTitle(number:index,title:args[2]).length;
  }
  timer.stop();
  stdout.writeln(jsonEncode({'locale':locale.name,'value':first,'warm_value':warm,
    'cold_microseconds':cold,'warm_microseconds':warmMicros,
    'repeat_count':10000,'repeat_microseconds':timer.elapsedMicroseconds,'repeat_total_length':length,
    'rss_before':rssBefore,'rss_after':rssAfter}));
}
'''.replace('IMPORTS', imports).replace('CONSTRUCTORS', constructors)
    results = {'method': 'common.episodeNumberTitle', 'fresh_process_per_locale': True,
               'baseline_and_packed_interleaved_after_compilation': True,
               'note': 'Host timings; device latency is unmeasured. Repeated calls vary the episode number.',
               'baseline': [], 'packed': []}
    locales = ['en'] + [locale for _, _, locale in concrete]
    for mode in ('baseline', 'packed'):
        folder = output / mode
        (folder / 'template-latency.dart').write_text(entrypoint)
        executable = folder / 'template-latency'
        run([dart, 'compile', 'exe', f'--packages={packages}', 'template-latency.dart', '-o', str(executable)],
            folder, folder / 'compile-template-latency.log')
    for locale in locales:
        for mode in ('baseline', 'packed'):
            folder = output / mode
            observed = subprocess.check_output([str(folder / 'template-latency'), locale, '17', '日本語 ${marker}'],
                                              cwd=folder, text=True)
            results[mode].append(json.loads(observed))
    keys = ('locale', 'value', 'warm_value', 'repeat_total_length')
    if [[row[key] for key in keys] for row in results['baseline']] != [
            [row[key] for key in keys] for row in results['packed']]:
        raise ValueError('Fresh-process template values differ')
    return results


def prior_packing(root: Path, output: Path, revision: str, canonical: dict[str, str]) -> tuple[dict, str, str]:
    """Replay an earlier committed packing recipe against the same messages.

    Only its packing generator and runtime helper are used. Canonical Slang,
    Store processing, calls, shared decoder and compiler stay the same.
    """
    commit = subprocess.check_output(['git', 'rev-parse', '--verify', revision + '^{commit}'], cwd=root, text=True).strip()
    recipe_path = output / 'baseline_recipe.py'
    recipe_path.write_bytes(subprocess.check_output(
        ['git', 'show', commit + ':scripts/localization/pack_plain_translations.py'], cwd=root))
    specification = importlib.util.spec_from_file_location('packed_translation_baseline_recipe', recipe_path)
    if specification is None or specification.loader is None:
        raise ValueError('Could not load the selected baseline packing recipe')
    module = importlib.util.module_from_spec(specification)
    sys.modules[specification.name] = module
    specification.loader.exec_module(module)
    sources, _ = module.transform(canonical, input_fingerprint(root))
    helper = subprocess.check_output(
        ['git', 'show', commit + ':lib/i18n/packed_translations.dart'], cwd=root, text=True)
    return sources, helper, commit


def restricted_catalog_payloads(sources: dict[str, str]) -> list[bytes]:
    result = []
    for source in sources.values():
        for descriptor in EXTRA_CATALOG.finditer(source):
            if descriptor[1].startswith('_restricted'):
                encoded = ''.join(re.findall(r"^    '([A-Za-z0-9+/=]+)'[,]?$", descriptor[4], re.M))
                base64.b64decode(encoded, validate=True)
                result.append(encoded.encode('ascii'))
    return result


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--root', type=Path, default=ROOT)
    parser.add_argument('--output', type=Path, required=True, help='New scratch directory; never a directory inside the app checkout')
    parser.add_argument('--packages', type=Path, help='Existing resolved package_config.json; does not change dependency resolution')
    parser.add_argument('--dart', default='dart')
    parser.add_argument('--profiles', default='normal,store', help='Comma-separated normal/store profiles')
    parser.add_argument('--baseline-ref', help='Compare with this committed packing recipe instead of unpacked Slang')
    args = parser.parse_args(argv)
    try:
        root = args.root.resolve()
        output = args.output.resolve()
        packages = (args.packages or root / '.dart_tool/package_config.json').resolve(strict=True)
        if output == root or root in output.parents:
            raise ValueError('AOT measurement output must stay outside the app checkout')
        profiles = args.profiles.split(',')
        if not profiles or len(set(profiles)) != len(profiles) or set(profiles) - {'normal', 'store'}:
            raise ValueError('Profiles must be normal and/or store')
        slang = package_root(packages, 'slang')
        version = re.search(r'^version:\s*([^\s]+)', (slang / 'pubspec.yaml').read_text(), re.M)
        if version is None or version[1] != '4.18.0':
            raise ValueError('This comparison expects the reviewed Slang 4.18.0 generator')
        output.mkdir(parents=True, exist_ok=False)
        canonical = output / 'canonical'
        (canonical / 'lib/i18n').mkdir(parents=True)
        for path in (root / 'lib/i18n').glob('*.i18n.json'):
            shutil.copyfile(path, canonical / 'lib/i18n' / path.name)
        for name in ('pubspec.yaml', 'slang.yaml'):
            shutil.copyfile(root / name, canonical / name)
        run([args.dart, f'--packages={packages}', str(slang / 'bin/slang.dart')], canonical, output / 'slang.log')
        canonical_sources = {}
        for path in sorted((canonical / 'lib/i18n').glob('strings*.g.dart')):
            canonical_sources[path.name], _ = process_source(path.read_text(), needs_profile_import=path.name != 'strings_en.g.dart')
        packed_sources, packing = transform(canonical_sources, input_fingerprint(root))
        packing.update(verify_processed(packed_sources, packing['input_sha256']))
        packing['canonical_generated_source_bytes'] = sum(len(source.encode('utf-8')) for source in canonical_sources.values())
        packing['packed_generated_source_bytes'] = sum(len(source.encode('utf-8')) for source in packed_sources.values())
        mismatches = [name for name, contents in packed_sources.items() if (root / 'lib/i18n' / name).read_text() != contents]
        if mismatches:
            raise ValueError('Canonical generator/packer differs from maintained output: ' + ', '.join(mismatches))
        current_helper = (root / 'lib/i18n/packed_translations.dart').read_text()
        baseline_sources, baseline_helper, baseline_commit = canonical_sources, current_helper, None
        if args.baseline_ref:
            baseline_sources, baseline_helper, baseline_commit = prior_packing(root, output, args.baseline_ref, canonical_sources)
        restricted_payloads = restricted_catalog_payloads(packed_sources)
        entrypoint, counts = harness(canonical_sources)
        conversion_entrypoint = conversion_harness(canonical_sources)
        for mode, sources in (('baseline', baseline_sources), ('packed', packed_sources)):
            folder = output / mode
            folder.mkdir()
            for name, contents in sources.items():
                (folder / name).write_text(standalone(contents, name))
            (folder / 'main.dart').write_text(entrypoint)
            (folder / 'conversion.dart').write_text(conversion_entrypoint)
            (folder / 'locale_preferences_stub.dart').write_text("class LocalePreferences { static String formattingLocaleName = 'en'; }\n")
            shutil.copyfile(root / 'lib/utils/apple_store_profile.dart', folder / 'apple_store_profile.dart')
            shutil.copyfile(root / 'lib/utils/packed_asset.dart', folder / 'packed_asset.dart')
            service = (baseline_helper if mode == 'baseline' else current_helper).replace("'../utils/packed_asset.dart'", "'packed_asset.dart'")
            (folder / 'packed_translations.dart').write_text(service)
        result = {'schema': 1, 'measurement': 'Full-access standalone Dart AOT proxy, not a Flutter app or Apple download size.',
                  'platform': platform.system(), 'architecture': platform.machine(),
                  'dart_version': subprocess.check_output([args.dart, '--version'], text=True).strip(),
                  'slang_version': version[1], 'shared_production_xz_decoder_retained': True,
                  'canonical_generator_reproduced_packed_sources': True, 'baseline_packing_commit': baseline_commit,
                  'parameter_conversion_probes': {'throw_at_conversion': [0, 1, 2], 'records_conversion_order': True,
                                                  'separate_executable_excluded_from_size_measurement': True},
                  **counts, 'packing': packing, 'profiles': {}}
        for profile in profiles:
            outcomes = {}
            for mode in ('baseline', 'packed'):
                folder = output / mode
                executable = folder / f'probe-{profile}'
                command = [args.dart, 'compile', 'exe', f'--packages={packages}',
                           f'-DAPPLE_STORE_RESTRICTED={str(profile == "store").lower()}', 'main.dart', '-o', str(executable)]
                run(command, folder, folder / f'compile-{profile}.log')
                corpus = folder / f'values-{profile}.jsonl'
                observations = folder / f'run-{profile}.json'
                run([str(executable), str(corpus), str(observations)], folder, folder / f'run-{profile}.log')
                native = executable.read_bytes()
                if mode == 'packed':
                    present = sum(value in native for value in restricted_payloads)
                    expected = 0 if profile == 'store' else len(restricted_payloads)
                    if present != expected:
                        raise ValueError(f'Restricted catalog elimination differs for {profile}: {present}/{len(restricted_payloads)} present')
                outcomes[mode] = {'executable_bytes': len(native), 'executable_deflate6_bytes': len(zlib.compress(native, 6)) - 6,
                                  'executable_sha256': hashlib.sha256(native).hexdigest(), 'corpus_bytes': corpus.stat().st_size,
                                  **json.loads(observations.read_text())}
            if outcomes['baseline']['sha256'] != outcomes['packed']['sha256']:
                raise ValueError(f'Typed translations differ for the {profile} profile; retain and inspect the two output corpora')
            result['profiles'][profile] = {'identical_outputs': True, **outcomes,
                                          'restricted_catalogs_checked': len(restricted_payloads),
                                          'restricted_catalogs_present': present,
                                          'executable_bytes_saved': outcomes['baseline']['executable_bytes'] - outcomes['packed']['executable_bytes'],
                                          'executable_deflate6_bytes_saved': outcomes['baseline']['executable_deflate6_bytes'] - outcomes['packed']['executable_deflate6_bytes']}
            conversions = {}
            for mode in ('baseline', 'packed'):
                folder = output / mode
                executable = folder / f'conversion-{profile}'
                run([args.dart, 'compile', 'exe', f'--packages={packages}',
                     f'-DAPPLE_STORE_RESTRICTED={str(profile == "store").lower()}', 'conversion.dart', '-o', str(executable)],
                    folder, folder / f'compile-conversion-{profile}.log')
                corpus = folder / f'conversion-values-{profile}.jsonl'
                observations = folder / f'conversion-run-{profile}.json'
                run([str(executable), str(corpus), str(observations)], folder, folder / f'run-conversion-{profile}.log')
                conversions[mode] = json.loads(observations.read_text())
            if conversions['baseline'] != conversions['packed']:
                raise ValueError(f'Parameter conversion behavior differs for the {profile} profile; inspect the conversion corpora')
            result['profiles'][profile]['parameter_conversions'] = {'identical_results_and_order': True, **conversions}
            (output / 'measurement.json').write_text(json.dumps(result, indent=2) + '\n')
            print(f"{profile}: {outcomes['packed']['values']} equal values; {result['profiles'][profile]['executable_bytes_saved']} AOT bytes saved", flush=True)
        result['first_getter_latency'] = measure_latency(args.dart, packages, output, canonical_sources)
        result['first_template_latency'] = measure_template_latency(args.dart, packages, output, canonical_sources)
        (output / 'measurement.json').write_text(json.dumps(result, indent=2) + '\n')
        return 0
    except (OSError, ValueError, subprocess.CalledProcessError) as error:
        print(f'Packed translation measurement failed: {error}', file=sys.stderr)
        return 1


if __name__ == '__main__':
    raise SystemExit(main())
