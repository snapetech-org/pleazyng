#!/usr/bin/env python3
"""Build the iOS Sherpa slice used by Pleazyng, retaining the complete C ABI.

The pinned app profile retains Moonshine, VAD, CoreML, CPU and their supporting
APIs. Unused upstream entry points retain ABI-compatible unsupported stubs for
Dart's eager lookups. Source checks reject new consumers before they can reach
those stubs. Simulator slices and the pub cache remain unchanged.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import platform
import re
import shutil
import stat
import struct
import subprocess
import sys
import tarfile
import tempfile
import time
from urllib.error import HTTPError, URLError
from urllib.parse import unquote, urljoin, urlparse
from urllib.request import urlopen
import zipfile
import zlib

if __package__:
    from .optimize_ios_bundle import _verify_info_plist_seal, symbol_inventory
else:
    from optimize_ios_bundle import _verify_info_plist_seal, symbol_inventory


ROOT = Path(__file__).resolve().parents[2]
LOCK = Path(__file__).with_name("sherpa-ios.lock.json")
XCFRAMEWORK = Path("ios/sherpa_onnx_ios/SherpaOnnxC.xcframework")
DEVICE = XCFRAMEWORK / "ios-arm64/SherpaOnnxC.framework"
SIMULATOR = XCFRAMEWORK / "ios-arm64_x86_64-simulator/SherpaOnnxC.framework"
HEADER = Path("Headers/sherpa-onnx/c-api/c-api.h")
INSTALL_NAME = "@rpath/SherpaOnnxC.framework/SherpaOnnxC"
MAX_DOWNLOAD = 128 * 1024**2
MAX_EXTRACT = 512 * 1024**2


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def run(arguments, *, env=None, capture=False):
    result = subprocess.run(list(map(str, arguments)), check=True, env=env,
                            stdout=subprocess.PIPE if capture else None, text=capture)
    return result.stdout.strip() if capture else None


def package_root(root: Path, name: str) -> Path | None:
    config_path = root / ".dart_tool/package_config.json"
    if not config_path.is_file():
        return None
    entries = [entry for entry in json.loads(config_path.read_text())["packages"] if entry["name"] == name]
    if not entries:
        return None
    if len(entries) != 1:
        raise ValueError(f"Duplicate resolved package: {name}")
    uri = urlparse(urljoin(config_path.as_uri(), entries[0]["rootUri"]))
    if uri.scheme != "file" or uri.netloc:
        raise ValueError(f"Expected a local resolved package: {name}")
    return Path(unquote(uri.path)).resolve(strict=True)


def validate_consumer(root: Path, lock: dict | None = None, *, additional_folders=()) -> dict:
    """Require review when app code can request a new model, provider or API.

    Pin the complete consumer, including its model download configuration. A
    class-name allowlist alone would miss a new backend passed through the same
    OfflineRecognizer API. New imports, exports and direct C-API references are
    rejected too; no executable app path may silently reach an unused API stub.
    """
    lock = lock or json.loads(LOCK.read_text())
    expected = lock["app_profile"]["consumer_files"]
    actual = {}
    marker = re.compile(r"package:sherpa_onnx(?:_|/)|sherpa-onnx/c-api|\bSherpa(?:Onnx|Offline)[A-Z]")
    extensions = {".dart", ".swift", ".m", ".mm", ".c", ".cc", ".cpp", ".h", ".hpp"}
    generated = {
        "Pods", ".git", ".symlinks", ".dart_tool", ".build", ".cxx",
        "build", "ephemeral", "test", "tests",
    }
    for folder in ("lib", "packages", "ios", "native", *additional_folders):
        for directory, children, files in os.walk(root / folder):
            children[:] = [name for name in children if name not in generated]
            for name in files:
                path = Path(directory) / name
                if path.suffix not in extensions or name.startswith("GeneratedPluginRegistrant."):
                    continue
                # A macOS resource fork can share the source file extension.
                # Only skip AppleDouble metadata, never malformed source text.
                if name.startswith("._"):
                    with path.open("rb") as stream:
                        if stream.read(4) == bytes.fromhex("00051607"):
                            continue
                text = path.read_text(encoding="utf-8")
                if marker.search(text):
                    actual[path.relative_to(root).as_posix()] = sha256(path)
    if not expected or actual != expected:
        changed = sorted(path for path in actual.keys() | expected.keys()
                         if actual.get(path) != expected.get(path))
        raise ValueError("Sherpa app consumer/model configuration changed; review the Moonshine/VAD "
                         f"profile before updating its source pins: {', '.join(changed)}")
    return actual


def profile_identity(root: Path, lock: dict) -> dict:
    profile = lock["app_profile"]
    patch = root / profile["patch"]["path"]
    if not patch.is_file() or sha256(patch) != profile["patch"]["sha256"]:
        raise ValueError("Sherpa app profile patch differs from its reviewed SHA256 pin")
    return {"name": profile["name"], "patch_sha256": sha256(patch),
            "consumer_files": validate_consumer(root, lock),
            "dart_lib_sha256": profile["dart_lib_sha256"]}


def validate_dart_package(dart_package: Path, lock: dict) -> None:
    digest = hashlib.sha256(json.dumps(tree_hashes(dart_package / "lib"), sort_keys=True).encode()).hexdigest()
    if digest != lock["app_profile"]["dart_lib_sha256"]:
        raise ValueError("Sherpa Dart wrappers changed; review their API usage before using the iOS app profile")


def apply_app_profile(source: Path, lock: dict, *, root: Path = ROOT) -> dict:
    """Apply a fixed reviewed patch; never infer stubs from new upstream source."""
    profile = lock["app_profile"]
    patch = root / profile["patch"]["path"]
    if sha256(patch) != profile["patch"]["sha256"]:
        raise ValueError("Sherpa app profile patch differs from its reviewed SHA256 pin")
    for path, expected in profile["patched_sources"].items():
        if sha256(source / path) != expected["before_sha256"]:
            raise ValueError(f"Sherpa source changed before the app profile patch: {path}")
    for path, expected in profile["preserved_sources"].items():
        if sha256(source / path) != expected:
            raise ValueError(f"Sherpa app profile's preserved model/provider/header source changed: {path}")
    run(["patch", "-f", "-F", "0", "-p1", "-d", source, "-i", patch])
    for path, expected in profile["patched_sources"].items():
        if sha256(source / path) != expected["after_sha256"]:
            raise ValueError(f"Sherpa source differs from the reviewed app profile result: {path}")
    for path, expected in profile["preserved_sources"].items():
        if sha256(source / path) != expected:
            raise ValueError(f"Sherpa app profile changed a preserved model/provider/header source: {path}")
    return profile


def validate_upstream(plugin: Path, lock: dict) -> dict:
    text = (plugin / "pubspec.yaml").read_text()
    version = re.search(r"(?m)^version:\s*['\"]?([^'\"\s]+)", text)
    if not version or version[1] != lock["version"]:
        raise ValueError("Sherpa iOS package version changed; review the pinned size build")
    pins = lock["upstream_plugin"]
    archive_sha = pins.get("pub_archive_sha256")
    if not isinstance(archive_sha, str) or not re.fullmatch(r"[0-9a-f]{64}", archive_sha):
        raise ValueError("Sherpa iOS package has no valid pinned pub archive SHA256")
    expected_tree = pins.get("package_tree_sha256")
    if not isinstance(expected_tree, str) or not re.fullmatch(r"[0-9a-f]{64}", expected_tree):
        raise ValueError("Sherpa iOS package tree has no valid reviewed SHA256 pin")
    manifest = tree_hashes(plugin)
    if package_tree_fingerprint_manifest(manifest, archive_sha) != expected_tree:
        # The old Podfile helper patched this one exact line into the mutable
        # pub cache. Accept that known compatibility state only after removing
        # the line in memory and matching the clean archive's full file tree.
        podspec_relative = "ios/sherpa_onnx_ios.podspec"
        source_line = ("  s.source_files = 'sherpa_onnx_ios/Sources/sherpa_onnx_ios/"
                       "SherpaOnnxIosPlugin.swift'\n").encode()
        podspec = plugin / podspec_relative
        contents = podspec.read_bytes()
        if contents.count(source_line) != 1:
            raise ValueError("Sherpa iOS package tree differs from the reviewed upstream package")
        normalized = dict(manifest)
        normalized[podspec_relative] = hashlib.sha256(contents.replace(source_line, b"", 1)).hexdigest()
        if package_tree_fingerprint_manifest(normalized, archive_sha) != expected_tree:
            raise ValueError("Sherpa iOS package tree differs from the reviewed upstream package")
    for relative, expected in ((DEVICE / "SherpaOnnxC", pins["device_binary_sha256"]),
                               (DEVICE / HEADER, pins["c_api_header_sha256"])):
        if sha256(plugin / relative) != expected:
            raise ValueError(f"Sherpa upstream binary/header differs from the reviewed package: {relative}")
    anchor = plugin / "ios/sherpa_onnx_ios/Sources/sherpa_onnx_ios/SherpaOnnxIosPlugin.swift"
    if anchor.read_text().strip() != "import Foundation":
        raise ValueError("Sherpa's CocoaPods source anchor changed")
    return manifest


def download(spec: dict, cache: Path, *, max_download: int | None = None) -> Path:
    expected = spec["sha256"]
    if not re.fullmatch(r"[0-9a-f]{64}", expected) or not spec["url"].startswith("https://"):
        raise ValueError("Native inputs require HTTPS and an exact SHA256 pin")
    cache.mkdir(parents=True, exist_ok=True)
    target = cache / expected
    if target.is_symlink():
        raise ValueError("Refusing a linked native download cache")
    if target.is_file() and sha256(target) == expected:
        return target
    descriptor, name = tempfile.mkstemp(prefix=".download-", dir=cache)
    os.close(descriptor)
    temporary = Path(name)
    try:
        for attempt in range(4):
            try:
                with urlopen(spec["url"], timeout=60) as source, temporary.open("wb") as output:
                    total = 0
                    while chunk := source.read(1024 * 1024):
                        total += len(chunk)
                        if total > (MAX_DOWNLOAD if max_download is None else max_download):
                            raise ValueError("Native source download exceeded its size bound")
                        output.write(chunk)
                break
            except (URLError, TimeoutError, ConnectionError) as error:
                if isinstance(error, HTTPError) and error.code not in (408, 429, 500, 502, 503, 504):
                    raise
                if attempt == 3:
                    raise
                print(f"Transient native download failure for {expected[:12]}, retry {attempt + 1}/3", flush=True)
                time.sleep(2 ** (attempt + 1))
        if sha256(temporary) != expected:
            raise ValueError(f"Native download failed its SHA256 pin: {spec['url']}")
        temporary.replace(target)
    finally:
        temporary.unlink(missing_ok=True)
    return target


def extract_archive(archive: Path, destination: Path, *, include=None, max_extract: int | None = None) -> None:
    """Extract regular build inputs from one archive root; never create links."""
    destination.mkdir(parents=True)
    total = 0
    top = None

    def output_path(name, length):
        nonlocal total, top
        path = PurePosixPath(name)
        if path.is_absolute() or ".." in path.parts or "\\" in name or not path.parts:
            raise ValueError("Unsafe native source archive path")
        if top is not None and path.parts[0] != top:
            raise ValueError("Native source archive must have exactly one root")
        top = path.parts[0]
        total += length
        if length < 0 or total > (MAX_EXTRACT if max_extract is None else max_extract):
            raise ValueError("Native source extraction exceeded its size bound")
        if include is not None and not include(PurePosixPath(*path.parts[1:])):
            return None
        return destination.joinpath(*path.parts[1:])

    if zipfile.is_zipfile(archive):
        with zipfile.ZipFile(archive) as source:
            for member in source.infolist():
                target = output_path(member.filename, member.file_size)
                if target is None or member.is_dir():
                    continue
                if stat.S_ISLNK(member.external_attr >> 16):
                    continue
                target.parent.mkdir(parents=True, exist_ok=True)
                with source.open(member) as incoming, target.open("wb") as outgoing:
                    shutil.copyfileobj(incoming, outgoing)
    else:
        with tarfile.open(archive) as source:
            for member in source:
                target = output_path(member.name, member.size)
                # Upstream examples contain symlinks, but the native CMake graph
                # needs regular files only. Do not materialize example links.
                if target is None or not member.isfile():
                    continue
                target.parent.mkdir(parents=True, exist_ok=True)
                with source.extractfile(member) as incoming, target.open("wb") as outgoing:
                    shutil.copyfileobj(incoming, outgoing)


def binary_contract(path: Path) -> dict:
    data = path.read_bytes()
    if len(data) < 32 or data[:4] != b"\xcf\xfa\xed\xfe":
        raise ValueError("Expected a thin arm64 iOS Mach-O dylib")
    _, cpu, subtype, filetype, count, command_bytes, _, _ = struct.unpack_from("<8I", data)
    if (cpu, subtype & 0xFFFFFF, filetype) != (0x100000C, 0, 6) or 32 + command_bytes > len(data):
        raise ValueError("Sherpa slice is not an arm64 iOS dylib")
    dependencies, identity, minimum, cursor = set(), None, None, 32
    for _ in range(count):
        if cursor + 8 > 32 + command_bytes:
            raise ValueError("Truncated Mach-O load command")
        command, length = struct.unpack_from("<II", data, cursor)
        if length < 8 or cursor + length > 32 + command_bytes:
            raise ValueError("Invalid Mach-O load command")
        if command in (0xC, 0xD, 0x80000018, 0x8000001F):
            if length < 24:
                raise ValueError("Truncated dylib load command")
            offset = struct.unpack_from("<I", data, cursor + 8)[0]
            if offset < 24 or offset >= length:
                raise ValueError("Invalid dylib name offset")
            name = data[cursor + offset:cursor + length].split(b"\0", 1)[0].decode("utf-8")
            if command == 0xD:
                identity = name
            else:
                dependencies.add(name)
        elif command == 0x32:
            if length < 24 or struct.unpack_from("<I", data, cursor + 8)[0] != 2:
                raise ValueError("Sherpa must target an iOS device")
            minimum = struct.unpack_from("<I", data, cursor + 12)[0]
        elif command == 0x25:
            if length < 16:
                raise ValueError("Truncated iOS deployment command")
            minimum = struct.unpack_from("<I", data, cursor + 8)[0]
        cursor += length
    if identity != INSTALL_NAME or minimum is None or minimum > (13 << 16):
        raise ValueError(
            "Sherpa install name or iOS deployment floor changed: "
            f"install_name={identity!r}, minimum_ios={minimum!r}, expected_at_most=13.0"
        )
    if any(not name.startswith(("/usr/lib/", "/System/Library/Frameworks/")) for name in dependencies):
        raise ValueError("Sherpa acquired a non-system dynamic dependency")
    if not any("/CoreML.framework/" in name for name in dependencies):
        raise ValueError("Sherpa lost its CoreML framework linkage")
    inventory = symbol_inventory(path)
    exports = {record[1].decode("ascii") for record in inventory["externals"]
               if record[1].startswith(b"_Sherpa") and record[2] & 0xE == 0xE}
    if not exports:
        raise ValueError("Sherpa C API exports are missing")
    return {"exports": sorted(exports), "dependencies": sorted(dependencies), "minimum_ios": minimum}


def verify_replacement(original: Path, replacement: Path, bindings: Path) -> dict:
    before, after = binary_contract(original), binary_contract(replacement)
    if before["exports"] != after["exports"]:
        raise ValueError("Narrow Sherpa build changed the exported C ABI")
    required = set(re.findall(r"['\"](Sherpa\w+)['\"]", bindings.read_text()))
    if not required or not {"_" + name for name in required}.issubset(after["exports"]):
        raise ValueError("Narrow Sherpa build is missing an eager Dart FFI symbol")
    return {"exported_c_api_count": len(after["exports"]), "dart_binding_count": len(required),
            "dependencies": after["dependencies"], "minimum_ios": after["minimum_ios"]}


def payload_fingerprint(path: Path) -> str:
    """Fingerprint runtime sections/ABI while allowing stripping and re-signing.

    The existing bundle optimizer must preserve external symbol records, UUIDs
    and export tries. Code signing and local-symbol stripping can change the
    Mach-O header's link-edit offsets; neither may change runtime section data.
    """
    contract = binary_contract(path)
    inventory = symbol_inventory(path)
    data = path.read_bytes()
    count, command_bytes = struct.unpack_from("<II", data, 16)
    cursor, sections = 32, []
    for _ in range(count):
        command, length = struct.unpack_from("<II", data, cursor)
        if command == 0x19:  # LC_SEGMENT_64
            if length < 72:
                raise ValueError("Truncated native segment command")
            section_count = struct.unpack_from("<I", data, cursor + 64)[0]
            if 72 + section_count * 80 > length:
                raise ValueError("Truncated native section table")
            for index in range(section_count):
                fields = struct.unpack_from("<16s16sQQIIIIIIII", data, cursor + 72 + index * 80)
                name, segment, address, size, offset, alignment, reloc_offset, reloc_count, flags, r1, r2, r3 = fields
                zero_fill = flags & 0xFF in (1, 0xC, 0x12)
                if not zero_fill and offset + size > len(data):
                    raise ValueError("Native section bytes exceed their binary")
                payload = None if zero_fill else hashlib.sha256(data[offset:offset + size]).hexdigest()
                sections.append([name.hex(), segment.hex(), address, size, alignment, flags, r1, r2, r3, payload])
        cursor += length
    if cursor != 32 + command_bytes or not sections:
        raise ValueError("Native framework has no complete runtime section table")
    payload = {"contract": contract, "sections": sections,
               "exports": sorted([list(arch), digest.hex()] for arch, digest in inventory["exports"]),
               "uuids": sorted([list(arch), uuid.hex()] for arch, uuid in inventory["uuids"]),
               "externals": sorted([list(record[0]), record[1].hex(), *record[2:]] for record in inventory["externals"])}
    return hashlib.sha256(json.dumps(payload, sort_keys=True).encode()).hexdigest()


def tree_hashes(root: Path) -> dict:
    result = {}
    for path in sorted(root.rglob("*")):
        mode = path.lstat().st_mode
        if stat.S_ISLNK(mode):
            raise ValueError(f"Unexpected linked native build output: {path}")
        if stat.S_ISDIR(mode):
            continue
        if not stat.S_ISREG(mode):
            raise ValueError(f"Unexpected non-regular native tree entry: {path}")
        result[path.relative_to(root).as_posix()] = sha256(path)
    return result


def package_tree_fingerprint(root: Path, archive_sha256: str) -> str:
    return package_tree_fingerprint_manifest(tree_hashes(root), archive_sha256)


def package_tree_fingerprint_manifest(manifest: dict, archive_sha256: str) -> str:
    """Bind the extracted file manifest to the package archive named by pubspec.lock."""
    value = {"pub_archive_sha256": archive_sha256, "files": manifest}
    encoded = json.dumps(value, sort_keys=True, separators=(",", ":"))
    return hashlib.sha256(encoded.encode()).hexdigest()


def validate_pubspec_archive_pin(root: Path, lock: dict) -> None:
    lock_text = (root / "pubspec.lock").read_text()
    entry = re.search(r"(?ms)^  sherpa_onnx_ios:\n(.*?)(?=^  \S|\Z)", lock_text)
    pins = lock["upstream_plugin"]
    if entry is None:
        raise ValueError("pubspec.lock is missing the pinned sherpa_onnx_ios package")
    version = re.search(r'(?m)^    version: "([^\"]+)"$', entry[1])
    source = re.search(r"(?m)^    source: (\S+)$", entry[1])
    archive = re.search(r'(?m)^      sha256: "([0-9a-f]{64})"$', entry[1])
    if (version is None or version[1] != lock["version"] or source is None or source[1] != "hosted"
            or archive is None or archive[1] != pins.get("pub_archive_sha256")):
        raise ValueError("pubspec.lock Sherpa version/archive does not match its reviewed source pins")


def optimize_apple_bridge(source: Path) -> None:
    """Keep the DSP and inference settings independent of the C ABI wrapper."""
    with (source / "CMakeLists.txt").open("a") as cmake:
        cmake.write("""
# Pleazyng Apple speech bridge profile
target_compile_options(sherpa-onnx-c-api PRIVATE "$<$<CONFIG:Release>:-Oz>")
target_link_options(sherpa-onnx-c-api PRIVATE "$<$<CONFIG:Release>:-Wl,-dead_strip>")
""")


def cmake_command(source: Path, work: Path, dependencies: dict, lock: dict) -> list:
    return ["cmake", "-S", str(source), "-B", str(work),
            "-DCMAKE_TOOLCHAIN_FILE=" + str(source / "toolchains/ios.toolchain.cmake"),
            "-DPLATFORM=OS64", "-DENABLE_BITCODE=0", "-DENABLE_ARC=1", "-DENABLE_VISIBILITY=1",
            "-DDEPLOYMENT_TARGET=13.0", "-DCMAKE_OSX_DEPLOYMENT_TARGET=13.0",
            "-DCMAKE_BUILD_TYPE=Release",
            "-DFETCHCONTENT_FULLY_DISCONNECTED=ON",
            *[f"-D{name}={value}" for name, value in lock["cmake_options"].items()],
            *[f"-DFETCHCONTENT_SOURCE_DIR_{name.upper()}={path}" for name, path in dependencies.items()]]


def ort_builder():
    # Lazy import keeps the standalone runtime builder and these shared bounded
    # archive helpers usable without a module initialization cycle.
    if __package__:
        from . import build_onnxruntime_ios
    else:
        import build_onnxruntime_ios
    return build_onnxruntime_ios


def package_notices(framework: Path, sources: dict[str, Path], ort_slice: Path | None) -> Path:
    # A Resources directory makes codesign look for Resources/Info.plist.
    # iOS uses a flat framework with its Info.plist at the bundle root.
    notices = framework / "Notices"
    notices.mkdir()
    for name, folder in sources.items():
        for notice in folder.iterdir():
            if notice.is_file() and notice.name.upper().startswith(("LICENSE", "COPYING", "NOTICE")):
                shutil.copyfile(notice, notices / (name + "-" + notice.name))
    if ort_slice is not None:
        for notice in (ort_slice / "Notices").iterdir():
            shutil.copyfile(notice, notices / notice.name)
    run(["codesign", "--force", "--sign", "-", framework])
    run(["codesign", "--verify", "--strict", framework])
    _verify_info_plist_seal(framework)
    return notices


def build_plugin(original: Path, dart_package: Path, work: Path, downloads: Path, lock: dict,
                 *, root: Path = ROOT) -> tuple[Path, dict]:
    source = work / "source"
    extract_archive(download(lock["source"], downloads), source)
    if sha256(source / "sherpa-onnx/c-api/c-api.h") != lock["upstream_plugin"]["c_api_header_sha256"]:
        raise ValueError("Pinned Sherpa source and Flutter package disagree on C struct layouts")
    profile = apply_app_profile(source, lock, root=root)
    optimize_apple_bridge(source)
    dependencies = {}
    for spec in lock["dependencies"]:
        folder = work / "dependencies" / spec["name"]
        extract_archive(download(spec, downloads), folder)
        dependencies[spec["name"]] = folder
    allowed = {"HOME", "PATH", "USER", "LOGNAME", "SHELL", "TMPDIR", "LANG", "DEVELOPER_DIR",
               "HTTP_PROXY", "HTTPS_PROXY", "ALL_PROXY", "NO_PROXY", "http_proxy", "https_proxy",
               "all_proxy", "no_proxy", "SSL_CERT_FILE", "SSL_CERT_DIR", "CURL_CA_BUNDLE"}
    env = {key: value for key, value in os.environ.items() if key in allowed or key.startswith("LC_")}
    ort_receipt = None
    if "build_lock" in lock["onnxruntime"]:
        ort_slice, ort_receipt = ort_builder().prepare(root, downloads, lock, env)
    else:
        ort = work / "onnxruntime"
        extract_archive(download(lock["onnxruntime"], downloads), ort)
        ort_slice = ort / "ios-arm64"
    env.update(SHERPA_ONNXRUNTIME_LIB_DIR=str(ort_slice),
               SHERPA_ONNXRUNTIME_INCLUDE_DIR=str(ort_slice / "onnxruntime.framework/Headers"))
    native_build = work / "build"
    run(cmake_command(source, native_build, dependencies, lock), env=env)
    run(["cmake", "--build", native_build, "--target", "sherpa-onnx-c-api", "--parallel", "4"], env=env)
    dylib = native_build / "lib/libsherpa-onnx-c-api.dylib"
    plugin = work / "plugin"
    shutil.copytree(original, plugin, symlinks=True)
    # Pub cache files may be read-only; only make our staged copy writable.
    for path in plugin.rglob("*"):
        if path.is_symlink():
            raise ValueError("Unexpected link in the copied Sherpa plugin")
        path.chmod(path.stat().st_mode | 0o200)
    framework = plugin / DEVICE
    binary = framework / "SherpaOnnxC"
    shutil.rmtree(framework / "_CodeSignature", ignore_errors=True)
    run(["xcrun", "strip", "-x", "-o", binary, dylib])
    run(["xcrun", "install_name_tool", "-id", INSTALL_NAME, binary])
    bindings = dart_package / "lib/src/sherpa_onnx_bindings.dart"
    contract = verify_replacement(original / DEVICE / "SherpaOnnxC", binary, bindings)
    if tree_hashes(original / SIMULATOR) != tree_hashes(plugin / SIMULATOR):
        raise ValueError("The simulator framework must remain byte-for-byte unchanged")
    notices = package_notices(framework, {"sherpa-onnx": source, **dependencies},
                              ort_slice if ort_receipt is not None else None)
    podspec = plugin / "ios/sherpa_onnx_ios.podspec"
    text = podspec.read_text()
    anchor = "  s.source_files = 'sherpa_onnx_ios/Sources/sherpa_onnx_ios/SherpaOnnxIosPlugin.swift'"
    if anchor not in text:
        vendor = "  s.vendored_frameworks = 'sherpa_onnx_ios/SherpaOnnxC.xcframework'"
        if text.count(vendor) != 1 or re.search(r"(?m)^\s*s\.source_files\s*=", text):
            raise ValueError("Sherpa iOS Podspec changed; review its source anchor")
        podspec.write_text(text.replace(vendor, vendor + "\n" + anchor))
    before = (original / DEVICE / "SherpaOnnxC").read_bytes()
    after = binary.read_bytes()
    receipt = {"schema_version": 1, "source_commit": lock["source"]["commit"],
               "source_sha256": lock["source"]["sha256"], "onnxruntime": lock["onnxruntime"],
               "cmake_options": lock["cmake_options"], "contract": contract, "app_profile": profile,
               "original_device_binary_bytes": len(before), "device_binary_bytes": len(after),
               "original_binary_deflate6_bytes": len(zlib.compress(before, 6)) - 6,
               "binary_deflate6_bytes": len(zlib.compress(after, 6)) - 6,
               "device_payload_fingerprint": payload_fingerprint(binary),
               "additional_notice_bytes": sum(path.stat().st_size for path in notices.iterdir()),
               "runtime_qualification": "not-performed-by-this-build", "simulator": "unchanged-upstream"}
    if ort_receipt is not None:
        receipt["onnxruntime_build"] = ort_receipt
    return plugin, receipt


def prepare(root: Path) -> Path | None:
    original = package_root(root, "sherpa_onnx_ios")
    if original is None:
        # Preserve CodeQL's source-only CocoaPods checkout path.
        return None
    if platform.system() != "Darwin":
        raise ValueError("The iOS Sherpa device framework requires macOS and Xcode")
    lock = json.loads(LOCK.read_text())
    validate_pubspec_archive_pin(root, lock)
    profile = profile_identity(root, lock)
    upstream_files = validate_upstream(original, lock)
    dart_package = package_root(root, "sherpa_onnx")
    if dart_package is None:
        raise ValueError("The Sherpa Dart binding package must be resolved")
    validate_dart_package(dart_package, lock)
    for tool in ("cmake", "xcrun", "xcodebuild", "codesign", "patch"):
        if not shutil.which(tool):
            raise ValueError(f"Missing native Sherpa build tool: {tool}")
    identity = {"lock": sha256(LOCK), "builder": sha256(Path(__file__)), "app_profile": profile,
                "xcode": run(["xcodebuild", "-version"], capture=True),
                "sdk": run(["xcrun", "--sdk", "iphoneos", "--show-sdk-version"], capture=True),
                "cmake": run(["cmake", "--version"], capture=True),
                "upstream_files": upstream_files,
                "dart_bindings": sha256(dart_package / "lib/src/sherpa_onnx_bindings.dart")}
    if "build_lock" in lock["onnxruntime"]:
        identity["onnxruntime"] = ort_builder().profile_identity(root, lock)
        identity["python"] = list(sys.version_info[:3])
        identity["clang"] = run(["xcrun", "--sdk", "iphoneos", "clang", "--version"], capture=True)
    key = hashlib.sha256(json.dumps(identity, sort_keys=True).encode()).hexdigest()[:24]
    cache = root / "build/ios-sherpa-native"
    cache.mkdir(parents=True, exist_ok=True)
    import fcntl  # Only the macOS builder needs the POSIX cache lease.

    with (cache / ".lock").open("a") as lease:
        fcntl.flock(lease, fcntl.LOCK_EX)
        output = cache / key
        receipt_path = output / "build-receipt.json"
        if receipt_path.is_file():
            receipt = json.loads(receipt_path.read_text())
            if receipt.get("identity") == identity and receipt.get("files") == tree_hashes(output / "plugin"):
                if "build_lock" in lock["onnxruntime"]:
                    ort_builder().validate_prepared_receipt(root, lock, receipt)
                print("ready: cached iOS Sherpa framework passed its input/output hashes")
                return output / "plugin"
            raise ValueError(f"Cached Sherpa framework changed; remove this task output and rebuild: {output}")
        with tempfile.TemporaryDirectory(prefix=".sherpa-build-", dir=cache) as temporary:
            work = Path(temporary)
            plugin, receipt = build_plugin(original, dart_package, work, cache / "downloads", lock, root=root)
            publication = work / "publication"
            publication.mkdir()
            plugin.rename(publication / "plugin")
            receipt.update(identity=identity, files=tree_hashes(publication / "plugin"))
            (publication / "build-receipt.json").write_text(json.dumps(receipt, indent=2) + "\n")
            publication.rename(output)
        print(f"built: iOS Sherpa {receipt['original_device_binary_bytes']} -> {receipt['device_binary_bytes']} binary bytes")
        return output / "plugin"


def read_prepared_receipt(source_root: Path, *, ipa: Path | None = None) -> dict | None:
    """Read source-owned evidence, optionally associating it with an exported IPA."""
    root = source_root.resolve()
    source_lock = root / "scripts/apple/sherpa-ios.lock.json"
    if not source_lock.is_file():
        return None  # An immutable historical release predates this build path.
    cache = root / "build/ios-sherpa-native"
    path_file = cache / "plugin-path.txt"
    selected = Path(path_file.read_text().strip())
    if not selected.is_absolute() or selected.is_symlink():
        raise ValueError("Expected an absolute, regular prepared Sherpa plugin directory")
    plugin = selected.resolve(strict=True)
    relative = plugin.relative_to(cache.resolve(strict=True))
    if len(relative.parts) != 2 or relative.parts[1] != "plugin" or not re.fullmatch(r"[0-9a-f]{24}", relative.parts[0]):
        raise ValueError("Prepared Sherpa plugin escapes its keyed build cache")
    receipt = json.loads((plugin.parent / "build-receipt.json").read_text())
    identity = receipt["identity"]
    if identity.get("lock") != sha256(source_lock) or identity.get("builder") != sha256(root / "scripts/apple/build_sherpa_ios.py"):
        raise ValueError("Sherpa build receipt does not belong to the selected source")
    source_lock_data = json.loads(source_lock.read_text())
    if "app_profile" in source_lock_data and identity.get("app_profile") != profile_identity(root, source_lock_data):
        raise ValueError("Sherpa app profile receipt does not match the selected source/consumer")
    if "build_lock" in source_lock_data.get("onnxruntime", {}):
        if identity.get("onnxruntime") != ort_builder().profile_identity(root, source_lock_data):
            raise ValueError("Sherpa runtime receipt does not match the selected ONNX Runtime source/profile")
        ort_builder().validate_prepared_receipt(root, source_lock_data, receipt)
    expected_key = hashlib.sha256(json.dumps(identity, sort_keys=True).encode()).hexdigest()[:24]
    if relative.parts[0] != expected_key or receipt.get("files") != tree_hashes(plugin):
        raise ValueError("Sherpa build receipt input/output hashes do not match its selected plugin")
    fingerprint = payload_fingerprint(plugin / DEVICE / "SherpaOnnxC")
    if receipt.get("device_payload_fingerprint") != fingerprint:
        raise ValueError("Prepared Sherpa payload changed since its build receipt")
    result = dict(receipt)
    result["ipa_binary_correspondence_verified"] = False
    if ipa is not None:
        with zipfile.ZipFile(ipa) as archive:
            matches = [info for info in archive.infolist() if re.fullmatch(
                r"Payload/[^/]+\.app/Frameworks/SherpaOnnxC\.framework/SherpaOnnxC", info.filename)]
            if len(matches) != 1 or not 0 < matches[0].file_size <= MAX_DOWNLOAD:
                raise ValueError("Exported IPA must contain exactly one bounded Sherpa device binary")
            with tempfile.TemporaryDirectory(prefix="pleazyng-sherpa-receipt-") as temporary:
                binary = Path(temporary) / "SherpaOnnxC"
                with archive.open(matches[0]) as incoming, binary.open("wb") as outgoing:
                    shutil.copyfileobj(incoming, outgoing)
                if payload_fingerprint(binary) != fingerprint:
                    raise ValueError("Exported IPA does not contain the prepared Sherpa runtime payload")
            result.update(ipa_binary_correspondence_verified=True,
                          ipa_binary_bytes=matches[0].file_size,
                          ipa_binary_zip_bytes=matches[0].compress_size)
    return result


def check_build(root: Path) -> dict:
    """Recheck source and selected output even when Flutter skips pod install."""
    lock = json.loads((root / "scripts/apple/sherpa-ios.lock.json").read_text())
    profile_identity(root, lock)
    dart_package = package_root(root, "sherpa_onnx")
    if dart_package is None:
        raise ValueError("The Sherpa Dart wrapper package must be resolved before compiling iOS")
    validate_dart_package(dart_package, lock)
    receipt = read_prepared_receipt(root)
    if receipt is None:
        raise ValueError("The selected iOS Sherpa build receipt is missing; run pod install")
    return receipt


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, default=ROOT)
    action = parser.add_mutually_exclusive_group(required=True)
    action.add_argument("--path-file", type=Path)
    action.add_argument("--check-build", action="store_true")
    args = parser.parse_args()
    if args.check_build:
        check_build(args.root.resolve())
        print("verified: prepared iOS Sherpa runtime matches the current app consumer and Dart wrappers")
        return 0
    result = prepare(args.root.resolve())
    args.path_file.parent.mkdir(parents=True, exist_ok=True)
    args.path_file.write_text((str(result) if result else "") + "\n")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
