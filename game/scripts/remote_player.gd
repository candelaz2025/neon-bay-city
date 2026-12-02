class_name RemotePlayer
extends AnimatableBody3D
# Another player in the room. Snapshots arrive ~20x/s; we render ~110 ms in the past and
# interpolate between them (extrapolating briefly if a packet is late), so motion stays smooth.

const DELAY_MS:= 110.0
const MAX_EXTRAP_MS:= 250.0

var peer_id:= 0
var display_name:= "Player"
var hero:= -1
var outfit:= -1
var hp:= 100.0

var model: Node3D
var anim: AnimationPlayer
var label: Label3D
var shape: CollisionShape3D
var car: AnimatableBody3D
var _car_kind:= ""
var _car_paint:= ""
var _car_wheels:= {}
var _car_wheel_r:= 0.36
var _guns:= {}
var _hold: GunHold
var _melee: MeleePose
var _weapon:= "pistol"
var _flash: OmniLight3D
var _flash_t:= 0.0
var _tracer: MeshInstance3D
var _tracer_t:= 0.0

var _buf: Array = []          # [{ts, p, r, ...}] ordered by ts
var _offset:= INF             # local_ms - sender_ms (smallest seen = least delayed)
var _last_anim:= ""
var _in_car:= false
var _dead_t:= 0.0


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	sync_to_physics = false
	collision_layer = 4          # "npc" layer -> bullets (mask 1|4|8) and the local player collide with it
	collision_mask = 0
	shape = CollisionShape3D.new()
	var cap:= CapsuleShape3D.new()
	cap.radius = 0.32
	cap.height = 1.8
	shape.shape = cap
	shape.position.y = 0.9
	add_child(shape)
	label = Label3D.new()
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position.y = 2.15
	label.pixel_size = 0.0045
	label.font_size = 44
	label.outline_size = 12
	label.modulate = Color("#ffe066")
	label.outline_modulate = Color(0, 0, 0, 0.85)
	label.font = load("res://assets/fonts/Kanit-SemiBold.ttf")
	label.no_depth_test = true
	label.fixed_size = false
	add_child(label)
	_update_label()


func setup(info: Dictionary) -> void:
	peer_id = int(info.get("id", 0))
	display_name = str(info.get("name", "Player"))
	set_look(int(info.get("hero", 0)), int(info.get("outfit", 0)))
	_update_label()


func set_look(h: int, o: int) -> void:
	h = clampi(h, 0, Player.HEROES.size() - 1)
	if h == hero and o == outfit:
		return
	var kind: String = Player.HEROES[h]
	if h != hero:
		hero = h
		if model:
			model.queue_free()
		model = Game.city.scene(kind).instantiate()
		if kind.begins_with("mh_"):
			model = CharUtil.wrap_mh(model)
		add_child(model)
		CharUtil.style(model, RandomNumberGenerator.new(), kind)
		anim = CharUtil.get_anim(model)
		_last_anim = ""
		_attach_guns()
	outfit = o
	CharUtil.apply_outfit(model, kind, outfit)


func _attach_guns() -> void:
	_guns.clear()
	_hold = null
	_melee = null
	var skel:= model.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel == null:
		return
	var att:= BoneAttachment3D.new()
	att.bone_name = "hand_r" if skel.find_bone("hand_r") >= 0 else "hand.R"
	skel.add_child(att)
	for w in Weapons.ORDER:
		var g: Node3D = Game.city.scene(Weapons.DATA[w].model).instantiate()
		att.add_child(g)
		g.position = Vector3(0.0, 0.11, 0.03)
		g.rotation = Vector3(PI * 0.5, 0, 0)
		g.visible = false
		_guns[w] = g
	_melee = MeleePose.new()
	skel.add_child(_melee)
	if not _melee.setup():
		_melee.queue_free()
		_melee = null
	_hold = GunHold.new()
	skel.add_child(_hold)
	if _hold.setup():
		_hold.influence = 0.0
		_hold.active = false
		for w in _guns:
			_guns[w].transform = _hold.gun_in_hand(w)
	else:
		_hold.queue_free()
		_hold = null


func set_display_name(n: String) -> void:
	display_name = n
	_update_label()


func _update_label() -> void:
	if label:
		label.text = display_name if hp > 0.0 else display_name + "  KO"


# ------------------------------------------------------------------ snapshots
func push_state(s: Dictionary) -> void:
	var ts:= float(s.get("ts", 0.0))
	var now:= float(Time.get_ticks_msec())
	var off:= now - ts
	# lowest offset = fastest packet; let it creep up slowly so clock drift/jitter changes are absorbed
	_offset = off if (_offset == INF or off < _offset) else _offset + (off - _offset) * 0.01
	s["_p"] = Net.a3v(s.get("p"))
	s["_ts"] = ts
	if not _buf.is_empty() and ts <= float(_buf[-1]._ts):
		return
	_buf.append(s)
	while _buf.size() > 2 and float(_buf[1]._ts) < ts - 1000.0:
		_buf.pop_front()
	var h:= int(s.get("hero", hero))
	var o:= int(s.get("of", outfit))
	if h != hero or o != outfit:
		set_look(h, o)
	var new_hp:= float(s.get("hp", 100.0))
	if (new_hp > 0.0) != (hp > 0.0):
		hp = new_hp
		_update_label()
	hp = new_hp
	if _buf.size() == 1:
		global_position = s._p
		rotation.y = 0.0


func _sample() -> Dictionary:
	# returns interpolated {p, r, s(state)} at render time
	var render_t:= float(Time.get_ticks_msec()) - _offset - DELAY_MS
	var n:= _buf.size()
	if n == 0:
		return {}
	if n == 1 or render_t <= float(_buf[0]._ts):
		return {"p": _buf[0]._p, "r": float(_buf[0].get("r", 0.0)), "cr": float(_buf[0].get("cr", 0.0)), "s": _buf[0]}
	for i in range(n - 1):
		var a: Dictionary = _buf[i]
		var b: Dictionary = _buf[i + 1]
		if render_t <= float(b._ts):
			var k:= (render_t - float(a._ts)) / maxf(1.0, float(b._ts) - float(a._ts))
			var teleport: bool = (a._p as Vector3).distance_to(b._p) > 25.0 or int(a.get("m", 0)) != int(b.get("m", 0))
			if teleport:
				k = 1.0 if k > 0.5 else 0.0
			return {"p": (a._p as Vector3).lerp(b._p, k), "r": lerp_angle(float(a.get("r", 0.0)), float(b.get("r", 0.0)), k),
				"cr": lerp_angle(float(a.get("cr", 0.0)), float(b.get("cr", 0.0)), k), "s": b if k > 0.5 else a}
	# late packet: extrapolate from the last two snapshots for a short while
	var a2: Dictionary = _buf[n - 2]
	var b2: Dictionary = _buf[n - 1]
	var span:= maxf(1.0, float(b2._ts) - float(a2._ts))
	var ahead:= minf(render_t - float(b2._ts), MAX_EXTRAP_MS)
	var vel: Vector3 = ((b2._p as Vector3) - (a2._p as Vector3)) / span
	if vel.length() * 1000.0 > 60.0:
		vel = Vector3.ZERO
	return {"p": (b2._p as Vector3) + vel * ahead, "r": float(b2.get("r", 0.0)), "cr": float(b2.get("cr", 0.0)), "s": b2}


func _process(dt: float) -> void:
	var smp:= _sample()
	if smp.is_empty():
		return
	var s: Dictionary = smp.s
	var in_car:= int(s.get("m", 0)) == 1
	if in_car != _in_car:
		_in_car = in_car
		if model:
			model.visible = not in_car
		shape.disabled = in_car
		label.position.y = 2.6 if in_car else 2.15
	global_position = smp.p
	if model:
		model.rotation.y = smp.r
	if in_car:
		_update_car(s, smp.p, smp.cr, dt)
	elif car:
		car.queue_free()
		car = null
		_car_kind = ""

	# animation
	var an:= str(s.get("a", "Idle"))
	if anim and not in_car:
		if an != _last_anim and anim.has_animation(an):
			anim.play(an, 0.15)
			_last_anim = an
		anim.speed_scale = float(s.get("as", 1.0))

	# weapon pose
	var w_i:= int(s.get("w", 0))
	var unarmed:= w_i < 0
	_weapon = Weapons.ORDER[clampi(w_i, 0, Weapons.ORDER.size() - 1)]
	var out:= int(s.get("o", 0)) == 1 and not in_car and not unarmed
	if _melee and _melee.playing():
		_melee.facing = -model.global_basis.z
	var aiming:= int(s.get("aim", 0)) == 1
	if _hold:
		_hold.weapon = _weapon
		_hold.influence = move_toward(_hold.influence, 1.0 if out else 0.0, dt * (9.0 if out else 4.0))
		_hold.aim = move_toward(_hold.aim, 1.0 if aiming else 0.0, dt * 7.0)
		_hold.kick *= exp(-14.0 * dt)
		_hold.active = _hold.influence > 0.001
		if _hold.active:
			_hold.aim_point = Net.a3v(s.get("ap", Net.v3a(global_position + Vector3.UP * 1.4 - global_basis.z * 10.0)))
	for w in _guns:
		_guns[w].visible = not unarmed and w == _weapon and (_hold.influence > 0.02 if _hold else aiming)

	_flash_t -= dt
	if _flash and _flash_t <= 0.0:
		_flash.visible = false
	if _tracer:
		_tracer_t -= dt
		_tracer.visible = _tracer_t > 0.0


func _update_car(s: Dictionary, pos: Vector3, yaw: float, dt: float) -> void:
	var cv: Array = s.get("cv", [])
	if cv.size() < 4:
		return
	var kind:= str(cv[0])
	var paint:= str(cv[1])
	if kind != _car_kind or paint != _car_paint or car == null:
		_build_car(kind, paint)
	car.global_position = pos
	car.rotation = Vector3(0, yaw, 0)
	var steer:= float(cv[2])
	var spd:= float(cv[3])
	for w in _car_wheels:
		var n: Node3D = _car_wheels[w]
		n.rotation.x -= spd / _car_wheel_r * dt
		if w.begins_with("Wheel_F"):
			n.rotation.y = steer


func _build_car(kind: String, paint: String) -> void:
	if car:
		car.queue_free()
	_car_kind = kind
	_car_paint = paint
	_car_wheels.clear()
	car = AnimatableBody3D.new()
	car.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	car.sync_to_physics = false
	car.collision_layer = 8          # vehicle layer: local cars and the local player bump into it
	car.collision_mask = 0
	car.set_meta("remote_player", self)
	get_parent().add_child(car)
	var ps:= Game.city.scene(kind) if ResourceLoader.exists("res://assets/models/%s.scn" % kind) else Game.city.scene("car_sedan")
	var m: Node3D = ps.instantiate()
	car.add_child(m)
	City.apply_lod(m, 260.0 * Game.detail, true)
	var mat:= InstMat.make(Car.vehicle_material(), "res://shaders/vehicle.gdshader", {"paint": Color(paint) if paint.is_valid_html_color() else Color.WHITE}, false)
	if kind == "car_police":
		mat.set_shader_parameter("siren", 0.0)
	for mi: MeshInstance3D in m.find_children("*", "MeshInstance3D", true, false):
		mi.material_override = mat
	for w in ["Wheel_FL", "Wheel_FR", "Wheel_RL", "Wheel_RR"]:
		var n:= m.find_child(w, true, false) as Node3D
		if n:
			_car_wheels[w] = n
			_car_wheel_r = maxf(n.position.y, 0.2)
	var ab:= City.mesh_aabb(m)
	var cs:= CollisionShape3D.new()
	var bs:= BoxShape3D.new()
	bs.size = Vector3(ab.size.x - 0.1, ab.size.y - 0.15, ab.size.z - 0.1)
	cs.shape = bs
	cs.position = ab.get_center() + Vector3(0, 0.075, 0)
	car.add_child(cs)
	m.position.y = Car.RIDE
	var hl:= SpotLight3D.new()
	hl.spot_range = 30
	hl.spot_angle = 35
	hl.light_color = Color("#fff3d6")
	hl.position = Vector3(0, 0.8 + Car.RIDE, -ab.size.z * 0.5 - 0.2)
	hl.visible = Game.night > 0.25
	car.add_child(hl)


# ------------------------------------------------------------------ effects
func play_melee(move: String) -> void:
	if _melee and not _in_car:
		_melee.facing = -model.global_basis.z
		_melee.play(move)
		Sfx.play_at("ui_hover", global_position + Vector3.UP * 1.3, -10.0, 0.45 if move == "kick" else 0.6)


func show_shot(from: Vector3, to: Vector3, weapon: String) -> void:
	var wd: Dictionary = Weapons.DATA.get(weapon, Weapons.DATA.pistol)
	Sfx.play_at("gunshot", from, float(wd.db) - 2.0, float(wd.pitch) * randf_range(0.96, 1.04))
	if _hold:
		_hold.kick = minf(_hold.kick + 1.0, 1.6)
	if _flash == null:
		_flash = OmniLight3D.new()
		_flash.light_color = Color("#ffd27a")
		_flash.omni_range = 3.5
		_flash.light_energy = 3.5
		_flash.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(_flash)
	_flash.global_position = from
	_flash.visible = true
	_flash_t = 0.06
	if _tracer == null:
		_tracer = MeshInstance3D.new()
		var cyl:= CylinderMesh.new()
		cyl.top_radius = 0.012
		cyl.bottom_radius = 0.012
		cyl.height = 1.0
		cyl.radial_segments = 4
		cyl.rings = 1
		var mat:= StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(1.0, 0.85, 0.5, 0.75)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		cyl.material = mat
		_tracer.mesh = cyl
		_tracer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_tracer.top_level = true
		_tracer.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(_tracer)
	var d:= to - from
	var len:= d.length()
	if len > 0.1:
		var y:= d / len
		var x:= y.cross(Vector3.UP if absf(y.y) < 0.95 else Vector3.RIGHT).normalized()
		var z:= x.cross(y)
		_tracer.global_transform = Transform3D(Basis(x, y * len, z), from + d * 0.5)
		_tracer.visible = true
		_tracer_t = 0.05


func _exit_tree() -> void:
	if car and is_instance_valid(car):
		car.queue_free()
