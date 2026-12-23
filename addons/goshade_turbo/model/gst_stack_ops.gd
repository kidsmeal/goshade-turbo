@tool
class_name GSTStackOps
extends RefCounted

## Structural mutations on a GSTStack: add, duplicate, remove, reorder, slot
## assign, param links. Enforces no forward references, stable ids, refusal
## of a reorder that would put a layer above its referencer, and reset of
## slots pointing at a deleted layer to the below default.
##
## Never touches undo; mutates the GSTStack in place. GSTUndo wraps the calls.

## Entry ids that read a built-in or an image instead of computing a value
## (decision 28). Shared source predicate: is_source_layer.
const SOURCE_ENTRIES: Array[String] = ["source/texture", "source/screen", "source/image"]
## Param types a param link may drive (decision 29). color, vec3 and texture
## params do not link.
const LINKABLE_PARAM_TYPES: Array[String] = ["float", "int"]
## Range of a param link's amount (decision 29).
const LINK_AMOUNT_MIN: float = -1.0
const LINK_AMOUNT_MAX: float = 1.0
## Source entries a tap function cannot read: TEXTURE and SCREEN_UV are
## fragment-only built-ins (FIELD_TAPS section 2).
const TAP_TEXTURE_ENTRIES: Array[String] = ["source/texture", "source/screen"]
## Largest allowed product of `taps` along a nested tap path (FIELD_TAPS
## section 5).
const TAP_PRODUCT_CAP: int = 16
## Source entries that carry a coord block (V0_3 decision 44). Same list as
## `GSTHeader.COORD_SOURCE_ENTRIES`; kept here so model/ does not read io/.
const COORD_SOURCE_ENTRIES: Array[String] = ["source/texture", "source/screen"]
## Param types a user may expose under a name (V0_3 decision 43). vec2 and
## texture params stay id-based.
const EXPOSABLE_PARAM_TYPES: Array[String] = ["float", "int", "color", "vec3"]
## Suffix of a linked param's amount uniform: `<uniform>_amount`.
const AMOUNT_SUFFIX: String = "_amount"


## Validates authored fit settings for edits and persistence.
static func fit_error(stack: GSTStack) -> String:
	if int(stack.fit_mode) < GSTStack.FitMode.OFF or int(stack.fit_mode) > GSTStack.FitMode.MANUAL:
		return "Unknown fit mode."
	var rect: Rect2 = stack.fit_rect
	if not is_finite(rect.position.x) or not is_finite(rect.position.y) or not is_finite(rect.size.x) or not is_finite(rect.size.y):
		return "Fit rectangle must contain finite values."
	if rect.position.x < 0.0 or rect.position.y < 0.0:
		return "Fit rectangle origin must be nonnegative."
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return "Fit rectangle extents must be positive."
	if rect.end.x > 1.0 + 0.000001 or rect.end.y > 1.0 + 0.000001:
		return "Fit rectangle must stay within the frame."
	return ""


## True for a source/texture or source/screen layer stored with no coord block
## (every pre-v0.3 stack, V0_3 decision 44). The block is identity until the
## first edit stores a real one.
static func is_null_block_source(layer: GSTLayer) -> bool:
	return layer != null and layer.coord == null and layer.entry in COORD_SOURCE_ENTRIES


static func find_index(stack: GSTStack, layer_id: StringName) -> int:
	for i: int in range(stack.layers.size()):
		if stack.layers[i].id == layer_id:
			return i
	return -1


static func find_layer(stack: GSTStack, layer_id: StringName) -> GSTLayer:
	var idx: int = find_index(stack, layer_id)
	if idx == -1:
		return null
	return stack.layers[idx]


## Creates a new layer with the next monotonic id and appends it to the top
## of the stack. `is_generator` allocates a coord block.
static func add_layer(stack: GSTStack, entry: String, kind_out: GSTLayer.Kind, is_generator: bool = false) -> GSTLayer:
	var layer: GSTLayer = GSTLayer.new()
	layer.id = StringName(str(stack.next_id))
	stack.next_id += 1
	layer.entry = entry
	layer.kind_out = kind_out
	if is_generator:
		layer.coord = GSTCoordBlock.new()
	stack.layers.append(layer)
	return layer


## Copies `layer_id` into a new layer with the next monotonic id, inserted
## directly above the original (decision 24). `slots`, `params`, `animation`
## and `param_links` are deep copies. Dictionary.duplicate(true) keeps Object
## values by reference, so a texture param shares the original Texture2D.
## The coord block is copied field by field into a new GSTCoordBlock.
## Label: the original label, or its function name when empty, plus " copy".
## `library` resolves the function name; without it the bound manifest, then
## the entry id, stands in. Returns null for an unknown id.
static func duplicate_layer(stack: GSTStack, layer_id: StringName, library: GSTLibrary = null) -> GSTLayer:
	var idx: int = find_index(stack, layer_id)
	if idx == -1:
		return null
	var original: GSTLayer = stack.layers[idx]
	var copy: GSTLayer = GSTLayer.new()
	copy.id = StringName(str(stack.next_id))
	stack.next_id += 1
	copy.entry = original.entry
	copy.kind_out = original.kind_out
	copy.manifest = original.manifest
	copy.slots = original.slots.duplicate(true)
	copy.params = original.params.duplicate(true)
	copy.param_links = original.param_links.duplicate(true)
	copy.animation = original.animation.duplicate(true)
	copy.missing_params = original.missing_params.duplicate()
	copy.enabled = original.enabled
	copy.unit = original.unit
	copy.label = "%s copy" % display_name(original, library)
	if original.coord != null:
		copy.coord = GSTCoordBlock.new()
		copy.coord.scale = original.coord.scale
		copy.coord.offset = original.coord.offset
		copy.coord.rotation = original.coord.rotation
		copy.coord.scroll = original.coord.scroll
		copy.coord.warp_x = original.coord.warp_x
		copy.coord.warp_y = original.coord.warp_y
		copy.coord.warp_strength = original.coord.warp_strength
	stack.layers.insert(idx + 1, copy)
	return copy


## The name a user sees for `layer`: its label, or its function name when the
## label is empty (decision 25). The function name resolves through
## `library`, then the bound `manifest`, then falls back to the entry id.
static func display_name(layer: GSTLayer, library: GSTLibrary = null) -> String:
	if not layer.label.is_empty():
		return layer.label
	if library != null:
		var entry: GSTManifestEntry = library.get_entry(layer.entry)
		if entry != null:
			return entry.function
	if layer.manifest != null:
		return layer.manifest.function
	return layer.entry


## Bypass eligibility (decision 26). Generators, sources and every layer whose
## manifest declares no inputs have nothing to pass through, so they refuse;
## this includes the operators color/fill and generative/clock. The reason is
## shown beside the toggle and names the layer.
static func can_bypass(stack: GSTStack, layer_id: StringName, library: GSTLibrary) -> Dictionary:
	var layer: GSTLayer = find_layer(stack, layer_id)
	if layer == null:
		return {"ok": false, "reason": "This layer no longer exists."}
	if library == null:
		return {"ok": false, "reason": "can_bypass requires a library (caller bug)"}
	var entry: GSTManifestEntry = library.get_entry(layer.entry)
	var layer_name: String = display_name(layer, library)
	if entry == null:
		return {"ok": false, "reason": "%s cannot be bypassed: its function is missing from the library." % layer_name}
	if entry.is_source():
		return {"ok": false, "reason": "%s is a source and has no input to pass through." % layer_name}
	if entry.coord:
		return {"ok": false, "reason": "%s is a generator and has no input to pass through." % layer_name}
	if entry.inputs.is_empty():
		return {"ok": false, "reason": "%s has no input to pass through." % layer_name}
	return {"ok": true, "reason": ""}


## Initializes every declared manifest input from the layer immediately
## below `layer_id`. Ordinary kind differences are legal because codegen
## converts them. A samples_source entry (filter) wires the immediate-below
## layer only when that wiring adds no tap violation (a triple the stack did
## not already hold); otherwise its slot stays empty. It never searches
## farther down the stack.
static func initialize_inputs_from_immediate_below(stack: GSTStack, layer_id: StringName, library: GSTLibrary) -> Dictionary:
	var layer: GSTLayer = find_layer(stack, layer_id)
	if layer == null:
		return {"ok": false, "reason": "layer %s not found" % String(layer_id)}
	if library == null:
		return {"ok": false, "reason": "input initialization requires a library (caller bug)"}
	var entry: GSTManifestEntry = library.get_entry(layer.entry)
	if entry == null:
		return {"ok": false, "reason": "entry %s not found in library" % layer.entry}
	var layer_idx: int = find_index(stack, layer_id)
	if layer_idx <= 0:
		return {"ok": true, "reason": ""}
	var lower: GSTLayer = stack.layers[layer_idx - 1]
	var check_taps: bool = entry.samples_source and not is_source_layer(stack, lower.id)
	var before: Array[Dictionary] = []
	if check_taps:
		before = tap_violations(stack, library)
	var previous: Dictionary = layer.slots.duplicate()
	for input: Dictionary in entry.inputs:
		layer.slots[String(input["name"])] = lower.id
	if check_taps and not _first_new_violation(before, tap_violations(stack, library))["ok"]:
		layer.slots = previous
	return {"ok": true, "reason": ""}


## Removes a layer by id. Every slot and coord warp reference that pointed at
## it resets to the below default; every param link targeting it is cleared,
## which returns that param to its base slider value (decision 29).
##
## When a slot or warp reset to the below default would add a tap violation
## to the stack with that reference cleared, the reference clears to ""
## instead; violations the stack already held never clear a reference; a cleared operator slot reads its
## fallback constant, a cleared warp reads 0.0, and a cleared filter slot
## makes codegen refuse that layer. A null library is a caller bug: returns an
## empty list without deleting.
##
## Returns the ids of the layers whose references changed (decision 22).
## `report`, when passed, receives one entry per cleared reference in the
## edges_of shape plus the holder: {layer, kind, name, target}, so the caller
## can name the slot, warp or linked param that changed.
static func remove_layer(stack: GSTStack, layer_id: StringName, library: GSTLibrary, report: Array[Dictionary] = []) -> Array[StringName]:
	var changed: Array[StringName] = []
	var idx: int = find_index(stack, layer_id)
	if idx == -1 or library == null:
		return changed
	stack.layers.remove_at(idx)
	for layer: GSTLayer in stack.layers:
		var cleared: Array[Dictionary] = []
		for edge: Dictionary in edges_of(layer):
			if edge["target"] == layer_id:
				cleared.append(edge)
		if cleared.is_empty():
			continue
		var reset_id: StringName = _below_default(stack, layer.id)
		for edge: Dictionary in cleared:
			match String(edge["kind"]):
				"slot":
					var slot_key: Variant = _slot_key(layer, String(edge["name"]))
					layer.slots[slot_key] = &""
					var slot_before: Array[Dictionary] = tap_violations(stack, library)
					layer.slots[slot_key] = reset_id
					if reset_id != &"" and not _first_new_violation(slot_before, tap_violations(stack, library))["ok"]:
						layer.slots[slot_key] = &""
				"warp_x":
					layer.coord.warp_x = &""
					var warp_x_before: Array[Dictionary] = tap_violations(stack, library)
					layer.coord.warp_x = reset_id
					if reset_id != &"" and not _first_new_violation(warp_x_before, tap_violations(stack, library))["ok"]:
						layer.coord.warp_x = &""
				"warp_y":
					layer.coord.warp_y = &""
					var warp_y_before: Array[Dictionary] = tap_violations(stack, library)
					layer.coord.warp_y = reset_id
					if reset_id != &"" and not _first_new_violation(warp_y_before, tap_violations(stack, library))["ok"]:
						layer.coord.warp_y = &""
				"link":
					layer.param_links.erase(edge["name"])
			var entry_report: Dictionary = {"layer": layer.id}
			entry_report.merge(edge)
			report.append(entry_report)
		changed.append(layer.id)
	return changed


## The below default for `referencer_id`: the id of the layer immediately
## below it in the current stack order, or "" when it is now the bottom.
static func _below_default(stack: GSTStack, referencer_id: StringName) -> StringName:
	var idx: int = find_index(stack, referencer_id)
	if idx <= 0:
		return &""
	return stack.layers[idx - 1].id


## The `slots` key whose String form is `slot_name`. Keys are String after a
## .tres load but may be StringName when set in code; writing back through
## the found key keeps one entry per slot.
static func _slot_key(layer: GSTLayer, slot_name: String) -> Variant:
	for key: Variant in layer.slots.keys():
		if String(key) == slot_name:
			return key
	return slot_name


## True when `target_id` names a layer in `stack` whose entry is in
## SOURCE_ENTRIES: source/texture, source/screen or source/image (decision
## 28). Empty or unknown ids are not a source.
static func is_source_layer(stack: GSTStack, target_id: StringName) -> bool:
	if target_id == &"":
		return false
	var target_layer: GSTLayer = find_layer(stack, target_id)
	if target_layer == null:
		return false
	return target_layer.entry in SOURCE_ENTRIES


## Alias for is_source_layer until the codegen and main panel call sites
## migrate (decision 28 rollout). Remove with the last caller.
static func _is_source_layer(stack: GSTStack, target_id: StringName) -> bool:
	return is_source_layer(stack, target_id)


## Every direct edge `layer` reads through, named (decision 35):
## {kind: "slot" | "warp_x" | "warp_y" | "link", name: String, target}.
## `name` is the slot name, the warp field name, or the linked param name.
## Order: slots, warp_x, warp_y, links. Empty targets are omitted.
static func edges_of(layer: GSTLayer) -> Array[Dictionary]:
	var edges: Array[Dictionary] = []
	for slot_name: Variant in layer.slots.keys():
		var ref_id: StringName = layer.slots[slot_name]
		if ref_id != &"":
			edges.append({"kind": "slot", "name": String(slot_name), "target": ref_id})
	if layer.coord != null:
		if layer.coord.warp_x != &"":
			edges.append({"kind": "warp_x", "name": "warp_x", "target": layer.coord.warp_x})
		if layer.coord.warp_y != &"":
			edges.append({"kind": "warp_y", "name": "warp_y", "target": layer.coord.warp_y})
	for param_name: Variant in layer.param_links.keys():
		var link: Dictionary = layer.param_links[param_name]
		var link_target: StringName = StringName(link.get("target", &""))
		if link_target != &"":
			edges.append({"kind": "link", "name": String(param_name), "target": link_target})
	return edges


## Every layer id `layer` reads from: the targets of edges_of, in its order.
static func _references_of(layer: GSTLayer) -> Array[StringName]:
	var refs: Array[StringName] = []
	for edge: Dictionary in edges_of(layer):
		refs.append(edge["target"])
	return refs


## Moves the layer to `new_index`. Refused, with a reason, when the move
## would leave any layer referencing something at or above its own position
## (moving a layer above its referencer, or below something it references).
## A param link edge refuses with a reason naming both layers and the param
## (decision 29); slot and warp edges keep the id-based reason.
static func reorder_layer(stack: GSTStack, layer_id: StringName, new_index: int) -> Dictionary:
	var old_idx: int = find_index(stack, layer_id)
	if old_idx == -1:
		return {"ok": false, "reason": "layer %s not found" % String(layer_id)}
	var clamped_index: int = clampi(new_index, 0, stack.layers.size() - 1)
	if clamped_index == old_idx:
		return {"ok": true, "reason": ""}

	var sim: Array[GSTLayer] = stack.layers.duplicate()
	var moved: GSTLayer = sim[old_idx]
	sim.remove_at(old_idx)
	sim.insert(clamped_index, moved)

	var index_of: Dictionary = {}
	for i: int in range(sim.size()):
		index_of[sim[i].id] = i

	for i: int in range(sim.size()):
		var l: GSTLayer = sim[i]
		for edge: Dictionary in edges_of(l):
			var ref_id: StringName = edge["target"]
			var ref_idx: Variant = index_of.get(ref_id, -1)
			if ref_idx == -1:
				continue
			if ref_idx >= i:
				if edge["kind"] == "link":
					var target_layer: GSTLayer = sim[ref_idx]
					return {
						"ok": false,
						"reason": "%s links %s to %s, which would be at or above it after this move" % [display_name(l), String(edge["name"]), display_name(target_layer)],
					}
				return {
					"ok": false,
					"reason": "layer %s references layer %s, which would be at or above it after this move" % [String(l.id), String(ref_id)],
				}

	stack.layers = sim
	return {"ok": true, "reason": ""}


## Assigns `target_id` to `slot_name` on `layer_id`. Refused, with a reason,
## when the target is not an earlier layer in the stack.
##
## The assigning layer's entry must resolve through `library`; an unresolved
## entry or a null library refuses and leaves the slot unchanged. Every slot,
## operator slots included, refuses an assignment that adds a tap violation:
## a triple in the post-assignment stack that the stack did not already hold
## (FIELD_TAPS section 6, delta check). A filter slot accepts any earlier
## source layer or non-source layer that adds none.
##
## An empty target clears the slot, except a `samples_source` slot, which
## only remove_layer's reset may leave empty.
static func assign_slot(stack: GSTStack, layer_id: StringName, slot_name: String, target_id: StringName, library: GSTLibrary) -> Dictionary:
	var validation: Dictionary = validate_slot_assignment(stack, layer_id, slot_name, target_id, library)
	if not validation["ok"]:
		return validation
	var layer: GSTLayer = find_layer(stack, layer_id)
	layer.slots[slot_name] = target_id
	return {"ok": true, "reason": ""}


## Read-only counterpart to assign_slot for callers that need eligibility
## without a lasting mutation. The post-assignment check writes the slot
## temporarily and restores it before returning.
static func validate_slot_assignment(stack: GSTStack, layer_id: StringName, slot_name: String, target_id: StringName, library: GSTLibrary) -> Dictionary:
	var layer: GSTLayer = find_layer(stack, layer_id)
	if layer == null:
		return {"ok": false, "reason": "layer %s not found" % String(layer_id)}
	if library == null:
		return {"ok": false, "reason": "assign_slot requires a library to resolve entries (caller bug)"}

	var entry: GSTManifestEntry = library.get_entry(layer.entry)
	if entry == null:
		return {
			"ok": false,
			"reason": "layer %s has unresolved entry %s: cannot verify samples_source against the given library (assign_slot refused)" % [String(layer_id), layer.entry],
		}
	if not _manifest_has_input(entry, slot_name):
		return {"ok": false, "reason": "slot %s is not declared by layer %s entry %s" % [slot_name, String(layer_id), entry.id]}

	if target_id == &"":
		if entry.samples_source:
			return {
				"ok": false,
				"reason": "slot %s on layer %s samples a source and cannot be cleared directly" % [slot_name, String(layer_id)],
			}
		return {"ok": true, "reason": ""}

	var layer_idx: int = find_index(stack, layer_id)
	var target_idx: int = find_index(stack, target_id)
	if target_idx == -1:
		return {"ok": false, "reason": "layer %s not found" % String(target_id)}
	if target_idx >= layer_idx:
		return {
			"ok": false,
			"reason": "layer %s cannot reference layer %s: not earlier in the stack" % [String(layer_id), String(target_id)],
		}

	var slot_key: Variant = _slot_key(layer, slot_name)
	var had_slot: bool = layer.slots.has(slot_key)
	var previous: Variant = layer.slots.get(slot_key)
	var before: Array[Dictionary] = tap_violations(stack, library)
	layer.slots[slot_key] = target_id
	var violation: Dictionary = _first_new_violation(before, tap_violations(stack, library))
	if had_slot:
		layer.slots[slot_key] = previous
	else:
		layer.slots.erase(slot_key)
	return violation


## Read-only eligibility for linking `param_name` on `layer_id` to
## `target_id` (decision 29). Refused when the param is not float or int
## (filter GST_PARAM params are ordinary manifest params and qualify; color,
## vec3 and texture refuse), or when the target is not below the linker.
## A field target drives the param directly; a color target converts via
## luma at codegen (decision 2), so both kinds GSTLayer.Kind has qualify.
## The link must also add no tap violation (written temporarily and
## restored). Reasons are user-facing: eligibility reasons name layers by
## display_name, tap reasons use the `<function> (l<id>)` form.
static func validate_param_link(stack: GSTStack, layer_id: StringName, param_name: String, target_id: StringName, library: GSTLibrary) -> Dictionary:
	var layer: GSTLayer = find_layer(stack, layer_id)
	if layer == null:
		return {"ok": false, "reason": "This layer no longer exists."}
	if library == null:
		return {"ok": false, "reason": "validate_param_link requires a library (caller bug)"}
	var entry: GSTManifestEntry = library.get_entry(layer.entry)
	var layer_name: String = display_name(layer, library)
	if entry == null:
		return {"ok": false, "reason": "%s cannot link: its function is missing from the library." % layer_name}
	var param: Dictionary = {}
	for candidate: Dictionary in entry.params:
		if String(candidate.get("name", "")) == param_name:
			param = candidate
			break
	if param.is_empty():
		return {"ok": false, "reason": "%s has no setting named %s." % [layer_name, param_name]}
	var param_type: String = String(param.get("type", ""))
	if param_type not in LINKABLE_PARAM_TYPES:
		return {"ok": false, "reason": "%s on %s is a %s setting; only number settings can link to a layer." % [param_name, layer_name, param_type]}
	var target_idx: int = find_index(stack, target_id)
	if target_idx == -1:
		return {"ok": false, "reason": "The layer to link to no longer exists."}
	var target_layer: GSTLayer = stack.layers[target_idx]
	if target_idx >= find_index(stack, layer_id):
		return {"ok": false, "reason": "%s can only link to a layer below it; %s is not below." % [layer_name, display_name(target_layer, library)]}
	var had_link: bool = layer.param_links.has(param_name)
	var previous_link: Variant = layer.param_links.get(param_name)
	var before: Array[Dictionary] = tap_violations(stack, library)
	layer.param_links[param_name] = {"target": target_id, "amount": 0.0}
	var violation: Dictionary = _first_new_violation(before, tap_violations(stack, library))
	if had_link:
		layer.param_links[param_name] = previous_link
	else:
		layer.param_links.erase(param_name)
	return violation


## Read-only eligibility for pointing the `axis` ("x" or "y") warp of
## `layer_id` at `target_id`. Refused when the layer is missing or has no
## coord block, the axis is unknown, the target is missing or not earlier in
## the stack, or the assignment adds a tap violation (the warp is written
## temporarily and restored). An empty target clears the warp and is
## always allowed. A null-block source/texture or source/screen counts as an
## identity block: the check runs on a temporary one, and the layer keeps its
## null block.
static func validate_warp_assignment(stack: GSTStack, layer_id: StringName, axis: String, target_id: StringName, library: GSTLibrary) -> Dictionary:
	var layer: GSTLayer = find_layer(stack, layer_id)
	if layer == null:
		return {"ok": false, "reason": "layer %s not found" % String(layer_id)}
	var temporary_block: bool = is_null_block_source(layer)
	if layer.coord == null and not temporary_block:
		return {"ok": false, "reason": "layer %s has no coord block" % String(layer_id)}
	if axis != "x" and axis != "y":
		return {"ok": false, "reason": "unknown warp axis %s" % axis}
	if target_id == &"":
		return {"ok": true, "reason": ""}
	if library == null:
		return {"ok": false, "reason": "validate_warp_assignment requires a library (caller bug)"}
	var layer_idx: int = find_index(stack, layer_id)
	var target_idx: int = find_index(stack, target_id)
	if target_idx == -1:
		return {"ok": false, "reason": "layer %s not found" % String(target_id)}
	if target_idx >= layer_idx:
		return {
			"ok": false,
			"reason": "layer %s cannot warp from layer %s: not earlier in the stack" % [String(layer_id), String(target_id)],
		}
	if temporary_block:
		layer.coord = GSTCoordBlock.new()
	var previous: StringName = layer.coord.warp_x if axis == "x" else layer.coord.warp_y
	var before: Array[Dictionary] = tap_violations(stack, library)
	if axis == "x":
		layer.coord.warp_x = target_id
	else:
		layer.coord.warp_y = target_id
	var violation: Dictionary = _first_new_violation(before, tap_violations(stack, library))
	if axis == "x":
		layer.coord.warp_x = previous
	else:
		layer.coord.warp_y = previous
	if temporary_block:
		layer.coord = null
	return violation


## Read-only eligibility for adding a new `entry_id` layer directly below
## `anchor_id` and wiring it to the anchor's `slot_or_axis` (an input slot
## name, or "x" / "y" when `is_warp`). Runs the add on a detached copy of the
## stack: the new layer takes id `stack.next_id`, sits at the anchor's index,
## initializes its inputs from the layer below it, then the anchor reference is
## set. Refused with the first tap violation the add introduces (delta check:
## a triple the post-add copy holds and `stack` does not). Anchor slot and warp
## validity stay with the caller. A new filter whose inherited input the
## initialization dropped for a violation is refused with that violation (it
## would be added with an empty input). `stack` is never mutated.
##
## Wired-by: gst_undo.gd add_layer_below_and_wire, add_layer_below_and_wire_warp
## and gst_main_panel.gd _choice_rows.
static func validate_add_below(stack: GSTStack, anchor_id: StringName, entry_id: String, slot_or_axis: String, is_warp: bool, library: GSTLibrary) -> Dictionary:
	if library == null:
		return {"ok": false, "reason": "validate_add_below requires a library (caller bug)"}
	var anchor_index: int = find_index(stack, anchor_id)
	if anchor_index == -1:
		return {"ok": false, "reason": "layer %s not found" % String(anchor_id)}
	var entry: GSTManifestEntry = library.get_entry(entry_id)
	if entry == null:
		return {"ok": false, "reason": "entry %s not found in library" % entry_id}
	var before: Array[Dictionary] = tap_violations(stack, library)
	var copy: GSTStack = _detached_copy(stack)
	var added: GSTLayer = GSTLayer.new()
	added.id = StringName(str(stack.next_id))
	added.entry = entry_id
	added.kind_out = entry.kind_out
	if entry.coord:
		added.coord = GSTCoordBlock.new()
	copy.layers.insert(anchor_index, added)
	initialize_inputs_from_immediate_below(copy, added.id, library)
	if entry.samples_source and anchor_index > 0 and _slot_target(added, _input_name(entry)) == &"":
		var inherited_previous: Dictionary = added.slots.duplicate()
		for input: Dictionary in entry.inputs:
			added.slots[String(input["name"])] = copy.layers[anchor_index - 1].id
		var dropped: Dictionary = _first_new_violation(before, tap_violations(copy, library))
		if not dropped["ok"]:
			return dropped
		added.slots = inherited_previous
	var copy_anchor: GSTLayer = find_layer(copy, anchor_id)
	if is_warp:
		if is_null_block_source(copy_anchor):
			copy_anchor.coord = GSTCoordBlock.new()
		if copy_anchor.coord != null:
			if slot_or_axis == "x":
				copy_anchor.coord.warp_x = added.id
			elif slot_or_axis == "y":
				copy_anchor.coord.warp_y = added.id
	else:
		copy_anchor.slots[_slot_key(copy_anchor, slot_or_axis)] = added.id
	return _first_new_violation(before, tap_violations(copy, library))


## A copy of `stack` holding what tap validation reads: layer ids, entries,
## kinds, enabled flags, slots, coord warps and param links.
static func _detached_copy(stack: GSTStack) -> GSTStack:
	var copy: GSTStack = GSTStack.new()
	copy.next_id = stack.next_id
	for layer: GSTLayer in stack.layers:
		var layer_copy: GSTLayer = GSTLayer.new()
		layer_copy.id = layer.id
		layer_copy.entry = layer.entry
		layer_copy.kind_out = layer.kind_out
		layer_copy.enabled = layer.enabled
		layer_copy.slots = layer.slots.duplicate()
		layer_copy.param_links = layer.param_links.duplicate(true)
		if layer.coord != null:
			layer_copy.coord = GSTCoordBlock.new()
			layer_copy.coord.warp_x = layer.coord.warp_x
			layer_copy.coord.warp_y = layer.coord.warp_y
		copy.layers.append(layer_copy)
	return copy


## True when `layer_id` is a filter (its entry resolves through `library` with
## `samples_source`) whose input slot targets an existing non-source layer.
## Such a filter reads its input through a tap function (FIELD_TAPS section 1).
static func is_tapping_filter(stack: GSTStack, layer_id: StringName, library: GSTLibrary) -> bool:
	var layer: GSTLayer = find_layer(stack, layer_id)
	if layer == null or library == null:
		return false
	var entry: GSTManifestEntry = _filter_entry(layer, library)
	if entry == null:
		return false
	var target_id: StringName = _slot_target(layer, _input_name(entry))
	if target_id == &"" or find_layer(stack, target_id) == null:
		return false
	return not is_source_layer(stack, target_id)


## The ids a tapping filter's tap function must compute, in stack order:
## every layer reached from the filter's input slot through slots, warps and
## param links. The walk stops at the input slot of a nested tapping filter,
## whose input chain lives in its own tap function; its warps and link
## targets stay in the walk. `through_bypassed` is the codegen walk: it
## continues through the input slot of a bypassed (not enabled) nested
## filter, because a bypassed filter emits its input local (plan B1).
## tap_violation uses the structural walk, so bypass never changes validity.
## Empty for a filter with no input target or an unresolved entry.
##
## Wired-by: phase 5 (GSTCodegen tap function emission).
static func tap_closure(stack: GSTStack, filter_id: StringName, library: GSTLibrary, through_bypassed: bool = false) -> Array[StringName]:
	var closure: Array[StringName] = []
	var filter: GSTLayer = find_layer(stack, filter_id)
	if filter == null or library == null:
		return closure
	var entry: GSTManifestEntry = _filter_entry(filter, library)
	if entry == null:
		return closure
	var start: StringName = _slot_target(filter, _input_name(entry))
	if start == &"":
		return closure
	var seen: Dictionary = {}
	var pending: Array[StringName] = [start]
	while not pending.is_empty():
		var current_id: StringName = pending.pop_back()
		if seen.has(current_id):
			continue
		var current: GSTLayer = find_layer(stack, current_id)
		if current == null:
			continue
		seen[current_id] = true
		var stop_slot: String = ""
		if is_tapping_filter(stack, current_id, library) and (current.enabled or not through_bypassed):
			stop_slot = _input_name(_filter_entry(current, library))
		for edge: Dictionary in edges_of(current):
			if String(edge["kind"]) == "slot" and String(edge["name"]) == stop_slot:
				continue
			pending.append(edge["target"])
	for layer: GSTLayer in stack.layers:
		if seen.has(layer.id):
			closure.append(layer.id)
	return closure


## Validates every tapping filter in stack order (FIELD_TAPS sections 5, 6):
## - the closure holds no source/texture or source/screen layer;
## - the closure holds no fragment_only filter;
## - the product of `taps` along every nested path is at most
##   TAP_PRODUCT_CAP: product(F) = F.taps * max(product(N)) over the filters N
##   in closure(F), 1 when none. A source-input filter counts its own taps.
## Returns {ok, reason}. The reason has the form
## `<function> (l<id>) cannot read <function> (l<id>): <rule>`. Entries that
## do not resolve through `library` are skipped.
static func tap_violation(stack: GSTStack, library: GSTLibrary) -> Dictionary:
	if library == null:
		return {"ok": false, "reason": "tap_violation requires a library (caller bug)"}
	var all: Array[Dictionary] = tap_violations(stack, library)
	if all.is_empty():
		return {"ok": true, "reason": ""}
	return {"ok": false, "reason": all[0]["reason"]}


## Every tap violation in the stack, in stack order of the tapping filter:
## [{key, reason}] where `key` is the (tapping filter id, offending layer id,
## rule) triple as a string. Per filter: one entry per texture or screen
## closure member, one per fragment_only closure member, and one product-cap
## entry keyed by the tapping filter alone (`<id>||product_cap`), so an over-cap
## filter is one triple whichever nested filter is widest; its reason still
## names the widest. The edit validators compare these
## sets so an edit is refused only for a triple it adds (delta check).
static func tap_violations(stack: GSTStack, library: GSTLibrary) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	if library == null:
		return found
	var products: Dictionary = {}
	for layer: GSTLayer in stack.layers:
		if not is_tapping_filter(stack, layer.id, library):
			continue
		var closure: Array[StringName] = tap_closure(stack, layer.id, library)
		for member_id: StringName in closure:
			var member: GSTLayer = find_layer(stack, member_id)
			if member.entry in TAP_TEXTURE_ENTRIES:
				found.append(_tap_violation_entry(layer, member, library, "texture", "%s sources cannot be sampled at offsets" % _tap_name(member, library)))
		for member_id: StringName in closure:
			var member: GSTLayer = find_layer(stack, member_id)
			var member_entry: GSTManifestEntry = _filter_entry(member, library)
			if member_entry != null and member_entry.fragment_only:
				found.append(_tap_violation_entry(layer, member, library, "fragment_only", "%s reads fragment-only built-ins and cannot run inside a tap function" % _tap_name(member, library)))
		var widest: GSTLayer = null
		var widest_product: int = 0
		for member_id: StringName in closure:
			var member: GSTLayer = find_layer(stack, member_id)
			if _filter_entry(member, library) == null:
				continue
			var member_product: int = _tap_product(stack, member_id, library, products)
			if member_product > widest_product:
				widest_product = member_product
				widest = member
		if widest == null:
			continue
		var total: int = _filter_entry(layer, library).taps * widest_product
		if total > TAP_PRODUCT_CAP:
			found.append(_tap_violation_entry(layer, widest, library, "product_cap", "nested taps multiply to %d, above the cap of %d" % [total, TAP_PRODUCT_CAP]))
	return found


## {ok: false, reason} for the first violation in `after` whose key is not in
## `before`, else {ok: true}.
static func _first_new_violation(before: Array[Dictionary], after: Array[Dictionary]) -> Dictionary:
	var known: Dictionary = {}
	for violation: Dictionary in before:
		known[violation["key"]] = true
	for violation: Dictionary in after:
		if not known.has(violation["key"]):
			return {"ok": false, "reason": violation["reason"]}
	return {"ok": true, "reason": ""}


static func _tap_product(stack: GSTStack, layer_id: StringName, library: GSTLibrary, memo: Dictionary) -> int:
	if memo.has(layer_id):
		return memo[layer_id]
	var layer: GSTLayer = find_layer(stack, layer_id)
	var entry: GSTManifestEntry = _filter_entry(layer, library)
	memo[layer_id] = entry.taps
	var widest: int = 1
	if is_tapping_filter(stack, layer_id, library):
		for member_id: StringName in tap_closure(stack, layer_id, library):
			var member: GSTLayer = find_layer(stack, member_id)
			if _filter_entry(member, library) != null:
				widest = maxi(widest, _tap_product(stack, member_id, library, memo))
	memo[layer_id] = entry.taps * widest
	return memo[layer_id]


static func _tap_violation_entry(tapping: GSTLayer, offending: GSTLayer, library: GSTLibrary, rule: String, rule_text: String) -> Dictionary:
	return {
		"key": "%s|%s|%s" % [String(tapping.id), "" if rule == "product_cap" else String(offending.id), rule],
		"reason": "%s (l%s) cannot read %s (l%s): %s" % [_tap_name(tapping, library), String(tapping.id), _tap_name(offending, library), String(offending.id), rule_text],
	}


## The name tap reasons use: the function name, or the part after `source/`
## for a source entry, falling back to the entry id.
static func _tap_name(layer: GSTLayer, library: GSTLibrary) -> String:
	if layer.entry.begins_with("source/"):
		return layer.entry.trim_prefix("source/")
	var entry: GSTManifestEntry = library.get_entry(layer.entry)
	if entry == null:
		return layer.entry
	return entry.function


## The entry of `layer` when it resolves through `library` and is a filter
## (samples_source), else null.
static func _filter_entry(layer: GSTLayer, library: GSTLibrary) -> GSTManifestEntry:
	var entry: GSTManifestEntry = library.get_entry(layer.entry)
	if entry == null or not entry.samples_source:
		return null
	return entry


static func _input_name(entry: GSTManifestEntry) -> String:
	if entry.inputs.is_empty():
		return ""
	return String(entry.inputs[0]["name"])


static func _slot_target(layer: GSTLayer, slot_name: String) -> StringName:
	for key: Variant in layer.slots.keys():
		if String(key) == slot_name:
			return StringName(layer.slots[key])
	return &""


## Links `param_name` on `layer_id` to `target_id` with `amount` clamped to
## LINK_AMOUNT_MIN..LINK_AMOUNT_MAX (decision 29). Checks only that both
## layers exist and the target sits below; param type eligibility needs the
## library, so callers run validate_param_link first, the same split as
## validate_slot_assignment. Replaces an existing link on the param.
static func set_param_link(stack: GSTStack, layer_id: StringName, param_name: String, target_id: StringName, amount: float) -> Dictionary:
	var layer_idx: int = find_index(stack, layer_id)
	if layer_idx == -1:
		return {"ok": false, "reason": "This layer no longer exists."}
	var target_idx: int = find_index(stack, target_id)
	if target_idx == -1:
		return {"ok": false, "reason": "The layer to link to no longer exists."}
	var layer: GSTLayer = stack.layers[layer_idx]
	if target_idx >= layer_idx:
		return {"ok": false, "reason": "%s can only link to a layer below it; %s is not below." % [display_name(layer), display_name(stack.layers[target_idx])]}
	layer.param_links[param_name] = {"target": target_id, "amount": clampf(amount, LINK_AMOUNT_MIN, LINK_AMOUNT_MAX)}
	return {"ok": true, "reason": ""}


## Erases the link on `param_name`, leaving the base slider value as the
## param's value (decision 30). Returns true when a link was erased.
static func clear_param_link(stack: GSTStack, layer_id: StringName, param_name: String) -> bool:
	var layer: GSTLayer = find_layer(stack, layer_id)
	if layer == null:
		return false
	return layer.param_links.erase(param_name)


static func _manifest_has_input(entry: GSTManifestEntry, slot_name: String) -> bool:
	for input: Dictionary in entry.inputs:
		if String(input["name"]) == slot_name:
			return true
	return false


## Read-only eligibility for exposing `param_name` of `layer_id` under `name`
## (V0_3 decision 43). `{ok, reason}`; the reason is user-facing text, one
## sentence naming the text and the rule. Refused: a param that is not float,
## int, color or vec3; a name that is not a GLSL identifier, contains `__` or
## starts with `gst_`; a Godot shader keyword or built-in; `l<digits>`,
## `coord<digits>`, `space_coord`, `local_pos`; `luma`, any `luma_` prefixed
## name or any library function; a parameter or local declared inside a
## library function body; the local of a filter template; a name another
## exposed param already holds; and a name that collides with another exposed
## name's `_amount` uniform. Re-committing a param's own current name is
## accepted. Never mutates `stack`.
##
## Wired-by: phase 9 (GSTUndo.set_exposed and the inspector row).
static func validate_exposed_name(stack: GSTStack, layer_id: StringName, param_name: String, name: String, library: GSTLibrary) -> Dictionary:
	var layer: GSTLayer = find_layer(stack, layer_id)
	if layer == null:
		return {"ok": false, "reason": "This layer no longer exists."}
	if library == null:
		return {"ok": false, "reason": "validate_exposed_name requires a library (caller bug)"}
	var entry: GSTManifestEntry = library.get_entry(layer.entry)
	var layer_name: String = display_name(layer, library)
	if entry == null:
		return {"ok": false, "reason": "%s cannot expose a setting: its function is missing from the library." % layer_name}
	var reason: String = _exposed_refusal(stack, layer, entry, param_name, name, library, _exposed_context(library))
	return {"ok": reason.is_empty(), "reason": reason}


## Stores `name` as the exposed uniform name of `param_name` after
## validate_exposed_name accepts it. A refusal leaves `stack` unchanged.
## Never touches undo; GSTUndo wraps it.
##
## Wired-by: phase 9 (GSTUndo.set_exposed).
static func set_exposed(stack: GSTStack, layer_id: StringName, param_name: String, name: String, library: GSTLibrary) -> Dictionary:
	var verdict: Dictionary = validate_exposed_name(stack, layer_id, param_name, name, library)
	if not verdict["ok"]:
		return verdict
	find_layer(stack, layer_id).exposed[param_name] = name
	return verdict


## The name the inspector prefills when `param_name` is exposed: `<function>_<param>`
## in snake case (a `gst_` function prefix dropped, since `gst_` names are
## refused), then `_2`, `_3`, ... until validate_exposed_name accepts one.
## Returns `{ok, name, reason}`; `ok` is false, with the last refusal, when none
## of the first 50 candidates is accepted. Never mutates `stack`.
##
## Wired-by: gst_inspector_column.gd (Expose toggle).
static func suggest_exposed_name(stack: GSTStack, layer_id: StringName, param_name: String, library: GSTLibrary) -> Dictionary:
	var layer: GSTLayer = find_layer(stack, layer_id)
	var entry: GSTManifestEntry = library.get_entry(layer.entry) if layer != null and library != null else null
	var function_name: String = entry.function if entry != null else (layer.entry if layer != null else "")
	var base_name: String = ("%s_%s" % [function_name.trim_prefix("gst_"), param_name]).to_snake_case()
	var verdict: Dictionary = {"ok": false, "reason": ""}
	for attempt: int in range(1, 51):
		var candidate: String = base_name if attempt == 1 else "%s_%d" % [base_name, attempt]
		verdict = validate_exposed_name(stack, layer_id, param_name, candidate, library)
		if verdict["ok"]:
			return {"ok": true, "name": candidate, "reason": ""}
	return {"ok": false, "name": "", "reason": verdict["reason"]}


## Removes the exposed entry of `param_name`, returning the param to its
## id-based uniform name. Refused for an unknown layer or a param that is not
## exposed.
##
## Wired-by: phase 9 (GSTUndo.set_exposed with an empty name).
static func clear_exposed(stack: GSTStack, layer_id: StringName, param_name: String) -> Dictionary:
	var layer: GSTLayer = find_layer(stack, layer_id)
	if layer == null:
		return {"ok": false, "reason": "This layer no longer exists."}
	if not layer.exposed.has(param_name):
		return {"ok": false, "reason": "%s is not exposed." % param_name}
	layer.exposed.erase(param_name)
	return {"ok": true, "reason": ""}


## Load-time check of every exposed entry in `stack` (V0_3 plan B7). `{ok,
## reason}`; the reason names the first failing layer, param and rule. A layer
## whose entry does not resolve is skipped: the caller refuses unresolved
## entries itself. A null `library` skips the check.
static func validate_exposed_stack(stack: GSTStack, library: GSTLibrary) -> Dictionary:
	if library == null:
		return {"ok": true, "reason": ""}
	var context: Dictionary = _exposed_context(library)
	for layer: GSTLayer in stack.layers:
		var entry: GSTManifestEntry = library.get_entry(layer.entry)
		if entry == null:
			continue
		for param_key: Variant in layer.exposed.keys():
			var param_name: String = String(param_key)
			var reason: String = _exposed_refusal(stack, layer, entry, param_name, String(layer.exposed[param_key]), library, context)
			if not reason.is_empty():
				return {"ok": false, "reason": "layer %s (%s) param %s has an invalid exposed name: %s" % [String(layer.id), layer.entry, param_name, reason]}
	return {"ok": true, "reason": ""}


static func _exposed_context(library: GSTLibrary) -> Dictionary:
	return {
		"functions": GSTReservedNames.library_function_names(library),
		"locals": GSTReservedNames.filter_template_locals(library),
		"scope_names": GSTReservedNames.library_function_scope_names(library),
	}


static func _entry_param(entry: GSTManifestEntry, param_name: String) -> Dictionary:
	for candidate: Dictionary in entry.params:
		if String(candidate.get("name", "")) == param_name:
			return candidate
	return {}


static func _is_glsl_identifier(text: String) -> bool:
	if text.is_empty():
		return false
	for i: int in range(text.length()):
		var c: String = text[i]
		var is_letter: bool = (c >= "a" and c <= "z") or (c >= "A" and c <= "Z") or c == "_"
		var is_digit: bool = c >= "0" and c <= "9"
		if not is_letter and not (is_digit and i > 0):
			return false
	return true


## "" when `name` is acceptable for `param_name` on `layer`, else the reason.
static func _exposed_refusal(stack: GSTStack, layer: GSTLayer, entry: GSTManifestEntry, param_name: String, name: String, library: GSTLibrary, context: Dictionary) -> String:
	var param: Dictionary = _entry_param(entry, param_name)
	if param.is_empty():
		return "%s has no setting named %s." % [display_name(layer, library), param_name]
	var param_type: String = String(param.get("type", ""))
	if param_type not in EXPOSABLE_PARAM_TYPES:
		return "%s on %s is a %s setting; only float, int, color and vec3 settings can be exposed." % [param_name, display_name(layer, library), param_type]
	if not _is_glsl_identifier(name):
		return "\"%s\" is not a valid name: use letters, digits and _, not starting with a digit." % name
	if name.contains("__"):
		return "\"%s\" cannot contain __." % name
	if name.ends_with("_"):
		return "\"%s\" cannot end with _." % name
	if name.begins_with("gst_"):
		return "\"%s\" cannot start with gst_." % name
	if GSTReservedNames.is_godot_name(name):
		return "\"%s\" is a Godot shader keyword or built-in." % name
	if GSTReservedNames.is_layer_uniform_name(name):
		return "\"%s\" is reserved: names starting with l<digits> are layer uniforms." % name
	if GSTReservedNames.is_coord_block_name(name):
		return "\"%s\" is reserved: coord<digits> names are coord blocks." % name
	if GSTReservedNames.is_codegen_identifier(name):
		return "\"%s\" is reserved by GoShade Turbo codegen." % name
	var scope_names: Dictionary = context["scope_names"]
	if scope_names.has(name):
		var scope: Dictionary = scope_names[name]
		if String(scope["kind"]) == "parameter":
			return "\"%s\" is a parameter of the %s function." % [name, String(scope["function"])]
		return "\"%s\" is a local in the %s function." % [name, String(scope["function"])]
	if GSTReservedNames.is_luma_name(name) or (context["functions"] as Dictionary).has(name):
		return "\"%s\" is a library function name." % name
	var locals: Dictionary = context["locals"]
	if locals.has(name):
		return "\"%s\" is a local in the %s filter." % [name, String(locals[name])]
	return _exposed_conflict_refusal(stack, layer, param_name, param_type, name, library)


## Collisions with the names other params already expose.
static func _exposed_conflict_refusal(stack: GSTStack, layer: GSTLayer, param_name: String, param_type: String, name: String, library: GSTLibrary) -> String:
	var has_amount_uniform: bool = param_type in LINKABLE_PARAM_TYPES
	for other: GSTLayer in stack.layers:
		for other_key: Variant in other.exposed.keys():
			if other == layer and String(other_key) == param_name:
				continue
			var other_name: String = String(other.exposed[other_key])
			if other_name == name:
				return "\"%s\" is already exposed on %s." % [name, _exposed_owner_text(other, String(other_key), library)]
			if "%s%s" % [other_name, AMOUNT_SUFFIX] == name:
				return "\"%s\" is the link amount uniform of \"%s\"." % [name, other_name]
			if has_amount_uniform and "%s%s" % [name, AMOUNT_SUFFIX] == other_name:
				return "\"%s\" would name the link amount uniform \"%s\", already exposed on %s." % [name, other_name, _exposed_owner_text(other, String(other_key), library)]
	return ""


## `l<id> <param label>`, the row text the inspector shows.
static func _exposed_owner_text(layer: GSTLayer, param_name: String, library: GSTLibrary) -> String:
	var label: String = param_name
	var entry: GSTManifestEntry = library.get_entry(layer.entry)
	if entry != null:
		var param: Dictionary = _entry_param(entry, param_name)
		label = String(param.get("label", param_name))
	return "%s %s" % [GSTUniformNames.local_var(layer.id), label]
