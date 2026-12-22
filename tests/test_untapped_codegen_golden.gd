extends GSTTestBase

## Frozen codegen text for every shipped recipe and sandbox reference stack,
## tapped stacks included since the v0.3 re-freeze (field taps plan P6; V0_3
## plan phase 4, P7). Fixtures under tests/fixtures/codegen_golden/ hold
## GSTCodegen.generate_result(stack, library).code in full, header included,
## captured by tests/capture_codegen_golden.gd. Only Clock and nonzero
## scroll change the generated text at revision 3.
## capture_codegen_golden.gd reuses the static scope and naming helpers here.

const RECIPE_DIR: String = "res://addons/goshade_turbo/recipes"
const STACKS_DIR: String = "res://sandbox/stacks"
const FIXTURE_DIR: String = "res://tests/fixtures/codegen_golden"
const SANDBOX_PREFIX: String = "ref_"
const SANDBOX_EXTRA_STEMS: Array[String] = ["clouds"]
const GROUP_RECIPES: String = "recipes"
const GROUP_STACKS: String = "stacks"
const CLASSIC_STEMS: Array[String] = ["sprite_classic_holographic", "ref_generative_diagonal_phase", "ref_color_foil"]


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


## Fixture text with CRLF folded to LF: a Windows checkout with
## core.autocrlf rewrites .txt line endings; codegen output never holds CR.
static func read_fixture(path: String) -> String:
	return FileAccess.get_file_as_string(path).replace("\r\n", "\n")


func _scanned_library() -> GSTLibrary:
	var lib: GSTLibrary = GSTLibrary.new()
	lib.scan()
	return lib


func test_every_stack_has_a_fixture() -> void:
	var lib: GSTLibrary = _scanned_library()
	var entries: Array[Dictionary] = scope_entries()
	assert_true(entries.size() > 0, "golden scope is not empty")
	for stem: String in CLASSIC_STEMS:
		assert_true(entries.any(func(row: Dictionary) -> bool: return row["stem"] == stem), "%s in golden scope" % stem)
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
		var fixture: String = fixture_path(entry["group"], entry["stem"])
		assert_true(FileAccess.file_exists(fixture), "%s: missing golden fixture %s" % [entry["path"], fixture])


func test_generated_text_matches_fixture_and_compiles() -> void:
	assert_eq(GSTCodegen.BODY_REVISION, 3, "shared seconds revision")
	var lib: GSTLibrary = _scanned_library()
	var checked: int = 0
	for entry: Dictionary in scope_entries():
		var load_result: Dictionary = GSTStackIO.load(entry["path"], lib)
		if not load_result["ok"]:
			continue
		var stack: GSTStack = load_result["stack"] as GSTStack
		var fixture: String = fixture_path(entry["group"], entry["stem"])
		assert_true(FileAccess.file_exists(fixture), "%s: golden fixture exists" % entry["path"])
		if not FileAccess.file_exists(fixture):
			continue
		var result: GSTCodegenResult = GSTCodegen.generate_result(stack, lib)
		assert_true(result.ok(), "%s: codegen succeeds: %s" % [entry["path"], result.error])
		var expected: String = read_fixture(fixture)
		assert_true(result.code == expected, "%s: generated text differs from %s" % [entry["path"], fixture])
		assert_true(GSTShaderCompile.compiles(result.code, true), "%s: generated shader compiles" % entry["path"])
		var changed: bool = stack.layers.any(func(layer: GSTLayer) -> bool:
			return layer.entry == "generative/clock" or (layer.coord != null and layer.coord.scroll != Vector2.ZERO)
		)
		assert_true(result.code.contains("\"gen\":%d" % (3 if changed else 2)), entry["path"])
		if not changed and stack.layers.all(func(layer: GSTLayer) -> bool: return layer.animation.is_empty()):
			assert_false(result.code.contains("gst_anim_"), "%s: static stack has no animation declarations" % entry["path"])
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
		assert_false(check_result["older"], fixture)
		assert_false(check_result["differs"], "%s: GSTOverwriteCheck reports differs=false: %s" % [fixture, check_result["reason"]])
	DirAccess.remove_absolute(temp_path)
