"""Piirtää ruuman lattialevyn kuviot: python build_floor.py ../models

Yksi laatta on 0,64 m x 1,024 m (1 mm/pikseli): kaksi pitkittäistä levyä, joissa on pyöristettyjä aukkoja ja pultteja.
"""
import sys

import numpy as np
from PIL import Image

W, H = 640, 1024
y, x = np.mgrid[:H, :W].astype(float)
rng = np.random.default_rng(3)


def noise(cells):
    """Saumaton pehmeä kohina 0..1."""
    f = np.fft.fftfreq(H)[:, None] ** 2 * H * H + np.fft.fftfreq(W)[None] ** 2 * W * W * 2.5
    n = np.fft.ifft2(np.fft.fft2(rng.normal(size=(H, W))) * np.exp(-f / (2 * cells ** 2))).real
    return np.clip(0.5 + n / n.std() * 0.2, 0, 1)


def slot(cx, cy, half, r):
    """Etäisyys pyöristetyn, pitkittäisen aukon reunaan."""
    dy = np.maximum(np.abs((y - cy + H / 2) % H - H / 2) - half, 0)
    dx = (x - cx + W / 2) % W - W / 2
    return np.hypot(dx, dy) - r


step = lambda a, b, v: (lambda t: t * t * (3 - 2 * t))(np.clip((v - a) / (b - a), 0, 1))
height = np.zeros((H, W))
hole = np.zeros((H, W))
for plank in (0, 320):
    edge = np.abs((x - plank + W / 2) % W - W / 2)
    height -= 1 - step(2.5, 5, edge)
    height += 0.35 * (1 - step(9, 11, edge)) * step(5, 6.5, edge)
    for k, cx in enumerate((62, 124, 196, 258)):
        for i in range(12):
            cy = (i + 0.5 * (k % 2) + 0.25) * H / 12
            d = slot(plank + cx, cy, 21, 8.5)
            hole = np.maximum(hole, 1 - step(-2.5, 0, d))
            height += 0.45 * (1 - step(1.5, 5, d))
    for i in range(6):
        d = np.hypot((x - plank - 160 + W / 2) % W - W / 2, (y - (i + 0.5) * H / 6 + H / 2) % H - H / 2)
        height += 0.6 * (1 - step(5, 7.5, d)) - 0.6 * (1 - step(1.5, 3, d))
height -= 1.4 * hole
scratch = np.zeros((H, W))
for _ in range(240):
    a, b, l = rng.integers(0, W), rng.integers(0, H), rng.integers(15, 130)
    t = np.arange(l)
    s = rng.normal() * 0.35
    scratch[(b + t) % H, (a + (t * s).astype(int)) % W] = rng.uniform(0.3, 1)
scratch = (scratch + np.roll(scratch, 1, 1) * 0.5)
worn, spots = noise(7), noise(28)
raised = np.clip(height, 0, 1)
v = 0.40 + 0.16 * worn + 0.10 * spots + 0.20 * raised * worn + 0.14 * scratch
v *= (1 - 0.86 * hole) * (1 - 0.55 * np.clip(-height, 0, 1) * (1 - hole))
v = np.clip(v, 0.02, 1)
rgb = np.stack([v * 1.0, v * 0.99, v * 0.965], -1)
rough = np.clip(0.75 - 0.5 * worn - 0.2 * raised + 0.35 * hole + 0.15 * spots, 0, 1)
out = np.concatenate([rgb, rough[..., None]], -1)
Image.fromarray((out * 255).astype(np.uint8), "RGBA").save(sys.argv[1] + "/cabin_floor.png")
smooth = height + 0.05 * noise(90)
for _ in range(2):
    smooth = (smooth + np.roll(smooth, 1, 0) + np.roll(smooth, -1, 0) + np.roll(smooth, 1, 1) + np.roll(smooth, -1, 1)) / 5
dx = np.roll(smooth, -1, 1) - np.roll(smooth, 1, 1)
dy = np.roll(smooth, -1, 0) - np.roll(smooth, 1, 0)
n = np.stack([-dx * 1.3, dy * 1.3, np.ones_like(dx)], -1)
n /= np.linalg.norm(n, axis=-1, keepdims=True)
Image.fromarray(((n * 0.5 + 0.5) * 255).astype(np.uint8)).save(sys.argv[1] + "/cabin_floor_n.png")
