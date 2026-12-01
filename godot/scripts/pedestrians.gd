extends Node3D
## Пешеходци по тротоарите на градовете и по краищата на селските улици.
##
## Всеки пешеходец обикаля по „кръг“ около една улица: по единия тротоар до края, пресича,
## връща се по другия и пресича отново. По пътя пресича и напречните улици на кръстовищата
## (там има пешеходни пътеки). Мястото му зависи само от общия часовник – затова всички
## играчи онлайн виждат едни и същи хора на едни и същи места, без нищо по мрежата.
## Спира, когато камионът е близо пред него или пресича пътя му.

const GD := preload("res://scripts/game_data.gd")
const MODELS := ["man_casual", "man_suit", "man_worker", "man_old", "man_young", "man_stripes",
	"woman_casual", "woman_suit", "woman_sport", "woman_young"]
const SHOW_DIST := 130.0
const MAX_SHOWN := 28
const SPACING := 55.0                 # средно разстояние между хората по маршрута

var routes := []                      # [PackedVector2Array (затворен), PackedFloat32Array (дължини), обща дължина]
var walkers := []                     # {route, phase, speed, model, delay, waiting}
var scenes := []
var pool := {}                        # модел -> [свободни възли]
var active := {}                      # пешеходец -> възел
var truck: Node3D
var trailer_fn: Callable              # () -> Node3D (закаченото ремарке или null)
var timer := 0.0
var rng := RandomNumberGenerator.new()
var fallen := []                      # [тяло, време на изчезване]
signal hit(strength: float)           # камионът блъсна човек (за звука)


func _ready() -> void:
	rng.seed = 1977
	for m in MODELS:
		scenes.append(load("res://models/people/person_%s.glb" % m))
		pool[m] = []
	_build_routes()


func _build_routes() -> void:
	var hw: PackedVector2Array = GD.all_roads()[0]["pts"]
	for rd in GD.all_roads():
		if rd["kind"] != "street":
			continue
		var pts: PackedVector2Array = rd["pts"]
		if pts.size() < 2:
			continue
		var village: bool = float(rd["w"]) < 9.5
		pts = _trim(pts, village, hw)
		if pts.size() < 2 or pts[0].distance_to(pts[pts.size() - 1]) < 30.0:
			continue
		var off: float = float(rd["w"]) / 2.0 + (1.8 if village else 2.0)
		var left := _offset(pts, off)
		var right := _offset(pts, -off)
		right.reverse()
		var loop := PackedVector2Array()
		loop.append_array(left)
		loop.append_array(right)
		loop.append(left[0])
		var cum := PackedFloat32Array([0.0])
		for i in loop.size() - 1:
			cum.append(cum[i] + loop[i].distance_to(loop[i + 1]))
		var total: float = cum[cum.size() - 1]
		routes.append([loop, cum, total])
		var n := maxi(2, int(total / SPACING * (0.5 if village else 1.0)))
		for k in n:
			walkers.append({"route": routes.size() - 1, "phase": rng.randf() * total,
				"speed": rng.randf_range(1.05, 1.55) * (1.0 if rng.randf() < 0.5 else -1.0),
				"model": rng.randi() % MODELS.size(), "delay": 0.0, "waiting": false, "pos": Vector2.ZERO})


## Само частта от улицата, където има тротоари: в града (не в полето до него)
## и далеч от магистралата – иначе хората вървят и пресичат по магистралата
func _trim(pts: PackedVector2Array, village: bool, hw: PackedVector2Array) -> PackedVector2Array:
	var dense := PackedVector2Array()
	for i in pts.size() - 1:
		var n := maxi(1, int(pts[i].distance_to(pts[i + 1]) / 4.0))
		for k in n:
			dense.append(pts[i].lerp(pts[i + 1], float(k) / n))
	dense.append(pts[pts.size() - 1])
	var best := PackedVector2Array()
	var cur := PackedVector2Array()
	for p in dense:
		var ok := GD._closest_on(hw, p).distance_to(p) > GD.HIGHWAY["w"] * 0.5 + 12.0
		if ok and not village:
			ok = false
			for c in GD.CITIES:
				var xs: Array = c["xs"]
				var zs: Array = c["zs"]
				if p.x > float(xs.min()) - 12.0 and p.x < float(xs.max()) + 12.0 and p.y > float(zs.min()) - 12.0 and p.y < float(zs.max()) + 12.0:
					ok = true
		if ok:
			cur.append(p)
		else:
			if cur.size() > best.size():
				best = cur
			cur = PackedVector2Array()
	if cur.size() > best.size():
		best = cur
	return best


func _offset(pts: PackedVector2Array, d: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in pts.size():
		var a: Vector2 = pts[maxi(i - 1, 0)]
		var b: Vector2 = pts[mini(i + 1, pts.size() - 1)]
		var t := (b - a).normalized()
		out.append(pts[i] + Vector2(-t.y, t.x) * d)
	return out


## Къде е пешеходецът в момента: [позиция, посока]
func _where(w: Dictionary, now: float) -> Array:
	var r: Array = routes[w["route"]]
	var loop: PackedVector2Array = r[0]
	var cum: PackedFloat32Array = r[1]
	var total: float = r[2]
	var s: float = fposmod(w["phase"] + (now - w["delay"]) * w["speed"], total)
	var lo := 0
	var hi := cum.size() - 1
	while hi - lo > 1:
		var mid := (lo + hi) >> 1
		if cum[mid] <= s:
			lo = mid
		else:
			hi = mid
	var seg := maxf(cum[hi] - cum[lo], 0.001)
	var p := loop[lo].lerp(loop[hi], (s - cum[lo]) / seg)
	var dir := (loop[hi] - loop[lo]).normalized() * signf(w["speed"])
	return [p, dir]


func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var now := Time.get_unix_time_from_system()
	var eye := Vector2(cam.global_position.x, cam.global_position.z)
	timer -= delta
	if timer <= 0.0:
		timer = 0.4
		_pick_visible(eye, now)
	var tp := Vector2.INF
	var tr_p := Vector2.INF
	if truck != null:
		tp = Vector2(truck.global_position.x, truck.global_position.z)
		var trl: Node3D = trailer_fn.call() if trailer_fn.is_valid() else null
		if trl != null:
			tr_p = Vector2(trl.global_position.x, trl.global_position.z)
	for wi in active.keys():
		var w: Dictionary = walkers[wi]
		var node: Node3D = active[wi]
		var at := _where(w, now)
		var p: Vector2 = at[0]
		var dir: Vector2 = at[1]
		if float(w.get("gone_until", 0.0)) > now:
			continue
		# удар: човекът е в контура на камиона/ремаркето, а те се движат
		if _hit_test(Vector3(p.x, 0.9, p.y)):
			_knock(wi, node)
			continue
		# камионът близо пред пешеходеца – чака (времето му „спира“)
		var blocked := false
		for q in [tp, tr_p]:
			if q == Vector2.INF:
				continue
			var rel: Vector2 = q - p
			if rel.length() < 9.0 and rel.dot(dir) > -2.0:
				blocked = true
		if blocked:
			w["delay"] = float(w["delay"]) + delta
		if blocked != w["waiting"]:
			w["waiting"] = blocked
			_anim(node, "idle" if blocked else "walk", absf(w["speed"]))
		node.global_position = Vector3(p.x, 0.07, p.y)
		node.rotation.y = atan2(dir.x, dir.y)


## Показваме само най-близките (до MAX_SHOWN), моделите се преизползват
func _pick_visible(eye: Vector2, now: float) -> void:
	var cand := []
	for wi in walkers.size():
		var w: Dictionary = walkers[wi]
		var p: Vector2 = _where(w, now)[0]
		var d := p.distance_to(eye)
		if d < SHOW_DIST and float(w.get("gone_until", 0.0)) < now:
			cand.append([d, wi])
	cand.sort_custom(func(a, b): return a[0] < b[0])
	var want := {}
	for k in mini(cand.size(), MAX_SHOWN):
		want[cand[k][1]] = true
	for wi in active.keys():
		if not want.has(wi):
			var node: Node3D = active[wi]
			node.visible = false
			pool[MODELS[walkers[wi]["model"]]].append(node)
			active.erase(wi)
	for wi in want:
		if active.has(wi):
			continue
		var w: Dictionary = walkers[wi]
		var m: String = MODELS[w["model"]]
		var node: Node3D
		if pool[m].is_empty():
			node = _make(w["model"])
		else:
			node = pool[m].pop_back()
		node.visible = true
		active[wi] = node
		w["waiting"] = false
		_anim(node, "walk", absf(w["speed"]))


func _make(model: int) -> Node3D:
	var node: Node3D = (scenes[model] as PackedScene).instantiate()
	add_child(node)
	for mi in node.find_children("*", "MeshInstance3D", true, false):
		var m3 := mi as MeshInstance3D
		var nm := String(m3.name).to_lower()
		m3.visibility_range_end = SHOW_DIST + 10.0
		if nm.begins_with("eye") or nm.begins_with("eyebrow") or nm.begins_with("eyelash"):
			m3.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if nm.begins_with("hair") or nm.begins_with("eyebrow") or nm.begins_with("eyelash"):
			for si in m3.mesh.get_surface_count():
				var mat := m3.mesh.surface_get_material(si) as StandardMaterial3D
				if mat != null:
					mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
					mat.alpha_scissor_threshold = 0.45
					mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return node


func _anim(node: Node3D, name: String, speed: float) -> void:
	var ap := node.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap == null:
		return
	var a := name
	if not ap.has_animation(a):
		for n in ap.get_animation_list():
			if String(n).begins_with(name):
				a = n
	if not ap.has_animation(a):
		return
	var anim := ap.get_animation(a)
	anim.loop_mode = Animation.LOOP_LINEAR
	ap.play(a, 0.25)
	ap.speed_scale = speed / 1.08 if name == "walk" else 1.0
	ap.seek(randf() * anim.length, true)



# ---------------------------------------------------------------- удар

## Дали точката е вътре в камиона или ремаркето (с малък запас) и те се движат
func _hit_test(p: Vector3) -> bool:
	var trl: Node3D = trailer_fn.call() if trailer_fn.is_valid() else null
	for b in [truck, trl]:
		if b == null:
			continue
		var body := b as RigidBody3D
		if body == null or body.linear_velocity.length() < 1.4:
			continue
		var local: Vector3 = b.global_transform.affine_inverse() * p
		var half := Vector3(1.55, 2.5, 4.1) if b == truck else Vector3(1.6, 2.5, 7.0)
		if absf(local.x) < half.x and absf(local.z) < half.z and local.y < half.y:
			return true
	return false


## Човекът става физическо тяло, което ударът изхвърля; пада отпуснат и после изчезва
func _knock(wi: int, node: Node3D) -> void:
	var w: Dictionary = walkers[wi]
	active.erase(wi)
	w["gone_until"] = Time.get_unix_time_from_system() + 45.0          # след малко – отново на маршрута
	var src: RigidBody3D = truck
	var trl: Node3D = trailer_fn.call() if trailer_fn.is_valid() else null
	if trl != null and trl.global_position.distance_to(node.global_position) < truck.global_position.distance_to(node.global_position):
		src = trl as RigidBody3D
	var v := src.linear_velocity
	var body := RigidBody3D.new()
	body.mass = 75.0
	body.physics_material_override = PhysicsMaterial.new()
	body.physics_material_override.friction = 0.9
	body.physics_material_override.bounce = 0.05
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.28
	cap.height = 1.7
	cs.shape = cap
	cs.position.y = 0.88
	body.add_child(cs)
	add_child(body)
	body.global_transform = node.global_transform
	node.get_parent().remove_child(node)
	body.add_child(node)
	node.transform = Transform3D()
	# изхвърляне: по посоката на камиона + встрани от него + малко нагоре
	var away: Vector3 = node.global_position - src.global_position
	away.y = 0
	away = away.normalized() if away.length() > 0.01 else Vector3.RIGHT
	body.linear_velocity = v * 0.75 + away * minf(v.length() * 0.35, 4.0) + Vector3(0, minf(1.2 + v.length() * 0.12, 3.5), 0)
	body.angular_velocity = Vector3(rng.randf_range(-3, 3), rng.randf_range(-2, 2), rng.randf_range(-3, 3))
	_anim(node, "fall", 1.0)
	var ap := node.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap != null and ap.has_animation(ap.current_animation):
		ap.get_animation(ap.current_animation).loop_mode = Animation.LOOP_NONE
		ap.seek(0.0, true)
	fallen.append([body, Time.get_ticks_msec() + 7000, w["model"], node])
	hit.emit(clampf(v.length() / 4.0, 0.5, 4.0))


func _physics_process(_delta: float) -> void:
	# паднали: след няколко секунди изчезват (моделът се връща за преизползване)
	var now := Time.get_ticks_msec()
	for k in range(fallen.size() - 1, -1, -1):
		var f: Array = fallen[k]
		if now > int(f[1]):
			var body: RigidBody3D = f[0]
			var node: Node3D = f[3]
			body.remove_child(node)
			add_child(node)
			node.visible = false
			pool[MODELS[f[2]]].append(node)
			body.queue_free()
			fallen.remove_at(k)
