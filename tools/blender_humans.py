"""Генерация реалистичных персонажей MPFB (MakeHuman для Blender, ассеты CC0) → models/people/<id>.glb

Запуск: blender -b --factory-startup? нет — нужен установленный MPFB:
  blender -b --python tools/blender_humans.py -- [id ...]
Без аргументов — все из BODIES.

Каждая модель: скелет game_engine + тело + одежда; аксессуары (шляпа, кепка, очки, волосы)
отдельными мешами — в игре их включают по настройке персонажа (cfg).
"""
import os
import sys

import bpy

from bl_ext.user_default.mpfb.services import HumanService, ObjectService
from bl_ext.user_default.mpfb.services.faceservice import FaceService

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.normpath(os.path.join(HERE, "..", "models", "people"))

MALE = {"gender": 1.0, "age": 0.5, "muscle": 0.5, "weight": 0.5, "proportions": 0.6, "height": 0.55,
        "cupsize": 0.5, "firmness": 0.5, "race": {"asian": 0.0, "caucasian": 1.0, "african": 0.0}}


def pheno(**kw):
    d = {k: (dict(v) if isinstance(v, dict) else v) for k, v in MALE.items()}
    d.update(kw)
    return d


# тела: телосложение, кожа, волосы, одежда (первая — основная), аксессуары
HATS = ["fedora01.mhclo", "jujube_newsboy_cap.mhclo", "kwnet_at_optical_glasses.mhclo"]
BODIES = {
    # главный герой — единственный с этим лицом и сложением
    "hero": dict(phen=pheno(age=0.42, weight=0.45, muscle=0.62, height=0.62, proportions=0.7), skin="young_caucasian_male2.mhmat",
                 hair="short02.mhclo", brows="eyebrow004.mhclo", clothes=["male_elegantsuit01.mhclo", "shoes02.mhclo"], extras=HATS),
    # костюм: Марк, гости, клерки — два разных лица и кроя
    "man_suit": dict(phen=pheno(age=0.58, weight=0.58, muscle=0.45, race={"asian": 0.1, "caucasian": 0.9, "african": 0.0}),
                     skin="middleage_caucasian_male.mhmat", hair="short01.mhclo", brows="eyebrow007.mhclo",
                     clothes=["male_elegantsuit01.mhclo", "shoes02.mhclo"], extras=HATS),
    "man_suit_b": dict(phen=pheno(age=0.36, weight=0.72, muscle=0.4, height=0.45, proportions=0.4), skin="young_caucasian_male.mhmat",
                       hair="short03.mhclo", brows="eyebrow009.mhclo", clothes=["mindfront_m_suit_01.mhclo", "shoes03.mhclo"], extras=HATS),
    # рабочая одежда: охрана, рыбаки, сторож
    "man_work": dict(phen=pheno(muscle=0.65, weight=0.6), skin="middleage_caucasian_male.mhmat", hair="short04.mhclo", brows="eyebrow006.mhclo",
                     clothes=["male_worksuit01.mhclo", "shoes01.mhclo"], extras=HATS),
    # повседневное: Громов, Рейнер дома
    "man_casual": dict(phen=pheno(age=0.6, weight=0.55), skin="middleage_caucasian_male.mhmat", hair="short01.mhclo", brows="eyebrow003.mhclo",
                       clothes=["male_casualsuit03.mhclo", "shoes03.mhclo"], extras=HATS),
    # громила
    "man_heavy": dict(phen=pheno(muscle=0.9, weight=0.85, height=0.7, proportions=0.4), skin="middleage_caucasian_male.mhmat",
                      hair="short03.mhclo", brows="eyebrow010.mhclo", clothes=["male_casualsuit05.mhclo", "shoes01.mhclo"], extras=HATS),
    # пожилой в костюме: полковник, Марк
    "man_old": dict(phen=pheno(age=0.95, weight=0.6, muscle=0.3), skin="old_caucasian_male.mhmat", hair="short01.mhclo", brows="eyebrow005.mhclo",
                    clothes=["male_elegantsuit01.mhclo", "shoes02.mhclo"], extras=HATS),
    # старик-печатник (Семёнов в типографии): лысый, в рабочем
    "man_old_work": dict(phen=pheno(age=1.0, weight=0.45, muscle=0.25, height=0.42, proportions=0.35), skin="old_caucasian_male.mhmat",
                         hair="", brows="eyebrow005.mhclo", clothes=["elvs_male_coveralls_1.mhclo", "shoes01.mhclo"], extras=HATS),
    # старик дома (Семёнов дома)
    "man_old_casual": dict(phen=pheno(age=1.0, weight=0.5, muscle=0.25, height=0.42, proportions=0.35), skin="old_caucasian_male.mhmat",
                           hair="short01.mhclo", brows="eyebrow005.mhclo", clothes=["male_casualsuit03.mhclo", "shoes03.mhclo"], extras=HATS),
    # женщина: мама, дама, гостья
    "woman": dict(phen=pheno(gender=0.0, age=0.55, muscle=0.4, weight=0.45, height=0.45, cupsize=0.5), skin="middleage_caucasian_female.mhmat",
                  hair="bob02.mhclo", brows="eyebrow011.mhclo", clothes=["female_elegantsuit01.mhclo", "shoes05.mhclo"], extras=HATS[2:]),
    # сын Семёнова
    "boy": dict(phen=pheno(age=0.12, muscle=0.4, weight=0.4, height=0.5), skin="young_caucasian_male.mhmat", hair="short02.mhclo", brows="eyebrow002.mhclo",
                clothes=["male_casualsuit01.mhclo", "shoes01.mhclo"], extras=HATS[1:2]),
}


def build(bid, spec):
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    info = HumanService._create_default_human_info_dict()
    info["name"] = bid
    info["phenotype"] = spec["phen"]
    info["rig"] = "game_engine"
    info["eyes"] = "low-poly.mhclo"
    info["eyebrows"] = spec.get("brows", "eyebrow001.mhclo")
    info["eyelashes"] = "eyelashes01.mhclo"
    info["teeth"] = "teeth_base.mhclo"
    info["hair"] = spec.get("hair", "")
    info["clothes"] = list(spec.get("clothes", [])) + list(spec.get("extras", []))
    info["skin_mhmat"] = spec["skin"]
    info["skin_material_type"] = "GAMEENGINE"
    info["eyes_material_type"] = "MAKESKIN"
    info["clothes_material_type"] = "MAKESKIN"
    st = HumanService.get_default_deserialization_settings()
    st["subdiv_levels"] = 0
    st["material_instances"] = "NEVER"
    basemesh = HumanService.deserialize_from_dict(info, st)
    rig = ObjectService.find_object_of_type_amongst_nearest_relatives(basemesh, "Skeleton")
    # фиксируем форму: шейп-ключи в меш, модификаторы (маски под одеждой) применит экспорт
    for o in bpy.data.objects:
        if o.type == "MESH":
            if o.data.shape_keys:
                bpy.context.view_layer.objects.active = o
                o.select_set(True)
                bpy.ops.object.shape_key_remove(all=True, apply_mix=True)
                o.select_set(False)
            for m in list(o.modifiers):
                if m.type == "SUBSURF":
                    o.modifiers.remove(m)
    if spec.get("mask", True):          # маска есть у всех тел, в игре видна только у безликих
        add_mask(basemesh, rig)
    add_face_keys(basemesh)
    # текстуры не больше 1024 — в игре людей видно с нескольких метров, а размер сборки важен
    for img in bpy.data.images:
        if img.size[0] > 1024 or img.size[1] > 1024:
            k = 1024.0 / max(img.size[0], img.size[1])
            img.scale(max(1, int(img.size[0] * k)), max(1, int(img.size[1] * k)))
    os.makedirs(OUT, exist_ok=True)
    path = os.path.join(OUT, bid + ".glb")
    bpy.ops.object.select_all(action="DESELECT")
    for o in bpy.data.objects:
        o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_apply=True,
                              export_animations=False, export_skins=True, export_yup=True,
                              export_image_format="AUTO")
    names = [o.name for o in bpy.data.objects]
    print("BUILT", bid, path, "rig:", rig.name if rig else None, "objects:", names)
    if rig:
        print("BONES", bid, [b.name for b in rig.data.bones])


# формы лица, которые нужны игре: моргание, речь (виземы), немного мимики
FACE_KEYS = ["eyeBlinkLeft", "eyeBlinkRight", "jawOpen", "mouthSmileLeft", "mouthSmileRight", "browInnerUp",
             "browDownLeft", "browDownRight", "aa_ah_ax_01", "ey_eh_uh_04", "ow_08", "p_b_m_21", "f_v_18",
             "sh_ch_jh_zh_16", "d_t_n_19", "l_14"]


def add_face_keys(basemesh):
    """Моргание и речь: виземы и лицевые единицы MPFB как шейп-ключи тела и всего, что на лице
    (брови, ресницы, зубы). Маски под одеждой применяются заранее с сохранением ключей."""
    try:
        FaceService.load_targets(basemesh, load_microsoft_visemes=True, load_meta_visemes=False, load_arkit_faceunits=True)
    except Exception as e:
        print("FACE: не загрузились", e)
        return
    kb = basemesh.data.shape_keys.key_blocks
    for k in list(kb)[1:]:
        if k.name not in FACE_KEYS:
            basemesh.shape_key_remove(k)
    FaceService.interpolate_targets(basemesh)
    for o in list(bpy.data.objects):
        if o.type == "MESH":
            apply_mods_keep_keys(o)
    print("FACE: ключей", len(basemesh.data.shape_keys.key_blocks) - 1)


def _activate(o):
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = o
    o.select_set(True)


def apply_mods_keep_keys(obj):
    """Применить все модификаторы, кроме арматуры, не потеряв шейп-ключи (Blender так не умеет напрямую):
    каждый ключ запекается в копию с применёнными модификаторами, потом копии собираются обратно."""
    mods = [m.name for m in obj.modifiers if m.type != "ARMATURE"]
    if not mods:
        return
    keys = obj.data.shape_keys
    if not keys or len(keys.key_blocks) <= 1:
        _activate(obj)
        for m in mods:
            bpy.ops.object.modifier_apply(modifier=m)
        return
    names = [k.name for k in keys.key_blocks[1:]]
    copies = []
    for nm in names:
        c = obj.copy()
        c.data = obj.data.copy()
        bpy.context.collection.objects.link(c)
        for k in c.data.shape_keys.key_blocks:
            k.value = 1.0 if k.name == nm else 0.0
        _activate(c)
        bpy.ops.object.shape_key_remove(all=True, apply_mix=True)
        for m in list(c.modifiers):
            if m.type == "ARMATURE":
                c.modifiers.remove(m)
            else:
                bpy.ops.object.modifier_apply(modifier=m.name)
        c.name = nm
        copies.append(c)
    for k in obj.data.shape_keys.key_blocks:
        k.value = 0.0
    _activate(obj)
    bpy.ops.object.shape_key_remove(all=True, apply_mix=True)
    for m in mods:
        bpy.ops.object.modifier_apply(modifier=m)
    bpy.ops.object.select_all(action="DESELECT")
    for c in copies:
        c.select_set(True)
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.join_shapes()
    for k, nm in zip(obj.data.shape_keys.key_blocks[1:], names):
        k.name = nm
    for c in copies:
        bpy.data.objects.remove(c, do_unlink=True)


def add_mask(body, rig):
    """Гладкая фарфоровая маска по форме лица (для «безликих»): копия передней части головы,
    сглаженная до исчезновения черт, чуть выдвинутая наружу, на кости head."""
    import bmesh
    me = body.data
    hg = body.vertex_groups.get("head")
    bg = body.vertex_groups.get("body")
    if hg is None:
        print("MASK: нет группы head")
        return
    def w(v, g):
        for e in v.groups:
            if e.group == g.index:
                return e.weight
        return 0.0
    head = [v for v in me.vertices if w(v, hg) > 0.6 and (bg is None or w(v, bg) > 0.5)]
    ys = [v.co.y for v in head]
    zs = [v.co.z for v in head]
    ymin, ymax = min(ys), max(ys)
    zmin, zmax = min(zs), max(zs)
    front = set(v.index for v in head
                if v.co.y < ymin + (ymax - ymin) * 0.45 and abs(v.co.x) < 0.072
                and v.co.z > zmin + (zmax - zmin) * 0.08 and v.co.z < zmin + (zmax - zmin) * 0.86)
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.verts.ensure_lookup_table()
    keep_faces = [f for f in bm.faces if all(v.index in front for v in f.verts)]
    drop = [f for f in bm.faces if f not in set(keep_faces)]
    bmesh.ops.delete(bm, geom=drop, context="FACES_ONLY")
    loose = [v for v in bm.verts if not v.link_faces]
    bmesh.ops.delete(bm, geom=loose, context="VERTS")
    mme = bpy.data.meshes.new("mask")
    bm.to_mesh(mme)
    bm.free()
    mask = bpy.data.objects.new(body.name.split(".")[0] + ".mask", mme)
    bpy.context.collection.objects.link(mask)
    mask.matrix_world = body.matrix_world.copy()
    for vg in list(mask.vertex_groups):
        mask.vertex_groups.remove(vg)
    # черты лица стираем сглаживанием, потом выдвигаем наружу и даём толщину
    sm = mask.modifiers.new("smooth", "SMOOTH")
    sm.factor = 1.0
    sm.iterations = 45
    disp = mask.modifiers.new("out", "DISPLACE")
    disp.strength = 0.007
    disp.mid_level = 0.0
    so = mask.modifiers.new("thick", "SOLIDIFY")
    so.thickness = 0.004
    so.offset = 1.0
    sub = mask.modifiers.new("sub", "SUBSURF")
    sub.levels = 1
    bpy.context.view_layer.objects.active = mask
    for m in list(mask.modifiers):
        bpy.ops.object.modifier_apply(modifier=m.name)
    for p in mask.data.polygons:
        p.use_smooth = True
    mat = bpy.data.materials.new("mask_porcelain")
    mat.use_nodes = True
    pr = mat.node_tree.nodes.get("Principled BSDF")
    pr.inputs["Base Color"].default_value = (0.86, 0.84, 0.8, 1.0)
    pr.inputs["Roughness"].default_value = 0.22
    mask.data.materials.append(mat)
    g = mask.vertex_groups.new(name="head")
    g.add(list(range(len(mask.data.vertices))), 1.0, "REPLACE")
    if rig:
        am = mask.modifiers.new("Armature", "ARMATURE")
        am.object = rig
        mask.parent = rig
        mask.matrix_parent_inverse = rig.matrix_world.inverted()
    print("MASK: вершин", len(mask.data.vertices))


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    ids = argv or list(BODIES)
    for bid in ids:
        build(bid, BODIES[bid])


main()
