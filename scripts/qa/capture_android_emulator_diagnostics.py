"""Capture bounded Android emulator diagnostics after a hosted-runner failure."""

from __future__ import annotations

import argparse
from pathlib import Path
import re
import subprocess
from typing import Callable, Sequence


DIAGNOSTIC_TIMEOUT_SECONDS = 20
RunCommand = Callable[..., subprocess.CompletedProcess[bytes]]


def _capture(
    command: Sequence[str],
    *,
    output_path: Path | None,
    report: list[str],
    run_command: RunCommand,
) -> bool:
    rendered = " ".join(command)
    try:
        result = run_command(list(command), capture_output=True, check=False, timeout=DIAGNOSTIC_TIMEOUT_SECONDS)
    except subprocess.TimeoutExpired as exc:
        report.append(f"timed out after {DIAGNOSTIC_TIMEOUT_SECONDS}s: {rendered}")
        if output_path is not None and exc.stdout:
            value = exc.stdout if isinstance(exc.stdout, bytes) else exc.stdout.encode()
            output_path.write_bytes(value)
        return False
    except OSError as exc:
        report.append(f"could not run {rendered}: {exc}")
        return False

    stdout = result.stdout or b""
    stderr = (result.stderr or b"").decode("utf-8", errors="replace").strip()
    report.append(f"exit {result.returncode}: {rendered}")
    if stderr:
        report.append(stderr)
    if output_path is not None and result.returncode == 0 and stdout:
        output_path.write_bytes(stdout)
    return result.returncode == 0


def capture_diagnostics(
    *,
    serial: str,
    output_dir: Path,
    prefix: str,
    include_ui: bool = False,
    run_command: RunCommand = subprocess.run,
) -> Path:
    if not re.fullmatch(r"[a-z0-9][a-z0-9-]*", prefix):
        raise ValueError("prefix must contain lowercase letters, digits and hyphens")
    output_dir.mkdir(parents=True, exist_ok=True)
    report: list[str] = []
    base = ["adb", "-s", serial]

    _capture(
        [*base, "logcat", "-b", "crash", "-d"],
        output_path=output_dir / f"{prefix}-crash-log.txt",
        report=report,
        run_command=run_command,
    )

    screenshot = output_dir / f"{prefix}-failure.png"
    if _capture(
        [*base, "exec-out", "screencap", "-p"],
        output_path=screenshot,
        report=report,
        run_command=run_command,
    ) and screenshot.exists() and not screenshot.read_bytes().startswith(b"\x89PNG\r\n\x1a\n"):
        raw_capture = output_dir / f"{prefix}-screencap.raw"
        screenshot.replace(raw_capture)
        report.append(f"screenshot command returned data without a PNG signature; raw capture saved as {raw_capture.name}")

    if include_ui:
        remote_xml = "/sdcard/pleazyng-qa-window.xml"
        if _capture(
            [*base, "shell", "uiautomator", "dump", remote_xml],
            output_path=None,
            report=report,
            run_command=run_command,
        ):
            _capture(
                [*base, "pull", remote_xml, str(output_dir / f"{prefix}-failure.xml")],
                output_path=output_dir / f"{prefix}-failure.xml",
                report=report,
                run_command=run_command,
            )

    report_path = output_dir / f"{prefix}-diagnostic-collection.log"
    report_path.write_text("\n".join(report) + "\n", encoding="utf-8")
    return report_path


def main(argv: Sequence[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--serial", required=True)
    parser.add_argument("--output-dir", type=Path, required=True)
    parser.add_argument("--prefix", required=True)
    parser.add_argument("--include-ui", action="store_true")
    args = parser.parse_args(argv)
    capture_diagnostics(
        serial=args.serial,
        output_dir=args.output_dir,
        prefix=args.prefix,
        include_ui=args.include_ui,
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
