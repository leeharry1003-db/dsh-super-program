extends Control
## 《城市交流物语：这座城市的时薪》v0.5 主控制器。
## Narcissu 式视觉小说舞台（1100×760）：背景 + 左右剪影 + 下部单一规格对话框；
## 全部界面由代码构建，美术由 _draw 程序化生成；Vosk 语音（朗读/背诵）不可用时回退键盘输入。

const TRANSITION_NORMAL := 0.6
const TRANSITION_EMPHASIS := 0.8
const DIALOG_LEFT := 112.0
const DIALOG_TOP := 484.0
const DIALOG_W := 876.0
const DIALOG_H := 252.0
const SCREEN_W := 1100.0
const SCREEN_H := 760.0

var state: GameState
var sfx: Sfx
var voice: VoiceService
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

# overlay / menu
var overlay: Control = null
var overlay_kind := ""
var menu_layer: Control = null

# scene UI refs
var stage_click_catcher: Control = null
var dialogue_panel: PanelContainer = null
var answer_input: LineEdit = null
var mic_status_label: Label = null
var corner_stat: Label = null
var corner_timer := 0.0
var typing_labels: Array = []
var typing_active := false
var typing_count := 0.0
var typing_speed := 45.0

# map UI refs
var map_detail_box: VBoxContainer = null
var map_view_ref: StageMapView = null

# misc screen state
var slots_mode := "new"
var slots_return := "title"
var characters_selected := "lin"
var shop_selected := "bus_card"
const ShelfItem := preload("res://scripts/shelf_item.gd")
var _space_hold := false

# demo/screenshot
var demo_name := ""
var screenshot_path := ""

func _ready() -> void:
	theme = UiKit.theme()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	state = GameState.new()
	var saved_settings := SaveSystem.load_settings()
	if not saved_settings.is_empty():
		state.load_settings(saved_settings)
	Loc.set_lang(str(state.state["settings"].get("language", "zh")))
	typing_speed = float(state.state["settings"].get("text_speed", 45))
	sfx = Sfx.new()
	add_child(sfx)
	sfx.apply_audio_settings(int(state.state["settings"].get("volume", 80)), bool(state.state["settings"].get("mute", false)))
	voice = VoiceService.new()
	voice.name = "VoiceService"
	add_child(voice)
	voice.recording_started.connect(_on_voice_recording_started)
	voice.recording_finished.connect(_on_voice_recording_finished)
	bg_art = LocationArt.new()
	add_child(bg_art)
	UiKit.full_rect(bg_art)
	var screen_layer := Control.new()
	screen_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(screen_layer)
	UiKit.full_rect(screen_layer)
	screen_root = screen_layer
	# 轻量 toast：只在需要时短暂出现
	toast_box = PanelContainer.new()
	toast_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_box.add_theme_stylebox_override("panel", UiKit.stylebox(Color(0.063, 0.051, 0.043, 0.92), UiKit.rgba("#d9a441", 0.45), 8, 1, 12, false))
	toast_box.visible = false
	toast_box.z_index = 120
	add_child(toast_box)
	toast_label = UiKit.vn_label("", 15, Color("#fff6e3"), false, HORIZONTAL_ALIGNMENT_CENTER, false)
	toast_box.add_child(toast_label)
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
	if corner_timer > 0.0 and corner_stat != null and is_instance_valid(corner_stat):
		corner_timer -= delta
		if corner_timer <= 0.0:
			corner_stat.visible = false
	if typing_active:
		typing_count += delta * maxf(5.0, typing_speed)
		var all_done := true
		for pair in typing_labels:
			var lbl: Label = pair[0]
			var total: int = pair[1]
			if not is_instance_valid(lbl):
				continue
			if typing_count < float(total):
				all_done = false
				lbl.visible_characters = int(typing_count)
			else:
				lbl.visible_characters = -1
		if all_done:
			typing_active = false
	if mic_status_label != null and is_instance_valid(mic_status_label):
		if voice.is_recording():
			mic_status_label.text = Loc.tf("recording", [voice.elapsed()])
			mic_status_label.add_theme_color_override("font_color", Color("#f0b6a6"))
		else:
			mic_status_label.text = Loc.t("hold_space")
			mic_status_label.add_theme_color_override("font_color", Color("#e5d6bf"))

func toast(text: String, seconds: float = 2.0) -> void:
	if text == "":
		return
	toast_label.text = text
	toast_box.visible = true
	toast_box.reset_size()
	var w := maxf(260.0, toast_box.get_combined_minimum_size().x)
	toast_box.position = Vector2((SCREEN_W - w) * 0.5, 16.0)
	toast_timer = seconds

# ------------------------------------------------------------ 屏幕 / 过渡
func _make_bottom_gradient(strength: float = 0.85) -> TextureRect:
	var grad := Gradient.new()
	grad.set_color(0, Color(0.031, 0.024, 0.02, 0.0))
	grad.set_color(1, Color(0.031, 0.024, 0.02, strength))
	grad.add_point(0.46, Color(0.031, 0.024, 0.02, 0.0))
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.width = 8
	tex.height = 256
	tex.fill_from = Vector2(0.0, 0.0)
	tex.fill_to = Vector2(0.0, 1.0)
	var rect := TextureRect.new()
	rect.texture = tex
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiKit.full_rect(rect)
	return rect

func _clear_screen() -> void:
	_close_overlays()
	typing_active = false
	typing_labels = []
	dialogue_panel = null
	mic_status_label = null
	corner_stat = null
	stage_click_catcher = null
	answer_input = null
	map_detail_box = null
	map_view_ref = null
	corner_timer = 0.0
	for c in screen_root.get_children():
		screen_root.remove_child(c)
		c.queue_free()

## 舞台全屏画面；fade=true 时整屏淡入（600ms 常规 / 800ms 情绪强调）。
func _new_screen(fade: bool = false, duration: float = TRANSITION_NORMAL) -> Control:
	_clear_screen()
	var root := Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UiKit.theme()
	screen_root.add_child(root)
	UiKit.full_rect(root)
	if fade:
		root.modulate.a = 0.0
		var tw := root.create_tween()
		tw.tween_property(root, "modulate:a", 1.0, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	return root

# Menus share one continuous shadow. The lit edge of the city stays visible.
func _new_panel_screen(duration: float = TRANSITION_NORMAL, dim_alpha: float = 0.6) -> Control:
	var root := _new_screen(duration > 0.0, duration)
	var shade := UiKit.fade(Color("#281c1cee"), Color(Color("#352320"), dim_alpha), true)
	UiKit.place(root, shade, 0, 0, SCREEN_W, SCREEN_H)
	return root

func _ledger(root: Control, x: int, y: int, w: int, h: int, spacing: int = 12) -> VBoxContainer:
	var margin := MarginContainer.new()
	UiKit.place(root, margin, x, y, w, h)
	var column := UiKit.vbox(spacing)
	margin.add_child(column)
	return column

func _side_page(root: Control, width: float = 740) -> void:
	UiKit.place(root, UiKit.fade(Color("#2c1e1efa"),Color("#302020f6"),true),0,0,width,760)
	UiKit.place(root, UiKit.fade(Color("#302020f6"),Color("#30202000"),true),width,0,210,760)

func _panel_margin(holder: Control, left: int = 28, top: int = 16, right: int = 28, bottom: int = 14) -> MarginContainer:
	var m := MarginContainer.new()
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiKit.full_rect(m)
	m.add_theme_constant_override("margin_left", left)
	m.add_theme_constant_override("margin_top", top)
	m.add_theme_constant_override("margin_right", right)
	m.add_theme_constant_override("margin_bottom", bottom)
	holder.add_child(m)
	return m

func _set_bg(location_id: String, period: int = -1, dim: bool = false) -> void:
	var p := int(state.state.get("period", 0)) if period < 0 else period
	if p > 2 or p < 0:
		p = 2
	var accent := Color("#c98b5e")
	if location_id != "title":
		var loc := ContentDB.location(location_id)
		if not loc.is_empty():
			accent = Color(str(loc.get("accent", "#c98b5e")))
	bg_art.modulate = Color.WHITE
	bg_art.framing = 0
	bg_art.dim = dim
	bg_art.set_location(location_id, p, accent)

func _autosave() -> void:
	if has_active_game and current_slot >= 1 and current_slot <= 3:
		SaveSystem.save_slot(current_slot, state.to_save())

func _apply_settings_everywhere() -> void:
	Loc.set_lang(str(state.state["settings"].get("language", "zh")))
	typing_speed = float(state.state["settings"].get("text_speed", 45))
	sfx.apply_audio_settings(int(state.state["settings"].get("volume", 80)), bool(state.state["settings"].get("mute", false)))
	SaveSystem.save_settings(state.state["settings"].duplicate(true))

# ------------------------------------------------------------ 通用 VN 小组件
func _panel_header(title: String, back_cb: Callable, right_text: String = "") -> HBoxContainer:
	var h := UiKit.hbox(14)
	h.custom_minimum_size = Vector2(0, 46)
	var back := UiKit.vn_button("← " + Loc.t("back"), false, 96, 38, 15)
	back.pressed.connect(func(): sfx.click(); back_cb.call())
	h.add_child(back)
	var t := UiKit.vn_label(title, 27, Color("#fff6e3"), true, HORIZONTAL_ALIGNMENT_LEFT, false)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(t)
	if right_text != "":
		var r := UiKit.vn_label(right_text, 14, Color(0.957, 0.918, 0.851, 0.72), false, HORIZONTAL_ALIGNMENT_RIGHT, false)
		r.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		h.add_child(r)
	return h

func _stat_block(title: String, value: String, value_color: Color = UiKit.INK) -> VBoxContainer:
	var v := UiKit.vbox(1)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(UiKit.vn_label(title, 14, Color("#6e4c3d"), false, HORIZONTAL_ALIGNMENT_LEFT, false))
	v.add_child(UiKit.vn_label(value, 25, value_color, true, HORIZONTAL_ALIGNMENT_LEFT, false))
	return v

func _close_overlays() -> void:
	_close_scene_menu()
	_close_overlay()

func _close_scene_menu() -> void:
	if menu_layer != null and is_instance_valid(menu_layer):
		if menu_layer.get_parent() != null:
			menu_layer.get_parent().remove_child(menu_layer)
		menu_layer.queue_free()
	menu_layer = null

func _close_overlay() -> void:
	if overlay != null and is_instance_valid(overlay):
		if overlay.get_parent() != null:
			overlay.get_parent().remove_child(overlay)
		overlay.queue_free()
	overlay = null
	overlay_kind = ""

# ------------------------------------------------------------ 输入（点击 / 空格 / 回车 / 右键）
func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		if current_screen == "scene" and not scene.is_empty() and overlay == null:
			if menu_layer != null:
				_close_scene_menu()
			else:
				_open_scene_menu()
			get_viewport().set_input_as_handled()
		return
	if not (event is InputEventKey):
		return
	var key := event as InputEventKey
	if key.pressed and not key.echo and key.keycode == KEY_ESCAPE:
		if menu_layer != null:
			_close_scene_menu()
			get_viewport().set_input_as_handled()
			return
		if overlay != null:
			_close_overlay()
			get_viewport().set_input_as_handled()
			return
	if current_screen != "scene" or scene.is_empty():
		return
	if overlay != null or menu_layer != null:
		return
	var focus := get_viewport().gui_get_focus_owner()
	var editing := focus is LineEdit and is_instance_valid(focus)
	if state.state["difficulty"] == "choice" and not scene.get("beat_locked",false) and not scene.get("text_hidden",false) and _current_beat().get("type") == "say":
		if key.pressed and key.keycode in [KEY_ENTER, KEY_SPACE, KEY_KP_ENTER]:
			_finish_typing()
		return
	if key.keycode == KEY_SPACE:
		if key.echo:
			if _space_hold:
				get_viewport().set_input_as_handled()
			return
		if key.pressed:
			if bool(scene.get("text_hidden", false)):
				scene["text_hidden"] = false
				show_scene(false)
				get_viewport().set_input_as_handled()
				return
			var beat := _current_beat()
			var is_say := not beat.is_empty() and str(beat.get("type", "")) == "say" and not bool(scene.get("beat_locked", false))
			if is_say:
				if editing:
					return
				if not bool(scene.get("input_active", false)):
					_activate_input_mode()
					if voice.is_available() and not bool(scene.get("use_keyboard", false)):
						# 首次按下空格就直接进入录音，避免这次按住说的句首被吞掉
						_space_hold = true
						_start_voice_hold()
					get_viewport().set_input_as_handled()
					return
				if voice.is_available() and not bool(scene.get("use_keyboard", false)):
					if not voice.is_recording():
						_space_hold = true
						_start_voice_hold()
					get_viewport().set_input_as_handled()
					return
				_focus_answer_input()
				get_viewport().set_input_as_handled()
				return
			if typing_active:
				_finish_typing()
				get_viewport().set_input_as_handled()
				return
			_scene_advance()
			get_viewport().set_input_as_handled()
			return
		else:
			if _space_hold:
				_space_hold = false
				if voice.is_recording():
					_release_voice_hold()
				get_viewport().set_input_as_handled()
			return
	if key.keycode == KEY_ENTER or key.keycode == KEY_KP_ENTER:
		if not key.pressed or key.echo:
			return
		if editing:
			return
		if bool(scene.get("text_hidden", false)):
			scene["text_hidden"] = false
			show_scene(false)
			get_viewport().set_input_as_handled()
			return
		var beat2 := _current_beat()
		var is_say2 := not beat2.is_empty() and str(beat2.get("type", "")) == "say" and not bool(scene.get("beat_locked", false))
		if is_say2:
			if not bool(scene.get("input_active", false)):
				_activate_input_mode()
				get_viewport().set_input_as_handled()
				return
			if bool(scene.get("use_keyboard", false)) or not voice.is_available():
				_focus_answer_input()
				get_viewport().set_input_as_handled()
				return
			return
		if typing_active:
			_finish_typing()
			get_viewport().set_input_as_handled()
			return
		_scene_advance()
		get_viewport().set_input_as_handled()

func _on_stage_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_on_stage_click()
		if stage_click_catcher != null and is_instance_valid(stage_click_catcher):
			stage_click_catcher.accept_event()

func _on_stage_click() -> void:
	if current_screen != "scene" or scene.is_empty():
		return
	if menu_layer != null:
		_close_scene_menu()
		return
	if overlay != null:
		return
	if bool(scene.get("text_hidden", false)):
		scene["text_hidden"] = false
		show_scene(false)
		return
	var beats: Array = scene["beats"]
	var idx := int(scene["idx"])
	if idx >= beats.size():
		if typing_active:
			_finish_typing()
		else:
			_scene_advance()
		return
	var beat: Dictionary = beats[idx]
	if str(beat.get("type", "")) == "say" and not bool(scene["beat_locked"]):
		if state.state["difficulty"] == "choice":
			_finish_typing()
			return
		if typing_active:
			_finish_typing()
		if not bool(scene.get("input_active", false)):
			_activate_input_mode()
		elif (not voice.is_available()) or bool(scene.get("use_keyboard", false)):
			_focus_answer_input()
		return
	if typing_active:
		_finish_typing()
		return
	_scene_advance()

func _current_beat() -> Dictionary:
	if scene.is_empty():
		return {}
	var beats: Array = scene.get("beats", [])
	var idx := int(scene.get("idx", 0))
	if idx >= 0 and idx < beats.size():
		return beats[idx]
	return {}

func _finish_typing() -> void:
	for pair in typing_labels:
		var lbl: Label = pair[0]
		if is_instance_valid(lbl):
			lbl.visible_characters = -1
	typing_active = false

func _start_typing() -> void:
	if typing_labels.is_empty():
		typing_active = false
		return
	typing_count = 0.0
	typing_active = true
	for pair in typing_labels:
		var lbl: Label = pair[0]
		if is_instance_valid(lbl):
			lbl.visible_characters = 0

func _focus_answer_input() -> void:
	if answer_input != null and is_instance_valid(answer_input) and answer_input.is_inside_tree():
		answer_input.grab_focus()

# ------------------------------------------------------------ 场景右键菜单 / 回想 / 回标题确认
func _open_scene_menu() -> void:
	if current_screen != "scene" or scene.is_empty():
		return
	_close_scene_menu()
	var panel := UiKit.vn_panel(Color("#281d1bf7"), Color.TRANSPARENT, 0, 18, true)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.z_index = 100
	panel.custom_minimum_size = Vector2(180, 0)
	var v := UiKit.vbox(4)
	panel.add_child(v)
	var hide_txt := Loc.t("show_textbox") if bool(scene.get("text_hidden", false)) else Loc.t("hide_textbox")
	var entries := [
		[Loc.t("lookback"), _on_menu_lookback],
		[Loc.t("save_load_menu"), _on_menu_save],
		[Loc.t("load_menu"), _on_menu_load],
		[hide_txt, _on_menu_hide_text],
		[Loc.t("back_to_title_menu"), _on_menu_back_title],
	]
	for item in entries:
		var b := UiKit.vn_button(str(item[0]), false, 160, 34, 15)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(item[1])
		v.add_child(b)
	add_child(panel)
	menu_layer = panel
	var mouse := get_viewport().get_mouse_position()
	panel.reset_size()
	var mw := maxf(180.0, panel.get_combined_minimum_size().x)
	var mh := maxf(190.0, panel.get_combined_minimum_size().y)
	panel.position = Vector2(clampf(mouse.x, 8.0, SCREEN_W - mw - 8.0), clampf(mouse.y, 8.0, SCREEN_H - mh - 8.0))

func _on_menu_lookback() -> void:
	_close_scene_menu()
	_open_lookback()

func _on_menu_save() -> void:
	_close_scene_menu()
	show_slots("manage", "scene")

func _on_menu_load() -> void:
	_close_scene_menu()
	show_slots("load", "scene")

func _on_menu_hide_text() -> void:
	_close_scene_menu()
	_toggle_textbox()

func _on_menu_back_title() -> void:
	_close_scene_menu()
	_open_title_confirm()

func _toggle_textbox() -> void:
	if current_screen != "scene" or scene.is_empty():
		return
	scene["text_hidden"] = not bool(scene.get("text_hidden", false))
	show_scene(false)

func _make_overlay_base() -> Control:
	_close_overlay()
	var base := Control.new()
	base.mouse_filter = Control.MOUSE_FILTER_STOP
	base.z_index = 90
	UiKit.full_rect(base)
	add_child(base)
	var shade := ColorRect.new()
	shade.color = Color(0.024, 0.02, 0.016, 0.74)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	UiKit.full_rect(shade)
	base.add_child(shade)
	overlay = base
	return base

func _open_lookback() -> void:
	if current_screen != "scene" or scene.is_empty():
		return
	var base := _make_overlay_base()
	overlay_kind = "lookback"
	var panel := UiKit.vn_panel(Color("#2e2020f7"),Color.TRANSPARENT,0,32,true)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.position = Vector2(180, 70)
	panel.size = Vector2(740, 600)
	base.add_child(panel)
	var v := UiKit.vbox(10)
	panel.add_child(v)
	var head := UiKit.hbox(8)
	head.add_child(UiKit.vn_label(Loc.t("lookback"), 26, Color("#fff6e3"), true, HORIZONTAL_ALIGNMENT_LEFT, false))
	head.add_child(UiKit.spacer())
	var close_b := UiKit.vn_button(Loc.t("back"), false, 100, 36, 15)
	close_b.pressed.connect(func(): sfx.click(); _close_overlay())
	head.add_child(close_b)
	v.add_child(head)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	var list := UiKit.vbox(8)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	var hist: Array = scene.get("history", [])
	if hist.is_empty():
		list.add_child(UiKit.vn_label(Loc.t("lookback_empty"), 16, Color(0.957, 0.918, 0.851, 0.55), false, HORIZONTAL_ALIGNMENT_LEFT, true))
	else:
		for entry in hist:
			var ev: Dictionary = entry
			var box := UiKit.vn_panel(Color.TRANSPARENT,Color.TRANSPARENT,0,12)
			var bv := UiKit.vbox(2)
			box.add_child(bv)
			var who := str(ev.get("speaker", ""))
			if who != "":
				bv.add_child(UiKit.vn_label(who, 12, UiKit.GOLD, false, HORIZONTAL_ALIGNMENT_LEFT, false))
			if str(ev.get("en", "")) != "":
				bv.add_child(UiKit.vn_label(str(ev.get("en", "")), 17, Color("#fff6e3"), true, HORIZONTAL_ALIGNMENT_LEFT, true))
			if str(ev.get("zh", "")) != "":
				bv.add_child(UiKit.vn_label(str(ev.get("zh", "")), 13, Color(0.957, 0.918, 0.851, 0.6), false, HORIZONTAL_ALIGNMENT_LEFT, true))
			list.add_child(box)

func _open_title_confirm() -> void:
	var base := _make_overlay_base()
	overlay_kind = "confirm_title"
	var panel := UiKit.vn_panel(Color("#302020fa"),Color.TRANSPARENT,0,26,true)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.position = Vector2(320, 270)
	panel.size = Vector2(460, 210)
	base.add_child(panel)
	var v := UiKit.vbox(10)
	panel.add_child(v)
	v.add_child(UiKit.vn_label(Loc.t("return_title_confirm"), 26, Color("#fff6e3"), true, HORIZONTAL_ALIGNMENT_LEFT, false))
	v.add_child(UiKit.vn_label(Loc.t("return_title_note"), 15, Color(0.957, 0.918, 0.851, 0.65), false, HORIZONTAL_ALIGNMENT_LEFT, true))
	v.add_child(UiKit.spacer())
	var row := UiKit.hbox(10)
	row.add_child(UiKit.spacer())
	var cancel_b := UiKit.vn_button(Loc.t("cancel"), false, 110, 40, 16)
	cancel_b.pressed.connect(func(): sfx.click(); _close_overlay())
	row.add_child(cancel_b)
	var ok_b := UiKit.vn_button(Loc.t("return_title_yes"), true, 110, 40, 16)
	ok_b.pressed.connect(func(): sfx.click(); _close_overlay(); show_title())
	row.add_child(ok_b)
	v.add_child(row)

# ------------------------------------------------------------ 标题
func show_title() -> void:
	current_screen = "title"
	has_active_game = false
	scene = {}
	scene_result = {}
	_set_bg("title", 1)
	var root := _new_screen(true, TRANSITION_NORMAL)
	var title_lbl := UiKit.vn_label(Loc.t("game_title"), 49 if Loc.lang == "en" else 60, Color("#452b24"), true, HORIZONTAL_ALIGNMENT_LEFT, false)
	UiKit.place(root, title_lbl, 102, 166, 935, 100)
	var subtitle := UiKit.vn_label(Loc.t("game_subtitle"), 21, Color("#57372c"), true, HORIZONTAL_ALIGNMENT_LEFT, false)
	UiKit.place(root, subtitle, 108, 132, 460, 32)
	var menu := UiKit.hbox(38)
	UiKit.place(root, menu, 76, 663, 840, 53)
	var items := [
		[Loc.t("new_game"), func(): sfx.click(); show_slots("new")],
		[Loc.t("load_game"), func(): sfx.click(); show_slots("load")],
		[Loc.t("settings"), func(): sfx.click(); settings_return = "title"; show_settings("title")],
		[Loc.t("quit"), func(): get_tree().quit()],
	]
	for item in items:
		var b := UiKit.vn_button(str(item[0]), false, 80, 48, 25)
		b.pressed.connect(item[1])
		menu.add_child(b)
	menu.get_child(0).grab_focus()

func _slot_card_info_short(info: Dictionary) -> String:
	if not bool(info.get("exists", false)):
		return Loc.t("empty_slot")
	var diff := str(info.get("difficulty", "read"))
	var diff_txt := Loc.t("difficulty_" + diff) if Loc.STRINGS.has("difficulty_" + diff) else diff
	var state_txt := "欠租缓冲中" if bool(info.get("in_arrears", false)) else diff_txt
	return "%s %s · %s · %s · %s" % [
		Loc.tf("month", [int(info.get("month", 1))]),
		Loc.tf("day", [int(info.get("day", 1))]),
		state.format_money(info.get("cash", 0)),
		state_txt,
		str(info.get("saved_at", "")),
	]

func show_slots(mode: String, return_to: String = "title") -> void:
	current_screen = "slots"
	slots_mode = mode
	slots_return = return_to
	_close_overlays()
	_set_bg("title", 1)
	var holder := _new_panel_screen(TRANSITION_NORMAL, 0.64)
	var margin := _panel_margin(holder, 92, 115, 92, 92)
	var v := UiKit.vbox(10)
	margin.add_child(v)
	var title := Loc.t("manage_slots_title")
	if mode == "new":
		title = Loc.t("new_slot_title")
	elif mode == "load":
		title = Loc.t("load_slot_title")
	v.add_child(_panel_header(title, func(): _show_after_slots(mode, return_to)))
	v.add_child(UiKit.spacer(Vector2(0, 46), false))
	for slot in range(1, 4):
		v.add_child(UiKit.hsep(Color("#f8d4a540")))
		v.add_child(_build_slot_row(slot, mode, return_to))
	v.add_child(UiKit.spacer())

func _build_slot_row(slot: int, mode: String, return_to: String) -> PanelContainer:
	var info := SaveSystem.slot_info(slot)
	var row_panel := UiKit.vn_panel(Color.TRANSPARENT, Color.TRANSPARENT, 0, 17, false)
	row_panel.custom_minimum_size.y = 92
	var row := UiKit.hbox(14)
	row_panel.add_child(row)
	var slot_lbl := UiKit.vn_label(Loc.tf("slot", [slot]), 22, Color("#fff6e3"), true, HORIZONTAL_ALIGNMENT_LEFT, false)
	slot_lbl.custom_minimum_size = Vector2(96, 0)
	row.add_child(slot_lbl)
	var info_lbl := UiKit.vn_label(_slot_card_info_short(info), 15, Color("#e3d6c2") if info.get("exists", false) else Color(0.957, 0.918, 0.851, 0.42), false, HORIZONTAL_ALIGNMENT_LEFT, true)
	info_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(info_lbl)
	if mode == "new":
		var txt := Loc.t("cover_start") if info.get("exists", false) else Loc.t("start_here")
		var b := UiKit.vn_button(txt, not bool(info.get("exists", false)), 150, 40, 16)
		b.pressed.connect(func(): sfx.click(); _start_new_game(slot))
		row.add_child(b)
	elif mode == "load":
		var b := UiKit.vn_button(Loc.t("load"), true, 120, 40, 16)
		b.disabled = not bool(info.get("exists", false))
		b.pressed.connect(func(): sfx.click(); _load_game(slot))
		row.add_child(b)
	else:
		if bool(info.get("exists", false)):
			var lb := UiKit.vn_button(Loc.t("load"), false, 96, 36, 15)
			lb.pressed.connect(func(): sfx.click(); _load_game(slot))
			row.add_child(lb)
		var save_txt := Loc.t("overwrite_save") if info.get("exists", false) else Loc.t("save_here")
		var sb := UiKit.vn_button(save_txt, true, 124, 36, 15)
		sb.pressed.connect(func(): _save_to_slot(slot))
		row.add_child(sb)
		if bool(info.get("exists", false)):
			var db := UiKit.vn_button(Loc.t("delete"), false, 78, 36, 15)
			db.pressed.connect(func():
				sfx.click()
				if has_active_game and current_slot == slot:
					toast("不能删除当前正在游玩的槽位。")
					return
				SaveSystem.delete_slot(slot)
				toast(Loc.tf("deleted_toast", [slot]))
				show_slots(mode, return_to)
			)
			row.add_child(db)
	return row_panel

func _show_after_slots(_mode: String, return_to: String) -> void:
	if return_to == "scene" and not scene.is_empty():
		show_scene(false)
	elif return_to == "hub" and has_active_game:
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
	if current_screen == "slots":
		_show_after_slots(slots_mode, slots_return)
	elif current_screen == "scene" and not scene.is_empty():
		show_scene(false)
	elif current_screen == "hub":
		show_hub()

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
	scene = {}
	scene_result = {}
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
	_close_overlays()
	_set_bg("cafe", 0)
	var root := _new_screen(true, TRANSITION_NORMAL)
	_side_page(root, 610)
	var v := _ledger(root, 66, 106, 555, 565, 52)
	v.add_child(_panel_header(Loc.t("difficulty_title"), func(): show_slots("new"), Loc.tf("slot", [current_slot])))
	var rows := UiKit.vbox(26)
	v.add_child(rows)
	var order := ["choice", "read", "memorize"]
	for id in order:
		var diff: Dictionary = state.cfg["difficulties"][id]
		var row := UiKit.hbox(20)
		rows.add_child(row)
		var b := UiKit.vn_button(Loc.t("difficulty_" + id), id == "read", 240, 50, 26)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(_choose_difficulty.bind(id))
		row.add_child(b)
		var mult := UiKit.vn_label(str(diff["mult"]) + "×", 25, UiKit.GOLD, true, HORIZONTAL_ALIGNMENT_RIGHT, false)
		mult.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(mult)
		rows.add_child(UiKit.vn_label(Loc.t("diff_short_" + id), 16, Color("#e6ccaf")))

func _choose_difficulty(id: String) -> void:
	sfx.click()
	state.state["difficulty"] = id
	_autosave()
	toast("已选择：" + Loc.t("difficulty_" + id))
	show_map()

# ------------------------------------------------------------ 大厅
func _active_count(slot: String) -> int:
	var n := 0
	for id in state.state["owned"].keys():
		if bool(state.state["owned"][id].get("active", false)) and str(ContentDB.upgrade(str(id)).get("slot", "")) == slot:
			n += 1
	return n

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
	scene = {}
	_close_overlays()
	var p := int(state.state["period"])
	_set_bg("home", p if p <= 2 else 2)
	var root := _new_screen(true, TRANSITION_NORMAL)
	root.add_child(_make_bottom_gradient(0.8))
	var top_left := UiKit.vn_label("%s · %s" % [Loc.tf("day", [int(state.state["day"])]), state.period_name()], 14, Color(0.957, 0.918, 0.851, 0.72), false, HORIZONTAL_ALIGNMENT_LEFT, false)
	top_left.position = Vector2(32, 24)
	root.add_child(top_left)
	var top_right := UiKit.vn_label("¥%d · %s %d/%d" % [int(state.state["cash"]), Loc.t("energy"), int(state.state["energy"]), int(state.state["energy_max"])], 14, Color(0.957, 0.918, 0.851, 0.78), false, HORIZONTAL_ALIGNMENT_RIGHT, false)
	top_right.position = Vector2(780, 24)
	top_right.size = Vector2(288, 20)
	root.add_child(top_right)
	for label in [top_left,top_right]:
		label.add_theme_color_override("font_color", UiKit.WHITE)
		label.add_theme_color_override("font_shadow_color", Color("#2e1818"))
		label.add_theme_constant_override("shadow_outline_size", 4)
	var qv := _ledger(root, 103, 543, 890, 93)
	qv.add_child(UiKit.vn_label(_hub_quote(), 24, Color("#fff6e3"), true, HORIZONTAL_ALIGNMENT_LEFT, true))
	if bool(state.state["in_arrears"]):
		qv.add_child(UiKit.vn_label(Loc.tf("arrears_warning", [int(state.state["arrears_left"])]), 14, Color("#f0b6a6"), false, HORIZONTAL_ALIGNMENT_LEFT, true))
	elif int(state.state["day"]) >= 30:
		qv.add_child(UiKit.vn_label(Loc.t("rent_warning_30"), 14, UiKit.GOLD, false, HORIZONTAL_ALIGNMENT_LEFT, true))
	var row := UiKit.hbox(10)
	row.position = Vector2(93, 663)
	row.size = Vector2(620, 52)
	root.add_child(row)
	var items := [
		[Loc.t("map"), func(): sfx.click(); show_map()],
		[Loc.t("characters"), func(): sfx.click(); show_characters()],
		[Loc.t("save_load"), func(): sfx.click(); show_slots("manage", "hub")],
		[Loc.t("end_day"), func(): sfx.click(); _end_day_early()],
	]
	for item in items:
		var b := UiKit.vn_button(str(item[0]), false, 110, 48, 21)
		b.pressed.connect(item[1])
		row.add_child(b)

func _end_day_early() -> void:
	state.state["period"] = 3
	_autosave()
	show_daily()

# ------------------------------------------------------------ 地图
func _names_join(ids: Array) -> String:
	var names := []
	for id in ids:
		var c := ContentDB.character(str(id))
		if not c.is_empty():
			names.append(str(c.get("name", id)) if Loc.lang == "zh" else str(c.get("name_en", id)))
	return "、".join(names) if Loc.lang == "zh" else ", ".join(names)

func show_map() -> void:
	current_screen = "map"
	has_active_game = true
	_set_bg("title", 1)
	var root := _new_screen(true, TRANSITION_NORMAL)
	var access_map := {}
	for loc in ContentDB.locations():
		var lid := str(loc["id"])
		access_map[lid] = state.get_venue_access(lid)
	var map_view := StageMapView.new()
	UiKit.place(root, map_view, 0, 0, SCREEN_W, SCREEN_H)
	map_view.set_map_data(ContentDB.locations(), access_map, Loc.lang)
	map_view_ref = map_view
	for loc in ContentDB.locations():
		map_view.add_child(_make_map_hotspot(loc, access_map[str(loc["id"])], map_view))
	var paper := Color("#ffecd2")
	UiKit.place(root, UiKit.fade(paper, Color(paper,0)),0,0,1100,113)
	UiKit.place(root, UiKit.fade(Color(paper,0),paper),0,557,1100,106)
	UiKit.place(root, UiKit.fade(paper,Color("#fce7ca")),0,663,1100,97)
	var back := UiKit.vn_button("←  " + Loc.t("back"), false, 96, 44, 20)
	UiKit.style_action(back, false, true)
	back.pressed.connect(func(): sfx.click(); show_hub())
	UiKit.place(root,back,18,12,110,48)
	var day := Loc.tf("day", [int(state.state["day"])]) + "　" + state.period_name()
	UiKit.place(root,UiKit.vn_label(day, 20, UiKit.INK, true, HORIZONTAL_ALIGNMENT_RIGHT, false),800,24,260,40)
	map_detail_box = UiKit.vbox(6)
	UiKit.place(root,map_detail_box,42,652,1016,104)
	_update_map_detail("home")

func _make_map_hotspot(loc: Dictionary, access: Dictionary, map_view: StageMapView) -> Button:
	var lid := str(loc["id"])
	var b := Button.new()
	b.name = "map_hotspot_" + lid
	b.text = str(loc["name"]) if Loc.lang == "zh" else str(loc.get("name_en", loc["name"]))
	b.focus_mode = Control.FOCUS_ALL
	b.flat = true
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.size = Vector2(80, 68)
	b.position = map_view.point_for(lid) - b.size * 0.5
	for state_name in ["normal", "hover", "pressed", "focus", "disabled"]:
		b.add_theme_stylebox_override(state_name, StyleBoxEmpty.new())
	for color_name in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_disabled_color"]:
		b.add_theme_color_override(color_name, Color(0, 0, 0, 0))
	b.add_theme_font_size_override("font_size", 2)
	if screenshot_path.is_empty():
		b.mouse_entered.connect(_on_map_hotspot_hover.bind(lid, map_view))
	b.focus_entered.connect(_on_map_hotspot_hover.bind(lid, map_view))
	b.pressed.connect(_on_map_location_clicked.bind(lid, access))
	return b

func _on_map_hotspot_hover(lid: String, map_view: StageMapView) -> void:
	if map_view != null and is_instance_valid(map_view):
		map_view.set_hovered(lid)
	_update_map_detail(lid)

func _update_map_detail(loc_id: String) -> void:
	if not is_instance_valid(map_detail_box):
		return
	for c in map_detail_box.get_children():
		map_detail_box.remove_child(c)
		c.queue_free()
	var loc := ContentDB.location(loc_id)
	var access := state.get_venue_access(loc_id)
	var row := UiKit.hbox(18)
	map_detail_box.add_child(row)
	var name_txt := str(loc["name"] if Loc.lang == "zh" else loc.get("name_en",loc["name"]))
	row.add_child(UiKit.vn_label(name_txt, 32, UiKit.INK, true, HORIZONTAL_ALIGNMENT_LEFT, false))
	var dist := UiKit.vn_label("%.1f km" % float(loc["distance"]), 19, Color("#815538"), true, HORIZONTAL_ALIGNMENT_LEFT, false)
	dist.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(dist)
	row.add_child(UiKit.spacer())
	var detail := str(access.get("reason",""))
	if bool(access.get("ok",false)):
		var present := state.get_present_characters(loc_id)
		var info := PackedStringArray()
		if loc_id == "store":
			info.append(Loc.t("shop_time_note"))
		else:
			if not present.is_empty():
				info.append(_names_join(present))
			if loc_id == "home":
				info.append(Loc.tf("map_radius", [float(state.get_effects()["radius_km"])]))
			elif state.get_available_cards(loc_id).is_empty():
				info.append(Loc.t("no_cards"))
			else:
				info.append(Loc.t("available_cards"))
		detail = "    ·    ".join(info)
		var enter := UiKit.vn_button(Loc.t("enter") + "    →", false, 118, 44, 22)
		UiKit.style_action(enter,false,true)
		enter.pressed.connect(_on_map_location_clicked.bind(loc_id,access))
		row.add_child(enter)
	map_detail_box.add_child(UiKit.vn_label(detail,17,Color("#634532"),false))

func _on_map_location_clicked(loc_id: String, access: Dictionary) -> void:
	if not bool(access.get("ok", false)):
		sfx.deny()
		_update_map_detail(loc_id)
		return
	sfx.click()
	if loc_id == "store":
		show_shop()
	else:
		show_venue(loc_id)

# ------------------------------------------------------------ 商店（地图上的杂货商店）
func show_shop() -> void:
	var access := state.get_venue_access("store")
	if not bool(access.get("ok", false)):
		show_map()
		return
	current_screen = "shop"
	has_active_game = true
	_close_overlays()
	var p := clampi(int(state.state["period"]), 0, 2)
	_set_bg("store", p)
	var root := _new_screen(true)
	UiKit.place(root,UiKit.fade(Color("#241a1b38"),Color("#241a1bc4")),0,0,1100,760)
	_side_page(root,350)
	var back := UiKit.vn_button("←  " + Loc.t("back"),false,105,44,18)
	back.pressed.connect(func(): show_map())
	UiKit.place(root,back,39,31,114,48)
	var title := ContentDB.location("store")
	UiKit.place(root, UiKit.vn_label(str(title["name"] if Loc.lang == "zh" else title["name_en"]),29,UiKit.WHITE,true),54,119,366,51)
	var info := _ledger(root,54,218,336,450,17)
	var shelf := Control.new()
	UiKit.place(root,shelf,428,130,656,435)
	var upgrades := ContentDB.upgrades()
	for i in upgrades.size():
		var up: Dictionary = upgrades[i]
		if not _on_shelf(up):
			continue
		var item := ShelfItem.new(up, false)
		item.pressed.connect(_inspect_item.bind(item,shelf,info))
		item.focus_entered.connect(_inspect_item.bind(item,shelf,info))
		UiKit.place(shelf,item,(i%5)*130, floori(i/5.0)*144,126,130)
	if shelf.get_child_count() > 0:
		var selected := shelf.get_node_or_null("shelf_" + shop_selected)
		_inspect_item(selected if selected != null else shelf.get_child(0),shelf,info)
	var status := "¥%d    ·    %s    ·    %s" % [state.state["cash"],state.period_name(),Loc.t("shop_time_note")]
	UiKit.place(root,UiKit.vn_label(status,17,UiKit.WHITE,false,HORIZONTAL_ALIGNMENT_RIGHT),425,639,614,38)
	var slots := ("设备 %d/3    身份 %d/1    月费 ¥%d" if Loc.lang == "zh" else "Gear %d/3    ID %d/1    Monthly ¥%d") % [_active_count("gear"), _active_count("identity"), state.get_effects()["monthly_fee"]]
	UiKit.place(root,UiKit.vn_label(slots,15,Color("#e4c8ab"),false,HORIZONTAL_ALIGNMENT_RIGHT),425,677,614,38)

# Filter undiscovered stock only. Affordability, exclusions and slot limits
# remain visible in the description and are enforced by GameState.can_buy.
func _on_shelf(up: Dictionary) -> bool:
	var id := str(up["id"])
	if state.state["owned"].has(id) or state.state["consumed"].has(id):
		return true
	var unlock: Dictionary = up.get("unlock", {})
	for key in ["month","day"]:
		if int(state.state[key]) < int(unlock.get("min_" + key,1)):
			return false
	for key in ["skill","affinity"]:
		for target in unlock.get(key,{}):
			if int(state.state[key].get(target,0)) < int(unlock[key][target]):
				return false
	for required in unlock.get("requires_consumed",[]):
		if not state.state["consumed"].has(required):
			return false
	return true

func _inspect_item(item: ShelfItem, shelf: Control, info: VBoxContainer) -> void:
	if shop_selected == item.item_id and info.get_child_count() > 0:
		return
	shop_selected = item.item_id
	for other in shelf.get_children():
		other.selected = other == item
		other.queue_redraw()
	for child in info.get_children():
		info.remove_child(child)
		child.queue_free()
	var id := item.item_id
	var up := ContentDB.upgrade(id)
	var en := Loc.lang == "en"
	var owned: bool = state.state["owned"].has(id)
	var active: bool = owned and bool(state.state["owned"][id].get("active",false))
	var consumed: bool = state.state["consumed"].has(id)
	var subtitle := str(up["category_en" if en else "category"])
	if owned or consumed:
		subtitle += "    ·    " + Loc.t("consumed" if consumed else ("active" if active else "inactive"))
	_caption(info,subtitle)
	info.add_child(UiKit.vn_label(item.label,32,UiKit.WHITE,true))
	var price := "¥%d" % int(up["price"])
	if int(up.get("monthly_fee",0)) > 0:
		price += ("    +    ¥%d / month" if en else "    +    月费 ¥%d") % up["monthly_fee"]
	info.add_child(UiKit.vn_label(price,23,UiKit.GOLD,true))
	info.add_child(UiKit.hsep(Color("#eac49855")))
	info.add_child(UiKit.vn_label(str(up.get("countable_en" if en else "countable","")),17,Color("#efdbc3")))
	info.add_child(UiKit.spacer())
	var action: Button
	if owned:
		action = UiKit.vn_button(Loc.t("unequip" if active else "equip"),true,150,46,20)
		action.pressed.connect(_toggle_equip.bind(id))
	elif not consumed:
		var access := state.can_buy(id)
		if access.get("ok",false):
			action = UiKit.vn_button(Loc.t("buy") + " ¥%d" % up["price"],true,155,46,20)
			action.pressed.connect(_buy_upgrade.bind(id))
		else:
			info.add_child(UiKit.vn_label(str(access.get("reason","")),16,Color("#f2b596")))
	if action != null:
		action.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		info.add_child(action)

func _buy_upgrade(id: String) -> void:
	var res := state.purchase_with_time(id)
	if res.get("ok", false):
		sfx.buy()
		toast(str(res.get("message", "已购买")) + " · " + Loc.t("shop_time_note"))
		_autosave()
		if int(state.state["period"]) > 2:
			show_daily()
		else:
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
func _present_locations(char_id: String) -> Array:
	var out := []
	for loc in ContentDB.locations():
		if state.get_present_characters(str(loc["id"])).has(char_id):
			out.append(str(loc["name"]) if Loc.lang == "zh" else str(loc.get("name_en", loc["name"])))
	return out

func show_characters(animate: bool = true) -> void:
	current_screen = "characters"
	has_active_game = true
	_set_bg("park",1)
	var root := _new_screen(animate)
	UiKit.place(root,UiKit.fade(Color("#36232535"),Color("#21171aed")),0,0,1100,760)
	_side_page(root,627)
	var header := _panel_header(Loc.t("player_record"),func(): show_hub())
	UiKit.place(root,header,47,45,550,52)
	var names := ScrollContainer.new()
	names.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	names.follow_focus = true
	UiKit.place(root,names,59,142,172,562)
	var list := UiKit.vbox(10)
	names.add_child(list)
	var met := []
	for ch in ContentDB.characters():
		if state.is_met(str(ch["id"])):
			met.append(str(ch["id"]))
	if not characters_selected in met:
		characters_selected = str(met[0]) if not met.is_empty() else ""
	for cid in met:
		var ch := ContentDB.character(cid)
		var b := UiKit.vn_button(str(ch["name"] if Loc.lang == "zh" else ch["name_en"]),cid == characters_selected,141,43,19)
		b.name = "char_btn_" + cid
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.pressed.connect(_on_character_selected.bind(cid))
		list.add_child(b)
		if cid == characters_selected:
			names.ensure_control_visible.call_deferred(b)
	if characters_selected.is_empty():
		UiKit.place(root,UiKit.vn_label(Loc.t("empty_diary"),21,Color("#ead4bb"),true),82,311,520,80)
		return
	var cid := characters_selected
	var ch := ContentDB.character(cid)
	var detail := _ledger(root,264,139,420,558,15)
	var caption := str(ch["name"] if Loc.lang == "zh" else ch["name_en"])
	detail.add_child(UiKit.vn_label(caption,40,UiKit.WHITE,true))
	var role := str(ch["role"] if Loc.lang == "zh" else ch["role_en"])
	var location := "、".join(_present_locations(cid))
	detail.add_child(UiKit.vn_label(role + ("    ·    " + location if location != "" else ""),16,UiKit.GOLD))
	detail.add_child(UiKit.hsep(Color("#e7c09955")))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	detail.add_child(scroll)
	var notes := UiKit.vbox(13)
	notes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(notes)
	for note in state.unlocked_notes(cid):
		if not note["unlocked"]:
			continue
		var kind := "note_said" if note["kind"] == "said" else "note_impression"
		notes.add_child(UiKit.vn_label(Loc.t(kind),14,Color("#d6aa82")))
		notes.add_child(UiKit.vn_label(str(note["zh" if Loc.lang == "zh" else "en"]),19,UiKit.WHITE,true))
	var summary := Loc.tf("contacts_count",[state.contacts_for(cid)]) + "    ·    " + Loc.t("affinity_label") + "  %d/100" % state.state["affinity"].get(cid,0)
	detail.add_child(UiKit.vn_label(summary,16,Color("#edca9e")))
	_add_silhouette(root,cid,_silhouette_color(cid),false,Vector2(696,117),Vector2(400,469))
	UiKit.place(root,UiKit.fade(Color("#20181a00"),Color("#23191b")),663,426,437,158)
	UiKit.place(root,UiKit.fade(Color("#23191b"),Color("#23191b00")),663,584,437,176)

func _on_character_selected(cid: String) -> void:
	if state.is_met(cid):
		sfx.click()
		characters_selected = cid
		show_characters(false)

# ------------------------------------------------------------ 设置
func _settings_back(return_to: String) -> void:
	if return_to == "hub" and has_active_game:
		show_hub()
	else:
		show_title()

func _toggle_label(on: bool) -> String:
	if Loc.lang == "en":
		return "  On" if on else "  Off"
	return "　开" if on else "　关"

func show_settings(return_to: String = "title") -> void:
	current_screen = "settings"
	settings_return = return_to
	_close_overlays()
	_set_bg("home" if return_to == "hub" else "title", 1)
	var holder := _new_panel_screen(TRANSITION_NORMAL, 0.64)
	_side_page(holder, 665)
	var margin := _panel_margin(holder, 65, 92, 455, 65)
	var v := UiKit.vbox(10)
	margin.add_child(v)
	v.add_child(_panel_header(Loc.t("settings_title"), func(): _settings_back(return_to)))
	v.add_child(UiKit.spacer(Vector2(0,30),false))
	var pv := UiKit.vbox(21)
	v.add_child(pv)
	var settings: Dictionary = state.state["settings"]
	# 音量
	var vol_row := UiKit.vbox(2)
	var vol_head := UiKit.hbox(8)
	vol_head.add_child(UiKit.vn_label(Loc.t("setting_volume"), 17, Color("#fff6e3"), true, HORIZONTAL_ALIGNMENT_LEFT, false))
	vol_head.add_child(UiKit.spacer())
	var vol_label := UiKit.vn_label("%d%%" % int(settings.get("volume", 80)), 15, UiKit.GOLD, true, HORIZONTAL_ALIGNMENT_RIGHT, false)
	vol_head.add_child(vol_label)
	vol_row.add_child(vol_head)
	var slider := UiKit.vn_slider(float(settings.get("volume", 80)), 0, 100, 5)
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
	# 文字速度
	var speed_row := UiKit.vbox(2)
	var speed_head := UiKit.hbox(8)
	speed_head.add_child(UiKit.vn_label(Loc.t("setting_text_speed"), 17, Color("#fff6e3"), true, HORIZONTAL_ALIGNMENT_LEFT, false))
	speed_head.add_child(UiKit.spacer())
	var speed_label := UiKit.vn_label("%d" % int(settings.get("text_speed", 45)), 15, UiKit.GOLD, true, HORIZONTAL_ALIGNMENT_RIGHT, false)
	speed_head.add_child(speed_label)
	speed_row.add_child(speed_head)
	var speed_slider := UiKit.vn_slider(float(settings.get("text_speed", 45)), 15, 90, 5)
	speed_slider.value_changed.connect(func(val):
		state.set_setting("text_speed", int(val))
		typing_speed = float(int(val))
		speed_label.text = "%d" % int(val)
		SaveSystem.save_settings(state.state["settings"].duplicate(true))
		if has_active_game:
			_autosave()
	)
	speed_row.add_child(speed_slider)
	pv.add_child(speed_row)
	pv.add_child(UiKit.hsep(UiKit.rgba("#f4ead9", 0.12)))
	# 静音 / 震动
	var switches := UiKit.hbox(10)
	var mute_on := bool(settings.get("mute", false))
	var mute_btn := UiKit.vn_button(Loc.t("setting_mute") + _toggle_label(mute_on), mute_on, 0, 40, 17)
	mute_btn.pressed.connect(func():
		sfx.click()
		state.set_setting("mute", not mute_on)
		_apply_settings_everywhere()
		if has_active_game:
			_autosave()
		show_settings(return_to)
	)
	switches.add_child(mute_btn)
	var vib_on := bool(settings.get("vibration", true))
	var vib_btn := UiKit.vn_button(Loc.t("setting_vibration") + _toggle_label(vib_on), vib_on, 0, 40, 17)
	vib_btn.pressed.connect(func():
		sfx.click()
		state.set_setting("vibration", not vib_on)
		_apply_settings_everywhere()
		if has_active_game:
			_autosave()
		show_settings(return_to)
	)
	switches.add_child(vib_btn)
	pv.add_child(switches)
	# 语言
	var lang_row := UiKit.hbox(10)
	var lang_lbl := UiKit.vn_label(Loc.t("setting_language"), 17, Color("#fff6e3"), true, HORIZONTAL_ALIGNMENT_LEFT, false)
	lang_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lang_row.add_child(lang_lbl)
	var zh_btn := UiKit.vn_button("简体中文", Loc.lang == "zh", 120, 38, 16)
	zh_btn.pressed.connect(func():
		sfx.click()
		state.set_setting("language", "zh")
		_apply_settings_everywhere()
		if has_active_game:
			_autosave()
		show_settings(return_to)
	)
	lang_row.add_child(zh_btn)
	var en_btn := UiKit.vn_button("English", Loc.lang == "en", 120, 38, 16)
	en_btn.pressed.connect(func():
		sfx.click()
		state.set_setting("language", "en")
		_apply_settings_everywhere()
		if has_active_game:
			_autosave()
		show_settings(return_to)
	)
	lang_row.add_child(en_btn)
	pv.add_child(lang_row)
	pv.add_child(UiKit.hsep(UiKit.rgba("#f4ead9", 0.12)))
	# 难度
	var diff_row := UiKit.hbox(10)
	var diff_lbl := UiKit.vn_label("难度" if Loc.lang == "zh" else "Difficulty", 17, Color("#fff6e3"), true, HORIZONTAL_ALIGNMENT_LEFT, false)
	diff_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	diff_row.add_child(diff_lbl)
	for id in ["choice", "read", "memorize"]:
		var b := UiKit.vn_button(Loc.t("difficulty_" + id), str(state.state["difficulty"]) == id, 118, 38, 15)
		b.pressed.connect(_on_settings_difficulty.bind(id, return_to))
		diff_row.add_child(b)
	pv.add_child(diff_row)

func _on_settings_difficulty(id: String, return_to: String) -> void:
	sfx.click()
	state.state["difficulty"] = id
	if has_active_game:
		_autosave()
	show_settings(return_to)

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
		return "剧情 / 练习"
	var venue := str(card["venue"])
	var say_count := 0
	for b in card.get("beats", []):
		if b.get("type", "") == "say":
			say_count += 1
	var hi := state.calc_beat_pay(venue, "clear") * say_count
	var lo := state.calc_beat_pay(venue, "fuzzy") * say_count
	return "¥%d–¥%d" % [lo, hi]

func _build_venue_card(card: Dictionary) -> PanelContainer:
	var is_work := str(card.get("kind", "story")) == "work"
	var col := Color("#edb46e") if is_work else Color("#9fc0a9")
	var panel := UiKit.vn_panel(Color.TRANSPARENT, Color.TRANSPARENT, 0, 3)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var h := UiKit.hbox(14)
	panel.add_child(h)
	var cv := UiKit.vbox(3)
	cv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(cv)
	var title := str(card.get("title_en" if Loc.lang == "en" else "title", ""))
	var heading := UiKit.vn_label(title, 23, UiKit.WHITE, true)
	heading.name = "VenueTitle"
	cv.add_child(heading)
	var summary := str(card.get("summary_en", card.get("summary", "")) if Loc.lang == "en" else card.get("summary", ""))
	cv.add_child(UiKit.vn_label(summary, 15, Color("#d9c9b4"), false, HORIZONTAL_ALIGNMENT_LEFT, true))
	var meta := ("体力 -%d" if Loc.lang == "zh" else "Energy -%d") % state.energy_cost_for(card)
	if is_work:
		meta += " · " + _card_pay_preview(card)
	cv.add_child(UiKit.vn_label(meta, 12, col.lightened(0.28), false, HORIZONTAL_ALIGNMENT_LEFT, true))
	var b := UiKit.vn_button(Loc.t("start_card"), is_work, 120, 40, 16)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(func(): _start_card(str(card["id"])))
	h.add_child(b)
	return panel

func show_venue(venue_id: String) -> void:
	current_screen = "venue"
	has_active_game = true
	_close_overlays()
	var loc := ContentDB.location(venue_id)
	_set_bg(venue_id)
	var holder := _new_screen(true)
	_side_page(holder, 629)
	var margin := _panel_margin(holder, 50, 62, 450, 50)
	var v := UiKit.vbox(8)
	margin.add_child(v)
	var loc_name := str(loc.get("name", venue_id)) if Loc.lang == "zh" else str(loc.get("name_en", loc.get("name", venue_id)))
	v.add_child(_panel_header(loc_name, func(): show_map(), state.weekday_label() + "   " + state.period_name()))
	v.add_child(UiKit.spacer(Vector2(0,20),false))
	var access := state.get_venue_access(venue_id)
	var present := state.get_present_characters(venue_id)
	var info_row := UiKit.hbox(12)
	var pr := UiKit.vn_label((Loc.t("present_here") + " · " + _names_join(present)) if not present.is_empty() else ("现在没有熟人在场" if Loc.lang == "zh" else "No one you know here now"), 14, Color("#d9c9b4") if not present.is_empty() else Color(0.957, 0.918, 0.851, 0.5), false, HORIZONTAL_ALIGNMENT_LEFT, true)
	pr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_row.add_child(pr)
	if not bool(access.get("ok", false)):
		info_row.add_child(UiKit.vn_label(str(access.get("reason", "")), 14, Color("#f0b6a6"), false, HORIZONTAL_ALIGNMENT_RIGHT, true))
	v.add_child(info_row)
	if str(loc.get("kind", "")) == "work":
		var cw := state.can_work_at(venue_id)
		var skill_n := int(state.state["skill"].get(venue_id, 0))
		var work_txt := "本店 ¥%d/单 · 熟练度 %d（%s）" % [int(loc.get("base_price", 0)), skill_n, state.get_skill_tier_label(skill_n)]
		if not bool(cw.get("ok", false)):
			work_txt += " · " + str(cw.get("reason", ""))
		elif int(state.state["energy"]) < int(state.cfg.get("energy_cost_per_order", 22)):
			work_txt += " · 体力不足"
		v.add_child(UiKit.vn_label(work_txt, 13, Color(0.957, 0.918, 0.851, 0.62), false, HORIZONTAL_ALIGNMENT_LEFT, true))
	var cards := state.get_available_cards(venue_id)
	if cards.is_empty():
		v.add_child(UiKit.spacer())
		v.add_child(UiKit.vn_label(Loc.t("no_cards"), 18, Color("#fff6e3"), true))
		v.add_child(UiKit.spacer())
	else:
		var scroll := ScrollContainer.new()
		scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		v.add_child(scroll)
		scroll.follow_focus = true
		var list := UiKit.vbox(19)
		list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.add_child(list)
		for c in cards:
			list.add_child(UiKit.hsep(Color("#ecc49244")))
			list.add_child(_build_venue_card(c))
	if venue_id == "home":
		var rest_panel := UiKit.vn_panel(Color.TRANSPARENT, Color.TRANSPARENT, 0, 2)
		var rh := UiKit.hbox(12)
		rest_panel.add_child(rh)
		var rl := UiKit.vn_label(Loc.t("rest_action"), 14, Color("#e3d6c2"), false, HORIZONTAL_ALIGNMENT_LEFT, true)
		rl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rh.add_child(rl)
		var rb := UiKit.vn_button("歇一会儿" if Loc.lang == "zh" else "Rest a while", true, 130, 38, 15)
		rb.pressed.connect(func(): _do_rest())
		rh.add_child(rb)
		v.add_child(rest_panel)

# ------------------------------------------------------------ 场景（视觉小说舞台）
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
		"input_active": false, "use_keyboard": true, "text_hidden": false,
		"history": [], "last_history_key": "", "beat_just_entered": false,
		"voice_error": "",
	}
	if str(state.state["difficulty"]) != "choice":
		voice.prepare()
	scene["use_keyboard"] = not voice.is_available()
	_enter_scene_beat(0)
	sfx.click()
	show_scene()

func _enter_scene_beat(index: int) -> void:
	scene["idx"] = index
	scene["beat_locked"] = false
	scene["current_result"] = {}
	scene["options"] = []
	scene["input_active"] = false
	scene["text_hidden"] = false
	scene["voice_error"] = ""
	scene["beat_just_entered"] = true
	scene["use_keyboard"] = not voice.is_available()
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

func _add_silhouette(layer: Control, char_id: String, color: Color, dimmed: bool, pos: Vector2, sz: Vector2, flipped: bool = false) -> void:
	var sil := CharacterSilhouette.new()
	sil.set_character(char_id, color, dimmed, flipped)
	sil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(sil)
	sil.position = pos
	sil.size = sz

# Count lines in the rendered dialogue, not button presses or retries.
func _line_breaks(value: String, limit: int = 44) -> String:
	if value.length() <= limit:
		return value
	var lines := PackedStringArray()
	var rest := value
	while rest.length() > limit:
		var cut := rest.rfind(" ", limit)
		if cut < 1:
			cut = limit
		lines.append(rest.left(cut))
		rest = rest.substr(cut).strip_edges()
	lines.append(rest)
	return "\n".join(lines)

func _framing(beats: Array, index: int) -> int:
	var lines := 0
	for i in range(mini(index, beats.size())):
		for key in ["npc_en","target_en"]:
			var line := str(beats[i].get(key, ""))
			if not line.is_empty():
				lines += _line_breaks(line).count("\n") + 1
	return int(lines / 7.0) % 3

func _scene_silhouette_layer(root: Control, beat: Dictionary) -> void:
	var speaker := str(beat.get("speaker", ""))
	if speaker in ["", "narrator"]:
		return
	var pose := bg_art.framing
	var height := [414.0, 455.0, 414.0]
	var baseline := 466.0 if scene["venue"] == "cafe" else 511.0
	if pose == 1:
		baseline = baseline * 1.13 - 44
	elif pose == 2:
		baseline = baseline * 1.24 - 44
	var x := 697.0 if pose != 2 else 70.0
	_add_silhouette(root, speaker, _speaker_color(beat), false, Vector2(x, baseline - height[pose]), Vector2(395,height[pose]), pose == 2)

func _record_scene_history(beat: Dictionary, idx: int) -> void:
	if beat.is_empty():
		return
	var key := "%d:%s" % [idx, str(beat.get("type", ""))]
	if str(scene.get("last_history_key", "")) == key:
		return
	scene["last_history_key"] = key
	var en := str(beat.get("npc_en", ""))
	var zh := str(beat.get("npc_zh", ""))
	if en == "" and zh == "":
		return
	var arr: Array = scene.get("history", [])
	arr.append({"speaker": _speaker_name(beat), "en": en, "zh": zh})
	scene["history"] = arr

func _caption(v: Control, name_text: String) -> void:
	var heading := UiKit.hbox(16)
	heading.add_child(UiKit.vn_label(name_text, 18, UiKit.GOLD, true, HORIZONTAL_ALIGNMENT_LEFT, false))
	var rule := UiKit.hsep(Color("#edbe8066"))
	rule.custom_minimum_size.x = 96
	rule.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	rule.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	heading.add_child(rule)
	v.add_child(heading)

func _print_line(v: Control, line: String, translation: String = "", animate: bool = false, compact: bool = false) -> void:
	var english := line.to_lower() != line.to_upper()
	var body := _line_breaks(line) if english else line
	var font_size := 22 if compact else 32
	if not english and line.length() > 24:
		body = line.left(23) + "\n" + line.substr(23)
	var primary := UiKit.vn_label(body, font_size, UiKit.WHITE, true, HORIZONTAL_ALIGNMENT_LEFT, true)
	primary.add_theme_constant_override("line_spacing", 3)
	v.add_child(primary)
	if animate:
		primary.visible_characters = 0
		typing_labels.append([primary, body.length()])
	if translation != "" and translation != line:
		var sub := UiKit.vn_label(translation, 16 if compact else 18, Color("#e3cdb5"))
		v.add_child(sub)
		if animate:
			sub.visible_characters = 0
			typing_labels.append([sub, translation.length()])

func _render_answer_input() -> Control:
	var row := UiKit.hbox(10)
	var voice_ok := voice.is_available()
	var use_kb := (not voice_ok) or bool(scene.get("use_keyboard", true))
	if not use_kb:
		row.add_child(UiKit.spacer())
		var status := UiKit.vn_label("", 16, Color("#f6d5b1"), false, HORIZONTAL_ALIGNMENT_RIGHT, false)
		status.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mic_status_label = status
		row.add_child(status)
		var mic := UiKit.vn_button(Loc.t("hold_to_speak"), false, 116, 44, 17)
		mic.focus_mode = Control.FOCUS_NONE
		mic.button_down.connect(_start_voice_hold)
		mic.button_up.connect(_release_voice_hold)
		row.add_child(mic)
		var kb_btn := UiKit.vn_button(Loc.t("use_keyboard"), false, 110, 34, 13)
		kb_btn.focus_mode = Control.FOCUS_NONE
		kb_btn.pressed.connect(func(): scene["use_keyboard"] = true; show_scene(false))
		row.add_child(kb_btn)
		if str(scene.get("voice_error", "")) != "":
			row.add_child(UiKit.vn_label(Loc.t("voice_fallback"), 12, Color("#e5a35c"), false, HORIZONTAL_ALIGNMENT_LEFT, false))
	else:
		var le := UiKit.vn_line_edit(Loc.t("your_answer"))
		le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		le.custom_minimum_size = Vector2(0, 44)
		le.text_submitted.connect(_on_say_submit)
		answer_input = le
		row.add_child(le)
		var submit := UiKit.vn_button(Loc.t("submit"), true, 126, 44, 17)
		submit.focus_mode = Control.FOCUS_NONE
		submit.pressed.connect(func(): _on_say_submit(le.text))
		row.add_child(submit)
		if voice_ok:
			var vbtn := UiKit.vn_button(Loc.t("use_voice"), false, 100, 34, 13)
			vbtn.focus_mode = Control.FOCUS_NONE
			vbtn.pressed.connect(func(): scene["use_keyboard"] = false; show_scene(false))
			row.add_child(vbtn)
	return row

func _render_judged_block() -> Control:
	var v := UiKit.vbox(6)
	var result: Dictionary = scene["current_result"]
	var outcome := str(result.get("outcome", ""))
	var tier := str(result.get("tier", "fail"))
	var tier_col := Color("#9fd08a") if tier == "clear" else (UiKit.GOLD if tier == "basic" else (Color("#e5a35c") if tier == "fuzzy" else Color("#e57a66")))
	var label_txt := Judge.tier_display_i18n(tier)
	if outcome == "unclear":
		label_txt = Loc.t("tier_unclear")
		tier_col = Color("#e57a66")
	elif outcome == "wrong":
		label_txt = Loc.t("tier_wrong")
		tier_col = Color("#e57a66")
	var head := UiKit.hbox(10)
	head.add_child(UiKit.vn_label(label_txt, 26, tier_col, true, HORIZONTAL_ALIGNMENT_LEFT, false))
	head.add_child(UiKit.spacer())
	if not bool(scene["is_story"]):
		if int(result.get("pay", 0)) > 0:
			head.add_child(UiKit.vn_label("+¥%d" % int(result["pay"]), 22, Color("#fff6e3"), true, HORIZONTAL_ALIGNMENT_RIGHT, false))
		if int(result.get("skill_gain", 0)) > 0:
			head.add_child(UiKit.vn_label("+%d" % int(result.get("skill_gain", 0)), 13, Color("#b9d9a8"), false, HORIZONTAL_ALIGNMENT_RIGHT, false))
	v.add_child(head)
	var extra := ""
	if outcome == "wrong":
		var sel := str(result.get("selected_text", ""))
		if sel != "":
			extra = "“%s”" % sel
	elif outcome == "unclear":
		if str(result.get("free_text", "")) != "":
			extra = "“%s”" % str(result.get("free_text", ""))
	if extra != "":
		var heard := UiKit.vn_label(extra, 14, Color("#f3e8d5"), true, HORIZONTAL_ALIGNMENT_LEFT, false)
		heard.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		heard.tooltip_text = extra
		heard.mouse_filter = Control.MOUSE_FILTER_PASS
		v.add_child(heard)
	var row := UiKit.hbox(10)
	if (outcome == "unclear" or outcome == "wrong" or tier == "fail") and _can_retry():
		var rb := UiKit.vn_button(_retry_state_text(), false, 190, 34, 13)
		rb.focus_mode = Control.FOCUS_NONE
		rb.pressed.connect(func(): _scene_retry())
		row.add_child(rb)
	row.add_child(UiKit.spacer())
	row.add_child(UiKit.vn_label("↓", 12, Color(0.957, 0.918, 0.851, 0.55), false, HORIZONTAL_ALIGNMENT_RIGHT, false))
	v.add_child(row)
	return v

func _render_scene_dialog() -> PanelContainer:
	var panel := UiKit.vn_panel(Color.TRANSPARENT, Color.TRANSPARENT, 0, 0)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := UiKit.vbox(6)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(v)
	var beat := _current_beat()
	if beat.is_empty():
		_render_choice_dialog(v, scene["card"])
		return panel
	var difficulty := str(state.state["difficulty"])
	var choice: bool = difficulty == "choice" and beat.get("type") == "say"
	var active: bool = bool(scene["input_active"]) and not choice
	var locked := bool(scene["beat_locked"])
	var animate := not locked and not active and bool(scene.get("beat_just_entered", false))
	if active or locked:
		_caption(v, Loc.t("your_line"))
		var zh := str(beat.get("target_zh",""))
		if difficulty == "memorize" and not locked:
			_print_line(v, zh)
		else:
			_print_line(v, str(beat.get("target_en","")), zh, false, locked)
		v.add_child(UiKit.spacer())
		v.add_child(_render_judged_block() if locked else _render_answer_input())
		return panel
	var speaker := _speaker_name(beat)
	if not speaker.is_empty():
		_caption(v, speaker)
	var en := str(beat.get("npc_en", ""))
	var zh := str(beat.get("npc_zh", ""))
	_print_line(v, en if not en.is_empty() else zh, zh, animate, choice)
	if choice:
		v.add_theme_constant_override("separation", 4)
		for option in scene["options"]:
			var button := UiKit.vn_button("›   " + str(option), false, 0, 35, 18)
			button.alignment = HORIZONTAL_ALIGNMENT_LEFT
			button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			button.pressed.connect(_on_say_option.bind(str(option)))
			v.add_child(button)
	else:
		v.add_child(UiKit.spacer())
		var hint := "↓"
		if beat.get("type") == "say":
			hint = Loc.t("tap_to_speak")
		v.add_child(UiKit.vn_label(hint, 14, Color("#e7cda8"), true, HORIZONTAL_ALIGNMENT_RIGHT, false))
	return panel

func _render_choice_dialog(v: Control, card: Dictionary) -> void:
	var choices: Array = card.get("choices", [])
	if choices.is_empty():
		v.add_child(UiKit.vn_label("这一场结束了。" if Loc.lang == "zh" else "The scene ends here.", 20, Color("#fff6e3"), false, HORIZONTAL_ALIGNMENT_LEFT, true))
		var row0 := UiKit.hbox()
		row0.add_child(UiKit.spacer())
		row0.add_child(UiKit.vn_label("▼ " + Loc.t("click_finish"), 12, Color(0.957, 0.918, 0.851, 0.55), false, HORIZONTAL_ALIGNMENT_RIGHT, false))
		v.add_child(row0)
		return
	var ch0: Dictionary = choices[0]
	v.add_child(UiKit.vn_label(str(ch0.get("prompt", "")), 22, Color("#fff6e3"), true, HORIZONTAL_ALIGNMENT_LEFT, true))
	if Loc.lang == "en" and ch0.has("prompt_en"):
		v.add_child(UiKit.vn_label(str(ch0.get("prompt_en", "")), 14, Color("#d9c9b4"), false, HORIZONTAL_ALIGNMENT_LEFT, true))
	if bool(scene.get("choice_done", false)):
		v.add_child(UiKit.vn_label("你选择了：%s" % str(scene.get("choice_option_text", "")), 14, UiKit.GOLD, true, HORIZONTAL_ALIGNMENT_LEFT, true))
		v.add_child(UiKit.vn_label(str(scene.get("choice_result_text", "")), 19, Color("#fff6e3"), true, HORIZONTAL_ALIGNMENT_LEFT, true))
		var row := UiKit.hbox()
		row.add_child(UiKit.spacer())
		row.add_child(UiKit.vn_label("↓", 12, Color(0.957, 0.918, 0.851, 0.55), false, HORIZONTAL_ALIGNMENT_RIGHT, false))
		v.add_child(row)
	else:
		var opts: Array = ch0.get("options", [])
		for i in range(opts.size()):
			var opt: Dictionary = opts[i]
			var txt := str(opt.get("text", ""))
			if Loc.lang == "en" and opt.has("text_en"):
				txt = str(opt.get("text_en", ""))
			var b := UiKit.vn_button("›    " + txt, false, 0, 49, 21)
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			b.focus_mode = Control.FOCUS_NONE
			b.pressed.connect(_on_story_choice.bind(i))
			v.add_child(b)

func show_scene(fade: bool = true) -> void:
	current_screen = "scene"
	has_active_game = true
	var card: Dictionary = scene["card"]
	var venue_id := str(scene["venue"])
	var p := int(state.state["period"])
	_set_bg(venue_id, p if p <= 2 else 2)
	var beats: Array = scene["beats"]
	var idx := int(scene["idx"])
	var cur_beat: Dictionary = {} if idx >= beats.size() else beats[idx]
	var duration := TRANSITION_EMPHASIS if bool(scene.get("is_story", false)) or idx >= beats.size() - 1 else TRANSITION_NORMAL
	bg_art.framing = _framing(beats, idx)
	var change_shot := idx == 0 or bg_art.framing != _framing(beats, idx-1)
	var root := _new_screen(fade and change_shot, duration)
	if fade and change_shot:
		bg_art.modulate = Color("#493939")
		root.create_tween().tween_property(bg_art,"modulate",Color.WHITE,duration).set_trans(Tween.TRANS_SINE)
	typing_labels = []
	answer_input = null
	dialogue_panel = null
	mic_status_label = null
	corner_stat = null
	stage_click_catcher = null
	var catcher := Control.new()
	catcher.mouse_filter = Control.MOUSE_FILTER_STOP
	catcher.gui_input.connect(_on_stage_gui_input)
	root.add_child(catcher)
	UiKit.full_rect(catcher)
	stage_click_catcher = catcher
	_scene_silhouette_layer(root, cur_beat)
	_record_scene_history(cur_beat, idx)
	if not bool(scene.get("text_hidden", false)):
		UiKit.place(root, UiKit.fade(Color("#21171900"), Color("#26191af9")), 0, 382, SCREEN_W, 149)
		UiKit.place(root, UiKit.fade(Color("#26191af9"), Color("#21191a")), 0, 531, SCREEN_W, 229)
	var stat_label := UiKit.vn_label("", 13, Color(0.957, 0.918, 0.851, 0.85), false, HORIZONTAL_ALIGNMENT_RIGHT, false)
	stat_label.position = Vector2(696, 484)
	stat_label.add_theme_color_override("font_color", Color("#ffe5be"))
	stat_label.size = Vector2(292, 20)
	stat_label.visible = false
	root.add_child(stat_label)
	corner_stat = stat_label
	corner_timer = 0.0
	if not bool(scene.get("text_hidden", false)):
		var panel := _render_scene_dialog()
		dialogue_panel = panel
		panel.position = Vector2(DIALOG_LEFT, DIALOG_TOP)
		panel.size = Vector2(DIALOG_W, DIALOG_H)
		root.add_child(panel)
	_start_typing()
	if typing_labels.is_empty():
		typing_active = false
	scene["beat_just_entered"] = false
	if bool(scene.get("input_active", false)) and ((not voice.is_available()) or bool(scene.get("use_keyboard", false))):
		call_deferred("_focus_answer_input")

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
	scene["input_active"] = false
	scene["text_hidden"] = false
	scene["voice_error"] = ""
	scene["beat_just_entered"] = true
	sfx.click()
	show_scene(false)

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
			scene["input_active"] = false
			scene["beat_just_entered"] = true
			sfx.click()
			show_scene(false)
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
	scene["input_active"] = false
	scene["pay_total"] = int(scene["pay_total"]) + int(result["pay"])
	scene["skill_total"] = int(scene["skill_total"]) + int(result["skill_gain"])
	sfx.result(str(result.get("tier", "fail")))
	if bool(state.state["settings"].get("vibration", true)):
		Input.vibrate_handheld(20 if str(result.get("tier", "")) == "clear" else 40)
	show_scene(false)
	_flash_corner_stat()

func _flash_corner_stat() -> void:
	if corner_stat == null or not is_instance_valid(corner_stat):
		return
	corner_stat.text = "¥%d · %s %d/%d" % [int(state.state["cash"]), Loc.t("energy"), int(state.state["energy"]), int(state.state["energy_max"])]
	corner_stat.visible = true
	corner_stat.modulate.a = 1.0
	corner_timer = 2.4

# ------------------------------------------------------------ 语音（按住说话）
func _activate_input_mode() -> void:
	if current_screen != "scene" or scene.is_empty():
		return
	var beat := _current_beat()
	if beat.is_empty() or str(beat.get("type", "")) != "say" or bool(scene.get("beat_locked", false)):
		return
	if not voice.is_available():
		voice.prepare()
	scene["input_active"] = true
	scene["voice_error"] = ""
	scene["use_keyboard"] = not voice.is_available()
	_finish_typing()
	show_scene(false)
	if bool(scene.get("use_keyboard", false)):
		call_deferred("_focus_answer_input")

func _start_voice_hold() -> void:
	if current_screen != "scene" or scene.is_empty():
		return
	var beat := _current_beat()
	if beat.is_empty() or str(beat.get("type", "")) != "say" or bool(scene.get("beat_locked", false)):
		return
	if not bool(scene.get("input_active", false)):
		_activate_input_mode()
		if not bool(scene.get("input_active", false)):
			return
	if not voice.is_available():
		scene["use_keyboard"] = true
		show_scene(false)
		return
	voice.start_hold(VoiceCapture.max_seconds_for_text(str(beat.get("target_en", ""))))

func _release_voice_hold() -> void:
	if voice.is_recording():
		voice.release_hold()

func _on_voice_recording_started() -> void:
	if mic_status_label != null and is_instance_valid(mic_status_label):
		mic_status_label.text = Loc.tf("recording", [0.0])

func _on_voice_recording_finished(pcm: PackedByteArray, reason: String) -> void:
	if current_screen != "scene" or scene.is_empty():
		return
	_handle_voice_capture(pcm, reason)

func _handle_voice_capture(pcm: PackedByteArray, reason: String) -> void:
	if current_screen != "scene" or scene.is_empty():
		return
	var beat := _current_beat()
	if beat.is_empty() or str(beat.get("type", "")) != "say" or bool(scene.get("beat_locked", false)):
		return
	if reason != "released" and reason != "silence" and reason != "max":
		toast(Loc.t("voice_unclear"))
		return
	if pcm.size() < 1600:
		toast(Loc.t("voice_unclear"))
		return
	var candidates := _voice_candidates(beat)
	var target_en := str(beat.get("target_en", ""))
	var rec := voice.recognize(pcm, candidates)
	if not bool(rec.get("ok", false)):
		scene["voice_error"] = str(rec.get("reason", "recognize_failed"))
		scene["use_keyboard"] = true
		toast("语音识别不可用，已切换键盘输入" if Loc.lang == "zh" else "Voice unavailable — typed input")
		show_scene(false)
		call_deferred("_focus_answer_input")
		return
	var ev := VoiceJudge.evaluate(target_en, candidates, str(rec.get("free_text", "")), str(rec.get("grammar_text", "")), rec.get("grammar_words", []), float(rec.get("duration", 0.0)), state.get_modifiers())
	ev["source"] = "voice"
	_apply_voice_result(ev)

func _voice_candidates(beat: Dictionary) -> Array:
	var target := str(beat.get("target_en", ""))
	var out := []
	for o in beat.get("options", []):
		if not out.has(str(o)):
			out.append(str(o))
	if not out.has(target):
		out.append(target)
	return out

## 供测试直接注入语音判定结果；真实路径由 _handle_voice_capture 调用。
func _apply_voice_result(ev: Dictionary) -> void:
	_apply_judged_result(ev)

func _on_story_choice(option_index: int) -> void:
	var opt := state.apply_choice(str(scene["card_id"]), option_index)
	if opt.is_empty():
		return
	scene["choice_done"] = true
	scene["choice_result_text"] = str(opt.get("result", ""))
	scene["choice_option_text"] = str(opt.get("text", ""))
	scene["beat_just_entered"] = false
	sfx.click()
	show_scene(false)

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

# ------------------------------------------------------------ 单末结算
func _leave_single_result() -> void:
	scene_result = {}
	scene = {}
	_autosave()
	if int(state.state["period"]) > 2:
		show_daily()
	else:
		show_hub()

func _receipt(root: Control, top: int, height: int) -> VBoxContainer:
	# A narrow slip over the room, with perforated edges and no nested cards.
	var slip := UiKit.vn_panel(Color("#f9ead1"),Color.TRANSPARENT,0,36,true)
	UiKit.place(root,slip,71,top,609,height)
	for edge in [top,top+height-2]:
		for i in 48:
			var dash := UiKit.hsep(Color("#a6704baa"))
			UiKit.place(root,dash,78+i*12.5,edge,7,1)
	var column := UiKit.vbox(14)
	slip.add_child(column)
	return column

func show_single_result() -> void:
	current_screen = "single_result"
	has_active_game = true
	_close_overlays()
	var sr := scene_result
	var card: Dictionary = sr["card"]
	var venue := ContentDB.location(str(sr["venue"]))
	_set_bg(str(sr["venue"]))
	var root := _new_screen(true, TRANSITION_EMPHASIS if bool(sr["is_story"]) else TRANSITION_NORMAL)
	root.add_child(_make_bottom_gradient(0.84))
	var pv := _receipt(root, 123, 514)
	var venue_name := str(venue.get("name", sr["venue"])) if Loc.lang == "zh" else str(venue.get("name_en", venue.get("name", sr["venue"])))
	pv.add_child(UiKit.vn_label("%s · %s · %s" % [Loc.t("single_settlement"), venue_name, str(sr.get("worked_period_label", state.period_name()))], 13, Color("#9e4224"), true, HORIZONTAL_ALIGNMENT_LEFT, false))
	pv.add_child(UiKit.vn_label(str(card.get("title", "")), 32, UiKit.INK, true, HORIZONTAL_ALIGNMENT_LEFT, true))
	if str(card.get("title_en", "")) != "":
		pv.add_child(UiKit.vn_label(str(card.get("title_en", "")), 14, Color("#78523c"), false, HORIZONTAL_ALIGNMENT_LEFT, true))
	var is_story := bool(sr["is_story"])
	var total_energy := int(sr["energy_cost"]) + int(sr["retry_energy"])
	var hourly := 0
	if not is_story:
		hourly = int(round(float(sr["pay_total"]) / 0.5))
	var stats := UiKit.hbox(10)
	if is_story:
		stats.add_child(_stat_block("场景", "剧情 / 练习"))
		stats.add_child(_stat_block("对话", "%d 句" % int(sr["say_total"])))
		stats.add_child(_stat_block("体力消耗", "%d" % total_energy))
		stats.add_child(_stat_block("剩余体力", "%d/%d" % [int(state.state["energy"]), int(state.state["energy_max"])]))
	else:
		stats.add_child(_stat_block(Loc.t("income"), state.format_money(sr["pay_total"]), Color("#9e4224")))
		stats.add_child(_stat_block(Loc.t("proficiency"), "+%d" % int(sr["skill_total"]), Color("#42675a")))
		stats.add_child(_stat_block("时薪" if Loc.lang == "zh" else "Hourly", state.format_money(hourly) + "/h"))
		stats.add_child(_stat_block("体力", "%d（剩 %d）" % [total_energy, int(state.state["energy"])]))
	pv.add_child(stats)
	pv.add_child(UiKit.hsep(Color("#8a593e55")))
	if state.state["difficulty"] == "choice" and not is_story:
		pv.add_child(UiKit.vn_label(Loc.t("skill_zero_choice"), 13, Color("#78523c"), false, HORIZONTAL_ALIGNMENT_LEFT, true))
	pv.add_child(UiKit.vn_label(Loc.tf("lines_spoken", [int(sr["say_total"])]), 15, UiKit.INK))
	var gains: Dictionary = sr["gains"]
	var gain_texts := []
	for ch in gains.get("affinity", {}).keys():
		var c := ContentDB.character(str(ch))
		var d := int(gains["affinity"][ch])
		if d != 0:
			gain_texts.append("%s %+d" % [c.get("name", ch), d])
	if not gain_texts.is_empty():
		pv.add_child(UiKit.vn_label("关系 · " + "，".join(gain_texts), 15, Color("#346158"), true, HORIZONTAL_ALIGNMENT_LEFT, true))
	for g in gains.get("grants", []):
		var up := ContentDB.upgrade(str(g))
		pv.add_child(UiKit.vn_label("获得 · " + str(up.get("name", g)), 15, Color("#42675a"), true, HORIZONTAL_ALIGNMENT_LEFT, true))
	if int(gains.get("energy", 0)) != 0:
		pv.add_child(UiKit.vn_label("体力 %+d" % int(gains["energy"]), 14, Color("#346158"), false, HORIZONTAL_ALIGNMENT_LEFT, true))
	if int(gains.get("cash_bonus", 0)) != 0:
		pv.add_child(UiKit.vn_label("额外报酬 ¥%d" % int(gains["cash_bonus"]), 14, Color("#346158"), false, HORIZONTAL_ALIGNMENT_LEFT, true))
	if str(sr.get("choice_result_text", "")) != "":
		pv.add_child(UiKit.vn_label(str(sr["choice_result_text"]), 16, Color("#814328"), true, HORIZONTAL_ALIGNMENT_LEFT, true))
	if int(sr.get("skipped_chores", 0)) > 0:
		pv.add_child(UiKit.vn_label("点单速记板 · 跳过 %d 个杂务拍" % int(sr["skipped_chores"]), 13, Color("#78523c"), false, HORIZONTAL_ALIGNMENT_LEFT, true))
	pv.add_child(UiKit.spacer())
	var go_row := UiKit.hbox(10)
	var next_period := int(state.state["period"])
	var next_txt := "三个时段用完了，进入日结" if next_period > 2 else ("下一个时段 · %s" % state.period_name_for(next_period))
	var nl := UiKit.vn_label(next_txt, 14, Color("#9e4224"), false, HORIZONTAL_ALIGNMENT_LEFT, false)
	nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	go_row.add_child(nl)
	var go := UiKit.vn_button(Loc.t("continue"), true, 180, 46, 19)
	UiKit.style_action(go, true, true)
	go.pressed.connect(func(): sfx.click(); _leave_single_result())
	go_row.add_child(go)
	pv.add_child(go_row)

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
	_close_overlays()
	_set_bg("home", 2)
	var report := state.get_daily_report()
	var root := _new_screen(true)
	var pv := _receipt(root, 104, 552)
	pv.add_child(UiKit.vn_label(Loc.t("daily_settlement"),18,Color("#91412b"),true))
	var date := "%s    %s    ·    %s" % [Loc.tf("month", [int(report["month"])]), Loc.tf("day", [int(report["day"])]), state.weekday_label()]
	pv.add_child(UiKit.vn_label(date,26,UiKit.INK,true))
	pv.add_child(UiKit.hsep(Color("#8a593e55")))
	var stats := UiKit.hbox(10)
	stats.add_child(_stat_block(Loc.t("today_income"), state.format_money(report["income"]), Color("#9e4224")))
	stats.add_child(_stat_block(Loc.t("hourly_wage"), state.format_money(report["hourly"]) + "/h"))
	stats.add_child(_stat_block(Loc.t("orders"), "%d" % int(report["orders"])))
	stats.add_child(_stat_block("工时" if Loc.lang == "zh" else "Duration", "%d min" % int(report["work_minutes"])))
	pv.add_child(stats)
	pv.add_child(UiKit.hsep(Color("#8a593e55")))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	pv.add_child(scroll)
	var body := UiKit.vbox(6)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(body)
	if int(report["story_count"]) > 0:
		body.add_child(UiKit.vn_label(Loc.tf("daily_story_summary", [int(report["story_count"])]), 15, UiKit.INK))
	body.add_child(UiKit.vn_label("熟练度" if Loc.lang == "zh" else "Proficiency", 14, Color("#9e4224"), true, HORIZONTAL_ALIGNMENT_LEFT, false))
	for ln in _skill_progress_lines():
		body.add_child(UiKit.vn_label("· " + str(ln), 15, Color("#54382d"), false, HORIZONTAL_ALIGNMENT_LEFT, true))
	var effects: Array = report["effects"]
	if not effects.is_empty():
		body.add_child(UiKit.hsep(Color("#8a593e55")))
		body.add_child(UiKit.vn_label(Loc.t("effects_today"), 14, Color("#9e4224"), true, HORIZONTAL_ALIGNMENT_LEFT, false))
		for e in effects:
			body.add_child(UiKit.vn_label("· " + str(e), 15, Color("#346158"), false, HORIZONTAL_ALIGNMENT_LEFT, true))
	if bool(state.state["in_arrears"]):
		pv.add_child(UiKit.vn_label(Loc.tf("arrears_warning", [int(state.state["arrears_left"])]), 14, Color("#9c3925"), true, HORIZONTAL_ALIGNMENT_LEFT, true))
	elif int(state.state["day"]) >= 30:
		pv.add_child(UiKit.vn_label(Loc.t("rent_warning_30"), 14, Color("#9e4224"), true, HORIZONTAL_ALIGNMENT_LEFT, true))
	var btn_row := UiKit.hbox(10)
	btn_row.add_child(UiKit.spacer())
	var go := UiKit.vn_button(_daily_button_text(), true, 220, 46, 19)
	UiKit.style_action(go, true, true)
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
	_close_overlays()
	_set_bg("home", 2)
	var rent := int(state.state["rent_due"])
	var cash := int(state.state["cash"])
	var shortfall := maxi(0, rent - cash)
	var buffer := state.get_rent_buffer_days()
	var zhou_aff := int(state.state["affinity"].get("zhou", 0))
	var root := _new_screen(true, TRANSITION_EMPHASIS)
	root.add_child(_make_bottom_gradient(0.82))
	var pv := _receipt(root, 146, 450)
	pv.add_child(UiKit.vn_label(Loc.t("rent_title"), 14, Color("#9e4224"), true, HORIZONTAL_ALIGNMENT_LEFT, false))
	var title_row := UiKit.hbox(12)
	title_row.add_child(UiKit.vn_label("第 %d 个月 · 第 %d 天" % [int(state.state["month"]), int(state.state["day"])], 22, Color("#54382d"), true, HORIZONTAL_ALIGNMENT_LEFT, false))
	title_row.add_child(UiKit.spacer())
	title_row.add_child(UiKit.vn_label(state.format_money(rent), 44, UiKit.INK, true, HORIZONTAL_ALIGNMENT_RIGHT, false))
	pv.add_child(title_row)
	pv.add_child(UiKit.hsep(Color("#8a593e55")))
	var stats := UiKit.hbox(10)
	stats.add_child(_stat_block("手上现金", state.format_money(cash)))
	stats.add_child(_stat_block("差额", state.format_money(shortfall) if shortfall > 0 else "已够", Color("#9e4224") if shortfall > 0 else Color("#42675a")))
	stats.add_child(_stat_block("周叔好感", "%d/100" % zhou_aff))
	stats.add_child(_stat_block(Loc.t("rent_buffer"), "%d 天" % buffer))
	pv.add_child(stats)
	var line := ""
	if cash >= rent:
		line = Loc.tf("rent_success_line", [rent]) + " 交完房租后，剩下 %s，进入月底结局判定。" % state.format_money(cash - rent)
	else:
		line = Loc.tf("rent_fail_line", [shortfall]) + " " + (Loc.tf("buffer_line", [buffer, zhou_aff]) if buffer > 0 else Loc.t("buffer_none"))
	pv.add_child(UiKit.vn_label(line, 16, Color("#54382d"), false, HORIZONTAL_ALIGNMENT_LEFT, true))
	pv.add_child(UiKit.spacer())
	var btn_row := UiKit.hbox(10)
	btn_row.add_child(UiKit.spacer())
	if cash >= rent:
		var pay_btn := UiKit.vn_button(Loc.t("rent_pay") + " " + state.format_money(rent), true, 240, 48, 19)
		UiKit.style_action(pay_btn, true, true)
		pay_btn.pressed.connect(func(): sfx.click(); _on_pay_rent())
		btn_row.add_child(pay_btn)
	elif buffer > 0 and not bool(state.state["in_arrears"]):
		var grace_btn := UiKit.vn_button("进入欠租缓冲（%d 天）" % buffer, true, 260, 48, 18)
		UiKit.style_action(grace_btn, true, true)
		grace_btn.pressed.connect(func(): _on_enter_arrears(buffer))
		btn_row.add_child(grace_btn)
	else:
		var bankrupt_btn := UiKit.vn_button("接受破产结局", true, 220, 48, 18)
		UiKit.style_action(bankrupt_btn, true, true)
		bankrupt_btn.pressed.connect(func(): _on_accept_bankrupt())
		btn_row.add_child(bankrupt_btn)
	pv.add_child(btn_row)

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
	_close_overlays()
	_set_bg("title", 2)
	var root := _new_screen(true, TRANSITION_EMPHASIS)
	root.add_child(_make_bottom_gradient(0.88))
	_side_page(root,513)
	var pv := _ledger(root,74,95,519,594,14)
	pv.add_child(UiKit.vn_label(Loc.t("ending").to_upper() if Loc.lang == "zh" else "ENDING", 13, UiKit.GOLD, true, HORIZONTAL_ALIGNMENT_LEFT, false))
	pv.add_child(UiKit.vn_label(str(ending.get("title", "")), 42, Color("#fff6e3"), true, HORIZONTAL_ALIGNMENT_LEFT, true))
	if str(ending.get("title_en", "")) != "":
		pv.add_child(UiKit.vn_label(str(ending.get("title_en", "")), 16, Color(0.957, 0.918, 0.851, 0.55), false, HORIZONTAL_ALIGNMENT_LEFT, true))
	pv.add_child(UiKit.hsep(UiKit.rgba("#f4ead9", 0.14)))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	pv.add_child(scroll)
	var body := UiKit.vbox(8)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(body)
	for ln in ending.get("lines", []):
		body.add_child(UiKit.vn_label(str(ln), 18, Color("#f4ead9"), false, HORIZONTAL_ALIGNMENT_LEFT, true))
	body.add_child(UiKit.vn_label("“" + str(ending.get("quote", "")) + "”", 20, Color("#f3d9a0"), true, HORIZONTAL_ALIGNMENT_LEFT, true))
	if report is Dictionary:
		body.add_child(UiKit.hsep(UiKit.rgba("#f4ead9", 0.12)))
		body.add_child(UiKit.vn_label(Loc.tf("monthly_report", [int(report.get("month_income", 0)), int(report.get("month_spent", 0)), int(report.get("cash_left", 0))]), 14, Color("#e3d6c2"), true, HORIZONTAL_ALIGNMENT_LEFT, true))
		var extra := "房租已付 ¥%d ｜ 份额分红 ¥%d ｜ 月费 ¥%d" % [int(report.get("rent_paid", 0)), int(report.get("dividend", 0)), int(report.get("fees", 0))]
		if not report.get("lapsed", []).is_empty():
			extra += " ｜ 断供失效：" + "、".join(report["lapsed"])
		body.add_child(UiKit.vn_label(extra, 12, Color(0.957, 0.918, 0.851, 0.55), false, HORIZONTAL_ALIGNMENT_LEFT, true))
	if is_bankrupt:
		body.add_child(UiKit.vn_label("房租逾期、缓冲用完；但你的熟练度与已学句子保留在“嘴上的能力”里。下一局会带着它重来。", 12, Color(0.957, 0.918, 0.851, 0.55), false, HORIZONTAL_ALIGNMENT_LEFT, true))
	var btn_row := UiKit.hbox(10)
	btn_row.add_child(UiKit.spacer())
	if is_bankrupt:
		var b := UiKit.vn_button(Loc.t("back_to_title"), true, 220, 46, 19)
		b.pressed.connect(func(): sfx.click(); show_title())
		btn_row.add_child(b)
	elif int(state.state["month"]) == 1:
		var again := UiKit.vn_button(Loc.t("next_month"), true, 220, 46, 19)
		again.pressed.connect(func(): sfx.click(); _on_next_month())
		btn_row.add_child(again)
		var back := UiKit.vn_button(Loc.t("back_to_title"), false, 150, 46, 17)
		back.pressed.connect(func(): sfx.click(); show_title())
		btn_row.add_child(back)
	else:
		var back2 := UiKit.vn_button(Loc.t("back_to_title"), true, 220, 46, 19)
		back2.pressed.connect(func(): sfx.click(); show_title())
		btn_row.add_child(back2)
	pv.add_child(btn_row)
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
	_close_overlays()
	_set_bg("cafe", 0)
	var root := _new_screen(true, TRANSITION_NORMAL)
	root.add_child(_make_bottom_gradient(0.82))
	var pv := _receipt(root, 118, 524)
	pv.add_child(UiKit.vn_label(Loc.t("share_addon_title"), 14, Color("#9e4224"), true, HORIZONTAL_ALIGNMENT_LEFT, false))
	pv.add_child(UiKit.vn_label("第二个月，房租涨到 ¥1800", 32, UiKit.INK, true, HORIZONTAL_ALIGNMENT_LEFT, true))
	pv.add_child(UiKit.vn_label("方姐把追加投入的单子放在你面前：咖啡店这个月要补 ¥500 才能继续保住 20% 份额。\n补不上，就按说好的退出份额；退出后你仍然可以在这座城市打工、生活、看第二个月的结局。", 16, Color("#54382d"), false, HORIZONTAL_ALIGNMENT_LEFT, true))
	var stats := UiKit.hbox(10)
	stats.add_child(_stat_block("手上现金", state.format_money(state.state["cash"])))
	stats.add_child(_stat_block("追加投入", state.format_money(state.cfg.get("share_addon", 500)), Color("#9e4224")))
	stats.add_child(_stat_block("本月房租", state.format_money(state.state["rent_due"])))
	pv.add_child(stats)
	pv.add_child(UiKit.spacer())
	var cost := int(state.cfg.get("share_addon", 500))
	var btn_row := UiKit.hbox(10)
	var pay_b := UiKit.vn_button(Loc.t("share_addon_pay") if int(state.state["cash"]) >= cost else "现金不足，还差 ¥%d" % (cost - int(state.state["cash"])), true, 280, 46, 17)
	UiKit.style_action(pay_b, true, true)
	pay_b.disabled = int(state.state["cash"]) < cost
	pay_b.pressed.connect(func(): _on_share_choice(true))
	btn_row.add_child(pay_b)
	var exit_b := UiKit.vn_button(Loc.t("share_addon_exit"), false, 180, 46, 17)
	UiKit.style_action(exit_b, false, true)
	exit_b.pressed.connect(func(): _on_share_choice(false))
	btn_row.add_child(exit_b)
	pv.add_child(btn_row)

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
	state.state["met"] = {"lin": true, "fang": true, "zhou": true, "chen": true}
	state.state["contacts"] = {"lin": 3, "fang": 2, "zhou": 2, "chen": 1}
	has_active_game = true

func _demo_ending_report() -> Dictionary:
	return {"month": 1, "rent_paid": 1500, "dividend": 240, "fees": 30, "lapsed": [], "cash_left": 520, "month_income": 1980, "month_spent": 1740}

func _demo_advance_to_say() -> void:
	if scene.is_empty():
		return
	var beats: Array = scene["beats"]
	while int(scene["idx"]) < beats.size() and str(beats[int(scene["idx"])].get("type", "")) != "say":
		_enter_scene_beat(int(scene["idx"]) + 1)
	show_scene(false)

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
		"map_hover":
			_demo_prepare("read", 4, 0, 388)
			state.state["owned"]["bus_card"] = {"active": true, "state": "rent", "expires_month": 0}
			show_map()
			await get_tree().process_frame
			if map_view_ref != null and is_instance_valid(map_view_ref):
				map_view_ref.set_hovered("store")
				_update_map_detail("store")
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
			characters_selected = "lin"
			show_characters()
		"scene":
			_demo_prepare("read", 1, 0, 120)
			state.state["energy"] = 100
			_start_card("cafe_m01")
			_demo_advance_to_say()
		"scene_input", "scene_keyboard", "scene_memorize":
			_demo_prepare("read", 1, 0, 120)
			if name == "scene_memorize":
				state.state["difficulty"] = "memorize"
			_start_card("cafe_m01")
			_demo_advance_to_say()
			_activate_input_mode()
			if name == "scene_keyboard":
				scene["use_keyboard"] = true
				show_scene(false)
		"scene_judged":
			_demo_prepare("read", 1, 0, 120)
			state.state["energy"] = 100
			_start_card("cafe_m01")
			_demo_advance_to_say()
			if not scene.is_empty():
				_on_say_submit(str(scene["beats"][int(scene["idx"])]["target_en"]))
		"scene_choice", "scene_options":
			_demo_prepare("choice", 1, 0, 120)
			state.state["energy"] = 100
			_start_card("cafe_m01")
			_demo_advance_to_say()
			if name != "scene_options" and not scene.is_empty():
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
	# Export stable text, independent of machine speed and the player's typing setting.
	_finish_typing()
	# 等待转场稳定后截图（两档最长 0.8s）
	await get_tree().process_frame
	await get_tree().create_timer(1.0).timeout
	await RenderingServer.frame_post_draw
	if screenshot_path != "":
		var img := get_viewport().get_texture().get_image()
		var err := img.save_png(screenshot_path)
		print("SCREENSHOT_SAVED ", screenshot_path, " ", err)
	else:
		print("DEMO_READY ", name)
	await get_tree().create_timer(0.1).timeout
	get_tree().quit()
