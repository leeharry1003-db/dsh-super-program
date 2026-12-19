extends Control
## 《城市交流物语：这座城市的时薪》v0.2 主控制器。
## Narcissu 式视觉小说舞台（1100×760）：背景 + 左右剪影 + 下部单一规格对话框；
## 全部界面由代码构建，美术由 _draw 程序化生成；Vosk 语音（朗读/背诵）不可用时回退键盘输入。

const TRANSITION_NORMAL := 0.6
const TRANSITION_EMPHASIS := 0.8
const DIALOG_LEFT := 48.0
const DIALOG_TOP := 432.0
const DIALOG_W := 1004.0
const DIALOG_H := 312.0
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
			mic_status_label.text = Loc.t("hold_to_speak") + " · Space"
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

## 菜单面板；从下往上滑入（600ms 常规 / 800ms 情绪强调）。面板高 720，初始下移 40，保证不超出 760。
func _new_panel_screen(duration: float = TRANSITION_NORMAL, dim_alpha: float = 0.6) -> Control:
	_clear_screen()
	if dim_alpha > 0.0:
		var shade := ColorRect.new()
		shade.color = Color(0.04, 0.031, 0.024, dim_alpha)
		shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		UiKit.full_rect(shade)
		screen_root.add_child(shade)
	var holder := Control.new()
	holder.name = "PanelScreen"
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.size = Vector2(SCREEN_W, SCREEN_H - 40.0)
	holder.theme = UiKit.theme()
	screen_root.add_child(holder)
	if duration > 0.0:
		holder.position = Vector2(0.0, 40.0)
		var tw := holder.create_tween()
		tw.tween_property(holder, "position:y", 0.0, duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	else:
		holder.position = Vector2.ZERO
	return holder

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

func _stat_block(title: String, value: String, value_color: Color = Color("#fff6e3")) -> VBoxContainer:
	var v := UiKit.vbox(1)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(UiKit.vn_label(title, 12, Color(0.957, 0.918, 0.851, 0.55), false, HORIZONTAL_ALIGNMENT_LEFT, false))
	v.add_child(UiKit.vn_label(value, 22, value_color, true, HORIZONTAL_ALIGNMENT_LEFT, false))
	return v

func _bar(value: float, max_value: float, color: Color, height: int = 12) -> ProgressBar:
	var pb := ProgressBar.new()
	pb.min_value = 0
	pb.max_value = maxf(1.0, max_value)
	pb.value = clampf(value, 0.0, maxf(1.0, max_value))
	pb.show_percentage = false
	pb.custom_minimum_size = Vector2(0, height)
	pb.add_theme_stylebox_override("background", UiKit.stylebox(Color(0.227, 0.192, 0.169), Color(0, 0, 0, 0), 5, 0, 0))
	pb.add_theme_stylebox_override("fill", UiKit.stylebox(color, Color(0, 0, 0, 0), 5, 0, 0))
	pb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return pb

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
	var panel := UiKit.vn_panel(Color(0.063, 0.051, 0.043, 0.97), UiKit.rgba("#d9a441", 0.45), 8, 8, true)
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
	var panel := UiKit.vn_panel(Color(0.071, 0.055, 0.047, 0.97), UiKit.rgba("#d9a441", 0.35), 10, 18, true)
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
			var box := UiKit.vn_panel(Color(0.957, 0.918, 0.851, 0.04), Color(0.957, 0.918, 0.851, 0.08), 6, 10, false)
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
	var panel := UiKit.vn_panel(Color(0.071, 0.055, 0.047, 0.97), UiKit.rgba("#d9a441", 0.4), 10, 22, true)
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
	root.add_child(_make_bottom_gradient(0.78))
	var title_lbl := UiKit.vn_label(Loc.t("game_title"), 58 if Loc.lang == "en" else 72, Color("#fff6e3"), true, HORIZONTAL_ALIGNMENT_LEFT, true)
	title_lbl.position = Vector2(84, 326)
	title_lbl.size = Vector2(780, 200)
	title_lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.55))
	title_lbl.add_theme_constant_override("shadow_offset_x", 2)
	title_lbl.add_theme_constant_override("shadow_offset_y", 3)
	root.add_child(title_lbl)
	var sub := UiKit.vn_label(Loc.t("game_subtitle"), 20, Color("#e7d6bd"), false, HORIZONTAL_ALIGNMENT_LEFT, false)
	sub.position = Vector2(90, 536)
	root.add_child(sub)
	var tag := UiKit.vn_label(Loc.t("tagline"), 16, Color(0.957, 0.918, 0.851, 0.75), false, HORIZONTAL_ALIGNMENT_LEFT, false)
	tag.position = Vector2(90, 568)
	root.add_child(tag)
	var menu := UiKit.vbox(6)
	menu.position = Vector2(790, 448)
	menu.size = Vector2(230, 250)
	root.add_child(menu)
	var items := [
		[Loc.t("new_game"), func(): sfx.click(); show_slots("new")],
		[Loc.t("load_game"), func(): sfx.click(); show_slots("load")],
		[Loc.t("settings"), func(): sfx.click(); settings_return = "title"; show_settings("title")],
		[Loc.t("quit"), func(): get_tree().quit()],
	]
	var first := true
	for item in items:
		var b := UiKit.vn_button(str(item[0]), first, 0, 48, 22 if first else 19)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.pressed.connect(item[1])
		menu.add_child(b)
		first = false
	var ver := UiKit.vn_label("v0.3", 12, Color(0.957, 0.918, 0.851, 0.4), false, HORIZONTAL_ALIGNMENT_RIGHT, false)
	ver.position = Vector2(990, 722)
	ver.size = Vector2(80, 18)
	root.add_child(ver)

# ------------------------------------------------------------ 存档槽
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
	var margin := _panel_margin(holder, 80, 18, 80, 16)
	var v := UiKit.vbox(10)
	margin.add_child(v)
	var title := Loc.t("manage_slots_title")
	if mode == "new":
		title = Loc.t("new_slot_title")
	elif mode == "load":
		title = Loc.t("load_slot_title")
	v.add_child(_panel_header(title, func(): _show_after_slots(mode, return_to)))
	for slot in range(1, 4):
		v.add_child(_build_slot_row(slot, mode, return_to))
	v.add_child(UiKit.spacer())

func _build_slot_row(slot: int, mode: String, return_to: String) -> PanelContainer:
	var info := SaveSystem.slot_info(slot)
	var row_panel := UiKit.vn_panel(Color(0.957, 0.918, 0.851, 0.045), UiKit.rgba("#d9a441", 0.22), 8, 14, false)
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
	root.add_child(_make_bottom_gradient(0.74))
	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiKit.full_rect(margin)
	margin.add_theme_constant_override("margin_left", 80)
	margin.add_theme_constant_override("margin_right", 80)
	margin.add_theme_constant_override("margin_top", 24)
	margin.add_theme_constant_override("margin_bottom", 24)
	root.add_child(margin)
	var v := UiKit.vbox(12)
	margin.add_child(v)
	v.add_child(_panel_header(Loc.t("difficulty_title"), func(): show_slots("new"), Loc.tf("slot", [current_slot])))
	var rows := UiKit.vbox(10)
	rows.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(rows)
	var order := ["choice", "read", "memorize"]
	var cols := [Color("#4f8a86"), Color("#c8553d"), Color("#d9a441")]
	for i in range(order.size()):
		var id: String = order[i]
		var diff: Dictionary = state.cfg["difficulties"][id]
		var col: Color = cols[i]
		var panel := UiKit.vn_panel(Color(0.078, 0.063, 0.051, 0.72), Color(col.r, col.g, col.b, 0.6), 10, 16, true)
		panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
		var row := UiKit.hbox(18)
		panel.add_child(row)
		var name_col := UiKit.vbox(2)
		name_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(name_col)
		name_col.add_child(UiKit.vn_label(Loc.t("difficulty_" + id), 28, Color("#fff6e3"), true, HORIZONTAL_ALIGNMENT_LEFT, false))
		name_col.add_child(UiKit.vn_label(Loc.t("diff_short_" + id), 15, Color("#d9c9b4"), false, HORIZONTAL_ALIGNMENT_LEFT, true))
		var mult := UiKit.vn_label(str(diff.get("mult", 1.0)) + "×", 34, col, true, HORIZONTAL_ALIGNMENT_RIGHT, false)
		mult.custom_minimum_size = Vector2(90, 0)
		mult.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(mult)
		var b := UiKit.vn_button("选这个难度" if Loc.lang == "zh" else "Choose", i == 1, 150, 46, 18)
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		b.pressed.connect(_choose_difficulty.bind(id))
		row.add_child(b)
		rows.add_child(panel)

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
	var quote_panel := UiKit.vn_panel(Color(0.063, 0.051, 0.043, 0.82), UiKit.rgba("#d9a441", 0.24), 10, 18, false)
	quote_panel.position = Vector2(56, 438)
	quote_panel.size = Vector2(988, 176)
	root.add_child(quote_panel)
	var qv := UiKit.vbox(6)
	quote_panel.add_child(qv)
	qv.add_child(UiKit.vn_label(_hub_quote(), 24, Color("#fff6e3"), true, HORIZONTAL_ALIGNMENT_LEFT, true))
	if bool(state.state["in_arrears"]):
		qv.add_child(UiKit.vn_label(Loc.tf("arrears_warning", [int(state.state["arrears_left"])]), 14, Color("#f0b6a6"), false, HORIZONTAL_ALIGNMENT_LEFT, true))
	elif int(state.state["day"]) >= 30:
		qv.add_child(UiKit.vn_label(Loc.t("rent_warning_30"), 14, UiKit.GOLD, false, HORIZONTAL_ALIGNMENT_LEFT, true))
	var row := UiKit.hbox(10)
	row.position = Vector2(56, 636)
	row.size = Vector2(988, 52)
	root.add_child(row)
	var items := [
		[Loc.t("map"), func(): sfx.click(); show_map()],
		[Loc.t("characters"), func(): sfx.click(); show_characters()],
		[Loc.t("save_load"), func(): sfx.click(); show_slots("manage", "hub")],
		[Loc.t("end_day"), func(): sfx.click(); _end_day_early()],
	]
	for item in items:
		var b := UiKit.vn_button(str(item[0]), false, 0, 48, 18)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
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

func _kind_label(kind: String) -> String:
	match kind:
		"work": return "打工"
		"home": return "生活"
		"story": return "剧情/练习"
		"study": return "学习/练习"
		"transport": return "交通"
		"life": return "生活/剧情"
		"service": return "办事"
		"shop": return "商店"
	return kind

func _kind_color(kind: String) -> Color:
	match kind:
		"work": return UiKit.RED
		"study": return Color("#6f8cc4")
		"service": return Color("#4f8a86")
		"transport": return Color("#8a8f99")
		"shop": return Color("#c9a24a")
	return UiKit.GOLD_DARK

func show_map() -> void:
	current_screen = "map"
	has_active_game = true
	_close_overlays()
	_set_bg("title", 1)
	var holder := _new_panel_screen(TRANSITION_NORMAL, 0.58)
	var content := Control.new()
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiKit.full_rect(content)
	holder.add_child(content)
	var header := UiKit.hbox(12)
	header.position = Vector2(24, 12)
	header.size = Vector2(1052, 48)
	content.add_child(header)
	var back := UiKit.vn_button("← " + Loc.t("back"), false, 96, 38, 15)
	back.pressed.connect(func(): sfx.click(); show_hub())
	header.add_child(back)
	var title_lbl := UiKit.vn_label(Loc.t("map_title"), 27, Color("#fff6e3"), true, HORIZONTAL_ALIGNMENT_LEFT, false)
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(title_lbl)
	var eff := state.get_effects()
	var meta := UiKit.vn_label("%s · %s %s" % [Loc.tf("map_radius", [float(eff["radius_km"])]), Loc.tf("day", [int(state.state["day"])]), state.period_name()], 14, Color(0.957, 0.918, 0.851, 0.72), false, HORIZONTAL_ALIGNMENT_RIGHT, false)
	meta.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(meta)
	var access_map := {}
	var present_map := {}
	var avail_map := {}
	for loc in ContentDB.locations():
		var lid := str(loc["id"])
		access_map[lid] = state.get_venue_access(lid)
		present_map[lid] = state.get_present_characters(lid)
		avail_map[lid] = state.get_available_cards(lid).size()
	# 纸质地图卡片：浅色圆角纸边 + 投影，内部为等距城市插画地图
	var map_panel := Panel.new()
	map_panel.position = Vector2(12, 72)
	map_panel.size = Vector2(700, 632)
	map_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_panel.add_theme_stylebox_override("panel", UiKit.stylebox(Color("#f3e8d5"), UiKit.rgba("#a98752", 0.7), 12, 2, 0, true))
	content.add_child(map_panel)
	var map_view := StageMapView.new()
	map_view.position = Vector2(4, 4)
	map_view.size = Vector2(692, 624)
	map_view.clip_contents = true
	map_view.set_map_data(ContentDB.locations(), access_map, present_map, avail_map, float(eff["radius_km"]), Loc.lang)
	map_panel.add_child(map_view)
	map_view_ref = map_view
	for loc in ContentDB.locations():
		map_view.add_child(_make_map_hotspot(loc, access_map[str(loc["id"])], map_view))
	var detail := UiKit.vn_panel(Color(0.953, 0.910, 0.839, 0.98), UiKit.rgba("#a98752", 0.6), 12, 18, true)
	detail.position = Vector2(724, 72)
	detail.size = Vector2(352, 632)
	content.add_child(detail)
	var dv := UiKit.vbox(8)
	detail.add_child(dv)
	map_detail_box = dv
	_update_map_detail("home")

func _make_map_hotspot(loc: Dictionary, access: Dictionary, map_view: StageMapView) -> Button:
	var lid := str(loc["id"])
	var b := Button.new()
	b.name = "map_hotspot_" + lid
	b.text = str(loc["name"]) if Loc.lang == "zh" else str(loc.get("name_en", loc["name"]))
	b.tooltip_text = b.text
	b.focus_mode = Control.FOCUS_ALL
	b.flat = true
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.size = Vector2(66, 66)
	b.position = map_view.point_for(lid) - Vector2(33, 33)
	for state_name in ["normal", "hover", "pressed", "focus", "disabled"]:
		b.add_theme_stylebox_override(state_name, StyleBoxEmpty.new())
	for color_name in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_disabled_color"]:
		b.add_theme_color_override(color_name, Color(0, 0, 0, 0))
	b.add_theme_font_size_override("font_size", 2)
	b.mouse_entered.connect(_on_map_hotspot_hover.bind(lid, map_view))
	b.mouse_exited.connect(_on_map_hotspot_exit.bind(lid, map_view))
	b.pressed.connect(_on_map_location_clicked.bind(lid, access))
	return b

func _on_map_hotspot_hover(lid: String, map_view: StageMapView) -> void:
	if map_view != null and is_instance_valid(map_view):
		map_view.set_hovered(lid)
	_update_map_detail(lid)

func _on_map_hotspot_exit(lid: String, map_view: StageMapView) -> void:
	if map_view != null and is_instance_valid(map_view) and map_view.hovered_id == lid:
		map_view.set_hovered("")

func _update_map_detail(loc_id: String) -> void:
	if map_detail_box == null or not is_instance_valid(map_detail_box):
		return
	for c in map_detail_box.get_children():
		map_detail_box.remove_child(c)
		c.queue_free()
	var loc := ContentDB.location(loc_id)
	if loc.is_empty():
		return
	var access := state.get_venue_access(loc_id)
	var name_txt := str(loc.get("name", loc_id)) if Loc.lang == "zh" else str(loc.get("name_en", loc.get("name", loc_id)))
	map_detail_box.add_child(UiKit.vn_label(name_txt, 30, UiKit.INK, true, HORIZONTAL_ALIGNMENT_LEFT, true))
	map_detail_box.add_child(UiKit.vn_label("%.1f km · %s" % [float(loc.get("distance", 0.0)), _kind_label(str(loc.get("kind", "")))], 14, _kind_color(str(loc.get("kind", ""))).darkened(0.22), false, HORIZONTAL_ALIGNMENT_LEFT, false))
	map_detail_box.add_child(UiKit.hsep(UiKit.rgba("#2b2420", 0.14)))
	var present: Array = state.get_present_characters(loc_id)
	if present.is_empty():
		map_detail_box.add_child(UiKit.vn_label("现在没有熟人在场" if Loc.lang == "zh" else "No one you know here now", 14, Color(0.30, 0.25, 0.20, 0.62), false, HORIZONTAL_ALIGNMENT_LEFT, true))
	else:
		map_detail_box.add_child(UiKit.vn_label(Loc.t("present_here") + " · " + _names_join(present), 15, Color("#4a3f35"), false, HORIZONTAL_ALIGNMENT_LEFT, true))
	if bool(access.get("ok", false)):
		if str(loc.get("kind", "")) == "shop":
			map_detail_box.add_child(UiKit.vn_label("购买道具与装备 · 每次购买占用 1 个时段" if Loc.lang == "zh" else "Upgrades and gear · each purchase costs one time slot", 14, UiKit.GOLD_DARK, false, HORIZONTAL_ALIGNMENT_LEFT, true))
		else:
			var cards := state.get_available_cards(loc_id)
			var avail_txt := ("可触发 %d 张场景" % cards.size()) if Loc.lang == "zh" else ("%d scene(s) available" % cards.size())
			if cards.is_empty():
				avail_txt = Loc.t("no_cards")
			map_detail_box.add_child(UiKit.vn_label(avail_txt, 14, UiKit.GOLD_DARK, false, HORIZONTAL_ALIGNMENT_LEFT, true))
		map_detail_box.add_child(_make_map_enter_button(loc_id, access, name_txt))
	else:
		map_detail_box.add_child(UiKit.vn_label(str(access.get("reason", "")), 14, Color("#a24a32"), false, HORIZONTAL_ALIGNMENT_LEFT, true))
	map_detail_box.add_child(UiKit.spacer())
	map_detail_box.add_child(UiKit.vn_label("悬浮建筑查看信息，点击进入" if Loc.lang == "zh" else "Hover a building for details, click to enter", 12, Color(0.30, 0.25, 0.20, 0.55), false, HORIZONTAL_ALIGNMENT_LEFT, false))

func _make_map_enter_button(loc_id: String, access: Dictionary, name_txt: String) -> Button:
	var enter := UiKit.vn_button(Loc.t("enter") + " · " + name_txt, true, 0, 44, 17)
	enter.pressed.connect(func(): _on_map_location_clicked(loc_id, access))
	return enter

func _on_map_location_clicked(loc_id: String, access: Dictionary) -> void:
	if not bool(access.get("ok", false)):
		sfx.deny()
		_update_map_detail(loc_id)
		toast(str(access.get("reason", Loc.t("locked"))))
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
		toast(str(access.get("reason", Loc.t("locked"))))
		show_map()
		return
	current_screen = "shop"
	has_active_game = true
	_close_overlays()
	var p := clampi(int(state.state["period"]), 0, 2)
	_set_bg("store", p)
	var holder := _new_panel_screen(TRANSITION_NORMAL, 0.64)
	var margin := _panel_margin(holder, 28, 12, 28, 12)
	var v := UiKit.vbox(8)
	margin.add_child(v)
	var eff := state.get_effects()
	var right_txt := "¥%d · %s · 设备 %d/3 · 身份 %d/1 · 月费 ¥%d" % [int(state.state["cash"]), state.period_name(), _active_count("gear"), _active_count("identity"), int(eff["monthly_fee"])]
	v.add_child(_panel_header(Loc.t("shop_title"), func(): show_map(), right_txt))
	v.add_child(UiKit.vn_label(Loc.t("shop_time_note") + (" · 当前 " + state.period_name()) if Loc.lang == "zh" else Loc.t("shop_time_note") + " · Now: " + state.period_name(), 13, UiKit.GOLD, false, HORIZONTAL_ALIGNMENT_LEFT, true))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	v.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	scroll.add_child(grid)
	for up in ContentDB.upgrades():
		grid.add_child(_build_shop_card(up))

func _build_shop_card(up: Dictionary) -> PanelContainer:
	var id := str(up["id"])
	var col := Color(str(up.get("color", "#c8553d")))
	var owned: bool = state.state["owned"].has(id)
	var consumed: bool = state.state["consumed"].has(id)
	var active: bool = owned and bool(state.state["owned"][id].get("active", false))
	var panel := UiKit.vn_panel(Color(0.094, 0.075, 0.063, 0.72), Color(col.r, col.g, col.b, 0.7) if (owned or consumed) else Color(0.957, 0.918, 0.851, 0.14), 8, 12, false)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.custom_minimum_size = Vector2(0, 154)
	var cv := UiKit.vbox(4)
	panel.add_child(cv)
	var top := UiKit.hbox(8)
	var icon_box := PanelContainer.new()
	icon_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_box.add_theme_stylebox_override("panel", UiKit.stylebox(col.darkened(0.15), Color(0.957, 0.918, 0.851, 0.2), 6, 1, 8, false))
	var icon_lbl := UiKit.vn_label(str(up.get("icon", "·")), 20, Color("#fff6e3"), true, HORIZONTAL_ALIGNMENT_CENTER, false)
	icon_lbl.custom_minimum_size = Vector2(26, 26)
	icon_box.add_child(icon_lbl)
	top.add_child(icon_box)
	var name_lbl := UiKit.vn_label(str(up["name"]), 18, Color("#fff6e3"), true, HORIZONTAL_ALIGNMENT_LEFT, true)
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(name_lbl)
	var state_txt := ""
	if active:
		state_txt = Loc.t("active")
	elif owned:
		state_txt = Loc.t("inactive")
	elif consumed:
		state_txt = Loc.t("consumed")
	if state_txt != "":
		top.add_child(UiKit.vn_label(state_txt, 11, Color("#b9d9a8") if active else Color(0.957, 0.918, 0.851, 0.5), false, HORIZONTAL_ALIGNMENT_RIGHT, false))
	cv.add_child(top)
	var price_txt := "¥%d" % int(up.get("price", 0))
	if int(up.get("monthly_fee", 0)) > 0:
		price_txt += " + 月费 ¥%d" % int(up.get("monthly_fee", 0))
	cv.add_child(UiKit.vn_label(price_txt, 16, UiKit.GOLD, true, HORIZONTAL_ALIGNMENT_LEFT, false))
	var countable := str(up.get("countable_en" if Loc.lang == "en" else "countable", up.get("countable", "")))
	cv.add_child(UiKit.vn_label(countable, 12, Color("#e3d6c2"), false, HORIZONTAL_ALIGNMENT_LEFT, true))
	cv.add_child(UiKit.spacer())
	if owned:
		if active:
			var ub := UiKit.vn_button(Loc.t("unequip"), false, 0, 32, 14)
			ub.pressed.connect(func(): _toggle_equip(id))
			cv.add_child(ub)
		else:
			var eb := UiKit.vn_button(Loc.t("equip"), false, 0, 32, 14)
			eb.pressed.connect(func(): _toggle_equip(id))
			cv.add_child(eb)
	elif consumed:
		var cb := UiKit.vn_button(Loc.t("consumed"), false, 0, 32, 14)
		cb.disabled = true
		cv.add_child(cb)
	else:
		var chk := state.can_buy(id)
		if bool(chk.get("ok", false)):
			var b := UiKit.vn_button(Loc.t("buy") + " ¥%d" % int(up.get("price", 0)), true, 0, 34, 15)
			b.pressed.connect(func(): _buy_upgrade(id))
			cv.add_child(b)
		else:
			cv.add_child(UiKit.vn_label(str(chk.get("reason", "")), 12, Color("#f0b6a6"), false, HORIZONTAL_ALIGNMENT_LEFT, true))
	return panel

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

func show_characters(animate: bool = true) -> void:
	current_screen = "characters"
	has_active_game = true
	_close_overlays()
	_set_bg("park", 1)
	var holder := _new_panel_screen(TRANSITION_NORMAL if animate else 0.0, 0.64)
	var margin := _panel_margin(holder, 24, 12, 24, 12)
	var v := UiKit.vbox(8)
	margin.add_child(v)
	v.add_child(_panel_header(Loc.t("characters_title"), func(): show_hub(), "%s · %s" % [Loc.tf("day", [int(state.state["day"])]), state.period_name()]))
	var body := UiKit.hbox(14)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(body)
	var left_panel := UiKit.vn_panel(Color(0.078, 0.063, 0.051, 0.62), UiKit.rgba("#d9a441", 0.22), 8, 10, false)
	left_panel.custom_minimum_size = Vector2(260, 0)
	left_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(left_panel)
	var lscroll := ScrollContainer.new()
	lscroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lscroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lscroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left_panel.add_child(lscroll)
	var llist := UiKit.vbox(4)
	llist.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lscroll.add_child(llist)
	for ch in ContentDB.characters():
		var cid := str(ch["id"])
		var cname := str(ch["name"]) if Loc.lang == "zh" else str(ch.get("name_en", ch["name"]))
		var met := state.is_met(cid)
		var btn := UiKit.vn_button(cname if met else Loc.t("char_unknown"), cid == characters_selected, 0, 36, 15)
		btn.name = "char_btn_" + cid
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.clip_text = true
		btn.tooltip_text = cname if met else Loc.t("char_unknown")
		btn.pressed.connect(_on_character_selected.bind(cid))
		llist.add_child(btn)
	var detail := UiKit.vn_panel(Color(0.078, 0.063, 0.051, 0.62), UiKit.rgba("#d9a441", 0.22), 8, 16, false)
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(detail)
	var dscroll := ScrollContainer.new()
	dscroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	dscroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dscroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	detail.add_child(dscroll)
	var dv := UiKit.vbox(8)
	dv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dscroll.add_child(dv)
	_fill_character_detail(dv, characters_selected)

func _on_character_selected(cid: String) -> void:
	sfx.click()
	characters_selected = cid
	show_characters(false)

func _fill_character_detail(dv: VBoxContainer, cid: String) -> void:
	var ch := ContentDB.character(cid)
	if ch.is_empty():
		dv.add_child(UiKit.vn_label(Loc.t("char_unknown"), 20, Color("#fff6e3")))
		return
	var met := state.is_met(cid)
	var col := Color(str(ch.get("color", "#c98b5e")))
	var top := UiKit.hbox(16)
	var sil := CharacterSilhouette.new()
	sil.custom_minimum_size = Vector2(140, 190)
	sil.set_character(cid, col if met else Color("#4a423b"), false, false)
	top.add_child(sil)
	var tv := UiKit.vbox(4)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(tv)
	var chname := str(ch["name"]) if Loc.lang == "zh" else str(ch.get("name_en", ch["name"]))
	var role := str(ch.get("role", "")) if Loc.lang == "zh" else str(ch.get("role_en", ch.get("role", "")))
	tv.add_child(UiKit.vn_label((chname + "  ·  " + role) if met else Loc.t("char_unknown"), 30, Color("#fff6e3"), true, HORIZONTAL_ALIGNMENT_LEFT, true))
	if met:
		tv.add_child(UiKit.vn_label(Loc.tf("contacts_count", [state.contacts_for(cid)]), 13, Color("#d9c9b4"), false, HORIZONTAL_ALIGNMENT_LEFT, false))
	else:
		tv.add_child(UiKit.vn_label(Loc.t("char_not_met"), 14, Color(0.957, 0.918, 0.851, 0.55), false, HORIZONTAL_ALIGNMENT_LEFT, true))
	var aff := int(state.state["affinity"].get(cid, 0))
	tv.add_child(UiKit.vn_label(Loc.t("affinity_label"), 13, Color(0.957, 0.918, 0.851, 0.62), false, HORIZONTAL_ALIGNMENT_LEFT, false))
	tv.add_child(_bar(float(aff), 100.0, col if met else Color("#8a7a66"), 10))
	tv.add_child(UiKit.vn_label("%d/100" % aff, 13, Color(0.957, 0.918, 0.851, 0.75), false, HORIZONTAL_ALIGNMENT_LEFT, false))
	if met:
		var plocs := _present_locations(cid)
		var presence := UiKit.vn_label(("当前在场 · " + "、".join(plocs)) if not plocs.is_empty() else ("现在不在这里" if Loc.lang == "zh" else "Not here now"), 13, Color("#9fd0a8") if not plocs.is_empty() else Color(0.957, 0.918, 0.851, 0.45), true, HORIZONTAL_ALIGNMENT_LEFT, true)
		tv.add_child(presence)
	else:
		tv.add_child(UiKit.vn_label(Loc.t("char_unknown"), 13, Color(0.957, 0.918, 0.851, 0.45), false, HORIZONTAL_ALIGNMENT_LEFT, false))
	dv.add_child(top)
	dv.add_child(UiKit.hsep(UiKit.rgba("#f4ead9", 0.12)))
	dv.add_child(UiKit.vn_label(Loc.t("player_record"), 17, UiKit.GOLD, true, HORIZONTAL_ALIGNMENT_LEFT, false))
	var notes := state.unlocked_notes(cid)
	for i in range(notes.size()):
		var note: Dictionary = notes[i]
		var row := UiKit.vn_panel(Color(0.957, 0.918, 0.851, 0.035), Color(0.957, 0.918, 0.851, 0.08), 6, 10, false)
		var rv := UiKit.vbox(2)
		row.add_child(rv)
		var kind_key := "note_impression" if str(note.get("kind", "said")) == "impression" else "note_said"
		rv.add_child(UiKit.vn_label(Loc.t(kind_key) + "  ·  %d" % (i + 1), 12, UiKit.GOLD, true, HORIZONTAL_ALIGNMENT_LEFT, false))
		if bool(note.get("unlocked", false)):
			var txt := str(note.get("en", note.get("zh", ""))) if Loc.lang == "en" else str(note.get("zh", note.get("en", "")))
			rv.add_child(UiKit.vn_label(txt, 15, Color("#e3d6c2"), false, HORIZONTAL_ALIGNMENT_LEFT, true))
		else:
			rv.add_child(UiKit.vn_label(Loc.t("note_locked"), 15, Color(0.957, 0.918, 0.851, 0.4), false, HORIZONTAL_ALIGNMENT_LEFT, false))
		dv.add_child(row)

# ------------------------------------------------------------ 设置
func _settings_back(return_to: String) -> void:
	if return_to == "hub" and has_active_game:
		show_hub()
	else:
		show_title()

func show_settings(return_to: String = "title") -> void:
	current_screen = "settings"
	settings_return = return_to
	_close_overlays()
	_set_bg("home" if return_to == "hub" else "title", 1)
	var holder := _new_panel_screen(TRANSITION_NORMAL, 0.64)
	var margin := _panel_margin(holder, 130, 16, 130, 14)
	var v := UiKit.vbox(10)
	margin.add_child(v)
	v.add_child(_panel_header(Loc.t("settings_title"), func(): _settings_back(return_to)))
	var panel := UiKit.vn_panel(Color(0.078, 0.063, 0.051, 0.72), UiKit.rgba("#d9a441", 0.28), 10, 22, false)
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(panel)
	var pv := UiKit.vbox(9)
	panel.add_child(pv)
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
	var mute_btn := UiKit.vn_button(Loc.t("setting_mute") + ("：开" if mute_on else "：关"), mute_on, 0, 40, 17)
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
	var vib_btn := UiKit.vn_button(Loc.t("setting_vibration") + ("：开" if vib_on else "：关"), vib_on, 0, 40, 17)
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
	pv.add_child(UiKit.spacer())
	var back_b := UiKit.vn_button("← " + Loc.t("back"), false, 160, 40, 16)
	back_b.pressed.connect(func(): sfx.click(); _settings_back(return_to))
	var bottom := UiKit.hbox(8)
	bottom.add_child(UiKit.spacer())
	bottom.add_child(back_b)
	pv.add_child(bottom)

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
	var col := Color("#c8553d") if is_work else Color("#5f8a86")
	var panel := UiKit.vn_panel(Color(0.078, 0.063, 0.051, 0.62), UiKit.rgba("#d9a441", 0.2), 8, 12, false)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var h := UiKit.hbox(14)
	panel.add_child(h)
	var cv := UiKit.vbox(3)
	cv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(cv)
	var top := UiKit.hbox(8)
	top.add_child(UiKit.vn_label(str(card.get("title", "")), 20, Color("#fff6e3"), true, HORIZONTAL_ALIGNMENT_LEFT, false))
	top.add_child(UiKit.vn_label(str(card.get("title_en", "")), 12, Color(0.957, 0.918, 0.851, 0.5), false, HORIZONTAL_ALIGNMENT_LEFT, false))
	top.add_child(UiKit.spacer())
	cv.add_child(top)
	var summary := str(card.get("summary_en", card.get("summary", "")) if Loc.lang == "en" else card.get("summary", ""))
	cv.add_child(UiKit.vn_label(summary, 13, Color("#d9c9b4"), false, HORIZONTAL_ALIGNMENT_LEFT, true))
	var say_n := 0
	for b in card.get("beats", []):
		if str(b.get("type", "")) == "say":
			say_n += 1
	var meta := "%d 拍 · %d 句 · 体力 -%d" % [card.get("beats", []).size(), say_n, state.energy_cost_for(card)]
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
	var holder := _new_panel_screen(TRANSITION_NORMAL, 0.5)
	var margin := _panel_margin(holder, 28, 12, 28, 12)
	var v := UiKit.vbox(8)
	margin.add_child(v)
	var loc_name := str(loc.get("name", venue_id)) if Loc.lang == "zh" else str(loc.get("name_en", loc.get("name", venue_id)))
	var right_txt := "%.1f km · %s · %s %s" % [float(loc.get("distance", 0.0)), _kind_label(str(loc.get("kind", ""))), state.period_name(), state.weekday_label()]
	v.add_child(_panel_header(loc_name + " · " + str(loc.get("district", "")), func(): show_map(), right_txt))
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
		var empty_panel := UiKit.vn_panel(Color(0.078, 0.063, 0.051, 0.62), UiKit.rgba("#d9a441", 0.22), 8, 18, false)
		empty_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
		empty_panel.add_child(UiKit.vn_label(Loc.t("no_cards"), 18, Color("#fff6e3"), false, HORIZONTAL_ALIGNMENT_LEFT, true))
		v.add_child(empty_panel)
	else:
		var scroll := ScrollContainer.new()
		scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		v.add_child(scroll)
		var list := UiKit.vbox(8)
		list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.add_child(list)
		for c in cards:
			list.add_child(_build_venue_card(c))
	if venue_id == "home":
		var rest_panel := UiKit.vn_panel(Color(0.078, 0.063, 0.051, 0.62), UiKit.rgba("#d9a441", 0.22), 8, 12, false)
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

func _add_silhouette(layer: Control, char_id: String, color: Color, dimmed: bool, pos: Vector2, sz: Vector2) -> void:
	var sil := CharacterSilhouette.new()
	sil.set_character(char_id, color, dimmed, false)
	sil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(sil)
	sil.position = pos
	sil.size = sz

func _scene_silhouette_layer(root: Control, card: Dictionary, beat: Dictionary) -> void:
	var layer := Control.new()
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(layer)
	UiKit.full_rect(layer)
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
		for i in range(mini(2, others.size())):
			var cid := str(others[i])
			if i == 0:
				_add_silhouette(layer, cid, _silhouette_color(cid), true, Vector2(130, 70), Vector2(250, 360))
			else:
				_add_silhouette(layer, cid, _silhouette_color(cid), true, Vector2(740, 60), Vector2(260, 372))
	else:
		var other_id := ""
		for cid in others:
			if str(cid) != active_id:
				other_id = str(cid)
				break
		if other_id != "":
			_add_silhouette(layer, other_id, _silhouette_color(other_id), true, Vector2(130, 70), Vector2(250, 360))
		_add_silhouette(layer, active_id, active_color, false, Vector2(730, 48), Vector2(280, 384))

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

func _your_line_panel(beat: Dictionary, difficulty: String) -> PanelContainer:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_theme_stylebox_override("panel", UiKit.stylebox(Color(0.169, 0.133, 0.098, 0.72), UiKit.rgba("#d9a441", 0.22), 6, 1, 10, false))
	var h := UiKit.hbox(10)
	p.add_child(h)
	var bar := ColorRect.new()
	bar.color = UiKit.GOLD
	bar.custom_minimum_size = Vector2(3, 0)
	bar.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(bar)
	var tv := UiKit.vbox(2)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(tv)
	tv.add_child(UiKit.vn_label(Loc.t("your_line"), 12, UiKit.GOLD, false, HORIZONTAL_ALIGNMENT_LEFT, false))
	if difficulty == "read":
		var te := UiKit.vn_label(str(beat.get("target_en", "")), 21, Color("#fff6e3"), true, HORIZONTAL_ALIGNMENT_LEFT, true)
		te.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tv.add_child(te)
		var tz := UiKit.vn_label(str(beat.get("target_zh", "")), 14, Color("#d9c9b4"), false, HORIZONTAL_ALIGNMENT_LEFT, true)
		tz.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tv.add_child(tz)
	else:
		var tm := UiKit.vn_label(str(beat.get("target_zh", "")), 21, Color("#fff6e3"), true, HORIZONTAL_ALIGNMENT_LEFT, true)
		tm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tv.add_child(tm)
	return p

func _render_answer_input() -> Control:
	var row := UiKit.hbox(10)
	var voice_ok := voice.is_available()
	var use_kb := (not voice_ok) or bool(scene.get("use_keyboard", true))
	if not use_kb:
		var mic := UiKit.vn_button(Loc.t("hold_to_speak"), true, 176, 44, 17)
		mic.focus_mode = Control.FOCUS_NONE
		mic.button_down.connect(_start_voice_hold)
		mic.button_up.connect(_release_voice_hold)
		row.add_child(mic)
		var status := UiKit.vn_label(Loc.t("hold_to_speak") + " · Space", 13, Color("#e5d6bf"), false, HORIZONTAL_ALIGNMENT_LEFT, false)
		status.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mic_status_label = status
		row.add_child(status)
		row.add_child(UiKit.spacer())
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

func _render_judged_block(beat: Dictionary, difficulty: String) -> Control:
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
	elif difficulty == "memorize":
		var t_en := str(beat.get("target_en", ""))
		var t_zh := str(beat.get("target_zh", ""))
		extra = t_en + ("  ·  " + t_zh if t_zh != "" else "")
	if extra != "":
		v.add_child(UiKit.vn_label(extra, 14, Color("#f3e8d5"), true, HORIZONTAL_ALIGNMENT_LEFT, true))
	var row := UiKit.hbox(10)
	if (outcome == "unclear" or outcome == "wrong" or tier == "fail") and _can_retry():
		var rb := UiKit.vn_button(_retry_state_text(), false, 190, 34, 13)
		rb.focus_mode = Control.FOCUS_NONE
		rb.pressed.connect(func(): _scene_retry())
		row.add_child(rb)
	row.add_child(UiKit.spacer())
	row.add_child(UiKit.vn_label("▼ " + Loc.t("click_continue"), 12, Color(0.957, 0.918, 0.851, 0.55), false, HORIZONTAL_ALIGNMENT_RIGHT, false))
	v.add_child(row)
	return v

func _render_scene_dialog() -> PanelContainer:
	var panel := UiKit.vn_panel(Color(0.063, 0.051, 0.043, 0.9), UiKit.rgba("#d9a441", 0.36), 10, 16, true)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := UiKit.vbox(7)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_child(v)
	var beats: Array = scene["beats"]
	var idx := int(scene["idx"])
	var card: Dictionary = scene["card"]
	if idx >= beats.size():
		_render_choice_dialog(v, card)
		return panel
	var beat: Dictionary = beats[idx]
	var is_locked := bool(scene["beat_locked"])
	var will_type := (not is_locked) and (not bool(scene.get("input_active", false))) and bool(scene.get("beat_just_entered", false))
	var head := UiKit.hbox(8)
	var speaker_name := _speaker_name(beat)
	if speaker_name == "":
		speaker_name = "旁白" if Loc.lang == "zh" else "Narration"
	var name_plate := PanelContainer.new()
	name_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sname_col := _speaker_color(beat)
	name_plate.add_theme_stylebox_override("panel", UiKit.stylebox(sname_col.darkened(0.3), Color(0.957, 0.918, 0.851, 0.25), 4, 1, 8, false))
	name_plate.add_child(UiKit.vn_label(speaker_name, 15, Color("#fff6e3"), false, HORIZONTAL_ALIGNMENT_LEFT, false))
	head.add_child(name_plate)
	head.add_child(UiKit.spacer())
	v.add_child(head)
	var npc_en := str(beat.get("npc_en", ""))
	var npc_zh := str(beat.get("npc_zh", ""))
	if npc_en != "":
		var le := UiKit.vn_label(npc_en, 24, Color("#fff6e3"), true, HORIZONTAL_ALIGNMENT_LEFT, true)
		le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if will_type:
			le.visible_characters = 0
			typing_labels.append([le, npc_en.length()])
		v.add_child(le)
	if npc_zh != "" and npc_zh != npc_en:
		var lz := UiKit.vn_label(npc_zh, 15, Color("#d9c9b4"), false, HORIZONTAL_ALIGNMENT_LEFT, true)
		lz.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if will_type:
			lz.visible_characters = 0
			typing_labels.append([lz, npc_zh.length()])
		v.add_child(lz)
	var btype := str(beat.get("type", ""))
	if btype in ["chore", "narrate"]:
		var hint_row := UiKit.hbox()
		hint_row.add_child(UiKit.spacer())
		hint_row.add_child(UiKit.vn_label("▼", 14, Color(0.957, 0.918, 0.851, 0.55), false, HORIZONTAL_ALIGNMENT_RIGHT, false))
		v.add_child(hint_row)
		return panel
	var difficulty := str(state.state["difficulty"])
	if not is_locked:
		if difficulty == "choice":
			var opts: Array = scene.get("options", [])
			for i in range(opts.size()):
				var ob := UiKit.vn_button("%s. %s" % [char(65 + i), str(opts[i])], false, 0, 38, 16)
				ob.alignment = HORIZONTAL_ALIGNMENT_LEFT
				ob.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				ob.focus_mode = Control.FOCUS_NONE
				ob.pressed.connect(_on_say_option.bind(str(opts[i])))
				v.add_child(ob)
		else:
			v.add_child(_your_line_panel(beat, difficulty))
			if not bool(scene.get("input_active", false)):
				v.add_child(UiKit.vn_label(Loc.t("tap_to_speak"), 13, UiKit.GOLD, false, HORIZONTAL_ALIGNMENT_LEFT, false))
			else:
				v.add_child(_render_answer_input())
	else:
		v.add_child(_render_judged_block(beat, difficulty))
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
		row.add_child(UiKit.vn_label("▼ " + Loc.t("click_continue"), 12, Color(0.957, 0.918, 0.851, 0.55), false, HORIZONTAL_ALIGNMENT_RIGHT, false))
		v.add_child(row)
	else:
		var opts: Array = ch0.get("options", [])
		for i in range(opts.size()):
			var opt: Dictionary = opts[i]
			var txt := str(opt.get("text", ""))
			if Loc.lang == "en" and opt.has("text_en"):
				txt = str(opt.get("text_en", ""))
			var b := UiKit.vn_button(txt, i == 0, 0, 38, 16)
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
	var venue := ContentDB.location(venue_id)
	var p := int(state.state["period"])
	_set_bg(venue_id, p if p <= 2 else 2)
	var beats: Array = scene["beats"]
	var idx := int(scene["idx"])
	var cur_beat: Dictionary = {} if idx >= beats.size() else beats[idx]
	var duration := TRANSITION_EMPHASIS if bool(scene.get("is_story", false)) or idx >= beats.size() - 1 else TRANSITION_NORMAL
	var root := _new_screen(fade, duration)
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
	root.add_child(_make_bottom_gradient(0.92))
	_scene_silhouette_layer(root, card, cur_beat)
	_record_scene_history(cur_beat, idx)
	var venue_name := str(venue.get("name", venue_id)) if Loc.lang == "zh" else str(venue.get("name_en", venue.get("name", venue_id)))
	var top_label := UiKit.vn_label("%s · %s" % [venue_name, state.period_name()], 13, Color(0.957, 0.918, 0.851, 0.6), false, HORIZONTAL_ALIGNMENT_LEFT, false)
	top_label.position = Vector2(28, 18)
	top_label.size = Vector2(400, 20)
	root.add_child(top_label)
	var stat_label := UiKit.vn_label("", 13, Color(0.957, 0.918, 0.851, 0.85), false, HORIZONTAL_ALIGNMENT_RIGHT, false)
	stat_label.position = Vector2(780, 18)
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
	_spawn_float_feedback(result)
	_flash_corner_stat()

func _spawn_float_feedback(result: Dictionary) -> void:
	var tier := str(result.get("tier", "fail"))
	var outcome := str(result.get("outcome", ""))
	var text := Judge.tier_display_i18n(tier)
	var col := Color("#9fd08a") if tier == "clear" else (UiKit.GOLD if tier == "basic" else (Color("#e5a35c") if tier == "fuzzy" else Color("#e57a66")))
	if outcome == "unclear":
		text = Loc.t("tier_unclear")
		col = Color("#e57a66")
	elif outcome == "wrong":
		text = Loc.t("tier_wrong")
		col = Color("#e57a66")
	if not bool(scene.get("is_story", false)) and int(result.get("pay", 0)) > 0:
		text += "  +¥%d" % int(result.get("pay", 0))
	var lbl := UiKit.vn_label(text, 24, col, true, HORIZONTAL_ALIGNMENT_LEFT, false)
	lbl.z_index = 80
	lbl.position = Vector2(760, 396)
	add_child(lbl)
	var tw := lbl.create_tween().set_parallel(true)
	tw.tween_property(lbl, "position:y", 350.0, TRANSITION_EMPHASIS).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.45).set_delay(0.35)
	tw.finished.connect(lbl.queue_free)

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
	var panel := UiKit.vn_panel(Color(0.071, 0.055, 0.047, 0.88), UiKit.rgba("#d9a441", 0.32), 12, 22, false)
	panel.position = Vector2(110, 120)
	panel.size = Vector2(880, 520)
	root.add_child(panel)
	var pv := UiKit.vbox(9)
	panel.add_child(pv)
	var venue_name := str(venue.get("name", sr["venue"])) if Loc.lang == "zh" else str(venue.get("name_en", venue.get("name", sr["venue"])))
	pv.add_child(UiKit.vn_label("%s · %s · %s" % [Loc.t("single_settlement"), venue_name, str(sr.get("worked_period_label", state.period_name()))], 13, UiKit.GOLD, true, HORIZONTAL_ALIGNMENT_LEFT, false))
	pv.add_child(UiKit.vn_label(str(card.get("title", "")), 32, Color("#fff6e3"), true, HORIZONTAL_ALIGNMENT_LEFT, true))
	if str(card.get("title_en", "")) != "":
		pv.add_child(UiKit.vn_label(str(card.get("title_en", "")), 14, Color(0.957, 0.918, 0.851, 0.5), false, HORIZONTAL_ALIGNMENT_LEFT, true))
	var is_story := bool(sr["is_story"])
	var total_energy := int(sr["energy_cost"]) + int(sr["retry_energy"])
	var hourly := 0
	if not is_story:
		hourly = int(round(float(sr["pay_total"]) / 0.5))
	var stats := UiKit.hbox(10)
	if is_story:
		stats.add_child(_stat_block("场景", "剧情 / 练习"))
		stats.add_child(_stat_block("判定拍数", "%d 拍" % int(sr["say_total"])))
		stats.add_child(_stat_block("体力消耗", "%d" % total_energy))
		stats.add_child(_stat_block("剩余体力", "%d/%d" % [int(state.state["energy"]), int(state.state["energy_max"])]))
	else:
		stats.add_child(_stat_block(Loc.t("income"), state.format_money(sr["pay_total"]), UiKit.GOLD))
		stats.add_child(_stat_block(Loc.t("proficiency"), "+%d" % int(sr["skill_total"]), Color("#b9d9a8")))
		stats.add_child(_stat_block("时薪" if Loc.lang == "zh" else "Hourly", state.format_money(hourly) + "/h"))
		stats.add_child(_stat_block("体力", "%d（剩 %d）" % [total_energy, int(state.state["energy"])]))
	pv.add_child(stats)
	pv.add_child(UiKit.hsep(UiKit.rgba("#f4ead9", 0.12)))
	pv.add_child(UiKit.vn_label(Loc.tf("single_summary", [int(sr["say_total"]), int(sr["pay_total"]), int(sr["skill_total"])]), 17, Color("#e3d6c2"), false, HORIZONTAL_ALIGNMENT_LEFT, true))
	if bool(state.state["difficulty"] == "choice") and not is_story:
		pv.add_child(UiKit.vn_label(Loc.t("skill_zero_choice"), 13, Color(0.957, 0.918, 0.851, 0.55), false, HORIZONTAL_ALIGNMENT_LEFT, true))
	var gains: Dictionary = sr["gains"]
	var gain_texts := []
	for ch in gains.get("affinity", {}).keys():
		var c := ContentDB.character(str(ch))
		var d := int(gains["affinity"][ch])
		if d != 0:
			gain_texts.append("%s %+d" % [c.get("name", ch), d])
	if not gain_texts.is_empty():
		pv.add_child(UiKit.vn_label("关系 · " + "，".join(gain_texts), 15, Color("#9fd0c9"), true, HORIZONTAL_ALIGNMENT_LEFT, true))
	for g in gains.get("grants", []):
		var up := ContentDB.upgrade(str(g))
		pv.add_child(UiKit.vn_label("获得 · " + str(up.get("name", g)), 15, Color("#b9d9a8"), true, HORIZONTAL_ALIGNMENT_LEFT, true))
	if int(gains.get("energy", 0)) != 0:
		pv.add_child(UiKit.vn_label("体力 %+d" % int(gains["energy"]), 14, Color("#9fd0c9"), false, HORIZONTAL_ALIGNMENT_LEFT, true))
	if int(gains.get("cash_bonus", 0)) != 0:
		pv.add_child(UiKit.vn_label("额外报酬 ¥%d" % int(gains["cash_bonus"]), 14, Color("#9fd0c9"), false, HORIZONTAL_ALIGNMENT_LEFT, true))
	if str(sr.get("choice_result_text", "")) != "":
		pv.add_child(UiKit.vn_label(str(sr["choice_result_text"]), 16, Color("#f3d9a0"), true, HORIZONTAL_ALIGNMENT_LEFT, true))
	if int(sr.get("skipped_chores", 0)) > 0:
		pv.add_child(UiKit.vn_label("点单速记板 · 跳过 %d 个杂务拍" % int(sr["skipped_chores"]), 13, Color(0.957, 0.918, 0.851, 0.55), false, HORIZONTAL_ALIGNMENT_LEFT, true))
	pv.add_child(UiKit.spacer())
	var go_row := UiKit.hbox(10)
	var next_period := int(state.state["period"])
	var next_txt := "三个时段用完了，进入日结" if next_period > 2 else ("下一个时段 · %s" % state.period_name_for(next_period))
	var nl := UiKit.vn_label(next_txt, 14, UiKit.GOLD, false, HORIZONTAL_ALIGNMENT_LEFT, false)
	nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	go_row.add_child(nl)
	var go := UiKit.vn_button(Loc.t("continue"), true, 180, 46, 19)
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
	var holder := _new_panel_screen(TRANSITION_NORMAL, 0.64)
	var margin := _panel_margin(holder, 120, 14, 120, 12)
	var v := UiKit.vbox(8)
	margin.add_child(v)
	v.add_child(_panel_header(Loc.t("daily_settlement") + " · " + Loc.tf("day", [int(report["day"])]), func(): toast("日结后进入下一天或交房租。"), "%s · %s" % [Loc.tf("month", [int(report["month"])]), state.weekday_label()]))
	var panel := UiKit.vn_panel(Color(0.078, 0.063, 0.051, 0.72), UiKit.rgba("#d9a441", 0.28), 10, 20, false)
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(panel)
	var pv := UiKit.vbox(8)
	panel.add_child(pv)
	var stats := UiKit.hbox(10)
	stats.add_child(_stat_block(Loc.t("today_income"), state.format_money(report["income"]), UiKit.GOLD))
	stats.add_child(_stat_block(Loc.t("hourly_wage"), state.format_money(report["hourly"]) + "/h"))
	stats.add_child(_stat_block(Loc.t("orders"), "%d" % int(report["orders"])))
	stats.add_child(_stat_block("剧情" if Loc.lang == "zh" else "Stories", "%d" % int(report["story_count"])))
	pv.add_child(stats)
	pv.add_child(UiKit.vn_label(Loc.tf("daily_summary", [int(report["income"]), int(report["orders"]), int(report["work_minutes"])]) + " " + Loc.tf("daily_story_summary", [int(report["story_count"])]), 15, Color("#e3d6c2"), false, HORIZONTAL_ALIGNMENT_LEFT, true))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	pv.add_child(scroll)
	var body := UiKit.vbox(6)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(body)
	body.add_child(UiKit.vn_label("熟练度" if Loc.lang == "zh" else "Proficiency", 14, UiKit.GOLD, true, HORIZONTAL_ALIGNMENT_LEFT, false))
	for ln in _skill_progress_lines():
		body.add_child(UiKit.vn_label("· " + str(ln), 13, Color("#e3d6c2"), false, HORIZONTAL_ALIGNMENT_LEFT, true))
	var effects: Array = report["effects"]
	if not effects.is_empty():
		body.add_child(UiKit.hsep(UiKit.rgba("#f4ead9", 0.12)))
		body.add_child(UiKit.vn_label(Loc.t("effects_today"), 14, UiKit.GOLD, true, HORIZONTAL_ALIGNMENT_LEFT, false))
		for e in effects:
			body.add_child(UiKit.vn_label("· " + str(e), 13, Color("#9fd0c9"), false, HORIZONTAL_ALIGNMENT_LEFT, true))
	if bool(state.state["in_arrears"]):
		pv.add_child(UiKit.vn_label(Loc.tf("arrears_warning", [int(state.state["arrears_left"])]), 14, Color("#f0b6a6"), true, HORIZONTAL_ALIGNMENT_LEFT, true))
	elif int(state.state["day"]) >= 30:
		pv.add_child(UiKit.vn_label(Loc.t("rent_warning_30"), 14, UiKit.GOLD, true, HORIZONTAL_ALIGNMENT_LEFT, true))
	var btn_row := UiKit.hbox(10)
	btn_row.add_child(UiKit.spacer())
	var go := UiKit.vn_button(_daily_button_text(), true, 220, 46, 19)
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
	var panel := UiKit.vn_panel(Color(0.071, 0.055, 0.047, 0.9), UiKit.rgba("#d9a441", 0.32), 12, 24, false)
	panel.position = Vector2(170, 130)
	panel.size = Vector2(760, 470)
	root.add_child(panel)
	var pv := UiKit.vbox(10)
	panel.add_child(pv)
	pv.add_child(UiKit.vn_label(Loc.t("rent_title"), 14, UiKit.GOLD, true, HORIZONTAL_ALIGNMENT_LEFT, false))
	var title_row := UiKit.hbox(12)
	title_row.add_child(UiKit.vn_label("第 %d 个月 · 第 %d 天" % [int(state.state["month"]), int(state.state["day"])], 22, Color("#e3d6c2"), true, HORIZONTAL_ALIGNMENT_LEFT, false))
	title_row.add_child(UiKit.spacer())
	title_row.add_child(UiKit.vn_label(state.format_money(rent), 44, Color("#fff6e3"), true, HORIZONTAL_ALIGNMENT_RIGHT, false))
	pv.add_child(title_row)
	pv.add_child(UiKit.hsep(UiKit.rgba("#f4ead9", 0.12)))
	var stats := UiKit.hbox(10)
	stats.add_child(_stat_block("手上现金", state.format_money(cash)))
	stats.add_child(_stat_block("差额", state.format_money(shortfall) if shortfall > 0 else "已够", UiKit.GOLD if shortfall > 0 else Color("#b9d9a8")))
	stats.add_child(_stat_block("周叔好感", "%d/100" % zhou_aff))
	stats.add_child(_stat_block(Loc.t("rent_buffer"), "%d 天" % buffer))
	pv.add_child(stats)
	var line := ""
	if cash >= rent:
		line = Loc.tf("rent_success_line", [rent]) + " 交完房租后，剩下 %s，进入月底结局判定。" % state.format_money(cash - rent)
	else:
		line = Loc.tf("rent_fail_line", [shortfall]) + " " + (Loc.tf("buffer_line", [buffer, zhou_aff]) if buffer > 0 else Loc.t("buffer_none"))
	pv.add_child(UiKit.vn_label(line, 16, Color("#e3d6c2"), false, HORIZONTAL_ALIGNMENT_LEFT, true))
	pv.add_child(UiKit.spacer())
	var btn_row := UiKit.hbox(10)
	btn_row.add_child(UiKit.spacer())
	if cash >= rent:
		var pay_btn := UiKit.vn_button(Loc.t("rent_pay") + " " + state.format_money(rent), true, 240, 48, 19)
		pay_btn.pressed.connect(func(): sfx.click(); _on_pay_rent())
		btn_row.add_child(pay_btn)
	elif buffer > 0 and not bool(state.state["in_arrears"]):
		var grace_btn := UiKit.vn_button("进入欠租缓冲（%d 天）" % buffer, true, 260, 48, 18)
		grace_btn.pressed.connect(func(): _on_enter_arrears(buffer))
		btn_row.add_child(grace_btn)
	else:
		var bankrupt_btn := UiKit.vn_button("接受破产结局", true, 220, 48, 18)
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
	var panel := UiKit.vn_panel(Color(0.047, 0.039, 0.031, 0.74), UiKit.rgba("#d9a441", 0.3), 12, 26, false)
	panel.position = Vector2(150, 76)
	panel.size = Vector2(800, 608)
	root.add_child(panel)
	var pv := UiKit.vbox(9)
	panel.add_child(pv)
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
	var panel := UiKit.vn_panel(Color(0.071, 0.055, 0.047, 0.9), UiKit.rgba("#d9a441", 0.32), 12, 24, false)
	panel.position = Vector2(190, 160)
	panel.size = Vector2(720, 420)
	root.add_child(panel)
	var pv := UiKit.vbox(10)
	panel.add_child(pv)
	pv.add_child(UiKit.vn_label(Loc.t("share_addon_title"), 14, UiKit.GOLD, true, HORIZONTAL_ALIGNMENT_LEFT, false))
	pv.add_child(UiKit.vn_label("第二个月，房租涨到 ¥1800", 32, Color("#fff6e3"), true, HORIZONTAL_ALIGNMENT_LEFT, true))
	pv.add_child(UiKit.vn_label("方姐把追加投入的单子放在你面前：咖啡店这个月要补 ¥500 才能继续保住 20% 份额。\n补不上，就按说好的退出份额；退出后你仍然可以在这座城市打工、生活、看第二个月的结局。", 16, Color("#e3d6c2"), false, HORIZONTAL_ALIGNMENT_LEFT, true))
	var stats := UiKit.hbox(10)
	stats.add_child(_stat_block("手上现金", state.format_money(state.state["cash"])))
	stats.add_child(_stat_block("追加投入", state.format_money(state.cfg.get("share_addon", 500)), UiKit.GOLD))
	stats.add_child(_stat_block("本月房租", state.format_money(state.state["rent_due"])))
	pv.add_child(stats)
	pv.add_child(UiKit.spacer())
	var cost := int(state.cfg.get("share_addon", 500))
	var btn_row := UiKit.hbox(10)
	var pay_b := UiKit.vn_button(Loc.t("share_addon_pay") if int(state.state["cash"]) >= cost else "现金不足，还差 ¥%d" % (cost - int(state.state["cash"])), true, 280, 46, 17)
	pay_b.disabled = int(state.state["cash"]) < cost
	pay_b.pressed.connect(func(): _on_share_choice(true))
	btn_row.add_child(pay_b)
	var exit_b := UiKit.vn_button(Loc.t("share_addon_exit"), false, 180, 46, 17)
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
