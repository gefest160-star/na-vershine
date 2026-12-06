extends SceneTree
## Контрольный лист моделей: godot --path . -s tools/prop_sheet.gd -- --out=<dir> [--ids=a,b]
## Для каждой модели — кадр спереди-сбоку (камера со стороны +Z) и строка с габаритом.
## Красная полоса на полу показывает +Z — «лицо» предмета.

func _init() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else ""
	var out: String = args.get("out", "user://props")
	DirAccess.make_dir_recursive_absolute(out)
	var ids: Array = []
	if args.has("ids"):
		ids = Array(String(args["ids"]).split(","))
	else:
		for d in DirAccess.get_directories_at("res://assets/ph/models"):
			ids.append(d)
	var vp := SubViewport.new()
	vp.size = Vector2i(512, 512)
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.msaa_3d = Viewport.MSAA_4X
	root.add_child(vp)
	var w := Node3D.new()
	vp.add_child(w)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.35, 0.37, 0.4)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.6, 0.6)
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	we.environment = env
	w.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.8, 0.5, 0)
	sun.light_energy = 1.4
	w.add_child(sun)
	var cam := Camera3D.new()
	cam.fov = 35.0
	w.add_child(cam)
	cam.current = true
	var arrow := MeshInstance3D.new()
	var am := BoxMesh.new()
	am.size = Vector3(0.04, 0.01, 0.4)
	arrow.mesh = am
	var amat := StandardMaterial3D.new()
	amat.albedo_color = Color(1, 0.1, 0.1)
	amat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	arrow.material_override = amat
	w.add_child(arrow)
	await process_frame
	var lines: PackedStringArray = []
	for id in ids:
		var bb := P.box(id)
		var n := P.put(w, id, Vector3.ZERO, 0.0)
		if n == null:
			lines.append("%s: НЕТ" % id)
			continue
		var s := bb.size
		var r := maxf(s.x, maxf(s.y, s.z))
		arrow.scale = Vector3.ONE * maxf(r, 0.3)
		arrow.position = Vector3(0, 0.005, maxf(s.z, 0.3) * 0.5 + 0.2 * maxf(r, 0.3))
		cam.look_at_from_position(Vector3(r * 1.1, s.y * 0.6 + r * 0.7, r * 2.6), Vector3(0, s.y * 0.45, 0))
		for i in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		vp.get_texture().get_image().save_png("%s/%s.png" % [out, id])
		lines.append("%s: %.2f x %.2f x %.2f" % [id, s.x, s.y, s.z])
		n.queue_free()
		await process_frame
	var f := FileAccess.open(out + "/sizes.txt", FileAccess.WRITE)
	f.store_string("\n".join(lines))
	f.close()
	print("PROPS done: ", lines.size())
	quit()
