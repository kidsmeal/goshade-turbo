@tool
extends RefCounted

var _passed: int = 0
var _failed: int = 0


func run(plugin: EditorPlugin) -> void:
	for i: int in range(5):
		await plugin.get_tree().process_frame
	var panel: GSTMainPanel = plugin.get_panel() as GSTMainPanel
	EditorInterface.set_main_screen_editor("GoShade Turbo")
	if panel.is_start_screen_visible():
		panel.get_create_empty_button().pressed.emit()
	await plugin.get_tree().process_frame
	if panel.is_picker_open():
		panel.get_picker().cancelled.emit()
	var fit: Node = panel.find_child("FitControls", true, false)
	_check("controls", fit != null)
	if fit == null:
		_finish(plugin)
		return
	var option: OptionButton = fit.get_node("%FitModeOption")
	option.item_selected.emit(GSTStack.FitMode.MANUAL)
	await plugin.get_tree().process_frame
	var doc: GSTDocument = panel.get_active_document()
	var editor: EditorProperty = fit.find_children("*", "EditorProperty", true, false)[0]
	var before: int = doc.undo_redo.get_history_count()
	var desired: Rect2 = Rect2(0.1, 0.1, 0.8, 0.8)
	editor.emit_changed(&"rect", desired)
	_check("rect_action", doc.stack.fit_rect == desired and doc.undo_redo.get_history_count() == before + 1)
	doc.undo_redo.undo()
	_check("undo", doc.stack.fit_rect == Rect2(0, 0, 1, 1))
	doc.undo_redo.redo()
	_check("redo", doc.stack.fit_rect == desired)
	before = doc.undo_redo.get_history_count()
	editor.emit_changed(&"rect", Rect2(0, 0, 2, 1))
	_check("invalid", doc.stack.fit_rect == desired and doc.undo_redo.get_history_count() == before)
	_check("reason", not fit.get_node("%FitReason").text.is_empty())
	doc.undo_redo.undo()
	_check("reason_undo", fit.get_node("%FitReason").text.is_empty())
	editor.emit_changed(&"rect", Rect2(0, 0, 2, 1))
	doc.undo_redo.redo()
	_check("reason_redo", fit.get_node("%FitReason").text.is_empty())
	editor.emit_changed(&"rect", Rect2(0, 0, 2, 1))
	panel.get_undo().set_coord_space(GSTStack.CoordSpace.LOCAL)
	panel.get_undo().set_coord_space(GSTStack.CoordSpace.UV)
	_check("reason_space", fit.get_node("%FitReason").text.is_empty())
	before = doc.undo_redo.get_history_count()
	editor.emit_changed(&"rect", desired)
	_check("noop", doc.undo_redo.get_history_count() == before)
	var spins: Array[Node] = editor.find_children("*", "EditorSpinSlider", true, false)
	_check("native_spins", spins.size() == 4)
	if spins.size() == 4:
		var native: RefCounted = load("res://tests/gst_editor_native_undo_smoke.gd").new()
		for i: int in range(5):
			await plugin.get_tree().process_frame
		await native._drive_real_text_entry(plugin, spins[2], "0.65")
		_check("typing", is_equal_approx(doc.stack.fit_rect.size.x, 0.65) and doc.undo_redo.get_history_count() == before + 1)
		before = doc.undo_redo.get_history_count()
		var spin: Control = spins[2]
		var start: Vector2 = spin.get_global_rect().get_center()
		native._push_mouse(spin, start, MOUSE_BUTTON_LEFT, true)
		await plugin.get_tree().process_frame
		native._push_drag(spin, start + Vector2(-10, 0), Vector2(-10, 0))
		await plugin.get_tree().process_frame
		native._push_drag(spin, start + Vector2(-20, 0), Vector2(-10, 0))
		await plugin.get_tree().process_frame
		native._push_mouse(spin, start + Vector2(-20, 0), MOUSE_BUTTON_LEFT, false)
		for i: int in range(3):
			await plugin.get_tree().process_frame
		_check("drag", doc.undo_redo.get_history_count() == before + 1 and doc.stack.fit_rect.size.x < 0.65)
	var retained: Rect2 = doc.stack.fit_rect
	option.item_selected.emit(GSTStack.FitMode.OFF)
	option.item_selected.emit(GSTStack.FitMode.MANUAL)
	_check("mode_retention", doc.stack.fit_rect == retained)
	panel.get_undo().set_coord_space(GSTStack.CoordSpace.LOCAL)
	_check("space_readonly", option.disabled and editor.is_read_only() and fit.get_node("%FitReason").text == "Fit applies only in uv space.")
	panel.get_undo().set_coord_space(GSTStack.CoordSpace.UV)
	_check("space_retention", doc.stack.fit_rect == retained and not option.disabled)
	var pending: Rect2 = Rect2(0.2, 0.1, 0.5, 0.8)
	editor.emit_changed(&"rect", pending, &"", true)
	var other: GSTDocument = await panel.open_document(GSTStack.new(), "", false)
	_check("rebind", other != doc and other.stack.fit_rect == Rect2(0, 0, 1, 1) and doc.stack.fit_rect == pending)
	await panel.activate_document(doc)
	editor.emit_changed(&"rect", retained, &"", true)
	panel.get_recipes_button().pressed.emit()
	_check("picker", option.disabled and editor.is_read_only() and doc.stack.fit_rect == retained)
	editor.emit_changed(&"rect", pending)
	_check("picker_blocked", doc.stack.fit_rect == retained)
	panel.get_picker().cancelled.emit()
	editor.emit_changed(&"rect", pending, &"", true)
	await panel._apply_keyboard_undo_redo(false)
	_check("pending_undo", doc.stack.fit_rect == retained)
	_finish(plugin)


func _check(item: String, ok: bool) -> void:
	print("SMOKE auto_fit_%s %s" % [item, "PASS" if ok else "FAIL"])
	if ok:
		_passed += 1
	else:
		_failed += 1


func _finish(plugin: EditorPlugin) -> void:
	print("SMOKE SUMMARY pass=%d fail=%d" % [_passed, _failed])
	plugin.get_tree().quit(1 if _failed > 0 else 0)
