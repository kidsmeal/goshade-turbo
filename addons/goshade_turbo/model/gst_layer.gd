@tool
class_name GSTLayer
extends Resource

## One stack entry: a manifest function instance with its own slots and params.

enum Kind {
	FIELD,
	COLOR,
}

## Stable id, assigned once at creation. Never reused.
@export var id: StringName = &""
## Manifest id, e.g. "generative/fbm".
@export var entry: String = ""
## Copied from the manifest at creation. Fixed for the life of the layer.
@export var kind_out: Kind = Kind.FIELD
## slot_name (String) -> referenced layer id (StringName).
@export var slots: Dictionary = {}
## param_name (String) -> tuned value (Variant, type per manifest param schema).
@export var params: Dictionary = {}
## Generators only. Null for operators.
@export var coord: GSTCoordBlock = null
## User name for the row; empty shows the function name only (decision 25).
## The default is never written to the stack .tres, so a v0.1 file loads it
## unchanged and the file stays schema-free (decision 23).
@export var label: String = ""
## False bypasses the layer (decision 26). Default true, same .tres rule as
## `label`.
@export var enabled: bool = true
## param_name (String) -> {"target": layer id (StringName), "amount": float}
## (decision 29). Empty means no param is linked; same .tres rule as `label`.
@export var param_links: Dictionary = {}
## Unit of the filter offset params: `&"uv"` or `&"texel"` (V0_3 decision 38).
## Read by the five filters whose template uses `GST_TEXEL`; other layers carry
## the default. The header omits the default. The stack .tres omission depends
## on the engine (4.4 writes it, 4.6.2 omits it), so a v0.2 file loads it
## unchanged either way.
@export var unit: StringName = &"uv"
## param_name (String) -> exposed uniform name (String) (V0_3 decision 43).
## Empty means every param keeps its id-based uniform name; same omit-at-default
## rule as `unit`.
@export var exposed: Dictionary = {}
## Param name to source settings. Live samples belong to the material.
@export var animation: Dictionary = {}

## The manifest `entry` resolves to, set by the panel on add and on load.
## Backs the dynamic inspector properties below. Never serialized: `entry` is
## the saved reference; the panel re-resolves this through GSTLibrary.
var manifest: GSTManifestEntry = null
## param_name (String) -> path (String) of a texture file that was missing when
## the stack loaded (V0_3_1 decision 49, amends V0_2 decision 27). The param
## itself stays unset; the path is written back by save, export and recovery.
## Setting the texture param erases its entry. Not an `@export`: ResourceSaver
## never writes it directly.
var missing_params: Dictionary = {}

const EDITOR_HIDDEN_PROPERTIES: Array[StringName] = [
	&"id",
	&"entry",
	&"kind_out",
	&"slots",
	&"params",
	&"coord",
	&"label",
	&"enabled",
	&"param_links",
	&"unit",
	&"exposed",
	&"animation",
	&"resource_local_to_scene",
	&"resource_name",
	&"resource_path",
	&"script",
]


## Hides the serialized model fields and inherited categories from the
## inspector while keeping their storage usage. Dynamic manifest params stay
## editor-visible.
func _validate_property(property: Dictionary) -> void:
	var usage: int = int(property.get("usage", 0))
	var property_name: StringName = StringName(property.get("name", &""))
	if property_name in EDITOR_HIDDEN_PROPERTIES or usage & PROPERTY_USAGE_CATEGORY != 0:
		property["usage"] = usage & ~PROPERTY_USAGE_EDITOR


## One dynamic property per manifest param. float and int params get
## PROPERTY_HINT_RANGE from the manifest's min/max. A vec3 with
## editor = color_rgb uses a native RGB picker with Vector3 storage. A
## texture param is a TYPE_OBJECT with PROPERTY_HINT_RESOURCE_TYPE
## "Texture2D", so the inspector builds the native Texture2D editor
## (decision 27).
## PROPERTY_USAGE_EDITOR only: `params` is the stored source of truth, so
## ResourceSaver never writes these to the .tres.
func _get_property_list() -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	if manifest == null:
		return list
	for param: Dictionary in manifest.params:
		var param_type: String = String(param.get("type", ""))
		var prop: Dictionary = {
			"name": String(param["name"]),
			"type": _property_type_for(param_type, String(param["name"])),
			"usage": PROPERTY_USAGE_EDITOR,
		}
		if _uses_rgb_editor(param):
			prop["type"] = TYPE_COLOR
			prop["hint"] = PROPERTY_HINT_COLOR_NO_ALPHA
		elif GSTManifestEntry.is_texture_param(param):
			prop["hint"] = PROPERTY_HINT_RESOURCE_TYPE
			prop["hint_string"] = "Texture2D"
		elif param_type == "float" or param_type == "int":
			prop["hint"] = PROPERTY_HINT_RANGE
			var bounds: Dictionary = GSTManifestEntry.param_range(param, unit)
			prop["hint_string"] = range_hint_string(param_type, float(bounds["min"]), float(bounds["max"]))
		list.append(prop)
	return list


## PROPERTY_HINT_RANGE text: "min,max,step,or_greater". Godot reads the
## third slice as the step, so it is always present; a missing step would
## read the flag as step 0 and the field would show unstepped floats.
## or_greater keeps typed values above max; min stays a hard floor.
static func range_hint_string(param_type: String, minimum: float, maximum: float) -> String:
	var step: float = 1.0 if param_type == "int" else float_step(minimum, maximum)
	var min_text: String = str(int(minimum)) if param_type == "int" else String.num(minimum, 6)
	var max_text: String = str(int(maximum)) if param_type == "int" else String.num(maximum, 6)
	return "%s,%s,%s,or_greater" % [min_text, max_text, String.num(step, 6)]


## Slider step for a float range: the power of ten at or below one
## hundredth of the span, so every slider has at least 100 positions.
## 0..1 -> 0.01; 0.2..0.8 -> 0.001; 0.0005..0.02 -> 0.0001.
static func float_step(minimum: float, maximum: float) -> float:
	var span: float = maxf(maximum - minimum, 0.000001)
	return pow(10.0, floor(log(span / 100.0) / log(10.0) + 0.000000001))


## An absent texture param reads as null, matching the preview and the header.
## A texture `default` is written into `params` when the layer is added
## (`GSTUndo._write_texture_defaults`); an absent key means unset.
func _get(property: StringName) -> Variant:
	var param: Variant = _find_param(property)
	if param == null:
		return null
	if GSTManifestEntry.is_texture_param(param):
		return params.get(String(property))
	var param_type: String = String(param.get("type", ""))
	var default_value: Variant = GSTManifestEntry.param_range(param, unit)["default"] if param_type == "int" or param_type == "float" else GSTManifestEntry.param_default(param)
	var value: Variant = params.get(String(property), default_value)
	if _uses_rgb_editor(param):
		var rgb: Vector3 = value
		return Color(rgb.x, rgb.y, rgb.z, 1.0)
	return value


func _set(property: StringName, value: Variant) -> bool:
	var param: Variant = _find_param(property)
	if param == null:
		return false
	if _uses_rgb_editor(param) and value is Color:
		value = Vector3(value.r, value.g, value.b)
	params[String(property)] = value
	if GSTManifestEntry.is_texture_param(param):
		missing_params.erase(String(property))
	return true


func _uses_rgb_editor(param: Dictionary) -> bool:
	return param.get("type", "") == "vec3" and param.get("editor", "") == "color_rgb"


func _find_param(property: StringName) -> Variant:
	if manifest == null:
		return null
	for param: Dictionary in manifest.params:
		if String(param["name"]) == String(property):
			return param
	return null


## The manifest param dict for `property`, or {}. gst_inspector_column.gd
## reads label and description from it.
func get_param_schema(property: StringName) -> Dictionary:
	var param: Variant = _find_param(property)
	return param as Dictionary if param is Dictionary else {}


## True when `params` holds an explicit entry for property_name, as opposed
## to _get falling back to the manifest default. Undo must restore this exact
## absence: the dirty fingerprint includes serialized params keys.
func has_param_value(property_name: StringName) -> bool:
	return params.has(String(property_name))


## Erases the explicit params entry so _get falls back to the manifest default.
func erase_param_value(property_name: StringName) -> void:
	params.erase(String(property_name))


## An unknown param type is a manifest data bug: falls back to TYPE_FLOAT
## with a push_warning rather than failing the inspector build.
func _property_type_for(param_type: String, param_name: String) -> int:
	match param_type:
		"int":
			return TYPE_INT
		"float":
			return TYPE_FLOAT
		"color":
			return TYPE_COLOR
		"vec2":
			return TYPE_VECTOR2
		"vec3":
			return TYPE_VECTOR3
		"texture":
			return TYPE_OBJECT
		_:
			push_warning("GSTLayer entry %s param %s has unknown type '%s'; falling back to TYPE_FLOAT" % [entry, param_name, param_type])
			return TYPE_FLOAT
