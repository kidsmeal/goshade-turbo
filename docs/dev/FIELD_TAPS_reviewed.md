# Field Taps - Design
Status: reviewed
Intent: neighbor-sampling filters read any generated layer, so a stack can shade, blur, outline or pixelate its own noise.
Review: 2026-12-08, design review against `.claude/CLAUDE.md` Design Rules and the generic checklist. Resolvable fixes applied; no open markers.

## Problem
- A layer compiles to one value at the current pixel. Filters (`samples_source: true`) sample only `source/texture`, `source/screen` or `source/image` (`docs/dev/DESIGN.md` decision 21).
- Slope shading, blurring a mask, outlining a thresholded field and pixelating a generated stack cannot be built.
- The only workaround copies the upstream chain once per tap with shifted Position: about 8x the layers for one 4-tap shade. Fails the owner rule in `.claude/CLAUDE.md`.
- Reference target: a cloud shader breakdown image by yolwoocle (the image reads "Original by yolwoocle / No AI used") (1D noise mask, 2D noise, worley, threshold, 4-tap slope shading against a sun direction, threshold, combine, background layer, color palette). Every step except the shading builds from shipped entries.
- `DESIGN.md` decision 21 names the general fix: compile layers as functions of coord so a layer can be re-evaluated at neighbors.

## Design

### 1. Tap functions
- A tap: a filter whose input slot targets a non-source layer.
- The tap's closure: every layer reached from its input through slots, `coord.warp_x`, `coord.warp_y` and `param_links` targets, recursively, using `GSTStackOps.edges_of`.
- The walk stops at the input slot of a nested tapping filter: that filter's input chain lives in its own `gst_tap_l<inner>` function. The nested filter's warps and param link targets stay in the walk. Reason: without the stop, the outer function computes locals it never reads.
- Exception (owner decision, plan B1): the codegen walk continues through the input slot of a bypassed nested filter, because a bypassed filter emits its input local and that local must be declared in the outer function. `tap_violation` keeps the structural walk and still counts the bypassed filter's `taps`, so toggling bypass never changes validity.
- Codegen emits the closure once per tap at file scope, after the library code and before `fragment()`, as `vec4 gst_tap_l<id>(vec2 space_coord)`. `<id>` is the tapping filter's id.
- Tap functions emit in the stack order of their tapping filters. A nested tapping filter sits below every filter whose closure holds it, so its function is declared before any call to it.
- The function body is the closure's body lines in stack order, produced by the existing `_layer_body_lines`. The parameter is named `space_coord`, so `_coord_block_lines` output compiles unchanged inside it.
- The function returns the filter's input local: `l<in>` for a color input, `vec4(vec3(l<in>), l<in>)` for a field input (section 3).
- The tapping filter's own template stays inline in `fragment()`. `GST_SAMPLE(p)` expands to one call `gst_tap_l<id>(p)`. `GST_UV` expands to `space_coord`.
- Filter templates in the library do not change.
- Uniforms are global and `TIME` is a global built-in usable in custom functions (verified: Godot docs, canvas_item shader reference, "Global built-ins are available everywhere, including in custom functions").
- Rejected: every layer compiled as a function. Rewrites `_fragment_function`, adds a call per layer to every stack, and only taps need it.

### 2. Allowed tap inputs
- Any non-source layer, field or color kind, whose closure holds no `source/texture` and no `source/screen` layer.
- Reason: `TEXTURE` and `SCREEN_UV` are fragment-only built-ins and cannot be read in a custom function (Godot docs; matches B10 in `DESIGN.md`).
- `source/image` is allowed in a closure: it reads its own `sampler2D` uniform at `coord<id>`.
- Every `coord_space` works: `fragment()` passes its `space_coord` (`UV`, `SCREEN_UV` or `local_pos`) into the call.
- A source input keeps the existing filter path unchanged.

### 3. Sample value of a field
- Inside a tap, `GST_SAMPLE(p)` on a field input returns `vec4(vec3(f), f)`, with `f` the input local evaluated at `p`. The tap function builds this value in its return line (section 1), so the expansion is one call per sample.
- Reason: `filter/outline` reads `.a` only. Alpha `1.0` would leave outline blank on a field mask.
- A color input returns its `vec4` local as is.
- Decision 2 slot conversion (field to color with alpha `1.0`) is unchanged for every slot, including closure layers inside tap functions. Only the tap return value of a field input differs.
- Round trip: a color filter output read back by a field slot goes through `luma`, and `luma(vec4(vec3(f), a)) = f` (Rec. 601 weights sum to `1.0`).
- Rejected: filter output kind following input kind. Needs a second output path per filter; the luma round trip is already lossless.

### 4. Filter output kind
- Codegen reads the manifest `kind_out` for filters. `_filter_body_lines` and `_bypassed_filter_body_lines` declare `float l<id>` for `kind_out: 0` and `vec4 l<id>` for `kind_out: 1`.
- A field-out template assigns a `float` to `GST_OUT`.
- A bypassed field-out filter emits its input converted to field by decision 2 rules (`luma` of the sampled value for a source input).
- Shipped filters keep `kind_out: 1`.

### 5. Nesting limits
- New manifest field `taps: int`, default `1`, read only for filters.
- Shipped values: `filter/box_blur` `9`, `filter/outline` `5`, `filter/chromatic_split` `4`, `filter/pixelate` `1`, `filter/dither` `1`. New: `filter/slope_light` `4`.
- A nested path: a tap whose closure holds another filter, recursively. Refused when the product of `taps` along any nested path exceeds `TAP_PRODUCT_CAP = 16`, a constant in `GSTStackOps`.
- Examples: `pixelate` over `slope_light` = `4`, allowed. `slope_light` over `chromatic_split` = `16`, allowed. `outline` over `slope_light` = `20`, refused. `box_blur` over `slope_light` = `36`, refused.
- New manifest field `fragment_only: bool`, default `false`. A filter with `fragment_only: true` is refused inside any tap closure. Set on `filter/dither` (template reads `FRAGCOORD`).
- A `fragment_only` filter may still be the tapping filter itself: its template stays inline in `fragment()`.
- A filter inside a closure with a source input keeps its inline `{ }` block, emitted inside the tap function. Only `source/image` reaches this case (section 2).
- Rejected: a project setting for the cap. Moves a cost decision onto a user with no shader knowledge (`DESIGN.md` target user).
- Rejected: scanning templates for built-in names in place of `fragment_only`. The flag is explicit and covers future entries.

### 6. Validation
- New `GSTStackOps.tap_violation(stack: GSTStack, library: GSTLibrary) -> Dictionary` returns `{ok: bool, reason: String}`. It walks every tap and checks:
  - no `source/texture` or `source/screen` in the closure
  - taps product along every nested path at or below `TAP_PRODUCT_CAP`
  - no `fragment_only` filter in the closure
- The reason names the tapping filter and the offending layer in the `<function> (l<id>)` form the picker rows use, e.g. `slope_light (l5) cannot read texture (l2): texture sources cannot be sampled at offsets`.
- Every reference edit runs `tap_violation` on the post-edit state and refuses on failure:
  - `GSTStackOps.validate_slot_assignment` (used by `assign_slot`)
  - `GSTStackOps.validate_param_link`
  - warp assignment: new `GSTStackOps.validate_warp_assignment`, called by `gst_undo.gd` `assign_warp`
  - `gst_undo.gd` `add_layer_below_and_wire` and `add_layer_below_and_wire_warp`: run `tap_violation` on the post-add state (new layer inserted, its inputs initialized by `initialize_inputs_from_immediate_below`, anchor slot or warp wired). On failure the stack is restored and no history action is created.
- `GSTStackOps.validate_slot_assignment` drops the `samples_source` source-only refusal. A filter slot accepts a source layer or any layer that passes `tap_violation`.
- `GSTStackOps.initialize_inputs_from_immediate_below`: a filter initializes from the immediate-below layer when that wiring passes `tap_violation`, else leaves the slot empty.
- `GSTStackOps.remove_layer`: when the below-default reset target fails `tap_violation`, the reference clears to `""` and appears in `report`. Follows the existing `samples_source` clear rule. A cleared operator slot reads its fallback constant; a cleared warp reads `0.0` (`_warp_arg`); a cleared filter slot hits the codegen unresolved-input error.
- `GSTStackOps.reorder_layer` needs no tap check: a move never changes edges.
- Codegen keeps a matching error for hand-edited headers: a tap that fails `tap_violation` sets `codegen_result.error` naming the filter, same pattern as the unresolved-source error.
- Rejected: one validator per rule per edit path (3 rules x 4 paths).

### 7. Schema
- `GSTHeader` writes `schema: 3` when any filter slot targets a non-source layer, else `2`. `ACCEPTED_SCHEMAS` becomes `[1, 2, 3]`. `SCHEMA_VERSION` becomes `3`, the highest schema written; the parse refusal message reports it.
- `GSTHeader.serialize` and `header_line` take no library today. They gain an optional `library: GSTLibrary` argument to tell a filter from an operator; `GSTCodegen._header_lines` passes its library. Without a library the check reads `layer.manifest`.
- v0.2 refuses a schema 3 header with its existing `unknown stack header schema` message.
- `.tres` stacks carry no schema field (decision 23, `gst_stack_io.gd`). A tapped `.tres` that uses only v0.2 entries opens in v0.2 and hits the codegen unresolved-source error, which names the filter layer. One that uses a new entry (`filter/slope_light`, `fieldops/step`, `color/ramp_texture`) is refused at load by `gst_stack_io.gd`'s unresolved-entry check. Accepted (owner decision): a `.tres` schema field is a second format change for a downgrade path.
- New entry ids need no schema change; v0.2 handles unknown entries through its existing unresolved-entry path (`gst_stack_io.gd` load, `gst_export.gd` reopen).

### 8. `filter/slope_light`
- `samples_source: true`, `kind_out: 0`, `taps: 4`, one input `source` of kind `1` (color), as every shipped filter.
- Height per tap: `dot(GST_SAMPLE(p).rgb, vec3(0.299, 0.587, 0.114))`, inline in the template. Equals `f` for a field input; reads luminance for color and source inputs; does not depend on the `luma` declaration.
- Slope: `vec2(h(+x) - h(-x), h(+y) - h(-y)) / (2.0 * radius)`. Dividing by tap distance separates smoothness (`radius`) from contrast (`strength`).
- Output: `clamp(0.5 - dot(slope, vec2(cos(angle), sin(angle))) * strength, 0.0, 1.0)`. Flat areas read `0.5`; a following `smoothstep` cuts light and shadow bands.
- Params, all `float`, all linkable (decision 29):
  - `radius`: UV units like `box_blur`, `0.001` to `0.1`, default `0.01`
  - `angle`: radians like coord `rotation`, `-3.1416` to `3.1416`, default `-2.356` (sun at top left; canvas y points down)
  - `strength`: `0.0` to `1.0`, default `0.1`
- Defaults and ranges unverified; tuned at build against the preview on an `fbm` input at scale `4`.
- Rejected: `dFdx`/`dFdy` slope. Radius fixed at one screen pixel and changes with zoom.
- Rejected: a 5-tap normal plus lambert term. One sun direction in 2D gives the same bands from the dot product.

### 9. Cost visibility
- No UI this round.
- `docs/USAGE.md` has no filter section today. A new `## Filters` section holds one line: a filter re-runs every layer it reads once per tap.
- Build exit check, logged in `docs/dev/RUNTIME_VERIFICATION_QUEUE.md`: frame time of `addons/goshade_turbo/recipes/clouds.tres` in the preview and in an exported scene on the owner's machine. The log line records the GPU model, the preview viewport size and the exported scene resolution.
- Second fixture at the cap: a test stack with taps product `16` (`slope_light` over `chromatic_split`) over a 10-layer `fbm` chain, measured the same way. The cap allows this stack; the `clouds` recipe at product `4` does not bound it.
- Revisit trigger: that check below 60 fps. A cost readout then gets its own design round with measured numbers.
- Rejected for this round: a "reads N layers" label. Tap cost is closure size x taps product; decision 35 marks show direct edges only and no view shows closure size. The label waits for the measured numbers from the two fixtures, under the revisit trigger.

### 10. Side entries and recipe
- `fieldops/step`: function `gst_step` (`step` is a GLSL built-in name; same precedent as `fieldops/smoothstep` function `gst_smoothstep`). Inputs `x` and `edge`, both field. Param `softness`, float, `0.0` to `0.5`, default `0.0`. Returns `smoothstep(e0, max(edge + softness, e0 + 0.00001), x)` with `e0 = edge - softness`. GLSL `smoothstep` is undefined for `edge0 >= edge1`; the epsilon is the `fieldops/smoothstep` rule, so `softness = 0` gives a step at `edge`. Shipped alternative: `fieldops/smoothstep` with both edge params linked to the edge field at amount `0.333` each (decision 29 range math). Two links at a non-obvious amount fail the owner readability rule, so `gst_step` ships.
- `color/ramp_texture`: input `t`, field. Param `ramp`, `type: texture` (decision 27). Returns `texture(ramp, vec2(u, 0.5))` with `u = clamp(t, h, 1.0 - h)` and `h = 0.5 / float(textureSize(ramp, 0).x)`. A `GradientTexture1D` with constant interpolation gives hard color bands. Replaces `fill` x4 + `mix` x3 for a 4-color palette.
  - The clamp keeps `t = 0` and `t = 1` off the wrapped texel: `_param_uniform_line` declares every texture uniform `filter_linear, repeat_enable`, which blends the first and last texel at `u = 0` and `u = 1` (standard GPU wrap filtering, unverified in-repo).
  - The ramp must be a saved resource file. `gst_inspector_column.gd` `texture_refusal_reason` refuses a texture with no `resource_path` (decision 27), which covers a `GradientTexture1D` created inline in the inspector.
  - Ramp presets (owner decision): 5 saved `GradientTexture1D` files in `addons/goshade_turbo/ramps/`, all constant interpolation: `clouds_day` (4 bands: sky, background cloud, shade, lit), `sunset`, `fire`, `toon_gray` (3 bands), `night`. Exact colors set at build. `clouds_day` colors (owner decision 2026-12-11, replacing colors sampled from yolwoocle's breakdown image on 2026-12-10): sky `#6EA8E0`, background cloud `#A3C8EE`, shade `#CBD5E8`, lit `#FFFAF0`. README Attribution credits yolwoocle for the `clouds` layer structure.
  - Texture param default: a texture param may carry an optional `default` key holding a `res://` path. `GSTManifestEntry.param_default` loads it; absent key keeps `null` (decision 27 unchanged for `source/image`). `ramp` defaults to `res://addons/goshade_turbo/ramps/clouds_day.tres`, so a new `ramp_texture` layer renders bands with no setup.
  - Default write (owner decision, plan B2 option a): the `gst_undo.gd` add paths (`add_layer_for_ui`, `add_layer_below_and_wire`, `add_layer_below_and_wire_warp`) write the loaded default into `layer.params` at creation, through one helper. Reason: `GSTMaterialSync` binds `null` and `GSTHeader._params_to_json` omits an absent texture key, so a default left unwritten renders transparent and stores no path.
  - The header stores the preset's `res://` path like any texture param (decision 27). A missing preset file reports through the existing `missing_textures` path.
  - Swapping presets: the native `Texture2D` property editor (decision 27); Quick Load lists every `Texture2D` in the project, presets included (Godot editor behavior, unverified in-repo).
  - Editing a preset in place writes the addon file, which a plugin update overwrites. `docs/USAGE.md` states: Save As a copy under the project before editing.
  - `gst_randomize.gd` keeps skipping texture params.
  - First operator with a texture param. A uniform sampler passed as a function argument is unverified. The first build phase runs a compile test; on failure the entry gets an inline template like `source/image`.
- `addons/goshade_turbo/recipes/clouds.tres`: built from shipped entries plus the three new ones. Foreground chain with `slope_light`, background chain without, combined, mapped through `ramp_texture`.
  - The recipe reads the `clouds_day` preset from `addons/goshade_turbo/ramps/`, outside `RECIPES_DIR`: `gst_main_panel.gd` `_recipe_rows` lists every `.tres` directly inside that folder as a recipe.
  - No attribution line (owner decision): the recipe copies no code or art, and noise thresholding plus central-difference slope lighting are standard techniques.
  - Each step is named through layer labels (decision 25), shown in Layers (owner decision, plan B3): `GSTStack` has no description field.
  - Serves as the acceptance demo and the section 9 frame-time fixture.

### 11. Picker and add-below
- `gst_main_panel.gd` `_choice_rows`, existing-layer tab: lists a layer for a filter input when `GSTStackOps.validate_slot_assignment` accepts it. Replaces the hardcoded `source/texture` / `source/screen` check.
- Library tab for a filter input: lists source entries plus every entry whose add passes. The check runs `tap_violation` on the state `add_layer_below_and_wire` would produce (section 6). The new layer inherits the immediate-below layer as its input through `initialize_inputs_from_immediate_below`, so an operator or filter is hidden when that inherited closure holds `source/texture`, `source/screen` or a `fragment_only` filter, or when the taps product exceeds the cap. Generators and `source/image` declare no inputs, inherit nothing, and pass.
- `gst_undo.gd` `add_layer_below_and_wire`: runs `tap_violation` on the post-add state. Replaces the hardcoded source-id check.
- Refused layers are hidden. `gst_picker.gd` has no disabled-row state; adding one is out of scope. A refused hand wire still returns its reason through `assign_slot` to the inspector's reason line.
- Operator input, warp and param link pickers keep listing every layer below. A choice there that fails `tap_violation` is refused, and its reason shows on the reason line (`set_refusal`).
- Fixes a pre-existing gap: both hardcoded checks omit `source/image`, so it cannot be picked or added below a filter today, contrary to decision 28's single source predicate.

## Contracts touched
- `GSTManifestEntry`: new exported fields `taps: int` (default `1`), `fragment_only: bool` (default `false`). Filter `kind_out` becomes meaningful. `param_default` loads an optional `res://` `default` on a texture param.
- New folder `addons/goshade_turbo/ramps/`: 5 `GradientTexture1D` presets. The `samples_source` doc comment (source-only refusal, `GST_UV` maps to raw `UV`/`SCREEN_UV`) is rewritten for tap inputs.
- Library `.tres`: `taps` set on 5 shipped filters; `fragment_only` on `filter/dither`; new `filter/slope_light`, `fieldops/step`, `color/ramp_texture`. Shipped filter `description`, input `label` and param `description` text that says "texture or screen source", "Image" or "texture space" is rewritten, because the picker shows it (decision 19).
- `GSTCodegen`: tap function emission in tapping-filter stack order; `_filter_body_lines`, `_bypassed_filter_body_lines`, `_filter_source_layer`, `_filter_sample_mapping` accept non-source inputs; filter `kind_out` honored; tap error path. `_filter_source_layer`'s error text drops "texture, screen or image source" for a non-source input. `_stack_needs_luma` counts a bypassed field-out filter with a color or source input, since it emits `luma`.
- `GSTCodegen` invariant: a stack with no tap generates text byte-identical to the current codegen, so `GSTOverwriteCheck` does not flag unedited v0.2 exports (decision 23 pattern).
- `GSTStackOps`: new `tap_violation`, `TAP_PRODUCT_CAP`, `validate_warp_assignment`; changed `validate_slot_assignment`, `validate_param_link`, `initialize_inputs_from_immediate_below`, `remove_layer`.
- `GSTHeader`: conditional `schema: 3`; `ACCEPTED_SCHEMAS` `[1, 2, 3]`; `SCHEMA_VERSION` `3`; optional `library` argument on `serialize` and `header_line`.
- `gst_undo.gd`: `assign_warp`, `add_layer_below_and_wire`, `add_layer_below_and_wire_warp`.
- `gst_main_panel.gd`: `_choice_rows` filter-input filtering.
- `DESIGN.md` decision 21: superseded for non-source inputs by this doc. Also `DESIGN.md` Codegen rules filter bullet ("Any other input is refused at slot assignment"), the Manifest entry `samples_source` comment, and the Expansions bullet for layers compiled as functions of coord.
- Canon: `docs/canon/codegen.md` Sources and filters (filters never GLSL functions; `GST_UV` never the stack's coord space), `docs/canon/stack-model.md` filter bullets (source-only input, filter-of-filter refused), `docs/canon/glossary.md` `filter`.
- Docs: `docs/USAGE.md` new `## Filters` section and Bypass step 2 ("a filter emits its source unchanged"), `docs/LIBRARY.md` new entries, `docs/dev/RUNTIME_VERIFICATION_QUEUE.md`.
- `README.md` and `addons/goshade_turbo/README.md` (owner decision, plan B4): `62` functions to `65`, `13` bundled recipes to `14`, filter line names generated-layer inputs. `docs/canon/conventions.md` requires the two to match.
- Assets: `addons/goshade_turbo/recipes/clouds.tres` and its saved ramp texture.

## Edge cases
- Two taps read the same closure: two tap functions, each with its own copy of the closure. No sharing.
- A tap closure holds a generator with warps or param links: the warp and link targets are in the closure by definition, so their locals exist inside the function.
- A tapped closure holds a bypassed operator: `_layer_body_lines` already branches on bypass; emitted the same inside the function.
- A bypassed tapping filter: emits its input local converted to the filter's `kind_out`; no tap function emitted.
- Solo preview of a layer inside a closure: the layer still compiles inline in `fragment()` as today. The tap function is a second copy.
- Solo preview of a tapping filter: unchanged output path.
- Removing the only layer a tap reads: `remove_layer` resets or clears per section 6.
- Duplicate of a tapping filter: same slots, same closure, passes `tap_violation` (decision 24 keeps targets below).
- Static stack (no scroll anywhere): tap functions carry no `TIME`, same as `fragment()`.
- Hand-edited header with a texture source inside a tap closure: codegen error, no shader emitted.

## Out of scope
- Duplicate with dependencies (copy a layer and its closure). Parked to `docs/dev/IDEAS.md`.
- A cost readout in the UI (section 9 revisit trigger).
- A disabled-row state in `gst_picker.gd`.
- Reusing the center sample when a template calls `GST_SAMPLE(GST_UV)`.
- Tapping `source/texture` or `source/screen` chains.
- A schema field in `.tres` stacks.

## Open questions
- None. Defaults for `slope_light` and the `ramp_texture` compile test are build-time checks, listed in sections 8 and 10.
