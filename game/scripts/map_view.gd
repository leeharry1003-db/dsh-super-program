class_name StageMapView
extends Control
## 城市全图：以出租屋为圆心保留原有位置关系（方向 + 距离），把每个地点画成对应的建筑；
## 悬浮建筑时高亮并显示名称、距离、在场人物与是否能进入，右侧详情同步更新。

const RING_KM := [2.0, 5.0, 8.0, 12.0]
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

var locations: Array = []
var access_by_id: Dictionary = {}
var present_by_id: Dictionary = {}
var available_count_by_id: Dictionary = {}
var radius_km := 2.0
var hovered_id := ""
var lang := "zh"
var max_radius := 230.0
var center := Vector2(345, 305)

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(_on_resized)
	queue_redraw()

func _on_resized() -> void:
	_refresh_geometry()
	queue_redraw()

func set_map_data(locs: Array, access_map: Dictionary, present_map: Dictionary, avail_map: Dictionary, current_radius: float, current_lang: String) -> void:
	locations = locs
	access_by_id = access_map
	present_by_id = present_map
	available_count_by_id = avail_map
	radius_km = current_radius
	lang = current_lang
	_refresh_geometry()
	queue_redraw()

func _refresh_geometry() -> void:
	if size.x <= 1.0 or size.y <= 1.0:
		return
	center = Vector2(size.x * 0.5, size.y * 0.5 + 6.0)
	max_radius = minf(size.x, size.y) * 0.37

func set_hovered(loc_id: String) -> void:
	if hovered_id == loc_id:
		return
	hovered_id = loc_id
	queue_redraw()

func point_for(loc_id: String) -> Vector2:
	var loc := _loc_by_id(loc_id)
	if loc.is_empty():
		return center
	var distance := float(loc.get("distance", 0.0))
	var angle_deg := float(ANGLES_DEG.get(loc_id, 0.0))
	var r := 0.0
	if loc_id != "home":
		r = max_radius * sqrt(clampf(distance / MAX_DISTANCE, 0.0, 1.0))
	var rad := deg_to_rad(angle_deg)
	return center + Vector2(cos(rad), sin(rad)) * r

func radius_for(km: float) -> float:
	return max_radius * sqrt(clampf(km / MAX_DISTANCE, 0.0, 1.0))

func _loc_by_id(loc_id: String) -> Dictionary:
	for loc in locations:
		if str(loc.get("id", "")) == loc_id:
			return loc
	return {}

func _kind_color(kind: String) -> Color:
	match kind:
		"work":
			return Color("#c8553d")
		"study":
			return Color("#6f8cc4")
		"service":
			return Color("#4f8a86")
		"transport":
			return Color("#8a8f99")
		"home":
			return Color("#c98b5e")
		"story":
			return Color("#7fa27f")
		"shop":
			return Color("#c9a24a")
	return Color("#c9a24a")

func _kind_label(kind: String) -> String:
	if lang == "en":
		match kind:
			"work": return "Work"
			"study": return "Study"
			"service": return "Service"
			"transport": return "Transit"
			"home": return "Home"
			"story": return "Park / Story"
			"life": return "Daily Life"
			"shop": return "Shop"
		return kind
	match kind:
		"work": return "打工"
		"study": return "学习/练习"
		"service": return "办事"
		"transport": return "交通"
		"home": return "出租屋"
		"story": return "公园/剧情"
		"life": return "生活"
		"shop": return "商店"
	return kind

func _loc_name(loc: Dictionary) -> String:
	var loc_id := str(loc.get("id", ""))
	if lang == "en":
		return str(loc.get("name_en", loc.get("name", loc_id)))
	return str(loc.get("name", loc_id))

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

func _draw_character_names(loc_id: String, sans: Font) -> String:
	var names := []
	for cid in present_by_id.get(loc_id, []):
		var ch := ContentDB.character(str(cid))
		if not ch.is_empty():
			names.append(str(ch.get("name", cid)) if lang == "zh" else str(ch.get("name_en", ch.get("name", cid))))
	return "、".join(names) if lang == "zh" else ", ".join(names)

func _draw_backdrop(sans: Font) -> void:
	# 地图底色
	draw_rect(Rect2(Vector2.ZERO, size), Color("#12100d"))
	# 城市街区
	var blocks := [
		Rect2(46, 78, 178, 126), Rect2(252, 54, 158, 112), Rect2(436, 60, 226, 150),
		Rect2(56, 250, 126, 148), Rect2(438, 250, 214, 116), Rect2(72, 446, 196, 152),
		Rect2(486, 430, 166, 152), Rect2(278, 520, 170, 72),
	]
	for b in blocks:
		_rounded(b, Color(0.105, 0.090, 0.074, 0.75), Color(255, 246, 227, 0.045), 10, 1)
	# 主要道路
	draw_line(Vector2(0, center.y), Vector2(size.x, center.y), Color(0.24, 0.205, 0.165, 0.6), 10.0, true)
	draw_line(Vector2(center.x, 0), Vector2(center.x, size.y), Color(0.24, 0.205, 0.165, 0.6), 8.0, true)
	draw_line(Vector2(0, 96), Vector2(size.x, 400), Color(0.20, 0.17, 0.14, 0.42), 4.0, true)
	draw_line(Vector2(40, size.y - 40), Vector2(620, 70), Color(0.20, 0.17, 0.14, 0.32), 3.0, true)
	# 公园绿地
	var park_pos := point_for("park")
	draw_circle(park_pos + Vector2(0, 8), 52.0, Color(0.30, 0.42, 0.30, 0.15))
	draw_arc(park_pos + Vector2(0, 8), 52.0, 0, TAU, 48, Color(0.50, 0.66, 0.48, 0.18), 1.2, true)
	# 通勤半径圈（当前半径高亮）
	for km in RING_KM:
		var r := radius_for(float(km))
		var is_current := absf(float(km) - radius_km) < 0.01
		var ring_col := Color(217, 164, 65, 0.42) if is_current else Color(255, 246, 227, 0.10)
		draw_arc(center, r, 0, TAU, 96, ring_col, 2.0 if is_current else 1.2, true)
		var lab := "%dkm" % int(km)
		var lab_pos := center + Vector2(cos(deg_to_rad(120.0)), sin(deg_to_rad(120.0))) * r
		draw_string(sans, lab_pos, lab, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(255, 246, 227, 0.36 if not is_current else 0.72))
	if radius_km > 0.0:
		var is_integer_ring := false
		for km2 in RING_KM:
			if absf(float(km2) - radius_km) < 0.01:
				is_integer_ring = true
				break
		if not is_integer_ring:
			draw_arc(center, radius_for(radius_km), 0, TAU, 96, Color(217, 164, 65, 0.42), 2.0, true)
	# 街区名
	draw_string(sans, Vector2(24, 38), "老城" if lang == "zh" else "OLD TOWN", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(255, 246, 227, 0.28))
	draw_string(sans, Vector2(size.x - 140, 38), "商业区" if lang == "zh" else "COMMERCIAL", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(255, 246, 227, 0.24))
	draw_string(sans, Vector2(size.x - 116, size.y - 22), "医疗区" if lang == "zh" else "MEDICAL", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(255, 246, 227, 0.22))
	# 指北针
	var nx := size.x - 34.0
	var ny := 76.0
	draw_colored_polygon(PackedVector2Array([Vector2(nx, ny - 16), Vector2(nx + 6, ny + 6), Vector2(nx, ny + 1), Vector2(nx - 6, ny + 6)]), Color(255, 246, 227, 0.38))
	_draw_string_centered(sans, Vector2(nx, ny + 24), "N", 11, Color(255, 246, 227, 0.4))

func _draw_road(loc_id: String, accessible: bool) -> void:
	var col := Color(217, 164, 65, 0.26) if accessible else Color(255, 246, 227, 0.07)
	var width := 2.4 if accessible else 1.2
	draw_line(center, point_for(loc_id), col, width, true)

func _draw_building(loc: Dictionary, pos: Vector2, accessible: bool, hovered: bool) -> void:
	var loc_id := str(loc.get("id", ""))
	var kind := str(loc.get("kind", ""))
	var col := _kind_color(kind)
	var a := 1.0 if accessible else 0.42
	var w := 48.0
	var h := 38.0
	var origin := pos + Vector2(-w * 0.5, -h * 0.5)
	if hovered:
		draw_circle(pos + Vector2(0, 2), 40.0, Color(217, 164, 65, 0.16))
		draw_arc(pos + Vector2(0, 2), 37.0, 0, TAU, 40, Color(217, 164, 65, 0.85), 2.0, true)

	if kind == "story" or loc_id == "park":
		# 公园：草地、树、长椅
		draw_circle(pos + Vector2(0, 8), 24.0, Color(0.30, 0.46, 0.32, 0.55 * a))
		for i in range(3):
			var tx := pos.x - 13.0 + float(i) * 12.0
			var ty := pos.y - 6.0 + float(i % 2) * 7.0
			draw_line(Vector2(tx, ty + 8), Vector2(tx, ty + 18), Color(0.42, 0.31, 0.22, a), 2.4, true)
			draw_circle(Vector2(tx, ty), 7.5, Color(0.42, 0.62, 0.42, 0.9 * a))
		draw_line(pos + Vector2(-14, 18), pos + Vector2(12, 18), Color(0.72, 0.60, 0.44, a), 2.2, true)
		draw_line(pos + Vector2(-10, 18), pos + Vector2(-10, 22), Color(0.72, 0.60, 0.44, a), 1.6, true)
		draw_line(pos + Vector2(8, 18), pos + Vector2(8, 22), Color(0.72, 0.60, 0.44, a), 1.6, true)
	else:
		# 建筑阴影
		draw_rect(Rect2(origin + Vector2(3, 4), Vector2(w, h)), Color(0, 0, 0, 0.26 * a))
		if kind == "home":
			# 出租屋：坡屋顶 + 窗
			_rounded(Rect2(origin + Vector2(0, 14), Vector2(w, h - 14)), Color(col.darkened(0.55), 0.95 * a), Color(col.lightened(0.25), 0.8 * a), 4, 1)
			draw_colored_polygon(PackedVector2Array([Vector2(pos.x - w * 0.56, origin.y + 16), Vector2(pos.x, origin.y - 4), Vector2(pos.x + w * 0.56, origin.y + 16)]), Color(col.darkened(0.2), a))
			for i in range(3):
				for j in range(2):
					draw_rect(Rect2(origin.x + 8 + i * 12, origin.y + 20 + j * 10, 7, 6), Color(1.0, 0.92, 0.72, 0.72 * a))
			draw_rect(Rect2(pos.x - 4, origin.y + 36, 8, 14), Color(0.16, 0.12, 0.09, a))
		elif kind == "shop":
			# 杂货商店：条纹雨棚 + 橱窗
			_rounded(Rect2(origin, Vector2(w, h)), Color(col.darkened(0.42), 0.96 * a), Color(col.lightened(0.28), 0.85 * a), 4, 1)
			for i in range(4):
				draw_rect(Rect2(origin.x + i * 12, origin.y - 2, 10, 11), Color(col if i % 2 == 0 else Color("#f0e2c4"), 0.92 * a))
			draw_rect(Rect2(origin.x + 6, origin.y + 18, 16, 12), Color(1.0, 0.92, 0.74, 0.65 * a))
			draw_rect(Rect2(origin.x + 28, origin.y + 18, 12, 20), Color(0.16, 0.12, 0.09, a))
		elif kind == "work":
			# 店铺/工作地点：平顶 + 招牌雨棚 + 窗
			_rounded(Rect2(origin, Vector2(w, h)), Color(col.darkened(0.46), 0.96 * a), Color(col.lightened(0.25), 0.82 * a), 4, 1)
			draw_rect(Rect2(origin.x - 2, origin.y - 5, w + 4, 8), Color(col.darkened(0.18), 0.96 * a))
			for i in range(3):
				draw_rect(Rect2(origin.x + i * 13 + 4, origin.y - 4, 9, 6), Color(1.0, 0.92, 0.74, 0.7 * a))
			draw_rect(Rect2(origin.x + 8, origin.y + 14, 14, 12), Color(1.0, 0.93, 0.76, 0.66 * a))
			draw_rect(Rect2(origin.x + 30, origin.y + 14, 10, 20), Color(0.15, 0.12, 0.09, a))
		elif kind == "transport":
			# 车站：雨棚 + 车
			_rounded(Rect2(origin + Vector2(0, 4), Vector2(w, 18)), Color(col.darkened(0.4), 0.94 * a), Color(col.lightened(0.25), 0.8 * a), 4, 1)
			draw_rect(Rect2(origin.x + 4, origin.y + 10, 32, 12), Color(0.80, 0.84, 0.88, 0.78 * a))
			draw_rect(Rect2(origin.x + 8, origin.y + 13, 8, 6), Color(0.2, 0.24, 0.28, a))
			draw_rect(Rect2(origin.x + 20, origin.y + 13, 8, 6), Color(0.2, 0.24, 0.28, a))
			draw_circle(Vector2(pos.x - 13, origin.y + 28), 4.0, Color(0.15, 0.13, 0.11, a))
			draw_circle(Vector2(pos.x + 13, origin.y + 28), 4.0, Color(0.15, 0.13, 0.11, a))
			draw_rect(Rect2(origin.x + 16, origin.y + 26, 16, 6), Color(col.darkened(0.3), 0.9 * a))
		elif kind == "service":
			# 医院：浅色楼 + 十字
			_rounded(Rect2(origin, Vector2(w, h)), Color(col.darkened(0.35), 0.96 * a), Color(col.lightened(0.3), 0.85 * a), 4, 1)
			draw_rect(Rect2(origin.x + 6, origin.y + 8, 8, 8), Color(1.0, 0.93, 0.78, 0.72 * a))
			draw_rect(Rect2(origin.x + 34, origin.y + 8, 8, 8), Color(1.0, 0.93, 0.78, 0.72 * a))
			draw_rect(Rect2(pos.x - 2.5, origin.y + 16, 5, 14), Color(0.96, 0.9, 0.82, 0.95 * a))
			draw_rect(Rect2(pos.x - 7, origin.y + 21, 14, 5), Color(0.96, 0.9, 0.82, 0.95 * a))
			draw_rect(Rect2(pos.x - 1, origin.y + 17, 3, 12), Color(0.78, 0.29, 0.22, 0.95 * a))
			draw_rect(Rect2(pos.x - 5, origin.y + 21.5, 10, 3), Color(0.78, 0.29, 0.22, 0.95 * a))
		elif kind == "study":
			# 图书馆/社区中心/学校：立柱 + 山墙
			_rounded(Rect2(origin + Vector2(0, 10), Vector2(w, h - 10)), Color(col.darkened(0.45), 0.96 * a), Color(col.lightened(0.25), 0.8 * a), 3, 1)
			draw_colored_polygon(PackedVector2Array([Vector2(pos.x - w * 0.54, origin.y + 12), Vector2(pos.x, origin.y - 4), Vector2(pos.x + w * 0.54, origin.y + 12)]), Color(col.darkened(0.25), a))
			for i in range(3):
				draw_rect(Rect2(origin.x + 10 + i * 13, origin.y + 18, 5, 16), Color(1.0, 0.93, 0.78, 0.62 * a))
		elif kind == "life":
			# 生活场所：小屋 + 招牌
			_rounded(Rect2(origin, Vector2(w, h)), Color(col.darkened(0.48), 0.96 * a), Color(col.lightened(0.25), 0.82 * a), 5, 1)
			draw_colored_polygon(PackedVector2Array([Vector2(pos.x - w * 0.54, origin.y + 10), Vector2(pos.x, origin.y - 5), Vector2(pos.x + w * 0.54, origin.y + 10)]), Color(col.darkened(0.22), a))
			draw_rect(Rect2(origin.x + 7, origin.y + 16, 12, 9), Color(1.0, 0.92, 0.74, 0.65 * a))
			draw_rect(Rect2(origin.x + 28, origin.y + 16, 12, 9), Color(1.0, 0.92, 0.74, 0.65 * a))
			draw_rect(Rect2(pos.x - 4, origin.y + 26, 8, 12), Color(0.16, 0.12, 0.09, a))
		else:
			_rounded(Rect2(origin, Vector2(w, h)), Color(col.darkened(0.45), 0.96 * a), Color(col.lightened(0.25), 0.82 * a), 4, 1)
		# 场所首字招牌
		var glyph := _loc_name(loc).substr(0, 1)
		if glyph != "":
			draw_circle(Vector2(pos.x, origin.y - 12), 10.5, Color(0.08, 0.07, 0.06, 0.92 * a))
			draw_arc(Vector2(pos.x, origin.y - 12), 10.5, 0, TAU, 24, Color(col.lightened(0.2), 0.9 * a), 1.6, true)
			_draw_string_centered(UiKit.serif_font(), Vector2(pos.x, origin.y - 7), glyph, 14, Color(1.0, 0.96, 0.89, a))

	# 在场人物圆点
	var present: Array = present_by_id.get(loc_id, [])
	var dot_count := mini(3, present.size())
	for i in range(dot_count):
		var ch := ContentDB.character(str(present[i]))
		var ch_col := Color(str(ch.get("color", "#c98b5e")))
		var dot_pos := Vector2(pos.x + w * 0.5 - 2.0 - float(i) * 9.0, pos.y - h * 0.5 - 4.0)
		draw_circle(dot_pos, 4.0, ch_col if accessible else ch_col.darkened(0.35))
		draw_arc(dot_pos, 4.0, 0, TAU, 14, Color(18, 14, 12, 0.95), 1.2, true)
	# 可触发场景标记
	if accessible and int(available_count_by_id.get(loc_id, 0)) > 0:
		var star_pos := Vector2(pos.x - w * 0.5 - 2.0, pos.y - h * 0.5 - 4.0)
		draw_circle(star_pos, 4.0, UiKit.GOLD)
		draw_arc(star_pos, 4.0, 0, TAU, 14, Color(18, 14, 12, 0.9), 1.0, true)

func _draw_hover_tooltip(sans: Font, serif: Font) -> void:
	if hovered_id == "":
		return
	var loc := _loc_by_id(hovered_id)
	if loc.is_empty():
		return
	var pos := point_for(hovered_id)
	var access: Dictionary = access_by_id.get(hovered_id, {"ok": false})
	var accessible := bool(access.get("ok", false))
	var name_txt := _loc_name(loc)
	var line2 := "%.1f km · %s" % [float(loc.get("distance", 0.0)), _kind_label(str(loc.get("kind", "")))]
	var present_names := _draw_character_names(hovered_id, sans)
	var status_txt := ("可进入" if lang == "zh" else "Open") if accessible else (str(access.get("reason", Loc.t("locked"))) if lang == "zh" else "Locked")
	var tw := 238.0
	var th := 108.0
	var tx := clampf(pos.x + 32.0, 8.0, size.x - tw - 8.0)
	if tx < pos.x + 28.0:
		tx = clampf(pos.x - tw - 32.0, 8.0, size.x - tw - 8.0)
	var ty := clampf(pos.y - th - 22.0, 8.0, size.y - th - 8.0)
	var rect := Rect2(tx, ty, tw, th)
	draw_rect(Rect2(tx + 3, ty + 4, tw, th), Color(0, 0, 0, 0.35))
	_rounded(rect, Color(0.055, 0.045, 0.036, 0.96), Color(217, 164, 65, 0.65), 8, 1)
	draw_string(serif, Vector2(tx + 14, ty + 28), name_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color("#fff6e3"))
	draw_string(sans, Vector2(tx + 14, ty + 50), line2, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.957, 0.918, 0.851, 0.68))
	var y := ty + 71.0
	if present_names != "":
		draw_string(sans, Vector2(tx + 14, y), (("在场：" if lang == "zh" else "Here: ") + present_names).substr(0, 24), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("#d9c9b4"))
		y += 18.0
	draw_string(sans, Vector2(tx + 14, y), status_txt.substr(0, 26), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("#9fd0a8") if accessible else Color("#e5a35c"))

func _loc_sort_less(a: Dictionary, b: Dictionary) -> bool:
	var aid := str(a.get("id", ""))
	var bid := str(b.get("id", ""))
	var aa := bool(access_by_id.get(aid, {}).get("ok", false))
	var bb := bool(access_by_id.get(bid, {}).get("ok", false))
	if aa != bb:
		return not aa
	if aid == hovered_id and bid != hovered_id:
		return false
	if bid == hovered_id and aid != hovered_id:
		return true
	return false

func _draw() -> void:
	if size.x <= 1.0 or size.y <= 1.0:
		return
	_refresh_geometry()
	var sans := UiKit.sans_font()
	var serif := UiKit.serif_font()
	_draw_backdrop(sans)
	# 通勤道路
	for loc in locations:
		var loc_id := str(loc.get("id", ""))
		if loc_id == "home":
			continue
		var access: Dictionary = access_by_id.get(loc_id, {"ok": false})
		_draw_road(loc_id, bool(access.get("ok", false)))
	# 建筑（先画未解锁的，再画已解锁的，悬停最后画以盖在上面）
	var ordered := []
	for loc in locations:
		ordered.append(loc)
	ordered.sort_custom(_loc_sort_less)
	for loc in ordered:
		var loc_id := str(loc.get("id", ""))
		var pos := point_for(loc_id)
		var access: Dictionary = access_by_id.get(loc_id, {"ok": false})
		var accessible := bool(access.get("ok", false))
		_draw_building(loc, pos, accessible, hovered_id == loc_id)
		# 建筑名称
		var label_text := _loc_name(loc)
		var label_col := Color(0.957, 0.918, 0.851, 0.92) if accessible else Color(0.957, 0.918, 0.851, 0.45)
		if hovered_id == loc_id:
			label_col = Color("#fff6e3")
		_draw_string_centered(sans, pos + Vector2(0.0, 39.0), label_text, 13, label_col)
	_draw_hover_tooltip(sans, serif)
