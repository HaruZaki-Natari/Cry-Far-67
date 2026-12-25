extends CharacterBody3D

@export var species: String = "deer" # deer | boar | wolf

var alive: bool = true
var tamed: bool = false
var hp: float = 55.0
var max_hp: float = 55.0

var player_ref: Node3D = null
var world_mgr: Node = null

var _home_pos: Vector3 = Vector3.ZERO
var _wander_pos: Vector3 = Vector3.ZERO
var _timer: float = 0.0
var _bite_cd: float = 0.0
var _label: Label3D
var _blob: MeshInstance3D

func _ready() -> void:
	add_to_group("wildlife")
	add_to_group("damageable")
	add_to_group("flammable_actor")
	_home_pos = global_position
	_wander_pos = _home_pos
	if species == "boar":
		max_hp = 80.0
	elif species == "wolf":
		max_hp = 75.0
		set_meta("interact_type", "tame_wolf")
		set_meta("interact_hold", 0.50)
		set_meta("interact_prompt", "เลี้ยงหมาป่าด้วยเนื้อดิบ (เป็นคู่หู)")
	hp = max_hp
	_build_visuals()

func _build_visuals() -> void:
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.42
	cap.height = 1.0
	cs.shape = cap
	cs.position = Vector3(0, 0.55, 0)
	add_child(cs)

	var body_col := Color(0.62, 0.45, 0.28)
	if species == "boar":
		body_col = Color(0.28, 0.20, 0.16)
	elif species == "wolf":
		body_col = Color(0.45, 0.46, 0.49)

	var mat := StandardMaterial3D.new()
	mat.albedo_color = body_col

	var torso := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.48, 0.46, 1.05) if species != "boar" else Vector3(0.56, 0.52, 0.95)
	bm.material = mat
	torso.mesh = bm; torso.position = Vector3(0, 0.55, 0)
	add_child(torso)

	var head := MeshInstance3D.new()
	var hm := BoxMesh.new()
	hm.size = Vector3(0.28, 0.28, 0.38)
	hm.material = mat
	head.mesh = hm; head.position = Vector3(0, 0.72, -0.62)
	add_child(head)

	for lx in [-0.16, 0.16]:
		for lz in [-0.34, 0.34]:
			var leg := MeshInstance3D.new()
			var lm := BoxMesh.new(); lm.size = Vector3(0.11, 0.45, 0.11); lm.material = mat
			leg.mesh = lm; leg.position = Vector3(lx, 0.22, lz)
			add_child(leg)

	_label = Label3D.new()
	_label.position = Vector3(0, 1.35, 0)
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.font_size = 34
	_label.text = ""
	add_child(_label)

	_blob = MeshInstance3D.new()
	var blm := CylinderMesh.new(); blm.top_radius = 0.45; blm.bottom_radius = 0.45; blm.height = 0.02; blm.radial_segments = 8
	var bmat := StandardMaterial3D.new(); bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bmat.albedo_color = Color(0.05, 0.05, 0.05, 0.36); bmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	blm.material = bmat
	_blob.mesh = blm
	add_child(_blob)

func tame_by_player(player: Node3D) -> void:
	if tamed or not alive or species != "wolf":
		return
	tamed = true
	player_ref = player
	set_meta("interact_type", "")
	set_meta("interact_prompt", "")
	hp = max_hp + 45.0
	max_hp = hp
	_label.text = "คู่ใจ"
	_label.modulate = Color(0.35, 0.9, 1.0)
	EventBus.companion_status_changed.emit(true, hp, "ติดตาม")
	EventBus.toast_message.emit("ฝึกหมาป่าสำเร็จ! หมาป่าคู่ใจจะช่วยสู้กับศัตรู", Color(0.35, 0.95, 1.0))

func _physics_process(delta: float) -> void:
	if not alive:
		return
	_bite_cd = maxf(0.0, _bite_cd - delta)
	_timer -= delta

	var move_dir := Vector3.ZERO
	var spd := 2.0

	if tamed and is_instance_valid(player_ref):
		var target_enemy: Node3D = _find_nearest_enemy(24.0)
		if target_enemy:
			_label.text = "คู่ใจ (โจมตี)"
			var d := global_position.distance_to(target_enemy.global_position)
			move_dir = target_enemy.global_position - global_position
			spd = 6.8
			if d <= 1.8 and _bite_cd <= 0.0:
				_bite_cd = 0.85
				if target_enemy.has_method("take_damage"):
					target_enemy.take_damage(28.0, global_position, false)
					PoolManager.spawn_blood(target_enemy.global_position + Vector3(0, 1, 0), Vector3.UP, 3)
		else:
			_label.text = "คู่ใจ"
			var follow_pos := player_ref.global_position + Vector3(2.2, 0.0, 2.2)
			var df := global_position.distance_to(follow_pos)
			if df > 3.0:
				move_dir = follow_pos - global_position
				spd = 6.4 if df > 8.0 else 4.2
			if df > 42.0:
				global_position = follow_pos
	else:
		var dist_p := global_position.distance_to(player_ref.global_position) if is_instance_valid(player_ref) else 999.0
		if species == "deer":
			if dist_p < 14.0 and is_instance_valid(player_ref):
				move_dir = global_position - player_ref.global_position
				spd = 6.8
			else:
				if _timer <= 0.0:
					_timer = randf_range(2.5, 5.0)
					_wander_pos = _home_pos + Vector3(randf_range(-16, 16), 0, randf_range(-16, 16))
				if global_position.distance_to(_wander_pos) > 1.5:
					move_dir = _wander_pos - global_position
					spd = 2.0
		else:
			# Boar or wild Wolf attacks if close (unless crouching slow wolf)
			var aggro_r := 11.0 if species == "boar" else 14.0
			if is_instance_valid(player_ref) and player_ref.get("alive") and dist_p < aggro_r and not (species == "wolf" and player_ref.get("is_crouching") and dist_p > 3.6):
				move_dir = player_ref.global_position - global_position
				spd = 5.6 if species == "boar" else 6.2
				if dist_p <= 1.85 and _bite_cd <= 0.0:
					_bite_cd = 1.15
					player_ref.take_damage(16.0 if species == "boar" else 18.0, global_position, true)
			else:
				if _timer <= 0.0:
					_timer = randf_range(2.5, 5.5)
					_wander_pos = _home_pos + Vector3(randf_range(-14, 14), 0, randf_range(-14, 14))
				if global_position.distance_to(_wander_pos) > 1.5:
					move_dir = _wander_pos - global_position
					spd = 2.1

	move_dir.y = 0.0
	if move_dir.length() > 0.15:
		var ang := atan2(-move_dir.x, -move_dir.z)
		rotation.y = lerp_angle(rotation.y, ang, delta * 8.0)
		velocity.x = move_dir.normalized().x * spd
		velocity.z = move_dir.normalized().z * spd
	else:
		velocity.x = lerpf(velocity.x, 0.0, delta * 7.0)
		velocity.z = lerpf(velocity.z, 0.0, delta * 7.0)

	if not is_on_floor():
		velocity.y -= 18.0 * delta
	move_and_slide()

	if _blob and world_mgr:
		var gy: float = world_mgr.get_height_at(global_position.x, global_position.z)
		_blob.global_position = Vector3(global_position.x, gy + 0.05, global_position.z)

func _find_nearest_enemy(max_r: float) -> Node3D:
	var best: Node3D = null
	var best_d := max_r
	for e in get_tree().get_nodes_in_group("enemy"):
		if is_instance_valid(e) and e.get("alive"):
			var d := global_position.distance_to(e.global_position)
			if d < best_d:
				best_d = d
				best = e
	return best

func is_head_hit(hit_pos: Vector3) -> bool:
	return hit_pos.y >= global_position.y + 0.65

func take_damage(amount: float, _attacker_pos: Vector3, _is_head: bool = false) -> bool:
	if not alive:
		return false
	if tamed:
		return false # friendly fire protected
	hp -= amount
	if hp <= 0.0:
		_die()
		return true
	return false

func apply_burn_damage(amount: float) -> void:
	if not tamed:
		take_damage(amount, global_position, false)

func _die() -> void:
	alive = false
	rotation_degrees.z = 85.0
	set_physics_process(false)
	for ch in get_children():
		if ch is CollisionShape3D:
			ch.disabled = true
	if is_instance_valid(player_ref) and player_ref.has_method("grant_kill_loot"):
		player_ref.grant_kill_loot(0, 2, 1 if species == "deer" else 2)
		EventBus.toast_message.emit("ล่าสัตว์สำเร็จ: +2 เนื้อดิบ, +หนังสัตว์", Color(0.55, 0.95, 0.55))
