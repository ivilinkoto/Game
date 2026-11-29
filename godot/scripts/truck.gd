extends VehicleBody3D
## Камионът: шаси, кабина, 6 колела, управление с клавиатура или с бутоните на екрана.
## Напред е +Z на камиона.

const MAX_SPEED_KMH := 95.0
const REVERSE_KMH := 20.0
const ENGINE_POWER := 2600.0     # на всяко задвижващо колело (без ремарке)
const ENGINE_POWER_LOADED := 4200.0
const MAX_SPEED_LOADED_KMH := 85.0
const FIFTH_WHEEL := Vector3(0, 0.45, -2.2)  # седло (локално)
const MODEL := preload("res://models/tractor.glb")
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
var controlled := true            # false: камионът не слуша клавиатурата/бутоните (меню, чат)
var remote := false               # чужд камион в мултиплейъра: само се показва


func _init() -> void:
	mass = 2600.0
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, -0.2, 0.2)
	can_sleep = false

	# Кабина (висока), броня и ниска рама отзад, за да може седлото да мине под ремаркето
	_shape(Vector3(2.45, 2.65, 2.55), Vector3(0, 1.84, 2.475))
	_shape(Vector3(2.48, 0.72, 0.3), Vector3(0, 0.17, 3.62))
	_shape(Vector3(2.2, 0.6, 4.8), Vector3(0, 0.05, -1.2))

	_build_body()
	_add_wheel(Vector3(-1.1, 0.0, 2.5), true, false)
	_add_wheel(Vector3(1.1, 0.0, 2.5), true, false)
	_add_wheel(Vector3(-1.1, 0.0, -1.6), false, true)
	_add_wheel(Vector3(1.1, 0.0, -1.6), false, true)
	_add_wheel(Vector3(-1.1, 0.0, -2.9), false, true)
	_add_wheel(Vector3(1.1, 0.0, -2.9), false, true)


func _shape(size: Vector3, pos: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	cs.position = pos
	add_child(cs)


## Материал от модела с дадено име → собствено копие за този камион (за да сменяме цвета)
static func own_material(mi: MeshInstance3D, mat_name: String) -> StandardMaterial3D:
	for i in mi.mesh.get_surface_count():
		var m := mi.mesh.surface_get_material(i)
		if m != null and m.resource_name == mat_name:
			var copy: StandardMaterial3D = m.duplicate()
			mi.set_surface_override_material(i, copy)
			return copy
	return StandardMaterial3D.new()


func _build_body() -> void:
	var model := MODEL.instantiate()
	var body: MeshInstance3D = model.get_node("Body")
	model.remove_child(body)
	body.position = Vector3(0, BODY_Y, 0)
	add_child(body)
	paint_mat = own_material(body, "Paint")
	paint_mat.cull_mode = BaseMaterial3D.CULL_BACK     # отвътре кабината не закрива стъклата
	brake_light_mat = own_material(body, "TailLight")
	brake_light_mat.emission_energy_multiplier = 0.3
	head_mat = own_material(body, "HeadLight")
	# прозрачни стъкла (за изгледа от кабината и за интериора)
	var glass := own_material(body, "Glass")
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.albedo_color = Color(0.1, 0.14, 0.18, 0.3)
	glass.metallic = 0.4
	glass.roughness = 0.05
	for x in [-0.95, 0.95]:
		var l := SpotLight3D.new()
		l.position = Vector3(x, 0.75, 3.8)
		l.rotation_degrees = Vector3(-4, 180, 0)        # светлината сочи напред (+Z)
		l.spot_range = 70.0
		l.spot_angle = 32.0
		l.light_energy = 6.0
		l.light_color = Color(1.0, 0.95, 0.85)
		l.visible = false
		add_child(l)
		lamps.append(l)
	# волан: отделен възел, върти се с кормилото
	steering_wheel = model.get_node("SteeringWheel")
	model.remove_child(steering_wheel)
	steering_wheel.position.y += BODY_Y
	steering_base = steering_wheel.basis
	add_child(steering_wheel)
	# огледала: отделни повърхности, на които при изглед от кабината се показва картина отзад
	for mname in ["MirrorL", "MirrorR"]:
		if not model.has_node(mname):
			continue
		var mm: MeshInstance3D = model.get_node(mname)
		model.remove_child(mm)
		mm.position.y += BODY_Y
		add_child(mm)
		var aabb := mm.get_aabb()
		var center := mm.transform * aabb.get_center()
		mirrors.append([mm, center, signf(center.x)])
		mirror_plain.append(mm.get_surface_override_material(0))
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
	var v := forward_speed()
	var kmh := absf(v) * 3.6

	var force := 0.0
	var brake_force := 0.0
	if gas > 0.0:
		if v < -0.5:
			brake_force = BRAKE_POWER * gas          # движи се назад, натиснат газ -> спира
		elif kmh < (MAX_SPEED_LOADED_KMH if has_trailer else MAX_SPEED_KMH):
			force = (ENGINE_POWER_LOADED if has_trailer else ENGINE_POWER) * gas
	if brk > 0.0:
		if v > 0.5:
			brake_force = BRAKE_POWER * brk
		elif kmh < REVERSE_KMH:
			force = -(ENGINE_POWER_LOADED if has_trailer else ENGINE_POWER) * 0.6 * brk         # заден ход
	if gas == 0.0 and brk == 0.0:
		brake_force = 4.0                             # двигателна спирачка
	if not controlled or Input.is_action_pressed("handbrake"):
		brake_force = BRAKE_POWER * 1.5
		force = 0.0

	engine_force = force
	brake = brake_force

	var max_steer := lerpf(STEER_LOW, STEER_HIGH, clampf(kmh / 80.0, 0.0, 1.0))
	steer_value = move_toward(steer_value, steer_in * max_steer, delta * 1.8)
	steering = steer_value
	if steering_wheel != null:
		steering_wheel.basis = steering_base * Basis(Vector3.UP, steer_value * 7.0)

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
