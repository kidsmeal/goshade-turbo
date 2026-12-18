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
## `material_path`, `material_ok` and `material_reason` on success: after the
## shader write, GSTExportMaterial writes `<name>_material.tres` beside it, and
## a material failure leaves `ok` true. The replaced shader's uniform defaults
## are read first and passed along (decision 41). A codegen failure refuses with nothing written. When `path`
## exists and `confirm_overwrite` is false, a body that differs from a fresh
## codegen of its own header, or an export from an older codegen revision
## (`older`), refuses with `needs_confirmation = true`.
static func write(stack: GSTStack, library: GSTLibrary, path: String, confirm_overwrite: bool) -> Dictionary:
	var result: GSTCodegenResult = build(stack, library)
	if not result.ok():
		return {"ok": false, "reason": result.error, "needs_confirmation": false, "older": false}

	if FileAccess.file_exists(path) and not confirm_overwrite:
		var check_result: Dictionary = GSTOverwriteCheck.check(path, library)
		if check_result["differs"] or check_result["older"]:
			return {"ok": false, "reason": check_result["reason"], "needs_confirmation": true, "older": check_result["older"]}

	var old_defaults: Dictionary = {}
	if FileAccess.file_exists(path):
		old_defaults = GSTExportMaterial.shader_defaults(FileAccess.get_file_as_string(path))
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return {
			"ok": false,
			"reason": "cannot open %s for writing: %s" % [path, error_string(FileAccess.get_open_error())],
			"needs_confirmation": false,
			"older": false,
		}
	file.store_string(result.code)
	file.close()
	var material_result: Dictionary = GSTExportMaterial.write(stack, library, path, old_defaults)
	return {
		"ok": true, "reason": "", "needs_confirmation": false, "older": false, "code": result.code,
		"material_path": material_result["path"], "material_ok": material_result["ok"], "material_reason": material_result["reason"],
	}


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
