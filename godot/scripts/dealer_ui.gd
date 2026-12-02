extends CanvasLayer
## Автосалонът: каталог с 3D преглед (въртиш с пръст), характеристики, избор на цвят,
## покупка и наем; раздел „Моите камиони“ – кой да караш, продажба, оставащ наем.
##   open(dealer_name, money, garage, company_name, now)

signal buy(model: String, color: Color)
signal rent(model: String, color: Color)
signal drive(idx: int)            # -1 служебният, -2 наетият, 0.. собствен
signal sell(idx: int)
signal closed

const UI := preload("res://scripts/ui_theme.gd")
const GD := preload("res://scripts/game_data.gd")
const Dealer := preload("res://scripts/dealer.gd")

const PALETTE := [Color(0.82, 0.26, 0.05), Color(0.62, 0.05, 0.05), Color(0.9, 0.62, 0.08), Color(0.1, 0.36, 0.2),
	Color(0.07, 0.2, 0.55), Color(0.2, 0.55, 0.85), Color(0.93, 0.93, 0.95), Color(0.45, 0.47, 0.5),
	Color(0.08, 0.08, 0.09), Color(0.42, 0.12, 0.45), Color(0.55, 0.38, 0.2), Color(0.1, 0.55, 0.55)]

var panel: PanelContainer
var title_l: Label
var money_l: Label
var tab := "catalog"
var tab_btns := {}
var page_cat: Control
var page_mine: Control
var cards := []
var sel := 0
var color_i := 0
var swatches := []
# преглед
var vp: SubViewport
var stage: Node3D
var shown: Node3D
var yaw := 0.6
var drag := false
var idle := 0.0
# подробности
var d_brand: Label
var d_name: Label
var d_kind: Label
var d_desc: Label
var bars := {}
var d_facts: VBoxContainer
var btn_buy: Button
var btn_rent: Button
var price_l: Label
var mine_list: VBoxContainer
var money := 0
var garage := {}
var company_name := ""
var now := 0.0
var opened_frame := 0


func _ready() -> void:
	layer = 24
	visible = false
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.01, 0.03, 0.66)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	panel = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.03, 0.045, 0.07, 0.97)
	sb.set_corner_radius_all(24)
	sb.border_width_top = 4
	sb.border_color = Color(0.95, 0.72, 0.2, 0.85)
	sb.shadow_color = Color(0, 0, 0, 0.55)
	sb.shadow_size = 40
	sb.content_margin_left = 22
	sb.content_margin_right = 22
	sb.content_margin_top = 16
	sb.content_margin_bottom = 18
	panel.add_theme_stylebox_override("panel", sb)
	center.add_child(panel)
	var main := VBoxContainer.new()
	main.add_theme_constant_override("separation", 10)
	panel.add_child(main)
	main.add_child(_header())
	var stack := MarginContainer.new()
	main.add_child(stack)
	page_cat = _catalog()
	stack.add_child(page_cat)
	page_mine = _mine()
	stack.add_child(page_mine)
	Audio.hook_buttons(self)


# ---------------------------------------------------------------- изграждане

func _header() -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", -4)
	h.add_child(tv)
	var t0 := UI.label(13, Color(0.95, 0.72, 0.2), 800, true)
	t0.text = "АВТОСАЛОН ЗА КАМИОНИ"
	tv.add_child(t0)
	title_l = UI.label(28, UI.TEXT, 900, true)
	tv.add_child(title_l)
	var sp := Control.new()
	sp.custom_minimum_size = Vector2(18, 0)
	h.add_child(sp)
	for tb in [["catalog", "КАТАЛОГ"], ["mine", "МОИТЕ КАМИОНИ"]]:
		var b := Button.new()
		b.custom_minimum_size = Vector2(170, 40)
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		b.add_theme_font_override("font", UI.font(800, true))
		b.add_theme_font_size_override("font_size", 15)
		var id: String = tb[0]
		b.text = tb[1]
		b.pressed.connect(func():
			tab = id
			_refresh())
		h.add_child(b)
		tab_btns[id] = b
	var fill := Control.new()
	fill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(fill)
	var chip := PanelContainer.new()
	chip.add_theme_stylebox_override("panel", UI.chip(Color(0.42, 0.93, 0.55, 0.14), 10))
	chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	money_l = UI.label(19, UI.GOOD, 900, true)
	chip.add_child(money_l)
	h.add_child(chip)
	var x := UI.button("ЗАТВОРИ", false, Vector2(140, 46), 16)
	x.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	x.pressed.connect(close)
	h.add_child(x)
	return h


func _catalog() -> Control:
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 14)
	# списък с моделите
	var lst := VBoxContainer.new()
	lst.add_theme_constant_override("separation", 7)
	lst.custom_minimum_size = Vector2(270, 0)
	body.add_child(lst)
	for i in GD.TRUCKS.size():
		var b := Button.new()
		b.custom_minimum_size = Vector2(270, 66)
		b.focus_mode = Control.FOCUS_NONE
		for st in ["normal", "hover", "pressed", "focus", "disabled"]:
			b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
		var idx := i
		b.draw.connect(func(): _draw_card(b, idx))
		b.pressed.connect(func(): _select(idx))
		b.mouse_entered.connect(func(): b.queue_redraw())
		b.mouse_exited.connect(func(): b.queue_redraw())
		lst.add_child(b)
		cards.append(b)
	# 3D преглед + цветове
	var mid := VBoxContainer.new()
	mid.add_theme_constant_override("separation", 8)
	body.add_child(mid)
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", UI.glass(16, Color(1, 1, 1, 0.03), Color(1, 1, 1, 0.07), 4))
	mid.add_child(frame)
	var svc := SubViewportContainer.new()
	svc.stretch = true
	svc.custom_minimum_size = Vector2(500, 372)
	svc.gui_input.connect(_preview_input)
	frame.add_child(svc)
	vp = SubViewport.new()
	vp.own_world_3d = true
	vp.transparent_bg = false
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	svc.add_child(vp)
	_build_stage()
	var hint := UI.label(12, Color(UI.MUTED, 0.8), 600)
	hint.text = "Плъзни, за да завъртиш камиона"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mid.add_child(hint)
	var cl := UI.label(13, UI.MUTED, 800, true)
	cl.text = "ЦВЯТ НА БОЯТА"
	mid.add_child(cl)
	var sw := HBoxContainer.new()
	sw.add_theme_constant_override("separation", 6)
	mid.add_child(sw)
	for i in PALETTE.size():
		var s := Button.new()
		s.custom_minimum_size = Vector2(36, 36)
		s.focus_mode = Control.FOCUS_NONE
		for st in ["normal", "hover", "pressed", "focus"]:
			s.add_theme_stylebox_override(st, StyleBoxEmpty.new())
		var k := i
		s.draw.connect(func():
			var c := s.size / 2.0
			if k == color_i:
				s.draw_circle(c, 17.5, Color(0.95, 0.72, 0.2))
			s.draw_circle(c, 14.5, Color(0, 0, 0, 0.5))
			s.draw_circle(c, 13.0, PALETTE[k])
			s.draw_arc(c + Vector2(-3, -3), 7.0, PI, PI * 1.5, 8, Color(1, 1, 1, 0.35), 2.0, true))
		s.pressed.connect(func():
			color_i = k
			for q in swatches:
				q.queue_redraw()
			_show_truck())
		sw.add_child(s)
		swatches.append(s)
	# подробности
	var det := PanelContainer.new()
	det.custom_minimum_size = Vector2(330, 0)
	det.add_theme_stylebox_override("panel", UI.glass(16, Color(1, 1, 1, 0.035), Color(1, 1, 1, 0.07), 14))
	body.add_child(det)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 5)
	det.add_child(v)
	d_brand = UI.label(13, Color(0.95, 0.72, 0.2), 800, true)
	v.add_child(d_brand)
	d_name = UI.label(24, UI.TEXT, 900, true)
	v.add_child(d_name)
	d_kind = UI.label(14, UI.TEAL, 700)
	v.add_child(d_kind)
	d_desc = UI.label(13, UI.MUTED, 500)
	d_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d_desc.custom_minimum_size = Vector2(300, 0)
	v.add_child(d_desc)
	for b in [["power", "Мощност"], ["speed", "Скорост"], ["eco", "Икономичност"], ["comfort", "Комфорт"]]:
		var row := VBoxContainer.new()
		row.add_theme_constant_override("separation", 1)
		var top := HBoxContainer.new()
		var a := UI.label(13, UI.TEXT, 700)
		a.text = b[1]
		a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(a)
		var val := UI.label(13, UI.MUTED, 700)
		top.add_child(val)
		row.add_child(top)
		var bar := Control.new()
		bar.custom_minimum_size = Vector2(300, 7)
		row.add_child(bar)
		v.add_child(row)
		bars[b[0]] = [bar, val, 0.0]
		var key: String = b[0]
		bar.draw.connect(func():
			var f: float = bars[key][2]
			bar.draw_rect(Rect2(Vector2.ZERO, bar.size), Color(1, 1, 1, 0.08))
			bar.draw_rect(Rect2(Vector2.ZERO, Vector2(bar.size.x * f, bar.size.y)), UI.ACCENT.lerp(UI.GOOD, f)))
	d_facts = VBoxContainer.new()
	d_facts.add_theme_constant_override("separation", 1)
	v.add_child(d_facts)
	var fl := Control.new()
	fl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(fl)
	price_l = UI.label(26, UI.TEXT, 900, true)
	v.add_child(price_l)
	btn_buy = UI.button("КУПИ", true, Vector2(300, 46), 17)
	btn_buy.pressed.connect(func(): buy.emit(GD.TRUCKS[sel]["id"], PALETTE[color_i]))
	v.add_child(btn_buy)
	btn_rent = UI.button("НАЕМИ", false, Vector2(300, 40), 15)
	btn_rent.pressed.connect(func(): rent.emit(GD.TRUCKS[sel]["id"], PALETTE[color_i]))
	v.add_child(btn_rent)
	return body


func _mine() -> Control:
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(1140, 470)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	mine_list = VBoxContainer.new()
	mine_list.add_theme_constant_override("separation", 8)
	mine_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(mine_list)
	return sc


func _build_stage() -> void:
	stage = Node3D.new()
	vp.add_child(stage)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.06, 0.075, 0.1)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.6, 0.7)
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	stage.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, 35, 0)
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	stage.add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-20, -140, 0)
	fill.light_energy = 0.5
	fill.light_color = Color(0.75, 0.85, 1.0)
	stage.add_child(fill)
	var floor_m := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 7.5
	cm.bottom_radius = 7.5
	cm.height = 0.1
	cm.radial_segments = 64
	floor_m.mesh = cm
	floor_m.position.y = -0.05
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.2, 0.21, 0.24)
	fm.roughness = 0.25
	fm.metallic = 0.2
	floor_m.material_override = fm
	stage.add_child(floor_m)
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 7.5
	tm.outer_radius = 7.58
	tm.rings = 64
	ring.mesh = tm
	var rm := StandardMaterial3D.new()
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm.albedo_color = Color(0.95, 0.72, 0.2)
	ring.material_override = rm
	stage.add_child(ring)
	var cam := Camera3D.new()
	cam.fov = 34.0
	cam.position = Vector3(0, 4.2, 15.5)
	cam.look_at_from_position(cam.position, Vector3(0, 1.45, 0))
	stage.add_child(cam)


# ---------------------------------------------------------------- рисуване

func _draw_card(b: Button, i: int) -> void:
	var t: Dictionary = GD.TRUCKS[i]
	var r := Rect2(Vector2.ZERO, b.size)
	var on := i == sel
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.95, 0.72, 0.2, 0.16) if on else (Color(1, 1, 1, 0.07) if b.is_hovered() else Color(1, 1, 1, 0.035))
	sb.set_corner_radius_all(12)
	sb.border_color = Color(0.95, 0.72, 0.2, 0.9) if on else Color(1, 1, 1, 0.06)
	sb.set_border_width_all(2 if on else 1)
	b.draw_style_box(sb, r)
	var f := UI.font(900, true)
	var f2 := UI.font(600)
	# мини силует отляво (цветът е от каталога)
	_draw_silhouette(b, Rect2(10, 14, 58, 38), str(t["id"]), Color(0.95, 0.72, 0.2) if on else Color(0.7, 0.75, 0.82))
	b.draw_string(f, Vector2(80, 25), str(t["brand"]).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.95, 0.72, 0.2, 0.9))
	b.draw_string(f, Vector2(80, 44), str(t["name"]), HORIZONTAL_ALIGNMENT_LEFT, 180, 16, UI.TEXT)
	b.draw_string(f2, Vector2(80, 60), "$%s  ·  %d к.с." % [_money(int(t["price"])), int(t["hp"])], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, UI.MUTED)
	if _owned(str(t["id"])):
		b.draw_string(f, Vector2(r.size.x - 64, 24), "ИМАШ", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, UI.GOOD)


## Схематичен страничен силует на модела (различен за всеки тип)
static func _draw_silhouette(c: CanvasItem, r: Rect2, id: String, col: Color) -> void:
	var s := r.size.x / 58.0
	var o := r.position
	var cab_x := 2.0
	var cab_w := 17.0
	var cab_h := 22.0
	match id:
		"aero":
			cab_h = 19.0
		"klasik":
			cab_h = 15.0
		"heavy":
			cab_h = 19.0
	if id == "hauler":
		c.draw_rect(Rect2(o + Vector2(0, 16) * s, Vector2(14, 10) * s), col)                 # капак
		c.draw_rect(Rect2(o + Vector2(13, 4) * s, Vector2(20, 22) * s), col)                 # кабина + спалня
		c.draw_rect(Rect2(o + Vector2(15, 7) * s, Vector2(6, 6) * s), Color(0, 0, 0, 0.6))
		c.draw_rect(Rect2(o + Vector2(32, 0) * s, Vector2(2, 20) * s), col)                  # комин
	else:
		c.draw_rect(Rect2(o + Vector2(cab_x, 26 - cab_h) * s, Vector2(cab_w, cab_h) * s), col)
		c.draw_rect(Rect2(o + Vector2(cab_x + 1, 26 - cab_h + 3) * s, Vector2(6, 6) * s), Color(0, 0, 0, 0.6))
		if id == "aero":
			c.draw_colored_polygon(PackedVector2Array([o + Vector2(cab_x + 6, 26 - cab_h) * s, o + Vector2(cab_x + cab_w, 26 - cab_h - 4) * s,
				o + Vector2(cab_x + cab_w, 26 - cab_h) * s]), col)
		if id == "heavy":
			c.draw_rect(Rect2(o + Vector2(0, 18) * s, Vector2(2, 8) * s), col)
	c.draw_rect(Rect2(o + Vector2(2, 25) * s, Vector2(54, 3) * s), col)
	var axles := [8.0, 40.0, 50.0]
	if id in ["aero", "klasik", "pirin"]:
		axles = [8.0, 46.0]
	if id == "hauler":
		axles = [5.0, 42.0, 51.0]
	for x in axles:
		c.draw_circle(o + Vector2(x, 31) * s, 4.2 * s, col)
		c.draw_circle(o + Vector2(x, 31) * s, 1.8 * s, Color(0.03, 0.045, 0.07))


static func _money(v: int) -> String:
	var s := str(absi(v))
	var out := ""
	while s.length() > 3:
		out = " " + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if v < 0 else "") + s + out


func _owned(id: String) -> bool:
	for t in garage.get("fleet", []):
		if str(t["m"]) == id:
			return true
	return false


# ---------------------------------------------------------------- логика

func open(dealer_name: String, p_money: int, p_garage: Dictionary, p_company: String, p_now: float) -> void:
	title_l.text = dealer_name
	update_state(p_money, p_garage, p_company, p_now)
	visible = true
	opened_frame = Engine.get_process_frames()
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_select(sel)
	panel.scale = Vector2(0.96, 0.96)
	panel.pivot_offset = panel.size / 2.0
	create_tween().tween_property(panel, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func update_state(p_money: int, p_garage: Dictionary, p_company: String, p_now: float) -> void:
	money = p_money
	garage = p_garage
	company_name = p_company
	now = p_now
	money_l.text = "$%s" % _money(money)
	_refresh()


func close() -> void:
	if not visible:
		return
	visible = false
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	closed.emit()


func _select(i: int) -> void:
	sel = clampi(i, 0, GD.TRUCKS.size() - 1)
	var t: Dictionary = GD.TRUCKS[sel]
	d_brand.text = "%s  ·  %s" % [str(t["brand"]).to_upper(), t["axles"]]
	d_name.text = t["name"]
	d_kind.text = t["kind"]
	d_desc.text = t["desc"]
	_bar("power", float(t["hp"]) / 750.0, "%d к.с." % int(t["hp"]))
	_bar("speed", (float(t["kmh"]) - 70.0) / 32.0, "%d км/ч" % int(t["kmh"]))
	_bar("eco", clampf(1.5 - float(t["fuel_k"]), 0.05, 1.0), "%d%% разход" % int(round(float(t["fuel_k"]) * 100)))
	_bar("comfort", float(t["comfort"]) / 5.0, "%d / 5" % int(t["comfort"]))
	for c in d_facts.get_children():
		c.queue_free()
	for f in [["Кабина", t["cab"]], ["Въртящ момент", "%d Нм" % int(t["nm"])], ["Наем", "$%s за %d ч" % [_money(int(t["rent"])), GD.RENT_HOURS]]]:
		var row := HBoxContainer.new()
		var a := UI.label(13, UI.MUTED, 600)
		a.text = f[0]
		a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(a)
		var b := UI.label(13, UI.TEXT, 800)
		b.text = str(f[1])
		row.add_child(b)
		d_facts.add_child(row)
	price_l.text = "$%s" % _money(int(t["price"]))
	btn_buy.text = "КУПИ ЗА $%s" % _money(int(t["price"]))
	btn_rent.text = "НАЕМИ ЗА %d Ч · $%s" % [GD.RENT_HOURS, _money(int(t["rent"]))]
	btn_buy.disabled = money < int(t["price"])
	btn_rent.disabled = money < int(t["rent"])
	for c in cards:
		c.queue_redraw()
	_show_truck()


func _bar(key: String, f: float, text: String) -> void:
	bars[key][2] = clampf(f, 0.04, 1.0)
	(bars[key][1] as Label).text = text
	(bars[key][0] as Control).queue_redraw()


func _show_truck() -> void:
	if shown != null:
		shown.queue_free()
	shown = Dealer.display(str(GD.TRUCKS[sel]["id"]), PALETTE[color_i], Transform3D(Basis(Vector3.UP, yaw), Vector3.ZERO), false, 1000.0)
	stage.add_child(shown)
	# дългите модели – малко по-назад, за да се събират
	var long := str(GD.TRUCKS[sel]["id"]) == "hauler"
	shown.scale = Vector3.ONE * (0.86 if long else 1.0)


func _preview_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton:
		drag = ev.pressed
		idle = 0.0
	elif ev is InputEventScreenTouch:
		drag = ev.pressed
		idle = 0.0
	elif (ev is InputEventMouseMotion and drag) or ev is InputEventScreenDrag:
		yaw += ev.relative.x * 0.01
		idle = 0.0


func _refresh() -> void:
	for id in tab_btns:
		var b: Button = tab_btns[id]
		var on: bool = id == tab
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.95, 0.72, 0.2, 0.9) if on else Color(1, 1, 1, 0.05)
		sb.set_corner_radius_all(10)
		sb.skew = Vector2(UI.SKEW, 0)
		for st in ["normal", "hover", "pressed", "focus"]:
			b.add_theme_stylebox_override(st, sb)
		var fc := Color(0.1, 0.06, 0.02) if on else UI.TEXT
		for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			b.add_theme_color_override(k, fc)
	page_cat.visible = tab == "catalog"
	page_mine.visible = tab == "mine"
	if tab == "mine":
		_fill_mine()
	elif visible:
		_select(sel)


func _fill_mine() -> void:
	for c in mine_list.get_children():
		mine_list.remove_child(c)
		c.queue_free()
	var d := str(garage.get("drive", ""))
	var rows := []
	rows.append([-1, "titan", Color(0.6, 0.65, 0.72), "Служебен камион", (company_name if company_name != "" else "без компания – не можеш да взимаш курсове"), d == "" or (d == "rent" and _rent_left() <= 0.0)])
	var r: Dictionary = garage.get("rent", {})
	if not r.is_empty() and _rent_left() > 0.0:
		var c: Array = r["c"]
		var left := _rent_left()
		rows.append([-2, str(r["m"]), Color(c[0], c[1], c[2]), "Под наем · " + str(GD.truck_stats(str(r["m"]))["name"]),
			"остават %d ч %02d мин · без удръжка от компания" % [int(left / 3600.0), int(fmod(left, 3600.0) / 60.0)], d == "rent"])
	var fleet: Array = garage.get("fleet", [])
	for i in fleet.size():
		var t: Dictionary = fleet[i]
		var c: Array = t["c"]
		rows.append([i, str(t["m"]), Color(c[0], c[1], c[2]), str(GD.truck_stats(str(t["m"]))["name"]),
			"рег. № %s · собствен · без удръжка" % t.get("p", ""), d == "own:%d" % i])
	for row in rows:
		mine_list.add_child(_mine_row(row))
	if fleet.is_empty():
		var l := UI.label(14, UI.MUTED, 600)
		l.text = "Още нямаш собствен камион. Със свой (или нает) камион взимаш курсове без удръжка от компанията."
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		mine_list.add_child(l)


func _rent_left() -> float:
	var r: Dictionary = garage.get("rent", {})
	return float(r.get("until", 0.0)) - now if not r.is_empty() else 0.0


func _mine_row(row: Array) -> Control:
	var p := PanelContainer.new()
	var active: bool = row[5]
	p.add_theme_stylebox_override("panel", UI.glass(14, Color(0.95, 0.72, 0.2, 0.12) if active else Color(1, 1, 1, 0.04),
		Color(0.95, 0.72, 0.2, 0.7) if active else Color(1, 1, 1, 0.07), 12))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	p.add_child(h)
	var ic := Control.new()
	ic.custom_minimum_size = Vector2(78, 52)
	var col: Color = row[2]
	var mid: String = row[1]
	ic.draw.connect(func(): _draw_silhouette(ic, Rect2(6, 6, 66, 40), mid, col))
	h.add_child(ic)
	var tv := VBoxContainer.new()
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.add_theme_constant_override("separation", 0)
	var n := UI.label(19, UI.TEXT, 900, true)
	n.text = row[3]
	tv.add_child(n)
	var s := UI.label(13, UI.MUTED, 600)
	s.text = row[4]
	tv.add_child(s)
	h.add_child(tv)
	var idx: int = row[0]
	if active:
		var a := UI.label(15, UI.GOOD, 900, true)
		a.text = "КАРАШ ГО"
		a.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(a)
	else:
		var b := UI.button("КАРАЙ ТОЗИ", true, Vector2(170, 44), 15)
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		b.pressed.connect(func(): drive.emit(idx))
		h.add_child(b)
	if idx >= 0:
		var price := int(float(GD.truck_stats(mid)["price"]) * 0.6)
		var sb := UI.button("ПРОДАЙ · $%s" % _money(price), false, Vector2(180, 44), 14)
		sb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		sb.pressed.connect(func(): sell.emit(idx))
		h.add_child(sb)
	return p


func _process(delta: float) -> void:
	if not visible:
		return
	idle += delta
	if not drag and idle > 1.5:
		yaw += delta * 0.35
	if shown != null:
		shown.basis = Basis(Vector3.UP, yaw) * Basis().scaled(shown.scale)


func _unhandled_input(ev: InputEvent) -> void:
	if visible and ev.is_action_pressed("ui_cancel") and Engine.get_process_frames() != opened_frame:
		get_viewport().set_input_as_handled()
		close()
