@tool
class_name GSTExportMaterial
extends RefCounted

## Writes `<name>_material.tres` beside an exported `<name>.gdshader`: a
## ShaderMaterial on that shader holding the stack's texture params and
## nothing else (V0_3 decision 41). ResourceSaver writes one `shader_parameter/`
## line per declared uniform (the shader default under a renderer, `null`
## headless), so the saved text is filtered: only texture params and non-texture
## params found on disk before the export survive, and only when the value
## differs from that uniform's default in the shader being replaced
## (`old_defaults`, from `shader_defaults`). A value equal to the old default is
## dropped, so the new default applies; a value the user set equal to the old
## default is dropped too. A uniform absent from `old_defaults` (first export,
## or not in the old shader) keeps any non-null disk value. A param whose uniform is no longer in
## the shader is dropped (ResourceSaver does not write it). A material already
## in the resource cache is reloaded in place after the save.

const MATERIAL_SUFFIX: String = "_material.tres"
const PARAM_PREFIX: String = "shader_parameter/"
## Relative above magnitude 1. Two causes need it: float32 rounding (a renderer-saved 33.1 differs from the text default by 1.5e-6) and Godot 4.4 writing `.tres` floats at 6 significant digits (-1.5707963 reads back as -1.5708).
const FLOAT_TOLERANCE: float = 1e-5
## Staging file `build` saves to; user:// keeps the editor from scanning it.
const STAGING_PATH: String = "user://gst_export_material_staging.tres"
const _UID_PATTERN: String = " uid=\"(uid://[^\"]*)\""
const _UNIFORM_PATTERN: String = "^\\s*uniform\\s+(\\w+)\\s+(\\w+)\\s*(?::[^=;]*)?=\\s*([^;]+);"


## `res://fx/clouds.gdshader` -> `res://fx/clouds_material.tres`.
static func material_path(shader_path: String) -> String:
	return "%s%s" % [shader_path.get_basename(), MATERIAL_SUFFIX]


## `{ok, reason, path}`. `shader_path` must already hold the exported shader.
## A missing or unparsable shader, or a failed save, refuses with `ok = false`.
## `old_defaults` is `shader_defaults` of the shader text the export replaced.
static func write(stack: GSTStack, library: GSTLibrary, shader_path: String, old_defaults: Dictionary = {}) -> Dictionary:
	var path: String = material_path(shader_path)
	if not FileAccess.file_exists(shader_path):
		return {"ok": false, "reason": "%s does not exist" % shader_path, "path": path}
	var shader: Shader = ResourceLoader.load(shader_path, "Shader", ResourceLoader.CACHE_MODE_IGNORE) as Shader
	if shader == null:
		return {"ok": false, "reason": "%s did not load as a Shader" % shader_path, "path": path}

	var found_on_disk: Dictionary = _user_params_on_disk(path, old_defaults)
	var material: ShaderMaterial = null
	if FileAccess.file_exists(path):
		material = ResourceLoader.load(path, "ShaderMaterial", ResourceLoader.CACHE_MODE_IGNORE) as ShaderMaterial
	if material == null:
		material = ShaderMaterial.new()
	material.shader = shader

	var uniform_names: Dictionary = {}
	for uniform: Dictionary in shader.get_shader_uniform_list():
		uniform_names[String(uniform["name"])] = true
	var textures: Dictionary = _texture_params(stack, library)
	for uniform_name: String in textures:
		material.set_shader_parameter(uniform_name, textures[uniform_name] if uniform_names.has(uniform_name) else null)

	# Probe writability first: a failing ResourceSaver.save prints an engine
	# "ERROR: Cannot save file" instead of returning a readable reason.
	var existed: bool = FileAccess.file_exists(path)
	var probe: FileAccess = FileAccess.open(path, FileAccess.READ_WRITE if existed else FileAccess.WRITE)
	if probe == null:
		return {"ok": false, "reason": "cannot open %s for writing: %s" % [path, error_string(FileAccess.get_open_error())], "path": path}
	probe.close()
	if not existed:
		DirAccess.remove_absolute(path)

	var save_error: Error = ResourceSaver.save(material, path)
	if save_error != OK:
		if not existed:
			DirAccess.remove_absolute(path)
		return {"ok": false, "reason": "cannot write %s: %s" % [path, error_string(save_error)], "path": path}

	var allowed: Dictionary = found_on_disk.duplicate()
	allowed.merge(textures)
	var filter_error: String = _keep_only_params(path, allowed)
	if not filter_error.is_empty():
		return {"ok": false, "reason": filter_error, "path": path}
	if ResourceLoader.has_cached(path):
		ResourceLoader.load(path, "ShaderMaterial", ResourceLoader.CACHE_MODE_REPLACE)
	return {"ok": true, "reason": "", "path": path}


## `{ok, reason, path, bytes}`. Builds the material text `write` would save, without
## touching `path`: saved to `STAGING_PATH` (user://), filtered by
## `_keep_only_params`, given the `uid=` of the material already at `path`
## (a staged `user://` save writes none on any engine), loaded with
## `CACHE_MODE_IGNORE` as the verify step, then read back as `bytes`. The
## staging file is removed on every outcome. A material with no `uid=` is a
## first export. Wired-by: phase 5.
static func build(stack: GSTStack, library: GSTLibrary, shader_path: String, old_defaults: Dictionary = {}) -> Dictionary:
	var path: String = material_path(shader_path)
	var failed: Dictionary = {"ok": false, "reason": "", "path": path, "bytes": PackedByteArray()}
	if not FileAccess.file_exists(shader_path):
		failed["reason"] = "%s does not exist" % shader_path
		return failed
	var shader: Shader = ResourceLoader.load(shader_path, "Shader", ResourceLoader.CACHE_MODE_IGNORE) as Shader
	if shader == null:
		failed["reason"] = "%s did not load as a Shader" % shader_path
		return failed

	var found_on_disk: Dictionary = _user_params_on_disk(path, old_defaults)
	var existing_uid: String = ""
	var material: ShaderMaterial = null
	if FileAccess.file_exists(path):
		existing_uid = _header_uid(FileAccess.get_file_as_string(path))
		material = ResourceLoader.load(path, "ShaderMaterial", ResourceLoader.CACHE_MODE_IGNORE) as ShaderMaterial
	if material == null:
		material = ShaderMaterial.new()
	material.shader = shader

	var uniform_names: Dictionary = {}
	for uniform: Dictionary in shader.get_shader_uniform_list():
		uniform_names[String(uniform["name"])] = true
	var textures: Dictionary = _texture_params(stack, library)
	for uniform_name: String in textures:
		material.set_shader_parameter(uniform_name, textures[uniform_name] if uniform_names.has(uniform_name) else null)

	_remove_staging()
	var save_error: Error = ResourceSaver.save(material, STAGING_PATH)
	if save_error != OK:
		_remove_staging()
		failed["reason"] = "cannot stage %s: %s" % [path, error_string(save_error)]
		return failed
	var allowed: Dictionary = found_on_disk.duplicate()
	allowed.merge(textures)
	var filter_error: String = _keep_only_params(STAGING_PATH, allowed)
	if filter_error.is_empty():
		filter_error = _set_header_uid(STAGING_PATH, existing_uid)
	if not filter_error.is_empty():
		_remove_staging()
		failed["reason"] = filter_error
		return failed
	var verified: ShaderMaterial = ResourceLoader.load(STAGING_PATH, "ShaderMaterial", ResourceLoader.CACHE_MODE_IGNORE) as ShaderMaterial
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(STAGING_PATH)
	_remove_staging()
	if verified == null or verified.shader == null:
		failed["reason"] = "verify: staged %s did not load as a ShaderMaterial with a shader" % path
		return failed
	return {"ok": true, "reason": "", "path": path, "bytes": bytes}


## Reloads `path` in place when it is in the resource cache, so a material
## instance a scene holds sees the new file. Wired-by: phase 5.
static func reload_cached(path: String) -> void:
	if ResourceLoader.has_cached(path):
		ResourceLoader.load(path, "ShaderMaterial", ResourceLoader.CACHE_MODE_REPLACE)


static func _remove_staging() -> void:
	if FileAccess.file_exists(STAGING_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(STAGING_PATH))


## `uid://...` in the `[gd_resource ...]` line of `text`, or empty.
static func _header_uid(text: String) -> String:
	var found: RegExMatch = RegEx.create_from_string(_UID_PATTERN).search(text.get_slice("\n", 0))
	return found.get_string(1) if found != null else ""


## Rewrites the `uid=` attribute of the `[gd_resource ...]` line of the file at
## `path` to `uid` (inserted when absent, dropped when `uid` is empty). Returns
## an error text, empty on success.
static func _set_header_uid(path: String, uid: String) -> String:
	var text: String = FileAccess.get_file_as_string(path)
	var newline: int = text.find("\n")
	var header: String = text.substr(0, newline) if newline >= 0 else text
	var rest: String = text.substr(newline) if newline >= 0 else ""
	header = RegEx.create_from_string(_UID_PATTERN).sub(header, "", true)
	if not uid.is_empty():
		if not header.ends_with("]"):
			return "cannot set uid: %s has no [gd_resource] header" % path
		header = "%s uid=\"%s\"]" % [header.trim_suffix("]"), uid]
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return "cannot rewrite %s: %s" % [path, error_string(FileAccess.get_open_error())]
	file.store_string(header + rest)
	file.close()
	return ""


## Uniform name -> default Variant (float, int, bool, Vector2, Vector3, Color)
## for every `uniform <type> <name> ... = <literal>;` line of `shader_text`.
## A text parse: `RenderingServer.shader_get_parameter_default` returns null
## under the headless dummy renderer, so it cannot serve a unit test or a
## headless export. A uniform without a literal default is absent.
static func shader_defaults(shader_text: String) -> Dictionary:
	var pattern: RegEx = RegEx.create_from_string(_UNIFORM_PATTERN)
	var defaults: Dictionary = {}
	for line: String in shader_text.split("\n"):
		var found: RegExMatch = pattern.search(line)
		if found == null:
			continue
		var value: Variant = _parse_literal(found.get_string(1), found.get_string(3).strip_edges())
		if value != null:
			defaults[found.get_string(2)] = value
	return defaults


static func _parse_literal(type_name: String, literal: String) -> Variant:
	match type_name:
		"float":
			return literal.to_float()
		"int":
			return literal.to_int()
		"bool":
			return literal == "true"
	var open: int = literal.find("(")
	if open < 0 or not literal.begins_with(type_name) or not literal.ends_with(")"):
		return null
	var args: PackedFloat64Array = PackedFloat64Array()
	for part: String in literal.substr(open + 1, literal.length() - open - 2).split(","):
		args.append(part.strip_edges().to_float())
	var size: int = {"vec2": 2, "vec3": 3, "vec4": 4}.get(type_name, 0)
	if size == 0 or args.is_empty():
		return null
	while args.size() < size:
		args.append(args[0])
	match size:
		2:
			return Vector2(args[0], args[1])
		3:
			return Vector3(args[0], args[1], args[2])
	return Color(args[0], args[1], args[2], args[3])


## Uniform name -> true for every `shader_parameter/` line at `path` whose value
## is not `null` and not equal to the uniform's entry in `old_defaults`.
## Empty when the file is missing.
static func _user_params_on_disk(path: String, old_defaults: Dictionary) -> Dictionary:
	var found: Dictionary = {}
	if not FileAccess.file_exists(path):
		return found
	for line: String in FileAccess.get_file_as_string(path).split("\n"):
		var split: Dictionary = _split_param_line(line)
		if split.is_empty() or split["value"] == "null":
			continue
		if old_defaults.has(split["name"]) and _equals_default(str_to_var(split["value"]), old_defaults[split["name"]]):
			continue
		found[split["name"]] = true
	return found


static func _equals_default(value: Variant, default: Variant) -> bool:
	var value_parts: Array = _components(value)
	var default_parts: Array = _components(default)
	if value_parts.is_empty() or value_parts.size() != default_parts.size():
		return false
	for index: int in value_parts.size():
		if absf(float(value_parts[index]) - float(default_parts[index])) > FLOAT_TOLERANCE * maxf(1.0, absf(float(default_parts[index]))):
			return false
	return true


static func _components(value: Variant) -> Array:
	if value is float or value is int or value is bool:
		return [float(value)]
	if value is Vector2:
		return [value.x, value.y]
	if value is Vector3:
		return [value.x, value.y, value.z]
	if value is Vector4:
		return [value.x, value.y, value.z, value.w]
	if value is Color:
		return [value.r, value.g, value.b, value.a]
	return []


## Rewrites the .tres at `path` without any `shader_parameter/` line whose
## uniform is not a key of `allowed`. Returns an error text, empty on success.
static func _keep_only_params(path: String, allowed: Dictionary) -> String:
	var kept: PackedStringArray = PackedStringArray()
	for line: String in FileAccess.get_file_as_string(path).split("\n"):
		var split: Dictionary = _split_param_line(line)
		if split.is_empty() or allowed.has(split["name"]):
			kept.append(line)
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return "cannot rewrite %s: %s" % [path, error_string(FileAccess.get_open_error())]
	file.store_string("\n".join(kept))
	file.close()
	return ""


## `{name, value}` for a `shader_parameter/<name> = <value>` line, else `{}`.
static func _split_param_line(line: String) -> Dictionary:
	if not line.begins_with(PARAM_PREFIX):
		return {}
	var separator: int = line.find(" = ")
	if separator < 0:
		return {}
	return {"name": line.substr(PARAM_PREFIX.length(), separator - PARAM_PREFIX.length()), "value": line.substr(separator + 3).strip_edges()}


## Uniform name -> Texture2D (or null for an unset param) for every texture
## param of every layer in `stack`.
static func _texture_params(stack: GSTStack, library: GSTLibrary) -> Dictionary:
	var out: Dictionary = {}
	for layer: GSTLayer in stack.layers:
		var entry: GSTManifestEntry = library.get_entry(layer.entry)
		if entry == null:
			continue
		for param: Dictionary in entry.params:
			if not GSTManifestEntry.is_texture_param(param):
				continue
			var uniform_name: String = GSTUniformNames.param_uniform(layer.id, entry.function, param["name"])
			out[uniform_name] = layer.params.get(param["name"]) as Texture2D
	return out
