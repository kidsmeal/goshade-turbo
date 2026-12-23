@tool
class_name GSTStackIO
extends RefCounted

## Saves and loads a GSTStack .tres, the source of truth per stack. Layers
## and coord blocks are embedded sub-resources: GSTLayer.new() and
## GSTCoordBlock.new() carry no resource_path, and ResourceSaver embeds any
## sub-resource without one.
##
## GSTManifestEntry is never saved here: manifests are load-only and resolved
## from `library` on every load().
##
## The .tres carries no schema field (decision 23). A v0.1 file has no
## label, enabled or param_links lines and loads them at their GSTLayer
## defaults; ResourceSaver omits those properties while they are at default.


## Staging `.tres` the save with missing texture paths writes first; removed
## before the save returns.
const STAGING_PATH: String = "user://gst_stack_io_staging.tres"


## Saves `stack` to `path`. `{ok, reason}`. Invalid fit is refused.
## A stack with no `missing_params`
## entry is one `ResourceSaver.save`. Otherwise (V0_3_1 decisions 49 and 51)
## every layer's entry is written into the `.tres` as an
## `[ext_resource type="Texture2D"]` line without a `uid=` (the file is
## missing) and an `ExtResource` reference as that param's key in the layer's
## `params`, and the whole file goes through GSTSafeWrite: `ResourceSaver.save`
## to STAGING_PATH, the injected text with the `uid=` of an existing `path`
## carried over, then stage, verify, backup and replace. A leftover `.gst_bak`
## beside `path` refuses before anything is written. Any failure writes
## nothing: an existing `path` keeps its bytes, a new one is not created, and
## `reason` names the step and the paths not written. A `.gst_bak` that cannot
## be removed after the swap keeps `ok = true` and is named in `reason`.
static func save(stack: GSTStack, path: String) -> Dictionary:
	var reason: String = GSTStackOps.fit_error(stack)
	if not reason.is_empty():
		return {"ok": false, "reason": reason}
	reason = GSTAnimation.stack_error(stack)
	if not reason.is_empty():
		return {"ok": false, "reason": reason}
	var entries: Array[String] = _missing_paths(stack)
	if entries.is_empty():
		var err: Error = ResourceSaver.save(stack, path)
		if err != OK:
			return {"ok": false, "reason": "failed to save stack to %s: %s" % [path, error_string(err)]}
		return {"ok": true, "reason": ""}

	var prefix: String = "stack not saved to %s, missing texture paths %s not written: " % [path, ", ".join(PackedStringArray(entries))]
	var preflight: Dictionary = GSTSafeWrite.preflight([path])
	if not preflight["ok"]:
		return {"ok": false, "reason": prefix + String(preflight["reason"])}
	var saved: Dictionary = _save_staged(stack, path)
	if not saved["ok"]:
		return {"ok": false, "reason": prefix + String(saved["reason"])}
	return saved


## The staged half of save: `{ok, reason}`, the caller has run preflight.
static func _save_staged(stack: GSTStack, path: String) -> Dictionary:
	var err: Error = ResourceSaver.save(stack, STAGING_PATH)
	if err != OK:
		_remove_staging()
		return {"ok": false, "reason": "stage: cannot save %s: %s" % [STAGING_PATH, error_string(err)]}
	var injected: Dictionary = _inject_missing_params(FileAccess.get_file_as_string(STAGING_PATH), stack)
	if not injected["ok"]:
		_remove_staging()
		return {"ok": false, "reason": "stage: %s" % injected["reason"]}
	var staging: FileAccess = FileAccess.open(STAGING_PATH, FileAccess.WRITE)
	if staging == null:
		var open_error: Error = FileAccess.get_open_error()
		_remove_staging()
		return {"ok": false, "reason": "stage: cannot rewrite %s: %s" % [STAGING_PATH, error_string(open_error)]}
	staging.store_string(injected["text"])
	staging.close()
	var existing_uid: String = ""
	if FileAccess.file_exists(path):
		existing_uid = GSTExportMaterial.header_uid(FileAccess.get_file_as_string(path))
	if not existing_uid.is_empty():
		var uid_error: String = GSTExportMaterial.set_header_uid(STAGING_PATH, existing_uid)
		if not uid_error.is_empty():
			_remove_staging()
			return {"ok": false, "reason": "stage: %s" % uid_error}
	var text: String = FileAccess.get_file_as_string(STAGING_PATH)
	_remove_staging()

	var no_swaps: Array[Dictionary] = []
	var staged: Array[String] = [path]
	var stage: Dictionary = GSTSafeWrite.stage_bytes(path, text.to_utf8_buffer())
	if not stage["ok"]:
		return {"ok": false, "reason": _rolled_back(String(stage["reason"]), no_swaps, staged)}
	var swap: Dictionary = GSTSafeWrite.replace(path)
	var swaps: Array[Dictionary] = []
	if swap["ok"] or swap["backed_up"]:
		swaps.append(swap)
	if not swap["ok"]:
		return {"ok": false, "reason": _rolled_back(String(swap["reason"]), swaps, staged)}
	var finished: Dictionary = GSTSafeWrite.finish(swaps)
	return {"ok": true, "reason": finished["reason"]}


static func _remove_staging() -> void:
	if FileAccess.file_exists(STAGING_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(STAGING_PATH))


static func _rolled_back(reason: String, swaps: Array[Dictionary], staged: Array[String]) -> String:
	var rolled: Dictionary = GSTSafeWrite.rollback(swaps, staged)
	if rolled["ok"]:
		return reason
	return "%s; %s" % [reason, rolled["reason"]]


## Every path `_unwritten_entries` finds across the stack's layers.
static func _missing_paths(stack: GSTStack) -> Array[String]:
	var paths: Array[String] = []
	for layer: GSTLayer in stack.layers:
		for missing_path: Variant in _unwritten_entries(layer).values():
			paths.append(String(missing_path))
	return paths


## `layer.missing_params` entries whose key is not already a `params` key.
static func _unwritten_entries(layer: GSTLayer) -> Dictionary:
	var entries: Dictionary = {}
	for param_name: Variant in layer.missing_params.keys():
		if not layer.params.has(param_name):
			entries[String(param_name)] = String(layer.missing_params[param_name])
	return entries


## `{ok, text, reason}`: `text` with the ext_resource lines, the `params`
## entries and the `load_steps` count of every layer's unwritten
## `missing_params` added. Engines differ in what they write for a layer's
## `params`: `4.4` writes `params = {}` for an empty one, `4.6.2` and `4.7`
## omit the line, and a non-empty one is a multi-line dictionary on all three.
static func _inject_missing_params(text: String, stack: GSTStack) -> Dictionary:
	var lines: Array[String] = []
	lines.assign(text.split("\n"))
	var new_ids: Array[String] = []
	var ext_lines: Array[String] = []
	for layer: GSTLayer in stack.layers:
		var entries: Dictionary = _unwritten_entries(layer)
		if entries.is_empty():
			continue
		var entry_lines: Array[String] = []
		for param_name: String in entries.keys():
			var ext_id: String = _unused_ext_id(text, new_ids)
			new_ids.append(ext_id)
			ext_lines.append("[ext_resource type=\"Texture2D\" path=\"%s\" id=\"%s\"]" % [String(entries[param_name]).c_escape(), ext_id])
			entry_lines.append("\"%s\": ExtResource(\"%s\")" % [param_name.c_escape(), ext_id])
		var failure: String = _add_params_entries(lines, String(layer.id), entry_lines)
		if not failure.is_empty():
			return {"ok": false, "text": "", "reason": failure}

	var insert_at: int = 1
	for i: int in lines.size():
		if lines[i].begins_with("[ext_resource"):
			insert_at = i + 1
	var steps: RegEx = RegEx.create_from_string("load_steps=(\\d+)")
	var found: RegExMatch = steps.search(lines[0])
	if found != null:
		lines[0] = lines[0].replace(found.get_string(0), "load_steps=%d" % (int(found.get_string(1)) + ext_lines.size()))
	if insert_at == 1:
		ext_lines.append("")
	for i: int in ext_lines.size():
		lines.insert(insert_at + i, ext_lines[i])
	return {"ok": true, "text": "\n".join(PackedStringArray(lines)), "reason": ""}


## An ext_resource id that appears nowhere in `text` and is not in `taken`.
static func _unused_ext_id(text: String, taken: Array[String]) -> String:
	var n: int = taken.size() + 1
	while text.contains("id=\"gst_missing_%d\"" % n) or taken.has("gst_missing_%d" % n):
		n += 1
	return "gst_missing_%d" % n


## Adds `entry_lines` to the `params` dictionary of the sub_resource block
## holding `id = &"<layer_id>"`, editing `lines` in place. Returns an error
## reason, or "" on success.
static func _add_params_entries(lines: Array[String], layer_id: String, entry_lines: Array[String]) -> String:
	var id_line: String = "id = &\"%s\"" % layer_id
	var in_sub_resource: bool = false
	for i: int in lines.size():
		if lines[i].begins_with("["):
			in_sub_resource = lines[i].begins_with("[sub_resource")
		elif in_sub_resource and lines[i] == id_line:
			var end: int = i + 1
			while end < lines.size() and not lines[end].begins_with("["):
				end += 1
			return _edit_params(lines, i, end, entry_lines)
	return "layer %s has no sub_resource block in the saved text" % layer_id


## Edits the block lines[id_index .. end) of one layer.
static func _edit_params(lines: Array[String], id_index: int, end: int, entry_lines: Array[String]) -> String:
	var joined: String = ",\n".join(PackedStringArray(entry_lines))
	for i: int in range(id_index, end):
		if lines[i] == "params = {}":
			lines[i] = "params = {\n%s\n}" % joined
			return ""
		if lines[i] == "params = {":
			lines[i] = "params = {\n%s," % joined
			return ""
		if lines[i].begins_with("params = "):
			return "layer params line is not a dictionary opening: %s" % lines[i]
	lines.insert(id_index + 1, "params = {\n%s\n}" % joined)
	return ""


## Prefix of the string substituted for a missing ExtResource before load;
## the rest of the string is the missing path. See _substitute_missing.
const MISSING_EXT_PREFIX: String = "gst_missing_ext_resource:"
## Temp copy loaded when _substitute_missing rewrote the file text.
const SUBSTITUTED_PATH: String = "user://gst_stack_io_missing_ext.tres"


## Loads a GSTStack from `path`. `{ok, stack, reason, missing_textures}`.
##
## CACHE_MODE_IGNORE: a reload must return a fresh instance, never one a
## previous load() or the open editor stack already holds.
##
## Every layer's `entry` must resolve against `library` or the load is
## refused naming the entry and layer; downstream codegen and inspector calls
## cannot report the cause. On success every layer's `manifest` is set.
##
## Invalid fit is refused with a reason; no partial stack is returned.
##
## Every layer's `exposed` names must pass GSTStackOps.validate_exposed_stack
## or the load is refused with a reason naming the layer, the param and the
## rule (V0_3 decision 43, plan B7); no partial stack is returned.
##
## A texture ExtResource whose file is missing leaves its param unset and its
## path in `missing_textures`; the load still succeeds (decision 27).
## Verified on Godot 4.6.2 headless: ResourceLoader.load on a .tres with a
## missing `[ext_resource type="Texture2D"]` still returns the resource, with
## the referencing value set to null, but prints two `ERROR:` lines
## ("Resource file not found" and "[ext_resource] referenced non-existent
## resource"). The null also loses the path. So the file text is checked
## first: each missing non-Script ext_resource is replaced by a
## MISSING_EXT_PREFIX string carrying its path, the rewritten text is loaded
## from SUBSTITUTED_PATH, and those params are erased and reported.
static func load(path: String, library: GSTLibrary) -> Dictionary:
	var missing_textures: Array[String] = []
	if library == null:
		return {"ok": false, "stack": null, "reason": "GSTStackIO.load requires a library to resolve layer manifests (caller bug)", "missing_textures": missing_textures}

	var load_path: String = path
	if FileAccess.file_exists(path):
		var text: String = FileAccess.get_file_as_string(path)
		var substituted: String = _substitute_missing(text)
		if substituted != text:
			var temp: FileAccess = FileAccess.open(SUBSTITUTED_PATH, FileAccess.WRITE)
			if temp == null:
				return {"ok": false, "stack": null, "reason": "failed to write %s: %s" % [SUBSTITUTED_PATH, error_string(FileAccess.get_open_error())], "missing_textures": missing_textures}
			temp.store_string(substituted)
			temp.close()
			load_path = SUBSTITUTED_PATH

	var res: Resource = ResourceLoader.load(load_path, "", ResourceLoader.CACHE_MODE_IGNORE)
	if load_path != path:
		DirAccess.remove_absolute(load_path)
	if res == null:
		return {"ok": false, "stack": null, "reason": "failed to load stack from %s" % path, "missing_textures": missing_textures}
	if not (res is GSTStack):
		return {"ok": false, "stack": null, "reason": "%s did not load as a GSTStack" % path, "missing_textures": missing_textures}

	var stack: GSTStack = res as GSTStack
	_normalize_stringnames(stack)
	_erase_missing_params(stack, missing_textures)
	for layer: GSTLayer in stack.layers:
		var entry: GSTManifestEntry = library.get_entry(layer.entry)
		if entry == null:
			return {
				"ok": false,
				"stack": null,
				"reason": "%s references unresolved entry %s (layer %s)" % [path, layer.entry, String(layer.id)],
				"missing_textures": missing_textures,
			}
		layer.manifest = entry

	var reason: String = GSTStackOps.fit_error(stack)
	if not reason.is_empty():
		return {"ok": false, "stack": null, "reason": "%s refused: %s" % [path, reason], "missing_textures": missing_textures}
	reason = GSTAnimation.stack_error(stack)
	if not reason.is_empty():
		return {"ok": false, "stack": null, "reason": "%s refused: %s" % [path, reason], "missing_textures": missing_textures}
	var exposed_check: Dictionary = GSTStackOps.validate_exposed_stack(stack, library)
	if not exposed_check["ok"]:
		return {"ok": false, "stack": null, "reason": "%s refused: %s" % [path, exposed_check["reason"]], "missing_textures": missing_textures}

	return {"ok": true, "stack": stack, "reason": "", "missing_textures": missing_textures}


## `text` with every missing non-Script ext_resource removed and each
## `ExtResource("<id>")` reference to it replaced by the string
## MISSING_EXT_PREFIX + path. Returns `text` unchanged when nothing is
## missing. Script ext_resources are left alone: a missing script keeps
## Godot's own load failure.
static func _substitute_missing(text: String) -> String:
	var line_regex: RegEx = RegEx.create_from_string("(?m)^\\[ext_resource ([^\\]]*)\\]\\r?\\n?")
	var attr_regex: RegEx = RegEx.create_from_string("(\\w+)=\"([^\"]*)\"")
	var out: String = text
	for line_match: RegExMatch in line_regex.search_all(text):
		var attrs: Dictionary = {}
		for attr_match: RegExMatch in attr_regex.search_all(line_match.get_string(1)):
			attrs[attr_match.get_string(1)] = attr_match.get_string(2)
		if String(attrs.get("type", "")) == "Script" or _ext_resource_exists(attrs):
			continue
		var missing_value: String = "\"%s\"" % (MISSING_EXT_PREFIX + String(attrs.get("path", ""))).c_escape()
		out = out.replace(line_match.get_string(0), "")
		out = out.replace("ExtResource(\"%s\")" % String(attrs.get("id", "")), missing_value)
	return out


## Mirrors the text loader's lookup order: a uid that resolves to an existing
## file wins, else the path.
static func _ext_resource_exists(attrs: Dictionary) -> bool:
	var uid_text: String = String(attrs.get("uid", ""))
	if not uid_text.is_empty():
		var uid: int = ResourceUID.text_to_id(uid_text)
		if uid != ResourceUID.INVALID_ID and ResourceUID.has_id(uid) and ResourceLoader.exists(ResourceUID.get_id_path(uid)):
			return true
	var path: String = String(attrs.get("path", ""))
	return not path.is_empty() and ResourceLoader.exists(path)


## Erases every param _substitute_missing turned into a MISSING_EXT_PREFIX
## string, so _get falls back to null, keeps its path in the layer's
## `missing_params` (V0_3_1 decision 49) and appends it to `missing`.
static func _erase_missing_params(stack: GSTStack, missing: Array[String]) -> void:
	for layer: GSTLayer in stack.layers:
		for param_name: Variant in layer.params.keys():
			var value: Variant = layer.params[param_name]
			if typeof(value) == TYPE_STRING and String(value).begins_with(MISSING_EXT_PREFIX):
				var missing_path: String = String(value).substr(MISSING_EXT_PREFIX.length())
				layer.params.erase(param_name)
				layer.missing_params[String(param_name)] = missing_path
				missing.append(missing_path)


## ResourceLoader coerces a typed @export StringName (GSTStack.output_color/
## output_alpha, GSTCoordBlock.warp_x/warp_y) to its declared type on load.
## GSTLayer.slots and the `target` of each GSTLayer.param_links entry sit in
## untyped Dictionaries, so they may come back as String; this re-wraps them.
static func _normalize_stringnames(stack: GSTStack) -> void:
	stack.output_color = StringName(stack.output_color)
	stack.output_alpha = StringName(stack.output_alpha)
	for layer: GSTLayer in stack.layers:
		for slot_name: Variant in layer.slots.keys():
			var value: Variant = layer.slots[slot_name]
			if typeof(value) == TYPE_STRING:
				layer.slots[slot_name] = StringName(value)
		for param_name: Variant in layer.param_links.keys():
			var link: Variant = layer.param_links[param_name]
			if link is Dictionary and typeof((link as Dictionary).get("target")) == TYPE_STRING:
				(link as Dictionary)["target"] = StringName((link as Dictionary)["target"])
		if layer.coord != null:
			if typeof(layer.coord.warp_x) == TYPE_STRING:
				layer.coord.warp_x = StringName(layer.coord.warp_x)
			if typeof(layer.coord.warp_y) == TYPE_STRING:
				layer.coord.warp_y = StringName(layer.coord.warp_y)
