#!/usr/bin/env python3
"""Compare full/profiled registry lookup using exact native metadata fixtures.

This executes the real, pinned registry source on Linux with both pointer lists.
Fixtures represent codec metadata, not codec implementations. The proof covers
iteration, name/ID lookup, priority, and missing inputs; it is not a playback or
encoder execution test and does not claim an iOS source build.
"""
from __future__ import annotations

import argparse
import ctypes
import json
from pathlib import Path
import platform
import subprocess
import tempfile
import zipfile

if __package__:
    from . import build_ffmpeg_codec_registry as build
else:
    import build_ffmpeg_codec_registry as build


def run(arguments: list) -> str:
    result = subprocess.run(list(map(str, arguments)), check=True, capture_output=True, text=True)
    return result.stdout.strip() or result.stderr.strip()


def extract_headers(archive: Path, name: str, lock: dict, target: Path) -> Path:
    spec = lock["artifacts"][name]
    build.require(build.digest(build.read_file(archive, 256 * 1024**2)) == spec["sha256"],
                  f"The qualification {name} archive differs from its reviewed pin")
    framework = target / name
    headers = framework / "Headers"
    headers.mkdir(parents=True)
    prefix = str(Path(spec["device_path"]).parent) + "/Headers/"
    with zipfile.ZipFile(archive) as bundle:
        binary = bundle.getinfo(spec["device_path"])
        build.require(binary.file_size < 128 * 1024**2, "Oversized qualification device archive")
        build.require(build.digest(bundle.read(binary)) == spec["device_sha256"], "Device archive changed")
        seen = set()
        for member in bundle.infolist():
            if not member.filename.startswith(prefix) or member.is_dir():
                continue
            filename = member.filename.removeprefix(prefix)
            build.require(filename and "/" not in filename and "\\" not in filename
                          and filename not in {".", ".."} and filename not in seen,
                          "Unexpected qualification header path")
            build.require(member.file_size <= 2 * 1024**2, "Oversized qualification header")
            seen.add(filename)
            (headers / filename).write_bytes(bundle.read(member))
    build.require(build.header_manifest(headers) == lock["headers"][name.lower()],
                  "Qualification public/configuration header manifest changed")
    return framework


def fixture_source(records: list[dict]) -> str:
    def string(value):
        return "NULL" if value is None else json.dumps(value)

    result = '#include "libavcodec/codec_internal.h"\n'
    for row in records:
        result += ("const FFCodec " + row["symbol"].removeprefix("_") + " = {.p = {.name = "
                   + string(row["name"]) + ", .long_name = " + string(row["long_name"])
                   + ", .id = " + str(row["codec_id"]) + ", .type = " + str(row["media_type"])
                   + ", .capabilities = " + str(row["capabilities"]) + "}, .is_decoder = "
                   + str(int(row["is_decoder"])) + ", .cb_type = " + str(row["callback_type"]) + "};\n")
    return result


def qualify(root: Path, codec: Path, util: Path, cc: str) -> dict:
    build.require(platform.system() == "Linux", "The metadata-fixture lookup proof runs on Linux")
    lock = build.load_lock(root)
    records = lock["registry"]["records"]
    keep_ids = set(lock["profile"]["retained_encoder_ids"].values())
    kept = [row for row in records if row["is_decoder"] or row["codec_id"] in keep_ids]
    with tempfile.TemporaryDirectory(prefix="pleazyng-codec-lookup-") as directory:
        work = Path(directory)
        frameworks = {name: extract_headers(path, name, lock, work / "frameworks")
                      for name, path in (("Libavcodec", codec), ("Libavutil", util))}
        includes = {mode: build.stage_sources(root, frameworks, lock, work / mode, full=mode == "full")
                    for mode in ("full", "candidate")}
        (work / "fixture.c").write_text(fixture_source(records))
        common = [cc, "-std=c11", "-O3", "-fPIC", "-DHAVE_AV_CONFIG_H"]
        full_include = includes["full"]
        run([*common, "-I" + str(full_include), "-I" + str(full_include / "libavcodec"),
             "-c", work / "fixture.c", "-o", work / "fixture.o"])
        libraries, maps = {}, {}
        for mode, include in includes.items():
            obj = work / mode / "allcodecs.o"
            run([*common, "-I" + str(include), "-I" + str(include / "libavcodec"),
                 "-c", include / "libavcodec/allcodecs.c", "-o", obj])
            expected_symbols = ([row["symbol"] for row in records] if mode == "full"
                                else lock["registry"]["retained_symbols"])
            undefined = {"_" + line.split()[-1] for line in run(["nm", "--undefined-only", obj]).splitlines()}
            build.require(undefined == set(expected_symbols) | {"_strcmp"}, "Host registry references changed")
            defined = {"_" + line.split()[-1] for line in run(["nm", "--defined-only", obj]).splitlines()
                       if len(line.split()) == 3 and line.split()[1] == "T"}
            build.require(defined == set(lock["registry"]["public_symbols"]), "Host registry APIs changed")
            path = work / mode / "lookup.so"
            run([cc, "-shared", "-Wl,-Bsymbolic", obj, work / "fixture.o", "-o", path])
            lib = ctypes.CDLL(str(path))
            libraries[mode] = lib
            maps[mode] = {ctypes.addressof(ctypes.c_ubyte.in_dll(lib, row["symbol"].removeprefix("_"))):
                          row["symbol"] for row in records}
            for name in ("avcodec_find_decoder", "avcodec_find_encoder",
                         "avcodec_find_decoder_by_name", "avcodec_find_encoder_by_name"):
                function = getattr(lib, name)
                function.restype = ctypes.c_void_p
                function.argtypes = [ctypes.c_char_p if name.endswith("_by_name") else ctypes.c_int]
            lib.av_codec_iterate.restype = ctypes.c_void_p
            lib.av_codec_iterate.argtypes = [ctypes.POINTER(ctypes.c_void_p)]
            opaque, actual = ctypes.c_void_p(), []
            while value := lib.av_codec_iterate(ctypes.byref(opaque)):
                actual.append(maps[mode][value])
            build.require(actual == expected_symbols, "Host registry changed retained iteration order")
            old = opaque.value
            for _ in range(4):
                build.require(lib.av_codec_iterate(ctypes.byref(opaque)) is None and opaque.value == old,
                              "Host registry changed end-of-iteration behavior")
        queries = 0
        for role in ("decoder", "encoder"):
            for row in records:
                if row["is_decoder"] != (role == "decoder"):
                    continue
                answers = {mode: maps[mode].get(getattr(lib, "avcodec_find_" + role + "_by_name")(
                    row["name"].encode())) for mode, lib in libraries.items()}
                required = row["is_decoder"] or row["codec_id"] in keep_ids
                build.require(answers["candidate"] == (answers["full"] if required else None),
                              "Host registry changed a retained name lookup")
                queries += 1
            for identifier in sorted({row["codec_id"] for row in records} | {-2147483648, -1, 0, 2147483647}):
                answers = {mode: maps[mode].get(getattr(lib, "avcodec_find_" + role)(identifier))
                           for mode, lib in libraries.items()}
                required = role == "decoder" or identifier in keep_ids
                build.require(answers["candidate"] == (answers["full"] if required else None),
                              "Host registry changed a retained default codec/ID priority")
                queries += 1
            for name in (None, b"", b"__pleazyng_missing_codec__"):
                build.require(all(getattr(lib, "avcodec_find_" + role + "_by_name")(name) is None
                                  for lib in libraries.values()), "Unknown codec name handling changed")
                queries += 1
    return {"schema_version": 1, "scope": "Linux source-level registry lookup with native metadata fixtures; no codec execution or iOS source-build claim",
            "lock_sha256": build.digest(build.read_file(root / build.LOCK)), "sources": lock["sources"],
            "headers": {name: build.digest(json.dumps(values, sort_keys=True).encode())
                        for name, values in lock["headers"].items()},
            "original_count": len(records), "retained_count": len(kept), "paired_name_id_queries": queries,
            "all_decoder_entries_order_and_priority_preserved": True,
            "all_retained_encoder_entries_order_and_priority_preserved": True,
            "null_unknown_and_iteration_end_behavior_preserved": True,
            "compiler": run([cc, "--version"]).splitlines()[0],
            "harness_sha256": build.digest(Path(__file__).read_bytes()),
            "builder_sha256": build.digest(Path(build.__file__).read_bytes())}


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source-root", type=Path, default=build.ROOT)
    parser.add_argument("--codec-archive", type=Path, required=True)
    parser.add_argument("--util-archive", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--cc", default="cc")
    args = parser.parse_args()
    result = qualify(args.source_root.resolve(), args.codec_archive, args.util_archive, args.cc)
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(result, indent=2) + "\n")
    print(f"verified: {result['paired_name_id_queries']} paired registry name/ID queries and ordered iteration")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
