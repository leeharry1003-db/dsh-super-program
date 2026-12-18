extends SceneTree

# Headless self-test for the Vosk GDExtension (Godot 4.3).
# Run with:
#   godot --headless --path . --script res://tests/run_tests.gd
#
# Covers: free decoding, grammar-constrained selection, unrelated input,
# word-level SetWords output, partial results/reset, and the two-layer
# gate/selection flow described in the judgement spec (0.45 character LCS gate).

const MODEL_PATH := "res://models/vosk-model-small-en-us-0.15"
const SAMPLE_RATE := 16000.0
const GATE_THRESHOLD := 0.45

const CANDIDATES := [
	"Good morning, what can I get for you",
	"I would like a large latte please",
	"Would you like that with oat milk",
	"Can I get a receipt for the order",
	"Your total is six dollars and fifty cents",
	"Thank you, have a nice day",
]

const TARGET_OAT_INDEX := 2
const TARGET_LATTE_INDEX := 1

var _checks := 0
var _failures := 0

func _initialize() -> void:
	print("=== Vosk GDExtension headless tests ===")
	VoskModel.set_log_level(-1)
	_run_all()
	print("=== Summary: %d checks, %d failed ===" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)

func _check(condition: bool, label: String, detail: String = "") -> void:
	_checks += 1
	var suffix := ("  [" + detail + "]") if detail != "" else ""
	if condition:
		print("PASS  " + label + suffix)
	else:
		_failures += 1
		print("FAIL  " + label + suffix)

func _run_all() -> void:
	_check(ClassDB.class_exists("VoskModel"), "class VoskModel is registered")
	_check(ClassDB.class_exists("VoskRecognizer"), "class VoskRecognizer is registered")
	if not ClassDB.class_exists("VoskModel") or not ClassDB.class_exists("VoskRecognizer"):
		return

	var pcm := {}
	for name in ["free_good_morning.wav", "target_oat_milk.wav", "target_latte.wav", "unrelated_weather.wav"]:
		pcm[name] = _load_wav("res://tests/fixtures/" + name)
		_check(pcm[name].size() > 0, "fixture loaded: " + name)

	var model = VoskModel.new()
	_check(model.is_loaded() == false, "fresh model is not loaded")
	_check(model.load_model(MODEL_PATH), "model loads from " + MODEL_PATH)
	_check(model.is_loaded(), "model reports loaded")
	if not model.is_loaded():
		return

	_test_free_decode(model, pcm)
	_test_grammar_selection(model, pcm)
	_test_unrelated_and_gate(model, pcm)
	_test_partial_and_reset(model, pcm)
	_test_error_paths(model)

	model.unload()
	_check(model.is_loaded() == false, "model.unload() releases the model")

func _test_free_decode(model, pcm: Dictionary) -> void:
	print("-- free decoding --")
	var rec = model.create_recognizer(SAMPLE_RATE)
	_check(rec != null, "free recognizer created")
	if rec == null:
		return
	_check(rec.is_valid(), "free recognizer is valid")
	_check(is_equal_approx(rec.get_sample_rate(), SAMPLE_RATE), "recognizer reports 16000 Hz")
	rec.set_words(true)

	var audio: PackedByteArray = pcm["free_good_morning.wav"]
	var out := _recognize_once(rec, audio)
	var raw_text := String(out.get("text", ""))
	var text := _norm(raw_text)
	_check(text == "good morning what can i get for you", "free decode text", "got: '" + raw_text + "'")
	var sim := _lcs_similarity(text, _norm("Good morning, what can I get for you"))
	_check(sim >= 0.9, "free decode similarity >= 0.90", "sim=%.3f" % sim)

	# Word-level timestamps/confidences (vosk_recognizer_set_words).
	var words: Array = out.get("result", [])
	_check(words.size() > 0, "word-level entries present (SetWords)", "count=%d" % words.size())
	var words_ok := true
	var detail := ""
	var prev_end := 0.0
	var word_tokens: Array[String] = []
	for entry in words:
		if typeof(entry) != TYPE_DICTIONARY:
			words_ok = false
			detail = "entry is not a Dictionary"
			break
		if not (entry.has("word") and entry.has("start") and entry.has("end") and entry.has("conf")):
			words_ok = false
			detail = "missing word/start/end/conf"
			break
		var start := float(entry["start"])
		var finish := float(entry["end"])
		var conf := float(entry["conf"])
		if finish < start or start < prev_end - 0.0001 or conf < 0.0 or conf > 1.0:
			words_ok = false
			detail = "invalid times/conf: %s" % str(entry)
			break
		prev_end = finish
		word_tokens.append(String(entry["word"]))
	_check(words_ok, "word entries have word/start/end/conf with monotonic times", detail)
	_check(" ".join(word_tokens) == text, "word list matches decoded text", "words: '" + " ".join(word_tokens) + "'")
	var duration := float(audio.size()) / (2.0 * SAMPLE_RATE)
	_check(prev_end <= duration + 0.05, "last word ends within audio duration", "end=%.3f duration=%.3f" % [prev_end, duration])

	# JSON raw accessors expose the same payload.
	var raw_json: String = rec.result_json()
	var parsed = JSON.parse_string(raw_json)
	_check(typeof(parsed) == TYPE_DICTIONARY, "result_json() is valid JSON")

func _test_grammar_selection(model, pcm: Dictionary) -> void:
	print("-- grammar-constrained selection --")
	var grammar_json := JSON.stringify(CANDIDATES)
	var rec = model.create_grammar_recognizer(SAMPLE_RATE, grammar_json)
	_check(rec != null, "grammar recognizer created from candidate JSON")
	if rec == null:
		return
	_check(rec.is_valid(), "grammar recognizer is valid")
	rec.set_words(true)

	var out_oat := _recognize_once(rec, pcm["target_oat_milk.wav"])
	var text_oat_raw := String(out_oat.get("text", ""))
	var text_oat := _norm(text_oat_raw)
	_check(text_oat == "would you like that with oat milk", "grammar selects oat-milk sentence", "got: '" + text_oat_raw + "'")
	_check(out_oat.get("result", []).size() > 0, "grammar result includes word-level entries")

	# The same recognizer can be reused for another candidate after reset().
	var out_latte := _recognize_once(rec, pcm["target_latte.wav"])
	var text_latte_raw := String(out_latte.get("text", ""))
	var text_latte := _norm(text_latte_raw)
	_check(text_latte == "i would like a large latte please", "grammar selects latte sentence after reset", "got: '" + text_latte_raw + "'")

	# Convenience helper: serialize candidate sentences to grammar JSON.
	var sentences := PackedStringArray(CANDIDATES)
	var rec2 = model.create_grammar_recognizer_from_sentences(SAMPLE_RATE, sentences)
	_check(rec2 != null, "grammar recognizer created from sentence list helper")
	if rec2 != null:
		var out2 := _recognize_once(rec2, pcm["target_latte.wav"])
		var text2 := _norm(String(out2.get("text", "")))
		_check(text2 == "i would like a large latte please", "helper-built grammar selects latte sentence", "got: '" + String(out2.get("text", "")) + "'")

func _test_unrelated_and_gate(model, pcm: Dictionary) -> void:
	print("-- unrelated content and double-layer gate --")
	var free_rec = model.create_recognizer(SAMPLE_RATE)
	var free_out := _recognize_once(free_rec, pcm["unrelated_weather.wav"])
	var unrelated_text_raw := String(free_out.get("text", ""))
	var unrelated_text := _norm(unrelated_text_raw)
	_check(unrelated_text != "", "free mode decodes the unrelated sentence", "got: '" + unrelated_text_raw + "'")
	var unrelated_best := _best_match(unrelated_text)
	_check(float(unrelated_best["similarity"]) < GATE_THRESHOLD,
			"unrelated sentence fails the 0.45 LCS gate",
			"closest='%s' sim=%.3f" % [CANDIDATES[int(unrelated_best["index"])], float(unrelated_best["similarity"])])

	# Positive path for the gate: target sentence is close to a candidate.
	var target_out := _recognize_once(free_rec, pcm["target_oat_milk.wav"])
	var target_text := _norm(String(target_out.get("text", "")))
	var target_best := _best_match(target_text)
	_check(float(target_best["similarity"]) >= GATE_THRESHOLD and int(target_best["index"]) == TARGET_OAT_INDEX,
			"target sentence passes the 0.45 gate and maps to its candidate",
			"closest='%s' sim=%.3f" % [CANDIDATES[int(target_best["index"])], float(target_best["similarity"])])

	# Grammar mode never rejects by itself: it forces one of the candidates even
	# for unrelated input, which is exactly why the free-decode gate is needed.
	var grammar_json := JSON.stringify(CANDIDATES)
	var grm_rec = model.create_grammar_recognizer(SAMPLE_RATE, grammar_json)
	var grm_out := _recognize_once(grm_rec, pcm["unrelated_weather.wav"])
	var grm_text_raw := String(grm_out.get("text", ""))
	_check(grm_text_raw != "", "grammar mode forces a candidate for unrelated input", "got: '" + grm_text_raw + "'")
	var grm_best := _best_match(_norm(grm_text_raw))
	_check(float(grm_best["similarity"]) < GATE_THRESHOLD or float(unrelated_best["similarity"]) < GATE_THRESHOLD,
			"gate rejects unrelated input despite forced grammar candidate")
	# Full double-layer verdict for unrelated audio: gate fails -> "unclear".
	var rejected := float(unrelated_best["similarity"]) < GATE_THRESHOLD
	_check(rejected, "double-layer verdict: unrelated audio rejected before selection")

func _test_partial_and_reset(model, pcm: Dictionary) -> void:
	print("-- partial results and reset --")
	var rec = model.create_recognizer(SAMPLE_RATE)
	var audio: PackedByteArray = pcm["target_latte.wav"]
	var saw_partial := false
	var offset := 0
	var end_status := 0
	while offset < audio.size():
		var chunk_end := mini(offset + 3200, audio.size())
		end_status = rec.accept_waveform(audio.slice(offset, chunk_end))
		if end_status < 0:
			break
		var partial = rec.partial_result()
		if typeof(partial) == TYPE_DICTIONARY and String(partial.get("partial", "")) != "":
			saw_partial = true
		offset = chunk_end
	_check(end_status >= 0, "streaming accept_waveform never returns -1")
	_check(saw_partial, "partial_result() returns parsed partial text while streaming")
	var first_final = rec.final_result()
	var first_text := _norm(String(first_final.get("text", "")))
	_check(first_text == "i would like a large latte please", "final_result text", "got: '" + String(first_final.get("text", "")) + "'")
	rec.reset()
	var again := _recognize_once(rec, audio)
	var again_text := _norm(String(again.get("text", "")))
	_check(again_text == first_text and again_text != "", "reset() + re-decode returns the same text", "got: '" + again_text + "'")

func _test_error_paths(model) -> void:
	print("-- error handling --")
	var bad = VoskModel.new()
	_check(bad.load_model("") == false, "empty model path returns false")
	_check(bad.load_model("res://models/does-not-exist") == false, "missing model path returns false")
	_check(bad.create_recognizer(SAMPLE_RATE) == null, "create_recognizer returns null when model is not loaded")
	_check(bad.create_grammar_recognizer(SAMPLE_RATE, "[]") == null, "grammar creator returns null when model is not loaded")

	var rec = model.create_recognizer(SAMPLE_RATE)
	_check(rec.accept_waveform(PackedByteArray()) == 0, "empty PCM returns 0")
	_check(rec.accept_waveform(PackedByteArray([1, 2, 3])) == -1, "odd-length PCM returns -1")
	_check(model.create_grammar_recognizer(SAMPLE_RATE, "") == null, "empty grammar JSON returns null")

func _recognize_once(rec, audio: PackedByteArray) -> Dictionary:
	rec.reset()
	var last_result := {}
	var offset := 0
	while offset < audio.size():
		var chunk_end := mini(offset + 3200, audio.size())
		var status: int = rec.accept_waveform(audio.slice(offset, chunk_end))
		if status < 0:
			return {}
		if status == 1:
			var chunk_result: Dictionary = rec.result()
			if String(chunk_result.get("text", "")) != "":
				last_result = chunk_result
		offset = chunk_end
	var final_result: Dictionary = rec.final_result()
	if String(final_result.get("text", "")) != "":
		last_result = final_result
	return last_result

func _best_match(normalized_text: String) -> Dictionary:
	var best_index := 0
	var best_sim := -1.0
	for i in CANDIDATES.size():
		var sim := _lcs_similarity(normalized_text, _norm(CANDIDATES[i]))
		if sim > best_sim:
			best_sim = sim
			best_index = i
	return {"index": best_index, "similarity": best_sim}

func _norm(text: String) -> String:
	var lowered := text.to_lower()
	var cleaned := ""
	for i in lowered.length():
		var code := lowered.unicode_at(i)
		if (code >= 97 and code <= 122) or (code >= 48 and code <= 57):
			cleaned += String.chr(code)
		else:
			cleaned += " "
	return " ".join(cleaned.split(" ", false))

# 2 * LCS / (len(a) + len(b)) - character-level LCS, matching the judgement spec.
func _lcs_similarity(a: String, b: String) -> float:
	if a.length() == 0 or b.length() == 0:
		return 0.0
	return 2.0 * float(_lcs_length(a, b)) / float(a.length() + b.length())

func _lcs_length(a: String, b: String) -> int:
	var b_len := b.length()
	var prev := PackedInt32Array()
	prev.resize(b_len + 1)
	var cur := PackedInt32Array()
	cur.resize(b_len + 1)
	for i in range(1, a.length() + 1):
		var a_code := a.unicode_at(i - 1)
		for j in range(1, b_len + 1):
			if a_code == b.unicode_at(j - 1):
				cur[j] = prev[j - 1] + 1
			else:
				cur[j] = maxi(prev[j], cur[j - 1])
		var tmp := prev
		prev = cur
		cur = tmp
		cur.fill(0)
	return prev[b_len]

func _u16le(bytes: PackedByteArray, offset: int) -> int:
	return int(bytes[offset]) | (int(bytes[offset + 1]) << 8)

func _u32le(bytes: PackedByteArray, offset: int) -> int:
	return int(bytes[offset]) | (int(bytes[offset + 1]) << 8) | (int(bytes[offset + 2]) << 16) | (int(bytes[offset + 3]) << 24)

func _load_wav(path: String) -> PackedByteArray:
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.size() < 12:
		_check(false, "WAV readable: " + path)
		return PackedByteArray()
	if bytes.slice(0, 4).get_string_from_ascii() != "RIFF" or bytes.slice(8, 12).get_string_from_ascii() != "WAVE":
		_check(false, "WAV header: " + path)
		return PackedByteArray()
	var pos := 12
	var fmt_ok := false
	while pos + 8 <= bytes.size():
		var chunk_id := bytes.slice(pos, pos + 4).get_string_from_ascii()
		var chunk_size := _u32le(bytes, pos + 4)
		var data_start := pos + 8
		if chunk_id == "fmt ":
			var audio_format := _u16le(bytes, data_start)
			var channels := _u16le(bytes, data_start + 2)
			var sample_rate := _u32le(bytes, data_start + 4)
			var bits := _u16le(bytes, data_start + 14)
			fmt_ok = audio_format == 1 and channels == 1 and sample_rate == 16000 and bits == 16
			if not fmt_ok:
				_check(false, "WAV format is 16 kHz mono s16: " + path,
						"fmt=%d ch=%d sr=%d bits=%d" % [audio_format, channels, sample_rate, bits])
				return PackedByteArray()
		elif chunk_id == "data":
			if not fmt_ok:
				_check(false, "WAV fmt chunk precedes data: " + path)
				return PackedByteArray()
			var data_end := mini(data_start + chunk_size, bytes.size())
			var pcm := bytes.slice(data_start, data_end)
			if pcm.size() % 2 != 0:
				pcm = pcm.slice(0, pcm.size() - 1)
			return pcm
		pos = data_start + chunk_size + (chunk_size & 1)
	_check(false, "WAV data chunk present: " + path)
	return PackedByteArray()
