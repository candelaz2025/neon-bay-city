class_name MatLib
extends RefCounted




const TEX:= "res://assets/textures/%s_%s.png"

static var _lib:= {}
static var _upgraded:= {}


static func _tex(name: String, kind: String) -> Texture2D:
	var p:= TEX % [name, kind]
	return load(p) if ResourceLoader.exists(p) else null


static func pbr(tex_name: String, meters: float, tint:= Color.WHITE, normal_scale:= 1.0,
		metallic:= 0.0, rough_scale:= 1.0) -> StandardMaterial3D:
	var m:= StandardMaterial3D.new()
	m.albedo_texture = _tex(tex_name, "albedo")
	m.albedo_color = tint
	var n:= _tex(tex_name, "normal")
	if n:
		m.normal_enabled = true
		m.normal_texture = n
		m.normal_scale = normal_scale
	var r:= _tex(tex_name, "rough")
	if r:
		m.roughness_texture = r
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	m.roughness = rough_scale
	m.metallic = metallic
	var s:= 1.0 / meters
	m.uv1_scale = Vector3(s, s, s)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m


static func interior(tint: Color, mode: int, lit: float, rough:= 0.04) -> ShaderMaterial:
	var m:= ShaderMaterial.new()
	m.shader = load("res://shaders/interior.gdshader")
	m.set_shader_parameter("glass_tint", tint)
	m.set_shader_parameter("mode", mode)
	m.set_shader_parameter("lit_chance", lit)
	m.set_shader_parameter("roughness", rough)
	return m


static func simple(c: Color, rough: float, metallic:= 0.0) -> StandardMaterial3D:
	var m:= StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metallic
	return m


static func make(name: String) -> Material:
	match name:
		"Asphalt": return pbr("asphalt", 5.0, Color(1, 1, 1), 1.0)
		"Sidewalk": return pbr("sidewalk", 3.0, Color(1, 1, 1), 0.8)
		"Curb": return pbr("concrete", 2.0, Color(0.95, 0.93, 0.9), 0.6)
		"Concrete": return pbr("concrete", 4.0, Color(0.92, 0.9, 0.87))
		"Wall", "Accent": return pbr("stucco", 3.0, Color(1, 1, 1), 0.7)
		"Trim", "LGWood": return pbr("stucco", 2.0, Color(0.97, 0.96, 0.94), 0.4)
		"Stone", "Plinth": return pbr("stone", 3.0, Color(1, 1, 1), 0.8)
		"Roof": return pbr("roof", 3.0, Color(1, 1, 1), 1.0)
		"Sand": return pbr("sand", 4.0)
		"Grass": return pbr("grass", 4.0)
		"Bark": return pbr("bark", 1.0, Color(1, 1, 1), 1.2)
		"Wood": return pbr("wood", 1.5)
		"Foliage":
			var f:= pbr("foliage", 1.2, Color(0.95, 1.0, 0.9), 1.5)
			f.backlight_enabled = true
			f.backlight = Color(0.15, 0.25, 0.05)
			return f
		"PalmLeaf", "Leaf", "Leaf2", "PalmLeafDead":
			var l:= StandardMaterial3D.new()
			l.albedo_texture = _tex("palmleaf", "albedo")
			l.albedo_color = Color(0.75, 0.62, 0.42) if name == "PalmLeafDead" else Color(1, 1, 1)
			l.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			l.alpha_scissor_threshold = 0.5
			l.alpha_antialiasing_mode = BaseMaterial3D.ALPHA_ANTIALIASING_ALPHA_TO_COVERAGE
			l.cull_mode = BaseMaterial3D.CULL_DISABLED
			l.roughness = 0.6
			l.backlight_enabled = true
			l.backlight = Color(0.3, 0.42, 0.12)
			return l
		"Metal", "LampPole", "BenchMetal", "StopFrame", "UmbPole":
			var mt:= pbr("metal", 1.0, Color(0.55, 0.58, 0.6), 0.3, 0.6)
			return mt
		"Mullion": return pbr("metal", 2.0, Color(0.22, 0.24, 0.27), 0.2, 0.7, 0.8)
		"SignalPole": return pbr("metal", 1.0, Color(0.85, 0.72, 0.2), 0.3, 0.5)
		"BinBody": return pbr("metal", 1.0, Color(0.18, 0.42, 0.3), 0.3, 0.4)
		"HydrantRed": return pbr("metal", 1.0, Color(0.75, 0.12, 0.1), 0.3, 0.3)
		"Chrome": return simple(Color(0.9, 0.92, 0.95), 0.08, 1.0)
		"Rim": return simple(Color(0.75, 0.77, 0.8), 0.22, 1.0)
		"BrakeDisc": return simple(Color(0.4, 0.4, 0.42), 0.35, 1.0)
		"Tire": return simple(Color(0.05, 0.05, 0.055), 0.85)
		"CarTrim": return simple(Color(0.035, 0.037, 0.04), 0.55)
		"Manhole": return pbr("metal", 0.8, Color(0.25, 0.25, 0.25), 1.0, 0.8)
		"Paint":
			var p:= StandardMaterial3D.new()
			p.albedo_color = Color(0.6, 0.08, 0.06)
			p.metallic = 0.55
			p.roughness = 0.28
			p.clearcoat_enabled = true
			p.clearcoat = 1.0
			p.clearcoat_roughness = 0.04
			return p
		"CarGlass":
			var g:= simple(Color(0.02, 0.025, 0.03), 0.02)
			g.metallic_specular = 0.9
			return g
		"Rail", "Glass2":
			var r:= StandardMaterial3D.new()
			r.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			r.albedo_color = Color(0.7, 0.85, 0.9, 0.28)
			r.roughness = 0.03
			r.metallic_specular = 0.9
			return r
		"Glass": return interior(Color(0.06, 0.08, 0.1), 0, 0.42)
		"Curtain": return interior(Color(0.05, 0.11, 0.17), 1, 0.5, 0.02)
		"Shopfront": return interior(Color(0.05, 0.06, 0.07), 2, 1.0)
		"RoadPaint", "RoadPaintY":
			var rp:= StandardMaterial3D.new()
			rp.albedo_texture = _tex("paint", "albedo")
			rp.albedo_color = Color(0.95, 0.95, 0.92) if name == "RoadPaint" else Color(0.95, 0.72, 0.12)
			rp.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			rp.alpha_scissor_threshold = 0.5
			rp.roughness = 0.7
			rp.uv1_scale = Vector3(0.25, 0.25, 0.25)
			return rp
		"Skin":
			var s:= simple(Color(0.78, 0.55, 0.39), 0.5)
			s.subsurf_scatter_enabled = true
			s.subsurf_scatter_strength = 0.35
			return s
		"Pool":
			var pl:= simple(Color(0.1, 0.55, 0.65), 0.02)
			pl.emission_enabled = true
			pl.emission = Color(0.05, 0.4, 0.5)
			return pl
		"Soil": return simple(Color(0.16, 0.11, 0.08), 1.0)
		"Character", "Vehicle": return null
	return null


static func get_mat(name: String) -> Material:
	if not _lib.has(name):
		var m:= make(name)
		if m:
			m.resource_name = name
		_lib[name] = m
	return _lib[name]


static func upgrade(root: Node) -> void:


	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = mi.mesh
		if mesh == null or _upgraded.has(mesh):
			continue
		_upgraded[mesh] = true
		for s in mesh.get_surface_count():
			var old:= mesh.surface_get_material(s)
			if old == null:
				continue
			var nm:= old.resource_name
			var lib:= get_mat(nm)
			if lib == null:

				continue
			if lib is StandardMaterial3D and nm in ["Paint", "Skin"]:
				var d: StandardMaterial3D = lib.duplicate()
				d.albedo_color = (old as StandardMaterial3D).albedo_color
				d.resource_name = nm
				lib = d
			mesh.surface_set_material(s, lib)
