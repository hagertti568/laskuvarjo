"""Rakentaa ruuman sisustan (models/cabin.glb) ja laskee siihen valaistuksen valmiiksi.

    python build_cabin.py tail.glb c130.glb ../models [tarkkuus] [näytteet]

Vaatii Python-paketit bpy, numpy ja pillow. tail.glb ja c130.glb syntyvät skriptillä build_plane.py.
Mitat ovat pelin koordinaateissa: x oikealle, lattia y = 0, perä +Z, rampin sarana z = 5.

Jokainen osa on ruudukko (grid), jolle varataan suorakulmio valokartasta. Isot pinnat saavat valon
kuvina cabin_lamp ja cabin_day, ohuet osat (verkot, johdot, putket) pisteiden väreinä:
R = lamput, G = rampilta tuleva päivänvalo.
"""
import math
import sys

import bpy
import numpy as np
from mathutils import Matrix, Vector
from PIL import Image

TAIL, PLANE, OUT = sys.argv[1:4]
SIZE = int(sys.argv[4]) if len(sys.argv) > 4 else 2048
SAMPLES = int(sys.argv[5]) if len(sys.argv) > 5 else 128
FRONT, BACK = -9.1, 5.0
SEATS = (-5.1, 3.4)          # istuinrivin alku ja loppu
RIBS = np.arange(-8.7, 4.7, 0.825)
TRUSSES = [-7.0, -4.8, -2.6, -0.4, 1.8, 4.0]
SQRT_MAX = 2.0               # valokartan suurin arvo, tallennetaan neliöjuurena
rng = np.random.default_rng(4)

# Nimi: väri (sRGB 0-255), karheus, metallisuus
MATERIALS = {
    "Vinyl": ((190, 198, 194), 0.62, 0.0),
    "Quilt": ((180, 188, 184), 0.80, 0.0),
    "Frame": ((172, 180, 170), 0.50, 0.15),
    "Floor": ((128, 128, 127), 0.45, 0.6),
    "Net": ((170, 26, 34), 0.80, 0.0),
    "Seat": ((158, 24, 32), 0.88, 0.0),
    "Tube": ((208, 210, 206), 0.38, 0.4),
    "Belt": ((168, 166, 154), 0.85, 0.0),
    "Duct": ((172, 168, 154), 0.85, 0.0),
    "Steel": ((150, 150, 146), 0.38, 0.75),
    "Dark": ((44, 45, 44), 0.60, 0.1),
    "Wire": ((32, 32, 34), 0.55, 0.0),
    "Tan": ((150, 136, 108), 0.85, 0.0),
    "Canvas": ((82, 88, 60), 0.92, 0.0),
    "Green": ((78, 88, 62), 0.60, 0.1),
    "Wood": ((150, 122, 84), 0.85, 0.0),
    "Red": ((168, 30, 24), 0.45, 0.0),
    "Yellow": ((206, 168, 30), 0.60, 0.0),
    "White": ((214, 214, 208), 0.70, 0.0),
    "Lamp": ((240, 236, 224), 0.40, 0.0),
    "GlowRed": ((255, 40, 20), 0.5, 0.0),
    "GlowGreen": ((60, 255, 110), 0.5, 0.0),
}

V = lambda *a: np.array(a, float)
unit = lambda v: v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-9)
charts = []                  # (pisteet r x c x 3, materiaali, valokarttaan?, umpinainen kehä?)


def grid(p, mat, lit=True, out=None, ring=False):
    """Lisää ruudukon. out = suunta tai piste-funktio, johon etupuolen pitää osoittaa."""
    p = np.asarray(p, float)
    if out is not None:
        n = np.cross(p[1:, :-1] - p[:-1, :-1], p[:-1, 1:] - p[:-1, :-1])
        o = out(p[:-1, :-1]) if callable(out) else np.asarray(out, float)
        if (n * o).sum() < 0:
            p = p[:, ::-1]
    charts.append((p, mat, lit, ring))


# --- Perusmuodot ----------------------------------------------------------------

def sweep(path, section, mat, side=None, lit=False, caps=True):
    """Vetää poikkileikkauksen (m x 2) polkua pitkin. side = leikkauksen x-akselin likisuunta."""
    path = np.asarray(path, float)
    t = unit(np.gradient(path, axis=0))
    if side is None:
        side = V(0, 1, 0) if abs(t[:, 1]).mean() < 0.8 else V(1, 0, 0)
    a = np.broadcast_to(np.asarray(side, float), path.shape)
    a = unit(a - (a * t).sum(1, keepdims=True) * t)
    b = np.cross(t, a)
    s = np.asarray(section, float)
    s = np.broadcast_to(s, (len(path), *s.shape[-2:]))
    p = path[:, None] + s[..., :1] * a[:, None] + s[..., 1:] * b[:, None]
    mid = p.mean(1, keepdims=True)
    if caps:
        p = np.concatenate([np.repeat(mid[:1], p.shape[1], 1), p, np.repeat(mid[-1:], p.shape[1], 1)])
    p = np.concatenate([p, p[:, :1]], 1)
    k = 1 if caps else 0
    q = p[k:len(p) - k or None]
    n = np.cross(q[1:, :-1] - q[:-1, :-1], q[:-1, 1:] - q[:-1, :-1])
    if (n * (q[:-1, :-1] - mid[:-1])).sum() < 0:
        p = p[:, ::-1]
    charts.append((p, mat, lit, True))


def circle(r, n=8):
    a = np.arange(n) * 2 * math.pi / n
    return np.stack([np.cos(a), np.sin(a)], 1) * r


def rect(w, h, c=0.0):
    w, h = w / 2, h / 2
    if not c:
        return V([w, h], [-w, h], [-w, -h], [w, -h])
    return V([w, h - c], [w - c, h], [-w + c, h], [-w, h - c], [-w, -h + c], [-w + c, -h], [w - c, -h], [w, -h + c])


def line(a, b, step=0.25):
    a, b = V(*a), V(*b)
    n = max(2, int(np.linalg.norm(b - a) / step) + 1)
    return a + (b - a) * np.linspace(0, 1, n)[:, None]


def curve(points, n=6):
    """Pehmeä käyrä pisteiden kautta."""
    p = np.asarray(points, float)
    q = np.concatenate([2 * p[:1] - p[1:2], p, 2 * p[-1:] - p[-2:-1]])
    out = []
    for i in range(1, len(q) - 2):
        a, b, c, d = q[i - 1:i + 3]
        for t in np.arange(n) / n:
            out.append(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
    return np.array(out + [p[-1]])


def tube(mat, points, r, n=8, smooth=False):
    p = curve(points) if smooth else np.concatenate([line(a, b)[(1 if i else 0):] for i, (a, b) in enumerate(zip(points[:-1], points[1:]))])
    sweep(p, circle(r, n), mat)


def hang(mat, a, b, sag, r, n=6):
    t = np.linspace(0, 1, 9)[:, None]
    sweep(V(*a) + (V(*b) - V(*a)) * t - V(0, 1, 0) * sag * 4 * t * (1 - t), circle(r, n), mat)


def strap(mat, points, width, side, thick=0.004, smooth=True):
    sweep(curve(points, 4) if smooth else np.asarray(points, float), rect(width, thick), mat, side)


def turn(rot):
    x, y, z = (math.radians(a) for a in rot)
    return np.array(Matrix.Rotation(y, 3, "Y") @ Matrix.Rotation(x, 3, "X") @ Matrix.Rotation(z, 3, "Z"))


def box(mat, size, pos, rot=(0, 0, 0), bevel=None, lit=None, frame=None):
    """Viistereunainen laatikko. frame = (keskikohta, kierto), jonka suhteen pos ja rot annetaan."""
    size = V(*size)
    c = min(size) * 0.16 if bevel is None else min(bevel, min(size) * 0.45)
    c = min(c, 0.012) if bevel is None else c
    axis = int(np.argmax(size))
    u, w = [(1, 2), (2, 0), (0, 1)][axis]
    h = size[axis] / 2
    n = max(2, int(size[axis] / 0.35) + 1)
    small = rect(size[u] - 2 * c, size[w] - 2 * c, c * 0.02)
    full = rect(size[u], size[w], c)
    rows = [(-h, small * 0), (-h, small)] + [(z, full) for z in np.linspace(-h + c, h - c, n)] + [(h, small), (h, small * 0)]
    p = np.zeros((len(rows), 9, 3))
    for i, (z, s) in enumerate(rows):
        s = np.concatenate([s, s[:1]])
        p[i, :, axis], p[i, :, u], p[i, :, w] = z, s[:, 0], s[:, 1]
    p = p @ turn(rot).T + V(*pos)
    if frame:
        p = p @ turn(frame[1]).T + V(*frame[0])
    big = np.sort(size)[1] > 0.10 if lit is None else lit
    charts.append((p[:, ::-1], mat, big, True))


def lathe(mat, profile, pos, axis=(0, 1, 0), seg=16, lit=False):
    """Pyörähdyskappale. profile = [(säde, korkeus)]"""
    axis = unit(V(*axis))
    pr = np.asarray(profile, float)
    side = V(1, 0, 0) if abs(axis[0]) < 0.8 else V(0, 1, 0)
    a = unit(side - (side @ axis) * axis)
    b = np.cross(axis, a)
    k = np.linspace(0, 2 * math.pi, seg + 1)
    k[-1] = 0
    ringp = np.cos(k)[:, None] * a + np.sin(k)[:, None] * b
    p = V(*pos) + pr[:, None, :1] * ringp + pr[:, None, 1:] * axis
    # Profiili kulkee alhaalta ylös, joten ulkopinta on akselista poispäin
    n = np.cross(p[1:, :-1] - p[:-1, :-1], p[:-1, 1:] - p[:-1, :-1])
    mid = V(*pos) + pr[:-1, None, 1:] * axis
    if (n * (p[:-1, :-1] - mid)).sum() < 0:
        p = p[:, ::-1]
    charts.append((p, mat, lit, True))


def noise(p, scale, seed=0):
    """Pehmeä 3D-kohina -1..1 (summa siniaaltoja satunnaisiin suuntiin)."""
    g = np.random.default_rng(100 + seed)
    d = unit(g.normal(size=(14, 3))) * g.uniform(0.6, 1.7, (14, 1)) * 2 * math.pi / scale
    return np.sin(p @ d.T + g.uniform(0, 6.3, 14)).sum(-1) / 14 ** 0.5 / 1.6


def bag(mat, size, pos, rot=(0, 0, 0), power=0.55, wrinkle=0.012, sag=0.12, seed=0):
    """Pehmeä kassi: pyöristetty laatikko, jonka pohja pullistuu ja pinta rypistyy."""
    la, lo = np.linspace(-math.pi / 2, math.pi / 2, 15), np.linspace(0, 2 * math.pi, 25)
    lo[-1] = 0
    f = lambda v: np.sign(v) * np.abs(v) ** power
    la, lo = la[:, None], lo[None]
    p = np.stack([f(np.cos(la)) * f(np.cos(lo)), np.broadcast_to(f(np.sin(la)), (15, 25)), f(np.cos(la)) * f(np.sin(lo))], -1)
    p[..., [0, 2]] *= 1 + sag * (0.3 - p[..., 1:2])
    p *= V(*size) / 2
    p += unit(p) * (noise(p, 0.16, seed) * wrinkle)[..., None]
    q = p @ turn(rot).T + V(*pos)
    n = np.cross(q[1:, :-1] - q[:-1, :-1], q[:-1, 1:] - q[:-1, :-1])
    if (n * (q[:-1, :-1] - V(*pos))).sum() < 0:
        q = q[:, ::-1]
    charts.append((q, mat, True, True))


# --- Rungon muoto ------------------------------------------------------------------

HULL = V([0.95, 0.0], [1.37, 0.35], [1.65, 0.69], [1.79, 1.38], [1.65, 2.06], [1.26, 2.64], [0.97, 2.83], [0.68, 3.03], [0.34, 3.09], [0, 3.16])


def profile(inset, n=140):
    """Sisäpinnan poikkileikkaus vasemmalta lattiasta katon yli oikealle, siirrettynä sisäänpäin."""
    p = HULL
    for _ in range(3):           # kulmien pyöristys
        q = np.empty((2 * len(p), 2))
        q[0], q[-1] = p[0], p[-1]
        q[1:-1:2], q[2::2] = p[:-1] * 0.75 + p[1:] * 0.25, p[:-1] * 0.25 + p[1:] * 0.75
        p = q
    p = np.concatenate([p, p[-2::-1] * [-1, 1]])[::-1]
    d = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(p, axis=0), axis=1))])
    s = np.linspace(0, d[-1], n)
    p = np.stack([np.interp(s, d, p[:, 0]), np.interp(s, d, p[:, 1])], 1)
    t = unit(np.gradient(p, axis=0))
    normal = np.stack([t[:, 1], -t[:, 0]], 1)
    return p + normal * inset, normal


def narrow(z):
    """Runko kapenee ohjaamoa kohti."""
    return 1 - 0.13 * np.clip((-7.6 - z) / 1.5, 0, 1)


SIDE = profile(0.045, 400)[0]


def wall_x(y, inset=0.0):
    right = SIDE[len(SIDE) // 2:]
    k = np.argsort(right[:, 1])
    return np.interp(y, right[k, 1], right[k, 0]) - inset


# --- Seinät ja katto ---------------------------------------------------------------

def liner():
    """Vuorimatot kaarien välissä: alhaalla tikattua mattoa, ylhäällä ryppyistä vinyyliä."""
    base, normal = profile(0.035, 170)
    edges = np.concatenate([[FRONT], RIBS, [BACK]])
    for i, (z0, z1) in enumerate(zip(edges[:-1], edges[1:])):
        m = max(3, int((z1 - z0) / 0.055) + 1)
        z = np.linspace(z0, z1, m)
        t = np.linspace(0, 1, m)
        p = np.zeros((m, len(base), 3))
        p[..., 0], p[..., 1], p[..., 2] = base[:, 0] * narrow(z)[:, None], base[:, 1], z[:, None]
        puff = (4 * t * (1 - t))[:, None] ** 0.6
        up = np.clip((base[:, 1] - 1.5) / 0.3, 0, 1)
        # Poimut kulkevat seinää pitkin alaspäin ja matto roikkuu katossa hieman
        fold = noise(p * [1.0, 0.45, 2.2], 0.42, i) + 0.6 * noise(p * [2.0, 1.0, 3.0], 0.30, 50 + i)
        depth = puff * (0.012 + 0.012 * up) + fold * puff * (0.006 + 0.017 * up)
        depth = np.clip(depth, -0.014, 0.055)
        p[..., 0] += normal[:, 0] * depth
        p[..., 1] += normal[:, 1] * depth
        center = lambda q: V(0, 1.5, 0) * [1, 1, 0] - q * [1, 1, 0]
        cut = np.searchsorted(-np.abs(base[:, 0]) * 0 + np.arange(len(base)), [0])[0]
        low = base[:, 1] < 1.62
        a = int(np.argmin(low))
        b = len(base) - a
        for lo, hi, mat in [(0, a + 1, "Quilt"), (a, b, "Vinyl"), (b - 1, len(base), "Quilt")]:
            grid(p[:, cut + lo:hi], mat, True, center)
    # Kiinnityslista maton saumassa
    for s in (-1, 1):
        x = wall_x(1.62, 0.030)
        sweep(line((s * x, 1.62, max(FRONT, -7.6)), (s * x, 1.62, BACK - 0.05), 0.4), rect(0.05, 0.012), "Frame", (0, 1, 0))


def ribs():
    base, normal = profile(0.030, 70)
    keep = base[:, 1] > 0.03
    base, normal = base[keep], normal[keep]
    for z in RIBS:
        x = base[:, 0] * narrow(z)
        path = np.stack([x, base[:, 1], np.full(len(x), z)], 1)
        inward = np.stack([normal[:, 0], normal[:, 1], np.zeros(len(x))], 1)
        for offset, sec in [(0.024, rect(0.055, 0.010)), (0.052, rect(0.007, 0.062))]:
            sweep(path + inward * offset, sec, "Frame", inward, True)
        # Niittirivi ja vahvikelevyt kaaren juuressa
        for s in (-1, 1):
            if z > -8:
                box("Frame", (0.016, 0.22, 0.15), (s * (wall_x(2.2) - 0.045), 2.2, z), (0, 0, s * 26), 0.003)
                for d in (-0.05, 0.05):
                    for y in (2.13, 2.27):
                        lathe("Steel", [(0.010, 0), (0.008, 0.006), (0, 0.007)], (s * (wall_x(y) - 0.055), y, z + d), (-s, -0.4, 0), 6)


def ceiling():
    for k, z in enumerate(TRUSSES):
        g = narrow(z)
        low, high = 2.60, 2.93
        for y, half in [(low, 1.21 * g), (high, 0.74 * g)]:
            for d in (-0.030, 0.030):
                sweep(line((-half, y, z + d), (half, y, z + d), 0.2), rect(0.075, 0.008, 0.002), "Frame", (0, 1, 0), True)
            box("Frame", (2 * half, 0.010, 0.07), (0, y - 0.035, z), bevel=0.002, lit=True)
        knots = np.linspace(-0.98, 0.98, 7) * g
        for i in range(6):
            a, b = (low, high) if i % 2 == 0 else (high, low)
            x0, x1 = knots[i], knots[i + 1]
            x0, x1 = (np.clip(v, -0.70, 0.70) if y == high else v for v, y in ((x0, a), (x1, b)))
            sweep(line((x0, a, z), (x1, b, z), 0.2), rect(0.045, 0.030, 0.004), "Frame", (0, 0, 1), True)
        for i, x in enumerate(knots):
            y = low if i % 2 == 0 else high
            x = np.clip(x, -0.70, 0.70) if y == high else x
            d = 1 if y == low else -1
            for dz in (-0.037, 0.037):
                p = V([x - 0.13, y, z + dz], [x + 0.13, y, z + dz], [x - 0.05, y + d * 0.12, z + dz], [x + 0.05, y + d * 0.12, z + dz])
                grid(p.reshape(2, 2, 3), "Frame", True, (0, 0, dz))
    # Keskipalkki, kotelot ja lamput
    for x in (-0.085, 0.085):
        sweep(line((x, 2.84, -8.7), (x, 2.84, 4.6), 0.3), rect(0.13, 0.012, 0.003), "Frame", (0, 1, 0), True)
    box("Frame", (0.20, 0.012, 13.3), (0, 2.775, -2.05), bevel=0.003, lit=True)
    for i, z in enumerate(np.arange(-8.0, 4.5, 1.1)):
        box("Dark", (0.05, 0.02, 0.10), (0, 2.763, z + 0.45), lit=False)
    for z in np.array(TRUSSES[:-1]) + 1.1:
        box("Steel", (0.20, 0.07, 0.62), (0, 2.725, z), bevel=0.012)
        box("Lamp", (0.145, 0.012, 0.54), (0, 2.687, z), bevel=0.004, lit=False)
        for d in (-0.2, 0.0, 0.2):
            tube("Steel", [(-0.09, 2.68, z + d), (0.09, 2.68, z + d)], 0.004, 5)
    # Lämmityskanavat kangaskääreissä
    for s in (-1, 1):
        n = 150
        z = np.linspace(-8.9, 4.7, n)
        path = np.stack([np.full(n, s * 0.50) + 0.012 * np.sin(z * 2.1), 2.775 + 0.012 * np.sin(z * 2.86 + s), z], 1)
        a = np.arange(16) * 2 * math.pi / 16
        ringp = np.stack([np.cos(a), np.sin(a)], 1)
        p3 = path[:, None] + 0.10 * np.stack([ringp[None, :, 0].repeat(n, 0), ringp[None, :, 1].repeat(n, 0), np.zeros((n, 16))], -1)
        pinch = np.abs(((z + 9) / 0.55) % 1 - 0.5) * 2
        r = 0.082 + 0.018 * (1 - pinch[:, None] ** 6) + 0.009 * noise(p3 * [1, 1, 1.6], 0.17, 7) + 0.006 * noise(p3, 0.07, 8)
        sweep(path, ringp[None] * r[..., None], "Duct", (0, 1, 0), True)
        for zz in np.arange(-9 + 0.55, 4.6, 0.55):
            x, y = np.interp(zz, z, path[:, 0]), np.interp(zz, z, path[:, 1])
            lathe("Tan", [(0.080, -0.012), (0.090, -0.012), (0.090, 0.012), (0.080, 0.012)], (x, y, zz), (0, 0, 1), 14)
    # Kaiuttimet
    for x, z in [(-0.40, 1.86), (0.42, -4.74)]:
        lathe("Frame", [(0.0, -0.10), (0.07, -0.10), (0.085, -0.03), (0.125, 0.035), (0.130, 0.045), (0.115, 0.045), (0.05, 0.0), (0.045, 0.02), (0.0, 0.03)], (x, 2.50, z), (0, -0.15, 1), 22, True)
        tube("Frame", [(x, 2.56, z - 0.04), (x, 2.62, z - 0.04)], 0.015)
    # Laukaisuvaijerit ja niihin kytketyt hihnat
    for s in (-1, 1):
        tube("Steel", [(s * 0.80, 2.44, -8.8), (s * 0.80, 2.44, 4.9)], 0.006, 6)
        for z in TRUSSES:
            tube("Frame", [(s * 0.80, 2.60, z), (s * 0.80, 2.43, z)], 0.010, 6)
        for i in range(6):
            z = -5.0 + i * 0.13 + (0.2 if s > 0 else 0)
            box("Steel", (0.018, 0.09, 0.03), (s * 0.80, 2.42, z), lit=False)
            strap("Yellow", [(s * 0.80, 2.38, z), (s * (0.80 + rng.uniform(-0.02, 0.03)), 2.18, z + rng.uniform(-0.03, 0.03)), (s * 0.80, 1.92 + rng.uniform(0, 0.1), z + rng.uniform(-0.05, 0.05))], 0.020, (0, 0, 1))


def pipes():
    for s in (-1, 1):
        for y, r, mat, inset in [(2.34, 0.014, "Frame", 0.10), (2.40, 0.010, "Steel", 0.10), (2.46, 0.017, "Frame", 0.105), (1.90, 0.009, "Red", 0.075), (1.86, 0.012, "Steel", 0.08)]:
            x = wall_x(y, inset)
            tube(mat, [(s * x, y, -7.6), (s * x, y, 4.9)], r, 6)
        for i, (z0, z1) in enumerate(zip(RIBS[1:-1], RIBS[2:])):
            for k in range(5):
                y = 2.53 + 0.022 * k
                x = wall_x(y, 0.075 + 0.012 * (k % 2))
                hang(["Wire", "Tan", "Wire", "White", "Wire"][k], (s * x, y, z0), (s * x, y, z1), 0.02 + 0.03 * rng.random(), 0.007 if k % 2 else 0.010, 5)
            box("Dark", (0.05, 0.14, 0.022), (s * wall_x(2.57, 0.075), 2.57, z0), (0, 0, s * 35), lit=False)
            for y in (1.88, 2.40):
                box("Steel", (0.05, 0.11, 0.022), (s * wall_x(y, 0.07), y, z0), (0, 0, s * 18), lit=False)


# --- Lattia -------------------------------------------------------------------------

def floor():
    x, z = np.linspace(-1.08, 1.08, 13), np.linspace(FRONT, BACK - 0.01, 60)
    g = np.stack(np.broadcast_arrays(x[None], 0.0, z[:, None]), -1)
    grid(g, "Floor", True, (0, 1, 0))
    for s in (-1, 1):
        sweep(line((s * 1.03, 0.012, FRONT), (s * 1.03, 0.012, BACK - 0.02), 0.4), rect(0.05, 0.028, 0.004), "Frame", (1, 0, 0), True)
        for i, z in enumerate(np.arange(-8.4, 4.8, 1.2)):
            for x in (s * 0.33, s * 0.86):
                lathe("Dark", [(0.052, 0.0005), (0.050, 0.003), (0.034, 0.003), (0.030, 0.001), (0, 0.001)], (x, 0, z), seg=16)
                lathe("Steel", [(0.012, 0.004), (0.016, 0.009), (0.012, 0.014), (0.007, 0.009), (0.012, 0.004)], (x + 0.012, 0.0, z), (0, 1, 0), 12)


# --- Istuimet -----------------------------------------------------------------------

def seats():
    count = 5
    edges = np.linspace(*SEATS, count + 1)
    for s in (-1, 1):
        for rail_x, rail_y, r in [(1.115, 0.445, 0.017), (1.475, 0.455, 0.015)]:
            tube("Tube", [(s * rail_x, rail_y, SEATS[0]), (s * rail_x, rail_y, SEATS[1])], r, 8)
        tube("Tube", [(s * 1.655, 1.56, SEATS[0]), (s * 1.655, 1.56, SEATS[1])], 0.014, 8)
        for z in np.arange(SEATS[0] + 0.06, SEATS[1], 0.522):
            # Taivutettu jalka: lattiasta istuimen etureunaan ja takaisin seinään
            tube("Tube", [(s * 1.045, 0.0, z), (s * 1.055, 0.20, z), (s * 1.085, 0.38, z), (s * 1.16, 0.425, z), (s * 1.30, 0.42, z), (s * 1.475, 0.44, z)], 0.0125, 7, True)
            tube("Tube", [(s * 1.065, 0.24, z), (s * 1.30, 0.42, z)], 0.008, 6)
            lathe("Steel", [(0.030, 0.001), (0.030, 0.006), (0.014, 0.012), (0.0, 0.012)], (s * 1.045, 0, z), seg=10)
        for j in range(count):
            z0, z1 = edges[j] + 0.03, edges[j + 1] - 0.03
            seat_cloth(s, z0, z1)
            seat_net(s, z0, z1, j)
            for i in range(3):
                belt(s, z0 + (i + 0.5) * (z1 - z0) / 3)


def seat_cloth(s, z0, z1):
    n = 26
    z = np.linspace(z0, z1, n)
    u = V(0.0, 0.05, 0.12, 0.2, 0.4, 0.6, 0.8, 1.0)
    x = V(1.098, 1.094, 1.115, 1.16, 1.24, 1.32, 1.40, 1.475)
    y = V(0.395, 0.445, 0.466, 0.462, 0.455, 0.455, 0.462, 0.474)
    # Kangas painuu putkien väliin ja kireät saumat erottavat paikat toisistaan
    k = (z - z0) / (z1 - z0) * 3 % 1
    dip = np.sin(np.pi * np.clip(k, 0, 1))[:, None] * np.sin(np.pi * np.clip(u, 0, 1))[None] * 0.028
    p = np.zeros((n, len(u), 3))
    p[..., 0], p[..., 1], p[..., 2] = x * s, y - dip, z[:, None]
    p[..., 1] += noise(p, 0.12, int(z0 * 10) + (5 if s > 0 else 0)) * 0.003
    grid(p, "Seat", True, (0, 1, 0))
    q = p.copy()
    q[..., 1] -= 0.006
    grid(q, "Seat", True, (0, -1, 0))


def net_point(s, z0, z1, u, v, seed):
    """Verkon piste: u pitkin riviä 0..1, v alhaalta ylös 0..1. Yläreuna on kapeampi ja roikkuu koukuista."""
    squeeze = 0.045 * v ** 1.5
    z = z0 + (z1 - z0) * (squeeze + u * (1 - 2 * squeeze))
    droop = 0.030 * v ** 3 * np.abs(np.sin(np.pi * u * 3))
    y = 0.49 + 0.94 * v - droop
    bulge = 0.035 * np.sin(np.pi * v) * (0.6 + 0.4 * np.sin(np.pi * u))
    x = 1.485 + 0.145 * v ** 0.8 + bulge
    p = np.stack(np.broadcast_arrays(x * s, y, z), -1)
    p[..., 0] += noise(p, 0.5, seed) * 0.006
    return p


def seat_net(s, z0, z1, j):
    seed = j + (20 if s > 0 else 0)
    cols, rows = 18, 11
    t = np.linspace(0, 1, 14)
    for i in range(cols + 1):
        p = net_point(s, z0, z1, np.full(14, i / cols), t, seed)
        p[:, 0] += s * 0.003 * np.cos(np.pi * (t * rows + i))
        wide = 0.030 if i in (0, cols) else 0.021
        sweep(p, rect(wide, 0.004), "Net", (0, 0, 1), caps=False)
    t = np.linspace(0, 1, 20)
    for i in range(rows + 1):
        p = net_point(s, z0, z1, t, np.full(20, i / rows), seed)
        p[:, 0] -= s * 0.003 * np.cos(np.pi * (t * cols + i))
        wide = 0.034 if i in (0, rows) else 0.021
        sweep(p, rect(wide, 0.004), "Net", (0, 1, 0), caps=False)
    for i in range(4):
        p = net_point(s, z0, z1, np.array([i / 3]), np.array([1.0]), seed)[0]
        strap("Net", [p, (s * 1.648, 1.575, p[2])], 0.024, (0, 0, 1), smooth=False)
        strap("Net", [(s * 1.670, 1.555, p[2]), (s * 1.655, 1.578, p[2]), (s * 1.638, 1.555, p[2]), (s * 1.640, 1.50, p[2])], 0.026, (0, 0, 1))
        box("Steel", (0.012, 0.036, 0.034), (s * 1.640, 1.50, p[2]), lit=False)
        q = net_point(s, z0, z1, np.array([i / 3]), np.array([0.0]), seed)[0]
        strap("Net", [q, (s * 1.475, 0.45, q[2])], 0.026, (0, 0, 1), smooth=False)


def belt(s, z):
    a, b, c = rng.uniform(-0.03, 0.03, 3)
    long = rng.uniform(0.10, 0.20)
    strap("Belt", [(s * 1.47, 0.49, z - 0.09 + a), (s * 1.38, 0.458, z - 0.06 + a), (s * 1.25, 0.447, z + b), (s * 1.12, 0.472, z + 0.03 + b), (s * 1.088, 0.44, z + 0.03 + b), (s * 1.082, 0.44 - long, z + 0.035 + c)], 0.036, (0, 0, 1))
    box("Steel", (0.012, 0.045, 0.050), (s * 1.080, 0.44 - long, z + 0.035 + c), lit=False)
    if rng.random() < 0.6:
        strap("Belt", [(s * 1.47, 0.49, z + 0.13), (s * 1.36, 0.458, z + 0.12 + c), (s * 1.24, 0.449, z + 0.16 + c), (s * 1.18, 0.460, z + 0.13)], 0.036, (0, 0, 1))
        box("Steel", (0.050, 0.010, 0.046), (s * 1.17, 0.470, z + 0.13), lit=False)


# --- Varusteet ----------------------------------------------------------------------

def bottle(mat, x, y, z, r=0.068, h=0.40):
    lathe(mat, [(0, 0), (r * 0.8, 0.004), (r, 0.03), (r, h * 0.78), (r * 0.8, h * 0.90), (r * 0.35, h * 0.97), (r * 0.35, h * 1.04), (0, h * 1.04)], (x, y, z), seg=18, lit=True)
    lathe("Steel", [(0, 0), (0.020, 0), (0.020, 0.05), (0, 0.05)], (x, y + h * 1.03, z), seg=10)
    s = 1 if x > 0 else -1
    for k in (0.22, 0.66):
        lathe("Steel", [(r + 0.001, -0.012), (r + 0.004, -0.012), (r + 0.004, 0.012), (r + 0.001, 0.012)], (x, y + h * k, z), seg=18)
        box("Steel", (0.05, 0.05, 0.10), (x + s * (r + 0.02), y + h * k, z), lit=False)
    box("Frame", (0.012, h, 0.13), (x + s * (r + 0.045), y + h * 0.45, z))


def hung_bag(s, z, size, seed, mat="Canvas"):
    y = 1.98
    x = wall_x(y, 0.09 + size[0] / 2)
    top = y - 0.16
    bag(mat, size, (s * x, top - size[1] / 2, z), (0, 0, s * -7), seed=seed)
    for d in (-1, 1):
        strap("Canvas", [(s * x, top - 0.02, z + d * size[2] * 0.30), (s * x, top + 0.06, z + d * size[2] * 0.2), (s * wall_x(y, 0.09), y, z)], 0.026, (0, 0, 1))
    strap("Belt", [(s * (x - size[0] * 0.40), top - 0.015, z), (s * (x - size[0] * 0.54), top - size[1] * 0.4, z), (s * (x - size[0] * 0.50), top - size[1] * 0.75, z)], 0.030, (0, 0, 1))
    box("Steel", (0.02, 0.05, 0.02), (s * wall_x(y, 0.085), y, z), lit=False)


def gear():
    bottle("Green", 1.47, 1.72, -3.35)
    bottle("Green", 1.47, 1.72, -3.18)
    bottle("Green", -1.47, 1.72, 2.35)
    bottle("Green", -1.47, 1.72, -4.05)
    hung_bag(-1, -2.35, (0.17, 0.30, 0.36), 1)
    hung_bag(-1, 1.45, (0.15, 0.24, 0.30), 2)
    hung_bag(1, -1.25, (0.15, 0.26, 0.32), 3)
    hung_bag(1, 1.55, (0.18, 0.32, 0.38), 4)
    hung_bag(1, 2.35, (0.14, 0.20, 0.24), 5, "Tan")
    # Happi- ja puhelinrasiat
    for s, z in [(-1, -3.2), (-1, -0.75), (-1, 3.1), (1, -4.4), (1, 0.4), (1, 3.1)]:
        x = wall_x(1.98, 0.10)
        box("Frame", (0.09, 0.20, 0.26), (s * x, 1.98, z), (0, 0, s * 14))
        for d in (-0.06, 0.06):
            lathe("Dark", [(0.036, 0), (0.036, 0.012), (0.030, 0.014), (0.028, 0.008), (0, 0.008)], (s * (x - 0.045), 2.0, z + d), (-s, -0.2, 0), 14)
        box("GlowGreen", (0.012, 0.014, 0.014), (s * (x - 0.040), 1.92, z + 0.08), lit=False)
        tube("Wire", [(s * (x - 0.02), 1.89, z - 0.05), (s * (x - 0.04), 1.78, z - 0.02), (s * (x - 0.03), 1.70, z + 0.08), (s * (x + 0.02), 1.76, z + 0.16)], 0.010, 6, True)
    # Istuimille ja lattialle jätettyjä varusteita
    bag("Canvas", (0.30, 0.38, 0.40), (-1.28, 0.66, -4.55), (0, 8, 4), 0.5, 0.016, seed=11)
    bag("Tan", (0.30, 0.34, 0.36), (1.28, 0.64, -3.0), (0, -12, -5), 0.5, 0.016, seed=12)
    bag("Canvas", (0.30, 0.22, 0.46), (1.28, 0.575, 2.15), (0, 10, 0), 0.45, 0.016, seed=13)
    for x, z, w in [(-1.28, -4.55, 0.40), (1.28, -3.0, 0.36)]:
        s = np.sign(x)
        for d in (-0.09, 0.09):
            strap("Belt", [(x - s * 0.13, 0.50, z + d), (x - s * 0.165, 0.66, z + d), (x - s * 0.10, 0.84, z + d), (x + s * 0.06, 0.84, z + d)], 0.026, (0, 0, 1))
    box("Quilt", (0.31, 0.055, 0.40), (-1.28, 0.500, 2.15), (0, 7, 0), 0.02)
    box("Canvas", (0.29, 0.050, 0.37), (-1.28, 0.552, 2.15), (0, -3, 0), 0.02)
    for z in (-4.1, -2.0, 1.0, 2.7):
        for s in (-1, 1):
            if (z > 0) == (s > 0):
                box("Green", (0.20, 0.20, 0.44), (s * 1.26, 0.215, z))
                box("Steel", (0.012, 0.03, 0.10), (s * 1.153, 0.25, z), lit=False)
            else:
                bag("Canvas", (0.20, 0.20, 0.52), (s * 1.24, 0.20, z), (0, 4, 0), 0.6, 0.012, 0, seed=int(z * 10) + 90)
    aft_wall()


def aft_wall():
    """Rampin viereiset seinät istuinten takana."""
    # Vasen: sammutin, tikkaat ja keltainen lauttapakkaus
    bottle("Red", -1.40, 0.72, 3.62, 0.075, 0.44)
    tube("Wire", [(-1.40, 1.20, 3.62), (-1.33, 1.16, 3.66), (-1.31, 0.95, 3.68), (-1.34, 0.80, 3.67)], 0.011, 6, True)
    for d in (-0.19, 0.19):
        sweep(line((-1.36, 0.02, 4.32 + d), (-1.56, 2.02, 4.32 + d), 0.2), rect(0.055, 0.022, 0.003), "Steel", (1, 0, 0), True)
        sweep(line((-1.325, 0.02, 4.32 + d), (-1.525, 2.02, 4.32 + d), 0.2), rect(0.012, 0.024), "Yellow", (1, 0, 0))
    for i in range(7):
        k = (i + 0.6) / 7
        box("Steel", (0.05, 0.022, 0.37), (-1.36 - 0.2 * k, 0.02 + 2 * k, 4.32), lit=False)
    # Oikea: ensiapulaukku, punaiset hihnat ja vihreä kuormaverkko rullan päällä
    box("Green", (0.15, 0.30, 0.38), (1.42, 1.06, 3.66), bevel=0.025)
    box("White", (0.008, 0.15, 0.048), (1.343, 1.07, 3.66), lit=False)
    box("White", (0.008, 0.048, 0.15), (1.343, 1.07, 3.66), lit=False)
    for i in range(3):
        z = 4.06 + i * 0.05
        strap("Red", [(1.52, 1.95, z), (1.47, 1.5, z + 0.02), (1.44, 1.05, z - 0.01), (1.42, 0.62 - 0.08 * i, z + 0.015)], 0.042, (0, 0, 1))
        box("Steel", (0.02, 0.07, 0.05), (1.42, 0.60 - 0.08 * i, z + 0.015), lit=False)
    box("Steel", (0.03, 0.03, 0.22), (1.53, 1.96, 4.10), lit=False)
    for y in (0.55, 0.82, 1.09, 1.36):
        lathe("White", [(0, 0), (0.12, 0), (0.12, 0.42), (0, 0.42)], (wall_x(y, 0.20), y, 4.42), (0, 0, 1), 16, True)
    for i in range(8):
        z = 4.36 + i * 0.075
        strap("Canvas", [(wall_x(y, 0.345), y, z) for y in (0.42, 0.7, 1.0, 1.3, 1.52)], 0.018, (0, 0, 1))
    for y in np.linspace(0.44, 1.5, 12):
        x = wall_x(y, 0.350)
        strap("Canvas", [(x, y, 4.34), (x - 0.01, y, 4.62), (x, y, 4.90)], 0.018, (0, 1, 0))
    bag("Yellow", (0.34, 0.20, 0.44), (-1.08, 0.11, 3.86), (0, 14, 0), 0.4, 0.008, seed=31)
    for d in (-0.10, 0.10):
        strap("Belt", [(-0.92, 0.03, 3.86 + d), (-0.905, 0.17, 3.86 + d), (-1.08, 0.222, 3.86 + d), (-1.24, 0.17, 3.86 + d)], 0.030, (0, 0, 1))


def crate(mat, size, pos, s):
    """Kenttälaatikko: kansi, vahvikkeet, salvat ja kahva."""
    w, h, d = size
    x, y, z = pos
    box(mat, (w, h * 0.70, d), (x, y - h * 0.15, z), bevel=0.012)
    box(mat, (w + 0.012, h * 0.27, d + 0.012), (x, y + h * 0.36, z), bevel=0.014)
    face = x - s * (w / 2 + 0.006)
    for k in (-0.38, 0.0, 0.38):
        box(mat if mat != "Wood" else "Wood", (0.018, h * 0.62, 0.045), (face, y - h * 0.16, z + k * d), bevel=0.005, lit=True)
    for k in (-0.22, 0.22):
        box("Steel", (0.022, 0.075, 0.05), (face, y + h * 0.20, z + k * d), lit=False)
    tube("Steel", [(face, y - h * 0.05, z - 0.07), (face - s * 0.02, y - h * 0.12, z - 0.06), (face - s * 0.02, y - h * 0.12, z + 0.06), (face, y - h * 0.05, z + 0.07)], 0.006, 6)


def cargo():
    """Lavoitettu kuorma ruuman etuosassa molemmin puolin käytävää."""
    for s in (-1, 1):
        for bay, (z0, z1) in enumerate([(-8.75, -7.18), (-6.90, -5.50)]):
            mid, long = (z0 + z1) / 2, z1 - z0
            for k in range(5):
                box("Wood", (0.095, 0.022, long), (s * (0.645 + 0.112 * k), 0.118, mid))
            for k in range(3):
                box("Wood", (0.55, 0.085, 0.09), (s * 0.87, 0.052, z0 + 0.06 + (long - 0.12) * k / 2))
            top = 1.10
            if bay == int(s > 0):
                crate("Green", (0.52, 0.32, long * 0.96), (s * 0.87, 0.295, mid), s)
                crate("Green", (0.56, 0.32, long * 0.47), (s * 0.90, 0.625, mid - long * 0.245), s)
                crate("Green", (0.56, 0.32, long * 0.47), (s * 0.90, 0.625, mid + long * 0.245), s)
                crate("Wood", (0.56, 0.28, long * 0.62), (s * 0.90, 0.935, mid - long * 0.12), s)
                bag("Canvas", (0.44, 0.24, 0.36), (s * 0.92, 0.90, mid + long * 0.34), (0, 20, 0), 0.5, seed=int(z0 * 10) + 200)
            else:
                for z in (z0 + long * 0.25, z0 + long * 0.75):
                    h = 0.86
                    r = 0.265
                    prof = [(0, 0), (r, 0), (r + 0.006, 0.01), (r, 0.03)]
                    for q in (0.33, 0.66):
                        prof += [(r, h * q - 0.02), (r + 0.009, h * q), (r, h * q + 0.02)]
                    prof += [(r, h - 0.03), (r + 0.006, h - 0.01), (r - 0.01, h), (r - 0.015, h - 0.012), (0, h - 0.012)]
                    lathe("Green" if z < mid else "Frame", prof, (s * 0.87, 0.13, z), seg=28, lit=True)
                    lathe("Steel", [(0.03, 0), (0.03, 0.018), (0, 0.018)], (s * 0.76, 0.978, z), seg=10)
                top = 1.0
            # Kiristyshihnat ja verkko
            inner, outer = s * 0.585, s * 1.19
            for z in (mid - long * 0.30, mid + long * 0.30):
                strap("Tan", [(s * 0.56, 0.01, z), (inner, 0.30, z), (inner, top - 0.03, z)], 0.048, (0, 0, 1), smooth=False)
                strap("Tan", [(inner, top - 0.03, z), (s * 0.63, top + 0.03, z), (s * 0.90, top + 0.025, z), (outer, top - 0.02, z)], 0.048, (0, 0, 1))
                box("Steel", (0.035, 0.15, 0.062), (s * 0.565, 0.52, z), lit=False)
                box("Red", (0.022, 0.12, 0.040), (s * 0.545, 0.58, z), (0, 0, s * 12), lit=False)
            n = int(long / 0.15)
            for i in range(n + 1):
                z = z0 + 0.02 + (long - 0.04) * i / n
                strap("Canvas", [(inner - s * 0.004, 0.14, z), (inner - s * 0.010, 0.55, z), (inner - s * 0.004, top, z), (s * 0.66, top + 0.035, z), (s * 0.95, top + 0.03, z), (outer, top, z)], 0.017, (0, 0, 1))
            for i in range(8):
                y = 0.14 + (top - 0.14) * i / 7
                strap("Canvas", [(inner - s * 0.008, y, z0 + 0.02), (inner - s * 0.012, y - 0.012, mid), (inner - s * 0.008, y, z1 - 0.02)], 0.017, (0, 1, 0))


def bulkhead():
    z = FRONT + 0.04
    for x0, x1 in [(-1.6, -0.44), (0.44, 1.6)]:
        for y0, y1 in [(0.0, 1.05), (1.06, 2.05)]:
            x = np.linspace(x0, x1, 8)
            y = np.linspace(y0, y1, 8)
            edge = np.array([wall_x(q) for q in y]) * narrow(z)
            xx = np.clip(x[None], -edge[:, None], edge[:, None])
            grid(np.stack(np.broadcast_arrays(xx, y[:, None], z), -1), "Frame", True, (0, 0, 1))
    y = np.linspace(2.05, 3.1, 14)
    edge = np.array([wall_x(q) for q in y]) * narrow(z)
    grid(np.stack(np.broadcast_arrays(np.linspace(-1, 1, 12)[None] * edge[:, None], y[:, None], z), -1), "Vinyl", True, (0, 0, 1))
    # Taustalevy, joka peittää levyjen raot
    y = np.linspace(0.0, 3.1, 24)
    edge = np.array([wall_x(q) for q in y]) * narrow(z)
    grid(np.stack(np.broadcast_arrays(np.linspace(-1, 1, 12)[None] * edge[:, None], y[:, None], z - 0.02), -1), "Dark", True, (0, 0, 1))
    # Ohjaamon ovi
    box("Frame", (0.76, 1.90, 0.05), (0, 1.0, z + 0.01), bevel=0.02)
    for x in (-0.42, 0.42):
        box("Frame", (0.07, 2.05, 0.10), (x, 1.02, z + 0.02))
    box("Frame", (0.91, 0.07, 0.10), (0, 2.03, z + 0.02))
    box("Dark", (0.26, 0.20, 0.02), (0, 1.60, z + 0.035), bevel=0.006)
    box("Steel", (0.14, 0.022, 0.03), (0.27, 1.02, z + 0.06), lit=False)
    for x in (-0.31, 0.31):
        box("Yellow", (0.02, 1.78, 0.012), (x, 1.0, z + 0.036), lit=False)
    # Tikkaat ohjaamoon ja sähkökaapit
    for x in (-0.94, -0.60):
        tube("Tube", [(x, 0.02, z + 0.10), (x, 2.45, z + 0.10)], 0.017, 8)
    for y in np.arange(0.28, 2.4, 0.28):
        tube("Tube", [(-0.94, y, z + 0.10), (-0.60, y, z + 0.10)], 0.012, 7)
    box("Dark", (0.62, 0.80, 0.16), (0.86, 1.62, z + 0.08), bevel=0.012)
    for i in range(4):
        y = 1.34 + i * 0.19
        box("Frame", (0.55, 0.165, 0.02), (0.86, y, z + 0.17), bevel=0.004, lit=True)
        for k in range(6):
            lathe("Dark", [(0.012, 0), (0.010, 0.014), (0, 0.014)], (0.66 + 0.055 * k, y + 0.03, z + 0.18), (0, 0, 1), 8)
        box(["GlowGreen", "GlowRed"][i % 2], (0.018, 0.018, 0.010), (1.06, y - 0.03, z + 0.182), lit=False)
        box("White", (0.20, 0.018, 0.006), (0.78, y - 0.045, z + 0.182), lit=False)
    bottle("Yellow", 0.60, 0.25, z + 0.14, 0.07, 0.42)


# --- Kokoaminen ja valaistuksen laskenta ------------------------------------------------

def tail_faces():
    """Ruuman takaosan sisäpinta C-130-mallista."""
    bpy.ops.import_scene.gltf(filepath=TAIL)
    o = bpy.context.selected_objects[0]
    m = o.data
    m.transform(o.matrix_world)
    v = np.array([v.co for v in m.vertices])
    v = np.stack([v[:, 0], v[:, 2], BACK - v[:, 1]], 1)       # Blender -> peli, sarana kohtaan z = 5
    m.calc_loop_triangles()
    t = np.array([t.vertices for t in m.loop_triangles])
    bpy.data.objects.remove(o)
    # Isot kolmiot pilkotaan, jotta valo vaihtuu pehmeästi
    for _ in range(4):
        e = np.linalg.norm(v[t] - v[np.roll(t, -1, 1)], axis=2)
        big = e.max(1) > 0.35
        if not big.any():
            break
        keep, t = t[~big], t[big]
        k = e[big].argmax(1)
        r = np.arange(len(t))
        a, b, c = t[r, k], t[r, (k + 1) % 3], t[r, (k + 2) % 3]
        mid = np.arange(len(v), len(v) + len(t))
        v = np.concatenate([v, (v[a] + v[b]) / 2])
        t = np.concatenate([keep, np.stack([a, mid, c], 1), np.stack([mid, b, c], 1)])
    return v, t


def pack(sizes, side, pad):
    """Hyllypakkaus: palauttaa paikat ja tiheyden, jolla kaikki suorakulmiot mahtuvat."""
    order = np.argsort(-sizes[:, 1])

    def place(density):
        px = np.ceil(np.maximum(sizes * density, 2)) + 2 * pad
        pos = np.zeros((len(sizes), 2))
        x = y = shelf = 0
        for i in order:
            w, h = px[i]
            if w > side:
                return None
            if x + w > side:
                x, y, shelf = 0, y + shelf, 0
            if y + h > side:
                return None
            pos[i] = x + pad, y + pad
            x, shelf = x + w, max(shelf, h)
        return pos

    lo, hi = 1.0, 1000.0
    for _ in range(24):
        mid = (lo + hi) / 2
        lo, hi = (mid, hi) if place(mid) is not None else (lo, mid)
    print("valokartta: %.0f pikseliä/m" % lo)
    return place(lo), lo


def mesh(name, items, mats, uv_of=None):
    verts, faces, slots, uvs, base = [], [], [], [], 0
    for index, (p, mat, _, ring) in items:
        r, c = p.shape[:2]
        n = c - 1 if ring else c
        idx = base + np.arange(r)[:, None] * n + (np.arange(c) % n if ring else np.arange(c))[None]
        q = np.stack([idx[:-1, :-1], idx[1:, :-1], idx[1:, 1:], idx[:-1, 1:]], -1).reshape(-1, 4)
        verts.append(p[:, :n].reshape(-1, 3))
        faces.append(q)
        slots.append(np.full(len(q), mats[mat]))
        if uv_of:
            uv = uv_of(index)
            uvs.append(np.stack([uv[:-1, :-1], uv[1:, :-1], uv[1:, 1:], uv[:-1, 1:]], -2).reshape(-1, 2))
        base += r * n
    v, f = np.concatenate(verts), np.concatenate(faces)
    me = bpy.data.meshes.new(name)
    me.from_pydata((v @ np.array([[1, 0, 0], [0, 0, 1], [0, -1, 0]])).tolist(), [], f.tolist())
    for m in MATERIALS:
        me.materials.append(bpy.data.materials[m])
    me.polygons.foreach_set("material_index", np.concatenate(slots).astype(np.int32))
    if uv_of:
        me.uv_layers.new(name="UVMap").data.foreach_set("uv", np.concatenate(uvs).reshape(-1).astype(np.float32))
    me.shade_smooth()
    me.set_sharp_from_angle(angle=math.radians(38))
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    return o


def chart_uv(p):
    """Ruudukon mitat metreinä: rivit ja sarakkeet keskimääräisen pituuden mukaan."""
    v = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(p, axis=0), axis=2).mean(1))])
    u = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(p, axis=1), axis=2).mean(0))])
    return u, v


def to_linear(c):
    c = np.array(c) / 255
    return np.where(c < 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def area_light(name, pos, down, size, power):
    l = bpy.data.lights.new(name, "AREA")
    l.shape, l.size, l.size_y, l.energy = "RECTANGLE", *size, power
    o = bpy.data.objects.new(name, l)
    x, y, z = pos
    o.location = (x, -z, y)
    dx, dy, dz = down
    o.rotation_euler = Vector((dx, -dz, dy)).to_track_quat("-Z", "Y").to_euler()
    bpy.context.scene.collection.objects.link(o)
    return o


def bake(objects, lights, image):
    scene = bpy.context.scene
    big, small = objects
    for g in lights:
        for o in lights[g]:
            o.hide_render = True
    out = {}
    for g in lights:
        for o in lights[g]:
            o.hide_render = False
        bpy.context.view_layer.objects.active = big
        for o in bpy.context.selected_objects:
            o.select_set(False)
        big.select_set(True)
        scene.cycles.samples = SAMPLES
        bpy.ops.object.bake(type="DIFFUSE", pass_filter={"DIRECT", "INDIRECT"}, margin=4, target="IMAGE_TEXTURES")
        px = np.empty(SIZE * SIZE * 4, np.float32)
        image.pixels.foreach_get(px)
        big.select_set(False)
        small.select_set(True)
        bpy.context.view_layer.objects.active = small
        scene.cycles.samples = SAMPLES * 6
        bpy.ops.object.bake(type="DIFFUSE", pass_filter={"DIRECT", "INDIRECT"}, target="VERTEX_COLORS")
        col = np.empty(len(small.data.vertices) * 4, np.float32)
        small.data.color_attributes[0].data.foreach_get("color", col)
        out[g] = px.reshape(SIZE, SIZE, 4)[::-1, :, :3], col.reshape(-1, 4)[:, :3]
        for o in lights[g]:
            o.hide_render = True
        print(g, "laskettu", float(out[g][0].mean()), float(out[g][0].max()))
    return out


def build(parts, lamps, day, tail=None, plane=None, name="cabin"):
    """Rakentaa osat, laskee valot ja tallentaa mallin. lamps ja day ovat funktioita, jotka lisäävät valot."""
    for part in parts:
        n = len(charts)
        part()
        print(part.__name__, sum((c[0].shape[0] - 1) * (c[0].shape[1] - 1) * 2 for c in charts[n:]), "kolmiota")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = SAMPLES
    scene.cycles.max_bounces = scene.cycles.diffuse_bounces = 6
    scene.cycles.use_denoising = False
    v, t = tail() if tail else (np.zeros((3, 3)), np.zeros((0, 3), int))
    image = bpy.data.images.new("valo", SIZE, SIZE, float_buffer=True)
    for id, (color, rough, metal) in MATERIALS.items():
        m = bpy.data.materials.new(id)
        m.use_nodes = True
        b = m.node_tree.nodes["Principled BSDF"]
        b.inputs["Base Color"].default_value = (*to_linear(color), 1)
        b.inputs["Roughness"].default_value = 1.0
        node = m.node_tree.nodes.new("ShaderNodeTexImage")
        node.image = image
        m.node_tree.nodes.active = node
    mats = {m: i for i, m in enumerate(MATERIALS)}
    big = [(i, c) for i, c in enumerate(charts) if c[2]]
    small = [(i, c) for i, c in enumerate(charts) if not c[2]]
    flat = {i: chart_uv(c[0]) for i, c in big}
    where, density = pack(np.array([[flat[i][0][-1], flat[i][1][-1]] for i, _ in big]), SIZE, 2)
    slot = {i: where[k] for k, (i, _) in enumerate(big)}

    def uv_of(i):
        u, w = flat[i]
        u, w = (np.maximum(q[-1] * density, 2) * q / q[-1] for q in (u, w))
        return np.stack(np.broadcast_arrays((slot[i][0] + u[None]) / SIZE, 1 - (slot[i][1] + w[:, None]) / SIZE), -1)

    a = mesh("Pinnat", big, mats, uv_of)
    b = mesh("Osat", small, mats)
    # Takaosan sisäpinta mukaan pieniin osiin
    me = bpy.data.meshes.new("Tail")
    me.from_pydata(np.stack([v[:, 0], -v[:, 2], v[:, 1]], 1).tolist(), [], t.tolist())
    for m in MATERIALS:
        me.materials.append(bpy.data.materials[m])
    me.polygons.foreach_set("material_index", np.full(len(t), mats["Vinyl"], np.int32))
    me.shade_smooth()
    me.set_sharp_from_angle(angle=math.radians(38))
    tail = bpy.data.objects.new("Tail", me)
    scene.collection.objects.link(tail)
    for o in bpy.context.selected_objects:
        o.select_set(False)
    b.select_set(True)
    tail.select_set(True)
    bpy.context.view_layer.objects.active = b
    bpy.ops.object.join()
    b.data.color_attributes.new("Color", "FLOAT_COLOR", "POINT")
    # Runko estää valon muualta kuin rampilta
    before = set(bpy.data.objects)
    if plane:
        bpy.ops.import_scene.gltf(filepath=plane)
    extra = set(bpy.data.objects) - before
    for o in extra:
        if o.parent is None:
            o.location.y -= BACK
        o.hide_render = not o.name.startswith("Airframe")
    lamps, day = lamps(), day()
    res = bake((a, b), {"lamp": lamps, "day": day}, image)
    for g, (px, _) in res.items():
        # Kohinan tasoitus: 3 x 3 pikselin painotettu keskiarvo
        for axis in (0, 1):
            px = np.roll(px, 1, axis) * 0.25 + px * 0.5 + np.roll(px, -1, axis) * 0.25
        enc = np.sqrt(np.clip(px / SQRT_MAX, 0, 1))
        Image.fromarray((enc * 255 + 0.5).astype(np.uint8)).save(f"{OUT}/{name}_{g}.webp", quality=92, method=6)
    grey = {g: np.sqrt(np.clip(c @ [0.3, 0.6, 0.1] / SQRT_MAX, 0, 1)) for g, (_, c) in res.items()}
    col = np.stack([grey["lamp"], grey["day"], np.zeros_like(grey["day"]), np.ones_like(grey["day"])], 1).astype(np.float32)
    b.data.color_attributes[0].data.foreach_set("color", col.reshape(-1))
    for o in list(extra) + lamps + day:
        bpy.data.objects.remove(o)
    for id, (_, rough, metal) in MATERIALS.items():
        n = bpy.data.materials[id].node_tree
        n.nodes["Principled BSDF"].inputs["Roughness"].default_value = rough
        n.nodes["Principled BSDF"].inputs["Metallic"].default_value = metal
        n.nodes.remove(n.nodes.active)
    print("kolmioita", sum(len(p.vertices) - 2 for o in (a, b) for p in o.data.polygons))
    bpy.ops.export_scene.gltf(filepath=f"{OUT}/{name}.glb", export_format="GLB", export_animations=False, export_yup=True,
                              export_vertex_color="ACTIVE", export_all_vertex_colors=False)


def plane_lamps():
    lamps = [area_light("Lamp%d" % i, (0, 2.67, z + 1.1), (0, -1, 0), (0.5, 0.9), 26) for i, z in enumerate(TRUSSES[:-1])]
    # Lamppujen ohi kattoon pääsevä valo
    return lamps + [area_light("Up%d" % i, (0, 2.30, z + 1.1), (0, 1, 0), (1.2, 1.4), 9) for i, z in enumerate(TRUSSES[:-1])]


if __name__ == "__main__":
    build((liner, ribs, ceiling, pipes, floor, seats, gear, cargo, bulkhead), plane_lamps,
          lambda: [area_light("Day", (0, 1.55, 9.4), (0, -0.10, -1), (2.5, 2.7), 420)], tail_faces, PLANE)
