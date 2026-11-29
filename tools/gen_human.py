#!/usr/bin/env python3
"""Builds the survivor and the first-person hand from MakeHuman's CC0 base mesh.

Only CC0 *asset* files are used (base.obj, two shape targets, the default skeleton
and its weights); no MakeHuman source code.  See assets/models/HUMAN_LICENSE.txt.

    git clone --depth 1 https://github.com/makehumancommunity/makehuman
    python tools/gen_human.py path/to/makehuman/makehuman/data
"""
import json, os, struct, sys
import numpy as np

DATA = sys.argv[1]
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "models")
rng = np.random.default_rng(3)

# ------------------------------------------------------------------ source data
V, F = [], []
group = ""
for line in open(os.path.join(DATA, "3dobjs", "base.obj")):
    if line.startswith("v "):
        V.append([float(x) for x in line.split()[1:4]])
    elif line.startswith("g "):
        group = line.split()[1]
    elif line.startswith("f ") and group == "body":
        F.append([int(t.split("/")[0]) - 1 for t in line.split()[1:]])
V = np.array(V)
for name in ["caucasian-male-young", "universal-male-young-averagemuscle-averageweight"]:
    for line in open(os.path.join(DATA, "targets", "macrodetails", name + ".target")):
        p = line.split()
        if len(p) == 4 and not line.startswith("#"):
            V[int(p[0])] += [float(p[1]), float(p[2]), float(p[3])]

skel = json.load(open(os.path.join(DATA, "rigs", "default.mhskel")))
mhw = json.load(open(os.path.join(DATA, "rigs", "default_weights.mhw")))["weights"]
def joint(bone, end="head"):
    return V[skel["joints"][skel["bones"][bone][end]]].mean(0)

GAME = ["hips", "spine", "chest", "neck", "head", "upperarm.L", "forearm.L", "hand.L",
        "upperarm.R", "forearm.R", "hand.R", "thigh.L", "shin.L", "foot.L", "thigh.R", "shin.R", "foot.R"]
PARENT = [-1, 0, 1, 2, 3, 2, 5, 6, 2, 8, 9, 0, 11, 12, 0, 14, 15]
ID = {n: i for i, n in enumerate(GAME)}

def game_bone(mh):
    side = mh[-2:] if mh[-2:] in (".L", ".R") else ""
    base = mh[:-2] if side else mh
    for prefix, target in [("upperarm", "upperarm"), ("lowerarm", "forearm"), ("wrist", "hand"), ("metacarpal", "hand"),
                           ("finger", "hand"), ("upperleg", "thigh"), ("lowerleg", "shin"), ("foot", "foot"), ("toe", "foot")]:
        if base.startswith(prefix):
            return ID[target + side]
    if base in ("root", "pelvis", "spine05", "spine04"):
        return ID["hips"]
    if base == "spine03":
        return ID["spine"]
    if base in ("spine02", "spine01", "breast", "clavicle", "shoulder01"):
        return ID["chest"]
    if base.startswith("neck"):
        return ID["neck"]
    return ID["head"]

used = np.unique(np.concatenate([np.array(f) for f in F]))
remap = -np.ones(len(V), int)
remap[used] = np.arange(len(used))
n = len(used)
W = np.zeros((n, len(GAME)))
raw = {}                                   # MakeHuman bone -> weight per used vertex
for mh, pairs in mhw.items():
    w = np.zeros(n)
    for i, x in pairs:
        if remap[i] >= 0:
            w[remap[i]] = x
    raw[mh] = w
    W[:, game_bone(mh)] += w
W[W.sum(1) == 0, ID["hips"]] = 1
W /= W.sum(1, keepdims=True)
P = V[used].copy()
tris = []
for f in F:
    q = [remap[i] for i in f]
    for k in range(1, len(q) - 1):
        tris.append([q[0], q[k], q[k + 1]])
T = np.array(tris)

# ------------------------------------------------------------------ helpers
def normals(p, t):
    fn = np.cross(p[t[:, 1]] - p[t[:, 0]], p[t[:, 2]] - p[t[:, 0]])
    out = np.zeros_like(p)
    for k in range(3):
        np.add.at(out, t[:, k], fn)
    return out / (np.linalg.norm(out, axis=1, keepdims=True) + 1e-12)

def neighbours(count, t):
    e = np.concatenate([t[:, [0, 1]], t[:, [1, 2]], t[:, [2, 0]]])
    e = np.unique(np.concatenate([e, e[:, ::-1]]), axis=0)
    return e

def smooth(p, e, mask, rounds, k=0.6):
    p = p.copy()
    for _ in range(rounds):
        s = np.zeros_like(p); c = np.zeros(len(p))
        np.add.at(s, e[:, 0], p[e[:, 1]]); np.add.at(c, e[:, 0], 1)
        avg = s / np.maximum(c, 1)[:, None]
        p += (avg - p) * (k * mask)[:, None]
    return p

def rot_about(axis, angle):
    a = axis / np.linalg.norm(axis)
    K = np.array([[0, -a[2], a[1]], [a[2], 0, -a[0]], [-a[1], a[0], 0]])
    return np.eye(3) + np.sin(angle) * K + (1 - np.cos(angle)) * K @ K

def between(u, v):
    u = u / np.linalg.norm(u); v = v / np.linalg.norm(v)
    c = np.cross(u, v)
    if np.linalg.norm(c) < 1e-8:
        return np.eye(3)
    return rot_about(c, np.arccos(np.clip(u @ v, -1, 1)))

def value_noise(p, scale, seed=0):
    q = p * scale
    i = np.floor(q).astype(np.int64); f = q - i
    f = f * f * (3 - 2 * f)
    def h(c):
        x = (c[:, 0] * 374761393 + c[:, 1] * 668265263 + c[:, 2] * 1274126177 + seed * 97) & 0x7fffffff
        x = ((x ^ (x >> 13)) * 1103515245) & 0x7fffffff
        return (x % 10007) / 10007.0
    out = 0
    for dx in (0, 1):
        for dy in (0, 1):
            for dz in (0, 1):
                w = (f[:, 0] if dx else 1 - f[:, 0]) * (f[:, 1] if dy else 1 - f[:, 1]) * (f[:, 2] if dz else 1 - f[:, 2])
                out = out + w * h(i + [dx, dy, dz])
    return out

# ------------------------------------------------------------------ finger posing (source space)
def finger_pose(p, side, curls, thumb, spread_in=0.0):
    """Curls the fingers of one hand towards the palm. curls: three angles in degrees."""
    j = lambda b, e="head": joint(b + side, e)
    wrist = j("wrist")
    across = j("finger2-1") - j("finger5-1")            # little finger -> index
    along = j("finger3-1") - wrist
    palm = np.cross(across, along)
    if palm[1] > 0:                                     # in the rest pose the palm looks down
        palm = -palm
    palm /= np.linalg.norm(palm)
    out = p.copy()
    for f in range(1, 6):
        chain = ["finger%d-%d" % (f, k) for k in (1, 2, 3)]
        angles = thumb if f == 1 else curls
        pivots = [j(b) for b in chain]
        tips = [j(b, "tail") for b in chain]
        # one rigid transform per phalanx, accumulated down the chain
        M = np.eye(4)
        moved = p.copy()
        mats = []
        for k in range(3):
            d = tips[k] - pivots[k]
            axis = np.cross(d, palm)
            R = rot_about(axis, np.radians(angles[k]))
            L = np.eye(4); L[:3, :3] = R; L[:3, 3] = pivots[k] - R @ pivots[k]
            M = M @ L
            mats.append(M.copy())
        weights = [raw.get(b + side, np.zeros(n)) for b in chain]
        total = sum(weights)
        hom = np.c_[p, np.ones(n)]
        delta = np.zeros_like(p)
        for k in range(3):
            delta += weights[k][:, None] * ((hom @ mats[k].T)[:, :3] - p)
        out += delta
    return out, palm, across / np.linalg.norm(across)

# ------------------------------------------------------------------ colours
SKIN = np.array([0.55, 0.40, 0.32])
def skin_colour(p, nrm, curv):
    c = np.tile(SKIN, (len(p), 1))
    c *= (0.9 + 0.2 * value_noise(p, 3.1, 1))[:, None]
    c *= (0.94 + 0.12 * value_noise(p, 11.0, 2))[:, None]
    red = np.clip(value_noise(p, 1.7, 5) - 0.45, 0, 1)
    c += red[:, None] * np.array([0.05, -0.004, -0.008])
    return c

def curvature(p, nrm, e):
    s = np.zeros_like(p); c = np.zeros(len(p)); ln = np.zeros(len(p))
    np.add.at(s, e[:, 0], p[e[:, 1]]); np.add.at(c, e[:, 0], 1)
    np.add.at(ln, e[:, 0], np.linalg.norm(p[e[:, 1]] - p[e[:, 0]], axis=1))
    avg = s / c[:, None]
    return ((avg - p) * nrm).sum(1) / (ln / c + 1e-9)        # positive in creases

E = neighbours(n, T)

def weight_of(*prefixes):
    out = np.zeros(n)
    for name, w in raw.items():
        if name.startswith(prefixes):
            out += w
    return out

# ------------------------------------------------------------------ survivor
posed = P.copy()
# a relaxed grip in both hands
for side in (".L", ".R"):
    posed, _, _ = finger_pose(posed, side, [22, 28, 18] if side == ".L" else [55, 70, 40], [6, 12, 10])
# lower the arms from the A-pose to the sides
joints_pos = {}
for side in (".L", ".R"):
    sh = joint("upperarm01" + side)
    el = joint("lowerarm01" + side)
    out_x = np.sign(sh[0]) * 0.17
    R = between(el - sh, np.array([out_x, -1.0, 0.02]))
    ids = [ID["upperarm" + side], ID["forearm" + side], ID["hand" + side]]
    w = W[:, ids].sum(1)[:, None]
    posed += w * ((posed - sh) @ R.T + sh - posed)
    for bone, mh in [("upperarm", "upperarm01"), ("forearm", "lowerarm01"), ("hand", "wrist")]:
        joints_pos[bone + side] = R @ (joint(mh + side) - sh) + sh
for bone, mh in [("hips", "spine05"), ("spine", "spine03"), ("chest", "spine02"), ("neck", "neck01"), ("head", "head")]:
    joints_pos[bone] = joint(mh)
for side in (".L", ".R"):
    for bone, mh in [("thigh", "upperleg01"), ("shin", "lowerleg01"), ("foot", "foot")]:
        joints_pos[bone + side] = joint(mh + side)

dom = W.argmax(1)
is_b = lambda *names: np.isin(dom, [ID[x] for x in names])
floor = posed[:, 1].min()
eye_y = joint("eye.L")[1]
eye_z = joint("eye.L")[2]
waist_y = joint("spine05", "tail")[1] - 0.15
ankle_y = joint("foot.L")[1]
collar_y = joint("neck01")[1] + 0.12

head_mask = is_b("head", "neck")
hand_mask = is_b("hand.L", "hand.R")
jacket = is_b("chest", "spine", "upperarm.L", "upperarm.R", "forearm.L", "forearm.R") | (is_b("hips") & (posed[:, 1] > waist_y)) \
    | (is_b("neck") & (posed[:, 1] < collar_y))
boots = (posed[:, 1] < ankle_y + 1.45) & is_b("shin.L", "shin.R", "foot.L", "foot.R")
trousers = is_b("hips", "thigh.L", "thigh.R", "shin.L", "shin.R", "foot.L", "foot.R") & ~boots & ~jacket
skin = ~(jacket | trousers | boots)

p = posed.copy()
# clothes hide the anatomy underneath: relax the surface before pushing it outwards
p = smooth(p, E, jacket.astype(float) * (~is_b("forearm.L", "forearm.R")), 14)
p = smooth(p, E, jacket.astype(float) * is_b("forearm.L", "forearm.R"), 4)
crotch = trousers & (np.abs(p[:, 0]) < 0.9) & (p[:, 1] > joint("upperleg01.L")[1] - 1.6)
p = smooth(p, E, crotch.astype(float), 40, 0.7)
p = smooth(p, E, trousers.astype(float), 5)
p = smooth(p, E, (boots & (p[:, 1] < ankle_y + 0.35)).astype(float), 30, 0.7)      # no toes in boots

def boot_shape(q, mask):
    """Replaces the bare foot by the smooth cross-sections of a boot."""
    q = q.copy()
    for left in (True, False):
        m = mask & ((q[:, 0] > 0) == left)
        z = q[m, 2]
        edges = np.linspace(z.min(), z.max(), 14)
        mids = (edges[:-1] + edges[1:]) / 2
        lo, hi = [], []
        for a, b in zip(edges[:-1], edges[1:]):
            part = q[m][(z >= a - 0.12) & (z <= b + 0.12)]
            lo.append(part[:, :2].min(0)); hi.append(part[:, :2].max(0))
        lo = np.array(lo); hi = np.array(hi)
        for _ in range(3):                                  # even the outline out
            for arr in (lo, hi):
                arr[1:-1] = (arr[:-2] + 2 * arr[1:-1] + arr[2:]) / 4
        toe = np.clip((z - (z.max() - 0.6)) / 0.6, 0, 1)    # rounded toe cap
        low = np.stack([np.interp(z, mids, lo[:, k]) for k in (0, 1)], 1)
        high = np.stack([np.interp(z, mids, hi[:, k]) for k in (0, 1)], 1)
        mid = (low + high) / 2
        half = ((high - low) / 2 + 0.13) * (1.0 - 0.34 * toe ** 2)[:, None]
        d = (q[m, :2] - mid) / np.maximum(half, 1e-3)
        d /= np.maximum((np.abs(d) ** 2.6).sum(1) ** (1 / 2.6), 1e-3)[:, None]
        q[m, :2] = mid + d * half
    return q

p = boot_shape(p, boots & (p[:, 1] < ankle_y + 0.1))
p = smooth(p, E, (boots & (p[:, 1] < ankle_y + 0.5)).astype(float), 3)
nr = normals(p, T)
thick = np.zeros(n)                         # decimetres
thick[jacket] = 0.17
thick[jacket & is_b("forearm.L", "forearm.R")] = 0.12
thick[trousers] = 0.09
thick[boots] = 0.17
thick[boots & (posed[:, 1] < ankle_y + 0.1)] = 0.0
folds = value_noise(p * [1, 2.4, 1], 2.2, 7) - 0.5
bend = np.zeros(n)
for j_ in ["forearm.L", "forearm.R", "shin.L", "shin.R"]:
    bend = np.maximum(bend, np.exp(-((p - joints_pos[j_]) ** 2).sum(1) / 0.8))
bend = np.maximum(bend, np.exp(-((p[:, 1] - waist_y - 0.4) ** 2) / 0.5) * jacket)
bend = np.maximum(bend, np.exp(-((p[:, 1] - ankle_y - 1.7) ** 2) / 0.3) * trousers)
thick += folds * (0.05 + 0.16 * bend) * (jacket | trousers)
p += nr * thick[:, None]
p[boots, 1] = np.maximum(p[boots, 1], floor - 0.06)
p[boots & (p[:, 1] < floor + 0.1), 1] = floor - 0.12       # flat sole

# hair: a short cut grown out of the scalp
front = p[:, 2] > eye_z - 0.55
hairline = np.where(front, eye_y + 0.66, np.where(p[:, 2] > eye_z - 1.0, eye_y + 0.18, eye_y - 0.42))
ear = (np.abs(p[:, 0]) > 0.66) & (p[:, 1] < eye_y + 0.2) & (p[:, 1] > eye_y - 0.62) & (p[:, 2] > eye_z - 1.25)
hair = is_b("head") & (p[:, 1] > hairline + (value_noise(p, 6.0, 9) - 0.5) * 0.12) & ~ear
nr = normals(p, T)
grow = hair * (0.07 + 0.06 * value_noise(p, 9.0, 11) + 0.05 * (p[:, 1] > eye_y + 0.8))
grow = smooth(np.c_[grow, grow, grow], E, hair.astype(float), 2)[:, 0]
p += nr * grow[:, None]
nr = normals(p, T)
curv = curvature(p, nr, E)

col = np.zeros((n, 4))
skin_c = skin_colour(posed, nr, curv)
col[:, :3] = skin_c
col[:, 3] = 0.1
lips = np.clip(weight_of("oris") * 2.0 - 0.7, 0, 0.85) * (np.abs(posed[:, 1] - (eye_y - 0.78)) < 0.17) * (posed[:, 2] > eye_z - 0.05)
col[:, :3] += (lips * head_mask)[:, None] * (np.array([0.44, 0.22, 0.19]) - col[:, :3])
stubble = head_mask & (posed[:, 1] < eye_y - 0.48) & (posed[:, 2] > eye_z - 0.65) & (posed[:, 1] > eye_y - 1.7)
col[stubble, :3] *= (0.72 + 0.14 * value_noise(posed, 22.0, 13))[stubble, None]
brow = head_mask & (np.abs(posed[:, 1] - (eye_y + 0.235)) < 0.075) & (np.abs(np.abs(posed[:, 0]) - 0.34) < 0.27) & (posed[:, 2] > eye_z + 0.02)
col[brow, :3] += (np.array([0.13, 0.085, 0.06]) - col[brow, :3]) * 0.72
for mask, rgb, code in [(jacket, [0.5, 0.5, 0.5], 0.35), (trousers, [0.085, 0.09, 0.105], 0.6),
                        (boots, [0.055, 0.04, 0.03], 0.85), (hair, [0.09, 0.062, 0.042], 1.0)]:
    col[mask, :3] = rgb
    col[mask, 3] = code
col[boots & (p[:, 1] < floor + 0.12), :3] = [0.02, 0.018, 0.016]
ao = np.clip(1.0 - np.clip(curv, 0, 0.6) * 0.75, 0.55, 1.0)
col[:, :3] *= ao[:, None]

def to_game(q, base=floor - 0.12):
    # decimetres, facing +Z -> metres, facing -Z (like the camera)
    return np.c_[-q[:, 0], q[:, 1] - base, -q[:, 2]] * 0.1

def eyeball(center, radius):
    verts, cols, faces = [], [], []
    rings, seg = 10, 14
    for i in range(rings + 1):
        a = np.pi * i / rings                       # 0 at the front pole
        for k in range(seg):
            b = 2 * np.pi * k / seg
            d = np.array([np.sin(a) * np.cos(b), np.sin(a) * np.sin(b), np.cos(a)])
            verts.append(center + d * radius)
            c = [0.015, 0.01, 0.008] if a < 0.2 else ([0.12, 0.07, 0.035] if a < 0.5 else [0.55, 0.5, 0.47])
            cols.append(c + [0.1])
    for i in range(rings):
        for k in range(seg):
            a, b = i * seg + k, i * seg + (k + 1) % seg
            faces += [[a, a + seg, b], [b, a + seg, b + seg]]
    return np.array(verts), np.array(cols), np.array(faces)

# ------------- clean seams: every triangle belongs to one garment, and the cut edges are straightened
region = np.zeros(n, int)
region[jacket] = 1; region[trousers] = 2; region[boots] = 3; region[hair] = 4
tri_r = np.array([np.bincount(region[t], minlength=5).argmax() for t in T])
touch = np.zeros((n, 5), bool)
for k in range(3):
    touch[T[:, k], tri_r] = True

def seam(a, b):
    return touch[:, a] & touch[:, b]

collar = seam(0, 1) & is_b("neck", "chest", "head")
if collar.sum() > 4:
    fit = np.polyfit(p[collar, 2], p[collar, 1], 1)
    p[collar, 1] = np.polyval(fit, p[collar, 2])
for mask in (seam(1, 2), seam(2, 3)):
    for side in (p[:, 0] > 0, p[:, 0] <= 0):
        m = mask & side
        if m.sum() > 3:
            p[m, 1] = p[m, 1].mean()
for s_ in (".L", ".R"):                                 # straight cuffs
    m = seam(0, 1) & is_b("hand" + s_, "forearm" + s_)
    if m.sum() > 3:
        axis = joints_pos["hand" + s_] - joints_pos["forearm" + s_]
        axis /= np.linalg.norm(axis)
        p[m] -= (((p[m] - p[m].mean(0)) @ axis))[:, None] * axis
for mask in (collar, seam(0, 4)):                       # round off the zig-zag along each cut
    pairs = E[mask[E[:, 0]] & mask[E[:, 1]]]
    p = smooth(p, pairs, mask.astype(float), 4, 0.45)

skin_all = skin_c * ao[:, None]
palette = {0: (None, 0.1), 1: ([0.5, 0.5, 0.5], 0.35), 2: ([0.085, 0.09, 0.105], 0.6),
           3: ([0.075, 0.055, 0.04], 0.85), 4: ([0.09, 0.062, 0.042], 1.0)}
keys, new_t = {}, np.zeros_like(T)
src, cols_out = [], []
for i, (t, r) in enumerate(zip(T, tri_r)):
    for k in range(3):
        v = t[k]
        if (v, r) not in keys:
            keys[(v, r)] = len(src)
            src.append(v)
            rgb, code = palette[r]
            if r == 0:
                c = col[v, :3] if region[v] == 0 else skin_all[v]
            else:
                c = col[v, :3] if region[v] == r else np.array(rgb) * ao[v]
            cols_out.append([*c, code])
        new_t[i, k] = keys[(v, r)]
src = np.array(src)
body_p, body_c, body_t = p[src], np.array(cols_out), new_t
bw = W[src]
for side in (".L", ".R"):
    c = joint("eye" + side)
    ev, ec, ef = eyeball(c + [0, 0, 0.0], 0.150)
    ew = np.zeros((len(ev), len(GAME))); ew[:, ID["head"]] = 1
    body_t = np.concatenate([body_t, ef + len(body_p)])
    body_p = np.concatenate([body_p, ev]); body_c = np.concatenate([body_c, ec]); bw = np.concatenate([bw, ew])

def write(path, pos, tri, colour, bones, weights):
    nrm = normals(pos, tri)
    with open(path, "wb") as f:
        f.write(struct.pack("<II", len(pos), tri.size))
        for a, kind in [(pos, "<f4"), (nrm, "<f4"), (colour, "<f4"), (bones, "<i4"), (weights, "<f4"),
                        (tri[:, [0, 2, 1]], "<i4")]:                     # Godot: clockwise is front
            f.write(np.ascontiguousarray(a).astype(kind).tobytes())
    print(os.path.basename(path), len(pos), "vertices", len(tri), "triangles")

top = np.argsort(-bw, axis=1)[:, :4]
tw = np.take_along_axis(bw, top, 1)
tw /= tw.sum(1, keepdims=True)
write(os.path.join(OUT, "survivor.bin"), to_game(body_p), body_t, body_c, top, tw)
bone_list = [{"name": b, "parent": PARENT[i], "pos": [round(float(x), 5) for x in to_game(joints_pos[b][None])[0]]} for i, b in enumerate(GAME)]
json.dump(bone_list, open(os.path.join(OUT, "survivor.json"), "w"))

# ------------------------------------------------------------------ first-person right hand
def subdivide(pos, tri, attrs):
    """One round of Loop subdivision; attrs are interpolated along the edges."""
    edges = {}
    for a, b, c in tri:
        for u, v, o in ((a, b, c), (b, c, a), (c, a, b)):
            edges.setdefault((min(u, v), max(u, v)), []).append(o)
    keys = list(edges)
    idx = {k: len(pos) + i for i, k in enumerate(keys)}
    mid = np.array([(pos[u] + pos[v]) * 0.375 + (pos[edges[(u, v)][0]] + pos[edges[(u, v)][1]]) * 0.125
                    if len(edges[(u, v)]) == 2 else (pos[u] + pos[v]) * 0.5 for u, v in keys])
    ring = [set() for _ in pos]
    border = np.zeros(len(pos), bool)
    for (u, v), o in edges.items():
        ring[u].add(v); ring[v].add(u)
        if len(o) != 2:
            border[u] = border[v] = True
    old = pos.copy()
    for i, r in enumerate(ring):
        k = len(r)
        if k and not border[i]:
            beta = (0.625 - (0.375 + 0.25 * np.cos(2 * np.pi / k)) ** 2) / k
            old[i] = (1 - k * beta) * pos[i] + beta * pos[list(r)].sum(0)
    out = []
    for a, b, c in tri:
        ab, bc, ca = idx[(min(a, b), max(a, b))], idx[(min(b, c), max(b, c))], idx[(min(c, a), max(c, a))]
        out += [[a, ab, ca], [ab, b, bc], [ca, bc, c], [ab, bc, ca]]
    attrs = [np.concatenate([x, np.array([(x[u] + x[v]) * 0.5 for u, v in keys])]) for x in attrs]
    return np.concatenate([old, mid]), np.array(out), attrs

GRIP_R = 0.165                         # the torch handle: 33 mm across
gripped, palm, across = finger_pose(P, ".R", [58, 72, 46], [14, 24, 28])
wr = joint("wrist.R"); el = joint("lowerarm01.R")
along = joint("finger3-1.R") - wr; along /= np.linalg.norm(along)
# the handle lies across the palm just behind the knuckles
centre = wr + (joint("finger3-1.R") - wr) * 0.74 + palm * (GRIP_R + 0.13)
# local frame of the viewmodel: -Z along the handle towards the lens, -X where the palm looks
az = -across
ax = -palm - az * np.dot(-palm, az); ax /= np.linalg.norm(ax)
ay = np.cross(az, ax)
basis = np.stack([ax, ay, az])
local = (gripped - centre) @ basis.T
wl = (wr - centre) @ basis.T
el_l = (el - centre) @ basis.T
# bend the wrist so the forearm leaves towards the bottom right of the view
# how far up the forearm each vertex sits in the rest pose (0 wrist, 1 elbow)
fore_axis = el - wr
up_arm = (P - wr) @ fore_axis / (fore_axis @ fore_axis)
arm_w = np.clip((up_arm + 0.12) / 0.34, 0, 1)
arm_w = arm_w * arm_w * (3 - 2 * arm_w)
arm_w[W[:, ID["hand.R"]] + W[:, ID["forearm.R"]] + W[:, ID["upperarm.R"]] < 0.5] = 0
R = between(el_l - wl, np.array([0.30, -0.42, 0.86]))
# turn each ring of the wrist by its own share of the angle, so it does not pinch
angle = np.arccos(np.clip((np.trace(R) - 1) / 2, -1, 1))
axis = np.array([R[2, 1] - R[1, 2], R[0, 2] - R[2, 0], R[1, 0] - R[0, 1]])
for i in np.nonzero(arm_w)[0]:
    local[i] = rot_about(axis, angle * arm_w[i]) @ (local[i] - wl) + wl
el_l = R @ (el_l - wl) + wl
arm_dir = (el_l - wl) / np.linalg.norm(el_l - wl)

keep = ((W[:, ID["hand.R"]] + W[:, ID["forearm.R"]]) > 0.5) & (up_arm < 0.86)
ht = T[keep[T].all(1)]
hv = np.unique(ht)
hm = -np.ones(n, int); hm[hv] = np.arange(len(hv))
ht = hm[ht]
hp = local[hv]
nails = np.zeros(len(hv))
for f in range(1, 6):
    tip = (joint("finger%d-3.R" % f, "tail"))
    nails = np.maximum(nails, (np.linalg.norm(P[hv] - tip, axis=1) < 0.16) * 1.0
                       * (((P[hv] - joint("finger%d-3.R" % f)) @ -palm) > 0.015))
knuckle = np.zeros(len(hv))
for f in range(2, 6):
    for k in (1, 2, 3):
        knuckle = np.maximum(knuckle, np.exp(-((P[hv] - joint("finger%d-%d.R" % (f, k))) ** 2).sum(1) / 0.025))
attrs = [P[hv], nails[:, None], knuckle[:, None]]
for _ in range(1):
    hp, ht, attrs = subdivide(hp, ht, attrs)
rest, nails, knuckle = attrs[0], attrs[1][:, 0], attrs[2][:, 0]
along = (rest - wr) @ fore_axis / (fore_axis @ fore_axis)
sleeve = along > 0.2
hn = normals(hp, ht)
he = neighbours(len(hp), ht)
hp = smooth(hp, he, sleeve.astype(float), 6)
cuff = sleeve & (along < 0.34)
wr_fold = value_noise(rest * [1, 3, 1], 2.4, 21) - 0.5
hp += hn * (sleeve * (0.12 + wr_fold * 0.1) + cuff * 0.05)[:, None]
# lengthen the sleeve so its open end stays out of the picture
hp += arm_dir * (np.clip(along - 0.55, 0, None) * 5.0)[:, None]
hn = normals(hp, ht)
hcurv = curvature(hp, hn, he)
hc = np.zeros((len(hp), 4))
hc[:, :3] = skin_colour(rest, hn, hcurv)
hc[:, 3] = 0.1
hc[:, :3] += (knuckle * ~sleeve)[:, None] * np.array([0.07, -0.02, -0.025])
hc[:, :3] += np.clip(nails, 0, 1)[:, None] * (np.array([0.62, 0.44, 0.40]) - hc[:, :3])
hc[sleeve, :3] = [0.5, 0.5, 0.5]
hc[sleeve, 3] = 0.35
hc[:, :3] *= np.clip(1.0 - np.clip(hcurv, 0, 0.7) * 0.7, 0.55, 1.0)[:, None]
write(os.path.join(OUT, "hand.bin"), hp * 0.1, ht, hc, np.zeros((len(hp), 4)), np.tile([1, 0, 0, 0], (len(hp), 1)))
