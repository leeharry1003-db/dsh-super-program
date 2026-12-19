class_name StageMapView
extends Control
## 视觉小说的“你现在能到哪”地图：以出租屋为圆心的半径圈（2/5/8/12km）、通勤道路、
## 点位字形 + 类型色环。未解锁地点留白（只画空环），不置灰。

const RING_KM := [2.0, 5.0, 8.0, 12.0]
const MAX_DISTANCE := 12.0
const ANGLES_DEG := {
	"home": 0.0,
	"cafe": -90.0,
	"park": -35.0,
	"market": -150.0,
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
	return Color("#c9a24a")

func _draw_string_centered(font: Font, pos: Vector2, text: String, font_size: int, color: Color) -> void:
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	draw_string(font, pos + Vector2(-width * 0.5, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)

func _draw() -> void:
	if size.x <= 1.0 or size.y <= 1.0:
		return
	_refresh_geometry()
	var sans := UiKit.sans_font()
	var serif := UiKit.serif_font()
	# 半径圈
	for km in RING_KM:
		var r := radius_for(float(km))
		var is_current := absf(float(km) - radius_km) < 0.01
		var ring_col := Color(217, 164, 65, 0.42) if is_current else Color(255, 246, 227, 0.11)
		draw_arc(center, r, 0, TAU, 96, ring_col, 2.0 if is_current else 1.2, true)
		var label := "%dkm" % int(km)
		draw_string(sans, center + Vector2(r - 4.0, -5.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(255, 246, 227, 0.4 if not is_current else 0.75))
	# 当前通勤边界（可能不是整数圈）
	if radius_km > 0.0:
		var is_integer_ring := false
		for km2 in RING_KM:
			if absf(float(km2) - radius_km) < 0.01:
				is_integer_ring = true
				break
		if not is_integer_ring:
			var rr := radius_for(radius_km)
			draw_arc(center, rr, 0, TAU, 96, Color(217, 164, 65, 0.42), 2.0, true)
	# 道路 + 点位
	for loc in locations:
		var loc_id := str(loc.get("id", ""))
		if loc_id == "home":
			continue
		var access: Dictionary = access_by_id.get(loc_id, {"ok": false})
		if not bool(access.get("ok", false)):
			# 仍未解锁的道路：极淡的线，不抢视线
			draw_line(center, point_for(loc_id), Color(255, 246, 227, 0.06), 1.0, true)
		else:
			draw_line(center, point_for(loc_id), Color(217, 164, 65, 0.22), 1.4, true)
	for loc in locations:
		var loc_id := str(loc.get("id", ""))
		var pos := point_for(loc_id)
		var access: Dictionary = access_by_id.get(loc_id, {"ok": false})
		var kind_col := _kind_color(str(loc.get("kind", "")))
		var accessible := bool(access.get("ok", false))
		var is_home := loc_id == "home"
		if not accessible and not is_home:
			# 未解锁：留白，只留一个极淡的空环
			draw_arc(pos, 17.0, 0, TAU, 40, Color(255, 246, 227, 0.16), 1.4, true)
			continue
		# 类型色环 + 暗底
		draw_circle(pos, 19.0, Color(18, 14, 12, 0.86))
		draw_arc(pos, 19.0, 0, TAU, 40, kind_col, 3.2, true)
		if hovered_id == loc_id:
			draw_arc(pos, 24.0, 0, TAU, 40, UiKit.GOLD, 2.0, true)
		var glyph := str(loc.get("name", loc_id)).substr(0, 1)
		if lang == "en":
			glyph = str(loc.get("name_en", loc_id)).substr(0, 1)
		_draw_string_centered(serif, pos + Vector2(0.0, 7.0), glyph, 18, Color("#fff6e3"))
		# 在场人物：小圆点
		var present: Array = present_by_id.get(loc_id, [])
		var dot_count := mini(3, present.size())
		for i in range(dot_count):
			var ch := ContentDB.character(str(present[i]))
			var ch_col := Color(str(ch.get("color", "#c98b5e")))
			var angle := PI * 0.5 + float(i - (dot_count - 1) * 0.5) * 0.42
			var dot_pos := pos + Vector2(cos(angle), sin(angle)) * 26.0
			draw_circle(dot_pos, 3.4, ch_col)
			draw_arc(dot_pos, 3.4, 0, TAU, 12, Color(18, 14, 12, 0.9), 1.0, true)
		# 名称（已解锁才显示；留白不置灰）
		var label_text := str(loc.get("name", loc_id))
		if lang == "en":
			label_text = str(loc.get("name_en", loc_id))
		var label_col := Color("#f4ead9") if accessible else Color(255, 246, 227, 0.5)
		_draw_string_centered(sans, pos + Vector2(0.0, 39.0), label_text, 13, label_col)
		# 可触发场景数：只在有可触发场景时画一个小金点
		if int(available_count_by_id.get(loc_id, 0)) > 0:
			draw_circle(pos + Vector2(15.0, -15.0), 3.2, UiKit.GOLD)
