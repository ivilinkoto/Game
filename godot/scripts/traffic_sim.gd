extends RefCounted
## Симулация на движението по магистралата. Работи на сървъра (общо за всички играчи)
## или в играта при „сам“. Всяка кола се описва с положение по пътя (s, метри), посока,
## лента и скорост – затова се предава с няколко числа и всички виждат едно и също.
##
## Поведение: модел на интелигентния шофьор (IDM) – държи дистанция до колата/камиона отпред,
## изпреварва в лявата лента, когато е безопасно, връща се вдясно. В краищата на магистралата обръща.

const GameData := preload("res://scripts/game_data.gd")

const KINDS := ["sedan", "hatch", "estate", "suv", "van", "boxtruck", "coach"]
const KIND_WEIGHT := [24, 20, 12, 16, 12, 9, 5]
const KIND_LENGTH := [4.75, 4.12, 4.85, 4.7, 5.9, 7.6, 12.0]
const KIND_SPEED := [[100.0, 128.0], [95.0, 120.0], [100.0, 125.0], [100.0, 130.0], [90.0, 110.0], [80.0, 88.0], [86.0, 95.0]]
const COLORS := [Color(0.92, 0.92, 0.9), Color(0.05, 0.05, 0.06), Color(0.62, 0.64, 0.66), Color(0.32, 0.34, 0.36),
	Color(0.08, 0.16, 0.38), Color(0.55, 0.05, 0.05), Color(0.78, 0.78, 0.76), Color(0.12, 0.25, 0.18),
	Color(0.36, 0.22, 0.12), Color(0.15, 0.32, 0.55), Color(0.85, 0.45, 0.08), Color(0.55, 0.56, 0.5)]

const LANE_OUT := 6.4        # дясна (бавна) лента – отместване от средата
const LANE_IN := 3.1         # лява лента (за изпреварване)
const COUNT := 70

# Пътят (общ за всички)
static var pts := PackedVector2Array()
static var cum := PackedFloat32Array()
static var total := 0.0

var cars := {}               # id -> Dictionary
var next_id := 1
var rng := RandomNumberGenerator.new()


static func ensure_path() -> void:
	if not pts.is_empty():
		return
	pts = GameData.smooth_path(GameData.HIGHWAY["pts"], 6.0)
	cum.resize(pts.size())
	cum[0] = 0.0
	for i in range(1, pts.size()):
		cum[i] = cum[i - 1] + pts[i - 1].distance_to(pts[i])
	total = cum[cum.size() - 1]


## Точка и посока на пътя при разстояние s (по посоката на пътя)
static func path_at(s: float) -> Array:
	s = clampf(s, 0.0, total)
	var lo := 0
	var hi := cum.size() - 1
	while hi - lo > 1:
		var mid := (lo + hi) >> 1
		if cum[mid] <= s:
			lo = mid
		else:
			hi = mid
	var seg := maxf(cum[hi] - cum[lo], 0.001)
	var t := (s - cum[lo]) / seg
	var p := pts[lo].lerp(pts[hi], t)
	var d := (pts[hi] - pts[lo]).normalized()
	return [p, d]


## Положение и ориентация на кола: s, посока (+1/-1), странично (0 = дясна лента, 1 = лява)
static func car_transform(s: float, dir: int, lat: float) -> Transform3D:
	var pd := path_at(s)
	var p: Vector2 = pd[0]
	var d: Vector2 = pd[1]
	var n := Vector2(-d.y, d.x)                     # дясно, гледано по посоката на пътя
	var off := lerpf(LANE_OUT, LANE_IN, lat) * dir
	var q := p + n * off
	var fwd := Vector3(d.x, 0, d.y) * dir
	return Transform3D(Basis.looking_at(-fwd, Vector3.UP), Vector3(q.x, 0.03, q.y))


## Проекция на точка върху пътя: [s, странично отместване (+ дясно)]
static func project(p: Vector3) -> Array:
	var q := Vector2(p.x, p.z)
	var best := 0
	var bd := INF
	var step := 4
	var i := 0
	while i < pts.size():
		var dd := pts[i].distance_squared_to(q)
		if dd < bd:
			bd = dd
			best = i
		i += step
	var a := maxi(best - step, 0)
	var b := mini(best + step, pts.size() - 2)
	var bs := 0.0
	var bl := 0.0
	bd = INF
	for k in range(a, b + 1):
		var c := Geometry2D.get_closest_point_to_segment(q, pts[k], pts[k + 1])
		var dd := c.distance_squared_to(q)
		if dd < bd:
			bd = dd
			var d := (pts[k + 1] - pts[k]).normalized()
			bs = cum[k] + pts[k].distance_to(c)
			bl = (q - c).dot(Vector2(-d.y, d.x))
	return [bs, bl]


func _init() -> void:
	ensure_path()
	rng.randomize()
	for k in COUNT:
		_spawn(rng.randf_range(60.0, total - 60.0))


func _pick_kind() -> int:
	var sum := 0
	for w in KIND_WEIGHT:
		sum += w
	var r := rng.randi_range(0, sum - 1)
	for i in KIND_WEIGHT.size():
		r -= KIND_WEIGHT[i]
		if r < 0:
			return i
	return 0


func _spawn(s: float) -> void:
	var kind := _pick_kind()
	var dir := 1 if rng.randf() < 0.5 else -1
	var lane := 0 if (kind >= 5 or rng.randf() < 0.7) else 1
	var sp: Array = KIND_SPEED[kind]
	var v0 := rng.randf_range(sp[0], sp[1]) / 3.6
	# да не застъпи друга кола
	for c in cars.values():
		if c["dir"] == dir and absf(c["s"] - s) < 25.0:
			s = fmod(s + 40.0, total - 60.0) + 30.0
	cars[next_id] = {"kind": kind, "color": rng.randi() % COLORS.size(), "dir": dir, "s": s,
		"lane": lane, "lat": float(lane), "v": v0 * 0.9, "v0": v0, "len": KIND_LENGTH[kind], "lc_t": 0.0, "brake": false}
	next_id += 1


## Една стъпка. obstacles: [{s, lat_off (+ дясно), v, len}] – играчите (камион и ремарке)
func step(dt: float, obstacles: Array) -> void:
	var ids := cars.keys()
	for id in ids:
		var c: Dictionary = cars[id]
		var dir: int = c["dir"]
		var lane_lat: float = c["lat"]
		# лидер в същата лента: коли и играчи
		var gap := 1e9
		var lead_v := 0.0
		var my_p: float = c["s"] * dir
		for oid in ids:
			if oid == id:
				continue
			var o: Dictionary = cars[oid]
			if o["dir"] != dir or absf(o["lat"] - lane_lat) > 0.55:
				continue
			var g: float = o["s"] * dir - my_p - (o["len"] + c["len"]) * 0.5
			if g > -1.0 and g < gap:
				gap = g
				lead_v = o["v"]
		for ob in obstacles:
			var side: float = ob["lat_off"]
			if signf(side) != float(dir) and absf(side) > 0.5:
				continue
			var olat := inverse_lerp(LANE_OUT, LANE_IN, absf(side))
			if absf(olat - lane_lat) > 0.92 or absf(side) > 10.5:
				continue
			var g: float = ob["s"] * dir - my_p - (ob["len"] + c["len"]) * 0.5
			if g > -2.0 and g < gap:
				gap = g
				lead_v = maxf(0.0, ob["v"])
		# IDM
		var v: float = c["v"]
		var v0: float = c["v0"]
		# предпазливост: камион на/до пътя отпред (до 150 м) – шофьорите намаляват до неговата скорост
		for ob in obstacles:
			var ahead: float = (ob["s"] - c["s"]) * dir
			if ahead > -5.0 and ahead < 150.0 and (signf(ob["lat_off"]) == float(dir) or absf(ob["lat_off"]) < 3.0):
				v0 = minf(v0, maxf(9.0, float(ob["v"]) + 7.0 + ahead * 0.08))
		var amax := 1.0 if c["kind"] >= 5 else 1.6
		var b := 2.8
		var acc := amax * (1.0 - pow(v / maxf(v0, 0.1), 4.0))
		if gap < 300.0:
			var s_star := 3.5 + v * 1.4 + v * (v - lead_v) / (2.0 * sqrt(amax * b))
			acc -= amax * pow(maxf(s_star, 0.0) / maxf(gap, 0.5), 2.0)
		acc = clampf(acc, -9.0, amax)
		c["brake"] = acc < -1.0
		v = maxf(0.0, v + acc * dt)
		c["v"] = v
		c["s"] = c["s"] + v * dir * dt
		# смяна на лентата
		c["lc_t"] = c["lc_t"] - dt
		if c["lc_t"] <= 0.0 and absf(lane_lat - float(c["lane"])) < 0.05:
			var want := -1
			if c["lane"] == 0 and gap < 70.0 and lead_v < v0 - 2.0 and c["kind"] < 5:
				want = 1                                  # изпреварване вляво
			elif c["lane"] == 1 and (gap > 120.0 or lead_v > v0):
				want = 0                                  # обратно вдясно
			if want >= 0 and _lane_free(id, dir, c["s"], float(want), obstacles):
				c["lane"] = want
				c["lc_t"] = 6.0
			else:
				c["lc_t"] = 1.0
		c["lat"] = move_toward(lane_lat, float(c["lane"]), dt * 0.33)
		# краищата: обръщане в другото платно
		if (dir > 0 and c["s"] > total - 25.0) or (dir < 0 and c["s"] < 25.0):
			c["dir"] = -dir
			c["lane"] = 0
			c["lat"] = 0.0
			c["v"] = v * 0.5


func _lane_free(id: int, dir: int, s: float, lat: float, obstacles: Array) -> bool:
	for oid in cars:
		if oid == id:
			continue
		var o: Dictionary = cars[oid]
		if o["dir"] != dir or absf(o["lat"] - lat) > 0.6:
			continue
		var d: float = (o["s"] - s) * dir
		if d > -30.0 and d < 40.0:
			return false
	for ob in obstacles:
		var side: float = ob["lat_off"]
		if signf(side) != float(dir):
			continue
		if absf(inverse_lerp(LANE_OUT, LANE_IN, absf(side)) - lat) > 0.8:
			continue
		var d: float = (ob["s"] - s) * dir
		if d > -35.0 and d < 45.0:
			return false
	return true


## Препятствия от играчите: [позиция, скорост, дължина, посока напред (по избор)].
## Камионът и ремаркето стават поредица от точки по цялата им дължина (при завой заемат
## няколко ленти), плюс прогноза къде ще бъдат след малко – колите спират навреме.
static func obstacles_from(list: Array) -> Array:
	var out := []
	for e in list:
		var p: Vector3 = e[0]
		var vel: Vector3 = e[1]
		var length: float = e[2]
		var fwd: Vector3 = e[3] if e.size() > 3 else Vector3.ZERO
		fwd.y = 0.0
		var pts := [p]
		if fwd.length() > 0.1:
			fwd = fwd.normalized()
			var n := maxi(2, int(ceil(length / 3.0)) + 1)
			pts.clear()
			for k in n:
				pts.append(p + fwd * (float(k) / (n - 1) - 0.5) * length)
		# прогноза: къде ще е предницата след 1.2 с (ако се движи)
		var flat := Vector3(vel.x, 0, vel.z)
		if flat.length() > 1.0:
			var ahead: Array = []
			for q in pts:
				ahead.append(q + flat * 1.2)
			pts += ahead
		for q in pts:
			var pr := project(q)
			if absf(pr[1]) > 14.0:
				continue                                     # не е на магистралата
			var pd := path_at(pr[0])
			var d: Vector2 = pd[1]
			var along := Vector2(vel.x, vel.z).dot(d) * signf(pr[1] if absf(pr[1]) > 0.5 else 1.0)
			out.append({"s": pr[0], "lat_off": pr[1], "v": maxf(0.0, along), "len": 3.2})
	return out


## Пакетиране за мрежата: 6 числа на кола (id, вид*100+цвят, посока, s, странично, скорост*знак за спиране)
func pack_near(center: Vector3, radius: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var pr := project(center)
	var cs: float = pr[0]
	for id in cars:
		var c: Dictionary = cars[id]
		if absf(c["s"] - cs) > radius:
			continue
		out.append(float(id))
		out.append(float(c["kind"] * 100 + c["color"]))
		out.append(float(c["dir"]))
		out.append(float(c["s"]))
		out.append(float(c["lat"]))
		out.append(float(c["v"]) * (-1.0 if c["brake"] else 1.0))
	return out
