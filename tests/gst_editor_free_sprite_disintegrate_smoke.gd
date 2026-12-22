@tool
extends RefCounted

const INPUT: String = "gst_anim_input_l1_progress"

var _passed: int = 0
var _failed: int = 0


func run(plugin: EditorPlugin) -> void:
	for frame: int in range(5):
		await plugin.get_tree().process_frame
	EditorInterface.set_main_screen_editor("GoShade Turbo")
	var panel: GSTMainPanel = plugin.get_panel()
	await _exercise(panel)
	print("SMOKE SUMMARY pass=%d fail=%d" % [_passed, _failed])
	plugin.get_tree().quit(1 if _failed > 0 else 0)


func _exercise(panel: GSTMainPanel) -> void:
	for title: String in ["Disintegrate", "Dissolve"]:
		var button: Button = panel.get_start_recipe_button(title.to_lower())
		var count: int = 0
		if button != null:
			for sibling: Node in button.get_parent().get_children():
				if sibling is Button and sibling.text == title:
					count += 1
		if not _check(title, count == 1 and button.text == title and not button.disabled):
			return
	panel.get_start_recipe_button("disintegrate").pressed.emit()
	await panel.get_tree().process_frame
	var doc: GSTDocument = panel.get_active_document()
	if not _check("open", doc.recipe_name == "disintegrate" and doc.stack.layers.size() == 2 and panel.get_current_path().is_empty()):
		return
	var layer: GSTLayer = doc.stack.layers[1]
	panel.get_stack_list().select_layer(layer.id)
	await panel.get_tree().process_frame
	for key: StringName in [&"spread", &"grain"]:
		var field: EditorProperty = panel.get_inspector_column().find_editor_property(key, layer)
		if not _check(String(key), field != null):
			return
		field.emit_changed(key, 1.5 if key == &"spread" else 0.75)
		await panel.get_tree().process_frame
	_check("edited", _edited(doc.stack))
	var preview: GSTPreview = panel.get_preview()
	preview._interact.button_pressed = true
	await panel.get_tree().process_frame
	if not _check("manual_slider", preview._manual.is_visible_in_tree()):
		return
	var frames: Array[PackedByteArray] = []
	for progress: float in [0.0, 0.5, 1.0, 0.5]:
		preview._manual.value = progress
		await panel.get_tree().process_frame
		await RenderingServer.frame_post_draw
		_check("preview_%s" % progress, doc.material.get_shader_parameter(INPUT) == progress)
		frames.append(preview.get_viewport_image().get_data())
	_check("scrub", frames[0] != frames[1] and frames[1] != frames[2] and frames[0] != frames[2] and frames[1] == frames[3])
	await panel.open_recipe("disintegrate")
	var copy: GSTStack = panel.get_stack()
	_check("independent", copy != doc.stack and copy.layers[1] != layer and copy.layers[1].params.spread == 1.0 and copy.layers[1].params.grain == 1.0 and _edited(doc.stack))
	await panel.activate_document(doc)
	var stem: String = "user://disintegrate_%d" % Time.get_ticks_usec()
	var saved: Dictionary = await panel.save_to_path(stem + ".tres")
	if not _check("save", saved.ok):
		return
	await panel.close_document(doc)
	await panel.open_path(stem + ".tres")
	var reopened: GSTStack = panel.get_stack()
	if not _check("reopen", reopened != doc.stack and panel.get_current_path() == stem + ".tres" and _edited(reopened)):
		return
	var exported: Dictionary = await panel.export_to_path(stem + ".gdshader", false)
	if not _check("export", exported.ok and not FileAccess.file_exists(stem + "_animation.gd")):
		return
	await panel.reopen_shader_path(stem + ".gdshader")
	_check("header", panel.get_stack() != reopened and panel.get_current_path().is_empty() and _edited(panel.get_stack()))
	var material: ShaderMaterial = ResourceLoader.load(exported.material_path, "", ResourceLoader.CACHE_MODE_IGNORE)
	if _check("material", material != null):
		await _standalone(panel, material)


func _edited(stack: GSTStack) -> bool:
	if stack.layers.size() != 2:
		return false
	var layer: GSTLayer = stack.layers[1]
	return layer.entry == "filter/disintegrate" and layer.params == {"spread": 1.5, "grain": 0.75, "progress": 0.0} and layer.animation == {"progress": {"source": "manual", "amount": 1.0}}


func _standalone(panel: GSTMainPanel, material: ShaderMaterial) -> void:
	var viewport: SubViewport = SubViewport.new()
	viewport.size = Vector2i(64, 48)
	viewport.transparent_bg = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	panel.add_child(viewport)
	var source: Image = Image.create(64, 48, false, Image.FORMAT_RGBA8)
	source.fill(Color.WHITE)
	var sprite: Sprite2D = Sprite2D.new()
	sprite.centered = false
	sprite.texture = ImageTexture.create_from_image(source)
	sprite.material = material
	viewport.add_child(sprite)
	for progress: float in [0.0, 0.5, 1.0]:
		material.set_shader_parameter(INPUT, progress)
		await panel.get_tree().process_frame
		await RenderingServer.frame_post_draw
		var image: Image = viewport.get_texture().get_image()
		if progress == 0.0:
			_check("original", image.get_data() == source.get_data())
		elif progress == 1.0:
			_check("transparent", image.get_used_rect().has_area() == false)
		else:
			_check("partial", image.get_used_rect().has_area() and image.detect_alpha() != Image.ALPHA_NONE)
	viewport.queue_free()


func _check(item: String, ok: bool) -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
	print("SMOKE %s %s" % [item, "PASS" if ok else "FAIL"])
	return ok
