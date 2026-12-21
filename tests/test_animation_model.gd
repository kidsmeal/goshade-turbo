extends GSTTestBase


func _layer() -> GSTLayer:
	var layer: GSTLayer = GSTLayer.new()
	layer.id = &"9"
	layer.manifest = GSTManifestEntry.new()
	layer.manifest.params = [{"name": "gain", "type": "float", "min": -2.0, "max": 2.0, "default": 0.0}]
	return layer


func test_source_shapes_and_bounds() -> void:
	var layer: GSTLayer = _layer()
	for source: String in ["time", "manual", "mouse_position", "object_position", "object_rotation", "object_movement"]:
		var binding: Dictionary = GSTAnimation.defaults(layer, "gain", source)
		assert_eq(binding.get("source"), source, "source default")
		assert_eq(GSTAnimation.binding_error(layer, "gain", binding), "", "valid %s" % source)
		if source == "object_movement":
			assert_eq(binding["full_scale_speed"], 500.0, "movement speed")
			assert_eq(binding["smoothing"], 0.08, "movement smoothing")
		for key: String in binding:
			var copy: Dictionary = binding.duplicate()
			copy.erase(key)
			_refused(layer, copy)
			copy[key] = null
			_refused(layer, copy)
			if binding[key] is float:
				var bounds: Vector2 = GSTAnimation.RANGES[key]
				for bad: Variant in [INF, -INF, NAN, true, "1", bounds.x - 0.01, bounds.y + 0.01]:
					copy[key] = bad
					_refused(layer, copy)
				for valid: float in [bounds.x, bounds.y]:
					copy[key] = valid
					assert_eq(GSTAnimation.binding_error(layer, "gain", copy), "", key)
			elif binding[key] is String:
				copy[key] = "invalid"
				_refused(layer, copy)
		if binding.has("mapping"):
			binding["mapping"] = "proximity"
			assert_eq(GSTAnimation.binding_error(layer, "gain", binding).is_empty(), source == "mouse_position", source)
		binding["cyclic"] = true
		_refused(layer, binding)


func _refused(layer: GSTLayer, binding: Dictionary) -> void:
	var reason: String = GSTAnimation.binding_error(layer, "gain", binding)
	assert_true(reason.contains("layer 9") and reason.contains("gain"), "refuse %s with context" % str(binding))


func test_time_amount_and_param_eligibility() -> void:
	var layer: GSTLayer = _layer()
	var param: Dictionary = layer.manifest.params[0]
	for base: float in [-1.0, 0.0, 1.0]:
		layer.params["gain"] = base
		var binding: Dictionary = GSTAnimation.defaults(layer, "gain", "time")
		assert_eq(binding["amount"], {-1.0: 0.75, 0.0: 0.5, 1.0: -0.75}[base], "farther endpoint")
		assert_eq(binding["waveform"], "pulse", "non-cyclic pulse")
	param["cyclic"] = true
	assert_eq(GSTAnimation.defaults(layer, "gain", "time"), {"source": "time", "waveform": "loop", "reverse": false, "speed": 0.5, "phase": 0.0, "amount": 1.0}, "cyclic default")
	var manual: Dictionary = {"source": "manual", "amount": 1.0}
	assert_false(GSTAnimation.binding_error(layer, "absent", manual).is_empty(), "unknown param")
	for kind: String in ["color", "vec3", "texture"]:
		param["type"] = kind
		_refused(layer, manual)
	param["type"] = "int"
	param["max"] = -2
	_refused(layer, manual)
	param.erase("max")
	_refused(layer, manual)
	var lib: GSTLibrary = GSTLibrary.new()
	lib.scan()
	layer.manifest = lib.get_entry("filter/box_blur")
	layer.unit = &"texel"
	assert_eq(GSTAnimation.defaults(layer, "radius", "time")["amount"], 0.875, "texel bounds and default")


func test_document_actions_copy_settings() -> void:
	var doc: GSTDocument = GSTDocument.new()
	var stack: GSTStack = GSTStack.new()
	var layer: GSTLayer = _layer()
	stack.layers.append(layer)
	doc.setup(stack, GSTLibrary.new(), Callable(), Callable())
	var binding: Dictionary = {"source": "manual", "amount": 1.0}
	assert_true(doc.undo.set_animation(layer.id, "gain", binding)["ok"], "bind implicit base")
	binding["amount"] = 2.0
	assert_false(doc.undo.set_animation(layer.id, "gain", binding)["ok"], "reject out of range")
	doc.undo_redo.undo()
	assert_false(doc.is_dirty(), "refusal creates no action")
	doc.undo_redo.redo()
	assert_eq(layer.animation["gain"]["amount"], 1.0, "isolated snapshot")
	layer.set(&"gain", 1.0)
	doc.undo.commit_property_change(layer, &"gain", 0.0, 1.0, Callable(), false)
	doc.undo_redo.undo()
	assert_true(layer.animation.has("gain") and not layer.params.has("gain"), "implicit base still animates")
	doc.undo_redo.redo()
	doc.teardown()
