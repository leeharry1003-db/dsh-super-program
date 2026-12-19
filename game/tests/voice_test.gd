extends SceneTree
## 语音 headless 测试：用 godot-addons/vosk/tests/fixtures/*.wav 验证输入缓冲与判定流水线
## （自由解码闸门 / 语法选句 / 三维评分 / 四档 / 词级时间流利度），不依赖 Vosk 扩展也能跑；
## 若当前平台已加载 Vosk GDExtension 且模型存在，则额外跑一遍真实解码。

const FIXTURE_DIR_REL := "../godot-addons/vosk/tests/fixtures"
const FIXTURE_JSON := "res://tests/voice_fixtures.json"

var passed := 0
var failed := 0

func check(cond: bool, msg: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
		print("  FAIL: ", msg)

func near(actual: float, expected: float, tol: float, msg: String) -> void:
	if absf(actual - expected) <= tol:
		passed += 1
	else:
		failed += 1
		print("  FAIL: %s (expected %.4f, got %.4f)" % [msg, expected, actual])

func _init() -> void:
	call_deferred("_run")

func _fixture_dir() -> String:
	return ProjectSettings.globalize_path("res://").path_join(FIXTURE_DIR_REL).simplify_path()

func _load_wav(path: String) -> Dictionary:
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.size() < 44:
		return {}
	if bytes.slice(0, 4).get_string_from_ascii() != "RIFF" or bytes.slice(8, 12).get_string_from_ascii() != "WAVE":
		return {}
	var pos := 12
	var channels := 0
	var rate := 0
	var bits := 0
	var pcm := PackedByteArray()
	while pos + 8 <= bytes.size():
		var id := bytes.slice(pos, pos + 4).get_string_from_ascii()
		var size := int(bytes[pos + 4]) | (int(bytes[pos + 5]) << 8) | (int(bytes[pos + 6]) << 16) | (int(bytes[pos + 7]) << 24)
		var start := pos + 8
		if id == "fmt ":
			channels = int(bytes[start + 2]) | (int(bytes[start + 3]) << 8)
			rate = int(bytes[start + 4]) | (int(bytes[start + 5]) << 8) | (int(bytes[start + 6]) << 16) | (int(bytes[start + 7]) << 24)
			bits = int(bytes[start + 14]) | (int(bytes[start + 15]) << 8)
		elif id == "data":
			pcm = bytes.slice(start, mini(bytes.size(), start + size))
			break
		pos = start + size + (size & 1)
	return {"channels": channels, "rate": rate, "bits": bits, "pcm": pcm}

func _words_for_tokens(text: String, start: float = 0.0, step: float = 0.34, duration: float = 0.22) -> Array:
	var out := []
	var tokens := Judge.tokenize(text)
	for i in range(tokens.size()):
		out.append({"word": tokens[i], "start": start + i * step, "end": start + i * step + duration})
	return out

func _make_capture_pcm(seconds: float, value: int = 0) -> PackedByteArray:
	var samples := int(round(seconds * 16000.0))
	var out := PackedByteArray()
	out.resize(samples * 2)
	var lo := value & 0xFF
	var hi := (value >> 8) & 0xFF
	for i in range(samples):
		out[i * 2] = lo
		out[i * 2 + 1] = hi
	return out

func _run() -> void:
	print("=== 语音 headless 测试 ===")
	var dir := _fixture_dir()
	var names := ["free_good_morning.wav", "target_latte.wav", "target_oat_milk.wav", "unrelated_weather.wav"]
	var wavs := {}
	for name in names:
		var w := _load_wav(dir.path_join(name))
		check(not w.is_empty(), "读取 fixture WAV: " + name)
		if not w.is_empty():
			check(int(w["channels"]) == 1, "fixture 单声道: " + name)
			check(int(w["rate"]) == 16000, "fixture 16kHz: " + name)
			check(int(w["bits"]) == 16, "fixture 16bit: " + name)
			wavs[name] = w["pcm"]
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(FIXTURE_JSON))
	check(parsed is Dictionary, "读取 fixture 转录（voice_fixtures.json）")
	if not (parsed is Dictionary):
		_finish()
		return
	var candidates: Array = parsed["candidates"]
	var fixtures: Dictionary = parsed["fixtures"]
	check(candidates.size() == 3, "候选句 3 个")
	# ---------------------------------------------------- 闸门 / 语法选句 / 评分
	print("[1] 双层判定与评分")
	var latte_target := str(candidates[1])
	var latte_fx: Dictionary = fixtures["target_latte.wav"]
	var latte := VoiceJudge.evaluate(latte_target, candidates, str(latte_fx["free_text"]), str(latte_fx["grammar_text"]), latte_fx["grammar_words"], float(latte_fx["duration"]), {})
	check(str(latte["outcome"]) == "judged", "目标句 target_latte 入选（outcome=judged）")
	check(bool(latte["gate_passed"]), "target_latte 通过自由解码闸门")
	check(int(latte["selected_index"]) == 1, "语法选句选中目标句索引 1")
	check(str(latte["tier"]) == "clear", "target_latte 三维评分 → 清晰")
	check(str(latte["player_text"]) == str(latte_fx["grammar_text"]), "评分文本用语法模式转录，不用自由解码文本")
	check(str(latte["grammar_text"]) != str(latte["free_text"]), "目标 fixture 的自由解码与语法转录确实不同")
	near(float(latte["order"]), 0.85714, 0.001, "target_latte 顺序分 0.857（i→a）")
	near(float(latte["score"]), 0.95, 0.002, "target_latte 综合分 0.95")
	var oat_target := str(candidates[2])
	var oat_fx: Dictionary = fixtures["target_oat_milk.wav"]
	var oat := VoiceJudge.evaluate(oat_target, candidates, str(oat_fx["free_text"]), str(oat_fx["grammar_text"]), oat_fx["grammar_words"], float(oat_fx["duration"]), {})
	check(bool(oat["gate_passed"]), "target_oat_milk 自由解码有噪声仍过闸门")
	check(str(oat["outcome"]) == "judged" and int(oat["selected_index"]) == 2, "语法选句选中 oat milk 候选")
	check(str(oat["tier"]) == "clear", "oat milk 清晰档")
	var unrelated_fx: Dictionary = fixtures["unrelated_weather.wav"]
	var unrelated := VoiceJudge.evaluate(latte_target, candidates, str(unrelated_fx["free_text"]), str(unrelated_fx["grammar_text"]), unrelated_fx["grammar_words"], float(unrelated_fx["duration"]), {})
	check(not bool(unrelated["gate_passed"]), "无关内容被闸门拒绝")
	check(float(unrelated["gate_sim"]) < 0.45, "无关内容最高 LCS < 0.45")
	check(str(unrelated["outcome"]) == "unclear", "无关内容 → 没听清（unclear）")
	check(str(unrelated["tier"]) == "fail", "没听清不给钱（fail 档）")
	# 说错句：自由解码通过闸门，但语法选了另一个候选
	var wrong := VoiceJudge.evaluate(str(candidates[0]), candidates, str(latte_fx["free_text"]), str(latte_fx["grammar_text"]), latte_fx["grammar_words"], float(latte_fx["duration"]), {})
	check(bool(wrong["gate_passed"]), "说错测试：自由解码闸门通过")
	check(str(wrong["outcome"]) == "wrong", "说错测试：语法选中的不是目标句 → wrong")
	check(int(wrong["selected_index"]) == 1, "说错测试：选中了目标之外的第 2 句")
	check(str(wrong["tier"]) == "fail", "说错不给钱（fail 档）")
	# 目标在候选里但语法转录有偏差：仍按语法文本评分
	var gm := VoiceJudge.evaluate(str(candidates[0]), candidates, str(fixtures["free_good_morning.wav"]["free_text"]), str(fixtures["free_good_morning.wav"]["grammar_text"]), fixtures["free_good_morning.wav"]["grammar_words"], float(fixtures["free_good_morning.wav"]["duration"]), {})
	check(bool(gm["gate_passed"]), "free_good_morning 过闸门")
	check(str(gm["player_text"]) == str(fixtures["free_good_morning.wav"]["grammar_text"]), "free_good_morning 评分文本为语法转录")
	check(float(gm["raw_score"]) <= 0.96, "语法转录有偏差时综合分低于完美分")
	# 四档（构造语法转录与词级时间）
	print("[2] 四档阈值")
	var target := "I would like a large latte please"
	var exact_words := _words_for_tokens(target)
	var clear_res := VoiceJudge.score_grammar(target, target, exact_words, 2.2, {})
	check(str(clear_res["tier"]) == "clear", "四档：清晰 ≥0.85")
	var basic_txt := "I would like a latte"
	var basic_res := VoiceJudge.score_grammar(target, basic_txt, _words_for_tokens(basic_txt), 1.8, {})
	check(str(basic_res["tier"]) == "basic", "四档：基本清晰 0.60–0.85（实际 %.3f）" % float(basic_res["raw_score"]))
	var fuzzy_txt := "I like"
	var fuzzy_res := VoiceJudge.score_grammar(target, fuzzy_txt, _words_for_tokens(fuzzy_txt), 0.9, {})
	check(str(fuzzy_res["tier"]) == "fuzzy", "四档：模糊 0.40–0.60（实际 %.3f）" % float(fuzzy_res["raw_score"]))
	var fail_txt := "latte"
	var slow_words := [{"word": "latte", "start": 0.0, "end": 2.2}]
	var fail_res := VoiceJudge.score_grammar(target, fail_txt, slow_words, 2.4, {})
	check(str(fail_res["tier"]) == "fail", "四档：不合格 <0.40（实际 %.3f）" % float(fail_res["raw_score"]))
	var basic_eval := VoiceJudge.evaluate(target, ["Good morning, what can I get for you", target, "Would you like that with oat milk"], target, basic_txt, _words_for_tokens(basic_txt), 1.8, {})
	check(str(basic_eval["outcome"]) == "judged" and str(basic_eval["tier"]) == "basic", "完整流水线：基本清晰档")
	# 三维权重
	var w_res := VoiceJudge.score_grammar(target, target, exact_words, 2.2, {})
	near(float(w_res["score"]), 1.0, 0.001, "满分 1.0")
	# 流利度只用词级时间，不看 conf
	print("[3] 流利度（词级时间，不看 conf）")
	var continuous := _words_for_tokens(target, 0.0, 0.34, 0.22)
	var paused := _words_for_tokens(target, 0.0, 0.34, 0.22)
	paused[3]["start"] = float(paused[2]["end"]) + 1.2
	paused[3]["end"] = float(paused[3]["start"]) + 0.22
	paused[4]["start"] = float(paused[3]["end"]) + 0.12
	paused[4]["end"] = float(paused[4]["start"]) + 0.22
	paused[5]["start"] = float(paused[4]["end"]) + 0.12
	paused[5]["end"] = float(paused[5]["start"]) + 0.22
	paused[6]["start"] = float(paused[5]["end"]) + 0.12
	paused[6]["end"] = float(paused[6]["start"]) + 0.22
	var f_cont := VoiceJudge.fluency_from_words(continuous, 2.5)
	var f_pause := VoiceJudge.fluency_from_words(paused, 3.5)
	check(f_cont > 0.99, "连续语流流利度接近 1")
	check(f_pause < f_cont - 0.05, "长停顿降低流利度")
	var with_conf_a := []
	var with_conf_b := []
	for w in continuous:
		with_conf_a.append({"word": w["word"], "start": w["start"], "end": w["end"], "conf": 0.0})
		with_conf_b.append({"word": w["word"], "start": w["start"], "end": w["end"], "conf": 1.0})
	near(VoiceJudge.fluency_from_words(with_conf_a, 2.5), VoiceJudge.fluency_from_words(with_conf_b, 2.5), 0.0001, "conf 0 与 1 的流利度完全相同（不使用 Vosk conf）")
	check(VoiceJudge.fluency_from_words([], 2.0) == 0.0, "无词级时间流利度 0")
	# 升级修正
	var bonus_res := VoiceJudge.score_grammar(target, fail_txt, slow_words, 2.4, {"fluency_bonus": 0.04})
	check(float(bonus_res["fluency"]) > float(fail_res["fluency"]), "流畅度加成生效")
	var penalty_res := VoiceJudge.score_grammar(target, target, exact_words, 2.2, {"coverage_penalty": 0.2})
	check(float(penalty_res["coverage"]) < 1.0, "覆盖率惩罚生效")
	# ---------------------------------------------------- 采集缓冲 / 预录 / 静音 / 最长
	print("[4] 采集缓冲（1.0s 预录 / 静音 4.0s / 最长 20s 起按句自适应到 60s / 松开）")
	var latte_pcm: PackedByteArray = wavs["target_latte.wav"]
	var pre_bytes := int(VoiceCapture.PREROLL_SEC * float(VoiceCapture.BYTES_PER_SEC))
	var cap := VoiceCapture.new()
	var pre_feed := pre_bytes + 12800  # 1.4s 预录，环形只留最后 1.0s
	cap.feed(latte_pcm.slice(0, pre_feed))
	check(cap.is_recording() == false, "按下前只滚动预录，不开始录音")
	cap.begin()
	check(cap.is_recording(), "按下开始录音")
	var _r1 := cap.feed(latte_pcm.slice(pre_feed, pre_feed + 19200))
	var got := cap.take_pcm()
	var expected := latte_pcm.slice(12800, pre_feed + 19200)
	check(got.size() == expected.size(), "预录缓冲：输出 1.0s+0.6s=1.6s PCM（实际 %d bytes）" % got.size())
	check(got == expected, "预录缓冲：按下前的 1.0s 句首被完整保留")
	near(cap.live_seconds(), 0.6, 0.01, "按下后新采音频 0.6s（不含 1.0s 预录）")
	check(str(cap.release()) == "released", "松开结束返回 released")
	check(not cap.is_recording(), "松开后停止录音")
	var size_after_release := cap.take_pcm().size()
	cap.feed(latte_pcm.slice(pre_feed + 19200, pre_feed + 32000))
	check(cap.take_pcm().size() == size_after_release, "松开后继续输入的音频不进入本次录音")
	# 静音 4.0s 自动停，给句中停顿留时间
	var cap_silence := VoiceCapture.new()
	cap_silence.feed(_make_capture_pcm(VoiceCapture.PREROLL_SEC, 0))
	cap_silence.begin()
	var silence_reason := ""
	var fed := 0
	while silence_reason == "" and fed < 6000:
		silence_reason = cap_silence.feed(_make_capture_pcm(0.02, 0))
		fed += 1
	check(silence_reason == "silence", "静音 4.0s 自动停（返回 %s）" % silence_reason)
	near(cap_silence.silence_seconds(), 4.0, 0.05, "静音累计约 4.0s 自动停")
	near(cap_silence.elapsed(), 5.0, 0.05, "含 1.0s 预录共 5.0s")
	check(not cap_silence.is_recording(), "静音自动停后结束录音")
	# 最长 20s（默认），长句可自适应到 60s
	var cap_max := VoiceCapture.new()
	cap_max.begin()
	var loud_chunk := latte_pcm.slice(3200, 3840)  # 20ms 语音片段
	var max_reason := ""
	var chunks := 0
	while max_reason == "" and chunks < 3000:
		max_reason = cap_max.feed(loud_chunk)
		chunks += 1
	check(max_reason == "max", "默认最长 20s 自动停（返回 %s）" % max_reason)
	near(cap_max.elapsed(), 20.0, 0.03, "默认最长 20s 截断")
	# 长句：录音上限随词数增长，避免没说完就被截断
	var short_max := VoiceCapture.max_seconds_for_text("Hello there")
	var long_line := "You don't have to stop if you still care about it."
	var long_max := VoiceCapture.max_seconds_for_text(long_line)
	near(short_max, 24.0, 0.01, "2 词短句录音上限 24s（20s 保底 + 2s/词）")
	check(long_max >= 40.0 and long_max <= 60.0, "11 词长句录音上限约 42s（实际 %.1f）" % long_max)
	var cap_long := VoiceCapture.new()
	cap_long.begin(long_max)
	near(cap_long.max_seconds(), long_max, 0.01, "采集缓冲采用长句上限")
	var long_reason := ""
	var long_chunks := 0
	while long_reason == "" and long_chunks < 5000:
		long_reason = cap_long.feed(loud_chunk)
		long_chunks += 1
	check(long_reason == "max", "长句按自适应上限停止（返回 %s）" % long_reason)
	near(cap_long.elapsed(), long_max, 0.03, "长句录音时长达到自适应上限")
	check(long_max > 20.0, "长句录音比默认 20s 更久")
	var very_long := "one two three four five six seven eight nine ten eleven twelve thirteen fourteen fifteen sixteen seventeen eighteen nineteen twenty one two three four"
	near(VoiceCapture.max_seconds_for_text(very_long), 60.0, 0.01, "超长句录音上限封顶 60s")
	# 轻声朗读（高于新阈值 0.006）不再被当成静音提前结束
	var cap_quiet := VoiceCapture.new()
	cap_quiet.begin()
	var quiet_chunk := _make_capture_pcm(0.02, 262)  # 约 0.008 RMS
	var quiet_reason := ""
	var quiet_chunks := 0
	while quiet_reason == "" and quiet_chunks < 300:
		quiet_reason = cap_quiet.feed(quiet_chunk)
		quiet_chunks += 1
	check(quiet_reason == "", "轻声朗读 6s 不会触发静音自动停")
	# 真实语音不会被静音阈值提前停掉
	var cap_speech := VoiceCapture.new()
	cap_speech.feed(latte_pcm.slice(0, 3200))
	cap_speech.begin()
	var speech_reason := ""
	var off := 3200
	while off < latte_pcm.size() and speech_reason == "":
		speech_reason = cap_speech.feed(latte_pcm.slice(off, mini(off + 3200, latte_pcm.size())))
		off += 3200
	check(speech_reason == "", "正常语音期间不会触发静音自动停")
	# 轻点取消：按住不足 0.3s 只进入输入状态，不提交识别
	var svc_tap := VoiceService.new()
	var tap_events := []
	svc_tap.recording_finished.connect(func(_pcm: PackedByteArray, reason: String): tap_events.append(reason))
	svc_tap.capture.feed(_make_capture_pcm(1.0, 0))
	svc_tap.capture.begin()
	svc_tap._recording = true
	svc_tap.capture.feed(_make_capture_pcm(0.1, 262))
	svc_tap.release_hold()
	check(tap_events.is_empty(), "按住不足 0.3s 不提交识别（轻点只进入输入状态）")
	check(not svc_tap.is_recording(), "轻点松开后结束录音状态")
	svc_tap.capture.begin()
	svc_tap._recording = true
	svc_tap.capture.feed(_make_capture_pcm(0.4, 262))
	svc_tap.release_hold()
	check(tap_events.size() == 1 and str(tap_events[0]) == "released", "按住超过 0.3s 正常提交识别")
	svc_tap.free()
	# 重采样 / 立体声转单声道
	var frames := PackedVector2Array()
	frames.resize(44100)
	for i in range(44100):
		var v := sin(TAU * 440.0 * float(i) / 44100.0) * 0.5
		frames[i] = Vector2(v, v)
	var pcm16 := VoiceService.frames_to_pcm16(frames, 44100.0)
	var sample_count := int(pcm16.size() / 2)
	check(sample_count >= 15900 and sample_count <= 16100, "44.1k 立体声重采样到 16k 单声道（%d samples）" % sample_count)
	# ---------------------------------------------------- 真实 Vosk（可选）
	print("[5] 真实 Vosk 扩展（当前平台可用时）")
	var svc := VoiceService.new()
	root.add_child(svc)
	if svc.prepare_model():
		var rec := svc.recognize(latte_pcm, candidates)
		check(bool(rec.get("ok", false)), "Vosk 识别 target_latte 成功")
		if bool(rec.get("ok", false)):
			check(str(rec.get("grammar_text", "")) != "", "Vosk 语法模式有转录")
			var real := VoiceJudge.evaluate(latte_target, candidates, str(rec.get("free_text", "")), str(rec.get("grammar_text", "")), rec.get("grammar_words", []), float(rec.get("duration", 0.0)), {})
			check(str(real.get("outcome", "")) == "judged", "真实 Vosk：target_latte 选中目标句")
			check(str(real.get("tier", "")) == "clear", "真实 Vosk：target_latte 清晰档")
		var rec_unrelated := svc.recognize(wavs["unrelated_weather.wav"], candidates)
		if bool(rec_unrelated.get("ok", false)):
			var real_bad := VoiceJudge.evaluate(latte_target, candidates, str(rec_unrelated.get("free_text", "")), str(rec_unrelated.get("grammar_text", "")), rec_unrelated.get("grammar_words", []), float(rec_unrelated.get("duration", 0.0)), {})
			check(str(real_bad.get("outcome", "")) == "unclear", "真实 Vosk：无关内容被闸门拒绝")
	else:
		print("  SKIP: Vosk 扩展/模型不可用（%s）；已完成 fixture 转录链路测试" % svc.unavailable_reason())
	svc.queue_free()
	_finish()

func _finish() -> void:
	print("=== 语音测试结果：%d 通过，%d 失败 ===" % [passed, failed])
	quit(1 if failed > 0 else 0)
