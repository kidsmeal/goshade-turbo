@tool
class_name GSTManifestEntry
extends Resource

## One hand-written library function. Load-only: no code path in this addon
## calls ResourceSaver.save on a file under addons/goshade_turbo/library/.

## Manifest id, e.g. "generative/fbm". Matches the .tres path under library/.
@export var id: String = ""
## GLSL function name. Must be unique across the whole roster.
@export var function: String = ""
@export var description: String = ""
## Citation for the underlying math (url or text reference).
@export var source_math: String = ""
## Set only when code was copied from a permissive source. Empty otherwise.
@export var source_code_url: String = ""
@export var source_code_license: String = ""
@export var kind_out: GSTLayer.Kind = GSTLayer.Kind.FIELD
## Operator slots: [{name: String, kind: GSTLayer.Kind, label: String,
## description: String}]. label and description are required editor
## metadata; assignment and codegen use name and kind.
@export var inputs: Array[Dictionary] = []
## Slider schema: [{name, type, min, max, default, label, description}].
## label and description are required editor metadata; serialization and
## uniform names use name. An offset param of a `GST_TEXEL` filter also carries
## `texel_min`, `texel_max` and `texel_default`, its range for a `texel` layer.
## Optional editor: "color_rgb" presents a vec3 as a
## native RGB color picker. A `type: "texture"` param (decision 27) carries
## no min or max: its value is a Texture2D or null. It may carry a `default`
## `res://` path string that param_default() loads; with no `default` key an
## absent value reads as null.
@export var params: Array[Dictionary] = []
## True for generators: the layer carries a coord block.
@export var coord: bool = false
## True for filters. The input slot accepts a source layer or any generated
## layer that passes GSTStackOps.tap_violation (FIELD_TAPS sections 1, 2). A
## filter whose input is a generated layer is a tapping filter: GSTCodegen
## compiles that layer's closure into a `vec4 gst_tap_l<id>(vec2 space_coord)`
## function, and the template samples through it.
##
## Filter calling convention: filters cannot be GLSL functions. `TEXTURE`
## inside a user function fails with `Unknown identifier`, and `TEXTURE`
## passed as a `sampler2D` argument prints
## `ERROR: Condition "!actions.custom_samplers.has(...)"` on every compile
## (Godot 4.6.2). A plain `uniform sampler2D` would require the user to bind
## the node texture by hand on every exported shader.
##
## So a filter's `code` is an inline body template, expanded by GSTCodegen
## into a `{ }` block per filter layer, inside `fragment()` or inside the
## enclosing `gst_tap_l<id>` function when the filter sits in a tap
## closure, so two filter layers never collide on the template's locals. The template is plain
## statements (no function signature or braces) using four tokens:
## - `GST_SAMPLE(p)` -> `texture(TEXTURE, p)` for a "source/texture" source,
##   `texture(gst_screen_texture, p)` for a "source/screen" source,
##   `texture(<image uniform>, p)` for a "source/image" source, and
##   `gst_tap_l<id>(p)` for a generated-layer input. A field input reads as
##   `vec4(vec3(f), f)`; a color input reads as its vec4.
## - `GST_UV` -> `UV`, `SCREEN_UV` or `coord<src>` for a source input,
##   matching the wired source, not the stack's coord space: neighbor-offset
##   math is defined in raw UV space. For a generated-layer input it is
##   `space_coord`, the stack's coordinate space (UV, SCREEN_UV or the local
##   varying).
## - `GST_OUT` -> the layer's own local (`l<id>`); the template assigns to it
##   instead of returning. The local is `float` for `kind_out: 0` and `vec4`
##   for `kind_out: 1`.
## - `GST_PARAM(name)` -> the param's uniform name.
## - `GST_TEXEL` -> a `vec2`, the size of one texel. `vec2(1.0)` for a layer
##   whose `unit` is `uv`; for `texel` it follows what the filter reads:
##   `TEXTURE_PIXEL_SIZE` (source/texture, a tap in uv space),
##   `SCREEN_PIXEL_SIZE` (source/screen, a tap in screen_uv space),
##   `1.0 / vec2(textureSize(<image uniform>, 0))` (source/image) or
##   `1.0 / gst_rect_size` (a tap in local space). A template multiplies every
##   use of an offset param as `GST_PARAM(<param>) * GST_TEXEL` in a `vec2`
##   position, and that param carries `texel_min`, `texel_max` and
##   `texel_default` (param_range()).
## No `gst_self_texture` uniform exists; `source/texture` reads TEXTURE
## directly.
@export var samples_source: bool = false
## Samples one tapping filter reads per fragment, used for the product cap on
## nested taps. Read only for filters (samples_source == true).
@export var taps: int = 1
## True when the filter reads FRAGCOORD and so cannot run inside a tap
## function. Read only for filters (samples_source == true).
@export var fragment_only: bool = false
## Other manifest ids this function's body calls. Depth-first, deduped by id.
@export var depends: Array[String] = []
## Raw GLSL. Three contracts, keyed by is_source() and `samples_source`:
## - Normal entry (both false): one top-level function declaration, name
##   matches `function`, emitted once at file scope by the include walk.
## - Source entry (is_source() == true): empty. GSTCodegen._source_body_lines
##   reads the built-in directly and never emits it at file scope.
## - Filter entry (samples_source == true): an inline body template, never
##   emitted at file scope, expanded per layer into a `{ }` block inside
##   `fragment()` or the enclosing `gst_tap_l<id>` function, using the four
##   GST_ tokens above.
@export var code: String = ""


## True for a source entry ("source/texture", "source/screen",
## "source/image"), identified by the "source/" id prefix. Source entries
## carry no function body.
func is_source() -> bool:
	return id.begins_with("source/")


## True for a `type: "texture"` param schema (decision 27).
static func is_texture_param(param: Dictionary) -> bool:
	return String(param.get("type", "")) == "texture"


## The value an absent param reads as: the manifest `default`. A texture param
## loads its optional `res://` `default` path as a Texture2D; no key, or a path
## that loads nothing, reads as null (decision 27). ResourceLoader.exists
## first: load() on a missing path prints an `ERROR:` line.
static func param_default(param: Dictionary) -> Variant:
	if is_texture_param(param):
		var path: String = String(param.get("default", ""))
		if path.is_empty() or not ResourceLoader.exists(path, "Texture2D"):
			return null
		return ResourceLoader.load(path, "Texture2D") as Texture2D
	return param["default"]


## True when `param` carries all three of `texel_min`, `texel_max` and
## `texel_default`.
static func has_texel_range(param: Dictionary) -> bool:
	return param.has("texel_min") and param.has("texel_max") and param.has("texel_default")


static func is_cyclic(param: Dictionary) -> bool:
	return param.get("cyclic", false) == true


## `{min, max, default}` of a float or int `param` for a layer of `unit`: the
## `texel_*` keys for `&"texel"` when the param has a full texel range, else
## `min`, `max` and `default`. Every reader of a param range goes through this.
static func param_range(param: Dictionary, unit: StringName) -> Dictionary:
	if unit == &"texel" and has_texel_range(param):
		return {"min": param["texel_min"], "max": param["texel_max"], "default": param["texel_default"]}
	return {"min": param["min"], "max": param["max"], "default": param["default"]}
