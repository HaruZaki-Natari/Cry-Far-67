extends CharacterBody3D

signal reinforcement_requested(outpost_pos: Vector3)

enum State { PATROL, SUSPICIOUS, COMBAT, SEEK_ALARM, DOWN }

@export var role: String = "assault" # assault | sniper | captain
@export var patrol_origin: Vector3 = Vector3(106.0, 2.2, -78.0)

var alive: bool = true
var max_hp: float = 90.0
var hp: float = 90.0
var state: int = State.PATROL
var awareness: float = 0.0
var alert_target_pos: Vector3 = Vector3.ZERO

var player_ref: Node3D = null
var world_mgr: Node = null
var audio_mgr: Node = null

var _patrol_target: Vector3
var _patrol_wait: float = 1.0
var _think_timer: float = 0.0
var _fire_cd: float = 0.8
var _status_label: Label3D
var _body_root: Node3D
var _blob: MeshInstance3D
var _alarm_runner: bool = false

func _ready() -> void:
	add_to_group("enemy")
	add_to_group("damageable")
	add_to_group("flammable_actor")
	if role == "captain":
		max_hp = 150.0
	elif role == "sniper":
		max_hp = 70.0
	hp = max_hp
	_patrol_target = patrol_origin
	_think_timer = randf_range(0.0, 0.14)
	_build_visuals()

func _build_visuals() -> void:
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.42
	cap.height = 1.8
	cs.shape = cap
	cs.position = Vector3(0.0, 0.9, 0.0)
	add_child(cs)

	_body_root = Node3D.new()
	add_child(_body_root)

	var uniform_col := Color(0.55, 0.18, 0.16)
	var hat_col := Color(0.22, 0.22, 0.24)
	if role == "captain":
		uniform_col = Color(0.25, 0.22, 0.20)
		hat_col = Color(0.85, 0.15, 0.15)
	elif role == "sniper":
		uniform_col = Color(0.24, 0.34, 0.20)
		hat_col = Color(0.22, 0.32, 0.18)

	var u_mat := StandardMaterial3D.new()
	u_mat.albedo_color = uniform_col
	var h_mat := StandardMaterial3D.new()
	h_mat.albedo_color = hat_col
	var skin_mat := StandardMaterial3D.new()
	skin_mat.albedo_color = Color(0.75, 0.56, 0.42)

	var torso := MeshInstance3D.new()
	var tm := BoxMesh.new(); tm.size = Vector3(0.52, 0.68, 0.28); tm.material = u_mat
	torso.mesh = tm; torso.position = Vector3(0, 1.05, 0)
	_body_root.add_child(torso)

	var head_m := MeshInstance3D.new()
	var hm := BoxMesh.new(); hm.size = Vector3(0.28, 0.28, 0.28); hm.material = skin_mat
	head_m.mesh = hm; head_m.position = Vector3(0, 1.56, 0)
	_body_root.add_child(head_m)

	var helm := MeshInstance3D.new()
	var hlm := BoxMesh.new(); hlm.size = Vector3(0.32, 0.14, 0.32); hlm.material = h_mat
	helm.mesh = hlm; helm.position = Vector3(0, 1.72, 0)
	_body_root.add_child(helm)

	var legs := MeshInstance3D.new()
	var lm := BoxMesh.new(); lm.size = Vector3(0.42, 0.72, 0.24); lm.material = h_mat
	legs.mesh = lm; legs.position = Vector3(0, 0.36, 0)
	_body_root.add_child(legs)

	var gun := MeshInstance3D.new()
	var gm := BoxMesh.new(); gm.size = Vector3(0.08, 0.10, 0.62); gm.material = h_mat
	gun.mesh = gm; gun.position = Vector3(0.24, 1.08, -0.28)
	_body_root.add_child(gun)

	_status_label = Label3D.new()
	_status_label.position = Vector3(0, 2.15, 0)
	_status_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_status_label.font_size = 44
	_status_label.text = ""
	add_child(_status_label)

	_blob = MeshInstance3D.new()
	var bm := CylinderMesh.new(); bm.top_radius = 0.42; bm.bottom_radius = 0.42; bm.height = 0.02; bm.radial_segments = 8
	var bmat := StandardMaterial3D.new(); bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bmat.albedo_color = Color(0.05, 0.05, 0.05, 0.4); bmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bm.material = bmat
	_blob.mesh = bm
	add_child(_blob)

func _physics_process(delta: float) -> void:
	if not alive:
		return

	_think_timer -= delta
	if _think_timer <= 0.0:
		_think_timer = 0.14
		_ai_think(0.14)

	_fire_cd -= delta
	_apply_movement(delta)

func _ai_think(dt: float) -> void:
	if not is_instance_valid(player_ref) or not player_ref.get("alive"):
		state = State.PATROL
		awareness = 0.0
		_status_label.text = ""
		return

	var dist := global_position.distance_to(player_ref.global_position)
	if dist > 110.0:
		return

	var can_see := _check_line_of_sight(dist)
	if can_see:
		var gain := dt * (1.8 if dist < 18.0 else 0.9)
		if player_ref.get("stealth_in_bush"):
			gain *= 0.45
		awareness = minf(1.0, awareness + gain)
		alert_target_pos = player_ref.global_position
		if awareness >= 1.0:
			if state != State.COMBAT and state != State.SEEK_ALARM:
				_enter_combat()
		elif awareness >= 0.35 and state == State.PATROL:
			state = State.SUSPICIOUS
	else:
		awareness = maxf(0.0, awareness - dt * 0.22)
		if state == State.SUSPICIOUS and awareness <= 0.05:
			state = State.PATROL
		elif state == State.COMBAT and dist > 55.0 and awareness <= 0.05:
			state = State.SUSPICIOUS

	# Update overhead label
	match state:
		State.PATROL:
			_status_label.text = ""
		State.SUSPICIOUS:
			_status_label.text = "?"
			_status_label.modulate = Color(1.0, 0.85, 0.2)
		State.COMBAT, State.SEEK_ALARM:
			_status_label.text = "!" if state == State.COMBAT else "!! สัญญาณ"
			_status_label.modulate = Color(1.0, 0.22, 0.18)

	# Combat firing
	if state == State.COMBAT and can_see and _fire_cd <= 0.0 and dist <= (60.0 if role == "sniper" else 42.0):
		_shoot_at_player(dist)

	# Alarm running
	if state == State.SEEK_ALARM and world_mgr:
		var alarm_pos: Vector3 = world_mgr.get_alarm_world_pos()
		if world_mgr.alarm_broken:
			state = State.COMBAT
		elif global_position.distance_to(alarm_pos) <= 2.4:
			world_mgr.set_alarm_active(true)
			state = State.COMBAT
			if not world_mgr.reinforcements_called:
				world_mgr.reinforcements_called = true
				reinforcement_requested.emit(world_mgr.OUTPOST_POS)
				EventBus.toast_message.emit("สัญญาณเตือนภัยดัง! กำลังเสริม 4 นายบุกค่าย!", Color(1.0, 0.25, 0.2))

func _enter_combat() -> void:
	state = State.COMBAT
	awareness = 1.0
	if world_mgr and not world_mgr.alarm_broken and not world_mgr.alarm_active and role == "assault" and randf() < 0.45:
		_alarm_runner = true
		state = State.SEEK_ALARM
	# Alert nearby guards
	for e in get_tree().get_nodes_in_group("enemy"):
		if e != self and is_instance_valid(e) and e.get("alive"):
			if e.global_position.distance_to(global_position) < 22.0 and e.get("state") == State.PATROL:
				e.set("state", State.COMBAT)
				e.set("awareness", 1.0)
				e.set("alert_target_pos", alert_target_pos)

func _check_line_of_sight(dist: float) -> bool:
	var sight_range := 48.0 if role == "sniper" else 34.0
	if player_ref.get("stealth_in_bush"):
		sight_range *= 0.45
	if dist > sight_range:
		return false
	var to_player := (player_ref.global_position - global_position)
	to_player.y = 0
	var fwd := -global_transform.basis.z
	fwd.y = 0
	if state == State.PATROL and fwd.normalized().dot(to_player.normalized()) < 0.15:
		return false
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3(0, 1.45, 0), player_ref.global_position + Vector3(0, 1.2, 0))
	q.exclude = [get_rid()]
	var res := space.intersect_ray(q)
	if res.is_empty():
		return true
	return res["collider"] == player_ref or (player_ref.get("in_vehicle") and res["collider"] == player_ref.get("current_vehicle"))

func _shoot_at_player(dist: float) -> void:
	_fire_cd = 1.6 if role == "sniper" else (0.55 if role == "captain" else 0.95)
	if audio_mgr:
		audio_mgr.play_gunshot("rifle")
	PoolManager.spawn_muzzle_flash(global_position + Vector3(0, 1.2, 0) - global_transform.basis.z * 0.6)
	var acc := clampf(0.75 - dist * 0.011, 0.2, 0.78)
	if player_ref.get("is_crouching"):
		acc *= 0.72
	var dmg := 24.0 if role == "sniper" else (14.0 if role == "captain" else 10.0)
	if randf() < acc:
		player_ref.take_damage(dmg, global_position, true)
		PoolManager.spawn_tracer(global_position + Vector3(0, 1.2, 0), player_ref.global_position + Vector3(0, 1.1, 0))
	else:
		var miss_p := player_ref.global_position + Vector3(randf_range(-1.6, 1.6), randf_range(0.4, 1.6), randf_range(-1.6, 1.6))
		PoolManager.spawn_tracer(global_position + Vector3(0, 1.2, 0), miss_p)

func _apply_movement(delta: float) -> void:
	var target_pos := global_position
	var spd := 0.0
	if state == State.PATROL:
		if role == "sniper":
			spd = 0.0
		else:
			if global_position.distance_to(_patrol_target) < 1.5:
				_patrol_wait -= delta
				if _patrol_wait <= 0.0:
					_patrol_wait = randf_range(1.5, 3.2)
					_patrol_target = patrol_origin + Vector3(randf_range(-11.0, 11.0), 0.0, randf_range(-11.0, 11.0))
			else:
				target_pos = _patrol_target
				spd = 2.2
	elif state == State.SUSPICIOUS:
		target_pos = alert_target_pos
		if global_position.distance_to(target_pos) > 2.2:
			spd = 2.8
	elif state == State.SEEK_ALARM and world_mgr:
		target_pos = world_mgr.get_alarm_world_pos()
		spd = 5.4
	elif state == State.COMBAT:
		target_pos = alert_target_pos
		var d := global_position.distance_to(target_pos)
		if role != "sniper" and d > 11.0:
			spd = 4.4

	var dir := target_pos - global_position
	dir.y = 0.0
	if dir.length() > 0.2:
		var look_ang := atan2(-dir.x, -dir.z)
		rotation.y = lerp_angle(rotation.y, look_ang, delta * 7.0)
		velocity.x = dir.normalized().x * spd
		velocity.z = dir.normalized().z * spd
	else:
		velocity.x = lerpf(velocity.x, 0.0, delta * 8.0)
		velocity.z = lerpf(velocity.z, 0.0, delta * 8.0)

	if not is_on_floor():
		velocity.y -= 18.0 * delta
	move_and_slide()

	if _blob and world_mgr:
		var gy: float = world_mgr.get_height_at(global_position.x, global_position.z)
		_blob.global_position = Vector3(global_position.x, gy + 0.05, global_position.z)

func hear_sound(pos: Vector3) -> void:
	if not alive:
		return
	alert_target_pos = pos
	if state == State.PATROL:
		state = State.SUSPICIOUS
		awareness = maxf(awareness, 0.55)
	elif state == State.SUSPICIOUS:
		awareness = 1.0
		_enter_combat()

func investigate_distraction(pos: Vector3) -> void:
	if not alive or state == State.COMBAT:
		return
	alert_target_pos = pos
	state = State.SUSPICIOUS
	awareness = 0.5

func can_takedown(attacker_pos: Vector3) -> bool:
	if state == State.COMBAT:
		return false
	var to_atk := (attacker_pos - global_position)
	to_atk.y = 0
	var fwd := -global_transform.basis.z
	fwd.y = 0
	return fwd.normalized().dot(to_atk.normalized()) < 0.2

func is_head_hit(hit_pos: Vector3) -> bool:
	return hit_pos.y >= global_position.y + 1.38

func take_damage(amount: float, attacker_pos: Vector3, _is_head: bool = false) -> bool:
	if not alive:
		return false
	hp -= amount
	alert_target_pos = attacker_pos
	if state != State.COMBAT and hp > 0.0:
		awareness = 1.0
		_enter_combat()
	if hp <= 0.0:
		_die()
		return true
	return false

func apply_burn_damage(amount: float) -> void:
	take_damage(amount, global_position, false)

func _die() -> void:
	alive = false
	state = State.DOWN
	_status_label.text = ""
	rotation_degrees.x = 85.0
	position.y -= 0.45
	set_physics_process(false)
	for ch in get_children():
		if ch is CollisionShape3D:
			ch.disabled = true
	if is_instance_valid(player_ref) and player_ref.has_method("grant_kill_loot"):
		player_ref.grant_kill_loot(3, 0, 0)
	if world_mgr and world_mgr.has_method("_emit_outpost_status"):
		world_mgr._emit_outpost_status()
