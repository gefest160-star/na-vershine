"""Логотип игры «На вершине»: ар-деко эмблема — небоскрёб в золотом круге, на шпиле крошечный человек,
за башней лучи, сквозь всё идёт дождь. Рисуется крупно и уменьшается (сглаживание). -> ui/logo.png"""
import math
import os
import random

from PIL import Image, ImageChops, ImageDraw, ImageFilter

S = 4096                      # рабочий размер, итог 1024
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "ui", "logo.png")
GOLD = (232, 191, 112, 255)
GOLD_D = (170, 128, 62, 255)
INK = (14, 14, 18, 255)
C = S // 2
R = int(S * 0.44)


def main():
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    # тёмный диск
    d.ellipse([C - R, C - R, C + R, C + R], fill=(10, 10, 14, 235))
    # лучи из-за шпиля
    rays = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    rd = ImageDraw.Draw(rays)
    top = (C, int(C - R * 0.62))
    for i in range(23):
        a = math.pi * (0.06 + 0.88 * i / 22)
        L = R * 1.4
        w = 0.022
        p1 = (top[0] + math.cos(a - w) * L, top[1] - math.sin(a - w) * L * -1)
        p2 = (top[0] + math.cos(a + w) * L, top[1] - math.sin(a + w) * L * -1)
        p1 = (top[0] - math.cos(a - w) * L, top[1] - math.sin(a - w) * L)
        p2 = (top[0] - math.cos(a + w) * L, top[1] - math.sin(a + w) * L)
        rd.polygon([top, p1, p2], fill=(232, 191, 112, 70 if i % 2 == 0 else 35))
    mask = Image.new("L", (S, S), 0)
    ImageDraw.Draw(mask).ellipse([C - R, C - R, C + R, C + R], fill=255)
    img.paste(rays, (0, 0), Image.composite(rays, Image.new("RGBA", (S, S)), mask).split()[3])
    d = ImageDraw.Draw(img)
    # башня ступенями
    base_y = C + int(R * 0.93)
    tiers = [(0.40, 0.35), (0.31, 0.12), (0.22, -0.12), (0.14, -0.33), (0.08, -0.47)]
    prev_top = base_y
    boxes = []
    for half_w, top_k in tiers:
        x0, x1 = C - int(R * half_w), C + int(R * half_w)
        y0 = C + int(R * top_k)
        boxes.append((x0, y0, x1, prev_top))
        prev_top = y0
    for (x0, y0, x1, y1) in boxes:
        d.rectangle([x0, y0, x1, y1 + 4], fill=INK, outline=GOLD, width=int(S * 0.006))
    # шпиль
    sx = C
    sy0 = boxes[-1][1]
    sy1 = C - int(R * 0.62)
    d.polygon([(sx - int(R * 0.035), sy0), (sx + int(R * 0.035), sy0), (sx, sy1)], fill=GOLD)
    # окна: вертикальные полосы ар-деко и редкие горящие окна
    rnd = random.Random(7)
    for (x0, y0, x1, y1) in boxes[:4]:
        cols = max(2, int((x1 - x0) / (R * 0.075)))
        for ci in range(cols):
            cx = x0 + (ci + 0.5) * (x1 - x0) / cols
            d.line([(cx, y0 + R * 0.04), (cx, y1 - R * 0.02)], fill=(60, 52, 40, 255), width=int(S * 0.004))
            yy = y0 + R * 0.06
            while yy < y1 - R * 0.05:
                if rnd.random() < 0.18:
                    d.rectangle([cx - R * 0.012, yy, cx + R * 0.012, yy + R * 0.03], fill=(250, 214, 140, 255))
                yy += R * 0.055
    # человек на вершине шпиля
    hx, hy = sx, sy1 - int(R * 0.005)
    u = R * 0.0105
    d.ellipse([hx - 1.6 * u, hy - 11.5 * u, hx + 1.6 * u, hy - 8.3 * u], fill=GOLD)        # голова
    d.polygon([(hx - 2.4 * u, hy - 8.0 * u), (hx + 2.4 * u, hy - 8.0 * u), (hx + 1.6 * u, hy - 3.6 * u), (hx - 1.6 * u, hy - 3.6 * u)], fill=GOLD)
    d.line([(hx - 0.9 * u, hy - 3.8 * u), (hx - 1.2 * u, hy)], fill=GOLD, width=int(1.3 * u))
    d.line([(hx + 0.9 * u, hy - 3.8 * u), (hx + 1.2 * u, hy)], fill=GOLD, width=int(1.3 * u))
    d.line([(hx - 2.2 * u, hy - 7.6 * u), (hx - 3.6 * u, hy - 4.2 * u)], fill=GOLD, width=int(1.0 * u))
    d.line([(hx + 2.2 * u, hy - 7.6 * u), (hx + 3.6 * u, hy - 4.2 * u)], fill=GOLD, width=int(1.0 * u))
    # дождь внутри круга
    rain = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    rd = ImageDraw.Draw(rain)
    for _ in range(420):
        x = rnd.uniform(C - R, C + R)
        y = rnd.uniform(C - R, C + R)
        L = rnd.uniform(R * 0.03, R * 0.08)
        rd.line([(x, y), (x - L * 0.25, y + L)], fill=(200, 210, 230, rnd.randint(40, 95)), width=int(S * 0.0016))
    img.paste(rain, (0, 0), Image.composite(rain, Image.new("RGBA", (S, S)), mask).split()[3])
    img.putalpha(ImageChops.multiply(img.split()[3], mask))      # всё, что вылезло за круг, — обрезать
    d = ImageDraw.Draw(img)
    # двойное кольцо и засечки
    w = int(S * 0.012)
    d.ellipse([C - R, C - R, C + R, C + R], outline=GOLD, width=w)
    r2 = R - int(S * 0.03)
    d.ellipse([C - r2, C - r2, C + r2, C + r2], outline=GOLD_D, width=int(S * 0.004))
    for i in range(48):
        a = 2 * math.pi * i / 48
        p1 = (C + math.cos(a) * (R + S * 0.012), C + math.sin(a) * (R + S * 0.012))
        p2 = (C + math.cos(a) * (R + S * 0.028), C + math.sin(a) * (R + S * 0.028))
        d.line([p1, p2], fill=GOLD, width=int(S * 0.004))
    out = img.resize((1024, 1024), Image.LANCZOS)
    out.save(OUT)
    print("логотип ->", OUT)


if __name__ == "__main__":
    main()
