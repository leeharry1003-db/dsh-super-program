class_name LocationArt
extends Control
## 每个地点一张程序化线稿背景（_draw）。不引入外部图片素材。

var location_id := "title"
var period := 0
var accent := Color("#c98b5e")
var dim := false
var framing := 0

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
	var bands := 256
	for i in range(bands):
		var t := float(i) / float(maxi(1, bands - 1))
		draw_rect(Rect2(0, h * float(i) / float(bands), w, h / float(bands) + 1.0), top.lerp(bottom, t))

func _draw() -> void:
	var w := size.x
	var h := size.y
	if w <= 1.0 or h <= 1.0:
		return
	var is_night := period == 2
	if framing != 0:
		var zoom := 1.13 if framing == 1 else 1.24
		draw_set_transform(Vector2(-85 if framing == 1 else -20, -44), 0, Vector2.ONE * zoom)
	if location_id in ["title", "home", "cafe", "park", "store"]:
		_city(is_night)
		match location_id:
			"home": _room(is_night)
			"cafe": _counter(is_night)
			"park": _garden(is_night)
			"store": _shelves()
		_grain()
		return
	# Outdoor venues inherit the skyline. Interior walls share the evening palette.
	if location_id in ["market","bus_station","community","hospital","convenience","library","restaurant"]:
		_city(is_night)
		_r(0,0,w,420,Color("#ffe5b963") if not is_night else Color("#28263753"))
		_r(0,417,w,h-417,Color("#c79266") if not is_night else Color("#523a39"))
	else:
		_sky_gradient(w,h,Color("#302434"),Color("#875344"))
	if location_id == "restaurant":
		_r(355,0,745,760,Color("#955938") if not is_night else Color("#684034"))
		for x in [12,160,341]:
			_r(x,0,14,428,Color("#462f28"))
		_r(0,193,355,11,Color("#462f28"))
	match location_id:
		"market": _draw_market(w, h, is_night)
		"community": _draw_community(w, h, is_night)
		"convenience": _draw_convenience(w, h, is_night)
		"restaurant": _draw_restaurant(w, h, is_night)
		"bus_station": _draw_bus_station(w, h, is_night)
		"library": _draw_library(w, h, is_night)
		"cinema": _draw_cinema(w, h, is_night)
		"bar": _draw_bar(w, h, is_night)
		"hospital": _draw_hospital(w, h, is_night)
	if location_id in ["restaurant","bar"]:
		_lamp(582,106)
		_r(0,464,w,296,Color("#44282a"))
		_r(0,464,w,5,Color("#aa6540"))
		_cup(598,464,1.1)
	if location_id in ["community","hospital","bus_station"]:
		for x in [-40,1050]:
			_street_tree(x,is_night)
	if location_id == "library":
		_lamp(552,131)
		_r(0,460,w,300,Color("#5c382c"))
		for i in 3:
			_r(344+i*16,440-i*21,154-i*15,20,Color("#ae6b47"))
			_r(347+i*16,444-i*21,151-i*15,12,Color("#fff0c6"))
	# Late light falls across the hand-drawn interiors.
	_r(0, 0, w, h, Color("#81422221") if not is_night else Color("#28223755"))
	if not is_night:
		_shape([0,0,190,0,960,590,600,590], Color("#fff1c72b"))
		_shape([215,0,278,0,1070,590,995,590], Color("#fff1c724"))
	_grain()
	if dim:
		_r(0, 0, w, h, Color(0.08, 0.06, 0.05, 0.45), true)

func _street_tree(x: int, night: bool) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = abs(x)
	var bark := Color("#4b3533")
	_r(x+24,100,34,360,bark)
	for i in 17:
		var pos := Vector2(x + rng.randf_range(-170,208),rng.randf_range(-20,225))
		draw_line(Vector2(x+36,322),pos,bark,6,true)
		var leaves := Color("#383244") if night else Color("#586044")
		draw_circle(pos,rng.randf_range(52,86),leaves.lightened(rng.randf_range(0,0.13)),true,-1,true)

func _window(x: float, y: float, w: float, h: float, is_night: bool, panes_x: int = 2, panes_y: int = 2) -> void:
	var glass := Color("#2f3d58") if is_night else Color("#b9cfd2")
	if location_id != "library":
		_r(x, y, w, h, glass, true)
		_shape([x,y,x+w*0.26,y,x+w*0.87,y+h,x+w*0.65,y+h],Color("#fff9d82a"))
		_r(x,y,w,8,Color("#37242544"))
	_r(x, y, w, h, INK, false, 3.0)
	for i in range(1, panes_x):
		_l(x + w * float(i) / float(panes_x), y, x + w * float(i) / float(panes_x), y + h, INK, 2.0)
	for j in range(1, panes_y):
		_l(x, y + h * float(j) / float(panes_y), x + w, y + h * float(j) / float(panes_y), INK, 2.0)
	if is_night:
		_c(x + w * 0.72, y + h * 0.26, minf(w, h) * 0.11, Color("#f4d58a"))
		for i in range(4):
			_c(x + w * (0.2 + i * 0.16), y + h * 0.62, 1.8, Color(1.0, 0.94, 0.78, 0.8))

func _draw_market(w: float, h: float, night: bool) -> void:
	# 连续布篷，深浅相间的棚布投影。
	for i in 16:
		var x := i*76.0-24
		var col := Color("#757d51") if i%2 == 0 else Color("#f5dcb2")
		_shape([x+35,0,x+111,0,x+76,119,x,119],col)
		_c(x+38,113,38,col)
	_r(0,155,w,6,Color("#73513a"))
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
		for fruit in 12:
			_c(x+38+fruit*15,314+abs(fruit-5)*3,9,Color("#c47643") if i%2 else Color("#8a914d"))
		# 立柱
		_l(x + 6, h * 0.18, x + 6, h * 0.56, INK, 2.4)
		_l(x + w * 0.27 - 6, h * 0.18, x + w * 0.27 - 6, h * 0.56, INK, 2.4)
	# 吊灯
	for i in range(5):
		var lx := w * (0.12 + i * 0.19)
		_l(lx, 0, lx, h * 0.11, INK, 1.8)
		_c(lx, h * 0.13, 9.0, GOLD if not night else Color("#ffe39a"))
		if night:
			_c(lx, h * 0.13, 24.0, Color(1.0, 0.86, 0.55, 0.18))
	# 鱼摊水波
	_arc(w * 0.77, h * 0.52, 34, 3.2, 5.8, Color("#5d8f9c"), 2.4)
	_arc(w * 0.77, h * 0.53, 20, 3.2, 5.8, Color("#5d8f9c"), 2.0)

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
		_r(w * 0.06 + i * w * 0.147, h * 0.10, w * 0.147, h * 0.07, Color("#e08b4f") if i % 2 == 0 else Color("#f3e2c8"), true)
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
	_arc(w * 0.54, h * 0.70, 10, 3.4, 5.4, Color(0.17, 0.14, 0.13, 0.4), 2.0)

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
			_c(lx, h * 0.26, 20.0, Color(1.0, 0.86, 0.55, 0.18))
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
		_arc(w * 0.22 + i * 14, h * 0.55, 8, 3.4, 5.4, Color(0.17, 0.14, 0.13, 0.35), 1.8)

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
				var bw: int = 8 + ((int(bx) * 3 + row * 3) % 11)
				var bh: float = h * 0.08 + ((int(bx) * 5) % 27)
				var col: Color = [RED, GOLD, TEAL, GREEN, NAVY][(int(bx) + row) % 5]
				_r(bx, sy + h * 0.13 - bh, bw, bh, col.darkened(0.28), true)
				_r(bx,sy+h*0.13-16,bw,3,Color("#dec496"))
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
	_c(440,183,48,Color("#ffd897"))
	for i in 27:
		var high := 29 + (i*79)%84
		_r(176+i*27,333-high,28,high,Color("#c3977f"))
	_r(176,309,748,24,Color("#725158"))
	# 红幕布
	for side in [0.13, 0.84]:
		for i in range(4):
			var x: float = w * float(side) + float(i if side < 0.5 else -i) * 12.0
			_poly([Vector2(x, h * 0.10), Vector2(x + 16, h * 0.10), Vector2(x + (18 if side < 0.5 else -4), h * 0.46), Vector2(x + (4 if side < 0.5 else -18), h * 0.46)], Color("#8f3f38"))
	# 银幕光束
	_poly([Vector2(w * 0.50, h * 0.46), Vector2(w * 0.24, h * 0.78), Vector2(w * 0.76, h * 0.78)], Color(1.0, 0.96, 0.82, 0.18))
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
	_r(w * 0.16, h * 0.16, w * 0.30, h * 0.10, Color(0.78, 0.33, 0.24, 0.25), true)
	_r(w * 0.16, h * 0.16, w * 0.30, h * 0.10, RED, false, 3.0)
	_l(w * 0.19, h * 0.21, w * 0.43, h * 0.21, Color("#ffb09b"), 2.2)
	# 舞台灯
	for i in range(2):
		var lx := w * (0.18 + i * 0.28)
		_c(lx, h * 0.11, 10.0, GOLD)
		_poly([Vector2(lx, h * 0.12), Vector2(lx - 60, h * 0.55), Vector2(lx + 60, h * 0.55)], Color(1.0, 0.88, 0.59, 0.12))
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

# All illustrations use the same 1100 × 760 design space.
func _shape(coords: Array, color: Color) -> void:
	var points := PackedVector2Array()
	for i in range(0, coords.size(), 2):
		points.append(Vector2(coords[i], coords[i + 1]))
	draw_colored_polygon(points, color)

func _grain() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 709
	var dots := PackedVector2Array()
	for i in 6500:
		var pt := Vector2(rng.randf_range(0, 1100), rng.randf_range(0, 760))
		dots.append(pt)
		dots.append(pt + Vector2(1.4, 0))
	draw_multiline(dots, Color("#fff3d913"), 1)

func _city(night: bool) -> void:
	var indoor := location_id != "title"
	_sky_gradient(1100, 760, Color("#28263d") if night else Color("#fff0db"), Color("#bb7867") if night else Color("#eea377"))
	var sun := Vector2(308 if indoor else 932, 130 if indoor else 249)
	for i in 64:
		draw_circle(sun, 178.0 - i * 2.4, Color("#ffdc9e03"))
	draw_circle(sun, 21, Color("#fff0c0"), true, -1, true)
	var rng := RandomNumberGenerator.new()
	rng.seed = 58
	if night:
		for i in 96:
			_c(rng.randf_range(0,1100), rng.randf_range(0,320), rng.randf_range(0.5,1.5), Color("#ffedcd99"))
	else:
		for bird in [Vector2(756,328), Vector2(801,347)]:
			_arc(bird.x-6, bird.y+9, 11, -2.3, -0.95, Color("#805f51"),1.5)
			_arc(bird.x+8, bird.y+9, 13, -2.22, -1.02, Color("#805f51"),1.5)
	var base := 366.0 if indoor else 584.0
	var tones := ["#b9847859","#ae716174","#975e53a6","#745143","#493636"]
	if night:
		tones = ["#675069","#544560","#403851","#332d42","#272234"]
	for layer in 5:
		var x := -35.0
		while x < 1100:
			var width := rng.randf_range(33,78) + layer * 12
			var high := rng.randf_range(60,143) + (105.0 if layer < 2 else 28.0)
			if layer == 4:
				high = rng.randf_range(124,242) if x < 290 else rng.randf_range(44,88)
			var y := base - high + 0.067 * x
			var col := Color(tones[layer])
			var edge := width * 0.26
			_r(x, y, width+1, base-y+3, col)
			_r(x+edge, y-9, width*0.42, 9, col)
			_l(x+14,y,x+14,y-rng.randf_range(4,27),col,1.3)
			if layer >= 2:
				_r(x,y,edge,base-y,Color("#efaa733d") if not night else Color("#19182c45"))
				for row in range(0, int((base-y)/21)):
					for k in range(0, int((width-edge-7)/14)):
						var lit := rng.randf() < (0.19 if night else 0.05)
						_r(x+edge+7+k*14,y+10+row*21,8,11,Color("#ffcd88") if lit else Color("#2b21303e"))
			if layer == 4 and x < 320:
				_water_tank(x+width*0.56,y,col)
			x += width
	var rail_y := base - 65
	_r(0,base,1100,760-base, Color("#292023"))
	_r(0,base-7,1100,11,Color("#513634"))
	for i in 7:
		_r(i*200-65,base+9,76,250,Color("#3e3030"))
		_shape([i*200-90,base+7,i*200+35,base+7,i*200+10,base+38,i*200-65,base+38],Color("#3e3030"))
	if not indoor:
		_mast(1040,base)
	_train(-88 if indoor else 516,rail_y,night)
	for i in 30:
		_r(i*40,base-21,3,22,Color("#392b2a"))
	for y in [base-21,base-10]:
		_l(0,y,1100,y,Color("#392b2a"),3)

func _water_tank(x: float,y: float,col: Color) -> void:
	for side in [-1,1]:
		_l(x+side*14,y,x+side*12,y-32,col,2.3)
		_l(x+side*12,y,x-side*12,y-26,col,1)
	_r(x-18,y-58,36,33,col)
	_shape([x-18,y-58,x,y-64,x+18,y-58],col)
	_r(x-16,y-58,6,33,Color("#f6b68730"))

func _mast(x: float,y: float) -> void:
	var col := Color("#483838")
	_l(x-7,y,x-4,y-346,col,6)
	_l(x+8,y,x+5,y-346,col,6)
	for i in 12:
		_l(x-6,y-i*29,x+6,y-i*29-27,col,2)
	for h in [165,240]:
		_l(x,y-h,x-114,y-h,col,4)
		_l(x,y-h-54,x-95,y-h,col,2.6)
		for j in 5:
			_r(x-100,y-h+4+j*4,11,2,col)
		_l(x-95,y-h+21,0,y-h+183,Color("#47363690"),1.1)
		_l(x-95,y-h+21,1100,y-h-8,Color("#47363690"),1.1)

func _train(x: float, y: float, night: bool) -> void:
	for i in 4:
		var p := x + i*267
		_r(p+74,y-7,62,10,Color("#625457"))
		_r(p+82,y-10,46,3,Color("#847471"))
		_shape([p,y+60,p+2,y+34,p+18,y+5,p+30,y,p+265,y,p+265,y+60],Color("#706568") if night else Color("#867e78"))
		_r(p+25,y+1,239,3,Color("#f6d1a1"))
		if i == 0:
			_shape([p+8,y+33,p+22,y+8,p+44,y+8,p+41,y+33],Color("#352c32"))
		else:
			_r(p,y,51,60,Color("#706568") if night else Color("#867e78"))
			_r(p+4,y,50,3,Color("#f6d1a1"))
			_r(p+8,y+7,36,49,Color("#554746"))
			for offset in [10,27]:
				_r(p+offset,y+10,14,22,Color("#ffd09a"))
			_r(p-3,y+3,6,55,Color("#4a3837"))
		for j in 8:
			var wx := p+57+j*26
			_r(wx-1,y+8,20,26,Color("#4d4243"))
			_r(wx,y+10,18,22,Color("#ffcc86") if night else Color("#ffdaaa"))
			_r(wx,y+10,18,5,Color("#e8ad75"))
			if j % 4 == 0:
				_r(wx-4,y+6,26,48,Color("#41343b90"),false,1)
		_r(p+1,y+39,264,7,Color("#b95435"))
		_r(p+1,y+47,264,2,Color("#efb67f"))
		if i == 0:
			_r(p+2,y+40,10,5,Color("#fff0af"))
		_r(p+265,y+4,3,55,Color("#3d3030"))

func _lamp(x: float, y: float) -> void:
	_l(x,0,x,y-60,INK,3)
	_r(x-12,y-64,24,28,Color("#48332a"))
	_shape([x-12,y-53,x+12,y-53,x+92,y,x-92,y],Color("#4b352e"))
	_shape([x-12,y-53,x+1,y-53,x+32,y,x-92,y],Color("#6c4938"))
	_l(x-90,y,x+90,y,Color("#f9b669"),6)
	for i in 24:
		_c(x,y,86-i*3,Color("#ffbb6206"))
	_arc(x,y+1,14,0,PI,Color("#ffe1a0"),16)

func _counter(night: bool) -> void:
	_r(0,0,1100,485,Color("#fbd6a051") if not night else Color("#30203544"))
	_r(398,0,702,760,Color("#614c43") if not night else Color("#352c36"))
	_r(411,0,20,484,Color("#503932"))
	for x in [31,172,334,391]:
		_r(x,0,11,475,Color("#50362d"))
		_r(x+10,0,2,475,Color("#ffc993"))
	_l(0,158,398,232,Color("#5a382e"),10)
	for i in 8:
		var x := i*62-52
		var y := 56 + i*13
		var col := Color("#bb7353") if i%2==0 else Color("#f3dab4")
		_shape([x+35,0,x+97,0,x+62,y+13,x,y],col)
		_c(x+31,y+4,31,col)
	_r(423,0,70,180,Color("#614c43") if not night else Color("#352c36"))
	if not night:
		_shape([0,0,403,0,1090,481,799,481],Color("#ffdda12b"))
		_shape([403,205,807,471,690,471,403,270],Color("#ffd78e48"))
		_shape([403,290,656,470,611,470,403,331],Color("#ffdeab36"))
	_lamp(578,143)
	for j in 2:
		_r(945,240+128*j,155,9,Color("#3e2929"))
		for i in 4:
			var x := 953+i*42
			var y := 240+128*j
			_r(x,y-45-i*6,30,45+i*6,Color("#3f302d"))
			_r(x+8,y-60-i*6,14,18,Color("#3f302d"))
			_r(x+2,y-34,26,18,Color("#865c47"))
	for i in 3:
		_cup(386+i*52,318,0.76)
	_r(356,316,201,47,Color("#483431"))
	_r(352,314,206,6,Color("#c48354"))
	_r(359,323,150,35,Color("#887061"))
	_r(357,363,95,99,Color("#4a3533"))
	_r(336,448,218,17,Color("#362728"))
	for i in 3:
		_c(462+i*18,339,4,Color("#fec576"))
	_r(476,360,43,16,Color("#392829"))
	_r(496,372,6,19,Color("#372523"))
	_l(494,368,548,378,INK,9)
	_cup(493,448,0.91)
	_cup(642,469,1.11)
	_cup(747,469,0.86)
	for i in 2:
		var curve := Curve2D.new()
		curve.add_point(Vector2(642+i*8,424))
		curve.add_point(Vector2(631+i*11,387),Vector2(-12,19),Vector2(13,-22))
		curve.add_point(Vector2(647+i*5,331),Vector2(20,24))
		draw_polyline(curve.get_baked_points(),Color("#ffebcc67"),3-i,true)
	_r(0,469,1100,291,Color("#382626"))
	_r(0,465,1100,7,Color("#694136"))
	_l(0,467,628,467,Color("#f5bb80"),3)
	_shape([0,472,190,472,542,760,275,760],Color("#be735536"))

func _cup(x: float,y: float,s: float) -> void:
	var c := Color("#efd2a9")
	_arc(x+22*s,y-21*s,10*s,-2,1.8,c,3)
	_shape([x-23*s,y-34*s,x+23*s,y-34*s,x+21*s,y-16*s,x+11*s,y-4*s,x-11*s,y-4*s,x-21*s,y-16*s],c)
	_shape([x-11*s,y-4*s,x+11*s,y-4*s,x+21*s,y-16*s,x+23*s,y-34*s,x+4*s,y-34*s],Color("#c5936d"))
	_l(x-23*s,y-34*s,x+23*s,y-34*s,Color("#ffefc6"),3)
	_l(x-31*s,y-3,x+31*s,y-3,c,4)

func _room(night: bool) -> void:
	var wood := Color("#412c2a")
	var wall := Color("#514048") if night else Color("#bf8560")
	_r(0,0,1100,420,Color("#eec79945") if not night else Color("#43334a38"))
	_r(0,0,89,760,wall)
	_r(550,0,550,760,wall)
	_r(0,0,570,46,wall)
	_r(0,399,1100,374,wall.darkened(0.22))
	for x in [89,317,538]:
		_r(x,42,13,364,wood)
		_r(x+10,42,3,364,Color("#cf936a"))
	for y in [42,144,396]:
		_r(89,y,462,9,wood)
	_r(70,405,506,17,wood)
	_shape([0,0,182,0,130,258,171,466,0,466],Color("#573738"))
	_shape([44,0,112,0,103,259,119,460,85,460],Color("#9c5c48"))
	if not night:
		_shape([551,75,1100,441,1100,630,551,207],Color("#ffdc9b65"))
		_shape([551,231,980,551,842,551,551,300],Color("#ffdc9b5d"))
	for i in 3:
		var x := 702+i*75
		var y := 142+(i%2)*31
		_r(x,y,65,81,Color("#edd3ac"))
		_r(x+6,y+6,53,55,Color("#84645a"))
		_c(x+19,y+29,8,Color("#ffcb88"))
		_shape([x+6,y+58,x+25,y+38,x+38,y+47,x+59,y+26,x+59,y+61,x+6,y+61],wood)
	_lamp(954,219)
	_r(0,500,1100,260,wood)
	_r(0,502,1100,10,Color("#291f23"))
	for i in 4:
		_r(791,484-i*18,139-i*11,17,Color("#6e5950") if i%2 else Color("#95503b"))
		_r(798,486-i*18,125-i*11,12,Color("#d5aa81"))
	_cup(674,499,1.3)
	for i in 12:
		var p := Vector2(476,354) + Vector2.from_angle(-2.9+i*0.21) * (42+i%3*17)
		draw_line(Vector2(476,391),p,Color("#504337"),3,true)
		_c(p.x,p.y,12+i%3*3,Color("#554b3a") if i%2 else Color("#686244"))
	_shape([446,354,506,354,498,400,455,400],Color("#ad6043"))

func _garden(night: bool) -> void:
	_r(0,0,1100,402,Color("#f9d6a492") if not night else Color("#3a2a485b"))
	_r(0,382,1100,390,Color("#97805c") if not night else Color("#38303f"))
	_shape([0,423,1100,401,1100,450,0,625], Color("#e0b080") if not night else Color("#684950"))
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	for x in [-20,110,905,1090]:
		var trunk := Color("#443336")
		_l(x,475,x+21,0,trunk,32)
		for i in 15:
			var v := Vector2(x+rng.randf_range(-195,195),rng.randf_range(0,190))
			draw_line(Vector2(x+10,310),v,trunk,8,true)
			var tint := Color("#564933") if not night else Color("#322939")
			draw_circle(v,rng.randf_range(61,118),tint.lightened(rng.randf_range(0,0.14)))
	for i in 4:
		_r(322,372+i*21,358,16,Color("#623d31"))
	for x in [351,650]:
		_r(x,367,12,138,INK)
	_r(302,453,397,15,Color("#472d2b"))

func _shelves() -> void:
	_r(0,0,1100,760,Color("#382322"))
	var rng := RandomNumberGenerator.new()
	rng.seed = 32
	for row in 5:
		var y := 110+row*144
		for i in 24:
			var x := i*48
			var high := rng.randi_range(43,89)
			var col := Color(["#855238","#664841","#504241","#81694b"][rng.randi_range(0,3)])
			_r(x,y-high,42,high,col)
			_r(x+9,y-high-14,24,16,col)
			_r(x+6,y-high+14,31,21,Color("#c6885f44"))
		_r(0,y,1100,13,Color("#82533b"))
		_r(0,y+13,1100,8,Color("#271d1d"))
	_lamp(905,90)
