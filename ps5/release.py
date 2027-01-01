"""Build and validate the PS5 homebrew distribution and corresponding source."""
import argparse
import hashlib
import io
import json
from pathlib import Path, PurePosixPath
import re
import shutil
import stat
import subprocess
import tarfile
import zipfile
import sys

if __package__:
    from .prepare import HERE, ROOT, LOCK, PROJECT, REPORT_URL, TITLE, content_version, has_hdr10_scanout
    from .localization import compact_catalog
else:
    sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
    from ps5.prepare import HERE, ROOT, LOCK, PROJECT, REPORT_URL, TITLE, content_version, has_hdr10_scanout
    from ps5.localization import compact_catalog

IMAGE = f"pleazyng-ps5-{TITLE}.ffpfsc"
FOLDER = f"pleazyng-ps5-{TITLE}.zip"
SOURCE = "pleazyng-ps5-source.tar.gz"
PROVENANCE = "pleazyng-ps5-provenance.json"
FFMPEG = f"third_party/ffmpeg/ffmpeg-{LOCK['ffmpeg']}.tar.xz"
MOON_SOURCE = LOCK["streaming"]["moonlight"]["source"]
GPU_FILES = ("anvil.sb", "anvil.reflection", "anvil.sha256")
GPU_PATHS = {"assets/pleazyng/" + name for name in GPU_FILES}
GPU_MODEL_FILES = ("anvil-s.bin", "anvil-m.bin", "anvil-l.bin")
GPU_ASSET_PATHS = GPU_PATHS | {"assets/pleazyng/" + name for name in GPU_MODEL_FILES}
HDMI_TOOLS = ("check_hdmi_capture.py", "ps5_hdmi_capture.py", "test_ps5_hdmi_capture.py",
              "emulate_ps5_hdmi_video.py")
PS5_SOURCE_PATTERNS = (
    "hdmi/*.py", "hdmi/*.c", "hdmi/*.cpp", "hdmi/*.h", "hdmi/*.patch", "hdmi/*.md",
    "*.cpp", "*.inc", "*.c", "*.h", "*.py", "*.sh", "*.hpp", "*.patch", "*.json", "*.md", "NOTICE",
    "tests/*.py", "tests/*.h", "tests/*.hpp", "tests/*.cpp", "tests/*.c", "tests/*.sh", "shaders/*.comp",
    "licenses/*.txt", "native/*.cpp", "native/*.hpp", "native/*.h",
    "dv-helper/*.c", "dv-helper/*.sh",
)
REQUIRED = {
    *GPU_PATHS, "assets/licenses/pleazyng/OpenAGC-LICENSE",
    "assets/licenses/pleazyng/PRIVACY.md",
    "assets/pleazyng/pdfium.wasm", "assets/licenses/pleazyng/pdfium-LICENSE.md",
    "assets/licenses/pleazyng/pdfium-THIRD_PARTY_NOTICES.md", "assets/licenses/pleazyng/wasm3-LICENSE",
    "steam.bin", "moonlight.bin", "assets/fonts/inter-regular.huifont",
    "assets/hui/fonts/inter-bold.huifont",
    "assets/licenses/pleazyng/moonlight/LICENSE", "assets/licenses/pleazyng/steam/LICENSE",
    "assets/licenses/pleazyng/moonlight/THIRD_PARTY_NOTICES.md",
    "assets/licenses/pleazyng/steam/THIRD_PARTY_NOTICES.md",
    *{"assets/icons/icon_ng_" + name + ".png" for name in
      ("shuffle", "prev", "pause", "play", "next", "repeat", "lyrics", "queue", "more", "download")},
    "eboot.bin", "sce_module/libc.prx", "sce_sys/param.json", "sce_sys/icon0.png",
    "sce_sys/pic0.png", "sce_sys/pic1.png", "assets/certs/cacert.pem",
    "assets/rml/launch.rml", "assets/rml/about.rml", "assets/icons/icon_logo.png",
    "assets/icons/icon_pleazyng_compact.png",
    "assets/web/log.html",
    "assets/pleazyng/anvil-s.bin", "assets/pleazyng/anvil-m.bin", "assets/pleazyng/anvil-l.bin",
    "assets/licenses/pleazyng/ANVIL_MIT_LICENSE.txt",
    "assets/licenses/pleazyng/NOTICE", "assets/licenses/pleazyng/GPL-3.0",
    "assets/licenses/pleazyng/libarchive.txt", "assets/licenses/pleazyng/libwebp.txt",
    "assets/licenses/pleazyng/EVO-NOTICE", "assets/licenses/pleazyng/components.json",
}


def require(condition, message):
    if not condition:
        raise ValueError(message)


def digest(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def player_headers(tree):
    include = tree / "projects/evoplayer/include/pleazyng"
    for header in sorted(include.iterdir()):
        if header.suffix not in {".h", ".hpp"}:
            continue
        require(header.is_file() and not header.is_symlink(), f"Invalid player header {header.name}")
        yield header.relative_to(tree).as_posix()


def ps5_source_files():
    for pattern in PS5_SOURCE_PATTERNS:
        yield from sorted(HERE.glob(pattern))


def source_bundle(tree, target):
    # Only tracked upstream files, the explicit downstream additions and the
    # exact FFmpeg source. Never archive a checkout's .git, .env or build state.
    require(digest(tree / FFMPEG) == LOCK["ffmpeg_sha256"], "FFmpeg source mismatch")
    tracked = subprocess.check_output(["git", "-C", tree, "ls-files", "--recurse-submodules", "-z"])
    files = set(tracked.decode().strip("\0").split("\0"))
    for library in ("unarr", "wasm3", "openagc"):
        for path in (tree / "third_party" / library).rglob("*"):
            require(not path.is_symlink(), "Unexpected reader library symlink")
            if path.is_file():
                files.add(path.relative_to(tree).as_posix())
    files.update(["scripts/pleazyng-pdf.sh", "scripts/pleazyng-pdf-host.c",
                  "projects/evoplayer/assets/pleazyng/pdfium.wasm"])
    for file in ("direct.sh", "direct.cpp", "direct_pad.cpp", "steam.inc"):
        files.add("scripts/pleazyng-direct/" + file)
    files.add("scripts/pleazyng-unarr.sh")
    files.update(f"projects/evoplayer/assets/pleazyng/anvil-{key}.bin" for key in ("s", "m", "l"))
    files.update("projects/evoplayer/" + name for name in GPU_PATHS)
    files.update([FFMPEG, "projects/evoplayer/include/pleazyng_home.hpp"])
    files.add("projects/evoplayer/media/src/evo_anvil_agc_runtime.cpp")
    files.add("projects/evoplayer/include/pleazyng/profile_credentials.cpp")
    files.update(player_headers(tree))
    for path in (tree / "projects/evoplayer/assets/licenses/pleazyng").iterdir():
        files.add(path.relative_to(tree).as_posix())
    with tarfile.open(target, "w:gz", compresslevel=5) as tar:
        for file in ("steam-source.tar.gz", MOON_SOURCE["name"]):
            tar.add(tree / "streaming-source" / file, "streaming/" + file, recursive=False)
        for file in sorted(files):
            require(".git" not in Path(file).parts and Path(file).name != ".env", file)
            tar.add(tree / file, "player/" + file, recursive=False)
        for name in HDMI_TOOLS:
            tar.add(ROOT / "scripts" / name, "pleazyng/scripts/" + name, recursive=False)
        for file in ps5_source_files():
            tar.add(file, "pleazyng/ps5/" + file.relative_to(HERE).as_posix(), recursive=False)
        for file in ("assets/motion_models/desktop/D_unet_v3bs_nomv_1080p.onnx",
                     "assets/motion_models/desktop/D_unet_v3bm_nomv_1080p.onnx",
                     "assets/motion_models/desktop/D_unet_s_nomv_1080p.onnx", "assets/motion_models/manifest.json",
                     "assets/licenses/ANVIL_MIT_LICENSE.txt", "lib/ng/tv/theme/ng_obsidian.dart", "lib/ng/tv/theme/ng_tokens.dart", "lib/navigation/navigation_tabs.dart", "lib/ng/tv/shell/ng_rail_entries.dart",
                     "lib/ng/tv/player/ng_player_more.dart", "lib/ng/tv/kit/ng_kit_theme.dart",
                     "lib/ng/tv/kit/ng_glyph_data.dart", "lib/ng/tv/kit/ng_tab_settle.dart", "lib/ng/tv/widgets/ng_surfaces.dart",
                     "lib/ng/tv/library/ng_library_view.dart", "lib/ng/tv/livetv/ng_livetv_guide.dart", "lib/ng/tv/settings/ng_settings.dart", "assets/pleazyng.png", "assets/branding/pleazyng-wordmark-dark.png", "LICENSE", "PRIVACY.md", "pubspec.yaml"):
            tar.add(ROOT / file, "pleazyng/" + file, recursive=False)
        app=tree / "projects/evoplayer"
        data = json.dumps(
            compact_catalog(ROOT, extra_roots=(app / "ui_kit/src", app / "core/src/screens/SettingsScreen.cpp")),
            ensure_ascii=False,
            separators=(",", ":"),
        ).encode("utf-8")
        catalog = tarfile.TarInfo("pleazyng/ps5/localization_catalog.json")
        catalog.size = len(data)
        catalog.mode = 0o644
        catalog.mtime = 0
        tar.addfile(catalog, io.BytesIO(data))


def verify_source(path, version):
    required = {"pleazyng/ps5/videoout.py", "pleazyng/ps5/tests/videoout.c",
                "player/projects/evoplayer/SDL_ps5tilemap.inc",
                "pleazyng/ps5/anvil.py", "pleazyng/assets/motion_models/desktop/D_unet_v3bs_nomv_1080p.onnx",
                "pleazyng/assets/motion_models/desktop/D_unet_v3bm_nomv_1080p.onnx",
                "pleazyng/assets/motion_models/desktop/D_unet_s_nomv_1080p.onnx",
                "pleazyng/assets/motion_models/manifest.json", "pleazyng/assets/licenses/ANVIL_MIT_LICENSE.txt",
                "player/projects/evoplayer/assets/pleazyng/anvil-s.bin",
                "player/projects/evoplayer/assets/pleazyng/anvil-m.bin",
                "player/projects/evoplayer/assets/pleazyng/anvil-l.bin",
                "player/projects/evoplayer/include/pleazyng/anvil_graph.hpp",
                "player/projects/evoplayer/include/pleazyng/localization.hpp",
                "player/projects/evoplayer/media/src/evo_anvil_agc_runtime.cpp",
                "pleazyng/lib/ng/tv/theme/ng_obsidian.dart", "pleazyng/lib/ng/tv/theme/ng_tokens.dart",
                "player/projects/evoplayer/include/pleazyng/tv_tokens.hpp", "pleazyng/lib/navigation/navigation_tabs.dart", "pleazyng/lib/ng/tv/shell/ng_rail_entries.dart", "player/projects/evoplayer/include/pleazyng/tabs.hpp",
                "player/third_party/openagc/src/memory.c",
                "player/third_party/wasm3/source/m3_core.c", "player/third_party/wasm3/LICENSE",
                "player/third_party/openagc/src/runtime.c", "player/third_party/openagc/src/driver_prospero.c",
                "player/third_party/openagc/include/openagc/runtime.h",
                "player/third_party/openagc/include/openagc/pleazyng_vm_operation_lock.h",
                "player/third_party/openagc/src/pleazyng_vm_operation_lock.c",
                "player/third_party/openagc/LICENSE",
                "pleazyng/ps5/install_openagc_vm_lock.py",
                "pleazyng/ps5/openagc_vm_operation_lock.h",
                "pleazyng/ps5/openagc_vm_operation_lock.c",
                "player/scripts/pleazyng-pdf.sh", "player/scripts/pleazyng-pdf-host.c",
                "player/projects/evoplayer/assets/pleazyng/pdfium.wasm", "pleazyng/ps5/pdf_host.c",
                "player/third_party/unarr/rar/rar.c", "player/third_party/unarr/_7z/_7z.c",
                "player/third_party/unarr/COPYING", "player/scripts/pleazyng-unarr.sh",
                "streaming/steam-source.tar.gz", "streaming/" + MOON_SOURCE["name"],
                "pleazyng/ps5/streaming.py", "player/" + FFMPEG, "player/projects/evoplayer/include/pleazyng_home.hpp",
                "player/projects/evoplayer/VERSION", "player/projects/evoplayer/assets/web/log.html",
                "pleazyng/PRIVACY.md",
                "player/projects/evoplayer/core/src/screens/LaunchScreen.cpp",
                "player/projects/evoplayer/addons/src/provider_plex.c", "player/scripts/package-app.sh",
                "player/LICENSE", "player/projects/evoplayer/NOTICE", "player/Dockerfile",
                "pleazyng/ps5/NOTICE", "pleazyng/ps5/build.sh", "pleazyng/ps5/player.patch"}
    required.add("pleazyng/ps5/localization_catalog.json")
    required.add("pleazyng/ps5/profile_credentials.py")
    required.update({"player/projects/evoplayer/include/pleazyng/dv_sony_driver.hpp",
                     "player/projects/evoplayer/include/pleazyng/dv_sony_helper_elf.hpp",
                     "pleazyng/ps5/native/dv_sony_driver.hpp", "pleazyng/ps5/native/dv_sony_helper_elf.hpp",
                     "pleazyng/ps5/native/dv_sony_owner.hpp",
                     "pleazyng/ps5/dv-helper/dv_helper.c", "pleazyng/ps5/dv-helper/build.sh"})
    for file in ("direct.sh", "direct.cpp", "direct_pad.cpp", "steam.inc"):
        required.update({"player/scripts/pleazyng-direct/" + file, "pleazyng/ps5/" + file})
    for name in ("music.hpp", "auto_download.hpp", "party.hpp", "party_socket.hpp", "party_menu.hpp", "direct.hpp", "direct_menu.hpp", "plex_catalog.h", "plex_identity.h", "plex_pairing.h", "connectors.hpp", "home_feed.hpp", "find_next.hpp", "find_next_state.hpp", "picks.hpp", "profile_menu.hpp", "profiles.hpp", "hub.hpp", "private_gateway.hpp", "profile_credentials.h", "profile_credentials.hpp", "library.hpp", "multiview.hpp", "video_textures.hpp", "audio.hpp", "account.hpp", "providers.hpp", "remote.hpp", "fel.hpp", "dual.hpp", "native_video.hpp", "pane_decoder.h", "pane_demux.h", "pane_software.h", "dv_base.h", "hdr_preview.hpp", "rgba10.hpp", "pane_surface.hpp", "motion.hpp", "postprocess.hpp", "motion_weights.hpp", "pixel_motion.h", "pixel_weights.h", "anvil.hpp", "anvil_spec.h", "winograd.hpp", "dv_carrier.hpp", "dv_hdmi.hpp", "dv_output.hpp", "dv_output.h", "videoout.h", "videoout_tiles.h", "discovery.hpp", "detail.hpp", "game.hpp", "console_video.hpp", "catalogs.hpp", "tv.hpp", "tv_draw.hpp", "tv_navigation.hpp", "workspace.hpp", "reader.hpp", "pdf.hpp", "gallery.hpp", "private_part.hpp", "dv_sony_owner.hpp", "dv_sony_driver.hpp", "dv_sony_helper_elf.hpp"):
        required.update({"player/projects/evoplayer/include/pleazyng/" + name, "pleazyng/ps5/native/" + name})
    required.update({"player/projects/evoplayer/include/pleazyng/profile_credentials.cpp",
                     "pleazyng/ps5/native/profile_credentials.cpp"})
    required.update("pleazyng/scripts/" + name for name in HDMI_TOOLS)
    required.add("pleazyng/ps5/hdmi/vendor_path.py")
    for name in ("dv_bridge.hpp", "dv_bars.hpp", "dv_sequence.hpp", "videoout_mode.h", "videoout_report.hpp"):
        required.update({"player/projects/evoplayer/include/pleazyng/" + name, "pleazyng/ps5/native/" + name})
    required.update("player/projects/evoplayer/" + name for name in GPU_PATHS)
    required.add("player/projects/evoplayer/assets/licenses/pleazyng/OpenAGC-LICENSE")
    required.add("player/projects/evoplayer/assets/licenses/pleazyng/PRIVACY.md")
    required.update({"pleazyng/ps5/" + name for name in (
        "shaders/anvil.comp", "openagc-psbc-linux.patch", "build_anvil_psbc.sh",
        "compile_anvil_agc.sh", "tests/anvil_agc.sh", "tests/anvil_agc.cpp",
        "native/anvil_agc.hpp", "native/anvil_compute.h", "native/anvil_gpu_layout.hpp",
        "native/anvil_agc_runtime.cpp",
        "tests/anvil_playback.c", "tests/anvil_pair.c", "tests/anvil_gpu.cpp", "tests/anvil_gpu.sh")})
    gpu = {}
    ui = False
    with tarfile.open(path, "r|gz") as tar:
        for item in tar:
            name = PurePosixPath(item.name)
            require(not name.is_absolute() and not {"..", ".git", ".env"}.intersection(name.parts),
                    f"Unsafe source path {item.name}")
            if not item.isfile():
                continue
            relative = item.name.removeprefix("player/projects/evoplayer/")
            if relative in GPU_ASSET_PATHS:
                require(item.size <= 16 * 1024**2 and relative not in gpu, "Invalid shader member")
                gpu[relative] = tar.extractfile(item).read()
            if item.name.startswith("player/third_party/ps5-homebrew-ui/"):
                ui = True
            if item.name == "streaming/" + MOON_SOURCE["name"]:
                with tar.extractfile(item) as stream:
                    require(hashlib.file_digest(stream, "sha256").hexdigest() == MOON_SOURCE["sha256"],
                            "Wrong Moonlight source")
            if item.name == "player/" + FFMPEG:
                with tar.extractfile(item) as stream:
                    require(hashlib.file_digest(stream, "sha256").hexdigest() == LOCK["ffmpeg_sha256"], "Wrong FFmpeg")
            if item.name == "player/projects/evoplayer/VERSION":
                require(tar.extractfile(item).read(64).decode().strip() == version, "Source version mismatch")
            if item.size:
                required.discard(item.name)
    require(ui and not required, f"Incomplete corresponding source, UI={ui}, missing {required}")

    return verify_gpu(gpu.__getitem__)


def verify_gpu(read):
    hashes = {}
    for name in GPU_FILES[:2]:
        data = read("assets/pleazyng/" + name)
        require(0 < len(data) <= 16 * 1024**2, "Invalid ANVIL GPU asset")
        hashes[name] = hashlib.sha256(data).hexdigest()
    for model in ("s", "m", "l"):
        name = f"anvil-{model}.bin"
        data = read("assets/pleazyng/" + name)
        require(0 < len(data) <= 16 * 1024**2, "Invalid ANVIL model asset")
        digest = hashlib.sha256(data).hexdigest()
        require(digest == LOCK["anvil"]["packed_sha256"][model], "Mismatched ANVIL model digest")
        hashes[name] = digest
    expected = "".join(f"{digest}  {name}\n" for name, digest in hashes.items()).encode()
    require(read("assets/pleazyng/anvil.sha256") == expected, "Mismatched ANVIL GPU assets")
    return hashes


def verify_title_params(params, version):
    require(params["titleId"] == TITLE and params["conceptId"] == TITLE[4:] and
            params["contentId"] == f"UP9000-{TITLE}_00-PLEAZYNG00000000" and
            params["contentVersion"] == content_version(version) and
            params["localizedParameters"]["en-US"]["titleName"] == "Pleazyng" and
            params["applicationDrmType"] == "free" and has_hdr10_scanout(params) and
            params["attribute3"] & 0x400000,
            "PS5 title, HDR10 scanout, base/Pro, or version mismatch")


def verify_folder(path, version):
    with zipfile.ZipFile(path) as archive:
        files = set()
        for entry in archive.infolist():
            member = PurePosixPath(entry.filename)
            require(not member.is_absolute() and ".." not in member.parts and "\\" not in entry.filename
                    and member.parts and member.parts[0] == TITLE and not stat.S_ISLNK(entry.external_attr >> 16),
                    f"Invalid PS5 archive member {entry.filename}")
            if entry.is_dir():
                continue
            name = member.relative_to(TITLE).as_posix()
            require(name not in files and name != "evo-pkg-install", f"Unexpected PS5 file {name}")
            files.add(name)
            if name in GPU_ASSET_PATHS:
                require(entry.file_size <= 16 * 1024**2, "Invalid shader member")
            if name in REQUIRED:
                require(entry.file_size > 0, f"Empty {name}")
        require(not (REQUIRED - files), f"Missing PS5 files {REQUIRED - files}")
        require(archive.testzip() is None, "PS5 folder CRC failure")

        def read(name):
            return archive.read(TITLE + "/" + name)

        gpu = verify_gpu(read)
        for name in ("steam.bin", "moonlight.bin"):
            client = read(name)
            require(client.startswith(bytes.fromhex("4f153d1d")) and len(client) > 100000, f"Invalid {name}")
        params = json.loads(read("sce_sys/param.json"))
        verify_title_params(params, version)
        require(json.loads(read("assets/licenses/pleazyng/components.json")) == LOCK, "Unexpected player revision")
        require(hashlib.sha256(read("assets/pleazyng/pdfium.wasm")).hexdigest() == LOCK["pdf"]["sha256"],
                "Incorrect PDFium module")
        require(len(read("assets/licenses/pleazyng/pdfium-THIRD_PARTY_NOTICES.md")) > 10000, "Missing PDFium notices")
        for name in ("s", "m", "l"):
            require(hashlib.sha256(read(f"assets/pleazyng/anvil-{name}.bin")).hexdigest()
                    == LOCK["anvil"]["packed_sha256"][name], f"Incorrect ANVIL-{name.upper()} weights")
        require(b"PLEAZYNG" in read("assets/rml/launch.rml"), "Missing Pleazyng home")
        require(b"BEGIN CERTIFICATE" in read("assets/certs/cacert.pem"), "Missing HTTPS trust roots")
        require(len(read("assets/licenses/pleazyng/unarr-COPYING")) > 1000, "Missing comic decoder license")
        report = read("assets/web/log.html")
        endpoint = f"https://{PROJECT}/issues/new".encode()
        require(REPORT_URL.encode() in report and endpoint in report and b"reportFacts(" not in report
                and b"noopener noreferrer" in report, "Unexpected report content")
        binary = read("eboot.bin")
        require(len(binary) > 1_000_000 and binary[:4] == bytes.fromhex("4f153d1d"), "Invalid PS5 executable")
        for marker in (b"/data/pleazyng", TITLE.encode(), b"snapetech-org/pleazyng/releases/latest", endpoint,
                       b"X-Plex-Product: Pleazyng", b"strong=false", b"plex.tv/link", b"Request a new code",
                       b"ALL SOURCES", b"Multiview", b"Pleazyng account",
                       b"/app0/moonlight.bin", b"/app0/steam.bin", b"/roku/start", b"X-Pleazyng-Sequence: frame",
                       b"Connect to Sunshine", b"Connect to Steam", b"Read with Multiview", b"PS5 hardware decoding",
                       b"Profile 7 frames retired this playback", b"NEURAL", b"Remote libraries", b"Add to Multiview", b"CBZ, CB7, CBR",
                       b"/api/v1/auth/me", b"pleazyng-library.json", b"META-INF/container.xml"):
            require(marker in binary, f"Missing native integration {marker!r}")
        for marker in (b"sainsaji/EVO-PLAYER-PS5/releases/latest", b"sainsaji/EVO-PLAYER-PS5/issues/new",
                       b"PPSA99039", b"PPSA99736", b"/data/evoplayer", b"/download0/evoplayer"):
            require(marker not in binary, f"Upstream integration still active {marker!r}")
    return gpu


def verify(directory, version, commit):
    require(re.fullmatch("[0-9a-f]{40}", commit), "Expected a full Pleazyng commit")
    require({p.name for p in directory.iterdir()} == {IMAGE, FOLDER, SOURCE, PROVENANCE}
            and all(p.is_file() and not p.is_symlink() for p in directory.iterdir()), "PS5 asset set mismatch")
    record = json.loads((directory / PROVENANCE).read_text())
    require(record["version"] == version and record["commit"] == commit and record["components"] == LOCK,
            "PS5 provenance mismatch")
    require(record["sha256"] == {name: digest(directory / name) for name in (IMAGE, FOLDER, SOURCE)},
            "PS5 checksum mismatch")
    require(1_048_576 <= (directory / IMAGE).stat().st_size <= 512 * 1024**2, "Invalid PS5 image size")
    require(verify_folder(directory / FOLDER, version) == verify_source(directory / SOURCE, version),
            "PS5 shader differs from corresponding source")


def collect(tree, directory, version, commit):
    directory.mkdir(parents=True, exist_ok=True)
    app = tree / "output/app"
    for name in (IMAGE, FOLDER):
        shutil.copyfile(app / (TITLE + Path(name).suffix), directory / name)
    record = {"schema": 1, "version": version, "commit": commit, "components": LOCK,
              "qualification": "cross-build only", "console_tested": False,
              "sha256": {name: digest(directory / name) for name in (IMAGE, FOLDER, SOURCE)}}
    (directory / PROVENANCE).write_text(json.dumps(record, indent=2) + "\n")
    verify(directory, version, commit)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=("source", "collect", "verify"))
    parser.add_argument("directory", type=Path)
    parser.add_argument("version")
    parser.add_argument("commit")
    parser.add_argument("--tree", type=Path)
    args = parser.parse_args()
    content_version(args.version)
    if args.action == "source":
        source_bundle(args.tree, args.directory / SOURCE)
        verify_source(args.directory / SOURCE, args.version)
    elif args.action == "collect":
        collect(args.tree, args.directory, args.version, args.commit)
    else:
        verify(args.directory, args.version, args.commit)
