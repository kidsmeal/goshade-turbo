# Field Taps - Design
Status: draft
Intent: neighbor-sampling filters read any generated layer, so a stack can shade, blur, outline or pixelate its own noise.

## Problem
- A layer compiles to one value at the current pixel. Filters (`samples_source: true`) sample only `source/texture`, `source/screen` or `source/image` (`docs/dev/DESIGN.md` decision 21).
- Slope shading, blurring a mask, outlining a thresholded field and pixelating a generated stack cannot be built.
- The only workaround copies the upstream chain once per tap with shifted Position: about 8x the layers for one 4-tap shade. Fails the owner rule in `.claude/CLAUDE.md`.
- Reference target: a cloud breakdown by gaiwoocle (1D noise mask, 2D noise, worley, threshold, 4-tap slope shading against a sun direction, threshold, combine, background layer, color palette). Every step except the shading builds from shipped entries.
- `DESIGN.md` decision 21 names the general fix: compile layers as functions of coord so a layer can be re-evaluated at neighbors.

## Design

### 1. Tap functions
- A tap: a filter whose input slot targets a non-source layer.
- The tap's closure: every layer reached from its input through slots, `coord.warp_x`, `coord.warp_y` and `param_links` targets, recursively, using `GSTStackOps.edges_of`.
- Codegen emits the closure once per tap at file scope, after the library code and before `fragment()`, as `<type> gst_tap_l<id>(vec2 space_coord)`. `<type>` is `float` for a field input, `vec4` for a color input. `<id>` is the tapping filter's id.
- The function body is the closure's body lines in stack order, produced by the existing `_layer_body_lines`. The parameter is named `space_coord`, so `_coord_block_lines` output compiles unchanged inside it.
- The function returns the local of the filter's input layer.
- The tapping filter's own template stays inline in `fragment()`. `GST_SAMPLE(p)` expands to a call of `gst_tap_l<id>(p)` mapped per section 3. `GST_UV` expands to `space_coord`.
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
- Inside a tap, `GST_SAMPLE(p)` on a field input expands to `vec4(vec3(f), f)` with `f = gst_tap_l<id>(p)`.
- Reason: `filter/outline` reads `.a` only. Alpha `1.0` would leave outline blank on a field mask.
- A color input expands to the `vec4` return value as is.
- Decision 2 slot conversion (field to color with alpha `1.0`) is unchanged outside tap functions.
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
- The reason names the tapping filter and the offending layer, e.g. `slope_light (L05) can't read L02: texture sources can't be sampled at offsets`.
- Every reference edit runs `tap_violation` on the post-edit state and refuses on failure:
  - `GSTStackOps.validate_slot_assignment` (used by `assign_slot`)
  - `GSTStackOps.validate_param_link`
  - warp assignment: new `GSTStackOps.validate_warp_assignment`, called by `gst_undo.gd` `assign_warp` and `add_layer_below_and_wire_warp`
  - `gst_undo.gd` `add_layer_below_and_wire`
- `GSTStackOps.validate_slot_assignment` drops the `samples_source` source-only refusal. A filter slot accepts a source layer or any layer that passes `tap_violation`.
- `GSTStackOps.initialize_inputs_from_immediate_below`: a filter initializes from the immediate-below layer when that wiring passes `tap_violation`, else leaves the slot empty.
- `GSTStackOps.remove_layer`: when the below-default reset target fails `tap_violation`, the reference clears to `""` and appears in `report`. Follows the existing `samples_source` clear rule. A cleared operator slot reads its fallback constant; a cleared filter slot hits the codegen unresolved-input error.
- `GSTStackOps.reorder_layer` needs no tap check: a move never changes edges.
- Codegen keeps a matching error for hand-edited headers: a tap that fails `tap_violation` sets `codegen_result.error` naming the filter, same pattern as the unresolved-source error.
- Rejected: one validator per rule per edit path (3 rules x 4 paths).

### 7. Schema
- `GSTHeader` writes `schema: 3` when any filter slot targets a non-source layer, else `2`. `ACCEPTED_SCHEMAS` becomes `[1, 2, 3]`.
- v0.2 refuses a schema 3 header with its existing `unknown stack header schema` message.
- `.tres` stacks carry no schema field (decision 23, `gst_stack_io.gd`). A tapped `.tres` opened in v0.2 hits the codegen unresolved-source error, which names the filter layer. Accepted (owner decision): a `.tres` schema field is a second format change for a downgrade path.
- New entry ids need no schema change; v0.2 handles unknown entries through its existing unresolved-entry path.

### 8. `filter/slope_light`
- `samples_source: true`, `kind_out: 0`, `taps: 4`, one input `source`.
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
- `docs/USAGE.md` filter section gains one line: a filter re-runs every layer it reads once per tap.
- Build exit check, logged in `docs/dev/RUNTIME_VERIFICATION_QUEUE.md`: frame time of `recipes/clouds.tres` in the preview and in an exported scene on the owner's machine.
- Revisit trigger: that check below 60 fps. A cost readout then gets its own design round with measured numbers.
- Rejected: a "reads N layers" label. Decision 35 dependency marks already show what a layer reads.

### 10. Side entries and recipe
- `fieldops/step`: inputs `x` and `edge`, both field. Param `softness`, float, `0.0` to `0.5`, default `0.0`. Returns `smoothstep(edge - softness, edge + softness, x)`, a hard step at `softness = 0`. Replaces `invert` + `add` + `smoothstep` for a two-field compare.
- `color/ramp_texture`: input `t`, field. Param `ramp`, `type: texture` (decision 27). Returns `texture(ramp, vec2(t, 0.5))`. A `GradientTexture1D` with constant interpolation gives hard color bands. Replaces `fill` x4 + `mix` x3 for a 4-color palette.
  - First operator with a texture param. A uniform sampler passed as a function argument is unverified. The first build phase runs a compile test; on failure the entry gets an inline template like `source/image`.
- `recipes/clouds.tres`: built from shipped entries plus the three new ones. Foreground chain with `slope_light`, background chain without, combined, mapped through `ramp_texture`.
  - Credit: the recipe description and README `## Attribution` state "technique after gaiwoocle's cloud shader breakdown". No code or art copied.
  - Serves as the acceptance demo and the section 9 frame-time fixture.

### 11. Picker and add-below
- `gst_main_panel.gd` `_choice_rows`, existing-layer tab: lists a layer for a filter input when `GSTStackOps.validate_slot_assignment` accepts it. Replaces the hardcoded `source/texture` / `source/screen` check.
- Library tab for a filter input: lists source entries plus every entry that passes once added below. A new layer has no upstream, so generators, operators and `source/image` pass; a filter passes when the taps product stays at or below the cap.
- `gst_undo.gd` `add_layer_below_and_wire`: runs `tap_violation` on the post-add state. Replaces the hardcoded source-id check.
- Refused layers are hidden. `gst_picker.gd` has no disabled-row state; adding one is out of scope. A refused hand wire still returns its reason through `assign_slot` to the inspector's reason line.
- Fixes a pre-existing gap: both hardcoded checks omit `source/image`, so it cannot be picked or added below a filter today, contrary to decision 28's single source predicate.

## Contracts touched
- `GSTManifestEntry`: new exported fields `taps: int` (default `1`), `fragment_only: bool` (default `false`). Filter `kind_out` becomes meaningful.
- Library `.tres`: `taps` set on 5 shipped filters; `fragment_only` on `filter/dither`; new `filter/slope_light`, `fieldops/step`, `color/ramp_texture`.
- `GSTCodegen`: tap function emission; `_filter_body_lines`, `_bypassed_filter_body_lines`, `_filter_source_layer`, `_filter_sample_mapping` accept non-source inputs; filter `kind_out` honored; tap error path.
- `GSTStackOps`: new `tap_violation`, `TAP_PRODUCT_CAP`, `validate_warp_assignment`; changed `validate_slot_assignment`, `validate_param_link`, `initialize_inputs_from_immediate_below`, `remove_layer`.
- `GSTHeader`: conditional `schema: 3`; `ACCEPTED_SCHEMAS` `[1, 2, 3]`.
- `gst_undo.gd`: `assign_warp`, `add_layer_below_and_wire`, `add_layer_below_and_wire_warp`.
- `gst_main_panel.gd`: `_choice_rows` filter-input filtering.
- `DESIGN.md` decision 21: superseded for non-source inputs by this doc.
- Docs: `docs/USAGE.md` filter section, `docs/LIBRARY.md` new entries, README `## Attribution`, `docs/dev/RUNTIME_VERIFICATION_QUEUE.md`.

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
