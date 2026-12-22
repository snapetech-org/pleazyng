#!/usr/bin/env python3
"""Exercise the Automotive media service before opening its parked setup UI."""
from __future__ import annotations

import argparse
import json
from pathlib import Path
import re
import subprocess
import time
import xml.etree.ElementTree as ET


PACKAGE = "org.snapetech.pleazyng"
SERVICE = "com.edde746.plezy.car.MusicBrowserService"
MEDIA_HOST = "com.android.car.media"
MEDIA_SELECTOR = "com.android.car.carlauncher"
MEDIA_SELECTOR_ACTION = "com.android.car.carlauncher.ACTION_APP_GRID"
MEDIA_SELECTOR_MODE_EXTRA = "com.android.car.carlauncher.mode"
PNG_SIGNATURE = b"\x89PNG\r\n\x1a\n"


def run(command: list[str], *, timeout: int = 60, check: bool = True) -> str:
    result = subprocess.run(command, check=False, capture_output=True, text=True, timeout=timeout)
    if check and result.returncode:
        raise RuntimeError(
            f"Command failed ({result.returncode}): {' '.join(command)}\n"
            f"{result.stdout}\n{result.stderr}"
        )
    return result.stdout.strip()


def adb(serial: str, *args: str, timeout: int = 60, check: bool = True) -> str:
    return run(["adb", "-s", serial, *args], timeout=timeout, check=check)


def wait_for(predicate, description: str, *, timeout: int = 60, interval: float = 2.0):
    deadline = time.monotonic() + timeout
    last = None
    while time.monotonic() < deadline:
        last = predicate()
        if last:
            return last
        time.sleep(interval)
    raise RuntimeError(f"Timed out waiting for {description}; last observation: {last!r}")


def capture(serial: str, output: Path, stem: str) -> tuple[Path, list[dict[str, str]]]:
    output.mkdir(parents=True, exist_ok=True)
    screenshot = output / f"{stem}.png"
    raw_screenshot = subprocess.run(
        ["adb", "-s", serial, "exec-out", "screencap", "-p"],
        check=True, capture_output=True, timeout=30,
    ).stdout
    screenshot.write_bytes(png_payload(raw_screenshot))
    remote = "/sdcard/window.xml"
    adb(serial, "shell", "rm", "-f", remote, timeout=15)
    adb(serial, "shell", "uiautomator", "dump", remote, timeout=45)
    hierarchy = output / f"{stem}.xml"
    adb(serial, "pull", remote, str(hierarchy), timeout=30)
    root = ET.parse(hierarchy).getroot()
    return screenshot, hierarchy_nodes(root)


def hierarchy_nodes(root: ET.Element) -> list[dict[str, str]]:
    elements = list(root.iter("node"))
    parent = {child: node for node in elements for child in node}
    nodes: list[dict[str, str]] = []
    for node in elements:
        text = node.attrib.get("text", "")
        content_desc = node.attrib.get("content-desc", "")
        item = {
            "text": text,
            "content_desc": content_desc,
            "bounds": node.attrib.get("bounds", ""),
            "clickable": node.attrib.get("clickable", "false"),
            "package": node.attrib.get("package", ""),
            "resource_id": node.attrib.get("resource-id", ""),
        }
        if text or content_desc:
            nodes.append(item)
            ancestor = parent.get(node)
            while ancestor is not None:
                if ancestor.attrib.get("clickable") == "true" and ancestor.attrib.get("bounds"):
                    descendant_labels = [
                        value.strip()
                        for descendant in ancestor.iter("node")
                        for value in (
                            descendant.attrib.get("text", ""),
                            descendant.attrib.get("content-desc", ""),
                        )
                        if value.strip()
                    ]
                    nodes.append({
                        "text": " ".join(dict.fromkeys(descendant_labels)),
                        "content_desc": ancestor.attrib.get("content-desc", ""),
                        "bounds": ancestor.attrib["bounds"],
                        "clickable": "true",
                        "package": ancestor.attrib.get("package", ""),
                        "resource_id": ancestor.attrib.get("resource-id", ""),
                    })
                    break
                ancestor = parent.get(ancestor)
    return nodes


def tap(serial: str, bounds: str) -> None:
    match = re.fullmatch(r"\[(\d+),(\d+)\]\[(\d+),(\d+)\]", bounds)
    if not match:
        raise RuntimeError(f"Cannot tap node with invalid bounds: {bounds!r}")
    left, top, right, bottom = map(int, match.groups())
    adb(serial, "shell", "input", "tap", str((left + right) // 2), str((top + bottom) // 2))


def labels(nodes: list[dict[str, str]]) -> set[str]:
    return {
        value.strip()
        for node in nodes
        for value in (node["text"], node["content_desc"])
        if value.strip()
    }


def png_payload(output: bytes) -> bytes:
    """Return a screencap PNG, dropping Android's optional stdout warning."""
    offset = output.find(PNG_SIGNATURE)
    if offset < 0:
        raise ValueError("Android screencap output does not contain a PNG signature.")
    image = output[offset:]
    if (
        len(image) < 33
        or image[8:12] != b"\x00\x00\x00\r"
        or image[12:16] != b"IHDR"
    ):
        raise ValueError("Android screencap output contains an invalid PNG header.")
    return image


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--apk", required=True, type=Path)
    parser.add_argument("--serial", required=True)
    parser.add_argument("--output-dir", required=True, type=Path)
    args = parser.parse_args()
    if not args.apk.is_file():
        parser.error(f"Automotive APK does not exist: {args.apk}")
    args.output_dir.mkdir(parents=True, exist_ok=True)
    report: dict[str, object] = {
        "schema_version": 1,
        "test": "Automotive MediaBrowserService-first startup and parked setup",
        "apk": args.apk.name,
        "package": PACKAGE,
        "serial": args.serial,
        "status": "failed",
        "checks": {},
    }
    (args.output_dir / "qualification.json").write_text(json.dumps(report, indent=2) + "\n")

    try:
        features = adb(args.serial, "shell", "pm", "list", "features")
        if "android.hardware.type.automotive" not in features:
            raise RuntimeError("The selected emulator does not report Android Automotive hardware.")
        report["checks"]["automotive_emulator"] = "passed"

        adb(args.serial, "install", "-r", "--no-streaming", str(args.apk), timeout=180)
        report["checks"]["apk_install"] = "passed"

        service_query = adb(
            args.serial, "shell", "cmd", "package", "query-services", "--brief", "--components",
            "-a", "android.media.browse.MediaBrowserService", "-p", PACKAGE,
        )
        if PACKAGE not in service_query or SERVICE not in service_query:
            raise RuntimeError(f"Automotive media service was not discoverable: {service_query!r}")
        report["checks"]["media_browser_discovery"] = "passed"
        report["media_browser_service"] = service_query.splitlines()

        launchers = adb(
            args.serial, "shell", "cmd", "package", "query-activities", "--brief", "--components",
            "-a", "android.intent.action.MAIN", "-c", "android.intent.category.LAUNCHER", "-p", PACKAGE,
        )
        if PACKAGE in launchers and "No activities" not in launchers:
            raise RuntimeError(f"Automotive media APK must not have a general launcher: {launchers!r}")
        report["checks"]["no_general_launcher"] = "passed"

        preference = adb(
            args.serial, "shell", "cmd", "package", "resolve-activity", "--brief",
            "-a", "android.intent.action.APPLICATION_PREFERENCES", "-p", PACKAGE,
        )
        preference_component = next((
            line.strip() for line in preference.splitlines()
            if line.strip().startswith(f"{PACKAGE}/") and "PlezyActivity" in line
        ), "")
        if not preference_component:
            raise RuntimeError(f"Parked application preferences intent did not resolve: {preference!r}")
        report["checks"]["parked_setup_intent"] = "passed"
        report["parked_setup_component"] = preference_component

        adb(args.serial, "shell", "am", "force-stop", PACKAGE)
        adb(args.serial, "shell", "pm", "clear", PACKAGE)
        host_start = adb(
            args.serial, "shell", "am", "start", "-W",
            "-a", "android.intent.action.MAIN",
            "-c", "android.intent.category.APP_MUSIC",
            "-p", MEDIA_HOST,
            timeout=45,
        )
        if "Status: ok" not in host_start or MEDIA_HOST not in host_start:
            raise RuntimeError(f"Automotive media host did not resolve its APP_MUSIC activity: {host_start!r}")
        report["checks"]["media_host_app_music_launch"] = "passed"
        report["media_host_launch"] = host_start.splitlines()

        host_nodes = wait_for(
            lambda: capture(args.serial, args.output_dir, "media-host-before")[1],
            "Automotive media host accessibility tree", timeout=45,
        )
        if "Missing permission." in labels(host_nodes):
            cancel = next((
                node for node in host_nodes
                if node["text"].strip() == "Cancel" and node["clickable"] == "true" and node["bounds"]
            ), None)
            if cancel is None:
                raise RuntimeError("The Local Media Player permission prompt had no accessible Cancel action.")
            tap(args.serial, cancel["bounds"])
            report["checks"]["dismiss_local_media_permission_prompt"] = "passed"

        selector = adb(
            args.serial, "shell", "cmd", "package", "resolve-activity", "--brief", "--components",
            "-a", MEDIA_SELECTOR_ACTION, "-p", MEDIA_SELECTOR,
        )
        if MEDIA_SELECTOR not in selector or "AppGridActivity" not in selector:
            raise RuntimeError(f"Automotive media-source selector did not resolve: {selector!r}")
        selector_start = adb(
            args.serial, "shell", "am", "start", "-W",
            "-a", MEDIA_SELECTOR_ACTION,
            "-c", "android.intent.category.DEFAULT",
            "-p", MEDIA_SELECTOR,
            "--es", MEDIA_SELECTOR_MODE_EXTRA, "MEDIA_ONLY",
            timeout=45,
        )
        if "Status: ok" not in selector_start or MEDIA_SELECTOR not in selector_start:
            raise RuntimeError(f"Automotive media-source selector did not launch: {selector_start!r}")
        report["checks"]["media_source_selector_launch"] = "passed"
        report["media_source_selector_launch"] = selector_start.splitlines()

        def selector_ui():
            nodes = capture(args.serial, args.output_dir, "media-source-selector")[1]
            return nodes if any(
                "pleazyng" in (node["text"] + " " + node["content_desc"]).lower()
                for node in nodes
            ) else None

        selector_nodes = wait_for(
            selector_ui, "Pleazyng in the Automotive media-source selector", timeout=45,
        )
        entries = [node for node in selector_nodes if "pleazyng" in (node["text"] + " " + node["content_desc"]).lower()]
        if not entries:
            visible = sorted(labels(selector_nodes))
            raise RuntimeError(
                "The Automotive media-source selector did not expose Pleazyng; "
                f"visible accessibility labels: {visible!r}"
            )
        target = next((node for node in entries if node["clickable"] == "true" and node["bounds"]), entries[0])
        tap(args.serial, target["bounds"])
        report["checks"]["media_host_source_selection"] = "passed"
        report["media_host_selected_label"] = target["text"] or target["content_desc"]

        def bound_service():
            services = adb(args.serial, "shell", "dumpsys", "activity", "services", check=False)
            process = adb(args.serial, "shell", "pidof", PACKAGE, check=False)
            return (services, process) if SERVICE in services and process else None

        services, process = wait_for(bound_service, "headless Automotive service binding", timeout=45)
        report["checks"]["headless_service_start"] = "passed"
        report["app_pid_before_activity"] = process
        report["bound_service_excerpt"] = [line.strip() for line in services.splitlines() if SERVICE in line]
        report["checks"]["service_before_activity"] = "passed"

        preference_start = adb(
            args.serial, "shell", "am", "start", "-W", "-a",
            "android.intent.action.APPLICATION_PREFERENCES", "-n", preference_component, timeout=90,
        )
        if "Status: ok" not in preference_start or preference_component not in preference_start:
            raise RuntimeError(f"The parked Automotive setup activity did not launch: {preference_start!r}")
        report["parked_setup_activity_launch"] = preference_start.splitlines()
        activities = wait_for(
            lambda: adb(args.serial, "shell", "dumpsys", "activity", "activities", check=False),
            "activity diagnostics", timeout=10,
        )
        if PACKAGE not in activities or "mResumedActivity" not in activities and "topResumedActivity" not in activities:
            raise RuntimeError("The parked Automotive setup activity did not become the resumed activity.")
        capture(args.serial, args.output_dir, "parked-setup")
        report["checks"]["parked_setup_activity"] = "passed"
        report["status"] = "passed"
    except Exception as exc:  # Preserve the actual device state and hierarchy for diagnosis.
        report["error"] = f"{type(exc).__name__}: {exc}"
        try:
            capture(args.serial, args.output_dir, "failure")
        except Exception as capture_error:
            report["capture_error"] = f"{type(capture_error).__name__}: {capture_error}"
        raise
    finally:
        (args.output_dir / "qualification.json").write_text(json.dumps(report, indent=2) + "\n")

    print(json.dumps(report, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
