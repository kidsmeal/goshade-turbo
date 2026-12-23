extends GSTTestBase


func test_fit_generator_contract_and_off_compatibility() -> void:
	var lib: GSTLibrary = GSTLibrary.new()
	lib.scan()
	var stack: GSTStack = GSTStack.new()
	var layer: GSTLayer = GSTStackOps.add_layer(stack, "generative/fbm", GSTLayer.Kind.FIELD, true)
	stack.output_color = layer.id
	var off: String = GSTCodegen.generate(stack, lib)
	stack.fit_rect = Rect2(0.1, 0.2, 0.5, 0.5)
	var retained: String = GSTCodegen.generate(stack, lib)
	assert_eq(off.get_slice("shader_type", 1), retained.get_slice("shader_type", 1), "retained off body")
	stack.fit_mode = GSTStack.FitMode.AUTO
	var code: String = GSTCodegen.generate(stack, lib)
	assert_true(code.contains("instance uniform vec4 gst_fit_frame"), "fit frame emitted")
	assert_true(code.contains("gst_fit_a + gst_fit_b * space_coord"), "generator receives fitted coordinate")
	assert_true(code.find("dFdx(gst_fit_uv.x)") > code.find("void fragment()"), "derivatives in fragment")
	assert_true(code.find("dFdx(gst_fit_uv.x)") < code.find("vec2 space_coord ="), "derivatives precede fragment work")
	assert_true(GSTShaderCompile.compiles(code, true), "fit shader compiles")
	assert_eq(GSTCodegen.body_revision(stack), 2, "fit does not change revision")
	stack.coord_space = GSTStack.CoordSpace.SCREEN_UV
	assert_false(GSTCodegen.generate(stack, lib).contains("gst_fit_frame"), "screen space remains unfitted")


func test_nested_texel_taps_forward_fit() -> void:
	var lib: GSTLibrary = GSTLibrary.new()
	lib.scan()
	var stack: GSTStack = GSTStack.new()
	stack.fit_mode = GSTStack.FitMode.AUTO
	var base: GSTLayer = GSTStackOps.add_layer(stack, "generative/fbm", GSTLayer.Kind.FIELD, true)
	var inner: GSTLayer = GSTStackOps.add_layer(stack, "filter/chromatic_split", GSTLayer.Kind.COLOR, false)
	inner.slots["source"] = base.id
	inner.unit = &"texel"
	var outer: GSTLayer = GSTStackOps.add_layer(stack, "filter/pixelate", GSTLayer.Kind.COLOR, false)
	outer.slots["source"] = inner.id
	outer.unit = &"texel"
	stack.output_color = outer.id
	var code: String = GSTCodegen.generate(stack, lib)
	assert_true(code.contains("vec2 gst_texel, vec2 gst_fit_a, vec2 gst_fit_b"), "tap argument order")
	assert_true(code.contains(", gst_texel, gst_fit_a, gst_fit_b)"), "tap calls forward affine")
	assert_true(GSTShaderCompile.compiles(code, true), "nested tap shader compiles")


func test_fit_preserves_source_sampling_and_shared_time() -> void:
	var lib: GSTLibrary = GSTLibrary.new()
	lib.scan()
	var stack: GSTStack = GSTStack.new()
	var source: GSTLayer = GSTStackOps.add_layer(stack, "source/texture", GSTLayer.Kind.COLOR, false)
	var filter: GSTLayer = GSTStackOps.add_layer(stack, "filter/box_blur", GSTLayer.Kind.COLOR, false)
	filter.slots["source"] = source.id
	GSTStackOps.add_layer(stack, "generative/clock", GSTLayer.Kind.FIELD, false)
	var generator: GSTLayer = GSTStackOps.add_layer(stack, "generative/fbm", GSTLayer.Kind.FIELD, true)
	generator.coord.scroll = Vector2(0.1, 0.0)
	stack.output_color = filter.id
	stack.output_alpha = &"texture"
	stack.fit_mode = GSTStack.FitMode.AUTO
	var result: GSTCodegenResult = GSTCodegen.generate_result(stack, lib)
	assert_true(result.ok(), result.error)
	assert_true(result.code.contains("texture(TEXTURE, UV)"), "source and alpha retain raw UV")
	assert_true(result.code.contains("gst_anim_time < 0.0 ? TIME : gst_anim_time"), "fixed time overrides engine time")
	assert_true(result.code.contains("_scroll * gst_anim_seconds()"), "scroll uses shared seconds")
	assert_eq(result.code.count("TIME"), 1, "only shared seconds reads TIME")
	assert_eq(GSTCodegen.body_revision(stack), 3, "clock and scroll select revision 3")
	assert_true(GSTShaderCompile.compiles(result.code, true), "fitted source and clock compile")
