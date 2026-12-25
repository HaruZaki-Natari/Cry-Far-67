extends CharacterBody3D

var driver: Node3D = null
var world_mgr: Node = null
var audio_mgr: Node = null

var steer_input: float = 0.0 # -1..1
var throttle_input: float = 0.0 # -1..1
var _speed: float = 0.0
var _cam_pivot: Node3D
var _chase_cam: Camera3D
var _wheels: Array[MeshInstance3D] = []

func _ready() -> void:
	add_to_group("vehicle")
	set_meta("interact_type", "vehicle")
	set_meta("interact_hold", 0.30)
	set_meta("interact_prompt", "ขับรถจี๊ปออฟโรด")
	_build_jeep()

func _build_jeep() -> void:
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.1, 1.35, 4.1)
	cs.shape = box
	cs.position = Vector3(0, 0.85, 0)
	add_child(cs)

	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = Color(0.24, 0.34, 0.22)
	var trim_mat := StandardMaterial3D.new()
	trim_mat.albedo_color = Color(0.14, 0.14, 0.15)
	var glass_mat := StandardMaterial3D.new()
	glass_mat.albedo_color = Color(0.35, 0.52, 0.65, 0.72)
	glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	var hull := MeshInstance3D.new()
	var hm := BoxMesh.new(); hm.size = Vector3(2.0, 0.75, 4.0); hm.material = body_mat
	hull.mesh = hm; hull.position = Vector3(0, 0.65, 0)
	add_child(hull)

	var cab := MeshInstance3D.new()
	var cm := BoxMesh.new(); cm.size = Vector3(1.8, 0.65, 1.7); cm.material = trim_mat
	cab.mesh = cm; cab.position = Vector3(0, 1.35, 0.25)
	add_child(cab)

	var wind := MeshInstance3D.new()
	var wm := BoxMesh.new(); wm.size = Vector3(1.68, 0.5, 0.08); wm.material = glass_mat
	wind.mesh = wm; wind.position = Vector3(0, 1.28, -0.58)
	add_child(wind)

	var wheel_m := CylinderMesh.new()
	wheel_m.top_radius = 0.42; wheel_m.bottom_radius = 0.42; wheel_m.height = 0.32; wheel_m.radial_segments = 12
	wheel_m.material = trim_mat
	for wx in [-1.05, 1.05]:
		for wz in [-1.35, 1.35]:
			var w := MeshInstance3D.new()
			w.mesh = wheel_m
			w.rotation_degrees = Vector3(0, 0, 90)
			w.position = Vector3(wx, 0.42, wz)
			add_child(w)
			_wheels.append(w)

	_cam_pivot = Node3D.new()
	_cam_pivot.position = Vector3(0, 1.9, 0)
	add_child(_cam_pivot)

	_chase_cam = Camera3D.new()
	_chase_cam.position = Vector3(0, 2.2, 6.4)
	_chase_cam.rotation_degrees = Vector3(-14, 0, 0)
	_chase_cam.far = 180.0
	_cam_pivot.add_child(_chase_cam)

func enter_vehicle(player: Node3D) -> void:
	if driver != null:
		return
	driver = player
	player.set("in_vehicle", true)
	player.set("current_vehicle", self)
	_chase_cam.current = true
	EventBus.vehicle_state_changed.emit(true, "รถจี๊ป", 0)
	EventBus.interact_prompt_changed.emit("กดโต้ตอบ: ลงจากรถ")

func exit_vehicle(player: Node3D) -> void:
	if driver != player:
		return
	driver = null
	throttle_input = 0.0
	steer_input = 0.0
	player.set("in_vehicle", false)
	player.set("current_vehicle", null)
	player.global_position = global_position + (-global_transform.basis.x * 2.4) + Vector3(0, 0.5, 0)
	_chase_cam.current = false
	if audio_mgr:
		audio_mgr.engine_rpm = 0.0
	EventBus.vehicle_state_changed.emit(false, "", 0)
	EventBus.interact_prompt_changed.emit("")

func set_drive_controls(throttle: float, steer: float) -> void:
	throttle_input = clampf(throttle, -1.0, 1.0)
	steer_input = clampf(steer, -1.0, 1.0)

func _physics_process(delta: float) -> void:
	if driver != null and is_instance_valid(driver):
		# Keyboard fallback
		var kb := Input.get_vector("move_left", "move_right", "move_forward", "move_backward")
		if kb.length() > 0.05:
			throttle_input = -kb.y
			steer_input = -kb.x

		var max_spd := 18.0
		var accel := 12.0 if throttle_input > 0.0 else 9.0
		if absf(throttle_input) > 0.05:
			_speed = lerpf(_speed, throttle_input * max_spd, delta * accel * 0.25)
		else:
			_speed = lerpf(_speed, 0.0, delta * 2.8)

		if absf(_speed) > 0.5:
			var steer_dir := 1.0 if _speed >= 0.0 else -1.0
			rotation.y += steer_input * steer_dir * 1.9 * delta * clampf(absf(_speed) / 7.0, 0.3, 1.0)

		var fwd := -global_transform.basis.z
		velocity.x = fwd.x * _speed
		velocity.z = fwd.z * _speed
		if audio_mgr:
			audio_mgr.engine_rpm = clampf(0.18 + absf(_speed) / 18.0 * 0.82, 0.18, 1.0)
		EventBus.vehicle_state_changed.emit(true, "รถจี๊ป", roundi(absf(_speed) * 3.6))

		# Check water sink
		if world_mgr and world_mgr.get_water_depth(global_position.x, global_position.z) > 1.25:
			EventBus.toast_message.emit("รถจี๊ปตกน้ำลึก! เครื่องดับ", Color(1.0, 0.45, 0.2))
			exit_vehicle(driver)

		# Roadkill check
		if absf(_speed) > 7.5:
			for e in get_tree().get_nodes_in_group("enemy"):
				if is_instance_valid(e) and e.get("alive") and e.global_position.distance_to(global_position) < 2.4:
					e.take_damage(120.0, global_position, false)
					PoolManager.spawn_blood(e.global_position + Vector3(0, 1, 0), Vector3.UP, 5)
	else:
		_speed = lerpf(_speed, 0.0, delta * 4.0)
		velocity.x = lerpf(velocity.x, 0.0, delta * 5.0)
		velocity.z = lerpf(velocity.z, 0.0, delta * 5.0)

	if not is_on_floor():
		velocity.y -= 18.0 * delta
	move_and_slide()
	global_position.x = clampf(global_position.x, -186.0, 186.0)
	global_position.z = clampf(global_position.z, -186.0, 186.0)

	for w in _wheels:
		w.rotate_x(-_speed * delta * 1.4)
