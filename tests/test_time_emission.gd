extends GSTTestBase

## Clock and nonzero scroll share the animation time override.


func _scanned_library() -> GSTLibrary:
	var lib: GSTLibrary = GSTLibrary.new()
	lib.scan()
	return lib


func test_zero_scroll_emits_neither_time_nor_scroll_uniform() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = GSTStack.new()
	var layer: GSTLayer = GSTStackOps.add_layer(stack, "generative/hash", GSTLayer.Kind.FIELD, true)
	stack.output_color = layer.id
	assert_eq(layer.coord.scroll, Vector2.ZERO, "a freshly added generator's coord defaults to zero scroll")

	var code: String = GSTCodegen.generate(stack, lib)

	assert_false(code.contains("TIME"), "a static stack has no TIME")
	assert_false(code.contains("%s_scroll" % GSTUniformNames.local_var(layer.id)), "a static stack declares no scroll uniform")
	assert_true(GSTShaderCompile.compiles(code), "the static stack still compiles")


func test_nonzero_scroll_emits_both_time_and_scroll_uniform() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = GSTStack.new()
	var layer: GSTLayer = GSTStackOps.add_layer(stack, "generative/hash", GSTLayer.Kind.FIELD, true)
	layer.coord.scroll = Vector2(1.0, 0.0)
	stack.output_color = layer.id

	var code: String = GSTCodegen.generate(stack, lib)

	assert_true(code.contains("uniform vec2 %s = vec2(1.0, 0.0);" % GSTUniformNames.coord_scroll(layer.id)), "the scroll uniform is declared with the coord block's value")
	assert_true(code.contains("coord%s += %s * gst_anim_seconds();" % [layer.id, GSTUniformNames.coord_scroll(layer.id)]), "the scroll term uses shared seconds")
	assert_true(GSTShaderCompile.compiles(code), "the animated stack compiles")

	_assert_shared_seconds(code)
	layer.coord.scroll = Vector2(0.0, -0.000001)
	code = GSTCodegen.generate(stack, lib)
	_assert_shared_seconds(code)
	assert_true(code.contains("coord0 += l0_scroll * gst_anim_seconds();"), "tiny negative scroll is nonzero")


func _assert_shared_seconds(code: String) -> void:
	assert_eq(code.count("uniform float gst_anim_time = -1.0;"), 1, "one engine-time default")
	assert_eq(code.count("float gst_anim_seconds()"), 1, "one helper")
	assert_eq(code.count("TIME"), 1, "only the helper reads engine time")
	assert_true(code.contains("return gst_anim_time < 0.0 ? TIME : gst_anim_time;"), "override selects seconds")


func test_clock_at_zero_and_multiple_speeds_use_shared_seconds() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = GSTStack.new()
	for speed: float in [0.0, 0.25, 1.5]:
		var layer: GSTLayer = GSTStackOps.add_layer(stack, "generative/clock", GSTLayer.Kind.FIELD, false)
		layer.params["speed"] = speed
		stack.output_color = layer.id
		var code: String = GSTCodegen.generate(stack, lib)
		_assert_shared_seconds(code)
		assert_true(code.find("float gst_anim_seconds()") < code.find("float clock("), "seconds precedes Clock")
		assert_eq(code.count("fract(gst_anim_seconds() * speed)"), 1, "one Clock function")
		assert_true(code.contains("l%s_clock_speed : hint_range(0.0, 4.0) = %s;" % [layer.id, str(speed)]), "independent speed")
		assert_true(GSTShaderCompile.compiles(code), "Clock compiles")
