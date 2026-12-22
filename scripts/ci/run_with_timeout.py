#!/usr/bin/env python3
"""Run one command with a wall-clock limit on every runner OS."""

from __future__ import annotations

import argparse
import subprocess
import sys
from collections.abc import Sequence


def run_command(command: Sequence[str], seconds: float) -> int:
    if seconds <= 0:
        raise ValueError("timeout must be positive")
    if not command:
        raise ValueError("command is required")

    try:
        return subprocess.run(command, timeout=seconds, check=False).returncode
    except subprocess.TimeoutExpired:
        print(f"Command exceeded its {seconds:g}s timeout: {command[0]}", file=sys.stderr)
        return 124


def main(argv: Sequence[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("seconds", type=float, help="maximum wall-clock duration")
    parser.add_argument("command", nargs=argparse.REMAINDER)
    args = parser.parse_args(argv)
    command = args.command[1:] if args.command[:1] == ["--"] else args.command
    try:
        return run_command(command, args.seconds)
    except ValueError as error:
        parser.error(str(error))
    return 2


if __name__ == "__main__":
    raise SystemExit(main())
