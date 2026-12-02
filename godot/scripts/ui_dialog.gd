extends CanvasLayer
## Общ прозорец (автошкола, офис на компания, въпроси от изпита):
##   open(горен надпис, заглавие, текст, бутони [[надпис, основен?, Callable], …], цвят на лентата)
## Бутоните затварят прозореца, освен ако функцията им не отвори нов.

const UI := preload("res://scripts/ui_theme.gd")

var panel: PanelContainer
var kicker: Label
var title: Label
var body: Label
var buttons: Container
var stripe: ColorRect


func _ready() -> void:
	layer = 26
	visible = false
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)
	panel = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UI.glass(20, Color(0.03, 0.045, 0.07, 0.95), Color(1, 1, 1, 0.1), 22))
	panel.custom_minimum_size = Vector2(620, 0)
	var center := CenterContainer.new()          # центрира и свива прозореца по съдържанието
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	center.add_child(panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	panel.add_child(row)
	stripe = ColorRect.new()
	stripe.custom_minimum_size = Vector2(6, 0)
	row.add_child(stripe)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(box)
	kicker = UI.label(16, UI.ACCENT, 800, true)
	box.add_child(kicker)
	title = UI.label(30, UI.TEXT, 900, true)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.custom_minimum_size = Vector2(560, 0)
	box.add_child(title)
	body = UI.label(19, UI.MUTED, 600)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.custom_minimum_size = Vector2(560, 0)
	box.add_child(body)
	buttons = VBoxContainer.new()
	buttons.add_theme_constant_override("separation", 10)
	box.add_child(buttons)


func open(p_kicker: String, p_title: String, p_body: String, btns: Array, color := Color(1.0, 0.62, 0.16)) -> void:
	kicker.text = p_kicker
	kicker.add_theme_color_override("font_color", color)
	stripe.color = color
	title.text = p_title
	body.text = p_body
	body.visible = p_body != ""
	for c in buttons.get_children():
		buttons.remove_child(c)
		c.queue_free()
	for b in btns:
		var btn := UI.button(str(b[0]), bool(b[1]), Vector2(560, 58), 20)
		var cb: Callable = b[2]
		btn.pressed.connect(func():
			Audio.sfx("click", -4.0)
			visible = false
			if cb.is_valid():
				cb.call())
		buttons.add_child(btn)
	visible = true


func close() -> void:
	visible = false
