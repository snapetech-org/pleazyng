#!/usr/bin/env python3
"""Select native iOS implementations that have reachable Pleazyng consumers.

The Dart package graph stays complete for Android, Tizen and enabled Sentry
builds. CocoaPods uses private copies for narrower upstream podspecs; no
shared pub-cache files are edited. A compile-time check keeps the selected Pods
and Flutter's regenerated Objective-C registrant in agreement.
"""
from __future__ import annotations

import argparse
import base64
import binascii
import hashlib
import json
import os
from pathlib import Path
import plistlib
import re
import shutil
import struct
import tempfile
from urllib.parse import unquote, urljoin, urlparse


ROOT = Path(__file__).resolve().parents[2]
LOCK = Path(__file__).with_name("ios-native-plugins.lock.json")
PLUGIN_CLASSES = {
    "flutter_inapp_purchase": "FlutterInappPurchasePlugin",
    "webview_flutter_wkwebview": "WebViewFlutterPlugin",
    "sentry_flutter": "SentryFlutterPlugin",
}
PERMANENT_EXCLUSIONS = ("flutter_inapp_purchase", "webview_flutter_wkwebview")
PREPARED_PACKAGES = ("google_mlkit_commons", "flutter_inappwebview_ios", "flutter_chrome_cast")
RECEIPT = Path("ios/Pods/pleazyng-native-plugins.json")


class PluginProfileError(ValueError):
    pass


def sha256(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def file_manifest(directory: Path) -> dict[str, str]:
    result = {}
    for path in sorted(directory.rglob("*")):
        if path.is_symlink():
            raise PluginProfileError("Native plugin inputs must not contain symlinks")
        if path.is_file():
            result[path.relative_to(directory).as_posix()] = sha256(path)
    return result


def manifest_digest(manifest: dict) -> str:
    return hashlib.sha256(json.dumps(manifest, sort_keys=True, separators=(",", ":")).encode()).hexdigest()


def package_roots(root: Path) -> dict[str, Path]:
    config = root / ".dart_tool/package_config.json"
    if not config.is_file():
        raise PluginProfileError("Run flutter pub get before selecting the iOS native plugins")
    result = {}
    for package in json.loads(config.read_text())["packages"]:
        name = package["name"]
        if name in result:
            raise PluginProfileError("Duplicate resolved Dart package")
        uri = urlparse(urljoin(config.as_uri(), package["rootUri"]))
        if uri.scheme != "file" or uri.netloc:
            raise PluginProfileError("Expected local resolved Dart package roots")
        result[name] = Path(unquote(uri.path)).resolve(strict=True)
    return result


def sentry_enabled(encoded_defines: str) -> bool:
    values = {}
    for encoded in encoded_defines.split(","):
        if not encoded:
            continue
        try:
            value = base64.b64decode(encoded, validate=True).decode("utf-8")
        except (ValueError, UnicodeError, binascii.Error) as error:
            # Never include define contents: other entries may contain secrets.
            raise PluginProfileError("Invalid base64 DART_DEFINES") from error
        key, separator, content = value.partition("=")
        if not separator:
            raise PluginProfileError("Malformed DART_DEFINES entry")
        values[key] = content
    # Matches Dart's bool.fromEnvironment. Preserve the native SDK whenever the
    # feature is compiled in, including builds whose DSN is supplied separately.
    return values.get("ENABLE_SENTRY") == "true"


def read_defines(root: Path, environment: dict[str, str]) -> str:
    if "DART_DEFINES" in environment:
        return environment["DART_DEFINES"]
    config = root / "ios/Flutter/Generated.xcconfig"
    if not config.is_file():
        raise PluginProfileError("Flutter's Generated.xcconfig is missing")
    matches = re.findall(r"(?m)^DART_DEFINES=(.*)$", config.read_text())
    if len(matches) > 1:
        raise PluginProfileError("Generated.xcconfig has duplicate DART_DEFINES")
    return matches[0].strip() if matches else ""


def excluded_plugins(enabled: bool) -> list[str]:
    return sorted((*PERMANENT_EXCLUSIONS, *(("sentry_flutter",) if not enabled else ())))


def validate_consumers(root: Path, packages: dict[str, Path]) -> None:
    if not re.search(r"(?m)^    enable-swift-package-manager: false\s*$", (root / "pubspec.yaml").read_text()):
        raise PluginProfileError("Native plugin selection requires the app's CocoaPods configuration")
    mlkit_packages = {name for name in packages if name.startswith("google_mlkit_")}
    if mlkit_packages != {"google_mlkit_commons", "google_mlkit_translation"}:
        raise PluginProfileError("ML Kit consumers changed; review the translation-only iOS Commons pod")
    allowed_imports = {
        "flutter_inapp_purchase": {
            "lib/services/supporter/amazon_supporter_store.dart",
            "lib/services/supporter/supporter_service.dart",
        },
        "webview_flutter": set(),
        "webview_flutter_wkwebview": set(),
        "webview_flutter_platform_interface": {"lib/screens/games/tizen_game_web_surface.dart"},
        "webview_flutter_tizen": {"lib/screens/games/tizen_game_web_surface.dart"},
        "google_mlkit_commons": set(),
    }
    sentry_initializers = []
    for path in (root / "lib").rglob("*.dart"):
        text = path.read_text()
        relative = path.relative_to(root).as_posix()
        imports = re.findall(r"(?:import|export)\s+['\"]package:([^/]+)/", text)
        for name in imports:
            if name in allowed_imports and relative not in allowed_imports[name]:
                raise PluginProfileError(f"New {name} consumer {relative}; review the iOS native profile")
        if re.search(r"\b(?:SentryFlutter|Sentry)\.init\s*\(", re.sub(r"//[^\n]*", "", text)):
            sentry_initializers.append(relative)
    main = (root / "lib/main.dart").read_text()
    if sentry_initializers != ["lib/main.dart"] or not re.search(
        r"if\s*\(_enableSentry\s*&&\s*_sentryDsn\.isNotEmpty\)\s*\{", main
    ):
        raise PluginProfileError("Sentry initialization changed; review native feature selection")
    if not re.search(r"_enableSentry\s*=\s*bool\.fromEnvironment\('ENABLE_SENTRY',\s*defaultValue:\s*false\)", main):
        raise PluginProfileError("Sentry's compile-time default changed")
    supporter = (root / "lib/services/supporter/supporter_service.dart").read_text()
    if "amazonStoreBuild" not in supporter or "isAmazonStoreBuild" not in supporter:
        raise PluginProfileError("Amazon billing must remain scoped to Android")
    mode = (root / "lib/services/supporter/supporter_mode.dart").read_text()
    if not re.search(r"=>\s*enabled\s*&&\s*!kIsWeb\s*&&\s*\(platform\s*\?\?\s*defaultTargetPlatform\)\s*==\s*TargetPlatform.android", mode):
        raise PluginProfileError("Amazon's Android platform guard changed; review native plugin selection")
    # A transitive package could consume webview_flutter without a direct app
    # import. The current sole consumer is the Tizen implementation's extension.
    for name, package in packages.items():
        if name in {"webview_flutter", "webview_flutter_tizen", "plezy"}:
            continue
        pubspec = package / "pubspec.yaml"
        if pubspec.is_file() and re.search(r"(?m)^  webview_flutter:\s", pubspec.read_text()):
            raise PluginProfileError(f"New transitive webview_flutter consumer {name}; review the iOS profile")


def validate_upstream(root: Path, packages: dict[str, Path], lock: dict) -> None:
    pub_lock = (root / "pubspec.lock").read_text()
    for name, pin in lock["packages"].items():
        package = packages.get(name)
        if package is None:
            raise PluginProfileError(f"Missing resolved package {name}")
        version = re.search(r"(?m)^version:\s*['\"]?([^'\"\s]+)", (package / "pubspec.yaml").read_text())
        if version is None or version[1] != pin["version"]:
            raise PluginProfileError(f"{name} version changed; review the narrower iOS pod")
        entry = re.search(rf"(?m)^  {re.escape(name)}:\n((?:    .*\n)+)", pub_lock)
        if entry is None or pin["pub_archive_sha256"] not in entry[1]:
            raise PluginProfileError(f"{name} archive pin changed")
        # Compute paths relative to the package (matching the reviewed lock).
        manifest = {"ios/" + path: digest for path, digest in file_manifest(package / "ios").items()}
        if manifest_digest(manifest) != pin["ios_tree_sha256"]:
            raise PluginProfileError(f"{name} native sources changed; review the narrower iOS pod")


def replace_once(path: Path, old: str, new: str) -> None:
    text = path.read_text()
    if text.count(old) != 1:
        raise PluginProfileError(f"Expected one reviewed patch point in {path.name}")
    path.write_text(text.replace(old, new))


def narrow_plugin(package: Path, destination: Path, name: str, *, lock: dict | None = None) -> None:
    shutil.copytree(package / "ios", destination / "ios")
    for filename in ("LICENSE", "pubspec.yaml"):
        shutil.copy2(package / filename, destination / filename)
    spec = destination / "ios" / f"{name}.podspec"
    if name == "google_mlkit_commons":
        replace_once(spec, "s.source_files = 'Classes/**/*.swift'", "s.source_files = ['Classes/GenericModelManager.swift', 'Classes/GoogleMlKitCommonsPlugin.swift']")
        replace_once(spec, "s.dependency 'MLKitVision', '~> 10.0.0'", "s.dependency 'MLKitCommon', '~> 14.0'")
        replace_once(destination / "ios/Classes/GoogleMlKitCommonsPlugin.swift", "import MLKitVision", "import MLKitCommon")
    elif name == "flutter_inappwebview_ios":
        # CocoaPods names every subspec's module Collections, so the upstream
        # import and OrderedSet implementation remain byte-for-byte unchanged.
        replace_once(spec, "s.dependency 'swift-collections', '~>1.1.1'", "s.dependency 'swift-collections/OrderedCollections', '~>1.1.1'")
    elif name == "flutter_chrome_cast":
        # This exact SDK is static and contains its private GCKx_ protobuf
        # implementation. The plugin imports only GoogleCast. Its additional
        # Protobuf pod is a second, unused runtime, not a Cast prerequisite.
        version = (lock or json.loads(LOCK.read_text()))["google_cast_static"]["version"]
        replace_once(spec, "  s.dependency 'Protobuf'\n", "")
        replace_once(spec, "s.dependency 'google-cast-sdk', '~> 4.8.4'",
                     f"s.dependency 'google-cast-sdk', '= {version}'")
    else:
        raise PluginProfileError("Unknown prepared native plugin")


def policy_identity(lock_path: Path = LOCK) -> str:
    return manifest_digest({"policy": sha256(Path(__file__)), "lock": sha256(lock_path)})


def source_only_checkout(root: Path) -> bool:
    return not (root / ".dart_tool/package_config.json").exists() and not (root / ".flutter-plugins-dependencies").exists()


def prepare(root: Path, enabled: bool, *, lock_path: Path = LOCK) -> dict | None:
    if source_only_checkout(root):
        # CodeQL may inspect CocoaPods without resolving Flutter packages. Keep
        # that existing source-only path; an actual compile still requires the
        # installed profile through check_build, with no bypass.
        return None
    lock = json.loads(lock_path.read_text())
    if lock.get("schema") != 1:
        raise PluginProfileError("Unsupported iOS native plugin lock schema")
    packages = package_roots(root)
    validate_consumers(root, packages)
    validate_upstream(root, packages, lock)
    identity = policy_identity(lock_path)
    directory = root / "build/ios-native-plugins" / identity
    receipt_path = directory / "prepared.json"
    if receipt_path.is_file():
        receipt = json.loads(receipt_path.read_text())
        for name in PREPARED_PACKAGES:
            if file_manifest(directory / name) != receipt["outputs"][name]:
                raise PluginProfileError("A prepared native plugin was modified; remove only build/ios-native-plugins and rerun pod install")
    else:
        directory.parent.mkdir(parents=True, exist_ok=True)
        with tempfile.TemporaryDirectory(prefix=".prepare-", dir=directory.parent) as temporary:
            staging = Path(temporary) / "plugins"
            staging.mkdir()
            for name in PREPARED_PACKAGES:
                narrow_plugin(packages[name], staging / name, name, lock=lock)
            receipt = {"outputs": {name: file_manifest(staging / name) for name in PREPARED_PACKAGES}}
            (staging / "prepared.json").write_text(json.dumps(receipt, sort_keys=True, indent=2) + "\n")
            # Task-owned content only. A partial cache is never used as a plugin.
            if directory.exists():
                raise PluginProfileError("Incomplete prepared native plugin cache; remove build/ios-native-plugins and rerun pod install")
            staging.rename(directory)
    return {
        "schema": 1,
        "policy_identity": identity,
        "sentry_enabled": enabled,
        "excluded_plugins": excluded_plugins(enabled),
        "prepared_plugins": {name: str(directory / name) for name in PREPARED_PACKAGES},
    }


def guarded_registrant(text: str, enabled: bool) -> str:
    # Keep the original generated blocks, so a direct Xcode rebuild can enable
    # Sentry again without relying on Flutter to regenerate its source first.
    managed = re.compile(
        r"// PLEAZYNG_NATIVE_PLUGIN_BEGIN (\w+)\n#if [01]\n(.*?)\n#endif\n// PLEAZYNG_NATIVE_PLUGIN_END \1\n",
        re.DOTALL,
    )
    text = managed.sub(lambda match: match[2] + "\n", text)
    if "PLEAZYNG_NATIVE_PLUGIN_" in text:
        raise PluginProfileError("Unrecognized generated plugin guard")
    excluded = excluded_plugins(enabled)
    for name, plugin_class in PLUGIN_CLASSES.items():
        patterns = (
            rf"#if __has_include\(<{name}/{plugin_class}\.h>\)\n#import <{name}/{plugin_class}\.h>\n#else\n@import {name};\n#endif\n",
            rf"  \[{plugin_class} registerWithRegistrar:\[registry registrarForPlugin:@\"{plugin_class}\"\]\];\n",
        )
        for pattern in patterns:
            def guard(match: re.Match) -> str:
                return (f"// PLEAZYNG_NATIVE_PLUGIN_BEGIN {name}\n#if {0 if name in excluded else 1}\n"
                        + match[0] + f"#endif\n// PLEAZYNG_NATIVE_PLUGIN_END {name}\n")
            text, count = re.subn(pattern, guard, text)
            if count != 1:
                raise PluginProfileError(f"Generated {name} registrar shape changed; review native plugin selection")
    return text


def validate_cast_sdk(root: Path, pods: str, lock: dict) -> None:
    """The duplicate Protobuf pod is unnecessary only for this reviewed SDK."""
    pin = lock["google_cast_static"]
    if (not re.search(rf"(?m)^  - google-cast-sdk \({re.escape(pin['version'])}\)$", pods)
            or not re.search(rf"(?m)^  google-cast-sdk: {re.escape(pin['podspec_checksum'])}$", pods)):
        raise PluginProfileError("Google Cast SDK changed; review its private Protobuf linkage before rebuilding")
    if not pin["binaries"]:
        raise PluginProfileError("Google Cast's static SDK must declare its reviewed native binaries")
    for relative, digest in pin["binaries"].items():
        path = Path(relative)
        if path.is_absolute() or ".." in path.parts:
            raise PluginProfileError("Invalid Google Cast SDK binary path")
        binary = root / "ios/Pods/google-cast-sdk" / path
        if binary.is_symlink() or not binary.is_file() or sha256(binary) != digest:
            raise PluginProfileError("Google Cast static SDK bytes changed; run pod install and review the SDK profile")


def check_build(root: Path, enabled: bool, *, lock_path: Path = LOCK) -> None:
    receipt = root / RECEIPT
    if not receipt.is_file():
        raise PluginProfileError("iOS native plugin selection is missing; run cd ios && pod install")
    profile = json.loads(receipt.read_text())
    if (profile.get("schema") != 1 or profile.get("policy_identity") != policy_identity(lock_path)
            or profile.get("sentry_enabled") != enabled
            or profile.get("excluded_plugins") != excluded_plugins(enabled)):
        raise PluginProfileError("iOS Pods do not match this build's ENABLE_SENTRY setting/source. Run flutter build ios --config-only with the intended Dart defines, then cd ios && pod install, then rebuild")
    # Flutter can reuse Pods after a Dart-only edit. Recheck the consumers on
    # that path too, before an added WebView/billing/image API can reach a
    # deliberately unregistered plugin.
    validate_consumers(root, package_roots(root))
    pods = (root / "ios/Pods/Manifest.lock").read_text()
    for name in PLUGIN_CLASSES:
        installed = re.search(rf"(?m)^  - {name} \(", pods) is not None
        if installed == (name in excluded_plugins(enabled)):
            raise PluginProfileError(f"Installed {name} does not match the iOS native profile; run pod install")
    for forbidden in ("Protobuf", "MLKitVision", "MLImage", "swift-collections/BitCollections", "swift-collections/DequeModule", "swift-collections/HashTreeCollections", "swift-collections/HeapModule"):
        if re.search(rf"(?m)^  - {re.escape(forbidden)} \(", pods):
            raise PluginProfileError("Unconsumed native dependencies returned; rerun pod install and review the profile")
    for required in ("flutter_chrome_cast", "google-cast-sdk", "google_mlkit_commons", "google_mlkit_translation", "MLKitCommon", "MLKitTranslate", "MLKitNaturalLanguage", "flutter_inappwebview_ios", "in_app_purchase_storekit", "swift-collections/OrderedCollections", "InternalCollectionsUtilities"):
        if not re.search(rf"(?m)^  - {re.escape(required)} \(", pods):
            raise PluginProfileError(f"Required native dependency {required} is missing")
    if re.search(r"(?m)^  - openiap \(", pods) or bool(re.search(r"(?m)^  - Sentry/HybridSDK \(", pods)) != enabled:
        raise PluginProfileError("Installed billing/telemetry SDKs do not match the iOS native profile")
    validate_cast_sdk(root, pods, json.loads(lock_path.read_text()))
    directory = root / "build/ios-native-plugins" / policy_identity(lock_path)
    prepared = json.loads((directory / "prepared.json").read_text())
    if profile.get("prepared_plugins") != {name: str(directory / name) for name in PREPARED_PACKAGES}:
        raise PluginProfileError("Prepared native plugins do not match this source checkout")
    for name in PREPARED_PACKAGES:
        if file_manifest(directory / name) != prepared["outputs"][name]:
            raise PluginProfileError(f"Prepared {name} changed after pod install")
    registrant = root / "ios/Runner/GeneratedPluginRegistrant.m"
    original = registrant.read_text()
    guarded = guarded_registrant(original, enabled)
    if guarded != original:
        registrant.write_text(guarded)


def linked_frameworks(binary: Path) -> set[str]:
    """Read load commands, including simulator fat slices, without host tools."""
    if __package__:
        from .optimize_ios_bundle import _slices
    else:
        from optimize_ios_bundle import _slices
    result = set()
    for data in _slices(binary.read_bytes()):
        endian = "<" if data[:4] == b"\xcf\xfa\xed\xfe" else ">" if data[:4] == b"\xfe\xed\xfa\xcf" else None
        if endian is None or len(data) < 32:
            raise PluginProfileError("Expected a 64-bit iOS Mach-O executable")
        commands, size = struct.unpack_from(endian + "II", data, 16)
        if commands > 4096 or size + 32 > len(data):
            raise PluginProfileError("Invalid native load command table")
        offset = 32
        for _ in range(commands):
            if offset + 8 > 32 + size:
                raise PluginProfileError("Truncated native load command")
            command, length = struct.unpack_from(endian + "II", data, offset)
            if length < 8 or offset + length > 32 + size:
                raise PluginProfileError("Invalid native load command length")
            # LC_LOAD_DYLIB, LC_LOAD_WEAK_DYLIB, LC_REEXPORT_DYLIB,
            # LC_LAZY_LOAD_DYLIB and LC_LOAD_UPWARD_DYLIB. LC_ID_DYLIB is not a
            # dependency and is intentionally excluded.
            if command in (0xc, 0x80000018, 0x8000001f, 0x20, 0x80000023):
                if length < 24:
                    raise PluginProfileError("Truncated native dependency command")
                start = struct.unpack_from(endian + "I", data, offset + 8)[0]
                end = data.find(b"\0", offset + start, offset + length)
                if start < 24 or start >= length or end < 0:
                    raise PluginProfileError("Invalid native dependency name")
                result.add(data[offset + start:end].decode("utf-8"))
            offset += length
        if offset != 32 + size:
            raise PluginProfileError("Native load command size mismatch")
    return result


def verify_bundle(app: Path, *, enabled: bool) -> dict:
    """Read-only gate usable before signing and after archive/IPA extraction."""
    if app.is_symlink() or not app.is_dir() or app.suffix != ".app":
        raise PluginProfileError("Expected the built iOS app directory")
    app_root = app.resolve(strict=True)
    frameworks = app / "Frameworks"
    if frameworks.is_symlink():
        raise PluginProfileError("Unexpected symlinked iOS Frameworks directory")
    frameworks_root = frameworks.resolve(strict=True) if frameworks.exists() else frameworks
    if frameworks.exists() and not frameworks_root.is_relative_to(app_root):
        raise PluginProfileError("iOS Frameworks directory escapes the app bundle")
    forbidden = {"Protobuf", "OpenIAP", "flutter_inapp_purchase", "webview_flutter_wkwebview", "MLKitVision", "MLImage"}
    sentry = {"Sentry", "sentry_flutter"}
    if not enabled:
        forbidden |= sentry
    required = {"flutter_inappwebview_ios", "in_app_purchase_storekit", "Collections"}
    if enabled:
        required |= sentry
    present = {path.stem for path in frameworks.glob("*.framework")}
    if forbidden & present:
        raise PluginProfileError("Unconsumed iOS frameworks are still embedded: " + ", ".join(sorted(forbidden & present)))
    if required - present:
        raise PluginProfileError("Required iOS frameworks are missing: " + ", ".join(sorted(required - present)))
    binaries = []
    for bundle in (app, *sorted(frameworks.glob("*.framework"))):
        if bundle.is_symlink():
            raise PluginProfileError("Unexpected symlinked iOS framework")
        bundle_root = bundle.resolve(strict=True)
        if not bundle_root.is_relative_to(app_root) or (bundle != app and not bundle_root.is_relative_to(frameworks_root)):
            raise PluginProfileError("iOS framework escapes the app bundle")
        info_path = bundle / "Info.plist"
        resolved_info = info_path.resolve(strict=True)
        if not resolved_info.is_relative_to(bundle_root):
            raise PluginProfileError("iOS bundle metadata escapes its bundle")
        info = plistlib.loads(info_path.read_bytes())
        executable = info.get("CFBundleExecutable")
        if not isinstance(executable, str) or not executable or Path(executable).name != executable:
            raise PluginProfileError("Invalid iOS bundle executable")
        binary = bundle / executable
        if binary.is_symlink():
            raise PluginProfileError("Unexpected symlinked iOS executable")
        if not binary.resolve(strict=True).is_relative_to(bundle_root):
            raise PluginProfileError("iOS bundle executable escapes its bundle")
        binaries.append(binary)
        for dependency in linked_frameworks(binary):
            if any(f"/{name}.framework/" in dependency for name in forbidden):
                raise PluginProfileError(f"{bundle.name} still links an excluded iOS framework")
    return {"verified": True, "sentry_enabled": enabled, "excluded_frameworks": sorted(forbidden),
            "verified_binaries": len(binaries)}


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source-root", type=Path, default=ROOT)
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--prepare", type=Path, metavar="PROFILE_JSON")
    mode.add_argument("--check-build", action="store_true")
    mode.add_argument("--verify-bundle", type=Path)
    arguments = parser.parse_args()
    root = arguments.source_root.resolve()
    try:
        enabled = False if arguments.prepare and source_only_checkout(root) else sentry_enabled(read_defines(root, os.environ))
        if arguments.prepare:
            profile = prepare(root, enabled)
            arguments.prepare.parent.mkdir(parents=True, exist_ok=True)
            arguments.prepare.write_text(json.dumps(profile, indent=2) + "\n")
        elif arguments.check_build:
            check_build(root, enabled)
        else:
            result = verify_bundle(arguments.verify_bundle, enabled=enabled)
            print(json.dumps(result, sort_keys=True))
    except (PluginProfileError, OSError, KeyError, json.JSONDecodeError) as error:
        parser.exit(1, f"iOS native plugin selection: {error}\n")


if __name__ == "__main__":
    main()
