extends GSTTestBase

## V0_3 decision 44 (plan phase 6): source/texture and source/screen carry a
## coord block. Every GSTUndo add path creates an identity block; an old layer
## with a null block gains its block in one undo action on the first coord edit
## or warp assignment, and undo returns it to null. Real shipped manifests and
## sandbox stacks.

const SOURCES: Array[String] = ["source/texture", "source/screen"]
const REF_STACKS: Array[String] = [
	"res://sandbox/stacks/ref_source_texture.tres",
	"res://sandbox/stacks/ref_source_screen.tres",
]

var _histories: Array[UndoRedo] = []


func _scanned_library() -> GSTLibrary:
	var lib: GSTLibrary = GSTLibrary.new()
	lib.scan()
	return lib


func _undo_for(stack: GSTStack, lib: GSTLibrary) -> GSTUndo:
	var history: UndoRedo = UndoRedo.new()
	_histories.append(history)
	return GSTUndo.new(history, stack, lib, Callable(), Callable())


## UndoRedo is an Object; the runner exits with leaked-resource ERROR lines
## unless every history is freed.
func _release_histories() -> void:
	for history: UndoRedo in _histories:
		history.free()
	_histories.clear()


func _is_identity(block: GSTCoordBlock) -> bool:
	var identity: GSTCoordBlock = GSTCoordBlock.new()
	return block != null and block.scale == identity.scale and block.offset == identity.offset and is_equal_approx(block.rotation, identity.rotation) and block.scroll == identity.scroll and block.warp_x == identity.warp_x and block.warp_y == identity.warp_y and is_equal_approx(block.warp_strength, identity.warp_strength)


func _schema_of(stack: GSTStack, lib: GSTLibrary) -> int:
	var json: JSON = JSON.new()
	json.parse(GSTHeader.header_line(stack, lib).trim_prefix("// stack: "))
	return int((json.get_data() as Dictionary).get("schema", -1))


## One layer with a null block, the stored form of every pre-v0.3 stack.
func _old_source(stack: GSTStack, entry: String) -> GSTLayer:
	var layer: GSTLayer = GSTStackOps.add_layer(stack, entry, GSTLayer.Kind.COLOR, false)
	stack.output_color = layer.id
	return layer


func test_manifests_declare_a_coord_block() -> void:
	var lib: GSTLibrary = _scanned_library()
	for entry_id: String in SOURCES:
		assert_true(lib.get_entry(entry_id).coord, "%s declares coord" % entry_id)


func test_add_layer_for_ui_creates_an_identity_block() -> void:
	var lib: GSTLibrary = _scanned_library()
	for entry_id: String in SOURCES:
		var stack: GSTStack = GSTStack.new()
		var result: Dictionary = _undo_for(stack, lib).add_layer_for_ui(entry_id)
		assert_true(result["ok"], "%s adds: %s" % [entry_id, result["reason"]])
		assert_true(_is_identity((result["layer"] as GSTLayer).coord), "%s add_layer_for_ui block is identity" % entry_id)
	_release_histories()


func test_add_layer_creates_an_identity_block() -> void:
	var lib: GSTLibrary = _scanned_library()
	for entry_id: String in SOURCES:
		var stack: GSTStack = GSTStack.new()
		var layer: GSTLayer = _undo_for(stack, lib).add_layer(entry_id, GSTLayer.Kind.COLOR, false)
		assert_true(_is_identity(layer.coord), "%s add_layer block is identity" % entry_id)
	_release_histories()


func test_add_layer_below_and_wire_creates_an_identity_block() -> void:
	var lib: GSTLibrary = _scanned_library()
	for entry_id: String in SOURCES:
		var stack: GSTStack = GSTStack.new()
		var undo: GSTUndo = _undo_for(stack, lib)
		undo.add_layer_for_ui("generative/fbm")
		var anchor: GSTLayer = undo.add_layer_for_ui("filter/dither")["layer"]
		var result: Dictionary = undo.add_layer_below_and_wire(anchor.id, entry_id, "source")
		assert_true(result["ok"], "%s adds below: %s" % [entry_id, result.get("reason", "")])
		if not result["ok"]:
			continue
		var added: GSTLayer = GSTStackOps.find_layer(stack, anchor.slots["source"])
		assert_eq(added.entry, entry_id, "%s is wired into the anchor" % entry_id)
		assert_true(_is_identity(added.coord), "%s below-add block is identity" % entry_id)
	_release_histories()


func test_add_layer_below_and_wire_warp_creates_an_identity_block() -> void:
	var lib: GSTLibrary = _scanned_library()
	for entry_id: String in SOURCES:
		var stack: GSTStack = GSTStack.new()
		var undo: GSTUndo = _undo_for(stack, lib)
		var generator: GSTLayer = undo.add_layer_for_ui("generative/fbm")["layer"]
		var result: Dictionary = undo.add_layer_below_and_wire_warp(generator.id, entry_id, "x")
		assert_true(result["ok"], "%s warp-adds: %s" % [entry_id, result.get("reason", "")])
		if not result["ok"]:
			continue
		var added: GSTLayer = GSTStackOps.find_layer(stack, generator.coord.warp_x)
		assert_true(_is_identity(added.coord), "%s warp-add block is identity" % entry_id)
	_release_histories()


func test_new_source_layer_writes_schema_4() -> void:
	var lib: GSTLibrary = _scanned_library()
	for entry_id: String in SOURCES:
		var stack: GSTStack = GSTStack.new()
		_undo_for(stack, lib).add_layer_for_ui(entry_id)
		assert_eq(_schema_of(stack, lib), 4, "%s with a block writes schema 4" % entry_id)
		var old_stack: GSTStack = GSTStack.new()
		_old_source(old_stack, entry_id)
		assert_eq(_schema_of(old_stack, lib), 2, "%s with a null block keeps schema 2" % entry_id)
	_release_histories()


func test_new_source_layer_codegen_compiles_with_the_block() -> void:
	var lib: GSTLibrary = _scanned_library()
	for entry_id: String in SOURCES:
		var stack: GSTStack = GSTStack.new()
		var layer: GSTLayer = _undo_for(stack, lib).add_layer_for_ui(entry_id)["layer"]
		var result: GSTCodegenResult = GSTCodegen.generate_result(stack, lib)
		assert_true(result.ok(), "%s codegen: %s" % [entry_id, result.error])
		assert_true(result.code.contains("vec2 coord%s = gst_transform(" % layer.id), "%s emits the coord local" % entry_id)
		assert_true(GSTShaderCompile.compiles(result.code, true), "%s compiles:\n%s" % [entry_id, result.code])
	_release_histories()


func test_first_coord_edit_creates_the_block_in_one_action() -> void:
	var lib: GSTLibrary = _scanned_library()
	for entry_id: String in SOURCES:
		var stack: GSTStack = GSTStack.new()
		var layer: GSTLayer = _old_source(stack, entry_id)
		var undo: GSTUndo = _undo_for(stack, lib)
		var history: UndoRedo = _histories[_histories.size() - 1]
		var before: String = GSTDocument.compute_fingerprint(stack)
		var block: GSTCoordBlock = GSTCoordBlock.new()
		block.scale = Vector2(2.0, 3.0)
		var result: Dictionary = undo.commit_null_block_edit(layer.id, block, &"scale", Vector2.ONE, Vector2(2.0, 3.0))
		assert_true(result["ok"], "%s edit commits: %s" % [entry_id, result["reason"]])
		assert_true(layer.coord == block, "%s edit stores the block" % entry_id)
		assert_eq(layer.coord.scale, Vector2(2.0, 3.0), "%s block holds the edit" % entry_id)
		assert_true(GSTDocument.compute_fingerprint(stack) != before, "%s fingerprint changes" % entry_id)
		history.undo()
		assert_null(layer.coord, "%s one undo returns coord to null" % entry_id)
		assert_eq(GSTDocument.compute_fingerprint(stack), before, "%s fingerprint is restored" % entry_id)
		assert_false(history.has_undo(), "%s the edit was one action" % entry_id)
		history.redo()
		assert_true(layer.coord == block and layer.coord.scale == Vector2(2.0, 3.0), "%s redo restores the block and the edit" % entry_id)
	_release_histories()


func test_first_edit_commit_reports_a_missing_layer() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = GSTStack.new()
	var undo: GSTUndo = _undo_for(stack, lib)
	var result: Dictionary = undo.commit_null_block_edit(&"9", GSTCoordBlock.new(), &"scale", Vector2.ONE, Vector2.ONE)
	assert_false(result["ok"], "a missing layer is refused")
	assert_false(_histories[0].has_undo(), "a refused edit registers no action")
	_release_histories()


func test_warp_assignment_on_a_null_block_creates_the_block_and_the_warp_in_one_action() -> void:
	var lib: GSTLibrary = _scanned_library()
	for entry_id: String in SOURCES:
		var stack: GSTStack = GSTStack.new()
		var warp: GSTLayer = GSTStackOps.add_layer(stack, "generative/fbm", GSTLayer.Kind.FIELD, true)
		var layer: GSTLayer = GSTStackOps.add_layer(stack, entry_id, GSTLayer.Kind.COLOR, false)
		stack.output_color = layer.id
		var undo: GSTUndo = _undo_for(stack, lib)
		var history: UndoRedo = _histories[_histories.size() - 1]
		var before: String = GSTDocument.compute_fingerprint(stack)
		var result: Dictionary = undo.assign_warp(layer.id, "x", warp.id)
		assert_true(result["ok"], "%s warp assigns: %s" % [entry_id, result["reason"]])
		assert_not_null(layer.coord, "%s assignment creates the block" % entry_id)
		assert_eq(layer.coord.warp_x, warp.id, "%s warp_x is set" % entry_id)
		assert_eq(layer.coord.scale, Vector2.ONE, "%s other block fields stay identity" % entry_id)
		history.undo()
		assert_null(layer.coord, "%s one undo returns coord to null" % entry_id)
		assert_eq(GSTDocument.compute_fingerprint(stack), before, "%s fingerprint is restored" % entry_id)
		assert_false(history.has_undo(), "%s assignment was one action" % entry_id)
		history.redo()
		assert_eq(layer.coord.warp_x, warp.id, "%s redo restores the warp" % entry_id)
	_release_histories()


func test_clearing_a_warp_on_a_null_block_registers_nothing() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = GSTStack.new()
	var layer: GSTLayer = _old_source(stack, "source/texture")
	var undo: GSTUndo = _undo_for(stack, lib)
	var result: Dictionary = undo.assign_warp(layer.id, "x", &"")
	assert_true(result["ok"], "clearing an unset warp is allowed")
	assert_null(layer.coord, "the block stays null")
	assert_false(_histories[0].has_undo(), "no action is registered")
	_release_histories()


func test_validate_warp_assignment_treats_a_null_block_source_as_identity() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = GSTStack.new()
	var warp: GSTLayer = GSTStackOps.add_layer(stack, "generative/fbm", GSTLayer.Kind.FIELD, true)
	var layer: GSTLayer = _old_source(stack, "source/texture")
	var ok: Dictionary = GSTStackOps.validate_warp_assignment(stack, layer.id, "x", warp.id, lib)
	assert_true(ok["ok"], "a null-block source accepts an earlier warp: %s" % ok["reason"])
	assert_null(layer.coord, "validation leaves the block null")
	var forward: Dictionary = GSTStackOps.validate_warp_assignment(stack, warp.id, "x", layer.id, lib)
	assert_false(forward["ok"], "a later layer is still refused")
	var late: GSTStack = GSTStack.new()
	var early_source: GSTLayer = _old_source(late, "source/screen")
	var late_warp: GSTLayer = GSTStackOps.add_layer(late, "generative/fbm", GSTLayer.Kind.FIELD, true)
	var refused: Dictionary = GSTStackOps.validate_warp_assignment(late, early_source.id, "x", late_warp.id, lib)
	assert_false(refused["ok"], "a warp from a later layer is refused for a null-block source")
	assert_null(early_source.coord, "a refusal leaves the block null")


func test_a_null_block_non_source_still_has_no_coord_block() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = GSTStack.new()
	var warp: GSTLayer = GSTStackOps.add_layer(stack, "generative/fbm", GSTLayer.Kind.FIELD, true)
	var dither: GSTLayer = GSTStackOps.add_layer(stack, "filter/dither", GSTLayer.Kind.COLOR, false)
	var result: Dictionary = GSTStackOps.validate_warp_assignment(stack, dither.id, "x", warp.id, lib)
	assert_false(result["ok"], "a filter without a block refuses a warp")
	assert_true(String(result["reason"]).contains("no coord block"), "reason names the missing block: %s" % result["reason"])


func test_can_bypass_refuses_sources_with_and_without_a_block() -> void:
	var lib: GSTLibrary = _scanned_library()
	for entry_id: String in SOURCES:
		var stack: GSTStack = GSTStack.new()
		var null_block: GSTLayer = _old_source(stack, entry_id)
		var with_block: GSTLayer = GSTStackOps.add_layer(stack, entry_id, GSTLayer.Kind.COLOR, true)
		for layer: GSTLayer in [null_block, with_block]:
			var check: Dictionary = GSTStackOps.can_bypass(stack, layer.id, lib)
			assert_false(check["ok"], "%s cannot be bypassed" % entry_id)
			assert_true(String(check["reason"]).contains("is a source and has no input to pass through."), "%s keeps the source reason: %s" % [entry_id, check["reason"]])


func test_add_below_warp_on_a_null_block_source_creates_block_and_layer_in_one_action() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = GSTStack.new()
	var layer: GSTLayer = _old_source(stack, "source/texture")
	var undo: GSTUndo = _undo_for(stack, lib)
	var history: UndoRedo = _histories[0]
	var result: Dictionary = undo.add_layer_below_and_wire_warp(layer.id, "generative/fbm", "x")
	assert_true(result["ok"], "warp add on a null-block source: %s" % result.get("reason", ""))
	assert_not_null(layer.coord, "the add creates the block")
	assert_eq(stack.layers.size(), 2, "the warp layer is added")
	history.undo()
	assert_null(layer.coord, "one undo returns coord to null")
	assert_eq(stack.layers.size(), 1, "one undo removes the warp layer")
	assert_false(history.has_undo(), "the add was one action")
	_release_histories()


func test_ref_source_stacks_keep_null_blocks_and_todays_sampling_lines() -> void:
	var lib: GSTLibrary = _scanned_library()
	var checked: int = 0
	for path: String in REF_STACKS:
		var loaded: Dictionary = GSTStackIO.load(path, lib)
		assert_true(loaded["ok"], "%s loads: %s" % [path, loaded.get("reason", "")])
		if not loaded["ok"]:
			continue
		var stack: GSTStack = loaded["stack"]
		for layer: GSTLayer in stack.layers:
			assert_null(layer.coord, "%s layer %s keeps a null block" % [path, String(layer.id)])
			checked += 1
		var result: GSTCodegenResult = GSTCodegen.generate_result(stack, lib)
		assert_true(result.ok(), "%s codegen: %s" % [path, result.error])
		assert_false(result.code.contains("coord%s" % stack.layers[0].id), "%s declares no coord local" % path)
		assert_eq(_schema_of(stack, lib), 2, "%s header keeps schema 2" % path)
	assert_eq(checked, REF_STACKS.size(), "checked one source layer per ref stack")
