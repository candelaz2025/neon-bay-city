class_name City
extends Node3D




const BLOCK:= 56.0
const ROAD:= 14.0
const CELL:= BLOCK + ROAD
const N:= 8
const CURB_H:= 0.15
const SIDE_INSET:= 2.2
const LANE:= 3.5
const BEACH_X:= N * CELL + ROAD * 0.5

const WALL_COLORS:= ["#f7a8b8", "#9ee6d6", "#ffe3a3", "#c7b8f5", "#a8d8ff", "#ffc9a3",
	"#f4f1ea", "#d9f2c4", "#ffd1dc", "#b5ead7"]
const ACCENT_COLORS:= ["#ff6f91", "#2bb3c0", "#ffb347", "#8e7cc3", "#4fc3f7", "#ffffff", "#f06292"]
const NEON_COLORS:= ["#ff2fb3", "#22f0ff", "#b44dff", "#ff9a2f", "#3dff8a", "#ff4060"]
const CORNERS:= [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]

var rng:= RandomNumberGenerator.new()
var walk_nodes: Array[Vector3] = []
var walk_links: Array = []
var lamp_positions: Array[Vector3] = []
var rob_spots: Array[Vector3] = []

var _scenes:= {}
var _aabbs:= {}
var _tint_cache:= {}
var _glow_mats:= {}



func scene(model: String) -> PackedScene:
	if not _scenes.has(model):
		var ps: PackedScene = load("res://assets/models/%s.scn" % model)
		var tmp:= ps.instantiate()
		MatLib.upgrade(tmp)
		tmp.free()
		_scenes[model] = ps
	return _scenes[model]


static func ground_mat(name: String, meters: float) -> StandardMaterial3D:

	var m: StandardMaterial3D = MatLib.get_mat(name).duplicate()
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	var s:= 1.0 / meters
	m.uv1_scale = Vector3(s, s, s)
	return m



const PROP_LOD:= {
	"street_lamp": [160.0, true], "traffic_light": [140.0, true], "palm_a": [260.0, true],
	"palm_b": [300.0, true], "palm_c": [220.0, true], "bench": [55.0, false],
	"trash_bin": [45.0, false], "hydrant": [40.0, false], "bus_stop": [90.0, false],
	"hedge_a": [80.0, false], "hedge_b": [80.0, false], "umbrella_a": [130.0, false],
	"umbrella_b": [130.0, false], "lifeguard_tower": [300.0, true],
}


func spawn(model: String, parent: Node3D, pos: Vector3, yaw:= 0.0) -> Node3D:
	var n: Node3D = scene(model).instantiate()
	parent.add_child(n)
	n.position = pos
	n.rotation.y = yaw
	if PROP_LOD.has(model):
		apply_lod(n, PROP_LOD[model][0] * Game.detail, PROP_LOD[model][1])
	return n


static func apply_lod(root: Node, dist: float, shadows: bool) -> void:
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		mi.visibility_range_end = dist
		if not shadows:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func mesh_aabb(root: Node3D) -> AABB:
	var out:= AABB()
	var first:= true
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var xf: Transform3D = root.global_transform.affine_inverse() * mi.global_transform
		var b: AABB = xf * mi.get_aabb()
		out = b if first else out.merge(b)
		first = false
	return out


func model_aabb(model: String) -> AABB:
	if not _aabbs.has(model):
		var n: Node3D = scene(model).instantiate()
		add_child(n)
		_aabbs[model] = mesh_aabb(n)
		n.free()
	return _aabbs[model]


func intersection_pos(i: int, j: int) -> Vector3:
	return Vector3(i * CELL, 0, j * CELL)


func block_center(bi: int, bj: int) -> Vector3:
	return Vector3((bi + 0.5) * CELL, 0, (bj + 0.5) * CELL)


func yaw_facing(dir: Vector3) -> float:

	return atan2(-dir.x, -dir.z)


func add_box_collider(parent: Node3D, aabb: AABB, layer:= 1) -> StaticBody3D:
	var body:= StaticBody3D.new()
	body.collision_layer = layer
	body.collision_mask = 0
	var cs:= CollisionShape3D.new()
	var bs:= BoxShape3D.new()
	bs.size = aabb.size
	cs.shape = bs
	cs.position = aabb.get_center()
	body.add_child(cs)
	parent.add_child(body)
	return body


func add_pole_collider(parent: Node3D, pos: Vector3, radius:= 0.25, height:= 3.0) -> void:
	var body:= StaticBody3D.new()
	var cs:= CollisionShape3D.new()
	var shp:= CylinderShape3D.new()
	shp.radius = radius
	shp.height = height
	cs.shape = shp
	cs.position = pos + Vector3(0, height * 0.5, 0)
	body.add_child(cs)
	parent.add_child(body)


func tint(root: Node, colors: Dictionary) -> void:

	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = mi.mesh
		for s in mesh.get_surface_count():
			var m:= mesh.surface_get_material(s) as StandardMaterial3D
			if m == null or not colors.has(m.resource_name):
				continue
			var c: Color = colors[m.resource_name]
			var key:= "%d_%s" % [m.get_instance_id(), c.to_html()]
			if not _tint_cache.has(key):
				var d: StandardMaterial3D = m.duplicate()
				d.albedo_color = c
				if m.resource_name == "Neon":
					d.emission = c
				_tint_cache[key] = d
			mi.set_surface_override_material(s, _tint_cache[key])



func generate(seed_value:= 2026) -> void:
	rng.seed = seed_value
	_make_ground()
	_make_roads()
	_batch_roads()
	for bi in N:
		for bj in N:
			_make_block(bi, bj)
	_build_walk_graph()
	_make_beach()
	_make_bounds()
	register_glow(self)


func _make_ground() -> void:
	var mi:= MeshInstance3D.new()
	var pm:= PlaneMesh.new()
	pm.size = Vector2(BEACH_X + 1200.0, 2400)
	mi.mesh = pm
	mi.material_override = ground_mat("Grass", 5.0)
	mi.position = Vector3((BEACH_X - 1200.0) * 0.5, -0.03, N * CELL * 0.5)
	add_child(mi)
	var body:= StaticBody3D.new()
	var cs:= CollisionShape3D.new()
	var bs:= BoxShape3D.new()
	bs.size = Vector3(BEACH_X + 70.0 + 1500.0, 1, 3000)
	cs.shape = bs
	cs.position = Vector3((BEACH_X + 70.0 - 1500.0) * 0.5, -0.5, N * CELL * 0.5)
	body.add_child(cs)
	add_child(body)


func _make_roads() -> void:
	var roads:= Node3D.new()
	roads.name = "Roads"
	add_child(roads)
	for i in N + 1:
		for j in N + 1:
			spawn("road_cross", roads, intersection_pos(i, j))
			if j < N:
				spawn("road_straight", roads, Vector3(i * CELL, 0, (j + 0.5) * CELL))
			if i < N:
				spawn("road_straight", roads, Vector3((i + 0.5) * CELL, 0, j * CELL), PI * 0.5)


func _add_curb_ramp(parent: Node3D) -> void:

	var body:= StaticBody3D.new()
	var cs:= CollisionShape3D.new()
	var shp:= ConvexPolygonShape3D.new()
	var h:= BLOCK * 0.5
	var o:= h + 0.35
	shp.points = PackedVector3Array([
		Vector3(-h, CURB_H, -h), Vector3(h, CURB_H, -h), Vector3(h, CURB_H, h), Vector3(-h, CURB_H, h),
		Vector3(-o, -0.02, -o), Vector3(o, -0.02, -o), Vector3(o, -0.02, o), Vector3(-o, -0.02, o)])
	cs.shape = shp
	body.add_child(cs)
	parent.add_child(body)


func _make_block(bi: int, bj: int) -> void:
	_make_block_content(bi, bj)
	batch_static(get_node("Block_%d_%d" % [bi, bj]))


func _make_block_content(bi: int, bj: int) -> void:
	var blk:= Node3D.new()
	blk.name = "Block_%d_%d" % [bi, bj]
	add_child(blk)
	blk.position = block_center(bi, bj)
	spawn("block_base", blk, Vector3.ZERO)
	_add_curb_ramp(blk)
	_street_props(blk, bi, bj)

	var beach_row:= bi == N - 1
	var dist:= Vector2(bi - (N - 1) * 0.5, bj - (N - 1) * 0.5).length() / (N * 0.5)
	if not beach_row and rng.randf() < 0.09:
		_make_park(blk)
		return
	if dist < 0.5 and not beach_row and rng.randf() < 0.4:
		var dir:= [Vector3.FORWARD, Vector3.BACK, Vector3.LEFT, Vector3.RIGHT][rng.randi() % 4] as Vector3
		_place_building(blk, "tower_big", Vector3(0, CURB_H, 0), dir, 23.5)
		for c in CORNERS:
			spawn("palm_b", blk, Vector3(c.x * 21.5, CURB_H, c.y * 21.5), rng.randf() * TAU)
		return
	for c in CORNERS:
		var lot:= Vector3(c.x * 12, CURB_H, c.y * 12)
		var front:= Vector3(c.x, 0, 0) if rng.randf() < 0.5 else Vector3(0, 0, c.y)
		var pool: Array
		if beach_row:
			front = Vector3.RIGHT if c.x > 0 else front
			pool = ["hotel_a", "hotel_b", "hotel_a", "motel_a", "hotel_b"]
		elif dist < 0.5:
			pool = ["tower_a", "tower_b", "tower_a", "hotel_b", "apartment_b", "office_a"]
		elif dist < 0.95:
			pool = ["hotel_a", "hotel_b", "apartment_a", "apartment_b", "shops_b", "tower_a", "office_a"]
		else:
			pool = ["shops_a", "shops_b", "motel_a", "apartment_a", "hotel_a", "shops_a"]
		if rng.randf() < 0.1:
			_make_plaza(blk, lot)
			continue
		_place_building(blk, pool[rng.randi() % pool.size()], lot, front, 11.5)


func _place_building(blk: Node3D, model: String, lot: Vector3, front: Vector3, front_dist: float) -> void:
	var ab:= model_aabb(model)
	var pos:= lot + front * (front_dist + ab.position.z)
	var b:= spawn(model, blk, pos, yaw_facing(front))
	if model.begins_with("shops") or model.begins_with("motel"):
		rob_spots.append(blk.position + lot + front * (front_dist + 1.4) + Vector3(0, 0.0, 0))
	tint(b, {
		"Wall": Color(WALL_COLORS[rng.randi() % WALL_COLORS.size()]).lerp(Color.WHITE, 0.3),
		"Accent": Color(ACCENT_COLORS[rng.randi() % ACCENT_COLORS.size()]).lerp(Color.WHITE, 0.45),
		"Neon": Color(NEON_COLORS[rng.randi() % NEON_COLORS.size()]),
	})
	add_box_collider(b, ab)


func _make_plaza(blk: Node3D, lot: Vector3) -> void:
	for k in 3:
		var p:= lot + Vector3(rng.randf_range(-7, 7), 0, rng.randf_range(-7, 7))
		spawn(["palm_a", "palm_b", "palm_c"][k], blk, p, rng.randf() * TAU)
		add_pole_collider(blk, p)
	spawn("bench", blk, lot + Vector3(0, 0, 3), rng.randf() * TAU)
	spawn("hedge_b", blk, lot + Vector3(0, 0, -6), 0.0)
	spawn("hedge_b", blk, lot + Vector3(0, 0, 8), 0.0)


func _make_park(blk: Node3D) -> void:
	var grass:= MeshInstance3D.new()
	var pm:= PlaneMesh.new()
	pm.size = Vector2(BLOCK - 9, BLOCK - 9)
	grass.mesh = pm
	grass.material_override = ground_mat("Grass", 4.0)
	grass.position.y = CURB_H + 0.01
	blk.add_child(grass)
	_grass_tufts(blk, BLOCK - 10, 3500)

	var basin:= MeshInstance3D.new()
	var cm:= CylinderMesh.new()
	cm.top_radius = 5.0
	cm.bottom_radius = 5.2
	cm.height = 0.7
	basin.mesh = cm
	var bm:= ground_mat("Stone", 2.0)
	basin.material_override = bm
	basin.position.y = CURB_H + 0.35
	blk.add_child(basin)
	var water:= MeshInstance3D.new()
	var wm:= CylinderMesh.new()
	wm.top_radius = 4.6
	wm.bottom_radius = 4.6
	wm.height = 0.1
	water.mesh = wm
	water.material_override = MatLib.get_mat("Pool")
	water.position.y = CURB_H + 0.66
	blk.add_child(water)
	var spout:= MeshInstance3D.new()
	var sm:= CylinderMesh.new()
	sm.top_radius = 0.3
	sm.bottom_radius = 0.6
	sm.height = 2.5
	spout.mesh = sm
	spout.material_override = bm
	spout.position.y = CURB_H + 1.25
	blk.add_child(spout)
	add_pole_collider(blk, Vector3(0, CURB_H, 0), 5.2, 0.8)
	for k in 14:
		var p:= Vector3(rng.randf_range(-21, 21), CURB_H, rng.randf_range(-21, 21))
		if p.length() < 8:
			continue
		spawn(["palm_a", "palm_b", "palm_c"][rng.randi() % 3], blk, p, rng.randf() * TAU)
		add_pole_collider(blk, p)
	for k in 4:
		var a:= k * TAU / 4.0 + PI / 4.0
		var p:= Vector3(cos(a) * 7.5, CURB_H, sin(a) * 7.5)
		spawn("bench", blk, p, yaw_facing(-p))


func _street_props(blk: Node3D, bi: int, bj: int) -> void:
	var h:= BLOCK * 0.5 - 0.9
	var sides:= [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]
	for n: Vector3 in sides:
		var t:= Vector3(-n.z, 0, n.x)
		var k:= 0
		for o in [-21.0, -10.5, 0.0, 10.5, 21.0]:
			var p: Vector3 = n * h + t * o + Vector3(0, CURB_H, 0)
			if k % 2 == 0:
				spawn("street_lamp", blk, p, yaw_facing(n))
				add_pole_collider(blk, p, 0.15, 7.0)
				lamp_positions.append(blk.position + p + n * 2.0 + Vector3(0, 6.9, 0))
			else:
				spawn(["palm_a", "palm_c"][rng.randi() % 2], blk, p - n * 0.2, rng.randf() * TAU)
				add_pole_collider(blk, p - n * 0.2)
			k += 1
		var r:= rng.randf()
		var q: Vector3 = n * (h - 0.6) + t * 15.75 + Vector3(0, CURB_H, 0)
		if r < 0.3:
			spawn("bench", blk, q - n * 0.4, yaw_facing(n))
		elif r < 0.5:
			spawn("trash_bin", blk, q, 0.0)
		elif r < 0.6:
			spawn("bus_stop", blk, n * (h - 1.6) + t * -15.75 + Vector3(0, CURB_H, 0), yaw_facing(-n))
		elif r < 0.75:
			spawn("hydrant", blk, q, 0.0)
		elif r < 0.95:
			var hp: Vector3 = n * (h - 0.1) + t * -15.75 + Vector3(0, CURB_H, 0)
			spawn("hedge_a", blk, hp, atan2(-t.z, t.x))
			var hs: Vector3 = t.abs() * 4.0 + n.abs() * 1.3 + Vector3(0, 1.2, 0)
			add_box_collider(blk, AABB(hp - Vector3(hs.x, 0, hs.z) * 0.5, hs))

	for c in [CORNERS[0], CORNERS[2]]:
		var p:= Vector3(c.x * h, CURB_H, c.y * h)
		spawn("traffic_light", blk, p, yaw_facing(Vector3(0, 0, c.y)))
		add_pole_collider(blk, p, 0.15, 6.0)


func _build_walk_graph() -> void:
	var h:= BLOCK * 0.5 - SIDE_INSET
	for bi in N:
		for bj in N:
			var c0:= block_center(bi, bj)
			for c in CORNERS:
				walk_nodes.append(c0 + Vector3(c.x * h, CURB_H, c.y * h))
				walk_links.append(PackedInt32Array())
	for bi in N:
		for bj in N:
			for ci in 4:
				var idx:= (bi * N + bj) * 4 + ci
				var links: PackedInt32Array = walk_links[idx]
				links.append((bi * N + bj) * 4 + (ci + 1) % 4)
				links.append((bi * N + bj) * 4 + (ci + 3) % 4)
				var sx:= int(CORNERS[ci].x)
				var sz:= int(CORNERS[ci].y)
				var nbi:= bi + sx
				if nbi >= 0 and nbi < N:
					links.append((nbi * N + bj) * 4 + CORNERS.find(Vector2(-sx, sz)))
				var nbj:= bj + sz
				if nbj >= 0 and nbj < N:
					links.append((bi * N + nbj) * 4 + CORNERS.find(Vector2(sx, -sz)))
				walk_links[idx] = links


func _make_beach() -> void:
	var beach:= Node3D.new()
	beach.name = "Beach"
	add_child(beach)
	var length:= N * CELL + 200.0
	var sand_m:= ground_mat("Sand", 4.0)
	var sand:= MeshInstance3D.new()
	var bm:= BoxMesh.new()
	bm.size = Vector3(70, 1.0, length)
	sand.mesh = bm
	sand.material_override = sand_m
	sand.position = Vector3(BEACH_X + 35, -0.48, N * CELL * 0.5)
	beach.add_child(sand)
	var slope:= MeshInstance3D.new()
	var sb:= BoxMesh.new()
	sb.size = Vector3(40, 1.0, length)
	slope.mesh = sb
	slope.material_override = sand_m
	slope.position = Vector3(BEACH_X + 88, -1.6, N * CELL * 0.5)
	slope.rotation.z = -0.07
	beach.add_child(slope)

	for spec in [[slope.transform, sb.size], [Transform3D(Basis(), Vector3(BEACH_X + 400, -2.6, N * CELL * 0.5)), Vector3(600, 1, 3000)]]:
		var body:= StaticBody3D.new()
		var cs:= CollisionShape3D.new()
		var bx:= BoxShape3D.new()
		bx.size = spec[1]
		cs.shape = bx
		cs.transform = spec[0]
		body.add_child(cs)
		beach.add_child(body)

	var sea:= MeshInstance3D.new()
	var pm:= PlaneMesh.new()
	pm.size = Vector2(1600, 2400)
	pm.subdivide_width = 160
	pm.subdivide_depth = 240
	sea.mesh = pm
	var sm:= ShaderMaterial.new()
	sm.shader = load("res://shaders/water.gdshader")
	sm.set_shader_parameter("normal_tex", load("res://assets/textures/water_normal.png"))
	sm.set_shader_parameter("shore_x", BEACH_X + 68.0)
	sea.material_override = sm
	sea.position = Vector3(BEACH_X + 80 + 800, -0.45, N * CELL * 0.5)
	beach.add_child(sea)

	var z:= -60.0
	while z < N * CELL + 60:
		var p:= Vector3(BEACH_X + 4 + rng.randf_range(0, 4), 0.02, z)
		spawn(["palm_a", "palm_b", "palm_c"][rng.randi() % 3], beach, p, rng.randf() * TAU)
		add_pole_collider(beach, p)
		for u in 2:
			var q:= Vector3(BEACH_X + rng.randf_range(22, 62), 0.02, z + rng.randf_range(-10, 10))
			spawn(["umbrella_a", "umbrella_b"][rng.randi() % 2], beach, q, rng.randf() * TAU)
		z += rng.randf_range(14, 24)
	for k in 4:
		spawn("lifeguard_tower", beach, Vector3(BEACH_X + 45, 0.02, 70 + k * 140), yaw_facing(Vector3.RIGHT))


func _make_bounds() -> void:
	var lo:= -40.0
	var hi:= N * CELL + 40.0
	var walls:= [
		[Vector3(lo, 5, N * CELL * 0.5), Vector3(1, 20, 2000)],
		[Vector3(BEACH_X + 110, 5, N * CELL * 0.5), Vector3(1, 20, 2000)],
		[Vector3(N * CELL * 0.5, 5, lo), Vector3(2000, 20, 1)],
		[Vector3(N * CELL * 0.5, 5, hi), Vector3(2000, 20, 1)],
	]
	for w in walls:
		var body:= StaticBody3D.new()
		var cs:= CollisionShape3D.new()
		var bs:= BoxShape3D.new()
		bs.size = w[1]
		cs.shape = bs
		cs.position = w[0]
		body.add_child(cs)
		add_child(body)



func register_glow(root: Node) -> void:

	for mi in root.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			var m:= mi.get_active_material(s) as StandardMaterial3D
			if m == null or not m.emission_enabled or _glow_mats.has(m):
				continue
			match m.resource_name:
				"Wall", "Curtain":
					_glow_mats[m] = [0.0, 1.6]
				"Neon", "Beacon", "TaxiSign":
					_glow_mats[m] = [0.8, 4.0]
				"Lamp", "Headlight":
					_glow_mats[m] = [0.2, 5.0]
				"Shopfront", "AdPanel":
					_glow_mats[m] = [0.15, 1.8]
				"Taillight", "SignalRed":
					_glow_mats[m] = [0.8, 2.5]
				_:
					_glow_mats[m] = [0.5, 1.5]
	set_night(Game.night)


var _night_applied:= -1.0


func set_night(f: float) -> void:
	# touching every glow material each frame is costly on WebGL; only update on visible change
	if absf(f - _night_applied) < 0.004 and not (f in [0.0, 1.0] and f != _night_applied):
		return
	_night_applied = f
	for m: StandardMaterial3D in _glow_mats:
		var e: Array = _glow_mats[m]
		m.emission_energy_multiplier = lerpf(e[0], e[1], f)



var _tuft_mesh: ArrayMesh


func _tuft() -> ArrayMesh:
	if _tuft_mesh:
		return _tuft_mesh
	var st:= SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r:= RandomNumberGenerator.new()
	r.seed = 5
	for b in 9:
		var a:= r.randf() * TAU
		var off:= Vector3(r.randf_range(-0.12, 0.12), 0, r.randf_range(-0.12, 0.12))
		var side:= Vector3(cos(a), 0, sin(a)) * 0.025
		var hgt:= r.randf_range(0.22, 0.48)
		var lean:= Vector3(r.randf_range(-0.08, 0.08), 0, r.randf_range(-0.08, 0.08))
		var br:= r.randf()
		var c0:= Color(br, 0, 0, 0.0)
		var c1:= Color(br, 0, 0, 0.55)
		var c2:= Color(br, 0, 0, 1.0)
		var p0:= off - side
		var p1:= off + side
		var p2:= off + side * 0.6 + Vector3(0, hgt * 0.55, 0) + lean * 0.4
		var p3:= off - side * 0.6 + Vector3(0, hgt * 0.55, 0) + lean * 0.4
		var p4:= off + Vector3(0, hgt, 0) + lean
		for tri in [[p0, c0, p1, c0, p2, c1], [p0, c0, p2, c1, p3, c1], [p3, c1, p2, c1, p4, c2]]:
			for k in 3:
				st.set_color(tri[k * 2 + 1])
				st.set_normal(Vector3.UP)
				st.add_vertex(tri[k * 2])
	_tuft_mesh = st.commit()
	var sm:= ShaderMaterial.new()
	sm.shader = load("res://shaders/grass.gdshader")
	_tuft_mesh.surface_set_material(0, sm)
	return _tuft_mesh


func _grass_tufts(parent: Node3D, size: float, count: int) -> void:
	var mm:= MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _tuft()
	mm.instance_count = count
	for i in count:
		var p:= Vector3(rng.randf_range(-size * 0.5, size * 0.5), CURB_H + 0.01,
			rng.randf_range(-size * 0.5, size * 0.5))
		if Vector2(p.x, p.z).length() < 6.0:
			p.y = -10.0
		var s:= rng.randf_range(0.7, 1.4)
		var b:= Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s))
		mm.set_instance_transform(i, Transform3D(b, p))
	var mmi:= MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = 110.0 * Game.detail
	parent.add_child(mmi)







func batch_static(root: Node3D) -> void:
	var groups:= {}
	var victims: Array = []
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null or mi.mesh is PlaneMesh or mi.mesh is CylinderMesh:
			continue
		var key:= "%d|%d" % [int(mi.visibility_range_end), int(mi.cast_shadow)]
		if not groups.has(key):
			groups[key] = {}
		var g: Dictionary = groups[key]
		var xf: Transform3D = root.global_transform.affine_inverse() * mi.global_transform
		for si in mi.mesh.get_surface_count():
			var m:= mi.get_active_material(si)
			if not g.has(m):
				var st:= SurfaceTool.new()
				g[m] = st
			(g[m] as SurfaceTool).append_from(mi.mesh, si, xf)
		victims.append(mi)
	for mi in victims:
		mi.get_parent().remove_child(mi)
		mi.queue_free()
	for key in groups:
		var parts: PackedStringArray = (key as String).split("|")
		var am:= ArrayMesh.new()
		var g: Dictionary = groups[key]
		for m in g:
			var st: SurfaceTool = g[m]
			st.commit(am)
			am.surface_set_material(am.get_surface_count() - 1, m)
		var out:= MeshInstance3D.new()
		out.mesh = am
		out.name = "Batch_" + key.replace("|", "_")
		out.visibility_range_end = float(parts[0])
		out.cast_shadow = int(parts[1]) as GeometryInstance3D.ShadowCastingSetting
		root.add_child(out)


func _batch_roads() -> void:
	var roads: Node3D = get_node("Roads")
	var chunks:= {}
	for n: Node3D in roads.get_children():
		var k:= Vector2i(int(n.position.x / (CELL * 3.0)), int(n.position.z / (CELL * 3.0)))
		if not chunks.has(k):
			var c:= Node3D.new()
			c.name = "Chunk_%d_%d" % [k.x, k.y]
			add_child(c)
			chunks[k] = c
		n.reparent(chunks[k])
	for k in chunks:
		batch_static(chunks[k])
	roads.queue_free()
