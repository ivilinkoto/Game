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


func _ready() -> void:
	rng.seed = 1977
	for m in MODELS:
		scenes.append(load("res://models/people/person_%s.glb" % m))
		pool[m] = []
	_build_routes()


func _build_routes() -> void:
	for rd in GD.all_roads():
		if rd["kind"] != "street":
			continue
		var pts: PackedVector2Array = rd["pts"]
		if pts.size() < 2:
			continue
		var village: bool = float(rd["w"]) < 9.5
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
	for wi in active:
		var w: Dictionary = walkers[wi]
		var node: Node3D = active[wi]
		var at := _where(w, now)
		var p: Vector2 = at[0]
		var dir: Vector2 = at[1]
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
		if d < SHOW_DIST:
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
	ap.speed_scale = speed / 1.3 if name == "walk" else 1.0
	ap.seek(randf() * anim.length, true)
