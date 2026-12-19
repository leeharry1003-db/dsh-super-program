class_name VoiceJudge
extends RefCounted
## 语音判定：自由解码闸门（0.45 字符级 LCS）→ 语法约束选句 → 三维评分（覆盖 .45 / 顺序 .35 / 流利 .20）→ 四档。
## 评分文本一律使用语法模式转录，不使用 Vosk conf；流利度只看词级时间与音频时长。

const GATE_DEFAULT := 0.45
const W_COVERAGE := 0.45
const W_ORDER := 0.35
const W_FLUENCY := 0.20
const T_CLEAR := 0.85
const T_BASIC := 0.60
const T_FUZZY := 0.40
const RATE_MIN := 1.2
const RATE_MAX := 4.8
const PAUSE_GAP := 0.45

## 在候选句里找与文本字符级 LCS 最高的一句。用于闸门与语法选句。
static func best_candidate(text: String, candidates: Array) -> Dictionary:
	var norm_text := Judge.normalize(text)
	if norm_text == "" or candidates.is_empty():
		return {"index": -1, "similarity": 0.0, "text": ""}
	var best_index := 0
	var best_sim := -1.0
	for i in range(candidates.size()):
		var candidate := str(candidates[i])
		var sim := Judge.lcs_ratio(norm_text, Judge.normalize(candidate))
		if sim > best_sim:
			best_sim = sim
			best_index = i
	return {
		"index": best_index,
		"similarity": best_sim,
		"text": str(candidates[best_index]),
	}

## 第一层闸门：自由解码文本与候选句（目标 + 干扰）最高 LCS 相似度。
static func gate_check(free_text: String, candidates: Array, threshold: float = GATE_DEFAULT) -> Dictionary:
	var norm_free := Judge.normalize(free_text)
	var best := best_candidate(free_text, candidates)
	return {
		"passed": norm_free != "" and float(best["similarity"]) >= threshold,
		"similarity": float(best["similarity"]),
		"index": int(best["index"]),
		"text": str(best["text"]),
		"threshold": threshold,
	}

## 流利度：只用词级起止时间与整体语速，不看 Vosk conf。
static func fluency_from_words(words: Array, audio_duration: float = 0.0) -> float:
	var entries := []
	for entry in words:
		if not (entry is Dictionary):
			continue
		if not entry.has("start") or not entry.has("end"):
			continue
		var start := float(entry["start"])
		var finish := float(entry["end"])
		if finish <= start:
			continue
		entries.append({"start": start, "end": finish})
	if entries.is_empty():
		return 0.0
	entries.sort_custom(func(a, b): return float(a["start"]) < float(b["start"]))
	var count := entries.size()
	var span := float(entries[count - 1]["end"]) - float(entries[0]["start"])
	if span <= 0.05:
		return 0.0
	var score := 1.0
	var long_pauses := 0
	for i in range(1, count):
		var gap := float(entries[i]["start"]) - float(entries[i - 1]["end"])
		if gap > PAUSE_GAP:
			long_pauses += 1
	score -= minf(0.36, 0.12 * float(long_pauses))
	var rate := float(count) / span
	if rate < RATE_MIN:
		score -= minf(0.28, (RATE_MIN - rate) * 0.5)
	elif rate > RATE_MAX:
		score -= minf(0.18, (rate - RATE_MAX) * 0.08)
	if audio_duration > 0.0:
		# 词级结束时间超出音频长度说明时间异常，轻微扣分（不惩罚句首句尾静音）。
		if float(entries[count - 1]["end"]) > audio_duration + 0.5:
			score -= 0.10
	return clampf(score, 0.0, 1.0)

## 第二层之后的三维评分。grammar_text 必须是语法约束模式的转录。
static func score_grammar(target_en: String, grammar_text: String, grammar_words: Array = [], audio_duration: float = 0.0, modifiers: Dictionary = {}) -> Dictionary:
	var target_tokens := Judge.tokenize(target_en)
	var player_tokens := Judge.tokenize(grammar_text)
	var coverage := Judge.coverage_score(target_tokens, player_tokens)
	coverage = clampf(coverage - float(modifiers.get("coverage_penalty", 0.0)), 0.0, 1.0)
	var order := Judge.order_score(target_tokens, player_tokens)
	var fluency := clampf(fluency_from_words(grammar_words, audio_duration) + float(modifiers.get("fluency_bonus", 0.0)), 0.0, 1.0)
	var raw_score := W_COVERAGE * coverage + W_ORDER * order + W_FLUENCY * fluency
	var clear_t := float(modifiers.get("clear", T_CLEAR))
	var basic_t := float(modifiers.get("basic", T_BASIC))
	var fuzzy_t := float(modifiers.get("fuzzy", T_FUZZY))
	var tier := "fail"
	if raw_score >= clear_t:
		tier = "clear"
	elif raw_score >= basic_t:
		tier = "basic"
	elif raw_score >= fuzzy_t:
		tier = "fuzzy"
	return {
		"tier": tier,
		"tier_name": Judge.tier_display_zh(tier),
		"raw_score": raw_score,
		"score": raw_score if tier != "fail" else 0.0,
		"coverage": coverage,
		"order": order,
		"fluency": fluency,
		"missing_words": Judge._missing_words(target_tokens, player_tokens),
		"player_token_count": player_tokens.size(),
	}

## 完整语音判定。候选句必须包含目标句（顺序任意）。
## 返回 outcome：unclear（闸门未过）/ wrong（语法选了别的候选）/ judged（选目标句后的三维评分）。
static func evaluate(target_en: String, candidates: Array, free_text: String, grammar_text: String, grammar_words: Array = [], audio_duration: float = 0.0, modifiers: Dictionary = {}) -> Dictionary:
	var gate_threshold := float(modifiers.get("gate", GATE_DEFAULT))
	var gate := gate_check(free_text, candidates, gate_threshold)
	var target_norm := Judge.normalize(target_en)
	var result := {
		"source": "voice",
		"outcome": "unclear",
		"reason": "",
		"target_text": target_en,
		"target_norm": target_norm,
		"free_text": free_text,
		"grammar_text": grammar_text,
		"player_text": grammar_text,
		"selected_index": -1,
		"selected_text": "",
		"grammar_similarity": 0.0,
		"gate_sim": float(gate["similarity"]),
		"gate_threshold": gate_threshold,
		"gate_passed": bool(gate["passed"]),
		"tier": "fail",
		"tier_name": Judge.tier_display_zh("fail"),
		"raw_score": 0.0,
		"score": 0.0,
		"coverage": 0.0,
		"order": 0.0,
		"fluency": 0.0,
		"missing_words": Judge._missing_words(Judge.tokenize(target_en), Judge.tokenize(grammar_text)),
	}
	if not bool(gate["passed"]):
		result["reason"] = "gate_below_threshold"
		return result
	if Judge.normalize(grammar_text) == "":
		result["reason"] = "empty_grammar_transcript"
		return result
	var selected := best_candidate(grammar_text, candidates)
	result["selected_index"] = int(selected["index"])
	result["selected_text"] = str(selected["text"])
	result["grammar_similarity"] = float(selected["similarity"])
	var target_index := -1
	for i in range(candidates.size()):
		if Judge.normalize(str(candidates[i])) == target_norm:
			target_index = i
			break
	if target_index >= 0 and int(selected["index"]) != target_index:
		result["outcome"] = "wrong"
		result["reason"] = "selected_other_candidate"
		return result
	if target_index < 0 and Judge.lcs_ratio(grammar_text, target_en) < 0.45:
		result["outcome"] = "wrong"
		result["reason"] = "target_not_in_candidates_and_mismatch"
		return result
	var scored := score_grammar(target_en, grammar_text, grammar_words, audio_duration, modifiers)
	result.merge(scored, true)
	result["outcome"] = "judged"
	result["gate_passed"] = true
	result["player_text"] = grammar_text
	result["missing_words"] = scored.get("missing_words", [])
	return result
