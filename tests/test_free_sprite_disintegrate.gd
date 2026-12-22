extends GSTTestBase

const RECIPE: String = "res://addons/goshade_turbo/recipes/disintegrate.tres"


func test_disintegrate_recipe_and_shader() -> void:
	var lib: GSTLibrary = GSTLibrary.new()
	lib.scan()
	var entry: GSTManifestEntry = lib.get_entry("filter/disintegrate")
	assert_not_null(entry, "Disintegrate is indexed")
	if entry == null:
		return
	assert_eq(entry.function, "disintegrate", "function name")
	assert_eq(entry.kind_out, GSTLayer.Kind.COLOR, "outputs color")
	assert_true(entry.samples_source and entry.depends.is_empty(), "standalone filter")
	assert_false(entry.code.contains("GST_TEXEL"), "UV only")
	var expected: Dictionary = {"progress": [0.0, 1.0, 0.0], "spread": [0.0, 2.0, 1.0], "grain": [0.5, 2.0, 1.0]}
	assert_eq(entry.params.size(), expected.size(), "control count")
	for param: Dictionary in entry.params:
		assert_eq([param["min"], param["max"], param["default"]], expected.get(param["name"]), param["name"])
	var hash_entry: GSTManifestEntry = lib.get_entry("generative/hash")
	assert_eq(entry.source_code_url, hash_entry.source_code_url, "Hoskins source")
	assert_eq(entry.source_code_license, hash_entry.source_code_license, "Hoskins license")
	var loaded: Dictionary = GSTStackIO.load(RECIPE, lib)
	assert_true(loaded["ok"], loaded["reason"])
	if not loaded["ok"]:
		return
	var stack: GSTStack = loaded["stack"]
	assert_eq(stack.layers.size(), 2, "source and filter")
	var source: GSTLayer = stack.layers[0]
	var effect: GSTLayer = stack.layers[1]
	assert_eq([source.id, source.entry, source.coord], [&"0", "source/texture", null], "identity UV")
	assert_eq([effect.id, effect.entry, effect.slots], [&"1", entry.id, {"source": &"0"}], "direct source")
	assert_eq([stack.output_color, stack.output_alpha], [&"1", &"color_alpha"], "preserve coverage")
	assert_eq(effect.params, {"progress": 0.0, "spread": 1.0, "grain": 1.0}, "recipe defaults")
	assert_eq(effect.animation, {"progress": {"source": "manual", "amount": 1.0}}, "Manual identity")
	var code: String = GSTCodegen.generate(stack, lib)
	assert_true(GSTShaderCompile.compiles(code), "recipe compiles")
	var progress: String = "clamp(l1_disintegrate_progress + (1.0 - 0.0) * (gst_anim_input_l1_progress * gst_anim_amount_l1_progress), 0.0, 1.0)"
	assert_true(code.contains("float gst_t = %s;" % progress), "Manual input maps to clamped progress")
	for token: String in ["GST_", "TIME", "gst_anim_time", "gst_anim_seconds"]:
		assert_false(code.contains(token), "no " + token)
	assert_true(code.contains("filter/disintegrate (disintegrate): MIT, Copyright (c) 2014 David Hoskins"), "export credit")
	assert_true(code.contains("Permission is hereby granted"), "export license")
	var body: String = entry.code.replace("\t", "").replace("\n", "")
	assert_true(body.contains("if (gst_t <= 0.0) {GST_OUT = GST_SAMPLE(GST_UV);} else if (gst_t >= 1.0) {GST_OUT = vec4(0.0);} else {"), "endpoint reads precede gather")
	assert_eq(body.count("GST_SAMPLE("), 2, "one initial and one loop sample site")
	assert_true(body.find("gst_i < 24") > body.find("GST_OUT = vec4(0.0)") and body.rfind("GST_SAMPLE(") > body.find("gst_i < 24"), "bounded interior reads")


func test_disintegrate_tap_product() -> void:
	var lib: GSTLibrary = GSTLibrary.new()
	lib.scan()
	if lib.get_entry("filter/disintegrate") == null:
		return
	var stack: GSTStack = GSTStack.new()
	var fill: GSTLayer = GSTStackOps.add_layer(stack, "color/fill", GSTLayer.Kind.COLOR, false)
	var inner: GSTLayer = GSTStackOps.add_layer(stack, "filter/pixelate", GSTLayer.Kind.COLOR, false)
	var outer: GSTLayer = GSTStackOps.add_layer(stack, "filter/disintegrate", GSTLayer.Kind.COLOR, false)
	stack.output_color = outer.id
	assert_true(GSTStackOps.assign_slot(stack, inner.id, "source", fill.id, lib)["ok"], "pixelate over fill")
	assert_true(GSTStackOps.assign_slot(stack, outer.id, "source", fill.id, lib)["ok"], "filter-free generated input")
	assert_true(GSTShaderCompile.compiles(GSTCodegen.generate(stack, lib)), "generated input compiles")
	var refused: Dictionary = GSTStackOps.assign_slot(stack, outer.id, "source", inner.id, lib)
	assert_false(refused["ok"], "24 x 1 exceeds 16")
	assert_eq(outer.slots["source"], fill.id, "failed assignment preserves fill")
	outer.slots["source"] = inner.id
	var violations: Array[Dictionary] = GSTStackOps.tap_violations(stack, lib)
	assert_eq(violations, [{"key": "%s||product_cap" % outer.id, "reason": refused["reason"]}], "only product_cap refused the assignment")
