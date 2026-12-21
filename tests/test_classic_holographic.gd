extends GSTTestBase


func test_classic_recipe_and_exposed_names() -> void:
	var lib: GSTLibrary = GSTLibrary.new()
	lib.scan()
	var path: String = "res://addons/goshade_turbo/recipes/sprite_classic_holographic.tres"
	assert_true(FileAccess.file_exists(path), "Classic Holographic shipped")
	if not FileAccess.file_exists(path):
		return
	var loaded: Dictionary = GSTStackIO.load(path, lib)
	assert_true(loaded["ok"], loaded["reason"])
	if not loaded["ok"]:
		return
	var stack: GSTStack = loaded["stack"]
	assert_eq(stack.layers.map(func(layer: GSTLayer) -> String: return layer.entry),
			["source/texture", "generative/diagonal_phase", "color/palette", "color/foil"], "Classic layer order")
	assert_eq(stack.output_alpha, &"texture", "sprite alpha")
	assert_eq(stack.coord_space, GSTStack.CoordSpace.UV, "UV space")
	for layer: GSTLayer in stack.layers:
		assert_true(layer.exposed.is_empty(), "no preset exposed names")
		assert_true(layer.params.is_empty(), "manifest defaults")
		if layer.coord != null:
			assert_eq(layer.coord.scroll, Vector2.ZERO, "no scroll")
	var phase: GSTLayer = stack.layers[1]
	assert_true(GSTManifestEntry.is_cyclic(phase.get_param_schema(&"phase_offset")), "offset wraps")
	assert_eq(phase.animation, {"phase_offset": {"source": "time", "speed": 0.5, "reverse": false,
			"phase": 0.0, "waveform": "loop", "amount": 1.0}}, "Time Loop")
	assert_eq(stack.layers[2].slots, {"t": &"1"}, "palette uses phase")
	assert_eq(stack.layers[3].slots, {"base": &"0", "palette": &"2", "phase": &"1"}, "foil inputs")
	for candidate: String in ["diagonal_phase", "blend_foil", "phase_offset", "foil_intensity", "band_width"]:
		var result: Dictionary = GSTStackOps.validate_exposed_name(stack, phase.id, "phase_offset", candidate, lib)
		assert_true(result["ok"], candidate + " remains available")
		phase.exposed["phase_offset"] = candidate
		assert_true(GSTShaderCompile.compiles(GSTCodegen.generate(stack, lib)), candidate + " compiles")
