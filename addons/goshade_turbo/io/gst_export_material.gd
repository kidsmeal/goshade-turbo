@tool
class_name GSTExportMaterial
extends RefCounted

## Writes `<name>_material.tres` beside an exported `<name>.gdshader`: a
## ShaderMaterial on that shader holding the stack's texture params and
## nothing else (V0_3 decision 41). ResourceSaver writes one `shader_parameter/`
## line per declared uniform (the shader default under a renderer, `null`
## headless), so the saved text is filtered: only texture params and non-texture
## params found with a non-null value on disk before the export survive. A
## default is never written as if the user had set it, so a later shader
## default change reaches the material. A param whose uniform is no longer in
## the shader is dropped (ResourceSaver does not write it). A material already
## in the resource cache is reloaded in place after the save.

const MATERIAL_SUFFIX: String = "_material.tres"
const PARAM_PREFIX: String = "shader_parameter/"


## `res://fx/clouds.gdshader` -> `res://fx/clouds_material.tres`.
static func material_path(shader_path: String) -> String:
	return "%s%s" % [shader_path.get_basename(), MATERIAL_SUFFIX]


## `{ok, reason, path}`. `shader_path` must already hold the exported shader.
## A missing or unparsable shader, or a failed save, refuses with `ok = false`.
static func write(stack: GSTStack, library: GSTLibrary, shader_path: String) -> Dictionary:
	var path: String = material_path(shader_path)
	if not FileAccess.file_exists(shader_path):
		return {"ok": false, "reason": "%s does not exist" % shader_path, "path": path}
	var shader: Shader = ResourceLoader.load(shader_path, "Shader", ResourceLoader.CACHE_MODE_IGNORE) as Shader
	if shader == null:
		return {"ok": false, "reason": "%s did not load as a Shader" % shader_path, "path": path}

	var found_on_disk: Dictionary = _user_params_on_disk(path)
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


## Uniform name -> true for every `shader_parameter/` line at `path` whose value
## is not `null`. Empty when the file is missing.
static func _user_params_on_disk(path: String) -> Dictionary:
	var found: Dictionary = {}
	if not FileAccess.file_exists(path):
		return found
	for line: String in FileAccess.get_file_as_string(path).split("\n"):
		var split: Dictionary = _split_param_line(line)
		if not split.is_empty() and split["value"] != "null":
			found[split["name"]] = true
	return found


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
