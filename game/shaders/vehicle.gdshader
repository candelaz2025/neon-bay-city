// One material per vehicle (body + wheels). Zones come from vertex colour RGBA bits
// (blender/make_vehicles.py). Paint colour, brake lights and sirens are per-instance.
shader_type spatial;
render_mode specular_schlick_ggx;

global uniform float city_night;

instance uniform vec4 paint : source_color = vec4(0.6, 0.08, 0.06, 1.0);
instance uniform float siren = 0.0;      // 1 = police lights flashing
instance uniform float brake = 0.0;      // 1 = brake lights

varying flat int zone;

void vertex() {
	zone = int(COLOR.r > 0.5) + 2 * int(COLOR.g > 0.5) + 4 * int(COLOR.b > 0.5) + 8 * int(COLOR.a > 0.5);
}

void fragment() {
	vec3 alb = paint.rgb;
	float rough = 0.3;
	float metal = 0.0;
	float cc = 0.0;
	vec3 emit = vec3(0.0);
	float lights = mix(0.15, 1.0, city_night);
	if (zone == 0) { alb = paint.rgb; rough = 0.28; metal = 0.55; cc = 1.0; }
	else if (zone == 1) { alb = vec3(0.015, 0.02, 0.025); rough = 0.02; metal = 0.0; }
	else if (zone == 2) { alb = vec3(0.035); rough = 0.55; }
	else if (zone == 3) { alb = vec3(0.92, 0.93, 0.95); rough = 0.08; metal = 1.0; }
	else if (zone == 4) { alb = vec3(1.0, 0.98, 0.9); rough = 0.1; emit = vec3(1.0, 0.95, 0.82) * 3.0 * lights; }
	else if (zone == 5) { alb = vec3(0.6, 0.02, 0.02); rough = 0.2; emit = vec3(1.0, 0.05, 0.03) * (0.6 * lights + 2.5 * brake); }
	else if (zone == 6) { alb = vec3(0.045); rough = 0.85; }
	else if (zone == 7) { alb = vec3(0.75, 0.77, 0.8); rough = 0.22; metal = 1.0; }
	else if (zone == 8) { alb = vec3(0.4); rough = 0.35; metal = 1.0; }
	else if (zone == 9) { alb = vec3(0.93, 0.93, 0.9); rough = 0.5; }
	else if (zone == 10) { alb = vec3(1.0, 0.95, 0.7); emit = vec3(1.0, 0.82, 0.3) * 1.5 * lights; }
	else if (zone == 11) { alb = vec3(0.04); rough = 0.4; }
	else if (zone == 12) { alb = vec3(0.94); rough = 0.3; metal = 0.3; cc = 1.0; }
	else if (zone == 13) {
		float on = siren * step(0.5, fract(TIME * 2.5));
		alb = vec3(0.5, 0.05, 0.05); emit = vec3(1.0, 0.05, 0.05) * (0.2 + 6.0 * on);
	}
	else if (zone == 14) {
		float on = siren * step(0.5, fract(TIME * 2.5 + 0.5));
		alb = vec3(0.05, 0.1, 0.5); emit = vec3(0.1, 0.25, 1.0) * (0.2 + 6.0 * on);
	}
	ALBEDO = alb;
	ROUGHNESS = rough;
	METALLIC = metal;
	CLEARCOAT = cc;
	CLEARCOAT_ROUGHNESS = 0.05;
	EMISSION = emit;
}
