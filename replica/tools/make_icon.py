#!/usr/bin/env python3
"""Draws the Forge app icon (original artwork): an anvil with a spark, on the teal accent.
Writes App/Assets.xcassets/AppIcon.appiconset/icon-1024.png (opaque, full-bleed square;
iOS rounds the corners itself) and a small preview next to this script."""
import json
import os

from PIL import Image, ImageDraw

S = 4                      # supersampling for smooth edges
N = 1024 * S
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, "..", ".."))
OUT_DIR = os.path.join(ROOT, "App", "Assets.xcassets", "AppIcon.appiconset")

TOP = (20, 122, 112)       # teal, a step lighter than the accent
BOTTOM = (6, 54, 50)       # deep teal
ANVIL = (244, 246, 245)
SHADOW = (4, 38, 35)
SPARK = (246, 190, 72)


def p(points):
    return [(x * S, y * S) for x, y in points]


def star(cx, cy, r, inner=0.28):
    pts = []
    for i in range(8):
        rad = r if i % 2 == 0 else r * inner
        import math
        a = math.pi / 4 * i - math.pi / 2
        pts.append((cx + rad * math.cos(a), cy + rad * math.sin(a)))
    return pts


def main():
    img = Image.new("RGB", (N, N))
    d = ImageDraw.Draw(img)
    for y in range(N):                                   # vertical gradient
        t = y / (N - 1)
        d.line([(0, y), (N, y)], fill=tuple(round(a + (b - a) * t) for a, b in zip(TOP, BOTTOM)))

    anvil = [(338, 430), (812, 430), (812, 506), (668, 574), (668, 640), (772, 712), (772, 772),
             (252, 772), (252, 712), (356, 640), (356, 574), (318, 536), (236, 508), (150, 446), (246, 430)]
    d.polygon(p([(x + 10, y + 18) for x, y in anvil]), fill=SHADOW)     # soft drop shadow
    d.polygon(p(anvil), fill=ANVIL)
    d.rectangle(p([(338, 430), (812, 452)]), fill=(255, 255, 255))      # bright striking face

    d.polygon(p(star(586, 268, 118)), fill=SPARK)                        # the spark
    d.polygon(p(star(724, 196, 46)), fill=SPARK)
    d.polygon(p(star(452, 186, 34)), fill=SPARK)

    icon = img.resize((1024, 1024), Image.LANCZOS)
    os.makedirs(OUT_DIR, exist_ok=True)
    icon.save(os.path.join(OUT_DIR, "icon-1024.png"), optimize=True)
    icon.resize((256, 256), Image.LANCZOS).save(os.path.join(HERE, "icon-preview.png"))

    contents = {
        "images": [{"filename": "icon-1024.png", "idiom": "universal", "platform": "ios", "size": "1024x1024"}],
        "info": {"author": "xcode", "version": 1},
    }
    with open(os.path.join(OUT_DIR, "Contents.json"), "w", encoding="utf-8", newline="\n") as fh:
        json.dump(contents, fh, indent=2)
    with open(os.path.join(ROOT, "App", "Assets.xcassets", "Contents.json"), "w", encoding="utf-8", newline="\n") as fh:
        json.dump({"info": {"author": "xcode", "version": 1}}, fh, indent=2)
    print("icon written")


if __name__ == "__main__":
    main()
