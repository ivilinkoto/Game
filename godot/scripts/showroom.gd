extends Node3D
## Шоурум в автосервиза: камионът на въртяща се платформа в осветено студио.
## Плъзни с пръст – въртиш около камиона; два пръста / колелцето – приближаваш.
## Отляво: състояние, гориво, ремонт; раздел „Подобрения“ (скоро).

signal repair_pressed
signal closed

const UI := preload("res://scripts/ui_theme.gd")
const TruckScript := preload("res://scripts/truck.gd")
const ORIGIN := Vector3(0, -600, 0)          # под картата – отделно „студио“

var cam: Camera3D
var display: Node3D
var platform: Node3D
var ui: CanvasLayer
var yaw := 0.6
var pitch := 0.22
var dist := 13.0
var idle := 0.0
var touches := {}
var pinch := 0.0
var active := false
var title_l: Label
var cond_bar: ProgressBar
var fuel_bar: ProgressBar
var cond_l: Label
var fuel_l: Label
var repair_btn: Button
var msg_l: Label
var page_rep: Control
var page_up: Control
var tab_rep: Button
var tab_up: Button


func _ready() -> void:
	position = ORIGIN
	visible = false
	_studio()
	_ui()


# ---------------------------------------------------------------- студио

func _studio() -> void:
	# лъскав тъмен под и въртяща се платформа с оранжев кант
	var floor_mi := MeshInstance3D.new()
	var fm := PlaneMesh.new()
	fm.size = Vector2(80, 80)
	floor_mi.mesh = fm
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(0.07, 0.075, 0.085)
	fmat.metallic = 0.35
	fmat.roughness = 0.6
	floor_mi.material_override = fmat
	add_child(floor_mi)
	platform = Node3D.new()
	add_child(platform)
	var disc := MeshInstance3D.new()
	var dm := CylinderMesh.new()
	dm.top_radius = 7.5
	dm.bottom_radius = 7.6
	dm.height = 0.12
	dm.radial_segments = 64
	disc.mesh = dm
	disc.position.y = 0.06
	var dmat := StandardMaterial3D.new()
	dmat.albedo_color = Color(0.16, 0.17, 0.19)
	dmat.metallic = 0.7
	dmat.roughness = 0.25
	disc.material_override = dmat
	platform.add_child(disc)
	var ring := MeshInstance3D.new()
	var rm := TorusMesh.new()
	rm.inner_radius = 7.55
	rm.outer_radius = 7.7
	rm.rings = 64
	ring.mesh = rm
	ring.position.y = 0.1
	var rmat := StandardMaterial3D.new()
	rmat.albedo_color = UI.ACCENT
	rmat.emission_enabled = true
	rmat.emission = UI.ACCENT
	rmat.emission_energy_multiplier = 2.5
	ring.material_override = rmat
	platform.add_child(ring)
	# фон: тъмен цилиндър (циклорама) около студиото
	var back := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 30.0
	bm.bottom_radius = 30.0
	bm.height = 24.0
	bm.cap_top = false
	bm.cap_bottom = false
	bm.radial_segments = 48
	back.mesh = bm
	back.position.y = 11.0
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(0.1, 0.11, 0.13)
	bmat.cull_mode = BaseMaterial3D.CULL_FRONT
	bmat.roughness = 0.9
	back.material_override = bmat
	add_child(back)
	# светлини: основна, допълваща, контурна и над камиона
	for l in [[Vector3(8, 9, 9), 3.2, true], [Vector3(-10, 6, 6), 1.8, false], [Vector3(0, 7, -11), 2.6, false]]:
		var s := SpotLight3D.new()
		s.position = l[0]
		s.light_energy = l[1]
		s.spot_range = 40.0
		s.spot_angle = 38.0
		s.shadow_enabled = l[2]
		s.light_color = Color(1.0, 0.97, 0.92)
		add_child(s)
		s.look_at(global_position + Vector3(0, 1.5, 0) if is_inside_tree() else Vector3(0, 1.5, 0))
	var top := OmniLight3D.new()
	top.position = Vector3(0, 9, 0)
	top.omni_range = 18.0
	top.light_energy = 1.6
	add_child(top)
	cam = Camera3D.new()
	cam.fov = 45.0
	add_child(cam)


## Нагласяне на светлините след като възелът е на мястото си
func _aim_lights() -> void:
	for c in get_children():
		if c is SpotLight3D:
			(c as SpotLight3D).look_at(global_position + Vector3(0, 1.5, 0))


## Копие на камиона на играча (само за гледане)
var model := "titan"


func _make_display(paint: Color) -> void:
	if display != null:
		display.queue_free()
	var src: TruckScript = TruckScript.new(model)
	src.set_paint(paint)
	display = Node3D.new()
	for child in src.get_children():
		if child is VehicleWheel3D:
			var holder := Node3D.new()
			holder.position = child.position
			for m in child.get_children():
				child.remove_child(m)
				holder.add_child(m)
			display.add_child(holder)
		elif child is Node3D and not (child is CollisionShape3D):
			src.remove_child(child)
			display.add_child(child)
	src.free()
	display.position.y = 0.12 + 0.55
	platform.add_child(display)


# ---------------------------------------------------------------- интерфейс

func _ui() -> void:
	ui = CanvasLayer.new()
	ui.layer = 30
	ui.visible = false
	add_child(ui)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	root.gui_input.connect(_on_input)
	ui.add_child(root)
	# заглавие горе вляво
	var head := VBoxContainer.new()
	head.position = Vector2(40, 30)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(head)
	var t1 := UI.label(20, UI.ACCENT, 800, true)
	t1.text = "ШОУРУМ"
	head.add_child(t1)
	title_l = UI.label(40, UI.TEXT, 900, true)
	head.add_child(title_l)
	# изход горе вдясно
	var exit := UI.button("ИЗЛЕЗ", false, Vector2(200, 60), 24)
	exit.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	exit.offset_left = -240
	exit.offset_right = -40
	exit.offset_top = 30
	exit.offset_bottom = 90
	exit.pressed.connect(close)
	root.add_child(exit)
	# панелът вляво
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UI.glass(20, Color(0.03, 0.045, 0.07, 0.88), Color(1, 1, 1, 0.1), 22))
	panel.position = Vector2(40, 150)
	panel.custom_minimum_size = Vector2(470, 0)
	root.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	panel.add_child(box)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	tab_rep = _tab("РЕМОНТ")
	tab_up = _tab("ПОДОБРЕНИЯ")
	tabs.add_child(tab_rep)
	tabs.add_child(tab_up)
	tab_rep.pressed.connect(func(): _select(true))
	tab_up.pressed.connect(func(): _select(false))
	box.add_child(tabs)
	# ремонт
	page_rep = VBoxContainer.new()
	page_rep.add_theme_constant_override("separation", 10)
	box.add_child(page_rep)
	var r1 := _bar_row(page_rep, "Състояние на камиона")
	cond_bar = r1[0]
	cond_l = r1[1]
	var r2 := _bar_row(page_rep, "Гориво")
	fuel_bar = r2[0]
	fuel_l = r2[1]
	repair_btn = UI.button("РЕМОНТ", true, Vector2(420, 64), 26)
	repair_btn.pressed.connect(func(): repair_pressed.emit())
	page_rep.add_child(repair_btn)
	msg_l = UI.label(18, UI.MUTED, 600)
	msg_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	msg_l.custom_minimum_size = Vector2(420, 0)
	page_rep.add_child(msg_l)
	# подобрения (скоро)
	page_up = GridContainer.new()
	(page_up as GridContainer).columns = 2
	page_up.add_theme_constant_override("h_separation", 10)
	page_up.add_theme_constant_override("v_separation", 10)
	box.add_child(page_up)
	for u in [["ДВИГАТЕЛ", "повече мощност"], ["СПИРАЧКИ", "по-кратко спиране"], ["ГУМИ", "по-добро сцепление"], ["БОЯ", "нов цвят"],
			["РЕЗЕРВОАР", "по-голям обем"], ["ФАРОВЕ", "LED светлини"]]:
		var c := PanelContainer.new()
		c.add_theme_stylebox_override("panel", UI.glass(12, Color(1, 1, 1, 0.05), Color(1, 1, 1, 0.08), 10))
		c.custom_minimum_size = Vector2(205, 0)
		var v := VBoxContainer.new()
		c.add_child(v)
		var a := UI.label(20, UI.TEXT, 800, true)
		a.text = u[0]
		v.add_child(a)
		var b := UI.label(15, UI.MUTED, 500)
		b.text = u[1]
		v.add_child(b)
		var chip := PanelContainer.new()
		chip.add_theme_stylebox_override("panel", UI.chip(Color(0.25, 0.3, 0.36), 4))
		chip.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		var cl := UI.label(14, Color.WHITE, 800, true, false)
		cl.text = "СКОРО"
		chip.add_child(cl)
		v.add_child(chip)
		page_up.add_child(c)
	# подсказка долу
	var hint := UI.label(18, Color(1, 1, 1, 0.6), 600)
	hint.text = "Плъзни, за да въртиш  ·  два пръста – приближи"
	hint.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	hint.grow_horizontal = Control.GROW_DIRECTION_BOTH
	hint.position.y -= 50
	root.add_child(hint)
	Audio.hook_buttons(ui)
	_select(true)


func _tab(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.toggle_mode = true
	b.custom_minimum_size = Vector2(0, 48)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_override("font", UI.font(800, true))
	b.add_theme_font_size_override("font_size", 20)
	for st in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
		var sb := StyleBoxFlat.new()
		var on: bool = st == "pressed" or st == "hover_pressed"
		sb.bg_color = Color(1, 1, 1, 0.16) if on else Color(1, 1, 1, 0.04)
		sb.set_corner_radius_all(8)
		sb.skew = Vector2(UI.SKEW, 0)
		sb.border_color = UI.ACCENT if on else Color(1, 1, 1, 0.0)
		sb.border_width_bottom = 3
		b.add_theme_stylebox_override(st, sb)
	b.add_theme_color_override("font_color", UI.MUTED)
	b.add_theme_color_override("font_pressed_color", UI.TEXT)
	b.add_theme_color_override("font_hover_pressed_color", UI.TEXT)
	return b


func _bar_row(parent: Control, title: String) -> Array:
	var row := HBoxContainer.new()
	var t := UI.label(20, UI.TEXT, 700)
	t.text = title
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(t)
	var v := UI.label(20, UI.ACCENT, 800, true)
	row.add_child(v)
	parent.add_child(row)
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 14)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(1, 1, 1, 0.08)
	bg.set_corner_radius_all(6)
	var fg := StyleBoxFlat.new()
	fg.bg_color = UI.GOOD
	fg.set_corner_radius_all(6)
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fg)
	parent.add_child(bar)
	return [bar, v]


func _select(rep: bool) -> void:
	tab_rep.button_pressed = rep
	tab_up.button_pressed = not rep
	page_rep.visible = rep
	page_up.visible = not rep


# ---------------------------------------------------------------- отваряне / състояние

func open(service_name: String, paint: Color) -> void:
	_make_display(paint)
	title_l.text = service_name
	visible = true
	ui.visible = true
	active = true
	_aim_lights()
	cam.current = true
	yaw = 0.6
	pitch = 0.22
	dist = 13.0
	idle = 0.0
	msg_l.text = ""


func close() -> void:
	if not active:
		return
	active = false
	visible = false
	ui.visible = false
	cam.current = false
	closed.emit()


func refresh(damage: float, fuel_frac: float, repair_cost: int, money: int) -> void:
	var cond := 1.0 - damage
	cond_bar.value = cond * 100.0
	(cond_bar.get_theme_stylebox("fill") as StyleBoxFlat).bg_color = UI.level_color(cond)
	cond_l.text = "%d%%" % int(round(cond * 100.0))
	fuel_bar.value = fuel_frac * 100.0
	(fuel_bar.get_theme_stylebox("fill") as StyleBoxFlat).bg_color = UI.level_color(fuel_frac)
	fuel_l.text = "%d%%" % int(round(fuel_frac * 100.0))
	if repair_cost <= 0:
		repair_btn.text = "КАМИОНЪТ Е ИЗПРАВЕН"
		repair_btn.disabled = true
	else:
		repair_btn.text = "РЕМОНТ  ·  $%d" % repair_cost
		repair_btn.disabled = false
	if repair_cost > money and repair_cost > 0:
		msg_l.text = "Имаш $%d – ще се поправи толкова, колкото стигнат парите." % money


func message(text: String) -> void:
	msg_l.text = text


# ---------------------------------------------------------------- камера

func _process(delta: float) -> void:
	if not active:
		return
	idle += delta
	if idle > 2.5:
		yaw += delta * 0.18                      # бавно въртене, когато не пипаш
	platform.rotation.y = 0.0
	var target := global_position + Vector3(0, 1.6, -0.5)
	var off := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * dist
	cam.global_position = target + off
	cam.look_at(target)
	# камионът – вдясно от панела (камерата гледа малко вляво от него)
	cam.global_position -= cam.global_transform.basis.x * dist * 0.2


func _on_input(ev: InputEvent) -> void:
	var touch_dev := DisplayServer.is_touchscreen_available()
	if ev is InputEventScreenTouch:
		if ev.pressed:
			touches[ev.index] = ev.position
		else:
			touches.erase(ev.index)
		pinch = 0.0
		idle = 0.0
	elif ev is InputEventScreenDrag:
		var prev: Vector2 = touches.get(ev.index, ev.position)
		touches[ev.index] = ev.position
		idle = 0.0
		if touches.size() == 1:
			yaw -= (ev.position.x - prev.x) * 0.006
			pitch = clampf(pitch + (ev.position.y - prev.y) * 0.004, 0.02, 1.1)
		elif touches.size() >= 2:
			var ks := touches.keys()
			var d: float = (touches[ks[0]] as Vector2).distance_to(touches[ks[1]])
			if pinch > 0.0:
				dist = clampf(dist * pinch / d, 7.0, 22.0)
			pinch = d
	elif not touch_dev and ev is InputEventMouseMotion and (ev.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
		yaw -= ev.relative.x * 0.006
		pitch = clampf(pitch + ev.relative.y * 0.004, 0.02, 1.1)
		idle = 0.0
	elif ev is InputEventMouseButton and ev.pressed:
		if ev.button_index == MOUSE_BUTTON_WHEEL_UP:
			dist = clampf(dist * 0.9, 7.0, 22.0)
		elif ev.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			dist = clampf(dist * 1.1, 7.0, 22.0)
