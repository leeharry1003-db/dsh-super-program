class_name VoiceCapture
extends RefCounted
## 按住说话的 16kHz 单声道 s16le PCM 缓冲：
## 0.5s 预录环形缓冲（按下即说也能录到句首）、松开结束、静音 1.5s 自动停、最长 8s。

const SAMPLE_RATE := 16000
const BYTES_PER_SEC := 32000
const PREROLL_SEC := 0.5
const SILENCE_SEC := 1.5
const MAX_SEC := 8.0
const SILENCE_RMS := 0.012
const WINDOW_BYTES := 640  # 20ms @ 16k mono s16le

var _ring := PackedByteArray()
var _rec := PackedByteArray()
var _recording := false
var _silence_sec := 0.0
var _analysis_leftover := PackedByteArray()

func is_recording() -> bool:
	return _recording

func elapsed() -> float:
	return float(_rec.size()) / float(BYTES_PER_SEC)

func silence_seconds() -> float:
	return _silence_sec

func begin() -> void:
	_rec = _ring.duplicate()
	_recording = true
	_silence_sec = 0.0
	_analysis_leftover = PackedByteArray()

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
	var limit := int(MAX_SEC * float(BYTES_PER_SEC))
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
