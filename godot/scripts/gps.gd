extends CanvasLayer
## GPS: списък с места (общежития, компании, бензиностанции, автосервизи) с разстоянието до тях.
## Избереш ли място – маршрутът до него се показва на миникартата, голямата карта и навигацията.

signal chosen(pos: Vector3, name: String)        # Vector3.INF = изчисти маршрута
signal closed

const GameData := preload("res://scripts/game_data.gd")
const MapIcons := preload("res://scripts/map_icons.gd")
const UI := preload("res://scripts/ui_theme.gd")

var list: VBoxContainer
var current_l: Label
var clear_btn: Button
var tabs := {}
var kind := "dorm"
var from := Vector3.ZERO
var current_name := ""


func _ready() -> void:
	layer = 22
	visible = false
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed:
			close())
	add_child(dim)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UI.glass(20, Color(0.03, 0.045, 0.07, 0.94), Color(1, 1, 1, 0.1), 20))
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	panel.custom_minimum_size = Vector2(720, 560)
	add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	box.add_child(head)
	head.add_child(UI.icon("pin", 34.0, UI.ACCENT))
	var title := UI.label(30, UI.TEXT, 900, true)
	title.text = "GPS"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var x := UI.button("ЗАТВОРИ", false, Vector2(170, 52), 18)
	x.pressed.connect(close)
	head.add_child(x)
	# текущ маршрут
	var cur := HBoxContainer.new()
	cur.add_theme_constant_override("separation", 12)
	box.add_child(cur)
	current_l = UI.label(18, UI.MUTED, 600)
	current_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	current_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cur.add_child(current_l)
	clear_btn = UI.button("ИЗЧИСТИ МАРШРУТА", false, Vector2(250, 48), 17)
	clear_btn.pressed.connect(func():
		chosen.emit(Vector3.INF, "")
		close())
	cur.add_child(clear_btn)
	# раздели по вид
	var tr := HBoxContainer.new()
	tr.add_theme_constant_override("separation", 8)
	box.add_child(tr)
	for k in GameData.PLACE_KINDS:
		var b := _tab(k[1])
		var kk: String = k[0]
		b.pressed.connect(func(): _select(kk))
		tr.add_child(b)
		tabs[kk] = b
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(scroll)
	list = VBoxContainer.new()
	list.add_theme_constant_override("separation", 8)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	Audio.hook_buttons(self)


func _tab(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.toggle_mode = true
	b.custom_minimum_size = Vector2(0, 46)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_override("font", UI.font(800, true))
	b.add_theme_font_size_override("font_size", 16)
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


func open(player_pos: Vector3, target_name: String) -> void:
	from = player_pos
	current_name = target_name
	current_l.text = ("Маршрут до: %s" % target_name) if target_name != "" else "Няма избран маршрут. Избери място:"
	clear_btn.visible = target_name != ""
	visible = true
	_select(kind)


func close() -> void:
	visible = false
	closed.emit()


func _select(k: String) -> void:
	kind = k
	for kk in tabs:
		tabs[kk].button_pressed = kk == k
	for c in list.get_children():
		c.queue_free()
	var items := []
	for pl in GameData.places():
		if pl["kind"] == k:
			items.append(pl)
	items.sort_custom(func(a, b): return (a["pos"] as Vector3).distance_to(from) < (b["pos"] as Vector3).distance_to(from))
	for pl in items:
		list.add_child(_row(pl))


func _row(pl: Dictionary) -> Control:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UI.glass(12, Color(1, 1, 1, 0.05), Color(1, 1, 1, 0.08), 10))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	card.add_child(row)
	var ic := Control.new()
	ic.custom_minimum_size = Vector2(44, 44)
	var kind_: String = pl["kind"]
	ic.draw.connect(func(): MapIcons.place(ic, kind_, ic.size / 2.0, 16.0))
	row.add_child(ic)
	var tx := VBoxContainer.new()
	tx.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(tx)
	var n := UI.label(20, UI.TEXT, 700)
	n.text = pl["name"]
	tx.add_child(n)
	var p: Vector3 = pl["pos"]
	var d := Vector2(p.x - from.x, p.z - from.z).length()
	var sub := UI.label(15, UI.MUTED, 500)
	sub.text = ("%.1f км" % (d / 1000.0) if d >= 1000.0 else "%d м" % int(d)) + (("  ·  " + pl["city"]) if pl["city"] != "" else "")
	tx.add_child(sub)
	var go := UI.button("ИЗБЕРИ", pl["name"] != current_name, Vector2(150, 50), 18)
	go.pressed.connect(func():
		chosen.emit(p, pl["name"])
		close())
	row.add_child(go)
	return card
