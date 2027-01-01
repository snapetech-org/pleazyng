from pathlib import Path
import hashlib
import io
import json
import subprocess
import sys
import tempfile
import unittest
import zipfile
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import prepare
import integrate
import release
import tv
from install_openagc_vm_lock import install as install_openagc_vm_lock
from prepare_openagc_game_app import prepare as prepare_openagc_game_app


class Package(unittest.TestCase):
    def test_settings_icons_follow_flutter_categories(self):
        from ps5 import glyphs
        import re

        root = Path(__file__).resolve().parents[2]
        source = (root / "ps5/native/settings_draw.hpp").read_text()
        icons = source.split("icons[]={", 1)[1].split("};", 1)[0]
        self.assertEqual(re.findall(r'"ng_(\w+)"', icons), glyphs.settings_icons())

    def test_music_glyph_assets_and_heading_font_are_required(self):
        from ps5 import glyphs
        import re

        root = Path(__file__).resolve().parents[2]
        source = (root / "lib/ng/tv/kit/ng_glyph_data.dart").read_text()
        names = {name for name, _ in re.findall(r"'([\w-]+)':\s*'([^']+)'", source)}
        self.assertTrue(set(glyphs.MUSIC_ICONS).issubset(names))
        self.assertIn("assets/hui/fonts/inter-bold.huifont", release.REQUIRED)
        self.assertTrue({
            f"assets/icons/icon_ng_{name}.png" for name in glyphs.MUSIC_ICONS
        }.issubset(release.REQUIRED))
        self.assertTrue(callable(prepare.music_bold_font))
        integration = (root / "ps5/integrate.py").read_text()
        self.assertIn('hui/fonts/inter-bold.huifont', integration)
        self.assertIn('icon_ng_shuffle.png', integration)


    def test_openagc_vm_lock_is_installed_linked_and_serializes_callers(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp) / "openagc"
            source = root / "src"
            source.mkdir(parents=True)
            (source / "runtime.c").write_text("/* pinned runtime marker */\n")
            for name in ("memory.c", "driver_prospero.c"):
                (source / name).write_text(
                    '#include <ps5/kernel.h>\n'
                    'void operation(void) { kernel_vm_operation_lock(); '
                    'kernel_vm_operation_unlock(); }\n'
                )

            install_openagc_vm_lock(root)
            install_openagc_vm_lock(root)

            for name in ("memory.c", "driver_prospero.c"):
                text = (source / name).read_text()
                self.assertEqual(
                    text.count('#include "openagc/pleazyng_vm_operation_lock.h"'), 1
                )
            self.assertTrue((root / "include/openagc/pleazyng_vm_operation_lock.h").is_file())
            self.assertTrue((source / "pleazyng_vm_operation_lock.c").is_file())

            test = Path(tmp) / "lock_test.c"
            test.write_text(r'''#include "openagc/pleazyng_vm_operation_lock.h"
#include <pthread.h>

static long counter;
static void *worker(void *unused)
{
    (void)unused;
    for (int i = 0; i < 50000; ++i) {
        kernel_vm_operation_lock();
        ++counter;
        kernel_vm_operation_unlock();
    }
    return 0;
}

int main(void)
{
    pthread_t workers[8];
    for (int i = 0; i < 8; ++i)
        if (pthread_create(&workers[i], 0, worker, 0)) return 2;
    for (int i = 0; i < 8; ++i)
        if (pthread_join(workers[i], 0)) return 3;
    return counter == 400000 ? 0 : 1;
}
''')
            executable = Path(tmp) / "lock_test"
            subprocess.run([
                "cc", "-std=c11", "-Wall", "-Wextra", "-Werror",
                "-Werror=implicit-function-declaration", "-pthread",
                f"-I{root / 'include'}", str(source / "pleazyng_vm_operation_lock.c"),
                str(test), "-o", str(executable),
            ], check=True)
            subprocess.run([str(executable)], check=True)

        build = (release.HERE / "build.sh").read_text()
        integration = (release.HERE / "integrate.py").read_text()
        source_release = (release.HERE / "release.py").read_text()
        self.assertIn("install_openagc_vm_lock.py", build)
        self.assertIn("pleazyng_vm_operation_lock.c", integration)
        self.assertIn("player/third_party/openagc/src/pleazyng_vm_operation_lock.c", source_release)
        self.assertIn("pleazyng/ps5/install_openagc_vm_lock.py", source_release)
        self.assertIn(release.HERE / "openagc_vm_operation_lock.h", set(release.ps5_source_files()))

    def test_openagc_game_app_excludes_payload_helpers_and_installed_driver_selector(self):
        source = """#include <errno.h>
#include <fcntl.h>
#include <stdint.h>
#include <string.h>
#include <sys/types.h>

#define AGC_OK 0
#define AGC_ERROR_NOT_INITIALIZED -1
#define AGC_ERROR_INVALID_ARGUMENT -2

static int credential_calls;
static int device_probe_ok;

#if !defined(OPENAGC_PROSPERO_APP)
int kernel_set_ucred_authid(pid_t pid, uint64_t authid)
{
    (void)pid;
    (void)authid;
    ++credential_calls;
    return 0;
}

void *kernel_get_proc(pid_t pid)
{
    (void)pid;
    ++credential_calls;
    return (void *)1;
}
#endif

int open(const char *path, int flags, ...)
{
    device_probe_ok = !strcmp(path, "/dev/gc") && flags == O_RDWR;
    errno = EACCES;
    return -1;
}

int32_t agcProsperoPrepareGpuCredentials(void)
{
    if (kernel_set_ucred_authid(getpid(), 1) != 0)
        return AGC_ERROR_NOT_INITIALIZED;
    return kernel_get_proc(getpid()) ? AGC_OK : AGC_ERROR_NOT_INITIALIZED;
}

int32_t agcProsperoGetRuntimeProfile(void *out)
{
    return out ? AGC_OK : AGC_ERROR_INVALID_ARGUMENT;
}

int32_t agcProsperoInitialize(void)
{
    if (agcProsperoPrepareGpuCredentials() != AGC_OK)
        return AGC_ERROR_NOT_INITIALIZED;
    return open("/dev/gc", 2) < 0 ? AGC_ERROR_NOT_INITIALIZED : AGC_OK;
}

int main(void)
{
    int32_t result = agcProsperoInitialize();
    return result == AGC_ERROR_NOT_INITIALIZED && device_probe_ok && !credential_calls ? 0 : 1;
}
"""
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp) / "openagc"
            (root / "src").mkdir(parents=True)
            driver = root / "src/driver_prospero.c"
            driver.write_text(source)
            registry = root / "src/driver_registry.c"
            registry.write_text("""int32_t agcDriverSelectFirmwareBackend(
    uint32_t raw_version)
{
    return agcSonyDriverProfileForFirmware(raw_version) ? 1 : 0;
}

#ifdef OPENAGC_PROSPERO
typedef struct AgcKernelSwVersion {
    uint32_t version;
} AgcKernelSwVersion;
#endif
""")
            prepare_openagc_game_app(root)
            prepare_openagc_game_app(root)
            preprocessed = subprocess.run(
                ["cc", "-E", "-P", "-DOPENAGC_PROSPERO_APP", str(driver)],
                check=True, capture_output=True, text=True,
            ).stdout
            self.assertNotIn("kernel_", preprocessed)
            self.assertIn('open("/dev/gc", 2)', preprocessed)
            executable = Path(tmp) / "openagc-device-probe"
            subprocess.run(
                ["cc", "-std=c11", "-DOPENAGC_PROSPERO_APP", str(driver), "-o", str(executable)],
                check=True,
            )
            subprocess.run([str(executable)], check=True)
            registry_app = subprocess.run(
                ["cc", "-E", "-P", "-DOPENAGC_PROSPERO_APP", str(registry)],
                check=True, capture_output=True, text=True,
            ).stdout
            registry_payload = subprocess.run(
                ["cc", "-E", "-P", str(registry)],
                check=True, capture_output=True, text=True,
            ).stdout
            self.assertNotIn("agcDriverSelectFirmwareBackend", registry_app)
            self.assertNotIn("agcSonyDriverProfileForFirmware", registry_app)
            self.assertIn("agcDriverSelectFirmwareBackend", registry_payload)
            self.assertIn("agcSonyDriverProfileForFirmware", registry_payload)
            self.assertEqual(registry.read_text().count("PLEAZYNG_APP_DIRECT_BACKEND_ONLY"), 1)

        names = set(integrate.OPENAGC_APP_SOURCE_NAMES)
        self.assertIn("driver_prospero.c", names)
        self.assertIn("videoout_generic.c", names)
        self.assertIn("pleazyng_vm_operation_lock.c", names)
        self.assertNotIn("driver_sony_exports.c", names)
        self.assertNotIn("videoout_prospero.c", names)
        self.assertNotIn("videoout_patch.c", names)
        fragment = integrate.openagc_makefile_fragment()
        self.assertIn("-DOPENAGC_PROSPERO_APP", fragment)
        self.assertNotIn("\n+    ", fragment)
        self.assertIn("\n    capabilities.c", fragment)
        runtime = (release.HERE / "native/anvil_agc_runtime.cpp").read_text()
        self.assertIn("if (result != AGC_OK) {\n      disabled_ = true;\n      return false;\n    }", runtime)
        self.assertIn("if (!ensureDevice()) return PLZ_REFINE_UNAVAILABLE;", runtime)
        motion = (release.HERE / "native/motion.hpp").read_text()
        self.assertIn("result==PLZ_REFINE_UNAVAILABLE && !plz_anvil_expired(deadline)", motion)
        self.assertIn("result=plz_refine(r,a,b,&s->middle,deadline,NULL,modelQuality,factor)", motion)
        build = (release.HERE / "build.sh").read_text()
        self.assertIn("prepare_openagc_game_app.py", build)
        self.assertIn(
            release.HERE / "prepare_openagc_game_app.py",
            set(release.ps5_source_files()),
        )

    def test_privacy_policy_is_required_by_package_and_source_build(self):
        asset = "assets/licenses/pleazyng/PRIVACY.md"
        self.assertIn(asset, release.REQUIRED)
        build = (release.HERE / "build.sh").read_text()
        self.assertIn(f'cp PRIVACY.md "$assets/licenses/pleazyng/PRIVACY.md"', build)
        self.assertIn('"PRIVACY.md"', (release.ROOT / "ps5/release.py").read_text())

    def test_failed_ps5_app_build_prints_compiler_diagnostics(self):
        build = (release.HERE / "build.sh").read_text()
        self.assertIn("compile_log=output/app/.build/compile.log", build)
        self.assertIn("grep -n -E -C 3", build)
        self.assertIn("tail -n 100", build)
        script_start = "bash -lc '\n"
        script_end = "\n'\npython3 ps5/release.py collect"
        self.assertEqual(build.count(script_start), 1)
        self.assertEqual(build.count(script_end), 1)
        inner_script = build.split(script_start, 1)[1].split(script_end, 1)[0]
        self.assertNotIn("'", inner_script)
        subprocess.run(["bash", "-n", "-c", inner_script], check=True)

    def test_player_headers_include_all_native_and_generated_headers(self):
        with tempfile.TemporaryDirectory() as tmp:
            tree = Path(tmp)
            include = tree / "projects/evoplayer/include/pleazyng"
            include.mkdir(parents=True)
            names = {p.name for p in (release.HERE / "native").iterdir() if p.suffix in {".h", ".hpp"}}
            self.assertIn("pane_decoder.h", names)
            self.assertIn("private_gateway.hpp", names)
            names.update({"anvil_graph.hpp", "tv_tokens.hpp", "tabs.hpp", "localization.hpp", "future.h"})
            for name in names | {"unrelated.o", ".env"}:
                (include / name).write_text("fixture")
            self.assertEqual(set(release.player_headers(tree)), {
                f"projects/evoplayer/include/pleazyng/{name}" for name in names
            })
            (include / "link.h").symlink_to("unrelated.o")
            with self.assertRaises(ValueError):
                list(release.player_headers(tree))

    def test_profile_credential_transform_is_in_corresponding_source(self):
        self.assertIn(release.HERE / "profile_credentials.py", set(release.ps5_source_files()))
        self.assertIn("pleazyng/ps5/profile_credentials.py", (
            release.HERE / "release.py").read_text())

    def test_tv_layout_does_not_take_focus_inset(self):
        sample = "class NgFocusStyle { this.cardGap = 0, } class NgTokens { const NgTokens({this.cardGap = 12,}); }"
        self.assertEqual(tv.extract_constructor(sample), "this.cardGap = 12,")
        with tempfile.TemporaryDirectory() as tmp:
            out = Path(tmp) / "tv_tokens.hpp"
            tv.generate(out)
            generated = out.read_text()
            self.assertNotIn("cardGap=0.0f", generated)
            self.assertIn("playerSheetWidth=340.0f*1.6f;", generated)
            self.assertIn("tabSettleMs=250;", generated)
            self.assertIn("tabLineWidth=16.0f*1.6f;", generated)
            self.assertIn("tabLabelSize=12.0f*1.6f;", generated)
            self.assertIn("posterScales[]={0.82f,0.91f,1.0f,1.1f,1.2f};", generated)

    def test_music_destinations_follow_the_flutter_directory(self):
        rows = tv.music_directory()
        self.assertEqual(len(rows), 13)
        self.assertEqual([r[0] for r in rows if not r[-1]], ["deezer"])
        self.assertIn(["qobuz", "Qobuz", "play.qobuz.com", "/search", "q"], rows)
        self.assertIn(["tidal", "TIDAL", "listen.tidal.com", "/search", "q"], rows)

    def test_tv_tabs_follow_flat_rail_order(self):
        with tempfile.TemporaryDirectory() as tmp:
            out = Path(tmp) / "tabs.hpp"
            integrate.tabs(out)
            routes = json.loads("[" + out.read_text().split("[]={", 1)[1].split("}", 1)[0] + "]")
            self.assertEqual(routes, [
                "profile", "search", "discover", "watchlist", "libraries", "music", "liveTv", "explore",
                "find-next", "saved-picks", "requests", "connectors", "games", "downloads",
                "multiview", "settings",
            ])

    def test_report_privacy(self):
        script = r"""
const assert = require("node:assert/strict");
const ISSUES = "https://github.com/snapetech-org/pleazyng/issues/new";
const INFO = { version: "v3.0.62", model: "private", build: "secret" };
const $ = id => ({ value: "  Audio & video\nout of sync  " });
let REPORT_KIND = "play";
""" + prepare.REPORT_URL + r"""
const url = new URL(reportURL());
assert.equal(url.origin + url.pathname, ISSUES);
assert.deepEqual([...url.searchParams], [["title", "[PS5] Playback"],
    ["body", "Pleazyng 3.0.62\n\nAudio & video\nout of sync"]]);
INFO.version = "3.0.62?token=secret";
REPORT_KIND = "bug";
assert.deepEqual([...new URL(reportURL()).searchParams], [["title", "[PS5] App"],
    ["body", "Audio & video\nout of sync"]]);
"""
        subprocess.run(["node", "-e", script], check=True)

    def test_version(self):
        self.assertEqual(prepare.content_version("3.0.62"), "03.000.062")
        self.assertLess(prepare.content_version("3.0.99"), prepare.content_version("3.0.100"))
        for bad in ["100.0.0", "1.1000.1", "2.1.1000", "v1.0.0", "2.0.1+3", "3.1", "0.1.03"]:
            with self.assertRaises(ValueError):
                prepare.content_version(bad)

    def test_identity(self):
        result = prepare.identity({"titleId": "PPSA99039", "applicationDrmType": "free",
                                   "attribute": 0x62000000,
                                   "localizedParameters": {"defaultLanguage": "en-US", "en-US": {}}}, "3.0.62")
        self.assertEqual(result["titleId"], prepare.TITLE)
        self.assertRegex(result["contentId"], r"^UP9000-PPSA\d{5}_00-[A-Z0-9]{16}$")
        self.assertEqual(result["localizedParameters"]["en-US"]["titleName"], "Pleazyng")
        with self.assertRaises(ValueError):
            prepare.identity(result, "3.0.62")

    def test_hdr10_scanout_title_attribute(self):
        self.assertTrue(prepare.has_hdr10_scanout({"attribute": 0x62000000}))
        for params in ({}, {"attribute": 0x42000000}, {"attribute": "0x62000000"},
                       {"attribute": True}):
            with self.subTest(params=params):
                self.assertFalse(prepare.has_hdr10_scanout(params))
                with self.assertRaisesRegex(ValueError, "HDR10 VideoOut scanout"):
                    prepare.identity({"titleId": "PPSA99039", "applicationDrmType": "free",
                                      "localizedParameters": {}, **params}, "3.0.62")

        packaged = {
            "titleId": prepare.TITLE,
            "conceptId": prepare.TITLE[4:],
            "contentId": f"UP9000-{prepare.TITLE}_00-PLEAZYNG00000000",
            "contentVersion": "03.000.062",
            "localizedParameters": {"en-US": {"titleName": "Pleazyng"}},
            "applicationDrmType": "free",
            "attribute": 0x62000000,
            "attribute3": 0x400000,
        }
        release.verify_title_params(packaged, "3.0.62")
        for attribute in (0x42000000, 0x02000000, 0x40000000):
            with self.subTest(packaged_attribute=attribute), self.assertRaisesRegex(
                    ValueError, "HDR10 scanout"):
                release.verify_title_params({**packaged, "attribute": attribute}, "3.0.62")

    def test_fel_diagnostics_follow_foreground_session_and_retired_flip(self):
        root = Path(__file__).resolve().parents[1]
        videoout = (root / "native/videoout.h").read_text()
        runtime = (root / "videoout.py").read_text()
        integrate_source = (root / "integrate.py").read_text()
        postprocess = (root / "native/postprocess.hpp").read_text()
        release_source = (root / "release.py").read_text()

        self.assertIn("pendingSession==v->session", videoout)
        self.assertIn("pendingFelPicture", videoout)
        self.assertIn("plz_fel_session_begin(plz_videoout *v)", videoout)
        self.assertIn("plz_flip_retire(&plz_vo,rc,status[3])", runtime)
        self.assertIn("plz_frame_fel_session", runtime)
        self.assertIn("plz_frame_fel_picture", runtime)
        self.assertIn("pleazyng_fel_session_begin()", integrate_source)
        self.assertIn("fel_session_id", integrate_source)
        self.assertIn("meta->plz_fel_picture=v->fel_picture_serial", integrate_source)
        self.assertNotIn("plz_composed", integrate_source)
        self.assertIn('b"Profile 7 frames retired this playback"', release_source)
        self.assertIn("midpoint_metadata.plz_fel_profile7=0", postprocess)
        self.assertIn("midpoint_metadata.plz_fel_session=0", postprocess)
        self.assertIn("midpoint_metadata.plz_fel_picture=0", postprocess)

    def test_shader_pair_and_model_binding(self):
        model_data = {"anvil-s.bin": b"model-s", "anvil-m.bin": b"model-m", "anvil-l.bin": b"model-l"}
        model_hashes = {"s": hashlib.sha256(model_data["anvil-s.bin"]).hexdigest(),
                        "m": hashlib.sha256(model_data["anvil-m.bin"]).hexdigest(),
                        "l": hashlib.sha256(model_data["anvil-l.bin"]).hexdigest()}
        assets = {"assets/pleazyng/anvil.sb": b"shader", "assets/pleazyng/anvil.reflection": b"reflection"}
        assets.update({"assets/pleazyng/" + name: data for name, data in model_data.items()})
        hashes = {"anvil.sb": hashlib.sha256(b"shader").hexdigest(),
                  "anvil.reflection": hashlib.sha256(b"reflection").hexdigest()}
        hashes.update({f"anvil-{key}.bin": model_hashes[key] for key in ("s", "m", "l")})
        assets["assets/pleazyng/anvil.sha256"] = "".join(
            f"{digest}  {name}\n" for name, digest in hashes.items()).encode()
        with patch.dict(release.LOCK["anvil"]["packed_sha256"], model_hashes):
            self.assertEqual(release.verify_gpu(assets.__getitem__), hashes)
            for name in assets:
                with self.subTest(name=name), self.assertRaises(ValueError):
                    release.verify_gpu({**assets, name: assets[name] + b"!"}.__getitem__)

    def test_anvil_runtime_and_compiler_are_provenance_pinned(self):
        anvil = prepare.LOCK["anvil"]
        self.assertEqual(anvil["runtime"], {
            "repository": "OpenAGC/OpenAGC",
            "revision": "3c7e8072f0d7684e930454794fd5c02056946d73",
        })
        self.assertEqual(anvil["compiler"], {
            "repository": "OpenAGC/openagc-psbc",
            "revision": "7a6974f8d143e6cec561cbc418527604336082d2",
        })
        script = (release.HERE / "build_anvil_psbc.sh").read_text()
        for component in ("runtime", "compiler", "vulkan_headers"):
            self.assertIn(f'component {component} repository', script)
            self.assertIn(f'component {component} revision', script)
        runtime_guard = (release.HERE / "tests/anvil_agc.sh").read_text()
        self.assertIn('json.load(open("ps5/lock.json"))["anvil"]["runtime"]["revision"]', runtime_guard)
        self.assertIn('git -C "$runtime" rev-parse HEAD', runtime_guard)

    def test_cast_sender_connect_is_nonblocking_and_guarded(self):
        cast = (release.HERE / "native/cast.hpp").read_text()
        relay = (release.HERE / "native/cast_relay.hpp").read_text()
        connect_lines = [line for line in cast.splitlines() if "connect(fd,reinterpret_cast" in line]
        self.assertEqual(len(connect_lines), 1)
        self.assertIn("connect-ok:", connect_lines[0])
        self.assertIn("errno!=EINPROGRESS", connect_lines[0])
        self.assertIn("flags|O_NONBLOCK", relay)
        self.assertIn("CastRelay::nonblock(fd)", cast)

    def test_invalid_archives(self):
        for file in ["../loose", "other-title/eboot.bin", "sce_sys/icon0.png", "evo-pkg-install"]:
            buf = io.BytesIO()
            with zipfile.ZipFile(buf, "w") as archive:
                archive.writestr(prepare.TITLE + "/" + file, b"")
            with self.assertRaises(ValueError):
                release.verify_folder(buf, "3.0.62")

    def test_release_tampering(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            for name in (release.SOURCE, release.IMAGE, release.FOLDER):
                (root / name).write_bytes(b"old")
            record = {"version": "3.0.62", "commit": "b" * 40, "components": prepare.LOCK,
                      "sha256": {p.name: release.digest(p) for p in root.iterdir()}}
            (root / release.PROVENANCE).write_text(json.dumps(record))
            (root / release.IMAGE).write_bytes(b"changed")
            with self.assertRaisesRegex(ValueError, "checksum"):
                release.verify(root, record["version"], record["commit"])
            with self.assertRaisesRegex(ValueError, "provenance"):
                release.verify(root, record["version"], "f" * 40)
            (root / release.FOLDER).unlink()
            with self.assertRaisesRegex(ValueError, "asset set"):
                release.verify(root, record["version"], record["commit"])
