"""Read the Pleazyng TV design constants directly from the application."""
from pathlib import Path
import json
import re

ROOT = Path(__file__).resolve().parents[1]
THEME = ROOT / "lib/ng/tv/theme"
LIBRARY_VIEW = ROOT / "lib/ng/tv/library/ng_library_view.dart"


def extract_constructor(source):
    match = re.search(r"const NgTokens\(\{(.*?)\}\)", source, re.DOTALL)
    if not match:
        raise ValueError("Missing NgTokens constructor")
    return match.group(1)


def music_directory():
    """Read the provider-owned music handoffs, without adding playback routes."""
    source = (ROOT / "lib/services/external_access_directory.dart").read_text()
    destinations = []
    for block in re.findall(r"^    ExternalAccessDestination\(\n(.*?)^    \),", source, re.M | re.S):
        if "category: ExternalAccessCategory.music," not in block:
            continue
        fields = dict(re.findall(r"^      (\w+): '([^']+)',", block, re.M))
        if set(re.findall(r"^      (\w+):", block, re.M)) - {
                "id", "name", "category", "host", "path", "queryParameter", "titleInPath"}:
            raise ValueError("Review new music destination constraints before exporting")
        path_title = "titleInPath: true," in block
        if path_title == ("queryParameter" in fields):
            raise ValueError("Expected one music search route")
        entry = [fields[k] for k in ("id", "name", "host", "path")] + [fields.get("queryParameter", "")]
        if not re.fullmatch(r"[a-z0-9.-]+", entry[2]) or not re.fullmatch(r"/[a-zA-Z0-9/-]*", entry[3]):
            raise ValueError("Unknown music destination")
        destinations.append(entry)
    if not destinations or len({row[0] for row in destinations}) != len(destinations):
        raise ValueError("Missing or duplicate Flutter music destinations")
    return destinations


def generate(out):
    palette = (THEME / "ng_obsidian.dart").read_text()
    tokens = (THEME / "ng_tokens.dart").read_text()
    # NgFocusStyle.cardGap is the focus ring inset. Home shelves use the
    # distinct NgTokens.cardGap from the layout constructor below it.
    typography = tokens
    tokens = extract_constructor(tokens)
    navigation = (ROOT / "lib/navigation/navigation_tabs.dart").read_text()
    lines = ["// Generated from the Flutter TV design and navigation sources.",
             "#pragma once", "namespace plztv {"]
    def extract(source, pattern, name):
        match = re.search(pattern, source)
        if not match:
            raise ValueError(f"Missing TV design constant {name}")
        return match.group(1)

    kit = (ROOT / "lib/ng/tv/kit/ng_kit_theme.dart").read_text()
    tones = re.findall(r"Color\(0xFF([0-9A-Fa-f]{6})\)", kit.split("avatarTones = [", 1)[1].split("];", 1)[0])
    if len(tones) != 8:
        raise ValueError("Check the profile avatar palette and ID mapping")
    lines.append("inline constexpr unsigned profileColors[]={" + ",".join("0x" + t for t in tones) + "};")
    picker = (ROOT / "lib/ng/tv/onboarding/ng_profiles.dart").read_text()
    for name in ("pitchX", "pitchY", "gridTop"):
        value = float(extract(picker, rf"{name} = (\d+)", name))
        lines.append(f"inline constexpr float profile_{name}={value}f*1.6f;")
    settings = (ROOT / "lib/ng/tv/settings/ng_settings.dart").read_text()
    dimensions = {
        "settingsCategoryLeft": r"left: (\d+) - _left,\s+top: \d+,\s+width:",
        "settingsCategoryTop": r"left: \d+ - _left,\s+top: (\d+),\s+width:",
        "settingsCategoryWidth": r"left: \d+ - _left,\s+top: \d+,\s+width: (\d+),",
        "settingsCategoryHeight": r"small: true,\s+height: (\d+),\s+width:",
        "settingsDivider": r"left: (\d+) - _left,\s+top: 0,",
        "settingsPaneLeft": r"left: (\d+) - _left,\s+top: \d+,\s+right:",
        "settingsRightInset": r"left: \d+ - _left,\s+top: \d+,\s+right: (\d+),",
    }
    for name, pattern in dimensions.items():
        size = extract(settings, pattern, name)
        lines.append(f"inline constexpr float {name}={float(size)}f*1.6f;")
    top = extract(settings, r"left: \d+ - _left,\s+top: (\d+),\s+right:", "paneTop")
    offset = extract(settings, r"paneTitle\)\),\s+Positioned\(\s+left: 0,\s+top: (\d+)", "rowsTop")
    lines.append(f"inline constexpr float settingsTop={float(top) + float(offset)}f*1.6f;")

    more = (ROOT / "lib/ng/tv/player/ng_player_more.dart").read_text()
    kit = (ROOT / "lib/ng/tv/kit/ng_kit_theme.dart").read_text()
    player_width = extract(more, r"static const double width = ([\d.]+);", "NgMoreSheet.width")
    lines.append(f"inline constexpr float playerSheetWidth={float(player_width)}f*1.6f;")
    surface = extract(kit, r"Color playerSurface = Color\(0xFF([\da-fA-F]{6})\)", "playerSurface")
    dim = extract(kit, r"Color sheetDim = Color\(0x([\da-fA-F]{8})\)", "sheetDim")
    lines.append(f"inline constexpr unsigned playerSurface=0x{surface};")
    lines.append(f"inline constexpr unsigned sheetDim=0x{dim[2:]};")
    lines.append(f"inline constexpr float sheetDimOpacity={int(dim[:2],16)}.f/255.f;")
    settle = (ROOT / "lib/ng/tv/kit/ng_tab_settle.dart").read_text()
    ms = extract(settle, r"ngTabSettle = Duration\(milliseconds: (\d+)\)", "ngTabSettle")
    lines.append(f"inline constexpr int tabSettleMs={int(ms)};")
    surfaces = (ROOT / "lib/ng/tv/widgets/ng_surfaces.dart").read_text()
    tab = surfaces.split("class NgTab extends StatelessWidget {", 1)[1].split("class NgKey ", 1)[0]
    for name, source, pattern in (
        ("tabHeight", tab, r"AnimatedContainer\(\s*duration: tokens.focusMove,\s*height: ([\d.]+),"),
        ("tabPadding", tab, r"EdgeInsets.symmetric\(horizontal: ([\d.]+)\)"),
        ("tabLineGap", tab, r"const SizedBox\(height: ([\d.]+)\)"),
        ("tabLineWidth", tab, r"child: Container\(\s*width: ([\d.]+),"),
        ("tabLineHeight", tab, r"child: Container\(\s*width: [\d.]+,\s*height: ([\d.]+),"),
        ("tabLabelSize", typography, r"TextStyle tabLabel[^\n]+=> text\(\s*([\d.]+),"),
    ):
        metric = extract(source, pattern, name)
        lines.append(f"inline constexpr float {name}={float(metric)}f*1.6f;")
    speakers = (ROOT / "lib/ng/tv/music/ng_speakers_panel.dart").read_text()
    sheets = (ROOT / "lib/ng/tv/kit/ng_overlays.dart").read_text()
    capsule = (ROOT / "lib/ng/tv/kit/ng_capsule.dart").read_text()
    for name, source, pattern in (
        ("speakerWidth", speakers, r"static const double width = ([\d.]+);"),
        ("sheetInset", sheets, r"Positioned\(left: ([\d.]+), right: [\d.]+, top: top \+ 4, bottom: 12"),
        ("sheetRowGap", sheets, r"this.gap = ([\d.]+),"),
        ("sheetRowRadius", capsule, r"static const double restRadius = ([\d.]+);"),
    ):
        raw = extract(source, pattern, name)
        lines.append(f"inline constexpr float {name}={float(raw)}f*1.6f;")
    fill = extract(capsule, r"Color focusFill = Color\(0xFF([\da-fA-F]{6})\)", "focusFill")
    lines.append(f"inline constexpr unsigned sheetFocusFill=0x{fill};")
    music = (ROOT / "lib/ng/tv/music/ng_player_page.dart").read_text()
    for name in ("left", "cover", "rightLeft", "artLeft", "artTop", "art", "textLeft", "textRight", "rowTop", "ctl"):
        raw = extract(music, rf"static const double _{name} = ([\d.]+);", name)
        lines.append(f"inline constexpr float music{name[0].upper()}{name[1:]}={float(raw)}f*1.6f;")
    guide = (ROOT / "lib/ng/tv/livetv/ng_livetv_guide.dart").read_text()
    for name in ("channelWidth", "rowHeight", "rowGap", "rulerHeight", "stripHeight", "minutesVisible"):
        raw = extract(guide, rf"static const double {name} = ([\d.]+);", name)
        unit = "" if name == "minutesVisible" else "*1.6f"
        lines.append(f"inline constexpr float guide{name[0].upper()}{name[1:]}={float(raw)}f{unit};")
    for name in ("canvas", "platinum", "platinumBright", "textBody", "textSecondary",
                 "textTertiary", "textQuiet", "neutralAccent"):
        color = extract(palette, rf"Color {name} = Color\(0xFF([\da-fA-F]{{6}})\)", name)
        lines.append(f"inline constexpr unsigned {name}=0x{color};")
    for name in ("restBrightness", "focusScale", "focusRingGap", "focusRingWidth",
                 "focusRingAlpha", "glassBorder", "leadInset"):
        value = extract(palette, rf"double {name} = ([\d.]+);", name)
        lines.append(f"inline constexpr float {name}={float(value)}f;")
    for name in ("railToggle", "heroCrossfade", "focusMove", "rowScroll"):
        ms = extract(tokens, rf"this\.{name} = const Duration\(milliseconds: (\d+)\)", name)
        lines.append(f"inline constexpr float {name}={int(ms)/1000}f;")
    # TV widgets use a 1200-wide logical canvas. The native renderer uses 1920.
    for name in ("contentLeft", "contentRightInset", "railSheetLeft", "railSheetInset", "railSheetRadius",
                 "railOpenWidth", "railRestWidth", "railMarkSize", "railIconSize", "railRowHeight",
                 "tabFocusRadius", "rowRadius", "tallRowRadius", "keyRadius", "panelRadius",
                 "heroTitleSize", "heroArtHeight", "heroHeight", "gridRowPitch", "captionGap", "posterRadius", "cardGap", "landscapeRadius", "buttonHeight"):
        size = extract(tokens, rf"this\.{name} = ([\d.]+),", name)
        lines.append(f"inline constexpr float {name}={float(size)}f*1.6f;")
    for name in ("heroInterval", "heroIdle"):
        seconds = extract(tokens, rf"this\.{name} = const Duration\(seconds: (\d+)\)", name)
        lines.append(f"inline constexpr int {name}={int(seconds)};")
    for name in ("gridColumns", "heroCycles"):
        value = int(extract(tokens, rf"this\.{name} = (\d+),", name))
        if not 1 <= value <= 20:
            raise ValueError(f"Invalid TV setting {name}")
        lines.append(f"inline constexpr int {name}={value};")
    for name in ("gridPosterSize", "landscapeSize", "posterSize"):
        for axis, pattern in (("Width", r"([\d.]+), "), ("Height", r"[\d.]+, ([\d.]+)\)")):
            size = extract(tokens, rf"this\.{name} = const Size\({pattern}", name)
            lines.append(f"inline constexpr float {name}{axis}={float(size)}f*1.6f;")
    density = extract(LIBRARY_VIEW.read_text(),
                      r"double ngScaleOfDensity\(.*?\) => switch \(.*?\) \{([^}]+)\}", "ngScaleOfDensity")
    steps = re.findall(r"([0-9]+|_) => ([0-9]+\.[0-9]+),", density)
    scales = dict(steps)
    if len(steps) != 5 or set(scales) != {"1", "2", "_", "4", "5"}:
        raise ValueError("Unexpected TV poster density steps")
    lines.append("inline constexpr float posterScales[]={" +
                 ",".join(f"{scales[key]}f" for key in ("1", "2", "_", "4", "5")) + "};")
    section = extract(navigation, r"const startupSectionTabs = \[([^\]]+)\]", "startupSectionTabs")
    startup = re.findall(r"NavigationTabId\.(\w+)", section)
    if not startup or len(set(startup)) != len(startup):
        raise ValueError("Invalid startup section list")
    lines.extend(["struct MusicDestination {const char *id,*name,*host,*path,*parameter;};",
                  "inline constexpr MusicDestination musicDestinations[]={"])
    for fields in music_directory():
        lines.append("    {" + ",".join(map(json.dumps, fields)) + "},")
    lines.append("};")
    lines.extend(['inline constexpr const char *startup[]={' + ','.join(f'"{s}"' for s in startup) + '};', '}'])
    out.write_text("\n".join(lines) + "\n")
