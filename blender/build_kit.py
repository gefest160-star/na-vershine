# -*- coding: utf-8 -*-
"""
Модульный кит «На вершине»: фасады, кровля, улица, предметы. Строится целиком кодом.

    blender --background --python blender/build_kit.py -- [--no-export] [--no-render]

Результат:
  blender/na_vershine_kit.blend     — файл для оценки: сцены «Улица — день», «Улица — ночь»,
                                      «Каталог модулей», «Фото с мамой»; свободная камера (Shift+`).
  models/kit/<имя>.gltf (+ .bin, tex/) — модули для Godot; models/kit/kit_manifest.json — что ожидать
                                      при импорте (размеры, треугольники, материалы) для проверки.
  textures/photo_mom.png            — «старая фотография» для рамки (рендерится здесь же).

Соглашения модулей (метры, Blender: Z вверх; в Godot Y вверх, ось -Y Blender = +Z Godot):
  * пролёт фасада W = 2.7 м (3 тайла кирпича), этаж H = 3.6 м (4 тайла), толщина стены T = 0.45 м;
  * внешняя плоскость фасада — y = 0, лицом к -Y; стена уходит в +Y (внутрь здания);
  * начало координат модуля — середина нижнего края внешней плоскости.
"""
import bpy
import bmesh
import json
import math
import os
import sys
from math import sin, cos, pi, radians
from mathutils import Vector, Matrix

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
TEX = os.path.join(ROOT, "textures")
KIT_OUT = os.path.join(ROOT, "models", "kit")
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []

W, H, T = 2.7, 3.6, 0.45
MANIFEST_TEX = json.load(open(os.path.join(TEX, "manifest.json"), encoding="utf-8"))


# ============================ МАТЕРИАЛЫ ============================
MATS = {}


def _img(path, noncolor):
    img = bpy.data.images.load(path, check_existing=True)
    if noncolor:
        img.colorspace_settings.name = "Non-Color"
    return img


def mat_tex(name, tset, tint=None, rough_mul=1.0, normal_k=1.0, emit=None, metallic=0.0, tile=None):
    """Материал PBR из набора textures/<tset>_*.png. tile (u, v) — размер тайла в метрах для UV."""
    if name in MATS:
        return MATS[name]
    m = bpy.data.materials.new(name)
    nt = m.node_tree
    if nt is None:
        m.use_nodes = True
        nt = m.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    out = next(n for n in nt.nodes if n.type == "OUTPUT_MATERIAL")
    rel = lambda suf: os.path.join(TEX, "%s_%s.png" % (tset, suf))
    ia = nt.nodes.new("ShaderNodeTexImage")
    ia.image = _img(rel("albedo"), False)
    ia.location = (-700, 300)
    if tint is not None:
        mx = nt.nodes.new("ShaderNodeMix")
        mx.data_type = "RGBA"
        mx.blend_type = "MULTIPLY"
        mx.inputs[0].default_value = 1.0
        nt.links.new(ia.outputs["Color"], mx.inputs[6])
        mx.inputs[7].default_value = (tint[0], tint[1], tint[2], 1.0)
        nt.links.new(mx.outputs[2], bsdf.inputs["Base Color"])
    else:
        nt.links.new(ia.outputs["Color"], bsdf.inputs["Base Color"])
    ir = nt.nodes.new("ShaderNodeTexImage")
    ir.image = _img(rel("rough"), True)
    ir.location = (-700, 0)
    nt.links.new(ir.outputs["Color"], bsdf.inputs["Roughness"])
    inn = nt.nodes.new("ShaderNodeTexImage")
    inn.image = _img(rel("normal"), True)
    inn.location = (-700, -300)
    nm = nt.nodes.new("ShaderNodeNormalMap")
    nm.inputs["Strength"].default_value = normal_k
    nm.location = (-400, -300)
    nt.links.new(inn.outputs["Color"], nm.inputs["Color"])
    nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
    bsdf.inputs["Metallic"].default_value = metallic
    if emit is not None:
        bsdf.inputs["Emission Color"].default_value = (emit[0], emit[1], emit[2], 1)
        bsdf.inputs["Emission Strength"].default_value = emit[3]
    m["tile"] = tile or (MANIFEST_TEX[tset]["tile_m"], MANIFEST_TEX[tset]["tile_m"])
    m["tset"] = tset
    MATS[name] = m
    return m


def mat_flat(name, rgb, rough=0.5, metallic=0.0, alpha=1.0, emit=None, transmission=0.0):
    if name in MATS:
        return MATS[name]
    m = bpy.data.materials.new(name)
    nt = m.node_tree
    if nt is None:
        m.use_nodes = True
        nt = m.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = (rgb[0], rgb[1], rgb[2], 1)
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metallic
    if alpha < 1.0:
        bsdf.inputs["Alpha"].default_value = alpha
        for attr, val in (("surface_render_method", "BLENDED"), ("blend_method", "BLEND")):
            try:
                setattr(m, attr, val)
            except Exception:
                pass
    if emit is not None:
        bsdf.inputs["Emission Color"].default_value = (emit[0], emit[1], emit[2], 1)
        bsdf.inputs["Emission Strength"].default_value = emit[3]
    m.diffuse_color = (rgb[0], rgb[1], rgb[2], alpha)
    m["tile"] = (1.0, 1.0)
    MATS[name] = m
    return m


def mat_image(name, path, rough=0.4):
    """Материал с картинкой, натянутой на UV 0..1 (фотография)."""
    m = bpy.data.materials.new(name)
    nt = m.node_tree
    if nt is None:
        m.use_nodes = True
        nt = m.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    ia = nt.nodes.new("ShaderNodeTexImage")
    ia.image = _img(path, False)
    nt.links.new(ia.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = rough
    m["tile"] = (0.0, 0.0)          # 0 = UV задаются вручную
    m.use_backface_culling = True
    MATS[name] = m
    return m


def make_materials():
    def per(tset, span_u, span_v):
        """Эффективный тайл: целое число повторов на пролёт модуля — без швов между модулями."""
        t = MANIFEST_TEX[tset]["tile_m"]
        return (span_u / max(1, round(span_u / t)), span_v / max(1, round(span_v / t)))
    M = {}
    M["brick"] = mat_tex("M_Brick_Red", "brick_red", tile=per("brick_red", W, H))
    M["brick_y"] = mat_tex("M_Brick_Yellow", "brick_yellow", tile=per("brick_yellow", W, H))
    M["brick_soot"] = mat_tex("M_Brick_Soot", "brick_soot", tile=per("brick_soot", W, H))
    M["stone"] = mat_tex("M_Stone_Plinth", "stone_plinth", tile=per("stone_plinth", W, 1.2))
    M["trim"] = mat_tex("M_Stone_Trim", "concrete", tint=(1.0, 0.95, 0.86), tile=per("concrete", W, 1.0))
    M["concrete"] = mat_tex("M_Concrete", "concrete")
    M["stucco"] = mat_tex("M_Stucco", "stucco_beige")
    M["roof"] = mat_tex("M_Roof_Tar", "roof_tar")
    M["asphalt"] = mat_tex("M_Asphalt", "asphalt")
    M["sidewalk"] = mat_tex("M_Sidewalk", "sidewalk")
    M["paint"] = mat_tex("M_Window_Paint", "metal_paint", tint=(1.25, 1.15, 1.0), tile=(0.5, 0.5))
    M["iron"] = mat_tex("M_Iron_Black", "metal_paint", metallic=0.3)
    M["iron_green"] = mat_tex("M_Iron_Green", "metal_green", metallic=0.3)
    M["iron_red"] = mat_tex("M_Iron_Red", "metal_red", metallic=0.2)
    M["wood_door"] = mat_tex("M_Wood_Door", "wood_dark")
    M["wood_tank"] = mat_tex("M_Wood_Weathered", "wood_floor_dark", tint=(1.3, 1.25, 1.15), tile=(1.2, 1.2))
    M["wood_tank"]["swap"] = True
    M["terracotta"] = mat_tex("M_Terracotta", "terracotta")
    M["glass"] = mat_flat("M_Glass_Window", (0.05, 0.07, 0.09), rough=0.06, metallic=0.2, alpha=0.82)
    M["glass_shop"] = mat_flat("M_Glass_Shop", (0.06, 0.08, 0.1), rough=0.04, metallic=0.1, alpha=0.55)
    M["brass"] = mat_flat("M_Brass", (0.78, 0.6, 0.3), rough=0.28, metallic=1.0)
    M["lamp_glass"] = mat_flat("M_Lamp_Glass", (1.0, 0.86, 0.6), rough=0.2, emit=(1.0, 0.78, 0.48, 6.0))
    M["frame_wood"] = mat_tex("M_Frame_Wood", "wood_frame", tile=(0.12, 0.12))
    M["photo_glass"] = mat_flat("M_Photo_Glass", (0.02, 0.02, 0.02), rough=0.03, alpha=0.14)
    M["mat_board"] = mat_tex("M_Mat_Board", "paper", tint=(1.0, 0.99, 0.96))
    M["cardboard"] = mat_tex("M_Cardboard", "cardboard")
    M["clip"] = mat_flat("M_Clip_Metal", (0.62, 0.62, 0.6), rough=0.35, metallic=1.0)
    M["note_out"] = mat_tex("M_Note_Paper", "paper")
    M["note_in"] = mat_tex("M_Note_Letter", "paper_letter", tile=(0.0, 0.0))
    M["table"] = mat_tex("M_Table_Wood", "wood_dark")
    M["fabric"] = mat_tex("M_Fabric_Red", "fabric_red")
    # Непрозрачные материалы односторонние: в glTF уходит doubleSided=false, Godot не рисует задние грани.
    for k, m in M.items():
        if k not in ("glass", "glass_shop", "photo_glass"):
            m.use_backface_culling = True
    return M


# ============================ ГЕОМЕТРИЯ ============================
class Builder:
    """Собирает один меш: боксы, цилиндры, протяжки профилей; материал на каждую грань."""

    def __init__(self, name):
        self.name = name
        self.bm = bmesh.new()
        self.mats = []

    def mi(self, mat):
        if mat not in self.mats:
            self.mats.append(mat)
        return self.mats.index(mat)

    def box(self, x0, x1, y0, y1, z0, z1, mat):
        bm = self.bm
        if x1 < x0:
            x0, x1 = x1, x0
        if y1 < y0:
            y0, y1 = y1, y0
        if z1 < z0:
            z0, z1 = z1, z0
        v = [bm.verts.new(p) for p in ((x0, y0, z0), (x1, y0, z0), (x1, y1, z0), (x0, y1, z0),
                                        (x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1))]
        k = self.mi(mat)
        for f in ((0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)):
            face = bm.faces.new([v[i] for i in f])
            face.material_index = k

    def poly_prism(self, pts, z0, z1, mat, axis="z"):
        """Призма по контуру в плоскости (для axis=z — XY; для axis=y — XZ, выдавливание по Y)."""
        bm = self.bm
        k = self.mi(mat)
        def P(a, b, c):
            return (a, b, c) if axis == "z" else ((a, c, b) if axis == "y" else (c, a, b))
        v0 = [bm.verts.new(P(x, y, z0)) for x, y in pts]
        v1 = [bm.verts.new(P(x, y, z1)) for x, y in pts]
        n = len(pts)
        for i in range(n):
            j = (i + 1) % n
            bm.faces.new((v0[i], v0[j], v1[j], v1[i])).material_index = k
        bm.faces.new(v1).material_index = k
        bm.faces.new(list(reversed(v0))).material_index = k

    def cyl(self, r, z0, z1, mat, seg=16, cx=0.0, cy=0.0, r2=None, axis="z", caps=True):
        bm = self.bm
        k = self.mi(mat)
        r2 = r if r2 is None else r2
        def P(a, b, c):
            if axis == "z":
                return (cx + a, cy + b, c)
            if axis == "x":
                return (c, cx + a, cy + b)
            return (cx + a, c, cy + b)
        b0 = [bm.verts.new(P(r * cos(2 * pi * i / seg), r * sin(2 * pi * i / seg), z0)) for i in range(seg)]
        b1 = [bm.verts.new(P(r2 * cos(2 * pi * i / seg), r2 * sin(2 * pi * i / seg), z1)) for i in range(seg)] if r2 > 1e-6 else None
        if b1 is None:
            tip = bm.verts.new(P(0, 0, z1))
            for i in range(seg):
                bm.faces.new((b0[i], b0[(i + 1) % seg], tip)).material_index = k
        else:
            for i in range(seg):
                j = (i + 1) % seg
                bm.faces.new((b0[i], b0[j], b1[j], b1[i])).material_index = k
            if caps:
                bm.faces.new(b1).material_index = k
        if caps:
            bm.faces.new(list(reversed(b0))).material_index = k

    def sphere(self, r, center, mat, scale=(1.0, 1.0, 1.0), seg=20, rings=12):
        m4 = Matrix.Translation(center) @ Matrix.Diagonal((scale[0], scale[1], scale[2], 1.0))
        res = bmesh.ops.create_uvsphere(self.bm, u_segments=seg, v_segments=rings, radius=r, matrix=m4)
        k = self.mi(mat)
        faces = set()
        for v in res["verts"]:
            faces.update(v.link_faces)
        for fc in faces:
            fc.material_index = k

    def sweep(self, prof, path, mat, closed=False):
        """Протяжка профиля [(d, h)] вдоль ломаной path [(x, y)] с усовым срезом в углах.
        d — вынос наружу (вправо от направления пути), h — высота (Z)."""
        bm = self.bm
        k = self.mi(mat)
        n = len(path)
        def seg_normal(a, b):
            dx, dy = b[0] - a[0], b[1] - a[1]
            ln = math.hypot(dx, dy)
            return (dy / ln, -dx / ln)
        rings = []
        for i in range(n):
            if closed:
                n1 = seg_normal(path[i - 1], path[i])
                n2 = seg_normal(path[i], path[(i + 1) % n])
            else:
                n1 = seg_normal(path[max(0, i - 1)], path[max(1, i)]) if i > 0 else seg_normal(path[0], path[1])
                n2 = seg_normal(path[i], path[i + 1]) if i < n - 1 else n1
            mx, my = n1[0] + n2[0], n1[1] + n2[1]
            ml = math.hypot(mx, my)
            mx, my = mx / ml, my / ml
            sc = 1.0 / max(0.2, mx * n1[0] + my * n1[1])
            rings.append([bm.verts.new((path[i][0] + mx * sc * d, path[i][1] + my * sc * d, h)) for d, h in prof])
        m = len(prof)
        for i in range(n if closed else n - 1):
            a, b = rings[i], rings[(i + 1) % n]
            for j in range(m):
                j2 = (j + 1) % m
                bm.faces.new((a[j], b[j], b[j2], a[j2])).material_index = k
        if not closed:
            bm.faces.new(list(reversed(rings[0]))).material_index = k
            bm.faces.new(rings[-1]).material_index = k

    def transform(self, mat4):
        bmesh.ops.transform(self.bm, matrix=mat4, verts=self.bm.verts[:])

    def finish(self, coll, loc=(0, 0, 0), smooth_angle=30.0):
        bm = self.bm
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        uv = bm.loops.layers.uv.new("UVMap")
        for f in bm.faces:
            mat = self.mats[f.material_index]
            tu, tv = mat.get("tile", (1.0, 1.0))
            if tu <= 0:
                continue                                   # UV будут заданы отдельно
            nx, ny, nz = abs(f.normal.x), abs(f.normal.y), abs(f.normal.z)
            for lp in f.loops:
                c = lp.vert.co
                if nz >= nx and nz >= ny:
                    u, v = c.x, c.y
                elif nx >= ny:
                    u, v = c.y, c.z
                else:
                    u, v = c.x, c.z
                if mat.get("swap"):
                    u, v = v, u
                lp[uv].uv = (u / tu, v / tv)
        for f in bm.faces:
            f.smooth = True
        for e in bm.edges:
            if len(e.link_faces) == 2:
                e.smooth = e.calc_face_angle(0.0) < radians(smooth_angle)
            else:
                e.smooth = False
        me = bpy.data.meshes.new(self.name)
        bm.to_mesh(me)
        bm.free()
        for m in self.mats:
            me.materials.append(m)
        ob = bpy.data.objects.new(self.name, me)
        coll.objects.link(ob)
        ob.location = loc
        return ob


# ============================ МОДУЛИ ФАСАДА ============================
def window_parts(b, M, ox0, ox1, sill, top, inset=0.14, sashes=True):
    """Окно в проёме: рама, двустворчатые подъёмные створки 6/6, стекло, каменный подоконник и перемычка."""
    fw = 0.07
    y0, y1 = inset, inset + 0.08
    b.box(ox0, ox0 + fw, y0, y1, sill, top, M["paint"])
    b.box(ox1 - fw, ox1, y0, y1, sill, top, M["paint"])
    b.box(ox0, ox1, y0, y1, top - fw, top, M["paint"])
    b.box(ox0, ox1, y0 - 0.02, y1, sill, sill + 0.05, M["paint"])
    if sashes:
        mid = (sill + top) / 2
        for (z0, z1, ya, yb) in ((mid - 0.02, top - fw, y0 + 0.005, y0 + 0.04), (sill + 0.05, mid + 0.02, y0 + 0.042, y0 + 0.075)):
            sw = 0.045
            b.box(ox0 + fw, ox0 + fw + sw, ya, yb, z0, z1, M["paint"])
            b.box(ox1 - fw - sw, ox1 - fw, ya, yb, z0, z1, M["paint"])
            b.box(ox0 + fw, ox1 - fw, ya, yb, z0, z0 + sw, M["paint"])
            b.box(ox0 + fw, ox1 - fw, ya, yb, z1 - sw, z1, M["paint"])
            gx0, gx1 = ox0 + fw + sw, ox1 - fw - sw
            gz0, gz1 = z0 + sw, z1 - sw
            for k in (1, 2):
                xm = gx0 + (gx1 - gx0) * k / 3
                b.box(xm - 0.012, xm + 0.012, ya + 0.005, yb - 0.005, gz0, gz1, M["paint"])
            zm = (gz0 + gz1) / 2
            b.box(gx0, gx1, ya + 0.005, yb - 0.005, zm - 0.012, zm + 0.012, M["paint"])
            b.box(gx0, gx1, (ya + yb) / 2 - 0.003, (ya + yb) / 2 + 0.003, gz0, gz1, M["glass"])
    # подоконник с выносом и перемычка с замковым камнем
    b.box(ox0 - 0.08, ox1 + 0.08, -0.07, inset, sill - 0.08, sill, M["trim"])
    b.box(ox0 - 0.12, ox1 + 0.12, -0.025, 0.05, top, top + 0.26, M["trim"])
    cx = (ox0 + ox1) / 2
    b.poly_prism([(cx - 0.11, top - 0.04), (cx + 0.11, top - 0.04), (cx + 0.15, top + 0.32), (cx - 0.15, top + 0.32)], -0.06, 0.02, M["trim"], axis="y")


def wall_with_opening(b, mat, ox0, ox1, oz0, oz1, x0=-W / 2, x1=W / 2, z0=0.0, z1=H, t=T):
    if ox0 > x0:
        b.box(x0, ox0, 0, t, z0, z1, mat)
    if ox1 < x1:
        b.box(ox1, x1, 0, t, z0, z1, mat)
    if oz0 > z0:
        b.box(ox0, ox1, 0, t, z0, oz0, mat)
    if oz1 < z1:
        b.box(ox0, ox1, 0, t, oz1, z1, mat)


def mod_facade_window(coll, M, wall="brick", name="facade_window"):
    b = Builder(name)
    ox0, ox1, sill, top = -0.65, 0.65, 0.9, 2.85
    wall_with_opening(b, M[wall], ox0, ox1, sill, top)
    window_parts(b, M, ox0, ox1, sill, top)
    return b.finish(coll)


def mod_facade_blank(coll, M, wall="brick", name="facade_blank"):
    b = Builder(name)
    b.box(-W / 2, W / 2, 0, T, 0, H, M[wall])
    # глухая «заложенная» ниша, чтобы стена не была пустой
    b.box(-0.55, 0.55, -0.0, 0.06, 1.0, 2.75, M[wall])
    b.box(-0.6, 0.6, -0.03, 0.02, 2.75, 2.9, M["trim"])
    return b.finish(coll)


def mod_entrance(coll, M, name="facade_entrance"):
    b = Builder(name)
    ox0, ox1, top = -0.85, 0.85, 3.05
    wall_with_opening(b, M["brick"], ox0, ox1, 0.0, top)
    # двустворчатая дверь с филёнками и фрамугой
    dy0, dy1 = 0.2, 0.26
    b.box(ox0, ox0 + 0.08, dy0 - 0.02, dy1 + 0.02, 0, top, M["wood_door"])
    b.box(ox1 - 0.08, ox1, dy0 - 0.02, dy1 + 0.02, 0, top, M["wood_door"])
    b.box(ox0, ox1, dy0 - 0.02, dy1 + 0.02, 2.45, 2.55, M["wood_door"])
    for sx0, sx1 in ((ox0 + 0.08, -0.01), (0.01, ox1 - 0.08)):
        b.box(sx0, sx1, dy0, dy1, 0.0, 2.45, M["wood_door"])
        cxp = (sx0 + sx1) / 2
        for z0, z1 in ((0.25, 1.05), (1.25, 2.25)):
            b.box(cxp - 0.27, cxp + 0.27, dy0 - 0.015, dy0, z0, z1, M["wood_door"])
        b.box(cxp + (0.28 if sx0 < 0 else -0.28) - 0.012, cxp + (0.28 if sx0 < 0 else -0.28) + 0.012, dy0 - 0.06, dy0, 1.0, 1.25, M["brass"])
    b.box(ox0 + 0.08, ox1 - 0.08, 0.22, 0.225, 2.55, top - 0.05, M["glass"])
    # каменный портал: пилястры и антаблемент
    for sx in (-1, 1):
        x = sx * 1.02
        b.box(x - 0.14, x + 0.14, -0.08, 0.02, 0.0, 3.1, M["trim"])
        b.box(x - 0.18, x + 0.18, -0.1, 0.02, 0.0, 0.35, M["trim"])
    b.box(-1.25, 1.25, -0.14, 0.02, 3.1, 3.3, M["trim"])
    b.box(-1.32, 1.32, -0.2, 0.02, 3.3, 3.42, M["trim"])
    # ступени наружу
    for i in range(3):
        b.box(-1.2 + i * 0.05, 1.2 - i * 0.05, -0.32 * (3 - i), 0.0, -0.17 * (3 - i), -0.17 * (2 - i), M["trim"])
    return b.finish(coll)


def mod_storefront(coll, M, name="facade_storefront"):
    b = Builder(name)
    ox0, ox1, z0, z1 = -1.15, 1.15, 0.55, 2.75
    wall_with_opening(b, M["brick"], ox0, ox1, 0.0, z1)
    b.box(ox0, ox1, 0.05, 0.3, 0.0, z0, M["wood_door"])                   # цоколь витрины
    b.box(ox0 + 0.05, ox1 - 0.05, 0.03, 0.05, 0.08, z0 - 0.08, M["wood_door"])
    fy0, fy1 = 0.12, 0.18
    for x in (ox0, ox1 - 0.06, -0.03):
        b.box(x, x + 0.06, fy0, fy1, z0, z1, M["brass"])
    b.box(ox0, ox1, fy0, fy1, z0, z0 + 0.05, M["brass"])
    b.box(ox0, ox1, fy0, fy1, z1 - 0.05, z1, M["brass"])
    b.box(ox0 + 0.06, ox1 - 0.06, 0.145, 0.15, z0 + 0.05, z1 - 0.05, M["glass_shop"])
    # вывеска-фриз над витриной
    b.box(-W / 2, W / 2, -0.12, 0.02, z1, z1 + 0.6, M["wood_door"])
    b.box(-W / 2 + 0.08, W / 2 - 0.08, -0.14, -0.12, z1 + 0.08, z1 + 0.52, M["wood_door"])
    b.box(-W / 2, W / 2, -0.2, 0.02, z1 + 0.6, z1 + 0.68, M["trim"])
    return b.finish(coll)


def mod_corner(coll, M, wall="brick", name="corner"):
    """Угловой столб T x T с рустованными камнями (квадрами) на двух внешних гранях."""
    b = Builder(name)
    b.box(0, T, 0, T, 0, H, M[wall])
    n = 12
    for i in range(n):
        z0 = i * H / n
        z1 = z0 + H / n - 0.02
        long_ = i % 2 == 0
        b.box(-0.025, 0.45 if long_ else 0.3, -0.025, 0.0, z0 + 0.01, z1, M["trim"])
        b.box(-0.025, 0.0, -0.025, 0.3 if long_ else 0.45, z0 + 0.01, z1, M["trim"])
    return b.finish(coll)


PROF_CORNICE = [(0.0, 0.0), (0.08, 0.0), (0.08, 0.06), (0.12, 0.1), (0.14, 0.18), (0.24, 0.2), (0.24, 0.26),
                (0.3, 0.3), (0.42, 0.42), (0.46, 0.46), (0.46, 0.56), (0.0, 0.56)]
PROF_BELT = [(0.0, 0.0), (0.05, 0.0), (0.07, 0.03), (0.07, 0.12), (0.05, 0.15), (0.0, 0.15)]


def mod_cornice(coll, M, name="cornice", corner=False):
    b = Builder(name)
    if corner:
        b.sweep(PROF_CORNICE, [(0.0, T), (0.0, 0.0), (T, 0.0)], M["trim"])
    else:
        b.sweep(PROF_CORNICE, [(-W / 2, 0.0), (W / 2, 0.0)], M["trim"])
        for i in range(18):                                 # зубчики-дентикулы
            x = -W / 2 + 0.075 + i * W / 18
            b.box(x - 0.035, x + 0.035, -0.22, -0.08, 0.1, 0.18, M["trim"])
    return b.finish(coll)


def mod_belt(coll, M, name="belt", corner=False):
    b = Builder(name)
    if corner:
        b.sweep(PROF_BELT, [(0.0, T), (0.0, 0.0), (T, 0.0)], M["trim"])
    else:
        b.sweep(PROF_BELT, [(-W / 2, 0.0), (W / 2, 0.0)], M["trim"])
    return b.finish(coll)


def mod_plinth(coll, M, name="plinth", corner=False):
    b = Builder(name)
    prof = [(0.0, 0.0), (0.07, 0.0), (0.07, 0.8), (0.03, 0.9), (0.0, 0.9)]
    if corner:
        b.sweep(prof, [(0.0, T), (0.0, 0.0), (T, 0.0)], M["stone"])
    else:
        b.sweep(prof, [(-W / 2, 0.0), (W / 2, 0.0)], M["stone"])
    return b.finish(coll)


def mod_parapet(coll, M, name="parapet", corner=False):
    b = Builder(name)
    if corner:
        b.box(0, 0.35, 0, T, 0, 0.9, M["brick"])
        b.box(0, T, 0, 0.35, 0, 0.9, M["brick"])
        b.box(-0.05, 0.4, -0.05, T, 0.9, 1.0, M["trim"])
        b.box(-0.05, T, -0.05, 0.4, 0.9, 1.0, M["trim"])
    else:
        b.box(-W / 2, W / 2, 0, 0.35, 0, 0.9, M["brick"])
        b.box(-W / 2, W / 2, -0.05, 0.4, 0.9, 1.0, M["trim"])
    return b.finish(coll)


def mod_fire_escape(coll, M, name="fire_escape"):
    """Пожарная лестница на один этаж: площадка у окна и марш вниз к площадке нижнего этажа."""
    b = Builder(name)
    iron = M["iron"]
    d = 1.1
    pz = 0.0
    b.box(-W / 2, W / 2, -d, -0.02, pz - 0.04, pz, iron)              # рама площадки
    for i in range(int(W / 0.09)):
        x = -W / 2 + 0.045 + i * 0.09
        b.box(x - 0.012, x + 0.012, -d + 0.03, -0.05, pz - 0.035, pz + 0.004, iron)
    # перила: стойки, поручень, балясины
    for x in (-W / 2, -W / 4, 0.0, W / 4, W / 2):
        b.box(x - 0.02, x + 0.02, -d - 0.02, -d + 0.02, pz, pz + 1.0, iron)
    for y in (-d,):
        b.box(-W / 2, W / 2, y - 0.025, y + 0.025, pz + 0.97, pz + 1.0, iron)
        b.box(-W / 2, W / 2, y - 0.015, y + 0.015, pz + 0.45, pz + 0.47, iron)
    for x in (-W / 2, W / 2):
        b.box(x - 0.025, x + 0.025, -d, 0.0, pz + 0.97, pz + 1.0, iron)
        b.box(x - 0.015, x + 0.015, -d, 0.0, pz + 0.45, pz + 0.47, iron)
    for i in range(int(W / 0.12)):
        x = -W / 2 + 0.06 + i * 0.12
        b.box(x - 0.007, x + 0.007, -d - 0.007, -d + 0.007, pz, pz + 0.97, iron)
    # кронштейны к стене
    for x in (-W / 2 + 0.2, W / 2 - 0.2):
        b.poly_prism([(-0.0, pz - 0.04), (-d + 0.1, pz - 0.04), (-0.0, pz - 0.75)], x - 0.02, x + 0.02, iron, axis="x")
    # марш вниз: тетивы и ступени
    sx0, sx1 = -W / 2 + 0.35, W / 2 - 0.55
    sy0, sy1 = -d + 0.12, -d + 0.62
    steps = 12
    for y in (sy0, sy1):
        b.poly_prism([(sx0, pz), (sx0 + 0.08, pz), (sx1 + 0.08, pz - H + 0.04), (sx1, pz - H + 0.04)], y - 0.012, y + 0.012, iron, axis="y")
    for i in range(1, steps):
        t = i / steps
        x = sx0 + (sx1 - sx0) * t
        z = pz - H * t
        b.box(x - 0.02, x + 0.16, sy0, sy1, z - 0.015, z + 0.005, iron)
    for y in (sy0,):
        b.poly_prism([(sx0, pz + 0.9), (sx0 + 0.03, pz + 0.9), (sx1 + 0.03, pz - H + 0.94), (sx1, pz - H + 0.94)], y - 0.012, y + 0.012, iron, axis="y")
    return b.finish(coll)


def mod_water_tower(coll, M, name="water_tower"):
    b = Builder(name)
    r, h0, h1 = 1.6, 3.0, 6.2
    b.cyl(r, h0, h1, M["wood_tank"], seg=28)
    for z in (h0 + 0.35, h0 + 1.3, h0 + 2.3, h1 - 0.25):
        b.cyl(r + 0.025, z, z + 0.06, M["iron"], seg=28)
    b.cyl(r + 0.12, h1, h1 + 1.1, M["iron"], seg=28, r2=0.05)
    b.cyl(0.05, h1 + 1.05, h1 + 1.5, M["iron"], seg=8)
    b.cyl(r + 0.2, h0 - 0.12, h0, M["wood_tank"], seg=28)
    for a in (45, 135, 225, 315):
        x, y = cos(radians(a)) * r * 0.78, sin(radians(a)) * r * 0.78
        b.box(x - 0.09, x + 0.09, y - 0.09, y + 0.09, 0, h0 - 0.12, M["iron"])
    s = r * 0.78
    for (ax, ay, bx, by) in ((-s, -s, s, -s), (s, -s, s, s), (s, s, -s, s), (-s, s, -s, -s)):
        dx, dy = bx - ax, by - ay
        ln = math.hypot(dx, dy)
        nx, ny = -dy / ln * 0.02, dx / ln * 0.02
        for (za, zb) in ((0.2, h0 - 0.4), (h0 - 0.4, 0.2)):
            b.poly_prism([(0.0, za), (ln, zb), (ln, zb + 0.07), (0.0, za + 0.07)], -0.015, 0.015, M["iron"], axis="y") if False else None
        # раскосы — тонкие наклонные бруски (поворачиваем вручную)
        for (za, zb) in ((0.25, h0 - 0.45), (h0 - 0.45, 0.25)):
            p0 = Vector((ax, ay, za))
            p1 = Vector((bx, by, zb))
            _beam(b, p0, p1, 0.035, M["iron"])
    for i in range(int((h1 + 0.1) / 0.32)):                   # лестница
        z = 0.2 + i * 0.32
        b.box(r + 0.25, r + 0.28, -0.22, 0.22, z, z + 0.03, M["iron"]) if z < h1 else None
    b.box(r + 0.24, r + 0.29, -0.25, -0.22, 0.0, h1 + 0.4, M["iron"])
    b.box(r + 0.24, r + 0.29, 0.22, 0.25, 0.0, h1 + 0.4, M["iron"])
    return b.finish(coll)


def _beam(b, p0, p1, t, mat):
    """Брус квадратного сечения t между точками p0 и p1."""
    d = p1 - p0
    ln = d.length
    zax = d.normalized()
    up = Vector((0, 0, 1)) if abs(zax.z) < 0.95 else Vector((1, 0, 0))
    xax = up.cross(zax).normalized()
    yax = zax.cross(xax)
    bm = b.bm
    k = b.mi(mat)
    corners = []
    for z in (0.0, ln):
        for (sx, sy) in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
            corners.append(bm.verts.new(p0 + xax * sx * t / 2 + yax * sy * t / 2 + zax * z))
    for f in ((0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)):
        bm.faces.new([corners[i] for i in f]).material_index = k


def mod_chimney(coll, M, name="chimney"):
    b = Builder(name)
    b.box(-0.45, 0.45, -0.3, 0.3, 0, 1.7, M["brick_soot"])
    b.box(-0.52, 0.52, -0.37, 0.37, 1.7, 1.82, M["trim"])
    for x in (-0.2, 0.2):
        b.cyl(0.11, 1.82, 2.25, M["terracotta"], seg=12, cx=x, r2=0.09)
        b.cyl(0.12, 2.25, 2.3, M["terracotta"], seg=12, cx=x)
    return b.finish(coll)


def mod_streetlamp(coll, M, name="streetlamp"):
    b = Builder(name)
    g = M["iron_green"]
    b.cyl(0.26, 0.0, 0.12, g, seg=8)
    b.cyl(0.2, 0.12, 0.7, g, seg=8, r2=0.12)
    b.cyl(0.13, 0.7, 0.78, g, seg=12)
    b.cyl(0.07, 0.78, 3.9, g, seg=12, r2=0.055)
    for z in (1.6, 3.0):
        b.cyl(0.085, z, z + 0.06, g, seg=12)
    b.cyl(0.08, 3.9, 4.0, g, seg=12)
    # фонарь-«шестигранник»
    z0, z1 = 4.05, 4.65
    b.cyl(0.13, 4.0, z0, g, seg=6, r2=0.18)
    b.cyl(0.17, z0, z1, M["lamp_glass"], seg=6, r2=0.22)
    for i in range(6):
        a = 2 * pi * i / 6
        p0 = Vector((cos(a) * 0.175, sin(a) * 0.175, z0))
        p1 = Vector((cos(a) * 0.225, sin(a) * 0.225, z1))
        _beam(b, p0, p1, 0.02, g)
    b.cyl(0.25, z1, z1 + 0.06, g, seg=6)
    b.cyl(0.24, z1 + 0.06, z1 + 0.3, g, seg=6, r2=0.03)
    b.cyl(0.03, z1 + 0.3, z1 + 0.42, g, seg=6, r2=0.0)
    return b.finish(coll)


def mod_hydrant(coll, M, name="hydrant"):
    b = Builder(name)
    r = M["iron_red"]
    b.cyl(0.16, 0.0, 0.06, r, seg=12)
    b.cyl(0.11, 0.06, 0.62, r, seg=12)
    b.cyl(0.13, 0.62, 0.68, r, seg=12)
    b.cyl(0.12, 0.68, 0.78, r, seg=12, r2=0.06)
    b.cyl(0.03, 0.78, 0.84, r, seg=5)
    for ax, cx in (("x", 1), ("x", -1)):
        b.cyl(0.05, 0.0, 0.2 * cx, r, seg=10, cx=0.0, cy=0.45, axis="x")
    b.cyl(0.065, 0.0, -0.2, r, seg=10, cx=0.0, cy=0.4, axis="y")
    return b.finish(coll)


def mod_curb(coll, M, name="curb"):
    b = Builder(name)
    b.poly_prism([(0.0, -0.3), (0.3, -0.3), (0.3, 0.12), (0.26, 0.15), (0.0, 0.15)], -W / 2, W / 2, M["concrete"], axis="x")
    return b.finish(coll)


# ============================ ФОТОГРАФИЯ В РАМКЕ ============================
def render_photo(path):
    """Сцена-«фотография»: мама и сын у школы в день выпуска. Рендер в цвете, затем сепия и зерно."""
    sc = bpy.data.scenes.new("Служебная — съёмка фото")
    coll = bpy.data.collections.new("_photo")
    sc.collection.children.link(coll)
    M = {}
    def flat(n, c, r=0.6):
        return mat_flat("_ph_" + n, c, rough=r)
    sky = flat("sky", (0.75, 0.8, 0.85))
    brick = MATS["M_Brick_Red"]
    trim = MATS["M_Stone_Trim"]
    # фон: школа (кирпичная стена с окнами), деревья
    for i, kind in enumerate(("facade_window_yellow", "facade_window_yellow", "facade_entrance", "facade_window_yellow", "facade_window_yellow")):
        for fl in range(2):
            k2 = kind if fl == 0 else "facade_window_yellow"
            kit_instance(k2, coll, ((i - 2) * W + 0.6, 2.4, 0.5 + fl * H))
    bb = Builder("_school")
    bb.box(-8, 8, 2.4, 3.5, 0.0, 0.5, MATS["M_Stone_Plinth"])
    bb.box(-8, 8, -6, 2.4, -0.05, 0.0, MATS["M_Sidewalk"])
    bb.finish(coll)
    tb = Builder("_trees")
    leaf = flat("leaf", (0.3, 0.4, 0.22), 0.8)
    for x in (-3.0, 3.2):
        tb.cyl(0.09, 0.0, 1.8, flat("trunk", (0.25, 0.18, 0.12)), seg=8, cx=x, cy=1.8)
        for k, (dx, dz, rr) in enumerate(((0, 2.4, 0.9), (0.5, 2.0, 0.6), (-0.5, 2.1, 0.65))):
            tb.cyl(rr, dz - rr, dz + rr, leaf, seg=10, cx=x + dx, cy=1.8, r2=rr * 0.2)
    tb.finish(coll)
    # фигуры: мама и сын-выпускник, чуть повёрнуты друг к другу
    skin = flat("skin", (0.86, 0.68, 0.55), 0.5)
    dress = flat("dress", (0.32, 0.34, 0.46), 0.7)
    suit = flat("suit", (0.13, 0.14, 0.16), 0.55)
    shirt = flat("shirt", (0.93, 0.93, 0.91), 0.6)
    hair_m = flat("hairm", (0.24, 0.16, 0.1), 0.65)
    hair_s = flat("hairs", (0.16, 0.11, 0.07), 0.65)
    ribbon = flat("ribbon", (0.55, 0.12, 0.12), 0.6)
    paperm = flat("paperm", (0.95, 0.93, 0.86), 0.7)
    hb = Builder("_people")
    # мама
    mx = -0.3
    hb.cyl(0.28, 0.02, 0.95, dress, seg=24, cx=mx, r2=0.15)
    hb.cyl(0.15, 0.95, 1.12, dress, seg=24, cx=mx, r2=0.13)
    hb.cyl(0.13, 1.12, 1.4, dress, seg=24, cx=mx, r2=0.17)
    hb.sphere(0.17, (mx, 0.0, 1.38), dress, scale=(1.0, 0.65, 0.45))
    hb.cyl(0.045, 1.42, 1.53, skin, seg=12, cx=mx)
    hb.sphere(0.1, (mx, 0.0, 1.62), skin, scale=(0.92, 0.98, 1.1))
    hb.sphere(0.108, (mx, 0.022, 1.655), hair_m, scale=(0.98, 1.0, 1.02))
    hb.sphere(0.055, (mx, 0.07, 1.73), hair_m)
    _beam(hb, Vector((mx - 0.17, 0.0, 1.38)), Vector((mx - 0.2, -0.02, 0.98)), 0.065, dress)
    hb.sphere(0.04, (mx - 0.2, -0.02, 0.95), skin)
    _beam(hb, Vector((mx + 0.17, 0.0, 1.38)), Vector((0.3 - 0.05, 0.05, 1.42)), 0.06, dress)
    hb.sphere(0.04, (0.3 + 0.12, 0.05, 1.45), skin)
    _beam(hb, Vector((0.3 - 0.05, 0.05, 1.42)), Vector((0.3 + 0.12, 0.05, 1.45)), 0.05, dress)
    # сын
    sx = 0.3
    for dx in (-0.09, 0.09):
        hb.cyl(0.065, 0.06, 0.92, suit, seg=12, cx=sx + dx)
        hb.box(sx + dx - 0.06, sx + dx + 0.06, -0.12, 0.05, 0.0, 0.07, flat("shoes", (0.05, 0.05, 0.05), 0.3))
    hb.cyl(0.19, 0.9, 1.15, suit, seg=24, cx=sx, r2=0.2)
    hb.cyl(0.2, 1.15, 1.48, suit, seg=24, cx=sx, r2=0.23)
    hb.sphere(0.23, (sx, 0.0, 1.47), suit, scale=(1.0, 0.6, 0.35))
    hb.poly_prism([(sx - 0.07, 1.48), (sx + 0.07, 1.48), (sx, 1.2)], -0.205, -0.19, shirt, axis="y")
    hb.poly_prism([(sx - 0.016, 1.45), (sx + 0.016, 1.45), (sx + 0.022, 1.25), (sx, 1.21), (sx - 0.022, 1.25)], -0.212, -0.206, ribbon, axis="y")
    hb.cyl(0.05, 1.5, 1.6, skin, seg=12, cx=sx)
    hb.sphere(0.105, (sx, 0.0, 1.7), skin, scale=(0.9, 0.98, 1.12))
    hb.sphere(0.11, (sx, 0.02, 1.745), hair_s, scale=(1.0, 1.0, 0.75))
    _beam(hb, Vector((sx - 0.21, 0.0, 1.44)), Vector((sx - 0.24, -0.02, 1.0)), 0.075, suit)
    hb.sphere(0.042, (sx - 0.24, -0.02, 0.97), skin)
    _beam(hb, Vector((sx + 0.21, 0.0, 1.44)), Vector((sx + 0.27, -0.12, 1.12)), 0.075, suit)
    hb.sphere(0.042, (sx + 0.27, -0.15, 1.1), skin)
    hb.cyl(0.028, -0.12, 0.12, paperm, seg=12, cx=sx + 0.27, cy=1.1, axis="x")
    hb.cyl(0.031, -0.015, 0.015, ribbon, seg=12, cx=sx + 0.27, cy=1.1, axis="x")
    hb.finish(coll, smooth_angle=60)    # свет и камера
    sun = bpy.data.lights.new("_sun", "SUN")
    sun.energy = 3.5
    so = bpy.data.objects.new("_sun", sun)
    coll.objects.link(so)
    so.rotation_euler = (radians(55), 0, radians(-35))
    camd = bpy.data.cameras.new("_cam")
    camd.lens = 50
    cam = bpy.data.objects.new("_cam", camd)
    coll.objects.link(cam)
    cam.location = (0.05, -3.7, 1.35)
    cam.rotation_euler = (radians(86), 0, radians(0.8))
    sc.camera = cam
    w = bpy.data.worlds.new("_photo_world")
    sc.world = w
    if w.node_tree is None:
        w.use_nodes = True
    bg = next(n for n in w.node_tree.nodes if n.type == "BACKGROUND")
    bg.inputs[0].default_value = (0.8, 0.82, 0.85, 1)
    bg.inputs[1].default_value = 0.8
    sc.render.engine = "BLENDER_EEVEE"
    sc.render.resolution_x, sc.render.resolution_y = 600, 800
    sc.render.film_transparent = False
    try:
        sc.view_settings.view_transform = "Standard"
    except Exception:
        pass
    raw = path.replace(".png", "_raw.png")
    sc.render.filepath = raw
    with bpy.context.temp_override(scene=sc):
        bpy.ops.render.render(write_still=True, scene=sc.name)
    # сепия, виньетка, зерно, царапины, белые поля фотобумаги
    import numpy as np
    img = bpy.data.images.load(raw)
    wpx, hpx = img.size
    px = np.empty(wpx * hpx * 4, dtype=np.float32)
    img.pixels.foreach_get(px)
    a = px.reshape(hpx, wpx, 4)[:, :, :3]
    lum = a @ np.array([0.299, 0.587, 0.114], dtype=np.float32)
    lum = np.clip((lum - 0.05) * 1.15, 0, 1) ** 0.95
    sep = np.stack([lum * 1.07 + 0.04, lum * 0.92 + 0.03, lum * 0.72 + 0.02], -1)
    yy, xx = np.mgrid[0:hpx, 0:wpx]
    vig = 1 - 0.55 * (((xx / wpx - 0.5) ** 2 + (yy / hpx - 0.5) ** 2) * 2.2) ** 1.4
    rs = np.random.default_rng(5)
    grain = rs.normal(0, 0.035, (hpx, wpx))
    sep = sep * vig[..., None] + grain[..., None]
    for _ in range(6):                               # редкие тонкие царапины
        x0 = rs.integers(0, wpx)
        y0, y1 = sorted(rs.integers(0, hpx, 2))
        sep[y0:y1, x0:x0 + 1] += rs.uniform(0.03, 0.07)
    m = int(wpx * 0.045)
    paper = np.array([0.93, 0.9, 0.82])
    sep[:m, :] = paper
    sep[-m:, :] = paper
    sep[:, :m] = paper
    sep[:, -m:] = paper
    out = np.concatenate([np.clip(sep, 0, 1), np.ones((hpx, wpx, 1), np.float32)], -1).astype(np.float32)
    img.pixels.foreach_set(out.ravel())
    img.filepath_raw = path
    img.file_format = "PNG"
    img.save()
    bpy.data.images.remove(img)
    try:
        os.remove(raw)
    except OSError:
        pass
    # сцену съёмки оставляем в файле: так видно, из чего сделано фото (удаление роняло Blender)


def build_photo_frame(coll, M, photo_mat):
    """Рамка 24 x 30 см: багет, стекло, паспарту, фото, задник с поворотными лапками, ножка, записка.
    Стоит вертикально в плоскости XZ лицом к -Y; начало координат — середина нижнего края."""
    objs = {}
    fw, fh = 0.17, 0.23                 # внутренний (по фальцу) размер
    zc = 0.15                           # центр рамки по высоте
    prof = [(0.0, 0.0), (0.0, -0.006), (0.004, -0.009), (0.012, -0.016), (0.022, -0.02), (0.03, -0.017),
            (0.035, -0.01), (0.035, 0.008), (0.0, 0.008)]
    # профиль: d наружу от фальца, h — «глубина» (минус — к зрителю)
    path = [(-fw / 2, -fh / 2), (fw / 2, -fh / 2), (fw / 2, fh / 2), (-fw / 2, fh / 2)]
    b = Builder("frame_moulding")
    b.sweep(prof, path, M["frame_wood"], closed=True)
    # фальц-губа, удерживающая стекло
    b.sweep([(-0.005, -0.006), (0.0, -0.006), (0.0, -0.002), (-0.005, -0.002)], path, M["frame_wood"], closed=True)
    rot = Matrix.Rotation(radians(90), 4, "X") @ Matrix.Translation((0, 0, 0))
    b.transform(Matrix.Translation((0, 0, zc)) @ rot)
    objs["frame"] = b.finish(coll, smooth_angle=40)

    def plate(name, w, h, y0, y1, mat, uv01=False, hole=None):
        bb = Builder(name)
        if hole:
            hw, hh = hole
            bb.box(-w / 2, -hw / 2, y0, y1, zc - h / 2, zc + h / 2, mat)
            bb.box(hw / 2, w / 2, y0, y1, zc - h / 2, zc + h / 2, mat)
            bb.box(-hw / 2, hw / 2, y0, y1, zc - h / 2, zc - hh / 2, mat)
            bb.box(-hw / 2, hw / 2, y0, y1, zc + hh / 2, zc + h / 2, mat)
        else:
            bb.box(-w / 2, w / 2, y0, y1, zc - h / 2, zc + h / 2, mat)
        ob = bb.finish(coll)
        if uv01:
            me = ob.data
            uvl = me.uv_layers[0]
            for poly in me.polygons:
                for li in poly.loop_indices:
                    v = me.vertices[me.loops[li].vertex_index].co
                    uvl.data[li].uv = ((v.x + w / 2) / w, (v.z - (zc - h / 2)) / h)
        return ob
    objs["glass"] = plate("frame_glass", fw, fh, -0.002, 0.0, M["photo_glass"])
    objs["matboard"] = plate("frame_matboard", fw, fh, 0.0, 0.0015, M["mat_board"], hole=(0.112, 0.16))
    objs["photo"] = plate("frame_photo", 0.13, 0.18, 0.0015, 0.0022, photo_mat, uv01=True)
    objs["backing"] = plate("frame_backing", fw, fh, 0.0022, 0.0052, M["cardboard"])
    # поворотные лапки
    cb = Builder("frame_clips")
    for (x, z, rz) in ((0.0, zc + fh / 2 - 0.006, 0), (0.0, zc - fh / 2 + 0.006, 0), (-fw / 2 + 0.006, zc, 90), (fw / 2 - 0.006, zc, 90)):
        cb2 = Builder("_clip")
        cb2.box(-0.009, 0.009, 0.0052, 0.0064, -0.004, 0.004, M["clip"])
        cb2.cyl(0.0022, 0.0064, 0.0075, M["clip"], seg=8, axis="y")
        cb2.transform(Matrix.Translation((x, 0, z)) @ Matrix.Rotation(radians(rz), 4, "Y"))
        for f in cb2.bm.faces:
            pass
        me_tmp = bpy.data.meshes.new("_tmp")
        cb2.bm.to_mesh(me_tmp)
        cb2.bm.free()
        cb.bm.from_mesh(me_tmp)
        bpy.data.meshes.remove(me_tmp)
    cb.mats = [M["clip"]]
    for f in cb.bm.faces:
        f.material_index = 0
    objs["clips"] = cb.finish(coll)
    # откидная ножка (картон) на «петле» вверху задника
    lb = Builder("frame_stand")
    lb.poly_prism([(-0.02, 0.0), (0.02, 0.0), (0.03, -0.17), (-0.03, -0.17)], 0.0, 0.002, M["cardboard"], axis="y")
    lb.transform(Matrix.Translation((0, 0.0052, zc + 0.08)) @ Matrix.Rotation(radians(22), 4, "X"))
    objs["stand"] = lb.finish(coll)
    # записка: сложенный пополам лист, заткнут под нижнюю лапку. Половинки — отдельные объекты для анимации.
    # Лист nw × 2nh, письмо на стороне +Y (к зрителю, когда рамка повёрнута задником).
    # note_half_a — верхняя половина (z 0..nh), note_half_b — нижняя (z −nh..0), шарнир на линии сгиба z = 0.
    # Сложено: half_b повёрнута на 176° вокруг X и лежит поверх письма чистой стороной. Раскрыто: поворот 0.
    # Стоит слева от ножки, чтобы ножка не перекрывала записку.
    nw, nh = 0.06, 0.06
    note = bpy.data.objects.new("note", None)
    note.empty_display_size = 0.02
    coll.objects.link(note)
    note.location = (-0.052, 0.0068, zc - fh / 2 + 0.02)
    for side in ("note_half_a", "note_half_b"):
        z0, z1 = (0.0, nh) if side == "note_half_a" else (-nh, 0.0)
        nb = Builder(side)
        nb.box(-nw / 2, nw / 2, 0.0, 0.0006, z0, z1, M["note_in"])
        ob = nb.finish(coll)
        me = ob.data
        me.materials.append(M["note_out"])
        uvl = me.uv_layers[0]
        for poly in me.polygons:
            back = poly.normal.y < -0.5          # сторона без письма
            if back:
                poly.material_index = 1
            for li in poly.loop_indices:
                v = me.vertices[me.loops[li].vertex_index].co
                if back:
                    uvl.data[li].uv = ((v.x + nw / 2) / nw * 0.2, (v.z + nh) / nh * 0.2)
                else:
                    # зритель смотрит с +Y, его правая рука — это −X, поэтому u растёт к −X
                    uvl.data[li].uv = ((nw / 2 - v.x) / nw, (v.z + nh) / (2 * nh))
        if side == "note_half_b":
            ob.rotation_euler = (radians(176), 0, 0)
            ob.location = (0, 0.0007, 0)
        ob.parent = note
        objs[side] = ob
    objs["note"] = note
    root = bpy.data.objects.new("photo_frame", None)
    root.empty_display_size = 0.05
    coll.objects.link(root)
    for k, ob in objs.items():
        if ob.parent is None:
            ob.parent = root
    return root, objs


# ============================ СБОРКА ДЕМО-ЗДАНИЯ ============================
KIT = {}


def kit_instance(name, coll, loc, rot_z=0.0):
    e = bpy.data.objects.new("%s @ %.1f,%.1f,%.1f" % (name, loc[0], loc[1], loc[2]), None)
    e.instance_type = "COLLECTION"
    e.instance_collection = KIT[name]
    e.location = loc
    e.rotation_euler = (0, 0, rot_z)
    coll.objects.link(e)
    return e


def assemble_building(coll, origin, bays_front, bays_side, floors, wall_variant="", ground="shop", roof_items=True, fire_escape=True):
    """Здание: углы, фасадные модули по периметру, пояса, цоколь, карниз, парапет, кровля."""
    ox, oy, oz = origin
    Lx = 2 * T + bays_front * W
    Ly = 2 * T + bays_side * W
    sides = [  # (начало, направление вдоль фасада, поворот модуля, число пролётов)
        ((ox + T, oy), (1, 0), 0.0, bays_front),                    # фасад (лицом -Y)
        ((ox + Lx, oy + T), (0, 1), radians(90), bays_side),       # правый торец (лицом +X)
        ((ox + Lx - T, oy + Ly), (-1, 0), radians(180), bays_front),  # двор (лицом +Y)
        ((ox, oy + Ly - T), (0, -1), radians(270), bays_side),     # левый торец (лицом -X)
    ]
    corners = [((ox, oy), 0.0), ((ox + Lx, oy), radians(90)), ((ox + Lx, oy + Ly), radians(180)), ((ox, oy + Ly), radians(270))]
    sfx = wall_variant
    for f in range(floors):
        z = oz + f * H
        for si, (start, d, rz, n) in enumerate(sides):
            for i in range(n):
                cx = start[0] + d[0] * (i + 0.5) * W
                cy = start[1] + d[1] * (i + 0.5) * W
                if f == 0:
                    if si == 0 and ground == "shop":
                        kind = "facade_entrance" if i == n // 2 else "facade_storefront"
                    elif si == 0:
                        kind = "facade_entrance" if i == n // 2 else "facade_window" + sfx
                    else:
                        kind = "facade_window" + sfx if i % 2 == 0 else "facade_blank" + sfx
                else:
                    kind = "facade_window" + sfx if (si % 2 == 0 or i % 2 == 0) else "facade_blank" + sfx
                kit_instance(kind, coll, (cx, cy, z), rz)
                if f > 0:
                    kit_instance("belt", coll, (cx, cy, z - 0.08), rz)
                if f == 0:
                    kit_instance("plinth", coll, (cx, cy, z), rz)
        for (cxy, rz) in corners:
            kit_instance("corner" + sfx, coll, (cxy[0], cxy[1], z), rz)
            if f > 0:
                kit_instance("belt_corner", coll, (cxy[0], cxy[1], z - 0.08), rz)
            if f == 0:
                kit_instance("plinth_corner", coll, (cxy[0], cxy[1], z), rz)
    top = oz + floors * H
    for si, (start, d, rz, n) in enumerate(sides):
        for i in range(n):
            cx = start[0] + d[0] * (i + 0.5) * W
            cy = start[1] + d[1] * (i + 0.5) * W
            kit_instance("cornice", coll, (cx, cy, top), rz)
            kit_instance("parapet", coll, (cx, cy, top + 0.56), rz)
    for (cxy, rz) in corners:
        kit_instance("cornice_corner", coll, (cxy[0], cxy[1], top), rz)
        kit_instance("parapet_corner", coll, (cxy[0], cxy[1], top + 0.56), rz)
    # кровля и перекрытие
    rb = Builder("roof_%d_%d" % (int(ox), int(oy)))
    rb.box(ox + 0.05, ox + Lx - 0.05, oy + 0.05, oy + Ly - 0.05, top - 0.3, top + 0.56, MATS["M_Roof_Tar"])
    rb.finish(coll)
    if roof_items:
        kit_instance("water_tower", coll, (ox + Lx * 0.7, oy + Ly * 0.55, top + 0.56))
        kit_instance("chimney", coll, (ox + Lx * 0.25, oy + Ly * 0.35, top + 0.56))
        kit_instance("chimney", coll, (ox + Lx * 0.4, oy + Ly * 0.75, top + 0.56))
    if fire_escape:
        bay = 1
        cx = ox + Lx + 0.0
        for f in range(2, floors):
            kit_instance("fire_escape", coll, (ox + Lx, oy + T + (bay + 0.5) * W, oz + f * H), radians(90))
    return Lx, Ly


def assemble_street(coll, x0, x1, y_front):
    """Тротуар 3,5 м, бордюр, проезжая часть 10 м, фонари, гидрант."""
    sb = Builder("street_%d" % int(x0))
    sb.box(x0, x1, y_front - 3.5, y_front, -0.15, 0.0, MATS["M_Sidewalk"])
    sb.box(x0, x1, y_front - 13.8, y_front - 3.5, -0.32, -0.15, MATS["M_Asphalt"])
    sb.box(x0, x1, y_front - 17.3, y_front - 13.8, -0.15, 0.0, MATS["M_Sidewalk"])
    sb.box(x0 - 60, x1 + 60, y_front - 80, y_front + 80, -0.6, -0.32, MATS["M_Asphalt"])
    sb.finish(coll)
    x = x0 + W / 2
    while x < x1:
        kit_instance("curb", coll, (x, y_front - 3.5, -0.15), radians(180))
        kit_instance("curb", coll, (x, y_front - 13.8, -0.15), 0.0)
        x += W
    x = x0 + 4.0
    while x < x1 - 1:
        kit_instance("streetlamp", coll, (x, y_front - 3.0, 0.0))
        x += 12.0
    kit_instance("hydrant", coll, (x0 + 9.5, y_front - 2.8, 0.0))


# ============================ ЭКСПОРТ И ПРОВЕРКА ============================
def check_and_export(name, objs, report):
    """Проверка перед экспортом в Godot + экспорт glTF. Возвращает словарь ожидаемых параметров."""
    issues = []
    tris = 0
    mats = set()
    texs = set()
    mn = Vector((1e9, 1e9, 1e9))
    mx = Vector((-1e9, -1e9, -1e9))
    for ob in objs:
        if ob.type != "MESH":
            continue
        if any(abs(s - 1.0) > 1e-6 for s in ob.scale):
            issues.append("%s: масштаб не применён %s" % (ob.name, tuple(round(s, 3) for s in ob.scale)))
        if ob.parent is None and any(abs(r) > 1e-6 for r in ob.rotation_euler):
            issues.append("%s: поворот корня не применён" % ob.name)
        me = ob.data
        if not me.uv_layers:
            issues.append("%s: нет UV" % ob.name)
        if len(me.materials) == 0 or any(m is None for m in me.materials):
            issues.append("%s: пустой слот материала" % ob.name)
        bm = bmesh.new()
        bm.from_mesh(me)
        zero = sum(1 for f in bm.faces if f.calc_area() < 1e-10)
        loose = sum(1 for v in bm.verts if not v.link_faces)
        if zero:
            issues.append("%s: граней нулевой площади: %d" % (ob.name, zero))
        if loose:
            issues.append("%s: висячих вершин: %d" % (ob.name, loose))
        bm.free()
        for p in me.polygons:
            tris += len(p.vertices) - 2
        mw = ob.matrix_world
        for v in me.vertices:
            w = mw @ v.co
            mn = Vector((min(mn.x, w.x), min(mn.y, w.y), min(mn.z, w.z)))
            mx = Vector((max(mx.x, w.x), max(mx.y, w.y), max(mx.z, w.z)))
        for m in me.materials:
            mats.add(m.name)
            if m.node_tree:
                for n in m.node_tree.nodes:
                    if n.type == "TEX_IMAGE" and n.image:
                        p = bpy.path.abspath(n.image.filepath)
                        if not os.path.exists(p):
                            issues.append("%s: нет файла текстуры %s" % (m.name, p))
                        texs.add(os.path.basename(p))
    size = mx - mn
    if max(size) > 50 or max(size) < 0.01:
        issues.append("подозрительный размер %s — проверьте единицы" % tuple(round(s, 3) for s in size))
    if name.isascii() is False:
        issues.append("имя файла не ASCII")
    status = "OK" if not issues else "ПРОБЛЕМЫ"
    report.append("  %-22s %6d тр.  %5.2f x %5.2f x %5.2f м  %s" % (name, tris, size.x, size.z, size.y, status))
    for i in issues:
        report.append("      ! " + i)
    entry = {
        "file": name + ".gltf",
        # в осях Godot: X, Y (вверх), Z (на зрителя)
        "aabb_min": [mn.x, mn.z, -mx.y],
        "aabb_size": [size.x, size.z, size.y],
        "tris": tris,
        "materials": sorted(mats),
        "textures": sorted(texs),
        "issues": issues,
    }
    if "--no-export" not in ARGS and not issues:
        os.makedirs(KIT_OUT, exist_ok=True)
        sc = bpy.context.scene
        for ob in sc.objects:
            ob.select_set(False)
        for ob in objs:
            ob.select_set(True)
        bpy.ops.export_scene.gltf(filepath=os.path.join(KIT_OUT, name + ".gltf"), export_format="GLTF_SEPARATE",
                                  export_texture_dir="tex", use_selection=True, export_apply=True, export_yup=True,
                                  export_cameras=False, export_lights=False, export_animations=False)
    return entry


# ============================ СЦЕНЫ ДЛЯ ОЦЕНКИ ============================
def set_world(sc, kind):
    w = bpy.data.worlds.new("Мир — " + kind)
    sc.world = w
    if w.node_tree is None:
        w.use_nodes = True
    nt = w.node_tree
    bg = next(n for n in nt.nodes if n.type == "BACKGROUND")
    if kind == "день":
        sky = nt.nodes.new("ShaderNodeTexSky")
        types = [e.identifier for e in sky.bl_rna.properties["sky_type"].enum_items]
        for t in ("MULTIPLE_SCATTERING", "NISHITA", "SINGLE_SCATTERING", "HOSEK_WILKIE"):
            if t in types:
                sky.sky_type = t
                break
        try:
            sky.sun_elevation = radians(28)
            sky.sun_rotation = radians(200)
        except Exception:
            pass
        nt.links.new(sky.outputs[0], bg.inputs[0])
        bg.inputs[1].default_value = 0.35
    elif kind == "комната":
        bg.inputs[0].default_value = (0.32, 0.27, 0.22, 1)
        bg.inputs[1].default_value = 0.5
    else:
        bg.inputs[0].default_value = (0.012, 0.016, 0.03, 1)
        bg.inputs[1].default_value = 1.0


def add_sun(coll, name, energy, rot, color=(1, 1, 1)):
    ld = bpy.data.lights.new(name, "SUN")
    ld.energy = energy
    ld.color = color
    ld.angle = radians(1.0)
    ob = bpy.data.objects.new(name, ld)
    coll.objects.link(ob)
    ob.rotation_euler = rot
    return ob


def setup_render(sc):
    sc.render.engine = "BLENDER_EEVEE"
    sc.render.resolution_x, sc.render.resolution_y = 1600, 900
    for attr, val in (("use_raytracing", True), ("taa_render_samples", 64), ("use_shadows", True), ("shadow_pool_size", "1024")):
        try:
            setattr(sc.eevee, attr, val)
        except Exception:
            pass
    for attr, val in (("view_transform", "AgX"), ("look", "AgX - Medium High Contrast")):
        try:
            setattr(sc.view_settings, attr, val)
        except Exception:
            pass
    sc.unit_settings.system = "METRIC"
    sc.unit_settings.length_unit = "METERS"


def camera(coll, name, loc, target, lens=28):
    cd = bpy.data.cameras.new(name)
    cd.lens = lens
    cd.clip_start = 0.02
    cd.clip_end = 3000
    ob = bpy.data.objects.new(name, cd)
    coll.objects.link(ob)
    ob.location = loc
    d = Vector(target) - Vector(loc)
    ob.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
    return ob


def label3d(coll, text, loc, size=0.35, rot=(radians(90), 0, 0)):
    cu = bpy.data.curves.new("txt", "FONT")
    cu.body = text
    cu.size = size
    cu.align_x = "CENTER"
    ob = bpy.data.objects.new("Подпись: " + text, cu)
    coll.objects.link(ob)
    ob.location = loc
    ob.rotation_euler = rot
    if "_label_mat" not in MATS:
        mat_flat("_label_mat", (0.95, 0.85, 0.5), emit=(1.0, 0.85, 0.5, 1.5))
    cu.materials.append(MATS["_label_mat"])
    return ob


HELP = """КАК ОСМОТРЕТЬ МОДЕЛИ («свободная камера»)

1. Полёт включается так (курсор должен быть над 3D-окном):
     а) клавиша F — после одного запуска скрипта ВКЛЮЧИТЬ_ПОЛЁТ_НА_F.py
        (он открыт в окне внизу: кнопка ▶ Run Script или Alt+P над этим окном);
     б) меню 3D-окна View → Navigation → Walk Navigation (Вид → Навигация → Прогулка);
     в) Shift + `  (на русской раскладке это Ё, иногда не срабатывает — тогда а) или б)).
   Это встроенный режим полёта Blender (Walk):
     W A S D — лететь, мышь — смотреть,
     E / Q — вверх / вниз,  Shift — быстрее,  Alt — медленнее,
     колёсико — скорость полёта,  Tab — включить/выключить «гравитацию»,
     ЛКМ или Enter — остановиться здесь, ПКМ или Esc — вернуться.
2. Сцены (вверху справа, поле «Сцена»):
     «Улица — день»      — дом из модулей при дневном свете;
     «Улица — ночь»      — то же ночью: фонари, тёмное небо;
     «Каталог модулей»   — каждый модуль отдельно с подписью;
     «Фото с мамой»      — рамка с запиской. Пробел — проиграть анимацию
                           (рамка переворачивается, записка выдвигается).
3. Режим отображения уже «Material Preview». Для полного света:
   Z → Rendered (или кнопки сфер справа вверху 3D-окна).
4. Камеры: Numpad 0 — вид из камеры сцены. В каждой сцене она уже стоит в хорошей точке.

Модули экспортированы в Godot: models/kit/*.gltf (проверка — tools/validate_kit).
"""

FLY_SCRIPT = """# ВКЛЮЧИТЬ ПОЛЁТ НА КЛАВИШУ F
# Нажмите кнопку  ▶ Run Script  вверху этого окна (или Alt+P, наведя мышь сюда). Один раз за сеанс.
# Потом наведите мышь на 3D-окно и жмите F:
#   W A S D — лететь, мышь — смотреть, E / Q — вверх / вниз,
#   Shift — быстрее, Alt — медленнее, колёсико — скорость,
#   Tab — гравитация вкл/выкл, ЛКМ или Enter — остаться здесь, ПКМ или Esc — вернуться.
# Подробности и список сцен — текст КАК_ЛЕТАТЬ.txt (переключается в шапке этого окна).
import bpy

km = bpy.context.window_manager.keyconfigs.addon.keymaps.new(name="3D View", space_type="VIEW_3D")
for it in list(km.keymap_items):
    if it.idname == "view3d.walk":
        km.keymap_items.remove(it)
km.keymap_items.new("view3d.walk", "F", "PRESS")


def _done(self, context):
    self.layout.label(text="Наведите мышь на 3D-окно и нажмите F. Выход: ЛКМ или Esc.")


bpy.context.window_manager.popup_menu(_done, title="Полёт включён на клавишу F", icon="INFO")
"""


def step(msg):
    print(">>> " + msg, flush=True)


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    main_sc = bpy.context.scene
    main_sc.name = "Улица — день"
    setup_render(main_sc)

    M = make_materials()
    step("материалы")

    # ---------- модули (каждый в своей коллекции, в начале координат) ----------
    kit_root = bpy.data.collections.new("KIT — модули (в начале координат)")
    builders = [
        ("facade_window", lambda c: mod_facade_window(c, M)),
        ("facade_blank", lambda c: mod_facade_blank(c, M)),
        ("facade_window_yellow", lambda c: mod_facade_window(c, M, wall="brick_y", name="facade_window_yellow")),
        ("facade_blank_yellow", lambda c: mod_facade_blank(c, M, wall="brick_y", name="facade_blank_yellow")),
        ("facade_entrance", lambda c: mod_entrance(c, M)),
        ("facade_storefront", lambda c: mod_storefront(c, M)),
        ("corner", lambda c: mod_corner(c, M)),
        ("corner_yellow", lambda c: mod_corner(c, M, wall="brick_y", name="corner_yellow")),
        ("cornice", lambda c: mod_cornice(c, M)),
        ("cornice_corner", lambda c: mod_cornice(c, M, name="cornice_corner", corner=True)),
        ("belt", lambda c: mod_belt(c, M)),
        ("belt_corner", lambda c: mod_belt(c, M, name="belt_corner", corner=True)),
        ("plinth", lambda c: mod_plinth(c, M)),
        ("plinth_corner", lambda c: mod_plinth(c, M, name="plinth_corner", corner=True)),
        ("parapet", lambda c: mod_parapet(c, M)),
        ("parapet_corner", lambda c: mod_parapet(c, M, name="parapet_corner", corner=True)),
        ("fire_escape", lambda c: mod_fire_escape(c, M)),
        ("water_tower", lambda c: mod_water_tower(c, M)),
        ("chimney", lambda c: mod_chimney(c, M)),
        ("streetlamp", lambda c: mod_streetlamp(c, M)),
        ("hydrant", lambda c: mod_hydrant(c, M)),
        ("curb", lambda c: mod_curb(c, M)),
    ]
    for name, fn in builders:
        c = bpy.data.collections.new(name)
        kit_root.children.link(c)
        fn(c)
        KIT[name] = c
    step("модули")

    # ---------- фотография ----------
    photo_path = os.path.join(TEX, "photo_mom.png")
    if "--no-photo" not in ARGS or not os.path.exists(photo_path):
        render_photo(photo_path)
    step("фото отрендерено")
    photo_mat = mat_image("M_Photo_Mom", photo_path, rough=0.35)
    c_photo = bpy.data.collections.new("photo_frame")
    kit_root.children.link(c_photo)
    frame_root, frame_objs = build_photo_frame(c_photo, M, photo_mat)
    KIT["photo_frame"] = c_photo
    step("рамка")

    # ---------- сцена экспорта: все модули на месте ----------
    # экспорт из основной сцены, пока в ней только модули (в служебной сцене Blender падал при пересчёте)
    main_sc.collection.children.link(kit_root)
    bpy.context.view_layer.update()
    report = []
    manifest = {"W": W, "H": H, "T": T, "assets": {}}
    for name, c in KIT.items():
        step("проверка " + name)
        objs = list(c.all_objects)
        manifest["assets"][name] = check_and_export(name, objs, report)
    main_sc.collection.children.unlink(kit_root)
    exp_sc = bpy.data.scenes.new("Служебная — модули в нуле")
    exp_sc.collection.children.link(kit_root)
    os.makedirs(KIT_OUT, exist_ok=True)
    with open(os.path.join(KIT_OUT, "kit_manifest.json"), "w", encoding="utf-8") as f:
        json.dump(manifest, f, ensure_ascii=False, indent=1)
    step("экспорт")
    print("\nПРОВЕРКА МОДУЛЕЙ ПЕРЕД ЭКСПОРТОМ:")
    print("\n".join(report))

    # ---------- «Улица — день»: дом, соседний дом, улица ----------
    c_demo = bpy.data.collections.new("Квартал")
    main_sc.collection.children.link(c_demo)
    Lx, Ly = assemble_building(c_demo, (0.0, 0.0, 0.0), 6, 4, 5, ground="shop")
    assemble_building(c_demo, (Lx + 4.0, 0.0, 0.0), 4, 4, 4, wall_variant="_yellow", ground="flats", fire_escape=False)
    assemble_street(c_demo, -12.0, Lx + 4.0 + 2 * T + 4 * W + 12.0, 0.0)
    c_env_day = bpy.data.collections.new("Свет — день")
    main_sc.collection.children.link(c_env_day)
    add_sun(c_env_day, "Солнце", 3.5, (radians(58), 0, radians(-28)), (1.0, 0.95, 0.88))
    set_world(main_sc, "день")
    cam_day = camera(c_env_day, "Свободная камера", (-8.0, -16.0, 3.2), (Lx * 0.6, 4.0, 7.0), lens=24)
    main_sc.camera = cam_day

    # ---------- «Улица — ночь» ----------
    night = bpy.data.scenes.new("Улица — ночь")
    setup_render(night)
    night.collection.children.link(c_demo)
    c_env_n = bpy.data.collections.new("Свет — ночь")
    night.collection.children.link(c_env_n)
    add_sun(c_env_n, "Луна", 0.6, (radians(50), 0, radians(140)), (0.6, 0.7, 1.0))
    set_world(night, "ночь")
    x = -12.0 + 4.0
    while x < Lx + 4.0 + 2 * T + 4 * W + 11:
        ld = bpy.data.lights.new("Фонарь", "POINT")
        ld.energy = 2500
        ld.color = (1.0, 0.75, 0.45)
        ld.shadow_soft_size = 0.15
        lo = bpy.data.objects.new("Свет фонаря", ld)
        c_env_n.objects.link(lo)
        lo.location = (x, -3.0, 4.35)
        x += 12.0
    for (wx, wz) in ((T + 1.5 * W, 1 * H + 1.8), (T + 3.5 * W, 2 * H + 1.8), (T + 0.5 * W, 3 * H + 1.8), (T + 4.5 * W, 4 * H + 1.8)):
        ld = bpy.data.lights.new("Окно", "AREA")
        ld.energy = 500
        ld.color = (1.0, 0.8, 0.55)
        ld.size = 1.2
        ld.use_shadow = False
        lo = bpy.data.objects.new("Свет в окне", ld)
        c_env_n.objects.link(lo)
        lo.location = (wx, 0.9, wz)
        lo.rotation_euler = (radians(-90), 0, 0)
    cam_n = camera(c_env_n, "Свободная камера (ночь)", (-8.0, -16.0, 3.2), (Lx * 0.6, 4.0, 7.0), lens=24)
    night.camera = cam_n

    # ---------- «Каталог модулей» ----------
    cat = bpy.data.scenes.new("Каталог модулей")
    setup_render(cat)
    c_cat = bpy.data.collections.new("Каталог")
    cat.collection.children.link(c_cat)
    xcur = 0.0
    names = [n for n in KIT if n != "photo_frame"]
    for i, n in enumerate(names):
        row = i // 8
        col = i % 8
        loc = (col * 5.0, row * 12.0, 0.0)
        kit_instance(n, c_cat, loc)
        label3d(c_cat, n, (loc[0], loc[1] - 2.2, 0.05), 0.32, (0, 0, 0))
    fb = Builder("Пол каталога")
    fb.box(-4, 40, -5, 34, -0.1, 0.0, MATS["M_Concrete"])
    fb.finish(c_cat)
    c_env_c = bpy.data.collections.new("Свет — каталог")
    cat.collection.children.link(c_env_c)
    add_sun(c_env_c, "Солнце", 3.0, (radians(50), 0, radians(-35)))
    set_world(cat, "день")
    cat.camera = camera(c_env_c, "Свободная камера (каталог)", (-6.0, -12.0, 9.0), (16.0, 10.0, 1.0), lens=24)

    # ---------- «Фото с мамой»: рамка на столе, анимация переворота и записки ----------
    ph = bpy.data.scenes.new("Фото с мамой")
    setup_render(ph)
    c_ph = bpy.data.collections.new("Рамка на столе")
    ph.collection.children.link(c_ph)
    ph.collection.children.link(c_photo)
    tb = Builder("Стол")
    tb.box(-0.6, 0.6, -0.4, 0.4, -0.03, 0.0, MATS["M_Table_Wood"])
    tb.finish(c_ph)
    c_env_p = bpy.data.collections.new("Свет — рамка")
    ph.collection.children.link(c_env_p)
    add_sun(c_env_p, "Ключевой", 2.5, (radians(55), 0, radians(-40)), (1.0, 0.92, 0.8))
    add_sun(c_env_p, "Контровой", 1.0, (radians(-60), 0, radians(160)), (0.7, 0.8, 1.0))
    set_world(ph, "комната")
    ph.camera = camera(c_env_p, "Свободная камера (рамка)", (0.22, -0.55, 0.28), (0.0, 0.0, 0.14), lens=50)
    # анимация: 1–60 оборот рамки к зрителю задником; 70–130 записка выдвигается и раскрывается
    ph.frame_start, ph.frame_end = 1, 150
    ph.render.fps = 30
    frame_root.rotation_mode = "XYZ"
    for fr, rz in ((1, 0.0), (20, 0.0), (60, 180.0)):
        frame_root.rotation_euler = (0, 0, radians(rz))
        frame_root.keyframe_insert("rotation_euler", frame=fr)
    note = frame_objs["note"]
    base_loc = note.location.copy()
    for fr, dz in ((1, 0.0), (70, 0.0), (100, 0.09)):
        note.location = base_loc + Vector((0, 0.004 if fr >= 100 else 0.0, dz))
        note.keyframe_insert("location", frame=fr)
    hb = frame_objs["note_half_b"]
    for fr, ang in ((1, 176.0), (100, 176.0), (130, 0.0)):
        hb.rotation_euler = (radians(ang), 0, 0)
        hb.keyframe_insert("rotation_euler", frame=fr)
    ph.frame_set(1)

    # ---------- текст с инструкцией ----------
    step("сцены")
    bpy.data.texts.new("КАК_ЛЕТАТЬ.txt").write(HELP)
    txt = bpy.data.texts.new("ВКЛЮЧИТЬ_ПОЛЁТ_НА_F.py")
    txt.write(FLY_SCRIPT)
    txt.use_module = True       # при разрешённом автозапуске скриптов сработает сам при открытии файла

    # ---------- вид в окне: материалы, дальняя отсечка, стартовая точка ----------
    for screen in bpy.data.screens:
        for area in screen.areas:
            if area.type == "VIEW_3D":
                for sp in area.spaces:
                    if sp.type == "VIEW_3D":
                        sp.clip_start, sp.clip_end = 0.01, 3000.0
                        sp.lens = 28
                        try:
                            sp.shading.type = "MATERIAL"
                            r3 = sp.region_3d
                            r3.view_perspective = "PERSP"
                            r3.view_location = Vector((Lx * 0.5, 2.0, 6.0))
                            eye = Vector((-8.0, -16.0, 3.2))
                            r3.view_rotation = (eye - Vector((Lx * 0.5, 2.0, 6.0))).to_track_quat("Z", "Y")
                            r3.view_distance = (eye - Vector((Lx * 0.5, 2.0, 6.0))).length
                        except Exception as ex:
                            print("вид:", ex)
            elif area.type == "DOPESHEET_EDITOR" and screen.name == "Layout":
                try:
                    area.ui_type = "TEXT_EDITOR"
                    for sp in area.spaces:
                        if sp.type == "TEXT_EDITOR":
                            sp.text = txt
                except Exception as ex:
                    print("текст:", ex)

    blend = os.path.join(HERE, "na_vershine_kit.blend")
    bpy.ops.wm.save_as_mainfile(filepath=blend, relative_remap=True)
    print("\nсохранено:", blend)

    if "--no-render" not in ARGS:
        rd = os.path.join(HERE, "renders")
        os.makedirs(rd, exist_ok=True)
        shots = [(main_sc, cam_day, "1_ulica_den"), (night, cam_n, "2_ulica_noch"), (cat, cat.camera, "3_katalog")]
        for sc, cam, fn in shots:
            sc.camera = cam
            sc.render.filepath = os.path.join(rd, fn + ".png")
            with bpy.context.temp_override(scene=sc):
                bpy.ops.render.render(write_still=True, scene=sc.name)
            print("рендер:", fn)
        for fr, fn in ((1, "4_ramka_lico"), (130, "5_ramka_zapiska")):
            ph.frame_set(fr)
            ph.render.filepath = os.path.join(rd, fn + ".png")
            with bpy.context.temp_override(scene=ph):
                bpy.ops.render.render(write_still=True, scene=ph.name)
            print("рендер:", fn)
        ph.frame_set(1)


main()
