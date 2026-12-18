@tool
extends RefCounted

## V0_3 decision 44 in the editor: an old source/texture or source/screen layer
## (coord == null, opened from sandbox/stacks) shows identity coord rows and a
## warp row; a gesture that changes nothing leaves the block null; one edit
## stores a block as one undo action, recompiles the preview with the block, and
## undo returns the block to null with the document fingerprint unchanged.

const REF_STACKS: Dictionary = {
	"source/texture": "res://sandbox/stacks/ref_source_texture.tres",
	"source/screen": "res://sandbox/stacks/ref_source_screen.tres",
}

var _pass_count: int = 0
var _fail_count: int = 0


func run(plugin: EditorPlugin) -> void:
	for i: int in range(5):
		await plugin.get_tree().process_frame
	var panel: GSTMainPanel = plugin.get_panel() as GSTMainPanel
	_check("panel", panel != null, "panel present=%s" % [panel != null])
	if panel == null:
		_finish(plugin)
		return
	EditorInterface.set_main_screen_editor("GoShade Turbo")
	await plugin.get_tree().process_frame
	panel.get_create_empty_button().pressed.emit()
	await plugin.get_tree().process_frame
	panel.get_picker().cancelled.emit()
	await plugin.get_tree().process_frame

	for entry_id: String in REF_STACKS:
		await _run_source(plugin, panel, entry_id, REF_STACKS[entry_id])
	_finish(plugin)


func _run_source(plugin: EditorPlugin, panel: GSTMainPanel, entry_id: String, path: String) -> void:
	await panel.open_path(path)
	for i: int in range(3):
		await plugin.get_tree().process_frame
	var stack: GSTStack = panel.get_stack()
	var layer: GSTLayer = stack.layers[0] if stack != null and not stack.layers.is_empty() else null
	_check("%s_opened" % entry_id, layer != null and layer.entry == entry_id and layer.coord == null, "layer=%s entry=%s coord=%s" % [layer, layer.entry if layer != null else "", layer.coord if layer != null else null])
	if layer == null:
		return
	panel.get_stack_list().select_layer(layer.id)
	panel.set_narrow_tab(1)
	for i: int in range(4):
		await plugin.get_tree().process_frame
	var inspector: GSTInspectorColumn = panel.get_inspector_column()
	var history: UndoRedo = panel.get_watched_history()
	var before: String = GSTDocument.compute_fingerprint(stack)

	var scale_row: EditorProperty = inspector.find_coord_editor_property(&"scale")
	var offset_row: EditorProperty = inspector.find_coord_editor_property(&"offset")
	var rotation_row: EditorProperty = inspector.find_coord_editor_property(&"rotation")
	var scroll_row: EditorProperty = inspector.find_coord_editor_property(&"scroll")
	var identity_ok: bool = scale_row != null and offset_row != null and rotation_row != null and scroll_row != null and scale_row.is_visible_in_tree()
	var shown: GSTCoordBlock = scale_row.get_edited_object() as GSTCoordBlock if scale_row != null else null
	identity_ok = identity_ok and shown != null and shown.scale == Vector2.ONE and shown.offset == Vector2.ZERO and is_zero_approx(shown.rotation) and shown.scroll == Vector2.ZERO
	_check("%s_identity_rows" % entry_id, identity_ok and layer.coord == null, "rows=%s/%s/%s/%s shown_scale=%s coord_still_null=%s" % [scale_row != null, offset_row != null, rotation_row != null, scroll_row != null, shown.scale if shown != null else Vector2.ZERO, layer.coord == null])
	var warp_x: Button = inspector.get_warp_button("x")
	var warp_y: Button = inspector.get_warp_button("y")
	_check("%s_warp_rows" % entry_id, warp_x != null and warp_y != null and not warp_x.disabled and not warp_y.disabled, "warp_x=%s warp_y=%s" % [warp_x != null, warp_y != null])

	var actions: int = history.get_history_count()
	var spin: EditorSpinSlider = _spin(rotation_row)
	if spin == null:
		_check("%s_noop_gesture" % entry_id, false, "rotation row has no EditorSpinSlider")
		return
	spin.grabbed.emit()
	await plugin.get_tree().process_frame
	spin.ungrabbed.emit()
	for i: int in range(3):
		await plugin.get_tree().process_frame
	_check("%s_noop_gesture" % entry_id, layer.coord == null and history.get_history_count() == actions and GSTDocument.compute_fingerprint(stack) == before, "coord_null=%s actions=%d->%d fingerprint_same=%s" % [layer.coord == null, actions, history.get_history_count(), GSTDocument.compute_fingerprint(stack) == before])
	_check("%s_noop_preview" % entry_id, not _preview_code(panel).contains("coord%s" % layer.id), "preview still samples without a coord local")

	rotation_row = inspector.find_coord_editor_property(&"rotation")
	spin = _spin(rotation_row)
	spin.grabbed.emit()
	rotation_row.emit_changed(&"rotation", 0.5, &"", true)
	for i: int in range(3):
		await plugin.get_tree().process_frame
	var rotation_uniform: Variant = panel.get_shader_material().get_shader_parameter(GSTUniformNames.coord_rotation(layer.id))
	_check("%s_drag_previews" % entry_id, layer.coord != null and rotation_uniform is float and is_equal_approx(float(rotation_uniform), 0.5) and history.get_history_count() == actions, "coord=%s uniform=%s actions=%d->%d" % [layer.coord != null, rotation_uniform, actions, history.get_history_count()])
	spin.ungrabbed.emit()
	for i: int in range(3):
		await plugin.get_tree().process_frame
	_check("%s_drag_one_action" % entry_id, layer.coord != null and is_equal_approx(layer.coord.rotation, 0.5) and history.get_history_count() == actions + 1, "coord=%s rotation=%s actions=%d->%d" % [layer.coord != null, layer.coord.rotation if layer.coord != null else 0.0, actions, history.get_history_count()])
	_check("%s_preview_has_block" % entry_id, _preview_code(panel).contains("coord%s" % layer.id), "preview shader declares coord%s" % layer.id)
	history.undo()
	for i: int in range(3):
		await plugin.get_tree().process_frame
	_check("%s_undo_null" % entry_id, layer.coord == null and GSTDocument.compute_fingerprint(stack) == before and not _preview_code(panel).contains("coord%s" % layer.id), "coord_null=%s fingerprint_same=%s" % [layer.coord == null, GSTDocument.compute_fingerprint(stack) == before])
	var rows_after_undo: EditorProperty = inspector.find_coord_editor_property(&"rotation")
	_check("%s_undo_rows_identity" % entry_id, rows_after_undo != null and is_zero_approx(float((rows_after_undo.get_edited_object() as GSTCoordBlock).rotation)), "rows rebound to identity after undo")

	var offset_target: Vector2 = Vector2(0.2, -0.3)
	inspector.find_coord_editor_property(&"offset").emit_changed(&"offset", offset_target)
	for i: int in range(3):
		await plugin.get_tree().process_frame
	var offset_uniform: Variant = panel.get_shader_material().get_shader_parameter(GSTUniformNames.coord_offset(layer.id))
	_check("%s_typed_edit" % entry_id, layer.coord != null and layer.coord.offset.is_equal_approx(offset_target) and offset_uniform is Vector2 and (offset_uniform as Vector2).is_equal_approx(offset_target) and history.get_history_count() == actions + 1, "coord=%s offset=%s uniform=%s actions=%d->%d" % [layer.coord != null, layer.coord.offset if layer.coord != null else Vector2.ZERO, offset_uniform, actions, history.get_history_count()])
	history.undo()
	for i: int in range(3):
		await plugin.get_tree().process_frame
	_check("%s_typed_undo" % entry_id, layer.coord == null and GSTDocument.compute_fingerprint(stack) == before, "coord_null=%s fingerprint_same=%s" % [layer.coord == null, GSTDocument.compute_fingerprint(stack) == before])
	history.redo()
	for i: int in range(3):
		await plugin.get_tree().process_frame
	_check("%s_typed_redo" % entry_id, layer.coord != null and layer.coord.offset.is_equal_approx(offset_target), "coord=%s" % [layer.coord != null])


func _spin(property: EditorProperty) -> EditorSpinSlider:
	if property == null:
		return null
	for node: Node in property.find_children("*", "EditorSpinSlider", true, false):
		return node as EditorSpinSlider
	return null


func _preview_code(panel: GSTMainPanel) -> String:
	var material: ShaderMaterial = panel.get_shader_material()
	return material.shader.code if material != null and material.shader != null else ""


func _check(item: String, ok: bool, detail: String) -> void:
	if ok:
		_pass_count += 1
		print("SMOKE %s PASS %s" % [item, detail])
	else:
		_fail_count += 1
		print("SMOKE %s FAIL %s" % [item, detail])


func _finish(plugin: EditorPlugin) -> void:
	print("SMOKE SUMMARY pass=%d fail=%d" % [_pass_count, _fail_count])
	plugin.get_tree().quit(1 if _fail_count > 0 else 0)
