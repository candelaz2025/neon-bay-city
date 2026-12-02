// Window glass with "interior mapping": every UV cell (1 bay x 1 floor) shows a
// fake 3D room behind reflective glass. Rooms get random wall colours, blinds,
// furniture silhouettes and lights that switch on at night (global city_night).
shader_type spatial;
render_mode specular_schlick_ggx;

global uniform float city_night;

uniform vec3 glass_tint : source_color = vec3(0.10, 0.13, 0.16);
uniform float room_depth = 1.2;
uniform float lit_chance = 0.45;
uniform float day_light = 0.18;
uniform float roughness = 0.04;
uniform int mode = 0; // 0 = home / hotel, 1 = office, 2 = shop

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

vec3 room_color(float h) {
	vec3 a = vec3(0.86, 0.80, 0.70);
	vec3 b = vec3(0.70, 0.78, 0.82);
	vec3 c = vec3(0.88, 0.72, 0.66);
	vec3 d = vec3(0.78, 0.84, 0.70);
	return h < 0.25 ? a : (h < 0.5 ? b : (h < 0.75 ? c : d));
}

void fragment() {
	vec3 wpos = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 seed = floor(wpos / 24.0) * 24.0;   // per-building-ish seed (works on batched meshes)
	vec2 cell = floor(UV);
	vec2 f = fract(UV);
	float h = hash12(cell + seed.xz * 0.173 + seed.y * 0.31);
	float h2 = hash12(cell * 1.71 + 17.3 + seed.zx * 0.11);
	float h3 = hash12(cell * 2.33 + 4.1 + seed.xz * 0.07);

	// world-up expressed along the UV v axis (glTF flips v)
	vec3 up_view = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
	float vs = sign(dot(BINORMAL, up_view));

	// view direction in tangent space -> ray into the room box [-1,1]^3
	vec3 v = normalize(vec3(dot(VIEW, TANGENT), dot(VIEW, BINORMAL), dot(VIEW, NORMAL)));
	vec3 dir = -v;
	dir.z /= room_depth;
	vec3 pos = vec3(f * 2.0 - 1.0, 1.0);
	vec3 id = 1.0 / dir;
	vec3 k = abs(id) - pos * id;
	float kmin = min(min(k.x, k.y), k.z);
	vec3 p = pos + kmin * dir;
	float up = p.y * vs;          // -1 floor .. +1 ceiling
	float depth = (1.0 - p.z) * 0.5;

	vec3 wall = room_color(h2);
	vec3 col;
	if (mode == 1) wall = mix(vec3(0.82, 0.84, 0.86), wall, 0.25);
	if (kmin == k.z) {
		col = wall;
		// furniture / shelves silhouettes on the back wall
		float fx = p.x * 0.5 + 0.5;
		if (mode == 0) {
			if (up < -0.35 && abs(fx - (0.3 + h3 * 0.4)) < 0.22) col *= 0.35;         // sofa / bed
			if (up > -0.1 && up < 0.45 && abs(fx - (0.75 - h3 * 0.5)) < 0.12) col = mix(col, vec3(0.3, 0.45, 0.6), 0.6); // picture
		} else if (mode == 1) {
			if (up < -0.45) col *= 0.4;                                                   // desks
			if (up > 0.2 && fract(fx * 3.0) < 0.15) col *= 0.8;
		} else {
			// shop shelving: dark frame, rows of small coloured products
			float row = fract((up + 1.0) * 3.0);
			float board = step(row, 0.08);
			vec2 g = vec2(fx * 30.0, floor((up + 1.0) * 3.0));
			float item = step(0.25, fract(g.x)) * step(row, 0.75) * step(0.08, row);
			vec3 goods = 0.35 + 0.65 * vec3(hash12(floor(g) + h), hash12(floor(g) + h2 + 3.0), hash12(floor(g) + h3 + 7.0));
			col = vec3(0.18, 0.17, 0.16);
			col = mix(col, goods, item * step(up, 0.5));
			col = mix(col, vec3(0.55, 0.5, 0.45), board);
		}
	} else if (abs(p.y) > abs(p.x) - 1e-4 && kmin == k.y) {
		col = up < 0.0 ? mix(vec3(0.45, 0.32, 0.22), vec3(0.6, 0.6, 0.62), step(0.5, h3)) : vec3(mode == 2 ? 0.3 : 0.55);
		if (up > 0.0 && mode >= 1) {
			float panel = step(0.82, fract(p.z * 1.5)) * step(0.6, fract(p.x * 1.0 + 0.5));
			col += vec3(0.8) * panel * (city_night * 0.8 + 0.2);
		}
	} else {
		col = mode == 2 ? vec3(0.28, 0.26, 0.25) : wall * 0.82;
	}
	col *= mix(1.0, 0.35, depth);

	// lighting: day = dim ambient interior, night = some rooms lit
	bool lit = h < lit_chance;
	vec3 light = vec3(1.0, 0.82, 0.58);
	if (mode == 1) light = vec3(0.92, 0.96, 1.0);
	float tv = (h > 0.94 && mode == 0) ? 1.0 : 0.0;
	vec3 night_col = lit ? col * light * 0.9 : col * 0.01;
	if (tv > 0.5) night_col = vec3(0.25, 0.4, 0.9) * (0.6 + 0.4 * sin(TIME * 9.0 + h * 50.0));
	vec3 interior = mix(col * day_light, night_col, city_night);
	if (mode == 2) interior = col * light * mix(0.22, 0.9, city_night);

	// blinds / curtains (flat, in the glass plane)
	if (mode != 2 && h3 > 0.55) {
		float cover = fract(h * 13.7) * 0.85;
		float from_top = vs > 0.0 ? 1.0 - f.y : f.y;
		if (from_top < cover) {
			vec3 bl = mix(vec3(0.85, 0.82, 0.74), vec3(0.55, 0.6, 0.62), step(0.8, h3));
			bl *= 0.9 + 0.1 * step(0.5, fract(from_top * 40.0));
			interior = mix(bl * day_light * 1.2, lit ? bl * light * 0.6 : bl * 0.01, city_night);
		}
	}

	float fres = pow(1.0 - clamp(v.z, 0.0, 1.0), 4.0);
	ALBEDO = glass_tint;
	METALLIC = 0.0;
	ROUGHNESS = roughness;
	SPECULAR = 0.65;
	EMISSION = interior * (1.0 - fres * 0.85);
}
