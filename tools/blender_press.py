"""Тигельная печатная машина (в духе «Хайдельберга»-мельницы) для типографии → models/props/press.glb

blender -b --python tools/blender_press.py

Чугунная станина с фасками, маховик со спицами, красочный диск, валики, тигель с захватами-«крыльями»,
стол подачи и приёмки. Материалы: крашеный чугун (ржавчина по кромкам), полированная сталь, резина.
Лицо машины — в +Y Blender (после экспорта в Godot — +Z).
"""
import math
import os

import bpy
import bmesh

HERE = os.path.dirname(os.path.abspath(__file__))
PROJ = os.path.normpath(os.path.join(HERE, ".."))
OUT = os.path.join(PROJ, "models", "props", "press.glb")
TEX = os.path.join(PROJ, "textures")


def clear():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)


def pbr(name, tset=None, color=(0.1, 0.12, 0.1, 1), metal=0.0, rough=0.5, scale=1.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    pr = nt.nodes.get("Principled BSDF")
    pr.inputs["Base Color"].default_value = color
    pr.inputs["Metallic"].default_value = metal
    pr.inputs["Roughness"].default_value = rough
    if tset:
        tc = nt.nodes.new("ShaderNodeTexCoord")
        mp = nt.nodes.new("ShaderNodeMapping")
        mp.inputs["Scale"].default_value = (scale, scale, scale)
        nt.links.new(tc.outputs["UV"], mp.inputs["Vector"])
        alb = os.path.join(TEX, tset + "_albedo.png")
        if os.path.exists(alb):
            # glTF не понимает узел смешивания — окрашиваем саму картинку (среднее → нужный цвет)
            src = bpy.data.images.load(alb)
            px = list(src.pixels)
            n = len(px) // 4
            avg = [sum(px[c::4]) / n for c in range(3)]
            k = [color[c] / max(avg[c], 0.01) for c in range(3)]
            for i in range(0, len(px), 4):
                px[i] = min(1.0, px[i] * k[0])
                px[i + 1] = min(1.0, px[i + 1] * k[1])
                px[i + 2] = min(1.0, px[i + 2] * k[2])
            img = bpy.data.images.new(name + "_tinted", src.size[0], src.size[1])
            img.pixels = px
            # сохраняем на диск — иначе экспортёр glTF теряет сгенерированную картинку
            tdir = os.path.join(PROJ, "assets_src", "press_tex")
            os.makedirs(tdir, exist_ok=True)
            img.filepath_raw = os.path.join(tdir, name + ".png")
            img.file_format = "PNG"
            img.save()
            im = nt.nodes.new("ShaderNodeTexImage")
            im.image = img
            nt.links.new(mp.outputs["Vector"], im.inputs["Vector"])
            nt.links.new(im.outputs["Color"], pr.inputs["Base Color"])
        nor = os.path.join(TEX, tset + "_normal.png")
        if os.path.exists(nor):
            im2 = nt.nodes.new("ShaderNodeTexImage")
            im2.image = bpy.data.images.load(nor)
            im2.image.colorspace_settings.name = "Non-Color"
            nt.links.new(mp.outputs["Vector"], im2.inputs["Vector"])
            nm = nt.nodes.new("ShaderNodeNormalMap")
            nt.links.new(im2.outputs["Color"], nm.inputs["Color"])
            nt.links.new(nm.outputs["Normal"], pr.inputs["Normal"])
        rgh = os.path.join(TEX, tset + "_rough.png")
        if os.path.exists(rgh):
            im3 = nt.nodes.new("ShaderNodeTexImage")
            im3.image = bpy.data.images.load(rgh)
            im3.image.colorspace_settings.name = "Non-Color"
            nt.links.new(mp.outputs["Vector"], im3.inputs["Vector"])
            nt.links.new(im3.outputs["Color"], pr.inputs["Roughness"])
    return m


def finish(o, mat, bevel=0.01, segs=3, smooth=True):
    o.data.materials.append(mat)
    if bevel > 0:
        b = o.modifiers.new("bevel", "BEVEL")
        b.width = bevel
        b.segments = segs
        b.limit_method = "ANGLE"
    bpy.context.view_layer.objects.active = o
    o.select_set(True)
    bpy.ops.object.shade_smooth_by_angle() if hasattr(bpy.ops.object, "shade_smooth_by_angle") else bpy.ops.object.shade_smooth()
    # UV куба для текстур
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.cube_project(cube_size=0.5)
    bpy.ops.object.mode_set(mode="OBJECT")
    o.select_set(False)
    return o


def box(name, size, loc, mat, bevel=0.012, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc, rotation=rot)
    o = bpy.context.active_object
    o.name = name
    o.scale = size
    bpy.ops.object.transform_apply(scale=True)
    return finish(o, mat, bevel)


def cyl(name, r, depth, loc, mat, rot=(0, 0, 0), verts=48, bevel=0.006):
    bpy.ops.mesh.primitive_cylinder_add(radius=r, depth=depth, location=loc, rotation=rot, vertices=verts)
    o = bpy.context.active_object
    o.name = name
    return finish(o, mat, bevel)


def cheek(name, x, mat):
    """Боковина станины: профиль «С» с вырезом, выдавленный по X."""
    bm = bmesh.new()
    # контур в плоскости YZ (Y — вперёд, Z — вверх)
    pts = [(-0.55, 0.0), (0.45, 0.0), (0.45, 0.12), (0.2, 0.18), (0.16, 0.62), (0.34, 0.95), (0.3, 1.18),
           (0.05, 1.32), (-0.3, 1.25), (-0.5, 1.0), (-0.55, 0.55)]
    vs = [bm.verts.new((0.0, y, z)) for y, z in pts]
    f = bm.faces.new(vs)
    r = bmesh.ops.extrude_face_region(bm, geom=[f])
    for v in [e for e in r["geom"] if isinstance(e, bmesh.types.BMVert)]:
        v.co.x += 0.09
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(o)
    o.location.x = x - 0.045
    return finish(o, mat, 0.018, 4)


def main():
    clear()
    iron = pbr("iron_paint", "metal_green", (0.16, 0.2, 0.17, 1), 0.35, 0.55, 2.0)
    iron_dark = pbr("iron_dark", "metal_green", (0.06, 0.07, 0.07, 1), 0.4, 0.5, 2.0)
    steel = pbr("steel", None, (0.72, 0.72, 0.74, 1), 1.0, 0.22)
    rubber = pbr("rubber", None, (0.03, 0.03, 0.03, 1), 0.0, 0.6)
    brass = pbr("brass", None, (0.8, 0.62, 0.3, 1), 1.0, 0.3)
    wood = pbr("wood", "wood_dark", (0.8, 0.75, 0.7, 1), 0.0, 0.7, 1.5)
    ink = pbr("ink", None, (0.02, 0.02, 0.025, 1), 0.2, 0.15)
    # основание и боковины
    box("base", (0.95, 1.15, 0.12), (0, -0.05, 0.06), iron_dark)
    cheek("cheek_l", -0.36, iron)
    cheek("cheek_r", 0.36, iron)
    box("tie_back", (0.72, 0.12, 0.16), (0, -0.48, 0.9), iron)
    box("tie_low", (0.72, 0.14, 0.12), (0, -0.2, 0.25), iron)
    # талер с формой (наборная форма с литерами) и тигель перед ним
    box("bed", (0.5, 0.08, 0.42), (0, 0.06, 0.82), iron_dark)
    box("form", (0.38, 0.02, 0.3), (0, 0.11, 0.82), steel, 0.003)
    for i in range(9):
        box("type_%d" % i, (0.3, 0.008, 0.012), (0, 0.124, 0.7 + i * 0.026), ink, 0.002)
    box("platen", (0.46, 0.06, 0.38), (0, 0.33, 0.8), iron, 0.01)
    box("platen_face", (0.4, 0.008, 0.32), (0, 0.297, 0.8), pbr("tympan", None, (0.82, 0.78, 0.68, 1), 0.0, 0.8), 0.002)
    # «мельница»: два захвата-крыла на оси
    cyl("wing_axle", 0.03, 0.62, (0, 0.42, 1.08), steel, (0, math.pi / 2, 0))
    for s in (-1, 1):
        box("wing_%d" % s, (0.04, 0.03, 0.42), (s * 0.12, 0.47, 1.18), iron_dark, 0.006, (0.6, 0, 0))
        box("grip_%d" % s, (0.1, 0.05, 0.025), (s * 0.12, 0.6, 1.37), steel, 0.004, (0.6, 0, 0))
    # красочный аппарат сверху: диск на наклонной стойке и валики
    cyl("ink_post", 0.035, 0.3, (0, -0.32, 1.32), iron, (-0.35, 0, 0))
    cyl("ink_disc", 0.24, 0.025, (0, -0.38, 1.47), steel, (-0.35, 0, 0), 64)
    cyl("ink_film", 0.235, 0.004, (0, -0.375, 1.485), ink, (-0.35, 0, 0), 64, 0.0)
    for i, z in enumerate((1.02, 0.86, 0.7)):
        cyl("roller_%d" % i, 0.038, 0.46, (0, 0.17, z), rubber, (0, math.pi / 2, 0), 32)
        for s in (-1, 1):
            cyl("roller_end_%d_%d" % (i, s), 0.018, 0.05, (s * 0.25, 0.17, z), brass, (0, math.pi / 2, 0), 16)
    # главный вал и маховик справа
    cyl("shaft", 0.04, 1.0, (0.12, -0.12, 0.55), steel, (0, math.pi / 2, 0))
    rim = bpy.ops.mesh.primitive_torus_add(major_radius=0.46, minor_radius=0.045, location=(0.6, -0.12, 0.55), rotation=(0, math.pi / 2, 0),
                                           major_segments=72, minor_segments=16)
    fw = bpy.context.active_object
    fw.name = "flywheel_rim"
    finish(fw, iron_dark, 0.0)
    cyl("flywheel_hub", 0.09, 0.12, (0.6, -0.12, 0.55), iron_dark, (0, math.pi / 2, 0))
    for k in range(6):
        a = k * math.pi / 3
        box("spoke_%d" % k, (0.04, 0.035, 0.42), (0.6, -0.12 + math.sin(a) * 0.21, 0.55 + math.cos(a) * 0.21), iron_dark, 0.008, (a, 0, 0))
    cyl("handle", 0.022, 0.16, (0.68, -0.12, 1.0), wood, (0, math.pi / 2, 0), 16)
    # шестерня слева
    cyl("gear", 0.2, 0.06, (-0.47, -0.12, 0.55), iron_dark, (0, math.pi / 2, 0), 40)
    for k in range(24):
        a = k * math.tau / 24
        box("tooth_%d" % k, (0.06, 0.03, 0.04), (-0.47, -0.12 + math.sin(a) * 0.215, 0.55 + math.cos(a) * 0.215), iron_dark, 0.004, (a, 0, 0))
    # столы подачи и приёмки, стопка бумаги
    box("feed_table", (0.5, 0.36, 0.03), (-0.62, 0.32, 0.95), wood, 0.006, (0, 0.18, 0))
    box("feed_leg", (0.04, 0.04, 0.9), (-0.82, 0.32, 0.45), iron)
    box("paper_stack", (0.32, 0.24, 0.06), (-0.62, 0.32, 0.995), pbr("paper", None, (0.9, 0.88, 0.82, 1), 0.0, 0.9), 0.003, (0, 0.18, 0))
    box("delivery", (0.44, 0.34, 0.025), (0.0, 0.62, 0.62), wood, 0.006)
    # шильдик
    box("plate", (0.16, 0.006, 0.05), (0.405, 0.2, 0.55), brass, 0.003, (0, 0, math.pi / 2))
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=True, export_apply=True, export_yup=True,
                              export_image_format="JPEG", export_image_quality=85)
    print("PRESS", OUT)


main()
