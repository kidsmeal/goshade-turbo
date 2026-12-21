@tool
extends RefCounted

var _passed: int = 0
var _failed: int = 0
var _column: GSTInspectorColumn


func run(plugin: EditorPlugin) -> void:
	for i: int in range(5):
		await plugin.get_tree().process_frame
	EditorInterface.open_scene_from_path("res://tests/fixtures/shader_tabs_host.tscn")
	for i: int in range(5):
		await plugin.get_tree().process_frame
	var manager: EditorUndoRedoManager = plugin.get_undo_redo()
	var scene: UndoRedo = manager.get_history_undo_redo(manager.get_object_history_id(EditorInterface.get_edited_scene_root()))
	var count: int = scene.get_history_count()
	EditorInterface.set_main_screen_editor("GoShade Turbo")
	var panel: GSTMainPanel = plugin.get_panel()
	panel.open_recipe("sprite_classic_holographic")
	await plugin.get_tree().process_frame
	_column = panel.get_inspector_column()
	_column.set_section_states({})
	var phase: GSTLayer = panel.get_stack().layers[1]
	panel.get_stack_list().select_layer(phase.id)
	panel.set_narrow_tab(1)
	await plugin.get_tree().process_frame
	var history: UndoRedo = panel.get_watched_history()
	var toggle: Button = _column.get_expose_button("phase_offset").get_parent().get_child(-1) as Button
	_check("after_expose", toggle.text == "Animate")
	toggle.button_pressed = false
	toggle.button_pressed = true
	_check("view_only", not history.has_undo() and _column.find_editor_property(&"animation", phase) == null)
	var speed: EditorProperty = _setting(&"speed")
	if speed == null:
		_check("speed", false)
		_finish(plugin)
		return
	var spin: EditorSpinSlider = speed.find_children("*", "EditorSpinSlider", true, false)[0]
	for value: float in [0.8, 1.4]:
		var before: int = history.get_history_count()
		spin.grabbed.emit()
		spin.value = value - 0.1
		spin.value = value
		_check("live", is_equal_approx(phase.animation.phase_offset.speed, value) and history.get_history_count() == before)
		spin.ungrabbed.emit()
		_check("gesture", history.get_history_count() == before + 1)
	history.undo()
	_check("independent", is_equal_approx(phase.animation.phase_offset.speed, 0.8))
	await plugin.get_tree().process_frame
	_setting(&"speed").emit_changed(&"speed", 2.0, &"", true)
	panel.get_stack_list().select_layer(&"2")
	await plugin.get_tree().process_frame
	_check("pending", history.get_history_count() == 2 and phase.animation.phase_offset.speed == 2.0)
	_check("no_vector_animation", _column.get_expose_button("a").get_parent().get_child(-1) == _column.get_expose_button("a"))
	history.undo()
	_check("pending_undo", is_equal_approx(phase.animation.phase_offset.speed, 0.8))
	var foil: GSTLayer = panel.get_stack().layers[3]
	panel.get_stack_list().select_layer(foil.id)
	await plugin.get_tree().process_frame
	toggle = _column.get_expose_button("foil_intensity").get_parent().get_child(-1)
	toggle.button_pressed = true
	for source: String in GSTAnimation.SOURCES:
		_setting(&"source").emit_changed(&"source", GSTAnimation.SOURCES.find(source) + 1)
		await plugin.get_tree().process_frame
		var binding: Dictionary = foil.animation.foil_intensity
		_check(source, binding == GSTAnimation.defaults(foil, "foil_intensity", source))
		if source == "time":
			_check("pulse", _setting(&"reverse").is_read_only() and _has_text("A pulse is symmetric, so reversing it changes nothing."))
			_setting(&"waveform").emit_changed(&"waveform", 0)
			await plugin.get_tree().process_frame
			_check("loop", not _setting(&"reverse").is_read_only())
		if binding.has("idle"):
			_check("idle_hidden", _setting(&"idle_speed") == null)
			_setting(&"idle").emit_changed(&"idle", true)
			await plugin.get_tree().process_frame
			_check("idle_settings", _setting(&"idle_speed") != null and _setting(&"idle_reverse").is_read_only())
		for key: String in binding:
			_check(source + "_" + key, _setting(StringName(key)) != null)
	var saved: Dictionary = foil.animation.duplicate(true)
	_check("clamp_warning", _has_text("Clamping at the parameter limits flattens part of this motion."))
	var actions: int = history.get_history_count()
	_setting(&"source").emit_changed(&"source", 0)
	_check("off", foil.animation.is_empty() and history.get_history_count() == actions + 1)
	history.undo()
	_check("off_undo", foil.animation == saved)
	panel._on_randomize_pressed()
	_check("randomize", foil.animation == saved and foil.params.has("foil_intensity"))
	await plugin.get_tree().process_frame
	var fixed: GSTLayer = GSTLayer.new()
	fixed.manifest = GSTManifestEntry.new()
	fixed.manifest.params = [{"name": "fixed", "type": "int", "min": 1, "max": 1, "default": 1}]
	var disabled: GSTAnimationControls = GSTAnimationControls.new()
	disabled.setup(_column.find_editor_property(&"foil_intensity", foil), fixed, "fixed", {}, Callable())
	disabled.set_blocked(false)
	_check("zero_span", disabled.toggle.disabled and _has_text("Animation requires a maximum greater than the minimum."))
	await panel.open_recipe("sprite_classic_holographic")
	phase = panel.get_stack().layers[1]
	panel.get_stack_list().select_layer(phase.id)
	await plugin.get_tree().process_frame
	await _preview_checks(panel, phase)
	_check("scene", scene.get_history_count() == count)
	_finish(plugin)


func _preview_checks(panel: GSTMainPanel, phase: GSTLayer) -> void:
	var preview: GSTPreview = panel.get_preview()
	var doc: GSTDocument = panel.get_active_document()
	var fingerprint: String = GSTDocument.compute_fingerprint(doc.stack)
	var image: Texture2D = preview._preview_image
	preview._interact.button_pressed = true
	preview._scrub.value = 0.5
	await panel.get_tree().process_frame
	await panel.get_tree().process_frame
	_check("scrub", preview._pause.button_pressed and doc.material.get_shader_parameter("gst_anim_time") == 0.5)
	_check("before_links", _has_text("Animated base (before links)  0.25"))
	for index: int in range(GSTPreviewPresets.PRESET_NAMES.size()):
		panel._on_preset_selected(index)
		await panel.get_tree().process_frame
		_check("preset_%d" % index, preview._target_node.get_parent() == preview._wrapper and preview.get_current_target_material() == doc.material)
	panel._on_preset_selected(0)
	_check("texture", preview._target_node.texture == image)
	_check("view_fingerprint", fingerprint == GSTDocument.compute_fingerprint(doc.stack) and not doc.undo_redo.has_undo())
	_setting(&"source").emit_changed(&"source", GSTAnimation.SOURCES.find("manual") + 1)
	await panel.get_tree().process_frame
	preview._manual.value = 0.75
	await panel.get_tree().process_frame
	var key: String = GSTUniformNames.animation_uniform(phase.id, "phase_offset", "input")
	_check("manual_live", doc.material.get_shader_parameter(key) == 0.75)
	await panel.open_recipe("sprite_classic_holographic")
	var second: GSTDocument = panel.get_active_document()
	_check("tab_isolation", not preview._interact.button_pressed and not second.preview_animation.paused)
	panel.get_stack_list().select_layer(second.stack.layers[1].id)
	await panel.get_tree().process_frame
	_setting(&"source").emit_changed(&"source", GSTAnimation.SOURCES.find("object_rotation") + 1)
	preview._interact.button_pressed = true
	await panel.get_tree().process_frame
	var center: Vector2 = preview.size / 2
	_drag(preview, preview._handle_center(), center + Vector2.RIGHT * 40)
	await panel.get_tree().process_frame
	_check("rotation_card", is_equal_approx(second.material.get_shader_parameter(key), 0.5))
	_check("first_unchanged", doc.material.get_shader_parameter(key) == 0.75)
	doc.preview_animation.history = {"center": Vector2(-50, -50), "values": {key: -0.8}}
	await panel.activate_document(doc)
	_check("incoming_history_reset", doc.preview_animation.history.is_empty())
	await panel.get_tree().process_frame
	_check("tab_restore", preview._interact.button_pressed and preview._manual.value == 0.75)
	_setting(&"source").emit_changed(&"source", GSTAnimation.SOURCES.find("object_position") + 1)
	await panel.get_tree().process_frame
	_check("source_reset", is_zero_approx(doc.material.get_shader_parameter(key)))
	center = preview.size / 2
	_drag(preview, center, center * Vector2(1.5, 1))
	await panel.get_tree().process_frame
	_check("position_card", is_equal_approx(doc.material.get_shader_parameter(key), 0.5))
	preview._reset.pressed.emit()
	await panel.get_tree().process_frame
	_check("reset", preview._wrapper.position == Vector2.ZERO and is_zero_approx(doc.material.get_shader_parameter(key)))
	doc.undo_redo.undo()
	await panel.get_tree().process_frame
	_check("manual_reset", preview._manual.value == 0)
	doc.undo_redo.undo()
	await panel.get_tree().process_frame
	preview._interact.button_pressed = false


func _drag(preview: GSTPreview, start: Vector2, end: Vector2) -> void:
	var click: InputEventMouseButton = InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = start
	preview._gui_input(click)
	var move: InputEventMouseMotion = InputEventMouseMotion.new()
	move.position = end
	preview._gui_input(move)
	click.pressed = false
	preview._gui_input(click)


func _setting(key: StringName) -> EditorProperty:
	for editor: EditorProperty in _column.get_parameter_inspector().find_children("*", "EditorProperty", true, false):
		if editor.get_edited_property() == key and editor.is_visible_in_tree():
			return editor
	return null


func _has_text(text: String) -> bool:
	for label: Label in _column.find_children("*", "Label", true, false):
		if label.is_visible_in_tree() and label.text == text:
			return true
	return false


func _check(item: String, ok: bool) -> void:
	print("SMOKE ui_animation_%s %s" % [item, "PASS" if ok else "FAIL"])
	if ok:
		_passed += 1
	else:
		_failed += 1


func _finish(plugin: EditorPlugin) -> void:
	print("SMOKE SUMMARY pass=%d fail=%d" % [_passed, _failed])
	plugin.get_tree().quit(1 if _failed > 0 else 0)
