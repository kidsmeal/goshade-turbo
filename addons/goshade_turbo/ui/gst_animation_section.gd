@tool
class_name GSTAnimationSection
extends VBoxContainer

signal collapse_changed(collapsed: bool)
signal add_requested(button: Button)
signal action_requested(session_id: int, target: GSTAnimationProxy, remove: bool)

@onready var _heading: Button = %Heading
@onready var _body: ScrollContainer = %Body
@onready var _message: Label = %Message
@onready var _selection: Label = %Selection
@onready var _rows: VBoxContainer = %Rows

var _doc: GSTDocument
var _targets: Array[GSTAnimationProxy] = []
var _add: Button = Button.new()
var _reason: Label = Label.new()
var _blocked: bool = false
var _shared: VBoxContainer = VBoxContainer.new()
var _selected: Array[GSTAnimationProxy] = []
var _editors: Dictionary = {}
var _pending: EditorProperty
var _restoring: bool = false
var _boundary: String
var _original: Array[Dictionary] = []
var _final: Array[Dictionary] = []


func _ready() -> void:
	_selection.get_parent().add_child(_shared)
	_selection.get_parent().move_child(_shared, _selection.get_index())
	_heading.toggled.connect(_on_toggled)
	_add.name = "Add"
	_add.text = "Add parameter"
	_add.pressed.connect(_on_add)
	_heading.get_parent().add_child(_add)
	_reason.name = "AddReason"
	_reason.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_reason)
	move_child(_reason, _body.get_index())
	# The preview and section share the column's remaining height 60/40.
	size_flags_stretch_ratio = 2.0 / 3.0


func set_collapsed(collapsed: bool) -> void:
	_heading.set_pressed_no_signal(collapsed)
	_heading.icon = get_theme_icon(&"GuiTreeArrowRight" if collapsed else &"GuiTreeArrowDown", &"EditorIcons")
	_body.visible = not collapsed
	_body.custom_minimum_size.y = _heading.get_combined_minimum_size().y * (1 if _targets.is_empty() else 2)
	size_flags_vertical = SIZE_FILL if collapsed or _targets.is_empty() else SIZE_EXPAND_FILL


func _on_toggled(collapsed: bool) -> void:
	set_collapsed(collapsed)
	collapse_changed.emit(collapsed)


static func binding_rows(stack: GSTStack) -> Array[GSTAnimationProxy]:
	var result: Array[GSTAnimationProxy] = []
	for layer: GSTLayer in stack.layers:
		if layer.animation.is_empty() or layer.manifest == null:
			continue
		for param: Dictionary in layer.manifest.params:
			if layer.animation.has(param.name):
				result.append(GSTAnimationProxy.new(layer, param.name))
	return result


func rebuild(doc: GSTDocument, library: GSTLibrary) -> void:
	_cancel_pending()
	_clear_shared()
	_editors.clear()
	if _doc != doc:
		_body.scroll_vertical = 0
	_doc = doc
	visible = doc != null
	for child: Node in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	_targets.clear()
	if doc == null:
		return
	_targets = binding_rows(doc.stack)
	var eligible: bool = false
	var available: bool = false
	for layer: GSTLayer in doc.stack.layers:
		if layer.manifest == null:
			continue
		for param: Dictionary in layer.manifest.params:
			if not GSTAnimation.defaults(layer, param.name, "time").is_empty():
				eligible = true
				if not layer.animation.has(param.name):
					available = true
					break
		if available:
			break
	_reason.visible = not available
	_reason.text = "Every setting that can animate already does." if eligible else "No layer has a setting that can animate."
	_heading.text = "Animation (%d)" % _targets.size()
	set_collapsed(_heading.button_pressed)
	for target: GSTAnimationProxy in _targets:
		var layer: GSTLayer = target.layer
		var item: VBoxContainer = VBoxContainer.new()
		_rows.add_child(item)
		var row: HBoxContainer = HBoxContainer.new()
		item.add_child(row)
		var check: CheckBox = CheckBox.new()
		check.text = layer.get_param_schema(target.param_name).get("label", target.param_name.capitalize())
		check.tooltip_text = "Edit together: %s" % check.text
		check.clip_text = true
		check.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		check.size_flags_horizontal = SIZE_EXPAND_FILL
		check.size_flags_stretch_ratio = 1.6
		row.add_child(check)
		check.toggled.connect(_on_selected.bind(doc.session_id, target))
		row.add_child(_label(source_label(layer.animation[target.param_name].source)))
		row.add_child(_label("%s (l%s)" % [GSTStackOps.display_name(layer, library), layer.id]))
		var strength: EditorProperty
		for info: Dictionary in target.settings():
			if info.name in ["amount", "sensitivity"]:
				strength = _editor(item, target, info, [target])
				break
		for action: String in ["Edit", "Remove"]:
			var button: Button = Button.new()
			button.name = action
			button.text = action
			button.pressed.connect(_on_action.bind(doc.session_id, target, action == "Remove"))
			strength.get_parent().add_child(button)
	set_mutations_blocked(_blocked)
	refresh()


func set_mutations_blocked(blocked: bool) -> void:
	if blocked:
		finish_pending_edits()
	_blocked = blocked
	_add.disabled = blocked or _reason.visible
	for row: Node in _rows.get_children():
		row.find_child("Edit", true, false).disabled = blocked
		row.find_child("Remove", true, false).disabled = blocked
	_refresh_editors()


func _on_add() -> void:
	if not _add.disabled and _doc != null:
		add_requested.emit(_add)


func _on_action(session_id: int, target: GSTAnimationProxy, remove: bool) -> void:
	if not _blocked and _targets.has(target):
		action_requested.emit(session_id, target, remove)


func add_settings() -> Dictionary:
	var selected: Array[GSTAnimationProxy] = _doc.sync_animation_selection(_targets)
	var batch: GSTAnimationBatchProxy = GSTAnimationBatchProxy.new(selected)
	if selected.is_empty() or batch.is_mixed(&"source"):
		return {"source": "time"}
	var first: Dictionary = selected[0].layer.animation[selected[0].param_name]
	var shared: Dictionary = {}
	for info: Dictionary in batch.settings():
		if not batch.is_mixed(info.name):
			shared[info.name] = first[info.name]
	return shared


func _label(text: String) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.tooltip_text = text
	label.mouse_filter = MOUSE_FILTER_PASS
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.size_flags_horizontal = SIZE_EXPAND_FILL
	return label


func _on_selected(selected: bool, session_id: int, target: GSTAnimationProxy) -> void:
	if _doc == null or _doc.session_id != session_id or not _targets.has(target):
		return
	finish_pending_edits()
	_doc.set_animation_selected(target.layer.id, target.param_name, selected)
	refresh()


func refresh() -> void:
	if _doc == null or _restoring:
		return
	var selected: Array[GSTAnimationProxy] = _doc.sync_animation_selection(_targets)
	if selected != _selected:
		_clear_shared()
		_selected = selected
		var batch: GSTAnimationBatchProxy = GSTAnimationBatchProxy.new(selected)
		for info: Dictionary in batch.settings():
			_editor(_shared, batch, info, selected)
	_refresh_editors()
	_selection.visible = not _targets.is_empty()
	_selection.text = "Edit together: %d selected" % selected.size()
	_message.visible = selected.is_empty()
	_message.text = "Add a parameter to choose how it moves." if _targets.is_empty() else "Select parameters to edit them together."
	for index: int in range(_targets.size()):
		var target: GSTAnimationProxy = _targets[index]
		var row: Node = _rows.get_child(index).get_child(0)
		var check: CheckBox = row.get_child(0)
		check.set_pressed_no_signal(selected.has(target))


func source_label(source: String) -> String:
	if _targets.is_empty():
		return GSTAnimationBatchProxy.new([]).label(source)
	var choices: String = _targets[0].settings()[0].hint_string
	return choices.get_slice(",", GSTAnimation.SOURCES.find(source) + 1)


func exclude_override(target: GSTAnimationProxy) -> void:
	if _selected.size() > 1 and GSTStackOps.find_layer(_doc.stack, target.layer.id) == target.layer:
		_doc.set_animation_selected(target.layer.id, target.param_name, false)
		refresh()


func _clear_shared() -> void:
	if _pending != null and _shared.is_ancestor_of(_pending):
		_cancel_pending()
	for editor: EditorProperty in _editors.keys():
		if _shared.is_ancestor_of(editor):
			_editors.erase(editor)
	for child: Node in _shared.get_children():
		_shared.remove_child(child)
		child.queue_free()
	_selected = []


func _editor(box: VBoxContainer, proxy: Object, info: Dictionary, targets: Array[GSTAnimationProxy]) -> EditorProperty:
	var labels: GSTAnimationBatchProxy = proxy if proxy is GSTAnimationBatchProxy else GSTAnimationBatchProxy.new(targets)
	var key: String = info.name
	var editor: EditorProperty = GSTInspectorColumn.build_native_row(box, "animation", proxy, info, labels.label(key), labels.help(key))
	# EditorProperty holds a raw object pointer until deferred deletion.
	editor.set_meta(&"gst_animation_proxy", proxy)
	var note: Label = Label.new()
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	editor.get_parent().get_parent().add_child(note)
	_editors[editor] = {"proxy": proxy, "targets": targets, "note": note, "reason": "", "session": _doc.session_id}
	editor.property_changed.connect(_changed.bind(editor))
	GSTInspectorColumn.connect_spin_gestures(editor, _begin.bind(editor), _finish.bind(editor))
	return editor


func _refresh_editors() -> void:
	for editor: EditorProperty in _editors:
		var entry: Dictionary = _editors[editor]
		var key: StringName = editor.get_edited_property()
		var reason: String = ""
		var mixed: bool = false
		if entry.proxy is GSTAnimationBatchProxy:
			reason = entry.proxy.read_only_reason(key)
			mixed = entry.proxy.is_mixed(key)
			# The first displayed value is also a valid choice for the whole group.
			for option: OptionButton in editor.find_children("*", "OptionButton", true, false):
				option.allow_reselect = mixed
			if key == &"source":
				editor.set_label("Mixed" if mixed else entry.proxy.label(key))
		editor.set_read_only(_blocked or not reason.is_empty())
		if editor != _pending:
			editor.update_property()
		var note: Label = entry.note
		note.text = entry.reason if not entry.reason.is_empty() else reason
		if note.text.is_empty() and mixed:
			note.text = "Mixed: values differ."
		note.visible = not note.text.is_empty()


func _current(editor: EditorProperty) -> bool:
	if _blocked or not _editors.has(editor) or editor.is_read_only() or _doc.session_id != _editors[editor].session:
		return false
	for target: GSTAnimationProxy in _editors[editor].targets:
		if GSTStackOps.find_layer(_doc.stack, target.layer.id) != target.layer or not target.layer.animation.has(target.param_name):
			return false
	return true


func _begin(boundary: String, editor: EditorProperty) -> void:
	if not _current(editor) or _pending == editor:
		return
	finish_pending_edits()
	_pending = editor
	_boundary = boundary
	for target: GSTAnimationProxy in _editors[editor].targets:
		_original.append(target.layer.animation[target.param_name].duplicate(true))


func _changed(key: StringName, value: Variant, _field: StringName, changing: bool, editor: EditorProperty) -> void:
	if not _current(editor) or key != editor.get_edited_property():
		return
	if _pending != editor:
		finish_pending_edits()
		if changing and GSTAnimation.RANGES.has(key):
			_begin("changing", editor)
	var entry: Dictionary = _editors[editor]
	var changes: Array[Dictionary] = []
	if entry.proxy is GSTAnimationBatchProxy:
		changes = entry.proxy.with_setting(key, value)
	else:
		var proxy: GSTAnimationProxy = entry.proxy
		changes.append({"layer_id": proxy.layer.id, "param": proxy.param_name, "binding": proxy.with_setting(key, value)})
	if _pending != editor:
		_commit(editor, changes, GSTAnimation.RANGES.has(key))
		return
	for change: Dictionary in changes:
		var reason: String = GSTAnimation.binding_error(GSTStackOps.find_layer(_doc.stack, change.layer_id), change.param, change.binding)
		if not reason.is_empty():
			entry.reason = reason
			editor.update_property()
			_refresh_editors()
			if not changing and _boundary == "changing":
				_finish("", editor)
			return
	entry.reason = ""
	_final = changes
	for change: Dictionary in changes:
		GSTStackOps.find_layer(_doc.stack, change.layer_id).animation[change.param] = change.binding
	_doc.undo.notify_property_changed()
	if not changing and _boundary == "changing":
		_finish("", editor)


func finish_pending_edits() -> void:
	if _pending == null:
		return
	var field: LineEdit = GSTInspectorColumn._find_focused_line_edit(_pending)
	if field != null:
		field.release_focus()
	if _pending != null:
		_finish("", _pending)


func _cancel_pending() -> void:
	if _pending == null:
		return
	var targets: Array[GSTAnimationProxy] = _editors[_pending].targets
	_pending = null
	var restored: bool = false
	for index: int in range(_original.size()):
		var target: GSTAnimationProxy = targets[index]
		if GSTStackOps.find_layer(_doc.stack, target.layer.id) == target.layer and target.layer.animation.has(target.param_name):
			target.layer.animation[target.param_name] = _original[index]
			restored = true
	_original = []
	_final = []
	if restored and _doc.undo != null:
		# Notification synchronously refreshes rows that may already be stale.
		_restoring = true
		_doc.undo.notify_property_changed()
		_restoring = false


func _finish(_event: String, editor: EditorProperty) -> void:
	if editor != _pending:
		return
	if not _current(editor) or _doc.undo == null:
		_cancel_pending()
		return
	_pending = null
	var changes: Array[Dictionary] = _final
	var original: Array[Dictionary] = _original
	_original = []
	_final = []
	if changes.is_empty():
		return
	var targets: Array[GSTAnimationProxy] = _editors[editor].targets
	for index: int in range(targets.size()):
		var target: GSTAnimationProxy = targets[index]
		target.layer.animation[target.param_name] = original[index]
	_commit(editor, changes, true)


func _commit(editor: EditorProperty, changes: Array[Dictionary], slider: bool) -> void:
	var entry: Dictionary = _editors[editor]
	var result: Dictionary
	if entry.proxy is GSTAnimationBatchProxy:
		result = _doc.undo.set_animations(changes, slider)
	else:
		var change: Dictionary = changes[0]
		result = _doc.undo.set_animation(change.layer_id, change.param, change.binding, slider)
	if _editors.has(editor):
		entry.reason = result.reason
		_refresh_editors()
