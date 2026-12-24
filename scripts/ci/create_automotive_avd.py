#!/usr/bin/env python3
"""Create a headless API 36.1 ARM64 Automotive AVD config."""

from __future__ import annotations

import argparse
import re
from pathlib import Path


SYSTEM_IMAGE = "system-images/android-36.1/android-automotive/arm64-v8a/"


def create_arm64_automotive_avd(sdk_root: Path, avd_home: Path, name: str) -> Path:
    if not re.fullmatch(r"[A-Za-z0-9._-]+", name):
        raise ValueError(f"invalid AVD name: {name!r}")

    image_directory = sdk_root / SYSTEM_IMAGE
    if not (image_directory / "system.img").is_file():
        raise FileNotFoundError(f"Android Automotive ARM64 system image not found: {image_directory}")

    avd_home.mkdir(parents=True, exist_ok=True)
    avd_directory = avd_home / f"{name}.avd"
    avd_ini = avd_home / f"{name}.ini"
    if avd_directory.exists() or avd_ini.exists():
        raise FileExistsError(f"AVD already exists: {name}")

    avd_directory.mkdir()
    avd_ini.write_text(
        "\n".join((
            "avd.ini.encoding=UTF-8",
            f"path={avd_directory}",
            f"path.rel=avd/{name}.avd",
            "",
        )),
        encoding="utf-8",
    )
    config = {
        "AvdId": name,
        "avd.ini.displayname": "Pleazyng Android Automotive ARM64 API 36.1",
        "avd.ini.encoding": "UTF-8",
        "abi.type": "arm64-v8a",
        "target": "android-36.1",
        "image.sysdir.1": SYSTEM_IMAGE,
        "tag.display": "Automotive",
        "tag.id": "android-automotive",
        "tag.displaynames": "Automotive",
        "tag.ids": "android-automotive",
        "hw.device.manufacturer": "Google",
        "hw.device.name": "hawk",
        "hw.device.hash2": "MD5:1fdb01985c7b4d7c19ec309cc238b0f9",
        "hw.cpu.arch": "arm64",
        "hw.cpu.ncore": "4",
        "hw.ramSize": "4096",
        "hw.lcd.width": "1920",
        "hw.lcd.height": "1080",
        "hw.lcd.density": "160",
        "hw.initialOrientation": "landscape",
        "hw.gpu.enabled": "yes",
        "hw.gpu.mode": "auto",
        "hw.keyboard": "yes",
        "hw.keyboard.charmap": "qwerty2",
        "hw.accelerometer": "no",
        "hw.audioInput": "yes",
        "hw.battery": "no",
        "hw.camera.back": "None",
        "hw.camera.front": "None",
        "hw.dPad": "no",
        "hw.gps": "yes",
        "hw.mainKeys": "no",
        "hw.sdCard": "no",
        "hw.sensors.orientation": "no",
        "hw.sensors.proximity": "no",
        "hw.trackBall": "no",
        "disk.dataPartition.size": "6442450944",
        "fastboot.chosenSnapshotFile": "",
        "fastboot.forceColdBoot": "no",
        "fastboot.forceFastBoot": "yes",
        "runtime.network.latency": "none",
        "runtime.network.speed": "full",
    }
    (avd_directory / "config.ini").write_text(
        "".join(f"{key} = {value}\n" for key, value in config.items()),
        encoding="utf-8",
    )
    return avd_directory


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--sdk-root", type=Path, required=True)
    parser.add_argument("--avd-home", type=Path, required=True)
    parser.add_argument("--name", required=True)
    args = parser.parse_args()
    path = create_arm64_automotive_avd(args.sdk_root, args.avd_home, args.name)
    print(f"AUTOMOTIVE_AVD_CONFIG_READY name={args.name} path={path}")


if __name__ == "__main__":
    main()
