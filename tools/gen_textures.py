#!/usr/bin/env python3
"""Generates every PBR texture of the game (albedo / normal / roughness). 100% procedural."""
import os
import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage

OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "textures")
N = 1024
rng = np.random.default_rng(1307)

def fbm(beta=2.0, lo=1, hi=512, sx=1.0, sy=1.0):
    """Tileable fractal noise (FFT filtered), normalised to 0..1."""
    fx = np.fft.fftfreq(N) * N * sx
    fy = np.fft.fftfreq(N) * N * sy
    r = np.sqrt(fx[None, :] ** 2 + fy[:, None] ** 2)
    amp = np.where((r >= lo) & (r <= hi), 1.0 / np.maximum(r, 1) ** (beta / 2 + 0.5), 0)
    ph = np.exp(2j * np.pi * rng.random((N, N)))
    a = np.fft.ifft2(amp * ph).real
    a -= a.mean()
    a /= a.std() + 1e-9
    return np.clip(a * 0.18 + 0.5, 0, 1)

def ss(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)

def mix(a, b, t):
    return a + (np.asarray(b, float) - a) * t[..., None]

def col(c):
    return np.ones((N, N, 3)) * np.array(c, float)

def cracks(count, length, width=1.4):
    im = Image.new("L", (N, N), 0)
    d = ImageDraw.Draw(im)
    for _ in range(count):
        x, y = rng.random(2) * N
        ang = rng.random() * 6.283
        for i in range(length):
            ang += rng.normal(0, 0.35)
            nx, ny = x + np.cos(ang) * 9, y + np.sin(ang) * 9
            w = max(1, int(round(width * (1 - i / length) + 0.5)))
            for ox in (-N, 0, N):
                for oy in (-N, 0, N):
                    d.line([(x + ox, y + oy), (nx + ox, ny + oy)], fill=255, width=w)
            x, y = nx, ny
            if rng.random() < 0.04:
                ang += rng.choice([-1.2, 1.2])
    return np.asarray(im, float) / 255.0

def streaks(count, top=0.0, maxlen=0.7, wmax=18):
    """Water / rust drips running downwards."""
    a = np.zeros((N, N))
    yy = np.arange(N)
    wob = fbm(2.5, 2, 60)
    for _ in range(count):
        x = rng.integers(N); y0 = int(top * N + rng.random() * 0.12 * N)
        ln = int((0.15 + rng.random() * maxlen) * N); w = 2 + rng.random() * wmax
        fade = np.where((yy >= y0) & (yy < y0 + ln), 1 - (yy - y0) / ln, 0)
        dx = ((np.arange(N)[None, :] - x + N / 2) % N) - N / 2
        dx = dx + (wob - 0.5) * 14
        a = np.maximum(a, np.exp(-(dx / w) ** 2) * fade[:, None] * (0.35 + 0.65 * rng.random()))
    return a * ss(0.2, 0.75, fbm(1.6, 3, 300, 3, 1))

def save(name, albedo, height, rough, strength=4.0):
    os.makedirs(OUT, exist_ok=True)
    Image.fromarray(np.clip(albedo * 255, 0, 255).astype(np.uint8)).save(f"{OUT}/{name}_a.jpg", quality=92)
    h = ndimage.gaussian_filter(height, 0.7, mode="wrap")
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * strength * N / 256
    dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * strength * N / 256
    n = np.dstack([-dx, dy, np.ones_like(h)])          # OpenGL convention (Godot)
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    Image.fromarray(((n * 0.5 + 0.5) * 255).astype(np.uint8)).save(f"{OUT}/{name}_n.png")
    Image.fromarray(np.clip(rough * 255, 0, 255).astype(np.uint8)).save(f"{OUT}/{name}_r.jpg", quality=92)
    print("texture", name)

yy, xx = np.mgrid[0:N, 0:N] / N      # yy: 0 = top
grain = fbm(0.6, 60, 512)

def wall(name, paint_low, paint_high, damage):
    """One tile = 3.2 m x 3.2 m, full wall height (top of image = ceiling)."""
    big, mid = fbm(2.6, 1, 80), fbm(1.8, 4, 300)
    height = 0.5 + (grain - 0.5) * 0.025 + (big - 0.5) * 0.05
    wains = 1 - ss(-0.002, 0.002, 0.62 - yy)           # lower painted part
    base = mix(col(paint_high), paint_low, wains)
    base *= (0.9 + 0.2 * big)[..., None]
    # peeling paint -> plaster -> concrete
    pn = fbm(2.1, 3, 400) + 0.35 * (fbm(2.8, 1, 30) - 0.5) + 0.12 * ss(0.75, 1.0, yy)
    peel = ss(damage, damage + 0.006, pn)
    edge = ss(damage - 0.035, damage, pn) * (1 - peel)
    plaster = mix(col((0.52, 0.47, 0.39)), (0.39, 0.35, 0.29), ss(0.3, 0.7, mid))
    deep = ss(damage + 0.09, damage + 0.1, pn)
    plaster = mix(plaster, (0.30, 0.28, 0.26), deep)
    plaster *= (0.85 + 0.3 * grain)[..., None]
    base = mix(base, plaster, peel)
    base *= (1 + 0.22 * edge * (grain > 0.45))[..., None]
    height += edge * 0.045 - peel * 0.07 - deep * 0.06 + peel * (grain - 0.5) * 0.09
    # wood-like trim line between the two paints
    trim = np.exp(-((yy - 0.62) / 0.006) ** 2)
    base = mix(base, (0.12, 0.10, 0.08), np.clip(trim * 1.2, 0, 1) * (1 - peel * 0.7))
    height += trim * 0.09
    # grime, damp, drips, mould
    base = mix(base, (0.10, 0.085, 0.055), streaks(34, 0.0, 0.75) * 0.8)
    base = mix(base, (0.17, 0.07, 0.025), streaks(9, 0.0, 0.5, 7) * 0.75)
    damp = ss(0.05, 0.3, yy - 0.74 + (fbm(2.4, 2, 120) - 0.5) * 0.4)
    base = mix(base, (0.09, 0.08, 0.055), damp * 0.72)
    topd = ss(0.0, 0.18, 0.1 - yy + (fbm(2.4, 2, 90) - 0.5) * 0.35)
    base = mix(base, (0.16, 0.12, 0.06), topd * 0.7)
    mould = ss(0.62, 0.75, fbm(2.0, 3, 200)) * (grain > 0.52) * np.clip(damp + topd + 0.12, 0, 1)
    base = mix(base, (0.025, 0.035, 0.02), mould * 0.85)
    cr = cracks(9, 90, 1.0)
    # hairlines that fade in and out, widened a little where the paint has let go
    cr = np.clip(ndimage.gaussian_filter(cr, 0.8, mode="wrap") * 1.15, 0, 1) * (0.12 + 0.88 * ss(0.44, 0.62, mid))
    base = mix(base, (0.14, 0.12, 0.095), cr * 0.55)
    height -= cr * 0.035
    rough = 0.62 + 0.28 * peel + (mid - 0.5) * 0.25 - damp * 0.2
    save(name, base, height, rough, 3.2)

wall("wall", (0.23, 0.33, 0.29), (0.60, 0.58, 0.49), 0.69)
wall("wall_blue", (0.20, 0.27, 0.33), (0.55, 0.55, 0.50), 0.715)

def floor_tiles(name, tiles, c1, c2, wet):
    s = N // tiles
    iy, ix = np.mgrid[0:N, 0:N]
    tx, ty = (ix // s), (iy // s)
    check = ((tx + ty) % 2).astype(float)
    base = mix(col(c1), c2, check)
    tint = rng.random((tiles, tiles))[ty, tx]
    base *= (0.84 + 0.28 * tint)[..., None]
    base *= (0.78 + 0.44 * fbm(2.0, 3, 400))[..., None]
    gx = np.minimum(ix % s, s - ix % s); gy = np.minimum(iy % s, s - iy % s)
    gd = np.minimum(gx, gy) + (fbm(1.2, 30, 300) - 0.5) * 5
    grout = 1 - ss(1.5, 3.5, gd)
    height = 0.5 + ss(1.5, 9, gd) * 0.06 + (tint - 0.5) * 0.012 + (grain - 0.5) * 0.008
    base = mix(base, (0.075, 0.062, 0.045), grout)
    dirt = ss(0.45, 0.72, fbm(2.3, 2, 300))
    base = mix(base, (0.11, 0.085, 0.052), dirt * 0.68)
    base = mix(base, (0.1, 0.08, 0.05), np.clip((1 - ss(3, 24, gd)) * 0.55, 0, 1))
    cr = cracks(14, 40, 2.0)
    broken = ss(0.70, 0.71, fbm(2.2, 4, 300))
    base = mix(base, (0.18, 0.16, 0.13), broken * 0.9)
    base *= (1 - broken * 0.35 * (grain - 0.5))[..., None]
    base = mix(base, (0.045, 0.038, 0.03), cr * 0.9)
    height -= cr * 0.035 + broken * 0.055 + broken * (grain - 0.5) * 0.05
    puddle = ss(wet, wet + 0.035, fbm(3.0, 2, 40))
    base *= (1 - 0.42 * puddle)[..., None]
    rough = 0.34 + dirt * 0.42 + grout * 0.5 + broken * 0.45 + (grain - 0.5) * 0.12
    rough = rough * (1 - puddle) + 0.035 * puddle
    height = height * (1 - puddle) + (0.54) * puddle
    save(name, base, height, rough, 4.0)

floor_tiles("floor", 4, (0.40, 0.38, 0.31), (0.19, 0.22, 0.19), 0.615)
floor_tiles("tiles_white", 8, (0.60, 0.60, 0.54), (0.55, 0.57, 0.52), 0.66)

def ceiling():
    base = col((0.43, 0.41, 0.35)) * (0.86 + 0.28 * fbm(2.2, 2, 400))[..., None]
    iy, ix = np.mgrid[0:N, 0:N]
    s = N // 4
    gd = np.minimum(np.minimum(ix % s, s - ix % s), np.minimum(iy % s, s - iy % s))
    height = 0.5 + ss(2, 7, gd) * 0.05 + (grain - 0.5) * 0.03
    base *= (0.55 + 0.45 * ss(1, 6, gd))[..., None]
    st = fbm(2.8, 2, 120)
    base = mix(base, (0.23, 0.15, 0.06), ss(0.58, 0.72, st) * 0.7)
    ring = np.exp(-((st - 0.6) / 0.007) ** 2)
    base = mix(base, (0.14, 0.08, 0.03), ring * 0.7)
    base = mix(base, (0.03, 0.035, 0.025), ss(0.72, 0.8, st) * (grain > 0.5) * 0.9)
    cr = cracks(7, 70, 1.8)
    base = mix(base, (0.06, 0.05, 0.04), cr)
    save("ceiling", base, height - cr * 0.06, 0.88 + (grain - 0.5) * 0.15, 3.0)
ceiling()

def wood():
    warp = (fbm(2.8, 1, 40) - 0.5)
    g = np.sin((xx * 38 + warp * 9 + fbm(2.0, 2, 90, 1, 5) * 2.4) * np.pi * 2) * 0.5 + 0.5
    fine = fbm(1.0, 20, 512, 1, 9)
    base = mix(col((0.17, 0.095, 0.048)), (0.30, 0.185, 0.095), g * 0.6 + fine * 0.4)
    plank = (xx * 6) % 1.0
    gap = 1 - ss(0.004, 0.018, np.minimum(plank, 1 - plank))
    base *= (0.8 + 0.4 * rng.random(6)[(xx * 6).astype(int)])[..., None]
    base = mix(base, (0.025, 0.017, 0.01), gap)
    worn = ss(0.55, 0.75, fbm(2.0, 3, 300))
    base = mix(base, (0.36, 0.29, 0.2), worn * 0.35)
    cr = cracks(12, 25, 1.2)
    base = mix(base, (0.03, 0.02, 0.012), cr * 0.8)
    save("wood", base, 0.5 + fine * 0.035 - gap * 0.08 - cr * 0.04, 0.52 + worn * 0.3 + (fine - 0.5) * 0.2, 3.0)
wood()

def metal(name, paint, rust_amt, chips=True):
    big = fbm(2.4, 2, 300)
    base = col(paint) * (0.88 + 0.24 * big)[..., None]
    rn = fbm(2.0, 3, 450) + 0.25 * (fbm(2.8, 1, 25) - 0.5)
    rust = ss(rust_amt, rust_amt + 0.02, rn)
    halo = ss(rust_amt - 0.09, rust_amt, rn) * (1 - rust)
    rc = mix(col((0.22, 0.085, 0.025)), (0.09, 0.04, 0.018), ss(0.3, 0.75, fbm(1.2, 10, 450)))
    rc = mix(rc, (0.38, 0.18, 0.05), ss(0.68, 0.8, grain))
    base = mix(base, (0.27, 0.17, 0.07), halo * 0.65)
    base = mix(base, rc, rust)
    base = mix(base, (0.16, 0.075, 0.025), streaks(40, rng.random() * 0.2, 0.55, 5) * 0.7)
    sc = cracks(40, 9, 0.8)
    base = mix(base, (0.42, 0.40, 0.37), sc * 0.45)
    height = 0.5 + rust * (grain - 0.5) * 0.09 - rust * 0.015 + halo * 0.012 - sc * 0.01
    rough = 0.42 + rust * 0.43 + halo * 0.2 + (big - 0.5) * 0.25
    save(name, base, height, rough, 3.0)

metal("metal_rust", (0.19, 0.17, 0.15), 0.53)
metal("metal_paint", (0.50, 0.52, 0.47), 0.66)
metal("metal_green", (0.16, 0.25, 0.22), 0.64)
metal("steel", (0.46, 0.47, 0.48), 0.74)

def concrete():
    a, b = fbm(2.3, 2, 300), fbm(1.2, 20, 512)
    base = col((0.30, 0.29, 0.27)) * (0.65 + 0.5 * a + 0.2 * b)[..., None]
    pits = ss(0.74, 0.78, fbm(0.8, 50, 300))
    cr = cracks(12, 60, 1.8)
    base *= (1 - 0.45 * pits - 0.7 * cr)[..., None]
    base = mix(base, (0.08, 0.065, 0.04), streaks(20) * 0.7)
    save("concrete", base, 0.5 + (b - 0.5) * 0.06 - pits * 0.05 - cr * 0.06, 0.85 + (a - 0.5) * 0.2, 3.5)
concrete()

def fabric():
    iy, ix = np.mgrid[0:N, 0:N]
    weave = (np.sin(ix * np.pi / 3) * np.sin(iy * np.pi / 3)) * 0.5 + 0.5
    folds = fbm(3.0, 2, 24)
    base = col((0.52, 0.49, 0.40)) * (0.82 + 0.18 * weave + 0.12 * (fbm(1.5, 8, 300) - 0.5))[..., None]
    stripe = (((ix // 64) % 2 == 0) & ((ix % 64) < 9)).astype(float)
    base = mix(base, (0.24, 0.29, 0.34), stripe * 0.6)
    st = fbm(2.6, 2, 120)
    base = mix(base, (0.30, 0.19, 0.07), ss(0.56, 0.7, st) * 0.65)
    base = mix(base, (0.14, 0.07, 0.03), np.exp(-((st - 0.58) / 0.006) ** 2) * 0.6)
    base = mix(base, (0.13, 0.025, 0.015), ss(0.76, 0.80, fbm(2.2, 3, 200)) * 0.75)
    save("fabric", base, 0.5 + weave * 0.012 + folds * 0.22, 0.93 - weave * 0.05, 3.0)
fabric()

def skin():
    a, b, c = fbm(2.4, 2, 120), fbm(1.4, 14, 400), fbm(3.0, 2, 40)
    base = mix(col((0.50, 0.47, 0.41)), (0.31, 0.29, 0.28), ss(0.35, 0.68, a))
    base = mix(base, (0.27, 0.17, 0.16), ss(0.58, 0.76, c) * 0.7)
    base = mix(base, (0.40, 0.41, 0.31), ss(0.58, 0.75, fbm(2.2, 5, 150)) * 0.5)
    veins = 1 - ss(0.0, 0.024, np.abs(fbm(2.6, 5, 90) - 0.5))
    base = mix(base, (0.17, 0.17, 0.24), veins * 0.55 * ss(0.4, 0.6, a))
    pores = ss(0.66, 0.74, fbm(0.4, 90, 400))
    base *= (1 - pores * 0.22)[..., None]
    wr = 1 - ss(0.0, 0.05, np.abs(fbm(1.9, 12, 160, 1, 2.4) - 0.5))
    base *= (1 - wr * 0.16)[..., None]
    sores = ss(0.775, 0.81, fbm(2.0, 7, 200))
    base = mix(base, (0.15, 0.035, 0.025), sores)
    height = 0.5 - pores * 0.018 - wr * 0.035 + veins * 0.022 + (b - 0.5) * 0.045 - sores * 0.035
    save("skin", base, height, 0.52 - sores * 0.35 + (b - 0.5) * 0.3, 4.0)
skin()

def grime_decal(name, color, cover, splat=False):
    d = np.sqrt((xx - 0.5) ** 2 + (yy - 0.5) ** 2) * 2
    n = fbm(2.0, 3, 300)
    a = ss(cover, cover + (0.03 if splat else 0.25), n + (1 - d) * 0.55 - 0.3) * ss(1.0, 0.7, d)
    if splat:
        im = Image.new("L", (N, N), 0); dr = ImageDraw.Draw(im)
        for _ in range(260):
            ang = rng.random() * 6.283; rr = rng.random() ** 0.7 * N * 0.46
            x, y = N / 2 + np.cos(ang) * rr, N / 2 + np.sin(ang) * rr
            s = rng.random() ** 3 * 17 + 1.5
            dr.ellipse([x - s, y - s, x + s, y + s], fill=int(150 + rng.random() * 105))
        a = np.maximum(a, np.asarray(im, float) / 255)
    c = col(color) * (0.7 + 0.6 * fbm(1.8, 4, 200))[..., None]
    rgba = np.dstack([c, a])
    Image.fromarray(np.clip(rgba * 255, 0, 255).astype(np.uint8), "RGBA").resize((512, 512)).save(f"{OUT}/{name}.png")

grime_decal("decal_blood", (0.16, 0.008, 0.004), 0.55, True)
grime_decal("decal_dirt", (0.05, 0.04, 0.025), 0.42)

# flashlight projector: hot centre + lens rings
d = np.sqrt((xx - 0.5) ** 2 + (yy - 0.5) ** 2) * 2
v = ss(1.0, 0.82, d) * (0.42 + 0.58 * np.exp(-(d / 0.46) ** 2)) + 0.12 * np.exp(-((d - 0.74) / 0.05) ** 2)
v *= 0.9 + 0.2 * fbm(2.2, 2, 80)
Image.fromarray(np.clip(v * 255, 0, 255).astype(np.uint8)).convert("RGB").resize((512, 512)).save(f"{OUT}/flashlight.png")

# --- door faces (added in 1.7; appended so everything above stays the same) -------------------
DW, DH = 512, 1024          # one whole face: 1.26 m x 2.30 m

def door_noise(beta, lo, hi, sx=1.0, sy=1.0):
    return np.asarray(Image.fromarray((fbm(beta, lo, hi, sx, sy) * 255).astype(np.uint8)).crop((0, 0, DW, DH)), float) / 255

def door_face(name, paint, under, grain_amount, coverage):
    v, u = np.mgrid[0:DH, 0:DW].astype(float)
    u /= DW; v /= DH                                   # v: 0 at the top of the door
    big, mid, fine = door_noise(2.4, 2, 60), door_noise(1.8, 8, 200), door_noise(0.7, 60, 500)
    brush = door_noise(1.1, 10, 400, 1.0, 5.0)          # long vertical strokes
    base = np.ones((DH, DW, 3)) * np.array(paint, float)
    base *= (0.9 + 0.2 * big + 0.07 * (brush - 0.5) + 0.05 * (fine - 0.5))[..., None]
    # paint worn through along the edges, around the handle and where feet kick
    edge = np.exp(-np.minimum(u, 1 - u) / 0.025) + np.exp(-(1 - v) / 0.05)
    handle = np.exp(-(((u - 0.83) / 0.12) ** 2 + ((v - 0.53) / 0.075) ** 2))
    feet = ss(0.8, 1.0, v)
    wear = mid * 0.45 + fine * 0.2 + big * 0.35 + edge * 0.16 + handle * 0.12 + feet * 0.1
    chip_level = np.quantile(wear, 1.0 - coverage)      # share of the face that has lost its paint
    chips = ss(chip_level, chip_level + 0.012, wear)
    rim = np.clip(ss(chip_level - 0.022, chip_level, wear) - chips, 0, 1)
    wood = np.ones((DH, DW, 3)) * np.array(under, float)
    wood *= (0.75 + 0.5 * door_noise(1.3, 6, 300, 1.0, 7.0) * grain_amount + 0.25 * fine)[..., None]
    base = base + (wood - base) * chips[..., None]
    base *= (1 + 0.22 * rim)[..., None]                 # lifted paint catches the light
    def tint(c, t):
        return base + (np.array(c, float) - base) * np.clip(t, 0, 1)[..., None]
    base = tint((0.10, 0.075, 0.045), handle * ss(0.35, 0.75, mid) * 0.75)          # greasy hands
    base = tint((0.07, 0.055, 0.04), ss(0.86, 1.0, v + (mid - 0.5) * 0.12) * 0.7)   # floor grime
    scuff = ss(0.66, 0.74, door_noise(1.2, 12, 300, 5.0, 1.0)) * ss(0.78, 0.9, v)
    base = tint((0.05, 0.045, 0.04), scuff * 0.6)
    drip = door_noise(2.0, 4, 200, 0.7, 5.0)
    base = tint((0.17, 0.10, 0.045), ss(0.62, 0.78, drip) * ss(0.55, 0.05, v) * 0.35)
    height = 0.5 - chips * 0.035 + rim * 0.012 + (brush - 0.5) * 0.012 - chips * (brush - 0.5) * 0.04
    rough = 0.5 + 0.35 * chips + (mid - 0.5) * 0.25 - handle * 0.18
    Image.fromarray(np.clip(base * 255, 0, 255).astype(np.uint8)).save(f"{OUT}/{name}_a.jpg", quality=92)
    h = ndimage.gaussian_filter(height, 0.8)
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 12.0
    dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 12.0
    n = np.dstack([-dx, dy, np.ones_like(h)])
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    Image.fromarray(((n * 0.5 + 0.5) * 255).astype(np.uint8)).save(f"{OUT}/{name}_n.png")
    Image.fromarray(np.clip(rough * 255, 0, 255).astype(np.uint8)).save(f"{OUT}/{name}_r.jpg", quality=92)
    print("texture", name)

door_face("door_wood", (0.50, 0.50, 0.43), (0.24, 0.15, 0.085), 1.0, 0.055)
door_face("door_metal", (0.25, 0.33, 0.31), (0.23, 0.12, 0.065), 0.25, 0.045)
