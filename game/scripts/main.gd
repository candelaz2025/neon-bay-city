extends Node3D



var NUM_CARS:= 34
var NUM_NPCS:= 90
var is_web:= OS.has_feature("web")
const CAR_MODELS:= ["car_sedan", "car_sedan", "car_sport", "car_taxi", "car_suv", "car_classic"]
const CAR_PAINTS:= ["#c0392b", "#2980b9", "#ecf0f1", "#1b1b1e", "#27ae60", "#8e44ad",
	"#f39c12", "#ff6f91", "#16a085", "#7f8c8d"]

@export var start_hour:= 17.6
@export var day_length_minutes:= 12.0

var city: City
var player: Player
var cam: CameraRig
var hud: Hud
var sun: DirectionalLight3D
var moon: DirectionalLight3D
var env: Environment
var sky_mat: ShaderMaterial
var time_of_day:= 17.6
var rng:= RandomNumberGenerator.new()
var lamp_pool: Array[OmniLight3D] = []
var _lamp_t:= 0.0
var _recycle_t:= 0.0
var _spawn_point:= Vector3.ZERO


func _ready() -> void:
	rng.seed = 42
	time_of_day = start_hour
	if is_web:
		NUM_CARS = 18
		NUM_NPCS = 40
		quality = 0
	Game.detail = [0.6, 0.8, 1.0, 1.25][quality]
	_setup_input()
	_setup_environment()

	city = City.new()
	city.name = "City"
	add_child(city)
	Game.city = city
	city.generate()


	player = Player.new()
	player.name = "Player"
	add_child(player)
	Game.player = player
	var start:= city.block_center(City.N - 1, 3) + Vector3(City.BLOCK * 0.5 - 2.0, 0.3, 4.0)
	player.global_position = start
	cam = CameraRig.new()
	add_child(cam)
	cam.target = player
	cam.yaw = 0.0
	cam.global_position = start
	Game.cam = cam
	player.cam = cam


	var parked:= _spawn_car("car_classic", Color("#efe4cf"))
	parked.global_position = Vector3(City.N * City.CELL + City.LANE, 0.1, start.z - 2.0)
	parked.rotation.y = 0.0

	_spawn_traffic()
	_spawn_npcs()
	city.register_glow(self)

	for k in (6 if is_web else 12):
		var l:= OmniLight3D.new()
		l.light_color = Color("#ffd9a0")
		l.omni_range = 18.0
		l.omni_attenuation = 1.4
		l.light_volumetric_fog_energy = 2.0
		l.visible = false
		add_child(l)
		lamp_pool.append(l)

	var gp:= Gameplay.new()
	gp.name = "Gameplay"
	add_child(gp)
	Game.gameplay = gp
	hud = Hud.new()
	add_child(hud)
	apply_quality(quality)

	var ns: Node3D = NetSync.new()
	ns.name = "NetSync"
	add_child(ns)
	Game.net = ns
	var ui:= NetUI.new()
	ui.name = "NetUI"
	add_child(ui)
	# everyone in a room shares the same clock (time of day)
	_spawn_point = start


func _setup_input() -> void:
	var keys:= {
		"move_forward": [KEY_W, KEY_UP], "move_back": [KEY_S, KEY_DOWN],
		"move_left": [KEY_A, KEY_LEFT], "move_right": [KEY_D, KEY_RIGHT],
		"sprint": [KEY_SHIFT], "jump": [KEY_SPACE], "interact": [KEY_E, KEY_F],
		"toggle_mouse": [KEY_ESCAPE], "time_skip": [KEY_T], "toggle_help": [KEY_H],
		"quality": [KEY_G], "auto_res": [KEY_R], "aim": [KEY_Q], "switch_char": [KEY_TAB],
		"radio": [KEY_N], "mute": [KEY_M],
		"weapon_1": [KEY_1], "weapon_2": [KEY_2], "weapon_3": [KEY_3], "weapon_4": [KEY_4], "weapon_5": [KEY_5],
		"weapon_next": [KEY_C],
	}
	for action in keys:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		for k in keys[action]:
			var ev:= InputEventKey.new()
			ev.physical_keycode = k
			InputMap.action_add_event(action, ev)
	if not InputMap.has_action("fire"):
		InputMap.add_action("fire")
	var lmb:= InputEventMouseButton.new()
	lmb.button_index = MOUSE_BUTTON_LEFT
	InputMap.action_add_event("fire", lmb)
	var kx:= InputEventKey.new()
	kx.physical_keycode = KEY_X
	InputMap.action_add_event("fire", kx)
	var rmb:= InputEventMouseButton.new()
	rmb.button_index = MOUSE_BUTTON_RIGHT
	InputMap.action_add_event("aim", rmb)


func _setup_environment() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	sky_mat = ShaderMaterial.new()
	sky_mat.shader = load("res://shaders/sky.gdshader")
	var sky:= Sky.new()
	sky.sky_material = sky_mat
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	sky.radiance_size = Sky.RADIANCE_SIZE_64 if is_web else Sky.RADIANCE_SIZE_128
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.15
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_strength = 1.1
	env.glow_bloom = 0.03
	env.glow_hdr_threshold = 1.4
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.set_glow_level(0, 0.0)
	env.set_glow_level(2, 1.0)
	env.set_glow_level(4, 0.6)
	env.set_glow_level(5, 0.4)
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_density = 0.00045
	env.fog_aerial_perspective = 0.6
	env.fog_sky_affect = 0.25
	env.fog_height = 8.0
	env.fog_height_density = 0.002
	env.ssao_enabled = true
	env.ssao_radius = 1.2
	env.ssao_intensity = 2.2
	env.ssao_detail = 0.6
	env.ssil_enabled = true
	env.ssil_radius = 4.0
	env.ssr_enabled = true
	env.ssr_max_steps = 72
	env.ssr_fade_in = 0.1
	env.ssr_fade_out = 2.5
	env.ssr_depth_tolerance = 0.25
	env.sdfgi_enabled = true
	env.sdfgi_use_occlusion = true
	env.sdfgi_cascades = 5
	env.sdfgi_min_cell_size = 0.25
	env.sdfgi_energy = 0.9
	env.sdfgi_bounce_feedback = 0.4
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.0022
	env.volumetric_fog_length = 160.0
	env.volumetric_fog_anisotropy = 0.65
	env.volumetric_fog_detail_spread = 2.0
	env.volumetric_fog_gi_inject = 0.6
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.12
	env.adjustment_contrast = 1.06
	var we:= WorldEnvironment.new()
	we.environment = env
	add_child(we)

	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 260.0
	sun.directional_shadow_split_1 = 0.06
	sun.directional_shadow_split_2 = 0.18
	sun.directional_shadow_split_3 = 0.45
	sun.directional_shadow_blend_splits = true
	sun.shadow_blur = 1.2
	sun.light_angular_distance = 0.6
	sun.light_volumetric_fog_energy = 1.4
	add_child(sun)
	moon = DirectionalLight3D.new()
	moon.light_color = Color("#8fa8ff")
	moon.light_energy = 0.0
	moon.shadow_enabled = true
	moon.directional_shadow_max_distance = 120.0
	add_child(moon)




const QUALITY_NAMES:= ["Low", "Medium", "High", "Ultra"]
var quality:= 2

const TARGET_FPS:= 30.0
var auto_res:= true
var render_scale:= 1.0
var _fps_acc:= 0.0
var _fps_frames:= 0
var _sky_t:= 0.0
var _slow_t:= 0.0
var _perf_warm:= 10.0


func apply_quality(q: int) -> void:
	quality = q
	env.sdfgi_enabled = q >= 3
	env.ssil_enabled = q >= 3
	env.ssr_enabled = q >= 2
	env.volumetric_fog_enabled = q >= 2
	env.ssao_enabled = q >= 1
	env.glow_enabled = true
	sun.directional_shadow_max_distance = [70.0, 120.0, 180.0, 260.0][q]
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if q <= 1 else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS

	moon.shadow_enabled = q >= 2
	RenderingServer.directional_shadow_atlas_set_size([2048, 4096, 4096, 8192][q], true)
	get_viewport().msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_2X, Viewport.MSAA_4X][q]
	if not is_web:  # FXAA isn't available in the WebGL (Compatibility) renderer
		get_viewport().screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if q <= 1 else Viewport.SCREEN_SPACE_AA_DISABLED
	get_viewport().scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	if cam:
		cam.camera.far = [700.0, 1000.0, 1600.0, 2500.0][q]
	Game.detail = [0.6, 0.8, 1.0, 1.25][q]
	render_scale = 1.0
	get_viewport().scaling_3d_scale = render_scale


func _update_perf(dt: float) -> void:

	_fps_acc += dt
	_fps_frames += 1
	if _fps_acc < 0.5:
		return
	var fps:= _fps_frames / _fps_acc
	var span:= _fps_acc
	_fps_acc = 0.0
	_fps_frames = 0
	if not auto_res:
		return
	if fps < TARGET_FPS - 1.0 and render_scale > 0.5:
		render_scale = maxf(0.5, render_scale - (0.1 if fps < 22.0 else 0.05))
	elif fps > TARGET_FPS + 14.0 and render_scale < 1.0:
		render_scale = minf(1.0, render_scale + 0.05)
	get_viewport().scaling_3d_scale = render_scale


	_perf_warm = maxf(0.0, _perf_warm - span)
	if is_web or quality == 0 or _perf_warm > 0.0 or get_tree().current_scene != self:
		_slow_t = 0.0
		return
	_slow_t = _slow_t + span if (render_scale <= 0.5 and fps < TARGET_FPS - 3.0) else 0.0
	if _slow_t >= 5.0:
		apply_quality(quality - 1)
		_slow_t = 0.0
		_perf_warm = 6.0
		if Game.gameplay:
			Game.gameplay.message.emit("ปรับกราฟิกเป็น %s อัตโนมัติให้ลื่นขึ้น · กด G เพื่อเปลี่ยนเอง" % QUALITY_NAMES[quality], Color("#ffd23f"))



func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("quality"):

		apply_quality(1 - mini(quality, 1) if is_web else (quality + 3) % 4)
	elif e.is_action_pressed("auto_res"):
		auto_res = not auto_res
		if not auto_res:
			render_scale = 1.0
			get_viewport().scaling_3d_scale = 1.0
	elif not is_web and e is InputEventKey and e.pressed and not e.echo and (e.keycode == KEY_F11 or (e.keycode == KEY_ENTER and e.alt_pressed)):


		var fs:= DisplayServer.window_get_mode() >= DisplayServer.WINDOW_MODE_FULLSCREEN
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MAXIMIZED if fs else DisplayServer.WINDOW_MODE_FULLSCREEN)



func _process(dt: float) -> void:
	var rate:= 24.0 / (day_length_minutes * 60.0)
	if Input.is_action_pressed("time_skip") and not Net.online:
		rate *= 40.0
	if Net.online:
		time_of_day = fmod(start_hour + Net.room_seconds() * 24.0 / (day_length_minutes * 60.0), 24.0)
	else:
		time_of_day = fmod(time_of_day + dt * rate, 24.0)
	_update_perf(dt)
	_update_lighting()
	_lamp_t -= dt
	if _lamp_t <= 0.0:
		_lamp_t = 0.5
		_update_lamps()
	_recycle_t -= dt
	if _recycle_t <= 0.0:
		_recycle_t = 1.0
		_recycle_far()
	hud.update(time_of_day)


func _update_lighting() -> void:
	var a:= (time_of_day - 6.0) / 12.0 * PI
	var elev:= sin(a)
	sun.rotation = Vector3(-a, deg_to_rad(-35.0), 0)
	moon.rotation = Vector3(-a + PI, deg_to_rad(-35.0), 0)
	var dayf:= clampf(elev * 3.0 + 0.3, 0.0, 1.0)
	var sunset:= 1.0 - clampf(absf(elev) * 3.5, 0.0, 1.0)
	var night:= clampf(1.0 - (elev + 0.12) * 5.0, 0.0, 1.0)
	Game.night = night
	sun.light_energy = clampf(elev * 4.0, 0.0, 1.0) * 2.0
	sun.visible = elev > -0.02
	sun.light_color = Color("#ff9a5a").lerp(Color("#fff3e0"), clampf(elev * 2.5, 0.0, 1.0))
	moon.light_energy = night * 0.18
	moon.visible = night > 0.05

	var day_top:= Color("#2a63c9")
	var day_hor:= Color("#b5d6f0")
	var set_top:= Color("#33306b")
	var set_hor:= Color("#ff8a50")
	var night_top:= Color("#03050f")
	var night_hor:= Color("#141a33")
	var top:= night_top.lerp(day_top, dayf).lerp(set_top, sunset * 0.7)
	var hor:= night_hor.lerp(day_hor, dayf).lerp(set_hor, sunset * 0.85)
	_sky_t -= get_process_delta_time()
	RenderingServer.global_shader_parameter_set("city_night", night)
	city.set_night(night)
	env.ambient_light_energy = lerpf(0.25, 1.0, dayf)
	if _sky_t > 0.0 and not Input.is_action_pressed("time_skip"):
		return
	_sky_t = 0.5
	sky_mat.set_shader_parameter("cloud_time", Time.get_ticks_msec() * 0.001)
	var toward_sun:= sun.global_transform.basis.z
	sky_mat.set_shader_parameter("top_color", top)
	sky_mat.set_shader_parameter("horizon_color", hor)
	sky_mat.set_shader_parameter("ground_color", hor.darkened(0.55))
	sky_mat.set_shader_parameter("sun_dir", toward_sun)
	sky_mat.set_shader_parameter("moon_dir", moon.global_transform.basis.z)
	sky_mat.set_shader_parameter("sun_color", sun.light_color)
	sky_mat.set_shader_parameter("sun_energy", clampf(elev * 6.0 + 0.6, 0.0, 1.0))
	sky_mat.set_shader_parameter("night", night)
	sky_mat.set_shader_parameter("cloud_lit", Color(1, 0.97, 0.93).lerp(Color("#ffb07a"), sunset).lerp(Color("#2a2f45"), night))
	sky_mat.set_shader_parameter("cloud_shadow", Color("#8a96aa").lerp(Color("#6a4a6a"), sunset).lerp(Color("#0c0f1c"), night))
	env.ambient_light_energy = lerpf(0.25, 1.0, dayf)
	env.fog_light_color = hor
	env.volumetric_fog_albedo = Color(1, 1, 1).lerp(Color("#ffc9a0"), sunset)
	env.volumetric_fog_emission = Color("#1a1030") * night * 0.15
	RenderingServer.global_shader_parameter_set("city_night", night)
	city.set_night(night)


func _update_lamps() -> void:
	var on:= Game.night > 0.25
	if not on:
		for l in lamp_pool:
			l.visible = false
		return
	var p:= player.global_position
	var near:= city.lamp_positions.filter(func(v): return v.distance_squared_to(p) < 90.0 * 90.0)
	near.sort_custom(func(x, y): return x.distance_squared_to(p) < y.distance_squared_to(p))
	for k in lamp_pool.size():
		var l:= lamp_pool[k]
		if k < near.size():
			l.visible = true
			l.global_position = near[k]
			l.light_energy = 3.0 * Game.night
		else:
			l.visible = false


func _spawn_car(model: String, paint: Color) -> Car:
	var c:= Car.new()
	add_child(c)
	c.setup(model, paint)
	Game.cars.append(c)
	return c


func _random_segment(near:= Vector3.INF, min_d:= 0.0, max_d:= 1000000000.0) -> Array:
	for tries in 60:
		var a:= Vector2i(rng.randi_range(0, City.N), rng.randi_range(0, City.N))
		var dirs:= [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
		var b: Vector2i = a + dirs[rng.randi() % 4]
		if b.x < 0 or b.y < 0 or b.x > City.N or b.y > City.N:
			continue
		if near != Vector3.INF:
			var d:= city.intersection_pos(a.x, a.y).distance_to(near)
			if d < min_d or d > max_d:
				continue
		var free:= true
		var mid:= (city.intersection_pos(a.x, a.y) + city.intersection_pos(b.x, b.y)) * 0.5
		for c: Car in Game.cars:
			if c.global_position.distance_to(mid) < 30.0:
				free = false
				break
		if free:
			return [a, b]
	return []


func _spawn_traffic() -> void:
	for k in NUM_CARS:
		_add_traffic_car(_random_segment())


func _add_traffic_car(seg: Array) -> void:
	if seg.is_empty():
		return
	var m: String = CAR_MODELS[rng.randi() % CAR_MODELS.size()]
	var c:= _spawn_car(m, Color(CAR_PAINTS[rng.randi() % CAR_PAINTS.size()]))
	c.start_ai(seg[0], seg[1])


func _spawn_npcs() -> void:
	var nodes:= city.walk_nodes.size()
	for k in NUM_NPCS:
		var n:= Npc.new()
		add_child(n)

		var idx:= rng.randi() % nodes
		if k < NUM_NPCS / 2:
			idx = _walk_node_near(player.global_position, 0.0, 120.0)
		n.setup(rng, idx)
		Game.npcs.append(n)


func _walk_node_near(p: Vector3, min_d: float, max_d: float) -> int:
	for tries in 80:
		var i:= rng.randi() % city.walk_nodes.size()
		var d:= city.walk_nodes[i].distance_to(p)
		if d >= min_d and d <= max_d:
			return i
	return rng.randi() % city.walk_nodes.size()


func _recycle_far() -> void:

	var p:= player.global_position
	for n: Npc in Game.npcs:
		if n.global_position.distance_to(p) > 170.0:
			n.place_at(_walk_node_near(p, 60.0, 140.0), rng)
	var mission_car = Game.gameplay.mission.get("car") if Game.gameplay else null
	for c: Car in Game.cars.duplicate():
		var d:= c.global_position.distance_to(p)
		if c.wrecked:

			var age:= (Time.get_ticks_msec() - int(c.get_meta("wreck_time", 0))) / 1000.0
			if d > 120.0 or (age > 90.0 and d > 40.0):
				Game.cars.erase(c)
				c.queue_free()
			continue

		var idle: bool = not c.ai and not c.pursuit and c.driver == null and not c.has_meta("owned") and c != mission_car and not (Game.gameplay and c in Game.gameplay.police)

		if (c.ai or idle) and d > 260.0:
			var seg:= _random_segment(p, 90.0, 220.0)
			if not seg.is_empty():
				c.start_ai(seg[0], seg[1])

	var traffic:= Game.cars.filter(func(c): return c.ai and not c.pursuit).size()
	if traffic < NUM_CARS:
		_add_traffic_car(_random_segment(p, 120.0, 240.0))
