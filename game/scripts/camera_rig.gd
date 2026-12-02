class_name CameraRig
extends Node3D


var target: Node3D
var yaw:= 0.0
var pitch:= -0.22
var dist_foot:= 4.2
var dist_car:= 8.5
var spring: SpringArm3D
var camera: Camera3D
var _mouse_idle:= 10.0
var recoil:= 0.0


func _ready() -> void:
	# moved every rendered frame -> must not be physics-interpolated itself
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	spring = SpringArm3D.new()
	spring.collision_mask = 1
	spring.margin = 0.25
	var sph:= SphereShape3D.new()
	sph.radius = 0.25
	spring.shape = sph
	spring.spring_length = dist_foot
	add_child(spring)
	camera = Camera3D.new()
	camera.fov = 70
	camera.far = 2500
	camera.current = true
	spring.add_child(camera)

	if not OS.has_feature("web"):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:

		yaw -= e.screen_relative.x * 0.0035
		pitch = clampf(pitch - e.screen_relative.y * 0.0035, -1.25, 0.45)
		_mouse_idle = 0.0
	elif e is InputEventMouseButton and e.pressed:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP:
			dist_foot = maxf(2.0, dist_foot - 0.4)
			dist_car = maxf(5.0, dist_car - 0.6)
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			dist_foot = minf(12.0, dist_foot + 0.4)
			dist_car = minf(18.0, dist_car + 0.6)
		elif Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif e.is_action_pressed("toggle_mouse"):


		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func kick(a: float) -> void:


	recoil = minf(recoil + a, 0.15)
	yaw += randf_range(-a, a) * 0.3


func _process(dt: float) -> void:
	if target == null:
		return
	var car:= target as Car
	# follow the interpolated (render-time) position so the view stays smooth on 120/144 Hz screens
	var tpos:= target.get_global_transform_interpolated().origin if target.is_inside_tree() else target.global_position
	var want_pos:= tpos + Vector3.UP * (1.9 if car else 1.55)
	global_position = global_position.lerp(want_pos, 1.0 - exp(-(10.0 if car else 18.0) * dt))
	_mouse_idle += dt
	if car and _mouse_idle > 1.5 and absf(car.speed) > 2.0:
		var car_yaw:= car.global_rotation.y + (PI if car.speed < 0 else 0.0)
		yaw = lerp_angle(yaw, car_yaw, 2.0 * dt)
		pitch = lerpf(pitch, -0.18, 1.5 * dt)
	recoil = lerpf(recoil, 0.0, 1.0 - exp(-7.0 * dt))
	rotation = Vector3(pitch + recoil, yaw, 0)


	var aim:= target is Player and (target as Player).aiming
	spring.position = spring.position.lerp(Vector3(0.65, 0.12, 0.0) if aim else Vector3.ZERO, 1.0 - exp(-12.0 * dt))
	var want_len:= minf(dist_foot, 2.6) if aim else (dist_car if car else dist_foot)
	spring.spring_length = lerpf(spring.spring_length, want_len, (8.0 if aim else 4.0) * dt)
	if car:
		camera.fov = lerpf(camera.fov, 70.0 + clampf(absf(car.speed) - 10.0, 0.0, 25.0) * 0.6, 2.0 * dt)
	else:
		camera.fov = lerpf(camera.fov, 70.0, 2.0 * dt)
