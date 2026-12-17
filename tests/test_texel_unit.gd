extends GSTTestBase

## V0_3 decision 38 (plan phase 4, owner B3): GST_TEXEL and GSTLayer.unit in
## codegen. The five offset filters multiply their offset param by GST_TEXEL;
## texel layers take hint_range and the default from texel_*; the expansion
## follows what the filter reads. Real shipped manifests; every shader is
## compiled.

## filter id -> [offset param, texel_min, texel_max, texel_default] (owner B3,
## 2026-12-17; phase 7 re-tunes).
const OFFSET_FILTERS: Dictionary = {
	"filter/box_blur": ["radius", 0.0, 8.0, 1.0],
	"filter/chromatic_split": ["offset", 0.0, 8.0, 1.0],
	"filter/outline": ["thickness", 0.5, 8.0, 1.0],
	"filter/pixelate": ["cell_size", 1.0, 64.0, 4.0],
	"filter/slope_light": ["radius", 0.5, 16.0, 2.0],
}


func _scanned_library() -> GSTLibrary:
	var lib: GSTLibrary = GSTLibrary.new()
	lib.scan()
	return lib


func _param(entry: GSTManifestEntry, name: String) -> Dictionary:
	for param: Dictionary in entry.params:
		if String(param["name"]) == name:
			return param
	return {}


func _filter_over(stack: GSTStack, entry_id: String, input: GSTLayer, unit: StringName, lib: GSTLibrary) -> GSTLayer:
	var entry: GSTManifestEntry = lib.get_entry(entry_id)
	var layer: GSTLayer = GSTStackOps.add_layer(stack, entry_id, entry.kind_out, false)
	layer.slots["source"] = input.id
	layer.unit = unit
	return layer


func _generate(stack: GSTStack, lib: GSTLibrary) -> String:
	var result: GSTCodegenResult = GSTCodegen.generate_result(stack, lib)
	assert_true(result.ok(), "codegen succeeds: %s" % result.error)
	assert_false(result.code.contains("GST_"), "no stray GST_ token in the output")
	assert_true(GSTShaderCompile.compiles(result.code, true), "compiles:\n%s" % result.code)
	return result.code


func _over_source(entry_id: String, source_entry: String, unit: StringName, lib: GSTLibrary, space: GSTStack.CoordSpace = GSTStack.CoordSpace.UV) -> Dictionary:
	var stack: GSTStack = GSTStack.new()
	stack.coord_space = space
	var source: GSTLayer = GSTStackOps.add_layer(stack, source_entry, GSTLayer.Kind.COLOR, source_entry == "source/image")
	var filter: GSTLayer = _filter_over(stack, entry_id, source, unit, lib)
	stack.output_color = filter.id
	return {"stack": stack, "filter": filter, "source": source}


func _over_generator(entry_id: String, unit: StringName, lib: GSTLibrary, space: GSTStack.CoordSpace) -> Dictionary:
	var stack: GSTStack = GSTStack.new()
	stack.coord_space = space
	var gen: GSTLayer = GSTStackOps.add_layer(stack, "generative/fbm", GSTLayer.Kind.FIELD, true)
	var filter: GSTLayer = _filter_over(stack, entry_id, gen, unit, lib)
	stack.output_color = filter.id
	return {"stack": stack, "filter": filter}


func test_each_offset_template_multiplies_every_offset_use_by_gst_texel() -> void:
	var lib: GSTLibrary = _scanned_library()
	for entry_id: String in OFFSET_FILTERS.keys():
		var entry: GSTManifestEntry = lib.get_entry(entry_id)
		var param_name: String = OFFSET_FILTERS[entry_id][0]
		var uses: int = entry.code.count("GST_PARAM(%s)" % param_name)
		assert_true(uses > 0, "%s reads %s" % [entry_id, param_name])
		assert_eq(entry.code.count("GST_PARAM(%s) * GST_TEXEL" % param_name), uses, "%s: every %s use is multiplied by GST_TEXEL" % [entry_id, param_name])


func test_slope_light_divisor_is_a_guarded_vec2_in_texels() -> void:
	var entry: GSTManifestEntry = _scanned_library().get_entry("filter/slope_light")
	assert_true(entry.code.contains("(2.0 * max(GST_PARAM(radius) * GST_TEXEL, vec2(0.00001)))"), "the divisor is a texel-scaled vec2 guarded above zero:\n%s" % entry.code)
	assert_false(entry.code.contains("max(GST_PARAM(radius), "), "no scalar divisor remains")


func test_dither_template_has_no_texel_token() -> void:
	assert_false(_scanned_library().get_entry("filter/dither").code.contains("GST_TEXEL"), "dither carries no GST_TEXEL")


func test_manifests_carry_the_owner_b3_texel_ranges() -> void:
	var lib: GSTLibrary = _scanned_library()
	for entry_id: String in OFFSET_FILTERS.keys():
		var spec: Array = OFFSET_FILTERS[entry_id]
		var param: Dictionary = _param(lib.get_entry(entry_id), spec[0])
		assert_true(GSTManifestEntry.has_texel_range(param), "%s.%s has the texel keys" % [entry_id, spec[0]])
		assert_eq(float(param["texel_min"]), float(spec[1]), "%s texel_min" % entry_id)
		assert_eq(float(param["texel_max"]), float(spec[2]), "%s texel_max" % entry_id)
		assert_eq(float(param["texel_default"]), float(spec[3]), "%s texel_default" % entry_id)


func test_param_range_reads_texel_keys_only_for_the_texel_unit() -> void:
	var param: Dictionary = {"name": "radius", "min": 0.0, "max": 0.02, "default": 0.004, "texel_min": 0.0, "texel_max": 8.0, "texel_default": 1.0}
	assert_eq(GSTManifestEntry.param_range(param, &"uv"), {"min": 0.0, "max": 0.02, "default": 0.004}, "uv reads min, max, default")
	assert_eq(GSTManifestEntry.param_range(param, &"texel"), {"min": 0.0, "max": 8.0, "default": 1.0}, "texel reads texel_*")
	var plain: Dictionary = {"name": "threshold", "min": 0.0, "max": 1.0, "default": 0.1}
	assert_eq(GSTManifestEntry.param_range(plain, &"texel"), {"min": 0.0, "max": 1.0, "default": 0.1}, "a param with no texel keys keeps its range in texel")
	assert_false(GSTManifestEntry.has_texel_range(plain), "no texel range on a plain param")
	assert_false(GSTManifestEntry.has_texel_range({"texel_min": 0.0, "texel_max": 8.0}), "a partial texel range is not a texel range")


func test_uv_unit_expands_gst_texel_to_vec2_one_for_every_input_kind() -> void:
	var lib: GSTLibrary = _scanned_library()
	for source_entry: String in ["source/texture", "source/screen"]:
		var ctx: Dictionary = _over_source("filter/outline", source_entry, &"uv", lib)
		var code: String = _generate(ctx["stack"], lib)
		assert_true(code.contains("* vec2(1.0)"), "%s uv: GST_TEXEL is vec2(1.0)" % source_entry)
		assert_false(code.contains("PIXEL_SIZE"), "%s uv: no pixel size read" % source_entry)
	for space: GSTStack.CoordSpace in [GSTStack.CoordSpace.UV, GSTStack.CoordSpace.SCREEN_UV, GSTStack.CoordSpace.LOCAL]:
		var tapped: Dictionary = _over_generator("filter/outline", &"uv", lib, space)
		var tapped_code: String = _generate(tapped["stack"], lib)
		assert_true(tapped_code.contains("* vec2(1.0)"), "tap space %d uv: GST_TEXEL is vec2(1.0)" % space)
		assert_false(tapped_code.contains("PIXEL_SIZE"), "tap space %d uv: no pixel size read" % space)


func test_texel_unit_over_source_texture_reads_texture_pixel_size() -> void:
	var lib: GSTLibrary = _scanned_library()
	var ctx: Dictionary = _over_source("filter/outline", "source/texture", &"texel", lib)
	var code: String = _generate(ctx["stack"], lib)
	assert_true(code.contains("* (TEXTURE_PIXEL_SIZE.x > 0.75 ? fwidth(UV) : TEXTURE_PIXEL_SIZE)"), "source/texture texel reads TEXTURE_PIXEL_SIZE with the textureless fwidth fallback")
	assert_false(code.contains("SCREEN_PIXEL_SIZE"), "no screen pixel size")


func test_texel_unit_over_source_screen_reads_screen_pixel_size() -> void:
	var lib: GSTLibrary = _scanned_library()
	var ctx: Dictionary = _over_source("filter/outline", "source/screen", &"texel", lib)
	var code: String = _generate(ctx["stack"], lib)
	assert_true(code.contains("* SCREEN_PIXEL_SIZE"), "source/screen texel reads SCREEN_PIXEL_SIZE")
	assert_false(code.contains("TEXTURE_PIXEL_SIZE"), "no texture pixel size")


func test_texel_unit_over_source_image_reads_the_image_texture_size() -> void:
	var lib: GSTLibrary = _scanned_library()
	var ctx: Dictionary = _over_source("filter/outline", "source/image", &"texel", lib)
	var source: GSTLayer = ctx["source"]
	var code: String = _generate(ctx["stack"], lib)
	var sampler: String = GSTUniformNames.param_uniform(source.id, "image", "image")
	assert_true(code.contains("1.0 / vec2(textureSize(%s, 0))" % sampler), "source/image texel reads the image texture size:\n%s" % code)


func test_texel_unit_over_a_tap_reads_the_pixel_size_of_the_coord_space() -> void:
	var lib: GSTLibrary = _scanned_library()
	var expected: Dictionary = {
		GSTStack.CoordSpace.UV: "* (TEXTURE_PIXEL_SIZE.x > 0.75 ? fwidth(UV) : TEXTURE_PIXEL_SIZE)",
		GSTStack.CoordSpace.SCREEN_UV: "* SCREEN_PIXEL_SIZE",
		GSTStack.CoordSpace.LOCAL: "(1.0 / gst_rect_size)",
	}
	for space: GSTStack.CoordSpace in expected.keys():
		var ctx: Dictionary = _over_generator("filter/outline", &"texel", lib, space)
		var code: String = _generate(ctx["stack"], lib)
		assert_true(code.contains(String(expected[space])), "space %d texel tap reads %s:\n%s" % [space, expected[space], code])


func test_texel_filter_nested_in_a_tap_function_compiles_for_every_space() -> void:
	var lib: GSTLibrary = _scanned_library()
	for space: GSTStack.CoordSpace in [GSTStack.CoordSpace.UV, GSTStack.CoordSpace.SCREEN_UV, GSTStack.CoordSpace.LOCAL]:
		var stack: GSTStack = GSTStack.new()
		stack.coord_space = space
		var gen: GSTLayer = GSTStackOps.add_layer(stack, "generative/fbm", GSTLayer.Kind.FIELD, true)
		var inner: GSTLayer = _filter_over(stack, "filter/pixelate", gen, &"texel", lib)
		var outer: GSTLayer = _filter_over(stack, "filter/outline", inner, &"texel", lib)
		stack.output_color = outer.id
		var code: String = _generate(stack, lib)
		var function_start: int = code.find("vec4 gst_tap_l%s(vec2 space_coord, vec2 gst_texel) {" % outer.id)
		assert_true(function_start != -1, "space %d: the outer filter taps the inner one" % space)
		var function_end: int = code.find("\n}\n", function_start)
		var function_text: String = code.substr(function_start, function_end - function_start)
		assert_true(function_text.contains("pixelate_cell_size"), "space %d: the inner filter expands inside the tap function" % space)
		assert_false(function_text.contains("TEXTURE_PIXEL_SIZE") or function_text.contains("SCREEN_PIXEL_SIZE") or function_text.contains("fwidth"), "space %d: no fragment-only built-in inside the tap function" % space)


func test_texel_param_uniform_takes_hint_range_and_default_from_texel_keys() -> void:
	var lib: GSTLibrary = _scanned_library()
	for entry_id: String in OFFSET_FILTERS.keys():
		var spec: Array = OFFSET_FILTERS[entry_id]
		var entry: GSTManifestEntry = lib.get_entry(entry_id)
		var ctx: Dictionary = _over_source(entry_id, "source/texture", &"texel", lib)
		var filter: GSTLayer = ctx["filter"]
		var code: String = _generate(ctx["stack"], lib)
		var uniform_name: String = GSTUniformNames.param_uniform(filter.id, entry.function, spec[0])
		var expected_line: String = "uniform float %s : hint_range(%s, %s) = %s;" % [uniform_name, str(float(spec[1])), str(float(spec[2])), str(float(spec[3]))]
		assert_true(code.contains(expected_line), "%s: texel uniform line `%s`" % [entry_id, expected_line])


func test_uv_param_uniform_keeps_the_uv_range_and_default() -> void:
	var lib: GSTLibrary = _scanned_library()
	var entry: GSTManifestEntry = lib.get_entry("filter/box_blur")
	var ctx: Dictionary = _over_source("filter/box_blur", "source/texture", &"uv", lib)
	var code: String = _generate(ctx["stack"], lib)
	var uniform_name: String = GSTUniformNames.param_uniform(ctx["filter"].id, entry.function, "radius")
	assert_true(code.contains("uniform float %s : hint_range(0.0, 0.02) = 0.004;" % uniform_name), "uv keeps hint_range(0.0, 0.02) = 0.004")


func test_a_stored_value_overrides_the_texel_default() -> void:
	var lib: GSTLibrary = _scanned_library()
	var ctx: Dictionary = _over_source("filter/box_blur", "source/texture", &"texel", lib)
	var filter: GSTLayer = ctx["filter"]
	filter.params["radius"] = 3.0
	var code: String = _generate(ctx["stack"], lib)
	var uniform_name: String = GSTUniformNames.param_uniform(filter.id, "box_blur", "radius")
	assert_true(code.contains("uniform float %s : hint_range(0.0, 8.0) = 3.0;" % uniform_name), "the stored value is the default, the range stays in texels")


func test_link_clamp_uses_the_texel_range() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = GSTStack.new()
	var driver: GSTLayer = GSTStackOps.add_layer(stack, "generative/fbm", GSTLayer.Kind.FIELD, true)
	var tex: GSTLayer = GSTStackOps.add_layer(stack, "source/texture", GSTLayer.Kind.COLOR, false)
	var blur: GSTLayer = _filter_over(stack, "filter/box_blur", tex, &"texel", lib)
	blur.param_links["radius"] = {"target": driver.id, "amount": 1.0}
	stack.output_color = blur.id
	var code: String = _generate(stack, lib)
	assert_true(code.contains("(8.0 - 0.0), 0.0, 8.0)"), "the clamp spans the texel range:\n%s" % code)
	assert_false(code.contains("0.02"), "no uv range leaks into a texel layer")


func test_texel_unit_with_a_missing_texel_key_is_a_codegen_error_naming_entry_and_param() -> void:
	var lib: GSTLibrary = _scanned_library()
	var original: GSTManifestEntry = lib.get_entry("filter/box_blur")
	var broken: GSTManifestEntry = original.duplicate() as GSTManifestEntry
	var param: Dictionary = (original.params[0] as Dictionary).duplicate()
	param.erase("texel_default")
	var params: Array[Dictionary] = [param]
	broken.params = params
	lib.entries["filter/box_blur"] = broken
	var ctx: Dictionary = _over_source("filter/box_blur", "source/texture", &"texel", lib)
	var result: GSTCodegenResult = GSTCodegen.generate_result(ctx["stack"], lib)
	assert_false(result.ok(), "a texel layer without a texel key fails codegen")
	assert_true(result.error.contains("filter/box_blur") and result.error.contains("radius"), "the error names the entry and param: %s" % result.error)
	assert_eq(result.code, "", "no code on error")
	var uv_ctx: Dictionary = _over_source("filter/box_blur", "source/texture", &"uv", lib)
	assert_true(GSTCodegen.generate_result(uv_ctx["stack"], lib).ok(), "a uv layer ignores the missing texel key")


func test_dither_ignores_the_unit() -> void:
	var lib: GSTLibrary = _scanned_library()
	var codes: Array[String] = []
	for unit: StringName in [&"uv", &"texel"]:
		var stack: GSTStack = GSTStack.new()
		var tex: GSTLayer = GSTStackOps.add_layer(stack, "source/texture", GSTLayer.Kind.COLOR, false)
		var dither: GSTLayer = _filter_over(stack, "filter/dither", tex, unit, lib)
		stack.output_color = dither.id
		var header_free: String = _generate(stack, lib)
		codes.append(header_free.substr(header_free.find("shader_type")))
	assert_eq(codes[0], codes[1], "dither generates identical bodies for uv and texel")


func test_bypassed_texel_filter_compiles() -> void:
	var lib: GSTLibrary = _scanned_library()
	var ctx: Dictionary = _over_source("filter/outline", "source/texture", &"texel", lib)
	ctx["filter"].enabled = false
	_generate(ctx["stack"], lib)


func test_every_offset_filter_compiles_in_both_units_over_every_input_kind() -> void:
	var lib: GSTLibrary = _scanned_library()
	var compiled: int = 0
	for entry_id: String in OFFSET_FILTERS.keys():
		for unit: StringName in [&"uv", &"texel"]:
			for source_entry: String in ["source/texture", "source/screen", "source/image"]:
				_generate(_over_source(entry_id, source_entry, unit, lib)["stack"], lib)
				compiled += 1
			for space: GSTStack.CoordSpace in [GSTStack.CoordSpace.UV, GSTStack.CoordSpace.SCREEN_UV, GSTStack.CoordSpace.LOCAL]:
				_generate(_over_generator(entry_id, unit, lib, space)["stack"], lib)
				compiled += 1
	assert_eq(compiled, 60, "5 filters x 2 units x 6 inputs compiled")
