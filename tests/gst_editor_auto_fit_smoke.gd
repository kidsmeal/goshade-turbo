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
	EditorInterface.open_scene_from_path("res://tests/fixtures/shader_tabs_host.tscn")
	for i: int in range(5):
		await plugin.get_tree().process_frame
	EditorInterface.set_main_screen_editor("GoShade Turbo")
	var selected_button: Button = panel.find_child("UseSelectedSprite", true, false) as Button
	_check("selected_button", selected_button != null)
	if selected_button != null:
		var selection: EditorSelection = EditorInterface.get_selection()
		selection.clear()
		_check("selection_empty", selected_button.disabled)
		var sprite: Sprite2D = Sprite2D.new()
		var image: Image = Image.create(8, 8, false, Image.FORMAT_RGBA8)
		image.fill(Color.TRANSPARENT)
		image.set_pixel(2, 3, Color.WHITE)
		sprite.texture = ImageTexture.create_from_image(image)
		var host: Node = EditorInterface.get_edited_scene_root()
		host.add_child(sprite)
		sprite.owner = host
		selection.add_node(sprite)
		for i: int in range(3):
			await plugin.get_tree().process_frame
		_check("selection_sprite", not selected_button.disabled)
		var screenshot: String = OS.get_environment("GST_UI_SCREENSHOT_PATH")
		if not screenshot.is_empty():
			_check("screenshot", plugin.get_tree().root.get_texture().get_image().save_png(screenshot) == OK)
		var controls: Control = selected_button.get_parent()
		_check("button_layout", selected_button.size.x >= selected_button.get_combined_minimum_size().x and controls.get_global_rect().encloses(selected_button.get_global_rect()))
		var doc_for_fit: GSTDocument = panel.get_active_document()
		var read_count: Array[int] = [0]
		doc_for_fit.preview_fit_seam["read"] = func(texture: Texture2D) -> Image:
			read_count[0] += 1
			return texture.get_image()
		var before_history: int = doc_for_fit.undo_redo.get_history_count()
		selected_button.pressed.emit()
		panel.get_undo().set_fit_mode(GSTStack.FitMode.MANUAL)
		panel.get_undo().set_fit_mode(GSTStack.FitMode.AUTO)
		var rect: Vector4 = doc_for_fit.preview_fit_auto.get("rect", Vector4.ZERO)
		_check("auto_union", rect == Vector4(0.25, 0.375, 0.125, 0.125))
		_check("current_frame", panel._preview._preview_image == sprite.texture)
		_check("selection_immutable", sprite.material == null and sprite.texture.get_size() == Vector2(8, 8) and doc_for_fit.undo_redo.get_history_count() == before_history + 2)
		var reads: int = read_count[0]
		panel._preview._on_target_resized()
		panel._resync_material()
		_check("cached_resize", read_count[0] == reads)
		panel.get_undo().set_fit_rect(Rect2(0.1, 0.1, 0.8, 0.8))
		_check("cached_slider", read_count[0] == reads)
		panel.get_stack_list().add_layer_by_entry_id("generative/clock")
		var start_seconds: float = doc_for_fit.preview_animation.seconds
		for i: int in range(5):
			await plugin.get_tree().process_frame
		_check("cached_playback", doc_for_fit.preview_animation.seconds > start_seconds and read_count[0] == reads)
		var target: Control = panel._preview._target_node
		var size: Vector2 = target.size
		var drawn: float = minf(size.x, size.y)
		var expected_frame: Vector4 = Vector4((size.x - drawn) / 2.0, (size.y - drawn) / 2.0, drawn, drawn)
		_check("drawn_frame", target.get_instance_shader_parameter(GSTUniformNames.FIT_FRAME) == expected_frame)
		panel._on_preset_selected(1)
		panel._on_preset_selected(0)
		_check("preset_restore", panel._preview._target_node.get_instance_shader_parameter(GSTUniformNames.FIT_RECT) == rect)
		panel.get_undo().set_fit_mode(GSTStack.FitMode.OFF)
		selection.clear()
		for i: int in range(3):
			await plugin.get_tree().process_frame
		host.remove_child(sprite)
		sprite.free()
		var animated: AnimatedSprite2D = AnimatedSprite2D.new()
		var backing_image: Image = Image.create(16, 6, false, Image.FORMAT_RGBA8)
		backing_image.fill(Color.TRANSPARENT)
		backing_image.set_pixel(1, 2, Color.WHITE)
		backing_image.set_pixel(13, 4, Color.WHITE)
		var backing: Texture2D = ImageTexture.create_from_image(backing_image)
		var first_atlas: AtlasTexture = AtlasTexture.new()
		first_atlas.atlas = backing
		first_atlas.region = Rect2(0, 0, 6, 6)
		first_atlas.margin = Rect2(1, 1, 2, 2)
		var second_atlas: AtlasTexture = AtlasTexture.new()
		second_atlas.atlas = backing
		second_atlas.region = Rect2(8, 0, 6, 6)
		second_atlas.margin = Rect2(1, 1, 2, 2)
		var frames: SpriteFrames = SpriteFrames.new()
		frames.add_frame("default", first_atlas)
		frames.add_frame("default", second_atlas)
		animated.sprite_frames = frames
		animated.frame = 1
		host.add_child(animated)
		animated.owner = host
		selection.add_node(animated)
		for i: int in range(3):
			await plugin.get_tree().process_frame
		selected_button.pressed.emit()
		panel.get_undo().set_fit_mode(GSTStack.FitMode.AUTO)
		_check("animated_current_frame", panel._preview._preview_image == frames.get_frame_texture("default", 1))
		_check("animated_union", doc_for_fit.preview_fit_auto.get("rect") == Vector4(0.25, 0.375, 0.625, 0.375))
		selection.clear()
		var grid: Sprite2D = Sprite2D.new()
		grid.texture = first_atlas
		grid.hframes = 2
		grid.frame = 1
		host.add_child(grid)
		grid.owner = host
		selection.add_node(grid)
		for i: int in range(3):
			await plugin.get_tree().process_frame
		selected_button.pressed.emit()
		var current_atlas: AtlasTexture = panel._preview._preview_image as AtlasTexture
		_check("atlas_grid_frame", current_atlas != null and current_atlas.atlas == backing and current_atlas.region == Rect2(3, 0, 3, 6) and current_atlas.margin == Rect2(0, 1, 1, 2))
		selection.clear()
		for i: int in range(3):
			await plugin.get_tree().process_frame
		host.remove_child(animated)
		animated.free()
		host.remove_child(grid)
		grid.free()
		panel.get_undo().set_fit_mode(GSTStack.FitMode.OFF)
		panel.get_undo().set_fit_rect(Rect2(0, 0, 1, 1))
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
	_check("rebind", other != doc and other.stack.fit_rect == Rect2(0, 0, 1, 1) and doc.stack.fit_rect == pending and doc.preview_fit_input == null and other.preview_fit_input == null)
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
