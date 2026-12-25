extends CharacterBody3D
class_name PlayerController

const STAND_HEIGHT: float = 1.80
const CROUCH_HEIGHT: float = 1.15
const BODY_RADIUS: float = 0.35

@onready var head: Node3D = $Head
@onready var camera: Camera3D = $Head/Camera3D
@onready var collision_shape: CollisionShape3D = $CollisionShape3D
@onready var stand_check_ray: RayCast3D = $StandCheckRay
@onready var shadow_ray: RayCast3D = $ShadowRay
@onready var blob_shadow: MeshInstance3D = $BlobShadow

var hp: float = 100.0
var max_hp: float = 100.0
var stamina: float = Config.STAMINA_MAX
var max_stamina: float = Config.STAMINA_MAX

var is_crouching: bool = false
var is_sprinting: bool = false
var _sprint_requested: bool = false
var _crouch_requested: bool = false
var _exhausted: bool = false

var _yaw: float = 0.0
var _pitch: float = 0.0
var _coyote_timer: float = 0.0
var _jump_buffer_timer: float = 0.0
var _was_on_floor: bool = true
var _air_peak_y: float = 0.0

var _touch_move: Vector2 = Vector2.ZERO
var _spawn_position: Vector3 = Vector3(0.0, 0.5, 10.0)
var _blob_mat: StandardMaterial3D = null
var _step_distance_accum: float = 0.0
var _step_index: int = 0
var _blob_shadow_enabled: bool = true


func _ready() -> void:
	_spawn_position = global_position
	camera.fov = Config.CAM_FOV_BASE
	camera.far = 180.0
	_setup_blob_shadow()
	_apply_capsule_height(STAND_HEIGHT)
	head.position.y = Config.CAM_HEIGHT_STAND
	EventBus.graphics_tier_changed.connect(_on_graphics_tier_changed)
	_blob_shadow_enabled = bool(Config.get_active_preset().get("blob_shadow", true))
	EventBus.player_hp_changed.emit(hp, max_hp)
	EventBus.player_stamina_changed.emit(stamina, max_stamina)


func _physics_process(delta: float) -> void:
	_update_crouch_state()
	_update_timers(delta)
	_update_movement(delta)
	_update_footsteps(delta)
	_update_fall_damage()
	_update_camera_height(delta)
	_update_blob_shadow()


func set_touch_move(move_vec: Vector2) -> void:
	_touch_move = move_vec.limit_length(1.0)


func add_look_delta(delta_rad: Vector2) -> void:
	_yaw -= delta_rad.x
	_pitch = clampf(_pitch - delta_rad.y, deg_to_rad(-82.0), deg_to_rad(82.0))
	rotation.y = _yaw
	head.rotation.x = _pitch


func request_jump() -> void:
	_jump_buffer_timer = Config.JUMP_BUFFER_TIME


func toggle_crouch() -> void:
	set_crouch(not _crouch_requested)


func set_crouch(active: bool) -> void:
	_crouch_requested = active
	if active:
		_sprint_requested = false


func toggle_sprint() -> void:
	set_sprint(not _sprint_requested)


func set_sprint(active: bool) -> void:
	_sprint_requested = active
	if active and is_crouching:
		_crouch_requested = false


func apply_damage(amount: float, source_type: String = "generic") -> void:
	if amount <= 0.0:
		return
	hp = maxf(0.0, hp - amount)
	EventBus.player_hp_changed.emit(hp, max_hp)
	EventBus.player_damaged.emit(amount, source_type)
	Config.trigger_haptic(Config.HAPTIC_DAMAGE_MS)
	if hp <= 0.0:
		_respawn_demo()


func get_save_snapshot() -> Dictionary:
	return {
		"position": [global_position.x, global_position.y, global_position.z],
		"yaw": _yaw,
		"pitch": _pitch,
		"hp": hp,
		"stamina": stamina,
		"crouching": is_crouching,
	}


func _update_timers(delta: float) -> void:
	if is_on_floor():
		_coyote_timer = Config.COYOTE_TIME
	else:
		_coyote_timer = maxf(0.0, _coyote_timer - delta)

	if _jump_buffer_timer > 0.0:
		_jump_buffer_timer = maxf(0.0, _jump_buffer_timer - delta)


func _update_crouch_state() -> void:
	var next_crouch: bool = _crouch_requested or Input.is_action_pressed("crouch")
	if not next_crouch and is_crouching:
		stand_check_ray.force_raycast_update()
		if stand_check_ray.is_colliding():
			next_crouch = true

	if next_crouch != is_crouching:
		is_crouching = next_crouch
		_apply_capsule_height(CROUCH_HEIGHT if is_crouching else STAND_HEIGHT)
		EventBus.player_crouch_changed.emit(is_crouching)


func _update_movement(delta: float) -> void:
	var key_input: Vector2 = Input.get_vector("move_left", "move_right", "move_forward", "move_backward")
	var move_input: Vector2 = _touch_move
	if key_input.length_squared() > move_input.length_squared():
		move_input = key_input

	var wants_sprint: bool = (_sprint_requested or Input.is_action_pressed("sprint")) and not is_crouching and move_input.length() > 0.15
	if _exhausted and stamina >= Config.STAMINA_SPRINT_MIN_RESUME:
		_exhausted = false

	var active_sprint: bool = wants_sprint and not _exhausted and stamina > 0.0
	if active_sprint:
		stamina = maxf(0.0, stamina - Config.STAMINA_SPRINT_DRAIN * delta)
		if stamina <= 0.0:
			_exhausted = true
			active_sprint = false
			_sprint_requested = false
	else:
		stamina = minf(max_stamina, stamina + Config.STAMINA_REGEN_RATE * delta)

	if active_sprint != is_sprinting:
		is_sprinting = active_sprint
		EventBus.player_sprint_changed.emit(is_sprinting)

	EventBus.player_stamina_changed.emit(stamina, max_stamina)

	var target_speed: float = Config.WALK_SPEED
	if is_crouching:
		target_speed = Config.CROUCH_SPEED
	elif is_sprinting:
		target_speed = Config.SPRINT_SPEED

	var forward_dir: Vector3 = -global_transform.basis.z
	var right_dir: Vector3 = global_transform.basis.x
	var move_dir: Vector3 = (right_dir * move_input.x + forward_dir * -move_input.y)
	if move_dir.length() > 1.0:
		move_dir = move_dir.normalized()

	var accel: float = 16.0 if is_on_floor() else 6.0
	velocity.x = lerpf(velocity.x, move_dir.x * target_speed, clampf(accel * delta, 0.0, 1.0))
	velocity.z = lerpf(velocity.z, move_dir.z * target_speed, clampf(accel * delta, 0.0, 1.0))

	if Input.is_action_just_pressed("jump"):
		request_jump()

	if _jump_buffer_timer > 0.0 and _coyote_timer > 0.0:
		velocity.y = Config.get_jump_velocity()
		_jump_buffer_timer = 0.0
		_coyote_timer = 0.0
		_air_peak_y = global_position.y
	elif not is_on_floor():
		velocity.y -= Config.GRAVITY * delta
	elif velocity.y < 0.0:
		velocity.y = -0.1

	move_and_slide()


func _update_fall_damage() -> void:
	var on_floor_now: bool = is_on_floor()
	if not on_floor_now:
		if _was_on_floor:
			_air_peak_y = global_position.y
		else:
			_air_peak_y = maxf(_air_peak_y, global_position.y)
	elif not _was_on_floor:
		var fall_distance: float = _air_peak_y - global_position.y
		if fall_distance > Config.FALL_SAFE_HEIGHT:
			var damage: float = (fall_distance - Config.FALL_SAFE_HEIGHT) * Config.FALL_DAMAGE_PER_METER
			apply_damage(damage, "fall")
	_was_on_floor = on_floor_now


func _update_camera_height(delta: float) -> void:
	var target_cam_y: float = Config.CAM_HEIGHT_CROUCH if is_crouching else Config.CAM_HEIGHT_STAND
	head.position.y = lerpf(head.position.y, target_cam_y, clampf(12.0 * delta, 0.0, 1.0))


func _apply_capsule_height(height_val: float) -> void:
	var cap: CapsuleShape3D = collision_shape.shape as CapsuleShape3D
	if cap != null:
		cap.radius = BODY_RADIUS
		cap.height = height_val
		collision_shape.position.y = height_val * 0.5


func _setup_blob_shadow() -> void:
	var img: Image = Image.create(64, 64, false, Image.FORMAT_RGBA8)
	var center: Vector2 = Vector2(31.5, 31.5)
	for y in range(64):
		for x in range(64):
			var dist: float = Vector2(float(x), float(y)).distance_to(center) / 31.5
			var alpha: float = clampf(1.0 - dist, 0.0, 1.0)
			alpha = alpha * alpha * 0.48
			img.set_pixel(x, y, Color(0.02, 0.02, 0.03, alpha))
	var tex: ImageTexture = ImageTexture.create_from_image(img)

	_blob_mat = StandardMaterial3D.new()
	_blob_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_blob_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_blob_mat.no_depth_test = false
	_blob_mat.albedo_texture = tex

	blob_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	blob_shadow.material_override = _blob_mat


func _on_graphics_tier_changed(_tier: String, _is_auto: bool, preset: Dictionary) -> void:
	_blob_shadow_enabled = bool(preset.get("blob_shadow", true))
	if not _blob_shadow_enabled:
		blob_shadow.visible = false


func _update_blob_shadow() -> void:
	if not _blob_shadow_enabled:
		blob_shadow.visible = false
		return
	shadow_ray.force_raycast_update()
	if shadow_ray.is_colliding():
		var hit_pos: Vector3 = shadow_ray.get_collision_point()
		var dist: float = maxf(0.0, global_position.y - hit_pos.y)
		blob_shadow.visible = true
		blob_shadow.global_position = Vector3(global_position.x, hit_pos.y + 0.025, global_position.z)
		var s: float = clampf(1.0 - dist * 0.08, 0.45, 1.0)
		blob_shadow.scale = Vector3(s, 1.0, s)
		if _blob_mat != null:
			_blob_mat.albedo_color = Color(1.0, 1.0, 1.0, clampf(1.0 - dist * 0.12, 0.25, 1.0))
	else:
		blob_shadow.visible = false


func set_spawn_position(pos: Vector3) -> void:
	_spawn_position = pos
	global_position = pos
	_air_peak_y = pos.y


func _update_footsteps(delta: float) -> void:
	if not is_on_floor():
		return
	var horiz_speed: float = Vector2(velocity.x, velocity.z).length()
	if horiz_speed < 0.75:
		_step_distance_accum = 0.0
		return
	var stride: float = 1.65
	if is_crouching:
		stride = 1.15
	elif is_sprinting:
		stride = 2.05
	_step_distance_accum += horiz_speed * delta
	if _step_distance_accum >= stride:
		_step_distance_accum -= stride
		EventBus.player_footstep.emit(_step_index, is_sprinting, is_crouching)
		_step_index = (_step_index + 1) % 4


func _respawn_demo() -> void:
	hp = max_hp
	stamina = max_stamina
	velocity = Vector3.ZERO
	global_position = _spawn_position
	_air_peak_y = _spawn_position.y
	EventBus.player_hp_changed.emit(hp, max_hp)
	EventBus.player_stamina_changed.emit(stamina, max_stamina)
