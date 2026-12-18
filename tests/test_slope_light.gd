extends GSTTestBase

## Field taps phase 10: filter/slope_light, the first field-out filter
## (docs/dev/FIELD_TAPS_reviewed.md sections 5 and 8). Real shipped manifests
## and the shipped reference stack are loaded. The flat-input value `0.5` needs
## GPU readback, which a headless unit run cannot do; it is a GPU probe in the
## phase evidence (docs/dev/EDITOR_SMOKE.md).

const ENTRY_ID: String = "filter/slope_light"
const REFERENCE_STACK_PATH: String = "res://sandbox/stacks/ref_filter_slope_light.tres"


func _lib() -> GSTLibrary:
	var lib: GSTLibrary = GSTLibrary.new()
	lib.scan()
	return lib


func _add(stack: GSTStack, entry_id: String, lib: GSTLibrary) -> GSTLayer:
	var entry: GSTManifestEntry = lib.get_entry(entry_id)
	return GSTStackOps.add_layer(stack, entry_id, entry.kind_out, entry.coord and entry_id != "source/texture" and entry_id != "source/screen")


func _filter_over(stack: GSTStack, entry_id: String, target: GSTLayer, lib: GSTLibrary) -> GSTLayer:
	var filter: GSTLayer = _add(stack, entry_id, lib)
	filter.slots["source"] = target.id
	return filter


func _param(entry: GSTManifestEntry, name: String) -> Dictionary:
	for param: Dictionary in entry.params:
		if String(param["name"]) == name:
			return param
	return {}


func _generate(stack: GSTStack, lib: GSTLibrary) -> GSTCodegenResult:
	var result: GSTCodegenResult = GSTCodegen.generate_result(stack, lib)
	assert_true(result.ok(), "codegen succeeds: %s" % result.error)
	assert_false(result.code.contains("GST_"), "no stray GST_ token in the output")
	assert_true(GSTShaderCompile.compiles(result.code, true), "generated shader compiles:\n%s" % result.code)
	return result


func test_manifest_declares_a_four_tap_field_out_filter() -> void:
	var entry: GSTManifestEntry = _lib().get_entry(ENTRY_ID)
	assert_not_null(entry, "filter/slope_light manifest is indexed")
	if entry == null:
		return
	assert_eq(entry.function, "slope_light", "function is slope_light")
	assert_eq(entry.kind_out, GSTLayer.Kind.FIELD, "kind_out is field")
	assert_true(entry.samples_source, "samples_source is true")
	assert_eq(entry.taps, 4, "taps is 4")
	assert_false(entry.fragment_only, "fragment_only is false")
	assert_false(entry.coord, "a filter has no coord block")
	assert_eq(entry.inputs.size(), 1, "one input")
	assert_eq(String(entry.inputs[0]["name"]), "source", "the input is source")
	assert_eq(int(entry.inputs[0]["kind"]), int(GSTLayer.Kind.COLOR), "the input is color kind")
	assert_false(String(entry.inputs[0].get("label", "")).is_empty(), "the input has a label")
	assert_false(String(entry.inputs[0].get("description", "")).is_empty(), "the input has a description")
	assert_false(entry.description.contains("\n"), "description is one line")
	assert_false(entry.description.is_empty(), "description is set")


func test_params_carry_the_planned_ranges_and_defaults() -> void:
	var entry: GSTManifestEntry = _lib().get_entry(ENTRY_ID)
	if entry == null:
		assert_not_null(entry, "filter/slope_light manifest is indexed")
		return
	assert_eq(entry.params.size(), 3, "three params")
	var expected: Dictionary = {
		"radius": [0.001, 0.1, 0.01],
		"angle": [-3.1416, 3.1416, -2.356],
		"strength": [0.0, 0.3, 0.03],
	}
	for name: String in expected.keys():
		var param: Dictionary = _param(entry, name)
		assert_false(param.is_empty(), "%s is declared" % name)
		if param.is_empty():
			continue
		assert_eq(String(param["type"]), "float", "%s is float" % name)
		assert_eq(float(param["min"]), float(expected[name][0]), "%s min" % name)
		assert_eq(float(param["max"]), float(expected[name][1]), "%s max" % name)
		assert_eq(float(param["default"]), float(expected[name][2]), "%s default" % name)
		assert_false(String(param.get("label", "")).is_empty(), "%s has a label" % name)
		assert_false(String(param.get("description", "")).is_empty(), "%s has a description" % name)


func test_source_math_cites_central_differences_without_an_own_construction_claim() -> void:
	var entry: GSTManifestEntry = _lib().get_entry(ENTRY_ID)
	if entry == null:
		assert_not_null(entry, "filter/slope_light manifest is indexed")
		return
	assert_true(entry.source_math.to_lower().contains("central-difference"), "source_math cites the central-difference gradient")
	assert_true(entry.source_math.contains("standard construction"), "source_math says standard construction")
	assert_false(entry.source_math.to_lower().contains("handwritten"), "source_math never says handwritten")
	assert_false(entry.source_math.to_lower().contains("own construction"), "source_math makes no own construction claim")
	assert_true(entry.source_code_url.is_empty() and entry.source_code_license.is_empty(), "no copied code is recorded")


func test_template_guards_the_radius_divisor() -> void:
	var entry: GSTManifestEntry = _lib().get_entry(ENTRY_ID)
	if entry == null:
		assert_not_null(entry, "filter/slope_light manifest is indexed")
		return
	assert_true(entry.code.contains("2.0 * max(GST_PARAM(radius) * GST_TEXEL, vec2(0.00001))"), "the slope divisor is guarded above zero")
	assert_eq(entry.code.count("GST_SAMPLE("), 4, "four taps")


func test_compiles_over_a_field_generator() -> void:
	var lib: GSTLibrary = _lib()
	var stack: GSTStack = GSTStack.new()
	var gen: GSTLayer = _add(stack, "generative/fbm", lib)
	var slope: GSTLayer = _filter_over(stack, ENTRY_ID, gen, lib)
	stack.output_color = slope.id

	var code: String = _generate(stack, lib).code

	assert_true(code.contains("\tfloat l%s;\n" % slope.id), "a field-out filter declares a float local")
	assert_true(code.contains("vec4 gst_tap_l%s(vec2 space_coord) {" % slope.id), "the field input is tapped through a function")
	assert_eq(code.count("gst_tap_l%s(space_coord" % slope.id), 4, "the template reads the closure four times")


func test_compiles_over_a_color_generator() -> void:
	var lib: GSTLibrary = _lib()
	var stack: GSTStack = GSTStack.new()
	var gen: GSTLayer = _add(stack, "generative/fbm", lib)
	var palette: GSTLayer = _add(stack, "color/palette", lib)
	palette.slots["t"] = gen.id
	var slope: GSTLayer = _filter_over(stack, ENTRY_ID, palette, lib)
	stack.output_color = slope.id

	var code: String = _generate(stack, lib).code

	assert_true(code.contains("vec4 gst_tap_l%s(vec2 space_coord) {" % slope.id), "the color input is tapped through a function")
	assert_true(code.contains("\treturn l%s;\n" % palette.id), "the tap returns the color local as is")


func test_compiles_over_source_texture_through_the_source_path() -> void:
	var lib: GSTLibrary = _lib()
	var stack: GSTStack = GSTStack.new()
	var tex: GSTLayer = _add(stack, "source/texture", lib)
	var slope: GSTLayer = _filter_over(stack, ENTRY_ID, tex, lib)
	stack.output_color = slope.id

	var code: String = _generate(stack, lib).code

	assert_true(code.contains("\tfloat l%s;\n" % slope.id), "the output local is a float")
	assert_true(code.contains("texture(TEXTURE"), "a source input is sampled through TEXTURE")
	assert_false(code.contains("gst_tap_l%s" % slope.id), "a source input emits no tap function")
	assert_true(GSTStackOps.tap_violation(stack, lib)["ok"], "a filter over a source is not a tap")


func test_bypassed_with_a_source_input_emits_luma() -> void:
	var lib: GSTLibrary = _lib()
	var stack: GSTStack = GSTStack.new()
	var tex: GSTLayer = _add(stack, "source/texture", lib)
	var slope: GSTLayer = _filter_over(stack, ENTRY_ID, tex, lib)
	slope.enabled = false
	stack.output_color = slope.id

	var code: String = _generate(stack, lib).code

	assert_true(code.contains("\tfloat l%s = luma(texture(TEXTURE, UV));" % slope.id), "bypass converts the source sample through luma:\n%s" % code)
	assert_true(code.contains("float luma(vec4 c) {"), "luma is declared")


func test_bypassed_over_a_field_generator_passes_the_field_through() -> void:
	var lib: GSTLibrary = _lib()
	var stack: GSTStack = GSTStack.new()
	var gen: GSTLayer = _add(stack, "generative/fbm", lib)
	var slope: GSTLayer = _filter_over(stack, ENTRY_ID, gen, lib)
	slope.enabled = false
	stack.output_color = slope.id

	var code: String = _generate(stack, lib).code

	assert_true(code.contains("\tfloat l%s = l%s;" % [slope.id, gen.id]), "bypass passes the field input through unchanged:\n%s" % code)
	assert_false(code.contains("float luma(vec4 c) {"), "a field to field bypass declares no luma")
	assert_false(code.contains("gst_tap_l"), "a bypassed filter emits no tap function")


func test_compiles_over_a_flat_input() -> void:
	var lib: GSTLibrary = _lib()
	var stack: GSTStack = GSTStack.new()
	var fill: GSTLayer = _add(stack, "color/fill", lib)
	var slope: GSTLayer = _filter_over(stack, ENTRY_ID, fill, lib)
	stack.output_color = slope.id

	_generate(stack, lib)


func test_pixelate_over_slope_light_is_allowed_at_product_four() -> void:
	var lib: GSTLibrary = _lib()
	var stack: GSTStack = GSTStack.new()
	var gen: GSTLayer = _add(stack, "generative/fbm", lib)
	var slope: GSTLayer = _filter_over(stack, ENTRY_ID, gen, lib)
	var pixel: GSTLayer = _filter_over(stack, "filter/pixelate", slope, lib)
	stack.output_color = pixel.id
	var result: Dictionary = GSTStackOps.tap_violation(stack, lib)
	assert_true(result["ok"], "1 * 4 = 4 is allowed: %s" % result["reason"])
	_generate(stack, lib)


func test_slope_light_over_chromatic_split_is_allowed_at_the_cap() -> void:
	var lib: GSTLibrary = _lib()
	var stack: GSTStack = GSTStack.new()
	var gen: GSTLayer = _add(stack, "generative/fbm", lib)
	var split: GSTLayer = _filter_over(stack, "filter/chromatic_split", gen, lib)
	var slope: GSTLayer = _filter_over(stack, ENTRY_ID, split, lib)
	stack.output_color = slope.id
	var result: Dictionary = GSTStackOps.tap_violation(stack, lib)
	assert_true(result["ok"], "4 * 4 = 16 is allowed: %s" % result["reason"])
	_generate(stack, lib)


func test_outline_over_slope_light_is_refused_at_product_twenty() -> void:
	var lib: GSTLibrary = _lib()
	var stack: GSTStack = GSTStack.new()
	var gen: GSTLayer = _add(stack, "generative/fbm", lib)
	var slope: GSTLayer = _filter_over(stack, ENTRY_ID, gen, lib)
	var outline: GSTLayer = _filter_over(stack, "filter/outline", slope, lib)
	var result: Dictionary = GSTStackOps.tap_violation(stack, lib)
	assert_false(result["ok"], "5 * 4 = 20 is refused")
	var reason: String = String(result["reason"])
	assert_true(reason.begins_with("outline (l%s) cannot read slope_light (l%s): " % [outline.id, slope.id]), "the reason names both filters, got: %s" % reason)
	assert_true(reason.contains("20"), "the reason states the product, got: %s" % reason)


func test_box_blur_over_slope_light_is_refused_at_product_thirty_six() -> void:
	var lib: GSTLibrary = _lib()
	var stack: GSTStack = GSTStack.new()
	var gen: GSTLayer = _add(stack, "generative/fbm", lib)
	var slope: GSTLayer = _filter_over(stack, ENTRY_ID, gen, lib)
	_filter_over(stack, "filter/box_blur", slope, lib)
	var result: Dictionary = GSTStackOps.tap_violation(stack, lib)
	assert_false(result["ok"], "9 * 4 = 36 is refused")
	assert_true(String(result["reason"]).contains("36"), "the reason states the product, got: %s" % result["reason"])


func test_reference_stack_loads_with_fbm_scale_four_and_default_slope_params() -> void:
	var lib: GSTLibrary = _lib()
	assert_true(ResourceLoader.exists(REFERENCE_STACK_PATH), "the reference stack exists")
	var load_result: Dictionary = GSTStackIO.load(REFERENCE_STACK_PATH, lib)
	assert_true(load_result["ok"], "the reference stack loads: %s" % load_result.get("reason", ""))
	if not load_result["ok"]:
		return
	var stack: GSTStack = load_result["stack"]
	assert_eq(stack.layers.size(), 2, "fbm plus slope_light")
	var gen: GSTLayer = stack.layers[0]
	var slope: GSTLayer = stack.layers[1]
	assert_eq(gen.entry, "generative/fbm", "layer 0 is fbm")
	assert_eq(gen.coord.scale, Vector2(4, 4), "fbm scale is 4")
	assert_eq(slope.entry, ENTRY_ID, "layer 1 is slope_light")
	assert_eq(slope.slots["source"], gen.id, "slope_light reads the fbm layer")
	assert_true(slope.params.is_empty(), "slope_light params stay at the manifest defaults")
	assert_eq(stack.output_color, slope.id, "slope_light is the output")
	assert_true(GSTStackOps.tap_violation(stack, lib)["ok"], "the reference stack passes tap_violation")
	_generate(stack, lib)
