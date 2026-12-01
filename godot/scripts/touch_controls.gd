extends CanvasLayer
## Бутони на екрана за таблет/телефон. Работят с няколко пръста едновременно.
## Текстурите се рисуват тук (стъклени кръгове, педали), без външни картинки.

var buttons := {}   # име -> TouchScreenButton
var labels := {}    # име -> Label
var tex_cache := {}
var left_y := 396.0             # чат и играчи: под миникартата (задава се от играта)
const Icons := preload("res://scripts/icons.gd")
const UI := preload("res://scripts/ui_theme.gd")


func _ready() -> void:
	layer = 5
	var glass := Color(0.035, 0.05, 0.075, 0.62)
	_make("left", "steer_left", "", _steer_tex(74, -1), 34)
	_make("right", "steer_right", "", _steer_tex(74, 1), 34)
	_make("gas", "accelerate", "", _pedal_tex(112, 190, UI.GOOD, true), 24)
	_make("brake", "brake", "", _pedal_tex(150, 120, UI.BAD, false), 24)
	_make("hand", "handbrake", "P", _round_tex(38, glass, Color(1, 0.4, 0.35, 0.9)), 24)
	_make("camera", "camera", "", Icons.button("camera", 68), 13)
	_make("settings", "settings", "", Icons.button("gear", 60), 13)
	_make("horn", "horn", "", Icons.button("horn", 84, Color(1, 1, 1, 0.45)), 13)
	_make("blink_left", "blink_left", "", Icons.button("blink_left", 64, Color(0.45, 1.0, 0.55, 0.55)), 13)
	_make("blink_right", "blink_right", "", Icons.button("blink_right", 64, Color(0.45, 1.0, 0.55, 0.55)), 13)
	buttons["blink_left"].passby_press = false
	buttons["blink_right"].passby_press = false
	_make("chat", "chat", "", Icons.button("chat", 60), 13)
	_make("players", "players", "", Icons.button("players", 60), 13)
	_make("interact", "interact", "ТОВАР", _round_tex(62, Color(1.0, 0.62, 0.16, 0.92), Color(1.0, 0.36, 0.18, 1.0)), 21)
	buttons["interact"].visible = false
	labels["interact"].add_theme_color_override("font_color", Color(0.1, 0.06, 0.02))
	labels["interact"].add_theme_constant_override("outline_size", 0)
	get_viewport().size_changed.connect(_layout)
	_layout()


## Кръгъл стъклен бутон: полупрозрачен фон с лек градиент и светъл кант
func _round_tex(radius: int, fill: Color, ring: Color) -> ImageTexture:
	var key := "r%d%s%s" % [radius, fill, ring]
	if tex_cache.has(key):
		return tex_cache[key]
	var s := radius * 2
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var c := Vector2(radius, radius)
	for y in s:
		for x in s:
			var d := Vector2(x + 0.5, y + 0.5).distance_to(c)
			if d > radius:
				continue
			var t := float(y) / s
			var col := fill.lightened(0.18 * (1.0 - t))
			if d > radius - 3.0:
				col = ring
			elif d > radius - 5.0:
				col = col.lerp(ring, 0.35)
			col.a *= clampf(radius - d, 0.0, 1.0)          # гладък ръб
			img.set_pixel(x, y, col)
	var tex := ImageTexture.create_from_image(img)
	tex_cache[key] = tex
	return tex


## Разстояние от точка до отсечка (за рисуване на линии в картинките)
func _seg_d(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
	return p.distance_to(a + ab * t)


## Кормилен бутон: тъмно стъкло, тънък светъл кант, дебела стрелка (шеврон) наляво/надясно
func _steer_tex(radius: int, dir: int) -> ImageTexture:
	var s := radius * 2
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var c := Vector2(radius, radius)
	var k := radius * 0.26
	var tip := c + Vector2(dir * k * 0.9, 0)
	var a := c + Vector2(-dir * k * 0.6, -k * 1.25)
	var b := c + Vector2(-dir * k * 0.6, k * 1.25)
	for y in s:
		for x in s:
			var p := Vector2(x + 0.5, y + 0.5)
			var d := p.distance_to(c)
			if d > radius:
				continue
			var t := float(y) / s
			var col := Color(0.035, 0.05, 0.075, 0.62).lightened(0.14 * (1.0 - t))
			if d > radius - 3.0:
				col = Color(1, 1, 1, 0.3)
			var cd := minf(_seg_d(p, a, tip), _seg_d(p, b, tip))
			if cd < radius * 0.085:
				col = Color(1, 1, 1, 0.95).lerp(col, clampf(cd - radius * 0.085 + 1.0, 0.0, 1.0))
			col.a *= clampf(radius - d, 0.0, 1.0)
			img.set_pixel(x, y, col)
	return ImageTexture.create_from_image(img)


## Педал: тъмно стъкло с цветен кант, цветно сияние отдолу и знак (газ – шеврони нагоре, спирачка – черти)
func _pedal_tex(w: int, h: int, tint: Color, gas: bool) -> ImageTexture:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var r := 22.0
	var c := Vector2(w, h) / 2.0
	for y in h:
		for x in w:
			var p := Vector2(x + 0.5, y + 0.5)
			var qx := clampf(p.x, r, w - r)
			var qy := clampf(p.y, r, h - r)
			var d := p.distance_to(Vector2(qx, qy))
			if d > r:
				continue
			var t := float(y) / h
			var col := Color(0.035, 0.05, 0.075, 0.7).lerp(Color(tint.r, tint.g, tint.b, 0.55), pow(t, 2.2) * 0.8)
			# знак
			var sd := 1e9
			if gas:
				for i in 3:
					var yy := c.y + 24.0 - i * 26.0
					sd = minf(sd, minf(_seg_d(p, Vector2(c.x - 24, yy + 12), Vector2(c.x, yy - 8)), _seg_d(p, Vector2(c.x + 24, yy + 12), Vector2(c.x, yy - 8))))
			else:
				for i in 3:
					var yy := c.y - 20.0 + i * 20.0
					sd = minf(sd, _seg_d(p, Vector2(c.x - 34, yy), Vector2(c.x + 34, yy)))
			if sd < 5.0:
				col = Color(1, 1, 1, 0.92 if not gas else 0.92 - 0.0).lerp(col, clampf(sd - 4.0, 0.0, 1.0))
			if d > r - 3.5:
				col = Color(tint.r, tint.g, tint.b, 0.95)
			col.a *= clampf(r - d, 0.0, 1.0)
			img.set_pixel(x, y, col)
	return ImageTexture.create_from_image(img)


func _make(id: String, action: String, text: String, tex: ImageTexture, font_size: int) -> void:
	var b := TouchScreenButton.new()
	b.texture_normal = tex
	var img := tex.get_image()
	img.adjust_bcs(1.35, 1.1, 1.0)
	b.texture_pressed = ImageTexture.create_from_image(img)
	b.action = action
	b.passby_press = true
	var lbl := Label.new()
	lbl.text = text
	lbl.size = tex.get_size()
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_font_override("font", UI.font(900, true))
	lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
	lbl.add_theme_constant_override("outline_size", 4)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(lbl)
	add_child(b)
	buttons[id] = b
	labels[id] = lbl


func _layout() -> void:
	var s := get_viewport().get_visible_rect().size
	var m := 28.0
	buttons["left"].position = Vector2(m, s.y - 148 - m)
	buttons["right"].position = Vector2(m + 170, s.y - 148 - m)
	buttons["gas"].position = Vector2(s.x - 112 - m, s.y - 190 - m)
	buttons["brake"].position = Vector2(s.x - 112 - m - 170, s.y - 120 - m)
	buttons["hand"].position = Vector2(s.x - 112 - m - 100, s.y - 120 - m - 92)
	buttons["camera"].position = Vector2(s.x - 68 - 18, 18)
	buttons["settings"].position = Vector2(s.x - 68 - 18 - 74, 22)
	# клаксонът – над кормилните бутони, между тях; мигачите – от двете страни на таблото
	buttons["horn"].position = Vector2(m + 159 - 42, s.y - 148 - m - 100)
	buttons["blink_left"].position = Vector2(s.x / 2 - 190 - 80, s.y - 96)
	buttons["blink_right"].position = Vector2(s.x / 2 + 190 + 16, s.y - 96)
	buttons["chat"].position = Vector2(26, left_y)
	buttons["players"].position = Vector2(96, left_y)
	buttons["interact"].position = Vector2(s.x / 2 - 62, s.y - 124 - m - 300)


## Дали позицията е върху видим бутон (за да не върти камерата)
func is_on_button(pos: Vector2) -> bool:
	if not visible:
		return false
	for b: TouchScreenButton in buttons.values():
		if b.visible and Rect2(b.position, b.texture_normal.get_size()).grow(12).has_point(pos):
			return true
	return false


## Показва бутона с даден надпис ("" = скрит)
func set_interact(text: String) -> void:
	var b: TouchScreenButton = buttons["interact"]
	b.visible = text != ""
	if text != "":
		labels["interact"].text = text


## Чатът и играчите следват миникартата
func set_left_y(y: float) -> void:
	if absf(y - left_y) > 0.5:
		left_y = y
		_layout()
