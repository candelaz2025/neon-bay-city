class_name GunHold
extends SkeletonModifier3D
















const NEEDED:= ["spine_01", "spine_02", "spine_03", "neck_01", "head", "clavicle_l",
	"upperarm_l", "lowerarm_l", "hand_l", "upperarm_r", "lowerarm_r", "hand_r",
	"index_01_l", "middle_01_l", "ring_01_l", "pinky_01_l", "thumb_01_l",
	"index_01_r", "middle_01_r", "ring_01_r", "pinky_01_r", "thumb_01_r"]
const FINGERS:= ["thumb", "index", "middle", "ring", "pinky"]



const HAND_R:= {"wrist": Vector3(0.03, -0.028, 0.098), "fingers": Vector3(-0.1, -0.3, -0.95), "palm": Vector3(-1, 0, 0)}
const HAND_L_PISTOL:= {"wrist": Vector3(-0.036, -0.075, 0.082), "fingers": Vector3(0.18, -0.45, -0.87), "palm": Vector3(1, 0.1, 0)}

const HAND_L_LONG:= {"fingers": Vector3(0.78, 0.12, -0.6), "palm": Vector3(0, 1, 0)}


const CURL_TRIGGER:= {"thumb": [0.25, 0.3, 0.25], "index": [0.3, 0.6, 0.35], "middle": [1.2, 1.3, 0.7],
	"ring": [1.25, 1.3, 0.7], "pinky": [1.3, 1.25, 0.7]}
const CURL_SUPPORT:= {"thumb": [0.35, 0.35, 0.2], "index": [0.75, 0.85, 0.45], "middle": [0.8, 0.9, 0.5],
	"ring": [0.85, 0.9, 0.5], "pinky": [0.9, 0.9, 0.5]}
const CURL_WRAP:= {"thumb": [0.1, 0.1, 0.1], "index": [1.0, 1.1, 0.6], "middle": [1.1, 1.2, 0.6],
	"ring": [1.15, 1.2, 0.6], "pinky": [1.2, 1.2, 0.6]}

const BLADE:= 0.42
const LOW_DOWN:= 0.7
const LOW_ACROSS:= 0.4

var weapon:= "pistol"
var aim:= 0.0
var aim_point:= Vector3.ZERO
var kick:= 0.0
var ok:= false
var err_r:= 0.0
var err_l:= 0.0

var _i:= {}
var _up:= Vector3.UP
var _chest: Array[Vector3] = []
var _face:= Vector3.BACK
var _hand:= {}
var _axis:= {}
var _r0:= {}


func setup() -> bool:
	var sk:= get_skeleton()
	ok = false
	if sk == null:
		return false
	for n in NEEDED:
		var k:= sk.find_bone(n)
		if k < 0:
			return false
		_i[n] = k
	for s in ["l", "r"]:
		for f in FINGERS:
			for j in [1, 2, 3]:
				var n:= "%s_%02d_%s" % [f, j, s]
				_i[n] = sk.find_bone(n)
	var up:= (_rest("head").origin - _rest("spine_01").origin).normalized()
	var right:= _rest("upperarm_r").origin - _rest("upperarm_l").origin
	right = (right - up * right.dot(up)).normalized()
	var fwd:= up.cross(right).normalized()
	_up = up
	var s3i:= _rest("spine_03").basis.inverse()
	_chest = [s3i * right, s3i * up, s3i * fwd]
	_face = _rest("head").basis.inverse() * fwd
	for s in ["l", "r"]:
		var h:= _rest("hand_" + s)
		var lo:= _rest("lowerarm_" + s)
		var upa:= _rest("upperarm_" + s)
		var f:= (_rest("middle_01_" + s).origin - h.origin).normalized()
		var n:= Vector3.ZERO
		for fg in ["index", "middle", "ring", "pinky"]:
			n += _rest(fg + "_01_" + s).basis.z
		n = (n - f * n.dot(f)).normalized()
		_hand[s] = [h.basis.inverse() * f, h.basis.inverse() * n]
		var d_up:= (lo.origin - upa.origin).normalized()
		var d_lo:= (h.origin - lo.origin).normalized()
		var hinge:= d_up.cross(d_lo)
		if hinge.length() < 0.05:
			hinge = upa.basis.x
		hinge = hinge.normalized()
		_axis["upperarm_" + s] = [upa.basis.inverse() * d_up, upa.basis.inverse() * hinge]
		_axis["lowerarm_" + s] = [lo.basis.inverse() * d_lo, lo.basis.inverse() * hinge]
		_r0[s] = lo.basis.inverse() * h.basis
	ok = true
	return true


func gun_in_hand(w: String) -> Transform3D:

	return _hand_in_gun(HAND_R, "r").affine_inverse()


func _process_modification() -> void:
	if not ok:
		return
	var sk:= get_skeleton()
	var hold: Dictionary = Weapons.DATA[weapon].hold
	var long: bool = hold.type == "long"
	var ap:= sk.global_transform.affine_inverse() * aim_point



	if long:
		var bq:= Quaternion(_up, -BLADE / 3.0)
		for n in ["spine_01", "spine_02", "spine_03"]:
			_turn(sk, _i[n], bq)
		_turn(sk, _i.neck_01, Quaternion(_up, BLADE * 0.5))
		_turn(sk, _i.head, Quaternion(_up, BLADE * 0.5))
		var cu:= (sk.get_bone_global_pose(_i.spine_03).basis * _chest[1]).normalized()
		_turn(sk, _i.clavicle_l, Quaternion(cu, -0.26))
	if aim > 0.001:
		var s3:= sk.get_bone_global_pose(_i.spine_03)
		var fwd_now:= (s3.basis * _chest[2]).normalized()

		var want:= _scale_pitch(ap - (s3.origin + _up * 0.2), 0.6, 0.45)
		if long:
			want = Quaternion(_up, -BLADE) * want
		var step:= Quaternion.IDENTITY.slerp(_arc(fwd_now, want), aim / 3.0)
		for n in ["spine_01", "spine_02", "spine_03"]:
			_turn(sk, _i[n], step)
		var hp:= sk.get_bone_global_pose(_i.head)
		var face:= (hp.basis * _face).normalized()
		var qh:= _arc(face, _clamp_pitch(ap - (hp.origin + _up * 0.08), 0.8))
		_turn(sk, _i.neck_01, Quaternion.IDENTITY.slerp(qh, aim * 0.35))
		_turn(sk, _i.head, Quaternion.IDENTITY.slerp(qh, aim * 0.5))
		if long:
			hp = sk.get_bone_global_pose(_i.head)
			var f:= (hp.basis * _face).normalized()
			var r:= f.cross(_up).normalized()
			_turn(sk, _i.head, Quaternion(f, 0.16 * aim) * Quaternion(r, -0.14 * aim))


	var s3:= sk.get_bone_global_pose(_i.spine_03)
	var c_r:= (s3.basis * _chest[0]).normalized()
	var c_u:= (s3.basis * _chest[1]).normalized()
	var c_f:= (s3.basis * _chest[2]).normalized()
	var sh_r:= sk.get_bone_global_pose(_i.upperarm_r).origin
	var sh_l:= sk.get_bone_global_pose(_i.upperarm_l).origin
	var mid:= (sh_r + sh_l) * 0.5
	var g_aim: Transform3D
	var g_low: Transform3D
	var h_r:= _hand_in_gun(HAND_R, "r")
	if long:
		var pocket:= sh_r.lerp(mid, 0.35) + c_f * 0.05 - c_u * 0.025
		var d:= (ap - pocket).normalized()
		var b:= Basis.looking_at(d, _up)
		g_aim = Transform3D(b, pocket + d * float(hold.push) - b * (hold.butt as Vector3))

		var flat:= (c_f - _up * c_f.dot(_up)).normalized()
		var dl:= Quaternion(_up, LOW_ACROSS) * (flat * cos(LOW_DOWN) - _up * sin(LOW_DOWN))
		var bl:= Basis.looking_at(dl.normalized(), _up)
		g_low = Transform3D(bl, pocket - bl * (hold.butt as Vector3))
	else:
		var base:= mid + c_u * 0.05
		var d:= (ap - base).normalized()
		var b:= Basis.looking_at(d, _up)
		var reach:= _arm_len(sk, "r") * 0.9
		var k:= 0.35
		for it in 6:
			k -= ((base + d * k + b * h_r.origin) - sh_r).length() - reach
		g_aim = Transform3D(b, base + d * clampf(k, 0.15, 0.7))
		var dl:= (c_f * cos(LOW_DOWN) - _up * sin(LOW_DOWN)).normalized()
		g_low = Transform3D(Basis.looking_at(dl, _up), mid - c_u * 0.26 + c_f * 0.3)
	var g:= g_low.interpolate_with(g_aim, aim)
	if kick > 0.001:
		g = g * Transform3D(Basis(Vector3.RIGHT, float(hold.kick_rot) * kick), Vector3(0, 0, float(hold.kick_pos) * kick))


	var pole_r:= (c_r * 0.9 - c_u * 0.7 - c_f * 0.2) if long else (c_r * 0.45 - c_u - c_f * 0.1)
	pole_r = pole_r.lerp(c_r * 0.3 - c_u - c_f * 0.2, 1.0 - aim)
	err_r = _arm(sk, "r", g * h_r, pole_r)

	var g_act:= sk.get_bone_global_pose(_i.hand_r) * h_r.affine_inverse()


	var h_l: Transform3D
	if long:
		h_l = _support(g_act, hold, sh_l, _arm_len(sk, "l") * 0.97)
	else:
		h_l = _hand_in_gun(HAND_L_PISTOL, "l")
	var pole_l:= (-c_r * 0.35 - c_u - c_f * 0.15) if long else (-c_r * 0.5 - c_u - c_f * 0.1)
	err_l = _arm(sk, "l", g_act * h_l, pole_l)


	_curl(sk, "r", CURL_TRIGGER)
	_curl(sk, "l", CURL_SUPPORT if long else CURL_WRAP)



func _rest(n: String) -> Transform3D:
	return get_skeleton().get_bone_global_rest(_i[n])


func _arm_len(sk: Skeleton3D, s: String) -> float:
	var a:= sk.get_bone_global_pose(_i["upperarm_" + s]).origin
	var b:= sk.get_bone_global_pose(_i["lowerarm_" + s]).origin
	var c:= sk.get_bone_global_pose(_i["hand_" + s]).origin
	return a.distance_to(b) + b.distance_to(c)


func _hand_in_gun(spec: Dictionary, s: String) -> Transform3D:

	var f: Vector3 = (spec.fingers as Vector3).normalized()
	return Transform3D(_frame(_hand[s][0], _hand[s][1], f, spec.palm), spec.get("wrist", Vector3.ZERO))


func _support(g: Transform3D, hold: Dictionary, shoulder: Vector3, reach: float) -> Transform3D:


	var t:= _hand_in_gun(HAND_L_LONG, "l")
	var f:= t.basis * (_hand.l[0] as Vector3)
	var fore: Vector2 = hold.fore
	var palm_y: float = hold.fore_y - 0.016
	for k in 12:
		var z:= lerpf(fore.x, fore.y, k / 8.0) if k <= 8 else fore.y + 0.02 * (k - 8)

		t.origin = Vector3(0, palm_y, z) - f * 0.05
		if (g * t.origin).distance_to(shoulder) <= reach:
			break
	return t


func _arm(sk: Skeleton3D, s: String, target: Transform3D, pole: Vector3) -> float:



	var iu: int = _i["upperarm_" + s]
	var il: int = _i["lowerarm_" + s]
	var ih: int = _i["hand_" + s]
	var pu:= sk.get_bone_global_pose(iu)
	var pl:= sk.get_bone_global_pose(il)
	var ph:= sk.get_bone_global_pose(ih)
	var l1:= pu.origin.distance_to(pl.origin)
	var l2:= pl.origin.distance_to(ph.origin)
	var to:= target.origin - pu.origin
	var dist:= clampf(to.length(), absf(l1 - l2) + 0.001, (l1 + l2) * 0.999)
	var dir:= to.normalized()
	var p:= pole - dir * pole.dot(dir)
	if p.length_squared() < 1.0e-06:
		p = _up.cross(dir)
	p = p.normalized()
	var a:= (l1 * l1 - l2 * l2 + dist * dist) / (2.0 * dist)
	var h:= sqrt(maxf(l1 * l1 - a * a, 0.0))
	var elbow:= pu.origin + dir * a + p * h
	var wrist:= pu.origin + dir * dist
	var hinge:= p.cross(dir).normalized()
	var yu:= (elbow - pu.origin).normalized()
	var yl:= (wrist - elbow).normalized()
	var au: Array = _axis["upperarm_" + s]
	var al: Array = _axis["lowerarm_" + s]
	pu.basis = _frame(au[0], au[1], yu, hinge)
	sk.set_bone_global_pose(iu, pu)
	var bl:= _frame(al[0], al[1], yl, hinge)

	var n_rest:= (bl * (_r0[s] as Basis)) * (_hand[s][1] as Vector3)
	var n_want:= target.basis * (_hand[s][1] as Vector3)
	bl = Basis(yl, _angle_about(n_rest, n_want, yl) * 0.5) * bl
	pl = sk.get_bone_global_pose(il)
	pl.basis = bl
	sk.set_bone_global_pose(il, pl)
	ph = sk.get_bone_global_pose(ih)
	ph.basis = target.basis
	sk.set_bone_global_pose(ih, ph)
	return ph.origin.distance_to(target.origin)


func _curl(sk: Skeleton3D, s: String, curl: Dictionary) -> void:

	var hb:= sk.get_bone_global_pose(_i["hand_" + s]).basis
	var n:= (hb * (_hand[s][1] as Vector3)).normalized()
	var mid_dir:= sk.get_bone_global_pose(_i["middle_01_" + s]).basis.y.normalized()
	for f in ["index", "ring", "pinky"]:
		var b: int = _i[f + "_01_" + s]
		var t:= sk.get_bone_global_pose(b)
		t.basis = Basis(n, _angle_about(t.basis.y, mid_dir, n) * 0.6) * t.basis
		sk.set_bone_global_pose(b, t)
	for f in FINGERS:
		var angs: Array = curl[f]
		for j in 3:
			var b: int = _i.get("%s_%02d_%s" % [f, j + 1, s], -1)
			if b < 0:
				continue
			var t:= sk.get_bone_global_pose(b)
			t.basis = Basis(t.basis.x.normalized(), float(angs[j])) * t.basis
			sk.set_bone_global_pose(b, t)


func _turn(sk: Skeleton3D, b: int, q: Quaternion) -> void:
	var t:= sk.get_bone_global_pose(b)
	t.basis = Basis(q) * t.basis
	sk.set_bone_global_pose(b, t)


func _scale_pitch(v: Vector3, k: float, lim: float) -> Vector3:
	var flat:= v - _up * v.dot(_up)
	if flat.length() < 0.0001:
		return v.normalized()
	var pitch:= clampf(atan2(v.dot(_up), flat.length()) * k, -lim, lim)
	return flat.normalized() * cos(pitch) + _up * sin(pitch)


func _clamp_pitch(v: Vector3, lim: float) -> Vector3:
	var flat:= v - _up * v.dot(_up)
	if flat.length() < 0.0001:
		return v.normalized()
	var pitch:= clampf(atan2(v.dot(_up), flat.length()), -lim, lim)
	return flat.normalized() * cos(pitch) + _up * sin(pitch)


static func _arc(a: Vector3, b: Vector3) -> Quaternion:
	a = a.normalized()
	b = b.normalized()
	if a.dot(b) > 0.99999:
		return Quaternion.IDENTITY
	if a.dot(b) < -0.9999:
		return Quaternion(Vector3.UP, PI)
	return Quaternion(a, b)


static func _frame(la: Vector3, lb: Vector3, wa: Vector3, wb: Vector3) -> Basis:

	la = la.normalized()
	lb = (lb - la * lb.dot(la)).normalized()
	wa = wa.normalized()
	wb = (wb - wa * wb.dot(wa)).normalized()
	var l:= Basis(la, lb, la.cross(lb))
	var w:= Basis(wa, wb, wa.cross(wb))
	return w * l.transposed()


static func _angle_about(a: Vector3, b: Vector3, axis: Vector3) -> float:
	var ap:= a - axis * a.dot(axis)
	var bp:= b - axis * b.dot(axis)
	return atan2(axis.dot(ap.cross(bp)), ap.dot(bp))
