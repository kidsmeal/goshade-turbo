extends GSTTestBase

## Exposed param names (V0_3 decision 43): validation reasons (B6 strings),
## codegen and material sync under the exposed name, survival through rename,
## reorder, header and .tres, and the load refusal of an invalid name (B7).

const RUNNER_SCRIPT: String = "res://tests/run_reserved_name_checks.gd"


func _scanned_library() -> GSTLibrary:
	var lib: GSTLibrary = GSTLibrary.new()
	lib.scan()
	return lib


## fbm (l0), a second fbm (l1) whose gain links to l0, and the outline filter
## (l3) over a texture source (l2), plus fill (l4: color) and palette (l5: vec3).
func _build(lib: GSTLibrary) -> Dictionary:
	var stack: GSTStack = GSTStack.new()
	var base: GSTLayer = GSTStackOps.add_layer(stack, "generative/fbm", GSTLayer.Kind.FIELD, true)
	var top: GSTLayer = GSTStackOps.add_layer(stack, "generative/fbm", GSTLayer.Kind.FIELD, true)
	var tex: GSTLayer = GSTStackOps.add_layer(stack, "source/texture", GSTLayer.Kind.COLOR)
	var outline: GSTLayer = GSTStackOps.add_layer(stack, "filter/outline", GSTLayer.Kind.COLOR, false)
	GSTStackOps.assign_slot(stack, outline.id, "source", tex.id, lib)
	var fill: GSTLayer = GSTStackOps.add_layer(stack, "color/fill", GSTLayer.Kind.COLOR, false)
	var palette: GSTLayer = GSTStackOps.add_layer(stack, "color/palette", GSTLayer.Kind.COLOR, false)
	stack.output_color = outline.id
	return {"stack": stack, "base": base, "top": top, "tex": tex, "outline": outline, "fill": fill, "palette": palette}


func _reason(ctx: Dictionary, layer_key: String, param_name: String, name: String, lib: GSTLibrary) -> Dictionary:
	return GSTStackOps.validate_exposed_name(ctx["stack"], (ctx[layer_key] as GSTLayer).id, param_name, name, lib)


func _assert_refused(ctx: Dictionary, lib: GSTLibrary, name: String, expected: String) -> void:
	var result: Dictionary = _reason(ctx, "outline", "thickness", name, lib)
	assert_false(result["ok"], "%s is refused" % name)
	assert_eq(result["reason"], expected, "refusal reason for %s" % name)


func test_type_gate_accepts_float_int_color_vec3() -> void:
	var lib: GSTLibrary = _scanned_library()
	var ctx: Dictionary = _build(lib)
	assert_true(_reason(ctx, "base", "gain", "cloud_gain", lib)["ok"], "float is accepted")
	assert_true(_reason(ctx, "base", "octaves", "cloud_octaves", lib)["ok"], "int is accepted")
	assert_true(_reason(ctx, "fill", "color", "fill_color", lib)["ok"], "color is accepted")
	assert_true(_reason(ctx, "palette", "a", "palette_a", lib)["ok"], "vec3 is accepted")


func test_type_gate_refuses_vec2_and_texture() -> void:
	var lib: GSTLibrary = _scanned_library()
	var fake: GSTManifestEntry = GSTManifestEntry.new()
	fake.id = "test/vec2_param"
	fake.function = "test_vec2_param"
	fake.params = [{"name": "offset", "type": "vec2", "min": 0.0, "max": 1.0, "default": Vector2.ZERO, "label": "Offset", "description": ""}]
	assert_true(lib.add_entry(fake), "the vec2 fixture entry is added")
	var stack: GSTStack = GSTStack.new()
	var vec2_layer: GSTLayer = GSTStackOps.add_layer(stack, "test/vec2_param", GSTLayer.Kind.FIELD)
	var ramp: GSTLayer = GSTStackOps.add_layer(stack, "color/ramp_texture", GSTLayer.Kind.COLOR)
	var vec2_result: Dictionary = GSTStackOps.validate_exposed_name(stack, vec2_layer.id, "offset", "my_offset", lib)
	assert_false(vec2_result["ok"], "a vec2 param is refused")
	assert_true(String(vec2_result["reason"]).contains("vec2"), "the reason names the type: %s" % vec2_result["reason"])
	var texture_result: Dictionary = GSTStackOps.validate_exposed_name(stack, ramp.id, "ramp", "my_ramp", lib)
	assert_false(texture_result["ok"], "a texture param is refused")
	assert_true(String(texture_result["reason"]).contains("texture"), "the reason names the type: %s" % texture_result["reason"])


func test_unknown_layer_and_param_refuse() -> void:
	var lib: GSTLibrary = _scanned_library()
	var ctx: Dictionary = _build(lib)
	assert_false(GSTStackOps.validate_exposed_name(ctx["stack"], &"99", "gain", "x_gain", lib)["ok"], "an unknown layer is refused")
	assert_false(_reason(ctx, "base", "nope", "x_nope", lib)["ok"], "an unknown param is refused")


func test_b6_refusal_strings_word_for_word() -> void:
	var lib: GSTLibrary = _scanned_library()
	var ctx: Dictionary = _build(lib)
	_assert_refused(ctx, lib, "5a", "\"5a\" is not a valid name: use letters, digits and _, not starting with a digit.")
	_assert_refused(ctx, lib, "a__b", "\"a__b\" cannot contain __.")
	_assert_refused(ctx, lib, "glow_", "\"glow_\" cannot end with _.")
	_assert_refused(ctx, lib, "_", "\"_\" cannot end with _.")
	_assert_refused(ctx, lib, "gst_x", "\"gst_x\" cannot start with gst_.")
	_assert_refused(ctx, lib, "TIME", "\"TIME\" is a Godot shader keyword or built-in.")
	_assert_refused(ctx, lib, "l5", "\"l5\" is reserved: names starting with l<digits> are layer uniforms.")
	_assert_refused(ctx, lib, "coord5", "\"coord5\" is reserved: coord<digits> names are coord blocks.")
	_assert_refused(ctx, lib, "space_coord", "\"space_coord\" is reserved by GoShade Turbo codegen.")
	_assert_refused(ctx, lib, "local_pos", "\"local_pos\" is reserved by GoShade Turbo codegen.")
	_assert_refused(ctx, lib, "luma", "\"luma\" is a library function name.")
	_assert_refused(ctx, lib, "center_a", "\"center_a\" is a local in the outline filter.")
	_assert_refused(ctx, lib, "gain", "\"gain\" is a parameter of the fbm function.")
	_assert_refused(ctx, lib, "luma_value", "\"luma_value\" is a local in the saturation function.")


func test_each_planned_refusal_case_is_refused() -> void:
	var lib: GSTLibrary = _scanned_library()
	var ctx: Dictionary = _build(lib)
	for name: String in ["l5", "l5_x", "l5abc", "coord5", "space_coord", "local_pos", "luma", "luma_x", "hash", "center_a", "gst_x", "a__b", "5a", "TIME", "UV", "uniform", "", "has space", "a-b"]:
		assert_false(_reason(ctx, "outline", "thickness", name, lib)["ok"], "\"%s\" is refused" % name)
	assert_eq(_reason(ctx, "outline", "thickness", "luma_x", lib)["reason"], "\"luma_x\" is a library function name.", "a luma_ prefix reads as the library function rule")
	assert_eq(_reason(ctx, "outline", "thickness", "hash", lib)["reason"], "\"hash\" is a library function name.", "hash is a library function")


func test_valid_names_are_accepted() -> void:
	var lib: GSTLibrary = _scanned_library()
	var ctx: Dictionary = _build(lib)
	for name: String in ["glow", "tint_strength", "Thickness2", "_x", "l", "lx", "coord", "coordinate", "time", "uv"]:
		assert_true(_reason(ctx, "outline", "thickness", name, lib)["ok"], "\"%s\" is accepted: %s" % [name, _reason(ctx, "outline", "thickness", name, lib)["reason"]])


func test_template_locals_are_scanned_from_every_filter() -> void:
	var lib: GSTLibrary = _scanned_library()
	var locals: Dictionary = GSTReservedNames.filter_template_locals(lib)
	for name: String in ["center_a", "neighbor_a", "sum", "cell", "snapped"]:
		assert_true(locals.has(name), "template local %s is found" % name)
	assert_eq(locals.get("center_a"), "outline", "center_a belongs to the outline filter")
	assert_eq(locals.get("snapped"), "pixelate", "snapped belongs to the pixelate filter")
	assert_false(locals.has("fbm"), "a generator function name is not a template local")


func test_function_scope_names_are_scanned_from_every_function_body() -> void:
	var lib: GSTLibrary = _scanned_library()
	var scope: Dictionary = GSTReservedNames.library_function_scope_names(lib)
	assert_eq((scope.get("gain", {}) as Dictionary).get("function", ""), "fbm", "gain belongs to fbm")
	assert_eq((scope.get("gain", {}) as Dictionary).get("kind", ""), "parameter", "gain is a parameter")
	assert_true(scope.has("octaves"), "octaves is found")
	assert_eq((scope.get("luma_value", {}) as Dictionary).get("kind", ""), "local", "luma_value is a local")
	assert_eq((scope.get("luma_value", {}) as Dictionary).get("function", ""), "saturation", "luma_value belongs to saturation")
	assert_false(scope.has("center_a"), "a filter template local is left to filter_template_locals")
	assert_false(scope.has("glow"), "glow is not declared in any function body")


func test_suggested_name_is_function_then_param_with_a_numeric_fallback() -> void:
	var lib: GSTLibrary = _scanned_library()
	var ctx: Dictionary = _build(lib)
	var stack: GSTStack = ctx["stack"]
	var base: GSTLayer = ctx["base"]
	var top: GSTLayer = ctx["top"]
	var first: Dictionary = GSTStackOps.suggest_exposed_name(stack, base.id, "gain", lib)
	assert_true(first["ok"], "a name is suggested: %s" % first["reason"])
	assert_eq(first["name"], "fbm_gain", "the prefill is <function>_<param>")
	assert_true(GSTStackOps.set_exposed(stack, base.id, "gain", "fbm_gain", lib)["ok"], "fbm_gain is exposed")
	var second: Dictionary = GSTStackOps.suggest_exposed_name(stack, top.id, "gain", lib)
	assert_eq(second["name"], "fbm_gain_2", "a taken name falls back to _2")
	assert_true(GSTStackOps.set_exposed(stack, top.id, "gain", "fbm_gain_2", lib)["ok"], "fbm_gain_2 is exposed")
	assert_eq(GSTStackOps.suggest_exposed_name(stack, (ctx["tex"] as GSTLayer).id, "image", lib)["ok"], false, "a texture param has no suggestion")


## Every float, int, color and vec3 param of every shipped library entry,
## exposed under its prefill name on a stack that wires the entry's inputs,
## must still compile: a name that redefines a function parameter fails here.
func test_every_library_param_compiles_under_its_prefill_name() -> void:
	var lib: GSTLibrary = _scanned_library()
	var entry_ids: Array = lib.entries.keys()
	entry_ids.sort()
	var compiled: int = 0
	var exposed_total: int = 0
	for entry_id: String in entry_ids:
		var entry: GSTManifestEntry = lib.get_entry(entry_id)
		var stack: GSTStack = GSTStack.new()
		var layer: GSTLayer = _wired_layer(stack, lib, entry)
		var exposed_here: int = 0
		for param: Dictionary in entry.params:
			if String(param["type"]) not in GSTStackOps.EXPOSABLE_PARAM_TYPES:
				continue
			var suggestion: Dictionary = GSTStackOps.suggest_exposed_name(stack, layer.id, String(param["name"]), lib)
			assert_true(suggestion["ok"], "%s.%s has a prefill name: %s" % [entry_id, param["name"], suggestion["reason"]])
			if not suggestion["ok"]:
				continue
			assert_true(GSTStackOps.set_exposed(stack, layer.id, String(param["name"]), String(suggestion["name"]), lib)["ok"], "%s.%s exposes as %s" % [entry_id, param["name"], suggestion["name"]])
			exposed_here += 1
		if exposed_here == 0:
			continue
		stack.output_color = layer.id
		var result: GSTCodegenResult = GSTCodegen.generate_result(stack, lib)
		assert_true(result.ok(), "%s codegen succeeds: %s" % [entry_id, result.error])
		assert_true(GSTShaderCompile.compiles(result.code), "%s compiles with %d exposed params" % [entry_id, exposed_here])
		compiled += 1
		exposed_total += exposed_here
	assert_true(compiled > 20 and exposed_total > 50, "the shipped library was exercised (%d entries, %d params)" % [compiled, exposed_total])


## The entry's layer, over one input layer per slot: a texture source for a
## filter template, a generator for a field input, a fill for a color input.
func _wired_layer(stack: GSTStack, lib: GSTLibrary, entry: GSTManifestEntry) -> GSTLayer:
	var feeds: Array[Dictionary] = []
	for input: Dictionary in entry.inputs:
		var feed: GSTLayer
		if entry.samples_source:
			feed = GSTStackOps.add_layer(stack, "source/texture", GSTLayer.Kind.COLOR, false)
		elif int(input["kind"]) == GSTLayer.Kind.FIELD:
			feed = GSTStackOps.add_layer(stack, "generative/fbm", GSTLayer.Kind.FIELD, true)
		else:
			feed = GSTStackOps.add_layer(stack, "color/fill", GSTLayer.Kind.COLOR, false)
		feeds.append({"slot": String(input["name"]), "layer": feed})
	var layer: GSTLayer = GSTStackOps.add_layer(stack, entry.id, entry.kind_out, entry.coord)
	for feed: Dictionary in feeds:
		GSTStackOps.assign_slot(stack, layer.id, String(feed["slot"]), (feed["layer"] as GSTLayer).id, lib)
	return layer


func test_library_function_names_include_helpers_and_entry_functions() -> void:
	var lib: GSTLibrary = _scanned_library()
	var names: Dictionary = GSTReservedNames.library_function_names(lib)
	assert_true(names.has("hash"), "hash is a library function")
	assert_true(names.has("fbm"), "fbm is a library function")
	assert_true(names.has("snoise"), "snoise is a library function")
	assert_false(names.has("glow"), "glow is not a library function")


func test_duplicate_exposed_name_is_refused_naming_the_other_layer() -> void:
	var lib: GSTLibrary = _scanned_library()
	var ctx: Dictionary = _build(lib)
	var base: GSTLayer = ctx["base"]
	var set_result: Dictionary = GSTStackOps.set_exposed(ctx["stack"], base.id, "gain", "glow", lib)
	assert_true(set_result["ok"], "the first glow is accepted: %s" % set_result["reason"])
	var other: Dictionary = _reason(ctx, "top", "gain", "glow", lib)
	assert_false(other["ok"], "a second glow is refused")
	assert_eq(other["reason"], "\"glow\" is already exposed on l%s Fine detail strength." % String(base.id), "the duplicate reason names layer and param label")
	assert_true(_reason(ctx, "base", "gain", "glow", lib)["ok"], "re-committing the same name on the same param is accepted")


func test_name_equal_to_another_exposed_name_plus_amount_is_refused() -> void:
	var lib: GSTLibrary = _scanned_library()
	var ctx: Dictionary = _build(lib)
	var base: GSTLayer = ctx["base"]
	assert_true(GSTStackOps.set_exposed(ctx["stack"], base.id, "gain", "glow", lib)["ok"], "glow is exposed")
	var result: Dictionary = _reason(ctx, "top", "gain", "glow_amount", lib)
	assert_false(result["ok"], "glow_amount is refused")
	assert_eq(result["reason"], "\"glow_amount\" is the link amount uniform of \"glow\".", "the amount reason names the base name")


func test_name_whose_amount_uniform_equals_another_exposed_name_is_refused() -> void:
	var lib: GSTLibrary = _scanned_library()
	var ctx: Dictionary = _build(lib)
	var base: GSTLayer = ctx["base"]
	assert_true(GSTStackOps.set_exposed(ctx["stack"], base.id, "gain", "glow_amount", lib)["ok"], "glow_amount is exposed")
	var result: Dictionary = _reason(ctx, "top", "gain", "glow", lib)
	assert_false(result["ok"], "glow is refused: its amount uniform glow_amount is taken")
	assert_true(String(result["reason"]).contains("glow_amount"), "the reason names the amount uniform: %s" % result["reason"])
	assert_true(_reason(ctx, "fill", "color", "glow", lib)["ok"], "a color param has no amount uniform, so glow is accepted there")


func test_set_exposed_stores_the_name_and_a_refused_name_changes_nothing() -> void:
	var lib: GSTLibrary = _scanned_library()
	var ctx: Dictionary = _build(lib)
	var base: GSTLayer = ctx["base"]
	assert_true(GSTStackOps.set_exposed(ctx["stack"], base.id, "gain", "cloud_gain", lib)["ok"], "set_exposed accepts a valid name")
	assert_eq(base.exposed, {"gain": "cloud_gain"}, "the name is stored under the param")
	var refused: Dictionary = GSTStackOps.set_exposed(ctx["stack"], base.id, "gain", "l5", lib)
	assert_false(refused["ok"], "set_exposed refuses l5")
	assert_eq(base.exposed, {"gain": "cloud_gain"}, "a refused rename leaves the stored name")
	assert_true(GSTStackOps.set_exposed(ctx["stack"], base.id, "gain", "cloud_gain2", lib)["ok"], "a rename is accepted")
	assert_eq(base.exposed, {"gain": "cloud_gain2"}, "the rename replaces the stored name")
	assert_true(GSTStackOps.clear_exposed(ctx["stack"], base.id, "gain")["ok"], "clear_exposed succeeds")
	assert_true(base.exposed.is_empty(), "clear_exposed removes the entry")


func test_duplicate_layer_leaves_exposed_empty() -> void:
	var lib: GSTLibrary = _scanned_library()
	var ctx: Dictionary = _build(lib)
	var base: GSTLayer = ctx["base"]
	assert_true(GSTStackOps.set_exposed(ctx["stack"], base.id, "gain", "cloud_gain", lib)["ok"], "gain is exposed")
	var copy: GSTLayer = GSTStackOps.duplicate_layer(ctx["stack"], base.id, lib)
	assert_true(copy.exposed.is_empty(), "the duplicate drops exposed entries")


func test_codegen_uses_the_exposed_name_and_keeps_unexposed_names() -> void:
	var lib: GSTLibrary = _scanned_library()
	var ctx: Dictionary = _build(lib)
	var stack: GSTStack = ctx["stack"]
	var base: GSTLayer = ctx["base"]
	var before: String = GSTCodegen.generate(stack, lib)
	assert_true(GSTStackOps.set_exposed(stack, base.id, "gain", "cloud_gain", lib)["ok"], "gain is exposed")
	var result: GSTCodegenResult = GSTCodegen.generate_result(stack, lib)
	assert_true(result.ok(), "codegen succeeds: %s" % result.error)
	assert_true(result.code.contains("uniform float cloud_gain : hint_range("), "the exposed uniform is declared under its name")
	assert_false(result.code.contains("l%s_fbm_gain" % String(base.id)), "the id-based name is gone")
	assert_true(result.code.contains("l%s_fbm_octaves" % String(base.id)), "an unexposed param keeps its id-based name")
	assert_true(result.code.contains("fbm(coord%s, l%s_fbm_octaves, cloud_gain)" % [String(base.id), String(base.id)]), "the call reads the exposed uniform")
	assert_eq(_group_lines(result.code), _group_lines(before), "group_uniforms lines are unchanged")
	assert_true(GSTShaderCompile.compiles(result.code), "the exposed stack compiles")


func _group_lines(code: String) -> Array[String]:
	var out: Array[String] = []
	for line: String in code.split("\n"):
		if line.begins_with("group_uniforms"):
			out.append(line)
	return out


func test_linked_exposed_param_emits_the_amount_uniform_under_the_exposed_name() -> void:
	var lib: GSTLibrary = _scanned_library()
	var ctx: Dictionary = _build(lib)
	var stack: GSTStack = ctx["stack"]
	var top: GSTLayer = ctx["top"]
	var base: GSTLayer = ctx["base"]
	assert_true(GSTStackOps.set_param_link(stack, top.id, "gain", base.id, 0.25)["ok"], "top.gain links to base")
	assert_true(GSTStackOps.set_exposed(stack, top.id, "gain", "glow", lib)["ok"], "top.gain is exposed")
	var result: GSTCodegenResult = GSTCodegen.generate_result(stack, lib)
	assert_true(result.ok(), "codegen succeeds: %s" % result.error)
	assert_true(result.code.contains("uniform float glow : hint_range("), "the base uniform is the exposed name")
	assert_true(result.code.contains("uniform float glow_amount : hint_range(-1.0, 1.0) = 0.25;"), "the amount uniform is <exposed>_amount")
	assert_false(result.code.contains("l%s_fbm_gain" % String(top.id)), "no id-based uniform remains for the exposed linked param")
	assert_true(result.code.contains("clamp(glow + (l%s - 0.5) * glow_amount" % String(base.id)), "the link expression reads both exposed names")
	assert_true(GSTShaderCompile.compiles(result.code), "the linked exposed stack compiles")


func test_filter_template_params_use_the_exposed_name() -> void:
	var lib: GSTLibrary = _scanned_library()
	var ctx: Dictionary = _build(lib)
	var stack: GSTStack = ctx["stack"]
	var outline: GSTLayer = ctx["outline"]
	assert_true(GSTStackOps.set_exposed(stack, outline.id, "thickness", "edge_width", lib)["ok"], "thickness is exposed")
	var result: GSTCodegenResult = GSTCodegen.generate_result(stack, lib)
	assert_true(result.ok(), "codegen succeeds: %s" % result.error)
	assert_true(result.code.contains("uniform float edge_width : hint_range("), "the filter uniform uses the exposed name")
	assert_true(result.code.contains("* edge_width *"), "GST_PARAM expands to the exposed name")
	assert_false(result.code.contains("l%s_outline_thickness" % String(outline.id)), "no id-based thickness uniform remains")
	assert_true(GSTShaderCompile.compiles(result.code), "the exposed filter stack compiles")


func test_color_and_vec3_exposed_uniforms_compile() -> void:
	var lib: GSTLibrary = _scanned_library()
	var ctx: Dictionary = _build(lib)
	var stack: GSTStack = ctx["stack"]
	assert_true(GSTStackOps.set_exposed(stack, (ctx["fill"] as GSTLayer).id, "color", "tint", lib)["ok"], "fill color is exposed")
	assert_true(GSTStackOps.set_exposed(stack, (ctx["palette"] as GSTLayer).id, "a", "palette_bias", lib)["ok"], "palette a is exposed")
	stack.output_color = (ctx["palette"] as GSTLayer).id
	var result: GSTCodegenResult = GSTCodegen.generate_result(stack, lib)
	assert_true(result.ok(), "codegen succeeds: %s" % result.error)
	assert_true(result.code.contains("uniform vec4 tint : source_color"), "the color uniform is named tint")
	assert_true(result.code.contains("uniform vec3 palette_bias"), "the vec3 uniform is named palette_bias")
	assert_true(GSTShaderCompile.compiles(result.code), "the exposed color and vec3 stack compiles")


func test_material_sync_binds_values_under_the_exposed_name() -> void:
	var lib: GSTLibrary = _scanned_library()
	var ctx: Dictionary = _build(lib)
	var stack: GSTStack = ctx["stack"]
	var top: GSTLayer = ctx["top"]
	var base: GSTLayer = ctx["base"]
	assert_true(GSTStackOps.set_param_link(stack, top.id, "gain", base.id, 0.25)["ok"], "top.gain links to base")
	assert_true(GSTStackOps.set_exposed(stack, top.id, "gain", "glow", lib)["ok"], "top.gain is exposed")
	top.params["gain"] = 0.4
	var material: ShaderMaterial = ShaderMaterial.new()
	var result: GSTCodegenResult = GSTMaterialSync.sync(stack, lib, material, &"", Vector2(256.0, 256.0))
	assert_true(result.ok(), "sync succeeds: %s" % result.error)
	assert_eq(material.get_shader_parameter("glow"), 0.4, "the slider value binds under the exposed name")
	assert_eq(material.get_shader_parameter("glow_amount"), 0.25, "the amount binds under <exposed>_amount")
	assert_null(material.get_shader_parameter("l%s_fbm_gain" % String(top.id)), "no id-based uniform is bound")
	assert_eq(material.get_shader_parameter("l%s_fbm_gain" % String(base.id)), 0.5, "the unexposed layer keeps its id-based binding")


func test_exposed_name_survives_rename_reorder_header_and_tres() -> void:
	var lib: GSTLibrary = _scanned_library()
	var ctx: Dictionary = _build(lib)
	var stack: GSTStack = ctx["stack"]
	var base: GSTLayer = ctx["base"]
	assert_true(GSTStackOps.set_exposed(stack, base.id, "gain", "cloud_gain", lib)["ok"], "gain is exposed")
	base.label = "Renamed clouds"
	assert_eq(base.exposed, {"gain": "cloud_gain"}, "a layer rename leaves the exposed name")
	assert_true(GSTCodegen.generate(stack, lib).contains("uniform float cloud_gain"), "a layer rename keeps the exposed uniform")
	var moved: Dictionary = GSTStackOps.reorder_layer(stack, (ctx["fill"] as GSTLayer).id, 0)
	assert_true(moved["ok"], "reordering an unrelated layer succeeds: %s" % moved["reason"])
	assert_eq(base.exposed, {"gain": "cloud_gain"}, "a reorder leaves the exposed name")

	var parsed: Dictionary = GSTHeader.parse(GSTHeader.header_line(stack, lib), lib)
	assert_true(parsed["ok"], "the header parses: %s" % parsed["reason"])
	if parsed["ok"]:
		assert_eq(GSTStackOps.find_layer(parsed["stack"], base.id).exposed, {"gain": "cloud_gain"}, "the exposed name survives the header")

	var path: String = "user://gst_test_exposed_names.tres"
	assert_true(GSTStackIO.save(stack, path)["ok"], "the stack saves")
	var loaded: Dictionary = GSTStackIO.load(path, lib)
	assert_true(loaded["ok"], "the .tres loads: %s" % loaded["reason"])
	if loaded["ok"]:
		assert_eq(GSTStackOps.find_layer(loaded["stack"], base.id).exposed, {"gain": "cloud_gain"}, "the exposed name survives the .tres")
	DirAccess.remove_absolute(path)


func test_header_with_an_invalid_exposed_name_is_refused() -> void:
	var lib: GSTLibrary = _scanned_library()
	var ctx: Dictionary = _build(lib)
	var stack: GSTStack = ctx["stack"]
	var base: GSTLayer = ctx["base"]
	base.exposed = {"gain": "l5"}
	var parsed: Dictionary = GSTHeader.parse(GSTHeader.header_line(stack, lib), lib)
	assert_false(parsed["ok"], "the header with exposed l5 is refused")
	assert_null(parsed["stack"], "no partial stack is offered")
	var reason: String = String(parsed["reason"])
	assert_true(reason.contains("layer %s" % String(base.id)), "the reason names the layer: %s" % reason)
	assert_true(reason.contains("gain"), "the reason names the param: %s" % reason)
	assert_true(reason.contains("\"l5\" is reserved: names starting with l<digits> are layer uniforms."), "the reason carries the rule: %s" % reason)


func test_header_with_an_unknown_exposed_param_is_refused() -> void:
	var lib: GSTLibrary = _scanned_library()
	var ctx: Dictionary = _build(lib)
	var stack: GSTStack = ctx["stack"]
	var base: GSTLayer = ctx["base"]
	base.exposed = {"nope": "fine_name"}
	var parsed: Dictionary = GSTHeader.parse(GSTHeader.header_line(stack, lib), lib)
	assert_false(parsed["ok"], "an exposed entry for a param the entry lacks is refused")
	assert_true(String(parsed["reason"]).contains("nope"), "the reason names the param: %s" % parsed["reason"])


func test_reopen_refuses_an_export_with_an_invalid_exposed_name() -> void:
	var lib: GSTLibrary = _scanned_library()
	var ctx: Dictionary = _build(lib)
	var stack: GSTStack = ctx["stack"]
	var base: GSTLayer = ctx["base"]
	assert_true(GSTStackOps.set_exposed(stack, base.id, "gain", "cloud_gain", lib)["ok"], "gain is exposed")
	var code: String = GSTCodegen.generate(stack, lib)
	var path: String = "user://gst_test_exposed_reopen.gdshader"
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(code.replace("\"gain\":\"cloud_gain\"", "\"gain\":\"coord5\""))
	file.close()
	var reopened: Dictionary = GSTExport.reopen(path, lib)
	assert_false(reopened["ok"], "reopen refuses the hand-edited name")
	assert_true(String(reopened["reason"]).contains("coord5"), "the reason names the name: %s" % reopened["reason"])
	assert_true(String(reopened["reason"]).contains("coord<digits> names are coord blocks"), "the reason carries the rule: %s" % reopened["reason"])
	DirAccess.remove_absolute(path)


func test_tres_with_an_invalid_exposed_name_is_refused() -> void:
	var lib: GSTLibrary = _scanned_library()
	var ctx: Dictionary = _build(lib)
	var stack: GSTStack = ctx["stack"]
	var base: GSTLayer = ctx["base"]
	base.exposed = {"gain": "gst_x"}
	var path: String = "user://gst_test_exposed_invalid.tres"
	assert_true(GSTStackIO.save(stack, path)["ok"], "the stack saves")
	var loaded: Dictionary = GSTStackIO.load(path, lib)
	assert_false(loaded["ok"], "the .tres with exposed gst_x is refused")
	assert_null(loaded["stack"], "no partial stack is offered")
	var reason: String = String(loaded["reason"])
	assert_true(reason.contains("layer %s" % String(base.id)), "the reason names the layer: %s" % reason)
	assert_true(reason.contains("gain"), "the reason names the param: %s" % reason)
	assert_true(reason.contains("\"gst_x\" cannot start with gst_."), "the reason carries the rule: %s" % reason)
	DirAccess.remove_absolute(path)


func test_shipped_stacks_still_open_with_exposed_validation() -> void:
	var lib: GSTLibrary = _scanned_library()
	var checked: int = 0
	for dir_path: String in ["res://addons/goshade_turbo/recipes", "res://sandbox/stacks"]:
		var dir: DirAccess = DirAccess.open(dir_path)
		if dir == null:
			continue
		for file_name: String in dir.get_files():
			if not file_name.ends_with(".tres"):
				continue
			var loaded: Dictionary = GSTStackIO.load(dir_path.path_join(file_name), lib)
			assert_true(loaded["ok"], "%s loads: %s" % [file_name, loaded["reason"]])
			checked += 1
	assert_true(checked > 0, "at least one shipped stack was loaded")


## tests/run_reserved_name_checks.gd compiles `uniform float <name>;` for every
## Godot name on this engine. Compile failures of the probe shaders print engine
## ERROR lines, which the unit wrapper treats as failures, so the probe runs in
## its own process and its output stays out of this run.
func test_reserved_name_probe_confirms_the_list_on_this_engine() -> void:
	var output: Array = []
	var exit_code: int = OS.execute(OS.get_executable_path(), PackedStringArray([
		"--headless", "--path", ProjectSettings.globalize_path("res://"), "-s", RUNNER_SCRIPT,
	]), output, true)
	var combined: String = ""
	for chunk: Variant in output:
		combined += str(chunk)
	var fail_lines: Array[String] = []
	for line: String in combined.split("\n"):
		if line.begins_with("RESERVED_NAME_FAIL"):
			fail_lines.append(line.strip_edges())
	var detail: String = " (%s)" % "; ".join(fail_lines) if not fail_lines.is_empty() else ""
	assert_eq(exit_code, 0, "the probe exits 0%s" % detail)
	assert_true(combined.contains("run_reserved_name_checks: PASS"), "the probe reports PASS%s" % detail)
	assert_true(combined.contains(" compile_ok=["), "the probe records the names that compile")
