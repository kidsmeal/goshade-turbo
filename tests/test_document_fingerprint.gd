extends GSTTestBase

## GSTDocument.compute_fingerprint covers every stored field of GSTStack,
## GSTLayer and GSTCoordBlock. The field lists come from each class's
## property list, so a new @export var that the fingerprint does not read
## fails here.


func _fixture() -> GSTStack:
	var stack: GSTStack = GSTStack.new()
	var layer: GSTLayer = GSTLayer.new()
	layer.id = &"0"
	layer.entry = "generative/fbm"
	layer.coord = GSTCoordBlock.new()
	stack.layers.append(layer)
	stack.next_id = 1
	return stack


## Script variables written to disk: the same set ResourceSaver stores.
func _stored_field_names(object: Object) -> Array[String]:
	var names: Array[String] = []
	for property: Dictionary in object.get_property_list():
		var usage: int = int(property["usage"])
		if usage & PROPERTY_USAGE_SCRIPT_VARIABLE == 0 or usage & PROPERTY_USAGE_STORAGE == 0:
			continue
		names.append(String(property["name"]))
	return names


## A value of the same type that differs from `value`. Null when the type has
## no rule here; _assert_fields_fingerprinted fails the field in that case.
func _changed_value(value: Variant) -> Variant:
	match typeof(value):
		TYPE_BOOL:
			return not bool(value)
		TYPE_INT:
			return int(value) + 1
		TYPE_FLOAT:
			return float(value) + 0.25
		TYPE_STRING:
			return String(value) + "x"
		TYPE_STRING_NAME:
			return StringName(String(value) + "x")
		TYPE_RECT2:
			return Rect2(0.1, 0.2, 0.5, 0.5)
		TYPE_VECTOR2:
			return (value as Vector2) + Vector2(0.25, 0.5)
		TYPE_DICTIONARY:
			var changed: Dictionary = (value as Dictionary).duplicate(true)
			changed["fingerprint_probe"] = 1.0
			return changed
	return null


## Changes each stored field of `target` in turn and asserts the stack's
## fingerprint changes, then returns to the original text on restore.
## `covered_elsewhere` names the fields a dedicated test below changes.
func _assert_fields_fingerprinted(stack: GSTStack, target: Object, type_name: String, covered_elsewhere: Array[String]) -> void:
	var field_names: Array[String] = _stored_field_names(target)
	assert_false(field_names.is_empty(), "%s reports stored fields" % type_name)
	for covered: String in covered_elsewhere:
		assert_true(field_names.has(covered), "%s still stores %s" % [type_name, covered])
	for field_name: String in field_names:
		if covered_elsewhere.has(field_name):
			continue
		var original: Variant = target.get(field_name)
		var changed: Variant = _changed_value(original)
		if changed == null:
			assert_true(false, "%s.%s has type %d with no rule in _changed_value: add one, and read the field in compute_fingerprint" % [type_name, field_name, typeof(original)])
			continue
		var before: String = GSTDocument.compute_fingerprint(stack)
		target.set(field_name, changed)
		var after: String = GSTDocument.compute_fingerprint(stack)
		target.set(field_name, original)
		assert_true(before != after, "changing %s.%s changes the fingerprint" % [type_name, field_name])
		assert_eq(GSTDocument.compute_fingerprint(stack), before, "restoring %s.%s restores the fingerprint" % [type_name, field_name])


func test_every_stored_stack_field_changes_the_fingerprint() -> void:
	var stack: GSTStack = _fixture()
	_assert_fields_fingerprinted(stack, stack, "GSTStack", ["layers"])


func test_every_stored_layer_field_changes_the_fingerprint() -> void:
	var stack: GSTStack = _fixture()
	_assert_fields_fingerprinted(stack, stack.layers[0], "GSTLayer", ["coord"])


func test_every_stored_coord_field_changes_the_fingerprint() -> void:
	var stack: GSTStack = _fixture()
	_assert_fields_fingerprinted(stack, stack.layers[0].coord, "GSTCoordBlock", [])


func test_adding_a_layer_changes_the_fingerprint() -> void:
	var stack: GSTStack = _fixture()
	var before: String = GSTDocument.compute_fingerprint(stack)
	var layer: GSTLayer = GSTLayer.new()
	layer.id = &"1"
	layer.entry = "fieldops/invert"
	stack.layers.append(layer)
	assert_true(GSTDocument.compute_fingerprint(stack) != before, "a second layer changes the fingerprint")


func test_coord_block_presence_changes_the_fingerprint() -> void:
	var stack: GSTStack = _fixture()
	var before: String = GSTDocument.compute_fingerprint(stack)
	stack.layers[0].coord = null
	assert_true(GSTDocument.compute_fingerprint(stack) != before, "a layer without its coord block fingerprints differently")


func test_param_link_target_and_amount_change_the_fingerprint() -> void:
	var stack: GSTStack = _fixture()
	var layer: GSTLayer = stack.layers[0]
	layer.param_links = {"octaves": {"target": &"3", "amount": 0.5}}
	var linked: String = GSTDocument.compute_fingerprint(stack)
	layer.param_links = {"octaves": {"target": &"4", "amount": 0.5}}
	assert_true(GSTDocument.compute_fingerprint(stack) != linked, "a different link target changes the fingerprint")
	layer.param_links = {"octaves": {"target": &"3", "amount": 0.75}}
	assert_true(GSTDocument.compute_fingerprint(stack) != linked, "a different link amount changes the fingerprint")
	layer.param_links = {"gain": {"target": &"3", "amount": 0.5}}
	assert_true(GSTDocument.compute_fingerprint(stack) != linked, "a link on a different param changes the fingerprint")


func test_param_link_key_order_and_target_string_type_keep_the_fingerprint() -> void:
	var stack: GSTStack = _fixture()
	var layer: GSTLayer = stack.layers[0]
	layer.param_links = {"octaves": {"target": &"3", "amount": 0.5}, "gain": {"target": &"2", "amount": 1.0}}
	var expected: String = GSTDocument.compute_fingerprint(stack)
	layer.param_links = {"gain": {"amount": 1.0, "target": "2"}, "octaves": {"amount": 0.5, "target": "3"}}
	assert_eq(GSTDocument.compute_fingerprint(stack), expected, "param order, key order inside a link, and a String target give the same fingerprint")


func test_document_reads_dirty_after_label_bypass_and_link_edits() -> void:
	var stack: GSTStack = _fixture()
	var layer: GSTLayer = stack.layers[0]
	var document: GSTDocument = GSTDocument.new()
	document.stack = stack
	document.mark_baseline()
	assert_false(document.is_dirty(), "the baseline document is not dirty")

	layer.label = "renamed"
	assert_true(document.is_dirty(), "a renamed layer makes the document dirty")
	layer.label = ""
	assert_false(document.is_dirty(), "the original label returns the document to its baseline")

	layer.enabled = false
	assert_true(document.is_dirty(), "a bypassed layer makes the document dirty")
	layer.enabled = true

	layer.param_links = {"octaves": {"target": &"3", "amount": 0.5}}
	assert_true(document.is_dirty(), "a param link makes the document dirty")
	assert_true(document.needs_shutdown_attention(), "a document dirty from a param link needs shutdown attention")
	document.teardown()


func test_unit_and_exposed_change_the_fingerprint() -> void:
	var stack: GSTStack = _fixture()
	var layer: GSTLayer = stack.layers[0]
	var base: String = GSTDocument.compute_fingerprint(stack)
	layer.unit = &"texel"
	var with_unit: String = GSTDocument.compute_fingerprint(stack)
	assert_true(with_unit != base, "unit texel changes the fingerprint")
	layer.exposed = {"gain": "base_gain"}
	var with_exposed: String = GSTDocument.compute_fingerprint(stack)
	assert_true(with_exposed != with_unit, "a non-empty exposed changes the fingerprint")
	layer.exposed = {"gain": "other_gain"}
	assert_true(GSTDocument.compute_fingerprint(stack) != with_exposed, "a renamed exposed entry changes the fingerprint")
	layer.unit = &"uv"
	layer.exposed = {}
	assert_eq(GSTDocument.compute_fingerprint(stack), base, "restoring both fields restores the fingerprint")


func test_binding_fingerprint_sorts_nested_keys() -> void:
	var stack: GSTStack = _fixture()
	var layer: GSTLayer = stack.layers[0]
	layer.animation = {"gain": {"source": "manual", "amount": 0.25}}
	var before: String = GSTDocument.compute_fingerprint(stack)
	layer.animation = {"gain": {"amount": 0.25, "source": "manual"}}
	assert_eq(GSTDocument.compute_fingerprint(stack), before, "binding key order is irrelevant")
	layer.animation["gain"]["amount"] = -0.25
	assert_true(GSTDocument.compute_fingerprint(stack) != before, "binding value changes fingerprint")


func test_animation_selection_lifetime() -> void:
	var doc: GSTDocument = GSTDocument.new()
	var stack: GSTStack = _fixture()
	var layer: GSTLayer = stack.layers[0]
	layer.animation = {"gain": {"source": "manual", "amount": 0.25}, "scale": {"source": "manual", "amount": 0.5}}
	doc.setup(stack, GSTLibrary.new(), Callable(), Callable())
	var gain: GSTAnimationProxy = GSTAnimationProxy.new(layer, "gain")
	var scale: GSTAnimationProxy = GSTAnimationProxy.new(layer, "scale")
	assert_eq(doc.sync_animation_selection([gain, scale]), [gain], "first display")
	doc.set_animation_selected(layer.id, "gain", false)
	assert_true(doc.sync_animation_selection([gain, scale]).is_empty(), "explicit empty")
	doc.set_animation_selected(layer.id, "scale", true)
	doc.set_animation_selected(layer.id, "scale", true)
	assert_eq(doc.sync_animation_selection([gain, scale]), [scale], "unique selection")
	assert_false(doc.is_dirty(), "selection outside fingerprint")
	assert_false(doc.undo_redo.has_undo(), "selection outside history")
	var saved: Dictionary = layer.animation.scale
	layer.animation.erase("scale")
	assert_true(doc.sync_animation_selection([gain]).is_empty(), "prune")
	layer.animation.scale = saved
	assert_true(doc.sync_animation_selection([scale, gain]).is_empty(), "restored unselected")
	doc.set_animation_selected(layer.id, "gain", true)
	doc.stack = stack
	assert_eq(doc.sync_animation_selection([gain]), [gain], "same stack")
	doc.stack = _fixture()
	doc.stack = stack
	assert_true(doc.sync_animation_selection([gain]).is_empty(), "replacement clears")
	doc.set_animation_selected(layer.id, "gain", true)
	doc.teardown()
	assert_true(doc.sync_animation_selection([]).is_empty(), "closed")
	assert_true(doc.sync_animation_selection([gain]).is_empty(), "first empty display consumes initialization")
