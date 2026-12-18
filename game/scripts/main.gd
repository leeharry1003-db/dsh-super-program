extends Control

const PALETTE_BG := Color("#f0e4d0")
const PALETTE_INK := Color("#2b2420")
const PALETTE_RED := Color("#c8553d")

func _ready() -> void:
	get_tree().root.size = Vector2i(1100, 760)
	var bg := ColorRect.new()
	bg.color = PALETTE_BG
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var title := Label.new()
	title.text = "这座城市的时薪"
	title.position = Vector2(0, 250)
	title.size = Vector2(1100, 100)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 64)
	title.add_theme_color_override("font_color", PALETTE_INK)
	add_child(title)
	var sub := Label.new()
	sub.text = "城市交流物语 · v0.1 骨架\nEnglish Speaking × City Life"
	sub.position = Vector2(0, 370)
	sub.size = Vector2(1100, 90)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 22)
	sub.add_theme_color_override("font_color", PALETTE_RED)
	add_child(sub)
	_maybe_screenshot()

func _maybe_screenshot() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--screenshot="):
			var path := arg.substr("--screenshot=".length())
			await get_tree().process_frame
			await get_tree().process_frame
			await RenderingServer.frame_post_draw
			var img := get_viewport().get_texture().get_image()
			img.save_png(path)
			print("SCREENSHOT_SAVED ", path)
			get_tree().quit()
