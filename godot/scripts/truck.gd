extends VehicleBody3D
## Камионът: шаси, кабина, 6 колела, управление с клавиатура или с бутоните на екрана.
## Напред е +Z на камиона.

const REVERSE_KMH := 20.0
const FIFTH_WHEEL := Vector3(0, 0.45, -2.2)  # седло (локално)
const Models := preload("res://scripts/truck_models.gd")
const Pbr := preload("res://scripts/pbr.gd")
static var _glb := {}                 # модел -> PackedScene
static var _wheels_done := {}         # меш на колело -> вече е подобрен

# Моделът и характеристиките му (виж GameData.TRUCKS и scripts/truck_models.gd)
var model_id := ""
var MAX_SPEED_KMH := 95.0
var MAX_SPEED_LOADED_KMH := 85.0
var ENGINE_POWER := 2600.0     # на всяко задвижващо колело (без ремарке)
var ENGINE_POWER_LOADED := 4200.0
var fuel_k := 1.0
var front_z := 3.82            # предницата и задницата (за камерата, паркиране)
var rear_z := -3.63
var _model_nodes := []
const BODY_Y := -0.785        # моделът е със земята на y=0, а тялото стои на ~0.785 м над нея
const DUAL_INSET := 0.14      # двойните задни колела са малко по-навътре от точката на окачването
const BRAKE_POWER := 90.0
const STEER_LOW := 0.55          # максимален волан на място
const STEER_HIGH := 0.14         # максимален волан при висока скорост

var steer_value := 0.0
var has_trailer := false
var brake_light_mat: StandardMaterial3D
var paint_mat: StandardMaterial3D
var head_mat: StandardMaterial3D
var lamps := []
var lights_on := false
var steering_wheel: Node3D
var steering_base := Basis()
var mirrors := []                 # [MeshInstance3D, локален център, страна (+1 ляво / -1 дясно)]
var mirror_views := false
var mirror_cams := []
var mirror_plain := []            # оригиналните материали на огледалата
var needles := {}                 # име -> [възел, начално завъртане]
var cluster_mat: StandardMaterial3D
var nav_mat: StandardMaterial3D
var cab_light: OmniLight3D
var throttle := 0.0
var engine_rpm := 0.0
var gas_s := 0.0                   # газ и спирачка след плавното „натискане“
var brk_s := 0.0
var blink_left := false           # мигач наляво
var blink_right := false
var hazard := false               # аварийни светлини
var horn := false
var blink_nodes := []
var turn_armed := false            # завоят е започнал – мигачът ще се изключи след него
const Blinkers := preload("res://scripts/blinkers.gd")             # от звука (truck_audio.gd) – за оборотомера

# Гориво и щети
const GD := preload("res://scripts/game_data.gd")
signal impact(strength: float)           # удар (м/с загубена скорост)
var fuel := GD.FUEL_CAPACITY
var damage := 0.0                         # 0..1
var prev_vel := Vector3.ZERO
var hits := preload("res://scripts/impact_detector.gd").new()
const Lamps := preload("res://scripts/lamps.gd")
var fuel_dist := 0.0
var controlled := true            # false: камионът не слуша клавиатурата/бутоните (меню, чат)
var remote := false               # чужд камион в мултиплейъра: само се показва


var _guard := {}


## Без нереални тласъци при удари (виж physics_guard.gd)
func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	preload("res://scripts/physics_guard.gd").tame(self, state, _guard)
	hits.scan(state, self)
	# лампа: при достатъчно силен удар пада
	if state.linear_velocity.length() > Lamps.TRUCK_SPEED:
		for i in state.get_contact_count():
			var o := state.get_contact_collider_object(i)
			if Lamps.is_lamp(o):
				get_tree().call_group.call_deferred("lamps_mgr", "knock", o, state.linear_velocity)


func _init(p_model := "titan") -> void:
	add_to_group("rig")               # своите (влекач и ремарке) не се броят за удар помежду си
	contact_monitor = true            # за physics_guard: с какво се допира
	max_contacts_reported = 8
	mass = 2600.0
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, -0.2, 0.2)
	can_sleep = false
	_apply_model(p_model)


## Смяна на модела (купен / нает камион): тялото, колелата и колизиите се изграждат наново
func set_model(id: String) -> void:
	if not Models.MODELS.has(id):
		id = "titan"
	if id == model_id:
		return
	var col := paint_mat.albedo_color if paint_mat != null else Color.WHITE
	var was_views := mirror_views
	set_mirror_views(false)
	for c in mirror_cams:
		(c[0] as Node).queue_free()
	mirror_cams.clear()
	mirrors.clear()
	mirror_plain.clear()
	needles.clear()
	lamps.clear()
	for n in _model_nodes:
		if is_instance_valid(n):
			remove_child(n)
			n.queue_free()
	_model_nodes.clear()
	_apply_model(id)
	set_paint(col)
	set_lights(lights_on)
	if was_views:
		set_mirror_views(true)


func _apply_model(id: String) -> void:
	if not Models.MODELS.has(id):
		id = "titan"
	model_id = id
	var g: Dictionary = Models.MODELS[id]
	var st: Dictionary = GD.truck_stats(id)
	var traction := 0
	for w in g["wheels"]:
		if w[2]:
			traction += 2
	var k := 4.0 / maxf(1.0, traction)                  # еднаква обща теглителна сила при 4x2
	ENGINE_POWER = float(st["power"]) * k
	ENGINE_POWER_LOADED = float(st["power_loaded"]) * k
	MAX_SPEED_KMH = float(st["kmh"])
	MAX_SPEED_LOADED_KMH = float(st["kmh_loaded"])
	fuel_k = float(st["fuel_k"])
	mass = float(st["mass"])
	front_z = float(g["front"])
	rear_z = float(g["rear"])
	# Кабина, броня (и капак) и ниска рама отзад, за да може седлото да мине под ремаркето
	for sh in g["shapes"]:
		_shape(sh[0], sh[1])
	_build_body(g, st)
	for w in g["wheels"]:
		for x in [-1.1, 1.1]:
			_add_wheel(Vector3(x, 0.0, w[0]), w[1], w[2])


func _own(n: Node) -> void:
	_model_nodes.append(n)


func _shape(size: Vector3, pos: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	cs.position = pos
	add_child(cs)
	_own(cs)


## Материал от модела с дадено име → собствено копие за този камион (за да сменяме цвета)
static func own_material(mi: MeshInstance3D, mat_name: String) -> StandardMaterial3D:
	for i in mi.mesh.get_surface_count():
		var m := mi.mesh.surface_get_material(i)
		if m != null and m.resource_name == mat_name:
			var copy: StandardMaterial3D = m.duplicate()
			mi.set_surface_override_material(i, copy)
			return copy
	return StandardMaterial3D.new()


func _build_body(g: Dictionary, st: Dictionary) -> void:
	if not _glb.has(model_id):
		_glb[model_id] = load(str(g["glb"]))
	var model: Node = (_glb[model_id] as PackedScene).instantiate()
	var body: MeshInstance3D = model.get_node("Body")
	model.remove_child(body)
	body.owner = null
	body.position = Vector3(0, BODY_Y, 0)
	add_child(body)
	_own(body)
	blink_nodes = Blinkers.attach(body, g["blink"])
	paint_mat = own_material(body, "Paint")
	paint_mat.cull_mode = BaseMaterial3D.CULL_BACK     # отвътре кабината не закрива стъклата
	# метален лак с лаков слой (clearcoat) – отразява небето
	paint_mat.metallic = 0.5
	paint_mat.roughness = 0.22
	paint_mat.clearcoat_enabled = true
	paint_mat.clearcoat = 1.0
	paint_mat.clearcoat_roughness = 0.05
	var chrome := own_material(body, "Chrome")
	chrome.metallic = 1.0
	chrome.roughness = 0.06
	chrome.albedo_color = Color(0.95, 0.95, 0.97)
	# полиран/четкан алуминий: светъл, метален, леко матов
	var alu := own_material(body, "Alu")
	Pbr.apply(alu, "metal", 0.6, Color(2.1, 2.1, 2.15))
	alu.metallic_texture = null
	alu.metallic = 0.9
	alu.roughness_texture = null
	alu.roughness = 0.32
	Pbr.apply(own_material(body, "DarkMetal"), "metal", 0.8, Color(0.28, 0.28, 0.3))
	Pbr.apply(own_material(body, "Checker"), "diamond_plate", 0.4, Color(0.95, 1.0, 1.1))
	own_material(body, "Checker").albedo_texture = null
	own_material(body, "Checker").albedo_color = Color(0.62, 0.64, 0.67)
	Pbr.apply(own_material(body, "Rubber"), "rubber", 0.4, Color(0.7, 0.7, 0.72))
	Pbr.apply(own_material(body, "Plastic"), "plastic", 0.6, Color(1.5, 1.5, 1.55), "object", 0.5)
	brake_light_mat = own_material(body, "TailLight")
	brake_light_mat.emission_energy_multiplier = 0.3
	head_mat = own_material(body, "HeadLight")
	# прозрачни стъкла (за изгледа от кабината и за интериора)
	var glass := own_material(body, "Glass")
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.albedo_color = Color(0.1, 0.14, 0.18, 0.3)
	glass.metallic = 0.4
	glass.roughness = 0.05
	for lp in g["lamps"]:
		var l := SpotLight3D.new()
		l.position = lp
		l.rotation_degrees = Vector3(-4, 180, 0)        # светлината сочи напред (+Z)
		l.spot_range = 70.0
		l.spot_angle = 32.0
		l.light_energy = 6.0
		l.light_color = Color(1.0, 0.95, 0.85)
		l.visible = false
		add_child(l)
		_own(l)
		lamps.append(l)
	_interior_materials(body, st)
	_interior_materials(model.get_node("SteeringWheel"), st)
	for nname in ["NeedleSpeed", "NeedleRPM"]:
		if model.has_node(nname):
			var nd: Node3D = model.get_node(nname)
			model.remove_child(nd)
			nd.owner = null
			nd.position.y += BODY_Y
			add_child(nd)
			_own(nd)
			needles[nname] = [nd, nd.basis]
	cab_light = OmniLight3D.new()
	cab_light.position = Vector3(0.0, 2.95 + BODY_Y, 2.3)
	cab_light.omni_range = 3.2
	cab_light.light_energy = 0.5
	cab_light.light_color = Color(1.0, 0.86, 0.68)
	cab_light.visible = false
	add_child(cab_light)
	_own(cab_light)
	# волан: отделен възел, върти се с кормилото
	steering_wheel = model.get_node("SteeringWheel")
	model.remove_child(steering_wheel)
	steering_wheel.owner = null
	steering_wheel.position.y += BODY_Y
	steering_base = steering_wheel.basis
	add_child(steering_wheel)
	_own(steering_wheel)
	# огледала: отделни повърхности, на които при изглед от кабината се показва картина отзад
	for mname in ["MirrorL", "MirrorR"]:
		if not model.has_node(mname):
			continue
		var mm: MeshInstance3D = model.get_node(mname)
		model.remove_child(mm)
		mm.owner = null
		mm.position.y += BODY_Y
		add_child(mm)
		_own(mm)
		var aabb := mm.get_aabb()
		var center := mm.transform * aabb.get_center()
		mirrors.append([mm, center, signf(center.x)])
		mirror_plain.append(mm.get_surface_override_material(0))
	for wn in ["WheelFront", "WheelRear"]:
		var wm: Mesh = model.get_node(wn).mesh
		if not _wheels_done.has(wm):
			_wheels_done[wm] = true
			upgrade_wheel(wm)
	set_meta("wheel_front", model.get_node("WheelFront").mesh)
	set_meta("wheel_rear", model.get_node("WheelRear").mesh)
	model.free()


func _add_wheel(pos: Vector3, steering: bool, traction: bool) -> void:
	var w := VehicleWheel3D.new()
	w.position = pos
	w.use_as_steering = steering
	w.use_as_traction = traction
	w.wheel_radius = 0.55
	w.wheel_rest_length = 0.3
	w.suspension_travel = 0.3
	w.suspension_stiffness = 45.0
	w.suspension_max_force = 30000.0
	w.damping_compression = 1.6
	w.damping_relaxation = 2.4
	w.wheel_friction_slip = 3.2
	w.wheel_roll_influence = 0.08
	add_child(w)
	_own(w)

	var mi := MeshInstance3D.new()
	mi.mesh = get_meta("wheel_front") if steering else get_meta("wheel_rear")
	var side := signf(pos.x)
	if side < 0:
		mi.rotation.y = PI            # външната страна на джантата навън
	if not steering:
		mi.position.x = -side * DUAL_INSET
	w.add_child(mi)


## Скорост напред в м/с (отрицателна на заден ход)
func forward_speed() -> float:
	return linear_velocity.dot(global_transform.basis.z)


func speed_kmh() -> float:
	return absf(forward_speed()) * 3.6


## Гумите и джантите: PBR гума, огледален хром (общо за всички камиони – веднъж)
static func upgrade_wheel(mesh: Mesh) -> void:
	for i in mesh.get_surface_count():
		var m := mesh.surface_get_material(i) as StandardMaterial3D
		if m == null:
			continue
		match m.resource_name:
			"Rubber":
				Pbr.apply(m, "rubber", 0.35, Color(0.62, 0.62, 0.64))
			"Chrome":
				m.metallic = 1.0
				m.roughness = 0.06
			"Alu":
				Pbr.apply(m, "metal", 0.4, Color(1.25, 1.25, 1.27))
			"DarkMetal":
				Pbr.apply(m, "metal", 0.5, Color(0.3, 0.3, 0.32))


## Материалите на кабината: текстури (кожа, пластмаса, плат) и светещите уреди
func _interior_materials(body: MeshInstance3D, st: Dictionary) -> void:
	# истински PBR материали (ambientCG / Poly Haven): кожа, пластмаса, плат, мокет, метал
	var pbr := func(mat_name: String, folder: String, scale: float, tint: Color, nrm := 1.0) -> void:
		var m := own_material(body, mat_name)
		Pbr.apply(m, folder, scale, tint, "object", nrm)
	# пластмасата: фина кожена шагрен (без драскотини), матова
	var soft := func(mat_name: String, col: Color, rough: float) -> void:
		var m := own_material(body, mat_name)
		Pbr.apply(m, "leather", 0.12, col, "object", 0.35)
		m.roughness_texture = null
		m.roughness = rough
		m.metallic_specular = 0.25
		m.albedo_texture = null
	soft.call("Interior", Color(0.07, 0.072, 0.078), 0.78)
	soft.call("Trim", st.get("trim", Color(0.36, 0.35, 0.33)), 0.8)                   # двуцветна облицовка
	pbr.call("Fabric", "fabric", 0.25, st.get("fabric", Color(0.42, 0.44, 0.5)), 1.0)
	pbr.call("Leather", "leather", 0.2, st.get("leather", Color(0.25, 0.24, 0.24)), 1.0)
	var lm := own_material(body, "Leather")
	lm.metallic_specular = 0.12
	lm.roughness_texture = null
	lm.roughness = 0.82
	pbr.call("Liner", "carpet", 0.5, Color(0.95, 0.93, 0.9), 0.5)
	pbr.call("Floor", "carpet", 0.4, Color(0.25, 0.25, 0.26), 1.0)
	var screen := func(name: String, mat_name: String, glow: float) -> StandardMaterial3D:
		var m := own_material(body, mat_name)
		var t: Texture2D = load("res://models/tex/%s.png" % name) if name != "" else null
		m.albedo_texture = t
		m.albedo_color = Color.WHITE
		m.emission_enabled = true
		m.emission_texture = t
		m.emission = Color.WHITE
		m.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
		m.emission_energy_multiplier = glow
		return m
	var cm: StandardMaterial3D = screen.call("cluster", "ClusterTex", 0.35)
	if body.name == "Body":
		cluster_mat = cm
	screen.call("switches", "SwitchTex", 0.1)
	screen.call("wheel_buttons", "WheelBtnTex", 0.1)
	screen.call("tacho", "TachoTex", 0.5)
	var nm: StandardMaterial3D = screen.call("", "NavScreen", 1.0)
	nm.albedo_color = Color(0.02, 0.04, 0.07)
	if body.name == "Body":
		nav_mat = nm


## Стрелките на скоростомера и оборотомера
func _update_needles(kmh: float) -> void:
	if needles.is_empty():
		return
	var rpm := 600.0 + fmod(kmh, 22.0) / 22.0 * 1150.0 + throttle * 250.0
	if kmh < 3.0:
		rpm = 600.0 + throttle * 900.0
	if engine_rpm > 0.0:
		rpm = engine_rpm                           # истинските обороти от скоростната кутия
	for nname in needles:
		var t := clampf(kmh / 120.0, 0.0, 1.0) if nname == "NeedleSpeed" else clampf(rpm / 2500.0, 0.0, 1.0)
		var nd: Node3D = needles[nname][0]
		nd.basis = (needles[nname][1] as Basis) * Basis(Vector3(0, 0, -1), deg_to_rad(135.0 - 270.0 * t))


## Изглед от кабината: картата на екрана, светлина нощем
func set_cab_view(on: bool, night: float, nav_texture: Texture2D) -> void:
	if nav_mat != null:
		nav_mat.albedo_texture = nav_texture if on else null
		nav_mat.emission_texture = nav_texture if on else null
		nav_mat.albedo_color = Color.WHITE if on else Color(0.02, 0.04, 0.07)
	if cluster_mat != null:
		cluster_mat.emission_energy_multiplier = lerpf(0.35, 1.2, night)
	if cab_light != null:
		# лека „отразена“ светлина в кабината денем, по-силна нощем
		cab_light.visible = on
		cab_light.light_energy = lerpf(0.45, 0.8, night)


func set_lights(on: bool) -> void:
	lights_on = on
	for l in lamps:
		l.visible = on
	if head_mat != null:
		head_mat.emission_energy_multiplier = 4.0 if on else 1.5


func fifth_wheel_global() -> Vector3:
	return global_transform * FIFTH_WHEEL


## Изправя камиона на пътя (ако се е обърнал)
func reset_upright() -> void:
	var yaw := global_rotation.y
	global_transform = Transform3D(Basis(Vector3.UP, yaw), global_position + Vector3(0, 1.5, 0))
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO


func set_paint(c: Color) -> void:
	paint_mat.albedo_color = c


func _physics_process(delta: float) -> void:
	if remote:
		return
	var gas := 0.0
	var brk := 0.0
	var steer_in := 0.0
	if controlled:
		gas = Input.get_action_strength("accelerate")
		brk = Input.get_action_strength("brake")
		steer_in = Input.get_action_strength("steer_left") - Input.get_action_strength("steer_right")
	# плавност: газта и спирачката се „натискат“ постепенно (колко бързо – от настройките)
	var ss: float = Settings.steer_sharp if has_node("/root/Settings") else 0.4
	var bs: float = Settings.brake_sharp if has_node("/root/Settings") else 0.45
	gas_s = move_toward(gas_s, gas, delta * lerpf(1.1, 5.0, ss))
	brk_s = move_toward(brk_s, brk, delta * (lerpf(1.0, 6.0, bs) if brk > brk_s else 4.0))
	gas = gas_s
	brk = brk_s
	var v := forward_speed()
	var kmh := absf(v) * 3.6
	_consume_fuel(delta, kmh, gas)
	_detect_impact(delta)
	if fuel <= 0.0:
		gas = 0.0                                   # празен резервоар – двигателят не тегли
	var power_k := 1.0 - 0.55 * damage             # повреденият камион е по-слаб

	var force := 0.0
	var brake_force := 0.0
	if gas > 0.0:
		if v < -0.5:
			brake_force = BRAKE_POWER * gas          # движи се назад, натиснат газ -> спира
		elif kmh < (MAX_SPEED_LOADED_KMH if has_trailer else MAX_SPEED_KMH):
			force = (ENGINE_POWER_LOADED if has_trailer else ENGINE_POWER) * gas * power_k
	if brk > 0.0:
		if v > 0.5:
			brake_force = BRAKE_POWER * brk * lerpf(0.22, 0.6, bs)       # плавните спирачки спират по-меко (камион: 4–7 м/с²)
		elif kmh < REVERSE_KMH:
			force = -(ENGINE_POWER_LOADED if has_trailer else ENGINE_POWER) * 0.6 * brk         # заден ход
	if gas == 0.0 and brk == 0.0:
		brake_force = 4.0                             # двигателна спирачка
	if not controlled or Input.is_action_pressed("handbrake"):
		brake_force = BRAKE_POWER * 1.5
		force = 0.0

	engine_force = force
	brake = brake_force

	var max_steer := lerpf(STEER_LOW, STEER_HIGH, clampf(kmh / 80.0, 0.0, 1.0)) * lerpf(0.85, 1.05, ss)
	# воланът се завърта с ограничена скорост (плавно … рязко); при скорост – още по-бавно
	var rate := lerpf(0.55, 2.2, ss) * lerpf(1.0, 0.6, clampf(kmh / 90.0, 0.0, 1.0))
	steer_value = move_toward(steer_value, steer_in * max_steer, delta * rate)
	steering = steer_value
	if steering_wheel != null:
		steering_wheel.basis = steering_base * Basis(Vector3.UP, steer_value * 7.0)
	throttle = gas
	_update_needles(kmh)
	_update_signals()

	brake_light_mat.emission_energy_multiplier = 3.0 if brake_force > 10.0 else 0.3


## Огледалата показват картина отзад (само при изглед от кабината – пести мощност)
func set_mirror_views(on: bool) -> void:
	if on == mirror_views or mirrors.is_empty():
		return
	mirror_views = on
	if on and mirror_cams.is_empty():
		for m in mirrors:
			var vp := SubViewport.new()
			vp.size = Vector2i(120, 384)
			vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
			var cam := Camera3D.new()
			cam.fov = 30.0
			cam.far = 700.0
			vp.add_child(cam)
			add_child(vp)
			var mat := StandardMaterial3D.new()
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.albedo_texture = vp.get_texture()
			mat.uv1_scale = Vector3(-1, 1, 1)         # огледален образ
			mat.uv1_offset = Vector3(1, 0, 0)
			mirror_cams.append([vp, cam, mat])
	for i in mirrors.size():
		var mi: MeshInstance3D = mirrors[i][0]
		var vp: SubViewport = mirror_cams[i][0] if mirror_cams.size() > i else null
		if on:
			vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
			mi.set_surface_override_material(0, mirror_cams[i][2])
		else:
			if vp != null:
				vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
			mi.set_surface_override_material(0, mirror_plain[i])


func _process(_delta: float) -> void:
	if not mirror_views:
		return
	for i in mirrors.size():
		var center: Vector3 = mirrors[i][1]
		var side: float = mirrors[i][2]
		var cam: Camera3D = mirror_cams[i][1]
		var from := global_transform * (center + Vector3(0, 0, -0.05))
		var to := global_transform * (center + Vector3(side * 1.1, -0.45, -14.0))
		cam.global_transform = Transform3D(Basis.looking_at(to - from, global_transform.basis.y), from)


## Разход: според изминатия път (повече с ремарке и при газ) + на празен ход
func _consume_fuel(delta: float, kmh: float, gas: float) -> void:
	if fuel <= 0.0:
		return
	var km := kmh / 3600.0 * delta
	var per_km := GD.FUEL_PER_KM_LOADED if has_trailer else GD.FUEL_PER_KM_EMPTY
	var use := km * per_km * fuel_k * (0.7 + 0.5 * gas) + GD.FUEL_IDLE_PER_MIN / 60.0 * delta
	fuel = maxf(0.0, fuel - use)


## Удар: рязка загуба на скорост, каквато спирачките не могат да дадат (>1.6 м/с за един кадър)
func _detect_impact(delta: float) -> void:
	var strength: float = hits.check(linear_velocity, delta)
	if strength > 0.0:
		damage = clampf(damage + strength * strength * 0.0015 + strength * 0.004, 0.0, 1.0)
		impact.emit(strength)


func left_on() -> bool:
	return blink_left or hazard


func right_on() -> bool:
	return blink_right or hazard


## Мигачи и клаксон: бутоните превключват, след завой мигачът сам се изключва (като в колата)
func _update_signals() -> void:
	if controlled:
		if Input.is_action_just_pressed("blink_left"):
			blink_left = not blink_left
			blink_right = false
			turn_armed = false
		if Input.is_action_just_pressed("blink_right"):
			blink_right = not blink_right
			blink_left = false
			turn_armed = false
		if Input.is_action_just_pressed("hazard"):
			hazard = not hazard
		horn = Input.is_action_pressed("horn")
	else:
		horn = false
	# автоматично изключване: воланът е завъртян в посоката на мигача и после се изправя
	var dir := 1.0 if blink_left else (-1.0 if blink_right else 0.0)
	if dir != 0.0:
		if steer_value * dir > 0.22:
			turn_armed = true
		elif turn_armed and absf(steer_value) < 0.04:
			blink_left = false
			blink_right = false
			turn_armed = false
	Blinkers.show(blink_nodes, left_on(), right_on())
