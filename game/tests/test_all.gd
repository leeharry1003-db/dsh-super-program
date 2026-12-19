extends SceneTree
## 无头测试：判定算法、内容校验、经济成长、升级三态/栏位/互斥/效果、日程、结局、存档、完整两月流程。

var passed := 0
var failed := 0
var failures: Array = []

func check(cond: bool, msg: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
		failures.append(msg)
		print("  FAIL: ", msg)

func eq(actual, expected, msg: String) -> void:
	if actual == expected:
		passed += 1
	else:
		failed += 1
		failures.append("%s (expected %s, got %s)" % [msg, str(expected), str(actual)])
		print("  FAIL: %s (expected %s, got %s)" % [msg, str(expected), str(actual)])

func near(actual: float, expected: float, tol: float, msg: String) -> void:
	if absf(float(actual) - expected) <= tol:
		passed += 1
	else:
		failed += 1
		failures.append("%s (expected %.4f, got %.4f)" % [msg, expected, float(actual)])
		print("  FAIL: %s (expected %.4f, got %.4f)" % [msg, expected, float(actual)])

func _init() -> void:
	print("=== 城市交流物语 v0.4 无头测试 ===")
	_test_content()
	_test_judge()
	_test_schedule()
	_test_economy()
	_test_upgrades()
	_test_cards_and_gating()
	_test_endings()
	_test_arrears_and_share()
	_test_save_load()
	_test_time_topics()
	_test_affinity_contact_and_notes()
	_test_shop_time()
	_test_smoke_two_months()
	print("=== 结果：%d 通过，%d 失败 ===" % [passed, failed])
	if failed > 0:
		for f in failures:
			print(" - ", f)
	quit(1 if failed > 0 else 0)

# ------------------------------------------------------------ 内容
func _test_content() -> void:
	print("[1] 内容数据")
	eq(ContentDB.locations().size(), 13, "13 个地点（含地图上的杂货商店）")
	check(ContentDB.location("store").get("kind", "") == "shop", "杂货商店是城市地图上的商店地点")
	eq(ContentDB.characters().size(), 17, "17 个人物")
	eq(ContentDB.upgrades().size(), 15, "15 件升级")
	eq(ContentDB.endings().size(), 20, "20 个结局")
	var cards := ContentDB.cards()
	check(cards.size() == 54, "场景卡 54 张（含按时段区分的便利店/餐馆日常，实际 %d）" % cards.size())
	check(ContentDB.dialogue_packs().size() == 152, "152 段对话包（含时段专属话题，实际 %d）" % ContentDB.dialogue_packs().size())
	var by_venue := {}
	for loc in ContentDB.locations():
		by_venue[loc["id"]] = 0
	for c in cards:
		by_venue[c["venue"]] = int(by_venue.get(c["venue"], 0)) + 1
		check(c.get("beats", []).size() >= 4, "卡 %s 至少 4 拍" % c["id"])
		var say_n := 0
		for b in c["beats"]:
			if b["type"] == "say":
				say_n += 1
				check(b["options"].size() == 3, "卡 %s 拍选项恰好 3 个" % c["id"])
				check(b["options"].count(b["target_en"]) == 1, "卡 %s 目标句在选项内且唯一" % c["id"])
				check(b["npc_en"] != "" and b["npc_zh"] != "" and b["target_en"] != "" and b["target_zh"] != "", "卡 %s 英中配对完整" % c["id"])
				check(b["speaker_name"] != "" and b["speaker_name_en"] != "", "卡 %s 说话者有名字" % c["id"])
		if c["kind"] == "work":
			eq(say_n, 6, "打工卡 %s 有 6 句判定（3 新 + 3 回收）" % c["id"])
			eq(c["learning"]["new"].size(), 3, "打工卡 %s 3 新句" % c["id"])
			eq(c["learning"]["recycle"].size(), 3, "打工卡 %s 3 回收句" % c["id"])
		else:
			check(say_n >= 3, "剧情卡 %s 至少 3 句判定" % c["id"])
	for loc in ContentDB.locations():
		var n: int = int(by_venue.get(loc["id"], 0))
		if loc["kind"] == "work":
			check(n >= 2, "打工地点 %s 至少 2 张卡（实际 %d）" % [loc["name"], n])
		elif loc["kind"] != "shop":
			check(n >= 1, "非打工地点 %s 至少 1 张卡（实际 %d）" % [loc["name"], n])
	# 升级三态
	var states := {}
	for u in ContentDB.upgrades():
		states[u["state"]] = int(states.get(u["state"], 0)) + 1
		check(u.has("countable") and u["countable"] != "", "升级 %s 写明可数动作" % u["id"])
	eq(states.get("buyout", 0), 10, "买断升级 10 件")
	eq(states.get("rent", 0), 2, "按月租升级 2 件")
	eq(states.get("consume", 0), 3, "一次性升级 3 件")
	# 结局 id 唯一
	var eids := {}
	for e in ContentDB.endings():
		check(not eids.has(e["id"]), "结局 id 唯一：%s" % e["id"])
		eids[e["id"]] = true
		check(e.get("lines", []).size() >= 1 and e.get("quote", "") != "", "结局 %s 有文案" % e["id"])
	# 对话包：完整 + 带时段
	var venue_periods := {}
	for loc in ContentDB.locations():
		venue_periods[loc["id"]] = loc.get("periods", []).map(func(x): return int(x))
	for p in ContentDB.dialogue_packs():
		check(p["en"] != "" and p["zh"] != "" and p["speaker_name"] != "", "对话包 %s 完整" % p["id"])
		var pp: Array = p.get("periods", [])
		check(not pp.is_empty(), "对话包 %s 标注时段" % p["id"])
		var all_open := true
		for per in pp:
			if not venue_periods[p["venue"]].has(int(per)):
				all_open = false
		check(all_open, "对话包 %s 时段属于地点营业时段" % p["id"])
	# 每个营业地点的每个时段都有可用话题
	for loc in ContentDB.locations():
		if loc["kind"] == "shop":
			continue
		for per in loc["periods"]:
			var cnt := 0
			for p in ContentDB.dialogue_packs():
				if p["venue"] == loc["id"] and p.get("periods", []).map(func(x): return int(x)).has(int(per)):
					cnt += 1
			check(cnt >= 3, "%s 在时段 %d 至少 3 个话题（实际 %d）" % [loc["name"], int(per), cnt])
	# 人物：策划设定仍在数据中，但另有玩家视角记录；每人都要有 4 条玩家记录
	for ch in ContentDB.characters():
		for key in ["stance", "demand", "plan_b", "unrelated_deadline", "unchanging", "indep_goal"]:
			check(str(ch.get(key, "")) != "", "人物 %s 字段 %s 存在" % [ch["id"], key])
		var notes: Array = ch.get("player_notes", [])
		eq(notes.size(), 4, "人物 %s 有 4 条玩家视角记录" % ch["id"])
		for note in notes:
			check(str(note.get("zh", "")) != "" and str(note.get("en", "")) != "", "人物 %s 记录双语完整" % ch["id"])
			check(str(note.get("kind", "")) in ["said", "impression"], "人物 %s 记录类型为说过的话/印象" % ch["id"])
	# 所有卡片里带好感奖励的人物都必须在该卡中实际接触（在场或说话）
	var char_ids := {}
	for ch in ContentDB.characters():
		char_ids[ch["id"]] = true
	for c in cards:
		var contact := {}
		for ch in c.get("requires_present", []):
			if char_ids.has(str(ch)):
				contact[str(ch)] = true
		for b in c.get("beats", []):
			if b.get("type", "") == "say" and char_ids.has(str(b.get("speaker", ""))):
				contact[str(b.get("speaker", ""))] = true
		for ch in c.get("reward", {}).get("affinity", {}).keys():
			check(contact.has(str(ch)), "卡 %s 的好感奖励绑定到实际接触的人物 %s" % [c["id"], str(ch)])
		if bool(c.get("repeatable", false)):
			check(c.get("reward", {}).get("affinity", {}).is_empty(), "重复排班卡 %s 不直接加好感" % c["id"])

# ------------------------------------------------------------ 判定
func _test_judge() -> void:
	print("[2] 判定算法")
	var target := "Good morning, what can I get for you?"
	var exact := Judge.judge_text(target, target)
	for key in ["tier", "score", "raw_score", "gate_sim", "coverage", "order", "fluency"]:
		check(exact.has(key), "判定结果包含 %s" % key)
	eq(exact["tier"], "clear", "完全一致 → 清晰")
	near(exact["gate_sim"], 1.0, 0.0001, "完全一致闸门相似度 1.0")
	near(exact["score"], 1.0, 0.0001, "完全一致综合分 1.0")
	var no_punct := Judge.judge_text(target, "good morning what can i get for you")
	eq(no_punct["tier"], "clear", "大小写/标点归一化后仍清晰")
	near(Judge.lcs_ratio("abc", "ac"), 0.8, 0.0001, "字符级 LCS 比例 2*2/(3+2)=0.8")
	near(Judge.lcs_ratio("abcdef", "azced"), 0.54545, 0.001, "字符级 LCS 非连续匹配（LCS=3）")
	var half := Judge.judge_text(target, "Good morning")
	check(half["gate_passed"], "半句也能过 0.45 闸门")
	check(half["tier"] in ["fuzzy", "basic", "fail"] and half["tier"] != "clear", "半句不能拿清晰")
	check(half["coverage"] < 1.0, "半句覆盖率不足")
	var unrelated := Judge.judge_text(target, "Something completely unrelated today")
	eq(unrelated["tier"], "fail", "无关内容 → 不合格")
	check(not unrelated["gate_passed"], "无关内容被 0.45 闸门拒绝")
	eq(unrelated["score"], 0.0, "闸门未过给 0 分")
	var wrong_milk := Judge.judge_text(target, "Good evening, what can I get for you?")
	check(wrong_milk["gate_passed"] and wrong_milk["tier"] != "clear", "近义替换不到清晰档")
	var fillers := Judge.judge_text(target, "um uh good morning what can I get for you")
	var clean := Judge.judge_text(target, "good morning what can I get for you")
	check(float(fillers["fluency"]) < float(clean["fluency"]), "填充词降低流利度")
	var reorder := Judge.judge_text(target, "you for get I can what morning good")
	check(float(reorder["order"]) < 0.2, "完全乱序 → 顺序分接近 0")
	check(float(reorder["coverage"]) > 0.8, "乱序仍覆盖关键词")
	var reordered_pay := Judge.judge_text(target, "you for get I can what morning good")
	check(float(reordered_pay["score"]) < float(exact["score"]), "乱序综合分低于原句")
	var choice_ok := Judge.judge_choice(target, target)
	eq(choice_ok["tier"], "clear", "只选档选中目标句 → 清晰")
	var choice_bad := Judge.judge_choice("Sorry, we're out of that today.", target)
	eq(choice_bad["tier"], "fail", "只选档选错 → 不合格")
	# 加权公式
	near(float(exact["score"]), 0.45 * float(exact["coverage"]) + 0.35 * float(exact["order"]) + 0.20 * float(exact["fluency"]), 0.0001, "三维权重 .45/.35/.20")
	# 阈值边界（主策划案 4.3：.85/.60/.40）
	var custom := Judge.judge_text("one two three four five", "one two three four five", {})
	eq(custom["tier"], "clear", "清晰阈值")
	near(Judge.tier_skill("clear"), 3.0, 0.0001, "清晰 +3 熟练度")
	near(Judge.tier_ratio("basic"), 0.75, 0.0001, "基本清晰给钱 75%")
	near(Judge.tier_ratio("fuzzy"), 0.5, 0.0001, "模糊给钱 50%")

# ------------------------------------------------------------ 日程
func _test_schedule() -> void:
	print("[3] 17 人物与日程")
	var s := GameState.new()
	s.state["day"] = 1
	s.state["period"] = 0
	var cafe_morning := s.get_present_characters("cafe")
	check(cafe_morning.has("lin") and cafe_morning.has("fang") and cafe_morning.has("chen"), "工作日早晨咖啡店有林/方姐/陈先生")
	s.state["day"] = 1
	s.state["period"] = 1
	s.state["affinity"]["fang"] = 19
	check(not s.get_present_characters("cafe").has("fang"), "方姐下午好感 19 不在场")
	s.state["affinity"]["fang"] = 20
	check(s.get_present_characters("cafe").has("fang"), "方姐下午好感 20 在场")
	s.state["day"] = 1
	s.state["period"] = 2
	var bar_weekday := s.get_present_characters("bar")
	for cid in ["alan", "leo", "laozheng", "qiangge"]:
		check(bar_weekday.has(cid), "工作日晚上酒吧有 %s" % cid)
	s.state["day"] = 6
	s.state["period"] = 2
	var bar_weekend := s.get_present_characters("bar")
	check(bar_weekend.has("leo") and bar_weekend.has("laozheng"), "周末晚上酒吧有 Leo/老郑")
	check(not bar_weekend.has("qiangge"), "周末晚上强哥不在酒吧")
	check(not bar_weekend.has("alan"), "周末晚上阿岚在公园/不在酒吧")
	s.state["day"] = 6
	s.state["period"] = 1
	s.state["affinity"]["lin"] = 39
	s.state["affinity"]["alan"] = 30
	check(not s.get_present_characters("park").has("lin"), "周末下午林好感 39 不在公园")
	s.state["affinity"]["lin"] = 40
	check(s.get_present_characters("park").has("lin"), "周末下午林好感 40 在公园")
	check(s.get_present_characters("park").has("alan"), "周末下午阿岚好感 30 在公园")
	s.state["day"] = 1
	s.state["period"] = 1
	check(s.get_present_characters("library").has("xiaotang"), "工作日下午图书馆有小唐")
	check(s.get_present_characters("community").has("xiaoxu"), "工作日下午社区中心有小徐")
	s.state["day"] = 3
	s.state["period"] = 0
	check(s.get_present_characters("hospital").has("he"), "工作日上午医院有何护士长")
	s.state["period"] = 1
	check(s.get_present_characters("bus_station").has("laoma"), "工作日下午公交总站有老马")
	# 每人至少一个不在本职地点的时段（抽检核心与常驻）
	check(s.get_present_characters("market").has("zhou") or s.get_present_characters("market").has("liu"), "菜市场有人")
	# 所有 17 人至少出现在一个日程条目
	var scheduled := {}
	for ch in ContentDB.characters():
		for sl in ch["schedule"]:
			scheduled[ch["id"]] = true
	check(scheduled.size() == 17, "17 人都有日程条目")

# ------------------------------------------------------------ 经济
func _test_economy() -> void:
	print("[4] 经济、熟练度与日结")
	var s := GameState.new()
	eq(s.state["cash"], 120, "起始现金 120")
	eq(s.state["energy"], 100, "起始体力 100")
	eq(s.state["day"], 1, "起始第 1 天")
	eq(s.state["month"], 1, "起始第 1 个月")
	eq(s.state["rent_due"], 1500, "第 1 个月房租 1500")
	eq(s.state["difficulty"], "read", "默认朗读档")
	near(s.proficiency_coef(0), 1.0, 0.0001, "熟练度 0 系数 1.00")
	near(s.proficiency_coef(20), 1.05, 0.0001, "熟练度 20 系数 1.05")
	near(s.proficiency_coef(50), 1.15, 0.0001, "熟练度 50 系数 1.15")
	near(s.proficiency_coef(60), 1.25, 0.0001, "熟练度 60 系数 1.25")
	near(s.proficiency_coef(90), 1.40, 0.0001, "熟练度 90 系数 1.40")
	# 单拍金额：咖啡店 base 60/10 = 6（朗读清晰、方姐好感 25 无修正）
	eq(s.calc_beat_pay("cafe", "clear"), 4, "咖啡店朗读清晰单拍 ¥4（60/16=3.75→4）")
	eq(s.calc_beat_pay("cafe", "basic"), 3, "咖啡店朗读基本清晰单拍约 ¥3（2.81→3）")
	eq(s.calc_beat_pay("cafe", "fuzzy"), 2, "咖啡店朗读模糊单拍 ¥2（1.875→2）")
	eq(s.calc_beat_pay("cafe", "fail"), 0, "不合格单拍 ¥0")
	s.state["skill"]["bar"] = 20
	eq(s.calc_beat_pay("bar", "clear"), 9, "酒吧熟练度 20 单拍 ¥9（8.75*1.05=9.19→9）")
	s.state["skill"]["bar"] = 0
	s.state["difficulty"] = "choice"
	eq(s.calc_beat_pay("cafe", "clear"), 2, "只选档 ×0.6 单拍 ¥2（2.25→2）")
	check(s.get_proficiency_coef_for("cafe") == 1.0, "只选档熟练度系数固定 1.00")
	s.state["difficulty"] = "memorize"
	eq(s.calc_beat_pay("cafe", "clear"), 6, "背诵档 ×1.5 单拍 ¥6（5.625→6）")
	s.state["difficulty"] = "read"
	# 给钱 + 熟练度 + 每日上限
	var a := s.award_beat("cafe_m01", "clear")
	eq(int(a["pay"]), 4, "award clear 给 ¥4")
	eq(int(a["skill_gain"]), 3, "award clear 熟练度 +3")
	eq(int(s.state["skill"]["cafe"]), 3, "咖啡店熟练度 3")
	eq(int(s.state["daily"]["income"]), 4, "今日收入 +4")
	for i in range(3):
		s.award_beat("cafe_m01", "clear")
	eq(int(s.state["skill"]["cafe"]), 12, "4 句清晰到 12（每日上限）")
	var capped := s.award_beat("cafe_m01", "clear")
	eq(int(capped["skill_gain"]), 0, "超过每日 12 点上限不再给熟练度")
	check(bool(capped["skill_capped"]), "每日熟练度上限会被标记")
	var s_choice := GameState.new()
	s_choice.state["difficulty"] = "choice"
	var ac := s_choice.award_beat("cafe_m01", "clear")
	eq(int(ac["pay"]), 2, "只选档给钱 ¥2")
	eq(int(ac["skill_gain"]), 0, "只选档不累计熟练度")
	eq(int(s_choice.state["skill"]["cafe"]), 0, "只选档熟练度保持 0")
	# 日结报表：折算时薪
	s.state["daily"]["orders"] = 3
	s.state["daily"]["work_minutes"] = 90
	s.state["daily"]["income"] = 90
	var rep := s.get_daily_report()
	eq(int(rep["hourly"]), 60, "今日收入 90 / 1.5h 折算时薪 ¥60")
	# 体力消耗
	s = GameState.new()
	var card := ContentDB.card("cafe_m01")
	eq(s.energy_cost_for(card), 22, "基础单耗体力 22")
	s.state["energy"] = 10
	var br := s.begin_card("cafe_m01")
	check(not br.get("ok", false), "体力不足不能开始新单")
	# 结束一天恢复体力
	s = GameState.new()
	s.state["day"] = 2
	s.state["energy"] = 30
	s.state["period"] = 3
	var adv := s.end_day_advance()
	eq(str(adv["mode"]), "next_day", "日结后进入下一天")
	eq(int(s.state["day"]), 3, "天数 +1")
	eq(int(s.state["energy"]), 100, "睡觉恢复体力到满")
	eq(int(s.state["period"]), 0, "新的一天从上午开始")

# ------------------------------------------------------------ 升级
func _test_upgrades() -> void:
	print("[5] 升级：三态、栏位、互斥、效果")
	var s := GameState.new()
	s.state["cash"] = 5000
	s.state["day"] = 15
	s.state["skill"]["cafe"] = 35
	s.state["affinity"]["fang"] = 55
	# 公交月卡：半径 12、月费 30、不能接夜班
	var r := s.buy_upgrade("bus_card")
	check(r.get("ok", false), "购买公交月卡成功")
	eq(int(s.state["cash"]), 4970, "公交月卡扣 ¥30")
	check(s.is_upgrade_active("bus_card"), "公交月卡生效")
	near(s.get_radius(), 12.0, 0.001, "公交月卡半径 12km")
	check(not bool(s.get_effects()["can_night"]), "公交月卡不能接夜班")
	s.state["day"] = 4
	s.state["period"] = 2
	check(not s.get_venue_access("bar").get("ok", false), "公交月卡晚上去不了酒吧")
	s.state["period"] = 0
	check(s.get_venue_access("hospital").get("ok", false), "公交月卡可去医院（12km）")
	# 自行车替换同轴
	r = s.buy_upgrade("bike")
	check(r.get("ok", false), "购买自行车成功")
	check(s.is_upgrade_active("bike") and not s.is_upgrade_active("bus_card"), "同轴自行车替换公交月卡生效")
	near(s.get_radius(), 5.0, 0.001, "自行车半径 5km")
	check(bool(s.get_effects()["can_night"]), "自行车能接夜班")
	# 地铁月卡与电单车互斥
	s = GameState.new()
	s.state["cash"] = 5000
	r = s.buy_upgrade("subway_card")
	check(r.get("ok", false), "购买地铁月卡成功")
	near(s.get_radius(), 25.0, 0.001, "地铁月卡半径 25km")
	check(bool(s.get_effects()["can_night"]), "地铁月卡可到夜场")
	var ex := s.can_buy("ebike")
	check(not ex.get("ok", false) and str(ex.get("reason", "")).contains("互斥"), "拥有地铁月卡后无法买电单车（互斥）")
	s = GameState.new()
	s.state["cash"] = 5000
	r = s.buy_upgrade("ebike")
	check(r.get("ok", false), "购买电单车成功")
	near(s.get_radius(), 8.0, 0.001, "电单车半径 8km")
	eq(int(s.get_effects()["monthly_fee"]), 80, "电单车月费 ¥80")
	var ex2 := s.can_buy("subway_card")
	check(not ex2.get("ok", false) and str(ex2.get("reason", "")).contains("互斥"), "拥有电单车后无法买地铁月卡（互斥）")
	# 耳机与词卡互斥
	s = GameState.new()
	s.state["cash"] = 5000
	s.state["day"] = 3
	r = s.buy_upgrade("earphones")
	check(r.get("ok", false), "购买降噪耳机成功")
	near(float(s.get_modifiers()["fluency_bonus"]), 0.06, 0.001, "降噪耳机流利度 +0.06")
	var ex3 := s.can_buy("flashcards")
	check(not ex3.get("ok", false) and str(ex3.get("reason", "")).contains("互斥"), "拥有耳机后无法买词卡（互斥）")
	s = GameState.new()
	s.state["cash"] = 5000
	s.state["day"] = 3
	r = s.buy_upgrade("flashcards")
	check(r.get("ok", false), "购买词卡成功")
	eq(int(s.get_effects()["extra_free_retries"]), 1, "词卡免费重录 +1")
	var ex4 := s.can_buy("earphones")
	check(not ex4.get("ok", false) and str(ex4.get("reason", "")).contains("互斥"), "拥有词卡后无法买耳机（互斥）")
	# 设备栏 3 格：公交 + 工鞋 + 耳机 = 3
	s = GameState.new()
	s.state["cash"] = 5000
	s.state["day"] = 10
	s.state["skill"]["cafe"] = 35
	s.state["affinity"]["fang"] = 55
	check(s.buy_upgrade("bus_card").get("ok", false), "装备栏测试：买公交月卡")
	var shoes_r := s.buy_upgrade("shoes")
	check(shoes_r.get("ok", false), "装备栏测试：买工鞋")
	eq(s.get_energy_max(), 105, "工鞋体力上限 100→105")
	eq(s.energy_cost_for(ContentDB.card("cafe_m01")), 19, "工鞋每单体力 22→19")
	eq(int(s.state["energy"]), 105, "购买工鞋后当前体力补到 105")
	check(s.buy_upgrade("earphones").get("ok", false), "装备栏测试：买降噪耳机")
	eq(s._active_ids_by_slot("gear").size(), 3, "设备栏已满 3/3")
	var full := s.can_buy("notepad")
	check(not full.get("ok", false) and str(full.get("reason", "")).contains("设备栏已满"), "设备栏满时不能买点单速记板")
	check(s.toggle_equip("earphones").get("ok", false), "卸下降噪耳机释放栏位")
	eq(s._active_ids_by_slot("gear").size(), 2, "卸下后设备栏 2/3")
	var pad_r := s.buy_upgrade("notepad")
	check(pad_r.get("ok", false), "释放栏位后购买点单速记板成功")
	check(bool(s.get_effects()["skip_chores"]), "点单速记板效果：跳过杂务拍")
	eq(s._active_ids_by_slot("gear").size(), 3, "点单速记板占用第 3 格")
	# 同轴工具：买复盘台替换速记板
	var desk_r := s.buy_upgrade("review_desk")
	check(desk_r.get("ok", false), "同轴购买复盘台成功")
	check(s.is_upgrade_active("review_desk") and not s.is_upgrade_active("notepad"), "复盘台替换同轴速记板")
	near(float(s.get_effects()["skill_gain_mult"]), 1.2, 0.001, "复盘台熟练度 ×1.2")
	var clear_award := s.award_beat("cafe_m01", "clear")
	eq(int(clear_award["skill_gain"]), 4, "复盘台：清晰档熟练度 3→4（3*1.2 四舍五入）")
	# 身份栏 1 格
	s = GameState.new()
	s.state["cash"] = 5000
	s.state["day"] = 12
	s.state["skill"]["cafe"] = 35
	s.state["affinity"]["fang"] = 55
	check(s.buy_upgrade("health_cert").get("ok", false), "购买健康证成功")
	check(s.get_effects()["base_price_mult"].has("cafe"), "健康证给餐饮类基础价加成")
	eq(s.calc_beat_pay("cafe", "clear"), 4, "健康证后咖啡店单拍 4（整数取整后仍为 4）")
	eq(s.calc_beat_pay("restaurant", "clear"), 7, "健康证后小餐馆单拍 6→7（6.25*1.1=6.875）")
	var idfull := s.can_buy("barista_cert")
	check(not idfull.get("ok", false) and str(idfull.get("reason", "")).contains("身份栏已满"), "身份栏满时不能买咖啡师证")
	check(s.toggle_equip("health_cert").get("ok", false), "卸下健康证")
	var bc := s.buy_upgrade("barista_cert")
	check(bc.get("ok", false), "卸下后购买咖啡师证成功")
	check(s.is_upgrade_active("barista_cert") and not s.is_upgrade_active("health_cert"), "身份栏只生效一个")
	eq(s.calc_beat_pay("cafe", "clear"), 5, "咖啡师证后单拍 4→5（3.75*1.25=4.69）")
	# 多店兼职合同
	s = GameState.new()
	s.state["cash"] = 5000
	s.state["day"] = 5
	s.state["period"] = 2
	s.state["day_work_venues"] = ["cafe"]
	s.state["owned"]["subway_card"] = {"active": true, "state": "rent", "expires_month": 0}
	check(not s.can_work_at("convenience").get("ok", false), "默认一天只能一家店")
	check(s.buy_upgrade("multi_store").get("ok", false), "购买多店兼职合同")
	check(s.can_work_at("convenience").get("ok", false), "多店合同后同日可跑第二家店")
	s.state["day_work_venues"] = ["cafe", "convenience"]
	var third := s.can_work_at("bar")
	check(not third.get("ok", false) and str(third.get("reason", "")).contains("两家店"), "多店合同最多两家店")
	eq(int(s.get_effects()["extra_work_venues"]), 2, "多店合同：同日打工店数 2")
	# 课程：一次性 + 前置
	s = GameState.new()
	s.state["cash"] = 5000
	s.state["day"] = 6
	var int_before := s.can_buy("intonation_course")
	check(not int_before.get("ok", false), "语调课需要先完成发音课")
	check(s.buy_upgrade("pronunciation_course").get("ok", false), "购买发音课成功")
	check(s.state["consumed"].has("pronunciation_course"), "发音课进入已使用记录")
	near(float(s.get_effects()["fluency_bonus"]), 0.04, 0.001, "发音课流利度 +0.04")
	check(not s.buy_upgrade("pronunciation_course").get("ok", false), "发音课不能重复购买")
	check(s.buy_upgrade("intonation_course").get("ok", false), "完成发音课后可买语调课")
	near(float(s.get_effects()["fluency_bonus"]), 0.10, 0.001, "发音课+语调课流利度 +0.10")
	# 咖啡店份额解锁 + 分红
	s = GameState.new()
	s.state["day"] = 14
	s.state["cash"] = 5000
	s.state["affinity"]["fang"] = 55
	s.state["skill"]["cafe"] = 35
	var share_day := s.can_buy("cafe_share")
	check(not share_day.get("ok", false) and str(share_day.get("reason", "")).contains("第 15 天"), "份额需要第 15 天起")
	s.state["day"] = 15
	s.state["affinity"]["fang"] = 49
	var share_aff := s.can_buy("cafe_share")
	check(not share_aff.get("ok", false) and str(share_aff.get("reason", "")).contains("方姐"), "份额需要方姐好感 ≥50")
	s.state["affinity"]["fang"] = 50
	var share_r := s.buy_upgrade("cafe_share")
	check(share_r.get("ok", false), "满足条件后购买咖啡店份额成功")
	check(bool(s.state["flags"].get("share_owned", false)), "购买份额设置 share_owned 标记")
	check(bool(s.get_effects()["has_share"]), "份额效果生效")
	# 月费与分红
	s.state["cash"] = 1600
	s.state["day"] = 30
	s.state["rent_due"] = 1500
	var rent_res := s.attempt_rent()
	check(rent_res.get("paid", false), "有份额时交房租成功")
	eq(int(rent_res["report"]["dividend"]), 240, "20% 份额分红 ¥240（基准 1200）")
	eq(int(s.state["cash"]), 1600 - 1500 + 240, "交租+分红后现金正确")
	# 月费与断供
	s = GameState.new()
	s.state["cash"] = 1500
	s.state["day"] = 30
	s.state["rent_due"] = 1500
	s.state["owned"]["bus_card"] = {"active": true, "state": "rent", "expires_month": 0}
	var rr := s.attempt_rent()
	check(rr.get("paid", false), "月费断供情况下房租仍先交上")
	check(not s.is_upgrade_active("bus_card"), "现金不够扣月费时月租道具失效")
	eq(int(s.state["cash"]), 0, "月费未扣，现金为 0")
	check(rr["report"]["lapsed"].has("公交月卡"), "月费断供记录在报表")
	s = GameState.new()
	s.state["cash"] = 1600
	s.state["day"] = 30
	s.state["rent_due"] = 1500
	s.state["owned"]["bus_card"] = {"active": true, "state": "rent", "expires_month": 0}
	var rr2 := s.attempt_rent()
	eq(int(rr2["report"]["fees"]), 30, "月费自动扣 ¥30")
	eq(int(s.state["cash"]), 70, "1600 - 1500 - 30 = 70")
	check(s.is_upgrade_active("bus_card"), "足够扣月费时月租道具保持生效")
	# 词卡月末过期
	s = GameState.new()
	s.state["cash"] = 5000
	s.state["day"] = 10
	check(s.buy_upgrade("flashcards").get("ok", false), "购买词卡")
	s.state["day"] = 30
	s.state["cash"] = 2000
	var r3 := s.attempt_rent()
	if r3.get("paid", false):
		var mn := s.start_next_month()
		check(not s.state["owned"].has("flashcards"), "词卡在第二个月开始前过期")
		check(mn["expired"].has("词卡口袋本"), "过期列表包含词卡口袋本")

# ------------------------------------------------------------ 卡片门槛与主流程条件
func _test_cards_and_gating() -> void:
	print("[6] 卡片条件与主线开关")
	var s := GameState.new()
	s.state["day"] = 1
	s.state["period"] = 0
	s.state["energy"] = 100
	var avail := s.get_available_cards("cafe")
	var ids := []
	for c in avail:
		ids.append(c["id"])
	check(ids.has("cafe_m01") and ids.has("cafe_repeat"), "第一天上午咖啡店可触发首单与日常")
	var br := s.begin_card("cafe_m01")
	check(br.get("ok", false), "开始首单成功")
	eq(int(s.state["energy"]), 100 - 22, "开始首单扣 22 体力")
	# 完成首单
	s.complete_card("cafe_m01")
	check(bool(s.state["flags"].get("cafe_intro_done", false)), "首单设置 cafe_intro_done")
	check(int(s.state["affinity"]["lin"]) >= 13 and int(s.state["affinity"]["fang"]) >= 28, "首单给林/方姐好感")
	ids = []
	for c in s.get_available_cards("cafe"):
		ids.append(c["id"])
	check(not ids.has("cafe_m01"), "已看过的非重复卡不再出现")
	check(ids.has("cafe_repeat"), "可重复卡仍在")
	# 同日重复日常卡允许（冷却 0）
	s.state["energy"] = 100
	s.state["period"] = 1
	var br2 := s.begin_card("cafe_repeat")
	check(br2.get("ok", false), "同一张可重复卡同一天可再做")
	s.complete_card("cafe_repeat")
	check(s.get_available_cards("cafe").any(func(c): return c["id"] == "cafe_repeat"), "重复卡仍可继续排班")
	# 一天一家店
	s.state["day_work_venues"] = ["cafe"]
	check(not s.can_work_at("convenience").get("ok", false), "默认同日第二家店被拦")
	# 酒吧：太远 → 需要交通工具
	s.state["day"] = 5
	s.state["period"] = 2
	check(not s.get_venue_access("bar").get("ok", false), "步行去不了酒吧")
	s.state["owned"]["subway_card"] = {"active": true, "state": "rent", "expires_month": 0}
	check(s.get_venue_access("bar").get("ok", false), "地铁月卡可到酒吧")
	var bar_avail := s.get_available_cards("bar")
	var bar_ids := []
	for c in bar_avail:
		bar_ids.append(c["id"])
	check(bar_ids.has("bar_m01"), "第 5 天晚上酒吧可触发第一次上台")
	s.state["day_work_venues"] = []
	var bb := s.begin_card("bar_m01")
	check(bb.get("ok", false), "开始酒吧首单成功")
	s.complete_card("bar_m01")
	check(bool(s.state["flags"].get("bar_hired", false)), "酒吧首单设置 bar_hired")
	# 主线卡：林的车票（周末下午，林好感 ≥40，day≥14）
	s = GameState.new()
	s.state["day"] = 14
	s.state["period"] = 1
	s.state["affinity"]["lin"] = 39
	check(not s.get_present_characters("park").has("lin"), "林好感不足不在公园")
	s.state["affinity"]["lin"] = 40
	var p_ids := []
	for c in s.get_available_cards("park"):
		p_ids.append(c["id"])
	check(p_ids.has("park_a03"), "第 14 天周末下午林的车票可触发")
	var lin_choice := s.apply_choice("park_a03", 0)
	check(bool(s.state["flags"].get("lin_stayed", false)), "林的车票选择“别走”设置 lin_stayed")
	# 阿岚中文歌选择
	s = GameState.new()
	s.state["day"] = 15
	s.state["period"] = 2
	s.state["flags"]["bar_hired"] = true
	s.state["flags"]["bar_alan_met"] = true
	s.state["owned"]["subway_card"] = {"active": true, "state": "rent", "expires_month": 0}
	var b_ids := []
	for c in s.get_available_cards("bar"):
		b_ids.append(c["id"])
	check(b_ids.has("bar_m05"), "第 15 天酒吧可触发阿岚中文歌")
	s.apply_choice("bar_m05", 0)
	check(bool(s.state["flags"].get("alan_sang", false)), "选择唱中文歌设置 alan_sang")
	# 医院健康证
	s = GameState.new()
	s.state["day"] = 2
	s.state["period"] = 0
	s.state["owned"]["bus_card"] = {"active": true, "state": "rent", "expires_month": 0}
	var h_ids := []
	for c in s.get_available_cards("hospital"):
		h_ids.append(c["id"])
	check(h_ids.has("hospital_a01"), "医院可触发健康证剧情")
	var hb := s.begin_card("hospital_a01")
	check(hb.get("ok", false), "开始健康证剧情成功")
	s.complete_card("hospital_a01")
	check(s.is_upgrade_active("health_cert"), "医院剧情获得并装备健康证")
	check(s.get_venue_access("restaurant").get("ok", false), "有健康证后可进入小餐馆")
	# 小餐馆打工卡需要健康证
	s = GameState.new()
	check(not s.get_venue_access("restaurant").get("ok", false), "无健康证进不了小餐馆")
	# 日程条件：周末公园阿岚
	s = GameState.new()
	s.state["day"] = 6
	s.state["period"] = 1
	s.state["affinity"]["alan"] = 29
	check(not s.get_present_characters("park").has("alan"), "阿岚好感不足不在公园")
	s.state["affinity"]["alan"] = 30
	check(s.get_present_characters("park").has("alan"), "阿岚好感 30 周末在公园")

# ------------------------------------------------------------ 结局
func _ending_setup(flags: Dictionary, owned_ids: Array, month: int, cash: int, skills: Dictionary = {}) -> GameState:
	var s := GameState.new()
	s.state["month"] = month
	s.state["day"] = 30
	s.state["cash"] = cash
	for f in flags.keys():
		s.state["flags"][f] = flags[f]
	for oid in owned_ids:
		s.grant_upgrade(str(oid))
	for k in skills.keys():
		s.state["skill"][k] = int(skills[k])
	return s

func _test_endings() -> void:
	print("[7] 20 个结局判定与优先级")
	var seen := {}
	var cases := []
	cases.append(["ordinary", _ending_setup({}, [], 1, 500)])
	cases.append(["lin_stayed", _ending_setup({"lin_stayed": true}, [], 1, 500)])
	cases.append(["lin_left", _ending_setup({"lin_left": true}, [], 1, 500)])
	cases.append(["alan_sang", _ending_setup({"alan_sang": true}, [], 1, 500)])
	cases.append(["leo_shop", _ending_setup({"leo_shop": true}, [], 1, 500)])
	cases.append(["share_kept", _ending_setup({"share_owned": true}, [], 1, 500)])
	cases.append(["player_left", _ending_setup({"player_left": true}, [], 1, 500)])
	cases.append(["combo_lin_leo", _ending_setup({"lin_stayed": true, "leo_shop": true}, [], 1, 500)])
	cases.append(["combo_alan_fang", _ending_setup({"alan_sang": true}, ["cafe_share"], 1, 500)])
	cases.append(["combo_lin_alan", _ending_setup({"lin_stayed": true, "alan_sang": true}, [], 1, 500)])
	cases.append(["combo_qiang_leo", _ending_setup({"qiang_left": true, "leo_shop": true}, [], 1, 500)])
	cases.append(["combo_fang_qiang", _ending_setup({"qiang_saved": true}, ["cafe_share"], 1, 500)])
	cases.append(["three_lines", _ending_setup({"alan_sang": true, "leo_shop": true, "qiang_saved": true}, [], 1, 500)])
	cases.append(["second_branch", _ending_setup({}, ["multi_store"], 2, 500, {"convenience": 30})])
	cases.append(["second_mentor", _ending_setup({}, [], 2, 500, {"bar": 40})])
	cases.append(["second_share_kept", _ending_setup({"share_extra_paid": true}, [], 2, 500)])
	cases.append(["second_share_exited", _ending_setup({"share_exited": true}, [], 2, 500)])
	cases.append(["second_small_room", _ending_setup({}, [], 2, 149)])
	cases.append(["second_ordinary", _ending_setup({}, [], 2, 500)])
	# 破产通过交租流程验证
	var bs := _ending_setup({}, [], 1, 900)
	bs.state["affinity"]["zhou"] = 10
	var br := bs.attempt_rent()
	check(br.get("bankrupt", false), "现金不足且无缓冲触发破产")
	eq(str(bs.state["ending_id"]), "bankrupt", "破产结局 id")
	seen["bankrupt"] = true
	for item in cases:
		var expected: String = item[0]
		var s: GameState = item[1]
		var e := s.evaluate_ending()
		eq(str(e["id"]), expected, "结局判定：%s" % expected)
		seen[str(e["id"])] = true
	eq(seen.size(), 20, "20 个结局全部可被判定到（实际 %d）" % seen.size())
	# 第二个月结局优先于第一月组合
	var s_prio := _ending_setup({"lin_stayed": true, "leo_shop": true}, [], 2, 500, {"bar": 40})
	eq(str(s_prio.evaluate_ending()["id"]), "second_mentor", "第二月结局优先于第一月组合")
	# 破产优先级最高（交租流程）
	var s_bank := _ending_setup({"lin_stayed": true}, [], 1, 100)
	s_bank.state["affinity"]["zhou"] = 0
	s_bank.attempt_rent()
	eq(str(s_bank.state["ending_id"]), "bankrupt", "破产优先级高于其他结局")

# ------------------------------------------------------------ 欠租 / 份额追加
func _test_arrears_and_share() -> void:
	print("[8] 欠租缓冲与第二个月份额追加")
	# 缓冲 0/3/7
	var s := GameState.new()
	s.state["affinity"]["zhou"] = 29
	eq(s.get_rent_buffer_days(), 0, "周叔好感 <30 缓冲 0 天")
	s.state["affinity"]["zhou"] = 30
	eq(s.get_rent_buffer_days(), 3, "周叔好感 30–59 缓冲 3 天")
	s.state["affinity"]["zhou"] = 60
	eq(s.get_rent_buffer_days(), 7, "周叔好感 ≥60 缓冲 7 天")
	# 欠租 3 天，耗尽 → 破产
	s = GameState.new()
	s.state["day"] = 30
	s.state["cash"] = 1400
	s.state["rent_due"] = 1500
	s.state["affinity"]["zhou"] = 30
	var r := s.attempt_rent()
	check(not r.get("paid", false) and r.get("can_grace", false), "现金不足有好感 → 可进欠租缓冲")
	eq(int(r.get("buffer", 0)), 3, "缓冲 3 天")
	s.enter_arrears(3)
	check(bool(s.state["in_arrears"]), "进入欠租状态")
	eq(int(s.state["day"]), 31, "欠租进入第 31 天")
	eq(int(s.state["arrears_left"]), 3, "剩余缓冲 3 天")
	eq(int(s.state["period"]), 0, "新一天从上午开始")
	var adv1 := s.end_day_advance()
	eq(str(adv1["mode"]), "next_day", "欠租第 1 天未筹够继续")
	eq(int(s.state["arrears_left"]), 2, "缓冲剩 2 天")
	var adv2 := s.end_day_advance()
	eq(int(s.state["arrears_left"]), 1, "缓冲剩 1 天")
	var adv3 := s.end_day_advance()
	eq(str(adv3["mode"]), "bankrupt", "缓冲耗尽 → 破产")
	eq(str(adv3["ending"]["id"]), "bankrupt", "破产结局对象")
	# 缓冲期内筹够 → 交租进入结局
	s = GameState.new()
	s.state["day"] = 30
	s.state["cash"] = 1400
	s.state["rent_due"] = 1500
	s.state["affinity"]["zhou"] = 30
	s.enter_arrears(3)
	s.state["cash"] = 1500
	var adv_pay := s.end_day_advance()
	eq(str(adv_pay["mode"]), "rent", "缓冲期内筹够房租 → 进入交租")
	var pay := s.attempt_rent()
	check(pay.get("paid", false), "缓冲期内交租成功")
	check(not s.state["in_arrears"], "交租后清除欠租状态")
	# 无缓冲 → 破产
	s = GameState.new()
	s.state["day"] = 30
	s.state["cash"] = 1000
	s.state["affinity"]["zhou"] = 10
	var rf := s.attempt_rent()
	check(rf.get("bankrupt", false), "无缓冲且钱不够 → 直接破产")
	# 第二个月开始：房租 1800 + 份额追加
	s = GameState.new()
	s.state["day"] = 15
	s.state["cash"] = 5000
	s.state["affinity"]["fang"] = 55
	s.state["skill"]["cafe"] = 35
	check(s.buy_upgrade("cafe_share").get("ok", false), "买份额")
	s.state["day"] = 30
	s.state["period"] = 3
	var rent_ok := s.attempt_rent()
	check(rent_ok.get("paid", false), "第 1 个月交租成功")
	var nm := s.start_next_month()
	eq(int(s.state["month"]), 2, "进入第 2 个月")
	eq(int(s.state["rent_due"]), 1800, "第 2 个月房租 1800")
	eq(int(s.state["day"]), 1, "第 2 个月从第 1 天开始")
	check(bool(nm["share_addon"]), "持有份额时第 2 个月要求追加")
	var cash_before := int(s.state["cash"])
	var pay_addon := s.resolve_share_addon(true)
	check(pay_addon.get("ok", false), "追加 ¥500 成功")
	eq(int(s.state["cash"]), cash_before - 500, "追加款扣 ¥500")
	check(bool(s.state["flags"].get("share_extra_paid", false)), "设置 share_extra_paid")
	# 退出份额
	s = GameState.new()
	s.state["cash"] = 5000
	s.state["day"] = 15
	s.state["affinity"]["fang"] = 55
	s.state["skill"]["cafe"] = 35
	s.buy_upgrade("cafe_share")
	s.state["day"] = 30
	s.attempt_rent()
	s.start_next_month()
	var exit_res := s.resolve_share_addon(false)
	check(exit_res.get("ok", false), "退出份额成功")
	check(not s.state["owned"].has("cafe_share"), "退出后移除份额")
	check(bool(s.state["flags"].get("share_exited", false)), "设置 share_exited")
	check(not bool(s.state["flags"].get("share_owned", true)), "退出后清除 share_owned")
	# 第 2 个月交 1800 触发第二月结局
	s = GameState.new()
	s.state["month"] = 2
	s.state["day"] = 30
	s.state["rent_due"] = 1800
	s.state["cash"] = 2000
	s.state["period"] = 3
	var r2 := s.attempt_rent()
	check(r2.get("paid", false), "第 2 个月交租成功")
	eq(str(r2["ending"]["id"]), "second_ordinary", "第 2 个月交租后触发第二月结局")
	eq(int(s.state["cash"]), 200, "第 2 个月交租后现金 200")
	# 份额追加未付时现金不足也可退出
	s = GameState.new()
	s.state["owned"]["cafe_share"] = {"active": true, "state": "buyout", "expires_month": 0}
	s.state["cash"] = 100
	var poor := s.resolve_share_addon(true)
	check(not poor.get("ok", false), "现金不足时不能追加份额")

# ------------------------------------------------------------ 存档
func _test_save_load() -> void:
	print("[9] 3 槽 JSON 存档与容错")
	# 清理测试槽位
	for slot in [1, 2, 3]:
		SaveSystem.delete_slot(slot)
	var s := GameState.new()
	s.state["cash"] = 777
	s.state["day"] = 12
	s.state["month"] = 2
	s.state["difficulty"] = "memorize"
	s.state["affinity"]["lin"] = 66
	s.state["skill"]["cafe"] = 21
	s.state["flags"]["test_flag"] = true
	s.state["owned"]["bus_card"] = {"active": true, "state": "rent", "expires_month": 0}
	s.state["settings"]["volume"] = 35
	s.state["settings"]["mute"] = true
	s.state["settings"]["language"] = "en"
	s.state["pack_recent"] = ["pack_001", "pack_002"]
	s.state["met"] = {"lin": true, "fang": true}
	s.state["contacts"] = {"lin": 3, "fang": 2}
	check(SaveSystem.save_slot(1, s.to_save()), "保存到槽位 1")
	check(SaveSystem.slot_exists(1), "槽位 1 文件存在")
	var info := SaveSystem.slot_info(1)
	check(info.get("exists", false), "槽位信息存在")
	eq(int(info.get("cash", 0)), 777, "槽位信息现金 777")
	eq(str(info.get("difficulty", "")), "memorize", "槽位信息难度 memorize")
	var s2 := GameState.new()
	s2.from_save(SaveSystem.load_slot(1))
	eq(int(s2.state["cash"]), 777, "读取后现金 777")
	eq(int(s2.state["day"]), 12, "读取后天数 12")
	eq(int(s2.state["month"]), 2, "读取后月份 2")
	eq(str(s2.state["difficulty"]), "memorize", "读取后难度 memorize")
	eq(int(s2.state["affinity"]["lin"]), 66, "读取后好感 lin 66")
	eq(int(s2.state["skill"]["cafe"]), 21, "读取后熟练度 café 21")
	check(bool(s2.state["flags"].get("test_flag", false)), "读取后 flag 保留")
	check(s2.state["owned"].has("bus_card") and bool(s2.state["owned"]["bus_card"]["active"]), "读取后升级状态保留")
	eq(int(s2.state["settings"]["volume"]), 35, "读取后设置音量 35")
	eq(str(s2.state["settings"]["language"]), "en", "读取后语言 en")
	eq(s2.state["pack_recent"].size(), 2, "读取后对话包去重记录保留")
	check(s2.is_met("lin") and s2.is_met("fang") and not s2.is_met("alan"), "读取后已遇见人物保留")
	eq(s2.contacts_for("lin"), 3, "读取后接触次数保留")
	# 旧档兼容：没有 met 字段时，按已完成的卡补记接触
	var old_save := {"cash": 500, "played": {"cafe_m01": 2}}
	var s_old := GameState.new()
	s_old.from_save(old_save)
	check(s_old.is_met("lin") and s_old.is_met("fang"), "旧档按已看过的卡补记遇见人物")
	check(s_old.contacts_for("lin") >= 1 and s_old.contacts_for("chen") == 0, "旧档补记接触次数")
	check(s_old.unlocked_notes("lin")[0].get("unlocked", false), "旧档补记后首条玩家记录解锁")
	# 槽位独立
	var s_other := GameState.new()
	s_other.state["cash"] = 100
	SaveSystem.save_slot(2, s_other.to_save())
	eq(int(SaveSystem.slot_info(2).get("cash", 0)), 100, "槽位 2 独立保存")
	eq(int(SaveSystem.slot_info(1).get("cash", 0)), 777, "槽位 1 不受槽位 2 影响")
	SaveSystem.delete_slot(2)
	check(not SaveSystem.slot_exists(2), "删除槽位 2")
	# 缺字段容错
	var s3 := GameState.new()
	s3.from_save({"cash": 321, "day": 7})
	eq(int(s3.state["cash"]), 321, "缺字段存档：现金读取")
	eq(int(s3.state["day"]), 7, "缺字段存档：天数读取")
	eq(int(s3.state["month"]), 1, "缺字段存档：月份默认 1")
	eq(int(s3.state["energy"]), 100, "缺字段存档：体力默认 100")
	eq(str(s3.state["difficulty"]), "read", "缺字段存档：难度默认 read")
	check(s3.state["owned"] is Dictionary and s3.state["flags"] is Dictionary, "缺字段存档：字典补默认值")
	# 完全空/损坏
	s3.from_save({})
	eq(int(s3.state["cash"]), 120, "空存档回退默认")
	check(s3.state["affinity"].has("lin"), "空存档补默认好感")
	# 设置持久化
	SaveSystem.save_settings({"volume": 40, "mute": false, "vibration": false, "language": "zh"})
	var st := SaveSystem.load_settings()
	eq(int(st.get("volume", 0)), 40, "设置文件保存音量")
	eq(bool(st.get("vibration", true)), false, "设置文件保存震动开关")
	eq(str(st.get("language", "")), "zh", "设置文件保存语言")
	for slot in [1, 2, 3]:
		SaveSystem.delete_slot(slot)

# ------------------------------------------------------------ 时段话题
func _test_time_topics() -> void:
	print("[10] 话题按时段区分")
	var s := GameState.new()
	s.state["day"] = 2
	s.state["period"] = 0
	s.state["energy"] = 100
	var morning_ids := s.get_available_cards("convenience").map(func(c): return c["id"])
	check(morning_ids.has("conv_repeat"), "便利店上午有早班日常")
	check(not morning_ids.has("conv_repeat_noon") and not morning_ids.has("conv_repeat_night"), "便利店上午不出现下午/夜班日常")
	check(not morning_ids.has("conv_m01"), "便利店“夜班面试”不会在上午出现")
	s.state["period"] = 1
	var afternoon_ids := s.get_available_cards("convenience").map(func(c): return c["id"])
	check(afternoon_ids.has("conv_repeat_noon"), "便利店下午有下午班日常")
	check(not afternoon_ids.has("conv_repeat") and not afternoon_ids.has("conv_m01"), "便利店下午不出现早班/夜班专属话题")
	s.state["period"] = 2
	var night_ids := s.get_available_cards("convenience").map(func(c): return c["id"])
	check(night_ids.has("conv_repeat_night") and night_ids.has("conv_m01"), "便利店晚上有夜班日常与夜班剧情")
	# 咖啡店上午/下午
	var cs := GameState.new()
	cs.state["day"] = 1
	cs.state["period"] = 0
	check(cs.get_available_cards("cafe").any(func(c): return c["id"] == "cafe_m01"), "咖啡店上午可触发第一杯拿铁")
	cs.state["period"] = 1
	check(not cs.get_available_cards("cafe").any(func(c): return c["id"] == "cafe_m01"), "咖啡店下午不触发早高峰首单")
	check(cs.get_available_cards("cafe").any(func(c): return c["id"] == "cafe_repeat"), "咖啡店下午仍有普通班次")
	# 抽取对话包时严格遵守时段
	var ps := GameState.new()
	ps.state["day"] = 15
	ps.state["period"] = 1
	var afternoon_only_seen := false
	var rng := RandomNumberGenerator.new()
	rng.seed = 12345
	seed(12345)
	for i in range(120):
		ps.state["pack_recent"] = []
		var pack := ps.pick_dialogue_pack("convenience")
		if i == 0:
			check(not pack.is_empty(), "下午抽到便利店对话包")
		if not pack.is_empty():
			var pp: Array = pack.get("periods", [])
			var ppi: Array = pp.map(func(x): return int(x))
			if not ppi.is_empty() and not ppi.has(1):
				check(false, "下午抽到非下午话题 %s %s" % [pack["id"], str(ppi)])
			if ppi == [1]:
				afternoon_only_seen = true
			if str(pack.get("en", "")).contains("Morning!"):
				check(false, "下午不应抽到 Morning 话题")
	check(afternoon_only_seen, "下午能抽到下午专属话题")
	# 具体数据指认
	eq(ContentDB.dialogue_packs().filter(func(p): return p["id"] == "pack_002")[0]["periods"].map(func(x): return int(x)), [0], "“Morning!” 话题只属于上午")
	eq(ContentDB.dialogue_packs().filter(func(p): return p["id"] == "pack_018")[0]["periods"].map(func(x): return int(x)), [2], "“Evening.” 话题只属于晚上")

# ------------------------------------------------------------ 好感接触绑定 / 玩家记录
func _test_affinity_contact_and_notes() -> void:
	print("[11] 好感绑定接触与玩家记录解锁")
	var s := GameState.new()
	s.state["day"] = 1
	s.state["period"] = 0
	s.state["energy"] = 100
	# 未遇见：记录全是问号、好感可见
	check(not s.is_met("lin") and not s.is_met("xiaotang"), "开局没有遇见过任何人")
	check(s.contacts_for("lin") == 0, "开局接触次数为 0")
	var lin_notes := s.unlocked_notes("lin")
	eq(lin_notes.size(), 4, "林的玩家记录有 4 条")
	check(not bool(lin_notes[0].get("unlocked", true)), "未遇见时第一条记录也是锁住的")
	# 开始首单：遇见林/方姐，接触 +1
	var br := s.begin_card("cafe_m01")
	check(br.get("ok", false), "开始首单成功")
	check(s.is_met("lin") and s.is_met("fang"), "开始场景即遇见在场的林/方姐")
	eq(s.contacts_for("lin"), 1, "首单接触林 1 次")
	var lin_after_begin := s.unlocked_notes("lin")
	check(bool(lin_after_begin[0].get("unlocked", false)), "首次接触后林的第一条记录解锁")
	check(not bool(lin_after_begin[1].get("unlocked", true)), "首次接触只解锁一条记录")
	var lin_before := int(s.state["affinity"]["lin"])
	var fang_before := int(s.state["affinity"]["fang"])
	var gains := s.complete_card("cafe_m01")
	check(int(s.state["affinity"]["lin"]) == lin_before + 3, "首单里与林接触 → 林好感 +3")
	check(int(s.state["affinity"]["fang"]) == fang_before + 3, "首单里与方姐接触 → 方姐好感 +3")
	check(int(gains["affinity"].get("lin", 0)) == 3 and int(gains["affinity"].get("fang", 0)) == 3, "结算列出接触人物的好感变化")
	eq(s.contacts_for("lin"), 1, "完成同一场景不会重复计接触次数")
	# 重复打工（林不在场）不加林好感
	s.state["period"] = 1
	s.state["energy"] = 100
	var lin_before_repeat := int(s.state["affinity"]["lin"])
	var rep := s.begin_card("cafe_repeat")
	check(rep.get("ok", false), "下午开始咖啡店日常")
	var rep_gains := s.complete_card("cafe_repeat")
	eq(int(s.state["affinity"]["lin"]), lin_before_repeat, "咖啡店日常没有与林接触 → 林好感不增加")
	check(rep_gains["affinity"].is_empty(), "重复排班没有任何好感收益")
	# 便利店下午班：王姐不在场时不应加王姐好感
	var w := GameState.new()
	w.state["day"] = 2
	w.state["period"] = 1
	w.state["energy"] = 100
	w.state["owned"]["bus_card"] = {"active": true, "state": "rent", "expires_month": 0}
	var wang_before := int(w.state["affinity"]["wang"])
	var wr := w.begin_card("conv_repeat_noon")
	check(wr.get("ok", false), "便利店下午班可开始")
	var w_gains := w.complete_card("conv_repeat_noon")
	eq(int(w.state["affinity"]["wang"]), wang_before, "下午班没碰到王姐 → 王姐好感不增加")
	check(w_gains["affinity"].is_empty(), "下午班没有好感收益")
	# 陈先生燕麦奶：陈先生在场，只有陈先生加好感（林不在本场景）
	var c := GameState.new()
	c.state["day"] = 2
	c.state["period"] = 0
	c.state["energy"] = 100
	c.state["affinity"]["chen"] = 5
	c.state["flags"]["cafe_intro_done"] = true
	var lin_c_before := int(c.state["affinity"]["lin"])
	var cg := c.complete_card("cafe_m02")
	check(int(cg["affinity"].get("chen", 0)) == 6, "陈先生在场场景 → 陈先生好感 +6")
	check(not cg["affinity"].has("lin"), "陈先生场景里林不在场 → 林好感不变")
	eq(int(c.state["affinity"]["lin"]), lin_c_before, "林好感保持原值")
	# 选择好感也要求接触
	var p := GameState.new()
	p.state["day"] = 14
	p.state["period"] = 1
	p.state["affinity"]["lin"] = 50
	var lin_p_before := int(p.state["affinity"]["lin"])
	var opt := p.apply_choice("park_a03", 0)
	check(not opt.is_empty(), "林的车票选择可用")
	check(int(p.state["affinity"]["lin"]) > lin_p_before, "与林接触的选择事件 → 林好感增加")
	# 逐条解锁：多次接触解锁后续记录
	var m := GameState.new()
	m.state["affinity"]["lin"] = 100
	for i in range(3):
		m.state["met"]["lin"] = true
		m.state["contacts"]["lin"] = i
		check(m.unlocked_notes("lin").filter(func(n): return bool(n.get("unlocked", false))).size() == i, "接触 %d 次解锁 %d 条记录" % [i, i])
	m.state["contacts"]["lin"] = 4
	eq(m.unlocked_notes("lin").filter(func(n): return bool(n.get("unlocked", false))).size(), 4, "接触满 4 次解锁全部记录")
	# 未遇见但好感存在时，仍然只显示问号记录
	var u := GameState.new()
	u.state["affinity"]["alan"] = 60
	check(not u.is_met("alan"), "只设置好感不算遇见")
	check(u.unlocked_notes("alan").filter(func(n): return bool(n.get("unlocked", false))).is_empty(), "只设置好感不解锁玩家记录")

# ------------------------------------------------------------ 商店占时段
func _test_shop_time() -> void:
	print("[12] 商店在地图地点并占用时段")
	var s := GameState.new()
	s.state["cash"] = 5000
	s.state["period"] = 0
	check(bool(s.get_venue_access("store").get("ok", false)), "开局通勤半径内可达杂货商店")
	check(s.can_buy("bus_card").get("ok", false), "可购买公交月卡")
	var res := s.purchase_with_time("bus_card")
	check(res.get("ok", false), "带时段消耗的购买成功")
	eq(int(s.state["period"]), 1, "购买占用 1 个时段（上午→下午）")
	check(s.is_upgrade_active("bus_card"), "购买后公交月卡生效")
	eq(int(s.state["cash"]), 5000 - 30, "购买仍按原价扣款")
	check(s.state["daily"]["effects"].any(func(x): return str(x).contains("占用 1 个时段")), "日结记录商店占用时段")
	# 最后一个时段购买后进入日结时段
	var s_last := GameState.new()
	s_last.state["cash"] = 5000
	s_last.state["period"] = 2
	var last_buy := s_last.purchase_with_time("shoes")
	check(last_buy.get("ok", false), "晚上仍可购买")
	eq(int(s_last.state["period"]), 3, "晚上购买后时段用完")
	var late := s_last.purchase_with_time("notepad")
	check(not late.get("ok", false), "三个时段用完后不能购物")
	eq(int(s_last.state["period"]), 3, "失败购买不改变已用完的时段")
	# 纯 buy_upgrade 不改时段（其余单元逻辑与测试兼容）
	var s2 := GameState.new()
	s2.state["cash"] = 5000
	s2.state["period"] = 0
	check(s2.buy_upgrade("shoes").get("ok", false), "普通 buy_upgrade 仍可用")
	eq(int(s2.state["period"]), 0, "普通 buy_upgrade 不自行推进时段")
	# 商店是地图地点：没有场景卡，但有营业时段
	check(ContentDB.cards_for_venue("store").is_empty(), "杂货商店不靠场景卡触发")
	check(s.get_available_cards("store").is_empty(), "杂货商店没有可触发场景")
	s.state["period"] = 2
	check(bool(s.get_venue_access("store").get("ok", false)), "晚上仍可进杂货商店")
	s.state["cash"] = 10
	var poor := s.purchase_with_time("bus_card")
	check(not poor.get("ok", false), "现金不足时购买失败")
	eq(int(s.state["period"]), 2, "购买失败不消耗时段")

# ------------------------------------------------------------ 完整两月 smoke
func _play_smoke_month(s: GameState, venue: String, difficulty: String) -> Dictionary:
	var guard := 0
	var orders := 0
	var endings_seen := []
	while int(s.state["day"]) <= 30 and int(s.state["month"]) <= 2 and guard < 200:
		guard += 1
		# 三个时段
		for p in range(3):
			if int(s.state["period"]) > 2:
				break
			var cards := s.get_available_cards(venue)
			if cards.is_empty():
				break
			var card: Dictionary = cards[0]
			var res := s.begin_card(str(card["id"]))
			if not res.get("ok", false):
				# 如果没有体力或其他原因，跳过
				break
			var c: Dictionary = res["card"]
			for b in c.get("beats", []):
				if str(b.get("type", "")) == "say":
					var jr := s.judge_choice_answer(str(b["target_en"]), str(b["target_en"])) if str(s.state["difficulty"]) == "choice" else s.judge_answer(str(b["target_en"]), str(b["target_en"]))
					s.award_beat(str(card["id"]), str(jr["tier"]))
			s.complete_card(str(card["id"]))
			orders += 1
			s.state["period"] = int(s.state["period"]) + 1
		if int(s.state["period"]) <= 2:
			s.state["period"] = 3
		var adv := s.end_day_advance()
		if str(adv.get("mode", "")) == "rent":
			var rr := s.attempt_rent()
			if rr.get("paid", false):
				return {"paid": true, "ending": rr["ending"], "orders": orders, "report": rr["report"]}
			if rr.get("can_grace", false):
				s.enter_arrears(int(rr.get("buffer", 0)))
				# 缓冲期：继续打工直到筹够或破产
				var g2 := 0
				while bool(s.state["in_arrears"]) and g2 < 20:
					g2 += 1
					for p in range(3):
						if int(s.state["period"]) > 2:
							break
						var cards2 := s.get_available_cards(venue)
						if cards2.is_empty():
							break
						var card2: Dictionary = cards2[0]
						var res2 := s.begin_card(str(card2["id"]))
						if not res2.get("ok", false):
							break
						var c2: Dictionary = res2["card"]
						for b in c2.get("beats", []):
							if str(b.get("type", "")) == "say":
								var jr2 := s.judge_choice_answer(str(b["target_en"]), str(b["target_en"])) if str(s.state["difficulty"]) == "choice" else s.judge_answer(str(b["target_en"]), str(b["target_en"]))
								s.award_beat(str(card2["id"]), str(jr2["tier"]))
						s.complete_card(str(card2["id"]))
						orders += 1
						s.state["period"] = int(s.state["period"]) + 1
					if int(s.state["period"]) <= 2:
						s.state["period"] = 3
					var adv2 := s.end_day_advance()
					if str(adv2.get("mode", "")) == "rent":
						var rr2 := s.attempt_rent()
						if rr2.get("paid", false):
							return {"paid": true, "ending": rr2["ending"], "orders": orders, "report": rr2["report"]}
						if rr2.get("can_grace", false):
							s.enter_arrears(int(rr2.get("buffer", 0)))
							continue
					if str(adv2.get("mode", "")) == "bankrupt":
						return {"paid": false, "ending": adv2["ending"], "orders": orders}
				return {"paid": false, "ending": ContentDB.ending("bankrupt"), "orders": orders}
			if rr.get("bankrupt", false):
				return {"paid": false, "ending": rr["ending"], "orders": orders}
		if str(adv.get("mode", "")) == "bankrupt":
			return {"paid": false, "ending": adv["ending"], "orders": orders}
	return {"paid": false, "ending": {}, "orders": orders, "error": "guard timeout"}

func _test_smoke_two_months() -> void:
	print("[13] 两月完整流程 smoke test")
	var s := GameState.new()
	s.state["difficulty"] = "read"
	# 第 1 天买公交月卡（¥30），去便利店打工（3 个时段都能排班）
	check(s.buy_upgrade("bus_card").get("ok", false), "smoke: 开局买公交月卡")
	eq(int(s.state["cash"]), 90, "smoke: 买月卡后现金 90")
	var month1 := _play_smoke_month(s, "convenience", "read")
	check(month1.get("paid", false), "smoke: 第 1 个月交上房租")
	check(not month1.get("ending", {}).is_empty(), "smoke: 第 1 个月有结局")
	eq(int(s.state["month"]), 1, "smoke: 交租后仍显示第 1 个月结局")
	check(not s.state["in_arrears"], "smoke: 第 1 个月未欠租")
	var cash1 := int(s.state["cash"])
	check(cash1 > 0, "smoke: 第 1 个月结余为正（%d）" % cash1)
	check(int(month1["orders"]) >= 60, "smoke: 第 1 个月至少 60 单（实际 %d）" % int(month1["orders"]))
	# 再来一个月
	var nm := s.start_next_month()
	eq(int(s.state["month"]), 2, "smoke: 进入第 2 个月")
	eq(int(s.state["rent_due"]), 1800, "smoke: 第 2 个月房租 1800")
	eq(int(s.state["day"]), 1, "smoke: 第 2 个月从第 1 天开始")
	eq(int(s.state["energy"]), s.get_energy_max(), "smoke: 新月份体力回满")
	var month2 := _play_smoke_month(s, "convenience", "read")
	check(month2.get("paid", false), "smoke: 第 2 个月交上房租 1800")
	check(not month2.get("ending", {}).is_empty(), "smoke: 第 2 个月有结局")
	eq(str(month2["ending"].get("id", "")), "second_ordinary", "smoke: 第 2 个月普通结局")
	check(int(s.state["month"]) == 2 and str(s.state["ending_id"]) == "second_ordinary", "smoke: 状态记录第二月结局")
	check(int(s.state["cash"]) > 0, "smoke: 第二月结余为正（%d）" % int(s.state["cash"]))
	print("  smoke: 第 1 月单数=%d 结局=%s；第 2 月单数=%d 结局=%s；最终现金=¥%d" % [int(month1["orders"]), str(month1["ending"].get("title", "")), int(month2["orders"]), str(month2["ending"].get("title", "")), int(s.state["cash"])])
	# 只选档：同样买公交月卡跑便利店，两个月勉强活
	var sc := GameState.new()
	sc.state["difficulty"] = "choice"
	check(sc.buy_upgrade("bus_card").get("ok", false), "smoke-choice: 买公交月卡")
	var cm1 := _play_smoke_month(sc, "convenience", "choice")
	check(cm1.get("paid", false), "smoke-choice: 只选档第 1 个月交上房租")
	check(int(sc.state["skill"].get("convenience", 0)) == 0, "smoke-choice: 只选档不累计熟练度")
	var cnm := sc.start_next_month()
	eq(int(sc.state["rent_due"]), 1800, "smoke-choice: 第 2 个月房租 1800")
	var cm2 := _play_smoke_month(sc, "convenience", "choice")
	check(cm2.get("paid", false), "smoke-choice: 只选档第 2 个月也交上房租（勉强活）")
	eq(str(cm2["ending"].get("id", "")), "second_small_room", "smoke-choice: 第 2 个月低现金触发“搬到了没窗的房间”")
	print("  smoke-choice: 第 1 月结局=%s；第 2 月结局=%s；最终现金=¥%d" % [str(cm1["ending"].get("title", "")), str(cm2["ending"].get("title", "")), int(sc.state["cash"])])
