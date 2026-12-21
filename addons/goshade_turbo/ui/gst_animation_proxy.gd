@tool
class_name GSTAnimationProxy
extends RefCounted

## Native enums use integer indices. Bindings store strings and omit Off.
var layer: GSTLayer
var param_name: String


func _init(target: GSTLayer, param: String) -> void:
	layer = target
	param_name = param


func _choices(key: StringName) -> Array[String]:
	var options: Array[String] = []
	match key:
		&"source":
			options.append("")
			options.append_array(GSTAnimation.SOURCES)
		&"mapping":
			options.append_array(GSTAnimation.MAPPINGS)
			if layer.animation[param_name]["source"] == "mouse_position":
				options.append("proximity")
		&"waveform":
			options.append_array(GSTAnimation.WAVEFORMS)
	return options


func settings() -> Array[Dictionary]:
	var binding: Dictionary = layer.animation.get(param_name, {})
	var result: Array[Dictionary] = []
	for key: String in ["source", "mapping", "full_scale_speed", "sensitivity", "smoothing", "waveform", "speed", "phase", "amount", "reverse", "idle", "idle_speed", "idle_phase", "idle_amount", "idle_reverse"]:
		if key != "source" and not binding.has(key):
			continue
		if key.begins_with("idle_") and not binding["idle"]:
			continue
		var info: Dictionary = {"name": key, "type": TYPE_BOOL, "usage": PROPERTY_USAGE_EDITOR}
		var options: Array[String] = _choices(key)
		if not options.is_empty():
			var labels: PackedStringArray = []
			for option: String in options:
				labels.append("Off" if option.is_empty() else option.left(1).to_upper() + option.substr(1).replace("_", " "))
			info["type"] = TYPE_INT
			info["hint"] = PROPERTY_HINT_ENUM
			info["hint_string"] = ",".join(labels)
		elif GSTAnimation.RANGES.has(key):
			var bounds: Vector2 = GSTAnimation.RANGES[key]
			info["type"] = TYPE_FLOAT
			info["hint"] = PROPERTY_HINT_RANGE
			info["hint_string"] = "%s,%s,%s" % [bounds.x, bounds.y, "1" if key == "full_scale_speed" else "0.001"]
		result.append(info)
	return result


func _get_property_list() -> Array[Dictionary]:
	return settings() if layer != null else []


func _get(property: StringName) -> Variant:
	var binding: Dictionary = layer.animation.get(param_name, {})
	if property != &"source" and not binding.has(property):
		return null
	var options: Array[String] = _choices(property)
	if not options.is_empty():
		return options.find(binding.get(property, ""))
	return binding[property]


## Only slider gestures write live. Source changes replace the entire
## binding through GSTUndo so they never expose a partial configuration.
func _set(property: StringName, value: Variant) -> bool:
	if not GSTAnimation.RANGES.has(property):
		return false
	var changed: Dictionary = with_setting(property, value)
	if GSTAnimation.binding_error(layer, param_name, changed).is_empty():
		layer.animation[param_name] = changed
	return true


func with_setting(property: StringName, value: Variant) -> Dictionary:
	var binding: Dictionary = layer.animation.get(param_name, {}).duplicate()
	var options: Array[String] = _choices(property)
	if not options.is_empty():
		if value < 0 or value >= options.size():
			return binding
		if property == &"source":
			return GSTAnimation.defaults(layer, param_name, options[value])
		value = options[value]
	binding[String(property)] = value
	return binding


func can_clamp() -> bool:
	var param: Dictionary = layer.get_param_schema(param_name)
	var binding: Dictionary = layer.animation.get(param_name, {})
	if binding.is_empty() or GSTManifestEntry.is_cyclic(param):
		return false
	var bounds: Dictionary = GSTManifestEntry.param_range(param, layer.unit)
	var base: float = inverse_lerp(bounds.min, bounds.max, layer.get(param_name))
	var low: float = base
	var high: float = base
	if binding.has("sensitivity"):
		var signed_motion: float = binding.sensitivity
		if binding.get("mapping") == "proximity":
			low += minf(0, signed_motion)
			high += maxf(0, signed_motion)
		else:
			low -= absf(signed_motion)
			high += absf(signed_motion)
	var idle: bool = binding.get("idle", false)
	var amount: float = binding.idle_amount if idle else binding.get("amount", 0.0)
	if binding.source == "time" or idle:
		var speed: float = binding.idle_speed if idle else binding.speed
		if speed == 0.0:
			var phase: float = binding.idle_phase if idle else binding.phase
			amount *= fposmod(phase, 1.0) if binding.get("waveform") == "loop" else 0.5 - 0.5 * cos(TAU * phase)
			low += amount
			high += amount
			amount = 0.0
	return low + minf(0, amount) < -1e-7 or high + maxf(0, amount) > 1.0000001
