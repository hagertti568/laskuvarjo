"""Rakentaa helikopterin, sen ruuman, pelastusveneen ja partiolaivan.

    python build_vehicles.py ../models [tarkkuus] [näytteet] [osa]

osa = "ulko" (heli.glb), "ruuma" (heli_cabin.glb ja valokartat), "meri" (boat.glb, ship.glb) tai "kaikki".
Mallit on tehty kokonaan tällä skriptillä. Mitat ovat pelin koordinaateissa kuten tiedostossa build_cabin.py.
"""
import math
import os
import sys

OUT = sys.argv[1]
SIZE = sys.argv[2] if len(sys.argv) > 2 else "1024"
SAMPLES = sys.argv[3] if len(sys.argv) > 3 else "64"
PART = sys.argv[4] if len(sys.argv) > 4 else "kaikki"
sys.argv = [sys.argv[0], "", "", OUT, SIZE, SAMPLES]
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import bpy
import numpy as np

import build_cabin as c
from build_cabin import V, bag, bottle, box, circle, grid, hang, hung_bag, lathe, line, rect, strap, sweep, tube

FRONT, BACK, TAIL_END = -5.2, 5.0, 8.3
SLOPE = 0.72                # rungon alareuna nousee rampin kohdalla
FRAMES = np.arange(-4.75, 4.9, 0.8)
WINDOWS = [-4.35, -2.75, -1.15, 0.45, 2.05, 3.65]
c.MATERIALS.update({
    "Window": ((200, 220, 240), 0.1, 0.0),
    "Hull": ((74, 80, 62), 0.7, 0.1),
    "HullDark": ((38, 40, 36), 0.7, 0.1),
    "Glass": ((14, 18, 20), 0.06, 0.5),
    "Rotor": ((34, 35, 34), 0.6, 0.1),
    "Tip": ((190, 150, 24), 0.6, 0.0),
    "Tire": ((22, 22, 22), 0.9, 0.0),
    "Rubber": ((46, 48, 48), 0.75, 0.0),
    "Orange": ((226, 84, 20), 0.6, 0.0),
    "Grey": ((128, 136, 142), 0.6, 0.1),
    "Deck": ((78, 84, 86), 0.85, 0.0),
    "Bottom": ((96, 34, 28), 0.7, 0.0),
})


# --- Helikopterin ulkopinta ---------------------------------------------------------

# z, puolileveys, alareuna, yläreuna
BODY = V([-10.45, 0.12, 0.62, 0.78], [-10.35, 0.55, 0.28, 1.12], [-10.05, 0.98, 0.02, 1.52], [-9.5, 1.38, -0.18, 1.98], [-8.8, 1.66, -0.30, 2.38],
         [-8.0, 1.82, -0.35, 2.60], [-7.0, 1.88, -0.36, 2.64], [5.0, 1.88, -0.36, 2.64], [6.6, 1.86, -0.36, 2.64], [TAIL_END, 1.74, -0.36, 2.60])


def body(z, a, off=0.0):
    """Rungon pinta: kulma a asteina, 0 = oikea kylki, 90 = katto."""
    z, a = np.broadcast_arrays(np.asarray(z, float), np.radians(np.asarray(a, float)))
    w, lo, hi = (np.interp(z, BODY[:, 0], BODY[:, i]) for i in (1, 2, 3))
    f = lambda v: np.sign(v) * np.abs(v) ** 0.60
    x = (w + off) * f(np.cos(a))
    y = (lo + hi) / 2 + ((hi - lo) / 2 + off) * f(np.sin(a))
    return np.stack([x, y, z], -1)


def patch(mat, z0, z1, a0, a1, off=0.012, slant=0.0):
    """Ikkuna tai luukku rungon pinnalla. slant siirtää yläreunaa taaksepäin."""
    z, a = np.linspace(z0, z1, 9), np.linspace(a0, a1, 9)
    k = np.linspace(0, 1, 9)
    p = body(z[:, None] + slant * k[None], a[None], off)
    grid(p, mat, False, lambda q: q - V(0, 1.1, 0) - q * [0, 0, 1])


def clip_line(z):
    return -0.36 + np.maximum(z - BACK, 0) * SLOPE


def smooth_stations():
    return np.concatenate([np.linspace(-10.45, -7.0, 24), np.linspace(-6.4, BACK, 20)])


def fairing(mat, levels, n=28, p=0.75):
    """Pystysuora kotelo: tasot (y, keskikohta z, puolipituus, puolileveys)."""
    a = np.linspace(0, 2 * math.pi, n + 1)
    a[-1] = 0
    f = lambda v: np.sign(v) * np.abs(v) ** p
    rows = [np.stack([w * f(np.cos(a)), np.full(n + 1, y), zc + l * f(np.sin(a))], -1) for y, zc, l, w in levels]
    rows.append(np.repeat(rows[-1].mean(0, keepdims=True), n + 1, 0))
    q = np.array(rows)
    m = np.cross(q[1:-1, :-1] - q[:-2, :-1], q[:-2, 1:] - q[:-2, :-1])
    mid = q[:-2].mean(1, keepdims=True)
    if (m * (q[:-2, :-1] - mid)).sum() < 0:
        q = q[:, ::-1]
    c.charts.append((q, mat, False, True))


def heli_body():
    a = np.linspace(-90, 270, 73)
    z = smooth_stations()
    p = body(z[:, None], a[None])
    p[:, -1] = p[:, 0]
    grid(p, "Hull", False, lambda q: q - V(0, 1.1, 0) - q * [0, 0, 1], True)
    # Takaosa: alareuna leikattu rampin aukkoa varten
    z = np.linspace(BACK, TAIL_END, 14)
    rows, inner = [], []
    for zz in z:
        full = body(zz, np.linspace(-89, 269, 500))
        keep = full[full[:, 1] >= clip_line(zz) - 0.004]
        order = np.linspace(0, len(keep) - 1, 60)
        rows.append(np.stack([np.interp(order, np.arange(len(keep)), keep[:, i]) for i in range(3)], -1))
        inner.append(liner_arc(np.array([zz]))[0][[0, -1]])
    rows = np.array(rows)
    grid(rows, "Hull", False, lambda q: q - V(0, 1.4, 0) - q * [0, 0, 1])
    # Aukon reunat sisä- ja ulkopinnan välissä
    inner = np.array(inner)
    for k, i in ((0, 0), (1, -1)):
        side = inner[:, k] if np.sign(inner[0, k, 0]) == np.sign(rows[0, i, 0]) else inner[:, 1 - k]
        grid(np.stack([rows[:, i], side], 1), "HullDark", False, (0, -1, 0))
    last = rows[-1]
    middle = np.stack([last[:, 0] * 0.0, np.full(60, last[:, 1].mean() + 0.1), last[:, 2] + 0.10], -1)
    grid(np.stack([last, last * 0.5 + middle * 0.5 + V(0, 0, 0.03), middle]), "Hull", False, (0, 0, 1))
    # Ikkunat, luukut ja nokka
    for m in (0, 1):
        f = lambda a0, a1: (a0, a1) if m == 0 else (180 - a0, 180 - a1)
        patch("Glass", -9.92, -9.02, *f(50, 87.5), slant=0.32)
        patch("Glass", -9.55, -8.72, *f(12, 46), slant=0.22)
        patch("Glass", -8.60, -7.80, *f(6, 44), slant=0.06)
        patch("Glass", -10.0, -9.35, *f(-44, -14))
        for z in WINDOWS:
            q = body(z, f(24, 24)[0], 0.0)
            lathe("HullDark", [(0.23, -0.05), (0.23, 0.035), (0.185, 0.045), (0.18, 0.02)], q, (1 if m == 0 else -1, 0.10, 0), 20)
            lathe("Glass", [(0.185, 0.0), (0.185, 0.022), (0.0, 0.040)], q, (1 if m == 0 else -1, 0.10, 0), 20)
    patch("HullDark", -7.55, -6.55, 2, 46, 0.006)
    patch("Hull", -7.50, -6.60, 4, 44, 0.016)
    for x in (-0.5, 0.5):
        lathe("Glass", [(0.16, -0.05), (0.16, 0.02), (0.10, 0.07), (0, 0.09)], (x, -0.28, -8.6), (0, -1, -0.3), 14)


def heli_parts():
    fairing("Hull", [(2.35, -7.9, 1.75, 0.95), (2.75, -7.9, 1.60, 0.82), (3.15, -7.95, 1.25, 0.62), (3.45, -8.0, 0.85, 0.46), (3.55, -8.0, 0.55, 0.30)])
    fairing("Hull", [(2.30, 6.2, 2.45, 1.10), (2.9, 6.35, 2.20, 0.92), (3.6, 6.55, 1.85, 0.66), (4.4, 6.75, 1.55, 0.50), (5.0, 6.9, 1.30, 0.44), (5.22, 6.9, 0.9, 0.34)])
    fairing("HullDark", [(2.55, -1.2, 5.6, 0.34), (2.78, -1.2, 5.5, 0.28), (2.83, -1.2, 5.3, 0.16)], p=0.4)
    for s in (-1, 1):
        # Moottorit takapylvään sivuilla
        x, y = s * 1.38, 3.12
        lathe("Hull", [(0.30, 0.0), (0.40, 0.05), (0.46, 0.35), (0.47, 1.6), (0.40, 2.3), (0.33, 2.7)], (x, y, 4.15), (0, 0, 1), 22)
        lathe("HullDark", [(0.0, 0.25), (0.28, 0.12), (0.32, -0.02), (0.36, 0.0), (0.38, 0.06)], (x, y, 4.15), (0, 0, 1), 22)
        lathe("Rotor", [(0.31, 2.55), (0.36, 2.85), (0.33, 3.0), (0.28, 2.95), (0.0, 2.5)], (x, y, 4.15), (0, 0, 1), 22)
        box("Hull", (0.75, 0.34, 1.3), (s * 0.95, 3.02, 5.5), (0, 0, s * 8), 0.1)
        # Kylkisäiliöt
        z = V(-4.75, -4.6, -4.2, -3.6, -2.0, 2.0, 3.6, 4.3, 4.7, 4.85)
        k = V(0.02, 0.45, 0.78, 0.97, 1, 1, 0.97, 0.80, 0.45, 0.02)
        a = np.linspace(0, 2 * math.pi, 29)
        a[-1] = 0
        f = lambda v: np.sign(v) * np.abs(v) ** 0.7
        p = np.stack(np.broadcast_arrays(s * 1.82 + 0.56 * k[:, None] * f(np.cos(a))[None], 0.12 + 0.50 * k[:, None] * f(np.sin(a))[None], z[:, None]), -1)
        grid(p, "Hull", False, lambda q: q * [1, 1, 0] - V(s * 1.82, 0.12, 0), True)
        for zz, d in [(-3.55, (0, 0.17)), (3.95, (0.1,))]:
            for o in d:
                lathe("Tire", [(0.0, -0.09), (0.20, -0.10), (0.31, -0.08), (0.34, 0), (0.31, 0.08), (0.20, 0.10), (0.0, 0.09)], (s * (1.72 + o * 1.6), -0.72, zz), (1, 0, 0), 20)
            tube("Steel", [(s * 1.75, -0.70, zz), (s * 1.75, -0.05, zz - 0.15)], 0.06, 8)
    lathe("GlowRed", [(0.0, 0), (0.07, 0), (0.05, 0.09), (0, 0.11)], (0, 5.20, 8.0), seg=12)
    lathe("GlowRed", [(0.0, 0), (0.07, 0), (0.05, 0.09), (0, 0.11)], (0, -0.36, -1.0), (0, -1, 0), seg=12)
    tube("HullDark", [(0.5, 1.0, -10.2), (0.5, 1.02, -11.2)], 0.025, 7)


def rotor():
    lathe("Steel", [(0.13, -0.5), (0.13, 0.02), (0.34, 0.05), (0.36, 0.20), (0.18, 0.30), (0.0, 0.32)], (0, 0, 0), seg=18)
    for i in range(3):
        a = i * 120
        frame = ((0, 0.12, 0), (0, a, 0))
        box("Steel", (1.1, 0.14, 0.20), (0.75, 0, 0), (0, 0, 0), 0.03, frame=frame)
        r = np.linspace(1.2, 7.9, 12)
        w = 0.30
        for r0, r1, mat in [(1.2, 7.45, "Rotor"), (7.45, 7.9, "Tip")]:
            r = np.linspace(r0, r1, 10)
            drop = -0.012 * (r - 1.2) ** 1.8 * 0.5
            path = np.stack([r, 0.12 + drop, np.zeros(10)], 1)
            path = path @ c.turn((0, a, 0)).T
            sec = V([-w, 0], [-w * 0.6, 0.03], [w * 0.4, 0.045], [w, 0.0], [w * 0.4, -0.02], [-w * 0.6, -0.015])
            sweep(path, sec, mat, c.turn((0, a, 0)) @ V(0, 0, 1))


# --- Helikopterin ruuma -------------------------------------------------------------

def use_heli_hull():
    c.HULL = V([1.16, 0.0], [1.50, 0.16], [1.72, 0.55], [1.77, 1.2], [1.71, 1.75], [1.42, 2.17], [0.95, 2.38], [0.45, 2.44], [0, 2.45])
    c.FRONT, c.BACK, c.RIBS, c.SEATS = FRONT, BACK, FRAMES, (-3.9, 3.4)
    c.SIDE = c.profile(0.045, 400)[0]


def liner_arc(z, n=80, inset=0.05):
    """Sisäpinta rampin kohdalla: kaari, jonka alareuna nousee taaksepäin."""
    base, _ = c.profile(inset, 600)
    out = []
    for zz in z:
        keep = base[base[:, 1] >= (zz - BACK) * SLOPE - 0.002]
        keep = keep * [1 - 0.075 * max(0.0, (zz - BACK) / 3.3), 1]
        k = np.linspace(0, len(keep) - 1, n)
        out.append(np.stack([np.interp(k, np.arange(len(keep)), keep[:, 0]), np.interp(k, np.arange(len(keep)), keep[:, 1]), np.full(n, zz)], -1))
    return np.array(out)


def heli_tail():
    center = lambda q: V(0, 1.4, 0) - q * [1, 1, 0]
    z = np.linspace(BACK - 0.02, TAIL_END - 0.05, 40)
    p = liner_arc(z)
    p[..., :2] += (center(p)[..., :2] * 0.012) * np.abs(np.sin(z * 4.2))[:, None, None]
    grid(p, "Quilt", True, center)
    for zz in np.arange(5.1, 8.3, 0.62):
        q = liner_arc(np.array([zz]), 50, 0.075)[0]
        side = c.unit(center(q))
        sweep(q, rect(0.07, 0.05, 0.004), "Frame", side, True)
    q = liner_arc(np.array([TAIL_END - 0.06]), 50, 0.03)[0]
    sweep(q, rect(0.16, 0.05, 0.006), "Frame", c.unit(center(q)), True)


def heli_walls():
    c.liner()
    c.ribs()
    for s in (-1, 1):
        for z in WINDOWS:
            x = c.wall_x(1.72, 0.085)
            axis = (-s, -0.12, 0)
            lathe("Frame", [(0.245, 0.0), (0.245, 0.035), (0.195, 0.045), (0.185, 0.015)], (s * x, 1.72, z), axis, 26, True)
            lathe("Window", [(0.19, 0.0), (0.19, 0.012), (0.0, 0.014)], (s * x, 1.72, z), axis, 26)
            for k in range(8):
                a = k * math.pi / 4
                lathe("Steel", [(0.011, 0), (0.008, 0.007), (0, 0.008)], (s * (x - 0.042), 1.72 + 0.22 * math.sin(a), z + 0.22 * math.cos(a)), axis, 6)
        # Putket ja johtoniput
        for y, r, mat in [(2.02, 0.012, "Steel"), (2.07, 0.016, "Frame"), (2.12, 0.010, "Red"), (0.30, 0.014, "Steel")]:
            tube(mat, [(s * c.wall_x(y, 0.08), y, FRONT + 0.1), (s * c.wall_x(y, 0.08), y, 4.95)], r, 6)
        for z0, z1 in zip(FRAMES[:-1], FRAMES[1:]):
            for k in range(6):
                y = 2.20 + 0.020 * k
                hang(["Wire", "Tan", "Wire", "White", "Wire", "Yellow"][k], (s * c.wall_x(y, 0.07), y, z0), (s * c.wall_x(y, 0.07), y, z1), 0.02 + 0.03 * c.rng.random(), 0.009, 5)
            box("Dark", (0.05, 0.16, 0.022), (s * c.wall_x(2.24, 0.075), 2.24, z0), (0, 0, s * 42), lit=False)


def heli_ceiling():
    # Voimansiirron tunneli ja valaisimet katon keskellä
    box("Frame", (0.42, 0.10, 10.0), (0, 2.335, -0.15), bevel=0.02, lit=True)
    for z in np.arange(-4.6, 4.8, 0.55):
        box("Frame", (0.44, 0.012, 0.03), (0, 2.283, z), lit=False)
        for x in (-0.17, 0.17):
            lathe("Steel", [(0.012, 0), (0.010, -0.006), (0, -0.007)], (x, 2.284, z + 0.2), seg=6)
    for z in (-3.9, -1.9, 0.1, 2.1, 4.1):
        for x in (-0.55, 0.55):
            lathe("Steel", [(0.105, 0.03), (0.105, -0.02), (0.085, -0.03)], (x, 2.32, z), seg=18, lit=True)
            lathe("Lamp", [(0.088, -0.02), (0.06, -0.045), (0, -0.052)], (x, 2.32, z), seg=18)
    for s in (-1, 1):
        for x, r, mat in [(0.30, 0.020, "Steel"), (0.36, 0.014, "Red"), (0.80, 0.022, "Frame"), (0.87, 0.012, "Steel")]:
            tube(mat, [(s * x, 2.29 - 0.03 * (x > 0.7), FRONT + 0.1), (s * x, 2.29 - 0.03 * (x > 0.7), 4.9)], r, 7)
        # Laukaisuvaijeri ja hihnat
        tube("Steel", [(s * 1.02, 2.12, FRONT + 0.1), (s * 1.02, 2.12, 5.4)], 0.006, 6)
        for i in range(5):
            z = -4.3 + i * 0.14
            strap("Yellow", [(s * 1.02, 2.10, z), (s * (1.02 + c.rng.uniform(-0.02, 0.02)), 1.92, z + 0.02), (s * 1.02, 1.72 + c.rng.uniform(0, 0.08), z)], 0.020, (0, 0, 1))
            box("Steel", (0.018, 0.07, 0.03), (s * 1.02, 2.11, z), lit=False)
        n = 90
        z = np.linspace(FRONT + 0.1, 4.8, n)
        r = 0.055 + 0.006 * np.sin(z * 26)
        ringp = circle(1.0, 12)
        sweep(np.stack([np.full(n, s * 0.665), np.full(n, 2.275), z], 1), ringp[None] * r[:, None, None], "Duct", (0, 1, 0), True)


def heli_gear():
    bottle("Red", 1.45, 0.62, 3.75, 0.07, 0.42)
    bottle("Green", -1.46, 0.60, 3.75, 0.065, 0.40)
    hung_bag(-1, -3.4, (0.15, 0.26, 0.30), 1)
    hung_bag(1, 1.3, (0.15, 0.24, 0.28), 2, "Tan")
    hung_bag(-1, 2.9, (0.14, 0.22, 0.28), 3)
    bag("Canvas", (0.30, 0.38, 0.40), (-1.28, 0.66, -3.3), (0, 8, 4), 0.5, 0.016, seed=11)
    bag("Tan", (0.30, 0.34, 0.36), (1.28, 0.64, -2.7), (0, -12, -5), 0.5, 0.016, seed=12)
    box("Green", (0.15, 0.30, 0.38), (1.50, 1.06, 4.45), bevel=0.025)
    box("White", (0.008, 0.15, 0.048), (1.423, 1.07, 4.45), lit=False)
    box("White", (0.008, 0.048, 0.15), (1.423, 1.07, 4.45), lit=False)
    # Kuorma ohjaamon oven vieressä
    c.crate("Green", (0.62, 0.40, 0.62), (1.14, 0.20, -4.55), 1)
    c.crate("Wood", (0.54, 0.32, 0.55), (1.16, 0.56, -4.55), 1)
    c.crate("Green", (0.62, 0.46, 0.80), (-1.14, 0.23, -4.50), -1)
    bag("Canvas", (0.50, 0.26, 0.60), (-1.14, 0.58, -4.50), (0, 14, 0), 0.5, seed=21)
    for s in (-1, 1):
        for z in (-4.75, -4.30):
            strap("Tan", [(s * 0.80, 0.01, z), (s * 0.82, 0.45, z), (s * 0.88, 0.74, z), (s * 1.30, 0.75, z), (s * 1.45, 0.70, z)], 0.045, (0, 0, 1))
    # Lattian vaijerivinssi ja rullattu köysi
    lathe("Tan", [(0.05, 0), (0.21, 0), (0.24, 0.04), (0.21, 0.09), (0.06, 0.09)], (-1.22, 0.0, 4.35), seg=22, lit=True)


def heli_floor():
    c.floor()
    # Kulmien täyttö lattian ja seinän välissä
    for s in (-1, 1):
        z = np.linspace(FRONT, BACK, 40)
        grid(np.stack([np.stack([np.full(40, s * 1.05), np.full(40, 0.004), z], 1), np.stack([np.full(40, s * 1.20), np.full(40, 0.012), z], 1)], 1), "Frame", True, (0, 1, 0))


def heli_lamps():
    zs = (-3.9, -1.9, 0.1, 2.1, 4.1)
    lamps = [c.area_light("Lamp%d" % i, (x, 2.24, z), (0, -1, 0), (0.18, 0.18), 13) for i, z in enumerate(zs) for x in (-0.55, 0.55)]
    return lamps + [c.area_light("Up%d" % i, (0, 1.95, z), (0, 1, 0), (1.6, 1.6), 8) for i, z in enumerate(zs)]


def heli_day():
    out = [c.area_light("Day", (0, 1.15, 8.7), (0, -0.05, -1), (2.7, 2.1), 330)]
    for s in (-1, 1):
        out += [c.area_light("Win%d%d" % (s, i), (s * 1.62, 1.72, z), (-s, -0.35, 0), (0.30, 0.30), 6) for i, z in enumerate(WINDOWS)]
    return out


# --- Meri ---------------------------------------------------------------------------

def boat():
    """Seitsemän metrin kumivene. Keula -Z, vesiraja y = 0."""
    y = lambda z: 0.42 + 0.38 * np.clip((-z - 1.2) / 2.4, 0, 1) ** 2
    pts = [(-1.02, 3.3), (-1.05, 1.5), (-1.05, -0.5), (-0.98, -1.8), (-0.66, -2.9), (0, -3.55), (0.66, -2.9), (0.98, -1.8), (1.05, -0.5), (1.05, 1.5), (1.02, 3.3)]
    path = c.curve([(x, y(z), z) for x, z in pts], 6)
    n = len(path)
    r = 0.27 * np.minimum(1, np.minimum(np.arange(n), np.arange(n)[::-1]) / 2.5 + 0.35)
    sweep(path, circle(1.0, 14)[None] * r[:, None, None], "Rubber", (0, 1, 0))
    path2 = path + V(0, 0.05, 0) + c.unit(path * [1, 0, 0.3]) * 0.262
    sweep(path2[3:-3], rect(0.07, 0.03, 0.008), "Orange", (0, 1, 0))
    # Runko, kansi, ohjauspulpetti ja penkit
    z = np.linspace(3.2, -3.2, 14)
    w = np.interp(-z, [-3.2, 0.5, 2.2, 3.2], [0.95, 0.95, 0.66, 0.05])
    keel = np.interp(-z, [-3.2, 1.0, 3.2], [-0.45, -0.42, 0.35])
    side = np.stack([-w, np.interp(-z, [-3.2, 1.0, 3.2], [0.22, 0.24, 0.62]), z], 1)
    mid = np.stack([w * 0, keel, z], 1)
    grid(np.stack([side, side * 0.5 + mid * 0.5 + V(0, -0.05, 0), mid, side * [-0.5, 0.5, 0.5] + mid * 0.5 + V(0, -0.05, 0), side * [-1, 1, 1]], 1), "Grey", False, (0, -1, 0))
    grid(np.stack([side + V(0, 0.02, 0), side * [-1, 1, 1] + V(0, 0.02, 0)], 1), "Deck", False, (0, 1, 0))
    box("Grey", (0.62, 0.80, 0.50), (0, 0.65, 0.35), bevel=0.05)
    box("Glass", (0.60, 0.34, 0.03), (0, 1.20, 0.18), (-24, 0, 0))
    lathe("Dark", [(0.15, 0), (0.17, 0.012), (0.15, 0.024), (0.13, 0.012), (0.15, 0)], (0, 0.98, 0.66), (0, 0.6, 1), 18)
    box("Dark", (0.46, 0.42, 0.90), (0, 0.46, 1.45), bevel=0.06)
    box("Dark", (0.46, 0.36, 0.55), (0, 0.44, -1.05), bevel=0.06)
    # Perämoottorit ja kaari
    for x in (-0.36, 0.36):
        box("Dark", (0.36, 0.48, 0.55), (x, 0.92, 3.35), (6, 0, 0), 0.09)
        box("Dark", (0.16, 0.95, 0.24), (x, 0.30, 3.42), bevel=0.05)
    tube("Steel", [(-0.95, 0.60, 2.55), (-0.90, 1.75, 2.75), (0, 1.95, 2.80), (0.90, 1.75, 2.75), (0.95, 0.60, 2.55)], 0.030, 8, True)
    lathe("Lamp", [(0, 0), (0.05, 0.0), (0.05, 0.08), (0, 0.11)], (0, 1.97, 2.80), seg=12)


def ship():
    """Partiolaiva, 58 m. Keula -Z, vesiraja y = 0."""
    zs = np.linspace(-29, 28, 40)
    half = lambda z: 4.6 * np.clip(1 - np.clip((-z - 6) / 23, 0, 1) ** 2.2, 0.012, 1) * np.interp(z, [20, 28], [1, 0.90])
    deck = lambda z: 3.0 + 2.6 * np.clip((-z - 4) / 25, 0, 1) ** 1.8
    rows = []
    for z in zs:
        w, d = half(z), deck(z)
        low = w * np.interp(-z, [-28, 10, 29], [0.86, 0.72, 0.25])
        right = [(0.0, -2.2), (low * 0.6, -1.9), (low, 0.0), (low + (w - low) * 0.45, d * 0.45), (w, d)]
        rake = 2.0 * np.clip((-z - 22) / 7, 0, 1)
        pts = [(-x, y) for x, y in right[::-1]] + right[1:]
        rows.append([(x, y, z - rake * max(y, 0) / d) for x, y in pts])
    p = np.array(rows)
    grid(p[:, 2:7], "Bottom", False, (0, -1, 0))
    for a, b in ((0, 3), (6, 9)):
        grid(p[:, a:b], "Grey", False, lambda q: q * [1, 0, 0])
    grid(np.stack([p[-1, :5], p[-1, 8:3:-1]]), "Grey", False, (0, 0, 1))
    d = p[:, [0, 8]].copy()
    d[..., 1] -= 0.15
    grid(d, "Deck", False, (0, 1, 0))
    for s in (0, 8):
        rail = p[:, s] + V(0, 0.95, 0)
        for y in (0.0, -0.45):
            sweep(rail[::2] + V(0, y, 0), circle(0.028, 5), "White")
        for q in rail[::2]:
            tube("White", [q, q - V(0, 0.97, 0)], 0.028, 5)
    # Kansirakenteet, komentosilta, masto, tykki ja venepaikka
    box("Grey", (6.6, 2.7, 22.0), (0, 4.5, 0.0), bevel=0.25)
    box("Grey", (6.0, 2.5, 13.0), (0, 7.0, -3.0), bevel=0.3)
    box("Grey", (5.6, 2.3, 7.0), (0, 9.2, -4.6), bevel=0.3)
    box("Glass", (5.7, 0.85, 7.1), (0, 9.55, -4.65), bevel=0.3)
    box("Deck", (7.4, 0.15, 8.0), (0, 10.4, -4.4), bevel=0.05)
    box("Grey", (2.6, 3.0, 3.4), (0, 8.9, 5.0), bevel=0.35)
    box("Dark", (2.3, 0.3, 3.0), (0, 10.5, 5.0), bevel=0.1)
    for z0 in np.arange(-9, 10, 2.4):
        for s in (-1, 1):
            lathe("Glass", [(0.22, 0), (0.22, 0.03), (0, 0.04)], (s * 3.30, 4.9, z0), (s, 0, 0), 14)
    tube("Grey", [(-0.9, 10.4, -2.0), (0, 17.5, -1.4)], 0.11, 8)
    tube("Grey", [(0.9, 10.4, -2.0), (0, 17.5, -1.4)], 0.11, 8)
    tube("Grey", [(0, 10.4, -0.2), (0, 18.4, -1.4)], 0.13, 8)
    for y in (13.2, 15.4):
        tube("Grey", [(-1.7, y, -1.5), (1.7, y, -1.5)], 0.06, 6)
    lathe("White", [(0, 0), (0.75, 0.05), (0.8, 0.5), (0.55, 1.0), (0, 1.2)], (0, 10.5, -6.0), seg=20)
    box("White", (2.6, 0.30, 0.35), (0, 14.4, -2.2), bevel=0.06)
    box("Grey", (2.0, 1.4, 2.4), (0, 5.0, -16.0), bevel=0.4)
    tube("Dark", [(0, 5.2, -17.0), (0, 5.6, -20.0)], 0.09, 8)
    box("Orange", (1.6, 0.8, 4.8), (2.4, 6.4, 7.4), bevel=0.3)
    box("Deck", (8.0, 0.05, 11.5), (0, 3.03, 20.0), bevel=0.01)
    a = np.linspace(0, 2 * math.pi, 40)
    sweep(np.stack([3.0 * np.cos(a), np.full(40, 3.075), 20 + 3.0 * np.sin(a)], 1), rect(0.02, 0.28), "White", (0, 1, 0), caps=False)
    for x0, x1, z0, z1 in [(-0.8, -0.8, 18.8, 21.2), (0.8, 0.8, 18.8, 21.2), (-0.8, 0.8, 20, 20)]:
        box("White", (abs(x1 - x0) + 0.3, 0.02, abs(z1 - z0) + 0.3), ((x0 + x1) / 2, 3.075, (z0 + z1) / 2), lit=False)
    lathe("GlowRed", [(0, 0), (0.12, 0), (0.1, 0.15), (0, 0.2)], (0, 18.4, -1.4), seg=10)


# --- Tallennus ----------------------------------------------------------------------

def export(name, parts):
    """parts = {kappaleen nimi: [funktiot]}"""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for id, (color, rough, metal) in c.MATERIALS.items():
        m = bpy.data.materials.new(id)
        m.use_nodes = True
        b = m.node_tree.nodes["Principled BSDF"]
        b.inputs["Base Color"].default_value = (*c.to_linear(color), 1)
        b.inputs["Roughness"].default_value = rough
        b.inputs["Metallic"].default_value = metal
    mats = {m: i for i, m in enumerate(c.MATERIALS)}
    for part, functions in parts.items():
        c.charts.clear()
        for f in functions:
            f()
        o = c.mesh(part, list(enumerate(c.charts)), mats)
        bpy.context.view_layer.objects.active = o
        o.select_set(True)
        bpy.ops.object.material_slot_remove_unused()
        o.select_set(False)
        print(name, part, sum(len(p.vertices) - 2 for p in o.data.polygons), "kolmiota")
    bpy.ops.export_scene.gltf(filepath=f"{OUT}/{name}.glb", export_format="GLB", export_animations=False, export_yup=True)


if __name__ == "__main__":
    use_heli_hull()
    if PART in ("ulko", "kaikki"):
        export("heli", {"Airframe": [heli_body, heli_parts], "Rotor": [rotor]})
    if PART in ("meri", "kaikki"):
        export("boat", {"Boat": [boat]})
        export("ship", {"Ship": [ship]})
    if PART in ("ruuma", "kaikki"):
        c.charts.clear()
        c.build((heli_walls, heli_ceiling, heli_tail, heli_floor, c.seats, heli_gear, c.bulkhead), heli_lamps, heli_day, name="heli_cabin")
