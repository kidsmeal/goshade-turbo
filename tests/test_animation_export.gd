extends GSTTestBase

const DIR: String = "user://gst_test_animation_export"
const SHADER: String = DIR + "/card.gdshader"
const HELPER: String = DIR + "/card_animation.gd"
const INPUT: String = "gst_anim_input_l1_phase_offset"

var _lib: GSTLibrary = GSTLibrary.new()


func _reset() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	for file: String in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR + "/" + file)


func _classic() -> GSTStack:
	_reset()
	_lib.scan()
	var loaded: Dictionary = GSTStackIO.load("res://addons/goshade_turbo/recipes/sprite_classic_holographic.tres", _lib)
	assert_true(loaded.ok, loaded.reason)
	return loaded.stack


func _bind(stack: GSTStack, source: String) -> Dictionary:
	var layer: GSTLayer = stack.layers[1]
	layer.animation.phase_offset = GSTAnimation.defaults(layer, "phase_offset", source)
	return layer.animation.phase_offset


func _export(stack: GSTStack, path: String = SHADER) -> Dictionary:
	var result: Dictionary = GSTExport.write(stack, _lib, path, false, GSTExport.Helper.WRITE)
	assert_true(result.ok, result.reason)
	if result.ok:
		assert_true(GSTShaderCompile.compiles(result.code), "export compiles")
	return result


func test_two_independent_classic_helpers_use_only_sampler_fields() -> void:
	var stack: GSTStack = _classic()
	stack.layers[1].label = "evil\nfunc injected(): pass"
	stack.layers[3].animation["foil_intensity"] = GSTAnimation.defaults(stack.layers[3], "foil_intensity", "manual")
	var first: Dictionary = _bind(stack, "object_movement")
	first.mapping = "both"
	var a: Dictionary = _export(stack)
	assert_eq(a.helper_path, HELPER, "helper beside shader")
	var text: String = FileAccess.get_file_as_string(HELPER)
	for excluded: String in ["injected", "class_name", "@tool", "res://", "intensity", "sensitivity"]:
		assert_false(text.contains(excluded), excluded)
	assert_true(text.contains(FileAccess.get_file_as_string("res://addons/goshade_turbo/runtime/gst_animation_template.gd")), "template unchanged")
	_bind(stack, "object_rotation")
	var b: Dictionary = _export(stack, DIR + "/other.gdshader")
	var one: Node = (load(HELPER) as GDScript).new()
	var two: Node = (load(b.helper_path) as GDScript).new()
	assert_eq(one.get("bindings"), {INPUT: {"source": "object_movement", "mapping": "both", "full_scale_speed": 500.0, "smoothing": 0.08}}, "movement")
	assert_eq(two.get("bindings"), {INPUT: {"source": "object_rotation", "smoothing": 0.0}}, "rotation")
	one.free()
	two.free()
	_reset()


func test_only_interactive_bindings_generate_and_stale_helpers_survive() -> void:
	var stack: GSTStack = _classic()
	_export(stack)
	assert_false(FileAccess.file_exists(HELPER), "time only")
	_bind(stack, "manual")
	_export(stack)
	assert_false(FileAccess.file_exists(HELPER), "manual only")
	_bind(stack, "mouse_position")
	assert_true(GSTExport.write(stack, _lib, SHADER, false).ok, "old call")
	assert_false(FileAccess.file_exists(HELPER), "off by default")
	_export(stack)
	var before: PackedByteArray = FileAccess.get_file_as_bytes(HELPER)
	_bind(stack, "object_position")
	var stale: Dictionary = GSTExport.write(stack, _lib, SHADER, false)
	assert_true(stale.ok and stale.reason.contains("stale"), stale.reason)
	assert_eq(FileAccess.get_file_as_bytes(HELPER), before, "stale helper preserved")
	_export(stack)
	assert_true(FileAccess.get_file_as_string(HELPER).contains("\"source\":\"object_position\""), "source replaced")
	var current: PackedByteArray = FileAccess.get_file_as_bytes(HELPER)
	_bind(stack, "manual")
	assert_true(_export(stack).reason.contains("stale"), "no interactive inputs left")
	assert_eq(FileAccess.get_file_as_bytes(HELPER), current, "no deletion")
	_reset()


func test_invalid_animation_refuses_before_writes() -> void:
	var stack: GSTStack = _classic()
	for patch: Dictionary in [{"mapping": "bad"}, {"smoothing": NAN}, {"smoothing": 3}, {"smoothing": "1"}, {"evil": 0}]:
		_bind(stack, "mouse_position").merge(patch, true)
		var result: Dictionary = GSTExport.write(stack, _lib, SHADER, true, GSTExport.Helper.WRITE)
		assert_false(result.ok, str(patch))
		assert_true(result.reason.contains(SHADER) and result.reason.contains("phase_offset"), result.reason)
		assert_true(DirAccess.get_files_at(DIR).is_empty(), "nothing staged")


func test_helper_consent_is_independent_and_decline_still_exports_pair() -> void:
	var stack: GSTStack = _classic()
	_bind(stack, "mouse_position")
	_export(stack)
	var edited: String = FileAccess.get_file_as_string(HELPER) + "# edit\n"
	for content: String in ["extends Node\n", edited]:
		_reset()
		var file: FileAccess = FileAccess.open(HELPER, FileAccess.WRITE)
		file.store_string(content)
		file.close()
		var ask: Dictionary = GSTExport.write(stack, _lib, SHADER, true, GSTExport.Helper.WRITE)
		assert_true(not ask.ok and ask.needs_helper_confirmation and not ask.needs_confirmation, ask.reason)
		assert_true(ask.reason.contains(HELPER), ask.reason)
		assert_eq(DirAccess.get_files_at(DIR), PackedStringArray([HELPER.get_file()]), "no other writes")
		var decline: Dictionary = GSTExport.write(stack, _lib, SHADER, true, GSTExport.Helper.DECLINE)
		assert_true(decline.ok and decline.helper_declined and decline.reason.contains("not written"), decline.reason)
		assert_true(FileAccess.file_exists(SHADER) and FileAccess.file_exists(decline.material_path), "pair written")
		assert_eq(FileAccess.get_file_as_bytes(HELPER), content.to_utf8_buffer(), "helper untouched")
		var approved: Dictionary = GSTExport.write(stack, _lib, SHADER, false, GSTExport.Helper.OVERWRITE)
		assert_true(approved.ok and approved.helper_path == HELPER, approved.reason)
		assert_true(FileAccess.get_file_as_string(HELPER) != content, "approved replacement")
	_reset()


func test_scroll_export_clears_preview_seconds_on_reexport() -> void:
	var stack: GSTStack = _classic()
	stack.layers[1].animation.clear()
	stack.layers[1].coord.scroll = Vector2.LEFT
	var result: Dictionary = _export(stack)
	assert_true(result.code.contains("uniform float gst_anim_time = -1.0;"), "engine time by default")
	var path: String = result.material_path
	var material: ShaderMaterial = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as ShaderMaterial
	material.set_shader_parameter("gst_anim_time", 2.5)
	assert_eq(ResourceSaver.save(material, path), OK, "save override")
	assert_true(FileAccess.get_file_as_string(path).contains("shader_parameter/gst_anim_time = 2.5"), "override on disk")
	_export(stack)
	assert_false(FileAccess.get_file_as_string(path).contains("shader_parameter/gst_anim_time"), "re-export clears override")
	_reset()
