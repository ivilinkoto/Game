extends CanvasLayer
## Проверка за нова версия и обновяване от самата игра.
## 1) При пускане чете version.json от последния Release в GitHub.
## 2) Ако номерът (build) е по-голям от този на играта – показва прозорец с промените.
## 3) „Обнови“ тегли новия APK в папката на играта и показва напредъка (MB, %, скорост).
## 4) Отваря прозореца на Android за инсталиране (вграденият FileProvider на Godot).
##    Android винаги иска от играча едно натискане „Инсталиране“ – така е заради сигурността.

var version_url := "https://github.com/ivilinkoto/Game/releases/latest/download/version.json"
const RELEASES_URL := "https://github.com/ivilinkoto/Game/releases/latest"
const APK_PATH := "user://update.apk"
const ACCENT := Color(0.95, 0.66, 0.23)

var info := {}
var http: HTTPRequest
var panel: PanelContainer
var title: Label
var notes: Label
var bar: ProgressBar
var bar_label: Label
var btn_update: Button
var btn_later: Button
var downloading := false
var dl_start := 0
var dl_last_bytes := 0
var dl_last_time := 0
var speed := 0.0


## Отпечатъкът на „основата“ в това APK (двигател, настройки, разрешения)
static func own_base() -> String:
	if not FileAccess.file_exists("res://base.json"):
		return ""
	var d = JSON.parse_string(FileAccess.get_file_as_string("res://base.json"))
	return str(d.get("base", "")) if d is Dictionary else ""


## Изтеглената кръпка (само променените файлове) – ако е за това APK
static func patch_info() -> Dictionary:
	if not FileAccess.file_exists("user://patch.json"):
		return {}
	var d = JSON.parse_string(FileAccess.get_file_as_string("user://patch.json"))
	if not (d is Dictionary) or str(d.get("base", "")) != own_base() or own_base() == "":
		return {}
	return d


static func current_build() -> int:
	return maxi(int(ProjectSettings.get_setting("application/config/build", 0)), int(patch_info().get("build", 0)))


static func current_version() -> String:
	var p := patch_info()
	if int(p.get("build", 0)) > int(ProjectSettings.get_setting("application/config/build", 0)):
		return str(p.get("version", "?"))
	return str(ProjectSettings.get_setting("application/config/version", "?"))


func _ready() -> void:
	layer = 30
	_build_ui()
	panel.visible = false
	http = HTTPRequest.new()
	http.timeout = 15.0
	add_child(http)
	http.request_completed.connect(_on_version)
	if current_build() <= 0:
		return            # версия от редактора / тестове – не проверяваме
	check()


func check() -> void:
	http.request(version_url)


func _style(color: Color, radius := 18, border := Color(1, 1, 1, 0.1)) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(radius)
	sb.border_color = border
	sb.set_border_width_all(2)
	sb.shadow_color = Color(0, 0, 0, 0.5)
	sb.shadow_size = 12
	sb.content_margin_left = 28
	sb.content_margin_right = 28
	sb.content_margin_top = 22
	sb.content_margin_bottom = 22
	return sb


func _btn(text: String, color: Color, dark_text: bool) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(220, 60)
	b.add_theme_font_size_override("font_size", 24)
	for st in ["normal", "hover", "pressed", "focus"]:
		var c := color.lightened(0.12) if st == "hover" else (color.darkened(0.15) if st == "pressed" else color)
		var sb := _style(c, 12, Color(0, 0, 0, 0))
		sb.shadow_size = 0
		sb.content_margin_top = 8
		sb.content_margin_bottom = 8
		b.add_theme_stylebox_override(st, sb)
	b.add_theme_color_override("font_color", Color(0.08, 0.08, 0.1) if dark_text else Color.WHITE)
	return b


func _build_ui() -> void:
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.55)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _style(Color(0.05, 0.07, 0.1, 0.97), 22, ACCENT))
	panel.custom_minimum_size = Vector2(620, 0)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(shade)
	root.add_child(center)
	center.add_child(panel)
	add_child(root)
	panel.visibility_changed.connect(func(): root.visible = panel.visible)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	panel.add_child(col)
	title = Label.new()
	title.add_theme_font_size_override("font_size", 30)
	title.add_theme_color_override("font_color", ACCENT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(title)
	notes = Label.new()
	notes.add_theme_font_size_override("font_size", 19)
	notes.add_theme_color_override("font_color", Color(0.8, 0.84, 0.9))
	notes.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	notes.custom_minimum_size = Vector2(560, 0)
	notes.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(notes)
	bar = ProgressBar.new()
	bar.custom_minimum_size = Vector2(0, 18)
	bar.show_percentage = false
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(1, 1, 1, 0.1)
	bg.set_corner_radius_all(9)
	var fg := StyleBoxFlat.new()
	fg.bg_color = ACCENT
	fg.set_corner_radius_all(9)
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fg)
	bar.visible = false
	col.add_child(bar)
	bar_label = Label.new()
	bar_label.add_theme_font_size_override("font_size", 18)
	bar_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bar_label.visible = false
	col.add_child(bar_label)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 18)
	btn_update = _btn("ОБНОВИ", ACCENT, true)
	btn_later = _btn("ПО-КЪСНО", Color(0.2, 0.26, 0.34), false)
	row.add_child(btn_update)
	row.add_child(btn_later)
	col.add_child(row)
	btn_update.pressed.connect(_start_download)
	btn_later.pressed.connect(func():
		if downloading:
			http.cancel_request()
			downloading = false
		panel.visible = false)


func _on_version(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		return
	var data = JSON.parse_string(body.get_string_from_utf8())
	if not (data is Dictionary) or int(data.get("build", 0)) <= current_build():
		return
	# същата „основа“ – новите файлове се теглят сами при следващото пускане (boot.gd), без цяло APK
	if own_base() != "" and str(data.get("base", "")) == own_base():
		return
	info = data
	title.text = "Има нова версия %s" % data.get("version", "")
	var mb := float(data.get("size", 0)) / 1048576.0
	notes.text = "%s\n\nТвоята версия: %s   ·   Размер: %.0f MB" % [str(data.get("notes", "")), current_version(), mb]
	panel.visible = true


func _start_download() -> void:
	if downloading:
		return
	downloading = true
	btn_update.disabled = true
	btn_later.text = "ОТКАЖИ"
	bar.visible = true
	bar_label.visible = true
	bar_label.text = "Свързване…"
	if FileAccess.file_exists(APK_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(APK_PATH))
	http.request_completed.disconnect(_on_version)
	http.request_completed.connect(_on_downloaded)
	http.download_file = APK_PATH
	http.timeout = 0.0
	http.download_chunk_size = 262144
	dl_start = Time.get_ticks_msec()
	dl_last_time = dl_start
	dl_last_bytes = 0
	var url: String = info.get("apk", RELEASES_URL)
	if http.request(url) != OK:
		_fail()


func _process(_delta: float) -> void:
	if not downloading:
		return
	var got := http.get_downloaded_bytes()
	var total := http.get_body_size()
	if total <= 0:
		total = int(info.get("size", 0))
	var now := Time.get_ticks_msec()
	if now - dl_last_time > 500:
		var inst := float(got - dl_last_bytes) / ((now - dl_last_time) / 1000.0)
		speed = inst if speed == 0.0 else lerpf(speed, inst, 0.3)
		dl_last_bytes = got
		dl_last_time = now
	if total > 0:
		bar.value = 100.0 * got / total
		bar_label.text = "%.1f / %.1f MB   ·   %d%%   ·   %.1f MB/s" % [got / 1048576.0, total / 1048576.0, int(bar.value), speed / 1048576.0]
	else:
		bar_label.text = "%.1f MB" % (got / 1048576.0)


func _on_downloaded(result: int, code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	downloading = false
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		_fail()
		return
	bar.value = 100.0
	bar_label.text = "Изтеглено. Отваря се инсталирането…"
	btn_later.text = "ЗАТВОРИ"
	btn_update.text = "ИНСТАЛИРАЙ"
	btn_update.disabled = false
	btn_update.pressed.disconnect(_start_download)
	btn_update.pressed.connect(_install)
	_install()


func _install() -> void:
	var path := ProjectSettings.globalize_path(APK_PATH)
	if OS.shell_open(path) != OK:
		# резервен вариант: изтегляне през браузъра
		bar_label.text = "Отваряне през браузъра…"
		OS.shell_open(str(info.get("apk", RELEASES_URL)))


func _fail() -> void:
	downloading = false
	btn_update.disabled = false
	btn_later.text = "ПО-КЪСНО"
	bar_label.text = "Неуспешно изтегляне. Опитай пак или изтегли от сайта."
