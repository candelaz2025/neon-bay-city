extends Node










signal station_changed(title: String, sub: String)

const DIR:= "res://assets/audio/"
const STATIONS:= [
	{"name": "NEON FM", "sub": "SYNTHWAVE · 104 BPM", "file": "radio_neon_fm.ogg"},
	{"name": "BAY BREEZE", "sub": "LO-FI · CHILL", "file": "radio_bay_breeze.ogg"},
]
const ENGINE_PITCH:= {"car_sport": 1.18, "car_suv": 0.84, "car_classic": 0.9, "car_police": 1.05}
const MAX_SIRENS:= 3
const MAX_TRAFFIC:= 3
const EARSHOT:= 160.0
const FADE:= 0.25

const PROTECTED:= ["alarm", "mission_passed", "wasted", "busted"]

const OCEAN_TRIM:= -4.0
const DAY_TRIM:= -8.5
const NIGHT_TRIM:= -5.5

var station:= 0
var muted:= false
var _streams:= {}
var _p2d: Array[AudioStreamPlayer] = []
var _p3d: Array[AudioStreamPlayer3D] = []
var _i2d:= 0
var _i3d:= 0
var _radio: AudioStreamPlayer
var _radio_clock:= 0.0
var _in_car:= false
var _world:= false
var _engine: AudioStreamPlayer3D
var _skid: AudioStreamPlayer3D
var _sirens: Array[AudioStreamPlayer3D] = []
var _traffic: Array[AudioStreamPlayer3D] = []
var _siren_cars: Array = []
var _traffic_cars: Array = []
var _siren_next: Array = []
var _traffic_next: Array = []
var _siren_gain: Array = []
var _traffic_gain: Array = []
var _ocean: AudioStreamPlayer
var _day: AudioStreamPlayer
var _night: AudioStreamPlayer
var _scan_t:= 0.0


func _ready() -> void:


	_bus("Music", -6.0)
	_bus("SFX", 0.0)
	_bus("Sirens", -12.0)
	_bus("Ambient", -9.0)
	for a in ["radio", "mute"]:
		if not InputMap.has_action(a):
			InputMap.add_action(a)
	for i in 10:
		var p:= AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_p2d.append(p)
	for i in 28:
		_p3d.append(_make3d(""))
	_radio = AudioStreamPlayer.new()
	_radio.bus = "Music"

	_radio.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
	add_child(_radio)
	_engine = _make3d("loop_engine.wav", 9.0)
	_skid = _make3d("loop_skid.wav", 8.0)

	_engine.attenuation_filter_db = 0.0
	_skid.attenuation_filter_db = 0.0
	for i in MAX_SIRENS:
		var s:= _make3d("loop_siren.wav", 16.0, 320.0)
		s.bus = "Sirens"
		s.attenuation_filter_db = 0.0
		_sirens.append(s)
	for i in MAX_TRAFFIC:
		var t:= _make3d("loop_engine.wav", 3.5, 55.0)
		t.attenuation_filter_db = 0.0
		_traffic.append(t)
	_siren_cars.resize(MAX_SIRENS)
	_siren_next.resize(MAX_SIRENS)
	_traffic_cars.resize(MAX_TRAFFIC)
	_traffic_next.resize(MAX_TRAFFIC)
	_siren_gain.resize(MAX_SIRENS)
	_siren_gain.fill(0.0)
	_traffic_gain.resize(MAX_TRAFFIC)
	_traffic_gain.fill(0.0)
	_ocean = _loop2d("amb_ocean.ogg")
	_day = _loop2d("amb_city_day.ogg")
	_night = _loop2d("amb_city_night.ogg")


func _bus(bus_name: String, db: float) -> void:
	if AudioServer.get_bus_index(bus_name) != -1:
		return
	AudioServer.add_bus()
	var i:= AudioServer.bus_count - 1
	AudioServer.set_bus_name(i, bus_name)
	AudioServer.set_bus_send(i, "Master")
	AudioServer.set_bus_volume_db(i, db)


func _make3d(file: String, unit:= 8.0, max_d:= EARSHOT) -> AudioStreamPlayer3D:
	var p:= AudioStreamPlayer3D.new()
	p.bus = "SFX"
	p.unit_size = unit
	p.max_distance = max_d
	if file != "":
		p.stream = stream(file)


		p.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
	add_child(p)
	return p


func _loop2d(file: String) -> AudioStreamPlayer:
	var p:= AudioStreamPlayer.new()
	p.bus = "Ambient"
	p.stream = stream(file)
	p.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
	p.volume_db = -80.0
	add_child(p)
	return p


func stream(file: String) -> AudioStream:

	if not _streams.has(file):
		var path:= DIR + file
		if not ResourceLoader.exists(path) and ResourceLoader.exists(path.get_basename() + ".res"):
			path = path.get_basename() + ".res"
		var s: AudioStream = load(path)
		if s is AudioStreamWAV and file.begins_with("loop_"):


			var w:= s as AudioStreamWAV
			w.loop_mode = AudioStreamWAV.LOOP_FORWARD
			w.loop_begin = 0
			w.loop_end = int(round(w.get_length() * w.mix_rate)) - 1
		elif s is AudioStreamOggVorbis:
			(s as AudioStreamOggVorbis).loop = true
		_streams[file] = s
	return _streams[file]


func _file(sfx_name: String) -> String:
	return sfx_name if sfx_name.contains(".") else "sfx_" + sfx_name + ".wav"


func _pick(pool: Array, start: int) -> int:

	var best:= -1
	var best_left:= INF
	for k in pool.size():
		var i:= (start + k) % pool.size()
		var c = pool[i]
		if not c.playing:
			return i
		if c.get_meta("protected", false):
			continue
		var left: float = (c.stream.get_length() - c.get_playback_position()) / maxf(0.01, c.pitch_scale)
		if left < best_left:
			best_left = left
			best = i
	return best if best >= 0 else start


func _start(p: Node, sfx_name: String, db: float, pitch: float) -> void:
	p.stream = stream(_file(sfx_name))
	p.volume_db = db
	p.pitch_scale = pitch
	p.set_meta("protected", sfx_name in PROTECTED)
	p.play()


func play(sfx_name: String, db:= 0.0, pitch:= 1.0) -> void:
	var i:= _pick(_p2d, _i2d)
	_i2d = (i + 1) % _p2d.size()
	_start(_p2d[i], sfx_name, db, pitch)


func play_at(sfx_name: String, pos: Vector3, db:= 0.0, pitch:= 1.0) -> void:
	var cam:= get_viewport().get_camera_3d()
	if cam and cam.global_position.distance_to(pos) > EARSHOT:
		return
	var i:= _pick(_p3d, _i3d)
	_i3d = (i + 1) % _p3d.size()
	_p3d[i].global_position = pos
	_start(_p3d[i], sfx_name, db, pitch)


func step(pos: Vector3, running: bool) -> void:
	play_at("step%d" % randi_range(1, 4), pos, -7.0 if running else -11.0, randf_range(0.88, 1.12))



func next_station() -> void:
	station = station + 1 if station + 1 < STATIONS.size() else -1
	play("tune", -8.0)
	_start_station(true)


func _start_station(announce: bool) -> void:
	if station < 0:
		_radio.stop()
		if announce:
			station_changed.emit("RADIO OFF", "")
		return
	var st: Dictionary = STATIONS[station]
	var s:= stream(st.file)
	_radio.stream = s
	_radio.play(fmod(_radio_clock + station * 41.0, s.get_length()))
	if announce:
		station_changed.emit(st.name, st.sub)


func toggle_mute() -> void:
	muted = not muted
	AudioServer.set_bus_mute(AudioServer.get_bus_index("Master"), muted)


func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("radio") and _in_car:
		next_station()
	elif e.is_action_pressed("mute"):
		toggle_mute()
		if Game.gameplay:
			Game.gameplay.message.emit("ปิดเสียง (กด M เพื่อเปิด)" if muted else "เปิดเสียงแล้ว", Color("#ffd23f"))



func _process(dt: float) -> void:
	_radio_clock += dt
	var p = Game.player
	if p == null or not is_instance_valid(p) or not p.is_inside_tree():
		if _world:
			_world = false
			_stop_world()
		return
	_world = true
	var car: Car = p.vehicle
	var radio_on:= car != null and not car.wrecked
	if radio_on != _in_car:
		_in_car = radio_on
		if radio_on:
			_start_station(station >= 0)
		else:
			_radio.stop()
	_update_player_car(car, dt)
	_scan_t -= dt
	if _scan_t <= 0.0:
		_scan_t = 0.3
		_scan_cars(p.global_position, car)
	_update_voices(_sirens, _siren_cars, _siren_next, _siren_gain, dt, 0.0, false)
	_update_voices(_traffic, _traffic_cars, _traffic_next, _traffic_gain, dt, -6.0, true)
	_update_ambience(p.global_position, car != null, dt)


func _stop_world() -> void:

	for q in [_engine, _skid, _radio, _ocean, _day, _night]:
		q.stop()
	for v in _sirens + _traffic:
		v.stop()
	for a in [_siren_cars, _siren_next, _traffic_cars, _traffic_next]:
		a.fill(null)
	_siren_gain.fill(0.0)
	_traffic_gain.fill(0.0)
	_in_car = false


func _update_player_car(car: Car, dt: float) -> void:
	if car == null or car.wrecked:
		if _engine.playing:
			_engine.stop()
		if _skid.playing:
			_skid.stop()
		return
	var sp:= absf(car.speed)
	var thr:= absf(Input.get_axis("move_back", "move_forward"))
	var base: float = ENGINE_PITCH.get(car.kind, 1.0)
	var want:= base * (0.8 + clampf(sp / 36.0, 0.0, 1.0) * 2.3 + thr * 0.12)
	_engine.pitch_scale = lerpf(_engine.pitch_scale, want, minf(1.0, dt * 5.0))
	_engine.volume_db = lerpf(-14.0, -7.0, clampf(thr * 0.5 + sp / 30.0, 0.0, 1.0))
	_engine.global_position = car.global_position + Vector3.UP * 0.6
	if not _engine.playing:
		_engine.play()

	var lat:= sp * sp * absf(tan(car.steer)) / Car.WHEELBASE
	var slip:= clampf((lat - 14.0) / 16.0, 0.0, 1.0)
	if Input.is_action_pressed("jump") and sp > 7.0:
		slip = maxf(slip, clampf(sp / 20.0, 0.4, 1.0))
	_skid.global_position = car.global_position
	if slip > 0.05:
		_skid.volume_db = linear_to_db(slip) - 8.0
		_skid.pitch_scale = 0.9 + slip * 0.2
		if not _skid.playing:
			_skid.play()
	elif _skid.playing:
		_skid.stop()


func _scan_cars(pos: Vector3, own: Car) -> void:


	var police:= []
	var traffic:= []
	for c in Game.cars:
		if not is_instance_valid(c) or c == own or c.wrecked:
			continue
		var d: float = c.global_position.distance_to(pos)
		if c.pursuit and d < 300.0:
			police.append([d, c])
		elif (c.ai or c.pursuit) and absf(c.speed) > 1.0 and d < 45.0:
			traffic.append([d, c])
	police.sort_custom(func(a, b): return a[0] < b[0])
	traffic.sort_custom(func(a, b): return a[0] < b[0])
	_assign(_siren_cars, _siren_next, police)
	_assign(_traffic_cars, _traffic_next, traffic)


func _assign(cars: Array, nexts: Array, ranked: Array) -> void:



	var n:= cars.size()
	var limit: float = ranked[n - 1][0] * 1.2 if ranked.size() >= n else INF
	var kept:= []
	for c in cars:
		if c == null or not is_instance_valid(c):
			continue
		for e in ranked:
			if e[1] == c and e[0] <= limit:
				kept.append(c)
				break
	var fresh:= []
	for e in ranked:
		if kept.size() + fresh.size() >= n:
			break
		if not (e[1] in kept):
			fresh.append(e[1])
	for i in n:
		var c = cars[i]
		if c != null and is_instance_valid(c) and c in kept:
			nexts[i] = c
		else:
			nexts[i] = fresh.pop_front() if not fresh.is_empty() else null


func _update_voices(voices: Array, cars: Array, nexts: Array, gains: Array, dt: float, base_db: float,
		engine: bool) -> void:
	for i in voices.size():
		var p: AudioStreamPlayer3D = voices[i]

		var alive: bool = _voiced(cars[i], engine)
		if not alive or cars[i] != nexts[i]:

			gains[i] = move_toward(gains[i], 0.0, dt / FADE)
			if gains[i] <= 0.0:
				var nx = nexts[i]
				cars[i] = nx if _voiced(nx, engine) else null
				if cars[i] != null:
					p.play(randf() * p.stream.get_length() * 0.9)
				elif p.playing:
					p.stop()
		else:
			gains[i] = move_toward(gains[i], 1.0, dt / FADE)
		var c = cars[i]
		if c != null and is_instance_valid(c):
			p.global_position = c.global_position + Vector3.UP * (0.5 if engine else 1.4)
			if engine:
				var base: float = ENGINE_PITCH.get(c.kind, 1.0)
				p.pitch_scale = lerpf(p.pitch_scale, base * (0.8 + absf(c.speed) / 36.0 * 2.3), minf(1.0, dt * 4.0))
		p.volume_db = base_db + linear_to_db(maxf(gains[i], 0.0001))


func _voiced(c, engine: bool) -> bool:
	return c != null and is_instance_valid(c) and not c.wrecked and (engine or c.pursuit)


func _update_ambience(pos: Vector3, in_car: bool, dt: float) -> void:
	var muffle:= -6.0 if in_car else 0.0
	var shore:= City.BEACH_X + 60.0
	var d:= maxf(0.0, shore - pos.x)
	var ocean_db:= lerpf(-2.0, -42.0, clampf((d - 25.0) / 230.0, 0.0, 1.0)) + muffle + OCEAN_TRIM
	var night:= clampf(Game.night, 0.0, 1.0)
	var city:= lerpf(1.0, 0.45, clampf(1.0 - (d - 20.0) / 120.0, 0.0, 1.0))
	var k:= minf(1.0, dt * 2.0)
	_fade(_ocean, ocean_db, k)
	_fade(_day, linear_to_db(maxf(0.001, (1.0 - night) * city)) - 3.0 + muffle + DAY_TRIM, k)
	_fade(_night, linear_to_db(maxf(0.001, night * city)) - 3.0 + muffle + NIGHT_TRIM, k)


func _fade(p: AudioStreamPlayer, db: float, k: float) -> void:


	if not p.playing:
		p.volume_db = -60.0
		p.play(randf() * 10.0)
	p.volume_db = linear_to_db(maxf(1.0e-06, lerpf(db_to_linear(p.volume_db), db_to_linear(db), k)))
