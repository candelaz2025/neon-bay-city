extends Node
# Online layer (autoload "Net"): one WebSocket to the Neon Bay server, rooms of up to 8 players.
# Everything is JSON. Movement is client-authoritative and relayed; PvP hits are checked by the server.

signal status_changed(text: String, ok: bool)
signal welcomed(my_id: int, players: Array)
signal player_joined(info: Dictionary)
signal player_left(id: int)
signal player_profile(info: Dictionary)
signal state_received(id: int, s: Dictionary)
signal fx_received(id: int, m: Dictionary)
signal damaged(by: int, dmg: float, dir: Vector3, weapon: String)
signal hit_confirmed(id: int)
signal kill(killer: int, victim: int, weapon: String)
signal chat(id: int, who: String, text: String)
signal disconnected(reason: String)

const PROTOCOL:= 1
const SEND_HZ:= 20.0
const CFG:= "user://online.cfg"

var ws: WebSocketPeer
var online:= false
var my_id:= 0
var room:= ""
var my_name:= ""
var players:= {}
var rtt_ms:= 0.0
var room_elapsed:= 0.0
var last_error:= ""

var _pending: Dictionary = {}
var _connecting:= false
var _ping_t:= 0.0
var _connect_t:= 0.0
var _blocked: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func server_url() -> String:
	if OS.has_feature("web"):
		var u = JavaScriptBridge.eval("(location.protocol === 'https:' ? 'wss://' : 'ws://') + location.host + '/ws'", true)
		if u is String and u != "":
			return u
	var env:= OS.get_environment("NEONBAY_SERVER")
	return env if env != "" else "ws://localhost:8080/ws"


# Room code from the page URL (?room=ABC), so a shared link drops friends into the same room.
func url_room() -> String:
	if not OS.has_feature("web"):
		return ""
	var r = JavaScriptBridge.eval("new URLSearchParams(location.search).get('room') || ''", true)
	return str(r).to_upper() if r != null else ""


func invite_link() -> String:
	if not OS.has_feature("web"):
		return "%s  (ห้อง %s)" % [server_url().replace("/ws", "").replace("ws", "http"), room]
	var base = JavaScriptBridge.eval("location.origin + location.pathname", true)
	return "%s?room=%s" % [str(base), room.uri_encode()]


func load_profile() -> Dictionary:
	var c:= ConfigFile.new()
	c.load(CFG)
	var n: String = c.get_value("p", "name", "")
	if n == "":
		n = "Player%d" % (randi() % 900 + 100)
	return {"name": n, "room": c.get_value("p", "room", "NEON")}


func save_profile(n: String, r: String) -> void:
	var c:= ConfigFile.new()
	c.set_value("p", "name", n)
	c.set_value("p", "room", r)
	c.save(CFG)


func join(player_name: String, room_code: String, hero: int, outfit: int) -> void:
	leave(false)
	my_name = player_name
	save_profile(player_name, room_code)
	_pending = {"t": "join", "v": PROTOCOL, "name": player_name, "room": room_code, "hero": hero, "outfit": outfit}
	ws = WebSocketPeer.new()
	ws.inbound_buffer_size = 1 << 20
	ws.outbound_buffer_size = 1 << 20
	# room code in the URL lets the Cloudflare worker route to that room's Durable Object
	var url:= server_url() + "?room=" + room_code.uri_encode()
	var err:= ws.connect_to_url(url)
	if err != OK:
		_fail("เชื่อมต่อเซิร์ฟเวอร์ไม่ได้ (%s)" % url)
		return
	_connecting = true
	_connect_t = 0.0
	status_changed.emit("กำลังเชื่อมต่อ…", true)


func leave(notify:= true) -> void:
	var was:= online
	if ws:
		ws.close()
	ws = null
	online = false
	_connecting = false
	players.clear()
	my_id = 0
	if was and notify:
		disconnected.emit("ออกจากห้องแล้ว")


func send(d: Dictionary) -> void:
	if ws and ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		ws.send_text(JSON.stringify(d))


func send_state(s: Dictionary) -> void:
	if online:
		s["t"] = "s"
		send(s)


func send_hit(target: int, dmg: float, dir: Vector3, weapon: String) -> void:
	if online:
		send({"t": "hit", "id": target, "dmg": dmg, "dir": v3a(dir), "w": weapon})


func send_died(by: int, weapon: String) -> void:
	if online:
		send({"t": "died", "by": by, "w": weapon})


func send_chat(text: String) -> void:
	if online and text.strip_edges() != "":
		send({"t": "chat", "text": text.strip_edges().left(140)})


func send_profile(hero: int, outfit: int) -> void:
	if online:
		send({"t": "profile", "name": my_name, "hero": hero, "outfit": outfit})


func player_name(id: int) -> String:
	if id == my_id:
		return my_name
	return str(players.get(id, {}).get("name", "?"))


# ---- keyboard blocking while a text field (chat / lobby) is focused ----
func block_game_input(on: bool) -> void:
	if on and _blocked.is_empty():
		for a in InputMap.get_actions():
			if String(a).begins_with("ui_"):
				continue
			_blocked[a] = InputMap.action_get_events(a)
			InputMap.action_erase_events(a)
	elif not on and not _blocked.is_empty():
		for a in _blocked:
			for e in _blocked[a]:
				InputMap.action_add_event(a, e)
		_blocked.clear()


func input_blocked() -> bool:
	return not _blocked.is_empty()


static func v3a(v: Vector3) -> Array:
	return [snappedf(v.x, 0.01), snappedf(v.y, 0.01), snappedf(v.z, 0.01)]


static func a3v(a) -> Vector3:
	if a is Array and a.size() == 3:
		return Vector3(float(a[0]), float(a[1]), float(a[2]))
	return Vector3.ZERO


func _fail(msg: String) -> void:
	last_error = msg
	var was:= online
	online = false
	_connecting = false
	ws = null
	players.clear()
	status_changed.emit(msg, false)
	if was:
		disconnected.emit(msg)


func _process(dt: float) -> void:
	if ws == null:
		return
	ws.poll()
	var st:= ws.get_ready_state()
	if st == WebSocketPeer.STATE_CONNECTING:
		_connect_t += dt
		if _connect_t > 10.0:
			_fail("หมดเวลาเชื่อมต่อเซิร์ฟเวอร์")
		return
	if st == WebSocketPeer.STATE_CLOSED:
		var why:= ws.get_close_reason()
		_fail("หลุดการเชื่อมต่อ" + ((" (" + why + ")") if why != "" else ""))
		return
	if st != WebSocketPeer.STATE_OPEN:
		return
	if _connecting and not _pending.is_empty():
		send(_pending)
		_pending = {}
	while ws and ws.get_available_packet_count() > 0:
		var pkt:= ws.get_packet()
		var m = JSON.parse_string(pkt.get_string_from_utf8())
		if m is Dictionary:
			_handle(m)
	if online:
		_ping_t -= dt
		if _ping_t <= 0.0:
			_ping_t = 2.0
			send({"t": "ping", "c": Time.get_ticks_msec()})


func _handle(m: Dictionary) -> void:
	match str(m.get("t", "")):
		"welcome":
			_connecting = false
			online = true
			my_id = int(m.id)
			room = str(m.room)
			room_elapsed = float(m.get("elapsed", 0.0))
			_join_tick = Time.get_ticks_msec()
			players.clear()
			for p in m.get("players", []):
				players[int(p.id)] = p
			status_changed.emit("ออนไลน์ · ห้อง %s" % room, true)
			welcomed.emit(my_id, players.values())
		"error":
			var msg:= str(m.get("msg", "เกิดข้อผิดพลาด"))
			ws.close()
			_fail(msg)
		"join":
			players[int(m.id)] = m
			player_joined.emit(m)
		"leave":
			players.erase(int(m.id))
			player_left.emit(int(m.id))
		"profile":
			players[int(m.id)] = m
			player_profile.emit(m)
		"s":
			state_received.emit(int(m.id), m)
		"fx":
			fx_received.emit(int(m.id), m)
		"dmg":
			damaged.emit(int(m.by), float(m.dmg), a3v(m.get("dir")), str(m.get("w", "")))
		"hitok":
			hit_confirmed.emit(int(m.id))
		"kill":
			for row in m.get("score", []):
				var id:= int(row[0])
				if players.has(id):
					players[id]["kills"] = int(row[1])
					players[id]["deaths"] = int(row[2])
				elif id == my_id:
					_my_score = [int(row[1]), int(row[2])]
			kill.emit(int(m.killer), int(m.victim), str(m.get("w", "")))
		"chat":
			chat.emit(int(m.id), str(m.name), str(m.text))
		"pong":
			var sample:= float(Time.get_ticks_msec() - int(m.c))
			rtt_ms = sample if rtt_ms == 0.0 else lerpf(rtt_ms, sample, 0.3)


var _my_score:= [0, 0]
var _join_tick:= 0


# Seconds since the room was created, from the server's clock (keeps time of day identical for everyone,
# even if a browser tab was paused in the background).
func room_seconds() -> float:
	return room_elapsed + (Time.get_ticks_msec() - _join_tick) / 1000.0


func my_score() -> Array:
	return _my_score
