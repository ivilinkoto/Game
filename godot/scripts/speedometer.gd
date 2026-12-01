extends Control
## Табло (полукръг в долния край): сегментирана дъга на скоростта, голяма цифрова скорост, а около нея –
## гориво (вляво), здраве на камиона (вдясно) и товарът (горе). Долу – светлинни индикатори.
## Без текст: всичко е с цветове и иконки.

const UI := preload("res://scripts/ui_theme.gd")
const MAX_KMH := 120.0
const A0 := deg_to_rad(135.0)          # начален ъгъл (вляво долу)
const A1 := deg_to_rad(405.0)          # краен ъгъл (вдясно долу)
const SEGMENTS := 30

var kmh := 0.0
var shown := 0.0
var lights := false
var handbrake := false
var trailer := false
var reverse := false
var fuel := 1.0          # 0..1
var damage := 0.0        # 0..1
var cargo := -1.0        # щети по товара (0..1), -1 = без товар
var flash_until := 0.0
var sig_left := false
var sig_right := false
var sig_hazard := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	shown = lerpf(shown, kmh, clampf(delta * 8.0, 0.0, 1.0))
	queue_redraw()


## Лентите мигат 1.5 секунди (при удар)
func flash() -> void:
	flash_until = Time.get_ticks_msec() / 1000.0 + 1.5


func _speed_col(f: float) -> Color:
	if f < 0.6:
		return Color(0.35, 0.9, 1.0).lerp(UI.TEAL, f / 0.6)
	if f < 0.82:
		return UI.WARN
	return UI.BAD


func _draw() -> void:
	# полукръг, „седнал“ на долния край на екрана
	var c := Vector2(size.x / 2.0, size.y - 2.0)
	var r := minf(size.x * 0.5 - 34.0, size.y - 34.0)
	var now := Time.get_ticks_msec() / 1000.0
	# фон: тъмен полудиск с мек ореол
	for k in 5:
		_half_disc(c, r + 26.0 - k * 4.0, Color(0, 0, 0, 0.06))
	_half_disc(c, r + 6.0, Color(0.03, 0.045, 0.07, 0.88))
	draw_arc(c, r + 6.0, PI, TAU, 48, Color(1, 1, 1, 0.08), 2.0, true)
	# сегменти на скоростта
	var f := clampf(shown / MAX_KMH, 0.0, 1.0)
	var lit := int(round(f * SEGMENTS))
	var gap := 0.012
	var rs := r - 8.0
	for i in SEGMENTS:
		var a0 := lerpf(PI, TAU, float(i) / SEGMENTS) + gap
		var a1 := lerpf(PI, TAU, float(i + 1) / SEGMENTS) - gap
		var on := i < lit
		var col := _speed_col(float(i) / SEGMENTS) if on else Color(1, 1, 1, 0.08)
		draw_arc(c, rs, a0, a1, 4, col, 10.0, true)
		if on and i == lit - 1:
			draw_arc(c, rs, a0, a1, 4, Color(col.r, col.g, col.b, 0.35), 18.0, true)
	# цифри през 40
	var font := UI.font(700, true)
	for k in range(0, 121, 40):
		var a := lerpf(PI, TAU, k / MAX_KMH)
		var d := Vector2(cos(a), sin(a))
		var txt := str(k)
		var ts := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13)
		draw_string(font, c + d * (rs - 24.0) - Vector2(ts.x / 2.0, -4.0) + Vector2(0, -4.0 if k == 0 or k == 120 else 0.0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1, 1, 1, 0.42))
	# цифрова скорост
	var sp := str(int(round(shown)))
	var big := UI.font(900, true)
	var bw := big.get_string_size(sp, HORIZONTAL_ALIGNMENT_LEFT, -1, 50).x
	draw_string(big, c + Vector2(-bw / 2.0 - 2.0, -22.0), sp, HORIZONTAL_ALIGNMENT_LEFT, -1, 50, Color.WHITE)
	var unit := "км/ч"
	var uf := UI.font(600)
	var uw := uf.get_string_size(unit, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	draw_string(uf, c + Vector2(-uw / 2.0, -6.0), unit, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, UI.MUTED)
	# мигачи – от двете страни на скоростта
	var blink_on := fmod(Time.get_unix_time_from_system(), 0.72) < 0.36
	for side in [-1, 1]:
		var active: bool = (sig_left if side < 0 else sig_right) or sig_hazard
		var col: Color = Color(0.35, 1.0, 0.45) if active and blink_on else Color(1, 1, 1, 0.1)
		var ax: float = c.x + side * r * 0.5
		var ay := c.y - 26.0
		var pts := PackedVector2Array()
		for p in [Vector2(12, 0), Vector2(0, -10), Vector2(0, -4.5), Vector2(-10, -4.5), Vector2(-10, 4.5), Vector2(0, 4.5), Vector2(0, 10)]:
			pts.append(Vector2(ax + p.x * side, ay + p.y))
		if active and blink_on:
			draw_circle(Vector2(ax, ay), 14.0, Color(0.35, 1.0, 0.45, 0.18))
		draw_colored_polygon(pts, col)
	# индикатори – ред над скоростта
	var iy := c.y - r * 0.6
	_ind_reverse(Vector2(c.x - 48.0, iy), reverse)
	_ind_brake(Vector2(c.x - 16.0, iy), handbrake)
	_ind_lights(Vector2(c.x + 16.0, iy), lights)
	_ind_trailer(Vector2(c.x + 48.0, iy), trailer)
	# гориво (вляво) и здраве (вдясно) – външни дъги от долния край нагоре
	var ro := r + 16.0
	_gauge(c, ro, deg_to_rad(180.0), deg_to_rad(238.0), fuel, false, fuel < 0.15, now)
	_gauge(c, ro, deg_to_rad(360.0), deg_to_rad(302.0), 1.0 - damage, true, now < flash_until, now)
	_icon_fuel(c + Vector2(-ro - 4.0, -14.0), Color(1, 1, 1, 0.75))
	_icon_wrench(c + Vector2(ro + 4.0, -14.0), Color(1, 1, 1, 0.75))
	# товарът – горе
	if cargo >= 0.0:
		var cv := 1.0 - cargo
		var a_mid := deg_to_rad(270.0)
		var half := deg_to_rad(20.0)
		draw_arc(c, ro, a_mid - half, a_mid + half, 24, Color(1, 1, 1, 0.1), 6.0, true)
		var col := UI.level_color(cv * 0.9 + 0.05)
		if now < flash_until and fmod(now, 0.5) < 0.25:
			col = col.lightened(0.5)
		draw_arc(c, ro, a_mid - half, a_mid - half + 2.0 * half * clampf(cv, 0.0, 1.0), 24, col, 6.0, true)
		_icon_box(c + Vector2(0, -ro - 15.0), Color(1, 1, 1, 0.75))


func _half_disc(c: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 41:
		var a := lerpf(PI, TAU, i / 40.0)
		pts.append(c + Vector2(cos(a), sin(a)) * r)
	draw_colored_polygon(pts, col)


## Външна дъга: от a_from (долу) към a_to (горе); mirror – обратна посока
func _gauge(c: Vector2, ro: float, a_from: float, a_to: float, v: float, _mirror: bool, blink: bool, now: float) -> void:
	draw_arc(c, ro, minf(a_from, a_to), maxf(a_from, a_to), 32, Color(1, 1, 1, 0.1), 6.0, true)
	var col := UI.level_color(v)
	if blink and fmod(now, 0.5) < 0.25:
		col = col.lightened(0.55)
	var end := lerpf(a_from, a_to, clampf(v, 0.0, 1.0))
	if absf(end - a_from) > 0.01:
		draw_arc(c, ro, minf(a_from, end), maxf(a_from, end), 32, col, 6.0, true)
		draw_arc(c, ro, minf(a_from, end), maxf(a_from, end), 32, Color(col.r, col.g, col.b, 0.22), 12.0, true)


# ---- индикатори (светят, когато са включени)

func _lamp(p: Vector2, on: bool, col: Color) -> Color:
	if on:
		draw_circle(p, 15.0, Color(col.r, col.g, col.b, 0.18))
	return col if on else Color(1, 1, 1, 0.16)


func _ind_brake(p: Vector2, on: bool) -> void:
	var col := _lamp(p, on, UI.BAD)
	draw_arc(p, 10.0, 0, TAU, 20, col, 2.0, true)
	draw_arc(p, 13.0, deg_to_rad(130), deg_to_rad(230), 8, col, 2.0, true)
	draw_arc(p, 13.0, deg_to_rad(-50), deg_to_rad(50), 8, col, 2.0, true)
	var f := UI.font(900)
	draw_string(f, p + Vector2(-4.5, 5.5), "P", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, col)


func _ind_lights(p: Vector2, on: bool) -> void:
	var col := _lamp(p, on, Color(0.4, 0.75, 1.0))
	draw_arc(p + Vector2(-2, 0), 7.0, deg_to_rad(90), deg_to_rad(270), 10, col, 2.5, true)
	draw_line(p + Vector2(-2, -7), p + Vector2(-2, 7), col, 2.5)
	for k in 3:
		var y := -5.0 + k * 5.0
		draw_line(p + Vector2(2, y), p + Vector2(10, y + 1.5), col, 2.0, true)


func _ind_trailer(p: Vector2, on: bool) -> void:
	var col := _lamp(p, on, UI.ACCENT)
	draw_rect(Rect2(p + Vector2(-11, -7), Vector2(16, 10)), col)
	draw_line(p + Vector2(5, 0), p + Vector2(11, 0), col, 2.0)
	draw_circle(p + Vector2(-7, 6), 2.6, col)
	draw_circle(p + Vector2(-1, 6), 2.6, col)


func _ind_reverse(p: Vector2, on: bool) -> void:
	var col := _lamp(p, on, Color.WHITE)
	var f := UI.font(900)
	draw_string(f, p + Vector2(-5, 6), "R", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, col)


# ---- иконки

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
