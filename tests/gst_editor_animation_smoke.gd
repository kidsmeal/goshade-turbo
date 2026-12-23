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
	await _inventory_checks(panel)
	await _action_checks(panel)
	await _shared_checks(plugin, panel)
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
	await _timer_checks(panel)
	_check("scene", scene.get_history_count() == count)
	_finish(plugin)


func _checkbox(rows: VBoxContainer, index: int) -> CheckBox:
	return rows.get_child(index).get_child(0).get_child(0)


func _inventory_checks(panel: GSTMainPanel) -> void:
	var section: Control = panel.get_node_or_null("%AnimationSection")
	_check("start_hidden", section != null and not section.visible)
	if section == null:
		return
	await panel.open_recipe("sprite_classic_holographic")
	var recipe: GSTDocument = panel.get_active_document()
	var rows: VBoxContainer = section.get_node("%Rows")
	var heading: Button = section.get_node("%Heading")
	var message: Label = section.get_node("%Message")
	var first: CheckBox = _checkbox(rows, 0)
	_check("first_display", first.button_pressed and heading.text == "Animation (1)" and panel.get_preview()._toolbar.visible)
	var path: String = "user://inventory.tres"
	await panel.save_to_path(path)
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
	var fingerprint: String = GSTDocument.compute_fingerprint(recipe.stack)
	var metadata_before: Dictionary = panel.get_layout_metadata_snapshot()
	heading.button_pressed = false
	first.button_pressed = false
	_check("no_selection", message.is_visible_in_tree() and message.text == "Select parameters to edit them together.")
	heading.button_pressed = true
	var stored: Dictionary = panel.get_layout_metadata_snapshot()
	heading.button_pressed = false
	panel.restore_layout_metadata_snapshot(stored)
	_check("collapse", heading.button_pressed and not rows.is_visible_in_tree() and heading.is_visible_in_tree())
	panel.restore_layout_metadata_snapshot(metadata_before)
	_check("view_state", not bytes.is_empty() and bytes == FileAccess.get_file_as_bytes(path) and not recipe.is_dirty() and not recipe.undo_redo.has_undo() and fingerprint == GSTDocument.compute_fingerprint(recipe.stack))
	var saved: Dictionary = await panel.save_to_path(path)
	_check("view_resave", saved.ok and bytes == FileAccess.get_file_as_bytes(path))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	panel.stack_changed.emit()
	_check("refresh_empty", not _checkbox(rows, 0).button_pressed)
	var doc: GSTDocument = await panel.open_document(GSTStack.new(), "", false)
	var a: GSTLayer = panel.get_stack_list().add_layer_by_entry_id("generative/fbm")
	var b: GSTLayer = panel.get_stack_list().add_layer_by_entry_id("generative/fbm")
	for layer: GSTLayer in [a, b]:
		doc.undo.set_animation(layer.id, "gain", GSTAnimation.defaults(layer, "gain", "manual"))
	doc.undo.set_animation(a.id, "octaves", GSTAnimation.defaults(a, "octaves", "time"))
	_check("order", heading.text == "Animation (3)" and _checkbox(rows, 0).text == "Detail layers" and _checkbox(rows, 1).text == "Fine detail strength")
	var reference: Label = rows.get_child(2).get_child(0).get_child(2)
	_check("duplicate", reference.text == "fbm (l%s)" % b.id and reference.clip_text and reference.text_overrun_behavior == TextServer.OVERRUN_TRIM_ELLIPSIS and reference.tooltip_text == reference.text)
	_checkbox(rows, 2).button_pressed = true
	doc.undo.reorder_layer(b.id, 0)
	first = _checkbox(rows, 0)
	_check("reorder", first.button_pressed and not _checkbox(rows, 2).button_pressed)
	var changed: Dictionary = b.animation.gain.duplicate()
	changed.amount = -0.25
	doc.undo.set_animation(b.id, "gain", changed, true)
	_check("property_in_place", first == _checkbox(rows, 0) and first.button_pressed)
	await panel.activate_document(recipe)
	_check("tab_empty", not _checkbox(rows, 0).button_pressed)
	await panel.activate_document(doc)
	_check("tab_selected", _checkbox(rows, 0).button_pressed)
	doc.undo.set_animation(b.id, "gain", {})
	doc.undo_redo.undo()
	_check("off_pruned", not _checkbox(rows, 0).button_pressed)
	_checkbox(rows, 0).button_pressed = true
	doc.undo.remove_layer(b.id)
	doc.undo_redo.undo()
	_check("delete_pruned", not _checkbox(rows, 0).button_pressed)
	_checkbox(rows, 0).button_pressed = true
	var original: GSTLayer = doc.stack.layers[0]
	var replacement: GSTLayer = GSTLayer.new()
	replacement.id = b.id
	replacement.entry = "generative/hash"
	replacement.coord = GSTCoordBlock.new()
	replacement.manifest = panel.get_library().get_entry(replacement.entry)
	doc.stack.layers[0] = replacement
	panel.stack_changed.emit()
	doc.stack.layers[0] = original
	panel.stack_changed.emit()
	_check("replacement_pruned", not _checkbox(rows, 0).button_pressed)
	_checkbox(rows, 0).button_pressed = true
	await panel.replace_stack(GSTStack.new(), "", false)
	doc.undo_redo.undo()
	_check("stack_reset", not _checkbox(rows, 0).button_pressed)
	doc.undo.set_animation(b.id, "gain", {})
	doc.undo.set_animation(b.id, "gain", changed)
	_checkbox(rows, 0).button_pressed = true
	await panel.activate_document(recipe)
	doc.undo_redo.undo()
	doc.undo_redo.redo()
	await panel.activate_document(doc)
	_check("inactive_undo_pruned", not _checkbox(rows, 0).button_pressed)


func _action_checks(panel: GSTMainPanel) -> void:
	var section: Control = panel.get_node("%AnimationSection")
	var add: Button = section.get_node_or_null("Header/Add")
	_check("add_present", add != null)
	if add == null:
		return
	var doc: GSTDocument = await panel.open_document(GSTStack.new(), "", false)
	var reason: Label = section.get_node("AddReason")
	_check("none_eligible", add.disabled and reason.visible and reason.text == "No layer has a setting that can animate.")
	var a: GSTLayer = panel.get_stack_list().add_layer_by_entry_id("generative/fbm")
	var b: GSTLayer = panel.get_stack_list().add_layer_by_entry_id("generative/fbm")
	var picker: GSTPicker = panel.get_picker()
	var rows: VBoxContainer = section.get_node("%Rows")
	var before: int = doc.undo_redo.get_history_count()
	add.pressed.emit()
	await panel.get_tree().process_frame
	var choices: Array[Dictionary] = picker.get_visible_rows()
	_check("group_order", choices.front().category == "fbm (l%s)" % a.id and choices.back().category == "fbm (l%s)" % b.id)
	picker.set_search_text("FBM (L%s)" % a.id)
	_check("layer_search", picker.get_visible_rows().size() * 2 == choices.size())
	picker.set_search_text("FINE DETAIL")
	_check("param_search", picker.get_visible_rows().size() == 2 and picker.get_node("%Heading").text == "Adds with Time")
	var escape: InputEventKey = InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	picker.get_search_control().gui_input.emit(escape)
	await panel.get_tree().process_frame
	_check("cancel", add.has_focus() and not panel.is_picker_open() and a.animation.is_empty() and doc.undo_redo.get_history_count() == before)
	add.pressed.emit()
	picker.set_search_text("fine detail")
	picker.get_search_control().text_submitted.emit("fine detail")
	_check("add_time", a.animation.get("gain") == GSTAnimation.defaults(a, "gain", "time") and _checkbox(rows, 0).button_pressed and doc.undo_redo.get_history_count() == before + 1)
	var edit: Button = rows.get_child(0).find_child("Edit", true, false)
	var remove: Button = rows.get_child(0).find_child("Remove", true, false)
	section.set_mutations_blocked(true)
	_check("blocked", add.disabled and remove.disabled)
	section.set_mutations_blocked(false)
	add.pressed.emit()
	var time: Variant = doc.material.get_shader_parameter("gst_anim_time")
	await panel.get_tree().process_frame
	await panel.get_tree().process_frame
	_check("picker_preview", panel.get_preview().is_visible_in_tree() and doc.material.get_shader_parameter("gst_anim_time") != time)
	_check("picker_blocked", add.disabled and edit.disabled and remove.disabled)
	picker.set_search_text("fine detail")
	var stale: String = picker.get_visible_rows()[0].value
	b.animation.gain = GSTAnimation.defaults(b, "gain", "manual")
	picker.activate_value(stale)
	var refusal: Label = picker.get_node("%Refusal")
	_check("stale", panel.is_picker_open() and refusal.is_visible_in_tree() and refusal.text == "This setting can no longer animate. Choose another." and b.animation.gain.source == "manual" and doc.undo_redo.get_history_count() == before + 1)
	b.animation.clear()
	picker.cancelled.emit()
	for layer: GSTLayer in [a, b]:
		var binding: Dictionary = GSTAnimation.defaults(layer, "gain", "object_movement")
		binding.mapping = "both"
		binding.sensitivity = -1.0
		binding.smoothing = 0.3 if layer == a else 0.4
		doc.undo.set_animation(layer.id, "gain", binding)
	_checkbox(rows, 1).button_pressed = true
	var original: Dictionary = a.animation.duplicate(true)
	add.pressed.emit()
	_check("shared_source", picker.get_node("%Heading").text == "Adds with Object movement")
	picker.set_search_text("detail layers")
	picker.activate_value(picker.get_visible_rows()[0].value)
	var expected: Dictionary = GSTAnimation.defaults(a, "octaves", "object_movement")
	expected.mapping = "both"
	_check("inherit", a.animation.octaves == expected and a.animation.gain == original.gain and section.get_node("%Selection").text == "Edit together: 3 selected")
	before = doc.undo_redo.get_history_count()
	rows.get_child(0).find_child("Remove", true, false).pressed.emit()
	_check("remove", a.animation == original and b.animation.has("gain") and doc.undo_redo.get_history_count() == before + 1)
	doc.undo_redo.undo()
	_check("remove_undo", a.animation.octaves == expected and not _checkbox(rows, 0).button_pressed)
	var layout: Dictionary = panel.get_layout_metadata_snapshot()
	panel.restore_layout_metadata_snapshot({"main_ratio": 0.05, "narrow_tab": 0, "sections": {"parameters": true}})
	for i: int in range(4):
		await panel.get_tree().process_frame
	rows.get_child(1).find_child("Edit", true, false).pressed.emit()
	for i: int in range(5):
		await panel.get_tree().process_frame
	var column: GSTInspectorColumn = panel.get_inspector_column()
	var controls: GSTAnimationControls = column.get_animation_controls("gain")
	_check("reveal", panel.get_layout_measurements().narrow and panel.get_narrow_tab() == 1 and column.get_edited_object() == a and controls.is_visible_in_tree() and column.get_settings_scroll().get_global_rect().intersects(controls.get_global_rect()))
	panel.restore_layout_metadata_snapshot(layout)
	for layer: GSTLayer in [a, b]:
		for param: Dictionary in layer.manifest.params:
			var binding: Dictionary = GSTAnimation.defaults(layer, param.name, "manual")
			if not binding.is_empty():
				doc.undo.set_animation(layer.id, param.name, binding)
	_check("all_bound", add.disabled and reason.visible and reason.text == "Every setting that can animate already does.")
	var manifest: GSTManifestEntry = b.manifest
	b.manifest = GSTManifestEntry.new()
	b.manifest.params = [{"name": "radius", "type": "float", "min": 0, "max": 0, "default": 0, "texel_min": 0, "texel_max": 8, "texel_default": 1}]
	section.rebuild(doc, panel.get_library())
	_check("zero_hidden", add.disabled)
	b.unit = &"texel"
	section.rebuild(doc, panel.get_library())
	add.pressed.emit()
	_check("texel_visible", picker.get_visible_rows().size() == 1 and picker.get_visible_rows()[0].title == "Radius")
	picker.cancelled.emit()
	b.manifest = manifest
	b.unit = &"uv"
	section.rebuild(doc, panel.get_library())


static func shared(panel: GSTMainPanel, key: StringName) -> EditorProperty:
	for editor: EditorProperty in panel.get_node("%AnimationSection").find_children("*", "EditorProperty", true, false):
		if editor.get_edited_object() is GSTAnimationBatchProxy and editor.get_edited_property() == key:
			return editor
	return null


func _shared_checks(plugin: EditorPlugin, panel: GSTMainPanel) -> void:
	await panel.open_recipe("sprite_classic_holographic")
	var doc: GSTDocument = panel.get_active_document()
	var section: GSTAnimationSection = panel.get_node("%AnimationSection")
	section.set_collapsed(false)
	var rows: VBoxContainer = section.get_node("%Rows")
	var a: GSTLayer = doc.stack.layers[1]
	var b: GSTLayer = doc.stack.layers[3]
	var binding: Dictionary = GSTAnimation.defaults(b, "foil_intensity", "time")
	binding.speed = 1.75
	doc.undo.set_animation(b.id, "foil_intensity", binding)
	var history: UndoRedo = doc.undo_redo
	var before: int = history.get_history_count()
	var original: Dictionary = a.animation.duplicate(true)
	var speed: EditorProperty = shared(panel, &"speed")
	_check("native_shared", speed != null)
	if speed == null:
		return
	_checkbox(rows, 1).button_pressed = true
	shared(panel, &"speed").emit_changed(&"speed", 3.0, &"", true)
	_check("interrupted_live", a.animation.phase_offset.speed == 3.0 and b.animation.foil_intensity.speed == 3.0)
	panel.stack_changed.emit()
	_check("interrupted_restore", a.animation == original and b.animation.foil_intensity == binding and history.get_history_count() == before)
	panel.get_stack_list().select_layer(a.id)
	panel.set_narrow_tab(1)
	_column = panel.get_inspector_column()
	_column.set_section_states({})
	for i: int in range(5):
		await panel.get_tree().process_frame
	speed = shared(panel, &"speed")
	var spin: EditorSpinSlider = speed.find_children("*", "EditorSpinSlider", true, false)[0]
	var mixed: Label = speed.get_parent().get_parent().get_child(1)
	_check("mixed", mixed.visible and mixed.text == "Mixed: values differ." and spin.value == 0.5 and a.animation == original and b.animation.foil_intensity == binding and history.get_history_count() == before)
	_check("ineffective", shared(panel, &"reverse").is_read_only() and shared(panel, &"reverse").get_parent().get_parent().get_child(1).text == GSTAnimationControls.PULSE_REASON)
	var inspector_speed: EditorProperty = _setting(&"speed")
	var inspector_spin: EditorSpinSlider = inspector_speed.find_children("*", "EditorSpinSlider", true, false)[0]
	var native: RefCounted = load("res://tests/gst_editor_native_undo_smoke.gd").new()
	var samples: Array = []
	speed.property_changed.connect(func(_key: StringName, value: Variant, _field: StringName, _changing: bool) -> void:
		samples.append([value, history.get_history_count(), a.animation.phase_offset.speed, b.animation.foil_intensity.speed])
	)
	var values: Array[float] = []
	for i: int in range(2):
		samples.clear()
		section.get_node("%Body").ensure_control_visible(spin)
		await panel.get_tree().process_frame
		await native._drag_spin(plugin, spin)
		values.append(a.animation.phase_offset.speed)
		var live: bool = samples.size() >= 2 and samples.front()[0] != samples.back()[0]
		for sample: Array in samples:
			live = live and sample[1] == before + i and sample[0] == sample[2] and sample[0] == sample[3]
		_check("drag_%d" % i, live and history.get_history_count() == before + i + 1 and inspector_speed == _setting(&"speed") and speed == shared(panel, &"speed") and is_equal_approx(inspector_spin.value, values.back()))
	await native._drive_real_text_entry(plugin, spin, "2.25")
	_check("shared_text", a.animation.phase_offset.speed == 2.25 and b.animation.foil_intensity.speed == 2.25 and history.get_history_count() == before + 3)
	for value: float in [values[1], values[0]]:
		history.undo()
		_check("separate_undo", a.animation.phase_offset.speed == value and b.animation.foil_intensity.speed == value)
	history.undo()
	_check("exact_restore", a.animation == original and b.animation.foil_intensity == binding)
	history.redo()
	_check("exact_redo", a.animation.phase_offset.speed == values[0] and b.animation.foil_intensity.speed == values[0])
	speed = shared(panel, &"speed")
	before = history.get_current_action()
	b.animation.foil_intensity.phase = 2.0
	var reason: String = GSTAnimation.binding_error(b, "foil_intensity", b.animation.foil_intensity)
	speed.emit_changed(&"speed", 3.0, &"", true)
	await panel._finish_pending_edits()
	_check("invalid_batch", speed.get_parent().get_parent().get_child(1).text == reason and a.animation.phase_offset.speed == values[0] and b.animation.foil_intensity.speed == values[0] and history.get_current_action() == before)
	b.animation.foil_intensity.phase = 0.0
	speed.emit_changed(&"speed", 1.0, &"", true)
	await panel._apply_keyboard_undo_redo(false)
	_check("pending_undo_shared", a.animation.phase_offset.speed == values[0] and history.get_current_action() == before)
	var amount: EditorProperty = rows.get_child(0).find_children("*", "EditorProperty", true, false)[0]
	panel.get_recipes_button().pressed.emit()
	_check("native_blocked", shared(panel, &"speed").is_read_only() and amount.is_read_only())
	panel.get_picker().cancelled.emit()
	amount.emit_changed(&"amount", -0.75)
	_check("row_signed", a.animation.phase_offset.amount == -0.75 and b.animation.foil_intensity.amount == binding.amount)
	await panel.get_tree().process_frame
	_setting(&"amount").emit_changed(&"amount", -0.25)
	_check("keep_strength", section.get_node("%Selection").text == "Edit together: 2 selected" and is_equal_approx(amount.find_children("*", "EditorSpinSlider", true, false)[0].value, -0.25))
	_setting(&"speed").emit_changed(&"speed", 2.5)
	_check("override", not _checkbox(rows, 0).button_pressed and _checkbox(rows, 1).button_pressed)
	shared(panel, &"source").emit_changed(&"source", GSTAnimation.SOURCES.find("object_rotation"))
	_checkbox(rows, 0).button_pressed = true
	var source: EditorProperty = shared(panel, &"source")
	var options: OptionButton = source.find_children("*", "OptionButton", true, false)[0]
	_check("mixed_source", source.get_label().contains("Mixed") and options.allow_reselect and options.item_count == GSTAnimation.SOURCES.size() and options.get_item_text(0) == "Time" and shared(panel, &"speed") == null)
	var sensitivity: EditorProperty = rows.get_child(1).find_children("*", "EditorProperty", true, false)[0]
	sensitivity.emit_changed(&"sensitivity", -1.75)
	options.item_selected.emit(0)
	_check("replace_source", a.animation.phase_offset.speed == 2.5 and b.animation.foil_intensity.amount == -1.0)
	before = history.get_current_action()
	shared(panel, &"speed").emit_changed(&"speed", 1.5, &"", true)
	rows.get_child(1).find_child("Remove", true, false).pressed.emit()
	history.undo()
	_check("finish_before_remove", history.get_current_action() == before + 1 and b.animation.foil_intensity.speed == 1.5)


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


func _timer_checks(panel: GSTMainPanel) -> void:
	var preview: GSTPreview = panel.get_preview()
	var section: GSTAnimationSection = panel.get_node("%AnimationSection")
	var heading: Button = section.get_node("%Heading")
	var clock_doc: GSTDocument = await panel.open_document(GSTStack.new(), "", false)
	var clock: GSTLayer = panel.get_stack_list().add_layer_by_entry_id("generative/clock")
	panel.get_stack_list().add_layer_by_entry_id("color/palette")
	await panel.get_tree().process_frame
	_check("clock_transport", preview._toolbar.is_visible_in_tree() and heading.text == "Animation (0)" and clock.animation.is_empty())
	await _playback(panel, "clock", 0.637)
	var doc: GSTDocument = await panel.open_document(GSTStack.new(), "", false)
	# The palette repeats at 1. A binary field would map both endpoints to the same color.
	var phase: GSTLayer = panel.get_stack_list().add_layer_by_entry_id("generative/diagonal_phase")
	panel.get_stack_list().add_layer_by_entry_id("color/palette")
	panel.get_stack_list().select_layer(phase.id)
	await panel.get_tree().process_frame
	_check("static", not preview._toolbar.visible)
	var movement: EditorProperty = _column.find_coord_editor_property(&"scroll")
	_check("movement_control", movement != null and not movement.is_read_only())
	if movement == null:
		return
	movement.emit_changed(&"scroll", Vector2(-0.17, 0))
	_check("scroll_transport", preview._toolbar.visible and heading.text == "Animation (0)" and phase.animation.is_empty())
	await _playback(panel, "scroll", 1.393)
	doc.undo.set_fit_mode(GSTStack.FitMode.MANUAL)
	_check("fit_manual_time", _held(doc, 1.393))
	doc.undo.set_fit_mode(GSTStack.FitMode.AUTO)
	_check("fit_auto_time", _held(doc, 1.393))
	doc.undo.set_fit_mode(GSTStack.FitMode.OFF)
	_check("fit_off_time", _held(doc, 1.393))
	var full: String = doc.material.shader.code
	# Clear the previous value so a missed first write cannot pass on a cached uniform.
	doc.material.set_shader_parameter("gst_anim_time", -1.0)
	panel.get_layer_menu().get_popup().id_pressed.emit(0)
	_check("diagnostic_first", panel.get_preview_layer_id() == phase.id and doc.material.shader.code != full and _held(doc, 1.393))
	await panel.get_tree().process_frame
	doc.material.set_shader_parameter("gst_anim_time", -1.0)
	panel.get_return_to_effect_button().pressed.emit()
	_check("full_first", panel.get_preview_layer_id() == &"" and doc.material.shader.code == full and _held(doc, 1.393))
	clock_doc.material.set_shader_parameter("gst_anim_time", -1.0)
	panel.get_tab_bar().current_tab = panel.get_tab_index(clock_doc)
	_check("clock_tab", preview._pause.button_pressed and _held(clock_doc, 0.637))
	doc.material.set_shader_parameter("gst_anim_time", -1.0)
	panel.get_tab_bar().current_tab = panel.get_tab_index(doc)
	_check("scroll_tab", preview._pause.button_pressed and _held(doc, 1.393))
	await panel.get_tree().process_frame
	_column.find_coord_editor_property(&"scroll").emit_changed(&"scroll", Vector2.ZERO)
	_check("zero_edit", not preview._toolbar.visible and not doc.preview_animation.paused and doc.preview_animation.seconds == 0.0)
	doc.undo_redo.undo()
	_check("zero_undo", preview._toolbar.visible and phase.coord.scroll.x < 0 and doc.material.get_shader_parameter("gst_anim_time") == 0.0)
	doc.undo_redo.redo()
	_check("zero_redo", not preview._toolbar.visible and phase.coord.scroll == Vector2.ZERO and not doc.preview_animation.uses_time)


func _held(doc: GSTDocument, seconds: float) -> bool:
	var value: Variant = doc.material.get_shader_parameter("gst_anim_time")
	return doc.preview_animation.paused and value != null and is_equal_approx(value, seconds)


func _playback(panel: GSTMainPanel, source: String, seconds: float) -> void:
	var doc: GSTDocument = panel.get_active_document()
	var preview: GSTPreview = panel.get_preview()
	preview._interact.button_pressed = true
	_check(source + "_controls", preview._pause.is_visible_in_tree() and preview._scrub.is_visible_in_tree())
	preview._pause.button_pressed = true
	var stopped: float = doc.preview_animation.seconds
	await panel.get_tree().create_timer(0.12).timeout
	_check(source + "_pause", preview._pause.text == "Resume" and _held(doc, stopped))
	preview._interact.button_pressed = false
	_check(source + "_pause_interact_off", preview._pause.is_visible_in_tree() and preview._pause.button_pressed and preview._scrub.is_visible_in_tree() and preview._time.is_visible_in_tree() and _held(doc, stopped))
	preview._pause.button_pressed = false
	_check(source + "_resume_interact_off", not preview._pause.visible and not preview._scrub.visible and not preview._time.visible)
	preview._interact.button_pressed = true
	preview._pause.button_pressed = true
	var warning: bool = false
	for label: Label in preview._toolbar.find_children("*", "Label", true, false):
		warning = warning or label.text.contains("keep running on engine time")
	_check(source + "_warning_removed", not warning)
	preview._scrub.value = seconds
	await panel.get_tree().process_frame
	await panel.get_tree().process_frame
	_check(source + "_scrub", _held(doc, seconds))
	var paused: Image = preview.get_viewport_image()
	await panel.get_tree().create_timer(0.12).timeout
	_check(source + "_held_pixels", paused.get_data() == preview.get_viewport_image().get_data())
	preview._pause.button_pressed = false
	await panel.get_tree().create_timer(0.12).timeout
	_check(source + "_resume", preview._pause.text == "Pause" and doc.material.get_shader_parameter("gst_anim_time") > seconds)
	_check(source + "_resumed_pixels", paused.get_data() != preview.get_viewport_image().get_data())
	preview._scrub.value = seconds
	await panel.get_tree().process_frame
	await panel.get_tree().process_frame
	_check(source + "_restore", _held(doc, seconds) and paused.get_data() == preview.get_viewport_image().get_data())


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
