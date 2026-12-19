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


func _image_layer_stack(entries: Array[Dictionary]) -> GSTStack:
	var stack: GSTStack = GSTStack.new()
	var last: GSTLayer = null
	for entry: Dictionary in entries:
		last = GSTStackOps.add_layer(stack, "source/image", GSTLayer.Kind.COLOR, last == null)
		last.missing_params = entry.duplicate()
	stack.output_color = last.id
	return stack


func _path(stem: String) -> String:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	return DIR.path_join("%s.tres" % stem)


func _clean_tres(path: String) -> void:
	GSTSafeWrite.clear_fault()
	for suffix: String in ["", GSTSafeWrite.TMP_SUFFIX, GSTSafeWrite.BAK_SUFFIX]:
		_remove(path + suffix)


func _ids_of(text: String, kind: String) -> Array[String]:
	var ids: Array[String] = []
	var regex: RegEx = RegEx.create_from_string("(?m)^\\[%s [^\\]]*?id=\"([^\"]*)\"" % kind)
	for found: RegExMatch in regex.search_all(text):
		ids.append(found.get_string(1))
	return ids


## ResourceSaver draws a fresh random ext_resource id on every save; replacing
## each by its position makes two saves of one stack comparable.
func _with_positional_ids(text: String) -> String:
	var out: String = text
	var position: int = 0
	for id: String in _ids_of(text, "ext_resource"):
		out = out.replace("\"%s\"" % id, "\"ext%d\"" % position)
		position += 1
	return out


func _texture_ext_lines(text: String) -> Array[String]:
	var lines: Array[String] = []
	for line: String in text.split("\n"):
		if line.begins_with("[ext_resource type=\"Texture2D\""):
			lines.append(line)
	return lines


func test_save_then_load_keeps_the_entry() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = _missing_stack(lib)
	var path: String = _path("round_trip")
	var saved: Dictionary = GSTStackIO.save(stack, path)
	assert_true(saved["ok"], "save succeeds: %s" % saved["reason"])
	var loaded: Dictionary = GSTStackIO.load(path, lib)
	assert_true(loaded["ok"], "reload succeeds: %s" % loaded["reason"])
	if loaded["ok"]:
		assert_eq(loaded["missing_textures"], [MISSING_PATH] as Array[String], "missing_textures lists the path again")
		assert_eq((loaded["stack"] as GSTStack).layers[0].missing_params, {"image": MISSING_PATH}, "missing_params holds the path again")
	_clean_tres(path)


func test_saved_text_has_one_ext_resource_per_entry_without_uid_and_a_distinct_id() -> void:
	var stack: GSTStack = _image_layer_stack([{"image": MISSING_PATH}])
	var path: String = _path("text")
	var reference_path: String = _path("text_reference")
	assert_eq(ResourceSaver.save(stack, reference_path), OK, "reference save")
	var reference_ids: Array[String] = _ids_of(FileAccess.get_file_as_string(reference_path), "ext_resource")
	reference_ids.append_array(_ids_of(FileAccess.get_file_as_string(reference_path), "sub_resource"))
	var saved: Dictionary = GSTStackIO.save(stack, path)
	assert_true(saved["ok"], "save succeeds: %s" % saved["reason"])
	var text: String = FileAccess.get_file_as_string(path)
	var lines: Array[String] = _texture_ext_lines(text)
	assert_eq(lines.size(), 1, "one Texture2D ext_resource")
	if lines.size() == 1:
		assert_true(lines[0].contains("path=\"%s\"" % MISSING_PATH), "the line carries the path: %s" % lines[0])
		assert_false(lines[0].contains("uid="), "no uid attribute")
		var ids: Array[String] = _ids_of(lines[0], "ext_resource")
		assert_eq(ids.size(), 1, "the line has an id")
		assert_false(ids[0] in reference_ids, "the injected id is distinct from every ResourceSaver id")
		assert_true(text.contains("\"image\": ExtResource(\"%s\")" % ids[0]), "params references the id")
	var all_ext: Array[String] = _ids_of(text, "ext_resource")
	var unique: Dictionary = {}
	for id: String in all_ext:
		unique[id] = true
	assert_eq(unique.size(), all_ext.size(), "every ext_resource id is unique")
	var reference_text: String = FileAccess.get_file_as_string(reference_path)
	var header: String = text.split("\n")[0]
	var reference_header: String = reference_text.split("\n")[0]
	var steps: RegEx = RegEx.create_from_string("load_steps=(\\d+)")
	var header_steps: RegExMatch = steps.search(header)
	var reference_steps: RegExMatch = steps.search(reference_header)
	if reference_steps != null:
		assert_not_null(header_steps, "load_steps stays where the engine writes it")
		if header_steps != null:
			assert_eq(int(header_steps.get_string(1)), int(reference_steps.get_string(1)) + 1, "load_steps counts the injected ext_resource")
	else:
		assert_null(header_steps, "load_steps stays absent where the engine omits it")
	_clean_tres(path)
	_clean_tres(reference_path)


func test_several_layers_and_several_entries_per_layer_survive() -> void:
	var lib: GSTLibrary = _scanned_library()
	var other: String = "res://gst_test_missing_texture_other.png"
	var third: String = "res://gst_test_missing_texture_third.png"
	var stack: GSTStack = _image_layer_stack([
		{"image": MISSING_PATH, "image_b": other},
		{"image": third},
	])
	var path: String = _path("several")
	var saved: Dictionary = GSTStackIO.save(stack, path)
	assert_true(saved["ok"], "save succeeds: %s" % saved["reason"])
	assert_eq(_texture_ext_lines(FileAccess.get_file_as_string(path)).size(), 3, "three Texture2D ext_resources")
	var loaded: Dictionary = GSTStackIO.load(path, lib)
	assert_true(loaded["ok"], "reload succeeds: %s" % loaded["reason"])
	if loaded["ok"]:
		var layers: Array[GSTLayer] = (loaded["stack"] as GSTStack).layers
		assert_eq(layers[0].missing_params, {"image": MISSING_PATH, "image_b": other}, "first layer keeps both entries")
		assert_eq(layers[1].missing_params, {"image": third}, "second layer keeps its entry")
	_clean_tres(path)


func test_a_layer_with_real_params_keeps_them_beside_the_entry() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = GSTStack.new()
	var ramp: GSTLayer = GSTStackOps.add_layer(stack, "color/ramp_texture", GSTLayer.Kind.COLOR, true)
	ramp.manifest = lib.get_entry("color/ramp_texture")
	ramp.params["t"] = 0.25
	ramp.missing_params = {"ramp": MISSING_PATH}
	stack.output_color = ramp.id
	var path: String = _path("beside")
	var saved: Dictionary = GSTStackIO.save(stack, path)
	assert_true(saved["ok"], "save succeeds: %s" % saved["reason"])
	var loaded: Dictionary = GSTStackIO.load(path, lib)
	assert_true(loaded["ok"], "reload succeeds: %s" % loaded["reason"])
	if loaded["ok"]:
		var back: GSTLayer = (loaded["stack"] as GSTStack).layers[0]
		assert_eq(back.missing_params, {"ramp": MISSING_PATH}, "entry survives")
		assert_eq(back.params.get("t"), 0.25, "the real param survives")
	_clean_tres(path)


func test_a_stack_with_no_entry_saves_the_resource_saver_bytes_alone() -> void:
	var stack: GSTStack = _image_layer_stack([{}])
	var path: String = _path("no_entry")
	var reference_path: String = _path("no_entry_reference")
	assert_eq(ResourceSaver.save(stack, reference_path), OK, "reference save")
	var saved: Dictionary = GSTStackIO.save(stack, path)
	assert_true(saved["ok"], "save succeeds: %s" % saved["reason"])
	assert_eq(_with_positional_ids(FileAccess.get_file_as_string(path)), _with_positional_ids(FileAccess.get_file_as_string(reference_path)), "text equals the ResourceSaver output")
	assert_false(FileAccess.file_exists(path + GSTSafeWrite.TMP_SUFFIX), "no tmp")
	assert_false(FileAccess.file_exists(path + GSTSafeWrite.BAK_SUFFIX), "no bak")
	_clean_tres(path)
	_clean_tres(reference_path)


func test_write_back_faults_leave_the_previous_file_unchanged_and_a_retry_writes_the_entry() -> void:
	var lib: GSTLibrary = _scanned_library()
	var faults: Array[Dictionary] = [
		{"step": "stage", "n": 1}, {"step": "verify", "n": 1}, {"step": "rename", "n": 1}, {"step": "rename", "n": 2},
	]
	var steps: Array[String] = ["stage", "verify", "backup", "replace"]
	var first_steps: Array[String] = ["stage", "verify", "replace", ""]
	var other: String = "res://gst_test_missing_texture_other.png"
	var path: String = _path("fault")
	for i: int in faults.size():
		var label: String = str(faults[i])
		var stack: GSTStack = _image_layer_stack([{"image": MISSING_PATH}])

		_clean_tres(path)
		GSTSafeWrite.fault = faults[i]
		var first: Dictionary = GSTStackIO.save(stack, path)
		GSTSafeWrite.clear_fault()
		if not first_steps[i].is_empty():
			assert_false(first["ok"], "%s: a first save reports failure" % label)
			assert_true(String(first["reason"]).contains(first_steps[i]), "%s: reason names '%s': %s" % [label, first_steps[i], first["reason"]])
			assert_true(String(first["reason"]).contains(MISSING_PATH), "%s: reason names the path not written: %s" % [label, first["reason"]])
			assert_false(FileAccess.file_exists(path), "%s: a first save leaves no .tres" % label)
		_clean_tres(path)
		assert_false(FileAccess.file_exists(GSTStackIO.STAGING_PATH), "%s: no staging file" % label)

		var seeded: Dictionary = GSTStackIO.save(stack, path)
		assert_true(seeded["ok"], "%s: seed save: %s" % [label, seeded["reason"]])
		var before: PackedByteArray = FileAccess.get_file_as_bytes(path)
		var changed: GSTStack = _image_layer_stack([{"image": other}])
		GSTSafeWrite.clear_fault()
		GSTSafeWrite.fault = faults[i]
		var failed: Dictionary = GSTStackIO.save(changed, path)
		GSTSafeWrite.clear_fault()
		assert_false(failed["ok"], "%s: save over an existing file reports failure" % label)
		assert_true(String(failed["reason"]).contains(steps[i]), "%s: reason names '%s': %s" % [label, steps[i], failed["reason"]])
		assert_eq(FileAccess.get_file_as_bytes(path), before, "%s: the existing .tres is byte-unchanged" % label)
		var intact: Dictionary = GSTStackIO.load(path, lib)
		assert_true(intact["ok"], "%s: the .tres loads: %s" % [label, intact["reason"]])
		if intact["ok"]:
			assert_eq((intact["stack"] as GSTStack).layers[0].missing_params, {"image": MISSING_PATH}, "%s: the old reference is still there" % label)
		assert_false(FileAccess.file_exists(path + GSTSafeWrite.TMP_SUFFIX), "%s: no tmp after the second failure" % label)
		assert_false(FileAccess.file_exists(path + GSTSafeWrite.BAK_SUFFIX), "%s: no bak after the second failure" % label)

		var retry: Dictionary = GSTStackIO.save(changed, path)
		assert_true(retry["ok"], "%s: retry succeeds: %s" % [label, retry["reason"]])
		assert_true(FileAccess.get_file_as_string(path).contains("path=\"%s\"" % other), "%s: the retry writes the entry" % label)
	_clean_tres(path)


func test_a_backup_left_beside_the_stack_refuses_the_save_and_names_it() -> void:
	var stack: GSTStack = _image_layer_stack([{"image": MISSING_PATH}])
	var path: String = _path("bak_refuse")
	_clean_tres(path)
	assert_true(GSTStackIO.save(stack, path)["ok"], "seed save")
	var before: PackedByteArray = FileAccess.get_file_as_bytes(path)
	_write_text(path + GSTSafeWrite.BAK_SUFFIX, "previous file")
	var result: Dictionary = GSTStackIO.save(_image_layer_stack([{"image": "res://gst_test_missing_texture_other.png"}]), path)
	assert_false(result["ok"], "save reports failure")
	assert_true(String(result["reason"]).contains(path + GSTSafeWrite.BAK_SUFFIX), "reason names the backup: %s" % result["reason"])
	assert_eq(FileAccess.get_file_as_bytes(path), before, "the previous .tres is byte-unchanged")
	assert_eq(FileAccess.get_file_as_string(path + GSTSafeWrite.BAK_SUFFIX), "previous file", "the backup is untouched")
	_clean_tres(path)


func test_a_save_over_a_file_with_a_uid_keeps_it() -> void:
	var stack: GSTStack = _image_layer_stack([{"image": MISSING_PATH}])
	var path: String = _path("keep_uid")
	_clean_tres(path)
	assert_true(GSTStackIO.save(stack, path)["ok"], "seed save")
	var text: String = FileAccess.get_file_as_string(path)
	assert_true(text.contains(" format=3"), "header has the attribute the test edits")
	_write_text(path, text.replace(" format=3", " format=3 uid=\"uid://gsttestmissingparams1\""))
	var result: Dictionary = GSTStackIO.save(stack, path)
	assert_true(result["ok"], "save succeeds: %s" % result["reason"])
	var header: String = FileAccess.get_file_as_string(path).split("\n")[0]
	assert_true(header.contains("uid=\"uid://gsttestmissingparams1\""), "the saved header keeps the uid: %s" % header)
	_clean_tres(path)


func test_recovery_write_record_then_load_all_keeps_the_entry() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = _missing_stack(lib)
	var dir: String = "user://gst_test_missing_params_recovery"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var written: Dictionary = GSTDocumentRecovery.write_record(dir, stack, "", false, "", false, false)
	assert_true(written["ok"], "write_record succeeds: %s" % written["reason"])
	var all: Dictionary = GSTDocumentRecovery.load_all(dir, lib)
	var found: bool = false
	for record: Dictionary in all.get("records", []):
		if String(record.get("id", "")) != String(written["record_id"]) or not record.has("stack"):
			continue
		found = true
		assert_eq((record["stack"] as GSTStack).layers[0].missing_params, {"image": MISSING_PATH}, "the recovered stack holds the entry")
	assert_true(found, "the record loads: %s" % str(all.get("reason", "")))
	for file: String in DirAccess.get_files_at(dir):
		_remove(dir.path_join(file))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(dir))


func test_the_restored_texture_resolves_on_reload() -> void:
	var lib: GSTLibrary = _scanned_library()
	var texture_path: String = DIR.path_join("restored_texture.tres")
	_remove(texture_path)
	var stack: GSTStack = _image_layer_stack([{"image": texture_path}])
	var path: String = _path("restored")
	var saved: Dictionary = GSTStackIO.save(stack, path)
	assert_true(saved["ok"], "save succeeds: %s" % saved["reason"])
	var absent: Dictionary = GSTStackIO.load(path, lib)
	assert_true(absent["ok"], "load with the texture absent: %s" % absent["reason"])
	if absent["ok"]:
		assert_eq(absent["missing_textures"], [texture_path] as Array[String], "absent: reported")
	assert_eq(ResourceSaver.save(GradientTexture2D.new(), texture_path), OK, "texture file restored")
	var restored: Dictionary = GSTStackIO.load(path, lib)
	assert_true(restored["ok"], "load with the texture restored: %s" % restored["reason"])
	if restored["ok"]:
		var image: GSTLayer = (restored["stack"] as GSTStack).layers[0]
		assert_true(restored["missing_textures"].is_empty(), "restored: missing_textures empty")
		assert_true(image.missing_params.is_empty(), "restored: missing_params empty")
		assert_true(image.has_param_value(&"image"), "restored: the param holds the texture")
	_remove(texture_path)
	_clean_tres(path)


func test_missing_params_is_not_a_storage_property() -> void:
	var layer: GSTLayer = GSTLayer.new()
	for property: Dictionary in layer.get_property_list():
		if String(property["name"]) != "missing_params":
			continue
		assert_eq(int(property["usage"]) & PROPERTY_USAGE_STORAGE, 0, "missing_params has no storage usage")
		return
	assert_true(false, "missing_params is a script variable")


func _undo_for(stack: GSTStack, lib: GSTLibrary, history: UndoRedo) -> GSTUndo:
	return GSTUndo.new(history, stack, lib, Callable(), Callable())


func test_duplicate_copies_missing_params_as_a_separate_dictionary() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = _missing_stack(lib)
	var original: GSTLayer = stack.layers[0]
	var copy: GSTLayer = GSTStackOps.duplicate_layer(stack, original.id, lib)
	assert_eq(copy.missing_params, {"image": MISSING_PATH}, "the copy holds an equal entry")
	copy.missing_params["image"] = "res://other.png"
	assert_eq(original.missing_params, {"image": MISSING_PATH}, "the dictionaries are separate")


func test_remove_layer_undo_keeps_the_entry() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = _missing_stack(lib)
	var history: UndoRedo = UndoRedo.new()
	var undo: GSTUndo = _undo_for(stack, lib, history)
	var image: GSTLayer = stack.layers[0]
	undo.remove_layer(image.id)
	assert_true(stack.layers.is_empty(), "the layer is removed")
	history.undo()
	assert_eq(stack.layers.size(), 1, "undo reinserts the layer")
	assert_eq(stack.layers[0].missing_params, {"image": MISSING_PATH}, "the reinserted layer keeps its entry")
	history.free()


func test_texture_set_undo_restores_entry_and_fingerprint_redo_clears_it() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = _missing_stack(lib)
	var history: UndoRedo = UndoRedo.new()
	var undo: GSTUndo = _undo_for(stack, lib, history)
	var image: GSTLayer = stack.layers[0]
	var baseline: String = GSTDocument.compute_fingerprint(stack)
	var texture: Texture2D = load(TEXTURE_PATH) as Texture2D
	var old_missing: String = String(image.missing_params.get("image", ""))
	image.set(&"image", texture)
	undo.commit_property_change(image, &"image", null, texture, Callable(), false, old_missing)
	assert_true(image.missing_params.is_empty(), "the set erased the entry")
	assert_true(GSTDocument.compute_fingerprint(stack) != baseline, "the fingerprint moved")
	history.undo()
	assert_false(image.has_param_value(&"image"), "undo: the param key is absent")
	assert_eq(image.missing_params, {"image": MISSING_PATH}, "undo: the entry is back")
	assert_eq(GSTDocument.compute_fingerprint(stack), baseline, "undo: the fingerprint equals the baseline")
	history.redo()
	assert_true(image.has_param_value(&"image"), "redo: the param holds the texture")
	assert_true(image.missing_params.is_empty(), "redo: the entry is cleared")
	history.free()


func test_no_op_gesture_on_a_missing_texture_row_leaves_the_entry() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = _missing_stack(lib)
	var history: UndoRedo = UndoRedo.new()
	var undo: GSTUndo = _undo_for(stack, lib, history)
	var image: GSTLayer = stack.layers[0]
	var baseline: String = GSTDocument.compute_fingerprint(stack)
	image.set(&"image", null)
	assert_true(image.missing_params.is_empty(), "the live write erased the entry")
	undo.commit_property_change(image, &"image", null, null, Callable(), false, MISSING_PATH)
	assert_eq(image.missing_params, {"image": MISSING_PATH}, "the no-op finish re-adds the entry")
	assert_false(image.has_param_value(&"image"), "the param key is absent again")
	assert_eq(GSTDocument.compute_fingerprint(stack), baseline, "the fingerprint equals the baseline")
	history.free()


func test_restore_absent_param_re_adds_the_missing_path() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = _missing_stack(lib)
	var image: GSTLayer = stack.layers[0]
	image.set(&"image", null)
	GSTUndo.restore_absent_param(image, &"image", MISSING_PATH)
	assert_false(image.has_param_value(&"image"), "the column's no-op restore erases the param key")
	assert_eq(image.missing_params, {"image": MISSING_PATH}, "the column's no-op restore re-adds the entry")


func test_fingerprint_changes_when_an_entry_is_added_or_removed() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = _missing_stack(lib)
	var with_entry: String = GSTDocument.compute_fingerprint(stack)
	stack.layers[0].missing_params = {}
	var without_entry: String = GSTDocument.compute_fingerprint(stack)
	assert_true(with_entry != without_entry, "removing the entry changes the fingerprint")
	stack.layers[0].missing_params = {"image": MISSING_PATH}
	assert_eq(GSTDocument.compute_fingerprint(stack), with_entry, "adding it back restores the fingerprint")
	stack.layers[0].missing_params = {"image": "res://other.png"}
	assert_true(GSTDocument.compute_fingerprint(stack) != with_entry, "a different path changes the fingerprint")
