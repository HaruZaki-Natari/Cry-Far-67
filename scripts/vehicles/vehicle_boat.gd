extends CharacterBody3D

var driver: Node3D = null
var world_mgr: Node = null
var audio_mgr: Node = null

var steer_input: float = 0.0
var throttle_input: float = 0.0
var _speed: float = 0.0
var _chase_cam: Camera3D

func _ready() -> void:
	add_to_group("vehicle")
	set_meta("interact_type", "vehicle")
	set_meta("interact_hold", 0.30)
	set_meta("interact_prompt", "ขับเรือยนต์ในทะเลสาบ")
	_build_boat()

func _build_boat() -> void:
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.8, 0.9, 4.2)
	cs.shape = box
	cs.position = Vector3(0, 0.45, 0)
	add_child(cs)

	var hull_mat := StandardMaterial3D.new()
	hull_mat.albedo_color = Color(0.84, 0.86, 0.88)
	var stripe_mat := StandardMaterial3D.new()
	stripe_mat.albedo_color = Color(0.15, 0.48, 0.82)
	var motor_mat := StandardMaterial3D.new()
	motor_mat.albedo_color = Color(0.18, 0.19, 0.21)

	var hull := MeshInstance3D.new()
	var hm := BoxMesh.new(); hm.size = Vector3(1.7, 0.65, 4.0); hm.material = hull_mat
	hull.mesh = hm; hull.position = Vector3(0, 0.32, 0)
	add_child(hull)

	var stripe := MeshInstance3D.new()
	var sm := BoxMesh.new(); sm.size = Vector3(1.76, 0.22, 3.6); sm.material = stripe_mat
	stripe.mesh = sm; stripe.position = Vector3(0, 0.48, 0)
	add_child(stripe)

	var motor := MeshInstance3D.new()
	var mm := BoxMesh.new(); mm.size = Vector3(0.45, 0.72, 0.52); mm.material = motor_mat
	motor.mesh = mm; motor.position = Vector3(0, 0.55, 2.05)
	add_child(motor)

	_chase_cam = Camera3D.new()
	_chase_cam.position = Vector3(0, 2.8, 6.2)
	_chase_cam.rotation_degrees = Vector3(-16, 0, 0)
	_chase_cam.far = 180.0
	add_child(_chase_cam)

func enter_vehicle(player: Node3D) -> void:
	if driver != null:
		return
	driver = player
	player.set("in_vehicle", true)
	player.set("current_vehicle", self)
	_chase_cam.current = true
	EventBus.vehicle_state_changed.emit(true, "เรือยนต์", 0)
	EventBus.interact_prompt_changed.emit("กดโต้ตอบ: ขึ้นฝั่ง / ออกจากเรือ")

func exit_vehicle(player: Node3D) -> void:
	if driver != player:
		return
	driver = null
	throttle_input = 0.0
	steer_input = 0.0
	player.set("in_vehicle", false)
	player.set("current_vehicle", null)
	player.global_position = global_position + Vector3(0, 1.3, 0)
	_chase_cam.current = false
	if audio_mgr:
		audio_mgr.engine_rpm = 0.0
	EventBus.vehicle_state_changed.emit(false, "", 0)
	EventBus.interact_prompt_changed.emit("")

func set_drive_controls(throttle: float, steer: float) -> void:
	throttle_input = clampf(throttle, -1.0, 1.0)
	steer_input = clampf(steer, -1.0, 1.0)

func _physics_process(delta: float) -> void:
	var target_y := -1.65
	if world_mgr:
		target_y = world_mgr.WATER_LEVEL + 0.15 + sin(Time.get_ticks_msec() * 0.004) * 0.05
	global_position.y = lerpf(global_position.y, target_y, delta * 8.0)

	if driver != null and is_instance_valid(driver):
		var kb := Input.get_vector("move_left", "move_right", "move_forward", "move_backward")
		if kb.length() > 0.05:
			throttle_input = -kb.y
			steer_input = -kb.x

		if absf(throttle_input) > 0.05:
			_speed = lerpf(_speed, throttle_input * 12.5, delta * 2.2)
		else:
			_speed = lerpf(_speed, 0.0, delta * 1.4)

		rotation.y += steer_input * 1.45 * delta * clampf(absf(_speed) / 5.0 + 0.3, 0.3, 1.0)
		var fwd := -global_transform.basis.z
		var next_x := global_position.x + fwd.x * _speed * delta
		var next_z := global_position.z + fwd.z * _speed * delta
		if world_mgr and world_mgr.get_water_depth(next_x, next_z) > 0.28:
			global_position.x = next_x
			global_position.z = next_z
		else:
			_speed *= 0.2

		if audio_mgr:
			audio_mgr.engine_rpm = clampf(0.16 + absf(_speed) / 12.5 * 0.78, 0.16, 0.95)
		EventBus.vehicle_state_changed.emit(true, "เรือยนต์", roundi(absf(_speed) * 3.6))
