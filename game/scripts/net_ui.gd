class_name NetUI
extends CanvasLayer
# Online UI: lobby (name + room), status chip, player list, chat, kill feed and hit marker.
# Keys: O = online menu, Enter = chat, Esc = close.

const PINK:= Color("#ff5fa2")
const SEA:= Color("#2ee6d6")
const GOLD:= Color("#ffd23f")
const RED:= Color("#ff4b4b")
const MAX_LOG:= 7

var f_body: FontFile
var f_bold: FontFile
var f_display: FontFile

var root: Control
var lobby: PanelContainer
var name_in: LineEdit
var room_in: LineEdit
var join_btn: Button
var solo_btn: Button
var leave_btn: Button
var invite_btn: Button
var lobby_status: Label
var chip: Label
var plist: Label
var log_box: VBoxContainer
var chat_in: LineEdit
var center_msg: Label
var hitmark: Label

var _lines: Array = []        # [{label, t}]
var _center_t:= 0.0
var _hit_t:= 0.0
var _chip_t:= 0.0
var _lobby_open:= false


func _ready() -> void:
	layer = 5
	process_mode = Node.PROCESS_MODE_ALWAYS
	f_body = _font("res://assets/fonts/Kanit-Medium.ttf")
	f_bold = _font("res://assets/fonts/Kanit-SemiBold.ttf")
	f_display = _font("res://assets/fonts/BebasNeue-Regular.ttf", f_bold)
	var theme:= Theme.new()
	theme.default_font = f_body
	theme.default_font_size = 20
	root = Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = theme
	add_child(root)
	_build_hud()
	_build_chat()
	_build_lobby()

	Net.status_changed.connect(_on_status)
	Net.welcomed.connect(_on_welcomed)
	Net.player_joined.connect(func(i): _log("%s เข้ามาในเมือง" % str(i.get("name", "?")), SEA))
	Net.player_left.connect(func(id): _log("มีผู้เล่นออกจากห้อง", Color(0.7, 0.7, 0.8)))
	Net.chat.connect(_on_chat)
	Net.kill.connect(_on_kill)
	Net.hit_confirmed.connect(func(_id): _hit_t = 0.15; Sfx.play("ui_hover", -2.0, 1.8))
	Net.disconnected.connect(func(r): _log(r, RED); _refresh_lobby())
	_refresh_chip()
	# command line:  godot --path game -- --join ROOM NAME   (desktop / testing)
	var args:= OS.get_cmdline_user_args()
	var ji:= args.find("--join")
	if ji >= 0:
		room_in.text = args[ji + 1] if args.size() > ji + 1 else "NEON"
		name_in.text = args[ji + 2] if args.size() > ji + 2 else name_in.text
		call_deferred("_join")
	else:
		# open the lobby straight away (a ?room=CODE link prefills the room)
		call_deferred("open_lobby")


# ------------------------------------------------------------------ building
func _font(path: String, fallback: Font = null) -> FontFile:
	var f: FontFile = load(path)
	var fb: Array[Font] = []
	if fallback:
		fb.append(fallback)
	fb.append(load("res://assets/fonts/NotoSansThai-Bold.ttf"))
	fb.append(ThemeDB.fallback_font)
	f.fallbacks = fb
	return f


func _box(col: Color, radius:= 12, pad:= 14) -> StyleBoxFlat:
	var sb:= StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(pad)
	return sb


func _label(parent: Node, text: String, font: Font, size: int, col: Color) -> Label:
	var l:= Label.new()
	l.text = text
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.add_theme_constant_override("shadow_outline_size", 5)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


func _button(parent: Node, text: String, col: Color) -> Button:
	var b:= Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_ALL
	b.add_theme_font_override("font", f_bold)
	b.add_theme_font_size_override("font_size", 22)
	b.add_theme_color_override("font_color", Color.BLACK if col.get_luminance() > 0.5 else Color.WHITE)
	b.add_theme_color_override("font_hover_color", Color.BLACK if col.get_luminance() > 0.5 else Color.WHITE)
	b.add_theme_stylebox_override("normal", _box(col, 10, 12))
	b.add_theme_stylebox_override("hover", _box(col.lightened(0.15), 10, 12))
	b.add_theme_stylebox_override("pressed", _box(col.darkened(0.15), 10, 12))
	b.add_theme_stylebox_override("focus", _box(Color(1, 1, 1, 0.0), 10, 12))
	b.add_theme_stylebox_override("disabled", _box(col.darkened(0.5), 10, 12))
	b.custom_minimum_size.y = 50
	parent.add_child(b)
	return b


func _input_field(parent: Node, placeholder: String, max_len: int) -> LineEdit:
	var e:= LineEdit.new()
	e.placeholder_text = placeholder
	e.max_length = max_len
	e.add_theme_font_override("font", f_bold)
	e.add_theme_font_size_override("font_size", 24)
	var sb:= _box(Color(1, 1, 1, 0.08), 8, 10)
	sb.border_color = Color(1, 1, 1, 0.25)
	sb.set_border_width_all(1)
	e.add_theme_stylebox_override("normal", sb)
	var sf:= sb.duplicate() as StyleBoxFlat
	sf.border_color = PINK
	sf.set_border_width_all(2)
	e.add_theme_stylebox_override("focus", sf)
	e.custom_minimum_size.y = 50
	parent.add_child(e)
	return e


func _build_hud() -> void:
	chip = _label(root, "", f_bold, 18, Color.WHITE)
	chip.anchor_left = 0.5
	chip.anchor_right = 0.5
	chip.offset_left = -300
	chip.offset_right = 300
	chip.offset_top = 14
	chip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	plist = _label(root, "", f_body, 17, Color(1, 1, 1, 0.92))
	plist.anchor_left = 1.0
	plist.anchor_right = 1.0
	plist.offset_left = -330
	plist.offset_right = -28
	plist.offset_top = 205
	plist.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

	center_msg = _label(root, "", f_display, 54, GOLD)
	center_msg.anchor_left = 0.0
	center_msg.anchor_right = 1.0
	center_msg.anchor_top = 0.2
	center_msg.anchor_bottom = 0.2
	center_msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	center_msg.visible = false

	hitmark = _label(root, "X", f_display, 44, Color(1, 1, 1, 0.95))
	hitmark.set_anchors_preset(Control.PRESET_CENTER)
	hitmark.offset_left = -20
	hitmark.offset_right = 20
	hitmark.offset_top = -26
	hitmark.offset_bottom = 26
	hitmark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hitmark.visible = false


func _build_chat() -> void:
	log_box = VBoxContainer.new()
	log_box.anchor_top = 1.0
	log_box.anchor_bottom = 1.0
	log_box.offset_left = 28
	log_box.offset_right = 620
	log_box.offset_top = -560
	log_box.offset_bottom = -330
	log_box.alignment = BoxContainer.ALIGNMENT_END
	log_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	log_box.add_theme_constant_override("separation", 2)
	root.add_child(log_box)

	chat_in = _input_field(root, "พิมพ์ข้อความ แล้วกด Enter · Esc ยกเลิก", 140)
	chat_in.anchor_top = 1.0
	chat_in.anchor_bottom = 1.0
	chat_in.offset_left = 28
	chat_in.offset_right = 620
	chat_in.offset_top = -322
	chat_in.offset_bottom = -276
	chat_in.add_theme_font_size_override("font_size", 19)
	chat_in.visible = false
	chat_in.text_submitted.connect(_send_chat)
	chat_in.gui_input.connect(func(e):
		if e is InputEventKey and e.pressed and e.keycode == KEY_ESCAPE:
			_close_chat()
			get_viewport().set_input_as_handled())


func _build_lobby() -> void:
	lobby = PanelContainer.new()
	var sb:= _box(Color(0.05, 0.04, 0.1, 0.92), 18, 28)
	sb.border_color = Color(PINK, 0.7)
	sb.set_border_width_all(2)
	sb.shadow_color = Color(0, 0, 0, 0.5)
	sb.shadow_size = 24
	lobby.add_theme_stylebox_override("panel", sb)
	lobby.set_anchors_preset(Control.PRESET_CENTER)
	lobby.custom_minimum_size = Vector2(520, 0)
	lobby.grow_horizontal = Control.GROW_DIRECTION_BOTH
	lobby.grow_vertical = Control.GROW_DIRECTION_BOTH
	root.add_child(lobby)
	var v:= VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	lobby.add_child(v)

	var t:= _label(v, "NEON BAY ONLINE", f_display, 64, PINK)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var sub:= _label(v, "เล่นกับเพื่อนสูงสุด 8 คนต่อห้อง · ยิงกันได้ (PvP)", f_body, 18, Color(1, 1, 1, 0.75))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	_label(v, "ชื่อของคุณ", f_bold, 18, SEA)
	name_in = _input_field(v, "เช่น Kevin", 16)
	_label(v, "รหัสห้อง (เพื่อนใส่รหัสเดียวกัน = อยู่เมืองเดียวกัน)", f_bold, 18, SEA)
	room_in = _input_field(v, "NEON", 8)
	room_in.text_changed.connect(func(tx):
		var c:= room_in.caret_column
		room_in.text = tx.to_upper()
		room_in.caret_column = c)
	name_in.text_submitted.connect(func(_t): room_in.grab_focus())
	room_in.text_submitted.connect(func(_t): _join())

	lobby_status = _label(v, "", f_body, 18, GOLD)
	lobby_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lobby_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	var row:= HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	v.add_child(row)
	join_btn = _button(row, "เล่นออนไลน์", PINK)
	join_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	join_btn.pressed.connect(_join)
	solo_btn = _button(row, "เล่นคนเดียว", Color(1, 1, 1, 0.16))
	solo_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	solo_btn.pressed.connect(close_lobby)

	var row2:= HBoxContainer.new()
	row2.add_theme_constant_override("separation", 10)
	v.add_child(row2)
	invite_btn = _button(row2, "คัดลอกลิงก์ชวนเพื่อน", SEA)
	invite_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	invite_btn.pressed.connect(_copy_invite)
	leave_btn = _button(row2, "ออกจากห้อง", Color(RED, 0.85))
	leave_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	leave_btn.pressed.connect(func(): Net.leave(); _refresh_lobby(); _refresh_chip())

	var help:= _label(v, "O เปิดเมนูนี้ · Enter แชท · ยิงเพื่อน: คลิกขวาเล็ง + คลิกซ้ายยิง", f_body, 16, Color(1, 1, 1, 0.55))
	help.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	var prof:= Net.load_profile()
	name_in.text = prof.name
	var ur:= Net.url_room()
	room_in.text = ur if ur != "" else str(prof.room)
	lobby.visible = false


# ------------------------------------------------------------------ lobby
func open_lobby() -> void:
	_lobby_open = true
	lobby.visible = true
	_refresh_lobby()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Net.block_game_input(true)
	if Net.online:
		invite_btn.grab_focus()
	elif name_in.text != "":
		join_btn.grab_focus()
	else:
		name_in.grab_focus()


func close_lobby() -> void:
	_lobby_open = false
	lobby.visible = false
	Net.block_game_input(false)
	get_viewport().gui_release_focus()


func _refresh_lobby() -> void:
	var on:= Net.online
	name_in.editable = not on
	room_in.editable = not on
	join_btn.visible = not on
	invite_btn.visible = on
	leave_btn.visible = on
	solo_btn.text = "กลับไปเล่นต่อ" if on else "เล่นคนเดียว"
	if on:
		lobby_status.text = "ออนไลน์อยู่ในห้อง %s · ส่งลิงก์ให้เพื่อนเพื่อเข้าห้องเดียวกัน" % Net.room
		lobby_status.add_theme_color_override("font_color", SEA)
	elif Net.last_error != "":
		lobby_status.text = Net.last_error
		lobby_status.add_theme_color_override("font_color", RED)
	else:
		lobby_status.text = ""


func _join() -> void:
	var n:= name_in.text.strip_edges()
	if n == "":
		name_in.grab_focus()
		return
	var r:= room_in.text.strip_edges().to_upper()
	if r == "":
		r = "NEON"
		room_in.text = r
	join_btn.disabled = true
	var p: Player = Game.player
	Net.join(n, r, p.hero if p else 0, p.outfits[p.hero] if p else 0)


func _copy_invite() -> void:
	var link:= Net.invite_link()
	DisplayServer.clipboard_set(link)
	lobby_status.text = "คัดลอกแล้ว: " + link
	lobby_status.add_theme_color_override("font_color", GOLD)


func _on_status(text: String, ok: bool) -> void:
	join_btn.disabled = Net.ws != null and not Net.online and ok
	if not ok:
		join_btn.disabled = false
	lobby_status.text = text
	lobby_status.add_theme_color_override("font_color", SEA if ok else RED)
	_refresh_chip()


func _on_welcomed(_id: int, players: Array) -> void:
	join_btn.disabled = false
	_log("เข้าห้อง %s แล้ว · มีผู้เล่นอื่น %d คน" % [Net.room, players.size()], SEA)
	_flash_center("ONLINE · ห้อง %s" % Net.room, SEA, 2.5)
	_refresh_lobby()
	close_lobby()
	if OS.has_feature("web"):
		JavaScriptBridge.eval("history.replaceState(null, '', location.pathname + '?room=' + encodeURIComponent('%s'))" % Net.room.c_escape(), true)


# ------------------------------------------------------------------ chat & feed
func _open_chat() -> void:
	if not Net.online:
		_flash_center("ยังไม่ได้ออนไลน์ — กด O", RED, 1.6)
		return
	chat_in.visible = true
	chat_in.text = ""
	Net.block_game_input(true)
	chat_in.grab_focus()


func _close_chat() -> void:
	chat_in.visible = false
	chat_in.release_focus()
	Net.block_game_input(false)


func _send_chat(text: String) -> void:
	Net.send_chat(text)
	_close_chat()


func _on_chat(id: int, who: String, text: String) -> void:
	_log("[%s] %s" % [who, text], Color.WHITE if id != Net.my_id else Color("#ffe8f3"), true)


func _on_kill(killer: int, victim: int, weapon: String) -> void:
	var wname:= "ชน" if weapon == "car" else "หมัด" if weapon == "fist" else "เตะ" if weapon == "kick" else str(Weapons.DATA.get(weapon, {}).get("name", "")) if weapon != "" else ""
	if killer == 0:
		_log("%s ถูกกำจัด" % Net.player_name(victim), Color(1, 0.6, 0.6))
	else:
		_log("%s  >>  %s%s" % [Net.player_name(killer), Net.player_name(victim), ("  (" + wname + ")") if wname != "" else ""], GOLD)
	if killer == Net.my_id and victim != Net.my_id:
		_flash_center("กำจัด %s!" % Net.player_name(victim), GOLD, 2.0)
		Sfx.play("cash", -4.0, 1.2)
		if Game.gameplay:
			Game.gameplay.add_money(250, "กำจัดผู้เล่น")
	elif victim == Net.my_id and killer != 0:
		_flash_center("%s กำจัดคุณ" % Net.player_name(killer), RED, 2.5)


func _log(text: String, col: Color, chat_line:= false) -> void:
	var l:= _label(log_box, text, f_body if chat_line else f_bold, 18, col)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 590
	_lines.append({"label": l, "t": 12.0})
	while _lines.size() > MAX_LOG:
		_lines.pop_front().label.queue_free()


func _flash_center(text: String, col: Color, secs: float) -> void:
	center_msg.text = text
	center_msg.add_theme_color_override("font_color", col)
	center_msg.visible = true
	_center_t = secs


# ------------------------------------------------------------------ status
func _refresh_chip() -> void:
	if Net.online:
		chip.text = "ONLINE  ห้อง %s · %d/8 คน · %d ms   [O] เมนู  [Enter] แชท" % [Net.room, Net.players.size() + 1, int(Net.rtt_ms)]
		chip.add_theme_color_override("font_color", SEA)
	else:
		chip.text = "OFFLINE · กด O เพื่อเล่นออนไลน์กับเพื่อน"
		chip.add_theme_color_override("font_color", Color(1, 1, 1, 0.7))
	var lines:= []
	if Net.online:
		var me:= Net.my_score()
		lines.append("%s (คุณ)  %d/%d" % [Net.my_name, me[0], me[1]])
		for id in Net.players:
			var p: Dictionary = Net.players[id]
			lines.append("%s  %d/%d" % [str(p.get("name", "?")), int(p.get("kills", 0)), int(p.get("deaths", 0))])
		plist.text = "ผู้เล่น  K/D\n" + "\n".join(lines)
	else:
		plist.text = ""


func _unhandled_input(e: InputEvent) -> void:
	if not (e is InputEventKey) or not e.pressed or e.echo:
		return
	if _lobby_open:
		if e.keycode == KEY_ESCAPE:
			close_lobby()
			get_viewport().set_input_as_handled()
		return
	if chat_in.visible:
		return
	if e.keycode == KEY_O:
		open_lobby()
		get_viewport().set_input_as_handled()
	elif e.keycode == KEY_ENTER or e.keycode == KEY_KP_ENTER:
		if not e.alt_pressed:
			_open_chat()
			get_viewport().set_input_as_handled()


func _process(dt: float) -> void:
	_chip_t -= dt
	if _chip_t <= 0.0:
		_chip_t = 0.5
		_refresh_chip()
	for ln in _lines.duplicate():
		ln.t -= dt
		var a: float = clampf(ln.t / 1.5, 0.0, 1.0) if not chat_in.visible else 1.0
		ln.label.modulate.a = a
		if ln.t <= -30.0:
			ln.label.queue_free()
			_lines.erase(ln)
	if _center_t > 0.0:
		_center_t -= dt
		center_msg.modulate.a = clampf(_center_t / 0.5, 0.0, 1.0)
		if _center_t <= 0.0:
			center_msg.visible = false
	_hit_t -= dt
	hitmark.visible = _hit_t > 0.0
