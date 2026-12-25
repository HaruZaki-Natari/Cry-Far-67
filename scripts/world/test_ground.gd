extends Node3D

const TERRAIN_GRID: int = 40
const TERRAIN_SIZE: float = 80.0
const HALF_SIZE: float = TERRAIN_SIZE * 0.5
const CAMPFIRE_POS: Vector3 = Vector3(6.5, 0.0, 2.0)
const SHELTER_POS: Vector3 = Vector3(-9.5, 0.0, -4.5)
const FLAG_POS: Vector3 = Vector3(-4.5, 0.0, 3.0)

@onready var player: PlayerController = $Player
@onready var hud: HudController = $HUD
@onready var world_env: WorldEnvironment = $WorldEnvironment
@onready var terrain_body: StaticBody3D = $Terrain
@onready var terrain_mesh_inst: MeshInstance3D = $Terrain/MeshInstance3D
@onready var terrain_col: CollisionShape3D = $Terrain/CollisionShape3D
@onready var props_root: Node3D = $Props
@onready var colliders_root: Node3D = $PropColliders
@onready var backdrop_root: Node3D = $Backdrop
@onready var poi_root: Node3D = $PointsOfInterest
@onready var audio_sys: ProceduralAudio = $ProceduralAudio

var _fire_light: OmniLight3D = null
var _fire_particles: CPUParticles3D = null
var _fire_flicker_t: float = 0.0
var _rng := RandomNumberGenerator.new()

# อ้างอิงสำหรับระบบกราฟิก 4 โหมด (เปลี่ยนทันทีโดยไม่โหลดฉากใหม่)
var _tree_mmi_list: Array[MultiMeshInstance3D] = []
var _tree_colliders: Array[CollisionShape3D] = []
var _rock_mmi_list: Array[MultiMeshInstance3D] = []
var _rock_colliders: Array[CollisionShape3D] = []
var _grass_mmi: MultiMeshInstance3D = null
var _cloud_planes: Array[MeshInstance3D] = []


func _ready() -> void:
	_rng.seed = 67001
	_build_terrain()
	_build_boundary_walls()
	_build_backdrop_hills()
	_build_clouds()
	_build_trees_and_rocks()
	_build_grass_tufts()
	_build_crates_and_barrels()
	_build_points_of_interest()

	var spawn_x: float = 0.0
	var spawn_z: float = 12.0
	player.set_spawn_position(Vector3(spawn_x, _sample_terrain_height(spawn_x, spawn_z) + 0.15, spawn_z))
	hud.bind_player(player)

	EventBus.graphics_tier_changed.connect(_on_graphics_tier_changed)
	_apply_graphics_preset(Config.get_active_preset())


func _process(delta: float) -> void:
	if is_instance_valid(_fire_light):
		_fire_flicker_t += delta * 7.5
		var wave: float = sin(_fire_flicker_t) * 0.25 + sin(_fire_flicker_t * 2.3) * 0.15
		_fire_light.light_energy = 1.85 + wave

	for i in range(_cloud_planes.size()):
		var cl: MeshInstance3D = _cloud_planes[i]
		if is_instance_valid(cl) and cl.visible:
			cl.position.x += delta * (0.45 + float(i) * 0.22)
			if cl.position.x > 110.0:
				cl.position.x = -110.0


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED:
		if is_instance_valid(player):
			SaveSystem.save_game({"player": player.get_save_snapshot()})
		Config.save_config()


func _on_graphics_tier_changed(_tier: String, _is_auto: bool, preset: Dictionary) -> void:
	_apply_graphics_preset(preset)


func _apply_graphics_preset(preset: Dictionary) -> void:
	var fog_dist: float = float(preset.get("fog_distance", 85.0))
	var grass_target: int = int(preset.get("grass", 300))
	var tree_target: int = int(preset.get("trees", 280))
	var rock_target: int = int(preset.get("rocks", 100))
	var particle_budget: int = int(preset.get("particles", 140))
	var show_clouds: bool = bool(preset.get("clouds", true))

	if is_instance_valid(world_env) and world_env.environment != null:
		world_env.environment.fog_depth_begin = fog_dist * 0.45
		world_env.environment.fog_depth_end = fog_dist

	for cl: MeshInstance3D in _cloud_planes:
		if is_instance_valid(cl):
			cl.visible = show_clouds

	if is_instance_valid(_grass_mmi) and _grass_mmi.multimesh != null:
		_grass_mmi.multimesh.visible_instance_count = mini(grass_target, _grass_mmi.multimesh.instance_count)
		_grass_mmi.visibility_range_end = minf(fog_dist * 0.65, 58.0)

	# แบ่งจำนวนต้นไม้ 3 แบบรวมให้เท่ากับ tree_target (150 / 280 / 400)
	var active_trees: int = 0
	var tree_total_variants: int = maxi(1, _tree_mmi_list.size())
	for v in range(tree_total_variants):
		var mmi: MultiMeshInstance3D = _tree_mmi_list[v]
		if is_instance_valid(mmi) and mmi.multimesh != null:
			var share: int = tree_target / tree_total_variants
			if v < (tree_target % tree_total_variants):
				share += 1
			var vis_count: int = mini(share, mmi.multimesh.instance_count)
			mmi.multimesh.visible_instance_count = vis_count
			mmi.visibility_range_end = fog_dist + 8.0
			active_trees += vis_count

	for i in range(_tree_colliders.size()):
		var col: CollisionShape3D = _tree_colliders[i]
		if is_instance_valid(col):
			var variant_idx: int = i % tree_total_variants
			var order_in_variant: int = i / tree_total_variants
			var limit: int = _tree_mmi_list[variant_idx].multimesh.visible_instance_count if variant_idx < _tree_mmi_list.size() else 0
			col.disabled = order_in_variant >= limit

	# แบ่งจำนวนหิน 3 ขนาดรวมให้เท่ากับ rock_target (60 / 100 / 150)
	var rock_variants: int = maxi(1, _rock_mmi_list.size())
	for s in range(rock_variants):
		var rmmi: MultiMeshInstance3D = _rock_mmi_list[s]
		if is_instance_valid(rmmi) and rmmi.multimesh != null:
			var share_r: int = rock_target / rock_variants
			if s < (rock_target % rock_variants):
				share_r += 1
			rmmi.multimesh.visible_instance_count = mini(share_r, rmmi.multimesh.instance_count)
			rmmi.visibility_range_end = fog_dist + 5.0

	for i in range(_rock_colliders.size()):
		var rcol: CollisionShape3D = _rock_colliders[i]
		if is_instance_valid(rcol):
			var r_var: int = i % rock_variants
			var r_ord: int = i / rock_variants
			var r_lim: int = _rock_mmi_list[r_var].multimesh.visible_instance_count if r_var < _rock_mmi_list.size() else 0
			rcol.disabled = r_ord >= r_lim

	if is_instance_valid(_fire_particles):
		var ratio: float = float(particle_budget) / float(Config.BUDGET_MAX_PARTICLES)
		_fire_particles.amount = maxi(10, int(round(40.0 * ratio)))


func _sample_terrain_height(x: float, z: float) -> float:
	var raw_h: float = (
		sin(x * 0.11) * cos(z * 0.10) * 1.35 +
		sin((x + z) * 0.21) * 0.55 +
		cos(x * 0.28 - z * 0.19) * 0.30 +
		1.0
	)
	raw_h = clampf(raw_h, 0.0, 2.95)

	var flat_zones: Array[Dictionary] = [
		{"pos": Vector2(0.0, 12.0), "r": 6.0, "h": 0.45},
		{"pos": Vector2(CAMPFIRE_POS.x, CAMPFIRE_POS.z), "r": 4.5, "h": 0.65},
		{"pos": Vector2(SHELTER_POS.x, SHELTER_POS.z), "r": 5.0, "h": 0.70},
		{"pos": Vector2(10.0, -12.0), "r": 6.8, "h": 0.60},
	]
	var p2 := Vector2(x, z)
	for zone: Dictionary in flat_zones:
		var zp: Vector2 = zone["pos"]
		var zr: float = zone["r"]
		var zh: float = zone["h"]
		var d: float = p2.distance_to(zp)
		if d < zr:
			var t: float = clampf(d / zr, 0.0, 1.0)
			t = t * t * (3.0 - 2.0 * t)
			raw_h = lerpf(zh, raw_h, t)
	return raw_h


func _build_terrain() -> void:
	var verts := PackedVector3Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()

	var verts_per_side: int = TERRAIN_GRID + 1
	var step: float = TERRAIN_SIZE / float(TERRAIN_GRID)
	var green_col := Color(0.28, 0.45, 0.21)
	var brown_col := Color(0.50, 0.41, 0.28)

	for gz in range(verts_per_side):
		for gx in range(verts_per_side):
			var wx: float = -HALF_SIZE + float(gx) * step
			var wz: float = -HALF_SIZE + float(gz) * step
			var wy: float = _sample_terrain_height(wx, wz)
			verts.append(Vector3(wx, wy, wz))
			uvs.append(Vector2(wx / 8.0, wz / 8.0))
			var blend: float = clampf((wy - 0.5) / 2.2, 0.0, 1.0)
			colors.append(green_col.lerp(brown_col, blend * 0.72))

	for gz in range(TERRAIN_GRID):
		for gx in range(TERRAIN_GRID):
			var i0: int = gz * verts_per_side + gx
			var i1: int = i0 + 1
			var i2: int = i0 + verts_per_side
			var i3: int = i2 + 1
			indices.append_array([i0, i1, i2, i1, i3, i2])

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for idx: int in indices:
		st.set_color(colors[idx])
		st.set_uv(uvs[idx])
		st.add_vertex(verts[idx])
	st.generate_normals()
	var arr_mesh: ArrayMesh = st.commit()

	terrain_mesh_inst.mesh = arr_mesh
	terrain_mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	terrain_mesh_inst.material_override = _create_grass_noise_material()
	terrain_col.shape = arr_mesh.create_trimesh_shape()


func _create_grass_noise_material() -> StandardMaterial3D:
	var img: Image = Image.create(256, 256, false, Image.FORMAT_RGB8)
	var nr := RandomNumberGenerator.new()
	nr.seed = 404
	for y in range(256):
		for x in range(256):
			var blade: float = sin(float(x) * 0.35) * cos(float(y) * 0.25) * 0.06
			var grain: float = nr.randf_range(-0.07, 0.07)
			var shade: float = clampf(0.88 + blade + grain, 0.72, 1.0)
			img.set_pixel(x, y, Color(shade, shade * 1.02, shade * 0.94))
	img.generate_mipmaps()
	var tex: ImageTexture = ImageTexture.create_from_image(img)

	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = tex
	mat.roughness = 0.95
	return mat


func _build_boundary_walls() -> void:
	var half_wall: float = HALF_SIZE - 0.5
	var wall_specs: Array[Dictionary] = [
		{"pos": Vector3(0, 4, -half_wall), "size": Vector3(TERRAIN_SIZE, 10, 1)},
		{"pos": Vector3(0, 4, half_wall), "size": Vector3(TERRAIN_SIZE, 10, 1)},
		{"pos": Vector3(-half_wall, 4, 0), "size": Vector3(1, 10, TERRAIN_SIZE)},
		{"pos": Vector3(half_wall, 4, 0), "size": Vector3(1, 10, TERRAIN_SIZE)},
	]
	for spec: Dictionary in wall_specs:
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = spec["size"]
		col.shape = box
		col.position = spec["pos"]
		terrain_body.add_child(col)


func _build_backdrop_hills() -> void:
	var layers: Array[Dictionary] = [
		{"radius": 95.0, "height": 18.0, "col": Color(0.36, 0.48, 0.42), "seed": 11},
		{"radius": 118.0, "height": 27.0, "col": Color(0.45, 0.56, 0.54), "seed": 22},
		{"radius": 142.0, "height": 38.0, "col": Color(0.56, 0.65, 0.66), "seed": 33},
	]
	var segments: int = 36
	for layer: Dictionary in layers:
		var rad: float = layer["radius"]
		var max_h: float = layer["height"]
		var lseed: int = layer["seed"]
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in range(segments):
			var a0: float = (float(i) / float(segments)) * TAU
			var a1: float = (float(i + 1) / float(segments)) * TAU
			var h0: float = max_h * (0.45 + 0.55 * absf(sin(a0 * 4.0 + float(lseed))))
			var h1: float = max_h * (0.45 + 0.55 * absf(sin(a1 * 4.0 + float(lseed))))
			var p0 := Vector3(cos(a0) * rad, -4.0, sin(a0) * rad)
			var p1 := Vector3(cos(a1) * rad, -4.0, sin(a1) * rad)
			var p2 := Vector3(cos(a0) * rad, h0, sin(a0) * rad)
			var p3 := Vector3(cos(a1) * rad, h1, sin(a1) * rad)
			st.add_vertex(p0); st.add_vertex(p2); st.add_vertex(p1)
			st.add_vertex(p1); st.add_vertex(p2); st.add_vertex(p3)
		st.generate_normals()
		var mesh_inst := MeshInstance3D.new()
		mesh_inst.mesh = st.commit()
		mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = layer["col"]
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mesh_inst.material_override = mat
		backdrop_root.add_child(mesh_inst)


func _build_clouds() -> void:
	# ระนาบเมฆ 2 ชั้นบนฟ้า เปิด/ปิดตามระดับกราฟิก (ต่ำ = ปิด, กลาง/สูง = เปิด)
	var cloud_mat := StandardMaterial3D.new()
	cloud_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cloud_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cloud_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	cloud_mat.albedo_color = Color(0.98, 0.99, 1.0, 0.42)

	var cloud_specs: Array[Dictionary] = [
		{"pos": Vector3(-25.0, 36.0, -35.0), "size": Vector2(42.0, 18.0)},
		{"pos": Vector3(30.0, 42.0, 22.0), "size": Vector2(54.0, 22.0)},
	]
	for i in range(cloud_specs.size()):
		var sp: Dictionary = cloud_specs[i]
		var qm := QuadMesh.new()
		qm.size = sp["size"]
		qm.orientation = PlaneMesh.FACE_Y
		var mi := MeshInstance3D.new()
		mi.name = "Cloud_%d" % i
		mi.mesh = qm
		mi.position = sp["pos"]
		mi.material_override = cloud_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		backdrop_root.add_child(mi)
		_cloud_planes.append(mi)


func _build_trees_and_rocks() -> void:
	var used_positions: Array[Vector2] = [
		Vector2(0.0, 12.0),
		Vector2(CAMPFIRE_POS.x, CAMPFIRE_POS.z),
		Vector2(SHELTER_POS.x, SHELTER_POS.z),
		Vector2(FLAG_POS.x, FLAG_POS.z),
		Vector2(10.0, -12.0),
	]

	# ต้นไม้ 400 ต้น (ต่ำ 150 / กลาง 280 / สูง 400) ใน 3 MultiMesh
	var tree_mat := StandardMaterial3D.new()
	tree_mat.vertex_color_use_as_albedo = true
	tree_mat.roughness = 0.92

	var tree_meshes: Array[ArrayMesh] = [
		_create_tree_mesh(0.24, 2.2, 1.35, 2.5, Color(0.18, 0.36, 0.16)),
		_create_tree_mesh(0.20, 2.6, 1.15, 2.9, Color(0.22, 0.42, 0.18)),
		_create_tree_mesh(0.28, 1.8, 1.50, 2.1, Color(0.25, 0.38, 0.15)),
	]
	var tree_transforms: Array[Array] = [[], [], []]

	var placed_trees: int = 0
	var attempts: int = 0
	while placed_trees < 400 and attempts < 3600:
		attempts += 1
		var rx: float = _rng.randf_range(-HALF_SIZE + 2.0, HALF_SIZE - 2.0)
		var rz: float = _rng.randf_range(-HALF_SIZE + 2.0, HALF_SIZE - 2.0)
		if not _is_clear_spot(Vector2(rx, rz), used_positions, 2.3):
			continue
		used_positions.append(Vector2(rx, rz))
		var ry: float = _sample_terrain_height(rx, rz)
		var variant: int = placed_trees % 3
		var yaw: float = _rng.randf_range(0.0, TAU)
		var sc: float = _rng.randf_range(0.85, 1.20)
		var xform := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * sc), Vector3(rx, ry - 0.1, rz))
		tree_transforms[variant].append(xform)
		_tree_colliders.append(_add_cylinder_collider(Vector3(rx, ry + 1.1, rz), 0.28 * sc, 2.4 * sc))
		placed_trees += 1

	for v in range(3):
		var mmi: MultiMeshInstance3D = _create_multimesh("Trees_Var%d" % v, tree_meshes[v], tree_mat, tree_transforms[v])
		if mmi != null:
			_tree_mmi_list.append(mmi)

	# หิน 150 ก้อน (ต่ำ 60 / กลาง 100 / สูง 150) ใน 3 MultiMesh
	var rock_mat := StandardMaterial3D.new()
	rock_mat.vertex_color_use_as_albedo = true
	rock_mat.roughness = 0.95
	var rock_mesh: ArrayMesh = _create_rock_mesh()
	var rock_scales: Array[float] = [0.55, 0.95, 1.45]
	var rock_transforms: Array[Array] = [[], [], []]

	var placed_rocks: int = 0
	attempts = 0
	while placed_rocks < 150 and attempts < 2200:
		attempts += 1
		var rx: float = _rng.randf_range(-HALF_SIZE + 2.0, HALF_SIZE - 2.0)
		var rz: float = _rng.randf_range(-HALF_SIZE + 2.0, HALF_SIZE - 2.0)
		if not _is_clear_spot(Vector2(rx, rz), used_positions, 1.8):
			continue
		used_positions.append(Vector2(rx, rz))
		var ry: float = _sample_terrain_height(rx, rz)
		var size_idx: int = placed_rocks % 3
		var sc: float = rock_scales[size_idx] * _rng.randf_range(0.9, 1.15)
		var yaw: float = _rng.randf_range(0.0, TAU)
		var xform := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(sc, sc * 0.72, sc)), Vector3(rx, ry + 0.12 * sc, rz))
		rock_transforms[size_idx].append(xform)
		_rock_colliders.append(_add_sphere_collider(Vector3(rx, ry + 0.28 * sc, rz), 0.72 * sc))
		placed_rocks += 1

	for s in range(3):
		var rmmi: MultiMeshInstance3D = _create_multimesh("Rocks_Size%d" % s, rock_mesh, rock_mat, rock_transforms[s])
		if rmmi != null:
			_rock_mmi_list.append(rmmi)


func _build_grass_tufts() -> void:
	# หญ้า 600 จุด (ต่ำ 150 / กลาง 300 / สูง 600)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var col_base := Color(0.22, 0.36, 0.14)
	var col_tip := Color(0.42, 0.62, 0.24)
	var half_w: float = 0.32
	var h: float = 0.45
	for angle: float in [0.0, PI * 0.5]:
		var dx: float = cos(angle) * half_w
		var dz: float = sin(angle) * half_w
		var bl := Vector3(-dx, 0.0, -dz)
		var br := Vector3(dx, 0.0, dz)
		var tl := Vector3(-dx * 0.65, h, -dz * 0.65)
		var tr := Vector3(dx * 0.65, h, dz * 0.65)
		st.set_color(col_base); st.add_vertex(bl)
		st.set_color(col_base); st.add_vertex(br)
		st.set_color(col_tip); st.add_vertex(tl)
		st.set_color(col_base); st.add_vertex(br)
		st.set_color(col_tip); st.add_vertex(tr)
		st.set_color(col_tip); st.add_vertex(tl)
	st.generate_normals()
	var grass_mesh: ArrayMesh = st.commit()

	var grass_mat := StandardMaterial3D.new()
	grass_mat.vertex_color_use_as_albedo = true
	grass_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	grass_mat.roughness = 0.9

	var transforms: Array = []
	for i in range(600):
		var gx: float = _rng.randf_range(-HALF_SIZE + 1.5, HALF_SIZE - 1.5)
		var gz: float = _rng.randf_range(-HALF_SIZE + 1.5, HALF_SIZE - 1.5)
		var gy: float = _sample_terrain_height(gx, gz)
		var yaw: float = _rng.randf_range(0.0, TAU)
		var sc: float = _rng.randf_range(0.8, 1.35)
		transforms.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * sc), Vector3(gx, gy - 0.02, gz)))
	_grass_mmi = _create_multimesh("GrassTufts", grass_mesh, grass_mat, transforms)


func _build_crates_and_barrels() -> void:
	var crate_mesh := BoxMesh.new()
	crate_mesh.size = Vector3.ONE
	var crate_mat := StandardMaterial3D.new()
	crate_mat.albedo_color = Color(0.55, 0.39, 0.22)
	crate_mat.roughness = 0.85

	var barrel_mesh := CylinderMesh.new()
	barrel_mesh.top_radius = 0.42
	barrel_mesh.bottom_radius = 0.42
	barrel_mesh.height = 1.1
	barrel_mesh.radial_segments = 10
	barrel_mesh.rings = 1
	var barrel_mat := StandardMaterial3D.new()
	barrel_mat.albedo_color = Color(0.36, 0.40, 0.44)
	barrel_mat.roughness = 0.72

	var crate_specs: Array[Dictionary] = [
		{"pos": Vector3(-3.0, 0.0, 8.0), "size": Vector3(1.4, 1.0, 1.4)},
		{"pos": Vector3(-1.4, 0.0, 7.8), "size": Vector3(1.4, 1.8, 1.4)},
		{"pos": Vector3(3.0, 0.0, 7.5), "size": Vector3(1.6, 1.1, 1.6)},
		{"pos": Vector3(-8.5, 0.0, -1.5), "size": Vector3(1.3, 0.9, 1.3)},
		{"pos": Vector3(10.0, 0.0, -7.0), "size": Vector3(2.2, 1.2, 2.2)},
		{"pos": Vector3(10.0, 0.0, -9.5), "size": Vector3(2.2, 2.4, 2.2)},
		{"pos": Vector3(10.0, 0.0, -12.0), "size": Vector3(2.2, 3.6, 2.2)},
		{"pos": Vector3(10.0, 0.0, -14.8), "size": Vector3(2.8, 4.9, 2.8)},
	]

	var crate_transforms: Array = []
	for spec: Dictionary in crate_specs:
		var p: Vector3 = spec["pos"]
		var sz: Vector3 = spec["size"]
		var ground_y: float = _sample_terrain_height(p.x, p.z)
		var center := Vector3(p.x, ground_y + sz.y * 0.5, p.z)
		crate_transforms.append(Transform3D(Basis().scaled(sz), center))
		_add_box_collider(center, sz)
	_create_multimesh("WoodenCrates", crate_mesh, crate_mat, crate_transforms)

	var barrel_positions: Array[Vector2] = [
		Vector2(4.2, 3.8),
		Vector2(5.1, 3.4),
		Vector2(-7.2, -3.2),
		Vector2(8.2, -6.8),
	]
	var barrel_transforms: Array = []
	for bp: Vector2 in barrel_positions:
		var ground_y: float = _sample_terrain_height(bp.x, bp.y)
		var center := Vector3(bp.x, ground_y + 0.55, bp.y)
		barrel_transforms.append(Transform3D(Basis(), center))
		_add_cylinder_collider(center, 0.42, 1.1)
	_create_multimesh("Barrels", barrel_mesh, barrel_mat, barrel_transforms)


func _build_points_of_interest() -> void:
	_build_campfire()
	_build_wooden_shelter()
	_build_cloth_flag()


func _build_campfire() -> void:
	var cy: float = _sample_terrain_height(CAMPFIRE_POS.x, CAMPFIRE_POS.z)
	var base_pos := Vector3(CAMPFIRE_POS.x, cy, CAMPFIRE_POS.z)

	var fire_root := Node3D.new()
	fire_root.name = "Campfire"
	fire_root.position = base_pos
	poi_root.add_child(fire_root)

	var log_mesh := CylinderMesh.new()
	log_mesh.top_radius = 0.08
	log_mesh.bottom_radius = 0.09
	log_mesh.height = 0.85
	log_mesh.radial_segments = 6
	log_mesh.rings = 1
	var log_mat := StandardMaterial3D.new()
	log_mat.albedo_color = Color(0.28, 0.17, 0.09)
	log_mat.roughness = 0.95

	var log_transforms: Array = []
	for i in range(5):
		var ang: float = (float(i) / 5.0) * TAU
		var b := Basis(Vector3.UP, ang) * Basis(Vector3.RIGHT, deg_to_rad(72.0))
		log_transforms.append(Transform3D(b, Vector3(cos(ang) * 0.24, 0.12, sin(ang) * 0.24)))
	_create_multimesh("CampfireLogs", log_mesh, log_mat, log_transforms, fire_root)

	_fire_light = OmniLight3D.new()
	_fire_light.light_color = Color(1.0, 0.56, 0.20)
	_fire_light.light_energy = 1.85
	_fire_light.omni_range = 8.5
	_fire_light.shadow_enabled = false
	_fire_light.position = Vector3(0.0, 0.65, 0.0)
	fire_root.add_child(_fire_light)

	var p_mat := StandardMaterial3D.new()
	p_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	p_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	p_mat.vertex_color_use_as_albedo = true
	p_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	var p_mesh := QuadMesh.new()
	p_mesh.size = Vector2(0.22, 0.22)
	p_mesh.material = p_mat

	var grad := Gradient.new()
	grad.set_color(0, Color(1.0, 0.85, 0.28, 0.92))
	grad.set_color(1, Color(0.9, 0.22, 0.05, 0.0))

	_fire_particles = CPUParticles3D.new()
	_fire_particles.amount = 32
	_fire_particles.lifetime = 1.05
	_fire_particles.mesh = p_mesh
	_fire_particles.direction = Vector3(0, 1, 0)
	_fire_particles.spread = 20.0
	_fire_particles.initial_velocity_min = 0.8
	_fire_particles.initial_velocity_max = 1.5
	_fire_particles.gravity = Vector3(0, 0.65, 0)
	_fire_particles.scale_amount_min = 0.6
	_fire_particles.scale_amount_max = 1.25
	_fire_particles.color_ramp = grad
	_fire_particles.position = Vector3(0.0, 0.22, 0.0)
	fire_root.add_child(_fire_particles)

	audio_sys.attach_campfire(base_pos + Vector3(0.0, 0.3, 0.0))


func _build_wooden_shelter() -> void:
	var sy: float = _sample_terrain_height(SHELTER_POS.x, SHELTER_POS.z)
	var base := Vector3(SHELTER_POS.x, sy, SHELTER_POS.z)

	var post_mesh := BoxMesh.new()
	post_mesh.size = Vector3(0.18, 2.5, 0.18)
	var post_mat := StandardMaterial3D.new()
	post_mat.albedo_color = Color(0.42, 0.28, 0.16)
	post_mat.roughness = 0.9

	var offsets: Array[Vector2] = [
		Vector2(-1.4, -1.4), Vector2(1.4, -1.4),
		Vector2(-1.4, 1.4), Vector2(1.4, 1.4),
	]
	var post_transforms: Array = []
	for off: Vector2 in offsets:
		var pos := base + Vector3(off.x, 1.2, off.y)
		post_transforms.append(Transform3D(Basis(), pos))
		_add_box_collider(pos, Vector3(0.24, 2.5, 0.24))
	_create_multimesh("ShelterPosts", post_mesh, post_mat, post_transforms, poi_root)

	var roof := MeshInstance3D.new()
	roof.name = "ShelterRoof"
	var roof_mesh := BoxMesh.new()
	roof_mesh.size = Vector3(3.4, 0.22, 3.4)
	roof.mesh = roof_mesh
	roof.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var roof_mat := StandardMaterial3D.new()
	roof_mat.albedo_color = Color(0.22, 0.42, 0.18)
	roof_mat.roughness = 0.95
	roof.material_override = roof_mat
	roof.position = base + Vector3(0.0, 2.48, 0.0)
	roof.rotation_degrees = Vector3(8.0, 0.0, 0.0)
	poi_root.add_child(roof)


func _build_cloth_flag() -> void:
	var fy: float = _sample_terrain_height(FLAG_POS.x, FLAG_POS.z)
	var base := Vector3(FLAG_POS.x, fy, FLAG_POS.z)

	var pole := MeshInstance3D.new()
	pole.name = "FlagPole"
	var pole_mesh := CylinderMesh.new()
	pole_mesh.top_radius = 0.04
	pole_mesh.bottom_radius = 0.05
	pole_mesh.height = 3.2
	pole_mesh.radial_segments = 6
	pole_mesh.rings = 1
	pole.mesh = pole_mesh
	pole.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pole_mat := StandardMaterial3D.new()
	pole_mat.albedo_color = Color(0.45, 0.34, 0.22)
	pole.material_override = pole_mat
	pole.position = base + Vector3(0.0, 1.6, 0.0)
	poi_root.add_child(pole)
	_add_cylinder_collider(base + Vector3(0.0, 1.6, 0.0), 0.1, 3.2)

	var cloth := MeshInstance3D.new()
	cloth.name = "FlagCloth"
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w: float = 1.2
	var h: float = 0.7
	for seg in range(2):
		var u0: float = float(seg) * 0.5
		var u1: float = float(seg + 1) * 0.5
		var x0: float = u0 * w
		var x1: float = u1 * w
		st.set_uv(Vector2(u0, 0.0)); st.add_vertex(Vector3(x0, 0.0, 0.0))
		st.set_uv(Vector2(u1, 0.0)); st.add_vertex(Vector3(x1, 0.0, 0.0))
		st.set_uv(Vector2(u0, 1.0)); st.add_vertex(Vector3(x0, -h, 0.0))
		st.set_uv(Vector2(u1, 0.0)); st.add_vertex(Vector3(x1, 0.0, 0.0))
		st.set_uv(Vector2(u1, 1.0)); st.add_vertex(Vector3(x1, -h, 0.0))
		st.set_uv(Vector2(u0, 1.0)); st.add_vertex(Vector3(x0, -h, 0.0))
	st.generate_normals()
	cloth.mesh = st.commit()
	cloth.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode cull_disabled, specular_disabled;

void vertex() {
	float wave = sin(TIME * 4.5 + UV.x * 5.2) * 0.14 * UV.x;
	float lift = cos(TIME * 3.1 + UV.x * 3.8) * 0.04 * UV.x;
	VERTEX.z += wave;
	VERTEX.y += lift;
}

void fragment() {
	vec3 col_a = vec3(0.86, 0.24, 0.16);
	vec3 col_b = vec3(0.95, 0.78, 0.30);
	ALBEDO = (UV.y > 0.38 && UV.y < 0.62) ? col_b : col_a;
}
"""
	var sh_mat := ShaderMaterial.new()
	sh_mat.shader = sh
	cloth.material_override = sh_mat
	cloth.position = base + Vector3(0.0, 3.1, 0.0)
	poi_root.add_child(cloth)


func _create_tree_mesh(trunk_r: float, trunk_h: float, crown_r: float, crown_h: float, leaf_col: Color) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bark_col := Color(0.36, 0.23, 0.13)
	var sides: int = 6

	for i in range(sides):
		var a0: float = (float(i) / float(sides)) * TAU
		var a1: float = (float(i + 1) / float(sides)) * TAU
		var b0 := Vector3(cos(a0) * trunk_r, 0.0, sin(a0) * trunk_r)
		var b1 := Vector3(cos(a1) * trunk_r, 0.0, sin(a1) * trunk_r)
		var t0 := Vector3(cos(a0) * trunk_r * 0.75, trunk_h, sin(a0) * trunk_r * 0.75)
		var t1 := Vector3(cos(a1) * trunk_r * 0.75, trunk_h, sin(a1) * trunk_r * 0.75)
		st.set_color(bark_col); st.add_vertex(b0)
		st.set_color(bark_col); st.add_vertex(b1)
		st.set_color(bark_col); st.add_vertex(t0)
		st.set_color(bark_col); st.add_vertex(b1)
		st.set_color(bark_col); st.add_vertex(t1)
		st.set_color(bark_col); st.add_vertex(t0)

	for tier in range(2):
		var base_y: float = trunk_h * (0.72 if tier == 0 else 1.15)
		var r: float = crown_r * (1.0 if tier == 0 else 0.72)
		var top_y: float = base_y + crown_h * (0.65 if tier == 0 else 0.55)
		var tier_col: Color = leaf_col if tier == 0 else leaf_col.lightened(0.12)
		var apex := Vector3(0.0, top_y, 0.0)
		for i in range(sides):
			var a0: float = (float(i) / float(sides)) * TAU
			var a1: float = (float(i + 1) / float(sides)) * TAU
			var p0 := Vector3(cos(a0) * r, base_y, sin(a0) * r)
			var p1 := Vector3(cos(a1) * r, base_y, sin(a1) * r)
			st.set_color(tier_col); st.add_vertex(p0)
			st.set_color(tier_col); st.add_vertex(p1)
			st.set_color(tier_col); st.add_vertex(apex)

	st.generate_normals()
	return st.commit()


func _create_rock_mesh() -> ArrayMesh:
	var sphere := SphereMesh.new()
	sphere.radius = 0.75
	sphere.height = 1.25
	sphere.radial_segments = 6
	sphere.rings = 2
	var arrays: Array = sphere.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors := PackedColorArray()
	colors.resize(verts.size())
	for i in range(verts.size()):
		var v: Vector3 = verts[i]
		var jitter: float = 0.85 + 0.25 * sin(v.x * 5.0 + v.z * 4.0)
		verts[i] = Vector3(v.x * jitter, v.y * (0.85 + 0.15 * cos(v.z * 3.0)), v.z * jitter)
		var shade: float = clampf(0.42 + (v.y * 0.12), 0.32, 0.58)
		colors[i] = Color(shade, shade * 0.98, shade * 0.94)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = colors
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return am


func _create_multimesh(node_name: String, mesh_res: Mesh, mat: Material, transforms: Array, parent_node: Node = null) -> MultiMeshInstance3D:
	if transforms.is_empty():
		return null
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh_res
	mm.instance_count = transforms.size()
	mm.visible_instance_count = transforms.size()
	for i in range(transforms.size()):
		mm.set_instance_transform(i, transforms[i])

	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if parent_node != null:
		parent_node.add_child(mmi)
	else:
		props_root.add_child(mmi)
	return mmi


func _add_cylinder_collider(pos: Vector3, radius: float, height: float) -> CollisionShape3D:
	var body := StaticBody3D.new()
	body.position = pos
	var col := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = height
	col.shape = shape
	body.add_child(col)
	colliders_root.add_child(body)
	return col


func _add_sphere_collider(pos: Vector3, radius: float) -> CollisionShape3D:
	var body := StaticBody3D.new()
	body.position = pos
	var col := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = radius
	col.shape = shape
	body.add_child(col)
	colliders_root.add_child(body)
	return col


func _add_box_collider(pos: Vector3, size: Vector3) -> CollisionShape3D:
	var body := StaticBody3D.new()
	body.position = pos
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)
	colliders_root.add_child(body)
	return col


func _is_clear_spot(candidate: Vector2, existing: Array[Vector2], min_dist: float) -> bool:
	for p: Vector2 in existing:
		if candidate.distance_to(p) < min_dist:
			return false
	return true
