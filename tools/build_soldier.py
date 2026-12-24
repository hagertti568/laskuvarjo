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
from scipy.sparse.csgraph import connected_components, dijkstra
from scipy.spatial import cKDTree

KIT, HUMAN, OUT = sys.argv[1:4]
ARM_TILT = math.radians(35)      # kädet lepoasennossa viistosti alas
HIPS, SPINE, HEAD = 0.95, 1.01, 1.54
RUCK = np.array([0.0, 0.97, 0.15])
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
    t = t[~((x.min(1) < 0) & (x.max(1) > 0) & leg[t].all(1))]
    # Irtopalat pois ja leikkausreiät umpeen
    group = connected_components(coo_matrix((np.ones(len(t) * 2), (t[:, [0, 1]].ravel(), t[:, [1, 2]].ravel())), (len(v),) * 2), False)[1]
    v, t = drop(v, t, np.bincount(group[t[:, 0]], minlength=group.max() + 1)[group] < 400)
    bm = bmesh.new()
    vs = [bm.verts.new(p) for p in v]
    for a in t:
        try:
            bm.faces.new([vs[i] for i in a])
        except ValueError:
            pass
    bmesh.ops.holes_fill(bm, edges=[e for e in bm.edges if e.is_boundary], sides=0)
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    bm.verts.index_update()
    v, t = np.array([p.co[:] for p in bm.verts]), np.array([[p.index for p in f.verts] for f in bm.faces])
    bm.free()
    return v, t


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


# --- Laskuvarjoreppu ja valjaat ---------------------------------------------

def outline(x, y, corners):
    """Etäisyys monikulmion reunaan, sisällä positiivinen."""
    c = np.array(corners, float)
    best, inside = np.full(x.shape, 9.0), np.zeros(x.shape, bool)
    for a, b in zip(c, np.roll(c, -1, 0)):
        e = b - a
        k = np.clip(((x - a[0]) * e[0] + (y - a[1]) * e[1]) / (e @ e), 0, 1)
        best = np.minimum(best, np.hypot(x - a[0] - k * e[0], y - a[1] - k * e[1]))
        if a[1] != b[1]:
            inside ^= ((a[1] > y) != (b[1] > y)) & (x < (b[0] - a[0]) * (y - a[1]) / (b[1] - a[1]) + a[0])
    return np.where(inside, best, -best)


def shell(half_width, y0, y1, depth, front, power, layers, material, step=0.0052, folds=0.0025):
    """Selkää vasten istuva reppu. depth(y) = paksuus, front(y) = selän pinta.
    layers: läpät alimmasta ylimpään [(monikulmio, paksuus, reunanauhan leveys)]."""
    def surface(X, Y):
        edge = np.clip(np.minimum(Y - y0, y1 - Y) / 0.045, 0, 1)
        round_y = np.sqrt(np.maximum(1 - (1 - edge) ** 2, 0))
        A = np.clip(X / (half_width(Y) * (0.82 + 0.18 * round_y)), -1, 1)
        round_x = np.maximum(1 - np.abs(A) ** power, 0) ** (1 / 2.4)
        lift = np.zeros(X.shape)
        for corners, h, _ in layers:
            d = outline(X, Y, corners)
            lift += h * smooth(-0.002, 0.004, d) - 0.0035 * np.exp(-((d + 0.004) / 0.005) ** 2)   # kangas painuu läpän reunan alla
        # Kankaan rypyt
        q = np.stack([X * 16, Y * 26, 0 * X], -1).reshape(-1, 3)
        r = (1 - np.abs(2 * noise(q + 1.5 * noise(q * 0.6)[:, None]) - 1)).reshape(X.shape)
        lift += folds * (r ** 2 - 0.4)
        return front(Y) + depth(Y) * round_x * (0.25 + 0.75 * round_y), lift * round_x * round_y

    a = np.linspace(-1, 1, 60)
    a = np.sign(a) * (1 - (1 - np.abs(a)) ** 1.5)             # tiheämpi verkko reunoissa
    Y, A = np.meshgrid(np.linspace(y1, y0, int((y1 - y0) / step) + 1), a, indexing="ij")
    edge = np.clip(np.minimum(Y - y0, y1 - Y) / 0.045, 0, 1)
    X = A * half_width(Y) * (0.82 + 0.18 * np.sqrt(np.maximum(1 - (1 - edge) ** 2, 0)))
    Z, lift = surface(X, Y)
    v, t = grid(np.stack([X, Y, Z], -1), True)
    n = normals(v, t)
    if n[:, 2].sum() < 0:
        t, n = t[:, ::-1], -n
    v = v + n * lift.ravel()[:, None]
    # Selkäpuoli umpeen
    rim = v.copy()
    rim[:, 2] = front(rim[:, 1]) - 0.030
    # Reunakaistale sulkee raon kankaan ja selkälevyn välissä
    r, c = Y.shape
    i = np.arange(r * c).reshape(r, c)
    loop = np.concatenate([i[0], i[1:, -1], i[-1, -2::-1], i[-2:0:-1, 0]])
    after = np.roll(loop, -1)
    k = len(v)
    skirt = np.concatenate([np.stack([loop, after, after + k], 1), np.stack([loop, after + k, loop + k], 1)])
    both = np.concatenate([v, rim])
    f = np.cross(both[skirt[:, 1]] - both[skirt[:, 0]], both[skirt[:, 2]] - both[skirt[:, 0]])
    away = both[skirt].mean(1) - [0, (y0 + y1) / 2, 0]
    if (f[:, :2] * away[:, :2]).sum() < 0:
        skirt = skirt[:, ::-1]
    parts = [(v, t, material), (*reduce(rim, t[:, ::-1], 300), material), (*drop(both, skirt, np.zeros(len(both), bool)), material)]
    # Reunanauhat läppien reunoille, mutta ei päällä olevan läpän alle
    for k, (corners, _, width) in enumerate(layers):
        c = np.array(corners, float)
        mid = c.mean(0)
        c = mid + (c - mid) * (1 - 0.5 * width / np.linalg.norm(c - mid, axis=1, keepdims=True))
        path = curve(np.concatenate([(c[-1:] + c[:1]) / 2, c, (c[-1:] + c[:1]) / 2]), 0.006)
        x, y = path[:, 0], path[:, 1]
        show = (np.abs(x) < half_width(y) * 0.95) & (y > y0 + 0.012) & (y < y1 - 0.012)
        for later, _, _ in layers[k + 1:]:
            show &= outline(x, y, later) < 0.003
        z, up = surface(x, y)
        e = 0.002
        slope = lambda dx, dy: (surface(x + dx, y + dy)[0] - surface(x - dx, y - dy)[0]) / (2 * e)
        out = np.stack([-slope(e, 0), -slope(0, e), 1 + 0 * x], 1)
        out /= np.linalg.norm(out, axis=1, keepdims=True)
        p = np.stack([x, y, z], 1) + out * (up + 0.0008)[:, None]
        cuts = np.where(np.diff(np.r_[False, show, False].astype(int)))[0].reshape(-1, 2)
        for i, j in cuts:
            if j - i >= 4:
                parts.append((*ribbon(p[i:j], out[i:j], width, 0.0018), "tape"))
    return parts


def ribbon(points, normal, width=0.044, thick=0.0035):
    """Litteä vyönauha pisteiden kautta. normal = ulospäin osoittava suunta joka pisteessä."""
    p, n = np.asarray(points, float), np.asarray(normal, float)
    along = np.gradient(p, axis=0)
    along /= np.linalg.norm(along, axis=1, keepdims=True)
    side = np.cross(along, n)
    side /= np.linalg.norm(side, axis=1, keepdims=True)
    n = np.cross(side, along)
    w = width / 2
    ring = [(-w, 0), (-w * 0.92, thick), (w * 0.92, thick), (w, 0), (w, -thick), (-w, -thick), (-w, 0)]
    v, t = grid(np.stack([p + side * a + n * b for a, b in ring], 1))
    f = np.cross(v[t[:, 1]] - v[t[:, 0]], v[t[:, 2]] - v[t[:, 0]])
    row = np.minimum(t.min(1) // len(ring), len(p) - 1)
    if ((v[t].mean(1) - p[row]) * f).sum() < 0:
        t = t[:, ::-1]
    return v, t


def curve(points, step=0.012):
    """Pehmeä käyrä pisteiden kautta tasavälein."""
    p = np.asarray(points, float)
    s = np.r_[0, np.cumsum(np.linalg.norm(np.diff(p, axis=0), axis=1))]
    u = np.linspace(0, s[-1], max(6, int(s[-1] / step)))
    q = np.stack([np.interp(u, s, p[:, k]) for k in range(p.shape[1])], 1)
    for _ in range(8):
        q[1:-1] = 0.5 * q[1:-1] + 0.25 * (q[:-2] + q[2:])
    return q


def on_body(tree, points, normal, gap=0.004):
    """Painaa nauhan vartalon pintaa vasten ulkoa päin."""
    p = np.array(points, float)
    lift = np.full(len(p), np.nan)
    for i in range(len(p)):
        h = tree.ray_cast(Vector(p[i] + normal[i] * 0.20), Vector(-normal[i]), 0.34)
        if h[0]:
            lift[i] = 0.20 - h[3] + gap
    ok = np.isfinite(lift)
    lift = np.interp(np.arange(len(p)), np.where(ok)[0], lift[ok])
    # Kireä nauha ei painu koloihin
    taut = lift.copy()
    for _ in range(12):
        taut[1:-1] = np.maximum(lift[1:-1], 0.5 * (taut[:-2] + taut[2:]))
    return p + normal * taut[:, None]


def tube(points, r, sides=6):
    """Pyöreä lanka tai rengas pisteiden kautta."""
    p = np.asarray(points, float)
    a = np.gradient(p, axis=0)
    if np.allclose(p[0], p[-1]):
        a[0] = a[-1] = p[1] - p[-2]
    a /= np.linalg.norm(a, axis=1, keepdims=True)
    ref = np.array([0.0, 0, 1]) if np.abs(a[:, 2]).max() < 0.95 else np.array([0.3, 1.0, 0.1])
    x = np.cross(a, ref)
    x /= np.linalg.norm(x, axis=1, keepdims=True)
    y = np.cross(a, x)
    k = np.linspace(0, 2 * np.pi, sides + 1)
    return grid(p[:, None] + r * (np.cos(k)[None, :, None] * x[:, None] + np.sin(k)[None, :, None] * y[:, None]), True)


def ring(centre, rx, ry, r, tilt=np.eye(3), corner=1.0, seg=20):
    """Rengas tai pyöristetty nelikulmio xy-tasossa."""
    k = np.linspace(0, 2 * np.pi, seg + 1)
    c, s = np.cos(k), np.sin(k)
    p = np.stack([np.sign(c) * np.abs(c) ** corner * rx, np.sign(s) * np.abs(s) ** corner * ry, 0 * k], 1)
    p[-1] = p[0]
    return tube(p @ tilt.T + centre, r)


def buckle(centre, size, tilt=np.eye(3)):
    """Kitkasolki: kehys ja poikkitanko."""
    x, y = size
    bar = np.array([[-x, 0, 0], [0, 0, 0.002], [x, 0, 0]]) @ tilt.T + centre
    return [(*ring(centre, x, y, 0.0042, tilt, 0.35), "steel"), (*tube(bar, 0.0036), "steel")]


def container():
    """Matala varjoreppu: varavarjo ylhäällä, päävarjo alhaalla, läpät ja reunanauhat."""
    back = lambda y: np.interp(y, [0.95, 1.05, 1.15, 1.30, 1.42, 1.52], [0.128, 0.122, 0.130, 0.140, 0.128, 0.098])
    depth = lambda y: np.interp(y, [0.97, 1.02, 1.10, 1.17, 1.225, 1.265, 1.33, 1.42, 1.50, 1.53], [0.085, 0.118, 0.142, 0.138, 0.112, 0.108, 0.124, 0.120, 0.092, 0.075])
    wide = lambda y: np.interp(y, [0.97, 1.10, 1.24, 1.38, 1.53], [0.158, 0.166, 0.160, 0.172, 0.150])
    layers = [
        # Päävarjon läpät: alhaalta, sivuilta ja ylhäältä
        ([(-0.13, 0.96), (0.13, 0.96), (0.075, 1.13), (-0.075, 1.13)], 0.003, 0.012),
        ([(-0.20, 0.99), (-0.115, 1.00), (0.012, 1.085), (0.012, 1.135), (-0.12, 1.225), (-0.20, 1.225)], 0.003, 0.012),
        ([(0.20, 0.99), (0.115, 1.00), (-0.012, 1.085), (-0.012, 1.135), (0.12, 1.225), (0.20, 1.225)], 0.003, 0.012),
        # Varavarjon läpät
        ([(-0.20, 1.265), (-0.10, 1.262), (0.012, 1.345), (0.012, 1.395), (-0.11, 1.505), (-0.20, 1.505)], 0.003, 0.012),
        ([(0.20, 1.265), (0.10, 1.262), (-0.012, 1.345), (-0.012, 1.395), (0.11, 1.505), (0.20, 1.505)], 0.003, 0.012),
        # Sokkien suojaläpät: varavarjon läppä jatkuu niskasta, päävarjon läppä repun keskeltä
        ([(-0.085, 1.56), (0.085, 1.56), (0.062, 1.36), (0.040, 1.325), (-0.040, 1.325), (-0.062, 1.36)], 0.005, 0.012),
        ([(-0.070, 1.262), (0.070, 1.262), (0.052, 1.10), (0.032, 1.070), (-0.032, 1.070), (-0.052, 1.10)], 0.005, 0.012),
    ]
    parts = shell(wide, 0.97, 1.53, depth, back, 3.6, layers, "container")
    surface = lambda y: back(y) + depth(y)
    # Varavarjon ja päävarjon välissä kulkeva poikkinauha ja sen soljet
    for s in (-1, 1):
        x = np.linspace(0.165, 0.078, 8) * s
        z = back(1.243) + depth(1.243) * (1 - np.abs(x / 0.162).clip(0, 1) ** 3.6) ** (1 / 2.4) + 0.004
        parts.append((*ribbon(np.stack([x, 0 * x + 1.243, z], 1), np.tile([0, 0, 1.0], (8, 1)), 0.026), "tape"))
    # Läppien kielekkeet
    for y in (1.348, 1.092):
        p = np.array([[0, y + 0.014, surface(y + 0.014) + 0.010], [0, y - 0.010, surface(y - 0.010) + 0.011], [0, y - 0.034, surface(y - 0.034) + 0.009]])
        parts.append((*ribbon(curve(p, 0.006), np.tile([0, 0, 1.0], (len(curve(p, 0.006)), 1)), 0.030, 0.003), "tape"))
    return parts


def ruck():
    """Varustereppu, joka roikkuu varjorepun alla kahdesta hihnasta. Selkää vasten oleva puoli on suora."""
    front = lambda y: np.interp(y, [0.56, 0.75, 0.93], [0.112, 0.122, 0.138])
    depth = lambda y: np.interp(y, [0.56, 0.62, 0.72, 0.84, 0.925], [0.105, 0.140, 0.152, 0.140, 0.095])
    wide = lambda y: np.interp(y, [0.56, 0.68, 0.84, 0.925], [0.145, 0.160, 0.158, 0.135])
    layers = [
        ([(-0.20, 0.55), (0.20, 0.55), (0.20, 0.690), (-0.20, 0.690)], 0.006, 0.014),
        ([(-0.115, 0.715), (0.115, 0.715), (0.110, 0.860), (-0.110, 0.860)], 0.012, 0.012),
    ]
    parts = shell(wide, 0.56, 0.925, depth, front, 4.0, layers, "ruck", 0.0062, 0.006)
    surface = lambda x, y: front(y) + depth(y) * np.maximum(1 - np.abs(x / wide(y)).clip(0, 1) ** 4.0, 0) ** (1 / 2.4)
    for x in (-0.082, 0.082):
        # Kompressiohihna repun ympäri ja ripustus varjorepun alareunaan
        y = np.linspace(0.572, 0.912, 26)
        p = np.stack([0 * y + x, y, surface(x, y) + 0.015], 1)
        hang = np.array([[x, 0.945, 0.225], [x, 0.985, 0.205], [x, 1.02, 0.195]])
        p = curve(np.concatenate([p, hang]), 0.012)
        n = np.cross(np.tile([1.0, 0, 0], (len(p), 1)), np.gradient(p, axis=0))
        parts.append((*ribbon(p, n * np.sign(n[len(n) // 2, 2]), 0.028), "tape"))
        parts += buckle(np.array([x, 0.700, surface(x, 0.700) + 0.022]), (0.019, 0.013))
        parts += buckle(np.array([x, 0.945, 0.232]), (0.019, 0.013), rot("X", -35))
    # Laskuköysi nipussa repun kyljessä
    k = np.linspace(0, 2 * np.pi * 7, 150)
    loops = np.stack([0.164 + 0.012 * np.cos(k), 0.80 + 0.055 * np.sin(k), 0.175 + 0.0035 * k / (2 * np.pi) * 2], 1)
    parts.append((*tube(loops, 0.0035, 5), "rope"))
    return parts


def harness(tree):
    """Valjaat: olkahihnat, rintahihna ja reisihihnat metallisolkineen. Palauttaa osat ilman painoja."""
    parts = []
    M = [-1, 1, 1]
    # Olkahihna reiden edestä rinnan ja olkapään yli selkään
    path = curve(np.array([[0.118, 0.865, -0.1], [0.140, 0.95, -0.1], [0.152, 1.08, -0.1], [0.156, 1.22, -0.1], [0.146, 1.36, -0.1], [0.130, 1.455, -0.07], [0.122, 1.50, 0.0], [0.118, 1.485, 0.06], [0.116, 1.44, 0.11], [0.116, 1.38, 0.13]]))
    up = smooth(1.40, 1.50, path[:, 1])
    ang = np.where(path[:, 2] < 0.01, up * 80, 80 + 90 * smooth(0.0, 0.10, path[:, 2]))
    n = np.stack([0 * ang, np.sin(np.radians(ang)), -np.cos(np.radians(ang))], 1)
    main = on_body(tree, path, n, 0.006)
    for _ in range(3):
        main[1:-1] = 0.5 * main[1:-1] + 0.25 * (main[:-2] + main[2:])
    at = lambda y: main[np.where(main[:, 2] < 0.0)[0]][np.abs(main[main[:, 2] < 0.0][:, 1] - y).argmin()]
    # Rintahihna
    c = at(1.325)
    x = np.linspace(-c[0], c[0], 26)
    chest = np.stack([x, 0 * x + c[1], 0 * x - 0.1], 1)
    chest = on_body(tree, chest, np.tile([0, 0, -1.0], (26, 1)), 0.009)
    parts.append((*ribbon(chest, np.tile([0, 0, -1.0], (26, 1)), 0.036), "tape"))
    parts += buckle(chest[8] + [0, 0, -0.008], (0.017, 0.024))
    for side in (1, -1):
        k = np.array([side, 1, 1.0])
        parts.append((*ribbon(main * k, n * k, 0.046), "tape"))
        front = lambda y, d=0.008: at(y) * k + [0, 0, -d]
        # Kolmen renkaan irrotin olkapään edessä
        lean = rot("X", 28)
        for y, r in ((1.405, 0.022), (1.428, 0.015), (1.446, 0.010)):
            parts.append((*ring(front(y, 0.009), r, r, 0.0036, lean, 1.0, 22), "steel"))
        parts += buckle(front(1.045, 0.006), (0.027, 0.018))
        # Reisihihna
        a = np.linspace(0, 2 * np.pi, 44)
        out = np.stack([np.cos(a), 0 * a, np.sin(a)], 1)
        mid = np.stack([0.103 + 0 * a, 0.845 + 0.032 * np.cos(a), 0.004 + 0 * a], 1)
        loop = mid.copy()
        for i in range(len(a)):
            # Puvussa on sisä- ja ulkopinta: nauha tulee uloimman päälle, mutta ei toiseen reiteen asti
            r = 0.0
            while h := tree.ray_cast(Vector(mid[i] + out[i] * (r + 0.001)), Vector(out[i]), 0.125 - r)[3]:
                r += h + 0.001
            loop[i] = mid[i] + out[i] * ((r or 0.095) + 0.006)
        loop[:, 0] = np.maximum(loop[:, 0], 0.012)
        for _ in range(3):
            q = 0.5 * loop[:-1] + 0.25 * (np.roll(loop[:-1], 1, 0) + np.roll(loop[:-1], -1, 0))
            loop = np.concatenate([q, q[:1]])
        parts.append((*ribbon(loop * k, out * k, 0.044), "tape"))
        i = np.abs(a - math.radians(305)).argmin()
        parts += buckle((loop[i] + out[i] * 0.007) * k, (0.018, 0.027), rot("Y", side * (90 - 305 + 180)))
    # Laukaisukahva oikealla: metallinen D-kahva taskussaan. Varavarjon punainen kahva vasemmalla.
    d = at(1.235) + [0.010, 0, -0.012]
    parts.append((*ring(d, 0.021, 0.034, 0.0052, rot("Y", -12), 0.55), "steel"))
    parts.append((*tube(curve([d + [0, 0.034, 0], at(1.30) + [0.004, 0, -0.008], at(1.375) + [0.010, 0, -0.006]], 0.01), 0.0040, 6), "steel"))
    d = at(1.235) * M + [-0.014, 0, -0.016]
    parts.append((*ring(d, 0.022, 0.034, 0.0085, rot("Y", 12), 0.5), "handle"))
    parts.append((*tube(curve([d + [0, 0.034, 0], at(1.30) * M + [-0.004, 0, -0.008], at(1.375) * M + [-0.010, 0, -0.006]], 0.01), 0.0040, 6), "steel"))
    return parts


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
        me.validate()
        o.parent = arm
        o.modifiers.new("Skeleton", "ARMATURE").object = arm
        print(name, len(v), len(t), dict(zip(*np.unique(model.m, return_counts=True))))
    bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_animations=False, export_vertex_color="ACTIVE", export_all_influences=False, export_materials="EXPORT", export_yup=True)


def export_ruck():
    """Varustereppu omana mallinaan istuvien hyppääjien jalkojen väliin, pohja origossa."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for i, (v, t, m) in enumerate(ruck()):
        keep = v[:, 1] < 0.945
        v, t = drop(v, t, ~keep)
        if not len(t):
            continue
        o = to_object(to_blender((v - [0, 0.56, 0.20]) * [-1, 1, -1]), t, "Ruck%d" % i)
        o.data.materials.append(bpy.data.materials.get(m) or bpy.data.materials.new(m))
        o.data.shade_smooth()
        o.data.set_sharp_from_angle(angle=math.radians(48))
        uv = v[t][..., :2].reshape(-1)
        o.data.uv_layers.new(name="UVMap").data.foreach_set("uv", uv.tolist())
    for o in bpy.data.objects:
        o.select_set(True)
    bpy.context.view_layer.objects.active = bpy.data.objects[0]
    bpy.ops.object.join()
    bpy.ops.export_scene.gltf(filepath=OUT.replace("soldier", "ruck") if "soldier" in OUT else OUT.replace(".glb", "_ruck.glb"), export_format="GLB", export_yup=True)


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
    bone("ruck", RUCK)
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

    vest = place(kit.item("Cube,Cube.001,Cube.002,Cube.003,Cube.004", 12000), [0.222, 0.215, 0.183], [0, 1.297, 0.004])
    body.gear(vest, "spine")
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
    body.gear(container(), "spine")
    for v, t, m in ruck():
        # Ripustushihnojen yläpäät seuraavat varjoreppua, jotta ne eivät irtoa, kun selkä taipuu
        k = smooth(0.93, 1.0, v[:, 1]) if m == "tape" else np.zeros(len(v))
        body.add(v, t, m, {"ruck": 1 - k, "spine": k})
    # Valjaat painetaan puvun ja liivin pintaan, ja ne taipuvat samoilla painoilla kuin puku alla
    under = [cloth] + [(v, t) for v, t, _ in vest]
    first = np.cumsum([0] + [len(v) for v, _ in under])
    tree = BVHTree.FromPolygons(np.concatenate([v for v, _ in under]).tolist(), np.concatenate([t + k for (_, t), k in zip(under, first)]).tolist())
    skin, near = uniform_weights(*cloth), cKDTree(cloth[0])
    for v, t, m in harness(tree):
        i = near.query(v)[1]
        if v[:, 1].min() > 1.0:
            body.add(v, t, m, "spine")
        elif m == "steel":
            j = near.query(v.mean(0))[1]
            body.add(v, t, m, {k: np.full(len(v), w[j]) for k, w in skin.items()})
        else:
            on_vest = smooth(1.02, 1.12, v[:, 1])
            w = {k: x[i] * (1 - on_vest) for k, x in skin.items()}
            w["spine"] = w["spine"] + on_vest
            body.add(v, t, m, w)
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
    export_ruck()


if __name__ == "__main__":
    main()
