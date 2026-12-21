extends GSTTestBase

## GSTStackIO: save/load a GSTStack .tres. Writes only under user://, never
## into the repo.
##
## _compare_stacks/_compare_layers/_compare_dict/_compare_coord
## (gst_test_base.gd) return every mismatch as a list of strings, so one run
## reports every field the round trip dropped, reordered, or coerced.


func _scanned_library() -> GSTLibrary:
	var lib: GSTLibrary = GSTLibrary.new()
	lib.scan()
	return lib


## A generator with a coord block and warp refs, an operator with slots, an
## int param (octaves must stay int through the .tres round trip), a color
## param, vec3 params, output_color, output_alpha, and a next_id gap (ids 0-4
## exist, next_id is 7, as if two layers were deleted; ids are never reused).
## Shipped manifests: generative/hash, generative/fbm, fieldops/invert,
## color/fill, color/palette.
func _build_stack(lib: GSTLibrary) -> Dictionary:
	var stack: GSTStack = GSTStack.new()

	var hash_layer: GSTLayer = GSTStackOps.add_layer(stack, "generative/hash", GSTLayer.Kind.FIELD, true)

	var fbm: GSTLayer = GSTStackOps.add_layer(stack, "generative/fbm", GSTLayer.Kind.FIELD, true)
	fbm.coord.scale = Vector2(2.0, 3.0)
	fbm.coord.offset = Vector2(0.1, -0.2)
	fbm.coord.rotation = 0.5
	fbm.coord.scroll = Vector2(0.3, 0.4)
	fbm.coord.warp_x = hash_layer.id
	fbm.coord.warp_y = &""
	fbm.coord.warp_strength = 0.6
	fbm.params["octaves"] = 6

	var invert: GSTLayer = GSTStackOps.add_layer(stack, "fieldops/invert", GSTLayer.Kind.FIELD, false)
	GSTStackOps.assign_slot(stack, invert.id, "x", fbm.id, lib)

	var fill: GSTLayer = GSTStackOps.add_layer(stack, "color/fill", GSTLayer.Kind.COLOR, false)
	fill.params["color"] = Color(0.2, 0.4, 0.6, 0.9)

	var palette: GSTLayer = GSTStackOps.add_layer(stack, "color/palette", GSTLayer.Kind.COLOR, false)
	GSTStackOps.assign_slot(stack, palette.id, "t", invert.id, lib)
	palette.params["a"] = Vector3(0.1, 0.2, 0.3)
	palette.params["b"] = Vector3(0.4, 0.5, 0.6)
	palette.params["c"] = Vector3(1.5, 1.0, 0.5)
	palette.params["d"] = Vector3(0.0, 0.33, 0.67)

	stack.output_color = palette.id
	stack.output_alpha = invert.id
	stack.next_id = 7 # gap: ids 5 and 6 never existed (deleted before save)

	return {
		"stack": stack, "hash": hash_layer, "fbm": fbm, "invert": invert,
		"fill": fill, "palette": palette,
	}


func test_save_and_load_round_trips_every_field() -> void:
	var lib: GSTLibrary = _scanned_library()
	var ctx: Dictionary = _build_stack(lib)
	var stack: GSTStack = ctx["stack"]
	var path: String = "user://gst_test_stack_io_roundtrip.tres"

	var save_result: Dictionary = GSTStackIO.save(stack, path)
	assert_true(save_result["ok"], "save succeeds: %s" % save_result["reason"])

	var load_result: Dictionary = GSTStackIO.load(path, lib)
	assert_true(load_result["ok"], "load succeeds: %s" % load_result["reason"])
	var loaded: GSTStack = load_result["stack"]
	assert_not_null(loaded, "load returns a stack")
	if loaded == null:
		DirAccess.remove_absolute(path)
		return

	var mismatches: Array[String] = _compare_stacks(stack, loaded)
	assert_true(mismatches.is_empty(), "round trip field mismatches (%d): %s" % [mismatches.size(), mismatches])

	assert_eq(loaded.layers[0].manifest, lib.get_entry("generative/hash"), "manifest is re-resolved from the library on load (hash)")
	assert_eq(loaded.layers[1].manifest, lib.get_entry("generative/fbm"), "manifest is re-resolved from the library on load (fbm)")
	assert_eq(loaded.layers[2].manifest, lib.get_entry("fieldops/invert"), "manifest is re-resolved from the library on load (invert)")
	assert_eq(loaded.layers[3].manifest, lib.get_entry("color/fill"), "manifest is re-resolved from the library on load (fill)")
	assert_eq(loaded.layers[4].manifest, lib.get_entry("color/palette"), "manifest is re-resolved from the library on load (palette)")

	DirAccess.remove_absolute(path)


func test_load_refuses_unresolved_entry() -> void:
	var lib: GSTLibrary = _scanned_library()
	var ctx: Dictionary = _build_stack(lib)
	var stack: GSTStack = ctx["stack"]
	var path: String = "user://gst_test_stack_io_unresolved.tres"

	var save_result: Dictionary = GSTStackIO.save(stack, path)
	assert_true(save_result["ok"], "save succeeds: %s" % save_result["reason"])

	var empty_lib: GSTLibrary = GSTLibrary.new() # never scanned: every entry is unresolved
	var load_result: Dictionary = GSTStackIO.load(path, empty_lib)
	assert_false(load_result["ok"], "load against a library with no entries is refused")
	assert_true(load_result["reason"].contains("generative/hash") or load_result["reason"].contains("unresolved"), "refusal reason names the unresolved entry: %s" % load_result["reason"])

	DirAccess.remove_absolute(path)


## A stack resource file as v0.1 saved it: fbm wired into invert, no
## label/enabled/param_links properties, no schema field. Decision 23.
const V0_1_STACK_TRES: String = """[gd_resource type="Resource" script_class="GSTStack" format=3]

[ext_resource type="Script" path="res://addons/goshade_turbo/model/gst_layer.gd" id="1_layer"]
[ext_resource type="Script" path="res://addons/goshade_turbo/model/gst_coord_block.gd" id="2_coord"]
[ext_resource type="Script" path="res://addons/goshade_turbo/model/gst_stack.gd" id="3_stack"]

[sub_resource type="Resource" id="Resource_coord"]
script = ExtResource("2_coord")

[sub_resource type="Resource" id="Resource_fbm"]
script = ExtResource("1_layer")
id = &"0"
entry = "generative/fbm"
params = {
"octaves": 6
}
coord = SubResource("Resource_coord")

[sub_resource type="Resource" id="Resource_invert"]
script = ExtResource("1_layer")
id = &"1"
entry = "fieldops/invert"
slots = {
"x": &"0"
}

[resource]
script = ExtResource("3_stack")
layers = Array[ExtResource("1_layer")]([SubResource("Resource_fbm"), SubResource("Resource_invert")])
output_color = &"1"
next_id = 2
"""


func test_v0_1_stack_file_loads_with_v0_2_fields_at_default() -> void:
	var lib: GSTLibrary = _scanned_library()
	var path: String = "user://gst_test_stack_io_v0_1.tres"
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(V0_1_STACK_TRES)
	file.close()

	var load_result: Dictionary = GSTStackIO.load(path, lib)
	assert_true(load_result["ok"], "v0.1 stack resource file loads: %s" % load_result["reason"])
	if load_result["ok"]:
		var stack: GSTStack = load_result["stack"]
		assert_eq(stack.layers.size(), 2, "v0.1 file keeps its layers")
		assert_eq(stack.layers[0].params.get("octaves"), 6, "v0.1 params survive the load")
		for layer: GSTLayer in stack.layers:
			assert_eq(layer.label, "", "layer %s label defaults to empty" % String(layer.id))
			assert_true(layer.enabled, "layer %s enabled defaults to true" % String(layer.id))
			assert_true(layer.param_links.is_empty(), "layer %s param_links defaults to empty" % String(layer.id))
	DirAccess.remove_absolute(path)


## Default-field omission is a header rule (V0_2_DESIGN_reviewed.md, tested in
## test_header_roundtrip.gd). The `.tres` text is ResourceSaver output: Godot 4.4 writes
## default-valued script exports, 4.6.2 omits them, so it is not asserted here.
func test_v0_2_fields_round_trip_and_stack_carries_no_schema() -> void:
	var lib: GSTLibrary = _scanned_library()
	var ctx: Dictionary = _build_stack(lib)
	var stack: GSTStack = ctx["stack"]
	var path: String = "user://gst_test_stack_io_v0_2.tres"

	GSTStackIO.save(stack, path)
	var default_text: String = FileAccess.get_file_as_string(path)
	assert_false(default_text.contains("schema"), "a stack .tres carries no schema field")

	var hash_layer: GSTLayer = ctx["hash"]
	var fbm: GSTLayer = ctx["fbm"]
	var invert: GSTLayer = ctx["invert"]
	fbm.label = "clouds base"
	invert.enabled = false
	fbm.param_links = {"gain": {"target": hash_layer.id, "amount": 0.5}}
	var save_result: Dictionary = GSTStackIO.save(stack, path)
	assert_true(save_result["ok"], "save succeeds: %s" % save_result["reason"])

	var load_result: Dictionary = GSTStackIO.load(path, lib)
	assert_true(load_result["ok"], "load succeeds: %s" % load_result["reason"])
	if load_result["ok"]:
		var loaded: GSTStack = load_result["stack"]
		var loaded_fbm: GSTLayer = GSTStackOps.find_layer(loaded, fbm.id)
		var loaded_invert: GSTLayer = GSTStackOps.find_layer(loaded, invert.id)
		assert_eq(loaded_fbm.label, "clouds base", "label survives save/load")
		assert_false(loaded_invert.enabled, "enabled false survives save/load")
		var link: Dictionary = loaded_fbm.param_links.get("gain", {})
		assert_eq(link.get("target"), hash_layer.id, "link target survives save/load")
		assert_true(typeof(link.get("target")) == TYPE_STRING_NAME, "link target loads as StringName")
		assert_eq(link.get("amount"), 0.5, "link amount survives save/load")
	DirAccess.remove_absolute(path)


## An imported project texture used as the source/image `image` value.
const TEXTURE_PATH: String = "res://addons/goshade_turbo/assets/preview_default.png"
## A texture path that names no file.
const MISSING_TEXTURE_PATH: String = "res://gst_test_missing_texture.png"


func test_texture_param_saves_as_ext_resource_and_loads_back() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = GSTStack.new()
	var image: GSTLayer = GSTStackOps.add_layer(stack, "source/image", GSTLayer.Kind.COLOR, true)
	image.params["image"] = load(TEXTURE_PATH) as Texture2D
	stack.output_color = image.id
	var path: String = "user://gst_test_stack_io_texture.tres"

	var save_result: Dictionary = GSTStackIO.save(stack, path)
	assert_true(save_result["ok"], "save succeeds: %s" % save_result["reason"])
	var text: String = FileAccess.get_file_as_string(path)
	assert_true(text.contains("[ext_resource type=\"Texture2D\"") and text.contains(TEXTURE_PATH), "the stack resource file stores the texture as an ExtResource")

	var load_result: Dictionary = GSTStackIO.load(path, lib)
	assert_true(load_result["ok"], "load succeeds: %s" % load_result["reason"])
	assert_true((load_result.get("missing_textures", [""]) as Array).is_empty(), "no texture is reported missing")
	if load_result["ok"]:
		var loaded: GSTLayer = (load_result["stack"] as GSTStack).layers[0]
		var value: Variant = loaded.params.get("image")
		assert_true(value is Texture2D, "the texture param loads as a Texture2D")
		if value is Texture2D:
			assert_eq((value as Texture2D).resource_path, TEXTURE_PATH, "the loaded texture keeps its path")
	DirAccess.remove_absolute(path)


## A source/image layer whose texture ExtResource names a missing file.
const MISSING_TEXTURE_STACK_TRES: String = """[gd_resource type="Resource" script_class="GSTStack" load_steps=6 format=3]

[ext_resource type="Script" path="res://addons/goshade_turbo/model/gst_layer.gd" id="1_layer"]
[ext_resource type="Script" path="res://addons/goshade_turbo/model/gst_coord_block.gd" id="2_coord"]
[ext_resource type="Script" path="res://addons/goshade_turbo/model/gst_stack.gd" id="3_stack"]
[ext_resource type="Texture2D" path="res://gst_test_missing_texture.png" id="4_tex"]

[sub_resource type="Resource" id="Resource_coord"]
script = ExtResource("2_coord")

[sub_resource type="Resource" id="Resource_image"]
script = ExtResource("1_layer")
id = &"0"
entry = "source/image"
kind_out = 1
params = {
"image": ExtResource("4_tex")
}
coord = SubResource("Resource_coord")

[resource]
script = ExtResource("3_stack")
layers = Array[ExtResource("1_layer")]([SubResource("Resource_image")])
output_color = &"0"
next_id = 1
"""


## Decision 27: the stack still opens, the param is unset (absent, so it
## reads null), and the path is reported. The run_codegen_tests wrapper
## fails on any "ERROR:" line, so a pass also proves the load printed none.
func test_missing_texture_ext_resource_loads_with_path_reported() -> void:
	var lib: GSTLibrary = _scanned_library()
	var path: String = "user://gst_test_stack_io_missing_texture.tres"
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(MISSING_TEXTURE_STACK_TRES)
	file.close()

	var load_result: Dictionary = GSTStackIO.load(path, lib)
	assert_true(load_result["ok"], "a stack with a missing texture ExtResource loads: %s" % load_result["reason"])
	var missing: Array[String] = load_result.get("missing_textures", [] as Array[String])
	assert_eq(missing, [MISSING_TEXTURE_PATH] as Array[String], "the missing texture path is reported")
	if load_result["ok"]:
		var image: GSTLayer = (load_result["stack"] as GSTStack).layers[0]
		assert_false(image.has_param_value(&"image"), "the missing texture param is left unset")
		assert_eq(image.get(&"image"), null, "the unset texture param reads null")
	assert_false(FileAccess.file_exists(GSTStackIO.SUBSTITUTED_PATH), "the substituted temp copy is removed")
	print("test_missing_texture_ext_resource_loads_with_path_reported: ok=%s, missing_textures=%s" % [load_result["ok"], missing])
	DirAccess.remove_absolute(path)


func test_texture_param_exposes_native_texture2d_property() -> void:
	var lib: GSTLibrary = _scanned_library()
	var image: GSTLayer = GSTStackOps.add_layer(GSTStack.new(), "source/image", GSTLayer.Kind.COLOR, true)
	image.manifest = lib.get_entry(image.entry)
	var property_info: Dictionary = {}
	for property: Dictionary in image.get_property_list():
		if String(property.get("name", "")) == "image":
			property_info = property
	assert_eq(int(property_info.get("type", -1)), TYPE_OBJECT, "texture param is a TYPE_OBJECT property")
	assert_eq(int(property_info.get("hint", -1)), PROPERTY_HINT_RESOURCE_TYPE, "texture param carries PROPERTY_HINT_RESOURCE_TYPE")
	assert_eq(String(property_info.get("hint_string", "")), "Texture2D", "texture param hint string is Texture2D")
	assert_eq(image.get(&"image"), null, "an absent texture param reads null")
	var texture: Texture2D = load(TEXTURE_PATH) as Texture2D
	image.set(&"image", texture)
	assert_eq(image.params.get("image"), texture, "a Texture2D write stores the resource")


func test_editor_metadata_does_not_enter_saved_resources() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = _build_stack(lib)["stack"] as GSTStack
	var path: String = "user://gst_test_labels_storage.tres"
	for layer: GSTLayer in stack.layers:
		layer.manifest = lib.get_entry(layer.entry)
	var saved: Dictionary = GSTStackIO.save(stack, path)
	assert_true(saved["ok"], "save stack with labeled manifests: %s" % saved["reason"])
	var labeled_text: String = FileAccess.get_file_as_string(path)
	for layer: GSTLayer in stack.layers:
		layer.manifest = null
	saved = GSTStackIO.save(stack, path)
	assert_true(saved["ok"], "save stack without runtime manifests: %s" % saved["reason"])
	assert_eq(FileAccess.get_file_as_string(path), labeled_text, "runtime manifest metadata does not alter serialized resource bytes")
	var loaded: Dictionary = GSTStackIO.load(path, lib)
	assert_true(loaded["ok"], "load retains stored property keys after bookkeeping is hidden")
	if loaded["ok"]:
		assert_true(_compare_stacks(stack, loaded["stack"]).is_empty(), "hidden storage fields and original parameter keys survive save/load")
	DirAccess.remove_absolute(path)


func test_palette_color_center_uses_color_editor_without_changing_vec3_schema() -> void:
	var lib: GSTLibrary = _scanned_library()
	var entry: GSTManifestEntry = lib.get_entry("color/palette")
	var stack: GSTStack = GSTStack.new()
	var palette: GSTLayer = GSTStackOps.add_layer(stack, "color/palette", GSTLayer.Kind.COLOR, false)
	palette.manifest = entry
	var a_schema: Dictionary = {}
	for param: Dictionary in entry.params:
		if String(param.get("name", "")) == "a":
			a_schema = param
	var property_info: Dictionary = {}
	var vector_properties: Array[String] = []
	for property: Dictionary in palette.get_property_list():
		var property_name: String = String(property.get("name", ""))
		if property_name == "a":
			property_info = property
		elif int(property.get("type", -1)) == TYPE_VECTOR3:
			vector_properties.append(property_name)
	vector_properties.sort()
	assert_eq(String(a_schema.get("type", "")), "vec3", "palette a retains its vec3 shader/storage schema")
	assert_eq(String(a_schema.get("editor", "")), "color_rgb", "palette a opts into the RGB color editor")
	assert_eq(int(property_info.get("type", -1)), TYPE_COLOR, "palette a exposes a Color dynamic editor property")
	assert_eq(int(property_info.get("hint", -1)), PROPERTY_HINT_COLOR_NO_ALPHA, "palette a color editor has no alpha channel")
	assert_eq(vector_properties, ["b", "c", "d"], "palette b/c/d remain Vector3 editor properties")


func test_palette_color_center_access_preserves_rgb_and_ignores_alpha() -> void:
	var lib: GSTLibrary = _scanned_library()
	var palette: GSTLayer = GSTStackOps.add_layer(GSTStack.new(), "color/palette", GSTLayer.Kind.COLOR, false)
	palette.manifest = lib.get_entry(palette.entry)
	var default_value: Variant = palette.get(&"a")
	assert_true(default_value is Color, "palette a reads its raw vec3 default through a Color editor value")
	assert_eq(default_value, Color(0.5, 0.5, 0.5, 1.0), "palette a default preserves RGB and supplies opaque editor alpha")
	var raw_value: Vector3 = Vector3(-0.25, 1.75, 3.5)
	palette.set(&"a", raw_value)
	assert_eq(palette.params.get("a"), raw_value, "a direct Vector3 write remains accepted and raw")
	assert_eq(palette.get(&"a"), Color(raw_value.x, raw_value.y, raw_value.z, 1.0), "negative and HDR Vector3 components survive the Color read adapter")
	var editor_value: Color = Color(-0.5, 2.25, 4.0, 0.125)
	palette.set(&"a", editor_value)
	assert_true(palette.params.get("a") is Vector3, "a Color editor write is normalized to Vector3 backing storage")
	assert_eq(palette.params.get("a"), Vector3(editor_value.r, editor_value.g, editor_value.b), "Color alpha is ignored while negative and HDR RGB are preserved")
	assert_eq(palette.get(&"a"), Color(editor_value.r, editor_value.g, editor_value.b, 1.0), "the adapted read remains opaque without clamping RGB")


func test_palette_color_center_reads_do_not_mutate_and_color_writes_round_trip_as_vec3() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = GSTStack.new()
	var source: GSTLayer = GSTStackOps.add_layer(stack, "generative/hash", GSTLayer.Kind.FIELD, true)
	source.manifest = lib.get_entry(source.entry)
	var palette: GSTLayer = GSTStackOps.add_layer(stack, "color/palette", GSTLayer.Kind.COLOR, false)
	palette.manifest = lib.get_entry(palette.entry)
	GSTStackOps.assign_slot(stack, palette.id, "t", source.id, lib)
	var raw_before: Dictionary = palette.params.duplicate(true)
	var header_before: String = GSTHeader.header_line(stack)
	var shader_before: String = GSTCodegen.generate(stack, lib)
	var unused_editor_read: Variant = palette.get(&"a")
	assert_true(unused_editor_read is Color, "palette a can be read through the editor adapter")
	assert_eq(palette.params, raw_before, "reading palette a does not insert or rewrite a raw param key")
	assert_eq(GSTHeader.header_line(stack), header_before, "reading palette a leaves the serialized header byte-identical")
	assert_eq(GSTCodegen.generate(stack, lib), shader_before, "reading palette a leaves generated shader text byte-identical")

	var written: Color = Color(1.4, -0.2, 0.625, 0.05)
	palette.set(&"a", written)
	var expected_raw: Vector3 = Vector3(written.r, written.g, written.b)
	var path: String = "user://gst_test_palette_color_center_roundtrip.tres"
	var saved: Dictionary = GSTStackIO.save(stack, path)
	assert_true(saved["ok"], "palette color-center stack saves: %s" % saved["reason"])
	var loaded_result: Dictionary = GSTStackIO.load(path, lib)
	assert_true(loaded_result["ok"], "palette color-center stack reloads: %s" % loaded_result["reason"])
	if loaded_result["ok"]:
		var loaded_palette: GSTLayer = (loaded_result["stack"] as GSTStack).layers[1]
		assert_true(loaded_palette.params.get("a") is Vector3, "saved palette a reloads as Vector3 backing storage")
		assert_eq(loaded_palette.params.get("a"), expected_raw, "saved palette a preserves the written RGB vector")
		assert_eq(loaded_palette.get(&"a"), Color(expected_raw.x, expected_raw.y, expected_raw.z, 1.0), "reloaded palette a exposes the matching opaque Color")
	var header_result: Dictionary = GSTHeader.parse(GSTHeader.header_line(stack), lib)
	assert_true(header_result["ok"], "palette color-center shader header parses")
	if header_result["ok"]:
		var header_palette: GSTLayer = (header_result["stack"] as GSTStack).layers[1]
		assert_true(header_palette.params.get("a") is Vector3, "shader header keeps palette a as a three-component vector")
		assert_eq(header_palette.params.get("a"), expected_raw, "shader header preserves the written palette RGB vector")
	assert_true(GSTCodegen.generate(stack, lib).contains("uniform vec3 l%s_palette_a" % String(palette.id)), "palette a remains a vec3 shader uniform after a Color editor write")
	DirAccess.remove_absolute(path)


## Schema 4 fields round trip through the stack .tres (test_schema_4.gd covers
## the default-omission and header sides).
func test_v0_3_layer_fields_round_trip_through_the_tres() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = GSTStack.new()
	var tex: GSTLayer = GSTStackOps.add_layer(stack, "source/texture", GSTLayer.Kind.COLOR)
	var blur: GSTLayer = GSTStackOps.add_layer(stack, "filter/box_blur", GSTLayer.Kind.COLOR, false)
	GSTStackOps.assign_slot(stack, blur.id, "source", tex.id, lib)
	blur.unit = &"texel"
	blur.exposed = {"radius": "blur_radius"}
	var path: String = "user://gst_test_stack_io_v0_3.tres"
	var save_result: Dictionary = GSTStackIO.save(stack, path)
	assert_true(save_result["ok"], "save succeeds: %s" % save_result["reason"])
	var load_result: Dictionary = GSTStackIO.load(path, lib)
	assert_true(load_result["ok"], "load succeeds: %s" % load_result["reason"])
	if load_result["ok"]:
		var loaded_blur: GSTLayer = GSTStackOps.find_layer(load_result["stack"], blur.id)
		assert_eq(loaded_blur.unit, &"texel", "unit survives save/load")
		assert_eq(loaded_blur.exposed, {"radius": "blur_radius"}, "exposed survives save/load")
		var loaded_tex: GSTLayer = GSTStackOps.find_layer(load_result["stack"], tex.id)
		assert_eq(loaded_tex.unit, &"uv", "an untouched layer reads uv")
		assert_true(loaded_tex.exposed.is_empty(), "an untouched layer reads empty exposed")
	DirAccess.remove_absolute(path)


func test_load_refuses_an_invalid_exposed_name_naming_layer_param_and_rule() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = GSTStack.new()
	var fbm: GSTLayer = GSTStackOps.add_layer(stack, "generative/fbm", GSTLayer.Kind.FIELD, true)
	fbm.exposed = {"gain": "a__b"}
	var path: String = "user://gst_test_stack_io_exposed_invalid.tres"
	assert_true(GSTStackIO.save(stack, path)["ok"], "save succeeds")
	var load_result: Dictionary = GSTStackIO.load(path, lib)
	assert_false(load_result["ok"], "a stack with exposed a__b is refused")
	assert_null(load_result["stack"], "no partial stack is offered")
	var reason: String = String(load_result["reason"])
	assert_true(reason.contains("layer %s" % String(fbm.id)) and reason.contains("gain") and reason.contains("\"a__b\" cannot contain __."), "the reason names layer, param and rule: %s" % reason)
	DirAccess.remove_absolute(path)


func test_shipped_stack_animation_save_load_recovery_and_refusal() -> void:
	var lib: GSTLibrary = _scanned_library()
	var opened: Dictionary = GSTStackIO.load("res://sandbox/stacks/ref_generative_clock.tres", lib)
	assert_true(opened["ok"], opened["reason"])
	var stack: GSTStack = opened["stack"]
	var clock: GSTLayer = stack.layers[1]
	assert_true(clock.animation.is_empty(), "legacy resource has no animation")
	clock.animation = {"wave": {"source": "manual", "amount": 0.75}}
	var path: String = "user://gst_animation.tres"
	assert_true(GSTStackIO.save(stack, path)["ok"], "animated save")
	var reopened: Dictionary = GSTStackIO.load(path, lib)
	assert_true(reopened["ok"], reopened["reason"])
	assert_eq(reopened["stack"].layers[1].animation, clock.animation, "integer binding reopened")
	var dir: String = "user://gst_animation_recovery"
	var record: Dictionary = GSTDocumentRecovery.write_record(dir, stack, "", false, "", false, false)
	assert_true(record["ok"], record["reason"])
	var recovery: Dictionary = GSTDocumentRecovery.load_all(dir, lib)
	assert_eq(recovery["records"][0]["stack"].layers[1].animation, clock.animation, "recovery preserves bindings")
	GSTDocumentRecovery.remove_record(dir, record["record_id"])
	var before: String = FileAccess.get_file_as_string(path)
	clock.animation["wave"]["amount"] = -2.0
	var refused: Dictionary = GSTStackIO.save(stack, path)
	assert_false(refused["ok"], "refuse invalid save")
	assert_true(refused["reason"].contains("layer 1") and refused["reason"].contains("wave"), refused["reason"])
	assert_eq(FileAccess.get_file_as_string(path), before, "existing file untouched")
	assert_eq(ResourceSaver.save(stack, path), OK, "create invalid input")
	var invalid: Dictionary = GSTStackIO.load(path, lib)
	assert_false(invalid["ok"], "refuse invalid resource")
	assert_null(invalid["stack"], "no partial stack")
	assert_true(invalid["reason"].contains("layer 1") and invalid["reason"].contains("wave"), invalid["reason"])
	DirAccess.remove_absolute(path)
