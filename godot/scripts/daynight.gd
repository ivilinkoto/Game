extends Node
## Ден и нощ: слънце, небе, мъгла, светещи прозорци, фарове.
## Часът идва от часовника на устройството, затова всички играчи онлайн виждат едно и също.
## Едно денонощие в играта трае DAY_SECONDS истински секунди.

const DAY_SECONDS := 1800.0          # 30 минути

var sun: DirectionalLight3D
var env: Environment
var sky_mat: PanoramaSkyMaterial
var lit_mats := []
var window_mat: ShaderMaterial
var lamp_mat: StandardMaterial3D
var hours := 12.0
var night := 0.0                     # 0 = ден, 1 = пълна нощ
var on_lights_changed: Callable      # (bool) – фаровете на камиона
var lights_on := false
var time_offset := 0.0               # за тестове


func setup(parent: Node3D) -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	sky_mat = PanoramaSkyMaterial.new()
	sky_mat.panorama = load("res://assets/hdri/sky.hdr")     # истинско заснето небе (Poly Haven, CC0)
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	env.sky = sky
	# светлината от небето (на сянка). При мобилния рендер небето почти не осветява сенките –
	# затова задаваме цвета ѝ изрично според часа (виж _update), иначе всичко на сянка е черно.
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY   # и се отразява в хрома и стъклата
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.95
	env.tonemap_white = 6.0
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.1
	env.fog_enabled = true
	env.fog_density = 0.00022
	env.fog_sky_affect = 0.25
	var we := WorldEnvironment.new()
	we.environment = env
	parent.add_child(we)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 160.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS   # 2 нива сенки – по-леко за таблета
	sun.directional_shadow_blend_splits = true
	sun.shadow_blur = 1.5
	parent.add_child(sun)
	for n in ["panel", "office", "house", "house2"]:
		lit_mats.append(load("res://world/mat_%s.tres" % n))
	if ResourceLoader.exists("res://world/mat_window.tres"):
		window_mat = load("res://world/mat_window.tres")
	if ResourceLoader.exists("res://world/mat_plamp.tres"):
		lamp_mat = load("res://world/mat_plamp.tres")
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
	sun.light_energy = lerpf(1.25, 0.0, night) * lerpf(1.0, 0.75, dusk)
	sun.light_color = Color(1, 0.96, 0.9).lerp(Color(1.0, 0.58, 0.32), dusk * (1.0 - night))
	sun.shadow_enabled = night < 0.6
	# небето по-тъмно нощем и по-топло по залез
	var sky_e := lerpf(1.0, 0.025, night) * lerpf(1.0, 0.7, dusk * (1.0 - night))
	sky_mat.energy_multiplier = sky_e
	env.ambient_light_color = Color(0.6, 0.68, 0.8).lerp(Color(0.85, 0.62, 0.5), dusk * (1.0 - night)).lerp(Color(0.16, 0.2, 0.32), night)
	env.ambient_light_energy = lerpf(1.0, 0.22, night)
	var haze := Color(0.66, 0.74, 0.84).lerp(Color(0.95, 0.6, 0.38), dusk * (1.0 - night)).lerp(Color(0.02, 0.03, 0.06), night)
	env.fog_light_color = haze
	env.tonemap_exposure = lerpf(0.95, 1.6, night)
	for m in lit_mats:
		m.emission_energy_multiplier = night * 0.9
	if window_mat != null:
		window_mat.set_shader_parameter("night", smoothstep(0.25, 0.75, night))
	if lamp_mat != null:
		lamp_mat.emission_energy_multiplier = night * 5.0
	var want := night > 0.35
	if want != lights_on:
		lights_on = want
		if on_lights_changed.is_valid():
			on_lights_changed.call(want)


func clock_text() -> String:
	return "%02d:%02d" % [int(hours), int(fmod(hours, 1.0) * 60.0)]
