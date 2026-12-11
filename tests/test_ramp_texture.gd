extends GSTTestBase

## Field taps phase 9: color/ramp_texture, the five ramp presets, and the
## texture param `default` (docs/dev/FIELD_TAPS_reviewed.md section 10, plan
## blocker B2 option a). Real shipped manifests and preset files are loaded.

const RAMP_ENTRY_ID: String = "color/ramp_texture"
const RAMPS_DIR: String = "res://addons/goshade_turbo/ramps"
const DEFAULT_RAMP_PATH: String = "res://addons/goshade_turbo/ramps/clouds_day.tres"
const PRESET_NAMES: Array[String] = ["clouds_day", "sunset", "fire", "toon_gray", "night"]
const MISSING_RAMP_PATH: String = "res://addons/goshade_turbo/ramps/gst_test_missing_ramp.tres"
const REFERENCE_STACK_PATH: String = "res://sandbox/stacks/ref_color_ramp_texture.tres"


func _lib() -> GSTLibrary:
	var lib: GSTLibrary = GSTLibrary.new()
	lib.scan()
	return lib


func _ramp_param(entry: GSTManifestEntry) -> Dictionary:
	for param: Dictionary in entry.params:
		if String(param["name"]) == "ramp":
			return param
	return {}


func _add(stack: GSTStack, entry_id: String, lib: GSTLibrary) -> GSTLayer:
	var entry: GSTManifestEntry = lib.get_entry(entry_id)
	var layer: GSTLayer = GSTStackOps.add_layer(stack, entry_id, entry.kind_out, entry.coord)
	layer.manifest = entry
	return layer


func _undo_for(stack: GSTStack, lib: GSTLibrary, history: UndoRedo) -> GSTUndo:
	return GSTUndo.new(history, stack, lib, Callable(), Callable())


func _preset_path(name: String) -> String:
	return "%s/%s.tres" % [RAMPS_DIR, name]


## fbm l0 -> ramp_texture l1 (t = l0), output l1.
func _fbm_ramp_stack(lib: GSTLibrary) -> GSTStack:
	var stack: GSTStack = GSTStack.new()
	var gen: GSTLayer = _add(stack, "generative/fbm", lib)
	var ramp: GSTLayer = _add(stack, RAMP_ENTRY_ID, lib)
	ramp.slots["t"] = gen.id
	ramp.params["ramp"] = load(DEFAULT_RAMP_PATH) as Texture2D
	stack.output_color = ramp.id
	return stack


func test_manifest_declares_the_ramp_function_and_texture_param() -> void:
	var lib: GSTLibrary = _lib()
	var entry: GSTManifestEntry = lib.get_entry(RAMP_ENTRY_ID)
	assert_not_null(entry, "color/ramp_texture manifest is indexed")
	if entry == null:
		return
	assert_eq(entry.function, "ramp_texture", "function is ramp_texture")
	assert_eq(entry.kind_out, GSTLayer.Kind.COLOR, "kind_out is color")
	assert_false(entry.coord, "ramp_texture is an operator, not a generator")
	assert_eq(entry.inputs.size(), 1, "one input")
	assert_eq(int(entry.inputs[0]["kind"]), int(GSTLayer.Kind.FIELD), "input t is a field")
	var param: Dictionary = _ramp_param(entry)
	assert_false(param.is_empty(), "ramp param is declared")
	assert_true(GSTManifestEntry.is_texture_param(param), "ramp is a texture param")
	assert_eq(String(param.get("default", "")), DEFAULT_RAMP_PATH, "ramp default is the clouds_day path")
	assert_false(String(param.get("label", "")).is_empty(), "ramp has a label")
	assert_false(String(param.get("description", "")).is_empty(), "ramp has a description")
	assert_false(entry.source_math.is_empty(), "source_math is set")


func test_presets_load_as_constant_gradient_textures() -> void:
	var expected_bands: Dictionary = {"clouds_day": 4, "toon_gray": 3}
	for preset: String in PRESET_NAMES:
		var path: String = _preset_path(preset)
		assert_true(ResourceLoader.exists(path), "%s exists" % preset)
		var ramp: GradientTexture1D = load(path) as GradientTexture1D
		assert_not_null(ramp, "%s loads as GradientTexture1D" % preset)
		if ramp == null:
			continue
		assert_eq(int(ramp.gradient.interpolation_mode), int(Gradient.GRADIENT_INTERPOLATE_CONSTANT), "%s uses constant interpolation" % preset)
		assert_true(ramp.gradient.get_point_count() >= 3, "%s holds at least 3 bands" % preset)
		assert_eq(ramp.gradient.get_offset(0), 0.0, "%s first stop sits at 0" % preset)
		if expected_bands.has(preset):
			assert_eq(ramp.gradient.get_point_count(), int(expected_bands[preset]), "%s band count" % preset)


func test_param_default_loads_the_preset_for_the_ramp_param() -> void:
	var entry: GSTManifestEntry = _lib().get_entry(RAMP_ENTRY_ID)
	if entry == null:
		assert_not_null(entry, "color/ramp_texture manifest is indexed")
		return
	var value: Variant = GSTManifestEntry.param_default(_ramp_param(entry))
	assert_true(value is Texture2D, "param_default returns a Texture2D")
	if value is Texture2D:
		assert_eq((value as Texture2D).resource_path, DEFAULT_RAMP_PATH, "param_default is the clouds_day preset")


func test_param_default_stays_null_for_source_image_and_a_missing_default_file() -> void:
	var image: GSTManifestEntry = _lib().get_entry("source/image")
	assert_not_null(image, "source/image manifest is indexed")
	if image != null:
		assert_null(GSTManifestEntry.param_default(image.params[0]), "source/image texture param has no default")
	var missing: Dictionary = {"name": "ramp", "type": "texture", "default": MISSING_RAMP_PATH}
	assert_null(GSTManifestEntry.param_default(missing), "a default naming a missing file reads as null")
	var bare: Dictionary = {"name": "ramp", "type": "texture"}
	assert_null(GSTManifestEntry.param_default(bare), "a texture param with no default key reads as null")


func test_ramp_texture_compiles_alone_with_a_sampler_argument() -> void:
	var lib: GSTLibrary = _lib()
	var stack: GSTStack = _fbm_ramp_stack(lib)
	var code: String = GSTCodegen.generate(stack, lib)
	assert_true(code.contains("ramp_texture(float t, sampler2D ramp)"), "emits the ramp_texture function")
	assert_true(code.contains("uniform sampler2D l1_ramp_texture_ramp"), "emits the ramp sampler uniform")
	assert_true(GSTShaderCompile.compiles(code), "fbm into ramp_texture compiles")


func test_ramp_texture_compiles_inside_a_tap_closure() -> void:
	var lib: GSTLibrary = _lib()
	var stack: GSTStack = _fbm_ramp_stack(lib)
	var filter: GSTLayer = _add(stack, "filter/pixelate", lib)
	filter.slots["source"] = &"1"
	stack.output_color = filter.id
	assert_true(GSTStackOps.tap_violation(stack, lib)["ok"], "a filter over ramp_texture passes tap_violation")
	var code: String = GSTCodegen.generate(stack, lib)
	assert_true(code.contains(GSTUniformNames.tap_function(filter.id)), "the filter reads through a tap function")
	assert_true(code.contains("ramp_texture(") and code.contains("l1_ramp_texture_ramp"), "the closure calls ramp_texture with its sampler")
	assert_true(GSTShaderCompile.compiles(code), "pixelate over ramp_texture compiles")


func test_header_round_trips_the_preset_path() -> void:
	var lib: GSTLibrary = _lib()
	var stack: GSTStack = _fbm_ramp_stack(lib)
	var line: String = GSTHeader.header_line(stack)
	assert_true(line.contains("\"ramp\":\"%s\"" % DEFAULT_RAMP_PATH), "header stores the preset path: %s" % line)
	var parsed: Dictionary = GSTHeader.parse(line, lib)
	assert_true(parsed["ok"], "header parses: %s" % parsed["reason"])
	if not parsed["ok"]:
		return
	assert_true((parsed["missing_textures"] as Array).is_empty(), "no texture reported missing")
	var layer: GSTLayer = (parsed["stack"] as GSTStack).layers[1]
	var value: Variant = layer.params.get("ramp")
	assert_true(value is Texture2D, "ramp parses back as a Texture2D")
	if value is Texture2D:
		assert_eq((value as Texture2D).resource_path, DEFAULT_RAMP_PATH, "parsed ramp keeps its path")
	assert_eq(GSTHeader.header_line(parsed["stack"]), line, "reparsed stack serializes to the same header")


func test_missing_preset_path_is_listed_in_missing_textures() -> void:
	var lib: GSTLibrary = _lib()
	var line: String = GSTHeader.header_line(_fbm_ramp_stack(lib)).replace(DEFAULT_RAMP_PATH, MISSING_RAMP_PATH)
	assert_true(line.contains(MISSING_RAMP_PATH), "test header names the missing preset")
	var parsed: Dictionary = GSTHeader.parse(line, lib)
	assert_true(parsed["ok"], "header with a missing preset still parses: %s" % parsed["reason"])
	var missing: Array[String] = parsed.get("missing_textures", [] as Array[String])
	assert_eq(missing, [MISSING_RAMP_PATH] as Array[String], "the missing preset path is reported")
	var stack: GSTStack = parsed.get("stack") as GSTStack
	assert_not_null(stack, "parsed header carries a stack")
	if stack == null:
		return
	var ramp_layer: GSTLayer = stack.layers[stack.layers.size() - 1]
	assert_false(ramp_layer.params.has("ramp"), "the missing preset drops the ramp key")
	assert_eq(ramp_layer.get("ramp"), null, "an absent ramp key reads as null in the inspector, not the manifest default")


func test_add_layer_for_ui_writes_the_preset_into_params() -> void:
	var lib: GSTLibrary = _lib()
	var stack: GSTStack = GSTStack.new()
	_add(stack, "generative/fbm", lib)
	var history: UndoRedo = UndoRedo.new()
	var result: Dictionary = _undo_for(stack, lib, history).add_layer_for_ui(RAMP_ENTRY_ID)
	history.free()
	assert_true(result["ok"], "add_layer_for_ui accepts ramp_texture: %s" % result["reason"])
	if not result["ok"]:
		return
	var layer: GSTLayer = result["layer"] as GSTLayer
	var value: Variant = layer.params.get("ramp")
	assert_true(value is Texture2D, "the new layer holds the ramp texture in params")
	if value is Texture2D:
		assert_eq((value as Texture2D).resource_path, DEFAULT_RAMP_PATH, "the new layer holds the clouds_day preset")
	assert_true(GSTHeader.header_line(stack).contains(DEFAULT_RAMP_PATH), "the header of the new stack stores the preset path")


func test_add_layer_for_ui_writes_no_params_for_an_entry_without_texture_defaults() -> void:
	var lib: GSTLibrary = _lib()
	var stack: GSTStack = GSTStack.new()
	var history: UndoRedo = UndoRedo.new()
	var undo: GSTUndo = _undo_for(stack, lib, history)
	var layer: GSTLayer = undo.add_layer_for_ui("source/image")["layer"] as GSTLayer
	assert_true(layer.params.is_empty(), "source/image keeps params empty")
	var plain: GSTLayer = undo.add_layer_for_ui("generative/fbm")["layer"] as GSTLayer
	history.free()
	assert_true(plain.params.is_empty(), "fbm keeps params empty")


func test_add_below_paths_write_the_preset_into_params() -> void:
	var lib: GSTLibrary = _lib()
	var stack: GSTStack = GSTStack.new()
	_add(stack, "generative/fbm", lib)
	var consumer: GSTLayer = _add(stack, "fieldops/invert", lib)
	var history: UndoRedo = UndoRedo.new()
	var undo: GSTUndo = _undo_for(stack, lib, history)
	var below: Dictionary = undo.add_layer_below_and_wire(consumer.id, RAMP_ENTRY_ID, "x")
	assert_true(below["ok"], "add_layer_below_and_wire accepts ramp_texture: %s" % below["reason"])
	var wired: GSTLayer = stack.layers[1]
	assert_eq(wired.entry, RAMP_ENTRY_ID, "the ramp layer sits below its consumer")
	assert_true(wired.params.get("ramp") is Texture2D, "add_layer_below_and_wire writes the preset")

	var warped: GSTLayer = _add(stack, "generative/fbm", lib)
	var warp: Dictionary = undo.add_layer_below_and_wire_warp(warped.id, RAMP_ENTRY_ID, "x")
	assert_true(warp["ok"], "add_layer_below_and_wire_warp accepts ramp_texture: %s" % warp["reason"])
	history.free()
	var warp_layer: GSTLayer = GSTStackOps.find_layer(stack, warped.coord.warp_x)
	assert_not_null(warp_layer, "the warp source exists")
	if warp_layer != null:
		assert_true(warp_layer.params.get("ramp") is Texture2D, "add_layer_below_and_wire_warp writes the preset")


func test_reference_stack_loads_and_compiles() -> void:
	var lib: GSTLibrary = _lib()
	var loaded: Dictionary = GSTStackIO.load(REFERENCE_STACK_PATH, lib)
	assert_true(loaded["ok"], "ref_color_ramp_texture.tres loads: %s" % loaded["reason"])
	if not loaded["ok"]:
		return
	assert_true((loaded["missing_textures"] as Array).is_empty(), "the reference stack reports no missing texture")
	var result: GSTCodegenResult = GSTCodegen.generate_result(loaded["stack"] as GSTStack, lib)
	assert_true(result.ok(), "the reference stack generates: %s" % result.error)
	assert_true(GSTShaderCompile.compiles(result.code), "the reference stack compiles")
