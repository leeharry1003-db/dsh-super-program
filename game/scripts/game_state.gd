class_name GameState
extends RefCounted
## 全局状态、经济、升级、日程、结局与存档容错都在这里。

var state: Dictionary = {}
var cfg: Dictionary = {}

func _init() -> void:
	cfg = ContentDB.config()
	state = default_state()

static func default_state() -> Dictionary:
	var c: Dictionary = ContentDB.config()
	var aff := {}
	for k in c.get("starting_affinity", {}).keys():
		aff[k] = int(c["starting_affinity"][k])
	var skill := {}
	for loc in ContentDB.locations():
		if loc.get("kind", "") == "work":
			skill[loc["id"]] = int(c.get("proficiency_start", 0))
	return {
		"version": 1,
		"month": 1,
		"day": 1,
		"abs_day": 1,
		"period": 0,
		"difficulty": "read",
		"cash": int(c.get("start_cash", 120)),
		"energy": int(c.get("start_energy", 100)),
		"energy_max": int(c.get("start_energy", 100)),
		"rent_due": int(c.get("rent_month1", 1500)),
		"in_arrears": false,
		"arrears_left": 0,
		"rent_paid": 0,
		"skill": skill,
		"affinity": aff,
		"flags": {},
		"consumed": {},
		"perks": {"fluency_bonus": 0.0, "coverage_penalty": 0.0},
		"owned": {},
		"played": {},
		"met": {},
		"contacts": {},
		"daily": {
			"income": 0, "orders": 0, "work_minutes": 0,
			"skill_gain": {}, "skill_gain_total": 0,
			"effects": [], "story_count": 0, "special_pack_used": false,
		},
		"day_work_venues": [],
		"pack_recent": [],
		"slot": 1,
		"settings": {"volume": 80, "mute": false, "vibration": true, "language": "zh", "text_speed": 45},
		"ending_id": "",
		"ending_priority": 0,
		"month_income": 0,
		"month_spent": 0,
		"total_earned": 0,
		"total_spent": 0,
		"month_history": [],
		"saved_at": "",
	}

# ------------------------------------------------------------ 序列化 / 容错
func from_save(d: Dictionary) -> void:
	cfg = ContentDB.config()
	state = default_state()
	if not (d is Dictionary):
		return
	state["month"] = clampi(int(d.get("month", 1)), 1, 2)
	state["day"] = maxi(1, int(d.get("day", 1)))
	state["abs_day"] = maxi(1, int(d.get("abs_day", state["day"])))
	state["period"] = clampi(int(d.get("period", 0)), 0, 3)
	var diff := str(d.get("difficulty", "read"))
	if not cfg.get("difficulties", {}).has(diff):
		diff = "read"
	state["difficulty"] = diff
	state["cash"] = int(d.get("cash", cfg.get("start_cash", 120)))
	state["energy"] = int(d.get("energy", cfg.get("start_energy", 100)))
	state["energy_max"] = int(d.get("energy_max", cfg.get("start_energy", 100)))
	state["rent_due"] = int(d.get("rent_due", cfg.get("rent_month1", 1500)))
	state["in_arrears"] = bool(d.get("in_arrears", false))
	state["arrears_left"] = maxi(0, int(d.get("arrears_left", 0)))
	state["rent_paid"] = int(d.get("rent_paid", 0))
	state["ending_id"] = str(d.get("ending_id", ""))
	state["ending_priority"] = int(d.get("ending_priority", 0))
	state["month_income"] = int(d.get("month_income", 0))
	state["month_spent"] = int(d.get("month_spent", 0))
	state["total_earned"] = int(d.get("total_earned", 0))
	state["total_spent"] = int(d.get("total_spent", 0))
	state["slot"] = int(d.get("slot", 1))
	state["saved_at"] = str(d.get("saved_at", ""))
	# affinity
	var saved_aff = d.get("affinity", {})
	if saved_aff is Dictionary:
		for k in saved_aff.keys():
			state["affinity"][str(k)] = clampi(int(saved_aff[k]), 0, 100)
	# skill
	var saved_skill = d.get("skill", {})
	if saved_skill is Dictionary:
		for k in saved_skill.keys():
			state["skill"][str(k)] = clampi(int(saved_skill[k]), 0, int(cfg.get("proficiency_max", 100)))
	# flags
	var saved_flags = d.get("flags", {})
	if saved_flags is Dictionary:
		for k in saved_flags.keys():
			state["flags"][str(k)] = bool(saved_flags[k])
	# consumed
	var saved_consumed = d.get("consumed", {})
	if saved_consumed is Dictionary:
		for k in saved_consumed.keys():
			state["consumed"][str(k)] = bool(saved_consumed[k])
	# perks
	var saved_perks = d.get("perks", {})
	if saved_perks is Dictionary:
		state["perks"]["fluency_bonus"] = float(saved_perks.get("fluency_bonus", 0.0))
		state["perks"]["coverage_penalty"] = float(saved_perks.get("coverage_penalty", 0.0))
	# owned
	var saved_owned = d.get("owned", {})
	if saved_owned is Dictionary:
		for id in saved_owned.keys():
			if ContentDB.upgrade(str(id)).is_empty():
				continue
			var src = saved_owned[id]
			if src is Dictionary:
				state["owned"][str(id)] = {
					"active": bool(src.get("active", false)),
					"state": str(src.get("state", "buyout")),
					"expires_month": int(src.get("expires_month", 0)),
				}
			elif bool(src):
				state["owned"][str(id)] = {"active": true, "state": "buyout", "expires_month": 0}
	# played
	var saved_played = d.get("played", {})
	if saved_played is Dictionary:
		for k in saved_played.keys():
			state["played"][str(k)] = int(saved_played[k])
	# met / contacts（旧档按已看过的场景补记接触过的人物）
	var saved_met = d.get("met", null)
	if saved_met is Dictionary:
		for k in saved_met.keys():
			if bool(saved_met[k]) and not ContentDB.character(str(k)).is_empty():
				state["met"][str(k)] = true
	var saved_contacts = d.get("contacts", {})
	if saved_contacts is Dictionary:
		for k in saved_contacts.keys():
			if not ContentDB.character(str(k)).is_empty():
				state["contacts"][str(k)] = maxi(0, int(saved_contacts[k]))
	if saved_met == null:
		for cid in state["played"].keys():
			var card := ContentDB.card(str(cid))
			if card.is_empty():
				continue
			for ch in contacted_characters(card):
				state["met"][ch] = true
				state["contacts"][ch] = maxi(int(state["contacts"].get(ch, 0)), 1)
	# daily
	var saved_daily = d.get("daily", {})
	if saved_daily is Dictionary:
		var dd: Dictionary = state["daily"]
		dd["income"] = int(saved_daily.get("income", 0))
		dd["orders"] = int(saved_daily.get("orders", 0))
		dd["work_minutes"] = int(saved_daily.get("work_minutes", 0))
		dd["story_count"] = int(saved_daily.get("story_count", 0))
		dd["skill_gain_total"] = int(saved_daily.get("skill_gain_total", 0))
		dd["special_pack_used"] = bool(saved_daily.get("special_pack_used", false))
		var sg = saved_daily.get("skill_gain", {})
		if sg is Dictionary:
			for k in sg.keys():
				dd["skill_gain"][str(k)] = int(sg[k])
		var ef = saved_daily.get("effects", [])
		if ef is Array:
			dd["effects"] = ef.duplicate()
	# arrays
	var saved_venues = d.get("day_work_venues", [])
	if saved_venues is Array:
		for v in saved_venues:
			if not state["day_work_venues"].has(str(v)):
				state["day_work_venues"].append(str(v))
	var recent = d.get("pack_recent", [])
	if recent is Array:
		for p in recent:
			if state["pack_recent"].size() < 8:
				state["pack_recent"].append(str(p))
	var hist = d.get("month_history", [])
	if hist is Array:
		state["month_history"] = hist.duplicate(true)
	var saved_settings = d.get("settings", {})
	if saved_settings is Dictionary:
		_merge_settings(saved_settings)
	_refresh_energy_max(false)
	state["energy"] = clampi(int(state["energy"]), 0, int(state["energy_max"]))

func _merge_settings(s: Dictionary) -> void:
	var st: Dictionary = state["settings"]
	st["volume"] = clampi(int(s.get("volume", st["volume"])), 0, 100)
	st["mute"] = bool(s.get("mute", st["mute"]))
	st["vibration"] = bool(s.get("vibration", st["vibration"]))
	var lang := str(s.get("language", st["language"]))
	st["language"] = "en" if lang == "en" else "zh"
	st["text_speed"] = clampi(int(s.get("text_speed", st.get("text_speed", 45))), 15, 90)
	Loc.set_lang(st["language"])

func load_settings(s: Dictionary) -> void:
	_merge_settings(s)
	Loc.set_lang(state["settings"]["language"])

func set_setting(key: String, value) -> void:
	state["settings"][key] = value
	if key == "language":
		state["settings"]["language"] = "en" if str(value) == "en" else "zh"
		Loc.set_lang(state["settings"]["language"])
	elif key == "volume":
		state["settings"]["volume"] = clampi(int(value), 0, 100)
	elif key == "mute" or key == "vibration":
		state["settings"][key] = bool(value)
	elif key == "text_speed":
		state["settings"]["text_speed"] = clampi(int(value), 15, 90)

func to_save() -> Dictionary:
	return state.duplicate(true)

# ------------------------------------------------------------ 时间 / 日程
func weekday() -> String:
	return "weekend" if ((int(state["day"]) - 1) % 7) >= 5 else "weekday"

func weekday_label() -> String:
	return Loc.t("weekend") if weekday() == "weekend" else Loc.t("weekday")

func period_id() -> int:
	return int(state["period"])

func period_name() -> String:
	var periods: Array = cfg.get("periods", [])
	var p := clampi(int(state["period"]), 0, 2)
	if periods.size() > p:
		return str(periods[p]["name_en"] if Loc.lang == "en" else periods[p]["name"])
	return ""

func period_name_for(p: int) -> String:
	var periods: Array = cfg.get("periods", [])
	if p >= 0 and p < periods.size():
		return str(periods[p]["name_en"] if Loc.lang == "en" else periods[p]["name"])
	return ""

func _condition_ok(cond) -> bool:
	if not (cond is Dictionary) or cond.is_empty():
		return true
	if cond.has("affinity"):
		for k in cond["affinity"].keys():
			if int(state["affinity"].get(k, 0)) < int(cond["affinity"][k]):
				return false
	if cond.has("day_min"):
		if int(state["day"]) < int(cond["day_min"]):
			return false
	return true

func get_present_characters(location_id: String, period: int = -1, day_type: String = "") -> Array:
	var p := int(state["period"]) if period < 0 else period
	var dt := weekday() if day_type == "" else day_type
	var out := []
	for c in ContentDB.characters():
		for s in c.get("schedule", []):
			if str(s.get("day_type", "")) == dt and int(s.get("period", -1)) == p and str(s.get("location", "")) == location_id:
				if _condition_ok(s.get("condition", {})):
					out.append(c["id"])
					break
	return out

func is_character_present(char_id: String, location_id: String) -> bool:
	return get_present_characters(location_id, int(state["period"]), weekday()).has(char_id)

func get_character_schedule_text(char_id: String) -> String:
	var c := ContentDB.character(char_id)
	if c.is_empty():
		return ""
	var present := []
	for loc in ContentDB.locations():
		if get_present_characters(loc["id"]).has(char_id):
			present.append(loc["name"] if Loc.lang == "zh" else loc["name_en"])
	return "、".join(present) if Loc.lang == "zh" else ", ".join(present)

# ------------------------------------------------------------ 效果 / 升级
func get_effects() -> Dictionary:
	var eff := {
		"radius_km": float(cfg.get("wheel_radius_start", 2.0)),
		"can_night": true, "has_night_transit": false, "any_night_true": false,
		"energy_max_bonus": 0, "energy_cost_mult": 1.0, "extra_free_retries": 0,
		"skip_chores": false, "skill_gain_mult": 1.0, "fluency_bonus": 0.0,
		"coverage_penalty": 0.0, "base_price_mult": {}, "extra_work_venues": 1,
		"monthly_fee": 0, "has_share": false, "monthly_dividend": 0.0,
		"active_ids": [], "has_share_any": false,
	}
	eff["fluency_bonus"] = float(state["perks"].get("fluency_bonus", 0.0))
	eff["coverage_penalty"] = float(state["perks"].get("coverage_penalty", 0.0))
	for id in state["owned"].keys():
		var entry = state["owned"][id]
		if not (entry is Dictionary):
			continue
		var up := ContentDB.upgrade(str(id))
		if up.is_empty():
			continue
		if str(id) == "cafe_share":
			eff["has_share_any"] = true
		if not bool(entry.get("active", false)):
			continue
		eff["active_ids"].append(str(id))
		var e: Dictionary = up.get("effects", {})
		if e.has("radius_km"):
			eff["radius_km"] = maxf(float(eff["radius_km"]), float(e["radius_km"]))
		if e.has("can_night"):
			eff["has_night_transit"] = true
			if bool(e["can_night"]):
				eff["any_night_true"] = true
		if e.has("energy_max_bonus"):
			eff["energy_max_bonus"] = int(eff["energy_max_bonus"]) + int(e["energy_max_bonus"])
		if e.has("energy_cost_mult"):
			eff["energy_cost_mult"] = float(eff["energy_cost_mult"]) * float(e["energy_cost_mult"])
		if e.has("extra_free_retries"):
			eff["extra_free_retries"] = int(eff["extra_free_retries"]) + int(e["extra_free_retries"])
		if e.has("skip_chores") and bool(e["skip_chores"]):
			eff["skip_chores"] = true
		if e.has("skill_gain_mult"):
			eff["skill_gain_mult"] = float(eff["skill_gain_mult"]) * float(e["skill_gain_mult"])
		if e.has("fluency_bonus"):
			eff["fluency_bonus"] = float(eff["fluency_bonus"]) + float(e["fluency_bonus"])
		if e.has("coverage_penalty"):
			eff["coverage_penalty"] = float(eff["coverage_penalty"]) + float(e["coverage_penalty"])
		if e.has("base_price_mult") and e["base_price_mult"] is Dictionary:
			for v in e["base_price_mult"].keys():
				eff["base_price_mult"][v] = float(eff["base_price_mult"].get(v, 1.0)) * float(e["base_price_mult"][v])
		if e.has("extra_work_venues"):
			eff["extra_work_venues"] = maxi(int(eff["extra_work_venues"]), int(e["extra_work_venues"]))
		if e.has("share") and bool(e["share"]):
			eff["has_share"] = true
			eff["monthly_dividend"] = float(e.get("monthly_dividend", 0.2))
		eff["monthly_fee"] = int(eff["monthly_fee"]) + int(up.get("monthly_fee", 0))
	if eff["has_night_transit"]:
		eff["can_night"] = eff["any_night_true"]
	else:
		eff["can_night"] = true
	return eff

func get_energy_max() -> int:
	var eff := get_effects()
	return int(cfg.get("start_energy", 100)) + int(eff["energy_max_bonus"])

func _refresh_energy_max(add_delta: bool) -> void:
	var old_max := int(state.get("energy_max", cfg.get("start_energy", 100)))
	var new_max := get_energy_max()
	if add_delta and new_max > old_max:
		state["energy"] = int(state["energy"]) + (new_max - old_max)
	state["energy_max"] = new_max
	state["energy"] = clampi(int(state["energy"]), 0, new_max)

func get_radius() -> float:
	return float(get_effects()["radius_km"])

func is_upgrade_active(id: String) -> bool:
	return state["owned"].has(id) and bool(state["owned"][id].get("active", false))

func is_upgrade_owned(id: String) -> bool:
	return state["owned"].has(id) or state["consumed"].has(id)

func _active_ids_by_slot(slot: String) -> Array:
	var out := []
	for id in state["owned"].keys():
		var entry = state["owned"][id]
		if not bool(entry.get("active", false)):
			continue
		var up := ContentDB.upgrade(str(id))
		if str(up.get("slot", "")) == slot:
			out.append(str(id))
	return out

func _excludes_owned(id: String) -> String:
	var up := ContentDB.upgrade(id)
	for ex in up.get("excludes", []):
		if state["owned"].has(str(ex)):
			return str(ex)
	return ""

func can_buy(id: String) -> Dictionary:
	var up := ContentDB.upgrade(id)
	if up.is_empty():
		return {"ok": false, "reason": "未知道具"}
	if state["owned"].has(id):
		return {"ok": false, "reason": Loc.t("owned")}
	if state["consumed"].has(id):
		return {"ok": false, "reason": Loc.t("consumed")}
	var unlock: Dictionary = up.get("unlock", {})
	if int(unlock.get("min_month", 1)) > int(state["month"]):
		return {"ok": false, "reason": "第 %d 个月解锁" % int(unlock["min_month"])}
	if int(unlock.get("min_day", 1)) > int(state["day"]):
		return {"ok": false, "reason": "第 %d 天解锁" % int(unlock["min_day"])}
	if unlock.has("affinity"):
		for ch in unlock["affinity"].keys():
			var need := int(unlock["affinity"][ch])
			var have := int(state["affinity"].get(ch, 0))
			if have < need:
				var cn := ContentDB.character(str(ch))
				return {"ok": false, "reason": "需要「%s」好感 ≥%d（当前 %d）" % [cn.get("name", ch), need, have]}
	if unlock.has("skill"):
		for v in unlock["skill"].keys():
			var need_s := int(unlock["skill"][v])
			var have_s := int(state["skill"].get(v, 0))
			if have_s < need_s:
				var loc := ContentDB.location(str(v))
				return {"ok": false, "reason": "需要「%s」熟练度 ≥%d（当前 %d）" % [loc.get("name", v), need_s, have_s]}
	for req in unlock.get("requires_consumed", []):
		if not state["consumed"].has(str(req)):
			var ru := ContentDB.upgrade(str(req))
			return {"ok": false, "reason": "需要先完成「%s」" % ru.get("name", req)}
	var price := int(up.get("price", 0))
	if int(state["cash"]) < price:
		return {"ok": false, "reason": "现金不足（还差 ¥%d）" % (price - int(state["cash"]))}
	var ex := _excludes_owned(id)
	if ex != "":
		var eu := ContentDB.upgrade(ex)
		return {"ok": false, "reason": "与「%s」互斥" % eu.get("name", ex)}
	var slot := str(up.get("slot", "none"))
	if slot == "identity":
		if _active_ids_by_slot("identity").size() >= 1:
			return {"ok": false, "reason": "身份栏已满（1/1），请先卸下当前身份"}
	elif slot == "gear":
		var active := _active_ids_by_slot("gear")
		var replace_count := 0
		if str(up.get("axis", "")) != "":
			for aid in active:
				if str(ContentDB.upgrade(aid).get("axis", "")) == str(up["axis"]):
					replace_count += 1
					break
		if active.size() - replace_count >= 3:
			return {"ok": false, "reason": "设备栏已满（3/3），请先卸下已有装备"}
	return {"ok": true, "reason": ""}

func buy_upgrade(id: String) -> Dictionary:
	var chk := can_buy(id)
	if not chk.get("ok", false):
		return chk
	var up := ContentDB.upgrade(id)
	var price := int(up.get("price", 0))
	state["cash"] = int(state["cash"]) - price
	state["total_spent"] = int(state["total_spent"]) + price
	state["month_spent"] = int(state["month_spent"]) + price
	if str(up.get("state", "")) == "consume" and str(up.get("slot", "none")) == "none":
		state["consumed"][id] = true
		_apply_consumed_effects(up)
		return {"ok": true, "message": "已购买并使用「%s」" % up.get("name", id)}
	var entry := {
		"active": false,
		"state": str(up.get("state", "buyout")),
		"expires_month": int(state["month"]) if str(up.get("state", "")) == "consume" else 0,
	}
	state["owned"][id] = entry
	if str(up.get("slot", "none")) == "gear":
		var axis := str(up.get("axis", ""))
		if axis != "":
			for aid in _active_ids_by_slot("gear"):
				if str(ContentDB.upgrade(aid).get("axis", "")) == axis:
					state["owned"][aid]["active"] = false
		entry["active"] = true
	elif str(up.get("slot", "none")) == "identity":
		entry["active"] = true
	if id == "cafe_share":
		state["flags"]["share_owned"] = true
		state["flags"]["share_interest"] = true
	_refresh_energy_max(true)
	return {"ok": true, "message": "已购买「%s」" % up.get("name", id)}

## 在杂货商店购买会占用 1 个时段；时段用完则不能再买。
func purchase_with_time(id: String) -> Dictionary:
	if int(state["period"]) > 2:
		return {"ok": false, "reason": "今天的时间用完了"}
	var res := buy_upgrade(id)
	if bool(res.get("ok", false)):
		var before := int(state["period"])
		state["period"] = before + 1
		record_daily_effect("杂货商店采购：占用 1 个时段（%s）" % period_name_for(before))
		res["period_before"] = before
		res["period_after"] = int(state["period"])
	return res

func _apply_consumed_effects(up: Dictionary) -> void:
	var e: Dictionary = up.get("effects", {})
	if e.has("fluency_bonus"):
		state["perks"]["fluency_bonus"] = float(state["perks"].get("fluency_bonus", 0.0)) + float(e["fluency_bonus"])
	if e.has("coverage_penalty"):
		state["perks"]["coverage_penalty"] = float(state["perks"].get("coverage_penalty", 0.0)) + float(e["coverage_penalty"])

func grant_upgrade(id: String) -> bool:
	if state["owned"].has(id) or state["consumed"].has(id):
		return false
	var up := ContentDB.upgrade(id)
	if up.is_empty():
		return false
	if str(up.get("slot", "none")) == "none":
		state["consumed"][id] = true
		_apply_consumed_effects(up)
		return true
	var entry := {
		"active": false,
		"state": str(up.get("state", "buyout")),
		"expires_month": int(state["month"]) if str(up.get("state", "")) == "consume" else 0,
	}
	state["owned"][id] = entry
	if str(up.get("slot", "")) == "identity":
		if _active_ids_by_slot("identity").is_empty():
			entry["active"] = true
	elif str(up.get("slot", "")) == "gear":
		entry["active"] = true
	if id == "cafe_share":
		state["flags"]["share_owned"] = true
		state["flags"]["share_interest"] = true
	_refresh_energy_max(true)
	return true

func toggle_equip(id: String) -> Dictionary:
	if not state["owned"].has(id):
		return {"ok": false, "reason": "未拥有"}
	var entry = state["owned"][id]
	var up := ContentDB.upgrade(id)
	if bool(entry.get("active", false)):
		entry["active"] = false
		_refresh_energy_max(false)
		return {"ok": true, "active": false}
	var slot := str(up.get("slot", "none"))
	if slot == "none":
		return {"ok": false, "reason": "该道具不可装备"}
	var ex := _excludes_owned(id)
	if ex != "" and state["owned"].has(ex):
		# 只在互斥项也处于激活状态时阻止；但正常购买流程不会让两者同时存在
		if bool(state["owned"][ex].get("active", false)):
			var eu := ContentDB.upgrade(ex)
			return {"ok": false, "reason": "与「%s」互斥" % eu.get("name", ex)}
	if slot == "identity":
		for aid in _active_ids_by_slot("identity"):
			if aid != id:
				return {"ok": false, "reason": "身份栏已满（1/1），请先卸下当前身份"}
	elif slot == "gear":
		var active := _active_ids_by_slot("gear")
		var axis := str(up.get("axis", ""))
		if axis != "":
			for aid in active.duplicate():
				if aid != id and str(ContentDB.upgrade(aid).get("axis", "")) == axis:
					state["owned"][aid]["active"] = false
					active.erase(aid)
		if active.size() >= 3:
			return {"ok": false, "reason": "设备栏已满（3/3），请先卸下已有装备"}
	entry["active"] = true
	_refresh_energy_max(true)
	return {"ok": true, "active": true}

func get_upgrade_state_label(id: String, active: bool) -> String:
	var up := ContentDB.upgrade(id)
	if state["consumed"].has(id):
		return Loc.t("consumed")
	if not state["owned"].has(id):
		return ""
	if active:
		return Loc.t("active")
	return Loc.t("inactive")

# ------------------------------------------------------------ 人物接触 / 玩家记录
func contacted_characters(card: Dictionary) -> Array:
	var out := []
	for ch in card.get("requires_present", []):
		var cid := str(ch)
		if not ContentDB.character(cid).is_empty() and not out.has(cid):
			out.append(cid)
	for b in card.get("beats", []):
		var speaker := str(b.get("speaker", ""))
		if speaker != "" and not ContentDB.character(speaker).is_empty() and not out.has(speaker):
			out.append(speaker)
	return out

func is_met(char_id: String) -> bool:
	return bool(state.get("met", {}).get(char_id, false))

func contacts_for(char_id: String) -> int:
	return int(state.get("contacts", {}).get(char_id, 0))

func _touch_contact(char_id: String) -> void:
	if ContentDB.character(char_id).is_empty():
		return
	if not (state.get("met", null) is Dictionary):
		state["met"] = {}
	if not (state.get("contacts", null) is Dictionary):
		state["contacts"] = {}
	state["met"][char_id] = true
	state["contacts"][char_id] = int(state["contacts"].get(char_id, 0)) + 1

func unlocked_notes(char_id: String) -> Array:
	var ch := ContentDB.character(char_id)
	if ch.is_empty():
		return []
	var notes: Array = ch.get("player_notes", [])
	var unlocked := mini(contacts_for(char_id), notes.size()) if is_met(char_id) else 0
	var out := []
	for i in range(notes.size()):
		var note: Dictionary = notes[i]
		out.append({
			"kind": str(note.get("kind", "said")),
			"zh": str(note.get("zh", "")),
			"en": str(note.get("en", "")),
			"unlocked": i < unlocked,
		})
	return out

# ------------------------------------------------------------ 地点 / 卡片
func _period_allowed(periods: Array, p: int) -> bool:
	for x in periods:
		if int(x) == p:
			return true
	return false

func get_venue_access(venue_id: String) -> Dictionary:
	var loc := ContentDB.location(venue_id)
	if loc.is_empty():
		return {"ok": false, "reason": "未知地点"}
	var periods: Array = loc.get("periods", [0, 1, 2])
	if not _period_allowed(periods, int(state["period"])):
		var names := []
		for p in periods:
			names.append(period_name_for(int(p)))
		return {"ok": false, "reason": "现在不营业（只在%s）" % " / ".join(names) if Loc.lang == "zh" else "Closed now (open: %s)" % " / ".join(names)}
	var eff := get_effects()
	if float(loc.get("distance", 0.0)) > float(eff["radius_km"]) + 0.0001:
		return {"ok": false, "reason": "%s（%.1f / %.1f km）" % [Loc.t("too_far"), float(loc.get("distance", 0.0)), float(eff["radius_km"])]}
	if bool(loc.get("night_only", false)) and not bool(eff["can_night"]):
		return {"ok": false, "reason": "末班车后去不了酒吧：需要能接夜班的交通工具"}
	if loc.has("requires_upgrade"):
		var req := str(loc["requires_upgrade"])
		if not is_upgrade_active(req):
			return {"ok": false, "reason": "需要健康证（商店购买或去医院办证并装备）"}
	return {"ok": true, "reason": ""}

func can_work_at(venue_id: String) -> Dictionary:
	var access := get_venue_access(venue_id)
	if not access.get("ok", false):
		return access
	var loc := ContentDB.location(venue_id)
	if str(loc.get("kind", "")) != "work":
		return {"ok": true, "reason": ""}
	if state["day_work_venues"].has(venue_id):
		return {"ok": true, "reason": ""}
	var eff := get_effects()
	if state["day_work_venues"].size() >= int(eff["extra_work_venues"]):
		if int(eff["extra_work_venues"]) <= 1:
			return {"ok": false, "reason": "今天已经在一家店打过工了（需要多店兼职合同才能跑两家）"}
		return {"ok": false, "reason": "今天已经跑了两家店了"}
	return {"ok": true, "reason": ""}

func get_card_availability(card: Dictionary) -> Dictionary:
	if card.is_empty():
		return {"ok": false, "reason": "未知场景"}
	var id := str(card["id"])
	var repeatable := bool(card.get("repeatable", false))
	if state["played"].has(id):
		if not repeatable:
			return {"ok": false, "reason": Loc.t("card_done")}
		var cd := int(card.get("cooldown", 0))
		if cd > 0 and int(state["abs_day"]) - int(state["played"][id]) < cd:
			return {"ok": false, "reason": Loc.t("cooldown")}
	if int(card.get("min_month", 1)) > int(state["month"]):
		return {"ok": false, "reason": "下个月开放"}
	if int(card.get("min_day", 1)) > int(state["day"]):
		return {"ok": false, "reason": "第 %d 天后开放" % int(card.get("min_day", 1))}
	var wd := str(card.get("weekday", "any"))
	if wd != "any" and wd != weekday():
		return {"ok": false, "reason": Loc.t("needs_present")}
	var periods: Array = card.get("periods", [])
	if not periods.is_empty() and not _period_allowed(periods, int(state["period"])):
		return {"ok": false, "reason": "当前时段不触发"}
	for f in card.get("requires_flags", []):
		if not bool(state["flags"].get(str(f), false)):
			return {"ok": false, "reason": "前置剧情未完成"}
	for f in card.get("forbids_flags", []):
		if bool(state["flags"].get(str(f), false)):
			return {"ok": false, "reason": "前置剧情已改变"}
	if card.has("requires_affinity"):
		for ch in card["requires_affinity"].keys():
			if int(state["affinity"].get(str(ch), 0)) < int(card["requires_affinity"][ch]):
				return {"ok": false, "reason": Loc.t("needs_present")}
	for u in card.get("requires_upgrade", []):
		if not is_upgrade_active(str(u)):
			var up := ContentDB.upgrade(str(u))
			return {"ok": false, "reason": "需要「%s」" % up.get("name", u)}
	for ch in card.get("requires_present", []):
		if not is_character_present(str(ch), str(card["venue"])):
			return {"ok": false, "reason": Loc.t("needs_present")}
	return {"ok": true, "reason": ""}

func get_available_cards(venue_id: String) -> Array:
	var out := []
	for c in ContentDB.cards_for_venue(venue_id):
		if get_card_availability(c).get("ok", false):
			out.append(c)
	return out

func energy_cost_for(card: Dictionary) -> int:
	if str(card.get("kind", "story")) == "work":
		var eff := get_effects()
		return maxi(0, int(round(float(cfg.get("energy_cost_per_order", 22)) * float(eff["energy_cost_mult"]))))
	return int(cfg.get("story_energy_cost", 4))

func record_daily_effect(text: String) -> void:
	var arr: Array = state["daily"]["effects"]
	if not arr.has(text):
		arr.append(text)

func pick_dialogue_pack(venue_id: String) -> Dictionary:
	var recent: Array = state["pack_recent"]
	var special_used := bool(state["daily"].get("special_pack_used", false))
	var candidates := []
	var fallback := []
	for p in ContentDB.dialogue_packs():
		if str(p.get("venue", "")) != venue_id:
			continue
		if int(p.get("min_day", 1)) > int(state["day"]):
			continue
		if recent.has(str(p["id"])):
			continue
		var pack_periods: Array = p.get("periods", [])
		if not pack_periods.is_empty() and not _period_allowed(pack_periods, int(state["period"])):
			continue
		var present_ok := true
		for ch in p.get("requires_present", []):
			if not is_character_present(str(ch), venue_id):
				present_ok = false
				break
		if not present_ok:
			continue
		var tag := str(p.get("tag", "regular"))
		var aff_char := str(p.get("affinity_char", ""))
		var aff := int(state["affinity"].get(aff_char, 0)) if aff_char != "" else 100
		var ok := true
		if tag == "regular" and aff < 15:
			ok = false
		elif tag == "low_aff" and aff >= 30:
			ok = false
		elif tag == "special":
			if int(state["day"]) < 7 or special_used or bool(state["in_arrears"]):
				ok = false
		if ok:
			candidates.append(p)
		if tag != "special":
			fallback.append(p)
	var chosen: Dictionary = {}
	if not candidates.is_empty():
		chosen = candidates[randi() % candidates.size()]
	elif not fallback.is_empty():
		chosen = fallback[randi() % fallback.size()]
	if chosen.is_empty():
		return {}
	recent.append(str(chosen["id"]))
	while recent.size() > 8:
		recent.pop_front()
	if str(chosen.get("tag", "")) == "special":
		state["daily"]["special_pack_used"] = true
	return chosen

func begin_card(card_id: String) -> Dictionary:
	var card := ContentDB.card(card_id)
	if card.is_empty():
		return {"ok": false, "reason": "未知场景"}
	var venue := str(card["venue"])
	var access := get_venue_access(venue)
	if not access.get("ok", false):
		return access
	var avail := get_card_availability(card)
	if not avail.get("ok", false):
		return avail
	var is_work := str(card.get("kind", "story")) == "work"
	if is_work:
		var cw := can_work_at(venue)
		if not cw.get("ok", false):
			return cw
	var cost := energy_cost_for(card)
	if int(state["energy"]) < cost:
		return {"ok": false, "reason": Loc.tf("no_energy", [cost])}
	var eff := get_effects()
	if is_work and float(eff["energy_cost_mult"]) < 0.999:
		var base_cost := int(cfg.get("energy_cost_per_order", 22))
		record_daily_effect("防滑工鞋：本单体力消耗 -%d" % (base_cost - cost))
	state["energy"] = int(state["energy"]) - cost
	var pack := pick_dialogue_pack(venue)
	for ch in contacted_characters(card):
		_touch_contact(ch)
	var pack_speaker := str(pack.get("speaker", ""))
	if pack_speaker != "" and not contacted_characters(card).has(pack_speaker):
		_touch_contact(pack_speaker)
	return {"ok": true, "card": card, "pack": pack, "energy_cost": cost, "is_story": not is_work}

# ------------------------------------------------------------ 判定 / 给钱 / 熟练度
func get_modifiers() -> Dictionary:
	var eff := get_effects()
	return {
		"gate": float(cfg.get("tier_thresholds", {}).get("gate", 0.45)),
		"clear": float(cfg.get("tier_thresholds", {}).get("clear", 0.85)),
		"basic": float(cfg.get("tier_thresholds", {}).get("basic", 0.60)),
		"fuzzy": float(cfg.get("tier_thresholds", {}).get("fuzzy", 0.40)),
		"fluency_bonus": float(eff["fluency_bonus"]),
		"coverage_penalty": float(eff["coverage_penalty"]),
	}

func proficiency_coef(skill_value: int) -> float:
	for tier in cfg.get("proficiency_tiers", []):
		if skill_value >= int(tier.get("min", 9999)):
			return float(tier.get("coef", 1.0))
	return 1.0

func get_proficiency_coef_for(venue_id: String) -> float:
	if str(state["difficulty"]) == "choice":
		return 1.0
	return proficiency_coef(int(state["skill"].get(venue_id, 0)))

func calc_beat_pay(venue_id: String, tier: String) -> int:
	var loc := ContentDB.location(venue_id)
	if loc.is_empty():
		return 0
	var ratio := float(cfg.get("tier_ratio", {}).get(tier, 0.0))
	if ratio <= 0.0:
		return 0
	var diff: Dictionary = cfg.get("difficulties", {}).get(str(state["difficulty"]), {})
	var dmul := float(diff.get("mult", 1.0))
	var base := float(loc.get("base_price", 0)) / float(cfg.get("beat_pay_divisor", 10.0))
	var prof := get_proficiency_coef_for(venue_id)
	var env := 1.0
	var eff := get_effects()
	if eff["base_price_mult"].has(venue_id):
		env *= float(eff["base_price_mult"][venue_id])
	if venue_id == "cafe":
		var fang_aff := int(state["affinity"].get("fang", 0))
		if fang_aff >= 60:
			env *= 1.10
		elif fang_aff < 20:
			env *= 0.90
	var val := base * dmul * ratio * prof * env
	var out := int(round(val))
	if out < 1 and val > 0.0:
		out = 1
	return out

func judge_answer(target_en: String, player_text: String) -> Dictionary:
	return Judge.judge_text(target_en, player_text, get_modifiers())

func judge_choice_answer(selected: String, target_en: String) -> Dictionary:
	return Judge.judge_choice(selected, target_en)

func award_beat(card_id: String, tier: String) -> Dictionary:
	var card := ContentDB.card(card_id)
	if card.is_empty():
		return {"pay": 0, "skill_gain": 0, "skill_capped": false}
	var is_work := str(card.get("kind", "story")) == "work"
	var pay := 0
	var skill_gain := 0
	var capped := false
	if is_work:
		pay = calc_beat_pay(str(card["venue"]), tier)
		if pay > 0:
			state["cash"] = int(state["cash"]) + pay
			state["total_earned"] = int(state["total_earned"]) + pay
			state["month_income"] = int(state["month_income"]) + pay
			state["daily"]["income"] = int(state["daily"]["income"]) + pay
		if str(state["difficulty"]) != "choice" and tier != "fail":
			var base_skill := int(cfg.get("tier_skill", {}).get(tier, 0))
			if base_skill <= 0:
				base_skill = Judge.tier_skill(tier)
			var mult := float(get_effects()["skill_gain_mult"])
			var gain := int(round(float(base_skill) * mult))
			if gain < 1 and base_skill > 0:
				gain = 1
			var daily_total := int(state["daily"].get("skill_gain_total", 0))
			var cap := int(cfg.get("daily_skill_cap", 12))
			if daily_total >= cap:
				capped = true
				gain = 0
			elif daily_total + gain > cap:
				gain = cap - daily_total
				capped = true
			if gain > 0:
				var venue := str(card["venue"])
				var max_skill := int(cfg.get("proficiency_max", 100))
				var old := int(state["skill"].get(venue, 0))
				var new_val := mini(max_skill, old + gain)
				state["skill"][venue] = new_val
				state["daily"]["skill_gain"][venue] = int(state["daily"]["skill_gain"].get(venue, 0)) + (new_val - old)
				state["daily"]["skill_gain_total"] = daily_total + (new_val - old)
				skill_gain = new_val - old
	return {"pay": pay, "skill_gain": skill_gain, "skill_capped": capped}

func apply_choice(card_id: String, option_index: int) -> Dictionary:
	var card := ContentDB.card(card_id)
	var choices: Array = card.get("choices", [])
	if choices.is_empty():
		return {}
	var choice0: Dictionary = choices[0]
	var options: Array = choice0.get("options", [])
	if option_index < 0 or option_index >= options.size():
		return {}
	var opt: Dictionary = options[option_index]
	for f in opt.get("flags", []):
		state["flags"][str(f)] = true
	var contacted := contacted_characters(card)
	for ch in opt.get("affinity", {}).keys():
		var cid := str(ch)
		if not contacted.has(cid):
			continue
		add_affinity(cid, int(opt["affinity"][ch]))
	if opt.has("cash") and int(opt["cash"]) != 0:
		var cval := int(opt["cash"])
		state["cash"] = int(state["cash"]) + cval
		if cval > 0:
			state["month_income"] = int(state["month_income"]) + cval
			state["total_earned"] = int(state["total_earned"]) + cval
	return opt

func add_affinity(char_id: String, amount: int) -> void:
	state["affinity"][char_id] = clampi(int(state["affinity"].get(char_id, 0)) + amount, 0, 100)

func complete_card(card_id: String) -> Dictionary:
	var card := ContentDB.card(card_id)
	if card.is_empty():
		return {}
	var rw: Dictionary = card.get("reward", {})
	var venue := str(card["venue"])
	state["played"][card_id] = int(state["abs_day"])
	var gains := {"affinity": {}, "flags": [], "cash_bonus": 0, "energy": 0, "grants": []}
	if str(card.get("kind", "story")) == "work":
		if not state["day_work_venues"].has(venue):
			state["day_work_venues"].append(venue)
		state["daily"]["orders"] = int(state["daily"]["orders"]) + 1
		state["daily"]["work_minutes"] = int(state["daily"]["work_minutes"]) + 30
	else:
		state["daily"]["story_count"] = int(state["daily"]["story_count"]) + 1
	var contacted := contacted_characters(card)
	for ch in contacted:
		if not is_met(str(ch)):
			_touch_contact(str(ch))
	for ch in rw.get("affinity", {}).keys():
		var cid := str(ch)
		if not contacted.has(cid):
			continue
		var delta := int(rw["affinity"][ch])
		add_affinity(cid, delta)
		gains["affinity"][cid] = delta
	for f in rw.get("flags", []):
		state["flags"][str(f)] = true
		gains["flags"].append(str(f))
	if int(rw.get("cash_bonus", 0)) != 0:
		var cb := int(rw["cash_bonus"])
		state["cash"] = int(state["cash"]) + cb
		state["total_earned"] = int(state["total_earned"]) + cb
		state["month_income"] = int(state["month_income"]) + cb
		state["daily"]["income"] = int(state["daily"]["income"]) + cb
		gains["cash_bonus"] = cb
	if int(rw.get("energy", 0)) != 0:
		var maxe := get_energy_max()
		state["energy"] = clampi(int(state["energy"]) + int(rw["energy"]), 0, maxe)
		gains["energy"] = int(rw["energy"])
	for g in rw.get("grants_upgrade", []):
		if grant_upgrade(str(g)):
			gains["grants"].append(str(g))
	return gains

# ------------------------------------------------------------ 日结 / 房租 / 结局
func _reset_daily() -> void:
	state["daily"] = {
		"income": 0, "orders": 0, "work_minutes": 0,
		"skill_gain": {}, "skill_gain_total": 0,
		"effects": [], "story_count": 0, "special_pack_used": false,
	}

func get_daily_report() -> Dictionary:
	var income := int(state["daily"].get("income", 0))
	var orders := int(state["daily"].get("orders", 0))
	var minutes := int(state["daily"].get("work_minutes", 0))
	var hourly := 0
	if minutes > 0:
		hourly = int(round(float(income) / (float(minutes) / 60.0)))
	return {
		"day": int(state["day"]), "month": int(state["month"]),
		"income": income, "orders": orders, "work_minutes": minutes,
		"hourly": hourly, "story_count": int(state["daily"].get("story_count", 0)),
		"skill_gain": state["daily"].get("skill_gain", {}).duplicate(true),
		"effects": state["daily"].get("effects", []).duplicate(),
		"skill_gain_total": int(state["daily"].get("skill_gain_total", 0)),
	}

func _advance_day_internal() -> void:
	state["day"] = int(state["day"]) + 1
	state["abs_day"] = int(state["abs_day"]) + 1
	state["period"] = 0
	state["day_work_venues"] = []
	_reset_daily()
	state["energy"] = get_energy_max()

func end_day_advance() -> Dictionary:
	if bool(state["in_arrears"]):
		if int(state["cash"]) >= int(state["rent_due"]):
			return {"mode": "rent"}
		state["arrears_left"] = int(state["arrears_left"]) - 1
		if int(state["arrears_left"]) <= 0:
			var be := ContentDB.ending("bankrupt")
			state["ending_id"] = "bankrupt"
			state["ending_priority"] = int(be.get("priority", 60))
			return {"mode": "bankrupt", "ending": be}
		_advance_day_internal()
		return {"mode": "next_day", "in_arrears": true, "arrears_left": int(state["arrears_left"])}
	if int(state["day"]) >= 30:
		return {"mode": "rent"}
	_advance_day_internal()
	return {"mode": "next_day"}

func get_rent_buffer_days() -> int:
	var aff := int(state["affinity"].get("zhou", 0))
	if aff >= int(cfg.get("rent_buffer_high_affinity", 60)):
		return 7
	if aff >= int(cfg.get("rent_buffer_mid_affinity", 30)):
		return 3
	return 0

func enter_arrears(buffer_days: int) -> void:
	state["in_arrears"] = true
	state["arrears_left"] = maxi(0, buffer_days)
	state["day"] = int(state["day"]) + 1
	state["abs_day"] = int(state["abs_day"]) + 1
	state["period"] = 0
	state["day_work_venues"] = []
	_reset_daily()
	state["energy"] = get_energy_max()

func attempt_rent() -> Dictionary:
	var rent := int(state["rent_due"])
	if int(state["cash"]) >= rent:
		state["cash"] = int(state["cash"]) - rent
		state["total_spent"] = int(state["total_spent"]) + rent
		state["month_spent"] = int(state["month_spent"]) + rent
		state["rent_paid"] = rent
		state["in_arrears"] = false
		state["arrears_left"] = 0
		var eff := get_effects()
		var dividend := 0
		if bool(eff["has_share"]):
			dividend = int(round(float(cfg.get("share_dividend_base", 1200)) * float(eff["monthly_dividend"])))
			state["cash"] = int(state["cash"]) + dividend
			state["total_earned"] = int(state["total_earned"]) + dividend
			state["month_income"] = int(state["month_income"]) + dividend
		var fees := 0
		var lapsed := []
		for id in state["owned"].keys():
			var entry = state["owned"][id]
			if not bool(entry.get("active", false)):
				continue
			var up := ContentDB.upgrade(str(id))
			var fee := int(up.get("monthly_fee", 0))
			if fee <= 0:
				continue
			if int(state["cash"]) >= fee:
				state["cash"] = int(state["cash"]) - fee
				state["total_spent"] = int(state["total_spent"]) + fee
				state["month_spent"] = int(state["month_spent"]) + fee
				fees += fee
			else:
				entry["active"] = false
				lapsed.append(str(up.get("name", id)))
		_refresh_energy_max(false)
		var ending := evaluate_ending()
		state["ending_id"] = str(ending.get("id", "ordinary"))
		state["ending_priority"] = int(ending.get("priority", 0))
		var report := {
			"month": int(state["month"]), "rent_paid": rent, "dividend": dividend,
			"fees": fees, "lapsed": lapsed, "cash_left": int(state["cash"]),
			"month_income": int(state["month_income"]), "month_spent": int(state["month_spent"]),
			"ending": ending,
		}
		state["month_history"].append(report.duplicate(true))
		return {"paid": true, "report": report, "ending": ending}
	var shortfall := rent - int(state["cash"])
	var buffer := get_rent_buffer_days()
	if not bool(state["in_arrears"]):
		if buffer > 0:
			return {"paid": false, "shortfall": shortfall, "buffer": buffer, "can_grace": true, "bankrupt": false}
		var be := ContentDB.ending("bankrupt")
		state["ending_id"] = "bankrupt"
		state["ending_priority"] = int(be.get("priority", 60))
		return {"paid": false, "shortfall": shortfall, "buffer": 0, "can_grace": false, "bankrupt": true, "ending": be}
	return {"paid": false, "shortfall": shortfall, "buffer": int(state["arrears_left"]), "can_grace": false, "bankrupt": true, "ending": ContentDB.ending("bankrupt")}

func start_next_month() -> Dictionary:
	var expired := []
	for id in state["owned"].keys():
		var entry = state["owned"][id]
		var up := ContentDB.upgrade(str(id))
		if str(up.get("state", "")) == "consume" and str(up.get("slot", "")) != "none":
			if int(entry.get("expires_month", 0)) < 2:
				expired.append(str(up.get("name", id)))
				state["owned"].erase(id)
	state["month"] = 2
	state["day"] = 1
	state["abs_day"] = int(state["abs_day"]) + 1
	state["period"] = 0
	state["in_arrears"] = false
	state["arrears_left"] = 0
	state["rent_due"] = int(cfg.get("rent_month2", 1800))
	state["rent_paid"] = 0
	state["ending_id"] = ""
	state["ending_priority"] = 0
	state["month_income"] = 0
	state["month_spent"] = 0
	state["day_work_venues"] = []
	_reset_daily()
	_refresh_energy_max(false)
	state["energy"] = get_energy_max()
	var share_addon := false
	if state["owned"].has("cafe_share") and not bool(state["flags"].get("share_exited", false)):
		share_addon = true
	return {"share_addon": share_addon, "expired": expired, "month": 2}

func resolve_share_addon(pay_share: bool) -> Dictionary:
	if not state["owned"].has("cafe_share"):
		return {"ok": true, "paid": false, "message": "已没有份额"}
	if pay_share:
		var cost := int(cfg.get("share_addon", 500))
		if int(state["cash"]) < cost:
			return {"ok": false, "reason": "现金不足，还差 ¥%d" % (cost - int(state["cash"]))}
		state["cash"] = int(state["cash"]) - cost
		state["total_spent"] = int(state["total_spent"]) + cost
		state["month_spent"] = int(state["month_spent"]) + cost
		state["flags"]["share_extra_paid"] = true
		return {"ok": true, "paid": true, "message": "已追加 ¥%d，份额保住" % cost}
	state["owned"].erase("cafe_share")
	state["flags"]["share_exited"] = true
	state["flags"]["share_owned"] = false
	return {"ok": true, "paid": false, "message": "已退出咖啡店份额"}

func _ending_cond_ok(cond: Dictionary) -> bool:
	if cond.is_empty():
		return true
	if cond.has("month_min") and int(state["month"]) < int(cond["month_min"]):
		return false
	if cond.has("month_max") and int(state["month"]) > int(cond["month_max"]):
		return false
	if cond.has("flags_all"):
		for f in cond["flags_all"]:
			if not bool(state["flags"].get(str(f), false)):
				return false
	if cond.has("flags_any"):
		var any_ok := false
		for f in cond["flags_any"]:
			if bool(state["flags"].get(str(f), false)):
				any_ok = true
				break
		if not any_ok:
			return false
	if cond.has("flags_none"):
		for f in cond["flags_none"]:
			if bool(state["flags"].get(str(f), false)):
				return false
	if cond.has("min_affinity"):
		for ch in cond["min_affinity"].keys():
			if int(state["affinity"].get(str(ch), 0)) < int(cond["min_affinity"][ch]):
				return false
	if cond.has("min_skill"):
		for v in cond["min_skill"].keys():
			if int(state["skill"].get(str(v), 0)) < int(cond["min_skill"][v]):
				return false
	if cond.has("owned_any"):
		var owns := false
		for id in cond["owned_any"]:
			if state["owned"].has(str(id)):
				owns = true
				break
		if not owns:
			return false
	if cond.has("consumed_all"):
		for id in cond["consumed_all"]:
			if not state["consumed"].has(str(id)):
				return false
	if cond.has("max_cash"):
		if int(state["cash"]) > int(cond["max_cash"]):
			return false
	if cond.has("min_line_flags"):
		var count := 0
		for f in cond.get("line_flags", []):
			if bool(state["flags"].get(str(f), false)):
				count += 1
		if count < int(cond["min_line_flags"]):
			return false
	return true

func evaluate_ending() -> Dictionary:
	var sorted := ContentDB.endings().duplicate()
	sorted.sort_custom(func(a, b): return int(a.get("priority", 0)) > int(b.get("priority", 0)))
	for e in sorted:
		if str(e.get("id", "")) == "bankrupt":
			continue
		if _ending_cond_ok(e.get("condition", {})):
			return e
	return ContentDB.ending("ordinary")

func get_skill_tier_label(skill_value: int) -> String:
	for t in cfg.get("proficiency_tiers", []):
		if skill_value >= int(t.get("min", 9999)):
			return "×%.2f" % float(t.get("coef", 1.0))
	return "×1.00"

func get_next_skill_threshold(skill_value: int) -> int:
	var next := -1
	for t in cfg.get("proficiency_tiers", []):
		var m := int(t.get("min", 9999))
		if m > skill_value and (next == -1 or m < next):
			next = m
	return next

func format_money(v) -> String:
	return "¥%d" % int(v)

func get_energy_cost_preview(card: Dictionary) -> int:
	return energy_cost_for(card)
