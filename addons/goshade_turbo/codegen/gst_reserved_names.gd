@tool
class_name GSTReservedNames
extends RefCounted

## Identifiers an exposed uniform name must not take (V0_3 decision 43).
##
## Godot names come from the godot-docs pages
## tutorials/shaders/shader_reference/shading_language.rst (types, keywords,
## hints, global constants), canvas_item_shader.rst (vertex, fragment and
## light built-ins, entry points, SDF functions) and shader_functions.rst
## (every built-in function). Codegen names come from GSTCodegen: `luma`,
## `space_coord`, `local_pos`, plus names derived from the library
## (function names, top-level helper functions, filter template locals).
## tests/run_reserved_name_checks.gd compiles `uniform float <name>;` for each
## Godot name on the running engine.

## Types, keywords, qualifiers and hints. Each one is a parser token, so a
## uniform of that name must fail to compile.
const LANGUAGE_TOKENS: Array[String] = [
	"void", "bool", "bvec2", "bvec3", "bvec4", "int", "ivec2", "ivec3", "ivec4",
	"uint", "uvec2", "uvec3", "uvec4", "float", "vec2", "vec3", "vec4",
	"mat2", "mat3", "mat4",
	"sampler2D", "isampler2D", "usampler2D", "sampler2DArray", "isampler2DArray",
	"usampler2DArray", "sampler3D", "isampler3D", "usampler3D", "samplerCube",
	"samplerCubeArray", "samplerExternalOES",
	"shader_type", "render_mode", "uniform", "varying", "const", "struct",
	"in", "out", "inout", "flat", "smooth", "lowp", "mediump", "highp",
	"if", "else", "for", "while", "do", "switch", "case", "default", "break",
	"continue", "return", "discard", "true", "false",
	"group_uniforms", "global", "instance",
	"source_color", "hint_range", "hint_enum", "hint_normal", "hint_default_white",
	"hint_default_black", "hint_default_transparent", "hint_anisotropy",
	"hint_roughness_r", "hint_roughness_g", "hint_roughness_b", "hint_roughness_a",
	"hint_roughness_normal", "hint_roughness_gray", "hint_screen_texture",
	"hint_depth_texture", "hint_normal_roughness_texture", "instance_index",
	"filter_nearest", "filter_linear", "filter_nearest_mipmap", "filter_linear_mipmap",
	"filter_nearest_mipmap_anisotropic", "filter_linear_mipmap_anisotropic",
	"repeat_enable", "repeat_disable",
]

## The processor functions of a canvas_item shader. A uniform of this name
## compiles until the shader defines that function; codegen always defines
## vertex() and fragment().
const ENTRY_POINTS: Array[String] = ["vertex", "fragment", "light"]

## Built-in variables and constants of the canvas_item vertex(), fragment()
## and light() functions, plus the global constants.
const BUILTIN_VARIABLES: Array[String] = [
	"PI", "TAU", "E", "TIME",
	"VERTEX", "VERTEX_ID", "UV", "COLOR", "POINT_SIZE", "MODEL_MATRIX",
	"CANVAS_MATRIX", "SCREEN_MATRIX", "INSTANCE_ID", "INSTANCE_CUSTOM",
	"AT_LIGHT_PASS", "TEXTURE_PIXEL_SIZE", "CUSTOM0", "CUSTOM1",
	"FRAGCOORD", "SCREEN_PIXEL_SIZE", "REGION_RECT", "POINT_COORD", "TEXTURE",
	"NORMAL_TEXTURE", "SPECULAR_SHININESS_TEXTURE", "SPECULAR_SHININESS",
	"NORMAL", "NORMAL_MAP", "NORMAL_MAP_DEPTH", "SCREEN_UV", "LIGHT_VERTEX",
	"SHADOW_VERTEX", "LIGHT", "LIGHT_COLOR", "LIGHT_POSITION", "LIGHT_DIRECTION",
	"LIGHT_IS_DIRECTIONAL", "LIGHT_ENERGY", "SHADOW_MODULATE",
]

## Built-in functions (shader_functions.rst) and the canvas_item SDF functions.
const BUILTIN_FUNCTIONS: Array[String] = [
	"radians", "degrees", "sin", "cos", "tan", "asin", "acos", "atan", "sinh",
	"cosh", "tanh", "asinh", "acosh", "atanh", "pow", "exp", "exp2", "log",
	"log2", "sqrt", "inversesqrt", "abs", "sign", "floor", "trunc", "round",
	"roundEven", "ceil", "fract", "mod", "modf", "min", "max", "clamp", "mix",
	"fma", "step", "smoothstep", "isnan", "isinf", "floatBitsToInt",
	"floatBitsToUint", "intBitsToFloat", "uintBitsToFloat", "length",
	"distance", "dot", "cross", "normalize", "reflect", "refract",
	"faceforward", "matrixCompMult", "outerProduct", "transpose", "determinant",
	"inverse", "lessThan", "lessThanEqual", "greaterThan", "greaterThanEqual",
	"equal", "notEqual", "any", "all", "not", "textureSize", "texture",
	"textureProj", "textureLod", "textureProjLod", "textureGrad", "texelFetch",
	"textureGather", "textureQueryLod", "textureQueryLevels", "dFdx",
	"dFdxCoarse", "dFdxFine", "dFdy", "dFdyCoarse", "dFdyFine", "fwidth",
	"fwidthCoarse", "fwidthFine", "packHalf2x16", "unpackHalf2x16",
	"packUnorm2x16", "packSnorm2x16", "packUnorm4x8", "packSnorm4x8",
	"unpackUnorm2x16", "unpackSnorm2x16", "unpackUnorm4x8", "unpackSnorm4x8",
	"bitfieldExtract", "bitfieldInsert", "bitfieldReverse", "bitCount",
	"findLSB", "findMSB", "umulExtended", "imulExtended", "uaddCarry",
	"usubBorrow", "ldexp", "frexp", "texture_sdf", "texture_sdf_normal",
	"sdf_to_screen_uv", "screen_uv_to_sdf",
]

## Identifiers codegen declares in every export that the library does not own.
const CODEGEN_IDENTIFIERS: Array[String] = ["space_coord", "local_pos"]
## The color-to-field function codegen emits when a stack needs it.
const LUMA_FUNCTION: String = "luma"

const _FUNCTION_DEFINITION_PATTERN: String = "(?m)^(?:void|bool|int|uint|float|vec[234]|ivec[234]|mat[234])\\s+(\\w+)\\s*\\("
const _FUNCTION_SIGNATURE_PATTERN: String = "(?m)^(?:void|bool|int|uint|float|vec[234]|ivec[234]|mat[234])\\s+\\w+\\s*\\(([^)]*)\\)"
const _PARAMETER_QUALIFIERS: Array[String] = ["in", "out", "inout", "const", "highp", "mediump", "lowp"]
const _LOCAL_DECLARATION_PATTERN: String = "\\b(?:bool|int|uint|float|vec[234]|ivec[234]|mat[234])\\s+(\\w+)\\s*[=;]"


## Every Godot name above, in declaration order.
##
## Wired-by: none (reserved-name probe seam)
static func godot_names() -> Array[String]:
	var names: Array[String] = []
	names.append_array(LANGUAGE_TOKENS)
	names.append_array(ENTRY_POINTS)
	names.append_array(BUILTIN_VARIABLES)
	names.append_array(BUILTIN_FUNCTIONS)
	return names


static func is_godot_name(name: String) -> bool:
	return LANGUAGE_TOKENS.has(name) or ENTRY_POINTS.has(name) or BUILTIN_VARIABLES.has(name) or BUILTIN_FUNCTIONS.has(name)


## True for `l<digits>` followed by anything: the layer local and every
## `l<id>_...` uniform.
static func is_layer_uniform_name(name: String) -> bool:
	return _starts_with_letters_then_digits(name, "l")


## True for `coord<digits>` followed by anything: a layer's coord local.
static func is_coord_block_name(name: String) -> bool:
	return _starts_with_letters_then_digits(name, "coord")


static func is_codegen_identifier(name: String) -> bool:
	return CODEGEN_IDENTIFIERS.has(name)


## `luma` itself and any `luma_` prefixed name.
static func is_luma_name(name: String) -> bool:
	return name == LUMA_FUNCTION or name.begins_with("%s_" % LUMA_FUNCTION)


## GLSL function name -> manifest id, for every function a library entry
## defines: the entry's `function` and each top-level function in its `code`.
static func library_function_names(library: GSTLibrary) -> Dictionary:
	var out: Dictionary = {}
	if library == null:
		return out
	var regex: RegEx = RegEx.create_from_string(_FUNCTION_DEFINITION_PATTERN)
	for entry_id: Variant in library.entries.keys():
		var entry: GSTManifestEntry = library.entries[entry_id]
		out[entry.function] = entry.id
		for found: RegExMatch in regex.search_all(entry.code):
			out[found.get_string(1)] = entry.id
	return out


## Local name -> entry `function` for every variable a filter template
## declares (`samples_source` entries): the template expands inline into
## fragment(), so an exposed uniform of that name is shadowed there.
static func filter_template_locals(library: GSTLibrary) -> Dictionary:
	var out: Dictionary = {}
	if library == null:
		return out
	var regex: RegEx = RegEx.create_from_string(_LOCAL_DECLARATION_PATTERN)
	for entry_id: Variant in library.entries.keys():
		var entry: GSTManifestEntry = library.entries[entry_id]
		if not entry.samples_source:
			continue
		for found: RegExMatch in regex.search_all(entry.code):
			var local_name: String = found.get_string(1)
			if not out.has(local_name):
				out[local_name] = entry.function
	return out


## Name -> `{"kind": "parameter" | "local", "function": entry function}` for
## every parameter and local declared inside a function body of a library entry
## that is not a filter template (those are filter_template_locals). A generated
## global uniform of the same name redefines the parameter or is shadowed by the
## local inside that function. Entries are scanned in function-name order; the first
## declaration of a name wins, parameters before locals within an entry.
static func library_function_scope_names(library: GSTLibrary) -> Dictionary:
	var out: Dictionary = {}
	if library == null:
		return out
	var signature_regex: RegEx = RegEx.create_from_string(_FUNCTION_SIGNATURE_PATTERN)
	var local_regex: RegEx = RegEx.create_from_string(_LOCAL_DECLARATION_PATTERN)
	var scanned: Array[GSTManifestEntry] = []
	for entry_id: Variant in library.entries.keys():
		scanned.append(library.entries[entry_id])
	scanned.sort_custom(func(left: GSTManifestEntry, right: GSTManifestEntry) -> bool:
		if left.function != right.function:
			return left.function < right.function
		return left.id < right.id)
	for entry: GSTManifestEntry in scanned:
		if entry.samples_source:
			continue
		for found: RegExMatch in signature_regex.search_all(entry.code):
			for declaration: String in found.get_string(1).split(","):
				var tokens: PackedStringArray = declaration.strip_edges().split(" ", false)
				if tokens.is_empty():
					continue
				var parameter_name: String = tokens[tokens.size() - 1]
				if not _PARAMETER_QUALIFIERS.has(parameter_name) and not out.has(parameter_name):
					out[parameter_name] = {"kind": "parameter", "function": entry.function}
		for found: RegExMatch in local_regex.search_all(entry.code):
			var local_name: String = found.get_string(1)
			if not out.has(local_name):
				out[local_name] = {"kind": "local", "function": entry.function}
	return out


static func _starts_with_letters_then_digits(name: String, letters: String) -> bool:
	if not name.begins_with(letters) or name.length() <= letters.length():
		return false
	var next_char: String = name[letters.length()]
	return next_char >= "0" and next_char <= "9"
