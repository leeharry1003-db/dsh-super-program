extends SceneTree
## 布局体检：检查各屏幕可见控件是否超出 1100×760 视口（滚动区域内部除外）。

var main
var problems := 0

func _init() -> void:
	call_deferred("_run")

func _collect(node: Node, out: Array) -> void:
	for c in node.get_children():
		if c is Control:
			out.append(c)
		_collect(c, out)

func _inside_scroll(node: Node) -> bool:
	var p = node.get_parent()
	while p != null:
		if p is ScrollContainer:
			return true
		p = p.get_parent()
	return false

func audit(name: String) -> void:
	var controls: Array = []
	_collect(main.screen_root, controls)
	var bad := []
	for c in controls:
		if not c.is_visible_in_tree():
			continue
		if c.name == "VenueTitle" and c is Label and c.size.x < 280:
			bad.append("Narrow venue title: %s %s" % [c.text, c.size])
		if _inside_scroll(c):
			continue
		var r: Rect2 = c.get_global_rect()
		if r.size.x <= 0.0 or r.size.y <= 0.0:
			continue
		if r.position.x < -2.0 or r.position.y < -2.0 or r.end.x > 1102.0 or r.end.y > 762.0:
			var label := ""
			if c is Label: label = " label=" + str(c.text).substr(0, 28)
			elif c is Button: label = " button=" + str(c.text).substr(0, 28)
			elif c is PanelContainer: label = " panel"
			elif c is LineEdit: label = " lineedit"
			bad.append("%s %s rect=%s%s" % [c.get_class(), c.name, str(r), label])
	if bad.is_empty():
		print("AUDIT OK ", name)
	else:
		problems += bad.size()
		print("AUDIT ISSUES ", name, " count=", bad.size())
		for b in bad.slice(0, 12):
			print("   ", b)

func _run() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	audit("title")
	main.show_slots("new"); await process_frame; audit("slots-new")
	main._start_new_game(1); await process_frame; audit("difficulty")
	main._demo_prepare("read", 4, 1, 388)
	main.state.state["owned"]["bus_card"] = {"active": true, "state": "rent", "expires_month": 0}
	main.show_hub(); await process_frame; audit("hub")
	main.show_map(); await process_frame; audit("map")
	main.state.state["day"] = 6; main.state.state["period"] = 1; main.state.state["affinity"]["lin"] = 45; main.state.state["affinity"]["alan"] = 35
	main.show_map(); await process_frame; audit("map-weekend")
	main.show_venue("cafe"); await process_frame; audit("venue-cafe")
	main.show_venue("park"); await process_frame; audit("venue-park")
	main.show_shop(); await process_frame; audit("shop")
	main.show_characters(); await process_frame; audit("characters")
	main.show_settings("hub"); await process_frame; audit("settings")
	main._demo_prepare("read", 4, 3, 388)
	main.state.state["daily"] = {"income": 108, "orders": 3, "work_minutes": 90, "skill_gain": {"cafe": 6}, "skill_gain_total": 6, "effects": ["点单速记板：本单自动跳过 1 个杂务拍", "防滑工鞋：本单体力消耗 -3"], "story_count": 0, "special_pack_used": false}
	main.show_daily(); await process_frame; audit("daily")
	main._demo_prepare("read", 30, 3, 1230); main.state.state["affinity"]["zhou"] = 40; main.state.state["rent_due"] = 1500
	main.show_rent(); await process_frame; audit("rent")
	main._demo_prepare("read", 30, 3, 520); main.state.state["flags"]["lin_stayed"] = true; main.state.state["month_income"] = 1980; main.state.state["month_spent"] = 1740
	var e: Dictionary = main.state.evaluate_ending(); main.show_ending(e, main._demo_ending_report(), false); await process_frame; audit("ending")
	main._demo_prepare("read", 1, 0, 120); main.state.state["energy"] = 100; main._start_card("cafe_m01"); await process_frame; audit("scene-first")
	main._demo_advance_to_say(); await process_frame; audit("scene-say")
	main._activate_input_mode(); await process_frame; audit("scene-say-input")
	main._on_say_submit(str(main.scene["beats"][int(main.scene["idx"])]["target_en"])); await process_frame; audit("scene-judged")
	main._demo_prepare("choice", 1, 0, 120); main.state.state["energy"] = 100; main._start_card("cafe_m01"); main._demo_advance_to_say(); await process_frame; audit("scene-choice")
	main._on_say_option(str(main.scene["beats"][int(main.scene["idx"])]["target_en"])); await process_frame; audit("scene-choice-judged")
	main._demo_prepare("read", 1, 0, 120); main.state.state["energy"] = 100; main._start_card("cafe_m01"); await _beat_loop_for_audit(); audit("single-result")
	main._demo_prepare("read", 14, 1, 420); main.state.state["affinity"]["lin"] = 45; main._start_card("park_a03"); main._demo_advance_to_say()
	var guard3 := 0
	while main.current_screen == "scene" and guard3 < 30 and not main.scene.is_empty() and int(main.scene["idx"]) < main.scene["beats"].size():
		guard3 += 1
		if not bool(main.scene["beat_locked"]):
			main._on_say_submit(str(main.scene["beats"][int(main.scene["idx"])]["target_en"]))
		else:
			main._scene_advance()
		await process_frame
	main._scene_advance(); await process_frame; audit("scene-story-choice")
	main._on_story_choice(0); await process_frame; audit("scene-story-choice-done")
	main._demo_prepare("read", 1, 0, 120); main.state.state["affinity"]["fang"] = 55; main.state.state["skill"]["cafe"] = 35; main.state.state["owned"]["cafe_share"] = {"active": true, "state": "buyout", "expires_month": 0}
	main.show_share_addon({}); await process_frame; audit("share-addon")
	Loc.set_lang("en")
	main.show_title(); await process_frame; audit("title-en")
	main.show_settings(); await process_frame; audit("settings-en")
	main.show_difficulty(); await process_frame; audit("difficulty-en")
	main._demo_prepare("read", 15, 1, 1240)
	main.show_shop(); await process_frame; audit("shop-en")
	main.show_map(); await process_frame; audit("map-en")
	main.show_characters(); await process_frame; audit("characters-en")
	main.show_venue("cafe"); await process_frame; audit("venue-en")
	Loc.set_lang("zh")
	main._demo_prepare("memorize",1,0,120)
	main._start_card("cafe_m01")
	main._demo_advance_to_say()
	main._activate_input_mode()
	await process_frame
	audit("scene-memorize")
	main.scene["use_keyboard"] = true
	main.show_scene(false)
	await process_frame
	audit("scene-typed")
	print("LAYOUT_AUDIT_TOTAL_ISSUES=", problems)
	main.queue_free()
	await process_frame
	# Give the audio mixer time to release queued click playbacks after teardown.
	await create_timer(0.25).timeout
	quit(0 if problems == 0 else 1)

func _beat_loop_for_audit() -> void:
	var safety := 0
	while main.current_screen == "scene" and safety < 25:
		safety += 1
		var sc: Dictionary = main.scene
		if sc.is_empty():
			break
		var beats: Array = sc["beats"]
		var idx := int(sc["idx"])
		if idx >= beats.size():
			main._on_story_choice(0)
			await process_frame
			main._finish_scene_card()
			await process_frame
			break
		var beat: Dictionary = beats[idx]
		if str(beat.get("type", "")) == "say" and not bool(sc["beat_locked"]):
			main._on_say_submit(str(beat["target_en"]))
		else:
			main._scene_advance()
		await process_frame
