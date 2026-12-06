"""Обработка снимков фотостудии (tools/photo_studio.gd) под старые фото, афишу и портрет маслом.

python tools/photo_post.py <папка с mom.png gromov.png actors.png patron.png>
→ textures/photos/{mom,gromov,poster}.png, textures/paintings/patron.jpg, models/kit/tex/photo_mom.png
"""
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageEnhance, ImageFilter, ImageFont, ImageOps

HERE = os.path.dirname(os.path.abspath(__file__))
PROJ = os.path.normpath(os.path.join(HERE, ".."))
rng = np.random.default_rng(11)


def grain(img, amount=14):
    a = np.asarray(img, dtype=np.float64)
    n = rng.normal(0, amount, a.shape[:2])[..., None]
    return Image.fromarray(np.clip(a + n, 0, 255).astype(np.uint8))


def vignette(img, strength=0.55):
    w, h = img.size
    yy, xx = np.mgrid[0:h, 0:w]
    r = np.sqrt(((xx - w / 2) / (w / 2)) ** 2 + ((yy - h / 2) / (h / 2)) ** 2)
    k = np.clip(1.0 - strength * (r ** 2.2) * 0.5, 0.0, 1.0)
    a = np.asarray(img, dtype=np.float64) * k[..., None]
    return Image.fromarray(np.clip(a, 0, 255).astype(np.uint8))


def old_photo(src, size, tone=(112, 84, 56)):
    im = Image.open(src).convert("RGB")
    im = ImageOps.fit(im, size, Image.LANCZOS)
    g = ImageOps.grayscale(im)
    g = ImageEnhance.Contrast(g).enhance(1.15)
    sep = ImageOps.colorize(g, black=(28, 20, 14), white=(236, 222, 196), mid=tone)
    sep = sep.filter(ImageFilter.GaussianBlur(0.8))
    sep = grain(sep, 10)
    sep = vignette(sep, 0.6)
    # царапины и пыль
    d = ImageDraw.Draw(sep)
    for _ in range(14):
        x = int(rng.integers(0, size[0]))
        y = int(rng.integers(0, size[1]))
        d.line((x, y, x + int(rng.integers(-30, 30)), y + int(rng.integers(20, 120))), fill=(226, 214, 190), width=1)
    # белое поле фотобумаги
    bw = int(min(size) * 0.05)
    out = Image.new("RGB", (size[0] + bw * 2, size[1] + bw * 2), (232, 224, 206))
    out.paste(sep, (bw, bw))
    return grain(out, 4)


def poster(src, size=(840, 1200)):
    W, H = size
    base = np.ones((H, W, 3)) * np.array([214, 200, 166], dtype=np.float64)
    base *= (0.92 + 0.08 * rng.random((H, W)))[..., None]
    img = Image.fromarray(base.astype(np.uint8))
    d = ImageDraw.Draw(img)
    serif = "C:/Windows/Fonts/georgiab.ttf" if os.path.exists("C:/Windows/Fonts/georgiab.ttf") else "C:/Windows/Fonts/timesbd.ttf"
    serif_r = "C:/Windows/Fonts/georgia.ttf" if os.path.exists("C:/Windows/Fonts/georgia.ttf") else "C:/Windows/Fonts/times.ttf"
    # красная плашка с названием театра
    d.rectangle((40, 50, W - 40, 190), fill=(132, 30, 24))
    f1 = ImageFont.truetype(serif, 74)
    t = "ТЕАТР «ЛУЧ»"
    d.text(((W - d.textlength(t, font=f1)) / 2, 78), t, font=f1, fill=(240, 222, 178))
    # актёры: двухцветная «литография»
    act = Image.open(src).convert("RGB")
    act = ImageOps.fit(act, (W - 120, int((W - 120) * 0.72)), Image.LANCZOS)
    g = ImageEnhance.Contrast(ImageOps.grayscale(act)).enhance(1.5)
    g = g.point(lambda v: 0 if v < 50 else (110 if v < 120 else (190 if v < 190 else 255)))
    duo = ImageOps.colorize(g, black=(36, 24, 20), white=(214, 200, 166), mid=(150, 70, 50))
    img.paste(duo, (60, 230))
    y = 230 + duo.size[1] + 40
    f2 = ImageFont.truetype(serif, 82)
    t2 = "БУРЯ В СТАКАНЕ"
    d.text(((W - d.textlength(t2, font=f2)) / 2, y), t2, font=f2, fill=(70, 22, 18))
    f3 = ImageFont.truetype(serif_r, 34)
    t3 = "комедия в трёх действиях"
    d.text(((W - d.textlength(t3, font=f3)) / 2, y + 100), t3, font=f3, fill=(60, 48, 36))
    f4 = ImageFont.truetype(serif_r, 28)
    t4 = "в ролях: Г. Сомов и П. Лыков"
    d.text(((W - d.textlength(t4, font=f4)) / 2, y + 150), t4, font=f4, fill=(60, 48, 36))
    img = img.filter(ImageFilter.GaussianBlur(0.6))
    img = vignette(grain(img, 9), 0.5)
    return img


def oil(src, size=(900, 1200)):
    im = Image.open(src).convert("RGB")
    im = ImageOps.fit(im, size, Image.LANCZOS)
    for _ in range(3):
        im = im.filter(ImageFilter.ModeFilter(7))
    im = im.filter(ImageFilter.SMOOTH_MORE)
    im = ImageEnhance.Color(im).enhance(0.85)
    a = np.asarray(im, dtype=np.float64)
    # фактура холста: диагональное плетение
    yy, xx = np.mgrid[0:size[1], 0:size[0]]
    weave = (np.sin(xx * 1.6) * np.sin(yy * 1.6)) * 7 + rng.normal(0, 4, (size[1], size[0]))
    a = a * np.array([1.05, 0.98, 0.86]) + weave[..., None]
    return vignette(Image.fromarray(np.clip(a, 0, 255).astype(np.uint8)), 0.7)


def main():
    src = sys.argv[1]
    out = os.path.join(PROJ, "textures", "photos")
    os.makedirs(out, exist_ok=True)
    mom = old_photo(os.path.join(src, "mom.png"), (600, 800))
    mom.save(os.path.join(out, "mom.png"))
    # рамка из кита берёт фото отсюда (600×800)
    mom.resize((600, 800), Image.LANCZOS).save(os.path.join(PROJ, "models", "kit", "tex", "photo_mom.png"))
    mom.resize((600, 800), Image.LANCZOS).save(os.path.join(PROJ, "textures", "photo_mom.png"))
    old_photo(os.path.join(src, "gromov.png"), (800, 600), (104, 88, 66)).save(os.path.join(out, "gromov.png"))
    if os.path.exists(os.path.join(src, "sem_son.png")):
        old_photo(os.path.join(src, "sem_son.png"), (800, 600), (120, 92, 60)).save(os.path.join(out, "sem_son.png"))
    poster(os.path.join(src, "actors.png")).save(os.path.join(out, "poster.png"))
    oil(os.path.join(src, "patron.png")).save(os.path.join(PROJ, "textures", "paintings", "patron.jpg"), quality=90)
    print("OK")


if __name__ == "__main__":
    main()
