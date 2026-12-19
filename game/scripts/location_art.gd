class_name LocationArt
extends Control
## 每个地点一张程序化线稿背景（_draw）。不引入外部图片素材。

var location_id := "title"
var period := 0
var accent := Color("#c98b5e")
var dim := false

const INK := Color("#2b2420")
const PAPER := Color("#f3e8d5")
const PAPER_DARK := Color("#e3d1b5")
const RED := Color("#c8553d")
const GOLD := Color("#d9a441")
const TEAL := Color("#3d6b6b")
const GREEN := Color("#6f8f6a")
const NAVY := Color("#38405a")
const WARM_WHITE := Color("#fff6e3")
const PAPER_LIGHT := Color("#fffaf0")

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)

func set_location(id: String, p: int = 0, color: Color = Color("#c98b5e")) -> void:
	location_id = id
	period = p
	accent = color
	queue_redraw()

func _r(x: float, y: float, w: float, h: float, col: Color, filled: bool = true, width: float = 2.0) -> void:
	if filled:
		draw_rect(Rect2(x, y, w, h), col, true)
	else:
		draw_rect(Rect2(x, y, w, h), col, false, width)

func _l(x1: float, y1: float, x2: float, y2: float, col: Color = INK, width: float = 2.4) -> void:
	draw_line(Vector2(x1, y1), Vector2(x2, y2), col, width, true)

func _c(x: float, y: float, r: float, col: Color, filled: bool = true, width: float = 2.4) -> void:
	if filled:
		draw_circle(Vector2(x, y), r, col)
	else:
		draw_circle(Vector2(x, y), r, col, false, width, true)

func _poly(points: Array, col: Color) -> void:
	draw_colored_polygon(PackedVector2Array(points), col)

func _arc(cx: float, cy: float, r: float, a1: float, a2: float, col: Color, width: float = 2.4) -> void:
	draw_arc(Vector2(cx, cy), r, a1, a2, 24, col, width, true)

func _sky_gradient(w: float, h: float, top: Color, bottom: Color) -> void:
	var bands := 18
	for i in range(bands):
		var t := float(i) / float(maxi(1, bands - 1))
		draw_rect(Rect2(0, h * float(i) / float(bands), w, h / float(bands) + 1.0), top.lerp(bottom, t))

func _draw() -> void:
	var w := size.x
	var h := size.y
	if w <= 1.0 or h <= 1.0:
		return
	var is_night := period == 2
	var top_col := Color("#f4ead9")
	var bottom_col := Color("#e7d6bb")
	if is_night:
		top_col = Color("#343a52")
		bottom_col = Color("#8d6f68")
	elif period == 1:
		top_col = Color("#f6e6cd")
		bottom_col = Color("#ecd2b2")
	_sky_gradient(w, h, top_col, bottom_col)
	# 纸张颗粒（确定性短横线）
	var seedv := 17
	for i in range(46):
		seedv = (seedv * 1103515245 + 12345) & 0x7fffffff
		var gx := float(seedv % 1000) / 1000.0 * w
		seedv = (seedv * 1103515245 + 12345) & 0x7fffffff
		var gy := float(seedv % 1000) / 1000.0 * h
		_l(gx, gy, gx + 18.0, gy, Color(43, 36, 32, 0.055), 1.0)
	# 底部地面
	var floor_col := Color(43, 36, 32, 0.22) if is_night else Color(43, 36, 32, 0.9)
	_r(0, h * 0.78, w, h * 0.22, Color(0, 0, 0, 0.12), true)
	_l(0, h * 0.78, w, h * 0.78, floor_col, 2.6)
	match location_id:
		"home": _draw_home(w, h, is_night)
		"cafe": _draw_cafe(w, h, is_night)
		"market": _draw_market(w, h, is_night)
		"store": _draw_store(w, h, is_night)
		"park": _draw_park(w, h, is_night)
		"community": _draw_community(w, h, is_night)
		"convenience": _draw_convenience(w, h, is_night)
		"restaurant": _draw_restaurant(w, h, is_night)
		"bus_station": _draw_bus_station(w, h, is_night)
		"library": _draw_library(w, h, is_night)
		"cinema": _draw_cinema(w, h, is_night)
		"bar": _draw_bar(w, h, is_night)
		"hospital": _draw_hospital(w, h, is_night)
		_: _draw_title(w, h, is_night)
	if dim:
		_r(0, 0, w, h, Color(20, 16, 14, 0.45), true)

func _window(x: float, y: float, w: float, h: float, is_night: bool, panes_x: int = 2, panes_y: int = 2) -> void:
	var glass := Color("#2f3d58") if is_night else Color("#b9cfd2")
	_r(x, y, w, h, glass, true)
	_r(x, y, w, h, INK, false, 3.0)
	for i in range(1, panes_x):
		_l(x + w * float(i) / float(panes_x), y, x + w * float(i) / float(panes_x), y + h, INK, 2.0)
	for j in range(1, panes_y):
		_l(x, y + h * float(j) / float(panes_y), x + w, y + h * float(j) / float(panes_y), INK, 2.0)
	if is_night:
		_c(x + w * 0.72, y + h * 0.26, minf(w, h) * 0.11, Color("#f4d58a"))
		for i in range(4):
			_c(x + w * (0.2 + i * 0.16), y + h * 0.62, 1.8, Color(255, 240, 200, 0.8))

func _draw_home(w: float, h: float, night: bool) -> void:
	_window(w * 0.08, h * 0.14, w * 0.30, h * 0.34, night, 2, 2)
	# 窗帘
	_l(w * 0.08, h * 0.12, w * 0.40, h * 0.12, INK, 3.0)
	_l(w * 0.09, h * 0.13, w * 0.09, h * 0.50, INK, 2.2)
	_l(w * 0.12, h * 0.13, w * 0.10, h * 0.48, Color("#c8553d"), 2.2)
	# 床
	_r(w * 0.48, h * 0.55, w * 0.42, h * 0.22, WARM_WHITE, true)
	_r(w * 0.48, h * 0.55, w * 0.42, h * 0.22, INK, false, 3.0)
	_r(w * 0.48, h * 0.69, w * 0.42, h * 0.08, Color("#b75b47"), true)
	_r(w * 0.52, h * 0.58, w * 0.14, h * 0.08, Color("#e8dcc8"), true)
	_r(w * 0.52, h * 0.58, w * 0.14, h * 0.08, INK, false, 2.0)
	_l(w * 0.48, h * 0.55, w * 0.48, h * 0.77, INK, 3.0)
	_l(w * 0.90, h * 0.55, w * 0.90, h * 0.77, INK, 3.0)
	# 台灯
	_l(w * 0.43, h * 0.58, w * 0.43, h * 0.78, INK, 2.4)
	_poly([Vector2(w * 0.39, h * 0.58), Vector2(w * 0.47, h * 0.58), Vector2(w * 0.455, h * 0.50), Vector2(w * 0.405, h * 0.50)], GOLD)
	_c(w * 0.43, h * 0.49, 4.0, INK)
	# 墙面画框与小桌
	_r(w * 0.66, h * 0.16, w * 0.14, h * 0.18, PAPER_DARK, true)
	_r(w * 0.66, h * 0.16, w * 0.14, h * 0.18, INK, false, 2.6)
	_l(w * 0.68, h * 0.29, w * 0.76, h * 0.20, Color("#6f8f6a"), 2.2)
	_r(w * 0.56, h * 0.44, w * 0.12, h * 0.035, INK, true)
	_l(w * 0.58, h * 0.47, w * 0.58, h * 0.66, INK, 2.2)
	_l(w * 0.66, h * 0.47, w * 0.66, h * 0.66, INK, 2.2)
	_l(w * 0.10, h * 0.02, w * 0.10, h * 0.78, Color(43, 36, 32, 0.14), 2.0)
	_l(w * 0.45, h * 0.02, w * 0.45, h * 0.78, Color(43, 36, 32, 0.10), 2.0)

func _draw_cafe(w: float, h: float, night: bool) -> void:
	_window(w * 0.05, h * 0.13, w * 0.32, h * 0.42, night, 3, 2)
	# 遮阳篷
	for i in range(6):
		var x := w * 0.04 + i * w * 0.055
		_poly([Vector2(x, h * 0.10), Vector2(x + w * 0.055, h * 0.10), Vector2(x + w * 0.07, h * 0.18), Vector2(x + w * 0.015, h * 0.18)], Color("#c8553d") if i % 2 == 0 else Color("#f3e2c8"))
	_l(w * 0.03, h * 0.10, w * 0.39, h * 0.10, INK, 3.0)
	_l(w * 0.085, h * 0.18, w * 0.415, h * 0.18, INK, 2.6)
	# 吧台
	_r(w * 0.46, h * 0.66, w * 0.50, h * 0.12, Color("#8a5a3c"), true)
	_r(w * 0.46, h * 0.66, w * 0.50, h * 0.12, INK, false, 3.0)
	_r(w * 0.44, h * 0.63, w * 0.54, h * 0.035, PAPER_LIGHT, true)
	_r(w * 0.44, h * 0.63, w * 0.54, h * 0.035, INK, false, 3.0)
	# 咖啡机
	_r(w * 0.52, h * 0.48, w * 0.15, h * 0.16, Color("#4f4a47"), true)
	_r(w * 0.52, h * 0.48, w * 0.15, h * 0.16, INK, false, 3.0)
	_r(w * 0.545, h * 0.53, w * 0.10, h * 0.035, Color("#c7b8a5"), true)
	_c(w * 0.575, h * 0.615, 5.0, GOLD)
	_c(w * 0.625, h * 0.615, 4.0, RED)
	# 杯子架
	for row in range(2):
		_l(w * 0.76, h * 0.34 + row * h * 0.12, w * 0.94, h * 0.34 + row * h * 0.12, INK, 2.6)
		for i in range(4):
			var cx := w * 0.79 + i * w * 0.045
			var cy := h * 0.34 + row * h * 0.12
			_r(cx - 8, cy - 16, 16, 16, WARM_WHITE, true)
			_r(cx - 8, cy - 16, 16, 16, INK, false, 2.0)
			_arc(cx + 10, cy - 8, 5, -1.2, 1.2, INK, 2.0)
	# 黑板菜单
	_r(w * 0.43, h * 0.20, w * 0.16, h * 0.24, Color("#36433c"), true)
	_r(w * 0.43, h * 0.20, w * 0.16, h * 0.24, INK, false, 3.0)
	for i in range(4):
		_l(w * 0.455, h * 0.245 + i * h * 0.04, w * 0.565 - (i % 2) * w * 0.02, h * 0.245 + i * h * 0.04, Color("#f3e8d5"), 2.0)
	# 吊灯
	for i in range(3):
		var lx := w * 0.24 + i * w * 0.23
		_l(lx, 0, lx, h * 0.13, INK, 2.0)
		_poly([Vector2(lx - 26, h * 0.17), Vector2(lx + 26, h * 0.17), Vector2(lx + 16, h * 0.11), Vector2(lx - 16, h * 0.11)], GOLD)
		if night:
			_c(lx, h * 0.19, 18.0, Color(255, 220, 140, 0.22))
	# 蒸汽
	_arc(w * 0.59, h * 0.44, 10, 3.4, 5.4, Color(43, 36, 32, 0.45), 2.0)
	_arc(w * 0.61, h * 0.41, 9, 3.4, 5.4, Color(43, 36, 32, 0.35), 2.0)

func _draw_market(w: float, h: float, night: bool) -> void:
	# 棚顶
	for i in range(8):
		var x := i * w / 8.0
		_poly([Vector2(x, h * 0.10), Vector2(x + w / 8.0, h * 0.10), Vector2(x + w / 8.0 - 8, h * 0.20), Vector2(x - 8 + w / 8.0, h * 0.18)], Color("#6f8f6a") if i % 2 == 0 else Color("#f0e4d0"))
	_l(0, h * 0.18, w, h * 0.18, INK, 3.0)
	# 摊台
	for i in range(3):
		var x := w * 0.05 + i * w * 0.32
		_r(x, h * 0.56, w * 0.27, h * 0.22, Color("#a87952"), true)
		_r(x, h * 0.56, w * 0.27, h * 0.22, INK, false, 3.0)
		_r(x - 6, h * 0.53, w * 0.27 + 12, h * 0.04, PAPER_LIGHT, true)
		_r(x - 6, h * 0.53, w * 0.27 + 12, h * 0.04, INK, false, 2.6)
		# 货箱
		_r(x + w * 0.03, h * 0.44, w * 0.09, h * 0.09, Color("#c7a577"), true)
		_r(x + w * 0.03, h * 0.44, w * 0.09, h * 0.09, INK, false, 2.0)
		for j in range(3):
			_c(x + w * 0.055 + j * w * 0.022, h * 0.44, 7.0, [RED, GOLD, GREEN][(i + j) % 3])
		_r(x + w * 0.15, h * 0.45, w * 0.08, h * 0.08, Color("#c7a577"), true)
		_r(x + w * 0.15, h * 0.45, w * 0.08, h * 0.08, INK, false, 2.0)
		_c(x + w * 0.19, h * 0.45, 9.0, Color("#e8a25c"))
		_c(x + w * 0.19, h * 0.45, 9.0, INK, false, 2.0)
		# 立柱
		_l(x + 6, h * 0.18, x + 6, h * 0.56, INK, 2.4)
		_l(x + w * 0.27 - 6, h * 0.18, x + w * 0.27 - 6, h * 0.56, INK, 2.4)
	# 吊灯
	for i in range(5):
		var lx := w * (0.12 + i * 0.19)
		_l(lx, 0, lx, h * 0.11, INK, 1.8)
		_c(lx, h * 0.13, 9.0, GOLD if not night else Color("#ffe39a"))
		if night:
			_c(lx, h * 0.13, 24.0, Color(255, 220, 140, 0.18))
	# 鱼摊水波
	_arc(w * 0.77, h * 0.52, 34, 3.2, 5.8, Color(93, 143, 156), 2.4)
	_arc(w * 0.77, h * 0.53, 20, 3.2, 5.8, Color(93, 143, 156), 2.0)

func _draw_store(w: float, h: float, night: bool) -> void:
	# 杂货商店：条纹雨棚 + 货架 + 柜台
	_r(w * 0.08, h * 0.16, w * 0.84, h * 0.62, Color("#f1e2c7"), true)
	_r(w * 0.08, h * 0.16, w * 0.84, h * 0.62, INK, false, 3.0)
	for i in range(7):
		_r(w * 0.08 + i * w * 0.12, h * 0.11, w * 0.12, h * 0.07, Color("#c9a24a") if i % 2 == 0 else Color("#f3e2c8"), true)
	_r(w * 0.08, h * 0.11, w * 0.84, h * 0.07, INK, false, 2.6)
	# 橱窗与货架
	for row in range(3):
		var sy := h * 0.26 + row * h * 0.13
		_l(w * 0.14, sy + h * 0.09, w * 0.56, sy + h * 0.09, INK, 2.4)
		for i in range(8):
			var col: Color = [Color("#c8553d"), Color("#d9a441"), Color("#6f8f6a"), Color("#7d8fc4"), Color("#e08b4f"), Color("#b94b45")][(row + i) % 6]
			_r(w * 0.16 + i * w * 0.05, sy + h * 0.03, w * 0.034, h * 0.06, col, true)
	# 柜台与收银机
	_r(w * 0.62, h * 0.40, w * 0.24, h * 0.34, Color("#8a6a4c"), true)
	_r(w * 0.62, h * 0.40, w * 0.24, h * 0.34, INK, false, 2.8)
	_r(w * 0.67, h * 0.34, w * 0.14, h * 0.10, Color("#4b4744"), true)
	_r(w * 0.70, h * 0.37, w * 0.08, h * 0.035, Color("#f4d58a"), true)
	# 门与门铃
	_r(w * 0.64, h * 0.52, w * 0.18, h * 0.22, Color("#d7c4a6"), true)
	_r(w * 0.64, h * 0.52, w * 0.18, h * 0.22, INK, false, 2.4)
	_c(w * 0.79, h * 0.64, 5.0, INK)
	# 吊灯
	for i in range(3):
		_r(w * 0.22 + i * w * 0.22, h * 0.20, w * 0.12, 5, Color("#fff2c6"), true)
	if night:
		_c(w * 0.78, h * 0.50, 12.0, Color(255, 220, 140, 0.18))

func _draw_park(w: float, h: float, night: bool) -> void:
	# 远处的树/山丘
	_c(w * 0.12, h * 0.40, w * 0.16, Color("#6f8f6a"), true)
	_c(w * 0.25, h * 0.34, w * 0.13, Color("#7fa37a"), true)
	_c(w * 0.86, h * 0.42, w * 0.17, Color("#6f8f6a"), true)
	_c(w * 0.72, h * 0.36, w * 0.11, Color("#7fa37a"), true)
	# 树干
	for x in [0.12, 0.25, 0.74, 0.88]:
		_r(w * x - 7, h * 0.40, 14, h * 0.38, Color("#6d4f38"), true)
		_l(w * x, h * 0.48, w * x - 26, h * 0.38, INK, 2.2)
		_l(w * x, h * 0.52, w * x + 24, h * 0.40, INK, 2.2)
	# 圆冠轮廓
	_c(w * 0.25, h * 0.33, w * 0.14, Color("#6f8f6a"), false, 3.0)
	_c(w * 0.86, h * 0.40, w * 0.18, Color("#6f8f6a"), false, 3.0)
	# 小路
	_l(0, h * 0.88, w * 0.42, h * 0.78, Color(43, 36, 32, 0.35), 4.0)
	_l(w, h * 0.90, w * 0.58, h * 0.78, Color(43, 36, 32, 0.35), 4.0)
	# 长椅
	var bx := w * 0.43
	var by := h * 0.70
	_r(bx, by, w * 0.22, h * 0.045, Color("#8a5a3c"), true)
	_r(bx, by, w * 0.22, h * 0.045, INK, false, 2.6)
	for i in range(3):
		_l(bx + 8, by - 20 - i * 13, bx + w * 0.22 - 8, by - 20 - i * 13, Color("#8a5a3c"), 7.0)
		_l(bx + 8, by - 20 - i * 13, bx + w * 0.22 - 8, by - 20 - i * 13, INK, 1.6)
	_l(bx + 14, by + 28, bx + 14, h * 0.79, INK, 3.0)
	_l(bx + w * 0.22 - 14, by + 28, bx + w * 0.22 - 14, h * 0.79, INK, 3.0)
	# 路灯
	_l(w * 0.66, h * 0.78, w * 0.66, h * 0.33, INK, 3.2)
	_arc(w * 0.66, h * 0.33, 14, 3.14, 5.8, INK, 2.6)
	_c(w * 0.685, h * 0.37, 9.0, GOLD)
	# 鸟
	for i in range(3):
		var bx2 := w * (0.55 + i * 0.05)
		var by2 := h * (0.18 + i * 0.035)
		_l(bx2, by2, bx2 + 8, by2 - 6, INK, 1.8)
		_l(bx2 + 8, by2 - 6, bx2 + 16, by2, INK, 1.8)

func _draw_community(w: float, h: float, night: bool) -> void:
	# 建筑立面
	_r(w * 0.07, h * 0.10, w * 0.86, h * 0.68, Color("#e7d3b4"), true)
	_r(w * 0.07, h * 0.10, w * 0.86, h * 0.68, INK, false, 3.0)
	for i in range(3):
		for j in range(2):
			_window(w * 0.14 + i * w * 0.27, h * 0.18 + j * h * 0.20, w * 0.14, h * 0.12, night and (i + j) % 2 == 0, 2, 1)
	# 门
	_r(w * 0.42, h * 0.57, w * 0.16, h * 0.21, Color("#5d7c8c"), true)
	_r(w * 0.42, h * 0.57, w * 0.16, h * 0.21, INK, false, 3.0)
	_c(w * 0.55, h * 0.68, 4.0, GOLD)
	# 横幅
	_r(w * 0.28, h * 0.33, w * 0.44, h * 0.08, Color("#3d6b6b"), true)
	_r(w * 0.28, h * 0.33, w * 0.44, h * 0.08, INK, false, 2.6)
	for i in range(5):
		_c(w * 0.32 + i * w * 0.08, h * 0.37, 6.0, Color("#fff6e3"))
	# 公告栏
	_r(w * 0.10, h * 0.46, w * 0.20, h * 0.18, Color("#d9c39c"), true)
	_r(w * 0.10, h * 0.46, w * 0.20, h * 0.18, INK, false, 2.6)
	for i in range(4):
		_r(w * 0.125 + (i % 2) * w * 0.075, h * 0.49 + (i / 2) * h * 0.06, w * 0.05, h * 0.045, PAPER_LIGHT, true)
	# 台阶
	_r(w * 0.36, h * 0.78, w * 0.28, h * 0.025, PAPER_DARK, true)
	_r(w * 0.36, h * 0.78, w * 0.28, h * 0.025, INK, false, 2.0)

func _draw_convenience(w: float, h: float, night: bool) -> void:
	# 店面
	_r(w * 0.06, h * 0.14, w * 0.88, h * 0.64, Color("#f1e2c7"), true)
	_r(w * 0.06, h * 0.14, w * 0.88, h * 0.64, INK, false, 3.0)
	# 招牌条纹
	for i in range(6):
		_r(w * 0.06 + i * w * 0.147, h * 0.10, w * 0.073, h * 0.07, Color("#e08b4f") if i % 2 == 0 else Color("#f3e2c8"), true)
	_r(w * 0.06, h * 0.10, w * 0.88, h * 0.07, INK, false, 2.6)
	# 冰柜与货架
	_r(w * 0.12, h * 0.26, w * 0.24, h * 0.46, Color("#a9d1d6"), true)
	_r(w * 0.12, h * 0.26, w * 0.24, h * 0.46, INK, false, 3.0)
	_l(w * 0.24, h * 0.26, w * 0.24, h * 0.72, INK, 2.0)
	for i in range(4):
		_r(w * 0.145, h * 0.30 + i * h * 0.09, w * 0.07, h * 0.035, Color("#c8553d"), true)
		_r(w * 0.275, h * 0.30 + i * h * 0.09, w * 0.06, h * 0.035, Color("#3d6b6b"), true)
	for row in range(3):
		var sy := h * 0.29 + row * h * 0.14
		_l(w * 0.43, sy + h * 0.10, w * 0.90, sy + h * 0.10, INK, 2.6)
		for i in range(7):
			var col: Color = [Color("#c8553d"), Color("#d9a441"), Color("#6f8f6a"), Color("#7d8fc4"), Color("#e08b4f")][(row + i) % 5]
			_r(w * 0.45 + i * w * 0.06, sy + h * 0.03, w * 0.038, h * 0.07, col, true)
	# 收银台
	_r(w * 0.46, h * 0.62, w * 0.14, h * 0.14, Color("#7c6a5a"), true)
	_r(w * 0.46, h * 0.62, w * 0.14, h * 0.14, INK, false, 2.6)
	_r(w * 0.49, h * 0.56, w * 0.08, h * 0.06, Color("#4b4744"), true)
	# 顶灯
	for i in range(3):
		_r(w * 0.20 + i * w * 0.24, h * 0.19, w * 0.14, 6, Color("#fff2c6"), true)
	# 关东煮锅
	_r(w * 0.46, h * 0.72, w * 0.16, h * 0.06, Color("#bbb0a1"), true)
	_r(w * 0.46, h * 0.72, w * 0.16, h * 0.06, INK, false, 2.0)
	_arc(w * 0.54, h * 0.70, 10, 3.4, 5.4, Color(43, 36, 32, 0.4), 2.0)

func _draw_restaurant(w: float, h: float, night: bool) -> void:
	# 后厨传菜口
	_r(w * 0.36, h * 0.16, w * 0.28, h * 0.20, Color("#3c3936"), true)
	_r(w * 0.36, h * 0.16, w * 0.28, h * 0.20, INK, false, 3.0)
	_r(w * 0.34, h * 0.35, w * 0.32, h * 0.025, PAPER_LIGHT, true)
	# 菜单黑板
	_r(w * 0.72, h * 0.12, w * 0.20, h * 0.28, Color("#36433c"), true)
	_r(w * 0.72, h * 0.12, w * 0.20, h * 0.28, INK, false, 3.0)
	for i in range(4):
		_l(w * 0.75, h * 0.18 + i * h * 0.045, w * 0.90, h * 0.18 + i * h * 0.045, Color("#f3e8d5"), 2.0)
	# 吊灯
	for i in range(3):
		var lx := w * 0.18 + i * w * 0.22
		_l(lx, 0, lx, h * 0.18, INK, 2.0)
		_poly([Vector2(lx - 24, h * 0.23), Vector2(lx + 24, h * 0.23), Vector2(lx + 14, h * 0.17), Vector2(lx - 14, h * 0.17)], GOLD)
		if night:
			_c(lx, h * 0.26, 20.0, Color(255, 220, 140, 0.18))
	# 桌子
	for i in range(2):
		var tx := w * (0.24 + i * 0.42)
		var ty := h * 0.64
		_c(tx, ty, 56.0, Color("#b07a52"), true)
		_c(tx, ty, 56.0, INK, false, 3.0)
		_c(tx, ty, 46.0, Color("#d8b58c"), true)
		_l(tx, ty, tx, h * 0.78, INK, 4.0)
		_l(tx - 30, h * 0.78, tx + 30, h * 0.78, INK, 3.0)
		# 椅子
		for side in [-1, 1]:
			var cx: float = tx + side * 76
			_r(cx - 12, ty - 34, 24, 30, Color("#8a5a3c"), true)
			_r(cx - 12, ty - 34, 24, 30, INK, false, 2.0)
			_l(cx - 12, ty - 4, cx - 12, h * 0.77, INK, 2.4)
			_l(cx + 12, ty - 4, cx + 12, h * 0.77, INK, 2.4)
	# 蒸汽
	for i in range(3):
		_arc(w * 0.22 + i * 14, h * 0.55, 8, 3.4, 5.4, Color(43, 36, 32, 0.35), 1.8)

func _draw_bus_station(w: float, h: float, night: bool) -> void:
	# 候车棚
	_poly([Vector2(w * 0.06, h * 0.20), Vector2(w * 0.60, h * 0.20), Vector2(w * 0.57, h * 0.14), Vector2(w * 0.10, h * 0.14)], NAVY)
	_l(w * 0.06, h * 0.20, w * 0.60, h * 0.20, INK, 3.0)
	_l(w * 0.11, h * 0.20, w * 0.11, h * 0.78, INK, 3.0)
	_l(w * 0.55, h * 0.20, w * 0.55, h * 0.78, INK, 3.0)
	# 站牌
	_l(w * 0.78, h * 0.24, w * 0.78, h * 0.78, INK, 4.0)
	_c(w * 0.78, h * 0.23, 30.0, Color("#f3e2c8"), true)
	_c(w * 0.78, h * 0.23, 30.0, INK, false, 3.0)
	_l(w * 0.78, h * 0.23, w * 0.78, h * 0.15, INK, 2.4)
	_l(w * 0.78, h * 0.23, w * 0.85, h * 0.26, INK, 2.4)
	# 公交车
	var bx := w * 0.18
	var by := h * 0.42
	_r(bx, by, w * 0.50, h * 0.28, Color("#d9a441"), true)
	_r(bx, by, w * 0.50, h * 0.28, INK, false, 3.2)
	_r(bx + 10, by + 14, w * 0.36, h * 0.12, Color("#2f3d58") if night else Color("#a9c5cc"), true)
	_r(bx + 10, by + 14, w * 0.36, h * 0.12, INK, false, 2.2)
	for i in range(1, 4):
		_l(bx + 10 + i * w * 0.09, by + 14, bx + 10 + i * w * 0.09, by + 14 + h * 0.12, INK, 2.0)
	_c(bx + w * 0.09, by + h * 0.28, 20.0, Color("#3d3936"), true)
	_c(bx + w * 0.09, by + h * 0.28, 20.0, INK, false, 3.0)
	_c(bx + w * 0.09, by + h * 0.28, 7.0, PAPER_DARK)
	_c(bx + w * 0.40, by + h * 0.28, 20.0, Color("#3d3936"), true)
	_c(bx + w * 0.40, by + h * 0.28, 20.0, INK, false, 3.0)
	_c(bx + w * 0.40, by + h * 0.28, 7.0, PAPER_DARK)
	_c(bx + w * 0.47, by + h * 0.17, 5.0, WARM_WHITE)
	# 候车椅
	_r(w * 0.14, h * 0.68, w * 0.26, 8, Color("#8a5a3c"), true)
	_r(w * 0.14, h * 0.68, w * 0.26, 8, INK, false, 2.0)
	_l(w * 0.17, h * 0.69, w * 0.17, h * 0.78, INK, 2.4)
	_l(w * 0.37, h * 0.69, w * 0.37, h * 0.78, INK, 2.4)

func _draw_library(w: float, h: float, night: bool) -> void:
	# 高窗
	_window(w * 0.38, h * 0.08, w * 0.24, h * 0.36, night, 2, 2)
	# 书架
	for side in [0.04, 0.68]:
		var sx: float = w * side
		_r(sx, h * 0.12, w * 0.28, h * 0.66, Color("#8a5a3c"), true)
		_r(sx, h * 0.12, w * 0.28, h * 0.66, INK, false, 3.0)
		for row in range(4):
			var sy := h * 0.12 + row * h * 0.165
			_l(sx, sy + h * 0.13, sx + w * 0.28, sy + h * 0.13, INK, 2.4)
			var bx: float = sx + 10
			while bx < sx + w * 0.28 - 10:
				var bw: int = 8 + ((int(bx) * 7 + row * 3) % 7)
				var bh: float = h * 0.10 + ((int(bx) * 5) % 12)
				var col: Color = [RED, GOLD, TEAL, GREEN, NAVY][(int(bx) + row) % 5]
				_r(bx, sy + h * 0.13 - bh, bw, bh, col, true)
				bx += bw + 3
	# 阅读桌
	_r(w * 0.34, h * 0.66, w * 0.34, h * 0.04, PAPER_LIGHT, true)
	_r(w * 0.34, h * 0.66, w * 0.34, h * 0.04, INK, false, 3.0)
	_l(w * 0.38, h * 0.70, w * 0.38, h * 0.78, INK, 3.0)
	_l(w * 0.64, h * 0.70, w * 0.64, h * 0.78, INK, 3.0)
	# 台灯
	_l(w * 0.55, h * 0.66, w * 0.55, h * 0.56, INK, 2.4)
	_poly([Vector2(w * 0.51, h * 0.56), Vector2(w * 0.59, h * 0.56), Vector2(w * 0.575, h * 0.49), Vector2(w * 0.525, h * 0.49)], GOLD)
	_c(w * 0.55, h * 0.48, 4.0, INK)
	# 摊开的书
	_poly([Vector2(w * 0.42, h * 0.64), Vector2(w * 0.50, h * 0.61), Vector2(w * 0.50, h * 0.65), Vector2(w * 0.42, h * 0.67)], WARM_WHITE)
	_poly([Vector2(w * 0.50, h * 0.61), Vector2(w * 0.58, h * 0.64), Vector2(w * 0.58, h * 0.67), Vector2(w * 0.50, h * 0.65)], WARM_WHITE)
	# 梯子
	_l(w * 0.30, h * 0.22, w * 0.25, h * 0.78, INK, 2.6)
	_l(w * 0.36, h * 0.22, w * 0.31, h * 0.78, INK, 2.6)
	for i in range(5):
		_l(w * 0.292 - i * 0.010 * w, h * 0.32 + i * h * 0.09, w * 0.352 - i * 0.010 * w, h * 0.32 + i * h * 0.09, INK, 2.0)

func _draw_cinema(w: float, h: float, night: bool) -> void:
	# 银幕
	_r(w * 0.16, h * 0.10, w * 0.68, h * 0.34, Color("#f1e7d4"), true)
	_r(w * 0.16, h * 0.10, w * 0.68, h * 0.34, INK, false, 3.2)
	# 红幕布
	for side in [0.13, 0.84]:
		for i in range(4):
			var x: float = w * float(side) + float(i if side < 0.5 else -i) * 12.0
			_poly([Vector2(x, h * 0.10), Vector2(x + 16, h * 0.10), Vector2(x + (18 if side < 0.5 else -18), h * 0.46), Vector2(x + (4 if side < 0.5 else -4), h * 0.46)], Color("#8f3f38"))
	# 银幕光束
	_poly([Vector2(w * 0.50, h * 0.46), Vector2(w * 0.24, h * 0.78), Vector2(w * 0.76, h * 0.78)], Color(255, 245, 210, 0.18))
	# 屋顶招牌
	_r(w * 0.30, h * 0.02, w * 0.40, h * 0.07, RED, true)
	_r(w * 0.30, h * 0.02, w * 0.40, h * 0.07, INK, false, 2.6)
	for i in range(7):
		_c(w * 0.34 + i * w * 0.053, h * 0.055, 4.0, Color("#ffe7a8"))
	# 观众席剪影
	for row in range(3):
		var y := h * 0.66 + row * h * 0.05
		for i in range(6):
			var x := w * 0.12 + i * w * 0.14 + (row % 2) * 18
			_c(x, y, 18.0, Color("#2b2420"))
			_r(x - 22, y + 12, 44, 30, Color("#2b2420"), true)
	# 售票亭
	_r(w * 0.04, h * 0.52, w * 0.14, h * 0.26, Color("#d9a441"), true)
	_r(w * 0.04, h * 0.52, w * 0.14, h * 0.26, INK, false, 2.8)
	_r(w * 0.07, h * 0.57, w * 0.08, h * 0.07, Color("#2f3d58"), true)
	_r(w * 0.07, h * 0.57, w * 0.08, h * 0.07, INK, false, 2.0)

func _draw_bar(w: float, h: float, night: bool) -> void:
	# 舞台背景
	_r(w * 0.08, h * 0.10, w * 0.48, h * 0.44, Color("#3b2c3a"), true)
	_r(w * 0.08, h * 0.10, w * 0.48, h * 0.44, INK, false, 3.0)
	# 霓虹灯牌
	_r(w * 0.16, h * 0.16, w * 0.30, h * 0.10, Color(200, 85, 61, 0.25), true)
	_r(w * 0.16, h * 0.16, w * 0.30, h * 0.10, RED, false, 3.0)
	_l(w * 0.19, h * 0.21, w * 0.43, h * 0.21, Color("#ffb09b"), 2.2)
	# 舞台灯
	for i in range(2):
		var lx := w * (0.18 + i * 0.28)
		_c(lx, h * 0.11, 10.0, GOLD)
		_poly([Vector2(lx, h * 0.12), Vector2(lx - 60, h * 0.55), Vector2(lx + 60, h * 0.55)], Color(255, 225, 150, 0.12))
	# 麦克风
	_l(w * 0.32, h * 0.40, w * 0.32, h * 0.56, INK, 3.0)
	_c(w * 0.32, h * 0.37, 10.0, Color("#2b2420"))
	_l(w * 0.32, h * 0.56, w * 0.29, h * 0.58, INK, 2.4)
	_l(w * 0.32, h * 0.56, w * 0.35, h * 0.58, INK, 2.4)
	_l(w * 0.32, h * 0.56, w * 0.32, h * 0.60, INK, 3.0)
	# 歌手剪影
	_c(w * 0.40, h * 0.30, 20.0, Color("#1f1a1c"))
	_poly([Vector2(w * 0.35, h * 0.36), Vector2(w * 0.45, h * 0.36), Vector2(w * 0.48, h * 0.58), Vector2(w * 0.32, h * 0.58)], Color("#2b2420"))
	# 酒架
	_r(w * 0.60, h * 0.12, w * 0.34, h * 0.30, Color("#573a2d"), true)
	_r(w * 0.60, h * 0.12, w * 0.34, h * 0.30, INK, false, 3.0)
	for row in range(2):
		_l(w * 0.61, h * 0.24 + row * h * 0.13, w * 0.93, h * 0.24 + row * h * 0.13, INK, 2.2)
		for i in range(7):
			var bx := w * 0.63 + i * w * 0.042
			var by := h * 0.24 + row * h * 0.13
			var col: Color = [GOLD, GREEN, RED, TEAL, Color("#b06a9a")][(i + row) % 5]
			_r(bx, by - 32, 10, 32, col, true)
			_r(bx + 3, by - 40, 4, 8, col, true)
	# 吧台
	_r(w * 0.38, h * 0.66, w * 0.58, h * 0.12, Color("#5d3e2d"), true)
	_r(w * 0.38, h * 0.66, w * 0.58, h * 0.12, INK, false, 3.2)
	_r(w * 0.36, h * 0.63, w * 0.62, h * 0.035, Color("#c7a577"), true)
	_r(w * 0.36, h * 0.63, w * 0.62, h * 0.035, INK, false, 2.6)
	# 吧台凳
	for i in range(3):
		var sx := w * 0.46 + i * w * 0.19
		_c(sx, h * 0.72, 15.0, RED, true)
		_c(sx, h * 0.72, 15.0, INK, false, 2.4)
		_l(sx, h * 0.73, sx, h * 0.78, INK, 2.8)
	# 酒杯
	for i in range(3):
		var gx := w * 0.50 + i * w * 0.14
		_poly([Vector2(gx - 8, h * 0.60), Vector2(gx + 8, h * 0.60), Vector2(gx + 5, h * 0.63), Vector2(gx - 5, h * 0.63)], Color("#f6e7c8"))
		_l(gx, h * 0.63, gx, h * 0.655, INK, 2.0)
		_l(gx - 6, h * 0.655, gx + 6, h * 0.655, INK, 2.0)

func _draw_hospital(w: float, h: float, night: bool) -> void:
	# 立面
	_r(w * 0.10, h * 0.08, w * 0.80, h * 0.70, Color("#e8ded2"), true)
	_r(w * 0.10, h * 0.08, w * 0.80, h * 0.70, INK, false, 3.0)
	# 十字标志
	_r(w * 0.44, h * 0.11, w * 0.12, h * 0.07, Color("#fffaf0"), true)
	_r(w * 0.44, h * 0.11, w * 0.12, h * 0.07, INK, false, 2.4)
	_r(w * 0.48, h * 0.10, w * 0.04, h * 0.09, TEAL, true)
	_r(w * 0.46, h * 0.13, w * 0.08, h * 0.03, TEAL, true)
	# 窗
	for i in range(3):
		for j in range(2):
			_window(w * 0.16 + i * w * 0.26, h * 0.23 + j * h * 0.18, w * 0.14, h * 0.11, night and j == 0, 2, 1)
	# 玻璃门
	_r(w * 0.42, h * 0.53, w * 0.16, h * 0.25, Color("#a9d1d6"), true)
	_r(w * 0.42, h * 0.53, w * 0.16, h * 0.25, INK, false, 3.0)
	_l(w * 0.50, h * 0.53, w * 0.50, h * 0.78, INK, 2.2)
	# 接待台
	_r(w * 0.64, h * 0.64, w * 0.20, h * 0.14, Color("#7d9ba0"), true)
	_r(w * 0.64, h * 0.64, w * 0.20, h * 0.14, INK, false, 2.8)
	_r(w * 0.67, h * 0.59, w * 0.09, h * 0.05, Color("#e6eef0"), true)
	# 候诊椅
	for i in range(3):
		var cx := w * 0.16 + i * w * 0.08
		_r(cx, h * 0.69, w * 0.055, 8, Color("#6f9fa6"), true)
		_l(cx + 4, h * 0.70, cx + 4, h * 0.78, INK, 2.2)
		_l(cx + w * 0.055 - 4, h * 0.70, cx + w * 0.055 - 4, h * 0.78, INK, 2.2)
	# 顶灯
	for i in range(3):
		_r(w * 0.23 + i * w * 0.23, h * 0.04, w * 0.11, 5, Color("#fff2c6"), true)

func _draw_title(w: float, h: float, night: bool) -> void:
	# 标题画面：破晓城市 + 咖啡杯
	_c(w * 0.78, h * 0.22, h * 0.15, Color(217, 164, 65, 0.55))
	_c(w * 0.78, h * 0.22, h * 0.09, Color("#e5b85c"))
	# 城市天际线
	var base := h * 0.78
	var buildings := [
		[0.02, 0.42, 0.34], [0.09, 0.32, 0.52], [0.17, 0.40, 0.26], [0.24, 0.30, 0.44],
		[0.34, 0.36, 0.58], [0.43, 0.28, 0.38], [0.50, 0.40, 0.48], [0.60, 0.34, 0.30],
		[0.66, 0.44, 0.56], [0.76, 0.30, 0.40], [0.83, 0.38, 0.30], [0.89, 0.46, 0.50],
	]
	for i in range(buildings.size()):
		var b = buildings[i]
		var bx: float = w * float(b[0])
		var bw: float = w * float(b[1])
		var bh: float = h * float(b[2])
		var col := Color("#3a3533") if i % 2 == 0 else Color("#4b423d")
		_r(bx, base - bh, bw, bh, col, true)
		# 窗户
		var cols := maxi(1, int(bw / 22.0))
		var rows := maxi(1, int(bh / 28.0))
		for r in range(rows):
			for c in range(cols):
				if (r * 7 + c * 3 + i) % 4 == 0:
					_r(bx + 8 + c * 20, base - bh + 12 + r * 24, 8, 11, Color("#f4d58a"), true)
	# 地平线
	_l(0, base, w, base, INK, 3.0)
	# 街灯
	_l(w * 0.10, base, w * 0.10, h * 0.36, INK, 3.4)
	_arc(w * 0.10, h * 0.36, 16, 3.14, 5.8, INK, 2.8)
	_c(w * 0.128, h * 0.405, 11.0, GOLD)
	_c(w * 0.128, h * 0.405, 30.0, Color(255, 220, 140, 0.14))
	# 雨线/速度线
	for i in range(12):
		var x := w * (0.04 + i * 0.08)
		_l(x, h * 0.10 + (i % 3) * 20, x - 16, h * 0.22 + (i % 3) * 20, Color(43, 36, 32, 0.15), 1.6)
	# 咖啡杯
	var cx := w * 0.78
	var cy := h * 0.58
	_r(cx - 40, cy, 80, 52, Color("#fff8ea"), true)
	_r(cx - 40, cy, 80, 52, INK, false, 3.4)
	_arc(cx + 44, cy + 24, 20, -1.3, 1.3, INK, 3.2)
	_c(cx, cy, 40.0, Color("#6b4a35"), true)
	_c(cx, cy, 40.0, INK, false, 3.4)
	for i in range(3):
		_arc(cx - 16 + i * 16, cy - 26, 12, 3.4, 5.6, Color(43, 36, 32, 0.38), 2.0)
	# 前景桌面
	_r(0, h * 0.86, w, h * 0.14, Color(43, 36, 32, 0.14), true)
