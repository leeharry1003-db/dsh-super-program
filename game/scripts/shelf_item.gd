extends Button
## Small line drawings on the shop shelves. Buttons retain native keyboard focus.
var item_id: String
var label: String
var tint: Color
var selected := false

func _init(up: Dictionary, current: bool) -> void:
	item_id = str(up["id"])
	label = str(up["name_en"] if Loc.lang == "en" else up["name"])
	tint = Color(str(up["color"])).lightened(0.28)
	selected = current
	name = "shelf_" + item_id
	tooltip_text = label
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for mode in ["normal","hover","focus","pressed"]:
		add_theme_stylebox_override(mode, StyleBoxEmpty.new())

func _draw() -> void:
	var lit := selected or is_hovered() or has_focus()
	var c := Color("#ffd597") if lit else tint
	var paper := Color("#f2dfc4")
	var ink := Color("#55362e")
	var center := Vector2(size.x/2,53)
	draw_set_transform(center,0,Vector2.ONE)
	if lit:
		for i in 12:
			draw_circle(Vector2.ZERO,54-i*3,Color("#ffac5310"))
	match item_id:
		"bike","ebike":
			for x in [-26,26]:
				draw_arc(Vector2(x,9),15,0,TAU,32,c,3,true)
			draw_polyline(PackedVector2Array([Vector2(-26,9),Vector2(-12,-12),Vector2(0,9),Vector2(-26,9),Vector2(0,9),Vector2(19,-13),Vector2(-12,-12)]),paper,2,true)
			draw_line(Vector2(26,9),Vector2(15,-23),paper,2,true)
			draw_line(Vector2(8,-23),Vector2(22,-23),paper,3,true)
			draw_line(Vector2(-20,-14),Vector2(-8,-14),c,4,true)
			if item_id == "ebike":
				draw_rect(Rect2(-8,-8,17,12),c)
		"bus_card","subway_card":
			draw_rect(Rect2(-34,-22,68,44),c)
			draw_rect(Rect2(-34,-13,68,8),ink)
			draw_circle(Vector2(22,10),6,paper)
			draw_line(Vector2(-24,12),Vector2(0,12),ink,2)
		"shoes":
			for x in [-27,-6]:
				draw_colored_polygon(PackedVector2Array([Vector2(x,-16),Vector2(x+15,-16),Vector2(x+20,1),Vector2(x+40,11),Vector2(x+40,19),Vector2(x,19)]),c)
				draw_line(Vector2(x,20),Vector2(x+41,20),paper,4)
				for i in 3:
					draw_line(Vector2(x+5,-9+i*6),Vector2(x+17,-9+i*6),ink,2)
		"earphones","pronunciation_course","intonation_course":
			draw_arc(Vector2.ZERO,25,PI,TAU,32,paper,4,true)
			for x in [-29,17]:
				draw_rect(Rect2(x,-3,12,24),c)
			if item_id != "earphones":
				for i in 5:
					draw_line(Vector2(-10+i*5,8), Vector2(-10+i*5,-3-(i%3)*4),c,2)
		"review_desk":
			draw_rect(Rect2(-37,-6,74,7),paper)
			for x in [-29,26]:
				draw_rect(Rect2(x,1,4,22),c)
			draw_rect(Rect2(-24,-19,27,11),c)
		_:
			draw_rect(Rect2(-24,-22,40,52),c)
			draw_rect(Rect2(-16,-28,40,52),paper)
			draw_rect(Rect2(-16,-28,40,10),c)
			for y in [-9,-2,5]:
				draw_line(Vector2(-10,y),Vector2(16,y),ink,1.4)
			draw_circle(Vector2(11,14),5,c)
	draw_set_transform(Vector2.ZERO)
	var font := UiKit.sans_font()
	var pt := 15
	while pt > 11 and font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x > size.x - 4:
		pt -= 1
	draw_string(font,Vector2(0,113),label,HORIZONTAL_ALIGNMENT_CENTER,size.x,pt,UiKit.GOLD if lit else paper)
	if lit:
		draw_line(Vector2(16,124), Vector2(size.x-16,124),UiKit.GOLD,2)
