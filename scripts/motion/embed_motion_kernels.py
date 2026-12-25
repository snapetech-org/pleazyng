#!/usr/bin/env python3
"""Generate the normal-build embedded OpenCL program, or check it for drift."""
import argparse
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / 'shared/cpp/motion/motion_kernels.cl'
HEADER = SOURCE.with_suffix('.h')


def generated():
    return ('// Generated from motion_kernels.cl by scripts/motion/embed_motion_kernels.py.\n'
            '#pragma once\n// clang-format off\nstatic const char pz_motion_kernel_source[] =\n' +
            ''.join(json.dumps(line + '\n') + '\n' for line in SOURCE.read_text().splitlines()) + ';\n// clang-format on\n')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--check', action='store_true')
    args = parser.parse_args()
    if args.check:
        if HEADER.read_text() != generated():
            raise SystemExit('Motion kernel header is stale; run scripts/motion/embed_motion_kernels.py')
    else:
        HEADER.write_text(generated())
