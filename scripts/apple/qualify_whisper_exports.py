#!/usr/bin/env python3
"""Reproduce a same-object host link comparison and real-model Whisper parity.

This probe uses the complete pinned source, all 31 bridge APIs and identical
compiler/CPU settings on both sides. The only link difference is the explicit
export list. Its Linux/x86-64 measurements are not Apple IPA measurements.
"""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import platform
import shutil
import subprocess
import sys
import tarfile
import urllib.request
import zlib

import whisper_ios_exports as profile


MAX_DOWNLOAD_BYTES = 128 * 1024 * 1024

RUNTIME_INPUTS = {
    "ggml-tiny.en-q5_1.bin": (
        "https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-tiny.en-q5_1.bin",
        "c77c5766f1cef09b6b7d47f21b546cbddd4157886b3b5d6d4f709e91e66c7c2b"),
    "jfk.wav": (
        "https://raw.githubusercontent.com/ggml-org/whisper.cpp/v1.9.2/samples/jfk.wav",
        "59dfb9a4acb36fe2a2affc14bacbee2920ff435cb13cc314a08c13f66ba7860e"),
}


def download(url: str, target: Path, digest: str) -> None:
    if target.is_file() and profile.sha256(target) == digest:
        return
    with urllib.request.urlopen(url, timeout=60) as source:
        data = source.read(MAX_DOWNLOAD_BYTES + 1)
    if len(data) > MAX_DOWNLOAD_BYTES:
        raise ValueError("Whisper qualification download exceeded the bounded input size")
    if hashlib.sha256(data).hexdigest() != digest:
        raise ValueError("Whisper qualification download failed its independent hash")
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_bytes(data)


def run(command: list[str], log: Path) -> None:
    with log.open("w") as output:
        subprocess.run(command, stdout=output, stderr=subprocess.STDOUT, check=True)


def deflate(data: bytes) -> int:
    compressor = zlib.compressobj(6, zlib.DEFLATED, -15)
    return len(compressor.compress(data) + compressor.flush())


def qualify(root: Path, work: Path, cmake: str, jobs: int) -> dict:
    if platform.system() != "Linux" or platform.machine() not in ("x86_64", "amd64"):
        raise ValueError("This measured recipe is a Linux x86-64 host probe")
    lock = profile.read_policy(root)
    work.mkdir(parents=True, exist_ok=True)
    archive = work / "flutter_whisper_ggml-0.0.2.tar.gz"
    download("https://pub.dev/api/archives/flutter_whisper_ggml-0.0.2.tar.gz", archive,
             lock["package"]["pub_archive_sha256"])
    source = work / "source"
    with tarfile.open(archive) as package:
        for member in package.getmembers():
            relative = Path(member.name)
            if relative.is_absolute() or ".." in relative.parts or member.issym() or member.islnk():
                raise ValueError("Unsafe Whisper qualification archive member")
            if member.isfile():
                target = source / relative
                data = package.extractfile(member).read()
                if target.is_file() and target.read_bytes() != data:
                    raise ValueError("Existing qualification source differs from the pinned package")
                if not target.exists():
                    target.parent.mkdir(parents=True, exist_ok=True)
                    target.write_bytes(data)
    profile.validate_inputs(root, lock, source)
    build = work / "host-build"
    run([cmake, "-S", str(source / "src"), "-B", str(build), "-DCMAKE_BUILD_TYPE=Release",
         "-DGGML_NATIVE=OFF", "-DGGML_OPENMP=OFF", "-DGGML_METAL=OFF",
         "-DCMAKE_C_FLAGS=-ffunction-sections -fdata-sections",
         "-DCMAKE_CXX_FLAGS=-ffunction-sections -fdata-sections",
         "-DCMAKE_SHARED_LINKER_FLAGS=-Wl,--gc-sections"], work / "host-configure.log")
    run([cmake, "--build", str(build), "--parallel", str(jobs)], work / "host-build.log")
    paired = work / "paired-host"
    paired.mkdir(exist_ok=True)
    bridge_symbols = [name[1:] for name in lock["exports"] if name.startswith("_fw_")]
    script = paired / "exports.map"
    script.write_text("{ global: " + "; ".join(bridge_symbols) + "; local: *; };\n")
    bridge = list(build.glob("CMakeFiles/flutter_whisper_plugin.dir/**/flutter_whisper_bridge.cpp.o"))
    if len(bridge) != 1:
        raise ValueError("Qualification bridge object is not unique")
    archives = [build / "whisper_cpp/src/libwhisper.a", *[
        build / "whisper_cpp/ggml/src" / f"lib{name}.a" for name in ("ggml", "ggml-cpu", "ggml-base")]]
    result = {"measurement_kind": "same-object Linux x86-64 source-link probe",
              "compiler": subprocess.check_output(["c++", "--version"], text=True).splitlines()[0],
              "cmake": subprocess.check_output([cmake, "--version"], text=True).splitlines()[0],
              "package_sha256": profile.sha256(archive), "retained_bridge_apis": bridge_symbols,
              "objects_sha256": {path.name: profile.sha256(path) for path in [bridge[0], *archives]}}
    for mode in ("full", "restricted"):
        target = paired / f"{mode}.so"
        command = ["c++", "-shared", "-Wl,--gc-sections", "-Wl,--build-id=none", str(bridge[0]),
                   "-Wl,--whole-archive", *map(str, archives), "-Wl,--no-whole-archive", "-ldl", "-lm", "-o", str(target)]
        if mode == "restricted":
            command.insert(1, "-Wl,--version-script=" + str(script))
        run(command, paired / f"{mode}-link.log")
        exports = subprocess.check_output(["nm", "-D", "--defined-only", str(target)], text=True)
        actual = {line.split()[-1] for line in exports.splitlines()}
        if not set(bridge_symbols) <= actual or mode == "restricted" and actual != set(bridge_symbols):
            raise ValueError("Qualification bridge exports were not preserved")
        (paired / f"{mode}-exports.txt").write_text(exports)
        (paired / f"{mode}-all-symbols.txt").write_text(subprocess.check_output(
            ["nm", "-S", "--defined-only", str(target)], text=True))
        subprocess.run(["strip", "--strip-unneeded", str(target)], check=True)
        data = target.read_bytes()
        result[mode] = {"raw": len(data), "deflate6": deflate(data), "exports": len(actual),
                        "sha256": hashlib.sha256(data).hexdigest()}
    for name, (url, digest) in RUNTIME_INPUTS.items():
        download(url, work / "runtime-inputs" / name, digest)
    for mode in ("full", "restricted"):
        run([sys.executable, str(root / "scripts/apple/probe_whisper_bridge.py"),
             "--library", str(paired / f"{mode}.so"), "--source", str(source),
             "--model", str(work / "runtime-inputs/ggml-tiny.en-q5_1.bin"),
             "--audio", str(work / "runtime-inputs/jfk.wav"),
             "--output", str(paired / f"{mode}-runtime.json")], paired / f"{mode}-runtime.log")
    runtime = (paired / "full-runtime.json").read_bytes()
    if runtime != (paired / "restricted-runtime.json").read_bytes():
        raise ValueError("Whisper source-link boundary changed the measured runtime output")
    observations = json.loads(runtime)
    result["savings"] = {key: result["full"][key] - result["restricted"][key] for key in ("raw", "deflate6")}
    result["runtime_parity"] = {
        "identical_json_bytes": len(runtime), "json_sha256": hashlib.sha256(runtime).hexdigest(),
        "inference_scenarios": len(observations["cases"]),
        "segments": sum(len(case["segments"]) for case in observations["cases"]),
        "tokens": sum(len(segment["tokens"]) for case in observations["cases"] for segment in case["segments"]),
        "options": ["greedy", "beam search", "CPU flash attention"],
        "checks": ["all 31 bridge API names", "device enumeration", "missing/empty models",
                   "null handles", "options ABI", "empty PCM", "segment/token text and timestamps",
                   "token probabilities", "language and error results", "finite nonnegative runtime timings"],
        "runtime_input_sha256": {name: digest for name, (_, digest) in RUNTIME_INPUTS.items()},
    }
    result["limitations"] = ["Host CPU probe uses the same compiled objects on both sides.",
                            "No Apple framework or new signed IPA was built.",
                            "Wall-clock timing values are checked, not byte-compared.",
                            "The host size delta is not an App Store download prediction."]
    (work / "qualification.json").write_text(json.dumps(result, indent=2) + "\n")
    return result


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source-root", type=Path, default=profile.ROOT)
    parser.add_argument("--work", type=Path, required=True)
    parser.add_argument("--cmake", default=shutil.which("cmake"))
    parser.add_argument("--jobs", type=int, default=2)
    args = parser.parse_args()
    if not args.cmake or not 1 <= args.jobs <= 16:
        parser.error("A CMake executable and 1–16 build jobs are required")
    report = qualify(args.source_root.resolve(strict=True), args.work.resolve(), args.cmake, args.jobs)
    print(json.dumps({"savings": report["savings"], "runtime_parity": report["runtime_parity"]}, indent=2))
