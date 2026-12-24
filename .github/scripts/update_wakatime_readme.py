#!/usr/bin/env python3

from __future__ import annotations

import base64
import colorsys
import datetime
from dataclasses import dataclass
import html
import json
import math
import re
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path
from typing import Any

ROOT = Path(__file__).resolve().parents[2]
README_PATH = ROOT / "README.md"
CHART_DIR = ROOT / ".github" / "wakatime"
CHART_DIR.mkdir(parents=True, exist_ok=True)
SITE_ICONS = ROOT / "Site" / "Icons.lean"
# Logos the site build found in icon libraries for names Site/Icons.lean does
# not cover (Site/IconFinder.lean writes it; this script only reads it).
ICONS_LOCK = ROOT / "icons.lock.json"

BASE_URL = "https://wakatime.com/share/@Sierra117/"
ENDPOINTS = {
    "summary": "ca964aaa-fcd3-4f9b-ad9b-855b90cb5ae4.json",
    "languages": "bb9729ad-9cb3-4d6c-b912-359e136ed48a.json",
    "editors": "7cab5d5a-187a-4687-9e05-db05c975bf68.json",
    "os": "8bb890bb-0128-4bb0-adaa-def4d63aa689.json",
    "categories": "bdfc68ea-2e02-4fef-8870-5f648645152a.json",
}
IGNORED_ITEM_NAMES = {"Other", "Unknown"}
# Languages and editors are only charted once they cross one hour of use.
MIN_LISTED_SECONDS = 3600
ALIASED_ITEM_NAMES = {
    "Antigravity Desktop": "Antigravity",
    "Browser": "Brave",
    "Git Config": "Git",
    "Unknown Editor": "Ghost Mode",
    "Other": "Unmapped Runtime",
    "Unknown": "Unmapped Runtime",
    "Unknown Language": "Unmapped Runtime",
}
LANGUAGE_COLORS = {
    "python": "#3572A5",
    "javascript": "#f1e05a",
    "typescript": "#3178C6",
    "html": "#e34c26",
    "css": "#563d7c",
    "java": "#b07219",
    "c": "#555555",
    "c++": "#f34b7d",
    "go": "#00ADD8",
    "markdown": "#083fa1",
    "xml": "#0060ac",
    "json": "#f0db4f",
    "yaml": "#cb171e",
    "bash": "#89e051",
    "shell": "#89e051",
    "ruby": "#701516",
    "rust": "#dea584",
    "swift": "#ffac45",
    "php": "#4F5D95",
    "kotlin": "#7F52FF",
    "dart": "#00B4AB",
    "csharp": "#178600",
    "sql": "#e38c00",
    "dockerfile": "#2496ED",
    "makefile": "#427819",
    "tex": "#5d87bf",
    "jsx": "#61dafb",
    "tsx": "#3178C6",
    "vue": "#41B883",
}
EDITOR_COLORS = {
    "vscode": "#007ACC",
    "visual studio code": "#007ACC",
    "vs code": "#007ACC",
    "firefox": "#FF7139",
    "chrome": "#4285F4",
    "android studio": "#3DDC84",
    "antigravity": "#8ecae6",
    "atom": "#A3A3A3",
    "bash": "#4EAA25",
    "brave": "#FB542B",
    "codex vscode": "#10A37F",
    "eclipse": "#7F5AF0",
    "google calendar": "#FBBC04",
    "histre": "#E377C2",
    "intellij idea": "#FE315D",
    "idea": "#FE315D",
    "pycharm": "#21D789",
    "clion": "#14C9A5",
    "sublime text": "#FF9800",
    "webstorm": "#07C3F2",
    "zed": "#084CCF",
    "zoom": "#0B5CFF",
    "vim": "#019733",
    "neovim": "#57A143",
    "emacs": "#7F5AF0",
    "terminal": "#1F2937",
    "android": "#3DDC84",
    "windows terminal": "#00AEEF",
}


# CSS animations play when GitHub shows the SVG through <img> (scripts don't).
# Each animated element sets its own animation-delay so rows stagger in. The
# "both" fill mode hides an element until its delay ends, and reduced motion
# turns every animation off, which leaves the chart drawn in its final state.
EASE = "cubic-bezier(.2,.7,.2,1)"
ANIMATION_STYLE = f"""<style>
@keyframes fade-up {{ from {{ opacity: 0; transform: translateY(10px); }} to {{ opacity: 1; transform: none; }} }}
@keyframes fade-in {{ from {{ opacity: 0; }} to {{ opacity: 1; }} }}
@keyframes grow-x {{ from {{ transform: scaleX(0); }} to {{ transform: scaleX(1); }} }}
@keyframes grow-y {{ from {{ transform: scaleY(0); }} to {{ transform: scaleY(1); }} }}
.fade-up {{ animation: fade-up .7s {EASE} both; }}
.fade-in {{ animation: fade-in .6s ease-out both; }}
.grow-x {{ transform-box: fill-box; transform-origin: left center; animation: grow-x .9s {EASE} both; }}
.grow-y {{ transform-box: fill-box; transform-origin: center bottom; animation: grow-y .9s {EASE} both; }}
text {{ font-variant-numeric: tabular-nums; }}
@keyframes roll {{ from {{ transform: translateY(0); }} }}
.roll {{ animation: roll 1.6s cubic-bezier(.15,.85,.25,1) both; }}
/* Ongoing effects, one per card. Each rests invisible (or still), so with
   reduced motion they simply aren't there. */
@keyframes pulse {{ 0%, 100% {{ opacity: 0; }} 50% {{ opacity: 1; }} }}
.pulse {{ opacity: 0; animation: pulse 4.5s ease-in-out 1.2s infinite; }}
@keyframes glint {{ 0% {{ opacity: 0; }} 5% {{ opacity: .4; }} 14%, 100% {{ opacity: 0; }} }}
.glint {{ opacity: 0; animation: glint 7s ease-in-out infinite; }}
@keyframes rise {{ 0% {{ opacity: 0; transform: translateY(0); }} 20% {{ opacity: .8; }} 100% {{ opacity: 0; transform: translateY(-150px); }} }}
.speck {{ opacity: 0; animation: rise 9s linear infinite; }}
@keyframes flow {{ to {{ transform: translateX(28px); }} }}
@keyframes spin {{ to {{ transform: rotate(360deg); }} }}
/* One clockwise turn a minute, like a second hand. */
.spin {{ transform-box: view-box; animation: spin 60s linear 1.8s infinite; }}
.flow {{ animation: flow 2.8s linear infinite; }}
@media (prefers-reduced-motion: reduce) {{ * {{ animation: none !important; }} }}
</style>"""


def delay(seconds: float) -> str:
    return f'style="animation-delay:{seconds:.2f}s"'


@dataclass(frozen=True)
class Theme:
    """Neutral colours for one GitHub theme, and how far to tone the accents.

    The neutrals are GitHub's own (Primer) values, so the cards sit in its UI
    as if they were part of it. ``band`` is the lightness range brand colours
    are pulled into: light pastels for the dark theme, deeper shades for the
    light one so they hold up on white.
    """
    suffix: str
    panel: str
    tile: str
    track: str
    grid: str
    text: str
    strong: str
    muted: str
    subtle: str
    tint: float
    band: tuple[float, float]
    max_saturation: float
    tone_accents: bool


DARK = Theme("", panel="#161b22", tile="#0d1117", track="#21262d", grid="#30363d", text="#e6edf3", strong="#f0f6fc",
             muted="#9198a1", subtle="#6e7681", tint=0.18, band=(0.58, 0.72), max_saturation=0.68, tone_accents=False)
LIGHT = Theme("-light", panel="#f6f8fa", tile="#ffffff", track="#e6eaef", grid="#d0d7de", text="#1f2328", strong="#1f2328",
              muted="#59636e", subtle="#818b98", tint=0.14, band=(0.40, 0.52), max_saturation=0.65, tone_accents=True)
# The theme being drawn. build_markdown_block() sets it before each pass.
THEME = DARK


def soften(color: str) -> str:
    """Pull a brand colour into the soft palette the cards use: same hue, but
    saturation capped and lightness kept in a band that reads well on the dark
    cards. Neon (Ada's #02F88C) calms down, and colours too dark to see (Lua's
    navy, C's #555) lighten. Greys stay grey.
    """
    value = color.lstrip("#")
    if len(value) == 3:
        value = "".join(ch * 2 for ch in value)
    try:
        r, g, b = (int(value[i:i + 2], 16) / 255 for i in (0, 2, 4))
    except ValueError:
        return color
    hue, light, sat = colorsys.rgb_to_hls(r, g, b)
    low, high = THEME.band
    r, g, b = colorsys.hls_to_rgb(hue, min(max(light, low), high), min(sat, THEME.max_saturation))
    return "#{:02x}{:02x}{:02x}".format(*(round(c * 255) for c in (r, g, b)))


def tone(color: str) -> str:
    """An accent colour as the current theme shows it: as designed on dark,
    deepened on light."""
    return soften(color) if THEME.tone_accents else color


def get_brand_color(name: str, fallback: str, palette: dict[str, str]) -> str:
    key = name.strip().lower()
    for candidate in (key, key.replace("-", " ")):
        if candidate in palette:
            return palette[candidate]
    # Loose matching ("intellij idea" -> "idea") only between names of four or
    # more letters: shorter keys like "c" or "r" would match almost anything
    # (Objective-C took C's grey, R took a Markdown colour).
    for candidate, value in palette.items():
        if min(len(candidate), len(key)) >= 4 and (candidate in key or key in candidate):
            return value
    return fallback


def format_duration(total_seconds: float) -> str:
    total_seconds = max(0, int(total_seconds))
    hours = total_seconds // 3600
    minutes = (total_seconds % 3600) // 60
    secs = total_seconds % 60
    return f"{hours:02d}:{minutes:02d}:{secs:02d}"


NICE_MULTIPLIERS = (1, 1.25, 1.5, 2, 2.5, 3, 4, 5, 6, 7.5)


def log_axis_ceiling(max_value: float, fill_ratio: float = 0.92) -> float:
    """Smallest 'nice' value for the axis top keeping the tallest bar within ``fill_ratio``.

    Because the scale is logarithmic, a ceiling equal to the data max would make
    the top bar touch the top gridline. This picks the smallest nice value whose
    log position puts the tallest bar at or below ``fill_ratio`` of the plot,
    leaving headroom and delaying overshoot as the data grows.
    """
    if max_value <= 0:
        return 1.0
    log_max = math.log10(1 + max_value)
    base = 0.1
    while True:
        for mult in NICE_MULTIPLIERS:
            ceiling = base * mult
            if ceiling < max_value:
                continue
            fill = log_max / math.log10(1 + ceiling) if ceiling > 0 else 0
            if fill <= fill_ratio:
                return ceiling
        base *= 10


def log_scale_ticks(max_value: float, min_ratio_gap: float = 0.0) -> list[float]:
    """Return 'nice' tick values (1/2/5 progression) spanning a log scale.

    ``min_ratio_gap`` drops ticks that would land too close together once mapped
    onto the log axis, keeping the axis labels readable. The axis ceiling
    (``max_value``) is always included so the top of the scale is labelled.
    """
    if max_value <= 0:
        return []
    log_max = math.log10(1 + max_value)
    ticks: list[float] = []
    base = 0.1
    while base <= max_value * 1.0001:
        for mult in (1, 2, 5):
            value = base * mult
            if 0 < value <= max_value * 1.0001:
                ticks.append(value)
        base *= 10

    if not ticks or ticks[-1] < max_value * 0.9999:
        ticks.append(max_value)

    filtered: list[float] = []
    for value in ticks:
        ratio = math.log10(1 + value) / log_max if log_max else 0
        if not filtered:
            filtered.append(value)
            continue
        prev_ratio = math.log10(1 + filtered[-1]) / log_max if log_max else 0
        if ratio - prev_ratio >= min_ratio_gap:
            filtered.append(value)
    if filtered[-1] < max_value * 0.9999:
        filtered.append(max_value)
    return filtered


def clean_chart_items(items: list[dict[str, Any]], excluded_names: set[str] | None = None, min_seconds: float = 60) -> list[dict[str, Any]]:
    cleaned: list[dict[str, Any]] = []
    excluded = excluded_names or set()
    for item in items or []:
        if not isinstance(item, dict):
            continue
        name = str(item.get("name", "")).strip()
        if name in excluded or not name:
            continue
        if name in ALIASED_ITEM_NAMES:
            name = ALIASED_ITEM_NAMES[name]
        if name in IGNORED_ITEM_NAMES:
            continue
        if name.lower() == "unknown os":
            name = "Android"
        total_seconds = float(item.get("total_seconds", 0) or 0)
        cleaned.append({**item, "name": name, "total_seconds": total_seconds})
    # Add up names that the aliases made the same, busiest first so the merged
    # item keeps the colour of its larger part.
    merged: dict[str, dict[str, Any]] = {}
    for item in sorted(cleaned, key=lambda item: -item["total_seconds"]):
        if item["name"] in merged:
            merged[item["name"]]["total_seconds"] += item["total_seconds"]
        else:
            merged[item["name"]] = dict(item)
    # Filter out any item below the minimum (by default 0 min, i.e. < 60s)
    kept = [item for item in merged.values() if item["total_seconds"] >= min_seconds and int(item["total_seconds"] // 60) > 0]
    return sorted(kept, key=lambda item: str(item.get("name", "")).lower())


def fetch_json(url: str) -> dict[str, Any] | None:
    req = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0"})
    with urllib.request.urlopen(req, timeout=30) as response:
        text = response.read().decode("utf-8", "replace")

    cleaned = text
    if cleaned.startswith("[") or cleaned.startswith("{"):
        cleaned = re.sub(r"^[^{\[]*", "", cleaned)
        cleaned = re.sub(r"[^}\]]*$", "", cleaned)

    try:
        data = json.loads(cleaned)
    except json.JSONDecodeError as exc:
        raise RuntimeError(f"Invalid JSON from {url}: {exc}") from exc

    if isinstance(data, dict) and data.get("error"):
        return None
    return data


def save_svg(name: str, content: str) -> str:
    target = CHART_DIR / f"{name}.svg"
    target.write_text(content, encoding="utf-8")
    return f"./.github/wakatime/{name}.svg"


def create_pie_slice(cx: float, cy: float, outer_r: float, inner_r: float, start_angle: float, end_angle: float, color: str) -> str:
    start_rad = start_angle * 3.141592653589793 / 180.0
    end_rad = end_angle * 3.141592653589793 / 180.0

    x1_outer = cx + outer_r * math.cos(start_rad)
    y1_outer = cy + outer_r * math.sin(start_rad)
    x2_outer = cx + outer_r * math.cos(end_rad)
    y2_outer = cy + outer_r * math.sin(end_rad)

    x1_inner = cx + inner_r * math.cos(end_rad)
    y1_inner = cy + inner_r * math.sin(end_rad)
    x2_inner = cx + inner_r * math.cos(start_rad)
    y2_inner = cy + inner_r * math.sin(start_rad)

    large_arc = 1 if end_angle - start_angle > 180 else 0
    return (
        f'<path d="M {x1_outer} {y1_outer} '
        f'A {outer_r} {outer_r} 0 {large_arc} 1 {x2_outer} {y2_outer} '
        f'L {x1_inner} {y1_inner} '
        f'A {inner_r} {inner_r} 0 {large_arc} 0 {x2_inner} {y2_inner} Z" '
        f'fill="{color}" opacity="0.95" />'
    )


def load_site_brands() -> tuple[dict[str, dict[str, str]], list[dict[str, Any]]]:
    """Read the brand icons from the site's Site/Icons.lean (languageIcons,
    languageIconNames, editorBrands), so the README and the site show the same
    icons and a new icon only has to be added once. Each entry there is one
    line, which is what makes this regex reading safe.

    A missing or changed file is not fatal: the charts fall back to plain
    colour swatches.
    """
    lean_string = r'"((?:[^"\\]|\\.)*)"'

    def fields(entry: str) -> dict[str, str]:
        return {k: v.replace('\\"', '"').replace("\\\\", "\\") for k, v in re.findall(r"(\w+) := " + lean_string, entry)}

    try:
        text = SITE_ICONS.read_text(encoding="utf-8")

        def block(start: str) -> str:
            begin = text.index(start)
            return text[begin:text.index("\n]", begin)]

        icons = {}
        for key, entry in re.findall(r'^\s+\("(\w+)", \{(.*)\}\),?$', block("def languageIcons"), re.M):
            f = fields(entry)
            if f.get("path"):
                icons[key] = {"color": f["color"], "path": f["path"], "viewBox": f.get("viewBox", "0 0 24 24")}
        names = dict(re.findall(r'^\s+\(' + lean_string + r', "(\w+)"\),?$', block("def languageIconNames"), re.M))
        languages = {name: icons[key] for name, key in names.items() if key in icons}

        editors = []
        for keys, entry in re.findall(r"^\s+\(\[(.*?)\], \{(.*)\}\),?$", block("def editorBrands"), re.M):
            f = fields(entry)
            if f.get("path") or f.get("markup"):
                editors.append({**f, "match": re.findall(lean_string, keys), "viewBox": f.get("viewBox", "0 0 24 24")})
        if not languages or not editors:
            raise ValueError("no icons found")
        return languages, editors
    except (OSError, ValueError) as exc:
        print(f"warning: no brand icons from {SITE_ICONS.relative_to(ROOT)} ({exc}); using colour swatches", file=sys.stderr)
        return {}, []


LANGUAGE_BRANDS, EDITOR_BRANDS = load_site_brands()


def load_found_brands() -> dict[str, dict[str, dict[str, str]]]:
    """The logos in icons.lock.json, by kind and lower-case name. The
    hand-picked ones in Site/Icons.lean come first, as on the site."""
    try:
        data = json.loads(ICONS_LOCK.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return {}
    return {kind: {name: entry for name, entry in (data.get(kind) or {}).items() if entry}
            for kind in ("languages", "editors", "systems")}


FOUND_BRANDS = load_found_brands()
for _name, _entry in FOUND_BRANDS.get("languages", {}).items():
    LANGUAGE_BRANDS.setdefault(_name, _entry)
# Found editors match by whole name, after every hand-picked one.
EDITOR_BRANDS += [{**_entry, "match": [_name]} for _name, _entry in FOUND_BRANDS.get("editors", {}).items()]


def editor_brand(name: str) -> dict[str, Any] | None:
    key = name.lower()
    return next((brand for brand in EDITOR_BRANDS if any(m in key for m in brand["match"])), None)


def match_logo(brand: dict[str, Any] | None, usual_color: str) -> tuple[dict[str, Any] | None, str]:
    """Give a bar and its logo one colour.

    A coloured logo lends its colour (softened) to the bar. A monochrome logo
    (Rust, JSON, Markdown, Java... drawn white) would make a grey bar, so the
    item keeps its usual colour and the logo is drawn in it instead, as
    one-colour marks normally are. Returns the brand to draw and the bar colour.
    """
    if not brand:
        return None, soften(usual_color)
    # Judge by channel spread, not HLS saturation: near-white greys such as
    # #E5E7EB have a tiny spread but an inflated saturation.
    channels = [int(brand["color"].lstrip("#")[i:i + 2], 16) for i in (0, 2, 4)]
    if max(channels) - min(channels) >= 26:
        return brand, soften(brand["color"])
    bar = soften(usual_color)
    # Only a plain path can be recoloured; multi-colour markup keeps its own.
    return ({**brand, "color": bar} if brand.get("path") and not brand.get("markup") else brand), bar


def brand_icon(brand: dict[str, Any], x: float, y: float, size: float = 18) -> str:
    art = brand.get("markup") or f'<path d="{brand["path"]}" fill="{tone(brand["color"])}"/>'
    return f'<svg x="{x:.1f}" y="{y:.1f}" width="{size}" height="{size}" viewBox="{brand["viewBox"]}">{art}</svg>'


def initials_badge(name: str, x: float, y: float, size: float = 18) -> str:
    """Stand-in for a language with no brand icon: its initials, as the site does."""
    words = name.split()
    initials = "".join(word[0] for word in words[:2]) if len(words) > 1 else name[:2]
    return (
        f'<rect x="{x}" y="{y}" width="{size}" height="{size}" rx="4" fill="{THEME.track}"/>'
        f'<text x="{x + size / 2}" y="{y + size * 0.68:.1f}" fill="{THEME.muted}" font-size="{size * 0.45:.1f}" font-weight="800" text-anchor="middle">{html.escape(initials.upper())}</text>'
    )


CARD_ICONS = {
    # 16x16 line icons, stroked with the card's accent colour.
    "clock": '<circle cx="8" cy="8" r="6.5"/><path d="M8 4.5V8l2.5 1.8"/>',
    "bolt": '<path d="M9 1.5 3.5 9H8l-1 5.5L12.5 7H8z"/>',
    "calendar": '<rect x="1.5" y="3" width="13" height="11.5" rx="2"/><path d="M1.5 6.5h13M5 1.5v3M11 1.5v3"/>',
    "monitor": '<rect x="1.5" y="2" width="13" height="9.5" rx="1.5"/><path d="M5.5 14.5h5M8 11.5v3"/>',
    "code": '<path d="M5 4 1.5 8 5 12M11 4l3.5 4-3.5 4M9.5 2.5l-3 11"/>',
    "window": '<rect x="1.5" y="2" width="13" height="12" rx="2"/><path d="M1.5 5.5h13M4.5 8l2 1.5-2 1.5M8.5 11h3"/>',
    "gamepad": '<path d="M4.5 4.5h7a3.5 3.5 0 0 1 3.4 4.3l-.7 3a2 2 0 0 1-3.4.9L9.3 11H6.7l-1.5 1.7a2 2 0 0 1-3.4-.9l-.7-3A3.5 3.5 0 0 1 4.5 4.5z"/><path d="M5 7v2.5M3.75 8.25h2.5M10.5 7.6h.01M12 8.9h.01"/>',
    "layers": '<path d="M8 1.5 14.5 5 8 8.5 1.5 5z"/><path d="m1.5 8 6.5 3.5L14.5 8M1.5 11l6.5 3.5 6.5-3.5"/>',
}
CARD_X, CARD_TOP = 20, 10
# Where a card's content starts below its header.
CARD_HEADER = 58


def card(key: str, x0: float, top: float, w: float, h: float, accent: str, icon: str, title: str, content: str, meta: str = "", start: float = 0.1, glow: bool = False, backdrop: str = "") -> str:
    """A panel in the summary-card style: tinted corner glow, accent top edge
    and icon header. ``glow`` makes the border and corner tint breathe;
    ``backdrop`` is drawn behind the content, clipped to the card.
    """
    accent = tone(accent)
    radius = 14
    frame = f'x="{x0}" y="{top}" width="{w}" height="{h}" rx="{radius}"'
    glow_markup = (
        f'<rect class="pulse" {frame} fill="none" stroke="{accent}" stroke-width="10" stroke-opacity=".18"/>'
        f'<rect class="pulse" {frame} fill="url(#card-bg-{key})"/>'
        f'<rect class="pulse" {frame} fill="none" stroke="{accent}" stroke-width="1.5" stroke-opacity=".9"/>'
        if glow else ""
    )
    backdrop_markup = f'<g clip-path="url(#card-clip-{key})">{backdrop}</g>' if backdrop else ""
    meta_markup = (
        f'<text x="{x0 + w - 22}" y="{top + 35}" fill="{THEME.subtle}" font-size="11" font-weight="700" letter-spacing="1.4" text-anchor="end">{html.escape(meta.upper())}</text>'
        if meta else ""
    )
    return f'''<g class="fade-up" {delay(start)}>
    <defs>
      <linearGradient id="card-bg-{key}" gradientUnits="userSpaceOnUse" x1="{x0}" y1="{top}" x2="{x0 + 320}" y2="{top + 320}"><stop offset="0" stop-color="{accent}" stop-opacity="{THEME.tint}"/><stop offset=".6" stop-color="{accent}" stop-opacity="0"/></linearGradient>
      <clipPath id="card-clip-{key}"><rect {frame}/></clipPath>
    </defs>
    <rect {frame} fill="{THEME.panel}"/>
    <rect {frame} fill="url(#card-bg-{key})" stroke="{accent}" stroke-opacity=".35"/>
    {glow_markup}
    {backdrop_markup}
    <rect x="{x0}" y="{top}" width="{w}" height="3" fill="{accent}" clip-path="url(#card-clip-{key})"/>
    <g transform="translate({x0 + 22} {top + 22})" fill="none" stroke="{accent}" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round">{CARD_ICONS[icon]}</g>
    <text x="{x0 + 46}" y="{top + 35}" fill="{THEME.muted}" font-size="12" font-weight="700" letter-spacing="1.6">{html.escape(title.upper())}</text>
    {meta_markup}
    {content}
  </g>'''


def stat_tile(idx: int, x: float, y: float, w: float, h: float, accent: str, icon: str, label: str, tokens: list[tuple[str, str]], note: str) -> str:
    """A small stat panel with a rolling number, for stats folded into a card."""
    accent = tone(accent)
    number = odometer(tokens, x + 20, y + 66, idx, max_width=w - 40, size=30)
    return f'''<g class="fade-up" {delay(0.3 + idx * 0.12)}>
      <rect x="{x:.1f}" y="{y}" width="{w:.1f}" height="{h}" rx="10" fill="{THEME.tile}" fill-opacity=".55" stroke="{accent}" stroke-opacity=".25"/>
      <rect x="{x:.1f}" y="{y + 14}" width="3" height="{h - 28}" rx="1.5" fill="{accent}"/>
      <g transform="translate({x + 20:.1f} {y + 15})" fill="none" stroke="{accent}" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round">{CARD_ICONS[icon]}</g>
      <text x="{x + 44:.1f}" y="{y + 28}" fill="{THEME.muted}" font-size="11" font-weight="700" letter-spacing="1.5">{html.escape(label.upper())}</text>
      {number}
      <text x="{x + 20:.1f}" y="{y + h - 14}" fill="{THEME.muted}" font-size="12">{html.escape(note)}</text>
    </g>'''


def svg_document(width: float, height: float, body: str, extra_style: str = "") -> str:
    return f'''<svg xmlns="http://www.w3.org/2000/svg" width="{width}" height="{height:.0f}" viewBox="0 0 {width} {height:.0f}" font-family="sans-serif">
  {ANIMATION_STYLE}
  {extra_style}
  <rect width="100%" height="100%" fill="transparent"/>
  {body}
</svg>'''


def empty_chart(title: str, width: int, height: int) -> str:
    return f'''<svg xmlns="http://www.w3.org/2000/svg" width="{width}" height="{height}" viewBox="0 0 {width} {height}"><rect width="100%" height="100%" fill="{THEME.panel}" rx="12"/><text x="24" y="26" fill="{THEME.text}" font-size="16" font-family="sans-serif" font-weight="700">{html.escape(title)}</text></svg>'''


def plural(count: int, word: str) -> str:
    return f"{count} {word}{'' if count == 1 else 's'}"


def make_os_donut_chart(title: str, items: list[dict[str, Any]], width: int = 900, height: int = 220, total_tracked_seconds: float | None = None, summary: dict[str, Any] | None = None) -> str:
    data = clean_chart_items(items)
    if not data:
        return empty_chart(title, width, height)

    total = sum(float(item.get("total_seconds", 0) or 0) for item in data)
    largest = max(float(item.get("total_seconds", 0) or 0) for item in data)

    def os_color(name: str) -> str:
        normalized_name = name.lower()
        if "unix" in normalized_name:
            return "#aab8c5"
        if "android" in normalized_name:
            return "#3DDC84"
        if "linux" in normalized_name:
            return "#FCC624"
        if "mac" in normalized_name or "apple" in normalized_name:
            return "#e5e7eb"
        if "windows" in normalized_name:
            return "#00adef"
        return "#8ecae6"

    x0, top, w = CARD_X, CARD_TOP, width - 2 * CARD_X
    content_top = top + CARD_HEADER
    row_h = 40
    # The summary column needs room for two stat tiles.
    area_h = max(216 if summary else 190, len(data) * row_h)
    cx, cy, outer_r, inner_r = x0 + 128, content_top + area_h / 2, 84, 56
    legend_x, right = x0 + 262, x0 + w - 24
    # With the summary, the daily average and days on record take a narrow
    # column at the right, so every headline number is in this card.
    stats_w = 178 if summary else 0
    legend_right = right - stats_w - (26 if summary else 0)
    share_left, share_right = (legend_x + 128, legend_right - 112) if summary else (legend_x + 170, right - 130)
    rows_top = content_top + (area_h - len(data) * row_h) / 2

    slices = []
    legend = []
    start = 0.0
    for idx, item in enumerate(data):
        name = str(item.get("name", "Unknown"))
        value = float(item.get("total_seconds", 0) or 0)
        end = start + (value / total if total else 0) * 360
        color = soften(os_color(name))
        slices.append(create_pie_slice(cx, cy, outer_r, inner_r, start, end, color))
        start = end
        row_top = rows_top + idx * row_h
        baseline = row_top + 26
        share_w = max(4, (share_right - share_left) * (value / largest if largest else 0))
        legend.append(f'''<g class="fade-up" {delay(0.4 + idx * 0.12)}>
      {make_os_icon(name, legend_x, baseline - 19)}
      <text x="{legend_x + 32}" y="{baseline}" fill="{THEME.text}" font-size="18">{html.escape(name)}</text>
      <rect x="{share_left}" y="{row_top + 16}" width="{share_right - share_left}" height="8" rx="4" fill="{THEME.track}"/>
      <rect class="grow-x" {delay(0.55 + idx * 0.12)} x="{share_left}" y="{row_top + 16}" width="{share_w:.1f}" height="8" rx="4" fill="{color}"/>
      <text x="{legend_right}" y="{baseline}" fill="{THEME.strong}" font-size="17" font-weight="700" text-anchor="end">{format_duration(value)}</text>
    </g>''')

    stats = ""
    if summary:
        gt = summary.get("grand_total", {})
        range_data = summary.get("range", {})
        daily_minutes = int(float(gt.get("daily_average_including_other_language", 0) or 0) // 60)
        days = int(range_data.get("days_including_holidays", 0) or 0)
        start = str(range_data.get("start", "")).split("T")[0]
        try:
            since = datetime.date.fromisoformat(start).strftime("%-d %b %Y")
        except ValueError:
            since = start or "—"
        stats_x = right - stats_w
        tile_h = (area_h - 12) / 2
        stats = (
            f'<line x1="{stats_x - 13}" y1="{content_top}" x2="{stats_x - 13}" y2="{content_top + area_h}" stroke="{THEME.grid}" stroke-dasharray="2 4"/>'
            + stat_tile(1, stats_x, content_top, stats_w, tile_h, "#f0b64a", "bolt", "Daily average",
                        [(str(daily_minutes // 60), "big"), ("h", "unit"), (" ", "big"), (f"{daily_minutes % 60:02d}", "big"), ("m", "unit")], "per active day")
            + stat_tile(2, stats_x, content_top + tile_h + 12, stats_w, tile_h, "#9584ef", "calendar", "Days on record",
                        [(f"{days:,}", "big")], f"since {since}")
        )

    # The centre holds the whole tracked total (all OSes, from the summary feed
    # when it is available), the one place it appears in the README.
    tracked_hours = int((total_tracked_seconds if total_tracked_seconds else total) // 3600)
    centre_width = 2 * inner_r - 24
    centre_em = sum(0.6 if ch.isdigit() else 0.3 for ch in f"{tracked_hours:,}") + 0.31
    centre_size = min(24, centre_width / centre_em)
    centre = (
        odometer([(f"{tracked_hours:,}", "big"), ("h", "unit")], cx - centre_em * centre_size / 2, cy + 6, 0, max_width=centre_width, size=centre_size)
        + f'<text class="fade-in" {delay(0.9)} x="{cx}" y="{cy + 24}" fill="{THEME.subtle}" font-size="9" font-weight="700" letter-spacing="1.3" text-anchor="middle">TOTAL TRACKED</text>'
    )

    # The slices are revealed by a ring stroke that draws itself clockwise from
    # 3 o'clock, the same angle the first slice starts at.
    sweep_r = (outer_r + inner_r) / 2
    sweep_len = 2 * math.pi * sweep_r
    content = f'''<mask id="donut-sweep"><circle cx="{cx}" cy="{cy}" r="{sweep_r}" fill="none" stroke="#fff" stroke-width="{outer_r - inner_r + 4}" stroke-dasharray="{sweep_len:.2f}" style="stroke-dashoffset:0;animation:sweep 1.3s cubic-bezier(.65,0,.35,1) .3s both"/></mask>
    <circle cx="{cx}" cy="{cy}" r="{sweep_r}" fill="none" stroke="{THEME.track}" stroke-width="{outer_r - inner_r}"/>
    <g mask="url(#donut-sweep)"><g class="spin" style="transform-origin:{cx}px {cy}px">{''.join(slices)}</g></g>
    {centre}
    {''.join(legend)}
    {stats}'''
    card_h = CARD_HEADER + area_h + 22
    body = card("os", x0, top, w, card_h, "#71c98d", "monitor", title, content, meta=plural(len(data), "platform"), glow=True)
    return svg_document(width, top + card_h + CARD_TOP, body, f"<style>@keyframes sweep {{ from {{ stroke-dashoffset: {sweep_len:.2f}; }} }}</style>")


def make_bar_chart(title: str, items: list[dict[str, Any]], width: int = 900, height: int = 260, color: str = "#8ecae6", palette: dict[str, str] | None = None, excluded_names: set[str] | None = None, min_seconds: float = 60) -> str:
    data = clean_chart_items(items, excluded_names=excluded_names, min_seconds=min_seconds)
    if not data:
        return empty_chart(title, width, height)

    max_hours = max(float(item.get("total_seconds", 0) or 0) / 3600.0 for item in data)
    axis_hours = log_axis_ceiling(max_hours)
    log_axis_hours = math.log10(1 + axis_hours)
    x0, top, w = CARD_X, CARD_TOP, width - 2 * CARD_X
    icon_x = x0 + 22
    name_x = x0 + 50
    time_x = x0 + 300
    bar_left = x0 + 318
    bar_right = x0 + w - 30
    plot_top = top + CARD_HEADER + 42
    row_gap = 30
    row_height = 16

    tracks = []
    rows = []
    for idx, item in enumerate(data):
        value_seconds = float(item.get("total_seconds", 0) or 0)
        value_hours = value_seconds / 3600.0
        ratio = math.log10(1 + value_hours) / log_axis_hours if log_axis_hours else 0
        bar_width = max(10, ratio * (bar_right - bar_left))
        y = plot_top + idx * row_gap
        waka_color = str(item.get("color", "")).strip() or None
        fallback_color = waka_color or color
        usual_color = get_brand_color(str(item.get("name", "")), fallback_color, palette or {}) if palette else fallback_color
        row_delay = delay(0.3 + idx * 0.04)
        name = str(item.get("name", ""))
        brand, item_color = match_logo(LANGUAGE_BRANDS.get(name.lower()), usual_color)
        icon = brand_icon(brand, icon_x, y + 6) if brand else initials_badge(name, icon_x, y + 6)
        tracks.append(f'<rect x="{bar_left}" y="{y + 7}" width="{bar_right - bar_left}" height="{row_height}" rx="4" fill="{THEME.track}"/>')
        rows.append(f'''<rect class="grow-x" {row_delay} x="{bar_left}" y="{y + 7}" width="{bar_width:.1f}" height="{row_height}" fill="{item_color}" rx="4"/>
      <rect class="glint" style="animation-delay:{2.2 + idx * 0.07:.2f}s" x="{bar_left}" y="{y + 7}" width="{bar_width:.1f}" height="{row_height}" fill="#fff" rx="4"/>
      <g class="fade-in" {row_delay}>
        {icon}
        <text x="{name_x}" y="{y + 21}" fill="{THEME.text}" font-size="18">{html.escape(name)}</text>
        <text x="{time_x}" y="{y + 21}" fill="{THEME.strong}" font-size="17" font-weight="700" text-anchor="end">{format_duration(value_seconds)}</text>
      </g>''')

    plot_bottom = plot_top + len(data) * row_gap
    gridlines = []
    ticks = log_scale_ticks(axis_hours, min_ratio_gap=0.2)
    for index, tick in enumerate(ticks):
        ratio = math.log10(1 + tick) / log_axis_hours if log_axis_hours else 0
        x = bar_left + ratio * (bar_right - bar_left)
        anchor = "end" if index == len(ticks) - 1 else "middle"
        gridlines.append(f'<line x1="{x:.1f}" y1="{plot_top - 4}" x2="{x:.1f}" y2="{plot_bottom + 4}" stroke="{THEME.grid}" stroke-opacity=".6" stroke-dasharray="2 4"/>')
        for label_y in (plot_top - 14, plot_bottom + 24):
            gridlines.append(f'<text x="{x:.1f}" y="{label_y}" fill="{THEME.subtle}" font-size="13" font-weight="600" text-anchor="{anchor}">{tick:g}h</text>')

    # Tracks, then gridlines, then bars: the dashes show on the empty tracks
    # but never across a bar.
    content = f'''{''.join(tracks)}
    <g class="fade-in" {delay(0.2)}>{''.join(gridlines)}</g>
    {''.join(rows)}'''
    card_h = plot_bottom + 40 - top
    body = card("lang", x0, top, w, card_h, "#f04455", "code", title, content, meta=f"{len(data)} listed · 1 h or more · log scale")
    return svg_document(width, top + card_h + CARD_TOP, body)


def make_vertical_bar_legend_chart(title: str, items: list[dict[str, Any]], width: int = 900, height: int = 300, palette: dict[str, str] | None = None, excluded_names: set[str] | None = None, min_seconds: float = 60) -> str:
    data = clean_chart_items(items, excluded_names=excluded_names, min_seconds=min_seconds)
    if not data:
        return empty_chart(title, width, height)

    max_hours = max(float(item.get("total_seconds", 0) or 0) / 3600.0 for item in data)
    axis_hours = log_axis_ceiling(max_hours)
    log_axis_hours = math.log10(1 + axis_hours)
    x0, top, w = CARD_X, CARD_TOP, width - 2 * CARD_X
    chart_left = x0 + 78
    chart_right = x0 + w - 28
    plot_h = 170
    plot_bottom = top + CARD_HEADER + 18 + plot_h
    step = (chart_right - chart_left) / max(len(data), 1)
    bar_width = max(10, min(26, step * 0.7))

    def styled(item: dict[str, Any]) -> tuple[dict[str, Any] | None, str]:
        fallback = str(item.get("color", "")).strip() or "#8ecae6"
        usual = get_brand_color(str(item.get("name", "")), fallback, palette) if palette else fallback
        return match_logo(editor_brand(str(item.get("name", ""))), usual)

    bars = []
    for idx, item in enumerate(data):
        value = float(item.get("total_seconds", 0) or 0) / 3600.0
        ratio = math.log10(1 + value) / log_axis_hours if log_axis_hours else 0
        x = chart_left + idx * step + (step - bar_width) / 2
        bar_height = plot_h * ratio
        brand, color = styled(item)
        bars.append(f'<rect x="{x:.1f}" y="{plot_bottom - plot_h}" width="{bar_width:.1f}" height="{plot_h}" rx="6" fill="{THEME.track}"/>')
        bars.append(f'<rect class="grow-y" {delay(0.3 + idx * 0.05)} x="{x:.1f}" y="{plot_bottom - bar_height:.1f}" width="{bar_width:.1f}" height="{bar_height:.1f}" fill="{color}" rx="6"/>')
        center = x + bar_width / 2
        marker = brand_icon(brand, center - 9, plot_bottom + 10) if brand else f'<circle cx="{center:.1f}" cy="{plot_bottom + 19}" r="5" fill="{color}"/>'
        bars.append(f'<g class="fade-in" {delay(0.5 + idx * 0.05)}>{marker}</g>')

    gridlines = []
    for tick in log_scale_ticks(axis_hours, min_ratio_gap=0.12):
        ratio = math.log10(1 + tick) / log_axis_hours if log_axis_hours else 0
        y = plot_bottom - plot_h * ratio
        gridlines.append(f'<line x1="{chart_left}" y1="{y:.1f}" x2="{chart_right}" y2="{y:.1f}" stroke="{THEME.grid}" stroke-opacity=".6" stroke-dasharray="2 4"/>')
        gridlines.append(f'<text x="{chart_left - 10}" y="{y + 4:.1f}" fill="{THEME.subtle}" font-size="13" font-weight="600" text-anchor="end">{tick:g}h</text>')

    legend = []
    columns, col_w = 2, 392
    legend_top = plot_bottom + 58
    for idx, item in enumerate(data):
        x = x0 + 28 + (idx % columns) * (col_w + 20)
        row_y = legend_top + (idx // columns) * 34
        brand, color = styled(item)
        swatch = brand_icon(brand, x - 2, row_y - 2) if brand else f'<rect x="{x}" y="{row_y}" width="14" height="14" rx="4" fill="{color}"/>'
        legend.append(f'''<g class="fade-up" {delay(0.6 + idx * 0.04)}>
      {swatch}
      <text x="{x + 26}" y="{row_y + 13}" fill="{THEME.text}" font-size="18">{html.escape(str(item.get("name", ""))[:22])}</text>
      <text x="{x + col_w}" y="{row_y + 13}" fill="{THEME.strong}" font-size="17" font-weight="700" text-anchor="end">{format_duration(float(item.get("total_seconds", 0) or 0))}</text>
    </g>''')

    content = f'''<g class="fade-in" {delay(0.2)}>{''.join(gridlines)}</g>
    {''.join(bars)}
    {''.join(legend)}'''
    card_h = legend_top + math.ceil(len(data) / columns) * 34 + 6 - top
    # Positions come from fixed arithmetic, not randomness, so the SVG only
    # changes in git when the data does.
    speck_color = tone("#58a4e0")
    specks = "".join(
        f'<circle class="speck" cx="{x0 + 24 + (i * 97) % (w - 48)}" cy="{top + 70 + (i * 61) % (card_h - 90)}" r="{1.2 + (i % 3) * 0.6:.1f}" fill="{speck_color}" '
        f'style="animation-duration:{8 + (i * 5) % 6}s;animation-delay:-{(i * 1.3) % 8:.1f}s"/>'
        for i in range(22)
    )
    body = card("editors", x0, top, w, card_h, "#58a4e0", "window", title, content, meta=f"{len(data)} listed · 1 h or more · log scale", backdrop=specks)
    return svg_document(width, top + card_h + CARD_TOP, body)


def make_os_icon(name: str, x: float, y: float) -> str:
    normalized_name = name.lower()
    if "android" in normalized_name:
        artwork = '<path d="M18.4395 5.5586c-.675 1.1664-1.352 2.3318-2.0274 3.498-.0366-.0155-.0742-.0286-.1113-.043-1.8249-.6957-3.484-.8-4.42-.787-1.8551.0185-3.3544.4643-4.2597.8203-.084-.1494-1.7526-3.021-2.0215-3.4864a1.1451 1.1451 0 0 0-.1406-.1914c-.3312-.364-.9054-.4859-1.379-.203-.475.282-.7136.9361-.3886 1.5019 1.9466 3.3696-.0966-.2158 1.9473 3.3593.0172.031-.4946.2642-1.3926 1.0177C2.8987 12.176.452 14.772 0 18.9902h24c-.119-1.1108-.3686-2.099-.7461-3.0683-.7438-1.9118-1.8435-3.2928-2.7402-4.1836a12.1048 12.1048 0 0 0-2.1309-1.6875c.6594-1.122 1.312-2.2559 1.9649-3.3848.2077-.3615.1886-.7956-.0079-1.1191a1.1001 1.1001 0 0 0-.8515-.5332c-.5225-.0536-.9392.3128-1.0488.5449zm-.0391 8.461c.3944.5926.324 1.3306-.1563 1.6503-.4799.3197-1.188.0985-1.582-.4941-.394-.5927-.324-1.3307.1563-1.6504.4727-.315 1.1812-.1086 1.582.4941zM7.207 13.5273c.4803.3197.5503 1.0577.1563 1.6504-.394.5926-1.1038.8138-1.584.4941-.48-.3197-.5503-1.0577-.1563-1.6504.4008-.6021 1.1087-.8106 1.584-.4941z" fill="#3DDC84"/>'
    elif "linux" in normalized_name:
        artwork = '<path d="M12.504 0c-.155 0-.315.008-.48.021-4.226.333-3.105 4.807-3.17 6.298-.076 1.092-.3 1.953-1.05 3.02-.885 1.051-2.127 2.75-2.716 4.521-.278.832-.41 1.684-.287 2.489a.424.424 0 0 0-.11.135c-.26.268-.45.6-.663.839-.199.199-.485.267-.797.4-.313.136-.658.269-.864.68-.09.189-.136.394-.132.602 0 .199.027.4.055.536.058.399.116.728.04.97-.249.68-.28 1.145-.106 1.484.174.334.535.47.94.601.81.2 1.91.135 2.774.6.926.466 1.866.67 2.616.47.526-.116.97-.464 1.208-.946.587-.003 1.23-.269 2.26-.334.699-.058 1.574.267 2.577.2.025.134.063.198.114.333l.003.003c.391.778 1.113 1.132 1.884 1.071.771-.06 1.592-.536 2.257-1.306.631-.765 1.683-1.084 2.378-1.503.348-.199.629-.469.649-.853.023-.4-.2-.811-.714-1.376v-.097l-.003-.003c-.17-.2-.25-.535-.338-.926-.085-.401-.182-.786-.492-1.046h-.003c-.059-.054-.123-.067-.188-.135a.357.357 0 0 0-.19-.064c.431-1.278.264-2.55-.173-3.694-.533-1.41-1.465-2.638-2.175-3.483-.796-1.005-1.576-1.957-1.56-3.368.026-2.152.236-6.133-3.544-6.139zm.529 3.405h.013c.213 0 .396.062.584.198.19.135.33.332.438.533.105.259.158.459.166.724 0-.02.006-.04.006-.06v.105a.086.086 0 0 1-.004-.021l-.004-.024a1.807 1.807 0 0 1-.15.706.953.953 0 0 1-.213.335.71.71 0 0 0-.088-.042c-.104-.045-.198-.064-.284-.133a1.312 1.312 0 0 0-.22-.066c.05-.06.146-.133.183-.198.053-.128.082-.264.088-.402v-.02a1.21 1.21 0 0 0-.061-.4c-.045-.134-.101-.2-.183-.333-.084-.066-.167-.132-.267-.132h-.016c-.093 0-.176.03-.262.132a.8.8 0 0 0-.205.334 1.18 1.18 0 0 0-.09.4v.019c.002.089.008.179.02.267-.193-.067-.438-.135-.607-.202a1.635 1.635 0 0 1-.018-.2v-.02a1.772 1.772 0 0 1 .15-.768c.082-.22.232-.406.43-.533a.985.985 0 0 1 .594-.2zm-2.962.059h.036c.142 0 .27.048.399.135.146.129.264.288.344.465.09.199.14.4.153.667v.004c.007.134.006.2-.002.266v.08c-.03.007-.056.018-.083.024-.152.055-.274.135-.393.2.012-.09.013-.18.003-.267v-.015c-.012-.133-.04-.2-.082-.333a.613.613 0 0 0-.166-.267.248.248 0 0 0-.183-.064h-.021c-.071.006-.13.04-.186.132a.552.552 0 0 0-.12.27.944.944 0 0 0-.023.33v.015c.012.135.037.2.08.334.046.134.098.2.166.268.01.009.02.018.034.024-.07.057-.117.07-.176.136a.304.304 0 0 1-.131.068 2.62 2.62 0 0 1-.275-.402 1.772 1.772 0 0 1-.155-.667 1.759 1.759 0 0 1 .08-.668 1.43 1.43 0 0 1 .283-.535c.128-.133.26-.2.418-.2zm1.37 1.706c.332 0 .733.065 1.216.399.293.2.523.269 1.052.468h.003c.255.136.405.266.478.399v-.131a.571.571 0 0 1 .016.47c-.123.31-.516.643-1.063.842v.002c-.268.135-.501.333-.775.465-.276.135-.588.292-1.012.267a1.139 1.139 0 0 1-.448-.067 3.566 3.566 0 0 1-.322-.198c-.195-.135-.363-.332-.612-.465v-.005h-.005c-.4-.246-.616-.512-.686-.71-.07-.268-.005-.47.193-.6.224-.135.38-.271.483-.336.104-.074.143-.102.176-.131h.002v-.003c.169-.202.436-.47.839-.601.139-.036.294-.065.466-.065zm2.8 2.142c.358 1.417 1.196 3.475 1.735 4.473.286.534.855 1.659 1.102 3.024.156-.005.33.018.513.064.646-1.671-.546-3.467-1.089-3.966-.22-.2-.232-.335-.123-.335.59.534 1.365 1.572 1.646 2.757.13.535.16 1.104.021 1.67.067.028.135.06.205.067 1.032.534 1.413.938 1.23 1.537v-.043c-.06-.003-.12 0-.18 0h-.016c.151-.467-.182-.825-1.065-1.224-.915-.4-1.646-.336-1.77.465-.008.043-.013.066-.018.135-.068.023-.139.053-.209.064-.43.268-.662.669-.793 1.187-.13.533-.17 1.156-.205 1.869v.003c-.02.334-.17.838-.319 1.35-1.5 1.072-3.58 1.538-5.348.334a2.645 2.645 0 0 0-.402-.533 1.45 1.45 0 0 0-.275-.333c.182 0 .338-.03.465-.067a.615.615 0 0 0 .314-.334c.108-.267 0-.697-.345-1.163-.345-.467-.931-.995-1.788-1.521-.63-.4-.986-.87-1.15-1.396-.165-.534-.143-1.085-.015-1.645.245-1.07.873-2.11 1.274-2.763.107-.065.037.135-.408.974-.396.751-1.14 2.497-.122 3.854a8.123 8.123 0 0 1 .647-2.876c.564-1.278 1.743-3.504 1.836-5.268.048.036.217.135.289.202.218.133.38.333.59.465.21.201.477.335.876.335.039.003.075.006.11.006.412 0 .73-.134.997-.268.29-.134.52-.334.74-.4h.005c.467-.135.835-.402 1.044-.7zm2.185 8.958c.037.6.343 1.245.882 1.377.588.134 1.434-.333 1.791-.765l.211-.01c.315-.007.577.01.847.268l.003.003c.208.199.305.53.391.876.085.4.154.78.409 1.066.486.527.645.906.636 1.14l.003-.007v.018l-.003-.012c-.015.262-.185.396-.498.595-.63.401-1.746.712-2.457 1.57-.618.737-1.37 1.14-2.036 1.191-.664.053-1.237-.2-1.574-.898l-.005-.003c-.21-.4-.12-1.025.056-1.69.176-.668.428-1.344.463-1.897.037-.714.076-1.335.195-1.814.12-.465.308-.797.641-.984l.045-.022zm-10.814.049h.01c.053 0 .105.005.157.014.376.055.706.333 1.023.752l.91 1.664.003.003c.243.533.754 1.064 1.189 1.637.434.598.77 1.131.729 1.57v.006c-.057.744-.48 1.148-1.125 1.294-.645.135-1.52.002-2.395-.464-.968-.536-2.118-.469-2.857-.602-.369-.066-.61-.2-.723-.4-.11-.2-.113-.602.123-1.23v-.004l.002-.003c.117-.334.03-.752-.027-1.118-.055-.401-.083-.71.043-.94.16-.334.396-.4.69-.533.294-.135.64-.202.915-.47h.002v-.002c.256-.268.445-.601.668-.838.19-.201.38-.336.663-.336zm7.159-9.074c-.435.201-.945.535-1.488.535-.542 0-.97-.267-1.28-.466-.154-.134-.28-.268-.373-.335-.164-.134-.144-.333-.074-.333.109.016.129.134.199.2.096.066.215.2.36.333.292.2.68.467 1.167.467.485 0 1.053-.267 1.398-.466.195-.135.445-.334.648-.467.156-.136.149-.267.279-.267.128.016.034.134-.147.332a8.097 8.097 0 0 1-.69.468zm-1.082-1.583V5.64c-.006-.02.013-.042.029-.05.074-.043.18-.027.26.004.063 0 .16.067.15.135-.006.049-.085.066-.135.066-.055 0-.092-.043-.141-.068-.052-.018-.146-.008-.163-.065zm-.551 0c-.02.058-.113.049-.166.066-.047.025-.086.068-.14.068-.05 0-.13-.02-.136-.068-.01-.066.088-.133.15-.133.08-.031.184-.047.259-.005.019.009.036.03.03.05v.02h.003z" fill="#FCC624"/>'
    elif "unix" in normalized_name:
        artwork = '<rect x="3" y="4" width="18" height="16" rx="2" fill="#111922" stroke="#aab8c5" stroke-width="1.5"/><path d="m7 9 3 3-3 3m6 0h4" fill="none" stroke="#eeeae1" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round"/>'
    elif "mac" in normalized_name or "apple" in normalized_name:
        artwork = '<path d="M12.152 6.896c-.948 0-2.415-1.078-3.96-1.04-2.04.027-3.91 1.183-4.961 3.014-2.117 3.675-.546 9.103 1.519 12.09 1.013 1.454 2.208 3.09 3.792 3.039 1.52-.065 2.09-.987 3.935-.987 1.831 0 2.35.987 3.96.948 1.637-.026 2.676-1.48 3.676-2.948 1.156-1.688 1.636-3.325 1.662-3.415-.039-.013-3.182-1.221-3.22-4.857-.026-3.04 2.48-4.494 2.597-4.559-1.429-2.09-3.623-2.324-4.39-2.376-2-.156-3.675 1.09-4.61 1.09zM15.53 3.83c.843-1.012 1.4-2.427 1.245-3.83-1.207.052-2.662.805-3.532 1.818-.78.896-1.454 2.338-1.273 3.714 1.338.104 2.715-.688 3.559-1.701" fill="#e5e7eb"/>'
    elif "windows" in normalized_name:
        artwork = '<path d="M0 12.402l35.687-4.86.016 34.423-35.67.203zm35.67 33.529l.028 34.453L.028 75.48.026 45.7zm4.326-39.025L87.314 0v41.527l-47.318.376zm47.329 39.349l-.011 41.34-47.318-6.678-.066-34.739z" fill="#00adef"/>'
    elif normalized_name in FOUND_BRANDS.get("systems", {}):
        return brand_icon(FOUND_BRANDS["systems"][normalized_name], x, y, 20)
    else:
        artwork = (
            '<circle cx="10" cy="10" r="8" fill="#8ecae6"/>'
            '<path d="M10 5v10m-5-5h10" stroke="#0b1220" stroke-width="1.5" stroke-linecap="round"/>'
        )
    for neutral, themed in (("#111922", THEME.panel), ("#aab8c5", THEME.muted), ("#eeeae1", THEME.text), ("#e5e7eb", THEME.text), ("#0b1220", THEME.panel)):
        artwork = artwork.replace(neutral, themed)
    for brand_color in ("#3DDC84", "#FCC624", "#00adef", "#8ecae6"):
        artwork = artwork.replace(brand_color, tone(brand_color))
    scale = 'scale(0.2273)' if "windows" in normalized_name else 'scale(0.8333)'
    return f'<g transform="translate({x} {y}) {scale}">{artwork}</g>'


def make_category_bar_chart(title: str, items: list[dict[str, Any]], width: int = 900, height: int = 220, excluded_names: set[str] | None = None) -> str:
    data = clean_chart_items(items, excluded_names=excluded_names)[:8]
    if not data:
        return empty_chart(title, width, height)

    total = sum(float(item.get("total_seconds", 0) or 0) for item in data)
    colors = [tone(c) for c in ("#f04455", "#42b9c8", "#f0b64a", "#9584ef", "#71c98d", "#ed7f55", "#58a4e0", "#e879b0")]
    x0, top, w = CARD_X, CARD_TOP, width - 2 * CARD_X
    bar_x, bar_y = x0 + 24, top + CARD_HEADER + 8
    bar_w, bar_h = w - 48, 22

    # Segments are square-ended and the whole strip is clipped to one rounded
    # shape, so the joins between them stay seamless.
    segments = []
    current_x = bar_x
    for idx, item in enumerate(data):
        segment_w = (float(item.get("total_seconds", 0) or 0) / total if total else 0) * bar_w
        segments.append(f'<rect class="grow-x" {delay(0.3 + idx * 0.12)} x="{current_x:.1f}" y="{bar_y}" width="{segment_w:.1f}" height="{bar_h}" fill="{colors[idx % len(colors)]}"/>')
        current_x += segment_w

    legend = []
    columns, col_w = 2, 392
    legend_top = bar_y + bar_h + 30
    for idx, item in enumerate(data):
        x = x0 + 28 + (idx % columns) * (col_w + 20)
        row_y = legend_top + (idx // columns) * 32
        legend.append(f'''<g class="fade-up" {delay(0.5 + idx * 0.08)}>
      <rect x="{x}" y="{row_y}" width="14" height="14" rx="4" fill="{colors[idx % len(colors)]}"/>
      <text x="{x + 26}" y="{row_y + 13}" fill="{THEME.text}" font-size="17">{html.escape(str(item.get("name", "")))}</text>
      <text x="{x + col_w}" y="{row_y + 13}" fill="{THEME.strong}" font-size="16" font-weight="700" text-anchor="end">{format_duration(float(item.get("total_seconds", 0) or 0))}</text>
    </g>''')

    period = 28
    stripes = "".join(
        f'<path d="M{bar_x - 2 * period + k * period} {bar_y + bar_h} l{bar_h * 0.6:.1f} -{bar_h} h12 l-{bar_h * 0.6:.1f} {bar_h} z"/>'
        for k in range(int(bar_w // period) + 4)
    )
    content = f'''<clipPath id="category-strip"><rect x="{bar_x}" y="{bar_y}" width="{bar_w}" height="{bar_h}" rx="8"/></clipPath>
    <rect x="{bar_x}" y="{bar_y}" width="{bar_w}" height="{bar_h}" rx="8" fill="{THEME.track}"/>
    <g clip-path="url(#category-strip)">{''.join(segments)}<g class="fade-in" {delay(1.4)}><g class="flow" fill="#fff" fill-opacity=".1">{stripes}</g></g></g>
    {''.join(legend)}'''
    card_h = legend_top + math.ceil(len(data) / columns) * 32 + 6 - top
    body = card("categories", x0, top, w, card_h, "#e879b0", "layers", title, content, meta=f"top {len(data)} by time")
    return svg_document(width, top + card_h + CARD_TOP, body)


def odometer(tokens: list[tuple[str, str]], x: float, baseline: float, card_index: int, max_width: float, size: float = 34) -> str:
    """Render ``tokens`` as a number whose digits spin up like a slot machine.

    Each token is (text, "big" | "unit"). Every big digit is a clipped column of
    0-9 written twice; the column rests on the copy of its digit in the second
    run, so it spins a full turn plus the digit. Columns further right spin
    longer and settle later, like a mechanical counter. The resting position is
    the element's own style and the keyframe only sets where it starts, so with
    reduced motion the real number shows. The text shrinks to fit ``max_width``.
    """
    def natural_width(text: str, kind: str) -> float:
        if kind == "unit":
            return len(text) * 0.31
        return sum(0.6 if ch.isdigit() else 0.3 for ch in text)

    width_em = sum(natural_width(text, kind) for text, kind in tokens)
    size = min(size, max_width / width_em) if width_em else size
    line = size * 1.25
    unit_size = size * 0.5
    digit_w, narrow_w, unit_w = size * 0.6, size * 0.3, unit_size * 0.62
    parts: list[str] = []
    digit_count = sum(ch.isdigit() for text, kind in tokens if kind == "big" for ch in text)
    digit_index = 0
    cursor = x
    for text, kind in tokens:
        for ch in text:
            if kind == "unit":
                parts.append(f'<text x="{cursor:.1f}" y="{baseline}" fill="{THEME.muted}" font-size="{unit_size:.0f}" font-weight="600">{ch}</text>')
                cursor += unit_w
            elif ch.isdigit():
                stop = 10 + int(ch)
                order = digit_count - 1 - digit_index
                duration = 1.4 + (digit_count - order) * 0.12
                strip = "".join(
                    f'<text x="{cursor + digit_w / 2:.1f}" y="{baseline + i * line:.1f}" text-anchor="middle">{i % 10}</text>'
                    for i in range(20)
                )
                parts.append(f'<g class="roll" style="transform:translateY(-{stop * line:.2f}px);animation-duration:{duration:.2f}s;animation-delay:{0.25 + card_index * 0.15:.2f}s">{strip}</g>')
                cursor += digit_w
                digit_index += 1
            else:
                if ch.strip():
                    parts.append(f'<text x="{cursor + narrow_w / 2:.1f}" y="{baseline}" text-anchor="middle">{ch}</text>')
                cursor += narrow_w
    clip = f'<clipPath id="odometer-{card_index}"><rect x="{x - 4}" y="{baseline - size}" width="{cursor - x + 8:.1f}" height="{size * 1.3:.1f}"/></clipPath>'
    body = f'<g clip-path="url(#odometer-{card_index})" font-size="{size:.1f}" font-weight="800" fill="{THEME.strong}">{"".join(parts)}</g>'
    return clip + body


# --- Steam -----------------------------------------------------------------
# Steam's Web API needs a key this repo does not have yet, so the card reads
# the same two keyless sources as the site (Site/Steam.lean): the steam-stat
# README card (top five owned games, avatar) and the public profile page
# (level, counts, recent games). Both are scraped: anything unreadable is left
# out, and with nothing readable the previous card is kept.
PROFILE_LEAN = ROOT / "Site" / "Profile.lean"
STEAM_CDN = ("https://shared.fastly.steamstatic.com/", "https://cdn.fastly.steamstatic.com/", "https://shared.akamai.steamstatic.com/")


def steam_id() -> str:
    match = re.search(r'^\s+steam := "([^"]*)"\s*$', PROFILE_LEAN.read_text(encoding="utf-8"), re.M)
    return match.group(1) if match else ""


def fetch_text(url: str, timeout: int = 30) -> str | None:
    for attempt in range(2):
        try:
            req = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0"})
            with urllib.request.urlopen(req, timeout=timeout) as response:
                return response.read().decode("utf-8", "replace")
        except urllib.error.HTTPError as exc:
            # Steam answers 429 to bursts; one polite retry.
            if exc.code == 429 and attempt == 0:
                time.sleep(20)
                continue
            print(f"warning: could not fetch {url}: {exc}", file=sys.stderr)
        except Exception as exc:  # noqa: BLE001 - any failure just drops the source
            print(f"warning: could not fetch {url}: {exc}", file=sys.stderr)
        return None
    return None


def fetch_data_uri(url: str) -> str | None:
    if not url.startswith(STEAM_CDN):
        return None
    try:
        req = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0"})
        with urllib.request.urlopen(req, timeout=30) as response:
            return "data:image/jpeg;base64," + base64.b64encode(response.read()).decode("ascii")
    except Exception as exc:  # noqa: BLE001
        print(f"warning: could not fetch {url}: {exc}", file=sys.stderr)
        return None


def parse_number(text: str) -> float | None:
    try:
        return float(text.replace(",", "").strip())
    except ValueError:
        return None


def parse_steam_card(svg: str) -> dict[str, Any]:
    texts = []
    for piece in svg.split("<")[1:]:
        text = html.unescape(piece.split(">", 1)[1] if ">" in piece else "").strip()
        if text and text != "undefined" and "{" not in text:
            texts.append(text)
    games = []
    i = 0
    while i + 1 < len(texts):
        hours = parse_number(texts[i + 1][: -len(" hours")]) if texts[i + 1].endswith(" hours") else None
        if hours is not None:
            games.append({"name": texts[i], "hours": hours})
            i += 2
        else:
            i += 1
    images = [f"data:image/jpeg;base64,{b}" for b in re.findall(r'href="data:image/jpg;base64,([A-Za-z0-9+/=]+)"', svg)]
    # The avatar comes first, then one icon per game.
    if len(images) == len(games) + 1:
        for game, icon in zip(games, images[1:]):
            game["icon"] = icon
    name = next((a for a, b in zip(texts, texts[1:]) if b.startswith("Recently played")), texts[0] if texts else None)
    return {"name": name, "avatar": images[0] if len(images) == len(games) + 1 else None, "games": games}


def parse_steam_page(page: str) -> dict[str, Any]:
    def count(label: str) -> int | None:
        match = re.search(rf'count_link_label">{label}</span>.*?profile_count_link_total">\s*([\d,]+)', page, re.S)
        return int(match.group(1).replace(",", "")) if match else None

    level = re.search(r'persona_level.*?friendPlayerLevelNum">(\d+)<', page, re.S)
    fortnight = re.search(r'>\s*([\d.,]+) hours past 2 weeks', page)
    recent = []
    for block in page.split('class="recent_game"')[1:]:
        name = re.search(r'class="game_name">(.*?)</div>', block, re.S)
        details = re.search(r'game_info_details">(.*?)</div>', block, re.S)
        hours = re.search(r'([\d.,]+) hrs on record', details.group(1)) if details else None
        if not (name and hours):
            continue
        last = re.search(r"last played on ([^<]+?)\s*(?:<|$)", details.group(1))
        ach = re.search(r'game_info_achievement_summary">.*?(\d+) / (\d+) Achievements', block, re.S)
        capsule = re.search(r'class="game_capsule" src="([^"]+)"', block)
        appid = re.search(r'steamcommunity\.com/app/(\d+)"', block)
        recent.append({
            "name": html.unescape(re.sub(r"<[^>]+>", "", name.group(1))).strip(),
            "hours": parse_number(hours.group(1)) or 0.0,
            "last": last.group(1).strip() if last else None,
            "achievements": (int(ach.group(1)), int(ach.group(2))) if ach else None,
            "capsule_url": capsule.group(1) if capsule else None,
            "appid": appid.group(1) if appid else None,
        })
    return {
        "level": int(level.group(1)) if level else None,
        "games": count("Games"),
        "recent_hours": parse_number(fortnight.group(1)) if fortnight else None,
        "recent": recent,
    }


def load_steam(who: str) -> dict[str, Any] | None:
    if not who:
        return None
    url = f"https://steamcommunity.com/{'profiles' if who.isdigit() else 'id'}/{who}/"
    key = "profileUrl" if who.isdigit() else "profileName"
    svg = fetch_text(f"https://steam-stat.vercel.app/api?{key}={urllib.parse.quote(url if who.isdigit() else who)}", timeout=60)
    page = fetch_text(url + "?l=english")
    # A card from one source would replace a fuller one with less: keep the
    # last card instead, unless there is none yet.
    if not (svg and page) and (CHART_DIR / "steam.svg").exists():
        return None
    card_data = parse_steam_card(svg) if svg else {"name": None, "avatar": None, "games": []}
    page_data = parse_steam_page(page) if page else {"level": None, "games": None, "recent_hours": None, "recent": []}
    owned = card_data["games"]
    recent = page_data["recent"]
    # Most played: the card's top five, plus any recent game with at least as
    # many hours as the fifth (family-shared games never reach the card).
    floor = min((g["hours"] for g in owned), default=0)
    names = {g["name"] for g in owned}
    top = owned + [g for g in recent if g["hours"] >= floor and g["name"] not in names]
    top = sorted(top, key=lambda g: -g["hours"])[:10]
    if not top and not recent and page_data["level"] is None:
        return None
    for game in recent:
        if game in recent[:3] or game in top:
            game["capsule"] = fetch_data_uri(game["capsule_url"]) if game["capsule_url"] else None
    for game in top:
        if not game.get("icon") and game.get("capsule"):
            game["icon"] = game["capsule"]
    return {**page_data, "name": card_data["name"] or who, "avatar": card_data["avatar"], "top": top,
            "recent": recent[:3], "url": url}


def game_hours(hours: float) -> str:
    return f"{hours:,.0f} h" if hours >= 100 else f"{hours:.1f} h"


def fit_text(text: str, size: float, max_width: float) -> str:
    """Cut ``text`` with an ellipsis so it fits ``max_width`` (estimated widths)."""
    def width(s: str) -> float:
        return sum((0.32 if ch in "il.,:;'| " else 0.62 if ch.isupper() or ch.isdigit() else 0.52) for ch in s) * size
    if width(text) <= max_width:
        return text
    while text and width(text + "…") > max_width:
        text = text[:-1]
    return text.rstrip() + "…"


STEAM_STYLE = """<style>
@keyframes ping { 0% { opacity: .7; transform: scale(1); } 70%, 100% { opacity: 0; transform: scale(1.35); } }
.ping { transform-box: fill-box; transform-origin: center; opacity: 0; animation: ping 3s ease-out 1.5s infinite; }
@keyframes scan { 0% { transform: translateX(-120px); opacity: 0; } 10% { opacity: .5; } 40%, 100% { transform: translateX(900px); opacity: 0; } }
.scan { opacity: 0; animation: scan 8s ease-in-out 2.5s infinite; }
</style>"""


def make_steam_card(steam: dict[str, Any], width: int = 900) -> str:
    """The Steam card: who (with level, games and recent hours on one line),
    then most played as bars beside recently played with capsule art and
    achievement meters. The recent list is spread to end level with the bars,
    so neither column leaves a gap. Its ongoing effect is a ping around the
    avatar, like an online light, and a light passing over the bars.
    """
    x0, top, w = CARD_X, CARD_TOP, width - 2 * CARD_X
    accent = tone("#66c0f4")
    y = top + CARD_HEADER
    parts: list[str] = []

    # Identity: avatar and name on the left, the stats as three small boxes on
    # the right, each a label over a value.
    avatar_size = 48
    if steam.get("avatar"):
        parts.append(f'''<g class="fade-up" {delay(0.2)}>
      <clipPath id="steam-avatar"><rect x="{x0 + 22}" y="{y}" width="{avatar_size}" height="{avatar_size}" rx="10"/></clipPath>
      <image href="{steam["avatar"]}" x="{x0 + 22}" y="{y}" width="{avatar_size}" height="{avatar_size}" clip-path="url(#steam-avatar)" preserveAspectRatio="xMidYMid slice"/>
      <rect x="{x0 + 22}" y="{y}" width="{avatar_size}" height="{avatar_size}" rx="10" fill="none" stroke="{accent}" stroke-opacity=".6"/>
      <rect class="ping" x="{x0 + 22}" y="{y}" width="{avatar_size}" height="{avatar_size}" rx="10" fill="none" stroke="{accent}" stroke-width="2"/>
    </g>''')
    name_x = x0 + 22 + (avatar_size + 16 if steam.get("avatar") else 0)
    parts.append(f'''<g class="fade-up" {delay(0.25)}>
      <text x="{name_x}" y="{y + avatar_size / 2 + 7:.0f}" fill="{THEME.strong}" font-size="21" font-weight="800">{html.escape(steam["name"])}</text>
    </g>''')
    chips = [(label, value) for label, value in (
        ("Level", str(steam["level"]) if steam.get("level") is not None else None),
        ("Games", str(steam["games"]) if steam.get("games") is not None else None),
        ("Past 2 weeks", game_hours(steam["recent_hours"]) if steam.get("recent_hours") is not None else None),
    ) if value]
    chip_w, chip_gap = 118, 10
    chip_x = x0 + w - 22 - len(chips) * chip_w - (len(chips) - 1) * chip_gap
    for idx, (label, value) in enumerate(chips):
        cx = chip_x + idx * (chip_w + chip_gap)
        parts.append(f'''<g class="fade-up" {delay(0.3 + idx * 0.08)}>
      <rect x="{cx}" y="{y}" width="{chip_w}" height="{avatar_size}" rx="10" fill="{THEME.tile}" fill-opacity=".55" stroke="{accent}" stroke-opacity=".25"/>
      <text x="{cx + 14}" y="{y + 18}" fill="{THEME.subtle}" font-size="10" font-weight="700" letter-spacing="1.3">{html.escape(label.upper())}</text>
      <text x="{cx + 14}" y="{y + 39}" fill="{THEME.strong}" font-size="19" font-weight="800">{html.escape(value)}</text>
    </g>''')
    y += avatar_size + 24

    # Two columns: most played (bars) and recently played (capsules).
    col_gap = 28
    left_x, left_w = x0 + 22, (w - 44 - col_gap) * 0.54
    right_x = left_x + left_w + col_gap
    right_w = x0 + w - 22 - right_x
    label = lambda x, text: f'<text class="fade-in" {delay(0.4)} x="{x}" y="{y}" fill="{THEME.muted}" font-size="11" font-weight="700" letter-spacing="1.5">{text}</text>'
    top_games = steam["top"]
    parts.append(label(left_x, "MOST PLAYED"))
    rows_top = y + 14
    row_h = 38
    most = max((g["hours"] for g in top_games), default=1) or 1
    bars = []
    for idx, game in enumerate(top_games):
        ry = rows_top + idx * row_h
        icon_size = 26
        bar_x = left_x + icon_size + 10
        bar_w = left_w - icon_size - 10
        icon = (f'<image href="{game["icon"]}" x="{left_x}" y="{ry + 4}" width="{icon_size}" height="{icon_size}" clip-path="url(#steam-icon-{idx})" preserveAspectRatio="xMidYMid slice"/>'
                f'<clipPath id="steam-icon-{idx}"><rect x="{left_x}" y="{ry + 4}" width="{icon_size}" height="{icon_size}" rx="5"/></clipPath>'
                if game.get("icon") else initials_badge(game["name"], left_x, ry + 4, icon_size))
        fill_w = max(6, bar_w * game["hours"] / most)
        bars.append(f'''<g class="fade-in" {delay(0.45 + idx * 0.06)}>
      {icon}
      <text x="{bar_x}" y="{ry + 15}" fill="{THEME.text}" font-size="14">{html.escape(fit_text(game["name"], 14, bar_w - 70))}</text>
      <text x="{bar_x + bar_w}" y="{ry + 15}" fill="{THEME.strong}" font-size="14" font-weight="700" text-anchor="end">{game_hours(game["hours"])}</text>
      <rect x="{bar_x}" y="{ry + 23}" width="{bar_w:.1f}" height="6" rx="3" fill="{THEME.track}"/>
    </g>
    <rect class="grow-x" {delay(0.55 + idx * 0.06)} x="{bar_x}" y="{ry + 23}" width="{fill_w:.1f}" height="6" rx="3" fill="url(#steam-bar)"/>''')
    # The last bar ends 29 below its row's top.
    left_bottom = rows_top + max(0, len(top_games) - 1) * row_h + 29 if top_games else rows_top
    bar_x0 = left_x + 36
    parts.append(f'''<defs><linearGradient id="steam-bar" x1="0" x2="1"><stop offset="0" stop-color="{tone("#1a9fff")}"/><stop offset="1" stop-color="{accent}"/></linearGradient>
      <linearGradient id="steam-scan" x1="0" x2="1"><stop offset="0" stop-color="#fff" stop-opacity="0"/><stop offset=".5" stop-color="#fff" stop-opacity=".18"/><stop offset="1" stop-color="#fff" stop-opacity="0"/></linearGradient>
      <clipPath id="steam-bars"><rect x="{bar_x0}" y="{rows_top}" width="{left_w - 36:.1f}" height="{max(1, left_bottom - rows_top)}"/></clipPath></defs>
    {"".join(bars)}
    <g clip-path="url(#steam-bars)"><rect class="scan" x="{bar_x0}" y="{rows_top}" width="90" height="{max(1, left_bottom - rows_top)}" fill="url(#steam-scan)"/></g>''')

    right_bottom = y
    recent = steam["recent"]
    if recent:
        parts.append(label(right_x, "RECENTLY PLAYED"))
        cap_w, cap_h = 128, 48
        # Spread the rows so the last capsule ends level with the last bar.
        span = max(left_bottom - rows_top, len(recent) * (cap_h + 10) - 10)
        step = (span - cap_h) / (len(recent) - 1) if len(recent) > 1 else 0
        for idx, game in enumerate(recent):
            ry = rows_top + idx * step
            text_x = right_x + cap_w + 14
            text_w = right_x + right_w - text_x
            art = (f'<clipPath id="steam-cap-{idx}"><rect x="{right_x}" y="{ry:.1f}" width="{cap_w}" height="{cap_h}" rx="6"/></clipPath>'
                   f'<image href="{game["capsule"]}" x="{right_x}" y="{ry:.1f}" width="{cap_w}" height="{cap_h}" clip-path="url(#steam-cap-{idx})" preserveAspectRatio="xMidYMid slice"/>'
                   if game.get("capsule") else
                   f'<rect x="{right_x}" y="{ry:.1f}" width="{cap_w}" height="{cap_h}" rx="6" fill="{THEME.track}"/>')
            sub = " · ".join(filter(None, [game_hours(game["hours"]), f'last played {game["last"]}' if game.get("last") else None]))
            meter = ""
            if game.get("achievements"):
                got, total = game["achievements"]
                ratio = got / total if total else 0
                count = f"{got}/{total}"
                meter_w = text_w - 52
                meter = f'''<rect x="{text_x}" y="{ry + 41:.1f}" width="{meter_w:.1f}" height="5" rx="2.5" fill="{THEME.track}"/>
      <rect class="grow-x" {delay(0.8 + idx * 0.1)} x="{text_x}" y="{ry + 41:.1f}" width="{max(5, meter_w * ratio):.1f}" height="5" rx="2.5" fill="{tone("#3fd98b")}"/>
      <text x="{text_x + text_w}" y="{ry + 47:.1f}" fill="{THEME.text}" font-size="11" font-weight="700" text-anchor="end"><title>Achievements</title>{count}</text>'''
            parts.append(f'''<g class="fade-up" {delay(0.5 + idx * 0.1)}>
      {art}
      <text x="{text_x}" y="{ry + 14:.1f}" fill="{THEME.text}" font-size="14" font-weight="700">{html.escape(fit_text(game["name"], 14, text_w))}</text>
      <text x="{text_x}" y="{ry + 31:.1f}" fill="{THEME.muted}" font-size="12">{html.escape(fit_text(sub, 12, text_w))}</text>
      {meter}
    </g>''')
        right_bottom = rows_top + span

    card_h = max(left_bottom, right_bottom) + 22 - top
    body = card("steam", x0, top, w, card_h, "#66c0f4", "gamepad", "Steam", "\n".join(parts), meta=f"top {len(top_games)} by hours")
    return svg_document(width, top + card_h + CARD_TOP, body, STEAM_STYLE)


def build_markdown_block(summary: dict[str, Any], language_data: list[dict[str, Any]], editor_data: list[dict[str, Any]], os_data: list[dict[str, Any]], category_data: list[dict[str, Any]], steam: dict[str, Any] | None = None) -> str:
    global THEME
    total_tracked = float(summary.get("grand_total", {}).get("total_seconds_including_other_language", 0) or 0)
    charts = {
        "operating-systems": ("Operating Systems", lambda: make_os_donut_chart("Operating Systems", os_data, total_tracked_seconds=total_tracked, summary=summary)),
        "languages": ("Languages & Frameworks", lambda: make_bar_chart("Languages & Frameworks", language_data, color="#8ecae6", palette=LANGUAGE_COLORS, excluded_names={"Other", "Unknown", "Unknown Language", "Unmapped Runtime"}, min_seconds=MIN_LISTED_SECONDS)),
        "editors": ("Editors", lambda: make_vertical_bar_legend_chart("Editors", editor_data, palette=EDITOR_COLORS, min_seconds=MIN_LISTED_SECONDS)),
        "categories": ("Categories", lambda: make_category_bar_chart("Categories", category_data)),
    }
    if steam:
        charts["steam"] = ("Steam", lambda: make_steam_card(steam))
    paths: dict[str, dict[str, str]] = {name: {} for name in charts}
    for theme in (DARK, LIGHT):
        THEME = theme
        for name, (_, render) in charts.items():
            paths[name][theme.suffix] = save_svg(name + theme.suffix, render())
    THEME = DARK
    # When Steam could not be read this time, the last good card stays.
    if not steam and all((CHART_DIR / f"steam{t.suffix}.svg").exists() for t in (DARK, LIGHT)):
        charts["steam"] = ("Steam", lambda: "")
        paths["steam"] = {t.suffix: f"./.github/wakatime/steam{t.suffix}.svg" for t in (DARK, LIGHT)}

    # No headings: every card carries its own title. The <img> is the light
    # version, which is also what renderers without theme support show.
    pictures = "\n\n".join(
        f'''<picture>
  <source media="(prefers-color-scheme: dark)" srcset="{paths[name][DARK.suffix]}">
  <img alt="{html.escape(alt)}" src="{paths[name][LIGHT.suffix]}">
</picture>'''
        for name, (alt, _) in charts.items()
    )
    return f"<!-- WAKATIME:START -->\n\n{pictures}\n\n<!-- WAKATIME:END -->"


def main() -> None:
    summary_payload = fetch_json(BASE_URL + ENDPOINTS["summary"])
    if summary_payload is None:
        raise RuntimeError("Summary endpoint failed")

    language_payload = fetch_json(BASE_URL + ENDPOINTS["languages"])
    editor_payload = fetch_json(BASE_URL + ENDPOINTS["editors"])
    os_payload = fetch_json(BASE_URL + ENDPOINTS["os"])
    category_payload = fetch_json(BASE_URL + ENDPOINTS["categories"])

    summary_data = summary_payload.get("data", {}) if isinstance(summary_payload, dict) else {}
    language_data = list(language_payload.get("data", [])) if isinstance(language_payload, dict) else []
    if "frameworks" in ENDPOINTS:
        frameworks_payload = fetch_json(BASE_URL + ENDPOINTS["frameworks"])
        if frameworks_payload and isinstance(frameworks_payload.get("data"), list):
            language_data.extend(frameworks_payload["data"])
    editor_data = editor_payload.get("data", []) if isinstance(editor_payload, dict) else []
    os_data = os_payload.get("data", []) if isinstance(os_payload, dict) else []
    category_data = category_payload.get("data", []) if isinstance(category_payload, dict) else []

    steam = load_steam(steam_id())
    block = build_markdown_block(summary_data, language_data, editor_data, os_data, category_data, steam)

    current = README_PATH.read_text(encoding="utf-8") if README_PATH.exists() else ""
    start_marker = "<!-- WAKATIME:START -->"
    end_marker = "<!-- WAKATIME:END -->"

    if start_marker in current and end_marker in current:
        before, _ = current.split(start_marker, 1)
        _, after = current.split(end_marker, 1)
        updated = before + block + after
    else:
        updated = current.rstrip() + "\n\n" + block + "\n"

    README_PATH.write_text(updated, encoding="utf-8")
    print("WakaTime data refreshed and README updated.")


if __name__ == "__main__":
    main()
