extends Node
## Ден и нощ: слънце, небе, мъгла, светещи прозорци, фарове.
## Часът идва от часовника на устройството, затова всички играчи онлайн виждат едно и също.
## Едно денонощие в играта трае DAY_SECONDS истински секунди.

const DAY_SECONDS := 1800.0          # 30 минути

var sun: DirectionalLight3D
var env: Environment
var sky_mat: ProceduralSkyMaterial
var lit_mats := []
var hours := 12.0
var night := 0.0                     # 0 = ден, 1 = пълна нощ
var on_lights_changed: Callable      # (bool) – фаровете на камиона
var lights_on := false
var time_offset := 0.0               # за тестове


func setup(parent: Node3D) -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	sky_mat = ProceduralSkyMaterial.new()
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.fog_enabled = true
	env.fog_density = 0.00035
	env.fog_sky_affect = 0.4
	var we := WorldEnvironment.new()
	we.environment = env
	parent.add_child(we)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 140.0
	parent.add_child(sun)
	for n in ["panel", "office", "house", "house2"]:
		lit_mats.append(load("res://world/mat_%s.tres" % n))
	_update()


func _process(_delta: float) -> void:
	_update()


func _update() -> void:
	var t := fmod(Time.get_unix_time_from_system() + time_offset, DAY_SECONDS) / DAY_SECONDS
	hours = t * 24.0
	# височина на слънцето: изгрев 6 ч, залез 20 ч (лятно)
	var day_frac := (hours - 6.0) / 14.0
	var elev := sin(clampf(day_frac, -0.25, 1.25) * PI)            # >0 денем
	night = 1.0 - smoothstep(-0.12, 0.18, elev)
	var dusk := clampf(1.0 - absf(elev) * 3.0, 0.0, 1.0)            # изгрев/залез
	var az := lerpf(-100.0, 100.0, clampf(day_frac, 0.0, 1.0))
	sun.rotation_degrees = Vector3(-maxf(elev, 0.02) * 70.0 - 4.0, az, 0)
	sun.light_energy = lerpf(1.0, 0.0, night) * lerpf(1.0, 0.7, dusk)
	sun.light_color = Color(1, 0.97, 0.92).lerp(Color(1.0, 0.6, 0.35), dusk * (1.0 - night))
	sun.shadow_enabled = night < 0.6
	var day_top := Color(0.3, 0.52, 0.85)
	var day_hor := Color(0.72, 0.8, 0.9)
	var dusk_hor := Color(0.95, 0.55, 0.3)
	var night_top := Color(0.01, 0.02, 0.06)
	var night_hor := Color(0.04, 0.06, 0.12)
	var hor := day_hor.lerp(dusk_hor, dusk * (1.0 - night)).lerp(night_hor, night)
	sky_mat.sky_top_color = day_top.lerp(night_top, night)
	sky_mat.sky_horizon_color = hor
	sky_mat.ground_horizon_color = hor.darkened(0.15)
	sky_mat.ground_bottom_color = Color(0.2, 0.22, 0.2).lerp(Color(0.01, 0.01, 0.02), night)
	sky_mat.sun_angle_max = 30.0
	env.ambient_light_color = Color(0.62, 0.66, 0.72).lerp(Color(0.12, 0.14, 0.22), night)
	env.ambient_light_energy = lerpf(0.45, 0.35, night)
	env.fog_light_color = hor
	for m in lit_mats:
		m.emission_energy_multiplier = night * 0.9
	var want := night > 0.35
	if want != lights_on:
		lights_on = want
		if on_lights_changed.is_valid():
			on_lights_changed.call(want)


func clock_text() -> String:
	return "%02d:%02d" % [int(hours), int(fmod(hours, 1.0) * 60.0)]
