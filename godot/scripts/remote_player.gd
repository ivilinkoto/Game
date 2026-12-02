extends Node3D
## Чужд играч в мултиплейъра: камион (и ремарке, ако кара такова) + името над кабината.
## Получава позиции от сървъра около 15 пъти в секунда и плавно ги следва.
## Не е симулирано превозно средство, а подвижно тяло (AnimatableBody3D) със същия вид.

const TruckScript := preload("res://scripts/truck.gd")
const TrailerScript := preload("res://scripts/trailer.gd")

var truck: AnimatableBody3D
var trailer: AnimatableBody3D
var trailer_mat: StandardMaterial3D
var head_mat: StandardMaterial3D
var paint_mat: StandardMaterial3D
var name_label: Sprite3D            # табелката с името и ранга (nameplate.gd)
var level := 0
var color := Color.WHITE
var player_name := ""
var model := "titan"

var t_pos := Vector3.ZERO
var engine: AudioStreamPlayer3D
var horn: AudioStreamPlayer3D
var flags := 0
var blink_nodes := []
var trailer_blink := []
const Blinkers := preload("res://scripts/blinkers.gd")
var est_speed := 0.0
var prev_pos := Vector3.ZERO
var t_rot := Quaternion.IDENTITY
var r_pos := Vector3.ZERO
var r_rot := Quaternion.IDENTITY
var has_trailer := false
var got_state := false
var local_truck: Node3D        # моят камион: докато сме един в друг, чуждият е „призрак“
var solid := false
var look := {}
var voice: AudioStreamPlayer3D
var voice_pb: AudioStreamGeneratorPlayback
var voice_until := 0.0
var person: Node3D             # персонажът, когато играчът е пеша
var on_foot := false
var rbike: Node3D               # колелото, когато играчът кара
var bike_wheel := 0.0
var f_pos := Vector3.ZERO
var f_yaw := 0.0
var f_speed := 0.0
const Character := preload("res://scripts/character.gd")


func setup(nick: String, paint: Color, p_level := 0) -> void:
	player_name = nick
	color = paint
	level = p_level


## Нов цвят (влезе в компания)
func set_color(c: Color) -> void:
	color = c
	if paint_mat != null:
		paint_mat.albedo_color = c


func set_level(l: int) -> void:
	level = l
	if name_label != null:
		name_label.set_level(l)


## Взима вида и колизиите от истинския камион/ремарке и ги слага в подвижно тяло
func _copy_body(src: Node) -> AnimatableBody3D:
	var body := AnimatableBody3D.new()
	body.sync_to_physics = false
	for child in src.get_children():
		if child is Label3D:
			continue
		if child is VehicleWheel3D:
			var holder := Node3D.new()
			holder.position = child.position
			for m in child.get_children():
				child.remove_child(m)
				holder.add_child(m)
			body.add_child(holder)
		elif child is Node3D:
			src.remove_child(child)
			body.add_child(child)
	return body


## Камионът (тялото без физика) за дадения модел
func _make_truck() -> AnimatableBody3D:
	var src: TruckScript = TruckScript.new(model)
	src.set_paint(color)
	head_mat = src.head_mat
	paint_mat = src.paint_mat
	blink_nodes = src.blink_nodes
	var body := _copy_body(src)
	src.free()
	return body


## Смяна на модела (купи си друг камион): звуците и табелката остават
func set_model(m: String) -> void:
	if m == model:
		return
	model = m
	if truck == null:
		return
	var old := truck
	truck = _make_truck()
	truck.transform = old.transform
	truck.visible = old.visible
	add_child(truck)
	_set_solid(truck, solid)
	for n in [engine, horn]:
		if n != null and n.get_parent() == old:
			n.reparent(truck, false)
	old.queue_free()


func _ready() -> void:
	truck = _make_truck()
	add_child(truck)
	_set_solid(truck, false)
	truck.visible = false

	name_label = preload("res://scripts/nameplate.gd").new()
	name_label.setup(player_name, level)
	add_child(name_label)
	# двигателят на другия камион – чува се отблизо (важно за конвоите)
	engine = AudioStreamPlayer3D.new()
	engine.stream = load("res://assets/audio/engine_1000_on.wav")
	engine.bus = "Engine"
	engine.unit_size = 9.0
	engine.max_distance = 160.0
	engine.attenuation_filter_cutoff_hz = 3000.0
	engine.volume_db = -6.0
	truck.add_child(engine)
	engine.play()
	horn = AudioStreamPlayer3D.new()
	horn.stream = load("res://assets/audio/truck_horn.wav")
	horn.bus = "SFX"
	horn.unit_size = 25.0
	horn.max_distance = 400.0
	truck.add_child(horn)


func _make_trailer(cargo_color: Color) -> void:
	var src: TrailerScript = TrailerScript.new()
	src.set_attached(true)
	trailer_mat = src.box_mat
	trailer_blink = src.blink_nodes
	trailer = _copy_body(src)
	src.free()
	trailer_mat.albedo_color = cargo_color
	add_child(trailer)
	_set_solid(trailer, solid)


## data: [x,y,z, qx,qy,qz,qw, has_trailer, x,y,z, qx,qy,qz,qw, r,g,b, фарове]
func apply_state(data: PackedFloat32Array) -> void:
	if data.size() < 19:
		return
	if head_mat != null:
		head_mat.emission_energy_multiplier = 5.0 if data[18] > 0.5 else 1.5
	flags = int(data[19]) if data.size() > 19 else 0
	var foot := data.size() > 24 and data[20] > 0.5
	var on_bike := data.size() > 24 and data[20] > 1.5
	if foot:
		f_pos = Vector3(data[21], data[22], data[23])
		f_yaw = data[24]
	if foot and person == null:
		person = Character.new()
		add_child(person)
		person.apply(look)
		person.global_position = f_pos
		person.rotation.y = f_yaw
	elif not foot and person != null:
		person.queue_free()
		person = null
		rbike = null
	on_foot = foot
	if person != null:
		if on_bike and rbike == null:
			rbike = load("res://models/bike/bike.glb").instantiate()
			for sb in rbike.find_children("*", "StaticBody3D", true, false):
				sb.queue_free()
			person.add_child(rbike)
		elif not on_bike and rbike != null:
			rbike.queue_free()
			rbike = null
	t_pos = Vector3(data[0], data[1], data[2])
	t_rot = Quaternion(data[3], data[4], data[5], data[6]).normalized()
	has_trailer = data[7] > 0.5
	r_pos = Vector3(data[8], data[9], data[10])
	r_rot = Quaternion(data[11], data[12], data[13], data[14]).normalized()
	var cargo_color := Color(data[15], data[16], data[17])
	var new_trailer := false
	if has_trailer and trailer == null:
		_make_trailer(cargo_color)
		new_trailer = true
	elif not has_trailer and trailer != null:
		trailer.queue_free()
		trailer = null
	elif trailer != null:
		trailer_mat.albedo_color = cargo_color
	if new_trailer:
		trailer.global_transform = Transform3D(Basis(r_rot), r_pos)
	if not got_state:
		# Първата позиция: директно, без плъзгане през цялата карта
		got_state = true
		truck.global_transform = Transform3D(Basis(t_rot), t_pos)
		truck.visible = true


## Скорост от последните две позиции – за оборотите на чуждия двигател
func _update_engine(delta: float) -> void:
	if engine == null:
		return
	var p := truck.global_position
	if delta > 0.0:
		est_speed = lerpf(est_speed, p.distance_to(prev_pos) / delta, clampf(delta * 3.0, 0.0, 1.0))
	prev_pos = p
	var kmh := est_speed * 3.6
	# приблизителни обороти: празен ход стоейки, „триъгълник“ по предавките при движение
	var rpm := 620.0 if kmh < 2.0 else 1000.0 + fmod(kmh, 14.0) / 14.0 * 600.0
	engine.pitch_scale = clampf(rpm / 1000.0, 0.5, 2.0)
	engine.volume_db = -8.0 + clampf(kmh / 60.0, 0.0, 1.0) * 4.0


func _set_solid(body: CollisionObject3D, on: bool) -> void:
	body.collision_layer = 1 if on else 0
	body.collision_mask = 1 if on else 0


func _physics_process(delta: float) -> void:
	if not got_state:
		return
	if not solid and local_truck != null and local_truck.global_position.distance_to(t_pos) > 12.0:
		solid = true
		_set_solid(truck, true)
		if trailer != null:
			_set_solid(trailer, true)
	var k := clampf(delta * 12.0, 0.0, 1.0)
	var tq := truck.global_transform.basis.get_rotation_quaternion().slerp(t_rot, k)
	truck.global_transform = Transform3D(Basis(tq), truck.global_position.lerp(t_pos, k))
	if trailer != null:
		var rq := trailer.global_transform.basis.get_rotation_quaternion().slerp(r_rot, k)
		trailer.global_transform = Transform3D(Basis(rq), trailer.global_position.lerp(r_pos, k))
	name_label.global_position = truck.global_position + Vector3(0, 4.9, 0)
	if person != null:
		var before := person.global_position
		person.global_position = before.lerp(f_pos, k)
		person.rotation.y = lerp_angle(person.rotation.y, f_yaw, k)
		f_speed = lerpf(f_speed, Vector2(person.global_position.x - before.x, person.global_position.z - before.z).length() / maxf(delta, 0.001), clampf(delta * 6.0, 0.0, 1.0))
		if rbike != null:
			# на колело: педалира според скоростта, колелата и курбелът се въртят
			var cad := clampf(f_speed / 4.7, 0.0, 2.5)
			if f_speed < 0.4:
				person.play("ride_stop", 1.0)
				rbike.rotation.z = lerpf(rbike.rotation.z, -0.12, clampf(delta * 5.0, 0.0, 1.0))
			else:
				person.play("ride", maxf(cad, 0.0001))
				rbike.rotation.z = lerpf(rbike.rotation.z, 0.0, clampf(delta * 5.0, 0.0, 1.0))
			bike_wheel += f_speed / 0.34 * delta
			for wn in ["WheelF", "WheelR"]:
				var w := rbike.find_child(wn, true, false) as Node3D
				if w:
					w.rotation.x = bike_wheel
			var cr := rbike.find_child("Crank", true, false) as Node3D
			if cr and person.anim and person.anim.current_animation == "ride":
				cr.rotation.x = person.anim.current_animation_position / person.anim.current_animation_length * TAU
		else:
			person.play_move(f_speed if f_speed > 0.3 else 0.0)
		name_label.global_position = person.global_position + Vector3(0, 2.2, 0)
	# гласът – от персонажа (пеша) или от кабината
	if voice != null:
		voice.global_position = person.global_position + Vector3(0, 1.6, 0) if person != null else truck.global_position + Vector3(0, 2.2, 0)
	var speaking := Time.get_ticks_msec() / 1000.0 < voice_until
	name_label.set_speaking(speaking)
	# вътре в сградите (под картата) – виждат се само хората в същото пространство
	if person != null:
		var cam := get_viewport().get_camera_3d()
		var near := cam == null or absf(person.global_position.y - cam.global_position.y) < 60.0
		person.visible = near
		name_label.visible = near
	else:
		name_label.visible = true
	_update_engine(delta)
	# мигачи (бит 0 – ляв, бит 1 – десен) и клаксон (бит 2)
	var bl := (flags & 1) != 0
	var br := (flags & 2) != 0
	Blinkers.show(blink_nodes, bl, br)
	if trailer != null:
		Blinkers.show(trailer_blink, bl, br)
	var honk := (flags & 4) != 0
	if honk and not horn.playing:
		horn.play()
	elif not honk and horn.playing:
		horn.stop()


func set_look(l: Dictionary) -> void:
	look = l
	if person != null:
		person.apply(look)


## Гласът на този играч (декодирани семпли, 12 kHz)
func play_voice(frames: PackedVector2Array) -> void:
	if voice == null:
		voice = AudioStreamPlayer3D.new()
		var gen := AudioStreamGenerator.new()
		gen.mix_rate = 12000.0
		gen.buffer_length = 0.4
		voice.stream = gen
		voice.bus = "Voice"
		voice.unit_size = 8.0
		voice.max_distance = 85.0
		voice.attenuation_filter_cutoff_hz = 9000.0
		add_child(voice)
	if not voice.playing:
		voice.play()
		voice_pb = voice.get_stream_playback()
	if voice_pb != null and voice_pb.can_push_buffer(frames.size()):
		voice_pb.push_buffer(frames)
	voice_until = Time.get_ticks_msec() / 1000.0 + 0.35
