class_name SaveSystem
extends RefCounted
## 3 槽 JSON 存档与设置存档，全部位于 user://。

const SAVE_DIR := "user://saves"
const SETTINGS_PATH := "user://settings.json"

static func _ensure_dir() -> void:
	var dir := DirAccess.open("user://")
	if dir == null:
		return
	if not dir.dir_exists("saves"):
		dir.make_dir("saves")

static func slot_path(slot: int) -> String:
	return "%s/slot_%d.json" % [SAVE_DIR, slot]

static func save_slot(slot: int, state: Dictionary) -> bool:
	_ensure_dir()
	var s := state.duplicate(true)
	s["slot"] = slot
	s["saved_at"] = Time.get_datetime_string_from_system()
	var f := FileAccess.open(slot_path(slot), FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(s, "\t"))
	f.close()
	return true

static func load_slot(slot: int) -> Dictionary:
	var path := slot_path(slot)
	if not FileAccess.file_exists(path):
		return {}
	var raw := FileAccess.get_file_as_string(path)
	var parsed = JSON.parse_string(raw)
	if parsed is Dictionary:
		return parsed
	return {}

static func slot_exists(slot: int) -> bool:
	return FileAccess.file_exists(slot_path(slot))

static func slot_info(slot: int) -> Dictionary:
	var d := load_slot(slot)
	if d.is_empty():
		return {"exists": false, "slot": slot}
	return {
		"exists": true, "slot": slot,
		"month": int(d.get("month", 1)), "day": int(d.get("day", 1)),
		"cash": int(d.get("cash", 0)), "difficulty": str(d.get("difficulty", "read")),
		"saved_at": str(d.get("saved_at", "")), "in_arrears": bool(d.get("in_arrears", false)),
		"ending": str(d.get("ending_id", "")),
	}

static func delete_slot(slot: int) -> void:
	var path := slot_path(slot)
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

static func save_settings(settings: Dictionary) -> bool:
	var f := FileAccess.open(SETTINGS_PATH, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(settings, "\t"))
	f.close()
	return true

static func load_settings() -> Dictionary:
	if not FileAccess.file_exists(SETTINGS_PATH):
		return {}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(SETTINGS_PATH))
	if parsed is Dictionary:
		return parsed
	return {}
