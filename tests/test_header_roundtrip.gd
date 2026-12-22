extends GSTTestBase

## GSTHeader: serialize/parse the one-line stack JSON header.


func _scanned_library() -> GSTLibrary:
	var lib: GSTLibrary = GSTLibrary.new()
	lib.scan()
	return lib


## Shipped manifests (generative/hash, generative/fbm, fieldops/invert,
## color/fill, color/palette), covering every param type in the roster (int,
## float, color, vec3), a coord block with a warp ref, and a slot ref.
func _build_stack(lib: GSTLibrary) -> Dictionary:
	var stack: GSTStack = GSTStack.new()

	var hash_layer: GSTLayer = GSTStackOps.add_layer(stack, "generative/hash", GSTLayer.Kind.FIELD, true)

	var fbm: GSTLayer = GSTStackOps.add_layer(stack, "generative/fbm", GSTLayer.Kind.FIELD, true)
	fbm.coord.scale = Vector2(1.5, 0.5)
	fbm.coord.offset = Vector2(-0.25, 0.75)
	fbm.coord.rotation = 0.2
	fbm.coord.scroll = Vector2(0.1, 0.0)
	fbm.coord.warp_x = hash_layer.id
	fbm.coord.warp_strength = 0.4
	fbm.params["octaves"] = 6
	fbm.params["gain"] = 0.65

	var invert: GSTLayer = GSTStackOps.add_layer(stack, "fieldops/invert", GSTLayer.Kind.FIELD, false)
	GSTStackOps.assign_slot(stack, invert.id, "x", fbm.id, lib)

	var fill: GSTLayer = GSTStackOps.add_layer(stack, "color/fill", GSTLayer.Kind.COLOR, false)
	fill.params["color"] = Color(0.9, 0.1, 0.3, 0.8)

	var palette: GSTLayer = GSTStackOps.add_layer(stack, "color/palette", GSTLayer.Kind.COLOR, false)
	GSTStackOps.assign_slot(stack, palette.id, "t", invert.id, lib)
	palette.params["a"] = Vector3(0.2, 0.3, 0.4)

	stack.output_color = palette.id
	stack.output_alpha = invert.id
	stack.next_id = 7

	return {"stack": stack, "hash": hash_layer, "fbm": fbm, "invert": invert, "fill": fill, "palette": palette}


func test_serialize_parse_recodegen_byte_equal_to_exported_body() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = (_build_stack(lib)["stack"] as GSTStack)

	var exported: GSTCodegenResult = GSTCodegen.generate_result(stack, lib)
	assert_true(exported.ok(), "exported stack codegen succeeds: %s" % exported.error)

	var found: Dictionary = GSTOverwriteCheck.find_header_line(exported.code)
	assert_true(found["found"], "exported text carries a '// stack:' header line")

	var parsed: Dictionary = GSTHeader.parse(found["line"], lib)
	assert_true(parsed["ok"], "header parses back: %s" % parsed["reason"])

	var reparsed: GSTCodegenResult = GSTCodegen.generate_result(parsed["stack"], lib)
	assert_true(reparsed.ok(), "re-codegen of the reparsed stack succeeds: %s" % reparsed.error)

	var reparsed_found: Dictionary = GSTOverwriteCheck.find_header_line(reparsed.code)
	assert_true(reparsed_found["found"], "re-codegen text also carries a header line")
	assert_eq(reparsed_found["body"], found["body"], "re-codegen body is byte-equal to the originally exported body")


func test_header_line_is_exactly_one_line() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = (_build_stack(lib)["stack"] as GSTStack)

	var line: String = GSTHeader.header_line(stack)
	assert_false(line.contains("\n"), "header_line() never embeds a newline")

	var exported: GSTCodegenResult = GSTCodegen.generate_result(stack, lib)
	var header_line_count: int = 0
	for text_line: String in exported.code.split("\n"):
		if text_line.begins_with(GSTHeader.HEADER_PREFIX):
			header_line_count += 1
	assert_eq(header_line_count, 1, "exactly one '// stack:' line exists in the exported text")


## The exported text has "//" comments above the header (the license
## notice); a body that itself contains "//" comments below the header must
## not make find_header_line/parse match the wrong line.
func test_body_containing_slash_slash_comments_still_parses() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = (_build_stack(lib)["stack"] as GSTStack)
	var header_line: String = GSTHeader.header_line(stack)

	var text: String = "\n".join([
		"// GoShade Turbo generated shader. MIT License.",
		header_line,
		"",
		"// a hand-added comment inside the body",
		"shader_type canvas_item;",
		"// another stray comment",
		"void fragment() {}",
	])

	var found: Dictionary = GSTOverwriteCheck.find_header_line(text)
	assert_true(found["found"], "header line is found despite surrounding '//' comments")
	assert_eq(found["line"], header_line, "the found line is exactly the header line, not a stray comment")

	var parsed: Dictionary = GSTHeader.parse(found["line"], lib)
	assert_true(parsed["ok"], "parse succeeds on the header line found inside a commented body: %s" % parsed["reason"])
	assert_eq((parsed["stack"] as GSTStack).layers.size(), 5, "parsed stack has the expected layer count")


func test_parse_refuses_missing_header_prefix() -> void:
	var lib: GSTLibrary = _scanned_library()
	var parsed: Dictionary = GSTHeader.parse("shader_type canvas_item;", lib)
	assert_false(parsed["ok"], "a line with no '// stack: ' prefix is refused")
	assert_true(parsed["reason"].contains("prefix"), "refusal names the missing prefix: %s" % parsed["reason"])


func test_parse_refuses_unparsable_json() -> void:
	var lib: GSTLibrary = _scanned_library()
	var parsed: Dictionary = GSTHeader.parse("// stack: {not valid json", lib)
	assert_false(parsed["ok"], "unparsable JSON after the prefix is refused")
	assert_true(parsed["reason"].contains("unparsable"), "refusal names the unparsable JSON: %s" % parsed["reason"])


func test_parse_refuses_unknown_schema() -> void:
	var lib: GSTLibrary = _scanned_library()
	var line: String = "// stack: {\"schema\":6,\"coord_space\":\"uv\",\"output_color\":\"\",\"output_alpha\":\"\",\"next_id\":0,\"layers\":[]}"
	var parsed: Dictionary = GSTHeader.parse(line, lib)
	assert_false(parsed["ok"], "schema 6 is refused (only schemas 1 to 5 are known)")
	assert_true(parsed["reason"].contains("unknown stack header schema 6"), "refusal keeps the unknown-schema message: %s" % parsed["reason"])
	assert_true(parsed["reason"].contains("(expected 5)"), "refusal reports the highest written schema: %s" % parsed["reason"])


func test_parse_accepts_schema_3() -> void:
	var lib: GSTLibrary = _scanned_library()
	var line: String = "// stack: {\"schema\":3,\"coord_space\":\"uv\",\"output_color\":\"\",\"output_alpha\":\"\",\"next_id\":0,\"layers\":[]}"
	var parsed: Dictionary = GSTHeader.parse(line, lib)
	assert_true(parsed["ok"], "schema 3 parses: %s" % parsed["reason"])


## The header v0.1 wrote for _build_small_stack, captured from v0.1 code
## (schema 1, no label/enabled/param_links keys). Decision 23.
const V0_1_SMALL_HEADER: String = "// stack: {\"coord_space\":\"uv\",\"layers\":[{\"coord\":{\"offset\":[0.0,0.0],\"rotation\":0.0,\"scale\":[1.0,1.0],\"scroll\":[0.0,0.0],\"warp_strength\":0.0,\"warp_x\":\"\",\"warp_y\":\"\"},\"entry\":\"generative/fbm\",\"id\":\"0\",\"kind_out\":0,\"params\":{},\"slots\":{}},{\"coord\":null,\"entry\":\"fieldops/invert\",\"id\":\"1\",\"kind_out\":0,\"params\":{},\"slots\":{\"x\":\"0\"}}],\"next_id\":2,\"output_alpha\":\"\",\"output_color\":\"1\",\"schema\":1}"


## generative/fbm wired into fieldops/invert, output_color the invert: the
## stack V0_1_SMALL_HEADER was captured from.
func _build_small_stack(lib: GSTLibrary) -> GSTStack:
	var stack: GSTStack = GSTStack.new()
	var fbm: GSTLayer = GSTStackOps.add_layer(stack, "generative/fbm", GSTLayer.Kind.FIELD, true)
	var invert: GSTLayer = GSTStackOps.add_layer(stack, "fieldops/invert", GSTLayer.Kind.FIELD, false)
	GSTStackOps.assign_slot(stack, invert.id, "x", fbm.id, lib)
	stack.output_color = invert.id
	return stack


func test_schema_1_header_opens_with_v0_2_fields_at_default() -> void:
	var lib: GSTLibrary = _scanned_library()
	var parsed: Dictionary = GSTHeader.parse(V0_1_SMALL_HEADER, lib)
	assert_true(parsed["ok"], "a schema 1 header parses: %s" % parsed["reason"])
	if not parsed["ok"]:
		return
	var stack: GSTStack = parsed["stack"]
	assert_eq(stack.layers.size(), 2, "schema 1 header keeps its layers")
	for layer: GSTLayer in stack.layers:
		assert_eq(layer.label, "", "layer %s label defaults to empty" % String(layer.id))
		assert_true(layer.enabled, "layer %s enabled defaults to true" % String(layer.id))
		assert_true(layer.param_links.is_empty(), "layer %s param_links defaults to empty" % String(layer.id))
	print("test_schema_1_header_opens_with_v0_2_fields_at_default: ok=%s, %d layers at label \"\", enabled true, param_links empty" % [parsed["ok"], stack.layers.size()])


func test_schema_1_header_ignores_v0_2_keys() -> void:
	var lib: GSTLibrary = _scanned_library()
	var line: String = V0_1_SMALL_HEADER.replace("\"id\":\"1\",", "\"enabled\":false,\"id\":\"1\",\"label\":\"x\",")
	var parsed: Dictionary = GSTHeader.parse(line, lib)
	assert_true(parsed["ok"], "schema 1 header with stray v0.2 keys parses: %s" % parsed["reason"])
	if not parsed["ok"]:
		return
	var invert: GSTLayer = (parsed["stack"] as GSTStack).layers[1]
	assert_eq(invert.label, "", "schema 1 opens label at its default regardless of keys")
	assert_true(invert.enabled, "schema 1 opens enabled at its default regardless of keys")


func test_header_without_v0_2_fields_differs_from_v0_1_only_in_schema() -> void:
	var lib: GSTLibrary = _scanned_library()
	var line: String = GSTHeader.header_line(_build_small_stack(lib), null, 1)
	assert_true(line.contains("\"schema\":2"), "header writes schema 2: %s" % line)
	assert_eq(line.replace("\"schema\":2", "\"schema\":1"), V0_1_SMALL_HEADER, "header differs from the v0.1 string only in the schema value")


func test_v0_2_fields_serialize_only_when_non_default() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = _build_small_stack(lib)
	var invert: GSTLayer = stack.layers[1]
	invert.label = "edge"
	var line: String = GSTHeader.header_line(stack)
	var json: JSON = JSON.new()
	assert_eq(json.parse(GSTHeader.serialize(stack)), OK, "serialized header is valid JSON")
	var layers: Array = (json.get_data() as Dictionary)["layers"]
	var fbm_keys: Array = (layers[0] as Dictionary).keys()
	var invert_keys: Array = (layers[1] as Dictionary).keys()
	for key: String in ["label", "enabled", "param_links"]:
		assert_false(fbm_keys.has(key), "default %s is not serialized" % key)
	assert_true(invert_keys.has("label"), "non-default label is serialized")
	assert_false(invert_keys.has("enabled"), "default enabled is not serialized beside a set label")
	assert_false(invert_keys.has("param_links"), "empty param_links is not serialized beside a set label")
	assert_false(line.contains("\n"), "header with v0.2 fields stays one line")


func test_schema_2_round_trips_label_enabled_and_param_links() -> void:
	var lib: GSTLibrary = _scanned_library()
	var ctx: Dictionary = _build_stack(lib)
	var stack: GSTStack = ctx["stack"]
	var hash_layer: GSTLayer = ctx["hash"]
	var fbm: GSTLayer = ctx["fbm"]
	var invert: GSTLayer = ctx["invert"]
	fbm.label = "clouds base"
	invert.enabled = false
	fbm.param_links = {"gain": {"target": hash_layer.id, "amount": -0.35}, "octaves": {"target": hash_layer.id, "amount": 1.0}}

	var parsed: Dictionary = GSTHeader.parse(GSTHeader.header_line(stack), lib)
	assert_true(parsed["ok"], "schema 2 header parses: %s" % parsed["reason"])
	if not parsed["ok"]:
		return
	var reparsed: GSTStack = parsed["stack"]
	var reparsed_fbm: GSTLayer = GSTStackOps.find_layer(reparsed, fbm.id)
	var reparsed_invert: GSTLayer = GSTStackOps.find_layer(reparsed, invert.id)
	var reparsed_hash: GSTLayer = GSTStackOps.find_layer(reparsed, hash_layer.id)

	assert_eq(reparsed_fbm.label, "clouds base", "label round-trips")
	assert_eq(reparsed_invert.label, "", "unset label stays empty")
	assert_false(reparsed_invert.enabled, "enabled false round-trips")
	assert_true(reparsed_fbm.enabled, "unset enabled stays true")
	assert_eq(reparsed_fbm.param_links.size(), 2, "both param links round-trip")
	var gain_link: Dictionary = reparsed_fbm.param_links.get("gain", {})
	assert_eq(gain_link.get("target"), hash_layer.id, "link target round-trips by value")
	assert_true(typeof(gain_link.get("target")) == TYPE_STRING_NAME, "link target round-trips as StringName")
	assert_eq(gain_link.get("amount"), -0.35, "link amount round-trips by value")
	assert_true(typeof(gain_link.get("amount")) == TYPE_FLOAT, "link amount round-trips as float")
	var octaves_link: Dictionary = reparsed_fbm.param_links.get("octaves", {})
	assert_true(typeof(octaves_link.get("amount")) == TYPE_FLOAT, "amount 1.0 round-trips as float, not int")
	assert_true(reparsed_hash.param_links.is_empty(), "unset param_links stays empty")
	assert_eq(GSTHeader.header_line(reparsed), GSTHeader.header_line(stack), "reparsed stack serializes to the same header")


func test_every_param_type_round_trips() -> void:
	var lib: GSTLibrary = _scanned_library()
	var ctx: Dictionary = _build_stack(lib)
	var stack: GSTStack = ctx["stack"]

	var parsed: Dictionary = GSTHeader.parse(GSTHeader.header_line(stack), lib)
	assert_true(parsed["ok"], "header parses: %s" % parsed["reason"])
	var reparsed: GSTStack = parsed["stack"]

	var fbm_id: StringName = (ctx["fbm"] as GSTLayer).id
	var fill_id: StringName = (ctx["fill"] as GSTLayer).id
	var palette_id: StringName = (ctx["palette"] as GSTLayer).id

	var reparsed_fbm: GSTLayer = GSTStackOps.find_layer(reparsed, fbm_id)
	var reparsed_fill: GSTLayer = GSTStackOps.find_layer(reparsed, fill_id)
	var reparsed_palette: GSTLayer = GSTStackOps.find_layer(reparsed, palette_id)

	assert_eq(reparsed_fbm.params.get("octaves"), 6, "int param 'octaves' round-trips by value")
	assert_true(typeof(reparsed_fbm.params.get("octaves")) == TYPE_INT, "int param 'octaves' round-trips as int, not float")
	assert_eq(reparsed_fbm.params.get("gain"), 0.65, "float param 'gain' round-trips by value")

	assert_eq(reparsed_fill.params.get("color"), Color(0.9, 0.1, 0.3, 0.8), "color param round-trips by value")
	assert_true(typeof(reparsed_fill.params.get("color")) == TYPE_COLOR, "color param round-trips as Color")

	assert_eq(reparsed_palette.params.get("a"), Vector3(0.2, 0.3, 0.4), "vec3 param round-trips by value")
	assert_true(typeof(reparsed_palette.params.get("a")) == TYPE_VECTOR3, "vec3 param round-trips as Vector3")


## An imported project texture used as the source/image `image` value.
const TEXTURE_PATH: String = "res://addons/goshade_turbo/assets/preview_default.png"
## A texture path that names no file.
const MISSING_TEXTURE_PATH: String = "res://gst_test_missing_texture.png"


## Decision 27: the header stores the texture's resource_path string and
## parse loads it back.
func test_texture_param_round_trips_as_its_path() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = GSTStack.new()
	var image: GSTLayer = GSTStackOps.add_layer(stack, "source/image", GSTLayer.Kind.COLOR, true)
	image.params["image"] = load(TEXTURE_PATH) as Texture2D
	stack.output_color = image.id

	var line: String = GSTHeader.header_line(stack)
	assert_true(line.contains("\"image\":\"%s\"" % TEXTURE_PATH), "header stores the texture path string: %s" % line)
	var parsed: Dictionary = GSTHeader.parse(line, lib)
	assert_true(parsed["ok"], "header with a texture param parses: %s" % parsed["reason"])
	assert_true((parsed.get("missing_textures", [""]) as Array).is_empty(), "no texture is reported missing")
	if not parsed["ok"]:
		return
	var value: Variant = (parsed["stack"] as GSTStack).layers[0].params.get("image")
	assert_true(value is Texture2D, "texture param parses back as a Texture2D")
	if value is Texture2D:
		assert_eq((value as Texture2D).resource_path, TEXTURE_PATH, "parsed texture keeps its path")
	assert_eq(GSTHeader.header_line(parsed["stack"]), line, "reparsed stack serializes to the same header")


## Decision 27: a missing texture file leaves the param unset, reports the
## path, and still opens the stack.
func test_missing_texture_path_reopens_with_path_reported() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = GSTStack.new()
	var image: GSTLayer = GSTStackOps.add_layer(stack, "source/image", GSTLayer.Kind.COLOR, true)
	stack.output_color = image.id
	var line: String = GSTHeader.header_line(stack).replace("\"params\":{}", "\"params\":{\"image\":\"%s\"}" % MISSING_TEXTURE_PATH)
	assert_true(line.contains(MISSING_TEXTURE_PATH), "test header references the missing path: %s" % line)

	var parsed: Dictionary = GSTHeader.parse(line, lib)
	assert_true(parsed["ok"], "header referencing a missing texture parses: %s" % parsed["reason"])
	var missing: Array[String] = parsed.get("missing_textures", [] as Array[String])
	assert_eq(missing, [MISSING_TEXTURE_PATH] as Array[String], "missing texture path is reported")
	if parsed["ok"]:
		var reparsed: GSTLayer = (parsed["stack"] as GSTStack).layers[0]
		assert_false(reparsed.has_param_value(&"image"), "missing texture param is left unset")
	print("test_missing_texture_path_reopens_with_path_reported: ok=%s, missing_textures=%s" % [parsed["ok"], missing])


func test_labels_leave_every_shipped_function_export_byte_identical() -> void:
	var labeled: GSTLibrary = _scanned_library()
	var unlabeled: GSTLibrary = GSTLibrary.new()
	for id: String in labeled.entries:
		var copy: GSTManifestEntry = labeled.get_entry(id).duplicate(true) as GSTManifestEntry
		for schema: Array[Dictionary] in [copy.inputs, copy.params]:
			for item: Dictionary in schema:
				item.erase("label")
				item.erase("description")
		unlabeled.add_entry(copy)
	for id: String in labeled.entries:
		var entry: GSTManifestEntry = labeled.get_entry(id)
		var stack: GSTStack = GSTStack.new()
		var source: GSTLayer = GSTStackOps.add_layer(stack, "source/texture", GSTLayer.Kind.COLOR)
		var layer: GSTLayer = GSTStackOps.add_layer(stack, id, entry.kind_out, entry.coord)
		layer.manifest = entry
		for input: Dictionary in entry.inputs:
			layer.slots[String(input["name"])] = source.id
		for param: Dictionary in entry.params:
			layer.params[String(param["name"])] = GSTManifestEntry.param_default(param)
		stack.output_color = layer.id
		var with_labels: GSTCodegenResult = GSTCodegen.generate_result(stack, labeled)
		assert_true(with_labels.ok(), "%s generates with labels: %s" % [id, with_labels.error])
		var header: String = GSTHeader.header_line(stack)
		layer.manifest = unlabeled.get_entry(id)
		var without_labels: GSTCodegenResult = GSTCodegen.generate_result(stack, unlabeled)
		assert_true(without_labels.ok(), "%s generates without labels: %s" % [id, without_labels.error])
		assert_eq(with_labels.code, without_labels.code, "%s export is byte-identical with or without presentation metadata" % id)
		assert_eq(GSTHeader.header_line(stack), header, "%s header retains original keys and values" % id)


const TAP_BOX_BLUR_PATH: String = "res://sandbox/stacks/tap_box_blur_fbm.tres"
const TAP_NESTED_PATH: String = "res://sandbox/stacks/tap_nested.tres"


## fbm -> filter/box_blur: the filter's source slot targets a generated layer.
func _build_tapped_stack(lib: GSTLibrary) -> GSTStack:
	var stack: GSTStack = GSTStack.new()
	var base: GSTLayer = GSTStackOps.add_layer(stack, "generative/fbm", GSTLayer.Kind.FIELD, true)
	var blur: GSTLayer = GSTStackOps.add_layer(stack, "filter/box_blur", GSTLayer.Kind.COLOR, false)
	GSTStackOps.assign_slot(stack, blur.id, "source", base.id, lib)
	stack.output_color = blur.id
	return stack


## texture source -> filter/box_blur: a filter over a source layer is not a tap.
func _build_source_fed_filter_stack(lib: GSTLibrary) -> GSTStack:
	var stack: GSTStack = GSTStack.new()
	var tex: GSTLayer = GSTStackOps.add_layer(stack, "source/texture", GSTLayer.Kind.COLOR)
	var blur: GSTLayer = GSTStackOps.add_layer(stack, "filter/box_blur", GSTLayer.Kind.COLOR, false)
	GSTStackOps.assign_slot(stack, blur.id, "source", tex.id, lib)
	stack.output_color = blur.id
	return stack


func _schema_of(line: String) -> int:
	var json: JSON = JSON.new()
	assert_eq(json.parse(line.substr(GSTHeader.HEADER_PREFIX.length())), OK, "header JSON parses")
	return int((json.get_data() as Dictionary).get("schema", -1))


func test_tapped_stack_header_writes_schema_3_and_untapped_writes_schema_2() -> void:
	var lib: GSTLibrary = _scanned_library()
	var tapped: GSTStack = _build_tapped_stack(lib)
	var tapped_line: String = GSTHeader.header_line(tapped, lib)
	assert_true(tapped_line.contains("\"schema\":3"), "tapped header writes schema 3: %s" % tapped_line)
	assert_false(tapped_line.contains("\n"), "tapped header stays one line")

	assert_eq(_schema_of(GSTHeader.header_line(_build_source_fed_filter_stack(lib), lib)), 2, "a source-fed filter stays schema 2")
	assert_eq(_schema_of(GSTHeader.header_line(_build_stack(lib)["stack"], lib)), 2, "a stack with no filter stays schema 2")

	var exported: GSTCodegenResult = GSTCodegen.generate_result(tapped, lib)
	assert_true(exported.ok(), "tapped stack codegen succeeds: %s" % exported.error)
	assert_true(String(GSTOverwriteCheck.find_header_line(exported.code)["line"]).contains("\"schema\":3"), "exported text carries the schema 3 header")


func test_serialize_without_library_reads_layer_manifest() -> void:
	var lib: GSTLibrary = _scanned_library()
	var tapped: GSTStack = _build_tapped_stack(lib)
	for layer: GSTLayer in tapped.layers:
		layer.manifest = null
	assert_eq(_schema_of(GSTHeader.header_line(tapped)), 2, "no library and no manifest cannot detect a tap: schema 2")
	for layer: GSTLayer in tapped.layers:
		layer.manifest = lib.get_entry(layer.entry)
	assert_eq(_schema_of(GSTHeader.header_line(tapped)), 3, "no library, manifests attached: schema 3")
	assert_eq(_schema_of(GSTHeader.HEADER_PREFIX + GSTHeader.serialize(tapped)), 3, "serialize() without a library reads layer.manifest")
	var source_fed: GSTStack = _build_source_fed_filter_stack(lib)
	for layer: GSTLayer in source_fed.layers:
		layer.manifest = lib.get_entry(layer.entry)
	assert_eq(_schema_of(GSTHeader.header_line(source_fed)), 2, "no library, source-fed filter: schema 2")


func test_tapped_stack_schema_3_round_trips_through_parse() -> void:
	var lib: GSTLibrary = _scanned_library()
	var tapped: GSTStack = _build_tapped_stack(lib)
	var line: String = GSTHeader.header_line(tapped, lib)
	var parsed: Dictionary = GSTHeader.parse(line, lib)
	assert_true(parsed["ok"], "schema 3 header parses: %s" % parsed["reason"])
	if parsed["ok"]:
		assert_eq(GSTHeader.header_line(parsed["stack"], lib), line, "reparsed tapped stack serializes to the same header")


func test_shipped_tap_stacks_export_reopen_and_recodegen_byte_equal() -> void:
	var lib: GSTLibrary = _scanned_library()
	for path: String in [TAP_BOX_BLUR_PATH, TAP_NESTED_PATH]:
		var loaded: Dictionary = GSTStackIO.load(path, lib)
		assert_true(loaded["ok"], "%s loads: %s" % [path, loaded["reason"]])
		if not loaded["ok"]:
			continue
		var exported: GSTCodegenResult = GSTCodegen.generate_result(loaded["stack"], lib)
		assert_true(exported.ok(), "%s codegen succeeds: %s" % [path, exported.error])
		var found: Dictionary = GSTOverwriteCheck.find_header_line(exported.code)
		assert_true(String(found["line"]).contains("\"schema\":3"), "%s exports a schema 3 header" % path)

		var parsed: Dictionary = GSTHeader.parse(found["line"], lib)
		assert_true(parsed["ok"], "%s header parses: %s" % [path, parsed["reason"]])
		if not parsed["ok"]:
			continue
		var reparsed: GSTCodegenResult = GSTCodegen.generate_result(parsed["stack"], lib)
		assert_true(reparsed.ok(), "%s re-codegen succeeds: %s" % [path, reparsed.error])
		assert_eq(reparsed.code, exported.code, "%s re-codegen is byte-equal to the export" % path)


func test_header_omits_gen_at_revision_1_and_writes_it_above() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = (_build_stack(lib)["stack"] as GSTStack)
	assert_false(GSTHeader.header_line(stack, lib, 1).contains("\"gen\""), "revision 1 writes no gen key")
	assert_true(GSTHeader.header_line(stack, lib).contains("\"gen\":%d" % GSTCodegen.BODY_REVISION), "the current revision writes its gen key")
	var line: String = GSTHeader.header_line(stack, lib, 2)
	assert_true(line.contains("\"gen\":2"), "revision 2 writes gen: 2: %s" % line)
	assert_false(line.contains("\n"), "a header with gen stays one line")


func test_gen_absent_parses_as_1_and_gen_is_read_when_present() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = (_build_stack(lib)["stack"] as GSTStack)
	var absent: Dictionary = GSTHeader.parse(GSTHeader.header_line(stack, lib, 1), lib)
	assert_true(absent["ok"], "header without gen parses: %s" % absent["reason"])
	assert_eq(absent["gen"], 1, "absent gen reads 1")
	var explicit_one: Dictionary = GSTHeader.parse(GSTHeader.header_line(stack, lib, 2).replace("\"gen\":2", "\"gen\":1"), lib)
	assert_eq(explicit_one["gen"], 1, "gen: 1 reads 1")
	var zero: Dictionary = GSTHeader.parse(GSTHeader.header_line(stack, lib, 2).replace("\"gen\":2", "\"gen\":0"), lib)
	assert_eq(zero["gen"], 0, "gen: 0 reads 0")
	var two: Dictionary = GSTHeader.parse(GSTHeader.header_line(stack, lib, 2), lib)
	assert_eq(two["gen"], 2, "gen: 2 reads 2")
	var refused: Dictionary = GSTHeader.parse("// stack: not json", lib)
	assert_false(refused["ok"], "an unparsable header still refuses")


func test_gen_never_raises_the_schema() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = (_build_stack(lib)["stack"] as GSTStack)
	assert_eq(_schema_of(GSTHeader.header_line(stack, lib, 2)), 2, "gen: 2 on an untapped stack stays schema 2")
	var tapped: GSTStack = _build_tapped_stack(lib)
	assert_eq(_schema_of(GSTHeader.header_line(tapped, lib, 2)), 3, "gen: 2 on a tapped stack stays schema 3")
	assert_eq(_schema_of(GSTHeader.header_line(stack, lib, 0)), 2, "gen: 0 stays schema 2")


func test_gen_round_trips_through_parse_and_serialize() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = (_build_stack(lib)["stack"] as GSTStack)
	var line: String = GSTHeader.header_line(stack, lib, 2)
	var parsed: Dictionary = GSTHeader.parse(line, lib)
	assert_true(parsed["ok"], "header with gen parses: %s" % parsed["reason"])
	if parsed["ok"]:
		assert_eq(GSTHeader.header_line(parsed["stack"], lib, parsed["gen"]), line, "reparsed stack with its own gen serializes to the same header")


func test_parse_refuses_an_invalid_exposed_name_naming_layer_param_and_rule() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = GSTStack.new()
	var fbm: GSTLayer = GSTStackOps.add_layer(stack, "generative/fbm", GSTLayer.Kind.FIELD, true)
	fbm.exposed = {"gain": "space_coord"}
	var parsed: Dictionary = GSTHeader.parse(GSTHeader.header_line(stack, lib), lib)
	assert_false(parsed["ok"], "an exposed name codegen declares refuses the header")
	assert_null(parsed["stack"], "no partial stack is offered")
	var reason: String = String(parsed["reason"])
	assert_true(reason.contains("layer %s" % String(fbm.id)) and reason.contains("gain") and reason.contains("\"space_coord\" is reserved by GoShade Turbo codegen."), "the reason names layer, param and rule: %s" % reason)
	fbm.exposed = {"gain": "cloud_gain"}
	assert_true(GSTHeader.parse(GSTHeader.header_line(stack, lib), lib)["ok"], "a valid exposed name parses")


func test_schema_5_binding_reopen_and_refusal() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = _build_tapped_stack(lib)
	var blur: GSTLayer = stack.layers[1]
	blur.unit = &"texel"
	var before: String = GSTHeader.header_line(stack, lib)
	blur.animation = {"radius": {"source": "manual", "amount": -0.5}}
	var line: String = GSTHeader.header_line(stack, lib)
	assert_eq(_schema_of(line), 5, "animation overrides texel and tap schemas")
	var parsed: Dictionary = GSTHeader.parse(line, lib)
	assert_true(parsed["ok"], parsed["reason"])
	if parsed["ok"]:
		assert_eq(GSTHeader.header_line(parsed["stack"], lib), line, "animated header round trip")
	for schema: int in range(1, 5):
		var legacy: Dictionary = GSTHeader.parse(line.replace("\"schema\":5", "\"schema\":%d" % schema), lib)
		assert_true(legacy["ok"] and legacy["stack"].layers[1].animation.is_empty(), "old schema ignores animation")
	var data: Dictionary = JSON.parse_string(GSTHeader.serialize(stack, lib))
	for invalid: Variant in [[], {"radius": false}, {"radius": {"source": "manual", "amount": 2.0}}, {"unknown": {}}]:
		data["layers"][1]["animation"] = invalid
		var refused: Dictionary = GSTHeader.parse(GSTHeader.HEADER_PREFIX + JSON.stringify(data), lib)
		assert_false(refused["ok"], "reject malformed animation %s" % str(invalid))
		assert_null(refused["stack"], "no partial parse")
		assert_true(refused["reason"].contains("layer 1"), refused["reason"])
	blur.animation.clear()
	assert_eq(GSTHeader.header_line(stack, lib), before, "removal restores previous header bytes")


func test_default_gen_tracks_scroll_without_changing_schema() -> void:
	var lib: GSTLibrary = _scanned_library()
	var stack: GSTStack = _build_small_stack(lib)
	for gen: int in [2, 3]:
		stack.layers[0].coord.scroll = Vector2.ZERO if gen == 2 else Vector2.LEFT
		var line: String = GSTHeader.header_line(stack)
		assert_eq(line, GSTHeader.HEADER_PREFIX + GSTHeader.serialize(stack, lib), "direct defaults agree")
		assert_eq(line, GSTOverwriteCheck.find_header_line(GSTCodegen.generate(stack, lib)).line, "generated header agrees")
		assert_eq(GSTHeader.parse(line, lib).gen, gen, "revision follows scroll")
		assert_eq(_schema_of(line), 2, "schema unchanged")
		for explicit: int in [0, 1, 2, 3]:
			assert_eq(GSTHeader.parse(GSTHeader.header_line(stack, lib, explicit), lib).gen, explicit, "explicit revision")
