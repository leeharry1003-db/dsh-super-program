class_name VoiceService
extends Node
## Vosk 语音服务：懒加载模型、麦克风捕获（16k 单声道 PCM）、自由解码 + 语法选句。
## 缺少 GDExtension / 模型 / 麦克风时返回明确原因，由主界面回退文本输入。

signal recording_started
signal recording_finished(pcm: PackedByteArray, reason: String)

const SAMPLE_RATE := 16000.0
const SAMPLE_BYTES_PER_SEC := 32000
const MIC_BUS_NAME := "VoiceMic"
const MODEL_DIR_NAME := "vosk-model-small-en-us-0.15"
const CAPTURE_BUFFER_SEC := 2.0  # 音频帧在暂停/卡顿期间不丢，句首更稳
const TAP_CANCEL_SEC := 0.3  # 按住不足 0.3s 视为轻点（只进入输入），不提交识别

var capture := VoiceCapture.new()
var model = null
var _model_loaded := false
var _mic_ready := false
var _prepared := false
var _unavailable_reason := ""
var _player: AudioStreamPlayer = null
var _capture_fx: AudioEffectCapture = null
var _resampler: StreamResampler = null
var _recording := false

class StreamResampler:
	var src_rate := 44100.0
	var dst_rate := 16000.0
	var ratio := 44100.0 / 16000.0
	var pending := PackedFloat32Array()
	var pos := 0.0

	func push_mono(samples: PackedFloat32Array) -> PackedByteArray:
		pending.append_array(samples)
		var out := PackedByteArray()
		if pending.size() < 2:
			return out
		while pos + 1.0 < float(pending.size()):
			var i := int(floor(pos))
			var frac := pos - float(i)
			var sample := pending[i] * (1.0 - frac) + pending[i + 1] * frac
			var v := int(clampf(sample, -1.0, 1.0) * 32767.0)
			if v < 0:
				v += 65536
			out.append(v & 0xFF)
			out.append((v >> 8) & 0xFF)
			pos += ratio
		var drop := int(floor(pos))
		if drop > 0:
			var remain := pending.size() - drop
			var next := PackedFloat32Array()
			next.resize(maxi(0, remain))
			for k in range(remain):
				next[k] = pending[drop + k]
			pending = next
			pos -= float(drop)
		return out

static func frames_to_mono(frames: PackedVector2Array) -> PackedFloat32Array:
	var mono := PackedFloat32Array()
	mono.resize(frames.size())
	for i in range(frames.size()):
		var f := frames[i]
		mono[i] = (f.x + f.y) * 0.5
	return mono

static func frames_to_pcm16(frames: PackedVector2Array, mix_rate: float) -> PackedByteArray:
	var resampler := StreamResampler.new()
	resampler.src_rate = mix_rate
	resampler.ratio = mix_rate / SAMPLE_RATE
	return resampler.push_mono(frames_to_mono(frames))

func _ready() -> void:
	set_process(true)

func _ensure_extension_loaded() -> bool:
	if ClassDB.class_exists("VoskModel") and ClassDB.class_exists("VoskRecognizer"):
		return true
	if OS.has_feature("windows") or OS.has_feature("android"):
		var path := "res://vosk.gdextension"
		if not GDExtensionManager.is_extension_loaded(path):
			GDExtensionManager.load_extension(path)
	return ClassDB.class_exists("VoskModel") and ClassDB.class_exists("VoskRecognizer")

func prepare() -> bool:
	if _prepared and is_available():
		return true
	if _ensure_extension_loaded() and not _model_loaded:
		_load_model()
	if _unavailable_reason == "" and not _model_loaded:
		_unavailable_reason = "model_missing"
	if _unavailable_reason == "" and not _mic_ready:
		if not _setup_mic():
			_unavailable_reason = "mic_unavailable"
	_prepared = true
	return is_available()

## 只加载模型，不需要麦克风；供测试与识别调用。
func prepare_model() -> bool:
	if _model_loaded:
		return true
	if not _ensure_extension_loaded():
		_unavailable_reason = "extension_missing"
		return false
	if _load_model():
		return true
	if _unavailable_reason == "":
		_unavailable_reason = "model_missing"
	return false

func is_available() -> bool:
	return _model_loaded and _mic_ready

func is_recording() -> bool:
	return _recording

func unavailable_reason() -> String:
	return _unavailable_reason

func elapsed() -> float:
	return capture.elapsed()

func model_candidates() -> Array:
	var out := []
	out.append("user://models/" + MODEL_DIR_NAME)
	out.append("res://models/" + MODEL_DIR_NAME)
	var base := ProjectSettings.globalize_path("res://")
	out.append(base.path_join("../godot-addons/vosk/models/" + MODEL_DIR_NAME))
	out.append(base.path_join("godot-addons/vosk/models/" + MODEL_DIR_NAME))
	var exe_dir := OS.get_executable_path().get_base_dir()
	if exe_dir != "":
		out.append(exe_dir.path_join("models/" + MODEL_DIR_NAME))
		out.append(exe_dir.path_join(MODEL_DIR_NAME))
	return out

func _load_model() -> bool:
	for raw_path in model_candidates():
		var path := str(raw_path)
		if path.begins_with("res://") or path.begins_with("user://"):
			path = ProjectSettings.globalize_path(path)
		path = path.simplify_path()
		if not DirAccess.dir_exists_absolute(path):
			continue
		var instance = ClassDB.instantiate("VoskModel")
		if instance == null:
			_unavailable_reason = "model_load_failed"
			continue
		var loaded = instance.call("load_model", path)
		if bool(loaded):
			model = instance
			_model_loaded = true
			_unavailable_reason = ""
			return true
		_unavailable_reason = "model_load_failed"
	return false

func _setup_mic() -> bool:
	if _mic_ready:
		return true
	if DisplayServer.get_name() == "headless":
		return false
	if OS.has_feature("web"):
		return false
	var devices := AudioServer.get_input_device_list()
	if devices.is_empty():
		return false
	var bus_idx := AudioServer.get_bus_index(MIC_BUS_NAME)
	if bus_idx < 0:
		AudioServer.add_bus()
		bus_idx = AudioServer.bus_count - 1
		AudioServer.set_bus_name(bus_idx, MIC_BUS_NAME)
	AudioServer.set_bus_mute(bus_idx, true)
	if AudioServer.get_bus_effect_count(bus_idx) == 0:
		_capture_fx = AudioEffectCapture.new()
		AudioServer.add_bus_effect(bus_idx, _capture_fx, 0)
	else:
		var fx = AudioServer.get_bus_effect(bus_idx, 0)
		if fx is AudioEffectCapture:
			_capture_fx = fx
		else:
			AudioServer.remove_bus_effect(bus_idx, 0)
			_capture_fx = AudioEffectCapture.new()
			AudioServer.add_bus_effect(bus_idx, _capture_fx, 0)
	if _capture_fx == null:
		return false
	_capture_fx.buffer_length = CAPTURE_BUFFER_SEC
	if _player == null:
		var mic := AudioStreamMicrophone.new()
		_player = AudioStreamPlayer.new()
		_player.name = "VoiceMicPlayer"
		_player.stream = mic
		_player.bus = MIC_BUS_NAME
		add_child(_player)
	_player.play()
	var mix_rate := maxf(8000.0, float(AudioServer.get_mix_rate()))
	_resampler = StreamResampler.new()
	_resampler.src_rate = mix_rate
	_resampler.ratio = mix_rate / SAMPLE_RATE
	_mic_ready = true
	return true

func start_hold(max_sec: float = -1.0) -> bool:
	if not is_available() or _recording:
		return false
	capture.begin(max_sec)
	_recording = true
	recording_started.emit()
	return true

func release_hold() -> void:
	if not _recording:
		return
	_pump_capture()
	if not _recording:
		return
	capture.release()
	if capture.live_seconds() < TAP_CANCEL_SEC:
		# 轻点空格/按钮只用于进入输入状态，避免误提交一段空白录音
		capture.reset_recording()
		_recording = false
		return
	_finish_recording("released")

func _finish_recording(reason: String) -> void:
	if not _recording:
		return
	_recording = false
	var pcm := capture.take_pcm()
	capture.reset_recording()
	recording_finished.emit(pcm, reason)

func _process(_delta: float) -> void:
	_pump_capture()

## 取出麦克风采集缓冲里的全部音频送入采集器；松开时也会先抽干缓冲，避免句尾丢失。
func _pump_capture() -> void:
	if not _mic_ready or _capture_fx == null or _resampler == null:
		return
	var frames_available := _capture_fx.get_frames_available()
	if frames_available <= 0:
		return
	var frames: PackedVector2Array = _capture_fx.get_buffer(frames_available)
	if frames.is_empty():
		return
	var pcm := _resampler.push_mono(frames_to_mono(frames))
	if pcm.is_empty():
		return
	var reason := capture.feed(pcm)
	if _recording and reason != "":
		_finish_recording(reason)

## 识别一段 16k 单声道 s16le PCM：自由解码 + 语法约束候选选句。
## 评分由 VoiceJudge 完成；这里只返回两路转录与词级时间，不使用 conf 评分。
func recognize(pcm: PackedByteArray, candidates: Array) -> Dictionary:
	if not _model_loaded or model == null:
		return {"ok": false, "reason": _unavailable_reason if _unavailable_reason != "" else "model_missing"}
	if pcm.is_empty():
		return {"ok": false, "reason": "empty_pcm"}
	var free_rec = model.call("create_recognizer", SAMPLE_RATE)
	var grammar_rec = model.call("create_grammar_recognizer_from_sentences", SAMPLE_RATE, PackedStringArray(candidates))
	if free_rec == null or grammar_rec == null:
		return {"ok": false, "reason": "recognizer_failed"}
	free_rec.call("set_words", true)
	grammar_rec.call("set_words", true)
	var free_result := _recognize_once(free_rec, pcm)
	var grammar_result := _recognize_once(grammar_rec, pcm)
	return {
		"ok": true,
		"reason": "",
		"free_text": str(free_result.get("text", "")),
		"free_words": free_result.get("result", []),
		"grammar_text": str(grammar_result.get("text", "")),
		"grammar_words": grammar_result.get("result", []),
		"duration": float(pcm.size()) / float(SAMPLE_BYTES_PER_SEC),
	}

func _recognize_once(rec, pcm: PackedByteArray) -> Dictionary:
	var last := {}
	var offset := 0
	while offset < pcm.size():
		var chunk_end := mini(offset + 3200, pcm.size())
		var chunk := pcm.slice(offset, chunk_end)
		var status_value = rec.call("accept_waveform", chunk)
		var status := int(status_value) if status_value != null else -1
		if status < 0:
			break
		if status == 1:
			var chunk_result = rec.call("result")
			if chunk_result is Dictionary and str(chunk_result.get("text", "")) != "":
				last = chunk_result
		offset = chunk_end
	var final_result = rec.call("final_result")
	if final_result is Dictionary and str(final_result.get("text", "")) != "":
		last = final_result
	return last
