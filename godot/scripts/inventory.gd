extends CanvasLayer
## Инвентарът: раница с места (6 × 4), раздели (всичко / документи / вещи) и карта с подробности
## за избрания предмет. Документите се отварят (doc_card.gd) или се показват на играч до теб.
##   open(items, owner) – items: [{id, kind ("doc"/"item"), name, short, desc, color, icon, facts: [[надпис, стойност]], doc}]

signal open_doc(item: Dictionary)
signal show_doc(item: Dictionary)
signal closed

const UI := preload("res://scripts/ui_theme.gd")
const Icons := preload("res://scripts/icons.gd")
const COLS := 6
const ROWS := 4
const SLOT := 98.0

const TABS := [["all", "ВСИЧКО"], ["doc", "ДОКУМЕНТИ"], ["item", "ВЕЩИ"]]

var items := []
var tab := "all"
var selected := -1
var panel: PanelContainer
var grid: GridContainer
var slots := []
var tab_btns := {}
var cap_l: Label
var owner_l: Label
# подробности
var det_box: VBoxContainer
var det_empty: Control
var det_preview: Control
var det_name: Label
var det_chip: Label
var det_desc: Label
var det_facts: VBoxContainer
var btn_open: Button
var btn_show: Button
var t := 0.0
var opened_frame := 0


func _ready() -> void:
	layer = 23
	visible = false
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.01, 0.03, 0.62)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed:
			close())
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	panel = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.03, 0.045, 0.07, 0.96)
	sb.set_corner_radius_all(26)
	sb.border_color = Color(1, 1, 1, 0.08)
	sb.set_border_width_all(1)
	sb.border_width_top = 4
	sb.border_color = Color(1, 1, 1, 0.1)
	sb.shadow_color = Color(0, 0, 0, 0.55)
	sb.shadow_size = 40
	sb.content_margin_left = 30
	sb.content_margin_right = 30
	sb.content_margin_top = 24
	sb.content_margin_bottom = 26
	panel.add_theme_stylebox_override("panel", sb)
	center.add_child(panel)
	var deco := Control.new()             # оранжевата лента и сиянието горе
	deco.mouse_filter = Control.MOUSE_FILTER_IGNORE
	deco.draw.connect(func(): _draw_deco(deco))
	panel.add_child(deco)
	var main := VBoxContainer.new()
	main.add_theme_constant_override("separation", 14)
	panel.add_child(main)
	main.add_child(_header())
	main.add_child(_tabs())
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 24)
	main.add_child(body)
	body.add_child(_grid())
	body.add_child(_details())
	Audio.hook_buttons(self)


# ---------------------------------------------------------------- изграждане

func _header() -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 16)
	var ic := TextureRect.new()
	ic.texture = Icons.button("bag", 64, Color(1.0, 0.62, 0.16, 0.9))
	ic.custom_minimum_size = Vector2(64, 64)
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	h.add_child(ic)
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", -2)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(tv)
	var title := UI.label(36, UI.TEXT, 900, true)
	title.text = "ИНВЕНТАР"
	tv.add_child(title)
	owner_l = UI.label(17, UI.MUTED, 600)
	tv.add_child(owner_l)
	var cap := PanelContainer.new()
	cap.add_theme_stylebox_override("panel", UI.chip(Color(1, 1, 1, 0.06), 10))
	cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cap_l = UI.label(18, UI.TEXT, 800, true)
	cap.add_child(cap_l)
	h.add_child(cap)
	var x := UI.button("ЗАТВОРИ", false, Vector2(170, 54), 18)
	x.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	x.pressed.connect(close)
	h.add_child(x)
	return h


func _tabs() -> Control:
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", 10)
	for tb in TABS:
		var b := Button.new()
		b.custom_minimum_size = Vector2(190, 42)
		b.add_theme_font_override("font", UI.font(800, true))
		b.add_theme_font_size_override("font_size", 17)
		var id: String = tb[0]
		b.pressed.connect(func():
			tab = id
			selected = -1
			_refresh())
		r.add_child(b)
		tab_btns[id] = b
	return r


func _grid() -> Control:
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", UI.glass(18, Color(1, 1, 1, 0.025), Color(1, 1, 1, 0.06), 14))
	grid = GridContainer.new()
	grid.columns = COLS
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	frame.add_child(grid)
	for i in COLS * ROWS:
		var s := Button.new()
		s.custom_minimum_size = Vector2(SLOT, SLOT)
		s.focus_mode = Control.FOCUS_NONE
		for st in ["normal", "hover", "pressed", "focus", "disabled"]:
			s.add_theme_stylebox_override(st, StyleBoxEmpty.new())
		var idx := i
		s.draw.connect(func(): _draw_slot(s, idx))
		s.pressed.connect(func(): _select(idx))
		s.mouse_entered.connect(func(): s.queue_redraw())
		s.mouse_exited.connect(func(): s.queue_redraw())
		grid.add_child(s)
		slots.append(s)
	return frame


func _details() -> Control:
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(390, 0)
	card.add_theme_stylebox_override("panel", UI.glass(20, Color(1, 1, 1, 0.035), Color(1, 1, 1, 0.07), 18))
	var stack := MarginContainer.new()          # подробностите или „избери предмет“ – едно върху друго
	card.add_child(stack)
	det_empty = VBoxContainer.new()
	(det_empty as VBoxContainer).alignment = BoxContainer.ALIGNMENT_CENTER
	var e_ic := Control.new()
	e_ic.custom_minimum_size = Vector2(0, 120)
	e_ic.draw.connect(func():
		var c := e_ic.size / 2.0
		e_ic.draw_arc(c, 46, 0, TAU, 48, Color(1, 1, 1, 0.08), 3, true)
		e_ic.draw_arc(c, 46, -PI / 2, -PI / 2 + 1.2, 24, Color(1.0, 0.62, 0.16, 0.6), 3, true)
		var col := Color(1, 1, 1, 0.3)
		e_ic.draw_arc(c + Vector2(0, -16), 9, PI, TAU, 16, col, 4, true)
		var bag := StyleBoxFlat.new()
		bag.bg_color = Color(0, 0, 0, 0)
		bag.border_color = col
		bag.set_border_width_all(4)
		bag.set_corner_radius_all(10)
		e_ic.draw_style_box(bag, Rect2(c + Vector2(-20, -16), Vector2(40, 40)))
		e_ic.draw_rect(Rect2(c + Vector2(-12, 6), Vector2(24, 4)), col))
	det_empty.add_child(e_ic)
	var e_l := UI.label(20, UI.MUTED, 700, true)
	e_l.text = "Избери предмет"
	e_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	det_empty.add_child(e_l)
	var e_s := UI.label(15, Color(UI.MUTED, 0.7), 500)
	e_s.text = "Документите се отварят и могат\nда се покажат на играч до теб."
	e_s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	det_empty.add_child(e_s)
	stack.add_child(det_empty)
	det_box = VBoxContainer.new()
	det_box.add_theme_constant_override("separation", 8)
	stack.add_child(det_box)
	det_preview = Control.new()
	det_preview.custom_minimum_size = Vector2(354, 150)
	det_preview.draw.connect(_draw_preview)
	det_box.add_child(det_preview)
	var chip := PanelContainer.new()
	chip.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	chip.add_theme_stylebox_override("panel", UI.chip(Color(0.2, 0.85, 0.76, 0.16), 6))
	det_chip = UI.label(13, UI.TEAL, 800, true)
	chip.add_child(det_chip)
	det_box.add_child(chip)
	det_name = UI.label(27, UI.TEXT, 900, true)
	det_box.add_child(det_name)
	det_desc = UI.label(15, UI.MUTED, 500)
	det_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	det_desc.custom_minimum_size = Vector2(354, 0)
	det_box.add_child(det_desc)
	det_facts = VBoxContainer.new()
	det_facts.add_theme_constant_override("separation", 4)
	det_box.add_child(det_facts)
	var sp := Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	det_box.add_child(sp)
	btn_open = UI.button("ОТВОРИ", true, Vector2(354, 50), 18)
	btn_open.pressed.connect(func():
		if selected >= 0:
			open_doc.emit(_visible()[selected]))
	det_box.add_child(btn_open)
	btn_show = UI.button("ПОКАЖИ НА ИГРАЧ ДО ТЕБ", false, Vector2(354, 46), 16)
	btn_show.pressed.connect(func():
		if selected >= 0:
			show_doc.emit(_visible()[selected]))
	det_box.add_child(btn_show)
	return card


# ---------------------------------------------------------------- отваряне

func open(p_items: Array, owner_text: String) -> void:
	items = p_items
	owner_l.text = owner_text
	if selected < 0 and not _visible().is_empty():
		selected = 0
	_refresh()
	visible = true
	opened_frame = Engine.get_process_frames()
	panel.pivot_offset = panel.size / 2.0
	panel.modulate.a = 0.0
	panel.scale = Vector2(0.94, 0.94)
	var tw := create_tween().set_parallel().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(panel, "modulate:a", 1.0, 0.18)
	tw.tween_property(panel, "scale", Vector2.ONE, 0.28)
	Audio.sfx("tab", -6.0)


func close() -> void:
	if not visible:
		return
	visible = false
	closed.emit()


func is_open() -> bool:
	return visible


func _visible() -> Array:
	if tab == "all":
		return items
	return items.filter(func(it): return it["kind"] == tab)


func _refresh() -> void:
	var vis := _visible()
	if selected >= vis.size():
		selected = vis.size() - 1
	cap_l.text = "%d / %d" % [items.size(), COLS * ROWS]
	for tb in TABS:
		var b: Button = tab_btns[tb[0]]
		var n := items.size() if tb[0] == "all" else items.filter(func(it): return it["kind"] == tb[0]).size()
		b.text = "%s  %d" % [tb[1], n]
		var on: bool = tab == tb[0]
		for st in ["normal", "hover", "pressed", "focus"]:
			var s := StyleBoxFlat.new()
			s.set_corner_radius_all(12)
			s.skew = Vector2(UI.SKEW * 0.6, 0)
			if on:
				s.bg_color = UI.ACCENT
				s.shadow_color = Color(1.0, 0.5, 0.1, 0.35)
				s.shadow_size = 10
			else:
				s.bg_color = Color(1, 1, 1, 0.09 if st == "hover" else 0.05)
				s.border_color = Color(1, 1, 1, 0.08)
				s.set_border_width_all(1)
			b.add_theme_stylebox_override(st, s)
		var fc := Color(0.1, 0.06, 0.02) if on else UI.TEXT
		for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			b.add_theme_color_override(k, fc)
	for s in slots:
		s.queue_redraw()
	_update_details()


func _select(i: int) -> void:
	if i >= _visible().size():
		return
	selected = i
	Audio.sfx("click", -6.0)
	_refresh()
	det_box.modulate.a = 0.3
	create_tween().tween_property(det_box, "modulate:a", 1.0, 0.15)


func _update_details() -> void:
	var vis := _visible()
	var has := selected >= 0 and selected < vis.size()
	det_empty.visible = not has
	det_box.visible = has
	if not has:
		return
	var it: Dictionary = vis[selected]
	det_name.text = it["name"]
	det_chip.text = "ДОКУМЕНТ" if it["kind"] == "doc" else "ВЕЩ"
	det_desc.text = it.get("desc", "")
	for c in det_facts.get_children():
		c.queue_free()
	for f in it.get("facts", []):
		var row := HBoxContainer.new()
		var a := UI.label(15, UI.MUTED, 600)
		a.text = f[0]
		a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(a)
		var b := UI.label(15, UI.TEXT, 800)
		b.text = f[1]
		row.add_child(b)
		det_facts.add_child(row)
	var ot := str(it.get("open_text", "ОТВОРИ"))
	var st := str(it.get("show_text", "ПОКАЖИ НА ИГРАЧ ДО ТЕБ"))
	btn_open.text = ot
	btn_show.text = st
	btn_open.visible = it["kind"] == "doc" and ot != ""
	btn_show.visible = it["kind"] == "doc" and st != ""
	det_preview.queue_redraw()


func _process(delta: float) -> void:
	if not visible:
		return
	t += delta
	det_preview.queue_redraw()        # блясъкът по документа
	if Engine.get_process_frames() != opened_frame and (Input.is_action_just_pressed("ui_cancel") or Input.is_action_just_pressed("inventory")):
		close.call_deferred()


# ---------------------------------------------------------------- рисуване

func _draw_deco(c: Control) -> void:
	var w := c.size.x
	# сияние зад заглавието
	for k in 14:
		var r := 220.0 - k * 14.0
		c.draw_circle(Vector2(60, 20), r, Color(1.0, 0.55, 0.15, 0.012))
	c.draw_rect(Rect2(Vector2(0, -24), Vector2(w * 0.22, 4)), UI.ACCENT)
	c.draw_rect(Rect2(Vector2(w * 0.22, -24), Vector2(w * 0.08, 4)), Color(UI.ACCENT, 0.4))


func _draw_slot(s: Button, idx: int) -> void:
	var vis := _visible()
	var r := Rect2(Vector2.ZERO, s.size)
	var has := idx < vis.size()
	var sel := has and idx == selected
	var hover := s.is_hovered()
	var base := StyleBoxFlat.new()
	base.set_corner_radius_all(16)
	if has:
		var col: Color = vis[idx].get("color", UI.ACCENT)
		base.bg_color = Color(col.r, col.g, col.b, 0.16 if not sel else 0.26)
		base.border_color = UI.ACCENT if sel else Color(col.r, col.g, col.b, 0.55 if hover else 0.35)
		base.set_border_width_all(3 if sel else 1)
		base.border_width_bottom = 3 if sel else 4
		if not sel:
			base.border_color = Color(col.r, col.g, col.b, 0.5)
		if sel:
			base.shadow_color = Color(1.0, 0.55, 0.12, 0.45)
			base.shadow_size = 14
	else:
		base.bg_color = Color(1, 1, 1, 0.03 if not hover else 0.05)
		base.border_color = Color(1, 1, 1, 0.05)
		base.set_border_width_all(1)
	s.draw_style_box(base, r)
	if not has:
		var c := r.get_center()
		var d := 5.0
		s.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -d), c + Vector2(d, 0), c + Vector2(0, d), c + Vector2(-d, 0)]), Color(1, 1, 1, 0.05))
		return
	var it: Dictionary = vis[idx]
	# лек блясък отгоре
	s.draw_rect(Rect2(Vector2(10, 6), Vector2(s.size.x - 20, 2)), Color(1, 1, 1, 0.08))
	draw_item_icon(s, it, Rect2(Vector2(14, 12), Vector2(s.size.x - 28, s.size.y - 44)), 0.0)
	var f := UI.font(800, true)
	var txt: String = it.get("short", it["name"])
	var fs := 13
	var tw := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	s.draw_string(f, Vector2((s.size.x - tw) / 2.0, s.size.y - 12), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UI.TEXT if sel else Color(UI.TEXT, 0.8))


func _draw_preview() -> void:
	var c := det_preview
	var vis := _visible()
	if selected < 0 or selected >= vis.size():
		return
	var it: Dictionary = vis[selected]
	var col: Color = it.get("color", UI.ACCENT)
	var r := Rect2(Vector2.ZERO, c.size)
	var bg := StyleBoxFlat.new()
	bg.set_corner_radius_all(16)
	bg.bg_color = Color(col.r * 0.25, col.g * 0.25, col.b * 0.25, 0.6)
	c.draw_style_box(bg, r)
	for k in 12:
		c.draw_circle(r.get_center() + Vector2(0, 20), 150.0 - k * 11.0, Color(col.r, col.g, col.b, 0.025))
	# лъчи
	for k in 10:
		var a := t * 0.15 + k * TAU / 10.0
		var p0 := r.get_center()
		c.draw_colored_polygon(PackedVector2Array([p0, p0 + Vector2(cos(a - 0.08), sin(a - 0.08)) * 260.0, p0 + Vector2(cos(a + 0.08), sin(a + 0.08)) * 260.0]), Color(1, 1, 1, 0.018))
	draw_item_icon(c, it, Rect2(Vector2(60, 22), Vector2(c.size.x - 120, c.size.y - 44)), t)


## Иконката на предмета (рисува се в правоъгълника r); shine – време за блясъка (0 = без)
static func draw_item_icon(c: CanvasItem, it: Dictionary, r: Rect2, shine: float) -> void:
	match it.get("icon", ""):
		"license":
			_mini_card(c, r, Color(0.98, 0.84, 0.88), Color(0.82, 0.9, 0.99), Color(0.12, 0.26, 0.6), shine, it)
		"badge":
			var col: Color = it.get("color", UI.ACCENT)
			_mini_card(c, r, col.lightened(0.25), col.darkened(0.15), Color(1, 1, 1), shine, it)
			# щипка за ревера
			var cw := minf(r.size.x, r.size.y * 1.586)
			var top := Vector2(r.get_center().x, r.get_center().y - cw / 1.586 / 2.0)
			c.draw_rect(Rect2(top + Vector2(-r.size.x * 0.08, -r.size.x * 0.06), Vector2(r.size.x * 0.16, r.size.x * 0.1)), Color(0.75, 0.77, 0.8))
		"talon":
			_talon(c, r, it, shine)
		_:
			c.draw_circle(r.get_center(), minf(r.size.x, r.size.y) * 0.35, it.get("color", UI.ACCENT))


## Регистрационен талон: зеленикав лист със силуета и цвета на камиона, номер отдолу
static func _talon(c: CanvasItem, r: Rect2, it: Dictionary, shine: float) -> void:
	var w := minf(r.size.x, r.size.y * 1.42)
	var h := w / 1.42
	var o := r.position + (r.size - Vector2(w, h)) / 2.0
	var sh := StyleBoxFlat.new()
	sh.bg_color = Color(0.86, 0.92, 0.84)
	sh.set_corner_radius_all(int(w * 0.05))
	sh.shadow_color = Color(0, 0, 0, 0.45)
	sh.shadow_size = int(w * 0.05)
	sh.shadow_offset = Vector2(0, w * 0.025)
	c.draw_style_box(sh, Rect2(o, Vector2(w, h)))
	c.draw_rect(Rect2(o + Vector2(0, 0), Vector2(w, h * 0.18)), Color(0.18, 0.42, 0.3))
	for k in 6:                                                       # фина защитна мрежа
		c.draw_line(o + Vector2(w * k / 6.0, h * 0.18), o + Vector2(w * (k + 1) / 6.0, h), Color(0.2, 0.5, 0.35, 0.12), 1.0)
	var col: Color = it.get("color", UI.ACCENT)
	preload("res://scripts/dealer_ui.gd")._draw_silhouette(c, Rect2(o + Vector2(w * 0.08, h * 0.26), Vector2(w * 0.5, h * 0.42)), str(it.get("model", "titan")), col.darkened(0.1))
	for k in 3:
		c.draw_rect(Rect2(o + Vector2(w * 0.64, h * (0.3 + k * 0.13)), Vector2(w * (0.28 - k * 0.05), h * 0.05)), Color(0.15, 0.3, 0.22, 0.5))
	# номер
	var plate := Rect2(o + Vector2(w * 0.1, h * 0.75), Vector2(w * 0.5, h * 0.15))
	c.draw_rect(plate, Color.WHITE)
	c.draw_rect(Rect2(plate.position, Vector2(plate.size.x * 0.12, plate.size.y)), Color(0.1, 0.25, 0.7))
	c.draw_rect(plate, Color(0, 0, 0, 0.6), false, 1.0)
	if shine > 0.0:
		var x := fmod(shine * 0.35, 1.6) - 0.3
		c.draw_rect(Rect2(o + Vector2(w * clampf(x, 0, 0.9), 0), Vector2(w * 0.06, h)), Color(1, 1, 1, 0.15))


static func _mini_card(c: CanvasItem, r: Rect2, c0: Color, c1: Color, ink: Color, shine: float, it: Dictionary) -> void:
	var w := minf(r.size.x, r.size.y * 1.586)
	var h := w / 1.586
	var o := r.position + (r.size - Vector2(w, h)) / 2.0
	var rad := w * 0.06
	# сянка
	var sh := StyleBoxFlat.new()
	sh.bg_color = Color(0, 0, 0, 0.0)
	sh.shadow_color = Color(0, 0, 0, 0.45)
	sh.shadow_size = int(w * 0.06)
	sh.shadow_offset = Vector2(0, w * 0.03)
	sh.set_corner_radius_all(int(rad))
	c.draw_style_box(sh, Rect2(o, Vector2(w, h)))
	var pts := _round_rect(Rect2(o, Vector2(w, h)), rad)
	var cols := PackedColorArray()
	for p in pts:
		cols.append(c0.lerp(c1, clampf((p.x - o.x) / w * 0.8 + (p.y - o.y) / h * 0.2, 0, 1)))
	c.draw_polygon(pts, cols)
	# горна лента
	c.draw_rect(Rect2(o + Vector2(w * 0.05, h * 0.08), Vector2(w * 0.9, h * 0.1)), Color(ink, 0.85))
	# снимка
	c.draw_rect(Rect2(o + Vector2(w * 0.06, h * 0.27), Vector2(w * 0.25, h * 0.55)), Color(ink, 0.25))
	c.draw_circle(o + Vector2(w * 0.185, h * 0.45), w * 0.055, Color(ink, 0.5))
	c.draw_rect(Rect2(o + Vector2(w * 0.1, h * 0.56), Vector2(w * 0.17, h * 0.26)), Color(ink, 0.5))
	# редове текст
	for k in 4:
		c.draw_rect(Rect2(o + Vector2(w * 0.37, h * (0.3 + k * 0.12)), Vector2(w * (0.5 - k * 0.07), h * 0.045)), Color(ink, 0.45))
	# категориите / емблема
	if it.get("icon", "") == "license":
		var cats: Array = it.get("cats", [])
		for k in 2:
			var on: bool = k < cats.size()
			c.draw_rect(Rect2(o + Vector2(w * (0.37 + k * 0.16), h * 0.78), Vector2(w * 0.13, h * 0.12)), Color(0.85, 0.2, 0.15) if on else Color(ink, 0.15))
	else:
		c.draw_circle(o + Vector2(w * 0.85, h * 0.8), w * 0.07, Color(1, 1, 1, 0.8))
	# холограма и блясък
	c.draw_circle(o + Vector2(w * 0.86, h * 0.36), w * 0.06, Color.from_hsv(fmod(shine * 0.2, 1.0), 0.35, 1.0, 0.75))
	if shine > 0.0:
		var x := fmod(shine * 0.35, 1.6) - 0.3
		var a := o + Vector2(w * x, 0)
		var poly := PackedVector2Array([a, a + Vector2(w * 0.12, 0), a + Vector2(w * 0.12 - h * 0.35, h), a + Vector2(-h * 0.35, h)])
		var clip := Geometry2D.intersect_polygons(poly, pts)
		for pc in clip:
			c.draw_colored_polygon(pc, Color(1, 1, 1, 0.22))


static func _round_rect(r: Rect2, rad: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var cs := [[r.position + Vector2(rad, rad), PI], [Vector2(r.end.x - rad, r.position.y + rad), PI * 1.5],
		[r.end - Vector2(rad, rad), 0.0], [Vector2(r.position.x + rad, r.end.y - rad), PI * 0.5]]
	for cc in cs:
		for k in 7:
			var a: float = cc[1] + k * (PI / 2.0) / 6.0
			pts.append((cc[0] as Vector2) + Vector2(cos(a), sin(a)) * rad)
	return pts
