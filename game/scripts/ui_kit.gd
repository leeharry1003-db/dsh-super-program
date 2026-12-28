class_name UiKit
extends RefCounted
## 统一的暖色纸感 UI 主题与控件工厂。所有美术都来自代码，不引入图片素材。

const PAPER := Color("#f3e8d5")
const PAPER_DARK := Color("#e4d2b6")
const PAPER_LIGHT := Color("#fffaf0")
const INK := Color("#2b2420")
const MUTED := Color("#7b6b5d")
const RED := Color("#c8553d")
const RED_DARK := Color("#9e3f2d")
const GOLD := Color("#f5bd76")
const GOLD_DARK := Color("#a97b25")
const TEAL := Color("#3d6b6b")
const GREEN := Color("#6f8f6a")
const NAVY := Color("#38405a")
const WHITE := Color("#fff9ef")
const DARK_PANEL := Color("#1e1916")
const SHADOW := Color(0.08, 0.06, 0.05, 0.28)

static func rgba(hex: String, alpha: float = 1.0) -> Color:
	var c := Color(hex)
	c.a = clampf(alpha, 0.0, 1.0)
	return c

static var _theme: Theme
static var _font_sans: SystemFont
static var _font_serif: SystemFont

static func sans_font() -> Font:
	if _font_sans == null:
		_font_sans = SystemFont.new()
		_font_sans.font_names = PackedStringArray([
			"Microsoft YaHei UI", "Microsoft YaHei", "Noto Sans CJK SC", "Noto Sans SC",
			"Source Han Sans SC", "WenQuanYi Micro Hei", "PingFang SC", "Heiti SC",
			"SimHei", "DejaVu Sans", "sans-serif",
		])
		_font_sans.font_weight = 500
	return _font_sans

static func serif_font() -> Font:
	if _font_serif == null:
		_font_serif = SystemFont.new()
		_font_serif.font_names = PackedStringArray([
			"Georgia", "Times New Roman", "Noto Serif CJK SC", "Source Han Serif SC", "Songti SC", "SimSun", "DejaVu Serif", "serif",
		])
		_font_serif.font_weight = 400
		var song := SystemFont.new()
		song.font_names = PackedStringArray(["Noto Serif SC", "SimSun", "Songti SC", "Noto Serif CJK SC"])
		song.font_weight = 550
		_font_serif.fallbacks = [song]
	return _font_serif

static func stylebox(bg: Color, border: Color = Color(0, 0, 0, 0), radius: int = 12, bw: int = 1, pad: int = 14, shadow: bool = false) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad
	sb.content_margin_right = pad
	sb.content_margin_top = pad * 0.7
	sb.content_margin_bottom = pad * 0.7
	if shadow:
		sb.shadow_color = SHADOW
		sb.shadow_size = 8
		sb.shadow_offset = Vector2(0, 4)
	return sb

static func theme() -> Theme:
	if _theme != null:
		return _theme
	var th := Theme.new()
	th.default_font = sans_font()
	th.default_font_size = 20
	th.set_font("font", "Label", sans_font())
	th.set_font_size("font_size", "Label", 20)
	th.set_color("font_color", "Label", INK)
	# Button
	th.set_stylebox("normal", "Button", stylebox(PAPER_LIGHT, Color("#cdbb9f"), 10, 1, 14))
	th.set_stylebox("hover", "Button", stylebox(Color("#fffdf7"), INK, 10, 2, 14))
	th.set_stylebox("pressed", "Button", stylebox(GOLD, INK, 10, 2, 14))
	th.set_stylebox("disabled", "Button", stylebox(Color("#e6dccb"), Color("#d6c9b5"), 10, 1, 14))
	th.set_stylebox("focus", "Button", stylebox(Color(0, 0, 0, 0), GOLD, 10, 2, 14))
	th.set_color("font_color", "Button", INK)
	th.set_color("font_hover_color", "Button", INK)
	th.set_color("font_pressed_color", "Button", INK)
	th.set_color("font_focus_color", "Button", INK)
	th.set_color("font_disabled_color", "Button", Color("#a99c8b"))
	th.set_font_size("font_size", "Button", 19)
	# LineEdit
	th.set_stylebox("normal", "LineEdit", stylebox(PAPER_LIGHT, Color("#bfae94"), 10, 1, 12))
	th.set_stylebox("focus", "LineEdit", stylebox(Color("#fffdf7"), GOLD_DARK, 10, 2, 12))
	th.set_stylebox("read_only", "LineEdit", stylebox(PAPER_DARK, Color("#bfae94"), 10, 1, 12))
	th.set_color("font_color", "LineEdit", INK)
	th.set_color("font_placeholder_color", "LineEdit", Color("#9b8b7c"))
	th.set_color("caret_color", "LineEdit", RED)
	th.set_font_size("font_size", "LineEdit", 21)
	# Panel
	th.set_stylebox("panel", "PanelContainer", stylebox(PAPER_LIGHT, Color("#cdbb9f"), 16, 1, 20, true))
	# ScrollContainer
	th.set_stylebox("panel", "ScrollContainer", StyleBoxEmpty.new())
	# HSlider
	th.set_stylebox("slider", "HSlider", stylebox(Color("#d8c7ad"), Color("#bfae94"), 5, 0, 0))
	th.set_stylebox("grabber_area", "HSlider", stylebox(RED, RED, 5, 0, 0))
	th.set_stylebox("grabber_area_highlight", "HSlider", stylebox(RED_DARK, RED_DARK, 5, 0, 0))
	_theme = th
	return th

static func full_rect(node: Control) -> void:
	node.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

static func label(text: String, size: int = 20, color: Color = INK, serif: bool = false, align: int = HORIZONTAL_ALIGNMENT_LEFT, wrap: bool = true) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_font_override("font", serif_font() if serif else sans_font())
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

static func rich_label(text: String, size: int = 20, color: Color = INK, serif: bool = false) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.add_theme_font_size_override("normal_font_size", size)
	r.add_theme_color_override("default_color", color)
	r.add_theme_font_override("normal_font", serif_font() if serif else sans_font())
	r.add_theme_font_override("bold_font", sans_font())
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.text = text
	return r

static func button(text: String, primary: bool = false, danger: bool = false, ghost: bool = false, min_width: int = 0, min_height: int = 46, font_size: int = 19) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_ALL
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.custom_minimum_size = Vector2(min_width, min_height)
	b.add_theme_font_override("font", sans_font())
	b.add_theme_font_size_override("font_size", font_size)
	b.add_theme_stylebox_override("focus", stylebox(Color(0, 0, 0, 0), GOLD, 10, 3, 12))
	if primary:
		b.add_theme_stylebox_override("normal", stylebox(RED, RED_DARK, 10, 1, 14, true))
		b.add_theme_stylebox_override("hover", stylebox(Color("#dd6046"), RED_DARK, 10, 2, 14, true))
		b.add_theme_stylebox_override("pressed", stylebox(RED_DARK, INK, 10, 2, 14))
		b.add_theme_color_override("font_color", WHITE)
		b.add_theme_color_override("font_hover_color", WHITE)
		b.add_theme_color_override("font_pressed_color", WHITE)
		b.add_theme_color_override("font_focus_color", WHITE)
	elif danger:
		b.add_theme_stylebox_override("normal", stylebox(Color("#f5ded7"), Color("#c8553d"), 10, 1, 14))
		b.add_theme_stylebox_override("hover", stylebox(Color("#efc7bc"), RED, 10, 2, 14))
		b.add_theme_stylebox_override("pressed", stylebox(RED, RED_DARK, 10, 2, 14))
		b.add_theme_color_override("font_color", RED_DARK)
		b.add_theme_color_override("font_hover_color", RED_DARK)
		b.add_theme_color_override("font_pressed_color", WHITE)
		b.add_theme_color_override("font_focus_color", RED_DARK)
	elif ghost:
		b.add_theme_stylebox_override("normal", stylebox(Color(255, 255, 255, 0.0), Color(43, 36, 32, 0.25), 10, 1, 12))
		b.add_theme_stylebox_override("hover", stylebox(Color(255, 255, 255, 0.45), INK, 10, 1, 12))
		b.add_theme_stylebox_override("pressed", stylebox(Color(255, 255, 255, 0.7), INK, 10, 1, 12))
		b.add_theme_color_override("font_color", INK)
		b.add_theme_color_override("font_hover_color", INK)
		b.add_theme_color_override("font_pressed_color", INK)
		b.add_theme_color_override("font_focus_color", INK)
	else:
		b.add_theme_stylebox_override("normal", stylebox(PAPER_LIGHT, Color("#c8b598"), 10, 1, 14))
		b.add_theme_stylebox_override("hover", stylebox(Color("#fffdf7"), INK, 10, 2, 14))
		b.add_theme_stylebox_override("pressed", stylebox(GOLD, INK, 10, 2, 14))
		b.add_theme_color_override("font_color", INK)
		b.add_theme_color_override("font_hover_color", INK)
		b.add_theme_color_override("font_pressed_color", INK)
		b.add_theme_color_override("font_focus_color", INK)
	return b

static func panel(bg: Color = PAPER_LIGHT, border: Color = Color("#cdbb9f"), radius: int = 16, pad: int = 20, shadow: bool = true) -> PanelContainer:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_theme_stylebox_override("panel", stylebox(bg, border, radius, 1, pad, shadow))
	return p

static func vbox(sep: int = 12) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", sep)
	return v

static func hbox(sep: int = 12) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_theme_constant_override("separation", sep)
	return h

static func spacer(min_size: Vector2 = Vector2(0, 0), expand: bool = true) -> Control:
	var c := Control.new()
	c.custom_minimum_size = min_size
	if expand:
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c

static func margin(child: Control, left: int = 24, top: int = 20, right: int = 24, bottom: int = 20) -> MarginContainer:
	var m := MarginContainer.new()
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_theme_constant_override("margin_left", left)
	m.add_theme_constant_override("margin_top", top)
	m.add_theme_constant_override("margin_right", right)
	m.add_theme_constant_override("margin_bottom", bottom)
	if child != null:
		m.add_child(child)
	return m

static func pill(text: String, bg: Color, fg: Color = INK, font_size: int = 15) -> PanelContainer:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_theme_stylebox_override("panel", stylebox(bg, Color(0, 0, 0, 0), 20, 0, 10, false))
	var l := label(text, font_size, fg, false, HORIZONTAL_ALIGNMENT_CENTER, false)
	p.add_child(l)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p

static func hsep(color: Color = Color(43, 36, 32, 0.12)) -> ColorRect:
	var c := ColorRect.new()
	c.color = color
	c.custom_minimum_size = Vector2(0, 1)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


static func vn_panel(bg: Color = Color(0.078, 0.063, 0.051, 0.9), border: Color = Color(0.85, 0.64, 0.25, 0.32), radius: int = 12, pad: int = 18, shadow: bool = false) -> PanelContainer:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_theme_stylebox_override("panel", stylebox(bg, border, radius, 1, pad, shadow))
	return p

static func vn_button(text: String, primary: bool = false, min_width: int = 0, min_height: int = 42, font_size: int = 18) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_ALL
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.custom_minimum_size = Vector2(min_width, min_height)
	b.add_theme_font_override("font", sans_font())
	b.add_theme_font_size_override("font_size", font_size)
	style_action(b, primary)
	return b

# The label and its hit target are independent. Only the focus line needs a border.
static func style_action(b: Button, selected: bool, on_paper: bool = false) -> void:
	var accent := Color("#984524") if on_paper else GOLD
	var ink := INK if on_paper else WHITE
	b.add_theme_font_override("font", serif_font())
	for mode in ["normal", "pressed", "hover", "focus", "disabled"]:
		var focused: bool = mode in ["hover", "pressed", "focus"]
		var line := stylebox(Color(accent, 0.08) if focused else Color.TRANSPARENT, accent, 0, 0, 6)
		line.border_width_bottom = 2 if focused or (selected and mode == "normal") else 0
		b.add_theme_stylebox_override(mode, line)
	b.add_theme_color_override("font_color", accent if selected else ink)
	for key in ["font_pressed_color","font_hover_color","font_focus_color"]:
		b.add_theme_color_override(key, accent)
	b.add_theme_color_override("font_disabled_color", Color(ink, 0.5))

static func fade(from: Color, to: Color, horizontal: bool = false) -> TextureRect:
	var tex := GradientTexture2D.new()
	tex.gradient = Gradient.new()
	tex.gradient.colors = PackedColorArray([from, to])
	tex.width = 256 if horizontal else 2
	tex.height = 2 if horizontal else 256
	tex.fill_to = Vector2.RIGHT if horizontal else Vector2.DOWN
	var layer := TextureRect.new()
	layer.texture = tex
	layer.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return layer

static func place(parent: Control, item: Control, x: float, y: float, w: float, h: float) -> void:
	item.position = Vector2(x,y)
	item.size = Vector2(w,h)
	parent.add_child(item)

static func vn_label(text: String, size: int = 20, color: Color = Color("#f4ead9"), serif: bool = false, align: int = HORIZONTAL_ALIGNMENT_LEFT, wrap: bool = true) -> Label:
	return label(text, size, color, serif, align, wrap)

static func vn_slider(value: float, min_value: float, max_value: float, step: float = 5.0) -> HSlider:
	var slider := HSlider.new()
	slider.min_value = min_value
	slider.max_value = max_value
	slider.step = step
	slider.value = value
	slider.custom_minimum_size = Vector2(0, 30)
	slider.focus_mode = Control.FOCUS_ALL
	slider.add_theme_stylebox_override("slider", stylebox(Color("#836758"), Color.TRANSPARENT, 0, 0, 2))
	slider.add_theme_stylebox_override("grabber_area", stylebox(GOLD, GOLD, 0, 0, 2))
	slider.add_theme_stylebox_override("grabber_area_highlight", stylebox(Color("#f0c06a"), GOLD, 0, 0, 2))
	return slider

static func vn_line_edit(placeholder: String = "") -> LineEdit:
	var le := LineEdit.new()
	le.placeholder_text = placeholder
	le.custom_minimum_size = Vector2(0, 46)
	for mode in ["normal", "focus"]:
		var line := stylebox(Color("#ffffff08"), GOLD if mode == "focus" else MUTED, 0, 0, 8)
		line.border_width_bottom = 1
		le.add_theme_stylebox_override(mode, line)
	le.add_theme_color_override("font_color", Color("#fff6e3"))
	le.add_theme_color_override("font_placeholder_color", Color(0.957, 0.918, 0.851, 0.4))
	le.add_theme_color_override("caret_color", GOLD)
	le.add_theme_font_size_override("font_size", 21)
	return le
