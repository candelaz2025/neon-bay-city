class_name Player
extends CharacterBody3D



const WALK_SPEED:= 2.6
const RUN_SPEED:= 6.8
const AIM_SPEED:= 1.6
const JUMP_VEL:= 5.2
const GRAVITY:= 18.0
const HEROES:= ["mh_marco", "mh_nia"]
const HERO_NAMES:= ["Marco", "Nia"]

var cam: CameraRig
var model: Node3D
var anim: AnimationPlayer
var vehicle: Car = null
var shape: CollisionShape3D
var nearby_car: Car = null
var hero:= 0
var aiming:= false
var pistol: Node3D
var weapon:= "pistol"
var owned:= ["pistol"]
var ammo:= {"pistol": 60}
var _guns:= {}
var _hold: GunHold
var _ready_t:= 0.0
const READY_TIME:= 5.0
var _fire_cd:= 0.0
var _fire_held:= false
var _flash: OmniLight3D
var _flash_t:= 0.0
var _step_d:= 0.0
var outfits:= [0, 0]
var _ragdoll: PhysicalBoneSimulator3D
var _down_t:= 0.0
var _death_t:= 0.0
var _melee: MeleePose
var _melee_move:= ""
var _melee_t:= 0.0
var _melee_hit:= false
var _melee_cd:= 0.0
var _punch_side:= 0


func knock_down(v: Vector3, seconds:= 1.6) -> void:

	if vehicle != null or _ragdoll != null or _death_t > 0.0:
		return
	_ragdoll = Ragdoll.start(model, v, true)
	if _ragdoll == null:
		velocity += v
		return
	_down_t = seconds
	aiming = false
	_holster()
	if anim:
		anim.pause()
	cam.target = Ragdoll.pelvis(_ragdoll)


func _get_up() -> void:
	var at:= Ragdoll.stop(_ragdoll)
	_ragdoll = null
	_down_t = 0.0
	if at != Vector3.INF and at.distance_to(global_position) < 20.0:
		global_position = Vector3(at.x, global_position.y, at.z)
	if anim and anim.assigned_animation != "":
		anim.play(anim.assigned_animation)
	cam.target = vehicle if vehicle else self


func recover() -> void:

	if _ragdoll != null:
		_get_up()


func death_cam(v: Vector3) -> void:


	if _ragdoll != null:
		_get_up()
	_holster()
	var corpse: Node3D = Game.city.scene(HEROES[hero]).instantiate()
	if HEROES[hero].begins_with("mh_"):
		corpse = CharUtil.wrap_mh(corpse)
	get_parent().add_child(corpse)
	corpse.global_transform = model.global_transform
	CharUtil.apply_outfit(corpse, HEROES[hero], outfits[hero])
	var src:= model.find_child("Skeleton3D", true, false) as Skeleton3D
	var dst:= corpse.find_child("Skeleton3D", true, false) as Skeleton3D
	if src and dst:
		for i in mini(src.get_bone_count(), dst.get_bone_count()):
			dst.set_bone_pose(i, src.get_bone_pose(i))
	var sim:= Ragdoll.start(corpse, v, true)
	_death_t = 2.5
	cam.target = Ragdoll.pelvis(sim) if sim else corpse
	get_tree().create_timer(15.0).timeout.connect(func():
		if is_instance_valid(sim):
			Ragdoll.stop(sim)
		if is_instance_valid(corpse):
			corpse.queue_free())


func next_outfit() -> String:
	outfits[hero] = (outfits[hero] + 1) % maxi(1, CharUtil.outfit_count(HEROES[hero]))
	CharUtil.apply_outfit(model, HEROES[hero], outfits[hero])
	return CharUtil.outfit_name(HEROES[hero], outfits[hero])


func _ready() -> void:
	collision_layer = 2
	collision_mask = 1 | 4 | 8
	floor_snap_length = 0.35
	floor_max_angle = deg_to_rad(50)
	shape = CollisionShape3D.new()
	var cap:= CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.8
	shape.shape = cap
	shape.position.y = 0.9
	add_child(shape)
	set_hero(0)


func set_hero(i: int) -> void:
	hero = i
	var yaw:= model.rotation.y if model else 0.0
	if model:
		model.queue_free()
	model = Game.city.scene(HEROES[i]).instantiate()
	if HEROES[i].begins_with("mh_"):
		model = CharUtil.wrap_mh(model)
	add_child(model)
	model.rotation.y = yaw
	CharUtil.style(model, RandomNumberGenerator.new(), HEROES[i])
	CharUtil.apply_outfit(model, HEROES[i], outfits[i])
	anim = CharUtil.get_anim(model)

	var skel:= model.find_child("Skeleton3D", true, false) as Skeleton3D
	pistol = null
	if skel:
		var att:= BoneAttachment3D.new()
		att.bone_name = "hand_r" if skel.find_bone("hand_r") >= 0 else "hand.R"
		skel.add_child(att)
		_guns = {}
		for w in Weapons.ORDER:
			var g: Node3D = Game.city.scene(Weapons.DATA[w].model).instantiate()
			att.add_child(g)
			g.position = Vector3(0.0, 0.11, 0.03)
			g.rotation = Vector3(PI * 0.5, 0, 0)
			g.visible = false
			_guns[w] = g
		pistol = _guns.get(weapon, _guns["pistol"])
		_melee = MeleePose.new()
		_melee.name = "MeleePose"
		skel.add_child(_melee)
		if not _melee.setup():
			_melee.queue_free()
			_melee = null

		_hold = GunHold.new()
		_hold.name = "GunHold"
		skel.add_child(_hold)
		if _hold.setup():
			_hold.influence = 0.0
			_hold.active = false
			for w in _guns:
				_guns[w].transform = _hold.gun_in_hand(w)
		else:
			_hold.queue_free()
			_hold = null


func _physics_process(dt: float) -> void:
	if _death_t > 0.0:
		_death_t -= dt
		velocity = Vector3.ZERO
		if _death_t <= 0.0:
			cam.target = self
		return
	if _down_t > 0.0:
		_down_t -= dt
		velocity = Vector3.ZERO
		if _down_t <= 0.0:
			_get_up()
		return
	if vehicle:
		global_position = vehicle.global_position
		aiming = false
		if Input.is_action_just_pressed("interact") and absf(vehicle.speed) < 6.0:
			exit_vehicle()
		return

	if Input.is_action_just_pressed("switch_char"):
		set_hero((hero + 1) % HEROES.size())
		Game.gameplay.message.emit("สลับเป็น " + HERO_NAMES[hero], Color("#ff9fd6"))

	for i in Weapons.SLOTS.size():
		if Input.is_action_just_pressed("weapon_%d" % (i + 1)):
			select_weapon(Weapons.SLOTS[i], true)
	if Input.is_action_just_pressed("weapon_next"):
		cycle_weapon()
	var unarmed:= weapon == Weapons.FISTS
	aiming = Input.is_action_pressed("aim") and is_on_floor() and not unarmed
	_update_melee(dt, unarmed)
	_ready_t = READY_TIME if aiming else maxf(0.0, _ready_t - dt)
	_update_hold(dt)
	_flash_t -= dt
	if _flash and _flash_t <= 0.0:
		_flash.visible = false
	_fire_cd -= dt
	var wd: Dictionary = Weapons.DATA.get(weapon, Weapons.DATA.pistol)
	var held:= Input.is_action_pressed("fire") and not unarmed
	var pulled:= held and not _fire_held
	_fire_held = held
	var trigger:= held if wd.auto else pulled
	if aiming and trigger and _fire_cd <= 0.0:
		_fire_cd = 1.0 / wd.rate
		if int(ammo.get(weapon, 0)) <= 0:
			if pulled:
				Sfx.play("ui_hover", -4.0, 0.5)
				Game.gameplay.message.emit("กระสุนหมด — ซื้อเพิ่มที่ร้าน NEON ARMS", Color("#ff6b6b"))
		else:
			ammo[weapon] = int(ammo[weapon]) - 1
			_fire(wd)
	var input:= Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var dir:= Vector3(input.x, 0, input.y).rotated(Vector3.UP, cam.yaw)
	var running:= Input.is_action_pressed("sprint") and not aiming
	var spd:= AIM_SPEED if aiming else (RUN_SPEED if running else WALK_SPEED)
	if _melee_move != "":
		spd *= 0.25
	var accel:= 30.0 if is_on_floor() else 6.0
	velocity.x = move_toward(velocity.x, dir.x * spd, accel * dt)
	velocity.z = move_toward(velocity.z, dir.z * spd, accel * dt)
	if not is_on_floor():
		velocity.y -= GRAVITY * dt
	elif Input.is_action_just_pressed("jump") and not aiming:
		velocity.y = JUMP_VEL
	var was_air:= not is_on_floor()
	move_and_slide()

	var hsp:= Vector2(velocity.x, velocity.z).length()
	if is_on_floor():
		if was_air:
			Sfx.step(global_position, true)
			_step_d = 0.0
		elif hsp > 0.3:
			_step_d += hsp * dt
			var stride:= 2.1 if hsp > 4.0 else 0.75
			if _step_d >= stride:
				_step_d = 0.0
				Sfx.step(global_position, hsp > 4.0)

	if aiming or _melee_move != "":
		model.rotation.y = lerp_angle(model.rotation.y, cam.yaw, (22.0 if _melee_move != "" else 14.0) * dt)
	elif dir.length() > 0.1:
		model.rotation.y = lerp_angle(model.rotation.y, atan2(-dir.x, -dir.z), 12.0 * dt)
	var hs:= Vector2(velocity.x, velocity.z).length()
	if aiming:
		if hs > 0.3:
			CharUtil.play(anim, "Walk", hs / 1.45, 0.15)
		else:
			CharUtil.play(anim, "Aim", 1.0, 0.12)
	elif not is_on_floor() and absf(velocity.y) > 1.5:
		CharUtil.play(anim, "Jump", 1.0, 0.15)
	elif hs > 4.0:
		CharUtil.play(anim, "Run", hs / 5.0)
	elif hs > 0.3:
		CharUtil.play(anim, "Walk", hs / 1.45)
	else:
		CharUtil.play(anim, "Idle", 1.0, 0.3)

	nearby_car = _find_car()
	if nearby_car and Input.is_action_just_pressed("interact") and Game.gameplay.near_mission_marker() == "" and not Game.gameplay.near_shop() and not Game.gameplay.near_arms():

		enter_vehicle(nearby_car)


func _find_car() -> Car:
	var best: Car = null
	var bd:= 3.8
	for c: Car in Game.cars:
		if c.pursuit or c.wrecked:
			continue
		var d:= c.global_position.distance_to(global_position)
		if d < bd:
			bd = d
			best = c
	return best


func _exit_spot(c: Car) -> Vector3:


	var b:= c.global_transform.basis
	var left:= -b.x.normalized()
	var back:= b.z.normalized()
	var base:= c.global_position + Vector3.UP * 0.3
	var q:= PhysicsShapeQueryParameters3D.new()
	q.shape = shape.shape
	q.collision_mask = 1 | 8
	q.exclude = [c.get_rid(), get_rid()]
	q.margin = 0.05
	var space:= get_world_3d().direct_space_state
	for off in [left * 1.9, -left * 1.9, left * 2.6, -left * 2.6, back * 3.3, -back * 3.3]:
		q.transform = Transform3D(Basis(), base + off + shape.position)
		if space.intersect_shape(q, 1).is_empty():
			return base + off
	return c.global_position + Vector3.UP * 2.0


func _update_hold(dt: float) -> void:

	var out:= _ready_t > 0.0
	if _hold:
		_hold.weapon = weapon if Weapons.DATA.has(weapon) else "pistol"
		_hold.influence = move_toward(_hold.influence, 1.0 if out else 0.0, dt * (9.0 if out else 4.0))
		_hold.aim = move_toward(_hold.aim, 1.0 if aiming else 0.0, dt * 7.0)
		_hold.kick *= exp(-14.0 * dt)
		_hold.active = _hold.influence > 0.001
		if _hold.active:
			_hold.aim_point = _aim_point()
	for w in _guns:
		_guns[w].visible = w == weapon and (aiming if _hold == null else _hold.influence > 0.02)


func _aim_point() -> Vector3:

	var c:= cam.camera
	var mid:= get_viewport().get_visible_rect().size * 0.5
	var o:= c.project_ray_origin(mid)
	var n:= c.project_ray_normal(mid)
	var start:= o + n * (o.distance_to(global_position + Vector3.UP * 1.4) + 0.3)
	var q:= PhysicsRayQueryParameters3D.create(start, o + n * 150.0, 1 | 4 | 8)
	q.exclude = [get_rid()]
	var hit:= get_world_3d().direct_space_state.intersect_ray(q)
	if hit and (hit.position as Vector3).distance_to(global_position) > 2.0:
		return hit.position
	return o + n * (150.0 if hit.is_empty() else 20.0)


func _holster() -> void:
	_ready_t = 0.0
	if _hold:
		_hold.influence = 0.0
		_hold.aim = 0.0
		_hold.active = false
	for w in _guns:
		_guns[w].visible = false


func cycle_weapon() -> void:
	var i:= Weapons.SLOTS.find(weapon)
	for k in range(1, Weapons.SLOTS.size() + 1):
		var w: String = Weapons.SLOTS[(i + k) % Weapons.SLOTS.size()]
		if w == Weapons.FISTS or w in owned:
			select_weapon(w)
			return


func select_weapon(w: String, tell:= false) -> void:
	if w == Weapons.FISTS:
		if weapon != w:
			_holster()
		weapon = w
		return
	if not w in owned:
		if tell:
			Game.gameplay.message.emit("ยังไม่มี %s — ซื้อได้ที่ร้าน NEON ARMS" % Weapons.DATA[w].name, Color("#ff9fd6"))
		return
	if w != weapon:
		_fire_cd = minf(_fire_cd, 0.25)
	weapon = w
	if _guns.has(w):
		pistol = _guns[w]


func give_weapon(w: String) -> void:
	if not w in owned:
		owned.append(w)
	ammo[w] = int(ammo.get(w, 0)) + int(Weapons.DATA[w].ammo)
	select_weapon(w)


func _fire(wd: Dictionary) -> void:

	Sfx.play("gunshot", wd.db, wd.pitch * randf_range(0.96, 1.04))
	var c:= cam.camera
	var mid:= get_viewport().get_visible_rect().size * 0.5
	var from:= c.project_ray_origin(mid)
	var fwd:= c.project_ray_normal(mid)
	var right:= fwd.cross(Vector3.UP).normalized()
	var up:= right.cross(fwd).normalized()
	var any:= false
	for k in int(wd.pellets):
		var a:= randf() * TAU
		var r:= sqrt(randf()) * float(wd.spread)
		var d:= (fwd + right * cos(a) * r + up * sin(a) * r).normalized()
		any = Game.gameplay.shoot(from, d, wd.range, wd.dmg, false, k == 0) or any
	Game.gameplay.gunfire_noise(any)
	if Game.net:
		var muzzle:= pistol.global_transform * Vector3(0, 0.01, -float(wd.muzzle)) if pistol else global_position + Vector3.UP * 1.4
		Game.net.local_shot(muzzle, Game.gameplay.last_shot_end, weapon)
	cam.kick(float(wd.kick))
	if _hold:
		_hold.kick = minf(_hold.kick + 1.0, 1.6)
	if pistol:
		if _flash == null:
			_flash = OmniLight3D.new()
			_flash.light_color = Color("#ffd27a")
			_flash.omni_range = 3.5
			_flash.light_energy = 3.5
			add_child(_flash)

		_flash.global_position = pistol.global_transform * Vector3(0, 0.01, -float(wd.muzzle))
		_flash.visible = true
		_flash_t = 0.06


func enter_vehicle(c: Car) -> void:
	recover()
	_holster()
	Sfx.play_at("door", c.global_position, -9.0)
	if Game.gameplay:
		Game.gameplay.police.erase(c)
	vehicle = c
	c.set_driver(self)
	visible = false
	shape.disabled = true
	velocity = Vector3.ZERO
	cam.target = c


func exit_vehicle() -> void:
	var c:= vehicle
	vehicle = null
	c.set_driver(null)
	Sfx.play_at("door", c.global_position, -9.0, 1.08)
	global_position = _exit_spot(c)
	reset_physics_interpolation()
	model.rotation.y = c.global_rotation.y
	visible = true
	shape.disabled = false
	cam.target = self


# ------------------------------------------------------------------ unarmed: punch & kick
func _update_melee(dt: float, unarmed: bool) -> void:
	_melee_cd -= dt
	if _melee_move != "":
		_melee_t += dt
		if _melee:
			_melee.facing = -model.global_basis.z
		var m: String = "kick" if _melee_move == "kick" else "punch"
		var hit_at:= _melee.hit_time(_melee_move) if _melee else 0.15
		if not _melee_hit and _melee_t >= hit_at:
			_melee_hit = true
			_melee_strike(m)
		var dur:= _melee.duration(_melee_move) if _melee else 0.4
		if _melee_t >= dur:
			_melee_move = ""
		return
	if not unarmed or not is_on_floor() or _melee_cd > 0.0:
		return
	if Input.is_action_just_pressed("fire"):
		_punch_side = 1 - _punch_side
		_start_melee("punch_r" if _punch_side == 1 else "punch_l")
	elif Input.is_action_just_pressed("aim"):
		_start_melee("kick")


func _start_melee(move: String) -> void:
	_melee_move = move
	_melee_t = 0.0
	_melee_hit = false
	_melee_cd = 0.05
	model.rotation.y = lerp_angle(model.rotation.y, cam.yaw, 0.6)
	if _melee:
		_melee.facing = -model.global_basis.z
		_melee.play(move)
	Sfx.play("ui_hover", -12.0, 0.45 if move == "kick" else 0.6)
	if Game.net:
		Game.net.local_melee(move)


func _melee_strike(m: String) -> void:
	var d: Dictionary = Weapons.MELEE[m]
	var fwd:= -model.global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var center:= global_position + Vector3.UP * float(d.height) + fwd * float(d.reach)
	var q:= PhysicsShapeQueryParameters3D.new()
	var sph:= SphereShape3D.new()
	sph.radius = float(d.radius)
	q.shape = sph
	q.transform = Transform3D(Basis(), center)
	q.collision_mask = 4
	q.exclude = [get_rid()]
	var hits:= get_world_3d().direct_space_state.intersect_shape(q, 8)
	var any:= false
	var seen:= {}
	for h in hits:
		var col: Object = h.collider
		if col == null or seen.has(col):
			continue
		seen[col] = true
		if col is Npc:
			col.knock(fwd * float(d.push) + Vector3.UP * (1.5 if m == "punch" else 3.0))
			any = true
		elif col is RemotePlayer and Game.net:
			if (col as RemotePlayer).hp > 0.0:
				Game.net.melee_hit(col, m, fwd)
				any = true
	if any:
		Sfx.play_at("impact", center, -2.0, 0.7 if m == "kick" else 0.85)
		cam.kick(0.01 if m == "punch" else 0.02)
		for n: Npc in Game.npcs:
			if n.global_position.distance_to(global_position) < 18.0:
				n.panic()
