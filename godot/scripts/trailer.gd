extends VehicleBody3D
## Полуремарке с контейнер. Отпред има шворц (KINGPIN), който се закачва за седлото на влекача.
## Когато е откачено, стои на опорните крака.

const KINGPIN := Vector3(0, 0.49, 5.0)   # локално
const LENGTH := 12.0
const MODEL := preload("res://models/trailer.glb")
const BODY_Y := -0.745        # моделът е със земята на y=0
const LEGS_UP := 0.55         # колко се прибират опорните крака

var cargo := 0
var from_depot := -1
var to_depot := -1
var pay := 0
var delivered := false
var offer_id := -1           # онлайн: номерът на поръчката на сървъра
var confirmed := false       # онлайн: сървърът потвърди, че поръчката е моя
var cargo_damage := 0.0      # 0..1 – намалява заплащането

var legs_shape: CollisionShape3D
var legs_mesh: Node3D
var label: Label3D
var box_mat: StandardMaterial3D


func setup(cargo_index: int, color: Color, from_i: int, to_i: int, pay_amount: int, text: String) -> void:
	cargo = cargo_index
	from_depot = from_i
	to_depot = to_i
	pay = pay_amount
	box_mat.albedo_color = color
	label.text = text


var blink_nodes := []


func set_blink(left: bool, right: bool) -> void:
	preload("res://scripts/blinkers.gd").show(blink_nodes, left, right)


var _guard := {}
var hits := preload("res://scripts/impact_detector.gd").new()
const Lamps := preload("res://scripts/lamps.gd")
var attached_now := false
signal impact(strength: float)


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


## Удари по самото ремарке (само когато е закачено) – вредят на товара
func _physics_process(delta: float) -> void:
	var s: float = hits.check(linear_velocity, delta)
	if s > 0.0 and attached_now:
		impact.emit(s)


func _init() -> void:
	add_to_group("rig")
	contact_monitor = true            # за physics_guard: с какво се допира
	max_contacts_reported = 8
	mass = 3200.0
	can_sleep = false
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, 0.3, 0)

	var body := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(2.56, 2.76, LENGTH)
	body.shape = bs
	body.position = Vector3(0, 1.87, 0)
	add_child(body)

	legs_shape = CollisionShape3D.new()
	var ls := BoxShape3D.new()
	ls.size = Vector3(2.0, 1.24, 0.4)
	legs_shape.shape = ls
	legs_shape.position = Vector3(0, -0.13, 2.4)
	add_child(legs_shape)

	var model := MODEL.instantiate()
	var mesh: MeshInstance3D = model.get_node("Body")
	model.remove_child(mesh)
	mesh.owner = null
	mesh.position = Vector3(0, BODY_Y, 0)
	add_child(mesh)
	var TruckScript = preload("res://scripts/truck.gd")
	box_mat = TruckScript.own_material(mesh, "Cargo")
	box_mat.roughness = 0.45
	box_mat.metallic = 0.25
	var Pbr = preload("res://scripts/pbr.gd")
	Pbr.apply(TruckScript.own_material(mesh, "Alu"), "metal", 0.8, Color(1.25, 1.25, 1.27))
	Pbr.apply(TruckScript.own_material(mesh, "DarkMetal"), "metal", 0.8, Color(0.3, 0.3, 0.32))
	Pbr.apply(TruckScript.own_material(mesh, "Rubber"), "rubber", 0.4, Color(0.65, 0.65, 0.67))
	Pbr.apply(TruckScript.own_material(mesh, "Roof"), "metal", 1.5, Color(1.3, 1.3, 1.3))
	legs_mesh = model.get_node("Legs")
	model.remove_child(legs_mesh)
	legs_mesh.owner = null
	legs_mesh.position = Vector3(0, BODY_Y, 0)
	add_child(legs_mesh)
	blink_nodes = preload("res://scripts/blinkers.gd").attach(mesh, preload("res://scripts/blinkers.gd").TRAILER)
	var wheel_mesh: Mesh = model.get_node("WheelTrailer").mesh
	TruckScript.upgrade_wheel(wheel_mesh)
	model.free()

	for z in [-2.1, -3.4, -4.7]:
		for x in [-1.05, 1.05]:
			_add_wheel(Vector3(x, 0.0, z), wheel_mesh)

	label = Label3D.new()
	label.font_size = 96
	label.pixel_size = 0.02
	label.outline_size = 18
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position = Vector3(0, 6.0, 0)
	label.modulate = Color(1, 0.9, 0.5)
	label.visibility_range_begin = 22.0     # отблизо не закрива гледката
	label.visibility_range_end = 400.0
	add_child(label)


func _add_wheel(pos: Vector3, wheel_mesh: Mesh) -> void:
	var w := VehicleWheel3D.new()
	w.position = pos
	w.wheel_radius = 0.55
	w.wheel_rest_length = 0.3
	w.suspension_travel = 0.3
	w.suspension_stiffness = 50.0
	w.suspension_max_force = 40000.0
	w.damping_compression = 1.8
	w.damping_relaxation = 2.6
	w.wheel_friction_slip = 3.0
	w.wheel_roll_influence = 0.03
	add_child(w)
	var mi := MeshInstance3D.new()
	mi.mesh = wheel_mesh
	if pos.x < 0:
		mi.rotation.y = PI
	w.add_child(mi)


func kingpin_global() -> Vector3:
	return global_transform * KINGPIN


func set_attached(on: bool) -> void:
	attached_now = on
	legs_shape.disabled = on
	legs_mesh.position.y = BODY_Y + (LEGS_UP if on else 0.0)      # краката се прибират
	label.visible = not on and not delivered


func speed_kmh() -> float:
	return linear_velocity.length() * 3.6
