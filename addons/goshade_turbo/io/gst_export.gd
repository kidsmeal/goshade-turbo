@tool
class_name GSTExport
extends RefCounted

## Writes a self-contained .gdshader (license notice + one-line JSON header +
## codegen body) and reopens one back into a GSTStack without its .tres.
## GSTOverwriteCheck supplies the overwrite verdict; write() is the only
## place that decides whether a write happens.


## The full generated text for `stack`, header included.
static func build(stack: GSTStack, library: GSTLibrary) -> GSTCodegenResult:
	return GSTCodegen.generate_result(stack, library)


## Wired-by: phase 8. WRITE checks helper edits independently of shader consent.
## OVERWRITE confirms helper replacement. DECLINE continues with the pair.
enum Helper { OFF, WRITE, OVERWRITE, DECLINE }


## Returns {ok, reason, needs_confirmation, older}. A helper prompt adds
## needs_helper_confirmation. Success adds code, material_path, leftover_backups,
## plus helper_path when written or helper_declined when explicitly declined.
## A codegen failure refuses the export and writes nothing. If `path` exists
## and `confirm_overwrite` is false, an edited body or an older codegen revision
## refuses with `needs_confirmation = true`. An older revision sets `older = true`.
## The material build receives the uniform defaults read from the shader being
## replaced (decision 41). All selected targets roll back together on failure.
## A failed restore names each retained backup. GSTSafeWrite.preflight refuses
## later exports of that path until the retained `.gst_bak` is moved or deleted.
## If a backup cannot be removed after every file was replaced, `ok` stays true,
## `leftover_backups` lists the backups and `reason` carries the removal error.
static func write(stack: GSTStack, library: GSTLibrary, path: String, confirm_overwrite: bool,
		helper: Helper = Helper.OFF) -> Dictionary:
	var result: GSTCodegenResult = build(stack, library)
	if not result.ok():
		return _refused("generate %s: %s" % [path, result.error])

	if FileAccess.file_exists(path) and not confirm_overwrite:
		var check_result: Dictionary = GSTOverwriteCheck.check(path, library)
		if check_result["differs"] or check_result["older"]:
			return {"ok": false, "reason": check_result["reason"], "needs_confirmation": true, "older": check_result["older"]}

	var helper_path: String = path.get_basename() + "_animation.gd"
	var animation: Dictionary = GSTAnimationExport.prepare(stack, helper_path, helper in [Helper.WRITE, Helper.OVERWRITE], helper == Helper.OVERWRITE)
	if not animation.error.is_empty():
		return _refused(animation.error)
	if animation.needs_helper_confirmation:
		var prompt: Dictionary = _refused(animation.reason)
		prompt.needs_helper_confirmation = true
		return prompt

	var old_defaults: Dictionary = {}
	if FileAccess.file_exists(path):
		old_defaults = GSTExportMaterial.shader_defaults(FileAccess.get_file_as_string(path))

	var material_path: String = GSTExportMaterial.material_path(path)
	var targets: Array[String] = [path, material_path]
	if not animation.code.is_empty():
		targets.append(helper_path)
	var preflight: Dictionary = GSTSafeWrite.preflight(targets)
	if not preflight["ok"]:
		return _refused(preflight["reason"])

	var staged: Array[String] = []
	var replaced: Array[Dictionary] = []
	for target: String in targets:
		var bytes: PackedByteArray
		if target == material_path:
			var built: Dictionary = GSTExportMaterial.build(stack, library, path, old_defaults)
			if not built["ok"]:
				return _roll_back("build %s: %s" % [material_path, built.reason], replaced, staged)
			bytes = built.bytes
		else:
			bytes = result.code.to_utf8_buffer() if target == path else animation.code.to_utf8_buffer()
		var stage: Dictionary = GSTSafeWrite.stage_bytes(target, bytes)
		staged.append(target)
		if not stage.ok:
			return _roll_back(stage.reason, replaced, staged)
		var swap: Dictionary = GSTSafeWrite.replace(target)
		if swap.ok or swap.backed_up:
			replaced.append(swap)
		if not swap.ok:
			return _roll_back(swap.reason, replaced, staged)

	var finished: Dictionary = GSTSafeWrite.finish(replaced)
	GSTExportMaterial.reload_cached(material_path)
	var success: Dictionary = {
		"ok": true, "reason": finished.reason, "needs_confirmation": false, "older": false, "code": result.code,
		"material_path": material_path, "leftover_backups": finished.backups,
	}
	if not animation.code.is_empty():
		success.helper_path = helper_path
	elif helper == Helper.DECLINE:
		success.helper_declined = true
		success.reason = ("%s %s was not written." % [success.reason, helper_path]).strip_edges()
	if not animation.reason.is_empty():
		success.reason = ("%s %s" % [success.reason, animation.reason]).strip_edges()
	return success


static func _refused(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason, "needs_confirmation": false, "older": false}


## Undoes the replaces and removes the staged tmp files, then returns the
## failure. A failed restore appends its reason, which names each kept `.gst_bak`.
static func _roll_back(reason: String, replaced: Array[Dictionary], staged: Array[String]) -> Dictionary:
	var rolled: Dictionary = GSTSafeWrite.rollback(replaced, staged)
	if not rolled["ok"]:
		reason = "%s; %s" % [reason, rolled["reason"]]
	return _refused(reason)


## Reopens a stack from an exported .gdshader's embedded header.
## `{ok, stack, reason, body_differs, older}`, plus `missing_textures` on success. A
## missing file, a missing "// stack:" header, or an unparsable/unknown-schema
## header refuses with `ok = false`; no empty stack is offered. A header entry
## that does not resolve against `library` refuses too, naming the entry, as
## GSTStackIO.load does: without its manifest the stack cannot re-codegen, and
## GSTOverwriteCheck would report that failure as `differs`, which the panel
## shows as a hand-edit warning (an unscanned library flagged the unedited
## v0.1.4 logo export this way). On success `older` is GSTOverwriteCheck's
## verdict that the export came from an older codegen revision, and
## `body_differs` is its body verdict: true means the body was edited after
## export. An older export reports `body_differs = false`: its body differs
## from the current codegen by design, so hand edits are not detected.
## `missing_textures` is GSTHeader.parse's list of texture paths that did not
## load (decision 27).
static func reopen(path: String, library: GSTLibrary) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"ok": false, "stack": null, "reason": "%s does not exist" % path, "body_differs": false, "older": false}

	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {
			"ok": false, "stack": null,
			"reason": "cannot open %s: %s" % [path, error_string(FileAccess.get_open_error())],
			"body_differs": false, "older": false,
		}
	var text: String = file.get_as_text()
	file.close()

	var found: Dictionary = GSTOverwriteCheck.find_header_line(text)
	if not found["found"]:
		return {"ok": false, "stack": null, "reason": "%s has no '// stack:' header" % path, "body_differs": false, "older": false}

	var parsed: Dictionary = GSTHeader.parse(found["line"], library)
	if not parsed["ok"]:
		return {
			"ok": false, "stack": null,
			"reason": "%s header refused: %s" % [path, parsed["reason"]],
			"body_differs": false, "older": false,
		}

	var stack: GSTStack = parsed["stack"]
	for layer: GSTLayer in stack.layers:
		if layer.manifest == null:
			return {
				"ok": false, "stack": null,
				"reason": "%s references unresolved entry %s (layer %s)" % [path, layer.entry, String(layer.id)],
				"body_differs": false, "older": false,
			}

	var check_result: Dictionary = GSTOverwriteCheck.check(path, library)
	var older: bool = check_result["older"]
	return {"ok": true, "stack": stack, "reason": "", "body_differs": check_result["differs"] and not older, "older": older, "missing_textures": parsed["missing_textures"]}
