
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
