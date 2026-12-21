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
