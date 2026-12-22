extends GSTTestBase

## Round-trip proof for the RECIPE_NAMES recipes under
## addons/goshade_turbo/recipes/: each saves and reloads with every field
## intact (GSTStackIO, gst_test_base.gd's _compare_stacks), exports and
## reopens from its own header with a byte-equal re-codegen body (GSTExport,
## through the real file write/reopen path), and its generated shader
## compiles alone, with TIME emitted only by sprite_holographic and clouds
## (the recipes with a nonzero coord scroll).

const RECIPE_NAMES: Array[String] = ["disintegrate", "dissolve", "sprite_holographic", "outline", "clouds"]
const RECIPE_DIR: String = "res://addons/goshade_turbo/recipes"
const STACKS_DIR: String = "res://sandbox/stacks"


func _scanned_library() -> GSTLibrary:
	var lib: GSTLibrary = GSTLibrary.new()
	lib.scan()
	return lib


func _recipe_path(name: String) -> String:
	return "%s/%s.tres" % [RECIPE_DIR, name]


func _load_recipe(name: String, lib: GSTLibrary) -> GSTStack:
	var load_result: Dictionary = GSTStackIO.load(_recipe_path(name), lib)
	assert_true(load_result["ok"], "%s: recipe loads: %s" % [name, load_result["reason"]])
	return load_result["stack"] as GSTStack


func test_recipes_save_and_load_round_trip_every_field() -> void:
	var lib: GSTLibrary = _scanned_library()
	for name: String in RECIPE_NAMES:
		var stack: GSTStack = _load_recipe(name, lib)
		if stack == null:
			continue

		var temp_path: String = "user://gst_test_recipe_roundtrip_%s.tres" % name
		var save_result: Dictionary = GSTStackIO.save(stack, temp_path)
		assert_true(save_result["ok"], "%s: save succeeds: %s" % [name, save_result["reason"]])

		var reload_result: Dictionary = GSTStackIO.load(temp_path, lib)
		assert_true(reload_result["ok"], "%s: reload succeeds: %s" % [name, reload_result["reason"]])
		if reload_result["ok"]:
			var mismatches: Array[String] = _compare_stacks(stack, reload_result["stack"])
			assert_true(mismatches.is_empty(), "%s: round trip field mismatches (%d): %s" % [name, mismatches.size(), mismatches])

		DirAccess.remove_absolute(temp_path)


## Save as Recipe path (decision 33): a stack saved into a user recipes
## folder created on demand reloads with every field equal.
func test_stack_saved_to_user_recipes_folder_reloads_equal() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = _load_recipe("dissolve", lib)
	if stack == null:
		return
	var user_dir: String = "user://gst_test_user_recipes/nested"
	var made: Error = DirAccess.make_dir_recursive_absolute(user_dir)
	assert_eq(made, OK, "user recipes folder created: %s" % error_string(made))
	var path: String = user_dir.path_join("dissolve.tres")
	var save_result: Dictionary = GSTStackIO.save(stack, path)
	assert_true(save_result["ok"], "save into user folder succeeds: %s" % save_result["reason"])

	var reload_result: Dictionary = GSTStackIO.load(path, lib)
	assert_true(reload_result["ok"], "reload from user folder succeeds: %s" % reload_result["reason"])
	if reload_result["ok"]:
		var mismatches: Array[String] = _compare_stacks(stack, reload_result["stack"])
		assert_true(mismatches.is_empty(), "user folder round trip field mismatches (%d): %s" % [mismatches.size(), mismatches])

	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(user_dir)
	DirAccess.remove_absolute(user_dir.get_base_dir())


## Export, parse the header back into a stack, re-codegen: the body compares
## byte-equal to the exported body. Uses the real GSTExport.write/reopen file
## path; tests/test_header_roundtrip.gd covers the in-memory GSTHeader.parse
## path.
func test_recipes_export_reopen_and_recodegen_are_byte_equal() -> void:
	var lib: GSTLibrary = _scanned_library()
	for name: String in RECIPE_NAMES:
		var stack: GSTStack = _load_recipe(name, lib)
		if stack == null:
			continue

		var export_path: String = "user://gst_test_recipe_roundtrip_%s.gdshader" % name
		var write_result: Dictionary = GSTExport.write(stack, lib, export_path, true)
		assert_true(write_result["ok"], "%s: export write succeeds: %s" % [name, write_result["reason"]])

		var reopen_result: Dictionary = GSTExport.reopen(export_path, lib)
		assert_true(reopen_result["ok"], "%s: reopen succeeds: %s" % [name, reopen_result["reason"]])
		assert_false(reopen_result["body_differs"], "%s: reopened body matches a fresh codegen of its own header" % name)

		if reopen_result["ok"]:
			var recodegen_result: GSTCodegenResult = GSTCodegen.generate_result(reopen_result["stack"], lib)
			assert_true(recodegen_result.ok(), "%s: re-codegen of the reopened stack succeeds: %s" % [name, recodegen_result.error])
			var exported_text: String = _read_text(export_path)
			assert_eq(recodegen_result.code, exported_text, "%s: re-codegen body is byte-equal to the exported file" % name)

		_remove_with_uid(export_path)


## Every recipe's generated shader compiles alone; TIME is emitted only by
## sprite_holographic (stripes layer) and clouds (noise layers), which carry a
## nonzero coord.scroll (TIME and the scroll uniform are both emitted or both
## absent).
func test_every_recipe_compiles_and_time_emission_matches_scroll() -> void:
	var lib: GSTLibrary = _scanned_library()
	var expect_time: Dictionary = {
		"disintegrate": false,
		"dissolve": false,
		"sprite_holographic": true,
		"outline": false,
		"clouds": true,
	}
	for name: String in RECIPE_NAMES:
		var stack: GSTStack = _load_recipe(name, lib)
		if stack == null:
			continue

		var result: GSTCodegenResult = GSTCodegen.generate_result(stack, lib)
		assert_true(result.ok(), "%s: codegen succeeds: %s" % [name, result.error])
		if not result.ok():
			continue

		assert_true(GSTShaderCompile.compiles(result.code), "%s: generated shader compiles" % name)

		var has_time: bool = result.code.contains("TIME")
		assert_eq(has_time, expect_time[name], "%s: TIME emission (expect %s)" % [name, expect_time[name]])


func _tres_paths(dir_path: String) -> Array[String]:
	var paths: Array[String] = []
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return paths
	dir.list_dir_begin()
	var entry_name: String = dir.get_next()
	while entry_name != "":
		if not dir.current_is_dir() and entry_name.ends_with(".tres"):
			paths.append(dir_path.path_join(entry_name))
		entry_name = dir.get_next()
	dir.list_dir_end()
	paths.sort()
	return paths


func _find_param_schema(entry: GSTManifestEntry, param_name: String) -> Variant:
	for param: Dictionary in entry.params:
		if String(param["name"]) == param_name:
			return param
	return null


## Every float and int param stored in a recipe or reference stack (every
## .tres under addons/goshade_turbo/recipes/ and sandbox/stacks/) lies inside
## its manifest [min, max] inclusive, and every stored param name exists in
## the manifest's param schema. PROPERTY_HINT_RANGE clamps the inspector
## slider to the manifest range, so a stored value outside it snaps the
## recipe on first touch. Every violation is reported in one assertion
## message.
func test_every_stored_param_stays_inside_its_manifest_range() -> void:
	var lib: GSTLibrary = _scanned_library()
	var paths: Array[String] = _tres_paths(RECIPE_DIR)
	paths.append_array(_tres_paths(STACKS_DIR))
	assert_true(paths.size() > 0, "at least one recipe or reference stack to check")

	var violations: Array[String] = []
	for path: String in paths:
		var load_result: Dictionary = GSTStackIO.load(path, lib)
		if not load_result["ok"]:
			violations.append("%s: failed to load: %s" % [path, load_result.get("reason", "")])
			continue
		var stack: GSTStack = load_result["stack"]
		for layer: GSTLayer in stack.layers:
			var entry: GSTManifestEntry = lib.get_entry(layer.entry)
			if entry == null:
				violations.append("%s layer %s: entry '%s' not found in library" % [path, String(layer.id), layer.entry])
				continue
			for param_name: Variant in layer.params.keys():
				var schema: Variant = _find_param_schema(entry, String(param_name))
				if schema == null:
					violations.append("%s layer %s (%s): param '%s' not in manifest %s" % [path, String(layer.id), layer.entry, param_name, entry.id])
					continue
				var param: Dictionary = schema
				var param_type: String = String(param.get("type", ""))
				if param_type != "float" and param_type != "int":
					continue
				var value: Variant = layer.params[param_name]
				var bounds: Dictionary = GSTManifestEntry.param_range(param, layer.unit)
				var min_v: float = float(bounds["min"])
				var max_v: float = float(bounds["max"])
				var value_f: float = float(value)
				if value_f < min_v or value_f > max_v:
					violations.append("%s layer %s (%s) param '%s' = %s outside %s range [%s, %s]" % [path, String(layer.id), layer.entry, param_name, value, layer.unit, min_v, max_v])

	assert_true(violations.is_empty(), "every stored param inside its range for the layer unit and every param name known (%d violations): %s" % [violations.size(), violations])


func _read_text(path: String) -> String:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return ""
	var text: String = file.get_as_text()
	file.close()
	return text


func _remove_with_uid(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	var uid_path: String = path + ".uid"
	if FileAccess.file_exists(uid_path):
		DirAccess.remove_absolute(uid_path)
