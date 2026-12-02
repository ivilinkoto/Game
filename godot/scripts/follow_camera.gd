extends Camera3D
## Камера зад камиона. Бутонът „Камера" (C) сменя разстоянието.
## Свободна камера: плъзгане с пръст (или с мишката) по празно място върти около камиона,
## два пръста приближават/отдалечават. Когато караш и не пипаш, камерата се връща зад камиона.

var target: Node3D
var mode := 0
var with_trailer := false
var docking := false          # близо до ремарке за закачане: поглед отгоре
var dock_blend := 0.0
var zoom := 1.0
const MODES := [Vector2(13.0, 5.0), Vector2(20.0, 8.5), Vector2(7.5, 3.2)]  # разстояние, височина
const CAB_MODE := 3                    # изглед от кабината (мястото на шофьора)
const CAB_EYE := Vector3(0.55, 1.9, 2.3)

# Свободна камера
const RETURN_DELAY := 2.5      # секунди без пипане, след които камерата се връща (ако караш)
var is_blocked: Callable       # (позиция) -> true, ако там има бутон
var yaw := 0.0                 # завъртане около камиона (радиани)
var pitch := 0.0               # наклон нагоре/надолу
var user_zoom := 1.0
var idle_time := 99.0
var touches := {}              # пръст -> позиция (само пръсти, започнали върху празно място)
var mouse_drag := false


func _ready() -> void:
	fov = 65.0
	far = 1500.0


## Пеша: камерата зад рамото; въртиш я с пръст, персонажът върви накъдето гледа камерата.
## yaw тук е абсолютният ъгъл около персонажа.
func _foot_view(delta: float) -> void:
	near = 0.05
	var dist := 3.6 * user_zoom
	var elev := clampf(0.26 + pitch, -0.2, 1.3)
	var dir := Vector3(sin(yaw), 0, cos(yaw))
	var pivot := target.global_position + Vector3.UP * 1.45
	var want := pivot + dir * cos(elev) * dist + Vector3.UP * sin(elev) * dist
	# да не влиза в стени
	var q := PhysicsRayQueryParameters3D.create(pivot, want)
	q.exclude = [target.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		want = pivot + (hit["position"] - pivot) * 0.9
	global_position = global_position.lerp(want, clampf(delta * 14.0, 0.0, 1.0))
	var side := -dir.cross(Vector3.UP).normalized() * 0.45     # леко отместване – „зад рамото“
	look_at(pivot + side, Vector3.UP)


## Камерата зад гърба на персонажа (при слизане)
func behind(facing: Vector3) -> void:
	yaw = atan2(-facing.x, -facing.z)
	pitch = 0.0
	user_zoom = 1.0


func next_mode() -> void:
	mode = (mode + 1) % (MODES.size() + 1)
	near = 0.05 if mode == CAB_MODE else 0.1
	yaw = 0.0
	pitch = 0.0
	user_zoom = 1.0


func _blocked(pos: Vector2) -> bool:
	return is_blocked.is_valid() and is_blocked.call(pos)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			if not _blocked(event.position):
				touches[event.index] = event.position
		else:
			touches.erase(event.index)
	elif event is InputEventScreenDrag:
		if not touches.has(event.index):
			return
		if touches.size() >= 2:
			# Два пръста: приближаване по промяната на разстоянието между тях
			var keys := touches.keys()
			var other: Vector2 = touches[keys[1] if keys[0] == event.index else keys[0]]
			var before: float = (touches[event.index] as Vector2).distance_to(other)
			var after: float = event.position.distance_to(other)
			if before > 10.0:
				user_zoom = clampf(user_zoom * before / maxf(after, 1.0), 0.5, 2.2)
		else:
			_rotate(event.relative)
		touches[event.index] = event.position
		idle_time = 0.0
	elif event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION:
		if event.button_index == MOUSE_BUTTON_LEFT or event.button_index == MOUSE_BUTTON_RIGHT:
			mouse_drag = event.pressed and not _blocked(event.position)
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
			user_zoom = clampf(user_zoom * 0.9, 0.5, 2.2)
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			user_zoom = clampf(user_zoom * 1.1, 0.5, 2.2)
	elif event is InputEventMouseMotion and mouse_drag and event.device != InputEvent.DEVICE_ID_EMULATION:
		_rotate(event.relative)


func _rotate(rel: Vector2) -> void:
	yaw = wrapf(yaw - rel.x * 0.008, -PI, PI)
	pitch = clampf(pitch + rel.y * 0.005, -0.35, 0.9)
	idle_time = 0.0


func _physics_process(delta: float) -> void:
	if target == null:
		return
	idle_time += delta
	var moving := true
	if target is RigidBody3D:
		moving = (target as RigidBody3D).linear_velocity.length() > 2.0
	elif "is_bike" in target:
		moving = absf(target.speed) > 1.5
	if idle_time > RETURN_DELAY and moving and touches.is_empty() and not mouse_drag and not (target is CharacterBody3D):
		var k := clampf(delta * 1.5, 0.0, 1.0)
		yaw = lerp_angle(yaw, 0.0, k)
		pitch = lerpf(pitch, 0.0, k)

	var on_bike := "is_bike" in target
	if target is CharacterBody3D and not on_bike:
		_foot_view(delta)
		return
	if on_bike and mode == CAB_MODE:
		mode = 0
	if mode == CAB_MODE:
		_cab_view()
		return
	var cfg: Vector2 = MODES[mode] * (0.38 if on_bike else 1.0)
	zoom = lerpf(zoom, 1.75 if with_trailer else 1.0, clampf(delta * 1.5, 0.0, 1.0))
	cfg = Vector2(cfg.x * zoom, cfg.y * (0.6 + 0.4 * zoom))
	var free := absf(yaw) > 0.05 or absf(pitch) > 0.05
	dock_blend = lerpf(dock_blend, 1.0 if docking and not free else 0.0, clampf(delta * 2.0, 0.0, 1.0))
	cfg = cfg.lerp(Vector2(9.0, 16.0), dock_blend)

	var back := target.global_transform.basis.z
	back.y = 0.0
	if back.length() < 0.01:
		back = Vector3.FORWARD
	back = back.normalized()
	# Сферични координати около камиона: ъгъл нагоре = основният + наклонът на играча
	var dist := Vector2(cfg.x, cfg.y).length() * user_zoom
	var elev := clampf(atan2(cfg.y, cfg.x) + pitch, 0.04, 1.45)
	var dir := (-back).rotated(Vector3.UP, yaw)
	var want := target.global_position + dir * cos(elev) * dist + Vector3.UP * sin(elev) * dist
	var follow := 4.0 if idle_time > 0.3 else 12.0      # при въртене – веднага, при каране – плавно
	global_position = global_position.lerp(want, clampf(delta * follow, 0.0, 1.0))
	var look_ahead := back * 4.0 * (1.0 - clampf(absf(yaw) / 1.2, 0.0, 1.0))
	look_at(target.global_position + Vector3.UP * 2.0 + look_ahead, Vector3.UP)


## Поглед от кабината: върви с камиона; с пръст може да се огледаш (до ~120° встрани)
func _cab_view() -> void:
	yaw = clampf(yaw, -2.1, 2.1)
	pitch = clampf(pitch, -0.5, 0.6)
	var b := target.global_transform.basis
	var look := b * Basis(Vector3.UP, PI - yaw) * Basis(Vector3.RIGHT, -pitch * 0.8 - 0.14)   # леко надолу към таблото
	global_transform = Transform3D(look.orthonormalized(), target.global_transform * CAB_EYE)
