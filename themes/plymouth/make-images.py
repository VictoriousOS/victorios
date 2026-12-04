#!/usr/bin/python3
# SPDX-License-Identifier: MIT
"""Draw the images of the VictoriOS boot screen (Plymouth, victorios.plymouth) into images/:

  watermark.png        the VictoriOS flag with the name under it, in the middle of the screen
  throbber-NNNN.png    the spinner: five gold dots chasing round a circle
  entry.png, bullet.png, lock.png, capslock.png   the password box (encrypted disks)

Needs PIL, rsvg-convert (librsvg2-bin) and Noto Sans (fonts-noto-core). Run it again after
changing ../flag.svg:
  docker run --rm -v "$PWD:/src" -w /src/themes/plymouth ubuntu:26.04 sh -c \
    'apt-get update -qq && apt-get install -y -qq python3-pil librsvg2-bin fonts-noto-core >/dev/null && python3 make-images.py'
"""
import math
import subprocess
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

HERE = Path(__file__).resolve().parent
OUT = HERE / "images"
GOLD = (245, 198, 107)
TEXT = (232, 236, 255)
FONT = "/usr/share/fonts/truetype/noto/NotoSans-Bold.ttf"
SS = 4  # supersampling


def flag(size):
    png = OUT / "_flag.png"
    subprocess.run(["rsvg-convert", "-w", str(size), "-h", str(size), "-o", str(png),
                    str(HERE.parent / "flag.svg")], check=True)
    im = Image.open(png).convert("RGBA")
    png.unlink()
    return im


def watermark():
    f = flag(160)
    font = ImageFont.truetype(FONT, 30 * SS)
    text = "VictoriOS"
    box = font.getbbox(text)
    tw, th = box[2] - box[0], box[3] - box[1]
    label = Image.new("RGBA", (tw + 8 * SS, th + 8 * SS), (0, 0, 0, 0))
    ImageDraw.Draw(label).text((4 * SS - box[0], 4 * SS - box[1]), text, font=font, fill=TEXT)
    label = label.resize((label.width // SS, label.height // SS), Image.LANCZOS)
    w = max(f.width, label.width)
    im = Image.new("RGBA", (w, f.height + 14 + label.height), (0, 0, 0, 0))
    im.alpha_composite(f, ((w - f.width) // 2, 0))
    im.alpha_composite(label, ((w - label.width) // 2, f.height + 14))
    im.save(OUT / "watermark.png", optimize=True)


def ease(t):
    """0..1 -> 0..1, fast at the bottom of the circle and slow over the top."""
    return t - math.sin(2 * math.pi * t) / (2 * math.pi) * 0.85


def throbber(frames=60, size=60, radius=22, dot=3.0, dots=5, lag=0.07):
    for n in range(frames):
        im = Image.new("RGBA", (size * SS, size * SS), (0, 0, 0, 0))
        d = ImageDraw.Draw(im)
        c = size * SS / 2
        for i in range(dots):
            t = (n / frames - i * lag) % 1.0
            a = 2 * math.pi * ease(t) + math.pi / 2     # start at the bottom, go clockwise
            x, y = c + radius * SS * math.cos(a), c + radius * SS * math.sin(a)
            r = dot * SS
            d.ellipse((x - r, y - r, x + r, y + r), fill=GOLD + (255,))
        im.resize((size, size), Image.LANCZOS).save(OUT / f"throbber-{n + 1:04d}.png", optimize=True)


def dialog():
    # the box the password goes in, its bullets, and the lock and Caps Lock signs
    w, h = 300, 34
    im = Image.new("RGBA", (w * SS, h * SS), (0, 0, 0, 0))
    ImageDraw.Draw(im).rounded_rectangle((0, 0, w * SS - 1, h * SS - 1), radius=4 * SS,
                                         fill=(20, 24, 48, 255), outline=TEXT + (200,), width=SS)
    im.resize((w, h), Image.LANCZOS).save(OUT / "entry.png", optimize=True)

    im = Image.new("RGBA", (10 * SS, 10 * SS), (0, 0, 0, 0))
    ImageDraw.Draw(im).ellipse((SS, SS, 9 * SS, 9 * SS), fill=TEXT + (255,))
    im.resize((10, 10), Image.LANCZOS).save(OUT / "bullet.png", optimize=True)

    s = 28
    im = Image.new("RGBA", (s * SS, s * SS), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rounded_rectangle((5 * SS, 12 * SS, 23 * SS, 26 * SS), radius=2 * SS, fill=GOLD + (255,))
    d.arc((8 * SS, 2 * SS, 20 * SS, 20 * SS), 180, 360, fill=GOLD + (255,), width=3 * SS)
    d.line((8 * SS + SS, 11 * SS, 8 * SS + SS, 13 * SS), fill=GOLD + (255,), width=3 * SS)
    d.line((20 * SS - SS, 11 * SS, 20 * SS - SS, 13 * SS), fill=GOLD + (255,), width=3 * SS)
    im.resize((s, s), Image.LANCZOS).save(OUT / "lock.png", optimize=True)

    font = ImageFont.truetype(FONT, 13 * SS)
    text = "Caps Lock is on"
    box = font.getbbox(text)
    im = Image.new("RGBA", (box[2] - box[0] + 4 * SS, box[3] - box[1] + 4 * SS), (0, 0, 0, 0))
    ImageDraw.Draw(im).text((2 * SS - box[0], 2 * SS - box[1]), text, font=font, fill=GOLD)
    im.resize((im.width // SS, im.height // SS), Image.LANCZOS).save(OUT / "capslock.png", optimize=True)


if __name__ == "__main__":
    OUT.mkdir(exist_ok=True)
    for old in OUT.glob("*.png"):
        old.unlink()
    watermark()
    throbber()
    dialog()
    print("wrote", len(list(OUT.glob("*.png"))), "images to", OUT)
