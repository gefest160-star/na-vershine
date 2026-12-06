# -*- coding: utf-8 -*-
"""Бесшовные PBR-текстуры для игры «На вершине» (цвет, нормали, шероховатость).

Всё процедурное: шум строится через БПФ и поэтому периодичен — текстура тайлится без швов.
Результат: textures/<имя>_albedo.png, _normal.png (OpenGL, Y вверх — как ждёт Godot), _rough.png
и textures/manifest.json — физический размер тайла в метрах для Blender и Godot.

    tools/.venv/Scripts/python tools/gen_textures.py            # все наборы
    tools/.venv/Scripts/python tools/gen_textures.py brick_red  # один набор
    tools/.venv/Scripts/python tools/gen_textures.py --sheet    # + обзорный лист textures/_sheet.png
"""
import json
import os
import sys

import numpy as np
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "textures")
N = 1024


# ============================ БАЗОВЫЕ ФУНКЦИИ ============================
def rng(seed):
    return np.random.default_rng(seed)


def freq(n=N):
    f = np.fft.fftfreq(n)
    fx, fy = np.meshgrid(f, f)
    return fx, fy


def noise(seed, beta=1.0, n=N, aniso=(1.0, 1.0), lo=1.0):
    """Периодический шум со спектром 1/f^beta. aniso растягивает по осям (x, y)."""
    w = rng(seed).standard_normal((n, n))
    fx, fy = freq(n)
    r = np.sqrt((fx * aniso[0]) ** 2 + (fy * aniso[1]) ** 2)
    r[0, 0] = 1.0
    spec = np.fft.fft2(w) / np.maximum(r * n / lo, 1.0) ** beta
    spec[0, 0] = 0
    h = np.real(np.fft.ifft2(spec))
    return norm(h)


def norm(a):
    a = a - a.min()
    m = a.max()
    return a / m if m > 0 else a


def blur(a, sigma_px):
    if sigma_px <= 0:
        return a
    fx, fy = freq(a.shape[0])
    g = np.exp(-2 * (np.pi * sigma_px) ** 2 * (fx ** 2 + fy ** 2))
    return np.real(np.fft.ifft2(np.fft.fft2(a) * g))


def smooth(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0, 1)
    return t * t * (3 - 2 * t)


def grid(n=N):
    """Координаты пикселей в долях тайла [0, 1)."""
    v = (np.arange(n) + 0.5) / n
    x, y = np.meshgrid(v, v)
    return x, y


def rgb(hexv):
    return np.array([((hexv >> 16) & 255) / 255.0, ((hexv >> 8) & 255) / 255.0, (hexv & 255) / 255.0])


def mix(a, b, t):
    t = t[..., None] if np.ndim(t) == 2 else t
    return a * (1 - t) + b * t


def normal_from_height(h_m, tile_m, strength=1.0):
    """h_m — высота в метрах. Возвращает RGB нормалей в формате OpenGL (зелёный = +V вверх)."""
    px = tile_m / h_m.shape[0]
    dx = (np.roll(h_m, -1, 1) - np.roll(h_m, 1, 1)) / (2 * px)
    drow = (np.roll(h_m, -1, 0) - np.roll(h_m, 1, 0)) / (2 * px)
    nx = -dx * strength
    ny = drow * strength                      # строки идут вниз, V — вверх
    nz = np.ones_like(nx)
    ln = np.sqrt(nx * nx + ny * ny + nz * nz)
    return np.stack([nx / ln, ny / ln, nz / ln], -1) * 0.5 + 0.5


def save(name, albedo, height_m, rough, tile_m, strength=1.0, note=""):
    os.makedirs(OUT, exist_ok=True)
    a8 = (np.clip(albedo, 0, 1) ** (1 / 1.0) * 255 + 0.5).astype(np.uint8)
    Image.fromarray(a8, "RGB").save(os.path.join(OUT, name + "_albedo.png"), optimize=True)
    nrm = normal_from_height(height_m, tile_m, strength)
    Image.fromarray((nrm * 255 + 0.5).astype(np.uint8), "RGB").save(os.path.join(OUT, name + "_normal.png"), optimize=True)
    r8 = (np.clip(rough, 0, 1) * 255 + 0.5).astype(np.uint8)
    Image.fromarray(r8, "L").save(os.path.join(OUT, name + "_rough.png"), optimize=True)
    MANIFEST[name] = {"tile_m": tile_m, "note": note}
    print("  %-18s тайл %.2f м  %s" % (name, tile_m, note))


MANIFEST = {}


def cells(x, y, cw, ch, offset_rows=0.0):
    """Сетка кладки: индексы ячеек и локальные координаты внутри ячейки (в долях тайла)."""
    row = np.floor(y / ch).astype(int)
    xo = x + (row % 2) * offset_rows * cw
    col = np.floor(xo / cw).astype(int)
    lx = (xo - col * cw) / cw
    ly = (y - row * ch) / ch
    return row, col, lx, ly


def edge_dist(lx, ly, aspect):
    """Расстояние до края ячейки (в долях высоты ячейки)."""
    dx = np.minimum(lx, 1 - lx) * aspect
    dy = np.minimum(ly, 1 - ly)
    return np.minimum(dx, dy)


def per_cell(values_seed, row, col, nr, nc, shape=()):
    tbl = rng(values_seed).random((nr + 2, nc + 2) + shape)
    return tbl[row % nr, col % nc]


# ============================ НАБОРЫ ============================
def brick(name, seed, palette, mortar_c, soot=0.0, tile=0.9):
    x, y = grid()
    courses, per_row = 12, 4
    row, col, lx, ly = cells(x, y, 1.0 / per_row, 1.0 / courses, 0.5)
    col = col % per_row
    mort_x, mort_y = 0.009 / 0.225, 0.009 / 0.075        # доля шва в модуле
    wob = (noise(seed + 1, 1.2) - 0.5) * 0.08
    inside = (lx > mort_x * 0.5 + wob * 0.2) & (lx < 1 - mort_x * 0.5 + wob * 0.2) & (ly > mort_y * 0.5) & (ly < 1 - mort_y * 0.5)
    ex = np.minimum(lx - mort_x / 2, 1 - mort_x / 2 - lx) * (0.225 / 0.075)
    ey = np.minimum(ly - mort_y / 2, 1 - mort_y / 2 - ly)
    e = np.clip(np.minimum(ex, ey), 0, None)                # расстояние до края кирпича (в высотах кирпича)
    chip = noise(seed + 2, 1.6)
    bevel = smooth(0.0, 0.06 + chip * 0.05, e)
    pal = np.array([rgb(c) for c in palette])
    idx = (per_cell(seed + 3, row, col, courses, per_row) * len(pal)).astype(int) % len(pal)
    base = pal[idx]
    var = per_cell(seed + 4, row, col, courses, per_row)[..., None] * 0.25 + 0.88
    grain = noise(seed + 5, 0.6)[..., None]
    speck = (noise(seed + 6, 0.2) > 0.72)[..., None] * 0.08
    wsel = per_cell(seed + 7, row, col, courses, per_row)[..., None]
    tex2 = noise(seed + 12, 0.8)[..., None]
    pits = (noise(seed + 13, 0.05) > 0.83)[..., None] * 0.18
    burnt = (per_cell(seed + 14, row, col, courses, per_row) > 0.86)[..., None]
    bcol = base * var * (0.86 + (grain * wsel + tex2 * (1 - wsel)) * 0.26) - speck - pits
    bcol = np.where(burnt, bcol * 0.62, bcol)
    sand = noise(seed + 8, 0.3)
    mcol = rgb(mortar_c) * (0.85 + sand[..., None] * 0.25)
    m = inside[..., None] * bevel[..., None]
    alb = mix(mcol * 0.92, bcol, m[..., 0])
    ao = smooth(0.0, 0.12, e) * inside + (~inside) * 0.55
    alb *= (0.7 + 0.3 * ao[..., None])
    grime = noise(seed + 9, 1.8, lo=2.0)
    alb *= (0.82 + grime[..., None] * 0.22)
    if soot > 0:
        streak = noise(seed + 10, 1.4, aniso=(1.0, 7.0), lo=5.0)
        dark = smooth(0.35, 0.85, streak * 0.7 + grime * 0.5) * soot
        alb = mix(alb, alb * 0.25 + 0.02, dark)
        alb = mix(alb, np.mean(alb, -1, keepdims=True), np.full(x.shape, 0.3 * soot))
    h = inside * bevel * (0.006 + chip * 0.0015) + sand * 0.0008 + (noise(seed + 11, 0.9) * 0.0012) * inside
    rough = np.where(inside, 0.82 + grain[..., 0] * 0.12, 0.95)
    save(name, alb, h, rough, tile, 1.0, "кирпич 215x65, перевязка в полкирпича")


def stucco(name, seed, color, tile=2.0, cracks=0.6, stains=0.6, smooth_k=1.0):
    x, y = grid()
    peel = noise(seed, 0.5)
    lowf = noise(seed + 1, 2.0, lo=2.0)
    alb = rgb(color) * (0.9 + peel[..., None] * 0.08 * smooth_k + (lowf[..., None] - 0.5) * 0.12)
    h = peel * 0.0006 * smooth_k + lowf * 0.001
    if cracks > 0:
        n1 = noise(seed + 2, 1.5)
        cr = smooth(0.012, 0.0, np.abs(n1 - 0.5)) * smooth(0.55, 0.8, noise(seed + 3, 1.8))
        alb = mix(alb, alb * 0.45, cr * cracks)
        h -= cr * 0.0015 * cracks
    if stains > 0:
        st = noise(seed + 4, 1.6, aniso=(1.0, 6.0), lo=5.0)
        s = smooth(0.55, 0.95, st) * stains * 0.7
        alb = mix(alb, alb * np.array([0.72, 0.68, 0.6]), s)
    rough = 0.88 + peel * 0.08
    save(name, alb, h, rough, tile, 1.0, "штукатурка")


def stone_blocks(name, seed, tile=1.2):
    x, y = grid()
    rows, cols = 4, 2
    row, col, lx, ly = cells(x, y, 1.0 / cols, 1.0 / rows, 0.5)
    e = np.minimum(np.minimum(lx, 1 - lx) * 2.0, np.minimum(ly, 1 - ly))
    vg = smooth(0.0, 0.09, e)                        # V-образный шов рустовки
    gran = noise(seed, 0.15)
    speck_w = (noise(seed + 1, 0.1) > 0.78)
    speck_b = (noise(seed + 2, 0.1) > 0.8)
    tone = per_cell(seed + 3, row, col, rows, cols)[..., None] * 0.18 + 0.82
    base = rgb(0x8d8a84) * tone * (0.85 + gran[..., None] * 0.25)
    base = np.where(speck_w[..., None], base * 1.25 + 0.05, base)
    base = np.where(speck_b[..., None], base * 0.45, base)
    grime = noise(seed + 4, 1.6)
    alb = base * (0.75 + grime[..., None] * 0.3) * (0.55 + vg[..., None] * 0.45)
    face = noise(seed + 5, 1.2) * 0.004
    h = vg * 0.02 + face * vg
    rough = 0.75 + gran * 0.15
    save(name, alb, h, rough, tile, 1.0, "рустованный гранит, блоки 0,6x0,3")


def concrete(name, seed, color=0x9a978f, tile=2.0):
    x, y = grid()
    base = noise(seed, 1.1)
    pores = noise(seed + 1, 0.1) > 0.86
    alb = rgb(color) * (0.82 + base[..., None] * 0.25)
    alb = np.where(pores[..., None], alb * 0.6, alb)
    st = smooth(0.6, 0.95, noise(seed + 2, 1.7, aniso=(1.0, 5.0), lo=5.0))
    alb = mix(alb, alb * 0.7, st * 0.6)
    h = base * 0.0012 - pores * 0.0008
    rough = 0.85 + base * 0.1
    save(name, alb, h, rough, tile, 1.0, "бетон")


def asphalt(name, seed, tile=3.0):
    x, y = grid()
    agg = noise(seed, 0.05)
    big = noise(seed + 1, 1.9, lo=2.0)
    patch = smooth(0.62, 0.72, noise(seed + 2, 1.9, lo=3.0)) * 0.35
    stones = (noise(seed + 12, 0.0) > 0.74).astype(float) * 0.5 + (noise(seed + 13, 0.0) > 0.9) * 0.6
    alb = rgb(0x34343a) * (0.7 + agg[..., None] * 0.35 + stones[..., None] * 0.35) * (0.88 + big[..., None] * 0.2)
    alb = mix(alb, rgb(0x232326) * (0.85 + agg[..., None] * 0.3), patch)
    n1 = noise(seed + 3, 1.4)
    crack = smooth(0.006, 0.0, np.abs(n1 - 0.5)) * smooth(0.5, 0.75, noise(seed + 4, 1.6))
    alb = mix(alb, alb * 0.35, crack)
    puddle = smooth(0.8, 0.86, noise(seed + 5, 2.0, lo=1.5))
    alb = mix(alb, alb * 0.6, puddle)
    h = agg * 0.0012 + stones * 0.0008 - crack * 0.004 - puddle * 0.002
    rough = np.clip(0.8 + agg * 0.12 - puddle * 0.55, 0.12, 1)
    save(name, alb, h, rough, tile, 1.0, "асфальт: заплатки, трещины, лужи (низкая шероховатость)")


def sidewalk(name, seed, tile=1.0):
    x, y = grid()
    row, col, lx, ly = cells(x, y, 0.5, 0.5, 0.0)
    e = np.minimum(np.minimum(lx, 1 - lx), np.minimum(ly, 1 - ly))
    chip = noise(seed, 1.5)
    joint = smooth(0.006, 0.02 + chip * 0.012, e)
    tone = per_cell(seed + 1, row, col, 2, 2)[..., None] * 0.12 + 0.88
    base = noise(seed + 2, 0.9)
    alb = rgb(0x8f8c86) * tone * (0.85 + base[..., None] * 0.2) * (0.45 + joint[..., None] * 0.55)
    st = smooth(0.6, 0.9, noise(seed + 3, 1.6))
    alb = mix(alb, alb * 0.65, st * 0.7)
    h = joint * 0.004 + base * 0.0006
    rough = 0.85 + base * 0.1
    save(name, alb, h, rough, tile, 1.0, "тротуарные плиты 0,5x0,5")


def roof_tar(name, seed, tile=1.8):
    x, y = grid()
    seam = (y * 2) % 1.0
    ridge = smooth(0.0, 0.04, seam) * smooth(0.12, 0.05, seam)
    grav = noise(seed, 0.08)
    pebbles = (noise(seed + 2, 0.0) > 0.7) * 0.5
    alb = rgb(0x2a2a2c) * (0.65 + grav[..., None] * 0.5 + pebbles[..., None] * 0.6)
    st = smooth(0.55, 0.9, noise(seed + 1, 1.7))
    alb = mix(alb, rgb(0x3a3630), st * 0.5)
    h = ridge * 0.004 + grav * 0.001
    rough = 0.8 + grav * 0.15
    save(name, alb, h, rough, tile, 1.0, "битумная кровля с нахлёстами")


def planks(name, seed, palette, tile=2.4, rows=18, varnish=0.45, gap_c=0x1a120c):
    """Паркетная доска: ширина tile/rows (13 см), длина 1,2–2,4 м, разбежка стыков."""
    x, y = grid()
    row = np.floor(y * rows).astype(int)
    rr = rng(seed)
    offs = rr.random(rows)
    lens = rr.integers(1, 3, rows)
    xo = (x + offs[row % rows]) % 1.0
    seg = np.floor(xo * lens[row % rows]).astype(int)
    pid = row * 7 + seg
    ly = y * rows - row
    lx = (xo * lens[row % rows]) % 1.0
    gap = smooth(0.0, 0.035, np.minimum(ly, 1 - ly)) * smooth(0.0, 0.006 * lens[row % rows], np.minimum(lx, 1 - lx))
    pal = np.array([rgb(c) for c in palette])
    pick = (rng(seed + 1).random(400)[pid % 400] * len(pal)).astype(int) % len(pal)
    base = pal[pick] * (0.9 + rng(seed + 2).random(400)[pid % 400][..., None] * 0.14)
    warp = noise(seed + 3, 1.3) * 3.0
    gr = np.sin((ly * 9.0 + warp + rng(seed + 4).random(400)[pid % 400] * 6.28) * 6.28) * 0.5 + 0.5
    fib = noise(seed + 5, 0.9, aniso=(1.0, 0.06))
    grain = gr * 0.5 + fib * 0.5
    alb = base * (0.75 + grain[..., None] * 0.35)
    knots = smooth(0.84, 0.9, noise(seed + 6, 0.9))
    alb = mix(alb, alb * 0.55, knots)
    alb = mix(rgb(gap_c), alb, gap)
    scratch = smooth(0.003, 0.0, np.abs(noise(seed + 7, 1.2, aniso=(0.3, 1.0)) - 0.5))
    rough = np.clip(varnish + grain * 0.1 + scratch * 0.25 + (1 - gap) * 0.4, 0.05, 1)
    h = gap * 0.002 + grain * 0.0003
    save(name, alb, h, rough, tile, 1.0, "доски %d рядов" % rows)


def marble(name, seed, base_c, vein_c, tile=1.6, vein_w=0.04, check=None):
    x, y = grid()
    w = noise(seed, 1.7) * 1.4 + noise(seed + 1, 1.0) * 0.25
    v = np.abs(np.sin((x * 2 + y * 1 + w) * np.pi * 2))
    vein = smooth(vein_w * 1.8, 0.0, v) * (0.35 + 0.65 * smooth(0.25, 0.6, noise(seed + 2, 1.4)))
    fine = smooth(vein_w * 0.6, 0.0, np.abs(np.sin((x * 4 - y * 3 + w * 2.3) * np.pi * 2))) * 0.55
    cloud = noise(seed + 3, 1.2)
    alb = rgb(base_c) * (0.9 + cloud[..., None] * 0.12)
    alb = mix(alb, rgb(vein_c), np.clip(vein + fine * 0.6, 0, 1))
    h = cloud * 0.0002
    rough = 0.12 + cloud * 0.08
    if check is not None:
        alb2 = rgb(check[0]) * (0.9 + cloud[..., None] * 0.15)
        alb2 = mix(alb2, rgb(check[1]), np.clip(vein + fine * 0.6, 0, 1))
        sq = ((np.floor(x * 2) + np.floor(y * 2)) % 2).astype(bool)
        alb = np.where(sq[..., None], alb2, alb)
        e = np.minimum(np.minimum((x * 2) % 1, 1 - (x * 2) % 1), np.minimum((y * 2) % 1, 1 - (y * 2) % 1))
        grout = smooth(0.0, 0.004, e)
        alb = mix(rgb(0x6a6660), alb, grout)
        h = h + grout * 0.0015
        rough = np.where(grout < 0.5, 0.8, rough)
    save(name, alb, h, rough, tile, 1.0, "мрамор" + (" в шахматку" if check else ""))


def damask(name, seed, bg, fg, tile=0.6, gloss=0.25):
    x, y = grid()
    # мотив: зеркальная «лилия» в ромбической сетке
    cx = ((x * 3) % 1.0) - 0.5
    cy = ((y * 3 + np.floor(x * 3) * 0.5) % 1.0) - 0.5
    ax = np.abs(cx)
    r = np.sqrt(ax ** 2 + cy ** 2)
    a = np.arctan2(cy, ax)
    petal = smooth(0.022, 0.0, np.abs(r - (0.26 + 0.06 * np.cos(a * 4) + 0.035 * np.sin(a * 7))))
    inner = smooth(0.016, 0.0, np.abs(r - (0.13 + 0.03 * np.cos(a * 6))))
    stem = smooth(0.012, 0.0, np.abs(ax - 0.03 * np.sin(cy * 22))) * smooth(0.46, 0.3, np.abs(cy))
    curl = smooth(0.012, 0.0, np.abs(np.sqrt((ax - 0.17) ** 2 + (cy + 0.12) ** 2) - 0.07))
    curl2 = smooth(0.012, 0.0, np.abs(np.sqrt((ax - 0.2) ** 2 + (cy - 0.16) ** 2) - 0.05))
    dot = smooth(0.035, 0.02, np.sqrt(ax ** 2 + (cy - 0.4) ** 2))
    motif = np.clip(petal + inner * 0.8 + stem + curl + curl2 + dot, 0, 1) * 0.75
    paper = noise(seed, 0.4, aniso=(1.0, 0.3))
    fade = noise(seed + 1, 1.8)
    alb = mix(rgb(bg), rgb(fg), motif) * (0.92 + paper[..., None] * 0.1) * (0.9 + fade[..., None] * 0.12)
    seam = smooth(0.0, 0.002, np.minimum(x, 1 - x))
    alb *= (0.85 + seam[..., None] * 0.15)
    h = motif * 0.0003 + paper * 0.0001
    rough = 0.75 - motif * gloss
    save(name, alb, h, rough, tile, 1.0, "обои с дамасским узором")


def metal_paint(name, seed, paint, tile=1.0):
    x, y = grid()
    chip = smooth(0.66, 0.7, noise(seed, 1.2))
    rust = noise(seed + 1, 0.8)
    pbase = noise(seed + 2, 1.0)
    alb = rgb(paint) * (0.85 + pbase[..., None] * 0.2)
    rc = mix(rgb(0x5a2e16), rgb(0x8a4a22), rust)
    alb = mix(alb, rc, chip)
    st = smooth(0.6, 0.9, noise(seed + 3, 1.5, aniso=(1.0, 6.0), lo=5.0))
    alb = mix(alb, rgb(0x4a3020), st * 0.5)
    h = (1 - chip) * 0.0004 + rust * chip * 0.0002
    rough = np.where(chip > 0.5, 0.9, 0.45 + pbase * 0.15)
    save(name, alb, h, rough, tile, 1.0, "крашеный металл со сколами и ржавчиной")


def paper(name, seed, color=0xefe8d8, tile=0.3, lines=False):
    x, y = grid()
    fib = noise(seed, 0.5, aniso=(1.0, 0.4))
    blot = noise(seed + 1, 1.8)
    alb = rgb(color) * (0.94 + fib[..., None] * 0.07) * (0.94 + blot[..., None] * 0.06)
    h = fib * 0.00003
    if lines:
        # «почерк»: строки неровных штрихов чернилами
        rows = 18
        ly = (y * rows) % 1.0
        row = np.floor(y * rows).astype(int)
        wav = np.sin(x * 260 + noise(seed + 2, 1.0) * 30) * 0.5 + 0.5
        pen = smooth(0.12, 0.04, np.abs(ly - 0.55 - (wav - 0.5) * 0.25)) * smooth(0.45, 0.5, noise(seed + 3, 0.6, aniso=(0.3, 1.0)))
        margin = (x > 0.08) & (x < 0.92) & (row > 1) & (row < rows - 2)
        ink = pen * margin
        alb = mix(alb, rgb(0x1f2a4a), ink * 0.85)
    rough = 0.9 + fib * 0.08
    save(name, alb, h, rough, tile, 1.0, "бумага" + (" с почерком" if lines else ""))


def cardboard(name, seed, tile=0.4):
    x, y = grid()
    fib = noise(seed, 0.5, aniso=(1.0, 0.2))
    spots = noise(seed + 1, 0.2) > 0.85
    alb = rgb(0x9a7a52) * (0.85 + fib[..., None] * 0.2)
    alb = np.where(spots[..., None], alb * 0.82, alb)
    h = fib * 0.0002
    rough = 0.92 + fib * 0.05
    save(name, alb, h, rough, tile, 1.0, "картон задника рамки")


def wood_varnish(name, seed, color_a, color_b, tile=0.6, rough_base=0.3):
    x, y = grid()
    warp = noise(seed, 1.6, aniso=(1.0, 0.2)) * 1.6
    rings = np.sin((y * 7 + warp) * np.pi * 2) * 0.5 + 0.5
    fib = noise(seed + 1, 1.0, aniso=(1.0, 0.04))
    g = np.clip(rings * 0.35 + fib * 0.65, 0, 1) ** 1.3
    alb = mix(rgb(color_a), rgb(color_b), g)
    pores = noise(seed + 2, 0.15, aniso=(1.0, 0.1)) > 0.8
    alb = np.where(pores[..., None], alb * 0.8, alb)
    h = g * 0.0002 - pores * 0.0001
    rough = rough_base + g * 0.08
    save(name, alb, h, rough, tile, 1.0, "лакированное дерево")


def fabric(name, seed, color, tile=0.25):
    x, y = grid()
    weave = (np.sin(x * N * np.pi / 4) * np.sin(y * N * np.pi / 4)) * 0.5 + 0.5
    fuzz = noise(seed, 0.4)
    blot = noise(seed + 1, 1.6)
    alb = rgb(color) * (0.72 + weave[..., None] * 0.22 + fuzz[..., None] * 0.12) * (0.88 + blot[..., None] * 0.18)
    h = weave * 0.0002
    rough = 0.95 - weave * 0.05
    save(name, alb, h, rough, tile, 1.0, "ткань")


def cloth(name, seed, kind, tile=0.12, color=0x8c8c8c):
    """Ткань одежды в нейтральном цвете (перекрашивается в игре): twill — шерсть костюма,
    tweed — твид «ёлочкой» с вкраплениями, cotton — хлопок рубашки."""
    x, y = grid()
    fuzz = noise(seed, 0.5)
    blot = noise(seed + 1, 1.7)
    if kind == "twill":
        t = 150
        w = 0.5 + 0.5 * np.sin(2 * np.pi * (x + y) * t)
        cross = 0.5 + 0.5 * np.sin(2 * np.pi * x * t * 2) * np.sin(2 * np.pi * y * t * 2)
        shade = 0.8 + w * 0.14 + cross * 0.05 + fuzz * 0.08
        h = w * 0.00015
        rough = 0.86 - w * 0.06
    elif kind == "tweed":
        t = 110
        band = (np.floor(x * 20) % 2) * 2 - 1
        w = 0.5 + 0.5 * np.sin(2 * np.pi * (x * t + band * y * t))
        fl = noise(seed + 2, 0.15)
        flecks = smooth(0.82, 0.9, fl) * 0.35 - smooth(0.82, 0.9, 1 - fl) * 0.25
        shade = 0.78 + w * 0.16 + fuzz * 0.1 + flecks
        h = w * 0.0002 + fuzz * 0.0001
        rough = 0.93 - w * 0.04
    else:
        t = 220
        w = (np.sin(2 * np.pi * x * t) * np.sin(2 * np.pi * y * t)) * 0.5 + 0.5
        shade = 0.86 + w * 0.08 + fuzz * 0.05
        h = w * 0.00008
        rough = 0.8 - w * 0.05
    alb = rgb(color) * (shade * (0.92 + blot * 0.1))[..., None]
    save(name, alb, h, rough, tile, 1.0, "ткань " + kind)


def leather(name, seed, color=0x8a8a8a, tile=0.2):
    x, y = grid()
    pores = noise(seed, 0.2)
    grain = noise(seed + 1, 0.8)
    crease = smooth(0.0, 0.02, np.abs(noise(seed + 2, 1.4, aniso=(1.0, 0.25)) - 0.5))
    shade = 0.82 + grain * 0.12 - (1 - crease) * 0.1 - smooth(0.75, 0.85, pores) * 0.08
    alb = rgb(color) * shade[..., None]
    h = grain * 0.0002 - smooth(0.75, 0.85, pores) * 0.0002 - (1 - crease) * 0.0003
    rough = 0.42 + grain * 0.15 + (1 - crease) * 0.15
    save(name, alb, h, rough, tile, 1.0, "кожа")


SETS = {    "brick_red": lambda: brick("brick_red", 11, [0x8e3b26, 0x9a4a2c, 0x7a3220, 0xa45534, 0x6e2c1c, 0x87422c], 0xb8ae9c),
    "brick_soot": lambda: brick("brick_soot", 23, [0x6a3424, 0x5a2c20, 0x74402c, 0x4e2a1e, 0x623222], 0x8a8478, soot=0.8),
    "brick_yellow": lambda: brick("brick_yellow", 31, [0xb89a6a, 0xc4a878, 0xa88a5e, 0xbfa070, 0x9a8058], 0xa8a090),
    "stucco_beige": lambda: stucco("stucco_beige", 41, 0xcbb894),
    "stucco_grey": lambda: stucco("stucco_grey", 43, 0x8f8c86, stains=0.9),
    "plaster_int": lambda: stucco("plaster_int", 47, 0xe9e6df, tile=2.4, cracks=0.25, stains=0.25, smooth_k=0.5),
    "stone_plinth": lambda: stone_blocks("stone_plinth", 51),
    "concrete": lambda: concrete("concrete", 61),
    "asphalt": lambda: asphalt("asphalt", 71),
    "sidewalk": lambda: sidewalk("sidewalk", 81),
    "roof_tar": lambda: roof_tar("roof_tar", 91),
    "wood_floor": lambda: planks("wood_floor", 101, [0x8a5a34, 0x9a6a3e, 0x7a4c2a, 0xa27242, 0x6e4426]),
    "wood_floor_dark": lambda: planks("wood_floor_dark", 103, [0x3e2c21, 0x46322a, 0x382820, 0x4a3428], varnish=0.25),
    "marble_white": lambda: marble("marble_white", 111, 0xe8e4dc, 0x8a8680),
    "marble_check": lambda: marble("marble_check", 113, 0xe6e2da, 0x8f8a84, tile=2.0, check=(0x141416, 0xb8b4ac)),
    "wallpaper_cream": lambda: damask("wallpaper_cream", 121, 0xd9c7a0, 0xbfa46a),
    "wallpaper_green": lambda: damask("wallpaper_green", 123, 0x22332c, 0x34493e, gloss=0.35),
    "wallpaper_beige": lambda: damask("wallpaper_beige", 125, 0xd8ccb2, 0xc9b996, gloss=0.1),
    "metal_paint": lambda: metal_paint("metal_paint", 131, 0x1e2422),
    "metal_red": lambda: metal_paint("metal_red", 133, 0x7a1c16),
    "metal_green": lambda: metal_paint("metal_green", 135, 0x1c2b24),
    "terracotta": lambda: stucco("terracotta", 137, 0x9a5236, tile=0.5, cracks=0.2, stains=0.4),
    "wood_dark": lambda: wood_varnish("wood_dark", 141, 0x2a1810, 0x4a2c1a),
    "wood_frame": lambda: wood_varnish("wood_frame", 143, 0x3a2414, 0x6a4424, tile=0.3, rough_base=0.22),
    "paper": lambda: paper("paper", 151),
    "paper_letter": lambda: paper("paper_letter", 153, lines=True, tile=0.21),
    "cardboard": lambda: cardboard("cardboard", 161),
    "fabric_red": lambda: fabric("fabric_red", 171, 0x7a1f24),
    "cloth_wool": lambda: cloth("cloth_wool", 181, "twill", 0.12),
    "cloth_tweed": lambda: cloth("cloth_tweed", 183, "tweed", 0.16),
    "cloth_cotton": lambda: cloth("cloth_cotton", 185, "cotton", 0.08, 0xb4b4b4),
    "leather": lambda: leather("leather", 187),
}


def contact_sheet(names):
    th = 192
    cols = 6
    rows = (len(names) + cols - 1) // cols
    sheet = Image.new("RGB", (cols * th, rows * (th + 18)), (20, 20, 22))
    from PIL import ImageDraw
    d = ImageDraw.Draw(sheet)
    for i, nme in enumerate(names):
        im = Image.open(os.path.join(OUT, nme + "_albedo.png")).resize((th, th))
        x, y = (i % cols) * th, (i // cols) * (th + 18)
        sheet.paste(im, (x, y))
        d.text((x + 4, y + th + 2), nme, fill=(220, 220, 210))
    sheet.save(os.path.join(OUT, "_sheet.png"))


if __name__ == "__main__":
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    mpath = os.path.join(OUT, "manifest.json")
    if os.path.exists(mpath):
        MANIFEST.update(json.load(open(mpath, encoding="utf-8")))
    for nme, fn in SETS.items():
        if args and nme not in args:
            continue
        fn()
    with open(mpath, "w", encoding="utf-8") as f:
        json.dump(MANIFEST, f, ensure_ascii=False, indent=1)
    if "--sheet" in sys.argv:
        contact_sheet([k for k in SETS if k in MANIFEST])
        print("лист:", os.path.join(OUT, "_sheet.png"))
