class_name CharUtil
extends RefCounted




const SKIN:= ["#f3cfb3", "#e0ac86", "#c68a62", "#9b6542", "#6e452c", "#4d2f1f"]
const SHIRT:= ["#ff6f91", "#2bb3c0", "#ffb347", "#ffffff", "#4fc3f7", "#8e7cc3", "#f5e663",
	"#e74c3c", "#27ae60", "#1f2a44", "#ff9ff3", "#00d2d3"]
const PANTS:= ["#2d3142", "#3d5a80", "#c9b79c", "#1b1b1e", "#6c757d", "#f1faee", "#264653"]
const HAIR:= ["#1a120b", "#3b2414", "#6b4423", "#c99a5b", "#e8d39a", "#2b2b2b", "#8a3b2a"]
const SHOES:= ["#f2f2f2", "#1b1b1e", "#c0392b", "#2980b9", "#8d6e63"]


const HEROES:= {
	"hero_m": {"c_skin": "#c08a64", "c_hair": "#5a4430", "c_tank": "#f2f0ea", "c_pants": "#ece6d6",
		"c_shoes": "#2b3550", "c_accent": "#e8b52a", "c_eyes": "#2a2018"},
	"hero_f": {"c_skin": "#8d5a3b", "c_hair": "#17100b", "c_shirt": "#1d1b22", "c_jacket": "#6b3524",
		"c_tank": "#2a1d16", "c_eyes": "#24170f"},
}

static var _mats:= {}



const MH_OUTFITS:= {
	"mh_marco": [["ฟลอรัลครีม", "", ""],
		["ดอกไม้ทีล · กางเกงขาว", "marco_top_teal", "marco_bottom_white"],
		["ไนต์ฟลอรัล · ชาร์โคล", "marco_top_noir", "marco_bottom_charcoal"],
		["ซันเซ็ตพีช · กรมท่า", "marco_top_sunset", "marco_bottom_navy"],
		["ลินินมินต์ · กางเกงทราย", "marco_top_mint", "marco_bottom_sand"]],
	"mh_nia": [["ดำ · ยีนส์", "", ""],
		["ขาว · ขาสั้นดำ", "nia_top_white", "nia_bottom_black"],
		["แดงเลือดนก · ยีนส์", "nia_top_crimson", ""],
		["ทีล · ขาสั้นขาว", "nia_top_teal", "nia_bottom_white"],
		["ไลแลค · ขาสั้นดำ", "nia_top_lilac", "nia_bottom_black"],
		["มัสตาร์ด · ขาสั้นมะกอก", "nia_top_mustard", "nia_bottom_olive"]],
}
static var _outfit_mats:= {}


static func outfit_count(kind: String) -> int:
	return MH_OUTFITS.get(kind, []).size()


static func outfit_name(kind: String, idx: int) -> String:
	var l: Array = MH_OUTFITS.get(kind, [])
	return "" if l.is_empty() else l[idx % l.size()][0]


static func apply_outfit(model: Node, kind: String, idx: int) -> void:

	var l: Array = MH_OUTFITS.get(kind, [])
	if l.is_empty():
		return
	var o: Array = l[idx % l.size()]
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var base:= mi.mesh.surface_get_material(s) as StandardMaterial3D
			if base == null:
				continue
			var tex:= ""
			if base.resource_name.ends_with("_Top"):
				tex = o[1]
			elif base.resource_name.ends_with("_Bottom"):
				tex = o[2]
			else:
				continue
			mi.set_surface_override_material(s, null if tex == "" else _outfit_mat(base, tex))


static func _outfit_mat(base: StandardMaterial3D, tex: String) -> StandardMaterial3D:
	if not _outfit_mats.has(tex):
		var m:= base.duplicate() as StandardMaterial3D
		m.albedo_texture = load("res://assets/textures/outfits/%s.jpg" % tex)
		_outfit_mats[tex] = m
	return _outfit_mats[tex]


static func material(kind: String) -> ShaderMaterial:
	if not _mats.has(kind):
		var m:= ShaderMaterial.new()
		m.shader = load("res://shaders/character.gdshader")
		m.set_shader_parameter("tattoo", load("res://assets/textures/tattoo_albedo.png"))
		m.set_shader_parameter("fabric_normal", load("res://assets/textures/fabric_normal.png"))

		var prints:= {"hero_m": ["floral_albedo", ""], "hero_f": ["denim_albedo", "tiger_albedo"]}
		if prints.has(kind):
			for k in 2:
				var path:= "res://assets/textures/%s.png" % prints[kind][k]
				if prints[kind][k] != "" and ResourceLoader.exists(path):
					m.set_shader_parameter(["print_a", "print_b"][k], load(path))
		_mats[kind] = m
	return _mats[kind]


static func wrap_mh(model: Node3D) -> Node3D:


	var pivot:= Node3D.new()
	pivot.name = model.name + "_pivot"
	pivot.add_child(model)
	model.rotation.y = PI
	return pivot


static func style(model: Node, rng: RandomNumberGenerator, kind:= "npc", fixed:= {}) -> void:
	if kind.begins_with("mh_"):
		return
	var pick:= {
		"c_skin": SKIN[rng.randi() % SKIN.size()],
		"c_shirt": SHIRT[rng.randi() % SHIRT.size()],
		"c_pants": PANTS[rng.randi() % PANTS.size()],
		"c_hair": HAIR[rng.randi() % HAIR.size()],
		"c_shoes": SHOES[rng.randi() % SHOES.size()],
		"c_tank": "#f4f4f0",
	}
	if HEROES.has(kind):
		pick.merge(HEROES[kind], true)
	pick.merge(fixed, true)
	var mat:= InstMat.make(material(kind), "res://shaders/character.gdshader", pick)
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		mi.material_override = mat


static func get_anim(model: Node) -> AnimationPlayer:
	var ap:= model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap:
		for n in ["Idle", "Walk", "Run", "Aim"]:
			if ap.has_animation(n):
				ap.get_animation(n).loop_mode = Animation.LOOP_LINEAR
	return ap


static func play(ap: AnimationPlayer, anim: String, speed:= 1.0, blend:= 0.2) -> void:
	if ap == null:
		return
	if ap.current_animation != anim:
		ap.play(anim, blend)
	ap.speed_scale = speed
