#!/usr/bin/env python3
"""Bakes the phone controls into plain pictures (assets/ui/touch). The game shows them as
ordinary textured rectangles, the same simple thing the menus are made of."""
import os
from PIL import Image, ImageDraw

SCALE = 2          # pixels in the file per pixel of the 1280x720 design
SS = 4             # drawn this much larger, then shrunk, for smooth edges
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "ui", "touch")


class Art:
    def __init__(self, half_w, half_h=None):
        self.hw = half_w
        self.hh = half_h or half_w
        self.size = (int(self.hw * 2 * SCALE * SS), int(self.hh * 2 * SCALE * SS))
        self.img = Image.new("RGBA", self.size, (255, 255, 255, 0))

    def _p(self, x, y):
        return ((x + self.hw) * SCALE * SS, (y + self.hh) * SCALE * SS)

    def _paint(self, draw, colour, alpha):
        mask = Image.new("L", self.size, 0)
        draw(ImageDraw.Draw(mask))
        layer = Image.new("RGBA", self.size, colour + (0,))
        layer.putalpha(mask.point(lambda v: round(v * alpha)))
        self.img = Image.alpha_composite(self.img, layer)

    def circle(self, x, y, r, colour, alpha):
        self._paint(lambda d: d.ellipse([*self._p(x - r, y - r), *self._p(x + r, y + r)], fill=255), colour, alpha)

    def ring(self, x, y, r, width, colour, alpha):
        o = r + width / 2
        self._paint(lambda d: d.ellipse([*self._p(x - o, y - o), *self._p(x + o, y + o)], outline=255,
                                        width=round(width * SCALE * SS)), colour, alpha)

    def rect(self, x, y, w, h, colour, alpha):
        self._paint(lambda d: d.rectangle([*self._p(x, y), *self._p(x + w, y + h)], fill=255), colour, alpha)

    def line(self, points, width, colour, alpha):
        def draw(d):
            pts = [self._p(*p) for p in points]
            w = width * SCALE * SS
            d.line(pts, fill=255, width=round(w), joint="curve")
            for px, py in pts:
                d.ellipse([px - w / 2, py - w / 2, px + w / 2, py + w / 2], fill=255)
        self._paint(draw, colour, alpha)

    def disc(self, r, alpha):
        """A faint dark pool with soft edges, never a hard circle."""
        for i in range(5):
            self.circle(0, 0, r * (1.0 - i * 0.13), BLACK, alpha * 0.28)

    def save(self, name):
        small = (self.size[0] // SS, self.size[1] // SS)
        self.img.convert("RGBa").resize(small, Image.LANCZOS).convert("RGBA").save(os.path.join(OUT, name + ".png"))


WHITE = (255, 255, 255)
BLACK = (0, 0, 0)


def pause():
    a = Art(40)
    a.disc(38, 0.4)
    a.ring(0, 0, 30, 1.5, WHITE, 0.24)
    for x in (-9, 3):
        a.rect(x - 1, -14, 8, 28, BLACK, 0.35)
        a.rect(x, -13, 6, 26, WHITE, 0.72)
    a.save("pause")


def crouch(name, low):
    a = Art(44)
    a.disc(42, 0.3)
    a.ring(0, 0, 33, 2.0 if low else 1.5, WHITE, 0.4 if low else 0.18)
    way = -1 if low else 1
    for y in (-9, 5):
        a.line([(-13, (y - 3) * way), (0, (y + 7) * way), (13, (y - 3) * way)], 3.5, WHITE, 0.85 if low else 0.55)
    a.save(name)


def breath():
    a = Art(76)
    a.disc(74, 0.55)
    a.ring(0, 0, 56, 3.0, WHITE, 0.2)
    a.save("breath")


def stick():
    a = Art(102)
    a.circle(0, 0, 100, WHITE, 0.03)
    a.ring(0, 0, 100, 2.0, WHITE, 0.14)
    a.save("stick_base")
    for name, fill in (("stick_knob", 0.14), ("stick_knob_run", 0.22)):
        a = Art(38)
        a.circle(0, 0, 36, WHITE, fill)
        a.ring(0, 0, 36, 1.5, WHITE, 0.24)
        a.save(name)
    a = Art(20, 16)
    for y in (6.5, -6.5):
        a.line([(-16, y + 6), (0, y - 6), (16, y + 6)], 3.0, WHITE, 0.35)
    a.save("run")


def small():
    a = Art(4)
    a.circle(0, 0, 3.2, WHITE, 1.0)
    a.save("dot")
    for name, r in (("disc_torch", 66), ("disc_hand", 54)):
        a = Art(r + 2)
        a.disc(r, 0.3 if name == "disc_torch" else 0.42)
        a.save(name)


def beam():
    """The faint light leaving the lens; the middle of the picture is the lens."""
    half = 100
    a = Art(half)
    dx, dy = 0.86, -0.5
    length = (dx * dx + dy * dy) ** 0.5
    dx, dy = dx / length, dy / length
    sx, sy = -dy, dx
    px = a.size[0]
    layers = []
    for spread in (18.0, 32.0, 46.0):
        alpha = Image.new("L", (px // SS, px // SS), 0)
        pixels = alpha.load()
        for j in range(alpha.size[1]):
            for i in range(alpha.size[0]):
                x, y = (i + 0.5) / SCALE - half, (j + 0.5) / SCALE - half
                along, across = x * dx + y * dy, x * sx + y * sy
                if 0.0 <= along <= 78.0 and abs(across) <= 13.0 + (spread - 13.0) * along / 78.0:
                    pixels[i, j] = round(255 * 0.13 * (1.0 - along / 78.0))
        layer = Image.new("RGBA", alpha.size, (255, 242, 191, 0))
        layer.putalpha(alpha)
        layers.append(layer)
    out = layers[0]
    for layer in layers[1:]:
        out = Image.alpha_composite(out, layer)
    out.save(os.path.join(OUT, "beam.png"))


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    pause()
    crouch("crouch", False)
    crouch("stand", True)
    breath()
    stick()
    small()
    beam()
