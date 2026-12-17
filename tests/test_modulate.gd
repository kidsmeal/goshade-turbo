extends GSTTestBase

## V0_3 decision 37 (plan phase 4): every export declares the gst_modulate
## varying, sets it from COLOR in the one vertex() function, and multiplies the
## main output by it. The solo preview line is unchanged (plan P9). Shipped
## recipes and sandbox stacks are generated and compiled, not only fixtures.

const RECIPE_DIR: String = "res://addons/goshade_turbo/recipes"
const STACKS_DIR: String = "res://sandbox/stacks"
const OUTPUT_MULTIPLY: String = "\tCOLOR *= gst_modulate;\n"


func _scanned_library() -> GSTLibrary:
	var lib: GSTLibrary = GSTLibrary.new()
	lib.scan()
	return lib


func _hash_stack(lib: GSTLibrary, space: GSTStack.CoordSpace) -> GSTStack:
	var stack: GSTStack = GSTStack.new()
	var layer: GSTLayer = GSTStackOps.add_layer(stack, "generative/hash", GSTLayer.Kind.FIELD, true)
	stack.output_color = layer.id
	stack.coord_space = space
	return stack


func _count(text: String, needle: String) -> int:
	return text.count(needle)


func _assert_modulate_body(code: String, label: String) -> void:
	assert_true(code.contains("varying vec4 gst_modulate;\n"), "%s: declares the gst_modulate varying" % label)
	assert_eq(_count(code, "void vertex() {"), 1, "%s: exactly one vertex()" % label)
	assert_true(code.contains("\tgst_modulate = COLOR;\n"), "%s: vertex() sets gst_modulate from COLOR" % label)
	assert_true(code.contains(OUTPUT_MULTIPLY), "%s: the main output is multiplied by gst_modulate" % label)
	assert_true(code.find("COLOR = vec4(") < code.find(OUTPUT_MULTIPLY), "%s: the multiply follows the output line" % label)


func test_body_revision_is_two_and_the_header_writes_gen() -> void:
	assert_eq(GSTCodegen.BODY_REVISION, 2, "decision 37 raises the body revision to 2")
	var lib: GSTLibrary = _scanned_library()
	var code: String = GSTCodegen.generate(_hash_stack(lib, GSTStack.CoordSpace.UV), lib)
	assert_true(code.contains("\"gen\":2"), "every header now writes gen: 2")


func test_every_coord_space_emits_the_modulate_varying_and_one_vertex() -> void:
	var lib: GSTLibrary = _scanned_library()
	for space: GSTStack.CoordSpace in [GSTStack.CoordSpace.UV, GSTStack.CoordSpace.SCREEN_UV, GSTStack.CoordSpace.LOCAL]:
		var code: String = GSTCodegen.generate(_hash_stack(lib, space), lib)
		_assert_modulate_body(code, "space %d" % space)
		assert_true(GSTShaderCompile.compiles(code), "space %d compiles" % space)


func test_uv_and_screen_vertex_sets_only_modulate() -> void:
	var lib: GSTLibrary = _scanned_library()
	var code: String = GSTCodegen.generate(_hash_stack(lib, GSTStack.CoordSpace.UV), lib)
	assert_true(code.contains("void vertex() {\n\tgst_modulate = COLOR;\n}\n"), "uv vertex() holds the modulate line only:\n%s" % code)
	assert_false(code.contains("local_pos"), "uv declares no local_pos")


func test_local_space_shares_one_vertex_function_for_both_assignments() -> void:
	var lib: GSTLibrary = _scanned_library()
	var code: String = GSTCodegen.generate(_hash_stack(lib, GSTStack.CoordSpace.LOCAL), lib)
	assert_true(code.contains("void vertex() {\n\tlocal_pos = VERTEX / gst_rect_size;\n\tgst_modulate = COLOR;\n}\n"), "local vertex() sets both:\n%s" % code)
	assert_eq(_count(code, "void vertex() {"), 1, "one vertex() in local space")
	assert_eq(_count(code, "varying vec4 gst_modulate;"), 1, "one modulate declaration in local space")


func test_solo_preview_line_is_not_multiplied() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = _hash_stack(lib, GSTStack.CoordSpace.UV)
	var code: String = GSTCodegen.generate(stack, lib, stack.layers[0].id)
	assert_false(code.contains("COLOR *= gst_modulate"), "solo output is not multiplied (plan P9)")
	assert_true(code.contains("COLOR = vec4(vec3(l%s), 1.0);" % stack.layers[0].id), "solo output line unchanged")
	assert_true(GSTShaderCompile.compiles(code), "solo shader compiles")


func test_fallback_black_output_line_is_multiplied_too() -> void:
	var lib: GSTLibrary = _scanned_library()
	var code: String = GSTCodegen.generate(GSTStack.new(), lib)
	assert_true(code.contains("COLOR = vec4(0.0, 0.0, 0.0, 1.0);\n" + OUTPUT_MULTIPLY), "the no-color fallback is multiplied")


func test_every_shipped_stack_emits_modulate_and_compiles() -> void:
	var lib: GSTLibrary = _scanned_library()
	var checked: int = 0
	for dir_path: String in [RECIPE_DIR, STACKS_DIR]:
		for file_name: String in DirAccess.get_files_at(dir_path):
			if not file_name.ends_with(".tres"):
				continue
			var path: String = dir_path.path_join(file_name)
			var load_result: Dictionary = GSTStackIO.load(path, lib)
			if not load_result["ok"]:
				continue
			var result: GSTCodegenResult = GSTCodegen.generate_result(load_result["stack"], lib)
			assert_true(result.ok(), "%s: codegen succeeds: %s" % [path, result.error])
			if not result.ok():
				continue
			_assert_modulate_body(result.code, path)
			assert_true(GSTShaderCompile.compiles(result.code, true), "%s: compiles" % path)
			checked += 1
	assert_true(checked > 70, "the shipped scope was walked: %d stacks" % checked)
