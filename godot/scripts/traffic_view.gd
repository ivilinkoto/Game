extends Node3D
## Показва колите от симулацията (traffic_sim.gd). Данните идват на порции (от сървъра или
## от местната симулация) – между тях колите се движат плавно напред със своята скорост.
## Колите са подвижни тела: ако се удариш в тях, камионът поема щети.

const Sim := preload("res://scripts/traffic_sim.gd")
const SHOW_RADIUS := 550.0

var cars := {}                 # id -> {"node", "body", "wheels", "kind", "dir", "s", "lat", "v", "seen", ...}
var models := {}               # вид -> PackedScene
var paint_cache := {}          # "вид:цвят" -> материал
var head_mats := []            # фаровете на всички коли (общи по вид) – светят нощем
var night := 0.0
var blockers: Array = []       # точки по камиона и ремаркето на играча (подават се от играта)
var beams := []                # няколко истински фара (SpotLight) – за най-близките коли нощем
const BEAMS := 4


func _ready() -> void:
	Sim.ensure_path()
	for k in Sim.KINDS:
		models[k] = load("res://models/traffic/traffic_%s.glb" % k)
	for i in BEAMS:
		var l := SpotLight3D.new()
		l.light_color = Color(1.0, 0.95, 0.85)
		l.spot_range = 45.0
		l.spot_angle = 28.0
		l.spot_attenuation = 0.8
		l.light_energy = 3.0
		l.shadow_enabled = false
		l.visible = false
		add_child(l)
		beams.append(l)


## data: 6 числа на кола (виж traffic_sim.pack_near)
func apply(data: PackedFloat32Array) -> void:
	var now := Time.get_ticks_msec()
	var i := 0
	while i + 5 < data.size():
		var id := int(data[i])
		var kc := int(data[i + 1])
		var kind := kc / 100
		var color := kc % 100
		var c: Dictionary = cars.get(id, {})
		if c.is_empty() or c["kind"] != kind:
			if not c.is_empty():
				c["node"].queue_free()
			c = _make(kind, color)
			cars[id] = c
			c["s"] = data[i + 3]
			c["lat"] = data[i + 4]
		c["dir"] = int(data[i + 2])
		c["target_s"] = data[i + 3]
		c["target_lat"] = data[i + 4]
		c["v"] = absf(data[i + 5])
		c["braking"] = data[i + 5] < 0.0
		c["seen"] = now
		i += 6
	# колите, които вече не идват (далеч), изчезват
	for id in cars.keys():
		if now - int(cars[id]["seen"]) > 2500:
			cars[id]["node"].queue_free()
			cars.erase(id)


func _make(kind: int, color: int) -> Dictionary:
	var kname: String = Sim.KINDS[kind]
	var body := AnimatableBody3D.new()
	body.sync_to_physics = false
	var model: Node3D = models[kname].instantiate()
	body.add_child(model)
	add_child(body)
	var mesh: MeshInstance3D = model.get_node("Body")
	var aabb := mesh.get_aabb()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(aabb.size.x * 0.95, aabb.size.y * 0.8, aabb.size.z * 0.96)
	cs.shape = box
	cs.position = aabb.get_center() + Vector3(0, aabb.size.y * 0.05, 0)
	body.add_child(cs)
	var tail: StandardMaterial3D = null
	for si in mesh.mesh.get_surface_count():
		var m := mesh.mesh.surface_get_material(si) as StandardMaterial3D
		if m == null:
			continue
		match m.resource_name:
			"Paint":
				mesh.set_surface_override_material(si, _paint(kind, color, m))
			"CarTail":
				tail = m.duplicate()
				tail.emission_enabled = true
				tail.emission_energy_multiplier = 0.4
				mesh.set_surface_override_material(si, tail)
			"CarGlass":
				m.albedo_color = Color(0.03, 0.04, 0.05)
				m.metallic = 0.7
				m.roughness = 0.03
			"LampLens":
				m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				m.albedo_color = Color(0.9, 0.92, 0.95, 0.15)
				m.roughness = 0.02
			"CarBulb", "HeadLight", "DRL", "CarHead":
				if not head_mats.has(m):
					head_mats.append(m)
	var wheels := []
	for n in model.get_children():
		if String(n.name).begins_with("Wheel_"):
			wheels.append(n)
			for mi in n.find_children("*", "MeshInstance3D", true, false) + ([n] if n is MeshInstance3D else []):
				(mi as MeshInstance3D).visibility_range_end = 160.0      # далеч не се виждат – пестим от видеокартата
	# мека сянка под колата (тя „стъпва“ на пътя)
	var sh := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(aabb.size.x * 1.25, aabb.size.z * 1.12)
	q.orientation = PlaneMesh.FACE_Y
	sh.mesh = q
	sh.material_override = _shadow_mat()
	sh.position = Vector3(aabb.get_center().x, 0.02, aabb.get_center().z)
	sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(sh)
	body.visible = false
	return {"node": body, "kind": kind, "wheels": wheels, "wheel_r": 0.33 if kind < 5 else 0.48, "tail": tail,
		"dir": 1, "s": 0.0, "lat": 0.0, "target_s": 0.0, "target_lat": 0.0, "v": 0.0, "braking": false, "spin": 0.0,
		"seen": Time.get_ticks_msec()}


var shadow_mat: StandardMaterial3D


func _shadow_mat() -> StandardMaterial3D:
	if shadow_mat == null:
		var g := Gradient.new()
		g.colors = PackedColorArray([Color(0, 0, 0, 0.62), Color(0, 0, 0, 0.35), Color(0, 0, 0, 0.0)])
		g.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
		var gt := GradientTexture2D.new()
		gt.gradient = g
		gt.fill = GradientTexture2D.FILL_RADIAL
		gt.fill_from = Vector2(0.5, 0.5)
		gt.fill_to = Vector2(1.0, 0.5)
		gt.width = 64
		gt.height = 64
		shadow_mat = StandardMaterial3D.new()
		shadow_mat.albedo_texture = gt
		shadow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		shadow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		shadow_mat.render_priority = -1
	return shadow_mat


func _paint(kind: int, color: int, base: StandardMaterial3D) -> StandardMaterial3D:
	var key := "%d:%d" % [kind, color]
	if not paint_cache.has(key):
		var m: StandardMaterial3D = base.duplicate()
		m.albedo_color = Sim.COLORS[color]
		m.metallic = 0.25              # по-малко метал – иначе на сянка лакът изглежда черен
		m.roughness = 0.24
		m.metallic_specular = 0.6
		m.clearcoat_enabled = true
		m.clearcoat = 1.0
		m.clearcoat_roughness = 0.04
		paint_cache[key] = m
	return paint_cache[key]


func set_night(n: float) -> void:
	night = n
	for m in head_mats:
		m.emission_energy_multiplier = lerpf(0.6, 9.0, n)


func _physics_process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	var eye := cam.global_position if cam != null else Vector3.ZERO
	var nearest := []
	for id in cars:
		var c: Dictionary = cars[id]
		# напред със скоростта + плавно към последните данни
		# кола, която вече опира в камиона/ремаркето, спира (не го бута като булдозер)
		var hold := false
		for ob in blockers:
			var bp: Vector3 = (c["node"] as Node3D).global_position
			var rel := Vector3(ob.x - bp.x, 0, ob.z - bp.z)
			var fwd: Vector3 = (c["node"] as Node3D).global_transform.basis.z
			if rel.length() < 5.5 and rel.dot(fwd) > 0.0:
				hold = true
		if hold:
			c["target_s"] = c["s"]
			continue
		c["target_s"] = c["target_s"] + c["v"] * c["dir"] * delta
		var err: float = c["target_s"] - c["s"]
		if absf(err) > 40.0:
			c["s"] = c["target_s"]                       # обърнала в края или голямо закъснение
		else:
			c["s"] = c["s"] + c["v"] * c["dir"] * delta + err * clampf(delta * 3.0, 0.0, 1.0)
		c["lat"] = lerpf(c["lat"], c["target_lat"], clampf(delta * 3.0, 0.0, 1.0))
		var xf := Sim.car_transform(c["s"], c["dir"], c["lat"])
		var body: AnimatableBody3D = c["node"]
		var near := xf.origin.distance_to(eye) < SHOW_RADIUS
		body.visible = near
		if not near:
			continue
		body.global_transform = xf
		var de := xf.origin.distance_to(eye)
		if night > 0.3 and de < 160.0:
			nearest.append([de, xf, Sim.KIND_LENGTH[c["kind"]] * 0.5])
		# колелата
		c["spin"] = fmod(c["spin"] + c["v"] * delta / c["wheel_r"], TAU)
		for w: Node3D in c["wheels"]:
			w.rotation.x = c["spin"]
		if c["tail"] != null:
			c["tail"].emission_energy_multiplier = 3.5 if c["braking"] else lerpf(0.4, 2.2, night)
	# фаровете на най-близките коли осветяват пътя пред тях
	nearest.sort_custom(func(a, b): return a[0] < b[0])
	for i in BEAMS:
		var l: SpotLight3D = beams[i]
		l.visible = i < nearest.size()
		if l.visible:
			var t: Transform3D = nearest[i][1]
			# колите гледат към +Z, светлината – към -Z; лъчът е над пътя и леко надолу
			var half: float = nearest[i][2]
			l.global_transform = Transform3D(t.basis * Basis(Vector3.UP, PI) * Basis(Vector3.RIGHT, -0.1), t.origin + t.basis * Vector3(0, 0.75, half))
