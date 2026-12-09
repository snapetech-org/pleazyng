#!/usr/bin/env python3
"""Pack Slang literal text and simple interpolation without changing its API.

Run after Slang and the Apple Store localization postprocessor. Only globally
compatible single literals and direct parameter interpolations are selected.
Formatting, links, plurals and other expressions stay canonical. Store-gated
values have separate catalogs under the same compile-time gate, so restricted
builds discard their bytes. English supplies its original fallback; locale
classes dispatch sparse tables through the generated inheritance chain.
"""

from __future__ import annotations

import argparse
import base64
from dataclasses import dataclass
import hashlib
import json
import lzma
from pathlib import Path
import re
import sys


ROOT = Path(__file__).resolve().parents[2]
DIRECTORY = Path('lib/i18n')
MARKER = '// Packed translations v2; inputs-sha256: '
CATALOG_IMPORT = "import 'packed_translations.dart';\n"
BLOCK = re.compile(r'// Path: ([^\n]+)\n(?:typedef[^\n]*\n)?class ([A-Za-z0-9_$]+)[^\n]*\{\n')
GETTER = re.compile(r'(?m)^(\t(?:@override )?String get ([A-Za-z0-9_$]+) => )(.+);\n')
GETTER_NAME = re.compile(r'(?m)^\t(?:@override )?String get ([A-Za-z0-9_$]+)\b')
LITERAL = re.compile(r"'(?:\\.|[^'\\])*'\Z")
CATALOG = re.compile(r'final _plainTextCatalog = PackedTranslationCatalog\(\n(.*?)\n\);\n', re.S)
DICTIONARY_BYTES = 4 * 1024 * 1024
METHOD = re.compile(r'(?m)^(\t(?:@override )?String ([A-Za-z0-9_$]+)\(([^\n]*)\)\s*=> )(.+);\n')
METHOD_NAME = re.compile(r'(?m)^\t(?:@override )?String ([A-Za-z0-9_$]+)\(')
PARAMETER = re.compile(r'required (Object|num|int) ([A-Za-z0-9_$]+)')
STORE_GATE = "appleStoreRestricted ? '' : ("
EXTRA_CATALOG = re.compile(
    r'final (_templateCatalog|_restrictedTemplateCatalog|_restrictedTextCatalog) = '
    r'(appleStoreRestricted \? null : )?(PackedTranslation(?:Template)?Catalog)\(\n(.*?)\n\);\n', re.S)


@dataclass(frozen=True)
class Getter:
    key: tuple[str, str]
    start: int
    end: int
    prefix: str
    expression: str


def blocks(source: str):
    matches = list(BLOCK.finditer(source))
    for index, match in enumerate(matches):
        yield match[1], match[2], match.end(), matches[index + 1].start() if index + 1 < len(matches) else len(source)


def literal_value(expression: str) -> str | None:
    """Decode only a Dart single-quoted literal with no interpolation.

    Unknown syntax fails closed. The differential Dart harness verifies the
    resulting strings against generated getters, including Unicode and escapes.
    """
    if not LITERAL.fullmatch(expression):
        return None
    pieces = []
    index = 1
    escapes = {'n': '\n', 'r': '\r', 't': '\t', 'b': '\b', 'f': '\f', 'v': '\v',
               '\\': '\\', "'": "'", '"': '"', '$': '$'}
    while index < len(expression) - 1:
        char = expression[index]
        index += 1
        if char == '$':
            return None
        if char != '\\':
            pieces.append(char)
            continue
        escaped = expression[index]
        index += 1
        if escaped in escapes:
            pieces.append(escapes[escaped])
        elif escaped in ('x', 'u'):
            if escaped == 'u' and expression[index:index + 1] == '{':
                end = expression.find('}', index + 1)
                digits = expression[index + 1:end] if end >= 0 else ''
                index = end + 1
            else:
                width = 2 if escaped == 'x' else 4
                digits = expression[index:index + width]
                index += width
                if len(digits) != width:
                    raise ValueError('Truncated Dart Unicode escape')
            if not re.fullmatch('[0-9a-fA-F]{1,6}', digits):
                raise ValueError('Unsupported Dart Unicode escape')
            value = int(digits, 16)
            if value > 0x10ffff:
                raise ValueError('Dart Unicode escape is outside the Unicode range')
            pieces.append(chr(value))
        else:
            raise ValueError(f'Unreviewed Dart string escape: \\{escaped}')
    # Dart strings use UTF-16. Combine escaped surrogate pairs before UTF-8 JSON
    # encoding; an unpaired surrogate requires review rather than lossy output.
    return ''.join(pieces).encode('utf-16-le', errors='surrogatepass').decode('utf-16-le')


def catalog_getters(source: str) -> tuple[dict[tuple[str, str], Getter], set[tuple[str, str]]]:
    getters = {}
    declarations = set()
    paths = set()
    for path, _, start, end in blocks(source):
        if path in paths:
            raise ValueError(f'Repeated Slang class path: {path}')
        paths.add(path)
        body = source[start:end]
        for match in GETTER_NAME.finditer(body):
            key = (path, match[1])
            if key in declarations:
                raise ValueError(f'Repeated Slang getter: {key}')
            declarations.add(key)
        for match in GETTER.finditer(body):
            key = (path, match[2])
            if literal_value(match[3]) is not None:
                getters[key] = Getter(key, start + match.start(), start + match.end(), match[1], match[3])
    if '<root>' not in paths:
        raise ValueError('Expected a generated root translation class')
    return getters, declarations


def input_fingerprint(root: Path) -> str:
    paths = sorted((root / DIRECTORY).glob('*.i18n.json'))
    paths += [root / name for name in ('slang.yaml', 'scripts/localization/pack_plain_translations.py',
                                      'scripts/localization/postprocess_apple_store_l10n.py')]
    digest = hashlib.sha256()
    for path in paths:
        digest.update(path.relative_to(root).as_posix().encode() + b'\0')
        digest.update(path.read_bytes())
        digest.update(b'\0')
    return digest.hexdigest()


def _descriptor(locale: str, values: list, *, name: str = '_plainTextCatalog',
                templates: bool = False, restricted: bool = False) -> str:
    raw = json.dumps(values, ensure_ascii=False, separators=(',', ':')).encode('utf-8')
    packed = lzma.compress(raw, format=lzma.FORMAT_XZ, check=lzma.CHECK_CRC64,
                           filters=[{'id': lzma.FILTER_LZMA2, 'preset': 9, 'dict_size': DICTIONARY_BYTES}])
    encoded = base64.b64encode(packed).decode('ascii')
    fragments = '\n'.join(f"    '{encoded[index:index + 100]}'" for index in range(0, len(encoded), 100))
    constructor = 'PackedTranslationTemplateCatalog' if templates else 'PackedTranslationCatalog'
    gate = 'appleStoreRestricted ? null : ' if restricted else ''
    return (
        f'final {name} = {gate}{constructor}(\n'
        f"  locale: '{locale}',\n"
        f'  entryCount: {len(values)},\n'
        f'  length: {len(raw)},\n'
        f"  sha256Digest: '{hashlib.sha256(raw).hexdigest()}',\n"
        f'  packedLength: {len(packed)},\n'
        f"  packedSha256Digest: '{hashlib.sha256(packed).hexdigest()}',\n"
        f'  encoded:\n{fragments},\n'
        ');\n\n'
    )


def method_parameters(signature: str) -> list[tuple[str, str]] | None:
    """Accept only the generated required named Object/num/int parameters."""
    if not signature.startswith('{') or not signature.endswith('}'):
        return None
    if PARAMETER.sub('', signature[1:-1]).strip(', '):
        return None
    parameters = [(match[2], match[1]) for match in PARAMETER.finditer(signature)]
    if not parameters or len(parameters) != len({name for name, _ in parameters}):
        return None
    return parameters


def interpolation_template(expression: str, parameters: list[str]) -> tuple[list[str | int], bool] | None:
    """Tokenize a single literal, allowing only direct named parameters.

    Integer tokens reference arguments; string tokens are literal text. User
    values cannot be confused with markers. Repeated parameters remain repeated
    tokens, preserving the locale's toString evaluation order and exceptions.
    """
    restricted = expression.startswith(STORE_GATE) and expression.endswith(')')
    if restricted:
        expression = expression[len(STORE_GATE):-1]
    if not LITERAL.fullmatch(expression):
        return None
    result = []
    begin = index = 1
    while index < len(expression) - 1:
        if expression[index] == '\\':
            index += 2
            continue
        if expression[index] != '$':
            index += 1
            continue
        result.append(literal_value("'" + expression[begin:index] + "'"))
        match = re.match(r'\$\{([A-Za-z0-9_$]+)\}|\$([A-Za-z0-9_$]+)', expression[index:])
        if match is None:
            return None
        name = match[1] or match[2]
        if name not in parameters:
            return None
        result.append(parameters.index(name))
        index += match.end()
        begin = index
    result.append(literal_value("'" + expression[begin:-1] + "'"))
    return result, restricted


@dataclass(frozen=True)
class TemplateMethod:
    start: int
    end: int
    prefix: str
    parameters: list[tuple[str, str]]
    template: list[str | int]
    restricted: bool


def catalog_methods(source: str, parameter_orders: dict | None = None) -> tuple[dict, set]:
    methods = {}
    declarations = set()
    for path, _, start, end in blocks(source):
        body = source[start:end]
        for match in METHOD_NAME.finditer(body):
            key = (path, match[1])
            if key in declarations:
                raise ValueError(f'Repeated Slang parameter method: {key}')
            declarations.add(key)
        for match in METHOD.finditer(body):
            key = (path, match[2])
            parameters = method_parameters(match[3])
            if parameters is None:
                continue
            order = (parameter_orders or {}).get(key, [name for name, _ in parameters])
            template = interpolation_template(match[4], order)
            if template is not None:
                methods[key] = TemplateMethod(start + match.start(), start + match.end(), match[1],
                                               parameters, template[0], template[1])
    return methods, declarations


def _dart_literal(value: str) -> str:
    return json.dumps(value, ensure_ascii=False).replace('$', r'\$')


def _pack_additional_members(sources: dict[str, str]) -> tuple[dict[str, str], dict]:
    english = catalog_methods(sources['strings_en.g.dart'])[0]
    orders = {key: [name for name, _ in method.parameters] for key, method in english.items()}
    parsed = {name: catalog_methods(source, orders) for name, source in sources.items()
              if name != 'strings.g.dart'}
    eligible = [key for key, method in english.items()
                if all(key not in declarations or (key in methods
                    and sorted(methods[key].parameters) == sorted(method.parameters)
                    and methods[key].restricted == method.restricted)
                    for methods, declarations in parsed.values())]
    groups = {restricted: [key for key in eligible if english[key].restricted == restricted]
              for restricted in (False, True)}
    gated_getters = {}
    getter_declarations = {}
    for name, source in sources.items():
        if name == 'strings.g.dart':
            continue
        getters = {}
        declarations = set()
        for path, _, start, end in blocks(source):
            body = source[start:end]
            declarations.update((path, match[1]) for match in GETTER_NAME.finditer(body))
            for match in GETTER.finditer(body):
                template = interpolation_template(match[3], [])
                if template is not None and template[1] and len(template[0]) == 1:
                    key = (path, match[2])
                    getters[key] = Getter(key, start + match.start(), start + match.end(),
                                          match[1], match[3][len(STORE_GATE):-1])
        gated_getters[name] = getters
        getter_declarations[name] = declarations
    gated_keys = [key for key in gated_getters['strings_en.g.dart']
                  if all(key not in getter_declarations[name] or key in getters
                         for name, getters in gated_getters.items())]
    outputs = dict(sources)
    removed_methods = removed_getters = 0
    for name, source in sources.items():
        if name == 'strings.g.dart':
            if eligible and CATALOG_IMPORT not in source:
                # The generated root file has imports; minimal test fixtures
                # can instead start with a library declaration.
                anchor = re.search(r'(?m)^import ', source)
                if anchor:
                    source = source[:anchor.start()] + CATALOG_IMPORT + source[anchor.start():]
                else:
                    library = re.search(r'(?m)^library[^;]*;\n', source)
                    if library is None:
                        raise ValueError('Unreviewed root Slang import layout')
                    source = source[:library.end()] + CATALOG_IMPORT + source[library.end():]
            outputs[name] = source
            continue
        changes = []
        methods = parsed[name][0]
        root_class = next(cls for path, cls, _, _ in blocks(source) if path == '<root>')
        root_line = f'\tlate final {root_class} _root = this; // ignore: unused_field\n'
        additions = []
        descriptors = []
        locale = name[len('strings_'):-len('.g.dart')]
        for restricted, keys in groups.items():
            if not keys:
                continue
            api = '$packedRestrictedTemplate' if restricted else '$packedTemplate'
            catalog = '_restrictedTemplateCatalog' if restricted else '_templateCatalog'
            for index, key in enumerate(keys):
                if key not in methods:
                    continue
                method = methods[key]
                replacement = ''
                if name == 'strings_en.g.dart':
                    fallback = 'const <Object>[' + ', '.join(
                        str(part) if isinstance(part, int) else _dart_literal(part)
                        for part in method.template) + ']'
                    arguments = '<Object>[' + ', '.join(orders[key]) + ']'
                    expression = f'formatPackedTranslation(_root.{api}({index}, {fallback}), {arguments})'
                    if restricted:
                        expression = STORE_GATE + expression + ')'
                    replacement = method.prefix + expression + ';\n'
                else:
                    removed_methods += 1
                changes.append((method.start, method.end, replacement))
            if name == 'strings_en.g.dart':
                additions.append(f'\n\tList<Object> {api}(int index, List<Object> fallback) => fallback;\n')
            else:
                values = [methods[key].template if key in methods else None for key in keys]
                if any(value is not None for value in values):
                    descriptors.append(_descriptor(locale, values, name=catalog, templates=True, restricted=restricted))
                    guard = 'appleStoreRestricted ? fallback : ' if restricted else ''
                    null_assertion = '!' if restricted else ''
                    additions.append(f'\n\t@override List<Object> {api}(int index, List<Object> fallback) => '
                                     f'{guard}{catalog}{null_assertion}[index] ?? super.{api}(index, fallback);\n')
        for index, key in enumerate(gated_keys):
            if key not in gated_getters[name]:
                continue
            getter = gated_getters[name][key]
            replacement = ''
            if name == 'strings_en.g.dart':
                replacement = getter.prefix + STORE_GATE + f'_root.$packedRestrictedText({index}, {getter.expression}));\n'
            else:
                removed_getters += 1
            changes.append((getter.start, getter.end, replacement))
        if gated_keys:
            if name == 'strings_en.g.dart':
                additions.append("\n\tString $packedRestrictedText(int index, String fallback) => appleStoreRestricted ? '' : (fallback);\n")
            else:
                values = [literal_value(gated_getters[name][key].expression) if key in gated_getters[name] else None
                          for key in gated_keys]
                if any(value is not None for value in values):
                    descriptors.append(_descriptor(locale, values, name='_restrictedTextCatalog', restricted=True))
                    additions.append("\n\t@override String $packedRestrictedText(int index, String fallback) => appleStoreRestricted ? '' : (_restrictedTextCatalog![index] ?? super.$packedRestrictedText(index, fallback));\n")
        for start, end, replacement in sorted(changes, reverse=True):
            source = source[:start] + replacement + source[end:]
        if descriptors and CATALOG_IMPORT not in source:
            source = source.replace("import 'strings.g.dart';\n", "import 'strings.g.dart';\n" + CATALOG_IMPORT)
        source = source.replace(root_line, root_line + ''.join(additions))
        source = source.replace('// Path: <root>', ''.join(descriptors) + '// Path: <root>', 1)
        outputs[name] = source
    return outputs, {'template_keys': len(groups[False]), 'restricted_template_keys': len(groups[True]),
                     'restricted_getter_keys': len(gated_keys), 'removed_template_overrides': removed_methods,
                     'removed_restricted_getter_overrides': removed_getters}


def transform(sources: dict[str, str], fingerprint: str) -> tuple[dict[str, str], dict]:
    if 'strings_en.g.dart' not in sources or 'strings.g.dart' not in sources:
        raise ValueError('Expected canonical English and root Slang outputs')
    locales = {name: source for name, source in sources.items() if name != 'strings.g.dart'}
    if any(MARKER in source or '$packedText' in source or '_plainTextCatalog' in source for source in sources.values()):
        raise ValueError('Regenerate canonical Slang before changing the packing recipe')
    parsed = {name: catalog_getters(source) for name, source in locales.items()}
    eligible = [key for key in parsed['strings_en.g.dart'][0]
                if all(key not in declarations or key in getters for getters, declarations in parsed.values())]
    if not eligible:
        raise ValueError('No safe plain getters found; review the pinned Slang output format')
    indexes = {key: index for index, key in enumerate(eligible)}
    result = dict(sources)
    removed = 0
    for name, source in locales.items():
        getters, _ = parsed[name]
        changes = []
        for key, getter in getters.items():
            if key not in indexes:
                continue
            replacement = ''
            if name == 'strings_en.g.dart':
                replacement = f'{getter.prefix}_root.$packedText({indexes[key]}, {getter.expression});\n'
            else:
                removed += 1
            changes.append((getter.start, getter.end, replacement))
        for start, end, replacement in sorted(changes, reverse=True):
            source = source[:start] + replacement + source[end:]
        root_class = next(class_name for path, class_name, _, _ in blocks(source) if path == '<root>')
        root_line = f'\tlate final {root_class} _root = this; // ignore: unused_field\n'
        if source.count(root_line) != 1:
            raise ValueError(f'Unreviewed Slang root layout in {name}')
        if name == 'strings_en.g.dart':
            source = source.replace(root_line, root_line + '\n\tString $packedText(int index, String fallback) => fallback;\n')
        else:
            values = [literal_value(getters[key].expression) if key in getters else None for key in eligible]
            if any(value is not None for value in values):
                if source.count("import 'strings.g.dart';\n") != 1:
                    raise ValueError(f'Unreviewed Slang imports in {name}')
                source = source.replace("import 'strings.g.dart';\n", "import 'strings.g.dart';\n" + CATALOG_IMPORT)
                source = source.replace('// Path: <root>', _descriptor(name[len('strings_'):-len('.g.dart')], values) + '// Path: <root>', 1)
                # Class binding preserves language even if $copyWith receives
                # metadata carrying a different locale. Parent dispatch keeps
                # fr-CA -> fr -> en and the other existing regional chains.
                method = '\n\t@override String $packedText(int index, String fallback) => _plainTextCatalog[index] ?? super.$packedText(index, fallback);\n'
                source = source.replace(root_line, root_line + method)
        result[name] = MARKER + fingerprint + '\n' + source
    result, additional = _pack_additional_members(result)
    return result, {'plain_getter_keys': len(eligible), 'removed_overrides': removed,
                    'locales': len(locales), 'input_sha256': fingerprint, **additional}


def _verify_catalog(body: str, *, name: str, count: int, templates: bool = False) -> tuple[int, int]:
    def integer(field):
        value = re.search(r'^  ' + field + r': (\d+),$', body, re.M)
        if value is None:
            raise ValueError(f'Missing packed translation field {field}: {name}')
        return int(value[1])

    def string(field):
        value = re.search(r"^  " + field + r": '([^']*)',$", body, re.M)
        if value is None:
            raise ValueError(f'Missing packed translation field {field}: {name}')
        return value[1]

    if integer('entryCount') != count:
        raise ValueError(f'Packed translation catalog length changed: {name}')
    encoded = ''.join(re.findall(r"^    '([A-Za-z0-9+/=]+)'[,]?$", body, re.M))
    packed = base64.b64decode(encoded, validate=True)
    if len(packed) != integer('packedLength') or hashlib.sha256(packed).hexdigest() != string('packedSha256Digest'):
        raise ValueError(f'Packed translation checksum mismatch: {name}')
    decoder = lzma.LZMADecompressor(format=lzma.FORMAT_XZ, memlimit=8 * 1024 * 1024)
    raw = decoder.decompress(packed, max_length=integer('length') + 1)
    if (not decoder.eof or decoder.unused_data or len(raw) != integer('length')
            or hashlib.sha256(raw).hexdigest() != string('sha256Digest')):
        raise ValueError(f'Decoded translation checksum mismatch: {name}')
    values = json.loads(raw)
    if not isinstance(values, list) or len(values) != count:
        raise ValueError(f'Invalid packed translation values: {name}')
    for value in values:
        if value is None:
            continue
        if not templates:
            valid = isinstance(value, str)
        else:
            valid = isinstance(value, list) and all(isinstance(part, str) or type(part) is int and part >= 0
                                                   for part in value)
        if not valid:
            raise ValueError(f'Invalid packed translation values: {name}')
    return len(packed), len(raw)


def verify_processed(sources: dict[str, str], fingerprint: str) -> dict:
    locales = {name: source for name, source in sources.items() if name != 'strings.g.dart'}
    english = locales.get('strings_en.g.dart', '')
    ids = [int(value) for value in re.findall(r'\bString get \w+ => _root\.\$packedText\((\d+), ', english)]
    if not ids or sorted(ids) != list(range(len(ids))):
        raise ValueError('Packed English getters do not cover one contiguous catalog')
    extra_counts = {}
    for catalog, api in (('_templateCatalog', '$packedTemplate'),
                         ('_restrictedTemplateCatalog', '$packedRestrictedTemplate'),
                         ('_restrictedTextCatalog', '$packedRestrictedText')):
        indices = [int(value) for value in re.findall(r'_root\.' + re.escape(api) + r'\((\d+), ', english)]
        if sorted(indices) != list(range(len(indices))):
            raise ValueError(f'Packed English {api} members do not cover one contiguous catalog')
        extra_counts[catalog] = len(indices)
    for line in english.splitlines():
        if re.search(r'_root\.\$packedRestricted(?:Text|Template)\(', line) and STORE_GATE not in line:
            raise ValueError('A restricted translation member lost its compile-time Store gate')
    packed_bytes = decoded_bytes = plain_packed_bytes = restricted_packed_bytes = 0
    for name, source in locales.items():
        if not source.startswith(MARKER + fingerprint + '\n'):
            raise ValueError(f'Packed translations are stale; run scripts/codegen.sh: {name}')
        if name == 'strings_en.g.dart':
            continue
        match = CATALOG.search(source)
        if match is None:
            if '_plainTextCatalog' in source:
                raise ValueError(f'Malformed packed translation descriptor: {name}')
        else:
            packed, decoded = _verify_catalog(match[1], name=name, count=len(ids))
            packed_bytes += packed
            plain_packed_bytes += packed
            decoded_bytes += decoded
        seen = set()
        for descriptor in EXTRA_CATALOG.finditer(source):
            catalog, gate, constructor, body = descriptor.groups()
            restricted = catalog.startswith('_restricted')
            templates = 'Template' in catalog or catalog == '_templateCatalog'
            if catalog in seen or bool(gate) != restricted or ('TemplateCatalog' in constructor) != templates:
                raise ValueError(f'Invalid or ungated packed translation descriptor: {name}/{catalog}')
            seen.add(catalog)
            packed, decoded = _verify_catalog(body, name=name + '/' + catalog,
                                              count=extra_counts[catalog], templates=templates)
            packed_bytes += packed
            decoded_bytes += decoded
            restricted_packed_bytes += packed if restricted else 0
        if any(catalog in source and catalog not in seen for catalog in extra_counts):
            raise ValueError(f'Malformed additional packed translation descriptor: {name}')
    return {'locales': len(locales), 'plain_getter_keys': len(ids),
            'template_keys': extra_counts['_templateCatalog'],
            'restricted_template_keys': extra_counts['_restrictedTemplateCatalog'],
            'restricted_getter_keys': extra_counts['_restrictedTextCatalog'],
            'packed_bytes': packed_bytes, 'plain_packed_bytes': plain_packed_bytes,
            'restricted_packed_bytes': restricted_packed_bytes,
            'decoded_bytes': decoded_bytes, 'input_sha256': fingerprint}


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--root', type=Path, default=ROOT)
    parser.add_argument('--check', action='store_true')
    args = parser.parse_args(argv)
    try:
        sources = {path.name: path.read_text(encoding='utf-8') for path in sorted((args.root / DIRECTORY).glob('strings*.g.dart'))}
        fingerprint = input_fingerprint(args.root)
        if any(MARKER in source for source in sources.values()):
            summary = verify_processed(sources, fingerprint)
        else:
            outputs, summary = transform(sources, fingerprint)
            if args.check:
                raise ValueError('Plain translations have not been packed; run scripts/codegen.sh')
            # Validate every table before changing a generated file.
            summary.update(verify_processed(outputs, fingerprint))
            for name, source in outputs.items():
                (args.root / DIRECTORY / name).write_text(source, encoding='utf-8')
        print(json.dumps(summary, sort_keys=True))
        return 0
    except (OSError, ValueError, lzma.LZMAError) as error:
        print(f'Plain translation packing failed: {error}', file=sys.stderr)
        return 1


if __name__ == '__main__':
    raise SystemExit(main())
