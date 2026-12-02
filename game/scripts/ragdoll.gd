class_name Ragdoll
extends RefCounted





const MAX_ACTIVE:= 8


const SPECS:= [

	["pelvis", ["spine_02", "spine_01"], 0.13, 12.0, 0.0, 0.0],
	["spine_02", ["neck_01", "spine_03"], 0.14, 12.0, 25.0, 12.0],
	["head", [], 0.11, 5.0, 40.0, 30.0],
	["upperarm_l", ["lowerarm_l"], 0.055, 2.5, 75.0, 30.0],
	["upperarm_r", ["lowerarm_r"], 0.055, 2.5, 75.0, 30.0],
	["lowerarm_l", ["hand_l"], 0.045, 1.5, 70.0, 10.0],
	["lowerarm_r", ["hand_r"], 0.045, 1.5, 70.0, 10.0],
	["thigh_l", ["calf_l"], 0.08, 7.0, 55.0, 15.0],
	["thigh_r", ["calf_r"], 0.08, 7.0, 55.0, 15.0],
	["calf_l", ["foot_l"], 0.06, 4.0, 70.0, 5.0],
	["calf_r", ["foot_r"], 0.06, 4.0, 70.0, 5.0],

	["hips", ["spine"], 0.13, 12.0, 0.0, 0.0],
	["spine", ["chest"], 0.13, 8.0, 25.0, 12.0],
	["chest", ["neck", "head"], 0.15, 9.0, 25.0, 12.0],
	["upper_arm.L", ["forearm.L", "hand.L"], 0.055, 2.5, 75.0, 30.0],
	["upper_arm.R", ["forearm.R", "hand.R"], 0.055, 2.5, 75.0, 30.0],
	["forearm.L", ["hand.L"], 0.045, 1.5, 70.0, 10.0],
	["forearm.R", ["hand.R"], 0.045, 1.5, 70.0, 10.0],
	["thigh.L", ["shin.L"], 0.08, 7.0, 55.0, 15.0],
	["thigh.R", ["shin.R"], 0.08, 7.0, 55.0, 15.0],
	["shin.L", ["foot.L"], 0.06, 4.0, 70.0, 5.0],
	["shin.R", ["foot.R"], 0.06, 4.0, 70.0, 5.0],
]

static var active:= 0


static func can_start() -> bool:
	return active < MAX_ACTIVE


static func start(model: Node, velocity: Vector3, force:= false) -> PhysicalBoneSimulator3D:


	var skel:= model.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel == null or (not force and not can_start()):
		return null
	var sim:= PhysicalBoneSimulator3D.new()
	sim.name = "Ragdoll"
	skel.add_child(sim)

	var todo:= []
	for spec in SPECS:
		var b:= skel.find_bone(spec[0])
		if b >= 0:
			todo.append([_depth(skel, b), b, spec])
	todo.sort_custom(func(x, y): return x[0] < y[0])
	for e in todo:
		var spec: Array = e[2]
		var tip:= -1
		for t in spec[1]:
			tip = skel.find_bone(t)
			if tip >= 0:
				break
		sim.add_child(_body(skel, e[1], tip, spec))
	if sim.get_child_count() == 0:
		sim.queue_free()
		return null
	sim.physical_bones_start_simulation()
	if velocity != Vector3.ZERO:
		_push(sim, velocity)
	active += 1
	return sim


static func _push(sim: PhysicalBoneSimulator3D, velocity: Vector3) -> void:
	await sim.get_tree().physics_frame
	if is_instance_valid(sim):
		for pb in sim.get_children():
			(pb as PhysicalBone3D).apply_central_impulse(velocity * (pb as PhysicalBone3D).mass)


static func pelvis(sim: PhysicalBoneSimulator3D) -> Node3D:

	return sim.get_child(0) as Node3D if sim and is_instance_valid(sim) and sim.get_child_count() > 0 else null


static func stop(sim: PhysicalBoneSimulator3D) -> Vector3:

	if sim == null or not is_instance_valid(sim):
		return Vector3.INF
	var at:= Vector3.INF
	if sim.get_child_count() > 0:
		at = (sim.get_child(0) as Node3D).global_position
	sim.physical_bones_stop_simulation()
	sim.queue_free()
	active = maxi(0, active - 1)
	return at


static func _depth(skel: Skeleton3D, b: int) -> int:
	var d:= 0
	while skel.get_bone_parent(b) >= 0:
		b = skel.get_bone_parent(b)
		d += 1
	return d


static func _body(skel: Skeleton3D, b: int, tip: int, spec: Array) -> PhysicalBone3D:
	var pb:= PhysicalBone3D.new()
	pb.name = "RB_" + String(spec[0])
	pb.bone_name = spec[0]
	pb.mass = spec[3]
	pb.friction = 0.9
	pb.bounce = 0.05
	pb.angular_damp = 4.0
	pb.linear_damp = 0.4
	pb.collision_layer = 0
	pb.collision_mask = 1
	var cs:= CollisionShape3D.new()
	if tip >= 0:

		var to:= (skel.get_bone_global_rest(b).affine_inverse() * skel.get_bone_global_rest(tip)).origin
		var half:= to.length() * 0.5
		var cap:= CapsuleShape3D.new()
		cap.radius = minf(spec[2], half * 0.9)
		cap.height = maxf(half * 2.0, cap.radius * 2.0 + 0.01)
		cs.shape = cap
		cs.transform = Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO)
		var up:= Vector3.UP if not Vector3.UP.cross(to).is_zero_approx() else Vector3.BACK
		var bb:= Basis.looking_at(to, up)
		pb.body_offset = Transform3D(bb, bb * Vector3(0, 0, -half))

		pb.joint_offset = Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0, 0, half))
	else:
		var sph:= SphereShape3D.new()
		sph.radius = spec[2]
		cs.shape = sph
		pb.body_offset = Transform3D(Basis(), Vector3(0, spec[2] * 0.8, 0))
		pb.joint_offset = Transform3D(Basis(Vector3.FORWARD, PI * 0.5), Vector3(0, -spec[2] * 0.8, 0))
	pb.add_child(cs)
	if spec[4] > 0.0:

		pb.joint_type = PhysicalBone3D.JOINT_TYPE_PIN
	else:
		pb.joint_type = PhysicalBone3D.JOINT_TYPE_NONE
	return pb
