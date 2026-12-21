extends GSTTestBase

## GSTExport.write as a staged pair (V0_3_1 plan phase 5, decisions 50 to 52):
## the fault matrix over GSTSafeWrite.fault. Writes only under user://.

const CLOUDS_PATH: String = "res://addons/goshade_turbo/recipes/clouds.tres"
const DIR: String = "user://gst_test_export_staging"
const STATES: Array[String] = ["both", "shader_only", "material_only", "neither"]
const TEST_UID: String = "uid://gsttestexportstaging01"


func _scanned_library() -> GSTLibrary:
	var lib: GSTLibrary = GSTLibrary.new()
	lib.scan()
	return lib


func _clouds(lib: GSTLibrary) -> GSTStack:
	var loaded: Dictionary = GSTStackIO.load(CLOUDS_PATH, lib)
	assert_true(loaded["ok"], "clouds recipe loads: %s" % loaded["reason"])
	return loaded["stack"]


## A one-layer fill stack: its export differs from clouds in shader and material.
func _fill_stack() -> GSTStack:
	var stack: GSTStack = GSTStack.new()
	var layer: GSTLayer = GSTStackOps.add_layer(stack, "color/fill", GSTLayer.Kind.COLOR, false)
	stack.output_color = layer.id
	return stack


func _remove(path: String) -> void:
	if FileAccess.file_exists(path):
		if FileAccess.get_read_only_attribute(path):
			FileAccess.set_read_only_attribute(path, false)
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _clean(shader_path: String) -> void:
	GSTSafeWrite.clear_fault()
	var material_path: String = GSTExportMaterial.material_path(shader_path)
	for target: String in [shader_path, material_path, shader_path.get_basename() + "_animation.gd"]:
		for suffix: String in ["", GSTSafeWrite.TMP_SUFFIX, GSTSafeWrite.BAK_SUFFIX]:
			_remove(target + suffix)


func _shader_path(stem: String) -> String:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	return "%s/%s.gdshader" % [DIR, stem]


## Writes the fill export, then removes the file a state omits.
func _prepare(lib: GSTLibrary, shader_path: String, state: String) -> void:
	_clean(shader_path)
	if state == "neither":
		return
	var seeded: Dictionary = GSTExport.write(_fill_stack(), lib, shader_path, true)
	assert_true(seeded["ok"], "%s: seed export ok: %s" % [state, seeded["reason"]])
	if state == "shader_only":
		_remove(GSTExportMaterial.material_path(shader_path))
	elif state == "material_only":
		_remove(shader_path)


## `{path: bytes}` for each present file of the pair; an absent file has no key.
func _snapshot(shader_path: String) -> Dictionary:
	var snapshot: Dictionary = {}
	for path: String in [shader_path, GSTExportMaterial.material_path(shader_path), shader_path.get_basename() + "_animation.gd"]:
		if FileAccess.file_exists(path):
			snapshot[path] = FileAccess.get_file_as_bytes(path)
	return snapshot


func _no_leftovers(shader_path: String) -> bool:
	for target: String in [shader_path, GSTExportMaterial.material_path(shader_path), shader_path.get_basename() + "_animation.gd"]:
		if FileAccess.file_exists(target + GSTSafeWrite.TMP_SUFFIX) or FileAccess.file_exists(target + GSTSafeWrite.BAK_SUFFIX):
			return false
	return true


func _write_text(path: String, text: String) -> void:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


## Step names the rename counter walks for `state`, in call order.
func _rename_steps(state: String) -> Array[String]:
	var steps: Array[String] = []
	if state == "both" or state == "shader_only":
		steps.append("backup")
	steps.append("replace")
	if state == "both" or state == "material_only":
		steps.append("backup")
	steps.append("replace")
	return steps


func _assert_export_succeeded(lib: GSTLibrary, shader_path: String, result: Dictionary, label: String) -> void:
	assert_true(result["ok"], "%s: export ok: %s" % [label, result["reason"]])
	var expected: GSTCodegenResult = GSTExport.build(_clouds(lib), lib)
	assert_eq(FileAccess.get_file_as_string(shader_path), expected.code, "%s: new shader on disk" % label)
	var material: ShaderMaterial = ResourceLoader.load(GSTExportMaterial.material_path(shader_path), "ShaderMaterial", ResourceLoader.CACHE_MODE_IGNORE) as ShaderMaterial
	assert_not_null(material, "%s: new material loads" % label)
	assert_true(_no_leftovers(shader_path), "%s: no tmp or bak after the export" % label)


func _assert_rolled_back(shader_path: String, before: Dictionary, result: Dictionary, step: String, label: String) -> void:
	assert_false(result["ok"], "%s: export fails" % label)
	assert_true(String(result["reason"]).contains(step), "%s: reason names step '%s': %s" % [label, step, result["reason"]])
	assert_eq(_snapshot(shader_path), before, "%s: both targets byte-identical (absent stays absent)" % label)
	assert_true(_no_leftovers(shader_path), "%s: no tmp or bak" % label)


func _run_fault(lib: GSTLibrary, shader_path: String, state: String, fault: Dictionary, step: String) -> void:
	var label: String = "%s %s" % [state, str(fault)]
	_prepare(lib, shader_path, state)
	var before: Dictionary = _snapshot(shader_path)
	GSTSafeWrite.clear_fault()
	GSTSafeWrite.fault = fault
	var result: Dictionary = GSTExport.write(_clouds(lib), lib, shader_path, true)
	GSTSafeWrite.clear_fault()
	_assert_rolled_back(shader_path, before, result, step, label)
	var retry: Dictionary = GSTExport.write(_clouds(lib), lib, shader_path, true)
	_assert_export_succeeded(lib, shader_path, retry, "%s retry" % label)


func test_stage_and_verify_faults_leave_both_targets_unchanged() -> void:
	var lib: GSTLibrary = _scanned_library()
	var shader_path: String = _shader_path("stage_verify")
	for state: String in STATES:
		for step: String in ["stage", "verify"]:
			for n: int in [1, 2]:
				_run_fault(lib, shader_path, state, {"step": step, "n": n}, step)
	_clean(shader_path)


func test_rename_faults_leave_both_targets_unchanged() -> void:
	var lib: GSTLibrary = _scanned_library()
	var shader_path: String = _shader_path("rename")
	for state: String in STATES:
		var steps: Array[String] = _rename_steps(state)
		for n: int in range(1, steps.size() + 1):
			_run_fault(lib, shader_path, state, {"step": "rename", "n": n}, steps[n - 1])
		_prepare(lib, shader_path, state)
		GSTSafeWrite.clear_fault()
		GSTSafeWrite.fault = {"step": "rename", "n": steps.size() + 1}
		var past_end: Dictionary = GSTExport.write(_clouds(lib), lib, shader_path, true)
		GSTSafeWrite.clear_fault()
		assert_true(past_end["ok"], "%s: a rename fault past the last rename does not fire" % state)
	_clean(shader_path)


func test_first_export_with_any_fault_leaves_no_target() -> void:
	var lib: GSTLibrary = _scanned_library()
	var shader_path: String = _shader_path("first")
	var faults: Array[Dictionary] = [
		{"step": "stage", "n": 1}, {"step": "stage", "n": 2}, {"step": "verify", "n": 1}, {"step": "verify", "n": 2},
		{"step": "rename", "n": 1}, {"step": "rename", "n": 2},
	]
	for fault: Dictionary in faults:
		_clean(shader_path)
		GSTSafeWrite.fault = fault
		var result: Dictionary = GSTExport.write(_clouds(lib), lib, shader_path, true)
		GSTSafeWrite.clear_fault()
		assert_false(result["ok"], "%s: export fails" % str(fault))
		assert_false(FileAccess.file_exists(shader_path), "%s: no shader" % str(fault))
		assert_false(FileAccess.file_exists(GSTExportMaterial.material_path(shader_path)), "%s: no material" % str(fault))
		assert_true(_no_leftovers(shader_path), "%s: no tmp or bak" % str(fault))
	_clean(shader_path)


func test_failed_restore_keeps_the_backup_and_the_next_export_refuses_it() -> void:
	var lib: GSTLibrary = _scanned_library()
	var shader_path: String = _shader_path("restore")
	var material_path: String = GSTExportMaterial.material_path(shader_path)
	_prepare(lib, shader_path, "both")
	var old_shader: PackedByteArray = FileAccess.get_file_as_bytes(shader_path)
	var old_material: PackedByteArray = FileAccess.get_file_as_bytes(material_path)
	GSTSafeWrite.clear_fault()
	GSTSafeWrite.fault = {"step": "rename", "n": 3, "then": {"step": "restore", "n": 1}}
	var result: Dictionary = GSTExport.write(_clouds(lib), lib, shader_path, true)
	GSTSafeWrite.clear_fault()
	var shader_bak: String = shader_path + GSTSafeWrite.BAK_SUFFIX
	assert_false(result["ok"], "export fails")
	assert_true(String(result["reason"]).contains("restore"), "reason names the restore step: %s" % result["reason"])
	assert_true(String(result["reason"]).contains(shader_bak), "reason names the kept backup: %s" % result["reason"])
	assert_eq(FileAccess.get_file_as_bytes(shader_bak), old_shader, "the backup holds the previous shader")
	assert_eq(FileAccess.get_file_as_bytes(material_path), old_material, "the material was never replaced")
	assert_false(FileAccess.file_exists(material_path + GSTSafeWrite.BAK_SUFFIX), "no material backup")
	assert_false(FileAccess.file_exists(shader_path + GSTSafeWrite.TMP_SUFFIX) or FileAccess.file_exists(material_path + GSTSafeWrite.TMP_SUFFIX), "no tmp")

	var refused: Dictionary = GSTExport.write(_clouds(lib), lib, shader_path, true)
	assert_false(refused["ok"], "the next export refuses while the backup exists")
	assert_true(String(refused["reason"]).contains(shader_bak), "the refusal names the backup: %s" % refused["reason"])
	assert_false(bool(refused["needs_confirmation"]), "a backup refusal is not an overwrite confirmation")
	assert_true(FileAccess.file_exists(shader_bak), "the refusal leaves the backup in place")

	_remove(shader_bak)
	var retry: Dictionary = GSTExport.write(_clouds(lib), lib, shader_path, true)
	_assert_export_succeeded(lib, shader_path, retry, "after removing the backup by hand")
	_clean(shader_path)


func test_a_backup_that_cannot_be_removed_is_reported_and_the_next_export_refuses_it() -> void:
	var lib: GSTLibrary = _scanned_library()
	var shader_path: String = _shader_path("remove_bak")
	var material_path: String = GSTExportMaterial.material_path(shader_path)
	_prepare(lib, shader_path, "both")
	GSTSafeWrite.clear_fault()
	GSTSafeWrite.fault = {"step": "remove", "n": 1}
	var result: Dictionary = GSTExport.write(_clouds(lib), lib, shader_path, true)
	GSTSafeWrite.clear_fault()
	var shader_bak: String = shader_path + GSTSafeWrite.BAK_SUFFIX
	assert_true(result["ok"], "the export succeeds: %s" % result["reason"])
	var expected: GSTCodegenResult = GSTExport.build(_clouds(lib), lib)
	assert_eq(FileAccess.get_file_as_string(shader_path), expected.code, "the new shader is on disk")
	assert_eq(result["leftover_backups"], [shader_bak] as Array[String], "leftover_backups names the backup")
	assert_true(String(result["reason"]).contains("was not removed"), "reason holds the removal error: %s" % result["reason"])
	assert_true(String(result["reason"]).contains(shader_bak), "reason names the backup: %s" % result["reason"])
	assert_true(FileAccess.file_exists(shader_bak), "the backup is still on disk")
	assert_false(FileAccess.file_exists(material_path + GSTSafeWrite.BAK_SUFFIX), "the material backup was removed")

	var refused: Dictionary = GSTExport.write(_clouds(lib), lib, shader_path, true)
	assert_false(refused["ok"], "the next export refuses")
	assert_true(String(refused["reason"]).contains(shader_bak), "the refusal names the backup: %s" % refused["reason"])
	assert_true(FileAccess.file_exists(shader_bak), "the refusal leaves the backup in place")
	_clean(shader_path)


func test_a_leftover_tmp_beside_a_target_is_removed_by_the_export() -> void:
	var lib: GSTLibrary = _scanned_library()
	var shader_path: String = _shader_path("stale_tmp")
	_prepare(lib, shader_path, "both")
	_write_text(shader_path + GSTSafeWrite.TMP_SUFFIX, "stale shader tmp")
	_write_text(GSTExportMaterial.material_path(shader_path) + GSTSafeWrite.TMP_SUFFIX, "stale material tmp")
	var result: Dictionary = GSTExport.write(_clouds(lib), lib, shader_path, true)
	_assert_export_succeeded(lib, shader_path, result, "stale tmp")
	_clean(shader_path)


func test_re_export_keeps_the_existing_material_uid() -> void:
	var lib: GSTLibrary = _scanned_library()
	var shader_path: String = _shader_path("uid")
	var material_path: String = GSTExportMaterial.material_path(shader_path)
	_prepare(lib, shader_path, "both")
	var text: String = FileAccess.get_file_as_string(material_path)
	assert_true(text.contains(" format=3"), "header has the format attribute the test edits")
	_write_text(material_path, text.replace(" format=3", " format=3 uid=\"%s\"" % TEST_UID))
	var result: Dictionary = GSTExport.write(_clouds(lib), lib, shader_path, true)
	_assert_export_succeeded(lib, shader_path, result, "uid re-export")
	var header: String = FileAccess.get_file_as_string(material_path).split("\n")[0]
	assert_true(header.contains("uid=\"%s\"" % TEST_UID), "the re-exported material keeps its uid: %s" % header)
	_clean(shader_path)


func test_a_read_only_target_refuses_before_anything_changes() -> void:
	var lib: GSTLibrary = _scanned_library()
	var shader_path: String = _shader_path("readonly")
	var material_path: String = GSTExportMaterial.material_path(shader_path)
	_prepare(lib, shader_path, "both")
	FileAccess.set_read_only_attribute(material_path, true)
	if not FileAccess.get_read_only_attribute(material_path):
		# Godot implements the attribute on Windows, macOS, iOS and BSD only.
		print("SKIP test_a_read_only_target_refuses_before_anything_changes: no read-only attribute on %s" % OS.get_name())
		_clean(shader_path)
		return
	var before: Dictionary = _snapshot(shader_path)
	var result: Dictionary = GSTExport.write(_clouds(lib), lib, shader_path, true)
	FileAccess.set_read_only_attribute(material_path, false)
	assert_false(result["ok"], "a read-only material refuses")
	assert_eq(result["reason"], "%s is read-only" % material_path, "reason names the target")
	assert_eq(_snapshot(shader_path), before, "both targets unchanged")
	assert_true(_no_leftovers(shader_path), "no tmp or bak")
	_clean(shader_path)


func test_a_material_that_cannot_be_replaced_rolls_the_shader_back() -> void:
	var lib: GSTLibrary = _scanned_library()
	var shader_path: String = _shader_path("matdir")
	var material_path: String = GSTExportMaterial.material_path(shader_path)
	_prepare(lib, shader_path, "shader_only")
	var before: Dictionary = _snapshot(shader_path)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(material_path))
	var result: Dictionary = GSTExport.write(_clouds(lib), lib, shader_path, true)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(material_path))
	assert_false(result["ok"], "export fails onto a directory")
	assert_true(String(result["reason"]).contains("replace"), "reason names the step: %s" % result["reason"])
	assert_eq(_snapshot(shader_path), before, "shader bytes unchanged")
	assert_true(_no_leftovers(shader_path), "no tmp or bak")
	_clean(shader_path)


func test_the_success_result_carries_exactly_the_contract_keys() -> void:
	var lib: GSTLibrary = _scanned_library()
	var shader_path: String = _shader_path("contract")
	_clean(shader_path)
	var result: Dictionary = GSTExport.write(_clouds(lib), lib, shader_path, true)
	assert_true(result["ok"], "export ok: %s" % result["reason"])
	var keys: Array = result.keys()
	keys.sort()
	assert_eq(keys, ["code", "leftover_backups", "material_path", "needs_confirmation", "ok", "older", "reason"], "success result keys")
	assert_eq(result["material_path"], GSTExportMaterial.material_path(shader_path), "material_path on success")
	assert_eq(result["leftover_backups"], [] as Array[String], "no leftover backups on a clean export")
	assert_eq(result["code"], FileAccess.get_file_as_string(shader_path), "code is the written shader")
	_clean(shader_path)


func test_helper_transaction_faults_restore_all_selected_files() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = GSTStackIO.load("res://addons/goshade_turbo/recipes/sprite_classic_holographic.tres", lib).stack
	var layer: GSTLayer = stack.layers[1]
	layer.animation.phase_offset = GSTAnimation.defaults(layer, "phase_offset", "mouse_position")
	var path: String = _shader_path("transaction")
	var helper: String = path.get_basename() + "_animation.gd"
	_clean(path)
	for step: String in ["stage", "verify", "rename"]:
		GSTSafeWrite.fault = {"step": step, "n": 3}
		var first: Dictionary = GSTExport.write(stack, lib, path, false, GSTExport.Helper.WRITE)
		GSTSafeWrite.clear_fault()
		_assert_rolled_back(path, {}, first, "replace" if step == "rename" else step, step)
	_prepare(lib, path, "both")
	_write_text(helper, "extends Node\n")
	var before: Dictionary = _snapshot(path)
	var faults: Dictionary = {
		"stage": {"step": "stage", "n": 3}, "verify": {"step": "verify", "n": 3},
		"backup": {"step": "rename", "n": 5}, "replace": {"step": "rename", "n": 6},
		"restore": {"step": "rename", "n": 6, "then": {"step": "restore", "n": 1}},
	}
	for step: String in faults:
		GSTSafeWrite.clear_fault()
		GSTSafeWrite.fault = faults[step]
		var result: Dictionary = GSTExport.write(stack, lib, path, true, GSTExport.Helper.OVERWRITE)
		GSTSafeWrite.clear_fault()
		_assert_rolled_back(path, before, result, step, step)
		assert_true(result.reason.contains(helper), result.reason)
	GSTSafeWrite.fault = {"step": "remove", "n": 3}
	var finished: Dictionary = GSTExport.write(stack, lib, path, true, GSTExport.Helper.OVERWRITE)
	GSTSafeWrite.clear_fault()
	var bak: String = helper + GSTSafeWrite.BAK_SUFFIX
	assert_true(finished.ok and finished.reason.contains(bak), finished.reason)
	assert_eq(finished.leftover_backups, [bak], "leftover helper backup")
	assert_eq(FileAccess.get_file_as_bytes(bak), before[helper], "backup recoverable")
	var blocked: Dictionary = GSTExport.write(stack, lib, path, true, GSTExport.Helper.WRITE)
	assert_true(not blocked.ok and blocked.reason.contains(bak), blocked.reason)
	_clean(path)
