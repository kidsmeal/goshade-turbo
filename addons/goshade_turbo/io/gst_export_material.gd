@tool
class_name GSTExportMaterial
extends RefCounted

## Writes `<name>_material.tres` beside an exported `<name>.gdshader`: a
## ShaderMaterial on that shader holding the stack's texture params and
## nothing else (V0_3 decision 41). An existing material at the path is loaded
## first so params the user set by hand survive; a param whose uniform is no
## longer in the shader is dropped (ResourceSaver does not write a
## shader_parameter the shader does not declare).

const MATERIAL_SUFFIX: String = "_material.tres"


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

	var save_error: Error = ResourceSaver.save(material, path)
	if save_error != OK:
		if not existed:
			DirAccess.remove_absolute(path)
		return {"ok": false, "reason": "cannot write %s: %s" % [path, error_string(save_error)], "path": path}
	return {"ok": true, "reason": "", "path": path}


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
