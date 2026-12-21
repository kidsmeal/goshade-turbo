@tool
class_name GSTPreviewAnimation
extends RefCounted

## Session state for one preview material. Only the active document advances.
const TEMPLATE: Script = preload("res://addons/goshade_turbo/runtime/gst_animation_template.gd")

var interacting: bool = false:
	set(value):
		if value != interacting:
			reset_transform()
		interacting = value
var paused: bool = false:
	set(value):
		if paused != value:
			history.clear()
		paused = value
var seconds: float = 0.0
var translation: Vector2 = Vector2.ZERO
var angle: float = 0.0
var history: Dictionary = {}
var manual: Dictionary = {}
var manual_labels: Dictionary = {}
var uses_time: bool = false
var engine_motion: bool = false
var _table: Dictionary = {}
var _samples: Dictionary = {}


func reset_transform() -> void:
	translation = Vector2.ZERO
	angle = 0.0
	history.clear()


func configure(stack: GSTStack) -> void:
	uses_time = GSTAnimationCodegen.uses_time(stack)
	engine_motion = false
	var table: Dictionary = {}
	var sliders: Dictionary = {}
	manual_labels.clear()
	for layer: GSTLayer in stack.layers:
		if layer.entry == "generative/clock" or (layer.coord != null and layer.coord.scroll != Vector2.ZERO):
			engine_motion = true
		for param: String in layer.animation:
			var binding: Dictionary = layer.animation[param]
			var key: String = GSTUniformNames.animation_uniform(layer.id, param, "input")
			if binding.source == "manual":
				sliders[key] = manual.get(key, 0.0)
				manual_labels[key] = "%s (l%s)" % [layer.get_param_schema(param).label, layer.id]
			elif binding.source != "time":
				table[key] = binding
	manual = sliders
	if not uses_time:
		paused = false
		seconds = 0.0
	if table != _table:
		_table = table.duplicate(true)
		history.clear()
		_samples.clear()
	if not uses_time and manual.is_empty() and _table.is_empty():
		interacting = false


func update(target: Control, material: ShaderMaterial, delta: float, pointer: Vector2 = Vector2.INF) -> void:
	if uses_time:
		if not paused:
			seconds += delta
		material.set_shader_parameter(GSTUniformNames.ANIMATION_TIME, seconds)
	if not _table.is_empty():
		_samples = TEMPLATE.sample(target, _table, history, delta, pointer) if interacting else {}
		for key: String in _table:
			material.set_shader_parameter(key, _samples.get(key, 0.0))
	for key: String in manual:
		material.set_shader_parameter(key, manual[key] if interacting else 0.0)


## Mirrors GSTAnimationCodegen before link application and integer rounding.
func animated_base(layer: GSTLayer, param: String) -> float:
	var schema: Dictionary = layer.get_param_schema(param)
	var bounds: Dictionary = GSTManifestEntry.param_range(schema, layer.unit)
	var cyclic: bool = GSTManifestEntry.is_cyclic(schema)
	var binding: Dictionary = layer.animation[param]
	var key: String = GSTUniformNames.animation_uniform(layer.id, param, "input")
	var displacement: float = 0.0
	if binding.source == "manual":
		if interacting:
			displacement = manual.get(key, 0.0) * binding.amount
	elif binding.source != "time":
		displacement = _samples.get(key, 0.0) * binding.sensitivity
	var idle: bool = binding.get("idle", false)
	if binding.source == "time" or idle:
		var prefix: String = "idle_" if idle else ""
		var phase: float = seconds * binding[prefix + "speed"] * (-1 if binding[prefix + "reverse"] else 1) + binding[prefix + "phase"]
		var pulse: bool = not cyclic if idle else binding.waveform == "pulse"
		if pulse:
			phase = 0.5 - 0.5 * cos(TAU * phase)
		elif not cyclic:
			phase -= floorf(phase)
		displacement += phase * binding[prefix + "amount"]
	var value: float = layer.params.get(param, bounds.default) + (bounds.max - bounds.min) * displacement
	return wrapf(value, bounds.min, bounds.max) if cyclic else clampf(value, bounds.min, bounds.max)
