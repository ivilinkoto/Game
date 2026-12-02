extends RefCounted
## Иконки за бутоните, нарисувани в кода (без външни картинки).
## Рисува се в 3 пъти по-голямо изображение и после се намалява – така ръбовете са гладки.

const SS := 3


static func _new(size: int) -> Image:
	return Image.create(size * SS, size * SS, false, Image.FORMAT_RGBA8)


static func _finish(img: Image, size: int) -> ImageTexture:
	img.resize(size, size, Image.INTERPOLATE_LANCZOS)
	return ImageTexture.create_from_image(img)


static func _circle(img: Image, c: Vector2, r: float, col: Color) -> void:
	c *= SS
	r *= SS
	for y in range(maxi(0, int(c.y - r)), mini(img.get_height(), int(c.y + r) + 1)):
		for x in range(maxi(0, int(c.x - r)), mini(img.get_width(), int(c.x + r) + 1)):
			if Vector2(x + 0.5, y + 0.5).distance_to(c) <= r:
				img.set_pixel(x, y, col)


static func _rect(img: Image, r: Rect2, col: Color, radius := 0.0) -> void:
	r = Rect2(r.position * SS, r.size * SS)
	radius *= SS
	for y in range(maxi(0, int(r.position.y)), mini(img.get_height(), int(r.end.y))):
		for x in range(maxi(0, int(r.position.x)), mini(img.get_width(), int(r.end.x))):
			var p := Vector2(x + 0.5, y + 0.5)
			var q := Vector2(clampf(p.x, r.position.x + radius, r.end.x - radius), clampf(p.y, r.position.y + radius, r.end.y - radius))
			if p.distance_to(q) <= radius + 0.01:
				img.set_pixel(x, y, col)


static func _poly(img: Image, pts: PackedVector2Array, col: Color) -> void:
	var scaled := PackedVector2Array()
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for p in pts:
		var q := p * SS
		scaled.append(q)
		lo = Vector2(minf(lo.x, q.x), minf(lo.y, q.y))
		hi = Vector2(maxf(hi.x, q.x), maxf(hi.y, q.y))
	for y in range(maxi(0, int(lo.y)), mini(img.get_height(), int(hi.y) + 1)):
		for x in range(maxi(0, int(lo.x)), mini(img.get_width(), int(hi.x) + 1)):
			if Geometry2D.is_point_in_polygon(Vector2(x + 0.5, y + 0.5), scaled):
				img.set_pixel(x, y, col)


## Стъклен кръг с кант (фон на бутона) + иконка отгоре
static func button(kind: String, size := 72, ring := Color(1, 1, 1, 0.5)) -> ImageTexture:
	var img := _new(size)
	var c := Vector2(size, size) / 2.0
	_circle(img, c, size / 2.0, ring)
	_circle(img, c, size / 2.0 - 2.5, Color(0.06, 0.08, 0.11, 0.72))
	var w := Color(1, 1, 1, 0.95)
	var s := size / 72.0
	var o := c - Vector2(36, 36) * s
	var P := func(x: float, y: float) -> Vector2: return o + Vector2(x, y) * s
	match kind:
		"camera":
			_rect(img, Rect2(P.call(18, 26), Vector2(36, 24) * s), w, 4 * s)
			_rect(img, Rect2(P.call(28, 21), Vector2(14, 7) * s), w, 2 * s)
			_circle(img, P.call(36, 38), 8.5 * s, Color(0.06, 0.08, 0.11, 1))
			_circle(img, P.call(36, 38), 5.5 * s, w)
			_circle(img, P.call(48, 31), 1.8 * s, Color(0.06, 0.08, 0.11, 1))
		"chat":
			_rect(img, Rect2(P.call(17, 21), Vector2(38, 25) * s), w, 7 * s)
			_poly(img, PackedVector2Array([P.call(24, 44), P.call(34, 44), P.call(22, 54)]), w)
			for dx in [27, 36, 45]:
				_circle(img, P.call(dx, 33.5), 2.8 * s, Color(0.06, 0.08, 0.11, 1))
		"players":
			_circle(img, P.call(29, 28), 6.5 * s, w)
			_rect(img, Rect2(P.call(18, 37), Vector2(22, 15) * s), w, 7 * s)
			_circle(img, P.call(45, 30), 5.5 * s, Color(1, 1, 1, 0.75))
			_rect(img, Rect2(P.call(38, 38), Vector2(17, 13) * s), Color(1, 1, 1, 0.75), 6 * s)
		"lights":
			# фар: форма на „D“ с плоска страна вдясно и три лъча
			var pts := PackedVector2Array()
			for k in 21:
				var t := -PI / 2.0 + PI * k / 20.0
				pts.append(P.call(36.0 - 13.0 * cos(t), 36.0 + 12.0 * sin(t)))
			_poly(img, pts, w)
			for k in 3:
				_rect(img, Rect2(P.call(41, 26 + k * 8), Vector2(14, 3.2) * s), w, 1.5 * s)
		"horn":
			# двоен въздушен клаксон: две тръби, които се разширяват като фунии
			for k in 2:
				var y := 28.0 + k * 16.0
				var l := 14.0 + k * 6.0          # долната тръба е по-къса
				_rect(img, Rect2(P.call(l, y - 2.6), Vector2(40 - l, 5.2) * s), w, 2.0 * s)
				_poly(img, PackedVector2Array([P.call(38, y - 2.6), P.call(56, y - 8.5), P.call(56, y + 8.5), P.call(38, y + 2.6)]), w)
			_rect(img, Rect2(P.call(22, 30), Vector2(4, 16) * s), w, 1.5 * s)
		"blink_left", "blink_right":
			var g := Color(0.45, 1.0, 0.55, 0.95)
			var sx := -1.0 if kind == "blink_left" else 1.0
			var X := func(x: float) -> float: return 36.0 + (x - 36.0) * sx
			_poly(img, PackedVector2Array([P.call(X.call(50), 36), P.call(X.call(34), 20), P.call(X.call(34), 29), P.call(X.call(20), 29),
				P.call(X.call(20), 43), P.call(X.call(34), 43), P.call(X.call(34), 52)]), g)
		"bag":
			# раница: дръжка, тяло, преден джоб с капак и катарама
			var dk := Color(0.06, 0.08, 0.11, 1)
			_rect(img, Rect2(P.call(28, 14), Vector2(16, 12) * s), w, 6 * s)
			_rect(img, Rect2(P.call(31.5, 17.5), Vector2(9, 8) * s), dk, 3 * s)
			_rect(img, Rect2(P.call(19, 22), Vector2(34, 34) * s), w, 9 * s)
			_rect(img, Rect2(P.call(24, 37), Vector2(24, 15) * s), dk, 4 * s)
			_rect(img, Rect2(P.call(26, 39), Vector2(20, 11) * s), Color(1.0, 0.62, 0.16, 1), 3 * s)
			_rect(img, Rect2(P.call(23, 33), Vector2(26, 5) * s), dk, 2 * s)
			_rect(img, Rect2(P.call(33.5, 35), Vector2(5, 6) * s), w, 1.5 * s)
		"gear":
			for k in 8:
				var a := TAU * k / 8.0
				var c0: Vector2 = P.call(36, 36)
				var d := Vector2(cos(a), sin(a))
				var e := Vector2(-d.y, d.x)
				_poly(img, PackedVector2Array([c0 + (d * 12 - e * 4.5) * s, c0 + (d * 21 - e * 3.5) * s, c0 + (d * 21 + e * 3.5) * s, c0 + (d * 12 + e * 4.5) * s]), w)
			_circle(img, P.call(36, 36), 15.0 * s, w)
			_circle(img, P.call(36, 36), 6.5 * s, Color(0.06, 0.08, 0.11, 1))
		"hazard":
			var red := Color(1.0, 0.35, 0.3, 0.95)
			_poly(img, PackedVector2Array([P.call(36, 16), P.call(57, 53), P.call(15, 53)]), red)
			_poly(img, PackedVector2Array([P.call(36, 27), P.call(47, 47), P.call(25, 47)]), Color(0.06, 0.08, 0.11, 1))
			_poly(img, PackedVector2Array([P.call(36, 32), P.call(43, 44), P.call(29, 44)]), red)
	return _finish(img, size)
