extends SceneTree

## Writes the pre-v0.3 export fixtures read by the older-version checks and
## the schema 3 byte-identical render check (docs/dev/V0_3_DESIGN_reviewed-plan.md,
## P5): tests/fixtures/pre_v0_3_exports/<group>__<stem>.txt holding
## GSTExport.build(stack, library).code in full for each stack in STACKS.
## Run once, on codegen at tag v0.2.3, before any v0.3 codegen change:
## godot --headless --path . -s res://tests/capture_pre_v0_3_exports.gd
## Existing fixtures are overwritten, so review `git diff` after a run.
## The .txt extension keeps Godot from importing the exports as shaders.

const FIXTURE_DIR: String = "res://tests/fixtures/pre_v0_3_exports"
const STACKS: Array[Dictionary] = [
	{"group": "recipes", "stem": "clouds", "path": "res://addons/goshade_turbo/recipes/clouds.tres"},
	{"group": "recipes", "stem": "outline", "path": "res://addons/goshade_turbo/recipes/outline.tres"},
	{"group": "stacks", "stem": "ref_source_texture", "path": "res://sandbox/stacks/ref_source_texture.tres"},
]


func _initialize() -> void:
	var library: GSTLibrary = GSTLibrary.new()
	library.scan()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(FIXTURE_DIR))
	var written: int = 0
	var failures: int = 0
	for entry: Dictionary in STACKS:
		var load_result: Dictionary = GSTStackIO.load(entry["path"], library)
		if not load_result["ok"]:
			print("CAPTURE FAIL %s: %s" % [entry["path"], load_result["reason"]])
			failures += 1
			continue
		var result: GSTCodegenResult = GSTExport.build(load_result["stack"] as GSTStack, library)
		if not result.ok():
			print("CAPTURE FAIL %s: %s" % [entry["path"], result.error])
			failures += 1
			continue
		var path: String = "%s/%s__%s.txt" % [FIXTURE_DIR, entry["group"], entry["stem"]]
		var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
		if file == null:
			print("CAPTURE FAIL %s: cannot open for write" % path)
			failures += 1
			continue
		file.store_string(result.code)
		file.close()
		written += 1
	print("CAPTURE written=%d failures=%d" % [written, failures])
	quit(1 if failures > 0 else 0)
