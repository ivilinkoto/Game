extends SceneTree
## Изгражда 3D света по данните в scripts/game_data.gd и го записва в world/world.scn.
##   xvfb-run godot --rendering-driver opengl3 --path godot -s res://tools/build_world.gd
## (с графика: без нея Godot не пази позициите на дърветата в MultiMesh)
## (преди това: python3 tools/make_textures.py и godot --headless --import)
##
## Светът се прави предварително, за да се зарежда бързо на таблета.

const GD := preload("res://scripts/game_data.gd")
const Pbr := preload("res://scripts/pbr.gd")
const CELL := 16.0
const R_FLAT := 34.0          # до толкова метра от път/двор теренът е равен (височина 0)
const R_BLEND := 170.0        # оттам до тук плавно преминава в хълмове

var wroot: Node3D
var nx := 0
var nz := 0
var hmap := PackedFloat32Array()
var dist := PackedFloat32Array()
var rng := RandomNumberGenerator.new()
var noise := FastNoiseLite.new()
var noise2 := FastNoiseLite.new()
var mats := {}
var roads := []
var junctions := PackedVector2Array()
var tool_cache := {}            # материал -> SurfaceTool (обединяване на сградите)
var city_body: StaticBody3D
var city                         # tools/city_gen.gd


func _initialize() -> void:
	rng.seed = 2026
	noise.seed = 11
	noise.frequency = 0.004
	noise2.seed = 23
	noise2.frequency = 0.0015
	noise2.fractal_octaves = 5
	wroot = Node3D.new()
	wroot.name = "World"
	_materials()
	roads = GD.all_roads()
	_find_junctions()
	city = preload("res://tools/city_gen.gd").new(self)
	city.plan()
	_distance_field()
	_heights()
	_terrain()
	_water()
	_far_ground()
	_roads()
	_highway_furniture()
	city_body = StaticBody3D.new()
	city_body.name = "Buildings"
	wroot.add_child(city_body)
	_cities()
	_depots()
	_stations()
	_service_yards()
	_flush_buildings()
	city.build()
	_trees()
	_signs()
	_own(wroot, wroot)
	var ps := PackedScene.new()
	var err := ps.pack(wroot)
	print("pack: ", err)
	print("save: ", ResourceSaver.save(ps, "res://world/world.scn", ResourceSaver.FLAG_COMPRESS))
	quit()


func _own(n: Node, owner_node: Node) -> void:
	for c in n.get_children():
		c.owner = owner_node
		_own(c, owner_node)


# ================================================================ материали

func _tex(name: String) -> Texture2D:
	return load("res://world/tex/%s.png" % name)


func _save_mat(name: String, m: Material) -> Material:
	var path := "res://world/mat_%s.tres" % name
	ResourceSaver.save(m, path)
	m.take_over_path(path)
	mats[name] = m
	return m


func _std(name: String, tex := "", color := Color.WHITE, rough := 0.9, metal := 0.0, triplanar := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	if tex != "":
		m.albedo_texture = _tex(tex)
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if triplanar > 0.0:
		m.uv1_triplanar = true
		m.uv1_world_triplanar = true
		m.uv1_scale = Vector3.ONE / triplanar
	_save_mat(name, m)
	return m


func _facade(name: String, tex: String, tile: float) -> void:
	var m := _std(name, tex, Color.WHITE, 0.85, 0.0, tile)
	m.emission_enabled = true
	m.emission_texture = _tex(tex + "_lit")
	m.emission = Color(1, 1, 1)
	m.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY      # светят само прозорците
	m.emission_energy_multiplier = 0.0           # нощем се включва от играта
	ResourceSaver.save(m, "res://world/mat_%s.tres" % name)


func _materials() -> void:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
// Терен: трева, скали и пясък (PBR текстури от Poly Haven), смесени по наклон и височина.
uniform sampler2D grass_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand_nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 wpos;
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 uv = wpos.xz / 9.0;
	vec3 g = texture(grass_tex, uv).rgb * vec3(0.55, 0.78, 0.38);
	vec3 macro = texture(grass_tex, uv * 0.061 + 0.3).rgb;
	g = mix(g, g * (0.55 + macro * 0.9), 0.5);
	vec3 r = texture(rock_tex, uv * 0.35).rgb;
	vec3 sd = texture(sand_tex, uv * 0.8).rgb;
	vec3 c = mix(g, r, COLOR.r);
	c = mix(c, vec3(0.92, 0.94, 0.97), COLOR.g);
	c = mix(c, sd, COLOR.b);
	ALBEDO = c;
	vec3 n = mix(texture(grass_nrm, uv).rgb, texture(rock_nrm, uv * 0.35).rgb, COLOR.r);
	n = mix(n, texture(sand_nrm, uv * 0.8).rgb, COLOR.b);
	NORMAL_MAP = mix(n, vec3(0.5, 0.5, 1.0), COLOR.g);
	NORMAL_MAP_DEPTH = 1.2;
	ROUGHNESS = mix(0.95, 0.6, COLOR.g);
}
"""
	ResourceSaver.save(sh, "res://world/terrain.gdshader")
	sh.take_over_path("res://world/terrain.gdshader")
	var tm := ShaderMaterial.new()
	tm.shader = sh
	for k in ["grass", "rock", "sand"]:
		tm.set_shader_parameter(k + "_tex", load("res://assets/pbr/%s/albedo.jpg" % k))
		tm.set_shader_parameter(k + "_nrm", load("res://assets/pbr/%s/normal.jpg" % k))
	_save_mat("terrain", tm)

	_save_mat("asphalt", Pbr.make("asphalt", 0.75, Color(0.92, 0.92, 0.95), "uv"))
	_save_mat("asphalt_dark", Pbr.make("asphalt", 0.75, Color(0.72, 0.72, 0.75), "uv"))
	_std("marking", "", Color(0.92, 0.92, 0.88), 0.6)
	_std("marking_y", "", Color(0.95, 0.75, 0.15), 0.6)
	_save_mat("concrete", Pbr.make("concrete", 4.0, Color(1.15, 1.15, 1.12), "world"))
	_save_mat("barrier", Pbr.make("concrete", 2.5, Color(1.4, 1.4, 1.38), "world"))
	_save_mat("guardrail", Pbr.make("metal", 2.0, Color(1.1, 1.1, 1.12), "world"))
	_save_mat("post", Pbr.make("metal", 1.0, Color(0.6, 0.6, 0.62), "world"))
	_facade("panel", "panel", 6.0)
	_facade("office", "office", 9.0)
	_facade("house", "house", 6.0)
	_facade("house2", "house2", 6.0)
	_save_mat("warehouse", Pbr.make("corrugated", 2.5, Color(1.0, 1.0, 1.02), "world"))
	_save_mat("roof", Pbr.make("concrete", 5.0, Color(0.75, 0.75, 0.74), "world"))
	_save_mat("roof_tiles", Pbr.make("roof_tiles", 2.5, Color.WHITE, "world"))
	_std("plaster", "", Color(0.93, 0.9, 0.82), 0.8)
	var gold := _std("gold", "", Color(1.0, 0.78, 0.3), 0.3, 0.55)
	gold.emission_enabled = true
	gold.emission = Color(0.35, 0.22, 0.05)
	ResourceSaver.save(gold, "res://world/mat_gold.tres")
	_std("green_dome", "", Color(0.35, 0.6, 0.5), 0.4, 0.6)
	_std("yellow", "", Color(0.95, 0.72, 0.1), 0.5, 0.3)
	_std("white", "", Color(0.95, 0.95, 0.95), 0.5)
	_std("dark", "", Color(0.1, 0.1, 0.11), 0.6, 0.3)
	_std("fascia", "", Color(0.1, 0.45, 0.25), 0.4)
	_std("sign_green", "", Color(0.0, 0.42, 0.22), 0.5)
	_std("sign_blue", "", Color(0.05, 0.25, 0.6), 0.5)
	_std("glass_shop", "", Color(0.3, 0.45, 0.55), 0.1, 0.5)
	# ---- сгради и декор (models/city, models/props): имената са като в Blender, с малки букви
	var facade := Pbr.make("plaster", 3.0, Color(1.45, 1.42, 1.38), "world", 0.6)
	facade.vertex_color_use_as_albedo = true             # всяка сграда има свой цвят
	_save_mat("bfacade", facade)
	_save_mat("btrim", Pbr.make("plaster", 3.0, Color(1.55, 1.55, 1.52), "world", 0.4))
	_save_mat("bbase", Pbr.make("concrete", 3.0, Color(0.62, 0.62, 0.62), "world"))
	_save_mat("bframe", _std("bframe", "", Color(0.15, 0.16, 0.17), 0.5, 0.4))
	_save_mat("broof", Pbr.make("concrete", 4.0, Color(0.42, 0.42, 0.43), "world"))
	_save_mat("btiles", Pbr.make("roof_tiles", 2.5, Color.WHITE, "world"))
	_save_mat("bmetal", Pbr.make("corrugated", 2.0, Color(0.95, 0.97, 1.0), "world"))
	_save_mat("bconcrete", Pbr.make("concrete", 3.0, Color(1.05, 1.05, 1.03), "world"))
	_save_mat("bstone", Pbr.make("stone", 2.5, Color.WHITE, "world"))
	_save_mat("bwood", Pbr.make("wood", 2.0, Color(0.75, 0.62, 0.5), "world"))
	_save_mat("bbrick", Pbr.make("brick", 3.0, Color.WHITE, "world"))
	_save_mat("bsign", _std("bsign", "", Color(0.92, 0.38, 0.1), 0.5))
	_save_mat("bcopper", _std("bcopper", "", Color(0.35, 0.6, 0.5), 0.4, 0.6))
	_save_mat("bgold", mats["gold"])
	_save_mat("paving", Pbr.make("paving", 3.0, Color(1.05, 1.05, 1.05), "world"))
	_save_mat("cobble", Pbr.make("stone", 1.5, Color(0.85, 0.82, 0.78), "world"))
	_save_mat("soil", Pbr.make("soil", 6.0, Color.WHITE, "world"))
	_save_mat("field_soil", Pbr.make("soil", 7.0, Color(0.95, 0.85, 0.75), "world"))
	_save_mat("field_wheat", Pbr.make("grass", 4.0, Color(1.55, 1.25, 0.5), "world"))
	_save_mat("field_green", Pbr.make("grass", 4.0, Color(0.75, 1.05, 0.55), "world"))
	_save_mat("field_sunflower", Pbr.make("grass", 3.0, Color(1.4, 1.25, 0.35), "world"))
	# прозорци: денем тъмно стъкло, нощем светят на случаен принцип (по положение в света)
	var wsh := Shader.new()
	wsh.code = """
shader_type spatial;
// Прозорци: отразяващо стъкло; нощем част от тях светят (всеки прозорец сам решава по мястото си).
uniform float night = 0.0;
uniform vec3 glass : source_color = vec3(0.2, 0.26, 0.32);
varying vec3 wpos;
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
float hash(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.71, 0.113, 0.419));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}
void fragment() {
	vec3 cell = floor(wpos / vec3(1.7, 2.9, 1.7));
	float h = hash(cell);
	float sky = clamp(NORMAL.y * 0.5 + 0.5, 0.0, 1.0);
	ALBEDO = glass * (0.8 + 0.4 * hash(cell + 3.0));
	METALLIC = 0.7;
	ROUGHNESS = 0.06;
	float lit = step(h, 0.36) * night;
	vec3 warm = mix(vec3(1.0, 0.72, 0.42), vec3(0.78, 0.86, 1.0), step(0.72, fract(h * 7.0)));
	EMISSION = warm * lit * (0.6 + 1.4 * fract(h * 13.0));
}
"""
	ResourceSaver.save(wsh, "res://world/window.gdshader")
	wsh.take_over_path("res://world/window.gdshader")
	var wm := ShaderMaterial.new()
	wm.shader = wsh
	_save_mat("window", wm)
	mats["bglass"] = wm
	var leaf := _std("pleaf", "", Color(0.2, 0.33, 0.13), 0.9)
	leaf.vertex_color_use_as_albedo = true
	ResourceSaver.save(leaf, "res://world/mat_pleaf.tres")
	var leafd := _std("pleafdark", "", Color(0.12, 0.24, 0.12), 0.9)
	leafd.vertex_color_use_as_albedo = true
	ResourceSaver.save(leafd, "res://world/mat_pleafdark.tres")
	_save_mat("pbark", Pbr.make("wood", 1.0, Color(0.5, 0.4, 0.32), "world"))
	_std("psteel", "", Color(0.6, 0.62, 0.65), 0.45, 0.7)
	_std("pdark", "", Color(0.08, 0.08, 0.09), 0.5, 0.3)
	_std("pwhite", "", Color(0.93, 0.94, 0.95), 0.5)
	var lampm := _std("plamp", "", Color(1.0, 0.96, 0.85), 0.3)
	lampm.emission_enabled = true
	lampm.emission = Color(1.0, 0.85, 0.6)
	lampm.emission_energy_multiplier = 0.0              # нощем се включва от играта
	ResourceSaver.save(lampm, "res://world/mat_plamp.tres")
	for k in [["pred", Color(0.9, 0.1, 0.08)], ["pamber", Color(1.0, 0.6, 0.05)], ["pgreenl", Color(0.1, 0.9, 0.3)]]:
		var lm := _std(k[0], "", k[1], 0.3)
		lm.emission_enabled = true
		lm.emission = k[1]
		lm.emission_energy_multiplier = 1.5
		ResourceSaver.save(lm, "res://world/mat_%s.tres" % k[0])
	_std("phay", "", Color(0.82, 0.7, 0.36), 0.95)
	var bb := _std("pbillboard", "", Color.WHITE, 0.5)
	bb.vertex_color_use_as_albedo = true                # всеки билборд е различна „реклама“ (цвят)
	ResourceSaver.save(bb, "res://world/mat_pbillboard.tres")
	var cp := StandardMaterial3D.new()
	cp.vertex_color_use_as_albedo = true                # паркираните коли са в различни цветове
	cp.metallic = 0.3
	cp.roughness = 0.25
	cp.clearcoat_enabled = true
	cp.clearcoat = 0.8
	_save_mat("car_paint", cp)
	_std("car_glass", "", Color(0.04, 0.05, 0.06), 0.05, 0.7)
	_std("car_dark", "", Color(0.04, 0.045, 0.05), 0.35, 0.3)
	_std("car_light", "", Color(0.75, 0.77, 0.8), 0.25, 0.8)

	var water := StandardMaterial3D.new()
	water.albedo_color = Color(0.08, 0.28, 0.42, 0.88)
	water.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	water.roughness = 0.08
	water.metallic = 0.3
	_save_mat("water", water)
	var tree := StandardMaterial3D.new()
	tree.cull_mode = BaseMaterial3D.CULL_DISABLED
	tree.vertex_color_use_as_albedo = true
	tree.roughness = 0.9
	_save_mat("tree", tree)
	var cont := StandardMaterial3D.new()
	cont.vertex_color_use_as_albedo = true
	cont.roughness = 0.6
	cont.metallic = 0.3
	_save_mat("vcolor", cont)


# ================================================================ терен

func _cell(i: int, j: int) -> Vector2:
	return Vector2(GD.MAP_MIN.x + i * CELL, GD.MAP_MIN.y + j * CELL)


func _find_junctions() -> void:
	# Краищата на всички пътища без магистралата + пресичанията в градовете
	for r in roads.slice(1):
		var pts: PackedVector2Array = r["pts"]
		junctions.append(pts[0])
		junctions.append(pts[pts.size() - 1])
	for c in GD.CITIES:
		for x in c["xs"]:
			for z in c["zs"]:
				junctions.append(Vector2(x, z))


func _near_junction(p: Vector2, r: float) -> bool:
	for j in junctions:
		if j.distance_to(p) < r:
			return true
	return false


func _stamp(p: Vector2, extra: float) -> void:
	var reach := R_BLEND + extra
	var i0 := int((p.x - reach - GD.MAP_MIN.x) / CELL)
	var i1 := int((p.x + reach - GD.MAP_MIN.x) / CELL) + 1
	var j0 := int((p.y - reach - GD.MAP_MIN.y) / CELL)
	var j1 := int((p.y + reach - GD.MAP_MIN.y) / CELL) + 1
	for j in range(maxi(j0, 0), mini(j1, nz - 1) + 1):
		for i in range(maxi(i0, 0), mini(i1, nx - 1) + 1):
			var d := maxf(0.0, _cell(i, j).distance_to(p) - extra)
			var k := j * nx + i
			if d < dist[k]:
				dist[k] = d


func _distance_field() -> void:
	nx = int((GD.MAP_MAX.x - GD.MAP_MIN.x) / CELL) + 1
	nz = int((GD.MAP_MAX.y - GD.MAP_MIN.y) / CELL) + 1
	dist.resize(nx * nz)
	dist.fill(1e9)
	for r in roads:
		var pts: PackedVector2Array = r["pts"]
		for i in pts.size() - 1:
			var n := maxi(1, int(pts[i].distance_to(pts[i + 1]) / 6.0))
			for k in n:
				_stamp(pts[i].lerp(pts[i + 1], float(k) / n), r["w"] / 2.0)
	# Градовете, дворовете и бензиностанциите са равни
	for c in GD.CITIES:
		var xs: Array = c["xs"]
		var zs: Array = c["zs"]
		var x := float(xs[0]) - 30.0
		while x <= float(xs[xs.size() - 1]) + 30.0:
			var z := float(zs[0]) - 30.0
			while z <= float(zs[zs.size() - 1]) + 30.0:
				_stamp(Vector2(x, z), 12.0)
				z += 24.0
			x += 24.0
	for d in GD.DEPOTS:
		var p: Vector3 = d["pos"]
		var dir: Vector3 = d["dir"]
		_stamp(Vector2(p.x, p.z), 40.0)
		_stamp(Vector2(p.x, p.z) - Vector2(dir.x, dir.z) * 45.0, 35.0)
	for s in GD.STATIONS:
		var p: Vector3 = s["pos"]
		_stamp(Vector2(p.x, p.z), 50.0 if s["kind"] == "service" else 35.0)
	var scp: Vector3 = GD.SCHOOL["pos"]          # автошколата и полигонът
	_stamp(Vector2(scp.x, scp.z), 20.0)
	_stamp(GD.SCHOOL_YARD.get_center(), 50.0)
	for dl in GD.DEALERS:                       # автосалоните: сградата + паркингите
		var dp: Vector3 = dl["pos"]
		_stamp(Vector2(dp.x, dp.z), 30.0)
		_stamp(Vector2(dp.x - 34.0, dp.z), 20.0)
		_stamp(Vector2(dp.x + 34.0, dp.z), 20.0)
	for po in GD.POSTS:                         # пощите
		var pp: Vector3 = po["pos"]
		_stamp(Vector2(pp.x, pp.z), 20.0)
		_stamp(Vector2(pp.x, pp.z) + Vector2(0, -18.0), 18.0)
	for dm in GD.DORMS:                         # общежитията: сградата + паркингът
		var p: Vector3 = dm["pos"]
		_stamp(Vector2(p.x, p.z), 26.0)
		_stamp(Vector2(p.x, p.z) + Vector2(0, -24.0), 24.0)
	for s in GD.SERVICES:                       # автосервизите: халето + двор пред него
		var p: Vector3 = s["pos"]
		var d: Vector3 = s["dir"]
		_stamp(Vector2(p.x, p.z), 30.0)
		_stamp(Vector2(p.x, p.z) + Vector2(d.x, d.z) * 25.0, 25.0)
	_stamp(Vector2(2520, 690), 60.0)          # пристанището
	for st in city.stamps:                     # новите сгради (предградия, ферми)
		_stamp(st[0], st[1])


func _base_h(x: float, z: float) -> float:
	var h := noise.get_noise_2d(x, z) * 9.0 + 5.0
	var ridge := 0.75 + 0.25 * noise2.get_noise_2d(x * 2.0, z * 2.0)
	h += 300.0 * smoothstep(-950.0, -1550.0, z) * ridge                                       # Стара планина
	h += 440.0 * exp(-(pow(x + 2260.0, 2) + pow(z - 560.0, 2)) / (2.0 * 400.0 * 400.0)) * ridge  # Витоша
	var rh := smoothstep(-1500.0, -1000.0, x) * (1.0 - smoothstep(1100.0, 1500.0, x))
	h += 300.0 * smoothstep(480.0, 1150.0, z) * rh * ridge                                    # Родопите
	h += 160.0 * smoothstep(750.0, 1350.0, z) * smoothstep(1400.0, 1800.0, x) * ridge        # Странджа
	h += 55.0 * smoothstep(-800.0, -1000.0, z) * smoothstep(-1700.0, -1300.0, x) * (1.0 - smoothstep(600.0, 1000.0, x))  # Средна гора
	for t in [Vector3(-420, 45, -60), Vector3(-400, 38, 110), Vector3(330, 30, 260)]:          # тепетата
		h += t.y * exp(-(pow(x - t.x, 2) + pow(z - t.z, 2)) / (2.0 * 55.0 * 55.0))
	return h


func _heights() -> void:
	hmap.resize(nx * nz)
	for j in nz:
		for i in nx:
			var p := _cell(i, j)
			var k := j * nx + i
			var h := _base_h(p.x, p.y) * smoothstep(R_FLAT, R_BLEND, dist[k])
			if p.x > GD.SEA_X:
				h = lerpf(h, -9.0, smoothstep(GD.SEA_X, GD.SEA_X + 90.0, p.x))
			hmap[k] = h


func height_at(x: float, z: float) -> float:
	var fx := (x - GD.MAP_MIN.x) / CELL
	var fz := (z - GD.MAP_MIN.y) / CELL
	var i := clampi(int(fx), 0, nx - 2)
	var j := clampi(int(fz), 0, nz - 2)
	var tx := fx - i
	var tz := fz - j
	var a := lerpf(hmap[j * nx + i], hmap[j * nx + i + 1], tx)
	var b := lerpf(hmap[(j + 1) * nx + i], hmap[(j + 1) * nx + i + 1], tx)
	return lerpf(a, b, tz)


func _terrain() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in nz:
		for i in nx:
			var p := _cell(i, j)
			var k := j * nx + i
			var h := hmap[k]
			var hl := hmap[j * nx + maxi(i - 1, 0)]
			var hr := hmap[j * nx + mini(i + 1, nx - 1)]
			var hd := hmap[maxi(j - 1, 0) * nx + i]
			var hu := hmap[mini(j + 1, nz - 1) * nx + i]
			var n := Vector3(hl - hr, 2.0 * CELL, hd - hu).normalized()
			var slope := 1.0 - n.y
			var rock := clampf(smoothstep(0.22, 0.5, slope) * 0.85 + smoothstep(260.0, 380.0, h) * 0.5, 0.0, 1.0)
			var snow := smoothstep(330.0, 400.0, h)
			var sand := 0.0
			if p.x > GD.SEA_X - 60.0 and h < 3.0:
				sand = smoothstep(GD.SEA_X - 60.0, GD.SEA_X - 10.0, p.x)
			st.set_color(Color(rock, snow, sand))
			st.set_normal(n)
			st.add_vertex(Vector3(p.x, h, p.y))
	for j in nz - 1:
		for i in nx - 1:
			var a := j * nx + i
			var b := a + 1
			var c := a + nx
			var d := c + 1
			st.add_index(a); st.add_index(b); st.add_index(c)
			st.add_index(b); st.add_index(d); st.add_index(c)
	var mi := MeshInstance3D.new()
	mi.name = "Terrain"
	mi.mesh = st.commit()
	mi.material_override = mats["terrain"]
	wroot.add_child(mi)
	# Колизия: карта на височините (точките са на 1 единица; мащабираме с CELL)
	var body := StaticBody3D.new()
	body.name = "TerrainBody"
	var cs := CollisionShape3D.new()
	var hs := HeightMapShape3D.new()
	hs.map_width = nx
	hs.map_depth = nz
	var scaled := PackedFloat32Array()
	scaled.resize(hmap.size())
	for k in hmap.size():
		scaled[k] = hmap[k] / CELL
	hs.map_data = scaled
	cs.shape = hs
	cs.scale = Vector3(CELL, CELL, CELL)
	cs.position = Vector3((GD.MAP_MIN.x + GD.MAP_MAX.x) / 2.0, 0, (GD.MAP_MIN.y + GD.MAP_MAX.y) / 2.0)
	body.add_child(cs)
	wroot.add_child(body)


func _far_ground() -> void:
	var mi := MeshInstance3D.new()
	mi.name = "FarGround"
	var pm := PlaneMesh.new()
	pm.size = Vector2(40000, 40000)
	mi.mesh = pm
	mi.position = Vector3(-6000, -4.0, 0)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.25, 0.36, 0.2)
	m.roughness = 1.0
	mi.material_override = m
	wroot.add_child(mi)


func _water() -> void:
	var mi := MeshInstance3D.new()
	mi.name = "Sea"
	var pm := PlaneMesh.new()
	pm.size = Vector2(1400, GD.MAP_MAX.y - GD.MAP_MIN.y + 2000)
	mi.mesh = pm
	mi.position = Vector3(GD.SEA_X + 640, -0.8, 0)
	mi.material_override = mats["water"]
	wroot.add_child(mi)


# ================================================================ пътища

func _ribbon(st: SurfaceTool, pts: PackedVector2Array, off0: float, off1: float, y: float, skip := Callable()) -> void:
	"""Лента по пътя между отместванията off0 и off1 (вляво отрицателно)."""
	for i in pts.size() - 1:
		var a := pts[i]
		var b := pts[i + 1]
		if skip.is_valid() and skip.call(a.lerp(b, 0.5)):
			continue
		var ta := (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized()
		var tb := (pts[mini(i + 2, pts.size() - 1)] - pts[i]).normalized()
		var na := Vector2(-ta.y, ta.x)
		var nb := Vector2(-tb.y, tb.x)
		var p0 := a + na * off0
		var p1 := a + na * off1
		var p2 := b + nb * off0
		var p3 := b + nb * off1
		for v in [p0, p2, p1, p1, p2, p3]:
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(v.x, v.y) / 6.0)
			st.add_vertex(Vector3(v.x, y, v.y))


func _dashes(st: SurfaceTool, pts: PackedVector2Array, off: float, y: float, on: float, period: float, width: float, skip: Callable) -> void:
	var s := 0.0
	for i in pts.size() - 1:
		var seg := pts[i].distance_to(pts[i + 1])
		var mid := pts[i].lerp(pts[i + 1], 0.5)
		if fmod(s, period) < on and not skip.call(mid):
			var sub := PackedVector2Array([pts[i], pts[i + 1]])
			_ribbon(st, sub, off - width / 2.0, off + width / 2.0, y)
		s += seg


func _mesh_node(name: String, st: SurfaceTool, mat_name: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = name
	mi.mesh = st.commit()
	mi.material_override = mats[mat_name]
	wroot.add_child(mi)
	return mi


func _roads() -> void:
	var asphalt := SurfaceTool.new()
	asphalt.begin(Mesh.PRIMITIVE_TRIANGLES)
	var access := SurfaceTool.new()
	access.begin(Mesh.PRIMITIVE_TRIANGLES)
	var marks := SurfaceTool.new()
	marks.begin(Mesh.PRIMITIVE_TRIANGLES)
	var near_j := func(p: Vector2) -> bool: return _near_junction(p, 13.0)
	for r in roads:
		var pts: PackedVector2Array = r["pts"]
		var hw: float = r["w"] / 2.0
		match r["kind"]:
			"highway":
				_ribbon(asphalt, pts, -hw, hw, 0.03)
				for side in [-1.0, 1.0]:
					_dashes(marks, pts, side * (hw - 0.5), 0.045, 1e9, 1e9, 0.2, near_j)      # плътна линия
					_dashes(marks, pts, side * 4.9, 0.045, 4.0, 13.0, 0.18, near_j)            # прекъсната
					_dashes(marks, pts, side * 1.3, 0.045, 1e9, 1e9, 0.15, near_j)            # до разделителя
			"street":
				_ribbon(asphalt, pts, -hw, hw, 0.04)
				_dashes(marks, pts, 0.0, 0.055, 3.0, 8.0, 0.15, near_j)
				for side in [-1.0, 1.0]:
					_dashes(marks, pts, side * (hw - 0.4), 0.055, 1e9, 1e9, 0.15, near_j)
			"access":
				_ribbon(access, pts, -hw, hw, 0.035)
	_mesh_node("Roads", asphalt, "asphalt")
	_mesh_node("AccessRoads", access, "asphalt_dark")
	_mesh_node("Markings", marks, "marking")


func _wall(st: SurfaceTool, pts: PackedVector2Array, off: float, y0: float, y1: float, faces: PackedVector3Array, skip: Callable) -> void:
	"""Вертикална стена по пътя (мантинела/разделител) + лица за колизия."""
	for i in pts.size() - 1:
		var a := pts[i]
		var b := pts[i + 1]
		if skip.call(a.lerp(b, 0.5)):
			continue
		var t := (b - a).normalized()
		var n := Vector2(-t.y, t.x)
		var pa := a + n * off
		var pb := b + n * off
		var A0 := Vector3(pa.x, y0, pa.y)
		var A1 := Vector3(pa.x, y1, pa.y)
		var B0 := Vector3(pb.x, y0, pb.y)
		var B1 := Vector3(pb.x, y1, pb.y)
		for side in [1.0, -1.0]:
			var nn: Vector3 = Vector3(n.x, 0, n.y) * side
			var quad := [A0, B0, A1, A1, B0, B1] if side > 0 else [A0, A1, B0, A1, B1, B0]
			for v in quad:
				st.set_normal(nn)
				st.set_uv(Vector2((v.x + v.z) / 3.0, v.y / 3.0))
				st.add_vertex(v)
		for v in [A0, B0, A1, A1, B0, B1]:
			faces.append(Vector3(v.x, y0 - 0.5 if v.y == y0 else 1.3, v.z))


func _highway_furniture() -> void:
	var hw_pts: PackedVector2Array = roads[0]["pts"]
	var hw: float = roads[0]["w"] / 2.0
	var in_city := func(p: Vector2) -> bool:
		for c in GD.CITIES:
			var xs: Array = c["xs"]
			var zs: Array = c["zs"]
			if p.x > float(xs[0]) - 20 and p.x < float(xs[xs.size() - 1]) + 20 and p.y > float(zs[0]) - 20 and p.y < float(zs[zs.size() - 1]) + 20:
				return true
		return false
	var skip := func(p: Vector2) -> bool: return _near_junction(p, 26.0) or in_city.call(p)
	var rail := SurfaceTool.new()
	rail.begin(Mesh.PRIMITIVE_TRIANGLES)
	var barrier := SurfaceTool.new()
	barrier.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces := PackedVector3Array()
	# при полицейските пунктове мантинелата от страната на джоба липсва
	var cps := []
	for i in GD.POLICE.size():
		var xf := GD.police_xf(i)
		cps.append([Vector2(xf.origin.x, xf.origin.z), float(GD.POLICE[i]["dir"])])
	var layby := func(p: Vector2, side: float) -> bool:
		for cp in cps:
			if side == cp[1] and p.distance_to(cp[0]) < 98.0:
				return true
		return false
	for side in [-1.0, 1.0]:
		_wall(rail, hw_pts, side * (hw + 0.7), 0.5, 0.85, faces, func(p: Vector2) -> bool: return skip.call(p) or layby.call(p, side))
	_wall(barrier, hw_pts, -0.35, 0.0, 0.85, faces, skip)
	_wall(barrier, hw_pts, 0.35, 0.0, 0.85, faces, skip)
	var top := SurfaceTool.new()
	_mesh_node("Guardrails", rail, "guardrail")
	_mesh_node("Barrier", barrier, "barrier")
	var body := StaticBody3D.new()
	body.name = "RoadBarriers"
	var cs := CollisionShape3D.new()
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	shape.backface_collision = true
	cs.shape = shape
	body.add_child(cs)
	wroot.add_child(body)
	# стълбчета на мантинелите
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var post := BoxMesh.new()
	post.size = Vector3(0.12, 0.9, 0.12)
	mm.mesh = post
	var xforms := []
	var s := 0.0
	for i in hw_pts.size() - 1:
		var a := hw_pts[i]
		var b := hw_pts[i + 1]
		var seg := a.distance_to(b)
		var t := (b - a).normalized()
		var n := Vector2(-t.y, t.x)
		var u := 0.0
		while u < seg:
			var p := a + t * u
			if not skip.call(p):
				for side in [-1.0, 1.0]:
					if layby.call(p, side):
						continue
					var q: Vector2 = p + n * side * (hw + 0.82)
					xforms.append(Transform3D(Basis(), Vector3(q.x, 0.45, q.y)))
			u += 4.0
		s += seg
	mm.instance_count = xforms.size()
	for k in xforms.size():
		mm.set_instance_transform(k, xforms[k])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "GuardrailPosts"
	mmi.multimesh = mm
	mmi.material_override = mats["post"]
	wroot.add_child(mmi)


# ================================================================ сгради

func _st(mat_name: String) -> SurfaceTool:
	if not tool_cache.has(mat_name):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		tool_cache[mat_name] = st
	return tool_cache[mat_name]


func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3) -> void:
	# Godot показва лицата, чиито върхове вървят по часовниковата стрелка (гледано отпред)
	for v in [a, c, b, a, d, c]:
		st.set_normal(n)
		st.set_uv(Vector2(v.x + v.z, v.y) / 6.0)
		st.add_vertex(v)


## Кутия-сграда: стени с фасада, покрив отгоре; по желание колизия
func building(cx: float, cz: float, sx: float, sz: float, h: float, wall: String, roof := "roof", rot := 0.0, collide := true, y0 := 0.0) -> void:
	var b := Basis(Vector3.UP, rot)
	var hx := sx / 2.0
	var hz := sz / 2.0
	var c := Vector3(cx, y0, cz)
	var p := func(x: float, y: float, z: float) -> Vector3: return c + b * Vector3(x, y, z)
	var w := _st(wall)
	_quad(w, p.call(-hx, 0, hz), p.call(hx, 0, hz), p.call(hx, h, hz), p.call(-hx, h, hz), b * Vector3(0, 0, 1))
	_quad(w, p.call(hx, 0, -hz), p.call(-hx, 0, -hz), p.call(-hx, h, -hz), p.call(hx, h, -hz), b * Vector3(0, 0, -1))
	_quad(w, p.call(hx, 0, hz), p.call(hx, 0, -hz), p.call(hx, h, -hz), p.call(hx, h, hz), b * Vector3(1, 0, 0))
	_quad(w, p.call(-hx, 0, -hz), p.call(-hx, 0, hz), p.call(-hx, h, hz), p.call(-hx, h, -hz), b * Vector3(-1, 0, 0))
	if roof == "roof_tiles":
		var r := _st(roof)
		var top: Vector3 = p.call(0, h + minf(sx, sz) * 0.4, 0)
		var corners := [p.call(-hx - 0.4, h, hz + 0.4), p.call(hx + 0.4, h, hz + 0.4), p.call(hx + 0.4, h, -hz - 0.4), p.call(-hx - 0.4, h, -hz - 0.4)]
		for k in 4:
			var a: Vector3 = corners[k]
			var bb: Vector3 = corners[(k + 1) % 4]
			var n := (top - a).cross(bb - a).normalized()
			if n.y < 0:
				n = -n
			for v in [a, top, bb]:
				r.set_normal(n)
				r.set_uv(Vector2(v.x + v.z, v.y) / 4.0)
				r.add_vertex(v)
	elif roof != "":
		var r := _st(roof)
		_quad(r, p.call(-hx, h, hz), p.call(hx, h, hz), p.call(hx, h, -hz), p.call(-hx, h, -hz), Vector3.UP)
	if collide:
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(sx, h, sz)
		cs.shape = bs
		cs.transform = Transform3D(b, c + Vector3(0, h / 2.0, 0))
		city_body.add_child(cs)


func _flush_buildings() -> void:
	for mat_name in tool_cache:
		var st: SurfaceTool = tool_cache[mat_name]
		var mi := MeshInstance3D.new()
		mi.name = "B_" + mat_name
		mi.mesh = st.commit()
		mi.material_override = mats[mat_name]
		wroot.add_child(mi)
	tool_cache.clear()


func _part(mesh: Mesh, mat_name: String, xform: Transform3D, name := "Part") -> void:
	var mi := MeshInstance3D.new()
	mi.name = name
	mi.mesh = mesh
	mi.material_override = mats[mat_name]
	mi.transform = xform
	wroot.add_child(mi)


func _label(text: String, pos: Vector3, size := 160, color := Color(1, 0.86, 0.4), billboard := true, rot := 0.0) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.pixel_size = 0.02
	l.outline_size = 22
	l.modulate = color
	l.position = pos
	if billboard:
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	else:
		l.rotation.y = rot
	l.visibility_range_end = 900.0
	l.double_sided = billboard
	wroot.add_child(l)
	return l


func _block_pad(x0: float, x1: float, z0: float, z1: float) -> void:
	var st := _st("concrete")
	_quad(st, Vector3(x0, 0.025, z1), Vector3(x1, 0.025, z1), Vector3(x1, 0.025, z0), Vector3(x0, 0.025, z0), Vector3.UP)


func _cities() -> void:
	for c in GD.CITIES:
		var cen: Vector2 = c["center"]
		_label(c["name"], Vector3(cen.x, 70, cen.y), 600, Color(1, 1, 1, 0.9))
	for v in GD.VILLAGES:
		var vc: Vector2 = GD.village_geo(v)[0]
		_label(v["name"], Vector3(vc.x, height_at(vc.x, vc.y) + 40, vc.y), 300, Color(1, 1, 1, 0.85))
	_sofia_cathedral(Vector2(-2240, -280))
	_burgas_port()


func _fill_block(kind: String, x0: float, x1: float, z0: float, z1: float, i: int, j: int, ni: int, nj: int) -> void:
	var w := x1 - x0
	var d := z1 - z0
	var cx := (x0 + x1) / 2.0
	var cz := (z0 + z1) / 2.0
	match kind:
		"sofia":
			if i == 1 and j == 1:
				return                      # там е катедралата
			if rng.randf() < 0.5:
				building(cx, z0 + 9, w - 6, 13, 6.0 * rng.randi_range(4, 8), "panel")
				building(cx, z1 - 9, w - 6, 13, 6.0 * rng.randi_range(4, 8), "panel")
			else:
				building(x0 + 9, cz, 13, d - 6, 6.0 * rng.randi_range(4, 8), "panel")
				building(x1 - 9, cz, 13, d - 6, 6.0 * rng.randi_range(4, 8), "panel")
				if rng.randf() < 0.6:
					building(cx, cz, 18, 18, 9.0 * rng.randi_range(4, 7), "office")
		"plovdiv":
			var old := i in [1, 2] and j in [1, 2]
			if old:
				var hx := x0 + 7.0
				while hx < x1 - 6:
					var hz := z0 + 7.0
					while hz < z1 - 6:
						if rng.randf() < 0.85:
							building(hx, hz, rng.randf_range(8, 11), rng.randf_range(8, 11), 3.0 * rng.randi_range(2, 3),
								"house" if rng.randf() < 0.5 else "house2", "roof_tiles", rng.randf_range(-0.08, 0.08))
						hz += 15.0
					hx += 15.0
			else:
				building(cx, cz, w * 0.7, 14, 6.0 * rng.randi_range(3, 6), "panel" if rng.randf() < 0.7 else "office")
		"burgas":
			if rng.randf() < 0.5:
				building(cx, cz, w * 0.55, d * 0.55, 9.0 * rng.randi_range(2, 6), "office")
			else:
				building(cx, z0 + 9, w - 8, 13, 6.0 * rng.randi_range(3, 6), "panel")
				var hx := x0 + 7.0
				while hx < x1 - 6:
					building(hx, z1 - 8, 9, 9, 6.0, "house2", "roof_tiles")
					hx += 14.0


func _sofia_cathedral(c: Vector2) -> void:
	var p := Vector3(c.x, 0, c.y)
	building(c.x, c.y, 42, 30, 14, "plaster", "roof", 0.0, true)
	building(c.x - 26, c.y, 10, 10, 34, "plaster", "roof", 0.0, true)        # камбанария
	var drum := CylinderMesh.new()
	drum.top_radius = 7.5
	drum.bottom_radius = 7.5
	drum.height = 10
	_part(drum, "plaster", Transform3D(Basis(), p + Vector3(0, 19, 0)), "Drum")
	var dome := SphereMesh.new()
	dome.radius = 8.2
	dome.height = 16.4
	dome.is_hemisphere = true
	_part(dome, "gold", Transform3D(Basis(), p + Vector3(0, 24, 0)), "Dome")
	for off in [Vector3(14, 0, 9), Vector3(-14, 0, 9), Vector3(14, 0, -9), Vector3(-14, 0, -9)]:
		var sd := SphereMesh.new()
		sd.radius = 3.6
		sd.height = 7.2
		sd.is_hemisphere = true
		_part(sd, "gold", Transform3D(Basis(), p + off + Vector3(0, 14, 0)), "SmallDome")
	var td := SphereMesh.new()
	td.radius = 4.4
	td.height = 8.8
	td.is_hemisphere = true
	_part(td, "gold", Transform3D(Basis(), p + Vector3(-26, 34, 0)), "TowerDome")
	var cross := BoxMesh.new()
	cross.size = Vector3(0.4, 4, 0.4)
	_part(cross, "gold", Transform3D(Basis(), p + Vector3(0, 34, 0)), "Cross")


func _burgas_port() -> void:
	# кранове
	for k in 3:
		var x := 2585.0
		var z := 620.0 + k * 45.0
		for leg in [Vector2(-6, -8), Vector2(6, -8), Vector2(-6, 8), Vector2(6, 8)]:
			building(x + leg.x, z + leg.y, 1.2, 1.2, 32, "yellow", "", 0.0, false)
		building(x, z, 70, 3, 3, "yellow", "yellow", 0.0, false, 32)
		building(x - 4, z, 8, 6, 5, "yellow", "yellow", 0.0, false, 26)
	# кей
	building(2585, 680, 70, 200, 1.5, "concrete", "concrete", 0.0, true, -1.5)
	# контейнери (обединени с цвят на връх)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var colors := [Color(0.75, 0.15, 0.1), Color(0.1, 0.35, 0.65), Color(0.2, 0.55, 0.3), Color(0.85, 0.6, 0.1), Color(0.6, 0.6, 0.62)]
	# на кея, между крановете и морето (не по улиците)
	for row in 12:
		for col in 4:
			var stack := rng.randi_range(1, 3)
			for lvl in stack:
				var cc: Color = colors[rng.randi() % colors.size()]
				_vbox(st, Vector3(2600 + col * 3.0, lvl * 2.6, 600 + row * 13.5), Vector3(2.44, 2.59, 12.2), cc)
	var mi := MeshInstance3D.new()
	mi.name = "Containers"
	mi.mesh = st.commit()
	mi.material_override = mats["vcolor"]
	wroot.add_child(mi)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(12.5, 7.8, 162)
	cs.shape = bs
	cs.position = Vector3(2604.5, 3.9, 674)
	city_body.add_child(cs)


func _vbox(st: SurfaceTool, base: Vector3, size: Vector3, col: Color) -> void:
	var h := size / 2.0
	var c := base + Vector3(0, h.y, 0)
	var faces := [
		[Vector3(0, 0, 1), Vector3(-1, -1, 1), Vector3(1, -1, 1), Vector3(1, 1, 1), Vector3(-1, 1, 1)],
		[Vector3(0, 0, -1), Vector3(1, -1, -1), Vector3(-1, -1, -1), Vector3(-1, 1, -1), Vector3(1, 1, -1)],
		[Vector3(1, 0, 0), Vector3(1, -1, 1), Vector3(1, -1, -1), Vector3(1, 1, -1), Vector3(1, 1, 1)],
		[Vector3(-1, 0, 0), Vector3(-1, -1, -1), Vector3(-1, -1, 1), Vector3(-1, 1, 1), Vector3(-1, 1, -1)],
		[Vector3(0, 1, 0), Vector3(-1, 1, 1), Vector3(1, 1, 1), Vector3(1, 1, -1), Vector3(-1, 1, -1)],
	]
	for f in faces:
		var n: Vector3 = f[0]
		var v := [c + f[1] * h, c + f[2] * h, c + f[3] * h, c + f[4] * h]
		for k in [0, 2, 1, 0, 3, 2]:
			st.set_color(col * (0.85 if n.y == 0 else 1.0))
			st.set_normal(n)
			st.add_vertex(v[k])


# ================================================================ бази и бензиностанции

func _yard(p: Vector3, dir: Vector3, size: float) -> void:
	var st := _st("concrete")
	var h := size / 2.0
	_quad(st, p + Vector3(-h, 0.03, h), p + Vector3(h, 0.03, h), p + Vector3(h, 0.03, -h), p + Vector3(-h, 0.03, -h), Vector3.UP)
	var y := _st("marking_y")
	var e := GD.ZONE_RADIUS
	for side in [-1.0, 1.0]:
		_quad(y, p + Vector3(-e, 0.05, side * e + 0.25), p + Vector3(e, 0.05, side * e + 0.25), p + Vector3(e, 0.05, side * e - 0.25), p + Vector3(-e, 0.05, side * e - 0.25), Vector3.UP)
		_quad(y, p + Vector3(side * e - 0.25, 0.05, e), p + Vector3(side * e + 0.25, 0.05, e), p + Vector3(side * e + 0.25, 0.05, -e), p + Vector3(side * e - 0.25, 0.05, -e), Vector3.UP)


func _depots() -> void:
	for d in GD.DEPOTS:
		var p: Vector3 = d["pos"]
		var dir: Vector3 = d["dir"]
		_yard(p, dir, 54.0)
		var hall := p - dir * 46.0
		var rot := atan2(dir.x, dir.z)
		building(hall.x, hall.z, 44, 26, 11, "warehouse", "roof", rot)
		# рампи и врати към двора
		for k in [-12.0, -4.0, 4.0, 12.0]:
			var door: Vector3 = hall + dir * 13.05 + Vector3(dir.z, 0, -dir.x) * k
			building(door.x, door.z, 5.0, 0.2, 4.6, "dark", "", rot, false)
		building((hall + dir * 13.6).x, (hall + dir * 13.6).z, 40, 1.2, 1.2, "concrete", "concrete", rot, true)
		var office := p + Vector3(dir.z, 0, -dir.x) * 32.0 - dir * 10.0
		building(office.x, office.z, 12, 10, 6, "office", "roof", rot)
		_label(d["name"], hall + Vector3(0, 17, 0), 180)


func _service_yards() -> void:
	for s in GD.SERVICES:
		var p: Vector3 = s["pos"]
		var d: Vector3 = s["dir"]
		_yard(p + d * 22.0, d, 44.0)


func _stations() -> void:
	for s in GD.STATIONS:
		var p: Vector3 = s["pos"]
		var dir: Vector3 = s["dir"]
		var rot := atan2(dir.x, dir.z)
		_yard(p, dir, 78.0 if s["kind"] == "service" else 52.0)
		# самата станция (навес, колонки, магазин, сервиз) е модел от Blender: models/stations/,
		# поставя се от играта (main.gd) – тук остават само площадката и надписите
		if s["kind"] == "service":
			var g := p + Basis(Vector3.UP, rot) * Vector3(28, 0, -14)
			_label("АВТОСЕРВИЗ", g + Vector3(0, 10, 0), 120, Color(0.7, 0.9, 1.0))
		var pole := p + Basis(Vector3.UP, rot) * Vector3(-16, 0, 14)
		_label(s["name"], pole + Vector3(0, 10.5, 0), 110, Color(0.4, 1.0, 0.6))


# ================================================================ дървета

func _tree_mesh(pine: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var trunk := Color(0.32, 0.22, 0.14)
	var leaf := Color(0.14, 0.3, 0.16) if pine else Color(0.22, 0.42, 0.18)
	_cone(st, Vector3.ZERO, 0.25, 0.18, 2.5, 6, trunk)
	if pine:
		_cone(st, Vector3(0, 1.8, 0), 2.4, 0.0, 4.5, 8, leaf)
		_cone(st, Vector3(0, 4.2, 0), 1.8, 0.0, 3.8, 8, leaf * 1.1)
	else:
		_cone(st, Vector3(0, 2.0, 0), 1.6, 2.6, 2.0, 8, leaf)
		_cone(st, Vector3(0, 4.0, 0), 2.6, 0.4, 2.8, 8, leaf * 1.12)
	st.generate_normals()
	return st.commit()


func _cone(st: SurfaceTool, base: Vector3, r0: float, r1: float, h: float, seg: int, col: Color) -> void:
	for i in seg:
		var a0 := TAU * i / seg
		var a1 := TAU * (i + 1) / seg
		var b0 := base + Vector3(cos(a0) * r0, 0, sin(a0) * r0)
		var b1 := base + Vector3(cos(a1) * r0, 0, sin(a1) * r0)
		var t0 := base + Vector3(cos(a0) * r1, h, sin(a0) * r1)
		var t1 := base + Vector3(cos(a1) * r1, h, sin(a1) * r1)
		for v in [b0, t0, b1, b1, t0, t1]:
			st.set_color(col)
			st.add_vertex(v)


func _trees() -> void:
	var trunk_n := 0
	var meshes := [_tree_mesh(false), _tree_mesh(true)]
	var chunk := 750.0
	var buckets := {}
	var forest := FastNoiseLite.new()
	forest.seed = 5
	forest.frequency = 0.003
	for k in 60000:
		var x := rng.randf_range(GD.MAP_MIN.x, GD.MAP_MAX.x)
		var z := rng.randf_range(GD.MAP_MIN.y, GD.MAP_MAX.y)
		if x > GD.SEA_X - 70:
			continue
		var i := int((x - GD.MAP_MIN.x) / CELL)
		var j := int((z - GD.MAP_MIN.y) / CELL)
		if dist[j * nx + i] < 22.0:
			continue
		var h := height_at(x, z)
		if h > 360.0:
			continue
		if city.in_field(Vector2(x, z)):
			continue
		var dens := 0.03 + smoothstep(0.0, 0.45, forest.get_noise_2d(x, z)) * 0.75 + smoothstep(40.0, 160.0, h) * 0.5 - smoothstep(300.0, 360.0, h)
		if rng.randf() > dens:
			continue
		var pine := h > 120.0 or rng.randf() < 0.15
		var key := Vector3i(int(floor(x / chunk)), int(floor(z / chunk)), 1 if pine else 0)
		if not buckets.has(key):
			buckets[key] = []
		var s := rng.randf_range(0.8, 1.5)
		buckets[key].append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.9, 1.25), s)), Vector3(x, h - 0.2, z)))
		# дънерите на дърветата близо до пътищата – твърди
		if dist[j * nx + i] < 90.0:
			var cs := CollisionShape3D.new()
			var cyl := CylinderShape3D.new()
			cyl.radius = 0.25 * s
			cyl.height = 3.5 * s
			cs.shape = cyl
			cs.position = Vector3(x, h + 1.5 * s, z)
			city_body.add_child(cs)
			trunk_n += 1
	print("дънери в гората (до 90 м от път): ", trunk_n)
	var total := 0
	for key in buckets:
		var list: Array = buckets[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = meshes[key.z]
		mm.instance_count = list.size()
		# възелът е в центъра на парчето, за да работи разстоянието за показване
		var origin := Vector3((key.x + 0.5) * chunk, 0, (key.y + 0.5) * chunk)
		for n in list.size():
			var xf: Transform3D = list[n]
			xf.origin -= origin
			mm.set_instance_transform(n, xf)
		var mmi := MultiMeshInstance3D.new()
		mmi.position = origin
		mmi.name = "Trees_%d_%d_%d" % [key.x, key.y, key.z]
		mmi.multimesh = mm
		mmi.material_override = mats["tree"]
		mmi.visibility_range_end = 1000.0
		wroot.add_child(mmi)
		total += list.size()
	print("дървета: ", total)


# ================================================================ табели

func _arc_lengths(pts: PackedVector2Array) -> PackedFloat32Array:
	var out := PackedFloat32Array([0.0])
	for i in pts.size() - 1:
		out.append(out[i] + pts[i].distance_to(pts[i + 1]))
	return out


func _signs() -> void:
	var pts: PackedVector2Array = roads[0]["pts"]
	var hw: float = roads[0]["w"] / 2.0
	var arc := _arc_lengths(pts)
	var city_s := {}
	for c in GD.CITIES:
		var cen: Vector2 = c["center"]
		var best := 0
		for i in pts.size():
			if pts[i].distance_to(cen) < pts[best].distance_to(cen):
				best = i
		city_s[c["name"]] = arc[best]
	var board_mesh := BoxMesh.new()
	board_mesh.size = Vector3(7.0, 3.2, 0.15)
	var post_mesh := BoxMesh.new()
	post_mesh.size = Vector3(0.2, 6.5, 0.2)
	var spacing := 700.0
	var s := 350.0
	while s < arc[arc.size() - 1] - 200:
		var i := 0
		while arc[i + 1] < s:
			i += 1
		var a := pts[i]
		var t := (pts[i + 1] - a).normalized()
		var n := Vector2(-t.y, t.x)
		for dirn in [1.0, -1.0]:
			# дясната страна спрямо посоката на движение
			var side: Vector2 = n * dirn
			var q: Vector2 = a + side * (hw + 4.0)
			var ahead := []
			for c in GD.CITIES:
				var cs: float = city_s[c["name"]]
				var dd: float = (cs - s) * dirn
				if dd > 150.0:
					ahead.append([dd, c["name"]])
			if ahead.is_empty():
				continue
			ahead.sort_custom(func(x, y): return x[0] < y[0])
			var text := ""
			for e in ahead.slice(0, 2):
				text += "%s  %.1f км\n" % [e[1], e[0] / 1000.0]
			var facing: float = atan2(-t.x * dirn, -t.y * dirn)      # табелата гледа към идващите
			var basis := Basis(Vector3.UP, facing)
			_part(board_mesh, "sign_green", Transform3D(basis, Vector3(q.x, 5.6, q.y)), "SignBoard")
			for px in [-2.8, 2.8]:
				var pp := Vector3(q.x, 3.25, q.y) + basis * Vector3(px, 0, -0.15)
				_part(post_mesh, "post", Transform3D(basis, pp), "SignPost")
			var l := _label(text.strip_edges(), Vector3(q.x, 5.6, q.y) + basis * Vector3(0, 0, 0.1), 64, Color(1, 1, 1), false, facing)
			l.outline_size = 0
			l.visibility_range_end = 300.0
		s += spacing
	# табели на входа на градовете
	for c in GD.CITIES:
		var cen: Vector2 = c["center"]
		var xs: Array = c["xs"]
		for xx in [float(xs[0]) - 60.0, float(xs[xs.size() - 1]) + 60.0]:
			var best := 0
			for i in pts.size():
				if absf(pts[i].x - xx) < absf(pts[best].x - xx):
					best = i
			if absf(pts[best].x - xx) > 30.0:
				continue
			var t := (pts[mini(best + 1, pts.size() - 1)] - pts[maxi(best - 1, 0)]).normalized()
			var n := Vector2(-t.y, t.x)
			var q: Vector2 = pts[best] + n * (hw + 3.0) * (1.0 if xx < cen.x else -1.0)
			var facing: float = atan2(-t.x, -t.y) if xx < cen.x else atan2(t.x, t.y)
			var basis := Basis(Vector3.UP, facing)
			var bm := BoxMesh.new()
			bm.size = Vector3(5.0, 1.4, 0.1)
			_part(bm, "white", Transform3D(basis, Vector3(q.x, 3.0, q.y)), "CityBoard")
			_part(post_mesh, "post", Transform3D(basis, Vector3(q.x, 1.5, q.y) + basis * Vector3(0, -1.6, -0.1)), "CityPost")
			var l := _label(String(c["name"]).to_upper(), Vector3(q.x, 3.0, q.y) + basis * Vector3(0, 0, 0.07), 56, Color(0.05, 0.1, 0.35), false, facing)
			l.outline_size = 0
			l.visibility_range_end = 250.0
