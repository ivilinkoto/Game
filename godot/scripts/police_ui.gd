extends CanvasLayer
## Пътна полиция – интерфейс:
##   alert(заглавие, подзаглавие)  – мигаща синьо-червена лента горе („Отбий вдясно…“)
##   open_check(пункт, редове, глоба) – проверката на документите (камионът стои)
##   ticket(заглавие, текст, глоба)  – фиш отстрани (камера, неспиране) – не спира играта

signal closed

const UI := preload("res://scripts/ui_theme.gd")
const GD := preload("res://scripts/game_data.gd")

const INTRO := [
	"Добър ден! Пътна полиция, рутинна проверка. Документите, моля.",
	"Добър ден, колега. Книжката и документите на камиона, ако обичате.",
	"Здравейте! Проверка на документите. Изключете двигателя, моля.",
]
const OUTRO_OK := ["Всичко е наред. Приятен път и карайте внимателно!", "Благодаря. Свободен сте, лек път!"]
const OUTRO_BAD := ["Ще трябва да ви съставя акт. Глобата е удържана.", "Съжалявам, но има нарушения. Ето ви фиша."]

var bar: PanelContainer
var bar_title: Label
var bar_sub: Label
var bar_style: StyleBoxFlat
var bar_t := -1.0

var panel: PanelContainer
var dim: ColorRect
var cp_l: Label
var said_l: Label
var rows_box: VBoxContainer
var total_l: Label
var outro_l: Label
var ok_btn: Button
var _rows := []
var _reveal := 0.0
var _shown := 0
var _total := 0

var slip: PanelContainer
var slip_title: Label
var slip_text: Label
var slip_sum: Label
var slip_t := 0.0
var _t := 0.0


func _ready() -> void:
	layer = 23
	_make_bar()
	_make_dialog()
	_make_slip()


# ---------------------------------------------------------------- лентата горе

func _make_bar() -> void:
	bar = PanelContainer.new()
	bar_style = UI.glass(16, Color(0.02, 0.04, 0.1, 0.9), Color(0.2, 0.4, 1.0), 14)
	bar_style.set_border_width_all(3)
	bar.add_theme_stylebox_override("panel", bar_style)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 16)
	bar.add_child(h)
	var icon := _Badge.new()
	icon.custom_minimum_size = Vector2(54, 54)
	h.add_child(icon)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	h.add_child(v)
	bar_title = UI.label(28, UI.TEXT, 900, true)
	v.add_child(bar_title)
	bar_sub = UI.label(19, Color(0.8, 0.86, 1.0), 600)
	v.add_child(bar_sub)
	bar.visible = false
	add_child(bar)


func alert(title: String, sub: String, secs := 0.0) -> void:
	bar_title.text = title
	bar_sub.text = sub
	bar.visible = true
	bar.reset_size()
	bar.position = Vector2((_vs().x - bar.size.x) / 2.0, 96)
	bar_t = secs if secs > 0.0 else -1.0


func hide_alert() -> void:
	bar.visible = false


# ---------------------------------------------------------------- проверката

func _make_dialog() -> void:
	dim = ColorRect.new()
	dim.color = Color(0, 0.01, 0.03, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.visible = false
	add_child(dim)
	panel = PanelContainer.new()
	var st := UI.glass(22, Color(0.03, 0.045, 0.08, 0.96), Color(0.25, 0.45, 1.0, 0.7), 26)
	st.set_border_width_all(2)
	st.border_width_top = 6
	panel.add_theme_stylebox_override("panel", st)
	panel.custom_minimum_size = Vector2(760, 0)
	panel.visible = false
	add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	panel.add_child(v)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 18)
	v.add_child(head)
	var badge := _Badge.new()
	badge.custom_minimum_size = Vector2(78, 78)
	head.add_child(badge)
	var hv := VBoxContainer.new()
	hv.add_theme_constant_override("separation", 0)
	head.add_child(hv)
	var t := UI.label(18, Color(0.55, 0.72, 1.0), 800, true)
	t.text = "МВР · ПЪТНА ПОЛИЦИЯ"
	hv.add_child(t)
	cp_l = UI.label(34, UI.TEXT, 900, true)
	hv.add_child(cp_l)
	said_l = UI.label(21, Color(0.9, 0.93, 1.0), 500, true)
	said_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	said_l.custom_minimum_size.x = 700
	v.add_child(said_l)
	var sep := ColorRect.new()
	sep.color = UI.LINE
	sep.custom_minimum_size.y = 2
	v.add_child(sep)
	rows_box = VBoxContainer.new()
	rows_box.add_theme_constant_override("separation", 8)
	v.add_child(rows_box)
	total_l = UI.label(30, UI.TEXT, 900, true)
	total_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	v.add_child(total_l)
	outro_l = UI.label(20, UI.MUTED, 500, true)
	outro_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	outro_l.custom_minimum_size.x = 700
	v.add_child(outro_l)
	ok_btn = UI.button("ПРОДЪЛЖИ", true, Vector2(260, 60), 24)
	ok_btn.size_flags_horizontal = Control.SIZE_SHRINK_END
	ok_btn.pressed.connect(close)
	v.add_child(ok_btn)


## rows: [[документ, наред?, подробност], ...]; total – общата глоба
func open_check(cp_name: String, rows: Array, total: int) -> void:
	cp_l.text = cp_name
	said_l.text = "„%s“" % INTRO[randi() % INTRO.size()]
	for c in rows_box.get_children():
		c.queue_free()
	_rows = []
	for r in rows:
		var row := PanelContainer.new()
		row.add_theme_stylebox_override("panel", UI.glass(12, Color(1, 1, 1, 0.04), UI.LINE, 12))
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 14)
		row.add_child(h)
		var mark := UI.label(26, UI.MUTED, 900)
		mark.text = "…"
		mark.custom_minimum_size.x = 34
		h.add_child(mark)
		var name_l := UI.label(22, UI.TEXT, 700)
		name_l.text = str(r[0])
		name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(name_l)
		var res := UI.label(20, UI.MUTED, 700, true)
		res.text = "проверява…"
		h.add_child(res)
		rows_box.add_child(row)
		_rows.append([mark, res, bool(r[1]), str(r[2])])
	_total = total
	total_l.text = ""
	outro_l.text = ""
	ok_btn.disabled = true
	ok_btn.modulate.a = 0.4
	_shown = 0
	_reveal = 1.1
	dim.visible = true
	panel.visible = true
	panel.reset_size()
	panel.position = (_vs() - panel.size) / 2.0


func is_open() -> bool:
	return panel.visible


func close() -> void:
	if not panel.visible:
		return
	panel.visible = false
	dim.visible = false
	closed.emit()


func _step_reveal(delta: float) -> void:
	if not panel.visible or _shown > _rows.size():
		return
	_reveal -= delta
	if _reveal > 0.0:
		return
	if _shown < _rows.size():
		var r: Array = _rows[_shown]
		(r[0] as Label).text = "✓" if r[2] else "✕"
		(r[0] as Label).add_theme_color_override("font_color", UI.GOOD if r[2] else UI.BAD)
		(r[1] as Label).text = r[3]
		(r[1] as Label).add_theme_color_override("font_color", UI.GOOD if r[2] else UI.BAD)
		_reveal = 0.6
	else:
		if _total > 0:
			total_l.text = "ГЛОБА: $%d" % _total
			total_l.add_theme_color_override("font_color", UI.BAD)
			outro_l.text = "„%s“" % OUTRO_BAD[randi() % OUTRO_BAD.size()]
		else:
			total_l.text = "БЕЗ НАРУШЕНИЯ"
			total_l.add_theme_color_override("font_color", UI.GOOD)
			outro_l.text = "„%s“" % OUTRO_OK[randi() % OUTRO_OK.size()]
		ok_btn.disabled = false
		ok_btn.modulate.a = 1.0
		panel.reset_size()
		panel.position = (_vs() - panel.size) / 2.0
	_shown += 1


# ---------------------------------------------------------------- фишът (камера, неспиране)

func _make_slip() -> void:
	slip = PanelContainer.new()
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.97, 0.96, 0.92)
	st.set_corner_radius_all(6)
	st.border_width_top = 10
	st.border_color = Color(0.05, 0.2, 0.6)
	st.content_margin_left = 20
	st.content_margin_right = 20
	st.content_margin_top = 14
	st.content_margin_bottom = 16
	st.shadow_color = Color(0, 0, 0, 0.4)
	st.shadow_size = 12
	slip.add_theme_stylebox_override("panel", st)
	slip.custom_minimum_size = Vector2(340, 0)
	slip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slip.visible = false
	add_child(slip)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	slip.add_child(v)
	var head := UI.label(15, Color(0.05, 0.2, 0.6), 900, true, false)
	head.text = "ФИШ · ПЪТНА ПОЛИЦИЯ"
	v.add_child(head)
	slip_title = UI.label(24, Color(0.08, 0.08, 0.1), 900, true, false)
	v.add_child(slip_title)
	slip_text = UI.label(17, Color(0.25, 0.26, 0.3), 600, false, false)
	slip_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	slip_text.custom_minimum_size.x = 300
	v.add_child(slip_text)
	slip_sum = UI.label(30, Color(0.75, 0.08, 0.06), 900, true, false)
	slip_sum.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	v.add_child(slip_sum)


func ticket(title: String, text: String, amount: int) -> void:
	slip_title.text = title
	slip_text.text = text
	slip_sum.text = "$%d" % amount
	slip.visible = true
	slip.reset_size()
	slip.position = Vector2(_vs().x - slip.size.x - 24.0, (_vs().y - slip.size.y) / 2.0 + 40.0)
	slip.rotation = -0.03
	slip_t = 7.0


func _vs() -> Vector2:
	return get_viewport().get_visible_rect().size


func _process(delta: float) -> void:
	_t += delta
	if bar.visible:
		var on := fmod(_t * 2.0, 1.0) < 0.5
		bar_style.border_color = Color(0.2, 0.45, 1.0) if on else Color(1.0, 0.15, 0.15)
		if bar_t > 0.0:
			bar_t -= delta
			if bar_t <= 0.0:
				bar.visible = false
	_step_reveal(delta)
	if slip.visible:
		slip_t -= delta
		slip.modulate.a = clampf(slip_t / 0.6, 0.0, 1.0)
		if slip_t <= 0.0:
			slip.visible = false


## Значката на полицията (синя с бял кант и звезда)
class _Badge extends Control:
	func _draw() -> void:
		var c := size / 2.0
		var r := minf(size.x, size.y) / 2.0
		var pts := PackedVector2Array()
		for k in 7:
			var a := -PI / 2 + k * TAU / 6.0
			pts.append(c + Vector2(cos(a), sin(a)) * r)
		draw_colored_polygon(pts, Color(0.92, 0.93, 0.96))
		var inner := PackedVector2Array()
		for k in 7:
			var a := -PI / 2 + k * TAU / 6.0
			inner.append(c + Vector2(cos(a), sin(a)) * r * 0.84)
		draw_colored_polygon(inner, Color(0.04, 0.17, 0.52))
		var star := PackedVector2Array()
		for k in 11:
			var a := -PI / 2 + k * TAU / 10.0
			star.append(c + Vector2(cos(a), sin(a)) * r * (0.5 if k % 2 == 0 else 0.22))
		draw_colored_polygon(star, Color(1.0, 0.82, 0.25))
