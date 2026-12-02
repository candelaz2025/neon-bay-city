class_name NetSync
extends Node3D
# Bridges the local game and Net: publishes our state, mirrors other players, applies PvP damage.

const PVP_DMG:= {"pistol": 24.0, "smg": 10.0, "shotgun": 12.0, "rifle": 18.0}

var remotes:= {}           # id -> RemotePlayer
var _send_t:= 0.0
var _ram_cd:= {}           # id -> seconds until we can ram-hit them again


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	Net.welcomed.connect(_on_welcomed)
	Net.player_joined.connect(_on_joined)
	Net.player_left.connect(_on_left)
	Net.player_profile.connect(_on_profile)
	Net.state_received.connect(_on_state)
	Net.fx_received.connect(_on_fx)
	Net.damaged.connect(_on_damaged)
	Net.disconnected.connect(func(_r): _clear())


func _clear() -> void:
	for id in remotes:
		remotes[id].queue_free()
	remotes.clear()


func _on_welcomed(_id: int, players: Array) -> void:
	_clear()
	# spread players out along the sidewalk so friends don't spawn inside each other
	var p: Player = Game.player
	var sp: Vector3 = get_parent().get("_spawn_point")
	if p and p.vehicle == null and sp != Vector3.ZERO and p.global_position.distance_to(sp) < 12.0:
		var side:= -1.0 if randf() < 0.5 else 1.0
		p.global_position = sp + Vector3(0, 0, side * randf_range(4.0, 14.0))
		p.reset_physics_interpolation()
	for info in players:
		_on_joined(info)


func _on_joined(info: Dictionary) -> void:
	var id:= int(info.get("id", 0))
	if id == Net.my_id or remotes.has(id):
		return
	var r:= RemotePlayer.new()
	r.name = "Remote_%d" % id
	add_child(r)
	r.setup(info)
	r.global_position = Vector3(0, -50, 0)
	remotes[id] = r


func _on_left(id: int) -> void:
	if remotes.has(id):
		remotes[id].queue_free()
		remotes.erase(id)


func _on_profile(info: Dictionary) -> void:
	var r: RemotePlayer = remotes.get(int(info.get("id", 0)))
	if r:
		r.set_display_name(str(info.get("name", r.display_name)))


func _on_state(id: int, s: Dictionary) -> void:
	if not remotes.has(id):
		_on_joined({"id": id, "name": Net.player_name(id), "hero": s.get("hero", 0), "outfit": s.get("of", 0)})
	remotes[id].push_state(s)


func _on_fx(id: int, m: Dictionary) -> void:
	var r: RemotePlayer = remotes.get(id)
	if r == null:
		return
	match str(m.get("k", "")):
		"shot":
			r.show_shot(Net.a3v(m.get("f")), Net.a3v(m.get("to")), str(m.get("w", "pistol")))
		"melee":
			r.play_melee(str(m.get("m", "punch_r")))


func _on_damaged(by: int, dmg: float, dir: Vector3, weapon: String) -> void:
	var gp: Gameplay = Game.gameplay
	var p: Player = Game.player
	if gp == null or p == null or gp.health <= 0.0 or p._death_t > 0.0:
		return
	gp.last_attacker = by
	gp.last_attacker_w = weapon
	gp.last_attacker_t = 8.0
	gp.last_hit = dir.normalized() * (9.0 if weapon in ["car", "kick"] else 4.0) + Vector3.UP * 2.0
	if weapon in ["car", "kick"] and p.vehicle == null and gp.health - dmg > 0.0:
		p.knock_down(gp.last_hit)
	gp.damage(dmg)
	Sfx.play("impact", -6.0, 0.8)


# Called by Gameplay.shoot() when a ray hits another player (or the car they drive).
func hit_remote(r: RemotePlayer, dir: Vector3, in_car: bool) -> void:
	var w: String = Game.player.weapon
	var dmg: float = PVP_DMG.get(w, 10.0) * (0.5 if in_car else 1.0)
	Net.send_hit(r.peer_id, dmg, dir, w)


func local_melee(move: String) -> void:
	if Net.online:
		Net.send({"t": "fx", "k": "melee", "m": move})


# Our punch/kick connected with another player (server checks distance).
func melee_hit(r: RemotePlayer, m: String, fwd: Vector3) -> void:
	Net.send_hit(r.peer_id, float(Weapons.MELEE[m].pvp), fwd, "fist" if m == "punch" else "kick")


func local_shot(from: Vector3, to: Vector3, weapon: String) -> void:
	if Net.online:
		Net.send({"t": "fx", "k": "shot", "f": Net.v3a(from), "to": Net.v3a(to), "w": weapon})


func _physics_process(dt: float) -> void:
	if not Net.online:
		return
	_send_t -= dt
	if _send_t <= 0.0:
		_send_t += 1.0 / Net.SEND_HZ
		if _send_t < 0.0:
			_send_t = 0.0
		_send_state()
	_check_ramming(dt)


func _send_state() -> void:
	var p: Player = Game.player
	var gp: Gameplay = Game.gameplay
	if p == null or p.model == null:
		return
	var s:= {
		"ts": Time.get_ticks_msec(),
		"r": snappedf(p.model.rotation.y, 0.001),
		"hero": p.hero,
		"of": p.outfits[p.hero],
		"hp": roundf(gp.health) if gp else 100.0,
		"w": Weapons.ORDER.find(p.weapon),
	}
	if p.vehicle and is_instance_valid(p.vehicle):
		var c: Car = p.vehicle
		s["m"] = 1
		s["p"] = Net.v3a(c.global_position)
		s["cr"] = snappedf(c.rotation.y, 0.001)
		var paint = c._mat.get_shader_parameter("paint") if c._mat else Color.WHITE
		s["cv"] = [c.kind, (paint as Color).to_html(false), snappedf(c.steer, 0.01), snappedf(c.speed, 0.1)]
	else:
		s["m"] = 0
		s["p"] = Net.v3a(p.global_position)
		if p.anim:
			s["a"] = p.anim.current_animation if p.anim.current_animation != "" else "Idle"
			s["as"] = snappedf(p.anim.speed_scale, 0.01)
		var out: bool = p._hold != null and p._hold.influence > 0.3
		s["o"] = 1 if out else 0
		s["aim"] = 1 if p.aiming else 0
		if out:
			s["ap"] = Net.v3a(p._aim_point())
	Net.send_state(s)


# Driving into a player who is on foot hurts them (server double-checks distance).
func _check_ramming(dt: float) -> void:
	for id in _ram_cd.keys():
		_ram_cd[id] -= dt
		if _ram_cd[id] <= 0.0:
			_ram_cd.erase(id)
	var p: Player = Game.player
	if p == null or p.vehicle == null:
		return
	var c: Car = p.vehicle
	if absf(c.speed) < 7.0:
		return
	var fwd:= -c.global_transform.basis.z
	var right:= c.global_transform.basis.x
	for id in remotes:
		var r: RemotePlayer = remotes[id]
		if r._in_car or r.hp <= 0.0 or _ram_cd.has(id):
			continue
		var rel:= r.global_position - c.global_position
		if absf(rel.dot(fwd)) < c.half.z + 0.5 and absf(rel.dot(right)) < c.half.x + 0.4 and absf(rel.y) < 2.0:
			_ram_cd[id] = 1.5
			Net.send_hit(id, clampf(absf(c.speed) * 2.2, 15.0, 70.0), fwd * signf(c.speed), "car")
			Sfx.play_at("door", r.global_position + Vector3.UP, -4.0, 0.6)
			c.speed *= 0.7
