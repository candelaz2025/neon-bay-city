// Procedural sky: gradient atmosphere, sun disc + halo, drifting clouds, stars, moon.
// Colours and directions are driven from main.gd for the day/night cycle.
shader_type sky;

uniform vec3 top_color : source_color = vec3(0.18, 0.4, 0.8);
uniform vec3 horizon_color : source_color = vec3(0.7, 0.82, 0.95);
uniform vec3 ground_color : source_color = vec3(0.25, 0.27, 0.3);
uniform vec3 sun_color : source_color = vec3(1.0, 0.9, 0.75);
uniform vec3 cloud_lit : source_color = vec3(1.0, 0.97, 0.94);
uniform vec3 cloud_shadow : source_color = vec3(0.55, 0.6, 0.7);
uniform vec3 sun_dir = vec3(0.0, 0.5, -0.8);
uniform vec3 moon_dir = vec3(0.0, -0.5, 0.8);
uniform float sun_energy = 1.0;
uniform float night = 0.0;
uniform float coverage = 0.5;
uniform float exposure = 1.0;
uniform float cloud_time = 0.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}
float fbm(vec2 p) {
	float v = 0.0, a = 0.5;
	for (int i = 0; i < 6; i++) { v += a * noise(p); p = p * 2.03 + vec2(1.7, 9.2); a *= 0.5; }
	return v;
}

void sky() {
	vec3 d = normalize(EYEDIR);
	float y = d.y;
	vec3 col = mix(horizon_color, top_color, pow(clamp(y, 0.0, 1.0), 0.45));
	if (y < 0.0) col = mix(horizon_color, ground_color, clamp(-y * 3.0, 0.0, 1.0));

	vec3 sd = normalize(sun_dir);
	float mu = dot(d, sd);
	// horizon glow around the sun (sunset scattering)
	float glow = pow(max(mu, 0.0), 6.0) * (1.0 - clamp(y * 2.0, 0.0, 1.0));
	col += sun_color * glow * 0.6 * sun_energy;
	col += sun_color * pow(max(mu, 0.0), 64.0) * 0.5 * sun_energy;
	if (!AT_CUBEMAP_PASS) {
		col += sun_color * smoothstep(0.9993, 0.9997, mu) * 25.0 * sun_energy;
	}

	// stars + moon at night
	if (night > 0.01 && y > 0.0) {
		vec3 sp = d * 260.0;
		vec3 cell = floor(sp);
		float st = hash(cell.xz + cell.y * 17.13);
		float dist = length(fract(sp) - 0.5);
		float star = step(0.993, st) * smoothstep(0.35, 0.0, dist) * smoothstep(0.55, 1.0, night) * smoothstep(0.0, 0.3, y);
		col += vec3(star) * 2.5;
		float mm = dot(d, normalize(moon_dir));
		col += vec3(0.9, 0.95, 1.1) * smoothstep(0.9988, 0.9992, mm) * 3.0 * night;
		col += vec3(0.25, 0.3, 0.45) * pow(max(mm, 0.0), 40.0) * night * 0.6;
	}

	// clouds on a virtual plane
	if (y > 0.0) {
		vec2 uv = d.xz / (y + 0.08) * 0.9;
		uv += vec2(cloud_time * 0.004, cloud_time * 0.0015);
		float n = fbm(uv * 1.4);
		float c = smoothstep(coverage, coverage + 0.32, n) * smoothstep(0.0, 0.18, y);
		float thick = smoothstep(coverage, coverage + 0.6, fbm(uv * 1.4 + vec2(0.05)));
		vec3 cl = mix(cloud_lit, cloud_shadow, thick * 0.8);
		cl += sun_color * pow(max(mu, 0.0), 5.0) * 0.8 * sun_energy * (1.0 - thick);
		col = mix(col, cl, c * 0.9);
	}
	COLOR = col * exposure;
}
