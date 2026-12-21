extends SceneTree

## Writes the golden codegen fixtures read by tests/test_untapped_codegen_golden.gd:
## one tests/fixtures/codegen_golden/<recipes|stacks>__<stem>.txt per stack in
## golden scope, tapped stacks included, holding
## GSTCodegen.generate_result(...).code in full. Run when a codegen body change
## re-freezes the fixtures (GSTCodegen.BODY_REVISION), or to add a new stack's:
## godot --headless --path . -s res://tests/capture_codegen_golden.gd
## Append -- --classic to capture only Classic Holographic and its reference stacks.
## Existing fixtures are overwritten, so review `git diff` after a run.

const GoldenTest: GDScript = preload("res://tests/test_untapped_codegen_golden.gd")


func _initialize() -> void:
	var library: GSTLibrary = GSTLibrary.new()
	library.scan()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(GoldenTest.FIXTURE_DIR))
	var classic: bool = OS.get_cmdline_user_args().has("--classic")
	var written: int = 0
	var failures: int = 0
	for entry: Dictionary in GoldenTest.scope_entries():
		if classic and entry["stem"] not in GoldenTest.CLASSIC_STEMS:
			continue
		var load_result: Dictionary = GSTStackIO.load(entry["path"], library)
		if not load_result["ok"]:
			print("CAPTURE FAIL %s: %s" % [entry["path"], load_result["reason"]])
			failures += 1
			continue
		var stack: GSTStack = load_result["stack"] as GSTStack
		var result: GSTCodegenResult = GSTCodegen.generate_result(stack, library)
		if not result.ok():
			print("CAPTURE FAIL %s: %s" % [entry["path"], result.error])
			failures += 1
			continue
		if not GSTShaderCompile.compiles(result.code, true):
			print("CAPTURE FAIL %s: compile" % entry["path"])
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
	if classic and written != GoldenTest.CLASSIC_STEMS.size():
		failures += 1
	print("CAPTURE written=%d failures=%d" % [written, failures])
	quit(1 if failures > 0 else 0)
