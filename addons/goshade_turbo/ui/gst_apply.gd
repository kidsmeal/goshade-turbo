@tool
class_name GSTApply
extends RefCounted

## Apply to selected node (V0_3 decision 42): the refusal order for the
## toolbar's Apply button and the scene-undo assignment of the exported
## material. The panel decides when to export; nothing here touches files or
## the stack's own UndoRedo.

const REASON_NO_CANVAS_ITEM: String = "Apply: select a Sprite2D, Control or other CanvasItem in the scene."
const REASON_UNSAVED: String = "Apply: save the stack first."
const REASON_LOCAL_SPACE: String = "Apply: local coord space needs a per-node rect size, which a shared material cannot hold."
const REASON_PICKER_OPEN: String = "Apply: close the picker first."
const ACTION_NAME: String = "Apply GoShade Turbo material"


## The CanvasItem nodes of `nodes`, in order; every other node is skipped.
static func canvas_items(nodes: Array) -> Array[CanvasItem]:
	var items: Array[CanvasItem] = []
	for node: Variant in nodes:
		if node is CanvasItem:
			items.append(node)
	return items


## True when a layer param holds a texture the header cannot restate: no
## resource_path, or a `::` sub-resource of another file. The header then stays
## the same when that texture is edited, so file text alone cannot show the
## export is stale.
static func has_unsaved_texture(stack: GSTStack) -> bool:
	if stack == null:
		return false
	for layer: GSTLayer in stack.layers:
		for value: Variant in layer.params.values():
			if value is Texture2D:
				var path: String = (value as Texture2D).resource_path
				if path.is_empty() or path.contains("::"):
					return true
	return false


## "" when Apply may run, else the first matching reason: no CanvasItem
## selected, the document never saved to a .tres (unsaved edits do not count),
## a `local` coord space, an open picker.
static func refusal_reason(nodes: Array, doc: GSTDocument, picker_open: bool) -> String:
	if canvas_items(nodes).is_empty():
		return REASON_NO_CANVAS_ITEM
	if doc == null or doc.current_path.is_empty():
		return REASON_UNSAVED
	if doc.stack != null and doc.stack.coord_space == GSTStack.CoordSpace.LOCAL:
		return REASON_LOCAL_SPACE
	if picker_open:
		return REASON_PICKER_OPEN
	return ""


## Sets `material` on every CanvasItem in `nodes` as one action on the scene's
## undo history; returns the number of nodes assigned. Registers nothing when
## `nodes` holds no CanvasItem. Snapshots fit values before writing per-node
## `fit_values` when `active_fit` is true, skipping equal values. Otherwise,
## clears only non-default overrides. Undo restores prior values or declared
## defaults for unset values; no fit write uses null.
## Wired-by: gst_main_panel.gd _assign_to_selection.
static func assign(nodes: Array, material: Material, undo_redo: EditorUndoRedoManager, fit_values: Dictionary = {}, active_fit: bool = false) -> int:
	var items: Array[CanvasItem] = canvas_items(nodes)
	if items.is_empty():
		return 0
	var snapshots: Dictionary = {}
	for item: CanvasItem in items:
		var values: Dictionary = fit_values.get(item, {})
		var changes: Array[Dictionary] = []
		for entry: Array in [[GSTUniformNames.FIT_FRAME, Vector4.ZERO, "frame"], [GSTUniformNames.FIT_RECT, Vector4(0, 0, 1, 1), "rect"]]:
			var previous: Variant = item.get_instance_shader_parameter(entry[0])
			var target: Vector4 = values.get(entry[2], entry[1])
			var write: bool = not (previous is Vector4 and previous == target) if active_fit else previous is Vector4 and previous != entry[1]
			if write:
				changes.append({"name": entry[0], "new": target, "old": previous if previous is Vector4 else entry[1]})
		snapshots[item] = {"material": item.material, "changes": changes}
	undo_redo.create_action(ACTION_NAME, UndoRedo.MERGE_DISABLE, items[0])
	for item: CanvasItem in items:
		var snapshot: Dictionary = snapshots[item]
		if active_fit:
			undo_redo.add_do_property(item, &"material", material)
		else:
			undo_redo.add_undo_property(item, &"material", snapshot.material)
		for change: Dictionary in snapshot.changes:
			undo_redo.add_do_method(item, &"set_instance_shader_parameter", change.name, change.new)
			undo_redo.add_undo_method(item, &"set_instance_shader_parameter", change.name, change.old)
		if active_fit:
			undo_redo.add_undo_property(item, &"material", snapshot.material)
		else:
			undo_redo.add_do_property(item, &"material", material)
	undo_redo.commit_action()
	return items.size()
