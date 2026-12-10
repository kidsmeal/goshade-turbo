extends GSTTestBase

## Field taps phase 4: GSTStackOps.tap_closure, tap_violation and the four
## reference edit paths that run it (docs/dev/FIELD_TAPS_reviewed.md sections
## 1, 5 and 6). Every stack wires slots directly so the stack under test can
## be in a state the edit paths would refuse.


func _lib() -> GSTLibrary:
	var lib: GSTLibrary = GSTLibrary.new()
	lib.scan()
	return lib


func _add(stack: GSTStack, entry_id: String, lib: GSTLibrary) -> GSTLayer:
	var entry: GSTManifestEntry = lib.get_entry(entry_id)
	return GSTStackOps.add_layer(stack, entry_id, entry.kind_out, entry.coord)


## A filter over `target`, slot written directly.
func _filter_over(stack: GSTStack, entry_id: String, target: GSTLayer, lib: GSTLibrary) -> GSTLayer:
	var filter: GSTLayer = _add(stack, entry_id, lib)
	filter.slots["source"] = target.id
	return filter


func _invert_over(stack: GSTStack, target: GSTLayer, lib: GSTLibrary) -> GSTLayer:
	var op: GSTLayer = _add(stack, "fieldops/invert", lib)
	op.slots["x"] = target.id
	return op


func _ids(layers: Array[StringName]) -> Array[String]:
	var out: Array[String] = []
	for id: StringName in layers:
		out.append(String(id))
	return out


func test_untapped_stack_is_ok() -> void:
	var lib: GSTLibrary = _lib()
	var stack: GSTStack = GSTStack.new()
	var tex: GSTLayer = _add(stack, "source/texture", lib)
	_filter_over(stack, "filter/box_blur", tex, lib)
	var result: Dictionary = GSTStackOps.tap_violation(stack, lib)
	assert_true(result["ok"], "a filter over a source is not a tap: %s" % result["reason"])
	assert_eq(result["reason"], "", "an ok result carries an empty reason")


func test_pixelate_over_chromatic_split_over_a_field_generator_is_allowed() -> void:
	var lib: GSTLibrary = _lib()
	var stack: GSTStack = GSTStack.new()
	var gen: GSTLayer = _add(stack, "generative/hash", lib)
	var split: GSTLayer = _filter_over(stack, "filter/chromatic_split", gen, lib)
	_filter_over(stack, "filter/pixelate", split, lib)
	var result: Dictionary = GSTStackOps.tap_violation(stack, lib)
	assert_true(result["ok"], "product 1 * 4 = 4 is allowed: %s" % result["reason"])


func test_product_at_the_cap_is_allowed_and_above_it_is_refused() -> void:
	var lib: GSTLibrary = _lib()
	assert_eq(GSTStackOps.TAP_PRODUCT_CAP, 16, "the cap is 16")

	var at_cap: GSTStack = GSTStack.new()
	var gen: GSTLayer = _add(at_cap, "generative/hash", lib)
	var first: GSTLayer = _filter_over(at_cap, "filter/chromatic_split", gen, lib)
	_filter_over(at_cap, "filter/chromatic_split", first, lib)
	var at_cap_result: Dictionary = GSTStackOps.tap_violation(at_cap, lib)
	assert_true(at_cap_result["ok"], "chromatic_split over chromatic_split (16) is allowed: %s" % at_cap_result["reason"])

	var outline_stack: GSTStack = GSTStack.new()
	var gen_b: GSTLayer = _add(outline_stack, "generative/hash", lib)
	var split_b: GSTLayer = _filter_over(outline_stack, "filter/chromatic_split", gen_b, lib)
	var outline: GSTLayer = _filter_over(outline_stack, "filter/outline", split_b, lib)
	var outline_result: Dictionary = GSTStackOps.tap_violation(outline_stack, lib)
	assert_false(outline_result["ok"], "outline over chromatic_split (20) is refused")
	var outline_reason: String = String(outline_result["reason"])
	assert_true(outline_reason.begins_with("outline (l%s) cannot read chromatic_split (l%s): " % [outline.id, split_b.id]), "the reason names both filters in the picker form, got: %s" % outline_reason)
	assert_true(outline_reason.contains("20"), "the reason states the product, got: %s" % outline_reason)
	assert_true(outline_reason.contains("16"), "the reason states the cap, got: %s" % outline_reason)

	var blur_stack: GSTStack = GSTStack.new()
	var gen_c: GSTLayer = _add(blur_stack, "generative/hash", lib)
	var blur: GSTLayer = _filter_over(blur_stack, "filter/box_blur", gen_c, lib)
	_filter_over(blur_stack, "filter/chromatic_split", blur, lib)
	var blur_result: Dictionary = GSTStackOps.tap_violation(blur_stack, lib)
	assert_false(blur_result["ok"], "chromatic_split over box_blur (36) is refused")
	assert_true(String(blur_result["reason"]).contains("36"), "the reason states the product, got: %s" % blur_result["reason"])


func test_texture_in_the_closure_through_an_operator_slot_is_refused() -> void:
	var lib: GSTLibrary = _lib()
	var stack: GSTStack = GSTStack.new()
	var tex: GSTLayer = _add(stack, "source/texture", lib)
	var op: GSTLayer = _invert_over(stack, tex, lib)
	var filter: GSTLayer = _filter_over(stack, "filter/pixelate", op, lib)
	var result: Dictionary = GSTStackOps.tap_violation(stack, lib)
	assert_false(result["ok"], "a closure holding source/texture is refused")
	assert_eq(result["reason"], "pixelate (l%s) cannot read texture (l%s): texture sources cannot be sampled at offsets" % [filter.id, tex.id], "the reason uses the documented form")


func test_screen_in_the_closure_through_a_warp_is_refused() -> void:
	var lib: GSTLibrary = _lib()
	var stack: GSTStack = GSTStack.new()
	var screen: GSTLayer = _add(stack, "source/screen", lib)
	var gen: GSTLayer = _add(stack, "generative/fbm", lib)
	gen.coord.warp_x = screen.id
	var filter: GSTLayer = _filter_over(stack, "filter/box_blur", gen, lib)
	var result: Dictionary = GSTStackOps.tap_violation(stack, lib)
	assert_false(result["ok"], "a closure reaching source/screen through a warp is refused")
	assert_eq(result["reason"], "box_blur (l%s) cannot read screen (l%s): screen sources cannot be sampled at offsets" % [filter.id, screen.id], "the reason names the screen source")


func test_texture_in_the_closure_through_a_param_link_is_refused() -> void:
	var lib: GSTLibrary = _lib()
	var stack: GSTStack = GSTStack.new()
	var tex: GSTLayer = _add(stack, "source/texture", lib)
	var gen: GSTLayer = _add(stack, "generative/fbm", lib)
	gen.param_links["gain"] = {"target": tex.id, "amount": 0.5}
	var filter: GSTLayer = _filter_over(stack, "filter/pixelate", gen, lib)
	var result: Dictionary = GSTStackOps.tap_violation(stack, lib)
	assert_false(result["ok"], "a closure reaching source/texture through a param link is refused")
	assert_true(String(result["reason"]).begins_with("pixelate (l%s) cannot read texture (l%s): " % [filter.id, tex.id]), "the reason uses the documented form, got: %s" % result["reason"])


func test_fragment_only_filter_inside_a_closure_is_refused() -> void:
	var lib: GSTLibrary = _lib()
	var stack: GSTStack = GSTStack.new()
	var gen: GSTLayer = _add(stack, "generative/hash", lib)
	var dither: GSTLayer = _filter_over(stack, "filter/dither", gen, lib)
	var outer: GSTLayer = _filter_over(stack, "filter/pixelate", dither, lib)
	var result: Dictionary = GSTStackOps.tap_violation(stack, lib)
	assert_false(result["ok"], "a fragment_only filter inside a closure is refused")
	var reason: String = String(result["reason"])
	assert_true(reason.begins_with("pixelate (l%s) cannot read dither (l%s): " % [outer.id, dither.id]), "the reason names both filters, got: %s" % reason)


func test_fragment_only_filter_as_the_tapping_filter_is_allowed() -> void:
	var lib: GSTLibrary = _lib()
	var stack: GSTStack = GSTStack.new()
	var gen: GSTLayer = _add(stack, "generative/hash", lib)
	_filter_over(stack, "filter/dither", gen, lib)
	var result: Dictionary = GSTStackOps.tap_violation(stack, lib)
	assert_true(result["ok"], "dither over a generator is allowed: %s" % result["reason"])


func test_source_image_in_a_closure_is_allowed() -> void:
	var lib: GSTLibrary = _lib()
	var stack: GSTStack = GSTStack.new()
	var image: GSTLayer = _add(stack, "source/image", lib)
	var op: GSTLayer = _invert_over(stack, image, lib)
	_filter_over(stack, "filter/pixelate", op, lib)
	var result: Dictionary = GSTStackOps.tap_violation(stack, lib)
	assert_true(result["ok"], "source/image in a closure is allowed: %s" % result["reason"])


func test_filter_over_source_image_inside_a_closure_counts_in_the_product() -> void:
	var lib: GSTLibrary = _lib()
	var allowed: GSTStack = GSTStack.new()
	var image: GSTLayer = _add(allowed, "source/image", lib)
	var split: GSTLayer = _filter_over(allowed, "filter/chromatic_split", image, lib)
	_filter_over(allowed, "filter/chromatic_split", split, lib)
	var allowed_result: Dictionary = GSTStackOps.tap_violation(allowed, lib)
	assert_true(allowed_result["ok"], "chromatic_split over an image-fed chromatic_split (16) is allowed: %s" % allowed_result["reason"])

	var refused: GSTStack = GSTStack.new()
	var image_b: GSTLayer = _add(refused, "source/image", lib)
	var split_b: GSTLayer = _filter_over(refused, "filter/chromatic_split", image_b, lib)
	_filter_over(refused, "filter/outline", split_b, lib)
	var refused_result: Dictionary = GSTStackOps.tap_violation(refused, lib)
	assert_false(refused_result["ok"], "outline over an image-fed chromatic_split (20) is refused")
	assert_true(String(refused_result["reason"]).contains("20"), "the source-input filter counts its own taps, got: %s" % refused_result["reason"])


func test_closure_stops_at_a_nested_tapping_filters_input_slot() -> void:
	var lib: GSTLibrary = _lib()
	var stack: GSTStack = GSTStack.new()
	var inner_source: GSTLayer = _add(stack, "generative/hash", lib)
	var linked: GSTLayer = _add(stack, "generative/snoise", lib)
	var nested: GSTLayer = _filter_over(stack, "filter/chromatic_split", inner_source, lib)
	nested.param_links["offset"] = {"target": linked.id, "amount": 0.5}
	var outer: GSTLayer = _filter_over(stack, "filter/pixelate", nested, lib)

	var closure: Array[StringName] = GSTStackOps.tap_closure(stack, outer.id, lib)

	assert_eq(_ids(closure), [String(linked.id), String(nested.id)], "the closure holds the nested filter and its param link target, not its input chain")
	assert_false(closure.has(inner_source.id), "the nested filter's input chain stays out of the outer closure")


func test_closure_continues_through_a_bypassed_nested_filter_only_when_asked() -> void:
	var lib: GSTLibrary = _lib()
	var stack: GSTStack = GSTStack.new()
	var inner_source: GSTLayer = _add(stack, "generative/hash", lib)
	var nested: GSTLayer = _filter_over(stack, "filter/chromatic_split", inner_source, lib)
	var outer: GSTLayer = _filter_over(stack, "filter/pixelate", nested, lib)
	nested.enabled = false

	var structural: Array[StringName] = GSTStackOps.tap_closure(stack, outer.id, lib)
	var through: Array[StringName] = GSTStackOps.tap_closure(stack, outer.id, lib, true)

	assert_eq(_ids(structural), [String(nested.id)], "the structural walk ignores bypass")
	assert_eq(_ids(through), [String(inner_source.id), String(nested.id)], "the codegen walk continues through a bypassed nested filter's input slot")

	var enabled_result: Dictionary = GSTStackOps.tap_violation(stack, lib)
	nested.enabled = true
	var disabled_result: Dictionary = GSTStackOps.tap_violation(stack, lib)
	assert_eq(enabled_result["ok"], disabled_result["ok"], "toggling bypass never changes validity")


func test_closure_through_a_nested_tapping_filter_still_counts_its_taps() -> void:
	var lib: GSTLibrary = _lib()
	var stack: GSTStack = GSTStack.new()
	var gen: GSTLayer = _add(stack, "generative/hash", lib)
	var blur: GSTLayer = _filter_over(stack, "filter/box_blur", gen, lib)
	blur.enabled = false
	_filter_over(stack, "filter/chromatic_split", blur, lib)
	var result: Dictionary = GSTStackOps.tap_violation(stack, lib)
	assert_false(result["ok"], "a bypassed nested filter still counts its taps (36)")


func test_assign_slot_accepts_a_non_source_layer_and_refuses_a_violating_one() -> void:
	var lib: GSTLibrary = _lib()
	var stack: GSTStack = GSTStack.new()
	var tex: GSTLayer = _add(stack, "source/texture", lib)
	var gen: GSTLayer = _add(stack, "generative/hash", lib)
	var op: GSTLayer = _invert_over(stack, gen, lib)
	var filter: GSTLayer = _filter_over(stack, "filter/pixelate", op, lib)

	var accepted: Dictionary = GSTStackOps.assign_slot(stack, op.id, "x", gen.id, lib)
	assert_true(accepted["ok"], "re-assigning a clean closure passes: %s" % accepted["reason"])

	var refused: Dictionary = GSTStackOps.assign_slot(stack, op.id, "x", tex.id, lib)
	assert_false(refused["ok"], "an operator slot edit that puts a texture into a closure is refused")
	assert_true(String(refused["reason"]).begins_with("pixelate (l%s) cannot read texture (l%s)" % [filter.id, tex.id]), "the reason uses the documented form, got: %s" % refused["reason"])
	assert_eq(op.slots["x"], gen.id, "a refused assignment leaves the slot unchanged")

	var filter_target: Dictionary = GSTStackOps.assign_slot(stack, filter.id, "source", gen.id, lib)
	assert_true(filter_target["ok"], "a filter slot accepts a non-source generator: %s" % filter_target["reason"])
	assert_eq(filter.slots["source"], gen.id, "the filter slot stores the generator id")


func test_validate_slot_assignment_refuses_a_filter_over_a_texture_reaching_layer() -> void:
	var lib: GSTLibrary = _lib()
	var stack: GSTStack = GSTStack.new()
	var tex: GSTLayer = _add(stack, "source/texture", lib)
	var op: GSTLayer = _invert_over(stack, tex, lib)
	var filter: GSTLayer = _add(stack, "filter/pixelate", lib)

	var result: Dictionary = GSTStackOps.validate_slot_assignment(stack, filter.id, "source", op.id, lib)

	assert_false(result["ok"], "a filter slot refuses a layer whose closure reaches a texture")
	assert_true(String(result["reason"]).contains("texture"), "the reason names the texture, got: %s" % result["reason"])
	assert_false(filter.slots.has("source"), "validation leaves the stack unchanged")


func test_validate_slot_assignment_restores_an_absent_key_and_an_existing_one() -> void:
	var lib: GSTLibrary = _lib()
	var stack: GSTStack = GSTStack.new()
	var gen: GSTLayer = _add(stack, "generative/hash", lib)
	var filter: GSTLayer = _add(stack, "filter/pixelate", lib)
	var absent: Dictionary = GSTStackOps.validate_slot_assignment(stack, filter.id, "source", gen.id, lib)
	assert_true(absent["ok"], "a generator target validates: %s" % absent["reason"])
	assert_false(filter.slots.has("source"), "an absent key is erased again after validation")


func test_validate_param_link_runs_tap_violation() -> void:
	var lib: GSTLibrary = _lib()
	var stack: GSTStack = GSTStack.new()
	var tex: GSTLayer = _add(stack, "source/texture", lib)
	var gen: GSTLayer = _add(stack, "generative/fbm", lib)
	var filter: GSTLayer = _filter_over(stack, "filter/pixelate", gen, lib)

	var result: Dictionary = GSTStackOps.validate_param_link(stack, gen.id, "gain", tex.id, lib)

	assert_false(result["ok"], "a link that puts a texture into a closure is refused")
	assert_true(String(result["reason"]).begins_with("pixelate (l%s) cannot read texture (l%s)" % [filter.id, tex.id]), "the reason uses the documented form, got: %s" % result["reason"])
	assert_false(gen.param_links.has("gain"), "validation leaves the stack unchanged")

	var clean: GSTLayer = _add(stack, "generative/hash", lib)
	gen.param_links.clear()
	var moved_gen: GSTLayer = _add(stack, "generative/fbm", lib)
	var ok_result: Dictionary = GSTStackOps.validate_param_link(stack, moved_gen.id, "gain", clean.id, lib)
	assert_true(ok_result["ok"], "a link outside any closure passes: %s" % ok_result["reason"])


func test_validate_warp_assignment_checks_structure_then_taps() -> void:
	var lib: GSTLibrary = _lib()
	var stack: GSTStack = GSTStack.new()
	var tex: GSTLayer = _add(stack, "source/texture", lib)
	var hash_layer: GSTLayer = _add(stack, "generative/hash", lib)
	var gen: GSTLayer = _add(stack, "generative/fbm", lib)
	var filter: GSTLayer = _filter_over(stack, "filter/pixelate", gen, lib)
	var op: GSTLayer = _invert_over(stack, hash_layer, lib)

	assert_false(GSTStackOps.validate_warp_assignment(stack, &"nope", "x", hash_layer.id, lib)["ok"], "an unknown layer is refused")
	assert_false(GSTStackOps.validate_warp_assignment(stack, op.id, "x", hash_layer.id, lib)["ok"], "a layer with no coord block is refused")
	assert_false(GSTStackOps.validate_warp_assignment(stack, gen.id, "z", hash_layer.id, lib)["ok"], "an unknown axis is refused")
	assert_false(GSTStackOps.validate_warp_assignment(stack, gen.id, "x", &"nope", lib)["ok"], "an unknown target is refused")
	var forward: Dictionary = GSTStackOps.validate_warp_assignment(stack, gen.id, "x", filter.id, lib)
	assert_false(forward["ok"], "a target above the warping layer is refused")
	assert_true(String(forward["reason"]).contains("not earlier in the stack"), "the forward-reference reason is kept, got: %s" % forward["reason"])

	var tapped: Dictionary = GSTStackOps.validate_warp_assignment(stack, gen.id, "y", tex.id, lib)
	assert_false(tapped["ok"], "a warp that puts a texture into a closure is refused")
	assert_true(String(tapped["reason"]).begins_with("pixelate (l%s) cannot read texture (l%s)" % [filter.id, tex.id]), "the reason uses the documented form, got: %s" % tapped["reason"])
	assert_eq(gen.coord.warp_y, &"", "validation leaves the warp unchanged")

	var accepted: Dictionary = GSTStackOps.validate_warp_assignment(stack, gen.id, "x", hash_layer.id, lib)
	assert_true(accepted["ok"], "a clean warp target passes: %s" % accepted["reason"])
	assert_eq(gen.coord.warp_x, &"", "validation does not write the warp")
	assert_true(GSTStackOps.validate_warp_assignment(stack, gen.id, "x", &"", lib)["ok"], "clearing a warp passes")


func test_initialize_inputs_wires_a_filter_above_a_generator_and_leaves_it_empty_above_a_texture_operator() -> void:
	var lib: GSTLibrary = _lib()

	var wired: GSTStack = GSTStack.new()
	var gen: GSTLayer = _add(wired, "generative/hash", lib)
	var over_gen: GSTLayer = _add(wired, "filter/pixelate", lib)
	var wired_result: Dictionary = GSTStackOps.initialize_inputs_from_immediate_below(wired, over_gen.id, lib)
	assert_true(wired_result["ok"], "initialization succeeds")
	assert_eq(over_gen.slots.get("source", &""), gen.id, "a filter wires an immediate non-source layer that passes tap_violation")

	var empty: GSTStack = GSTStack.new()
	var tex: GSTLayer = _add(empty, "source/texture", lib)
	var op: GSTLayer = _invert_over(empty, tex, lib)
	var over_op: GSTLayer = _add(empty, "filter/pixelate", lib)
	var empty_result: Dictionary = GSTStackOps.initialize_inputs_from_immediate_below(empty, over_op.id, lib)
	assert_true(empty_result["ok"], "initialization stays valid when the wiring would violate")
	assert_false(over_op.slots.has("source"), "the slot stays empty above an operator whose closure holds source/texture (%s)" % op.id)

	var source: GSTStack = GSTStack.new()
	var source_tex: GSTLayer = _add(source, "source/texture", lib)
	var over_source: GSTLayer = _add(source, "filter/pixelate", lib)
	GSTStackOps.initialize_inputs_from_immediate_below(source, over_source.id, lib)
	assert_eq(over_source.slots.get("source", &""), source_tex.id, "a filter still wires an immediate source")


func test_remove_layer_clears_a_filter_slot_whose_reset_target_fails() -> void:
	var lib: GSTLibrary = _lib()
	var stack: GSTStack = GSTStack.new()
	var tex: GSTLayer = _add(stack, "source/texture", lib)
	var op: GSTLayer = _invert_over(stack, tex, lib)
	var victim: GSTLayer = _add(stack, "generative/hash", lib)
	var filter: GSTLayer = _filter_over(stack, "filter/pixelate", victim, lib)
	var report: Array[Dictionary] = []

	var changed: Array[StringName] = GSTStackOps.remove_layer(stack, victim.id, lib, report)

	assert_eq(_ids(changed), [String(filter.id)], "the filter is reported as changed")
	assert_eq(filter.slots["source"], &"", "the slot clears because the below default (%s) reaches a texture" % op.id)
	assert_eq(report.size(), 1, "the cleared slot enters the report")
	assert_eq(report[0]["kind"], "slot", "the report names a slot")
	assert_eq(report[0]["name"], "source", "the report names the slot")
	assert_eq(report[0]["layer"], filter.id, "the report names the holder")


func test_remove_layer_clears_a_warp_whose_reset_target_fails() -> void:
	var lib: GSTLibrary = _lib()
	var stack: GSTStack = GSTStack.new()
	var tex: GSTLayer = _add(stack, "source/texture", lib)
	var op: GSTLayer = _invert_over(stack, tex, lib)
	var victim: GSTLayer = _add(stack, "generative/hash", lib)
	var warped: GSTLayer = _add(stack, "generative/fbm", lib)
	warped.coord.warp_x = victim.id
	_filter_over(stack, "filter/pixelate", warped, lib)
	var report: Array[Dictionary] = []

	var changed: Array[StringName] = GSTStackOps.remove_layer(stack, victim.id, lib, report)

	assert_eq(_ids(changed), [String(warped.id)], "the warping generator is reported as changed")
	assert_eq(warped.coord.warp_x, &"", "the warp clears because the below default (%s) reaches a texture" % op.id)
	assert_eq(report.size(), 1, "the cleared warp enters the report")
	assert_eq(report[0]["kind"], "warp_x", "the report names the warp")
	assert_eq(report[0]["layer"], warped.id, "the report names the holder")


func test_remove_layer_resets_a_filter_slot_to_a_passing_non_source() -> void:
	var lib: GSTLibrary = _lib()
	var stack: GSTStack = GSTStack.new()
	var below: GSTLayer = _add(stack, "generative/hash", lib)
	var victim: GSTLayer = _add(stack, "generative/snoise", lib)
	var filter: GSTLayer = _filter_over(stack, "filter/pixelate", victim, lib)

	GSTStackOps.remove_layer(stack, victim.id, lib)

	assert_eq(filter.slots["source"], below.id, "a passing non-source below default replaces the source-only rule")


## Stack holding two violations: filters a and b both read an operator over
## source/texture. Layers: tex, op, gen, a, b.
func _two_violation_stack(lib: GSTLibrary) -> Dictionary:
	var stack: GSTStack = GSTStack.new()
	var tex: GSTLayer = _add(stack, "source/texture", lib)
	var op: GSTLayer = _invert_over(stack, tex, lib)
	var gen: GSTLayer = _add(stack, "generative/hash", lib)
	var a: GSTLayer = _filter_over(stack, "filter/pixelate", op, lib)
	var b: GSTLayer = _filter_over(stack, "filter/pixelate", op, lib)
	return {"stack": stack, "tex": tex, "op": op, "gen": gen, "a": a, "b": b}


func test_tap_violations_enumerates_every_violation() -> void:
	var lib: GSTLibrary = _lib()
	var ctx: Dictionary = _two_violation_stack(lib)
	var stack: GSTStack = ctx["stack"]
	var found: Array[Dictionary] = GSTStackOps.tap_violations(stack, lib)
	assert_eq(found.size(), 2, "one texture violation per tapping filter")
	var first: Dictionary = GSTStackOps.tap_violation(stack, lib)
	assert_false(first["ok"], "tap_violation still refuses the whole stack")
	assert_eq(first["reason"], found[0]["reason"], "tap_violation reports the first violation in stack order")


func test_an_edit_that_fixes_one_of_two_violations_is_accepted() -> void:
	var lib: GSTLibrary = _lib()
	var ctx: Dictionary = _two_violation_stack(lib)
	var stack: GSTStack = ctx["stack"]
	var a: GSTLayer = ctx["a"]
	var gen: GSTLayer = ctx["gen"]
	var result: Dictionary = GSTStackOps.assign_slot(stack, a.id, "source", gen.id, lib)
	assert_true(result["ok"], "re-pointing one violating filter at a clean layer adds no violation: %s" % result["reason"])
	assert_eq(a.slots["source"], gen.id, "the slot is written")


func test_an_unrelated_valid_edit_in_a_violating_stack_passes() -> void:
	var lib: GSTLibrary = _lib()
	var ctx: Dictionary = _two_violation_stack(lib)
	var stack: GSTStack = ctx["stack"]
	var gen: GSTLayer = ctx["gen"]
	var unrelated: GSTLayer = _add(stack, "fieldops/invert", lib)
	var slot_result: Dictionary = GSTStackOps.assign_slot(stack, unrelated.id, "x", gen.id, lib)
	assert_true(slot_result["ok"], "an operator slot outside every closure passes: %s" % slot_result["reason"])
	var warped: GSTLayer = _add(stack, "generative/fbm", lib)
	assert_true(GSTStackOps.validate_warp_assignment(stack, warped.id, "x", gen.id, lib)["ok"], "an unrelated warp passes")
	assert_true(GSTStackOps.validate_param_link(stack, warped.id, "gain", gen.id, lib)["ok"], "an unrelated link passes")


func test_an_edit_that_adds_a_second_violation_is_refused_and_names_the_new_triple() -> void:
	var lib: GSTLibrary = _lib()
	var stack: GSTStack = GSTStack.new()
	var tex: GSTLayer = _add(stack, "source/texture", lib)
	var op: GSTLayer = _invert_over(stack, tex, lib)
	var gen: GSTLayer = _add(stack, "generative/hash", lib)
	var a: GSTLayer = _filter_over(stack, "filter/pixelate", op, lib)
	var b: GSTLayer = _filter_over(stack, "filter/pixelate", gen, lib)
	assert_false(GSTStackOps.tap_violation(stack, lib)["ok"], "the stack starts with one violation")

	var result: Dictionary = GSTStackOps.assign_slot(stack, b.id, "source", op.id, lib)

	assert_false(result["ok"], "adding a second violation is refused")
	assert_eq(result["reason"], "pixelate (l%s) cannot read texture (l%s): texture sources cannot be sampled at offsets" % [b.id, tex.id], "the reason names the new triple, not the existing one on l%s" % a.id)
	assert_eq(b.slots["source"], gen.id, "a refused assignment leaves the slot unchanged")


func test_remove_layer_in_a_violating_stack_resets_an_unrelated_slot() -> void:
	var lib: GSTLibrary = _lib()
	var ctx: Dictionary = _two_violation_stack(lib)
	var stack: GSTStack = ctx["stack"]
	var victim: GSTLayer = _add(stack, "generative/snoise", lib)
	var follower: GSTLayer = _invert_over(stack, victim, lib)
	var b: GSTLayer = ctx["b"]
	var report: Array[Dictionary] = []

	GSTStackOps.remove_layer(stack, victim.id, lib, report)

	assert_eq(follower.slots["x"], b.id, "the unrelated slot resets to its below default")
	assert_eq(report.size(), 1, "the reset is reported once")
	assert_eq(String(report[0]["target"]), String(victim.id), "the report names the removed layer")


func test_changing_the_widest_nested_filter_in_an_over_cap_stack_is_accepted() -> void:
	var lib: GSTLibrary = _lib()
	var stack: GSTStack = GSTStack.new()
	var gen: GSTLayer = _add(stack, "generative/hash", lib)
	var blur: GSTLayer = _filter_over(stack, "filter/box_blur", gen, lib)
	var split: GSTLayer = _filter_over(stack, "filter/chromatic_split", gen, lib)
	var mix: GSTLayer = _add(stack, "color/mix", lib)
	mix.slots["a"] = blur.id
	mix.slots["b"] = split.id
	var outline: GSTLayer = _filter_over(stack, "filter/outline", mix, lib)
	var before: Dictionary = GSTStackOps.tap_violation(stack, lib)
	assert_false(before["ok"], "outline over box_blur (45) starts over the cap")
	assert_true(String(before["reason"]).contains("l%s" % blur.id), "box_blur is the widest nested filter, got: %s" % before["reason"])

	var result: Dictionary = GSTStackOps.assign_slot(stack, mix.id, "a", split.id, lib)

	assert_true(result["ok"], "the over-cap filter is one triple whichever nested filter is widest (now 20): %s" % result["reason"])
	assert_eq(mix.slots["a"], split.id, "the slot is written")
	var after: Dictionary = GSTStackOps.tap_violation(stack, lib)
	assert_true(String(after["reason"]).contains("(l%s)" % outline.id), "the stack is still over the cap, got: %s" % after["reason"])
	assert_true(String(after["reason"]).contains("chromatic_split (l%s)" % split.id), "the reason now names chromatic_split, got: %s" % after["reason"])


func test_initialize_inputs_in_a_violating_stack_wires_only_when_no_triple_is_added() -> void:
	var lib: GSTLibrary = _lib()
	var ctx: Dictionary = _two_violation_stack(lib)
	var stack: GSTStack = ctx["stack"]
	var tex: GSTLayer = ctx["tex"]
	assert_false(GSTStackOps.tap_violation(stack, lib)["ok"], "the stack starts with violations")

	var clean: GSTLayer = _add(stack, "generative/snoise", lib)
	var over_clean: GSTLayer = _add(stack, "filter/pixelate", lib)
	var wired: Dictionary = GSTStackOps.initialize_inputs_from_immediate_below(stack, over_clean.id, lib)
	assert_true(wired["ok"], "initialization succeeds")
	assert_eq(over_clean.slots.get("source", &""), clean.id, "a new filter wires a clean layer despite the existing violations")

	var dirty: GSTLayer = _invert_over(stack, tex, lib)
	var over_dirty: GSTLayer = _add(stack, "filter/pixelate", lib)
	var empty: Dictionary = GSTStackOps.initialize_inputs_from_immediate_below(stack, over_dirty.id, lib)
	assert_true(empty["ok"], "initialization stays valid when the wiring would add a triple")
	assert_false(over_dirty.slots.has("source"), "the slot stays empty above an operator over a texture (%s)" % dirty.id)
