extends Node

var _root: Node3D = null
var _tracer_pool: Array[MeshInstance3D] = []
var _flash_pool: Array[MeshInstance3D] = []
var _puff_pool: Array[MeshInstance3D] = []
var _blood_pool: Array[MeshInstance3D] = []

var _tracer_times: PackedFloat32Array = PackedFloat32Array()
var _flash_times: PackedFloat32Array = PackedFloat32Array()
var _puff_times: PackedFloat32Array = PackedFloat32Array()
var _puff_vels: Array[Vector3] = []
var _blood_times: PackedFloat32Array = PackedFloat32Array()
var _blood_vels: Array[Vector3] = []

var _tracer_idx := 0
var _flash_idx := 0
var _puff_idx := 0
var _blood_idx := 0

const TRACER_CAP := 20
const FLASH_CAP := 8
const PUFF_CAP := 40
const BLOOD_CAP := 36

func bind_world(world_root: Node3D) -> void:
	_clear_pools()
	_root = world_root
	_build_pools()

func _clear_pools() -> void:
	for m in _tracer_pool + _flash_pool + _puff_pool + _blood_pool:
		if is_instance_valid(m):
			m.queue_free()
	_tracer_pool.clear()
	_flash_pool.clear()
	_puff_pool.clear()
	_blood_pool.clear()

func _build_pools() -> void:
	if not _root:
		return
	var tracer_mesh := BoxMesh.new()
	tracer_mesh.size = Vector3(0.035, 0.035, 1.8)
	var tracer_mat := StandardMaterial3D.new()
	tracer_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tracer_mat.albedo_color = Color(1.0, 0.88, 0.45)
	tracer_mesh.material = tracer_mat

	_tracer_times.resize(TRACER_CAP)
	for i in TRACER_CAP:
		var m := MeshInstance3D.new()
		m.mesh = tracer_mesh
		m.visible = false
		_root.add_child(m)
		_tracer_pool.append(m)
		_tracer_times[i] = 0.0

	var flash_mesh := SphereMesh.new()
	flash_mesh.radius = 0.14
	flash_mesh.height = 0.28
	flash_mesh.radial_segments = 6
	flash_mesh.rings = 3
	var flash_mat := StandardMaterial3D.new()
	flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flash_mat.albedo_color = Color(1.0, 0.72, 0.25)
	flash_mesh.material = flash_mat

	_flash_times.resize(FLASH_CAP)
	for i in FLASH_CAP:
		var m := MeshInstance3D.new()
		m.mesh = flash_mesh
		m.visible = false
		_root.add_child(m)
		_flash_pool.append(m)
		_flash_times[i] = 0.0

	var puff_mesh := BoxMesh.new()
	puff_mesh.size = Vector3(0.22, 0.22, 0.22)
	var puff_mat := StandardMaterial3D.new()
	puff_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	puff_mat.albedo_color = Color(0.82, 0.78, 0.68)
	puff_mesh.material = puff_mat

	_puff_times.resize(PUFF_CAP)
	_puff_vels.clear()
	for i in PUFF_CAP:
		var m := MeshInstance3D.new()
		m.mesh = puff_mesh
		m.visible = false
		_root.add_child(m)
		_puff_pool.append(m)
		_puff_times[i] = 0.0
		_puff_vels.append(Vector3.ZERO)

	var blood_mesh := BoxMesh.new()
	blood_mesh.size = Vector3(0.11, 0.11, 0.11)
	var blood_mat := StandardMaterial3D.new()
	blood_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	blood_mat.albedo_color = Color(0.75, 0.06, 0.06)
	blood_mesh.material = blood_mat

	_blood_times.resize(BLOOD_CAP)
	_blood_vels.clear()
	for i in BLOOD_CAP:
		var m := MeshInstance3D.new()
		m.mesh = blood_mesh
		m.visible = false
		_root.add_child(m)
		_blood_pool.append(m)
		_blood_times[i] = 0.0
		_blood_vels.append(Vector3.ZERO)

func _process(delta: float) -> void:
	if not _root or not is_instance_valid(_root):
		return
	for i in _tracer_pool.size():
		if _tracer_times[i] > 0.0:
			_tracer_times[i] -= delta
			var m := _tracer_pool[i]
			m.global_position += (-m.global_basis.z) * 140.0 * delta
			if _tracer_times[i] <= 0.0:
				m.visible = false
	for i in _flash_pool.size():
		if _flash_times[i] > 0.0:
			_flash_times[i] -= delta
			if _flash_times[i] <= 0.0:
				_flash_pool[i].visible = false
	for i in _puff_pool.size():
		if _puff_times[i] > 0.0:
			_puff_times[i] -= delta
			var m := _puff_pool[i]
			m.global_position += _puff_vels[i] * delta
			_puff_vels[i].y -= 6.0 * delta
			var s := clampf(_puff_times[i] * 2.2, 0.05, 1.4)
			m.scale = Vector3.ONE * s
			if _puff_times[i] <= 0.0:
				m.visible = false
	for i in _blood_pool.size():
		if _blood_times[i] > 0.0:
			_blood_times[i] -= delta
			var m := _blood_pool[i]
			m.global_position += _blood_vels[i] * delta
			_blood_vels[i].y -= 13.0 * delta
			if _blood_times[i] <= 0.0:
				m.visible = false

func spawn_tracer(from_pos: Vector3, to_pos: Vector3) -> void:
	if _tracer_pool.is_empty():
		return
	var m := _tracer_pool[_tracer_idx]
	_tracer_pool[_tracer_idx].global_position = from_pos
	var dir := (to_pos - from_pos)
	var dist := dir.length()
	if dist > 0.2:
		m.look_at(to_pos, Vector3.UP)
	m.visible = true
	_tracer_times[_tracer_idx] = minf(0.18, dist / 140.0)
	_tracer_idx = (_tracer_idx + 1) % TRACER_CAP

func spawn_muzzle_flash(pos: Vector3) -> void:
	if _flash_pool.is_empty():
		return
	var m := _flash_pool[_flash_idx]
	m.global_position = pos
	m.scale = Vector3.ONE * randf_range(0.85, 1.35)
	m.visible = true
	_flash_times[_flash_idx] = 0.055
	_flash_idx = (_flash_idx + 1) % FLASH_CAP

func spawn_impact_puff(pos: Vector3, normal: Vector3, count: int = 3) -> void:
	if _puff_pool.is_empty():
		return
	var cap := mini(count, 6)
	for _k in cap:
		var m := _puff_pool[_puff_idx]
		m.global_position = pos + normal * 0.08
		m.scale = Vector3.ONE
		m.visible = true
		_puff_vels[_puff_idx] = (normal + Vector3(randf_range(-0.7, 0.7), randf_range(0.2, 0.9), randf_range(-0.7, 0.7))).normalized() * randf_range(2.0, 5.5)
		_puff_times[_puff_idx] = randf_range(0.25, 0.45)
		_puff_idx = (_puff_idx + 1) % PUFF_CAP

func spawn_blood(pos: Vector3, normal: Vector3, count: int = 5) -> void:
	if not Config.gore_enabled or _blood_pool.is_empty():
		return
	var cap := mini(count, 8)
	for _k in cap:
		var m := _blood_pool[_blood_idx]
		m.global_position = pos
		m.visible = true
		_blood_vels[_blood_idx] = (normal + Vector3(randf_range(-0.8, 0.8), randf_range(0.2, 1.0), randf_range(-0.8, 0.8))).normalized() * randf_range(2.5, 6.0)
		_blood_times[_blood_idx] = randf_range(0.28, 0.48)
		_blood_idx = (_blood_idx + 1) % BLOOD_CAP
