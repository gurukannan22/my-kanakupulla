"""Generates the Kanakupulla logo files in assets/brand/.

The mark is the in-app Brand widget scaled up: three rounded bars, tilted
15 degrees, bottom-aligned, plus the "." accent dot from the wordmark.

    python3 -I tool/make_logo.py

Writes SVG masters and PNGs (drawn with Pillow, 4x supersampled).
"""

import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

OUT = Path(__file__).resolve().parent.parent / "assets" / "brand"
SIZE = 1024
SS = 4  # supersampling factor for the PNGs

GREEN = "#245c43"
INK = "#202a25"
DOT = "#92aa70"
ON_DARK = ("#f4f6ef", "#a8c98c", "#dbe7c9", "#c9dbb0")
ON_LIGHT = (GREEN, "#79a26b", "#b2c29c", DOT)

# (x, y, w, h) in the unrotated 1024 frame; rotated 15deg about PIVOT.
BARS = [(314, 550, 100, 280), (462, 410, 100, 420), (610, 490, 100, 340)]
DOT_C, DOT_R = (770, 790), 34
PIVOT = (512, 540)
ANGLE = 15
CENTER_SHIFT = (-18, -124)  # moves the mark to the tile's optical centre
ADAPTIVE_SCALE = 0.78  # keeps the mark inside Android's 66/108 safe circle
MARK_CENTER = (530, 636)  # visual centre of the mark before shifting


# --------------------------------------------------------------------- SVG

def svg_mark(colors, transform):
    c1, c2, c3, dot = colors
    rects = "\n".join(
        f'      <rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{w // 2}" fill="{c}"/>'
        for (x, y, w, h), c in zip(BARS, (c1, c2, c3))
    )
    return (
        f'  <g transform="{transform}">\n'
        f'    <g transform="rotate({ANGLE} {PIVOT[0]} {PIVOT[1]})">\n{rects}\n    </g>\n'
        f'    <circle cx="{DOT_C[0]}" cy="{DOT_C[1]}" r="{DOT_R}" fill="{dot}"/>\n'
        f"  </g>"
    )


def svg(body, view=f"0 0 {SIZE} {SIZE}"):
    return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="{view}">\n{body}\n</svg>\n'


CENTER_T = f"translate({CENTER_SHIFT[0]} {CENTER_SHIFT[1]})"
ADAPT_T = (
    f"translate({SIZE // 2} {SIZE // 2}) scale({ADAPTIVE_SCALE}) "
    f"translate({-MARK_CENTER[0]} {-MARK_CENTER[1]})"
)
TILE = f'  <rect width="{SIZE}" height="{SIZE}" rx="232" fill="{GREEN}"/>'


# --------------------------------------------------------------------- PNG

def png_mark(colors, scale=1.0, shift=CENTER_SHIFT, center=None):
    """Draws the mark on a transparent SIZE x SIZE canvas."""
    s = SIZE * SS
    c1, c2, c3, dot = colors
    bars = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    d = ImageDraw.Draw(bars)
    for (x, y, w, h), c in zip(BARS, (c1, c2, c3)):
        d.rounded_rectangle(
            [x * SS, y * SS, (x + w) * SS, (y + h) * SS], radius=w // 2 * SS, fill=c
        )
    # PIL rotates counter-clockwise for positive angles; SVG is clockwise.
    bars = bars.rotate(-ANGLE, resample=Image.BICUBIC, center=(PIVOT[0] * SS, PIVOT[1] * SS))
    d = ImageDraw.Draw(bars)
    cx, cy = DOT_C
    d.ellipse([(cx - DOT_R) * SS, (cy - DOT_R) * SS, (cx + DOT_R) * SS, (cy + DOT_R) * SS], fill=dot)

    if center is None:  # simple translate
        out = Image.new("RGBA", (s, s), (0, 0, 0, 0))
        out.alpha_composite(bars, (shift[0] * SS, shift[1] * SS))
        return out
    # scale about the mark's visual centre, then place it at `center`
    scaled = bars.resize((int(s * scale), int(s * scale)), Image.LANCZOS)
    out = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    ox = int(center[0] * SS - MARK_CENTER[0] * SS * scale)
    oy = int(center[1] * SS - MARK_CENTER[1] * SS * scale)
    out.alpha_composite(scaled, (ox, oy)) if ox >= 0 and oy >= 0 else out.paste(scaled, (ox, oy), scaled)
    return out


def tile(rounded=True):
    s = SIZE * SS
    img = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    if rounded:
        d.rounded_rectangle([0, 0, s - 1, s - 1], radius=232 * SS, fill=GREEN)
    else:
        d.rectangle([0, 0, s, s], fill=GREEN)
    return img


def finish(img, size=SIZE):
    return img.resize((size, size), Image.LANCZOS)


def lockup_png():
    w, h = 1240 * SS, 320 * SS
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    icon = tile()
    icon.alpha_composite(png_mark(ON_DARK))
    icon = icon.resize((272 * SS, 272 * SS), Image.LANCZOS)
    img.alpha_composite(icon, (24 * SS, 24 * SS))
    font = None
    for path, idx in (("/System/Library/Fonts/Avenir Next.ttc", 2), ("/System/Library/Fonts/HelveticaNeue.ttc", 1)):
        try:
            font = ImageFont.truetype(path, 112 * SS, index=idx)
            break
        except OSError:
            continue
    if font is None:
        font = ImageFont.load_default(112 * SS)
    d = ImageDraw.Draw(img)
    x, y = 340 * SS, 200 * SS
    d.text((x, y), "kanakupulla", font=font, fill=INK, anchor="ls")
    x += d.textlength("kanakupulla", font=font)
    d.text((x, y), ".", font=font, fill=DOT, anchor="ls")
    return img.resize((1240, 320), Image.LANCZOS)


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    files = {
        "logo.svg": svg(TILE + "\n" + svg_mark(ON_DARK, CENTER_T)),
        "logo_foreground.svg": svg(svg_mark(ON_DARK, ADAPT_T)),
        "logo_mark.svg": svg(svg_mark(ON_LIGHT, CENTER_T)),
    }
    for name, text in files.items():
        (OUT / name).write_text(text)

    icon = tile()
    icon.alpha_composite(png_mark(ON_DARK))
    finish(icon).save(OUT / "logo.png")

    square = tile(rounded=False)
    square.alpha_composite(png_mark(ON_DARK))
    finish(square).save(OUT / "logo_square.png")  # launcher source; Android masks it

    fg = png_mark(ON_DARK, scale=ADAPTIVE_SCALE, center=(SIZE // 2, SIZE // 2))
    finish(fg).save(OUT / "logo_foreground.png")

    finish(png_mark(ON_LIGHT)).save(OUT / "logo_mark.png")
    lockup_png().save(OUT / "logo_lockup.png")
    print("wrote", ", ".join(sorted(p.name for p in OUT.iterdir())), file=sys.stderr)
    android(icon, fg)


ANDROID_RES = OUT.parent.parent / "android" / "app" / "src" / "main" / "res"
DENSITIES = {"mdpi": 1, "hdpi": 1.5, "xhdpi": 2, "xxhdpi": 3, "xxxhdpi": 4}


def android(icon, fg):
    """Legacy (48dp) and adaptive (108dp layers) launcher icons."""
    for name, k in DENSITIES.items():
        folder = ANDROID_RES / f"mipmap-{name}"
        folder.mkdir(parents=True, exist_ok=True)
        finish(icon, int(48 * k)).save(folder / "ic_launcher.png")
        finish(fg, int(108 * k)).save(folder / "ic_launcher_foreground.png")
    anydpi = ANDROID_RES / "mipmap-anydpi-v26"
    anydpi.mkdir(exist_ok=True)
    (anydpi / "ic_launcher.xml").write_text(
        '<?xml version="1.0" encoding="utf-8"?>\n'
        '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
        '    <background android:drawable="@color/ic_launcher_background" />\n'
        '    <foreground android:drawable="@mipmap/ic_launcher_foreground" />\n'
        '    <monochrome android:drawable="@mipmap/ic_launcher_foreground" />\n'
        "</adaptive-icon>\n"
    )
    (ANDROID_RES / "values" / "colors.xml").write_text(
        '<?xml version="1.0" encoding="utf-8"?>\n<resources>\n'
        f'    <color name="ic_launcher_background">{GREEN}</color>\n'
        '    <color name="launch_background">#F7F8F5</color>\n'
        "</resources>\n"
    )
    print("wrote Android launcher icons", file=sys.stderr)


if __name__ == "__main__":
    main()
