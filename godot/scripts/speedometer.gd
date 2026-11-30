extends Control
## Скоростомер: дъга 0–120 км/ч със стрелка, цифрова скорост и индикатори.

const MAX_KMH := 120.0
const A0 := deg_to_rad(135.0)          # начален ъгъл (вляво долу)
const A1 := deg_to_rad(405.0)          # краен ъгъл (вдясно долу)

var kmh := 0.0
var shown := 0.0
var lights := false
var handbrake := false
var trailer := false
var reverse := false
var fuel := 1.0          # 0..1
var damage := 0.0        # 0..1
var cargo := -1.0        # щети по товара (0..1), -1 = без товар


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	shown = lerpf(shown, kmh, clampf(delta * 8.0, 0.0, 1.0))
	queue_redraw()


func _col(v: float) -> Color:
	if v < 0.55:
		return Color(0.45, 0.95, 0.55)
	if v < 0.8:
		return Color(0.98, 0.75, 0.25)
	return Color(1.0, 0.35, 0.3)


func _draw() -> void:
	var c := size / 2.0
	var r := minf(size.x, size.y) / 2.0 - 8.0
	# фон
	draw_circle(c, r + 6, Color(0.05, 0.07, 0.1, 0.72))
	draw_arc(c, r - 2, A0, A1, 64, Color(1, 1, 1, 0.12), 10, true)
	var f := clampf(shown / MAX_KMH, 0.0, 1.0)
	if f > 0.005:
		draw_arc(c, r - 2, A0, lerpf(A0, A1, f), 64, _col(f), 10, true)
	# деления и цифри
	var font := ThemeDB.fallback_font
	for k in range(0, 121, 10):
		var a := lerpf(A0, A1, k / MAX_KMH)
		var dir := Vector2(cos(a), sin(a))
		var big := k % 20 == 0
		draw_line(c + dir * (r - 14), c + dir * (r - (24 if big else 19)), Color(1, 1, 1, 0.75 if big else 0.4), 2.0 if big else 1.0, true)
		if big:
			var txt := str(k)
			var p := c + dir * (r - 38) - Vector2(font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x / 2.0, -5)
			draw_string(font, p, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1, 1, 1, 0.6))
	# стрелка
	var na := lerpf(A0, A1, f)
	var nd := Vector2(cos(na), sin(na))
	var side := Vector2(-nd.y, nd.x)
	draw_colored_polygon(PackedVector2Array([c + nd * (r - 16), c + side * 4.0, c - nd * 10.0, c - side * 4.0]), Color(1.0, 0.45, 0.25))
	draw_circle(c, 7, Color(0.9, 0.9, 0.92))
	# цифрова скорост
	var sp := str(int(round(shown)))
	var big_font := 38
	var w := font.get_string_size(sp, HORIZONTAL_ALIGNMENT_LEFT, -1, big_font).x
	draw_string(font, c + Vector2(-w / 2.0, 44), sp, HORIZONTAL_ALIGNMENT_LEFT, -1, big_font, Color.WHITE)
	var unit := "км/ч"
	var uw := font.get_string_size(unit, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	draw_string(font, c + Vector2(-uw / 2.0, 60), unit, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1, 1, 1, 0.6))
	# индикатори под стрелката
	var icons := [
		["R", reverse, Color(1, 1, 1)],
		["P", handbrake, Color(1, 0.35, 0.3)],
		["ФАР", lights, Color(0.4, 0.85, 1.0)],
		["РЕМ", trailer, Color(1, 0.75, 0.25)],
	]
	var x := c.x - 78.0
	for ic in icons:
		var on: bool = ic[1]
		var col: Color = ic[2] if on else Color(1, 1, 1, 0.18)
		var tw := font.get_string_size(ic[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
		draw_string(font, Vector2(x + 19 - tw / 2.0, c.y + r * 0.86), ic[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col)
		x += 39.0
	_side_gauges(c, r)


## Отстрани: гориво (вляво) и щети (вдясно) – вертикални ленти с иконки, без текст.
## Горе: състоянието на товара (хоризонтална лента с кашон). При удар/малко гориво лентата мига.
func _side_gauges(c: Vector2, r: float) -> void:
	var h := r * 1.25
	var w := 14.0
	var now := Time.get_ticks_msec() / 1000.0
	for side in [-1, 1]:
		var x: float = c.x + side * (r + 26.0) - w / 2.0
		var top := c.y - h / 2.0 - 8.0
		var v: float = fuel if side < 0 else (1.0 - damage)       # и двете: пълна лента = добре
		var col: Color
		if v > 0.5:
			col = Color(0.45, 0.9, 0.55)
		elif v > 0.2:
			col = Color(1.0, 0.75, 0.25)
		else:
			col = Color(1.0, 0.35, 0.3)
		var blink: bool = (side < 0 and v < 0.15) or (side > 0 and now < flash_until)
		if blink and fmod(now, 0.6) < 0.3:
			col = col.lightened(0.5)
		draw_rect(Rect2(x - 3, top - 3, w + 6, h + 6), Color(0.05, 0.07, 0.1, 0.72))
		draw_rect(Rect2(x, top, w, h), Color(1, 1, 1, 0.1))
		# деления на 25 %
		for k in range(1, 4):
			draw_line(Vector2(x, top + h * k / 4.0), Vector2(x + w, top + h * k / 4.0), Color(0, 0, 0, 0.5), 1.0)
		var fill := clampf(v, 0.0, 1.0) * h
		draw_rect(Rect2(x, top + h - fill, w, fill), col)
		var ic := Vector2(x + w / 2.0, top + h + 18)
		if side < 0:
			_icon_fuel(ic, Color(1, 1, 1, 0.8))
		else:
			_icon_wrench(ic, Color(1, 1, 1, 0.8))
	if cargo >= 0.0:
		var bw := r * 1.1
		var bx := c.x - bw / 2.0 + 10.0
		var by := c.y - r - 14.0
		var cv := 1.0 - cargo
		var ccol := Color(0.45, 0.9, 0.55) if cv > 0.7 else (Color(1.0, 0.75, 0.25) if cv > 0.4 else Color(1.0, 0.35, 0.3))
		if now < flash_until and fmod(now, 0.6) < 0.3:
			ccol = ccol.lightened(0.5)
		draw_rect(Rect2(bx - 26, by - 4, bw + 30, 16), Color(0.05, 0.07, 0.1, 0.72))
		draw_rect(Rect2(bx, by, bw, 8), Color(1, 1, 1, 0.1))
		draw_rect(Rect2(bx, by, bw * clampf(cv, 0.0, 1.0), 8), ccol)
		_icon_box(Vector2(bx - 13, by + 4), Color(1, 1, 1, 0.8))


var flash_until := 0.0

## Лентите мигат 1.5 секунди (при удар)
func flash() -> void:
	flash_until = Time.get_ticks_msec() / 1000.0 + 1.5


## Бензинова колонка
func _icon_fuel(p: Vector2, col: Color) -> void:
	draw_rect(Rect2(p + Vector2(-6, -7), Vector2(9, 14)), col)
	draw_rect(Rect2(p + Vector2(-4, -5), Vector2(5, 4)), Color(0.05, 0.07, 0.1))
	draw_polyline(PackedVector2Array([p + Vector2(3, -3), p + Vector2(7, -1), p + Vector2(7, 5), p + Vector2(5, 6)]), col, 2.0, true)


## Гаечен ключ
func _icon_wrench(p: Vector2, col: Color) -> void:
	draw_line(p + Vector2(-5, 6), p + Vector2(3, -2), col, 3.0, true)
	draw_arc(p + Vector2(4, -3), 4.0, deg_to_rad(-200), deg_to_rad(80), 12, col, 2.5, true)


## Кашон (товар)
func _icon_box(p: Vector2, col: Color) -> void:
	draw_rect(Rect2(p + Vector2(-7, -6), Vector2(14, 12)), col)
	draw_line(p + Vector2(-7, -2), p + Vector2(7, -2), Color(0.05, 0.07, 0.1), 1.5)
	draw_line(p + Vector2(0, -6), p + Vector2(0, -2), Color(0.05, 0.07, 0.1), 1.5)
