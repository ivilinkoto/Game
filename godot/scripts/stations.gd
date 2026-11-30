extends Node3D
## Бензиностанциите: модели от Blender (models/stations/), цени на пилона и осветление нощем.

const GameData := preload("res://scripts/game_data.gd")

var glow_mats := {}            # материал -> сила на светене нощем
var lamps := []                # истински светлини под навеса (само нощем)


func _ready() -> void:
	for s in GameData.STATIONS:
		var p: Vector3 = s["pos"]
		var dir: Vector3 = s["dir"]
		var rot := atan2(dir.x, dir.z)
		var scene: PackedScene = load("res://models/stations/station_%s.glb" % ("service" if s["kind"] == "service" else "fuel"))
		var st: Node3D = scene.instantiate()
		st.position = Vector3(p.x, 0.0, p.z)
		st.rotation.y = rot
		add_child(st)
		for mi in st.find_children("*", "MeshInstance3D", true, false):
			var mesh: Mesh = (mi as MeshInstance3D).mesh
			for si in mesh.get_surface_count():
				var m := mesh.surface_get_material(si) as StandardMaterial3D
				if m == null:
					continue
				match m.resource_name:
					"StLight":
						glow_mats[m] = 6.0
					"StScreen":
						glow_mats[m] = 2.5
					"StShopIn":
						glow_mats[m] = 2.0
					"StGlass":
						m.metallic = 0.6
						m.roughness = 0.04
		# цените на пилона (от двете страни)
		var basis := Basis(Vector3.UP, rot)
		for side in [1.0, -1.0]:
			var rows := [["ДИЗЕЛ", GameData.FUEL_PRICE], ["ДИЗЕЛ+", GameData.FUEL_PRICE * 1.08], ["AdBlue", 1.2]]
			for k in rows.size():
				var l := Label3D.new()
				l.text = "%s  %.2f" % [rows[2 - k][0], rows[2 - k][1]]
				l.font_size = 56
				l.pixel_size = 0.01
				l.outline_size = 0
				l.modulate = Color(1.0, 0.82, 0.3)
				l.position = Vector3(p.x, 0.0, p.z) + basis * Vector3(-16.0, 2.1 + k * 1.25, 14.0 + side * 0.36)
				l.rotation.y = rot + (0.0 if side > 0 else PI)
				l.visibility_range_end = 250.0
				add_child(l)
		# 4 светлини под навеса (включват се нощем)
		for c in [Vector2(-6, -3), Vector2(6, -3), Vector2(-6, 3), Vector2(6, 3)]:
			var o := OmniLight3D.new()
			o.position = Vector3(p.x, 0.0, p.z) + basis * Vector3(c.x, 6.0, c.y)
			o.omni_range = 14.0
			o.omni_attenuation = 1.2
			o.light_energy = 1.6
			o.light_color = Color(1.0, 0.97, 0.9)
			o.visible = false
			add_child(o)
			lamps.append(o)


func set_night(n: float) -> void:
	for m in glow_mats:
		(m as StandardMaterial3D).emission_energy_multiplier = lerpf(0.6, glow_mats[m], n)
	for o in lamps:
		o.visible = n > 0.4
