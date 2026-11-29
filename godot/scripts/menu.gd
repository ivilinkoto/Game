extends CanvasLayer
## Главно меню: лого, име, адрес на сървъра, „Играй онлайн“ / „Играй сам“.

signal play_online(nick: String, address: String)
signal play_solo(nick: String)

var name_edit: LineEdit
var addr_edit: LineEdit
var status_label: Label
var online_btn: Button


func _style(color: Color, radius := 12) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 20
	sb.content_margin_right = 20
	sb.content_margin_top = 12
	sb.content_margin_bottom = 12
	return sb


func _edit(placeholder: String) -> LineEdit:
	var e := LineEdit.new()
	e.placeholder_text = placeholder
	e.custom_minimum_size = Vector2(500, 64)
	e.add_theme_font_size_override("font_size", 28)
	e.add_theme_stylebox_override("normal", _style(Color(1, 1, 1, 0.08)))
	e.add_theme_stylebox_override("focus", _style(Color(1, 1, 1, 0.14)))
	e.alignment = HORIZONTAL_ALIGNMENT_CENTER
	return e


func _button(text: String, color: Color) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(240, 72)
	b.add_theme_font_size_override("font_size", 26)
	b.add_theme_stylebox_override("normal", _style(color))
	b.add_theme_stylebox_override("hover", _style(color.lightened(0.15)))
	b.add_theme_stylebox_override("pressed", _style(color.darkened(0.2)))
	b.add_theme_stylebox_override("focus", _style(color.lightened(0.15)))
	b.add_theme_color_override("font_color", Color(0.08, 0.1, 0.13) if color.v > 0.6 else Color.WHITE)
	return b


func _ready() -> void:
	layer = 20
	var bg := TextureRect.new()
	bg.texture = load("res://branding/background.png")
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var shade := ColorRect.new()
	shade.color = Color(0.03, 0.05, 0.09, 0.55)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(shade)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 48)
	center.add_child(cols)

	var logo := TextureRect.new()
	logo.texture = load("res://branding/logo.png")
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.custom_minimum_size = Vector2(440, 344)
	cols.add_child(logo)

	var panel := PanelContainer.new()
	var ps := _style(Color(0.05, 0.08, 0.13, 0.82), 18)
	ps.content_margin_left = 28
	ps.content_margin_right = 28
	ps.content_margin_top = 28
	ps.content_margin_bottom = 24
	panel.add_theme_stylebox_override("panel", ps)
	panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cols.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	panel.add_child(box)

	name_edit = _edit("Твоето име")
	name_edit.max_length = 20
	box.add_child(name_edit)
	addr_edit = _edit("Адрес на сървъра (IP)")
	box.add_child(addr_edit)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 20)
	online_btn = _button("ИГРАЙ ОНЛАЙН", Color(0.95, 0.66, 0.23))
	var solo_btn := _button("ИГРАЙ САМ", Color(0.2, 0.27, 0.36))
	row.add_child(online_btn)
	row.add_child(solo_btn)
	box.add_child(row)

	status_label = Label.new()
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_label.add_theme_font_size_override("font_size", 22)
	status_label.add_theme_color_override("font_color", Color(0.75, 0.8, 0.88))
	box.add_child(status_label)

	online_btn.pressed.connect(func(): play_online.emit(name_edit.text.strip_edges(), addr_edit.text.strip_edges()))
	solo_btn.pressed.connect(func(): play_solo.emit(name_edit.text.strip_edges()))


func set_fields(nick: String, address: String) -> void:
	name_edit.text = nick
	addr_edit.text = address


func set_status(text: String) -> void:
	status_label.text = text
