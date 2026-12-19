class_name VoiceCapture
extends RefCounted
## 按住说话的 16kHz 单声道 s16le PCM 缓冲：
## 1.0s 预录环形缓冲（按下即说也能录到句首）、松开结束、静音 4.0s 自动停；
## 最长录音按句子长度自适应（20s 起，最长 60s），给慢速朗读与句中停顿留足时间。

const SAMPLE_RATE := 16000
const BYTES_PER_SEC := 32000
const PREROLL_SEC := 1.0
const SILENCE_SEC := 4.0
const MAX_SEC := 20.0
const MAX_SEC_CAP := 60.0
const BASE_SEC := 20.0
const SEC_PER_WORD := 2.0
const SILENCE_RMS := 0.006
const WINDOW_BYTES := 640  # 20ms @ 16k mono s16le

var _ring := PackedByteArray()
var _rec := PackedByteArray()
var _recording := false
var _silence_sec := 0.0
var _analysis_leftover := PackedByteArray()
var _live_bytes := 0
var _max_sec := MAX_SEC

func is_recording() -> bool:
	return _recording

func elapsed() -> float:
	return float(_rec.size()) / float(BYTES_PER_SEC)

func silence_seconds() -> float:
	return _silence_sec

## 本次按下后新采到的音频时长（不含预录），用于区分“轻点进入输入”和真正按住说话。
func live_seconds() -> float:
	return float(_live_bytes) / float(BYTES_PER_SEC)

## 按目标句子词数为录音留足时间：基础 20s + 每词 2s，限制在 20–60s。
static func max_seconds_for_text(text: String) -> float:
	var words := 0
	for tok in text.split(" ", false):
		if tok.strip_edges() != "":
			words += 1
	var sec := BASE_SEC + float(words) * SEC_PER_WORD
	return clampf(sec, MAX_SEC, MAX_SEC_CAP)

func max_seconds() -> float:
	return _max_sec

func begin(max_sec: float = -1.0) -> void:
	_rec = _ring.duplicate()
	_recording = true
	_silence_sec = 0.0
	_analysis_leftover = PackedByteArray()
	_live_bytes = 0
	_max_sec = MAX_SEC if max_sec <= 0.0 else clampf(max_sec, 4.0, MAX_SEC_CAP)

func release() -> String:
	if not _recording:
		return ""
	_recording = false
	return "released"

## 喂入任意长度的 16k 单声道 s16le PCM。未录音时只更新预录环形缓冲；
## 录音时返回停止原因："silence" / "max" / ""。
func feed(pcm: PackedByteArray) -> String:
	if pcm.is_empty():
		_trim_ring()
		return ""
	var bytes := pcm
	if bytes.size() % 2 == 1:
		bytes = bytes.slice(0, bytes.size() - 1)
	_ring.append_array(bytes)
	_trim_ring()
	if not _recording:
		return ""
	_rec.append_array(bytes)
	_live_bytes += bytes.size()
	var limit := int(_max_sec * float(BYTES_PER_SEC))
	var reason := ""
	if _rec.size() > limit:
		_rec = _rec.slice(0, limit)
		reason = "max"
	_analyze_silence(bytes)
	if reason == "" and _silence_sec >= SILENCE_SEC:
		reason = "silence"
	if reason == "" and _rec.size() >= limit:
		reason = "max"
	if reason != "":
		_recording = false
	return reason

func take_pcm() -> PackedByteArray:
	return _rec.duplicate()

func reset_recording() -> void:
	_rec = PackedByteArray()
	_recording = false
	_silence_sec = 0.0
	_analysis_leftover = PackedByteArray()
	_live_bytes = 0
	_max_sec = MAX_SEC

func _trim_ring() -> void:
	var max_bytes := int(PREROLL_SEC * float(BYTES_PER_SEC))
	if _ring.size() > max_bytes:
		_ring = _ring.slice(_ring.size() - max_bytes)

func _analyze_silence(bytes: PackedByteArray) -> void:
	if bytes.is_empty():
		return
	_analysis_leftover.append_array(bytes)
	var offset := 0
	while offset + WINDOW_BYTES <= _analysis_leftover.size():
		var rms := rms_at(_analysis_leftover, offset, WINDOW_BYTES)
		if rms < SILENCE_RMS:
			_silence_sec += float(WINDOW_BYTES) / float(BYTES_PER_SEC)
		else:
			_silence_sec = 0.0
		offset += WINDOW_BYTES
		if _silence_sec >= SILENCE_SEC:
			break
	if offset > 0:
		_analysis_leftover = _analysis_leftover.slice(offset)

static func rms_at(pcm: PackedByteArray, start: int, length: int) -> float:
	var end := mini(pcm.size(), start + length)
	var count := (end - start) / 2
	if count <= 0:
		return 0.0
	var total := 0.0
	var o := start
	for i in range(count):
		var lo := int(pcm[o])
		var hi := int(pcm[o + 1])
		var value := lo | (hi << 8)
		if value >= 32768:
			value -= 65536
		var f := float(value) / 32768.0
		total += f * f
		o += 2
	return sqrt(total / float(count))

static func rms(pcm: PackedByteArray) -> float:
	return rms_at(pcm, 0, pcm.size() - (pcm.size() % 2))
