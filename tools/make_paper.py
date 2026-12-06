"""Реалистичная бумага для записок и писем → textures/paper/.

sheet.png      — лист для крупного показа (фон окна чтения): волокна, пятна, сгиб, неровные края с прозрачностью.
note_face.png  — та же бумага с машинописными строками — для 3D-модели сложенной записки.
letter_face.png — бумага с рукописными строками — для письма мамы.

python tools/make_paper.py
"""
import os
import random

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.normpath(os.path.join(HERE, "..", "textures", "paper"))
W, H = 1024, 1400
rng = np.random.default_rng(7)
random.seed(7)


def noise(w, h, scale, octaves=4):
    out = np.zeros((h, w))
    amp = 1.0
    for o in range(octaves):
        s = max(1, int(scale / (2 ** o)))
        small = rng.random((h // s + 2, w // s + 2))
        img = Image.fromarray((small * 255).astype(np.uint8)).resize((w + s * 2, h + s * 2), Image.BICUBIC)
        out += np.asarray(img, dtype=np.float64)[:h, :w] / 255.0 * amp
        amp *= 0.5
    return out / out.max()


def paper(w, h, tone=(232, 222, 198)):
    base = np.ones((h, w, 3)) * np.array(tone, dtype=np.float64)
    # крупная неровность тона и желтизна к краям
    n = noise(w, h, 260)
    base *= (0.93 + 0.1 * n)[..., None]
    yy, xx = np.mgrid[0:h, 0:w]
    d = np.minimum(np.minimum(xx, w - 1 - xx) / w, np.minimum(yy, h - 1 - yy) / h)
    edge = np.clip(1.0 - d * 9.0, 0.0, 1.0) ** 2
    base[..., 0] -= edge * 18
    base[..., 1] -= edge * 30
    base[..., 2] -= edge * 52
    # волокна
    fib = noise(w, h, 3, 2)
    base *= (0.965 + 0.05 * fib)[..., None]
    # пятна
    for _ in range(3):
        cx, cy, r = rng.integers(0, w), rng.integers(0, h), rng.integers(40, 160)
        m = np.exp(-(((xx - cx) ** 2 + (yy - cy) ** 2) / (2.0 * r * r)))
        ring = np.exp(-(((np.sqrt((xx - cx) ** 2 + (yy - cy) ** 2) - r) ** 2) / (2.0 * 6.0 ** 2)))
        base[..., 0] -= (m * 6 + ring * 3)
        base[..., 1] -= (m * 10 + ring * 5)
        base[..., 2] -= (m * 18 + ring * 8)
    # сгиб посередине: тень и блик
    fy = h // 2
    for dy in range(-14, 15):
        k = np.exp(-(dy * dy) / 30.0)
        base[fy + dy, :, :] *= (1.0 - 0.10 * k) if dy > 0 else (1.0 + 0.04 * k)
    img = Image.fromarray(np.clip(base, 0, 255).astype(np.uint8), "RGB").convert("RGBA")
    # неровный край: альфа с рваной кромкой
    a = np.ones((h, w)) * 255
    jag = noise(w, h, 18, 3)
    border = 10 + (jag * 12).astype(int)
    a[(xx < border) | (xx > w - 1 - border) | (yy < border) | (yy > h - 1 - border)] = 0
    img.putalpha(Image.fromarray(a.astype(np.uint8)).filter(ImageFilter.GaussianBlur(1.2)))
    return img


TYPED = [
    "Завтра. Мой офис. Сорок второй этаж.",
    "",
    "Работа для человека, который",
    "не задаёт вопросов.",
    "",
    "Последнее дело — и вы наверху.",
    "",
    "                               — П.",
]


def typed_text(img, lines, size=34, x0=110, y0=150, step=58):
    d = ImageDraw.Draw(img)
    f = ImageFont.truetype("C:/Windows/Fonts/cour.ttf", size)
    for i, ln in enumerate(lines):
        x = x0
        for ch in ln:
            # машинка: каждая буква с разной силой удара и чуть пляшет по высоте
            ink = int(rng.integers(12, 45))
            dy = int(rng.integers(-1, 2))
            d.text((x, y0 + i * step + dy), ch, font=f, fill=(ink, ink - 6, ink + 10, int(rng.integers(200, 250))))
            x += f.getlength(ch)
    return img


def hand_text(img, lines, size=40, x0=100, y0=150, step=64):
    d = ImageDraw.Draw(img)
    f = ImageFont.truetype("C:/Windows/Fonts/segoesc.ttf", size)
    for i, ln in enumerate(lines):
        d.text((x0 + int(rng.integers(-6, 6)), y0 + i * step), ln, font=f, fill=(34, 32, 78, 225))
    return img


def main():
    os.makedirs(OUT, exist_ok=True)
    sheet = paper(W, H)
    sheet.save(os.path.join(OUT, "sheet.png"))
    note = typed_text(paper(W, H, (236, 228, 206)), TYPED)
    note.save(os.path.join(OUT, "note_face.png"))
    letter = hand_text(paper(W, H, (230, 218, 190)), ["Сынок,", "", "если ты читаешь это — значит,", "ты всё-таки вернулся домой.", "", "Не ищи лёгких денег.", "", "                     Мама"])
    letter.save(os.path.join(OUT, "letter_face.png"))
    print("OK", OUT)


if __name__ == "__main__":
    main()
