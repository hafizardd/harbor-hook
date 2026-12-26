class_name HarborAudio
extends Node
## Hybrid SFX & UI audio engine (M5 + M17 #103, PLAN §14.1):
## - Procedural UI ticks ("click", "coin") routed to the dedicated UI bus.
## - Sampled CC0/original SFX ("reel_click", "splash", "net", "gaff", "crowd",
##   "gull_squawk", "hammer", "coin_bag", "book_flip") + procedural fishing cues
##   routed to the SFX bus with polyphonic voice pooling so overlapping sounds
##   never cut each other off.

const SAMPLE_RATE: int = 22050
const BUS_SFX := "SFX"
const BUS_UI := "UI"
const SFX_DIR := "res://assets/audio/sfx/"
const SFX_POOL_SIZE: int = 6
const UI_POOL_SIZE: int = 2

## The typewriter of the dialogue box, by DialogueBox.voice.
const VOICE_SOUNDS := {"speech": "voice_speech", "thought": "voice_thought", "page": "voice_page"}
const UI_SOUNDS: Array[String] = ["click", "coin", "book_flip"]
const SAMPLED_SFX: Array[String] = [
	"reel_click",
	"splash",
	"net",
	"gaff",
	"crowd",
	"gull_squawk",
	"hammer",
	"coin_bag",
	"book_flip",
]

## Mute and volumes live in the Settings autoload (audio/* keys).
var muted: bool:
	get: return Settings.is_muted()

var _streams: Dictionary = {}
var _sampled_flags: Dictionary = {}
var _sfx_pool: Array[AudioStreamPlayer] = []
var _ui_pool: Array[AudioStreamPlayer] = []
var _voice: AudioStreamPlayer
var _sfx_cursor: int = 0
var _ui_cursor: int = 0


func _ready() -> void:
	var sfx_bus := BUS_SFX if AudioServer.get_bus_index(BUS_SFX) >= 0 else "Master"
	var ui_bus := BUS_UI if AudioServer.get_bus_index(BUS_UI) >= 0 else sfx_bus
	for i in range(SFX_POOL_SIZE):
		var p := AudioStreamPlayer.new()
		p.name = "SfxVoice_%d" % i
		p.bus = sfx_bus
		add_child(p)
		_sfx_pool.append(p)
	for i in range(UI_POOL_SIZE):
		var p := AudioStreamPlayer.new()
		p.name = "UiVoice_%d" % i
		p.bus = ui_bus
		add_child(p)
		_ui_pool.append(p)
	_voice = AudioStreamPlayer.new()
	_voice.name = "TalkVoice"
	_voice.bus = ui_bus
	add_child(_voice)
	_build_streams()
	_load_sampled_sfx()


func _exit_tree() -> void:
	for p in _sfx_pool:
		if is_instance_valid(p):
			p.stop()
			p.stream = null
	for p in _ui_pool:
		if is_instance_valid(p):
			p.stop()
			p.stream = null
	_voice.stop()
	_voice.stream = null
	_streams.clear()
	_sampled_flags.clear()


func _build_streams() -> void:
	_streams["cast"] = _synth_tone_sweep(520.0, 210.0, 0.16, 0.35)
	_streams["bite"] = _synth_chord([784.0, 1046.5], 0.14, 0.42)
	_streams["catch"] = _synth_arpeggio([523.25, 659.25, 783.99, 1046.5], 0.08, 0.40)
	_streams["nibble"] = _synth_tone_sweep(300.0, 240.0, 0.05, 0.34)
	_streams["tell"] = _synth_arpeggio([587.33, 440.0], 0.06, 0.40)
	_streams["missed"] = _synth_tone_sweep(260.0, 120.0, 0.16, 0.40)
	for i in 5:
		var root := 523.25 * pow(2.0, float([0, 2, 4, 7, 9][i]) / 12.0)
		_streams["streak_%d" % (i + 1)] = _synth_arpeggio([root, root * 1.5], 0.06, 0.36)
	_streams["snap"] = _synth_tone_sweep(190.0, 72.0, 0.18, 0.45)
	_streams["coin"] = _synth_arpeggio([987.77, 1318.51], 0.07, 0.36)
	_streams["click"] = _synth_tone_sweep(620.0, 440.0, 0.04, 0.22)
	_streams["voice_speech"] = _synth_voice(205.0, 0.055, 0.26, [1.0, 0.55, 0.32, 0.12])
	_streams["voice_thought"] = _synth_voice(262.0, 0.09, 0.15, [1.0, 0.12])
	_streams["voice_page"] = _synth_scratch(0.045, 0.12)
	_streams["legend"] = _synth_arpeggio([392.0, 493.88, 587.33, 783.99, 987.77, 1174.66], 0.09, 0.44)
	_streams["ending"] = _synth_arpeggio([261.63, 329.63, 392.0, 523.25, 659.25], 0.14, 0.42)
	# Procedural fallbacks for the M17 sampled SFX in case an OGG is missing
	_streams["reel_click"] = _synth_tone_sweep(900.0, 620.0, 0.025, 0.22)
	_streams["splash"] = _synth_tone_sweep(340.0, 95.0, 0.24, 0.35)
	_streams["net"] = _synth_tone_sweep(420.0, 180.0, 0.18, 0.32)
	_streams["gaff"] = _synth_tone_sweep(880.0, 260.0, 0.14, 0.38)
	_streams["crowd"] = _synth_chord([330.0, 440.0, 554.37], 0.45, 0.28)
	_streams["gull_squawk"] = _synth_tone_sweep(2100.0, 1450.0, 0.22, 0.26)
	_streams["hammer"] = _synth_tone_sweep(260.0, 90.0, 0.09, 0.34)
	_streams["bell"] = _synth_bell(587.33, 1.15, 0.44)


func _load_sampled_sfx() -> void:
	for sfx_name in SAMPLED_SFX:
		var path := "%s%s.ogg" % [SFX_DIR, sfx_name]
		if not ResourceLoader.exists(path):
			continue
		var stream := load(path) as AudioStream
		if stream == null:
			continue
		if stream is AudioStreamOggVorbis:
			(stream as AudioStreamOggVorbis).loop = false
		_streams[sfx_name] = stream
		_sampled_flags[sfx_name] = true


func play_sfx(sfx_name: String, pitch_jitter: float = 0.0, volume_db: float = 0.0) -> void:
	if muted or not _streams.has(sfx_name):
		return
	var is_ui := sfx_name in UI_SOUNDS
	var pool: Array[AudioStreamPlayer] = _ui_pool if is_ui else _sfx_pool
	if pool.is_empty():
		return
	var player: AudioStreamPlayer = null
	for p in pool:
		if not p.playing:
			player = p
			break
	if player == null:
		if is_ui:
			player = pool[_ui_cursor % pool.size()]
			_ui_cursor += 1
		else:
			player = pool[_sfx_cursor % pool.size()]
			_sfx_cursor += 1
	player.stream = _streams[sfx_name]
	player.volume_db = volume_db
	player.pitch_scale = 1.0 + randf_range(-pitch_jitter, pitch_jitter) if pitch_jitter > 0.0 else 1.0
	if AudioServer.get_driver_name() != "Dummy":
		player.play()


## One syllable of the dialogue box. Its own player, so talk never cuts a sound off.
func play_voice(sound: String, pitch: float) -> void:
	if muted or not VOICE_SOUNDS.has(sound):
		return
	_voice.stream = _streams[VOICE_SOUNDS[sound]]
	_voice.pitch_scale = pitch * randf_range(0.93, 1.08)
	if AudioServer.get_driver_name() != "Dummy":
		_voice.play()


func get_bus_for(sfx_name: String) -> String:
	return BUS_UI if sfx_name in UI_SOUNDS else BUS_SFX


func is_sampled(sfx_name: String) -> bool:
	return bool(_sampled_flags.get(sfx_name, false))


func set_muted(value: bool, persist: bool = true) -> void:
	Settings.set_muted(value, persist)


func get_stream_names() -> PackedStringArray:
	var names := PackedStringArray()
	for k in _streams.keys():
		names.append(str(k))
	return names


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


## A short hum: a base tone with its overtones, dipping a little as a word does.
func _synth_voice(freq: float, dur: float, amp: float, overtones: Array) -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * dur)
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	var phase := 0.0
	var loudest := 0.0
	for share: float in overtones:
		loudest += share
	for i in range(count):
		var t := float(i) / float(count)
		phase += TAU * freq * (1.06 - 0.12 * t) / float(SAMPLE_RATE)
		var sum := 0.0
		for n in overtones.size():
			sum += sin(phase * float(n + 1)) * float(overtones[n])
		var env := minf(1.0, t * 9.0) * pow(1.0 - t, 1.3)
		bytes.encode_s16(i * 2, int(clampf(sum / loudest * env * amp * 1.6, -1.0, 1.0) * 32767.0))
	return _pack_wav(bytes)


## A pen on paper: soft noise.
func _synth_scratch(dur: float, amp: float) -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * dur)
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	var noise := RandomNumberGenerator.new()
	noise.seed = 7
	var last := 0.0
	for i in range(count):
		last = lerpf(last, noise.randf_range(-1.0, 1.0), 0.55)
		bytes.encode_s16(i * 2, int(clampf(last * sin(float(i) / float(count) * PI) * amp, -1.0, 1.0) * 32767.0))
	return _pack_wav(bytes)


## Warm brass harbor/auction bell with harmonic and gentle inharmonic partials.
func _synth_bell(base_freq: float, dur: float, amp: float) -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * dur)
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	var partials: Array = [
		[1.0, 1.0, 2.2],
		[2.0, 0.52, 3.1],
		[2.42, 0.34, 4.2],
		[3.01, 0.24, 5.2],
		[4.12, 0.14, 6.8],
	]
	for i in range(count):
		var t := float(i) / float(maxi(count, 1))
		var sec := float(i) / float(SAMPLE_RATE)
		var sum := 0.0
		var norm := 0.0
		for p in partials:
			norm += float(p[1])
			sum += sin(TAU * base_freq * float(p[0]) * sec) * float(p[1]) * exp(-float(p[2]) * sec)
		var attack := minf(1.0, sec / 0.008)
		var tail := 1.0 - smoothstep(0.82, 1.0, t)
		var val := (sum / maxf(norm, 1.0)) * attack * tail * amp
		bytes.encode_s16(i * 2, int(clampf(val, -1.0, 1.0) * 32767.0))
	return _pack_wav(bytes)


func _pack_wav(pcm16: PackedByteArray) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = pcm16
	return wav
