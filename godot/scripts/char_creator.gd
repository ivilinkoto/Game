extends Node3D
## „Създай персонаж“: персонажът на въртяща се платформа в студио под картата.
## Отляво – избор на пол, облекло, коса и цвят, кожа, очи, тяло, мускули, височина.
## Плъзни – въртиш персонажа; бутон „ЛИЦЕ“ – приближава към главата.

signal done(look: Dictionary)

const UI := preload("res://scripts/ui_theme.gd")
const Character := preload("res://scripts/character.gd")
const ORIGIN := Vector3(0, -700, 0)          # под картата (шоурумът е на -600)

const HAIR_NAMES := {"short01": "Къса", "short02": "Класическа", "short03": "Бретон", "short04": "Пригладена",
	"afro01": "Къдрава", "none": "Без коса", "ponytail01": "Опашка", "bob01": "Каре с бретон", "bob02": "Каре",
	"long01": "Дълга", "braid01": "Плитка"}
const SKIN_INFO := {     # кожа -> [име, цвят за мострата]
	"young_caucasian": ["Светла", Color(0.93, 0.76, 0.65)], "young_caucasian2": ["Светла 2", Color(0.88, 0.7, 0.58)],
	"middleage_caucasian": ["Светла, зряла", Color(0.85, 0.68, 0.57)], "old_caucasian": ["Възрастна", Color(0.82, 0.67, 0.6)],
	"young_asian": ["Маслинена", Color(0.86, 0.7, 0.52)], "young_african": ["Тъмна", Color(0.45, 0.29, 0.2)],
	"middleage_african": ["Тъмна, зряла", Color(0.4, 0.26, 0.18)]}
const EYE_COLORS := {"brown": Color(0.36, 0.2, 0.1), "brownlight": Color(0.55, 0.36, 0.17), "blue": Color(0.25, 0.45, 0.8),
	"lightblue": Color(0.5, 0.7, 0.9), "bluegreen": Color(0.3, 0.6, 0.6), "green": Color(0.3, 0.55, 0.25), "grey": Color(0.55, 0.58, 0.6)}

var look := {}
var person: Node3D
var platform: Node3D
var cam: Camera3D
var ui: CanvasLayer
var active := false
var yaw := 0.0
var face := false
var cam_t := 0.0              # 0 = цял ръст, 1 = лице
var drag_idle := 0.0
var rng := RandomNumberGenerator.new()

var g_male: Button
var g_female: Button
var outfit_l: Label
var hair_l: Label
var skin_l: Label
var hair_row: HBoxContainer
var skin_row: HBoxContainer
var eye_row: HBoxContainer
var s_heavy: HSlider
var s_muscle: HSlider
var s_height: HSlider
var face_btn: Button
var _updating := false


func _ready() -> void:
	position = ORIGIN
	visible = false
	rng.randomize()
	_studio()
	_ui()


func _studio() -> void:
	var floor_mi := MeshInstance3D.new()
	var fm := PlaneMesh.new()
	fm.size = Vector2(40, 40)
	floor_mi.mesh = fm
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(0.08, 0.085, 0.095)
	fmat.metallic = 0.3
	fmat.roughness = 0.55
	floor_mi.material_override = fmat
	add_child(floor_mi)
	platform = Node3D.new()
	add_child(platform)
	var disc := MeshInstance3D.new()
	var dm := CylinderMesh.new()
	dm.top_radius = 0.75
	dm.bottom_radius = 0.78
	dm.height = 0.06
	dm.radial_segments = 48
	disc.mesh = dm
	disc.position.y = 0.03
	var dmat := StandardMaterial3D.new()
	dmat.albedo_color = Color(0.18, 0.19, 0.21)
	dmat.metallic = 0.7
	dmat.roughness = 0.3
	disc.material_override = dmat
	platform.add_child(disc)
	var ring := MeshInstance3D.new()
	var rm := TorusMesh.new()
	rm.inner_radius = 0.76
	rm.outer_radius = 0.8
	rm.rings = 48
	ring.mesh = rm
	ring.position.y = 0.05
	var rmat := StandardMaterial3D.new()
	rmat.albedo_color = UI.ACCENT
	rmat.emission_enabled = true
	rmat.emission = UI.ACCENT
	rmat.emission_energy_multiplier = 2.5
	ring.material_override = rmat
	platform.add_child(ring)
	var back := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 12.0
	bm.bottom_radius = 12.0
	bm.height = 10.0
	bm.cap_top = false
	bm.cap_bottom = false
	bm.radial_segments = 48
	back.mesh = bm
	back.position.y = 5.0
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(0.12, 0.13, 0.15)
	bmat.cull_mode = BaseMaterial3D.CULL_FRONT
	bmat.roughness = 0.9
	back.material_override = bmat
	add_child(back)
	# основна (с тени), допълваща, контурна отзад и мека отгоре
	for l in [[Vector3(2.2, 3.2, 3.4), 2.4, true], [Vector3(-3.0, 2.0, 2.4), 1.0, false], [Vector3(-0.6, 2.8, -3.2), 2.2, false]]:
		var s := SpotLight3D.new()
		s.position = l[0]
		s.light_energy = l[1]
		s.spot_range = 12.0
		s.spot_angle = 35.0
		s.shadow_enabled = l[2]
		s.light_color = Color(1.0, 0.96, 0.9)
		add_child(s)
	var top := OmniLight3D.new()
	top.position = Vector3(0, 3.5, 0.6)
	top.omni_range = 6.0
	top.light_energy = 0.6
	add_child(top)
	cam = Camera3D.new()
	cam.fov = 38.0
	add_child(cam)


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
	var head := VBoxContainer.new()
	head.position = Vector2(40, 24)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(head)
	var t1 := UI.label(18, UI.ACCENT, 800, true)
	t1.text = "НОВ ШОФЬОР"
	head.add_child(t1)
	var t2 := UI.label(36, UI.TEXT, 900, true)
	t2.text = "СЪЗДАЙ ПЕРСОНАЖ"
	head.add_child(t2)
	# панелът с избора
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UI.glass(20, Color(0.03, 0.045, 0.07, 0.88), Color(1, 1, 1, 0.1), 18))
	panel.position = Vector2(40, 112)
	panel.custom_minimum_size = Vector2(470, 0)
	panel.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	panel.offset_left = 40
	panel.offset_right = 510
	panel.offset_top = 112
	panel.offset_bottom = -24
	root.add_child(panel)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(box)
	# пол
	_title(box, "ПОЛ")
	var gr := HBoxContainer.new()
	gr.add_theme_constant_override("separation", 8)
	g_male = _toggle("МЪЖ")
	g_female = _toggle("ЖЕНА")
	g_male.pressed.connect(func(): _set_gender("male"))
	g_female.pressed.connect(func(): _set_gender("female"))
	gr.add_child(g_male)
	gr.add_child(g_female)
	box.add_child(gr)
	# облекло и коса – със стрелки
	_title(box, "ОБЛЕКЛО")
	outfit_l = _stepper(box, func(d): _cycle("outfit", d))
	_title(box, "ПРИЧЕСКА")
	hair_l = _stepper(box, func(d): _cycle("hair", d))
	_title(box, "ЦВЯТ НА КОСАТА")
	hair_row = _swatch_row(box)
	for i in Character.HAIR_COLORS.size():
		_swatch(hair_row, Character.HAIR_COLORS[i], func(): _pick("hair_col", i))
	_title(box, "КОЖА")
	skin_row = _swatch_row(box)
	skin_l = UI.label(16, UI.MUTED, 600)
	box.add_child(skin_l)
	_title(box, "ОЧИ")
	eye_row = _swatch_row(box)
	for e in Character.meta()["eyes"]:
		_swatch(eye_row, EYE_COLORS.get(e, Color.GRAY), func(): _pick("eyes", e))
	_title(box, "ТЯЛО")
	s_heavy = _slider(box, "Слабо", "Пълно", -1.0, 1.0, func(v): _pick("heavy", v))
	_title(box, "МУСКУЛИ")
	s_muscle = _slider(box, "Малко", "Много", 0.0, 1.0, func(v): _pick("muscle", v))
	_title(box, "ВИСОЧИНА")
	s_height = _slider(box, "Нисък", "Висок", 0.92, 1.08, func(v): _pick("height", v))
	# бутоните долу вдясно
	var btns := HBoxContainer.new()
	btns.add_theme_constant_override("separation", 14)
	btns.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	btns.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	btns.grow_vertical = Control.GROW_DIRECTION_BEGIN
	btns.offset_right = -40
	btns.offset_bottom = -30
	root.add_child(btns)
	var rnd := UI.button("СЛУЧАЕН", false, Vector2(190, 64), 22)
	rnd.pressed.connect(func():
		var g: String = look.get("g", "male")
		_apply(Character.random_look(rng, g)))
	btns.add_child(rnd)
	var ok := UI.button("ГОТОВО", true, Vector2(220, 64), 26)
	ok.pressed.connect(_finish)
	btns.add_child(ok)
	face_btn = UI.button("ЛИЦЕ", false, Vector2(150, 56), 20)
	face_btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	face_btn.offset_left = -190
	face_btn.offset_right = -40
	face_btn.offset_top = 30
	face_btn.offset_bottom = 86
	face_btn.pressed.connect(func():
		face = not face
		face_btn.text = "ЦЯЛ РЪСТ" if face else "ЛИЦЕ")
	root.add_child(face_btn)
	var hint := UI.label(17, Color(1, 1, 1, 0.55), 600)
	hint.text = "Плъзни, за да завъртиш"
	hint.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	hint.grow_horizontal = Control.GROW_DIRECTION_BOTH
	hint.position.y -= 40
	hint.position.x += 120
	root.add_child(hint)
	Audio.hook_buttons(ui)


# ---------------------------------------------------------------- елементи

func _title(parent: Control, text: String) -> void:
	var l := UI.label(15, UI.ACCENT, 800, true, false)
	l.text = text
	parent.add_child(l)


func _toggle(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.toggle_mode = true
	b.custom_minimum_size = Vector2(0, 50)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_override("font", UI.font(800, true))
	b.add_theme_font_size_override("font_size", 20)
	for st in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
		var sb := StyleBoxFlat.new()
		var on: bool = st == "pressed" or st == "hover_pressed"
		sb.bg_color = Color(1, 1, 1, 0.16) if on else Color(1, 1, 1, 0.05)
		sb.set_corner_radius_all(8)
		sb.skew = Vector2(UI.SKEW, 0)
		sb.border_color = UI.ACCENT if on else Color(1, 1, 1, 0.0)
		sb.border_width_bottom = 3
		b.add_theme_stylebox_override(st, sb)
	b.add_theme_color_override("font_color", UI.MUTED)
	b.add_theme_color_override("font_pressed_color", UI.TEXT)
	b.add_theme_color_override("font_hover_pressed_color", UI.TEXT)
	return b


func _arrow(text: String) -> Button:
	var b := UI.button(text, false, Vector2(56, 48), 22)
	return b


func _stepper(parent: Control, cb: Callable) -> Label:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var l_btn := _arrow("<")
	l_btn.pressed.connect(func(): cb.call(-1))
	row.add_child(l_btn)
	var l := UI.label(21, UI.TEXT, 700)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	var r_btn := _arrow(">")
	r_btn.pressed.connect(func(): cb.call(1))
	row.add_child(r_btn)
	parent.add_child(row)
	return l


func _swatch_row(parent: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	parent.add_child(row)
	return row


func _swatch(row: HBoxContainer, col: Color, cb: Callable) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(44, 44)
	b.toggle_mode = true
	for st in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
		var sb := StyleBoxFlat.new()
		var on: bool = st == "pressed" or st == "hover_pressed"
		sb.bg_color = col
		sb.set_corner_radius_all(22)
		sb.border_color = UI.ACCENT if on else Color(1, 1, 1, 0.25)
		sb.set_border_width_all(4 if on else 2)
		b.add_theme_stylebox_override(st, sb)
	b.pressed.connect(cb)
	row.add_child(b)
	return b


func _slider(parent: Control, lo: String, hi: String, a: float, b: float, cb: Callable) -> HSlider:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var l1 := UI.label(15, UI.MUTED, 600)
	l1.text = lo
	l1.custom_minimum_size = Vector2(58, 0)
	row.add_child(l1)
	var s := HSlider.new()
	s.min_value = a
	s.max_value = b
	s.step = 0.01
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.custom_minimum_size = Vector2(0, 40)
	var grab := StyleBoxFlat.new()
	grab.bg_color = UI.ACCENT
	grab.set_corner_radius_all(4)
	grab.content_margin_top = 3
	grab.content_margin_bottom = 3
	s.add_theme_stylebox_override("grabber_area", grab)
	s.add_theme_stylebox_override("grabber_area_highlight", grab)
	var track := StyleBoxFlat.new()
	track.bg_color = Color(1, 1, 1, 0.12)
	track.set_corner_radius_all(4)
	track.content_margin_top = 3
	track.content_margin_bottom = 3
	s.add_theme_stylebox_override("slider", track)
	s.value_changed.connect(func(v):
		if not _updating:
			cb.call(v))
	row.add_child(s)
	var l2 := UI.label(15, UI.MUTED, 600)
	l2.text = hi
	l2.custom_minimum_size = Vector2(52, 0)
	row.add_child(l2)
	parent.add_child(row)
	return s


# ---------------------------------------------------------------- избор

func _skin_key(skin: String) -> String:
	return skin.replace("_male", "").replace("_female", "")


func _set_gender(g: String) -> void:
	if look.get("g", "") == g:
		_refresh()
		return
	var d := Character.default_look(g)
	for k in ["hair_col", "eyes", "heavy", "muscle", "height"]:
		d[k] = look.get(k, d[k])
	# същият тон на кожата, ако го има
	var want := _skin_key(str(look.get("skin", "")))
	for s in Character.meta()[g]["skins"]:
		if _skin_key(s) == want:
			d["skin"] = s
	_apply(d)


func _cycle(key: String, dir: int) -> void:
	var m: Dictionary = Character.meta()[look["g"]]
	var lst := []
	if key == "outfit":
		for o in m["outfits"]:
			lst.append(o["id"])
	else:
		lst = (m["hairs"] as Array).duplicate()
		if look["g"] == "male":
			lst.append("none")
	var i := lst.find(look[key])
	look[key] = lst[posmod(i + dir, lst.size())]
	_apply(look)


func _pick(key: String, v: Variant) -> void:
	look[key] = v
	_apply(look)


func _apply(l: Dictionary) -> void:
	person.apply(l)
	look = person.look.duplicate()
	_refresh()


func _refresh() -> void:
	_updating = true
	var g: String = look["g"]
	g_male.button_pressed = g == "male"
	g_female.button_pressed = g == "female"
	var m: Dictionary = Character.meta()[g]
	for o in m["outfits"]:
		if o["id"] == look["outfit"]:
			outfit_l.text = o["label"]
	hair_l.text = HAIR_NAMES.get(look["hair"], look["hair"])
	for i in hair_row.get_child_count():
		(hair_row.get_child(i) as Button).button_pressed = i == int(look["hair_col"])
	# мострите на кожата зависят от пола
	for c in skin_row.get_children():
		c.queue_free()
	for s in m["skins"]:
		var info: Array = SKIN_INFO.get(_skin_key(s), [s, Color.GRAY])
		var b := _swatch(skin_row, info[1], func(): _pick("skin", s))
		b.button_pressed = s == look["skin"]
		if s == look["skin"]:
			skin_l.text = info[0]
	var eyes: Array = Character.meta()["eyes"]
	for i in eye_row.get_child_count():
		(eye_row.get_child(i) as Button).button_pressed = eyes[i] == look["eyes"]
	s_heavy.value = look["heavy"]
	s_muscle.value = look["muscle"]
	s_height.value = look["height"]
	_updating = false


# ---------------------------------------------------------------- отваряне

func open(start_look: Variant = null) -> void:
	if person == null:
		person = Character.new()
		platform.add_child(person)
		person.position.y = 0.06
	if start_look == null or typeof(start_look) != TYPE_DICTIONARY or (start_look as Dictionary).is_empty():
		start_look = Character.random_look(rng, "male")
	_apply(start_look)
	person.play("idle")
	visible = true
	ui.visible = true
	active = true
	for c in get_children():
		if c is SpotLight3D:
			(c as SpotLight3D).look_at(global_position + Vector3(0, 1.1, 0))
	cam.current = true
	yaw = 0.0
	face = false
	cam_t = 0.0
	face_btn.text = "ЛИЦЕ"


func _finish() -> void:
	active = false
	visible = false
	ui.visible = false
	cam.current = false
	done.emit(look.duplicate())


func _process(delta: float) -> void:
	if not active:
		return
	drag_idle += delta
	if drag_idle > 3.0:
		yaw = lerp_angle(yaw, 0.0, delta * 1.5)
	platform.rotation.y = yaw
	cam_t = move_toward(cam_t, 1.0 if face else 0.0, delta * 2.5)
	var e := cam_t * cam_t * (3.0 - 2.0 * cam_t)
	var h := float(look.get("height", 1.0))
	var target := Vector3(0, lerpf(0.95, 1.55 * h, e), 0)
	var dist := lerpf(4.6, 1.25, e)
	# персонажът – вдясно от панела
	var side := lerpf(-0.75, -0.2, e)
	cam.position = target + Vector3(side, lerpf(0.25, 0.02, e), dist)
	cam.look_at(global_position + target + Vector3(side, 0, 0))


func _on_input(ev: InputEvent) -> void:
	if ev is InputEventScreenDrag:
		yaw += ev.relative.x * 0.01
		drag_idle = 0.0
	elif not DisplayServer.is_touchscreen_available() and ev is InputEventMouseMotion and (ev.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
		yaw += ev.relative.x * 0.01
		drag_idle = 0.0
