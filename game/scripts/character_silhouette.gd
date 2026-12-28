class_name CharacterSilhouette
extends Control
## 侧身剪影。局部坐标 360 × 410，人物以吧台为基线。
var character_id := "customer"
var accent := Color("#b07a62")
var dimmed := false
var flip := false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)

func set_character(id: String, color: Color, is_dimmed: bool = false, is_flip: bool = false) -> void:
	character_id = id
	accent = color
	dimmed = is_dimmed
	flip = is_flip
	queue_redraw()

func _piece(points: Array, ink: Color) -> void:
	var path := PackedVector2Array()
	for i in range(0, points.size(), 2):
		path.append(Vector2(points[i],points[i+1]))
	draw_colored_polygon(path, ink)
	path.append(path[0])
	draw_polyline(path, ink, 1.2, true)

func _draw() -> void:
	var scale_factor := minf(size.x / 360.0, size.y / 410.0)
	var base := Vector2((size.x - 360 * scale_factor) * 0.5, size.y - 410 * scale_factor)
	if flip:
		base.x += 360 * scale_factor
	draw_set_transform(base, 0, Vector2(-scale_factor if flip else scale_factor, scale_factor))
	var server := character_id in ["lin", "fang", "leo", "chenyi", "laozheng", "liu"]
	var bun := character_id in ["lin","he","chenyi"]
	var bob := character_id in ["xiaotang","xiaomei","xiaozhou","fang","xiaoxu"]
	var cap := character_id in ["leo","laozheng","laoma","wang"]
	var elder := character_id in ["zhou","chen","laoma","qiangge","liu"]
	var hair := Color("#3d2a2a") if not elder else Color("#64524b")
	var skin := Color("#df9f72")
	var cloth := Color("#ffe2b8") if server else accent.lightened(0.17)
	var crease := cloth.lerp(Color("#7f4332"),0.38)
	var apron := accent.lerp(Color("#57221c"),0.66)
	var rim := Color("#ffdfa2")
	if bob:
		_piece([134,70,249,82,253,152,265,198,226,217,148,190,99,217,109,163],hair)
	if bun:
		draw_circle(Vector2(258,124),52,rim,true,-1,true)
		draw_circle(Vector2(259,125),51,hair,true,-1,true)
		draw_arc(Vector2(257,122),47,0.25,1.9,25,Color("#90604a"),1.4,true)
		draw_arc(Vector2(255,129),54,-1.3,-0.5,18,rim,1.4,true)
	_piece([140,139,210,121,211,171,223,201,185,296,134,222,150,197],skin.darkened(0.13))
	_piece([148,159,206,163,156,211,145,222], Color("#b47455"))
	# 逆光下的侧脸
	_piece([96,84,108,53,158,34,210,70,200,130,177,151,149,170,119,177,110,174,107,161,100,156,103,150,98,148,100,141,89,137,87,133,98,114,96,106],skin)
	draw_polyline(PackedVector2Array([Vector2(96,85),Vector2(98,114),Vector2(87,133),Vector2(89,137),Vector2(100,141),Vector2(99,149),Vector2(103,151),Vector2(101,157),Vector2(108,161),Vector2(111,175),Vector2(119,178),Vector2(148,171)]),rim,2,true)
	_piece([93,100,85,78,86,57,99,39,121,32,141,17,172,10,202,14,232,29,250,52,256,87,250,113,229,143,208,173,186,152,174,122,142,102,116,63,115,83,104,93,95,116],hair)
	draw_arc(Vector2(136,75),50,2.9,4.8,24,rim,2.3,true)
	draw_arc(Vector2(176,101),91,3.98,5.2,24,rim,1.7,true)
	if bun or bob:
		_piece([111,40,127,75,150,98,164,122,161,143,157,154,163,174,153,157,157,140,155,122,142,107,119,86],hair)
		draw_arc(Vector2(174,77),65,2.9,4.8,24,Color("#845340"),1.6,true)
	else:
		_piece([110,65,169,91,174,122,181,115,189,136,197,148,184,91],hair)
		draw_circle(Vector2(181,117),10,skin,true,-1,true)
	if cap:
		_piece([76,66,107,21,145,8,205,11,245,31,258,75,127,62,51,92,30,90],apron)
		_piece([38,88,116,55,239,68,119,66],accent)
	if character_id in ["chen","fang","zhou","he"]:
		draw_line(Vector2(91,102),Vector2(175,108),hair,3,true)
		draw_arc(Vector2(106,104),14,0,PI,15,hair,2,true)
	# 衣领和肩膀
	_piece([35,410,43,360,35,329,53,261,71,230,130,213,144,193,173,269,217,180,249,207,297,226,316,259,327,327,340,359,330,390,324,410],cloth)
	_piece([43,360,53,265,73,232,84,230,62,320,80,366],crease)
	_piece([223,188,238,226,162,322,179,267],crease)
	_piece([141,193,123,215,112,258,141,238,170,278],Color("#fff0d0"))
	_piece([218,181,181,261,219,231,248,243,244,205],Color("#fff1d4"))
	_piece([271,230,304,258,325,328,313,318,333,376,275,400,220,389,245,322],crease)
	_piece([279,228,303,255,318,322,285,298,305,343,253,322],cloth)
	_piece([42,358,128,375,202,410,57,410],crease)
	if server:
		_piece([79,410,110,308,120,238,131,232,124,314,200,325,242,207,261,213,227,319,218,410],apron)
		_piece([103,409,115,321,183,331,124,333],accent.darkened(0.22))
	_piece([86,410,108,384,185,370,246,377,292,367,301,410],skin.darkened(0.1))
	_piece([113,410,190,392,249,396,258,410],skin)
	draw_polyline(PackedVector2Array([Vector2(36,328),Vector2(54,259),Vector2(72,231),Vector2(127,213),Vector2(144,192)]),rim,3,true)
	if dimmed:
		modulate = Color("#968584")
