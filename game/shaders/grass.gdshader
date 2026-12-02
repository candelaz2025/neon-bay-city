// Wind-swept grass tufts (MultiMesh). Vertex colour .a = blade height factor.
shader_type spatial;
render_mode cull_disabled;

global uniform float wind_strength;
uniform vec3 base_color : source_color = vec3(0.12, 0.25, 0.07);
uniform vec3 tip_color : source_color = vec3(0.45, 0.62, 0.22);

varying float hfac;

void vertex() {
	hfac = COLOR.a;
	vec3 w = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float s = sin(TIME * 1.7 + w.x * 0.35 + w.z * 0.27) + 0.4 * sin(TIME * 3.1 + w.z * 0.9);
	VERTEX.x += s * 0.12 * hfac * hfac * wind_strength;
	VERTEX.z += s * 0.06 * hfac * hfac * wind_strength;
}

void fragment() {
	ALBEDO = mix(base_color, tip_color, hfac) * (0.85 + 0.15 * COLOR.r);
	ROUGHNESS = 0.8;
	BACKLIGHT = vec3(0.25, 0.35, 0.1) * hfac;
}
