extends CanvasLayer
## Интерфейс: профил (пари, ранг), поръчка с напредък, скоростомер, съобщения и чат.

signal chat_submitted(text: String)
signal lights_pressed
signal service_pressed(kind: String)
const Icons := preload("res://scripts/icons.gd")

const ACCENT := Color(0.95, 0.66, 0.23)
const PANEL := Color(0.05, 0.07, 0.1, 0.78)
const Speedo := preload("res://scripts/speedometer.gd")

var root: Control
var avatar_label: Label
var name_label: Label
var rank_chip: PanelContainer
var rank_label: Label
var money_label: Label
var deliveries_label: Label
var online_label: Label

var job_card: PanelContainer
var job_stripe: ColorRect
var job_label: Label
var hint_label: Label
var pay_chip: PanelContainer
var pay_label: Label
var progress: ProgressBar
var progress_label: Label

var speedo: Control
var toast_box: PanelContainer
var toast_label: Label
var toast_time := 0.0
var chat_log: VBoxContainer
var chat_input: LineEdit
var chat_lines: Array = []       # [Control, време на изчезване]
var minimap_slot := Vector2(20, 132)
var speedo_menu: PanelContainer
var lights_btn: TextureButton
var menu_time := 0.0
var players_panel: PanelContainer
var players_box: VBoxContainer
var players_title: Label


func _style(color: Color, radius := 14, border := Color(1, 1, 1, 0.08), margin := 12) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(radius)
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.shadow_color = Color(0, 0, 0, 0.35)
	sb.shadow_size = 6
	sb.content_margin_left = margin + 4
	sb.content_margin_right = margin + 4
	sb.content_margin_top = margin
	sb.content_margin_bottom = margin
	return sb


func _label(size: int, color := Color.WHITE, outline := true) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if outline:
		l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.55))
		l.add_theme_constant_override("outline_size", 3)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _ignore(c: Control) -> Control:
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


func _ready() -> void:
	layer = 4
	root = _ignore(Control.new())
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	_build_profile()
	_build_job()
	_build_speedo()
	_build_toast()
	_build_chat()
	_build_players()
	_build_service()


# ---------------------------------------------------------------- профил

func _build_profile() -> void:
	var card := _ignore(PanelContainer.new())
	card.add_theme_stylebox_override("panel", _style(PANEL, 16, Color(1, 1, 1, 0.08), 10))
	card.position = Vector2(20, 16)
	card.custom_minimum_size = Vector2(300, 0)
	root.add_child(card)
	var row := _ignore(HBoxContainer.new())
	row.add_theme_constant_override("separation", 12)
	card.add_child(row)
	# аватар: кръг с първата буква
	var av := _ignore(PanelContainer.new())
	var avs := StyleBoxFlat.new()
	avs.bg_color = ACCENT
	avs.set_corner_radius_all(28)
	av.add_theme_stylebox_override("panel", avs)
	av.custom_minimum_size = Vector2(56, 56)
	av.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	avatar_label = _label(28, Color(0.08, 0.08, 0.1), false)
	avatar_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	avatar_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	avatar_label.text = "C"
	av.add_child(avatar_label)
	row.add_child(av)
	var col := _ignore(VBoxContainer.new())
	col.add_theme_constant_override("separation", 0)
	row.add_child(col)
	var top := _ignore(HBoxContainer.new())
	top.add_theme_constant_override("separation", 8)
	name_label = _label(18, Color(0.85, 0.88, 0.92))
	name_label.text = "CARGO STATE"
	top.add_child(name_label)
	rank_chip = _ignore(PanelContainer.new())
	var rs := _style(Color(0.2, 0.25, 0.3), 8, Color(1, 1, 1, 0.0), 1)
	rs.content_margin_left = 8
	rs.content_margin_right = 8
	rs.shadow_size = 0
	rank_chip.add_theme_stylebox_override("panel", rs)
	rank_label = _label(13, Color.WHITE, false)
	rank_chip.add_child(rank_label)
	rank_chip.visible = false
	top.add_child(rank_chip)
	col.add_child(top)
	money_label = _label(30, Color(0.55, 1.0, 0.6))
	col.add_child(money_label)
	var bottom := _ignore(HBoxContainer.new())
	bottom.add_theme_constant_override("separation", 14)
	deliveries_label = _label(15, Color(0.75, 0.8, 0.86))
	bottom.add_child(deliveries_label)
	online_label = _label(15, Color(0.5, 0.95, 0.6))
	online_label.visible = false
	bottom.add_child(online_label)
	col.add_child(bottom)
	card.resized.connect(func(): minimap_slot = Vector2(20, card.position.y + card.size.y + 14))


func set_profile(nick: String, rank: String, level: int) -> void:
	name_label.text = nick
	avatar_label.text = nick.substr(0, 1).to_upper() if nick != "" else "C"
	rank_chip.visible = rank != ""
	rank_label.text = rank
	var col := Color(0.25, 0.3, 0.36)
	if level >= 5:
		col = Color(0.85, 0.62, 0.12)          # основател – златно
	elif level >= 2:
		col = Color(0.75, 0.2, 0.2)
	elif level >= 1:
		col = Color(0.2, 0.45, 0.8)
	(rank_chip.get_theme_stylebox("panel") as StyleBoxFlat).bg_color = col


func set_money(amount: int, deliveries: int) -> void:
	money_label.text = "$ " + _thousands(amount)
	deliveries_label.text = "Курсове: %d" % deliveries


func _thousands(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = " " + s.right(3) + out
		s = s.left(s.length() - 3)
	return ("-" if n < 0 else "") + s + out


func set_online(count: int) -> void:
	online_label.visible = count > 0
	online_label.text = "● онлайн %d" % count


# ---------------------------------------------------------------- поръчка

func _build_job() -> void:
	job_card = _ignore(PanelContainer.new())
	job_card.add_theme_stylebox_override("panel", _style(PANEL, 16, Color(1, 1, 1, 0.08), 10))
	job_card.set_anchors_preset(Control.PRESET_CENTER_TOP)
	job_card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	job_card.position.y = 16
	job_card.custom_minimum_size = Vector2(560, 0)
	root.add_child(job_card)
	var row := _ignore(HBoxContainer.new())
	row.add_theme_constant_override("separation", 14)
	job_card.add_child(row)
	job_stripe = _ignore(ColorRect.new())
	job_stripe.custom_minimum_size = Vector2(6, 0)
	job_stripe.color = Color(0.4, 0.45, 0.5)
	row.add_child(job_stripe)
	var col := _ignore(VBoxContainer.new())
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 4)
	row.add_child(col)
	var head := _ignore(HBoxContainer.new())
	job_label = _label(22)
	job_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	job_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	head.add_child(job_label)
	pay_chip = _ignore(PanelContainer.new())
	var ps := _style(Color(0.18, 0.45, 0.25), 10, Color(1, 1, 1, 0.0), 2)
	ps.shadow_size = 0
	pay_chip.add_theme_stylebox_override("panel", ps)
	pay_chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pay_label = _label(18, Color.WHITE, false)
	pay_chip.add_child(pay_label)
	pay_chip.visible = false
	head.add_child(pay_chip)
	col.add_child(head)
	hint_label = _label(16, Color(0.75, 0.8, 0.88))
	hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(hint_label)
	var prow := _ignore(HBoxContainer.new())
	prow.add_theme_constant_override("separation", 10)
	progress = ProgressBar.new()
	progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
	progress.show_percentage = false
	progress.custom_minimum_size = Vector2(0, 8)
	progress.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	progress.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(1, 1, 1, 0.1)
	bg.set_corner_radius_all(4)
	var fg := StyleBoxFlat.new()
	fg.bg_color = ACCENT
	fg.set_corner_radius_all(4)
	progress.add_theme_stylebox_override("background", bg)
	progress.add_theme_stylebox_override("fill", fg)
	prow.add_child(progress)
	progress_label = _label(15, Color(0.85, 0.88, 0.92))
	prow.add_child(progress_label)
	prow.visible = false
	col.add_child(prow)


## Заглавие и подсказка (без поръчка)
func set_job(title: String, hint: String) -> void:
	job_label.text = title
	hint_label.text = hint


## Данни за текущата поръчка: цвят на товара, заплащане, изминат дял (0..1, <0 = скрит), оставащи км
func set_job_info(color: Color, pay: int, frac: float, km_left: float) -> void:
	job_stripe.color = color if pay > 0 else Color(0.4, 0.45, 0.5)
	pay_chip.visible = pay > 0
	pay_label.text = "$ " + _thousands(pay)
	progress.get_parent().visible = frac >= 0.0
	if frac >= 0.0:
		progress.value = clampf(frac, 0.0, 1.0) * 100.0
		progress_label.text = "%.1f км" % km_left


## Стара функция за лентата при товарене (вече не се ползва)
func set_progress(_value: float) -> void:
	pass


# ---------------------------------------------------------------- скоростомер

func _build_speedo() -> void:
	speedo = Speedo.new()
	speedo.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	speedo.grow_horizontal = Control.GROW_DIRECTION_BOTH
	speedo.grow_vertical = Control.GROW_DIRECTION_BEGIN
	speedo.custom_minimum_size = Vector2(300, 220)
	speedo.offset_left = -150
	speedo.offset_right = 150
	speedo.offset_top = -228
	speedo.offset_bottom = -8
	root.add_child(speedo)
	speedo.mouse_filter = Control.MOUSE_FILTER_STOP
	speedo.gui_input.connect(func(ev: InputEvent):
		if (ev is InputEventMouseButton and ev.pressed) or (ev is InputEventScreenTouch and ev.pressed):
			_toggle_speedo_menu())
	# малко меню над скоростомера (натисни скоростомера)
	speedo_menu = PanelContainer.new()
	speedo_menu.add_theme_stylebox_override("panel", _style(Color(0.05, 0.07, 0.1, 0.9), 16, ACCENT, 8))
	speedo_menu.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	speedo_menu.grow_horizontal = Control.GROW_DIRECTION_BOTH
	speedo_menu.grow_vertical = Control.GROW_DIRECTION_BEGIN
	speedo_menu.offset_bottom = -238
	speedo_menu.visible = false
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	speedo_menu.add_child(row)
	lights_btn = TextureButton.new()
	lights_btn.texture_normal = Icons.button("lights", 64)
	lights_btn.pressed.connect(func():
		lights_pressed.emit()
		menu_time = 3.0)
	row.add_child(lights_btn)
	var lbl := _label(16, Color(0.85, 0.88, 0.92))
	lbl.text = "Фарове"
	lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(lbl)
	root.add_child(speedo_menu)


func set_speed(kmh: float) -> void:
	speedo.kmh = kmh


var last_toggle := 0


## На таблета едно докосване идва и като докосване, и като емулиран клик –
## приемаме само първото в рамките на 0.3 секунди, иначе менюто се отваря и веднага затваря.
func _toggle_speedo_menu() -> void:
	var now := Time.get_ticks_msec()
	if now - last_toggle < 300:
		return
	last_toggle = now
	speedo_menu.visible = not speedo_menu.visible
	menu_time = 4.0


## Дали точката е върху интерактивна част от интерфейса (за да не върти камерата)
func is_on_ui(pos: Vector2) -> bool:
	if speedo.get_global_rect().grow(6).has_point(pos):
		return true
	if speedo_menu.visible and speedo_menu.get_global_rect().grow(6).has_point(pos):
		return true
	if players_panel.visible and players_panel.get_global_rect().has_point(pos):
		return true
	if service_panel.visible and service_panel.get_global_rect().grow(6).has_point(pos):
		return true
	return false


func set_indicators(lights: bool, handbrake: bool, trailer: bool, reverse: bool) -> void:
	lights_btn.modulate = Color(0.55, 0.9, 1.0) if lights else Color(1, 1, 1, 0.85)
	speedo.lights = lights
	speedo.handbrake = handbrake
	speedo.trailer = trailer
	speedo.reverse = reverse


# ---------------------------------------------------------------- съобщения

func _build_toast() -> void:
	toast_box = _ignore(PanelContainer.new())
	toast_box.add_theme_stylebox_override("panel", _style(Color(0.05, 0.07, 0.1, 0.88), 22, ACCENT, 10))
	toast_box.set_anchors_preset(Control.PRESET_CENTER_TOP)
	toast_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	toast_box.position.y = 170
	toast_label = _label(26)
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_box.add_child(toast_label)
	toast_box.modulate.a = 0.0
	root.add_child(toast_box)


func toast(text: String, color := Color(0.55, 1.0, 0.6)) -> void:
	toast_label.text = text
	toast_label.add_theme_color_override("font_color", color)
	(toast_box.get_theme_stylebox("panel") as StyleBoxFlat).border_color = color
	toast_time = 3.0
	var tw := create_tween()
	toast_box.position.y = 150
	tw.set_parallel(true)
	tw.tween_property(toast_box, "modulate:a", 1.0, 0.2)
	tw.tween_property(toast_box, "position:y", 170.0, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


# ---------------------------------------------------------------- чат

func _build_chat() -> void:
	chat_log = _ignore(VBoxContainer.new())
	chat_log.position = Vector2(20, 470)
	chat_log.add_theme_constant_override("separation", 4)
	root.add_child(chat_log)
	chat_input = LineEdit.new()
	chat_input.placeholder_text = "Съобщение или команда (/help)…"
	chat_input.custom_minimum_size = Vector2(620, 56)
	chat_input.add_theme_font_size_override("font_size", 24)
	chat_input.add_theme_stylebox_override("normal", _style(Color(0.05, 0.07, 0.1, 0.92), 14, ACCENT, 8))
	chat_input.add_theme_stylebox_override("focus", _style(Color(0.05, 0.07, 0.1, 0.95), 14, ACCENT, 8))
	chat_input.set_anchors_preset(Control.PRESET_CENTER_TOP)
	chat_input.grow_horizontal = Control.GROW_DIRECTION_BOTH
	chat_input.position.y = 150
	chat_input.max_length = 120
	chat_input.visible = false
	chat_input.text_submitted.connect(_on_chat_submit)
	root.add_child(chat_input)


func add_chat(nick: String, text: String) -> void:
	var pill := _ignore(PanelContainer.new())
	var st := _style(Color(0.04, 0.06, 0.09, 0.6), 10, Color(1, 1, 1, 0.0), 3)
	st.shadow_size = 0
	pill.add_theme_stylebox_override("panel", st)
	var l := _label(17, Color(0.75, 0.85, 1.0) if nick == "" else Color.WHITE)
	l.text = text if nick == "" else "%s: %s" % [nick, text]
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(420, 0)
	pill.add_child(l)
	chat_log.add_child(pill)
	chat_lines.append([pill, Time.get_ticks_msec() + 14000])
	while chat_lines.size() > 6:
		chat_lines[0][0].queue_free()
		chat_lines.remove_at(0)


func open_chat() -> void:
	chat_input.visible = true
	chat_input.text = ""
	chat_input.grab_focus()
	if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
		DisplayServer.virtual_keyboard_show("")


func close_chat() -> void:
	chat_input.release_focus()
	chat_input.visible = false
	if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
		DisplayServer.virtual_keyboard_hide()


func is_chat_open() -> bool:
	return chat_input.visible


func _on_chat_submit(text: String) -> void:
	close_chat()
	if text.strip_edges() != "":
		chat_submitted.emit(text)


func _process(delta: float) -> void:
	var now := Time.get_ticks_msec()
	while chat_lines.size() > 0 and chat_lines[0][1] < now:
		chat_lines[0][0].queue_free()
		chat_lines.remove_at(0)
	if speedo_menu.visible:
		menu_time -= delta
		if menu_time <= 0.0:
			speedo_menu.visible = false
	if toast_time > 0.0:
		toast_time -= delta
		if toast_time <= 0.0:
			create_tween().tween_property(toast_box, "modulate:a", 0.0, 0.35)


# ---------------------------------------------------------------- играчи онлайн

const RANKS := ["Шофьор", "Модератор", "Администратор", "Старши админ", "Главен админ", "Основател"]


func _build_players() -> void:
	players_panel = _ignore(PanelContainer.new())
	players_panel.add_theme_stylebox_override("panel", _style(Color(0.05, 0.07, 0.1, 0.92), 18, ACCENT, 16))
	players_panel.set_anchors_preset(Control.PRESET_CENTER)
	players_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	players_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	players_panel.custom_minimum_size = Vector2(460, 0)
	players_panel.visible = false
	root.add_child(players_panel)
	var col := _ignore(VBoxContainer.new())
	col.add_theme_constant_override("separation", 10)
	players_panel.add_child(col)
	players_title = _label(24, ACCENT)
	players_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(players_title)
	var sep := _ignore(ColorRect.new())
	sep.color = Color(1, 1, 1, 0.1)
	sep.custom_minimum_size = Vector2(0, 1)
	col.add_child(sep)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 300)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroll)
	players_box = VBoxContainer.new()
	players_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	players_box.add_theme_constant_override("separation", 6)
	scroll.add_child(players_box)
	var hint := _label(14, Color(0.7, 0.75, 0.82))
	hint.text = "Затвори с бутона ИГРАЧИ или Tab"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(hint)


func is_players_open() -> bool:
	return players_panel.visible


func toggle_players(list: Dictionary, my_id: int, online: bool) -> void:
	players_panel.visible = not players_panel.visible
	if players_panel.visible:
		update_players(list, my_id, online)


## list: id -> {"name", "color", "level"}
func update_players(list: Dictionary, my_id: int, online: bool) -> void:
	if not players_panel.visible:
		return
	for c in players_box.get_children():
		c.queue_free()
	if not online:
		players_title.text = "Играеш сам"
		var l := _label(18, Color(0.8, 0.84, 0.9))
		l.text = "Влез онлайн от менюто, за да видиш другите шофьори."
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		players_box.add_child(l)
		return
	players_title.text = "Играчи онлайн: %d" % list.size()
	var ids := list.keys()
	ids.sort_custom(func(a, b): return int(list[a].get("level", 0)) > int(list[b].get("level", 0)) or (int(list[a].get("level", 0)) == int(list[b].get("level", 0)) and String(list[a]["name"]) < String(list[b]["name"])))
	for id in ids:
		var p: Dictionary = list[id]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		var dot := ColorRect.new()
		dot.color = p.get("color", Color.WHITE)
		dot.custom_minimum_size = Vector2(14, 14)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(dot)
		var name_l := _label(20, Color.WHITE if id != my_id else ACCENT)
		name_l.text = String(p["name"]) + ("  (ти)" if id == my_id else "")
		name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(name_l)
		var lvl := int(p.get("level", 0))
		var chip := PanelContainer.new()
		var cs := _style(Color(0.25, 0.3, 0.36), 8, Color(1, 1, 1, 0.0), 2)
		cs.shadow_size = 0
		if lvl >= 5:
			cs.bg_color = Color(0.85, 0.62, 0.12)
		elif lvl >= 2:
			cs.bg_color = Color(0.75, 0.2, 0.2)
		elif lvl >= 1:
			cs.bg_color = Color(0.2, 0.45, 0.8)
		chip.add_theme_stylebox_override("panel", cs)
		var rl := _label(14, Color.WHITE, false)
		rl.text = RANKS[clampi(lvl, 0, RANKS.size() - 1)]
		chip.add_child(rl)
		row.add_child(chip)
		players_box.add_child(row)


# ---------------------------------------------------------------- гориво, щети, бензиностанция

var service_panel: PanelContainer
var service_title: Label
var service_info: Label
var btn_fuel: Button
var btn_repair: Button
var service_key := ""


func set_truck_state(fuel_frac: float, damage: float, cargo: float) -> void:
	speedo.fuel = fuel_frac
	speedo.damage = damage
	speedo.cargo = cargo


func _service_button(color: Color) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(250, 58)
	b.add_theme_font_size_override("font_size", 20)
	for st in ["normal", "hover", "pressed", "focus", "disabled"]:
		var c := color
		if st == "hover":
			c = color.lightened(0.12)
		elif st == "pressed":
			c = color.darkened(0.15)
		elif st == "disabled":
			c = Color(0.25, 0.28, 0.32)
		var sb := _style(c, 12, Color(0, 0, 0, 0), 6)
		sb.shadow_size = 0
		b.add_theme_stylebox_override(st, sb)
	b.add_theme_color_override("font_color", Color(0.08, 0.08, 0.1))
	b.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.5))
	return b


func _build_service() -> void:
	service_panel = PanelContainer.new()
	service_panel.add_theme_stylebox_override("panel", _style(Color(0.05, 0.07, 0.1, 0.92), 18, Color(0.35, 0.75, 1.0), 14))
	service_panel.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	service_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	service_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	service_panel.position.x -= 150
	service_panel.visible = false
	root.add_child(service_panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	service_panel.add_child(col)
	service_title = _label(22, Color(0.55, 0.85, 1.0))
	col.add_child(service_title)
	service_info = _label(16, Color(0.8, 0.85, 0.9))
	col.add_child(service_info)
	btn_fuel = _service_button(Color(0.45, 0.85, 0.5))
	btn_fuel.pressed.connect(func(): service_pressed.emit(btn_fuel.get_meta("kind", "fuel")))
	col.add_child(btn_fuel)
	btn_repair = _service_button(Color(0.95, 0.66, 0.23))
	btn_repair.pressed.connect(func(): service_pressed.emit("repair"))
	col.add_child(btn_repair)


## Прозорецът на бензиностанцията (или аварийна помощ при празен резервоар)
func show_service(title: String, fuel: float, fuel_cost: int, damage: float, repair_cost: int, rescue: bool) -> void:
	var key := "%s|%d|%d|%d|%s" % [title, int(fuel), fuel_cost, repair_cost, rescue]
	service_panel.visible = true
	if key == service_key:
		return
	service_key = key
	service_title.text = title
	service_info.text = "Гориво: %d / 400 л   ·   Щети: %d%%" % [int(fuel), int(round(damage * 100))]
	if rescue:
		btn_fuel.text = "АВАРИЙНА ПОМОЩ  ·  $%d" % fuel_cost
		btn_fuel.set_meta("kind", "rescue")
		btn_fuel.disabled = false
	else:
		btn_fuel.set_meta("kind", "fuel")
		btn_fuel.text = "ЗАРЕДИ ДО ПЪЛНО  ·  $%d" % fuel_cost if fuel_cost > 0 else "РЕЗЕРВОАРЪТ Е ПЪЛЕН"
		btn_fuel.disabled = fuel_cost <= 0
	btn_repair.visible = repair_cost >= 0
	if repair_cost >= 0:
		btn_repair.text = "РЕМОНТ  ·  $%d" % repair_cost if repair_cost > 0 else "КАМИОНЪТ Е ИЗПРАВЕН"
		btn_repair.disabled = repair_cost <= 0


func hide_service() -> void:
	service_panel.visible = false
	service_key = ""
