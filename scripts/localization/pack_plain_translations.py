#!/usr/bin/env python3
"""Pack plain Slang getters while preserving its typed API and control flow.

Run after Slang and the Apple Store localization postprocessor. Only single
literal getters whose overrides are also literals are selected. Formatting,
links, plurals, parameter methods and Store-gated expressions stay canonical.
The English getter supplies its original literal; other locales dispatch one
sparse table through the unchanged generated inheritance chain.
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
MARKER = '// Packed plain translations v1; inputs-sha256: '
CATALOG_IMPORT = "import 'packed_translations.dart';\n"
BLOCK = re.compile(r'// Path: ([^\n]+)\n(?:typedef[^\n]*\n)?class ([A-Za-z0-9_$]+)[^\n]*\{\n')
GETTER = re.compile(r'(?m)^(\t(?:@override )?String get ([A-Za-z0-9_$]+) => )(.+);\n')
GETTER_NAME = re.compile(r'(?m)^\t(?:@override )?String get ([A-Za-z0-9_$]+)\b')
LITERAL = re.compile(r"'(?:\\.|[^'\\])*'\Z")
CATALOG = re.compile(r'final _plainTextCatalog = PackedTranslationCatalog\(\n(.*?)\n\);\n', re.S)
DICTIONARY_BYTES = 4 * 1024 * 1024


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


def _descriptor(locale: str, values: list[str | None]) -> str:
    raw = json.dumps(values, ensure_ascii=False, separators=(',', ':')).encode('utf-8')
    packed = lzma.compress(raw, format=lzma.FORMAT_XZ, check=lzma.CHECK_CRC64,
                           filters=[{'id': lzma.FILTER_LZMA2, 'preset': 9, 'dict_size': DICTIONARY_BYTES}])
    encoded = base64.b64encode(packed).decode('ascii')
    fragments = '\n'.join(f"    '{encoded[index:index + 100]}'" for index in range(0, len(encoded), 100))
    return (
        'final _plainTextCatalog = PackedTranslationCatalog(\n'
        f"  locale: '{locale}',\n"
        f'  entryCount: {len(values)},\n'
        f'  length: {len(raw)},\n'
        f"  sha256Digest: '{hashlib.sha256(raw).hexdigest()}',\n"
        f'  packedLength: {len(packed)},\n'
        f"  packedSha256Digest: '{hashlib.sha256(packed).hexdigest()}',\n"
        f'  encoded:\n{fragments},\n'
        ');\n\n'
    )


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
    return result, {'plain_getter_keys': len(eligible), 'removed_overrides': removed,
                    'locales': len(locales), 'input_sha256': fingerprint}


def verify_processed(sources: dict[str, str], fingerprint: str) -> dict:
    locales = {name: source for name, source in sources.items() if name != 'strings.g.dart'}
    english = locales.get('strings_en.g.dart', '')
    ids = [int(value) for value in re.findall(r'\bString get \w+ => _root\.\$packedText\((\d+), ', english)]
    if not ids or sorted(ids) != list(range(len(ids))):
        raise ValueError('Packed English getters do not cover one contiguous catalog')
    packed_bytes = decoded_bytes = 0
    for name, source in locales.items():
        if not source.startswith(MARKER + fingerprint + '\n'):
            raise ValueError(f'Packed translations are stale; run scripts/codegen.sh: {name}')
        if name == 'strings_en.g.dart':
            continue
        match = CATALOG.search(source)
        if match is None:
            if '_plainTextCatalog' in source:
                raise ValueError(f'Malformed packed translation descriptor: {name}')
            continue
        body = match[1]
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
        if integer('entryCount') != len(ids):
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
        if not isinstance(values, list) or len(values) != len(ids) or any(value is not None and not isinstance(value, str) for value in values):
            raise ValueError(f'Invalid packed translation values: {name}')
        packed_bytes += len(packed)
        decoded_bytes += len(raw)
    return {'locales': len(locales), 'plain_getter_keys': len(ids),
            'packed_bytes': packed_bytes, 'decoded_bytes': decoded_bytes, 'input_sha256': fingerprint}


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
