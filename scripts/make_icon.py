#!/usr/bin/env python3
"""Generate Orbit launcher icons (legacy PNGs + adaptive foreground).

Design: dark ground (#121214), lilac planet (#C4B5FD), tilted orbit ring
(#8B7BD0), small ink moon (#F4F4F5) — the Blocks palette, nothing else.

Run from repo root:  python scripts/make_icon.py
Requires: pillow (pip install pillow)
"""

import math
import os

from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RES = os.path.join(ROOT, "android", "app", "src", "main", "res")

# Tokens (docs/design/tokens.json)
GROUND = (0x12, 0x12, 0x14, 255)
HABIT = (0xC4, 0xB5, 0xFD, 255)      # lilac — planet
HABIT_MID = (0x8B, 0x7B, 0xD0, 255)  # lilac — orbit ring
INK = (0xF4, 0xF4, 0xF5, 255)        # moon

# Adaptive icon canvas is 432px; safe zone is the centre ~66%.
CANVAS = 432
CX, CY = CANVAS / 2, CANVAS / 2

# Planet
PLANET_R = 62

# Orbit ring: ellipse radii + tilt, drawn on its own layer then rotated.
RING_RX, RING_RY, RING_W = 158, 56, 11
RING_TILT = math.radians(-16)

# Moon sits on the ring at param angle THETA, then gets the same tilt.
MOON_THETA = math.radians(-18)
MOON_R = 15


def moon_pos():
    dx, dy = RING_RX * math.cos(MOON_THETA), RING_RY * math.sin(MOON_THETA)
    c, s = math.cos(RING_TILT), math.sin(RING_TILT)
    return CX + dx * c - dy * s, CY + dx * s + dy * c


def draw_foreground(size: int) -> Image.Image:
    """Transparent canvas with the orbit motif, scaled to `size`."""
    img = Image.new("RGBA", (CANVAS, CANVAS), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)

    # Orbit ring behind the planet: draw the ellipse on a layer, rotate it.
    ring = Image.new("RGBA", (CANVAS, CANVAS), (0, 0, 0, 0))
    rd = ImageDraw.Draw(ring)
    rd.ellipse(
        [CX - RING_RX, CY - RING_RY, CX + RING_RX, CY + RING_RY],
        outline=HABIT_MID,
        width=RING_W,
    )
    ring = ring.rotate(math.degrees(RING_TILT), resample=Image.BICUBIC, center=(CX, CY))
    img = Image.alpha_composite(img, ring)
    d = ImageDraw.Draw(img)

    # Planet.
    d.ellipse(
        [CX - PLANET_R, CY - PLANET_R, CX + PLANET_R, CY + PLANET_R],
        fill=HABIT,
    )

    # Moon on the ring.
    mx, my = moon_pos()
    d.ellipse([mx - MOON_R, my - MOON_R, mx + MOON_R, my + MOON_R], fill=INK)

    return img.resize((size, size), Image.LANCZOS)


def draw_legacy(size: int) -> Image.Image:
    """Full-bleed icon: ground background + the same motif."""
    img = Image.new("RGBA", (CANVAS, CANVAS), GROUND)
    motif = draw_foreground(CANVAS)
    img = Image.alpha_composite(img, motif)
    return img.resize((size, size), Image.LANCZOS)


LEGACY = {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}
FOREGROUND = {"mdpi": 108, "hdpi": 162, "xhdpi": 216, "xxhdpi": 324, "xxxhdpi": 432}


def main() -> None:
    for dpi, px in LEGACY.items():
        path = os.path.join(RES, f"mipmap-{dpi}", "ic_launcher.png")
        draw_legacy(px).save(path)
        print("wrote", path)

    for dpi, px in FOREGROUND.items():
        path = os.path.join(RES, f"mipmap-{dpi}", "ic_launcher_foreground.png")
        draw_foreground(px).save(path)
        print("wrote", path)

    anydpi = os.path.join(RES, "mipmap-anydpi-v26")
    os.makedirs(anydpi, exist_ok=True)
    with open(os.path.join(anydpi, "ic_launcher.xml"), "w") as f:
        f.write(
            '<?xml version="1.0" encoding="utf-8"?>\n'
            '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
            '    <background android:drawable="@color/ic_launcher_background"/>\n'
            '    <foreground android:drawable="@mipmap/ic_launcher_foreground"/>\n'
            '    <monochrome android:drawable="@mipmap/ic_launcher_foreground"/>\n'
            '</adaptive-icon>\n'
        )
    print("wrote", os.path.join(anydpi, "ic_launcher.xml"))

    values = os.path.join(RES, "values")
    os.makedirs(values, exist_ok=True)
    with open(os.path.join(values, "colors.xml"), "w") as f:
        f.write(
            '<?xml version="1.0" encoding="utf-8"?>\n'
            "<resources>\n"
            '    <color name="ic_launcher_background">#FF121214</color>\n'
            "</resources>\n"
        )
    print("wrote", os.path.join(values, "colors.xml"))


if __name__ == "__main__":
    main()
