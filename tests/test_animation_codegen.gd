extends GSTTestBase

var _lib: GSTLibrary = GSTLibrary.new()
var _stack: GSTStack = GSTStack.new()
var _layer: GSTLayer


func _setup(source: String, cyclic: bool = false) -> Dictionary:
	_lib = GSTLibrary.new()
	_stack = GSTStack.new()
	var entry: GSTManifestEntry = GSTManifestEntry.new()
	entry.id = "generative/animation_probe"
	entry.function = "animation_probe"
	entry.coord = true
	entry.params = [{"name": "value", "type": "float", "min": -1.0, "max": 1.0, "default": 0.0, "cyclic": cyclic}]
	entry.code = "float animation_probe(vec2 p, float v) { return v; }\n"
	_lib.add_entry(entry)
	_layer = GSTStackOps.add_layer(_stack, entry.id, GSTLayer.Kind.FIELD, true)
	_layer.manifest = entry
	_stack.output_color = _layer.id
	var binding: Dictionary = GSTAnimation.defaults(_layer, "value", source)
	_layer.animation["value"] = binding
	return binding


func _compile() -> String:
	var result: GSTCodegenResult = GSTCodegen.generate_result(_stack, _lib)
	assert_true(result.ok(), result.error)
	assert_true(GSTShaderCompile.compiles(result.code), "animated shader compiles")
	return result.code


## Headless has no pixel readback. Evaluate the emitted scalar argument with
## Godot Expression, substituting the equivalent GLSL builtins and uniforms.
func _check(code: String, seconds: float, sample: float, expected: float) -> void:
	var arg: String = code.get_slice("animation_probe(coord0, ", 1).get_slice(");", 0)
	arg = arg.replace("gst_anim_seconds()", "seconds").replace("mod(", "fposmod(").replace("fract(", "_fraction(")
	var values: Dictionary = {"seconds": seconds, "l0_animation_probe_value": 0.0, "gst_anim_input_l0_value": sample}
	for key: String in GSTAnimation.RANGES:
		if _layer.animation["value"].has(key):
			values["gst_anim_%s_l0_value" % key] = _layer.animation["value"][key]
	var expression: Expression = Expression.new()
	if expression.parse(arg, PackedStringArray(values.keys())) != OK:
		assert_true(false, expression.get_error_text())
		return
	var actual: Variant = expression.execute(values.values(), self)
	assert_true(actual != null and is_equal_approx(actual, expected), "%s at %s expected %s, got %s" % [arg, seconds, expected, actual])


func _fraction(value: float) -> float:
	return value - floorf(value)


func test_fit_keeps_fixed_time_and_idle_animation() -> void:
	var timed: Dictionary = _setup("time", true)
	timed["amount"] = 0.25
	_stack.fit_mode = GSTStack.FitMode.AUTO
	var code: String = _compile()
	assert_true(code.contains("gst_fit_a + gst_fit_b * space_coord"), "time animation uses fit")
	assert_true(code.contains("gst_anim_time < 0.0 ? TIME : gst_anim_time"), "time binding uses fixed seconds")
	_check(code, 1.0, 0.0, 0.25)
	var binding: Dictionary = _setup("mouse_position")
	binding["idle"] = true
	binding["idle_amount"] = 0.25
	_stack.fit_mode = GSTStack.FitMode.AUTO
	code = _compile()
	assert_true(code.contains("gst_fit_a + gst_fit_b * space_coord"), "idle animation uses fit")
	_check(code, 1.0, -0.5, 0.0)


func test_time_loop_wraps_once_after_fractional_amount() -> void:
	var binding: Dictionary = _setup("time", true)
	binding["amount"] = 0.25
	var code: String = _compile()
	assert_eq(code.count("uniform float gst_anim_time = -1.0;"), 1, "one engine-time default")
	assert_true(code.find("uniform float gst_anim_time") < code.find("group_uniforms"), "time precedes groups")
	assert_true(code.contains("gst_anim_time < 0.0 ? TIME : gst_anim_time"), "scrub overrides engine time")
	assert_false(code.contains("gst_anim_input_"), "Time has no input")
	_check(code, 1.99, 0.0, 0.4975)
	_check(code, 2.01, 0.0, 0.5025)
	_check(code, 4.0, 0.0, -1.0)
	binding["reverse"] = true
	_check(_compile(), 5.0, 0.0, 0.75)


func test_pulse_limits_and_reversed_noncyclic_loop_phase_hold() -> void:
	var binding: Dictionary = _setup("time")
	binding["amount"] = -1.0
	var code: String = _compile()
	_check(code, 0.0, 0.0, 0.0)
	_check(code, 1.0, 0.0, -1.0)
	_check(code, 2.0, 0.0, 0.0)
	binding["waveform"] = "loop"
	binding["reverse"] = true
	binding["phase"] = 0.25
	_check(_compile(), 0.25, 0.0, -0.25)
	binding["speed"] = 0.0
	code = _compile()
	assert_true(code.contains("gst_anim_speed_l0_value : hint_range(0.0, 4.0) = 0.0;"), "zero speed default")
	assert_true(code.contains("gst_anim_phase_l0_value : hint_range(0.0, 1.0) = 0.25;"), "phase default")
	_check(code, 90.0, 0.0, -0.5)


func test_interactive_input_and_optional_idle() -> void:
	for source: String in ["mouse_position", "object_position", "object_rotation", "object_movement"]:
		var binding: Dictionary = _setup(source)
		var code: String = _compile()
		assert_true(code.contains("gst_anim_input_l0_value : hint_range(-1.0, 1.0) = 0.0;"), source)
		assert_true(code.contains("gst_anim_sensitivity_l0_value : hint_range(-2.0, 2.0) = 0.5;"), source)
		assert_eq(code.count("uniform float gst_anim_"), 2, "only input and sensitivity")
		assert_false(code.contains("gst_anim_seconds"), "idle off has no time function")
		_check(code, 1.0, -0.5, -0.5)
		binding["idle"] = true
		binding["idle_amount"] = 0.25
		code = _compile()
		assert_eq(code.count("uniform float gst_anim_"), 6, "idle settings and time")
		_check(code, 1.0, -0.5, 0.0)
		_check(code, 2.0, -0.5, -0.5)
		_check(code, 1.0, 1.0, 1.0)
	var cyclic: Dictionary = _setup("object_rotation", true)
	cyclic.merge({"idle": true, "idle_amount": 0.25, "idle_reverse": true, "idle_phase": 0.25}, true)
	_check(_compile(), 2.0, 0.5, 0.125)


func test_manual_exposed_integer_rounds_after_link() -> void:
	_lib = GSTLibrary.new()
	_lib.scan()
	_stack = GSTStack.new()
	var target: GSTLayer = GSTStackOps.add_layer(_stack, "generative/checker", GSTLayer.Kind.FIELD, true)
	var layer: GSTLayer = GSTStackOps.add_layer(_stack, target.entry, GSTLayer.Kind.FIELD, true)
	_stack.output_color = layer.id
	layer.manifest = _lib.get_entry(layer.entry)
	layer.animation["cells"] = GSTAnimation.defaults(layer, "cells", "manual")
	layer.animation["cells"]["amount"] = -0.5
	var code: String = _compile()
	assert_true(code.contains("int(round(clamp(float(l1_checker_cells)"), "unlinked integer rounds")
	assert_eq(code.count("uniform float gst_anim_"), 2, "Manual has input and amount")
	assert_false(code.contains("gst_anim_seconds"), "Manual has no time function")
	layer.exposed["cells"] = "cell_count"
	layer.param_links["cells"] = {"target": target.id, "amount": 0.5}
	code = _compile()
	assert_true(code.contains("cell_count_amount : hint_range(-1.0, 1.0) = 0.5;\nuniform float gst_anim_input_l1_cells : hint_range(0.0, 1.0) = 0.0;"), "stable input after link amount")
	assert_true(code.contains("gst_anim_amount_l1_cells : hint_range(-1.0, 1.0) = -0.5;"), "Manual signed amount")
	assert_true(code.contains("int(round(clamp(clamp(float(cell_count)"), "clamp animation before link")
	assert_true(code.contains(", 1.0, 32.0) + (l0 - 0.5) * cell_count_amount"), "link uses animated base")
	assert_eq(code.count("round("), 1, "single final round")


func test_filter_units_and_bypass() -> void:
	_lib = GSTLibrary.new()
	_lib.scan()
	_stack = GSTStackIO.load("res://sandbox/stacks/ref_filter_box_blur.tres", _lib)["stack"]
	var blur: GSTLayer = _stack.layers[1]
	blur.animation["radius"] = GSTAnimation.defaults(blur, "radius", "manual")
	assert_true(_compile().contains("clamp(l1_box_blur_radius + (0.02 - 0.0)"), "UV radius span")
	blur.unit = &"texel"
	assert_true(_compile().contains("clamp(l1_box_blur_radius + (8.0 - 0.0)"), "texel radius span")
	blur.enabled = false
	assert_eq(_compile().count("gst_anim_input_l1_radius"), 1, "bypass retains only declaration")


func test_material_sync_updates_configuration_without_overwriting_samples() -> void:
	var binding: Dictionary = _setup("mouse_position")
	binding["idle"] = true
	var material: ShaderMaterial = ShaderMaterial.new()
	var result: GSTCodegenResult = GSTMaterialSync.sync(_stack, _lib, material, &"", Vector2.ONE)
	assert_true(result.ok() and GSTShaderCompile.compiles(result.code), "preview compiles")
	material.set_shader_parameter("gst_anim_input_l0_value", -0.75)
	material.set_shader_parameter("gst_anim_time", 2.0)
	material.set_shader_parameter("gst_anim_sensitivity_l0_value", 1.0)
	binding["sensitivity"] = -1.5
	result = GSTMaterialSync.sync(_stack, _lib, material, &"", Vector2.ONE)
	assert_true(result.ok() and GSTShaderCompile.compiles(result.code), "updated preview compiles")
	assert_eq(material.get_shader_parameter("gst_anim_sensitivity_l0_value"), -1.5, "configuration updated")
	assert_eq(material.get_shader_parameter("gst_anim_time"), 2.0, "time preserved")
	assert_eq(material.get_shader_parameter("gst_anim_input_l0_value"), -0.75, "input preserved")


func test_mixed_sources_share_seconds_and_keep_manual_input() -> void:
	_lib.scan()
	_stack = GSTStack.new()
	GSTStackOps.add_layer(_stack, "generative/clock", GSTLayer.Kind.FIELD, false)
	for source: String in ["time", "mouse_position", "manual"]:
		var layer: GSTLayer = GSTStackOps.add_layer(_stack, "generative/checker", GSTLayer.Kind.FIELD, true)
		layer.manifest = _lib.get_entry(layer.entry)
		layer.animation["cells"] = GSTAnimation.defaults(layer, "cells", source)
		if source == "mouse_position":
			layer.animation["cells"]["idle"] = true
			layer.coord.scroll = Vector2.LEFT
		_stack.output_color = layer.id
	var code: String = _compile()
	assert_eq(code.count("float gst_anim_seconds()"), 1, "one helper")
	assert_eq(code.count("TIME"), 1, "engine time only in helper")
	assert_true(code.contains("gst_anim_seconds() * gst_anim_speed_l1_cells"), "Time")
	assert_true(code.contains("gst_anim_seconds() * gst_anim_idle_speed_l2_cells"), "idle")
	assert_true(code.contains("gst_anim_input_l3_cells * gst_anim_amount_l3_cells"), "Manual")
