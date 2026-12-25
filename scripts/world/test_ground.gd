extends Node3D

@onready var player: PlayerController = $Player
@onready var hud: HudController = $HUD
@onready var ground_mesh: MeshInstance3D = $Ground/MeshInstance3D
@onready var crates_root: Node3D = $Crates


func _ready() -> void:
	_apply_procedural_ground_texture()
	_build_ten_crates()
	hud.bind_player(player)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED:
		if is_instance_valid(player):
			SaveSystem.save_game({"player": player.get_save_snapshot()})


func _apply_procedural_ground_texture() -> void:
	# สร้างเท็กซ์เจอร์พื้นขนาด 256x256 px ตามงบประมาณ texture <= 256px
	var img: Image = Image.create(256, 256, false, Image.FORMAT_RGB8)
	var col_a := Color(0.32, 0.37, 0.28)
	var col_b := Color(0.28, 0.33, 0.24)
	var line_col := Color(0.22, 0.26, 0.19)
	for y in range(256):
		for x in range(256):
			var is_border: bool = (x < 4 or y < 4 or (x >= 126 and x <= 129) or (y >= 126 and y <= 129))
			if is_border:
				img.set_pixel(x, y, line_col)
			else:
				var checker: bool = ((x / 64) + (y / 64)) % 2 == 0
				img.set_pixel(x, y, col_a if checker else col_b)
	img.generate_mipmaps()
	var tex: ImageTexture = ImageTexture.create_from_image(img)

	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.uv1_scale = Vector3(25.0, 25.0, 1.0)
	mat.roughness = 0.92
	ground_mesh.material_override = mat


func _build_ten_crates() -> void:
	# กล่องทดสอบ 10 ใบ: รวมทางเดินขั้นบันได หอสูง >4m สำหรับทดสอบดาเมจตก และซุ้มเตี้ยสำหรับทดสอบการย่อง
	var crate_specs: Array[Dictionary] = [
		{"pos": Vector3(-6.0, 0.5, 0.0), "size": Vector3(2.0, 1.0, 2.0), "alt": false},
		{"pos": Vector3(-3.5, 1.0, -2.5), "size": Vector3(2.0, 2.0, 2.0), "alt": true},
		{"pos": Vector3(0.0, 0.75, -5.0), "size": Vector3(2.5, 1.5, 2.5), "alt": false},
		{"pos": Vector3(4.0, 1.25, -4.0), "size": Vector3(2.2, 2.5, 2.2), "alt": true},
		{"pos": Vector3(7.5, 0.6, 2.0), "size": Vector3(1.8, 1.2, 1.8), "alt": false},
		# บันไดขึ้นหอสูง 5.2 เมตร (กล่อง 6-9) เพื่อทดสอบตก > 4 m มีดาเมจ
		{"pos": Vector3(10.0, 0.65, -8.0), "size": Vector3(2.4, 1.3, 2.4), "alt": true},
		{"pos": Vector3(10.0, 1.3, -10.8), "size": Vector3(2.4, 2.6, 2.4), "alt": false},
		{"pos": Vector3(10.0, 1.95, -13.6), "size": Vector3(2.4, 3.9, 2.4), "alt": true},
		{"pos": Vector3(10.0, 2.6, -16.8), "size": Vector3(3.2, 5.2, 3.2), "alt": false},
		# กล่องที่ 10 ลอยสูงจากพื้น 1.40 m สำหรับทดสอบย่องลอดใต้กล่อง
		{"pos": Vector3(-8.0, 2.15, 6.0), "size": Vector3(3.6, 1.5, 2.8), "alt": true},
	]

	var mat_wood := StandardMaterial3D.new()
	mat_wood.albedo_color = Color(0.56, 0.41, 0.26)
	mat_wood.roughness = 0.85

	var mat_stone := StandardMaterial3D.new()
	mat_stone.albedo_color = Color(0.45, 0.47, 0.44)
	mat_stone.roughness = 0.90

	for i in range(crate_specs.size()):
		var spec: Dictionary = crate_specs[i]
		var sz: Vector3 = spec["size"]

		var body := StaticBody3D.new()
		body.name = "Crate_%02d" % (i + 1)
		body.position = spec["pos"]

		var col := CollisionShape3D.new()
		var box_shape := BoxShape3D.new()
		box_shape.size = sz
		col.shape = box_shape
		body.add_child(col)

		var mesh_inst := MeshInstance3D.new()
		var box_mesh := BoxMesh.new()
		box_mesh.size = sz
		mesh_inst.mesh = box_mesh
		mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mesh_inst.material_override = mat_stone if bool(spec["alt"]) else mat_wood
		body.add_child(mesh_inst)

		crates_root.add_child(body)
