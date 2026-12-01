extends RefCounted
## Маршрут по пътищата: граф от всички пътища (точки на всеки 8 м, свързани на кръстовищата),
## най-кратък път (A*) от камиона до целта. Ползва се за линията на миникартата и картата.

const GD := preload("res://scripts/game_data.gd")
const STEP := 8.0
const LINK := 10.0          # точки от различни пътища по-близо от това са свързани (кръстовище)

static var nodes := PackedVector2Array()
static var edges := []      # индекс -> [съседи]
static var cell := {}       # пространствена решетка: Vector2i -> [индекси]


static func _build() -> void:
	if not nodes.is_empty():
		return
	var road_of := PackedInt32Array()
	var ri := 0
	for rd in GD.all_roads():
		var pts: PackedVector2Array = rd["pts"]
		var prev := -1
		for i in pts.size() - 1:
			var a: Vector2 = pts[i]
			var b: Vector2 = pts[i + 1]
			var n := maxi(1, int(ceil(a.distance_to(b) / STEP)))
			for k in n:
				var idx := _add(a.lerp(b, float(k) / n))
				road_of.append(ri)
				if prev >= 0:
					_link(prev, idx)
				prev = idx
		var last := _add(pts[pts.size() - 1])
		road_of.append(ri)
		if prev >= 0:
			_link(prev, last)
		ri += 1
	# кръстовища: точки от различни пътища, които са близо една до друга
	for i in nodes.size():
		for j in _near(nodes[i], LINK):
			if j > i and road_of[j] != road_of[i] and not (j in edges[i]):
				_link(i, j)


static func _add(p: Vector2) -> int:
	nodes.append(p)
	edges.append([])
	var key := Vector2i(int(floor(p.x / 20.0)), int(floor(p.y / 20.0)))
	if not cell.has(key):
		cell[key] = []
	cell[key].append(nodes.size() - 1)
	return nodes.size() - 1


static func _link(a: int, b: int) -> void:
	edges[a].append(b)
	edges[b].append(a)


static func _near(p: Vector2, r: float) -> Array:
	var out := []
	var k0 := Vector2i(int(floor((p.x - r) / 20.0)), int(floor((p.y - r) / 20.0)))
	var k1 := Vector2i(int(floor((p.x + r) / 20.0)), int(floor((p.y + r) / 20.0)))
	for x in range(k0.x, k1.x + 1):
		for y in range(k0.y, k1.y + 1):
			for i in cell.get(Vector2i(x, y), []):
				if nodes[i].distance_to(p) <= r:
					out.append(i)
	return out


static func _nearest(p: Vector2) -> int:
	for r in [30.0, 80.0, 200.0, 600.0, 3000.0]:
		var best := -1
		var bd := INF
		for i in _near(p, r):
			var d := nodes[i].distance_squared_to(p)
			if d < bd:
				bd = d
				best = i
		if best >= 0:
			return best
	return 0


## Път от from до to (по пътищата). Връща точките (започва от from, свършва в to).
static func route(from: Vector2, to: Vector2) -> PackedVector2Array:
	_build()
	var s := _nearest(from)
	var g := _nearest(to)
	var came := {}
	var cost := {s: 0.0}
	var open := [[nodes[s].distance_to(nodes[g]), s]]
	var done := {}
	while not open.is_empty():
		# най-малката оценка (списъкът е малък – линейно търсене е достатъчно бързо)
		var bi := 0
		for k in open.size():
			if open[k][0] < open[bi][0]:
				bi = k
		var cur: int = open[bi][1]
		open.remove_at(bi)
		if cur == g:
			break
		if done.has(cur):
			continue
		done[cur] = true
		for nb in edges[cur]:
			var c: float = cost[cur] + nodes[cur].distance_to(nodes[nb])
			if c < cost.get(nb, INF):
				cost[nb] = c
				came[nb] = cur
				open.append([c + nodes[nb].distance_to(nodes[g]), nb])
	var out := PackedVector2Array([to])
	var cur2 := g
	while came.has(cur2):
		out.append(nodes[cur2])
		cur2 = came[cur2]
	out.append(nodes[s])
	out.append(from)
	out.reverse()
	return out


## Колко е далеч точката p от маршрута (за преизчисляване при отклонение)
static func distance_to(path: PackedVector2Array, p: Vector2) -> float:
	if path.size() < 2:
		return INF
	return GD._closest_on(path, p).distance_to(p)
