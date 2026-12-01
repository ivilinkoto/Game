extends CanvasLayer
## Екран „Настройки“: раздели „Управление“ и „Звук“. Отваря се от главното меню и от играта.

signal closed

const UI := preload("res://scripts/ui_theme.gd")

var panel: PanelContainer
var tab_ctrl: Button
var tab_snd: Button
var page_ctrl: VBoxContainer
var page_snd: VBoxContainer
var sliders := {}
var preset_btns := {}


func _ready() -> void:
	layer = 40
	visible = false
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	panel = PanelContainer.new()
	var ps := UI.glass(22, Color(0.03, 0.045, 0.07, 0.96), Color(1, 1, 1, 0.12), 26)
	ps.content_margin_left = 34
	ps.content_margin_right = 34
	panel.add_theme_stylebox_override("panel", ps)
	panel.custom_minimum_size = Vector2(720, 0)
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 18)
	panel.add_child(box)
	# заглавие и затваряне
	var head := HBoxContainer.new()
	var title := UI.label(36, UI.TEXT, 900, true)
	title.text = "НАСТРОЙКИ"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var close := UI.button("ГОТОВО", true, Vector2(180, 56), 24)
	close.pressed.connect(close_menu)
	head.add_child(close)
	box.add_child(head)
	# раздели
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 10)
	tab_ctrl = _tab("УПРАВЛЕНИЕ")
	tab_snd = _tab("ЗВУК")
	tabs.add_child(tab_ctrl)
	tabs.add_child(tab_snd)
	tab_ctrl.pressed.connect(func(): _select(true))
	tab_snd.pressed.connect(func(): _select(false))
	box.add_child(tabs)

	# ---- Управление
	page_ctrl = VBoxContainer.new()
	page_ctrl.add_theme_constant_override("separation", 14)
	box.add_child(page_ctrl)
	var pl := UI.label(19, UI.MUTED, 500)
	pl.text = "Готов режим:"
	page_ctrl.add_child(pl)
	var prow := HBoxContainer.new()
	prow.add_theme_constant_override("separation", 12)
	for p in [["smooth", "ПЛАВНО"], ["normal", "НОРМАЛНО"], ["sharp", "РЯЗКО"]]:
		var b := UI.button(p[1], false, Vector2(200, 54), 22)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var key: String = p[0]
		b.pressed.connect(func():
			Settings.preset(key)
			_refresh())
		prow.add_child(b)
		preset_btns[key] = b
	page_ctrl.add_child(prow)
	_slider(page_ctrl, "steer", "Волан", "колко бързо се завърта колелото (плавно … рязко)", func(v): Settings.steer_sharp = v)
	_slider(page_ctrl, "brake", "Спирачки", "колко бързо се натиска спирачката и колко силно спира", func(v): Settings.brake_sharp = v)

	# ---- Звук
	page_snd = VBoxContainer.new()
	page_snd.add_theme_constant_override("separation", 14)
	box.add_child(page_snd)
	_slider(page_snd, "music", "Музика", "в менюто", func(v): Settings.music_vol = v)
	_slider(page_snd, "sfx", "Звуци в играта", "бутони, клаксон, мигачи, въздух, гуми", func(v): Settings.sfx_vol = v)
	_slider(page_snd, "engine", "Двигател", "звукът на двигателя", func(v): Settings.engine_vol = v)
	_slider(page_snd, "voice", "Гласов чат", "гласовете на другите играчи (0 – изключен)", func(v): Settings.voice_vol = v)

	Audio.hook_buttons(self)
	_select(true)


func _tab(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.toggle_mode = true
	b.custom_minimum_size = Vector2(0, 52)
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
	b.add_theme_color_override("font_pressed_color", UI.TEXT)
	b.add_theme_color_override("font_hover_pressed_color", UI.TEXT)
	return b


## Плъзгач 0..100 % с надпис и обяснение
func _slider(parent: Control, key: String, title: String, hint: String, setter: Callable) -> void:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	var row := HBoxContainer.new()
	var t := UI.label(24, UI.TEXT, 800, true)
	t.text = title
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(t)
	var val := UI.label(24, UI.ACCENT, 800, true)
	row.add_child(val)
	col.add_child(row)
	var h := UI.label(16, UI.MUTED, 500)
	h.text = hint
	col.add_child(h)
	var s := HSlider.new()
	s.min_value = 0
	s.max_value = 100
	s.step = 1
	s.custom_minimum_size = Vector2(0, 44)
	var track := StyleBoxFlat.new()
	track.bg_color = Color(1, 1, 1, 0.1)
	track.set_corner_radius_all(6)
	track.content_margin_top = 6
	track.content_margin_bottom = 6
	s.add_theme_stylebox_override("slider", track)
	var fill := StyleBoxFlat.new()
	fill.bg_color = UI.ACCENT
	fill.set_corner_radius_all(6)
	fill.content_margin_top = 6
	fill.content_margin_bottom = 6
	s.add_theme_stylebox_override("grabber_area", fill)
	s.add_theme_stylebox_override("grabber_area_highlight", fill)
	s.add_theme_icon_override("grabber", _knob(Color.WHITE))
	s.add_theme_icon_override("grabber_highlight", _knob(Color(1, 0.9, 0.75)))
	s.value_changed.connect(func(v: float):
		val.text = "%d%%" % int(v)
		setter.call(v / 100.0)
		Settings.save())
	col.add_child(s)
	parent.add_child(col)
	sliders[key] = [s, val]


func _knob(c: Color) -> ImageTexture:
	var n := 36
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var d := Vector2(x + 0.5, y + 0.5).distance_to(Vector2(n, n) / 2.0)
			var a := clampf(n / 2.0 - d, 0.0, 1.0)
			img.set_pixel(x, y, Color(c.r, c.g, c.b, a) if d < n / 2.0 - 3 else Color(UI.ACCENT.r, UI.ACCENT.g, UI.ACCENT.b, a))
	return ImageTexture.create_from_image(img)


func _select(ctrl: bool) -> void:
	tab_ctrl.button_pressed = ctrl
	tab_snd.button_pressed = not ctrl
	page_ctrl.visible = ctrl
	page_snd.visible = not ctrl


func _refresh() -> void:
	var vals := {"steer": Settings.steer_sharp, "brake": Settings.brake_sharp, "music": Settings.music_vol,
		"sfx": Settings.sfx_vol, "engine": Settings.engine_vol, "voice": Settings.voice_vol}
	for k in sliders:
		var s: HSlider = sliders[k][0]
		s.set_value_no_signal(roundf(vals[k] * 100.0))
		(sliders[k][1] as Label).text = "%d%%" % int(s.value)


func open_menu() -> void:
	_refresh()
	visible = true
	panel.modulate.a = 0.0
	create_tween().tween_property(panel, "modulate:a", 1.0, 0.18)


func close_menu() -> void:
	visible = false
	closed.emit()


func is_open() -> bool:
	return visible
