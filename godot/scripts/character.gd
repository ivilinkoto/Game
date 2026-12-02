extends Node3D
## Персонаж на играч: зарежда модела за пола и прилага външния вид (облекло, коса и цвят,
## кожа, очи, форма на тялото, височина). Пуска анимациите idle / walk / run.
##
## Външният вид е малък речник („look“), който се пази в профила и се праща по мрежата:
##   g: "male"/"female", outfit, hair ("none" = без коса), hair_col (индекс в HAIR_COLORS),
##   skin, eyes, heavy (-1 слаб … 1 пълен), muscle (0…1), height (0.92…1.08)

const META_PATH := "res://models/characters/characters.json"
const HAIR_COLORS := [Color(0.16, 0.11, 0.07), Color(0.05, 0.04, 0.035), Color(0.38, 0.24, 0.13),
	Color(0.72, 0.55, 0.32), Color(0.95, 0.82, 0.55), Color(0.55, 0.2, 0.09), Color(0.6, 0.6, 0.6), Color(0.92, 0.92, 0.9)]
const HAIR_SHADER := """
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;
uniform sampler2D tex : source_color, filter_linear_mipmap;
uniform vec4 tint : source_color = vec4(0.4, 0.3, 0.2, 1.0);
void fragment() {
	vec4 t = texture(tex, UV);
	float l = dot(t.rgb, vec3(0.3, 0.55, 0.15));
	ALBEDO = clamp(tint.rgb * (0.35 + 1.9 * l), 0.0, 1.0);
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = 0.4;
	ROUGHNESS = 0.6;
	SPECULAR = 0.35;
}
"""

## Работни униформи: облекло + текстура (look["uniform"]); облича се над избраните дрехи
const UNIFORMS := {
	"post": {"male": ["work", "res://assets/people/uniforms/post_male.png"],
		"female": ["tee", "res://assets/people/uniforms/post_female.png"]},
	"police": {"male": ["work", "res://assets/people/uniforms/police_male.png"],
		"female": ["tee", "res://assets/people/uniforms/police_female.png"]},
}

static var _meta := {}
static var _scenes := {}
static var _hair_shader: Shader

var look := {}
var model: Node3D
var anim: AnimationPlayer
var skel: Skeleton3D
var _gender := ""
var _skin_mat: StandardMaterial3D
var _cur_anim := ""


static func meta() -> Dictionary:
	if _meta.is_empty():
		var f := FileAccess.open(META_PATH, FileAccess.READ)
		if f:
			_meta = JSON.parse_string(f.get_as_text())
	return _meta


static func default_look(g: String = "male") -> Dictionary:
	var m: Dictionary = meta()[g]
	return {"g": g, "outfit": m["outfits"][0]["id"], "hair": m["hairs"][0], "hair_col": 0,
		"skin": m["skins"][0], "eyes": "brown", "heavy": 0.0, "muscle": 0.3, "height": 1.0}


static func random_look(rng: RandomNumberGenerator, g: String = "") -> Dictionary:
	if g == "":
		g = "male" if rng.randf() < 0.5 else "female"
	var m: Dictionary = meta()[g]
	var outfits: Array = m["outfits"]
	var hairs: Array = m["hairs"]
	var skins: Array = m["skins"]
	var eyes: Array = meta()["eyes"]
	return {"g": g, "outfit": outfits[rng.randi() % outfits.size()]["id"], "hair": hairs[rng.randi() % hairs.size()],
		"hair_col": rng.randi() % HAIR_COLORS.size(), "skin": skins[rng.randi() % skins.size()],
		"eyes": eyes[rng.randi() % eyes.size()], "heavy": snappedf(rng.randf_range(-0.6, 0.8), 0.05),
		"muscle": snappedf(rng.randf_range(0.0, 0.8), 0.05), "height": snappedf(rng.randf_range(0.95, 1.06), 0.01)}


## Поправя непознати стойности (стар профил, чужд клиент) – винаги връща валиден look
static func sanitize(l: Variant) -> Dictionary:
	if typeof(l) != TYPE_DICTIONARY:
		return default_look()
	var g: String = str(l.get("g", "male"))
	if g != "male" and g != "female":
		g = "male"
	var d := default_look(g)
	var m: Dictionary = meta()[g]
	var ids := []
	for o in m["outfits"]:
		ids.append(o["id"])
	if str(l.get("outfit", "")) in ids:
		d["outfit"] = str(l["outfit"])
	var h := str(l.get("hair", ""))
	if h in m["hairs"] or h == "none":
		d["hair"] = h
	if str(l.get("skin", "")) in m["skins"]:
		d["skin"] = str(l["skin"])
	if str(l.get("eyes", "")) in meta()["eyes"]:
		d["eyes"] = str(l["eyes"])
	d["hair_col"] = clampi(int(l.get("hair_col", 0)), 0, HAIR_COLORS.size() - 1)
	d["heavy"] = clampf(float(l.get("heavy", 0.0)), -1.0, 1.0)
	d["muscle"] = clampf(float(l.get("muscle", 0.3)), 0.0, 1.0)
	d["height"] = clampf(float(l.get("height", 1.0)), 0.92, 1.08)
	if str(l.get("uniform", "")) in UNIFORMS:
		d["uniform"] = str(l["uniform"])
	return d


func apply(l: Variant) -> void:
	look = sanitize(l)
	var g: String = look["g"]
	if g != _gender:
		_load_model(g)
	var m: Dictionary = meta()[g]
	var uni: String = look.get("uniform", "")
	var outfit: String = UNIFORMS[uni][g][0] if uni != "" else look["outfit"]
	var hide := []
	for o in m["outfits"]:
		if o["id"] == outfit:
			hide = o["hide"]
	var hw: float = look["heavy"]
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var n := String(mi.name)
		var vis := true
		if n.begins_with("Outfit_"):
			vis = n == "Outfit_" + outfit
			_uniform_tex(mi, UNIFORMS[uni][g][1] if (vis and uni != "") else "")
		elif n.begins_with("Hair_"):
			vis = n == "Hair_" + look["hair"]
			if vis:
				(mi.get_surface_override_material(0) as ShaderMaterial).set_shader_parameter("tint", HAIR_COLORS[look["hair_col"]])
		elif n.begins_with("Body_"):
			vis = not (n in hide)
		mi.visible = vis
		if vis and (mi as MeshInstance3D).mesh.get_blend_shape_count() > 0:
			mi.set("blend_shapes/heavy", maxf(hw, 0.0))
			mi.set("blend_shapes/thin", maxf(-hw, 0.0))
			mi.set("blend_shapes/muscle", look["muscle"])
	_skin_mat.albedo_texture = load("res://assets/people/skins/%s.jpg" % look["skin"])
	var eye_mi := model.find_child("Eyes", true, false) as MeshInstance3D
	if eye_mi:
		(eye_mi.get_surface_override_material(0) as StandardMaterial3D).albedo_texture = load("res://assets/people/eyes/%s.jpg" % look["eyes"])
	model.scale = Vector3.ONE * float(look["height"])


## Текстура на униформата върху плата на облеклото ("" = собствената)
func _uniform_tex(mi: MeshInstance3D, path: String) -> void:
	for si in mi.mesh.get_surface_count():
		var src := mi.mesh.surface_get_material(si) as StandardMaterial3D
		if src == null or not ("suit" in src.resource_name):
			continue
		if path == "":
			mi.set_surface_override_material(si, null)
		else:
			var mat := src.duplicate() as StandardMaterial3D
			mat.albedo_texture = load(path)
			mi.set_surface_override_material(si, mat)


func _load_model(g: String) -> void:
	if model:
		model.queue_free()
	if not _scenes.has(g):
		_scenes[g] = load("res://models/characters/character_%s.glb" % g)
	model = (_scenes[g] as PackedScene).instantiate()
	add_child(model)
	_gender = g
	_cur_anim = ""
	anim = model.find_children("*", "AnimationPlayer", true, false)[0]
	skel = model.find_children("*", "Skeleton3D", true, false)[0]
	for a in ["idle", "walk", "run", "ride"]:
		if anim.has_animation(a):
			anim.get_animation(a).loop_mode = Animation.LOOP_LINEAR
	if _hair_shader == null:
		_hair_shader = Shader.new()
		_hair_shader.code = HAIR_SHADER
	_skin_mat = null
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var src := (mi as MeshInstance3D).mesh.surface_get_material(0)
		var n := String(mi.name)
		if n.begins_with("Body_"):
			if _skin_mat == null:
				_skin_mat = (src as StandardMaterial3D).duplicate()
			mi.set_surface_override_material(0, _skin_mat)
		elif n.begins_with("Hair_"):
			var sm := ShaderMaterial.new()
			sm.shader = _hair_shader
			sm.set_shader_parameter("tex", (src as StandardMaterial3D).albedo_texture)
			mi.set_surface_override_material(0, sm)
		elif n == "Eyes":
			mi.set_surface_override_material(0, (src as StandardMaterial3D).duplicate())
	play("idle")


## Анимация според скоростта на движение (м/с) – темпото на краката съвпада със скоростта
func play_move(v: float) -> void:
	var sp: Dictionary = meta()[_gender].get("speeds", {})
	var walk_nat: float = float(sp.get("walk", 1.1))
	var run_nat: float = float(sp.get("run", 3.0))
	if v > 2.3:
		play("run", clampf(v / run_nat, 0.7, 1.4))
	elif v > 0.25:
		play("walk", clampf(v / walk_nat, 0.6, 1.5))
	else:
		play("idle")


func play(a: String, speed: float = 1.0) -> void:
	if anim == null:
		return
	anim.speed_scale = speed
	if a == _cur_anim:
		return
	_cur_anim = a
	anim.play(a, 0.25)
