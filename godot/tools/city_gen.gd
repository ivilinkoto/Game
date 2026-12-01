extends RefCounted
## Градове, предградия, села и декор за build_world.gd.
##
## Работи на две стъпки:
##  1) plan()  – преди терена: решава къде какво стои (за да се изравни земята под сградите)
##  2) build() – след терена: слага сградите и предметите като MultiMesh (бързо на таблета),
##     с цвят за всяка сграда, удари (кутии) и тротоари/паркинги.
##
## Кварталите са различни: център (сгради с магазини по периметъра), бизнес (кули), панелни
## комплекси (различни подредби), къщи с дворове и огради, стар град (Пловдив), паркове,
## промишлени и търговски зони, морски хотели (Бургас); около града – предградия с къщи.

const GD := preload("res://scripts/game_data.gd")
const CHUNK := 500.0
const BUILDINGS := ["panel9", "panel6", "panel12", "tower", "office", "shoprow", "oldhouse", "house_gable",
	"house_hip", "villa", "supermarket", "factory", "barn", "church", "hotel", "warehouse"]
const PROPS := ["tree_round", "tree_poplar", "tree_pine", "bush", "lamp", "traffic_light", "bus_stop",
	"billboard", "pylon", "turbine_tower", "hay_bale", "fence", "kiosk"]
const CARS := ["sedan", "hatch", "estate", "suv", "van"]

# цветове на фасадите
const PAL_PANEL := [Color(0.93, 0.88, 0.76), Color(0.86, 0.86, 0.84), Color(0.95, 0.9, 0.72), Color(0.88, 0.78, 0.72),
	Color(0.78, 0.84, 0.9), Color(0.9, 0.82, 0.62), Color(0.82, 0.86, 0.78)]
const PAL_HOUSE := [Color(0.98, 0.9, 0.72), Color(0.95, 0.82, 0.7), Color(0.92, 0.92, 0.88), Color(0.98, 0.86, 0.6),
	Color(0.85, 0.88, 0.78), Color(0.95, 0.78, 0.68), Color(0.9, 0.85, 0.8)]
const PAL_OLD := [Color(0.95, 0.75, 0.35), Color(0.55, 0.7, 0.9), Color(0.85, 0.45, 0.35), Color(0.6, 0.85, 0.7),
	Color(0.95, 0.6, 0.6), Color(0.98, 0.92, 0.75), Color(0.7, 0.6, 0.85)]
const PAL_CAR := [Color(0.92, 0.92, 0.9), Color(0.08, 0.08, 0.09), Color(0.62, 0.64, 0.66), Color(0.32, 0.34, 0.36),
	Color(0.12, 0.2, 0.42), Color(0.6, 0.08, 0.07), Color(0.15, 0.3, 0.2), Color(0.45, 0.3, 0.18)]
const PAL_LEAF := [Color(1, 1, 1), Color(0.85, 1.0, 0.8), Color(1.1, 1.05, 0.8), Color(0.75, 0.9, 0.75), Color(1.0, 0.95, 0.7)]

var w                                   # build_world.gd (терен, материали, пътища)
var rng := RandomNumberGenerator.new()
var assets := {}                         # име -> {"mesh", "size", "center"}
var items := []                          # [име, Vector2 позиция, ъгъл, Color, мащаб, удари?]
var stamps := []                         # [Vector2, радиус] – къде земята трябва да е равна
var pads := []                           # [вид, Rect2/точки] – тротоари, паркинги, площади
var roads := []
var blockers := []                       # [Vector2, радиус] – бази, бензиностанции (да не строим там)


func _init(builder) -> void:
	w = builder
	rng.seed = 4242
	roads = GD.all_roads()
	for d in GD.DEPOTS:
		var p: Vector3 = d["pos"]
		var dir: Vector3 = d["dir"]
		blockers.append([Vector2(p.x, p.z), 40.0])
		blockers.append([Vector2(p.x, p.z) - Vector2(dir.x, dir.z) * 46.0, 40.0])
	for s in GD.STATIONS:
		var p: Vector3 = s["pos"]
		blockers.append([Vector2(p.x, p.z), 50.0 if s["kind"] == "service" else 34.0])
	blockers.append([Vector2(2520, 690), 70.0])
	_load_assets()


# ================================================================ модели

func _load_assets() -> void:
	for n in BUILDINGS:
		_load_glb(n, "res://models/city/city_%s.glb" % n)
	for n in PROPS:
		_load_glb(n, "res://models/props/prop_%s.glb" % n)
	_load_glb("turbine_rotor", "res://models/props/prop_turbine_rotor.glb")
	for c in CARS:
		_load_glb("car_" + c, "res://models/traffic/traffic_%s.glb" % c)


## Целият модел (всички части с техните положения) – в една мрежа
func _load_glb(name: String, path: String) -> void:
	var scene: Node3D = (load(path) as PackedScene).instantiate()
	var am := ArrayMesh.new()
	var aabb := AABB()
	var first := true
	for mi in scene.find_children("*", "MeshInstance3D", true, false):
		var m: Mesh = (mi as MeshInstance3D).mesh
		var xf: Transform3D = _rel_xform(mi, scene)
		for si in m.get_surface_count():
			var arr := m.surface_get_arrays(si)
			var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			for k in verts.size():
				verts[k] = xf * verts[k]
			arr[Mesh.ARRAY_VERTEX] = verts
			if arr[Mesh.ARRAY_NORMAL] != null:
				var nr: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
				for k in nr.size():
					nr[k] = (xf.basis * nr[k]).normalized()
				arr[Mesh.ARRAY_NORMAL] = nr
			arr[Mesh.ARRAY_TANGENT] = null
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			am.surface_set_material(am.get_surface_count() - 1, _world_mat(m.surface_get_material(si)))
			var bb := AABB(verts[0], Vector3.ZERO)
			for v in verts:
				bb = bb.expand(v)
			aabb = bb if first else aabb.merge(bb)
			first = false
	scene.free()
	assets[name] = {"mesh": am, "size": aabb.size, "center": aabb.get_center(), "aabb": aabb}


func _rel_xform(n: Node3D, root: Node3D) -> Transform3D:
	var xf := Transform3D()
	var cur: Node = n
	while cur != root and cur is Node3D:
		xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf


## Материалът от Blender (по име) -> истински материал на света
func _world_mat(m: Material) -> Material:
	var n := m.resource_name.to_lower() if m != null else ""
	if w.mats.has(n):
		return w.mats[n]
	# колите: боята се оцветява за всяка кола, стъклата тъмни
	if n == "paint":
		return w.mats["car_paint"]
	if n == "carglass":
		return w.mats["car_glass"]
	return m


# ================================================================ план

func plan() -> void:
	for c in GD.CITIES:
		_plan_city(c)
	_plan_furniture()
	print("план на градовете: ", items.size(), " обекта")


func add(name: String, p: Vector2, rot: float, col := Color.WHITE, s := 1.0, collide := true) -> void:
	items.append([name, p, rot, col, s, collide])


## Дали на място p с радиус r може да се строи (не е на път, база или бензиностанция)
func free_at(p: Vector2, r: float, road_gap := 3.0) -> bool:
	for b in blockers:
		if p.distance_to(b[0]) < r + b[1]:
			return false
	for rd in roads:
		var q := GD._closest_on(rd["pts"], p)
		if q.distance_to(p) < r + float(rd["w"]) / 2.0 + road_gap:
			return false
	return true


## Сграда, обърната с лицето към посоката d (вектор в равнината XZ)
func building(name: String, p: Vector2, face: Vector2, col: Color, check := false) -> bool:
	var sz: Vector3 = assets[name]["size"]
	var r := Vector2(sz.x, sz.z).length() * 0.5
	if check and not free_at(p, r * 0.8):
		return false
	add(name, p, atan2(face.x, face.y), col)
	stamps.append([p, r + 4.0])
	return true


func _blocks(c: Dictionary) -> Array:
	var xs: Array = c["xs"]
	var zs: Array = c["zs"]
	var out := []
	for i in xs.size() - 1:
		for j in zs.size() - 1:
			var r := Rect2(float(xs[i]) + 10.0, float(zs[j]) + 10.0, float(xs[i + 1]) - float(xs[i]) - 20.0, float(zs[j + 1]) - float(zs[j]) - 20.0)
			if j == 0:
				r.position.y += 10.0          # по-далеч от магистралата
				r.size.y -= 10.0
			out.append([i, j, r])
	return out


func _plan_city(c: Dictionary) -> void:
	var kind: String = c["kind"]
	var styles := {}
	match kind:
		"sofia":
			styles = {Vector2i(0, 0): "retail", Vector2i(1, 0): "business", Vector2i(2, 0): "business",
				Vector2i(0, 1): "panel", Vector2i(1, 1): "cathedral", Vector2i(2, 1): "perimeter",
				Vector2i(0, 2): "panel", Vector2i(1, 2): "perimeter", Vector2i(2, 2): "panel"}
		"plovdiv":
			styles = {Vector2i(0, 0): "industrial", Vector2i(1, 0): "retail", Vector2i(2, 0): "panel",
				Vector2i(0, 1): "panel", Vector2i(1, 1): "perimeter", Vector2i(2, 1): "perimeter",
				Vector2i(0, 2): "panel", Vector2i(1, 2): "oldtown", Vector2i(2, 2): "oldtown",
				Vector2i(0, 3): "houses", Vector2i(1, 3): "park", Vector2i(2, 3): "panel"}
		"burgas":
			styles = {Vector2i(0, 0): "perimeter", Vector2i(1, 0): "seaside",
				Vector2i(0, 1): "panel", Vector2i(1, 1): "seaside",
				Vector2i(0, 2): "houses", Vector2i(1, 2): "park"}
	for b in _blocks(c):
		var st: String = styles.get(Vector2i(b[0], b[1]), "panel")
		var r: Rect2 = b[2]
		match st:
			"perimeter":
				_perimeter(r)
			"business":
				_business(r)
			"panel":
				_panels(r)
			"houses":
				_houses(r, PAL_HOUSE)
			"oldtown":
				_oldtown(r)
			"park":
				_park(r)
			"retail":
				_retail(r)
			"industrial":
				_industrial(r)
			"seaside":
				_seaside(r)
			"cathedral":
				_park(r, true)
	_suburbs(c)


# ---- видове квартали

func _perimeter(r: Rect2) -> void:
	pads.append(["paving", r.grow(1.0)])
	var sz: Vector3 = assets["shoprow"]["size"]
	var d := sz.z
	# север и юг – по цялата дължина, изток и запад – между тях
	for side in [Vector2(0, -1), Vector2(0, 1)]:
		var z := r.position.y + d / 2.0 if side.y < 0 else r.end.y - d / 2.0
		var x := r.position.x + sz.x / 2.0
		while x + sz.x / 2.0 <= r.end.x + 0.5:
			var nm := "shoprow" if rng.randf() < 0.8 else "office"
			building(nm, Vector2(x, z + (0.0 if nm == "shoprow" else side.y * (d - assets["office"]["size"].z) * -0.5)), side, _pick(PAL_PANEL))
			x += sz.x + rng.randf_range(0.5, 2.5)
	for side in [Vector2(-1, 0), Vector2(1, 0)]:
		var x2 := r.position.x + d / 2.0 if side.x < 0 else r.end.x - d / 2.0
		var z2 := r.position.y + d + sz.x / 2.0 + 3.0
		while z2 + sz.x / 2.0 <= r.end.y - d - 3.0:
			building("shoprow", Vector2(x2, z2), side, _pick(PAL_PANEL))
			z2 += sz.x + rng.randf_range(0.5, 2.0)
	# вътрешен двор: дървета
	for k in 6:
		add("tree_round", r.get_center() + Vector2(rng.randf_range(-20, 20), rng.randf_range(-15, 15)), rng.randf() * TAU, _pick(PAL_LEAF), rng.randf_range(0.8, 1.2), false)


func _business(r: Rect2) -> void:
	pads.append(["paving", r.grow(1.0)])
	var c := r.get_center()
	building("tower", c + Vector2(-r.size.x * 0.22, -r.size.y * 0.1), Vector2(0, -1), Color(1, 1, 1))
	if rng.randf() < 0.6:
		building("tower", c + Vector2(r.size.x * 0.25, r.size.y * 0.18), Vector2(0, -1), Color(1, 1, 1))
	else:
		building("office", c + Vector2(r.size.x * 0.22, r.size.y * 0.25), Vector2(1, 0), _pick(PAL_PANEL))
	building("office", c + Vector2(-r.size.x * 0.18, r.size.y * 0.3), Vector2(0, 1), _pick(PAL_PANEL))
	_parking(Rect2(c + Vector2(8, -r.size.y * 0.45), Vector2(r.size.x * 0.45, 26)))
	for k in 10:
		add("tree_round", c + Vector2(rng.randf_range(-45, 45), rng.randf_range(-10, 10)), rng.randf() * TAU, _pick(PAL_LEAF), rng.randf_range(0.7, 1.0), false)


func _panels(r: Rect2) -> void:
	var c := r.get_center()
	match rng.randi() % 4:
		0:  # два дълги блока, успоредни на улиците (север и юг)
			building("panel9", Vector2(c.x, r.position.y + 8), Vector2(0, -1), _pick(PAL_PANEL))
			building("panel9" if rng.randf() < 0.5 else "panel6", Vector2(c.x + rng.randf_range(-8, 8), r.end.y - 8), Vector2(0, 1), _pick(PAL_PANEL))
			_parking(Rect2(r.position.x + 6, c.y - 13, r.size.x * 0.55, 26))
		1:  # „Г“: блок по север и блок по запад
			building("panel9", Vector2(c.x + 12, r.position.y + 8), Vector2(0, -1), _pick(PAL_PANEL))
			building("panel6", Vector2(r.position.x + 8, c.y + 18), Vector2(-1, 0), _pick(PAL_PANEL))
			_parking(Rect2(c.x - 6, c.y + 4, 40, 26))
		2:  # три точкови блока (високи) в диагонал
			for k in 3:
				var p := r.position + r.size * Vector2(0.2 + k * 0.3, 0.22 + k * 0.28)
				building("panel12", p, Vector2(0, -1) if k != 1 else Vector2(1, 0), _pick(PAL_PANEL))
		3:  # блок по изток, нисък по юг, детска площадка (дървета)
			building("panel9", Vector2(r.end.x - 8, c.y - 4), Vector2(1, 0), _pick(PAL_PANEL))
			building("panel6", Vector2(c.x - 14, r.end.y - 8), Vector2(0, 1), _pick(PAL_PANEL))
			_parking(Rect2(r.position.x + 4, r.position.y + 4, 46, 24))
	# зеленина между блоковете
	for k in 12:
		var p := r.position + Vector2(rng.randf() * r.size.x, rng.randf() * r.size.y)
		add("tree_round" if rng.randf() < 0.8 else "tree_pine", p, rng.randf() * TAU, _pick(PAL_LEAF), rng.randf_range(0.8, 1.3), false)


func _houses(r: Rect2, pal: Array) -> void:
	# парцели по четирите страни на квартала; лицето – към улицата
	var lot := 21.0
	for side in [Vector2(0, -1), Vector2(0, 1), Vector2(-1, 0), Vector2(1, 0)]:
		var along := Vector2(1, 0) if side.y != 0 else Vector2(0, 1)
		var length := r.size.x if side.y != 0 else r.size.y - 2 * 24.0
		var start: Vector2
		if side.y < 0:
			start = Vector2(r.position.x, r.position.y)
		elif side.y > 0:
			start = Vector2(r.position.x, r.end.y)
		elif side.x < 0:
			start = Vector2(r.position.x, r.position.y + 24.0)
		else:
			start = Vector2(r.end.x, r.position.y + 24.0)
		var n := int(length / lot)
		for k in n:
			var edge := start + along * (lot * (k + 0.5) + (length - n * lot) / 2.0)
			_house_lot(edge, side, pal)


## Парцел с къща: ръбът на парцела до улицата е edge, улицата е в посока side
func _house_lot(edge: Vector2, side: Vector2, pal: Array) -> void:
	if rng.randf() < 0.1:
		return                                   # празно място
	var t := rng.randf()
	var nm := "house_gable" if t < 0.45 else ("house_hip" if t < 0.85 else "villa")
	var sz: Vector3 = assets[nm]["size"]
	var inward := -side
	var p := edge + inward * (4.0 + rng.randf_range(0.0, 3.0) + sz.z / 2.0) + Vector2(-side.y, side.x) * rng.randf_range(-1.5, 1.5)
	if not building(nm, p, side, _pick(pal), true):
		return
	# ограда по улицата (с празно място за вход)
	var along := Vector2(-side.y, side.x)
	for k in [-2, -1, 1, 2]:
		add("fence", edge + inward * 0.8 + along * (k * 4.0 - signf(k) * 2.0), atan2(along.x, along.y) + PI / 2.0, Color.WHITE, 1.0, false)
	# дървета в двора
	for k in rng.randi_range(1, 3):
		add("tree_round" if rng.randf() < 0.75 else "bush", p + inward * rng.randf_range(sz.z * 0.5 + 2, sz.z * 0.5 + 7) + along * rng.randf_range(-8, 8),
			rng.randf() * TAU, _pick(PAL_LEAF), rng.randf_range(0.6, 1.1), false)
	if rng.randf() < 0.35:
		_car(p + along * (sz.x * 0.5 + 3.0) + side * (sz.z * 0.5 - 2.5), atan2(side.x, side.y))


func _oldtown(r: Rect2) -> void:
	pads.append(["stone", r.grow(1.0)])
	var c := r.get_center()
	var step := 13.5
	var x := r.position.x + 6.0
	while x < r.end.x - 5.0:
		var z := r.position.y + 6.0
		while z < r.end.y - 5.0:
			var p := Vector2(x + rng.randf_range(-1.2, 1.2), z + rng.randf_range(-1.2, 1.2))
			if p.distance_to(c) > 14.0 and rng.randf() < 0.88:
				var face := Vector2(0, -1) if z < c.y else Vector2(0, 1)
				if absf(x - c.x) > absf(z - c.y) * 1.3:
					face = Vector2(-1, 0) if x < c.x else Vector2(1, 0)
				add("oldhouse", p, atan2(face.x, face.y) + rng.randf_range(-0.12, 0.12), _pick(PAL_OLD))
				stamps.append([p, 10.0])
			z += step
		x += step
	building("church", c, Vector2(0, 1), Color(0.96, 0.92, 0.84))


func _park(r: Rect2, cathedral := false) -> void:
	var c := r.get_center()
	pads.append(["paving", Rect2(c.x - 2.5, r.position.y, 5, r.size.y)])
	pads.append(["paving", Rect2(r.position.x, c.y - 2.5, r.size.x, 5)])
	for k in 45:
		var p := r.position + Vector2(rng.randf() * r.size.x, rng.randf() * r.size.y)
		if absf(p.x - c.x) < 5 or absf(p.y - c.y) < 5:
			continue
		if cathedral and p.distance_to(c) < 34.0:
			continue
		add(["tree_round", "tree_round", "tree_pine", "bush"][rng.randi() % 4], p, rng.randf() * TAU, _pick(PAL_LEAF), rng.randf_range(0.8, 1.4), false)
	if not cathedral:
		add("kiosk", c + Vector2(8, 8), 0.4, Color(0.95, 0.9, 0.8))
	for k in 4:
		add("lamp", c + Vector2(4, -30 + k * 20), PI, Color.WHITE, 0.6, false)


func _retail(r: Rect2) -> void:
	var c := r.get_center()
	building("supermarket", Vector2(c.x, r.position.y + 18), Vector2(0, 1), Color(1, 1, 1))
	_parking(Rect2(r.position.x + 6, r.position.y + 42, r.size.x - 12, r.size.y - 48))
	add("billboard", Vector2(r.end.x - 6, r.position.y + 4), PI * 0.5, _pick(PAL_OLD), 0.8)


func _industrial(r: Rect2) -> void:
	var c := r.get_center()
	pads.append(["concrete", r.grow(1.0)])
	building("factory", Vector2(c.x - 8, c.y - 12), Vector2(0, -1), Color(1, 1, 1))
	building("warehouse", Vector2(c.x - 20, r.end.y - 12), Vector2(0, 1), Color(1, 1, 1))
	_parking(Rect2(c.x + 12, r.end.y - 30, 34, 26))


func _seaside(r: Rect2) -> void:
	var c := r.get_center()
	# хотели с лице към морето (изток), на две редици
	for k in 2:
		building("hotel", Vector2(r.end.x - 12, r.position.y + 22 + k * 50), Vector2(1, 0), _pick([Color(1, 1, 1), Color(0.98, 0.95, 0.88), Color(0.92, 0.95, 1.0)]))
	building("shoprow", Vector2(r.position.x + 8, c.y), Vector2(-1, 0), _pick(PAL_PANEL))
	_parking(Rect2(r.position.x + 20, r.position.y + 4, 40, 24))
	for k in 14:
		add("tree_round", Vector2(rng.randf_range(r.position.x + 18, r.end.x - 30), rng.randf_range(r.position.y + 30, r.end.y - 4)), rng.randf() * TAU, _pick(PAL_LEAF), rng.randf_range(0.8, 1.2), false)


func _parking(r: Rect2) -> void:
	pads.append(["parking", r])
	var rows := int(r.size.y / 13.0)
	for row in rows:
		var z := r.position.y + 6.5 + row * 13.0
		var x := r.position.x + 2.0
		while x < r.end.x - 2.0:
			if rng.randf() < 0.62:
				_car(Vector2(x, z + (-2.6 if row % 2 == 0 else 2.6)), 0.0 if row % 2 == 0 else PI)
			x += 2.7


func _car(p: Vector2, rot: float) -> void:
	var k := rng.randi() % CARS.size()
	add("car_" + CARS[k], p, rot + rng.randf_range(-0.05, 0.05), _pick(PAL_CAR), 1.0, true)


# ---- предградия: къщи около града (неправилна граница)

func _suburbs(c: Dictionary) -> void:
	var xs: Array = c["xs"]
	var zs: Array = c["zs"]
	var x0 := float(xs[0])
	var x1 := float(xs[xs.size() - 1])
	var z0 := float(zs[0])
	var z1 := float(zs[zs.size() - 1])
	var pal: Array = PAL_HOUSE
	# по външната страна на крайните улици: запад, изток, юг (северът е към магистралата)
	var sides := [[Vector2(x0, z0), Vector2(x0, z1), Vector2(-1, 0)], [Vector2(x1, z0), Vector2(x1, z1), Vector2(1, 0)],
		[Vector2(x0, z1), Vector2(x1, z1), Vector2(0, 1)]]
	if c["kind"] == "burgas":
		sides.remove_at(1)                        # на изток е морето
	for s in sides:
		var a: Vector2 = s[0]
		var b: Vector2 = s[1]
		var out: Vector2 = s[2]
		var length := a.distance_to(b)
		var along := (b - a).normalized()
		var n := int(length / 22.0)
		for row in 2:
			for k in n:
				var t := (k + 0.5) / n
				var edge := a + along * length * t + out * (9.0 + row * 34.0)
				if row == 1 and rng.randf() < 0.45:
					continue
				if row == 0:
					_house_lot(edge, -out, pal)
				else:
					var nm := "house_gable" if rng.randf() < 0.6 else "house_hip"
					building(nm, edge + out * 6.0, out, _pick(pal), true)
		# в края – полета с бали сено и плевня
		if rng.randf() < 0.7:
			var fp := a.lerp(b, rng.randf_range(0.2, 0.8)) + out * 95.0
			if building("barn", fp, -out, Color(0.85, 0.78, 0.65), true):
				for k in 8:
					add("hay_bale", fp + out * rng.randf_range(15, 40) + along * rng.randf_range(-30, 30), rng.randf() * TAU, Color.WHITE, 1.0, false)


# ---- улично обзавеждане: лампи, дървета, светофари, спирки

func _plan_furniture() -> void:
	var junctions: PackedVector2Array = w.junctions
	for rd in roads:
		if rd["kind"] != "street":
			continue
		var pts: PackedVector2Array = rd["pts"]
		var acc := 0.0
		var next_at := 15.0
		for i in pts.size() - 1:
			var a: Vector2 = pts[i]
			var b: Vector2 = pts[i + 1]
			var seg := a.distance_to(b)
			var d := (b - a).normalized()
			var n := Vector2(-d.y, d.x)
			while next_at <= acc + seg:
				var p := a.lerp(b, (next_at - acc) / seg)
				var near_j := false
				for j in junctions:
					if j.distance_to(p) < 14.0:
						near_j = true
						break
				if not near_j:
					for side in [-1.0, 1.0]:
						var q: Vector2 = p + n * side * 7.0
						var to_road: Vector2 = -n * side
						add("lamp", q, atan2(-to_road.y, to_road.x) - PI / 2.0 + PI / 2.0, Color.WHITE, 1.0, false)
						if rng.randf() < 0.5:
							var tq: Vector2 = p + d * 12.0 + n * side * 7.5
							add("tree_round", tq, rng.randf() * TAU, _pick(PAL_LEAF), rng.randf_range(0.6, 0.85), false)
					if rng.randf() < 0.06:
						var side2 := 1.0 if rng.randf() < 0.5 else -1.0
						add("bus_stop", p + d * 6.0 + n * side2 * 7.6, atan2(-n.x * side2, -n.y * side2), Color.WHITE)
				next_at += 30.0
			acc += seg
	# светофари на кръстовищата в градовете
	for j in junctions:
		var in_city := false
		for c in GD.CITIES:
			var xs: Array = c["xs"]
			var zs: Array = c["zs"]
			if j.x >= float(xs[0]) - 1 and j.x <= float(xs[xs.size() - 1]) + 1 and j.y >= float(zs[0]) + 1 and j.y <= float(zs[zs.size() - 1]) + 1:
				in_city = true
		if in_city and rng.randf() < 0.7:
			for q in [Vector2(-6.5, -6.5), Vector2(6.5, 6.5)]:
				add("traffic_light", j + q, atan2(q.x, q.y), Color.WHITE, 1.0, false)


func _pick(a: Array):
	return a[rng.randi() % a.size()]


# ================================================================ изграждане

func build() -> void:
	_build_pads()
	var groups := {}
	for it in items:
		var p: Vector2 = it[1]
		var key := "%s|%d|%d" % [it[0], int(floor(p.x / CHUNK)), int(floor(p.y / CHUNK))]
		if not groups.has(key):
			groups[key] = []
		groups[key].append(it)
	var n_coll := 0
	for key in groups:
		var list: Array = groups[key]
		var name: String = list[0][0]
		var a: Dictionary = assets[name]
		var origin := Vector3((floor(list[0][1].x / CHUNK) + 0.5) * CHUNK, 0, (floor(list[0][1].y / CHUNK) + 0.5) * CHUNK)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = a["mesh"]
		mm.instance_count = list.size()
		for k in list.size():
			var it: Array = list[k]
			var p: Vector2 = it[1]
			var y: float = w.height_at(p.x, p.y)
			var s: float = it[4]
			var xf := Transform3D(Basis(Vector3.UP, it[2]).scaled(Vector3(s, s, s)), Vector3(p.x, y, p.y) - origin)
			mm.set_instance_transform(k, xf)
			mm.set_instance_color(k, it[3])
			if it[5]:
				_collider(a, Transform3D(xf.basis, xf.origin + origin))
				n_coll += 1
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "City_" + key.replace("|", "_").replace("-", "m")
		mmi.position = origin
		mmi.multimesh = mm
		mmi.visibility_range_end = _view_range(name)
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if a["size"].y > 3.0 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		w.wroot.add_child(mmi)
	print("градове: ", items.size(), " обекта в ", groups.size(), " групи, ", n_coll, " удара")


func _view_range(name: String) -> float:
	if name in ["tower", "panel9", "panel12", "hotel", "pylon", "turbine_tower", "factory"]:
		return 2600.0
	if name in ["panel6", "office", "shoprow", "supermarket", "church", "warehouse", "barn"]:
		return 1500.0
	if name.begins_with("car_") or name in ["fence", "bush", "hay_bale", "kiosk", "bus_stop", "traffic_light"]:
		return 350.0
	if name == "lamp":
		return 500.0
	return 900.0


func _collider(a: Dictionary, xf: Transform3D) -> void:
	var aabb: AABB = a["aabb"]
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = aabb.size * Vector3(0.96, 1.0, 0.96)
	cs.shape = bs
	cs.transform = Transform3D(xf.basis, xf * aabb.get_center())
	w.city_body.add_child(cs)


## Тротоари (по градските улици), площади, паркинги, калдъръм
func _build_pads() -> void:
	var sts := {}
	for k in ["paving", "parking", "concrete", "stone"]:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		sts[k] = st
	var lines := SurfaceTool.new()
	lines.begin(Mesh.PRIMITIVE_TRIANGLES)
	var skip := func(p: Vector2) -> bool: return w._near_junction(p, 9.0)
	for rd in roads:
		if rd["kind"] == "street":
			for side in [-1.0, 1.0]:
				w._ribbon(sts["paving"], rd["pts"], side * 5.0, side * 9.0, 0.07, skip)
	for pd in pads:
		var r: Rect2 = pd[1]
		var y := 0.06 if pd[0] != "parking" else 0.065
		w._quad(sts[pd[0]], Vector3(r.position.x, y, r.end.y), Vector3(r.end.x, y, r.end.y), Vector3(r.end.x, y, r.position.y), Vector3(r.position.x, y, r.position.y), Vector3.UP)
		if pd[0] == "parking":
			var rows := int(r.size.y / 13.0)
			for row in rows:
				var z := r.position.y + 6.5 + row * 13.0
				var x := r.position.x + 0.65
				while x < r.end.x:
					w._quad(lines, Vector3(x - 0.06, 0.08, z + 5.0), Vector3(x + 0.06, 0.08, z + 5.0), Vector3(x + 0.06, 0.08, z - 5.0), Vector3(x - 0.06, 0.08, z - 5.0), Vector3.UP)
					x += 2.7
	w._mesh_node("Sidewalks", sts["paving"], "paving")
	w._mesh_node("Parking", sts["parking"], "asphalt_dark")
	w._mesh_node("Yards", sts["concrete"], "concrete")
	w._mesh_node("Cobbles", sts["stone"], "cobble")
	w._mesh_node("ParkingLines", lines, "marking")
