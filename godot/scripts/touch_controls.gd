extends CanvasLayer
## Бутони на екрана за таблет/телефон. Работят с няколко пръста едновременно.
## Текстурите се рисуват тук (стъклени кръгове, педали), без външни картинки.

var buttons := {}   # име -> TouchScreenButton
var labels := {}    # име -> Label
var tex_cache := {}


func _ready() -> void:
	layer = 5
	var glass := Color(0.06, 0.08, 0.11, 0.55)
	_make("left", "steer_left", "◀", _round_tex(74, glass, Color(1, 1, 1, 0.55)), 34)
	_make("right", "steer_right", "▶", _round_tex(74, glass, Color(1, 1, 1, 0.55)), 34)
	_make("gas", "accelerate", "ГАЗ", _pedal_tex(112, 190, Color(0.2, 0.75, 0.35)), 24)
	_make("brake", "brake", "СТОП", _pedal_tex(150, 120, Color(0.85, 0.25, 0.22)), 24)
	_make("hand", "handbrake", "P", _round_tex(36, glass, Color(1, 0.45, 0.4, 0.8)), 20)
	_make("camera", "camera", "КАМЕРА", _round_tex(36, glass, Color(1, 1, 1, 0.45)), 13)
	_make("lights", "lights", "ФАРОВЕ", _round_tex(36, glass, Color(1, 1, 1, 0.45)), 13)
	_make("reset", "reset_truck", "ИЗПРАВИ", _round_tex(36, glass, Color(1, 1, 1, 0.45)), 13)
	_make("chat", "chat", "ЧАТ", _round_tex(36, glass, Color(1, 1, 1, 0.45)), 14)
	_make("players", "players", "ИГРАЧИ", _round_tex(36, glass, Color(1, 1, 1, 0.45)), 13)
	_make("interact", "interact", "ТОВАР", _round_tex(58, Color(0.95, 0.66, 0.23, 0.85), Color(1, 1, 1, 0.9)), 20)
	buttons["interact"].visible = false
	labels["interact"].add_theme_color_override("font_color", Color(0.08, 0.08, 0.1))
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


## Педал: заоблен правоъгълник с релефни ленти
func _pedal_tex(w: int, h: int, tint: Color) -> ImageTexture:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var r := 18.0
	for y in h:
		for x in w:
			var qx := clampf(x + 0.5, r, w - r)
			var qy := clampf(y + 0.5, r, h - r)
			var d := Vector2(x + 0.5, y + 0.5).distance_to(Vector2(qx, qy))
			if d > r:
				continue
			var t := float(y) / h
			var col := Color(0.09, 0.1, 0.12, 0.8).lerp(Color(0.16, 0.17, 0.2, 0.8), 1.0 - t)
			var stripe := int(y - 14) % 18
			if y > 14 and y < h - 14 and x > 14 and x < w - 14 and stripe < 6:
				col = Color(tint.r, tint.g, tint.b, 0.55)
			if d > r - 3.0 or x < 3 or x > w - 4 or y < 3 or y > h - 4:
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
	lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	lbl.add_theme_constant_override("outline_size", 5)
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
	var y := 108.0
	for id in ["camera", "lights", "reset", "chat", "players"]:
		buttons[id].position = Vector2(s.x - 72 - m, y)
		y += 80.0
	buttons["interact"].position = Vector2(s.x / 2 - 58, s.y - 116 - m - 250)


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


## Оцветява надписа на бутон, който е включен (фарове)
func set_active(id: String, on: bool) -> void:
	labels[id].add_theme_color_override("font_color", Color(0.45, 0.88, 1.0) if on else Color.WHITE)
