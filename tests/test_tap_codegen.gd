extends GSTTestBase

## Field taps phase 5: tap function emission in GSTCodegen
## (docs/dev/FIELD_TAPS_reviewed.md sections 1 to 4, edge cases). Every stack
## is compiled with GSTShaderCompile.

const TAP_BOX_BLUR_PATH: String = "res://sandbox/stacks/tap_box_blur_fbm.tres"
const TAP_NESTED_PATH: String = "res://sandbox/stacks/tap_nested.tres"


func _scanned_library() -> GSTLibrary:
	var lib: GSTLibrary = GSTLibrary.new()
	lib.scan()
	return lib


func _field(stack: GSTStack, entry: String = "generative/fbm") -> GSTLayer:
	return GSTStackOps.add_layer(stack, entry, GSTLayer.Kind.FIELD, true)


func _filter(stack: GSTStack, entry: String, input_id: StringName) -> GSTLayer:
	var layer: GSTLayer = GSTStackOps.add_layer(stack, entry, GSTLayer.Kind.COLOR, false)
	layer.slots["source"] = input_id
	return layer


## The text of one file-scope function, from its signature to the closing
## brace line, or "" when absent.
func _function_text(code: String, signature: String) -> String:
	var start: int = code.find(signature)
	if start == -1:
		return ""
	var end: int = code.find("\n}\n", start)
	if end == -1:
		return ""
	return code.substr(start, end + 3 - start)


func _generate(stack: GSTStack, lib: GSTLibrary) -> GSTCodegenResult:
	var result: GSTCodegenResult = GSTCodegen.generate_result(stack, lib)
	assert_true(result.ok(), "codegen succeeds: %s" % result.error)
	assert_false(result.code.contains("GST_"), "no stray GST_ token in the output")
	assert_true(GSTShaderCompile.compiles(result.code, true), "generated shader compiles:\n%s" % result.code)
	return result


func test_fit_taps_without_texel_forward_affine_arguments() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = GSTStack.new()
	stack.fit_mode = GSTStack.FitMode.MANUAL
	var base: GSTLayer = _field(stack)
	var inner: GSTLayer = _filter(stack, "filter/chromatic_split", base.id)
	var outer: GSTLayer = _filter(stack, "filter/pixelate", inner.id)
	stack.output_color = outer.id
	var code: String = _generate(stack, lib).code
	assert_true(GSTShaderCompile.compiles(code, true), "fitted tap shader compiles")
	var signature: String = "vec4 gst_tap_l%s(vec2 space_coord, vec2 gst_fit_a, vec2 gst_fit_b) {" % outer.id
	var body: String = _function_text(code, signature)
	assert_false(body.is_empty(), "outer tap accepts affine arguments")
	assert_true(body.contains(", gst_fit_a, gst_fit_b)"), "nested calls forward affine arguments")


func test_field_input_returns_the_field_as_a_vec4_with_alpha() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = GSTStack.new()
	var base: GSTLayer = _field(stack)
	var blur: GSTLayer = _filter(stack, "filter/box_blur", base.id)
	stack.output_color = blur.id

	var code: String = _generate(stack, lib).code

	var function_text: String = _function_text(code, "vec4 gst_tap_l%s(vec2 space_coord) {" % blur.id)
	assert_false(function_text.is_empty(), "tap function is declared:\n%s" % code)
	assert_true(function_text.contains("\treturn vec4(vec3(l%s), l%s);" % [base.id, base.id]), "field input returns vec4(vec3(f), f):\n%s" % function_text)
	assert_true(function_text.contains("float l%s = fbm(" % base.id), "closure local is declared inside the function")
	assert_true(code.contains("gst_tap_l%s(space_coord + vec2(" % blur.id), "template samples through the tap function at space_coord offsets")
	assert_false(code.contains("texture(TEXTURE"), "a tap never samples TEXTURE")


func test_color_input_returns_the_local_as_is() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = GSTStack.new()
	var base: GSTLayer = _field(stack)
	var palette: GSTLayer = GSTStackOps.add_layer(stack, "color/palette", GSTLayer.Kind.COLOR, false)
	palette.slots["t"] = base.id
	var blur: GSTLayer = _filter(stack, "filter/box_blur", palette.id)
	stack.output_color = blur.id

	var code: String = _generate(stack, lib).code

	var function_text: String = _function_text(code, "vec4 gst_tap_l%s(vec2 space_coord) {" % blur.id)
	assert_true(function_text.contains("\treturn l%s;\n" % palette.id), "color input returns its vec4 local:\n%s" % function_text)
	assert_false(function_text.contains("vec3(l%s)" % palette.id), "color input is not wrapped")


func test_nested_tap_function_is_declared_before_the_outer_function() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = GSTStack.new()
	var base: GSTLayer = _field(stack)
	base.coord.scroll = Vector2(0.0, -0.25)
	var inner: GSTLayer = _filter(stack, "filter/chromatic_split", base.id)
	var outer: GSTLayer = _filter(stack, "filter/pixelate", inner.id)
	stack.output_color = outer.id

	var code: String = _generate(stack, lib).code

	var inner_sig: String = "vec4 gst_tap_l%s(vec2 space_coord) {" % inner.id
	var outer_sig: String = "vec4 gst_tap_l%s(vec2 space_coord) {" % outer.id
	assert_true(code.find(inner_sig) != -1 and code.find(outer_sig) != -1, "both tap functions exist:\n%s" % code)
	assert_true(code.find(inner_sig) < code.find(outer_sig), "nested tap function is declared first")
	assert_true(code.find(outer_sig) < code.find("void fragment()"), "tap functions precede fragment()")
	assert_eq(code.count("float gst_anim_seconds()"), 1, "one shared helper")
	assert_true(code.find("float gst_anim_seconds()") < code.find(inner_sig), "seconds precedes both taps")
	assert_true(_function_text(code, inner_sig).contains("l0_scroll * gst_anim_seconds()"), "inner tap scrolls")
	assert_eq(code.count("TIME"), 1, "only the helper reads engine time")
	var outer_text: String = _function_text(code, outer_sig)
	assert_true(outer_text.contains("gst_tap_l%s(space_coord" % inner.id), "outer function calls the nested function inline:\n%s" % outer_text)
	assert_false(outer_text.contains("l%s = fbm(" % base.id), "the nested filter's input chain stays out of the outer function")
	assert_true(outer_text.contains("\treturn l%s;\n" % inner.id), "outer function returns the nested filter's local")


func test_scrolled_closure_emits_time_inside_the_function_and_static_emits_none() -> void:
	var lib: GSTLibrary = _scanned_library()
	var scrolled: GSTStack = GSTStack.new()
	var scrolled_base: GSTLayer = _field(scrolled)
	scrolled_base.coord.scroll = Vector2(0.1, 0.2)
	var scrolled_blur: GSTLayer = _filter(scrolled, "filter/box_blur", scrolled_base.id)
	scrolled.output_color = scrolled_blur.id

	var scrolled_code: String = _generate(scrolled, lib).code

	var function_text: String = _function_text(scrolled_code, "vec4 gst_tap_l%s(vec2 space_coord) {" % scrolled_blur.id)
	assert_true(function_text.contains("* gst_anim_seconds();"), "scroll term sits inside the tap function:\n%s" % function_text)

	var static_stack: GSTStack = GSTStack.new()
	var static_base: GSTLayer = _field(static_stack)
	var static_blur: GSTLayer = _filter(static_stack, "filter/box_blur", static_base.id)
	static_stack.output_color = static_blur.id

	var static_code: String = _generate(static_stack, lib).code

	assert_false(static_code.contains("TIME"), "a static closure emits no TIME anywhere")


func test_closure_with_warp_param_link_and_bypassed_operator_emits_their_locals() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = GSTStack.new()
	var a: GSTLayer = _field(stack)
	var b: GSTLayer = _field(stack)
	b.coord.warp_x = a.id
	b.coord.warp_strength = 0.1
	var bypassed: GSTLayer = GSTStackOps.add_layer(stack, "fieldops/invert", GSTLayer.Kind.FIELD, false)
	bypassed.slots["x"] = b.id
	bypassed.enabled = false
	var radial: GSTLayer = _field(stack, "generative/radial_gradient")
	radial.param_links["radius"] = {"target": bypassed.id, "amount": 0.5}
	var blur: GSTLayer = _filter(stack, "filter/box_blur", radial.id)
	stack.output_color = blur.id

	var code: String = _generate(stack, lib).code

	var function_text: String = _function_text(code, "vec4 gst_tap_l%s(vec2 space_coord) {" % blur.id)
	assert_true(function_text.contains("float l%s = fbm(" % a.id), "warp target local is inside the function:\n%s" % function_text)
	assert_true(function_text.contains("float l%s = fbm(" % b.id), "warped generator local is inside the function")
	assert_true(function_text.contains("float l%s = l%s;" % [bypassed.id, b.id]), "bypassed operator passthrough is inside the function")
	assert_true(function_text.contains("float l%s = radial_gradient(" % radial.id), "param link source generator is inside the function")
	assert_true(function_text.contains("l%s" % bypassed.id), "param link target is read inside the function")


func test_every_coord_space_compiles() -> void:
	var lib: GSTLibrary = _scanned_library()
	for coord_space: GSTStack.CoordSpace in [GSTStack.CoordSpace.UV, GSTStack.CoordSpace.SCREEN_UV, GSTStack.CoordSpace.LOCAL]:
		var stack: GSTStack = GSTStack.new()
		stack.coord_space = coord_space
		var base: GSTLayer = _field(stack)
		var blur: GSTLayer = _filter(stack, "filter/box_blur", base.id)
		stack.output_color = blur.id

		var code: String = _generate(stack, lib).code

		assert_true(code.contains("gst_tap_l%s(" % blur.id), "coord_space %d emits the tap call" % coord_space)


func test_two_taps_on_one_closure_emit_two_functions() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = GSTStack.new()
	var base: GSTLayer = _field(stack)
	var blur: GSTLayer = _filter(stack, "filter/box_blur", base.id)
	var pixel: GSTLayer = _filter(stack, "filter/pixelate", base.id)
	stack.output_color = pixel.id

	var code: String = _generate(stack, lib).code

	assert_eq(code.count("vec4 gst_tap_l%s(vec2 space_coord) {" % blur.id), 1, "one function for the first tap")
	assert_eq(code.count("vec4 gst_tap_l%s(vec2 space_coord) {" % pixel.id), 1, "one function for the second tap")
	assert_eq(code.count("float l%s = fbm(" % base.id), 3, "the closure is copied into each function and fragment()")


func test_field_out_filter_declares_a_float() -> void:
	var lib: GSTLibrary = _scanned_library()
	var field_filter: GSTManifestEntry = GSTManifestEntry.new()
	field_filter.id = "filter/field_probe_test_only"
	field_filter.function = "field_probe_test_only"
	field_filter.kind_out = GSTLayer.Kind.FIELD
	field_filter.inputs = [{"kind": GSTLayer.Kind.COLOR, "name": "source"}]
	field_filter.samples_source = true
	field_filter.code = "GST_OUT = GST_SAMPLE(GST_UV).r;\n"
	lib.add_entry(field_filter)

	var stack: GSTStack = GSTStack.new()
	var base: GSTLayer = _field(stack)
	var probe: GSTLayer = GSTStackOps.add_layer(stack, field_filter.id, GSTLayer.Kind.FIELD, false)
	probe.slots["source"] = base.id
	stack.output_color = probe.id

	var code: String = _generate(stack, lib).code

	assert_true(code.contains("\tfloat l%s;\n" % probe.id), "a field-out filter declares float:\n%s" % code)
	assert_false(code.contains("\tvec4 l%s;" % probe.id), "a field-out filter does not declare vec4")


func test_bypassed_field_out_filter_with_a_source_input_emits_luma() -> void:
	var lib: GSTLibrary = _scanned_library()
	var field_filter: GSTManifestEntry = GSTManifestEntry.new()
	field_filter.id = "filter/field_probe_test_only"
	field_filter.function = "field_probe_test_only"
	field_filter.kind_out = GSTLayer.Kind.FIELD
	field_filter.inputs = [{"kind": GSTLayer.Kind.COLOR, "name": "source"}]
	field_filter.samples_source = true
	field_filter.code = "GST_OUT = GST_SAMPLE(GST_UV).r;\n"
	lib.add_entry(field_filter)

	var stack: GSTStack = GSTStack.new()
	var texture_layer: GSTLayer = GSTStackOps.add_layer(stack, "source/texture", GSTLayer.Kind.COLOR, false)
	var probe: GSTLayer = GSTStackOps.add_layer(stack, field_filter.id, GSTLayer.Kind.FIELD, false)
	probe.slots["source"] = texture_layer.id
	probe.enabled = false
	stack.output_color = probe.id

	var code: String = _generate(stack, lib).code

	assert_true(code.contains("\tfloat l%s = luma(texture(TEXTURE, UV));" % probe.id), "bypassed source-input field filter emits luma of the sample:\n%s" % code)
	assert_true(code.contains("float luma(vec4 c) {"), "luma is declared")


func test_bypassed_field_out_filter_with_a_color_input_emits_luma() -> void:
	var lib: GSTLibrary = _scanned_library()
	var field_filter: GSTManifestEntry = GSTManifestEntry.new()
	field_filter.id = "filter/field_probe_test_only"
	field_filter.function = "field_probe_test_only"
	field_filter.kind_out = GSTLayer.Kind.FIELD
	field_filter.inputs = [{"kind": GSTLayer.Kind.COLOR, "name": "source"}]
	field_filter.samples_source = true
	field_filter.code = "GST_OUT = GST_SAMPLE(GST_UV).r;\n"
	lib.add_entry(field_filter)

	var stack: GSTStack = GSTStack.new()
	var base: GSTLayer = _field(stack)
	var palette: GSTLayer = GSTStackOps.add_layer(stack, "color/palette", GSTLayer.Kind.COLOR, false)
	palette.slots["t"] = base.id
	var probe: GSTLayer = GSTStackOps.add_layer(stack, field_filter.id, GSTLayer.Kind.FIELD, false)
	probe.slots["source"] = palette.id
	probe.enabled = false
	stack.output_color = probe.id

	var code: String = _generate(stack, lib).code

	assert_true(code.contains("\tfloat l%s = luma(l%s);" % [probe.id, palette.id]), "bypassed color-input field filter converts through luma:\n%s" % code)
	assert_false(code.contains("gst_tap_l%s" % probe.id), "a bypassed tapping filter emits no tap function")


func test_bypassed_tapping_filter_emits_its_converted_input_and_no_function() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = GSTStack.new()
	var base: GSTLayer = _field(stack)
	var blur: GSTLayer = _filter(stack, "filter/box_blur", base.id)
	blur.enabled = false
	stack.output_color = blur.id

	var code: String = _generate(stack, lib).code

	assert_true(code.contains("\tvec4 l%s = vec4(vec3(l%s), 1.0);" % [blur.id, base.id]), "bypassed filter passes its input converted to its kind:\n%s" % code)
	assert_false(code.contains("gst_tap_l"), "no tap function for a bypassed tapping filter")


func test_bypassed_nested_filter_input_chain_stays_in_the_outer_function() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = GSTStack.new()
	var base: GSTLayer = _field(stack)
	var inner: GSTLayer = _filter(stack, "filter/chromatic_split", base.id)
	inner.enabled = false
	var outer: GSTLayer = _filter(stack, "filter/pixelate", inner.id)
	stack.output_color = outer.id

	var code: String = _generate(stack, lib).code

	var outer_text: String = _function_text(code, "vec4 gst_tap_l%s(vec2 space_coord) {" % outer.id)
	assert_true(outer_text.contains("float l%s = fbm(" % base.id), "the bypassed nested filter's input local is declared in the outer function:\n%s" % outer_text)
	assert_true(outer_text.contains("vec4 l%s = vec4(vec3(l%s), 1.0);" % [inner.id, base.id]), "the bypassed nested filter emits its converted input")
	assert_false(code.contains("vec4 gst_tap_l%s(" % inner.id), "no function for the bypassed nested filter")


func test_fragment_only_filter_as_the_tapping_filter_compiles() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = GSTStack.new()
	var base: GSTLayer = _field(stack)
	var dither: GSTLayer = _filter(stack, "filter/dither", base.id)
	stack.output_color = dither.id

	var code: String = _generate(stack, lib).code

	var fragment_text: String = code.substr(code.find("void fragment()"))
	assert_true(fragment_text.contains("FRAGCOORD"), "dither keeps FRAGCOORD inline in fragment()")
	assert_false(_function_text(code, "vec4 gst_tap_l%s(vec2 space_coord) {" % dither.id).contains("FRAGCOORD"), "the tap function holds no FRAGCOORD")


func test_violating_stack_returns_an_error_naming_the_filter_and_no_code() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = GSTStack.new()
	var texture_layer: GSTLayer = GSTStackOps.add_layer(stack, "source/texture", GSTLayer.Kind.COLOR, false)
	var invert: GSTLayer = GSTStackOps.add_layer(stack, "fieldops/invert", GSTLayer.Kind.FIELD, false)
	invert.slots["x"] = texture_layer.id
	var blur: GSTLayer = _filter(stack, "filter/box_blur", invert.id)
	stack.output_color = blur.id

	var result: GSTCodegenResult = GSTCodegen.generate_result(stack, lib)

	assert_false(result.ok(), "a texture inside a closure is a codegen error")
	assert_eq(result.code, "", "no shader text is emitted")
	assert_true(result.error.contains("box_blur (l%s)" % blur.id), "the error names the tapping filter, got: %s" % result.error)
	assert_true(result.error.contains("cannot read texture (l%s)" % texture_layer.id), "the error names the texture, got: %s" % result.error)


func test_solo_preview_of_a_closure_layer_and_of_the_tapping_filter_compiles() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = GSTStack.new()
	var base: GSTLayer = _field(stack)
	var blur: GSTLayer = _filter(stack, "filter/box_blur", base.id)
	stack.output_color = blur.id

	for solo_id: StringName in [base.id, blur.id]:
		var code: String = GSTCodegen.generate(stack, lib, solo_id)
		assert_false(code.is_empty(), "solo %s generates" % solo_id)
		assert_true(GSTShaderCompile.compiles(code, true), "solo %s compiles:\n%s" % [solo_id, code])
		assert_true(code.contains("vec4 gst_tap_l%s(vec2 space_coord) {" % blur.id), "solo %s keeps the tap function" % solo_id)


func test_untapped_filter_over_a_source_keeps_the_block_form() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = GSTStack.new()
	var texture_layer: GSTLayer = GSTStackOps.add_layer(stack, "source/texture", GSTLayer.Kind.COLOR, false)
	var blur: GSTLayer = _filter(stack, "filter/box_blur", texture_layer.id)
	stack.output_color = blur.id

	var code: String = _generate(stack, lib).code

	assert_false(code.contains("gst_tap_l"), "a source-fed filter emits no tap function")
	assert_true(code.contains("texture(TEXTURE, UV + vec2("), "a source-fed filter samples TEXTURE inline")


func test_shipped_tap_box_blur_fbm_stack_generates_and_compiles() -> void:
	var lib: GSTLibrary = _scanned_library()
	var load_result: Dictionary = GSTStackIO.load(TAP_BOX_BLUR_PATH, lib)
	assert_true(load_result["ok"], "%s loads: %s" % [TAP_BOX_BLUR_PATH, load_result["reason"]])
	if not load_result["ok"]:
		return
	var stack: GSTStack = load_result["stack"] as GSTStack

	var code: String = _generate(stack, lib).code

	assert_true(code.contains("vec4 gst_tap_l1(vec2 space_coord) {"), "box_blur over fbm emits gst_tap_l1")
	assert_true(GSTStackOps.tap_violation(stack, lib)["ok"], "the shipped stack passes tap_violation")


func test_animation_is_identical_in_shipped_tap_main_and_solo() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = GSTStackIO.load(TAP_BOX_BLUR_PATH, lib)["stack"]
	var base: GSTLayer = stack.layers[0]
	base.animation["gain"] = GSTAnimation.defaults(base, "gain", "time")
	base.animation["octaves"] = GSTAnimation.defaults(base, "octaves", "time")
	var main: String = _generate(stack, lib).code
	var tap: String = _function_text(main, "vec4 gst_tap_l1(")
	assert_eq(main.count("float gst_anim_seconds()"), 1, "one time function")
	assert_true(main.find("float gst_anim_seconds()") < main.find("vec4 gst_tap_l1("), "time precedes taps")
	assert_true(tap.contains("gst_anim_seconds()") and tap.contains("int(round("), "tap applies both bindings")
	var solo: String = GSTCodegen.generate(stack, lib, base.id)
	assert_true(GSTShaderCompile.compiles(solo), "animated solo compiles")
	var found_assignment: bool = false
	for line: String in tap.split("\n"):
		if line.contains("float l0 = fbm("):
			found_assignment = true
			assert_eq(main.count(line), 2, "main and tap share the expression")
			assert_eq(solo.count(line), 2, "solo and tap share the expression")
	assert_true(found_assignment, "tap contains the fbm assignment")


func test_shipped_tap_nested_stack_generates_and_holds_the_image_read_in_the_function() -> void:
	var lib: GSTLibrary = _scanned_library()
	var load_result: Dictionary = GSTStackIO.load(TAP_NESTED_PATH, lib)
	assert_true(load_result["ok"], "%s loads: %s" % [TAP_NESTED_PATH, load_result["reason"]])
	if not load_result["ok"]:
		return
	var stack: GSTStack = load_result["stack"] as GSTStack

	var code: String = _generate(stack, lib).code

	var split_function: String = _function_text(code, "vec4 gst_tap_l4(vec2 space_coord) {")
	var pixel_function: String = _function_text(code, "vec4 gst_tap_l5(vec2 space_coord) {")
	assert_false(split_function.is_empty(), "chromatic_split emits gst_tap_l4:\n%s" % code)
	assert_false(pixel_function.is_empty(), "pixelate emits gst_tap_l5")
	assert_true(split_function.contains("texture(l2_image_image, coord2)"), "the source/image read sits in the warped chain's function:\n%s" % split_function)
	assert_true(pixel_function.contains("gst_tap_l4(space_coord"), "pixelate's function reads the chromatic_split function")
	assert_true(code.find("vec4 gst_tap_l4(") < code.find("vec4 gst_tap_l5("), "nested function declared first")
	assert_true(GSTStackOps.tap_violation(stack, lib)["ok"], "the shipped stack passes tap_violation")
