extends CharacterBody3D
## Личното колело на играча. Аркадна физика (за телефон): педали (газ), спирачка, завиване
## според скоростта, накланяне в завоите, удар в препятствие го спира.
## Колелата, курбелът и кормилото се въртят; ездачът (персонажът) върти педалите в такт.

const MAX_SPEED := 7.2           # м/с ≈ 26 км/ч
const ACCEL := 2.6
const BRAKE := 5.5
const DRAG := 0.35
const WHEELBASE := 1.08
const MAX_STEER := 0.55
const WHEEL_R := 0.34
const CRANK_TRAVEL := 4.7        # метра на един оборот на курбела (предавка)
const GRAVITY := 18.0

var is_bike := true              # за камерата
var controlled := false
var speed := 0.0
var steer := 0.0
var yaw := 0.0
var lean := 0.0
var model: Node3D
var wheel_f: Node3D
var wheel_r: Node3D
var crank: Node3D
var bars: Node3D
var seat: Node3D                 # тук сяда персонажът
var rider: Node3D                # персонажът (character.gd), когато някой кара
var wheel_angle := 0.0
var crank_angle := 0.0
var pedaling := false
var steer_in_now := 0.0
const Lamps := preload("res://scripts/lamps.gd")
const STOP_TILT := 0.12          # спрял: наклон към стъпилия ляв крак (същото като в build_people.py)


func _ready() -> void:
	model = load("res://models/bike/bike.glb").instantiate()
	add_child(model)
	wheel_f = model.find_child("WheelF", true, false)
	wheel_r = model.find_child("WheelR", true, false)
	crank = model.find_child("Crank", true, false)
	bars = model.find_child("Bars", true, false)
	# собствена колизия (тази от модела е статично тяло – махаме я)
	for sb in model.find_children("*", "StaticBody3D", true, false):
		sb.queue_free()
	var cs := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.34                 # дъното на капсулата = долът на гумите (y = 0)
	shape.height = 1.7
	cs.shape = shape
	cs.rotation.x = PI / 2
	cs.position = Vector3(0, 0.34, 0.05)
	add_child(cs)
	seat = Node3D.new()
	model.add_child(seat)
	floor_snap_length = 0.5
	floor_max_angle = deg_to_rad(40.0)
	collision_layer = 1
	collision_mask = 1


func place(pos: Vector3, p_yaw: float) -> void:
	global_position = pos
	yaw = p_yaw
	rotation = Vector3(0, yaw, 0)
	velocity = Vector3.ZERO
	speed = 0.0


func forward() -> Vector3:
	return Basis(Vector3.UP, yaw).z


func _physics_process(delta: float) -> void:
	var gas := 0.0
	var brake := 0.0
	var steer_in := 0.0
	if controlled:
		gas = Input.get_action_strength("accelerate")
		brake = Input.get_action_strength("brake")
		steer_in = Input.get_axis("steer_right", "steer_left")
	pedaling = gas > 0.05
	steer_in_now = steer_in
	# скорост: педали, спирачка, съпротивление; назад – бавно (бутане с крака)
	if gas > 0.05:
		speed += ACCEL * gas * (1.0 - clampf(speed / MAX_SPEED, 0.0, 1.0)) * delta
	if brake > 0.05:
		if speed > 0.3:
			speed = maxf(0.0, speed - BRAKE * brake * delta)
		else:
			speed = maxf(-1.2, speed - 1.5 * brake * delta)
	speed -= signf(speed) * minf(absf(speed), DRAG * delta)
	# завиване: на място – рязко, при скорост – по-меко
	var max_st := MAX_STEER * lerpf(1.0, 0.35, clampf(absf(speed) / MAX_SPEED, 0.0, 1.0))
	steer = move_toward(steer, steer_in * max_st, delta * 2.5)
	yaw += speed / WHEELBASE * tan(steer) * delta
	var f := forward()
	velocity.x = f.x * speed
	velocity.z = f.z * speed
	if is_on_floor():
		velocity.y = -1.0
	else:
		velocity.y -= GRAVITY * delta
	move_and_slide()
	# удар в препятствие (стена, кола, стълб): спира
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		var n := c.get_normal()
		if Lamps.is_lamp(c.get_collider()) and absf(speed) > Lamps.BIKE_SPEED:
			get_tree().call_group.call_deferred("lamps_mgr", "knock", c.get_collider(), f * speed)
			speed *= 0.55
		elif absf(n.y) < 0.5 and Vector2(n.x, n.z).normalized().dot(Vector2(f.x, f.z) * signf(speed)) < -0.5:
			speed *= 0.2
	rotation = Vector3(0, yaw, 0)
	# вид: накланяне в завоя, въртене на колелата, курбела и кормилото
	var want_lean := -clampf(speed * speed / WHEELBASE * tan(steer) / 9.8, -0.45, 0.45) if rider != null else 0.12
	if rider != null and absf(speed) < 0.45 and not pedaling:
		want_lean = -STOP_TILT
	lean = lerpf(lean, want_lean, clampf(delta * 6.0, 0.0, 1.0))
	model.rotation.z = lean
	wheel_angle += speed / WHEEL_R * delta
	wheel_f.rotation.x = wheel_angle
	wheel_r.rotation.x = wheel_angle
	bars.rotation = Vector3(0, steer, 0)
	if rider != null:
		if absf(speed) < 0.45 and absf(steer_in_now) < 0.1 and not pedaling:
			# спрял: държи кормилото, левият крак на земята, колелото – леко наклонено към него
			rider.play("ride_stop", 1.0)
			crank_angle = deg_to_rad(120.0)
		else:
			var cadence := clampf(absf(speed) / CRANK_TRAVEL, 0.05, 2.5)     # оборота в секунда
			rider.play("ride", cadence if (pedaling or speed > 0.3) else 0.0001)
			if rider.anim != null and rider.anim.current_animation == "ride":
				# курбелът – точно в такт с краката от анимацията
				crank_angle = rider.anim.current_animation_position / rider.anim.current_animation_length * TAU
		crank.rotation.x = crank_angle


var cargo_box: MeshInstance3D


## Кашон с пратки в кошницата (когато пощальонът има пратки)
func set_cargo(on: bool) -> void:
	if cargo_box == null:
		cargo_box = MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.3, 0.18, 0.24)
		cargo_box.mesh = bm
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.66, 0.5, 0.32)
		m.roughness = 0.85
		cargo_box.material_override = m
		var bars_n := model.find_child("Bars", true, false) as Node3D
		bars_n.add_child(cargo_box)
		cargo_box.global_position = model.global_transform * Vector3(0, 0.89, 0.8)
	cargo_box.visible = on


func speed_kmh() -> float:
	return absf(speed) * 3.6


## Сяда персонажът (възелът character.gd се премества тук)
func mount(body: Node3D) -> void:
	rider = body
	body.reparent(seat, false)
	body.position = Vector3.ZERO
	body.rotation = Vector3.ZERO
	controlled = true


## Слиза: връща персонажа (вика се от играта, която го прибира обратно)
func dismount() -> Node3D:
	var b := rider
	rider = null
	controlled = false
	speed = 0.0
	return b
