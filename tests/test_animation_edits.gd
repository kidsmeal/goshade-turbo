extends GSTTestBase


func test_classic_setting_edits() -> void:
	var library: GSTLibrary = GSTLibrary.new()
	library.scan()
	var loaded: Dictionary = GSTStackIO.load("res://addons/goshade_turbo/recipes/sprite_classic_holographic.tres", library)
	assert_true(loaded["ok"], loaded["reason"])
	var stack: GSTStack = loaded["stack"]
	var layer: GSTLayer = stack.layers[3]
	var param: String = "foil_intensity"
	var history: UndoRedo = UndoRedo.new()
	var undo: GSTUndo = GSTUndo.new(history, stack, library, Callable(), Callable())
	layer.params[param] = 0.75
	undo.set_exposed(layer.id, param, "custom_foil")
	undo.set_param_link(layer.id, param, stack.layers[1].id)
	var links: Dictionary = layer.param_links.duplicate(true)
	assert_true(links.has(param), "linked foil")
	var proxy: GSTAnimationProxy = GSTAnimationProxy.new(layer, param)
	for source: String in GSTAnimation.SOURCES:
		var binding: Dictionary = proxy.with_setting(&"source", GSTAnimation.SOURCES.find(source) + 1)
		assert_eq(binding, GSTAnimation.defaults(layer, param, source), source)
		undo.set_animation(layer.id, param, binding)
		if binding.has("idle"):
			undo.set_animation(layer.id, param, proxy.with_setting(&"idle", true))
		for info: Dictionary in proxy.settings():
			var key: StringName = info["name"]
			if key == &"source":
				continue
			var before: Dictionary = layer.animation[param].duplicate()
			var value: Variant = proxy.get(key)
			match info["type"]:
				TYPE_BOOL:
					value = not value
				TYPE_INT:
					value = 1 - value
				TYPE_FLOAT:
					value = 2.0 if key == &"full_scale_speed" else 0.123
			var changed: Dictionary = proxy.with_setting(key, value)
			assert_true(undo.set_animation(layer.id, param, changed)["ok"], key)
			assert_eq(proxy.get(key), value, key)
			history.undo()
			assert_eq(layer.animation[param], before, "undo " + String(key))
			history.redo()
			assert_eq(layer.animation[param], changed, "redo " + String(key))
	var last: Dictionary = layer.animation.duplicate(true)
	undo.set_animation(layer.id, param, proxy.with_setting(&"source", 0))
	assert_true(layer.animation.is_empty(), "Off")
	assert_eq(layer.params[param], 0.75, "base")
	assert_eq(layer.exposed[param], "custom_foil", "exposure")
	assert_eq(layer.param_links, links, "links")
	history.undo()
	assert_eq(layer.animation, last, "undo Off")
	history.clear_history()
	history.free()


func test_animation_batch() -> void:
	var library: GSTLibrary = GSTLibrary.new()
	library.scan()
	var loaded: Dictionary = GSTStackIO.load("res://addons/goshade_turbo/recipes/sprite_classic_holographic.tres", library)
	assert_true(loaded["ok"], loaded["reason"])
	var stack: GSTStack = loaded["stack"]
	var phase: GSTLayer = stack.layers[1]
	var foil: GSTLayer = stack.layers[3]
	var original: Dictionary = phase.animation["phase_offset"]
	var before: Dictionary = original.duplicate(true)
	var binding: Dictionary = GSTAnimation.defaults(foil, "foil_intensity", "time")
	var after: Dictionary = binding.duplicate(true)
	var history: UndoRedo = UndoRedo.new()
	var events: Array = []
	var changed: Callable = func() -> void:
		events.append([phase.animation.duplicate(true), foil.animation.duplicate(true)])
	var property_changed: Callable = func() -> void: events.append("property")
	var undo: GSTUndo = GSTUndo.new(history, stack, library, changed, property_changed)
	var off: Dictionary = {"layer_id": phase.id, "param": "phase_offset", "binding": {}}
	var add: Dictionary = {"layer_id": foil.id, "param": "foil_intensity", "binding": binding}
	var missing: Dictionary = {"layer_id": &"missing", "param": "phase_offset", "binding": {}}
	var invalid: Dictionary = {"layer_id": foil.id, "param": "foil_intensity", "binding": {"source": "unknown"}}
	var reason: String = GSTAnimation.binding_error(foil, "foil_intensity", invalid["binding"])
	assert_eq(undo.set_animations([off, missing, invalid]), {"ok": false, "reason": "This layer no longer exists."}, "missing first")
	assert_eq(undo.set_animations([off, invalid, missing]), {"ok": false, "reason": reason}, "invalid first")
	assert_eq(phase.animation, {"phase_offset": before}, "refused Off")
	assert_true(foil.animation.is_empty(), "refused binding")
	assert_true(undo.set_animations([])["ok"], "empty batch")
	assert_true(undo.set_animations([{"layer_id": phase.id, "param": "phase_offset", "binding": before}])["ok"], "unchanged")
	assert_false(history.has_undo(), "no history")
	assert_true(events.is_empty(), "no notification")

	assert_true(undo.set_animations([off, add])["ok"], "batch")
	assert_eq(history.get_current_action_name(), "GST: animate 2 parameters", "batch label")
	original.clear()
	binding.clear()
	assert_eq(foil.animation["foil_intensity"], after, "caller detached")
	foil.animation["foil_intensity"].clear()
	history.undo()
	assert_false(history.has_undo(), "one action")
	history.redo()
	var applied: Array = [{}, {"foil_intensity": after}]
	var restored: Array = [{"phase_offset": before}, {}]
	assert_eq(events, [applied, restored, applied], "one notification after both writes")

	events.clear()
	var speed: Dictionary = after.duplicate(true)
	speed["speed"] = 0.123
	add["binding"] = speed
	assert_true(undo.set_animations([off, add], true)["ok"], "slider")
	assert_eq(history.get_current_action_name(), "GST: animate 1 parameters", "skip unchanged")
	history.undo()
	history.redo()
	assert_eq(events, ["property", applied, [{}, {"foil_intensity": speed}]], "slider commit and replay")
	history.clear_history()
	history.free()


func test_clamp_warning() -> void:
	var layer: GSTLayer = GSTLayer.new()
	layer.manifest = GSTManifestEntry.new()
	layer.manifest.params = [{"name": "gain", "type": "int", "min": 1, "max": 5, "default": 4}]
	var proxy: GSTAnimationProxy = GSTAnimationProxy.new(layer, "gain")
	layer.animation["gain"] = GSTAnimation.defaults(layer, "gain", "time")
	assert_false(proxy.can_clamp(), "default reaches endpoint")
	layer.params["gain"] = 3
	assert_true(proxy.can_clamp(), "base moved")
	layer.animation["gain"] = GSTAnimation.defaults(layer, "gain", "mouse_position")
	assert_false(proxy.can_clamp(), "centered motion")
	layer.animation["gain"]["idle"] = true
	assert_true(proxy.can_clamp(), "combined motion")
	layer.manifest.params[0]["cyclic"] = true
	assert_false(proxy.can_clamp(), "cyclic")
