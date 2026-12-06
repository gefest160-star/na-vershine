"""Скачивание ассетов Poly Haven (CC0): модели glTF, PBR-текстуры, HDRI.

python tools/fetch_polyhaven.py models WoodenChair_01 Sofa_01 ... [--res 1k] [--dry]
python tools/fetch_polyhaven.py textures brick_wall_001 ... [--res 1k]
python tools/fetch_polyhaven.py hdris moonless_golf ... [--res 1k]

Складывает в assets/ph/<тип>/<id>/. Уже скачанные файлы (по размеру) пропускает.
"""
import json
import os
import sys
import time
import urllib.request

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "ph")
UA = {"User-Agent": "na-vershine-student-game/1.0"}


def get(url, tries=4):
    for k in range(tries):
        try:
            req = urllib.request.Request(url, headers=UA)
            with urllib.request.urlopen(req, timeout=60) as r:
                return r.read()
        except Exception as e:
            if k == tries - 1:
                raise
            time.sleep(2 + k * 3)


def save(url, path, size=None):
    if os.path.exists(path) and (size is None or os.path.getsize(path) == size):
        return 0
    os.makedirs(os.path.dirname(path), exist_ok=True)
    data = get(url)
    with open(path, "wb") as f:
        f.write(data)
    return len(data)


def plan_model(aid, files, res):
    g = files["gltf"].get(res) or files["gltf"]["1k"]
    g = g["gltf"]
    out = [(g["url"], f"{aid}.gltf", g.get("size"))]
    for rel, inc in g["include"].items():
        out.append((inc["url"], rel, inc.get("size")))
    return out


def plan_texture(aid, files, res):
    out = []
    for key, name in [("Diffuse", "diff"), ("nor_gl", "nor"), ("arm", "arm"), ("Rough", "rough"), ("AO", "ao"), ("Displacement", "disp")]:
        if key in files and res in files[key]:
            f = files[key][res].get("jpg") or files[key][res].get("png")
            if f:
                ext = f["url"].rsplit(".", 1)[-1]
                out.append((f["url"], f"{name}.{ext}", f.get("size")))
    if any(n.startswith("arm") for _, n, _ in out):
        out = [o for o in out if not o[1].startswith(("rough", "ao"))]
    return [o for o in out if not o[1].startswith("disp")]


def plan_hdri(aid, files, res):
    f = files["hdri"][res]["hdr"]
    return [(f["url"], f"{aid}.hdr", f.get("size"))]


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    res = "1k"
    if "--res" in sys.argv:
        res = sys.argv[sys.argv.index("--res") + 1]
        args = [a for a in args if a != res]
    dry = "--dry" in sys.argv
    kind, ids = args[0], args[1:]
    planner = {"models": plan_model, "textures": plan_texture, "hdris": plan_hdri}[kind]
    total = 0
    for aid in ids:
        try:
            files = json.loads(get(f"https://api.polyhaven.com/files/{aid}"))
            plan = planner(aid, files, res)
        except Exception as e:
            print(f"!! {aid}: {e}")
            continue
        sz = sum(s or 0 for _, _, s in plan)
        total += sz
        print(f"{aid}: {len(plan)} файлов, {sz / 1e6:.1f} МБ")
        if dry:
            continue
        for url, rel, size in plan:
            try:
                save(url, os.path.join(ROOT, kind, aid, rel), size)
            except Exception as e:
                print(f"   !! {rel}: {e}")
    print(f"ИТОГО: {total / 1e6:.1f} МБ")


if __name__ == "__main__":
    main()
