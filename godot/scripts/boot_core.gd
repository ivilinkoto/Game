extends Control
## Стартов екран: обновяване само на променените файлове (без да се тегли цялото APK).
##
## Как работи:
##  1. В APK-то има base_manifest.json – списък с всички файлове на играта и техния SHA-256.
##  2. При всяко ново издание GitHub публикува manifest.json (същият списък за новата версия),
##     а VPS-ът раздава самите файлове по техния хеш: http://<сървър>/content/files/<sha256>.
##  3. Тук сравняваме: файловете, които се различават от тези в APK-то, трябва да са в кръпката.
##     Липсващите в кеша (user://content/) се теглят, всеки се проверява по SHA-256.
##  4. От тях се сглобява user://patch.pck (PCKPacker) и се зарежда върху файловете на APK-то.
##  5. Чак тогава се отваря играта (main.tscn) – вече с новите файлове.
## Ако се е променило нещо, което не може да се смени така (двигателят, настройките на проекта,
## разрешенията на Android), „base“ е различен – тогава играта предлага цялото APK (updater.gd).
##
## Тук нарочно не се ползват другите скриптове на играта – те трябва да се заредят след кръпката.
## Този файл (boot_core.gd) самият може да се обновява с кръпка: стартовият boot.gd (в APK-то)
## първо зарежда последната кръпка и чак после зарежда него.
##
## Всяка версия на кръпката е в отделен файл (user://patch_<build>.pck): заредената не се презаписва
## (иначе играта чете грешни данни – сив екран). Старите се трият при следващото пускане.

const MANIFEST_URL := "https://github.com/ivilinkoto/Game/releases/latest/download/manifest.json"
const FILES_URL := "http://45.144.155.205/content/files/"
const LEGACY_PATCH := "user://patch.pck"
const INFO := "user://patch.json"
const CACHE := "user://content/"
const SKIP := ["project.binary", "base.json", "base_manifest.json"]

var base := ""                 # отпечатъкът на „основата“ (двигател + настройки) в това APK
var base_files := {}           # път -> sha256 (файловете в APK-то)
var http: HTTPRequest
var status: Label
var bar: ProgressBar
var queue := []                # [път, sha256, размер] за теглене
var need := {}                 # път -> sha256 (всичко, което трябва да е в кръпката)
var manifest := {}
var total_bytes := 0
var done_bytes := 0
var cur_file := []
var manifest_url := MANIFEST_URL
var files_url := FILES_URL


func _ready() -> void:
	_ui()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--manifest="):
			manifest_url = a.get_slice("=", 1)
		elif a.begins_with("--files="):
			files_url = a.get_slice("=", 1)
	base = str(_read_json("res://base.json").get("base", ""))
	var bm := _read_json("res://base_manifest.json")
	base_files = bm.get("files", {})
	if base == "" or base_files.is_empty() or "--server" in OS.get_cmdline_user_args():
		_start_game()            # версия от редактора/тестове или сървър – без обновяване
		return
	http = HTTPRequest.new()
	http.timeout = 8.0
	add_child(http)
	http.request_completed.connect(_on_manifest)
	status.text = "Проверка за обновяване…"
	if http.request(manifest_url) != OK:
		_start_game()


func _ui() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.045, 0.07)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	box.custom_minimum_size = Vector2(560, 0)
	box.add_theme_constant_override("separation", 14)
	add_child(box)
	var title := Label.new()
	title.text = "CARGO STATE"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 52)
	title.add_theme_color_override("font_color", Color(1.0, 0.62, 0.16))
	box.add_child(title)
	status = Label.new()
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status.add_theme_font_size_override("font_size", 22)
	status.add_theme_color_override("font_color", Color(0.8, 0.85, 0.92))
	box.add_child(status)
	bar = ProgressBar.new()
	bar.custom_minimum_size = Vector2(560, 16)
	bar.show_percentage = false
	bar.visible = false
	var bgs := StyleBoxFlat.new()
	bgs.bg_color = Color(1, 1, 1, 0.08)
	bgs.set_corner_radius_all(8)
	var fg := StyleBoxFlat.new()
	fg.bg_color = Color(1.0, 0.62, 0.16)
	fg.set_corner_radius_all(8)
	bar.add_theme_stylebox_override("background", bgs)
	bar.add_theme_stylebox_override("fill", fg)
	box.add_child(bar)


func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	return d if d is Dictionary else {}


## Вече изтеглената кръпка (ако е за същото APK)
## Пътят до текущата кръпка (или "")
func _current_pck() -> String:
	var info := _read_json(INFO)
	if info.is_empty() or str(info.get("base", "")) != base or base == "":
		return ""
	var p := "user://" + str(info.get("pck", "")) if info.has("pck") else LEGACY_PATCH
	return p if FileAccess.file_exists(p) else ""


func _on_manifest(result: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		_start_game()
		return
	var m = JSON.parse_string(body.get_string_from_utf8())
	if not (m is Dictionary) or not m.has("files"):
		_start_game()
		return
	manifest = m
	var info := _read_json(INFO)
	var have_build := int(info.get("build", 0)) if str(info.get("base", "")) == base else 0
	have_build = maxi(have_build, int(ProjectSettings.get_setting("application/config/build", 0)))
	if str(m.get("base", "")) != base or int(m.get("build", 0)) <= have_build:
		_start_game()              # няма ново или трябва цяло APK (updater.gd ще предложи)
		return
	# какво трябва да е в кръпката и какво от него още го няма в кеша
	DirAccess.make_dir_recursive_absolute(CACHE)
	var files: Dictionary = m["files"]
	for path in files:
		if path in SKIP:
			continue
		var e: Array = files[path]
		if base_files.has(path) and (base_files[path] as Array)[0] == e[0]:
			continue
		need[path] = e[0]
		if not FileAccess.file_exists(CACHE + e[0]):
			queue.append([path, e[0], int(e[1])])
			total_bytes += int(e[1])
	bar.visible = true
	http.request_completed.disconnect(_on_manifest)
	http.request_completed.connect(_on_file)
	http.timeout = 60.0
	_next()


func _next() -> void:
	if queue.is_empty():
		_build_patch()
		return
	cur_file = queue.pop_front()
	status.text = "Обновяване до %s: %.1f / %.1f MB" % [manifest.get("version", "?"), done_bytes / 1048576.0, total_bytes / 1048576.0]
	bar.value = 100.0 * done_bytes / maxf(total_bytes, 1)
	if http.request(files_url + cur_file[1]) != OK:
		_fail()


func _on_file(result: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		_fail()
		return
	# проверка: файлът трябва да е точно този от списъка (иначе не се ползва)
	var hc := HashingContext.new()
	hc.start(HashingContext.HASH_SHA256)
	hc.update(body)
	if hc.finish().hex_encode() != cur_file[1]:
		_fail()
		return
	var f := FileAccess.open(CACHE + cur_file[1], FileAccess.WRITE)
	if f == null:
		_fail()
		return
	f.store_buffer(body)
	f.close()
	done_bytes += body.size()
	_next()


## Нова кръпка от всички файлове, които се различават от APK-то
func _build_patch() -> void:
	status.text = "Подготовка на файловете…"
	bar.value = 100.0
	await get_tree().process_frame
	var pck_name := "patch_%d.pck" % int(manifest.get("build", 0))
	var tmp := "user://" + pck_name + ".new"
	var pk := PCKPacker.new()
	if pk.pck_start(tmp) != OK:
		_fail()
		return
	for path in need:
		if pk.add_file("res://" + path, CACHE + need[path]) != OK:
			_fail()
			return
	if pk.flush() != OK:
		_fail()
		return
	DirAccess.rename_absolute(tmp, "user://" + pck_name)
	var f := FileAccess.open(INFO, FileAccess.WRITE)
	f.store_string(JSON.stringify({"base": base, "build": int(manifest.get("build", 0)), "version": str(manifest.get("version", "")),
		"files": need.keys(), "pck": pck_name}))
	f.close()
	ProjectSettings.load_resource_pack("user://" + pck_name, true)
	_prune()
	_start_game()


## Махаме от кеша файловете, които вече не трябват
func _prune() -> void:
	var keep := {}
	for p in need:
		keep[need[p]] = true
	var d := DirAccess.open(CACHE)
	if d == null:
		return
	for fn in d.get_files():
		if not keep.has(fn):
			d.remove(fn)


func _fail() -> void:
	status.text = "Обновяването не успя – ще опитам при следващото пускане"
	await get_tree().create_timer(1.2).timeout
	_start_game()


## Глобалните скриптове (Audio, Settings) са заредени преди кръпката – ако са в нея, презареждаме ги
func _reload_autoloads() -> void:
	var info := _read_json(INFO)
	if str(info.get("base", "")) != base or _current_pck() == "":
		return
	var patched: Array = info.get("files", [])
	for n in ["Audio", "Settings"]:
		var node := get_node_or_null("/root/" + n)
		if node == null or node.get_script() == null:
			continue
		var path: String = (node.get_script() as Script).resource_path
		if not (path.trim_prefix("res://") in patched):
			continue
		var scr: Script = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
		if scr == null:
			continue
		for c in node.get_children():
			c.free()
		node.set_script(scr)
		if node.has_method("_ready"):
			node.call("_ready")
		node.set_process(node.has_method("_process"))


func _start_game() -> void:
	_reload_autoloads()
	get_tree().call_deferred("change_scene_to_file", "res://main.tscn")
