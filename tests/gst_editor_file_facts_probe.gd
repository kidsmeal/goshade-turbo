@tool
extends RefCounted

## GST_EDITOR_SMOKE=file_facts (dispatched by gst_editor_smoke.gd). v0.3.1
## phase 2 probe: measures how the editor scan and the uid cache treat
## `.gst_tmp` / `.gst_bak` files and a renamed-in material (decisions 49 to
## 51). Prints `SMOKE file_facts_<item> PASS|FAIL <detail>` per item. A FAIL
## is a recorded engine fact for plan gate G1; the run exits `1` to signal it. Engine
## `ERROR:` lines cannot be seen from this process; the caller counts them in
## the captured output. Writes only under `res://gst_file_facts_probe/`
## (non-dot, so the editor scans it), removed before quit.

const DIR: String = "res://gst_file_facts_probe"
const SHADER_PATH: String = DIR + "/x.gdshader"
const MATERIAL_PATH: String = DIR + "/x_material.tres"
const SCENE_PATH: String = DIR + "/x_scene.tscn"
const STAGE_PATH: String = "user://gst_file_facts_stage.tres"
const SHADER_TEXT: String = "shader_type canvas_item;\nuniform float amount = 0.5;\nvoid fragment() {\n\tCOLOR = vec4(amount);\n}\n"

var _pass_count: int = 0
var _fail_count: int = 0


func run(plugin: EditorPlugin) -> void:
	for i: int in range(5):
		await plugin.get_tree().process_frame
	_cleanup()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	_write_text(SHADER_PATH, SHADER_TEXT)
	await _scan(plugin)

	await _scan_ignores(plugin)
	var uid_text: String = await _first_export_uid(plugin)
	await _reexport_uid(plugin, uid_text)
	await _shader_sidecar(plugin)

	_cleanup()
	await _scan(plugin)
	var dir_removed: bool = not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(DIR))
	var stage_removed: bool = not FileAccess.file_exists(STAGE_PATH)
	_check("cleanup", dir_removed and stage_removed, "probe dir removed=%s stage removed=%s" % [dir_removed, stage_removed])
	print("SMOKE SUMMARY pass=%d fail=%d" % [_pass_count, _fail_count])
	plugin.get_tree().quit(1 if _fail_count > 0 else 0)


func _scan_ignores(plugin: EditorPlugin) -> void:
	var names: Array[String] = [
		"x.gdshader.gst_tmp", "x.gdshader.gst_bak", "x_material.tres.gst_tmp", "x_material.tres.gst_bak",
	]
	for name: String in names:
		_write_text(DIR + "/" + name, "probe " + name)
	await _scan(plugin)
	var problems: Array[String] = []
	var efs: EditorFileSystem = EditorInterface.get_resource_filesystem()
	var directory: EditorFileSystemDirectory = efs.get_filesystem_path(DIR + "/")
	var listed: Array[String] = []
	if directory == null:
		problems.append("directory not in filesystem")
	else:
		for index: int in range(directory.get_file_count()):
			listed.append(directory.get_file(index))
	for name: String in names:
		if listed.has(name):
			problems.append("listed %s" % name)
		for suffix: String in [".import", ".uid"]:
			if FileAccess.file_exists(DIR + "/" + name + suffix):
				problems.append("sidecar %s%s" % [name, suffix])
	_check("file_facts_scan_ignores", problems.is_empty(), "listed=%s problems=%s" % [listed, problems])
	for name: String in names:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(DIR + "/" + name))
	await _scan(plugin)


## Stages a material through user://, renames it into res:// beside the
## shader and checks the editor resolves its header uid. Returns the staged
## text so the re-export step reuses the same uid.
func _first_export_uid(plugin: EditorPlugin) -> String:
	var uid: int = ResourceUID.create_id()
	var text: String = _staged_material_text(uid, 0.5)
	_write_text(STAGE_PATH, text)
	var error: Error = DirAccess.rename_absolute(ProjectSettings.globalize_path(STAGE_PATH), ProjectSettings.globalize_path(MATERIAL_PATH))
	var efs: EditorFileSystem = EditorInterface.get_resource_filesystem()
	efs.update_file(MATERIAL_PATH)
	await _frames(plugin, 5)
	var file_uid: int = ResourceLoader.get_resource_uid(MATERIAL_PATH)
	var cache_path: String = ResourceUID.get_id_path(file_uid) if ResourceUID.has_id(file_uid) else "<none>"
	var ok: bool = error == OK and file_uid == uid and cache_path == MATERIAL_PATH
	_check("file_facts_first_export_uid", ok, "rename=%d header=%s file_uid=%s cache_path=%s" % [error, ResourceUID.id_to_text(uid), ResourceUID.id_to_text(file_uid), cache_path])
	return text


func _reexport_uid(plugin: EditorPlugin, first_text: String) -> void:
	var uid: int = ResourceUID.text_to_id(_header_uid(first_text))
	var uid_text: String = ResourceUID.id_to_text(uid)
	_write_text(SCENE_PATH, "[gd_scene load_steps=2 format=3]\n\n[ext_resource type=\"Material\" uid=\"%s\" path=\"%s\" id=\"1_mat\"]\n\n[node name=\"N\" type=\"Sprite2D\"]\nmaterial = ExtResource(\"1_mat\")\n" % [uid_text, MATERIAL_PATH])
	EditorInterface.get_resource_filesystem().update_file(SCENE_PATH)
	await _frames(plugin, 3)
	var staged: String = _staged_material_text(uid, 0.25)
	_write_text(STAGE_PATH, staged)
	var global_material: String = ProjectSettings.globalize_path(MATERIAL_PATH)
	var backup_error: Error = DirAccess.rename_absolute(global_material, global_material + ".gst_bak")
	var replace_error: Error = DirAccess.rename_absolute(ProjectSettings.globalize_path(STAGE_PATH), global_material)
	DirAccess.remove_absolute(global_material + ".gst_bak")
	EditorInterface.get_resource_filesystem().update_file(MATERIAL_PATH)
	await _frames(plugin, 5)
	var scene: PackedScene = ResourceLoader.load(SCENE_PATH, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	var root: Node = scene.instantiate() if scene != null else null
	var material: ShaderMaterial = (root as Sprite2D).material as ShaderMaterial if root is Sprite2D else null
	var amount: Variant = material.get_shader_parameter("amount") if material != null else null
	var after_uid: int = ResourceLoader.get_resource_uid(MATERIAL_PATH)
	var cache_path: String = ResourceUID.get_id_path(uid) if ResourceUID.has_id(uid) else "<none>"
	var ok: bool = backup_error == OK and replace_error == OK and material != null and material.resource_path == MATERIAL_PATH and after_uid == uid and cache_path == MATERIAL_PATH and amount == 0.25
	_check("file_facts_reexport_uid", ok, "backup=%d replace=%d material=%s path='%s' amount=%s uid_same=%s cache_path=%s" % [backup_error, replace_error, material != null, material.resource_path if material != null else "", amount, after_uid == uid, cache_path])
	if root != null:
		root.free()


func _shader_sidecar(plugin: EditorPlugin) -> void:
	var sidecar: String = SHADER_PATH + ".uid"
	await _scan(plugin)
	var before_text: String = FileAccess.get_file_as_string(sidecar) if FileAccess.file_exists(sidecar) else ""
	var before_uid: int = ResourceLoader.get_resource_uid(SHADER_PATH)
	var global_shader: String = ProjectSettings.globalize_path(SHADER_PATH)
	_write_text(SHADER_PATH + ".gst_tmp", SHADER_TEXT + "// replaced\n")
	var backup_error: Error = DirAccess.rename_absolute(global_shader, global_shader + ".gst_bak")
	var replace_error: Error = DirAccess.rename_absolute(global_shader + ".gst_tmp", global_shader)
	DirAccess.remove_absolute(global_shader + ".gst_bak")
	EditorInterface.get_resource_filesystem().update_file(SHADER_PATH)
	await _frames(plugin, 5)
	var after_text: String = FileAccess.get_file_as_string(sidecar) if FileAccess.file_exists(sidecar) else ""
	var after_uid: int = ResourceLoader.get_resource_uid(SHADER_PATH)
	var replaced: bool = FileAccess.get_file_as_string(SHADER_PATH).ends_with("// replaced\n")
	var ok: bool = not before_text.is_empty() and before_text == after_text and before_uid == after_uid and replaced and backup_error == OK and replace_error == OK
	_check("file_facts_shader_sidecar", ok, "sidecar_existed=%s sidecar_same=%s uid_same=%s uid=%s replaced=%s backup=%d replace=%d" % [not before_text.is_empty(), before_text == after_text, before_uid == after_uid, ResourceUID.id_to_text(after_uid), replaced, backup_error, replace_error])


## Saves a ShaderMaterial bound to the probe shader to user:// and inserts
## `uid=` into the `[gd_resource ...]` line, as phase 4 `build` will.
func _staged_material_text(uid: int, amount: float) -> String:
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = ResourceLoader.load(SHADER_PATH, "Shader", ResourceLoader.CACHE_MODE_IGNORE) as Shader
	material.set_shader_parameter("amount", amount)
	ResourceSaver.save(material, STAGE_PATH)
	var text: String = FileAccess.get_file_as_string(STAGE_PATH)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(STAGE_PATH))
	var end: int = text.find("]")
	return text.substr(0, end) + " uid=\"%s\"" % ResourceUID.id_to_text(uid) + text.substr(end)


func _header_uid(text: String) -> String:
	var start: int = text.find("uid=\"") + 5
	return text.substr(start, text.find("\"", start) - start)


func _scan(plugin: EditorPlugin) -> void:
	var efs: EditorFileSystem = EditorInterface.get_resource_filesystem()
	efs.scan()
	await _frames(plugin, 3)
	var guard: int = 0
	while efs.is_scanning() and guard < 600:
		await plugin.get_tree().process_frame
		guard += 1
	await _frames(plugin, 3)


func _frames(plugin: EditorPlugin, count: int) -> void:
	for i: int in range(count):
		await plugin.get_tree().process_frame


func _write_text(path: String, text: String) -> void:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file != null:
		file.store_string(text)
		file.close()


func _cleanup() -> void:
	var global_dir: String = ProjectSettings.globalize_path(DIR)
	if DirAccess.dir_exists_absolute(global_dir):
		for name: String in DirAccess.get_files_at(global_dir):
			DirAccess.remove_absolute(global_dir.path_join(name))
		DirAccess.remove_absolute(global_dir)
	if FileAccess.file_exists(STAGE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(STAGE_PATH))


func _check(item: String, ok: bool, detail: String) -> void:
	if ok:
		_pass_count += 1
		print("SMOKE %s PASS %s" % [item, detail])
	else:
		_fail_count += 1
		print("SMOKE %s FAIL %s" % [item, detail])
