extends CanvasLayer
## Голямата карта (отваря се с натискане на миникартата).
## Север е горе. Местене с пръст, мащаб с два пръста / колелцето / бутоните + и −.
## Показва пътищата, градовете, базите, бензиностанциите, целта, камиона и другите играчи.

const GameData := preload("res://scripts/game_data.gd")
const MapIcons := preload("res://scripts/map_icons.gd")
const UI := preload("res://scripts/ui_theme.gd")

signal closed
signal waypoint_chosen(pos: Vector3, name: String)     # INF = изчисти

var truck: Node3D
var heading_fn: Callable
var target := Vector3.INF
var route := PackedVector2Array()
var others: Callable                     # () -> [[позиция, цвят, име]] – другите играчи онлайн

var canvas: Control
var roads := []
var center := Vector2.ZERO               # точката от света в средата на екрана
var zoom := 0.25                         # пиксела на метър
var touches := {}                        # индекс -> позиция
var pinch_d := 0.0
var follow := true                       # следва камиона, докато не преместиш картата
var opened_at := 0
var hidden := {}                         # видове места, скрити от легендата
var legend: PanelContainer
var legend_rows := {}
var press_pos := Vector2.INF
var press_t := 0
var waypoint := Vector3.INF              # избраната GPS цел (рисува се като жълта карфица)


func _ready() -> void:
	layer = 20
	visible = false
	roads = GameData.all_roads()
	canvas = Control.new()
	canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	canvas.mouse_filter = Control.MOUSE_FILTER_STOP
	canvas.draw.connect(_draw_map)
	canvas.gui_input.connect(_on_input)
	add_child(canvas)
	_button("close", Vector2(-86, 24), func(): close())
	_button("plus", Vector2(-86, 120), func(): _zoom_at(1.5, _screen_center()))
	_button("minus", Vector2(-86, 200), func(): _zoom_at(1.0 / 1.5, _screen_center()))
	_button("target", Vector2(-86, 280), func(): follow = true)
	_button("list", Vector2(-86, 360), func(): legend.visible = not legend.visible)
	_legend()
	var hint := UI.label(17, Color(1, 1, 1, 0.6), 600)
	hint.text = "Докосни място на картата – GPS маршрут до него"
	hint.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	hint.grow_horizontal = Control.GROW_DIRECTION_BOTH
	hint.position.y -= 40
	add_child(hint)
	var title := UI.label(30, UI.TEXT, 900, true)
	title.text = "КАРТА"
	title.position = Vector2(32, 22)
	add_child(title)


## Легенда (като в GTA): иконка + име за всеки вид; докосването скрива/показва вида на картата
func _legend() -> void:
	legend = PanelContainer.new()
	legend.add_theme_stylebox_override("panel", UI.glass(14, Color(0.03, 0.045, 0.07, 0.85), Color(1, 1, 1, 0.1), 14))
	legend.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	legend.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	legend.grow_vertical = Control.GROW_DIRECTION_BEGIN
	legend.offset_right = -110
	legend.offset_bottom = -24
	add_child(legend)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	legend.add_child(box)
	var t := UI.label(16, UI.ACCENT, 800, true)
	t.text = "ЛЕГЕНДА"
	box.add_child(t)
	var rows := GameData.PLACE_KINDS.duplicate()
	rows += [["players", "Други играчи"], ["waypoint", "GPS цел"], ["you", "Ти"]]
	for r in rows:
		var b := Button.new()
		b.flat = true
		b.custom_minimum_size = Vector2(250, 38)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_constant_override("separation", 10)
		row.set_anchors_preset(Control.PRESET_FULL_RECT)
		b.add_child(row)
		var ic := Control.new()
		ic.custom_minimum_size = Vector2(36, 36)
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var kind: String = r[0]
		ic.draw.connect(func(): _legend_icon(ic, kind))
		row.add_child(ic)
		var l := UI.label(18, UI.TEXT, 600)
		l.text = r[1]
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(l)
		if kind in ["you", "waypoint"]:
			b.disabled = true
		else:
			b.pressed.connect(func():
				hidden[kind] = not hidden.get(kind, false)
				row.modulate.a = 0.35 if hidden[kind] else 1.0
				Audio.sfx("click", -6.0))
		box.add_child(b)
		legend_rows[kind] = row


func _legend_icon(ic: Control, kind: String) -> void:
	var p := ic.size / 2.0
	match kind:
		"players":
			ic.draw_circle(p, 9, Color(0, 0, 0, 0.6))
			ic.draw_circle(p, 7, Color(0.3, 0.8, 1.0))
		"waypoint":
			_pin(ic, p + Vector2(0, 4), 1.0)
		"you":
			var poly := PackedVector2Array()
			for v in [Vector2(0, -13), Vector2(9, 9), Vector2(0, 4), Vector2(-9, 9)]:
				poly.append(p + v)
			ic.draw_colored_polygon(poly, Color.WHITE)
		_:
			MapIcons.place(ic, kind, p, 13.0)


## Жълта карфица на GPS целта
func _pin(ci: CanvasItem, q: Vector2, k: float) -> void:
	ci.draw_circle(q + Vector2(0, -16) * k, 11 * k, Color(0, 0, 0, 0.6))
	ci.draw_colored_polygon(PackedVector2Array([q + Vector2(-8, -12) * k, q + Vector2(8, -12) * k, q]), Color(1, 0.8, 0.15))
	ci.draw_circle(q + Vector2(0, -16) * k, 9 * k, Color(1, 0.8, 0.15))
	ci.draw_circle(q + Vector2(0, -16) * k, 3.5 * k, Color(0.25, 0.15, 0.0))


## Докосване (без плъзгане): място наблизо -> GPS до него; иначе – до точката; върху целта -> изчиства
func _tap(at: Vector2) -> void:
	if waypoint != Vector3.INF and _to_screen(Vector2(waypoint.x, waypoint.z)).distance_to(at + Vector2(0, 14)) < 26.0:
		waypoint_chosen.emit(Vector3.INF, "")
		return
	var best := {}
	var bd := 30.0
	for pl in GameData.places():
		if hidden.get(pl["kind"], false):
			continue
		var p: Vector3 = pl["pos"]
		var d := _to_screen(Vector2(p.x, p.z)).distance_to(at)
		if d < bd:
			bd = d
			best = pl
	if not best.is_empty():
		waypoint_chosen.emit(best["pos"], best["name"])
	else:
		var w := (at - canvas.size / 2.0) / zoom + center
		waypoint_chosen.emit(Vector3(w.x, 0, w.y), "Точка на картата")
	Audio.sfx("click", -4.0)


func _button(icon_kind: String, pos: Vector2, cb: Callable) -> void:
	var b := Button.new()
	var ic := UI.icon(icon_kind, 30.0, Color(1, 1, 1, 0.9))
	ic.position = Vector2(16, 16)
	b.add_child(ic)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.07, 0.1, 0.9)
	sb.set_corner_radius_all(31)
	sb.border_color = UI.ACCENT
	sb.set_border_width_all(2)
	for st in ["normal", "hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(st, sb)
	b.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	b.position = pos
	b.size = Vector2(62, 62)
	b.custom_minimum_size = Vector2(62, 62)
	b.offset_left = pos.x
	b.offset_right = pos.x + 62
	b.offset_top = pos.y
	b.offset_bottom = pos.y + 62
	b.pressed.connect(cb)
	b.pressed.connect(func(): Audio.sfx("click", -4.0))
	add_child(b)


func open() -> void:
	Audio.sfx("whoosh", -6.0)
	visible = true
	follow = true
	touches.clear()
	opened_at = Time.get_ticks_msec()
	# мащаб: да се вижда около 2.5 км по ширина
	zoom = canvas.size.x / 2500.0 if canvas.size.x > 0 else 0.4


func close() -> void:
	# същото докосване, което отваря картата, да не я затвори веднага
	if Time.get_ticks_msec() - opened_at < 300:
		return
	visible = false
	closed.emit()


func _screen_center() -> Vector2:
	return canvas.size / 2.0


func _to_screen(p: Vector2) -> Vector2:
	return (p - center) * zoom + canvas.size / 2.0


func _zoom_at(f: float, at: Vector2) -> void:
	var world_at := (at - canvas.size / 2.0) / zoom + center
	zoom = clampf(zoom * f, 0.05, 4.0)
	center = world_at - (at - canvas.size / 2.0) / zoom


func _process(_delta: float) -> void:
	if not visible:
		return
	if follow and truck != null:
		center = Vector2(truck.global_position.x, truck.global_position.z)
	canvas.queue_redraw()


func _on_input(ev: InputEvent) -> void:
	var touch_dev := DisplayServer.is_touchscreen_available()
	if ev is InputEventScreenTouch:
		if ev.pressed:
			touches[ev.index] = ev.position
			if touches.size() == 1:
				press_pos = ev.position
				press_t = Time.get_ticks_msec()
			else:
				press_pos = Vector2.INF
		else:
			touches.erase(ev.index)
			if press_pos != Vector2.INF and ev.position.distance_to(press_pos) < 14.0 and Time.get_ticks_msec() - press_t < 450:
				_tap(ev.position)
			press_pos = Vector2.INF
		pinch_d = 0.0
	elif ev is InputEventScreenDrag:
		var prev: Vector2 = touches.get(ev.index, ev.position)
		touches[ev.index] = ev.position
		if touches.size() == 1:
			center -= (ev.position - prev) / zoom
			follow = false
		elif touches.size() >= 2:
			var ks := touches.keys()
			var a: Vector2 = touches[ks[0]]
			var b: Vector2 = touches[ks[1]]
			var d := a.distance_to(b)
			if pinch_d > 0.0:
				_zoom_at(d / pinch_d, (a + b) / 2.0)
			pinch_d = d
	elif not touch_dev and ev is InputEventMouseMotion and (ev.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
		center -= ev.relative / zoom
		follow = false
	elif not touch_dev and ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		if ev.pressed:
			press_pos = ev.position
			press_t = Time.get_ticks_msec()
		elif press_pos != Vector2.INF and ev.position.distance_to(press_pos) < 6.0 and Time.get_ticks_msec() - press_t < 450:
			_tap(ev.position)
			press_pos = Vector2.INF
	elif ev is InputEventMouseButton and ev.pressed:
		if ev.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom_at(1.15, ev.position)
		elif ev.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom_at(1.0 / 1.15, ev.position)


func _draw_map() -> void:
	var c := canvas
	var sz := c.size
	var font := UI.font(800, true)
	c.draw_rect(Rect2(Vector2.ZERO, sz), Color(0.1, 0.14, 0.12, 1.0))
	# мрежа на всеки 500 м
	var step := 500.0
	var x0 := floorf((center.x - sz.x / 2.0 / zoom) / step) * step
	var z0 := floorf((center.y - sz.y / 2.0 / zoom) / step) * step
	var x := x0
	while x < center.x + sz.x / 2.0 / zoom:
		var sx := _to_screen(Vector2(x, 0)).x
		c.draw_line(Vector2(sx, 0), Vector2(sx, sz.y), Color(1, 1, 1, 0.04), 1.0)
		x += step
	var z := z0
	while z < center.y + sz.y / 2.0 / zoom:
		var sy := _to_screen(Vector2(0, z)).y
		c.draw_line(Vector2(0, sy), Vector2(sz.x, sy), Color(1, 1, 1, 0.04), 1.0)
		z += step
	# градовете – светли петна
	for city in GameData.CITIES:
		var xs: Array = city["xs"]
		var zs: Array = city["zs"]
		var a := _to_screen(Vector2(float(xs[0]) - 60.0, float(zs[0]) - 60.0))
		var b := _to_screen(Vector2(float(xs[xs.size() - 1]) + 60.0, float(zs[zs.size() - 1]) + 60.0))
		c.draw_rect(Rect2(a, b - a), Color(0.25, 0.27, 0.3, 0.6))
	# пътищата: първо тъмен кант, после цвят
	for pass_i in 2:
		for road in roads:
			var pts: PackedVector2Array = road["pts"]
			var hw: bool = road["kind"] == "highway"
			var w: float = maxf(2.0 if not hw else 4.0, float(road["w"]) * zoom)
			var col := Color(0.97, 0.76, 0.3) if hw else Color(0.8, 0.82, 0.86)
			var sp := PackedVector2Array()
			for p in pts:
				sp.append(_to_screen(p))
			if pass_i == 0:
				c.draw_polyline(sp, Color(0, 0, 0, 0.5), w + 3.0, true)
			else:
				c.draw_polyline(sp, col, w, true)
	# маршрутът до целта
	if route.size() > 1:
		var rp := PackedVector2Array()
		for q in route:
			rp.append(_to_screen(q))
		c.draw_polyline(rp, Color(0.0, 0.1, 0.2, 0.7), 10.0, true)
		c.draw_polyline(rp, Color(0.3, 0.8, 1.0), 6.0, true)
	# имената на градовете
	for city in GameData.CITIES:
		var q := _to_screen(city["center"])
		var t: String = city["name"]
		var fs := 30
		var tw := font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		c.draw_string_outline(font, q + Vector2(-tw / 2.0, -10), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 6, Color(0, 0, 0, 0.8))
		c.draw_string(font, q + Vector2(-tw / 2.0, -10), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1))
	# селата – по-малки и само при по-близък мащаб
	if zoom > 0.12:
		for v in GameData.VILLAGES:
			var vq := _to_screen(GameData.village_geo(v)[0])
			var vt: String = v["name"]
			var vw := font.get_string_size(vt, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
			c.draw_string_outline(font, vq + Vector2(-vw / 2.0, -8), vt, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, 5, Color(0, 0, 0, 0.8))
			c.draw_string(font, vq + Vector2(-vw / 2.0, -8), vt, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(0.9, 0.92, 0.85))
	# базите
	for d in (GameData.DEPOTS if not hidden.get("depot", false) else []):
		var p: Vector3 = d["pos"]
		var q := _to_screen(Vector2(p.x, p.z))
		MapIcons.depot(c, q, 11.0)
		if zoom > 0.18:
			_tag(q + Vector2(16, 6), d["name"], Color(0.7, 0.88, 1.0))
	# бензиностанциите
	for st in (GameData.STATIONS if not hidden.get("fuel", false) else []):
		var p: Vector3 = st["pos"]
		var q := _to_screen(Vector2(p.x, p.z))
		MapIcons.station(c, q, st["kind"], 13.0)
		if zoom > 0.18:
			_tag(q + Vector2(18, 6), st["name"], Color(0.6, 1.0, 0.7))
	for st in (GameData.SERVICES if not hidden.get("service", false) else []):
		var p: Vector3 = st["pos"]
		var q := _to_screen(Vector2(p.x, p.z))
		MapIcons.station(c, q, "service", 13.0)
		if zoom > 0.18:
			_tag(q + Vector2(18, 6), st["name"], Color(0.6, 1.0, 0.7))
	for po in (GameData.POSTS if not hidden.get("post", false) else []):
		var p: Vector3 = po["pos"]
		var q := _to_screen(Vector2(p.x, p.z))
		MapIcons.post(c, q, 13.0)
		if zoom > 0.18:
			_tag(q + Vector2(18, 6), po["name"], Color(1.0, 0.85, 0.4))
	if not hidden.get("police", false):
		for pi in GameData.POLICE.size():
			var pp := GameData.police_world(pi, Vector3(-12.5, 0, 0))
			var q := _to_screen(Vector2(pp.x, pp.z))
			MapIcons.police(c, q, 12.0)
			if zoom > 0.18:
				_tag(q + Vector2(17, 6), GameData.POLICE[pi]["name"], Color(0.6, 0.75, 1.0))
		if zoom > 0.12:
			for cx in GameData.SPEED_CAMS:
				var h := GameData.highway_at(float(cx))
				MapIcons.speed_cam(c, _to_screen(h[0]), 7.0)
	for dl in (GameData.DEALERS if not hidden.get("dealer", false) else []):
		var p: Vector3 = dl["pos"]
		var q := _to_screen(Vector2(p.x, p.z))
		MapIcons.dealer(c, q, 13.0)
		if zoom > 0.18:
			_tag(q + Vector2(18, 6), dl["name"], Color(1.0, 0.82, 0.45))
	if not hidden.get("school", false):
		var sp: Vector3 = GameData.SCHOOL["pos"]
		var sq := _to_screen(Vector2(sp.x, sp.z))
		MapIcons.school(c, sq, 13.0)
		if zoom > 0.18:
			_tag(sq + Vector2(18, 6), GameData.SCHOOL["name"], Color(1.0, 0.6, 0.55))
	for dm in (GameData.DORMS if not hidden.get("dorm", false) else []):
		var p: Vector3 = dm["pos"]
		var q := _to_screen(Vector2(p.x, p.z))
		MapIcons.dorm(c, q, 13.0)
		if zoom > 0.18:
			_tag(q + Vector2(18, 6), dm["name"], Color(0.82, 0.7, 1.0))
	# целта
	if target != Vector3.INF:
		var q := _to_screen(Vector2(target.x, target.z))
		c.draw_circle(q, 12, Color(0, 0, 0, 0.5))
		c.draw_circle(q, 10, Color(1, 0.75, 0.15))
		c.draw_circle(q, 4, Color(0.2, 0.12, 0.0))
	# другите играчи
	if waypoint != Vector3.INF:
		_pin(c, _to_screen(Vector2(waypoint.x, waypoint.z)), 1.3)
	if others.is_valid() and not hidden.get("players", false):
		for o in others.call():
			var q := _to_screen(Vector2(o[0].x, o[0].z))
			c.draw_circle(q, 9, Color(0, 0, 0, 0.6))
			c.draw_circle(q, 7, o[1])
			_tag(q + Vector2(12, 5), o[2], Color(1, 1, 1, 0.9))
	# камионът: стрелка по посоката на движение
	if truck != null:
		var q := _to_screen(Vector2(truck.global_position.x, truck.global_position.z))
		var f: Vector3 = heading_fn.call() if heading_fn.is_valid() else truck.global_transform.basis.z
		var ang := atan2(f.z, f.x)
		var poly := PackedVector2Array()
		for v in [Vector2(16, 0), Vector2(-11, 10), Vector2(-5, 0), Vector2(-11, -10)]:
			poly.append(q + v.rotated(ang))
		c.draw_circle(q, 20, Color(1, 1, 1, 0.15))
		c.draw_colored_polygon(poly, Color.WHITE)
		c.draw_polyline(poly + PackedVector2Array([poly[0]]), Color(0, 0, 0, 0.7), 2.0, true)
	# мащаб долу вляво
	var bar_m := 500.0 if zoom < 0.4 else 100.0
	var bl := bar_m * zoom
	var by := sz.y - 40.0
	c.draw_line(Vector2(30, by), Vector2(30 + bl, by), Color.WHITE, 3.0)
	c.draw_line(Vector2(30, by - 6), Vector2(30, by + 6), Color.WHITE, 2.0)
	c.draw_line(Vector2(30 + bl, by - 6), Vector2(30 + bl, by + 6), Color.WHITE, 2.0)
	_tag(Vector2(36 + bl, by + 6), "%d м" % int(bar_m), Color.WHITE)


func _tag(p: Vector2, text: String, col: Color) -> void:
	var font := ThemeDB.fallback_font
	canvas.draw_string_outline(font, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 19, 5, Color(0, 0, 0, 0.8))
	canvas.draw_string(font, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 19, col)
