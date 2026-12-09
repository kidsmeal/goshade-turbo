extends SceneTree

## Writes the golden codegen fixtures read by tests/test_untapped_codegen_golden.gd:
## one tests/fixtures/codegen_golden/<recipes|stacks>__<stem>.txt per untapped
## stack in golden scope, holding GSTCodegen.generate_result(...).code in full.
## Run before any codegen edit, and only to add a new stack's fixture:
## godot --headless --path . -s res://tests/capture_codegen_golden.gd
## Existing fixtures are overwritten, so review `git diff` after a run.

const GoldenTest: GDScript = preload("res://tests/test_untapped_codegen_golden.gd")


func _initialize() -> void:
	var library: GSTLibrary = GSTLibrary.new()
	library.scan()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(GoldenTest.FIXTURE_DIR))
	var written: int = 0
	var failures: int = 0
	for entry: Dictionary in GoldenTest.scope_entries():
		var load_result: Dictionary = GSTStackIO.load(entry["path"], library)
		if not load_result["ok"]:
			print("CAPTURE FAIL %s: %s" % [entry["path"], load_result["reason"]])
			failures += 1
			continue
		var stack: GSTStack = load_result["stack"] as GSTStack
		if GoldenTest.is_tapped(stack):
			print("CAPTURE skip (tapped) %s" % entry["path"])
			continue
		var result: GSTCodegenResult = GSTCodegen.generate_result(stack, library)
		if not result.ok():
			print("CAPTURE FAIL %s: %s" % [entry["path"], result.error])
			failures += 1
			continue
		var path: String = GoldenTest.fixture_path(entry["group"], entry["stem"])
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
