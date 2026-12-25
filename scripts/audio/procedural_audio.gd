extends Node

const SAMPLE_RATE := 22050

var _sfx_player: AudioStreamPlayer
var _sfx_pb: AudioStreamGeneratorPlayback
var _amb_player: AudioStreamPlayer
var _amb_pb: AudioStreamGeneratorPlayback

var _sfx_buf: PackedFloat32Array = PackedFloat32Array()
var _sfx_pos: int = 0
var _amb_phase: float = 0.0
var _bird_timer: float = 2.0
var _bird_freq: float = 0.0
var _bird_env: float = 0.0
var _step_alt: int = 0

var is_night: bool = false
var near_campfire: float = 0.0
var engine_rpm: float = 0.0 # 0 = off, 0.2..1.0 = active
var alarm_active: bool = false
var _alarm_phase: float = 0.0

func _ready() -> void:
	_sfx_buf.resize(SAMPLE_RATE * 2)
	_sfx_player = AudioStreamPlayer.new()
	_sfx_player.bus = "SFX"
	var sfx_gen := AudioStreamGenerator.new()
	sfx_gen.mix_rate = SAMPLE_RATE
	sfx_gen.buffer_length = 0.14
	_sfx_player.stream = sfx_gen
	add_child(_sfx_player)
	_sfx_player.play()
	_sfx_pb = _sfx_player.get_stream_playback() as AudioStreamGeneratorPlayback

	_amb_player = AudioStreamPlayer.new()
	_amb_player.bus = "Music"
	var amb_gen := AudioStreamGenerator.new()
	amb_gen.mix_rate = SAMPLE_RATE
	amb_gen.buffer_length = 0.18
	_amb_player.stream = amb_gen
	add_child(_amb_player)
	_amb_player.play()
	_amb_pb = _amb_player.get_stream_playback() as AudioStreamGeneratorPlayback

func _process(delta: float) -> void:
	_bird_timer -= delta
	if _bird_timer <= 0.0:
		_bird_timer = randf_range(2.2, 5.8)
		_bird_freq = randf_range(2200.0, 3600.0) if not is_night else randf_range(3800.0, 4400.0)
		_bird_env = 0.18

	_fill_sfx()
	_fill_ambience()

func _fill_sfx() -> void:
	if not _sfx_pb:
		return
	var frames := _sfx_pb.get_frames_available()
	if frames <= 0:
		return
	var out := PackedVector2Array()
	out.resize(frames)
	for i in frames:
		var sample := _sfx_buf[_sfx_pos]
		_sfx_buf[_sfx_pos] = 0.0
		_sfx_pos = (_sfx_pos + 1) % _sfx_buf.size()
		if alarm_active:
			_alarm_phase += 1.0 / SAMPLE_RATE
			var mod := 620.0 + sin(_alarm_phase * 7.5) * 240.0
			sample += sin(_alarm_phase * mod * TAU) * 0.16
		sample = clampf(sample, -0.95, 0.95)
		out[i] = Vector2(sample, sample)
	_sfx_pb.push_buffer(out)

func _fill_ambience() -> void:
	if not _amb_pb:
		return
	var frames := _amb_pb.get_frames_available()
	if frames <= 0:
		return
	var out := PackedVector2Array()
	out.resize(frames)
	for i in frames:
		_amb_phase += 1.0 / SAMPLE_RATE
		var wind := (randf_range(-1.0, 1.0) * 0.028) * (0.65 + 0.35 * sin(_amb_phase * 0.7))
		var fire := 0.0
		if near_campfire > 0.01:
			var pop := 1.0 if randf() < 0.004 else 0.2
			fire = randf_range(-1.0, 1.0) * 0.12 * pop * near_campfire
		var nature := 0.0
		if _bird_env > 0.005:
			_bird_env *= 0.9992
			var chirp := sin(_amb_phase * _bird_freq * TAU + sin(_amb_phase * 28.0) * 3.0)
			if is_night:
				chirp *= 0.5 + 0.5 * sin(_amb_phase * 45.0)
			nature = chirp * _bird_env * 0.12
		var eng := 0.0
		if engine_rpm > 0.05:
			var ef := 42.0 + engine_rpm * 85.0
			eng = (sin(_amb_phase * ef * TAU) * 0.11 + sin(_amb_phase * ef * 2.0 * TAU) * 0.06)
		var v := clampf(wind + fire + nature + eng, -0.9, 0.9)
		out[i] = Vector2(v, v)
	_amb_pb.push_buffer(out)

func _mix_into_sfx(samples: PackedFloat32Array) -> void:
	var n := _sfx_buf.size()
	for i in samples.size():
		var idx := (_sfx_pos + i) % n
		_sfx_buf[idx] = clampf(_sfx_buf[idx] + samples[i], -1.0, 1.0)

func play_gunshot(kind: String) -> void:
	var len_s := 0.24
	if kind == "pistol":
		len_s = 0.14
	elif kind == "shotgun":
		len_s = 0.34
	elif kind == "bow":
		len_s = 0.18
	elif kind == "spear":
		len_s = 0.16
	var count := int(SAMPLE_RATE * len_s)
	var arr := PackedFloat32Array()
	arr.resize(count)
	for i in count:
		var t := float(i) / SAMPLE_RATE
		var env := exp(-t * (28.0 if kind == "pistol" else 14.0))
		var v := 0.0
		if kind == "bow":
			v = sin(t * 210.0 * TAU) * env * 0.45 + randf_range(-0.15, 0.15) * exp(-t * 32.0)
		elif kind == "spear":
			v = randf_range(-1.0, 1.0) * sin(minf(t / len_s, 1.0) * PI) * 0.35
		elif kind == "pistol":
			v = (randf_range(-1.0, 1.0) * 0.35 + sin(t * 140.0 * TAU) * 0.3) * env
		elif kind == "shotgun":
			v = (randf_range(-1.0, 1.0) * 0.72 + sin(t * (95.0 - t * 140.0) * TAU) * 0.5) * exp(-t * 10.0)
		else:
			v = (randf_range(-1.0, 1.0) * 0.58 + sin(t * (160.0 - t * 300.0) * TAU) * 0.4) * exp(-t * 16.0)
		arr[i] = v * 0.65
	_mix_into_sfx(arr)

func play_explosion() -> void:
	var count := int(SAMPLE_RATE * 0.65)
	var arr := PackedFloat32Array()
	arr.resize(count)
	for i in count:
		var t := float(i) / SAMPLE_RATE
		var env := exp(-t * 4.8)
		var rumble := sin(t * maxf(24.0, 88.0 - t * 90.0) * TAU) * 0.55
		var crack := randf_range(-1.0, 1.0) * 0.65
		arr[i] = (rumble + crack) * env * 0.85
	_mix_into_sfx(arr)

func play_footstep(in_water: bool) -> void:
	_step_alt = (_step_alt + 1) % 4
	var count := int(SAMPLE_RATE * (0.13 if in_water else 0.08))
	var arr := PackedFloat32Array()
	arr.resize(count)
	var pitch := 95.0 + float(_step_alt) * 14.0
	for i in count:
		var t := float(i) / SAMPLE_RATE
		if in_water:
			arr[i] = randf_range(-1.0, 1.0) * exp(-t * 18.0) * 0.30
		else:
			arr[i] = (sin(t * pitch * TAU) * 0.25 + randf_range(-0.22, 0.22)) * exp(-t * 36.0)
	_mix_into_sfx(arr)

func play_hitmarker(is_kill: bool) -> void:
	var count := int(SAMPLE_RATE * 0.11)
	var arr := PackedFloat32Array()
	arr.resize(count)
	var f := 1320.0 if is_kill else 920.0
	for i in count:
		var t := float(i) / SAMPLE_RATE
		arr[i] = sin(t * f * TAU) * exp(-t * 28.0) * 0.42
	_mix_into_sfx(arr)

func play_ui_beep(freq: float = 680.0) -> void:
	var count := int(SAMPLE_RATE * 0.07)
	var arr := PackedFloat32Array()
	arr.resize(count)
	for i in count:
		var t := float(i) / SAMPLE_RATE
		arr[i] = sin(t * freq * TAU) * exp(-t * 34.0) * 0.25
	_mix_into_sfx(arr)
