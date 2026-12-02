extends CanvasLayer
## Документ на цял екран: шофьорска книжка или служебна карта на компания.
## Снимката е живият персонаж (SubViewport със собствен свят), картата се „обръща“ при отваряне,
## холограмата блести. show_doc(data, надпис, мой?) – data: {kind, name, look, lic_c, lic_ce, lic_c_at, lic_ce_at, company, rank}

signal show_pressed(kind: String)

const UI := preload("res://scripts/ui_theme.gd")
const GD := preload("res://scripts/game_data.gd")
const Character := preload("res://scripts/character.gd")
const W := 860.0
const H := 542.0

var data := {}
var card: Control
var holder: Control
var caption: Label
var btn_show: Button
var photo_vp: SubViewport
var photo_rect: TextureRect
var person: Node3D
var t := 0.0


func _ready() -> void:
	layer = 27
	visible = false
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.01, 0.03, 0.72)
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
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 18)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_child(box)
	caption = UI.label(22, UI.ACCENT, 800, true)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(caption)
	holder = Control.new()
	holder.custom_minimum_size = Vector2(W, H)
	box.add_child(holder)
	card = Control.new()
	card.size = Vector2(W, H)
	card.pivot_offset = Vector2(W, H) / 2.0
	card.draw.connect(_draw_card)
	holder.add_child(card)
	# снимката
	photo_vp = SubViewport.new()
	photo_vp.size = Vector2i(400, 500)
	photo_vp.own_world_3d = true
	photo_vp.msaa_3d = Viewport.MSAA_4X
	photo_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(photo_vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.86, 0.9, 0.95)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.85, 0.87, 0.9)
	env.ambient_light_energy = 0.7
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	photo_vp.add_child(we)
	var key := DirectionalLight3D.new()
	key.rotation = Vector3(deg_to_rad(-25), deg_to_rad(25), 0)
	key.light_energy = 1.3
	photo_vp.add_child(key)
	var fill := DirectionalLight3D.new()
	fill.rotation = Vector3(deg_to_rad(-10), deg_to_rad(-40), 0)
	fill.light_energy = 0.5
	photo_vp.add_child(fill)
	var cam := Camera3D.new()
	cam.name = "Cam"
	cam.fov = 12.5
	photo_vp.add_child(cam)
	photo_rect = TextureRect.new()
	photo_rect.texture = photo_vp.get_texture()
	photo_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	photo_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	photo_rect.position = Vector2(44, 150)
	photo_rect.size = Vector2(210, 262)
	photo_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(photo_rect)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(row)
	btn_show = UI.button("ПОКАЖИ НА ИГРАЧ ДО ТЕБ", true, Vector2(330, 58), 18)
	btn_show.pressed.connect(func(): show_pressed.emit(str(data.get("kind", ""))))
	row.add_child(btn_show)
	var x := UI.button("ЗАТВОРИ", false, Vector2(200, 58), 18)
	x.pressed.connect(close)
	row.add_child(x)
	Audio.hook_buttons(self)


func show_doc(p_data: Dictionary, p_caption: String, mine: bool) -> void:
	data = p_data
	caption.text = p_caption
	caption.visible = p_caption != ""
	btn_show.visible = mine
	_photo()
	visible = true
	card.queue_redraw()
	# „обръщане“ на картата
	card.scale = Vector2(0.02, 0.92)
	card.rotation = -0.06
	card.modulate.a = 0.6
	var tw := create_tween().set_parallel().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(card, "scale", Vector2.ONE, 0.45)
	tw.tween_property(card, "rotation", 0.0, 0.45)
	tw.tween_property(card, "modulate:a", 1.0, 0.2)
	Audio.sfx("tab", -4.0)


func close() -> void:
	visible = false
	photo_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED


func is_open() -> bool:
	return visible


func _photo() -> void:
	if person != null:
		person.queue_free()
	person = Character.new()
	photo_vp.add_child(person)
	var look: Dictionary = Character.sanitize(data.get("look", {}))
	look.erase("uniform")
	person.apply(look)
	person.play("idle")
	var h: float = float(look.get("height", 1.0)) * (1.0 if look["g"] == "male" else 0.94)
	var cam: Camera3D = photo_vp.get_node("Cam")
	cam.position = Vector3(0, 1.6 * h, 2.3)
	cam.look_at(Vector3(0, 1.53 * h, 0))
	photo_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS


func _process(delta: float) -> void:
	if not visible:
		return
	t += delta
	card.queue_redraw()
	if Input.is_action_just_pressed("ui_cancel"):
		close()


# ---------------------------------------------------------------- рисуването на картата

static func number_of(name: String) -> String:
	return "CS%07d" % (absi(name.hash()) % 10000000)


static func date_of(ts: float) -> String:
	if ts <= 0.0:
		ts = Time.get_unix_time_from_system()
	var d := Time.get_date_dict_from_unix_time(int(ts))
	return "%02d.%02d.%d" % [d["day"], d["month"], d["year"]]


func _draw_card() -> void:
	var lic: bool = data.get("kind", "license") == "license"
	var ci := GD.company_index(str(data.get("company", "")))
	var comp: Dictionary = GD.COMPANIES[ci] if ci >= 0 else {}
	var c0 := Color(0.99, 0.86, 0.9) if lic else (comp.get("color", UI.ACCENT) as Color).lightened(0.55)
	var c1 := Color(0.8, 0.89, 0.99) if lic else (comp.get("color", UI.ACCENT) as Color).lightened(0.2)
	var ink := Color(0.1, 0.2, 0.48) if lic else (comp.get("color", UI.ACCENT) as Color).darkened(0.55)
	var r := Rect2(Vector2.ZERO, Vector2(W, H))
	# сянка
	var sh := StyleBoxFlat.new()
	sh.bg_color = Color(0, 0, 0, 0)
	sh.shadow_color = Color(0, 0, 0, 0.55)
	sh.shadow_size = 36
	sh.shadow_offset = Vector2(0, 14)
	sh.set_corner_radius_all(34)
	card.draw_style_box(sh, r)
	var pts := _rr(r, 34.0)
	var cols := PackedColorArray()
	for p in pts:
		cols.append(c0.lerp(c1, clampf(p.x / W * 0.75 + p.y / H * 0.25, 0.0, 1.0)))
	card.draw_polygon(pts, cols)
	# гилош – фините защитни вълни
	for k in 26:
		var line := PackedVector2Array()
		var y0 := 40.0 + k * 19.0
		for i in 87:
			var x := i * 10.0
			line.append(Vector2(x, y0 + sin(x * 0.018 + k * 0.7) * 14.0 + sin(x * 0.051 + k) * 5.0))
		var clip := Geometry2D.clip_polyline_with_polygon(line, pts)
		for seg in clip:
			card.draw_polyline(seg, Color(ink, 0.07), 1.4, true)
	for k in 8:
		card.draw_arc(Vector2(W * 0.68, H * 0.58), 60.0 + k * 22.0, 0, TAU, 72, Color(ink, 0.04), 1.2, true)
	var fb := UI.font(900, true)
	var fm := UI.font(700)
	var fr := UI.font(500)
	# емблемата
	var em := Vector2(78, 72)
	card.draw_circle(em, 40, ink)
	card.draw_circle(em, 34, Color(1, 1, 1, 0.12))
	for k in 12:
		var a := k * TAU / 12.0
		card.draw_circle(em + Vector2(cos(a), sin(a)) * 30.0, 3.0, UI.ACCENT)
	_text(card, fb, "CS", em + Vector2(0, 10), 28, Color.WHITE, true)
	# заглавието
	if lic:
		_text(card, fb, "ШОФЬОРСКА КНИЖКА", Vector2(140, 66), 40, ink)
		_text(card, fm, "CARGO STATE  ·  СВИДЕТЕЛСТВО ЗА УПРАВЛЕНИЕ НА ТОВАРЕН АВТОМОБИЛ", Vector2(142, 96), 15, Color(ink, 0.7))
	else:
		_text(card, fb, "СЛУЖЕБНА КАРТА", Vector2(140, 66), 40, ink)
		_text(card, fm, str(comp.get("name", "")).to_upper() + "  ·  " + str(comp.get("city", "")).to_upper(), Vector2(142, 96), 16, Color(ink, 0.75))
	card.draw_rect(Rect2(Vector2(140, 110), Vector2(W - 190, 3)), Color(ink, 0.5))
	# рамка на снимката
	var ph := Rect2(Vector2(40, 146), Vector2(218, 270))
	card.draw_rect(ph.grow(2), Color(ink, 0.35), false, 2.0)
	# подпис под снимката
	var sig := PackedVector2Array()
	var seed_ := absi(str(data.get("name", "")).hash())
	for i in 40:
		var x := 52.0 + i * 4.8
		sig.append(Vector2(x, 462.0 + sin(i * 0.55 + seed_ % 7) * 9.0 * (1.0 - i / 50.0) + cos(i * 1.3 + seed_ % 5) * 4.0))
	card.draw_polyline(sig, Color(0.05, 0.1, 0.35, 0.85), 2.2, true)
	_text(card, fr, "7. подпис", Vector2(52, 500), 13, Color(ink, 0.6))
	# полетата
	var nm := str(data.get("name", "")).to_upper()
	var x0 := 296.0
	var y := 152.0
	var fields := []
	if lic:
		var first := float(data.get("lic_c_at", 0.0))
		fields = [["1.", "ИМЕ", nm], ["2.", "СТАТУТ", str(data.get("rank", "")) if str(data.get("rank", "")) != "" else "Шофьор"],
			["4a.", "ИЗДАДЕНА", date_of(first)], ["4b.", "ВАЛИДНА ДО", date_of(first + 10 * 365.25 * 86400.0)],
			["4c.", "ИЗДАДЕНА ОТ", "Автошкола Пловдив"], ["5.", "НОМЕР", number_of(str(data.get("name", "")))]]
	else:
		fields = [["1.", "ИМЕ", nm], ["2.", "ДЛЪЖНОСТ", "Шофьор на камион"], ["3.", "БАЗА", "Склад " + str(comp.get("city", ""))],
			["4.", "КОМПАНИЯ", str(comp.get("name", ""))], ["5.", "НОМЕР", number_of(str(data.get("name", "")) + str(comp.get("id", "")))]]
	for f in fields:
		_text(card, fm, f[0], Vector2(x0, y), 15, Color(ink, 0.55))
		_text(card, fm, f[1], Vector2(x0 + 36, y), 14, Color(ink, 0.6))
		_text(card, fb, f[2], Vector2(x0 + 36, y + 25), 24 if f[1] == "ИМЕ" else 20, Color(0.06, 0.08, 0.14))
		y += 45.0 if f[1] != "ИМЕ" else 54.0
	# категориите
	if lic:
		_text(card, fm, "9.  КАТЕГОРИИ", Vector2(x0, 466), 15, Color(ink, 0.6))
		var cats := [["C", bool(data.get("lic_c", false)), false], ["CE", bool(data.get("lic_ce", false)), true]]
		for k in cats.size():
			var cr := Rect2(Vector2(x0 + 150 + k * 170, 432), Vector2(156, 68))
			var on: bool = cats[k][1]
			var bs := StyleBoxFlat.new()
			bs.set_corner_radius_all(12)
			bs.bg_color = Color(0.82, 0.14, 0.12) if on else Color(ink, 0.08)
			bs.border_color = Color(0.6, 0.06, 0.05) if on else Color(ink, 0.2)
			bs.set_border_width_all(2)
			card.draw_style_box(bs, cr)
			_truck(card, cr.position + Vector2(14, 20), 1.0, Color.WHITE if on else Color(ink, 0.3), cats[k][2])
			_text(card, fb, cats[k][0], cr.position + Vector2(cr.size.x - 32, 46), 28, Color.WHITE if on else Color(ink, 0.3), true)
	else:
		var col: Color = comp.get("color", UI.ACCENT)
		card.draw_rect(Rect2(Vector2(x0, 440), Vector2(W - x0 - 150, 54)), col)
		_text(card, fb, str(comp.get("name", "")).to_upper(), Vector2(x0 + 18, 476), 24, Color.WHITE)
	# холограмата (блести)
	var hc := Vector2(W - 84, 186)
	for k in 9:
		var hue := fmod(t * 0.12 + k * 0.09, 1.0)
		card.draw_arc(hc, 50.0 - k * 5.0, 0, TAU, 48, Color.from_hsv(hue, 0.45, 1.0, 0.55), 5.0, true)
	_text(card, fb, "CS", hc + Vector2(0, 9), 24, Color(1, 1, 1, 0.85), true)
	# преливащ отблясък през цялата карта
	var sx := fmod(t * 0.28, 1.8) - 0.4
	var a := Vector2(W * sx, 0)
	var band := PackedVector2Array([a, a + Vector2(120, 0), a + Vector2(120 - H * 0.45, H), a + Vector2(-H * 0.45, H)])
	for pc in Geometry2D.intersect_polygons(band, pts):
		card.draw_colored_polygon(pc, Color(1, 1, 1, 0.14))


func _text(c: CanvasItem, f: Font, s: String, pos: Vector2, size: int, col: Color, centered := false) -> void:
	if centered:
		pos.x -= f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x / 2.0
	c.draw_string(f, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


## Малък камион (с ремарке за CE) за категориите
func _truck(c: CanvasItem, o: Vector2, s: float, col: Color, trailer: bool) -> void:
	var x := o.x
	if trailer:
		c.draw_rect(Rect2(Vector2(x, o.y), Vector2(48, 22) * s), col)
		c.draw_circle(Vector2(x + 10, o.y + 26), 5, col)
		c.draw_circle(Vector2(x + 38, o.y + 26), 5, col)
		x += 52
	c.draw_rect(Rect2(Vector2(x, o.y + 4), Vector2(18, 18) * s), col)
	c.draw_colored_polygon(PackedVector2Array([Vector2(x + 18, o.y + 4), Vector2(x + 30, o.y + 4), Vector2(x + 34, o.y + 12), Vector2(x + 34, o.y + 22), Vector2(x + 18, o.y + 22)]), col)
	c.draw_circle(Vector2(x + 8, o.y + 26), 5, col)
	c.draw_circle(Vector2(x + 28, o.y + 26), 5, col)


static func _rr(r: Rect2, rad: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var cs := [[r.position + Vector2(rad, rad), PI], [Vector2(r.end.x - rad, r.position.y + rad), PI * 1.5],
		[r.end - Vector2(rad, rad), 0.0], [Vector2(r.position.x + rad, r.end.y - rad), PI * 0.5]]
	for cc in cs:
		for k in 9:
			var a: float = cc[1] + k * (PI / 2.0) / 8.0
			pts.append((cc[0] as Vector2) + Vector2(cos(a), sin(a)) * rad)
	return pts
