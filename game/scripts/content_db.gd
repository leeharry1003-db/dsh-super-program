class_name ContentDB
extends RefCounted
## 读取 res://data/*.json，全部离线。

static var _data: Dictionary = {}
static var _maps: Dictionary = {}

static func _ensure() -> void:
	if not _data.is_empty():
		return
	for name in ["config", "locations", "characters", "upgrades", "endings", "cards", "dialogue_packs", "phrases"]:
		var path := "res://data/%s.json" % name
		var raw := FileAccess.get_file_as_string(path)
		var parsed = JSON.parse_string(raw)
		if parsed == null:
			push_error("ContentDB: failed to parse %s" % path)
			parsed = {}
		_data[name] = parsed
	_maps["locations"] = {}
	for item in _data["locations"]:
		_maps["locations"][item["id"]] = item
	_maps["characters"] = {}
	for item in _data["characters"]:
		_maps["characters"][item["id"]] = item
	_maps["upgrades"] = {}
	for item in _data["upgrades"]:
		_maps["upgrades"][item["id"]] = item
	_maps["endings"] = {}
	for item in _data["endings"]:
		_maps["endings"][item["id"]] = item
	_maps["cards"] = {}
	for item in _data["cards"]:
		_maps["cards"][item["id"]] = item

static func config() -> Dictionary:
	_ensure()
	return _data["config"]

static func locations() -> Array:
	_ensure()
	return _data["locations"]

static func characters() -> Array:
	_ensure()
	return _data["characters"]

static func upgrades() -> Array:
	_ensure()
	return _data["upgrades"]

static func endings() -> Array:
	_ensure()
	return _data["endings"]

static func cards() -> Array:
	_ensure()
	return _data["cards"]

static func dialogue_packs() -> Array:
	_ensure()
	return _data["dialogue_packs"]

static func phrases() -> Dictionary:
	_ensure()
	return _data["phrases"]

static func location(id: String) -> Dictionary:
	_ensure()
	return _maps["locations"].get(id, {})

static func character(id: String) -> Dictionary:
	_ensure()
	return _maps["characters"].get(id, {})

static func upgrade(id: String) -> Dictionary:
	_ensure()
	return _maps["upgrades"].get(id, {})

static func ending(id: String) -> Dictionary:
	_ensure()
	return _maps["endings"].get(id, {})

static func card(id: String) -> Dictionary:
	_ensure()
	return _maps["cards"].get(id, {})

static func cards_for_venue(venue_id: String) -> Array:
	var out := []
	for c in cards():
		if c["venue"] == venue_id:
			out.append(c)
	out.sort_custom(func(a, b): return int(a.get("priority", 0)) > int(b.get("priority", 0)))
	return out

static func venue_manager(venue_id: String) -> String:
	match venue_id:
		"cafe": return "fang"
		"convenience": return "wang"
		"restaurant": return "chenyi"
		"bar": return "qiangge"
		"home": return "zhou"
		"park": return "lin"
		"library": return "xiaotang"
		"hospital": return "he"
		"cinema": return "xiaozhou"
		"market": return "liu"
		"bus_station": return "laoma"
		"community": return "xiaoxu"
	return ""
