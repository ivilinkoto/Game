extends CanvasLayer
## Главно меню. Зад него е истинският свят (кинематографична камера, виж showcase_camera.gd).
## Отляво: логото, мотото и какво е новото. Отдясно: карта за вход – „Онлайн“ или „Сам“.

signal play_online(nick: String, password: String, address: String, register_new: bool)
signal play_solo(nick: String)
signal open_settings

const UI := preload("res://scripts/ui_theme.gd")
const DEFAULT_SERVER := "45.144.155.205"
const NEWS := [
	["Трафик", "коли по магистралата, едни и същи за всички играчи"],
	["Бензиностанции", "зареждане, ремонт и нощно осветление"],
	["Голяма карта", "натисни миникартата в играта"],
]

var name_edit: LineEdit
var pass_edit: LineEdit
var addr_edit: LineEdit
var status_label: Label
var online_btn: Button
var tab_online: Button
var tab_solo: Button
var online_box: VBoxContainer
var solo_box: VBoxContainer
var solo_name: LineEdit
var server_row: HBoxContainer
var server_toggle: Button
var fade: ColorRect
var left_col: VBoxContainer
var card: PanelContainer
var backdrop: TextureRect          # картина, докато светът се зареди / ако няма 3D
var pulse_tw: Tween
var sound_btn: Button
var sound_icon: Control


func _ready() -> void:
	layer = 20
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	backdrop = TextureRect.new()
	backdrop.texture = load("res://branding/background.png")
	backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(backdrop)

	# затъмняване отляво и отдолу – текстът се чете на всякакъв фон
	root.add_child(_gradient(Vector2(0, 0), Vector2(1, 0), [Color(0.01, 0.02, 0.04, 0.78), Color(0.01, 0.02, 0.04, 0.12), Color(0.01, 0.02, 0.04, 0.4)], [0.0, 0.5, 1.0]))
	root.add_child(_gradient(Vector2(0, 0), Vector2(0, 1), [Color(0, 0, 0, 0.25), Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.5)], [0.0, 0.3, 1.0]))
	# тънка оранжева линия горе
	var line := ColorRect.new()
	line.color = UI.ACCENT
	line.set_anchors_preset(Control.PRESET_TOP_WIDE)
	line.custom_minimum_size = Vector2(0, 4)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(line)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for k in ["margin_left", "margin_right"]:
		margin.add_theme_constant_override(k, 72)
	margin.add_theme_constant_override("margin_top", 48)
	margin.add_theme_constant_override("margin_bottom", 40)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(margin)
	var cols := HBoxContainer.new()
	cols.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(cols)

	# ---- лява колона: лого, мото, новото
	left_col = VBoxContainer.new()
	left_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_col.add_theme_constant_override("separation", 14)
	left_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cols.add_child(left_col)
	var logo := TextureRect.new()
	logo.texture = load("res://branding/logo.png")
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
	logo.custom_minimum_size = Vector2(500, 390)
	logo.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left_col.add_child(logo)
	var tag := UI.label(30, UI.TEXT, 800, true)
	tag.text = "ТОВАРИ.  МАГИСТРАЛИ.  ТВОЯТ ПЪТ."
	left_col.add_child(tag)
	var sub := UI.label(21, UI.MUTED, 500)
	sub.text = "Онлайн симулатор на камион – от София до Бургас, с приятели."
	left_col.add_child(sub)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left_col.add_child(spacer)
	left_col.add_child(_news())

	# ---- дясна колона: картата за вход
	card = PanelContainer.new()
	var cs := UI.glass(22, Color(0.03, 0.045, 0.07, 0.86), Color(1, 1, 1, 0.1), 26)
	cs.content_margin_left = 34
	cs.content_margin_right = 34
	card.add_theme_stylebox_override("panel", cs)
	card.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	card.custom_minimum_size = Vector2(540, 0)
	cols.add_child(card)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	card.add_child(box)
	var head := UI.label(34, UI.TEXT, 800, true)
	head.text = "ДОБРЕ ДОШЪЛ, ШОФЬОР"
	box.add_child(head)
	# раздели: онлайн / сам
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 10)
	box.add_child(tabs)
	tab_online = _tab("ОНЛАЙН")
	tab_solo = _tab("САМ")
	tabs.add_child(tab_online)
	tabs.add_child(tab_solo)
	tab_online.pressed.connect(func(): _select(true))
	tab_solo.pressed.connect(func(): _select(false))

	online_box = VBoxContainer.new()
	online_box.add_theme_constant_override("separation", 14)
	box.add_child(online_box)
	name_edit = UI.edit("Име на шофьора", Vector2(470, 62))
	name_edit.max_length = 20
	online_box.add_child(_with_icon("user", name_edit))
	pass_edit = UI.edit("Парола", Vector2(470, 62))
	pass_edit.secret = true
	pass_edit.max_length = 64
	online_box.add_child(_with_icon("lock", pass_edit))
	online_btn = UI.button("ВЛЕЗ И КАРАЙ", true, Vector2(470, 72), 30)
	online_box.add_child(online_btn)
	var reg_row := HBoxContainer.new()
	reg_row.alignment = BoxContainer.ALIGNMENT_CENTER
	var reg_l := UI.label(19, UI.MUTED, 500)
	reg_l.text = "Нямаш профил?"
	reg_row.add_child(reg_l)
	var reg_btn := _link("СЪЗДАЙ ПРОФИЛ")
	reg_row.add_child(reg_btn)
	online_box.add_child(reg_row)
	# сървърът е скрит – рядко се сменя
	server_toggle = _link("Сървър: " + DEFAULT_SERVER, UI.MUTED, 16)
	server_toggle.icon = null
	server_toggle.alignment = HORIZONTAL_ALIGNMENT_CENTER
	online_box.add_child(server_toggle)
	server_row = HBoxContainer.new()
	server_row.visible = false
	addr_edit = UI.edit("Адрес на сървъра (IP)", Vector2(470, 52))
	addr_edit.add_theme_font_size_override("font_size", 22)
	addr_edit.text_changed.connect(func(t): server_toggle.text = "Сървър: " + (t if t != "" else DEFAULT_SERVER))
	server_row.add_child(addr_edit)
	online_box.add_child(server_row)
	server_toggle.pressed.connect(func(): server_row.visible = not server_row.visible)

	solo_box = VBoxContainer.new()
	solo_box.add_theme_constant_override("separation", 14)
	solo_box.visible = false
	box.add_child(solo_box)
	solo_name = UI.edit("Име на шофьора", Vector2(470, 62))
	solo_name.max_length = 20
	solo_box.add_child(_with_icon("user", solo_name))
	var solo_info := UI.label(19, UI.MUTED, 500)
	solo_info.text = "Без интернет. Парите и курсовете се пазят на устройството."
	solo_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	solo_info.custom_minimum_size = Vector2(470, 0)
	solo_box.add_child(solo_info)
	var solo_btn := UI.button("КАРАЙ САМ", true, Vector2(470, 72), 30)
	solo_box.add_child(solo_btn)

	status_label = UI.label(20, Color(0.75, 0.85, 1.0), 500)
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.custom_minimum_size = Vector2(470, 0)
	box.add_child(status_label)

	var ver := UI.label(16, Color(1, 1, 1, 0.45), 500)
	ver.text = "CARGO STATE  ·  версия %s" % ProjectSettings.get_setting("application/config/version", "")
	ver.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	ver.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	ver.grow_vertical = Control.GROW_DIRECTION_BEGIN
	ver.position -= Vector2(24, 14)
	root.add_child(ver)

	# звук: вкл./изкл. (горе вдясно)
	sound_btn = Button.new()
	sound_btn.custom_minimum_size = Vector2(64, 64)
	var sbs := StyleBoxFlat.new()
	sbs.bg_color = Color(0.03, 0.045, 0.07, 0.7)
	sbs.set_corner_radius_all(32)
	sbs.border_color = Color(1, 1, 1, 0.15)
	sbs.set_border_width_all(2)
	for st in ["normal", "hover", "pressed", "focus"]:
		sound_btn.add_theme_stylebox_override(st, sbs)
	sound_btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	sound_btn.offset_left = -96
	sound_btn.offset_right = -32
	sound_btn.offset_top = 28
	sound_btn.offset_bottom = 92
	sound_icon = UI.icon("mute" if Audio.muted else "sound", 32.0, Color(1, 1, 1, 0.85))
	sound_icon.position = Vector2(16, 16)
	sound_btn.add_child(sound_icon)
	sound_btn.pressed.connect(func():
		Audio.set_muted(not Audio.muted)
		sound_icon.kind = "mute" if Audio.muted else "sound"
		sound_icon.queue_redraw())
	root.add_child(sound_btn)
	var gear := Button.new()
	gear.custom_minimum_size = Vector2(64, 64)
	for st in ["normal", "hover", "pressed", "focus"]:
		gear.add_theme_stylebox_override(st, sbs)
	gear.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	gear.offset_left = -172
	gear.offset_right = -108
	gear.offset_top = 28
	gear.offset_bottom = 92
	var gi := TextureRect.new()
	gi.texture = preload("res://scripts/icons.gd").button("gear", 64, Color(1, 1, 1, 0.0))
	gi.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gear.add_child(gi)
	gear.pressed.connect(func(): open_settings.emit())
	root.add_child(gear)

	fade = ColorRect.new()
	fade.color = Color(0, 0, 0, 0)
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(fade)

	online_btn.pressed.connect(func(): _online(false))
	reg_btn.pressed.connect(func(): _online(true))
	pass_edit.text_submitted.connect(func(_t): _online(false))
	solo_btn.pressed.connect(func(): play_solo.emit(_nick(solo_name)))
	name_edit.text_changed.connect(func(t): solo_name.text = t)
	solo_name.text_changed.connect(func(t): name_edit.text = t)
	_select(true)
	for tb in [tab_online, tab_solo]:
		tb.set_meta("snd", true)                          # разделите имат свой звук
		tb.pressed.connect(func(): Audio.sfx("tab", -4.0))
	Audio.hook_buttons(self)
	visibility_changed.connect(func(): if visible: _intro())
	_intro()


func _gradient(from: Vector2, to: Vector2, colors: Array, offsets: Array) -> TextureRect:
	var g := Gradient.new()
	g.colors = PackedColorArray(colors)
	g.offsets = PackedFloat32Array(offsets)
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill_from = from
	gt.fill_to = to
	gt.width = 256
	gt.height = 256
	var tr := TextureRect.new()
	tr.texture = gt
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.set_anchors_preset(Control.PRESET_FULL_RECT)
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tr


func _tab(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.toggle_mode = true
	b.custom_minimum_size = Vector2(230, 52)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_override("font", UI.font(800, true))
	b.add_theme_font_size_override("font_size", 22)
	for st in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
		var sb := StyleBoxFlat.new()
		var on: bool = st == "pressed" or st == "hover_pressed"
		sb.bg_color = Color(1, 1, 1, 0.16) if on else Color(1, 1, 1, 0.04)
		sb.set_corner_radius_all(8)
		sb.skew = Vector2(UI.SKEW, 0)
		sb.border_color = UI.ACCENT if on else Color(1, 1, 1, 0.0)
		sb.border_width_bottom = 3
		b.add_theme_stylebox_override(st, sb)
	b.add_theme_color_override("font_color", UI.MUTED)
	b.add_theme_color_override("font_hover_color", UI.TEXT)
	b.add_theme_color_override("font_pressed_color", UI.TEXT)
	b.add_theme_color_override("font_hover_pressed_color", UI.TEXT)
	return b


func _link(text: String, color := UI.ACCENT, size := 19) -> Button:
	var b := Button.new()
	b.text = text
	b.flat = true
	b.add_theme_font_override("font", UI.font(700))
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_color_override("font_color", color)
	b.add_theme_color_override("font_hover_color", color.lightened(0.3))
	b.add_theme_color_override("font_pressed_color", color.darkened(0.2))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	return b


func _with_icon(icon: String, e: LineEdit) -> Control:
	# иконката е вътре в полето (вляво)
	var sb: StyleBoxFlat = e.get_theme_stylebox("normal").duplicate()
	sb.content_margin_left = 58
	e.add_theme_stylebox_override("normal", sb)
	var sf: StyleBoxFlat = e.get_theme_stylebox("focus").duplicate()
	sf.content_margin_left = 58
	e.add_theme_stylebox_override("focus", sf)
	var ic := UI.icon(icon, 26.0, Color(1, 1, 1, 0.5))
	ic.position = Vector2(18, 18)
	e.add_child(ic)
	return e


func _news() -> Control:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UI.glass(16, Color(0.03, 0.045, 0.07, 0.7), Color(1, 1, 1, 0.08), 16))
	p.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	p.add_child(col)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var ch := PanelContainer.new()
	ch.add_theme_stylebox_override("panel", UI.chip(UI.ACCENT))
	var cl := UI.label(16, Color(0.1, 0.06, 0.02), 800, true, false)
	cl.text = "НОВО"
	ch.add_child(cl)
	row.add_child(ch)
	var t := UI.label(20, UI.TEXT, 700)
	t.text = "В тази версия"
	row.add_child(t)
	col.add_child(row)
	for n in NEWS:
		var l := RichTextLabel.new()
		l.bbcode_enabled = true
		l.fit_content = true
		l.scroll_active = false
		l.autowrap_mode = TextServer.AUTOWRAP_OFF
		l.custom_minimum_size = Vector2(560, 0)
		l.add_theme_font_override("normal_font", UI.font(500))
		l.add_theme_font_override("bold_font", UI.font(700))
		l.add_theme_font_size_override("normal_font_size", 19)
		l.add_theme_font_size_override("bold_font_size", 19)
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.text = "[color=#ffa02a][b]//[/b][/color]  [b]%s[/b]  [color=#9aa8bb]— %s[/color]" % [n[0], n[1]]
		col.add_child(l)
	return p


func _select(online: bool) -> void:
	tab_online.button_pressed = online
	tab_solo.button_pressed = not online
	online_box.visible = online
	solo_box.visible = not online
	status_label.text = ""


## Плавна поява: лявата колона и картата се плъзгат на място, бутонът „диша“
func _intro() -> void:
	if left_col == null:
		return
	left_col.modulate.a = 0.0
	card.modulate.a = 0.0
	var tw := create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(left_col, "modulate:a", 1.0, 0.8).set_delay(0.15)
	tw.tween_property(card, "modulate:a", 1.0, 0.7).set_delay(0.35)
	if pulse_tw != null:
		pulse_tw.kill()
	pulse_tw = create_tween().set_loops()
	for b in [online_btn]:
		pulse_tw.tween_property(b, "modulate", Color(1.12, 1.08, 1.0), 0.9).set_trans(Tween.TRANS_SINE)
		pulse_tw.tween_property(b, "modulate", Color(1, 1, 1), 0.9).set_trans(Tween.TRANS_SINE)


## Кратко затъмнение при смяна на кадъра отзад
func cut_flash() -> void:
	Audio.sfx("whoosh", -16.0)
	fade.color.a = 0.85
	create_tween().tween_property(fade, "color:a", 0.0, 0.7).set_trans(Tween.TRANS_SINE)


## Светът е готов – махаме картинката отзад (менюто е над живата сцена)
func show_live_backdrop() -> void:
	create_tween().tween_property(backdrop, "modulate:a", 0.0, 1.2)


## Преход към играта: затъмнение, cb() (превключва към играта), после изсветляване
func leave(cb: Callable) -> void:
	Audio.sfx("start", -2.0)
	Audio.stop_music(1.4)
	var tw := create_tween()
	tw.tween_property(fade, "color:a", 1.0, 0.35)
	tw.tween_callback(func():
		cb.call()
		for c in fade.get_parent().get_children():
			if c != fade:
				c.visible = false)
	tw.tween_property(fade, "color:a", 0.0, 0.6).set_delay(0.1)
	tw.tween_callback(func():
		visible = false
		for c in fade.get_parent().get_children():
			c.visible = true
		backdrop.visible = true)


func _nick(e: LineEdit) -> String:
	return e.text.strip_edges()


func _online(register_new: bool) -> void:
	var addr := addr_edit.text.strip_edges()
	play_online.emit(_nick(name_edit), pass_edit.text, addr if addr != "" else DEFAULT_SERVER, register_new)


func clear_password() -> void:
	pass_edit.text = ""


func set_fields(nick: String, address: String) -> void:
	name_edit.text = nick
	solo_name.text = nick
	addr_edit.text = address if address != DEFAULT_SERVER else ""
	server_toggle.text = "Сървър: " + (address if address != "" else DEFAULT_SERVER)


func set_status(text: String) -> void:
	status_label.text = text
