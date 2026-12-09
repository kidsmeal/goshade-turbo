extends GSTTestBase

## Field taps phase 2: frozen codegen text for every untapped shipped recipe
## and sandbox reference stack (docs/dev/FIELD_TAPS_reviewed-plan.md, P6).
## Fixtures under tests/fixtures/codegen_golden/ hold
## GSTCodegen.generate_result(stack, library).code in full, header included,
## captured by tests/capture_codegen_golden.gd against pre-tap codegen. Later
## phases must keep every fixture byte-identical.
## capture_codegen_golden.gd reuses the static scope and naming helpers here.

const RECIPE_DIR: String = "res://addons/goshade_turbo/recipes"
const STACKS_DIR: String = "res://sandbox/stacks"
const FIXTURE_DIR: String = "res://tests/fixtures/codegen_golden"
const SANDBOX_PREFIX: String = "ref_"
const SANDBOX_EXTRA_STEMS: Array[String] = ["clouds"]
const GROUP_RECIPES: String = "recipes"
const GROUP_STACKS: String = "stacks"


## Every stack in golden scope: `{group, stem, path}`, sorted by group then
## stem. Recipes: every .tres in RECIPE_DIR. Sandbox: ref_*.tres plus the
## stems in SANDBOX_EXTRA_STEMS. weird1/weird2 are scratch files, excluded.
static func scope_entries() -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	for stem: String in _tres_stems(RECIPE_DIR):
		entries.append({"group": GROUP_RECIPES, "stem": stem, "path": "%s/%s.tres" % [RECIPE_DIR, stem]})
	for stem: String in _tres_stems(STACKS_DIR):
		if stem.begins_with(SANDBOX_PREFIX) or stem in SANDBOX_EXTRA_STEMS:
			entries.append({"group": GROUP_STACKS, "stem": stem, "path": "%s/%s.tres" % [STACKS_DIR, stem]})
	return entries


static func fixture_path(group: String, stem: String) -> String:
	return "%s/%s__%s.txt" % [FIXTURE_DIR, group, stem]


static func _tres_stems(dir_path: String) -> Array[String]:
	var stems: Array[String] = []
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return stems
	for file_name: String in dir.get_files():
		if file_name.ends_with(".tres"):
			stems.append(file_name.get_basename())
	stems.sort()
	return stems


## True when some filter layer's slot targets a layer that is not a source.
static func is_tapped(stack: GSTStack) -> bool:
	for layer: GSTLayer in stack.layers:
		if not String(layer.entry).begins_with("filter/"):
			continue
		for slot_name: Variant in layer.slots.keys():
			var target: StringName = layer.slots[slot_name]
			if target != &"" and not GSTStackOps.is_source_layer(stack, target):
				return true
	return false


## Fixture text with CRLF folded to LF: a Windows checkout with
## core.autocrlf rewrites .txt line endings; codegen output never holds CR.
static func read_fixture(path: String) -> String:
	return FileAccess.get_file_as_string(path).replace("\r\n", "\n")


func _scanned_library() -> GSTLibrary:
	var lib: GSTLibrary = GSTLibrary.new()
	lib.scan()
	return lib


func test_every_untapped_stack_has_a_fixture() -> void:
	var lib: GSTLibrary = _scanned_library()
	var entries: Array[Dictionary] = scope_entries()
	assert_true(entries.size() > 0, "golden scope is not empty")
	var recipe_count: int = 0
	for entry: Dictionary in entries:
		if entry["group"] == GROUP_RECIPES:
			recipe_count += 1
	assert_eq(recipe_count, _tres_stems(RECIPE_DIR).size(), "every recipe is in golden scope")
	for entry: Dictionary in entries:
		var load_result: Dictionary = GSTStackIO.load(entry["path"], lib)
		assert_true(load_result["ok"], "%s loads: %s" % [entry["path"], load_result["reason"]])
		if not load_result["ok"]:
			continue
		if is_tapped(load_result["stack"] as GSTStack):
			continue
		var fixture: String = fixture_path(entry["group"], entry["stem"])
		assert_true(FileAccess.file_exists(fixture), "%s: missing golden fixture %s" % [entry["path"], fixture])


func test_generated_text_matches_fixture_and_compiles() -> void:
	var lib: GSTLibrary = _scanned_library()
	var checked: int = 0
	for entry: Dictionary in scope_entries():
		var load_result: Dictionary = GSTStackIO.load(entry["path"], lib)
		if not load_result["ok"]:
			continue
		var stack: GSTStack = load_result["stack"] as GSTStack
		if is_tapped(stack):
			continue
		var fixture: String = fixture_path(entry["group"], entry["stem"])
		if not FileAccess.file_exists(fixture):
			continue
		var result: GSTCodegenResult = GSTCodegen.generate_result(stack, lib)
		assert_true(result.ok(), "%s: codegen succeeds: %s" % [entry["path"], result.error])
		var expected: String = read_fixture(fixture)
		assert_true(result.code == expected, "%s: generated text differs from %s" % [entry["path"], fixture])
		assert_true(GSTShaderCompile.compiles(result.code, true), "%s: generated shader compiles" % entry["path"])
		checked += 1
	print("golden fixtures checked: %d" % checked)
	assert_true(checked > 0, "at least one golden fixture was checked")


func test_overwrite_check_reports_no_difference_on_each_fixture() -> void:
	var lib: GSTLibrary = _scanned_library()
	var temp_path: String = "user://gst_test_golden_overwrite.gdshader"
	for entry: Dictionary in scope_entries():
		var fixture: String = fixture_path(entry["group"], entry["stem"])
		if not FileAccess.file_exists(fixture):
			continue
		var file: FileAccess = FileAccess.open(temp_path, FileAccess.WRITE)
		file.store_string(read_fixture(fixture))
		file.close()
		var check_result: Dictionary = GSTOverwriteCheck.check(temp_path, lib)
		assert_true(check_result["has_header"], "%s: fixture has a header line" % fixture)
		assert_false(check_result["differs"], "%s: GSTOverwriteCheck reports differs=false: %s" % [fixture, check_result["reason"]])
	DirAccess.remove_absolute(temp_path)
