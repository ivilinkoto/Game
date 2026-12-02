extends Control
## Стартов екран (най-малката част, която остава в APK-то и не се обновява с кръпка):
##  1. зарежда последната изтеглена кръпка (user://patch_<build>.pck), ако е за това APK;
##  2. трие старите кръпки;
##  3. пуска boot_core.gd – вече от кръпката, ако е обновен там. Той проверява за обновяване,
##     тегли променените файлове и отваря играта.
## Тук не се ползват други скриптове на играта, за да не се заредят преди кръпката.

const INFO := "user://patch.json"


func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	return d if d is Dictionary else {}


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var base := str(_read_json("res://base.json").get("base", ""))
	var info := _read_json(INFO)
	var current := ""
	if base != "" and str(info.get("base", "")) == base:
		current = str(info.get("pck", "patch.pck"))
		if FileAccess.file_exists("user://" + current):
			ProjectSettings.load_resource_pack("user://" + current, true)
		else:
			current = ""
	# старите кръпки (никоя не е заредена от тях)
	var d := DirAccess.open("user://")
	if d != null:
		for fn in d.get_files():
			if fn.begins_with("patch") and (fn.ends_with(".pck") or fn.ends_with(".pck.new")) and fn != current:
				d.remove(fn)
	var core: GDScript = load("res://scripts/boot_core.gd")
	var n: Control = core.new()
	n.name = "Core"
	add_child(n)
