#!/usr/bin/env python3
"""Compare two Linux Sherpa runtimes through the unchanged published Dart API.

Build the pinned source once with the lock's CMake options, then again after
apply_app_profile(), using identical compilers, dependencies and ONNX Runtime.
Pass both resulting libsherpa-onnx-c-api.so files, the shared ONNX Runtime, a
resolved Dart package_config.json, and the app's pinned Moonshine/Silero files.
The receipt records Linux evidence only; it does not qualify CoreML or iOS.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import platform
import re
import shutil
import subprocess
import tempfile
from urllib.parse import unquote, urljoin, urlparse
import zlib

from build_sherpa_ios import LOCK, ROOT, sha256, validate_dart_package


def command(arguments: list[str], **kwargs) -> str:
    result = subprocess.run(arguments, check=True, capture_output=True, text=True, **kwargs)
    return result.stdout.strip() or result.stderr.strip()


def native_symbols(path: Path) -> list[str]:
    return sorted(line.split()[-1] for line in command(["nm", "-D", "--defined-only", str(path)]).splitlines())


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--baseline", type=Path, required=True)
    parser.add_argument("--candidate", type=Path, required=True)
    parser.add_argument("--onnxruntime", type=Path, required=True)
    parser.add_argument("--dart", default="dart")
    parser.add_argument("--packages", type=Path, required=True)
    parser.add_argument("--model-directory", type=Path, required=True)
    parser.add_argument("--vad-model", type=Path, required=True)
    parser.add_argument("--audio-fixture", type=Path, required=True)
    parser.add_argument("--baseline-build", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    if platform.system() != "Linux":
        raise ValueError("This qualification harness records Linux CPU parity; use device tests for iOS/CoreML")
    lock = json.loads(LOCK.read_text())
    config = args.packages.resolve(strict=True)
    entries = [entry for entry in json.loads(config.read_text())["packages"] if entry["name"] == "sherpa_onnx"]
    if len(entries) != 1:
        raise ValueError("Resolve the pinned published Sherpa Dart package before qualification")
    uri = urlparse(urljoin(config.as_uri(), entries[0]["rootUri"]))
    if uri.scheme != "file" or uri.netloc:
        raise ValueError("The qualification Dart package must be a resolved local directory")
    dart_package = Path(unquote(uri.path)).resolve(strict=True)
    validate_dart_package(dart_package, lock)
    probe = Path(__file__).with_suffix(".dart")
    env = dict(os.environ)
    env["LD_LIBRARY_PATH"] = str(args.onnxruntime.resolve().parent) + os.pathsep + env.get("LD_LIBRARY_PATH", "")
    outputs, binaries, exports = {}, {}, {}
    with tempfile.TemporaryDirectory(prefix="pleazyng-sherpa-qualification-") as directory:
        temporary = Path(directory)
        for name, library in (("baseline", args.baseline), ("candidate", args.candidate)):
            library = library.resolve(strict=True)
            if library.name != "libsherpa-onnx-c-api.so":
                raise ValueError("Keep each runtime in its own directory under its standard library filename")
            exports[name] = native_symbols(library)
            result = subprocess.run([
                args.dart, "--packages=" + str(config), str(probe), str(library.parent),
                str(args.model_directory.resolve()), str(args.vad_model.resolve()), str(args.audio_fixture.resolve()),
            ], env=env, check=True, capture_output=True)
            if result.stderr:
                raise ValueError(f"{name} emitted unexpected inference diagnostics: {result.stderr.decode(errors='replace')}")
            outputs[name] = result.stdout
            stripped = temporary / (name + ".so")
            shutil.copyfile(library, stripped)
            command(["strip", "--strip-unneeded", str(stripped)])
            payload = stripped.read_bytes()
            binaries[name] = {"unstripped_sha256": sha256(library), "stripped_sha256": sha256(stripped),
                              "stripped_bytes": len(payload), "stripped_deflate9_bytes": len(zlib.compress(payload, 9)) - 6}
    required = sorted(set(re.findall(r"['\"](Sherpa\w+)['\"]", (dart_package / "lib/src/sherpa_onnx_bindings.dart").read_text())))
    if exports["baseline"] != exports["candidate"] or not set(required).issubset(exports["candidate"]):
        raise ValueError("The app profile changed the original C ABI or an eager Dart binding")
    if outputs["baseline"] != outputs["candidate"]:
        raise ValueError("The app profile changed full Dart API JSON, including text/tokens/timestamps and VAD boundaries")
    cases = [json.loads(line) for line in outputs["candidate"].splitlines()]
    expected = {(case, chunk): count for case, count in (("normal", 1), ("silence", 0), ("repeated", 2))
                for chunk in (512, 4096)}
    if len(cases) != len(expected) or {(case["case"], case["chunk"]): len(case["segments"]) for case in cases} != expected:
        raise ValueError("The qualification fixture no longer exercises its expected speech/silence/lifecycle cases")
    model_files = {name: args.model_directory / name for name in ("encoder_model.ort", "decoder_model_merged.ort", "tokens.txt")}
    model_files.update(silero_vad=args.vad_model, audio_fixture=args.audio_fixture)
    native_build = args.baseline_build.resolve(strict=True)
    manifests = [native_build / "CMakeCache.txt",
                 native_build / "sherpa-onnx/c-api/CMakeFiles/sherpa-onnx-c-api.dir/flags.make",
                 native_build / "sherpa-onnx/c-api/CMakeFiles/sherpa-onnx-c-api.dir/link.txt",
                 native_build / "sherpa-onnx/csrc/CMakeFiles/sherpa-onnx-core.dir/flags.make"]
    report = {
        "schema_version": 1,
        "scope": "Linux x86_64 CPU feasibility and Dart API parity only; no iOS size or CoreML runtime claim",
        "source": lock["source"], "profile": lock["app_profile"],
        "dependency_archives": lock["dependencies"],
        "onnxruntime_shared_library": {"name": args.onnxruntime.resolve().name, "sha256": sha256(args.onnxruntime)},
        "toolchain": {"machine": platform.machine(), "compiler": command(["c++", "--version"]).splitlines()[0],
                      "strip": command(["strip", "--version"]).splitlines()[0],
                      "dart": command([args.dart, "--version"]).splitlines()[0]},
        "baseline_build_manifests": {path.relative_to(native_build).as_posix(): sha256(path) for path in manifests},
        "linked_static_archives": {path.name: sha256(path) for path in sorted((native_build / "lib").glob("*.a"))},
        "binaries": binaries, "exported_c_api_count": len(exports["candidate"]), "eager_dart_binding_count": len(required),
        "full_dart_json_identical": True, "full_dart_json_sha256": hashlib.sha256(outputs["candidate"]).hexdigest(),
        "fixtures": {name: {"filename": path.name, "sha256": sha256(path)} for name, path in model_files.items()},
        "scenarios": [{"case": case["case"], "chunk_samples": case["chunk"],
                       "segments": [{"start_sample": segment["start"], "sample_count": segment["samples"],
                                     "token_count": len(segment["result"]["tokens"]),
                                     "token_timestamp_count": len(segment["result"]["timestamps"])}
                                    for segment in case["segments"]]} for case in cases],
        "lifecycle": "Each scenario creates/frees recognizer and VAD; each stream, recognizer and VAD is freed twice to check wrapper idempotence",
        "harness_sha256": {Path(__file__).name: sha256(Path(__file__)), probe.name: sha256(probe)},
        "recipe": [
            "Build the locked Sherpa source and dependency archives on Linux with identical Release compiler flags and the lock's cmake_options (TTS/diarization off).",
            "Reuse the same ONNX Runtime 1.28.2 shared library for both baselines; do not prune any model operators or execution providers.",
            "Apply build_sherpa_ios.apply_app_profile to a fresh pinned source copy, then rebuild the same C API target with identical compiler/dependency inputs.",
            "Run scripts/apple/qualify_sherpa_runtime.py --help and supply both native libraries, resolved Dart packages, model/fixture paths and baseline CMake build directory.",
        ],
    }
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(report, indent=2) + "\n")
    print(json.dumps({"output": str(args.output), "binaries": binaries, "parity": "six scenarios byte-identical"}, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
