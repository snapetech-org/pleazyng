"""Verify size-oriented native link profiles against the exported IPA bytes.

Use the selected product checkout's verifiers. Historical product revisions
without these profiles retain their original validation. Only native images,
bundle metadata and the DV build receipt are staged; assets remain in the IPA.
"""
from __future__ import annotations

import json
import os
from pathlib import Path, PurePosixPath
import plistlib
import shutil
import stat
import subprocess
import sys
import tempfile
import zipfile


MAX_IMAGE_BYTES = 1024 ** 3
MAX_NATIVE_BYTES = 2 * 1024 ** 3


def _child(value: str) -> str:
    if (not isinstance(value, str) or not value or value in ('.', '..')
            or PurePosixPath(value).name != value or '\\' in value):
        raise ValueError('Invalid native bundle executable name')
    return value


def _run_json(command: list[str], source_root: Path) -> dict:
    environment = os.environ.copy()
    # Archive tooling can run from another checkout or verify an older build.
    # Its ambient defines must not override the selected product's generated
    # build configuration. The in-Xcode verifier still uses active build flags.
    environment.pop('DART_DEFINES', None)
    result = subprocess.run(command, cwd=source_root, env=environment,
                            capture_output=True, text=True, check=False)
    if result.returncode:
        raise ValueError('Exported native profile verification failed: ' + result.stderr[-3000:].strip())
    report = json.loads(result.stdout)
    if not isinstance(report, dict):
        raise ValueError('Native profile verifier returned invalid evidence')
    return report


def verify_native_profiles(archive: zipfile.ZipFile, *, source_root: Path,
                           app_root: str, platform: str) -> dict:
    source_root = source_root.resolve(strict=True)
    plugins = source_root / 'scripts/apple/select_ios_plugins.py'
    dv = source_root / 'tools/dv-engine/apple_runtime_abi.py'
    codecs = source_root / 'scripts/apple/verify_ffmpeg_codec_registry.py'
    whisper = source_root / 'scripts/apple/whisper_ios_exports.py'
    check_plugins = platform == 'ios' and plugins.is_file()
    check_dv = dv.is_file() and (source_root / 'native/dv/apple/Runtime.exports').is_file()
    # The selected product source owns this requirement. A current workflow
    # verifying an older product must not apply its own newer codec policy.
    check_codecs = platform == 'ios' and codecs.is_file()
    check_whisper = platform == 'ios' and whisper.is_file()
    if not check_plugins and not check_dv and not check_codecs and not check_whisper:
        return {'verified': False, 'reason': 'Selected product source predates native size profiles'}

    prefix = PurePosixPath(app_root)
    if (prefix.is_absolute() or '..' in prefix.parts or len(prefix.parts) != 2
            or prefix.parts[0] != 'Payload' or prefix.suffix != '.app' or '\\' in app_root):
        raise ValueError('Invalid IPA app root for native profile verification')
    entries = {}
    for entry in archive.infolist():
        if entry.filename in entries:
            raise ValueError('Duplicate IPA entry while verifying native profiles')
        entries[entry.filename] = entry

    def read_info(path: str) -> dict:
        entry = entries.get(path)
        if entry is None or not 0 < entry.file_size <= 1024 * 1024:
            raise ValueError('Missing or oversized native bundle Info.plist')
        info = plistlib.loads(archive.read(entry))
        if not isinstance(info, dict):
            raise ValueError('Invalid native bundle Info.plist')
        return info

    bundles = {app_root}
    for name in entries:
        relative = PurePosixPath(name).parts
        if (len(relative) >= 4 and relative[:2] == prefix.parts
                and relative[2] == 'Frameworks' and relative[3].endswith('.framework')):
            bundles.add('/'.join(relative[:4]))
    selected = set()
    for bundle in sorted(bundles):
        info_path = bundle + '/Info.plist'
        info = read_info(info_path)
        selected.update((info_path, bundle + '/' + _child(info.get('CFBundleExecutable'))))
    if check_dv:
        selected.add(app_root + '/PlezyNGDVRuntime.provenance.json')

    total = 0
    with tempfile.TemporaryDirectory(prefix='pleazyng-native-ipa-') as temporary:
        stage = Path(temporary)
        for name in sorted(selected):
            entry = entries.get(name)
            if entry is None:
                raise ValueError('Native profile input is missing from exported IPA: ' + name)
            if (entry.flag_bits & 1 or stat.S_ISLNK(entry.external_attr >> 16)
                    or not 0 < entry.file_size <= MAX_IMAGE_BYTES):
                raise ValueError('Invalid native profile IPA entry: ' + name)
            relative = PurePosixPath(name)
            if relative.is_absolute() or '..' in relative.parts or '\\' in name:
                raise ValueError('Unsafe native profile IPA entry')
            total += entry.file_size
            if total > MAX_NATIVE_BYTES:
                raise ValueError('Exported native images exceed the inspection bound')
            destination = stage.joinpath(*relative.parts)
            destination.parent.mkdir(parents=True, exist_ok=True)
            with archive.open(entry) as incoming, destination.open('wb') as outgoing:
                shutil.copyfileobj(incoming, outgoing)
        app = stage.joinpath(*prefix.parts)
        result = {'verified': True}
        if check_plugins:
            result['ios_plugins'] = _run_json([
                sys.executable, str(plugins), '--source-root', str(source_root),
                '--verify-bundle', str(app),
            ], source_root)
        if check_dv:
            result['dv_runtime'] = _run_json([
                sys.executable, str(dv), '--app', str(app),
            ], source_root)
        if check_codecs:
            result['ffmpeg_registry'] = _run_json([
                sys.executable, str(codecs), '--source-root', str(source_root),
                '--verify-bundle', str(app),
            ], source_root)
        if check_whisper:
            result['whisper_exports'] = _run_json([
                sys.executable, str(whisper), '--source-root', str(source_root),
                '--verify-bundle', str(app),
            ], source_root)
        return result
