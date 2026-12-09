#!/usr/bin/env python3
"""Measure a paired Linux ORT build through the pinned published Sherpa Dart API.

First build the locked Microsoft source on Linux with tools/ci_build/build.py:
--config Release --build_shared_lib --skip_tests --skip_submodule_sync
--compile_no_warning_as_error --cmake_generator Ninja --cmake_extra_defines
CMAKE_POLICY_VERSION_MINIMUM=3.5 onnxruntime_BUILD_UNIT_TESTS=OFF

Pass that Release build directory and clean source checkout below. With
--rebuild-candidate, this compiles upstream's generated CPU/contrib registries
and relinks with every unchanged baseline object and the identical link flags.
Without type pruning, the generated type-control file must remain identical.
The receipt is Linux CPU evidence only, not an iOS/CoreML/XNNPACK measurement.
"""
from __future__ import annotations

import argparse
from concurrent.futures import ThreadPoolExecutor
import hashlib
import json
import os
from pathlib import Path
import platform
import shlex
import shutil
import subprocess
import sys
import tempfile
from urllib.parse import unquote, urljoin, urlparse
import zlib

from build_sherpa_ios import LOCK, ROOT, sha256, validate_dart_package
from build_onnxruntime_ios import load_profile


def command(arguments: list, **kwargs) -> str:
    result = subprocess.run(list(map(str, arguments)), check=True, capture_output=True, text=True, **kwargs)
    return result.stdout.strip() or result.stderr.strip()


def source_tools(source: Path):
    sys.path[:0] = [str(source / "tools/ci_build"), str(source / "tools/python")]
    import op_registration_utils
    return op_registration_utils


def registration_report(source: Path, candidate: Path, config: Path) -> dict:
    tools = source_tools(source)
    selected = {}
    for line in config.read_text().splitlines():
        if line and not line.startswith("#"):
            domain, _, operators = line.split(";")
            selected.setdefault(domain, set()).update(operators.split(","))

    class Collect(tools.RegistrationProcessor):
        def __init__(self):
            self.rows = set()

        def process_registration(self, lines, domain, operator, start_version, end_version=None, type=None):
            self.rows.add((tools.map_ort_constant_to_domain(domain, False), operator, start_version, end_version, type))

        def process_other_line(self, line):
            pass

        def ok(self):
            return True

    result = {}
    for name, relative in (("cpu", "onnxruntime/core/providers/cpu/cpu_execution_provider.cc"),
                           ("contrib", "onnxruntime/contrib_ops/cpu/cpu_contrib_kernels.cc")):
        original, generated = Collect(), Collect()
        tools.process_kernel_registration_file(str(source / relative), original)
        tools.process_kernel_registration_file(str(candidate / "op_reduction.generated" / relative), generated)
        expected = {row for row in original.rows if row[1] in selected.get(row[0], set())}
        if expected != generated.rows:
            raise ValueError(f"The profile changed a retained {name} registration type/version range")
        result[name] = {"original_variants": len(original.rows), "retained_variants": len(generated.rows),
                        "missing_variants": 0, "extra_variants": 0}
    return result


def build_candidate(source: Path, baseline: Path, output: Path, config: Path) -> None:
    source_tools(source)
    from reduce_op_kernels import reduce_ops

    for folder in (source / "include", source / "onnxruntime", source / "model_package"):
        for path in folder.rglob("*"):
            if path.suffix not in {".h", ".hpp", ".cc", ".cpp", ".mm", ".c"} or "test" in path.parts:
                continue
            if "REDUCED_OPS_BUILD" in path.read_text():
                raise ValueError("Review changed production preprocessor branches before reusing baseline objects")
    output.mkdir(parents=True, exist_ok=True)
    reduce_ops(str(config), str(output), False, False, True)
    type_file = Path("onnxruntime/core/providers/op_kernel_type_control_overrides.inc")
    if (source / type_file).read_bytes() != (output / "op_reduction.generated" / type_file).read_bytes():
        raise ValueError("Type-control changes require a full rebuild; this probe preserves all types")
    commands = command(["ninja", "-t", "commands"], cwd=baseline).splitlines()
    compilation = []
    for relative in ("onnxruntime/core/providers/cpu/cpu_execution_provider.cc",
                     "onnxruntime/contrib_ops/cpu/cpu_contrib_kernels.cc"):
        original = source / relative
        matching = [line for line in commands if line.endswith(" -c " + str(original))]
        if len(matching) != 1:
            raise ValueError("Expected exactly one baseline compilation command for each registration file")
        args = shlex.split(matching[0])
        target = output / (original.name + ".o")
        args[args.index("-o") + 1] = str(target)
        if "-MF" in args:
            args[args.index("-MF") + 1] = str(target) + ".d"
        args[args.index("-c") + 1] = str(output / "op_reduction.generated" / relative)
        args[1:1] = ["-I" + str(output / "op_reduction.generated/onnxruntime"), "-DREDUCED_OPS_BUILD"]
        command(args, cwd=baseline)
        compilation.append({"original": matching[0], "candidate": args})
    archive = output / "libonnxruntime_providers.a"
    shutil.copyfile(baseline / archive.name, archive)
    members = command(["ar", "t", archive]).splitlines()
    objects = [output / name for name in ("cpu_execution_provider.cc.o", "cpu_contrib_kernels.cc.o")]
    if any(members.count(path.name) != 1 for path in objects):
        raise ValueError("Unexpected duplicate registration archive member")
    command(["ar", "r", archive, *objects])
    command(["ranlib", archive])
    matches = [line for line in commands if " -o libonnxruntime.so." in line]
    if len(matches) != 1 or not matches[0].startswith(": && ") or not matches[0].endswith(" && :"):
        raise ValueError("Review the changed baseline shared-library link command")
    link = [arg.replace("\\$ORIGIN", "$ORIGIN") for arg in shlex.split(matches[0][5:-5])]
    if link.count("libonnxruntime_providers.a") != 1:
        raise ValueError("The baseline must link its CPU provider archive exactly once")
    link[link.index("libonnxruntime_providers.a")] = str(archive)
    link[link.index("-o") + 1] = str(output / "libonnxruntime.so")
    link = ["-Wl,--dependency-file=" + str(output / "link.d") if arg.startswith("-Wl,--dependency-file=") else arg
            for arg in link]
    command(link, cwd=baseline)
    (output / "registration-commands.json").write_text(json.dumps(compilation, indent=2) + "\n")
    (output / "link-command.json").write_text(json.dumps(link, indent=2) + "\n")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ("source", "baseline-build", "candidate-build", "sherpa-library", "packages", "model-directory",
                 "vad-model", "audio-fixture", "output"):
        parser.add_argument("--" + name, type=Path, required=True)
    parser.add_argument("--dart", default="dart")
    parser.add_argument("--rebuild-candidate", action="store_true")
    args = parser.parse_args()
    if platform.system() != "Linux" or platform.machine() != "x86_64":
        raise ValueError("This paired qualification records Linux x86_64 CPU evidence only")
    sherpa_lock = json.loads(LOCK.read_text())
    profile = load_profile(ROOT, sherpa_lock)
    source = args.source.resolve(strict=True)
    if (command(["git", "-C", source, "rev-parse", "HEAD"]) != profile["source"]["commit"]
            or command(["git", "-C", source, "status", "--porcelain"])):
        raise ValueError("Use a clean checkout of the exact locked ORT source commit")
    native = args.baseline_build.resolve(strict=True)
    candidate = args.candidate_build.resolve()
    config = ROOT / profile["operator_config"]["path"]
    if args.rebuild_candidate:
        build_candidate(source, native, candidate, config)
    variants = registration_report(source, candidate, config)
    package_config = args.packages.resolve(strict=True)
    packages = json.loads(package_config.read_text())["packages"]
    entries = [entry for entry in packages if entry["name"] == "sherpa_onnx"]
    if len(entries) != 1:
        raise ValueError("Resolve exactly one pinned published Sherpa Dart package")
    uri = urlparse(urljoin(package_config.as_uri(), entries[0]["rootUri"]))
    if uri.scheme != "file" or uri.netloc:
        raise ValueError("The qualification Dart package must be a local resolved directory")
    validate_dart_package(Path(unquote(uri.path)), sherpa_lock)
    models = {name: args.model_directory / name for name in ("encoder_model.ort", "decoder_model_merged.ort")}
    models["silero_vad.int8.onnx"] = args.vad_model
    if {name: sha256(path) for name, path in models.items()} != profile["models"]:
        raise ValueError("The qualification models differ from the exact app model pins")
    files = {**models, "tokens.txt": args.model_directory / "tokens.txt", "audio_fixture": args.audio_fixture}
    baseline_library = native / ("libonnxruntime.so." + profile["version"])
    runtimes = {"baseline": baseline_library, "candidate": candidate / "libonnxruntime.so"}
    exports = {name: command(["nm", "-D", "--defined-only", library]).splitlines() for name, library in runtimes.items()}
    # Addresses differ after dead stripping; the versioned public symbol names must not.
    if sorted(line.split()[-1] for line in exports["baseline"]) != sorted(line.split()[-1] for line in exports["candidate"]):
        raise ValueError("The candidate changed the full ONNX Runtime exported C ABI")
    probe = Path(__file__).with_suffix(".dart")
    hook_source = Path(__file__).with_name("qualify_onnxruntime_hook.cc")
    binaries, results = {}, {}
    with tempfile.TemporaryDirectory(prefix="pleazyng-ort-qualification-") as directory:
        temporary = Path(directory)
        hook = temporary / "optimization-hook.so"
        command(["c++", "-std=c++17", "-shared", "-fPIC", "-O2", "-I",
                 source / "include/onnxruntime/core/session", hook_source, "-ldl", "-o", hook])
        for name, library in runtimes.items():
            stage = temporary / name
            stage.mkdir()
            shutil.copyfile(library, stage / "libonnxruntime.so")
            shutil.copyfile(args.sherpa_library, stage / "libsherpa-onnx-c-api.so")
            measured = stage / "stripped.so"
            shutil.copyfile(library, measured)
            command(["strip", "--strip-unneeded", measured])
            payload = measured.read_bytes()
            binaries[name] = {"unstripped_sha256": sha256(library), "stripped_sha256": sha256(measured),
                              "stripped_bytes": len(payload),
                              "stripped_deflate6_bytes": len(zlib.compress(payload, 6)) - 6,
                              "stripped_deflate9_bytes": len(zlib.compress(payload, 9)) - 6}

        def exercise(item):
            name, level = item
            stage = temporary / name
            env = dict(os.environ, LD_PRELOAD=str(hook), PLEAZYNG_ORT_OPTIMIZATION=str(level),
                       PLEAZYNG_ORT_LIBRARY=str(stage / "libonnxruntime.so"))
            completed = subprocess.run([args.dart, "--packages=" + str(package_config), str(probe), str(stage),
                                        str(args.model_directory.resolve()), str(args.vad_model.resolve()),
                                        str(args.audio_fixture.resolve())], env=env, capture_output=True, check=True)
            expected = f"PLEAZYNG_ORT_PROBE level={level} version={profile['version']} library={stage}/libonnxruntime.so\n"
            if completed.stderr.decode() != expected:
                raise ValueError("Unexpected runtime diagnostics or an incorrectly loaded candidate library")
            if len(completed.stdout.splitlines()) != 13:
                raise ValueError("Expected all 13 direct/normal/short/padded/silence/repeated scenarios")
            return item, completed.stdout

        with ThreadPoolExecutor(max_workers=2) as workers:
            results.update(workers.map(exercise, [(name, level) for level in (0, 1, 2, 99) for name in runtimes]))
    for level in (0, 1, 2, 99):
        if results["baseline", level] != results["candidate", level]:
            raise ValueError(f"ORT profile changed full displayed/API output at optimization level {level}")
    report = {
        "schema_version": 1,
        "scope": "Linux x86_64 CPU only; no iOS size or CoreML/XNNPACK runtime claim",
        "source": profile["source"], "operator_config": profile["operator_config"],
        "binaries": binaries, "registration_variants": variants,
        "fixture_files": {name: {"filename": path.name, "sha256": sha256(path)} for name, path in files.items()},
        "sherpa_wrapper_sha256": sha256(args.sherpa_library),
        "toolchain": {"compiler": command(["c++", "--version"]).splitlines()[0],
                      "strip": command(["strip", "--version"]).splitlines()[0],
                      "dart": command([args.dart, "--version"])},
        "paired_optimizer_levels": [0, 1, 2, 99], "scenarios_per_level": 13,
        "full_dart_json_identical": True,
        "full_dart_json_sha256_by_level": {str(level): hashlib.sha256(results["candidate", level]).hexdigest()
                                          for level in (0, 1, 2, 99)},
        "baseline_build_manifests": {name: sha256(native / name) for name in ("CMakeCache.txt", "build.ninja")},
        "candidate_build_manifests": {name: sha256(candidate / name)
                                      for name in ("registration-commands.json", "link-command.json")},
        "harness_sha256": {path.name: sha256(path) for path in (Path(__file__), probe, hook_source)},
        "method": "Only upstream-generated CPU/contrib registry objects rebuilt; every unchanged full-build object and link option reused. All retained kernel types/version ranges checked exactly; type overrides unchanged.",
    }
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(report, indent=2) + "\n")
    print(json.dumps({"output": str(args.output), "binaries": binaries, "parity": "52 scenarios byte-identical"}, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
