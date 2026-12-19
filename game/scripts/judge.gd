class_name Judge
extends RefCounted
## 文本判定：字符级 LCS 闸门 → 覆盖率/顺序/流利度三维评分 → 四档。
## 阈值与权重来自主策划案 4.3/4.4 与 03-判定算法与评分方案.md。

const GATE_DEFAULT := 0.45
const W_COVERAGE := 0.45
const W_ORDER := 0.35
const W_FLUENCY := 0.20
const T_CLEAR := 0.85
const T_BASIC := 0.60
const T_FUZZY := 0.40

const STOP_WORDS := [
	"a", "an", "the", "and", "or", "but", "if", "to", "of", "in", "on", "at", "for",
	"from", "by", "with", "is", "am", "are", "was", "were", "be", "been", "being",
	"do", "does", "did", "have", "has", "had", "i", "you", "he", "she", "it", "we",
	"they", "me", "him", "her", "us", "them", "my", "your", "his", "its", "our",
	"their", "this", "that", "these", "those", "there", "here", "so", "as", "not",
	"no", "yes", "please", "just", "can", "could", "would", "will", "shall", "should",
	"may", "might", "must", "up", "down", "out", "over", "about", "into", "than",
	"then", "too", "very", "also", "some", "any", "what", "which", "who", "when",
	"where", "why", "how", "let", "lets", "ok", "okay",
]
const FILLERS := ["um", "uh", "er", "ah", "hmm", "well", "like", "youknow"]

static func normalize(text: String) -> String:
	var out := ""
	var pending_space := false
	var lower := text.to_lower()
	for i in range(lower.length()):
		var cp := lower.unicode_at(i)
		var is_letter := (cp >= 97 and cp <= 122) or (cp >= 48 and cp <= 57)
		if is_letter:
			if pending_space and out.length() > 0:
				out += " "
			pending_space = false
			out += char(cp)
		elif cp == 39:
			# 撇号直接删掉：I'd -> id，don't -> dont
			pass
		else:
			pending_space = true
	return out.strip_edges()

static func tokenize(text: String) -> Array:
	var n := normalize(text)
	if n == "":
		return []
	return Array(n.split(" ", false))

static func lcs_length(a: String, b: String) -> int:
	var n := a.length()
	var m := b.length()
	if n == 0 or m == 0:
		return 0
	var prev := PackedInt32Array()
	prev.resize(m + 1)
	prev.fill(0)
	for i in range(1, n + 1):
		var cur := PackedInt32Array()
		cur.resize(m + 1)
		cur[0] = 0
		var ca := a.unicode_at(i - 1)
		for j in range(1, m + 1):
			if ca == b.unicode_at(j - 1):
				cur[j] = prev[j - 1] + 1
			else:
				cur[j] = maxi(prev[j], cur[j - 1])
		prev = cur
	return prev[m]

static func lcs_ratio(a: String, b: String) -> float:
	var na := normalize(a)
	var nb := normalize(b)
	if na == "" and nb == "":
		return 1.0
	if na == "" or nb == "":
		return 0.0
	var l := lcs_length(na, nb)
	return (2.0 * float(l)) / float(na.length() + nb.length())

static func _is_content(tok: String) -> bool:
	return not STOP_WORDS.has(tok)

static func _unique(arr: Array) -> Array:
	var seen := {}
	var out := []
	for x in arr:
		if not seen.has(x):
			seen[x] = true
			out.append(x)
	return out

static func coverage_score(target_tokens: Array, player_tokens: Array) -> float:
	var t_content := []
	for t in target_tokens:
		if _is_content(t):
			t_content.append(t)
	if t_content.is_empty():
		t_content = target_tokens.duplicate()
	if t_content.is_empty():
		return 0.0
	var p_set := {}
	for p in player_tokens:
		p_set[p] = true
	var target_set := _unique(t_content)
	var matched := 0
	for t in target_set:
		if p_set.has(t) or p_set.has(t + "s") or p_set.has(t.trim_suffix("s")):
			matched += 1
	return clampf(float(matched) / float(target_set.size()), 0.0, 1.0)

static func levenshtein(a: Array, b: Array) -> int:
	var n := a.size()
	var m := b.size()
	if n == 0:
		return m
	if m == 0:
		return n
	var prev := PackedInt32Array()
	prev.resize(m + 1)
	for j in range(m + 1):
		prev[j] = j
	for i in range(1, n + 1):
		var cur := PackedInt32Array()
		cur.resize(m + 1)
		cur[0] = i
		for j in range(1, m + 1):
			var cost := 0 if a[i - 1] == b[j - 1] else 1
			cur[j] = mini(mini(prev[j] + 1, cur[j - 1] + 1), prev[j - 1] + cost)
		prev = cur
	return prev[m]

static func order_score(target_tokens: Array, player_tokens: Array) -> float:
	if target_tokens.is_empty() and player_tokens.is_empty():
		return 1.0
	var dist := levenshtein(target_tokens, player_tokens)
	var denom := maxi(1, maxi(target_tokens.size(), player_tokens.size()))
	return clampf(1.0 - float(dist) / float(denom), 0.0, 1.0)

static func fluency_score(target_tokens: Array, player_tokens: Array, raw_text: String = "") -> float:
	if player_tokens.is_empty():
		return 0.0
	var score := 1.0
	var filler_count := 0
	for t in player_tokens:
		if FILLERS.has(t):
			filler_count += 1
	score -= 0.08 * float(mini(3, filler_count))
	var dup_count := 0
	for i in range(1, player_tokens.size()):
		if player_tokens[i] == player_tokens[i - 1]:
			dup_count += 1
	score -= 0.08 * float(mini(3, dup_count))
	var tlen := target_tokens.size()
	var plen := player_tokens.size()
	if tlen > 0 and plen < int(ceil(float(tlen) * 0.5)):
		score -= 0.12
	if tlen > 0 and plen > int(ceil(float(tlen) * 1.8)):
		score -= 0.08
	var ellipsis := raw_text.count("...") + raw_text.count("…")
	score -= 0.05 * float(mini(2, ellipsis))
	return clampf(score, 0.0, 1.0)

static func judge_text(target_en: String, player_text: String, modifiers: Dictionary = {}) -> Dictionary:
	var target_norm := normalize(target_en)
	var player_norm := normalize(player_text)
	var gate := lcs_ratio(target_norm, player_norm)
	var gate_threshold := float(modifiers.get("gate", GATE_DEFAULT))
	var clear_t := float(modifiers.get("clear", T_CLEAR))
	var basic_t := float(modifiers.get("basic", T_BASIC))
	var fuzzy_t := float(modifiers.get("fuzzy", T_FUZZY))
	var res := {
		"tier": "fail", "tier_name": "没对上", "score": 0.0, "raw_score": 0.0,
		"gate_sim": gate, "gate_threshold": gate_threshold, "gate_passed": false,
		"coverage": 0.0, "order": 0.0, "fluency": 0.0,
		"target_norm": target_norm, "player_norm": player_norm,
		"missing_words": [], "player_text": player_text, "target_text": target_en,
	}
	if gate < gate_threshold:
		res["missing_words"] = _missing_words(tokenize(target_en), tokenize(player_text))
		return res
	var t_tokens := tokenize(target_en)
	var p_tokens := tokenize(player_text)
	var coverage := coverage_score(t_tokens, p_tokens)
	coverage = clampf(coverage - float(modifiers.get("coverage_penalty", 0.0)), 0.0, 1.0)
	var order := order_score(t_tokens, p_tokens)
	var fluency := fluency_score(t_tokens, p_tokens, player_text)
	fluency = clampf(fluency + float(modifiers.get("fluency_bonus", 0.0)), 0.0, 1.0)
	var score := W_COVERAGE * coverage + W_ORDER * order + W_FLUENCY * fluency
	var tier := "fail"
	if score >= clear_t:
		tier = "clear"
	elif score >= basic_t:
		tier = "basic"
	elif score >= fuzzy_t:
		tier = "fuzzy"
	res["gate_passed"] = true
	res["raw_score"] = score
	res["coverage"] = coverage
	res["order"] = order
	res["fluency"] = fluency
	res["score"] = score if tier != "fail" else 0.0
	res["tier"] = tier
	res["tier_name"] = tier_display(tier)
	res["missing_words"] = _missing_words(t_tokens, p_tokens)
	return res

static func judge_choice(selected: String, target: String) -> Dictionary:
	var ok := normalize(selected) == normalize(target)
	if ok:
		return {
			"tier": "clear", "tier_name": "清晰", "score": 1.0, "raw_score": 1.0,
			"gate_sim": 1.0, "gate_threshold": GATE_DEFAULT, "gate_passed": true,
			"coverage": 1.0, "order": 1.0, "fluency": 1.0,
			"target_norm": normalize(target), "player_norm": normalize(selected),
			"missing_words": [], "player_text": selected, "target_text": target, "is_choice": true,
		}
	return {
		"tier": "fail", "tier_name": "没对上", "score": 0.0, "raw_score": 0.0,
		"gate_sim": 0.0, "gate_threshold": GATE_DEFAULT, "gate_passed": false,
		"coverage": 0.0, "order": 0.0, "fluency": 0.0,
		"target_norm": normalize(target), "player_norm": normalize(selected),
		"missing_words": _missing_words(tokenize(target), tokenize(selected)),
		"player_text": selected, "target_text": target, "is_choice": true,
	}

static func _missing_words(target_tokens: Array, player_tokens: Array) -> Array:
	var p_set := {}
	for p in player_tokens:
		p_set[p] = true
	var out := []
	for t in _unique(target_tokens):
		if _is_content(t) and not p_set.has(t) and not p_set.has(t + "s") and not p_set.has(t.trim_suffix("s")):
			out.append(t)
	return out

static func tier_display(tier: String) -> String:
	return tier_display_zh(tier)

static func tier_display_zh(tier: String) -> String:
	match tier:
		"clear": return "清晰"
		"basic": return "基本清晰"
		"fuzzy": return "模糊"
		_: return "没对上"

static func tier_display_en(tier: String) -> String:
	match tier:
		"clear": return "Clear"
		"basic": return "Mostly Clear"
		"fuzzy": return "Blurry"
		_: return "Not Matched"

static func tier_display_i18n(tier: String) -> String:
	return tier_display_en(tier) if Loc.lang == "en" else tier_display_zh(tier)

static func tier_skill(tier: String) -> int:
	match tier:
		"clear": return 3
		"basic": return 1
		"fuzzy": return 1
		_: return 0

static func tier_ratio(tier: String) -> float:
	match tier:
		"clear": return 1.0
		"basic": return 0.75
		"fuzzy": return 0.5
		_: return 0.0
