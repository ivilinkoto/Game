extends CanvasLayer
## GPS: категории като големи плочки → списък с места (разстояние, град) → „ИЗБЕРИ“.
## Избраното място: линия по пътя (миникарта, карта, навигация) и указател горе вдясно (nav_banner.gd).

signal chosen(pos: Vector3, name: String)        # Vector3.INF = изчисти маршрута
signal closed

const GameData := preload("res://scripts/game_data.gd")
const MapIcons := preload("res://scripts/map_icons.gd")
const UI := preload("res://scripts/ui_theme.gd")

## [вид, заглавие, подзаглавие, цвят]
const CATS := [
	["important", "Важни места", "стая, камион, колело", Color(1.0, 0.62, 0.16)],
	["dorm", "Общежития", "своя стая и наем", Color(0.55, 0.38, 0.86)],
	["post", "Пощи", "работа като пощальон", Color(0.97, 0.72, 0.08)],
	["depot", "Компании", "складове и товари", Color(0.3, 0.7, 1.0)],
	["school", "Автошкола", "книжка C и CE", Color(0.86, 0.2, 0.16)],
	["dealer", "Автосалони", "купи или наеми камион", Color(0.95, 0.72, 0.2)],
	["police", "Пътна полиция", "контролни пунктове", Color(0.25, 0.45, 1.0)],
	["fuel", "Бензиностанции", "гориво", Color(0.2, 0.66, 0.42)],
	["service", "Автосервизи", "ремонт и шоурум", Color(0.2, 0.5, 0.88)],
]

var from := Vector3.ZERO
var current_name := ""
var extras := []                 # „важните места“ от играта: [{kind, name, pos, city, icon}]
var page_tiles: Control
var page_list: Control
var list: VBoxContainer
var list_title: Label
var current_l: Label
var clear_btn: Button
var tiles := {}


func _ready() -> void:
	layer = 22
	visible = false
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.5)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed:
			close())
	add_child(dim)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UI.glass(22, Color(0.03, 0.045, 0.07, 0.95), Color(1, 1, 1, 0.1), 22))
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	panel.custom_minimum_size = Vector2(900, 560)
	add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	panel.add_child(box)
	# заглавие
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	box.add_child(head)
	head.add_child(UI.icon("pin", 36.0, UI.ACCENT))
	var title := UI.label(32, UI.TEXT, 900, true)
	title.text = "GPS НАВИГАЦИЯ"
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
	clear_btn = UI.button("ИЗЧИСТИ МАРШРУТА", false, Vector2(250, 46), 16)
	clear_btn.pressed.connect(func():
		chosen.emit(Vector3.INF, "")
		close())
	cur.add_child(clear_btn)
	# страница 1: плочките с категориите
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page_tiles = grid
	box.add_child(grid)
	for c in CATS:
		grid.add_child(_tile(c))
	# страница 2: списъкът на категорията
	var lp := VBoxContainer.new()
	lp.add_theme_constant_override("separation", 10)
	lp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page_list = lp
	box.add_child(lp)
	var lh := HBoxContainer.new()
	lh.add_theme_constant_override("separation", 12)
	lp.add_child(lh)
	var back := UI.button("НАЗАД", false, Vector2(150, 46), 17)
	back.pressed.connect(func(): _show_tiles())
	lh.add_child(back)
	list_title = UI.label(24, UI.TEXT, 900, true)
	list_title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	lh.add_child(list_title)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lp.add_child(scroll)
	list = VBoxContainer.new()
	list.add_theme_constant_override("separation", 8)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	Audio.hook_buttons(self)


## Голяма плочка: иконка, заглавие, подзаглавие и брой места
func _tile(c: Array) -> Control:
	var b := Button.new()
	b.custom_minimum_size = Vector2(200, 160)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var col: Color = c[3]
	for st in ["normal", "hover", "pressed", "focus"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(col.r, col.g, col.b, 0.16 if st != "pressed" else 0.3)
		sb.set_corner_radius_all(16)
		sb.border_color = Color(col.r, col.g, col.b, 0.85 if st == "hover" or st == "pressed" else 0.45)
		sb.set_border_width_all(2)
		sb.border_width_bottom = 5
		b.add_theme_stylebox_override(st, sb)
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 18
	v.offset_top = 14
	v.offset_right = -14
	v.offset_bottom = -12
	v.add_theme_constant_override("separation", 4)
	b.add_child(v)
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(top)
	var ic := Control.new()
	ic.custom_minimum_size = Vector2(56, 56)
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var kind: String = c[0]
	ic.draw.connect(func(): _cat_icon(ic, kind, col))
	top.add_child(ic)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(spacer)
	var cnt := UI.label(30, Color(col.r, col.g, col.b).lightened(0.2), 900, true)
	cnt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(cnt)
	var t := UI.label(23, UI.TEXT, 900, true)
	t.text = c[1]
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(t)
	var s := UI.label(15, UI.MUTED, 600)
	s.text = c[2]
	s.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(s)
	b.pressed.connect(func(): _show_list(kind))
	tiles[kind] = cnt
	return b


func _cat_icon(ic: Control, kind: String, col: Color) -> void:
	var p := ic.size / 2.0
	if kind == "important":
		ic.draw_circle(p, 26, Color(0, 0, 0, 0.5))
		ic.draw_circle(p, 24, col)
		var star := PackedVector2Array()
		for k in 10:
			var r := 15.0 if k % 2 == 0 else 6.5
			var a := -PI / 2 + k * PI / 5
			star.append(p + Vector2(cos(a), sin(a)) * r)
		ic.draw_colored_polygon(star, Color.WHITE)
	else:
		MapIcons.place(ic, kind, p, 21.0)


func open(player_pos: Vector3, target_name: String, important: Array) -> void:
	from = player_pos
	current_name = target_name
	extras = important
	current_l.text = ("Маршрут до: %s" % target_name) if target_name != "" else "Избери накъде да те води GPS-ът."
	clear_btn.visible = target_name != ""
	for c in CATS:
		tiles[c[0]].text = str(_items(c[0]).size())
	visible = true
	_show_tiles()


func close() -> void:
	visible = false
	closed.emit()


func _show_tiles() -> void:
	page_tiles.visible = true
	page_list.visible = false


func _items(kind: String) -> Array:
	if kind == "important":
		return extras
	var items := []
	for pl in GameData.places():
		if pl["kind"] == kind:
			items.append(pl)
	items.sort_custom(func(a, b): return (a["pos"] as Vector3).distance_to(from) < (b["pos"] as Vector3).distance_to(from))
	return items


func _show_list(kind: String) -> void:
	page_tiles.visible = false
	page_list.visible = true
	for c in CATS:
		if c[0] == kind:
			list_title.text = str(c[1]).to_upper()
	for ch in list.get_children():
		ch.queue_free()
	for pl in _items(kind):
		list.add_child(_row(pl))


func _row(pl: Dictionary) -> Control:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UI.glass(12, Color(1, 1, 1, 0.05), Color(1, 1, 1, 0.08), 10))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	card.add_child(row)
	var ic := Control.new()
	ic.custom_minimum_size = Vector2(44, 44)
	var kind_: String = pl.get("icon", pl["kind"])
	ic.draw.connect(func():
		if kind_ in ["truck", "bike", "room"]:
			_cat_icon(ic, "important", UI.ACCENT)
		else:
			MapIcons.place(ic, kind_, ic.size / 2.0, 16.0))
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
	sub.text = ("%.1f км" % (d / 1000.0) if d >= 1000.0 else "%d м" % int(d)) + (("  ·  " + str(pl["city"])) if str(pl.get("city", "")) != "" else "")
	tx.add_child(sub)
	var go := UI.button("ИЗБЕРИ", pl["name"] != current_name, Vector2(150, 50), 18)
	go.pressed.connect(func():
		chosen.emit(p, pl["name"])
		close())
	row.add_child(go)
	return card
