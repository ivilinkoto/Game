extends RefCounted
## Иконки за картите (миникарта и голяма карта).
## Ако има картинки в assets/icons/ (map_fuel.png, map_service.png, map_depot.png) – ползват се те,
## иначе се рисуват векторни иконки.

static var tex := {}


static func _tex(name: String) -> Texture2D:
	if not tex.has(name):
		var path := "res://assets/icons/map_%s.png" % name
		tex[name] = load(path) if ResourceLoader.exists(path) else null
	return tex[name]


## Бензиностанция (kind "fuel") или бензиностанция с автосервиз ("service")
static func station(ci: CanvasItem, p: Vector2, kind: String, r: float) -> void:
	var t := _tex(kind)
	if t != null:
		ci.draw_texture_rect(t, Rect2(p - Vector2(r, r) * 1.25, Vector2(r, r) * 2.5), false)
		return
	ci.draw_circle(p, r + 1.5, Color(0, 0, 0, 0.55))
	ci.draw_circle(p, r, Color(0.18, 0.62, 0.42) if kind == "fuel" else Color(0.2, 0.5, 0.85))
	var s := r / 9.0
	var w := Color(1, 1, 1)
	# колонка
	var ox := -1.5 * s if kind == "fuel" else -3.2 * s
	ci.draw_rect(Rect2(p + Vector2(ox - 3.5 * s, -4.5 * s), Vector2(6 * s, 9 * s)), w)
	ci.draw_rect(Rect2(p + Vector2(ox - 2.3 * s, -3.4 * s), Vector2(3.6 * s, 2.6 * s)), Color(0.1, 0.2, 0.15))
	ci.draw_polyline(PackedVector2Array([p + Vector2(ox + 2.5 * s, -2 * s), p + Vector2(ox + 4.5 * s, -0.5 * s),
		p + Vector2(ox + 4.5 * s, 3 * s), p + Vector2(ox + 3.2 * s, 3.8 * s)]), w, maxf(1.2, 1.2 * s), true)
	if kind != "fuel":
		# гаечен ключ отдясно
		var c := p + Vector2(4.2 * s, 0)
		ci.draw_line(c + Vector2(-1.5 * s, 4 * s), c + Vector2(1.2 * s, -1.5 * s), w, maxf(1.5, 1.8 * s), true)
		ci.draw_arc(c + Vector2(1.6 * s, -2.4 * s), 2.0 * s, deg_to_rad(-200), deg_to_rad(80), 10, w, maxf(1.2, 1.4 * s), true)


## Иконка на място по вида му
static func place(ci: CanvasItem, kind: String, p: Vector2, r: float) -> void:
	match kind:
		"dorm":
			dorm(ci, p, r)
		"post":
			post(ci, p, r)
		"depot":
			depot(ci, p, r * 0.85)
		"school":
			school(ci, p, r)
		"dealer":
			dealer(ci, p, r)
		"police":
			police(ci, p, r)
		_:
			station(ci, p, kind, r)


## Поща
static func post(ci: CanvasItem, p: Vector2, r: float) -> void:
	var t := _tex("post")
	if t != null:
		ci.draw_texture_rect(t, Rect2(p - Vector2(r, r) * 1.25, Vector2(r, r) * 2.5), false)
		return
	ci.draw_circle(p, r + 1.5, Color(0, 0, 0, 0.55))
	ci.draw_circle(p, r, Color(0.97, 0.72, 0.08))


## Автошкола
static func school(ci: CanvasItem, p: Vector2, r: float) -> void:
	var t := _tex("school")
	if t != null:
		ci.draw_texture_rect(t, Rect2(p - Vector2(r, r) * 1.25, Vector2(r, r) * 2.5), false)
		return
	ci.draw_circle(p, r + 1.5, Color(0, 0, 0, 0.55))
	ci.draw_circle(p, r, Color(0.82, 0.14, 0.12))
	ci.draw_arc(p, r * 0.55, 0, TAU, 20, Color.WHITE, maxf(1.5, r * 0.15), true)


## Автосалон: тъмно кръгче със златен ръб и бял влекач отстрани
static func dealer(ci: CanvasItem, p: Vector2, r: float) -> void:
	ci.draw_circle(p, r + 1.5, Color(0, 0, 0, 0.55))
	ci.draw_circle(p, r, Color(0.95, 0.72, 0.2))
	ci.draw_circle(p, r * 0.84, Color(0.12, 0.12, 0.14))
	var s := r / 9.0
	var w := Color.WHITE
	# кабина, рама, колела
	ci.draw_rect(Rect2(p + Vector2(1.0 * s, -4.5 * s), Vector2(4.0 * s, 5.0 * s)), w)
	ci.draw_rect(Rect2(p + Vector2(1.6 * s, -3.8 * s), Vector2(2.6 * s, 1.8 * s)), Color(0.12, 0.12, 0.14))
	ci.draw_rect(Rect2(p + Vector2(-5.5 * s, -0.5 * s), Vector2(10.5 * s, 1.8 * s)), w)
	for x in [-3.6, -1.2, 3.2]:
		ci.draw_circle(p + Vector2(x * s, 2.6 * s), 1.4 * s, w)
		ci.draw_circle(p + Vector2(x * s, 2.6 * s), 0.6 * s, Color(0.12, 0.12, 0.14))


## Пътна полиция: синя значка с жълта звезда
static func police(ci: CanvasItem, p: Vector2, r: float) -> void:
	ci.draw_circle(p, r + 1.5, Color(0, 0, 0, 0.55))
	ci.draw_circle(p, r, Color(0.93, 0.94, 0.97))
	ci.draw_circle(p, r * 0.84, Color(0.05, 0.2, 0.6))
	var star := PackedVector2Array()
	for k in 10:
		var a := -PI / 2 + k * TAU / 10.0
		star.append(p + Vector2(cos(a), sin(a)) * r * (0.58 if k % 2 == 0 else 0.25))
	ci.draw_colored_polygon(star, Color(1.0, 0.82, 0.25))


## Камера за скорост (малка)
static func speed_cam(ci: CanvasItem, p: Vector2, r: float) -> void:
	ci.draw_circle(p, r + 1.0, Color(0, 0, 0, 0.5))
	ci.draw_circle(p, r, Color(0.98, 0.98, 0.98))
	ci.draw_rect(Rect2(p + Vector2(-0.55, -0.35) * r, Vector2(1.1, 0.7) * r), Color(0.1, 0.1, 0.12))
	ci.draw_circle(p + Vector2(0.15, 0) * r, r * 0.22, Color(0.95, 0.95, 0.95))


## Общежитие
static func dorm(ci: CanvasItem, p: Vector2, r: float) -> void:
	var t := _tex("dorm")
	if t != null:
		ci.draw_texture_rect(t, Rect2(p - Vector2(r, r) * 1.25, Vector2(r, r) * 2.5), false)
		return
	ci.draw_circle(p, r + 1.5, Color(0, 0, 0, 0.55))
	ci.draw_circle(p, r, Color(0.54, 0.36, 0.84))
	ci.draw_rect(Rect2(p - Vector2(r, r) * 0.45, Vector2(r, r) * 0.9), Color.WHITE)


## База (склад)
static func depot(ci: CanvasItem, p: Vector2, r: float) -> void:
	var t := _tex("depot")
	if t != null:
		ci.draw_texture_rect(t, Rect2(p - Vector2(r, r) * 1.25, Vector2(r, r) * 2.5), false)
		return
	ci.draw_rect(Rect2(p - Vector2(r, r) - Vector2(1.5, 1.5), Vector2(r, r) * 2 + Vector2(3, 3)), Color(0, 0, 0, 0.55))
	ci.draw_rect(Rect2(p - Vector2(r, r), Vector2(r, r) * 2), Color(0.3, 0.7, 1.0))
	var s := r / 9.0
	# склад: покрив и врата
	ci.draw_colored_polygon(PackedVector2Array([p + Vector2(-6 * s, -1 * s), p + Vector2(0, -6 * s), p + Vector2(6 * s, -1 * s)]), Color.WHITE)
	ci.draw_rect(Rect2(p + Vector2(-5 * s, -1 * s), Vector2(10 * s, 6 * s)), Color.WHITE)
	ci.draw_rect(Rect2(p + Vector2(-2.5 * s, 1 * s), Vector2(5 * s, 4 * s)), Color(0.15, 0.35, 0.55))
