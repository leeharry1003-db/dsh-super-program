class_name CharacterSilhouette
extends Control
## 程序化人物剪影：靠轮廓、发型与少量色块区分人物。

var character_id := "customer"
var accent := Color("#b07a62")
var dimmed := false
var flip := false

const INK := Color("#2b2420")
const LIGHT := Color("#fff6e3")

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)

func set_character(id: String, color: Color, is_dimmed: bool = false, is_flip: bool = false) -> void:
	character_id = id
	accent = color
	dimmed = is_dimmed
	flip = is_flip
	queue_redraw()

func _hashv(s: String) -> int:
	var h := 0
	for i in range(s.length()):
		h = (h * 31 + s.unicode_at(i)) & 0x7fffffff
	return h

func _draw() -> void:
	var w := size.x
	var h := size.y
	if w <= 2.0 or h <= 2.0:
		return
	var cx := w * 0.5
	if flip:
		cx = w * 0.5
	var body_col := accent
	var skin := Color("#e8c7a8")
	var hair := Color("#2b2420")
	var alpha := 0.42 if dimmed else 1.0
	if dimmed:
		body_col = accent.lerp(Color("#b9ad9e"), 0.55)
		skin = skin.lerp(Color("#cfc2b0"), 0.55)
		hair = hair.lerp(Color("#8d8175"), 0.55)
	var base_y := h * 0.92
	var head_cy := h * 0.30
	var head_r := h * 0.11
	# 肩膀/身体
	var shoulder_y := h * 0.45
	var body := PackedVector2Array([
		Vector2(cx - w * 0.09, shoulder_y),
		Vector2(cx - w * 0.30, shoulder_y + h * 0.10),
		Vector2(cx - w * 0.36, base_y),
		Vector2(cx + w * 0.36, base_y),
		Vector2(cx + w * 0.30, shoulder_y + h * 0.10),
		Vector2(cx + w * 0.09, shoulder_y),
	])
	draw_colored_polygon(body, Color(body_col, alpha))
	# 衣领
	draw_line(Vector2(cx - 10, head_cy + head_r + 6), Vector2(cx, shoulder_y + h * 0.03), Color(INK, alpha), 3.0, true)
	draw_line(Vector2(cx + 10, head_cy + head_r + 6), Vector2(cx, shoulder_y + h * 0.03), Color(INK, alpha), 3.0, true)
	# 脖子
	draw_rect(Rect2(cx - head_r * 0.35, head_cy + head_r * 0.8, head_r * 0.7, h * 0.07), Color(skin, alpha), true)
	# 头
	draw_circle(Vector2(cx, head_cy), head_r, Color(skin, alpha))
	# 头发（按 id 变体）
	var variant := _hashv(character_id) % 5
	var hair_col := Color(hair, alpha)
	match variant:
		0:
			# 短发/圆帽
			draw_arc(Vector2(cx, head_cy - head_r * 0.18), head_r * 1.03, PI, TAU, 24, hair_col, 10.0, true)
			draw_circle(Vector2(cx, head_cy - head_r * 0.82), head_r * 0.42, hair_col)
		1:
			# 长发
			draw_arc(Vector2(cx, head_cy - head_r * 0.18), head_r * 1.05, PI, TAU, 24, hair_col, 11.0, true)
			draw_rect(Rect2(cx - head_r * 1.05, head_cy - head_r * 0.35, head_r * 0.42, h * 0.24), hair_col, true)
			draw_rect(Rect2(cx + head_r * 0.63, head_cy - head_r * 0.35, head_r * 0.42, h * 0.24), hair_col, true)
		2:
			# 扎起的发髻
			draw_arc(Vector2(cx, head_cy - head_r * 0.15), head_r * 1.03, PI, TAU, 24, hair_col, 9.0, true)
			draw_circle(Vector2(cx + head_r * 0.45, head_cy - head_r * 0.95), head_r * 0.34, hair_col)
		3:
			# 光头/极短发
			draw_arc(Vector2(cx, head_cy - head_r * 0.1), head_r * 1.02, PI, TAU, 24, hair_col, 5.0, true)
		_:
			# 帽子
			draw_rect(Rect2(cx - head_r * 1.2, head_cy - head_r * 1.35, head_r * 2.4, head_r * 0.6), body_col.darkened(0.15), true)
			draw_rect(Rect2(cx - head_r * 1.55, head_cy - head_r * 1.0, head_r * 3.1, head_r * 0.25), body_col.darkened(0.15), true)
	# 轮廓重描，保证暗色衣身也能读出形状
	var outline := Color(INK, alpha)
	draw_line(Vector2(cx - w * 0.09, shoulder_y), Vector2(cx - w * 0.30, shoulder_y + h * 0.10), outline, 3.0, true)
	draw_line(Vector2(cx - w * 0.30, shoulder_y + h * 0.10), Vector2(cx - w * 0.36, base_y), outline, 3.0, true)
	draw_line(Vector2(cx + w * 0.09, shoulder_y), Vector2(cx + w * 0.30, shoulder_y + h * 0.10), outline, 3.0, true)
	draw_line(Vector2(cx + w * 0.30, shoulder_y + h * 0.10), Vector2(cx + w * 0.36, base_y), outline, 3.0, true)
	draw_arc(Vector2(cx, head_cy), head_r, 0, TAU, 32, outline, 2.6, true)
	# 眼睛（非剪影纯黑，留两个小点）
	if variant != 3:
		draw_circle(Vector2(cx - head_r * 0.34, head_cy + head_r * 0.08), 2.6, outline)
		draw_circle(Vector2(cx + head_r * 0.34, head_cy + head_r * 0.08), 2.6, outline)
