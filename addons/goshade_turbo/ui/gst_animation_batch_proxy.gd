@tool
class_name GSTAnimationBatchProxy
extends RefCounted

var _rows: Array[GSTAnimationProxy]


func _init(rows: Array[GSTAnimationProxy]) -> void:
	_rows = rows.duplicate()


func settings() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if _rows.is_empty():
		return result
	var mixed_source: bool = is_mixed(&"source")
	for info: Dictionary in _rows[0].settings():
		if info.name == "source":
			info.hint_string = info.hint_string.trim_prefix("Off,")
		elif mixed_source or info.name in ["amount", "sensitivity"]:
			continue
		result.append(info)
	for index: int in range(1, _rows.size()):
		if result.size() == 1:
			break
		var available: Dictionary = {}
		for info: Dictionary in _rows[index].settings():
			available[info.name] = true
		result = result.filter(func(info: Dictionary) -> bool: return available.has(info.name))
	return result


func _get_property_list() -> Array[Dictionary]:
	return settings()


func _get(key: StringName) -> Variant:
	if _rows.is_empty():
		return null
	var value: Variant = _rows[0].get(key)
	return value - 1 if key == &"source" else value


func is_mixed(key: StringName) -> bool:
	for index: int in range(1, _rows.size()):
		if _rows[index].get(key) != _rows[0].get(key):
			return true
	return false


func label(key: String) -> String:
	return GSTAnimationControls.LABELS.get(key, key.left(1).to_upper() + key.substr(1).replace("_", " "))


func help(key: String) -> String:
	var description: String = GSTAnimationControls.HELP.get(key, label(key))
	if key == "mapping" and get(&"source") == GSTAnimation.SOURCES.find("mouse_position"):
		description += " Proximity peaks at the center and reaches zero at the edge."
	return description


func read_only_reason(key: StringName) -> String:
	for row: GSTAnimationProxy in _rows:
		if key == &"reverse" and row.layer.animation[row.param_name].waveform == "pulse":
			return GSTAnimationControls.PULSE_REASON
		if key == &"idle_reverse" and not GSTManifestEntry.is_cyclic(row.layer.get_param_schema(row.param_name)):
			return GSTAnimationControls.PULSE_REASON
	return ""


func with_setting(key: StringName, value: Variant) -> Array[Dictionary]:
	var changes: Array[Dictionary] = []
	if not settings().any(func(info: Dictionary) -> bool: return info.name == key) or not read_only_reason(key).is_empty():
		return changes
	for row: GSTAnimationProxy in _rows:
		var binding: Dictionary
		if key == &"source":
			if value < 0 or value >= GSTAnimation.SOURCES.size() or row.get(key) == value + 1:
				continue
			var previous: Dictionary = row.layer.animation[row.param_name]
			binding = row.with_setting(key, value + 1)
			var strength: String = "amount" if binding.has("amount") else "sensitivity"
			var bounds: Vector2 = GSTAnimation.RANGES[strength]
			binding[strength] = clampf(previous.get("amount", previous.get("sensitivity")), bounds.x, bounds.y)
		else:
			binding = row.with_setting(key, value)
		changes.append({"layer_id": row.layer.id, "param": row.param_name, "binding": binding})
	return changes
