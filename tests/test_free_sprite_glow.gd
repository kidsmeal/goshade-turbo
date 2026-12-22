extends GSTTestBase

const RECIPE: String = "res://addons/goshade_turbo/recipes/sprite_glow.tres"
const FILTER: String = "filter/sprite_glow"


func test_sprite_glow_recipe_and_shader() -> void:
	var lib: GSTLibrary = GSTLibrary.new()
	lib.scan()
	var entry: GSTManifestEntry = lib.get_entry(FILTER)
	assert_not_null(entry, "Sprite Glow is indexed")
	if entry == null:
		return
	assert_eq(entry.function, "sprite_glow", "function name")
	assert_eq(entry.kind_out, GSTLayer.Kind.COLOR, "outputs color")
	assert_true(entry.samples_source, "samples the input")
	var expected: Dictionary = {
		"glow_color": Color(1, 0.85, 0.4, 1), "radius": 3.0, "intensity": 0.55,
		"rim": 0.94, "pulse_depth": 0.0, "pulse_level": 0.0,
	}
	assert_eq(entry.params.size(), expected.size(), "control count")
	for param: Dictionary in entry.params:
		var key: String = param["name"]
		if key == "glow_color":
			assert_eq([param["type"], param["default"]], ["color", expected[key]], "RGBA control")
			continue
		assert_eq(param["type"], "float", key)
		if key == "radius":
			assert_eq(GSTManifestEntry.param_range(param, &"texel"), {"min": 1.0, "max": 5.0, "default": 3.0}, "source pixels")
			assert_eq(GSTManifestEntry.param_range(param, &"uv"), {"min": 1.0 / 128, "max": 5.0 / 128, "default": 3.0 / 128}, "UV grid")
		else:
			assert_eq([param["min"], param["max"], param["default"]], [0.0, 1.0, expected.get(key)], key)
	var loaded: Dictionary = GSTStackIO.load(RECIPE, lib)
	assert_true(loaded["ok"], loaded["reason"])
	if not loaded["ok"]:
		return
	var stack: GSTStack = loaded["stack"]
	assert_eq(stack.layers.size(), 2, "source and filter")
	var source: GSTLayer = stack.layers[0]
	var effect: GSTLayer = stack.layers[1]
	assert_eq([source.id, source.entry, source.coord], [&"0", "source/texture", null], "identity UV")
	assert_eq([effect.id, effect.entry, effect.slots, effect.unit], [&"1", FILTER, {"source": &"0"}, &"texel"], "direct source")
	assert_eq([stack.output_color, stack.output_alpha], [&"1", &"color_alpha"], "preserve coverage")
	assert_eq(effect.params, expected, "study B")
	var binding: Dictionary = GSTAnimation.defaults(effect, "pulse_level", "time")
	assert_eq(binding, {"source": "time", "speed": 0.5, "reverse": false, "phase": 0.0, "waveform": "pulse", "amount": 1.0}, "Time defaults")
	assert_eq(effect.animation, {"pulse_level": binding}, "animated pulse")
	var code: String = GSTCodegen.generate(stack, lib)
	assert_true(GSTShaderCompile.compiles(code), "texel recipe compiles")
	assert_true(code.contains("return gst_anim_time < 0.0 ? TIME : gst_anim_time;"), "frozen seconds")
	assert_true(code.contains("(0.5 - 0.5 * cos(TAU * (gst_anim_seconds() * gst_anim_speed_l1_pulse_level + gst_anim_phase_l1_pulse_level))) * gst_anim_amount_l1_pulse_level"), "pulse from shared seconds")
	assert_true(code.contains("l1_sprite_glow_radius * (TEXTURE_PIXEL_SIZE"), "texel radius")


func test_sprite_glow_creation_and_loaded_uv() -> void:
	var lib: GSTLibrary = GSTLibrary.new()
	lib.scan()
	if lib.get_entry(FILTER) == null:
		return
	var stack: GSTStack = GSTStack.new()
	var history: UndoRedo = UndoRedo.new()
	var undo: GSTUndo = GSTUndo.new(history, stack, lib, Callable(), Callable())
	assert_true(undo.add_layer_for_ui("source/texture")["ok"], "add texture")
	assert_true(undo.add_layer_for_ui(FILTER)["ok"], "add Sprite Glow")
	history.free()
	var effect: GSTLayer = stack.layers[1]
	assert_eq(effect.unit, &"texel", "new layer starts in source pixels")
	effect.unit = &"uv"
	effect.params["radius"] = 0.03125
	var path: String = "user://gst_sprite_glow_uv.tres"
	assert_true(GSTStackIO.save(stack, path)["ok"], "save UV")
	var loaded: Dictionary = GSTStackIO.load(path, lib)
	DirAccess.remove_absolute(path)
	assert_true(loaded["ok"], loaded["reason"])
	if not loaded["ok"]:
		return
	var restored: GSTStack = loaded["stack"]
	assert_eq([restored.layers[1].unit, restored.layers[1].params["radius"]], [&"uv", 0.03125], "unconverted UV")
	var code: String = GSTCodegen.generate(restored, lib)
	assert_true(GSTShaderCompile.compiles(code), "UV shader compiles")
	assert_true(code.contains("l1_sprite_glow_radius * vec2(1.0)") and code.contains("vec2(1.0 / 128.0)"), "normalized grid")
	var parsed: Dictionary = GSTHeader.parse(GSTOverwriteCheck.find_header_line(code)["line"], lib)
	assert_true(parsed["ok"], parsed["reason"])
	if parsed["ok"]:
		var recovered: GSTLayer = parsed["stack"].layers[1]
		assert_eq([recovered.unit, recovered.params["radius"]], [&"uv", 0.03125], "header retains UV")


func test_sprite_glow_tap_product() -> void:
	var lib: GSTLibrary = GSTLibrary.new()
	lib.scan()
	if lib.get_entry(FILTER) == null:
		return
	var stack: GSTStack = GSTStack.new()
	var fill: GSTLayer = GSTStackOps.add_layer(stack, "color/fill", GSTLayer.Kind.COLOR, false)
	var inner: GSTLayer = GSTStackOps.add_layer(stack, "filter/pixelate", GSTLayer.Kind.COLOR, false)
	var outer: GSTLayer = GSTStackOps.add_layer(stack, FILTER, GSTLayer.Kind.COLOR, false)
	outer.unit = &"texel"
	stack.output_color = outer.id
	assert_true(GSTStackOps.assign_slot(stack, inner.id, "source", fill.id, lib)["ok"], "pixelate over fill")
	assert_true(GSTStackOps.assign_slot(stack, outer.id, "source", fill.id, lib)["ok"], "filter-free generated input")
	assert_true(GSTShaderCompile.compiles(GSTCodegen.generate(stack, lib)), "generated input compiles")
	var refused: Dictionary = GSTStackOps.assign_slot(stack, outer.id, "source", inner.id, lib)
	assert_false(refused["ok"], "122 x 1 exceeds 16")
	assert_eq(outer.slots["source"], fill.id, "failed assignment preserves fill")
	outer.slots["source"] = inner.id
	var violations: Array[Dictionary] = GSTStackOps.tap_violations(stack, lib)
	assert_eq(violations, [{"key": "%s||product_cap" % outer.id, "reason": refused["reason"]}], "only product_cap refused the assignment")
