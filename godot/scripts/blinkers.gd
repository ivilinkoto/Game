extends RefCounted
## Мигачи: светещи „капачета“ точно върху оранжевите светлини на моделите.
## Камионът гледа към +Z, затова лявата му страна е +X.
## Всички мигат в такт по часовника (0.72 с цикъл) – всички играчи виждат едно и също.

const PERIOD := 0.72

# [център, размер] за лявата страна (дясната е огледална по X), в координатите на модела
const TRACTOR := [
	[Vector3(1.2075, 1.5225, 3.532), Vector3(0.11, 0.17, 0.25)],     # отпред, в ъгъла (обхваща и страната)
	[Vector3(0.94, 0.835, -3.632), Vector3(0.12, 0.15, 0.02)],       # отзад, до стоповете
]
const TRAILER := [
	[Vector3(0.93, 1.11, -6.1), Vector3(0.16, 0.16, 0.03)],          # отзад на ремаркето
]

static var _mat: StandardMaterial3D


static func material() -> StandardMaterial3D:
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_mat.albedo_color = Color(1.0, 0.62, 0.08)
		_mat.emission_enabled = true
		_mat.emission = Color(1.0, 0.55, 0.05)
		_mat.emission_energy_multiplier = 3.0
	return _mat


## Добавя светлините към модела (body – MeshInstance3D на тялото). Връща [леви възли, десни възли].
static func attach(body: Node3D, spots: Array, with_light := true) -> Array:
	var sides := [[], []]
	for side in 2:
		var sx := 1.0 if side == 0 else -1.0
		for sp in spots:
			var c: Vector3 = sp[0]
			var mi := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = sp[1]
			mi.mesh = bm
			mi.material_override = material()
			mi.position = Vector3(c.x * sx, c.y, c.z)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visible = false
			body.add_child(mi)
			sides[side].append(mi)
		if with_light:
			# лека оранжева светлина отстрани (вижда се по земята нощем)
			var l := OmniLight3D.new()
			var c0: Vector3 = spots[0][0]
			l.position = Vector3((absf(c0.x) + 0.3) * sx, c0.y, c0.z)
			l.light_color = Color(1.0, 0.6, 0.1)
			l.omni_range = 3.5
			l.light_energy = 0.8
			l.shadow_enabled = false
			l.visible = false
			body.add_child(l)
			sides[side].append(l)
	return sides


## Дали в момента е „светнатата“ половина от цикъла
static func phase_on() -> bool:
	return fmod(Time.get_unix_time_from_system(), PERIOD) < PERIOD * 0.5


static func show(sides: Array, left: bool, right: bool) -> void:
	if sides.is_empty():
		return
	var on := phase_on()
	for n in sides[0]:
		n.visible = left and on
	for n in sides[1]:
		n.visible = right and on
