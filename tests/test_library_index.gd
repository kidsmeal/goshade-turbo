extends GSTTestBase

## GSTLibrary indexing over the shipped seed manifests under
## addons/goshade_turbo/library/.


## Every manifest id the library indexes, compared as a sorted array against
## GSTLibrary.scan()'s result; missing/extra ids are reported by name. New
## entries must be added here on purpose.
const EXPECTED_LIBRARY_IDS: Array[String] = [
	"color/add", "color/brightness_contrast", "color/fill", "color/foil", "color/gradient_map",
	"color/hue_shift", "color/mix", "color/multiply", "color/overlay", "color/palette",
	"color/posterize", "color/ramp_texture", "color/saturation", "color/screen", "color/soft_light",
	"fieldops/abs", "fieldops/add", "fieldops/alpha", "fieldops/ease", "fieldops/fract",
	"fieldops/invert", "fieldops/max", "fieldops/min", "fieldops/mix", "fieldops/multiply",
	"fieldops/pow", "fieldops/ratchet", "fieldops/remap", "fieldops/smoothstep",
	"fieldops/step", "filter/box_blur", "filter/chromatic_split", "filter/disintegrate", "filter/dither", "filter/outline", "filter/pixelate", "filter/slope_light", "filter/sprite_glow",
	"generative/cell_borders", "generative/cell_borders_edge_warp", "generative/cell_borders_round",
	"generative/cell_borders_round_varied", "generative/cellular_edges", "generative/checker", "generative/clock",
	"generative/diagonal_phase", "generative/fbm", "generative/hash", "generative/linear_gradient", "generative/perlin",
	"generative/radial_gradient", "generative/snoise", "generative/stripes", "generative/value_noise",
	"generative/voronoi",
	"sdf/box", "sdf/circle", "sdf/intersect", "sdf/line", "sdf/polygon", "sdf/ring",
	"sdf/rounded_box", "sdf/smooth_union", "sdf/star", "sdf/subtract", "sdf/union",
	"source/image", "source/screen", "source/texture",
]


func test_scan_indexes_the_full_library_roster() -> void:
	var lib: GSTLibrary = GSTLibrary.new()
	lib.scan()
	var actual_ids: Array[String] = []
	for id: String in lib.entries.keys():
		actual_ids.append(id)
	var actual_sorted: Array[String] = actual_ids.duplicate()
	actual_sorted.sort()
	var expected_sorted: Array[String] = EXPECTED_LIBRARY_IDS.duplicate()
	expected_sorted.sort()
	assert_eq(actual_sorted, expected_sorted, "library roster matches the expected 69-entry id set (%s)" % _roster_diff_message(actual_ids, EXPECTED_LIBRARY_IDS))
	assert_not_null(lib.get_entry("generative/hash"), "hash manifest is indexed")
	assert_not_null(lib.get_entry("generative/snoise"), "snoise manifest is indexed")
	assert_not_null(lib.get_entry("generative/fbm"), "fbm manifest is indexed")
	assert_not_null(lib.get_entry("source/texture"), "source/texture manifest is indexed")
	assert_not_null(lib.get_entry("source/screen"), "source/screen manifest is indexed")
	assert_not_null(lib.get_entry("filter/pixelate"), "filter/pixelate manifest is indexed")
	assert_not_null(lib.get_entry("color/fill"), "color/fill manifest is indexed")
	assert_not_null(lib.get_entry("fieldops/alpha"), "fieldops/alpha manifest is indexed")
	assert_true(lib.duplicate_functions.is_empty(), "no duplicate functions in the seed library")


func test_scan_loaded_entries_carry_real_shader_code_and_citations() -> void:
	var lib: GSTLibrary = GSTLibrary.new()
	lib.scan()

	var hash_entry: GSTManifestEntry = lib.get_entry("generative/hash")
	assert_eq(hash_entry.function, "hash", "hash manifest declares function hash")
	assert_true(hash_entry.coord, "hash is a generator")
	assert_false(hash_entry.source_math.is_empty(), "hash cites its math source")
	assert_false(hash_entry.code.is_empty(), "hash carries real GLSL code")

	var snoise_entry: GSTManifestEntry = lib.get_entry("generative/snoise")
	assert_eq(snoise_entry.function, "snoise", "snoise manifest declares function snoise")
	var expected_snoise_depends: Array[String] = ["generative/hash"]
	assert_eq(snoise_entry.depends, expected_snoise_depends, "snoise depends on hash")
	assert_false(snoise_entry.source_math.is_empty(), "snoise cites its math source")

	var fbm_entry: GSTManifestEntry = lib.get_entry("generative/fbm")
	assert_eq(fbm_entry.function, "fbm", "fbm manifest declares function fbm")
	assert_eq(fbm_entry.kind_out, GSTLayer.Kind.FIELD, "fbm outputs a field")
	var expected_fbm_depends: Array[String] = ["generative/snoise"]
	assert_eq(fbm_entry.depends, expected_fbm_depends, "fbm depends on snoise")
	assert_eq(fbm_entry.params.size(), 2, "fbm declares octaves and gain params")
	assert_false(fbm_entry.source_math.is_empty(), "fbm cites its math source")


func test_every_manifest_kind_field_is_a_valid_gst_layer_kind() -> void:
	var lib: GSTLibrary = GSTLibrary.new()
	lib.scan()
	var valid_kinds: Array[int] = [GSTLayer.Kind.FIELD, GSTLayer.Kind.COLOR]
	for id: String in lib.entries.keys():
		var manifest_entry: GSTManifestEntry = lib.get_entry(id)
		assert_true(valid_kinds.has(manifest_entry.kind_out), "%s kind_out is a valid GSTLayer.Kind value" % id)
		for input: Dictionary in manifest_entry.inputs:
			assert_true(valid_kinds.has(input["kind"]), "%s input %s kind is a valid GSTLayer.Kind value" % [id, input["name"]])


## GSTLayer._property_type_for maps exactly these six type strings; any
## other value falls back to TYPE_FLOAT with a push_warning. Every shipped
## manifest param type must be in the known set.
func test_every_manifest_param_type_is_known() -> void:
	var lib: GSTLibrary = GSTLibrary.new()
	lib.scan()
	var known_types: Array[String] = ["int", "float", "color", "vec2", "vec3", "texture"]
	for id: String in lib.entries.keys():
		var manifest_entry: GSTManifestEntry = lib.get_entry(id)
		for param: Dictionary in manifest_entry.params:
			var param_type: String = String(param.get("type", ""))
			assert_true(known_types.has(param_type), "%s param %s has known type '%s'" % [id, param["name"], param_type])


## Decision 28: source/image is a color source with a coord block and one
## texture param `image`, function name `image`.
func test_source_image_is_indexed_with_one_texture_param() -> void:
	var lib: GSTLibrary = GSTLibrary.new()
	lib.scan()
	var entry: GSTManifestEntry = lib.get_entry("source/image")
	assert_not_null(entry, "source/image manifest is indexed")
	if entry == null:
		return
	assert_eq(entry.function, "image", "source/image declares function image")
	assert_eq(entry.kind_out, GSTLayer.Kind.COLOR, "source/image outputs a color")
	assert_true(entry.coord, "source/image carries a coord block")
	assert_true(entry.is_source(), "source/image is a source entry")
	assert_true(entry.inputs.is_empty(), "source/image has no inputs")
	assert_eq(entry.code, "", "source/image carries no template")
	assert_eq(entry.params.size(), 1, "source/image declares one param")
	if entry.params.size() == 1:
		var param: Dictionary = entry.params[0]
		assert_eq(String(param.get("name", "")), "image", "the param is named image")
		assert_eq(String(param.get("type", "")), "texture", "the param is a texture")
		for key: String in ["min", "max", "default"]:
			assert_false(param.has(key), "the texture param carries no %s" % key)


func test_every_manifest_input_and_param_has_editor_metadata() -> void:
	var lib: GSTLibrary = GSTLibrary.new()
	lib.scan()
	for id: String in lib.entries.keys():
		var manifest_entry: GSTManifestEntry = lib.get_entry(id)
		for input: Dictionary in manifest_entry.inputs:
			var input_name: String = String(input.get("name", ""))
			assert_false(String(input.get("label", "")).strip_edges().is_empty(), "%s input %s has a nonempty editor label" % [id, input_name])
			assert_false(String(input.get("description", "")).strip_edges().is_empty(), "%s input %s has a nonempty editor description" % [id, input_name])
		for param: Dictionary in manifest_entry.params:
			var param_name: String = String(param.get("name", ""))
			assert_false(String(param.get("label", "")).strip_edges().is_empty(), "%s param %s has a nonempty editor label" % [id, param_name])
			assert_false(String(param.get("description", "")).strip_edges().is_empty(), "%s param %s has a nonempty editor description" % [id, param_name])


const EXPECTED_FILTER_TAPS: Dictionary = {
	"filter/box_blur": 9,
	"filter/outline": 5,
	"filter/chromatic_split": 4,
	"filter/pixelate": 1,
	"filter/disintegrate": 24,
	"filter/dither": 1,
	"filter/slope_light": 4,
	"filter/sprite_glow": 122,
}


## FIELD_TAPS phase 3: `taps` on the shipped filters, `fragment_only` only
## on dither, defaults (1, false) on every other entry.
func test_shipped_filters_carry_tap_counts_and_fragment_only() -> void:
	var lib: GSTLibrary = GSTLibrary.new()
	lib.scan()
	for id: String in lib.entries.keys():
		var manifest_entry: GSTManifestEntry = lib.get_entry(id)
		var expected_taps: int = int(EXPECTED_FILTER_TAPS.get(id, 1))
		assert_eq(manifest_entry.taps, expected_taps, "%s taps is %d" % [id, expected_taps])
		assert_eq(manifest_entry.fragment_only, id == "filter/dither", "%s fragment_only matches the shipped data" % id)


## The picker shows filter text; no shipped filter may call its input a
## texture or screen source now that a filter can read any layer.
func test_shipped_filter_text_does_not_claim_a_texture_or_screen_source() -> void:
	var lib: GSTLibrary = GSTLibrary.new()
	lib.scan()
	var checked: int = 0
	for id: String in lib.entries.keys():
		var manifest_entry: GSTManifestEntry = lib.get_entry(id)
		if not manifest_entry.samples_source:
			continue
		checked += 1
		var texts: Array[String] = [manifest_entry.description]
		for input: Dictionary in manifest_entry.inputs:
			texts.append(String(input.get("label", "")))
			texts.append(String(input.get("description", "")))
		for param: Dictionary in manifest_entry.params:
			texts.append(String(param.get("label", "")))
			texts.append(String(param.get("description", "")))
		for text: String in texts:
			assert_false(text.contains("texture or screen"), "%s text has no 'texture or screen': %s" % [id, text])
			assert_false(text.contains("texture space"), "%s text has no 'texture space': %s" % [id, text])
			assert_false(text.begins_with("Image"), "%s text does not start with 'Image': %s" % [id, text])
	assert_eq(checked, 8, "all 8 shipped filters were checked")


## FIELD_TAPS phase 8: fieldops/step at softness 0 compiles.
func test_step_at_zero_softness_compiles() -> void:
	var lib: GSTLibrary = GSTLibrary.new()
	lib.scan()
	var entry: GSTManifestEntry = lib.get_entry("fieldops/step")
	assert_not_null(entry, "fieldops/step manifest is indexed")
	if entry == null:
		return
	assert_eq(entry.function, "gst_step", "fieldops/step declares function gst_step")
	var stack: GSTStack = GSTStack.new()
	var value: GSTLayer = GSTStackOps.add_layer(stack, "generative/fbm", GSTLayer.Kind.FIELD, true)
	var edge: GSTLayer = GSTStackOps.add_layer(stack, "generative/linear_gradient", GSTLayer.Kind.FIELD, true)
	var op: GSTLayer = GSTStackOps.add_layer(stack, "fieldops/step", GSTLayer.Kind.FIELD, false)
	assert_true(GSTStackOps.assign_slot(stack, op.id, "x", value.id, lib)["ok"], "x accepts a field generator")
	assert_true(GSTStackOps.assign_slot(stack, op.id, "edge", edge.id, lib)["ok"], "edge accepts a field generator")
	op.params["softness"] = 0.0
	stack.output_color = op.id
	assert_true(GSTShaderCompile.compiles(GSTCodegen.generate(stack, lib)), "step at softness 0 compiles")


func test_add_entry_flags_a_duplicate_function_name() -> void:
	var lib: GSTLibrary = GSTLibrary.new()
	var first: GSTManifestEntry = GSTManifestEntry.new()
	first.id = "generative/foo"
	first.function = "foo"
	var second: GSTManifestEntry = GSTManifestEntry.new()
	second.id = "generative/foo_alt"
	second.function = "foo"

	assert_true(lib.add_entry(first), "the first claim of a function name succeeds")
	assert_false(lib.add_entry(second), "a second claim of the same function name is refused")
	assert_true(lib.has_duplicate_function("foo"), "the collision is recorded")
	assert_eq(lib.size(), 1, "the duplicate entry is not indexed")
