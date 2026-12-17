extends GSTTestBase

## V0_3 decision 38 (plan phase 5): a new layer of the five offset filters is
## created with unit `texel` by every GSTUndo add path; every param range reader
## (GSTLayer property hint and default, GSTMaterialSync unset-param write) goes
## through GSTManifestEntry.param_range. Real shipped manifests and stacks.

const OFFSET_FILTERS: Dictionary = {
	"filter/box_blur": "radius",
	"filter/chromatic_split": "offset",
	"filter/outline": "thickness",
	"filter/pixelate": "cell_size",
	"filter/slope_light": "radius",
}
const STACKS_DIR: String = "res://sandbox/stacks"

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


func _param(entry: GSTManifestEntry, name: String) -> Dictionary:
	for param: Dictionary in entry.params:
		if String(param["name"]) == name:
			return param
	return {}


func _stack_with_source(lib: GSTLibrary) -> Array:
	var stack: GSTStack = GSTStack.new()
	var undo: GSTUndo = _undo_for(stack, lib)
	var source: Dictionary = undo.add_layer_for_ui("source/texture")
	assert_true(source["ok"], "source/texture adds: %s" % source["reason"])
	return [stack, undo]


func test_add_layer_for_ui_sets_texel_on_the_five_filters() -> void:
	var lib: GSTLibrary = _scanned_library()
	for entry_id: String in OFFSET_FILTERS.keys():
		var parts: Array = _stack_with_source(lib)
		var result: Dictionary = (parts[1] as GSTUndo).add_layer_for_ui(entry_id)
		assert_true(result["ok"], "%s adds: %s" % [entry_id, result["reason"]])
		if not result["ok"]:
			continue
		assert_eq((result["layer"] as GSTLayer).unit, &"texel", "%s created with unit texel" % entry_id)
	_release_histories()


func test_add_layer_sets_texel_on_the_five_filters() -> void:
	var lib: GSTLibrary = _scanned_library()
	for entry_id: String in OFFSET_FILTERS.keys():
		var entry: GSTManifestEntry = lib.get_entry(entry_id)
		var stack: GSTStack = GSTStack.new()
		var layer: GSTLayer = _undo_for(stack, lib).add_layer(entry_id, entry.kind_out, false)
		assert_eq(layer.unit, &"texel", "%s add_layer unit texel" % entry_id)
	_release_histories()


func test_add_layer_below_and_wire_sets_texel() -> void:
	var lib: GSTLibrary = _scanned_library()
	for entry_id: String in OFFSET_FILTERS.keys():
		var stack: GSTStack = GSTStack.new()
		var undo: GSTUndo = _undo_for(stack, lib)
		undo.add_layer_for_ui("generative/fbm")
		var anchor: Dictionary = undo.add_layer_for_ui("filter/dither")
		assert_true(anchor["ok"], "anchor dither adds: %s" % anchor["reason"])
		var anchor_layer: GSTLayer = anchor["layer"]
		var before: int = stack.layers.size()
		var result: Dictionary = undo.add_layer_below_and_wire(anchor_layer.id, entry_id, "source")
		assert_true(result["ok"], "%s adds below: %s" % [entry_id, result.get("reason", "")])
		if not result["ok"]:
			continue
		assert_eq(stack.layers.size(), before + 1, "%s layer added below" % entry_id)
		var added: GSTLayer = GSTStackOps.find_layer(stack, anchor_layer.slots["source"])
		assert_eq(added.entry, entry_id, "%s is wired into the anchor" % entry_id)
		assert_eq(added.unit, &"texel", "%s below-add unit texel" % entry_id)
	_release_histories()


func test_add_layer_below_and_wire_warp_sets_texel() -> void:
	var lib: GSTLibrary = _scanned_library()
	for entry_id: String in OFFSET_FILTERS.keys():
		var stack: GSTStack = GSTStack.new()
		var undo: GSTUndo = _undo_for(stack, lib)
		var generator: Dictionary = undo.add_layer_for_ui("generative/fbm")
		assert_true(generator["ok"], "fbm adds: %s" % generator["reason"])
		var generator_layer: GSTLayer = generator["layer"]
		var result: Dictionary = undo.add_layer_below_and_wire_warp(generator_layer.id, entry_id, "x")
		assert_true(result["ok"], "%s warp-adds: %s" % [entry_id, result.get("reason", "")])
		if not result["ok"]:
			continue
		var added: GSTLayer = GSTStackOps.find_layer(stack, generator_layer.coord.warp_x)
		assert_eq(added.unit, &"texel", "%s warp-add unit texel" % entry_id)
	_release_histories()


func test_dither_and_non_filters_keep_uv() -> void:
	var lib: GSTLibrary = _scanned_library()
	var parts: Array = _stack_with_source(lib)
	var stack: GSTStack = parts[0]
	var undo: GSTUndo = parts[1]
	var dither: Dictionary = undo.add_layer_for_ui("filter/dither")
	assert_true(dither["ok"], "dither adds: %s" % dither["reason"])
	assert_eq((dither["layer"] as GSTLayer).unit, &"uv", "dither keeps uv")
	for layer: GSTLayer in stack.layers:
		if layer.entry != "filter/dither":
			assert_eq(layer.unit, &"uv", "%s keeps uv" % layer.entry)
	var fbm_stack: GSTStack = GSTStack.new()
	var fbm: Dictionary = _undo_for(fbm_stack, lib).add_layer_for_ui("generative/fbm")
	assert_eq((fbm["layer"] as GSTLayer).unit, &"uv", "generator keeps uv")
	_release_histories()


func test_new_texel_layer_absent_param_reads_texel_default() -> void:
	var lib: GSTLibrary = _scanned_library()
	for entry_id: String in OFFSET_FILTERS.keys():
		var parts: Array = _stack_with_source(lib)
		var result: Dictionary = (parts[1] as GSTUndo).add_layer_for_ui(entry_id)
		var layer: GSTLayer = result["layer"]
		var param: Dictionary = _param(lib.get_entry(entry_id), OFFSET_FILTERS[entry_id])
		assert_false(layer.has_param_value(StringName(OFFSET_FILTERS[entry_id])), "%s param is unset on add" % entry_id)
		assert_eq(layer.get(StringName(OFFSET_FILTERS[entry_id])), param["texel_default"], "%s absent param reads texel_default" % entry_id)
	_release_histories()


func test_uv_layer_absent_param_reads_uv_default() -> void:
	var lib: GSTLibrary = _scanned_library()
	for entry_id: String in OFFSET_FILTERS.keys():
		var layer: GSTLayer = GSTLayer.new()
		layer.entry = entry_id
		layer.manifest = lib.get_entry(entry_id)
		var param: Dictionary = _param(layer.manifest, OFFSET_FILTERS[entry_id])
		assert_eq(layer.get(StringName(OFFSET_FILTERS[entry_id])), param["default"], "%s uv layer reads default" % entry_id)


func test_property_hint_uses_texel_range_for_texel_layers() -> void:
	var lib: GSTLibrary = _scanned_library()
	for entry_id: String in OFFSET_FILTERS.keys():
		var manifest: GSTManifestEntry = lib.get_entry(entry_id)
		var param: Dictionary = _param(manifest, OFFSET_FILTERS[entry_id])
		for unit: StringName in [&"texel", &"uv"]:
			var layer: GSTLayer = GSTLayer.new()
			layer.entry = entry_id
			layer.manifest = manifest
			layer.unit = unit
			var bounds: Dictionary = GSTManifestEntry.param_range(param, unit)
			var expected: String = GSTLayer.range_hint_string("float", float(bounds["min"]), float(bounds["max"]))
			var found: bool = false
			for prop: Dictionary in layer.get_property_list():
				if String(prop["name"]) == OFFSET_FILTERS[entry_id]:
					found = true
					assert_eq(prop["hint_string"], expected, "%s %s hint string" % [entry_id, unit])
			assert_true(found, "%s %s lists %s" % [entry_id, unit, OFFSET_FILTERS[entry_id]])
		var texel_layer: GSTLayer = GSTLayer.new()
		texel_layer.manifest = manifest
		texel_layer.unit = &"texel"
		var uv_layer: GSTLayer = GSTLayer.new()
		uv_layer.manifest = manifest
		var texel_hint: String = ""
		var uv_hint: String = ""
		for prop: Dictionary in texel_layer.get_property_list():
			if String(prop["name"]) == OFFSET_FILTERS[entry_id]:
				texel_hint = prop["hint_string"]
		for prop: Dictionary in uv_layer.get_property_list():
			if String(prop["name"]) == OFFSET_FILTERS[entry_id]:
				uv_hint = prop["hint_string"]
		assert_true(texel_hint != uv_hint, "%s texel and uv hints differ" % entry_id)


func test_material_sync_unset_param_on_texel_layer_writes_texel_default() -> void:
	var lib: GSTLibrary = _scanned_library()
	for entry_id: String in OFFSET_FILTERS.keys():
		var parts: Array = _stack_with_source(lib)
		var stack: GSTStack = parts[0]
		var layer: GSTLayer = (parts[1] as GSTUndo).add_layer_for_ui(entry_id)["layer"]
		var manifest: GSTManifestEntry = lib.get_entry(entry_id)
		var param_name: String = OFFSET_FILTERS[entry_id]
		var param: Dictionary = _param(manifest, param_name)
		var uniform: String = GSTUniformNames.param_uniform(layer.id, manifest.function, param_name)
		var material: ShaderMaterial = ShaderMaterial.new()
		var result: GSTCodegenResult = GSTMaterialSync.sync(stack, lib, material, &"", Vector2(128, 128))
		assert_true(result.ok(), "%s syncs: %s" % [entry_id, result.error])
		assert_eq(float(material.get_shader_parameter(uniform)), float(param["texel_default"]), "%s unset texel param previews at texel_default" % entry_id)
		layer.unit = &"uv"
		GSTMaterialSync.sync(stack, lib, material, &"", Vector2(128, 128))
		assert_eq(float(material.get_shader_parameter(uniform)), float(param["default"]), "%s unset uv param previews at default" % entry_id)
	_release_histories()


func test_ref_filter_stacks_keep_uv() -> void:
	var lib: GSTLibrary = _scanned_library()
	var checked: int = 0
	for entry_id: String in OFFSET_FILTERS.keys():
		var name: String = entry_id.trim_prefix("filter/")
		var path: String = "%s/ref_filter_%s.tres" % [STACKS_DIR, name]
		var loaded: Dictionary = GSTStackIO.load(path, lib)
		assert_true(loaded["ok"], "%s loads: %s" % [path, loaded.get("reason", "")])
		if not loaded["ok"]:
			continue
		for layer: GSTLayer in (loaded["stack"] as GSTStack).layers:
			assert_eq(layer.unit, &"uv", "%s layer %s keeps uv" % [path, String(layer.id)])
			checked += 1
	assert_true(checked >= 5, "checked layers across the ref_filter stacks (got %d)" % checked)


func test_undo_of_a_texel_add_removes_the_layer_and_keeps_next_id() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = GSTStack.new()
	var undo: GSTUndo = _undo_for(stack, lib)
	var undo_redo: UndoRedo = _histories[_histories.size() - 1]
	undo.add_layer_for_ui("source/texture")
	var next_before: int = stack.next_id
	var count_before: int = stack.layers.size()
	var added: GSTLayer = undo.add_layer_for_ui("filter/outline")["layer"]
	assert_eq(added.unit, &"texel", "outline add is texel")
	var next_after_add: int = stack.next_id
	assert_true(next_after_add > next_before, "add advances next_id")
	undo_redo.undo()
	assert_eq(stack.layers.size(), count_before, "undo removes the layer")
	assert_eq(stack.next_id, next_after_add, "undo leaves next_id alone")
	undo_redo.redo()
	assert_eq(stack.layers.size(), count_before + 1, "redo restores the layer")
	assert_eq(GSTStackOps.find_layer(stack, added.id).unit, &"texel", "redo keeps unit texel")
	_release_histories()
