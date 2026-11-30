#!/usr/bin/env python3
"""Prepare public provider settings for Flutter release compilers."""

import argparse
import json
import os
from pathlib import Path
import plistlib
import re


TRACKERS = (
    "PLEAZYNG_TRAKT_CLIENT_ID", "PLEAZYNG_MAL_CLIENT_ID",
    "PLEAZYNG_SIMKL_CLIENT_ID", "PLEAZYNG_SIMKL_LEGACY_CLIENT_ID", "PLEAZYNG_MDBLIST_CLIENT_ID",
)
DRIVES = ("ONEDRIVE_CLIENT_ID", "DROPBOX_CLIENT_ID")
PLATFORM_IDS = {
    "desktop": (*DRIVES, "GOOGLE_DRIVE_DESKTOP_CLIENT_ID"),
    "android": (*DRIVES, "GOOGLE_DRIVE_SERVER_CLIENT_ID"),
    "ios": (*DRIVES, "GOOGLE_DRIVE_IOS_CLIENT_ID", "GOOGLE_DRIVE_SERVER_CLIENT_ID"),
    "tv": (),
}
GOOGLE_ID = re.compile(r"[0-9]+-[a-zA-Z0-9_-]+\.apps\.googleusercontent\.com")
PUBLIC_ID = re.compile(r"[a-zA-Z0-9_.-]{1,256}")


def public_provider_defines(platform, environment):
    defines = {}
    for key in (*TRACKERS, *PLATFORM_IDS[platform]):
        value = environment.get(key, "").strip()
        if not value:
            continue
        pattern = GOOGLE_ID if key.startswith("GOOGLE_") else PUBLIC_ID
        if not pattern.fullmatch(value):
            raise ValueError(f"{key} has an invalid public client ID")
        defines[key] = value
    music = environment.get("ENABLE_APPLE_MUSICKIT", "").strip().lower()
    if platform == "ios" and music:
        if music not in ("true", "false"):
            raise ValueError("ENABLE_APPLE_MUSICKIT must be true or false")
        defines["ENABLE_APPLE_MUSICKIT"] = music
    return defines


def configure_google_ios(path, client_id):
    if not client_id:
        return
    info = plistlib.loads(path.read_bytes())
    types = info.setdefault("CFBundleURLTypes", [])
    scheme = ".".join(reversed(client_id.split(".")))
    url_name = "org.snapetech.pleazyng.google-drive"
    types[:] = [entry for entry in types if entry.get("CFBundleURLName") != url_name]
    types.append({"CFBundleURLName": url_name, "CFBundleURLSchemes": [scheme]})
    info["GIDClientID"] = client_id
    path.write_bytes(plistlib.dumps(info, sort_keys=False))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--platform", choices=PLATFORM_IDS, required=True)
    parser.add_argument("--output", type=Path)
    parser.add_argument("--ios-info-plist", type=Path)
    parser.add_argument("--frontend", action="store_true")
    args = parser.parse_args()
    if args.ios_info_plist and args.platform != "ios":
        parser.error("--ios-info-plist requires --platform ios")
    try:
        defines = public_provider_defines(args.platform, os.environ)
        if args.ios_info_plist:
            configure_google_ios(args.ios_info_plist, defines.get("GOOGLE_DRIVE_IOS_CLIENT_ID"))
    except ValueError as error:
        parser.error(str(error))
    if args.frontend:
        print("\n".join(f"-D{key}={value}" for key, value in defines.items()))
    elif args.output:
        args.output.parent.mkdir(parents=True, exist_ok=True)
        args.output.write_text(json.dumps(defines) + "\n", encoding="utf-8")
    else:
        print(json.dumps(defines))


if __name__ == "__main__":
    main()
