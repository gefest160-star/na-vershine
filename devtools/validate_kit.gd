extends SceneTree
## Консольная проверка кита:
##   godot --headless --path . --import            (один раз после экспорта из Blender)
##   godot --headless --path . --script res://devtools/validate_kit.gd
## Код выхода 0 — всё в порядке, 1 — есть ошибки. Отчёт также пишется в models/kit/kit_report_godot.txt.

const Validator := preload("res://devtools/kit_validator.gd")


func _initialize() -> void:
	var res: Dictionary = Validator.run()
	var txt: String = Validator.report_text(res)
	print(txt)
	var f := FileAccess.open("res://models/kit/kit_report_godot.txt", FileAccess.WRITE)
	if f:
		f.store_string(txt + "\n")
	quit(1 if int(res.fail) > 0 else 0)
