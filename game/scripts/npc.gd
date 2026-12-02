class_name Npc
extends CharacterBody3D



enum State {WALK, IDLE, PANIC, DOWN}

const GRAVITY:= 18.0

var state:= State.WALK
var model: Node3D
var anim: AnimationPlayer
var prev:= -1
var target:= -1
var offset:= 0.0
var walk_speed:= 1.4
var state_t:= 0.0
var _look_t:= 0.0
var far:= false
var _ragdoll: PhysicalBoneSimulator3D
var _scale:= 1.0


func setup(rng: RandomNumberGenerator, start: int) -> void:
	collision_layer = 4
	collision_mask = 1 | 2 | 8
	floor_snap_length = 0.3
	floor_max_angle = deg_to_rad(50)
	var cs:= CollisionShape3D.new()
	var cap:= CapsuleShape3D.new()
	cap.radius = 0.28
	cap.height = 1.75
	cs.shape = cap
	cs.position.y = 0.88
	add_child(cs)
	model = Game.city.scene("character_f" if rng.randf() < 0.5 else "character_m").instantiate()
	add_child(model)
	_scale = rng.randf_range(0.92, 1.06)
	model.scale = Vector3(_scale, _scale, _scale)
	CharUtil.style(model, rng, "npc")
	anim = CharUtil.get_anim(model)
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		mi.visibility_range_end = 120.0 * Game.detail
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if Game.detail < 1.0 else GeometryInstance3D.SHADOW_CASTING_SETTING_ON

	walk_speed = rng.randf_range(1.15, 1.6)
	offset = rng.randf_range(-0.9, 0.9)
	place_at(start, rng)


func place_at(node: int, rng: RandomNumberGenerator) -> void:
	var c:= Game.city
	prev = node
	var links: PackedInt32Array = c.walk_links[node]
	target = links[rng.randi() % links.size()]
	var t:= rng.randf()
	global_position = c.walk_nodes[node].lerp(c.walk_nodes[target], t) + Vector3.UP * 0.05
	_end_ragdoll(false)
	velocity = Vector3.ZERO
	state = State.WALK
	model.rotation = Vector3.ZERO
	model.position.y = 0.0


func _goal() -> Vector3:
	var c:= Game.city
	var a:= c.walk_nodes[prev]
	var b:= c.walk_nodes[target]
	var d:= (b - a).normalized()
	return b + d.cross(Vector3.UP) * offset


func knock(impulse: Vector3) -> void:
	if state == State.DOWN:
		return
	state = State.DOWN
	state_t = 4.0
	Sfx.play_at("door", global_position + Vector3.UP, -5.0, 0.62)
	velocity = Vector3.ZERO

	if Ragdoll.can_start() and Game.player and global_position.distance_to(Game.player.global_position) < 60.0:
		model.scale = Vector3.ONE
		_ragdoll = Ragdoll.start(model, impulse * 0.5 + Vector3.UP * (1.5 + impulse.length() * 0.12))
	if _ragdoll == null:
		velocity = impulse * 0.6 + Vector3.UP * 4.0
		model.rotation.x = -PI * 0.5
		model.position.y = 0.3
	if anim:
		anim.pause()

	for n: Npc in Game.npcs:
		if n != self and n.global_position.distance_to(global_position) < 18.0:
			n.panic()


func panic() -> void:
	if state == State.DOWN:
		return
	state = State.PANIC
	state_t = 5.0


func _physics_process(dt: float) -> void:
	state_t -= dt
	if not is_on_floor():
		velocity.y -= GRAVITY * dt
	match state:
		State.DOWN:
			if _ragdoll == null:
				velocity.x = move_toward(velocity.x, 0.0, 8.0 * dt)
				velocity.z = move_toward(velocity.z, 0.0, 8.0 * dt)
				move_and_slide()
			if state_t <= 0.0:
				_end_ragdoll(true)
				model.rotation.x = 0.0
				model.position.y = 0.0
				if anim and anim.assigned_animation != "":
					anim.play(anim.assigned_animation)
				state = State.PANIC
				state_t = 4.0
			return
		State.IDLE:
			velocity.x = 0.0
			velocity.z = 0.0
			move_and_slide()
			CharUtil.play(anim, "Idle", 1.0, 0.3)
			if state_t <= 0.0:
				state = State.WALK
			return

	_look_t -= dt
	if _look_t <= 0.0:
		_look_t = 0.3
		var p:= Game.player
		var was_far:= far
		far = p.global_position.distance_squared_to(global_position) > 70.0 * 70.0
		if anim and far != was_far:
			if far:
				anim.pause()
			elif anim.assigned_animation != "":
				anim.play(anim.assigned_animation)
		if p and p.vehicle and absf(p.vehicle.speed) > 14.0 and p.global_position.distance_to(global_position) < 12.0:

			panic()
	if state == State.PANIC and state_t <= 0.0:
		state = State.WALK

	var goal:= _goal()
	var to:= goal - global_position
	to.y = 0.0
	if to.length() < 0.7:
		_arrive()
		return
	var spd:= 4.6 if state == State.PANIC else walk_speed
	var dir:= to.normalized()
	velocity.x = dir.x * spd
	velocity.z = dir.z * spd
	if far:

		global_position += Vector3(velocity.x, 0.0, velocity.z) * dt
		return
	move_and_slide()
	model.rotation.y = lerp_angle(model.rotation.y, atan2(-dir.x, -dir.z), 8.0 * dt)
	if state == State.PANIC:
		CharUtil.play(anim, "Run", spd / 4.5)
	else:
		CharUtil.play(anim, "Walk", spd / 1.45)


func _arrive() -> void:
	var c:= Game.city
	var links: PackedInt32Array = c.walk_links[target]
	var opts: Array[int] = []
	for l in links:
		if l != prev:
			opts.append(l)
	if opts.is_empty():
		opts.append(prev)
	prev = target
	target = opts[randi() % opts.size()]
	if state == State.WALK and randf() < 0.12:
		state = State.IDLE
		state_t = randf_range(2.0, 6.0)


func _end_ragdoll(stand_there: bool) -> void:

	if _ragdoll == null:
		return
	var at:= Ragdoll.stop(_ragdoll)
	_ragdoll = null
	model.scale = Vector3(_scale, _scale, _scale)
	if stand_there and at != Vector3.INF and at.distance_to(global_position) < 25.0:
		global_position = Vector3(at.x, global_position.y, at.z)


func _exit_tree() -> void:
	if _ragdoll != null:
		Ragdoll.active = maxi(0, Ragdoll.active - 1)
	Game.npcs.erase(self)
