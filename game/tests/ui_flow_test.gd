extends SceneTree
## UI 流程测试：直接实例化 main.tscn，按真实按钮回调路径走通 新游戏→难度→地图→场景→判定→结算→日结→地图商店→存档→主线选择→交租→结局→第二个月。

var main
var passed := 0
var failed := 0

func check(cond: bool, msg: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
		print("  FAIL: ", msg)

func _init() -> void:
	call_deferred("_run")

func _beat_loop(max_steps: int = 30) -> void:
	var safety := 0
	while main.current_screen == "scene" and safety < max_steps:
		safety += 1
		var sc: Dictionary = main.scene
		if sc.is_empty():
			break
		var beats: Array = sc["beats"]
		var idx := int(sc["idx"])
		if idx >= beats.size():
			# 进入选择分支
			main._on_story_choice(0)
			await process_frame
			main._finish_scene_card()
			await process_frame
			break
		var beat: Dictionary = beats[idx]
		if str(beat.get("type", "")) == "say" and not bool(sc["beat_locked"]):
			main._on_say_submit(str(beat["target_en"]))
		else:
			main._scene_advance()
		await process_frame

func _collect_buttons(node: Node, out: Array) -> void:
	for child in node.get_children():
		if child is Button:
			out.append(child)
		_collect_buttons(child, out)

func _buttons_with(node: Node, text_part: String) -> Array:
	var all: Array = []
	_collect_buttons(node, all)
	var filtered: Array = []
	for b in all:
		if str(b.text).contains(text_part) and not b.disabled:
			filtered.append(b)
	return filtered

func _find_by_name(node: Node, target_name: String) -> Node:
	if str(node.name) == target_name:
		return node
	for child in node.get_children():
		var res := _find_by_name(child, target_name)
		if res != null:
			return res
	return null

func _press(node: Node, text_part: String, index: int = 0) -> bool:
	var btns := _buttons_with(node, text_part)
	if btns.size() <= index:
		print("  [press] 找不到按钮：", text_part, " index=", index, " candidates=", _buttons_with(node, "").map(func(b): return b.text))
		return false
	btns[index].pressed.emit()
	return true

func _run() -> void:
	print("=== UI 流程测试 ===")
	for slot in [1, 2, 3]:
		SaveSystem.delete_slot(slot)
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	check(main.current_screen == "title", "初始显示标题画面")
	# 新游戏 → 选槽 → 难度（通过真实按钮 pressed 信号）
	check(_press(main.screen_root, Loc.t("new_game")), "点击标题“开始新游戏”按钮")
	await process_frame
	check(main.current_screen == "slots", "打开新游戏存档槽")
	check(_press(main.screen_root, "在这里开始"), "点击槽位“在这里开始”")
	await process_frame
	check(main.current_screen == "difficulty", "选槽后进入难度选择")
	check(_press(main.screen_root, Loc.t("difficulty_read")), "点击“朗读预设句”的难度按钮")
	await process_frame
	check(main.current_screen == "map", "选难度后进入地图选地点")
	check(main.state.state["difficulty"] == "read", "难度写入状态")
	# 进入咖啡店，开始首单
	main.show_venue("cafe")
	await process_frame
	check(main.current_screen == "venue", "进入咖啡店场景列表")
	main._start_card("cafe_m01")
	await process_frame
	check(main.current_screen == "scene" and not main.scene.is_empty(), "开始首单进入场景")
	var energy_before := int(main.state.state["energy"])
	check(energy_before == 78, "开始首单扣 22 体力")
	var cash_before := int(main.state.state["cash"])
	await _beat_loop()
	check(main.current_screen == "single_result", "走完首单进入单末结算")
	check(int(main.state.state["cash"]) == cash_before + 24, "首单朗读清晰 6 句赚 ¥24")
	check(bool(main.state.state["flags"].get("cafe_intro_done", false)), "首单完成写入 flag")
	check(int(main.state.state["skill"]["cafe"]) == 12, "首单 6 句清晰熟练度受每日上限约束 = 12")
	# 单末结算 → 下一时段大厅
	main._leave_single_result()
	await process_frame
	check(main.current_screen == "hub", "单末结算后回到大厅")
	check(int(main.state.state["period"]) == 1, "时段推进到下午")
	# 商店是地图上的一个地点，且购买占用一个时段（通过真实按钮）
	main.show_hub()
	await process_frame
	check(_buttons_with(main.screen_root, Loc.t("shop")).is_empty(), "大厅不再有独立“商店”入口")
	check(_press(main.screen_root, Loc.t("map")), "点击大厅“地图”按钮")
	await process_frame
	check(main.current_screen == "map", "打开城市地图")
	var store_btn := _find_by_name(main.screen_root, "map_hotspot_store")
	check(store_btn != null and store_btn is Button, "地图上有杂货商店地点")
	if store_btn != null and store_btn is Button:
		store_btn.pressed.emit()
	await process_frame
	check(main.current_screen == "shop", "点击地图商店地点打开商店")
	check(int(main.state.state["period"]) == 1, "进店尚未消耗时段")
	check(_press(main.screen_root, "购买 ¥30"), "点击公交月卡购买按钮")
	await process_frame
	check(main.state.is_upgrade_active("bus_card"), "商店购买公交月卡并自动生效")
	check(int(main.state.state["cash"]) == 114, "购买公交月卡后现金 144→114")
	check(int(main.state.state["period"]) == 2, "购买占用 1 个时段（下午→晚上）")
	check(main.current_screen == "shop", "购买后仍留在商店（时段未用完）")
	check(_press(main.screen_root, Loc.t("unequip")), "点击“卸下”按钮")
	await process_frame
	check(not main.state.is_upgrade_active("bus_card"), "商店卸下公交月卡")
	check(int(main.state.state["period"]) == 2, "卸下装备不额外占用时段")
	check(_press(main.screen_root, Loc.t("equip")), "点击“装备”按钮")
	await process_frame
	check(main.state.is_upgrade_active("bus_card"), "商店重新装备公交月卡")
	# 结束今天 → 日结 → 下一天
	main.show_hub()
	await process_frame
	main._end_day_early()
	await process_frame
	check(main.current_screen == "daily", "提前结束今天进入日结")
	check(int(main.state.state["daily"]["income"]) == 24, "日结保留今日收入 ¥24")
	main._on_daily_continue()
	await process_frame
	check(main.current_screen == "hub", "日结后回到大厅")
	check(int(main.state.state["day"]) == 2, "进入第 2 天")
	check(int(main.state.state["energy"]) == 100, "新一天体力回满")
	# 存档槽 2 保存 / 读取
	main._save_to_slot(2)
	await process_frame
	check(SaveSystem.slot_exists(2), "UI 保存到槽位 2")
	main._load_game(2)
	await process_frame
	check(main.current_screen == "hub" and int(main.state.state["day"]) == 2, "读取槽位 2 回到第 2 天大厅")
	SaveSystem.delete_slot(2)
	# 设置面板
	main.show_settings("hub")
	await process_frame
	check(main.current_screen == "settings", "打开设置面板")
	check(_press(main.screen_root, "English"), "点击语言 English")
	await process_frame
	check(Loc.lang == "en", "语言切换为 English")
	check(_press(main.screen_root, "简体中文"), "点击语言 简体中文")
	await process_frame
	check(Loc.lang == "zh", "语言切回简体中文")
	var mute_before := bool(main.state.state["settings"]["mute"])
	check(_press(main.screen_root, Loc.t("setting_mute")), "点击静音开关")
	await process_frame
	check(bool(main.state.state["settings"]["mute"]) != mute_before, "静音开关生效")
	check(_press(main.screen_root, Loc.t("setting_mute")), "再次点击静音开关")
	await process_frame
	check(bool(main.state.state["settings"]["mute"]) == mute_before, "静音开关恢复")
	var vib_before := bool(main.state.state["settings"]["vibration"])
	check(_press(main.screen_root, Loc.t("setting_vibration")), "点击震动开关")
	await process_frame
	check(bool(main.state.state["settings"]["vibration"]) != vib_before, "震动开关生效")
	check(_press(main.screen_root, Loc.t("setting_vibration")), "再次点击震动开关")
	await process_frame
	check(bool(main.state.state["settings"]["vibration"]) == vib_before, "震动开关恢复")
	var vol_before := int(main.state.state["settings"]["volume"])
	main.state.set_setting("volume", 35)
	main._apply_settings_everywhere()
	main.show_settings("hub")
	await process_frame
	check(int(main.state.state["settings"]["volume"]) == 35, "设置音量写入状态")
	main.state.set_setting("volume", vol_before)
	main._apply_settings_everywhere()
	main.show_hub()
	await process_frame
	# 主线选择卡：林的车票
	main.state.state["day"] = 14
	main.state.state["abs_day"] = 14
	main.state.state["period"] = 1
	main.state.state["affinity"]["lin"] = 45
	main.show_venue("park")
	await process_frame
	check(main.current_screen == "venue", "进入公园场景列表")
	var has_ticket := false
	for c in main.state.get_available_cards("park"):
		if c["id"] == "park_a03":
			has_ticket = true
	check(has_ticket, "周末下午林的车票可触发")
	main._start_card("park_a03")
	await process_frame
	await _beat_loop()
	check(bool(main.state.state["flags"].get("lin_stayed", false)), "剧情选择“别走”写入 lin_stayed")
	check(main.current_screen == "single_result", "林的车票结算")
	main._leave_single_result()
	await process_frame
	check(main.current_screen == "hub", "剧情卡结算后回大厅")
	check(int(main.state.state["daily"]["story_count"]) == 1, "剧情卡计入今日剧情数")
	# 交房租 → 结局 → 再来一个月
	main.state.state["month"] = 1
	main.state.state["day"] = 30
	main.state.state["period"] = 3
	main.state.state["cash"] = 2000
	main.state.state["rent_due"] = 1500
	main.state.state["in_arrears"] = false
	main.show_rent()
	await process_frame
	check(main.current_screen == "rent", "打开交房租界面")
	main._on_pay_rent()
	await process_frame
	check(main.current_screen == "ending", "交租成功进入结局")
	check(main.state.state["ending_id"] == "lin_stayed", "结局判定：她留下了")
	check(int(main.state.state["cash"]) == 470, "交租后现金 470（2000-1500-公交月费30）")
	main._on_next_month()
	await process_frame
	check(main.current_screen == "hub", "再来一个月回到大厅")
	check(int(main.state.state["month"]) == 2, "进入第 2 个月")
	check(int(main.state.state["rent_due"]) == 1800, "第 2 个月房租 1800")
	check(int(main.state.state["day"]) == 1, "第 2 个月第 1 天")
	# 欠租缓冲 UI
	main.state.state["month"] = 1
	main.state.state["day"] = 30
	main.state.state["period"] = 3
	main.state.state["cash"] = 1000
	main.state.state["rent_due"] = 1500
	main.state.state["affinity"]["zhou"] = 30
	main.state.state["in_arrears"] = false
	main.show_rent()
	await process_frame
	main._on_pay_rent()
	await process_frame
	check(main.current_screen == "hub", "欠租缓冲进入大厅")
	check(bool(main.state.state["in_arrears"]), "进入欠租状态")
	check(int(main.state.state["day"]) == 31 and int(main.state.state["arrears_left"]) == 3, "欠租第 31 天、缓冲 3 天")
	# 第二个月份额追加 UI 路径
	main.state = GameState.new()
	main.state.state["cash"] = 3000
	main.state.state["day"] = 15
	main.state.state["affinity"]["fang"] = 55
	main.state.state["skill"]["cafe"] = 35
	main.has_active_game = true
	main.current_slot = 1
	check(main.state.buy_upgrade("cafe_share").get("ok", false), "准备份额状态")
	main.state.state["day"] = 30
	main.state.state["period"] = 3
	check(main.state.attempt_rent().get("paid", false), "交第 1 月租")
	main.state.state["month"] = 1
	var nm: Dictionary = main.state.start_next_month()
	check(bool(nm["share_addon"]), "第二个月要求份额追加")
	main.show_share_addon(nm)
	await process_frame
	check(main.current_screen == "share_addon", "显示份额追加界面")
	main._on_share_choice(true)
	await process_frame
	check(main.current_screen == "hub", "处理份额追加后回大厅")
	check(bool(main.state.state["flags"].get("share_extra_paid", false)), "份额追加成功标记")
	# 结局后存档：读取应回到结局界面，而不是让玩家重复交租
	main.state = GameState.new()
	main.state.state["day"] = 30
	main.state.state["period"] = 3
	main.state.state["cash"] = 2000
	main.state.state["rent_due"] = 1500
	main.state.state["flags"]["lin_stayed"] = true
	main.has_active_game = true
	main.current_slot = 1
	main.show_rent()
	await process_frame
	main._on_pay_rent()
	await process_frame
	check(main.current_screen == "ending" and main.state.state["ending_id"] == "lin_stayed", "准备结局存档")
	SaveSystem.save_slot(3, main.state.to_save())
	main._load_game(3)
	await process_frame
	check(main.current_screen == "ending", "读取结局存档回到结局界面")
	check(main.state.state["ending_id"] == "lin_stayed", "读取结局存档保留结局 id")
	check(int(main.state.state["cash"]) == 500, "读取结局存档不会重复扣房租")
	for slot in [1, 2, 3]:
		SaveSystem.delete_slot(slot)
	print("=== UI 流程结果：%d 通过，%d 失败 ===" % [passed, failed])
	if main != null:
		# The day-end sound schedules its last tone at +220 ms.
		await create_timer(0.5).timeout
		main.queue_free()
		await process_frame
	# Give the audio mixer time to release queued click playbacks after teardown.
	await create_timer(0.25).timeout
	quit(1 if failed > 0 else 0)
