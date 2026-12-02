extends RefCounted
## Следи един камион покрай полицейските пунктове и камерите за скорост.
## Един и същ код и на сървъра (по един за играч), и в режим „сам“.
## step() връща събития: ["select", cp, спират_ли_те], ["check", cp], ["no_stop", cp],
## ["leave", cp], ["cam", камера, км/ч]. Глобите ги смята викащият (GameData.police_check).

const GD := preload("res://scripts/game_data.gd")

var cp := -1             # пунктът, към който караме (-1 = никой)
var sel := false         # полицаите ни спират
var done := false        # проверката мина
var stop_t := 0.0        # колко време стоим в зоната
var cam_cd := {}         # камера -> до кога не снима пак
var rng := RandomNumberGenerator.new()
var _prev := Vector3.INF
var _kmh := 0.0
var _t := 0.0


func _init(seed_ := 0) -> void:
	if seed_ != 0:
		rng.seed = seed_
	else:
		rng.randomize()


## pos – камионът; kmh < 0 – сметни скоростта от позициите (на сървъра)
func step(pos: Vector3, kmh: float, dt: float) -> Array:
	_t += dt
	var ev := []
	if kmh < 0.0:
		if _prev != Vector3.INF and dt > 0.0:
			var v := Vector2(pos.x - _prev.x, pos.z - _prev.z).length() / dt * 3.6
			if v > 250.0:
				v = _kmh                                  # телепорт – не е скорост
			_kmh = lerpf(_kmh, v, 0.6)
		kmh = _kmh
	_prev = pos
	# ---- пункт
	if cp < 0:
		for i in GD.POLICE.size():
			var z := GD.police_track(i, pos)
			if z != INF and z < -60.0:
				cp = i
				sel = rng.randf() < GD.POLICE_CHANCE
				done = false
				stop_t = 0.0
				ev.append(["select", i, sel])
				break
	else:
		var z := GD.police_track(cp, pos)
		if z == INF or z > GD.POLICE_PASS:
			if sel and not done and z != INF:
				ev.append(["no_stop", cp])
			elif sel and not done and z == INF:
				pass                                      # обърнал е / излязъл встрани – нищо
			ev.append(["leave", cp])
			cp = -1
		elif sel and not done:
			if GD.police_in_stop(cp, pos) and kmh < 3.0:
				stop_t += dt
				if stop_t > 1.2:
					done = true
					ev.append(["check", cp])
			else:
				stop_t = 0.0
	# ---- камери
	var k := GD.speed_cam_at(pos)
	if k >= 0 and _t > float(cam_cd.get(k, 0.0)):
		cam_cd[k] = _t + 20.0
		if GD.speed_fine(kmh) > 0:
			ev.append(["cam", k, kmh])
	return ev
