"""Подмена процедурных текстур textures/<set>_{albedo,normal,rough}.png фото-текстурами Poly Haven.

Берёт assets/ph/textures/<id>/{diff,nor,arm}.jpg, ужимает до 1024, пишет под старыми именами,
обновляет textures/manifest.json: tile_m = реальный размер образца (из API), avg = средний цвет (для Kit.tinted).
Старые файлы один раз копируются в assets_src/textures_v1/.
"""
import json
import os
import shutil
import urllib.request

from PIL import Image
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
PROJ = os.path.normpath(os.path.join(HERE, ".."))
TEX = os.path.join(PROJ, "textures")
SRC = os.path.join(PROJ, "assets", "ph", "textures")
BACK = os.path.join(PROJ, "assets_src", "textures_v1")
SIZE = 1024

MAP = {
    "brick_red": "red_brick_03",
    "brick_soot": "dark_brick_wall",
    "brick_yellow": "yellow_brick",
    "stucco_beige": "beige_wall_001",
    "stucco_grey": "grey_plaster",
    "plaster_int": "painted_plaster_wall",
    "stone_plinth": "stone_brick_wall_001",
    "concrete": "concrete_wall_003",
    "asphalt": "asphalt_02",
    "sidewalk": "square_concrete_pavers",
    "roof_tar": "bitumen",
    "wood_floor": "wood_floor_worn",
    "wood_floor_dark": "old_wooden_floor_02",
    "marble_white": "marble_01",
    "wood_dark": "dark_wood",
    "wood_frame": "wood_table_001",
    "leather": "brown_leather",
    "fabric_red": "velour_velvet",
    "cloth_wool": "poly_wool_herringbone",
    "cloth_cotton": "cotton_jersey",
    "metal_green": "green_metal_rust",
    "metal_red": "rusty_painted_metal",
}


def dims(aid):
    req = urllib.request.Request(f"https://api.polyhaven.com/info/{aid}", headers={"User-Agent": "na-vershine-student-game/1.0"})
    d = json.loads(urllib.request.urlopen(req, timeout=30).read())
    dm = d.get("dimensions") or [2000, 2000]
    return max(dm) / 1000.0


def lin_avg(img):
    a = np.asarray(img.convert("RGB").resize((128, 128)), dtype=np.float64) / 255.0
    lin = np.where(a <= 0.04045, a / 12.92, ((a + 0.055) / 1.055) ** 2.4)
    return [round(float(x), 3) for x in lin.reshape(-1, 3).mean(0)]


def main():
    os.makedirs(BACK, exist_ok=True)
    with open(os.path.join(TEX, "manifest.json"), encoding="utf8") as f:
        man = json.load(f)
    for tset, aid in MAP.items():
        d = os.path.join(SRC, aid)
        if not os.path.isdir(d):
            print("нет", aid)
            continue
        for suf in ("albedo", "normal", "rough"):
            p = os.path.join(TEX, f"{tset}_{suf}.png")
            b = os.path.join(BACK, f"{tset}_{suf}.png")
            if os.path.exists(p) and not os.path.exists(b):
                shutil.copy2(p, b)
        alb = Image.open(os.path.join(d, "diff.jpg")).convert("RGB").resize((SIZE, SIZE), Image.LANCZOS)
        nor = Image.open(os.path.join(d, "nor.jpg")).convert("RGB").resize((SIZE, SIZE), Image.LANCZOS)
        arm = Image.open(os.path.join(d, "arm.jpg")).convert("RGB").resize((SIZE, SIZE), Image.LANCZOS)
        rough = arm.split()[1]
        alb.save(os.path.join(TEX, f"{tset}_albedo.png"), optimize=True)
        nor.save(os.path.join(TEX, f"{tset}_normal.png"), optimize=True)
        rough.convert("RGB").save(os.path.join(TEX, f"{tset}_rough.png"), optimize=True)
        tile = dims(aid)
        e = man.get(tset, {})
        if "tile_m_v1" not in e and "tile_m" in e:
            e["tile_m_v1"] = e["tile_m"]
        e["tile_m"] = tile
        e["avg"] = lin_avg(alb)
        e["source"] = f"Poly Haven: {aid} (CC0)"
        man[tset] = e
        print(f"{tset:16s} <- {aid:24s} {tile:.2f} м  avg={e['avg']}")
    with open(os.path.join(TEX, "manifest.json"), "w", encoding="utf8") as f:
        json.dump(man, f, ensure_ascii=False, indent=1)
    gd = os.path.join(PROJ, "assets_src", ".gdignore")
    if not os.path.exists(gd):
        open(gd, "w").close()


if __name__ == "__main__":
    main()
