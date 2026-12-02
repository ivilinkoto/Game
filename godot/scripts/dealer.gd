extends Node3D
## Автосалоните: остъклен шоурум в града (влиза се пеша), камиони на подиумите и на паркинга,
## продавач на гишето (маркер „КАТАЛОГ“ – отваря dealer_ui.gd) и консултант до камионите.
## Камионите за показ са само модели (без физика) с кутии за удари.

const GD := preload("res://scripts/game_data.gd")
const UI := preload("res://scripts/ui_theme.gd")
const Models := preload("res://scripts/truck_models.gd")
const TruckScript := preload("res://scripts/truck.gd")

var dorm: Node3D                     # маркерите и NPC-тата (dorm.gd)
var turntables := []                 # въртящите се подиуми
var scene: PackedScene
var _t := 0.0

# подиумите вътре (локално, +Z е към улицата): [позиция, ъгъл, въртящ се]
const PODS := [[Vector3(-10.5, 0.21, 1.5), 0.75, false], [Vector3(10.5, 0.21, 1.5), -0.75, false], [Vector3(0, 0.21, -4.6), 0.0, true]]
# какво стои къде във всеки салон (6 модела: 3 вътре, 3 на паркинга)
const LAYOUT := [
	["aero", "pirin", "hauler", "klasik", "heavy", "titan"],
	["heavy", "titan", "pirin", "aero", "klasik", "hauler"],
	["pirin", "hauler", "titan", "heavy", "aero", "klasik"],
]
const SHOW_COLORS := [Color(0.07, 0.2, 0.55), Color(0.93, 0.93, 0.95), Color(0.62, 0.05, 0.05), Color(0.1, 0.36, 0.2),
	Color(0.9, 0.62, 0.08), Color(0.08, 0.08, 0.09), Color(0.82, 0.26, 0.05), Color(0.45, 0.47, 0.5)]


func _ready() -> void:
	scene = load("res://models/dealer/dealer.glb")
	for i in GD.DEALERS.size():
		_build(i)


func _build(i: int) -> void:
	var dl: Dictionary = GD.DEALERS[i]
	var b := GD.dealer_basis(i)
	var bld: Node3D = scene.instantiate()
	bld.position = dl["pos"]
	bld.basis = b
	add_child(bld)
	_glass(bld)
	# надписи: на фронтона и на тотема
	var sign := Label3D.new()
	sign.text = "АВТОСАЛОН"
	sign.font = UI.font(900, true)
	sign.font_size = 170
	sign.pixel_size = 0.01
	sign.outline_size = 0
	sign.modulate = Color(0.98, 0.98, 1.0)
	sign.position = GD.dealer_world(i, Vector3(-6.0, 7.95, GD.DEALER_SIZE.y * 0.5 + 0.36))
	sign.basis = b
	sign.visibility_range_end = 350.0
	add_child(sign)
	var brand := Label3D.new()
	brand.text = "CARGO STATE  ·  КАМИОНИ"
	brand.font = UI.font(800, true)
	brand.font_size = 64
	brand.pixel_size = 0.01
	brand.outline_size = 0
	brand.modulate = Color(1, 0.86, 0.8)
	brand.position = GD.dealer_world(i, Vector3(9.0, 7.95, GD.DEALER_SIZE.y * 0.5 + 0.36))
	brand.basis = b
	brand.visibility_range_end = 250.0
	add_child(brand)
	var wall := Label3D.new()
	wall.text = "НОВИТЕ КАМИОНИ\nТУК И СЕГА"
	wall.font = UI.font(900, true)
	wall.font_size = 110
	wall.pixel_size = 0.01
	wall.outline_size = 0
	wall.modulate = Color(1, 1, 1)
	wall.position = GD.dealer_world(i, Vector3(0, 5.2, -GD.DEALER_SIZE.y * 0.5 + 0.52))
	wall.basis = b
	wall.visibility_range_end = 80.0
	add_child(wall)
	for k in 2:
		var tot := Label3D.new()
		tot.text = "САЛОН\nКАМИОНИ"
		tot.font = UI.font(900, true)
		tot.font_size = 46
		tot.pixel_size = 0.01
		tot.outline_size = 0
		tot.position = GD.dealer_world(i, Vector3(22.5, 5.8, 16.0 + (0.38 if k == 0 else -0.38)))
		tot.basis = b * Basis(Vector3.UP, 0.0 if k == 0 else PI)
		tot.visibility_range_end = 200.0
		add_child(tot)
	var name_l := Label3D.new()
	name_l.text = dl["name"]
	name_l.font_size = 90
	name_l.pixel_size = 0.012
	name_l.outline_size = 12
	name_l.modulate = Color(1.0, 0.82, 0.45)
	name_l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	name_l.position = GD.dealer_world(i, Vector3(0, 12.0, 0))
	name_l.visibility_range_end = 700.0
	add_child(name_l)
	for lp in [Vector3(-8, 6.5, 0), Vector3(8, 6.5, 0), Vector3(0, 6.5, -6)]:
		var l := OmniLight3D.new()
		l.position = GD.dealer_world(i, lp)
		l.omni_range = 14.0
		l.light_energy = 0.9
		l.light_color = Color(1.0, 0.97, 0.92)
		l.distance_fade_enabled = true
		l.distance_fade_begin = 90.0
		l.distance_fade_length = 30.0
		add_child(l)
	# камионите: 3 на подиумите, 3 на паркинга
	var lay: Array = LAYOUT[i % LAYOUT.size()]
	for k in 3:
		var pod: Array = PODS[k]
		var xf := Transform3D(b * Basis(Vector3.UP, float(pod[1])), GD.dealer_world(i, pod[0]))
		var col: Color = SHOW_COLORS[(i * 3 + k) % SHOW_COLORS.size()]
		if pod[2]:
			var turn := Node3D.new()
			turn.transform = xf
			add_child(turn)
			turntables.append(turn)
			turn.add_child(display(lay[k], col, Transform3D.IDENTITY, false))
			var sb := StaticBody3D.new()                     # въртящият се камион – кръгла преграда
			var cs := CollisionShape3D.new()
			var cy := CylinderShape3D.new()
			cy.radius = 5.0
			cy.height = 3.0
			cs.shape = cy
			sb.position = xf.origin + Vector3(0, 1.5, 0)
			sb.add_child(cs)
			add_child(sb)
		else:
			add_child(display(lay[k], col, xf, true))
	for k in 3:
		var pos := GD.dealer_world(i, Vector3(-27.0 - k * 6.0, 0.0, -1.0))
		var xf := Transform3D(b * Basis(Vector3.UP, 0.25), pos)
		add_child(display(lay[3 + k], SHOW_COLORS[(i * 3 + k + 4) % SHOW_COLORS.size()], xf, true))
	# табелка над мястото, където чака новият камион
	var bay := Label3D.new()
	bay.text = "ИЗДАВАНЕ НА\nНОВИ КАМИОНИ"
	bay.font = UI.font(900, true)
	bay.font_size = 60
	bay.pixel_size = 0.01
	bay.outline_size = 10
	bay.modulate = Color(1.0, 0.85, 0.4)
	bay.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	bay.position = GD.dealer_world(i, GD.DEALER_BAY + Vector3(0, 4.5, -6.0))
	bay.visibility_range_end = 120.0
	add_child(bay)
	# хора: продавач на гишето и консултант при камионите
	dorm.npc(GD.dealer_world(i, Vector3(-12.6, 0.05, -8.15)), b * Vector3(0, 0, 1), 900 + i * 7, "Продавач", "", "male" if i != 1 else "female")
	dorm.npc(GD.dealer_world(i, Vector3(-5.8, 0.05, 3.2)), b * Vector3(-0.6, 0, 1).normalized(), 950 + i * 11, "Консултант", "", "female" if i != 1 else "male")
	dorm._marker(GD.dealer_world(i, GD.DEALER_DESK), "Продавач · каталог", "dealer", [i])


## Стъклата на шоурума – прозрачни, за да се виждат камионите отвън
func _glass(n: Node) -> void:
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = (mi as MeshInstance3D).mesh
		for si in mesh.get_surface_count():
			var m := mesh.surface_get_material(si) as StandardMaterial3D
			if m != null and m.resource_name == "DlGlass":
				var g := m.duplicate() as StandardMaterial3D
				g.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				g.albedo_color = Color(0.7, 0.8, 0.88, 0.14)
				g.metallic = 0.3
				g.roughness = 0.03
				g.cull_mode = BaseMaterial3D.CULL_DISABLED
				(mi as MeshInstance3D).set_surface_override_material(si, g)


## Камион за показ: моделът с колелата, боядисан, с кутии за удари (ако solid). xf – на земята.
static func display(id: String, col: Color, xf: Transform3D, solid := false, far := 160.0) -> Node3D:
	if not Models.MODELS.has(id):
		id = "titan"
	var g: Dictionary = Models.MODELS[id]
	var root: Node3D = StaticBody3D.new() if solid else Node3D.new()
	root.transform = xf
	var model: Node3D = (load(str(g["glb"])) as PackedScene).instantiate()
	root.add_child(model)
	var body := model.get_node("Body") as MeshInstance3D
	var pm := TruckScript.own_material(body, "Paint")
	pm.albedo_color = col
	pm.metallic = 0.5
	pm.roughness = 0.2
	pm.clearcoat_enabled = true
	pm.clearcoat = 1.0
	var glass := TruckScript.own_material(body, "Glass")
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.albedo_color = Color(0.1, 0.14, 0.18, 0.35)
	glass.metallic = 0.5
	glass.roughness = 0.04
	var ch := TruckScript.own_material(body, "Chrome")
	ch.metallic = 1.0
	ch.roughness = 0.06
	for n in model.get_children():
		if n is GeometryInstance3D:
			(n as GeometryInstance3D).visibility_range_end = far
	var wf: MeshInstance3D = model.get_node("WheelFront")
	var wr: MeshInstance3D = model.get_node("WheelRear")
	wf.visible = false
	wr.visible = false
	for w in g["wheels"]:
		for x in [-1.1, 1.1]:
			var mi := MeshInstance3D.new()
			mi.mesh = wf.mesh if w[1] else wr.mesh
			mi.position = Vector3(x, 0.55, w[0])
			if x < 0:
				mi.rotation.y = PI
			if not w[1]:
				mi.position.x -= signf(x) * TruckScript.DUAL_INSET
			mi.visibility_range_end = far
			model.add_child(mi)
	if solid:
		for sh in g["shapes"]:
			var cs := CollisionShape3D.new()
			var bx := BoxShape3D.new()
			bx.size = sh[0]
			cs.shape = bx
			cs.position = (sh[1] as Vector3) + Vector3(0, -TruckScript.BODY_Y, 0)
			root.add_child(cs)
	return root


func _process(delta: float) -> void:
	_t -= delta
	for t in turntables:
		(t as Node3D).rotate_y(delta * 0.25)
