class_name CombatAudio
extends Node
## Synthesizer audio prosedural (tanpa aset .wav eksternal) dengan pool AudioStreamPlayer3D.

const SAMPLE_RATE: int = 22050
const POOL_SIZE: int = 10

var _parry_wav: AudioStreamWAV
var _slash_wav: AudioStreamWAV
var _crunch_wav: AudioStreamWAV
var _whoosh_wav: AudioStreamWAV
var _lodge_wav: AudioStreamWAV
var _players: Array[AudioStreamPlayer3D] = []
var _cursor: int = 0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	_parry_wav = _synth_parry()
	_slash_wav = _synth_slash()
	_crunch_wav = _synth_crunch()
	_whoosh_wav = _synth_whoosh()
	_lodge_wav = _synth_lodge()

	for i in range(POOL_SIZE):
		var player := AudioStreamPlayer3D.new()
		player.max_distance = 18.0
		player.unit_size = 3.0
		add_child(player)
		_players.append(player)


func _exit_tree() -> void:
	for player in _players:
		if is_instance_valid(player):
			player.stop()
			player.stream = null
	_players.clear()
	_parry_wav = null
	_slash_wav = null
	_crunch_wav = null
	_whoosh_wav = null
	_lodge_wav = null


func play_parry(world_pos: Vector3, strength: float = 1.0) -> void:
	var pitch := clampf(0.92 + strength * 0.04, 0.85, 1.35)
	_play_at(_parry_wav, world_pos, -4.0, pitch)


func play_flesh_hit(world_pos: Vector3, is_heavy: bool = false) -> void:
	var db := -2.0 if is_heavy else -6.0
	var pitch := _rng.randf_range(0.84, 1.08)
	_play_at(_slash_wav, world_pos, db, pitch)


func play_sever_crunch(world_pos: Vector3) -> void:
	_play_at(_crunch_wav, world_pos, 1.5, _rng.randf_range(0.9, 1.05))


func play_whoosh(world_pos: Vector3, speed: float) -> void:
	var db := clampf(-16.0 + speed * 0.9, -16.0, -5.0)
	_play_at(_whoosh_wav, world_pos, db, clampf(0.85 + speed * 0.04, 0.8, 1.35))


func play_lodge(world_pos: Vector3) -> void:
	_play_at(_lodge_wav, world_pos, 0.5, _rng.randf_range(0.88, 1.06))


func _play_at(stream: AudioStreamWAV, world_pos: Vector3, volume_db: float, pitch: float) -> void:
	if _players.is_empty() or not stream:
		return
	var player := _players[_cursor]
	_cursor = (_cursor + 1) % POOL_SIZE
	player.global_position = world_pos
	player.stream = stream
	player.volume_db = volume_db
	player.pitch_scale = pitch
	player.play()


func _build_wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in range(samples.size()):
		var s := int(clampf(samples[i], -1.0, 1.0) * 32767.0)
		bytes.encode_s16(i * 2, s)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = bytes
	return wav


func _synth_parry() -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * 0.34)
	var out := PackedFloat32Array()
	out.resize(count)
	for i in range(count):
		var t := float(i) / float(SAMPLE_RATE)
		var env := exp(-t * 14.0)
		var ring := sin(TAU * 1380.0 * t) * 0.45 + sin(TAU * 2240.0 * t) * 0.35 + sin(TAU * 3610.0 * t) * 0.25
		var transient := (_rng.randf_range(-1.0, 1.0)) * exp(-t * 85.0) * 0.65
		out[i] = (ring * env + transient) * 0.72
	return _build_wav(out)


func _synth_slash() -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * 0.24)
	var out := PackedFloat32Array()
	out.resize(count)
	var lp := 0.0
	for i in range(count):
		var t := float(i) / float(SAMPLE_RATE)
		var env := exp(-t * 17.0)
		var noise := _rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, noise, 0.34)
		var wet := sin(TAU * (240.0 + sin(TAU * 42.0 * t) * 70.0) * t) * exp(-t * 24.0) * 0.35
		var thud := sin(TAU * (115.0 - t * 240.0) * t) * exp(-t * 22.0) * 0.65
		out[i] = (lp * env * 0.85 + thud + wet) * 0.92
	return _build_wav(out)


func _synth_crunch() -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * 0.34)
	var out := PackedFloat32Array()
	out.resize(count)
	for i in range(count):
		var t := float(i) / float(SAMPLE_RATE)
		var env := exp(-t * 13.0)
		var snap := sin(TAU * 165.0 * t) * exp(-t * 48.0) * 0.85
		var crack := sin(TAU * 82.0 * t) * exp(-t * 16.0) * 0.75
		var grit := _rng.randf_range(-1.0, 1.0) * (0.4 + 0.6 * absf(sin(TAU * 46.0 * t))) * env
		out[i] = (snap + crack + grit * 0.82) * 0.95
	return _build_wav(out)


func _synth_lodge() -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * 0.22)
	var out := PackedFloat32Array()
	out.resize(count)
	var lp := 0.0
	for i in range(count):
		var t := float(i) / float(SAMPLE_RATE)
		var env := exp(-t * 16.0)
		lp = lerpf(lp, _rng.randf_range(-1.0, 1.0), 0.18)
		var sub := sin(TAU * (98.0 - t * 180.0) * t) * exp(-t * 18.0) * 0.85
		out[i] = (sub + lp * env * 0.55) * 0.9
	return _build_wav(out)


func _synth_whoosh() -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * 0.16)
	var out := PackedFloat32Array()
	out.resize(count)
	var lp := 0.0
	for i in range(count):
		var t := float(i) / float(SAMPLE_RATE)
		var norm := t / 0.16
		var env := sin(norm * PI)
		lp = lerpf(lp, _rng.randf_range(-1.0, 1.0), 0.14)
		out[i] = lp * env * 0.55
	return _build_wav(out)
