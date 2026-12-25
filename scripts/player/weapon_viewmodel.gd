extends Node3D

var _weapon_roots: Array[Node3D] = []
var _muzzle_point: Node3D
var _recoil_offset: float = 0.0
var _recoil_rot: float = 0.0
var _reload_rot: float = 0.0
var _bob_phase: float = 0.0
var _draw_amount: float = 0.0
var _current_idx: int = 0
var _base_pos := Vector3(0.26, -0.24, -0.44)
var _ads_pos := Vector3(0.0, -0.17, -0.34)

func _ready() -> void:
	_build_arms_and_weapons()
	set_weapon(0)

func _build_arms_and_weapons() -> void:
	var skin_mat := StandardMaterial3D.new()
	skin_mat.albedo_color = Color(0.76, 0.56, 0.42)
	var wood_mat := StandardMaterial3D.new()
	wood_mat.albedo_color = Color(0.38, 0.23, 0.12)
	var stone_mat := StandardMaterial3D.new()
	stone_mat.albedo_color = Color(0.48, 0.50, 0.52)
	var gun_dark := StandardMaterial3D.new()
	gun_dark.albedo_color = Color(0.16, 0.17, 0.19)
	gun_dark.metallic = 0.45
	gun_dark.roughness = 0.45
	var gun_tan := StandardMaterial3D.new()
	gun_tan.albedo_color = Color(0.48, 0.41, 0.30)

	# Right forearm
	var arm := MeshInstance3D.new()
	var am := BoxMesh.new()
	am.size = Vector3(0.10, 0.10, 0.42)
	am.material = skin_mat
	arm.mesh = am
	arm.position = Vector3(0.04, -0.08, 0.22)
	add_child(arm)

	_muzzle_point = Node3D.new()
	_muzzle_point.position = Vector3(0.0, 0.04, -0.48)
	add_child(_muzzle_point)

	# 0: Primal Spear
	var w0 := Node3D.new()
	var shaft := MeshInstance3D.new()
	var sm := CylinderMesh.new()
	sm.top_radius = 0.022; sm.bottom_radius = 0.026; sm.height = 1.15
	sm.material = wood_mat
	shaft.mesh = sm
	shaft.rotation_degrees = Vector3(90, 0, 0)
	shaft.position = Vector3(0.0, 0.0, -0.15)
	w0.add_child(shaft)
	var tip := MeshInstance3D.new()
	var tm := BoxMesh.new()
	tm.size = Vector3(0.055, 0.02, 0.22)
	tm.material = stone_mat
	tip.mesh = tm
	tip.position = Vector3(0.0, 0.0, -0.78)
	w0.add_child(tip)
	add_child(w0); _weapon_roots.append(w0)

	# 1: Primal Bow
	var w1 := Node3D.new()
	var bow_body := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.035, 0.72, 0.05)
	bm.material = wood_mat
	bow_body.mesh = bm
	bow_body.position = Vector3(-0.08, 0.06, -0.22)
	bow_body.rotation_degrees = Vector3(0, 0, -14)
	w1.add_child(bow_body)
	var arrow := MeshInstance3D.new()
	var arm_m := CylinderMesh.new()
	arm_m.top_radius = 0.01; arm_m.bottom_radius = 0.01; arm_m.height = 0.65
	arm_m.material = wood_mat
	arrow.mesh = arm_m
	arrow.rotation_degrees = Vector3(90, 0, 0)
	arrow.position = Vector3(-0.02, 0.06, -0.26)
	w1.add_child(arrow)
	add_child(w1); _weapon_roots.append(w1)

	# 2: Suppressed Pistol (with tactical reflex sight + two-hand grip like Far Cry 3)
	var w2 := Node3D.new()
	var p_slide := MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3(0.055, 0.068, 0.26)
	pm.material = gun_dark
	p_slide.mesh = pm
	p_slide.position = Vector3(0.0, 0.04, -0.14)
	w2.add_child(p_slide)
	var p_sight := MeshInstance3D.new()
	var psm := CylinderMesh.new()
	psm.top_radius = 0.024; psm.bottom_radius = 0.024; psm.height = 0.09
	psm.material = gun_dark
	p_sight.mesh = psm
	p_sight.rotation_degrees = Vector3(90, 0, 0)
	p_sight.position = Vector3(0.0, 0.092, -0.14)
	w2.add_child(p_sight)
	var p_sup := MeshInstance3D.new()
	var sup_m := CylinderMesh.new()
	sup_m.top_radius = 0.022; sup_m.bottom_radius = 0.022; sup_m.height = 0.18
	sup_m.material = gun_dark
	p_sup.mesh = sup_m
	p_sup.rotation_degrees = Vector3(90, 0, 0)
	p_sup.position = Vector3(0.0, 0.045, -0.34)
	w2.add_child(p_sup)
	var p_grip := MeshInstance3D.new()
	var pgm := BoxMesh.new()
	pgm.size = Vector3(0.046, 0.12, 0.068)
	pgm.material = gun_tan
	p_grip.mesh = pgm
	p_grip.position = Vector3(0.0, -0.04, -0.05)
	p_grip.rotation_degrees = Vector3(14, 0, 0)
	w2.add_child(p_grip)
	var left_hand := MeshInstance3D.new()
	var lhm := BoxMesh.new()
	lhm.size = Vector3(0.085, 0.08, 0.18)
	lhm.material = skin_mat
	left_hand.mesh = lhm
	left_hand.position = Vector3(-0.045, -0.045, -0.03)
	w2.add_child(left_hand)
	add_child(w2); _weapon_roots.append(w2)

	# 3: Assault Rifle
	var w3 := Node3D.new()
	var r_body := MeshInstance3D.new()
	var rbm := BoxMesh.new()
	rbm.size = Vector3(0.065, 0.095, 0.48)
	rbm.material = gun_dark
	r_body.mesh = rbm
	r_body.position = Vector3(0.0, 0.03, -0.22)
	w3.add_child(r_body)
	var r_brl := MeshInstance3D.new()
	var rblm := CylinderMesh.new()
	rblm.top_radius = 0.016; rblm.bottom_radius = 0.018; rblm.height = 0.34
	rblm.material = gun_dark
	r_brl.mesh = rblm
	r_brl.rotation_degrees = Vector3(90, 0, 0)
	r_brl.position = Vector3(0.0, 0.045, -0.58)
	w3.add_child(r_brl)
	var r_mag := MeshInstance3D.new()
	var rmm := BoxMesh.new()
	rmm.size = Vector3(0.04, 0.16, 0.075)
	rmm.material = gun_tan
	r_mag.mesh = rmm
	r_mag.position = Vector3(0.0, -0.08, -0.26)
	r_mag.rotation_degrees = Vector3(-12, 0, 0)
	w3.add_child(r_mag)
	add_child(w3); _weapon_roots.append(w3)

	# 4: Pump Shotgun
	var w4 := Node3D.new()
	var s_body := MeshInstance3D.new()
	var sbm := BoxMesh.new()
	sbm.size = Vector3(0.065, 0.085, 0.42)
	sbm.material = wood_mat
	s_body.mesh = sbm
	s_body.position = Vector3(0.0, 0.02, -0.18)
	w4.add_child(s_body)
	var s_brl := MeshInstance3D.new()
	var sblm := CylinderMesh.new()
	sblm.top_radius = 0.024; sblm.bottom_radius = 0.026; sblm.height = 0.46
	sblm.material = gun_dark
	s_brl.mesh = sblm
	s_brl.rotation_degrees = Vector3(90, 0, 0)
	s_brl.position = Vector3(0.0, 0.055, -0.52)
	w4.add_child(s_brl)
	add_child(w4); _weapon_roots.append(w4)

func set_weapon(idx: int) -> void:
	_current_idx = clampi(idx, 0, _weapon_roots.size() - 1)
	for i in _weapon_roots.size():
		_weapon_roots[i].visible = (i == _current_idx)

func kick(amount: float = 0.07) -> void:
	_recoil_offset = minf(_recoil_offset + amount, 0.16)
	_recoil_rot = minf(_recoil_rot + amount * 2.4, 0.35)

func trigger_reload_anim() -> void:
	_reload_rot = 0.85

func set_bow_draw(val: float) -> void:
	_draw_amount = clampf(val, 0.0, 1.0)

func get_muzzle_world_pos() -> Vector3:
	return _muzzle_point.global_position if _muzzle_point else global_position

func update_motion(delta: float, move_speed: float, is_ads: bool, is_reloading: bool) -> void:
	_recoil_offset = lerpf(_recoil_offset, 0.0, delta * 14.0)
	_recoil_rot = lerpf(_recoil_rot, 0.0, delta * 12.0)
	var target_reload := 0.55 if is_reloading else 0.0
	_reload_rot = lerpf(_reload_rot, target_reload, delta * 8.0)

	if move_speed > 0.4:
		_bob_phase += delta * (4.0 + move_speed * 1.15)
	var bob_x := cos(_bob_phase) * 0.012 * clampf(move_speed / 5.0, 0.0, 1.0)
	var bob_y := absf(sin(_bob_phase)) * 0.014 * clampf(move_speed / 5.0, 0.0, 1.0)

	var target := _ads_pos if (is_ads and _current_idx >= 1) else _base_pos
	var draw_pull := Vector3(0.0, 0.0, _draw_amount * 0.09) if _current_idx == 1 else Vector3.ZERO
	position = position.lerp(target + Vector3(bob_x, -bob_y, _recoil_offset) + draw_pull, delta * 16.0)
	rotation.x = _recoil_rot - _reload_rot
	rotation.z = -0.35 * _reload_rot
