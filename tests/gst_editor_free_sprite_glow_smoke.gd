@tool
extends RefCounted

const EDITS: Dictionary = {
	"glow_color": Color(0.25, 0.5, 1.0, 0.75),
	"radius": 5.0,
	"intensity": 0.88,
	"rim": 0.52,
	"pulse_depth": 0.68,
	"pulse_level": 0.1,
}

var _passed: int = 0
var _failed: int = 0


func run(plugin: EditorPlugin) -> void:
	for frame: int in range(5):
		await plugin.get_tree().process_frame
	EditorInterface.set_main_screen_editor("GoShade Turbo")
	await _exercise(plugin.get_panel())
	print("SMOKE SUMMARY pass=%d fail=%d" % [_passed, _failed])
	plugin.get_tree().quit(1 if _failed > 0 else 0)


func _exercise(panel: GSTMainPanel) -> void:
	for title: String in ["Glow", "Dissolve", "Disintegrate", "Sprite Glow"]:
		var button: Button = panel.get_start_recipe_button(title.to_snake_case())
		var count: int = 0
		if button != null:
			for sibling: Node in button.get_parent().get_children():
				if sibling is Button and sibling.text == title:
					count += 1
		if not _check(title, count == 1 and button.text == title and not button.disabled):
			return
	panel.get_start_recipe_button("sprite_glow").pressed.emit()
	await panel.get_tree().process_frame
	var doc: GSTDocument = panel.get_active_document()
	if not _check("open", doc.recipe_name == "sprite_glow" and doc.stack.layers.size() == 2 and panel.get_current_path().is_empty()):
		return
	var layer: GSTLayer = doc.stack.layers[1]
	var column: GSTInspectorColumn = panel.get_inspector_column()
	column.set_section_states({})
	panel.get_stack_list().select_layer(layer.id)
	panel.set_narrow_tab(1)
	await panel.get_tree().process_frame
	for key: String in EDITS:
		var field: EditorProperty = column.find_editor_property(StringName(key), layer)
		if not _check(key, field != null and not field.is_read_only()):
			return
		field.emit_changed(StringName(key), EDITS[key])
		await panel.get_tree().process_frame
	var expose: Button = column.get_expose_button("pulse_level")
	var toggle: Button = null
	if expose != null:
		toggle = expose.get_parent().get_child(-1) as Button
	if not _check("animate", toggle != null and toggle.text == "Animate"):
		return
	toggle.button_pressed = true
	await panel.get_tree().process_frame
	var speed: EditorProperty = null
	for editor: EditorProperty in column.get_parameter_inspector().find_children("*", "EditorProperty", true, false):
		if editor.get_edited_property() == &"speed" and editor.is_visible_in_tree():
			speed = editor
	if not _check("frequency", speed != null and not speed.is_read_only() and layer.animation.pulse_level.speed == 0.5):
		return
	speed.emit_changed(&"speed", 1.25)
	await panel.get_tree().process_frame
	if not _check("edited", _edited(doc.stack)):
		return
	var stem: String = "user://sprite_glow_%d" % Time.get_ticks_usec()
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
	var material: ShaderMaterial = ResourceLoader.load(exported.material_path, "", ResourceLoader.CACHE_MODE_IGNORE)
	_check("material", material != null and material.shader != null and material.shader.code.contains("gst_anim_speed_l1_pulse_level : hint_range(0.0, 4.0) = 1.25;"))
	await panel.reopen_shader_path(stem + ".gdshader")
	_check("header", panel.get_stack() != reopened and panel.get_current_path().is_empty() and _edited(panel.get_stack()))


func _edited(stack: GSTStack) -> bool:
	if stack.layers.size() != 2:
		return false
	var layer: GSTLayer = stack.layers[1]
	var pulse: Dictionary = {"source": "time", "waveform": "pulse", "speed": 1.25, "amount": 1.0, "phase": 0.0, "reverse": false}
	return layer.entry == "filter/sprite_glow" and layer.unit == &"texel" and layer.params == EDITS and layer.animation == {"pulse_level": pulse}


func _check(item: String, ok: bool) -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
	print("SMOKE %s %s" % [item, "PASS" if ok else "FAIL"])
	return ok
