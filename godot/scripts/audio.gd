extends Node
## Звук (глобален, autoload „Audio“): музика в менюто и звуци на интерфейса.
## Музиката и звуците са синтезирани от tools/make_audio.py. Изключването се помни на устройството.

const MUSIC_DB := -7.0
const LOOP_OFFSET := 8 * 2.4                  # въведението (8 такта) звучи веднъж, после цикъл
const SETTINGS := "user://audio.cfg"

var music: AudioStreamPlayer
var sfx_players: Array[AudioStreamPlayer] = []
var sounds := {}
var muted := false
var music_tw: Tween
var music_wanted := false


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return                                  # сървърът няма звук
	_bus("Music")
	_bus("SFX")
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS) == OK:
		muted = bool(cfg.get_value("audio", "muted", false))
	var st := load("res://assets/audio/music_menu.ogg") as AudioStreamOggVorbis
	if st != null:
		st.loop = true
		st.loop_offset = LOOP_OFFSET
	music = AudioStreamPlayer.new()
	music.stream = st
	music.bus = "Music"
	music.volume_db = -60.0
	add_child(music)
	for n in ["click", "tab", "start", "whoosh", "notify"]:
		sounds[n] = load("res://assets/audio/ui_%s.wav" % n)
	for i in 4:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		sfx_players.append(p)
	_apply_mute()


func _bus(name: String) -> void:
	if AudioServer.get_bus_index(name) >= 0:
		return
	AudioServer.add_bus()
	var i := AudioServer.bus_count - 1
	AudioServer.set_bus_name(i, name)
	AudioServer.set_bus_send(i, "Master")


## Музиката плавно се появява (fade, секунди)
func play_music(fade := 2.5) -> void:
	music_wanted = true
	if music == null or music.stream == null:
		return
	if not music.playing:
		music.volume_db = -50.0
		music.play()
	_fade_music(MUSIC_DB, fade)


## Музиката плавно заглъхва и спира
func stop_music(fade := 1.6) -> void:
	music_wanted = false
	if music == null or not music.playing:
		return
	_fade_music(-50.0, fade, true)


func _fade_music(db: float, t: float, stop_after := false) -> void:
	if music_tw != null:
		music_tw.kill()
	music_tw = create_tween()
	music_tw.tween_property(music, "volume_db", db, t).set_trans(Tween.TRANS_SINE)
	if stop_after:
		music_tw.tween_callback(func(): if not music_wanted: music.stop())


## Звук на интерфейса: "click", "tab", "start", "whoosh", "notify"; db – сила
func sfx(name: String, db := 0.0) -> void:
	if sfx_players.is_empty() or not sounds.has(name) or sounds[name] == null:
		return
	var p: AudioStreamPlayer = sfx_players[0]
	for q in sfx_players:
		if not q.playing:
			p = q
			break
	p.stream = sounds[name]
	p.volume_db = db
	p.play()


## Всички бутони в дадения възел (и в бъдещите му деца) щракват
func hook_buttons(root: Node, sound := "click") -> void:
	for b in root.find_children("*", "BaseButton", true, false):
		if not b.has_meta("snd"):
			b.set_meta("snd", true)
			(b as BaseButton).pressed.connect(func(): sfx(sound, -3.0))


func set_muted(on: bool) -> void:
	muted = on
	_apply_mute()
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "muted", muted)
	cfg.save(SETTINGS)


func _apply_mute() -> void:
	var i := AudioServer.get_bus_index("Master")
	AudioServer.set_bus_mute(i, muted)
