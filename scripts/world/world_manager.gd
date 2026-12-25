extends Node3D

const WORLD_SIZE := 400.0
const HALF_WORLD := 200.0
const GRID_RES := 80
const WATER_LEVEL := -1.8
const LAKE_CENTER := Vector2(-42.0, 74.0)
const LAKE_HALF := Vector2(44.0, 44.0)

const CAMPFIRE_POS := Vector3(8.0, 0.0, 6.0)
const RADIO_TOWER_POS := Vector3(-76.0, 0.0, -52.0)
const OUTPOST_POS := Vector3(106.0, 0.0, -78.0)
const JEEP_SPAWN := Vector3(26.0, 0.0, 16.0)
const BOAT_SPAWN := Vector3(-28.0, WATER_LEVEL + 0.25, 42.0)

var day_time_hours: float = 8.0 # starts 08:00
var day_cycle_speed: float = 24.0 / 960.0 # 16 real minutes per full 24h cycle
var radio_unlocked: bool = false
var outpost_captured: bool = false
var alarm_broken: bool = false
var alarm_active: bool = false
var reinforcements_called: bool = false

var _sun: DirectionalLight3D
var _sky_mat: ProceduralSkyMaterial
var _env: Environment
var _clouds: Array[MeshInstance3D] = []
var _trees_mm: MultiMeshInstance3D
var _rocks_mm: MultiMeshInstance3D
var _grass_mm: MultiMeshInstance3D
var _camp_light: OmniLight3D
var _flag_mesh: MeshInstance3D
var _flag_raised: bool = false
var _capture_progress: float = 0.0
var _capture_ring: MeshInstance3D
var _alarm_box: StaticBody3D
var _alarm_beacon: MeshInstance3D
var _alarm_timer: float = 0.0
var _phase_last: String = ""

var _grass_positions: Array[Vector3] = []
var _tree_positions: Array[Vector3] = []
var _loot_boxes: Array[Dictionary] = []
var _barrels: Array[StaticBody3D] = []

func _ready() -> void:
	EventBus.graphics_changed.connect(_on_graphics_changed)
	_build_sky_and_lighting()
	_build_terrain()
	_build_water()
	_build_distant_mountains()
	_build_nature_multimeshes()
	_build_campfire()
	_build_radio_tower()
	_build_outpost()
	_build_loot_caches()
	_on_graphics_changed(Config.get_effective_tier(), Config.get_preset())

func _process(delta: float) -> void:
	day_time_hours += delta * day_cycle_speed
	if day_time_hours >= 24.0:
		day_time_hours -= 24.0
	_update_day_night()

	# Drift clouds gently
	for c in _clouds:
		c.position.x += delta * 2.4
		if c.position.x > 260.0:
			c.position.x = -260.0

	# Campfire flicker
	if _camp_light:
		var t := Time.get_ticks_msec() * 0.012
		_camp_light.light_energy = 1.6 + sin(t) * 0.25 + cos(t * 2.3) * 0.15

	if alarm_active and not alarm_broken:
		_alarm_timer -= delta
		if _alarm_beacon:
			_alarm_beacon.visible = fmod(Time.get_ticks_msec() * 0.006, 1.0) > 0.45
		if _alarm_timer <= 0.0:
			set_alarm_active(false)
	elif _alarm_beacon:
		_alarm_beacon.visible = false

func get_height_at(x: float, z: float) -> float:
	# Smooth scenic valley with lake basin, central meadow, and surrounding ridges
	var rx := x / HALF_WORLD
	var rz := z / HALF_WORLD
	var r := sqrt(rx * rx + rz * rz)
	var base := sin(x * 0.025) * cos(z * 0.022) * 3.8 + sin(x * 0.06 + z * 0.05) * 1.4
	# Perimeter boundary rise
	var rim := pow(maxf(0.0, r - 0.72), 2.0) * 38.0
	# Flatten spawn & outpost pads gently
	var spawn_dist := Vector2(x, z).length()
	var spawn_flat := exp(-pow(spawn_dist / 24.0, 2.0))
	var outpost_dist := Vector2(x - OUTPOST_POS.x, z - OUTPOST_POS.z).length()
	var outpost_flat := exp(-pow(outpost_dist / 28.0, 2.0))
	var tower_dist := Vector2(x - RADIO_TOWER_POS.x, z - RADIO_TOWER_POS.z).length()
	var tower_hill := exp(-pow(tower_dist / 24.0, 2.0)) * 7.5
	var lake_dist := Vector2((x - LAKE_CENTER.x) / 42.0, (z - LAKE_CENTER.y) / 42.0).length()
	var lake_dip := exp(-pow(lake_dist / 0.85, 2.2)) * 6.2
	var h := base * (1.0 - maxf(spawn_flat, outpost_flat) * 0.78) + rim + tower_hill - lake_dip
	# Keep outpost pad slightly elevated and flat
	h = lerpf(h, 2.2, outpost_flat * 0.82)
	h = lerpf(h, 0.4, spawn_flat * 0.75)
	return h

func get_water_depth(x: float, z: float) -> float:
	var h := get_height_at(x, z)
	return maxf(0.0, WATER_LEVEL - h)

func is_in_bush(pos: Vector3) -> bool:
	for gp in _grass_positions:
		if Vector2(gp.x - pos.x, gp.z - pos.z).length_squared() < 9.0:
			return true
	return false

func _make_noise_texture() -> ImageTexture:
	var img := Image.create(256, 256, false, Image.FORMAT_RGB8)
	var noise := FastNoiseLite.new()
	noise.seed = 6701
	noise.frequency = 0.06
	for y in 256:
		for x in 256:
			var n := noise.get_noise_2d(float(x), float(y)) * 0.5 + 0.5
			var v := lerpf(0.84, 1.0, n)
			img.set_pixel(x, y, Color(v, v, v))
	return ImageTexture.create_from_image(img)

func _build_sky_and_lighting() -> void:
	var we := WorldEnvironment.new()
	_env = Environment.new()
	_sky_mat = ProceduralSkyMaterial.new()
	_sky_mat.sky_top_color = Color(0.24, 0.54, 0.88)
	_sky_mat.sky_horizon_color = Color(0.72, 0.84, 0.94)
	_sky_mat.ground_bottom_color = Color(0.18, 0.22, 0.16)
	_sky_mat.ground_horizon_color = Color(0.45, 0.55, 0.42)
	var sky := Sky.new()
	sky.sky_material = _sky_mat
	_env.background_mode = Environment.BG_SKY
	_env.sky = sky
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_env.ambient_light_energy = 0.55
	_env.fog_enabled = true
	_env.fog_mode = Environment.FOG_MODE_DEPTH
	_env.fog_light_color = Color(0.72, 0.82, 0.9)
	_env.fog_depth_begin = 28.0
	_env.fog_depth_end = 88.0
	we.environment = _env
	add_child(we)

	_sun = DirectionalLight3D.new()
	_sun.shadow_enabled = false
	_sun.light_energy = 1.15
	_sun.rotation_degrees = Vector3(-42.0, -35.0, 0.0)
	add_child(_sun)

	# 2 low-cost scrolling cloud planes
	var cloud_mesh := PlaneMesh.new()
	cloud_mesh.size = Vector2(95.0, 48.0)
	var cloud_mat := StandardMaterial3D.new()
	cloud_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cloud_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cloud_mat.albedo_color = Color(0.98, 0.98, 1.0, 0.35)
	cloud_mesh.material = cloud_mat
	for i in 2:
		var c := MeshInstance3D.new()
		c.mesh = cloud_mesh
		c.position = Vector3(-110.0 + float(i) * 180.0, 56.0 + float(i) * 8.0, -60.0 + float(i) * 90.0)
		add_child(c)
		_clouds.append(c)

func _update_day_night() -> void:
	var phase := "กลางวัน"
	if day_time_hours < 5.5 or day_time_hours >= 20.0:
		phase = "กลางคืน"
	elif day_time_hours < 7.5:
		phase = "รุ่งสาง"
	elif day_time_hours >= 17.5:
		phase = "พลบค่ำ"

	var sun_t := (day_time_hours - 6.0) / 12.0 # 0 at 6am, 1 at 6pm
	var is_night := day_time_hours < 5.8 or day_time_hours > 18.6
	if not is_night:
		var elev := sin(clampf(sun_t, 0.02, 0.98) * PI)
		_sun.rotation_degrees = Vector3(-12.0 - elev * 62.0, -45.0 + sun_t * 90.0, 0.0)
		_sun.light_energy = lerpf(0.42, 1.2, elev)
		_sun.light_color = Color(1.0, 0.68, 0.44).lerp(Color(1.0, 0.97, 0.9), clampf(elev * 1.5, 0.0, 1.0))
		_sky_mat.sky_top_color = Color(0.24, 0.48, 0.78).lerp(Color(0.22, 0.56, 0.92), elev)
		_sky_mat.sky_horizon_color = Color(0.88, 0.64, 0.48).lerp(Color(0.72, 0.84, 0.95), elev)
		_env.ambient_light_energy = lerpf(0.42, 0.62, elev)
		_env.fog_light_color = _sky_mat.sky_horizon_color
	else:
		_sun.rotation_degrees = Vector3(-48.0, 120.0, 0.0)
		_sun.light_energy = 0.22
		_sun.light_color = Color(0.62, 0.74, 0.98)
		_sky_mat.sky_top_color = Color(0.05, 0.08, 0.16)
		_sky_mat.sky_horizon_color = Color(0.11, 0.15, 0.24)
		_env.ambient_light_energy = 0.24
		_env.fog_light_color = Color(0.09, 0.12, 0.18)

	var audio := get_node_or_null("../ProceduralAudio")
	if audio:
		audio.is_night = is_night

	if phase != _phase_last:
		_phase_last = phase
	EventBus.time_updated.emit(day_time_hours, phase)

func _dist_to_segment(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(0.001, ab.length_squared()), 0.0, 1.0)
	return p.distance_to(a + ab * t)

func _is_on_dirt_road(x: float, z: float) -> float:
	var p := Vector2(x + sin(z * 0.05) * 2.6, z + cos(x * 0.05) * 2.6)
	var d1 := _dist_to_segment(p, Vector2(CAMPFIRE_POS.x, CAMPFIRE_POS.z), Vector2(JEEP_SPAWN.x, JEEP_SPAWN.z))
	var d2 := _dist_to_segment(p, Vector2(JEEP_SPAWN.x, JEEP_SPAWN.z), Vector2(OUTPOST_POS.x, OUTPOST_POS.z))
	var d3 := _dist_to_segment(p, Vector2(CAMPFIRE_POS.x, CAMPFIRE_POS.z), Vector2(RADIO_TOWER_POS.x, RADIO_TOWER_POS.z))
	var d4 := _dist_to_segment(p, Vector2(CAMPFIRE_POS.x, CAMPFIRE_POS.z), Vector2(BOAT_SPAWN.x, BOAT_SPAWN.z - 6.0))
	var min_d := minf(minf(d1, d2), minf(d3, d4))
	return clampf(1.0 - (min_d - 1.8) / 2.2, 0.0, 1.0)

func _build_terrain() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var step := WORLD_SIZE / float(GRID_RES)

	for gz in GRID_RES + 1:
		for gx in GRID_RES + 1:
			var wx := -HALF_WORLD + float(gx) * step
			var wz := -HALF_WORLD + float(gz) * step
			var wy := get_height_at(wx, wz)
			var col := Color(0.24, 0.44, 0.19)
			if wy < WATER_LEVEL + 0.65:
				col = Color(0.66, 0.58, 0.40) # tropical sand shore
			elif wy > 7.5:
				col = Color(0.42, 0.39, 0.35) # rocky ridge
			elif Vector2(wx - OUTPOST_POS.x, wz - OUTPOST_POS.z).length() < 22.0:
				col = Color(0.50, 0.42, 0.30) # dirt outpost yard
			var road_f := _is_on_dirt_road(wx, wz)
			if road_f > 0.01 and wy >= WATER_LEVEL + 0.25:
				col = col.lerp(Color(0.64, 0.55, 0.38), road_f)
			st.set_color(col)
			st.set_uv(Vector2(float(gx) * 0.4, float(gz) * 0.4))
			st.add_vertex(Vector3(wx, wy, wz))

	var row := GRID_RES + 1
	for gz in GRID_RES:
		for gx in GRID_RES:
			var i0 := gz * row + gx
			var i1 := i0 + 1
			var i2 := i0 + row
			var i3 := i2 + 1
			# Clockwise front-face winding in Godot 4
			st.add_index(i0)
			st.add_index(i1)
			st.add_index(i2)
			st.add_index(i1)
			st.add_index(i3)
			st.add_index(i2)

	st.generate_normals()
	var terrain_mesh := st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = _make_noise_texture()
	mat.roughness = 0.92
	terrain_mesh.surface_set_material(0, mat)

	var mi := MeshInstance3D.new()
	mi.name = "TerrainMesh"
	mi.mesh = terrain_mesh
	add_child(mi)

	var body := StaticBody3D.new()
	body.name = "TerrainCollider"
	var cs := CollisionShape3D.new()
	cs.shape = terrain_mesh.create_trimesh_shape()
	body.add_child(cs)
	add_child(body)

func _build_water() -> void:
	var lake_mesh := PlaneMesh.new()
	lake_mesh.size = Vector2(96.0, 96.0)
	lake_mesh.subdivide_width = 12
	lake_mesh.subdivide_depth = 12
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;
void vertex() {
	VERTEX.y += sin(VERTEX.x * 0.45 + TIME * 1.8) * 0.08 + cos(VERTEX.z * 0.5 + TIME * 1.5) * 0.07;
}
void fragment() {
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	float ripple = sin(UV.x * 38.0 + TIME * 2.2) * cos(UV.y * 34.0 - TIME * 1.7) * 0.04;
	vec3 deep_col = vec3(0.06, 0.28, 0.42);
	vec3 sky_col = vec3(0.38, 0.68, 0.85);
	ALBEDO = mix(deep_col, sky_col, clamp(fresnel + ripple, 0.0, 0.82));
	ROUGHNESS = 0.16;
	ALPHA = 0.84;
}
"""
	var smat := ShaderMaterial.new()
	smat.shader = sh
	lake_mesh.material = smat
	var wmi := MeshInstance3D.new()
	wmi.name = "LakeWater"
	wmi.mesh = lake_mesh
	wmi.position = Vector3(LAKE_CENTER.x, WATER_LEVEL, LAKE_CENTER.y)
	add_child(wmi)

func _build_distant_mountains() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ring_count := 28
	var rad := 235.0
	for i in ring_count:
		var a0 := float(i) / float(ring_count) * TAU
		var a1 := float(i + 1) / float(ring_count) * TAU
		var amid := (a0 + a1) * 0.5
		var p0 := Vector3(cos(a0) * rad, -4.0, sin(a0) * rad)
		var p1 := Vector3(cos(a1) * rad, -4.0, sin(a1) * rad)
		var peak_h := 32.0 + sin(float(i) * 1.9) * 18.0
		var apex := Vector3(cos(amid) * (rad + 14.0), peak_h, sin(amid) * (rad + 14.0))
		st.set_color(Color(0.24, 0.30, 0.38))
		st.add_vertex(p0)
		st.set_color(Color(0.38, 0.44, 0.54))
		st.add_vertex(apex)
		st.set_color(Color(0.24, 0.30, 0.38))
		st.add_vertex(p1)
	st.generate_normals()
	var m := st.commit()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	m.surface_set_material(0, mat)
	var mi := MeshInstance3D.new()
	mi.mesh = m
	add_child(mi)

func _make_tree_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides := 6
	# Curved tropical trunk (2 segments with slight lean)
	var segs := [
		[0.0, 0.25, 0.0, 1.5, 0.21, 0.28],
		[1.5, 0.21, 0.28, 3.1, 0.14, 0.55]
	]
	for seg in segs:
		var y0: float = seg[0]; var r0: float = seg[1]; var ox0: float = seg[2]
		var y1: float = seg[3]; var r1: float = seg[4]; var ox1: float = seg[5]
		for i in sides:
			var a0 := float(i) / sides * TAU
			var a1 := float(i + 1) / sides * TAU
			var b0 := Vector3(ox0 + cos(a0) * r0, y0, sin(a0) * r0)
			var b1 := Vector3(ox0 + cos(a1) * r0, y0, sin(a1) * r0)
			var t0 := Vector3(ox1 + cos(a0) * r1, y1, sin(a0) * r1)
			var t1 := Vector3(ox1 + cos(a1) * r1, y1, sin(a1) * r1)
			var c := Color(0.40, 0.30, 0.20)
			st.set_color(c); st.add_vertex(b0)
			st.set_color(c); st.add_vertex(b1)
			st.set_color(c); st.add_vertex(t0)
			st.set_color(c); st.add_vertex(b1)
			st.set_color(c); st.add_vertex(t1)
			st.set_color(c); st.add_vertex(t0)
	# Broad tropical leafy canopy cones (clockwise p0 -> p1 -> apex)
	for tier in 2:
		var base_y := 2.75 + float(tier) * 0.95
		var tip_y := base_y + 1.85 - float(tier) * 0.25
		var rad := 2.35 - float(tier) * 0.65
		var col_b := Color(0.16, 0.40, 0.15)
		var col_t := Color(0.28, 0.56, 0.22)
		var cx := 0.55
		var apex := Vector3(cx, tip_y, 0.0)
		for i in sides:
			var a0 := float(i) / sides * TAU
			var a1 := float(i + 1) / sides * TAU
			var p0 := Vector3(cx + cos(a0) * rad, base_y, sin(a0) * rad)
			var p1 := Vector3(cx + cos(a1) * rad, base_y, sin(a1) * rad)
			st.set_color(col_b); st.add_vertex(p0)
			st.set_color(col_b); st.add_vertex(p1)
			st.set_color(col_t); st.add_vertex(apex)
	st.generate_normals()
	var am := st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.88
	am.surface_set_material(0, mat)
	return am

func _make_rock_mesh() -> ArrayMesh:
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 1.45
	sphere.radial_segments = 6
	sphere.rings = 3
	var st := SurfaceTool.new()
	st.create_from(sphere, 0)
	st.generate_normals()
	var am := st.commit()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.45, 0.44, 0.41)
	mat.roughness = 0.94
	am.surface_set_material(0, mat)
	return am

func _make_grass_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w := 0.85
	var h := 1.15
	for rot_i in 2:
		var ang := float(rot_i) * PI * 0.5
		var dx := cos(ang) * w
		var dz := sin(ang) * w
		var p0 := Vector3(-dx, 0.0, -dz)
		var p1 := Vector3(dx, 0.0, dz)
		var p2 := Vector3(-dx * 0.75, h, -dz * 0.75)
		var p3 := Vector3(dx * 0.75, h, dz * 0.75)
		var cb := Color(0.16, 0.34, 0.12)
		var ct := Color(0.29, 0.54, 0.21)
		st.set_color(cb); st.add_vertex(p0)
		st.set_color(ct); st.add_vertex(p2)
		st.set_color(cb); st.add_vertex(p1)
		st.set_color(cb); st.add_vertex(p1)
		st.set_color(ct); st.add_vertex(p2)
		st.set_color(ct); st.add_vertex(p3)
	st.generate_normals()
	var am := st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.9
	am.surface_set_material(0, mat)
	return am

func _build_nature_multimeshes() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 6767

	# Trees (max 300)
	var tree_mm := MultiMesh.new()
	tree_mm.transform_format = MultiMesh.TRANSFORM_3D
	tree_mm.instance_count = 300
	tree_mm.mesh = _make_tree_mesh()
	var tree_col_body := StaticBody3D.new()
	tree_col_body.name = "TreeTrunkColliders"
	add_child(tree_col_body)
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.35
	cyl.height = 3.2

	var placed := 0
	var attempts := 0
	while placed < 300 and attempts < 2000:
		attempts += 1
		var wx := rng.randf_range(-175.0, 175.0)
		var wz := rng.randf_range(-175.0, 175.0)
		if Vector2(wx, wz).length() < 16.0:
			continue
		if Vector2(wx - OUTPOST_POS.x, wz - OUTPOST_POS.z).length() < 26.0:
			continue
		if Vector2(wx - RADIO_TOWER_POS.x, wz - RADIO_TOWER_POS.z).length() < 14.0:
			continue
		if get_water_depth(wx, wz) > 0.0:
			continue
		var wy := get_height_at(wx, wz)
		var scl := rng.randf_range(0.85, 1.45)
		var rot_y := rng.randf_range(0.0, TAU)
		var basis := Basis.from_euler(Vector3(0.0, rot_y, 0.0)).scaled(Vector3.ONE * scl)
		var pos := Vector3(wx, wy - 0.15, wz)
		tree_mm.set_instance_transform(placed, Transform3D(basis, pos))
		_tree_positions.append(pos)
		if placed < 220:
			var cs := CollisionShape3D.new()
			cs.shape = cyl
			cs.position = pos + Vector3(0.0, 1.6, 0.0)
			tree_col_body.add_child(cs)
		placed += 1
	tree_mm.instance_count = placed
	_trees_mm = MultiMeshInstance3D.new()
	_trees_mm.multimesh = tree_mm
	_trees_mm.visibility_range_end = 95.0
	add_child(_trees_mm)

	# Rocks (max 110)
	var rock_mm := MultiMesh.new()
	rock_mm.transform_format = MultiMesh.TRANSFORM_3D
	rock_mm.instance_count = 110
	rock_mm.mesh = _make_rock_mesh()
	var rock_body := StaticBody3D.new()
	add_child(rock_body)
	var sph := SphereShape3D.new()
	sph.radius = 1.05
	for i in 110:
		var wx := rng.randf_range(-172.0, 172.0)
		var wz := rng.randf_range(-172.0, 172.0)
		if Vector2(wx, wz).length() < 12.0:
			wx += 22.0
		var wy := get_height_at(wx, wz)
		var sx := rng.randf_range(0.7, 2.2)
		var sy := rng.randf_range(0.55, 1.5)
		var sz := rng.randf_range(0.7, 2.2)
		var basis := Basis.from_euler(Vector3(0.0, rng.randf_range(0.0, TAU), 0.0)).scaled(Vector3(sx, sy, sz))
		var pos := Vector3(wx, wy - 0.1, wz)
		rock_mm.set_instance_transform(i, Transform3D(basis, pos))
		if i < 65:
			var cs := CollisionShape3D.new()
			cs.shape = sph
			cs.position = pos + Vector3(0.0, 0.35 * sy, 0.0)
			cs.scale = Vector3(sx, sy, sz) * 0.85
			rock_body.add_child(cs)
	_rocks_mm = MultiMeshInstance3D.new()
	_rocks_mm.multimesh = rock_mm
	_rocks_mm.visibility_range_end = 90.0
	add_child(_rocks_mm)

	# Stealth Bushes / Tall Grass (max 380)
	var grass_mm := MultiMesh.new()
	grass_mm.transform_format = MultiMesh.TRANSFORM_3D
	grass_mm.instance_count = 380
	grass_mm.mesh = _make_grass_mesh()
	var g_count := 0
	for _i in 600:
		if g_count >= 380:
			break
		var wx := rng.randf_range(-165.0, 165.0)
		var wz := rng.randf_range(-165.0, 165.0)
		if get_water_depth(wx, wz) > 0.0:
			continue
		var wy := get_height_at(wx, wz)
		var scl := rng.randf_range(0.9, 1.55)
		var basis := Basis.from_euler(Vector3(0.0, rng.randf_range(0.0, TAU), 0.0)).scaled(Vector3.ONE * scl)
		var pos := Vector3(wx, wy, wz)
		grass_mm.set_instance_transform(g_count, Transform3D(basis, pos))
		_grass_positions.append(pos)
		g_count += 1
	grass_mm.instance_count = g_count
	_grass_mm = MultiMeshInstance3D.new()
	_grass_mm.multimesh = grass_mm
	_grass_mm.visibility_range_end = 65.0
	add_child(_grass_mm)

func _build_campfire() -> void:
	var pos := Vector3(CAMPFIRE_POS.x, get_height_at(CAMPFIRE_POS.x, CAMPFIRE_POS.z), CAMPFIRE_POS.z)
	var root := Node3D.new()
	root.name = "CampfireHaven"
	root.position = pos
	add_child(root)

	# Logs + ring stones
	var log_mesh := BoxMesh.new()
	log_mesh.size = Vector3(0.22, 0.22, 1.35)
	var log_mat := StandardMaterial3D.new()
	log_mat.albedo_color = Color(0.28, 0.16, 0.09)
	log_mesh.material = log_mat
	for i in 3:
		var lm := MeshInstance3D.new()
		lm.mesh = log_mesh
		lm.position = Vector3(0.0, 0.14, 0.0)
		lm.rotation_degrees = Vector3(12.0, float(i) * 60.0, 0.0)
		root.add_child(lm)

	# Flame particles (<= 24)
	var cp := CPUParticles3D.new()
	cp.amount = 18
	cp.lifetime = 0.9
	cp.direction = Vector3.UP
	cp.spread = 22.0
	cp.initial_velocity_min = 1.2
	cp.initial_velocity_max = 2.4
	cp.gravity = Vector3.ZERO
	var pmesh := BoxMesh.new()
	pmesh.size = Vector3(0.18, 0.28, 0.18)
	var pmat := StandardMaterial3D.new()
	pmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pmat.albedo_color = Color(1.0, 0.55, 0.12)
	pmesh.material = pmat
	cp.mesh = pmesh
	cp.position = Vector3(0.0, 0.25, 0.0)
	root.add_child(cp)

	_camp_light = OmniLight3D.new()
	_camp_light.shadow_enabled = false
	_camp_light.light_color = Color(1.0, 0.58, 0.2)
	_camp_light.omni_range = 14.0
	_camp_light.position = Vector3(0.0, 1.2, 0.0)
	root.add_child(_camp_light)

	# Small shelter awning
	var post_mesh := BoxMesh.new()
	post_mesh.size = Vector3(0.18, 2.4, 0.18)
	post_mesh.material = log_mat
	for ox in [-1.8, 1.8]:
		var p := MeshInstance3D.new()
		p.mesh = post_mesh
		p.position = Vector3(ox, 1.1, -2.5)
		root.add_child(p)
	var roof_mesh := BoxMesh.new()
	roof_mesh.size = Vector3(4.0, 0.12, 2.4)
	var roof_mat := StandardMaterial3D.new()
	roof_mat.albedo_color = Color(0.55, 0.44, 0.28)
	roof_mesh.material = roof_mat
	var roof := MeshInstance3D.new()
	roof.mesh = roof_mesh
	roof.position = Vector3(0.0, 2.25, -2.5)
	roof.rotation_degrees = Vector3(-12.0, 0.0, 0.0)
	root.add_child(roof)

	# Interactive trigger body for Campfire
	var ib := StaticBody3D.new()
	ib.position = Vector3(0.0, 0.7, 0.0)
	ib.set_meta("interact_type", "campfire")
	ib.set_meta("interact_hold", 0.55)
	ib.set_meta("interact_prompt", "พักผ่อน / ย่างเนื้อ / เซฟเกม")
	var cs := CollisionShape3D.new()
	var s := SphereShape3D.new()
	s.radius = 1.6
	cs.shape = s
	ib.add_child(cs)
	root.add_child(ib)

	# GUNS FOR SALE - SELF SERVICE Armory Locker (Far Cry 3 style!)
	var locker := StaticBody3D.new()
	locker.position = Vector3(-2.4, 1.05, -2.1)
	locker.set_meta("interact_type", "armory_locker")
	locker.set_meta("interact_hold", 0.50)
	locker.set_meta("interact_prompt", "เปิดตู้คลังอาวุธ (GUNS FOR SALE)")
	var cab_mat := StandardMaterial3D.new()
	cab_mat.albedo_color = Color(0.27, 0.31, 0.25)
	var sign_mat := StandardMaterial3D.new()
	sign_mat.albedo_color = Color(0.58, 0.14, 0.12)

	var cab_mesh := MeshInstance3D.new()
	var cm := BoxMesh.new(); cm.size = Vector3(1.25, 2.05, 0.65); cm.material = cab_mat
	cab_mesh.mesh = cm
	locker.add_child(cab_mesh)

	var sign_plate := MeshInstance3D.new()
	var spm := BoxMesh.new(); spm.size = Vector3(0.95, 0.68, 0.04); spm.material = sign_mat
	sign_plate.mesh = spm
	sign_plate.position = Vector3(0.0, 0.52, 0.34)
	locker.add_child(sign_plate)

	var sign_lbl := Label3D.new()
	sign_lbl.text = "GUNS FOR\nSALE\n[SELF SERVICE]"
	sign_lbl.font_size = 24
	sign_lbl.position = Vector3(0.0, 0.52, 0.38)
	sign_lbl.modulate = Color(0.96, 0.92, 0.84)
	locker.add_child(sign_lbl)

	var pad := MeshInstance3D.new()
	var pm := BoxMesh.new(); pm.size = Vector3(0.22, 0.30, 0.05)
	var pmat := StandardMaterial3D.new(); pmat.albedo_color = Color(0.15, 0.72, 0.85)
	pm.material = pmat
	pad.mesh = pm; pad.position = Vector3(-0.36, 0.0, 0.34)
	locker.add_child(pad)

	var lcs := CollisionShape3D.new()
	var lbox := BoxShape3D.new(); lbox.size = Vector3(1.45, 2.15, 0.85)
	lcs.shape = lbox
	locker.add_child(lcs)
	root.add_child(locker)

func _build_radio_tower() -> void:
	var base_y := get_height_at(RADIO_TOWER_POS.x, RADIO_TOWER_POS.z)
	var root := Node3D.new()
	root.name = "RadioTower"
	root.position = Vector3(RADIO_TOWER_POS.x, base_y, RADIO_TOWER_POS.z)
	add_child(root)

	var steel_mat := StandardMaterial3D.new()
	steel_mat.albedo_color = Color(0.68, 0.24, 0.18)
	steel_mat.roughness = 0.65
	var deck_mat := StandardMaterial3D.new()
	deck_mat.albedo_color = Color(0.32, 0.34, 0.36)

	var post := BoxMesh.new()
	post.size = Vector3(0.32, 13.5, 0.32)
	post.material = steel_mat
	for px in [-2.2, 2.2]:
		for pz in [-2.2, 2.2]:
			var m := MeshInstance3D.new()
			m.mesh = post
			m.position = Vector3(px, 6.75, pz)
			root.add_child(m)

	# 3 climbable switchback ramps up to top platform (y=9.6)
	var ramp_body := StaticBody3D.new()
	root.add_child(ramp_body)
	for lvl in 3:
		var y0 := float(lvl) * 3.2
		var ramp_mesh := BoxMesh.new()
		ramp_mesh.size = Vector3(1.8, 0.22, 6.6)
		ramp_mesh.material = deck_mat
		var rm := MeshInstance3D.new()
		rm.mesh = ramp_mesh
		var side_x := -1.2 if (lvl % 2 == 0) else 1.2
		rm.position = Vector3(side_x, y0 + 1.6, 0.0)
		rm.rotation_degrees = Vector3(-28.0 if (lvl % 2 == 0) else 28.0, 0.0, 0.0)
		root.add_child(rm)

		var rcs := CollisionShape3D.new()
		var rbox := BoxShape3D.new()
		rbox.size = Vector3(1.8, 0.22, 6.6)
		rcs.shape = rbox
		rcs.position = rm.position
		rcs.rotation_degrees = rm.rotation_degrees
		ramp_body.add_child(rcs)

		# Landing deck
		var land := MeshInstance3D.new()
		var lm := BoxMesh.new()
		lm.size = Vector3(4.8, 0.25, 2.2)
		lm.material = deck_mat
		land.mesh = lm
		var lz := 3.2 if (lvl % 2 == 0) else -3.2
		land.position = Vector3(0.0, y0 + 3.15, lz)
		root.add_child(land)
		var lcs := CollisionShape3D.new()
		var lbox := BoxShape3D.new()
		lbox.size = lm.size
		lcs.shape = lbox
		lcs.position = land.position
		ramp_body.add_child(lcs)

	# Top platform & console
	var top_deck := MeshInstance3D.new()
	var tm := BoxMesh.new()
	tm.size = Vector3(5.2, 0.3, 5.2)
	tm.material = deck_mat
	top_deck.mesh = tm
	top_deck.position = Vector3(0.0, 9.6, 0.0)
	root.add_child(top_deck)
	var tcs := CollisionShape3D.new()
	var tbox := BoxShape3D.new()
	tbox.size = tm.size
	tcs.shape = tbox
	tcs.position = top_deck.position
	ramp_body.add_child(tcs)

	var console := StaticBody3D.new()
	console.position = Vector3(0.0, 10.4, 0.0)
	console.set_meta("interact_type", "radio_tower")
	console.set_meta("interact_hold", 0.65)
	console.set_meta("interact_prompt", "เปิดเสาสัญญาณ (ปลดล็อกแผนที่)")
	var tower_marker := Label3D.new()
	tower_marker.text = "เสาวิทยุ"
	tower_marker.position = Vector3(0.0, 3.8, 0.0)
	tower_marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tower_marker.font_size = 56
	tower_marker.modulate = Color(0.28, 0.88, 1.0)
	console.add_child(tower_marker)
	var cm := MeshInstance3D.new()
	var cbox := BoxMesh.new()
	cbox.size = Vector3(1.1, 1.3, 0.7)
	var cmat := StandardMaterial3D.new()
	cmat.albedo_color = Color(0.15, 0.65, 0.92)
	cbox.material = cmat
	cm.mesh = cbox
	console.add_child(cm)
	var ccs := CollisionShape3D.new()
	var cshape := BoxShape3D.new()
	cshape.size = Vector3(1.5, 1.6, 1.2)
	ccs.shape = cshape
	console.add_child(ccs)
	root.add_child(console)

func _build_outpost() -> void:
	var base_y := get_height_at(OUTPOST_POS.x, OUTPOST_POS.z)
	var root := Node3D.new()
	root.name = "OutpostTiger"
	root.position = Vector3(OUTPOST_POS.x, base_y, OUTPOST_POS.z)
	add_child(root)

	var wall_mat := StandardMaterial3D.new()
	wall_mat.albedo_color = Color(0.42, 0.31, 0.21)
	var metal_mat := StandardMaterial3D.new()
	metal_mat.albedo_color = Color(0.28, 0.30, 0.32)

	var static_walls := StaticBody3D.new()
	root.add_child(static_walls)

	# Perimeter barricades (with openings for approach)
	var wall_defs := [
		[Vector3(-12.0, 1.3, -15.0), Vector3(14.0, 2.6, 0.8)],
		[Vector3(10.0, 1.3, -15.0), Vector3(12.0, 2.6, 0.8)],
		[Vector3(-18.0, 1.3, 0.0), Vector3(0.8, 2.6, 26.0)],
		[Vector3(18.0, 1.3, 0.0), Vector3(0.8, 2.6, 26.0)],
		[Vector3(-10.0, 1.3, 15.0), Vector3(13.0, 2.6, 0.8)],
		[Vector3(10.0, 1.3, 15.0), Vector3(13.0, 2.6, 0.8)]
	]
	for wd in wall_defs:
		var wm := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = wd[1]
		bm.material = wall_mat
		wm.mesh = bm
		wm.position = wd[0]
		root.add_child(wm)
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = wd[1]
		cs.shape = bs
		cs.position = wd[0]
		static_walls.add_child(cs)

	# Sniper Watchtower inside outpost
	var tower_pos := Vector3(12.0, 0.0, -10.0)
	var leg_mesh := BoxMesh.new()
	leg_mesh.size = Vector3(0.3, 5.5, 0.3)
	leg_mesh.material = wall_mat
	for lx in [-1.5, 1.5]:
		for lz in [-1.5, 1.5]:
			var lm := MeshInstance3D.new()
			lm.mesh = leg_mesh
			lm.position = tower_pos + Vector3(lx, 2.75, lz)
			root.add_child(lm)
	var plat := MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3(3.8, 0.25, 3.8)
	pm.material = metal_mat
	plat.mesh = pm
	plat.position = tower_pos + Vector3(0.0, 5.4, 0.0)
	root.add_child(plat)
	var pcs := CollisionShape3D.new()
	var pbs := BoxShape3D.new()
	pbs.size = pm.size
	pcs.shape = pbs
	pcs.position = plat.position
	static_walls.add_child(pcs)

	# Central Command Bunker
	var bunker := MeshInstance3D.new()
	var bkm := BoxMesh.new()
	bkm.size = Vector3(6.0, 3.2, 5.0)
	bkm.material = metal_mat
	bunker.mesh = bkm
	bunker.position = Vector3(-5.0, 1.6, -3.0)
	root.add_child(bunker)
	var bcs := CollisionShape3D.new()
	var bbs := BoxShape3D.new()
	bbs.size = bkm.size
	bcs.shape = bbs
	bcs.position = bunker.position
	static_walls.add_child(bcs)

	# 3 Shootable Explosive Red Barrels
	var barrel_offsets := [Vector3(5.0, 0.75, 4.0), Vector3(-11.0, 0.75, 8.0), Vector3(11.0, 0.75, -3.0)]
	var barrel_mesh := CylinderMesh.new()
	barrel_mesh.top_radius = 0.45
	barrel_mesh.bottom_radius = 0.45
	barrel_mesh.height = 1.4
	barrel_mesh.radial_segments = 10
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(0.86, 0.14, 0.12)
	barrel_mesh.material = bmat
	for bo in barrel_offsets:
		var barrel := StaticBody3D.new()
		barrel.position = bo
		barrel.add_to_group("shootable_barrel")
		var mi := MeshInstance3D.new()
		mi.mesh = barrel_mesh
		barrel.add_child(mi)
		var cs := CollisionShape3D.new()
		var cy := CylinderShape3D.new()
		cy.radius = 0.48
		cy.height = 1.4
		cs.shape = cy
		barrel.add_child(cs)
		root.add_child(barrel)
		_barrels.append(barrel)

	# Alarm Panel (shootable OR hold interact to sabotage!)
	_alarm_box = StaticBody3D.new()
	_alarm_box.position = Vector3(-1.5, 1.3, 0.2)
	_alarm_box.add_to_group("alarm_panel")
	_alarm_box.set_meta("interact_type", "alarm_panel")
	_alarm_box.set_meta("interact_hold", 0.45)
	_alarm_box.set_meta("interact_prompt", "ตัดสายสัญญาณเตือนภัย")
	var abm := BoxMesh.new()
	abm.size = Vector3(0.75, 1.1, 0.45)
	var amat := StandardMaterial3D.new()
	amat.albedo_color = Color(0.85, 0.65, 0.12)
	abm.material = amat
	var ami := MeshInstance3D.new()
	ami.mesh = abm
	_alarm_box.add_child(ami)

	_alarm_beacon = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.22
	sm.height = 0.44
	var bcon_mat := StandardMaterial3D.new()
	bcon_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bcon_mat.albedo_color = Color(1.0, 0.15, 0.1)
	sm.material = bcon_mat
	_alarm_beacon.mesh = sm
	_alarm_beacon.position = Vector3(0.0, 0.85, 0.0)
	_alarm_beacon.visible = false
	_alarm_box.add_child(_alarm_beacon)

	var acs := CollisionShape3D.new()
	var abs_shape := BoxShape3D.new()
	abs_shape.size = Vector3(0.95, 1.3, 0.7)
	acs.shape = abs_shape
	_alarm_box.add_child(acs)
	root.add_child(_alarm_box)

	# Capture Flagpole
	var pole := MeshInstance3D.new()
	var plm := CylinderMesh.new()
	plm.top_radius = 0.08
	plm.bottom_radius = 0.1
	plm.height = 6.2
	pole.mesh = plm
	pole.position = Vector3(1.5, 3.1, 2.0)
	root.add_child(pole)

	_flag_mesh = MeshInstance3D.new()
	var flm := BoxMesh.new()
	flm.size = Vector3(1.5, 0.95, 0.08)
	var flmat := StandardMaterial3D.new()
	flmat.albedo_color = Color(0.82, 0.15, 0.15)
	flm.material = flmat
	_flag_mesh.mesh = flm
	_flag_mesh.position = Vector3(2.3, 5.4, 2.0)
	root.add_child(_flag_mesh)

	var flag_body := StaticBody3D.new()
	flag_body.position = Vector3(1.5, 1.1, 2.0)
	flag_body.set_meta("interact_type", "flagpole")
	flag_body.set_meta("interact_hold", 0.80)
	flag_body.set_meta("interact_prompt", "ยึดค่าย (ชักธงปลดปล่อย)")
	var op_marker := Label3D.new()
	op_marker.text = "ค่ายพยัคฆ์แดง"
	op_marker.position = Vector3(0.0, 6.2, 0.0)
	op_marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	op_marker.font_size = 64
	op_marker.modulate = Color(1.0, 0.35, 0.25)
	flag_body.add_child(op_marker)
	var fcs := CollisionShape3D.new()
	var fs := SphereShape3D.new()
	fs.radius = 1.6
	fcs.shape = fs
	flag_body.add_child(fcs)
	root.add_child(flag_body)

func _build_loot_caches() -> void:
	var spots := [
		Vector3(14.0, 0.0, -6.0),
		Vector3(-42.0, 0.0, 22.0),
		Vector3(-72.0, 0.0, -48.0),
		Vector3(64.0, 0.0, -34.0),
		Vector3(106.0, 0.0, -76.0),
		Vector3(24.0, 0.0, 56.0)
	]
	var crate_mesh := BoxMesh.new()
	crate_mesh.size = Vector3(0.95, 0.65, 0.65)
	var crate_mat := StandardMaterial3D.new()
	crate_mat.albedo_color = Color(0.24, 0.45, 0.25)
	crate_mesh.material = crate_mat

	for i in spots.size():
		var p: Vector3 = spots[i]
		var wy := get_height_at(p.x, p.z)
		var crate := StaticBody3D.new()
		crate.position = Vector3(p.x, wy + 0.32, p.z)
		crate.set_meta("interact_type", "loot_crate")
		crate.set_meta("interact_hold", 0.30)
		crate.set_meta("loot_id", i)
		crate.set_meta("interact_prompt", "เปิดกล่องเสบียงและกระสุน")
		var mi := MeshInstance3D.new()
		mi.mesh = crate_mesh
		crate.add_child(mi)
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(1.1, 0.85, 0.85)
		cs.shape = bs
		crate.add_child(cs)
		add_child(crate)
		_loot_boxes.append({"node": crate, "opened": false, "pos": crate.position})

func explode_barrel(barrel: StaticBody3D, fire_mgr: Node) -> void:
	if not is_instance_valid(barrel):
		return
	var pos := barrel.global_position
	barrel.queue_free()
	var audio := get_node_or_null("../ProceduralAudio")
	if audio:
		audio.play_explosion()
	PoolManager.spawn_impact_puff(pos, Vector3.UP, 6)
	if fire_mgr and fire_mgr.has_method("ignite_at"):
		fire_mgr.ignite_at(pos, 4.5)
	for node in get_tree().get_nodes_in_group("damageable"):
		if is_instance_valid(node) and node.global_position.distance_to(pos) <= 8.5:
			var dmg := lerpf(110.0, 25.0, node.global_position.distance_to(pos) / 8.5)
			if node.has_method("take_damage"):
				node.take_damage(dmg, pos, false)
	EventBus.toast_message.emit("ถังน้ำมันระเบิด! ไฟกำลังลาม!", Color(1.0, 0.45, 0.15))

func break_alarm_panel() -> void:
	if alarm_broken:
		return
	alarm_broken = true
	alarm_active = false
	var audio := get_node_or_null("../ProceduralAudio")
	if audio:
		audio.alarm_active = false
	if is_instance_valid(_alarm_box):
		_alarm_box.set_meta("interact_prompt", "")
		_alarm_box.set_meta("interact_type", "")
		for ch in _alarm_box.get_children():
			if ch is MeshInstance3D:
				var m := StandardMaterial3D.new()
				m.albedo_color = Color(0.18, 0.18, 0.18)
				ch.material_override = m
	PoolManager.spawn_impact_puff(_alarm_box.global_position, Vector3.UP, 4)
	EventBus.toast_message.emit("ทำลายแผงสัญญาณเตือนภัยแล้ว! ศัตรูเรียกกำลังเสริมไม่ได้", Color(0.4, 0.95, 0.55))
	_emit_outpost_status()

func set_alarm_active(active: bool) -> void:
	if alarm_broken:
		active = false
	alarm_active = active
	_alarm_timer = 18.0 if active else 0.0
	var audio := get_node_or_null("../ProceduralAudio")
	if audio:
		audio.alarm_active = active
	_emit_outpost_status()

func get_alarm_world_pos() -> Vector3:
	if is_instance_valid(_alarm_box):
		return _alarm_box.global_position
	return OUTPOST_POS

func capture_outpost() -> bool:
	if outpost_captured:
		return false
	var alive := get_alive_guard_count()
	if alive > 0:
		EventBus.toast_message.emit("ยังมีทหารเฝ้าค่ายเหลืออีก %d นาย!" % alive, Color(1.0, 0.65, 0.2))
		return false
	outpost_captured = true
	set_alarm_active(false)
	if is_instance_valid(_flag_mesh):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.16, 0.72, 0.95)
		_flag_mesh.material_override = mat
	_emit_outpost_status()
	EventBus.toast_message.emit("ปลดปล่อยค่ายพยัคฆ์แดงสำเร็จ! (+250 ชื่อเสียง)", Color(0.3, 0.95, 0.6))
	return true

func get_alive_guard_count() -> int:
	var c := 0
	for e in get_tree().get_nodes_in_group("enemy"):
		if is_instance_valid(e) and e.get("alive"):
			c += 1
	return c

func _emit_outpost_status() -> void:
	EventBus.outpost_status_changed.emit(outpost_captured, get_alive_guard_count(), alarm_active, alarm_broken)

func _on_graphics_changed(_tier: String, preset: Dictionary) -> void:
	if _env:
		_env.fog_depth_end = float(preset["fog_end"])
	for c in _clouds:
		c.visible = bool(preset["clouds"])
	if _trees_mm and _trees_mm.multimesh:
		_trees_mm.multimesh.visible_instance_count = mini(int(preset["trees"]), _trees_mm.multimesh.instance_count)
	if _rocks_mm and _rocks_mm.multimesh:
		_rocks_mm.multimesh.visible_instance_count = mini(int(preset["rocks"]), _rocks_mm.multimesh.instance_count)
	if _grass_mm and _grass_mm.multimesh:
		_grass_mm.multimesh.visible_instance_count = mini(int(preset["grass"]), _grass_mm.multimesh.instance_count)
