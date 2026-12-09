extends GSTTestBase

## Field taps phase 1: probe shaders for the two unverified compile paths
## (docs/dev/FIELD_TAPS_reviewed.md sections 1 and 10). Probe A passes a
## uniform sampler2D as a function argument, from fragment() and from inside
## a tap function. Probe B puts a coord transform, a TIME scroll, a float
## uniform read, an image sampler read, a nested filter block, luma and a
## nested tap call inside gst_tap_l<n>, in all three coord spaces. The shader
## builders are static so tests/run_tap_probe_render.gd renders the same text.
## No addon code is exercised: the probes are literal GLSL.

const RAMP_FIXTURE_PATH: String = "res://tests/fixtures/tap_probe_ramp.tres"
const PREVIEW_IMAGE_PATH: String = "res://addons/goshade_turbo/assets/preview_default.png"

const SPACE_UV: String = "uv"
const SPACE_SCREEN_UV: String = "screen_uv"
const SPACE_LOCAL: String = "local"

const RAMP_UNIFORM: String = "uniform sampler2D l1_ramp_texture_ramp : source_color, filter_linear, repeat_enable, hint_default_transparent;"

const RAMP_FUNCTION: String = """vec4 ramp_texture(float t, sampler2D ramp) {
	float h = 0.5 / float(textureSize(ramp, 0).x);
	float u = clamp(t, h, 1.0 - h);
	return texture(ramp, vec2(u, 0.5));
}
"""


static func probe_a1_shader() -> String:
	return "\n".join([
		"shader_type canvas_item;",
		RAMP_UNIFORM,
		RAMP_FUNCTION,
		"void fragment() {",
		"\tvec2 space_coord = UV;",
		"\tCOLOR = ramp_texture(space_coord.x, l1_ramp_texture_ramp);",
		"}",
		"",
	])


static func probe_a2_shader() -> String:
	return "\n".join([
		"shader_type canvas_item;",
		RAMP_UNIFORM,
		RAMP_FUNCTION,
		"vec4 gst_tap_l2(vec2 space_coord) {",
		"\treturn ramp_texture(space_coord.x, l1_ramp_texture_ramp);",
		"}",
		"void fragment() {",
		"\tvec2 space_coord = UV;",
		"\tCOLOR = gst_tap_l2(space_coord);",
		"}",
		"",
	])


## space is SPACE_UV, SPACE_SCREEN_UV or SPACE_LOCAL. nested adds a second tap
## function that calls the first at offset coordinates.
static func probe_b_shader(space: String, nested: bool) -> String:
	var lines: Array[String] = ["shader_type canvas_item;"]
	if space == SPACE_LOCAL:
		lines.append("uniform vec2 gst_rect_size = vec2(1.0);")
		lines.append("varying vec2 local_pos;")
	lines.append_array([
		"uniform vec2 l1_scale = vec2(1.0);",
		"uniform float l1_rotation = 0.0;",
		"uniform vec2 l1_offset = vec2(0.0);",
		"uniform vec2 l1_scroll = vec2(0.1, 0.0);",
		"uniform sampler2D l1_image_image : source_color, filter_linear, repeat_enable, hint_default_transparent;",
		"uniform vec2 l2_scale = vec2(1.0);",
		"uniform float l2_rotation = 0.0;",
		"uniform vec2 l2_offset = vec2(0.0);",
		"uniform float l2_probe_gen_k : hint_range(0.0, 4.0) = 1.0;",
		"vec2 gst_transform(vec2 p, vec2 scale, float rotation, vec2 offset) {",
		"\tvec2 scaled = p * scale;",
		"\tfloat s = sin(rotation);",
		"\tfloat c = cos(rotation);",
		"\tvec2 rotated = vec2(scaled.x * c - scaled.y * s, scaled.x * s + scaled.y * c);",
		"\treturn rotated + offset;",
		"}",
		"float luma(vec4 c) {",
		"\treturn dot(c.rgb, vec3(0.299, 0.587, 0.114));",
		"}",
		"float probe_gen(vec2 p, float k) {",
		"\treturn 0.5 + 0.5 * sin(p.x * 20.0 * k + p.y * 7.0);",
		"}",
	])
	if space == SPACE_LOCAL:
		lines.append_array([
			"void vertex() {",
			"\tlocal_pos = VERTEX / gst_rect_size;",
			"}",
		])
	lines.append_array([
		"vec4 gst_tap_l4(vec2 space_coord) {",
		"\tvec2 coord1 = gst_transform(space_coord, l1_scale, l1_rotation, l1_offset);",
		"\tcoord1 += l1_scroll * TIME;",
		"\tvec4 l1 = texture(l1_image_image, coord1);",
		"\tvec2 coord2 = gst_transform(space_coord, l2_scale, l2_rotation, l2_offset);",
		"\tfloat l2 = probe_gen(coord2, l2_probe_gen_k);",
		"\tvec4 l3;",
		"\t{",
		"\t\tvec4 acc = vec4(0.0);",
		"\t\tacc += texture(l1_image_image, coord1 + vec2(0.01, 0.0));",
		"\t\tacc += texture(l1_image_image, coord1 - vec2(0.01, 0.0));",
		"\t\tacc += texture(l1_image_image, coord1 + vec2(0.0, 0.01));",
		"\t\tacc += texture(l1_image_image, coord1 - vec2(0.0, 0.01));",
		"\t\tl3 = acc * 0.25;",
		"\t}",
		"\tfloat f = clamp(luma(l3) * 0.5 + l2 * 0.5 + luma(l1) * 0.0, 0.0, 1.0);",
		"\treturn vec4(vec3(f), f);",
		"}",
	])
	var call: String = "gst_tap_l4"
	if nested:
		lines.append_array([
			"vec4 gst_tap_l5(vec2 space_coord) {",
			"\tvec4 a = gst_tap_l4(space_coord + vec2(0.02, 0.0));",
			"\tvec4 b = gst_tap_l4(space_coord - vec2(0.02, 0.0));",
			"\tfloat f = (a.a + b.a) * 0.5;",
			"\treturn vec4(vec3(f), f);",
			"}",
		])
		call = "gst_tap_l5"
	lines.append_array([
		"void fragment() {",
		"\tvec2 space_coord = %s;" % _space_source(space),
		"\tvec4 tapped = %s(space_coord);" % call,
		"\tCOLOR = vec4(vec3(tapped.a), 1.0);",
		"}",
		"",
	])
	return "\n".join(lines)


static func _space_source(space: String) -> String:
	match space:
		SPACE_SCREEN_UV:
			return "SCREEN_UV"
		SPACE_LOCAL:
			return "local_pos"
		_:
			return "UV"


func test_probe_inputs_load() -> void:
	var ramp: GradientTexture1D = load(RAMP_FIXTURE_PATH) as GradientTexture1D
	assert_not_null(ramp, "tap_probe_ramp.tres loads as GradientTexture1D")
	if ramp == null:
		return
	assert_eq(ramp.gradient.get_point_count(), 2, "ramp holds 2 stops")
	assert_eq(int(ramp.gradient.interpolation_mode), int(Gradient.GRADIENT_INTERPOLATE_CONSTANT), "ramp uses constant interpolation")
	assert_eq(ramp.gradient.get_color(0), Color(1, 0, 0, 1), "first stop is red")
	assert_eq(ramp.gradient.get_color(1), Color(0, 0, 1, 1), "second stop is blue")
	assert_true(ResourceLoader.exists(PREVIEW_IMAGE_PATH), "preview_default.png exists")
	var preview: Texture2D = load(PREVIEW_IMAGE_PATH) as Texture2D
	assert_not_null(preview, "preview_default.png loads as Texture2D")


func test_probe_a1_uniform_sampler_argument_from_fragment_compiles() -> void:
	assert_true(GSTShaderCompile.compiles(probe_a1_shader()), "probe A1: uniform sampler2D passed as argument from fragment()")


func test_probe_a2_uniform_sampler_argument_inside_tap_function_compiles() -> void:
	assert_true(GSTShaderCompile.compiles(probe_a2_shader()), "probe A2: uniform sampler2D passed as argument inside gst_tap_l2")


func test_probe_b_tap_function_reads_compile_in_every_coord_space() -> void:
	for space: String in [SPACE_UV, SPACE_SCREEN_UV, SPACE_LOCAL]:
		assert_true(GSTShaderCompile.compiles(probe_b_shader(space, false)), "probe B (%s): tap function reads coord transform, TIME, uniform, image sampler, nested block, luma" % space)


func test_probe_b_nested_tap_call_compiles_in_every_coord_space() -> void:
	for space: String in [SPACE_UV, SPACE_SCREEN_UV, SPACE_LOCAL]:
		assert_true(GSTShaderCompile.compiles(probe_b_shader(space, true)), "probe B nested (%s): gst_tap_l5 calls gst_tap_l4 at offsets" % space)
