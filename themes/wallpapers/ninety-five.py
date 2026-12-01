#!/usr/bin/python3
# SPDX-License-Identifier: MIT
"""Draw ninety-five.jpg, the Victorious 95 wallpaper: a flat teal desktop (Windows 95's
default colour) with a pixel-art four-pointed star, its halo dithered, and two small
constellations. Needs Pillow.  python3 ninety-five.py [out.jpg]"""
import math
import random
import sys

from PIL import Image, ImageDraw

W, H, C = 1920, 1088, 8                     # the canvas, and the size of one "pixel"
TEAL, TEAL_LT = (0, 128, 128), (32, 160, 160)


def main(out):
    img = Image.new("RGB", (W, H), TEAL)
    d = ImageDraw.Draw(img)

    def cell(x, y, c):
        d.rectangle([x * C, y * C, x * C + C - 1, y * C + C - 1], fill=c)

    def star(cx, cy, r, pal):
        """A four-pointed star with concave sides (|x|^p + |y|^p <= 1), shaded center out."""
        p = 0.5
        for y in range(-r, r + 1):
            for x in range(-r, r + 1):
                v = (abs(x) / r) ** p + (abs(y) / r) ** p
                if v <= 1:
                    cell(cx + x, cy + y, pal[min(len(pal) - 1, int(v * len(pal)))])

    cx, cy = W // C // 2, H // C // 2
    # the halo: a checkerboard of lighter teal, thinning out
    for y in range(-26, 27):
        for x in range(-26, 27):
            r = math.hypot(x, y)
            if r < 26 and (x + y) % 2 == 0 and random.Random(x * 131 + y).random() < (1 - r / 26) ** 1.5:
                cell(cx + x, cy + y, TEAL_LT)
    star(cx, cy, 22, [(255, 255, 255), (255, 255, 200), (255, 240, 120), (240, 200, 64), (200, 150, 32)])
    # constellations: small stars joined by dotted lines
    pts = [(cx - 58, cy - 30), (cx - 40, cy - 44), (cx + 44, cy + 28), (cx + 66, cy + 40), (cx + 52, cy - 38)]
    for (x1, y1), (x2, y2) in [(pts[0], pts[1]), (pts[2], pts[3])]:
        n = max(abs(x2 - x1), abs(y2 - y1))
        for i in range(0, n + 1, 2):
            cell(round(x1 + (x2 - x1) * i / n), round(y1 + (y2 - y1) * i / n), TEAL_LT)
    for x, y in pts:
        star(x, y, 3, [(255, 255, 255), (255, 255, 200), (200, 230, 230)])
    img.save(out, quality=95)


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "ninety-five.jpg")
