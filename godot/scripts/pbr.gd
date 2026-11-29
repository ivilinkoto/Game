extends RefCounted
## PBR материали от assets/pbr/<име>/ (albedo, normal, rough, ao, metal) – текстури от Poly Haven и ambientCG (CC0).

const ROOT := "res://assets/pbr/%s/%s.jpg"


static func _tex(folder: String, kind: String) -> Texture2D:
	var path := ROOT % [folder, kind]
	return load(path) if ResourceLoader.exists(path) else null


## Попълва даден материал с PBR текстурите.
## scale: колко метра покрива една текстура; space: "uv" (UV на модела), "world" или "object" (триплан)
static func apply(m: StandardMaterial3D, folder: String, scale := 2.0, tint := Color.WHITE, space := "object", normal_strength := 1.0) -> StandardMaterial3D:
	m.albedo_texture = _tex(folder, "albedo")
	m.albedo_color = tint
	var n := _tex(folder, "normal")
	if n != null:
		m.normal_enabled = true
		m.normal_texture = n
		m.normal_scale = normal_strength
	var r := _tex(folder, "rough")
	if r != null:
		m.roughness_texture = r
		m.roughness = 1.0
	var ao := _tex(folder, "ao")
	if ao != null:
		m.ao_enabled = true
		m.ao_texture = ao
		m.ao_light_affect = 0.4
	var mt := _tex(folder, "metal")
	if mt != null:
		m.metallic_texture = mt
		m.metallic = 1.0
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.metallic_specular = 0.5 if mt == null else 0.5
	if space == "uv":
		m.uv1_triplanar = false
		m.uv1_scale = Vector3(1.0 / scale, 1.0 / scale, 1.0)
	else:
		m.uv1_triplanar = true
		m.uv1_world_triplanar = space == "world"
		m.uv1_scale = Vector3.ONE / scale
		m.uv1_triplanar_sharpness = 4.0
	return m


static func make(folder: String, scale := 2.0, tint := Color.WHITE, space := "object", normal_strength := 1.0) -> StandardMaterial3D:
	return apply(StandardMaterial3D.new(), folder, scale, tint, space, normal_strength)
