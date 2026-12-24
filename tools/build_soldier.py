"""Rakentaa pelin hyppääjän (models/soldier.glb) kahdesta Blender-tiedostosta.

    python build_soldier.py military_character_kit_1.1.blend Val2.blend soldier.glb

Vaatii Python-paketit bpy, numpy ja scipy. Vartalo venytetään pelin nivelmittoihin
(scripts/soldier.gd), sen päälle tehdään maastopuku ja varusteet kiinnitetään luihin.
Laskennassa käytetään pelin koordinaatteja: Y ylös, kasvot -Z, jalkapohjat y = 0, metrit.
"""
import math
import sys

import bpy
import bmesh
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import dijkstra

KIT, HUMAN, OUT = sys.argv[1:4]
ARM_TILT = math.radians(35)      # kädet lepoasennossa viistosti alas
HIPS, SPINE, HEAD = 0.95, 1.01, 1.54
SHOULDER, UPPER, FORE = np.array([0.205, 1.445, 0.0]), 0.29, 0.25
HIP, KNEE, ANKLE = np.array([0.095, 0.92, 0.0]), 0.50, 0.08


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def hash3(p):
    n = np.sin(p @ np.array([127.1, 311.7, 74.7])) * 43758.5453
    return n - np.floor(n)


def noise(p):
    i = np.floor(p)
    f = p - i
    f = f * f * (3 - 2 * f)
    out = 0
    for x in (0, 1):
        for y in (0, 1):
            for z in (0, 1):
                w = np.prod(np.where([x, y, z], f, 1 - f), axis=1)
                out = out + w * hash3(i + [x, y, z])
    return out


# --- Blender-apurit --------------------------------------------------------

def mesh_arrays(o):
    """Muokkaimilla käsitelty verkko maailman koordinaateissa: pisteet ja kolmiot."""
    e = o.evaluated_get(bpy.context.evaluated_depsgraph_get())
    m = e.to_mesh()
    m.calc_loop_triangles()
    v = np.empty(len(m.vertices) * 3)
    m.vertices.foreach_get("co", v)
    t = np.empty(len(m.loop_triangles) * 3, int)
    m.loop_triangles.foreach_get("vertices", t)
    w = np.array(o.matrix_world)
    v, t = v.reshape(-1, 3) @ w[:3, :3].T + w[:3, 3], t.reshape(-1, 3)
    e.to_mesh_clear()
    return v, t


def to_object(v, t, name="tmp"):
    m = bpy.data.meshes.new(name)
    m.from_pydata(v.tolist(), [], t.tolist())
    o = bpy.data.objects.new(name, m)
    bpy.context.scene.collection.objects.link(o)
    return o


def modified(v, t, *mods):
    o = to_object(v, t)
    for kind, props in mods:
        m = o.modifiers.new(kind, kind)
        for k, x in props.items():
            setattr(m, k, x)
    bpy.context.view_layer.update()
    r = mesh_arrays(o)
    bpy.data.objects.remove(o)
    return r


def reduce(v, t, target):
    v, t = weld(v, t)
    if len(t) <= target:
        return v, t
    return modified(v, t, ("DECIMATE", {"ratio": target / len(t)}))


def weld(v, t, eps=1e-5):
    key = np.round(v / eps).astype(np.int64)
    _, first, inv = np.unique(key, axis=0, return_index=True, return_inverse=True)
    t = inv.reshape(-1)[t]
    t = t[(t[:, 0] != t[:, 1]) & (t[:, 1] != t[:, 2]) & (t[:, 0] != t[:, 2])]
    return v[first], t


def normals(v, t):
    f = np.cross(v[t[:, 1]] - v[t[:, 0]], v[t[:, 2]] - v[t[:, 0]])
    n = np.zeros_like(v)
    for k in range(3):
        np.add.at(n, t[:, k], f)
    return n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)


def drop(v, t, bad):
    """Poistaa kolmiot, joiden kaikki pisteet on merkitty."""
    t = t[~bad[t].all(axis=1)]
    used = np.unique(t)
    remap = np.full(len(v), -1)
    remap[used] = np.arange(len(used))
    return v[used], remap[t]


# --- Vartalo ---------------------------------------------------------------

def load_body():
    """Vartalon puolikas pelin mittoihin venytettynä, sitten peilattuna."""
    bpy.ops.wm.open_mainfile(filepath=HUMAN, load_ui=False, use_scripts=False)
    v, t = mesh_arrays(next(o for o in bpy.data.objects if o.type == "MESH"))
    mid = (v[:, 0].min() + v[:, 0].max()) / 2
    v[:, 0] = mid - v[:, 0]
    bm = bmesh.new()
    vs = [bm.verts.new(p) for p in v]
    for a in t:
        try:
            bm.faces.new([vs[i] for i in a])
        except ValueError:
            pass
    bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=(0.02, 0, 0), plane_no=(1, 0, 0), clear_inner=True)
    bm.verts.index_update()
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    v = np.array([p.co[:] for p in bm.verts])
    t = np.array([[p.index for p in f.verts] for f in bm.faces])
    bm.free()
    x, y, z = v[:, 0].copy(), v[:, 1].copy(), v[:, 2].copy()
    leg = np.interp(z, [4, 5.4, 8, 12.7, 15, 18, 19, 20.5], [4.95, 4.85, 4.3, 3.5, 2.9, 2.4, 2.1, 1.65]) - 1.65
    arm = smooth(2.2, 3.2, x) * (z > 26)
    height = np.interp(z, [3.94, 5.4, 12.7, 20.1, 30.1, 31.6, 35.56], [0, 0.08, 0.50, 0.92, 1.445, 1.545, 1.80])
    axis = np.interp(x, [2.7, 6.9, 10.7], [30.35, 29.62, 29.3])
    height = height * (1 - arm) + (1.445 + (z - axis) * 0.057) * arm
    out = np.interp(x, [0, 2.0, 2.75, 6.9, 10.7, 14], [0, 0.137, 0.205, 0.495, 0.745, 0.93])
    low = z < 26
    out[low] = (x[low] - leg[low]) * np.interp(z[low], [20, 24], [0.0575, 0.066])
    head = z > 31.8
    out[head] = x[head] * 0.064
    centre = np.interp(z, [4, 12.7, 20, 30, 32, 34], [-1.1, -1.1, -0.75, -0.75, -1.0, -1.5])
    depth = (y - centre * (1 - arm) + 0.55 * arm) * 0.060
    p = np.stack([np.maximum(out, 0), height, depth], axis=1)
    # Kädet viistosti alas
    turn = ARM_TILT * smooth(0.12, 0.27, p[:, 0]) * (p[:, 1] > 1.2)
    d = p - SHOULDER
    c, s = np.cos(turn), np.sin(turn)
    p = np.stack([SHOULDER[0] + d[:, 0] * c + d[:, 1] * s, SHOULDER[1] - d[:, 0] * s + d[:, 1] * c, p[:, 2]], axis=1)
    return p, t[:, ::-1]


def mirror(v, t, join=False):
    m = v * [-1, 1, 1]
    out = np.concatenate([v, m]), np.concatenate([t, t[:, ::-1] + len(v)])
    return weld(*out, eps=1e-4) if join else out


def arm_frame(side=1.0):
    """Olkavarren suunta lepoasennossa."""
    return np.array([side * math.cos(ARM_TILT), -math.sin(ARM_TILT), 0.0])


def along_arm(v):
    d = v - SHOULDER
    a = arm_frame()
    return d @ a


def uniform(v, t):
    """Maastopuku: pehmennetty ja väljennetty vartalo, johon tehdään laskokset."""
    s = along_arm(v)
    far = (s > UPPER + FORE - 0.02) & (v[:, 0] > 0.3)
    v, t = drop(v, t, far | (v[:, 1] < 0.12) | ((v[:, 1] > 1.60) & (v[:, 0] < 0.2)))
    v, t = mirror(v, t, True)
    v, t = modified(v, t, ("SOLIDIFY", {"thickness": 0.02, "offset": 0.0}), ("REMESH", {"mode": "VOXEL", "voxel_size": 0.009}), ("SMOOTH", {"factor": 0.5, "iterations": 24}))
    n = normals(v, t)
    a = np.abs(v) * [1, 1, 0] + v * [0, 0, 1]
    s = along_arm(a)
    arm = smooth(0.0, 0.08, s) * (a[:, 0] > 0.2)
    y = a[:, 1]
    legs = smooth(0.92, 0.80, y)
    loose = 0.007 + 0.009 * arm + legs * (0.010 + 0.012 * smooth(0.62, 0.36, y))
    loose += 0.020 * smooth(0.20, 0.27, y) * smooth(0.36, 0.27, y)               # housunlahje pussittaa saappaan päällä
    loose += 0.007 * arm * smooth(0.52, 0.46, s) * smooth(0.36, 0.44, s)
    loose *= np.where((a[:, 0] < 0.04) & (y < 0.90), 0.3, 1.0)
    # Laskokset kulkevat raajan poikki ja kasaantuvat taipeisiin
    q = np.where(arm[:, None] > 0.5, np.stack([s * 34, a[:, 2] * 11 + s * 9, y * 9], 1), np.stack([v[:, 0] * 10, y * 30 + v[:, 0] * 14, v[:, 2] * 10], 1))
    r = 1 - np.abs(2 * noise(q + 2.2 * noise(v * 9)[:, None]) - 1)
    fine = 1 - np.abs(2 * noise(q * 2.1 + 17) - 1)
    bend = 0.35 + arm * np.exp(-((s - UPPER) / 0.07) ** 2) + arm * np.exp(-((s - 0.48) / 0.05) ** 2)
    bend = bend + (1 - arm) * (np.exp(-((y - KNEE) / 0.08) ** 2) + np.exp(-((y - 0.27) / 0.07) ** 2) + 0.8 * np.exp(-((y - 0.88) / 0.06) ** 2) + 0.7 * np.exp(-((y - 1.05) / 0.06) ** 2))
    v = v + n * (loose + (r ** 2 * 0.010 + fine ** 2 * 0.0035 - 0.004) * np.minimum(bend, 1.2))[:, None]
    # Pystykaulus
    v += n * (0.010 * smooth(1.545, 1.565, v[:, 1]) * (a[:, 0] < 0.12))[:, None]
    v, t = reduce(v, t, 15000)
    # Lahkeet eivät saa tarttua toisiinsa
    leg = v[:, 1] < 0.80
    v[leg, 0] = np.sign(v[leg, 0]) * np.maximum(np.abs(v[leg, 0]), 0.006)
    x = v[t, 0]
    return v, t[~((x.min(1) < 0) & (x.max(1) > 0) & leg[t].all(1))]


def head_mesh(v, t):
    """Huppu: vartalon pää, johon muotoillaan nenä, kulmat ja leuka kankaan alle."""
    v, t = drop(v, t, (v[:, 1] < 1.50) | (np.hypot(v[:, 0], v[:, 2]) > 0.088 + 0.1 * (v[:, 1] > 1.57)))
    v, t = mirror(v, t, True)
    v, t = modified(v, t, ("SOLIDIFY", {"thickness": 0.012, "offset": 0.0}), ("REMESH", {"mode": "VOXEL", "voxel_size": 0.006}), ("SMOOTH", {"factor": 0.5, "iterations": 10}))
    front = smooth(-0.03, -0.075, v[:, 2])
    g = lambda cy, sx, sy: np.exp(-(v[:, 0] / sx) ** 2 - ((v[:, 1] - cy) / sy) ** 2)
    push = front * (0.026 * g(1.652, 0.013, 0.020) + 0.010 * g(1.603, 0.028, 0.010) + 0.010 * g(1.570, 0.026, 0.014) + 0.012 * g(1.612, 0.045, 0.03))
    v = v - np.stack([0 * push, 0 * push, push], 1)
    fold = 1 - np.abs(2 * noise(v * [14, 60, 14]) - 1)
    v = v + normals(v, t) * (0.004 * fold * smooth(1.60, 1.55, v[:, 1]) )[:, None]
    return reduce(v, t, 3000)


def grid(points, flip=False):
    r, c = points.shape[:2]
    i = np.arange(r * c).reshape(r, c)
    a, b, d, e = i[:-1, :-1].ravel(), i[:-1, 1:].ravel(), i[1:, 1:].ravel(), i[1:, :-1].ravel()
    t = np.concatenate([np.stack([a, b, d], 1), np.stack([a, d, e], 1)])
    return points.reshape(-1, 3), t[:, ::-1] if flip else t


def goggles():
    """Suojalasit: kaareva linssi ja kehys, jotka seuraavat pään muotoa."""
    def on_face(ang, y, off):
        return np.stack([np.sin(ang) * (0.081 + off), 1.677 + y * np.ones_like(ang), -np.cos(ang) * (0.098 + off) - 0.004], -1)
    k = np.linspace(0, 2 * np.pi, 49)
    c, s = np.cos(k), np.sin(k)
    ox, oy = np.sign(c) * np.abs(c) ** 0.55, np.sign(s) * np.abs(s) ** 0.7
    dip = 0.012 * np.exp(-(ox / 0.16) ** 2) * (s < 0)                              # kolo nenälle
    rim = lambda f, off: on_face(ox * 1.08 * f, oy * 0.034 * f + dip * f, off)
    lens = grid(np.stack([rim(f, 0.021 + 0.004 * (1 - f)) for f in np.linspace(0.001, 0.93, 8)]))
    frame = grid(np.stack([rim(0.90, 0.021), rim(0.93, 0.026), rim(1.03, 0.026), rim(1.07, 0.018), rim(1.08, -0.012)]))
    h = np.linspace(-1, 1, 5)
    ang = np.linspace(1.0, 2 * np.pi - 1.0, 40)
    strap = grid(np.stack([on_face(ang, 0.013 * x + 0.004, 0.010 - 0.003 * x * x) for x in h]))
    return lens, frame, strap


# --- Varusteet -------------------------------------------------------------

MATERIAL = [("camo", "camogear"), ("stapping", "strap"), ("strapping", "strap"), ("velcro", "strap"), ("kneepad", "strap"), ("mesh padding", "strap"), ("plastictan", "tan"),
            ("ziptan", "tan"), ("olive", "tan"), ("greenplastic", "tan"), ("matt rubber", "rubber"), ("dark plastic", "plastic"), ("mattgloves", "glove"), ("leather", "rubber"),
            ("screen", "screen"), ("irchem", "screen"), ("Material.002", "plastic"), ("Material", "glovepad"), ("fabric", "strap")]


def material_of(name):
    return next((m for k, m in MATERIAL if name.startswith(k) or k in name), "plastic")


class Kit:
    def __init__(self):
        bpy.ops.wm.open_mainfile(filepath=KIT, load_ui=False, use_scripts=False)

    def item(self, names, budget, flat=0.0):
        """Kokoaa varusteen osista. Palauttaa osat pelin suunnissa, keskipiste origossa: [(v, t, materiaali)]."""
        parts = []
        for n in names.split(","):
            v, t = mesh_arrays(bpy.data.objects[n])
            v, t = weld(v, t)
            m = bpy.data.objects[n].data.materials
            parts.append([np.stack([-v[:, 0], v[:, 2], v[:, 1]], 1), t, material_of(m[0].name if m and m[0] else "")])
        lo = np.min([p[0].min(0) for p in parts], 0)
        hi = np.max([p[0].max(0) for p in parts], 0)
        total = sum(len(p[1]) ** 0.7 for p in parts)
        out = []
        for v, t, m in parts:
            v, t = reduce(v - (lo + hi) / 2, t, max(60, int(budget * len(t) ** 0.7 / total)))
            out.append((v, t, m))
        return out


def rot(axis, deg):
    return np.array(Matrix.Rotation(math.radians(deg), 3, axis))


def place(parts, scale, pos, turn=np.eye(3)):
    return [((v * scale) @ turn.T + pos, t, m) for v, t, m in parts]


def flip_x(parts):
    return [(v * [-1, 1, 1], t[:, ::-1], m) for v, t, m in parts]


def glove(kit):
    """Käsine pelin käden koordinaateissa (ranne origossa, sormet -Y, kämmen -Z) ja sormien nivelet."""
    names = ["gloves.005", "gloves.006", "gloves.007", "gloves.008", "gloves.009"]
    raw = [weld(*mesh_arrays(bpy.data.objects[n])) for n in names]
    v, t = reduce(*raw[0], 5200)
    e = np.concatenate([t[:, [0, 1]], t[:, [1, 2]], t[:, [2, 0]]])
    g = coo_matrix((np.linalg.norm(v[e[:, 0]] - v[e[:, 1]], axis=1), (e[:, 0], e[:, 1])), (len(v),) * 2).tocsr()
    cuff = np.where(v[:, 2] > v[:, 2].max() - 0.12)[0]
    wrist = v[cuff].mean(0)
    d = dijkstra(g, False, indices=cuff, min_only=True)
    d[~np.isfinite(d)] = -1
    tips, left = [], d.copy()
    while len(tips) < 5:
        i = int(left.argmax())
        near = dijkstra(g, False, indices=i, limit=0.12)
        if d[i] >= d[np.isfinite(near)].max() - 1e-9:
            tips.append(i)
        left[np.isfinite(near)] = -1
    geo = np.stack([dijkstra(g, False, indices=i) for i in tips])
    ring = lambda k, r: v[np.abs(geo[k] - r) < 0.022].mean(0)
    order = sorted(range(5), key=lambda k: d[tips[k]])
    thumb = order[0]
    rest = [k for k in range(5) if k != thumb]
    rest.sort(key=lambda k: np.linalg.norm(v[tips[k]] - v[tips[thumb]]))
    knuckles = np.stack([ring(k, 0.38) for k in rest])
    down = knuckles.mean(0) - wrist
    down /= np.linalg.norm(down)
    side = knuckles[0] - knuckles[3]
    side -= down * (side @ down)
    side /= np.linalg.norm(side)
    palm = np.cross(side, down)
    back = raw[1][0].mean(0) - v.mean(0)
    if palm @ back > 0:
        palm = -palm
    # x kohti peukaloa. Jos kanta on kätinen toisin päin, käsine on vasen.
    basis = np.stack([side, -down, -palm])
    right = np.linalg.det(basis) > 0
    print("kasine oikea" if right else "kasine vasen", "karjet", [np.round((v[tips[k]] - wrist) @ basis.T, 2).tolist() for k in [thumb] + rest])
    # wrist: mansetin suu on hieman ranteen yläpuolella
    size = 0.198
    local = lambda p: ((p - wrist - down * 0.17) @ basis.T) * size
    parts = [(local(v), t, "glove")]
    for (a, b), m, n in zip(raw[1:], ["plastic", "glovepad", "plastic", "strap"], [500, 700, 400, 200]):
        a, b = reduce(a, b, n)
        parts.append((local(a), b, m))
    joints = [(local(ring(k, 0.40)), local(ring(k, 0.21)), local(v[tips[k]])) for k in rest]
    joints.append((local(ring(thumb, 0.42)), local(ring(thumb, 0.20)), local(v[tips[thumb]])))
    keys = rest + [thumb]
    base, bg = v, geo[keys]
    weights = []
    for p, _, _ in parts:
        w = np.zeros((len(p), 11))
        q = local(base)
        idx = np.concatenate([((q[None] - c[:, None]) ** 2).sum(-1).argmin(1) for c in np.array_split(p, max(1, len(p) // 400))])
        r = bg[:, idx]
        f = r.argmin(0)
        r = r.min(0)
        b = smooth(0.26, 0.16, r)
        a = smooth(0.47, 0.35, r) - b
        w[np.arange(len(p)), 1 + f * 2] = a
        w[np.arange(len(p)), 2 + f * 2] = b
        w[:, 0] = 1 - a - b
        weights.append(w)
    if not right:
        joints = [tuple(p * 1 for p in j) for j in joints]
    # Peukalo osoittaa nyt +X suuntaan, joten muoto kelpaa oikeaksi kädeksi sellaisenaan; kolmioiden kierto korjataan.
    if not right:
        parts = [(p, k[:, ::-1], m) for p, k, m in parts]
    return parts, joints, weights


# --- Luuranko ja kokoaminen ------------------------------------------------

BONES = {}


def bone(name, origin, basis=np.eye(3)):
    BONES[name] = (np.asarray(origin, float), np.asarray(basis, float))


def aim(direction, forward=(0, 0, -1)):
    """Kanta, jossa -Y osoittaa suuntaan direction ja -Z suunnilleen kohti forward."""
    y = -np.asarray(direction, float) / np.linalg.norm(direction)
    z = -np.asarray(forward, float)
    z -= y * (z @ y)
    z /= np.linalg.norm(z)
    return np.stack([np.cross(y, z), y, z], 1)


class Model:
    def __init__(self):
        self.v, self.t, self.m, self.w, self.n = [], [], [], [], 0

    def add(self, v, t, material, weights):
        """weights: luun nimi tai {luu: painot}."""
        if isinstance(weights, str):
            weights = {weights: np.ones(len(v))}
        self.v.append(v)
        self.t.append(t + self.n)
        self.m += [material] * len(t)
        self.w.append((self.n, weights))
        self.n += len(v)

    def gear(self, parts, bone_name):
        for v, t, m in parts:
            self.add(v, t, m, bone_name)

    def arrays(self):
        return np.concatenate(self.v), np.concatenate(self.t)


def uniform_weights(v, t):
    w = {}
    y = v[:, 1]
    rest = np.ones(len(v))
    for side, tag in ((1, "r"), (-1, "l")):
        a = v * [side, 1, 1]
        s = along_arm(a)
        below = np.linalg.norm(a - SHOULDER - s[:, None] * arm_frame(), axis=1)
        k = smooth(-0.05, 0.06, s) * smooth(0.145, 0.095, below) * (a[:, 0] > 0.10)
        fore = smooth(UPPER - 0.05, UPPER + 0.05, s) * k
        w["arm_" + tag] = k - fore
        w["fore_" + tag] = fore
        rest = rest - k
    torso = smooth(0.94, 1.10, y)
    leg = smooth(0.97, 0.82, y) * rest
    for side, tag in ((1, "r"), (-1, "l")):
        half = smooth(-0.025, 0.025, v[:, 0] * side) * leg
        shin = smooth(KNEE + 0.06, KNEE - 0.06, y) * half
        w["leg_" + tag] = half - shin
        w["shin_" + tag] = shin
    w["spine"] = rest * torso
    w["hips"] = np.maximum(rest - leg - rest * torso, 0)
    # Painot tasoitetaan verkkoa pitkin, jotta kainalot ja haarat taipuvat pehmeästi
    e = np.concatenate([t[:, [0, 1]], t[:, [1, 2]], t[:, [2, 0]]])
    m = coo_matrix((np.ones(len(e) * 2), (np.r_[e[:, 0], e[:, 1]], np.r_[e[:, 1], e[:, 0]])), (len(v),) * 2).tocsr()
    m.data[:] = 1
    degree = np.asarray(m.sum(1))
    all_w = np.stack(list(w.values()), 1)
    for _ in range(6):
        all_w = 0.5 * all_w + 0.5 * (m @ all_w) / np.maximum(degree, 1)
    return {k: all_w[:, i] for i, k in enumerate(w)}


def shade(model, others):
    """Varjostus koloihin: osuuko pinnasta lähtevä säde lähellä olevaan pintaan."""
    v, t = model.arrays()
    av, at = [v], [t]
    for o in others:
        a, b = o.arrays()
        at.append(b + sum(len(x) for x in av))
        av.append(a)
    tree = BVHTree.FromPolygons(np.concatenate(av).tolist(), np.concatenate(at).tolist())
    n = normals(v, t)
    k = np.arange(28) + 0.5
    phi, z = k * 2.39996, np.sqrt(1 - k / 28 * 0.94)
    r = np.sqrt(1 - z * z)
    dirs = np.stack([r * np.cos(phi), r * np.sin(phi), z], 1)
    out = np.empty(len(v))
    for i in range(len(v)):
        q = Vector(n[i]).to_track_quat("Z", "Y").to_matrix()
        o = Vector(v[i] + n[i] * 0.0015)
        hit = 0.0
        for d in dirs:
            h = tree.ray_cast(o, q @ Vector(d), 0.10)
            if h[0]:
                hit += 1 - h[3] / 0.10
        out[i] = 1 - hit / len(dirs)
    return np.clip(out * 1.15 + 0.02, 0.12, 1.0) ** 1.3


def to_blender(p):
    return np.stack([p[..., 0], -p[..., 2], p[..., 1]], -1)


def export(models):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    arm = bpy.data.objects.new("Skeleton", bpy.data.armatures.new("Skeleton"))
    scene.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    for name, (origin, basis) in BONES.items():
        b = arm.data.edit_bones.new(name)
        b.head = to_blender(origin).tolist()
        b.tail = to_blender(origin + basis[:, 1] * 0.05).tolist()      # luun +Y on raajaa vastaan, kuten pelin nivelissä
        b.align_roll(Vector(to_blender(basis[:, 2]).tolist()))
    bpy.ops.object.mode_set(mode="OBJECT")
    mats = {}
    for name, model in models.items():
        v, t = model.arrays()
        o = to_object(to_blender(v), t, name)
        me = o.data
        for m in dict.fromkeys(model.m):
            mats.setdefault(m, bpy.data.materials.new(m))
            me.materials.append(mats[m])
        slot = {m.name: i for i, m in enumerate(me.materials)}
        me.polygons.foreach_set("material_index", [slot[m] for m in model.m])
        me.shade_smooth()
        me.set_sharp_from_angle(angle=math.radians(48))
        # Laatikkoprojektio: UV metreinä, joten kuviot ovat kaikilla pinnoilla samankokoisia
        tri = v[t]
        axis = np.abs(np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0])).argmax(1)
        uv = np.stack([np.where(axis[:, None] == 0, tri[..., 2], tri[..., 0]), np.where(axis[:, None] == 1, tri[..., 2], tri[..., 1])], -1)
        me.uv_layers.new(name="UVMap").data.foreach_set("uv", uv.reshape(-1).tolist())
        ao = shade(model, [x for x in models.values() if x is not model])
        col = me.color_attributes.new("Color", "BYTE_COLOR", "POINT")
        col.data.foreach_set("color", np.repeat(ao[:, None], 4, 1).reshape(-1).tolist())
        me.color_attributes.active_color = col
        groups = {}
        for start, weights in model.w:
            for b, w in weights.items():
                g = groups.setdefault(b, o.vertex_groups.get(b) or o.vertex_groups.new(name=b))
                for i in np.where(w > 0.004)[0]:
                    g.add([int(start + i)], float(w[i]), "REPLACE")
        o.parent = arm
        o.modifiers.new("Skeleton", "ARMATURE").object = arm
        print(name, len(v), len(t), dict(zip(*np.unique(model.m, return_counts=True))))
    bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_animations=False, export_vertex_color="ACTIVE", export_all_influences=False, export_materials="EXPORT", export_yup=True)


def camouflage(path, size=512):
    """Saumaton maastokuvio: vaakasuuntaisia laikkuja neljällä sävyllä."""
    rng = np.random.default_rng(4)

    def field(fx, fy):
        g = rng.random((fy, fx))
        y, x = np.mgrid[0:size, 0:size] / size
        x, y = x * fx, y * fy
        i, j = x.astype(int), y.astype(int)
        a, b = x - i, y - j
        a, b = a * a * (3 - 2 * a), b * b * (3 - 2 * b)
        at = lambda u, w: g[w % fy, u % fx]
        return (at(i, j) * (1 - a) + at(i + 1, j) * a) * (1 - b) + (at(i, j + 1) * (1 - a) + at(i + 1, j + 1) * a) * b

    blotch = lambda fx, fy: 0.60 * field(fx, fy) + 0.28 * field(fx * 3, fy * 3) + 0.12 * field(fx * 8, fy * 7)
    img = np.empty((size, size, 3))
    img[:] = (0.330, 0.320, 0.235)
    a, b, c, d = blotch(5, 9), blotch(6, 10), blotch(7, 13), blotch(6, 14)
    img[a > 0.50] = (0.255, 0.265, 0.180)
    img[b > 0.58] = (0.205, 0.180, 0.125)
    img[c > 0.63] = (0.130, 0.130, 0.095)
    img[(d > 0.64) & (c < 0.6)] = (0.395, 0.375, 0.290)
    image = bpy.data.images.new("camo", size, size)
    image.pixels.foreach_set(np.concatenate([img, np.ones((size, size, 1))], 2).astype(np.float32).ravel())
    image.filepath_raw, image.file_format = path, "PNG"
    image.save()


def main():
    hv, ht = load_body()
    cloth = uniform(hv, ht)
    hood = head_mesh(hv, ht)
    kit = Kit()

    d = arm_frame()
    elbow, wrist = SHOULDER + d * UPPER, SHOULDER + d * (UPPER + FORE)
    tilt = aim(d)
    bone("hips", [0, HIPS, 0])
    bone("spine", [0, SPINE, 0])
    bone("head", [0, HEAD, 0])
    parts, joints, finger_weights = glove(kit)
    M = np.array([-1, 1, 1])
    for side, tag in ((1, "r"), (-1, "l")):
        k = np.array([side, 1, 1])
        b = tilt if side == 1 else aim(d * k)
        bone("arm_" + tag, SHOULDER * k, b)
        bone("fore_" + tag, elbow * k, b)
        bone("hand_" + tag, wrist * k, b)
        bone("leg_" + tag, HIP * k)
        bone("shin_" + tag, [HIP[0] * side, KNEE, 0])
        bone("foot_" + tag, [HIP[0] * side, ANKLE, 0])
        for f, (p0, p1, p2) in enumerate(joints):
            fwd = [0, 0, -1] if f < 4 else [-1, 0, -0.6]
            for part, a, c in (("a", p0, p1), ("b", p1, p2)):
                bone("f%d%s_%s" % (f, part, tag), wrist * k + b @ (a * k), b @ aim((c - a) * k, np.array(fwd) * k))

    body, head = Model(), Model()
    body.add(*cloth, "uniform", uniform_weights(*cloth))
    names = ["hand"] + ["f%d%s" % (f, p) for f in range(5) for p in "ab"]
    for side, tag in ((1, "r"), (-1, "l")):
        k = np.array([side, 1, 1])
        b = BONES["hand_" + tag][1]
        for (v, t, m), w in zip(parts, finger_weights):
            body.add((v * k) @ b.T + wrist * k, t if side == 1 else t[:, ::-1], m, {n + "_" + tag: w[:, i] for i, n in enumerate(names)})

    # Saappaat: kärki eteen, mallin oma sivuttaiskulma oikaistaan
    boot = kit.item("heel.001,laces.001,rim.001,tongue.001,upper.001,horn_loop.001", 3600)
    r = place(boot, [0.20, 0.215, 0.195], [0.097, 0.108, -0.055], rot("Y", 6))
    body.gear(r, "foot_r")
    body.gear(flip_x(r), "foot_l")
    pad = place(kit.item("knee_pad_front,knee_pad_main,elastic,knee_pad_clips,knee_padding,rivets_knp", 3000), [0.235, 0.215, 0.225], [0.093, 0.482, 0.002])
    body.gear(pad, "shin_r")
    body.gear(flip_x(pad), "shin_l")

    body.gear(place(kit.item("Cube,Cube.001,Cube.002,Cube.003,Cube.004", 12000), [0.222, 0.215, 0.183], [0, 1.297, 0.004]), "spine")
    mag = kit.item("556_mag_pouch_02_main,molle_loops_mgp02,556_mag_pouch_02_elastic,556_mag_pouch_02_poppers", 1500)
    for x in (-0.095, 0.0, 0.095):
        body.gear(place(mag, 0.178, [x, 1.185, -0.178]), "spine")
    body.gear(place(kit.item("radio,radio_pouch_main,molle_strapiing_rdp", 2200), 0.150, [-0.095, 1.405, -0.168]), "spine")
    body.gear(place(kit.item("chemlight_MAIN", 260), 0.16, [0.115, 1.40, -0.160]), "spine")
    belt = kit.item("molle_loops_mlb,molle_belt_main,padding_belt,strap_belt", 3200)
    body.gear(place(belt, [0.205, 0.19, 0.205], [0, 1.005, 0.006]), "hips")
    body.gear(place(kit.item("med_pouch_main,molle_loops_mdp,med_pouch_cross,med_pouch_backing,med_pouch_zipper", 1800), 0.165, [-0.215, 0.955, 0.03], rot("Y", 90)), "hips")
    body.gear(place(kit.item("util_pouch_main,molle_loops_utp,zipper_utp", 1500), 0.150, [0.212, 0.965, 0.055], rot("Y", -90)), "hips")
    body.gear(place(kit.item("holster_main,backplate", 1200), 0.20, [0.205, 0.80, -0.02], rot("Y", -90)), "leg_r")
    ruck = kit.item("hydo_pouch_main,molle_loops_hdp,hydo_pouch_buckles", 2600)
    for x in (-0.092, 0.092):
        body.gear(place(ruck, [0.195, 0.235, 0.25], [x, 0.73, 0.165], rot("Y", 180)), "hips")
    # Ranteisiin kello ja GPS, näyttö kämmenselän puolelle
    for names, budget, size, tag, bone_side in (("watch_strap,watch_body,watch_face,watch_screen", 800, 0.27, "r", 1), ("gps_outer,gps_screen,gps_inner,gps_bottom,gps_wriststrap", 1500, 0.29, "l", -1)):
        b = BONES["fore_" + tag][1]
        at = (SHOULDER + d * (UPPER + 0.185)) * [bone_side, 1, 1]
        body.gear(place(kit.item(names, budget), size, at, b @ rot("Y", 180) @ rot("Z", 90 * bone_side)), "fore_" + tag)

    head.add(*hood, "hood", "head")
    lens, frame, strap = goggles()
    head.add(*lens, "lens", "head")
    head.add(*frame, "plastic", "head")
    head.add(*strap, "strap", "head")
    names = "chinstrap.001,adjuster_pad.001,adjuster_nut.001,chinstrap_buckle.001,chinstrap_adjustment.001,frontmount.001,Sphere,Plane.001,Sphere.001,Sphere.002,microd.001,mic.001,speakers.001,active_mics.001,headset_body.001,earpads.001,rubber_gromets.001"
    head.gear(place(kit.item(names, 13000), [0.200, 0.205, 0.198], [0, 1.688, 0.004]), "head")

    camouflage(OUT.replace(".glb", "_camo.png"))
    export({"BodyMesh": body, "HeadMesh": head})


if __name__ == "__main__":
    main()
