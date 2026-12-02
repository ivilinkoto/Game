extends Control
## Миникарта: пътищата около камиона, базите и целта. Върти се с посоката на камиона.

const GameData := preload("res://scripts/game_data.gd")
const MapIcons := preload("res://scripts/map_icons.gd")
const RADIUS_M := 450.0        # колко метра се виждат до ръба

var roads := []
var truck: Node3D
var heading_fn: Callable          # пеша: накъдето гледа камерата (иначе – накъдето е камионът)
var target := Vector3.INF
var route := PackedVector2Array()       # маршрутът до целта (от router.gd)
var size_px := 220.0


func _ready() -> void:
	roads = GameData.all_roads()
	custom_minimum_size = Vector2(size_px, size_px)
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
	queue_redraw()


func _to_map(p: Vector2, center: Vector2, rot: float) -> Vector2:
	var scale := (size_px / 2.0) / RADIUS_M
	return (p - center).rotated(rot) * scale + Vector2(size_px, size_px) / 2.0


## Точката по отсечката от вътрешната a към външната b, лежаща на окръжността
func _clip(a: Vector2, b: Vector2, c: Vector2, r: float) -> Vector2:
	var lo := 0.0
	var hi := 1.0
	for i in 12:
		var m := (lo + hi) / 2.0
		if a.lerp(b, m).distance_to(c) < r:
			lo = m
		else:
			hi = m
	return a.lerp(b, lo)


func _draw() -> void:
	if truck == null:
		return
	var r := size_px / 2.0
	var mid := Vector2(r, r)
	for k in 5:
		draw_circle(mid, r + 10.0 - k * 2.0, Color(0, 0, 0, 0.07))
	draw_circle(mid, r, Color(0.035, 0.05, 0.075, 0.86))
	draw_arc(mid, r * 0.5, 0, TAU, 48, Color(1, 1, 1, 0.04), 1.0, true)
	var center := Vector2(truck.global_position.x, truck.global_position.z)
	var fwd: Vector3 = heading_fn.call() if heading_fn.is_valid() else truck.global_transform.basis.z
	var rot := -PI / 2.0 - atan2(fwd.z, fwd.x)      # посоката на движение сочи нагоре
	var scale := r / RADIUS_M
	for road in roads:
		var pts: PackedVector2Array = road["pts"]
		var col := Color(0.95, 0.78, 0.35) if road["kind"] == "highway" else Color(0.75, 0.78, 0.82)
		var w: float = maxf(2.0, float(road["w"]) * scale * 1.4)
		var prev := Vector2.INF
		for p in pts:
			var q := _to_map(p, center, rot)
			if prev != Vector2.INF and (q.distance_to(mid) < r or prev.distance_to(mid) < r):
				var a := prev
				var b := q
				if a.distance_to(mid) > r - 2:
					a = _clip(b, a, mid, r - 2)
				if b.distance_to(mid) > r - 2:
					b = _clip(a, b, mid, r - 2)
				draw_line(a, b, col, w, true)
			prev = q
	# маршрутът: само частта пред камиона, отрязана по кръга
	if route.size() > 1:
		var i0 := 0
		var bd := INF
		for k in route.size():
			var dd := route[k].distance_squared_to(center)
			if dd < bd:
				bd = dd
				i0 = k
		var pts := PackedVector2Array([mid])
		for k in range(i0 + 1, route.size()):
			pts.append(_to_map(route[k], center, rot))
		for pass_i in 2:
			for k in pts.size() - 1:
				var a: Vector2 = pts[k]
				var b: Vector2 = pts[k + 1]
				if a.distance_to(mid) > r - 3 and b.distance_to(mid) > r - 3:
					continue
				if a.distance_to(mid) > r - 3:
					a = _clip(b, a, mid, r - 3)
				if b.distance_to(mid) > r - 3:
					b = _clip(a, b, mid, r - 3)
				if pass_i == 0:
					draw_line(a, b, Color(0.0, 0.1, 0.2, 0.7), 8.0, true)
				else:
					draw_line(a, b, Color(0.3, 0.8, 1.0), 4.5, true)
	for d in GameData.DEPOTS:
		var p: Vector3 = d["pos"]
		var q := _to_map(Vector2(p.x, p.z), center, rot)
		if q.distance_to(mid) < r - 6:
			MapIcons.depot(self, q, 7.0)
	for st in GameData.STATIONS:
		var sp: Vector3 = st["pos"]
		var q := _to_map(Vector2(sp.x, sp.z), center, rot)
		if q.distance_to(mid) > r - 8:
			q = mid + (q - mid).normalized() * (r - 8)        # на ръба, за да се знае посоката
		MapIcons.station(self, q, st["kind"], 9.0)
	for st in GameData.SERVICES:
		var sp: Vector3 = st["pos"]
		var q := _to_map(Vector2(sp.x, sp.z), center, rot)
		if q.distance_to(mid) > r - 8:
			q = mid + (q - mid).normalized() * (r - 8)        # на ръба, за да се знае посоката
		MapIcons.station(self, q, "service", 9.0)
	for po in GameData.POSTS:
		var pp: Vector3 = po["pos"]
		var q := _to_map(Vector2(pp.x, pp.z), center, rot)
		if q.distance_to(mid) > r - 8:
			q = mid + (q - mid).normalized() * (r - 8)
		MapIcons.post(self, q, 9.0)
	for pi in GameData.POLICE.size():
		var pp2 := GameData.police_world(pi, Vector3(-12.5, 0, 0))
		var q := _to_map(Vector2(pp2.x, pp2.z), center, rot)
		if q.distance_to(mid) < r - 8:
			MapIcons.police(self, q, 8.0)
	for dl in GameData.DEALERS:
		var dp: Vector3 = dl["pos"]
		var q := _to_map(Vector2(dp.x, dp.z), center, rot)
		if q.distance_to(mid) < r - 8:
			MapIcons.dealer(self, q, 9.0)
	var scp: Vector3 = GameData.SCHOOL["pos"]
	var sq := _to_map(Vector2(scp.x, scp.z), center, rot)
	if sq.distance_to(mid) < r - 8:
		MapIcons.school(self, sq, 9.0)
	for dm in GameData.DORMS:
		var dp: Vector3 = dm["pos"]
		var q := _to_map(Vector2(dp.x, dp.z), center, rot)
		if q.distance_to(mid) > r - 8:
			q = mid + (q - mid).normalized() * (r - 8)
		MapIcons.dorm(self, q, 9.0)
	if target != Vector3.INF:
		var q := _to_map(Vector2(target.x, target.z), center, rot)
		if q.distance_to(mid) > r - 10:
			q = mid + (q - mid).normalized() * (r - 10)
		draw_circle(q, 7, Color(1, 0.75, 0.15))
		draw_arc(q, 9, 0, TAU, 20, Color(0, 0, 0, 0.6), 2)
	# камионът в центъра: стрелка нагоре
	draw_colored_polygon(PackedVector2Array([mid + Vector2(0, -11), mid + Vector2(8, 8), mid + Vector2(0, 3), mid + Vector2(-8, 8)]), Color(1, 1, 1))
	draw_arc(mid, r - 1, 0, TAU, 64, Color(1, 1, 1, 0.18), 3, true)
	# север: оранжев знак по ръба
	var north := Vector2(0, -1).rotated(rot)
	var np := mid + north * (r - 1)
	draw_circle(np, 11, Color(0.035, 0.05, 0.075))
	draw_arc(np, 11, 0, TAU, 20, Color(1.0, 0.62, 0.16), 2.0, true)
	var nf := preload("res://scripts/ui_theme.gd").font(900, true)
	draw_string(nf, np + Vector2(-5.5, 5.5), "С", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(1.0, 0.62, 0.16))
