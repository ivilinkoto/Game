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
