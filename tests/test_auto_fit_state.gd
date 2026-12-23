extends GSTTestBase


func test_fit_defaults_and_schema() -> void:
	var stack: GSTStack = GSTStack.new()
	var fields: Array[String] = []
	for property: Dictionary in stack.get_property_list():
		fields.append(String(property["name"]))
	assert_true(fields.has("fit_mode"), "stack stores fit mode")
	assert_true(fields.has("fit_rect"), "stack stores fit rectangle")
	var data: Dictionary = JSON.parse_string(GSTHeader.serialize(stack))
	assert_eq(int(data["schema"]), 2, "default schema remains 2")
	var input: Dictionary = {"schema": 6, "fit": {"mode": "manual", "rect": [0.1, 0.2, 0.3, 0.4]}}
	var parsed: Dictionary = GSTHeader.parse(GSTHeader.HEADER_PREFIX + JSON.stringify(input), null)
	assert_true(parsed["ok"], "schema 6 accepts fit")


func test_validation_and_undo() -> void:
	var stack: GSTStack = GSTStack.new()
	var history: UndoRedo = UndoRedo.new()
	var undo: GSTUndo = GSTUndo.new(history, stack, null, Callable(), Callable())
	for mode: int in [0, 1, 2]:
		assert_true(undo.set_fit_mode(mode).ok, "valid mode %d" % mode)
	assert_false(undo.set_fit_mode(3).ok, "unknown mode refused")
	assert_false(undo.set_fit_mode(-1).ok, "negative mode refused")
	var rect: Rect2 = Rect2(0.1, 0.2, 0.3, 0.4)
	assert_true(undo.set_fit_rect(rect).ok, "valid rect")
	assert_true(undo.set_fit_mode(0).ok, "off retains rect")
	assert_eq(stack.fit_rect, rect, "retained rectangle")
	var version: int = history.get_version()
	assert_true(undo.set_fit_mode(0).ok, "no-op accepted")
	assert_true(undo.set_fit_rect(rect).ok, "rectangle no-op accepted")
	for invalid: Rect2 in [Rect2(-0.1, 0, 1, 1), Rect2(0, -0.1, 1, 1), Rect2(0, 0, 0, 1), Rect2(0, 0, 1, -1), Rect2(0, 0, 1.00001, 1), Rect2(NAN, 0, 1, 1), Rect2(0, INF, 1, 1), Rect2(0, 0, INF, 1), Rect2(0, 0, 1, -INF)]:
		assert_false(undo.set_fit_rect(invalid).ok, "invalid rectangle refused")
	assert_eq(history.get_version(), version, "invalid and no-op edits create no history")
	assert_eq(stack.fit_rect, rect, "invalid edits preserve rectangle")
	assert_true(undo.set_fit_rect(Rect2(0, 0, 1.0000005, 1.0000005)).ok, "far edge tolerance accepted on both axes")
	history.undo()
	assert_eq(stack.fit_rect, rect, "undo restores rectangle")
	history.redo()
	assert_true(stack.fit_rect.size.x > 1.0, "redo restores tolerated rectangle")
	history.free()


func test_fit_header_validation_and_legacy() -> void:
	var invalid: Array = [null, [], {}, {"mode": "bad", "rect": [0, 0, 1, 1]}, {"mode": 1, "rect": [0, 0, 1, 1]}, {"mode": "auto", "rect": [0, 0, 1]}, {"mode": "auto", "rect": [0, 0, "1", 1]}, {"mode": "auto", "rect": [0, 0, 0, 1]}, {"mode": "auto", "rect": [-1, 0, 1, 1]}]
	for fit: Variant in invalid:
		var result: Dictionary = GSTHeader.parse(GSTHeader.HEADER_PREFIX + JSON.stringify({"schema": 6, "fit": fit}), null)
		assert_false(result.ok, "malformed fit refused")
		assert_false(String(result.reason).is_empty(), "refusal has reason")
	for schema: int in range(1, 6):
		var result: Dictionary = GSTHeader.parse(GSTHeader.HEADER_PREFIX + JSON.stringify({"schema": schema, "fit": invalid}), null)
		assert_true(result.ok, "legacy schema ignores fit")
		if result.ok:
			assert_eq(result.stack.fit_mode, GSTStack.FitMode.OFF, "legacy mode")
			assert_eq(result.stack.fit_rect, Rect2(0, 0, 1, 1), "legacy rectangle")
	var nonfinite: Dictionary = GSTHeader.parse(GSTHeader.HEADER_PREFIX + '{"schema":6,"fit":{"mode":"auto","rect":[0,0,1e999,1]}}', null)
	assert_false(nonfinite.ok, "nonfinite JSON number refused")
	var missing: Dictionary = GSTHeader.parse(GSTHeader.HEADER_PREFIX + '{"schema":6}', null)
	assert_true(missing.ok, "missing fit is default")
	for mode: int in [0, 1, 2]:
		var stack: GSTStack = GSTStack.new()
		stack.fit_mode = mode
		stack.fit_rect = Rect2(0.125, 0.25, 0.5, 0.5)
		for gen: int in [1, 2, 3]:
			var data: Dictionary = JSON.parse_string(GSTHeader.serialize(stack, null, gen))
			assert_eq(int(data.schema), 6, "nondefault fit schema")
			assert_eq(int(data.get("gen", 1)), gen, "explicit revision")
			var loaded: Dictionary = GSTHeader.parse(GSTHeader.HEADER_PREFIX + JSON.stringify(data), null)
			assert_true(loaded.ok, "fit header parses")
			if loaded.ok:
				assert_eq(loaded.stack.fit_mode, mode, "mode roundtrip")
				assert_eq(loaded.stack.fit_rect, stack.fit_rect, "rect roundtrip")


func test_tres_roundtrip_and_refusal() -> void:
	var lib: GSTLibrary = GSTLibrary.new()
	lib.scan()
	var stack: GSTStack = GSTStack.new()
	stack.fit_mode = GSTStack.FitMode.AUTO
	stack.fit_rect = Rect2(0.125, 0.25, 0.5, 0.5)
	var path: String = "user://auto_fit_state.tres"
	assert_true(GSTStackIO.save(stack, path).ok, "save fit")
	var loaded: Dictionary = GSTStackIO.load(path, lib)
	assert_true(loaded.ok, "load fit")
	if loaded.ok:
		assert_eq(loaded.stack.fit_mode, stack.fit_mode, "saved mode")
		assert_eq(loaded.stack.fit_rect, stack.fit_rect, "saved rect")
	stack.fit_rect = Rect2(0, 0, 0, 1)
	assert_false(GSTStackIO.save(stack, path).ok, "invalid save refused")
	assert_eq(ResourceSaver.save(stack, path), OK, "write malformed resource for load check")
	assert_false(GSTStackIO.load(path, lib).ok, "invalid load refused")
	stack.fit_rect = Rect2(0, 0, 1, 1)
	stack.fit_mode = 99
	assert_false(GSTStackIO.save(stack, path).ok, "invalid mode save refused")
	assert_eq(ResourceSaver.save(stack, path), OK, "write invalid mode for load check")
	assert_false(GSTStackIO.load(path, lib).ok, "invalid mode load refused")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func test_schema_six_preserves_animation_unit_tap_and_link() -> void:
	var lib: GSTLibrary = GSTLibrary.new()
	lib.scan()
	var stack: GSTStack = GSTStack.new()
	var base: GSTLayer = GSTStackOps.add_layer(stack, "generative/fbm", GSTLayer.Kind.FIELD, true)
	base.manifest = lib.get_entry(base.entry)
	var blur: GSTLayer = GSTStackOps.add_layer(stack, "filter/box_blur", GSTLayer.Kind.COLOR)
	blur.manifest = lib.get_entry(blur.entry)
	blur.slots["source"] = base.id
	blur.unit = &"texel"
	blur.param_links["radius"] = {"target": base.id, "amount": 0.5}
	base.animation["gain"] = GSTAnimation.defaults(base, "gain", "manual")
	stack.fit_mode = GSTStack.FitMode.AUTO
	stack.output_color = blur.id
	var line: String = GSTHeader.header_line(stack, lib)
	var parsed: Dictionary = GSTHeader.parse(line, lib)
	assert_true(parsed.ok, "combined schema 6 parses: %s" % parsed.reason)
	if parsed.ok:
		var recovered: GSTStack = parsed.stack
		assert_eq(recovered.fit_mode, stack.fit_mode, "fit survives")
		assert_eq(recovered.layers[0].animation, base.animation, "animation survives")
		assert_eq(recovered.layers[1].unit, blur.unit, "unit survives")
		assert_eq(recovered.layers[1].slots, blur.slots, "tap survives")
		assert_eq(recovered.layers[1].param_links, blur.param_links, "link survives")


func test_mode_notifications_and_default_header_bytes() -> void:
	var stack: GSTStack = GSTStack.new()
	var before: String = GSTHeader.serialize(stack, null, 1)
	assert_eq(before, '{"coord_space":"uv","layers":[],"next_id":0,"output_alpha":"","output_color":"","schema":2}', "default header bytes remain unchanged")
	var calls: Array[int] = [0]
	var callback: Callable = func() -> void: calls[0] += 1
	var history: UndoRedo = UndoRedo.new()
	var undo: GSTUndo = GSTUndo.new(history, stack, null, callback, Callable())
	undo.set_fit_mode(GSTStack.FitMode.AUTO)
	history.undo()
	history.redo()
	assert_eq(calls[0], 3, "mode edit, undo, redo notify")
	history.free()
