extends GSTTestBase

## GSTSafeWrite: staging, verify, backup, replace, rollback, finish and the
## fault seam. Writes only under user://.

const DIR: String = "user://gst_test_safe_write"
const OLD_A: String = "old a"
const OLD_B: String = "old b"
const NEW_A: String = "new a"
const NEW_B: String = "new b"


func _a() -> String:
	return DIR + "/a.gdshader"


func _b() -> String:
	return DIR + "/b_material.tres"


func _reset() -> void:
	GSTSafeWrite.clear_fault()
	if DirAccess.dir_exists_absolute(DIR):
		for entry: String in DirAccess.get_files_at(DIR):
			var path: String = DIR + "/" + entry
			if FileAccess.get_read_only_attribute(path):
				FileAccess.set_read_only_attribute(path, false)
			DirAccess.remove_absolute(path)
	else:
		DirAccess.make_dir_recursive_absolute(DIR)


func _write(path: String, text: String) -> void:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _read(path: String) -> String:
	return FileAccess.get_file_as_string(path)


func _bytes(text: String) -> PackedByteArray:
	return text.to_utf8_buffer()


func _no_leftovers(target: String) -> bool:
	return not FileAccess.file_exists(target + GSTSafeWrite.TMP_SUFFIX) and not FileAccess.file_exists(target + GSTSafeWrite.BAK_SUFFIX)


## Stages and replaces both targets. Returns the replaced entries.
func _swap_pair() -> Array[Dictionary]:
	var replaced: Array[Dictionary] = []
	GSTSafeWrite.stage_bytes(_a(), _bytes(NEW_A))
	GSTSafeWrite.stage_bytes(_b(), _bytes(NEW_B))
	replaced.append(GSTSafeWrite.replace(_a()))
	replaced.append(GSTSafeWrite.replace(_b()))
	return replaced


func test_stage_bytes_writes_tmp_and_leaves_target() -> void:
	_reset()
	_write(_a(), OLD_A)
	var result: Dictionary = GSTSafeWrite.stage_bytes(_a(), _bytes(NEW_A))
	assert_true(result["ok"], "stage succeeds: %s" % result["reason"])
	assert_eq(FileAccess.get_file_as_bytes(_a() + GSTSafeWrite.TMP_SUFFIX), _bytes(NEW_A), "tmp holds the staged bytes")
	assert_eq(_read(_a()), OLD_A, "target untouched")
	_reset()


func test_preflight_removes_stale_tmp() -> void:
	_reset()
	_write(_a() + GSTSafeWrite.TMP_SUFFIX, "stale")
	var targets: Array[String] = [_a(), _b()]
	var result: Dictionary = GSTSafeWrite.preflight(targets)
	assert_true(result["ok"], "preflight passes: %s" % result["reason"])
	assert_false(FileAccess.file_exists(_a() + GSTSafeWrite.TMP_SUFFIX), "stale tmp removed")
	_reset()


func test_preflight_refuses_a_backup_and_names_it() -> void:
	_reset()
	_write(_a() + GSTSafeWrite.BAK_SUFFIX, "only copy")
	_write(_b() + GSTSafeWrite.BAK_SUFFIX, "other copy")
	_write(_a() + GSTSafeWrite.TMP_SUFFIX, "stale")
	var targets: Array[String] = [_a(), _b()]
	var result: Dictionary = GSTSafeWrite.preflight(targets)
	assert_false(result["ok"], "preflight refuses")
	assert_true(String(result["reason"]).contains(_a() + GSTSafeWrite.BAK_SUFFIX), "reason names the first backup")
	assert_true(String(result["reason"]).contains(_b() + GSTSafeWrite.BAK_SUFFIX), "reason names the second backup")
	assert_eq(_read(_a() + GSTSafeWrite.BAK_SUFFIX), "only copy", "backup left in place")
	assert_true(FileAccess.file_exists(_a() + GSTSafeWrite.TMP_SUFFIX), "nothing changes on refusal")
	_reset()


func test_preflight_refuses_a_read_only_target() -> void:
	_reset()
	_write(_a(), OLD_A)
	FileAccess.set_read_only_attribute(_a(), true)
	if not FileAccess.get_read_only_attribute(_a()):
		# Godot implements the attribute on Windows, macOS, iOS and BSD only.
		print("SKIP test_preflight_refuses_a_read_only_target: no read-only attribute on %s" % OS.get_name())
		_reset()
		return
	_write(_b() + GSTSafeWrite.TMP_SUFFIX, "stale")
	var targets: Array[String] = [_b(), _a()]
	var result: Dictionary = GSTSafeWrite.preflight(targets)
	assert_false(result["ok"], "preflight refuses a read-only target")
	assert_eq(result["reason"], "%s is read-only" % _a(), "reason names the target")
	assert_true(FileAccess.file_exists(_b() + GSTSafeWrite.TMP_SUFFIX), "nothing changes on refusal")
	_reset()


func test_replace_existing_target_keeps_backup() -> void:
	_reset()
	_write(_a(), OLD_A)
	GSTSafeWrite.stage_bytes(_a(), _bytes(NEW_A))
	var result: Dictionary = GSTSafeWrite.replace(_a())
	assert_true(result["ok"], "replace succeeds: %s" % result["reason"])
	assert_true(result["backed_up"], "existing target was backed up")
	assert_eq(_read(_a()), NEW_A, "target holds the new bytes")
	assert_eq(_read(_a() + GSTSafeWrite.BAK_SUFFIX), OLD_A, "backup holds the old bytes")
	assert_false(FileAccess.file_exists(_a() + GSTSafeWrite.TMP_SUFFIX), "tmp consumed")
	_reset()


func test_replace_new_target_makes_no_backup() -> void:
	_reset()
	GSTSafeWrite.stage_bytes(_a(), _bytes(NEW_A))
	var result: Dictionary = GSTSafeWrite.replace(_a())
	assert_true(result["ok"], "replace succeeds: %s" % result["reason"])
	assert_false(result["backed_up"], "new target needs no backup")
	assert_eq(_read(_a()), NEW_A, "target holds the new bytes")
	assert_false(FileAccess.file_exists(_a() + GSTSafeWrite.BAK_SUFFIX), "no backup file")
	_reset()


func test_finish_removes_backups() -> void:
	_reset()
	_write(_a(), OLD_A)
	_write(_b(), OLD_B)
	var replaced: Array[Dictionary] = _swap_pair()
	var result: Dictionary = GSTSafeWrite.finish(replaced)
	assert_true(result["ok"], "finish succeeds: %s" % result["reason"])
	assert_true(_no_leftovers(_a()) and _no_leftovers(_b()), "no tmp or backup remains")
	assert_eq(_read(_a()), NEW_A, "first target keeps the new bytes")
	assert_eq(_read(_b()), NEW_B, "second target keeps the new bytes")
	_reset()


func test_rollback_after_two_replaces_restores_both() -> void:
	_reset()
	_write(_a(), OLD_A)
	_write(_b(), OLD_B)
	var replaced: Array[Dictionary] = _swap_pair()
	var staged: Array[String] = [_a(), _b()]
	var result: Dictionary = GSTSafeWrite.rollback(replaced, staged)
	assert_true(result["ok"], "rollback succeeds: %s" % result["reason"])
	assert_eq(_read(_a()), OLD_A, "first target restored")
	assert_eq(_read(_b()), OLD_B, "second target restored")
	assert_true(_no_leftovers(_a()) and _no_leftovers(_b()), "no tmp or backup remains")
	_reset()


func test_rollback_removes_a_new_target_and_staged_tmp() -> void:
	_reset()
	_write(_a(), OLD_A)
	GSTSafeWrite.stage_bytes(_a(), _bytes(NEW_A))
	GSTSafeWrite.stage_bytes(_b(), _bytes(NEW_B))
	var replaced: Array[Dictionary] = [GSTSafeWrite.replace(_a()), GSTSafeWrite.replace(_b())]
	GSTSafeWrite.stage_bytes(_b(), _bytes("third"))
	var staged: Array[String] = [_a(), _b()]
	var result: Dictionary = GSTSafeWrite.rollback(replaced, staged)
	assert_true(result["ok"], "rollback succeeds: %s" % result["reason"])
	assert_eq(_read(_a()), OLD_A, "existing target restored")
	assert_false(FileAccess.file_exists(_b()), "new target removed")
	assert_true(_no_leftovers(_a()) and _no_leftovers(_b()), "no tmp or backup remains")
	_reset()


func _assert_failed(result: Dictionary, step: String, path: String, label: String) -> void:
	assert_false(result["ok"], "%s: fails" % label)
	assert_true(String(result["reason"]).contains(step), "%s: reason names step '%s': %s" % [label, step, result["reason"]])
	assert_true(String(result["reason"]).contains(path), "%s: reason names %s: %s" % [label, path, result["reason"]])


func test_fault_stage_leaves_no_tmp() -> void:
	_reset()
	_write(_a(), OLD_A)
	GSTSafeWrite.fault = {"step": "stage", "n": 2}
	assert_true(GSTSafeWrite.stage_bytes(_a(), _bytes(NEW_A))["ok"], "first stage passes")
	var result: Dictionary = GSTSafeWrite.stage_bytes(_b(), _bytes(NEW_B))
	_assert_failed(result, "stage", _b() + GSTSafeWrite.TMP_SUFFIX, "stage fault")
	assert_false(FileAccess.file_exists(_b() + GSTSafeWrite.TMP_SUFFIX), "no tmp for the failed stage")
	assert_eq(_read(_a()), OLD_A, "target untouched")
	_reset()


func test_fault_verify_removes_tmp() -> void:
	_reset()
	GSTSafeWrite.fault = {"step": "verify", "n": 1}
	var result: Dictionary = GSTSafeWrite.stage_bytes(_a(), _bytes(NEW_A))
	_assert_failed(result, "verify", _a() + GSTSafeWrite.TMP_SUFFIX, "verify fault")
	assert_false(FileAccess.file_exists(_a() + GSTSafeWrite.TMP_SUFFIX), "tmp removed after failed verify")
	_reset()


func test_fault_rename_each_call_fails_and_leaves_state_recoverable() -> void:
	for n: int in range(1, 5):
		_reset()
		_write(_a(), OLD_A)
		_write(_b(), OLD_B)
		GSTSafeWrite.stage_bytes(_a(), _bytes(NEW_A))
		GSTSafeWrite.stage_bytes(_b(), _bytes(NEW_B))
		GSTSafeWrite.fault = {"step": "rename", "n": n}
		var replaced: Array[Dictionary] = []
		var failed: Dictionary = {}
		for target: String in [_a(), _b()]:
			var result: Dictionary = GSTSafeWrite.replace(target)
			if result["ok"]:
				replaced.append(result)
			else:
				failed = result
				if result["backed_up"]:
					replaced.append(result)
				break
		assert_false(failed.is_empty(), "rename %d: a replace failed" % n)
		var step: String = "backup" if n % 2 == 1 else "replace"
		var failed_target: String = _a() if n <= 2 else _b()
		_assert_failed(failed, step, failed_target, "rename %d" % n)
		var staged: Array[String] = [_a(), _b()]
		var rolled: Dictionary = GSTSafeWrite.rollback(replaced, staged)
		assert_true(rolled["ok"], "rename %d: rollback succeeds: %s" % [n, rolled["reason"]])
		assert_eq(_read(_a()), OLD_A, "rename %d: first target old bytes" % n)
		assert_eq(_read(_b()), OLD_B, "rename %d: second target old bytes" % n)
		assert_true(_no_leftovers(_a()) and _no_leftovers(_b()), "rename %d: no tmp or backup remains" % n)
	_reset()


func test_fault_restore_keeps_backups_and_names_them() -> void:
	_reset()
	_write(_a(), OLD_A)
	_write(_b(), OLD_B)
	var replaced: Array[Dictionary] = _swap_pair()
	GSTSafeWrite.fault = {"step": "restore", "n": 1}
	var staged: Array[String] = [_a(), _b()]
	var result: Dictionary = GSTSafeWrite.rollback(replaced, staged)
	assert_false(result["ok"], "rollback reports the failed restore")
	var bak_b: String = _b() + GSTSafeWrite.BAK_SUFFIX
	assert_true(String(result["reason"]).contains("restore"), "reason names the step")
	assert_true(String(result["reason"]).contains(bak_b), "reason names the kept backup")
	assert_eq(result["backups"], [bak_b], "backups lists the file that was not restored")
	assert_eq(_read(bak_b), OLD_B, "backup still holds the old bytes")
	assert_eq(_read(_a()), OLD_A, "the other target is still restored")
	_reset()


func test_replace_that_cannot_undo_its_backup_is_rolled_back() -> void:
	_reset()
	_write(_a(), OLD_A)
	GSTSafeWrite.stage_bytes(_a(), _bytes(NEW_A))
	GSTSafeWrite.fault = {"step": "rename", "n": 2, "then": {"step": "restore", "n": 1}}
	var result: Dictionary = GSTSafeWrite.replace(_a())
	var bak: String = _a() + GSTSafeWrite.BAK_SUFFIX
	assert_false(result["ok"], "replace fails")
	assert_true(result["backed_up"], "the backup could not be undone")
	assert_true(String(result["reason"]).contains("replace"), "reason names replace: %s" % result["reason"])
	assert_true(String(result["reason"]).contains("restore"), "reason names restore: %s" % result["reason"])
	assert_true(String(result["reason"]).contains(bak), "reason names the backup path")
	var replaced: Array[Dictionary] = [result]
	var staged: Array[String] = [_a()]
	var rolled: Dictionary = GSTSafeWrite.rollback(replaced, staged)
	assert_true(rolled["ok"], "rollback succeeds: %s" % rolled["reason"])
	assert_eq(_read(_a()), OLD_A, "old bytes restored")
	assert_true(_no_leftovers(_a()), "no tmp or backup remains")
	_reset()


func test_fault_remove_keeps_the_nth_backup_and_names_it() -> void:
	_reset()
	_write(_a(), OLD_A)
	_write(_b(), OLD_B)
	var replaced: Array[Dictionary] = _swap_pair()
	GSTSafeWrite.fault = {"step": "remove", "n": 2}
	var result: Dictionary = GSTSafeWrite.finish(replaced)
	var bak_a: String = _a() + GSTSafeWrite.BAK_SUFFIX
	var bak_b: String = _b() + GSTSafeWrite.BAK_SUFFIX
	assert_false(result["ok"], "finish reports the failed removal")
	assert_true(String(result["reason"]).contains("was not removed"), "reason names the step: %s" % result["reason"])
	assert_eq(result["backups"], [bak_b], "backups lists the second backup")
	assert_false(FileAccess.file_exists(bak_a), "the first backup was removed")
	assert_eq(_read(bak_b), OLD_B, "the second backup is kept")
	assert_eq(_read(_a()), NEW_A, "the new files stay in place")
	_reset()


func test_clear_fault_resets_counters() -> void:
	_reset()
	GSTSafeWrite.fault = {"step": "stage", "n": 1}
	assert_false(GSTSafeWrite.stage_bytes(_a(), _bytes(NEW_A))["ok"], "first run faults")
	GSTSafeWrite.clear_fault()
	var result: Dictionary = GSTSafeWrite.stage_bytes(_a(), _bytes(NEW_A))
	assert_true(result["ok"], "second run succeeds: %s" % result["reason"])
	GSTSafeWrite.fault = {"step": "stage", "n": 1}
	GSTSafeWrite.clear_fault()
	assert_true(GSTSafeWrite.stage_bytes(_b(), _bytes(NEW_B))["ok"], "cleared fault does not fire")
	_reset()


func test_three_target_rollback_keeps_failed_helper_restore() -> void:
	_reset()
	var helper: String = DIR + "/a_animation.gd"
	var targets: Array[String] = [_a(), _b(), helper]
	var replaced: Array[Dictionary] = []
	for target: String in targets:
		_write(target, OLD_A)
		GSTSafeWrite.stage_bytes(target, _bytes(NEW_A))
		replaced.append(GSTSafeWrite.replace(target))
	GSTSafeWrite.fault = {"step": "restore", "n": 1}
	var result: Dictionary = GSTSafeWrite.rollback(replaced, targets)
	var backup: String = helper + GSTSafeWrite.BAK_SUFFIX
	_assert_failed(result, "restore", backup, "helper rollback")
	assert_eq(_read(backup), OLD_A, "old helper recoverable")
	assert_eq(_read(_a()), OLD_A, "shader restored")
	assert_eq(_read(_b()), OLD_A, "material restored")
	_reset()
