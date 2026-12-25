"""Read the Pleazyng TV design constants directly from the application."""
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[1]
THEME = ROOT / "lib/ng/tv/theme"
LIBRARY_VIEW = ROOT / "lib/ng/tv/library/ng_library_view.dart"


def extract_constructor(source):
    match = re.search(r"const NgTokens\(\{(.*?)\}\)", source, re.DOTALL)
    if not match:
        raise ValueError("Missing NgTokens constructor")
    return match.group(1)


def generate(out):
    palette = (THEME / "ng_obsidian.dart").read_text()
    tokens = (THEME / "ng_tokens.dart").read_text()
    # NgFocusStyle.cardGap is the focus ring inset. Home shelves use the
    # distinct NgTokens.cardGap from the layout constructor below it.
    tokens = extract_constructor(tokens)
    navigation = (ROOT / "lib/navigation/navigation_tabs.dart").read_text()
    lines = ["// Generated from the Flutter TV design and navigation sources.",
             "#pragma once", "namespace plztv {"]
    def extract(source, pattern, name):
        match = re.search(pattern, source)
        if not match:
            raise ValueError(f"Missing TV design constant {name}")
        return match.group(1)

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
    lines.extend(['inline constexpr const char *startup[]={' + ','.join(f'"{s}"' for s in startup) + '};', '}'])
    out.write_text("\n".join(lines) + "\n")
