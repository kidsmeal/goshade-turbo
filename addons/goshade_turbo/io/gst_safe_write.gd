@tool
class_name GSTSafeWrite
extends RefCounted

## Staged write of one or more files that must change together. Each target
## is written in full to `<target>.gst_tmp`, read back and compared, then
## swapped in by rename with the old file kept as `<target>.gst_bak` until
## `finish`. `rollback` puts the old files back. Every result is
## `{ok, reason}` plus the keys noted per function; a reason names the step
## (`stage`, `verify`, `backup`, `replace`, `restore`, `remove backup`) and
## the path.

const TMP_SUFFIX: String = ".gst_tmp"
const BAK_SUFFIX: String = ".gst_bak"

## Test fault seam. Keys `step` (`stage`, `verify`, `rename`, `restore`,
## `remove`) and `n` (1-based call count). `stage` and `verify` count
## `stage_bytes` calls; `rename` counts backup and replace renames; `restore`
## counts restore renames; `remove` counts the `.gst_bak` removals `finish`
## attempts. The nth call of that step fails before any engine call. An
## optional `then` key holds a second `{step, n}` fault that applies at the
## same time, to reach a failure inside a failure.
## Wired-by: none (test fault seam)
static var fault: Dictionary = {}

static var _stage_calls: int = 0
static var _rename_calls: int = 0
static var _restore_calls: int = 0
static var _remove_calls: int = 0


## Clears `fault` and resets every call counter.
## Wired-by: none (test fault seam)
static func clear_fault() -> void:
	fault = {}
	_stage_calls = 0
	_rename_calls = 0
	_restore_calls = 0
	_remove_calls = 0


## Refuses before anything is written. `{ok, reason}`. Refuses when any
## `<target>.gst_bak` exists (it can be the only copy of a previous file) and
## names every one, or when an existing target is read-only (a rename over a
## read-only file and the removal of a read-only backup both fail). Only after
## both checks pass is each stale `<target>.gst_tmp` removed.
static func preflight(targets: Array[String]) -> Dictionary:
	var baks: Array[String] = []
	var read_only: Array[String] = []
	for target: String in targets:
		if FileAccess.file_exists(target + BAK_SUFFIX):
			baks.append(target + BAK_SUFFIX)
		if FileAccess.file_exists(target) and FileAccess.get_read_only_attribute(target):
			read_only.append(target)
	if not baks.is_empty():
		return _fail("preflight: backup left by an earlier write, restore or delete it: %s" % ", ".join(baks))
	if not read_only.is_empty():
		return _fail("%s is read-only" % ", ".join(read_only))
	for target: String in targets:
		var tmp: String = target + TMP_SUFFIX
		if FileAccess.file_exists(tmp):
			var err: Error = DirAccess.remove_absolute(tmp)
			if err != OK:
				return _fail("preflight: cannot remove stale %s: %s" % [tmp, error_string(err)])
	return _ok()


## Writes `bytes` to `<target>.gst_tmp`, reads them back and compares. The
## target is not touched. On any failure the tmp file is removed.
static func stage_bytes(target: String, bytes: PackedByteArray) -> Dictionary:
	var tmp: String = target + TMP_SUFFIX
	_stage_calls += 1
	if _fault_hits("stage", _stage_calls):
		return _fail("stage: injected fault writing %s" % tmp)
	var file: FileAccess = FileAccess.open(tmp, FileAccess.WRITE)
	if file == null:
		return _fail("stage: cannot write %s: %s" % [tmp, error_string(FileAccess.get_open_error())])
	var stored: bool = file.store_buffer(bytes)
	file.close()
	if not stored:
		_remove_quietly(tmp)
		return _fail("stage: short write to %s" % tmp)
	if _fault_hits("verify", _stage_calls):
		_remove_quietly(tmp)
		return _fail("verify: injected fault reading back %s" % tmp)
	if FileAccess.get_file_as_bytes(tmp) != bytes:
		_remove_quietly(tmp)
		return _fail("verify: %s differs from the bytes written" % tmp)
	return _ok()


## Swaps `<target>.gst_tmp` in. An existing target is renamed to
## `<target>.gst_bak` first. `{ok, reason, target, backed_up}`. `backed_up`
## is true while a `.gst_bak` exists for this call, also when `ok` is false:
## a failed swap renames the backup back, and only when that fails too does
## the result report `backed_up = true` with `ok = false`. The caller passes
## every result with `backed_up` true to `rollback`.
static func replace(target: String) -> Dictionary:
	var tmp: String = target + TMP_SUFFIX
	var bak: String = target + BAK_SUFFIX
	var backed_up: bool = false
	if FileAccess.file_exists(target):
		var backup_err: Error = _rename(target, bak)
		if backup_err != OK:
			return _replace_result(false, "backup: cannot rename %s to %s: %s" % [target, bak, error_string(backup_err)], target, false)
		backed_up = true
	var replace_err: Error = _rename(tmp, target)
	if replace_err == OK:
		return _replace_result(true, "", target, backed_up)
	var reason: String = "replace: cannot rename %s to %s: %s" % [tmp, target, error_string(replace_err)]
	if backed_up:
		var restore_err: Error = _restore(bak, target)
		if restore_err == OK:
			backed_up = false
		else:
			reason += "; restore: cannot rename %s back to %s: %s" % [bak, target, error_string(restore_err)]
	return _replace_result(false, reason, target, backed_up)


## Undoes `replaced` (results of `replace` with `backed_up` or `ok`) in
## reverse order and removes the `.gst_tmp` of every path in `staged`
## (target paths passed to `stage_bytes`). A backed-up target gets its
## `.gst_bak` renamed over it; a target that was new is removed. A failed
## restore keeps that `.gst_bak` and names it. `{ok, reason, backups}`:
## `backups` lists the `.gst_bak` paths still on disk.
static func rollback(replaced: Array[Dictionary], staged: Array[String]) -> Dictionary:
	var reasons: Array[String] = []
	var backups: Array[String] = []
	for i: int in range(replaced.size() - 1, -1, -1):
		var entry: Dictionary = replaced[i]
		var target: String = entry["target"]
		var bak: String = target + BAK_SUFFIX
		if entry["backed_up"]:
			var restore_err: Error = _restore(bak, target)
			if restore_err != OK:
				backups.append(bak)
				reasons.append("restore: cannot rename %s over %s, previous file kept at %s: %s" % [bak, target, bak, error_string(restore_err)])
		elif entry["ok"] and FileAccess.file_exists(target):
			var remove_err: Error = DirAccess.remove_absolute(target)
			if remove_err != OK:
				reasons.append("restore: cannot remove new file %s: %s" % [target, error_string(remove_err)])
	for target: String in staged:
		var tmp: String = target + TMP_SUFFIX
		if FileAccess.file_exists(tmp):
			var tmp_err: Error = DirAccess.remove_absolute(tmp)
			if tmp_err != OK:
				reasons.append("restore: cannot remove %s: %s" % [tmp, error_string(tmp_err)])
	if reasons.is_empty():
		return {"ok": true, "reason": "", "backups": backups}
	return {"ok": false, "reason": "; ".join(reasons), "backups": backups}


## Removes the `.gst_bak` of every entry in `replaced` after a successful
## swap. `{ok, reason, backups}`: `backups` lists the `.gst_bak` paths that
## could not be removed; the new files stay in place.
static func finish(replaced: Array[Dictionary]) -> Dictionary:
	var reasons: Array[String] = []
	var backups: Array[String] = []
	for entry: Dictionary in replaced:
		if not entry["backed_up"]:
			continue
		var bak: String = String(entry["target"]) + BAK_SUFFIX
		if not FileAccess.file_exists(bak):
			continue
		_remove_calls += 1
		var err: Error = ERR_FILE_CANT_WRITE if _fault_hits("remove", _remove_calls) else DirAccess.remove_absolute(bak)
		if err != OK:
			backups.append(bak)
			reasons.append("remove backup: %s was not removed: %s" % [bak, error_string(err)])
	if reasons.is_empty():
		return {"ok": true, "reason": "", "backups": backups}
	return {"ok": false, "reason": "; ".join(reasons), "backups": backups}


static func _ok() -> Dictionary:
	return {"ok": true, "reason": ""}


static func _fail(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason}


static func _replace_result(ok: bool, reason: String, target: String, backed_up: bool) -> Dictionary:
	return {"ok": ok, "reason": reason, "target": target, "backed_up": backed_up}


static func _fault_hits(step: String, count: int) -> bool:
	if fault.get("step", "") == step and int(fault.get("n", 0)) == count:
		return true
	var then: Dictionary = fault.get("then", {})
	return then.get("step", "") == step and int(then.get("n", 0)) == count


static func _rename(from: String, to: String) -> Error:
	_rename_calls += 1
	if _fault_hits("rename", _rename_calls):
		return ERR_FILE_CANT_WRITE
	return DirAccess.rename_absolute(from, to)


static func _restore(bak: String, target: String) -> Error:
	_restore_calls += 1
	if _fault_hits("restore", _restore_calls):
		return ERR_FILE_CANT_WRITE
	return DirAccess.rename_absolute(bak, target)


static func _remove_quietly(path: String) -> void:
	DirAccess.remove_absolute(path)
