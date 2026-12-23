@tool
class_name GSTInspectorColumn
extends VBoxContainer

## Selected-layer controls. Manifest params and coordinates use standalone
## native property rows; input, distortion and param link references route
## through GSTUndo via picker buttons.
##
## Each row is built with EditorInspector.instantiate_property_editor (a
## static factory, independent of any EditorInspector container). This column
## owns gesture tracking for each row's EditorSpinSlider descendants
## (grabbed/ungrabbed/value_focus_entered/value_focus_exited) and the
## `changing` fallback for controls with no such descendants (native color
## popups), and finishes each completed gesture through
## GSTUndo.commit_property_change, the only path a native edit reaches the
## stack.

signal edit_refused(reason: String)
signal animation_overridden(target: GSTAnimationProxy)
signal chooser_requested(purpose: String, layer_id: StringName, slot_name: String, initiator: Control)
signal section_state_changed(states: Dictionary)
## Forwards a ui_undo/ui_redo shortcut received while a native color popup
## holds focus: a focused popup's key events do not reach gst_main_panel.gd's
## root-viewport _input(). Emitted by _on_color_popup_window_input
## (embedded-subwindow configuration, e.g. single_window_mode) or
## _on_color_popup_field_gui_input (the popup's focused LineEdit, the path
## taken with single_window_mode at its default). gst_main_panel.gd connects
## this to _apply_keyboard_undo_redo.
signal color_popup_undo_redo_requested(redo: bool)

var _scroll: ScrollContainer = null
var _sections: VBoxContainer = null
var _parameter_rows_box: VBoxContainer = null
var _coord_rows_box: VBoxContainer = null
var _inputs_box: VBoxContainer = null
var _warp_box: VBoxContainer = null
var _slot_picker: GSTPicker = null
var _input_buttons: Dictionary = {}
var _warp_buttons: Dictionary = {}
var _section_buttons: Dictionary = {}
var _section_contents: Dictionary = {}

var _stack: GSTStack = null
var _library: GSTLibrary = null
var _undo: GSTUndo = null
var _layer: GSTLayer = null
var _mutations_blocked: bool = false
var _refusals: Dictionary = {}
## key (see _row_key) -> {"editor": EditorProperty, "target": Object,
## "property": StringName, "state": Dictionary}. Rebuilt wholesale on every
## edit(); a row's state never survives its own rebuild.
var _property_rows: Dictionary = {}
## param name -> Button / Label / EditorProperty for the param link controls
## of the edited layer (decisions 29, 30). Rebuilt with the parameter rows.
var _link_buttons: Dictionary = {}
var _link_refusal_labels: Dictionary = {}
var _unlink_buttons: Dictionary = {}
var _link_amount_editors: Dictionary = {}
## param name -> Button / VBoxContainer / LineEdit / Label for the exposed-name
## controls of the edited layer (decision 43): the Expose toggle on the slider
## line, the block under it (Name line and refusal label), the name field, the
## refusal label. Rebuilt with the parameter rows.
var _expose_buttons: Dictionary = {}
var _animation_controls: Dictionary = {}
var _animation_expanded: Dictionary = {}
var _exposed_blocks: Dictionary = {}
var _exposed_name_fields: Dictionary = {}
var _exposed_refusal_labels: Dictionary = {}
## _refusal_key(layer, param, "expose") -> the refused text the Name field
## keeps while its refusal shows, also across a row rebuild.
var _exposed_drafts: Dictionary = {}
## param name -> refusal Label under a texture param's native Texture2D row
## (decision 27). Rebuilt with the parameter rows.
var _texture_refusal_labels: Dictionary = {}
## Identity block the coord rows bind to for a source/texture or source/screen
## layer stored with a null block (V0_3 decision 44), and that layer. It joins
## the layer when a gesture begins, so the preview follows the drag, and leaves
## it again when the gesture changes nothing. The first committed edit routes
## through GSTUndo.commit_null_block_edit, which stores it for good.
var _detached_coord: GSTCoordBlock = null
var _detached_layer: GSTLayer = null

## Shown beside a texture row when an assigned texture has no file of its own
## (owner decision open, recommendation applied 2026-10-11).
const TEXTURE_NO_PATH_REASON: String = "This texture is not saved as its own file. Save it to a file first; the stack stores the texture by its file path."


func _ready() -> void:
	_scroll = ScrollContainer.new()
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_scroll)
	_sections = VBoxContainer.new()
	_sections.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sections.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_scroll.add_child(_sections)

	var inputs: Dictionary = _build_section("inputs", "Inputs")
	_inputs_box = inputs["content"] as VBoxContainer

	var parameters: Dictionary = _build_section("parameters", "Parameters")
	_parameter_rows_box = VBoxContainer.new()
	_parameter_rows_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	(parameters["content"] as VBoxContainer).add_child(_parameter_rows_box)

	var position: Dictionary = _build_section("position", "Position and movement")
	var position_content: VBoxContainer = position["content"] as VBoxContainer
	_coord_rows_box = VBoxContainer.new()
	_coord_rows_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	position_content.add_child(_coord_rows_box)
	_warp_box = VBoxContainer.new()
	_warp_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	position_content.add_child(_warp_box)


func _build_section(key: String, title: String) -> Dictionary:
	var section: VBoxContainer = VBoxContainer.new()
	section.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	section.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_sections.add_child(section)
	var heading: Button = Button.new()
	heading.text = title
	heading.flat = true
	heading.toggle_mode = true
	heading.alignment = HORIZONTAL_ALIGNMENT_LEFT
	section.add_child(heading)
	var separator: HSeparator = HSeparator.new()
	section.add_child(separator)
	var content: VBoxContainer = VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	section.add_child(content)
	heading.toggled.connect(_on_section_toggled.bind(key, content, heading))
	_section_buttons[key] = heading
	_section_contents[key] = content
	return {"section": section, "content": content}


func _on_section_toggled(collapsed: bool, key: String, content: VBoxContainer, heading: Button) -> void:
	content.visible = not collapsed
	heading.tooltip_text = "Expand %s" % heading.text if collapsed else "Collapse %s" % heading.text
	section_state_changed.emit(get_section_states())


func get_section_states() -> Dictionary:
	var states: Dictionary = {}
	for key: Variant in _section_buttons:
		states[key] = (_section_buttons[key] as Button).button_pressed
	return states


func set_section_states(states: Dictionary) -> void:
	for key: Variant in _section_buttons:
		var collapsed: bool = bool(states.get(key, false))
		var button: Button = _section_buttons[key] as Button
		button.set_pressed_no_signal(collapsed)
		(_section_contents[key] as VBoxContainer).visible = not collapsed


func setup(stack: GSTStack, library: GSTLibrary, undo: GSTUndo) -> void:
	_stack = stack
	_library = library
	_undo = undo
	clear_refusals()


## Points the inspector at layer_id's GSTLayer. An empty id clears the
## column. Finishes any pending native gesture and closes an open native
## color popup on the previous layer before rebinding, so no pending edit is
## stranded on a row about to be freed.
func edit(layer_id: StringName) -> void:
	await finish_pending_edits()
	var next: GSTLayer = GSTStackOps.find_layer(_stack, layer_id)
	if _layer != next:
		_animation_expanded = {}
	_layer = next
	_prune_refusals()
	if _layer != null:
		_layer.manifest = _library.get_entry(_layer.entry)
	_rebuild_parameter_rows()
	_rebuild_coord_rows()
	_rebuild_slots()
	_schedule_rows_layout_update(_parameter_rows_box)
	_schedule_rows_layout_update(_coord_rows_box)
	_schedule_context_update()


func get_animation_controls(param: String) -> GSTAnimationControls:
	return _animation_controls.get(param)


## Expands the parameter's animation settings and scrolls them into view.
func reveal_animation(param: String) -> void:
	var controls: GSTAnimationControls = _animation_controls.get(param)
	if controls == null or _mutations_blocked:
		return
	_section_buttons.parameters.button_pressed = false
	controls.toggle.button_pressed = true
	# Wait for queued rows from the previous edit to leave the scroll layout.
	await get_tree().process_frame
	await get_tree().process_frame
	if is_instance_valid(controls) and _animation_controls.get(param) == controls and controls.is_visible_in_tree() and not _mutations_blocked:
		_scroll.ensure_control_visible(controls.get_child(0))


## Before rebind, Save/Save As, shutdown save, or undo/redo: finishes any
## active numeric gesture and closes any open native color popup, so the
## pending value reaches its original target before the caller continues.
## Flushes pending numeric text first: Godot evaluates a typed
## EditorSpinSlider value only on its internal LineEdit's focus exit, so
## state["final"] can omit a typed value never submitted; releasing that
## focus delivers it through the row's value_focus_exited path before the
## commit loop reads state["final"].
func finish_pending_edits() -> void:
	for entry: Variant in _property_rows.values().duplicate():
		if bool((entry["state"] as Dictionary)["active"]):
			_flush_pending_row_text(entry)
	# An active color-popup row is left to _force_close_color_popups: its
	# final value is only known once the popup's own close handler has run
	# (deferred), so committing from state["final"] mid-interaction would race
	# that handler's restore-then-conditional-commit write.
	var active_keys: Array = []
	for key: String in _property_rows.keys():
		var state: Dictionary = _property_rows[key]["state"]
		if bool(state["active"]) and String(state["boundary"]) != "color_popup":
			active_keys.append(key)
	for key: String in active_keys:
		var entry: Variant = _property_rows.get(key)
		if entry == null:
			continue
		var state: Dictionary = entry["state"]
		if bool(state["active"]):
			_commit_row(key, state["original"], state["final"], bool(state["original_present"]), String(state.get("original_missing_path", "")))
	await _force_close_color_popups()


## Releases focus of a row's numeric text-entry LineEdit, if focused, so
## Godot commits its typed value synchronously (via value_focus_exited)
## instead of leaving it pending. No-op when no such control is focused.
## suppress_live_edit brackets release_focus(): on a color-popup row this can
## make Godot re-parse and re-emit its current color through the hex field's
## 8-bit text even when nothing was typed, but the same release_focus() also
## delivers a genuine pending edit; _on_color_live_changed tells the two apart
## by comparing hex buckets, not by this flag alone.
func _flush_pending_row_text(entry: Dictionary) -> void:
	var editor: EditorProperty = entry["editor"] as EditorProperty
	if editor == null or not is_instance_valid(editor):
		return
	var line_edit: LineEdit = find_focused_line_edit(editor)
	if line_edit == null:
		return
	var state: Dictionary = entry["state"]
	state["suppress_live_edit"] = true
	line_edit.release_focus()
	state["suppress_live_edit"] = false


## Return the focused LineEdit in the node subtree, if present.
static func find_focused_line_edit(node: Node) -> LineEdit:
	if node is LineEdit and (node as LineEdit).has_focus():
		return node as LineEdit
	for child: Node in node.get_children():
		var found: LineEdit = find_focused_line_edit(child)
		if found != null:
			return found
	return null


## Force-finishes every row whose native color popup is open or whose close
## has been triggered but has not yet delivered its final value: closing the
## popup here only starts that delivery, since EditorPropertyColor connects
## its own close handler CONNECT_DEFERRED. Waits for each row's gesture state
## to clear (set by _finish_color_popup, driven by popup_closed) before
## returning, so a caller awaiting this is never handed back a pending native
## color edit still in flight.
func _force_close_color_popups() -> void:
	for key: String in _property_rows.keys().duplicate():
		var entry: Variant = _property_rows.get(key)
		if entry == null:
			continue
		var state: Dictionary = entry["state"]
		if not bool(state["active"]) or String(state["boundary"]) != "color_popup":
			continue
		var editor: EditorProperty = entry["editor"] as EditorProperty
		var button: ColorPickerButton = _find_color_button(editor) if editor != null and is_instance_valid(editor) else null
		if button != null and is_instance_valid(button) and button.get_popup().visible:
			var picker: ColorPicker = button.get_picker()
			var focused: Control = picker.get_viewport().gui_get_focus_owner()
			# Same suppress_live_edit bracketing and same-bucket distinction
			# as _flush_pending_row_text, for both forced-close writes.
			state["suppress_live_edit"] = true
			if focused is LineEdit and picker.is_ancestor_of(focused):
				focused.release_focus()
				await get_tree().process_frame
			if is_instance_valid(button) and button.get_popup().visible:
				button.get_popup().hide()
			state["suppress_live_edit"] = false
		await _await_row_inactive(state)


## Bounded wait for state["active"] to clear: the deferred handler that
## clears it (_finish_color_popup, via commit) runs on a later idle-frame
## flush, not synchronously with hide(); measured under 10 frames.
func _await_row_inactive(state: Dictionary) -> void:
	var attempts: int = 0
	while bool(state["active"]) and attempts < 10:
		attempts += 1
		await get_tree().process_frame


## True if focus is inside a currently open native color popup this column
## owns. Used by gst_main_panel.gd's keyboard Undo/Redo scoping: a Popup's
## Window sits outside this column's Control ancestry.
func owns_popup_focus(focus: Control) -> bool:
	if focus == null:
		return false
	for entry: Dictionary in _property_rows.values():
		var button: ColorPickerButton = _find_color_button(entry["editor"] as Node)
		if button != null and button.get_popup().visible and button.get_popup().is_ancestor_of(focus):
			return true
	return false


static func _find_color_button(node: Node) -> ColorPickerButton:
	if node is ColorPickerButton:
		return node as ColorPickerButton
	for child: Node in node.get_children():
		var found: ColorPickerButton = _find_color_button(child)
		if found != null:
			return found
	return null


## Manifest params (get_param_schema-backed dynamic properties). Skips
## anything the layer's _validate_property hid from the editor.
func _rebuild_parameter_rows() -> void:
	_clear_rows(_parameter_rows_box)
	_link_buttons.clear()
	_link_refusal_labels.clear()
	_unlink_buttons.clear()
	_link_amount_editors.clear()
	_expose_buttons.clear()
	_animation_controls.clear()
	_exposed_blocks.clear()
	_exposed_name_fields.clear()
	_exposed_refusal_labels.clear()
	_texture_refusal_labels.clear()
	if _layer == null:
		return
	for property: Dictionary in _layer.get_property_list():
		if int(property.get("usage", 0)) & PROPERTY_USAGE_EDITOR == 0:
			continue
		var property_name: StringName = StringName(property["name"])
		var metadata: Dictionary = _layer.get_param_schema(property_name)
		if metadata.is_empty():
			continue
		var editor: EditorProperty = _build_property_row(_parameter_rows_box, "param", _layer, property, String(metadata["label"]), String(metadata["description"]))
		if editor == null:
			continue
		var param_type: String = String(metadata.get("type", ""))
		if param_type in GSTStackOps.LINKABLE_PARAM_TYPES:
			_add_link_controls(editor, String(property_name), String(metadata["label"]))
		elif GSTManifestEntry.is_texture_param(metadata):
			var refusal: Label = _build_refusal_label(_layer.id, String(property_name), "texture")
			(editor.get_parent().get_parent() as VBoxContainer).add_child(refusal)
			_texture_refusal_labels[String(property_name)] = refusal
		if param_type in GSTStackOps.EXPOSABLE_PARAM_TYPES:
			_add_expose_controls(editor, String(property_name), String(metadata["label"]))
		if param_type in ["float", "int"] and (metadata.has_all(["min", "max", "default"]) or (_layer.unit == &"texel" and GSTManifestEntry.has_texel_range(metadata))):
			var controls: GSTAnimationControls = GSTAnimationControls.new()
			controls.setup(editor, _layer, String(property_name), _animation_expanded, _build_property_row)
			controls.set_blocked(_mutations_blocked)
			_animation_controls[String(property_name)] = controls


## Reason a texture cannot be assigned to a texture param, or "" when it can.
## A texture with no file of its own (empty resource_path: unsaved or created
## in the picker; or a "::" sub-resource path inside a scene or resource) has
## no path for the header json to store (decision 27). Null clears the param
## and is always allowed.
static func texture_refusal_reason(value: Variant) -> String:
	if not (value is Texture2D):
		return ""
	var path: String = (value as Texture2D).resource_path
	if path.is_empty() or path.contains("::"):
		return TEXTURE_NO_PATH_REASON
	return ""


## Link button beside a float or int param's slider (decision 30), its
## refusal label, and for a linked param the second line: the target's name
## as the label of a native amount slider, then an unlink button. The base
## slider above stays live; linking and unlinking never write layer.params.
func _add_link_controls(editor: EditorProperty, param_name: String, param_label: String) -> void:
	var line: HBoxContainer = editor.get_parent() as HBoxContainer
	var row: VBoxContainer = line.get_parent() as VBoxContainer
	var captured_layer_id: StringName = _layer.id
	var link_button: Button = Button.new()
	link_button.text = "Link"
	link_button.tooltip_text = "Drive %s with a layer below this one." % param_label
	link_button.disabled = _mutations_blocked
	link_button.pressed.connect(_on_link_pressed.bind(captured_layer_id, param_name, link_button))
	line.add_child(link_button)
	_link_buttons[param_name] = link_button
	var refusal: Label = _build_refusal_label(captured_layer_id, param_name, "link")
	row.add_child(refusal)
	_link_refusal_labels[param_name] = refusal

	var link: Variant = _layer.param_links.get(param_name, null)
	if not (link is Dictionary):
		return
	var target_text: String = _link_target_text(StringName((link as Dictionary).get("target", &"")))
	var proxy: GSTLinkAmountProxy = GSTLinkAmountProxy.new(_layer, param_name)
	var amount_description: String = "How strongly %s moves %s. 0 leaves the slider value unchanged; negative values invert." % [target_text, param_label]
	if _layer.exposed.has(param_name):
		amount_description += " Uniform: `%s`." % GSTUniformNames.layer_param_amount_uniform(_layer, _layer_function_name(), param_name)
	var amount_editor: EditorProperty = _build_property_row(row, "link_amount", proxy, proxy.get_property_info(), target_text, amount_description)
	if amount_editor == null:
		return
	_link_amount_editors[param_name] = amount_editor
	var unlink_button: Button = Button.new()
	unlink_button.text = "Unlink"
	unlink_button.tooltip_text = "Remove the link. %s keeps its slider value." % param_label
	unlink_button.disabled = _mutations_blocked
	unlink_button.pressed.connect(_on_unlink_pressed.bind(captured_layer_id, param_name))
	(amount_editor.get_parent() as HBoxContainer).add_child(unlink_button)
	_unlink_buttons[param_name] = unlink_button


func _layer_function_name() -> String:
	var entry: GSTManifestEntry = _library.get_entry(_layer.entry)
	return entry.function if entry != null else _layer.entry


## Expose toggle at the end of a float, int, color or vec3 param's slider line
## (decision 43, B6 mockup) and, directly under that line, the block holding
## the Name line (shown while the param is exposed) and its refusal label.
## Toggling on prefills `<function>_<param>`, then `_2`, `_3`, ... when refused.
func _add_expose_controls(editor: EditorProperty, param_name: String, param_label: String) -> void:
	var line: HBoxContainer = editor.get_parent() as HBoxContainer
	var row: VBoxContainer = line.get_parent() as VBoxContainer
	var captured_layer_id: StringName = _layer.id
	var is_exposed: bool = _layer.exposed.has(param_name)
	var toggle: Button = Button.new()
	toggle.text = "Expose"
	toggle.toggle_mode = true
	toggle.set_pressed_no_signal(is_exposed)
	toggle.tooltip_text = "Uniform: `%s`. Give it a name game code can read." % GSTUniformNames.layer_param_uniform(_layer, _layer_function_name(), param_name)
	toggle.disabled = _mutations_blocked
	toggle.toggled.connect(_on_expose_toggled.bind(captured_layer_id, param_name, toggle))
	line.add_child(toggle)
	_expose_buttons[param_name] = toggle

	var block: VBoxContainer = VBoxContainer.new()
	block.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var name_line: HBoxContainer = HBoxContainer.new()
	name_line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var name_label: Label = Label.new()
	name_label.text = "Name"
	name_line.add_child(name_label)
	var field: LineEdit = LineEdit.new()
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.editable = not _mutations_blocked
	field.tooltip_text = "Name of the %s uniform. Enter or leaving the field applies it; Esc restores the stored name." % param_label
	var refusal: Label = _build_refusal_label(captured_layer_id, param_name, "expose")
	var draft_key: String = _refusal_key(captured_layer_id, param_name, "expose")
	if refusal.visible and _exposed_drafts.has(draft_key):
		field.text = String(_exposed_drafts[draft_key])
	else:
		field.text = String(_layer.exposed.get(param_name, ""))
	field.text_submitted.connect(_on_exposed_name_submitted.bind(captured_layer_id, param_name, field))
	field.focus_exited.connect(_on_exposed_name_focus_exited.bind(captured_layer_id, param_name, field))
	field.gui_input.connect(_on_exposed_name_gui_input.bind(captured_layer_id, param_name, field))
	name_line.add_child(field)
	name_line.visible = is_exposed
	block.add_child(name_line)
	block.add_child(refusal)
	block.visible = is_exposed or refusal.visible
	row.add_child(block)
	row.move_child(block, line.get_index() + 1)
	_exposed_blocks[param_name] = block
	_exposed_name_fields[param_name] = field
	_exposed_refusal_labels[param_name] = refusal


func _on_expose_toggled(pressed: bool, layer_id: StringName, param_name: String, button: Button) -> void:
	if _mutations_blocked or _undo == null:
		button.set_pressed_no_signal(not pressed)
		return
	await finish_pending_edits()
	var result: Dictionary
	if pressed:
		result = _expose_with_default_name(layer_id, param_name)
	else:
		result = _undo.set_exposed(layer_id, param_name, "")
	if not result["ok"] and is_instance_valid(button):
		button.set_pressed_no_signal(not pressed)
	set_refusal(layer_id, param_name, "expose", "" if result["ok"] else String(result["reason"]))


## Exposes under GSTStackOps.suggest_exposed_name's candidate, or returns its
## refusal when no candidate is accepted.
func _expose_with_default_name(layer_id: StringName, param_name: String) -> Dictionary:
	var suggestion: Dictionary = GSTStackOps.suggest_exposed_name(_stack, layer_id, param_name, _library)
	if not suggestion["ok"]:
		return {"ok": false, "reason": suggestion["reason"]}
	return _undo.set_exposed(layer_id, param_name, String(suggestion["name"]))


func _on_exposed_name_submitted(_text: String, layer_id: StringName, param_name: String, field: LineEdit) -> void:
	_commit_exposed_name(layer_id, param_name, field)


func _on_exposed_name_focus_exited(layer_id: StringName, param_name: String, field: LineEdit) -> void:
	_commit_exposed_name(layer_id, param_name, field)


## Esc puts the stored name back and drops the refusal; the focus release that
## follows commits the stored name, which changes nothing.
func _on_exposed_name_gui_input(event: InputEvent, layer_id: StringName, param_name: String, field: LineEdit) -> void:
	var key_event: InputEventKey = event as InputEventKey
	if key_event == null or not key_event.pressed or key_event.keycode != KEY_ESCAPE:
		return
	if _layer == null or _layer.id != layer_id:
		return
	field.text = String(_layer.exposed.get(param_name, ""))
	set_refusal(layer_id, param_name, "expose", "")
	field.release_focus()
	field.accept_event()


## Commits the Name field as one undo action. An empty or unchanged text only
## restores the stored name and drops the refusal. A refused name stays typed
## and shows its reason under the field; the stored name and history keep.
func _commit_exposed_name(layer_id: StringName, param_name: String, field: LineEdit) -> void:
	if _mutations_blocked or _undo == null or _layer == null or _layer.id != layer_id or not is_instance_valid(field):
		return
	var stored: String = String(_layer.exposed.get(param_name, ""))
	var typed: String = field.text.strip_edges()
	if typed.is_empty() or typed == stored:
		field.text = stored
		set_refusal(layer_id, param_name, "expose", "")
		return
	await finish_pending_edits()
	if _layer == null or _layer.id != layer_id:
		return
	var result: Dictionary = _undo.set_exposed(layer_id, param_name, typed)
	if result["ok"]:
		set_refusal(layer_id, param_name, "expose", "")
		return
	_exposed_drafts[_refusal_key(layer_id, param_name, "expose")] = typed
	set_refusal(layer_id, param_name, "expose", String(result["reason"]))


## "l<id> <label> <function>", label omitted when empty (decision 25 row
## shape: function name always visible).
func _link_target_text(target_id: StringName) -> String:
	var target: GSTLayer = GSTStackOps.find_layer(_stack, target_id)
	if target == null:
		return "Unavailable layer"
	var entry: GSTManifestEntry = _library.get_entry(target.entry)
	var function_name: String = entry.function if entry != null else target.entry
	if target.label.is_empty():
		return "l%s %s" % [String(target.id), function_name]
	return "l%s %s %s" % [String(target.id), target.label, function_name]


func _on_link_pressed(layer_id: StringName, param_name: String, button: Button) -> void:
	if _mutations_blocked:
		return
	chooser_requested.emit("link", layer_id, param_name, button)


func _on_unlink_pressed(layer_id: StringName, param_name: String) -> void:
	if _mutations_blocked or _undo == null:
		return
	await finish_pending_edits()
	var result: Dictionary = _undo.clear_param_link(layer_id, param_name)
	set_refusal(layer_id, param_name, "link", "" if result["ok"] else String(result["reason"]))


## Coord block whitelist (scale/offset/rotation/scroll/warp_strength).
## warp_x/warp_y stay button-based rows in _warp_box (_rebuild_slots), never
## native property rows: GSTCoordBlock._validate_property strips their
## editor usage. A null-block source shows the identity values of
## _detached_coord.
func _rebuild_coord_rows() -> void:
	_clear_rows(_coord_rows_box)
	_detached_coord = null
	_detached_layer = null
	if _layer == null:
		return
	if _layer.coord == null and GSTStackOps.is_null_block_source(_layer):
		_detached_coord = GSTCoordBlock.new()
		_detached_layer = _layer
	var coord: GSTCoordBlock = _row_coord()
	if coord == null:
		return
	for property: Dictionary in coord.get_property_list():
		if int(property.get("usage", 0)) & PROPERTY_USAGE_EDITOR == 0:
			continue
		var property_name: StringName = StringName(property["name"])
		var metadata: Dictionary = GSTCoordBlock.get_editor_metadata(property_name)
		if metadata.is_empty():
			continue
		_build_property_row(_coord_rows_box, "coord", coord, property, String(metadata["label"]), String(metadata["description"]))


## The block the coord rows and warp rows read: the layer's own, or the
## detached identity block of a null-block source.
func _row_coord() -> GSTCoordBlock:
	if _layer == null:
		return null
	return _layer.coord if _layer.coord != null else _detached_coord


## Link amount rows sit inside their param's row, so a row is matched by
## ancestry, not by direct parent.
func _clear_rows(box: VBoxContainer) -> void:
	for key: String in _property_rows.keys().duplicate():
		if box.is_ancestor_of(_property_rows[key]["row"] as Node):
			_property_rows.erase(key)
	for child: Node in box.get_children():
		child.queue_free()


## Returns the row's EditorProperty, or null when Godot has no editor for the
## property. The editor sits in an HBoxContainer line inside the row, so
## trailing controls (link, unlink) can follow it on the same line.
static func build_native_row(box: VBoxContainer, kind: String, target: Object, property: Dictionary, label: String, description: String) -> EditorProperty:
	var hint: PropertyHint = int(property.get("hint", PROPERTY_HINT_NONE))
	var editor: EditorProperty = EditorInspector.instantiate_property_editor(target, int(property.get("type", TYPE_NIL)), String(property["name"]), hint, String(property.get("hint_string", "")), int(property.get("usage", PROPERTY_USAGE_DEFAULT)), false)
	if editor == null:
		return null
	var property_name: StringName = StringName(property["name"])
	editor.set_object_and_property(target, property_name)
	editor.set_label(label)
	editor.set_tooltip_text(description)
	editor.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	editor.update_property()
	var row: VBoxContainer = VBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var line: HBoxContainer = HBoxContainer.new()
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(editor)
	row.add_child(line)
	if (kind == "coord" and property_name in [&"warp_strength", &"offset", &"scroll", &"rotation"]) or (kind == "param" and property_name in [&"gain", &"edge0", &"edge1"]):
		var context: Label = Label.new()
		context.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		context.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		context.hide()
		editor.set_meta(&"gst_context_label", context)
		row.add_child(context)
	box.add_child(row)
	return editor


static func connect_spin_gestures(editor: EditorProperty, begin: Callable, finish: Callable) -> void:
	for spin: EditorSpinSlider in editor.find_children("*", "EditorSpinSlider", true, false):
		spin.grabbed.connect(begin.bind("grabbed"))
		spin.ungrabbed.connect(finish.bind("ungrabbed"))
		spin.value_focus_entered.connect(begin.bind("value_focus_entered"))
		spin.value_focus_exited.connect(finish.bind("value_focus_exited"))


func _build_property_row(box: VBoxContainer, kind: String, target: Object, property: Dictionary, label: String, description: String) -> EditorProperty:
	var editor: EditorProperty = build_native_row(box, kind, target, property, label, description)
	if editor == null:
		return null
	var row: Node = editor.get_parent().get_parent()
	var property_name: StringName = editor.get_edited_property()

	var key: String = _row_key(target, property_name)
	var state: Dictionary = {"original": target.get(property_name), "final": target.get(property_name), "final_present": _param_present(target, property_name), "active": false, "boundary": "", "original_present": _param_present(target, property_name), "original_missing_path": _missing_path(target, property_name), "genuine_edit": false, "suppress_live_edit": false}
	_property_rows[key] = {"row": row, "editor": editor, "target": target, "property": property_name, "state": state}
	editor.property_changed.connect(_on_bound_property_changed.bind(key))
	connect_spin_gestures(editor,
		func(boundary: String) -> void: _begin_native_interaction(key, boundary),
		func(boundary: String) -> void: _finish_native_interaction(key, boundary))
	# EditorPropertyColor never reports live preview through property_changed
	# (ColorPicker.color_changed writes the edited object directly, bypassing
	# emit_changed), and its close handler writes the pre-popup color back
	# unconditionally before conditionally emitting the final change, so
	# old_present read at that point would see a key that write just created.
	# The hooks below capture original/original_present at popup-open, forward
	# every live preview write to material sync, and finish once
	# button.popup_closed has run.
	var color_button: ColorPickerButton = _find_color_button(editor)
	if color_button != null:
		color_button.get_popup().about_to_popup.connect(_begin_native_interaction.bind(key, "color_popup"))
		color_button.color_changed.connect(_on_color_live_changed.bind(key))
		color_button.popup_closed.connect(_finish_color_popup.bind(key), CONNECT_DEFERRED)
		color_button.get_popup().window_input.connect(_on_color_popup_window_input.bind(color_button.get_popup()))
		color_button.get_popup().about_to_popup.connect(_connect_color_popup_field_shortcuts.bind(color_button, key))
	return editor


func _row_key(target: Object, property_name: StringName) -> String:
	return "%d:%s" % [target.get_instance_id(), String(property_name)]


## Native property_changed(property, value, field, changing). An
## EditorSpinSlider-backed row's grabbed/ungrabbed/value_focus_entered/
## value_focus_exited pair is the authoritative gesture boundary. A native
## color-popup row's boundary is its about_to_popup/popup_closed pair, not
## the changing flag; an inactive changing=true delivery on that row is a
## stray echo and is dropped.
func _on_bound_property_changed(property: StringName, value: Variant, field: StringName, changing: bool, key: String) -> void:
	var entry: Variant = _property_rows.get(key)
	if entry == null:
		return
	var state: Dictionary = entry["state"]
	var target: Object = entry["target"]
	var property_name: StringName = entry["property"]
	if property != property_name:
		return
	if target is GSTAnimationProxy:
		if _mutations_blocked or (entry["editor"] as EditorProperty).is_read_only():
			return
		if not GSTAnimation.RANGES.has(property):
			await finish_pending_edits()
			if _property_rows.has(key) and _undo != null and target.get(property) != value:
				_commit_animation(target, property, value, false)
			return
	if target == _layer and _texture_refusal_labels.has(String(property_name)):
		# A refused texture never reaches the layer: the native picker already
		# shows it, so update_property() puts the stored value back.
		var reason: String = texture_refusal_reason(value)
		set_refusal(_layer.id, String(property_name), "texture", reason)
		if not reason.is_empty():
			(entry["editor"] as EditorProperty).update_property()
			return
	var new_value: Variant = _merge_component_value(target.get(property_name), value, field)
	if bool(state["active"]):
		target.set(property_name, new_value)
		state["final"] = new_value
		(entry["editor"] as EditorProperty).update_property()
			# Live preview during an in-progress gesture: syncs the material and
			# context hints for every intermediate value without rebuilding any
			# row and without registering a history action; only the finish
			# does that.
		if _undo != null:
			_undo.notify_property_changed()
		_schedule_context_update()
		if not changing and String(state["boundary"]) == "changing":
			_finish_native_interaction(key, "changing_false")
		return
	if changing:
			# A color-popup row's boundary is about_to_popup/popup_closed, not
			# this flag; an inactive changing=true delivery here is a stray echo.
		if _find_color_button(entry["editor"] as Node) != null:
			return
		_begin_native_interaction(key, "changing")
		target.set(property_name, new_value)
		state["final"] = new_value
		if _undo != null:
			_undo.notify_property_changed()
		_schedule_context_update()
		return
		# A native color popup can re-deliver its already-committed final
		# property_changed after a racing undo/redo moved the target away;
		# scoped to color-popup rows, the only control observed to emit it.
	var current_value: Variant = target.get(property_name)
	if _find_color_button(entry["editor"] as Node) != null and state.has("last_committed_final") and GSTUndo.values_equal(new_value, state["last_committed_final"]) and not GSTUndo.values_equal(current_value, new_value):
		return
	var old_present: bool = _param_present(target, property_name)
	_commit_row(key, current_value, new_value, old_present, _missing_path(target, property_name))


func _merge_component_value(current: Variant, value: Variant, field: StringName) -> Variant:
	if current is Vector2 and field != &"":
		var vector: Vector2 = current as Vector2
		if field == &"x":
			vector.x = value.x if value is Vector2 else value
		elif field == &"y":
			vector.y = value.y if value is Vector2 else value
		return vector
	if current is Vector3 and field != &"":
		var vector3: Vector3 = current as Vector3
		if field == &"x":
			vector3.x = value.x if value is Vector3 else value
		elif field == &"y":
			vector3.y = value.y if value is Vector3 else value
		elif field == &"z":
			vector3.z = value.z if value is Vector3 else value
		return vector3
	return value


## First begin captures the exact pre-gesture value; a later begin during the
## same interaction retains it.
func _begin_native_interaction(key: String, boundary: String) -> void:
	var entry: Variant = _property_rows.get(key)
	if entry == null:
		return
	var state: Dictionary = entry["state"]
	if bool(state["active"]):
		return
	var target: Object = entry["target"]
	var property_name: StringName = entry["property"]
	if target == _detached_coord and _detached_layer.coord == null:
		_detached_layer.coord = _detached_coord
	state["original"] = target.get(property_name)
	state["original_present"] = _param_present(target, property_name)
	state["original_missing_path"] = _missing_path(target, property_name)
	state["final"] = state["original"]
	state["active"] = true
	state["boundary"] = boundary
	state["genuine_edit"] = false
	state["suppress_live_edit"] = false


func _finish_native_interaction(key: String, _boundary: String) -> void:
	var entry: Variant = _property_rows.get(key)
	if entry == null:
		return
	var state: Dictionary = entry["state"]
	if not bool(state["active"]):
		return
	_commit_row(key, state["original"], state["final"], bool(state["original_present"]), String(state.get("original_missing_path", "")))


## A native color popup's live preview (ColorPicker.color_changed, re-emitted
## by ColorPickerButton) writes the edited object directly, bypassing
## EditorProperty.property_changed, so it never reaches
## _on_bound_property_changed. Forwards the live value to material
## sync/context like an active numeric gesture's intermediate value, without
## registering a history action. genuine_edit records whether this row saw a
## live color write not explainable as the picker's hex-round-trip reparse of
## already-displayed text: suppress_live_edit alone cannot prove that, since
## a real pending edit is also committed through the same forced
## release_focus()/hide() call sites, so a write is treated as the reparse
## artifact only when it lands in the row's existing 1/255 hex bucket.
func _on_color_live_changed(_color: Color, key: String) -> void:
	var entry: Variant = _property_rows.get(key)
	if entry == null:
		return
	var state: Dictionary = entry["state"]
	if not bool(state["active"]):
		# color_changed already wrote target directly before this ran; a
		# write landing while no gesture owns this row is a stray redelivery
		# nothing else observes or corrects on this bypass path.
		var stray_target: Object = entry["target"]
		var stray_property: StringName = entry["property"]
		var stray_value: Variant = stray_target.get(stray_property)
		if state.has("final") and not GSTUndo.values_equal(stray_value, state["final"]):
			if bool(state.get("final_present", true)):
				stray_target.set(stray_property, state["final"])
			else:
				GSTUndo.restore_absent_param(stray_target, stray_property)
			_refresh_row(key)
			if _undo != null:
				_undo.notify_property_changed()
		return
	var target: Object = entry["target"]
	var property_name: StringName = entry["property"]
	var previous: Variant = state["final"]
	state["final"] = target.get(property_name)
	if not bool(state.get("suppress_live_edit", false)) or not _gesture_values_equal(previous, state["final"], false):
		state["genuine_edit"] = true
	if _undo != null:
		_undo.notify_property_changed()
	_schedule_context_update()


## Runs once button.popup_closed fires (CONNECT_DEFERRED, after
## EditorPropertyColor's own deferred close handler has run its unconditional
## restore-to-pre-popup write and its conditional final property_changed
## emission), so state["final"] reflects whichever happened before this
## commits.
func _finish_color_popup(key: String) -> void:
	_finish_native_interaction(key, "popup_closed")


## Window.window_input fires on the popup's Window before that Window's GUI
## input dispatch (Window::_window_input emits the signal, then calls
## push_input(), scene/main/window.cpp), earlier than any Control inside it,
## including the hex ColorPicker's LineEdit, could consume Ctrl+Z as its
## built-in text-undo. Consumes the event with set_input_as_handled() on the
## popup (a Window is a Viewport) before any await, then emits
## color_popup_undo_redo_requested so gst_main_panel.gd can finish the
## pending color edit and run the standalone-history undo/redo; the root
## viewport's _input() never sees this event while the popup holds focus
## (embedded-subwindow forwarding, scene/main/viewport.cpp).
func _on_color_popup_window_input(event: InputEvent, popup: Window) -> void:
	if not event is InputEventKey:
		return
	var redo: bool
	if event.is_action_pressed(&"ui_redo"):
		redo = true
	elif event.is_action_pressed(&"ui_undo"):
		redo = false
	else:
		return
	popup.set_input_as_handled()
	color_popup_undo_redo_requested.emit(redo)


## _on_color_popup_window_input's embedded-subwindow forwarding never fires
## for a key event without single_window_mode; on 4.6.2/4.7 a key event
## pushed at the root viewport does not reach the popup once it holds real,
## non-embedded focus. Connecting to the popup's hex/RGB LineEdit gui_input
## signal reaches it instead: Control's gui_input fires before that LineEdit's
## built-in text-undo consumes the same Ctrl+Z. Kept alongside
## _on_color_popup_window_input so single_window_mode still takes that path;
## both emit color_popup_undo_redo_requested.
func _connect_color_popup_field_shortcuts(color_button: ColorPickerButton, key: String) -> void:
	# The picker's LineEdit fields do not exist yet when about_to_popup fires;
	# two process_frames after it is the first point they are found.
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_instance_valid(color_button) or not _property_rows.has(key):
		return
	for line_edit: LineEdit in color_button.get_picker().find_children("*", "LineEdit", true, false):
		var handler: Callable = _on_color_popup_field_gui_input.bind(line_edit)
		if not line_edit.gui_input.is_connected(handler):
			line_edit.gui_input.connect(handler)


## The picker's hex/RGB LineEdit fields are created lazily on first popup
## display, so _connect_color_popup_field_shortcuts (re)connects on every
## about_to_popup; its is_connected guard makes a repeat connection a no-op.
func _on_color_popup_field_gui_input(event: InputEvent, line_edit: LineEdit) -> void:
	if not event is InputEventKey:
		return
	var redo: bool
	if event.is_action_pressed(&"ui_redo"):
		redo = true
	elif event.is_action_pressed(&"ui_undo"):
		redo = false
	else:
		return
	line_edit.get_viewport().set_input_as_handled()
	color_popup_undo_redo_requested.emit(redo)


## True if target holds an explicit stored entry for property_name rather
## than an implicit manifest default (GSTLayer.has_param_value); a target
## with no such concept (GSTCoordBlock's @export fields) is always present.
static func _param_present(target: Object, property_name: StringName) -> bool:
	if target.has_method(&"has_param_value"):
		return bool(target.call(&"has_param_value", property_name))
	return true


## The `missing_params` path of a texture param on a layer target, else "".
static func _missing_path(target: Object, property_name: StringName) -> String:
	if target is GSTLayer:
		return String((target as GSTLayer).missing_params.get(String(property_name), ""))
	return ""


## Registers one mutation-first action only when final content differs;
## resets gesture state so the next begin captures a fresh original value.
## Passes _refresh_row bound to this row's stable key (never the row/editor
## Nodes) as commit_property_change's on_replayed callback, so this row's
## value refreshes on every later undo/redo without any row being rebuilt.
##
## old_present is the presence of property_name's explicit params entry
## before this gesture began: a no-op finish restores that exact presence or
## absence, not just the value, since the dirty fingerprint includes
## serialized param-key presence. old_missing_path is the layer's
## `missing_params` entry for the property before the gesture, re-added on a
## no-op finish and passed to the commit for undo.
##
## Colors compare equal at 1/255-per-channel hex-bucket granularity when
## genuine_edit is false, not GSTUndo.values_equal's exact epsilon: a native
## color popup's hex field round-trips its text through 8-bit granularity on
## focus loss even when nothing was typed (Godot 4.6.2/4.7; absent on 4.4),
## which would otherwise register as a spurious value change. genuine_edit
## excludes a real edit landing within one hex step of the original from
## this tolerance.
static func _gesture_values_equal(old_value: Variant, new_value: Variant, genuine_edit: bool) -> bool:
	if old_value is Color and new_value is Color and not genuine_edit:
		var a: Color = old_value as Color
		var b: Color = new_value as Color
		return roundi(a.r * 255.0) == roundi(b.r * 255.0) and roundi(a.g * 255.0) == roundi(b.g * 255.0) and roundi(a.b * 255.0) == roundi(b.b * 255.0) and roundi(a.a * 255.0) == roundi(b.a * 255.0)
	return GSTUndo.values_equal(old_value, new_value)


func _commit_row(key: String, old_value: Variant, new_value: Variant, old_present: bool, old_missing_path: String = "") -> void:
	var entry: Variant = _property_rows.get(key)
	if entry == null:
		return
	var state: Dictionary = entry["state"]
	var target: Object = entry["target"]
	var property_name: StringName = entry["property"]
	var genuine_edit: bool = bool(state.get("genuine_edit", false))
	state["active"] = false
	state["boundary"] = ""
	state["genuine_edit"] = false
	if _gesture_values_equal(old_value, new_value, genuine_edit):
			# Only restore old_value if the target still holds the value this
			# gesture wrote: a stale deferred commit can fire after a later
			# gesture or a racing undo/redo moved the target, and restoring
			# then would discard that other write.
		if GSTUndo.values_equal(target.get(property_name), new_value):
			if old_present:
				target.set(property_name, old_value)
			else:
				GSTUndo.restore_absent_param(target, property_name, old_missing_path)
		state["final"] = target.get(property_name)
		state["final_present"] = _param_present(target, property_name)
		state["original_present"] = state["final_present"]
		_refresh_row(key)
		if target == _detached_coord and _detached_layer.coord == _detached_coord:
			_detached_layer.coord = null
			if _undo != null:
				_undo.notify_property_changed()
		return
	target.set(property_name, new_value)
	state["final"] = new_value
	state["final_present"] = true
	state["last_committed_final"] = new_value
	state["original_present"] = true
	if _undo == null:
		_refresh_row(key)
	elif target == _detached_coord:
		var stored_layer_id: StringName = _detached_layer.id
		var stored_block: GSTCoordBlock = _detached_coord
		_detached_coord = null
		_detached_layer = null
		var stored: Dictionary = _undo.commit_null_block_edit(stored_layer_id, stored_block, property_name, old_value, new_value)
		if not bool(stored["ok"]):
			edit_refused.emit(String(stored["reason"]))
	elif target is GSTLinkAmountProxy:
		# set_link_amount is mutation-first and reads its undo value from the
		# layer, which the live gesture already moved to new_value.
		var proxy: GSTLinkAmountProxy = target as GSTLinkAmountProxy
		target.set(property_name, old_value)
		_undo.set_link_amount(proxy.layer.id, proxy.param_name, float(new_value), _refresh_row.bind(key))
	elif target is GSTAnimationProxy:
		target.set(property_name, old_value)
		_commit_animation(target, property_name, new_value, true)
		_refresh_row(key)
	else:
		_undo.commit_property_change(target, property_name, old_value, new_value, _refresh_row.bind(key), old_present, old_missing_path)


func _commit_animation(proxy: GSTAnimationProxy, key: StringName, value: Variant, slider: bool) -> void:
	var binding: Dictionary = proxy.with_setting(key, value)
	var changed: bool = proxy.layer.animation.get(proxy.param_name, {}) != binding
	var result: Dictionary = _undo.set_animation(proxy.layer.id, proxy.param_name, binding, slider)
	if not result["ok"]:
		edit_refused.emit(result["reason"])
	elif changed and key not in [&"amount", &"sensitivity"]:
		animation_overridden.emit(proxy)


func refresh_animation_settings() -> void:
	for entry: Dictionary in _property_rows.values():
		if entry.target is GSTAnimationProxy and not entry.state.active:
			entry.editor.update_property()
	_schedule_context_update()


## Refreshes one row's displayed value and the shared context hints without
## rebuilding any row. Bound by key so a later rebuild (structural edit,
## layer switch) that has already freed this row no-ops instead of touching
## a stale Node.
##
## state["final"]/state["final_present"] are captured from the target before
## editor.update_property() runs: that call can trigger a reentrant
## color_changed echo of the pre-replay value, and _on_color_live_changed's
## stray-write guard only reverts that echo if state["final"] already holds
## the just-replayed value when it fires.
func _refresh_row(key: String) -> void:
	var entry: Variant = _property_rows.get(key)
	if entry == null:
		return
	var refreshed_state: Dictionary = entry["state"]
	var refreshed_target: Object = entry["target"]
	var refreshed_property: StringName = entry["property"]
	var refreshed_value: Variant = refreshed_target.get(refreshed_property)
	refreshed_state["final"] = refreshed_value
	refreshed_state["final_present"] = _param_present(refreshed_target, refreshed_property)
	var editor: EditorProperty = entry["editor"] as EditorProperty
	if editor != null and is_instance_valid(editor):
		editor.update_property()
	_schedule_context_update()


## Context hints depend on exact function inputs, not sampled pixels.
## Read-only state belongs to native widgets and never changes the resource.
## Triggered after building rows and after every finished edit.
func _schedule_context_update() -> void:
	if is_inside_tree() and not get_tree().process_frame.is_connected(_update_control_context):
		get_tree().process_frame.connect(_update_control_context, CONNECT_ONE_SHOT)


func _update_control_context() -> void:
	if _layer == null:
		return
	for controls: GSTAnimationControls in _animation_controls.values():
		controls.refresh_warning()
	if _layer.entry == "generative/fbm":
		var single_octave: bool = int(_layer.get(&"octaves")) == 1
		_set_control_context(find_editor_property(&"gain", _layer), "Fine detail strength needs at least 2 Detail layers." if single_octave else "", single_octave)
	if _layer.entry == "fieldops/smoothstep":
		var clamped: bool = float(_layer.get(&"edge1")) <= float(_layer.get(&"edge0"))
		_set_control_context(find_editor_property(&"edge1", _layer), "Upper edge is at or below Lower edge. The shader uses a sharp threshold at Lower edge." if clamped else "")
		_set_control_context(find_editor_property(&"edge0", _layer), "This threshold controls transparency. Input values at or below Lower edge disappear." if _threshold_controls_alpha() else "")
	var coord: GSTCoordBlock = _row_coord()
	if coord == null:
		return
	var no_warp: bool = coord.warp_x == &"" and coord.warp_y == &""
	var x_axis_only: bool = _layer.entry in ["generative/linear_gradient", "generative/stripes"]
	var inactive_warp: bool = no_warp or (x_axis_only and coord.warp_x == &"")
	var warp_hint: String = ""
	if inactive_warp:
		warp_hint = "Connect Horizontal distortion to use Distortion strength with this function." if x_axis_only else "Connect Horizontal distortion or Vertical distortion to use Distortion strength."
	_set_control_context(find_coord_editor_property(&"warp_strength"), warp_hint, inactive_warp)
	_set_control_context(find_coord_editor_property(&"offset"), "This function uses X Position. Y Position has no effect." if x_axis_only else "")
	_set_control_context(find_coord_editor_property(&"scroll"), "This function uses X Movement speed. Y Movement speed and Vertical distortion have no effect." if x_axis_only else "")
	var radial_function: bool = _layer.entry in ["sdf/circle", "sdf/ring", "generative/radial_gradient"]
	var rotation_invariant: bool = radial_function and coord.offset == Vector2.ZERO and coord.scroll == Vector2.ZERO and no_warp
	_set_control_context(find_coord_editor_property(&"rotation"), "Rotation has no effect on this function while Position and Movement speed are zero and distortion is disconnected." if rotation_invariant else "")


func _threshold_controls_alpha() -> bool:
	if _stack.output_alpha == _layer.id:
		return true
	var alpha: GSTLayer = GSTStackOps.find_layer(_stack, _stack.output_alpha)
	return alpha != null and alpha.entry == "fieldops/multiply" and _layer.id in alpha.slots.values()


func _set_control_context(property: EditorProperty, text: String, inactive: bool = false) -> void:
	if property == null:
		return
	property.set_read_only(inactive)
	var label: Label = property.get_meta(&"gst_context_label", null) as Label
	if label != null:
		label.text = text
		label.visible = not text.is_empty()


func _schedule_rows_layout_update(box: VBoxContainer) -> void:
	var callback: Callable = _update_rows_layout.bind(box)
	if not get_tree().process_frame.is_connected(callback):
		get_tree().process_frame.connect(callback, CONNECT_ONE_SHOT)


func _update_rows_layout(box: VBoxContainer) -> void:
	var scale: float = EditorInterface.get_editor_scale()
	var box_minimum: float = 0.0
	for node: Node in box.find_children("*", "EditorProperty", true, false):
		var property: EditorProperty = node as EditorProperty
		var font: Font = property.get_theme_font(&"font", &"Tree")
		var font_size: int = property.get_theme_font_size(&"font_size", &"Tree")
		var label_width: float = font.get_string_size(property.get_label(), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		var split_ratio: float = maxf(0.05, property.get_name_split_ratio())
		var editor_padding: float = 4.0 * scale
		var font_offset: float = maxf(0.0, float(property.get_theme_constant(&"font_offset")))
		var reload_icon: Texture2D = property.get_theme_icon(&"ReloadSmall", &"EditorIcons")
		var base_spacing: float = float(EditorInterface.get_editor_settings().get_setting(&"interface/theme/base_spacing"))
		var half_padding: float = floorf(floorf(base_spacing * scale) / 2.0)
		var reload_allowance: float = reload_icon.get_width() + half_padding + float(property.get_theme_constant(&"h_separation", &"Tree"))
		var padded_label_width: float = label_width + font_offset + reload_allowance
		var child_minimum: float = property.get_combined_minimum_size().x
		var trailing_width: float = _trailing_controls_width(property)
		box_minimum = maxf(box_minimum, maxf(
			(padded_label_width + editor_padding) / split_ratio,
			padded_label_width + editor_padding + child_minimum,
		) + trailing_width)
	box.set_meta(&"gst_measured_minimum_width", ceilf(box_minimum))
	var content_width: float = maxf(float(_parameter_rows_box.get_meta(&"gst_measured_minimum_width", 0.0)), float(_coord_rows_box.get_meta(&"gst_measured_minimum_width", 0.0)))
	var scrollbar_width: float = _scroll.get_v_scroll_bar().get_combined_minimum_size().x
	var scroll_panel_width: float = _scroll.get_theme_stylebox(&"panel").get_minimum_size().x
	custom_minimum_size.x = content_width + scrollbar_width + scroll_panel_width


## Width of the controls after `property` on its row line (link, unlink),
## each plus the line's separation; 0 for an editor with nothing after it.
func _trailing_controls_width(property: EditorProperty) -> float:
	var line: HBoxContainer = property.get_parent() as HBoxContainer
	if line == null:
		return 0.0
	var separation: float = float(line.get_theme_constant(&"separation"))
	var width: float = 0.0
	for child: Node in line.get_children():
		if child == property or not (child is Control) or not (child as Control).visible:
			continue
		width += (child as Control).get_combined_minimum_size().x + separation
	return width


func _rebuild_slots() -> void:
	_input_buttons.clear()
	_warp_buttons.clear()
	for box: VBoxContainer in [_inputs_box, _warp_box]:
		for child: Node in box.get_children():
			child.queue_free()
	if _layer == null:
		return
	var entry: GSTManifestEntry = _library.get_entry(_layer.entry)
	if entry == null:
		return
	for input: Dictionary in entry.inputs:
		_add_slot_row(input)
	var coord: GSTCoordBlock = _row_coord()
	if coord != null:
		_add_warp_row("x", coord.warp_x)
		_add_warp_row("y", coord.warp_y)


func _add_slot_row(input: Dictionary) -> void:
	var slot_name: String = String(input["name"])
	var slot_kind: GSTLayer.Kind = input["kind"] as GSTLayer.Kind
	var display_label: String = String(input.get("label", slot_name.capitalize()))
	var description: String = String(input.get("description", ""))
	var captured_layer_id: StringName = _layer.id
	var current: StringName = _layer.slots.get(slot_name, &"")
	var row: VBoxContainer = VBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var label: Label = Label.new()
	label.text = display_label
	label.tooltip_text = description
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	var button: Button = Button.new()
	button.text = _reference_text(current)
	button.tooltip_text = description
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.clip_text = true
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.disabled = _mutations_blocked
	button.pressed.connect(_on_input_pressed.bind(captured_layer_id, slot_name, button))
	row.add_child(button)
	_input_buttons[slot_name] = button
	var conversion: Label = _build_conversion_label(current, slot_kind)
	row.add_child(conversion)
	var refusal: Label = _build_refusal_label(captured_layer_id, slot_name, "input")
	row.add_child(refusal)
	_inputs_box.add_child(row)


func _add_warp_row(axis: String, current: StringName) -> void:
	var property_name: StringName = &"warp_x" if axis == "x" else &"warp_y"
	var metadata: Dictionary = GSTCoordBlock.get_editor_metadata(property_name)
	var captured_layer_id: StringName = _layer.id
	var row: VBoxContainer = VBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var label: Label = Label.new()
	label.text = String(metadata["label"])
	label.tooltip_text = String(metadata["description"])
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	var button: Button = Button.new()
	button.text = _reference_text(current)
	button.tooltip_text = String(metadata["description"])
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.clip_text = true
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.disabled = _mutations_blocked
	button.pressed.connect(_on_warp_pressed.bind(captured_layer_id, axis, button))
	row.add_child(button)
	_warp_buttons[axis] = button
	row.add_child(_build_conversion_label(current, GSTLayer.Kind.FIELD))
	row.add_child(_build_refusal_label(captured_layer_id, axis, "warp"))
	_warp_box.add_child(row)


func _on_input_pressed(layer_id: StringName, slot_name: String, button: Button) -> void:
	if _mutations_blocked:
		return
	chooser_requested.emit("input", layer_id, slot_name, button)


func _on_warp_pressed(layer_id: StringName, axis: String, button: Button) -> void:
	if _mutations_blocked:
		return
	chooser_requested.emit("warp", layer_id, axis, button)


func get_slot_picker() -> GSTPicker:
	return _slot_picker


func set_shared_picker(picker: GSTPicker) -> void:
	_slot_picker = picker


func refresh_animated_bases(view: GSTPreviewAnimation) -> void:
	for controls: GSTAnimationControls in _animation_controls.values():
		controls.refresh_animated_base(view)


func set_mutations_blocked(blocked: bool) -> void:
	_mutations_blocked = blocked
	for controls: GSTAnimationControls in _animation_controls.values():
		controls.set_blocked(blocked)
	for button: Variant in _input_buttons.values():
		(button as Button).disabled = blocked
	for button: Variant in _warp_buttons.values():
		(button as Button).disabled = blocked
	for button: Variant in _link_buttons.values():
		(button as Button).disabled = blocked
	for button: Variant in _unlink_buttons.values():
		(button as Button).disabled = blocked
	for button: Variant in _expose_buttons.values():
		(button as Button).disabled = blocked
	for field: Variant in _exposed_name_fields.values():
		(field as LineEdit).editable = not blocked


func get_input_button(slot_name: String) -> Button:
	return _input_buttons.get(slot_name) as Button


## Wired-by: gst_main_panel.gd (_close_picker focus) and
## tests/gst_editor_ui_param_links_smoke.gd.
func get_link_button(param_name: String) -> Button:
	return _link_buttons.get(param_name) as Button


## Wired-by: tests/gst_editor_ui_param_links_smoke.gd.
func get_unlink_button(param_name: String) -> Button:
	return _unlink_buttons.get(param_name) as Button


## The native amount slider on a linked param's second line, or null.
## Wired-by: tests/gst_editor_ui_param_links_smoke.gd.
func get_link_amount_property(param_name: String) -> EditorProperty:
	return _link_amount_editors.get(param_name) as EditorProperty


## Wired-by: tests/gst_editor_ui_param_links_smoke.gd.
func get_link_refusal_label(param_name: String) -> Label:
	return _link_refusal_labels.get(param_name) as Label


## The Expose toggle on a float, int, color or vec3 param's slider line, or null.
## Wired-by: none (editor smoke seam)
func get_expose_button(param_name: String) -> Button:
	return _expose_buttons.get(param_name) as Button


## Wired-by: none (editor smoke seam)
func get_exposed_name_field(param_name: String) -> LineEdit:
	return _exposed_name_fields.get(param_name) as LineEdit


## Wired-by: none (editor smoke seam)
func get_exposed_refusal_label(param_name: String) -> Label:
	return _exposed_refusal_labels.get(param_name) as Label


## Wired-by: tests/gst_editor_ui_texture_param_smoke.gd.
func get_texture_refusal_label(param_name: String) -> Label:
	return _texture_refusal_labels.get(param_name) as Label


func get_warp_button(axis: String) -> Button:
	return _warp_buttons.get(axis) as Button


func set_refusal(layer_id: StringName, slot_name: String, purpose: String, reason: String) -> void:
	var key: String = _refusal_key(layer_id, slot_name, purpose)
	if reason.is_empty():
		_refusals.erase(key)
		_exposed_drafts.erase(key)
	else:
		_refusals[key] = {
			"layer_id": layer_id,
			"slot_name": slot_name,
			"purpose": purpose,
			"reason": reason,
		}
	if _layer == null or _layer.id != layer_id:
		return
	if purpose == "link" or purpose == "texture" or purpose == "expose":
		# Writes the label in place: rebuilding the parameter rows would free
		# native rows that may hold a gesture.
		var labels: Dictionary = _texture_refusal_labels
		if purpose == "link":
			labels = _link_refusal_labels
		elif purpose == "expose":
			labels = _exposed_refusal_labels
		var label: Label = labels.get(slot_name) as Label
		if label != null:
			label.text = reason
			label.visible = not reason.is_empty()
		if purpose == "expose":
			_sync_exposed_block(slot_name)
	else:
		_rebuild_slots()


## The Name line shows while the param is exposed; the block shows while
## either the line or a refusal does.
func _sync_exposed_block(param_name: String) -> void:
	var block: VBoxContainer = _exposed_blocks.get(param_name) as VBoxContainer
	var label: Label = _exposed_refusal_labels.get(param_name) as Label
	if block == null or label == null or not is_instance_valid(block):
		return
	var name_line: Control = block.get_child(0) as Control
	name_line.visible = _layer != null and _layer.exposed.has(param_name)
	block.visible = name_line.visible or label.visible


func clear_refusals() -> void:
	_refusals.clear()
	_exposed_drafts.clear()
	if _inputs_box != null and _warp_box != null:
		_rebuild_slots()


func _prune_refusals() -> void:
	if _stack == null:
		_refusals.clear()
		return
	for key: Variant in _refusals.keys():
		var refusal: Dictionary = _refusals[key]
		if GSTStackOps.find_layer(_stack, refusal["layer_id"] as StringName) == null:
			_refusals.erase(key)


func _refusal_key(layer_id: StringName, slot_name: String, purpose: String) -> String:
	return "%s\n%s\n%s" % [String(layer_id), purpose, slot_name]


func _build_refusal_label(layer_id: StringName, slot_name: String, purpose: String) -> Label:
	var label: Label = Label.new()
	var refusal: Dictionary = _refusals.get(_refusal_key(layer_id, slot_name, purpose), {})
	label.text = String(refusal.get("reason", ""))
	label.visible = not label.text.is_empty()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return label


func _build_conversion_label(reference_id: StringName, target_kind: GSTLayer.Kind) -> Label:
	var label: Label = Label.new()
	var source: GSTLayer = GSTStackOps.find_layer(_stack, reference_id) if reference_id != &"" else null
	if source != null and source.kind_out != target_kind:
		label.text = "field -> color: grayscale" if source.kind_out == GSTLayer.Kind.FIELD else "color -> field: luminance"
	label.visible = not label.text.is_empty()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return label


func _reference_text(reference_id: StringName) -> String:
	if reference_id == &"":
		return "(none)"
	var reference: GSTLayer = GSTStackOps.find_layer(_stack, reference_id)
	if reference == null:
		return "Unavailable layer"
	var entry: GSTManifestEntry = _library.get_entry(reference.entry)
	var function_name: String = entry.function if entry != null else reference.entry
	return "l%s %s" % [String(reference.id), function_name]


## The layer this column currently edits. Every row is freshly bound to this
## instance (or its .coord) on each edit(), so this is authoritative.
## Wired-by: none (editor smoke seam)
func get_edited_object() -> Object:
	return _layer


## Wired-by: gst_editor_ui_labels_smoke.gd and ui_layout smoke.
func get_parameter_inspector() -> VBoxContainer:
	return _parameter_rows_box


## Wired-by: gst_editor_ui_labels_smoke.gd and ui_layout smoke.
func get_coord_inspector() -> VBoxContainer:
	return _coord_rows_box


## Wired-by: gst_editor_ui_layout_smoke.gd.
func get_settings_scroll() -> ScrollContainer:
	return _scroll


## Returns the native parameter widget so editor smoke can drive its
## emit_changed() path and inspect the displayed value.
## Wired-by: none (editor smoke seam)
func find_editor_property(property_name: StringName, edited_object: Object) -> EditorProperty:
	return find_editor_property_in(_parameter_rows_box, property_name, edited_object)


## Wired-by: gst_editor_ui_labels_smoke.gd.
func find_coord_editor_property(property_name: StringName) -> EditorProperty:
	var coord: GSTCoordBlock = _row_coord()
	if coord == null:
		return null
	return find_editor_property_in(_coord_rows_box, property_name, coord)


## Static so editor smoke can inspect any native EditorInspector tree.
## Wired-by: none (editor smoke seam)
static func find_editor_property_in(root: Node, property_name: StringName, edited_object: Object) -> EditorProperty:
	if root is EditorProperty:
		var prop: EditorProperty = root as EditorProperty
		if prop.get_edited_property() == property_name and prop.get_edited_object() == edited_object:
			return prop
	for child: Node in root.get_children():
		var found: EditorProperty = find_editor_property_in(child, property_name, edited_object)
		if found != null:
			return found
	return null
