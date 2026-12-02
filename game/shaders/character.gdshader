// One material for a whole character (blender-game-optimization: <= 2 materials).
// Each face carries a 4-bit "zone" in vertex colour RGBA (written by blender/make_characters.py).
// Per-character colours are INSTANCE uniforms -> every NPC can look different
// without duplicating materials or adding draw calls.
shader_type spatial;
render_mode cull_disabled, specular_schlick_ggx;

global uniform float city_night;

instance uniform vec4 c_skin : source_color = vec4(0.78, 0.55, 0.39, 1.0);
instance uniform vec4 c_shirt : source_color = vec4(0.23, 0.48, 0.84, 1.0);   // zone 2: tee / top
instance uniform vec4 c_tank : source_color = vec4(0.95, 0.94, 0.92, 1.0);    // zone 3: tank / soles
instance uniform vec4 c_pants : source_color = vec4(0.18, 0.19, 0.26, 1.0);   // zone 4
instance uniform vec4 c_shoes : source_color = vec4(0.17, 0.21, 0.31, 1.0);   // zone 5
instance uniform vec4 c_hair : source_color = vec4(0.12, 0.08, 0.05, 1.0);    // zone 6
instance uniform vec4 c_jacket : source_color = vec4(0.42, 0.21, 0.14, 1.0);  // zone 13
instance uniform vec4 c_accent : source_color = vec4(0.91, 0.71, 0.16, 1.0);  // zone 15: lens / accent
instance uniform vec4 c_eyes : source_color = vec4(0.23, 0.16, 0.11, 1.0);    // zone 8: iris, frames

uniform sampler2D print_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;  // zone 11
uniform sampler2D print_b : source_color, filter_linear_mipmap_anisotropic, repeat_enable;  // zone 12
uniform sampler2D tattoo : source_color, filter_linear_mipmap, repeat_enable;               // zone 1
uniform sampler2D fabric_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float print_a_scale = 3.0;
uniform float print_b_scale = 4.0;

varying flat int zone;

void vertex() {
	zone = int(COLOR.r > 0.5) + 2 * int(COLOR.g > 0.5) + 4 * int(COLOR.b > 0.5) + 8 * int(COLOR.a > 0.5);
}

void fragment() {
	vec3 alb = c_skin.rgb;
	float rough = 0.55;
	float metal = 0.0;
	float sss = 0.0;
	float cloth = 0.0;
	vec3 emit = vec3(0.0);
	if (zone == 0) { alb = c_skin.rgb; rough = 0.48; sss = 0.35; }
	else if (zone == 1) { alb = c_skin.rgb * texture(tattoo, UV * 3.0).rgb; rough = 0.5; sss = 0.3; }
	else if (zone == 2) { alb = c_shirt.rgb; rough = 0.85; cloth = 1.0; }
	else if (zone == 3) { alb = c_tank.rgb; rough = 0.8; cloth = 1.0; }
	else if (zone == 4) { alb = c_pants.rgb; rough = 0.85; cloth = 1.0; }
	else if (zone == 5) { alb = c_shoes.rgb; rough = 0.6; }
	else if (zone == 6) { alb = c_hair.rgb; rough = 0.42; }
	else if (zone == 7) { alb = vec3(0.92, 0.9, 0.86); rough = 0.15; }
	else if (zone == 8) { alb = c_eyes.rgb; rough = 0.2; }
	else if (zone == 9) { alb = c_skin.rgb * vec3(0.95, 0.76, 0.74); rough = 0.35; sss = 0.3; }
	else if (zone == 10) {
		// stubble: skin darkened with fine noise-like breakup from the fabric normal texture
		float n = texture(fabric_normal, UV * 25.0).r;
		alb = mix(c_skin.rgb * 0.62, c_hair.rgb, 0.25 + 0.2 * n); rough = 0.7; sss = 0.15;
	}
	else if (zone == 11) { alb = texture(print_a, UV * print_a_scale).rgb; rough = 0.8; cloth = 1.0; }
	else if (zone == 12) { alb = texture(print_b, UV * print_b_scale).rgb; rough = 0.7; cloth = 1.0; }
	else if (zone == 13) { alb = c_jacket.rgb; rough = 0.95; cloth = 1.0; }
	else if (zone == 14) { alb = vec3(0.9, 0.72, 0.35); rough = 0.18; metal = 1.0; }
	else if (zone == 15) { alb = c_accent.rgb; rough = 0.08; metal = 0.2; }
	ALBEDO = alb;
	ROUGHNESS = rough;
	METALLIC = metal;
	SSS_STRENGTH = sss;
	if (cloth > 0.5) {
		NORMAL_MAP = texture(fabric_normal, UV * 12.0).rgb;
		NORMAL_MAP_DEPTH = 0.4;
		// soft sheen at grazing angles (fabric)
		RIM = 0.25;
		RIM_TINT = 0.6;
	}
	EMISSION = emit;
}
