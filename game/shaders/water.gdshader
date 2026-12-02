// Ocean: Gerstner-like vertex swell + two scrolling detail normal maps, shore
// colour gradient, foam crests and shoreline foam. Opaque so SSR reflects the city.
shader_type spatial;
render_mode specular_schlick_ggx;

uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec3 deep : source_color = vec3(0.01, 0.12, 0.22);
uniform vec3 shallow : source_color = vec3(0.05, 0.48, 0.55);
uniform vec3 foam : source_color = vec3(0.93, 0.97, 1.0);
uniform float shore_x = 640.0;

varying float wave_h;
varying vec3 wpos;

vec3 gerstner(vec2 p, vec2 dir, float amp, float len, float speed, float t, inout vec3 n) {
	float k = 6.2831 / len;
	float f = k * (dot(dir, p) - speed * t);
	n += vec3(-dir.x * k * amp * cos(f), 0.0, -dir.y * k * amp * cos(f));
	return vec3(dir.x * amp * 0.6 * cos(f), amp * sin(f), dir.y * amp * 0.6 * cos(f));
}

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 n = vec3(0.0, 1.0, 0.0);
	vec3 o = vec3(0.0);
	float t = TIME;
	o += gerstner(w.xz, normalize(vec2(-1.0, 0.25)), 0.35, 38.0, 4.5, t, n);
	o += gerstner(w.xz, normalize(vec2(-0.8, -0.6)), 0.18, 17.0, 3.2, t, n);
	o += gerstner(w.xz, normalize(vec2(-0.3, 1.0)), 0.08, 7.0, 2.1, t, n);
	float shore_fade = clamp((w.x - shore_x) / 40.0, 0.25, 1.0);
	VERTEX += o * shore_fade;
	NORMAL = normalize(mix(vec3(0, 1, 0), normalize(n), shore_fade));
	wave_h = o.y;
	wpos = w;
}

void fragment() {
	vec2 uv1 = wpos.xz * 0.035 + vec2(TIME * 0.012, TIME * 0.004);
	vec2 uv2 = wpos.xz * 0.09 - vec2(TIME * 0.008, -TIME * 0.011);
	vec3 n1 = texture(normal_tex, uv1).xyz * 2.0 - 1.0;
	vec3 n2 = texture(normal_tex, uv2).xyz * 2.0 - 1.0;
	vec3 nm = normalize(vec3(n1.xy + n2.xy, n1.z * n2.z));
	NORMAL_MAP = nm * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = 1.0;

	float shore = clamp(1.0 - (wpos.x - shore_x) / 140.0, 0.0, 1.0);
	vec3 col = mix(deep, shallow, shore * 0.9);
	float crest = smoothstep(0.32, 0.55, wave_h) * (0.6 + 0.4 * n1.x);
	float line = smoothstep(18.0, 0.0, wpos.x - shore_x) * (0.55 + 0.45 * sin(wpos.z * 0.15 + TIME * 1.3 + n2.y * 3.0));
	float f = clamp(crest * 0.6 + line * 0.8, 0.0, 1.0);
	ALBEDO = mix(col, foam, f);
	ROUGHNESS = mix(0.03, 0.6, f);
	SPECULAR = 0.55;
	METALLIC = 0.0;
	// subsurface glow on wave faces
	EMISSION = shallow * 0.06 * smoothstep(0.0, 0.4, wave_h) * (1.0 - f);
}
