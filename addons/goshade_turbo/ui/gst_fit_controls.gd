@tool
class_name GSTFitControls
extends VBoxContainer

@onready var _option: OptionButton = %FitModeOption
@onready var _reason: Label = %FitReason
var _proxy: GSTFitProxy = GSTFitProxy.new()
var _editor: EditorProperty = null
var _stack: GSTStack = null
var _undo: GSTUndo = null
var _blocked: bool = false
var _active: bool = false
var _boundary: String = ""
var _final: Rect2 = Rect2(0, 0, 1, 1)
var _error: String = ""


func _ready() -> void:
	for label: String in ["Off", "Auto", "Manual"]:
		_option.add_item(label)
	_option.item_selected.connect(_on_mode_selected)
	_editor = EditorInspector.instantiate_property_editor(_proxy, TYPE_RECT2, "rect", PROPERTY_HINT_NONE, "", PROPERTY_USAGE_DEFAULT, false)
	_editor.set_object_and_property(_proxy, &"rect")
	_editor.set_label("Rectangle")
	_editor.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(_editor)
	_editor.property_changed.connect(_on_rect_changed)
	GSTInspectorColumn.connect_spin_gestures(_editor, _begin, _finish)
	refresh()


## Finish pending edits and bind the active document.
func bind(stack: GSTStack, undo: GSTUndo) -> void:
	finish_pending_edits()
	_stack = stack
	_undo = undo
	_error = ""
	refresh()


## Finish pending edits before blocking mutations.
func set_mutations_blocked(blocked: bool) -> void:
	if blocked:
		finish_pending_edits()
	_blocked = blocked
	refresh()


## Synchronize the controls with the bound document.
func refresh(clear_error: bool = false) -> void:
	if clear_error:
		_error = ""
	if _editor == null or _stack == null:
		return
	_option.select(int(_stack.fit_mode))
	var readonly: bool = _blocked or _stack.coord_space != GSTStack.CoordSpace.UV
	_option.disabled = readonly
	_editor.set_read_only(readonly)
	_editor.visible = _stack.fit_mode == GSTStack.FitMode.MANUAL
	if not _active:
		_proxy.rect = _stack.fit_rect
		_editor.update_property()
	_reason.text = "Fit applies only in uv space." if _stack.coord_space != GSTStack.CoordSpace.UV else _error
	_reason.visible = not _reason.text.is_empty()


## Commit any active native editing gesture.
func finish_pending_edits() -> void:
	if not _active:
		return
	var field: LineEdit = GSTInspectorColumn.find_focused_line_edit(_editor)
	if field != null:
		field.release_focus()
	_finish("")


func _begin(boundary: String) -> void:
	if _blocked or _stack == null or _stack.coord_space != GSTStack.CoordSpace.UV or _active:
		return
	_active = true
	_boundary = boundary
	_final = _stack.fit_rect


func _finish(_boundary_name: String) -> void:
	if not _active:
		return
	_active = false
	_boundary = ""
	_commit(_final)


func _on_rect_changed(property: StringName, value: Variant, _field: StringName, changing: bool) -> void:
	if property != &"rect" or not value is Rect2 or _blocked or _stack == null or _stack.coord_space != GSTStack.CoordSpace.UV:
		return
	if not _active and changing:
		_begin("changing")
	if _active:
		_final = value
		_proxy.rect = value
		if not changing and _boundary == "changing":
			_finish("")
	else:
		_commit(value)


func _commit(value: Rect2) -> void:
	if _undo == null:
		return
	var result: Dictionary = _undo.set_fit_rect(value)
	_error = String(result.get("reason", ""))
	refresh()


func _on_mode_selected(index: int) -> void:
	if _blocked or _stack == null or _stack.coord_space != GSTStack.CoordSpace.UV:
		return
	finish_pending_edits()
	_error = ""
	_undo.set_fit_mode(index)
	refresh()
