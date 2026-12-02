extends Node3D
## Пътна полиция по магистралата: контролни пунктове в джобове вдясно от платното
## (патрулка с мигащи лампи, двама полицаи, конуси, знаци, жълта зона за спиране,
## мобилен пост) и камери за скорост. Логиката е в police_watch.gd и GameData.

const GD := preload("res://scripts/game_data.gd")
const UI := preload("res://scripts/ui_theme.gd")

var dorm: Node3D                      # за NPC-тата (dorm.npc)
var beacon_a: StandardMaterial3D
var beacon_b: StandardMaterial3D
var blue_lights := []                 # [светлина, фаза]
var cam_flash := []                   # светкавиците на камерите
var _t := 0.0
var _flash_t := {}

var asphalt: Material
var paint_white: StandardMaterial3D
var paint_yellow: StandardMaterial3D
var cone_mesh: Mesh
var cone_band: Mesh
var cone_mat: StandardMaterial3D
var white_mat: StandardMaterial3D
var post_mat: StandardMaterial3D


func _ready() -> void:
	asphalt = load("res://world/mat_asphalt.tres")
	paint_white = _flat(Color(0.93, 0.93, 0.9), 0.6)
	paint_yellow = _flat(Color(1.0, 0.78, 0.05), 0.6)
	white_mat = _flat(Color(0.95, 0.95, 0.95), 0.4)
	post_mat = _flat(Color(0.55, 0.57, 0.6), 0.4, 0.7)
	cone_mat = _flat(Color(1.0, 0.32, 0.02), 0.5)
	var cm := CylinderMesh.new()
	cm.top_radius = 0.025
	cm.bottom_radius = 0.17
	cm.height = 0.62
	cm.radial_segments = 14
	cone_mesh = cm
	var cb := CylinderMesh.new()
	cb.top_radius = 0.085
	cb.bottom_radius = 0.112
	cb.height = 0.12
	cb.radial_segments = 14
	cone_band = cb
	beacon_a = StandardMaterial3D.new()
	beacon_a.albedo_color = Color(0.1, 0.25, 1.0)
	beacon_a.emission_enabled = true
	beacon_a.emission = Color(0.15, 0.35, 1.0)
	beacon_b = beacon_a.duplicate()
	for i in GD.POLICE.size():
		_build_cp(i)
	for k in GD.SPEED_CAMS.size():
		_build_cam(k)


func _flat(c: Color, rough := 0.5, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m


# ================================================================ пункт

func _build_cp(i: int) -> void:
	var xf := GD.police_xf(i)
	var root := Node3D.new()
	root.transform = xf
	add_child(root)
	_layby(root)
	_markings(root)
	# патрулката (гледа напред, зад нея спират камионите)
	var car := _police_car()
	car.position = GD.POLICE_CAR
	root.add_child(car)
	var bl := OmniLight3D.new()
	bl.position = GD.POLICE_CAR + Vector3(0, 2.0, 0.3)
	bl.light_color = Color(0.2, 0.4, 1.0)
	bl.omni_range = 16.0
	bl.light_energy = 0.0
	bl.distance_fade_enabled = true
	bl.distance_fade_begin = 160.0
	bl.distance_fade_length = 40.0
	root.add_child(bl)
	blue_lights.append([bl, float(i) * 0.37])
	# мобилният пост
	_booth(root, Vector3(-21.0, 0, 16.0))
	# конуси между платното и джоба (след зоната) и в началото на джоба
	for k in 9:
		_cone(root, Vector3(-8.9, 0, 9.0 + k * 5.5))
	for k in 5:
		_cone(root, Vector3(-8.9 - k * 0.55, 0, -88.0 + k * 6.0))
	# знаците преди пункта (гледат към идващите)
	_sign_board(root, Vector3(-10.8, 0, -330.0), "ПОЛИЦЕЙСКИ\nКОНТРОЛ\n300 м", Color(0.05, 0.25, 0.65), Vector2(2.2, 1.6))
	_sign_round(root, Vector3(-10.8, 0, -200.0), "60")
	_sign_round(root, Vector3(-10.8, 0, -130.0), "40")
	_sign_board(root, Vector3(-17.5, 0, -70.0), "СТОП\nПОЛИЦИЯ\n→ ДЖОБ", Color(0.75, 0.05, 0.05), Vector2(1.9, 1.7))
	_sign_round(root, Vector3(-17.5, 0, 70.0), "", true)                  # край на ограниченията
	# полицаите: единият при зоната (с лице към идващите), другият при колата
	var b := xf.basis
	if dorm != null:
		dorm.npc(xf * GD.POLICE_OFFICER, b * Vector3(0.45, 0, -1).normalized(), 5300 + i * 13, "Полицай", "police", "male" if i % 2 == 0 else "female")
		dorm.npc(xf * (GD.POLICE_CAR + Vector3(-1.8, 0, -1.4)), b * Vector3(0.3, 0, -1).normalized(), 5400 + i * 17, "Полицай", "police", "female" if i % 2 == 0 else "male")
	var name_l := Label3D.new()
	name_l.text = "ПЪТНА ПОЛИЦИЯ\n" + str(GD.POLICE[i]["name"])
	name_l.font = UI.font(900, true)
	name_l.font_size = 64
	name_l.pixel_size = 0.012
	name_l.outline_size = 12
	name_l.modulate = Color(0.55, 0.75, 1.0)
	name_l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	name_l.position = Vector3(-14.0, 7.5, 10.0)
	name_l.visibility_range_end = 500.0
	root.add_child(name_l)
	# прожектор над поста (вечер се вижда отдалеч)
	var fl := OmniLight3D.new()
	fl.position = Vector3(-19.0, 5.6, 6.0)
	fl.omni_range = 30.0
	fl.light_energy = 2.2
	fl.light_color = Color(1.0, 0.95, 0.85)
	fl.distance_fade_enabled = true
	fl.distance_fade_begin = 140.0
	fl.distance_fade_length = 40.0
	root.add_child(fl)
	var mast := MeshInstance3D.new()
	var mm := CylinderMesh.new()
	mm.top_radius = 0.06
	mm.bottom_radius = 0.09
	mm.height = 5.8
	mast.mesh = mm
	mast.material_override = post_mat
	mast.position = Vector3(-19.0, 2.9, 6.0)
	root.add_child(mast)
	var head := MeshInstance3D.new()
	var hb := BoxMesh.new()
	hb.size = Vector3(0.7, 0.25, 0.4)
	head.mesh = hb
	head.material_override = _flat(Color(0.1, 0.1, 0.11))
	head.position = Vector3(-18.8, 5.85, 6.0)
	root.add_child(head)


## Асфалтовият джоб: вход и изход с плавен наклон, 7 м широк
func _layby(root: Node3D) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var xf := root.transform
	var zs := []
	var z := -92.0
	while z <= 86.0:
		zs.append(z)
		z += 4.0
	var inner := -7.95
	for k in zs.size() - 1:
		var za: float = zs[k]
		var zb: float = zs[k + 1]
		var oa := -8.45 - 7.55 * _open(za)
		var ob := -8.45 - 7.55 * _open(zb)
		var q := [Vector3(inner, 0.037, za), Vector3(oa, 0.037, za), Vector3(ob, 0.037, zb), Vector3(inner, 0.037, zb)]
		for idx in [0, 1, 2, 0, 2, 3, 0, 2, 1, 0, 3, 2]:
			var v: Vector3 = q[idx]
			var w := xf * v
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(w.x, w.z) / 6.0)
			st.add_vertex(v)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = asphalt
	root.add_child(mi)
	# бордюр отвън
	var curb := SurfaceTool.new()
	curb.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in zs.size() - 1:
		var za: float = zs[k]
		var zb: float = zs[k + 1]
		var oa := -8.45 - 7.55 * _open(za)
		var ob := -8.45 - 7.55 * _open(zb)
		_quad(curb, Vector3(oa, 0.0, za), Vector3(ob, 0.0, zb), Vector3(ob, 0.14, zb), Vector3(oa, 0.14, za))
		_quad(curb, Vector3(oa, 0.14, za), Vector3(ob, 0.14, zb), Vector3(ob - 0.25, 0.14, zb), Vector3(oa - 0.25, 0.14, za))
	var cmi := MeshInstance3D.new()
	cmi.mesh = curb.commit()
	cmi.material_override = _flat(Color(0.72, 0.72, 0.7), 0.85)
	root.add_child(cmi)


func _open(z: float) -> float:
	return smoothstep(-92.0, -58.0, z) * (1.0 - smoothstep(56.0, 86.0, z))


func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for v in [a, b, c, a, c, d, a, c, b, a, d, c]:
		st.set_normal(Vector3.UP)
		st.add_vertex(v)


## Маркировка: линия до платното, жълтата зона за спиране с „STOP“ и надписа ПОЛИЦИЯ
func _markings(root: Node3D) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ys := SurfaceTool.new()
	ys.begin(Mesh.PRIMITIVE_TRIANGLES)
	# прекъсната линия по ръба на платното при входа и изхода
	var z := -90.0
	while z < 84.0:
		_strip(st, -8.75, z, z + 3.0, 0.18)
		z += 6.0
	# жълтата зона: рамка и диагонали
	var r: Rect2 = GD.POLICE_STOP
	_strip(ys, r.position.x + 0.1, r.position.y, r.end.y, 0.2)
	_strip(ys, r.end.x - 0.1, r.position.y, r.end.y, 0.2)
	_bar(ys, r.position.x, r.end.x, r.position.y, 0.2)
	_bar(ys, r.position.x, r.end.x, r.end.y - 0.2, 0.3)
	var zz := r.position.y + 2.0
	while zz < r.end.y - 2.0:
		var a := Vector3(r.position.x + 0.2, 0.046, zz)
		var b := Vector3(r.end.x - 0.2, 0.046, zz + 1.6)
		_diag(ys, a, b, 0.14)
		zz += 2.4
	for sti in [[st, paint_white], [ys, paint_yellow]]:
		var mi := MeshInstance3D.new()
		mi.mesh = (sti[0] as SurfaceTool).commit()
		mi.material_override = sti[1]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
	for t in [["СТОП", r.end.y + 1.6, 230, Color(1, 1, 1)], ["ПОЛИЦИЯ", r.position.y - 6.0, 150, Color(1.0, 0.8, 0.1)]]:
		var l := Label3D.new()
		l.text = t[0]
		l.font = UI.font(900, false)
		l.font_size = t[2]
		l.pixel_size = 0.01
		l.outline_size = 0
		l.modulate = t[3]
		l.basis = Basis(Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 1, 0)) * Basis().scaled(Vector3(1, 2.2, 1))
		l.position = Vector3(r.get_center().x, 0.05, t[1])
		l.visibility_range_end = 120.0
		l.shaded = true
		l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(l)


func _strip(st: SurfaceTool, x: float, z0: float, z1: float, w: float) -> void:
	_quad(st, Vector3(x - w / 2, 0.046, z0), Vector3(x - w / 2, 0.046, z1), Vector3(x + w / 2, 0.046, z1), Vector3(x + w / 2, 0.046, z0))


func _bar(st: SurfaceTool, x0: float, x1: float, z: float, w: float) -> void:
	_quad(st, Vector3(x0, 0.046, z), Vector3(x0, 0.046, z + w), Vector3(x1, 0.046, z + w), Vector3(x1, 0.046, z))


func _diag(st: SurfaceTool, a: Vector3, b: Vector3, w: float) -> void:
	var d := (b - a).normalized()
	var n := Vector3(-d.z, 0, d.x) * w * 0.5
	_quad(st, a - n, b - n, b + n, a + n)


func _cone(root: Node3D, p: Vector3) -> void:
	var c := MeshInstance3D.new()
	c.mesh = cone_mesh
	c.material_override = cone_mat
	c.position = p + Vector3(0, 0.33, 0)
	c.visibility_range_end = 220.0
	root.add_child(c)
	var b := MeshInstance3D.new()
	b.mesh = cone_band
	b.material_override = white_mat
	b.position = p + Vector3(0, 0.4, 0)
	b.visibility_range_end = 120.0
	root.add_child(b)
	var base := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.38, 0.03, 0.38)
	base.mesh = bm
	base.material_override = _flat(Color(0.05, 0.05, 0.05))
	base.position = p + Vector3(0, 0.015, 0)
	base.visibility_range_end = 120.0
	root.add_child(base)


## Патрулката: модел от Blender, бяла с надписи; лампите са общи материали (мигат заедно)
func _police_car() -> Node3D:
	var root := StaticBody3D.new()
	var model: Node3D = (load("res://models/police/police_car.glb") as PackedScene).instantiate()
	root.add_child(model)
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var m3 := mi as MeshInstance3D
		m3.visibility_range_end = 400.0
		for si in m3.mesh.get_surface_count():
			var m := m3.mesh.surface_get_material(si)
			if m == null:
				continue
			match m.resource_name:
				"Paint":
					var p := (m as StandardMaterial3D).duplicate() as StandardMaterial3D
					p.albedo_color = Color(0.94, 0.95, 0.96)
					p.metallic = 0.3
					p.roughness = 0.22
					m3.set_surface_override_material(si, p)
				"BeaconA":
					m3.set_surface_override_material(si, beacon_a)
				"BeaconB":
					m3.set_surface_override_material(si, beacon_b)
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(1.9, 1.45, 4.85)
	cs.shape = bx
	cs.position = Vector3(0, 0.75, 0)
	root.add_child(cs)
	# надписите по страните и отзад
	for s in [-1.0, 1.0]:
		var l := Label3D.new()
		l.text = "ПОЛИЦИЯ"
		l.font = UI.font(900, false)
		l.font_size = 30
		l.pixel_size = 0.01
		l.outline_size = 0
		l.modulate = Color(1, 1, 1)
		l.position = Vector3(s * 0.94, 0.56, 0.1)
		l.rotation.y = s * PI / 2
		l.shaded = true
		l.visibility_range_end = 90.0
		root.add_child(l)
	var back := Label3D.new()
	back.text = "ПОЛИЦИЯ"
	back.font = UI.font(900, false)
	back.font_size = 22
	back.pixel_size = 0.01
	back.outline_size = 0
	back.modulate = Color(0.05, 0.15, 0.5)
	back.position = Vector3(0, 0.62, -2.47)
	back.rotation.y = PI
	back.shaded = true
	back.visibility_range_end = 70.0
	root.add_child(back)
	return root


## Мобилен пост: бяла кабина със синя ивица, прозорци и надпис
func _booth(root: Node3D, p: Vector3) -> void:
	var body := StaticBody3D.new()
	body.position = p
	root.add_child(body)
	var size := Vector3(2.6, 2.5, 3.6)
	var box := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	box.mesh = bm
	box.material_override = _flat(Color(0.92, 0.93, 0.94), 0.6)
	box.position.y = size.y / 2 + 0.15
	body.add_child(box)
	var band := MeshInstance3D.new()
	var bb := BoxMesh.new()
	bb.size = Vector3(size.x + 0.02, 0.45, size.z + 0.02)
	band.mesh = bb
	band.material_override = _flat(Color(0.03, 0.12, 0.45), 0.4)
	band.position.y = 1.0
	body.add_child(band)
	var roof := MeshInstance3D.new()
	var rb := BoxMesh.new()
	rb.size = Vector3(size.x + 0.3, 0.12, size.z + 0.3)
	roof.mesh = rb
	roof.material_override = _flat(Color(0.25, 0.26, 0.28), 0.6)
	roof.position.y = size.y + 0.2
	body.add_child(roof)
	var glass := _flat(Color(0.1, 0.14, 0.2), 0.08, 0.4)
	for w in [[Vector3(size.x / 2 + 0.01, 1.75, 0.3), Vector3(0.02, 0.8, 2.2)], [Vector3(0, 1.75, size.z / 2 + 0.01), Vector3(1.6, 0.8, 0.02)], [Vector3(0, 1.75, -size.z / 2 - 0.01), Vector3(1.6, 0.8, 0.02)]]:
		var g := MeshInstance3D.new()
		var gm := BoxMesh.new()
		gm.size = w[1]
		g.mesh = gm
		g.material_override = glass
		g.position = w[0]
		body.add_child(g)
	var door := MeshInstance3D.new()
	var dm := BoxMesh.new()
	dm.size = Vector3(0.02, 2.0, 0.9)
	door.mesh = dm
	door.material_override = _flat(Color(0.75, 0.76, 0.78), 0.5)
	door.position = Vector3(size.x / 2 + 0.015, 1.15, -1.2)
	body.add_child(door)
	for blk in [Vector3(-1.0, 0.07, -1.5), Vector3(-1.0, 0.07, 1.5), Vector3(1.0, 0.07, -1.5), Vector3(1.0, 0.07, 1.5)]:
		var b := MeshInstance3D.new()
		var bbm := BoxMesh.new()
		bbm.size = Vector3(0.4, 0.15, 0.4)
		b.mesh = bbm
		b.material_override = post_mat
		b.position = blk
		body.add_child(b)
	var l := Label3D.new()
	l.text = "ПОЛИЦИЯ"
	l.font = UI.font(900, false)
	l.font_size = 52
	l.pixel_size = 0.01
	l.outline_size = 0
	l.modulate = Color(1, 1, 1)
	l.position = Vector3(size.x / 2 + 0.03, 1.0, 0.0)
	l.rotation.y = PI / 2
	l.shaded = true
	body.add_child(l)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	cs.position.y = size.y / 2 + 0.15
	body.add_child(cs)


func _post(root: Node3D, p: Vector3, h: float) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.045
	cm.bottom_radius = 0.045
	cm.height = h
	cm.radial_segments = 8
	mi.mesh = cm
	mi.material_override = post_mat
	mi.position = p + Vector3(0, h / 2, 0)
	mi.visibility_range_end = 300.0
	root.add_child(mi)


## Правоъгълна табела (лицето е към идващите, т.е. към -Z)
func _sign_board(root: Node3D, p: Vector3, text: String, col: Color, size: Vector2) -> void:
	for dx in [-size.x * 0.32, size.x * 0.32]:
		_post(root, p + Vector3(dx, 0, 0.05), 2.0 + size.y)
	var board := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(size.x, size.y, 0.05)
	board.mesh = bm
	board.material_override = _flat(col, 0.4)
	board.position = p + Vector3(0, 2.0 + size.y / 2, 0)
	board.visibility_range_end = 300.0
	root.add_child(board)
	var rim := MeshInstance3D.new()
	var rm := BoxMesh.new()
	rm.size = Vector3(size.x + 0.1, size.y + 0.1, 0.04)
	rim.mesh = rm
	rim.material_override = white_mat
	rim.position = board.position + Vector3(0, 0, 0.01)
	rim.visibility_range_end = 300.0
	root.add_child(rim)
	var l := Label3D.new()
	l.text = text
	l.font = UI.font(900, false)
	l.font_size = 40
	l.pixel_size = 0.01
	l.outline_size = 0
	l.line_spacing = -6
	l.modulate = Color(1, 1, 1)
	l.position = board.position + Vector3(0, 0, -0.035)
	l.rotation.y = PI
	l.visibility_range_end = 220.0
	root.add_child(l)


## Кръгъл знак: ограничение на скоростта (или „край на ограниченията“ при end)
func _sign_round(root: Node3D, p: Vector3, text: String, end := false) -> void:
	_post(root, p, 2.6)
	var ring := MeshInstance3D.new()
	var rm := CylinderMesh.new()
	rm.top_radius = 0.42
	rm.bottom_radius = 0.42
	rm.height = 0.04
	rm.radial_segments = 28
	ring.mesh = rm
	ring.material_override = white_mat if end else _flat(Color(0.8, 0.05, 0.05), 0.4)
	ring.position = p + Vector3(0, 2.6, 0)
	ring.rotation.x = PI / 2
	ring.visibility_range_end = 300.0
	root.add_child(ring)
	if not end:
		var disc := MeshInstance3D.new()
		var dm := CylinderMesh.new()
		dm.top_radius = 0.33
		dm.bottom_radius = 0.33
		dm.height = 0.05
		dm.radial_segments = 28
		disc.mesh = dm
		disc.material_override = white_mat
		disc.position = ring.position
		disc.rotation.x = PI / 2
		disc.visibility_range_end = 300.0
		root.add_child(disc)
	if end:
		var bar := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.8, 0.06, 0.03)
		bar.mesh = bm
		bar.material_override = _flat(Color(0.1, 0.1, 0.1))
		bar.position = ring.position + Vector3(0, 0, -0.04)
		bar.rotation.z = -0.75
		root.add_child(bar)
		return
	var l := Label3D.new()
	l.text = text
	l.font = UI.font(900, false)
	l.font_size = 40
	l.pixel_size = 0.01
	l.outline_size = 0
	l.modulate = Color(0.05, 0.05, 0.05)
	l.position = ring.position + Vector3(0, 0, -0.04)
	l.rotation.y = PI
	l.visibility_range_end = 160.0
	root.add_child(l)


# ================================================================ камери за скорост

func _build_cam(k: int) -> void:
	var h := GD.highway_at(float(GD.SPEED_CAMS[k]))
	var c: Vector2 = h[0]
	var t: Vector2 = h[1]
	var flashes := []
	for dir in [-1.0, 1.0]:
		# камерата е вдясно от платното на тази посока; табела 250 м преди нея
		var z := Vector3(t.x, 0, t.y) * float(dir)
		var b := Basis(Vector3.UP.cross(z), Vector3.UP, z)
		var root := Node3D.new()
		root.transform = Transform3D(b, Vector3(c.x, 0, c.y))
		add_child(root)
		var pole := MeshInstance3D.new()
		var pm := CylinderMesh.new()
		pm.top_radius = 0.09
		pm.bottom_radius = 0.12
		pm.height = 4.6
		pole.mesh = pm
		pole.material_override = post_mat
		pole.position = Vector3(-10.4, 2.3, 0)
		pole.visibility_range_end = 400.0
		root.add_child(pole)
		var box := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.55, 0.6, 0.85)
		box.mesh = bm
		box.material_override = _flat(Color(0.85, 0.86, 0.82), 0.4)
		box.position = Vector3(-10.3, 4.85, 0)
		box.visibility_range_end = 400.0
		root.add_child(box)
		var stripe := MeshInstance3D.new()
		var sm := BoxMesh.new()
		sm.size = Vector3(0.56, 0.12, 0.86)
		stripe.mesh = sm
		stripe.material_override = paint_yellow
		stripe.position = box.position + Vector3(0, -0.18, 0)
		root.add_child(stripe)
		var lens := MeshInstance3D.new()
		var lm := CylinderMesh.new()
		lm.top_radius = 0.12
		lm.bottom_radius = 0.12
		lm.height = 0.06
		lens.mesh = lm
		lens.material_override = _flat(Color(0.03, 0.03, 0.05), 0.05, 0.6)
		lens.rotation.x = PI / 2
		lens.position = box.position + Vector3(0.1, 0.05, -0.44)
		root.add_child(lens)
		var hood := MeshInstance3D.new()
		var hm := BoxMesh.new()
		hm.size = Vector3(0.6, 0.05, 0.3)
		hood.mesh = hm
		hood.material_override = box.material_override
		hood.position = box.position + Vector3(0, 0.32, -0.5)
		root.add_child(hood)
		var fl := OmniLight3D.new()
		fl.position = box.position + Vector3(0, 0, -0.8)
		fl.light_color = Color(1, 1, 1)
		fl.light_energy = 0.0
		fl.omni_range = 18.0
		root.add_child(fl)
		flashes.append(fl)
		# табелата „Контрол на скоростта“ и ограничението
		_sign_board(root, Vector3(-10.9, 0, -250.0), "КОНТРОЛ НА\nСКОРОСТТА", Color(0.05, 0.25, 0.65), Vector2(2.0, 1.1))
		_sign_round(root, Vector3(-10.9, 0, -235.0), str(GD.SPEED_LIMIT_HW))
	cam_flash.append(flashes)


## Светкавица на камерата (при глоба)
func flash(k: int) -> void:
	if k >= 0 and k < cam_flash.size():
		_flash_t[k] = 0.35


func _process(delta: float) -> void:
	_t += delta
	# двойно мигане на сините лампи: A-A ... B-B ...
	var ph := fmod(_t * 1.6, 1.0)
	var a_on := (ph < 0.08) or (ph > 0.16 and ph < 0.24)
	var b_on := (ph > 0.5 and ph < 0.58) or (ph > 0.66 and ph < 0.74)
	beacon_a.emission_energy_multiplier = 5.0 if a_on else 0.15
	beacon_b.emission_energy_multiplier = 5.0 if b_on else 0.15
	for bl in blue_lights:
		(bl[0] as OmniLight3D).light_energy = 2.2 if (a_on or b_on) else 0.0
	for k in _flash_t.keys():
		_flash_t[k] = float(_flash_t[k]) - delta
		var e := 0.0
		if float(_flash_t[k]) > 0.0:
			e = 6.0 if fmod(float(_flash_t[k]), 0.2) > 0.1 else 0.0
		else:
			_flash_t.erase(k)
		for fl in cam_flash[k]:
			(fl as OmniLight3D).light_energy = e
