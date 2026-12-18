extends GSTTestBase

## GSTApply.refusal_reason and GSTApply.canvas_items (V0_3 plan phase 11,
## decision 42, plan B9 and B10). The strings are the approved B10 mockup text.

const CLOUDS_PATH: String = "res://addons/goshade_turbo/recipes/clouds.tres"
const NOTHING_SELECTED: String = "Apply: select a Sprite2D, Control or other CanvasItem in the scene."
const UNSAVED: String = "Apply: save the stack first."
const LOCAL_SPACE: String = "Apply: local coord space needs a per-node rect size, which a shared material cannot hold."
const PICKER_OPEN: String = "Apply: close the picker first."


## A document holding the shipped clouds recipe, saved under a stored path
## unless `saved` is false.
func _document(coord_space: GSTStack.CoordSpace, saved: bool) -> GSTDocument:
	var lib: GSTLibrary = GSTLibrary.new()
	lib.scan()
	var loaded: Dictionary = GSTStackIO.load(CLOUDS_PATH, lib)
	assert_true(loaded["ok"], "clouds recipe loads: %s" % loaded["reason"])
	var stack: GSTStack = loaded["stack"]
	stack.coord_space = coord_space
	var document: GSTDocument = GSTDocument.new()
	document.stack = stack
	if saved:
		document.current_path = "res://sandbox/stacks/clouds_apply_refusal.tres"
	return document


func _free_all(nodes: Array[Node]) -> void:
	for node: Node in nodes:
		node.free()


func test_enabled_when_everything_holds() -> void:
	var document: GSTDocument = _document(GSTStack.CoordSpace.UV, true)
	var nodes: Array[Node] = [Sprite2D.new()]
	assert_eq(GSTApply.refusal_reason(nodes, document, false), "", "a saved uv stack with a Sprite2D selected has no refusal")
	document.stack.coord_space = GSTStack.CoordSpace.SCREEN_UV
	assert_eq(GSTApply.refusal_reason(nodes, document, false), "", "screen_uv has no refusal")
	_free_all(nodes)
	document.teardown()


func test_nothing_selected_is_a_canvas_item() -> void:
	var document: GSTDocument = _document(GSTStack.CoordSpace.UV, true)
	var empty: Array[Node] = []
	assert_eq(GSTApply.refusal_reason(empty, document, false), NOTHING_SELECTED, "an empty selection refuses")
	var non_canvas: Array[Node] = [Node3D.new(), Node.new()]
	assert_eq(GSTApply.refusal_reason(non_canvas, document, false), NOTHING_SELECTED, "a selection with no CanvasItem refuses")
	_free_all(non_canvas)
	var mixed: Array[Node] = [Node3D.new(), Label.new()]
	assert_eq(GSTApply.refusal_reason(mixed, document, false), "", "one CanvasItem in a mixed selection is enough")
	_free_all(mixed)
	document.teardown()


func test_unsaved_stack_refuses() -> void:
	var document: GSTDocument = _document(GSTStack.CoordSpace.UV, false)
	var nodes: Array[Node] = [TextureRect.new()]
	assert_eq(GSTApply.refusal_reason(nodes, document, false), UNSAVED, "a stack never saved to a .tres refuses")
	assert_eq(GSTApply.refusal_reason(nodes, null, false), UNSAVED, "no document refuses as unsaved")
	document.mark_baseline()
	document.stack.layers[0].label = "edited after baseline"
	document.current_path = "res://sandbox/stacks/clouds_apply_refusal.tres"
	assert_true(document.is_dirty(), "the document holds unsaved edits")
	assert_eq(GSTApply.refusal_reason(nodes, document, false), "", "unsaved edits do not refuse (B9)")
	_free_all(nodes)
	document.teardown()


func test_local_coord_space_refuses() -> void:
	var document: GSTDocument = _document(GSTStack.CoordSpace.LOCAL, true)
	var nodes: Array[Node] = [Sprite2D.new()]
	assert_eq(GSTApply.refusal_reason(nodes, document, false), LOCAL_SPACE, "a local stack refuses with the shared-material reason")
	_free_all(nodes)
	document.teardown()


func test_open_picker_refuses() -> void:
	var document: GSTDocument = _document(GSTStack.CoordSpace.UV, true)
	var nodes: Array[Node] = [Sprite2D.new()]
	assert_eq(GSTApply.refusal_reason(nodes, document, true), PICKER_OPEN, "an open picker refuses")
	_free_all(nodes)
	document.teardown()


func test_first_match_wins() -> void:
	var local_unsaved: GSTDocument = _document(GSTStack.CoordSpace.LOCAL, false)
	var empty: Array[Node] = []
	assert_eq(GSTApply.refusal_reason(empty, local_unsaved, true), NOTHING_SELECTED, "selection outranks save, local and picker")
	var nodes: Array[Node] = [Sprite2D.new()]
	assert_eq(GSTApply.refusal_reason(nodes, local_unsaved, true), UNSAVED, "unsaved outranks local and picker")
	local_unsaved.current_path = "res://sandbox/stacks/clouds_apply_refusal.tres"
	assert_eq(GSTApply.refusal_reason(nodes, local_unsaved, true), LOCAL_SPACE, "local outranks the picker")
	local_unsaved.stack.coord_space = GSTStack.CoordSpace.UV
	assert_eq(GSTApply.refusal_reason(nodes, local_unsaved, true), PICKER_OPEN, "the picker is last")
	_free_all(nodes)
	local_unsaved.teardown()


func test_canvas_items_skips_other_nodes() -> void:
	var sprite: Sprite2D = Sprite2D.new()
	var label: Label = Label.new()
	var nodes: Array[Node] = [sprite, Node3D.new(), label, Node.new()]
	var items: Array[CanvasItem] = GSTApply.canvas_items(nodes)
	assert_eq(items.size(), 2, "two CanvasItems out of four nodes")
	assert_true(items.has(sprite) and items.has(label), "the Sprite2D and the Label are kept")
	_free_all(nodes)


func test_document_stores_no_export_path_by_default() -> void:
	var document: GSTDocument = GSTDocument.new()
	assert_eq(document.export_path, "", "a new document has no stored export path")
	document.teardown()


func test_embedded_texture_params_are_flagged() -> void:
	var document: GSTDocument = _document(GSTStack.CoordSpace.UV, true)
	var stack: GSTStack = document.stack
	assert_false(GSTApply.has_unsaved_texture(stack), "the shipped clouds recipe holds only file textures")
	var ramp_layer: GSTLayer = null
	for layer: GSTLayer in stack.layers:
		if layer.entry == "color/ramp_texture":
			ramp_layer = layer
	assert_not_null(ramp_layer, "clouds has a ramp_texture layer")
	ramp_layer.params["ramp"] = GradientTexture1D.new()
	assert_true(GSTApply.has_unsaved_texture(stack), "a texture with no resource_path is flagged")
	var subresource: GradientTexture1D = GradientTexture1D.new()
	subresource.resource_path = "res://sandbox/stacks/clouds_apply_refusal.tres::GradientTexture1D_1"
	ramp_layer.params["ramp"] = subresource
	assert_true(GSTApply.has_unsaved_texture(stack), "a :: sub-resource is flagged")
	ramp_layer.params["ramp"] = load("res://addons/goshade_turbo/ramps/sunset.tres")
	assert_false(GSTApply.has_unsaved_texture(stack), "a file texture is not flagged")
	assert_false(GSTApply.has_unsaved_texture(null), "a null stack is not flagged")
	document.teardown()
