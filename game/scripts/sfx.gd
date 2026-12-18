class_name Sfx
extends Node
## 程序化合成短音效，不加载任何音频素材；无音频设备时自动静默。

var player: AudioStreamPlayer
var _cache := {}

func _ready() -> void:
	player = AudioStreamPlayer.new()
	player.name = "ProceduralPlayer"
	add_child(player)

func _make_tone(freq: float, dur: float, vol: float = 0.35, square: bool = false) -> AudioStreamWAV:
	var key := "%s|%s|%s|%s" % [freq, dur, vol, square]
	if _cache.has(key):
		return _cache[key]
	var rate := 22050
	var n := int(rate * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in range(n):
		var t := float(i) / float(rate)
		var env := minf(1.0, float(i) / (rate * 0.008)) * minf(1.0, float(n - i) / (rate * 0.03))
		var phase := fmod(t * freq, 1.0)
		var sample := (1.0 if phase < 0.5 else -1.0) if square else sin(TAU * t * freq)
		var v := int(clampf(sample * env * vol, -1.0, 1.0) * 32767.0)
		if v < 0:
			v += 65536
		data[i * 2] = v & 0xFF
		data[i * 2 + 1] = (v >> 8) & 0xFF
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = rate
	s.stereo = false
	s.data = data
	_cache[key] = s
	return s

func _play(freq: float, dur: float, vol: float = 0.35, square: bool = false, delay: float = 0.0) -> void:
	if player == null:
		return
	if delay > 0.0:
		await get_tree().create_timer(delay).timeout
		if not is_inside_tree():
			return
	player.stream = _make_tone(freq, dur, vol, square)
	player.play()

func click() -> void:
	_play(660.0, 0.045, 0.22, true)

func result(tier: String) -> void:
	match tier:
		"clear":
			_play(660.0, 0.10, 0.32)
			_play(880.0, 0.14, 0.32, false, 0.09)
		"basic":
			_play(550.0, 0.12, 0.30)
		"fuzzy":
			_play(330.0, 0.15, 0.28)
		_:
			_play(260.0, 0.16, 0.30)
			_play(196.0, 0.20, 0.28, false, 0.12)

func buy() -> void:
	_play(523.0, 0.08, 0.28)
	_play(784.0, 0.12, 0.28, false, 0.07)

func deny() -> void:
	_play(180.0, 0.14, 0.28, true)

func day_end() -> void:
	_play(440.0, 0.12, 0.26)
	_play(550.0, 0.12, 0.26, false, 0.11)
	_play(660.0, 0.16, 0.26, false, 0.22)

func apply_audio_settings(volume: int, mute: bool) -> void:
	var bus := AudioServer.get_bus_index("Master")
	if bus < 0:
		return
	AudioServer.set_bus_mute(bus, mute)
	var lin := clampf(float(volume) / 100.0, 0.0001, 1.0)
	AudioServer.set_bus_volume_db(bus, linear_to_db(lin))
