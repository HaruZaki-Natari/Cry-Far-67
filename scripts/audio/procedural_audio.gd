extends Node
class_name ProceduralAudio

const MIX_RATE: float = 22050.0

var _wind_player: AudioStreamPlayer
var _wind_playback: AudioStreamGeneratorPlayback

var _fire_player: AudioStreamPlayer3D
var _fire_playback: AudioStreamGeneratorPlayback

var _step_player: AudioStreamPlayer
var _step_playback: AudioStreamGeneratorPlayback

var _rng := RandomNumberGenerator.new()
var _wind_lp: float = 0.0
var _wind_lfo: float = 0.0
var _fire_lp: float = 0.0
var _fire_pop_env: float = 0.0

var _step_active: bool = false
var _step_samples_left: int = 0
var _step_total_samples: int = 1
var _step_freq: float = 110.0
var _step_gain: float = 0.25
var _step_phase: float = 0.0
var _step_lp: float = 0.0


func _ready() -> void:
	_rng.randomize()
	_setup_wind()
	_setup_footsteps()
	EventBus.player_footstep.connect(_on_player_footstep)


func attach_campfire(campfire_pos: Vector3) -> void:
	if is_instance_valid(_fire_player):
		_fire_player.global_position = campfire_pos
		return
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = MIX_RATE
	gen.buffer_length = 0.25

	_fire_player = AudioStreamPlayer3D.new()
	_fire_player.name = "CampfireAudio3D"
	_fire_player.bus = "SFX" if AudioServer.get_bus_index("SFX") != -1 else "Master"
	_fire_player.stream = gen
	_fire_player.volume_db = -10.0
	_fire_player.max_distance = 18.0
	_fire_player.unit_size = 3.0
	add_child(_fire_player)
	_fire_player.global_position = campfire_pos
	_fire_player.play()
	_fire_playback = _fire_player.get_stream_playback() as AudioStreamGeneratorPlayback


func _setup_wind() -> void:
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = MIX_RATE
	gen.buffer_length = 0.25

	_wind_player = AudioStreamPlayer.new()
	_wind_player.name = "WindAudio"
	_wind_player.bus = "SFX" if AudioServer.get_bus_index("SFX") != -1 else "Master"
	_wind_player.stream = gen
	_wind_player.volume_db = -18.0
	add_child(_wind_player)
	_wind_player.play()
	_wind_playback = _wind_player.get_stream_playback() as AudioStreamGeneratorPlayback


func _setup_footsteps() -> void:
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = MIX_RATE
	gen.buffer_length = 0.20

	_step_player = AudioStreamPlayer.new()
	_step_player.name = "FootstepAudio"
	_step_player.bus = "SFX" if AudioServer.get_bus_index("SFX") != -1 else "Master"
	_step_player.stream = gen
	_step_player.volume_db = -11.0
	add_child(_step_player)
	_step_player.play()
	_step_playback = _step_player.get_stream_playback() as AudioStreamGeneratorPlayback


func _on_player_footstep(step_index: int, is_sprinting: bool, is_crouching: bool) -> void:
	if not Config.is_sound_enabled():
		return
	# ฝีเท้า 4 แบบสลับกันตามจังหวะเดิน
	var freqs: Array[float] = [92.0, 108.0, 86.0, 118.0]
	var durations: Array[float] = [0.10, 0.09, 0.11, 0.085]
	var idx: int = clampi(step_index, 0, 3)

	_step_freq = freqs[idx] * (1.12 if is_sprinting else (0.85 if is_crouching else 1.0))
	_step_gain = 0.34 if is_sprinting else (0.14 if is_crouching else 0.24)
	_step_total_samples = int(durations[idx] * MIX_RATE)
	_step_samples_left = _step_total_samples
	_step_phase = 0.0
	_step_active = true


func _process(_delta: float) -> void:
	_fill_wind_buffer()
	_fill_fire_buffer()
	_fill_step_buffer()


func _fill_wind_buffer() -> void:
	if _wind_playback == null:
		return
	var avail: int = _wind_playback.get_frames_available()
	if avail <= 0:
		return
	var count: int = mini(avail, 2048)
	var frames := PackedVector2Array()
	frames.resize(count)
	for i in range(count):
		_wind_lfo = fmod(_wind_lfo + (0.18 / MIX_RATE), 1.0)
		var gust: float = 0.55 + 0.45 * sin(_wind_lfo * TAU)
		var white: float = _rng.randf_range(-1.0, 1.0)
		_wind_lp = lerpf(_wind_lp, white, 0.035)
		var s: float = _wind_lp * 0.45 * gust
		frames[i] = Vector2(s, s * 0.95)
	_wind_playback.push_buffer(frames)


func _fill_fire_buffer() -> void:
	if _fire_playback == null:
		return
	var avail: int = _fire_playback.get_frames_available()
	if avail <= 0:
		return
	var count: int = mini(avail, 2048)
	var frames := PackedVector2Array()
	frames.resize(count)
	for i in range(count):
		var noise: float = _rng.randf_range(-1.0, 1.0)
		_fire_lp = lerpf(_fire_lp, noise, 0.08)
		if _rng.randf() < 0.0018:
			_fire_pop_env = _rng.randf_range(0.45, 0.95)
		_fire_pop_env *= 0.975
		var crackle: float = noise * _fire_pop_env * 0.65
		var sample: float = clampf(_fire_lp * 0.28 + crackle, -0.9, 0.9)
		frames[i] = Vector2(sample, sample)
	_fire_playback.push_buffer(frames)


func _fill_step_buffer() -> void:
	if _step_playback == null:
		return
	var avail: int = _step_playback.get_frames_available()
	if avail <= 0:
		return
	var count: int = mini(avail, 1024)
	var frames := PackedVector2Array()
	frames.resize(count)
	for i in range(count):
		var sample: float = 0.0
		if _step_active and _step_samples_left > 0:
			var t: float = 1.0 - (float(_step_samples_left) / float(maxi(1, _step_total_samples)))
			var env: float = exp(-t * 7.5)
			_step_phase = fmod(_step_phase + (_step_freq / MIX_RATE), 1.0)
			var thud: float = sin(_step_phase * TAU) * (1.0 - t)
			var grit: float = _rng.randf_range(-1.0, 1.0)
			_step_lp = lerpf(_step_lp, grit, 0.22)
			sample = clampf((thud * 0.65 + _step_lp * 0.55) * env * _step_gain, -0.9, 0.9)
			_step_samples_left -= 1
			if _step_samples_left <= 0:
				_step_active = false
		frames[i] = Vector2(sample, sample)
	_step_playback.push_buffer(frames)
