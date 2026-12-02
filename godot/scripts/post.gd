extends Node3D
## Пощите: сградите в градовете и салонът вътре (под картата).
## Маркерите са общи с общежитието (dorm.gd) – там е и логиката за бутона ВЛЕЗ/ИЗЛЕЗ.
##   вход/изход, „ГИШЕ“ (започни/напусни работа като пощальон), „ПРАТКИ“ (вземи чантата с пратки)

const GD := preload("res://scripts/game_data.gd")
const UI := preload("res://scripts/ui_theme.gd")

var dorm: Node3D                  # маркерите и светенето нощем са там
var built := {}
var ext_scene: PackedScene
var int_scene: PackedScene


func _ready() -> void:
	ext_scene = load("res://models/post/post_exterior.glb")
	int_scene = load("res://models/post/post_interior.glb")
	for i in GD.POSTS.size():
		_exterior(i)


func _exterior(i: int) -> void:
	var po: Dictionary = GD.POSTS[i]
	var b := GD.post_basis(i)
	var ext: Node3D = ext_scene.instantiate()
	ext.position = po["pos"]
	ext.basis = b
	add_child(ext)
	dorm._collect_glow(ext)
	var sign := Label3D.new()
	sign.text = "ПОЩА"
	sign.font = UI.font(900, true)
	sign.font_size = 150
	sign.pixel_size = 0.01
	sign.outline_size = 0
	sign.modulate = Color(0.08, 0.16, 0.36)
	sign.position = GD.post_world(i, Vector3(1.0, 5.15, GD.POST_SIZE.y * 0.5 + 0.15))
	sign.basis = b
	sign.visibility_range_end = 300.0
	add_child(sign)
	var name_l := Label3D.new()
	name_l.text = po["name"]
	name_l.font_size = 90
	name_l.pixel_size = 0.012
	name_l.outline_size = 12
	name_l.modulate = Color(1.0, 0.85, 0.4)
	name_l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	name_l.position = GD.post_world(i, Vector3(0, 11.0, 0))
	name_l.visibility_range_end = 700.0
	add_child(name_l)
	var lamp := OmniLight3D.new()
	lamp.position = GD.post_world(i, Vector3(0, 3.6, GD.POST_SIZE.y * 0.5 + 1.2))
	lamp.omni_range = 9.0
	lamp.light_energy = 1.1
	lamp.light_color = Color(1.0, 0.92, 0.78)
	add_child(lamp)
	dorm._marker(GD.post_world(i, Vector3(0, 0.0, GD.POST_SIZE.y * 0.5 + 1.7)), "ПОЩА", "post_enter", [i])


## Салонът (строи се, когато някой влезе)
func ensure_inside(i: int) -> void:
	if built.has(i):
		return
	built[i] = true
	var o := GD.post_space(i)
	var inside: Node3D = int_scene.instantiate()
	inside.position = o
	add_child(inside)
	# стъклата на гишетата – прозрачни, за да се виждат служителите
	for mi in inside.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = (mi as MeshInstance3D).mesh
		for si in mesh.get_surface_count():
			var m := mesh.surface_get_material(si) as StandardMaterial3D
			if m != null and m.resource_name == "DmGlass":
				var g := m.duplicate() as StandardMaterial3D
				g.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				g.albedo_color = Color(0.75, 0.85, 0.9, 0.16)
				g.metallic = 0.0
				g.roughness = 0.05
				(mi as MeshInstance3D).set_surface_override_material(si, g)
	for p in [Vector3(-6, 3.2, -1), Vector3(0, 3.2, 2.5), Vector3(6, 3.2, -1)]:
		var l := OmniLight3D.new()
		l.position = o + p
		l.omni_range = 9.0
		l.light_energy = 0.8
		l.light_color = Color(1.0, 0.97, 0.9)
		add_child(l)
	dorm._marker(o + Vector3(0, 0, 4.7), "ИЗЛЕЗ", "post_exit", [i])
	dorm._marker(o + Vector3(0.75, 0, 0.05), "ГИШЕ", "post_job", [i])
	dorm.npc(o + Vector3(0.75, 0.0, -2.1), Vector3(0, 0, 1), 5200 + i * 2, "Гише", "post")
	dorm.npc(o + Vector3(-5.3, 0.0, -2.1), Vector3(0, 0, 1), 5201 + i * 2, "Гише", "post")
	dorm._marker(o + Vector3(7.8, 0, -1.4), "ПРАТКИ", "post_parcels", [i])
	var t := Label3D.new()
	t.text = GD.POSTS[i]["name"].to_upper()
	t.font = UI.font(900, true)
	t.font_size = 64
	t.pixel_size = 0.008
	t.outline_size = 0
	t.modulate = Color(0.08, 0.16, 0.36)
	t.position = o + Vector3(-2.0, 3.15, -5.96)
	add_child(t)


## [позиция, посока] за преместване
func spot(where: String, i: int) -> Array:
	var dir: Vector3 = GD.POSTS[i]["dir"]
	match where:
		"outside":
			return [GD.post_world(i, Vector3(0, 0.1, GD.POST_SIZE.y * 0.5 + 3.0)), atan2(dir.x, dir.z)]
		"inside":
			return [GD.post_space(i) + Vector3(0, 0.05, 3.8), PI]
	return [Vector3.ZERO, 0.0]


## В коя поща е точката (вътре), или -1
func post_at(p: Vector3) -> int:
	for i in GD.POSTS.size():
		var o := GD.post_space(i)
		if absf(p.y - o.y) < 10.0 and absf(p.x - o.x) < 12.0 and absf(p.z - o.z) < 8.0:
			return i
	return -1
