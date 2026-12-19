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


## `{ok, reason, needs_confirmation, older}` plus `code` (the written text),
## `material_path` and `leftover_backups` on success. The shader and
## `<name>_material.tres` change together or not at all (V0_3_1 decisions 50
## and 51): each is staged and verified through GSTSafeWrite, the shader is
## replaced, the material is built from that shader on disk and replaced, and
## any failure after the first replace restores both. Any refusal or failure is
## `ok = false` with `reason`, both files keep their previous bytes, and no
## `.gst_tmp` is left. A failed restore keeps a `.gst_bak` and names it in
## `reason`; GSTSafeWrite.preflight then refuses every later export of that
## path until the backup is moved or deleted. When both files are replaced and
## a `.gst_bak` cannot be removed, `ok` stays true, `leftover_backups` lists
## the backups and `reason` carries the removal error. The replaced shader's
## uniform defaults are read first and passed along (decision 41). A codegen
## failure refuses with nothing written. When `path` exists and
## `confirm_overwrite` is false, a body that differs from a fresh codegen of
## its own header, or an export from an older codegen revision (`older`),
## refuses with `needs_confirmation = true`.
static func write(stack: GSTStack, library: GSTLibrary, path: String, confirm_overwrite: bool) -> Dictionary:
	var result: GSTCodegenResult = build(stack, library)
	if not result.ok():
		return _refused(result.error)

	if FileAccess.file_exists(path) and not confirm_overwrite:
		var check_result: Dictionary = GSTOverwriteCheck.check(path, library)
		if check_result["differs"] or check_result["older"]:
			return {"ok": false, "reason": check_result["reason"], "needs_confirmation": true, "older": check_result["older"]}

	var old_defaults: Dictionary = {}
	if FileAccess.file_exists(path):
		old_defaults = GSTExportMaterial.shader_defaults(FileAccess.get_file_as_string(path))

	var material_path: String = GSTExportMaterial.material_path(path)
	var targets: Array[String] = [path, material_path]
	var preflight: Dictionary = GSTSafeWrite.preflight(targets)
	if not preflight["ok"]:
		return _refused(preflight["reason"])

	var staged: Array[String] = []
	var replaced: Array[Dictionary] = []
	var shader_stage: Dictionary = GSTSafeWrite.stage_bytes(path, result.code.to_utf8_buffer())
	staged.append(path)
	if not shader_stage["ok"]:
		return _roll_back(shader_stage["reason"], replaced, staged)
	var shader_swap: Dictionary = GSTSafeWrite.replace(path)
	if shader_swap["ok"] or shader_swap["backed_up"]:
		replaced.append(shader_swap)
	if not shader_swap["ok"]:
		return _roll_back(shader_swap["reason"], replaced, staged)

	var built: Dictionary = GSTExportMaterial.build(stack, library, path, old_defaults)
	if not built["ok"]:
		return _roll_back(built["reason"], replaced, staged)
	var material_stage: Dictionary = GSTSafeWrite.stage_bytes(material_path, built["bytes"])
	staged.append(material_path)
	if not material_stage["ok"]:
		return _roll_back(material_stage["reason"], replaced, staged)
	var material_swap: Dictionary = GSTSafeWrite.replace(material_path)
	if material_swap["ok"] or material_swap["backed_up"]:
		replaced.append(material_swap)
	if not material_swap["ok"]:
		return _roll_back(material_swap["reason"], replaced, staged)

	var finished: Dictionary = GSTSafeWrite.finish(replaced)
	GSTExportMaterial.reload_cached(material_path)
	var leftover_backups: Array[String] = []
	leftover_backups.assign(finished["backups"])
	return {
		"ok": true, "reason": finished["reason"], "needs_confirmation": false, "older": false, "code": result.code,
		"material_path": material_path, "leftover_backups": leftover_backups,
	}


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
