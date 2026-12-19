extends SceneTree

## Named verification command: `godot --headless --path . -s res://tests/run_file_fact_probe.gd`
##
## v0.3.1 phase 1 probe: measures the engine file facts decisions 49 to 51
## depend on and prints one `FILE_FACT <item> <value>` line per item. It is not
## part of the unit wrapper because some items provoke engine `ERROR:` lines
## by design (load attempts, failed opens).
##
## The parent run starts the same script as a child process (`-- child`) and
## reads its combined stdout and stderr, because GDScript cannot see engine
## `ERROR:` lines raised in its own process. Each item prints a `FILE_SEG`
## marker; every `ERROR:` line until the next marker is counted against that
## item and appended as `engine_errors=<n>`. The `failed_open_prints` value is
## derived from that count.
##
## Writes only under `user://gst_file_fact_probe/` and `res://.gst_probe/`;
## both are removed before quit. Exit 1 when an item prints no value or a
## folder remains.

const USER_DIR: String = "user://gst_file_fact_probe"
const RES_DIR: String = "res://.gst_probe"
const TEXTURE_PATH: String = "res://addons/goshade_turbo/assets/preview_default.png"
const SHADER_TEXT: String = "shader_type canvas_item;\nuniform sampler2D image;\nvoid fragment() {\n\tCOLOR = texture(image, UV);\n}\n"
const ITEMS: Array[String] = [
	"uid_user_save", "staged_shader_ref", "uid_rewrite_load", "load_steps_written",
	"params_text_form", "inject_load", "raw_load_missing_control", "inject_exists_load", "rename_over_existing",
	"readonly_file", "readonly_dir_attr", "denied_dir", "failed_open_prints",
]

var _staged_text: String = ""
var _saved_stack_text: String = ""
var _library: GSTLibrary = null


func _initialize() -> void:
	var user_args: PackedStringArray = OS.get_cmdline_user_args()
	if user_args.has("child"):
		_run_child()
		quit(0)
		return
	quit(_run_parent())


func _run_parent() -> int:
	var output: Array = []
	var args: PackedStringArray = PackedStringArray([
		"--headless", "--path", ProjectSettings.globalize_path("res://"),
		"-s", "res://tests/run_file_fact_probe.gd", "--", "child",
	])
	var exit_code: int = OS.execute(OS.get_executable_path(), args, output, true)
	var raw: String = String(output[0]) if output.size() > 0 else ""
	var errors_by_item: Dictionary = {}
	var values: Dictionary = {}
	var current: String = ""
	for line: String in raw.split("\n"):
		var text: String = line.strip_edges(false, true)
		if text.begins_with("FILE_SEG "):
			current = text.substr("FILE_SEG ".length())
			errors_by_item[current] = 0
		elif text.begins_with("FILE_FACT "):
			var rest: String = text.substr("FILE_FACT ".length())
			var space: int = rest.find(" ")
			values[rest.substr(0, space)] = rest.substr(space + 1)
		elif text.contains("ERROR:") and not current.is_empty():
			errors_by_item[current] = int(errors_by_item[current]) + 1
	var failures: int = 0
	if exit_code != 0:
		print("FILE_FACT child_exit %d" % exit_code)
		failures += 1
	for item: String in ITEMS:
		if not values.has(item):
			print("FILE_FACT %s MISSING" % item)
			failures += 1
			continue
		var errors: int = int(errors_by_item.get(item, 0))
		var value: String = String(values[item])
		if item == "failed_open_prints":
			value = "%s (open result %s)" % ["yes" if errors > 0 else "no", value]
		print("FILE_FACT %s %s engine_errors=%d" % [item, value, errors])
	for dir_path: String in [USER_DIR, RES_DIR]:
		if DirAccess.dir_exists_absolute(dir_path):
			print("FILE_FACT leftover %s" % dir_path)
			failures += 1
	print("run_file_fact_probe: %s" % ("PASS" if failures == 0 else "FAIL, %d problem(s)" % failures))
	return 0 if failures == 0 else 1


func _run_child() -> void:
	_library = GSTLibrary.new()
	_library.scan()
	_clean_all()
	DirAccess.make_dir_recursive_absolute(USER_DIR)
	DirAccess.make_dir_recursive_absolute(RES_DIR)

	_seg("uid_user_save")
	_probe_uid_user_save()
	_seg("staged_shader_ref")
	_probe_staged_shader_ref()
	_seg("uid_rewrite_load")
	_probe_uid_rewrite_load()
	_seg("load_steps_written")
	_probe_load_steps_written()
	_seg("params_text_form")
	_probe_params_text_form()
	_seg("inject_load")
	_probe_inject_load()
	_seg("raw_load_missing_control")
	_probe_raw_load_missing_control()
	_seg("inject_exists_load")
	_probe_inject_exists_load()
	_seg("rename_over_existing")
	_probe_rename_over_existing()
	_seg("readonly_file")
	_probe_readonly_file()
	_seg("readonly_dir_attr")
	_probe_readonly_dir_attr()
	_seg("denied_dir")
	_probe_denied_dir()
	_seg("failed_open_prints")
	_probe_failed_open()
	_seg("end")
	_clean_all()


func _seg(item: String) -> void:
	print("FILE_SEG %s" % item)


func _fact(item: String, value: String) -> void:
	print("FILE_FACT %s %s" % [item, value.replace("\r", "").replace("\n", "\\n")])


func _write_text(path: String, text: String) -> void:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _first_line(text: String) -> String:
	return text.split("\n")[0].strip_edges()


func _uid_attr(line: String) -> String:
	var found: RegExMatch = RegEx.create_from_string("uid=\"(uid://[^\"]*)\"").search(line)
	return found.get_string(1) if found != null else ""


func _make_shader(name: String, with_sidecar: bool) -> String:
	var path: String = "%s/%s.gdshader" % [RES_DIR, name]
	_write_text(path, SHADER_TEXT)
	if with_sidecar:
		_write_text(path + ".uid", ResourceUID.id_to_text(ResourceUID.create_id()) + "\n")
	return path


func _save_staged_material(shader_path: String, out_path: String) -> String:
	var shader: Shader = ResourceLoader.load(shader_path, "Shader", ResourceLoader.CACHE_MODE_IGNORE) as Shader
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("image", load(TEXTURE_PATH))
	var err: Error = ResourceSaver.save(material, out_path)
	if err != OK:
		return ""
	return FileAccess.get_file_as_string(out_path)


func _probe_uid_user_save() -> void:
	var shader_path: String = _make_shader("x", true)
	_staged_text = _save_staged_material(shader_path, USER_DIR + "/staged.tres")
	if _staged_text.is_empty():
		_fact("uid_user_save", "save failed")
		return
	var uid: String = _uid_attr(_first_line(_staged_text))
	var res_text: String = _save_staged_material(shader_path, RES_DIR + "/res_saved_material.tres")
	_fact("uid_user_save", "%s value=%s header=%s sidecar_uid_text=%s | res_path_save_header=%s" % [
		"yes" if not uid.is_empty() else "no", uid, _first_line(_staged_text),
		FileAccess.get_file_as_string(shader_path + ".uid").strip_edges(), _first_line(res_text),
	])


func _probe_staged_shader_ref() -> void:
	var shader_lines: Array[String] = []
	for line: String in _staged_text.split("\n"):
		if line.begins_with("[ext_resource") and line.contains("Shader"):
			shader_lines.append(line.strip_edges())
	var plain_path: String = _make_shader("y", false)
	var plain_text: String = _save_staged_material(plain_path, USER_DIR + "/staged_nosidecar.tres")
	var plain_lines: Array[String] = []
	for line: String in plain_text.split("\n"):
		if line.begins_with("[ext_resource") and line.contains("Shader"):
			plain_lines.append(line.strip_edges())
	var sidecar_text: String = FileAccess.get_file_as_string("%s/x.gdshader.uid" % RES_DIR).strip_edges()
	var sidecar_id: int = ResourceUID.text_to_id(sidecar_text)
	if not ResourceUID.has_id(sidecar_id):
		ResourceUID.add_id(sidecar_id, "%s/x.gdshader" % RES_DIR)
	var registered_text: String = _save_staged_material("%s/x.gdshader" % RES_DIR, USER_DIR + "/staged_registered.tres")
	var registered_lines: Array[String] = []
	for line: String in registered_text.split("\n"):
		if line.begins_with("[ext_resource") and line.contains("Shader"):
			registered_lines.append(line.strip_edges())
	_fact("staged_shader_ref", "with_sidecar=%s | without_sidecar=%s | sidecar_registered_in_ResourceUID=%s | res_path_named=%s" % [
		str(shader_lines), str(plain_lines), str(registered_lines), str(not shader_lines.is_empty() and shader_lines[0].contains("path=\"%s/x.gdshader\"" % RES_DIR)),
	])


func _probe_uid_rewrite_load() -> void:
	var old_uid: String = _uid_attr(_first_line(_staged_text))
	var new_uid: String = ResourceUID.id_to_text(ResourceUID.create_id())
	var rewritten: String = _staged_text
	if not old_uid.is_empty():
		rewritten = _staged_text.replace(old_uid, new_uid)
	else:
		var header: String = _first_line(_staged_text)
		rewritten = _staged_text.replace(header, header.replace("]", " uid=\"%s\"]" % new_uid))
	var target: String = RES_DIR + "/x_material.tres"
	_write_text(target, rewritten)
	var res: Resource = ResourceLoader.load(target, "", ResourceLoader.CACHE_MODE_IGNORE)
	var material: ShaderMaterial = res as ShaderMaterial
	var shader_path: String = ""
	if material != null and material.shader != null:
		shader_path = material.shader.resource_path
	_fact("uid_rewrite_load", "loaded_as_ShaderMaterial=%s shader_set=%s shader_path=%s old_uid=%s new_uid=%s uid_in_file=%s" % [
		str(material != null), str(material != null and material.shader != null), shader_path, old_uid, new_uid,
		_uid_attr(_first_line(FileAccess.get_file_as_string(target))),
	])


func _build_stack() -> GSTStack:
	var stack: GSTStack = GSTStack.new()
	var image: GSTLayer = GSTStackOps.add_layer(stack, "source/image", GSTLayer.Kind.COLOR, true)
	image.params["image"] = load(TEXTURE_PATH)
	var fill: GSTLayer = GSTStackOps.add_layer(stack, "color/fill", GSTLayer.Kind.COLOR, false)
	stack.output_color = fill.id
	return stack


func _save_stack() -> void:
	if not _saved_stack_text.is_empty():
		return
	var path: String = USER_DIR + "/stack.tres"
	ResourceSaver.save(_build_stack(), path)
	_saved_stack_text = FileAccess.get_file_as_string(path)


func _probe_load_steps_written() -> void:
	_save_stack()
	var header: String = _first_line(_saved_stack_text)
	var found: RegExMatch = RegEx.create_from_string("load_steps=(\\d+)").search(header)
	_fact("load_steps_written", "%s value=%s header=%s" % [
		"yes" if found != null else "no", found.get_string(1) if found != null else "", header,
	])


func _block_texts() -> Array[String]:
	var blocks: Array[String] = []
	for chunk: String in _saved_stack_text.split("\n\n"):
		if chunk.begins_with("[sub_resource") and chunk.contains("source/image") or chunk.begins_with("[sub_resource") and chunk.contains("color/fill"):
			blocks.append(chunk)
	return blocks


func _probe_params_text_form() -> void:
	_save_stack()
	var id_lines: int = RegEx.create_from_string("(?m)^id = &\"[^\"]*\"\\s*$").search_all(_saved_stack_text).size()
	var blocks: Array[String] = _block_texts()
	var parts: Array[String] = []
	for block: String in blocks:
		parts.append(block)
	_fact("params_text_form", "id_lines=%d layers=2 blocks=%s" % [id_lines, str(parts)])


func _insert_ext_resource(text: String, id: String, path: String) -> String:
	var last: int = text.rfind("[ext_resource")
	var line_end: int = text.find("\n", last)
	return text.substr(0, line_end + 1) + "[ext_resource type=\"Texture2D\" path=\"%s\" id=\"%s\"]\n" % [path, id] + text.substr(line_end + 1)


func _inject(text: String, id: String, path: String) -> Dictionary:
	# (a) a new entry in the non-empty params of the image layer; (b) a new
	# params line in the fill layer, which saved no params line.
	var with_res: String = _insert_ext_resource(text, id, path)
	var a_text: String = with_res
	var marker_a: int = a_text.find("params = {\n")
	if marker_a >= 0:
		var entry_end: int = a_text.find("\n}", marker_a)
		a_text = a_text.substr(0, entry_end) + ",\n\"extra\": ExtResource(\"%s\")" % id + a_text.substr(entry_end)
	var b_text: String = with_res
	var fill_at: int = b_text.find("entry = \"color/fill\"")
	if fill_at >= 0:
		var inserted: String = "params = {\n\"image\": ExtResource(\"%s\")\n}" % id
		var params_at: int = b_text.find("params = {}", fill_at)
		if params_at >= 0:
			b_text = b_text.substr(0, params_at) + inserted + b_text.substr(params_at + "params = {}".length())
		else:
			var fill_end: int = b_text.find("\n", fill_at)
			b_text = b_text.substr(0, fill_end + 1) + inserted + "\n" + b_text.substr(fill_end + 1)
	return {"a": a_text, "b": b_text}


func _load_injected(text: String, name: String) -> Dictionary:
	var path: String = "%s/%s.tres" % [USER_DIR, name]
	_write_text(path, text)
	var result: Dictionary = GSTStackIO.load(path, _library)
	var summary: Dictionary = {
		"ok": result["ok"], "missing": str(result["missing_textures"]), "reason": result["reason"],
	}
	if result["ok"]:
		var stack: GSTStack = result["stack"]
		var extra: Variant = stack.layers[0].params.get("extra")
		var fill_image: Variant = stack.layers[1].params.get("image")
		summary["a_param"] = "Texture2D" if extra is Texture2D else ("absent" if extra == null else str(extra))
		summary["b_param"] = "Texture2D" if fill_image is Texture2D else ("absent" if fill_image == null else str(fill_image))
	return summary


func _probe_inject_load() -> void:
	_save_stack()
	var missing_path: String = RES_DIR + "/missing.png"
	var forms: Dictionary = _inject(_saved_stack_text, "gst_missing_1", missing_path)
	var a_result: Dictionary = _load_injected(forms["a"], "inject_a")
	var b_result: Dictionary = _load_injected(forms["b"], "inject_b")
	_fact("inject_load", "stale_load_steps=%s a=%s | b=%s" % [_first_line(forms["a"]), str(a_result), str(b_result)])


## Control: loading the missing-texture text without GSTStackIO's substitution
## must print engine ERROR lines, proving the child's stderr capture works.
func _probe_raw_load_missing_control() -> void:
	_save_stack()
	var forms: Dictionary = _inject(_saved_stack_text, "gst_missing_1", RES_DIR + "/missing.png")
	var path: String = USER_DIR + "/raw_missing.tres"
	_write_text(path, forms["a"])
	var res: Resource = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
	_fact("raw_load_missing_control", "loaded=%s" % str(res != null))


func _probe_inject_exists_load() -> void:
	_save_stack()
	var forms: Dictionary = _inject(_saved_stack_text, "gst_missing_1", TEXTURE_PATH)
	var a_result: Dictionary = _load_injected(forms["a"], "exists_a")
	var b_result: Dictionary = _load_injected(forms["b"], "exists_b")
	var raw_path: String = USER_DIR + "/raw_exists.tres"
	_write_text(raw_path, forms["a"])
	var raw: GSTStack = ResourceLoader.load(raw_path, "", ResourceLoader.CACHE_MODE_IGNORE) as GSTStack
	var raw_extra: Variant = raw.layers[0].params.get("extra") if raw != null else null
	_fact("inject_exists_load", "stale_load_steps=%s a=%s | b=%s | raw_resourceloader_a_param=%s" % [
		_first_line(forms["a"]), str(a_result), str(b_result), "Texture2D" if raw_extra is Texture2D else "not a texture",
	])


func _probe_rename_over_existing() -> void:
	var results: Array[String] = []
	for base: String in [RES_DIR, USER_DIR]:
		var src: String = base + "/rn_src.txt"
		var dst: String = base + "/rn_dst.txt"
		_write_text(src, "src")
		_write_text(dst, "dst")
		var err: Error = DirAccess.rename_absolute(src, dst)
		results.append("%s: err=%s dest_holds_source=%s source_gone=%s" % [
			base.get_slice(":", 0), error_string(err),
			str(FileAccess.get_file_as_string(dst) == "src"), str(not FileAccess.file_exists(src)),
		])
	_fact("rename_over_existing", " | ".join(results))


func _probe_readonly_file() -> void:
	var results: Array[String] = []
	# Variant 1: rename the read-only target away, rename a file into its place, remove the renamed read-only file.
	var target: String = RES_DIR + "/ro_target.txt"
	var backup: String = RES_DIR + "/ro_target.txt.gst_bak"
	var src: String = RES_DIR + "/ro_src.txt"
	_write_text(target, "old")
	_write_text(src, "new")
	FileAccess.set_read_only_attribute(target, true)
	var e_away: Error = DirAccess.rename_absolute(target, backup)
	var e_in: Error = DirAccess.rename_absolute(src, target)
	var backup_ro: bool = FileAccess.get_read_only_attribute(backup)
	var e_remove: Error = DirAccess.remove_absolute(backup)
	results.append("rename_target_away=%s rename_over_into_place=%s backup_keeps_ro_attr=%s remove_ro_backup=%s backup_exists_after=%s" % [
		error_string(e_away), error_string(e_in), str(backup_ro), error_string(e_remove), str(FileAccess.file_exists(backup)),
	])
	# Variant 2: rename a file straight over the read-only target.
	var target2: String = RES_DIR + "/ro2_target.txt"
	var src2: String = RES_DIR + "/ro2_src.txt"
	_write_text(target2, "old")
	_write_text(src2, "new")
	FileAccess.set_read_only_attribute(target2, true)
	var e_over: Error = DirAccess.rename_absolute(src2, target2)
	results.append("rename_over_readonly_target=%s dest_holds_source=%s" % [error_string(e_over), str(FileAccess.get_file_as_string(target2) == "new")])
	# Variant 3: open the read-only target for write.
	var file: FileAccess = FileAccess.open(target2, FileAccess.WRITE)
	results.append("open_write_readonly=%s" % ("opened" if file != null else error_string(FileAccess.get_open_error())))
	if file != null:
		file.close()
	for path: String in [target, target2, backup]:
		if FileAccess.file_exists(path):
			FileAccess.set_read_only_attribute(path, false)
	_fact("readonly_file", " | ".join(results))


func _probe_readonly_dir_attr() -> void:
	var dir_path: String = RES_DIR + "/ro_dir"
	DirAccess.make_dir_recursive_absolute(dir_path)
	var set_err: Error = FileAccess.set_read_only_attribute(dir_path, true)
	var file: FileAccess = FileAccess.open(dir_path + "/x.gst_tmp", FileAccess.WRITE)
	var open_result: String = "opened" if file != null else error_string(FileAccess.get_open_error())
	if file != null:
		file.store_string("x")
		file.close()
	_fact("readonly_dir_attr", "set_attr=%s open_in_dir=%s attr_reads_back=%s" % [
		error_string(set_err), open_result, str(FileAccess.get_read_only_attribute(dir_path)),
	])
	FileAccess.set_read_only_attribute(dir_path, false)


func _probe_denied_dir() -> void:
	if OS.get_name() != "Windows":
		_fact("denied_dir", "skipped, not Windows")
		return
	var dir_path: String = RES_DIR + "/denied_dir"
	DirAccess.make_dir_recursive_absolute(dir_path)
	var native: String = ProjectSettings.globalize_path(dir_path).replace("/", "\\")
	var user_name: String = OS.get_environment("USERNAME")
	var out: Array = []
	var deny_code: int = OS.execute("icacls", PackedStringArray([native, "/deny", "%s:(W)" % user_name]), out, true)
	var file: FileAccess = FileAccess.open(dir_path + "/x.gst_tmp", FileAccess.WRITE)
	var open_result: String = "opened" if file != null else error_string(FileAccess.get_open_error())
	if file != null:
		file.close()
	var remove_code: int = OS.execute("icacls", PackedStringArray([native, "/remove:d", user_name]), out, true)
	_fact("denied_dir", "deny_exit=%d open_in_dir=%s remove_deny_exit=%d" % [deny_code, open_result, remove_code])


func _probe_failed_open() -> void:
	var file: FileAccess = FileAccess.open(RES_DIR + "/no_such_dir/x.gst_tmp", FileAccess.WRITE)
	_fact("failed_open_prints", "null" if file == null else "opened")
	if file != null:
		file.close()


func _clean_all() -> void:
	for dir_path: String in [USER_DIR, RES_DIR]:
		_remove_tree(dir_path)


func _remove_tree(dir_path: String) -> void:
	if not DirAccess.dir_exists_absolute(dir_path):
		return
	if FileAccess.get_read_only_attribute(dir_path):
		FileAccess.set_read_only_attribute(dir_path, false)
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return
	for sub: String in dir.get_directories():
		_remove_tree(dir_path.path_join(sub))
	for file_name: String in dir.get_files():
		var path: String = dir_path.path_join(file_name)
		if FileAccess.get_read_only_attribute(path):
			FileAccess.set_read_only_attribute(path, false)
		DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(dir_path)
