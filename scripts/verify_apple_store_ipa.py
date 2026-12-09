#!/usr/bin/env python3
"""Check App Store IPA bundle metadata before signing delivery or upload."""

from __future__ import annotations

import argparse
from pathlib import Path, PurePosixPath
import plistlib
import re
import sys
import zipfile


APP_BUNDLE_ID = "org.snapetech.pleazyng"
VERSION_KEYS = ("CFBundleShortVersionString", "CFBundleVersion")
_PLATFORM_NAMES = {"ios": "iphoneos", "tvos": "appletvos", "appletvos": "appletvos"}
_DESKTOP_NEURAL_MODEL_ASSET = "assets/motion_models/anvil-s-540p.onnx"
_REQUIRED_EXTENSIONS = {
    "ios": None,
    "tvos": "org.snapetech.pleazyng.TopShelfExtension",
    "appletvos": "org.snapetech.pleazyng.TopShelfExtension",
}
_PROHIBITED_GAME_PAYLOAD_MARKERS = (
    b"PlezySteamPlugin",
    b"PlezyMoonlightPlugin",
    b"com.plezy/games/steam_stream",
    b"com.plezy/games/moonlight_stream",
    b"com.plezy/games/steam_receiver",
)
_PROHIBITED_FEATURE_MARKERS = (
    b"stremioaddonclient", b"stremioaccountclient", b"stremio.com", b"link.stremio.com",
    b"realdebridclient", b"api.real-debrid.com", b"alldebridclient", b"api.alldebrid.com",
    b"premiumizeclient", b"www.premiumize.me", b"dashboard_premiumize.svg",
    b"torboxclient", b"api.torbox.app", b"libtorrent", b"steam://open/games",
    # These stable implementation identifiers detect retained feature code.
    # Broad words and generated translation keys such as "moonlight" and
    # "games.steamAccountLinked" also survive in localized getter metadata.
    b"steamcloudclient", b"steamcloudsettingsexchange", b"steamgameworkspacesession",
    b"moonlightgameworkspacesession", b"moonlightwebinvite@",
    b"stremioaddonclient", b"stremioaccountclient", b"rommclient", b"rommstreamsession",
    b"rommplayerproxy", b"rommlink", b"plezy/games/",
    b"plezyretroworker", b"rommworker",
)
_PROHIBITED_IPTV_PRESET_MARKERS = (
    b"https://iptv-org.github.io/iptv/countries/us.m3u",
    b"IPTV-org (US)",
)
_PROHIBITED_STORE_NOTICE_ASSETS = {
    "Libtorrent.txt",
    "Moonlight_GPL_3.txt",
    "Moonlight_NOTICE.txt",
    "Steam_NATIVE.txt",
}


class AppleStoreIPAError(ValueError):
    """The IPA does not contain the bundle identities Apple requires."""


def _read_plist(archive: zipfile.ZipFile, member: str) -> dict:
    try:
        value = plistlib.loads(archive.read(member))
    except KeyError as error:
        raise AppleStoreIPAError(f"Embedded bundle is missing {member}") from error
    except (OSError, plistlib.InvalidFileException) as error:
        raise AppleStoreIPAError(f"Embedded bundle has an unreadable {member}") from error
    if not isinstance(value, dict):
        raise AppleStoreIPAError(f"Embedded bundle metadata is not a dictionary: {member}")
    return value


def _bundle_roots(names: list[str], suffix: str) -> list[str]:
    roots = set()
    for name in names:
        parts = PurePosixPath(name).parts
        for index, part in enumerate(parts):
            if part.endswith(suffix):
                roots.add("/".join(parts[: index + 1]))
    return sorted(roots)


def _require_versions(info: dict, bundle_root: str) -> None:
    for key in VERSION_KEYS:
        value = info.get(key)
        if not isinstance(value, str) or not value.strip():
            raise AppleStoreIPAError(f"Embedded bundle {bundle_root} is missing {key}")


def verify_no_game_streaming_payload(executable: bytes, *, label: str = "Apple Store executable") -> None:
    """Reject native Steam/Moonlight game streaming code from store binaries."""
    lowered = executable.lower()
    found = [marker.decode("ascii", errors="replace") for marker in _PROHIBITED_GAME_PAYLOAD_MARKERS
             if marker.lower() in lowered]
    if found:
        raise AppleStoreIPAError(
            f"{label} includes the excluded Steam/Moonlight game streaming payload: {', '.join(found)}"
        )


def verify_no_restricted_feature_payload(executable: bytes, *, label: str = "Apple Store executable") -> None:
    """Reject compiled Stremio/debrid/torrent/game feature code from Store binaries."""
    lowered = executable.lower()
    found = [marker for marker in _PROHIBITED_FEATURE_MARKERS if marker.lower() in lowered]
    if found:
        diagnostics = []
        for marker in found:
            cursor = 0
            contexts = []
            total = lowered.count(marker.lower())
            while len(contexts) < 8:
                offset = lowered.find(marker.lower(), cursor)
                if offset < 0:
                    break
                cursor = offset + len(marker)
                start, end = max(0, offset - 128), min(len(executable), offset + len(marker) + 128)
                strings = re.findall(rb"[ -~]{4,}", executable[start:end])
                adjacent = [value.decode("ascii", errors="replace")[:100] for value in strings]
                contexts.append(f"0x{offset:x}={adjacent}")
            diagnostics.append(f"{marker.decode('ascii', errors='replace')}({total} hits):{contexts}")
        raise AppleStoreIPAError(
            f"{label} includes compiled code for a feature excluded from Apple Store builds: "
            f"{', '.join(marker.decode('ascii', errors='replace') for marker in found)}; "
            f"AOT marker diagnostics: {diagnostics}"
        )


def verify_ipa(
    ipa_path: Path,
    *,
    platform: str,
    expected_version: str | None = None,
    expected_build: str | None = None,
    expected_bundle_id: str = APP_BUNDLE_ID,
    require_size_optimized: bool = False,
    require_desktop_model_excluded: bool = False,
    packed_asset_source: Path | None = None,
    native_profile_source: Path | None = None,
) -> dict[str, object]:
    """Require versioned app code and reject removed peer/game frameworks."""
    if not ipa_path.is_file():
        raise AppleStoreIPAError("App Store IPA does not exist")
    try:
        archive = zipfile.ZipFile(ipa_path)
    except (OSError, zipfile.BadZipFile) as error:
        raise AppleStoreIPAError("App Store artifact is not a readable IPA archive") from error

    with archive:
        names = archive.namelist()
        check_desktop_model = platform == "ios" and require_desktop_model_excluded
        if require_size_optimized or check_desktop_model:
            if check_desktop_model and any(
                name.endswith(f"/flutter_assets/{_DESKTOP_NEURAL_MODEL_ASSET}") for name in names
            ):
                raise AppleStoreIPAError("Optimized iOS IPA still contains the desktop ANVIL model")
            web_assets = [name for name in names if not name.endswith("/")
                          and "/flutter_assets/packages/flutter_whisper_ggml/assets/web/" in name]
            if require_size_optimized and web_assets:
                raise AppleStoreIPAError("Optimized iOS IPA still contains the Whisper web runtime")
            from apple.optimize_ios_bundle import decode_manifest, filtered_manifest
            for name in names:
                if name.endswith("/flutter_assets/AssetManifest.bin"):
                    try:
                        manifest = decode_manifest(archive.read(name))
                        filtered = filtered_manifest(manifest)
                        if require_size_optimized and filtered != manifest:
                            raise AppleStoreIPAError("Optimized iOS IPA has stale Whisper web asset manifest entries")
                        if check_desktop_model and (
                            _DESKTOP_NEURAL_MODEL_ASSET in manifest
                            or any(
                                (variant if isinstance(variant, str) else variant["asset"])
                                == _DESKTOP_NEURAL_MODEL_ASSET
                                for variants in manifest.values() for variant in variants
                            )
                        ):
                            raise AppleStoreIPAError("Optimized iOS IPA has stale desktop ANVIL asset manifest entries")
                    except ValueError as error:
                        raise AppleStoreIPAError(f"Optimized iOS IPA has an invalid asset manifest: {error}") from error
        excluded_notices = [
            name for name in names
            if "/flutter_assets/assets/licenses/" in name
            and PurePosixPath(name).name in _PROHIBITED_STORE_NOTICE_ASSETS
        ]
        if excluded_notices:
            raise AppleStoreIPAError("App Store IPA contains notices for excluded torrent or game features")
        app_info_paths = [
            name for name in names
            if len(PurePosixPath(name).parts) == 3
            and PurePosixPath(name).parts[0] == "Payload"
            and PurePosixPath(name).parts[1].endswith(".app")
            and PurePosixPath(name).parts[2] == "Info.plist"
        ]
        if len(app_info_paths) != 1:
            raise AppleStoreIPAError("IPA must contain exactly one root app Info.plist")
        app_info = _read_plist(archive, app_info_paths[0])
        _require_versions(app_info, PurePosixPath(app_info_paths[0]).parent.as_posix())
        if app_info.get("CFBundleIdentifier") != expected_bundle_id:
            raise AppleStoreIPAError("IPA app bundle identifier differs from the selected App Store app")
        if app_info.get("DTPlatformName") != _PLATFORM_NAMES.get(platform):
            raise AppleStoreIPAError("IPA platform differs from the selected App Store channel")
        if expected_version is not None and app_info["CFBundleShortVersionString"] != expected_version:
            raise AppleStoreIPAError("IPA app version differs from the immutable release tag")
        if expected_build is not None and app_info["CFBundleVersion"] != expected_build:
            raise AppleStoreIPAError("IPA app build number differs from the source version")
        executable_name = app_info.get("CFBundleExecutable")
        app_root = PurePosixPath(app_info_paths[0]).parent.as_posix()
        packed_assets = None
        if packed_asset_source is not None:
            from apple.verify_packed_assets import verify_packed_assets
            try:
                packed_assets = verify_packed_assets(archive, source_root=packed_asset_source, app_root=app_root)
            except (OSError, ValueError) as error:
                raise AppleStoreIPAError(f"Packed asset verification failed: {error}") from error
        if not isinstance(executable_name, str) or not executable_name:
            raise AppleStoreIPAError("IPA app Info.plist is missing CFBundleExecutable")
        executable_path = f"{app_root}/{executable_name}"
        try:
            executable = archive.read(executable_path)
        except KeyError as error:
            raise AppleStoreIPAError("IPA app executable is missing") from error
        frameworks = _bundle_roots(names, ".framework")
        extensions = _bundle_roots(names, ".appex")
        if not frameworks:
            raise AppleStoreIPAError("IPA does not contain any embedded frameworks")
        prohibited_framework_names = (
            "PlezyTorrent.framework", "plezy_torrent", "plezy_romm", "PlezyRetroWorker", "RommWorker"
        )
        prohibited_frameworks = [root for root in frameworks
                                 if any(token.casefold() in PurePosixPath(root).name.casefold()
                                        for token in prohibited_framework_names)]
        if prohibited_frameworks:
            raise AppleStoreIPAError("App Store IPA includes removed torrent or ROM/emulator frameworks")
        embedded_info = {}
        for bundle_root in [*frameworks, *extensions]:
            info = _read_plist(archive, f"{bundle_root}/Info.plist")
            _require_versions(info, bundle_root)
            bundle_id = str(info.get("CFBundleIdentifier", "")).casefold()
            if "torrent" in bundle_id or "romm" in bundle_id:
                raise AppleStoreIPAError("App Store IPA includes a removed ROM/emulator or torrent bundle")
            embedded_info[bundle_root] = info

        for bundle_root, info in [(app_root, app_info), *embedded_info.items()]:
            bundle_executable = info.get("CFBundleExecutable")
            if not isinstance(bundle_executable, str) or not bundle_executable:
                continue
            executable_member = f"{bundle_root}/{bundle_executable}"
            try:
                contents = archive.read(executable_member)
            except KeyError as error:
                raise AppleStoreIPAError(f"Embedded bundle executable is missing: {executable_member}") from error
            verify_no_game_streaming_payload(contents, label=f"Apple Store binary {executable_member}")
            verify_no_restricted_feature_payload(contents, label=f"Apple Store binary {executable_member}")
            if any(marker.lower() in contents.lower() for marker in _PROHIBITED_IPTV_PRESET_MARKERS):
                raise AppleStoreIPAError("App Store IPA includes the excluded public IPTV playlist preset")

        extension_infos = [embedded_info[bundle_root] for bundle_root in extensions]
        required_extension = _REQUIRED_EXTENSIONS.get(platform)
        if required_extension is not None and sum(
            info.get("CFBundleIdentifier") == required_extension for info in extension_infos
        ) != 1:
            raise AppleStoreIPAError("IPA is missing its required platform app extension")

        torrent = [root for root in frameworks if PurePosixPath(root).name == "PlezyTorrent.framework"]
        if torrent:
            raise AppleStoreIPAError("App Store IPA includes the removed BitTorrent framework")
        if any(info.get("CFBundleIdentifier") == "org.snapetech.pleazyng.RommWorker"
               for info in extension_infos):
            raise AppleStoreIPAError("App Store IPA includes the removed ROM/emulator worker extension")

        native_profiles = None
        if native_profile_source is not None:
            from apple.verify_native_profiles import verify_native_profiles
            try:
                native_profiles = verify_native_profiles(
                    archive, source_root=native_profile_source, app_root=app_root, platform=platform,
                )
            except (OSError, ValueError) as error:
                raise AppleStoreIPAError(f"Native profile verification failed: {error}") from error

        return {
            "app_bundle_id": expected_bundle_id,
            "app_version": app_info["CFBundleShortVersionString"],
            "app_build": app_info["CFBundleVersion"],
            "framework_count": len(frameworks),
            "extension_count": len(extensions),
            "apple_store_restricted_profile": True,
            "size_profile_verified": require_size_optimized,
            "desktop_model_exclusion_verified": check_desktop_model,
            "packed_asset_verification": packed_assets,
            "native_profile_verification": native_profiles,
        }


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("ipa", type=Path)
    parser.add_argument("--platform", choices=sorted(_PLATFORM_NAMES), required=True)
    parser.add_argument("--expected-version")
    parser.add_argument("--expected-build")
    parser.add_argument("--bundle-id", default=APP_BUNDLE_ID)
    parser.add_argument("--require-size-optimized", action="store_true",
                        help="Require the original bundle cleanup profile without the Whisper web runtime")
    parser.add_argument("--require-desktop-model-excluded", action="store_true",
                        help="Require the platform-scoped ANVIL asset profile on iOS")
    parser.add_argument("--packed-asset-source", type=Path,
                        help="Verify packed assets against this product checkout; historical sources remain supported")
    parser.add_argument("--native-profile-source", type=Path,
                        help="Verify native plugin/link profiles from this product checkout when present")
    args = parser.parse_args()
    try:
        result = verify_ipa(
            args.ipa,
            platform=args.platform,
            expected_version=args.expected_version,
            expected_build=args.expected_build,
            expected_bundle_id=args.bundle_id,
            require_size_optimized=args.require_size_optimized,
            require_desktop_model_excluded=args.require_desktop_model_excluded,
            packed_asset_source=args.packed_asset_source,
            native_profile_source=args.native_profile_source,
        )
    except (AppleStoreIPAError, OSError) as error:
        print(f"App Store IPA metadata verification failed: {error}", file=sys.stderr)
        return 1
    print(
        f"Verified {result['framework_count']} frameworks and {result['extension_count']} extensions; "
        "the restricted Apple store profile is active."
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
