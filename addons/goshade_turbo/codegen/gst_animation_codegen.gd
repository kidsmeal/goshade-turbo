@tool
class_name GSTAnimationCodegen
extends RefCounted

## Shader configuration excludes sampler settings and live inputs.
static func settings(binding: Dictionary) -> Array[String]:
	match binding["source"]:
		"time":
			return ["speed", "phase", "amount"]
		"manual":
			return ["amount"]
	if binding["idle"]:
		return ["sensitivity", "idle_speed", "idle_phase", "idle_amount"]
	return ["sensitivity"]


static func has_clock_or_scroll(stack: GSTStack) -> bool:
	for layer: GSTLayer in stack.layers:
		if layer.entry == "generative/clock" or (layer.coord != null and layer.coord.scroll != Vector2.ZERO):
			return true
	return false


static func uses_time(stack: GSTStack) -> bool:
	if has_clock_or_scroll(stack):
		return true
	for layer: GSTLayer in stack.layers:
		for binding: Dictionary in layer.animation.values():
			if binding["source"] == "time" or binding.get("idle", false):
				return true
	return false


static func seconds_function() -> Array[String]:
	var uniform_name: String = GSTUniformNames.ANIMATION_TIME
	return [
		"float %s() {" % GSTUniformNames.ANIMATION_SECONDS,
		"\treturn %s < 0.0 ? TIME : %s;" % [uniform_name, uniform_name],
		"}",
		"",
	]


static func uniform_lines(layer: GSTLayer, param_name: String) -> Array[String]:
	var binding: Dictionary = layer.animation[param_name]
	var lines: Array[String] = []
	if binding["source"] != "time":
		lines.append("uniform float %s : hint_range(%s, 1.0) = 0.0;" % [
			GSTUniformNames.animation_uniform(layer.id, param_name, "input"),
			"0.0" if binding["source"] == "manual" else "-1.0",
		])
	for setting: String in settings(binding):
		var limits: Vector2 = GSTAnimation.RANGES[setting]
		lines.append("uniform float %s : hint_range(%s, %s) = %s;" % [
			GSTUniformNames.animation_uniform(layer.id, param_name, setting),
			GSTCodegen._glsl_float(limits.x), GSTCodegen._glsl_float(limits.y),
			GSTCodegen._glsl_float(float(binding[setting])),
		])
	return lines


## Returns a float even for int parameters so the link sees the unrounded base.
static func animated_base(layer: GSTLayer, param: Dictionary, base: String, low: String, high: String) -> String:
	var cyclic: bool = GSTManifestEntry.is_cyclic(param)
	var displacement: String = _displacement(layer, param["name"], cyclic)
	var span: String = "(%s - %s)" % [high, low]
	var value: String = "%s + %s * (%s)" % [base, span, displacement]
	if cyclic:
		return "(%s + mod(%s - %s, %s))" % [low, value, low, span]
	return "clamp(%s, %s, %s)" % [value, low, high]


static func _displacement(layer: GSTLayer, param_name: String, cyclic: bool) -> String:
	var binding: Dictionary = layer.animation[param_name]
	if binding["source"] == "time":
		return _motion(layer.id, param_name, binding, cyclic, false)
	var sample: String = GSTUniformNames.animation_uniform(layer.id, param_name, "input")
	if binding["source"] == "manual":
		return "%s * %s" % [sample, GSTUniformNames.animation_uniform(layer.id, param_name, "amount")]
	var value: String = "%s * %s" % [sample, GSTUniformNames.animation_uniform(layer.id, param_name, "sensitivity")]
	if binding["idle"]:
		value += " + " + _motion(layer.id, param_name, binding, cyclic, true)
	return value


static func _motion(layer_id: StringName, param_name: String, binding: Dictionary, cyclic: bool, idle: bool) -> String:
	var prefix: String = "idle_" if idle else ""
	var phase: String = "(%s() * %s%s + %s)" % [
		GSTUniformNames.ANIMATION_SECONDS,
		GSTUniformNames.animation_uniform(layer_id, param_name, prefix + "speed"),
		" * -1.0" if binding[prefix + "reverse"] else "",
		GSTUniformNames.animation_uniform(layer_id, param_name, prefix + "phase"),
	]
	var pulse: bool = not cyclic if idle else binding["waveform"] == "pulse"
	if pulse:
		phase = "(0.5 - 0.5 * cos(TAU * %s))" % phase
	elif not cyclic:
		# Cyclic loops must scale the unwrapped phase before the final mod.
		phase = "fract(%s)" % phase
	return "%s * %s" % [phase, GSTUniformNames.animation_uniform(layer_id, param_name, prefix + "amount")]
