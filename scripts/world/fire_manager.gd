extends Node3D

const CELL_SIZE := 2.2
const MAX_ACTIVE_CELLS := 64
const BURN_DURATION := 20.0

var _world: Node = null
var _cells: Dictionary = {} # Vector2i -> { "timer": float, "spread_cd": float, "pos": Vector3 }
var _scorched: Dictionary = {} # Vector2i -> float
var _mm_node: MultiMeshInstance3D
var _mm: MultiMesh
var _wind_dir := Vector2(0.7, 0.35).normalized()
var _dmg_tick := 0.0

func setup(world_ref: Node) -> void:
	_world = world_ref
	_build_multimesh()

func _build_multimesh() -> void:
	_mm_node = MultiMeshInstance3D.new()
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.instance_count = MAX_ACTIVE_CELLS
	_mm.visible_instance_count = 0

	var quad := QuadMesh.new()
	quad.size = Vector2(1.4, 2.0)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	mat.albedo_color = Color(1.0, 0.72, 0.22, 0.88)
	quad.material = mat
	_mm.mesh = quad
	_mm_node.multimesh = _mm
	add_child(_mm_node)

func ignite_at(world_pos: Vector3, radius: float = 3.2) -> void:
	if not _world:
		return
	var steps := ceili(radius / CELL_SIZE)
	var center := Vector2i(roundi(world_pos.x / CELL_SIZE), roundi(world_pos.z / CELL_SIZE))
	for dx in range(-steps, steps + 1):
		for dz in range(-steps, steps + 1):
			var cell := Vector2i(center.x + dx, center.y + dz)
			var wx := cell.x * CELL_SIZE
			var wz := cell.y * CELL_SIZE
			if Vector2(wx - world_pos.x, wz - world_pos.z).length() <= radius:
				_try_add_cell(cell)

func _try_add_cell(cell: Vector2i) -> void:
	if _cells.has(cell) or _scorched.has(cell) or _cells.size() >= MAX_ACTIVE_CELLS:
		return
	var wx := cell.x * CELL_SIZE
	var wz := cell.y * CELL_SIZE
	if absf(wx) > 190.0 or absf(wz) > 190.0:
		return
	if _world.has_method("get_water_depth") and _world.get_water_depth(wx, wz) > 0.05:
		return
	var wy: float = _world.get_height_at(wx, wz) if _world.has_method("get_height_at") else 0.0
	_cells[cell] = {
		"timer": BURN_DURATION + randf_range(-3.0, 4.0),
		"spread_cd": randf_range(2.2, 3.8),
		"pos": Vector3(wx, wy, wz)
	}

func is_burning_near(pos: Vector3, radius: float = 1.8) -> bool:
	for cell in _cells.values():
		var cpos: Vector3 = cell["pos"]
		if Vector2(cpos.x - pos.x, cpos.z - pos.z).length() <= radius:
			return true
	return false

func _process(delta: float) -> void:
	if _cells.is_empty():
		if _mm and _mm.visible_instance_count != 0:
			_mm.visible_instance_count = 0
		return

	var to_remove: Array[Vector2i] = []
	var to_spread: Array[Vector2i] = []

	for key in _cells.keys():
		var c: Dictionary = _cells[key]
		c["timer"] -= delta
		c["spread_cd"] -= delta
		if c["spread_cd"] <= 0.0:
			c["spread_cd"] = randf_range(3.0, 4.8)
			if _cells.size() < MAX_ACTIVE_CELLS - 6 and randf() < 0.52:
				var dirs := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
				var pick: Vector2i = dirs[randi() % dirs.size()]
				if Vector2(pick).dot(_wind_dir) >= -0.2:
					to_spread.append(key + pick)
		if c["timer"] <= 0.0:
			to_remove.append(key)

	for s in to_spread:
		_try_add_cell(s)
	for r in to_remove:
		_cells.erase(r)
		_scorched[r] = 45.0

	var expired_scorch: Array[Vector2i] = []
	for s in _scorched.keys():
		_scorched[s] -= delta
		if _scorched[s] <= 0.0:
			expired_scorch.append(s)
	for s in expired_scorch:
		_scorched.erase(s)

	_update_visuals()
	_dmg_tick += delta
	if _dmg_tick >= 0.5:
		_dmg_tick = 0.0
		_apply_fire_damage()

func _update_visuals() -> void:
	var idx := 0
	var t := Time.get_ticks_msec() * 0.008
	for c in _cells.values():
		if idx >= MAX_ACTIVE_CELLS:
			break
		var pos: Vector3 = c["pos"]
		var flicker := 0.8 + 0.35 * sin(t + pos.x * 2.1 + pos.z)
		var life_s := clampf(float(c["timer"]) / 4.0, 0.25, 1.0)
		var scl := Vector3(1.0 * life_s, flicker * life_s, 1.0)
		var xform := Transform3D(Basis.IDENTITY.scaled(scl), pos + Vector3(0.0, 0.9 * scl.y, 0.0))
		_mm.set_instance_transform(idx, xform)
		var col := Color(1.0, randf_range(0.35, 0.72), 0.1, 0.88)
		_mm.set_instance_color(idx, col)
		idx += 1
	_mm.visible_instance_count = idx

func _apply_fire_damage() -> void:
	for node in get_tree().get_nodes_in_group("flammable_actor"):
		if is_instance_valid(node) and node.has_method("apply_burn_damage"):
			if is_burning_near(node.global_position, 1.85):
				node.apply_burn_damage(8.0)
