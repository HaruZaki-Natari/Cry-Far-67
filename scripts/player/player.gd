extends CharacterBody3D

const WEAPONS := [
	{"id": "spear", "name": "หอกดึกดำบรรพ์", "dmg": 48.0, "mag_size": 0, "rate": 0.52, "noise": 4.0, "range": 2.9, "auto": false},
	{"id": "bow", "name": "ธนูดึกดำบรรพ์", "dmg": 78.0, "mag_size": 1, "rate": 0.65, "noise": 6.0, "range": 85.0, "auto": false},
	{"id": "pistol", "name": "ปืนพกเก็บเสียง", "dmg": 34.0, "mag_size": 12, "rate": 0.22, "noise": 10.0, "range": 75.0, "auto": false},
	{"id": "rifle", "name": "ไรเฟิลจู่โจม", "dmg": 28.0, "mag_size": 30, "rate": 0.11, "noise": 45.0, "range": 95.0, "auto": true},
	{"id": "shotgun", "name": "ลูกซองจู่โจม", "dmg": 18.0, "mag_size": 6, "rate": 0.72, "noise": 52.0, "range": 38.0, "auto": false}
]

@onready var head: Node3D = $Head
@onready var camera: Camera3D = $Head/Camera3D
@onready var viewmodel: Node3D = $Head/Camera3D/ViewModel
@onready var blob_shadow: MeshInstance3D = $BlobShadow
@onready var col_shape: CollisionShape3D = $CollisionShape3D

var world_mgr: Node = null
var fire_mgr: Node = null
var audio_mgr: Node = null

# Movement & Survival stats
var hp: float = 100.0
var max_hp: float = 100.0
var stamina: float = 100.0
var max_stamina: float = 100.0
var oxygen: float = 25.0
var max_oxygen: float = 25.0
var bleeding: bool = false
var alive: bool = true

var is_crouching: bool = false
var is_sprinting: bool = false
var is_ads: bool = false
var in_vehicle: bool = false
var current_vehicle: Node = null
var stealth_in_bush: bool = false

var _yaw: float = 0.0
var _pitch: float = 0.0
var _coyote_timer: float = 0.0
var _jump_buffer: float = 0.0
var _air_peak_y: float = 0.0
var _was_on_floor: bool = true
var _step_dist: float = 0.0
var _bleed_tick: float = 0.0
var _stamina_regen_delay: float = 0.0

# Virtual touch inputs
var move_input: Vector2 = Vector2.ZERO
var look_delta: Vector2 = Vector2.ZERO
var fire_held: bool = false

# Weapons & Ammo
var weapon_idx: int = 0
var rifle_auto: bool = true
var _fire_cd: float = 0.0
var _reloading: bool = false
var _reload_timer: float = 0.0
var _bow_charge: float = 0.0
var _bow_drawing: bool = false

var mag_ammo: Dictionary = {"bow": 1, "pistol": 12, "rifle": 30, "shotgun": 6}
var reserve_ammo: Dictionary = {"bow": 14, "pistol": 48, "rifle": 90, "shotgun": 24}

# Inventory & Crafting
var inventory: Dictionary = {
	"scrap": 12,
	"raw_meat": 1,
	"cooked_meat": 1,
	"hide": 2,
	"medkits": 2,
	"molotovs": 2,
	"leather_armor": false,
	"ammo_pouch": false
}

# Progression via Actions (NO LEVELS!)
var mastery: Dictionary = {
	"kills": 0,
	"takedowns": 0,
	"headshots": 0,
	"hunts": 0,
	"outposts": 0,
	"reputation": 0
}

var _current_interact_target: Node = null
var _interact_prompt_text: String = ""
var _interact_hold_duration: float = 0.0
var _interact_hold_timer: float = 0.0
var _interact_held: bool = false
var _interact_fired: bool = false
var _ui_blocked: bool = false
var _stats_emit_cd: float = 0.0

func _ready() -> void:
	add_to_group("player")
	add_to_group("damageable")
	add_to_group("flammable_actor")
	EventBus.settings_toggled.connect(func(o): _ui_blocked = o)
	EventBus.map_toggled.connect(func(o): _ui_blocked = o)
	EventBus.wheel_toggled.connect(func(o): _ui_blocked = o)
	EventBus.armory_toggled.connect(func(o): _ui_blocked = o)
	call_deferred("select_weapon", 2)
	call_deferred("_emit_all_ui")

func _emit_all_ui() -> void:
	_emit_stats()
	_emit_weapon()
	EventBus.inventory_changed.emit(inventory)
	EventBus.mastery_changed.emit(mastery)

func _physics_process(delta: float) -> void:
	if not alive:
		return

	if in_vehicle and is_instance_valid(current_vehicle):
		camera.current = false
		viewmodel.visible = false
		global_position = current_vehicle.global_position + Vector3(0, 1.5, 0)
		return
	else:
		camera.current = true
		viewmodel.visible = true

	if _ui_blocked:
		fire_held = false
		return

	_handle_keyboard_fallback()
	_process_look(delta)
	_process_movement(delta)
	_process_survival(delta)
	_process_weapons(delta)
	_update_interaction_scan(delta)
	_update_blob_shadow()

	_stats_emit_cd -= delta
	if _stats_emit_cd <= 0.0:
		_stats_emit_cd = 0.1
		_emit_stats()

func _handle_keyboard_fallback() -> void:
	var kb := Input.get_vector("move_left", "move_right", "move_forward", "move_backward")
	if kb.length() > 0.05:
		move_input = kb
	elif OS.has_feature("pc") and Input.get_connected_joypads().is_empty():
		pass
	if Input.is_action_just_pressed("jump"):
		request_jump()
	if Input.is_action_just_pressed("crouch"):
		toggle_crouch()

func add_look_delta(delta_px: Vector2) -> void:
	var sens := 0.0028 * Config.camera_sensitivity
	if is_ads:
		sens *= 0.62
	_yaw -= delta_px.x * sens
	_pitch = clampf(_pitch - delta_px.y * sens, deg_to_rad(-78.0), deg_to_rad(78.0))

func _process_look(_delta: float) -> void:
	if look_delta.length_squared() > 0.0:
		add_look_delta(look_delta)
		look_delta = Vector2.ZERO
	rotation.y = _yaw
	head.rotation.x = _pitch
	var target_fov := 55.0 if is_ads else 75.0
	camera.fov = lerpf(camera.fov, target_fov, get_physics_process_delta_time() * 12.0)

func request_jump() -> void:
	if in_vehicle or not alive:
		return
	_jump_buffer = 0.12

func toggle_crouch() -> void:
	if in_vehicle or not alive:
		return
	is_crouching = not is_crouching
	if is_crouching:
		is_sprinting = false

func set_sprint(enabled: bool) -> void:
	is_sprinting = enabled and not is_crouching

func toggle_ads() -> void:
	if in_vehicle or not alive:
		return
	is_ads = not is_ads

func _process_movement(delta: float) -> void:
	var water_depth := 0.0
	if world_mgr and world_mgr.has_method("get_water_depth"):
		water_depth = world_mgr.get_water_depth(global_position.x, global_position.z)

	var swimming := water_depth > 0.65
	var wading := water_depth > 0.08 and not swimming

	# Crouch head height
	var target_head_y := 1.02 if is_crouching else 1.62
	head.position.y = lerpf(head.position.y, target_head_y, delta * 11.0)
	if col_shape and col_shape.shape is CapsuleShape3D:
		(col_shape.shape as CapsuleShape3D).height = 1.25 if is_crouching else 1.80

	var input_dir := Vector2(move_input.x, move_input.y)
	if input_dir.length() > 1.0:
		input_dir = input_dir.normalized()

	var fwd := -global_transform.basis.z
	var right := global_transform.basis.x
	var wish_dir := (right * input_dir.x + fwd * (-input_dir.y)).normalized()

	var speed := 4.2
	if is_crouching:
		speed = 1.9
	elif is_sprinting and stamina > 4.0 and input_dir.length() > 0.2:
		speed = 7.0
		stamina = maxf(0.0, stamina - 18.0 * delta)
		_stamina_regen_delay = 1.0
	if wading:
		speed *= 0.70
	elif swimming:
		speed = 3.3

	if swimming:
		var look_fwd := -camera.global_transform.basis.z
		var swim_vec := (right * input_dir.x + look_fwd * (-input_dir.y))
		if swim_vec.length() > 0.1:
			swim_vec = swim_vec.normalized() * speed
		velocity = velocity.lerp(swim_vec, delta * 6.0)
		var water_surf := -1.8 # matches WorldManager.WATER_LEVEL
		if global_position.y > water_surf - 0.35 and velocity.y > 0.0 and _pitch > -0.25:
			velocity.y = minf(velocity.y, 0.0)
		_coyote_timer = 0.0
	else:
		velocity.x = lerpf(velocity.x, wish_dir.x * speed, delta * (11.0 if is_on_floor() else 4.5))
		velocity.z = lerpf(velocity.z, wish_dir.z * speed, delta * (11.0 if is_on_floor() else 4.5))
		if is_on_floor():
			_coyote_timer = 0.12
			if not _was_on_floor:
				var fall_m := _air_peak_y - global_position.y
				if fall_m > 4.0 and water_depth < 0.5:
					take_damage((fall_m - 4.0) * 6.0, global_position, false)
			_air_peak_y = global_position.y
		else:
			_coyote_timer = maxf(0.0, _coyote_timer - delta)
			_air_peak_y = maxf(_air_peak_y, global_position.y)
			velocity.y -= 18.5 * delta

		if _jump_buffer > 0.0:
			_jump_buffer -= delta
			if _coyote_timer > 0.0 and stamina >= 10.0:
				velocity.y = 6.5 # ~1.1m jump
				_coyote_timer = 0.0
				_jump_buffer = 0.0
				stamina = maxf(0.0, stamina - 10.0)
				_stamina_regen_delay = 0.7

	_was_on_floor = is_on_floor()
	move_and_slide()

	# Keep inside 192m island bounds
	global_position.x = clampf(global_position.x, -190.0, 190.0)
	global_position.z = clampf(global_position.z, -190.0, 190.0)

	# Footsteps
	var horiz_speed := Vector2(velocity.x, velocity.z).length()
	if (is_on_floor() or wading) and horiz_speed > 0.6:
		_step_dist += horiz_speed * delta
		if _step_dist >= (1.55 if not is_crouching else 1.2):
			_step_dist = 0.0
			if audio_mgr:
				audio_mgr.play_footstep(wading or swimming)

	# Bush stealth check
	var bush_now := false
	if is_crouching and world_mgr and world_mgr.has_method("is_in_bush"):
		bush_now = world_mgr.is_in_bush(global_position)
	if bush_now != stealth_in_bush:
		stealth_in_bush = bush_now
		EventBus.stealth_changed.emit(stealth_in_bush, 0.0, 0.0)

	# Viewmodel bob & motion
	viewmodel.update_motion(delta, horiz_speed, is_ads, _reloading)

func _process_survival(delta: float) -> void:
	if _stamina_regen_delay > 0.0:
		_stamina_regen_delay -= delta
	else:
		stamina = minf(max_stamina, stamina + 16.0 * delta)

	# Underwater oxygen check
	var head_y := head.global_position.y
	if head_y < -1.85 and world_mgr and world_mgr.get_water_depth(global_position.x, global_position.z) > 0.4:
		oxygen = maxf(0.0, oxygen - delta)
		if oxygen <= 0.0:
			take_damage(10.0 * delta, global_position, false)
	else:
		oxygen = minf(max_oxygen, oxygen + delta * 6.0)

	# Campfire audio proximity
	if audio_mgr and world_mgr:
		var dist_camp := global_position.distance_to(world_mgr.CAMPFIRE_POS)
		audio_mgr.near_campfire = clampf(1.0 - (dist_camp / 18.0), 0.0, 1.0)

	# Bleeding tick
	if bleeding:
		_bleed_tick += delta
		if _bleed_tick >= 1.2:
			_bleed_tick = 0.0
			hp = maxf(0.0, hp - 2.0)
			if hp <= 0.0:
				_die()

func _process_weapons(delta: float) -> void:
	if _fire_cd > 0.0:
		_fire_cd -= delta
	if _reloading:
		_reload_timer -= delta
		if _reload_timer <= 0.0:
			_finish_reload()
		return

	var w: Dictionary = WEAPONS[weapon_idx]
	if w["id"] == "bow":
		if fire_held and (mag_ammo["bow"] > 0 or reserve_ammo["bow"] > 0):
			_bow_drawing = true
			_bow_charge = minf(1.0, _bow_charge + delta * 1.45)
			viewmodel.set_bow_draw(_bow_charge)
		elif _bow_drawing and not fire_held:
			_bow_drawing = false
			viewmodel.set_bow_draw(0.0)
			if _fire_cd <= 0.0:
				_fire_current_weapon()
	elif fire_held and _fire_cd <= 0.0:
		_fire_current_weapon()
		if not (w["auto"] and rifle_auto):
			fire_held = false

func set_fire_pressed(pressed: bool) -> void:
	if in_vehicle or _ui_blocked or not alive:
		fire_held = false
		return
	fire_held = pressed

func select_weapon(idx: int) -> void:
	if idx < 0 or idx >= WEAPONS.size():
		return
	if _reloading:
		_reloading = false
	weapon_idx = idx
	_bow_drawing = false
	_bow_charge = 0.0
	viewmodel.set_bow_draw(0.0)
	viewmodel.set_weapon(weapon_idx)
	_emit_weapon()
	if audio_mgr:
		audio_mgr.play_ui_beep(520.0 + float(idx) * 80.0)

func cycle_weapon() -> void:
	select_weapon((weapon_idx + 1) % WEAPONS.size())

func toggle_fire_mode() -> void:
	if WEAPONS[weapon_idx]["id"] == "rifle":
		rifle_auto = not rifle_auto
		var txt := "อัตโนมัติ (AUTO)" if rifle_auto else "ยิงทีละนัด (SEMI)"
		EventBus.fire_mode_changed.emit(txt)
		EventBus.toast_message.emit("โหมดยิงไรเฟิล: " + txt, Color(0.75, 0.9, 1.0))

func start_reload() -> void:
	var wid: String = WEAPONS[weapon_idx]["id"]
	if wid == "spear" or _reloading:
		return
	var cap := int(WEAPONS[weapon_idx]["mag_size"])
	if mag_ammo.get(wid, 0) >= cap or reserve_ammo.get(wid, 0) <= 0:
		return
	_reloading = true
	_reload_timer = 1.25 if wid != "bow" else 0.45
	viewmodel.trigger_reload_anim()
	if audio_mgr:
		audio_mgr.play_ui_beep(340.0)

func _finish_reload() -> void:
	_reloading = false
	var wid: String = WEAPONS[weapon_idx]["id"]
	var cap := int(WEAPONS[weapon_idx]["mag_size"])
	var need := cap - int(mag_ammo.get(wid, 0))
	var avail := int(reserve_ammo.get(wid, 0))
	var take := mini(need, avail)
	mag_ammo[wid] = int(mag_ammo.get(wid, 0)) + take
	reserve_ammo[wid] = avail - take
	_emit_weapon()

func _fire_current_weapon() -> void:
	var w: Dictionary = WEAPONS[weapon_idx]
	var wid: String = w["id"]
	_fire_cd = float(w["rate"])

	if wid != "spear":
		if int(mag_ammo.get(wid, 0)) <= 0:
			if int(reserve_ammo.get(wid, 0)) > 0:
				start_reload()
			else:
				EventBus.toast_message.emit("กระสุนหมด! ลองใช้อาวุธอื่นหรือคราฟเพิ่ม", Color(1.0, 0.5, 0.3))
			return
		mag_ammo[wid] = int(mag_ammo[wid]) - 1
		if wid == "bow" and reserve_ammo["bow"] > 0:
			# Auto nock next arrow
			mag_ammo["bow"] = 1
			reserve_ammo["bow"] -= 1

	if audio_mgr:
		audio_mgr.play_gunshot(wid)
	viewmodel.kick(0.09 if wid == "shotgun" else 0.05)

	if wid == "pistol" or wid == "rifle" or wid == "shotgun":
		PoolManager.spawn_muzzle_flash(viewmodel.get_muzzle_world_pos())

	# Alert enemies within weapon noise radius
	_broadcast_sound(global_position, float(w["noise"]))

	# Raycast hit detection
	var pellets := 8 if wid == "shotgun" else 1
	var spread := 0.065 if wid == "shotgun" else (0.008 if is_ads else 0.024)
	if wid == "spear":
		spread = 0.0
	var dmg := float(w["dmg"])
	if wid == "bow":
		dmg = lerpf(42.0, 88.0, _bow_charge)

	var space := get_world_3d().direct_space_state
	var origin := camera.global_position
	var base_dir := -camera.global_transform.basis.z
	var cam_right := camera.global_transform.basis.x
	var cam_up := camera.global_transform.basis.y

	for _p in pellets:
		var dir := (base_dir + cam_right * randf_range(-spread, spread) + cam_up * randf_range(-spread, spread)).normalized()
		var end_pos := origin + dir * float(w["range"])
		var query := PhysicsRayQueryParameters3D.create(origin, end_pos)
		query.exclude = [get_rid()]
		var res := space.intersect_ray(query)
		var hit_point := end_pos
		if not res.is_empty():
			hit_point = res["position"]
			var col = res["collider"]
			var nrm: Vector3 = res["normal"]
			if col and is_instance_valid(col):
				if col.is_in_group("shootable_barrel") and world_mgr:
					world_mgr.explode_barrel(col, fire_mgr)
				elif col.is_in_group("alarm_panel") and world_mgr:
					world_mgr.break_alarm_panel()
				elif col.is_in_group("damageable") and col.has_method("take_damage"):
					var is_head := false
					if col.has_method("is_head_hit"):
						is_head = col.is_head_hit(hit_point)
					var dealt := dmg * (2.0 if is_head else 1.0)
					# Stealth back-takedown bonus with spear!
					if wid == "spear" and col.is_in_group("enemy") and col.has_method("can_takedown") and col.can_takedown(global_position):
						dealt = 999.0
						mastery["takedowns"] += 1
						EventBus.toast_message.emit("สังหารเงียบ! (Takedown)", Color(0.45, 0.95, 1.0))
					var killed: bool = col.take_damage(dealt, global_position, is_head)
					PoolManager.spawn_blood(hit_point, nrm, 6 if killed else 4)
					EventBus.hitmarker.emit(killed, is_head)
					if audio_mgr:
						audio_mgr.play_hitmarker(killed)
					if killed:
						if col.is_in_group("enemy"):
							mastery["kills"] += 1
							mastery["reputation"] += 35
						elif col.is_in_group("wildlife"):
							mastery["hunts"] += 1
							mastery["reputation"] += 15
						if is_head:
							mastery["headshots"] += 1
						EventBus.mastery_changed.emit(mastery)
				else:
					PoolManager.spawn_impact_puff(hit_point, nrm, 3)

		if wid != "spear":
			PoolManager.spawn_tracer(viewmodel.get_muzzle_world_pos(), hit_point)

	_emit_weapon()

func throw_rock() -> void:
	if in_vehicle or _ui_blocked or not alive:
		return
	var origin := camera.global_position
	var dir := -camera.global_transform.basis.z
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(origin, origin + dir * 18.0)
	query.exclude = [get_rid()]
	var res := space.intersect_ray(query)
	var land_pos := origin + dir * 12.0
	if not res.is_empty():
		land_pos = res["position"]
	elif world_mgr:
		land_pos.y = world_mgr.get_height_at(land_pos.x, land_pos.z)
	PoolManager.spawn_impact_puff(land_pos, Vector3.UP, 3)
	if audio_mgr:
		audio_mgr.play_footstep(false)
	for e in get_tree().get_nodes_in_group("enemy"):
		if is_instance_valid(e) and e.has_method("investigate_distraction"):
			if e.global_position.distance_to(land_pos) <= 16.0:
				e.investigate_distraction(land_pos)
	EventBus.toast_message.emit("ปาหินล่อความสนใจ!", Color(0.85, 0.85, 0.7))

func throw_molotov() -> void:
	if in_vehicle or _ui_blocked or not alive:
		return
	if int(inventory["molotovs"]) <= 0:
		EventBus.toast_message.emit("ขวดน้ำมันหมด! คราฟเพิ่มในวงล้ออาวุธ", Color(1.0, 0.6, 0.25))
		return
	inventory["molotovs"] -= 1
	EventBus.inventory_changed.emit(inventory)
	var origin := camera.global_position
	var dir := -camera.global_transform.basis.z
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(origin, origin + dir * 20.0)
	query.exclude = [get_rid()]
	var res := space.intersect_ray(query)
	var land_pos := origin + dir * 13.0
	if not res.is_empty():
		land_pos = res["position"]
	elif world_mgr:
		land_pos.y = world_mgr.get_height_at(land_pos.x, land_pos.z)
	if fire_mgr and fire_mgr.has_method("ignite_at"):
		fire_mgr.ignite_at(land_pos, 3.8)
	if audio_mgr:
		audio_mgr.play_explosion()
	PoolManager.spawn_impact_puff(land_pos, Vector3.UP, 5)
	EventBus.toast_message.emit("ปาขวดเพลิง! ไฟกำลังลาม", Color(1.0, 0.45, 0.15))

func use_heal() -> void:
	if not alive or _ui_blocked:
		return
	if int(inventory["medkits"]) > 0 and (hp < max_hp or bleeding):
		inventory["medkits"] -= 1
		hp = minf(max_hp, hp + 45.0)
		bleeding = false
		EventBus.inventory_changed.emit(inventory)
		_emit_stats()
		if audio_mgr:
			audio_mgr.play_ui_beep(820.0)
		EventBus.toast_message.emit("ฉีดยาฟื้นฟู (+45 HP, หยุดเลือด)", Color(0.35, 1.0, 0.55))
	elif int(inventory["cooked_meat"]) > 0 and hp < max_hp:
		inventory["cooked_meat"] -= 1
		hp = minf(max_hp, hp + 35.0)
		EventBus.inventory_changed.emit(inventory)
		_emit_stats()
		EventBus.toast_message.emit("กินเนื้อย่าง (+35 HP)", Color(0.6, 1.0, 0.5))
	else:
		EventBus.toast_message.emit("ไม่มียา/เนื้อย่าง หรือ HP เต็มแล้ว", Color(0.85, 0.85, 0.85))

func craft_item(recipe: String) -> void:
	match recipe:
		"arrows":
			if inventory["scrap"] >= 2:
				inventory["scrap"] -= 2
				reserve_ammo["bow"] += 6
				EventBus.toast_message.emit("คราฟลูกธนู +6 สำเร็จ", Color(0.45, 0.95, 0.6))
		"medkit":
			if inventory["scrap"] >= 3 and inventory["hide"] >= 1:
				inventory["scrap"] -= 3
				inventory["hide"] -= 1
				inventory["medkits"] += 1
				EventBus.toast_message.emit("คราฟยาฉีดฟื้นฟู +1 สำเร็จ", Color(0.45, 0.95, 0.6))
		"molotov":
			if inventory["scrap"] >= 3:
				inventory["scrap"] -= 3
				inventory["molotovs"] += 1
				EventBus.toast_message.emit("คราฟขวดเพลิง +1 สำเร็จ", Color(1.0, 0.6, 0.25))
		"cook_meat":
			if inventory["raw_meat"] >= 1:
				inventory["raw_meat"] -= 1
				inventory["cooked_meat"] += 1
				EventBus.toast_message.emit("ย่างเนื้อสำเร็จ (+1 เนื้อย่าง)", Color(1.0, 0.78, 0.35))
		"armor":
			if not inventory["leather_armor"] and inventory["hide"] >= 3:
				inventory["hide"] -= 3
				inventory["leather_armor"] = true
				EventBus.toast_message.emit("สร้างเกราะหนังสำเร็จ! (ลดดาเมจ 25%)", Color(0.4, 0.85, 1.0))
		"pouch":
			if not inventory["ammo_pouch"] and inventory["hide"] >= 2 and inventory["scrap"] >= 4:
				inventory["hide"] -= 2
				inventory["scrap"] -= 4
				inventory["ammo_pouch"] = true
				reserve_ammo["pistol"] += 24
				reserve_ammo["rifle"] += 45
				reserve_ammo["shotgun"] += 12
				EventBus.toast_message.emit("สร้างซองกระสุนใหญ่สำเร็จ! (กระสุนเพิ่ม +50%)", Color(0.4, 0.85, 1.0))
	EventBus.inventory_changed.emit(inventory)
	_emit_weapon()
	_emit_stats()

func _broadcast_sound(pos: Vector3, radius: float) -> void:
	for e in get_tree().get_nodes_in_group("enemy"):
		if is_instance_valid(e) and e.has_method("hear_sound"):
			if e.global_position.distance_to(pos) <= radius:
				e.hear_sound(pos)

func _update_interaction_scan(delta: float) -> void:
	if in_vehicle and is_instance_valid(current_vehicle):
		if _interact_held:
			_interact_hold_timer += delta
			var prog := clampf(_interact_hold_timer / 0.35, 0.0, 1.0)
			EventBus.proximity_prompt_changed.emit("ลงจากพาหนะ", prog, true)
			if prog >= 1.0 and not _interact_fired:
				_interact_fired = true
				trigger_interact()
		else:
			_interact_hold_timer = 0.0
			_interact_fired = false
			EventBus.proximity_prompt_changed.emit("ลงจากพาหนะ", 0.0, true)
		return

	var origin := camera.global_position
	var dir := -camera.global_transform.basis.z
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(origin, origin + dir * 4.0)
	query.exclude = [get_rid()]
	var res := space.intersect_ray(query)
	var target: Node = null
	var prompt := ""
	var hold_dur := 0.0
	if not res.is_empty():
		var col = res["collider"]
		if col and col.has_meta("interact_type") and str(col.get_meta("interact_type")) != "":
			target = col
			prompt = str(col.get_meta("interact_prompt", "โต้ตอบ"))
			hold_dur = float(col.get_meta("interact_hold", 0.40))
	if target != _current_interact_target:
		_current_interact_target = target
		_interact_prompt_text = prompt
		_interact_hold_duration = hold_dur
		_interact_hold_timer = 0.0
		_interact_fired = false
		EventBus.interact_prompt_changed.emit(prompt)
		EventBus.proximity_prompt_changed.emit(prompt, 0.0, hold_dur > 0.05)
	elif is_instance_valid(_current_interact_target):
		if _interact_held and not _interact_fired:
			if _interact_hold_duration <= 0.05:
				_interact_fired = true
				trigger_interact()
			else:
				_interact_hold_timer += delta
				var prog := clampf(_interact_hold_timer / _interact_hold_duration, 0.0, 1.0)
				EventBus.proximity_prompt_changed.emit(_interact_prompt_text, prog, true)
				if prog >= 1.0:
					_interact_fired = true
					trigger_interact()
		elif not _interact_held and _interact_hold_timer > 0.0:
			_interact_hold_timer = 0.0
			_interact_fired = false
			EventBus.proximity_prompt_changed.emit(_interact_prompt_text, 0.0, _interact_hold_duration > 0.05)

func set_interact_held(pressed: bool) -> void:
	if pressed:
		if not in_vehicle and not is_instance_valid(_current_interact_target):
			start_reload()
			return
		_interact_held = true
		_interact_fired = false
	else:
		_interact_held = false
		_interact_hold_timer = 0.0
		_interact_fired = false
		if in_vehicle:
			EventBus.proximity_prompt_changed.emit("ลงจากพาหนะ", 0.0, true)
		elif is_instance_valid(_current_interact_target):
			EventBus.proximity_prompt_changed.emit(_interact_prompt_text, 0.0, _interact_hold_duration > 0.05)

func quick_melee() -> void:
	if in_vehicle or _ui_blocked or not alive:
		return
	var prev_idx := weapon_idx
	weapon_idx = 0
	_fire_current_weapon()
	weapon_idx = prev_idx
	viewmodel.set_weapon(weapon_idx)
	_emit_weapon()

func buy_armory_item(item_id: String) -> void:
	match item_id:
		"refill_all":
			if inventory["scrap"] >= 4:
				inventory["scrap"] -= 4
				reserve_ammo["bow"] += 10
				reserve_ammo["pistol"] += 24
				reserve_ammo["rifle"] += 45
				reserve_ammo["shotgun"] += 12
				EventBus.toast_message.emit("เติมกระสุนทุกชนิดจากคลังอาวุธแล้ว!", Color(0.45, 0.95, 0.6))
		"buy_medkit":
			if inventory["scrap"] >= 3:
				inventory["scrap"] -= 3
				inventory["medkits"] += 2
				EventBus.toast_message.emit("รับยาฉีดฟื้นฟู +2 สำเร็จ", Color(0.45, 0.95, 0.6))
		"buy_molotov":
			if inventory["scrap"] >= 3:
				inventory["scrap"] -= 3
				inventory["molotovs"] += 2
				EventBus.toast_message.emit("รับขวดเพลิง +2 สำเร็จ", Color(1.0, 0.6, 0.25))
		"buy_armor":
			if not inventory["leather_armor"] and inventory["scrap"] >= 6:
				inventory["scrap"] -= 6
				inventory["leather_armor"] = true
				EventBus.toast_message.emit("ติดตั้งเกราะยุทธวิธีสำเร็จ! (-25% ดาเมจ)", Color(0.4, 0.85, 1.0))
		"buy_pouch":
			if not inventory["ammo_pouch"] and inventory["scrap"] >= 6:
				inventory["scrap"] -= 6
				inventory["ammo_pouch"] = true
				reserve_ammo["pistol"] += 24
				reserve_ammo["rifle"] += 45
				reserve_ammo["shotgun"] += 12
				EventBus.toast_message.emit("ติดตั้งซองกระสุนใหญ่สำเร็จ! (+50%)", Color(0.4, 0.85, 1.0))
	EventBus.inventory_changed.emit(inventory)
	_emit_weapon()
	_emit_stats()

func trigger_interact() -> void:
	if in_vehicle and is_instance_valid(current_vehicle):
		current_vehicle.exit_vehicle(self)
		return
	if not is_instance_valid(_current_interact_target):
		return
	var itype := str(_current_interact_target.get_meta("interact_type", ""))
	match itype:
		"armory_locker":
			EventBus.armory_toggled.emit(true)
		"campfire":
			hp = max_hp
			stamina = max_stamina
			bleeding = false
			if inventory["raw_meat"] > 0:
				inventory["cooked_meat"] += inventory["raw_meat"]
				inventory["raw_meat"] = 0
			if world_mgr:
				world_mgr.day_time_hours = fmod(world_mgr.day_time_hours + 2.0, 24.0)
			EventBus.inventory_changed.emit(inventory)
			_emit_stats()
			_save_now()
			EventBus.toast_message.emit("พักผ่อนข้างกองไฟ: เลือดเต็ม + ย่างเนื้อ + เซฟเกมแล้ว!", Color(1.0, 0.75, 0.35))
		"radio_tower":
			if world_mgr and not world_mgr.radio_unlocked:
				world_mgr.radio_unlocked = true
				mastery["reputation"] += 100
				EventBus.radio_tower_unlocked.emit(true)
				EventBus.mastery_changed.emit(mastery)
				_save_now()
				EventBus.toast_message.emit("เปิดเสาสัญญาณสำเร็จ! ปลดล็อกแผนที่ (+100 ชื่อเสียง)", Color(0.35, 0.9, 1.0))
			else:
				EventBus.toast_message.emit("เสาสัญญาณเปิดใช้งานแล้ว", Color(0.7, 0.9, 1.0))
		"alarm_panel":
			if world_mgr:
				world_mgr.break_alarm_panel()
		"flagpole":
			if world_mgr and world_mgr.capture_outpost():
				mastery["outposts"] += 1
				mastery["reputation"] += 250
				inventory["scrap"] += 10
				inventory["medkits"] += 2
				EventBus.mastery_changed.emit(mastery)
				EventBus.inventory_changed.emit(inventory)
				_save_now()
		"loot_crate":
			_current_interact_target.set_meta("interact_type", "")
			_current_interact_target.set_meta("interact_prompt", "")
			_current_interact_target.visible = false
			for ch in _current_interact_target.get_children():
				if ch is CollisionShape3D:
					ch.disabled = true
			inventory["scrap"] += 6
			inventory["medkits"] += 1
			inventory["molotovs"] += 1
			reserve_ammo["pistol"] += 12
			reserve_ammo["rifle"] += 20
			reserve_ammo["shotgun"] += 6
			reserve_ammo["bow"] += 4
			EventBus.inventory_changed.emit(inventory)
			_emit_weapon()
			EventBus.toast_message.emit("เก็บเสบียง: +6 เศษเหล็ก, กระสุน, ยา, ขวดเพลิง!", Color(0.45, 1.0, 0.55))
		"vehicle":
			if _current_interact_target.has_method("enter_vehicle"):
				_current_interact_target.enter_vehicle(self)
		"tame_wolf":
			if inventory["raw_meat"] > 0 and _current_interact_target.has_method("tame_by_player"):
				inventory["raw_meat"] -= 1
				_current_interact_target.tame_by_player(self)
				EventBus.inventory_changed.emit(inventory)
			else:
				EventBus.toast_message.emit("ต้องใช้ 'เนื้อดิบ' เพื่อเลี้ยงหมาป่า!", Color(1.0, 0.7, 0.3))

func take_damage(amount: float, _from_pos: Vector3, allow_bleed: bool = true) -> bool:
	if not alive:
		return false
	var mult := 0.75 if inventory["leather_armor"] else 1.0
	var dmg := amount * mult
	hp = maxf(0.0, hp - dmg)
	if allow_bleed and dmg >= 14.0 and randf() < 0.30:
		bleeding = true
	_emit_stats()
	if hp <= 0.0:
		_die()
		return true
	return false

func apply_burn_damage(amount: float) -> void:
	take_damage(amount, global_position, false)

func _die() -> void:
	if not alive:
		return
	alive = false
	fire_held = false
	if in_vehicle and is_instance_valid(current_vehicle):
		current_vehicle.exit_vehicle(self)
	EventBus.player_died.emit()

func respawn() -> void:
	alive = true
	hp = max_hp
	stamina = max_stamina
	oxygen = max_oxygen
	bleeding = false
	var wy := world_mgr.get_height_at(4.0, 4.0) if world_mgr else 1.0
	global_position = Vector3(4.0, wy + 1.0, 4.0)
	velocity = Vector3.ZERO
	_emit_stats()
	EventBus.player_respawned.emit()
	EventBus.toast_message.emit("ฟื้นคืนชีพที่แคมป์กองไฟ!", Color(0.5, 0.9, 1.0))

func grant_kill_loot(scrap_amt: int, meat_amt: int, hide_amt: int) -> void:
	inventory["scrap"] += scrap_amt
	inventory["raw_meat"] += meat_amt
	inventory["hide"] += hide_amt
	if scrap_amt > 0:
		reserve_ammo["rifle"] += 6
		reserve_ammo["pistol"] += 4
	EventBus.inventory_changed.emit(inventory)
	_emit_weapon()

func _update_blob_shadow() -> void:
	if not blob_shadow or not world_mgr:
		return
	var gy: float = world_mgr.get_height_at(global_position.x, global_position.z)
	blob_shadow.global_position = Vector3(global_position.x, gy + 0.05, global_position.z)
	blob_shadow.global_rotation = Vector3.ZERO

func _emit_stats() -> void:
	EventBus.player_stats_changed.emit({
		"hp": hp, "max_hp": max_hp,
		"stamina": stamina, "max_stamina": max_stamina,
		"oxygen": oxygen, "max_oxygen": max_oxygen,
		"bleeding": bleeding, "crouching": is_crouching,
		"armor": inventory["leather_armor"]
	})

func _emit_weapon() -> void:
	var w: Dictionary = WEAPONS[weapon_idx]
	var wid: String = w["id"]
	EventBus.weapon_changed.emit({
		"idx": weapon_idx,
		"id": wid,
		"name": w["name"],
		"mag": int(mag_ammo.get(wid, 0)),
		"reserve": int(reserve_ammo.get(wid, 0)),
		"auto_mode": ("AUTO" if rifle_auto else "SEMI") if wid == "rifle" else ""
	})

func _save_now() -> void:
	SaveSystem.save_game({
		"pos": [global_position.x, global_position.y, global_position.z],
		"hp": hp,
		"mag_ammo": mag_ammo,
		"reserve_ammo": reserve_ammo,
		"inventory": inventory,
		"mastery": mastery,
		"radio_unlocked": world_mgr.radio_unlocked if world_mgr else false,
		"outpost_captured": world_mgr.outpost_captured if world_mgr else false,
		"alarm_broken": world_mgr.alarm_broken if world_mgr else false,
		"day_time": world_mgr.day_time_hours if world_mgr else 8.0
	})

func apply_saved_state(data: Dictionary) -> void:
	if data.is_empty():
		return
	var pos_arr: Array = data.get("pos", [])
	if pos_arr.size() == 3:
		global_position = Vector3(float(pos_arr[0]), float(pos_arr[1]) + 0.5, float(pos_arr[2]))
	hp = float(data.get("hp", 100.0))
	if data.has("inventory"):
		for k in data["inventory"]:
			inventory[k] = data["inventory"][k]
	if data.has("mag_ammo"):
		for k in data["mag_ammo"]:
			mag_ammo[k] = int(data["mag_ammo"][k])
	if data.has("reserve_ammo"):
		for k in data["reserve_ammo"]:
			reserve_ammo[k] = int(data["reserve_ammo"][k])
	if data.has("mastery"):
		for k in data["mastery"]:
			mastery[k] = int(data["mastery"][k])
	_emit_all_ui()
