#!/usr/bin/env python3
"""Regenerates placeholder SVG icons and card art under assets/ui/.

Every generated asset carries a vector "PLACEHOLDER" watermark (Godot's SVG
importer does not render <text>, so glyphs are drawn as stroked paths) and
<title>/<desc> metadata so it cannot be mistaken for final art.
Run from the repository root: python3 tools/generate_placeholder_art.py
"""
from pathlib import Path

# Stroke glyphs on a 4x6 grid; each glyph is a list of polylines.
GLYPHS = {
    "P": [[(0, 6), (0, 0), (3, 0), (4, 1), (4, 2), (3, 3), (0, 3)]],
    "L": [[(0, 0), (0, 6), (4, 6)]],
    "A": [[(0, 6), (0, 2), (2, 0), (4, 2), (4, 6)], [(0, 4), (4, 4)]],
    "C": [[(4, 0), (1, 0), (0, 1), (0, 5), (1, 6), (4, 6)]],
    "E": [[(4, 0), (0, 0), (0, 6), (4, 6)], [(0, 3), (3, 3)]],
    "H": [[(0, 0), (0, 6)], [(4, 0), (4, 6)], [(0, 3), (4, 3)]],
    "O": [[(1, 0), (3, 0), (4, 1), (4, 5), (3, 6), (1, 6), (0, 5), (0, 1), (1, 0)]],
    "D": [[(0, 0), (3, 0), (4, 1), (4, 5), (3, 6), (0, 6), (0, 0)]],
    "R": [[(0, 6), (0, 0), (3, 0), (4, 1), (4, 2), (3, 3), (0, 3)], [(2, 3), (4, 6)]],
}


def stroke_text(text, x, y, height, color, opacity, width):
    unit = height / 6.0
    parts = []
    cursor = x
    for char in text:
        for line in GLYPHS[char]:
            points = " ".join(f"{cursor + px * unit:.2f},{y + py * unit:.2f}" for px, py in line)
            parts.append(f"M{points.replace(' ', ' L')}")
        cursor += 6 * unit
    return (f'<path d="{" ".join(parts)}" fill="none" stroke="{color}" stroke-opacity="{opacity}" '
            f'stroke-width="{width}" stroke-linecap="round" stroke-linejoin="round"/>')


def text_width(text, height):
    return (6 * len(text) - 2) * height / 6.0


def svg(width, height, name, body):
    return (f'<svg xmlns="http://www.w3.org/2000/svg" width="{width}" height="{height}" viewBox="0 0 {width} {height}">'
            f'<title>PLACEHOLDER: {name}</title><desc>Generated placeholder art. Replace before release.</desc>'
            f'{body}</svg>\n')


ICONS = {
    "military": '<path d="M44 6 L58 6 L58 20 L28 50 L34 56 L28 62 L22 56 L12 62 L8 58 L14 48 L8 42 L14 36 L20 42 Z" fill="#fff"/>',
    "economic": '<circle cx="32" cy="32" r="26" fill="#fff"/><circle cx="32" cy="32" r="19" fill="none" stroke="#000" stroke-opacity=".35" stroke-width="3"/><rect x="28" y="18" width="8" height="28" rx="2" fill="#000" fill-opacity=".35"/>',
    "diplomatic": '<path d="M4 26 L18 14 L30 20 L40 14 L60 26 L60 34 L46 34 L34 48 Q30 52 26 48 L10 36 L4 36 Z" fill="#fff"/><path d="M22 30 L34 22 L44 30" fill="none" stroke="#000" stroke-opacity=".35" stroke-width="3"/>',
    "cultural": '<path d="M6 12 Q20 6 31 14 L31 56 Q20 48 6 54 Z M58 12 Q44 6 33 14 L33 56 Q44 48 58 54 Z" fill="#fff"/>',
    "life": '<path d="M32 58 L8 34 Q0 22 10 12 Q22 4 32 18 Q42 4 54 12 Q64 22 56 34 Z" fill="#fff"/>',
    "resource": '<path d="M32 4 L54 24 L32 60 L10 24 Z" fill="#fff"/><path d="M10 24 L54 24 M32 4 L24 24 L32 60 L40 24 Z" fill="none" stroke="#000" stroke-opacity=".3" stroke-width="2"/>',
    "threat": '<path d="M32 4 L62 58 L2 58 Z" fill="#fff"/><rect x="29" y="22" width="6" height="20" fill="#000" fill-opacity=".5"/><rect x="29" y="47" width="6" height="6" fill="#000" fill-opacity=".5"/>',
    "status": '<circle cx="32" cy="32" r="26" fill="none" stroke="#fff" stroke-width="8"/><circle cx="32" cy="32" r="8" fill="#fff"/>',
    "warning": '<circle cx="32" cy="32" r="28" fill="#fff"/><rect x="28" y="14" width="8" height="24" fill="#000" fill-opacity=".55"/><rect x="28" y="44" width="8" height="8" fill="#000" fill-opacity=".55"/>',
    "government": '<path d="M6 54 L58 54 L58 48 L6 48 Z M10 44 L54 44 L54 40 L10 40 Z M14 38 L20 38 L20 22 L14 22 Z M29 38 L35 38 L35 22 L29 22 Z M44 38 L50 38 L50 22 L44 22 Z M6 18 L32 4 L58 18 Z" fill="#fff"/>',
    "shield": '<path d="M32 4 L56 12 L54 36 Q48 52 32 60 Q16 52 10 36 L8 12 Z" fill="#fff"/>',
}

MOTIFS = {
    "territory": '<path d="M0 150 L60 70 L95 110 L140 50 L200 150 Z" fill="#BE9B5B" fill-opacity=".45"/>',
    "technology": '<circle cx="100" cy="72" r="34" fill="none" stroke="#BE9B5B" stroke-opacity=".6" stroke-width="10" stroke-dasharray="14 8"/><circle cx="100" cy="72" r="12" fill="#BE9B5B" fill-opacity=".6"/>',
    "value": '<path d="M100 22 L114 58 L152 58 L121 80 L133 118 L100 95 L67 118 L79 80 L48 58 L86 58 Z" fill="#BE9B5B" fill-opacity=".55"/>',
    "institution": '<path d="M40 122 L160 122 L160 112 L40 112 Z M52 104 L64 104 L64 58 L52 58 Z M94 104 L106 104 L106 58 L94 58 Z M136 104 L148 104 L148 58 L136 58 Z M36 50 L100 18 L164 50 Z" fill="#BE9B5B" fill-opacity=".55"/>',
    "ally": '<circle cx="76" cy="58" r="20" fill="#BE9B5B" fill-opacity=".55"/><circle cx="124" cy="58" r="20" fill="#BE9B5B" fill-opacity=".55"/><path d="M40 122 Q76 76 112 122 Z M88 122 Q124 76 160 122 Z" fill="#BE9B5B" fill-opacity=".55"/>',
    "unknown": '<path d="M80 50 Q80 28 100 28 Q120 28 120 48 Q120 62 100 70 L100 88" fill="none" stroke="#BE9B5B" stroke-opacity=".6" stroke-width="10" stroke-linecap="round"/><circle cx="100" cy="106" r="6" fill="#BE9B5B" fill-opacity=".6"/>',
}


def icon(name, body):
    # Corner "PH" tag: legible at icon scale and visible even when the icon is tinted.
    tag = '<rect x="34" y="50" width="30" height="14" rx="3" fill="#000" fill-opacity=".75"/>'
    tag += stroke_text("PH", 37.5, 52.5, 9, "#E8B86A", "1", 1.6)
    return svg(64, 64, name, body + tag)


def card_art(name, body):
    label = "PLACEHOLDER"
    height = 11
    x = (200 - text_width(label, height)) / 2
    band = '<rect x="0" y="128" width="200" height="22" fill="#000" fill-opacity=".6"/>'
    band += stroke_text(label, x, 133.5, height, "#E8B86A", "1", 1.8)
    # Faint diagonal repeat so cropped art (keep-aspect-covered) still reads as placeholder.
    diagonal = f'<g transform="rotate(-24 100 75)">{stroke_text(label, (200 - text_width(label, 14)) / 2, 66, 14, "#F0EADF", ".14", 2)}</g>'
    frame = '<rect x="3" y="3" width="194" height="144" fill="none" stroke="#BE9B5B" stroke-opacity=".5" stroke-width="2" stroke-dasharray="8 5"/>'
    return svg(200, 150, name, '<rect width="200" height="150" fill="#37414B"/>' + body + diagonal + band + frame)


def main():
    root = Path(__file__).resolve().parent.parent / "assets" / "ui"
    (root / "icons").mkdir(parents=True, exist_ok=True)
    (root / "placeholders").mkdir(parents=True, exist_ok=True)
    for name, body in ICONS.items():
        (root / "icons" / f"{name}.svg").write_text(icon(name, body))
    for name, body in MOTIFS.items():
        (root / "placeholders" / f"{name}.svg").write_text(card_art(name, body))


if __name__ == "__main__":
    main()
