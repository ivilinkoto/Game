extends Node
## Настройки на играча (autoload „Settings“), пазят се на устройството.
##   Управление: колко рязко се завърта воланът и колко рязко спират спирачките (0 = плавно, 1 = рязко)
##   Звук: сила на музиката, на звуците в играта и на двигателя (0..1)

signal changed

const PATH := "user://settings.cfg"
const PRESETS := {"smooth": [0.15, 0.2], "normal": [0.4, 0.45], "sharp": [0.8, 0.85]}

var steer_sharp := 0.4
var brake_sharp := 0.45
var music_vol := 0.8
var sfx_vol := 0.9
var engine_vol := 0.9
var voice_vol := 1.0              # гласовият чат на другите играчи


func _ready() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) == OK:
		steer_sharp = float(cfg.get_value("controls", "steer", steer_sharp))
		brake_sharp = float(cfg.get_value("controls", "brake", brake_sharp))
		music_vol = float(cfg.get_value("audio", "music", music_vol))
		sfx_vol = float(cfg.get_value("audio", "sfx", sfx_vol))
		engine_vol = float(cfg.get_value("audio", "engine", engine_vol))
		voice_vol = float(cfg.get_value("audio", "voice", voice_vol))
	apply_audio()


func save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("controls", "steer", steer_sharp)
	cfg.set_value("controls", "brake", brake_sharp)
	cfg.set_value("audio", "music", music_vol)
	cfg.set_value("audio", "sfx", sfx_vol)
	cfg.set_value("audio", "engine", engine_vol)
	cfg.set_value("audio", "voice", voice_vol)
	cfg.save(PATH)
	apply_audio()
	changed.emit()


func preset(name: String) -> void:
	var p: Array = PRESETS[name]
	steer_sharp = p[0]
	brake_sharp = p[1]
	save()


## Сила (0..1) -> децибели за шината
static func to_db(v: float) -> float:
	return linear_to_db(maxf(v, 0.0001))


func apply_audio() -> void:
	for pair in [["Music", music_vol], ["SFX", sfx_vol], ["Voice", voice_vol]]:
		var i := AudioServer.get_bus_index(pair[0])
		if i >= 0:
			AudioServer.set_bus_volume_db(i, to_db(pair[1]))


## Шината на двигателя се управлява от truck_audio.gd (по-тихо в кабината) – тя добавя това
func engine_db() -> float:
	return to_db(engine_vol)
