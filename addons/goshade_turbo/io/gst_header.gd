@tool
class_name GSTHeader
extends RefCounted

## Serializes and parses the one-line JSON stack header embedded in every
## exported .gdshader. GSTCodegen._header_lines calls header_line().
##
## Schema: {schema: int, coord_space: String, output_color: String,
## output_alpha: String, next_id: int, fit?: {mode: "off"|"auto"|"manual",
## rect: [x, y, w, h]}, layers: [{id, entry, kind_out, slots, params, coord,
## label?, enabled?, param_links?, unit?, exposed?, animation?}]}. coord_space
## is "uv" | "screen_uv" | "local". Vectors serialize as [x, y] / [x, y, z]; colors as
## [r, g, b, a]. A texture param serializes as its resource_path string, an
## unset one as null (decision 27). coord is null for an operator layer.
## label, enabled and param_links are written only when non-default, so a
## stack using none of them differs from its v0.1 header only in `schema`
## (decision 23). Nondefault fit requires schema 6; animation requires schema 5.
## Otherwise the schema is 4 when any layer uses a v0.3 model field (V0_3
## decision 36): `unit == "texel"`, a non-empty `exposed`, or a non-null coord
## block on `source/texture` or `source/screen`. Otherwise it is 3 when any
## filter's input slot targets a non-source layer (a tap, field taps design
## section 7), else 2.
## unit is "uv" | "texel", written only when "texel". exposed serializes as
## {"<param>": "<uniform name>"}, written only when non-empty. Both are read
## only for `schema >= 4`; an unknown unit value refuses the header.
## param_links serializes as {"<param>": {"target": "<layer id>", "amount":
## <float>}}. `gen` is the codegen body revision (GSTCodegen.body_revision),
## written only when it is not 1; absent reads 1. It never raises `schema`
## (V0_3 decisions 36 and 39). JSON.stringify with an empty indent never inserts a newline, so
## the header is always exactly one line.
##
## parse() refuses a missing "// stack: " prefix, unparsable JSON, or a schema
## outside ACCEPTED_SCHEMAS with a reason; no empty stack is offered. It also
## refuses a layer whose entry resolves but whose `exposed` name fails
## GSTStackOps.validate_exposed_stack, naming the layer, the param and the rule
## (V0_3 decision 43, plan B7); no partial stack is offered.

const HEADER_PREFIX: String = "// stack: "
## The highest schema serialize() writes. 2 added label, enabled and
## param_links (decision 23); 3 marks a stack with a tapping filter; 4 marks a
## stack using a v0.3 model field (`unit`, `exposed`, a source coord block).
## Schema 5 adds animation bindings; schema 6 adds authored fit.
const SCHEMA_VERSION: int = 6
const ANIMATION_SCHEMA_VERSION: int = 5
const FIT_SCHEMA_VERSION: int = 6
## Written for v0.3 model fields when no layer has animation bindings.
const V0_3_SCHEMA_VERSION: int = 4
## Written when a filter taps a non-source layer and no v0.3 field is used.
const TAPPED_SCHEMA_VERSION: int = 3
## Written when no filter taps a non-source layer and no v0.3 field is used.
const UNTAPPED_SCHEMA_VERSION: int = 2
## Every schema parse() opens. Schema 1 opens with label, enabled and
## param_links at their defaults (decision 23); schemas 1 to 3 open with `unit`
## and `exposed` at their defaults.
const ACCEPTED_SCHEMAS: Array[int] = [1, 2, 3, 4, 5, 6]
## The `unit` values a schema 4 header may carry.
const UNITS: Array[StringName] = [&"uv", &"texel"]
## Entries whose coord block is a v0.3 model field (V0_3 decision 44).
const COORD_SOURCE_ENTRIES: Array[String] = ["source/texture", "source/screen"]


## The full header line: "// stack: " plus the one-line JSON for `stack`.
## `library` decides which layers are filters; null reads `layer.manifest`.
static func header_line(stack: GSTStack, library: GSTLibrary = null, body_revision: int = -1) -> String:
	return "%s%s" % [HEADER_PREFIX, serialize(stack, library, body_revision)]


## The one-line JSON body only (no "// stack: " prefix). Schema 4 when a v0.3
## model field is used, else 3 when a filter's input slot targets a non-source
## layer, else 2. `gen` is `body_revision` when it is not 1.
static func serialize(stack: GSTStack, library: GSTLibrary = null, body_revision: int = -1) -> String:
	if body_revision == -1:
		body_revision = GSTCodegen.body_revision(stack)
	var data: Dictionary = {
		"schema": _schema_for(stack, library),
		"coord_space": _coord_space_to_string(stack.coord_space),
		"output_color": String(stack.output_color),
		"output_alpha": String(stack.output_alpha),
		"next_id": stack.next_id,
		"layers": _layers_to_json(stack.layers),
	}
	if _has_fit(stack):
		data["fit"] = {"mode": ["off", "auto", "manual"][int(stack.fit_mode)], "rect": [stack.fit_rect.position.x, stack.fit_rect.position.y, stack.fit_rect.size.x, stack.fit_rect.size.y]}
	if body_revision != 1:
		data["gen"] = body_revision
	return JSON.stringify(data)


## Parses a full header line (prefix included) into a GSTStack.
## `{ok, stack, reason, missing_textures, gen}`; `gen` is the header's body
## revision, 1 when the key is absent (0 on a refusal). `library` resolves each layer's
## `manifest`; an unresolved `entry` leaves `manifest == null`
## (gst_stack_io.gd enforces resolution itself).
##
## A texture param whose path names no existing file is left unset and its
## path is appended to `missing_textures`; the stack still opens with
## `ok == true` (decision 27).
static func parse(line: String, library: GSTLibrary) -> Dictionary:
	var missing_textures: Array[String] = []
	if not line.begins_with(HEADER_PREFIX):
		return {"ok": false, "stack": null, "reason": "missing '%s' header prefix" % HEADER_PREFIX, "missing_textures": missing_textures, "gen": 0}

	var json_text: String = line.substr(HEADER_PREFIX.length())
	# JSON.parse_string() prints an engine ERROR line on malformed input; the
	# instance parse() returns an Error code silently. Expected refusals must
	# not print errors (the headless test wrapper treats any as a failure).
	var json: JSON = JSON.new()
	if json.parse(json_text) != OK or not (json.get_data() is Dictionary):
		return {"ok": false, "stack": null, "reason": "stack header JSON is unparsable", "missing_textures": missing_textures, "gen": 0}

	var data: Dictionary = json.get_data()
	var schema: int = int(data.get("schema", -1))
	if not ACCEPTED_SCHEMAS.has(schema):
		return {"ok": false, "stack": null, "reason": "unknown stack header schema %d (expected %d)" % [schema, SCHEMA_VERSION], "missing_textures": missing_textures, "gen": 0}

	var fit_stack: GSTStack = GSTStack.new()
	if schema >= FIT_SCHEMA_VERSION and data.has("fit"):
		var fit_reason: String = _read_fit(data["fit"], fit_stack)
		if not fit_reason.is_empty():
			return {"ok": false, "stack": null, "reason": fit_reason, "missing_textures": missing_textures, "gen": 0}

	var reason: String = _layer_data_error(data.get("layers", []), schema)
	if not reason.is_empty():
		return {"ok": false, "stack": null, "reason": reason, "missing_textures": missing_textures, "gen": 0}

	var stack: GSTStack = fit_stack
	stack.coord_space = _coord_space_from_string(String(data.get("coord_space", "uv")))
	stack.output_color = StringName(String(data.get("output_color", "")))
	stack.output_alpha = StringName(String(data.get("output_alpha", "")))
	stack.next_id = int(data.get("next_id", 0))
	stack.layers = _layers_from_json(data.get("layers", []), library, schema, missing_textures)
	reason = GSTAnimation.stack_error(stack)
	if not reason.is_empty():
		return {"ok": false, "stack": null, "reason": reason, "missing_textures": missing_textures, "gen": 0}
	var exposed_check: Dictionary = GSTStackOps.validate_exposed_stack(stack, library)
	if not exposed_check["ok"]:
		return {"ok": false, "stack": null, "reason": exposed_check["reason"], "missing_textures": missing_textures, "gen": 0}
	return {"ok": true, "stack": stack, "reason": "", "missing_textures": missing_textures, "gen": int(data.get("gen", 1))}


static func _has_fit(stack: GSTStack) -> bool:
	return stack.fit_mode != GSTStack.FitMode.OFF or stack.fit_rect != Rect2(0, 0, 1, 1)


static func _read_fit(value: Variant, stack: GSTStack) -> String:
	if not value is Dictionary:
		return "Fit must be a dictionary."
	var fit: Dictionary = value
	var mode: Variant = fit.get("mode")
	if not mode is String or mode not in ["off", "auto", "manual"]:
		return "Unknown fit mode."
	var rect: Variant = fit.get("rect")
	if not rect is Array or rect.size() != 4:
		return "Fit rectangle must contain four numbers."
	for component: Variant in rect:
		if not (component is int or component is float) or not is_finite(float(component)):
			return "Fit rectangle must contain four finite numbers."
	stack.fit_mode = ["off", "auto", "manual"].find(mode)
	stack.fit_rect = Rect2(float(rect[0]), float(rect[1]), float(rect[2]), float(rect[3]))
	return GSTStackOps.fit_error(stack)


static func _schema_for(stack: GSTStack, library: GSTLibrary) -> int:
	if _has_fit(stack):
		return FIT_SCHEMA_VERSION
	for layer: GSTLayer in stack.layers:
		if not layer.animation.is_empty():
			return ANIMATION_SCHEMA_VERSION
	if _uses_v0_3_field(stack):
		return V0_3_SCHEMA_VERSION
	if _has_tapping_filter(stack, library):
		return TAPPED_SCHEMA_VERSION
	return UNTAPPED_SCHEMA_VERSION


## V0_3 decision 36: `unit == texel`, a non-empty `exposed`, or a non-null
## coord block on `source/texture` or `source/screen`.
static func _uses_v0_3_field(stack: GSTStack) -> bool:
	for layer: GSTLayer in stack.layers:
		if layer.unit == &"texel" or not layer.exposed.is_empty():
			return true
		if layer.coord != null and layer.entry in COORD_SOURCE_ENTRIES:
			return true
	return false


## Schemas 4 and above refuse units outside UNITS. Earlier schemas ignore unit.
## Schema 5 and later check container types before assigning typed resource fields.
static func _layer_data_error(layers_data: Variant, schema: int) -> String:
	if schema >= 5 and not layers_data is Array:
		return "Expected an array of layers."
	if schema < 4 or not (layers_data is Array):
		return ""
	for layer_data: Variant in (layers_data as Array):
		if not (layer_data is Dictionary):
			if schema >= 5:
				return "Expected a layer dictionary."
			continue
		var layer_dict: Dictionary = layer_data
		if schema >= 5 and not layer_dict.get("animation", {}) is Dictionary:
			return "layer %s expects animation settings keyed by param" % str(layer_dict.get("id", ""))
		if not layer_dict.has("unit"):
			continue
		var unit_text: String = str(layer_dict["unit"])
		if not UNITS.has(StringName(unit_text)):
			return "layer %s has unknown unit '%s' (expected uv or texel)" % [str(layer_dict.get("id", "")), unit_text]
	return ""


## Decided as GSTStackOps.is_tapping_filter does when `library` is given;
## otherwise the same test against each layer's attached manifest.
static func _has_tapping_filter(stack: GSTStack, library: GSTLibrary) -> bool:
	for layer: GSTLayer in stack.layers:
		if library != null:
			if GSTStackOps.is_tapping_filter(stack, layer.id, library):
				return true
			continue
		var entry: GSTManifestEntry = layer.manifest
		if entry == null or not entry.samples_source or entry.inputs.is_empty():
			continue
		var target_id: StringName = &""
		for slot_name: Variant in layer.slots.keys():
			if String(slot_name) == String(entry.inputs[0]["name"]):
				target_id = StringName(layer.slots[slot_name])
		if target_id == &"" or GSTStackOps.find_layer(stack, target_id) == null:
			continue
		if not GSTStackOps.is_source_layer(stack, target_id):
			return true
	return false


static func _coord_space_to_string(space: GSTStack.CoordSpace) -> String:
	match space:
		GSTStack.CoordSpace.SCREEN_UV:
			return "screen_uv"
		GSTStack.CoordSpace.LOCAL:
			return "local"
		_:
			return "uv"


static func _coord_space_from_string(text: String) -> GSTStack.CoordSpace:
	match text:
		"screen_uv":
			return GSTStack.CoordSpace.SCREEN_UV
		"local":
			return GSTStack.CoordSpace.LOCAL
		_:
			return GSTStack.CoordSpace.UV


static func _layers_to_json(layers: Array[GSTLayer]) -> Array:
	var out: Array = []
	for layer: GSTLayer in layers:
		out.append(_layer_to_json(layer))
	return out


## label, enabled, param_links, unit and exposed are omitted at their defaults
## so a stack using no v0.2 or v0.3 field keeps its v0.1 header keys (decision 23).
static func _layer_to_json(layer: GSTLayer) -> Dictionary:
	var out: Dictionary = {
		"id": String(layer.id),
		"entry": layer.entry,
		"kind_out": int(layer.kind_out),
		"slots": _slots_to_json(layer.slots),
		"params": _params_to_json(layer),
		"coord": _coord_to_json(layer.coord) if layer.coord != null else null,
	}
	if not layer.label.is_empty():
		out["label"] = layer.label
	if not layer.enabled:
		out["enabled"] = false
	if not layer.param_links.is_empty():
		out["param_links"] = _param_links_to_json(layer.param_links)
	if layer.unit != &"uv":
		out["unit"] = String(layer.unit)
	if not layer.exposed.is_empty():
		out["exposed"] = _exposed_to_json(layer.exposed)
	if not layer.animation.is_empty():
		out["animation"] = layer.animation
	return out


static func _exposed_to_json(exposed: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for param_name: Variant in exposed.keys():
		out[String(param_name)] = String(exposed[param_name])
	return out


## {"<param>": {"target": "<layer id>", "amount": <float>}}; amount goes
## through _param_value_to_json like every other param value (decision 29).
static func _param_links_to_json(links: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for param_name: Variant in links.keys():
		var link: Dictionary = links[param_name]
		out[String(param_name)] = {
			"target": String(link.get("target", &"")),
			"amount": _param_value_to_json(float(link.get("amount", 1.0))),
		}
	return out


static func _slots_to_json(slots: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for slot_name: Variant in slots.keys():
		out[String(slot_name)] = String(slots[slot_name])
	return out


## Each `layer.missing_params` entry is written as the param's value, the same
## form a resolved texture uses (V0_3_1 decision 49). A param present in both
## writes the `params` value.
static func _params_to_json(layer: GSTLayer) -> Dictionary:
	var out: Dictionary = {}
	for param_name: Variant in layer.params.keys():
		out[String(param_name)] = _param_value_to_json(layer.params[param_name])
	for param_name: Variant in layer.missing_params.keys():
		if not out.has(String(param_name)):
			out[String(param_name)] = String(layer.missing_params[param_name])
	return out


## Type comes from the value's Variant type, not the manifest, so a stack
## with no manifest attached still serializes. A Texture2D writes its
## resource_path; a null (unset texture) writes null (decision 27).
static func _param_value_to_json(value: Variant) -> Variant:
	match typeof(value):
		TYPE_NIL:
			return null
		TYPE_OBJECT:
			var resource: Resource = value as Resource
			return resource.resource_path if resource != null else null
		TYPE_COLOR:
			var c: Color = value
			return [c.r, c.g, c.b, c.a]
		TYPE_VECTOR3:
			var v3: Vector3 = value
			return [v3.x, v3.y, v3.z]
		TYPE_VECTOR2:
			var v2: Vector2 = value
			return [v2.x, v2.y]
		TYPE_INT:
			return int(value)
		_:
			return float(value)


static func _coord_to_json(coord: GSTCoordBlock) -> Dictionary:
	return {
		"scale": _vec2_to_json(coord.scale),
		"offset": _vec2_to_json(coord.offset),
		"rotation": coord.rotation,
		"scroll": _vec2_to_json(coord.scroll),
		"warp_x": String(coord.warp_x),
		"warp_y": String(coord.warp_y),
		"warp_strength": coord.warp_strength,
	}


static func _vec2_to_json(v: Vector2) -> Array:
	return [v.x, v.y]


static func _layers_from_json(layers_data: Variant, library: GSTLibrary, schema: int, missing_textures: Array[String]) -> Array[GSTLayer]:
	var layers: Array[GSTLayer] = []
	if not (layers_data is Array):
		return layers
	for layer_data: Variant in (layers_data as Array):
		if layer_data is Dictionary:
			layers.append(_layer_from_json(layer_data as Dictionary, library, schema, missing_textures))
	return layers


## Schema 1 predates label, enabled and param_links: those stay at their
## GSTLayer defaults even if the keys are present (decision 23). Schemas 1 to 3
## predate unit and exposed: same rule (V0_3 decision 36).
static func _layer_from_json(data: Dictionary, library: GSTLibrary, schema: int, missing_textures: Array[String]) -> GSTLayer:
	var layer: GSTLayer = GSTLayer.new()
	layer.id = StringName(String(data.get("id", "")))
	layer.entry = String(data.get("entry", ""))
	layer.kind_out = int(data.get("kind_out", 0)) as GSTLayer.Kind
	layer.manifest = library.get_entry(layer.entry) if library != null else null
	layer.slots = _slots_from_json(data.get("slots", {}))
	layer.params = _params_from_json(data.get("params", {}), layer, missing_textures)
	var coord_data: Variant = data.get("coord", null)
	layer.coord = _coord_from_json(coord_data as Dictionary) if coord_data is Dictionary else null
	if schema >= 2:
		layer.label = String(data.get("label", ""))
		layer.enabled = bool(data.get("enabled", true))
		layer.param_links = _param_links_from_json(data.get("param_links", {}))
	if schema >= 4:
		layer.unit = StringName(String(data.get("unit", "uv")))
		layer.exposed = _exposed_from_json(data.get("exposed", {}))
	if schema >= 5:
		layer.animation = data.get("animation", {})
	return layer


static func _exposed_from_json(data: Variant) -> Dictionary:
	var out: Dictionary = {}
	if not (data is Dictionary):
		return out
	for param_name: Variant in (data as Dictionary).keys():
		out[String(param_name)] = String((data as Dictionary)[param_name])
	return out


## JSON decodes amount as float already; float() also covers a hand-written
## integer literal. target is re-wrapped as StringName to match slots.
static func _param_links_from_json(data: Variant) -> Dictionary:
	var out: Dictionary = {}
	if not (data is Dictionary):
		return out
	for param_name: Variant in (data as Dictionary).keys():
		var link: Variant = (data as Dictionary)[param_name]
		if not (link is Dictionary):
			continue
		out[String(param_name)] = {
			"target": StringName(String((link as Dictionary).get("target", ""))),
			"amount": float((link as Dictionary).get("amount", 1.0)),
		}
	return out


static func _slots_from_json(data: Variant) -> Dictionary:
	var out: Dictionary = {}
	if not (data is Dictionary):
		return out
	for slot_name: Variant in (data as Dictionary).keys():
		out[String(slot_name)] = StringName(String((data as Dictionary)[slot_name]))
	return out


## JSON decodes every number as float and every vector/color as Array.
## `manifest` supplies the declared type per param name so int params
## round-trip as int. A param with no resolvable manifest type keeps its raw
## decoded shape. A texture path that loads no Texture2D is left out of the
## result, kept in `layer.missing_params` and appended to `missing_textures`
## (decisions 27 and 49). The declared types come from `layer.manifest`.
static func _params_from_json(data: Variant, layer: GSTLayer, missing_textures: Array[String]) -> Dictionary:
	var manifest: GSTManifestEntry = layer.manifest
	var out: Dictionary = {}
	if not (data is Dictionary):
		return out
	for param_name: Variant in (data as Dictionary).keys():
		var raw_value: Variant = (data as Dictionary)[param_name]
		var param_type: String = _param_type(manifest, String(param_name))
		if param_type == "texture":
			if raw_value == null:
				out[String(param_name)] = null
				continue
			var texture: Texture2D = _texture_from_path(String(raw_value))
			if texture == null:
				missing_textures.append(String(raw_value))
				layer.missing_params[String(param_name)] = String(raw_value)
			else:
				out[String(param_name)] = texture
			continue
		out[String(param_name)] = _param_value_from_json(raw_value, param_type)
	return out


## ResourceLoader.exists() first: ResourceLoader.load() on a missing path
## prints "ERROR: Resource file not found" (Godot 4.6.2), which the headless
## test wrapper and the editor log both treat as a failure.
static func _texture_from_path(path: String) -> Texture2D:
	if path.is_empty() or not ResourceLoader.exists(path, "Texture2D"):
		return null
	return ResourceLoader.load(path, "Texture2D") as Texture2D


static func _param_type(manifest: GSTManifestEntry, param_name: String) -> String:
	if manifest == null:
		return ""
	for param: Dictionary in manifest.params:
		if String(param["name"]) == param_name:
			return String(param["type"])
	return ""


static func _param_value_from_json(raw_value: Variant, param_type: String) -> Variant:
	match param_type:
		"color":
			var c: Array = raw_value
			return Color(float(c[0]), float(c[1]), float(c[2]), float(c[3]))
		"vec3":
			var v3: Array = raw_value
			return Vector3(float(v3[0]), float(v3[1]), float(v3[2]))
		"vec2":
			var v2: Array = raw_value
			return Vector2(float(v2[0]), float(v2[1]))
		"int":
			return int(raw_value)
		"float":
			return float(raw_value)
		_:
			return raw_value


static func _coord_from_json(data: Dictionary) -> GSTCoordBlock:
	var coord: GSTCoordBlock = GSTCoordBlock.new()
	coord.scale = _vec2_from_json(data.get("scale", [1.0, 1.0]))
	coord.offset = _vec2_from_json(data.get("offset", [0.0, 0.0]))
	coord.rotation = float(data.get("rotation", 0.0))
	coord.scroll = _vec2_from_json(data.get("scroll", [0.0, 0.0]))
	coord.warp_x = StringName(String(data.get("warp_x", "")))
	coord.warp_y = StringName(String(data.get("warp_y", "")))
	coord.warp_strength = float(data.get("warp_strength", 0.0))
	return coord


static func _vec2_from_json(raw_value: Variant) -> Vector2:
	var arr: Array = raw_value
	return Vector2(float(arr[0]), float(arr[1]))
