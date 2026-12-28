class_name StageMapView
extends Control
## 城市全图：等距视角的彩色城市街区插图地图。
## 以出租屋为圆心保留各地点原来的方向与距离关系（等距投影），把城市画成浅色纸质地图：
## 交互地标与街区分层绘制，当前地点详情只由舞台底边显示。

const MAX_DISTANCE := 12.0
const ANGLES_DEG := {
	"home": 0.0,
	"cafe": -90.0,
	"park": -35.0,
	"market": -150.0,
	"store": 65.0,
	"community": 175.0,
	"convenience": 10.0,
	"restaurant": 45.0,
	"bus_station": 100.0,
	"cinema": 135.0,
	"library": -60.0,
	"bar": -10.0,
	"hospital": -140.0,
}
const ISO_X := 0.8660254
const ISO_Y := 0.5
const INNER_RADIUS := 89.0
const GRID_STEP := 146.0
const BLOCK_USABLE := 110.0

const PAPER_BG := Color("#f3ddbd")
const SIDEWALK_COL := Color("#fce8cc")
const ROAD_COL := Color("#c9b098")
const MAIN_ROAD_COL := Color("#bea38b")
const INK := Color("#2b2420")
const INK_SOFT := Color("#6f6154")
const AMBER := Color("#c08a2e")
const GOLD := Color("#d9a441")
const SHADOW_COL := Color(0.22, 0.17, 0.11, 0.13)
const WINDOW_COL := Color(0.36, 0.45, 0.52, 0.88)
const WINDOW_LIT := Color("#f1d28a")
const BLOCK_TINTS := [Color("#e8e0cf"), Color("#e4dcc9"), Color("#ebe4d6"), Color("#e6dfd0")]
const WALL_COLS := [Color("#f2ead8"), Color("#f5efe0"), Color("#e8d5ae"), Color("#e6c4aa"), Color("#e0dacd"), Color("#d6e1e4"), Color("#dbe2cf"), Color("#ead4c8")]
const ROOF_COLS := [Color("#c97a56"), Color("#b45d47"), Color("#6f88a4"), Color("#85a1b8"), Color("#9a7253"), Color("#6f9a94"), Color("#7e7b76"), Color("#d2a85a"), Color("#8fa878"), Color("#8a7f9c")]
const CAR_COLS := [Color("#d4553f"), Color("#e0b03f"), Color("#4f7da8"), Color("#e8e2d4"), Color("#5f9a82"), Color("#9a6a8c")]
const TREE_COLS := [Color("#99a061"), Color("#84905d"), Color("#808654")]
const GRASS_COLS := [Color("#aac483"), Color("#a0be7a"), Color("#b3cc8f")]
const LANDMARK_SPECS := {
	"home": {"w": 34.0, "d": 28.0, "h": 16.0},
	"cafe": {"w": 36.0, "d": 28.0, "h": 22.0},
	"market": {"w": 40.0, "d": 24.0, "h": 14.0},
	"store": {"w": 32.0, "d": 24.0, "h": 18.0},
	"park": {"w": 50.0, "d": 40.0, "h": 0.0},
	"community": {"w": 36.0, "d": 30.0, "h": 26.0},
	"convenience": {"w": 30.0, "d": 22.0, "h": 17.0},
	"restaurant": {"w": 34.0, "d": 28.0, "h": 20.0},
	"bus_station": {"w": 42.0, "d": 24.0, "h": 13.0},
	"library": {"w": 38.0, "d": 32.0, "h": 27.0},
	"cinema": {"w": 42.0, "d": 32.0, "h": 28.0},
	"bar": {"w": 30.0, "d": 26.0, "h": 22.0},
	"hospital": {"w": 40.0, "d": 32.0, "h": 32.0},
}

var locations: Array = []
var access_by_id: Dictionary = {}
var hovered_id := ""
var lang := "zh"
var max_radius := 230.0
var center := Vector2(345, 305)

var _city: Dictionary = {}
var _city_size := Vector2.ZERO
var _city_sig := ""

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(_on_resized)
	queue_redraw()

func _on_resized() -> void:
	_refresh_geometry()
	queue_redraw()

func set_map_data(locs: Array, access_map: Dictionary, current_lang: String) -> void:
	locations = locs
	access_by_id = access_map
	lang = current_lang
	_refresh_geometry()
	queue_redraw()

func _refresh_geometry() -> void:
	if size.x <= 1.0 or size.y <= 1.0:
		return
	center = Vector2(size.x * 0.5, size.y * 0.5 + 3.0)
	var rx_limit := (size.x * 0.5 - 46.0) / 1.2247449
	var ry_limit := (size.y * 0.5 - 92.0) / 0.7071068
	max_radius = clampf(minf(rx_limit, ry_limit), 130.0, 384.0)
	if _city_size != size or _city_sig != _locations_sig():
		_build_city()

func set_hovered(loc_id: String) -> void:
	if hovered_id == loc_id:
		return
	hovered_id = loc_id
	queue_redraw()

func point_for(loc_id: String) -> Vector2:
	var loc := _loc_by_id(loc_id)
	if loc.is_empty():
		return center
	var height := float(LANDMARK_SPECS[loc_id]["h"])
	return _project(_ground_for(loc_id)) - Vector2(0, height * 0.96)

## 通勤半径（地面坐标系下的距离；等距投影后成为椭圆）。
func radius_for(km: float) -> float:
	if km <= 0.0:
		return 0.0
	return INNER_RADIUS + (max_radius - INNER_RADIUS) * sqrt(clampf(km / MAX_DISTANCE, 0.0, 1.0))

func _ground_for(loc_id: String) -> Vector2:
	var loc := _loc_by_id(loc_id)
	if loc.is_empty() or loc_id == "home":
		return Vector2.ZERO
	var r := radius_for(float(loc.get("distance", 0.0)))
	var a := deg_to_rad(float(ANGLES_DEG.get(loc_id, 0.0)))
	return Vector2(cos(a), sin(a)) * r

func _project(g: Vector2) -> Vector2:
	return center + Vector2((g.x - g.y) * ISO_X, (g.x + g.y) * ISO_Y)

func _loc_by_id(loc_id: String) -> Dictionary:
	for loc in locations:
		if str(loc.get("id", "")) == loc_id:
			return loc
	return {}

func _locations_sig() -> String:
	var parts: Array = []
	for loc in locations:
		parts.append(str(loc.get("id", "")))
	return "|".join(parts)

func _loc_name(loc: Dictionary) -> String:
	var loc_id := str(loc.get("id", ""))
	if lang == "en":
		return str(loc.get("name_en", loc.get("name", loc_id)))
	return str(loc.get("name", loc_id))

func _landmark_roof(loc_id: String) -> Color:
	match loc_id:
		"home": return Color("#c67b55")
		"cafe": return Color("#b9653f")
		"market": return Color("#8fa36b")
		"store": return Color("#d2a33f")
		"community": return Color("#7d8fc4")
		"convenience": return Color("#e09455")
		"restaurant": return Color("#c65f4a")
		"bus_station": return Color("#8a8f9a")
		"library": return Color("#6b88b5")
		"cinema": return Color("#7a5e98")
		"bar": return Color("#9c576f")
		"hospital": return Color("#5f9aa0")
		"park": return Color("#8fb36b")
	return Color("#c9a24a")

func _landmark_wall(loc_id: String) -> Color:
	match loc_id:
		"bar": return Color("#7c6a61")
		"home": return Color("#f2e5cc")
		"hospital": return Color("#f6f1e7")
		"cinema": return Color("#e7dfd0")
		"library": return Color("#efe6d4")
		"market": return Color("#efe6d2")
		"bus_station": return Color("#ece5d6")
	return Color("#f1e7d4")

func _fade_color(c: Color) -> Color:
	return c.lerp(Color("#d2cbbc"), 0.56)

func _rounded(rect: Rect2, bg: Color, border: Color, radius: int = 6, bw: int = 1) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	draw_style_box(sb, rect)

func _draw_string_centered(font: Font, pos: Vector2, text: String, font_size: int, color: Color) -> void:
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	draw_string(font, pos + Vector2(-width * 0.5, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)

func _block_hash(i: int, j: int) -> int:
	var n: int = (i * 73856093) ^ (j * 19349663) ^ 20261219
	n = (n * 1103515245 + 12345) & 0x7fffffff
	n = ((n ^ (n >> 13)) * 1274126177) & 0x7fffffff
	n = n ^ (n >> 16)
	return absi(n & 0x7fffffff)

func _sort_layer(a: Dictionary, b: Dictionary) -> bool:
	return float(a.get("d", 0.0)) < float(b.get("d", 0.0))

func _build_city() -> void:
	_city_size = size
	_city_sig = _locations_sig()
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261219
	var S := GRID_STEP
	var usable := BLOCK_USABLE
	var ext := size.x * 0.5 / 1.7320508 + size.y * 0.5
	var kmax := int(ceil((ext + 50.0) / S))
	var landmark_ground: Array = []
	for loc in locations:
		landmark_ground.append(_ground_for(str(loc.get("id", ""))))
	var tints: Array = []
	var buildings: Array = []
	var parks: Array = []
	var trees: Array = []
	var cars: Array = []
	for i in range(-kmax, kmax):
		for j in range(-kmax, kmax):
			var gc := Vector2((float(i) + 0.5) * S, (float(j) + 0.5) * S)
			var h := _block_hash(i, j)
			tints.append({"g": gc, "col": BLOCK_TINTS[h % BLOCK_TINTS.size()], "s": usable})
			if gc.length() < 74.0:
				continue
			var near := false
			for g in landmark_ground:
				if gc.distance_to(g) < 64.0:
					near = true
					break
			if near:
				continue
			var brng := RandomNumberGenerator.new()
			brng.seed = h
			if (h % 13) == 0 or (h % 13) == 4:
				parks.append({"center": gc, "seed": h})
				for t in range(6):
					var off := Vector2((brng.randf() - 0.5) * usable * 0.78, (brng.randf() - 0.5) * usable * 0.78)
					trees.append({"g": gc + off, "r": 6.2 + brng.randf() * 2.8, "tone": brng.randf()})
				continue
			var pattern := h % 5
			var cells: Array = []
			match pattern:
				0:
					cells.append([Vector2.ZERO, usable * 0.58, usable * 0.52])
				1:
					cells.append([Vector2(-usable * 0.24, 0.0), usable * 0.42, usable * 0.62])
					cells.append([Vector2(usable * 0.26, 0.0), usable * 0.38, usable * 0.58])
				2:
					cells.append([Vector2(0.0, -usable * 0.24), usable * 0.62, usable * 0.40])
					cells.append([Vector2(0.0, usable * 0.26), usable * 0.58, usable * 0.38])
				3:
					for sx in [-1.0, 1.0]:
						for sy in [-1.0, 1.0]:
							cells.append([Vector2(sx * usable * 0.24, sy * usable * 0.24), usable * 0.36, usable * 0.36])
				_:
					cells.append([Vector2(-usable * 0.22, -usable * 0.10), usable * 0.44, usable * 0.50])
					cells.append([Vector2(usable * 0.24, usable * 0.20), usable * 0.34, usable * 0.36])
					cells.append([Vector2(usable * 0.20, -usable * 0.24), usable * 0.28, usable * 0.30])
			for cell in cells:
				var pos: Vector2 = gc + (cell[0] as Vector2) + Vector2((brng.randf() - 0.5) * 3.0, (brng.randf() - 0.5) * 3.0)
				var blocked := false
				for lg in landmark_ground:
					if pos.distance_to(lg) < 75.0:
						blocked = true
						break
				if blocked:
					continue
				var bw: float = float(cell[1]) * (0.86 + brng.randf() * 0.22)
				var bd: float = float(cell[2]) * (0.86 + brng.randf() * 0.22)
				var bh: float = 19.0 + brng.randf() * 32.0
				if pattern == 0:
					bh += 9.0
				buildings.append({
					"g": pos, "w": bw, "d": bd, "h": bh,
					"roof": ROOF_COLS[brng.randi() % ROOF_COLS.size()],
					"wall": WALL_COLS[brng.randi() % WALL_COLS.size()],
					"gable": brng.randf() < 0.16,
					"seed": brng.randi() & 0x7fffffff,
				})
			if brng.randf() < 0.72:
				var side := -1.0 if brng.randf() < 0.5 else 1.0
				var off2 := Vector2((brng.randf() - 0.5) * usable * 0.7, side * (usable * 0.5 - 2.0))
				trees.append({"g": gc + off2, "r": 7.2 + brng.randf() * 2.8, "tone": brng.randf()})
	for c in range(11):
		var along_u := (c % 2) == 0
		var k := rng.randi_range(-kmax + 2, kmax - 2)
		var t := (rng.randf() - 0.5) * ext * 1.5
		var lat := 4.2 if (c % 4) < 2 else -4.2
		var posg: Vector2
		if along_u:
			posg = Vector2(t, float(k) * S + lat)
		else:
			posg = Vector2(float(k) * S + lat, t)
		if posg.length() < 86.0:
			continue
		var sp := _project(posg)
		if sp.x < 26.0 or sp.y < 64.0 or sp.x > size.x - 26.0 or sp.y > size.y - 34.0:
			continue
		cars.append({"g": posg, "along_u": along_u, "color": CAR_COLS[c % CAR_COLS.size()]})
	var people: Array = []
	for p in range(16):
		var on_u := (p % 2) == 0
		var kp := rng.randi_range(-kmax + 1, kmax - 1)
		var tp := (rng.randf() - 0.5) * ext * 1.4
		var latp := (12.6 if (p % 4) < 2 else -12.6) + (rng.randf() - 0.5) * 2.0
		var pg: Vector2 = Vector2(tp, float(kp) * S + latp) if on_u else Vector2(float(kp) * S + latp, tp)
		if pg.length() < 90.0:
			continue
		var pp := _project(pg)
		if pp.x < 20.0 or pp.y < 60.0 or pp.x > size.x - 20.0 or pp.y > size.y - 40.0:
			continue
		people.append({"g": pg, "col": CAR_COLS[(p * 3 + 1) % CAR_COLS.size()]})
	var layer: Array = []
	for b in buildings:
		layer.append({"d": b["g"].x + b["g"].y, "k": "b", "v": b})
	for t in trees:
		layer.append({"d": t["g"].x + t["g"].y, "k": "t", "v": t})
	for c in cars:
		layer.append({"d": c["g"].x + c["g"].y, "k": "c", "v": c})
	layer.sort_custom(_sort_layer)
	_city = {"tints": tints, "parks": parks, "layer": layer, "people": people, "count": locations.size()}

# ------------------------------------------------------------ 基础形状
func _ellipse_pts(c: Vector2, rx: float, ry: float, n: int, closed: bool = true) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var total := n + 1 if closed else n
	for i in range(total):
		var a := TAU * float(i % n) / float(n)
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	return pts

func _diamond(g: Vector2, w: float, d: float, lift: float = 0.0) -> PackedVector2Array:
	var base := Vector2(0.0, -lift)
	return PackedVector2Array([
		_project(g + Vector2(-w * 0.5, -d * 0.5)) + base,
		_project(g + Vector2(w * 0.5, -d * 0.5)) + base,
		_project(g + Vector2(w * 0.5, d * 0.5)) + base,
		_project(g + Vector2(-w * 0.5, d * 0.5)) + base,
	])

func _quad_pt(bl: Vector2, br: Vector2, tl: Vector2, tr: Vector2, t: float, f: float) -> Vector2:
	var top := tl.lerp(tr, t)
	var bot := bl.lerp(br, t)
	return top.lerp(bot, f)

func _wall_rect(bl: Vector2, br: Vector2, tl: Vector2, tr: Vector2, t0: float, t1: float, f0: float, f1: float) -> PackedVector2Array:
	return PackedVector2Array([
		_quad_pt(bl, br, tl, tr, t0, f0),
		_quad_pt(bl, br, tl, tr, t1, f0),
		_quad_pt(bl, br, tl, tr, t1, f1),
		_quad_pt(bl, br, tl, tr, t0, f1),
	])

func _draw_wall_windows(bl: Vector2, br: Vector2, tl: Vector2, tr: Vector2, cols: int, rows: int, col: Color) -> void:
	if cols <= 0 or rows <= 0:
		return
	var pad_t := 0.12
	var pad_b := 0.16
	var usable_t := 1.0 - pad_t - pad_b
	for r in range(rows):
		var f0 := pad_t + usable_t * (float(r) / float(rows)) + 0.05 / float(rows)
		var f1 := pad_t + usable_t * (float(r + 1) / float(rows)) - 0.05 / float(rows)
		for c in range(cols):
			var t0 := 0.14 + 0.72 * (float(c) / float(cols)) + 0.05 / float(cols)
			var t1 := 0.14 + 0.72 * (float(c + 1) / float(cols)) - 0.05 / float(cols)
			draw_colored_polygon(_wall_rect(bl, br, tl, tr, t0, t1, f0, f1), col)

func _iso_box(g: Vector2, w: float, d: float, h: float, roof: Color, wall: Color, shadow: bool = true, outline: bool = true, lift: float = 0.0) -> Dictionary:
	var n := _project(g + Vector2(-w * 0.5, -d * 0.5))
	var e := _project(g + Vector2(w * 0.5, -d * 0.5))
	var s := _project(g + Vector2(w * 0.5, d * 0.5))
	var wv := _project(g + Vector2(-w * 0.5, d * 0.5))
	if shadow:
		var off := Vector2(5.0 + h * 0.22, 3.0 + h * 0.12)
		draw_colored_polygon(PackedVector2Array([n + off, e + off, s + off, wv + off]), SHADOW_COL)
	var shift := Vector2(0.0, -lift)
	var up := Vector2(0.0, -(lift + h))
	var nb := n + shift
	var eb := e + shift
	var sb := s + shift
	var wb := wv + shift
	var nt := n + up
	var et := e + up
	var st := s + up
	var wt := wv + up
	draw_colored_polygon(PackedVector2Array([wb, sb, st, wt]), wall.darkened(0.13))
	draw_colored_polygon(PackedVector2Array([sb, eb, et, st]), wall)
	draw_colored_polygon(PackedVector2Array([nt, et, st, wt]), roof)
	if outline:
		var line_dark := roof.darkened(0.09)
		draw_polyline(PackedVector2Array([wt, st, et]), line_dark, 1.0, true)
		draw_line(wt, wb, line_dark, 1.0, true)
		draw_line(et, eb, line_dark, 1.0, true)
		draw_line(st, sb, line_dark, 1.0, true)
		draw_line(sb, wb, line_dark, 1.0, true)
		draw_line(sb, eb, line_dark, 1.0, true)
		draw_line(nt, wt, roof.lightened(0.24), 1.0, true)
		draw_line(nt, et, roof.lightened(0.24), 1.0, true)
	return {"cn": n, "ce": e, "cs": s, "cw": wv, "up": Vector2(0.0, -h), "top_y": nt.y, "roof": roof, "wall": wall, "w": w, "d": d, "h": h, "g": g, "lift": lift}

func _draw_gable(g: Vector2, w: float, d: float, h: float, roof: Color, wall: Color, shadow: bool = true) -> Dictionary:
	var n := _project(g + Vector2(-w * 0.5, -d * 0.5))
	var e := _project(g + Vector2(w * 0.5, -d * 0.5))
	var s := _project(g + Vector2(w * 0.5, d * 0.5))
	var wv := _project(g + Vector2(-w * 0.5, d * 0.5))
	if shadow:
		var off := Vector2(5.0 + h * 0.22, 3.0 + h * 0.12)
		draw_colored_polygon(PackedVector2Array([n + off, e + off, s + off, wv + off]), SHADOW_COL)
	var up := Vector2(0.0, -h)
	var rise := maxf(7.0, minf(w, d) * 0.34)
	var ra := _project(g + Vector2(-w * 0.5, 0.0)) + up + Vector2(0.0, -rise)
	var rb := _project(g + Vector2(w * 0.5, 0.0)) + up + Vector2(0.0, -rise)
	draw_colored_polygon(PackedVector2Array([wv, s, s + up, wv + up]), wall.darkened(0.13))
	draw_colored_polygon(PackedVector2Array([s, e, e + up, s + up]), wall)
	draw_colored_polygon(PackedVector2Array([s + up, e + up, rb]), wall.lightened(0.05))
	draw_polyline(PackedVector2Array([s + up, rb, e + up]), roof.darkened(0.09), 1.2, true)
	draw_colored_polygon(PackedVector2Array([ra, rb, s + up, wv + up]), roof)
	draw_polyline(PackedVector2Array([wv + up, s + up, rb]), roof.darkened(0.09), 1.4, true)
	draw_line(ra, rb, roof.lightened(0.3), 1.6, true)
	draw_line(ra, wv + up, roof.lightened(0.12), 1.0, true)
	draw_line(s, wv, roof.darkened(0.08), 1.0, true)
	draw_line(s, e, roof.darkened(0.08), 1.0, true)
	draw_line(wv + up, wv, roof.darkened(0.09), 1.0, true)
	draw_line(e + up, e, roof.darkened(0.09), 1.0, true)
	return {"cn": n, "ce": e, "cs": s, "cw": wv, "up": up, "top_y": rb.y, "roof": roof, "wall": wall, "w": w, "d": d, "h": h, "rise": rise, "g": g, "lift": 0.0}

func _draw_tree(g: Vector2, r: float, tone: float) -> void:
	var p := _project(g)
	draw_circle(p + Vector2(2.4, 1.6), r * 0.95, Color(0.2, 0.16, 0.11, 0.14))
	draw_line(p + Vector2(0.0, 1.0), p + Vector2(0.0, -r * 0.95), Color("#7a5a3c"), 2.2, true)
	r *= 1.45
	var base_col: Color = TREE_COLS[0].lerp(TREE_COLS[1], tone)
	draw_circle(p + Vector2(0.0, -r * 1.15), r, base_col.darkened(0.14))
	draw_circle(p + Vector2(-r * 0.32, -r * 1.36), r * 0.72, base_col)
	draw_circle(p + Vector2(r * 0.38, -r * 1.2), r * 0.62, base_col.lightened(0.1))
	draw_circle(p + Vector2(-r * 0.36, -r * 1.5), r * 0.34, base_col.lightened(0.26))

func _draw_car(car: Dictionary) -> void:
	var g: Vector2 = car["g"]
	var along_u := bool(car.get("along_u", true))
	var col: Color = car["color"]
	var cw := 17.0 if along_u else 8.0
	var cd := 8.0 if along_u else 17.0
	_iso_box(g, cw, cd, 6.5, col.lightened(0.18), col, true, false)
	var roof_pts := _diamond(g, cw * 0.55, cd * 0.55, 6.5)
	draw_colored_polygon(roof_pts, Color(0.91, 0.95, 0.96, 0.95))
	draw_polyline(PackedVector2Array([roof_pts[0], roof_pts[1], roof_pts[2], roof_pts[3], roof_pts[0]]), col.darkened(0.28), 1.0, true)

# ------------------------------------------------------------ 背景、道路、广场
func _draw_backdrop() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), PAPER_BG)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7719
	for i in range(150):
		var p := Vector2(rng.randf() * size.x, rng.randf() * size.y)
		var r := 0.6 + rng.randf() * 1.5
		draw_circle(p, r, Color(0.42, 0.35, 0.25, 0.035 + rng.randf() * 0.035))
	if _city.is_empty():
		return
	var tints: Array = _city.get("tints", [])
	for t in tints:
		var gc: Vector2 = t["g"]
		var s: float = float(t["s"])
		var dia := _diamond(gc, s, s)
		draw_colored_polygon(dia, t["col"])
		draw_polyline(PackedVector2Array([dia[0], dia[1], dia[2], dia[3], dia[0]]), Color(0.63, 0.57, 0.46, 0.16), 1.0, true)

func _draw_hover_route() -> void:
	if hovered_id == "" or hovered_id == "home":
		return
	var g := _ground_for(hovered_id)
	var from := center
	var via := _project(Vector2(g.x,0))
	var target := _project(g)
	for segment in [[from,via], [via,target]]:
		var a: Vector2 = segment[0]
		var b: Vector2 = segment[1]
		var n := maxi(1,roundi(a.distance_to(b) / 11.0))
		for i in n:
			var p := a.lerp(b, float(i) / n)
			draw_circle(p,4,Color("#fff2cb"),true,-1,true)
			draw_circle(p,2.7,Color("#c17728"),true,-1,true)

func _draw_roads() -> void:
	var S := GRID_STEP
	var ext := size.x * 0.5 / 1.7320508 + size.y * 0.5 + 70.0
	var krange := int(ceil(ext / S))
	var L := (size.x + size.y) * 0.55 + 80.0
	for k in range(-krange, krange + 1):
		var main := k == 0
		var sw := 38.0 if main else 30.0
		var off := float(k) * S
		draw_line(_project(Vector2(-L, off)), _project(Vector2(L, off)), SIDEWALK_COL, sw, true)
		draw_line(_project(Vector2(off, -L)), _project(Vector2(off, L)), SIDEWALK_COL, sw, true)
	for k in range(-krange, krange + 1):
		var main := k == 0
		var rw := 27.0 if main else 20.0
		var col := MAIN_ROAD_COL if main else ROAD_COL
		var off := float(k) * S
		draw_line(_project(Vector2(-L, off)), _project(Vector2(L, off)), col, rw, true)
		draw_line(_project(Vector2(off, -L)), _project(Vector2(off, L)), col, rw, true)
	for k in range(-krange, krange + 1):
		var main := k == 0
		var off := float(k) * S
		var eo := 12.6 if main else 9.2
		for sgn in [-1.0, 1.0]:
			var ec := Color(0.98, 0.96, 0.9, 0.55)
			draw_line(_project(Vector2(-L, off + sgn * eo)), _project(Vector2(L, off + sgn * eo)), ec, 1.1, true)
			draw_line(_project(Vector2(off + sgn * eo, -L)), _project(Vector2(off + sgn * eo, L)), ec, 1.1, true)
		if main:
			var mc := Color(0.99, 0.95, 0.82, 0.9)
			draw_dashed_line(_project(Vector2(-L, off)), _project(Vector2(L, off)), mc, 1.8, 12.0, true, true)
			draw_dashed_line(_project(Vector2(off, -L)), _project(Vector2(off, L)), mc, 1.8, 12.0, true, true)
		else:
			var nc := Color(0.98, 0.96, 0.9, 0.62)
			draw_dashed_line(_project(Vector2(-L, off)), _project(Vector2(L, off)), nc, 1.3, 14.0, true, true)
			draw_dashed_line(_project(Vector2(off, -L)), _project(Vector2(off, L)), nc, 1.3, 14.0, true, true)

func _draw_plaza() -> void:
	var c := center
	var rx := 50.0 * 1.2247449
	var ry := 50.0 * 0.7071068
	draw_colored_polygon(_ellipse_pts(c, rx, ry, 56), Color("#efe8d7"))
	draw_polyline(_ellipse_pts(c, rx, ry, 56), Color("#c7b99d"), 1.6, true)
	draw_polyline(_ellipse_pts(c, rx * 0.78, ry * 0.78, 48), Color("#d9ceb8"), 1.2, true)
	for i in range(8):
		var a := TAU * float(i) / 8.0 + PI / 8.0
		var p0 := c + Vector2(cos(a) * rx * 0.78, sin(a) * ry * 0.78)
		var p1 := c + Vector2(cos(a) * rx * 0.97, sin(a) * ry * 0.97)
		draw_line(p0, p1, Color(0.72, 0.65, 0.53, 0.35), 1.0, true)
	for i in range(7):
		var a2 := -PI * 0.5 + TAU * float(i) / 7.0 + 0.32
		var gp := Vector2(cos(a2), sin(a2)) * 43.0
		_draw_tree(gp, 6.2, float(i % 3) / 2.0)

func _draw_generic_parks() -> void:
	if _city.is_empty():
		return
	var parks: Array = _city.get("parks", [])
	for p in parks:
		var gc: Vector2 = p["center"]
		var usable := BLOCK_USABLE
		var dia := _diamond(gc, usable, usable)
		var col: Color = GRASS_COLS[int(p["seed"]) % GRASS_COLS.size()]
		draw_colored_polygon(dia, col)
		draw_polyline(PackedVector2Array([dia[0], dia[1], dia[2], dia[3], dia[0]]), col.darkened(0.24), 1.2, true)
		var a := _project(gc + Vector2(-usable * 0.38, -usable * 0.12))
		var b := _project(gc + Vector2(usable * 0.10, usable * 0.32))
		draw_line(a, b, Color("#eae1c9"), 5.0, true)
		draw_line(a, b, Color("#d5c8a7"), 1.2, true)

func _draw_generic_layer() -> void:
	if _city.is_empty():
		return
	var layer: Array = _city.get("layer", [])
	for it in layer:
		match str(it.get("k", "")):
			"b":
				_draw_generic_building(it["v"])
			"t":
				var tv: Dictionary = it["v"]
				_draw_tree(tv["g"], float(tv["r"]), float(tv["tone"]))
			"c":
				_draw_car(it["v"])

func _draw_people() -> void:
	if _city.is_empty():
		return
	var people: Array = _city.get("people", [])
	for p in people:
		var sp := _project(p["g"])
		var col: Color = p["col"]
		draw_circle(sp + Vector2(1.0, 1.2), 3.0, Color(0.2, 0.16, 0.11, 0.16))
		draw_circle(sp, 2.8, Color("#fffaf0"))
		draw_circle(sp + Vector2(0.0, -0.4), 2.0, col)

func _draw_generic_building(b: Dictionary) -> void:
	var g: Vector2 = b["g"]
	var w: float = float(b["w"])
	var d: float = float(b["d"])
	var h: float = float(b["h"])
	var roof: Color = b["roof"]
	var wall: Color = b["wall"]
	if bool(b.get("gable", false)):
		var gb := _draw_gable(g, w, d, h, roof, wall, true)
		if w >= 16.0:
			_draw_wall_windows(gb["cs"], gb["ce"], gb["cs"] + gb["up"], gb["ce"] + gb["up"], 2, 1, WINDOW_COL)
		return
	var box := _iso_box(g, w, d, h, roof, wall, true, true)
	if h >= 12.0 and w >= 16.0:
		var cols := clampi(int(w / 11.0), 1, 3)
		var rows := 1 if h < 23.0 else 2
		_draw_wall_windows(box["cs"], box["ce"], box["cs"] + box["up"], box["ce"] + box["up"], cols, rows, WINDOW_COL)
		if d >= 24.0:
			_draw_wall_windows(box["cw"], box["cs"], box["cw"] + box["up"], box["cs"] + box["up"], clampi(int(d / 12.0), 1, 2), rows, WINDOW_COL.darkened(0.06))
	if h >= 15.0 and (int(b.get("seed", 0)) % 3) == 0:
		_iso_box(g + Vector2(w * 0.10, -d * 0.10), w * 0.26, d * 0.24, 3.5 + float(int(b.get("seed", 0)) % 4), roof.lightened(0.28), Color("#d9d2c4"), false, false, h)

# ------------------------------------------------------------ 地标建筑
func _draw_hover_ground(g: Vector2, r: float) -> void:
	var c := _project(g)
	var rx := r * 1.2247449
	var ry := r * 0.7071068
	draw_colored_polygon(_ellipse_pts(c, rx, ry, 40), Color(0.85, 0.64, 0.25, 0.18))
	draw_polyline(_ellipse_pts(c, rx, ry, 40), Color(0.80, 0.58, 0.20, 0.92), 2.2, true)

func _shop_front(box: Dictionary, accent: Color, glass: Color) -> void:
	var a: Vector2 = box["cw"]
	var b: Vector2 = box["cs"]
	var top: Vector2 = box["up"]
	for j in 4:
		var t := 0.06 + j*0.23
		draw_colored_polygon(_wall_rect(a,b,a+top,b+top,t,t+0.19,0.49,0.91),glass)
	for i in 7:
		var p := a.lerp(b,i/7.0) + top*0.73
		var q := a.lerp(b,(i+1)/7.0) + top*0.73
		var e := Vector2(-7,10)
		var color := accent if i%2 == 0 else Color("#fff1d2")
		draw_colored_polygon(PackedVector2Array([p,q,q+e,p+e]),color)
		draw_line(p+e,q+e,color.darkened(0.13),4,true)

func _draw_shop_windows(box: Dictionary, accent: Color, win_col: Color, lit: bool = false) -> void:
	var s: Vector2 = box["cs"]
	var e: Vector2 = box["ce"]
	var st: Vector2 = s + box["up"]
	var et: Vector2 = e + box["up"]
	var wc := WINDOW_LIT if lit else win_col
	draw_colored_polygon(_wall_rect(s, e, st, et, 0.12, 0.38, 0.62, 0.87), wc)
	draw_colored_polygon(_wall_rect(s, e, st, et, 0.64, 0.88, 0.62, 0.87), wc)
	draw_colored_polygon(_wall_rect(s, e, st, et, 0.45, 0.57, 0.56, 1.0), Color("#4f3d31"))
	draw_colored_polygon(_wall_rect(s, e, st, et, 0.16, 0.24, 0.66, 0.84), Color(1.0, 1.0, 1.0, 0.22))
	draw_line(_quad_pt(s, e, st, et, 0.06, 0.55), _quad_pt(s, e, st, et, 0.94, 0.55), accent.darkened(0.25), 1.2, true)

func _draw_awning(box: Dictionary, col: Color, stripes: int = 5, f0: float = 0.28, f1: float = 0.45) -> void:
	var s: Vector2 = box["cs"]
	var e: Vector2 = box["ce"]
	var st: Vector2 = s + box["up"]
	var et: Vector2 = e + box["up"]
	for i in range(stripes):
		var t0 := 0.06 + 0.88 * float(i) / float(stripes)
		var t1 := 0.06 + 0.88 * float(i + 1) / float(stripes)
		var p0 := _quad_pt(s, e, st, et, t0, f0)
		var p1 := _quad_pt(s, e, st, et, t1, f0)
		var p2 := _quad_pt(s, e, st, et, t1, f1) + Vector2(0.0, 2.2)
		var p3 := _quad_pt(s, e, st, et, t0, f1) + Vector2(0.0, 2.2)
		draw_colored_polygon(PackedVector2Array([p0, p1, p2, p3]), col if i % 2 == 0 else Color("#f7f0e0"))
	draw_line(_quad_pt(s, e, st, et, 0.06, f1) + Vector2(0.0, 2.2), _quad_pt(s, e, st, et, 0.94, f1) + Vector2(0.0, 2.2), col.darkened(0.32), 1.2, true)

func _draw_wall_sign(box: Dictionary, text: String, accent: Color, f: float = 0.2) -> void:
	if text.is_empty():
		return
	var s: Vector2 = box["cs"]
	var e: Vector2 = box["ce"]
	var st: Vector2 = s + box["up"]
	var et: Vector2 = e + box["up"]
	var c := _quad_pt(s, e, st, et, 0.5, f)
	var r := Rect2(c.x - 11.0, c.y - 7.5, 22.0, 15.0)
	_rounded(r, Color(0.99, 0.96, 0.9, 0.96), accent.darkened(0.2), 4, 1)
	_draw_string_centered(UiKit.sans_font(), Vector2(c.x, c.y + 4.0), text.substr(0, 1), 10, accent.darkened(0.35))

func _draw_chimney(g: Vector2, w: float, d: float, h: float, roof: Color, _wall: Color, rise: float, brick: Color = Color("#9a6750")) -> void:
	var lift := h + rise * 0.45
	_iso_box(g + Vector2(w * 0.2, -d * 0.08), 5.5, 5.5, 9.0, brick.darkened(0.18), brick, false, true, lift)

func _decorate_landmark(loc_id: String, box: Dictionary, accent: Color, accessible: bool, loc: Dictionary) -> void:
	var s: Vector2 = box["cs"]
	var e: Vector2 = box["ce"]
	var wv: Vector2 = box["cw"]
	var st: Vector2 = s + box["up"]
	var et: Vector2 = e + box["up"]
	var wt: Vector2 = wv + box["up"]
	var win_col := WINDOW_COL if accessible else _fade_color(WINDOW_COL)
	var sign_text := _loc_name(loc) if accessible else ""
	match loc_id:
		"cafe":
			_draw_shop_windows(box, accent, win_col)
			_draw_awning(box, accent)
			_draw_wall_sign(box, sign_text, accent, 0.2)
		"store":
			_draw_shop_windows(box, accent, win_col)
			_draw_awning(box, accent)
			_draw_wall_sign(box, sign_text, accent, 0.2)
		"convenience":
			_draw_shop_windows(box, accent, win_col)
			draw_colored_polygon(_wall_rect(s, e, st, et, 0.04, 0.96, 0.06, 0.13), Color("#5f9a7a") if accessible else _fade_color(Color("#5f9a7a")))
			_draw_awning(box, accent)
			_draw_wall_sign(box, sign_text, accent, 0.2)
		"restaurant":
			_draw_shop_windows(box, accent, win_col, true)
			_draw_awning(box, accent, 5, 0.27, 0.43)
			_draw_wall_sign(box, sign_text, accent, 0.19)
			_draw_chimney(box["g"], float(box["w"]), float(box["d"]), float(box["h"]), Color("#c65f4a"), Color("#f1e7d4"), 0.0, Color("#a3543f"))
			for i in range(3):
				var steam := _project(box["g"] + Vector2(float(box["w"]) * 0.2, -float(box["d"]) * 0.08)) + Vector2(7.0 + float(i) * 3.0, -float(box["h"]) - 10.0 - float(i) * 7.0)
				draw_circle(steam, 3.4 - float(i) * 0.6, Color(1.0, 1.0, 1.0, 0.38 - float(i) * 0.08))
		"bar":
			_draw_shop_windows(box, accent, win_col, true)
			_draw_awning(box, accent, 4, 0.28, 0.42)
			_draw_wall_sign(box, sign_text, accent, 0.19)
			draw_colored_polygon(PackedVector2Array([et + Vector2(6.0, -10.0), et + Vector2(18.0, -6.0), et + Vector2(18.0, 0.0), et + Vector2(6.0, -4.0)]), accent.lightened(0.25) if accessible else _fade_color(accent))
			if accessible:
				_draw_string_centered(UiKit.sans_font(), Vector2(et.x + 12.0, et.y - 2.0), sign_text.left(1), 9, Color("#fffaf0"))
		"market":
			# 屋顶浅色条纹
			var n_top: Vector2 = (box["cn"] as Vector2) + (box["up"] as Vector2)
			for i in range(4):
				var t0 := 0.1 + 0.2 * float(i)
				var t1 := t0 + 0.1
				var a0 := n_top.lerp(st, t0)
				var a1 := n_top.lerp(st, t1)
				var b0 := et.lerp(wt, t0)
				var b1 := et.lerp(wt, t1)
				draw_colored_polygon(PackedVector2Array([a0, b0, b1, a1]), Color(1.0, 0.97, 0.88, 0.35 if accessible else 0.18))
			_draw_shop_windows(box, accent, win_col)
			_draw_awning(box, accent, 5, 0.27, 0.44)
			_draw_wall_sign(box, sign_text, accent, 0.18)
			var crate_g: Vector2 = box["g"] + Vector2(-float(box["w"]) * 0.28, float(box["d"]) * 0.5 + 3.0)
			_iso_box(crate_g, 10.0, 7.0, 4.0, Color("#d9b98a") if accessible else _fade_color(Color("#d9b98a")), Color("#c4a071") if accessible else _fade_color(Color("#c4a071")), true, true)
			var cp := _project(crate_g) + Vector2(0.0, -6.0)
			var produce := [Color("#d46a4a"), Color("#e0b03f"), Color("#7da55b")]
			for i in range(3):
				draw_circle(cp + Vector2(-4.0 + float(i) * 4.0, 0.0), 2.0, produce[i] if accessible else _fade_color(produce[i]))
		"community":
			_draw_wall_windows(s, e, st, et, 2, 1, win_col)
			draw_colored_polygon(_wall_rect(s, e, st, et, 0.44, 0.58, 0.52, 1.0), Color("#5a4636"))
			_draw_wall_sign(box, sign_text, accent, 0.2)
			# 屋顶旗杆与红旗
			var top_c: Vector2 = _project(box["g"]) + Vector2(0.0, -float(box["h"]))
			draw_line(top_c, top_c + Vector2(0.0, -20.0), Color("#7d7468"), 2.0, true)
			draw_colored_polygon(PackedVector2Array([top_c + Vector2(0.0, -20.0), top_c + Vector2(13.0, -16.0), top_c + Vector2(0.0, -12.0)]), accent if accessible else _fade_color(accent))
		"library":
			draw_colored_polygon(_wall_rect(s, e, st, et, 0.08, 0.92, 0.56, 0.86), win_col.darkened(0.1))
			for i in range(4):
				var t0 := 0.16 + 0.22 * float(i)
				draw_colored_polygon(_wall_rect(s, e, st, et, t0, t0 + 0.07, 0.42, 0.94), Color("#fff8ea") if accessible else _fade_color(Color("#fff8ea")))
				draw_colored_polygon(_wall_rect(s, e, st, et, t0 + 0.07, t0 + 0.09, 0.42, 0.94), Color(0.45, 0.38, 0.3, 0.28))
			draw_colored_polygon(PackedVector2Array([s, e, _quad_pt(s, e, st, et, 0.5, 0.0) + Vector2(0.0, -8.0)]), accent.darkened(0.08) if accessible else _fade_color(accent))
			draw_colored_polygon(_wall_rect(s, e, st, et, 0.08, 0.92, 0.06, 0.42), Color("#f4ecd9") if accessible else _fade_color(Color("#f4ecd9")))
			_draw_wall_sign(box, sign_text, accent, 0.24)
		"cinema":
			_draw_wall_windows(s, e, st, et, 3, 1, win_col)
			# 屋顶广告牌
			var top_c2: Vector2 = _project(box["g"]) + Vector2(0.0, -float(box["h"]) - 7.0)
			_rounded(Rect2(top_c2.x - 20.0, top_c2.y - 13.0, 40.0, 15.0), accent.darkened(0.1) if accessible else _fade_color(accent), Color("#f4dd9a"), 4, 1)
			_draw_string_centered(UiKit.sans_font(), top_c2 + Vector2(0.0, -2.0), sign_text.substr(0, 1), 10, Color("#fff6e0"))
			# 门前海报
			draw_colored_polygon(_wall_rect(s, e, st, et, 0.16, 0.32, 0.55, 0.86), Color("#e9c56b") if accessible else _fade_color(Color("#e9c56b")))
			draw_colored_polygon(_wall_rect(s, e, st, et, 0.68, 0.84, 0.55, 0.86), Color("#d98f78") if accessible else _fade_color(Color("#d98f78")))
			draw_colored_polygon(_wall_rect(s, e, st, et, 0.44, 0.56, 0.55, 1.0), Color("#4a3a31"))
			draw_colored_polygon(_wall_rect(s, e, st, et, 0.06, 0.94, 0.12, 0.24), accent.darkened(0.12) if accessible else _fade_color(accent))
			for i in range(7):
				var bp := _quad_pt(s, e, st, et, 0.1 + 0.13 * float(i), 0.18)
				draw_circle(bp, 1.6, Color("#f6dd92") if accessible else _fade_color(Color("#f6dd92")))
		"hospital":
			_draw_wall_windows(s, e, st, et, 2, 2, win_col)
			draw_colored_polygon(_wall_rect(s, e, st, et, 0.45, 0.57, 0.6, 1.0), Color("#6c7f86") if accessible else _fade_color(Color("#6c7f86")))
			var cc := _quad_pt(s, e, st, et, 0.5, 0.2)
			var red := Color("#c9533f") if accessible else _fade_color(Color("#c9533f"))
			draw_circle(cc, 9.0, Color("#fffaf0") if accessible else _fade_color(Color("#fffaf0")))
			draw_arc(cc, 9.0, 0.0, TAU, 20, red, 1.4, true)
			draw_rect(Rect2(cc.x - 1.6, cc.y - 5.5, 3.2, 11.0), red)
			draw_rect(Rect2(cc.x - 5.5, cc.y - 1.6, 11.0, 3.2), red)
			# 屋顶十字符号
			var roof_c: Vector2 = _project(box["g"]) + Vector2(0.0, -float(box["h"]))
			draw_line(roof_c + Vector2(-8.0, 0.0) + Vector2(0.0, 0.0), roof_c + Vector2(8.0, 0.0), red, 4.0, true)
			draw_line(roof_c + Vector2(-4.0, -3.0), roof_c + Vector2(4.0, 3.0), red, 3.4, true)
			draw_line(roof_c + Vector2(-4.0, 3.0), roof_c + Vector2(4.0, -3.0), red, 3.4, true)
		_:
			_draw_wall_windows(s, e, st, et, 2, 1, win_col)

func _draw_landmark_park(g: Vector2, w: float, d: float, accessible: bool, accent: Color) -> void:
	var c := _project(g)
	var rx := 51.0 * 1.2247449
	var ry := 51.0 * 0.7071068
	var grass: Color = Color("#a6c47e") if accessible else _fade_color(Color("#a6c47e"))
	draw_colored_polygon(_ellipse_pts(c + Vector2(2.0, 3.0), rx, ry, 48), Color(0.2, 0.16, 0.11, 0.12))
	draw_colored_polygon(_ellipse_pts(c, rx, ry, 48), grass)
	draw_polyline(_ellipse_pts(c, rx, ry, 48), grass.darkened(0.26), 1.4, true)
	draw_polyline(_ellipse_pts(c, rx * 0.72, ry * 0.72, 40), Color(0.96, 0.93, 0.84, 0.85 if accessible else 0.4), 2.4, true)
	# 喷泉
	var pool := Color("#9cc3d2") if accessible else _fade_color(Color("#9cc3d2"))
	draw_colored_polygon(_ellipse_pts(c, 23.0, 13.4, 28), Color("#f6f0e2") if accessible else _fade_color(Color("#f6f0e2")))
	draw_colored_polygon(_ellipse_pts(c, 19.5, 10.8, 28), pool)
	draw_arc(c + Vector2(-1.0, -1.0), 5.0, PI * 1.05, PI * 1.95, 12, Color(1.0, 1.0, 1.0, 0.75 if accessible else 0.35), 1.6, true)
	draw_circle(c + Vector2(0.0, -2.2), 2.4, Color("#f6f0e2") if accessible else _fade_color(Color("#f6f0e2")))
	# 环绕树木
	for i in range(7):
		var a := TAU * float(i) / 7.0 + 0.25
		var gp := Vector2(cos(a), sin(a)) * 42.0
		_draw_tree(g + gp, 8.1, float(i % 3) / 2.0)
	# 长椅
	for i in range(2):
		var a2 := 0.55 + float(i) * PI
		var gp2 := Vector2(cos(a2), sin(a2)) * 27.0
		_iso_box(g + gp2, 9.0, 4.0, 3.0, Color("#c49a6c") if accessible else _fade_color(Color("#c49a6c")), Color("#a87f55") if accessible else _fade_color(Color("#a87f55")), false, false)

func _draw_bus_station(g: Vector2, w: float, d: float, roof: Color, wall: Color, accent: Color, accessible: bool, loc: Dictionary) -> Dictionary:
	var dim_col := Color("#dcd6c8") if accessible else _fade_color(Color("#dcd6c8"))
	var plat := _diamond(g, w + 10.0, d + 10.0)
	draw_colored_polygon(plat, dim_col)
	draw_polyline(PackedVector2Array([plat[0], plat[1], plat[2], plat[3], plat[0]]), Color("#b9b0a0") if accessible else _fade_color(Color("#b9b0a0")), 1.2, true)
	var bus_roof := Color("#e3b44d") if accessible else _fade_color(Color("#e3b44d"))
	var bus_wall := Color("#f0e7d2") if accessible else _fade_color(Color("#f0e7d2"))
	var bus := _iso_box(g + Vector2(-5.0, 9.0), 26.0, 10.0, 9.0, bus_roof, bus_wall, true, true)
	var wc := WINDOW_COL if accessible else _fade_color(WINDOW_COL)
	_draw_wall_windows(bus["cs"], bus["ce"], bus["cs"] + bus["up"], bus["ce"] + bus["up"], 4, 1, wc)
	# 候车棚
	var cg := g + Vector2(4.0, -9.0)
	draw_line(_project(cg + Vector2(-13.0, -8.0)), _project(cg + Vector2(-13.0, -8.0)) + Vector2(0.0, -15.0), Color("#7d7468"), 2.0, true)
	draw_line(_project(cg + Vector2(13.0, -8.0)), _project(cg + Vector2(13.0, -8.0)) + Vector2(0.0, -15.0), Color("#7d7468"), 2.0, true)
	draw_line(_project(cg + Vector2(-13.0, 8.0)), _project(cg + Vector2(-13.0, 8.0)) + Vector2(0.0, -15.0), Color("#7d7468"), 2.0, true)
	draw_line(_project(cg + Vector2(13.0, 8.0)), _project(cg + Vector2(13.0, 8.0)) + Vector2(0.0, -15.0), Color("#7d7468"), 2.0, true)
	_iso_box(cg, 27.0, 17.0, 3.2, roof, roof.darkened(0.12), true, true, 15.0)
	# 站牌
	var sp := _project(g + Vector2(w * 0.5 + 2.0, -d * 0.25))
	draw_line(sp + Vector2(0.0, 2.0), sp + Vector2(0.0, -24.0), Color("#7d7468"), 2.2, true)
	_rounded(Rect2(sp.x - 10.0, sp.y - 36.0, 20.0, 15.0), Color("#4f7da8") if accessible else _fade_color(Color("#4f7da8")), Color("#fffaf0"), 3, 1)
	if accessible:
		_draw_string_centered(UiKit.sans_font(), Vector2(sp.x, sp.y - 25.0), _loc_name(loc).left(1), 9, Color("#fffaf0"))
	return bus

func _draw_landmark(loc: Dictionary, accessible: bool, hovered: bool) -> void:
	var loc_id := str(loc.get("id", ""))
	var g := _ground_for(loc_id)
	var pos := _project(g)
	var spec: Dictionary = LANDMARK_SPECS.get(loc_id, {"w": 36.0, "d": 28.0, "h": 20.0})
	var w: float = float(spec.get("w", 36.0))
	var d: float = float(spec.get("d", 28.0))
	var h: float = float(spec.get("h", 20.0))
	w *= 1.93
	d *= 1.93
	h *= 1.93
	var roof := _landmark_roof(loc_id)
	var wall := _landmark_wall(loc_id)
	var accent := roof
	if not accessible:
		roof = _fade_color(roof)
		wall = _fade_color(wall)
		accent = _fade_color(accent)
	if hovered:
		_draw_hover_ground(g, maxf(w, d) * 0.62 + 10.0)
	var top_y := pos.y - h - (w + d) * 0.25
	if loc_id == "park":
		_draw_landmark_park(g, w, d, accessible, accent)
	elif loc_id == "home":
		var hb := _draw_gable(g, w, d, h, roof, wall, true)
		var win_col := WINDOW_COL if accessible else _fade_color(WINDOW_COL)
		_draw_wall_windows(hb["cs"], hb["ce"], hb["cs"] + hb["up"], hb["ce"] + hb["up"], 2, 1, win_col)
		draw_colored_polygon(_wall_rect(hb["cs"], hb["ce"], hb["cs"] + hb["up"], hb["ce"] + hb["up"], 0.44, 0.58, 0.58, 1.0), Color("#5c4636") if accessible else _fade_color(Color("#5c4636")))
		_draw_chimney(g, w, d, h, roof, wall, float(hb["rise"]))
		top_y = float(hb["top_y"])
	elif loc_id == "bus_station":
		_draw_bus_station(g, w, d, roof, wall, accent, accessible, loc)
		top_y = pos.y - h - (w + d) * 0.25 - 12.0
	else:
		var box := _iso_box(g, w, d, h, roof, wall, true, true)
		var front_color := WINDOW_LIT if hovered else (WINDOW_COL if accessible else _fade_color(WINDOW_COL))
		if loc_id in ["store","cafe","restaurant","market","bar","convenience"]:
			_shop_front(box,accent,front_color)
		else:
			_draw_wall_windows(box["cw"],box["cs"],box["cw"]+box["up"],box["cs"]+box["up"],3,2,front_color)
		_decorate_landmark(loc_id, box, accent, accessible, loc)
		top_y = float(box["top_y"])
	if hovered:
		var tip := Vector2(pos.x,maxf(top_y-19,18))
		for r in [11,8]:
			var diamond := PackedVector2Array([tip+Vector2.UP*r,tip+Vector2.RIGHT*r,tip+Vector2.DOWN*r,tip+Vector2.LEFT*r])
			draw_colored_polygon(diamond, Color("#fff7cf") if r == 11 else Color("#e38920"))

func _draw() -> void:
	if size.x <= 1.0 or size.y <= 1.0:
		return
	_refresh_geometry()
	_draw_backdrop()
	_draw_roads()
	_draw_plaza()
	_draw_generic_parks()
	_draw_generic_layer()
	_draw_people()
	# Morning haze separates scenery from destinations without a field of labels.
	draw_rect(Rect2(Vector2.ZERO,size),Color("#ffe5c49e"))
	_draw_hover_route()
	var order: Array = []
	for loc in locations:
		var loc_id := str(loc.get("id", ""))
		var base_y := _project(_ground_for(loc_id)).y
		order.append([base_y + (10000.0 if hovered_id == loc_id else 0.0), loc])
	order.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	for pair in order:
		var loc: Dictionary = pair[1]
		var lid := str(loc["id"])
		var open := bool(access_by_id.get(lid,{}).get("ok",false))
		_draw_landmark(loc, open, lid == hovered_id)
