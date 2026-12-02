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
var fields := []                         # [център, посока, размер, вид] – ниви
var pylons := []                         # [[позиция, ъгъл], ...] – по веригата на далекопровода
var turbines := []                       # [позиция, ъгъл]
var boards := []                         # [позиция, ъгъл, текст] – билбордове с реклами
const ADS := ["CARGO STATE", "Хотел „Морска звезда“", "Бургас 120 км", "Вкусна баница!", "Гуми ТРАКИЯ",
	"Мотел „Шофьор“ – 2 км", "Банка ЗЛАТЕН ЛЕВ", "Кафе по пътя", "Пловдив – град на тепетата", "Ремонт на камиони 24/7"]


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
	var scp: Vector3 = GD.SCHOOL["pos"]
	blockers.append([Vector2(scp.x, scp.z), 18.0])
	blockers.append([GD.SCHOOL_YARD.get_center(), 52.0])
	for dl in GD.DEALERS:
		var dp: Vector3 = dl["pos"]
		blockers.append([Vector2(dp.x, dp.z), 30.0])
		blockers.append([Vector2(dp.x - 34.0, dp.z), 18.0])
		blockers.append([Vector2(dp.x + 34.0, dp.z), 18.0])
	for po in GD.POSTS:
		var pp: Vector3 = po["pos"]
		blockers.append([Vector2(pp.x, pp.z), 18.0])
		blockers.append([Vector2(pp.x, pp.z) + Vector2(0, -18.0), 16.0])
	for dm in GD.DORMS:
		var p: Vector3 = dm["pos"]
		blockers.append([Vector2(p.x, p.z), 24.0])
		blockers.append([Vector2(p.x, p.z) + Vector2(0, -25.0), 22.0])
	for s in GD.SERVICES:
		var p: Vector3 = s["pos"]
		var d: Vector3 = s["dir"]
		blockers.append([Vector2(p.x, p.z), 30.0])
		blockers.append([Vector2(p.x, p.z) + Vector2(d.x, d.z) * 25.0, 26.0])
	_load_assets()


# ================================================================ модели

func _load_assets() -> void:
	for n in BUILDINGS:
		_load_glb(n, "res://models/city/city_%s.glb" % n)
	for n in PROPS:
		_load_glb(n, "res://models/props/prop_%s.glb" % n)
	_load_glb("turbine_rotor", "res://models/props/prop_turbine_rotor.glb")
	for c in CARS:
		_load_glb("car_" + c, "res://models/city/parked_%s.glb" % c)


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
	if name.begins_with("car_"):
		am = _merge_car(am)
	assets[name] = {"mesh": am, "size": aabb.size, "center": aabb.get_center(), "aabb": aabb}


## Паркираните коли: всички части в 3 материала (боя, тъмни, светли) – по-малко рисувания
func _merge_car(src: ArrayMesh) -> ArrayMesh:
	var groups := {"paint": SurfaceTool.new(), "dark": SurfaceTool.new(), "light": SurfaceTool.new()}
	for g in groups:
		(groups[g] as SurfaceTool).begin(Mesh.PRIMITIVE_TRIANGLES)
	var used := {}
	for si in src.get_surface_count():
		var m := src.surface_get_material(si)
		var mn := m.resource_name.to_lower() if m != null else ""
		var g := "dark"
		if m == w.mats["car_paint"]:
			g = "paint"
		elif mn in ["rimalu", "chrome", "carreflector", "carbulb", "drl", "plate", "mirror", "reverse", "lamplens"]:
			g = "light"
		(groups[g] as SurfaceTool).append_from(src, si, Transform3D())
		used[g] = true
	var out := ArrayMesh.new()
	var mats := {"paint": w.mats["car_paint"], "dark": w.mats["car_dark"], "light": w.mats["car_light"]}
	for g in ["paint", "dark", "light"]:
		if used.has(g):
			var st: SurfaceTool = groups[g]
			st.commit(out)
			out.surface_set_material(out.get_surface_count() - 1, mats[g])
	return out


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
	_plan_villages()
	_plan_furniture()
	_plan_countryside()
	_clear_roads()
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
		for d in GD.DORMS:
			var dp: Vector3 = d["pos"]
			if r.grow(10.0).has_point(Vector2(dp.x, dp.z)):
				st = "dorm"
		for d in GD.POSTS:
			var pp: Vector3 = d["pos"]
			if r.grow(10.0).has_point(Vector2(pp.x, pp.z)):
				st = "post"
		var sp: Vector3 = GD.SCHOOL["pos"]
		if r.grow(10.0).has_point(Vector2(sp.x, sp.z)):
			st = "school"
		for d in GD.DEALERS:
			var dp: Vector3 = d["pos"]
			if r.has_point(Vector2(dp.x, dp.z)):
				st = "dealer"
		match st:
			"dealer":
				_dealer_block(r)
			"school":
				_school_block(r)
			"post":
				_post_block(r)
			"dorm":
				_dorm_block(r)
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

## Автошкола: сградата (в играта), бетонен полигон за изпитите, пейки и дървета отстрани
func _school_block(r: Rect2) -> void:
	pads.append(["paving", Rect2(r.position.x - 1, r.position.y - 1, r.size.x + 2, 22)])
	var y: Rect2 = GD.SCHOOL_YARD
	pads.append(["concrete", Rect2(y.position.x, y.position.y, y.size.x, y.size.y)])
	for k in 6:
		for tp in [Vector2(r.position.x + 3.0, r.position.y + 25.0 + k * 13.0), Vector2(r.end.x - 3.0, r.position.y + 25.0 + k * 13.0)]:
			if not y.grow(3.0).has_point(tp):          # не върху полигона
				add("tree_round", tp, 0.0, _pick(PAL_LEAF), 1.0, false)
	for k in 3:
		add("lamp", Vector2(r.position.x + 20.0 + k * 30.0, r.position.y - 1.0), 0.0, Color.WHITE, 0.6, false)


## Автосалон: сградата и камионите (в играта), асфалтов паркинг отстрани, зеленина отзад
func _dealer_block(r: Rect2) -> void:
	# плочки навсякъде освен под шоурума (там е лъскавият под на сградата)
	var bp := Vector2.ZERO
	for d in GD.DEALERS:
		if r.has_point(Vector2(d["pos"].x, d["pos"].z)):
			bp = Vector2(d["pos"].x, d["pos"].z)
	var hole := Rect2(bp - Vector2(18.2, 11.2), Vector2(36.4, 22.4))
	var g := r.grow(1.0)
	pads.append(["paving", Rect2(g.position.x, g.position.y, g.size.x, hole.position.y - g.position.y)])
	pads.append(["paving", Rect2(g.position.x, hole.end.y, g.size.x, g.end.y - hole.end.y)])
	pads.append(["paving", Rect2(g.position.x, hole.position.y, hole.position.x - g.position.x, hole.size.y)])
	pads.append(["paving", Rect2(hole.end.x, hole.position.y, g.end.x - hole.end.x, hole.size.y)])
	pads.append(["parking", Rect2(r.position.x, r.position.y - 6.0, 30.0, 52.0)])
	pads.append(["parking", Rect2(r.end.x - 30.0, r.position.y - 6.0, 30.0, 52.0)])
	for k in 10:
		var p := Vector2(r.position.x + 6.0 + rng.randf() * (r.size.x - 12.0), r.position.y + 62.0 + rng.randf() * (r.size.y - 66.0))
		add(["tree_round", "bush", "tree_round"][rng.randi() % 3], p, rng.randf() * TAU, _pick(PAL_LEAF), rng.randf_range(0.8, 1.3), false)
	for k in 4:
		add("lamp", Vector2(r.position.x + 5.0 + k * 30.0, r.position.y - 1.0), 0.0, Color.WHITE, 0.6, false)


## Поща: сградата (модел, слага се в играта), паркинг отпред, градинка и магазинчета отзад
func _post_block(r: Rect2) -> void:
	var c := r.get_center()
	pads.append(["paving", r.grow(1.0)])
	pads.append(["parking", Rect2(c.x - 26.0, r.position.y - 6.0, 52.0, 21.0)])
	for side in [-1.0, 1.0]:
		for k in 3:
			_car(Vector2(c.x + side * (16.0 + k * 2.8), r.position.y + 6.0), 0.0)
	for k in 12:
		var p := Vector2(r.position.x + 6.0 + rng.randf() * (r.size.x - 12.0), r.position.y + 45.0 + rng.randf() * (r.size.y - 50.0))
		add(["tree_round", "bush", "tree_round"][rng.randi() % 3], p, rng.randf() * TAU, _pick(PAL_LEAF), rng.randf_range(0.8, 1.3), false)
	for k in 2:
		add("lamp", Vector2(c.x - 20.0 + k * 40.0, r.position.y + 1.0), 0.0, Color.WHITE, 0.6, false)


## Общежитие: сградата (модел, слага се в играта), паркинг пред нея към улицата, двор с дървета отзад
func _dorm_block(r: Rect2) -> void:
	var c := r.get_center()
	pads.append(["paving", r.grow(1.0)])
	pads.append(["parking", Rect2(c.x - 32.0, r.position.y - 6.0, 64.0, 32.0)])
	# двор отзад
	for k in 16:
		var p := Vector2(r.position.x + 6.0 + rng.randf() * (r.size.x - 12.0), r.position.y + 62.0 + rng.randf() * (r.size.y - 68.0))
		add(["tree_round", "tree_round", "bush"][rng.randi() % 3], p, rng.randf() * TAU, _pick(PAL_LEAF), rng.randf_range(0.8, 1.3), false)
	for k in 3:
		add("lamp", Vector2(c.x - 30.0 + k * 30.0, r.position.y + 1.0), 0.0, Color.WHITE, 0.6, false)
	for side in [-1.0, 1.0]:
		for k in 2:
			_car(Vector2(c.x + side * (26.0 + k * 2.8), r.position.y + 12.0), 0.0)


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


# ---- села: къщи по главната и напречната улица, църква на площада, стопански дворове

func _plan_villages() -> void:
	for v in GD.VILLAGES:
		var g := GD.village_geo(v)
		var c: Vector2 = g[0]
		var hit: Vector2 = g[1]
		var d := (c - hit).normalized()
		var n := Vector2(-d.y, d.x)
		# църква и площад в центъра
		building("church", c + n * 22.0 + d * 22.0, -n, Color(0.96, 0.93, 0.86), true)
		pads.append(["stone", Rect2(c - Vector2(9, 9), Vector2(18, 18))])
		add("kiosk", c - n * 13.0 + d * 12.0, atan2(n.x, n.y), _pick(PAL_HOUSE))
		# по главната улица (от 70 м до края) – от двете страни
		var t := 70.0
		var main_len := c.distance_to(hit) + 120.0
		while t < main_len:
			var p := hit + d * t
			if p.distance_to(c) > 16.0:
				for side in [-1.0, 1.0]:
					_house_lot(p + n * side * 6.5, -n * side, PAL_HOUSE)
			t += 22.0
		# по напречната улица
		var u := -110.0
		while u < 110.0:
			if absf(u) > 30.0:
				var p2 := c + n * u
				for side in [-1.0, 1.0]:
					_house_lot(p2 + d * side * 6.0, -d * side, PAL_HOUSE)
			u += 22.0
		# стопански дворове с плевни и бали в края на селото
		for k in 2:
			var fp := c + n * (150.0 if k == 0 else -150.0) + d * rng.randf_range(-40, 40)
			if building("barn", fp, -n if k == 0 else n, Color(0.85, 0.78, 0.65), true):
				for b in 10:
					add("hay_bale", fp + n * (k * -2 + 1) * rng.randf_range(16, 40) + d * rng.randf_range(-35, 35), rng.randf() * TAU, Color.WHITE, 1.0, false)
		# тополи по пътя към селото
		var q := 25.0
		while q < c.distance_to(hit) - 40.0:
			for side in [-1.0, 1.0]:
				add("tree_poplar", hit + d * q + n * side * 8.5, rng.randf() * TAU, _pick(PAL_LEAF), rng.randf_range(0.85, 1.15), false)
			q += 16.0


# ---- извън градовете: ниви, тополи покрай магистралата, далекопровод, ветропарк, билбордове

func _hw_frame(hw: PackedVector2Array, cum: PackedFloat32Array, s: float) -> Array:
	var i := 0
	while i < cum.size() - 2 and cum[i + 1] < s:
		i += 1
	var seg := maxf(cum[i + 1] - cum[i], 0.001)
	var p := hw[i].lerp(hw[i + 1], (s - cum[i]) / seg)
	var d := (hw[i + 1] - hw[i]).normalized()
	return [p, d, Vector2(-d.y, d.x)]


func _in_town(p: Vector2, margin: float) -> bool:
	for c in GD.CITIES:
		var xs: Array = c["xs"]
		var zs: Array = c["zs"]
		if p.x > float(xs[0]) - margin and p.x < float(xs[xs.size() - 1]) + margin and p.y > float(zs[0]) - margin and p.y < float(zs[zs.size() - 1]) + margin:
			return true
	for v in GD.VILLAGES:
		if p.distance_to(GD.village_geo(v)[0]) < 160.0 + margin:
			return true
	return false


func _plan_countryside() -> void:
	var hw: PackedVector2Array = roads[0]["pts"]
	var cum := PackedFloat32Array([0.0])
	for i in hw.size() - 1:
		cum.append(cum[i] + hw[i].distance_to(hw[i + 1]))
	var total := cum[cum.size() - 1]
	# ниви: правоъгълници покрай магистралата, от двете страни
	var s := 60.0
	while s < total - 60.0:
		var f := _hw_frame(hw, cum, s)
		for side in [-1.0, 1.0]:
			for ring in 3:
				var size := Vector2(rng.randf_range(90, 200), rng.randf_range(70, 160))
				var off := 40.0 + size.y * 0.5 + ring * 170.0 + rng.randf_range(0, 60)
				var c: Vector2 = f[0] + f[2] * side * off
				var r := size.length() * 0.5
				var ok := not _in_town(c, 40.0) and free_at(c, r * 0.75, 4.0) and c.x > GD.MAP_MIN.x + 100 and c.x < GD.SEA_X - 150
				for o in fields:
					if (o[0] as Vector2).distance_to(c) < r + (o[2] as Vector2).length() * 0.5 - 10.0:
						ok = false
				if ok:
					var kinds := ["soil", "wheat", "green", "wheat", "soil", "sunflower"]
					fields.append([c, f[1], size, kinds[rng.randi() % kinds.size()]])
					# редица тополи по края на някои ниви
					if rng.randf() < 0.35:
						var e: Vector2 = c - f[2] * side * size.y * 0.5
						var k := -size.x * 0.5
						while k < size.x * 0.5:
							add("tree_poplar", e + f[1] * k, rng.randf() * TAU, _pick(PAL_LEAF), rng.randf_range(0.9, 1.2), false)
							k += 14.0
		s += rng.randf_range(110, 170)
	# тополи покрай магистралата на отсечки
	s = 0.0
	while s < total:
		var on := rng.randf() < 0.4
		var end := s + rng.randf_range(150, 400)
		while s < end and s < total:
			var f := _hw_frame(hw, cum, s)
			if on:
				for side in [-1.0, 1.0]:
					var p: Vector2 = f[0] + f[2] * side * 22.0
					if not _in_town(p, 30.0) and free_at(p, 2.0, 8.0):
						add("tree_poplar", p, rng.randf() * TAU, _pick(PAL_LEAF), rng.randf_range(0.9, 1.25), false)
			s += 17.0
	# далекопровод: успоредно на магистралата, на север
	s = 30.0
	var chain := []
	while s < total:
		var f := _hw_frame(hw, cum, s)
		var p: Vector2 = f[0] - f[2] * 150.0
		if not _in_town(p, 50.0) and free_at(p, 8.0, 10.0) and p.x > GD.MAP_MIN.x + 60:
			chain.append([p, atan2(f[1].x, f[1].y)])
		else:
			if chain.size() > 1:
				pylons.append(chain)
			chain = []
		s += 260.0
	if chain.size() > 1:
		pylons.append(chain)
	for ch in pylons:
		for pl in ch:
			add("pylon", pl[0], pl[1], Color.WHITE, 1.0, true)
	# ветропарк на хълмовете северно от Бургас
	for k in 9:
		var p := Vector2(1950 + (k % 3) * 230 + rng.randf_range(-40, 40), -620 - int(k / 3) * 210 + rng.randf_range(-40, 40))
		if free_at(p, 10.0, 20.0):
			turbines.append([p, deg_to_rad(200.0)])
			add("turbine_tower", p, deg_to_rad(200.0), Color.WHITE, 1.0, true)
	# билбордове край магистралата, обърнати към идващите коли
	s = 300.0
	var ai := 0
	while s < total - 200.0:
		var f := _hw_frame(hw, cum, s)
		var side := 1.0 if ai % 2 == 0 else -1.0
		var p: Vector2 = f[0] + f[2] * side * 26.0
		if not _in_town(p, 10.0) and free_at(p, 7.0, 8.0):
			var face: Vector2 = -f[1] * side + -f[2] * side * 0.4
			var rot := atan2(face.x, face.y)
			add("billboard", p, rot, _pick(PAL_OLD), 1.0, true)
			boards.append([p, rot, ADS[ai % ADS.size()]])
			ai += 1
		s += rng.randf_range(450, 700)


# ---- нищо да не стои на пътя

## Махаме всеки обект, който застъпва път (сграда, дърво, ограда, лампа…)
func _clear_roads() -> void:
	var kept := []
	var removed := {}
	for it in items:
		var name: String = it[0]
		var p: Vector2 = it[1]
		var sz: Vector3 = assets[name]["size"] * float(it[4])
		var r: float
		if name in ["lamp", "traffic_light"]:
			r = 0.4
		elif name in ["tree_round", "tree_pine", "tree_poplar", "bush"]:
			r = 1.2 * float(it[4])
		elif name == "fence":
			r = 2.0
		else:
			r = minf(sz.x, sz.z) * 0.5                       # по-късата страна – сградите са успоредни на улиците
		var bad := false
		for rd in roads:
			if GD._closest_on(rd["pts"], p).distance_to(p) < float(rd["w"]) / 2.0 + r + 0.3:
				bad = true
				break
		if bad:
			removed[name] = int(removed.get(name, 0)) + 1
		else:
			kept.append(it)
	items = kept
	print("махнати от пътищата: ", removed)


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
	_build_fields()
	_build_wires()
	_build_turbines()
	_build_boards()
	var groups := {}
	for it in items:
		var p: Vector2 = it[1]
		var ch := _chunk(it[0])
		var key := "%s|%d|%d" % [it[0], int(floor(p.x / ch)), int(floor(p.y / ch))]
		if not groups.has(key):
			groups[key] = []
		groups[key].append(it)
	var n_coll := 0
	var lamps_root := Node3D.new()
	lamps_root.name = "Lamps"
	w.wroot.add_child(lamps_root)
	var n_trunks := 0
	var n_lamps := 0
	for key in groups:
		var list: Array = groups[key]
		var name: String = list[0][0]
		var a: Dictionary = assets[name]
		var ch := _chunk(name)
		var origin := Vector3((floor(list[0][1].x / ch) + 0.5) * ch, 0, (floor(list[0][1].y / ch) + 0.5) * ch)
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
			elif name in ["tree_round", "tree_pine", "tree_poplar"]:
				# дънерът – твърд (през дърветата не се минава)
				var cs := CollisionShape3D.new()
				var cyl := CylinderShape3D.new()
				cyl.radius = 0.22 * s
				cyl.height = 3.2 * s
				cs.shape = cyl
				cs.position = Vector3(p.x, y + 1.6 * s, p.y)
				w.city_body.add_child(cs)
				n_trunks += 1
			elif name == "lamp":
				# лампата – отделно тяло, което може да бъде съборено (lamps.gd)
				var lb := StaticBody3D.new()
				lb.name = "Lamp%d" % n_lamps
				var cs := CollisionShape3D.new()
				var cyl := CylinderShape3D.new()
				var hgt: float = (a["aabb"] as AABB).size.y * s
				cyl.radius = 0.14
				cyl.height = hgt
				cs.shape = cyl
				cs.position.y = hgt * 0.5
				lb.add_child(cs)
				lb.position = Vector3(p.x, y, p.y)
				lb.rotation.y = it[2]
				lb.set_meta("mm", "City_" + key.replace("|", "_").replace("-", "m"))
				lb.set_meta("idx", k)
				lamps_root.add_child(lb)
				n_lamps += 1
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "City_" + key.replace("|", "_").replace("-", "m")
		mmi.position = origin
		mmi.multimesh = mm
		mmi.visibility_range_end = _view_range(name)
		var shadow: bool = a["size"].y > 3.0 and not (name in ["lamp", "pylon", "traffic_light", "billboard", "tree_poplar", "kiosk", "bus_stop"])
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		w.wroot.add_child(mmi)
	print("градове: ", items.size(), " обекта в ", groups.size(), " групи, ", n_coll, " удара, ", n_trunks, " дънера, ", n_lamps, " лампи")


## Сградите – на големи парчета (видими отдалеч), дребните неща – на по-малки (изчезват отблизо)
func _chunk(name: String) -> float:
	if BUILDINGS.has(name) or name in ["turbine_tower", "pylon"]:
		return 1000.0
	return CHUNK


func _view_range(name: String) -> float:
	if name in ["tower", "panel9", "panel12", "hotel", "pylon", "turbine_tower", "factory"]:
		return 2200.0
	if name in ["panel6", "office", "shoprow", "supermarket", "church", "warehouse", "barn"]:
		return 1200.0
	if name in ["oldhouse", "house_gable", "house_hip", "villa", "tree_poplar"]:
		return 800.0
	if name.begins_with("car_") or name in ["fence", "bush", "hay_bale", "kiosk", "bus_stop", "traffic_light"]:
		return 220.0
	if name == "lamp":
		return 380.0
	return 600.0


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
	_zebras(lines)
	w._mesh_node("Sidewalks", sts["paving"], "paving")
	w._mesh_node("Parking", sts["parking"], "asphalt_dark")
	w._mesh_node("Yards", sts["concrete"], "concrete")
	w._mesh_node("Cobbles", sts["stone"], "cobble")
	w._mesh_node("ParkingLines", lines, "marking")



# ---- полета, проводници, ротори, реклами

func _build_fields() -> void:
	# само на полегат терен (по стръмен склон нивата изглежда странно)
	var flat := []
	for f in fields:
		var c: Vector2 = f[0]
		var ax: Vector2 = f[1]
		var ay := Vector2(-ax.y, ax.x)
		var size: Vector2 = f[2]
		var lo := INF
		var hi := -INF
		for i in 5:
			for j in 5:
				var q: Vector2 = c + ax * (i / 4.0 - 0.5) * size.x + ay * (j / 4.0 - 0.5) * size.y
				var h: float = w.height_at(q.x, q.y)
				lo = minf(lo, h)
				hi = maxf(hi, h)
		if hi - lo < 9.0:
			flat.append(f)
	print("ниви: ", flat.size(), " от ", fields.size())
	fields = flat
	var sts := {}
	for k in ["soil", "wheat", "green", "sunflower"]:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		sts[k] = st
	for f in fields:
		var c: Vector2 = f[0]
		var ax: Vector2 = f[1]
		var ay := Vector2(-ax.y, ax.x)
		var size: Vector2 = f[2]
		var nx := maxi(2, int(size.x / 10.0))
		var ny := maxi(2, int(size.y / 10.0))
		var P := func(i: int, j: int) -> Vector3:
			var q: Vector2 = c + ax * (float(i) / nx - 0.5) * size.x + ay * (float(j) / ny - 0.5) * size.y
			return Vector3(q.x, w.height_at(q.x, q.y) + 0.15, q.y)
		var st: SurfaceTool = sts[f[3]]
		for i in nx:
			for j in ny:
				var a: Vector3 = P.call(i, j)
				var b: Vector3 = P.call(i + 1, j)
				var cc: Vector3 = P.call(i + 1, j + 1)
				var d: Vector3 = P.call(i, j + 1)
				var nrm := (b - a).cross(d - a).normalized()
				if nrm.y < 0:
					nrm = -nrm
				for v in [a, b, cc, a, cc, d]:
					st.set_normal(nrm)
					st.add_vertex(v)
	for k in sts:
		var st: SurfaceTool = sts[k]
		st.index()
		w._mesh_node("Fields_" + k, st, "field_" + k)


func _build_wires() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var attach := [Vector3(-6.2, 18.3, 0), Vector3(6.2, 18.3, 0), Vector3(-4.2, 22.8, 0), Vector3(4.2, 22.8, 0)]
	for ch in pylons:
		for i in ch.size() - 1:
			var A: Array = ch[i]
			var B: Array = ch[i + 1]
			var xa := Transform3D(Basis(Vector3.UP, A[1]), Vector3(A[0].x, w.height_at(A[0].x, A[0].y), A[0].y))
			var xb := Transform3D(Basis(Vector3.UP, B[1]), Vector3(B[0].x, w.height_at(B[0].x, B[0].y), B[0].y))
			for at in attach:
				var p0: Vector3 = xa * at
				var p1: Vector3 = xb * at
				var prev := p0
				for k in range(1, 13):
					var t := k / 12.0
					var q := p0.lerp(p1, t) - Vector3(0, 4.0 * 4.0 * t * (1.0 - t), 0)      # провисване
					_wire_seg(st, prev, q, 0.035)
					prev = q
	w._mesh_node("PowerLines", st, "pdark")


func _wire_seg(st: SurfaceTool, a: Vector3, b: Vector3, r: float) -> void:
	var d := (b - a).normalized()
	var u := d.cross(Vector3.UP).normalized() * r
	var v := Vector3(0, r, 0)
	for off in [u, v]:
		for q in [a - off, a + off, b + off, a - off, b + off, b - off]:
			st.set_normal(Vector3.UP)
			st.add_vertex(q)


func _build_turbines() -> void:
	var holder := Node3D.new()
	holder.name = "WindRotors"
	w.wroot.add_child(holder)
	for tb in turbines:
		var p: Vector2 = tb[0]
		var b := Basis(Vector3.UP, tb[1])
		var mi := MeshInstance3D.new()
		mi.mesh = assets["turbine_rotor"]["mesh"]
		mi.transform = Transform3D(b, Vector3(p.x, w.height_at(p.x, p.y) + 79.5, p.y) + b * Vector3(0, 0, 2.7))
		mi.visibility_range_end = 2600.0
		holder.add_child(mi)


func _build_boards() -> void:
	for bd in boards:
		var p: Vector2 = bd[0]
		var b := Basis(Vector3.UP, bd[1])
		var pos := Vector3(p.x, w.height_at(p.x, p.y) + 7.5, p.y) + b * Vector3(0, 0, 0.12)
		var l: Label3D = w._label(bd[2], pos, 120, Color(0.08, 0.08, 0.1), false, bd[1])
		l.outline_size = 0
		l.pixel_size = 0.016
		l.visibility_range_end = 400.0
		# текстът трябва да се събере в табелото (12 × 3.4 м): на един ред или на два, с по-малък шрифт
		var font: Font = preload("res://scripts/ui_theme.gd").font(800)
		l.font = font
		var max_w := 10.6 / l.pixel_size
		var max_h := 2.9 / l.pixel_size
		var text: String = bd[2]
		var fs := 120
		var two := false
		while fs > 30:
			var w1 := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			if w1 <= max_w and fs * 1.25 <= max_h:
				break
			if w1 * 0.62 <= max_w and fs * 2.5 <= max_h:
				two = true
				break
			fs -= 4
		l.font_size = fs
		if two:
			l.width = max_w
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


## Дали точката е в нива (там не растат горски дървета)
func in_field(p: Vector2) -> bool:
	for f in fields:
		var c: Vector2 = f[0]
		var ax: Vector2 = f[1]
		var size: Vector2 = f[2]
		var q := p - c
		if absf(q.dot(ax)) < size.x * 0.5 + 3.0 and absf(q.dot(Vector2(-ax.y, ax.x))) < size.y * 0.5 + 3.0:
			return true
	return false


## Пешеходни пътеки на кръстовищата: там, където пешеходците пресичат (на 7 м от центъра)
func _zebras(st: SurfaceTool) -> void:
	var hw: PackedVector2Array = roads[0]["pts"]
	var n_z := 0
	for j in w.junctions:
		if GD._closest_on(hw, j).distance_to(j) < 20.0:
			continue                                       # не на магистралата
		for rd in roads:
			if rd["kind"] != "street":
				continue
			var pts: PackedVector2Array = rd["pts"]
			var q := GD._closest_on(pts, j)
			if q.distance_to(j) > 3.0:
				continue
			# посока на улицата при кръстовището
			var k := 0
			var bd := INF
			for i in pts.size() - 1:
				var dd := Geometry2D.get_closest_point_to_segment(j, pts[i], pts[i + 1]).distance_to(j)
				if dd < bd:
					bd = dd
					k = i
			var d := (pts[k + 1] - pts[k]).normalized()
			var n := Vector2(-d.y, d.x)
			var half: float = float(rd["w"]) / 2.0 - 0.4
			for side in [-1.0, 1.0]:
				var c: Vector2 = j + d * side * 7.0
				var x := -half + 0.25
				while x <= half - 0.25:
					var m: Vector2 = c + n * x
					var a0: Vector2 = m - d * 1.5 - n * 0.25
					var a1: Vector2 = m + d * 1.5 - n * 0.25
					var a2: Vector2 = m + d * 1.5 + n * 0.25
					var a3: Vector2 = m - d * 1.5 + n * 0.25
					w._quad(st, Vector3(a0.x, 0.06, a0.y), Vector3(a3.x, 0.06, a3.y), Vector3(a2.x, 0.06, a2.y), Vector3(a1.x, 0.06, a1.y), Vector3.UP)
					x += 1.0
				n_z += 1
	print("пешеходни пътеки: ", n_z)
