class_name Gameplay
extends Node3D












signal message(text: String, color: Color)

const SAVE_PATH:= "user://neon_bay_save.cfg"
const ROB_TIME:= 5.0
const ROB_COOLDOWN:= 180.0

var money:= 500
var health:= 100.0
var armor:= 0.0
var shop_pos:= Vector3.INF
var hospital:= Vector3.ZERO
var _hurt_t:= 0.0
var _shop_marker: Node3D
var arms_pos:= Vector3.INF
var _arms_marker: Node3D
signal shop_opened(items: Array, title: String)
const SHOP_ITEMS:= [
	{"id": "car_sport", "name": "รถสปอร์ต (ส่งถึงหน้าร้าน)", "price": 5000},
	{"id": "car_suv", "name": "รถ SUV", "price": 3000},
	{"id": "car_classic", "name": "รถคลาสสิกล้อซี่ลวด", "price": 8000},
	{"id": "armor", "name": "เสื้อเกราะ (+100 เกราะ)", "price": 600},
	{"id": "outfit", "name": "ชุดใหม่ (เปลี่ยนลุคถัดไป)", "price": 250},
	{"id": "heal", "name": "ชุดปฐมพยาบาล (เลือดเต็ม)", "price": 150},
]
var wanted:= 0
var police: Array = []
var rob_spots: Array = []
var rob_progress:= 0.0
var rob_target:= -1
var mission:= {}
var mission_markers: Array = []
var objective:= ""
var waypoint:= Vector3.INF
var timer_left:= -1.0

var _escape_t:= 0.0
var _bust_t:= 0.0
var _police_t:= 0.0
var _obj_marker: Node3D
var _gunfire_t:= 0.0
var last_hit:= Vector3.ZERO
# online PvP bookkeeping
var last_attacker:= 0
var last_attacker_w:= ""
var last_attacker_t:= 0.0
var last_shot_end:= Vector3.ZERO
var rng:= RandomNumberGenerator.new()


func _ready() -> void:
	rng.randomize()
	_load()
	for s in Game.city.rob_spots:
		rob_spots.append({"pos": s, "marker": _beam(s, Color(0.2, 1.0, 0.4), 1.2), "cooldown": 0.0})
	var p:= Game.player.global_position
	var defs:= [["delivery", Vector3(-6, 0, -30)], ["theft", Vector3(-6, 0, 40)], ["heist", Vector3(-60, 0, 0)]]
	for d in defs:
		var mp:= _nearest_walk(p + d[1])
		mission_markers.append({"pos": mp, "type": d[0], "marker": _beam(mp, Color(1.0, 0.85, 0.1), 1.6)})
	_obj_marker = _beam(Vector3.ZERO, Color(0.2, 0.8, 1.0), 2.0)
	_obj_marker.visible = false
	shop_pos = _nearest_walk(p + Vector3(-6, 0, -60))
	_shop_marker = _beam(shop_pos, Color(1.0, 0.35, 0.8), 1.4)
	arms_pos = _nearest_walk(p + Vector3(-70, 0, 12))
	_arms_marker = _beam(arms_pos, Color(1.0, 0.18, 0.12), 1.4)
	_sign(_shop_marker, "NEON BAY STORE", Color(1.0, 0.45, 0.85))
	_sign(_arms_marker, "NEON ARMS", Color(1.0, 0.3, 0.22))
	hospital = _nearest_walk(Game.city.block_center(City.N / 2, City.N / 2))



func _nearest_walk(pos: Vector3) -> Vector3:
	var best:= Vector3.ZERO
	var bd:= INF
	for w in Game.city.walk_nodes:
		var d:= w.distance_squared_to(pos)
		if d < bd:
			bd = d
			best = w
	return best


func _beam(pos: Vector3, col: Color, radius: float) -> Node3D:

	var root:= Node3D.new()
	add_child(root)
	root.global_position = pos
	var mi:= MeshInstance3D.new()
	var cm:= CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = 60.0
	cm.cap_top = false
	cm.cap_bottom = false
	mi.mesh = cm
	var m:= StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(col, 0.1)
	m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	m.distance_fade_min_distance = 2.0
	m.distance_fade_max_distance = 12.0
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position.y = 30.0
	root.add_child(mi)
	var ring:= MeshInstance3D.new()
	var tm:= TorusMesh.new()
	tm.inner_radius = radius * 0.8
	tm.outer_radius = radius
	ring.mesh = tm
	var rm:= StandardMaterial3D.new()
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm.albedo_color = col
	rm.emission_enabled = true
	rm.emission = col
	ring.material_override = rm
	ring.position.y = 0.2
	root.add_child(ring)
	return root


func _sign(at: Node3D, text: String, col: Color) -> void:

	var l:= Label3D.new()
	l.text = text
	l.font = load("res://assets/fonts/BebasNeue-Regular.ttf")
	l.font_size = 120
	l.pixel_size = 0.006
	l.outline_size = 18
	l.modulate = col.lightened(0.25)
	l.outline_modulate = Color(col.darkened(0.55), 0.9)
	l.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	l.double_sided = true
	l.position.y = 3.3
	l.visibility_range_end = 90.0
	l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	at.add_child(l)


func add_money(v: int, why: String, sound:= true) -> void:
	money = maxi(0, money + v)
	if v > 0 and sound:
		Sfx.play("cash", -8.0)
	message.emit(("+$%s  %s" % [Hud._commas(v), why]) if v >= 0 else ("-$%s  %s" % [Hud._commas(-v), why]),
		Color("#7dff9a") if v >= 0 else Color("#ff6b6b"))
	_save()


func set_wanted(v: int) -> void:
	var old:= wanted
	wanted = clampi(v, 0, 5)
	_escape_t = 0.0
	if wanted > old:
		message.emit("WANTED " + "★".repeat(wanted), Color("#ffd23f"))
		Sfx.play("wanted", -6.0)
	if wanted == 0 and old > 0:
		message.emit("หนีตำรวจสำเร็จ!", Color("#7dff9a"))
	if wanted < old:

		var pp:= Game.player.global_position
		var ch:= police.filter(func(c): return is_instance_valid(c) and c.pursuit)
		ch.sort_custom(func(a, b): return a.global_position.distance_to(pp) > b.global_position.distance_to(pp))
		for i in maxi(0, ch.size() - wanted):
			_release_police(ch[i])


func _release_police(c: Car) -> void:


	c.set_siren(false)
	c.pursuit = false
	if c.driver != null or c.wrecked:
		return
	var cur:= Vector2i(roundi(c.global_position.x / City.CELL), roundi(c.global_position.z / City.CELL))
	cur = cur.clamp(Vector2i.ZERO, Vector2i(City.N, City.N))
	var f:= -c.global_transform.basis.z
	var step:= Vector2i(int(signf(f.x)), 0) if absf(f.x) > absf(f.z) else Vector2i(0, int(signf(f.z)))
	var nxt:= cur + step
	if nxt.x < 0 or nxt.y < 0 or nxt.x > City.N or nxt.y > City.N:
		nxt = cur - step
	c.from_i = cur
	c.to_i = nxt
	c.targets = c._segment(cur, nxt)
	if (c.targets[0] - c.global_position).dot(f) < 0.0:
		c.targets.pop_front()
	c.cruise = randf_range(9.0, 13.0)
	c.ai = true


func _park(c: Car, near: Vector3) -> void:




	var bc:= Game.city.block_center(int(near.x / City.CELL), int(near.z / City.CELL))
	var off:= near - bc
	var side_x:= absf(off.x) >= absf(off.z) - 0.01
	var sx:= signf(off.x) if off.x != 0.0 else 1.0
	var sz:= signf(off.z) if off.z != 0.0 else 1.0
	var o:= Vector3(-sx, 0, 0) if side_x else Vector3(0, 0, -sz)
	var along:= Vector3(0, 0, 1) if side_x else Vector3(1, 0, 0)
	var road:= bc.x + sx * City.CELL * 0.5 if side_x else bc.z + sz * City.CELL * 0.5
	var line:= (Vector3(road, 0.1, bc.z) if side_x else Vector3(bc.x, 0.1, road)) + o * 4.6
	var d:= Vector3.UP.cross(o)
	var ds:= signf(d.dot(along))
	var lim:= City.BLOCK * 0.5 - 6.0
	var first:= clampf(off.dot(along), -lim, lim)
	var slots:= []
	for k in 6:
		if absf(first + ds * 10.0 * k) <= lim:
			slots.append(first + ds * 10.0 * k)
	for k in range(1, 6):
		if absf(first - ds * 10.0 * k) <= lim:
			slots.append(first - ds * 10.0 * k)
	var spot:= line + along * float(slots[0])
	for u in slots:
		var cand:= line + along * float(u)
		var free:= true
		for other in Game.cars:
			if other != c and is_instance_valid(other) and other.global_position.distance_to(cand) < 6.0:
				free = false
				break
		if free:
			spot = cand
			break
	c.global_position = spot
	c.rotation.y = atan2(-d.x, -d.z)



func _process(dt: float) -> void:
	var p: Player = Game.player
	last_attacker_t = maxf(0.0, last_attacker_t - dt)
	_update_robbery(dt, p)
	_update_police(dt, p)
	_update_mission(dt, p)
	for s in rob_spots:
		s.cooldown = maxf(0.0, s.cooldown - dt)
		s.marker.visible = s.cooldown <= 0.0 and mission.get("type", "") != "heist"
	for m in mission_markers:
		m.marker.visible = mission.is_empty()
	_update_health(dt, p)
	if p.vehicle == null and Input.is_action_just_pressed("interact") and p.global_position.distance_to(shop_pos) < 2.5:
		shop_opened.emit(SHOP_ITEMS, "NEON BAY\nSTORE")
	if p.vehicle == null and Input.is_action_just_pressed("interact") and near_arms():
		shop_opened.emit(Weapons.shop_items(), "NEON\nARMS")
	if p.vehicle == null and mission.is_empty() and Input.is_action_just_pressed("interact"):
		for m in mission_markers:
			if m.pos.distance_to(p.global_position) < 2.5:
				start_mission(m.type)
				break


func near_shop() -> bool:
	return Game.player.vehicle == null and Game.player.global_position.distance_to(shop_pos) < 2.5


func near_arms() -> bool:
	return Game.player.vehicle == null and Game.player.global_position.distance_to(arms_pos) < 2.5


func buy(id: String) -> void:
	var item: Dictionary = {}
	for it in SHOP_ITEMS + Weapons.shop_items():
		if it.id == id:
			item = it
	if item.is_empty():
		return
	var p: Player = Game.player
	if id.begins_with("gun_") and id.trim_prefix("gun_") in p.owned:
		message.emit("มี %s แล้ว — ซื้อกระสุนเพิ่มได้" % Weapons.DATA[id.trim_prefix("gun_")].name, Color("#ff9fd6"))
		Sfx.play("fail", -8.0)
		return
	if id.begins_with("ammo_") and not id.trim_prefix("ammo_") in p.owned:
		message.emit("ต้องซื้อ %s ก่อน" % Weapons.DATA[id.trim_prefix("ammo_")].name, Color("#ff9fd6"))
		Sfx.play("fail", -8.0)
		return
	if money < item.price:
		message.emit("เงินไม่พอ", Color("#ff6b6b"))
		Sfx.play("fail", -8.0)
		return
	Sfx.play("buy", -12.0)
	if id.begins_with("gun_"):
		p.give_weapon(id.trim_prefix("gun_"))
		add_money(-item.price, item.name)
		return
	if id.begins_with("ammo_"):
		var w:= id.trim_prefix("ammo_")
		p.ammo[w] = int(p.ammo.get(w, 0)) + int(Weapons.DATA[w].ammo)
		add_money(-item.price, item.name)
		return
	match id:
		"armor":
			armor = 100.0
		"heal":
			health = 100.0
		"outfit":
			message.emit("ชุดใหม่: " + p.next_outfit(), Color("#ff9fd6"))
		_:
			var c: Car = get_parent()._spawn_car(id, Color.from_hsv(rng.randf(), 0.7, 0.85))
			c.set_meta("owned", true)
			_park(c, shop_pos)
	add_money(-item.price, item.name)



func damage(amount: float) -> void:
	_hurt_t = 0.0
	var a:= minf(armor, amount * 0.7)
	armor -= a
	health -= amount - a
	if health <= 0.0:
		wasted()


func _update_health(dt: float, p: Player) -> void:
	_hurt_t += dt
	if _hurt_t > 6.0 and health < 100.0:
		health = minf(100.0, health + 2.0 * dt)

	_gunfire_t -= dt
	if wanted >= 3:
		for c in police:
			if is_instance_valid(c) and c.pursuit and c.global_position.distance_to(p.global_position) < 25.0:
				damage((5.0 if p.vehicle == null else 2.0) * dt * (wanted - 1))
				if _gunfire_t <= 0.0:
					_gunfire_t = rng.randf_range(0.25, 0.8)
					Sfx.play_at("gunshot", c.global_position + Vector3.UP * 1.2, -5.0, rng.randf_range(0.85, 1.05))
				break


func shoot(from: Vector3, dir: Vector3, reach:= 90.0, dmg:= 1, noise:= true, impact_sound:= true) -> bool:


	var space:= get_world_3d().direct_space_state
	var q:= PhysicsRayQueryParameters3D.create(from, from + dir * reach, 1 | 4 | 8)
	q.exclude = [Game.player.get_rid()]
	var hit:= space.intersect_ray(q)
	var shot_any:= false
	last_shot_end = hit.position if hit else from + dir * reach
	if hit:
		var col: Object = hit.collider
		if Game.net and (col is RemotePlayer or (col is Node and (col as Node).has_meta("remote_player"))):
			# another online player (on foot or in their car) - PvP doesn't raise the wanted level
			var rp: RemotePlayer = col if col is RemotePlayer else (col as Node).get_meta("remote_player")
			if is_instance_valid(rp) and rp.hp > 0.0:
				Game.net.hit_remote(rp, dir, not (col is RemotePlayer))
			if impact_sound:
				Sfx.play_at("impact", hit.position, -4.0, randf_range(0.9, 1.15))
			if noise:
				gunfire_noise(false)
			return false
		if impact_sound:
			Sfx.play_at("impact", hit.position, -4.0, randf_range(0.9, 1.15))
		if col is Npc:
			col.knock(dir * 6.0)
			shot_any = true
		elif col is Car and not col.wrecked:
			col.hp -= dmg
			if col.hp <= 0:
				col.wreck()
			if col.pursuit:
				set_wanted(maxi(wanted, 3))
			shot_any = true
	if noise:
		gunfire_noise(shot_any)
	return shot_any


func gunfire_noise(hit_someone: bool) -> void:

	for n: Npc in Game.npcs:
		if n.global_position.distance_to(Game.player.global_position) < 30.0:
			n.panic()
	if hit_someone and wanted < 2:
		set_wanted(wanted + 1)


func wasted() -> void:
	var p: Player = Game.player
	if Net.online:
		Net.send_died(last_attacker if last_attacker_t > 0.0 else 0, last_attacker_w if last_attacker_t > 0.0 else "")
	last_attacker = 0
	last_attacker_t = 0.0
	if p.vehicle:
		p.exit_vehicle()
	p.death_cam(last_hit)
	last_hit = Vector3.ZERO
	var fee:= int(money * 0.1)
	money -= fee
	health = 100.0
	armor = 0.0
	set_wanted(0)
	fail_mission("WASTED", true)
	message.emit("WASTED  -$%s ค่าโรงพยาบาล" % Hud._commas(fee), Color("#ff4040"))
	Sfx.play("wasted", -3.0)
	p.global_position = hospital + Vector3.UP * 0.5
	p.reset_physics_interpolation()
	_save()


func near_mission_marker() -> String:
	if not mission.is_empty():
		return ""
	for m in mission_markers:
		if m.pos.distance_to(Game.player.global_position) < 2.5:
			return {"delivery": "ส่งของด่วน", "theft": "ขโมยรถหรู", "heist": "ปล้นร้านใหญ่"}[m.type]
	return ""


func _update_robbery(dt: float, p: Player) -> void:
	rob_target = -1
	if p.vehicle != null:
		rob_progress = 0.0
		return
	for i in rob_spots.size():
		var s: Dictionary = rob_spots[i]
		if s.cooldown <= 0.0 and s.pos.distance_to(p.global_position) < 3.0:
			if mission.get("type", "") == "heist" and i != mission.get("spot", -1):
				continue
			rob_target = i
			break
	if rob_target >= 0 and p.aiming:
		rob_progress += dt / ROB_TIME
		if rob_progress >= 1.0:
			var s: Dictionary = rob_spots[rob_target]
			s.cooldown = ROB_COOLDOWN
			rob_progress = 0.0
			var cash:= rng.randi_range(400, 1500)
			Sfx.play_at("alarm", s.pos + Vector3.UP * 2.5, -14.0)
			if mission.get("type", "") == "heist" and rob_target == mission.get("spot", -1):
				cash += 2500
				mission.stage = "escape"
				set_wanted(maxi(wanted, 3))
			else:
				set_wanted(maxi(wanted, 2))
			add_money(cash, "ปล้นร้าน")
	else:
		rob_progress = maxf(0.0, rob_progress - dt * 0.5)


func _update_police(dt: float, p: Player) -> void:
	_police_t -= dt

	police = police.filter(func(c): return is_instance_valid(c))
	var chasing:= police.filter(func(c): return c.pursuit)
	if wanted > 0 and _police_t <= 0.0:
		_police_t = 1.5
		if chasing.size() < wanted:
			var c: Car = _spawn_police(p.global_position)
			if c:
				police.append(c)
	if wanted > 0:
		var seen:= false
		for c in chasing:
			if c.global_position.distance_to(p.global_position) < 70.0:
				seen = true
		_escape_t = 0.0 if seen else _escape_t + dt
		if _escape_t > 12.0:
			set_wanted(wanted - 1)

		var slow:= (p.vehicle == null and p.velocity.length() < 2.0) or (p.vehicle != null and absf(p.vehicle.speed) < 3.0)

		var close:= false
		for c in chasing:
			if c.global_position.distance_to(p.global_position) < (10.0 if p.vehicle == null else 7.0):
				close = true

		_bust_t = _bust_t + dt if (slow and close and wanted < 3) else 0.0
		if _bust_t > 2.5:
			busted()

	for c in police:
		if not c.pursuit and c.global_position.distance_to(p.global_position) > 220.0:
			Game.cars.erase(c)
			police.erase(c)
			c.queue_free()
			break


func _spawn_police(near: Vector3) -> Car:
	var main = get_parent()
	for tries in 30:
		var a:= Vector2i(rng.randi_range(0, City.N), rng.randi_range(0, City.N))
		var pos:= Game.city.intersection_pos(a.x, a.y)
		var d:= pos.distance_to(near)
		if d < 110.0 or d > 230.0:
			continue
		var c: Car = main._spawn_car("car_police", Color("#16181c"))
		c.global_position = pos + Vector3(City.LANE, 0.1, 0)
		c.start_pursuit()
		return c
	return null


func busted() -> void:
	_bust_t = 0.0
	var p: Player = Game.player
	p.recover()
	if p.vehicle:
		p.exit_vehicle()
	var fine:= int(money * 0.2)
	money -= fine
	set_wanted(0)
	fail_mission("ถูกจับ", true)
	message.emit("BUSTED  -$%s" % Hud._commas(fine), Color("#4fa3ff"))
	Sfx.play("busted", -3.0)
	p.global_position = _nearest_walk(p.global_position + Vector3(rng.randf_range(-80, 80), 0, rng.randf_range(-80, 80))) + Vector3.UP * 0.5
	_save()



func start_mission(t: String) -> void:
	var p:= Game.player.global_position
	mission = {"type": t}
	match t:
		"delivery":
			mission.stage = "pickup"
			mission.pickup = _nearest_walk(p + Vector3(rng.randf_range(-120, 120), 0, rng.randf_range(-120, 120)))
			mission.drop = _nearest_walk(p + Vector3(rng.randf_range(-300, 300), 0, rng.randf_range(-300, 300)))
			mission.reward = rng.randi_range(800, 1500)
			_set_obj("ไปรับพัสดุ", mission.pickup)
			timer_left = 60.0 + mission.pickup.distance_to(p) / 4.0
		"theft":
			var spot: Vector3 = _nearest_walk(p + Vector3(rng.randf_range(-350, 350), 0, rng.randf_range(-350, 350)))
			var c: Car = get_parent()._spawn_car("car_classic", Color("#8fc98a"))
			_park(c, spot)
			mission.car = c
			mission.stage = "steal"
			mission.garage = _nearest_walk(p + Vector3(rng.randf_range(-250, 250), 0, rng.randf_range(-250, 250)))
			mission.reward = 2500
			_set_obj("ขโมยรถคลาสสิกสีเขียว", c.global_position)
			timer_left = -1.0
		"heist":
			var best:= -1
			var bd:= INF
			for i in rob_spots.size():
				var d: float = rob_spots[i].pos.distance_to(p)
				if d > 120.0 and d < bd:
					bd = d
					best = i
			if best < 0:
				best = 0
			mission.spot = best
			mission.stage = "rob"
			mission.reward = 3000
			rob_spots[best].cooldown = 0.0
			_set_obj("ไปปล้นร้านเป้าหมาย (เล็งปืนค้างไว้)", rob_spots[best].pos)
			timer_left = -1.0
	message.emit("ภารกิจเริ่ม", Color("#ffd23f"))
	Sfx.play("buy", -12.0, 0.9)


func _set_obj(text: String, pos: Vector3) -> void:
	objective = text
	waypoint = pos
	_obj_marker.visible = pos != Vector3.INF
	if pos != Vector3.INF:
		_obj_marker.global_position = pos


func _update_mission(dt: float, p: Player) -> void:
	if mission.is_empty():
		return
	if timer_left > 0.0:
		timer_left -= dt
		if timer_left <= 0.0:
			fail_mission("หมดเวลา")
			return
	var pos:= p.global_position
	match mission.type:
		"delivery":
			if mission.stage == "pickup" and pos.distance_to(mission.pickup) < 4.0:
				mission.stage = "drop"
				_set_obj("ส่งพัสดุให้ถึงก่อนหมดเวลา", mission.drop)
				timer_left = 30.0 + mission.drop.distance_to(pos) / 6.0
				message.emit("รับพัสดุแล้ว!", Color("#ffd23f"))
				Sfx.play("buy", -12.0, 1.1)
			elif mission.stage == "drop" and pos.distance_to(mission.drop) < 5.0:
				complete_mission()
		"theft":
			var c = mission.car
			if not is_instance_valid(c) or c.wrecked:
				fail_mission("รถพัง" if is_instance_valid(c) else "รถหาย")
				return
			if mission.stage == "steal":
				_obj_marker.global_position = c.global_position
				if p.vehicle == c:
					mission.stage = "deliver"
					set_wanted(maxi(wanted, 1))
					_set_obj("สัญญาณกันขโมยดัง! พารถไปส่งที่อู่", mission.garage)
			elif mission.stage == "deliver":
				if p.vehicle != c:
					_set_obj("กลับไปขึ้นรถ", c.global_position)
					mission.stage = "steal"
				elif c.global_position.distance_to(mission.garage) < 7.0:
					if wanted > 0:
						objective = "สลัดตำรวจก่อนเข้าอู่!"
					else:
						p.exit_vehicle()
						Game.cars.erase(c)
						c.queue_free()
						complete_mission()
				else:
					objective = "สัญญาณกันขโมยดัง! พารถไปส่งที่อู่"
		"heist":
			if mission.stage == "escape":
				_set_obj("สลัดตำรวจให้หลุด (ดาวเป็น 0)", Vector3.INF)
				if wanted == 0:
					complete_mission()


func complete_mission() -> void:
	var r: int = mission.get("reward", 0)
	mission = {}
	timer_left = -1.0
	_set_obj("", Vector3.INF)
	add_money(r, "ภารกิจสำเร็จ!", false)
	message.emit("MISSION PASSED", Color("#ffd23f"))
	Sfx.play("mission_passed", -3.0)


func fail_mission(why: String, quiet:= false) -> void:
	if mission.is_empty():
		return
	if not quiet:
		Sfx.play("fail", -4.0)

	if mission.has("car") and is_instance_valid(mission.car) and Game.player.vehicle != mission.car and not mission.car.wrecked:

		Game.cars.erase(mission.car)
		mission.car.queue_free()
	mission = {}
	timer_left = -1.0
	_set_obj("", Vector3.INF)
	message.emit("ภารกิจล้มเหลว: " + why, Color("#ff6b6b"))



func _save() -> void:
	var cf:= ConfigFile.new()
	cf.set_value("player", "money", money)
	if Game.player:
		cf.set_value("player", "outfits", Game.player.outfits)
		cf.set_value("player", "weapons", Game.player.owned)
		cf.set_value("player", "ammo", Game.player.ammo)
		cf.set_value("player", "weapon", Game.player.weapon)
	cf.save(SAVE_PATH)


func _load() -> void:
	var cf:= ConfigFile.new()
	if cf.load(SAVE_PATH) == OK:
		var m = cf.get_value("player", "money", 500)
		money = maxi(0, int(m)) if (m is int or m is float) else 500
		var o = cf.get_value("player", "outfits", [0, 0])
		var p: Player = Game.player
		if p and o is Array and o.size() == p.outfits.size() and o.all(func(v): return v is int or v is float):

			for i in o.size():
				p.outfits[i] = posmod(int(o[i]), maxi(1, CharUtil.outfit_count(Player.HEROES[i])))
			CharUtil.apply_outfit(p.model, Player.HEROES[p.hero], p.outfits[p.hero])

		var ws = cf.get_value("player", "weapons", ["pistol"])
		var am = cf.get_value("player", "ammo", {})
		if p:
			p.owned = ["pistol"]
			if ws is Array:
				for w in ws:
					if w is String and Weapons.DATA.has(w) and not w in p.owned:
						p.owned.append(w)
			if am is Dictionary:
				for w in am:
					if w is String and Weapons.DATA.has(w) and (am[w] is int or am[w] is float):
						p.ammo[w] = maxi(0, int(am[w]))
			var cur = cf.get_value("player", "weapon", "pistol")
			p.select_weapon(cur if cur is String and Weapons.DATA.has(cur) else "pistol")
