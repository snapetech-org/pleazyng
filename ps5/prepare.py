"""Apply the native Pleazyng frontend to a fresh, pinned PS5 player worktree."""
import argparse
import json
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

if __package__:
    from .glyphs import render as render_glyphs
    from .localization import generate as generate_localization
else:
    import sys

    sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
    from ps5.glyphs import render as render_glyphs
    from ps5.localization import generate as generate_localization

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
LOCK = json.loads((HERE / "lock.json").read_text())
TITLE = LOCK["title"]
HDR10_SCANOUT_ATTRIBUTE = 0x20000000
PROJECT = "github.com/snapetech-org/pleazyng"
REPORT_URL = r"""function reportURL() {
  const q = new URLSearchParams();
  q.set("title", REPORT_KIND === "play" ? "[PS5] Playback" : "[PS5] App");
  const version = String(INFO.version || "").replace(/^v/, "");
  const text = $("sh-text").value.trim().slice(0, 1200);
  const build = /^\d{1,2}\.\d{1,3}\.\d{1,3}$/.test(version) ? "Pleazyng " + version : "";
  q.set("body", [build, text].filter(Boolean).join("\n\n"));
  return ISSUES + "?" + q.toString();
}
"""


def adapt_report(path):
    # Keep the log parser and local summaries intact. Only explicitly entered
    # text, the category and the app version may leave the local page.
    page = path.read_text()
    intro = page.index("// GitHub's issue forms")
    video = page.index("function reportVideo()", intro)
    facts = page.index("function reportFacts()", video)
    sheet = page.index("function openSheet()", facts)
    page = (page[:intro] + f'const ISSUES = "https://{PROJECT}/issues/new";\nlet REPORT_KIND = "play";\n'
            + page[video:facts] + REPORT_URL + page[sheet:])
    page = page.replace("<b>EVO</b> Player", "<b>Pleazyng</b>").replace("EVO Player", "Pleazyng")
    page = re.sub(r"\bEVO\b(?! boot:| vdec native:)", "Pleazyng", page)
    page = page.replace('id="sh-text"', 'id="sh-text" maxlength="1200"')
    page = page.replace('rel="noopener"', 'rel="noopener noreferrer"')
    page = page.replace("Download the report.</b> It holds what Pleazyng logged, with passwords and keys masked.",
                        "Optional local report.</b> Review and remove private details before sharing any file.")
    page = re.sub(r"<li><b>Open GitHub</b>.*?</li>",
                  "<li>GitHub receives the category, app version and text above when you open it. "
                  "Issues are public. Review the draft before submitting.</li>", page)
    page = page.replace('  $("sh-go").href = reportURL();', '  $("sh-go").href = ISSUES;')
    page = page.replace('$("sh-text").oninput = () => { $("sh-go").href = reportURL(); };', '')
    path.write_text(page)


def content_version(version):
    if not re.fullmatch(r"(?:0|[1-9]\d?)\.(?:0|[1-9]\d{0,2})\.(?:0|[1-9]\d{0,2})", version):
        raise ValueError(f"PS5 contentVersion cannot represent {version!r}")
    major, minor, patch = map(int, version.split("."))
    return f"{major:02d}.{minor:03d}.{patch:03d}"


def has_hdr10_scanout(params):
    attribute = params.get("attribute")
    return type(attribute) is int and attribute & HDR10_SCANOUT_ATTRIBUTE != 0


def identity(params, version):
    if params["titleId"] != "PPSA99039" or params["applicationDrmType"] != "free":
        raise ValueError("Unexpected upstream application identity")
    if not has_hdr10_scanout(params):
        raise ValueError("PS5 title must declare HDR10 VideoOut scanout")
    params.update(titleId=TITLE, conceptId=TITLE[4:], contentId=f"UP9000-{TITLE}_00-PLEAZYNG00000000",
                  contentVersion=content_version(version), masterVersion="01.00")
    for entry in params["localizedParameters"].values():
        if isinstance(entry, dict):
            entry["titleName"] = "Pleazyng"
    return params


def artwork(app):
    # Package the same approved artwork used by the Linux and TV clients.
    tool = shutil.which("magick") or shutil.which("convert")
    if not tool:
        raise RuntimeError("ImageMagick is required")
    icon = ROOT / "assets/pleazyng.png"
    wordmark = ROOT / "assets/branding/pleazyng-wordmark-dark.png"
    for size, target in [(512, "sce_sys/icon0.png"), (128, "assets/icons/icon_logo.png")]:
        (app / target).parent.mkdir(exist_ok=True, parents=True)
        subprocess.run([tool, icon, "-resize", f"{size}x{size}", "-strip", "PNG32:" + str(app / target)], check=True)
    subprocess.run([tool, ROOT / "assets/branding/pleazyng-compact.png", "-resize", "128x128",
                    "-strip", "PNG32:" + str(app / "assets/icons/icon_pleazyng_compact.png")], check=True)
    render_glyphs(tool, app / "assets/icons")
    # RmlUi list rows use an image slot, independent of the installed text font.
    subprocess.run([tool, "-size", "64x64", "xc:none", "-stroke", "white", "-strokewidth", "7",
                    "-fill", "none", "-draw", "polyline 9,32 25,48 55,14", "-strip",
                    "PNG32:" + str(app / "assets/icons/icon_pleazyng_watched.png")], check=True)
    for name in ["pic0.png", "pic1.png"]:
        subprocess.run([tool, wordmark, "-resize", "960x240", "-gravity", "center",
                        "-background", "#071527", "-extent", "1920x1080", "-alpha", "remove",
                        "-strip", "PNG24:" + str(app / "sce_sys" / name)], check=True)


def music_bold_font(app):
    tree = app.parents[1]
    baker_source = tree / "third_party/ps5-homebrew-ui/tools/font-baker/bake_font.cpp"
    compiler = shutil.which("g++")
    if not compiler or not baker_source.is_file():
        raise RuntimeError("The pinned PS5 UI font baker and g++ are required")
    target = app / "assets/hui/fonts/inter-bold.huifont"
    target.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="pleazyng-ps5-font-") as scratch:
        baker = Path(scratch) / "bake_font"
        subprocess.run([compiler, "-std=c++20", "-O2", "-w", str(baker_source), "-o", str(baker)], check=True)
        subprocess.run([baker, ROOT / "assets/inter-bold.ttf", target, "56", "8", "1024"], check=True)


def adapt(tree, version):
    app = tree / "projects/evoplayer"
    if (app / "VERSION").read_text().strip().lstrip("v") != LOCK["release"]:
        raise ValueError("Unexpected PS5 player version")
    param = app / "sce_sys/param.json"
    params = identity(json.loads(param.read_text()), version)
    subprocess.run(["git", "apply", "--check", HERE / "player.patch"], cwd=tree, check=True)
    subprocess.run(["git", "apply", HERE / "player.patch"], cwd=tree, check=True)
    shutil.copyfile(HERE / "home.hpp", app / "include/pleazyng_home.hpp")
    if __package__:
        from .integrate import integrate
    else:
        from integrate import integrate
    integrate(app)
    if __package__:
        from .anvil import compile_model
    else:
        from anvil import compile_model
    if compile_model(app) != LOCK["anvil"]["packed_sha256"]:
        raise ValueError("Unexpected packed ANVIL weights")
    param.write_text(json.dumps(params, indent=2) + "\n")
    (app / "VERSION").write_text(version + "\n")
    adapt_report(app / "assets/web/log.html")
    # Preserve the embedded provider URI scheme, C ABI and all upstream credits.
    renames = {
        "/data/evoplayer": "/data/pleazyng", "/download0/evoplayer": "/download0/pleazyng",
        "PPSA99039": TITLE, "EVO PLAYER PRO": "PLEAZYNG", "EVO PLAYER": "PLEAZYNG",
        "EVO Player Pro": "Pleazyng", "EVO Player": "Pleazyng",
        "EVOPlayer-PS5": "Pleazyng-PS5", "evo-ps5": "plz-ps5",
        "EVO CLOSED UNEXPECTEDLY": "PLEAZYNG CLOSED UNEXPECTEDLY",
        "EVO crashed?": "Pleazyng closed?", "and EVO plays": "and Pleazyng plays",
        "EVO %s is available": "Pleazyng %s is available",
        "EVO PRO DECODER": "MEDIA ENGINE",
        "Start the jailbreak payload (Lapy JB or etaHEN), ": "Check homebrew services, ",
        "then relaunch EVO": "then relaunch Pleazyng",
        "Report it on GitHub, filled in for you": "Review a GitHub issue draft",
        "Attach the file to your report on GitHub or Discord, and say what you did just before the problem.":
            "Remove any private details before sharing. Attaching the log is optional.",
        "v0.11.0</": f"v{version}</",
    }
    for path in app.rglob("*"):
        if path.suffix not in {".c", ".cpp", ".h", ".hpp", ".rml", ".rcss"} or path.is_symlink():
            continue
        if path.name == "evo_changelog.h":
            continue
        raw = path.read_bytes()
        updated = raw
        for old, new in renames.items():
            updated = updated.replace(old.encode(), new.encode())
        if path.name == "evo_hui_misc.cpp":
            updated = updated.replace(b"github.com/sainsaji/EVO-PLAYER-PS5", PROJECT.encode())
        if path.suffix == ".rml" or path.name == "SettingsScreen.cpp":
            updated = re.sub(rb"\bEVO\b", b"Pleazyng", updated)
            for label in (b"QUIT", b"CLOSE", b"OPEN"):
                updated = updated.replace(label + b" Pleazyng", label + b" PLEAZYNG")
            updated = updated.replace(b"Pleazyng UPDATED", b"PLEAZYNG UPDATED")
        if path.name == "evo_log_server.c":
            updated = updated.replace(b"EVO's log", b"Pleazyng's log").replace(b"if EVO crashed", b"if Pleazyng crashed")
        updated = updated.replace(b"Based on Pleazyng by sainsaji", b"Based on EVO Player by sainsaji")
        if path.suffix == ".rcss":
            updated = updated.replace(b"#06090e", b"#071527").replace(b"#ffcd00", b"#56d6ce")
        if raw != updated:
            path.write_bytes(updated)
    generate_localization(
        ROOT,
        app / "include/pleazyng/localization.hpp",
        extra_roots=(app / "ui_kit/src", app / "core/src/screens/SettingsScreen.cpp",
                     app / "assets/rml"),
    )
    # Make the on-device history distinguish our version from engine history.
    history = app / "include/evo_changelog.h"
    start = "static const evo_changelog_release EVO_CHANGELOG_RELEASES[] = {"
    before, after = history.read_text().split(start)
    history.write_text(before + '''static const evo_changelog_item PLEAZYNG_CHANGES[] = {
    { EVO_CL_NEW, "OPEN PLEX, JELLYFIN, EMBY, M3U AND XTREAM FROM HOME" },
    { EVO_CL_NEW, "TRIANGLE SWITCHES BETWEEN SOURCES AND LIBRARY" },
    { EVO_CL_NEW, "READ EPUB, TEXT, CBZ AND MAGAZINE LIBRARIES" },
    { EVO_CL_NEW, "PLAY MUSIC AND LOCAL AUDIOBOOKS" },
    { EVO_CL_NEW, "LISTEN TO PUBLIC RSS AND ATOM PODCASTS" },
    { EVO_CL_NEW, "USE SEERR AND CHECK PLEAZYNG LIFETIME ACCESS" },
    { EVO_CL_NEW, "SWITCH AUDIO BETWEEN TWO TO FOUR MULTIVIEW STREAMS" },
    { EVO_CL_NEW, "LAUNCH MOONLIGHT AND STEAM REMOTE PLAY" },
    { EVO_CL_NEW, "OPEN HELP, ABOUT AND ACCESSIBILITY IN SETTINGS" },
    { EVO_CL_VERSION, "BASED ON EVO PLAYER 0.14.5. OLDER ENTRIES DESCRIBE THE ENGINE." }
};

''' + start + '\n    { "' + version + '", "PLEAZYNG FOR PS5", "PLEAZYNG", PLEAZYNG_CHANGES, 10 },' + after)
    notices = app / "assets/licenses/pleazyng"
    notices.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(ROOT / "assets/licenses/ANVIL_MIT_LICENSE.txt", notices / "ANVIL_MIT_LICENSE.txt")
    for source, name in [(HERE / "NOTICE", "NOTICE"), (ROOT / "LICENSE", "GPL-3.0"),
                         (app / "NOTICE", "EVO-NOTICE"), (tree / "COPYRIGHT.md", "EVO-COPYRIGHT.md"),
                         (HERE / "lock.json", "components.json")]:
        shutil.copyfile(source, notices / name)
    for name in ("libarchive.txt", "libwebp.txt"):
        shutil.copyfile(HERE / "licenses" / name, notices / name)
    for source in (tree / "third_party/ps5-homebrew-ui").glob("LICENSE*"):
        if source.is_file():
            shutil.copyfile(source, notices / ("UI-" + source.name))
    artwork(app)
    music_bold_font(app)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("tree", type=Path)
    parser.add_argument("version")
    args = parser.parse_args()
    for path, rev in [(args.tree, LOCK["revision"]), (args.tree / "third_party/ps5-homebrew-ui", LOCK["ui_revision"])]:
        actual = subprocess.check_output(["git", "-C", path, "rev-parse", "HEAD"], text=True).strip()
        if actual != rev or subprocess.check_output(["git", "-C", path, "status", "--porcelain"]):
            raise SystemExit(f"Expected clean {path} at {rev}")
    adapt(args.tree, args.version)
