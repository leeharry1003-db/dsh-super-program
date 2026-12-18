extends Control
## 《城市交流物语：这座城市的时薪》v0.1 主控制器。
## 全部界面由代码构建，美术由 _draw 程序化生成，无外部图片/音频素材，无网络请求。

var state: GameState
var sfx: Sfx
var bg_art: LocationArt
var screen_root: Control
var toast_box: PanelContainer
var toast_label: Label
var toast_timer: float = 0.0

var current_slot := 1
var has_active_game := false
var settings_return := "title"
var current_screen := "title"

# scene runtime
var scene: Dictionary = {}
var scene_result: Dictionary = {}

# demo/screenshot
var demo_name := ""
var screenshot_path := ""

func _ready() -> void:
	theme = UiKit.theme()
	state = GameState.new()
	var saved_settings := SaveSystem.load_settings()
	if not saved_settings.is_empty():
		state.load_settings(saved_settings)
	Loc.set_lang(str(state.state["settings"].get("language", "zh")))
	sfx = Sfx.new()
	add_child(sfx)
	sfx.apply_audio_settings(int(state.state["settings"].get("volume", 80)), bool(state.state["settings"].get("mute", false)))
	bg_art = LocationArt.new()
	add_child(bg_art)
	UiKit.full_rect(bg_art)
	# 背景压在屏幕层下面
	var screen_layer := Control.new()
	add_child(screen_layer)
	UiKit.full_rect(screen_layer)
	screen_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen_root = screen_layer
	# toast 层
	toast_box = UiKit.panel(Color("#2b2420"), Color("#d9a441"), 12, 14, true)
	toast_box.visible = false
	toast_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(toast_box)
	toast_label = UiKit.label("", 17, UiKit.WHITE, false, HORIZONTAL_ALIGNMENT_CENTER, false)
	toast_box.add_child(toast_label)
	toast_box.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	toast_box.position = Vector2(300, 690)
	toast_box.custom_minimum_size = Vector2(500, 46)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--screenshot="):
			screenshot_path = arg.substr("--screenshot=".length())
		elif arg.begins_with("--demo="):
			demo_name = arg.substr("--demo=".length())
	if demo_name != "":
		call_deferred("_run_demo", demo_name)
	else:
		show_title()

func _process(delta: float) -> void:
	if toast_timer > 0.0:
		toast_timer -= delta
		if toast_timer <= 0.0:
			toast_box.visible = false

func toast(text: String, seconds: float = 2.4) -> void:
	toast_label.text = text
	toast_box.visible = true
	toast_box.reset_size()
	toast_box.position = Vector2((1100.0 - toast_box.size.x) * 0.5, 688.0)
	toast_timer = seconds

func _clear_screen() -> void:
	for c in screen_root.get_children():
		c.queue_free()

func _new_screen() -> Control:
	_clear_screen()
	var root := Control.new()
	screen_root.add_child(root)
	UiKit.full_rect(root)
	root.theme = UiKit.theme()
	return root

func _set_bg(location_id: String, period: int = -1, dim: bool = false) -> void:
	var p := int(state.state.get("period", 0)) if period < 0 else period
	if p > 2 or p < 0:
		p = 2
	var accent := Color("#c98b5e")
	if location_id != "title":
		var loc := ContentDB.location(location_id)
		if not loc.is_empty():
			accent = Color(str(loc.get("accent", "#c98b5e")))
	bg_art.dim = dim
	bg_art.set_location(location_id, p, accent)

func _autosave() -> void:
	if has_active_game and current_slot >= 1 and current_slot <= 3:
		SaveSystem.save_slot(current_slot, state.to_save())

func _apply_settings_everywhere() -> void:
	Loc.set_lang(str(state.state["settings"].get("language", "zh")))
	sfx.apply_audio_settings(int(state.state["settings"].get("volume", 80)), bool(state.state["settings"].get("mute", false)))
	SaveSystem.save_settings(state.state["settings"].duplicate(true))

# ------------------------------------------------------------ 公共小组件
func _make_hud(compact: bool = false) -> PanelContainer:
	var p := UiKit.panel(Color("#fffaf0"), Color("#d2c0a5"), 14, 14, true)
	var h := UiKit.hbox(12)
	p.add_child(h)
	var left := UiKit.vbox(2)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var day_txt := Loc.tf("day", [int(state.state["day"])])
	var month_txt := Loc.tf("month", [int(state.state["month"])])
	var period_txt := state.period_name()
	left.add_child(UiKit.label("%s · %s · %s" % [month_txt, day_txt, period_txt], 20, UiKit.INK, true, HORIZONTAL_ALIGNMENT_LEFT, false))
	left.add_child(UiKit.label("%s ｜ %s" % [state.weekday_label(), Loc.t("difficulty_" + str(state.state["difficulty"]))], 14, UiKit.MUTED, false, HORIZONTAL_ALIGNMENT_LEFT, false))
	h.add_child(left)
	# 三时段指示
	var pips := UiKit.hbox(6)
	pips.alignment = BoxContainer.ALIGNMENT_CENTER
	for i in range(3):
		var on := i == int(state.state["period"]) and int(state.state["period"]) <= 2
		var past := i < int(state.state["period"])
		var col := UiKit.RED if on else (Color("#d9c9b2") if past or int(state.state["period"]) > 2 else Color("#efe4d2"))
		pips.add_child(UiKit.pill(state.period_name_for(i), col, UiKit.WHITE if on else UiKit.MUTED, 13))
	h.add_child(pips)
	h.add_child(_hud_stat(Loc.t("cash"), state.format_money(state.state["cash"]), UiKit.TEAL))
	h.add_child(_hud_stat(Loc.t("energy"), "%d/%d" % [int(state.state["energy"]), int(state.state["energy_max"])], UiKit.RED))
	var rent_col := UiKit.RED if int(state.state["cash"]) < int(state.state["rent_due"]) and int(state.state["day"]) >= 20 else UiKit.INK
	h.add_child(_hud_stat(Loc.t("rent_due") if not bool(state.state["in_arrears"]) else "欠租", state.format_money(state.state["rent_due"]), rent_col))
	return p

func _hud_stat(title: String, value: String, value_color: Color) -> PanelContainer:
	var p := UiKit.panel(Color("#f3e8d5"), Color("#e0d0b7"), 10, 10, false)
	var v := UiKit.vbox(0)
	var a := UiKit.label(title, 12, UiKit.MUTED, false, HORIZONTAL_ALIGNMENT_CENTER, false)
	var b := UiKit.label(value, 20, value_color, true, HORIZONTAL_ALIGNMENT_CENTER, false)
	v.add_child(a)
	v.add_child(b)
	p.add_child(v)
	p.custom_minimum_size = Vector2(84, 50)
	return p

func _bar(value: float, max_value: float, color: Color, height: int = 12) -> ProgressBar:
	var pb := ProgressBar.new()
	pb.min_value = 0
	pb.max_value = maxf(1.0, max_value)
	pb.value = clampf(value, 0.0, maxf(1.0, max_value))
	pb.show_percentage = false
	pb.custom_minimum_size = Vector2(0, height)
	pb.add_theme_stylebox_override("background", UiKit.stylebox(Color("#decbb0"), Color(0, 0, 0, 0), 6, 0, 0))
	pb.add_theme_stylebox_override("fill", UiKit.stylebox(color, Color(0, 0, 0, 0), 6, 0, 0))
	pb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return pb

func _top_back_bar(title: String, subtitle: String, back_cb: Callable, right_nodes: Array = []) -> PanelContainer:
	var p := UiKit.panel(Color("#fffaf0"), Color("#d2c0a5"), 14, 14, true)
	var h := UiKit.hbox(12)
	p.add_child(h)
	var b := UiKit.button("← " + Loc.t("back"), false, false, false, 112, 42, 17)
	b.pressed.connect(func(): sfx.click(); back_cb.call())
	h.add_child(b)
	var v := UiKit.vbox(1)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(UiKit.label(title, 25, UiKit.INK, true, HORIZONTAL_ALIGNMENT_LEFT, false))
	if subtitle != "":
		v.add_child(UiKit.label(subtitle, 14, UiKit.MUTED, false, HORIZONTAL_ALIGNMENT_LEFT, false))
	h.add_child(v)
	for n in right_nodes:
		h.add_child(n)
	return p

# ------------------------------------------------------------ 标题
func show_title() -> void:
	current_screen = "title"
	has_active_game = false
	_set_bg("title", 1)
	var root := _new_screen()
	var margin := MarginContainer.new()
	root.add_child(margin)
	UiKit.full_rect(margin)
	margin.add_theme_constant_override("margin_left", 56)
	margin.add_theme_constant_override("margin_right", 56)
	margin.add_theme_constant_override("margin_top", 36)
	margin.add_theme_constant_override("margin_bottom", 34)
	var v := UiKit.vbox(10)
	margin.add_child(v)
	var top := UiKit.hbox(10)
	top.add_child(UiKit.pill("City Talk Stories · v0.1" if Loc.lang == "en" else "城市交流物语 · v0.1", Color("#2b2420"), UiKit.WHITE, 14))
	top.add_child(UiKit.pill("Offline · No Network" if Loc.lang == "en" else "离线 · 无网络请求", Color(255, 250, 240, 0.8), UiKit.INK, 14))
	top.add_child(UiKit.pill("Godot 4.3", Color(255, 250, 240, 0.8), UiKit.INK, 14))
	top.add_child(UiKit.spacer())
	var lang_btn := UiKit.button("EN" if Loc.lang == "zh" else "中文", false, false, true, 80, 36, 15)
	lang_btn.pressed.connect(func():
		sfx.click()
		var new_lang := "en" if Loc.lang == "zh" else "zh"
		state.set_setting("language", new_lang)
		_apply_settings_everywhere()
		show_title()
	)
	top.add_child(lang_btn)
	v.add_child(top)
	v.add_child(UiKit.spacer(Vector2(0, 34)))
	var title := UiKit.label(Loc.t("game_title"), 62 if Loc.lang == "en" else 76, UiKit.INK, true, HORIZONTAL_ALIGNMENT_LEFT, true)
	title.custom_minimum_size = Vector2(700, 0)
	v.add_child(title)
	var sub_row := UiKit.hbox(12)
	sub_row.add_child(UiKit.label(Loc.t("game_subtitle"), 25, UiKit.RED, true, HORIZONTAL_ALIGNMENT_LEFT, false))
	sub_row.add_child(UiKit.label("English Speaking × Job Sim × City Stories" if Loc.lang == "en" else "英语口语练习 × 打工模拟经营 × 城市关系叙事", 17, UiKit.MUTED, false, HORIZONTAL_ALIGNMENT_LEFT, false))
	v.add_child(sub_row)
	var tag := UiKit.label(Loc.t("tagline"), 21, UiKit.INK, false, HORIZONTAL_ALIGNMENT_LEFT, true)
	tag.custom_minimum_size = Vector2(560, 0)
	v.add_child(tag)
	var chips := UiKit.hbox(8)
	var chip_texts := ["12 Places", "17 People", "51 Scenes", "100 Vignettes", "20 Endings", "15 Upgrades"] if Loc.lang == "en" else ["12 个地点", "17 个人物", "51 张场景卡", "100 段对话包", "20 个结局", "15 件升级"]
	for txt in chip_texts:
		chips.add_child(UiKit.pill(txt, Color(255, 250, 240, 0.78), UiKit.INK, 14))
	v.add_child(chips)
	v.add_child(UiKit.spacer())
	var bottom := UiKit.hbox(20)
	bottom.alignment = BoxContainer.ALIGNMENT_BEGIN
	var menu := UiKit.vbox(10)
	menu.custom_minimum_size = Vector2(300, 0)
	var new_btn := UiKit.button(Loc.t("new_game"), true, false, false, 300, 52, 21)
	new_btn.pressed.connect(func(): sfx.click(); show_slots("new"))
	menu.add_child(new_btn)
	var load_btn := UiKit.button(Loc.t("load_game"), false, false, false, 300, 48, 19)
	load_btn.pressed.connect(func(): sfx.click(); show_slots("load"))
	menu.add_child(load_btn)
	var set_btn := UiKit.button(Loc.t("settings"), false, false, true, 300, 44, 18)
	set_btn.pressed.connect(func(): sfx.click(); settings_return = "title"; show_settings("title"))
	menu.add_child(set_btn)
	var quit_btn := UiKit.button(Loc.t("quit"), false, false, true, 300, 40, 17)
	quit_btn.pressed.connect(func(): get_tree().quit())
	menu.add_child(quit_btn)
	bottom.add_child(menu)
	bottom.add_child(UiKit.spacer())
	var note_panel := UiKit.panel(Color(255, 250, 240, 0.82), Color("#d2c0a5"), 14, 16, false)
	var nv := UiKit.vbox(6)
	note_panel.add_child(nv)
	nv.add_child(UiKit.label("How to Play" if Loc.lang == "en" else "怎么玩", 17, UiKit.RED, true, HORIZONTAL_ALIGNMENT_LEFT, false))
	if Loc.lang == "en":
		nv.add_child(UiKit.label("Choose difficulty → pick a place on the map → play a scene beat by beat → type or choose → earn pay and proficiency → daily summary → pay rent on day 30 → ending.", 15, UiKit.INK, false, HORIZONTAL_ALIGNMENT_LEFT, true))
		nv.add_child(UiKit.label("Choice ×0.6 (no proficiency); Read ×1.0; Memorize ×1.5.", 14, UiKit.MUTED, false, HORIZONTAL_ALIGNMENT_LEFT, true))
	else:
		nv.add_child(UiKit.label("选难度 → 看地图选地点 → 进场景一拍一拍对话 → 输入/选项判定 → 拿钱和熟练度 → 日结 → 第 30 天交房租 → 结局。", 15, UiKit.INK, false, HORIZONTAL_ALIGNMENT_LEFT, true))
		nv.add_child(UiKit.label("只选档 ×0.6 不涨熟练度；朗读 ×1.0；背诵 ×1.5。", 14, UiKit.MUTED, false, HORIZONTAL_ALIGNMENT_LEFT, true))
	note_panel.custom_minimum_size = Vector2(330, 0)
	bottom.add_child(note_panel)
	v.add_child(bottom)

# ------------------------------------------------------------ 存档槽
func _slot_card_info(slot: int) -> String:
	var info := SaveSystem.slot_info(slot)
	if not info.get("exists", false):
		return Loc.t("empty_slot")
	var diff := str(info.get("difficulty", "read"))
	var diff_txt := Loc.t("difficulty_" + diff) if Loc.STRINGS.has("difficulty_" + diff) else diff
	var state_txt := "欠租缓冲中" if bool(info.get("in_arrears", false)) else diff_txt
	return "%s · %s\n%s %s · %s\n%s" % [
		Loc.tf("month", [int(info.get("month", 1))]),
		Loc.tf("day", [int(info.get("day", 1))]),
		Loc.t("cash"), state.format_money(info.get("cash", 0)),
		state_txt,
		str(info.get("saved_at", "")),
	]

func show_slots(mode: String, return_to: String = "title") -> void:
	current_screen = "slots"
	_set_bg("title", 1)
	var root := _new_screen()
	var margin := MarginContainer.new()
	root.add_child(margin)
	UiKit.full_rect(margin)
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 42)
	for side in ["top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 28)
	var v := UiKit.vbox(16)
	margin.add_child(v)
	var title := "存档 / 读档" if mode == "manage" else ("选择存档槽开始新游戏" if mode == "new" else "读取存档")
	var back_target := "title" if return_to == "title" else "hub"
	v.add_child(_top_back_bar(title, "3 个 JSON 存档槽，全部保存在本机 user://saves；缺字段自动补默认值。", func(): _show_after_slots(mode, return_to)))
	var row := UiKit.hbox(18)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(row)
	for slot in range(1, 4):
		var info := SaveSystem.slot_info(slot)
		var panel := UiKit.panel(Color("#fffaf0"), Color("#d2c0a5"), 18, 20, true)
		panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
		var cv := UiKit.vbox(10)
		panel.add_child(cv)
		cv.add_child(UiKit.label(Loc.tf("slot", [slot]), 26, UiKit.INK, true, HORIZONTAL_ALIGNMENT_LEFT, false))
		var desc := UiKit.label(_slot_card_info(slot), 16, UiKit.INK if info.get("exists", false) else UiKit.MUTED, false, HORIZONTAL_ALIGNMENT_LEFT, true)
		desc.size_flags_vertical = Control.SIZE_EXPAND_FILL
		cv.add_child(desc)
		if mode == "new":
			var txt := "覆盖并开始" if info.get("exists", false) else "在这里开始"
			var b := UiKit.button(txt, true, false, false, 0, 46, 18)
			b.pressed.connect(func():
				sfx.click()
				_start_new_game(slot)
			)
			cv.add_child(b)
			if info.get("exists", false):
				cv.add_child(UiKit.label("该槽位已有存档，开始新游戏会覆盖它。", 13, UiKit.RED, false, HORIZONTAL_ALIGNMENT_LEFT, true))
		elif mode == "load":
			var b := UiKit.button(Loc.t("load"), true, false, false, 0, 46, 18)
			b.disabled = not info.get("exists", false)
			b.pressed.connect(func():
				sfx.click()
				_load_game(slot)
			)
			cv.add_child(b)
		else:
			if info.get("exists", false):
				var load_b := UiKit.button(Loc.t("load"), true, false, false, 0, 42, 17)
				load_b.pressed.connect(func(): sfx.click(); _load_game(slot))
				cv.add_child(load_b)
			var save_label := "覆盖保存" if info.get("exists", false) else "保存到这里"
			var save_b := UiKit.button(save_label, false, false, false, 0, 42, 17)
			save_b.pressed.connect(func(): _save_to_slot(slot))
			cv.add_child(save_b)
			if info.get("exists", false):
				var del_b := UiKit.button(Loc.t("delete"), false, true, false, 0, 38, 15)
				del_b.pressed.connect(func():
					sfx.click()
					if has_active_game and current_slot == slot:
						toast("不能删除当前正在游玩的槽位。")
						return
					SaveSystem.delete_slot(slot)
					toast(Loc.tf("deleted_toast", [slot]))
					show_slots(mode, return_to)
				)
				cv.add_child(del_b)
		row.add_child(panel)
	v.add_child(UiKit.label("提示：开始新游戏后会自动保存；平时每次日结、购买升级、结束单子都会自动存档。", 14, UiKit.MUTED, false, HORIZONTAL_ALIGNMENT_LEFT, true))

func _show_after_slots(mode: String, return_to: String) -> void:
	if return_to == "hub" and has_active_game:
		show_hub()
	else:
		show_title()

func _save_to_slot(slot: int) -> void:
	if not has_active_game:
		toast(Loc.t("no_save"))
		return
	if SaveSystem.save_slot(slot, state.to_save()):
		sfx.buy()
		toast(Loc.tf("saved_toast", [slot]))
	else:
		toast(Loc.t("save_failed"))
	show_slots("manage", "hub")

func _start_new_game(slot: int) -> void:
	var prev_settings: Dictionary = state.state.get("settings", {}).duplicate(true)
	current_slot = slot
	state = GameState.new()
	var global_settings := SaveSystem.load_settings()
	if not global_settings.is_empty():
		state.load_settings(global_settings)
	else:
		state.load_settings(prev_settings)
	state.state["slot"] = slot
	has_active_game = true
	_apply_settings_everywhere()
	SaveSystem.save_slot(slot, state.to_save())
	show_difficulty()

func _load_game(slot: int) -> void:
	var d := SaveSystem.load_slot(slot)
	if d.is_empty():
		toast(Loc.t("no_save"))
		return
	current_slot = slot
	var old_settings: Dictionary = state.state.get("settings", {}).duplicate(true)
	state = GameState.new()
	state.from_save(d)
	if not state.state["settings"].get("language", null):
		state.load_settings(old_settings)
	has_active_game = true
	_apply_settings_everywhere()
	toast(Loc.tf("loaded_toast", [slot]))
	var saved_ending := str(state.state.get("ending_id", ""))
	if saved_ending != "":
		var e := ContentDB.ending(saved_ending)
		if not e.is_empty():
			if saved_ending == "bankrupt":
				show_ending(e, null, true)
			else:
				var hist: Array = state.state.get("month_history", [])
				var rep = hist[hist.size() - 1] if not hist.is_empty() else null
				show_ending(e, rep, false)
			return
	show_hub()

# ------------------------------------------------------------ 难度
func show_difficulty() -> void:
	current_screen = "difficulty"
	_set_bg("cafe", 0)
	var root := _new_screen()
	var margin := MarginContainer.new()
	root.add_child(margin)
	UiKit.full_rect(margin)
	margin.add_theme_constant_override("margin_left", 44)
	margin.add_theme_constant_override("margin_right", 44)
	margin.add_theme_constant_override("margin_top", 26)
	margin.add_theme_constant_override("margin_bottom", 24)
	var v := UiKit.vbox(12)
	margin.add_child(v)
	v.add_child(_top_back_bar(Loc.t("difficulty_title"), "存档槽 %d ｜ 第 1 个月 · 第 1 天" % current_slot, func(): show_slots("new"), []))
	v.add_child(UiKit.label(Loc.t("difficulty_hint"), 17, UiKit.INK, false, HORIZONTAL_ALIGNMENT_LEFT, true))
	var row := UiKit.hbox(18)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(row)
	var order := ["choice", "read", "memorize"]
	for i in range(order.size()):
		var id: String = order[i]
		var diff: Dictionary = state.cfg["difficulties"][id]
		var col: Color = [UiKit.TEAL, UiKit.RED, UiKit.GOLD_DARK][i]
		var panel := UiKit.panel(Color("#fffaf0"), col, 20, 22, true)
		panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
		var cv := UiKit.vbox(10)
		panel.add_child(cv)
		cv.add_child(UiKit.pill(Loc.t("difficulty_" + id), col, UiKit.WHITE, 15))
		cv.add_child(UiKit.label(str(diff.get("mult", 1.0)) + "×", 58, col, true, HORIZONTAL_ALIGNMENT_LEFT, false))
		cv.add_child(UiKit.label(str(diff.get("name_en", id)), 18, UiKit.MUTED, false, HORIZONTAL_ALIGNMENT_LEFT, false))
		cv.add_child(UiKit.hsep())
		var desc := UiKit.label(Loc.t("difficulty_" + id) + "：" + ("从三个候选句里点一个。不给熟练度，不能获得熟练度加薪。" if id == "choice" else ("看着英文句子，把你要说的话输入/念出来，按清晰度拿钱。" if id == "read" else "只给中文提示，自己组织英文句子，回报最高。")), 17, UiKit.INK, false, HORIZONTAL_ALIGNMENT_LEFT, true)
		desc.size_flags_vertical = Control.SIZE_EXPAND_FILL
		cv.add_child(desc)
		var bullets := []
		if id == "choice":
			bullets = ["三选一，不开口", "熟练度固定 ×1.00 且不累计", "咖啡店首单约 ¥12（6 句）"]
		elif id == "read":
			bullets = ["看英文输入/朗读", "熟练度正常累计，20 点起加薪", "咖啡店首单约 ¥24（6 句）"]
		else:
			bullets = ["只给中文，自己写英文", "熟练度正常累计", "咖啡店首单约 ¥36（6 句）"]
		for b in bullets:
			cv.add_child(UiKit.label("· " + b, 15, UiKit.MUTED, false, HORIZONTAL_ALIGNMENT_LEFT, true))
		var b := UiKit.button("选这个难度", i == 1, false, false, 0, 48, 19)
		b.pressed.connect(func(): _choose_difficulty(id))
		cv.add_child(b)
		row.add_child(panel)
	v.add_child(UiKit.label("三种难度都能走完主流程；只选档靠升级和远店也能撑住第二个月，但时薪上限低。", 14, UiKit.MUTED, false, HORIZONTAL_ALIGNMENT_LEFT, true))

func _choose_difficulty(id: String) -> void:
	sfx.click()
	state.state["difficulty"] = id
	_autosave()
	toast("已选择：" + Loc.t("difficulty_" + id))
	show_map()

# ------------------------------------------------------------ 大厅
func _active_upgrade_names() -> Array:
	var out := []
	for id in state.state["owned"].keys():
		if bool(state.state["owned"][id].get("active", false)):
			out.append(ContentDB.upgrade(str(id)).get("name", id))
	for id in state.state["consumed"].keys():
		if bool(state.state["consumed"][id]):
			out.append(ContentDB.upgrade(str(id)).get("name", id) + "（已用）")
	return out

func _hub_quote() -> String:
	var month := int(state.state["month"])
	var day := int(state.state["day"])
	var p := int(state.state["period"])
	if month == 2:
		return ["第二个月了。房租涨到 1800，账要重新算。", "你已经知道哪家店几点忙，也知道谁会在哪个路口出现。", "这个月不是重复，是账单变厚、人情变重。"][day % 3]
	if day <= 3:
		return ["你刚把行李放下，城市的灯还没认全。", "第一件事不是找路，是找一份能开口的工。", "现金不多，但今天还有三个时段。"][p % 3]
	if day <= 10:
		return ["你已经能听懂早高峰的催促，也学会了先道歉再解释。", "这座城市不问你从哪来，只看你今天说不说得清楚。", "口袋里的钱开始有形状：是一张车票，还是一双工鞋。"][day % 3]
	if day <= 22:
		return ["你开始有余钱，也开始欠人情。", "有些话在柜台后面说出来，和在别处说出来不一样。", "有人记住你常点的东西，也有人只是懒得理你。"][day % 3]
	return ["这个月快过完了。有人准备走，有人准备留下。", "房租数字挂在墙上，像一扇没关严的门。", "你想清楚要留下什么了吗？"][day % 3]

func show_hub() -> void:
	current_screen = "hub"
	has_active_game = true
	var p := int(state.state["period"])
	_set_bg("home", p if p <= 2 else 2)
	var root := _new_screen()
	var margin := MarginContainer.new()
	root.add_child(margin)
	UiKit.full_rect(margin)
	margin.add_theme_constant_override("margin_left", 26)
	margin.add_theme_constant_override("margin_right", 26)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_bottom", 18)
	var v := UiKit.vbox(12)
	margin.add_child(v)
	v.add_child(_make_hud())
	if bool(state.state["in_arrears"]):
		var banner := UiKit.panel(Color("#f7e0d8"), UiKit.RED, 12, 12, false)
		banner.add_child(UiKit.label(Loc.tf("arrears_warning", [int(state.state["arrears_left"])]) + " 当前第 %d 天，交上房租就能进入下个月。" % int(state.state["day"]), 17, UiKit.RED_DARK, false, HORIZONTAL_ALIGNMENT_LEFT, true))
		v.add_child(banner)
	elif int(state.state["day"]) >= 30:
		var banner2 := UiKit.panel(Color("#f8ecd2"), UiKit.GOLD_DARK, 12, 10, false)
		banner2.add_child(UiKit.label(Loc.t("rent_warning_30"), 16, Color("#7a5715"), false, HORIZONTAL_ALIGNMENT_LEFT, true))
		v.add_child(banner2)
	var body := UiKit.hbox(14)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(body)
	# 左：今日
	var left := UiKit.vbox(12)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(left)
	var today_panel := UiKit.panel(Color(255, 250, 240, 0.94), Color("#d2c0a5"), 18, 22, true)
	today_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(today_panel)
	var tv := UiKit.vbox(12)
	today_panel.add_child(tv)
	var head := UiKit.hbox(10)
	head.add_child(UiKit.label("今天的城市", 25, UiKit.INK, true, HORIZONTAL_ALIGNMENT_LEFT, false))
	head.add_child(UiKit.spacer())
	head.add_child(UiKit.pill("第 %d / 30 天" % int(state.state["day"]), Color("#f0e2ca"), UiKit.INK, 15))
	tv.add_child(head)
	var quote := UiKit.label(_hub_quote(), 20, UiKit.INK, true, HORIZONTAL_ALIGNMENT_LEFT, true)
	quote.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tv.add_child(quote)
	# 房租进度
	var rent_v := UiKit.vbox(6)
	var rent_row := UiKit.hbox(8)
	rent_row.add_child(UiKit.label("房租进度", 15, UiKit.MUTED, false, HORIZONTAL_ALIGNMENT_LEFT, false))
	rent_row.add_child(UiKit.spacer())
	rent_row.add_child(UiKit.label("%s / %s" % [state.format_money(state.state["cash"]), state.format_money(state.state["rent_due"])], 16, UiKit.INK, true, HORIZONTAL_ALIGNMENT_RIGHT, false))
	rent_v.add_child(rent_row)
	var rent := int(state.state["rent_due"])
	rent_v.add_child(_bar(float(state.state["cash"]), float(rent), UiKit.GREEN if int(state.state["cash"]) >= rent else UiKit.GOLD, 14))
	tv.add_child(rent_v)
	# 今日统计
	var stats := UiKit.hbox(10)
	var daily: Dictionary = state.state["daily"]
	stats.add_child(_mini_stat("今日收入", state.format_money(daily.get("income", 0))))
	stats.add_child(_mini_stat("今日单数", "%d" % int(daily.get("orders", 0))))
	stats.add_child(_mini_stat("今日熟练度", "+%d / 12" % int(daily.get("skill_gain_total", 0))))
	stats.add_child(_mini_stat("欠租缓冲", "%d 天" % state.get_rent_buffer_days()))
	tv.add_child(stats)
	var venues: Array = state.state["day_work_venues"]
	var worked_txt := Loc.t("none_today")
	if not venues.is_empty():
		var vnames := []
		for vid in venues:
			vnames.append(str(ContentDB.location(str(vid)).get("name", vid)))
		worked_txt = Loc.tf("today_orders", [("、".join(vnames))])
	tv.add_child(UiKit.label(worked_txt, 15, UiKit.MUTED, false, HORIZONTAL_ALIGNMENT_LEFT, true))
	var effects: Array = daily.get("effects", [])
	if not effects.is_empty():
		var eff_row := UiKit.hbox(8)
		eff_row.add_child(UiKit.label("今日升级变化：", 14, UiKit.MUTED, false, HORIZONTAL_ALIGNMENT_LEFT, false))
		eff_row.add_child(UiKit.label("；".join(effects.slice(0, 2)), 14, UiKit.TEAL, false, HORIZONTAL_ALIGNMENT_LEFT, true))
		tv.add_child(eff_row)
	var actions := UiKit.hbox(12)
	var start_btn := UiKit.button(Loc.t("start_work"), true, false, false, 260, 54, 22)
	start_btn.pressed.connect(func(): sfx.click(); show_map())
	actions.add_child(start_btn)
	var end_btn := UiKit.button(Loc.t("end_day"), false, false, false, 160, 54, 19)
	end_btn.pressed.connect(func(): sfx.click(); _end_day_early())
	actions.add_child(end_btn)
	actions.add_child(UiKit.spacer())
	var day_hint := "当前时段：%s" % state.period_name()
	actions.add_child(UiKit.label(day_hint, 15, UiKit.MUTED, false, HORIZONTAL_ALIGNMENT_RIGHT, false))
	tv.add_child(actions)
	# 右：菜单与生效升级
	var right := UiKit.vbox(12)
	right.custom_minimum_size = Vector2(330, 0)
	right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(right)
	var nav_panel := UiKit.panel(Color(255, 250, 240, 0.94), Color("#d2c0a5"), 18, 16, true)
	right.add_child(nav_panel)
	var nav_v := UiKit.vbox(9)
	nav_panel.add_child(nav_v)
	nav_v.add_child(UiKit.label("去做什么", 18, UiKit.INK, true, HORIZONTAL_ALIGNMENT_LEFT, false))
	var navs := [
		[Loc.t("map"), func(): sfx.click(); show_map()],
		[Loc.t("shop"), func(): sfx.click(); show_shop()],
		[Loc.t("characters"), func(): sfx.click(); show_characters()],
		[Loc.t("save_load"), func(): sfx.click(); show_slots("manage", "hub")],
		[Loc.t("settings"), func(): sfx.click(); settings_return = "hub"; show_settings("hub")],
	]
	for item in navs:
		var b := UiKit.button(item[0], false, false, false, 0, 42, 18)
		b.pressed.connect(item[1])
		nav_v.add_child(b)
	var eff_panel := UiKit.panel(Color(255, 250, 240, 0.94), Color("#d2c0a5"), 18, 16, true)
	eff_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(eff_panel)
	var ev := UiKit.vbox(7)
	eff_panel.add_child(ev)
	ev.add_child(UiKit.label("生效中的升级", 18, UiKit.INK, true, HORIZONTAL_ALIGNMENT_LEFT, false))
	var eff := state.get_effects()
	var active_names := _active_upgrade_names()
	if active_names.is_empty():
		ev.add_child(UiKit.label("还没有升级。去商店把现金换成时间。", 14, UiKit.MUTED, false, HORIZONTAL_ALIGNMENT_LEFT, true))
	else:
		for nm in active_names.slice(0, 6):
			ev.add_child(UiKit.label("· " + str(nm), 14, UiKit.INK, false, HORIZONTAL_ALIGNMENT_LEFT, true))
	ev.add_child(UiKit.hsep())
	ev.add_child(UiKit.label("通勤半径 %.1f km ｜ 月费 ¥%d" % [float(eff["radius_km"]), int(eff["monthly_fee"])], 13, UiKit.MUTED, false, HORIZONTAL_ALIGNMENT_LEFT, true))
	ev.add_child(UiKit.label("设备栏 %d/3 ｜ 身份栏 %d/1" % [_active_count("gear"), _active_count("identity")], 13, UiKit.MUTED, false, HORIZONTAL_ALIGNMENT_LEFT, true))

func _active_count(slot: String) -> int:
	var n := 0
	for id in state.state["owned"].keys():
		if bool(state.state["owned"][id].get("active", false)) and str(ContentDB.upgrade(str(id)).get("slot", "")) == slot:
			n += 1
	return n

func _mini_stat(title: String, value: String) -> PanelContainer:
	var p := UiKit.panel(Color("#f3e8d5"), Color("#e2d2ba"), 12, 10, false)
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := UiKit.vbox(1)
	v.add_child(UiKit.label(title, 12, UiKit.MUTED, false, HORIZONTAL_ALIGNMENT_LEFT, false))
	v.add_child(UiKit.label(value, 18, UiKit.INK, true, HORIZONTAL_ALIGNMENT_LEFT, false))
	p.add_child(v)
	return p

func _end_day_early() -> void:
	# 提前结束今天：剩余时段不再行动
	state.state["period"] = 3
	_autosave()
	show_daily()

# ------------------------------------------------------------ 地图
func show_map() -> void:
	current_screen = "map"
	has_active_game = true
	_set_bg("title", 1)
	var root := _new_screen()
	var margin := MarginContainer.new()
	root.add_child(margin)
	UiKit.full_rect(margin)
	margin.add_theme_constant_override("margin_left", 26)
	margin.add_theme_constant_override("margin_right", 26)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 14)
	var v := UiKit.vbox(9)
	margin.add_child(v)
	var eff := state.get_effects()
	var right := [
		UiKit.pill(Loc.tf("map_radius", [float(eff["radius_km"])]), Color("#f0e2ca"), UiKit.INK, 14),
		UiKit.pill(Loc.tf("day", [int(state.state["day"])]), Color("#f0e2ca"), UiKit.INK, 14),
		UiKit.pill("%s · %s" % [state.period_name(), state.weekday_label()], Color("#f0e2ca"), UiKit.INK, 14),
		UiKit.pill(state.format_money(state.state["cash"]), Color("#d9efe5"), UiKit.TEAL, 14),
	]
	v.add_child(_top_back_bar(Loc.t("map_title"), Loc.t("map_hint"), func(): show_hub(), right))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	v.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 11)
	grid.add_theme_constant_override("v_separation", 11)
	scroll.add_child(grid)
	for loc in ContentDB.locations():
		grid.add_child(_build_map_card(loc))
	v.add_child(UiKit.label("地点类型：打工=赚钱；生活/剧情/学习/办事=花时间换关系、练习或道具；只有打工地点消耗订单体力并给工资。", 13, UiKit.MUTED, false, HORIZONTAL_ALIGNMENT_LEFT, true))

func _names_join(ids: Array) -> String:
	var names := []
	for id in ids:
		var c := ContentDB.character(str(id))
		if not c.is_empty():
			names.append(str(c.get("name", id)) if Loc.lang == "zh" else str(c.get("name_en", id)))
	return "、".join(names) if Loc.lang == "zh" else ", ".join(names)

func _kind_label(kind: String) -> String:
	match kind:
		"work": return "打工"
		"home": return "生活"
		"story": return "剧情/练习"
		"study": return "学习/练习"
		"transport": return "交通"
		"life": return "生活/剧情"
		"service": return "办事"
	return kind

func _kind_color(kind: String) -> Color:
	match kind:
		"work": return UiKit.RED
		"study": return Color("#4f6fa8")
		"service": return UiKit.TEAL
		"transport": return Color("#6d7480")
	return UiKit.GOLD_DARK

func _build_map_card(loc: Dictionary) -> PanelContainer:
	var accent := Color(str(loc.get("accent", "#c98b5e")))
	var access := state.get_venue_access(str(loc["id"]))
	var present := state.get_present_characters(str(loc["id"]))
	var avail := state.get_available_cards(str(loc["id"]))
	var panel := UiKit.panel(Color(255, 250, 240, 0.96), accent, 14, 13, true)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.custom_minimum_size = Vector2(0, 155)
	var cv := UiKit.vbox(4)
	panel.add_child(cv)
	var top := UiKit.hbox(6)
	top.add_child(UiKit.label(str(loc["name"]) if Loc.lang == "zh" else str(loc.get("name_en", loc["name"])), 20, UiKit.INK, true, HORIZONTAL_ALIGNMENT_LEFT, false))
	top.add_child(UiKit.spacer())
	top.add_child(UiKit.label("%.1fkm" % float(loc.get("distance", 0.0)), 13, UiKit.MUTED, false, HORIZONTAL_ALIGNMENT_RIGHT, false))
	cv.add_child(top)
	var tags := UiKit.hbox(5)
	tags.add_child(UiKit.pill(_kind_label(str(loc.get("kind", ""))), _kind_color(str(loc.get("kind", ""))), UiKit.WHITE, 11))
	var periods := []
	for p in loc.get("periods", []):
		periods.append(state.period_name_for(int(p)))
	tags.add_child(UiKit.pill("/".join(periods), Color("#f0e2ca"), UiKit.MUTED, 11))
	cv.add_child(tags)
	var present_txt := "现在没有熟人在场"
	if not present.is_empty():
		present_txt = "在场：" + _names_join(present)
	var pl := UiKit.label(present_txt, 13, UiKit.TEAL if not present.is_empty() else UiKit.MUTED, false, HORIZONTAL_ALIGNMENT_LEFT, true)
	pl.custom_minimum_size = Vector2(0, 34)
	cv.add_child(pl)
	var sub := ""
	if access.get("ok", false):
		if not avail.is_empty():
			sub = "可触发 %d 张场景" % avail.size()
		else:
			sub = "现在没有可触发的场景"
	else:
		sub = str(access.get("reason", ""))
	var sub_l := UiKit.label(sub, 12, UiKit.INK if access.get("ok", false) else UiKit.RED_DARK, false, HORIZONTAL_ALIGNMENT_LEFT, true)
	sub_l.custom_minimum_size = Vector2(0, 32)
	cv.add_child(sub_l)
	var btn_txt := Loc.t("enter") if access.get("ok", false) else Loc.t("locked")
	var b := UiKit.button(btn_txt, access.get("ok", false), false, false, 0, 34, 15)
	b.pressed.connect(func(): _on_map_location_clicked(str(loc["id"]), access))
	cv.add_child(b)
	return panel

func _on_map_location_clicked(loc_id: String, access: Dictionary) -> void:
	if not access.get("ok", false):
		sfx.deny()
		toast(str(access.get("reason", Loc.t("locked"))))
		return
	sfx.click()
	show_venue(loc_id)

# ------------------------------------------------------------ 商店
func show_shop() -> void:
	current_screen = "shop"
	has_active_game = true
	_set_bg("convenience", 1)
	var root := _new_screen()
	var margin := MarginContainer.new()
	root.add_child(margin)
	UiKit.full_rect(margin)
	margin.add_theme_constant_override("margin_left", 26)
	margin.add_theme_constant_override("margin_right", 26)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	var v := UiKit.vbox(8)
	margin.add_child(v)
	var eff := state.get_effects()
	var gear_n := _active_count("gear")
	var id_n := _active_count("identity")
	var right := [
		UiKit.pill(state.format_money(state.state["cash"]), Color("#d9efe5"), UiKit.TEAL, 15),
		UiKit.pill("设备 %d/3 · 身份 %d/1" % [gear_n, id_n], Color("#f0e2ca"), UiKit.INK, 14),
		UiKit.pill("月费 ¥%d" % int(eff["monthly_fee"]), Color("#f8ecd2"), Color("#7a5715"), 14),
	]
	v.add_child(_top_back_bar(Loc.t("shop_title"), "钱买的是“下一单更快、更贵、能去更远”。栏位 3+1，同轴互斥，三态真实生效。", func(): show_hub(), right))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	v.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 11)
	grid.add_theme_constant_override("v_separation", 11)
	scroll.add_child(grid)
	for up in ContentDB.upgrades():
		grid.add_child(_build_shop_card(up))
	var bottom := UiKit.hbox(12)
	var bottom_label := UiKit.label("生效变化：半径 %.1fkm ｜ 体力上限 %d ｜ 每单免费重录 %d 次 ｜ 流利度 +%.02f ｜ 熟练度 ×%.2f ｜ 同日可跑 %d 家店" % [
		float(eff["radius_km"]), state.get_energy_max(), 1 + int(eff["extra_free_retries"]),
		float(eff["fluency_bonus"]), float(eff["skill_gain_mult"]), int(eff["extra_work_venues"]),
	], 13, UiKit.INK, false, HORIZONTAL_ALIGNMENT_LEFT, true)
	bottom_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom.add_child(bottom_label)
	v.add_child(bottom)

func _kind_state_label(up: Dictionary) -> String:
	match str(up.get("state", "buyout")):
		"rent": return Loc.t("state_rent")
		"consume": return Loc.t("state_consume")
	return Loc.t("state_buyout")

func _build_shop_card(up: Dictionary) -> PanelContainer:
	var id := str(up["id"])
	var col := Color(str(up.get("color", "#c8553d")))
	var owned: bool = state.state["owned"].has(id)
	var consumed: bool = state.state["consumed"].has(id)
	var active: bool = owned and bool(state.state["owned"][id].get("active", false))
	var panel := UiKit.panel(Color(255, 250, 240, 0.97), col if (owned or consumed) else Color("#d2c0a5"), 14, 14, true)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.custom_minimum_size = Vector2(0, 252)
	var cv := UiKit.vbox(5)
	panel.add_child(cv)
	var top := UiKit.hbox(8)
	var icon := UiKit.pill(str(up.get("icon", "·")), col, UiKit.WHITE, 16)
	top.add_child(icon)
	var name_v := UiKit.vbox(0)
	name_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_v.add_child(UiKit.label(str(up["name"]), 18, UiKit.INK, true, HORIZONTAL_ALIGNMENT_LEFT, false))
	name_v.add_child(UiKit.label("%s · %s" % [str(up.get("category", "")), _kind_state_label(up)], 12, UiKit.MUTED, false, HORIZONTAL_ALIGNMENT_LEFT, false))
	top.add_child(name_v)
	if active:
		top.add_child(UiKit.pill(Loc.t("active"), Color("#d9efe5"), UiKit.TEAL, 11))
	elif owned:
		top.add_child(UiKit.pill(Loc.t("inactive"), Color("#efe2cf"), UiKit.MUTED, 11))
	elif consumed:
		top.add_child(UiKit.pill(Loc.t("consumed"), Color("#efe2cf"), UiKit.MUTED, 11))
	cv.add_child(top)
	var desc := UiKit.label(str(up.get("desc", "")), 13, UiKit.INK, false, HORIZONTAL_ALIGNMENT_LEFT, true)
	desc.custom_minimum_size = Vector2(0, 48)
	cv.add_child(desc)
	var countable := UiKit.label("可数动作：" + str(up.get("countable", "")), 13, col.darkened(0.15), true, HORIZONTAL_ALIGNMENT_LEFT, true)
	countable.custom_minimum_size = Vector2(0, 38)
	cv.add_child(countable)
	var price_row := UiKit.hbox(8)
	var price_txt := "¥%d" % int(up.get("price", 0))
	if int(up.get("monthly_fee", 0)) > 0:
		price_txt += " + 月费 ¥%d" % int(up.get("monthly_fee", 0))
	price_row.add_child(UiKit.label(price_txt, 17, UiKit.INK, true, HORIZONTAL_ALIGNMENT_LEFT, false))
	price_row.add_child(UiKit.spacer())
	if up.get("slot", "none") != "none":
		price_row.add_child(UiKit.label(("设备栏" if str(up["slot"]) == "gear" else "身份栏"), 12, UiKit.MUTED, false, HORIZONTAL_ALIGNMENT_RIGHT, false))
	cv.add_child(price_row)
	if up.get("excludes", []).size() > 0:
		var ex_names := []
		for ex in up["excludes"]:
			ex_names.append(str(ContentDB.upgrade(str(ex)).get("name", ex)))
		cv.add_child(UiKit.label("互斥：" + "、".join(ex_names), 12, UiKit.RED_DARK, false, HORIZONTAL_ALIGNMENT_LEFT, true))
	if owned:
		var entry: Dictionary = state.state["owned"][id]
		if str(up.get("state", "")) == "consume":
			cv.add_child(UiKit.label("本月有效，月末用完", 12, UiKit.MUTED, false, HORIZONTAL_ALIGNMENT_LEFT, true))
		if active:
			var ub := UiKit.button(Loc.t("unequip"), false, false, true, 0, 36, 15)
			ub.pressed.connect(func(): _toggle_equip(id))
			cv.add_child(ub)
		else:
			var eb := UiKit.button(Loc.t("equip"), false, false, false, 0, 36, 15)
			eb.pressed.connect(func(): _toggle_equip(id))
			cv.add_child(eb)
	elif consumed:
		var cb := UiKit.button(Loc.t("consumed"), false, false, false, 0, 36, 15)
		cb.disabled = true
		cv.add_child(cb)
	else:
		var chk := state.can_buy(id)
		if not chk.get("ok", false):
			var reason := UiKit.label(str(chk.get("reason", "")), 12, UiKit.RED_DARK, false, HORIZONTAL_ALIGNMENT_LEFT, true)
			reason.custom_minimum_size = Vector2(0, 30)
			cv.add_child(reason)
		var b := UiKit.button(Loc.t("buy") + " ¥%d" % int(up.get("price", 0)), chk.get("ok", false), false, false, 0, 38, 16)
		b.disabled = not chk.get("ok", false)
		b.pressed.connect(func(): _buy_upgrade(id))
		cv.add_child(b)
	return panel

func _buy_upgrade(id: String) -> void:
	var res := state.buy_upgrade(id)
	if res.get("ok", false):
		sfx.buy()
		toast(str(res.get("message", "已购买")))
		_autosave()
		show_shop()
	else:
		sfx.deny()
		toast(str(res.get("reason", "买不了")))

func _toggle_equip(id: String) -> void:
	var res := state.toggle_equip(id)
	if res.get("ok", false):
		sfx.click()
		var up := ContentDB.upgrade(id)
		toast(("已装备「%s」" if bool(res.get("active", false)) else "已卸下「%s」") % up.get("name", id))
		_autosave()
		show_shop()
	else:
		sfx.deny()
		toast(str(res.get("reason", "不能这样做")))

# ------------------------------------------------------------ 人物
func _stance_label(s: String) -> String:
	match s:
		"positive": return Loc.t("stance_positive")
		"negative": return Loc.t("stance_negative")
	return Loc.t("stance_neutral")

func _stance_color(s: String) -> Color:
	match s:
		"positive": return UiKit.GREEN
		"negative": return UiKit.RED
	return UiKit.GOLD_DARK

func _present_locations(char_id: String) -> Array:
	var out := []
	for loc in ContentDB.locations():
		if state.get_present_characters(str(loc["id"])).has(char_id):
			out.append(str(loc["name"]) if Loc.lang == "zh" else str(loc.get("name_en", loc["name"])))
	return out

func show_characters() -> void:
	current_screen = "characters"
	has_active_game = true
	_set_bg("park", 1)
	var root := _new_screen()
	var margin := MarginContainer.new()
	root.add_child(margin)
	UiKit.full_rect(margin)
	margin.add_theme_constant_override("margin_left", 26)
	margin.add_theme_constant_override("margin_right", 26)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	var v := UiKit.vbox(8)
	margin.add_child(v)
	v.add_child(_top_back_bar(Loc.t("characters_title"), "好感只记账，不进台词；它只在钱、时间、选项上生效。", func(): show_hub(), [
		UiKit.pill("%s · %s" % [state.period_name(), state.weekday_label()], Color("#f0e2ca"), UiKit.INK, 14),
		UiKit.pill(Loc.tf("day", [int(state.state["day"])]), Color("#f0e2ca"), UiKit.INK, 14),
	]))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	v.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	scroll.add_child(grid)
	for ch in ContentDB.characters():
		grid.add_child(_build_character_card(ch))

func _build_character_card(ch: Dictionary) -> PanelContainer:
	var id := str(ch["id"])
	var col := Color(str(ch.get("color", "#c98b5e")))
	var panel := UiKit.panel(Color(255, 250, 240, 0.96), col, 16, 16, true)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.custom_minimum_size = Vector2(0, 242)
	var cv := UiKit.vbox(6)
	panel.add_child(cv)
	var top := UiKit.hbox(8)
	var icon := UiKit.pill(str(ch["name"])[0], col, UiKit.WHITE, 18)
	top.add_child(icon)
	var name_v := UiKit.vbox(0)
	name_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_v.add_child(UiKit.label("%s · %s" % [str(ch["name"]), str(ch.get("role", ""))], 20, UiKit.INK, true, HORIZONTAL_ALIGNMENT_LEFT, false))
	name_v.add_child(UiKit.label("%s ｜ %s ｜ %s" % [str(ch.get("name_en", "")), str(ch.get("age", "")), str(ch.get("role_en", ""))], 12, UiKit.MUTED, false, HORIZONTAL_ALIGNMENT_LEFT, false))
	top.add_child(name_v)
	top.add_child(UiKit.pill(_stance_label(str(ch.get("stance", "neutral"))), _stance_color(str(ch.get("stance", "neutral"))), UiKit.WHITE, 12))
	cv.add_child(top)
	var aff := int(state.state["affinity"].get(id, 0))
	var aff_row := UiKit.hbox(8)
	aff_row.add_child(UiKit.label("好感", 13, UiKit.MUTED, false, HORIZONTAL_ALIGNMENT_LEFT, false))
	var bar := _bar(float(aff), 100.0, col, 11)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	aff_row.add_child(bar)
	aff_row.add_child(UiKit.label("%d/100" % aff, 13, UiKit.INK, true, HORIZONTAL_ALIGNMENT_RIGHT, false))
	cv.add_child(aff_row)
	var plocs := _present_locations(id)
	var presence := UiKit.label(("当前在场：" + "、".join(plocs)) if not plocs.is_empty() else "现在不在这里", 13, UiKit.GREEN.darkened(0.15) if not plocs.is_empty() else UiKit.MUTED, true, HORIZONTAL_ALIGNMENT_LEFT, false)
	cv.add_child(presence)
	cv.add_child(UiKit.label("“%s”" % str(ch.get("quote", "")), 14, UiKit.INK, false, HORIZONTAL_ALIGNMENT_LEFT, true))
	var info := "诉求：%s  ｜  独立目标：%s\nPlan B：%s  ｜  无关期限：%s\n不变的那条：%s" % [
		str(ch.get("demand", "")), str(ch.get("indep_goal", "")), str(ch.get("plan_b", "")),
		str(ch.get("unrelated_deadline", "")), str(ch.get("unchanging", "")),
	]
	cv.add_child(UiKit.label(info, 12, UiKit.MUTED, false, HORIZONTAL_ALIGNMENT_LEFT, true))
	cv.add_child(UiKit.label("在场条件：" + str(ch.get("condition_note", "")), 12, col.darkened(0.2), false, HORIZONTAL_ALIGNMENT_LEFT, true))
	return panel

# ------------------------------------------------------------ 设置
func _settings_back(return_to: String) -> void:
	if return_to == "hub" and has_active_game:
		show_hub()
	else:
		show_title()

func show_settings(return_to: String = "title") -> void:
	current_screen = "settings"
	settings_return = return_to
	_set_bg("home" if return_to == "hub" else "title", 1)
	var root := _new_screen()
	var margin := MarginContainer.new()
	root.add_child(margin)
	UiKit.full_rect(margin)
	margin.add_theme_constant_override("margin_left", 90)
	margin.add_theme_constant_override("margin_right", 90)
	margin.add_theme_constant_override("margin_top", 32)
	margin.add_theme_constant_override("margin_bottom", 32)
	var v := UiKit.vbox(14)
	margin.add_child(v)
	v.add_child(_top_back_bar(Loc.t("settings_title"), "设置会写入 user://settings.json，并随游戏存档保存。", func(): _settings_back(return_to), []))
	var panel := UiKit.panel(Color(255, 250, 240, 0.97), Color("#d2c0a5"), 20, 26, true)
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(panel)
	var pv := UiKit.vbox(16)
	panel.add_child(pv)
	var settings: Dictionary = state.state["settings"]
	# 音量
	var vol_row := UiKit.vbox(6)
	var vol_head := UiKit.hbox(10)
	vol_head.add_child(UiKit.label(Loc.t("setting_volume"), 19, UiKit.INK, true, HORIZONTAL_ALIGNMENT_LEFT, false))
	vol_head.add_child(UiKit.spacer())
	var vol_label := UiKit.label("%d%%" % int(settings.get("volume", 80)), 18, UiKit.INK, true, HORIZONTAL_ALIGNMENT_RIGHT, false)
	vol_head.add_child(vol_label)
	vol_row.add_child(vol_head)
	var slider := HSlider.new()
	slider.min_value = 0
	slider.max_value = 100
	slider.step = 5
	slider.value = int(settings.get("volume", 80))
	slider.custom_minimum_size = Vector2(0, 28)
	slider.focus_mode = Control.FOCUS_ALL
	slider.value_changed.connect(func(val):
		state.set_setting("volume", int(val))
		vol_label.text = "%d%%" % int(val)
		sfx.apply_audio_settings(int(val), bool(state.state["settings"].get("mute", false)))
		SaveSystem.save_settings(state.state["settings"].duplicate(true))
		if has_active_game:
			_autosave()
	)
	vol_row.add_child(slider)
	pv.add_child(vol_row)
	pv.add_child(UiKit.hsep())
	# 静音 / 震动
	var switches := UiKit.hbox(14)
	var mute_on := bool(settings.get("mute", false))
	var mute_btn := UiKit.button(Loc.t("setting_mute") + ("：开" if mute_on else "：关"), mute_on, false, false, 0, 46, 18)
	mute_btn.pressed.connect(func():
		sfx.click()
		state.set_setting("mute", not mute_on)
		_apply_settings_everywhere()
		if has_active_game: _autosave()
		show_settings(return_to)
	)
	switches.add_child(mute_btn)
	var vib_on := bool(settings.get("vibration", true))
	var vib_btn := UiKit.button(Loc.t("setting_vibration") + ("：开" if vib_on else "：关"), vib_on, false, false, 0, 46, 18)
	vib_btn.pressed.connect(func():
		sfx.click()
		state.set_setting("vibration", not vib_on)
		_apply_settings_everywhere()
		if has_active_game: _autosave()
		show_settings(return_to)
	)
	switches.add_child(vib_btn)
	pv.add_child(switches)
	pv.add_child(UiKit.hsep())
	# 语言
	var lang_row := UiKit.hbox(12)
	lang_row.add_child(UiKit.label(Loc.t("setting_language"), 19, UiKit.INK, true, HORIZONTAL_ALIGNMENT_LEFT, false))
	lang_row.add_child(UiKit.spacer())
	var zh_btn := UiKit.button("简体中文", Loc.lang == "zh", false, false, 150, 42, 17)
	zh_btn.pressed.connect(func():
		sfx.click()
		state.set_setting("language", "zh")
		_apply_settings_everywhere()
		if has_active_game: _autosave()
		show_settings(return_to)
	)
	lang_row.add_child(zh_btn)
	var en_btn := UiKit.button("English", Loc.lang == "en", false, false, 150, 42, 17)
	en_btn.pressed.connect(func():
		sfx.click()
		state.set_setting("language", "en")
		_apply_settings_everywhere()
		if has_active_game: _autosave()
		show_settings(return_to)
	)
	lang_row.add_child(en_btn)
	pv.add_child(lang_row)
	pv.add_child(UiKit.label("界面壳层支持中/英切换；剧情台词本身为英中双语对照。", 13, UiKit.MUTED, false, HORIZONTAL_ALIGNMENT_LEFT, true))
	pv.add_child(UiKit.hsep())
	# 难度（可随时改）
	var diff_row := UiKit.hbox(10)
	diff_row.add_child(UiKit.label("当前难度（可随时更改）", 19, UiKit.INK, true, HORIZONTAL_ALIGNMENT_LEFT, false))
	diff_row.add_child(UiKit.spacer())
	for id in ["choice", "read", "memorize"]:
		var b := UiKit.button(Loc.t("difficulty_" + id), str(state.state["difficulty"]) == id, false, false, 160, 42, 16)
		b.pressed.connect(func():
			sfx.click()
			state.state["difficulty"] = id
			if has_active_game: _autosave()
			show_settings(return_to)
		)
		diff_row.add_child(b)
	pv.add_child(diff_row)
	pv.add_child(UiKit.hsep())
	pv.add_child(UiKit.label(Loc.t("setting_auto_save"), 14, UiKit.MUTED, false, HORIZONTAL_ALIGNMENT_LEFT, true))
	pv.add_child(UiKit.label("存档位置：user://saves/slot_1.json ~ slot_3.json ｜ 版本 %s" % str(state.cfg.get("version", "0.1.0")), 13, UiKit.MUTED, false, HORIZONTAL_ALIGNMENT_LEFT, true))
	var back_b := UiKit.button("返回", false, false, false, 180, 44, 18)
	back_b.pressed.connect(func(): sfx.click(); _settings_back(return_to))
	v.add_child(back_b)

# ------------------------------------------------------------ 地点 / 场景列表
func _do_rest() -> void:
	if int(state.state["period"]) > 2:
		toast(Loc.t("rest_too_late"))
		return
	var maxe := state.get_energy_max()
	if int(state.state["energy"]) >= maxe:
		toast("体力已经是满的，不用休息。")
		return
	state.state["energy"] = mini(maxe, int(state.state["energy"]) + 15)
	state.state["period"] = int(state.state["period"]) + 1
	sfx.click()
	toast(Loc.t("rest_done"))
	_autosave()
	if int(state.state["period"]) > 2:
		show_daily()
	else:
		show_hub()

func _card_pay_preview(card: Dictionary) -> String:
	if str(card.get("kind", "story")) != "work":
		return "剧情 / 练习，不给工资"
	var venue := str(card["venue"])
	var say_count := 0
	for b in card.get("beats", []):
		if b.get("type", "") == "say":
			say_count += 1
	var hi := state.calc_beat_pay(venue, "clear") * say_count
	var lo := state.calc_beat_pay(venue, "fuzzy") * say_count
	return "预计 ¥%d–¥%d（清晰拿满）" % [lo, hi]

func _build_venue_card(card: Dictionary) -> PanelContainer:
	var is_work := str(card.get("kind", "story")) == "work"
	var col := UiKit.RED if is_work else UiKit.TEAL
	var panel := UiKit.panel(Color(255, 250, 240, 0.96), Color("#d2c0a5"), 14, 14, true)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var h := UiKit.hbox(14)
	panel.add_child(h)
	var cv := UiKit.vbox(4)
	cv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(cv)
	var top := UiKit.hbox(8)
	top.add_child(UiKit.label(str(card.get("title", "")), 21, UiKit.INK, true, HORIZONTAL_ALIGNMENT_LEFT, false))
	top.add_child(UiKit.label(str(card.get("title_en", "")), 14, UiKit.MUTED, false, HORIZONTAL_ALIGNMENT_LEFT, false))
	top.add_child(UiKit.spacer())
	top.add_child(UiKit.pill(Loc.t("work_card") if is_work else Loc.t("story_practice"), col, UiKit.WHITE, 12))
	cv.add_child(top)
	cv.add_child(UiKit.label(str(card.get("summary", "")), 15, UiKit.INK, false, HORIZONTAL_ALIGNMENT_LEFT, true))
	var meta := []
	var say_n := 0
	for b in card.get("beats", []):
		if b.get("type", "") == "say":
			say_n += 1
	meta.append("%d 拍 · %d 句判定" % [card.get("beats", []).size(), say_n])
	meta.append("体力 -%d" % state.energy_cost_for(card))
	meta.append(_card_pay_preview(card))
	if bool(card.get("repeatable", false)):
		meta.append("可重复")
	cv.add_child(UiKit.label(" ｜ ".join(meta), 13, col.darkened(0.15), false, HORIZONTAL_ALIGNMENT_LEFT, true))
	var right := UiKit.vbox(6)
	right.alignment = BoxContainer.ALIGNMENT_CENTER
	var b := UiKit.button(Loc.t("start_card"), is_work, false, false, 140, 46, 18)
	b.pressed.connect(func(): _start_card(str(card["id"])))
	right.add_child(b)
	h.add_child(right)
	return panel

func show_venue(venue_id: String) -> void:
	current_screen = "venue"
	has_active_game = true
	var loc := ContentDB.location(venue_id)
	_set_bg(venue_id)
	var root := _new_screen()
	var shade := ColorRect.new()
	shade.color = Color(20, 16, 14, 0.26)
	root.add_child(shade)
	UiKit.full_rect(shade)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var margin := MarginContainer.new()
	root.add_child(margin)
	UiKit.full_rect(margin)
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 16)
	var v := UiKit.vbox(10)
	margin.add_child(v)
	var access := state.get_venue_access(venue_id)
	# 顶栏（深色，保证压在背景上可读）
	var top_panel := PanelContainer.new()
	top_panel.add_theme_stylebox_override("panel", UiKit.stylebox(Color(30, 25, 22, 0.9), Color("#d9a441"), 14, 1, 14, true))
	var top_h := UiKit.hbox(12)
	top_panel.add_child(top_h)
	var back_b := UiKit.button("← " + Loc.t("map"), false, false, false, 110, 42, 17)
	back_b.pressed.connect(func(): sfx.click(); show_map())
	top_h.add_child(back_b)
	var title_v := UiKit.vbox(1)
	title_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_v.add_child(UiKit.label("%s · %s" % [str(loc.get("name", venue_id)), str(loc.get("district", ""))], 26, UiKit.WHITE, true, HORIZONTAL_ALIGNMENT_LEFT, false))
	title_v.add_child(UiKit.label("距离 %.1f km ｜ %s ｜ %s" % [float(loc.get("distance", 0.0)), _kind_label(str(loc.get("kind", ""))), str(loc.get("desc", ""))], 13, Color("#e3d1b5"), false, HORIZONTAL_ALIGNMENT_LEFT, true))
	top_h.add_child(title_v)
	top_h.add_child(UiKit.pill("%s · %s" % [state.period_name(), state.weekday_label()], Color("#f0e2ca"), UiKit.INK, 13))
	top_h.add_child(UiKit.pill(state.format_money(state.state["cash"]), Color("#d9efe5"), UiKit.TEAL, 13))
	top_h.add_child(UiKit.pill("体力 %d/%d" % [int(state.state["energy"]), int(state.state["energy_max"])], Color("#f7e0d8"), UiKit.RED_DARK, 13))
	v.add_child(top_panel)
	if not access.get("ok", false):
		var warn := UiKit.panel(Color("#f7e0d8"), UiKit.RED, 12, 12, false)
		warn.add_child(UiKit.label(str(access.get("reason", "")), 17, UiKit.RED_DARK, false, HORIZONTAL_ALIGNMENT_LEFT, true))
		v.add_child(warn)
	# 在场人物条
	var present := state.get_present_characters(venue_id)
	var pr_panel := UiKit.panel(Color(30, 25, 22, 0.82), Color("#6f5b4f"), 12, 10, false)
	var pr_h := UiKit.hbox(8)
	pr_panel.add_child(pr_h)
	pr_h.add_child(UiKit.label(Loc.t("present_here") + "：", 14, Color("#e3d1b5"), false, HORIZONTAL_ALIGNMENT_LEFT, false))
	if present.is_empty():
		pr_h.add_child(UiKit.label("现在没有熟人在场", 14, Color("#bfae9c"), false, HORIZONTAL_ALIGNMENT_LEFT, false))
	else:
		for ch_id in present:
			var ch := ContentDB.character(str(ch_id))
			pr_h.add_child(UiKit.pill(str(ch.get("name", ch_id)) + " · " + str(ch.get("role", "")), Color(str(ch.get("color", "#c98b5e"))), UiKit.WHITE, 12))
	v.add_child(pr_panel)
	# 打工提示
	if str(loc.get("kind", "")) == "work":
		var cw := state.can_work_at(venue_id)
		var info_panel := UiKit.panel(Color(255, 250, 240, 0.95), Color("#d2c0a5"), 14, 12, true)
		var iv := UiKit.vbox(4)
		info_panel.add_child(iv)
		var skill_n := int(state.state["skill"].get(venue_id, 0))
		var prof_txt := state.get_skill_tier_label(skill_n)
		var aff_note := ""
		if venue_id == "cafe":
			aff_note = " ｜ 方姐好感 %d（%s）" % [int(state.state["affinity"].get("fang", 0)), ("高好感 +10%" if int(state.state["affinity"].get("fang", 0)) >= 60 else ("低好感 -10%" if int(state.state["affinity"].get("fang", 0)) < 20 else "无修正"))]
		iv.add_child(UiKit.label("本店基础价 ¥%d/单 ｜ 熟练度 %d（%s）%s" % [int(loc.get("base_price", 0)), skill_n, prof_txt, aff_note], 15, UiKit.INK, true, HORIZONTAL_ALIGNMENT_LEFT, true))
		if not cw.get("ok", false):
			iv.add_child(UiKit.label(str(cw.get("reason", "")), 14, UiKit.RED_DARK, false, HORIZONTAL_ALIGNMENT_LEFT, true))
		elif int(state.state["energy"]) < int(state.cfg.get("energy_cost_per_order", 22)):
			iv.add_child(UiKit.label("体力不足，先结束今天或去医院/休息恢复。", 14, UiKit.RED_DARK, false, HORIZONTAL_ALIGNMENT_LEFT, true))
		v.add_child(info_panel)
	# 标题条
	var head := UiKit.hbox(10)
	head.add_child(UiKit.label(Loc.t("available_cards"), 21, UiKit.WHITE, true, HORIZONTAL_ALIGNMENT_LEFT, false))
	head.add_child(UiKit.spacer())
	head.add_child(UiKit.label("点击“开始场景”进入一拍一拍对话", 13, Color("#f3e8d5"), false, HORIZONTAL_ALIGNMENT_RIGHT, false))
	v.add_child(head)
	var cards := state.get_available_cards(venue_id)
	if cards.is_empty():
		var empty_panel := UiKit.panel(Color(255, 250, 240, 0.96), Color("#d2c0a5"), 14, 18, true)
		empty_panel.add_child(UiKit.label(Loc.t("no_cards"), 18, UiKit.INK, false, HORIZONTAL_ALIGNMENT_LEFT, true))
		v.add_child(empty_panel)
	else:
		var scroll := ScrollContainer.new()
		scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
		v.add_child(scroll)
		var list := UiKit.vbox(9)
		list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.add_child(list)
		for c in cards:
			list.add_child(_build_venue_card(c))
	if venue_id == "home":
		var rest_panel := UiKit.panel(Color(255, 250, 240, 0.95), Color("#d2c0a5"), 14, 12, true)
		var rh := UiKit.hbox(12)
		rest_panel.add_child(rh)
		var rl := UiKit.label(Loc.t("rest_action"), 15, UiKit.INK, false, HORIZONTAL_ALIGNMENT_LEFT, true)
		rl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rh.add_child(rl)
		var rb := UiKit.button("歇一会儿", false, false, false, 130, 40, 16)
		rb.pressed.connect(func(): _do_rest())
		rh.add_child(rb)
		v.add_child(rest_panel)
	v.add_child(UiKit.label("提示：离开地点不消耗时段；只有开始场景或休息才会消耗本时段。", 13, Color("#f3e8d5"), false, HORIZONTAL_ALIGNMENT_LEFT, true))

# ------------------------------------------------------------ 场景（一拍一拍）
func _start_card(card_id: String) -> void:
	var res := state.begin_card(card_id)
	if not res.get("ok", false):
		sfx.deny()
		toast(str(res.get("reason", "现在不能开始")))
		return
	var card: Dictionary = res["card"]
	var effects := state.get_effects()
	var beats := []
	var pack: Dictionary = res.get("pack", {})
	if not pack.is_empty():
		beats.append({
			"type": "narrate", "pack": true,
			"speaker": str(pack.get("speaker", "customer")),
			"speaker_name": str(pack.get("speaker_name", "")),
			"speaker_name_en": str(pack.get("speaker_name_en", "")),
			"speaker_color": str(pack.get("speaker_color", "#b07a62")),
			"npc_en": str(pack.get("en", "")), "npc_zh": str(pack.get("zh", "")),
		})
	var skipped_chores := 0
	for b in card.get("beats", []):
		if str(b.get("type", "")) == "chore" and bool(effects["skip_chores"]):
			skipped_chores += 1
			continue
		beats.append(b.duplicate(true))
	if skipped_chores > 0:
		state.record_daily_effect("点单速记板：本单自动跳过 %d 个杂务拍" % skipped_chores)
	if int(effects["extra_free_retries"]) > 0:
		state.record_daily_effect("词卡口袋本：本单免费重录次数 +1")
	var say_total := 0
	for b in beats:
		if str(b.get("type", "")) == "say":
			say_total += 1
	scene = {
		"card_id": card_id, "card": card, "venue": str(card["venue"]),
		"is_story": str(card.get("kind", "story")) != "work",
		"beats": beats, "idx": 0, "beat_locked": false, "current_result": {},
		"options": [], "free_retries_allowed": 1 + int(effects["extra_free_retries"]),
		"free_retries_used": 0, "retries_total": 0, "retry_energy": 0,
		"pay_total": 0, "skill_total": 0, "say_total": say_total,
		"energy_cost": int(res.get("energy_cost", 0)), "skipped_chores": skipped_chores,
		"choice_done": false, "choice_result_text": "", "choice_option_text": "", "finished": false,
	}
	_enter_scene_beat(0)
	if not pack.is_empty():
		toast(Loc.t("story_pack_label") + "：" + str(pack.get("speaker_name", "")) + " — " + str(pack.get("zh", "")), 2.0)
	sfx.click()
	show_scene()

func _enter_scene_beat(index: int) -> void:
	scene["idx"] = index
	scene["beat_locked"] = false
	scene["current_result"] = {}
	scene["options"] = []
	var beats: Array = scene["beats"]
	if index >= 0 and index < beats.size():
		var b: Dictionary = beats[index]
		if str(b.get("type", "")) == "say":
			var opts: Array = b.get("options", []).duplicate()
			opts.shuffle()
			scene["options"] = opts

func _speaker_name(beat: Dictionary) -> String:
	if Loc.lang == "en":
		return str(beat.get("speaker_name_en", beat.get("speaker_name", "")))
	return str(beat.get("speaker_name", ""))

func _speaker_color(beat: Dictionary) -> Color:
	return Color(str(beat.get("speaker_color", "#b07a62")))

func _silhouette_color(char_id: String) -> Color:
	var c := ContentDB.character(char_id)
	if not c.is_empty():
		return Color(str(c.get("color", "#b07a62")))
	return Color("#b07a62")

func _add_silhouette(layer: Control, char_id: String, color: Color, dimmed: bool, pos: Vector2, sz: Vector2) -> void:
	var sil := CharacterSilhouette.new()
	sil.set_character(char_id, color, dimmed, false)
	layer.add_child(sil)
	sil.position = pos
	sil.size = sz

func _scene_silhouette_layer(root: Control, card: Dictionary, beat: Dictionary) -> void:
	var layer := Control.new()
	root.add_child(layer)
	UiKit.full_rect(layer)
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var card_chars: Array = card.get("characters", []).duplicate()
	var active_id := ""
	var active_color := Color("#b07a62")
	if not beat.is_empty() and str(beat.get("speaker", "")) != "narrator" and str(beat.get("speaker", "")) != "":
		active_id = str(beat.get("speaker", ""))
		active_color = _speaker_color(beat)
	var others := []
	for cid in card_chars:
		var sid := str(cid)
		if sid != active_id and sid != "narrator" and not others.has(sid):
			others.append(sid)
	if active_id == "":
		# 旁白/结尾：展示卡内最多两个人物，全部压暗
		for i in range(mini(2, others.size())):
			var cid := str(others[i])
			if i == 0:
				_add_silhouette(layer, cid, _silhouette_color(cid), true, Vector2(100, 140), Vector2(230, 330))
			else:
				_add_silhouette(layer, cid, _silhouette_color(cid), true, Vector2(760, 130), Vector2(240, 340))
	else:
		var other_id := ""
		for cid in others:
			if str(cid) != active_id:
				other_id = str(cid)
				break
		if other_id != "":
			_add_silhouette(layer, other_id, _silhouette_color(other_id), true, Vector2(100, 140), Vector2(230, 330))
		_add_silhouette(layer, active_id, active_color, false, Vector2(750, 110), Vector2(250, 360))

func _scene_top_bar(card: Dictionary, venue: Dictionary) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiKit.stylebox(Color(30, 25, 22, 0.88), Color("#6f5b4f"), 14, 1, 12, true))
	var h := UiKit.hbox(10)
	p.add_child(h)
	h.add_child(UiKit.label("%s · %s" % [str(venue.get("name", "")), state.period_name()], 19, UiKit.WHITE, true, HORIZONTAL_ALIGNMENT_LEFT, false))
	h.add_child(UiKit.pill(str(card.get("title", "")), Color("#d9a441"), UiKit.INK, 13))
	h.add_child(UiKit.spacer())
	if scene.get("idx", 0) >= scene.get("beats", []).size():
		h.add_child(UiKit.pill("结尾", Color("#f0e2ca"), UiKit.INK, 13))
	else:
		h.add_child(UiKit.pill(Loc.tf("beat", [int(scene["idx"]) + 1, scene["beats"].size()]), Color("#f0e2ca"), UiKit.INK, 13))
	h.add_child(UiKit.pill(state.format_money(state.state["cash"]), Color("#d9efe5"), UiKit.TEAL, 13))
	h.add_child(UiKit.pill("体力 %d/%d" % [int(state.state["energy"]), int(state.state["energy_max"])], Color("#f7e0d8"), UiKit.RED_DARK, 13))
	return p

func _scene_dialog_panel() -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiKit.stylebox(Color("#1c1714f2"), Color("#d9a441"), 18, 1, 22, true))
	return p

func _big_option_button(text: String, primary: bool = false) -> Button:
	var b := UiKit.button(text, primary, false, false, 0, 46, 17)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return b

func _retry_state_text() -> String:
	var left := int(scene["free_retries_allowed"]) - int(scene["free_retries_used"])
	if left > 0:
		return Loc.tf("retry", [left])
	if int(state.state["energy"]) < 3:
		return "重录（体力不足）"
	return Loc.t("retry_cost")

func _can_retry() -> bool:
	if int(scene["retries_total"]) >= 5:
		return false
	var left := int(scene["free_retries_allowed"]) - int(scene["free_retries_used"])
	if left > 0:
		return true
	return int(state.state["energy"]) >= 3

func _scene_next_text() -> String:
	var idx := int(scene["idx"])
	var beats: Array = scene["beats"]
	var card: Dictionary = scene["card"]
	if idx >= beats.size() - 1 and not card.get("choices", []).is_empty():
		return "继续"
	if idx >= beats.size() - 1:
		return Loc.t("finish_story") if bool(scene["is_story"]) else Loc.t("finish_card")
	return Loc.t("next_beat")

func _scene_retry() -> void:
	if int(scene["retries_total"]) >= 5:
		sfx.deny()
		toast("每单最多重录 5 次。")
		return
	var left := int(scene["free_retries_allowed"]) - int(scene["free_retries_used"])
	if left > 0:
		scene["free_retries_used"] = int(scene["free_retries_used"]) + 1
	else:
		if int(state.state["energy"]) < 3:
			sfx.deny()
			toast("体力不足，无法重录。")
			return
		state.state["energy"] = int(state.state["energy"]) - 3
		scene["retry_energy"] = int(scene["retry_energy"]) + 3
		state.record_daily_effect("重录：体力 -3")
	scene["retries_total"] = int(scene["retries_total"]) + 1
	scene["beat_locked"] = false
	scene["current_result"] = {}
	sfx.click()
	show_scene()

func _scene_advance() -> void:
	var idx := int(scene["idx"])
	var beats: Array = scene["beats"]
	var card: Dictionary = scene["card"]
	if idx + 1 >= beats.size():
		if not card.get("choices", []).is_empty() and not bool(scene.get("choice_done", false)):
			scene["idx"] = beats.size()
			scene["beat_locked"] = false
			scene["current_result"] = {}
			scene["options"] = []
			sfx.click()
			show_scene()
			return
		_finish_scene_card()
		return
	sfx.click()
	_enter_scene_beat(idx + 1)
	show_scene()

func _on_say_submit(text: String) -> void:
	if text.strip_edges() == "":
		toast("请输入英文句子再提交。")
		return
	var beat: Dictionary = scene["beats"][int(scene["idx"])]
	var result := state.judge_answer(str(beat["target_en"]), text)
	_apply_judged_result(result)

func _on_say_option(selected: String) -> void:
	var beat: Dictionary = scene["beats"][int(scene["idx"])]
	var result := state.judge_choice_answer(selected, str(beat["target_en"]))
	_apply_judged_result(result)

func _apply_judged_result(result: Dictionary) -> void:
	var card_id := str(scene["card_id"])
	var award := state.award_beat(card_id, str(result.get("tier", "fail")))
	result["pay"] = int(award.get("pay", 0))
	result["skill_gain"] = int(award.get("skill_gain", 0))
	result["skill_capped"] = bool(award.get("skill_capped", false))
	scene["beat_locked"] = true
	scene["current_result"] = result
	scene["pay_total"] = int(scene["pay_total"]) + int(result["pay"])
	scene["skill_total"] = int(scene["skill_total"]) + int(result["skill_gain"])
	sfx.result(str(result.get("tier", "fail")))
	if bool(state.state["settings"].get("vibration", true)):
		Input.vibrate_handheld(20 if str(result.get("tier", "")) == "clear" else 40)
	show_scene()

func _on_story_choice(option_index: int) -> void:
	var opt := state.apply_choice(str(scene["card_id"]), option_index)
	if opt.is_empty():
		return
	scene["choice_done"] = true
	scene["choice_result_text"] = str(opt.get("result", ""))
	scene["choice_option_text"] = str(opt.get("text", ""))
	sfx.click()
	show_scene()

func _finish_scene_card() -> void:
	if bool(scene.get("finished", false)):
		return
	scene["finished"] = true
	var card: Dictionary = scene["card"]
	var gains := state.complete_card(str(scene["card_id"]))
	var worked_period := int(state.state["period"])
	var worked_period_label := state.period_name_for(worked_period)
	state.state["period"] = worked_period + 1
	scene_result = {
		"card_id": scene["card_id"], "card": card, "venue": scene["venue"],
		"is_story": scene["is_story"], "say_total": int(scene["say_total"]),
		"pay_total": int(scene["pay_total"]), "skill_total": int(scene["skill_total"]),
		"energy_cost": int(scene["energy_cost"]), "retry_energy": int(scene["retry_energy"]),
		"skipped_chores": int(scene["skipped_chores"]), "gains": gains,
		"choice_result_text": str(scene.get("choice_result_text", "")),
		"choice_option_text": str(scene.get("choice_option_text", "")),
		"worked_period": worked_period, "worked_period_label": worked_period_label,
	}
	_autosave()
	sfx.day_end()
	show_single_result()

func _render_scene_dialog() -> PanelContainer:
	var panel := _scene_dialog_panel()
	var v := UiKit.vbox(10)
	panel.add_child(v)
	var beats: Array = scene["beats"]
	var idx := int(scene["idx"])
	var card: Dictionary = scene["card"]
	if idx >= beats.size():
		# 选择分支 / 结尾
		var choices: Array = card.get("choices", [])
		if choices.is_empty():
			v.add_child(UiKit.label("这一场结束了。", 20, UiKit.WHITE, false, HORIZONTAL_ALIGNMENT_LEFT, true))
			var b := UiKit.button(Loc.t("finish_story") if bool(scene["is_story"]) else Loc.t("finish_card"), true, false, false, 200, 48, 19)
			b.pressed.connect(func(): sfx.click(); _finish_scene_card())
			v.add_child(b)
			return panel
		var ch0: Dictionary = choices[0]
		v.add_child(UiKit.label(str(ch0.get("prompt", "")), 22, UiKit.WHITE, true, HORIZONTAL_ALIGNMENT_LEFT, true))
		if Loc.lang == "en" and ch0.has("prompt_en"):
			v.add_child(UiKit.label(str(ch0.get("prompt_en", "")), 14, Color("#d8c7ad"), false, HORIZONTAL_ALIGNMENT_LEFT, true))
		if bool(scene.get("choice_done", false)):
			v.add_child(UiKit.label("你选择了：%s" % str(scene.get("choice_option_text", "")), 15, Color("#d9a441"), true, HORIZONTAL_ALIGNMENT_LEFT, true))
			v.add_child(UiKit.label(str(scene.get("choice_result_text", "")), 19, UiKit.WHITE, true, HORIZONTAL_ALIGNMENT_LEFT, true))
			var fb := UiKit.button(Loc.t("finish_story") if bool(scene["is_story"]) else Loc.t("finish_card"), true, false, false, 220, 48, 19)
			fb.pressed.connect(func(): sfx.click(); _finish_scene_card())
			v.add_child(fb)
		else:
			var opts: Array = ch0.get("options", [])
			for i in range(opts.size()):
				var opt: Dictionary = opts[i]
				var txt := "%d. %s" % [i + 1, str(opt.get("text", ""))]
				if Loc.lang == "en" and opt.has("text_en"):
					txt = "%d. %s" % [i + 1, str(opt.get("text_en", ""))]
				var b := _big_option_button(txt, i == 0)
				b.pressed.connect(func(): _on_story_choice(i))
				v.add_child(b)
		return panel
	var beat: Dictionary = beats[idx]
	var is_locked := bool(scene["beat_locked"])
	var header := UiKit.hbox(10)
	header.add_child(UiKit.pill(_speaker_name(beat), _speaker_color(beat), UiKit.WHITE, 14))
	if bool(beat.get("pack", false)):
		header.add_child(UiKit.pill(Loc.t("story_pack_label"), Color("#3d6b6b"), UiKit.WHITE, 12))
	if str(beat.get("type", "")) == "chore":
		header.add_child(UiKit.pill("杂务拍", Color("#8a5a3c"), UiKit.WHITE, 12))
	elif str(beat.get("type", "")) == "narrate":
		header.add_child(UiKit.pill("旁白", Color("#6d7480"), UiKit.WHITE, 12))
	header.add_child(UiKit.spacer())
	header.add_child(UiKit.label(str(card.get("title", "")), 14, Color("#d9a441"), false, HORIZONTAL_ALIGNMENT_RIGHT, false))
	v.add_child(header)
	# NPC 英中台词
	var npc_en := str(beat.get("npc_en", ""))
	var npc_zh := str(beat.get("npc_zh", ""))
	if npc_en != "":
		v.add_child(UiKit.label(npc_en, 26, UiKit.WHITE, true, HORIZONTAL_ALIGNMENT_LEFT, true))
	if npc_zh != "" and npc_zh != npc_en:
		v.add_child(UiKit.label(npc_zh, 16, Color("#e3d1b5"), false, HORIZONTAL_ALIGNMENT_LEFT, true))
	# 杂务 / 旁白
	if str(beat.get("type", "")) in ["chore", "narrate"]:
		var continue_b := UiKit.button(Loc.t("continue"), true, false, false, 180, 46, 19)
		continue_b.pressed.connect(func(): sfx.click(); _scene_advance())
		v.add_child(continue_b)
		return panel
	# 判定拍
	var target_en := str(beat.get("target_en", ""))
	var target_zh := str(beat.get("target_zh", ""))
	var difficulty := str(state.state["difficulty"])
	if not is_locked:
		if difficulty == "choice":
			v.add_child(UiKit.label("选一句最合适的回答：", 14, Color("#d9a441"), true, HORIZONTAL_ALIGNMENT_LEFT, false))
			var opts: Array = scene.get("options", [])
			for i in range(opts.size()):
				var b := _big_option_button("%s. %s" % [char(65 + i), str(opts[i])], false)
				b.pressed.connect(func(): _on_say_option(str(opts[i])))
				v.add_child(b)
		else:
			var target_panel := PanelContainer.new()
			target_panel.add_theme_stylebox_override("panel", UiKit.stylebox(Color("#2b2420"), Color("#d9a441"), 10, 1, 12, false))
			var th := UiKit.hbox(10)
			target_panel.add_child(th)
			var bar := ColorRect.new()
			bar.color = UiKit.GOLD
			bar.custom_minimum_size = Vector2(4, 0)
			bar.size_flags_vertical = Control.SIZE_EXPAND_FILL
			th.add_child(bar)
			var tv := UiKit.vbox(4)
			tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			th.add_child(tv)
			if difficulty == "read":
				tv.add_child(UiKit.label(Loc.t("you_say"), 13, UiKit.GOLD, true, HORIZONTAL_ALIGNMENT_LEFT, false))
				tv.add_child(UiKit.label(target_en, 24, UiKit.WHITE, true, HORIZONTAL_ALIGNMENT_LEFT, true))
				tv.add_child(UiKit.label(target_zh, 15, Color("#e3d1b5"), false, HORIZONTAL_ALIGNMENT_LEFT, true))
			else:
				tv.add_child(UiKit.label(Loc.t("you_say_zh"), 13, UiKit.GOLD, true, HORIZONTAL_ALIGNMENT_LEFT, false))
				tv.add_child(UiKit.label(target_zh, 23, UiKit.WHITE, true, HORIZONTAL_ALIGNMENT_LEFT, true))
				tv.add_child(UiKit.label("只给中文，自己组织英文；提交后显示目标句。", 13, Color("#bfae9c"), false, HORIZONTAL_ALIGNMENT_LEFT, true))
			v.add_child(target_panel)
			var input_row := UiKit.hbox(10)
			var le := LineEdit.new()
			le.placeholder_text = Loc.t("your_answer")
			le.custom_minimum_size = Vector2(0, 48)
			le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			le.add_theme_font_size_override("font_size", 21)
			le.text_submitted.connect(_on_say_submit)
			input_row.add_child(le)
			var submit := UiKit.button(Loc.t("submit"), true, false, false, 140, 48, 19)
			submit.pressed.connect(func(): _on_say_submit(le.text))
			input_row.add_child(submit)
			v.add_child(input_row)
			le.grab_focus.call_deferred()
	else:
		var result: Dictionary = scene["current_result"]
		var tier := str(result.get("tier", "fail"))
		var tier_col := Color("#9fd08a") if tier == "clear" else (UiKit.GOLD if tier == "basic" else (Color("#e5a35c") if tier == "fuzzy" else Color("#e57a66")))
		var res_row := UiKit.hbox(10)
		res_row.add_child(UiKit.label(Judge.tier_display_i18n(tier), 28, tier_col, true, HORIZONTAL_ALIGNMENT_LEFT, false))
		res_row.add_child(UiKit.spacer())
		if not bool(scene["is_story"]):
			res_row.add_child(UiKit.label(Loc.tf("pay_this_beat", [int(result.get("pay", 0))]), 21, UiKit.WHITE, true, HORIZONTAL_ALIGNMENT_RIGHT, false))
			if int(result.get("skill_gain", 0)) > 0:
				res_row.add_child(UiKit.label(Loc.tf("skill_gain", [int(result.get("skill_gain", 0))]), 16, Color("#b9d9a8"), false, HORIZONTAL_ALIGNMENT_RIGHT, false))
			elif str(state.state["difficulty"]) == "choice":
				res_row.add_child(UiKit.label(Loc.t("skill_zero_choice"), 13, Color("#bfae9c"), false, HORIZONTAL_ALIGNMENT_RIGHT, false))
		else:
			res_row.add_child(UiKit.label(Loc.t("skip_story_pay"), 16, Color("#d8c7ad"), false, HORIZONTAL_ALIGNMENT_RIGHT, false))
		v.add_child(res_row)
		var meta := Loc.tf("judge_meta", [float(result.get("gate_sim", 0.0)), float(result.get("raw_score", 0.0)), float(result.get("coverage", 0.0)), float(result.get("order", 0.0)), float(result.get("fluency", 0.0))])
		v.add_child(UiKit.label(meta, 13, Color("#c9b9a4"), false, HORIZONTAL_ALIGNMENT_LEFT, true))
		if difficulty == "choice":
			v.add_child(UiKit.label("你选了：%s" % str(result.get("player_text", "")), 14, Color("#e3d1b5"), false, HORIZONTAL_ALIGNMENT_LEFT, true))
		# 提交后展示目标句（背诵档尤其需要）
		var reveal := target_en
		if target_zh != "":
			reveal += " ｜ " + target_zh
		v.add_child(UiKit.label("目标句：" + reveal, 15, Color("#f3e8d5"), true, HORIZONTAL_ALIGNMENT_LEFT, true))
		if tier == "fail":
			var miss: Array = result.get("missing_words", [])
			if not miss.is_empty():
				v.add_child(UiKit.label(Loc.tf("missing_words", [", ".join(miss)]), 14, Color("#f0b6a6"), false, HORIZONTAL_ALIGNMENT_LEFT, true))
			if int(scene["retries_total"]) < 5:
				v.add_child(UiKit.label("首次重录免费；之后每次 -3 体力；每单最多 5 次。", 13, Color("#c9b9a4"), false, HORIZONTAL_ALIGNMENT_LEFT, true))
			else:
				v.add_child(UiKit.label("本单重录次数已用完。", 13, Color("#f0b6a6"), false, HORIZONTAL_ALIGNMENT_LEFT, true))
		var btn_row := UiKit.hbox(10)
		if tier == "fail" and _can_retry():
			var rb := UiKit.button(_retry_state_text(), false, false, false, 220, 46, 17)
			rb.pressed.connect(func(): _scene_retry())
			btn_row.add_child(rb)
		var next_b := UiKit.button(_scene_next_text(), true, false, false, 200, 46, 19)
		next_b.pressed.connect(func(): sfx.click(); _scene_advance())
		btn_row.add_child(next_b)
		btn_row.add_child(UiKit.spacer())
		if tier == "clear":
			btn_row.add_child(UiKit.label(Loc.t("result_clear"), 14, Color("#9fd08a"), false, HORIZONTAL_ALIGNMENT_RIGHT, false))
		elif tier == "basic":
			btn_row.add_child(UiKit.label(Loc.t("result_basic"), 14, UiKit.GOLD, false, HORIZONTAL_ALIGNMENT_RIGHT, false))
		elif tier == "fuzzy":
			btn_row.add_child(UiKit.label(Loc.t("result_fuzzy"), 14, Color("#e5a35c"), false, HORIZONTAL_ALIGNMENT_RIGHT, false))
		else:
			btn_row.add_child(UiKit.label(Loc.t("result_fail"), 14, Color("#e57a66"), false, HORIZONTAL_ALIGNMENT_RIGHT, false))
		v.add_child(btn_row)
	return panel

func show_scene() -> void:
	current_screen = "scene"
	has_active_game = true
	var card: Dictionary = scene["card"]
	var venue_id := str(scene["venue"])
	var venue := ContentDB.location(venue_id)
	_set_bg(venue_id)
	var root := _new_screen()
	var shade := ColorRect.new()
	shade.color = Color(18, 14, 12, 0.24)
	root.add_child(shade)
	UiKit.full_rect(shade)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var beats: Array = scene["beats"]
	var idx := int(scene["idx"])
	var cur_beat: Dictionary = {} if idx >= beats.size() else beats[idx]
	_scene_silhouette_layer(root, card, cur_beat)
	var margin := MarginContainer.new()
	root.add_child(margin)
	UiKit.full_rect(margin)
	margin.add_theme_constant_override("margin_left", 22)
	margin.add_theme_constant_override("margin_right", 22)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 16)
	var v := UiKit.vbox(10)
	margin.add_child(v)
	v.add_child(_scene_top_bar(card, venue))
	v.add_child(UiKit.spacer())
	v.add_child(_render_scene_dialog())

# ------------------------------------------------------------ 单末结算
func _leave_single_result() -> void:
	scene_result = {}
	scene = {}
	_autosave()
	if int(state.state["period"]) > 2:
		show_daily()
	else:
		show_hub()

func show_single_result() -> void:
	current_screen = "single_result"
	has_active_game = true
	var sr := scene_result
	var card: Dictionary = sr["card"]
	var venue := ContentDB.location(str(sr["venue"]))
	_set_bg(str(sr["venue"]))
	var root := _new_screen()
	var shade := ColorRect.new()
	shade.color = Color(18, 14, 12, 0.32)
	root.add_child(shade)
	UiKit.full_rect(shade)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var margin := MarginContainer.new()
	root.add_child(margin)
	UiKit.full_rect(margin)
	margin.add_theme_constant_override("margin_left", 110)
	margin.add_theme_constant_override("margin_right", 110)
	margin.add_theme_constant_override("margin_top", 42)
	margin.add_theme_constant_override("margin_bottom", 42)
	var v := UiKit.vbox(12)
	margin.add_child(v)
	v.add_child(UiKit.spacer())
	var panel := UiKit.panel(Color(255, 250, 240, 0.97), Color("#d2c0a5"), 20, 26, true)
	v.add_child(panel)
	var pv := UiKit.vbox(12)
	panel.add_child(pv)
	var eyebrow := Loc.t("single_settlement") + " · " + str(venue.get("name", sr["venue"])) + " · " + str(sr.get("worked_period_label", state.period_name()))
	pv.add_child(UiKit.label(eyebrow, 15, UiKit.RED, true, HORIZONTAL_ALIGNMENT_LEFT, false))
	var title_row := UiKit.hbox(10)
	title_row.add_child(UiKit.label(str(card.get("title", "")), 34, UiKit.INK, true, HORIZONTAL_ALIGNMENT_LEFT, false))
	title_row.add_child(UiKit.label(str(card.get("title_en", "")), 16, UiKit.MUTED, false, HORIZONTAL_ALIGNMENT_LEFT, false))
	pv.add_child(title_row)
	var is_story := bool(sr["is_story"])
	var total_energy := int(sr["energy_cost"]) + int(sr["retry_energy"])
	var hourly := 0
	if not is_story:
		hourly = int(round(float(sr["pay_total"]) / 0.5))
	var stats := UiKit.hbox(10)
	if is_story:
		stats.add_child(_mini_stat("场景类型", "剧情 / 练习"))
		stats.add_child(_mini_stat("判定拍数", "%d 拍" % int(sr["say_total"])))
		stats.add_child(_mini_stat("体力消耗", "%d" % total_energy))
		stats.add_child(_mini_stat("剩余体力", "%d/%d" % [int(state.state["energy"]), int(state.state["energy_max"])]))
	else:
		stats.add_child(_mini_stat(Loc.t("income"), state.format_money(sr["pay_total"])))
		stats.add_child(_mini_stat(Loc.t("proficiency"), "+%d" % int(sr["skill_total"])))
		stats.add_child(_mini_stat("折算时薪", state.format_money(hourly) + "/h"))
		stats.add_child(_mini_stat("体力消耗", "%d（剩 %d）" % [total_energy, int(state.state["energy"])]))
	pv.add_child(stats)
	var line := UiKit.label(Loc.tf("single_summary", [int(sr["say_total"]), int(sr["pay_total"]), int(sr["skill_total"])]), 17, UiKit.INK, false, HORIZONTAL_ALIGNMENT_LEFT, true)
	pv.add_child(line)
	if is_story:
		pv.add_child(UiKit.label("剧情练习不给工资，但会影响人物好感、解锁条件或支线开关。", 15, UiKit.MUTED, false, HORIZONTAL_ALIGNMENT_LEFT, true))
	if bool(state.state["difficulty"] == "choice") and not is_story:
		pv.add_child(UiKit.label(Loc.t("skill_zero_choice"), 14, UiKit.MUTED, false, HORIZONTAL_ALIGNMENT_LEFT, true))
	# 关系/升级/选择结果
	var gains: Dictionary = sr["gains"]
	var gain_texts := []
	for ch in gains.get("affinity", {}).keys():
		var c := ContentDB.character(str(ch))
		var d := int(gains["affinity"][ch])
		if d != 0:
			gain_texts.append("%s 好感 %+d" % [c.get("name", ch), d])
	if not gain_texts.is_empty():
		pv.add_child(UiKit.label("关系：" + "，".join(gain_texts), 15, UiKit.TEAL, true, HORIZONTAL_ALIGNMENT_LEFT, true))
	for g in gains.get("grants", []):
		var up := ContentDB.upgrade(str(g))
		pv.add_child(UiKit.label("获得升级：" + str(up.get("name", g)), 15, UiKit.GREEN.darkened(0.15), true, HORIZONTAL_ALIGNMENT_LEFT, true))
	if int(gains.get("energy", 0)) != 0:
		pv.add_child(UiKit.label("体力恢复 %+d" % int(gains["energy"]), 15, UiKit.TEAL, true, HORIZONTAL_ALIGNMENT_LEFT, true))
	if int(gains.get("cash_bonus", 0)) != 0:
		pv.add_child(UiKit.label("额外报酬 ¥%d" % int(gains["cash_bonus"]), 15, UiKit.TEAL, true, HORIZONTAL_ALIGNMENT_LEFT, true))
	if str(sr.get("choice_result_text", "")) != "":
		pv.add_child(UiKit.label("你的选择：" + str(sr["choice_result_text"]), 16, UiKit.RED_DARK, true, HORIZONTAL_ALIGNMENT_LEFT, true))
	if int(sr.get("skipped_chores", 0)) > 0:
		pv.add_child(UiKit.label("点单速记板：自动跳过 %d 个杂务拍。" % int(sr["skipped_chores"]), 14, UiKit.MUTED, false, HORIZONTAL_ALIGNMENT_LEFT, true))
	var effects: Array = state.state["daily"].get("effects", [])
	if not effects.is_empty():
		pv.add_child(UiKit.label("今日升级带来的可数动作：" + "；".join(effects), 14, UiKit.MUTED, false, HORIZONTAL_ALIGNMENT_LEFT, true))
	# 时段已在完成本单时推进；这里只显示接下来会去哪里
	var next_period := int(state.state["period"])
	if next_period > 2:
		pv.add_child(UiKit.label("三个时段都用完了，接下来进入日结。", 15, UiKit.GOLD_DARK, true, HORIZONTAL_ALIGNMENT_LEFT, true))
	else:
		pv.add_child(UiKit.label("下一个时段：%s" % state.period_name_for(next_period), 15, UiKit.GOLD_DARK, true, HORIZONTAL_ALIGNMENT_LEFT, true))
	var go := UiKit.button(Loc.t("continue"), true, false, false, 220, 50, 20)
	go.pressed.connect(func(): sfx.click(); _leave_single_result())
	pv.add_child(go)
	v.add_child(UiKit.spacer())

# ------------------------------------------------------------ 日结
func _skill_progress_lines() -> Array:
	var out := []
	var daily_gain: Dictionary = state.state["daily"].get("skill_gain", {})
	if daily_gain.is_empty():
		out.append("今天没有新增熟练度" + ("（只选档不累计）" if str(state.state["difficulty"]) == "choice" else ""))
		return out
	for vid in daily_gain.keys():
		var loc := ContentDB.location(str(vid))
		var total := int(state.state["skill"].get(str(vid), 0))
		var delta := int(daily_gain[vid])
		var next_t := state.get_next_skill_threshold(total)
		var next_txt := Loc.t("max_level") if next_t < 0 else (Loc.tf("next_threshold", [next_t - total]) + "（%d）" % next_t)
		out.append("%s +%d → 当前 %d（%s）· %s" % [loc.get("name", vid), delta, total, state.get_skill_tier_label(total), next_txt])
	return out

func _daily_button_text() -> String:
	if bool(state.state["in_arrears"]):
		return "结束这一天"
	if int(state.state["day"]) >= 30:
		return Loc.t("go_rent")
	return Loc.t("next_day")

func show_daily() -> void:
	current_screen = "daily"
	has_active_game = true
	_set_bg("home", 2)
	var report := state.get_daily_report()
	var root := _new_screen()
	var shade := ColorRect.new()
	shade.color = Color(18, 14, 12, 0.3)
	root.add_child(shade)
	UiKit.full_rect(shade)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var margin := MarginContainer.new()
	root.add_child(margin)
	UiKit.full_rect(margin)
	margin.add_theme_constant_override("margin_left", 100)
	margin.add_theme_constant_override("margin_right", 100)
	margin.add_theme_constant_override("margin_top", 28)
	margin.add_theme_constant_override("margin_bottom", 26)
	var v := UiKit.vbox(10)
	margin.add_child(v)
	v.add_child(_top_back_bar(Loc.t("daily_settlement"), Loc.tf("day_ended_prefix", [int(report["day"])]) + " · " + Loc.tf("month", [int(report["month"])]) + " · " + state.weekday_label(), func(): toast("日结后进入下一天或交房租。"), [
		UiKit.pill(Loc.t("cash") + " " + state.format_money(state.state["cash"]), Color("#d9efe5"), UiKit.TEAL, 14),
		UiKit.pill("体力 %d/%d" % [int(state.state["energy"]), int(state.state["energy_max"])], Color("#f7e0d8"), UiKit.RED_DARK, 14),
	]))
	var panel := UiKit.panel(Color(255, 250, 240, 0.97), Color("#d2c0a5"), 18, 22, true)
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(panel)
	var pv := UiKit.vbox(11)
	panel.add_child(pv)
	pv.add_child(UiKit.label(Loc.t("daily_settlement") + " · " + Loc.tf("day", [int(report["day"])]), 30, UiKit.INK, true, HORIZONTAL_ALIGNMENT_LEFT, false))
	var stats := UiKit.hbox(10)
	stats.add_child(_mini_stat(Loc.t("today_income"), state.format_money(report["income"])))
	stats.add_child(_mini_stat(Loc.t("hourly_wage"), state.format_money(report["hourly"]) + "/h"))
	stats.add_child(_mini_stat(Loc.t("orders"), "%d 单" % int(report["orders"])))
	stats.add_child(_mini_stat("剧情场景", "%d 段" % int(report["story_count"])))
	pv.add_child(stats)
	pv.add_child(UiKit.label(Loc.tf("daily_summary", [int(report["income"]), int(report["orders"]), int(report["work_minutes"])]) + " " + Loc.tf("daily_story_summary", [int(report["story_count"])]), 17, UiKit.INK, false, HORIZONTAL_ALIGNMENT_LEFT, true))
	pv.add_child(UiKit.label(Loc.t("hourly_note"), 13, UiKit.MUTED, false, HORIZONTAL_ALIGNMENT_LEFT, true))
	pv.add_child(UiKit.hsep())
	pv.add_child(UiKit.label("熟练度进度", 16, UiKit.INK, true, HORIZONTAL_ALIGNMENT_LEFT, false))
	for ln in _skill_progress_lines():
		pv.add_child(UiKit.label("· " + str(ln), 14, UiKit.INK, false, HORIZONTAL_ALIGNMENT_LEFT, true))
	pv.add_child(UiKit.hsep())
	var effects: Array = report["effects"]
	pv.add_child(UiKit.label(Loc.t("effects_today"), 16, UiKit.INK, true, HORIZONTAL_ALIGNMENT_LEFT, false))
	if effects.is_empty():
		pv.add_child(UiKit.label("· " + Loc.t("no_effects"), 14, UiKit.MUTED, false, HORIZONTAL_ALIGNMENT_LEFT, true))
	else:
		for e in effects:
			pv.add_child(UiKit.label("· " + str(e), 14, UiKit.TEAL, false, HORIZONTAL_ALIGNMENT_LEFT, true))
	if bool(state.state["in_arrears"]):
		pv.add_child(UiKit.label(Loc.tf("arrears_warning", [int(state.state["arrears_left"])]), 15, UiKit.RED_DARK, true, HORIZONTAL_ALIGNMENT_LEFT, true))
	elif int(state.state["day"]) >= 30:
		pv.add_child(UiKit.label(Loc.t("rent_warning_30"), 15, UiKit.GOLD_DARK, true, HORIZONTAL_ALIGNMENT_LEFT, true))
	var btn_row := UiKit.hbox(12)
	btn_row.add_child(UiKit.spacer())
	var go := UiKit.button(_daily_button_text(), true, false, false, 240, 50, 20)
	go.pressed.connect(func(): sfx.click(); _on_daily_continue())
	btn_row.add_child(go)
	pv.add_child(btn_row)
	_autosave()

func _on_daily_continue() -> void:
	var res := state.end_day_advance()
	var mode := str(res.get("mode", "next_day"))
	if mode == "rent":
		show_rent()
	elif mode == "bankrupt":
		_autosave()
		show_ending(ContentDB.ending("bankrupt"), null, true)
	else:
		_autosave()
		if res.get("in_arrears", false):
			toast("欠租中：还剩 %d 天缓冲。" % int(res.get("arrears_left", 0)))
		show_hub()

# ------------------------------------------------------------ 交房租
func show_rent() -> void:
	current_screen = "rent"
	has_active_game = true
	_set_bg("home", 2)
	var rent := int(state.state["rent_due"])
	var cash := int(state.state["cash"])
	var shortfall := maxi(0, rent - cash)
	var buffer := state.get_rent_buffer_days()
	var zhou_aff := int(state.state["affinity"].get("zhou", 0))
	var root := _new_screen()
	var shade := ColorRect.new()
	shade.color = Color(18, 14, 12, 0.34)
	root.add_child(shade)
	UiKit.full_rect(shade)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var margin := MarginContainer.new()
	root.add_child(margin)
	UiKit.full_rect(margin)
	margin.add_theme_constant_override("margin_left", 150)
	margin.add_theme_constant_override("margin_right", 150)
	margin.add_theme_constant_override("margin_top", 42)
	margin.add_theme_constant_override("margin_bottom", 42)
	var v := UiKit.vbox(12)
	margin.add_child(v)
	v.add_child(UiKit.spacer())
	var panel := UiKit.panel(Color(255, 250, 240, 0.98), Color("#d2c0a5"), 22, 28, true)
	v.add_child(panel)
	var pv := UiKit.vbox(12)
	panel.add_child(pv)
	pv.add_child(UiKit.label(Loc.t("rent_title"), 18, UiKit.RED, true, HORIZONTAL_ALIGNMENT_LEFT, false))
	var title_row := UiKit.hbox(14)
	title_row.add_child(UiKit.label("第 %d 个月 · 第 %d 天" % [int(state.state["month"]), int(state.state["day"])], 24, UiKit.INK, true, HORIZONTAL_ALIGNMENT_LEFT, false))
	title_row.add_child(UiKit.spacer())
	title_row.add_child(UiKit.label(state.format_money(rent), 46, UiKit.INK, true, HORIZONTAL_ALIGNMENT_RIGHT, false))
	pv.add_child(title_row)
	pv.add_child(UiKit.hsep())
	var stats := UiKit.hbox(10)
	stats.add_child(_mini_stat("手上现金", state.format_money(cash)))
	stats.add_child(_mini_stat("差额", state.format_money(shortfall) if shortfall > 0 else "已够"))
	stats.add_child(_mini_stat("周叔好感", "%d/100" % zhou_aff))
	stats.add_child(_mini_stat(Loc.t("rent_buffer"), "%d 天" % buffer))
	pv.add_child(stats)
	var line := ""
	if cash >= rent:
		line = Loc.tf("rent_success_line", [rent]) + " 交完房租后，剩下 %s，进入月底结局判定。" % state.format_money(cash - rent)
	else:
		line = Loc.tf("rent_fail_line", [shortfall]) + " " + (Loc.tf("buffer_line", [buffer, zhou_aff]) if buffer > 0 else Loc.t("buffer_none"))
	pv.add_child(UiKit.label(line, 18, UiKit.INK, false, HORIZONTAL_ALIGNMENT_LEFT, true))
	pv.add_child(UiKit.label("欠租缓冲由房东好感决定：<30 为 0 天，30–59 为 3 天，≥60 为 7 天。缓冲期内每天仍可打工，筹够房租就能正常进入结局。", 14, UiKit.MUTED, false, HORIZONTAL_ALIGNMENT_LEFT, true))
	var btn_row := UiKit.hbox(12)
	btn_row.add_child(UiKit.spacer())
	if cash >= rent:
		var pay_btn := UiKit.button(Loc.t("rent_pay") + " " + state.format_money(rent), true, false, false, 260, 52, 21)
		pay_btn.pressed.connect(func(): sfx.click(); _on_pay_rent())
		btn_row.add_child(pay_btn)
	elif buffer > 0 and not bool(state.state["in_arrears"]):
		var grace_btn := UiKit.button("进入欠租缓冲（%d 天）" % buffer, true, false, false, 300, 52, 20)
		grace_btn.pressed.connect(func(): _on_enter_arrears(buffer))
		btn_row.add_child(grace_btn)
	else:
		var bankrupt_btn := UiKit.button("接受破产结局", true, true, false, 260, 52, 20)
		bankrupt_btn.pressed.connect(func(): _on_accept_bankrupt())
		btn_row.add_child(bankrupt_btn)
	pv.add_child(btn_row)
	v.add_child(UiKit.spacer())

func _on_pay_rent() -> void:
	var res := state.attempt_rent()
	if res.get("paid", false):
		_autosave()
		sfx.buy()
		show_ending(res["ending"], res["report"], false)
	elif res.get("can_grace", false):
		_on_enter_arrears(int(res.get("buffer", 0)))
	else:
		_autosave()
		show_ending(ContentDB.ending("bankrupt"), null, true)

func _on_enter_arrears(buffer_days: int) -> void:
	sfx.click()
	state.enter_arrears(buffer_days)
	_autosave()
	toast("进入欠租缓冲：还剩 %d 天。继续打工，筹够房租。" % buffer_days)
	show_hub()

func _on_accept_bankrupt() -> void:
	sfx.deny()
	state.state["ending_id"] = "bankrupt"
	state.state["ending_priority"] = int(ContentDB.ending("bankrupt").get("priority", 60))
	_autosave()
	show_ending(ContentDB.ending("bankrupt"), null, true)

# ------------------------------------------------------------ 结局
func show_ending(ending: Dictionary, report, is_bankrupt: bool = false) -> void:
	current_screen = "ending"
	has_active_game = true
	_set_bg("title", 2)
	var root := _new_screen()
	var shade := ColorRect.new()
	shade.color = Color(16, 12, 10, 0.42)
	root.add_child(shade)
	UiKit.full_rect(shade)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var margin := MarginContainer.new()
	root.add_child(margin)
	UiKit.full_rect(margin)
	margin.add_theme_constant_override("margin_left", 130)
	margin.add_theme_constant_override("margin_right", 130)
	margin.add_theme_constant_override("margin_top", 36)
	margin.add_theme_constant_override("margin_bottom", 36)
	var v := UiKit.vbox(10)
	margin.add_child(v)
	v.add_child(UiKit.spacer())
	var panel := UiKit.panel(Color(255, 250, 240, 0.98), Color("#d2c0a5"), 22, 30, true)
	v.add_child(panel)
	var pv := UiKit.vbox(12)
	panel.add_child(pv)
	pv.add_child(UiKit.label(Loc.t("ending").to_upper() if Loc.lang == "zh" else "ENDING", 15, UiKit.RED, true, HORIZONTAL_ALIGNMENT_LEFT, false))
	pv.add_child(UiKit.label(Loc.tf("ending_priority", [int(ending.get("priority", 0)), Loc.tf("month", [int(state.state["month"])])]), 13, UiKit.MUTED, false, HORIZONTAL_ALIGNMENT_LEFT, false))
	pv.add_child(UiKit.label(str(ending.get("title", "")), 44, UiKit.INK, true, HORIZONTAL_ALIGNMENT_LEFT, true))
	if str(ending.get("title_en", "")) != "":
		pv.add_child(UiKit.label(str(ending.get("title_en", "")), 17, UiKit.MUTED, false, HORIZONTAL_ALIGNMENT_LEFT, true))
	pv.add_child(UiKit.hsep())
	for ln in ending.get("lines", []):
		pv.add_child(UiKit.label(str(ln), 19, UiKit.INK, false, HORIZONTAL_ALIGNMENT_LEFT, true))
	pv.add_child(UiKit.label("“" + str(ending.get("quote", "")) + "”", 21, UiKit.RED_DARK, true, HORIZONTAL_ALIGNMENT_LEFT, true))
	if report is Dictionary:
		pv.add_child(UiKit.hsep())
		pv.add_child(UiKit.label(Loc.tf("monthly_report", [int(report.get("month_income", 0)), int(report.get("month_spent", 0)), int(report.get("cash_left", 0))]), 16, UiKit.INK, true, HORIZONTAL_ALIGNMENT_LEFT, true))
		var extra := "房租已付 ¥%d ｜ 份额分红 ¥%d ｜ 月费 ¥%d" % [int(report.get("rent_paid", 0)), int(report.get("dividend", 0)), int(report.get("fees", 0))]
		if not report.get("lapsed", []).is_empty():
			extra += " ｜ 断供失效：" + "、".join(report["lapsed"])
		pv.add_child(UiKit.label(extra, 14, UiKit.MUTED, false, HORIZONTAL_ALIGNMENT_LEFT, true))
	if is_bankrupt:
		pv.add_child(UiKit.label("房租逾期、缓冲用完；但你的熟练度与已学句子保留在“嘴上的能力”里。下一局会带着它重来。", 14, UiKit.MUTED, false, HORIZONTAL_ALIGNMENT_LEFT, true))
	var btn_row := UiKit.hbox(12)
	btn_row.add_child(UiKit.spacer())
	if is_bankrupt:
		var b := UiKit.button(Loc.t("back_to_title"), true, false, false, 240, 50, 20)
		b.pressed.connect(func(): sfx.click(); show_title())
		btn_row.add_child(b)
	elif int(state.state["month"]) == 1:
		var again := UiKit.button(Loc.t("next_month"), true, false, false, 260, 52, 21)
		again.pressed.connect(func(): sfx.click(); _on_next_month())
		btn_row.add_child(again)
		var back := UiKit.button(Loc.t("back_to_title"), false, false, true, 160, 52, 18)
		back.pressed.connect(func(): sfx.click(); show_title())
		btn_row.add_child(back)
	else:
		var back2 := UiKit.button(Loc.t("back_to_title"), true, false, false, 240, 52, 20)
		back2.pressed.connect(func(): sfx.click(); show_title())
		btn_row.add_child(back2)
	pv.add_child(btn_row)
	v.add_child(UiKit.spacer())
	_autosave()

func _on_next_month() -> void:
	var res := state.start_next_month()
	_autosave()
	if not res.get("expired", []).is_empty():
		toast("月末到期：" + "、".join(res["expired"]))
	if res.get("share_addon", false):
		show_share_addon(res)
	else:
		show_hub()

func show_share_addon(_res: Dictionary) -> void:
	current_screen = "share_addon"
	has_active_game = true
	_set_bg("cafe", 0)
	var root := _new_screen()
	var shade := ColorRect.new()
	shade.color = Color(18, 14, 12, 0.34)
	root.add_child(shade)
	UiKit.full_rect(shade)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var margin := MarginContainer.new()
	root.add_child(margin)
	UiKit.full_rect(margin)
	margin.add_theme_constant_override("margin_left", 170)
	margin.add_theme_constant_override("margin_right", 170)
	margin.add_theme_constant_override("margin_top", 52)
	margin.add_theme_constant_override("margin_bottom", 52)
	var v := UiKit.vbox(12)
	margin.add_child(v)
	v.add_child(UiKit.spacer())
	var panel := UiKit.panel(Color(255, 250, 240, 0.98), Color("#d2c0a5"), 22, 28, true)
	v.add_child(panel)
	var pv := UiKit.vbox(12)
	panel.add_child(pv)
	pv.add_child(UiKit.label(Loc.t("share_addon_title"), 18, UiKit.RED, true, HORIZONTAL_ALIGNMENT_LEFT, false))
	pv.add_child(UiKit.label("第二个月，房租涨到 ¥1800", 36, UiKit.INK, true, HORIZONTAL_ALIGNMENT_LEFT, true))
	pv.add_child(UiKit.label("方姐把追加投入的单子放在你面前：咖啡店这个月要补 ¥500 才能继续保住 20% 份额。\n补不上，就按说好的退出份额；退出后你仍然可以在这座城市打工、生活、看第二个月的结局。", 18, UiKit.INK, false, HORIZONTAL_ALIGNMENT_LEFT, true))
	var stats := UiKit.hbox(10)
	stats.add_child(_mini_stat("手上现金", state.format_money(state.state["cash"])))
	stats.add_child(_mini_stat("追加投入", state.format_money(state.cfg.get("share_addon", 500))))
	stats.add_child(_mini_stat("本月房租", state.format_money(state.state["rent_due"])))
	pv.add_child(stats)
	var cost := int(state.cfg.get("share_addon", 500))
	var btn_row := UiKit.hbox(12)
	var pay_b := UiKit.button(Loc.t("share_addon_pay") if int(state.state["cash"]) >= cost else "现金不足，还差 ¥%d" % (cost - int(state.state["cash"])), true, false, false, 300, 50, 19)
	pay_b.disabled = int(state.state["cash"]) < cost
	pay_b.pressed.connect(func(): _on_share_choice(true))
	btn_row.add_child(pay_b)
	var exit_b := UiKit.button(Loc.t("share_addon_exit"), false, true, false, 220, 50, 19)
	exit_b.pressed.connect(func(): _on_share_choice(false))
	btn_row.add_child(exit_b)
	pv.add_child(btn_row)
	v.add_child(UiKit.spacer())

func _on_share_choice(pay_share: bool) -> void:
	var res := state.resolve_share_addon(pay_share)
	if not res.get("ok", false):
		sfx.deny()
		toast(str(res.get("reason", "")))
		return
	sfx.click()
	toast(str(res.get("message", "")))
	_autosave()
	show_hub()

# ------------------------------------------------------------ Demo / 截图模式
func _demo_prepare(difficulty: String = "read", day: int = 4, period: int = 1, cash: int = 388) -> void:
	current_slot = 1
	state = GameState.new()
	var cfg := state.cfg
	state.state["difficulty"] = difficulty
	state.state["day"] = day
	state.state["abs_day"] = day
	state.state["period"] = period
	state.state["cash"] = cash
	state.state["energy"] = 76
	state.state["energy_max"] = 100
	state.state["skill"] = {"cafe": 14, "convenience": 4, "restaurant": 0, "bar": 0}
	state.state["affinity"]["fang"] = 32
	state.state["affinity"]["lin"] = 26
	state.state["affinity"]["zhou"] = 30
	state.state["affinity"]["chen"] = 14
	state.state["flags"]["cafe_intro_done"] = true
	state.state["flags"]["cafe_chen_oat"] = true
	state.state["flags"]["cafe_machine_broken"] = true
	has_active_game = true

func _demo_ending_report() -> Dictionary:
	return {"month": 1, "rent_paid": 1500, "dividend": 240, "fees": 30, "lapsed": [], "cash_left": 520, "month_income": 1980, "month_spent": 1740}

func _demo_advance_to_say() -> void:
	if scene.is_empty():
		return
	var beats: Array = scene["beats"]
	while int(scene["idx"]) < beats.size() and str(beats[int(scene["idx"])].get("type", "")) != "say":
		_enter_scene_beat(int(scene["idx"]) + 1)
	show_scene()

func _run_demo(name: String) -> void:
	await get_tree().process_frame
	match name:
		"title":
			show_title()
		"difficulty":
			_start_new_game(1)
		"hub":
			_demo_prepare("read", 4, 1, 388)
			state.state["owned"]["bus_card"] = {"active": true, "state": "rent", "expires_month": 0}
			state.state["owned"]["shoes"] = {"active": true, "state": "buyout", "expires_month": 0}
			state.state["daily"]["orders"] = 1
			state.state["daily"]["income"] = 72
			state.state["daily"]["skill_gain_total"] = 5
			state.state["daily"]["effects"] = ["防滑工鞋：本单体力消耗 -3"]
			state.state["day_work_venues"] = ["cafe"]
			show_hub()
		"map":
			_demo_prepare("read", 4, 0, 388)
			state.state["owned"]["bus_card"] = {"active": true, "state": "rent", "expires_month": 0}
			state.state["affinity"]["lin"] = 45
			state.state["day"] = 6
			state.state["period"] = 1
			state.state["affinity"]["alan"] = 35
			show_map()
		"venue":
			_demo_prepare("read", 4, 0, 388)
			state.state["owned"]["bus_card"] = {"active": true, "state": "rent", "expires_month": 0}
			show_venue("cafe")
		"shop":
			_demo_prepare("read", 15, 1, 1240)
			state.state["skill"]["cafe"] = 35
			state.state["affinity"]["fang"] = 55
			state.state["owned"]["bus_card"] = {"active": true, "state": "rent", "expires_month": 0}
			state.state["owned"]["notepad"] = {"active": true, "state": "buyout", "expires_month": 0}
			state.state["consumed"]["pronunciation_course"] = true
			state.state["perks"]["fluency_bonus"] = 0.04
			show_shop()
		"characters":
			_demo_prepare("read", 6, 1, 410)
			state.state["affinity"]["lin"] = 46
			state.state["affinity"]["alan"] = 36
			state.state["affinity"]["fang"] = 42
			state.state["affinity"]["zhou"] = 34
			show_characters()
		"scene":
			_demo_prepare("read", 1, 0, 120)
			state.state["energy"] = 100
			_start_card("cafe_m01")
			_demo_advance_to_say()
		"scene_judged":
			_demo_prepare("read", 1, 0, 120)
			state.state["energy"] = 100
			_start_card("cafe_m01")
			_demo_advance_to_say()
			if not scene.is_empty():
				_on_say_submit(str(scene["beats"][int(scene["idx"])]["target_en"]))
		"scene_choice":
			_demo_prepare("choice", 1, 0, 120)
			state.state["energy"] = 100
			_start_card("cafe_m01")
			_demo_advance_to_say()
			if not scene.is_empty():
				_on_say_option(str(scene["beats"][int(scene["idx"])]["target_en"]))
		"daily":
			_demo_prepare("read", 4, 3, 388)
			state.state["daily"] = {"income": 108, "orders": 3, "work_minutes": 90, "skill_gain": {"cafe": 6}, "skill_gain_total": 6, "effects": ["点单速记板：本单自动跳过 1 个杂务拍", "防滑工鞋：本单体力消耗 -3"], "story_count": 0, "special_pack_used": false}
			state.state["day_work_venues"] = ["cafe"]
			show_daily()
		"rent":
			_demo_prepare("read", 30, 3, 1230)
			state.state["affinity"]["zhou"] = 40
			state.state["rent_due"] = 1500
			show_rent()
		"ending":
			_demo_prepare("read", 30, 3, 520)
			state.state["flags"]["lin_stayed"] = true
			state.state["flags"]["cafe_share_talk"] = true
			state.state["owned"]["cafe_share"] = {"active": true, "state": "buyout", "expires_month": 0}
			state.state["flags"]["share_owned"] = true
			state.state["month_income"] = 1980
			state.state["month_spent"] = 1740
			var e := state.evaluate_ending()
			show_ending(e, _demo_ending_report(), false)
		"settings":
			_demo_prepare("read", 4, 1, 388)
			show_settings("hub")
		"single_result":
			_demo_prepare("read", 1, 0, 120)
			state.state["energy"] = 100
			_start_card("cafe_m01")
			var guard := 0
			while current_screen == "scene" and guard < 40:
				guard += 1
				if scene.is_empty():
					break
				var beats: Array = scene["beats"]
				var idx := int(scene["idx"])
				if idx >= beats.size():
					_on_story_choice(0)
					_finish_scene_card()
					break
				var beat: Dictionary = beats[idx]
				if str(beat.get("type", "")) == "say" and not bool(scene["beat_locked"]):
					_on_say_submit(str(beat["target_en"]))
				else:
					_scene_advance()
		"story_choice":
			_demo_prepare("read", 14, 1, 420)
			state.state["affinity"]["lin"] = 45
			_start_card("park_a03")
			var guard2 := 0
			while current_screen == "scene" and guard2 < 40:
				guard2 += 1
				if scene.is_empty():
					break
				var beats2: Array = scene["beats"]
				var idx2 := int(scene["idx"])
				if idx2 >= beats2.size():
					break
				var beat2: Dictionary = beats2[idx2]
				if str(beat2.get("type", "")) == "say" and not bool(scene["beat_locked"]):
					_on_say_submit(str(beat2["target_en"]))
				else:
					_scene_advance()
		"ending_month2":
			_demo_prepare("read", 30, 3, 620)
			state.state["month"] = 2
			state.state["rent_due"] = 1800
			state.state["ending_id"] = "second_ordinary"
			var e2 := ContentDB.ending("second_ordinary")
			show_ending(e2, {"month": 2, "rent_paid": 1800, "dividend": 0, "fees": 30, "lapsed": [], "cash_left": 620, "month_income": 2840, "month_spent": 2220}, false)
		_:
			show_title()
	# 等待画面稳定后截图
	for i in range(4):
		await get_tree().process_frame
	await get_tree().create_timer(0.25).timeout
	await RenderingServer.frame_post_draw
	if screenshot_path != "":
		var img := get_viewport().get_texture().get_image()
		var err := img.save_png(screenshot_path)
		print("SCREENSHOT_SAVED ", screenshot_path, " ", err)
	else:
		print("DEMO_READY ", name)
	await get_tree().create_timer(0.1).timeout
	get_tree().quit()
