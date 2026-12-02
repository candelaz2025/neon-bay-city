class_name Hud
extends CanvasLayer







const PINK:= Color("#ff5fa2")
const ORANGE:= Color("#ffa94d")
const SEA:= Color("#2ee6d6")
const MONEY:= Color("#8cf29a")
const HEALTH:= Color("#5fd35f")
const ARMOR:= Color("#49a6ff")
const GOLD:= Color("#ffd23f")
const RED:= Color("#ff4b4b")
const INK:= Color(1, 1, 1)
const SHADE:= Color(0, 0, 0, 0.72)

var f_display: FontFile
var f_body: FontFile
var f_body_bold: FontFile
var f_italic: FontFile
var grad_shader: Shader

var root: Control
var money_l: Label
var money_delta: Label
var stars: Array[Polygon2D] = []
var weapon_l: RichTextLabel
var shop_title: Label
var _shop_at:= Vector3.INF
var help_box: PanelContainer
var help_txt: RichTextLabel
var keys_box: PanelContainer
var keys_txt: RichTextLabel
var subtitle: RichTextLabel
var toast: Label
var banner: Control
var banner_title: Label
var banner_sub: Label
var speed_box: Control
var speed_num: Label
var gps: Polygon2D
var gps_l: Label
var rob_box: Control
var rob_bar: ProgressBar
var hp_bar: ProgressBar
var ar_bar: ProgressBar
var hero_chip: Label
var clock_l: Label
var debug_l: Label
var cross: Control
var shop: PanelContainer
var shop_list: VBoxContainer
var _shop_rows: Array = []
var shop_money: Label
var logo: Label
var map_vp: SubViewport
var map_cam: Camera3D

var _map_t:= 0.0
var _banner_t:= 0.0
var _toast_t:= 0.0
var _delta_t:= 0.0
var _logo_t:= 5.0
var _shown_money:= 0.0
var _keys_visible:= false
var _intro_t:= 26.0
var radio_l: Label
var radio_sub: Label
var _radio_t:= 0.0



func _font(path: String, fallback: Font = null) -> FontFile:
	var f: FontFile = load(path)
	var fb: Array[Font] = []
	if fallback:
		fb.append(fallback)
	fb.append(load("res://assets/fonts/NotoSansThai-Bold.ttf"))
	fb.append(ThemeDB.fallback_font)
	f.fallbacks = fb
	return f


func _label(parent: Control, text: String, font: Font, size: int, col: Color, shadow:= true) -> Label:
	var l:= Label.new()
	l.text = text
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	if shadow:
		l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.75))
		l.add_theme_constant_override("shadow_offset_x", 2)
		l.add_theme_constant_override("shadow_offset_y", 3)
		l.add_theme_constant_override("shadow_outline_size", 6)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


func _anchor(c: Control, al: float, at: float, ar: float, ab: float, l: float, t: float, r: float, b: float) -> void:
	c.anchor_left = al
	c.anchor_top = at
	c.anchor_right = ar
	c.anchor_bottom = ab
	c.offset_left = l
	c.offset_top = t
	c.offset_right = r
	c.offset_bottom = b


func _box(radius:= 10, col:= SHADE, pad:= 14) -> StyleBoxFlat:
	var sb:= StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(pad)
	return sb


func _gradient_material(a: Color, b: Color, height: float) -> ShaderMaterial:
	var m:= ShaderMaterial.new()
	m.shader = grad_shader
	m.set_shader_parameter("top", a)
	m.set_shader_parameter("bottom", b)
	m.set_shader_parameter("height", height)
	return m


func _star_points(r: float, inner: float) -> PackedVector2Array:
	var pts:= PackedVector2Array()
	for i in 10:
		var a:= -PI / 2 + i * PI / 5
		var rr:= r if i % 2 == 0 else inner
		pts.append(Vector2(cos(a), sin(a)) * rr)
	return pts


func _bar(parent: Control, col: Color) -> ProgressBar:
	var b:= ProgressBar.new()
	b.max_value = 100.0
	b.show_percentage = false
	var f:= StyleBoxFlat.new()
	f.bg_color = col
	b.add_theme_stylebox_override("fill", f)
	var bg:= StyleBoxFlat.new()
	bg.bg_color = Color(col.darkened(0.7), 0.75)
	b.add_theme_stylebox_override("background", bg)
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(b)
	return b


static func _commas(n: int) -> String:
	var s:= str(absi(n))
	var out:= ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out


static func _key(k: String) -> String:

	return "[bgcolor=#ffffff][color=#111111] %s [/color][/bgcolor]" % k



func _ready() -> void:
	f_display = _font("res://assets/fonts/BebasNeue-Regular.ttf", load("res://assets/fonts/Kanit-SemiBold.ttf"))
	f_body = _font("res://assets/fonts/Kanit-Medium.ttf")
	f_body_bold = _font("res://assets/fonts/Kanit-SemiBold.ttf")
	f_italic = _font("res://assets/fonts/Kanit-BoldItalic.ttf")
	grad_shader = Shader.new()
	grad_shader.code = "\nshader_type canvas_item;\nuniform vec4 top : source_color;\nuniform vec4 bottom : source_color;\nuniform float height = 100.0;\nvarying vec2 lp;\nvoid vertex() { lp = VERTEX; }\nvoid fragment() {\n\tvec3 g = mix(top.rgb, bottom.rgb, clamp(lp.y / height, 0.0, 1.0));\n\tCOLOR = vec4(g, COLOR.a);\n}\n"











	var theme:= Theme.new()
	theme.default_font = f_body
	theme.default_font_size = 20
	root = Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = theme
	add_child(root)

	_build_money()
	_build_weapon()
	_build_weapon_bar()
	_build_minimap()
	_build_help()
	_build_center()
	_build_speed()
	_build_shop()
	_build_logo()
	_build_radio()
	_shown_money = Game.gameplay.money if Game.gameplay else 0.0
	if Game.gameplay:
		Game.gameplay.message.connect(_on_message)
		Game.gameplay.shop_opened.connect(_open_shop)


func _build_money() -> void:
	money_l = _label(root, "$0", f_display, 52, INK)
	_anchor(money_l, 1, 0, 1, 0, -420, 18, -34, 78)
	money_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	money_delta = _label(root, "", f_display, 34, MONEY)
	_anchor(money_delta, 1, 0, 1, 0, -420, 76, -34, 112)
	money_delta.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	for i in 5:
		var s:= Polygon2D.new()
		s.polygon = _star_points(15, 6.5)
		s.position = Vector2(-48 - (4 - i) * 38, 128)
		var holder:= Control.new()
		holder.anchor_left = 1
		holder.anchor_right = 1
		holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(holder)
		holder.add_child(s)
		stars.append(s)


func _build_weapon() -> void:
	weapon_l = RichTextLabel.new()
	weapon_l.bbcode_enabled = true
	weapon_l.scroll_active = false
	weapon_l.fit_content = true
	weapon_l.add_theme_font_override("normal_font", f_display)
	weapon_l.add_theme_font_size_override("normal_font_size", 30)
	weapon_l.add_theme_color_override("default_color", INK)
	weapon_l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.75))
	weapon_l.add_theme_constant_override("shadow_offset_x", 2)
	weapon_l.add_theme_constant_override("shadow_offset_y", 3)
	weapon_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_anchor(weapon_l, 1, 0, 1, 0, -480, 150, -34, 190)
	root.add_child(weapon_l)


func _build_minimap() -> void:
	var w:= 300.0
	var h:= 200.0
	var frame:= Panel.new()
	frame.add_theme_stylebox_override("panel", _box(14, Color(0, 0, 0, 0.55), 0))
	_anchor(frame, 0, 1, 0, 1, 28, -h - 58, 28 + w, -58)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	root.add_child(frame)
	var svc:= SubViewportContainer.new()
	svc.position = Vector2(4, 4)
	svc.size = Vector2(w - 8, h - 8)
	svc.stretch = true
	svc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(svc)
	map_vp = SubViewport.new()
	map_vp.size = Vector2i(int(w - 8), int(h - 8))
	map_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	svc.add_child(map_vp)
	map_cam = Camera3D.new()
	map_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	map_cam.size = 170
	map_cam.far = 600
	var menv:= Environment.new()
	menv.background_mode = Environment.BG_COLOR
	menv.background_color = Color("#123546")
	menv.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	menv.ambient_light_color = Color.WHITE
	menv.ambient_light_energy = 0.75
	menv.adjustment_enabled = true
	menv.adjustment_saturation = 0.55
	map_cam.environment = menv
	map_vp.add_child(map_cam)
	var arrow:= Polygon2D.new()
	arrow.polygon = PackedVector2Array([Vector2(0, -12), Vector2(9, 10), Vector2(0, 5), Vector2(-9, 10)])
	arrow.color = INK
	arrow.position = Vector2(w / 2, h / 2)
	frame.add_child(arrow)

	hp_bar = _bar(root, HEALTH)
	_anchor(hp_bar, 0, 1, 0, 1, 28, -50, 28 + w * 0.62, -42)
	ar_bar = _bar(root, ARMOR)
	_anchor(ar_bar, 0, 1, 0, 1, 28 + w * 0.62 + 6, -50, 28 + w, -42)
	hero_chip = _label(root, "", f_display, 30, INK)
	_anchor(hero_chip, 0, 1, 0, 1, 30, -h - 98, 260, -h - 62)
	clock_l = _label(root, "", f_display, 30, Color(1, 1, 1, 0.85))
	_anchor(clock_l, 0, 1, 0, 1, 28 + w - 120, -h - 98, 28 + w, -h - 62)
	clock_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT


func _build_help() -> void:

	help_box = PanelContainer.new()
	help_box.add_theme_stylebox_override("panel", _box(10, Color(0, 0, 0, 0.78), 16))
	_anchor(help_box, 0, 0, 0, 0, 28, 28, 520, 28)
	help_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(help_box)
	help_txt = RichTextLabel.new()
	help_txt.bbcode_enabled = true
	help_txt.fit_content = true
	help_txt.scroll_active = false
	help_txt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	help_txt.custom_minimum_size = Vector2(460, 0)
	help_txt.add_theme_font_override("normal_font", f_body)
	help_txt.add_theme_font_size_override("normal_font_size", 20)
	help_txt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	help_box.add_child(help_txt)
	help_box.visible = false

	keys_box = PanelContainer.new()
	keys_box.add_theme_stylebox_override("panel", _box(10, Color(0, 0, 0, 0.82), 18))
	_anchor(keys_box, 1, 0, 1, 0, -470, 204, -30, 204)
	keys_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(keys_box)
	keys_txt = RichTextLabel.new()
	keys_txt.bbcode_enabled = true
	keys_txt.fit_content = true
	keys_txt.scroll_active = false
	keys_txt.custom_minimum_size = Vector2(420, 0)
	keys_txt.add_theme_font_override("normal_font", f_body)
	keys_txt.add_theme_font_override("bold_font", f_display)
	keys_txt.add_theme_font_size_override("normal_font_size", 18)
	keys_txt.add_theme_font_size_override("bold_font_size", 30)
	keys_txt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rows:= [["W A S D", "เดิน / ขับรถ"], ["SHIFT", "วิ่ง"], ["SPACE", "กระโดด / เบรกมือ"], ["E", "ขึ้น-ลงรถ · ภารกิจ · ร้านค้า"],
		["คลิกขวา / Q", "เล็งปืน · เตะ (มือเปล่า)"], ["คลิกซ้าย / X", "ยิง (ขณะเล็ง) · ต่อย (มือเปล่า)"], ["TAB", "สลับ Marco / Nia"], ["T", "เร่งเวลา"],
		["G", "คุณภาพกราฟิก"], ["R", "ล็อก 30 FPS อัตโนมัติ"], ["H", "ซ่อนเมนูนี้"], ["ESC", "ปล่อยเมาส์"]]
	rows.append_array([["N", "เปลี่ยนสถานีวิทยุ (ในรถ)"], ["M", "ปิด / เปิดเสียง"]])
	rows.append(["1 - 5", "เลือกอาวุธ: 1 มือเปล่า · 2-5 ปืน (ซื้อที่ NEON ARMS)"])
	rows.append(["C", "สลับอาวุธถัดไป"])
	if OS.has_feature("macos"):
		rows.append(["OPTION + ENTER", "เต็มจอ / หน้าต่าง"])
	elif not OS.has_feature("web"):
		rows.append(["F11", "เต็มจอ / หน้าต่าง"])
	var t:= "[b]CONTROLS[/b]\n"
	for r in rows:
		t += _key(r[0]) + "   " + r[1] + "\n"
	t += "[font_size=13][color=#b7b0cc]Godot Engine (MIT) · ฟอนต์ Bebas Neue, Kanit, Noto Sans Thai (SIL OFL)\n" + "ตัวละครจาก MakeHuman assets (CC0) · เพลงและเสียงสังเคราะห์ขึ้นใหม่ทั้งหมด[/color][/font_size]"

	keys_txt.text = t
	keys_box.add_child(keys_txt)
	keys_box.visible = false
	debug_l = _label(root, "", f_body, 15, Color(1, 1, 1, 0.6))
	_anchor(debug_l, 1, 1, 1, 1, -900, -34, -30, -10)
	debug_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	debug_l.visible = false


func _build_center() -> void:

	subtitle = RichTextLabel.new()
	subtitle.bbcode_enabled = true
	subtitle.fit_content = true
	subtitle.scroll_active = false
	subtitle.add_theme_font_override("normal_font", f_body_bold)
	subtitle.add_theme_font_size_override("normal_font_size", 26)
	subtitle.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	subtitle.add_theme_constant_override("shadow_offset_x", 2)
	subtitle.add_theme_constant_override("shadow_offset_y", 2)
	subtitle.add_theme_constant_override("shadow_outline_size", 8)
	_anchor(subtitle, 0.5, 1, 0.5, 1, -520, -120, 520, -70)
	subtitle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(subtitle)
	toast = _label(root, "", f_body_bold, 24, INK)
	_anchor(toast, 0.5, 1, 0.5, 1, -520, -168, 520, -128)
	toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	var gps_root:= Control.new()
	_anchor(gps_root, 0.5, 0, 0.5, 0, 0, 40, 0, 40)
	gps_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(gps_root)
	gps = Polygon2D.new()
	gps.polygon = PackedVector2Array([Vector2(0, -16), Vector2(12, 11), Vector2(0, 5), Vector2(-12, 11)])
	gps.color = SEA
	gps_root.add_child(gps)
	gps_l = _label(gps_root, "", f_display, 26, SEA)
	gps_l.position = Vector2(-60, 18)
	gps_l.size = Vector2(120, 30)
	gps_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	rob_box = Control.new()
	_anchor(rob_box, 0.5, 1, 0.5, 1, -170, -228, 170, -196)
	rob_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(rob_box)
	var rl:= _label(rob_box, "ปล้นร้าน", f_display, 22, MONEY)
	rl.position = Vector2(0, -26)
	rob_bar = _bar(rob_box, MONEY)
	rob_bar.max_value = 1.0
	rob_bar.position = Vector2(0, 0)
	rob_bar.size = Vector2(340, 8)
	rob_box.visible = false

	banner = Control.new()
	_anchor(banner, 0, 0.36, 1, 0.36, 0, -70, 0, 90)
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(banner)
	var band:= ColorRect.new()
	band.color = Color(0, 0, 0, 0.55)
	band.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner.add_child(band)
	banner_title = _label(banner, "", f_display, 104, INK)
	banner_title.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	banner_title.offset_bottom = -36
	banner_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	banner_sub = _label(banner, "", f_body_bold, 26, INK)
	banner_sub.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	banner_sub.offset_top = 100
	banner_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner.visible = false

	cross = Control.new()
	_anchor(cross, 0.5, 0.5, 0.5, 0.5, 0, 0, 0, 0)
	cross.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(cross)
	for d in [Vector2(0, -1), Vector2(0, 1), Vector2(-1, 0), Vector2(1, 0)]:
		var tick:= ColorRect.new()
		tick.color = Color(1, 1, 1, 0.9)
		tick.size = Vector2(2, 8) if d.x == 0 else Vector2(8, 2)
		tick.position = d * 9 - tick.size / 2
		tick.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cross.add_child(tick)
	var dot:= ColorRect.new()
	dot.color = PINK
	dot.size = Vector2(4, 4)
	dot.position = Vector2(-2, -2)
	cross.add_child(dot)
	cross.visible = false


func _build_speed() -> void:
	speed_box = Control.new()
	_anchor(speed_box, 1, 1, 1, 1, -260, -150, -34, -46)
	speed_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(speed_box)
	speed_num = _label(speed_box, "0", f_display, 86, INK)
	speed_num.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	speed_num.offset_right = -70
	speed_num.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var unit:= _label(speed_box, "KM/H", f_display, 28, SEA)
	unit.position = Vector2(162, 52)
	var line:= ColorRect.new()
	line.color = SEA
	line.position = Vector2(60, 100)
	line.size = Vector2(166, 3)
	speed_box.add_child(line)
	speed_box.visible = false


func _build_shop() -> void:
	shop = PanelContainer.new()
	shop.add_theme_stylebox_override("panel", _box(0, Color(0.03, 0.03, 0.05, 1.0), 0))
	_anchor(shop, 0, 0, 0, 1, 0, 0, 460, 0)
	shop.visible = false
	root.add_child(shop)
	var v:= VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	shop.add_child(v)
	var head:= Control.new()
	head.custom_minimum_size = Vector2(460, 150)
	v.add_child(head)
	var grad:= TextureRect.new()
	var gt:= GradientTexture2D.new()
	var g:= Gradient.new()
	g.set_color(0, PINK)
	g.set_color(1, ORANGE)
	gt.gradient = g
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(1, 1)
	grad.texture = gt
	grad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	grad.stretch_mode = TextureRect.STRETCH_SCALE
	head.add_child(grad)
	shop_title = _label(head, "NEON BAY\nSTORE", f_display, 56, INK)
	var ht:= shop_title
	ht.position = Vector2(28, 14)
	ht.add_theme_constant_override("line_spacing", -16)
	var pad:= MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 20)
	pad.add_theme_constant_override("margin_right", 20)
	pad.add_theme_constant_override("margin_top", 16)
	v.add_child(pad)
	shop_list = VBoxContainer.new()
	shop_list.add_theme_constant_override("separation", 4)
	pad.add_child(shop_list)
	shop_money = _label(v, "", f_display, 34, MONEY, false)
	shop_money.custom_minimum_size = Vector2(0, 60)
	shop_money.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


func _build_logo() -> void:
	logo = _label(root, "NEON BAY", f_display, 150, INK)
	_anchor(logo, 0.5, 0.42, 0.5, 0.42, -500, -110, 500, 60)
	logo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	logo.material = _gradient_material(PINK, ORANGE, 150.0)
	var sub:= _label(logo, "C  I  T  Y", f_display, 46, SEA)
	sub.position = Vector2(0, 150)
	sub.size = Vector2(1000, 50)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


func _build_radio() -> void:

	radio_l = _label(root, "", f_display, 58, INK)
	_anchor(radio_l, 0.5, 0, 0.5, 0, -400, 100, 400, 164)
	radio_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	radio_l.material = _gradient_material(Color("#ffe08a"), PINK, 58.0)
	radio_sub = _label(root, "", f_body_bold, 18, SEA)
	_anchor(radio_sub, 0.5, 0, 0.5, 0, -400, 164, 400, 192)
	radio_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	radio_l.visible = false
	radio_sub.visible = false
	Sfx.station_changed.connect(_on_station)


func _on_station(title: String, sub: String) -> void:
	radio_l.text = title
	radio_sub.text = sub
	radio_l.visible = true
	radio_sub.visible = sub != ""
	_radio_t = 3.0



func _on_message(text: String, col: Color) -> void:
	if text.begins_with("+$") or text.begins_with("-$"):
		var parts:= text.split("  ", false, 1)
		money_delta.text = parts[0]
		money_delta.add_theme_color_override("font_color", MONEY if text.begins_with("+") else RED)
		_delta_t = 3.0
		if parts.size() > 1:
			_show_toast(parts[1])
		return

	var re:= RegEx.create_from_string("^[A-Z]+$")
	var words:= text.split(" ", false)
	var n:= 0
	while n < words.size() and re.search(words[n]) != null:
		n += 1
	var title:= " ".join(words.slice(0, n))
	var rest:= " ".join(words.slice(n))
	if title.length() >= 4:
		_show_banner(title, rest, col)
	else:
		_show_toast(text)


func _show_banner(title: String, sub: String, col: Color) -> void:
	banner_title.text = title
	if title.begins_with("MISSION") or title.begins_with("WANTED"):
		banner_title.material = _gradient_material(PINK, ORANGE, 104.0) if title.begins_with("MISSION") else null
		banner_title.add_theme_color_override("font_color", GOLD if title.begins_with("WANTED") else INK)
	else:
		banner_title.material = null
		banner_title.add_theme_color_override("font_color", col)
	banner_sub.text = sub
	banner.visible = true
	banner.modulate.a = 1.0
	_banner_t = 3.2


func _show_toast(text: String) -> void:
	toast.text = text
	toast.modulate.a = 1.0
	_toast_t = 2.6


func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("toggle_help"):
		_keys_visible = not _keys_visible
		keys_box.visible = _keys_visible
		debug_l.visible = _keys_visible



func _open_shop(items: Array, title:= "NEON BAY\nSTORE") -> void:
	shop_title.text = title
	_shop_at = Game.player.global_position if Game.player else Vector3.INF
	for c in shop_list.get_children():
		c.queue_free()
	_shop_rows.clear()
	for it in items:
		var b:= Button.new()
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.text = "%s" % it.name
		b.add_theme_font_override("font", f_body_bold)
		b.add_theme_font_size_override("font_size", 20)
		var normal:= _box(4, Color(1, 1, 1, 0.04), 12)
		var hover:= _box(4, Color(1, 1, 1, 0.95), 12)
		b.add_theme_stylebox_override("normal", normal)
		b.add_theme_stylebox_override("hover", hover)
		b.add_theme_stylebox_override("pressed", _box(4, PINK, 12))
		b.add_theme_stylebox_override("focus", _box(4, Color(0, 0, 0, 0), 12))
		b.add_theme_color_override("font_hover_color", Color(0.05, 0.05, 0.07))
		b.add_theme_color_override("font_color", INK)
		var price:= _label(b, "$" + _commas(it.price), f_display, 28, MONEY, false)
		price.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		price.offset_right = -14
		price.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		price.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		b.custom_minimum_size = Vector2(0, 52)
		b.pressed.connect(func():
			Game.gameplay.buy(it.id)
			_refresh_shop())
		b.mouse_entered.connect(func(): Sfx.play("ui_hover", -14.0))
		shop_list.add_child(b)
		_shop_rows.append({"id": String(it.id), "button": b, "price": price, "cost": int(it.price)})
	var close:= Button.new()
	close.text = "ปิด  (ESC)"
	close.add_theme_font_override("font", f_body)
	close.add_theme_stylebox_override("normal", _box(4, Color(0, 0, 0, 0), 12))
	close.add_theme_stylebox_override("hover", _box(4, Color(1, 1, 1, 0.12), 12))
	close.pressed.connect(_close_shop)
	shop_list.add_child(close)
	_refresh_shop()
	shop.visible = true
	Sfx.play("ui_hover", -6.0, 0.8)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _refresh_shop() -> void:

	var p: Player = Game.player
	if p == null:
		return
	for r in _shop_rows:
		var id: String = r.id
		var owned_gun:= id.begins_with("gun_") and id.trim_prefix("gun_") in p.owned
		var no_gun:= id.begins_with("ammo_") and not id.trim_prefix("ammo_") in p.owned
		var price: Label = r.price
		price.text = "มีแล้ว" if owned_gun else "$" + _commas(r.cost)
		price.add_theme_font_override("font", f_body_bold if owned_gun else f_display)
		price.add_theme_font_size_override("font_size", 20 if owned_gun else 28)
		price.add_theme_color_override("font_color", Color(1, 1, 1, 0.55) if owned_gun else MONEY)
		(r.button as Button).modulate.a = 0.45 if (owned_gun or no_gun) else 1.0


func _close_shop() -> void:
	if shop.visible:
		Sfx.play("ui_hover", -6.0, 0.65)
	shop.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED



func update(time_of_day: float) -> void:
	var dt:= get_process_delta_time()
	var mp:= get_parent()
	var h:= int(time_of_day)
	var m:= int((time_of_day - h) * 60.0)
	clock_l.text = "%02d:%02d" % [h, m]
	var q: String = mp.QUALITY_NAMES[mp.quality]
	if debug_l.visible:
		debug_l.text = "%d FPS · %s · res %d%%%s · cpu %.1f/%.1f ms · %d draws · %d obj" % [Engine.get_frames_per_second(), q, int(mp.render_scale * 100.0),
			"" if mp.auto_res else " (fixed)",
			Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
			Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)]
	if _radio_t > 0.0:
		_radio_t -= dt
		radio_l.modulate.a = clampf(_radio_t / 0.8, 0.0, 1.0)
		radio_sub.modulate.a = radio_l.modulate.a
		if _radio_t <= 0.0:
			radio_l.visible = false
			radio_sub.visible = false
	if _logo_t > 0.0:
		_logo_t -= dt
		logo.modulate.a = clampf(_logo_t / 1.5, 0.0, 1.0)
		logo.visible = _logo_t > 0.0
	var p:= Game.player
	if p == null:
		return
	if Game.gameplay:
		_update_gameplay(p, dt)

	speed_box.visible = p.vehicle != null
	if p.vehicle:
		speed_num.text = str(int(absf(p.vehicle.speed) * 3.6))

	var hint:= ""
	var gp: Gameplay = Game.gameplay
	_intro_t -= dt
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not shop.visible:
		hint = "คลิกที่จอเพื่อควบคุมกล้องด้วยเมาส์   ·   " + _key("H") + "  ดูปุ่มทั้งหมด"
	elif p.vehicle:
		hint = (_key("E") + "  ลงจากรถ") if absf(p.vehicle.speed) < 6.0 else ""
	elif gp and gp.near_arms():
		hint = _key("E") + "  เปิดร้านอาวุธ NEON ARMS"
	elif gp and gp.near_shop():
		hint = _key("E") + "  เปิดร้าน NEON BAY STORE"
	elif gp and gp.near_mission_marker() != "":
		hint = _key("E") + "  เริ่มภารกิจ  [color=#ffd23f]" + gp.near_mission_marker() + "[/color]"
	elif gp and gp.rob_target >= 0:
		hint = "ค้าง " + _key("คลิกขวา") + " / " + _key("Q") + " เล็งปืนใส่แคชเชียร์เพื่อ[color=#8cf29a]ปล้นร้าน[/color]"
	elif p.nearby_car:
		hint = _key("E") + "  ขึ้นรถ"
	elif _intro_t > 0.0 and _logo_t <= 0.0 and not _keys_visible:

		hint = _key("W A S D") + " เดิน   " + _key("SHIFT") + " วิ่ง   " + _key("E") + " ขึ้นรถ   " + _key("H") + " ดูปุ่มทั้งหมด"

	help_box.visible = hint != "" and not shop.visible
	if hint != "":
		help_txt.text = hint
	_update_map(p)


func _update_gameplay(p: Player, dt: float) -> void:
	var gp: Gameplay = Game.gameplay
	_shown_money = move_toward(_shown_money, gp.money, maxf(50.0, absf(gp.money - _shown_money) * 4.0) * dt)
	money_l.text = "$" + _commas(int(_shown_money))
	if _delta_t > 0.0:
		_delta_t -= dt
		money_delta.modulate.a = clampf(_delta_t, 0.0, 1.0)
	else:
		money_delta.text = ""

	var flash:= gp.wanted > 0 and gp._escape_t > 2.0 and fmod(Time.get_ticks_msec() / 280.0, 2.0) < 1.0
	for i in 5:
		var s:= stars[i]
		var on:= i < gp.wanted
		s.visible = gp.wanted > 0
		s.color = (Color(1, 1, 1, 0.35) if flash else INK) if on else Color(1, 1, 1, 0.16)
	hero_chip.text = Player.HERO_NAMES[p.hero].to_upper()
	hero_chip.add_theme_color_override("font_color", PINK if p.hero == 0 else ORANGE)

	var t:= gp.objective
	if gp.timer_left > 0.0:
		t += "   [color=#ffd23f]%d:%02d[/color]" % [int(gp.timer_left) / 60, int(gp.timer_left) % 60]
	subtitle.text = "[center]" + t + "[/center]"
	var show_gps:= gp.waypoint != Vector3.INF and not gp.mission.is_empty()
	gps.visible = show_gps
	gps_l.visible = show_gps
	if show_gps:
		var to:= gp.waypoint - p.global_position
		gps.rotation = -(atan2(-to.x, -to.z) - Game.cam.yaw)
		gps_l.text = "%d M" % int(Vector2(to.x, to.z).length())
	hp_bar.value = gp.health
	ar_bar.value = gp.armor

	weapon_l.visible = p.vehicle == null
	if p.weapon == Weapons.FISTS:
		weapon_l.text = "[right]%s[/right]" % Weapons.display_name(p.weapon)
	else:
		weapon_l.text = "[right]%s   [color=#ffd23f]%s[/color][/right]" % [Weapons.DATA[p.weapon].name, _commas(int(p.ammo.get(p.weapon, 0)))]
	_update_weapon_bar(p)
	cross.visible = p.aiming
	rob_box.visible = gp.rob_target >= 0 and p.vehicle == null
	rob_bar.value = gp.rob_progress
	if shop.visible:
		shop_money.text = "$" + _commas(gp.money)
		if p.global_position.distance_to(_shop_at) > 4.0 or Input.is_action_just_pressed("toggle_mouse"):
			_close_shop()
	if _banner_t > 0.0:
		_banner_t -= dt
		banner.modulate.a = clampf(_banner_t / 0.6, 0.0, 1.0)
		banner.visible = _banner_t > 0.0
	if _toast_t > 0.0:
		_toast_t -= dt
		toast.modulate.a = clampf(_toast_t / 0.5, 0.0, 1.0)


func _update_map(p: Player) -> void:
	_map_t -= get_process_delta_time()
	if _map_t <= 0.0:
		_map_t = 0.5
		map_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		map_cam.global_position = p.global_position + Vector3(0, 300, 0)
		map_cam.global_rotation = Vector3(-PI * 0.5, Game.cam.yaw, 0)
		map_vp.render_target_update_mode = SubViewport.UPDATE_ONCE


# ------------------------------------------------------------------ weapon selector bar (keys 1-5, C)
var _wbar: HBoxContainer
var _wslots:= {}


func _build_weapon_bar() -> void:
	_wbar = HBoxContainer.new()
	_wbar.add_theme_constant_override("separation", 8)
	_wbar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wbar.anchor_left = 0.5
	_wbar.anchor_right = 0.5
	_wbar.anchor_top = 1.0
	_wbar.anchor_bottom = 1.0
	_wbar.offset_left = -330
	_wbar.offset_right = 330
	_wbar.offset_top = -86
	_wbar.offset_bottom = -22
	_wbar.alignment = BoxContainer.ALIGNMENT_CENTER
	root.add_child(_wbar)
	for i in Weapons.SLOTS.size():
		var w: String = Weapons.SLOTS[i]
		var panel:= PanelContainer.new()
		panel.custom_minimum_size = Vector2(118, 60)
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_wbar.add_child(panel)
		var v:= VBoxContainer.new()
		v.add_theme_constant_override("separation", -4)
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.add_child(v)
		var top:= _label(v, "%d  %s" % [i + 1, Weapons.short_name(w)], f_display, 24, INK, false)
		var sub:= _label(v, "", f_body, 14, Color(1, 1, 1, 0.75), false)
		_wslots[w] = {"panel": panel, "top": top, "sub": sub, "state": ""}


func _update_weapon_bar(p: Player) -> void:
	_wbar.visible = p.vehicle == null
	if not _wbar.visible:
		return
	for w in _wslots:
		var s: Dictionary = _wslots[w]
		var owned: bool = w == Weapons.FISTS or w in p.owned
		var sel: bool = w == p.weapon
		var sub:= ""
		if w == Weapons.FISTS:
			sub = "ต่อย · เตะ"
		elif owned:
			sub = "%s นัด" % _commas(int(p.ammo.get(w, 0)))
		else:
			sub = "$%s" % _commas(int(Weapons.DATA[w].price))
		var state:= "%s|%s|%s" % [owned, sel, sub]
		if state == s.state:
			continue
		s.state = state
		s.sub.text = sub
		var sb:= _box(8, Color(0, 0, 0, 0.62 if owned else 0.38), 8)
		if sel:
			sb.border_color = PINK
			sb.set_border_width_all(3)
			sb.bg_color = Color(0.18, 0.05, 0.14, 0.8)
		s.panel.add_theme_stylebox_override("panel", sb)
		s.panel.modulate.a = 1.0 if owned else 0.5
		s.top.add_theme_color_override("font_color", PINK if sel else INK)
