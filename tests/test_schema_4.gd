extends GSTTestBase

## Schema 4 and the v0.3 layer fields (V0_3_DESIGN_reviewed.md decisions 36,
## 38 `unit`, 43 `exposed`): when the header writes schema 4, how `unit` and
## `exposed` serialize and parse, and that schema 1 to 3 inputs open with both
## fields at their defaults.

const SCHEMA_1_HEADER: String = "// stack: {\"coord_space\":\"uv\",\"layers\":[{\"coord\":{\"offset\":[0.0,0.0],\"rotation\":0.0,\"scale\":[1.0,1.0],\"scroll\":[0.0,0.0],\"warp_strength\":0.0,\"warp_x\":\"\",\"warp_y\":\"\"},\"entry\":\"generative/fbm\",\"id\":\"0\",\"kind_out\":0,\"params\":{},\"slots\":{}},{\"coord\":null,\"entry\":\"fieldops/invert\",\"id\":\"1\",\"kind_out\":0,\"params\":{},\"slots\":{\"x\":\"0\"}}],\"next_id\":2,\"output_alpha\":\"\",\"output_color\":\"1\",\"schema\":1}"
const SCHEMA_2_HEADER: String = "// stack: {\"schema\":2,\"coord_space\":\"uv\",\"output_color\":\"1\",\"output_alpha\":\"\",\"next_id\":2,\"layers\":[{\"id\":\"0\",\"entry\":\"generative/fbm\",\"kind_out\":0,\"slots\":{},\"params\":{},\"coord\":{\"scale\":[1.0,1.0],\"offset\":[0.0,0.0],\"rotation\":0.0,\"scroll\":[0.0,0.0],\"warp_x\":\"\",\"warp_y\":\"\",\"warp_strength\":0.0},\"label\":\"base\"},{\"id\":\"1\",\"entry\":\"fieldops/invert\",\"kind_out\":0,\"slots\":{\"x\":\"0\"},\"params\":{},\"coord\":null}]}"
const SCHEMA_3_HEADER: String = "// stack: {\"schema\":3,\"coord_space\":\"uv\",\"output_color\":\"1\",\"output_alpha\":\"\",\"next_id\":2,\"layers\":[{\"id\":\"0\",\"entry\":\"generative/fbm\",\"kind_out\":0,\"slots\":{},\"params\":{},\"coord\":{\"scale\":[1.0,1.0],\"offset\":[0.0,0.0],\"rotation\":0.0,\"scroll\":[0.0,0.0],\"warp_x\":\"\",\"warp_y\":\"\",\"warp_strength\":0.0}},{\"id\":\"1\",\"entry\":\"fieldops/invert\",\"kind_out\":0,\"slots\":{\"x\":\"0\"},\"params\":{},\"coord\":null}]}"
const V0_2_STACK_PATH: String = "res://sandbox/stacks/ref_filter_box_blur.tres"


func _scanned_library() -> GSTLibrary:
	var lib: GSTLibrary = GSTLibrary.new()
	lib.scan()
	return lib


## fbm -> invert, no filter: schema 2 with every v0.3 field at default.
func _build_plain_stack(lib: GSTLibrary) -> GSTStack:
	var stack: GSTStack = GSTStack.new()
	var fbm: GSTLayer = GSTStackOps.add_layer(stack, "generative/fbm", GSTLayer.Kind.FIELD, true)
	var invert: GSTLayer = GSTStackOps.add_layer(stack, "fieldops/invert", GSTLayer.Kind.FIELD, false)
	GSTStackOps.assign_slot(stack, invert.id, "x", fbm.id, lib)
	stack.output_color = invert.id
	return stack


## fbm -> filter/box_blur: the filter taps a generated layer (schema 3).
func _build_tapped_stack(lib: GSTLibrary) -> GSTStack:
	var stack: GSTStack = GSTStack.new()
	var base: GSTLayer = GSTStackOps.add_layer(stack, "generative/fbm", GSTLayer.Kind.FIELD, true)
	var blur: GSTLayer = GSTStackOps.add_layer(stack, "filter/box_blur", GSTLayer.Kind.COLOR, false)
	GSTStackOps.assign_slot(stack, blur.id, "source", base.id, lib)
	stack.output_color = blur.id
	return stack


## source/texture -> filter/box_blur: a source-fed filter is not a tap.
func _build_source_fed_stack(lib: GSTLibrary) -> GSTStack:
	var stack: GSTStack = GSTStack.new()
	var tex: GSTLayer = GSTStackOps.add_layer(stack, "source/texture", GSTLayer.Kind.COLOR)
	var blur: GSTLayer = GSTStackOps.add_layer(stack, "filter/box_blur", GSTLayer.Kind.COLOR, false)
	GSTStackOps.assign_slot(stack, blur.id, "source", tex.id, lib)
	stack.output_color = blur.id
	return stack


func _schema_of(stack: GSTStack, lib: GSTLibrary) -> int:
	var json: JSON = JSON.new()
	assert_eq(json.parse(GSTHeader.serialize(stack, lib)), OK, "header JSON parses")
	return int((json.get_data() as Dictionary).get("schema", -1))


func _layer_keys(stack: GSTStack, index: int) -> Array:
	var json: JSON = JSON.new()
	json.parse(GSTHeader.serialize(stack))
	return ((json.get_data() as Dictionary)["layers"][index] as Dictionary).keys()


func test_header_constants_name_the_schema_ladder() -> void:
	assert_eq(GSTHeader.SCHEMA_VERSION, 6, "highest written schema is 6")
	assert_eq(GSTHeader.TAPPED_SCHEMA_VERSION, 3, "tapped stacks write schema 3")
	assert_eq(GSTHeader.UNTAPPED_SCHEMA_VERSION, 2, "untapped stacks write schema 2")
	assert_eq(GSTHeader.ACCEPTED_SCHEMAS, [1, 2, 3, 4, 5, 6] as Array[int], "schemas 1 to 6 are accepted")


func test_schema_4_when_any_layer_uses_texel_unit() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = _build_source_fed_stack(lib)
	assert_eq(_schema_of(stack, lib), 2, "source-fed filter at uv stays schema 2")
	stack.layers[1].unit = &"texel"
	assert_eq(_schema_of(stack, lib), 4, "a texel layer writes schema 4")


func test_schema_4_when_any_layer_has_exposed_entries() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = _build_plain_stack(lib)
	assert_eq(_schema_of(stack, lib), 2, "plain stack writes schema 2")
	stack.layers[0].exposed = {"gain": "base_gain"}
	assert_eq(_schema_of(stack, lib), 4, "a non-empty exposed writes schema 4")


func test_schema_4_when_a_source_layer_has_a_coord_block() -> void:
	var lib: GSTLibrary = _scanned_library()
	for entry_id: String in ["source/texture", "source/screen"]:
		var stack: GSTStack = GSTStack.new()
		var source: GSTLayer = GSTStackOps.add_layer(stack, entry_id, GSTLayer.Kind.COLOR)
		assert_eq(_schema_of(stack, lib), 2, "%s with a null coord block stays schema 2" % entry_id)
		source.coord = GSTCoordBlock.new()
		assert_eq(_schema_of(stack, lib), 4, "%s with a coord block writes schema 4" % entry_id)


func test_a_generator_coord_block_does_not_raise_the_schema() -> void:
	var lib: GSTLibrary = _scanned_library()
	assert_eq(_schema_of(_build_plain_stack(lib), lib), 2, "fbm carries a coord block and stays schema 2")


func test_tapped_stack_with_a_v0_3_field_writes_schema_4() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = _build_tapped_stack(lib)
	assert_eq(_schema_of(stack, lib), 3, "tapped stack writes schema 3")
	stack.layers[1].unit = &"texel"
	assert_eq(_schema_of(stack, lib), 4, "tapped plus texel writes schema 4")


func test_schema_rule_without_a_library_reads_layer_fields() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = _build_plain_stack(lib)
	stack.layers[0].exposed = {"gain": "base_gain"}
	assert_eq(int(JSON.parse_string(GSTHeader.serialize(stack))["schema"]), 4, "no library: exposed still raises schema 4")


func test_unit_and_exposed_serialize_only_when_non_default() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = _build_source_fed_stack(lib)
	for key: String in ["unit", "exposed"]:
		assert_false(_layer_keys(stack, 1).has(key), "default %s is not serialized" % key)
	stack.layers[1].unit = &"texel"
	assert_true(_layer_keys(stack, 1).has("unit"), "texel unit is serialized")
	assert_false(_layer_keys(stack, 1).has("exposed"), "empty exposed stays omitted beside unit")
	stack.layers[1].unit = &"uv"
	stack.layers[1].exposed = {"radius": "blur_radius"}
	assert_false(_layer_keys(stack, 1).has("unit"), "uv unit stays omitted beside exposed")
	assert_true(_layer_keys(stack, 1).has("exposed"), "non-empty exposed is serialized")


func test_stack_without_v0_3_fields_keeps_its_schema_2_header_byte_for_byte() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = GSTStack.new()
	var fbm: GSTLayer = GSTStackOps.add_layer(stack, "generative/fbm", GSTLayer.Kind.FIELD, true)
	var invert: GSTLayer = GSTStackOps.add_layer(stack, "fieldops/invert", GSTLayer.Kind.FIELD, false)
	GSTStackOps.assign_slot(stack, invert.id, "x", fbm.id, lib)
	stack.output_color = invert.id
	var line: String = GSTHeader.header_line(stack, lib, 1)
	assert_eq(line.replace("\"schema\":2", "\"schema\":1"), SCHEMA_1_HEADER, "header differs from the v0.1 header only in schema")
	assert_false(line.contains("\"unit\""), "no unit key")
	assert_false(line.contains("\"exposed\""), "no exposed key")


func test_schema_4_round_trips_unit_and_exposed() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = _build_source_fed_stack(lib)
	stack.layers[1].unit = &"texel"
	stack.layers[1].exposed = {"radius": "blur_radius"}
	var line: String = GSTHeader.header_line(stack, lib)
	var parsed: Dictionary = GSTHeader.parse(line, lib)
	assert_true(parsed["ok"], "schema 4 header parses: %s" % parsed["reason"])
	if not parsed["ok"]:
		return
	var blur: GSTLayer = (parsed["stack"] as GSTStack).layers[1]
	assert_eq(blur.unit, &"texel", "unit survives the header")
	assert_true(typeof(blur.unit) == TYPE_STRING_NAME, "unit parses as StringName")
	assert_eq(blur.exposed, {"radius": "blur_radius"}, "exposed survives the header")
	assert_eq((parsed["stack"] as GSTStack).layers[0].unit, &"uv", "an absent unit key reads uv")
	assert_true((parsed["stack"] as GSTStack).layers[0].exposed.is_empty(), "an absent exposed key reads empty")
	assert_eq(GSTHeader.header_line(parsed["stack"], lib), line, "reparsed stack serializes to the same header")


func test_schema_1_to_3_headers_open_with_v0_3_fields_at_default() -> void:
	var lib: GSTLibrary = _scanned_library()
	var headers: Dictionary = {1: SCHEMA_1_HEADER, 2: SCHEMA_2_HEADER, 3: SCHEMA_3_HEADER}
	for schema: int in headers.keys():
		var parsed: Dictionary = GSTHeader.parse(headers[schema], lib)
		assert_true(parsed["ok"], "schema %d header parses: %s" % [schema, parsed["reason"]])
		if not parsed["ok"]:
			continue
		for layer: GSTLayer in (parsed["stack"] as GSTStack).layers:
			assert_eq(layer.unit, &"uv", "schema %d layer %s unit reads uv" % [schema, String(layer.id)])
			assert_true(layer.exposed.is_empty(), "schema %d layer %s exposed reads empty" % [schema, String(layer.id)])


func test_schema_1_to_3_headers_ignore_unit_and_exposed_keys() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stray: String = "\"id\":\"1\",\"unit\":\"texel\",\"exposed\":{\"x\":\"y\"},"
	for header: String in [SCHEMA_1_HEADER, SCHEMA_2_HEADER, SCHEMA_3_HEADER]:
		var line: String = header.replace("\"id\":\"1\",", stray)
		var parsed: Dictionary = GSTHeader.parse(line, lib)
		assert_true(parsed["ok"], "header with stray v0.3 keys parses: %s" % parsed["reason"])
		if not parsed["ok"]:
			continue
		var layer: GSTLayer = (parsed["stack"] as GSTStack).layers[1]
		assert_eq(layer.unit, &"uv", "stray unit key is ignored")
		assert_true(layer.exposed.is_empty(), "stray exposed key is ignored")


func test_schema_4_refuses_an_unknown_unit_naming_the_layer() -> void:
	var lib: GSTLibrary = _scanned_library()
	var line: String = SCHEMA_3_HEADER.replace("\"schema\":3", "\"schema\":4").replace("\"id\":\"1\",", "\"id\":\"1\",\"unit\":\"furlong\",")
	var parsed: Dictionary = GSTHeader.parse(line, lib)
	assert_false(parsed["ok"], "an unknown unit refuses the header")
	assert_null(parsed["stack"], "no partial stack is offered")
	assert_true(String(parsed["reason"]).contains("layer 1"), "reason names the layer: %s" % parsed["reason"])
	assert_true(String(parsed["reason"]).contains("furlong"), "reason names the value: %s" % parsed["reason"])


func test_schema_4_accepts_uv_and_texel_unit_values() -> void:
	var lib: GSTLibrary = _scanned_library()
	for unit: String in ["uv", "texel"]:
		var line: String = SCHEMA_3_HEADER.replace("\"schema\":3", "\"schema\":4").replace("\"id\":\"1\",", "\"id\":\"1\",\"unit\":\"%s\"," % unit)
		assert_true(GSTHeader.parse(line, lib)["ok"], "unit %s parses" % unit)


func test_schema_7_is_refused_and_reports_schema_6_as_expected() -> void:
	var lib: GSTLibrary = _scanned_library()
	var line: String = "// stack: {\"schema\":7,\"coord_space\":\"uv\",\"output_color\":\"\",\"output_alpha\":\"\",\"next_id\":0,\"layers\":[]}"
	var parsed: Dictionary = GSTHeader.parse(line, lib)
	assert_false(parsed["ok"], "schema 7 is refused")
	assert_true(String(parsed["reason"]).contains("unknown stack header schema 7"), "refusal names the schema: %s" % parsed["reason"])
	assert_true(String(parsed["reason"]).contains("(expected 6)"), "refusal reports 6 as the highest: %s" % parsed["reason"])


func test_export_header_carries_schema_4_and_reopens() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = _build_source_fed_stack(lib)
	stack.layers[1].unit = &"texel"
	stack.layers[1].exposed = {"radius": "blur_radius"}
	var line: String = GSTHeader.header_line(stack, lib)
	assert_true(line.contains("\"schema\":4"), "header line writes schema 4: %s" % line)
	assert_false(line.contains("\n"), "schema 4 header stays one line")


func test_tres_round_trips_unit_and_exposed() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = _build_source_fed_stack(lib)
	stack.layers[1].unit = &"texel"
	stack.layers[1].exposed = {"radius": "blur_radius"}
	var path: String = "user://gst_test_schema_4.tres"
	var save_result: Dictionary = GSTStackIO.save(stack, path)
	assert_true(save_result["ok"], "save succeeds: %s" % save_result["reason"])
	var text: String = FileAccess.get_file_as_string(path)
	assert_true(text.contains("unit = &\"texel\""), "non-default unit is written to the .tres")
	assert_true(text.contains("exposed = "), "non-empty exposed is written to the .tres")
	var load_result: Dictionary = GSTStackIO.load(path, lib)
	assert_true(load_result["ok"], "load succeeds: %s" % load_result["reason"])
	if load_result["ok"]:
		var blur: GSTLayer = (load_result["stack"] as GSTStack).layers[1]
		assert_eq(blur.unit, &"texel", "unit survives the .tres")
		assert_true(typeof(blur.unit) == TYPE_STRING_NAME, "unit loads as StringName")
		assert_eq(blur.exposed, {"radius": "blur_radius"}, "exposed survives the .tres")
		assert_eq((load_result["stack"] as GSTStack).layers[0].unit, &"uv", "the other layer keeps uv")
	DirAccess.remove_absolute(path)


func test_v0_2_stack_tres_loads_with_v0_3_fields_at_default() -> void:
	var lib: GSTLibrary = _scanned_library()
	var load_result: Dictionary = GSTStackIO.load(V0_2_STACK_PATH, lib)
	assert_true(load_result["ok"], "%s loads: %s" % [V0_2_STACK_PATH, load_result["reason"]])
	if not load_result["ok"]:
		return
	for layer: GSTLayer in (load_result["stack"] as GSTStack).layers:
		assert_eq(layer.unit, &"uv", "layer %s unit reads uv" % String(layer.id))
		assert_true(layer.exposed.is_empty(), "layer %s exposed reads empty" % String(layer.id))
	assert_eq(_schema_of(load_result["stack"], lib), 2, "the v0.2 stack still writes its v0.2 schema")
