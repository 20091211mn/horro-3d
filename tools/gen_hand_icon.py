#!/usr/bin/env python3
"""Draws the small white hand that marks what can be touched."""
import os
from PIL import Image, ImageDraw, ImageFilter

S = 1024
mask = Image.new("L", (S, S), 0)
d = ImageDraw.Draw(mask)

def capsule(a, b, w):
    d.line([a, b], fill=255, width=w)
    for x, y in (a, b):
        d.ellipse([x - w / 2, y - w / 2, x + w / 2, y + w / 2], fill=255)

for a, b in [((392, 560), (386, 236)), ((508, 540), (508, 170)), ((624, 550), (630, 214)), ((730, 600), (742, 346))]:
    capsule(a, b, 100)
capsule((340, 720), (196, 540), 116)                      # thumb
d.polygon([(342, 520), (780, 560), (772, 760), (690, 880), (440, 880), (322, 760), (270, 640)], fill=255)
d.rounded_rectangle([400, 700, 735, 905], radius=100, fill=255)
mask = mask.filter(ImageFilter.GaussianBlur(5)).point(lambda v: max(0, min(255, (v - 128) * 4 + 128)))
shadow = mask.filter(ImageFilter.MaxFilter(21)).filter(ImageFilter.GaussianBlur(20))
out = Image.new("RGBA", (S, S), (0, 0, 0, 0))
out.paste((0, 0, 0, 255), (0, 0), shadow.point(lambda v: int(v * 0.55)))
white = Image.new("RGBA", (S, S), (255, 255, 255, 255))
white.putalpha(mask)
out.alpha_composite(white)
path = os.path.join(os.path.dirname(__file__), "..", "assets", "ui")
os.makedirs(path, exist_ok=True)
out.crop((90, 80, 850, 960)).resize((152, 176), Image.LANCZOS).save(os.path.join(path, "hand.png"))
