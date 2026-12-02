class_name Car
extends CharacterBody3D



const WHEELBASE:= 2.6
const GRAVITY:= 20.0


const RIDE:= 0.165

var kind:= "car_sedan"
var model: Node3D
var wheels:= {}
var wheel_r:= 0.36
var speed:= 0.0
var steer:= 0.0
var driver: Player = null
var ai:= false
var cruise:= 11.0
var from_i:= Vector2i.ZERO
var to_i:= Vector2i.ZERO
var targets: Array[Vector3] = []
var _blocked_t:= 0.0
var pursuit:= false
var hp:= 6
var wrecked:= false


func wreck() -> void:

	if wrecked:
		return
	wrecked = true
	set_meta("wreck_time", Time.get_ticks_msec())
	pursuit = false
	ai = false
	speed = 0.0
	set_siren(false)
	Sfx.play_at("crash", global_position + Vector3.UP, 0.0, 0.7)
	if Game.gameplay:
		Game.gameplay.police.erase(self)
	var smoke:= CPUParticles3D.new()
	smoke.amount = 40
	smoke.lifetime = 2.5
	smoke.direction = Vector3.UP
	smoke.spread = 15.0
	smoke.initial_velocity_min = 1.5
	smoke.initial_velocity_max = 3.0
	smoke.gravity = Vector3(0, 0.5, 0)
	smoke.scale_amount_min = 0.6
	smoke.scale_amount_max = 1.6
	var sm:= SphereMesh.new()
	sm.radius = 0.4
	sm.height = 0.8
	smoke.mesh = sm
	var mm:= StandardMaterial3D.new()
	mm.albedo_color = Color(0.12, 0.12, 0.12, 0.6)
	mm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smoke.material_override = mm
	smoke.position = Vector3(0, 1.0, -half.z * 0.6)
	add_child(smoke)
var _ignore_t:= 0.0
var _crash_t:= 0.0
var _stuck_t:= 0.0
var _reverse_t:= 0.0
var _rev_steer:= 0.0
var _approach:= false

var _body: Node3D
var _body_rest:= Transform3D()
var _roll:= 0.0
var _roll_v:= 0.0
var _pitch:= 0.0
var _pitch_v:= 0.0
var _heave:= 0.0
var _heave_v:= 0.0
var _prev_speed:= 0.0
var _prev_vy:= 0.0
var _headlight: SpotLight3D
var half:= Vector3(1, 0.7, 2.2)
var _meshes: Array = []
var _brake:= false
static var _vmat: ShaderMaterial


static func vehicle_material() -> ShaderMaterial:

	if _vmat == null:
		_vmat = ShaderMaterial.new()
		_vmat.shader = load("res://shaders/vehicle.gdshader")
	return _vmat


var _mat: ShaderMaterial


func set_siren(on: bool) -> void:
	if _mat:
		_mat.set_shader_parameter("siren", 1.0 if on else 0.0)


func _set_brake(on: bool) -> void:
	if on == _brake:
		return
	_brake = on
	if _mat:
		_mat.set_shader_parameter("brake", 1.0 if on else 0.0)


func setup(model_name: String, paint: Color) -> void:
	kind = model_name
	collision_layer = 8
	collision_mask = 1 | 2 | 8
	floor_snap_length = 0.4
	floor_max_angle = deg_to_rad(45)
	model = Game.city.scene(model_name).instantiate()
	add_child(model)
	City.apply_lod(model, 260.0 * Game.detail, true)
	if model_name == "car_taxi":
		paint = Color("#f5c518")
	elif model_name == "car_police":
		paint = Color("#16181c")
	_meshes = []
	_mat = InstMat.make(vehicle_material(), "res://shaders/vehicle.gdshader", {"paint": paint}, false)
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		mi.material_override = _mat
		_meshes.append(mi)
	for w in ["Wheel_FL", "Wheel_FR", "Wheel_RL", "Wheel_RR"]:
		var n:= model.find_child(w, true, false) as Node3D
		if n:
			wheels[w] = n
			wheel_r = maxf(n.position.y, 0.2)
	var ab:= City.mesh_aabb(model)
	half = ab.size * 0.5
	var cs:= CollisionShape3D.new()
	var bs:= BoxShape3D.new()
	bs.size = Vector3(ab.size.x - 0.1, ab.size.y - 0.15, ab.size.z - 0.1)
	cs.shape = bs
	cs.position = ab.get_center() + Vector3(0, 0.075, 0)
	add_child(cs)
	model.position.y = RIDE
	_body = model.find_child("Body", false, false) as Node3D
	if _body:
		_body_rest = _body.transform
	cruise = randf_range(9.0, 13.0)


func set_driver(p: Player) -> void:
	driver = p
	if p:
		ai = false
		if _headlight == null:
			_headlight = SpotLight3D.new()
			_headlight.spot_range = 40
			_headlight.spot_angle = 35
			_headlight.light_color = Color("#fff3d6")
			_headlight.position = Vector3(0, 0.8 + RIDE, -half.z - 0.2)
			add_child(_headlight)
	if _headlight:
		_headlight.visible = p != null


func start_pursuit() -> void:

	ai = false
	pursuit = true
	cruise = 21.0
	set_siren(true)


var _wp:= Vector3.INF


func _road_point(p: Vector3) -> Array:


	var lim:= float(City.N * City.CELL)
	var xc:= clampf(roundf(p.x / City.CELL), 0, City.N) * City.CELL
	var zc:= clampf(roundf(p.z / City.CELL), 0, City.N) * City.CELL
	if absf(p.x - xc) <= absf(p.z - zc):
		return [Vector3(xc + clampf(p.x - xc, -4.5, 4.5), 0, clampf(p.z, 0, lim)), true, xc]
	return [Vector3(clampf(p.x, 0, lim), 0, zc + clampf(p.z - zc, -4.5, 4.5)), false, zc]


func _on_road(along_z: bool, coord: float) -> bool:
	var off:= global_position.x - coord if along_z else global_position.z - coord
	return absf(off) < City.ROAD * 0.5 + 1.5


func _pursuit_target() -> Vector3:





	var pl:= Game.player
	var p:= pl.global_position
	var d:= global_position.distance_to(p)
	_approach = false
	if pl.vehicle != null and d < 20.0:
		_wp = Vector3.INF
		return p
	var near:= _road_point(p)
	if d < 70.0:
		if _on_road(near[1], near[2]):
			_wp = Vector3.INF
			_approach = true
			return near[0]

		var cross:= roundf((global_position.z if near[1] else global_position.x) / City.CELL) * City.CELL
		cross = clampf(cross, 0, City.N * City.CELL)
		if _on_road(not near[1], cross):
			_wp = Vector3.INF
			return Vector3(near[2], 0, cross) if near[1] else Vector3(cross, 0, near[2])
	if _wp != Vector3.INF and global_position.distance_to(_wp) > 8.0 and global_position.distance_to(_wp) < 160.0:
		return _wp
	var cur:= Vector2i(roundi(global_position.x / City.CELL), roundi(global_position.z / City.CELL))
	cur = cur.clamp(Vector2i.ZERO, Vector2i(City.N, City.N))
	var tgt:= Vector2i(roundi(p.x / City.CELL), roundi(p.z / City.CELL)).clamp(Vector2i.ZERO, Vector2i(City.N, City.N))
	var here:= Game.city.intersection_pos(cur.x, cur.y)
	if global_position.distance_to(here) > 9.0:
		_wp = here
	elif cur == tgt:
		_wp = near[0]
	else:
		var dg:= tgt - cur
		var step:= Vector2i(signi(dg.x), 0) if absi(dg.x) >= absi(dg.y) else Vector2i(0, signi(dg.y))
		var nxt:= cur + step
		_wp = Game.city.intersection_pos(nxt.x, nxt.y)
	return _wp


func start_ai(a: Vector2i, b: Vector2i) -> void:
	ai = true
	from_i = a
	to_i = b
	targets = _segment(a, b)
	global_position = targets[0] + Vector3.DOWN * 0.15
	var d:= targets[1] - targets[0]
	rotation.y = atan2(-d.x, -d.z)
	targets.pop_front()
	speed = cruise * 0.7


func _segment(a: Vector2i, b: Vector2i) -> Array[Vector3]:
	var pa:= Game.city.intersection_pos(a.x, a.y)
	var pb:= Game.city.intersection_pos(b.x, b.y)
	var d:= (pb - pa).normalized()
	var r:= d.cross(Vector3.UP)
	var out: Array[Vector3] = [pa + d * (City.ROAD * 0.5 + 0.5) + r * City.LANE,
		pb - d * (City.ROAD * 0.5 + 1.5) + r * City.LANE]
	return out


func _next_segment() -> void:
	var opts: Array[Vector2i] = []
	for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var n: Vector2i = to_i + o
		if n.x >= 0 and n.y >= 0 and n.x <= City.N and n.y <= City.N and n != from_i:
			opts.append(n)
	if opts.is_empty():
		opts.append(from_i)
	var nxt: Vector2i = opts[randi() % opts.size()]
	from_i = to_i
	to_i = nxt
	targets = _segment(from_i, to_i)


func _obstacle_ahead() -> bool:
	var fwd:= -global_transform.basis.z
	var right:= global_transform.basis.x
	var look:= 5.0 + speed * 0.9
	if _ignore_t <= 0.0:
		for c: Car in Game.cars:
			if c == self:
				continue
			var rel:= c.global_position - global_position
			var f:= rel.dot(fwd)
			if f > 0.5 and f < look and absf(rel.dot(right)) < 2.2:
				return true
	for n: Npc in Game.npcs:
		var rel:= n.global_position - global_position
		var f:= rel.dot(fwd)
		if f > 0.0 and f < look * 0.8 and absf(rel.dot(right)) < 1.7:
			return true
	var p:= Game.player
	if p and p.vehicle == null:
		var rel:= p.global_position - global_position
		var f:= rel.dot(fwd)
		if f > 0.0 and f < look and absf(rel.dot(right)) < 1.8:
			return true
	return false


func _physics_process(dt: float) -> void:
	var fwd:= -global_transform.basis.z
	var steer_in:= 0.0
	if wrecked:
		speed = move_toward(speed, 0.0, 20.0 * dt)
	elif driver:
		var thr:= Input.get_axis("move_back", "move_forward")
		steer_in = Input.get_axis("move_right", "move_left")
		if thr > 0.0:
			speed += (18.0 if speed >= 0.0 else 30.0) * thr * dt
		elif thr < 0.0:
			speed -= (28.0 if speed > 0.5 else 9.0) * -thr * dt
		else:
			speed = move_toward(speed, 0.0, 4.0 * dt)
		if Input.is_action_pressed("jump"):
			speed = move_toward(speed, 0.0, 26.0 * dt)
		speed = clampf(speed, -9.0, 36.0)
	elif pursuit and _reverse_t > 0.0:

		_reverse_t -= dt
		steer_in = -_rev_steer
		speed = move_toward(speed, -6.0, 16.0 * dt)
	elif pursuit:
		var to_t:= _pursuit_target() - global_position
		to_t.y = 0.0
		var diff:= wrapf(atan2(-to_t.x, -to_t.z) - rotation.y, -PI, PI)
		steer_in = clampf(diff * 2.5, -1.0, 1.0)
		var want:= cruise * (1.0 - clampf(absf(diff), 0.0, 1.2) * 0.55)
		if _approach:
			want = minf(want, 4.0 + to_t.length() * 0.9)
		var pl:= Game.player
		if pl.vehicle == null and (to_t.length() < 2.5 or global_position.distance_to(pl.global_position) < 7.0):
			want = 0.0
		if absf(diff) > 1.6 and want > 0.0:
			want = 7.0
		speed = move_toward(speed, want, (8.0 if want > speed else 18.0) * dt)
		_stuck_t = _stuck_t + dt if (want > 3.0 and absf(speed) < 1.5) else 0.0
		if _stuck_t > 1.2:
			_stuck_t = 0.0
			_reverse_t = 1.2
			_rev_steer = steer_in if absf(steer_in) > 0.2 else 1.0
	elif ai:
		_ignore_t -= dt
		if targets.is_empty():
			_next_segment()
		var to_t:= targets[0] - global_position
		to_t.y = 0.0
		if to_t.length() < 3.0:
			targets.pop_front()
			if targets.is_empty():
				_next_segment()
			to_t = targets[0] - global_position
			to_t.y = 0.0
		var diff:= wrapf(atan2(-to_t.x, -to_t.z) - rotation.y, -PI, PI)
		steer_in = clampf(diff * 2.2, -1.0, 1.0)
		var want:= cruise * (1.0 - clampf(absf(diff), 0.0, 1.0) * 0.6)
		if _obstacle_ahead():
			want = 0.0
			_blocked_t += dt
			if _blocked_t > 4.0:
				_ignore_t = 2.0
				_blocked_t = 0.0
		else:
			_blocked_t = 0.0
		speed = move_toward(speed, want, (5.0 if want > speed else 16.0) * dt)
	else:
		speed = move_toward(speed, 0.0, 10.0 * dt)

	if driver:
		_set_brake(Input.get_axis("move_back", "move_forward") < 0.0 and speed > 0.5 or Input.is_action_pressed("jump"))
	var max_steer:= lerpf(0.6, 0.16, clampf(absf(speed) / 30.0, 0.0, 1.0))
	steer = move_toward(steer, steer_in * max_steer, 3.0 * dt)
	rotation.y += speed / WHEELBASE * tan(steer) * dt
	fwd = -global_transform.basis.z
	velocity.x = fwd.x * speed
	velocity.z = fwd.z * speed
	if ai and not pursuit and Game.player and global_position.distance_squared_to(Game.player.global_position) > 110.0 * 110.0:
		global_position += Vector3(velocity.x, 0.0, velocity.z) * dt
		return
	if is_on_floor():
		velocity.y = -0.5
	else:
		velocity.y -= GRAVITY * dt
	move_and_slide()


	var real:= get_real_velocity()
	var fs:= real.dot(fwd)
	_crash_t -= dt
	if absf(fs) + 1.0 < absf(speed):
		var impact:= absf(speed) - absf(fs)
		if impact > 5.0 and _crash_t <= 0.0 and Game.player and global_position.distance_squared_to(Game.player.global_position) < 50.0 * 50.0:

			_crash_t = 0.7
			Sfx.play_at("crash", global_position + Vector3.UP * 0.5,
				linear_to_db(clampf(impact / 18.0, 0.25, 1.0)), randf_range(0.9, 1.1))

			_pitch_v -= signf(speed) * clampf(impact, 0.0, 25.0) * 0.08
			_heave_v += clampf(impact, 0.0, 25.0) * 0.02
			if driver and impact > 9.0:
				speed = -signf(speed) * minf(impact * 0.15, 3.5)
				_update_body(dt)
				return
		speed = lerpf(speed, fs, 0.5)


	var pl:= Game.player
	if absf(speed) > 8.0 and pl and pl.vehicle == null and driver == null:
		var rp:= pl.global_position - global_position
		if absf(rp.dot(fwd)) < half.z + 0.4 and absf(rp.dot(global_transform.basis.x)) < half.x + 0.3:
			var hit:= fwd * speed * 0.45 + Vector3.UP * 3.0
			Game.gameplay.last_hit = hit
			Game.gameplay.damage(absf(speed) * 1.5)
			Sfx.play_at("door", pl.global_position + Vector3.UP, -4.0, 0.6)
			if Game.gameplay.health > 0.0 and pl._death_t <= 0.0:
				pl.knock_down(hit)
			speed *= 0.6

	if absf(speed) > 5.0:
		var right:= global_transform.basis.x
		for n: Npc in Game.npcs:
			var rel:= n.global_position - global_position
			if absf(rel.dot(fwd)) < half.z + 0.4 and absf(rel.dot(right)) < half.x + 0.3 and absf(rel.y) < 2.0:
				n.knock(fwd * speed + right * signf(rel.dot(right)) * 3.0)
				speed *= 0.9


	for w in wheels:
		var n: Node3D = wheels[w]
		n.rotation.x -= speed / wheel_r * dt
		if w.begins_with("Wheel_F"):
			n.rotation.y = steer
	_update_body(dt)


func _update_body(dt: float) -> void:


	if _body == null:
		return
	var yaw_rate:= speed / WHEELBASE * tan(steer)
	var a_lat:= speed * yaw_rate
	var a_long:= (speed - _prev_speed) / maxf(dt, 0.0001)
	_prev_speed = speed
	var vy:= get_real_velocity().y
	var a_vert:= (vy - _prev_vy) / maxf(dt, 0.0001)
	_prev_vy = vy
	var roll_t:= clampf(a_lat * 0.006, -0.09, 0.09)
	var pitch_t:= clampf(a_long * 0.0035, -0.07, 0.07)
	_roll_v += ((roll_t - _roll) * 60.0 - _roll_v * 9.0) * dt
	_roll += _roll_v * dt
	_pitch_v += ((pitch_t - _pitch) * 70.0 - _pitch_v * 10.0) * dt
	_pitch += _pitch_v * dt
	_heave_v += (-_heave * 90.0 - _heave_v * 11.0 - clampf(a_vert, -40.0, 40.0) * 0.02) * dt
	_heave = clampf(_heave + _heave_v * dt, -0.08, 0.08)
	var b:= Basis(Vector3.FORWARD, _roll) * Basis(Vector3.RIGHT, _pitch)
	_body.transform = Transform3D(b, Vector3(0, _heave, 0)) * _body_rest


func _exit_tree() -> void:
	Game.cars.erase(self)
	if Game.gameplay:
		Game.gameplay.police.erase(self)
