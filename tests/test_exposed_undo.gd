extends GSTTestBase

## Exposed param names through GSTUndo (V0_3 decision 43, plan phase 9):
## expose, rename and un-expose are one undo action each, undo restores the
## prior `exposed` and the document fingerprint, and a refused name changes
## neither the stack nor the history. Real shipped library and manifests.

var _histories: Array[UndoRedo] = []


func _scanned_library() -> GSTLibrary:
	var lib: GSTLibrary = GSTLibrary.new()
	lib.scan()
	return lib


func _undo_for(stack: GSTStack, lib: GSTLibrary, counter: Array = []) -> GSTUndo:
	var history: UndoRedo = UndoRedo.new()
	_histories.append(history)
	var notify: Callable = func() -> void:
		if counter.size() > 0:
			counter[0] = int(counter[0]) + 1
	return GSTUndo.new(history, stack, lib, notify, Callable())


## UndoRedo is an Object; the runner exits with leaked-resource ERROR lines
## unless every history is freed.
func _release_histories() -> void:
	for history: UndoRedo in _histories:
		history.free()
	_histories.clear()


func _history_of(undo: GSTUndo) -> UndoRedo:
	return undo._undo_redo


func _fbm_stack(lib: GSTLibrary) -> Array:
	var stack: GSTStack = GSTStack.new()
	var counter: Array = [0]
	var undo: GSTUndo = _undo_for(stack, lib, counter)
	var layer: GSTLayer = undo.add_layer("generative/fbm", GSTLayer.Kind.FIELD, true)
	return [stack, undo, layer, counter]


func test_expose_is_one_action_and_undo_restores_exposed_and_fingerprint() -> void:
	var lib: GSTLibrary = _scanned_library()
	var parts: Array = _fbm_stack(lib)
	var stack: GSTStack = parts[0]
	var undo: GSTUndo = parts[1]
	var layer: GSTLayer = parts[2]
	var history: UndoRedo = _history_of(undo)
	var before_fingerprint: String = GSTDocument.compute_fingerprint(stack)
	var count: int = history.get_history_count()
	var result: Dictionary = undo.set_exposed(layer.id, "gain", "cloud_gain")
	assert_true(result["ok"], "expose accepts cloud_gain: %s" % result["reason"])
	assert_eq(layer.exposed.get("gain", ""), "cloud_gain", "exposed holds the name")
	assert_eq(history.get_history_count(), count + 1, "expose registers one action")
	assert_true(GSTDocument.compute_fingerprint(stack) != before_fingerprint, "expose changes the fingerprint")
	history.undo()
	assert_true(layer.exposed.is_empty(), "undo clears the exposed entry")
	assert_eq(GSTDocument.compute_fingerprint(stack), before_fingerprint, "undo restores the fingerprint")
	history.redo()
	assert_eq(layer.exposed.get("gain", ""), "cloud_gain", "redo restores the name")
	_release_histories()


func test_rename_is_one_action_and_undo_restores_prior_name() -> void:
	var lib: GSTLibrary = _scanned_library()
	var parts: Array = _fbm_stack(lib)
	var stack: GSTStack = parts[0]
	var undo: GSTUndo = parts[1]
	var layer: GSTLayer = parts[2]
	var history: UndoRedo = _history_of(undo)
	assert_true(undo.set_exposed(layer.id, "gain", "cloud_gain")["ok"], "first name accepted")
	var named_fingerprint: String = GSTDocument.compute_fingerprint(stack)
	var count: int = history.get_history_count()
	var result: Dictionary = undo.set_exposed(layer.id, "gain", "cloud_strength")
	assert_true(result["ok"], "rename accepted: %s" % result["reason"])
	assert_eq(history.get_history_count(), count + 1, "rename registers one action")
	assert_eq(layer.exposed.get("gain", ""), "cloud_strength", "exposed holds the new name")
	history.undo()
	assert_eq(layer.exposed.get("gain", ""), "cloud_gain", "undo restores the prior name")
	assert_eq(GSTDocument.compute_fingerprint(stack), named_fingerprint, "undo restores the fingerprint")
	_release_histories()


func test_unexpose_is_one_action_and_undo_restores_the_name() -> void:
	var lib: GSTLibrary = _scanned_library()
	var parts: Array = _fbm_stack(lib)
	var stack: GSTStack = parts[0]
	var undo: GSTUndo = parts[1]
	var layer: GSTLayer = parts[2]
	var history: UndoRedo = _history_of(undo)
	assert_true(undo.set_exposed(layer.id, "gain", "cloud_gain")["ok"], "name accepted")
	var named_fingerprint: String = GSTDocument.compute_fingerprint(stack)
	var count: int = history.get_history_count()
	var result: Dictionary = undo.set_exposed(layer.id, "gain", "")
	assert_true(result["ok"], "un-expose accepted: %s" % result["reason"])
	assert_eq(history.get_history_count(), count + 1, "un-expose registers one action")
	assert_false(layer.exposed.has("gain"), "the exposed entry is gone")
	history.undo()
	assert_eq(layer.exposed.get("gain", ""), "cloud_gain", "undo restores the name")
	assert_eq(GSTDocument.compute_fingerprint(stack), named_fingerprint, "undo restores the fingerprint")
	_release_histories()


func test_refused_name_changes_nothing_and_registers_no_action() -> void:
	var lib: GSTLibrary = _scanned_library()
	var parts: Array = _fbm_stack(lib)
	var stack: GSTStack = parts[0]
	var undo: GSTUndo = parts[1]
	var layer: GSTLayer = parts[2]
	var counter: Array = parts[3]
	var history: UndoRedo = _history_of(undo)
	assert_true(undo.set_exposed(layer.id, "gain", "cloud_gain")["ok"], "name accepted")
	var fingerprint: String = GSTDocument.compute_fingerprint(stack)
	var count: int = history.get_history_count()
	var notified: int = int(counter[0])
	for refused: String in ["l5", "5a", "a__b", "glow_", "gst_x", "TIME", "coord5", "luma", "space_coord"]:
		var result: Dictionary = undo.set_exposed(layer.id, "gain", refused)
		assert_false(result["ok"], "%s is refused" % refused)
		assert_false(String(result["reason"]).is_empty(), "%s carries a reason" % refused)
	assert_eq(layer.exposed.get("gain", ""), "cloud_gain", "the stored name is untouched")
	assert_eq(GSTDocument.compute_fingerprint(stack), fingerprint, "the fingerprint is untouched")
	assert_eq(history.get_history_count(), count, "no action registered")
	assert_eq(int(counter[0]), notified, "no change notification")
	_release_histories()


func test_refused_reason_is_the_stack_ops_reason() -> void:
	var lib: GSTLibrary = _scanned_library()
	var parts: Array = _fbm_stack(lib)
	var stack: GSTStack = parts[0]
	var undo: GSTUndo = parts[1]
	var layer: GSTLayer = parts[2]
	var expected: Dictionary = GSTStackOps.validate_exposed_name(stack, layer.id, "gain", "l5", lib)
	var result: Dictionary = undo.set_exposed(layer.id, "gain", "l5")
	assert_eq(result["reason"], expected["reason"], "the refusal text comes from validate_exposed_name")
	assert_eq(result["reason"], "\"l5\" is reserved: names starting with l<digits> are layer uniforms.", "B6 string")
	_release_histories()


func test_unchanged_name_and_unexposed_clear_register_no_action() -> void:
	var lib: GSTLibrary = _scanned_library()
	var parts: Array = _fbm_stack(lib)
	var undo: GSTUndo = parts[1]
	var layer: GSTLayer = parts[2]
	var history: UndoRedo = _history_of(undo)
	var count: int = history.get_history_count()
	var clear_result: Dictionary = undo.set_exposed(layer.id, "gain", "")
	assert_true(clear_result["ok"], "clearing a param that is not exposed is a no-op success")
	assert_eq(history.get_history_count(), count, "no action for an un-exposed clear")
	assert_true(undo.set_exposed(layer.id, "gain", "cloud_gain")["ok"], "name accepted")
	count = history.get_history_count()
	assert_true(undo.set_exposed(layer.id, "gain", "cloud_gain")["ok"], "the same name is accepted")
	assert_eq(history.get_history_count(), count, "no action for an unchanged name")
	_release_histories()


func test_unknown_layer_and_non_exposable_param_are_refused() -> void:
	var lib: GSTLibrary = _scanned_library()
	var parts: Array = _fbm_stack(lib)
	var undo: GSTUndo = parts[1]
	var layer: GSTLayer = parts[2]
	var history: UndoRedo = _history_of(undo)
	var count: int = history.get_history_count()
	assert_false(undo.set_exposed(&"999", "gain", "cloud_gain")["ok"], "an unknown layer is refused")
	assert_false(undo.set_exposed(layer.id, "no_such_param", "cloud_gain")["ok"], "an unknown param is refused")
	assert_eq(history.get_history_count(), count, "no action registered")
	_release_histories()


func test_expose_notifies_the_panel_on_do_and_undo() -> void:
	var lib: GSTLibrary = _scanned_library()
	var parts: Array = _fbm_stack(lib)
	var undo: GSTUndo = parts[1]
	var layer: GSTLayer = parts[2]
	var counter: Array = parts[3]
	var history: UndoRedo = _history_of(undo)
	var before: int = int(counter[0])
	undo.set_exposed(layer.id, "gain", "cloud_gain")
	assert_true(int(counter[0]) > before, "expose notifies once the action is applied")
	before = int(counter[0])
	history.undo()
	assert_true(int(counter[0]) > before, "undo notifies")
	_release_histories()


func test_exposed_name_reaches_the_shader_and_survives_undo() -> void:
	var lib: GSTLibrary = _scanned_library()
	var parts: Array = _fbm_stack(lib)
	var stack: GSTStack = parts[0]
	var undo: GSTUndo = parts[1]
	var layer: GSTLayer = parts[2]
	var history: UndoRedo = _history_of(undo)
	stack.output_color = layer.id
	assert_true(undo.set_exposed(layer.id, "gain", "cloud_gain")["ok"], "name accepted")
	var code: String = GSTCodegen.generate(stack, lib)
	assert_true(code.contains("uniform float cloud_gain"), "the shader declares the exposed uniform")
	history.undo()
	var plain: String = GSTCodegen.generate(stack, lib)
	assert_false(plain.contains("cloud_gain"), "undo returns the id-based uniform name")
	_release_histories()
