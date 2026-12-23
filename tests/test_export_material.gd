extends GSTTestBase

## GSTExportMaterial and GSTExport.write's material step (V0_3 plan phase 10,
## decision 41). Writes only under user://, never into the repo.

const CLOUDS_PATH: String = "res://addons/goshade_turbo/recipes/clouds.tres"
const DIR: String = "user://gst_test_export_material"


func _scanned_library() -> GSTLibrary:
	var lib: GSTLibrary = GSTLibrary.new()
	lib.scan()
	return lib


func _clouds(lib: GSTLibrary) -> GSTStack:
	var loaded: Dictionary = GSTStackIO.load(CLOUDS_PATH, lib)
	assert_true(loaded["ok"], "clouds recipe loads: %s" % loaded["reason"])
	return loaded["stack"]


func _shader_path(stem: String) -> String:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	return "%s/%s.gdshader" % [DIR, stem]


func _remove(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _fresh(stem: String) -> String:
	var shader_path: String = _shader_path(stem)
	_remove(shader_path)
	_remove(GSTExportMaterial.material_path(shader_path))
	return shader_path


func _load_material(path: String) -> ShaderMaterial:
	return ResourceLoader.load(path, "ShaderMaterial", ResourceLoader.CACHE_MODE_IGNORE) as ShaderMaterial


## `{texture: [uniform names], slider: [uniform names]}` for every layer param.
func _uniform_split(stack: GSTStack, lib: GSTLibrary) -> Dictionary:
	var textures: Array[String] = []
	var sliders: Array[String] = []
	for layer: GSTLayer in stack.layers:
		var entry: GSTManifestEntry = lib.get_entry(layer.entry)
		for param: Dictionary in entry.params:
			var uniform_name: String = GSTUniformNames.param_uniform(layer.id, entry.function, param["name"])
			if GSTManifestEntry.is_texture_param(param):
				textures.append(uniform_name)
			else:
				sliders.append(uniform_name)
	return {"texture": textures, "slider": sliders}


## Uniform names of every `shader_parameter/` line in the .tres at `path`
## (ResourceSaver writes one per declared uniform, so a null or default counts).
func _param_lines(path: String) -> Array[String]:
	var names: Array[String] = []
	for line: String in FileAccess.get_file_as_string(path).split("\n"):
		if line.begins_with("shader_parameter/"):
			names.append(line.substr("shader_parameter/".length(), line.find(" = ") - "shader_parameter/".length()))
	return names


func test_material_path_sits_beside_the_shader() -> void:
	assert_eq(GSTExportMaterial.material_path("res://fx/clouds.gdshader"), "res://fx/clouds_material.tres", "name and folder")
	assert_eq(GSTExportMaterial.material_path("user://a/b.gdshader"), "user://a/b_material.tres", "user path")


func test_material_name_does_not_collide_with_a_saved_stack() -> void:
	var lib: GSTLibrary = _scanned_library()
	var shader_path: String = _fresh("collide")
	var stack_path: String = "%s/collide.tres" % DIR
	var saved: Dictionary = GSTStackIO.save(_clouds(lib), stack_path)
	assert_true(saved["ok"], "stack saved: %s" % saved["reason"])
	var before: String = FileAccess.get_file_as_string(stack_path)
	var result: Dictionary = GSTExport.write(_clouds(lib), lib, shader_path, true)
	assert_true(result["ok"], "export ok: %s" % result["reason"])
	assert_ne_path(result["material_path"], stack_path, "material path differs from the saved stack")
	assert_eq(FileAccess.get_file_as_string(stack_path), before, "saved stack file untouched")
	assert_true(FileAccess.file_exists(result["material_path"]), "material written")


func assert_ne_path(actual: String, other: String, message: String) -> void:
	assert_true(actual != other, "%s (%s)" % [message, actual])


func test_export_write_writes_the_material_beside_the_shader() -> void:
	var lib: GSTLibrary = _scanned_library()
	var shader_path: String = _fresh("beside")
	var result: Dictionary = GSTExport.write(_clouds(lib), lib, shader_path, true)
	assert_true(result["ok"], "export ok: %s" % result["reason"])
	assert_eq(result["material_path"], "%s/beside_material.tres" % DIR, "result carries material_path")
	assert_true(FileAccess.file_exists(result["material_path"]), "material file exists")


func test_material_shader_is_the_exported_gdshader_by_path() -> void:
	var lib: GSTLibrary = _scanned_library()
	var shader_path: String = _fresh("bypath")
	GSTExport.write(_clouds(lib), lib, shader_path, true)
	var material: ShaderMaterial = _load_material(GSTExportMaterial.material_path(shader_path))
	assert_not_null(material, "material loads as a ShaderMaterial")
	assert_eq(material.shader.resource_path, shader_path, "shader resource path")
	var text: String = FileAccess.get_file_as_string(GSTExportMaterial.material_path(shader_path))
	assert_true(text.contains("path=\"%s\"" % shader_path), "tres references the shader by path: %s" % text)


func test_material_holds_texture_params_only() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = _clouds(lib)
	var shader_path: String = _fresh("texonly")
	GSTExport.write(stack, lib, shader_path, true)
	var material: ShaderMaterial = _load_material(GSTExportMaterial.material_path(shader_path))
	var split: Dictionary = _uniform_split(stack, lib)
	assert_false((split["texture"] as Array).is_empty(), "clouds has a texture param")
	for uniform_name: String in split["texture"]:
		assert_true(material.get_shader_parameter(uniform_name) is Texture2D, "texture param written: %s" % uniform_name)
	for uniform_name: String in split["slider"]:
		assert_null(material.get_shader_parameter(uniform_name), "slider param absent: %s" % uniform_name)


func test_fresh_write_has_no_non_texture_shader_parameter_line() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = _clouds(lib)
	var shader_path: String = _fresh("freshlines")
	GSTExport.write(stack, lib, shader_path, true)
	var texture_uniforms: Array = _uniform_split(stack, lib)["texture"]
	var names: Array[String] = _param_lines(GSTExportMaterial.material_path(shader_path))
	assert_false(names.is_empty(), "clouds writes its texture param line")
	for uniform_name: String in names:
		assert_true(texture_uniforms.has(uniform_name), "only texture params on disk, found %s" % uniform_name)


func test_re_export_after_a_stack_param_change_adds_no_value_it_did_not_find() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = _clouds(lib)
	var shader_path: String = _fresh("changed")
	GSTExport.write(stack, lib, shader_path, true)
	var material_path: String = GSTExportMaterial.material_path(shader_path)
	var before: Array[String] = _param_lines(material_path)
	var changed: bool = false
	for layer: GSTLayer in stack.layers:
		var entry: GSTManifestEntry = lib.get_entry(layer.entry)
		for param: Dictionary in entry.params:
			if not changed and not GSTManifestEntry.is_texture_param(param) and layer.params.get(param["name"]) is float:
				layer.params[param["name"]] = float(layer.params[param["name"]]) + 0.25
				changed = true
	assert_true(changed, "a float param was changed")
	var result: Dictionary = GSTExport.write(stack, lib, shader_path, true)
	assert_true(result["ok"], "re-export ok: %s" % result["reason"])
	assert_eq(_param_lines(material_path), before, "same shader_parameter lines after the re-export")


func test_re_export_keeps_only_the_user_param_it_found() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = _clouds(lib)
	var shader_path: String = _fresh("onlyfound")
	GSTExport.write(stack, lib, shader_path, true)
	var material_path: String = GSTExportMaterial.material_path(shader_path)
	var split: Dictionary = _uniform_split(stack, lib)
	var declared: String = FileAccess.get_file_as_string(shader_path)
	var slider_uniform: String = ""
	for candidate: String in split["slider"]:
		if declared.contains("uniform float %s " % candidate):
			slider_uniform = candidate
			break
	var edited: ShaderMaterial = _load_material(material_path)
	edited.set_shader_parameter(slider_uniform, 0.123)
	assert_eq(ResourceSaver.save(edited, material_path), OK, "edited material saved")
	GSTExport.write(stack, lib, shader_path, true)
	var allowed: Array = (split["texture"] as Array) + [slider_uniform]
	for uniform_name: String in _param_lines(material_path):
		assert_true(allowed.has(uniform_name), "only texture params and the user param, found %s" % uniform_name)
	assert_true(_param_lines(material_path).has(slider_uniform), "the user param is on disk")


func test_re_export_updates_a_cached_material_instance() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = _clouds(lib)
	var shader_path: String = _fresh("cached")
	GSTExport.write(stack, lib, shader_path, true)
	var material_path: String = GSTExportMaterial.material_path(shader_path)
	var texture_uniform: String = (_uniform_split(stack, lib)["texture"] as Array)[0]
	var cached: ShaderMaterial = ResourceLoader.load(material_path, "ShaderMaterial", ResourceLoader.CACHE_MODE_REUSE) as ShaderMaterial
	assert_true(ResourceLoader.has_cached(material_path), "the material is in the resource cache")
	var before: Texture2D = cached.get_shader_parameter(texture_uniform) as Texture2D
	assert_not_null(before, "cached instance holds the texture param")
	var replacement: GradientTexture1D = GradientTexture1D.new()
	replacement.gradient = Gradient.new()
	var path_of_replacement: String = "%s/cached_replacement.tres" % DIR
	assert_eq(ResourceSaver.save(replacement, path_of_replacement), OK, "replacement texture saved")
	for layer: GSTLayer in stack.layers:
		var entry: GSTManifestEntry = lib.get_entry(layer.entry)
		for param: Dictionary in entry.params:
			if GSTManifestEntry.is_texture_param(param) and GSTUniformNames.param_uniform(layer.id, entry.function, param["name"]) == texture_uniform:
				layer.params[param["name"]] = load(path_of_replacement)
	var result: Dictionary = GSTExport.write(stack, lib, shader_path, true)
	assert_true(result["ok"], "re-export ok: %s" % result["reason"])
	var after: Texture2D = cached.get_shader_parameter(texture_uniform) as Texture2D
	assert_not_null(after, "cached instance still holds a texture")
	assert_eq(after.resource_path, path_of_replacement, "cached instance sees the new texture param")


func test_stack_without_a_texture_param_still_writes_the_material() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = GSTStack.new()
	var layer: GSTLayer = GSTStackOps.add_layer(stack, "color/fill", GSTLayer.Kind.COLOR, false)
	stack.output_color = layer.id
	var shader_path: String = _fresh("notex")
	var result: Dictionary = GSTExport.write(stack, lib, shader_path, true)
	assert_true(result["ok"], "export ok: %s" % result["reason"])
	var material: ShaderMaterial = _load_material(result["material_path"])
	assert_not_null(material, "material written and loads")
	assert_eq(material.shader.resource_path, shader_path, "shader assigned")


func test_re_export_keeps_a_user_param_and_rewrites_texture_params() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = _clouds(lib)
	var shader_path: String = _fresh("reexport")
	GSTExport.write(stack, lib, shader_path, true)
	var material_path: String = GSTExportMaterial.material_path(shader_path)
	var split: Dictionary = _uniform_split(stack, lib)
	var declared: String = FileAccess.get_file_as_string(shader_path)
	var slider_uniform: String = ""
	for candidate: String in split["slider"]:
		if declared.contains("uniform float %s " % candidate):
			slider_uniform = candidate
			break
	assert_false(slider_uniform.is_empty(), "clouds declares a slider uniform")
	var texture_uniform: String = (split["texture"] as Array)[0]

	var edited: ShaderMaterial = _load_material(material_path)
	edited.set_shader_parameter(slider_uniform, 0.123)
	edited.set_shader_parameter(texture_uniform, null)
	assert_eq(ResourceSaver.save(edited, material_path), OK, "edited material saved")

	var result: Dictionary = GSTExport.write(stack, lib, shader_path, true)
	assert_true(result["ok"], "re-export ok: %s" % result["reason"])
	var reloaded: ShaderMaterial = _load_material(material_path)
	assert_eq(reloaded.get_shader_parameter(slider_uniform), 0.123, "user slider param kept")
	assert_true(reloaded.get_shader_parameter(texture_uniform) is Texture2D, "texture param rewritten from the stack")


func test_re_export_drops_a_param_whose_uniform_no_longer_exists() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = _clouds(lib)
	var shader_path: String = _fresh("stale")
	GSTExport.write(stack, lib, shader_path, true)
	var material_path: String = GSTExportMaterial.material_path(shader_path)

	var text: String = FileAccess.get_file_as_string(material_path)
	var edited: FileAccess = FileAccess.open(material_path, FileAccess.WRITE)
	edited.store_string(text.replace("[resource]\n", "[resource]\nshader_parameter/l999_gone_value = 0.5\n"))
	edited.close()
	assert_true(FileAccess.get_file_as_string(material_path).contains("l999_gone_value"), "stale param is on disk before re-export")

	GSTExport.write(stack, lib, shader_path, true)
	assert_false(FileAccess.get_file_as_string(material_path).contains("l999_gone_value"), "stale param dropped")


func test_a_deleted_material_is_recreated_at_the_same_path() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = _clouds(lib)
	var shader_path: String = _fresh("recreate")
	GSTExport.write(stack, lib, shader_path, true)
	var material_path: String = GSTExportMaterial.material_path(shader_path)
	_remove(material_path)
	assert_false(FileAccess.file_exists(material_path), "material deleted")
	var result: Dictionary = GSTExport.write(stack, lib, shader_path, true)
	assert_true(result["ok"], "export ok: %s" % result["reason"])
	assert_eq(result["material_path"], material_path, "same path")
	assert_not_null(_load_material(material_path), "material back")


func test_a_refused_shader_write_writes_no_material() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = _clouds(lib)
	var shader_path: String = _fresh("refused")
	GSTExport.write(stack, lib, shader_path, true)
	var material_path: String = GSTExportMaterial.material_path(shader_path)
	var file: FileAccess = FileAccess.open(shader_path, FileAccess.READ)
	var text: String = file.get_as_text()
	file.close()
	var edited: FileAccess = FileAccess.open(shader_path, FileAccess.WRITE)
	edited.store_string(text.replace("void fragment() {", "void fragment() { // hand edit\n"))
	edited.close()
	_remove(material_path)
	var result: Dictionary = GSTExport.write(stack, lib, shader_path, false)
	assert_false(result["ok"], "differing body refuses without confirmation")
	assert_false(FileAccess.file_exists(material_path), "no material written after a refusal")


func test_write_refuses_and_keeps_the_shader_when_the_material_cannot_be_replaced() -> void:
	var lib: GSTLibrary = _scanned_library()
	var shader_path: String = _fresh("matfail")
	var material_path: String = GSTExportMaterial.material_path(shader_path)
	var first: Dictionary = GSTExport.write(_clouds(lib), lib, shader_path, true)
	assert_true(first["ok"], "seed export ok: %s" % first["reason"])
	var shader_before: PackedByteArray = FileAccess.get_file_as_bytes(shader_path)
	_remove(material_path)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(material_path))
	var fill: GSTStack = GSTStack.new()
	var layer: GSTLayer = GSTStackOps.add_layer(fill, "color/fill", GSTLayer.Kind.COLOR, false)
	fill.output_color = layer.id
	var result: Dictionary = GSTExport.write(fill, lib, shader_path, true)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(material_path))
	assert_false(result["ok"], "the export fails when the material cannot be replaced")
	assert_false(String(result["reason"]).is_empty(), "reason given")
	assert_eq(FileAccess.get_file_as_bytes(shader_path), shader_before, "the shader keeps its previous bytes")


## First float slider uniform the stack declares, with its old default.
func _first_float_slider(stack: GSTStack, lib: GSTLibrary, shader_path: String) -> Dictionary:
	var defaults: Dictionary = GSTExportMaterial.shader_defaults(FileAccess.get_file_as_string(shader_path))
	for uniform_name: String in _uniform_split(stack, lib)["slider"]:
		if defaults.get(uniform_name) is float:
			return {"name": uniform_name, "default": defaults[uniform_name]}
	return {}


## Saves a material the way the editor does: every non-texture uniform of the
## shader at `shader_path` with a value, `overrides` replacing the default.
func _save_editor_material(shader_path: String, overrides: Dictionary) -> void:
	var material_path: String = GSTExportMaterial.material_path(shader_path)
	var material: ShaderMaterial = _load_material(material_path)
	var defaults: Dictionary = GSTExportMaterial.shader_defaults(FileAccess.get_file_as_string(shader_path))
	for uniform_name: String in defaults:
		material.set_shader_parameter(uniform_name, overrides.get(uniform_name, defaults[uniform_name]))
	assert_eq(ResourceSaver.save(material, material_path), OK, "editor-style material saved")


func _non_texture_lines(path: String, texture_uniforms: Array) -> Array[String]:
	var lines: Array[String] = []
	for uniform_name: String in _param_lines(path):
		if not texture_uniforms.has(uniform_name):
			lines.append(uniform_name)
	return lines


func test_shader_defaults_parses_the_literal_forms() -> void:
	var defaults: Dictionary = GSTExportMaterial.shader_defaults(
		"uniform float a : hint_range(-1.0, 1.0) = 0.25;\nuniform int b : hint_range(1, 8) = 3;\n"
		+ "uniform vec2 c = vec2(1.2, 0.0);\nuniform vec3 d = vec3(0.5);\n"
		+ "uniform vec4 e : source_color = vec4(0.1, 0.2, 0.3, 1.0);\nuniform sampler2D f : source_color;\n")
	assert_eq(defaults["a"], 0.25, "float")
	assert_eq(defaults["b"], 3, "int")
	assert_eq(defaults["c"], Vector2(1.2, 0.0), "vec2")
	assert_eq(defaults["d"], Vector3(0.5, 0.5, 0.5), "single-argument vec3")
	assert_eq(defaults["e"], Color(0.1, 0.2, 0.3, 1.0), "vec4")
	assert_false(defaults.has("f"), "sampler has no default")


func test_shader_defaults_reads_the_real_clouds_export() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = _clouds(lib)
	var shader_path: String = _fresh("realdefaults")
	GSTExport.write(stack, lib, shader_path, true)
	var defaults: Dictionary = GSTExportMaterial.shader_defaults(FileAccess.get_file_as_string(shader_path))
	for uniform_name: String in _uniform_split(stack, lib)["slider"]:
		assert_true(defaults.has(uniform_name), "default parsed for %s" % uniform_name)


func test_editor_saved_defaults_do_not_pin_a_later_stack_change() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = _clouds(lib)
	var shader_path: String = _fresh("editordefaults")
	GSTExport.write(stack, lib, shader_path, true)
	var material_path: String = GSTExportMaterial.material_path(shader_path)
	var slider: Dictionary = _first_float_slider(stack, lib, shader_path)
	assert_false(slider.is_empty(), "clouds has a float slider uniform")
	_save_editor_material(shader_path, {})
	assert_false(_non_texture_lines(material_path, _uniform_split(stack, lib)["texture"]).is_empty(), "editor-style material lists non-texture uniforms")
	var changed: float = float(slider["default"]) + 0.25
	for layer: GSTLayer in stack.layers:
		var entry: GSTManifestEntry = lib.get_entry(layer.entry)
		for param: Dictionary in entry.params:
			if GSTUniformNames.param_uniform(layer.id, entry.function, param["name"]) == slider["name"]:
				layer.params[param["name"]] = changed
	var result: Dictionary = GSTExport.write(stack, lib, shader_path, true)
	assert_true(result["ok"], "re-export ok: %s" % result["reason"])
	assert_eq(_non_texture_lines(material_path, _uniform_split(stack, lib)["texture"]), [] as Array[String], "no non-texture line remains")
	var new_defaults: Dictionary = GSTExportMaterial.shader_defaults(FileAccess.get_file_as_string(shader_path))
	assert_true(absf(float(new_defaults[slider["name"]]) - changed) < 1e-6, "new shader default is the stack change")
	assert_null(_load_material(material_path).get_shader_parameter(slider["name"]), "material leaves the uniform to the shader default")


func test_a_value_differing_from_the_old_default_is_kept() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = _clouds(lib)
	var shader_path: String = _fresh("differs")
	GSTExport.write(stack, lib, shader_path, true)
	var material_path: String = GSTExportMaterial.material_path(shader_path)
	var slider: Dictionary = _first_float_slider(stack, lib, shader_path)
	var user_value: float = float(slider["default"]) + 0.37
	_save_editor_material(shader_path, {slider["name"]: user_value})
	GSTExport.write(stack, lib, shader_path, true)
	var kept: Array[String] = _non_texture_lines(material_path, _uniform_split(stack, lib)["texture"])
	assert_eq(kept, [slider["name"]] as Array[String], "only the differing value stays")
	assert_true(absf(float(_load_material(material_path).get_shader_parameter(slider["name"])) - user_value) < 1e-6, "its value is the user's")


func test_a_value_equal_to_the_old_default_is_dropped() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = _clouds(lib)
	var shader_path: String = _fresh("equals")
	GSTExport.write(stack, lib, shader_path, true)
	var material_path: String = GSTExportMaterial.material_path(shader_path)
	var slider: Dictionary = _first_float_slider(stack, lib, shader_path)
	_save_editor_material(shader_path, {slider["name"]: float(slider["default"]) + 4e-7})
	GSTExport.write(stack, lib, shader_path, true)
	assert_eq(_non_texture_lines(material_path, _uniform_split(stack, lib)["texture"]), [] as Array[String], "equal within 1e-6 is dropped (documented limit)")


func test_a_uniform_removed_from_the_shader_is_dropped_even_when_it_differed() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = _clouds(lib)
	var shader_path: String = _fresh("removed")
	GSTExport.write(stack, lib, shader_path, true)
	var material_path: String = GSTExportMaterial.material_path(shader_path)
	var slider: Dictionary = _first_float_slider(stack, lib, shader_path)
	_save_editor_material(shader_path, {slider["name"]: float(slider["default"]) + 0.37})
	var fill: GSTStack = GSTStack.new()
	var layer: GSTLayer = GSTStackOps.add_layer(fill, "color/fill", GSTLayer.Kind.COLOR, false)
	fill.output_color = layer.id
	var result: Dictionary = GSTExport.write(fill, lib, shader_path, true)
	assert_true(result["ok"], "export of the smaller stack ok: %s" % result["reason"])
	assert_false(FileAccess.get_file_as_string(material_path).contains(String(slider["name"])), "removed uniform gone from the material")


func test_first_export_keeps_a_non_null_value_when_no_shader_was_replaced() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = _clouds(lib)
	var shader_path: String = _fresh("firstexport")
	GSTExport.write(stack, lib, shader_path, true)
	var material_path: String = GSTExportMaterial.material_path(shader_path)
	var slider: Dictionary = _first_float_slider(stack, lib, shader_path)
	_save_editor_material(shader_path, {slider["name"]: float(slider["default"])})
	_remove(shader_path)
	var result: Dictionary = GSTExport.write(stack, lib, shader_path, true)
	assert_true(result["ok"], "export ok: %s" % result["reason"])
	var kept: Array[String] = _non_texture_lines(material_path, _uniform_split(stack, lib)["texture"])
	assert_true(kept.has(slider["name"]), "no old shader: a non-null disk value is user-set")


func test_default_comparison_tolerance_is_relative_for_large_values() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	var path: String = "%s/relative_tolerance_material.tres" % DIR
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string("[gd_resource type=\"ShaderMaterial\" format=3]\n\n[resource]\nshader_parameter/a = 33.09999847\nshader_parameter/b = 33.2\n")
	file.close()
	var defaults: Dictionary = GSTExportMaterial.shader_defaults("uniform float a = 33.1;\nuniform float b = 33.1;\n")
	var found: Dictionary = GSTExportMaterial._user_params_on_disk(path, defaults)
	_remove(path)
	assert_false(found.has("a"), "float32-rounded 33.1 equals the text default and is dropped")
	assert_true(found.has("b"), "33.2 differs from 33.1 and is kept")


func test_default_comparison_covers_six_significant_digit_text() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	var path: String = "%s/six_digit_material.tres" % DIR
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string("[gd_resource type=\"ShaderMaterial\" format=3]\n\n[resource]\nshader_parameter/a = -1.5708\nshader_parameter/b = -1.5700\n")
	file.close()
	var defaults: Dictionary = GSTExportMaterial.shader_defaults("uniform float a = -1.5707963;\nuniform float b = -1.5707963;\n")
	var found: Dictionary = GSTExportMaterial._user_params_on_disk(path, defaults)
	_remove(path)
	assert_false(found.has("a"), "4.4 six-digit -1.5708 equals the text default -1.5707963 and is dropped")
	assert_true(found.has("b"), "-1.5700 differs from -1.5707963 and is kept")


## Phase 4 (V0_3_1 plan): GSTExportMaterial.build.
const STAGING_PATH: String = "user://gst_export_material_staging.tres"
const TEST_UID: String = "uid://gsttestbuild01"


## Bytes as text with the header `uid=` and the per-save random ext_resource ids removed.
func _without_uid(bytes: PackedByteArray) -> String:
	var text: String = RegEx.create_from_string(" uid=\"[^\"]*\"").sub(bytes.get_string_from_utf8(), "", false)
	text = RegEx.create_from_string(" id=\"[^\"]*\"").sub(text, "", true)
	return RegEx.create_from_string("ExtResource\\(\"[^\"]*\"\\)").sub(text, "ExtResource", true)


func _header_line(bytes: PackedByteArray) -> String:
	return bytes.get_string_from_utf8().split("\n")[0]


func _old_defaults(shader_path: String) -> Dictionary:
	return GSTExportMaterial.shader_defaults(FileAccess.get_file_as_string(shader_path))


## `build` bytes equal the material bytes `GSTExport.write` puts on disk for the
## same stack, shader and `old_defaults`, apart from the header `uid=`.
func _assert_build_matches_export(stack: GSTStack, lib: GSTLibrary, shader_path: String, label: String) -> void:
	var material_path: String = GSTExportMaterial.material_path(shader_path)
	var defaults: Dictionary = _old_defaults(shader_path)
	var built: Dictionary = GSTExportMaterial.build(stack, lib, shader_path, defaults)
	assert_true(built["ok"], "%s: build ok: %s" % [label, built["reason"]])
	var exported: Dictionary = GSTExport.write(stack, lib, shader_path, true)
	assert_true(exported["ok"], "%s: export ok: %s" % [label, exported["reason"]])
	assert_eq(built["path"], material_path, "%s: build path" % label)
	assert_eq(_without_uid(built["bytes"]), _without_uid(FileAccess.get_file_as_bytes(material_path)), "%s: build bytes equal the exported material apart from uid" % label)


func test_build_bytes_equal_export_bytes_for_clouds() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = _clouds(lib)
	var shader_path: String = _fresh("build_clouds")
	GSTExport.write(stack, lib, shader_path, true)
	_assert_build_matches_export(stack, lib, shader_path, "clouds")


func test_build_bytes_equal_export_bytes_for_a_stack_without_a_texture() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = GSTStack.new()
	var layer: GSTLayer = GSTStackOps.add_layer(stack, "color/fill", GSTLayer.Kind.COLOR, false)
	stack.output_color = layer.id
	var shader_path: String = _fresh("build_notex")
	GSTExport.write(stack, lib, shader_path, true)
	_assert_build_matches_export(stack, lib, shader_path, "no texture")


func test_build_bytes_equal_export_bytes_with_a_user_param_on_disk() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = _clouds(lib)
	var shader_path: String = _fresh("build_userparam")
	GSTExport.write(stack, lib, shader_path, true)
	var slider: Dictionary = _first_float_slider(stack, lib, shader_path)
	_save_editor_material(shader_path, {slider["name"]: float(slider["default"]) + 0.37})
	var built: Dictionary = GSTExportMaterial.build(stack, lib, shader_path, _old_defaults(shader_path))
	assert_true(built["ok"], "build ok: %s" % built["reason"])
	assert_true((built["bytes"] as PackedByteArray).get_string_from_utf8().contains("shader_parameter/%s = " % slider["name"]), "the user param is in the built bytes")
	_assert_build_matches_export(stack, lib, shader_path, "user param")


func test_build_keeps_the_uid_of_an_existing_material() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = _clouds(lib)
	var shader_path: String = _fresh("build_uid")
	GSTExport.write(stack, lib, shader_path, true)
	var material_path: String = GSTExportMaterial.material_path(shader_path)
	var text: String = FileAccess.get_file_as_string(material_path)
	assert_true(text.contains(" format=3"), "header has the format attribute the test edits")
	var edited: FileAccess = FileAccess.open(material_path, FileAccess.WRITE)
	edited.store_string(text.replace(" format=3", " format=3 uid=\"%s\"" % TEST_UID))
	edited.close()
	var built: Dictionary = GSTExportMaterial.build(stack, lib, shader_path, _old_defaults(shader_path))
	assert_true(built["ok"], "build ok: %s" % built["reason"])
	var header: String = _header_line(built["bytes"])
	assert_true(header.contains("uid=\"%s\"" % TEST_UID), "header keeps the existing uid: %s" % header)
	assert_eq(header.count("uid="), 1, "one uid attribute")
	assert_true(header.begins_with("[gd_resource ") and header.ends_with("]"), "header stays one bracketed line: %s" % header)


func test_build_treats_a_material_without_uid_as_a_first_export() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = _clouds(lib)
	var shader_path: String = _fresh("build_nouid")
	GSTExport.write(stack, lib, shader_path, true)
	assert_false(_header_line(FileAccess.get_file_as_bytes(GSTExportMaterial.material_path(shader_path))).contains("uid="), "the user:// save wrote no uid (phase 1 uid_user_save)")
	var built: Dictionary = GSTExportMaterial.build(stack, lib, shader_path, _old_defaults(shader_path))
	assert_true(built["ok"], "build ok: %s" % built["reason"])
	assert_false(_header_line(built["bytes"]).contains("uid="), "no uid invented for a first export")


func test_build_for_a_first_export_writes_no_uid() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = _clouds(lib)
	var shader_path: String = _fresh("build_first")
	GSTExport.write(stack, lib, shader_path, true)
	_remove(GSTExportMaterial.material_path(shader_path))
	var built: Dictionary = GSTExportMaterial.build(stack, lib, shader_path, {})
	assert_true(built["ok"], "build ok: %s" % built["reason"])
	assert_false(_header_line(built["bytes"]).contains("uid="), "no material on disk: no uid")
	assert_false(FileAccess.file_exists(GSTExportMaterial.material_path(shader_path)), "build wrote no target")


func test_build_leaves_the_target_material_untouched() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = _clouds(lib)
	var shader_path: String = _fresh("build_untouched")
	GSTExport.write(stack, lib, shader_path, true)
	var material_path: String = GSTExportMaterial.material_path(shader_path)
	var bytes_before: PackedByteArray = FileAccess.get_file_as_bytes(material_path)
	var time_before: int = FileAccess.get_modified_time(material_path)
	var built: Dictionary = GSTExportMaterial.build(stack, lib, shader_path, _old_defaults(shader_path))
	assert_true(built["ok"], "build ok: %s" % built["reason"])
	assert_eq(FileAccess.get_file_as_bytes(material_path), bytes_before, "target bytes unchanged")
	assert_eq(FileAccess.get_modified_time(material_path), time_before, "target modified time unchanged")


func test_build_removes_its_staging_file() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = _clouds(lib)
	var shader_path: String = _fresh("build_staging")
	GSTExport.write(stack, lib, shader_path, true)
	var built: Dictionary = GSTExportMaterial.build(stack, lib, shader_path, _old_defaults(shader_path))
	assert_true(built["ok"], "build ok: %s" % built["reason"])
	assert_false(FileAccess.file_exists(STAGING_PATH), "no staging file after a successful build")
	var refused: Dictionary = GSTExportMaterial.build(stack, lib, "%s/missing_dir/nothing.gdshader" % DIR)
	assert_false(refused["ok"], "a missing shader refuses")
	assert_false(FileAccess.file_exists(STAGING_PATH), "no staging file after a failed build")


func test_build_removes_a_stale_staging_file() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = _clouds(lib)
	var shader_path: String = _fresh("build_stale_staging")
	GSTExport.write(stack, lib, shader_path, true)
	var stale: FileAccess = FileAccess.open(STAGING_PATH, FileAccess.WRITE)
	stale.store_string("stale")
	stale.close()
	var built: Dictionary = GSTExportMaterial.build(stack, lib, shader_path, _old_defaults(shader_path))
	assert_true(built["ok"], "build ok over a stale staging file: %s" % built["reason"])
	assert_false(FileAccess.file_exists(STAGING_PATH), "staging file removed")


func test_build_refuses_a_missing_shader() -> void:
	var lib: GSTLibrary = _scanned_library()
	var result: Dictionary = GSTExportMaterial.build(_clouds(lib), lib, "%s/missing_dir/nothing.gdshader" % DIR)
	assert_false(result["ok"], "a shader that does not exist refuses")
	assert_false(String(result["reason"]).is_empty(), "reason given")
	assert_eq((result["bytes"] as PackedByteArray).size(), 0, "no bytes returned")


func test_reload_cached_replaces_a_cached_material() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = _clouds(lib)
	var shader_path: String = _fresh("build_reload")
	GSTExport.write(stack, lib, shader_path, true)
	var material_path: String = GSTExportMaterial.material_path(shader_path)
	var texture_uniform: String = (_uniform_split(stack, lib)["texture"] as Array)[0]
	var cached: ShaderMaterial = ResourceLoader.load(material_path, "ShaderMaterial", ResourceLoader.CACHE_MODE_REUSE) as ShaderMaterial
	var replacement: GradientTexture1D = GradientTexture1D.new()
	replacement.gradient = Gradient.new()
	var replacement_path: String = "%s/build_reload_replacement.tres" % DIR
	assert_eq(ResourceSaver.save(replacement, replacement_path), OK, "replacement texture saved")
	var edited: ShaderMaterial = _load_material(material_path)
	edited.set_shader_parameter(texture_uniform, load(replacement_path))
	assert_eq(ResourceSaver.save(edited, material_path), OK, "material rewritten with another texture")
	GSTExportMaterial.reload_cached(material_path)
	assert_eq((cached.get_shader_parameter(texture_uniform) as Texture2D).resource_path, replacement_path, "cached instance reloaded in place")
	GSTExportMaterial.reload_cached("%s/never_loaded_material.tres" % DIR)


func test_animation_reexport_keeps_settings_and_removes_live_values() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = GSTStackIO.load("res://addons/goshade_turbo/recipes/sprite_classic_holographic.tres", lib)["stack"]
	var layer: GSTLayer = stack.layers[1]
	var shader: String = _fresh("animation")
	var path: String = GSTExportMaterial.material_path(shader)
	var binding: Dictionary = GSTAnimation.defaults(layer, "phase_offset", "mouse_position")
	binding.idle = true
	layer.animation.phase_offset = binding
	var setting: String = "gst_anim_sensitivity_l1_phase_offset"
	var input: String = "gst_anim_input_l1_phase_offset"
	assert_true(GSTExport.write(stack, lib, shader, false).ok, "initial export")
	assert_eq(_param_lines(path), [], "fresh material inherits all defaults")
	_save_editor_material(shader, {setting: 0.75, input: 0.2, "gst_anim_time": 4.0})
	binding.sensitivity = -0.5
	assert_true(GSTExport.write(stack, lib, shader, true).ok, "changed sensitivity")
	assert_eq(_param_lines(path), [setting], "input and time samples removed")
	assert_eq(_load_material(path).get_shader_parameter(setting), 0.75, "disk override wins")
	layer.animation.phase_offset = GSTAnimation.defaults(layer, "phase_offset", "manual")
	assert_true(GSTExport.write(stack, lib, shader, true).ok, "manual")
	assert_eq(_param_lines(path), [], "removed setting pruned")


func test_fit_values_are_not_material_parameters() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = _clouds(lib)
	stack.fit_mode = GSTStack.FitMode.AUTO
	var shader_path: String = _fresh("fit_instance")
	var result: Dictionary = GSTExport.write(stack, lib, shader_path, true)
	assert_true(result.ok, "fitted stack exported")
	var lines: Array[String] = _param_lines(GSTExportMaterial.material_path(shader_path))
	assert_false(lines.has(GSTUniformNames.FIT_FRAME), "frame stays node-owned")
	assert_false(lines.has(GSTUniformNames.FIT_RECT), "rect stays node-owned")
