#!/usr/bin/env python3
"""Sculpts the creature as a signed distance field, meshes it (marching cubes) and skins it.
Output: assets/models/creature.json (bones) + creature.bin (mesh)."""
import json, os, sys
import numpy as np
from skimage.measure import marching_cubes

OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "models")
os.makedirs(OUT, exist_ok=True)

# bone: name, parent, joint position (metres, creature faces +Z, Y up)
BONES = [("hips", None, (0, 1.12, 0)), ("spine", "hips", (0, 1.30, -0.03)),
         ("chest", "spine", (0, 1.52, -0.07)), ("neck", "chest", (0, 1.80, 0.0)),
         ("head", "neck", (0, 1.93, 0.08))]
for s, k in ((1, "l"), (-1, "r")):
    BONES += [(f"uparm_{k}", "chest", (0.23 * s, 1.74, -0.04)), (f"forearm_{k}", f"uparm_{k}", (0.34 * s, 1.30, -0.07)),
              (f"hand_{k}", f"forearm_{k}", (0.39 * s, 0.86, 0.03)),
              (f"thigh_{k}", "hips", (0.11 * s, 1.10, 0)), (f"shin_{k}", f"thigh_{k}", (0.135 * s, 0.60, 0.04)),
              (f"foot_{k}", f"shin_{k}", (0.145 * s, 0.09, -0.03))]
IDX = {b[0]: i for i, b in enumerate(BONES)}
POS = {b[0]: np.array(b[2], float) for b in BONES}

prims = []   # (bone index, a, b, ra, rb, blend)
def cap(bone, a, b, ra, rb, k=0.035):
    prims.append((IDX[bone], np.array(a, float), np.array(b, float), ra, rb, k))

# torso: thin, hunched, visible ribs
cap("hips", (-0.08, 1.12, 0), (0.08, 1.12, 0), 0.085, 0.085)
cap("hips", (0, 1.12, -0.01), (0, 1.27, -0.03), 0.10, 0.07)
cap("spine", (0, 1.25, -0.04), (0, 1.48, -0.07), 0.070, 0.085, 0.05)
cap("chest", (0, 1.50, -0.06), (0, 1.66, -0.06), 0.115, 0.135, 0.06)
cap("chest", (-0.18, 1.74, -0.05), (0.18, 1.74, -0.05), 0.065, 0.065, 0.06)
for i in range(6):                                    # ribs
    y = 1.46 + i * 0.045
    w = 0.085 + i * 0.008
    for s in (1, -1):
        pts = [(0.015 * s, y + 0.012, 0.062 + i * 0.002), (w * 0.72 * s, y - 0.006, 0.038), (w * 1.12 * s, y + 0.004, -0.045)]
        cap("chest" if y > 1.5 else "spine", pts[0], pts[1], 0.011, 0.012, 0.012)
        cap("chest" if y > 1.5 else "spine", pts[1], pts[2], 0.012, 0.011, 0.012)
for i in range(11):                                   # vertebrae
    y = 1.17 + i * 0.056
    z = -0.115 - 0.065 * np.sin(np.pi * min(1, (y - 1.1) / 0.72))
    b = "chest" if y > 1.5 else "spine"
    cap(b, (0, y, z), (0, y + 0.012, z - 0.012), 0.021, 0.016, 0.02)
for s in (1, -1):
    cap("chest", (0.02 * s, 1.745, 0.045), (0.19 * s, 1.77, -0.005), 0.016, 0.019, 0.018)   # collarbone
    cap("chest", (0.09 * s, 1.68, -0.14), (0.12 * s, 1.55, -0.13), 0.045, 0.012, 0.03)       # shoulder blade
    cap("hips", (0.03 * s, 1.13, 0.045), (0.14 * s, 1.18, -0.01), 0.020, 0.028, 0.025)       # hip bone
# neck
cap("neck", (0, 1.76, -0.04), (0, 1.94, 0.08), 0.052, 0.040, 0.035)
for s in (1, -1):
    cap("neck", (0.05 * s, 1.92, 0.07), (0.012 * s, 1.76, 0.04), 0.014, 0.012, 0.015)
# head
cap("head", (0, 2.065, 0.075), (0, 2.075, 0.105), 0.108, 0.098, 0.03)   # cranium
cap("head", (0, 2.02, 0.12), (0, 1.97, 0.13), 0.072, 0.055, 0.035)      # face
for s in (1, -1):
    cap("head", (0.012 * s, 2.075, 0.19), (0.075 * s, 2.062, 0.165), 0.021, 0.018, 0.018)   # brow
    cap("head", (0.068 * s, 2.015, 0.160), (0.035 * s, 1.995, 0.178), 0.020, 0.012, 0.016)  # cheek bone
    cap("head", (0.066 * s, 1.985, 0.095), (0.045 * s, 1.865, 0.15), 0.020, 0.016, 0.018)   # jaw
cap("head", (-0.045, 1.865, 0.15), (0, 1.855, 0.172), 0.016, 0.018, 0.014)
cap("head", (0.045, 1.865, 0.15), (0, 1.855, 0.172), 0.016, 0.018, 0.014)
cap("head", (0, 2.055, 0.188), (0, 2.008, 0.197), 0.011, 0.014, 0.012)  # nose ridge
# limbs
for s, k in ((1, "l"), (-1, "r")):
    sh, el, wr = POS[f"uparm_{k}"], POS[f"forearm_{k}"], POS[f"hand_{k}"]
    cap(f"uparm_{k}", sh, sh * 0.5 + el * 0.5, 0.058, 0.036)
    cap(f"uparm_{k}", sh * 0.5 + el * 0.5, el, 0.036, 0.027, 0.02)
    cap(f"forearm_{k}", el, el + (0, 0.001, 0), 0.037, 0.037, 0.018)
    cap(f"forearm_{k}", el, el * 0.62 + wr * 0.38, 0.030, 0.037, 0.02)
    cap(f"forearm_{k}", el * 0.62 + wr * 0.38, wr, 0.037, 0.019, 0.02)
    palm = wr + (0.005 * s, -0.085, 0.012)
    cap(f"hand_{k}", wr, palm, 0.022, 0.030, 0.015)
    for f in range(4):                                # long clawed fingers
        off = (f - 1.5)
        a = palm + (0.002 * s, 0.01, off * 0.021)
        m = a + (0.012 * s, -0.115, off * 0.016)
        e = m + (-0.018 * s, -0.095 + abs(off) * 0.012, off * 0.008 + 0.018)
        t = e + (-0.025 * s, -0.045, 0.022)
        cap(f"hand_{k}", a, m, 0.0125, 0.0105, 0.006)
        cap(f"hand_{k}", m, e, 0.0115, 0.0085, 0.004)
        cap(f"hand_{k}", e, t, 0.0075, 0.0015, 0.003)
    a = wr + (-0.015 * s, -0.035, 0.03)
    m = a + (-0.01 * s, -0.065, 0.045)
    cap(f"hand_{k}", a, m, 0.014, 0.011, 0.008)
    cap(f"hand_{k}", m, m + (-0.012 * s, -0.07, 0.012), 0.010, 0.002, 0.004)
    hp, kn, an = POS[f"thigh_{k}"], POS[f"shin_{k}"], POS[f"foot_{k}"]
    cap(f"thigh_{k}", hp, hp * 0.55 + kn * 0.45, 0.074, 0.052)
    cap(f"thigh_{k}", hp * 0.55 + kn * 0.45, kn, 0.052, 0.034, 0.025)
    cap(f"shin_{k}", kn + (0, 0, 0.012), kn + (0, 0.002, 0.012), 0.044, 0.044, 0.02)
    cap(f"shin_{k}", kn, kn * 0.65 + an * 0.35, 0.034, 0.045, 0.025)
    cap(f"shin_{k}", kn * 0.65 + an * 0.35, an, 0.045, 0.024, 0.02)
    cap(f"foot_{k}", an, an + (0.008 * s, -0.052, 0.12), 0.032, 0.033)
    for t in range(4):
        a = an + (0.008 * s + (t - 1.5) * 0.019, -0.052, 0.12)
        cap(f"foot_{k}", a, a + ((t - 1.5) * 0.012, -0.022, 0.09 - abs(t - 1.5) * 0.012), 0.014, 0.006, 0.008)

LOW = "--low" in sys.argv          # lighter mesh for weak phone GPUs
VOX = 0.0098 if LOW else 0.0072
lo = np.array([-0.55, -0.01, -0.28]); hi = np.array([0.55, 2.21, 0.34])
shape = np.ceil((hi - lo) / VOX).astype(int) + 1
axes = [lo[i] + np.arange(shape[i]) * VOX for i in range(3)]
field = np.full(shape, 1.0, np.float32)

def box_of(pmin, pmax):
    i0 = np.clip(np.floor((pmin - lo) / VOX).astype(int), 0, shape - 1)
    i1 = np.clip(np.ceil((pmax - lo) / VOX).astype(int) + 1, 1, shape)
    sl = tuple(slice(i0[i], i1[i]) for i in range(3))
    g = np.stack(np.meshgrid(*[axes[i][sl[i]] for i in range(3)], indexing="ij"), -1).astype(np.float32)
    return sl, g

def capsule(p, a, b, ra, rb):
    ab = (b - a).astype(np.float32)
    t = np.clip(((p - a.astype(np.float32)) @ ab) / max(float(ab @ ab), 1e-9), 0, 1)
    return np.linalg.norm(p - a.astype(np.float32) - t[..., None] * ab, axis=-1) - (ra + (rb - ra) * t)

for bi, a, b, ra, rb, k in prims:
    pad = max(ra, rb) + k + 0.03
    sl, g = box_of(np.minimum(a, b) - pad, np.maximum(a, b) + pad)
    d = capsule(g, a, b, ra, rb)
    cur = field[sl]
    h = np.clip(0.5 + 0.5 * (cur - d) / k, 0, 1)
    field[sl] = np.minimum(cur + (d - cur) * h - k * h * (1 - h), 1.0)

def carve(a, b, ra, rb, k=0.008):
    a = np.array(a, float); b = np.array(b, float)
    pad = max(ra, rb) + k + 0.02
    sl, g = box_of(np.minimum(a, b) - pad, np.maximum(a, b) + pad)
    d = -capsule(g, a, b, ra, rb)
    cur = field[sl]
    h = np.clip(0.5 - 0.5 * (cur - d) / k, 0, 1)
    field[sl] = cur + (d - cur) * h + k * h * (1 - h)

for s in (1, -1):
    carve((0.040 * s, 2.043, 0.205), (0.044 * s, 2.040, 0.175), 0.029, 0.024)   # eye sockets
    carve((0.075 * s, 1.97, 0.175), (0.055 * s, 1.93, 0.185), 0.020, 0.016, 0.02)  # sunken cheeks
    carve((0.007 * s, 1.998, 0.21), (0.011 * s, 1.985, 0.19), 0.007, 0.006, 0.004)  # nostrils
carve((0, 1.945, 0.195), (0, 1.895, 0.19), 0.030, 0.026, 0.01)                   # gaping mouth
carve((0, 1.93, 0.17), (0, 1.90, 0.11), 0.034, 0.025, 0.01)

# leathery surface detail
rg = np.random.default_rng(7)
def vnoise(cells):
    from scipy.ndimage import zoom
    n = rg.random([max(2, int((hi[i] - lo[i]) * cells)) + 1 for i in range(3)]).astype(np.float32)
    return zoom(n, [shape[i] / n.shape[i] for i in range(3)], order=3)[:shape[0], :shape[1], :shape[2]] - 0.5
field += vnoise(38) * 0.0045 + vnoise(90) * 0.0022

v, f, _, _ = marching_cubes(field, 0.0, spacing=(VOX,) * 3)
v = v + lo

# keep the largest connected pieces, then smooth lightly
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
e = np.concatenate([f[:, [0, 1]], f[:, [1, 2]], f[:, [2, 0]]])
A = coo_matrix((np.ones(len(e)), (e[:, 0], e[:, 1])), shape=(len(v),) * 2).tocsr()
A = ((A + A.T) > 0).astype(float)
_, lab = connected_components(A, directed=False)
big = np.bincount(lab).argmax()
keep = lab == big
remap = -np.ones(len(v), int); remap[keep] = np.arange(keep.sum())
f = remap[f[keep[f[:, 0]]]]; v = v[keep]; A = A[keep][:, keep]
deg = np.asarray(A.sum(1)).ravel()[:, None]
for _ in range(2):
    v = v * 0.5 + 0.5 * (A @ v) / deg

def vnormals(v, f):
    fn = np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]])
    n = np.zeros_like(v)
    for i in range(3):
        np.add.at(n, f[:, i], fn)
    return n / (np.linalg.norm(n, axis=1, keepdims=True) + 1e-12)
n = vnormals(v, f)
# make normals point outwards (away from the SDF interior)
gr = np.stack(np.gradient(field), -1)
ii = np.clip(((v - lo) / VOX).round().astype(int), 0, shape - 1)
outward = np.mean(np.sum(n * gr[ii[:, 0], ii[:, 1], ii[:, 2]], 1))
if outward < 0:
    n = -n
    f = f[:, [0, 2, 1]]
# Godot treats clockwise triangles as front faces
f = f[:, [0, 2, 1]]

# skin weights: distance to the primitives of every bone
D = np.full((len(v), len(BONES)), 10.0, np.float32)
for bi, a, b, ra, rb, k in prims:
    D[:, bi] = np.minimum(D[:, bi], capsule(v.astype(np.float32), a, b, ra, rb))
W = np.exp(-np.maximum(D - D.min(1, keepdims=True), 0) / 0.016)
order = np.argsort(-W, 1)[:, :4]
w4 = np.take_along_axis(W, order, 1); w4[w4 < 0.03] = 0
w4 /= w4.sum(1, keepdims=True)

# vertex colour = baked occlusion + darkness inside sockets / mouth
ao = np.ones(len(v))
for step in (0.012, 0.028, 0.055):
    q = np.clip(((v + n * step - lo) / VOX).round().astype(int), 0, shape - 1)
    ao *= np.clip(0.35 + 0.65 * field[q[:, 0], q[:, 1], q[:, 2]] / step, 0.25, 1)
def near(c, r):
    return np.clip(1.6 - np.linalg.norm(v - np.array(c), axis=1) / r, 0, 1)
dark = np.maximum.reduce([near((0.041, 2.042, 0.177), 0.027), near((-0.041, 2.042, 0.177), 0.027),
                          near((0, 1.92, 0.162), 0.036)])
col = np.clip(ao[:, None] * np.ones(3), 0, 1)
col *= (1 - 0.97 * dark)[:, None]
tips = np.clip((0.55 - v[:, 1]) / 0.5, 0, 1)         # dirty feet
col *= (1 - 0.55 * tips)[:, None]
claws = np.clip((0.66 - v[:, 1]) / 0.07, 0, 1) * (np.abs(v[:, 0]) > 0.31)
col *= (1 - 0.75 * claws)[:, None]

with open(f"{OUT}/creature{'_low' if LOW else ''}.bin", "wb") as fh:
    np.array([len(v), f.size], np.int32).tofile(fh)
    v.astype(np.float32).tofile(fh); n.astype(np.float32).tofile(fh)
    np.concatenate([col, np.ones((len(v), 1))], 1).astype(np.float32).tofile(fh)
    order.astype(np.int32).tofile(fh); w4.astype(np.float32).tofile(fh)
    f.astype(np.int32).tofile(fh)
json.dump([{"name": b[0], "parent": -1 if b[1] is None else IDX[b[1]], "pos": list(b[2])} for b in BONES],
          open(f"{OUT}/creature.json", "w"))
print("creature:", len(v), "vertices", len(f), "triangles")
