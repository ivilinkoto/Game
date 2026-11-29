
shader_type spatial;
uniform sampler2D grass_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 wpos;
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 uv = wpos.xz / 12.0;
	vec3 g = texture(grass_tex, uv).rgb;
	vec3 macro = texture(grass_tex, uv * 0.07).rgb;
	g = mix(g, g * macro * 1.7, 0.45);
	vec3 r = mix(texture(rock_tex, uv * 0.31).rgb, texture(rock_tex, uv.yx * 0.13 + 0.37).rgb, 0.5);
	r = mix(r, g * 0.8, 0.25);
	vec3 c = mix(g, r, COLOR.r);
	c = mix(c, vec3(0.93, 0.95, 0.98), COLOR.g);
	c = mix(c, vec3(0.84, 0.76, 0.58), COLOR.b);
	ALBEDO = c;
	ROUGHNESS = 0.95;
}
