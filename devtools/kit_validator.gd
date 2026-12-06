extends RefCounted
## Проверка моделей кита после импорта в Godot.
## Blender при экспорте пишет models/kit/kit_manifest.json: ожидаемые габариты, треугольники, материалы, текстуры.
## Здесь каждая модель загружается так, как её видит игра, и сверяется с манифестом.
## Ловит: сломанный масштаб/поворот, потерянные материалы и текстуры, пропавшие UV/нормали, лишнюю геометрию.

const DIR := "res://models/kit/"
const TOL := 0.01          # допуск по габаритам, м
const TRI_TOL := 0.02      # допуск по числу треугольников (2 %)


## Возвращает {"rows": [...], "ok": n, "warn": n, "fail": n, "W", "H", "T"}.
## Строка: {"name", "status" ("OK"/"WARN"/"FAIL"), "problems": [], "warnings": [], "notes": [], "size": Vector3, "tris": int, "mats": int}.
static func run(dir: String = DIR) -> Dictionary:
	var res := {"rows": [], "ok": 0, "warn": 0, "fail": 0}
	var f := FileAccess.open(dir + "kit_manifest.json", FileAccess.READ)
	if f == null:
		res.fail = 1
		res.rows.append({"name": "kit_manifest.json", "status": "FAIL", "problems": ["манифест не найден, запустите blender/build_kit.py"], "warnings": [], "notes": [], "size": Vector3.ZERO, "tris": 0, "mats": 0})
		return res
	var man: Dictionary = JSON.parse_string(f.get_as_text())
	res.W = float(man.W)
	res.H = float(man.H)
	res.T = float(man.T)
	var names: Array = man.assets.keys()
	names.sort()
	for n in names:
		var row := _check(dir, n, man.assets[n], man)
		res.rows.append(row)
		res[row.status.to_lower()] += 1
	return res


static func _check(dir: String, name: String, exp: Dictionary, man: Dictionary) -> Dictionary:
	var row := {"name": name, "status": "OK", "problems": [], "warnings": [], "notes": [], "size": Vector3.ZERO, "tris": 0, "mats": 0}
	var path: String = dir + String(exp.file)
	if not ResourceLoader.exists(path):
		row.problems.append("файл не импортирован: " + path)
		row.status = "FAIL"
		return row
	var ps := load(path) as PackedScene
	if ps == null:
		row.problems.append("не загружается как сцена")
		row.status = "FAIL"
		return row
	var root := ps.instantiate() as Node3D
	var st := {"aabb": AABB(), "first": true, "tris": 0, "mats": {}, "tex": {}, "meshes": 0}
	_walk(root, Transform3D.IDENTITY, st, row)

	# Габариты: сравниваем с тем, что посчитал Blender (оси уже переведены в систему Godot).
	var amin := Vector3(exp.aabb_min[0], exp.aabb_min[1], exp.aabb_min[2])
	var asize := Vector3(exp.aabb_size[0], exp.aabb_size[1], exp.aabb_size[2])
	var got: AABB = st.aabb
	row.size = got.size
	if st.meshes == 0:
		row.problems.append("нет ни одного меша")
	elif not (got.position.is_equal_approx(amin) or (got.position - amin).abs().length() < TOL) \
			or (got.size - asize).abs().length() > TOL:
		row.problems.append("габариты %s (ждали %s), начало %s (ждали %s) — проверьте Apply Scale/Rotation и оси" % [_v(got.size), _v(asize), _v(got.position), _v(amin)])
	# Модули фасада обязаны совпадать с сеткой кита, иначе между ними будут щели.
	if name.begins_with("facade_") and st.meshes > 0:
		# Ширина строго по сетке; по высоте допускаются выступы (козырёк, крыльцо), но не меньше этажа.
		if absf(got.size.x - float(man.W)) > TOL or got.size.y < float(man.H) - TOL:
			row.problems.append("модуль фасада не попадает в сетку %.2f × %.2f м" % [man.W, man.H])
		elif got.size.y > float(man.H) + TOL:
			row.notes.append("выступает за этаж на %.2f м (козырёк/крыльцо)" % (got.size.y - float(man.H)))
	if name.begins_with("corner") and st.meshes > 0 and absf(got.size.x - float(man.T)) > 0.15:
		row.notes.append("угол шире стены на %.2f м (пилястра)" % (got.size.x - float(man.T)))

	# Треугольники: сильное расхождение = потерянная или задвоенная геометрия.
	row.tris = st.tris
	var et := int(exp.tris)
	if et > 0 and absf(st.tris - et) > maxf(2.0, et * TRI_TOL):
		row.problems.append("треугольников %d, в Blender было %d" % [st.tris, et])

	# Материалы и текстуры.
	row.mats = st.mats.size()
	for m in exp.materials:
		if not st.mats.has(m):
			row.problems.append("нет материала " + String(m))
	for t in exp.textures:
		if not st.tex.has(String(t).get_file()):
			row.problems.append("текстура не подхватилась: " + String(t))
	if root.scale != Vector3.ONE:
		row.problems.append("масштаб корня %s" % _v(root.scale))
	root.free()

	if not row.problems.is_empty():
		row.status = "FAIL"
	elif not row.warnings.is_empty():
		row.status = "WARN"
	return row


static func _walk(n: Node, xf: Transform3D, st: Dictionary, row: Dictionary) -> void:
	if n is Node3D:
		xf = xf * (n as Node3D).transform
		var sc := (n as Node3D).scale
		if not sc.is_equal_approx(Vector3.ONE):
			row.problems.append("узел %s со scale %s (не применён в Blender)" % [n.name, _v(sc)])
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		var mi := n as MeshInstance3D
		var mesh := mi.mesh
		var box := xf * mesh.get_aabb()
		if st.first:
			st.aabb = box
			st.first = false
		else:
			st.aabb = st.aabb.merge(box)
		st.meshes += 1
		for i in mesh.get_surface_count():
			var am := mesh as ArrayMesh
			if am:
				var ic := am.surface_get_array_index_len(i)
				st.tris += (ic if ic > 0 else am.surface_get_array_len(i)) / 3
				var fmt := am.surface_get_format(i)
				if fmt & Mesh.ARRAY_FORMAT_TEX_UV == 0:
					row.problems.append("%s: нет UV" % mi.name)
				if fmt & Mesh.ARRAY_FORMAT_NORMAL == 0:
					row.problems.append("%s: нет нормалей" % mi.name)
			var mat := mi.get_surface_override_material(i)
			if mat == null:
				mat = mesh.surface_get_material(i)
			if mat == null:
				row.problems.append("%s: поверхность %d без материала" % [mi.name, i])
				continue
			st.mats[mat.resource_name] = true
			if mat is BaseMaterial3D:
				var bm := mat as BaseMaterial3D
				for tx in [bm.albedo_texture, bm.normal_texture, bm.roughness_texture, bm.metallic_texture]:
					if tx != null and tx.resource_path != "":
						st.tex[tx.resource_path.get_file()] = true
				if bm.cull_mode == BaseMaterial3D.CULL_DISABLED and bm.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and not row.warnings.has("двусторонний"):
					row.warnings.append("двусторонний")
				if bm.normal_texture != null and am and am.surface_get_format(i) & Mesh.ARRAY_FORMAT_TANGENT == 0:
					row.problems.append("%s: карта нормалей без тангенсов" % mi.name)
	for c in n.get_children():
		_walk(c, xf, st, row)


static func _v(v: Vector3) -> String:
	return "(%.2f, %.2f, %.2f)" % [v.x, v.y, v.z]


## Текстовый отчёт для консоли и экрана.
static func report_text(res: Dictionary, only_bad: bool = false) -> String:
	var lines: PackedStringArray = []
	lines.append("Проверка кита: %d OK, %d с замечаниями, %d с ошибками" % [res.ok, res.warn, res.fail])
	for r in res.rows:
		if only_bad and r.status == "OK":
			continue
		lines.append("  [%s] %-22s %5d тр.  %d мат.  %.2f×%.2f×%.2f м" % [r.status, r.name, r.tris, r.mats, r.size.x, r.size.y, r.size.z])
		for p in r.problems:
			lines.append("        ✗ " + String(p))
		for p in r.warnings:
			lines.append("        ! " + ("материал без отсечения задних граней (двусторонний) — лишняя нагрузка" if p == "двусторонний" else String(p)))
		for p in r.notes:
			lines.append("        · " + String(p))
	return "\n".join(lines)
