extends Node3D
## Общежитията: сградите в градовете и вътрешностите им (под картата).
##
## Вътре: фоайе (вход/изход, асансьор), 4 етажа с коридор и по 6 стаи, всяка стая – отделно
## пространство (легло, гардероб, бюро). Влизане и излизане става с „маркери“ – светещ кръг
## на пода с въртящ се знак и надпис; застанеш ли в него, се появява бутон (ВЛЕЗ, ИЗЛЕЗ…).
## До всяка врата има табелка: номер, на кого е стаята и дали е заключена.
## Вътрешностите се строят чак когато потрябват.

signal elevator_chosen(dorm: int, floor: int)
signal lock_pressed
signal panel_closed

const GD := preload("res://scripts/game_data.gd")
const UI := preload("res://scripts/ui_theme.gd")
const MARK_R := 1.25

var markers := []                 # {"pos", "text", "action", "args", "node", "label"}
var built := {}                   # общежитие -> true (вътрешността е построена)
var rooms_built := {}             # "d:idx" -> възел
var plates := {}                  # "d:idx" -> [Label3D номер+име, Label3D състояние]
var rooms := [{}, {}, {}]         # общежитие -> {стая: {"owner": име, "locked": bool}}
var my_dorm := -1
var my_room := -1
var glow_mats := {}
var scenes := {}
var t := 0.0
var elevator_ui: CanvasLayer
var elev_title: Label
var elev_dorm := 0
var panel_ui: CanvasLayer
var panel_title: Label
var panel_rent: Label
var panel_lock: Button
var panel_lock_state: Label


func _ready() -> void:
	for n in ["exterior", "lobby", "floor", "room"]:
		scenes[n] = load("res://models/dorm/dorm_%s.glb" % n)
	for d in GD.DORMS.size():
		_exterior(d)
	_elevator_ui()
	_panel_ui()


# ---------------------------------------------------------------- сгради отвън

func _exterior(d: int) -> void:
	var dm: Dictionary = GD.DORMS[d]
	var b := GD.dorm_basis(d)
	var ext: Node3D = scenes["exterior"].instantiate()
	ext.position = dm["pos"]
	ext.basis = b
	add_child(ext)
	_collect_glow(ext)
	var sign := Label3D.new()
	sign.text = "ОБЩЕЖИТИЕ"
	sign.font = UI.font(900, true)
	sign.font_size = 84
	sign.pixel_size = 0.01
	sign.outline_size = 0
	sign.modulate = Color(1.0, 0.95, 0.85)
	sign.position = GD.dorm_world(d, Vector3(0, 3.9, 7.76))
	sign.basis = b
	sign.visibility_range_end = 300.0
	add_child(sign)
	var name_l := Label3D.new()
	name_l.text = dm["name"]
	name_l.font_size = 90
	name_l.pixel_size = 0.012
	name_l.outline_size = 12
	name_l.modulate = Color(1.0, 0.85, 0.55)
	name_l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	name_l.position = GD.dorm_world(d, Vector3(0, 20.0, 0))
	name_l.visibility_range_end = 700.0
	add_child(name_l)
	# лампа под козирката
	var lamp := OmniLight3D.new()
	lamp.position = GD.dorm_world(d, Vector3(0, 2.9, 9.0))
	lamp.omni_range = 9.0
	lamp.light_energy = 1.2
	lamp.light_color = Color(1.0, 0.9, 0.75)
	add_child(lamp)
	_marker(GD.dorm_world(d, Vector3(0, 0.0, 9.6)), "ВЛЕЗ", "enter", [d])


func _collect_glow(n: Node) -> void:
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = (mi as MeshInstance3D).mesh
		for si in mesh.get_surface_count():
			var m := mesh.surface_get_material(si) as StandardMaterial3D
			if m != null and m.resource_name == "DmWinLit":
				glow_mats[m] = 2.2


func set_night(n: float) -> void:
	for m in glow_mats:
		(m as StandardMaterial3D).emission_energy_multiplier = lerpf(0.0, glow_mats[m], n)


# ---------------------------------------------------------------- маркери

func _marker(pos: Vector3, text: String, action: String, args: Array) -> Dictionary:
	var root := Node3D.new()
	root.position = pos
	add_child(root)
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.62
	tm.outer_radius = 0.72
	tm.rings = 40
	tm.ring_segments = 6
	ring.mesh = tm
	ring.scale = Vector3(1, 0.25, 1)
	ring.position.y = 0.04
	var rm := StandardMaterial3D.new()
	rm.albedo_color = UI.ACCENT
	rm.emission_enabled = true
	rm.emission = UI.ACCENT
	rm.emission_energy_multiplier = 2.6
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring.material_override = rm
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(ring)
	var disc := MeshInstance3D.new()
	var dmesh := CylinderMesh.new()
	dmesh.top_radius = 0.66
	dmesh.bottom_radius = 0.66
	dmesh.height = 0.01
	dmesh.radial_segments = 32
	disc.mesh = dmesh
	disc.position.y = 0.02
	var dmat := StandardMaterial3D.new()
	dmat.albedo_color = Color(UI.ACCENT.r, UI.ACCENT.g, UI.ACCENT.b, 0.18)
	dmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	disc.material_override = dmat
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(disc)
	# въртящ се знак (стрелка надолу) над кръга
	var icon := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.16
	cone.bottom_radius = 0.0
	cone.height = 0.32
	cone.radial_segments = 4
	icon.mesh = cone
	icon.position.y = 1.0
	icon.material_override = rm
	icon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	icon.name = "Icon"
	root.add_child(icon)
	var label := Label3D.new()
	label.text = text
	label.font = UI.font(900, true)
	label.font_size = 40
	label.pixel_size = 0.0011
	label.fixed_size = true                 # еднакъв размер на екрана, колкото и близо да е
	label.outline_size = 10
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position.y = 1.45
	label.visibility_range_end = 30.0
	root.add_child(label)
	var mk := {"pos": pos, "text": text, "action": action, "args": args, "node": root, "label": label, "icon": icon}
	markers.append(mk)
	return mk


func _process(delta: float) -> void:
	t += delta
	for mk in markers:
		var icon: Node3D = mk["icon"]
		if icon.is_visible_in_tree():
			icon.rotation.y = t * 2.2
			icon.position.y = 1.0 + sin(t * 3.0) * 0.06


func remove_marker(mk: Dictionary) -> void:
	if mk.has("node") and is_instance_valid(mk["node"]):
		(mk["node"] as Node).queue_free()
	markers.erase(mk)


## Маркерът, в който стои играчът (или празен речник)
func marker_at(p: Vector3) -> Dictionary:
	for mk in markers:
		var q: Vector3 = mk["pos"]
		if absf(p.y - q.y) < 1.5 and Vector2(p.x - q.x, p.z - q.z).length() < MARK_R:
			return mk
	return {}


# ---------------------------------------------------------------- вътрешности

## Служител (npc.gd) на рецепция/гише; видът е винаги същият за мястото (seed)
func npc(pos: Vector3, facing: Vector3, seed_: int, role: String, uniform := "", g := "") -> Node3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	var l: Dictionary = preload("res://scripts/character.gd").random_look(rng, g)
	l["height"] = clampf(float(l["height"]), 0.97, 1.03)
	if uniform != "":
		l["uniform"] = uniform
	var n: Node3D = preload("res://scripts/npc.gd").new()
	n.setup(l, role)
	n.position = pos
	n.face(facing)
	add_child(n)
	return n


## Строи фоайето и етажите на общежитието (веднъж)
func ensure_inside(d: int) -> void:
	if built.has(d):
		return
	built[d] = true
	var lob: Node3D = scenes["lobby"].instantiate()
	lob.position = GD.dorm_space(d)
	add_child(lob)
	_lights(GD.dorm_space(d), [Vector3(-4, 3.0, -2), Vector3(4, 3.0, -2), Vector3(0, 3.0, 3)], 9.0)
	_marker(GD.dorm_space(d) + Vector3(0, 0, 4.7), "ИЗЛЕЗ", "exit", [d])
	_marker(GD.dorm_space(d) + Vector3(0, 0, -4.6), "АСАНСЬОР", "elevator", [d])
	npc(GD.dorm_space(d) + Vector3(-5.9, 0.0, -0.25), Vector3(0, 0, 1), 7100 + d, "Рецепция")
	var info := Label3D.new()
	info.text = GD.DORMS[d]["name"].to_upper()
	info.font = UI.font(900, true)
	info.font_size = 64
	info.pixel_size = 0.008
	info.outline_size = 0
	info.modulate = Color(0.12, 0.16, 0.2)
	info.position = GD.dorm_space(d) + Vector3(0, 2.75, -5.96)
	add_child(info)
	for f in range(1, GD.DORM_FLOORS + 1):
		var o := GD.floor_origin(d, f)
		var fl: Node3D = scenes["floor"].instantiate()
		fl.position = o
		add_child(fl)
		_lights(o, [Vector3(-10, 2.7, 0), Vector3(0, 2.7, 0), Vector3(10, 2.7, 0)], 9.0)
		_marker(o + Vector3(-14.8, 0, 0), "АСАНСЬОР", "elevator", [d])
		var fl_l := Label3D.new()
		fl_l.text = "%d ЕТАЖ" % f
		fl_l.font = UI.font(900, true)
		fl_l.font_size = 64
		fl_l.pixel_size = 0.008
		fl_l.outline_size = 0
		fl_l.modulate = Color(0.12, 0.16, 0.2)
		fl_l.position = o + Vector3(-15.95, 2.65, 0)
		fl_l.rotation.y = PI * 0.5
		add_child(fl_l)
		for k in GD.DORM_PER_FLOOR:
			var idx := (f - 1) * GD.DORM_PER_FLOOR + k
			var door: Array = GD.room_door(idx)
			var side: float = door[1]
			var base := o + Vector3(door[0], 0, 0)
			var labels := []
			for row in [[1.72, 44, 900], [1.54, 22, 700], [1.38, 20, 900]]:      # номер, собственик, състояние
				var l := Label3D.new()
				l.font = UI.font(row[2], row[2] == 900)
				l.font_size = row[1]
				l.pixel_size = 0.003
				l.outline_size = 0
				l.width = 230.0
				l.autowrap_mode = TextServer.AUTOWRAP_OFF
				l.position = base + Vector3(1.05, row[0], side * 1.56)
				l.rotation.y = PI if side > 0 else 0.0
				add_child(l)
				labels.append(l)
			plates["%d:%d" % [d, idx]] = labels
			_marker(base + Vector3(0, 0, side * 0.85), "", "door", [d, idx])
	refresh_plates()


func _lights(o: Vector3, pts: Array, rng: float) -> void:
	for p in pts:
		var l := OmniLight3D.new()
		l.position = o + p
		l.omni_range = rng
		l.light_energy = 0.75
		l.light_color = Color(1.0, 0.96, 0.88)
		add_child(l)


## Стаята (строи се, когато някой влезе в нея)
func ensure_room(d: int, idx: int) -> void:
	var key := "%d:%d" % [d, idx]
	if rooms_built.has(key):
		return
	var o := GD.room_origin(d, idx)
	var r: Node3D = scenes["room"].instantiate()
	r.position = o
	add_child(r)
	rooms_built[key] = r
	_lights(o, [Vector3(0, 2.5, 0)], 7.0)
	_marker(o + Vector3(-1.2, 0, 1.75), "ИЗЛЕЗ", "room_exit", [d, idx])
	_marker(o + Vector3(0.75, 0, 1.6), "ГАРДЕРОБ", "wardrobe", [d, idx])
	_marker(o + Vector3(0.6, 0, -0.95), "БЮРО", "desk", [d, idx])


## Табелките на вратите и надписите на маркерите пред тях
func refresh_plates() -> void:
	for key in plates:
		var parts: PackedStringArray = (key as String).split(":")
		var d := int(parts[0])
		var idx := int(parts[1])
		var info: Dictionary = rooms[d].get(idx, {})
		var num: Label3D = plates[key][0]
		var who: Label3D = plates[key][1]
		var st: Label3D = plates[key][2]
		var owner: String = info.get("owner", "")
		num.text = str(GD.room_number(idx))
		num.modulate = Color(1.0, 0.8, 0.45)
		who.text = owner if owner.length() <= 14 else owner.substr(0, 12) + "..."
		if owner == "":
			who.text = "свободна"
			who.modulate = Color(0.7, 0.72, 0.75)
		else:
			who.modulate = Color(0.95, 0.95, 0.95)
		if owner == "":
			st.text = ""
		elif info.get("locked", false):
			st.text = "ЗАКЛЮЧЕНО"
			st.modulate = Color(1.0, 0.45, 0.4)
		else:
			st.text = "ОТКЛЮЧЕНО"
			st.modulate = Color(0.45, 1.0, 0.55)
	for mk in markers:
		if mk["action"] != "door":
			continue
		var d: int = mk["args"][0]
		var idx: int = mk["args"][1]
		var info: Dictionary = rooms[d].get(idx, {})
		var mine := d == my_dorm and idx == my_room
		var text := ""
		if mine:
			text = "ТВОЯТА СТАЯ"
		elif info.get("owner", "") != "":
			text = "ЗАКЛЮЧЕНО" if info.get("locked", false) else "ВЛЕЗ"
		(mk["label"] as Label3D).text = text
		(mk["node"] as Node3D).visible = text != ""
		mk["text"] = text


## Дали може да се влезе в стаята (своята – винаги; чужда – ако е отключена)
func can_enter(d: int, idx: int) -> bool:
	if d == my_dorm and idx == my_room:
		return true
	var info: Dictionary = rooms[d].get(idx, {})
	return info.get("owner", "") != "" and not info.get("locked", false)


func set_rooms(d: int, list: Dictionary) -> void:
	rooms[d] = list
	refresh_plates()


# ---------------------------------------------------------------- позиции за телепортиране

## [позиция, посока (ъгъл около Y; персонажът гледа към +Z)]
func spot(action: String, d: int, idx := -1, f := 0) -> Array:
	match action:
		"outside":
			return [GD.dorm_world(d, Vector3(0, 0.1, 10.6)), atan2((GD.DORMS[d]["dir"] as Vector3).x, (GD.DORMS[d]["dir"] as Vector3).z)]
		"lobby":
			return [GD.dorm_space(d) + Vector3(0, 0.05, 3.6), PI]
		"floor":
			if f == 0:
				return [GD.dorm_space(d) + Vector3(0, 0.05, -3.4), 0.0]
			return [GD.floor_origin(d, f) + Vector3(-13.6, 0.05, 0), PI * 0.5]
		"room":
			return [GD.room_origin(d, idx) + Vector3(-1.2, 0.05, 1.0), PI]
		"corridor":
			var door: Array = GD.room_door(idx)
			var o := GD.floor_origin(d, idx / GD.DORM_PER_FLOOR + 1)
			return [o + Vector3(door[0], 0.05, door[1] * 0.2), 0.0 if door[1] < 0 else PI]
	return [Vector3.ZERO, 0.0]


# ---------------------------------------------------------------- асансьор

func _elevator_ui() -> void:
	elevator_ui = CanvasLayer.new()
	elevator_ui.layer = 25
	elevator_ui.visible = false
	add_child(elevator_ui)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UI.glass(20, Color(0.03, 0.045, 0.07, 0.92), Color(1, 1, 1, 0.1), 20))
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	elevator_ui.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	elev_title = UI.label(24, UI.TEXT, 900, true)
	elev_title.text = "АСАНСЬОР"
	box.add_child(elev_title)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	box.add_child(grid)
	for f in range(GD.DORM_FLOORS, -1, -1):
		var b := UI.button("ПАРТЕР" if f == 0 else "%d ЕТАЖ" % f, f != 0, Vector2(170, 62), 22)
		b.pressed.connect(func():
			elevator_ui.visible = false
			elevator_chosen.emit(elev_dorm, f))
		grid.add_child(b)
	var close := UI.button("ЗАТВОРИ", false, Vector2(170, 62), 20)
	close.pressed.connect(func():
		elevator_ui.visible = false
		panel_closed.emit())
	grid.add_child(close)
	Audio.hook_buttons(elevator_ui)


func open_elevator(d: int) -> void:
	elev_dorm = d
	elevator_ui.visible = true


# ---------------------------------------------------------------- бюрото: наем и ключ

func _panel_ui() -> void:
	panel_ui = CanvasLayer.new()
	panel_ui.layer = 25
	panel_ui.visible = false
	add_child(panel_ui)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UI.glass(20, Color(0.03, 0.045, 0.07, 0.92), Color(1, 1, 1, 0.1), 22))
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	panel.custom_minimum_size = Vector2(520, 0)
	panel_ui.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)
	var t1 := UI.label(16, UI.ACCENT, 800, true)
	t1.text = "ТВОЯТА СТАЯ"
	box.add_child(t1)
	panel_title = UI.label(30, UI.TEXT, 900, true)
	box.add_child(panel_title)
	panel_rent = UI.label(19, UI.MUTED, 600)
	panel_rent.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	panel_rent.custom_minimum_size = Vector2(470, 0)
	box.add_child(panel_rent)
	panel_lock_state = UI.label(20, UI.TEXT, 800)
	box.add_child(panel_lock_state)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	box.add_child(row)
	panel_lock = UI.button("ЗАКЛЮЧИ", true, Vector2(230, 62), 22)
	panel_lock.pressed.connect(func(): lock_pressed.emit())
	row.add_child(panel_lock)
	var close := UI.button("ЗАТВОРИ", false, Vector2(200, 62), 22)
	close.pressed.connect(func():
		panel_ui.visible = false
		panel_closed.emit())
	row.add_child(close)
	Audio.hook_buttons(panel_ui)


## Отваря/обновява панела на бюрото
func show_panel(d: int, idx: int, rent_until: float, money: int, can_lock: bool) -> void:
	panel_title.text = "Стая %d  ·  %s" % [GD.room_number(idx), GD.DORMS[d]["name"]]
	var now := Time.get_unix_time_from_system()
	var dt := Time.get_datetime_dict_from_unix_time(int(rent_until))
	var until := "%02d.%02d" % [dt["day"], dt["month"]]
	var txt := "Наем: $%d на ден (първата седмица е безплатна).\nПлатен до %s" % [GD.DORM_RENT, until]
	if rent_until < now:
		txt += " – просрочен"
	if money < 0:
		txt += "\nДълг: $%d – изплаща се от следващите ти доходи." % -money
	panel_rent.text = txt
	var locked: bool = rooms[d].get(idx, {}).get("locked", false)
	panel_lock_state.text = "Вратата е заключена" if locked else "Вратата е отключена – всеки може да влезе"
	panel_lock_state.add_theme_color_override("font_color", Color(1.0, 0.55, 0.5) if locked else Color(0.5, 1.0, 0.6))
	panel_lock.text = "ОТКЛЮЧИ" if locked else "ЗАКЛЮЧИ"
	panel_lock.visible = can_lock
	panel_ui.visible = true


func any_ui_open() -> bool:
	return elevator_ui.visible or panel_ui.visible


func close_ui() -> void:
	elevator_ui.visible = false
	panel_ui.visible = false
