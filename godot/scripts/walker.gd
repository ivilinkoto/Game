extends CharacterBody3D
## Играчът пеша: капсула с физика + персонажът (character.gd) с анимации.
## Посоката е спрямо камерата: напред = накъдето гледа камерата.

const Character := preload("res://scripts/character.gd")
const WALK := 1.7
const RUN := 4.6
const GRAVITY := 18.0

var body: Node3D                 # видимият персонаж
var controlled := true
var cam: Camera3D
var stick := Vector2.ZERO        # от екранния джойстик (x – надясно, y – напред)
var run_held := false            # бутон „тичай“ (екран) – иначе Shift
var speed := 0.0


func _ready() -> void:
	var shape := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.75
	shape.shape = cap
	shape.position.y = 0.875
	add_child(shape)
	floor_snap_length = 0.4
	floor_max_angle = deg_to_rad(50.0)
	body = Character.new()
	add_child(body)


func set_look(l: Dictionary) -> void:
	body.apply(l)


func _physics_process(delta: float) -> void:
	var input := Vector2.ZERO
	var running := false
	if controlled:
		input = Vector2(Input.get_axis("steer_left", "steer_right"), Input.get_axis("brake", "accelerate"))
		if stick.length() > 0.08:
			input = stick
		running = run_held or Input.is_key_pressed(KEY_SHIFT) or stick.length() > 0.92
	input = input.limit_length(1.0)
	var fwd := Vector3.FORWARD
	if cam != null:
		fwd = -cam.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length() > 0.01 else Vector3.FORWARD
	var right := fwd.cross(Vector3.UP)
	var want := (right * input.x + fwd * input.y)
	var top := RUN if running else WALK
	var hv := Vector3(velocity.x, 0, velocity.z)
	var target := want * top
	hv = hv.move_toward(target, (14.0 if want.length() > 0.05 else 18.0) * delta)
	velocity.x = hv.x
	velocity.z = hv.z
	if is_on_floor():
		velocity.y = -1.0
	else:
		velocity.y -= GRAVITY * delta
	move_and_slide()
	speed = Vector2(velocity.x, velocity.z).length()
	# персонажът се обръща накъдето върви (лицето му е към +Z)
	if speed > 0.2:
		var yaw := atan2(velocity.x, velocity.z)
		body.rotation.y = lerp_angle(body.rotation.y, yaw, clampf(delta * 10.0, 0.0, 1.0))
	if speed > 3.0:
		body.play("run", speed / 4.4)
	elif speed > 0.25:
		body.play("walk", clampf(speed / 1.45, 0.5, 1.6))
	else:
		body.play("idle")


func facing() -> Vector3:
	return Basis(Vector3.UP, body.rotation.y).z


## Слагане на място (при слизане от камиона)
func place(pos: Vector3, yaw: float) -> void:
	global_position = pos
	velocity = Vector3.ZERO
	body.rotation.y = yaw
