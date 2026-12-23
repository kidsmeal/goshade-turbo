@tool
extends RefCounted

var _passed: int = 0
var _failed: int = 0


func run(plugin: EditorPlugin) -> void:
	for frame: int in range(5):
		await plugin.get_tree().process_frame
	EditorInterface.open_scene_from_path("res://tests/fixtures/shader_tabs_host.tscn")
	for frame: int in range(5):
		await plugin.get_tree().process_frame
	EditorInterface.set_main_screen_editor("GoShade Turbo")
	var panel: GSTMainPanel = plugin.get_panel()
	panel.open_recipe("sprite_classic_holographic")
	await plugin.get_tree().process_frame
	panel._on_export_pressed()
	var option: CheckBox = panel._export_dialog.find_child("AnimationHelper", true, false)
	_check("time_only", option != null and not option.visible)
	panel.hide_export_dialog()
	if option == null:
		_finish(plugin)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://sandbox/exports"))
	var stem: String = "res://sandbox/exports/anim_%d" % Time.get_ticks_usec()
	var path: String = stem + ".gdshader"
	var helper: String = stem + "_animation.gd"
	var doc: GSTDocument = panel.get_active_document()
	var layer: GSTLayer = doc.stack.layers[1]
	doc.undo.set_animation(layer.id, "phase_offset", GSTAnimation.defaults(layer, "phase_offset", "manual"))
	panel._on_export_pressed()
	var inputs: Label = panel._export_dialog.find_child("AnimationInputs", true, false)
	_check("manual_only", not option.visible and inputs.text.contains("gst_anim_input_l1_phase_offset (0 to 1)"))
	panel.hide_export_dialog()
	doc.undo.set_animation(layer.id, "phase_offset", GSTAnimation.defaults(layer, "phase_offset", "object_position"))
	doc.undo_redo.undo()
	_check("undo", layer.animation.phase_offset.source == "manual")
	doc.undo_redo.redo()
	var smoke: Script = load("res://tests/gst_editor_animation_smoke.gd")
	var smoothing: EditorProperty = smoke.shared(panel, &"smoothing")
	if smoothing != null:
		smoothing.emit_changed(&"smoothing", 0.25, &"", true)
	var before: int = doc.undo_redo.get_history_count()
	await panel.save_to_path(stem + ".tres")
	var reopened: Dictionary = GSTStackIO.load(stem + ".tres", panel.get_library())
	_check("pending_save", reopened.ok and reopened.stack.layers[1].animation.phase_offset.smoothing == 0.25 and doc.undo_redo.get_history_count() == before + 1)
	_check("reopened", reopened.ok and reopened.stack.layers[1].animation.phase_offset.source == "object_position")
	panel._on_export_pressed()
	_check("default", option.visible and not option.button_pressed and inputs.text.contains("gst_anim_input_l1_phase_offset (-1 to 1)"))
	option.button_pressed = true
	panel.hide_export_dialog()
	_check("session", not doc.is_dirty())
	var card: Sprite2D = Sprite2D.new()
	EditorInterface.get_edited_scene_root().add_child(card)
	card.owner = EditorInterface.get_edited_scene_root()
	for frame: int in range(2):
		await plugin.get_tree().process_frame
	EditorInterface.get_selection().clear()
	EditorInterface.get_selection().add_node(card)
	for frame: int in range(3):
		await plugin.get_tree().process_frame
	if not panel._apply_refusal().is_empty():
		print("Apply refused: ", panel._apply_refusal())
	panel._on_apply_pressed()
	_check("apply_dialog", panel.is_export_dialog_visible() and not option.visible)
	panel.hide_export_dialog(false)
	if smoothing != null:
		smoothing.emit_changed(&"smoothing", 0.75, &"", true)
	before = doc.undo_redo.get_history_count()
	await panel._on_export_file_selected(path)
	var exported: Dictionary = GSTExport.reopen(path, panel.get_library())
	_check("pending_export", exported.ok and exported.stack.layers[1].animation.phase_offset.smoothing == 0.75 and doc.undo_redo.get_history_count() == before + 1)
	_check("apply", card.material is ShaderMaterial and not FileAccess.file_exists(helper))
	panel._on_export_pressed()
	_check("retained", option.visible and option.button_pressed)
	panel.hide_export_dialog(false)
	await panel._on_export_file_selected(path)
	_check("triple", FileAccess.file_exists(helper) and doc.operation_messages.Export.begins_with("Wrote %s.gdshader, %s_material.tres and %s_animation.gd." % [stem.get_file(), stem.get_file(), stem.get_file()]))
	var section: GSTAnimationSection = panel.get_node("%AnimationSection")
	var heading: Button = section.get_node("%Heading")
	var selected: CheckBox = section.get_node("%Rows").find_children("*", "CheckBox", true, false)[0]
	var artifacts: Dictionary = {}
	for file: String in [path, stem + "_material.tres", helper]:
		artifacts[file] = FileAccess.get_file_as_bytes(file)
	var fingerprint: String = GSTDocument.compute_fingerprint(doc.stack)
	selected.button_pressed = not selected.button_pressed
	heading.button_pressed = not heading.button_pressed
	await plugin.get_tree().process_frame
	_check("view_stack", fingerprint == GSTDocument.compute_fingerprint(doc.stack))
	var success: String = doc.operation_messages.Export
	doc.operation_messages.erase("Export")
	panel._on_export_pressed()
	panel.hide_export_dialog(false)
	await panel._on_export_file_selected(path)
	_check("view_reexport", doc.operation_messages.get("Export", "") == success)
	for file: String in artifacts:
		_check("view_" + file.get_extension(), not artifacts[file].is_empty() and artifacts[file] == FileAccess.get_file_as_bytes(file))
	heading.button_pressed = not heading.button_pressed
	selected.button_pressed = not selected.button_pressed
	await _fit_helpers(plugin, panel, helper)
	var original: String = FileAccess.get_file_as_string(helper) + "# edited\n"
	_write(helper, original)
	_write(path, FileAccess.get_file_as_string(path) + "// edited\n")
	panel._on_export_pressed()
	panel.hide_export_dialog(false)
	await panel._on_export_file_selected(path)
	_check("shader_prompt", panel.is_overwrite_dialog_visible() and FileAccess.get_file_as_string(helper) == original)
	panel._overwrite_dialog.hide()
	await panel._on_overwrite_confirmed()
	_check("helper_prompt", panel._helper_dialog.visible and FileAccess.get_file_as_string(path).ends_with("// edited\n"))
	panel.reopen_shader_path(path)
	var other: GSTDocument = panel.get_active_document()
	_check("header", other != doc and other.stack.layers[1].animation.phase_offset.source == "object_position")
	panel._helper_dialog.hide()
	panel._helper_dialog.canceled.emit()
	await plugin.get_tree().process_frame
	_check("decline", FileAccess.get_file_as_string(helper) == original and doc.operation_messages.Export.contains("was not written") and not FileAccess.get_file_as_string(path).ends_with("// edited\n"))
	panel._on_export_pressed()
	_check("isolated", option.visible and not option.button_pressed)
	panel.hide_export_dialog()
	panel.activate_document(doc)
	panel._on_export_pressed()
	panel.hide_export_dialog(false)
	await panel._on_export_file_selected(path)
	panel._helper_dialog.hide()
	panel._helper_dialog.confirmed.emit()
	await plugin.get_tree().process_frame
	_check("replace", FileAccess.get_file_as_string(helper) != original and doc.operation_messages.Export.contains("child Node"))
	doc.undo.set_animation(layer.id, "phase_offset", GSTAnimation.defaults(layer, "phase_offset", "manual"))
	panel._on_export_pressed()
	panel.hide_export_dialog(false)
	await panel._on_export_file_selected(path)
	_check("stale", doc.operation_messages.Export.contains("Detach the helper") and doc.operation_messages.Export.contains("Manual inputs") and FileAccess.file_exists(helper))
	var timer_stem: String = stem + "_timer"
	await _timer_export(panel, timer_stem, option)
	# EditorFileSystem queues script reads after update_file.
	for frame: int in range(15):
		await plugin.get_tree().process_frame
	for base: String in [stem, timer_stem]:
		for suffix: String in [".tres", ".gdshader", "_material.tres", "_animation.gd", "_animation.gd.uid", ".gdshader.uid"]:
			if FileAccess.file_exists(base + suffix):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(base + suffix))
	_finish(plugin)


func _fit_helpers(plugin: EditorPlugin, panel: GSTMainPanel, path: String) -> void:
	var doc: GSTDocument = panel.get_active_document()
	doc.undo.set_fit_mode(GSTStack.FitMode.AUTO)
	var root: Node = EditorInterface.get_edited_scene_root()
	var sprites: Array[Sprite2D] = []
	var helpers: Array[Node] = []
	var script: Script = load(path)
	for index: int in range(2):
		var sprite: Sprite2D = Sprite2D.new()
		var image: Image = Image.create(8, 8, false, Image.FORMAT_RGBA8)
		image.fill(Color.TRANSPARENT)
		image.fill_rect(Rect2i(index * 2, 0, 4, 8), Color.WHITE)
		sprite.texture = ImageTexture.create_from_image(image)
		root.add_child(sprite)
		sprite.position = sprite.get_canvas_transform().affine_inverse() * (sprite.get_viewport_rect().get_center() + Vector2(-100 + index * 200, 0))
		sprite.owner = root
		var helper: Node = script.new()
		sprite.add_child(helper)
		helpers.append(helper)
		sprites.append(sprite)
	EditorInterface.get_selection().clear()
	for sprite: Sprite2D in sprites:
		EditorInterface.get_selection().add_node(sprite)
	for frame: int in range(3):
		await plugin.get_tree().process_frame
	panel._on_apply_pressed()
	for frame: int in range(3):
		await plugin.get_tree().process_frame
	var shared: Material = sprites[0].material
	_check("fit_helper_shared", shared != null and sprites[1].material == shared)
	_check("fit_helper_ownership", helpers[0].get_parent() == sprites[0] and helpers[1].get_parent() == sprites[1] and helpers[0].get_script() == script and helpers[1].get_script() == script)
	for helper: Node in helpers:
		helper.call("_ready")
		helper.call("_process", 0.016)
	var first: ShaderMaterial = sprites[0].material as ShaderMaterial
	var second: ShaderMaterial = sprites[1].material as ShaderMaterial
	var key: String = "gst_anim_input_l1_phase_offset"
	_check("fit_helper_materials", first != null and second != null and first != second and first != shared and second != shared)
	_check("fit_helper_overrides", sprites[0].get_instance_shader_parameter(GSTUniformNames.FIT_RECT) == Vector4(0, 0, 0.5, 1) and sprites[1].get_instance_shader_parameter(GSTUniformNames.FIT_RECT) == Vector4(0.25, 0, 0.5, 1))
	_check("fit_helper_inputs", first != null and second != null and first.get_shader_parameter(key) != second.get_shader_parameter(key))
	for sprite: Sprite2D in sprites:
		root.remove_child(sprite)
		sprite.free()
	doc.undo.set_fit_mode(GSTStack.FitMode.OFF)


func _timer_export(panel: GSTMainPanel, stem: String, option: CheckBox) -> void:
	# Selecting the Apply target can switch the editor to 2D. Hidden panels do not advance.
	EditorInterface.set_main_screen_editor("GoShade Turbo")
	await panel.open_recipe("sprite_foil")
	var doc: GSTDocument = panel.get_active_document()
	var clock: GSTLayer = panel.get_stack_list().add_layer_by_entry_id("generative/clock")
	var preview: GSTPreview = panel.get_preview()
	preview._interact.button_pressed = true
	preview._scrub.value = 1.393
	await panel.get_tree().process_frame
	await panel.get_tree().process_frame
	var path: String = stem + ".gdshader"
	panel._on_export_pressed()
	_check("timer_dialog", not option.visible and doc.preview_animation.paused and panel.is_visible_in_tree())
	_check("timer_before_export", is_equal_approx(doc.material.get_shader_parameter("gst_anim_time"), 1.393))
	panel.hide_export_dialog(false)
	await panel._on_export_file_selected(path)
	var material_path: String = stem + "_material.tres"
	_check("timer_files", FileAccess.file_exists(material_path) and not FileAccess.file_exists(stem + "_animation.gd") and not FileAccess.get_file_as_string(material_path).contains("shader_parameter/gst_anim_time"))
	await panel.reopen_shader_path(path)
	var other: GSTDocument = panel.get_active_document()
	_check("timer_reopen", other != doc and GSTStackOps.find_layer(other.stack, clock.id).entry == "generative/clock" and GSTAnimationSection.binding_rows(other.stack).is_empty())
	_check("timer_fresh", preview._toolbar.visible and not other.preview_animation.paused and other.material.get_shader_parameter("gst_anim_time") == 0.0)
	await panel.get_tree().create_timer(0.12).timeout
	_check("timer_running", other.material.get_shader_parameter("gst_anim_time") > 0.0)
	_check("timer_inactive", is_equal_approx(doc.material.get_shader_parameter("gst_anim_time"), 1.393))


func _write(path: String, text: String) -> void:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _check(item: String, ok: bool) -> void:
	print("SMOKE ui_animation_export_%s %s" % [item, "PASS" if ok else "FAIL"])
	if ok:
		_passed += 1
	else:
		_failed += 1


func _finish(plugin: EditorPlugin) -> void:
	print("SMOKE SUMMARY pass=%d fail=%d" % [_passed, _failed])
	plugin.get_tree().quit(1 if _failed > 0 else 0)
