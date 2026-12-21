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


func _ready() -> void:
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
		var row: HBoxContainer = HBoxContainer.new()
		_rows.add_child(row)
		var check: CheckBox = CheckBox.new()
		check.text = layer.get_param_schema(target.param_name).get("label", target.param_name.capitalize())
		check.tooltip_text = "Edit together: %s" % check.text
		check.clip_text = true
		check.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		check.size_flags_horizontal = SIZE_EXPAND_FILL
		check.size_flags_stretch_ratio = 1.6
		row.add_child(check)
		check.toggled.connect(_on_selected.bind(doc.session_id, target))
		row.add_child(_label(""))
		row.add_child(_label("%s (l%s)" % [GSTStackOps.display_name(layer, library), layer.id]))
		for action: String in ["Edit", "Remove"]:
			var button: Button = Button.new()
			button.name = action
			button.text = action
			button.pressed.connect(_on_action.bind(doc.session_id, target, action == "Remove"))
			row.add_child(button)
	set_mutations_blocked(_blocked)
	refresh()


func set_mutations_blocked(blocked: bool) -> void:
	_blocked = blocked
	_add.disabled = blocked or _reason.visible
	for row: Node in _rows.get_children():
		row.get_node("Edit").disabled = blocked
		row.get_node("Remove").disabled = blocked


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
	_doc.set_animation_selected(target.layer.id, target.param_name, selected)
	refresh()


func refresh() -> void:
	if _doc == null:
		return
	var selected: Array[GSTAnimationProxy] = _doc.sync_animation_selection(_targets)
	_selection.visible = not _targets.is_empty()
	_selection.text = "Edit together: %d selected" % selected.size()
	_message.visible = selected.is_empty()
	_message.text = "Add a parameter to choose how it moves." if _targets.is_empty() else "Select parameters to edit them together."
	for index: int in range(_targets.size()):
		var target: GSTAnimationProxy = _targets[index]
		var row: Node = _rows.get_child(index)
		var check: CheckBox = row.get_child(0)
		check.set_pressed_no_signal(selected.has(target))
		var source: String = target.layer.animation[target.param_name].source
		var label: Label = row.get_child(1)
		label.text = source.left(1).to_upper() + source.substr(1).replace("_", " ")
		label.tooltip_text = label.text
