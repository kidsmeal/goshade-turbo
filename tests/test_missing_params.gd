extends GSTTestBase

## GSTLayer.missing_params through load, header and reopen (V0_3_1 plan phase 6,
## decision 49): a missing texture's path stays on the layer while the param
## stays unset. Writes only under user://.

const MISSING_PATH: String = "res://gst_test_missing_texture.png"
const TEXTURE_PATH: String = "res://addons/goshade_turbo/assets/preview_default.png"
const DIR: String = "user://gst_test_missing_params"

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


func _scanned_library() -> GSTLibrary:
	var lib: GSTLibrary = GSTLibrary.new()
	lib.scan()
	return lib


func _remove(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _write_text(path: String, text: String) -> void:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


## The missing-texture stack loaded through GSTStackIO.load.
func _missing_stack(lib: GSTLibrary) -> GSTStack:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	var path: String = DIR.path_join("missing.tres")
	_write_text(path, MISSING_TEXTURE_STACK_TRES)
	var loaded: Dictionary = GSTStackIO.load(path, lib)
	_remove(path)
	assert_true(loaded["ok"], "missing-texture stack loads: %s" % loaded["reason"])
	return loaded["stack"]


## A header line whose image layer names MISSING_PATH.
func _missing_header(lib: GSTLibrary) -> String:
	var stack: GSTStack = GSTStack.new()
	var image: GSTLayer = GSTStackOps.add_layer(stack, "source/image", GSTLayer.Kind.COLOR, true)
	image.params["image"] = load(TEXTURE_PATH) as Texture2D
	stack.output_color = image.id
	return GSTHeader.header_line(stack, lib).replace(TEXTURE_PATH, MISSING_PATH)


func test_load_fills_missing_params_and_keeps_missing_textures() -> void:
	var lib: GSTLibrary = _scanned_library()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	var path: String = DIR.path_join("load.tres")
	_write_text(path, MISSING_TEXTURE_STACK_TRES)
	var loaded: Dictionary = GSTStackIO.load(path, lib)
	_remove(path)
	assert_true(loaded["ok"], "load succeeds: %s" % loaded["reason"])
	if not loaded["ok"]:
		return
	var image: GSTLayer = (loaded["stack"] as GSTStack).layers[0]
	assert_false(image.has_param_value(&"image"), "the param is unset")
	assert_eq(image.missing_params, {"image": MISSING_PATH}, "missing_params holds the path")
	assert_eq(loaded["missing_textures"], [MISSING_PATH] as Array[String], "missing_textures is unchanged")


func test_header_parse_fills_missing_params_and_serialize_round_trips() -> void:
	var lib: GSTLibrary = _scanned_library()
	var line: String = _missing_header(lib)
	var parsed: Dictionary = GSTHeader.parse(line, lib)
	assert_true(parsed["ok"], "header parses: %s" % parsed["reason"])
	if not parsed["ok"]:
		return
	var stack: GSTStack = parsed["stack"]
	assert_eq(parsed["missing_textures"], [MISSING_PATH] as Array[String], "missing_textures lists the path")
	assert_eq(stack.layers[0].missing_params, {"image": MISSING_PATH}, "parse fills missing_params")
	assert_false(stack.layers[0].has_param_value(&"image"), "the param stays unset")
	var again: String = GSTHeader.header_line(stack, lib)
	assert_eq(again, line, "the header text is byte-identical across parse and serialize")


func test_codegen_treats_missing_param_as_unset() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = _missing_stack(lib)
	var with_entry: GSTCodegenResult = GSTCodegen.generate_result(stack, lib)
	assert_true(with_entry.ok(), "codegen succeeds: %s" % with_entry.error)
	stack.layers[0].missing_params = {}
	var without_entry: GSTCodegenResult = GSTCodegen.generate_result(stack, lib)
	var body_with: String = GSTOverwriteCheck.find_header_line(with_entry.code)["body"]
	var body_without: String = GSTOverwriteCheck.find_header_line(without_entry.code)["body"]
	assert_eq(body_with, body_without, "the body equals the body with the entry erased")


func test_export_then_reopen_keeps_entry_and_check_reports_no_difference() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = _missing_stack(lib)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	var path: String = DIR.path_join("export.gdshader")
	_remove(path)
	_remove(GSTExportMaterial.material_path(path))
	var written: Dictionary = GSTExport.write(stack, lib, path, true)
	assert_true(written["ok"], "export succeeds: %s" % written["reason"])
	assert_true((written["code"] as String).contains(MISSING_PATH), "the header carries the missing path")
	var reopened: Dictionary = GSTExport.reopen(path, lib)
	assert_true(reopened["ok"], "reopen succeeds: %s" % reopened["reason"])
	if reopened["ok"]:
		var image: GSTLayer = (reopened["stack"] as GSTStack).layers[0]
		assert_eq(image.missing_params, {"image": MISSING_PATH}, "reopen keeps the entry")
		assert_false(reopened["body_differs"], "reopen reports no body edit")
	assert_false(GSTOverwriteCheck.check(path, lib)["differs"], "the overwrite check reports no difference")
	_remove(path)
	_remove(GSTExportMaterial.material_path(path))


func test_setting_a_texture_param_erases_its_entry() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = _missing_stack(lib)
	var image: GSTLayer = stack.layers[0]
	assert_false(image.missing_params.is_empty(), "the entry exists before the set")
	image.set(&"image", load(TEXTURE_PATH) as Texture2D)
	assert_true(image.missing_params.is_empty(), "setting the texture param erases the entry")
	assert_true(image.has_param_value(&"image"), "the param holds the texture")


func test_setting_another_param_leaves_the_entry() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = _missing_stack(lib)
	var fill: GSTLayer = GSTStackOps.add_layer(stack, "color/fill", GSTLayer.Kind.COLOR, false)
	fill.manifest = lib.get_entry("color/fill")
	var image: GSTLayer = stack.layers[0]
	var other: String = String(fill.manifest.params[0]["name"])
	fill.set(StringName(other), fill.get(StringName(other)))
	assert_eq(image.missing_params, {"image": MISSING_PATH}, "another layer's set leaves the entry")
	assert_true(fill.missing_params.is_empty(), "a non-texture set adds no entry")


func test_setting_a_non_texture_param_on_the_same_layer_leaves_the_entry() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = GSTStack.new()
	var ramp: GSTLayer = GSTStackOps.add_layer(stack, "color/ramp_texture", GSTLayer.Kind.COLOR, false)
	ramp.manifest = lib.get_entry("color/ramp_texture")
	ramp.missing_params = {"ramp": MISSING_PATH}
	ramp.set(&"t", ramp.get(&"t"))
	assert_eq(ramp.missing_params, {"ramp": MISSING_PATH}, "a non-texture set on the same layer leaves the entry")
	ramp.set(&"ramp", null)
	assert_true(ramp.missing_params.is_empty(), "a texture set on the same layer erases the entry")


func test_missing_params_is_not_a_storage_property() -> void:
	var layer: GSTLayer = GSTLayer.new()
	for property: Dictionary in layer.get_property_list():
		if String(property["name"]) != "missing_params":
			continue
		assert_eq(int(property["usage"]) & PROPERTY_USAGE_STORAGE, 0, "missing_params has no storage usage")
		return
	assert_true(false, "missing_params is a script variable")
