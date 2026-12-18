@tool
extends RefCounted

## Exposed param names (decision 43, B6 mockup), driven through the inspector
## column's Expose toggle and Name field. Stack, bottom to top: color/fill,
## generative/fbm, color/gradient_map (t from that fbm), generative/fbm, plus a
## source/image for the non-exposable row. Each change registers one history
## entry; a refused name changes neither the stack nor the history. With a
## display, saves the Parameters row in its four mockup states next to
## GST_UI_SCREENSHOT_PATH, or DEFAULT_SCREENSHOT_PATH when it is unset.

const DEFAULT_SCREENSHOT_PATH: String = "res://.godot/exposed-names.png"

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
	var stack_list: GSTStackList = panel.get_stack_list()

	var fill: GSTLayer = stack_list.add_layer_by_entry_id("color/fill")
	var lower_fbm: GSTLayer = stack_list.add_layer_by_entry_id("generative/fbm")
	var gradient: GSTLayer = stack_list.add_layer_by_entry_id("color/gradient_map")
	var top_fbm: GSTLayer = stack_list.add_layer_by_entry_id("generative/fbm")
	var image: GSTLayer = stack_list.add_layer_by_entry_id("source/image")
	await plugin.get_tree().process_frame
	var setup_ok: bool = fill != null and lower_fbm != null and gradient != null and top_fbm != null and image != null
	_check("setup", setup_ok, "fill=%s lower_fbm=%s gradient=%s top_fbm=%s image=%s" % [fill, lower_fbm, gradient, top_fbm, image])
	if not setup_ok:
		_finish(plugin)
		return

	await _run_toggle_gate(plugin, panel, gradient, image, top_fbm)
	await _run_default_state(plugin, panel, top_fbm)
	await _run_expose(plugin, panel, top_fbm)
	await _run_rename(plugin, panel, top_fbm)
	await _run_refused(plugin, panel, top_fbm)
	await _run_escape(plugin, panel, top_fbm)
	await _run_fallback_name(plugin, panel, lower_fbm, top_fbm)
	await _run_linked_exposed(plugin, panel, gradient, top_fbm)
	await _run_color_row(plugin, panel, gradient)
	await _run_toggle_off(plugin, panel, top_fbm)
	await _run_undo_chain(plugin, panel, top_fbm)
	_finish(plugin)


## The Expose toggle sits on float, int and color rows; a texture row has none.
func _run_toggle_gate(plugin: EditorPlugin, panel: GSTMainPanel, gradient: GSTLayer, image: GSTLayer, top_fbm: GSTLayer) -> void:
	var inspector: GSTInspectorColumn = panel.get_inspector_column()
	await _select(plugin, panel, top_fbm)
	var gain: Button = inspector.get_expose_button("gain")
	var octaves: Button = inspector.get_expose_button("octaves")
	var gain_row: EditorProperty = inspector.find_editor_property(&"gain", top_fbm)
	var link_then_expose: bool = gain != null and gain_row != null and gain.get_parent() == gain_row.get_parent() and gain.get_index() > inspector.get_link_button("gain").get_index()
	_check("expose_on_float_int", gain != null and octaves != null and gain.toggle_mode and link_then_expose, "gain=%s octaves=%s toggle=%s after_link=%s" % [gain != null, octaves != null, gain != null and gain.toggle_mode, link_then_expose])
	await _select(plugin, panel, gradient)
	var color_a: Button = inspector.get_expose_button("color_a")
	var color_row: EditorProperty = inspector.find_editor_property(&"color_a", gradient)
	_check("expose_on_color", color_a != null and color_row != null and color_a.get_parent() == color_row.get_parent() and inspector.get_link_button("color_a") == null, "expose=%s link=%s" % [color_a != null, inspector.get_link_button("color_a") != null])
	await _select(plugin, panel, image)
	_check("expose_absent_on_texture", inspector.get_expose_button("image") == null, "expose on texture row=%s" % [inspector.get_expose_button("image") != null])


func _run_default_state(plugin: EditorPlugin, panel: GSTMainPanel, top_fbm: GSTLayer) -> void:
	var inspector: GSTInspectorColumn = panel.get_inspector_column()
	await _select(plugin, panel, top_fbm)
	var button: Button = inspector.get_expose_button("gain")
	var field: LineEdit = inspector.get_exposed_name_field("gain")
	var default_uniform: String = GSTUniformNames.param_uniform(top_fbm.id, "fbm", "gain")
	var tooltip: String = button.tooltip_text if button != null else ""
	_check("default_state", button != null and not button.button_pressed and (field == null or not field.is_visible_in_tree()), "pressed=%s field_visible=%s" % [button != null and button.button_pressed, field != null and field.is_visible_in_tree()])
	_check("expose_tooltip", tooltip == "Uniform: `%s`. Give it a name game code can read." % default_uniform, "tooltip='%s'" % tooltip)
	await _save_row(plugin, panel, top_fbm, "default")


## Toggle on prefills the param name; one history entry; the preview declares it.
func _run_expose(plugin: EditorPlugin, panel: GSTMainPanel, top_fbm: GSTLayer) -> void:
	var inspector: GSTInspectorColumn = panel.get_inspector_column()
	var history: UndoRedo = panel.get_watched_history()
	var count: int = history.get_history_count()
	_toggle(inspector.get_expose_button("gain"))
	await _settle(plugin)
	var button: Button = inspector.get_expose_button("gain")
	var field: LineEdit = inspector.get_exposed_name_field("gain")
	var stored: String = String(top_fbm.exposed.get("gain", ""))
	_check("expose_prefills_param_name", stored == "fbm_gain" and field != null and field.is_visible_in_tree() and field.text == "fbm_gain" and button.button_pressed and history.get_history_count() == count + 1, "stored='%s' field='%s' pressed=%s history=%d->%d" % [stored, field.text if field != null else "<none>", button.button_pressed, count, history.get_history_count()])
	_check("expose_shader_compiles", _shader_compiled(panel), "preview shader uniforms=%d" % panel.get_shader_material().shader.get_shader_uniform_list().size())
	_check("expose_shader", panel.get_shader_material().shader.code.contains("uniform float fbm_gain"), "shader declares gain=%s" % [panel.get_shader_material().shader.code.contains("uniform float fbm_gain")])
	_check("expose_tooltip_names_exposed", button.tooltip_text == "Uniform: `fbm_gain`. Give it a name game code can read.", "tooltip='%s'" % button.tooltip_text)
	await _save_row(plugin, panel, top_fbm, "exposed")


## Enter commits a new name as one entry; the preview recompiles under it.
func _run_rename(plugin: EditorPlugin, panel: GSTMainPanel, top_fbm: GSTLayer) -> void:
	var inspector: GSTInspectorColumn = panel.get_inspector_column()
	var history: UndoRedo = panel.get_watched_history()
	var count: int = history.get_history_count()
	var field: LineEdit = inspector.get_exposed_name_field("gain")
	field.text = "cloud_gain"
	field.text_submitted.emit("cloud_gain")
	await _settle(plugin)
	var code: String = panel.get_shader_material().shader.code
	_check("rename_enter_shader_compiles", _shader_compiled(panel), "preview shader uniforms=%d" % panel.get_shader_material().shader.get_shader_uniform_list().size())
	_check("rename_enter", String(top_fbm.exposed.get("gain", "")) == "cloud_gain" and history.get_history_count() == count + 1 and code.contains("uniform float cloud_gain") and not code.contains("uniform float fbm_gain"), "stored='%s' history=%d->%d declared=%s" % [top_fbm.exposed.get("gain", ""), count, history.get_history_count(), code.contains("uniform float cloud_gain")])

	field = inspector.get_exposed_name_field("gain")
	count = history.get_history_count()
	field.text = "cloud_gain_2"
	field.focus_exited.emit()
	await _settle(plugin)
	_check("rename_focus_exit", String(top_fbm.exposed.get("gain", "")) == "cloud_gain_2" and history.get_history_count() == count + 1, "stored='%s' history=%d->%d" % [top_fbm.exposed.get("gain", ""), count, history.get_history_count()])

	field = inspector.get_exposed_name_field("gain")
	count = history.get_history_count()
	field.text = "cloud_gain"
	field.text_submitted.emit("cloud_gain")
	await _settle(plugin)
	_check("rename_back", String(top_fbm.exposed.get("gain", "")) == "cloud_gain" and history.get_history_count() == count + 1, "stored='%s'" % top_fbm.exposed.get("gain", ""))


## A refused name keeps the typed text, shows the B6 reason below the field and
## changes neither the stored name nor the history.
func _run_refused(plugin: EditorPlugin, panel: GSTMainPanel, top_fbm: GSTLayer) -> void:
	var inspector: GSTInspectorColumn = panel.get_inspector_column()
	var history: UndoRedo = panel.get_watched_history()
	var count: int = history.get_history_count()
	var fingerprint: String = GSTDocument.compute_fingerprint(panel.get_stack())
	var field: LineEdit = inspector.get_exposed_name_field("gain")
	field.text = "l5"
	field.text_submitted.emit("l5")
	await _settle(plugin)
	field = inspector.get_exposed_name_field("gain")
	var label: Label = inspector.get_exposed_refusal_label("gain")
	var reason: String = "\"l5\" is reserved: names starting with l<digits> are layer uniforms."
	var below: bool = label != null and field != null and label.get_parent() == field.get_parent().get_parent() and label.get_index() > field.get_parent().get_index()
	_check("refused_label", label != null and label.visible and label.text == reason and below, "label='%s' below=%s" % [label.text if label != null else "<none>", below])
	_check("refused_keeps_typed_text", field != null and field.text == "l5", "field='%s'" % [field.text if field != null else "<none>"])
	_check("refused_changes_nothing", String(top_fbm.exposed.get("gain", "")) == "cloud_gain" and history.get_history_count() == count and GSTDocument.compute_fingerprint(panel.get_stack()) == fingerprint, "stored='%s' history=%d->%d" % [top_fbm.exposed.get("gain", ""), count, history.get_history_count()])
	await _save_row(plugin, panel, top_fbm, "refused")


## Esc restores the stored name and clears the refusal; nothing registers.
func _run_escape(plugin: EditorPlugin, panel: GSTMainPanel, top_fbm: GSTLayer) -> void:
	var inspector: GSTInspectorColumn = panel.get_inspector_column()
	var history: UndoRedo = panel.get_watched_history()
	var count: int = history.get_history_count()
	var field: LineEdit = inspector.get_exposed_name_field("gain")
	var escape: InputEventKey = InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	field.gui_input.emit(escape)
	await _settle(plugin)
	field = inspector.get_exposed_name_field("gain")
	var label: Label = inspector.get_exposed_refusal_label("gain")
	_check("escape_restores", field != null and field.text == "cloud_gain" and label != null and not label.visible and history.get_history_count() == count, "field='%s' label_visible=%s history=%d->%d" % [field.text if field != null else "<none>", label != null and label.visible, count, history.get_history_count()])


## Toggling on a param whose prefill another param already holds falls back to
## _2: the top fbm holds "fbm_gain" first to force the collision.
func _run_fallback_name(plugin: EditorPlugin, panel: GSTMainPanel, lower_fbm: GSTLayer, top_fbm: GSTLayer) -> void:
	var inspector: GSTInspectorColumn = panel.get_inspector_column()
	var history: UndoRedo = panel.get_watched_history()
	await _select(plugin, panel, top_fbm)
	var field: LineEdit = inspector.get_exposed_name_field("gain")
	field.text = "fbm_gain"
	field.text_submitted.emit("fbm_gain")
	await _settle(plugin)
	await _select(plugin, panel, lower_fbm)
	var count: int = history.get_history_count()
	_toggle(inspector.get_expose_button("gain"))
	await _settle(plugin)
	var stored: String = String(lower_fbm.exposed.get("gain", ""))
	_check("fallback_suffix", stored == "fbm_gain_2" and history.get_history_count() == count + 1, "stored='%s' history=%d->%d" % [stored, count, history.get_history_count()])
	_toggle(inspector.get_expose_button("octaves"))
	await _settle(plugin)
	history.undo()
	history.undo()
	await _settle(plugin)
	_check("fallback_undo", lower_fbm.exposed.is_empty(), "exposed=%s" % [lower_fbm.exposed])
	await _select(plugin, panel, top_fbm)
	field = inspector.get_exposed_name_field("gain")
	field.text = "cloud_gain"
	field.text_submitted.emit("cloud_gain")
	await _settle(plugin)


## Linked + exposed: the Name line sits between the slider and the amount line,
## and the amount slider tooltip names <exposed>_amount.
func _run_linked_exposed(plugin: EditorPlugin, panel: GSTMainPanel, gradient: GSTLayer, top_fbm: GSTLayer) -> void:
	var inspector: GSTInspectorColumn = panel.get_inspector_column()
	var picker: GSTPicker = panel.get_picker()
	await _select(plugin, panel, top_fbm)
	inspector.get_link_button("gain").pressed.emit()
	await plugin.get_tree().process_frame
	picker.activate_value(String(gradient.id))
	await _settle(plugin)
	var amount_editor: EditorProperty = inspector.get_link_amount_property("gain")
	var field: LineEdit = inspector.get_exposed_name_field("gain")
	var tooltip: String = amount_editor.get_tooltip_text() if amount_editor != null else ""
	var order_ok: bool = false
	if amount_editor != null and field != null:
		var row: Node = inspector.find_editor_property(&"gain", top_fbm).get_parent().get_parent()
		var name_block: Node = field.get_parent().get_parent()
		var amount_row: Node = amount_editor.get_parent().get_parent()
		order_ok = name_block.get_parent() == row and amount_row.get_parent() == row and name_block.get_index() < amount_row.get_index()
	_check("linked_amount_tooltip", amount_editor != null and tooltip.contains("`cloud_gain_amount`"), "tooltip='%s'" % tooltip)
	_check("linked_name_above_amount", order_ok, "name above amount=%s" % order_ok)
	var amount_uniform: String = "cloud_gain_amount"
	_check("linked_shader_compiles", _shader_compiled(panel), "preview shader uniforms=%d" % panel.get_shader_material().shader.get_shader_uniform_list().size())
	_check("linked_shader_amount_uniform", panel.get_shader_material().shader.code.contains("uniform float %s" % amount_uniform), "declared=%s" % [panel.get_shader_material().shader.code.contains("uniform float %s" % amount_uniform)])
	await _save_row(plugin, panel, top_fbm, "linked_exposed")


## A color row carries Expose without Link.
func _run_color_row(plugin: EditorPlugin, panel: GSTMainPanel, gradient: GSTLayer) -> void:
	var inspector: GSTInspectorColumn = panel.get_inspector_column()
	var history: UndoRedo = panel.get_watched_history()
	await _select(plugin, panel, gradient)
	var count: int = history.get_history_count()
	_toggle(inspector.get_expose_button("color_a"))
	await _settle(plugin)
	var field: LineEdit = inspector.get_exposed_name_field("color_a")
	_check("color_expose", String(gradient.exposed.get("color_a", "")) == "gradient_map_color_a" and field != null and field.text == "gradient_map_color_a" and history.get_history_count() == count + 1, "stored='%s' history=%d->%d" % [gradient.exposed.get("color_a", ""), count, history.get_history_count()])
	_check("color_shader_compiles", _shader_compiled(panel), "preview shader uniforms=%d" % panel.get_shader_material().shader.get_shader_uniform_list().size())
	await _save_row(plugin, panel, gradient, "color_row", "color_a")


## Toggle off removes the name line and the entry in one entry.
func _run_toggle_off(plugin: EditorPlugin, panel: GSTMainPanel, top_fbm: GSTLayer) -> void:
	var inspector: GSTInspectorColumn = panel.get_inspector_column()
	var history: UndoRedo = panel.get_watched_history()
	await _select(plugin, panel, top_fbm)
	var count: int = history.get_history_count()
	_toggle(inspector.get_expose_button("gain"))
	await _settle(plugin)
	var field: LineEdit = inspector.get_exposed_name_field("gain")
	var gone: bool = field == null or not field.is_visible_in_tree()
	_check("toggle_off", not top_fbm.exposed.has("gain") and gone and not inspector.get_expose_button("gain").button_pressed and history.get_history_count() == count + 1, "exposed=%s field_gone=%s history=%d->%d" % [top_fbm.exposed, gone, count, history.get_history_count()])


## Undo reverts the toggle-off, then the link-time and rename names, back to
## the unexposed layer; the row follows each step.
func _run_undo_chain(plugin: EditorPlugin, panel: GSTMainPanel, top_fbm: GSTLayer) -> void:
	var inspector: GSTInspectorColumn = panel.get_inspector_column()
	var history: UndoRedo = panel.get_watched_history()
	history.undo()
	await _settle(plugin)
	var field: LineEdit = inspector.get_exposed_name_field("gain")
	_check("undo_toggle_off", String(top_fbm.exposed.get("gain", "")) == "cloud_gain" and field != null and field.text == "cloud_gain", "stored='%s' field='%s'" % [top_fbm.exposed.get("gain", ""), field.text if field != null else "<none>"])
	while history.has_undo() and top_fbm.exposed.has("gain"):
		history.undo()
	await _settle(plugin)
	var button: Button = inspector.get_expose_button("gain")
	field = inspector.get_exposed_name_field("gain")
	_check("undo_all_unexposes", top_fbm.exposed.is_empty() and button != null and not button.button_pressed and (field == null or not field.is_visible_in_tree()), "exposed=%s pressed=%s" % [top_fbm.exposed, button != null and button.button_pressed])
	_check("undo_shader_id_name", not panel.get_shader_material().shader.code.contains("cloud_gain"), "cloud_gain gone=%s" % [not panel.get_shader_material().shader.code.contains("cloud_gain")])


func _select(plugin: EditorPlugin, panel: GSTMainPanel, layer: GSTLayer) -> void:
	panel.get_stack_list().select_layer(layer.id)
	panel.set_narrow_tab(1)
	for i: int in range(3):
		await plugin.get_tree().process_frame


## A failed compile leaves the shader's uniform list empty; this stack always
## declares uniforms.
func _shader_compiled(panel: GSTMainPanel) -> bool:
	return panel.get_shader_material().shader.get_shader_uniform_list().size() > 0


func _toggle(button: Button) -> void:
	button.button_pressed = not button.button_pressed


func _settle(plugin: EditorPlugin) -> void:
	for i: int in range(3):
		await plugin.get_tree().process_frame


func _save_row(plugin: EditorPlugin, panel: GSTMainPanel, layer: GSTLayer, state: String, param_name: String = "gain") -> void:
	if DisplayServer.get_name() == "headless":
		return
	var path: String = OS.get_environment("GST_UI_SCREENSHOT_PATH")
	if path.is_empty():
		path = ProjectSettings.globalize_path(DEFAULT_SCREENSHOT_PATH)
	var inspector: GSTInspectorColumn = panel.get_inspector_column()
	var editor: EditorProperty = inspector.find_editor_property(StringName(param_name), layer)
	if editor != null:
		inspector.get_settings_scroll().ensure_control_visible(editor)
	for i: int in range(3):
		await plugin.get_tree().process_frame
	var error: Error = plugin.get_tree().root.get_texture().get_image().save_png("%s-%s.png" % [path.get_basename(), state])
	_check("screenshot_%s" % state, error == OK, "path='%s-%s.png' error=%d" % [path.get_basename(), state, error])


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
