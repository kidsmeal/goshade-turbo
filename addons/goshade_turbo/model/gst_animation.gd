@tool
class_name GSTAnimation
extends RefCounted

const SOURCES: Array[String] = ["time", "mouse_position", "object_position", "object_rotation", "object_movement", "manual"]
const MAPPINGS: Array[String] = ["x", "y", "both"]
const WAVEFORMS: Array[String] = ["loop", "pulse"]
const RANGES: Dictionary = {
	"speed": Vector2(0, 4), "phase": Vector2(0, 1), "amount": Vector2(-1, 1),
	"idle_speed": Vector2(0, 4), "idle_phase": Vector2(0, 1), "idle_amount": Vector2(-1, 1),
	"sensitivity": Vector2(-2, 2), "smoothing": Vector2(0, 2), "full_scale_speed": Vector2(1, 10000),
}


## Wired-by: phase 4. Off and ineligible targets have no binding.
static func defaults(layer: GSTLayer, param_name: String, source: String) -> Dictionary:
	var param: Dictionary = layer.get_param_schema(StringName(param_name))
	if source not in SOURCES or not _target_error(param, layer.unit).is_empty():
		return {}
	var binding: Dictionary = _shape(source)
	if source == "time" and not GSTManifestEntry.is_cyclic(param):
		var bounds: Dictionary = GSTManifestEntry.param_range(param, layer.unit)
		var low: float = bounds["min"]
		var high: float = bounds["max"]
		var base: float = clampf(layer.params.get(param_name, bounds["default"]), low, high)
		var endpoint: float = high if high - base >= base - low else low
		binding["amount"] = (endpoint - base) / (high - low)
		binding["waveform"] = "pulse"
	return binding


static func _shape(source: String) -> Dictionary:
	if source == "time":
		return {"source": source, "speed": 0.5, "reverse": false, "phase": 0.0, "waveform": "loop", "amount": 1.0}
	if source == "manual":
		return {"source": source, "amount": 1.0}
	var binding: Dictionary = {
		"source": source, "sensitivity": 0.5, "smoothing": 0.0,
		"idle": false, "idle_speed": 0.5, "idle_phase": 0.0, "idle_amount": 1.0, "idle_reverse": false,
	}
	if source != "object_rotation":
		binding["mapping"] = "x"
	if source == "object_movement":
		binding["smoothing"] = 0.08
		binding["full_scale_speed"] = 500.0
	return binding


static func stack_error(stack: GSTStack) -> String:
	for layer: GSTLayer in stack.layers:
		for key: Variant in layer.animation:
			if not key is String:
				return "layer %s has a non-string animation param %s" % [layer.id, str(key)]
			var reason: String = binding_error(layer, key, layer.animation[key])
			if not reason.is_empty():
				return reason
	return ""


static func binding_error(layer: GSTLayer, param_name: String, binding: Variant) -> String:
	var prefix: String = "layer %s (%s) param %s: " % [layer.id, layer.entry, param_name]
	var reason: String = _target_error(layer.get_param_schema(StringName(param_name)), layer.unit)
	if not reason.is_empty():
		return prefix + reason
	if not binding is Dictionary or not binding.get("source") is String or binding["source"] not in SOURCES:
		return prefix + "Expected a binding with a known animation source."
	var source: String = binding["source"]
	var shape: Dictionary = _shape(source)
	for key: Variant in binding:
		if not key is String or not shape.has(key):
			return prefix + "Unknown animation setting %s." % str(key)
	for key: String in shape:
		if not binding.has(key):
			return prefix + "Missing animation setting %s." % key
		var value: Variant = binding[key]
		if RANGES.has(key):
			var limits: Vector2 = RANGES[key]
			if not _finite(value) or value < limits.x or value > limits.y:
				return prefix + "%s must be between %s and %s." % [key, limits.x, limits.y]
		elif typeof(value) != typeof(shape[key]):
			return prefix + "Invalid type for %s." % key
		elif key == "waveform" and value not in WAVEFORMS:
			return prefix + "Unknown waveform."
		elif key == "mapping" and value not in MAPPINGS and not (source == "mouse_position" and value == "proximity"):
			return prefix + "Unknown mapping for %s." % source
	return ""


static func _finite(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(float(value))


static func _target_error(param: Dictionary, unit: StringName) -> String:
	if param.is_empty():
		return "Unknown animation param."
	if param.get("type") not in ["float", "int"]:
		return "Only float and int params can animate."
	if not (unit == &"texel" and GSTManifestEntry.has_texel_range(param)) and not param.has_all(["min", "max", "default"]):
		return "Animation requires a bounded range."
	var bounds: Dictionary = GSTManifestEntry.param_range(param, unit)
	if not _finite(bounds["min"]) or not _finite(bounds["max"]) or not _finite(bounds["default"]):
		return "Animation requires finite bounds and a numeric default."
	if bounds["max"] <= bounds["min"]:
		return "Animation requires a positive range span."
	return ""
