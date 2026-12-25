extends Node3D

const EnemyScript := preload("res://scripts/ai/enemy_ai.gd")
const WildlifeScript := preload("res://scripts/ai/wildlife_ai.gd")
const JeepScript := preload("res://scripts/vehicles/vehicle_jeep.gd")
const BoatScript := preload("res://scripts/vehicles/vehicle_boat.gd")

@onready var world_mgr: Node3D = $WorldManager
@onready var fire_mgr: Node3D = $FireManager
@onready var audio_mgr: Node = $ProceduralAudio
@onready var player: CharacterBody3D = $Player
@onready var hud: CanvasLayer = $HUD

func _ready() -> void:
	PoolManager.bind_world(self)
	fire_mgr.setup(world_mgr)

	player.world_mgr = world_mgr
	player.fire_mgr = fire_mgr
	player.audio_mgr = audio_mgr
	var spawn_y: float = world_mgr.get_height_at(0.0, 0.0)
	player.global_position = Vector3(0.0, spawn_y + 1.0, 0.0)

	_spawn_vehicles()
	_spawn_outpost_guards()
	_spawn_wildlife()

	hud.bind(player, world_mgr)

	# Load saved progress if exists
	var saved := SaveSystem.load_game()
	if not saved.is_empty():
		player.apply_saved_state(saved)
		world_mgr.radio_unlocked = bool(saved.get("radio_unlocked", false))
		world_mgr.day_time_hours = float(saved.get("day_time", 8.0))
		if bool(saved.get("alarm_broken", false)):
			world_mgr.break_alarm_panel()
		if bool(saved.get("outpost_captured", false)):
			for e in get_tree().get_nodes_in_group("enemy"):
				if is_instance_valid(e):
					e.queue_free()
			world_mgr.outpost_captured = true
		EventBus.radio_tower_unlocked.emit(world_mgr.radio_unlocked)
		world_mgr._emit_outpost_status()
	else:
		world_mgr._emit_outpost_status()

	EventBus.toast_message.emit("ยินดีต้อนรับสู่ Cry Far 67! ยึดค่ายพยัคฆ์แดงหรือเปิดเสาสัญญาณ", Color(0.45, 0.95, 1.0))

func _spawn_vehicles() -> void:
	var jeep := CharacterBody3D.new()
	jeep.set_script(JeepScript)
	jeep.world_mgr = world_mgr
	jeep.audio_mgr = audio_mgr
	var jy: float = world_mgr.get_height_at(world_mgr.JEEP_SPAWN.x, world_mgr.JEEP_SPAWN.z)
	jeep.position = Vector3(world_mgr.JEEP_SPAWN.x, jy + 0.6, world_mgr.JEEP_SPAWN.z)
	add_child(jeep)

	var boat := CharacterBody3D.new()
	boat.set_script(BoatScript)
	boat.world_mgr = world_mgr
	boat.audio_mgr = audio_mgr
	boat.position = world_mgr.BOAT_SPAWN
	add_child(boat)

func _spawn_outpost_guards() -> void:
	var op: Vector3 = world_mgr.OUTPOST_POS
	var defs := [
		["assault", Vector3(-6.0, 0.0, 8.0)],
		["assault", Vector3(6.0, 0.0, 10.0)],
		["assault", Vector3(0.0, 0.0, -8.0)],
		["captain", Vector3(-2.0, 0.0, 2.0)],
		["sniper", Vector3(12.0, 5.7, -10.0)]
	]
	for d in defs:
		_create_guard(d[0], op + d[1])

func _create_guard(role_name: String, pos: Vector3) -> void:
	var g := CharacterBody3D.new()
	g.set_script(EnemyScript)
	g.set("role", role_name)
	var gy := pos.y if role_name == "sniper" else world_mgr.get_height_at(pos.x, pos.z)
	var final_pos := Vector3(pos.x, gy + 0.1, pos.z)
	g.set("patrol_origin", final_pos)
	g.position = final_pos
	g.set("player_ref", player)
	g.set("world_mgr", world_mgr)
	g.set("audio_mgr", audio_mgr)
	g.connect("reinforcement_requested", _on_reinforcements)
	add_child(g)

func _on_reinforcements(outpost_pos: Vector3) -> void:
	for i in 4:
		var ang := float(i) * 1.4
		var p := outpost_pos + Vector3(cos(ang) * 24.0, 0.0, sin(ang) * 24.0)
		_create_guard("assault", p)
		var last := get_child(get_child_count() - 1)
		if is_instance_valid(last):
			last.set("state", 2) # COMBAT
			last.set("awareness", 1.0)
			last.set("alert_target_pos", player.global_position)
	world_mgr._emit_outpost_status()

func _spawn_wildlife() -> void:
	var defs := [
		["deer", Vector3(-24.0, 0.0, -18.0)],
		["deer", Vector3(36.0, 0.0, 48.0)],
		["deer", Vector3(-68.0, 0.0, 12.0)],
		["boar", Vector3(48.0, 0.0, -28.0)],
		["boar", Vector3(-42.0, 0.0, -68.0)],
		["wolf", Vector3(18.0, 0.0, -22.0)],
		["wolf", Vector3(-16.0, 0.0, 32.0)]
	]
	for d in defs:
		var w := CharacterBody3D.new()
		w.set_script(WildlifeScript)
		w.set("species", d[0])
		var wy: float = world_mgr.get_height_at(d[1].x, d[1].z)
		w.position = Vector3(d[1].x, wy + 0.1, d[1].z)
		w.set("player_ref", player)
		w.set("world_mgr", world_mgr)
		add_child(w)
