extends Control
## Указател на GPS-а (горе вдясно), докато има маршрут: стрелка накъде да завиеш,
## оставащото разстояние по пътя и името на целта. „✕“ (рисувано) отменя маршрута.

signal cancel

const UI := preload("res://scripts/ui_theme.gd")

var angle := 0.0                 # накъде е пътят спрямо посоката ти (радиани, + = надясно)
var shown_angle := 0.0
var dist := 0.0
var target_name := ""
var name_l: Label
var dist_l: Label
var arrow: Control


func _ready() -> void:
	custom_minimum_size = Vector2(330, 96)
	size = custom_minimum_size
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UI.glass(16, Color(0.03, 0.045, 0.07, 0.88), UI.ACCENT, 10))
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(row)
	arrow = Control.new()
	arrow.custom_minimum_size = Vector2(70, 70)
	arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	arrow.draw.connect(_draw_arrow)
	row.add_child(arrow)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 0)
	row.add_child(col)
	dist_l = UI.label(32, UI.TEXT, 900, true)
	dist_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(dist_l)
	name_l = UI.label(15, UI.MUTED, 600)
	name_l.clip_text = true
	name_l.custom_minimum_size = Vector2(170, 0)
	name_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(name_l)
	var x := Button.new()
	x.flat = true
	x.custom_minimum_size = Vector2(44, 44)
	x.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var xi := UI.icon("close", 22.0, Color(1, 1, 1, 0.75))
	xi.position = Vector2(11, 11)
	x.add_child(xi)
	x.pressed.connect(func(): cancel.emit())
	row.add_child(x)
	visible = false


func show_nav(p_name: String, p_dist: float, p_angle: float) -> void:
	target_name = p_name
	dist = p_dist
	angle = p_angle
	visible = true
	name_l.text = p_name
	dist_l.text = ("%.1f км" % (p_dist / 1000.0)) if p_dist >= 1000.0 else ("%d м" % int(round(p_dist / 10.0) * 10.0))


func _process(delta: float) -> void:
	if visible:
		shown_angle = lerp_angle(shown_angle, angle, clampf(delta * 6.0, 0.0, 1.0))
		arrow.queue_redraw()


func _draw_arrow() -> void:
	var c := arrow.size / 2.0
	arrow.draw_circle(c, 32.0, Color(UI.ACCENT.r, UI.ACCENT.g, UI.ACCENT.b, 0.18))
	arrow.draw_arc(c, 32.0, 0, TAU, 40, Color(UI.ACCENT.r, UI.ACCENT.g, UI.ACCENT.b, 0.6), 2.0, true)
	var pts := PackedVector2Array()
	for v in [Vector2(0, -24), Vector2(15, 10), Vector2(0, 3), Vector2(-15, 10)]:
		pts.append(c + v.rotated(shown_angle))
	arrow.draw_colored_polygon(pts, UI.ACCENT)
	arrow.draw_polyline(pts + PackedVector2Array([pts[0]]), Color(1, 1, 1, 0.8), 2.0, true)
