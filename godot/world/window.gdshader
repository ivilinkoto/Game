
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
