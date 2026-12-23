extends GSTTestBase

const GoldenTest: GDScript = preload("res://tests/test_untapped_codegen_golden.gd")
const AUTO_RECIPES: Array[String] = ["sprite_holographic", "sprite_pearl", "sprite_foil", "sprite_oil_slick", "sprite_opal"]


func test_recipe_defaults_and_independent_copies() -> void:
	var lib: GSTLibrary = GSTLibrary.new()
	lib.scan()
	var found: Array[String] = []
	for entry: Dictionary in GoldenTest.scope_entries():
		if entry.group != GoldenTest.GROUP_RECIPES:
			continue
		var first: Dictionary = GSTStackIO.load(entry.path, lib)
		var second: Dictionary = GSTStackIO.load(entry.path, lib)
		assert_true(first.ok and second.ok, "%s loads twice" % entry.path)
		if not first.ok or not second.ok:
			continue
		var expected: int = GSTStack.FitMode.AUTO if entry.stem in AUTO_RECIPES else GSTStack.FitMode.OFF
		assert_eq(first.stack.fit_mode, expected, "%s default" % entry.stem)
		assert_eq(second.stack.fit_mode, expected, "%s second copy" % entry.stem)
		first.stack.fit_mode = GSTStack.FitMode.MANUAL
		assert_eq(second.stack.fit_mode, expected, "%s independent copies" % entry.stem)
		if entry.stem in AUTO_RECIPES:
			found.append(entry.stem)
			var header: String = GSTHeader.header_line(second.stack, lib)
			var data: Dictionary = JSON.parse_string(GSTHeader.serialize(second.stack, lib))
			assert_eq(int(data.schema), 6, "%s schema" % entry.stem)
			var recovered: Dictionary = GSTHeader.parse(header, lib)
			assert_true(recovered.ok, "%s recovery: %s" % [entry.stem, recovered.reason])
			if recovered.ok:
				assert_eq(recovered.stack.fit_mode, GSTStack.FitMode.AUTO, "%s recovered fit" % entry.stem)
	assert_eq(found.size(), AUTO_RECIPES.size(), "all approved recipes found")


func test_older_saved_stack_stays_off() -> void:
	var lib: GSTLibrary = GSTLibrary.new()
	lib.scan()
	var path: String = "res://sandbox/stacks/ref_generative_fbm.tres"
	assert_false(FileAccess.get_file_as_string(path).contains("fit_mode"), "older stack has no fit setting")
	var loaded: Dictionary = GSTStackIO.load(path, lib)
	assert_true(loaded.ok, "older stack loads: %s" % loaded.reason)
	if loaded.ok:
		assert_eq(loaded.stack.fit_mode, GSTStack.FitMode.OFF, "older stack remains off")
