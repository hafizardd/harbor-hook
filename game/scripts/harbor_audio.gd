class_name HarborAudio
extends Node
## Procedural cozy SFX synthesizer (pure AudioStreamWAV PCM, zero external audio assets).
## Works identically on Windows desktop and single-threaded WebGL exports.

const SAMPLE_RATE: int = 22050
const SETTINGS_PATH := "user://harbor_settings.json"

var muted: bool = false
var volume_db: float = -6.0

var _streams: Dictionary = {}
var _player: AudioStreamPlayer


func _ready() -> void:
	_player = AudioStreamPlayer.new()
	add_child(_player)
	_build_streams()
	load_settings()


func _build_streams() -> void:
	_streams["cast"] = _synth_tone_sweep(520.0, 210.0, 0.16, 0.35)
	_streams["bite"] = _synth_chord([784.0, 1046.5], 0.14, 0.42)
	_streams["catch"] = _synth_arpeggio([523.25, 659.25, 783.99, 1046.5], 0.08, 0.40)
	_streams["snap"] = _synth_tone_sweep(190.0, 72.0, 0.18, 0.45)
	_streams["coin"] = _synth_arpeggio([987.77, 1318.51], 0.07, 0.36)
	_streams["click"] = _synth_tone_sweep(620.0, 440.0, 0.04, 0.22)


func play_sfx(sfx_name: String) -> void:
	if muted or _player == null or not _streams.has(sfx_name):
		return
	_player.volume_db = volume_db
	_player.stream = _streams[sfx_name]
	_player.play()


func set_muted(value: bool, persist: bool = true) -> void:
	muted = value
	if persist:
		save_settings()


func get_stream_names() -> PackedStringArray:
	var names := PackedStringArray()
	for k in _streams.keys():
		names.append(str(k))
	return names


func save_settings(path: String = SETTINGS_PATH) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify({"muted": muted, "volume_db": volume_db}))
	f.close()
	return true


func load_settings(path: String = SETTINGS_PATH) -> bool:
	if not FileAccess.file_exists(path):
		return false
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY:
		return false
	muted = bool(parsed.get("muted", false))
	volume_db = clampf(float(parsed.get("volume_db", -6.0)), -30.0, 0.0)
	return true


func _synth_tone_sweep(f0: float, f1: float, dur: float, amp: float) -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * dur)
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	var phase := 0.0
	for i in range(count):
		var t := float(i) / float(maxi(count, 1))
		var freq := lerpf(f0, f1, t)
		phase += TAU * freq / float(SAMPLE_RATE)
		var env := sin(t * PI)
		var sample := int(clampf(sin(phase) * env * amp, -1.0, 1.0) * 32767.0)
		bytes.encode_s16(i * 2, sample)
	return _pack_wav(bytes)


func _synth_chord(freqs: Array, dur: float, amp: float) -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * dur)
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	for i in range(count):
		var t := float(i) / float(maxi(count, 1))
		var sec := float(i) / float(SAMPLE_RATE)
		var sum := 0.0
		for f in freqs:
			sum += sin(TAU * float(f) * sec)
		var env := (1.0 - t) * minf(1.0, t * 18.0)
		var val := (sum / float(maxi(freqs.size(), 1))) * env * amp
		bytes.encode_s16(i * 2, int(clampf(val, -1.0, 1.0) * 32767.0))
	return _pack_wav(bytes)


func _synth_arpeggio(freqs: Array, step_dur: float, amp: float) -> AudioStreamWAV:
	var step_samples := int(SAMPLE_RATE * step_dur)
	var total := step_samples * freqs.size()
	var bytes := PackedByteArray()
	bytes.resize(total * 2)
	for n in range(freqs.size()):
		var freq := float(freqs[n])
		for i in range(step_samples):
			var t := float(i) / float(maxi(step_samples, 1))
			var sec := float(i) / float(SAMPLE_RATE)
			var env := (1.0 - t * 0.75) * minf(1.0, t * 20.0)
			var val := sin(TAU * freq * sec) * env * amp
			bytes.encode_s16((n * step_samples + i) * 2, int(clampf(val, -1.0, 1.0) * 32767.0))
	return _pack_wav(bytes)


func _pack_wav(pcm16: PackedByteArray) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = pcm16
	return wav
