#!/usr/bin/env python3
"""Build and cache the pinned full iOS speech runtime with unused kernels removed.

This retains CPU, CoreML, XNNPACK, ONNX/ORT loading, exceptions, all tensor types
and every registered version of each retained operator. The selected model and
consumer contract is checked separately from the compiled-runtime cache key.
"""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path, PurePosixPath
import platform
import re
import shutil
import struct
import sys
import tempfile
import zipfile

if __package__:
    from .build_sherpa_ios import download, extract_archive, run, sha256, tree_hashes, validate_consumer
else:
    from build_sherpa_ios import download, extract_archive, run, sha256, tree_hashes, validate_consumer


DEPLOYMENT_TARGET = "15.5"
PROVIDERS = ["CPUExecutionProvider", "CoreMLExecutionProvider", "XnnpackExecutionProvider"]
PRESERVED_SETTINGS = {
    "onnxruntime_BUILD_APPLE_FRAMEWORK": "ON",
    "onnxruntime_USE_COREML": "ON",
    "onnxruntime_USE_XNNPACK": "ON",
    "onnxruntime_REDUCED_OPS_BUILD": "ON",
    "onnxruntime_MINIMAL_BUILD": "OFF",
    "onnxruntime_EXTENDED_MINIMAL_BUILD": "OFF",
    "onnxruntime_DISABLE_EXCEPTIONS": "OFF",
    "onnxruntime_DISABLE_RTTI": "OFF",
    "onnxruntime_DISABLE_EXTERNAL_INITIALIZERS": "OFF",
    "onnxruntime_DISABLE_FLOAT4_TYPES": "OFF",
    "onnxruntime_DISABLE_FLOAT8_TYPES": "OFF",
    "onnxruntime_DISABLE_OPTIONAL_TYPE": "OFF",
    "onnxruntime_DISABLE_SPARSE_TENSORS": "OFF",
    "onnxruntime_DISABLE_STRING_TYPE": "OFF",
    "onnxruntime_DISABLE_ML_OPS": "OFF",
    "onnxruntime_DISABLE_CONTRIB_OPS": "OFF",
    "onnxruntime_ENABLE_TRAINING": "OFF",
    "onnxruntime_ENABLE_TRAINING_OPS": "OFF",
    "onnxruntime_USE_KLEIDIAI": "OFF",
    "CMAKE_OSX_ARCHITECTURES": "arm64",
    "CMAKE_OSX_DEPLOYMENT_TARGET": DEPLOYMENT_TARGET,
}


def load_profile(root: Path, sherpa_lock: dict) -> dict:
    spec = sherpa_lock["onnxruntime"]["build_lock"]
    path = root / spec["path"]
    if sha256(path) != spec["sha256"]:
        raise ValueError("The ONNX Runtime build lock differs from its reviewed SHA256 pin")
    profile = json.loads(path.read_text())
    config = root / profile["operator_config"]["path"]
    if sha256(config) != profile["operator_config"]["sha256"]:
        raise ValueError("The ONNX Runtime operator profile differs from its reviewed SHA256 pin")
    if (profile["version"] != sherpa_lock["onnxruntime"]["version"]
            or profile["consumer_files"] != sherpa_lock["app_profile"]["consumer_files"]):
        raise ValueError("Review both speech and ONNX Runtime profiles after a consumer/model change")
    if profile["providers"] != PROVIDERS or profile["deployment_target"] != DEPLOYMENT_TARGET:
            raise ValueError("The speech runtime must retain CPU, CoreML, XNNPACK and the iOS 15.5 floor")
    validate_consumer(root, sherpa_lock)
    return profile


def profile_identity(root: Path, sherpa_lock: dict) -> dict:
    profile = load_profile(root, sherpa_lock)
    return {
        "lock": sha256(root / sherpa_lock["onnxruntime"]["build_lock"]["path"]),
        "builder": sha256(root / "scripts/apple/build_onnxruntime_ios.py"),
        "operators": profile["operator_config"]["sha256"],
        "consumer_files": profile["consumer_files"],
    }


def runtime_identity(root: Path, profile: dict, toolchain: dict) -> dict:
    # Consumer text and qualification metadata do not affect compiled ORT code.
    # A reviewed UI-only edit therefore reuses this artifact while the enclosing
    # Sherpa build still checks the new complete consumer contract every time.
    return {
        "source": profile["source"], "dependencies": profile["dependencies"],
        "python_dependency": profile["python_dependency"],
        "operators": profile["operator_config"]["sha256"],
        "providers": profile["providers"], "deployment_target": DEPLOYMENT_TARGET,
        "builder": sha256(root / "scripts/apple/build_onnxruntime_ios.py"),
        "shared_io": sha256(root / "scripts/apple/build_sherpa_ios.py"),
        "toolchain": toolchain,
    }


def toolchain_identity() -> dict:
    return {"python": list(sys.version_info[:3]),
            "xcode": run(["xcodebuild", "-version"], capture=True),
            "sdk": run(["xcrun", "--sdk", "iphoneos", "--show-sdk-version"], capture=True),
            "clang": run(["xcrun", "--sdk", "iphoneos", "clang", "--version"], capture=True),
            "cmake": run(["cmake", "--version"], capture=True)}


def cache_key(identity: dict) -> str:
    return hashlib.sha256(json.dumps(identity, sort_keys=True).encode()).hexdigest()[:24]


def validate_receipt_contract(receipt: dict, identity: dict) -> None:
    if receipt.get("schema_version") != 1 or receipt.get("identity") != identity:
        raise ValueError("The ONNX Runtime receipt does not match its selected build inputs")
    if (receipt.get("providers") != PROVIDERS or receipt.get("settings") != PRESERVED_SETTINGS
            or receipt.get("tensor_type_overrides_unchanged") is not True):
        raise ValueError("The ONNX Runtime receipt lost its preserved runtime contract")
    contract = receipt.get("contract", {})
    digest = contract.get("static_archive_sha256", "")
    if (contract.get("architecture") != "arm64" or contract.get("platform") != "iOS"
            or not isinstance(contract.get("objects"), int) or contract["objects"] < 1
            or not isinstance(contract.get("maximum_deployment_version"), int)
            or not 0 < contract["maximum_deployment_version"] <= (15 << 16) | (5 << 8)
            or not re.fullmatch(r"[0-9a-f]{64}", digest)
            or receipt.get("files", {}).get("onnxruntime.framework/onnxruntime") != digest):
        raise ValueError("The ONNX Runtime receipt has an invalid static iOS 15.5 archive contract")
    dependencies = {item["name"]: item["sha256"] for item in identity["dependencies"]}
    if receipt.get("dependency_archives") != dependencies:
        raise ValueError("The ONNX Runtime receipt changed a pinned dependency archive")


def validate_prepared_receipt(root: Path, sherpa_lock: dict, outer: dict) -> None:
    nested = outer.get("onnxruntime_build")
    if not isinstance(nested, dict):
        raise ValueError("The selected Sherpa framework is missing its ONNX Runtime build receipt")
    toolchain = nested.get("identity", {}).get("toolchain", {})
    if set(toolchain) != {"python", "xcode", "sdk", "cmake", "clang"}:
        raise ValueError("The ONNX Runtime receipt is missing its build toolchain")
    python = toolchain["python"]
    if (not isinstance(python, list) or len(python) != 3 or not all(type(value) is int for value in python)
            or tuple(python) < (3, 10, 0)):
        raise ValueError("The ONNX Runtime receipt requires Python3.10 or later")
    if any(toolchain[key] != outer["identity"].get(key) for key in toolchain):
        raise ValueError("The Sherpa and ONNX Runtime build toolchains do not match")
    profile = load_profile(root, sherpa_lock)
    validate_receipt_contract(nested, runtime_identity(root, profile, toolchain))


def build_source_file(relative: PurePosixPath) -> bool:
    if not relative.parts or str(relative).startswith("onnxruntime/test/"):
        return False
    return relative.parts[0] in {"cmake", "include", "onnxruntime", "tools", "model_package"} or str(relative) in {
        "VERSION_NUMBER", "LICENSE", "ThirdPartyNotices.txt", "build.sh",
        "orttraining/orttraining/training_ops/cpu/cpu_training_kernels.cc",
    }


def localize_dependencies(source: Path, profile: dict, inputs: Path, downloads: Path) -> dict:
    """Use exact verified local archives; an undeclared fetch fails closed."""
    inputs.mkdir()
    selected = {item["name"]: item for item in profile["dependencies"]}
    path = source / "cmake/deps.txt"
    rows, consumed = [], set()
    for line in path.read_text().splitlines():
        if not line or line.startswith("#"):
            rows.append(line)
            continue
        name, url, upstream_sha1 = line.split(";")
        if name in selected:
            spec = selected[name]
            if spec["url"] != url or spec["sha1"] != upstream_sha1:
                raise ValueError(f"The pinned ORT dependency graph changed: {name}")
            extension = ".tar.gz" if url.endswith(".tar.gz") else ".zip"
            archive = inputs / (name + extension)
            shutil.copyfile(download(spec, downloads), archive)
            consumed.add(name)
        else:
            archive = inputs / ("undeclared-" + name + ".zip")
        rows.append(f"{name};{archive};{upstream_sha1}")
    if consumed != selected.keys():
        raise ValueError("An ORT dependency pin is missing from the exact upstream graph")
    path.write_text("\n".join(rows) + "\n")
    return {name: spec["sha256"] for name, spec in sorted(selected.items())}


def extract_python_dependency(archive: Path, target: Path) -> None:
    target.mkdir()
    with zipfile.ZipFile(archive) as wheel:
        for member in wheel.infolist():
            relative = PurePosixPath(member.filename)
            if relative.is_absolute() or ".." in relative.parts or "\\" in member.filename:
                raise ValueError("Unsafe Python build-tool archive path")
            if not relative.parts or relative.parts[0] != "flatbuffers" or member.is_dir():
                continue
            output = target.joinpath(*relative.parts)
            output.parent.mkdir(parents=True, exist_ok=True)
            output.write_bytes(wheel.read(member))
    if not (target / "flatbuffers/__init__.py").is_file():
        raise ValueError("The pinned pure-Python flatbuffers build tool is missing")


def build_command(source: Path, build: Path, config: Path) -> list[str]:
    return [sys.executable, str(source / "tools/ci_build/build.py"),
            "--build_dir", str(build), "--config", "Release", "--update", "--build", "--parallel", "4",
            "--skip_tests", "--skip_submodule_sync", "--compile_no_warning_as_error",
            "--build_apple_framework", "--ios", "--use_xcode", "--apple_sysroot", "iphoneos",
            "--osx_arch", "arm64", "--apple_deploy_target", DEPLOYMENT_TARGET,
            "--use_coreml", "--use_xnnpack", "--no_kleidiai", "--include_ops_by_config", str(config),
            "--cmake_extra_defines", "CMAKE_POLICY_VERSION_MINIMUM=3.5", "FLATBUFFERS_BUILD_FLATC=OFF",
            "onnxruntime_BUILD_UNIT_TESTS=OFF", "FETCHCONTENT_TRY_FIND_PACKAGE_MODE=NEVER",
            "FETCHCONTENT_UPDATES_DISCONNECTED=ON", "CMAKE_XCODE_ATTRIBUTE_CODE_SIGNING_ALLOWED=NO",
            "Python_EXECUTABLE=" + sys.executable]


def validate_cmake_cache(path: Path) -> dict:
    values = {}
    for line in path.read_text().splitlines():
        match = re.fullmatch(r"([^/#][^:]*):[^=]+=(.*)", line)
        if match:
            values[match[1]] = match[2]
    changed = {key: values.get(key) for key, expected in PRESERVED_SETTINGS.items() if values.get(key) != expected}
    if changed:
        raise ValueError(f"The ORT build changed a required provider/loader/type/error/platform setting: {changed}")
    # This is a full runtime. The Apple driver also links an intermediate dylib
    # before assembling its static framework; only that static framework is used.
    return {key: values[key] for key in PRESERVED_SETTINGS}


def static_contract(path: Path) -> dict:
    """Check the real prelinked archive, including its arm64/iOS deployment floor."""
    data = path.read_bytes()
    if not data.startswith(b"!<arch>\n"):
        raise ValueError("Expected a static ONNX Runtime archive, not a separately loaded dylib")
    cursor, objects, maximum = 8, 0, 0
    while cursor < len(data):
        if cursor + 60 > len(data) or data[cursor + 58:cursor + 60] != b"`\n":
            raise ValueError("Corrupt ORT archive header")
        header = data[cursor:cursor + 60]
        name = header[:16].decode("ascii").strip()
        length = int(header[48:58])
        cursor += 60
        if length < 0 or cursor + length > len(data):
            raise ValueError("Corrupt ORT archive member size")
        member = data[cursor:cursor + length]
        cursor += length + length % 2
        if name.startswith("#1/"):
            name_length = int(name[3:])
            if not 0 < name_length <= len(member):
                raise ValueError("Corrupt ORT archive member name")
            name = member[:name_length].rstrip(b"\0").decode("ascii")
            member = member[name_length:]
        if name.startswith("__.SYMDEF") or name in {"/", "//", "/SYM64/"}:
            continue
        if len(member) < 32 or member[:4] != b"\xcf\xfa\xed\xfe":
            raise ValueError("Unexpected non-Mach-O object in the ORT device archive")
        _, cpu, subtype, filetype, count, command_bytes, _, _ = struct.unpack_from("<8I", member)
        if (cpu, subtype & 0xFFFFFF, filetype) != (0x100000C, 0, 1) or 32 + command_bytes > len(member):
            raise ValueError("The ORT archive contains a non-arm64 relocatable object")
        at, minimum = 32, None
        for _ in range(count):
            if at + 8 > 32 + command_bytes:
                raise ValueError("Truncated ORT Mach-O load command")
            command, size = struct.unpack_from("<II", member, at)
            if size < 8 or at + size > 32 + command_bytes:
                raise ValueError("Invalid ORT Mach-O load command")
            if command == 0x32:
                if size < 24:
                    raise ValueError("Truncated ORT build-version command")
                target, minimum = struct.unpack_from("<II", member, at + 8)
                if target != 2:
                    raise ValueError("The ORT archive must target iOS devices")
            elif command == 0x25:
                if size < 16:
                    raise ValueError("Truncated ORT deployment command")
                minimum = struct.unpack_from("<I", member, at + 8)[0]
            at += size
        if at != 32 + command_bytes or minimum is None or not 0 < minimum <= (15 << 16) | (5 << 8):
            raise ValueError("The ORT archive does not preserve the iOS 15.5 deployment floor")
        maximum = max(maximum, minimum)
        objects += 1
    if not objects or cursor != len(data):
        raise ValueError("The ORT archive has no complete device objects")
    return {"objects": objects, "architecture": "arm64", "platform": "iOS",
            "maximum_deployment_version": maximum, "static_archive_sha256": sha256(path)}


def verify_cache(cache: Path, identity: dict) -> tuple[Path, dict]:
    output = cache / cache_key(identity)
    artifact = output / "artifact"
    if output.is_symlink() or artifact.is_symlink():
        raise ValueError("Unexpected linked ONNX Runtime cache")
    receipt = json.loads((output / "build-receipt.json").read_text())
    validate_receipt_contract(receipt, identity)
    if receipt.get("files") != tree_hashes(artifact):
        raise ValueError("The cached ONNX Runtime input/output hashes changed")
    if receipt.get("contract") != static_contract(artifact / "onnxruntime.framework/onnxruntime"):
        raise ValueError("The cached ONNX Runtime device archive changed")
    return artifact, receipt


def prepare(root: Path, downloads: Path, sherpa_lock: dict, env: dict) -> tuple[Path, dict]:
    if platform.system() != "Darwin" or sys.version_info < (3, 10):
        raise ValueError("The full iOS ONNX Runtime source build requires macOS/Xcode and Python3.10+")
    profile = load_profile(root, sherpa_lock)
    identity = runtime_identity(root, profile, toolchain_identity())
    key = cache_key(identity)
    cache = root / "build/ios-onnxruntime-native"
    cache.mkdir(parents=True, exist_ok=True)
    import fcntl

    with (cache / ".lock").open("a") as lease:
        fcntl.flock(lease, fcntl.LOCK_EX)
        output = cache / key
        receipt_path = output / "build-receipt.json"
        if receipt_path.is_file():
            return verify_cache(cache, identity)
        with tempfile.TemporaryDirectory(prefix=".build-", dir=cache) as temporary:
            work = Path(temporary)
            source = work / "source"
            archive = download(profile["source"], downloads, max_download=512 * 1024**2)
            extract_archive(archive, source, include=build_source_file, max_extract=1024 * 1024**2)
            if (source / "VERSION_NUMBER").read_text().strip() != profile["version"]:
                raise ValueError("The pinned ONNX Runtime source version changed")
            input_hashes = localize_dependencies(source, profile, work / "inputs", downloads)
            python_dir = work / "python"
            extract_python_dependency(download(profile["python_dependency"], downloads), python_dir)
            build_env = dict(env, PYTHONPATH=str(python_dir), PYTHONNOUSERSITE="1")
            native = work / "native"
            config = root / profile["operator_config"]["path"]
            run(build_command(source, native, config), env=build_env)
            settings = validate_cmake_cache(native / "Release/CMakeCache.txt")
            original_types = source / "onnxruntime/core/providers/op_kernel_type_control_overrides.inc"
            reduced_types = native / "Release/op_reduction.generated/onnxruntime/core/providers/op_kernel_type_control_overrides.inc"
            if original_types.read_bytes() != reduced_types.read_bytes():
                raise ValueError("The ORT operator profile must preserve every tensor type")
            framework = native / "Release/Release-iphoneos/static_framework/onnxruntime.framework"
            contract = static_contract(framework / "onnxruntime")
            archive = framework / "onnxruntime"
            public_symbols = run(["xcrun", "nm", "-gU", archive], capture=True)
            required_api = ("_OrtGetApiBase", "_OrtSessionOptionsAppendExecutionProvider_CPU",
                            "_OrtSessionOptionsAppendExecutionProvider_CoreML")
            missing_api = [symbol for symbol in required_api if symbol not in public_symbols]
            if missing_api:
                raise ValueError(f"The ORT static framework lost required public C APIs: {missing_api}")
            all_defined_symbols = run(["xcrun", "nm", "-U", archive], capture=True)
            if "XnnpackProviderFactoryCreator" not in all_defined_symbols:
                raise ValueError("The ORT static framework lost XnnpackProviderFactoryCreator")
            staged = work / "result/artifact"
            shutil.copytree(framework, staged / "onnxruntime.framework")
            notices = staged / "Notices"
            notices.mkdir()
            shutil.copyfile(source / "LICENSE", notices / "onnxruntime-LICENSE")
            shutil.copyfile(source / "ThirdPartyNotices.txt", notices / "onnxruntime-ThirdPartyNotices.txt")
            for folder in sorted((native / "Release/_deps").glob("*-src")):
                for notice in folder.iterdir():
                    if notice.is_file() and notice.name.upper().startswith(("LICENSE", "COPYING", "NOTICE")):
                        shutil.copyfile(notice, notices / (folder.name.removesuffix("-src") + "-" + notice.name))
            receipt = {"schema_version": 1, "identity": identity, "providers": PROVIDERS,
                       "settings": settings, "contract": contract, "dependency_archives": input_hashes,
                       "tensor_type_overrides_unchanged": True, "files": tree_hashes(staged),
                       "runtime_qualification": "not-performed-by-this-build"}
            (staged.parent / "build-receipt.json").write_text(json.dumps(receipt, indent=2) + "\n")
            if output.exists():
                shutil.rmtree(output)
            shutil.move(str(staged.parent), output)
        return output / "artifact", receipt


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, default=Path(__file__).resolve().parents[2])
    action = parser.add_mutually_exclusive_group(required=True)
    action.add_argument("--cache-key", action="store_true")
    action.add_argument("--verify-cache", action="store_true")
    args = parser.parse_args()
    root = args.root.resolve()
    sherpa_lock = json.loads((root / "scripts/apple/sherpa-ios.lock.json").read_text())
    profile = load_profile(root, sherpa_lock)
    identity = runtime_identity(root, profile, toolchain_identity())
    if args.cache_key:
        print(cache_key(identity))
    else:
        verify_cache(root / "build/ios-onnxruntime-native", identity)
        print("verified: completed iOS ONNX Runtime cache matches its source and device contract")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
