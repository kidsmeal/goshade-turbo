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


func test_shared_animation_settings() -> void:
	var library: GSTLibrary = GSTLibrary.new()
	library.scan()
	var loaded: Dictionary = GSTStackIO.load("res://addons/goshade_turbo/recipes/sprite_classic_holographic.tres", library)
	assert_true(loaded["ok"], loaded["reason"])
	var stack: GSTStack = loaded["stack"]
	var phase: GSTAnimationProxy = GSTAnimationProxy.new(stack.layers[1], "phase_offset")
	var foil: GSTAnimationProxy = GSTAnimationProxy.new(stack.layers[3], "foil_intensity")
	var batch: GSTAnimationBatchProxy = GSTAnimationBatchProxy.new([phase, foil])
	assert_true(GSTAnimationBatchProxy.new([]).settings().is_empty(), "no selection")
	for source: String in GSTAnimation.SOURCES:
		var first: Dictionary = GSTAnimation.defaults(phase.layer, phase.param_name, source)
		var second: Dictionary = GSTAnimation.defaults(foil.layer, foil.param_name, source)
		phase.layer.animation[phase.param_name] = first
		foil.layer.animation[foil.param_name] = second
		if first.has("idle"):
			first["idle"] = true
			for info: Dictionary in batch.settings():
				assert_false(info.name.begins_with("idle_"), "idle disabled on second")
			second["idle"] = true
			assert_eq(batch.read_only_reason(&"idle_reverse"), GSTAnimationControls.PULSE_REASON, "non-cyclic")
		var before: String = GSTDocument.compute_fingerprint(stack)
		var expected: Array[Dictionary] = []
		for info: Dictionary in phase.settings():
			if info.name == "source":
				info.hint_string = info.hint_string.trim_prefix("Off,")
			if info.name not in ["amount", "sensitivity"]:
				expected.append(info)
		assert_eq(batch.settings(), expected, source)
		assert_eq(batch.get(&"source"), GSTAnimation.SOURCES.find(source), "no Off")
		assert_eq(batch.label(&"source"), "Animate by", "source label")
		assert_eq(batch.help(&"source"), GSTAnimationControls.HELP.source, "source help")
		assert_true(batch.with_setting(&"source", batch.get(&"source")).is_empty(), "same source")
		assert_eq(GSTDocument.compute_fingerprint(stack), before, "reading keeps bindings")
		if source == "time":
			assert_eq(batch.read_only_reason(&"reverse"), GSTAnimationControls.PULSE_REASON, "pulse")
			second.speed = 1.5
			assert_true(batch.is_mixed(&"speed"), "different speeds")
			assert_eq(batch.get(&"speed"), first.speed, "first speed")
			var changes: Array[Dictionary] = batch.with_setting(&"phase", 0.25)
			assert_eq(changes[0].binding, first.merged({"phase": 0.25}, true), "only phase")
			assert_eq(changes[1].binding, second.merged({"phase": 0.25}, true), "other settings preserved")
			assert_eq(first.phase, 0.0, "proposal does not write")

	var motion: Dictionary = GSTAnimation.defaults(phase.layer, phase.param_name, "object_rotation")
	motion.sensitivity = -1.75
	phase.layer.animation[phase.param_name] = motion
	foil.layer.animation[foil.param_name].amount = 0.3
	assert_true(batch.is_mixed(&"source"), "mixed sources")
	assert_eq(batch.settings().size(), 1, "source only")
	assert_eq(batch.settings()[0].name, "source", "source stays visible")
	var manual: Array[Dictionary] = batch.with_setting(&"source", GSTAnimation.SOURCES.find("manual"))
	assert_eq(manual, [{"layer_id": phase.layer.id, "param": phase.param_name, "binding": {"source": "manual", "amount": -1.0}}], "clamp and skip matching row")
	var time: Array[Dictionary] = batch.with_setting(&"source", 0)
	assert_eq(time[0].binding.waveform, "loop", "cyclic defaults")
	assert_eq(time[1].binding.waveform, "pulse", "bounded defaults")
	assert_eq(time[1].binding.amount, 0.3, "carry strength")
