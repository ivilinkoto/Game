extends Node
## Звукът на камиона на играча: двигател (по оборотите), скоростна кутия, въздух, гуми, бипкане на заден.
##
## Скоростна кутия (виртуална, само за звука и оборотомера): 12 предавки, автоматична смяна –
## нагоре около 1650 об/мин, надолу под 950. При смяна газта за миг пада (чува се „пауза“ и въздух).
## Двигателят е 8 безшевни записа (600/1000/1400/1800 об/мин × под товар / двигателна спирачка),
## които се смесват и се ускоряват/забавят според текущите обороти.

const RPMS := [600.0, 1000.0, 1400.0, 1800.0]
const IDLE := 600.0
const WHEEL_R := 0.53
const TOP_RATIO := 2.94                 # 12-та предавка: ~1250 об/мин при 85 км/ч
const STEP := 1.24                      # разлика между съседни предавки
const GEARS := 12
const UP_RPM := 1700.0
const DOWN_RPM := 950.0
const SHIFT_TIME := 0.35
const REV_RATIO := 14.0

var truck: VehicleBody3D
var on_layers: Array[AudioStreamPlayer] = []
var off_layers: Array[AudioStreamPlayer] = []
var road: AudioStreamPlayer
var beep: AudioStreamPlayer
var oneshots: Array[AudioStreamPlayer] = []
var sounds := {}

var running := false                    # двигателят работи
var start_t := 0.0                      # време от стартера
var rpm := IDLE
var gear := 1
var reverse := false
var shift_t := 0.0
var shift_cd := 0.0
var load := 0.0                          # 0 = двигателна спирачка, 1 = под товар
var cab := false
var was_handbrake := false
var braking_to_stop := false
var lp: AudioEffectLowPassFilter
var horn: AudioStreamPlayer
var blink_phase := false


func _ready() -> void:
	_bus()
	for r in RPMS:
		on_layers.append(_loop_player("res://assets/audio/engine_%d_on.wav" % int(r), "Engine"))
		off_layers.append(_loop_player("res://assets/audio/engine_%d_off.wav" % int(r), "Engine"))
	road = _loop_player("res://assets/audio/truck_road.wav", "SFX")
	horn = _loop_player("res://assets/audio/truck_horn.wav", "SFX")
	beep = _loop_player("res://assets/audio/truck_reverse_beep.wav", "SFX")
	for n in ["air_brake", "air_shift", "starter", "impact", "blink_tick", "blink_tock"]:
		sounds[n] = load("res://assets/audio/truck_%s.wav" % n)
	for i in 3:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		oneshots.append(p)


func _bus() -> void:
	if AudioServer.get_bus_index("Engine") >= 0:
		lp = AudioServer.get_bus_effect(AudioServer.get_bus_index("Engine"), 0) as AudioEffectLowPassFilter
		return
	AudioServer.add_bus()
	var i := AudioServer.bus_count - 1
	AudioServer.set_bus_name(i, "Engine")
	AudioServer.set_bus_send(i, "Master")
	lp = AudioEffectLowPassFilter.new()
	lp.cutoff_hz = 20000.0
	AudioServer.add_bus_effect(i, lp)


func _loop_player(path: String, bus: String) -> AudioStreamPlayer:
	var st := load(path) as AudioStreamWAV                # цикълът е зададен при вноса (.import: loop_mode=2)
	var p := AudioStreamPlayer.new()
	p.stream = st
	p.bus = bus
	p.volume_db = -80.0
	add_child(p)
	return p


func _shot(name: String, db := 0.0, pitch := 1.0) -> void:
	var p: AudioStreamPlayer = oneshots[0]
	for q in oneshots:
		if not q.playing:
			p = q
			break
	p.stream = sounds.get(name)
	p.volume_db = db
	p.pitch_scale = pitch
	p.play()


## Запалване (при влизане в играта)
func start_engine() -> void:
	if running:
		return
	running = true
	start_t = 0.0
	rpm = IDLE
	gear = 1
	_shot("starter", -3.0)
	for p in on_layers + off_layers + [road]:
		p.play()


## Гасене (менюто)
func stop_engine() -> void:
	running = false
	for p in on_layers + off_layers + [road, beep]:
		p.stop()


func impact(strength: float) -> void:
	if running:
		_shot("impact", linear_to_db(clampf(strength / 8.0, 0.15, 1.0)), randf_range(0.9, 1.1))


func set_cab(on: bool) -> void:
	cab = on


func _ratio(g: int) -> float:
	return TOP_RATIO * pow(STEP, GEARS - g)


func _wheel_rpm(v: float, g: int) -> float:
	return absf(v) * _ratio(g) / (TAU * WHEEL_R) * 60.0


func _process(delta: float) -> void:
	if truck == null or not running:
		return
	start_t += delta
	var v: float = truck.forward_speed()
	var kmh := absf(v) * 3.6
	var gas: float = truck.throttle if truck.controlled else 0.0
	var brk: float = Input.get_action_strength("brake") if truck.controlled else 0.0
	var handbrake: bool = Input.is_action_pressed("handbrake") or not truck.controlled
	var dead: bool = truck.fuel <= 0.0

	# --- скоростна кутия
	reverse = v < -0.4 or (kmh < 1.0 and brk > 0.1 and gas == 0.0)
	var drive := gas
	if reverse:
		drive = brk
		gear = 1
	var target := IDLE
	if shift_t > 0.0:
		shift_t -= delta
		target = maxf(IDLE, _wheel_rpm(v, gear))
		drive = 0.0
	else:
		shift_cd -= delta
		if reverse:
			gear = 1
		elif kmh < 2.0:
			gear = 1
		elif shift_cd <= 0.0:
			# най-високата предавка, на която оборотите остават над прага (прескача предавки)
			var floor_rpm := (1100.0 + 250.0 * gas) if gas > 0.05 else 900.0
			var want := 1
			for g in range(GEARS, 0, -1):
				if _wheel_rpm(v, g) >= floor_rpm:
					want = g
					break
			var cur := _wheel_rpm(v, gear)
			var up_at := UP_RPM if gas > 0.05 else 1500.0
			if want > gear and cur > up_at:
				gear = want
				shift_t = SHIFT_TIME
				shift_cd = 0.9
				_shot("air_shift", -16.0, randf_range(0.95, 1.08))
			elif cur < DOWN_RPM and want < gear:
				gear = want
				shift_cd = 0.6
		var wr := _wheel_rpm(v, gear) if not reverse else absf(v) * REV_RATIO / (TAU * WHEEL_R) * 60.0
		# съединителят: при тръгване оборотите не падат под празен ход + газ;
		# ако колелата „искат“ повече от двигателя (търкаля се), съединителят е изключен
		var clutch_rpm := IDLE + drive * 650.0
		target = maxf(wr, clutch_rpm if wr < 1100.0 else IDLE)
		if wr > 2100.0:
			target = IDLE + drive * 1200.0
	if dead:
		target = 0.0
	target = minf(target, 2050.0)
	rpm = move_toward(rpm, target, (2600.0 if target > rpm else 1800.0) * delta)
	truck.engine_rpm = rpm
	load = lerpf(load, 1.0 if drive > 0.05 else 0.0, clampf(delta * 7.0, 0.0, 1.0))

	# --- слоевете на двигателя
	var r := clampf(rpm, RPMS[0], RPMS[RPMS.size() - 1])
	var start_gain := clampf((start_t - 1.0) / 0.2, 0.0, 1.0)
	var alive := 0.0 if dead else start_gain
	var level := (0.55 + 0.45 * drive) * (0.85 + 0.25 * (rpm - IDLE) / 1200.0) * alive
	for i in RPMS.size():
		var w := 0.0
		if i < RPMS.size() - 1 and r >= RPMS[i] and r <= RPMS[i + 1]:
			w = 1.0 - (r - RPMS[i]) / (RPMS[i + 1] - RPMS[i])
		elif i > 0 and r >= RPMS[i - 1] and r <= RPMS[i]:
			w = (r - RPMS[i - 1]) / (RPMS[i] - RPMS[i - 1])
		w = sqrt(w)                                        # кросфейд с еднаква сила
		var pitch := clampf(maxf(rpm, 200.0) / RPMS[i], 0.4, 2.2)
		on_layers[i].pitch_scale = pitch
		off_layers[i].pitch_scale = pitch
		on_layers[i].volume_db = linear_to_db(maxf(w * load * level, 0.00001))
		off_layers[i].volume_db = linear_to_db(maxf(w * (1.0 - load) * level * 0.6, 0.00001))

	# --- гуми и вятър
	road.volume_db = linear_to_db(maxf(clampf(kmh / 90.0, 0.0, 1.0) * 0.5, 0.00001)) - (6.0 if cab else 0.0)
	road.pitch_scale = 0.8 + clampf(kmh / 90.0, 0.0, 1.0) * 0.5

	# --- бипкане на заден ход
	var beeping := reverse and kmh > 0.3 and not dead
	if beeping and not beep.playing:
		beep.play()
		beep.volume_db = -9.0 if not cab else -16.0
	elif not beeping and beep.playing:
		beep.stop()

	# --- въздух: ръчна спирачка и пълно спиране
	if handbrake and not was_handbrake and truck.controlled and start_t > 1.5:
		_shot("air_brake", -4.0)
	was_handbrake = handbrake
	if brk > 0.3 and v > 3.0:
		braking_to_stop = true
	if braking_to_stop and kmh < 0.8:
		braking_to_stop = false
		_shot("air_brake", -9.0, 1.1)
	if gas > 0.0:
		braking_to_stop = false

	# --- клаксон (държи се) – меко начало и край, за да няма щракане
	if truck.horn and not dead:
		if not horn.playing:
			horn.volume_db = -30.0
			horn.play()
		horn.volume_db = move_toward(horn.volume_db, -3.0 if not cab else -7.0, delta * 400.0)
	elif horn.playing:
		horn.volume_db = move_toward(horn.volume_db, -40.0, delta * 500.0)
		if horn.volume_db <= -39.0:
			horn.stop()

	# --- релето на мигачите: „тик“ при светване, „так“ при угасване
	var on := fmod(Time.get_unix_time_from_system(), 0.72) < 0.36
	if (truck.left_on() or truck.right_on()) and on != blink_phase:
		_shot("blink_tick" if on else "blink_tock", -12.0 if cab else -17.0)
	blink_phase = on

	# --- в кабината звукът е по-приглушен
	if lp != null:
		lp.cutoff_hz = lerpf(lp.cutoff_hz, 1100.0 if cab else 16000.0, clampf(delta * 6.0, 0.0, 1.0))
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Engine"), (-4.0 if cab else 0.0) + Settings.engine_db())
