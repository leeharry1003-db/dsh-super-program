extends SceneTree
## v0.3 UI 流程测试：视觉小说舞台 / 右键菜单 / 回想 / 隐藏文本框 / 城市全图与地图商店 / 玩家视角人物档案 / 设置 / 语音回退与注入。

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

func _collect(node: Node, out: Array) -> void:
	for child in node.get_children():
		out.append(child)
		_collect(child, out)

func _labels(node: Node) -> Array:
	var all: Array = []
	_collect(node, all)
	var out := []
	for n in all:
		if n is Label:
			out.append(str(n.text))
	return out

func _buttons(node: Node) -> Array:
	var all: Array = []
	_collect(node, all)
	var out := []
	for n in all:
		if n is Button:
			out.append(n)
	return out

func _buttons_with(node: Node, text_part: String, include_disabled: bool = false) -> Array:
	var out := []
	for b in _buttons(node):
		if str(b.text).contains(text_part) and (include_disabled or not b.disabled):
			out.append(b)
	return out

func _press(node: Node, text_part: String, index: int = 0) -> bool:
	var btns := _buttons_with(node, text_part)
	if btns.size() <= index:
		print("  [press] 找不到按钮：", text_part, " index=", index, " 现有=", _buttons(node).map(func(b): return b.text))
		return false
	btns[index].pressed.emit()
	return true

func _find_by_name(node: Node, target_name: String) -> Node:
	if str(node.name) == target_name:
		return node
	for child in node.get_children():
		var res := _find_by_name(child, target_name)
		if res != null:
			return res
	return null

func _line_edit(node: Node) -> LineEdit:
	var all: Array = []
	_collect(node, all)
	for n in all:
		if n is LineEdit:
			return n
	return null

func _sliders(node: Node) -> Array:
	var all: Array = []
	_collect(node, all)
	var out := []
	for n in all:
		if n is HSlider:
			out.append(n)
	return out


func _goto_say_unactivated() -> bool:
	var guard := 0
	while main.current_screen == "scene" and guard < 30:
		guard += 1
		var beat: Dictionary = main._current_beat()
		if beat.is_empty():
			return false
		if str(beat.get("type", "")) == "say" and not bool(main.scene["beat_locked"]):
			return true
		main._scene_advance()
		await process_frame
	return false

func _ensure_say_input() -> bool:
	var guard := 0
	while main.current_screen == "scene" and guard < 30:
		guard += 1
		var beat: Dictionary = main._current_beat()
		if beat.is_empty():
			main._scene_advance()
			await process_frame
			continue
		if str(beat.get("type", "")) == "say" and not bool(main.scene["beat_locked"]):
			if not bool(main.scene["input_active"]):
				main._activate_input_mode()
				await process_frame
			return true
		main._scene_advance()
		await process_frame
	return false

func _run() -> void:
	print("=== v0.2 UI 流程测试 ===")
	for slot in [1, 2, 3]:
		SaveSystem.delete_slot(slot)
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	main.state.set_setting("language", "zh")
	main.state.set_setting("text_speed", 45)
	main.state.set_setting("volume", 80)
	main.state.set_setting("mute", false)
	main.state.set_setting("vibration", true)
	main._apply_settings_everywhere()
	main.show_title()
	await process_frame
	# ---------------------------------------------------- 标题
	check(main.current_screen == "title", "初始标题画面")
	var title_texts := "\n".join(_labels(main.screen_root))
	check(title_texts.contains(Loc.t("game_title")), "标题显示游戏名")
	for banned in ["怎么玩", "离线", "Godot 4.3", "12 个地点", "100 段对话包", "How to Play", "Offline"]:
		check(not title_texts.contains(banned), "标题不再出现卖点/说明：%s" % banned)
	var title_btns := _buttons(main.screen_root)
	check(title_btns.size() == 4, "标题只有 4 个入口（实际 %d）" % title_btns.size())
	check(_press(main.screen_root, Loc.t("new_game")), "标题“开始”按钮")
	await process_frame
	check(main.current_screen == "slots", "进入存档槽选择")
	check(_press(main.screen_root, "在这里开始"), "空槽“在这里开始”")
	await process_frame
	check(main.current_screen == "difficulty", "进入难度选择")
	check(_press(main.screen_root, Loc.t("difficulty_read")), "选择朗读难度")
	await process_frame
	check(main.current_screen == "map", "进入地图")
	check(main.state.state["difficulty"] == "read", "难度写入 read")
	# ---------------------------------------------------- 地图（点位 + 半径圈 + 12 地点热区）
	check(main.map_view_ref is StageMapView, "地图使用自绘 StageMapView（非卡片网格）")
	var hotspot_count := 0
	var hotspots := {}
	for loc in ContentDB.locations():
		var btn := _find_by_name(main.screen_root, "map_hotspot_" + str(loc["id"]))
		if btn != null and btn is Button:
			hotspot_count += 1
			hotspots[str(loc["id"])] = btn
	check(hotspot_count == 13, "地图 13 个地点热区（含杂货商店，实际 %d）" % hotspot_count)
	check(hotspots.has("store"), "地图有杂货商店热区")
	var map_rect: Rect2 = main.map_view_ref.get_global_rect()
	check(map_rect.position.x >= 0 and map_rect.position.y >= 0 and map_rect.end.x <= 1102 and map_rect.end.y <= 762, "地图画布在 1100×760 内")
	# 杂货商店：悬浮显示相关信息，点击进入商店并保留返回地图
	if hotspots.has("store"):
		main._on_map_hotspot_hover("store", main.map_view_ref)
		await process_frame
		check(main.map_view_ref.hovered_id == "store", "悬浮商店建筑高亮")
		var hover_texts := "\n".join(_labels(main.screen_root))
		check(hover_texts.contains("占用 1 个时段"), "悬浮商店显示占用时段信息")
		hotspots["store"].pressed.emit()
		await process_frame
		check(main.current_screen == "shop", "点击地图商店进入商店界面")
		check(_find_by_name(main.screen_root,"shelf_cafe_share") == null, "首日货架不提前展示咖啡店份额")
		var bike := _find_by_name(main.screen_root,"shelf_bike")
		check(bike is Button, "货架上可以选中二手自行车")
		if bike is Button:
			var cash_before := int(main.state.state["cash"])
			bike.pressed.emit()
			await process_frame
			check(main.shop_selected == "bike" and int(main.state.state["cash"]) == cash_before, "查看货品详情不等于购买")
		check(_press(main.screen_root, Loc.t("back")), "商店返回地图")
		await process_frame
		check(main.current_screen == "map", "商店返回后回到城市地图")
		main.show_map()
		await process_frame
		for lid in hotspots.keys():
			hotspots[lid] = _find_by_name(main.screen_root, "map_hotspot_" + str(lid))
	# 未解锁地点：点击只给原因，不进入
	if hotspots.has("hospital"):
		hotspots["hospital"].pressed.emit()
		await process_frame
		check(main.current_screen == "map", "超出半径的医院点击后停留在地图")
		var map_texts := "\n".join(_labels(main.screen_root))
		check(map_texts.contains("太远") or map_texts.contains("通勤半径") or map_texts.contains("健康证"), "点击锁定地点给出原因")
	# 进入咖啡店
	if hotspots.has("cafe"):
		hotspots["cafe"].pressed.emit()
		await process_frame
	check(main.current_screen == "venue", "点击咖啡店点位进入地点")
	check(_press(main.screen_root, Loc.t("start_card")), "点击“开始场景”")
	await process_frame
	check(main.current_screen == "scene", "进入视觉小说舞台")
	# ---------------------------------------------------- 场景舞台
	var panel: PanelContainer = main.dialogue_panel
	check(panel != null, "对话框存在")
	if panel != null:
		check(panel.position.x >= 0 and panel.position.y >= 400 and panel.position.x + panel.size.x <= 1100.5, "对话框贴近画面下部且横向在屏内")
		check(absf(panel.position.y - main.DIALOG_TOP) < 0.5, "对话框使用唯一规格 DIALOG_TOP")
		check(panel.position.y + panel.size.y <= 760.5, "对话框不超出 760 高")
	var scene_texts := "\n".join(_labels(main.screen_root))
	check(not scene_texts.contains("今日插曲"), "场景不再显示“今日插曲”标签")
	check(not scene_texts.contains("/ 6 拍") and not scene_texts.contains("拍"), "场景不再一直显示“第 x / y 拍”")
	check(not scene_texts.contains("离线") and not scene_texts.contains("Godot"), "场景无说明标签")
	check(main.scene.has("history") and main.scene["history"].size() >= 1, "场景记录回想历史")
	var reached_say: bool = await _goto_say_unactivated()
	check(reached_say, "推进到台词判定拍")
	check(main.scene.has("history") and main.scene["history"].size() >= 1, "推进后仍保留回想历史")
	check(not bool(main.scene["input_active"]), "先显示对方台词，不直接进入输入")
	check(not scene_texts.contains(Loc.t("your_line")), "听对方说话时不抢先展示玩家回答")
	check(_line_edit(main.screen_root) == null, "未点击/按键前不显示输入框")
	check(main.voice.is_available() == false, "headless 下语音不可用（走键盘回退）")
	# 语音可用时：第一次按下空格就进入输入并直接开始录音，避免这次按住的句首被吞掉
	main.voice._model_loaded = true
	main.voice._mic_ready = true
	var space_down := InputEventKey.new()
	space_down.keycode = KEY_SPACE
	space_down.pressed = true
	main._input(space_down)
	check(bool(main.scene["input_active"]), "语音可用时首次按下空格进入输入状态")
	check(main.voice.is_recording(), "首次按下空格即开始录音（无需按两次）")
	check(not bool(main.scene["use_keyboard"]), "语音可用时不回退键盘输入")
	var space_up := InputEventKey.new()
	space_up.keycode = KEY_SPACE
	space_up.pressed = false
	main._input(space_up)
	check(not main.voice.is_recording(), "松开空格结束录音")
	check(not bool(main.scene["beat_locked"]), "轻点空格不提交识别、不锁本拍")
	main.voice._model_loaded = false
	main.voice._mic_ready = false
	main.scene["input_active"] = false
	main.scene["use_keyboard"] = true
	main.scene["voice_error"] = ""
	main.show_scene(false)
	await process_frame
	check(main.voice.is_available() == false, "恢复 headless 语音不可用状态")
	# 点击/按键进入输入
	main._on_stage_click()
	await process_frame
	check(bool(main.scene["input_active"]), "点击舞台进入“你的台词”输入状态")
	check(bool(main.scene["use_keyboard"]), "语音不可用时回退键盘输入")
	var speaking := "\n".join(_labels(main.screen_root))
	check(speaking.contains(Loc.t("your_line")) and not speaking.contains(str(main._current_beat()["npc_zh"])), "应答时原位换成玩家台词")
	var le := _line_edit(main.screen_root)
	check(le != null, "显示文本输入框")
	var beat: Dictionary = main._current_beat()
	if le != null:
		le.text = str(beat["target_en"])
	check(_press(main.screen_root, Loc.t("submit")), "提交判定按钮")
	await process_frame
	check(bool(main.scene["beat_locked"]), "判定后锁定本拍")
	var result: Dictionary = main.scene["current_result"]
	check(str(result.get("tier", "")) == "clear", "朗读目标句判定清晰")
	check(int(result.get("pay", 0)) > 0, "判定清晰获得报酬")
	check(main.corner_stat != null and main.corner_stat.visible, "金额/体力在角落小字随变化出现")
	check(main.corner_stat != null and main.corner_stat.text.contains("¥"), "角落小字含金额")
	# 右键菜单
	main._open_scene_menu()
	await process_frame
	check(main.menu_layer != null, "右键菜单打开")
	if main.menu_layer != null:
		var menu_btns := _buttons(main.menu_layer)
		check(menu_btns.size() <= 6 and menu_btns.size() == 5, "右键菜单 5 项（≤6）")
		var menu_text := "|".join(menu_btns.map(func(b): return b.text))
		for want in [Loc.t("lookback"), Loc.t("save_load_menu"), Loc.t("load_menu"), Loc.t("hide_textbox"), Loc.t("back_to_title_menu")]:
			check(menu_text.contains(want), "右键菜单含：%s" % want)
		check(not menu_text.contains(Loc.t("settings")), "右键菜单不放设置")
		# 隐藏文本框
		_press(main.menu_layer, Loc.t("hide_textbox"))
		await process_frame
		check(bool(main.scene["text_hidden"]), "隐藏文本框生效")
		check(main.dialogue_panel == null, "隐藏后不绘制对话框")
		main._on_stage_click()
		await process_frame
		check(not bool(main.scene["text_hidden"]) and main.dialogue_panel != null, "点击恢复文本框")
	# 回想
	main._open_scene_menu()
	await process_frame
	_press(main.menu_layer, Loc.t("lookback"))
	await process_frame
	check(main.overlay != null and main.overlay_kind == "lookback", "打开回想面板")
	var lookback_texts := "\n".join(_labels(main.overlay)) if main.overlay != null else ""
	check(lookback_texts.contains(str(beat["npc_en"])), "回想包含上一句台词")
	main._close_overlay()
	await process_frame
	check(main.overlay == null, "关闭回想面板")
	# 右键存档 / 读档返回场景
	main._open_scene_menu()
	await process_frame
	_press(main.menu_layer, Loc.t("save_load_menu"))
	await process_frame
	check(main.current_screen == "slots" and main.slots_mode == "manage" and main.slots_return == "scene", "右键存档打开存档槽并记住返回场景")
	check(_press(main.screen_root, Loc.t("overwrite_save")), "保存到当前槽")
	await process_frame
	check(main.current_screen == "scene", "保存后回到场景")
	check(SaveSystem.slot_exists(1), "存档写入槽位 1")
	main._open_scene_menu()
	await process_frame
	_press(main.menu_layer, Loc.t("load_menu"))
	await process_frame
	check(main.current_screen == "slots" and main.slots_mode == "load", "右键读档打开读档槽")
	check(_press(main.screen_root, Loc.t("back")), "返回场景（不读取）")
	await process_frame
	check(main.current_screen == "scene", "读档槽返回后仍停留在场景")
	# 推进到下一句：语音结果注入（清晰 / 没听清 / 重录免费）
	var found_say: bool = await _ensure_say_input()
	check(found_say, "推进到下一句判定拍")
	if found_say:
		var say_beat: Dictionary = main._current_beat()
		var target := str(say_beat["target_en"])
		var cands: Array = main._voice_candidates(say_beat)
		var words := []
		var tokens := Judge.tokenize(target)
		for i in range(tokens.size()):
			words.append({"word": tokens[i], "start": i * 0.32, "end": i * 0.32 + 0.22, "conf": 0.1})
		var ev := VoiceJudge.evaluate(target, cands, target, target, words, 2.4, main.state.get_modifiers())
		ev["source"] = "voice"
		main._apply_voice_result(ev)
		await process_frame
		check(bool(main.scene["beat_locked"]), "语音判定结果锁定本拍")
		var vres: Dictionary = main.scene["current_result"]
		check(str(vres.get("outcome", "")) == "judged" and str(vres.get("tier", "")) == "clear", "语音目标句判定清晰")
		var pay_before := int(main.scene["pay_total"])
		check(pay_before > 0, "语音判定计入本单收入")
		# 下一句：没听清（闸门失败）
		main._scene_advance()
		await process_frame
		found_say = await _ensure_say_input()
		if found_say:
			var beat2: Dictionary = main._current_beat()
			var target2 := str(beat2["target_en"])
			var cands2: Array = main._voice_candidates(beat2)
			var unclear := VoiceJudge.evaluate(target2, cands2, "purple elephants dance under the bright moon", "for would a for can get for milk", [{"word": "for", "start": 0.0, "end": 0.3}], 1.0, main.state.get_modifiers())
			unclear["source"] = "voice"
			check(str(unclear.get("outcome", "")) == "unclear", "构造没听清结果")
			main._apply_voice_result(unclear)
			await process_frame
			var ures: Dictionary = main.scene["current_result"]
			check(str(ures.get("outcome", "")) == "unclear" and str(ures.get("tier", "")) == "fail", "没听清不给钱且锁定本拍")
			check(int(ures.get("pay", 0)) == 0, "没听清 pay = 0")
			var retry_btns := _buttons_with(main.screen_root, "重录")
			check(retry_btns.size() >= 1, "没听清显示免费重录按钮")
			var used_before := int(main.scene["free_retries_used"])
			main._scene_retry()
			await process_frame
			check(not bool(main.scene["beat_locked"]), "免费重录后重新进入本拍")
			check(int(main.scene["free_retries_used"]) == used_before + 1, "首次重录消耗免费次数")
			check(int(main.scene["retry_energy"]) == 0, "首次重录不扣体力")
	# ---------------------------------------------------- 回标题（右键确认）
	main._open_scene_menu()
	await process_frame
	_press(main.menu_layer, Loc.t("back_to_title_menu"))
	await process_frame
	check(main.overlay != null and main.overlay_kind == "confirm_title", "回标题前要求确认")
	check(_press(main.overlay, Loc.t("return_title_yes")), "确认回标题")
	await process_frame
	check(main.current_screen == "title", "确认后回到标题")
	# ---------------------------------------------------- 人物面板
	main._demo_prepare("read", 6, 1, 410)
	main.state.set_setting("language", "zh")
	main.characters_selected = "lin"
	main.show_characters()
	await process_frame
	check(main.current_screen == "characters", "打开人物面板")
	var char_btn_count := 0
	for ch in ContentDB.characters():
		if _find_by_name(main.screen_root, "char_btn_" + str(ch["id"])) != null:
			char_btn_count += 1
	check(char_btn_count == 4 and ContentDB.characters().size() == 17, "17 人中仅列出已遇见的 4 人（实际 %d）" % char_btn_count)
	var lin_btn := _find_by_name(main.screen_root, "char_btn_lin")
	check(lin_btn != null and str(lin_btn.text) == "林", "已遇见人物显示姓名")
	var xiaotang_btn := _find_by_name(main.screen_root, "char_btn_xiaotang")
	check(xiaotang_btn == null, "未遇见人物不生成热区")
	var fang_btn := _find_by_name(main.screen_root, "char_btn_fang")
	if fang_btn != null:
		fang_btn.pressed.emit()
	await process_frame
	check(main.characters_selected == "fang", "人物详情切换到方姐")
	var people_texts := "\n".join(_labels(main.screen_root))
	check(people_texts.contains(Loc.t("player_record")), "人物详情显示玩家记录")
	check(not people_texts.contains("对主角的诉求") and not people_texts.contains("Plan B"), "人物详情不再展示策划设定表")
	var fang := ContentDB.character("fang")
	for planner_key in ["demand", "plan_b", "indep_goal", "unrelated_deadline", "unchanging", "stance_reason"]:
		check(not people_texts.contains(str(fang.get(planner_key, ""))), "人物详情隐藏策划字段：%s" % planner_key)
	var fang_notes: Array = fang.get("player_notes", [])
	check(people_texts.contains(str(fang_notes[0]["zh"])), "方姐已解锁第一条玩家记录")
	check(not people_texts.contains("？？？") and not people_texts.contains(str(fang_notes[2]["zh"])), "未解锁记录留白且不显示内容")
	check(people_texts.contains("42/100") or people_texts.contains("%d/100" % int(main.state.state["affinity"]["fang"])), "人物详情仍显示好感度")
	# 未遇见人物不允许经回调打开，也不透露好感值。
	main._on_character_selected("xiaotang")
	await process_frame
	check(main.characters_selected == "fang", "拒绝切换到未遇见人物小唐")
	var unknown_texts := "\n".join(_labels(main.screen_root))
	check(not unknown_texts.contains("小唐") and not unknown_texts.contains(Loc.t("char_not_met")), "未遇见人物不透露姓名或占位提示")
	check(not main.state.is_met("xiaotang"), "小唐仍未被标记为已遇见")
	var xt := ContentDB.character("xiaotang")
	var xt_notes: Array = xt.get("player_notes", [])
	for note in xt_notes:
		check(not unknown_texts.contains(str(note["zh"])), "未遇见人物不泄露玩家记录")
	check(not unknown_texts.contains("0/100") and unknown_texts == people_texts, "不展示未遇见的人物好感")
	# ---------------------------------------------------- 设置（文字速度）
	main.show_settings("title")
	await process_frame
	check(main.current_screen == "settings", "打开设置面板")
	var settings_texts := "\n".join(_labels(main.screen_root))
	check(settings_texts.contains(Loc.t("setting_text_speed")), "设置含文字速度")
	var sliders := _sliders(main.screen_root)
	check(sliders.size() >= 2, "设置含音量与文字速度滑杆")
	var speed_slider: HSlider = null
	for s in sliders:
		if int(s.min_value) == 15 and int(s.max_value) == 90:
			speed_slider = s
	check(speed_slider != null, "文字速度滑杆范围 15–90")
	if speed_slider != null:
		speed_slider.value = 70
		await process_frame
		check(int(main.state.state["settings"]["text_speed"]) == 70, "文字速度写入设置")
		check(absf(main.typing_speed - 70.0) < 0.01, "文字速度即时生效")
		speed_slider.value = 45
		await process_frame
	# ---------------------------------------------------- 大厅与转场常量
	main.state.set_setting("language", "zh")
	main._apply_settings_everywhere()
	main._demo_prepare("read", 4, 1, 388)
	main.show_hub()
	await process_frame
	check(main.current_screen == "hub", "大厅显示")
	var hub_texts := "\n".join(_labels(main.screen_root))
	check(not hub_texts.contains("生效中的升级") and not hub_texts.contains("今日升级变化"), "大厅不再堆叠升级/统计面板")
	check(_buttons_with(main.screen_root, Loc.t("shop")).is_empty(), "大厅不再有独立商店入口（商店在地图上）")
	check(_buttons_with(main.screen_root, Loc.t("map")).size() == 1, "大厅保留地图入口")
	var sample := "You must be the new hire. The morning rush is about to start."
	var wrapped: String = main._line_breaks(sample)
	check(wrapped.split("\n").size() == 2 and wrapped.replace("\n"," ") == sample, "英文按单词换行，不修改原句")
	main.state.state["met"] = {}
	main.show_characters(false)
	await process_frame
	check(main.characters_selected == "" and _find_by_name(main.screen_root,"char_btn_lin") == null, "空档案不展示上次选中的人物")
	main._demo_prepare("memorize",1,0,120)
	main._start_card("cafe_m01")
	main._demo_advance_to_say()
	main._activate_input_mode()
	await process_frame
	var prompt := "\n".join(_labels(main.screen_root))
	check(prompt.contains(str(main._current_beat()["target_zh"])) and not prompt.contains(str(main._current_beat()["target_en"])), "背诵只给中文，不提前展示英文")
	check(main.TRANSITION_NORMAL == 0.6 and main.TRANSITION_EMPHASIS == 0.8, "转场仅两档 600ms / 800ms")
	# 清理
	main.state.set_setting("language", "zh")
	main.state.set_setting("text_speed", 45)
	main.state.set_setting("volume", 80)
	main.state.set_setting("mute", false)
	main.state.set_setting("vibration", true)
	main._apply_settings_everywhere()
	for slot in [1, 2, 3]:
		SaveSystem.delete_slot(slot)
	print("=== v0.2 UI 流程结果：%d 通过，%d 失败 ===" % [passed, failed])
	if main != null:
		main.queue_free()
		await process_frame
	# Give the audio mixer time to release queued click playbacks after teardown.
	await create_timer(0.25).timeout
	quit(1 if failed > 0 else 0)
