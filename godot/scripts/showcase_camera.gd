extends Camera3D
## Кинематографична камера за главното меню: показва истинския свят зад менюто.
## Сменя кадри на ~9 секунди: колa по магистралата отстрани, полет над пътя, обикаляне около камиона.

const Sim := preload("res://scripts/traffic_sim.gd")

signal cut                                   # нов кадър (менюто прави кратко затъмнение)

var truck: Node3D
var traffic: Node3D                          # traffic_view – колите
var active := false
var shot := -1
var t := 0.0
var dur := 9.0
var s0 := 0.0                                # положение по пътя за полета
var car_id := -1
var side := 1.0
var rng := RandomNumberGenerator.new()


func _ready() -> void:
	rng.randomize()
	fov = 55.0
	far = 3000.0
	Sim.ensure_path()


func start() -> void:
	active = true
	current = true
	_next()


func stop() -> void:
	active = false
	current = false


func _next() -> void:
	shot = (shot + 1) % 3
	t = 0.0
	dur = 9.0
	side = -side
	match shot:
		0:  # полет ниско над магистралата
			s0 = rng.randf_range(400.0, Sim.total - 1400.0)
		1:  # кола отстрани
			car_id = _pick_car()
			if car_id < 0:
				shot = 2
		2:
			pass
	cut.emit()


func _pick_car() -> int:
	if traffic == null:
		return -1
	var ids := []
	for id in traffic.cars:
		var c: Dictionary = traffic.cars[id]
		if c["kind"] <= 4 or rng.randf() < 0.3:          # най-вече леки коли
			ids.append(id)
	return ids[rng.randi() % ids.size()] if not ids.is_empty() else -1


func _process(delta: float) -> void:
	if not active:
		return
	t += delta
	if t > dur:
		_next()
	var k := t / dur
	match shot:
		0:
			var s := s0 + t * 28.0
			var pd := Sim.path_at(s)
			var p: Vector2 = pd[0]
			var d: Vector2 = pd[1]
			var n := Vector2(-d.y, d.x)
			var pos := p + n * (side * 14.0)
			var look := Sim.path_at(s + 120.0)[0] as Vector2
			global_position = Vector3(pos.x, lerpf(9.0, 5.0, k), pos.y)
			look_at(Vector3(look.x, 1.5, look.y), Vector3.UP)
		1:
			var c: Dictionary = traffic.cars.get(car_id, {})
			if c.is_empty() or not is_instance_valid(c["node"]):
				_next()
				return
			var body: Node3D = c["node"]
			var b := body.global_transform.basis
			var cp := body.global_position
			# отпред-отстрани, бавно се плъзга назад покрай колата
			var off := b * Vector3(side * 3.6, 1.1, lerpf(7.0, -2.0, k))
			global_position = cp + off
			look_at(cp + Vector3(0, 0.7, 0) + b * Vector3(0, 0, 1.5), Vector3.UP)
		2:
			if truck == null:
				_next()
				return
			var a := t * 0.16 + side
			var r := 12.5
			var tp := truck.global_position
			global_position = tp + Vector3(cos(a) * r, 2.2 + sin(t * 0.3) * 0.6, sin(a) * r)
			look_at(tp + Vector3(0, 1.6, 0), Vector3.UP)
