#!/usr/bin/env python3
"""Synthesises every sound of the game (16-bit mono WAV). No external samples."""
import os, wave
import numpy as np
from scipy import signal

OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "audio")
os.makedirs(OUT, exist_ok=True)
SR = 22050
rng = np.random.default_rng(99)

def t(d): return np.arange(int(d * SR)) / SR
def noise(d): return rng.standard_normal(int(d * SR))
def lp(x, f, o=2): return signal.sosfilt(signal.butter(o, f, "low", fs=SR, output="sos"), x)
def hp(x, f, o=2): return signal.sosfilt(signal.butter(o, f, "high", fs=SR, output="sos"), x)
def bp(x, a, b, o=2): return signal.sosfilt(signal.butter(o, [a, b], "band", fs=SR, output="sos"), x)
def env(x, a, decay):
    tt = np.arange(len(x)) / SR
    return x * np.minimum(tt / max(a, 1e-4), 1) * np.exp(-tt / decay)

def reverb(x, tail=1.2, wet=0.25):
    ir = noise(tail) * np.exp(-t(tail) / (tail / 5))
    ir = lp(ir, 3500)
    ir /= np.sqrt(np.sum(ir ** 2))
    y = signal.fftconvolve(x, ir)
    y[:len(x)] += x * (1 / wet - 1)
    return y

def save(name, x, peak=0.9, loop=False):
    x = np.asarray(x, float)
    if loop:                                   # cross-fade the tail into the head
        f = SR
        r = np.linspace(0, 1, f)
        head = x[:f] * np.sqrt(r) + x[-f:] * np.sqrt(1 - r)
        x = np.concatenate([head, x[f:-f]])
    else:
        n = min(len(x), 200); x[-n:] *= np.linspace(1, 0, n)
    x = x / (np.abs(x).max() + 1e-9) * peak
    with wave.open(f"{OUT}/{name}.wav", "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((x * 32767).astype(np.int16).tobytes())

# ambience: low drone, wind through broken windows, distant metal
d = 24.0; tt = t(d)
drone = sum(np.sin(2 * np.pi * f * tt + rng.random() * 6) * (0.5 + 0.5 * np.sin(2 * np.pi * r * tt + rng.random() * 6))
            for f, r in ((41, .083), (43.5, .041), (62, .125), (87, .167), (30, .0417)))
wind = bp(noise(d), 180, 700) * (0.4 + 0.6 * lp(noise(d), 0.35) * 25).clip(0, 2)
amb = drone * 0.22 + wind * 0.22 + lp(noise(d), 120) * 0.5
for _ in range(9):
    at = rng.integers(SR, int((d - 5) * SR)); f0 = rng.uniform(220, 900)
    k = t(1.4); ping = sum(np.sin(2 * np.pi * f0 * m * k) * np.exp(-k * (3 + m)) for m in (1, 2.76, 5.4))
    r = reverb(ping, 2.5, 0.8) * rng.uniform(0.04, 0.12)
    amb[at:at + len(r)] += r[:len(amb) - at]
save("ambience", amb, 0.55, loop=True)

for i in range(4):                             # footsteps on gritty tile
    thump = env(lp(noise(0.22), 170 + i * 20), 0.004, 0.035) * 4
    grit = env(bp(noise(0.22), 1200, 4800), 0.012, 0.028) * 0.5
    save(f"step{i}", reverb(thump + grit, 0.5, 0.18), 0.7)
for i in range(3):                             # bare, wet monster steps
    thump = env(lp(noise(0.35), 120), 0.005, 0.07) * 6
    slap = env(bp(noise(0.35), 500, 2200), 0.003, 0.03)
    save(f"mstep{i}", reverb(thump + slap, 0.9, 0.3), 0.9)

def voice(d, f0, formants, rough, bend=0.0):
    k = t(d)
    f = f0 * (1 + bend * k / d + 0.06 * lp(noise(d), 7) * 8)
    ph = np.cumsum(f) / SR
    src = signal.sawtooth(2 * np.pi * ph) + signal.sawtooth(2 * np.pi * ph * 1.51) * 0.4 + noise(d) * rough
    src *= 1 + 0.8 * np.sign(np.sin(2 * np.pi * ph * 0.5))
    return sum(bp(src, c - w, c + w) * g for c, w, g in formants)

br = []
for part, (a, b, g) in enumerate(((250, 1300, 1.0), (180, 800, 0.8))):
    k = t(1.7)
    s = bp(noise(1.7), a, b) * np.sin(np.pi * k / 1.7) ** 1.5 * g
    s *= 1 + 0.7 * np.sin(2 * np.pi * (26 - part * 7) * k + 4 * lp(noise(1.7), 5))
    br += [s, np.zeros(int(0.25 * SR))]
br = np.concatenate(br)
save("breath", reverb(br + voice(len(br) / SR, 55, [(220, 70, 1), (600, 90, .4)], .3)[:len(br)] * 0.07, 0.8, 0.2), 0.8, loop=True)
g = voice(2.2, 68, [(320, 90, 1), (780, 130, .8), (2300, 300, .25)], 0.5, -0.25)
save("growl", reverb(g * np.sin(np.pi * t(2.2) / 2.2) ** 0.7, 1.6, 0.35), 0.9)
s = voice(1.9, 310, [(850, 200, 1), (1700, 350, 1), (3100, 500, .7)], 1.4, 0.55)
save("scream", reverb(np.tanh(env(s, 0.02, 1.1) * 3), 1.8, 0.3), 0.95)
k = t(2.2)
sting = sum(signal.sawtooth(2 * np.pi * f * k * (1 + 0.004 * np.sin(2 * np.pi * 6 * k))) for f in (196, 208, 277, 294, 415, 831))
save("sting", reverb(env(hp(sting, 150) + noise(2.2) * 1.5, 0.008, 0.55), 1.8, 0.3), 0.9)

hb = np.zeros(int(1.0 * SR))
for at, amp in ((0.0, 1.0), (0.22, 0.7)):
    k = t(0.2); p = np.sin(2 * np.pi * (62 - 90 * k) * k) * np.exp(-k * 28) * amp
    i = int(at * SR); hb[i:i + len(p)] += p
save("heartbeat", hb, 0.9)

def creak(d, base):
    k = t(d)
    f = base * (1 + 0.5 * np.sin(2 * np.pi * 0.7 * k) + 0.35 * lp(noise(d), 9) * 6)
    pulses = (np.diff(np.floor(np.cumsum(np.abs(f)) / SR), prepend=0) > 0).astype(float)
    y = sum(bp(pulses, c * 0.93, c * 1.07) for c in (base * 6, base * 11.3, base * 19))
    return y * np.sin(np.pi * k / d) ** 0.5
save("door", reverb(creak(1.1, 75) + env(lp(noise(1.1), 300), 0.01, 0.06) * 0.05, 1.2, 0.25), 0.8)
k = t(0.9)
slam = env(lp(noise(0.9), 400), 0.002, 0.09) * 4 + sum(np.sin(2 * np.pi * f * k) * np.exp(-k * 9) for f in (180, 427, 1013)) * 0.35
save("clang", reverb(slam, 1.8, 0.3), 0.9)
k = t(0.5)
pick = sum(np.sin(2 * np.pi * f * k) * np.exp(-k * 11) for f in (880, 1320, 2217)) + env(bp(noise(0.5), 2000, 6000), 0.001, 0.015) * 2
save("pickup", reverb(pick, 0.8, 0.2), 0.6)
save("click", env(bp(noise(0.08), 1500, 5000), 0.0005, 0.008), 0.6)
k = t(3.5)
power = (np.sin(2 * np.pi * np.cumsum(20 + 80 * np.minimum(k / 2.2, 1)) / SR) + 0.4 * np.sin(2 * np.pi * np.cumsum(40 + 160 * np.minimum(k / 2.2, 1)) / SR)) * np.minimum(k / 0.8, 1)
power[:int(.4 * SR)] += slam[:int(.4 * SR)] * 0.6
save("power", reverb(power, 1.0, 0.15), 0.8)
k = t(4.0)
buzz = np.tanh(np.sin(2 * np.pi * 100 * k) * 4) * 0.3 + bp(noise(4.0), 2500, 7000) * 0.06 * (lp(noise(4.0), 12) * 18).clip(0, 3)
save("buzz", buzz, 0.3, loop=True)
# --- added in 1.5 (appended so the sounds above stay byte-for-byte the same)
glass = env(hp(noise(1.1), 2500), 0.001, 0.06) * 2.5
for _ in range(26):                            # shards ringing as they land
    at = int(rng.uniform(0.0, 0.5) ** 1.5 * SR); k = t(0.3); f = rng.uniform(2200, 8200)
    ping = np.sin(2 * np.pi * f * k) * np.exp(-k * rng.uniform(18, 60)) * rng.uniform(0.2, 0.9)
    glass[at:at + len(ping)] += ping[:len(glass) - at]
save("glass", reverb(glass, 1.2, 0.22), 0.9)
kn = np.zeros(int(1.5 * SR))
for at in (0.0, 0.34, 0.72):
    k = t(0.3); hit = env(lp(noise(0.3), 700), 0.002, 0.03) * 5 + np.sin(2 * np.pi * 118 * k) * np.exp(-k * 22)
    kn[int(at * SR):int(at * SR) + len(hit)] += hit * rng.uniform(0.8, 1.0)
save("knock", reverb(kn, 1.5, 0.3), 0.9)
d = 2.6; k = t(d)
wh = np.zeros(len(k))
for centre in (900, 1700, 3100):               # breathy syllables without words
    wh += bp(noise(d), centre * 0.8, centre * 1.2) * np.clip(lp(noise(d), 4.5) * 30, 0, 1.4)
save("whisper", reverb(wh * np.sin(np.pi * k / d) ** 0.8, 1.6, 0.35), 0.8)
d = 9.0; k = t(d)
beat = np.zeros(len(k))
for i in range(int(d / 0.3125)):               # pounding pulse under a scraping string cluster
    at = int(i * 0.3125 * SR); b = t(0.28)
    hit = np.sin(2 * np.pi * (74 - 110 * b) * b) * np.exp(-b * 17) * (1.0 if i % 4 == 0 else 0.55)
    beat[at:at + len(hit)] += hit[:len(beat) - at]
strings = sum(signal.sawtooth(2 * np.pi * f * k * (1 + 0.003 * np.sin(2 * np.pi * r * k))) for f, r in ((110, 5.1), (116.5, 6.3), (233, 4.7), (466, 7.9), (494, 6.9)))
strings = bp(strings, 160, 2600) * (0.65 + 0.35 * np.sin(2 * np.pi * 1.6 * k) ** 2)
save("chase", beat * 1.7 + strings * 0.16 + bp(noise(d), 3000, 6000) * 0.05 * np.sin(2 * np.pi * 0.4 * k) ** 2, 0.8, loop=True)
print("audio done")
