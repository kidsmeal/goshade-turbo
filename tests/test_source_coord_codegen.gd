extends GSTTestBase

## V0_3 decision 44 (plan phase 4, owner B4): a coord block on source/texture
## and source/screen. A null block keeps today's sampling line and filter
## mapping. A non-null block emits the coord block lines and samples at
## coord<id>; source/screen transforms SCREEN_UV, source/texture transforms
## space_coord. Every shader is compiled.


func _scanned_library() -> GSTLibrary:
	var lib: GSTLibrary = GSTLibrary.new()
	lib.scan()
	return lib


func _source(stack: GSTStack, entry: String, with_block: bool) -> GSTLayer:
	return GSTStackOps.add_layer(stack, entry, GSTLayer.Kind.COLOR, with_block)


func _generate(stack: GSTStack, lib: GSTLibrary) -> String:
	var result: GSTCodegenResult = GSTCodegen.generate_result(stack, lib)
	assert_true(result.ok(), "codegen succeeds: %s" % result.error)
	assert_true(GSTShaderCompile.compiles(result.code, true), "compiles:\n%s" % result.code)
	return result.code


func test_null_block_keeps_todays_sampling_lines() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = GSTStack.new()
	var tex: GSTLayer = _source(stack, "source/texture", false)
	var scr: GSTLayer = _source(stack, "source/screen", false)
	stack.output_color = scr.id
	var code: String = _generate(stack, lib)
	assert_true(code.contains("\tvec4 l%s = texture(TEXTURE, space_coord);\n" % tex.id), "texture samples space_coord")
	assert_true(code.contains("\tvec4 l%s = texture(gst_screen_texture, SCREEN_UV);\n" % scr.id), "screen samples SCREEN_UV")
	assert_false(code.contains("coord%s" % tex.id), "a null block declares no coord local")
	assert_false(code.contains("l%s_scale" % tex.id), "a null block gains no uniforms")


func test_texture_block_transforms_space_coord_and_samples_at_the_coord_local() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = GSTStack.new()
	var tex: GSTLayer = _source(stack, "source/texture", true)
	stack.output_color = tex.id
	var code: String = _generate(stack, lib)
	assert_true(code.contains("\tvec2 coord%s = gst_transform(space_coord, l%s_scale, l%s_rotation, l%s_offset);\n" % [tex.id, tex.id, tex.id, tex.id]), "block transforms space_coord:\n%s" % code)
	assert_true(code.contains("\tvec4 l%s = texture(TEXTURE, coord%s);\n" % [tex.id, tex.id]), "samples TEXTURE at the coord local")
	assert_true(code.contains("uniform vec2 l%s_scale" % tex.id), "block uniforms are declared")


func test_screen_block_transforms_screen_uv_in_every_coord_space() -> void:
	var lib: GSTLibrary = _scanned_library()
	for space: GSTStack.CoordSpace in [GSTStack.CoordSpace.UV, GSTStack.CoordSpace.SCREEN_UV, GSTStack.CoordSpace.LOCAL]:
		var stack: GSTStack = GSTStack.new()
		stack.coord_space = space
		var scr: GSTLayer = _source(stack, "source/screen", true)
		stack.output_color = scr.id
		var code: String = _generate(stack, lib)
		assert_true(code.contains("\tvec2 coord%s = gst_transform(SCREEN_UV, l%s_scale, l%s_rotation, l%s_offset);\n" % [scr.id, scr.id, scr.id, scr.id]), "space %d: block transforms SCREEN_UV:\n%s" % [space, code])
		assert_true(code.contains("\tvec4 l%s = texture(gst_screen_texture, coord%s);\n" % [scr.id, scr.id]), "space %d: samples the screen at the coord local" % space)


func test_block_carries_scroll_and_warp_like_source_image() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = GSTStack.new()
	var warp: GSTLayer = GSTStackOps.add_layer(stack, "generative/fbm", GSTLayer.Kind.FIELD, true)
	var tex: GSTLayer = _source(stack, "source/texture", true)
	tex.coord.scroll = Vector2(0.1, 0.0)
	tex.coord.warp_x = warp.id
	stack.output_color = tex.id
	var code: String = _generate(stack, lib)
	assert_true(code.contains("\tcoord%s += l%s_scroll * gst_anim_seconds();\n" % [tex.id, tex.id]), "scroll line")
	assert_true(code.contains("\tcoord%s += vec2(l%s, 0.0) * l%s_warp_strength;\n" % [tex.id, warp.id, tex.id]), "warp line")


func test_filter_over_a_null_block_source_keeps_todays_mapping() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = GSTStack.new()
	var tex: GSTLayer = _source(stack, "source/texture", false)
	var blur: GSTLayer = GSTStackOps.add_layer(stack, "filter/box_blur", GSTLayer.Kind.COLOR, false)
	blur.slots["source"] = tex.id
	stack.output_color = blur.id
	var code: String = _generate(stack, lib)
	assert_true(code.contains("texture(TEXTURE, UV + vec2("), "a null block maps GST_UV to UV:\n%s" % code)


func test_filter_over_a_texture_block_maps_uv_to_the_coord_local() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = GSTStack.new()
	var tex: GSTLayer = _source(stack, "source/texture", true)
	var blur: GSTLayer = GSTStackOps.add_layer(stack, "filter/box_blur", GSTLayer.Kind.COLOR, false)
	blur.slots["source"] = tex.id
	stack.output_color = blur.id
	var code: String = _generate(stack, lib)
	assert_true(code.contains("texture(TEXTURE, coord%s + vec2(" % tex.id), "the filter samples around coord<id>:\n%s" % code)
	assert_false(code.contains("texture(TEXTURE, UV +"), "no UV-based sample remains")


func test_filter_over_a_screen_block_maps_uv_to_the_coord_local() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = GSTStack.new()
	var scr: GSTLayer = _source(stack, "source/screen", true)
	var blur: GSTLayer = GSTStackOps.add_layer(stack, "filter/box_blur", GSTLayer.Kind.COLOR, false)
	blur.slots["source"] = scr.id
	stack.output_color = blur.id
	var code: String = _generate(stack, lib)
	assert_true(code.contains("texture(gst_screen_texture, coord%s + vec2(" % scr.id), "the filter samples around coord<id>:\n%s" % code)


func test_bypassed_filter_over_a_block_source_reads_the_coord_local() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = GSTStack.new()
	var tex: GSTLayer = _source(stack, "source/texture", true)
	var blur: GSTLayer = GSTStackOps.add_layer(stack, "filter/box_blur", GSTLayer.Kind.COLOR, false)
	blur.slots["source"] = tex.id
	blur.enabled = false
	stack.output_color = blur.id
	var code: String = _generate(stack, lib)
	assert_true(code.contains("\tvec4 l%s = texture(TEXTURE, coord%s);\n" % [blur.id, tex.id]), "bypass samples at the coord local:\n%s" % code)


func test_output_alpha_texture_still_reads_the_unwarped_uv() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = GSTStack.new()
	var tex: GSTLayer = _source(stack, "source/texture", true)
	stack.output_color = tex.id
	var code: String = _generate(stack, lib)
	assert_true(code.contains("COLOR = vec4(l%s.rgb, texture(TEXTURE, UV).a);" % tex.id), "alpha keeps the sprite silhouette")


func test_block_header_round_trips_through_reopen() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = GSTStack.new()
	var tex: GSTLayer = _source(stack, "source/texture", true)
	tex.coord.scale = Vector2(2.0, 2.0)
	stack.output_color = tex.id
	var built: GSTCodegenResult = GSTExport.build(stack, lib)
	var path: String = "user://gst_test_source_coord_roundtrip.gdshader"
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(built.code)
	file.close()
	var reopened: Dictionary = GSTExport.reopen(path, lib)
	assert_true(reopened["ok"], "reopens: %s" % reopened["reason"])
	assert_false(reopened["body_differs"], "no hand-edit verdict")
	assert_eq(GSTCodegen.generate(reopened["stack"], lib), built.code, "re-codegen is byte-exact")
	DirAccess.remove_absolute(path)
