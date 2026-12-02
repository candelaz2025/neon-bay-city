class_name MeleePose
extends SkeletonModifier3D
# Procedural punch / kick layered on top of the walk/idle animation (the hero rigs ship no attack clips).
# Each attack bends the arm or leg chain toward the character's facing direction, with a little torso
# twist / lean, following a quick wind-up -> strike -> recover curve.

const MOVES:= {
	# dur: seconds, peak: 0..1 of dur where the limb is fully extended (hit frame)
	"punch_r": {"dur": 0.36, "peak": 0.38},
	"punch_l": {"dur": 0.36, "peak": 0.38},
	"kick": {"dur": 0.62, "peak": 0.42},
}

var facing:= Vector3.FORWARD     # world-space direction the strike goes (set by the owner every frame)
var move:= ""
var _start_ms:= 0
var _b:= {}


func setup() -> bool:
	var sk:= get_skeleton()
	if sk == null:
		return false
	for n in ["spine_01", "spine_03", "upperarm_r", "lowerarm_r", "hand_r", "upperarm_l", "lowerarm_l", "hand_l",
			"thigh_r", "calf_r", "foot_r", "thigh_l"]:
		var i:= sk.find_bone(n)
		if i < 0:
			return false
		_b[n] = i
	active = false
	return true


func play(m: String) -> void:
	if not MOVES.has(m) or _b.is_empty():
		return
	move = m
	_start_ms = Time.get_ticks_msec()
	active = true
	influence = 1.0


func playing() -> bool:
	return move != "" and progress() < 1.0


func progress() -> float:
	if move == "":
		return 1.0
	return (Time.get_ticks_msec() - _start_ms) / 1000.0 / float(MOVES[move].dur)


func duration(m: String) -> float:
	return float(MOVES.get(m, {"dur": 0.4}).dur)


func hit_time(m: String) -> float:
	var d: Dictionary = MOVES.get(m, {"dur": 0.4, "peak": 0.4})
	return float(d.dur) * float(d.peak)


# 0 -> 1 -> 0 strike curve: fast snap out to the peak, short hold, slower recovery
func _amount(t: float, peak: float) -> float:
	if t <= 0.0 or t >= 1.0:
		return 0.0
	if t < peak:
		var k:= t / peak
		return 1.0 - pow(1.0 - k, 3.0)
	var hold:= peak + 0.12
	if t < hold:
		return 1.0
	var r:= (t - hold) / (1.0 - hold)
	return 1.0 - r * r * (3.0 - 2.0 * r)


func _process_modification() -> void:
	if move == "":
		return
	var t:= progress()
	if t >= 1.0:
		move = ""
		active = false
		return
	var sk:= get_skeleton()
	var a:= _amount(t, float(MOVES[move].peak))
	if a <= 0.001:
		return
	var inv:= sk.global_basis.inverse()
	var fwd:= (inv * facing).normalized()
	var up:= (inv * Vector3.UP).normalized()
	var right:= fwd.cross(up).normalized()
	match move:
		"punch_r", "punch_l":
			var s:= "r" if move == "punch_r" else "l"
			var side:= 1.0 if s == "r" else -1.0
			# torso turns into the punch
			_turn(_b.spine_03, up, side * 0.45 * a)
			_point(_b["upperarm_" + s], _b["lowerarm_" + s], (fwd + up * 0.08 - right * side * 0.12).normalized(), a)
			_point(_b["lowerarm_" + s], _b["hand_" + s], (fwd + up * 0.04 - right * side * 0.06).normalized(), a)
		"kick":
			# lean back for balance, front kick with the right leg
			_turn(_b.spine_01, right, 0.22 * a)
			_point(_b.thigh_r, _b.calf_r, (fwd * 0.92 + up * 0.28).normalized(), a)
			_point(_b.calf_r, _b.foot_r, (fwd + up * 0.18).normalized(), a)
			# arms swing out a little
			_point(_b.upperarm_l, _b.lowerarm_l, (-up * 0.6 - right * 0.5 + fwd * 0.3).normalized(), a * 0.5)
			_point(_b.upperarm_r, _b.lowerarm_r, (-up * 0.6 + right * 0.5 - fwd * 0.2).normalized(), a * 0.5)


# Rotate a bone (in skeleton space) so the direction to its child points along `want`.
func _point(bone: int, child: int, want: Vector3, w: float) -> void:
	var sk:= get_skeleton()
	var g:= sk.get_bone_global_pose(bone)
	var cur:= sk.get_bone_global_pose(child).origin - g.origin
	if cur.length() < 0.0001:
		return
	cur = cur.normalized()
	var tgt:= cur.slerp(want, clampf(w, 0.0, 1.0))
	if cur.dot(tgt) > 0.99999:
		return
	var axis:= cur.cross(tgt)
	if axis.length() < 0.00001:
		return
	var q:= Quaternion(axis.normalized(), cur.angle_to(tgt))
	g.basis = Basis(q) * g.basis
	sk.set_bone_global_pose(bone, g)


func _turn(bone: int, axis: Vector3, angle: float) -> void:
	var sk:= get_skeleton()
	var g:= sk.get_bone_global_pose(bone)
	g.basis = Basis(axis, angle) * g.basis
	sk.set_bone_global_pose(bone, g)
