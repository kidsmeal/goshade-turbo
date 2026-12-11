extends GSTTestBase

## Field taps phase 7: GSTUndo warp and add-below paths run tap validation
## through GSTStackOps (docs/dev/FIELD_TAPS_reviewed.md sections 6 and 11).
## A refused edit leaves the layer list, next_id and history untouched; an
## accepted add is one action whose undo and redo keep the same instance.
## Stacks wire slots directly so they can be built in states the edit paths
## would refuse.


func _lib() -> GSTLibrary:
	var lib: GSTLibrary = GSTLibrary.new()
	lib.scan()
	return lib


func _add(stack: GSTStack, entry_id: String, lib: GSTLibrary) -> GSTLayer:
	var entry: GSTManifestEntry = lib.get_entry(entry_id)
	var layer: GSTLayer = GSTStackOps.add_layer(stack, entry_id, entry.kind_out, entry.coord)
	layer.manifest = entry
	return layer


func _undo_for(stack: GSTStack, lib: GSTLibrary, history: UndoRedo) -> GSTUndo:
	return GSTUndo.new(history, stack, lib, Callable(), Callable())


## texture l0, invert l1 (x = texture), pixelate l2 with an empty source slot.
func _operator_under_filter(lib: GSTLibrary) -> GSTStack:
	var stack: GSTStack = GSTStack.new()
	var tex: GSTLayer = _add(stack, "source/texture", lib)
	var op: GSTLayer = _add(stack, "fieldops/invert", lib)
	op.slots["x"] = tex.id
	_add(stack, "filter/pixelate", lib)
	return stack


## texture l0, fbm l1, pixelate l2 over fbm. The tapping closure is {l1}.
func _tapped_generator(lib: GSTLibrary) -> GSTStack:
	var stack: GSTStack = GSTStack.new()
	_add(stack, "source/texture", lib)
	var gen: GSTLayer = _add(stack, "generative/fbm", lib)
	var filter: GSTLayer = _add(stack, "filter/pixelate", lib)
	filter.slots["source"] = gen.id
	return stack


func _snapshot(stack: GSTStack) -> String:
	var parts: Array[String] = []
	for layer: GSTLayer in stack.layers:
		parts.append("%s:%s:%s" % [String(layer.id), layer.entry, str(layer.slots)])
		if layer.coord != null:
			parts.append("w=%s/%s" % [String(layer.coord.warp_x), String(layer.coord.warp_y)])
	return "%d|%s" % [stack.next_id, ";".join(parts)]


func test_add_below_refuses_an_operator_that_inherits_a_texture_under_a_filter() -> void:
	var lib: GSTLibrary = _lib()
	var stack: GSTStack = _operator_under_filter(lib)
	var history: UndoRedo = UndoRedo.new()
	var undo: GSTUndo = _undo_for(stack, lib, history)
	var before: String = _snapshot(stack)
	var actions: int = history.get_history_count()
	var result: Dictionary = undo.add_layer_below_and_wire(&"2", "fieldops/invert", "source")
	assert_false(result["ok"], "operator inheriting source/texture under a filter is refused")
	assert_true(String(result["reason"]).contains("texture"), "reason names the texture rule: %s" % result["reason"])
	assert_eq(stack.layers.size(), 3, "layer count unchanged")
	assert_eq(_snapshot(stack), before, "layers, slots and next_id unchanged")
	assert_eq(history.get_history_count(), actions, "no history action")
	history.free()


func test_add_below_accepts_a_generator_under_a_filter_as_one_undoable_action() -> void:
	var lib: GSTLibrary = _lib()
	var stack: GSTStack = _operator_under_filter(lib)
	var history: UndoRedo = UndoRedo.new()
	var undo: GSTUndo = _undo_for(stack, lib, history)
	var before: String = _snapshot(stack)
	var actions: int = history.get_history_count()
	var result: Dictionary = undo.add_layer_below_and_wire(&"2", "generative/fbm", "source")
	assert_true(result["ok"], "a generator has no inputs and adds no violation: %s" % result["reason"])
	assert_eq(history.get_history_count(), actions + 1, "one action")
	assert_eq(stack.layers.size(), 4, "layer added")
	var added: GSTLayer = stack.layers[2]
	assert_eq(added.entry, "generative/fbm", "new layer sits directly below the anchor")
	assert_eq(stack.layers[3].slots["source"], added.id, "anchor slot wired to the new layer")
	history.undo()
	assert_eq(stack.layers.size(), 3, "undo removes the layer")
	assert_eq(stack.layers[2].slots.has("source"), false, "undo restores the empty slot")
	history.redo()
	assert_true(stack.layers[2] == added, "redo restores the same instance")
	assert_eq(stack.layers[3].slots["source"], added.id, "redo rewires the anchor")
	assert_true(before != _snapshot(stack), "stack changed after redo")
	history.free()


func test_add_below_accepts_a_texture_source_under_a_filter() -> void:
	var lib: GSTLibrary = _lib()
	var stack: GSTStack = _operator_under_filter(lib)
	var history: UndoRedo = UndoRedo.new()
	var result: Dictionary = _undo_for(stack, lib, history).add_layer_below_and_wire(&"2", "source/screen", "source")
	assert_true(result["ok"], "a source under a filter is not a tap: %s" % result["reason"])
	result = _undo_for(stack, lib, history).add_layer_below_and_wire(&"2", "source/image", "source")
	assert_true(result["ok"], "source/image under a filter is accepted: %s" % result["reason"])
	history.free()


func test_add_below_wire_to_a_non_filter_slot_is_not_refused_without_a_violation() -> void:
	var lib: GSTLibrary = _lib()
	var stack: GSTStack = GSTStack.new()
	_add(stack, "source/texture", lib)
	var op: GSTLayer = _add(stack, "fieldops/invert", lib)
	var history: UndoRedo = UndoRedo.new()
	var result: Dictionary = _undo_for(stack, lib, history).add_layer_below_and_wire(op.id, "color/fill", "x")
	assert_true(result["ok"], "no tapping filter, no violation: %s" % result["reason"])
	assert_eq(history.get_history_count(), 1, "one action")
	history.free()


func test_warp_add_refuses_an_operator_that_pulls_a_texture_into_a_closure() -> void:
	var lib: GSTLibrary = _lib()
	var stack: GSTStack = _tapped_generator(lib)
	var history: UndoRedo = UndoRedo.new()
	var undo: GSTUndo = _undo_for(stack, lib, history)
	var before: String = _snapshot(stack)
	var actions: int = history.get_history_count()
	var result: Dictionary = undo.add_layer_below_and_wire_warp(&"1", "fieldops/invert", "x")
	assert_false(result["ok"], "the new operator inherits source/texture into the filter's closure")
	assert_true(String(result["reason"]).contains("texture"), "reason names the texture rule: %s" % result["reason"])
	assert_eq(_snapshot(stack), before, "layers, warps and next_id unchanged")
	assert_eq(history.get_history_count(), actions, "no history action")
	history.free()


func test_warp_add_accepts_a_generator_and_undo_restores_the_same_instance() -> void:
	var lib: GSTLibrary = _lib()
	var stack: GSTStack = _tapped_generator(lib)
	var history: UndoRedo = UndoRedo.new()
	var undo: GSTUndo = _undo_for(stack, lib, history)
	var result: Dictionary = undo.add_layer_below_and_wire_warp(&"1", "generative/fbm", "x")
	assert_true(result["ok"], "a generator warp adds no violation: %s" % result["reason"])
	assert_eq(history.get_history_count(), 1, "one action")
	var added: GSTLayer = stack.layers[1]
	assert_eq(added.entry, "generative/fbm", "new layer sits below the anchor")
	assert_eq(stack.layers[2].coord.warp_x, added.id, "warp_x wired")
	history.undo()
	assert_eq(stack.layers.size(), 3, "undo removes the layer")
	assert_eq(stack.layers[1].coord.warp_x, &"", "undo clears the warp")
	history.redo()
	assert_true(stack.layers[1] == added, "redo restores the same instance")
	history.free()


func test_assign_warp_refuses_a_target_that_adds_a_violation() -> void:
	var lib: GSTLibrary = _lib()
	var stack: GSTStack = _tapped_generator(lib)
	var history: UndoRedo = UndoRedo.new()
	var undo: GSTUndo = _undo_for(stack, lib, history)
	var before: String = _snapshot(stack)
	var result: Dictionary = undo.assign_warp(&"1", "x", &"0")
	assert_false(result["ok"], "warping the filter's closure from source/texture is refused")
	assert_true(String(result["reason"]).contains("texture"), "reason names the texture rule: %s" % result["reason"])
	assert_eq(_snapshot(stack), before, "warp unchanged")
	assert_eq(history.get_history_count(), 0, "no history action")
	history.free()


func test_assign_warp_keeps_the_structural_refusals_and_accepts_a_legal_target() -> void:
	var lib: GSTLibrary = _lib()
	var stack: GSTStack = GSTStack.new()
	var base: GSTLayer = _add(stack, "generative/fbm", lib)
	var gen: GSTLayer = _add(stack, "generative/fbm", lib)
	var op: GSTLayer = _add(stack, "fieldops/invert", lib)
	var history: UndoRedo = UndoRedo.new()
	var undo: GSTUndo = _undo_for(stack, lib, history)
	assert_false(undo.assign_warp(gen.id, "x", op.id)["ok"], "forward reference refused")
	assert_false(undo.assign_warp(gen.id, "q", base.id)["ok"], "unknown axis refused")
	assert_false(undo.assign_warp(op.id, "x", base.id)["ok"], "layer without a coord block refused")
	assert_false(undo.assign_warp(gen.id, "x", &"99")["ok"], "missing target refused")
	assert_eq(history.get_history_count(), 0, "refusals register no action")
	var result: Dictionary = undo.assign_warp(gen.id, "x", base.id)
	assert_true(result["ok"], "a legal earlier target is accepted: %s" % result["reason"])
	assert_eq(history.get_history_count(), 1, "one action")
	history.undo()
	assert_eq(gen.coord.warp_x, &"", "undo restores the empty warp")
	history.free()


func test_predictor_leaves_the_live_stack_untouched() -> void:
	var lib: GSTLibrary = _lib()
	var stack: GSTStack = _operator_under_filter(lib)
	var before: String = _snapshot(stack)
	var refused: Dictionary = GSTStackOps.validate_add_below(stack, &"2", "fieldops/invert", "source", false, lib)
	var accepted: Dictionary = GSTStackOps.validate_add_below(stack, &"2", "generative/fbm", "source", false, lib)
	assert_false(refused["ok"], "operator over texture refused")
	assert_true(accepted["ok"], "generator accepted: %s" % accepted["reason"])
	assert_eq(_snapshot(stack), before, "validate_add_below never mutates the live stack")


func test_predictor_refuses_only_a_violation_the_add_introduces() -> void:
	var lib: GSTLibrary = _lib()
	var stack: GSTStack = GSTStack.new()
	var tex: GSTLayer = _add(stack, "source/texture", lib)
	var existing: GSTLayer = _add(stack, "fieldops/invert", lib)
	existing.slots["x"] = tex.id
	var broken: GSTLayer = _add(stack, "filter/pixelate", lib)
	broken.slots["source"] = existing.id
	assert_false(GSTStackOps.tap_violation(stack, lib)["ok"], "setup: the stack already holds a violation")
	_add(stack, "source/texture", lib)
	var anchor: GSTLayer = _add(stack, "filter/box_blur", lib)
	var accepted: Dictionary = GSTStackOps.validate_add_below(stack, anchor.id, "generative/fbm", "source", false, lib)
	assert_true(accepted["ok"], "an add that introduces no new triple is accepted: %s" % accepted["reason"])
	var refused: Dictionary = GSTStackOps.validate_add_below(stack, anchor.id, "fieldops/invert", "source", false, lib)
	assert_false(refused["ok"], "an operator inheriting the second texture adds a new triple")
	assert_true(String(refused["reason"]).begins_with("box_blur (l%s)" % String(anchor.id)), "reason names the new offender first: %s" % refused["reason"])


func test_predictor_refuses_unknown_inputs() -> void:
	var lib: GSTLibrary = _lib()
	var stack: GSTStack = _operator_under_filter(lib)
	assert_false(GSTStackOps.validate_add_below(stack, &"99", "generative/fbm", "source", false, lib)["ok"], "unknown anchor refused")
	assert_false(GSTStackOps.validate_add_below(stack, &"2", "no/such_entry", "source", false, lib)["ok"], "unknown entry refused")
	assert_false(GSTStackOps.validate_add_below(stack, &"2", "generative/fbm", "source", false, null)["ok"], "null library refused")


func test_warp_predictor_refuses_a_texture_inheriting_operator() -> void:
	var lib: GSTLibrary = _lib()
	var stack: GSTStack = _tapped_generator(lib)
	assert_false(GSTStackOps.validate_add_below(stack, &"1", "fieldops/invert", "x", true, lib)["ok"], "warp add of an operator over texture refused")
	assert_true(GSTStackOps.validate_add_below(stack, &"1", "generative/fbm", "y", true, lib)["ok"], "warp add of a generator accepted")


func test_add_below_refuses_a_filter_whose_inherited_input_would_be_dropped() -> void:
	var lib: GSTLibrary = _lib()
	var stack: GSTStack = _operator_under_filter(lib)
	var predicted: Dictionary = GSTStackOps.validate_add_below(stack, &"2", "filter/box_blur", "source", false, lib)
	assert_false(predicted["ok"], "box_blur over the texture-reading operator would be added with an empty input")
	assert_true(String(predicted["reason"]).contains("texture"), "reason is the inherited wiring's violation: %s" % predicted["reason"])
	var history: UndoRedo = UndoRedo.new()
	var undo: GSTUndo = _undo_for(stack, lib, history)
	var before: String = _snapshot(stack)
	var result: Dictionary = undo.add_layer_below_and_wire(&"2", "filter/box_blur", "source")
	assert_false(result["ok"], "add_layer_below_and_wire refuses the dropped-input filter")
	assert_eq(result["reason"], predicted["reason"], "same reason as the predictor")
	assert_eq(_snapshot(stack), before, "layers, slots and next_id unchanged")
	assert_eq(history.get_history_count(), 0, "no history action")
	history.free()


func test_dropped_input_rule_leaves_other_entries_and_clean_filters_alone() -> void:
	var lib: GSTLibrary = _lib()
	var stack: GSTStack = _operator_under_filter(lib)
	assert_true(GSTStackOps.validate_add_below(stack, &"2", "generative/fbm", "source", false, lib)["ok"], "generator unaffected")
	assert_true(GSTStackOps.validate_add_below(stack, &"2", "source/image", "source", false, lib)["ok"], "source/image unaffected")
	assert_false(GSTStackOps.validate_add_below(stack, &"2", "fieldops/invert", "source", false, lib)["ok"], "operator still refused by the existing delta check")
	var clean: GSTStack = _tapped_generator(lib)
	assert_true(GSTStackOps.validate_add_below(clean, &"2", "filter/box_blur", "source", false, lib)["ok"], "a filter whose inheritance passes is accepted")
	var bottom: GSTStack = GSTStack.new()
	var filter: GSTLayer = _add(bottom, "filter/pixelate", lib)
	assert_true(GSTStackOps.validate_add_below(bottom, filter.id, "filter/box_blur", "source", false, lib)["ok"], "a filter with no layer below it is accepted")
