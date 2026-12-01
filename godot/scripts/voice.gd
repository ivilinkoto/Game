extends Node
## Гласов чат: натисни и говори (бутон с микрофон / клавиш V).
##
## Микрофонът се записва само докато държиш бутона. Звукът се свежда до 12 kHz, моно,
## и се компресира с IMA ADPCM (4 бита на семпъл) – около 6 KB/s. Пакет на всеки 40 ms.
## Сървърът го праща само на играчите наблизо (до 80 м), а при тях се чува от мястото
## на говорещия (от персонажа или камиона му) – по-далеч е по-тихо.

signal talking_changed(on: bool)

const RATE := 12000
const FRAME := 480                    # семпла = 40 ms
const STEPS := [7, 8, 9, 10, 11, 12, 13, 14, 16, 17, 19, 21, 23, 25, 28, 31, 34, 37, 41, 45, 50, 55, 60, 66,
	73, 80, 88, 97, 107, 118, 130, 143, 157, 173, 190, 209, 230, 253, 279, 307, 337, 371, 408, 449, 494, 544,
	598, 658, 724, 796, 876, 963, 1060, 1166, 1282, 1411, 1552, 1707, 1878, 2066, 2272, 2499, 2749, 3024, 3327,
	3660, 4026, 4428, 4871, 5358, 5894, 6484, 7132, 7845, 8630, 9493, 10442, 11487, 12635, 13899, 15289, 16818,
	18500, 20350, 22385, 24623, 27086, 29794, 32767]
const INDEX_ADJ := [-1, -1, -1, -1, 2, 4, 6, 8, -1, -1, -1, -1, 2, 4, 6, 8]

var send: Callable                    # (PackedByteArray) -> праща към сървъра
var talking := false
var mic: AudioStreamPlayer
var capture: AudioEffectCapture
var pending := PackedFloat32Array()
var acc := 0.0
var acc_n := 0
var phase := 0.0
var permission_asked := false


func _ready() -> void:
	_buses()


func _buses() -> void:
	if AudioServer.get_bus_index("Voice") < 0:
		AudioServer.add_bus()
		var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, "Voice")
		AudioServer.set_bus_send(i, "Master")
	if AudioServer.get_bus_index("VoiceIn") < 0:
		AudioServer.add_bus()
		var j := AudioServer.bus_count - 1
		AudioServer.set_bus_name(j, "VoiceIn")
		AudioServer.set_bus_mute(j, true)             # собственият глас не се чува в слушалките
		capture = AudioEffectCapture.new()
		capture.buffer_length = 0.5
		AudioServer.add_bus_effect(j, capture)
	apply_volume()


func apply_volume() -> void:
	var i := AudioServer.get_bus_index("Voice")
	if i >= 0:
		AudioServer.set_bus_volume_db(i, linear_to_db(maxf(Settings.voice_vol, 0.0001)))
		AudioServer.set_bus_mute(i, Settings.voice_vol <= 0.001)


## Започва/спира говоренето (натиснат бутон)
func set_talking(on: bool) -> void:
	if on == talking:
		return
	if on and OS.get_name() == "Android" and not ("android.permission.RECORD_AUDIO" in OS.get_granted_permissions()):
		if not permission_asked:
			permission_asked = true
			OS.request_permission("android.permission.RECORD_AUDIO")
		return
	talking = on
	if on:
		if mic == null:
			mic = AudioStreamPlayer.new()
			mic.stream = AudioStreamMicrophone.new()
			mic.bus = "VoiceIn"
			add_child(mic)
		capture.clear_buffer()
		pending.clear()
		acc = 0.0
		acc_n = 0
		phase = 0.0
		mic.play()
	else:
		if mic != null:
			mic.stop()
		_flush(true)
	talking_changed.emit(on)


func _process(_delta: float) -> void:
	if not talking or capture == null:
		return
	var n := capture.get_frames_available()
	if n <= 0:
		return
	var buf := capture.get_buffer(n)
	var ratio := AudioServer.get_mix_rate() / float(RATE)
	for v in buf:
		acc += (v.x + v.y) * 0.5
		acc_n += 1
		phase += 1.0
		if phase >= ratio:
			phase -= ratio
			pending.append(acc / acc_n)
			acc = 0.0
			acc_n = 0
	_flush(false)


func _flush(all: bool) -> void:
	while pending.size() >= FRAME or (all and pending.size() > 0):
		var k := mini(FRAME, pending.size())
		var frame := pending.slice(0, k)
		pending = pending.slice(k)
		if send.is_valid():
			send.call(encode(frame))


# ---------------------------------------------------------------- IMA ADPCM

## float семпли (-1..1) -> [предиктор (2 байта), индекс (1 байт), по 4 бита на семпъл]
static func encode(samples: PackedFloat32Array) -> PackedByteArray:
	var out := PackedByteArray()
	var pred := clampi(int(samples[0] * 32767.0), -32768, 32767)
	var idx := 0
	out.resize(3 + (samples.size() + 1) / 2)
	out[0] = pred & 0xFF
	out[1] = (pred >> 8) & 0xFF
	out[2] = idx
	var nib_hi := false
	var pos := 3
	for s in samples:
		var x := clampi(int(s * 32767.0), -32768, 32767)
		var step: int = STEPS[idx]
		var diff := x - pred
		var code := 0
		if diff < 0:
			code = 8
			diff = -diff
		var vd := step >> 3
		if diff >= step:
			code |= 4
			diff -= step
			vd += step
		if diff >= step >> 1:
			code |= 2
			diff -= step >> 1
			vd += step >> 1
		if diff >= step >> 2:
			code |= 1
			vd += step >> 2
		pred = clampi(pred - vd if (code & 8) != 0 else pred + vd, -32768, 32767)
		idx = clampi(idx + INDEX_ADJ[code], 0, 88)
		if nib_hi:
			out[pos] = out[pos] | (code << 4)
			pos += 1
		else:
			out[pos] = code
		nib_hi = not nib_hi
	return out


static func decode(data: PackedByteArray) -> PackedVector2Array:
	var out := PackedVector2Array()
	if data.size() < 4:
		return out
	var pred := data[0] | (data[1] << 8)
	if pred >= 32768:
		pred -= 65536
	var idx := clampi(data[2], 0, 88)
	for i in range(3, data.size()):
		for sh in [0, 4]:
			var code: int = (data[i] >> sh) & 0x0F
			var step: int = STEPS[idx]
			var vd := step >> 3
			if code & 4:
				vd += step
			if code & 2:
				vd += step >> 1
			if code & 1:
				vd += step >> 2
			pred = clampi(pred - vd if (code & 8) != 0 else pred + vd, -32768, 32767)
			idx = clampi(idx + INDEX_ADJ[code], 0, 88)
			var f := pred / 32768.0
			out.append(Vector2(f, f))
	return out
