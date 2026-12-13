# Field taps: implementation plan

Source design: `docs/dev/FIELD_TAPS_reviewed.md` (Status: reviewed, 0 open decisions).

Conventions read: `.claude/CLAUDE.md`, `docs/canon/INDEX.md`, `docs/canon/design-rules.md`, `docs/canon/conventions.md`, `docs/canon/codegen.md`, `docs/canon/stack-model.md`, `docs/canon/glossary.md`, `docs/canon/library.md`, `docs/canon/testing.md`, `docs/canon/editor-ui.md`, `docs/TESTING.md`, `.github/workflows/tests.yml`. Format precedent: `docs/dev/SHADER_TABS_reviewed-plan.md`.

Verification commands: `tests/run_codegen_tests.gd` (headless unit), `tests/run_render_checks.gd` and `tests/run_recipe_motion_checks.gd` (GPU), editor smoke via `GST_EDITOR_SMOKE`. Exact forms under "Verification commands and ownership".

## Summary

Compile tap closures into `vec4 gst_tap_l<id>(vec2 space_coord)` file-scope functions so a filter samples any generated layer at offsets, gated by one `GSTStackOps.tap_violation` check on every reference edit. Ship `filter/slope_light`, `fieldops/step`, `color/ramp_texture` with 5 ramp presets, header schema `3`, and the `clouds` recipe in `13` phases. Phase `1` proves the two unverified compile paths; phase `2` freezes untapped codegen output before any codegen edit.

Source files per phase: `1: 0`, `2: 0`, `3: 1`, `4: 1`, `5: 3`, `6: 2`, `7: 3`, `8: 0`, `9: 2`, `10: 0`, `11: 3`, `12: 0`, `13: 0` (cap `10`). Tests, `.uid` companions, golden fixtures, library manifest `.tres`, ramp `.tres`, recipe and sandbox stack `.tres`, and docs are excluded from the count.

Verified integration points (read at HEAD `e999aea`):
- `GSTCodegen._filter_body_lines`, `_bypassed_filter_body_lines`, `_filter_source_layer`, `_filter_sample_mapping` require a source input and always declare `vec4 l<id>` (`gst_codegen.gd:485-612`).
- `GSTStackOps.validate_slot_assignment` refuses non-source filter targets (`gst_stack_ops.gd:370`); `initialize_inputs_from_immediate_below` and `remove_layer` key on `is_source_layer`.
- `gst_undo.gd:610` hardcodes `source/texture` / `source/screen` in `add_layer_below_and_wire`; `assign_warp` (`gst_undo.gd:360`) holds its own forward-reference check; `add_layer_below_and_wire_warp` has no filter check.
- `gst_main_panel.gd:2520` and `:2547` hardcode the same two ids in `_choice_rows`; both omit `source/image` (design section 11 gap confirmed).
- `GSTHeader.SCHEMA_VERSION = 2`, `ACCEPTED_SCHEMAS = [1, 2]`, `header_line(stack)` and `serialize(stack)` take no library (`gst_header.gd:26-48`).
- `GSTManifestEntry.param_default` returns `null` for every texture param (`gst_manifest_entry.gd:84`).
- `GSTMaterialSync._write_param_uniform` binds `layer.params.get(name)` for a texture param; an absent key binds `null` (`gst_material_sync.gd:149-151`).
- `GSTHeader._params_to_json` writes only keys present in `layer.params` (`gst_header.gd:152`).
- `GSTStack` has no description field; `_choice_rows` shows a fixed recipe row description (`gst_main_panel.gd:2530`).
- `tests/test_overwrite_check.gd` `test_schema_1_stack_body_is_byte_identical_to_main` is the existing captured-body precedent for phase `2`.
- `tests/gst_editor_ui_picker_smoke.gd:150-165` asserts the source-only filter picker and uses `color/fill` as the illegal candidate; phase `7` replaces both.
- `sandbox/stacks/clouds.tres` already exists (6 layers, untapped); the new recipe is `addons/goshade_turbo/recipes/clouds.tres`.
- Godot binaries present: `4.4` and `4.7` (GUI and `_console`), `4.6.2` (GUI) at the paths below.

## Blockers / open questions

Phase `1` has no blocker. Each item below blocks only the named phase. Recommendations are the planner's; the owner decides.

B1, B2, B3, B4: resolved 2026-12-08, owner accepted each recommendation as written (B2 option a). The design doc carries the resolutions. "Apply B<n>'s resolution" in a phase means the recommendation below. Only C1 and C2 stay conditional.

- **B1, blocks phase 5 (and the closure helper in phase 4).** Bypassed nested tapping filter inside an outer closure.
  - Section 1 stops the closure walk at a nested tapping filter's input slot.
  - Edge cases: a bypassed tapping filter emits its input local converted to `kind_out`.
  - Inside the outer `gst_tap_l<outer>` that input local is never declared; the shader fails to compile.
  - Recommendation: the codegen closure walk continues through the input slot of a bypassed nested filter. `tap_violation` keeps the structural walk and still counts that filter's `taps`, so toggling bypass never changes validity.
- **B2, blocks phase 9.** Texture param default consumer.
  - Design: `param_default` loads the `res://` default; a new `ramp_texture` layer "renders bands with no setup"; "the header stores the preset's `res://` path"; a missing preset "reports through `missing_textures`".
  - Current code: an absent texture key binds `null` in `GSTMaterialSync` and is omitted by `GSTHeader._params_to_json`. A new layer renders transparent and its header stores no path.
  - Option (a): every add path writes the loaded default into `layer.params` at creation. Satisfies all three design statements.
  - Option (b): `GSTMaterialSync` falls back to `param_default` for an absent key. Header stores no path; a deleted preset is never reported.
  - Recommendation: (a), applied in the `gst_undo.gd` add paths (`add_layer_for_ui`, `add_layer_below_and_wire`, `add_layer_below_and_wire_warp`) through one helper.
- **B3, blocks phase 11.** Section 10: "The recipe description states what the stack does." `GSTStack` has no description field and the recipe picker row text is fixed.
  - Recommendation: drop the clause; name each step through layer labels (decision 25), which show in Layers.
- **B4, blocks phase 12.** `README.md` and `addons/goshade_turbo/README.md` state `62 functions`, `13 bundled recipes` (three places in the root README) and `filter: ... of a source`. Design "Contracts touched" omits both READMEs.
  - Recommendation: update both READMEs in phase `12` to `65` functions, `14` recipes and a filter line naming generated layers; `docs/canon/conventions.md` requires the addon README to match the root wording.
- **C1, conditional on phase 1 probe A, blocks phase 9.** If a uniform `sampler2D` passed as a function argument fails, design section 10 says "the entry gets an inline template like `source/image`".
  - The design names no emission form, manifest `code` contract, or `GSTManifestEntry` predicate for an inline operator.
  - On failure, phase `9` stops for a design addendum. Recommendation for that addendum: a `_layer_body_lines` branch keyed on `color/ramp_texture`, same pattern as `_source_body_lines` for `source/image`, with empty manifest `code`.
- **C2, conditional on phase 1 probe B, blocks phase 4.** The design states no fallback for a tap function reading uniforms, `TIME` or a `source/image` sampler.
  - `source/image` sampler fails in a custom function: apply section 2's rule to `source/image` (refused in closures). Changes section 2 and section 5's `source/image` case; owner sign-off required.
  - Uniform or `TIME` read fails: section 1's mechanism is invalid; return to design review. No phase after `2` starts.

Planner decisions (implementation structure, not design changes; listed so the orchestrator can override):
- P1: one public closure function in `GSTStackOps` (suggested `tap_closure(stack, filter_id, library) -> Array[StringName]`) serves both `tap_violation` and `GSTCodegen`. Not in the design's contract list.
- P2: one public add-below predictor in `GSTStackOps` (suggested `validate_add_below(stack, anchor_id, entry_id, slot_or_axis, is_warp, library) -> Dictionary`) runs `tap_violation` on a detached copy of the post-add state. `gst_undo.gd` calls it before mutating; `_choice_rows` calls it per library row. The live stack is never mutated by a refused add.
- P3: tap function names come from a new `GSTUniformNames.tap_function(layer_id)` returning `gst_tap_l<id>`, because `docs/canon/codegen.md` makes `gst_uniform_names.gd` the single naming source.
- P4: tap functions emit after the include-walk bodies and after `vertex()` when present, immediately before `fragment()`. Satisfies section 1 ("after the library code and before `fragment()`").
- P5: function names `ramp_texture` and `slope_light` (design names only `gst_step`). Neither collides with a GLSL built-in or a roster function (verified by grep of `library/`).
- P6: golden scope is every `.tres` in `addons/goshade_turbo/recipes/` plus every `ref_*.tres` and `clouds.tres` in `sandbox/stacks/`. `weird1.tres` and `weird2.tres` are user scratch files and are excluded.
- P7: the product-16 fixture's "10-layer fbm chain" is 10 `generative/fbm` layers, each warped (`warp_x`) by the one below, so the closure holds all 10.

Every commit, push or deploy requires explicit user authorization. This plan grants none.

## Verification commands and ownership

- Engines:
  - `4.4`: `C:/Users/atk67/Downloads/Godot_v4.4-stable_win64.exe/Godot_v4.4-stable_win64_console.exe` (GUI variant without `_console` in the same folder).
  - `4.6.2`: `C:/Users/atk67/Desktop/Godot_v4.6.2-stable_win64.exe`.
  - `4.7`: `C:/Users/atk67/Documents/godot/Godot_v4.7-stable_win64_console.exe`.
- Isolation: `4.4` and `4.6` `--import` leave `.recovery_mode_lock`, and the next editor launch prompts Recovery Mode. Every command runs with isolated user data:

```bash
ISO="C:/Users/atk67/AppData/Local/Temp/gst-field-taps"
mkdir -p "$ISO/appdata" "$ISO/localappdata"
APPDATA="$ISO/appdata" LOCALAPPDATA="$ISO/localappdata" "$GODOT" --headless --path "$PROJECT" --import
```

- `$PROJECT` is the repo when no editor has it open; otherwise an isolated copy of the repo without `.godot/`. Editor smoke always uses an isolated copy.
- Re-import after adding any `class_name` script or new `.tres` asset folder.
- Unit: `APPDATA=... LOCALAPPDATA=... "$GODOT" --headless --path "$PROJECT" -s res://tests/run_codegen_tests.gd`. Pass: `0 failure(s)` and no `SCRIPT ERROR`, `ERROR:` or `Parse error` line (wrapper rule, `tests/run_codegen_tests.gd:9`).
- Render: `"$GODOT" --path "$PROJECT" --rendering-driver opengl3 -s res://tests/run_render_checks.gd`; Forward+: replace the driver flag with `--rendering-method forward_plus`. Add `-- --write-screenshots` for tuning screenshots.
- Motion: `"$GODOT" --path "$PROJECT" --rendering-driver opengl3 -s res://tests/run_recipe_motion_checks.gd`.
- Editor smoke: `GST_EDITOR_SMOKE=<selector> "$GODOT" --editor --path "$ISOLATED_PROJECT" --rendering-method gl_compatibility`.
- Roster table: `"$GODOT" --headless --path "$PROJECT" -s res://tests/print_roster.gd`, pasted over the `docs/LIBRARY.md` table.
- After any `4.7` run: reset `project.godot` `config/features` to `"4.4"`; `git status` shows no manifest churn under `addons/goshade_turbo/library/`.
- Baseline: last recorded unit result `145` methods, `0` failures on `2026-09-15` (`docs/dev/ROADMAP.md`). Current count unverified; phase `1` records it before any change.
- Evidence: append each phase's commands, engine, renderer, exit code, pass/fail counts and stderr notes to `docs/dev/EDITOR_SMOKE.md` (append-only).
- Preserve `sandbox/stacks/weird1.tres`, `weird2.tres`, the untracked `goshade_recipes/`, `docs/dev/STORE_LAUNCH.md`, `docs/media/store/` and the uncommitted `docs/dev/SHIPPED.md` edit.

## Phase 1: Prove the two compile paths

**Status:** committed (2026-12-09)

**Review:** round 1 (native) PASS-WITH-NOTES, 2 fix-now notes applied. Round 2 (antigravity, `gemini-4-neon-high`) FAIL on one finding: out-of-plan `MenuButton` edits in `gst_main_panel.gd` and `tests/gst_editor_ui_layer_ops_smoke.gd`. Resolved with no phase 1 change (owner decision 2026-12-09): the edits came from a concurrent session and landed separately as `8dc8877`; phase 1 commits by explicit path.

**Goal:** Prove on `4.4`, `4.6.2` and `4.7` that a uniform `sampler2D` passes as a function argument and that a custom tap function reads uniforms, `TIME` and a `source/image` sampler.

**Files:**
- `tests/test_tap_probe_compile.gd` (new; headless, runs in the unit wrapper).
- `tests/run_tap_probe_render.gd` (new; GPU readback of the same probe shaders).
- `tests/fixtures/tap_probe_ramp.tres` (new `GradientTexture1D`: 2 stops, constant interpolation, red then blue).
- `docs/dev/EDITOR_SMOKE.md` (evidence).

**Implementation:**
- Write probe shaders as literal text in the shape design sections 1 and 10 specify; no addon code changes.
- Probe A1: `vec4 ramp_texture(float t, sampler2D ramp)` computing `h = 0.5 / float(textureSize(ramp, 0).x)`, `u = clamp(t, h, 1.0 - h)`, `texture(ramp, vec2(u, 0.5))`; `fragment()` passes `uniform sampler2D l1_ramp_texture_ramp : source_color, filter_linear, repeat_enable, hint_default_transparent` with `t = UV.x`.
- Probe A2: the same call made from inside a custom `vec4 gst_tap_l<n>(vec2 space_coord)` function.
- Probe B: a `gst_tap_l<n>(vec2 space_coord)` function body holding a `gst_transform` coord line, a `+= l<i>_scroll * TIME` line, a generator call reading a float uniform, a `source/image` read `texture(l<i>_image_image, coord<i>)`, a nested `{ }` filter block sampling that image at offsets, a `luma` call, and a field return `vec4(vec3(f), f)`.
- Probe B nested: a second tap function calling the first at offset coordinates.
- Probe B coord spaces: three variants passing `UV`, `SCREEN_UV`, and a `local_pos` varying set in `vertex()`.
- Headless: each probe passes `GSTShaderCompile.compiles`; the wrapper's `ERROR:` scan covers engine error lines.
- GPU: render each probe at `128x128` in a `SubViewport`; bind `tap_probe_ramp.tres` and `addons/goshade_turbo/assets/preview_default.png`.
- GPU assertions: probe A1/A2 column `x = 0` reads the first stop color and column `x = 127` reads the second within `0.02` per channel (tests the wrap clamp in section 10); probe B output is finite and not uniform (`tests/gst_render_assert.gd` rules).
- GPU runner exits nonzero on any failed assertion; capture stderr and fail on any `ERROR:` line, since the renderer-side shader compiler prints the `custom_samplers` error only on a real driver (`gst_manifest_entry.gd` filter comment).

**Verification:**
- Record the current unit baseline count on `4.4` before adding the probe test.
- Unit wrapper on `4.4`, `4.6.2`, `4.7`: probe tests pass, no new failures against the baseline.
- `run_tap_probe_render.gd` on `4.4`, `4.6.2`, `4.7`, each on Compatibility (`--rendering-driver opengl3`) and Forward+ (`--rendering-method forward_plus`): exit `0`, no `ERROR:` in stderr.

**Exit criteria:**
- Probe A and probe B pass on all `6` engine/renderer pairs and headless on all `3` engines; evidence recorded.
- On probe A failure: record C1 as triggered; phases `2` to `8` and `10` may continue; phase `9` waits for the addendum.
- On probe B failure: record C2 as triggered with the failing read (uniform, `TIME`, or image sampler); phase `4` and later wait for owner resolution.

**Blockers:** None.

## Phase 2: Freeze untapped codegen output

**Status:** committed (2026-12-09)

**Goal:** Capture current shader text for every shipped recipe and sandbox reference stack and assert it byte-for-byte, before any codegen edit.

**Files:**
- `tests/capture_codegen_golden.gd` (new `-s` script; writes fixtures).
- `tests/test_untapped_codegen_golden.gd` (new).
- `tests/fixtures/codegen_golden/` (new; one `<recipes|stacks>__<stem>.txt` per stack in P6 scope).
- `docs/dev/EDITOR_SMOKE.md` (evidence).

**Implementation:**
- Capture runs against HEAD codegen with no addon changes; record the HEAD hash in the evidence entry.
- Capture writes `GSTCodegen.generate_result(stack, library).code` in full, header lines included, so the `// stack:` line and schema `2` are frozen too.
- `.txt` extension keeps Godot from importing the fixtures as shaders.
- Test: for each stack in P6 scope with a fixture, generated text equals the fixture exactly and compiles (`GSTShaderCompile`).
- Test: every untapped `.tres` in `addons/goshade_turbo/recipes/` has a fixture; a missing one fails with its path. Untapped: no filter slot targets a non-source layer, checked structurally inside the test.
- Test: `GSTOverwriteCheck.check` on each fixture written to `user://` reports `differs = false`.

**Verification:** Unit wrapper on `4.4`, `4.6.2`, `4.7`: new test passes with `N` fixtures, `N` recorded. Manual negative check: change one character in one fixture, rerun, test fails naming that stack; revert.

**Exit criteria:** One fixture per stack in P6 scope; test passes on all `3` engines.

**Blockers:** Phase `1` complete (C2 not triggered). Must land before phase `5` touches `gst_codegen.gd`.

## Phase 3: Add manifest tap fields and shipped filter data

**Status:** committed (2026-12-09)

**Goal:** Add `taps` and `fragment_only` to `GSTManifestEntry` and set them, with rewritten picker text, on the 5 shipped filters.

**Files:**
- `addons/goshade_turbo/model/gst_manifest_entry.gd`.
- `addons/goshade_turbo/library/filter/box_blur.tres`, `outline.tres`, `chromatic_split.tres`, `pixelate.tres`, `dither.tres` (data).
- `tests/test_library_index.gd`.

**Implementation:**
- `@export var taps: int = 1` and `@export var fragment_only: bool = false`, each with a `##` contract line: read only for filters.
- Set `taps`: `box_blur` `9`, `outline` `5`, `chromatic_split` `4`, `pixelate` `1`, `dither` `1`. Set `fragment_only = true` on `dither`.
- Rewrite `description`, input `label` and param `description` text that says "texture or screen source", "Image" or "texture space" (section "Contracts touched", decision 19). Every shipped filter currently carries at least one such string (verified by grep).
- Edit manifests as text; never re-save through an engine (`docs/canon/conventions.md`).

**Verification:** Unit wrapper on `4.4`: new test asserts the 5 `taps` values, `fragment_only` only on `dither`, default `1`/`false` on every other entry, and no shipped filter text contains `texture or screen`. Golden test from phase `2` still passes.

**Exit criteria:** Fields load from every manifest; golden unchanged; `git status` shows only the listed files.

**Blockers:** None.

**Wired-by:** phase 4 (`tap_violation` reads `taps` and `fragment_only`).

## Phase 4: Validate taps in GSTStackOps

**Status:** committed (2026-12-09)

**Amendment (owner decision 2026-12-09, delta check):** the reference validators, `initialize_inputs_from_immediate_below` and `remove_layer` refuse only a violation the edit adds. A violation is a (tapping filter, offending layer, rule) triple; an edit is refused when the post-edit set holds a triple the pre-edit set does not. `remove_layer` baseline is the stack with the reference cleared. `tap_violation` keeps its first-violation contract for codegen and reason text; codegen (phase 5) stays whole-stack. Reason: the whole-stack check deadlocks a stack with two violations, names unrelated layers, and clears unrelated references on remove; a manifest `taps`/`fragment_only` change or a `TAP_PRODUCT_CAP` change can make saved stacks violate on open.

**Goal:** Add the closure walk, `TAP_PRODUCT_CAP` and `tap_violation`, and route every `GSTStackOps` reference edit through it.

**Files:**
- `addons/goshade_turbo/model/gst_stack_ops.gd`.
- `tests/test_tap_violation.gd` (new).
- `tests/test_filter_input_refusal.gd` (rewrite source-only and filter-of-filter expectations).
- `tests/test_stack_ops.gd` (`remove_layer` clear cases).

**Implementation:**
- `const TAP_PRODUCT_CAP: int = 16`.
- Closure (P1): from the filter's input target, follow `edges_of` (slots, `warp_x`, `warp_y`, links) recursively. At a nested tapping filter, include it, follow its links, do not follow its input slot (section 1). Apply B1's resolution when made.
- A filter is tapping when its input slot targets a non-source layer (`is_source_layer` false and target non-empty).
- `tap_violation(stack, library) -> {ok, reason}` walks every tapping filter in stack order:
  - closure holds `source/texture` or `source/screen`: refuse.
  - closure holds a filter with `fragment_only`: refuse.
  - product: `product(F) = F.taps * max(product(N))` over every filter `N` in `closure(F)`, `1` when none; a source-input filter in the closure counts its own `taps`. Refuse above `TAP_PRODUCT_CAP`.
- Reason form: `<function> (l<id>) cannot read <function> (l<id>): <rule text>`, e.g. `slope_light (l5) cannot read texture (l2): texture sources cannot be sampled at offsets`.
- `validate_slot_assignment`: drop the `samples_source` source-only refusal; keep the cannot-clear rule; run `tap_violation` on the post-assignment state for every slot, operator slots included. Restore any temporary mutation before returning.
- `validate_param_link`: run `tap_violation` on the post-link state.
- New `validate_warp_assignment(stack, layer_id, axis, target_id, library)`: moves the coord-block, axis and forward-reference checks from `gst_undo.gd` `assign_warp`, then runs `tap_violation`.
- `initialize_inputs_from_immediate_below`: a filter wires the immediate-below layer when that wiring passes `tap_violation`, else leaves the slot empty.
- `remove_layer`: when the below-default reset target fails `tap_violation`, the slot or warp clears to `""` and enters `report`. Replaces the `samples_source` source-only rule.
- Rewrite the `assign_slot`, `validate_slot_assignment`, `initialize_inputs_from_immediate_below` and `remove_layer` doc comments to the new contracts.
- `reorder_layer` unchanged (section 6).

**Verification:** Unit wrapper on `4.4`. `test_tap_violation.gd` covers, with shipped filters:
- `pixelate` over `chromatic_split` over a field generator: allowed (product `4`).
- `chromatic_split` over `chromatic_split`: allowed (`16`). `outline` over `chromatic_split`: refused (`20`). `chromatic_split` over `box_blur`: refused (`36`).
- closure reaching `source/texture` through an operator slot, a warp, and a param link: each refused with the reason form.
- `dither` inside a closure: refused. `dither` as the tapping filter over a generator: allowed.
- `source/image` in a closure: allowed. A filter with a `source/image` input inside a closure: allowed and counted in the product.
- nested walk stop: an outer closure excludes the nested tapping filter's input chain.
- `remove_layer` clears a slot and a warp whose reset target fails, and reports both.
- `initialize_inputs_from_immediate_below` leaves a filter slot empty above `source/texture`'s operator and wires it above a generator.
- Golden test still passes.

**Exit criteria:** All four reference paths in `GSTStackOps` refuse a violating post-state with the reason form; existing filter refusal tests rewritten to the new rule and passing; golden unchanged.

**Blockers:** Phase `1` C2 not triggered (or resolved). B1 resolved: the validation walk is unchanged.

**Wires:** `assign_slot` (live through `gst_undo.gd` `assign_slot`), `validate_param_link` (live through `gst_undo.gd` `set_param_link`), `remove_layer` and `initialize_inputs_from_immediate_below` (live through `gst_undo.gd`).
**Wired-by:** phase 7 (`validate_warp_assignment` from `gst_undo.gd` `assign_warp`); phase 5 (closure function from `GSTCodegen`).

## Phase 5: Emit tap functions in GSTCodegen

**Status:** committed (2026-12-09)

**Goal:** Generate one `gst_tap_l<id>` function per enabled tapping filter, expand tap templates against it, and honor filter `kind_out`, with untapped output unchanged.

**Files:**
- `addons/goshade_turbo/codegen/gst_codegen.gd`.
- `addons/goshade_turbo/codegen/gst_uniform_names.gd` (P3 `tap_function`).
- `addons/goshade_turbo/model/gst_manifest_entry.gd` (`samples_source` doc comment rewritten for tap inputs).
- `tests/test_tap_codegen.gd` (new).
- `tests/test_filter_input_refusal.gd` (codegen error text).
- `sandbox/stacks/tap_box_blur_fbm.tres` (new GPU fixture: `box_blur` over `fbm`).
- `sandbox/stacks/tap_nested.tres` (new GPU fixture: `pixelate` over `chromatic_split` over a warped generator chain holding a `source/image`).

**Implementation:**
- At the start of `generate_result`, run `GSTStackOps.tap_violation`; on failure set `codegen_result.error` naming the filter, same pattern as the unresolved-source error; emit nothing.
- Tap function per enabled tapping filter, in stack order, placed per P4: `vec4 gst_tap_l<id>(vec2 space_coord) {`, the closure's `_layer_body_lines` in stack order, then `return l<in>;` for a color input or `return vec4(vec3(l<in>), l<in>);` for a field input.
- Inside a tap function, a nested tapping filter's template expands inline with `GST_SAMPLE(p)` -> `gst_tap_l<inner>(p)` and `GST_UV` -> `space_coord`. A source-input filter in a closure keeps its `{ }` block.
- `_filter_body_lines`: source input keeps the current mapping; non-source input maps `GST_SAMPLE(p)` -> `gst_tap_l<id>(p)` and `GST_UV` -> `space_coord`. Declare `float l<id>` for `kind_out: 0`, `vec4 l<id>` for `kind_out: 1`.
- `_bypassed_filter_body_lines`: non-source input emits `_converted_local(stack, in, kind_out)`; source input with `kind_out: 0` emits `luma(texture(...))`. No tap function for a bypassed tapping filter.
- Apply B1's resolution for a bypassed nested filter inside a closure.
- `_filter_source_layer`: resolves any input; the unresolved-input error text drops "texture, screen or image source".
- `_stack_needs_luma`: count a bypassed field-out filter with a color or source input.
- Untapped stacks take no new branch that changes emitted text.

**Verification:** Unit wrapper on `4.4`, `4.6.2`, `4.7`. `test_tap_codegen.gd` asserts, compiling every output with `GSTShaderCompile`:
- golden test from phase `2` passes unchanged.
- field input return line `vec4(vec3(l<in>), l<in>)`; color input `l<in>`.
- function order: nested tap function declared before the outer function.
- closure with a scrolled generator emits `TIME` inside the function; a static closure emits no `TIME` anywhere.
- closure with warps, a param link target, and a bypassed operator emits their locals inside the function.
- all three `coord_space` values compile.
- two taps on one closure emit two functions.
- field-out filter (in-test `GSTManifestEntry` with `kind_out: 0`) declares `float`; bypassed with a source input emits `luma` and declares `luma`.
- hand-built violating stack (texture in closure) returns an error naming the filter and empty code.
- solo preview of a closure layer and of the tapping filter compiles.

GPU: `run_render_checks.gd` on `4.4` Compatibility and Forward+ passes for `tap_box_blur_fbm.tres` and `tap_nested.tres` with every existing stack still passing.

**Exit criteria:** Tapped stacks compile and render; every phase-2 fixture still matches byte for byte; no stray `GST_` token in any tap output.

**Blockers:** Phase `2` and phase `4` complete (B1 resolved).

**Wires:** `GSTCodegen.generate_result` (live: preview material sync, export, overwrite check).

## Phase 6: Write header schema 3

**Status:** committed (2026-12-10)

**Goal:** Write `schema: 3` for tapped stacks and accept schemas `1`, `2` and `3`, with untapped headers unchanged.

**Files:**
- `addons/goshade_turbo/io/gst_header.gd`.
- `addons/goshade_turbo/codegen/gst_codegen.gd` (`_header_lines` passes its library).
- `tests/test_header_roundtrip.gd`.
- `tests/test_overwrite_check.gd`.

**Implementation:**
- `SCHEMA_VERSION = 3`; `ACCEPTED_SCHEMAS = [1, 2, 3]`; the refusal message reports `SCHEMA_VERSION`.
- `serialize(stack, library: GSTLibrary = null)` and `header_line(stack, library: GSTLibrary = null)`: write `3` when any filter slot targets a non-source layer, else `2`. Filter detection reads `library` when given, else `layer.manifest`.
- Update the class doc comment's schema description.

**Verification:** Unit wrapper on `4.4`:
- tapped stack header has `"schema":3`; untapped has `"schema":2`.
- export, `GSTExport.reopen`, re-codegen of a tapped stack is byte-equal; `GSTOverwriteCheck` reports `differs = false`.
- schema `4` refusal reads `(expected 3)`.
- `serialize` without a library reads `layer.manifest`.
- golden test passes.

**Exit criteria:** Untapped header lines unchanged; tapped exports round-trip.

**Blockers:** Phase `5` complete.

**Wires:** `GSTCodegen._header_lines` calls `GSTHeader.header_line(stack, library)`.

## Phase 7: Route undo and picker edits through tap validation

**Status:** committed (2026-12-10)

**Amendment (owner decision 2026-12-10, hide dropped-input filters):** `validate_add_below` refuses when the new layer is a filter and `initialize_inputs_from_immediate_below` left its input empty because inheriting the immediate-below layer would add a violation; the reason is that inherited wiring's first new violation. The library tab therefore hides such filters (design section 11: "an operator or filter is hidden"). Reason: the plan's predictor accepted them, and the add left a filter with an empty input that fails codegen. The plain Add button path (`filter_init_empty`) is unchanged.

**Goal:** Make `gst_undo.gd` warp and add-below paths and the `_choice_rows` filter picker use `tap_violation` instead of hardcoded source ids.

**Files:**
- `addons/goshade_turbo/model/gst_stack_ops.gd` (P2 add-below predictor).
- `addons/goshade_turbo/ui/gst_undo.gd`.
- `addons/goshade_turbo/ui/gst_main_panel.gd`.
- `tests/test_tap_edit_paths.gd` (new; headless `GSTUndo` with a standalone `UndoRedo`).
- `tests/gst_editor_ui_picker_smoke.gd` (replace `source_only` and the `color/fill` refusal candidate).
- `docs/dev/EDITOR_SMOKE.md` (evidence).

**Implementation:**
- Predictor (P2): builds a detached copy holding ids, entries, slots, coord warps and links; applies add, reorder to the anchor index, `initialize_inputs_from_immediate_below`, and the anchor slot or warp; returns `tap_violation` on the copy.
- `assign_warp`: call `GSTStackOps.validate_warp_assignment`; remove the local forward-reference check.
- `add_layer_below_and_wire`: replace the `gst_undo.gd:610` check with the predictor; on refusal return its reason with no mutation, no history action and `next_id` unchanged.
- `add_layer_below_and_wire_warp`: same predictor gate.
- `_choice_rows` existing-layer tab, filter input: list a layer when `validate_slot_assignment` accepts it.
- `_choice_rows` library tab, filter input: list an entry when the predictor accepts it. Generators and `source/image` pass by construction (no inputs).
- Operator input, warp and link pickers keep listing every layer below; a refused pick shows its reason through `set_refusal`.

**Verification:**
- Unit wrapper on `4.4`: `test_tap_edit_paths.gd` covers refused add-below (operator inheriting `source/texture` under a filter), refused warp add, refused warp assignment, each with unchanged layer count, `next_id` and history count; accepted adds create one action and undo restores the same instance.
- Editor smoke `ui_picker` on `4.4` and `4.6.2`: filter picker existing tab lists non-source layers that pass and `source/image`; library tab hides an operator whose inherited closure holds `source/texture`; picking that operator through `_on_picker_choice` refuses, keeps the picker open and shows the reason.
- Editor smoke `ui_param_links`, `ui_layer_ops`, `ui_complete` on `4.6.2`: pass unchanged.

**Exit criteria:** No hardcoded `source/texture` / `source/screen` check remains in `gst_undo.gd` or `_choice_rows` (grep); refused edits create no history action.

**Blockers:** Phase `4` complete.

**Wires:** `gst_undo.gd` `assign_warp` calls `validate_warp_assignment`; `add_layer_below_and_wire`, `add_layer_below_and_wire_warp` and `_choice_rows` call the predictor.

## Phase 8: Add fieldops/step

**Status:** committed (2026-12-10)

**Amendment (owner decision 2026-12-10):** `source_math` reads "standard construction" in place of "own construction": the edge-centered `smoothstep` soft step is a common pattern, matching `fieldops/smoothstep` and `fieldops/remap` wording.

**Goal:** Ship `fieldops/step` with its reference stack and roster entry.

**Files:**
- `addons/goshade_turbo/library/fieldops/step.tres` (data).
- `sandbox/stacks/ref_fieldops_step.tres` (data).
- `tests/test_library_index.gd` (`EXPECTED_LIBRARY_IDS`).
- `tests/fixtures/codegen_golden/stacks__ref_fieldops_step.txt` (captured by `tests/capture_codegen_golden.gd`).
- `docs/LIBRARY.md` (regenerated table).

**Implementation:**
- Function `gst_step(float x, float edge, float softness)`; inputs `x`, `edge` (field) with `label` and `description`; param `softness` float `0.0` to `0.5`, default `0.0`.
- Body: `e0 = edge - softness`; return `smoothstep(e0, max(edge + softness, e0 + 0.00001), x)`.
- `source_math` cites GLSL `smoothstep` (Khronos GLSL ES 3.0 section 8.3) and states own construction with author and date.

**Verification:** Unit wrapper on `4.4`: roster test passes; combination tests cover `step` with every generator; an in-test check at `softness = 0` compiles. `run_render_checks.gd` on `4.4` Compatibility passes for `ref_fieldops_step.tres`.

**Exit criteria:** Entry listed by the picker (library scan), roster table regenerated, golden updated with the new reference stack only.

**Blockers:** None beyond phase `2`.

**Wires:** `GSTLibrary.scan` indexes it; picker lists it.

## Phase 9: Add color/ramp_texture, ramp presets and texture defaults

**Status:** committed (2026-12-11, `f5c186a`)

**Amendment (owner decision 2026-12-10):** `clouds_day` colors are sampled from the final palette tile of the reference image by yolwoocle: `#50cfef`, `#50bfdf`, `#9fefef`, `#dfffef`. Phase 12 adds yolwoocle to README Attribution. `tests/test_combinations.gd` joins the file list (`EXPECTED_COLOR_ENTRY_IDS`).

**Amendment (owner decision 2026-12-11):** `clouds_day` colors replaced by `#6EA8E0`, `#A3C8EE`, `#CBD5E8`, `#FFFAF0` at offsets `0`, `0.4`, `0.55`, `0.75`. No sampled color ships. README Attribution credits yolwoocle for the `clouds` layer structure instead of the palette.

**Amendment (phase 9 review fix, 2026-12-11):** `addons/goshade_turbo/model/gst_layer.gd` joins the file list: `_get` returns `params.get(name)` for a texture param, so an absent key (a missing user ramp on reopen) reads as null in the inspector, matching the preview and the header (B2 option a: the default is written at add time).

**Goal:** Ship `color/ramp_texture`, 5 `GradientTexture1D` presets, and texture param `default` support so a new layer renders bands with no setup.

**Files:**
- `addons/goshade_turbo/model/gst_manifest_entry.gd` (`param_default` loads an optional `res://` `default` on a texture param).
- `addons/goshade_turbo/ui/gst_undo.gd` (B2 option a).
- `addons/goshade_turbo/library/color/ramp_texture.tres` (data).
- `addons/goshade_turbo/ramps/clouds_day.tres`, `sunset.tres`, `fire.tres`, `toon_gray.tres`, `night.tres` (assets).
- `sandbox/stacks/ref_color_ramp_texture.tres` (data).
- `tests/test_ramp_texture.gd` (new).
- `tests/test_library_index.gd`.
- `tests/fixtures/codegen_golden/stacks__ref_color_ramp_texture.txt` (captured).
- `docs/LIBRARY.md` (regenerated table).

**Implementation:**
- Function `ramp_texture(float t, sampler2D ramp)` per section 10 and the phase-1 probe A text; on C1 apply the addendum instead.
- Param `ramp`: `type: texture`, `default: "res://addons/goshade_turbo/ramps/clouds_day.tres"`, `label`, `description`.
- `param_default`: texture param with a `default` key returns the loaded `Texture2D`, guarded by `ResourceLoader.exists` so a missing file prints no `ERROR:` line; no key returns `null` (`source/image` unchanged).
- Presets: constant interpolation; `clouds_day` 4 bands (sky, background cloud, shade, lit), `toon_gray` 3 bands; `sunset`, `fire`, `night` band counts at implementer choice. Initial colors set by the implementer, approved by the owner at exit.
- Apply B2's resolution in the named file.
- `gst_randomize.gd` unchanged (keeps skipping texture params).

**Verification:**
- Unit wrapper on `4.4`, `4.6.2`, `4.7`: `test_ramp_texture.gd` covers compile alone, compile inside a tap closure, `param_default` returning the preset, `null` for `source/image`, header round-trip of the preset path, a missing preset path listed in `missing_textures`, and the B2 behavior (preset bound or written on a new layer).
- `run_render_checks.gd` on `4.4` Compatibility and Forward+ with `-- --write-screenshots`: `ref_color_ramp_texture.tres` passes; screenshot shows hard bands.
- Owner reviews preset screenshots (one reference render per preset) and approves colors; record approval in `docs/dev/EDITOR_SMOKE.md`.
- Editor smoke `ui_texture_param` and `ui_texture_property` on `4.6.2` pass unchanged.

**Exit criteria:** New `ramp_texture` layer added through the panel renders `clouds_day` bands in the preview with no setup; presets approved; `git status` after a `4.7` import shows no churn in `ramps/`.

**Blockers:** C1 if triggered (B2 resolved, option a).

**Wires:** `GSTLibrary.scan` indexes the entry; the B2 file consumes `param_default`.

## Phase 10: Add filter/slope_light

**Status:** committed (2026-12-11, `240e9a6`)

**Amendment (owner decisions 2026-12-11):** `tests/test_combinations.gd`, `tests/test_codegen_color.gd` and `tests/test_filter_input_refusal.gd` join the file list: the filter roster grows from `5` to `6` and `slope_light` is the first `kind_out: 0` filter, so filter test layers take their kind from the manifest. `source_math` says "standard construction" in place of the own-construction clause.

**Amendment (owner decision 2026-12-11, tuning gate):** `strength` default `0.03`, max `0.3` (was `0.1`, `1.0`). `radius` and `angle` as planned.

**Goal:** Ship `filter/slope_light` as the first field-out filter, with defaults tuned against the preview.

**Files:**
- `addons/goshade_turbo/library/filter/slope_light.tres` (data).
- `sandbox/stacks/ref_filter_slope_light.tres` (data: `fbm` at scale `4` under `slope_light`).
- `tests/test_slope_light.gd` (new).
- `tests/test_library_index.gd`.
- `docs/LIBRARY.md` (regenerated table).

**Implementation:**
- `samples_source: true`, `kind_out: 0`, `taps: 4`, one input `source` kind `1`, `fragment_only: false`.
- Template per section 8: four `GST_SAMPLE` reads at `GST_UV +/- vec2(radius, 0)` and `+/- vec2(0, radius)`, height `dot(.rgb, vec3(0.299, 0.587, 0.114))` inline, slope divided by `2.0 * radius` with the divisor guarded above zero (`docs/canon/library.md`), output `clamp(0.5 - dot(slope, vec2(cos(angle), sin(angle))) * strength, 0.0, 1.0)` assigned to `GST_OUT`.
- Params `radius` `0.001` to `0.1` default `0.01`; `angle` `-3.1416` to `3.1416` default `-2.356`; `strength` `0.0` to `1.0` default `0.1`. All float, all linkable.
- `source_math` cites central-difference gradient and states own construction with author and date.

**Verification:**
- Unit wrapper on `4.4`: `test_slope_light.gd` covers compile over a field generator, over a color generator, over `source/texture` (source path, `float` local), bypassed with a source input (emits `luma`), and the section 5 products: `pixelate` over `slope_light` allowed (`4`), `slope_light` over `chromatic_split` allowed (`16`), `outline` over `slope_light` refused (`20`), `box_blur` over `slope_light` refused (`36`).
- `run_render_checks.gd` on `4.4` Compatibility with `-- --write-screenshots`: reference stack passes.
- Tuning: render `ref_filter_slope_light.tres` at the default values and at each range end; owner approves defaults and ranges; record final values and approval in `docs/dev/EDITOR_SMOKE.md`.

**Exit criteria:** Flat input renders `0.5`; reference render shows light and shadow sides; defaults approved by the owner.

**Blockers:** Phases `5` and `7` complete.

**Wires:** `GSTLibrary.scan` indexes it; the filter picker lists it.

## Phase 11: Add the clouds recipe and the cap fixture

**Status:** committed (2026-12-11, `3f51330`)

**Amendment (owner decision 2026-12-11):** `tests/test_randomize_range.gd` joins the file list: an entry whose params are all texture params gets no randomize entry (condition `params.all(GSTManifestEntry.is_texture_param)`), since `GSTRandomize` skips texture params.

**Goal:** Ship `addons/goshade_turbo/recipes/clouds.tres`, the product-16 fixture, and the two frame-time checks as manual exit items.

**Files:**
- `addons/goshade_turbo/recipes/clouds.tres` (data; reads `res://addons/goshade_turbo/ramps/clouds_day.tres`).
- `sandbox/stacks/tap_product_16.tres` (data: `slope_light` over `chromatic_split` over the P7 chain).
- `sandbox/field_taps/frame_time_probe.gd` (new; disables vsync, prints average frame time over a fixed window).
- `sandbox/field_taps/clouds_scene.tscn` (new; exported `clouds` shader on a `ColorRect`, ramp uniform bound to `clouds_day.tres`).
- `sandbox/field_taps/tap_product_16_scene.tscn` (new; same for the fixture).
- `sandbox/field_taps/clouds.gdshader`, `sandbox/field_taps/tap_product_16.gdshader` (exported through `GSTExport.write`).
- `tests/test_recipe_roundtrip.gd` (`RECIPE_NAMES` adds `clouds`).
- `docs/dev/RUNTIME_VERIFICATION_QUEUE.md`.

**Implementation:**
- Recipe chain per section 10: foreground chain through `slope_light`, background chain without, combined, mapped through `ramp_texture`. Shipped entries plus the three new ones only. No attribution line (owner decision).
- Apply B3's resolution for the recipe description.
- Exported shaders do not carry the ramp default; the scenes bind the sampler by hand, same as `source/image` exports.
- Two Active checks in `RUNTIME_VERIFICATION_QUEUE.md`:
  - clouds frame time in the GoShade preview and in `clouds_scene.tscn` on the owner's machine.
  - product-16 frame time measured the same way.
  - Each records GPU model, preview viewport size, exported scene resolution, and frame time. Pass: `>= 60` fps (`<= 16.7 ms`). Below that: the section 9 revisit trigger opens a cost-readout design round.
- `run_render_checks.gd -- --write-screenshots` writes `sandbox/screenshots/clouds.png` for both `sandbox/stacks/clouds.tres` and the recipe; the later one overwrites. Read the recipe screenshot from a run with the recipe path only, or compare before/after timestamps.

**Verification:**
- Unit wrapper on `4.4`: `test_recipe_roundtrip.gd` save/load, export/reopen/re-codegen byte-equal and stored-range checks pass for `clouds`; `test_randomize_range.gd` passes.
- `run_render_checks.gd` on `4.4` Compatibility and Forward+: recipe and fixture pass.
- Owner opens the recipe in the panel and approves it as the acceptance demo.
- Frame-time checks: manual, logged in the queue with the recorded values.

**Exit criteria:** Recipe lists under Recipes and renders; both frame-time results recorded in `docs/dev/RUNTIME_VERIFICATION_QUEUE.md`. A sub-60 fps result does not fail the phase; it activates the revisit trigger.

**Blockers:** Phases `8`, `9`, `10` complete.

**Wires:** `gst_main_panel.gd` `_recipe_rows` lists every `.tres` in `RECIPES_DIR`.

## Phase 12: Update user docs and canon

**Status:** committed (2026-12-11, `b0ba0c9`)

**Amendment (owner decision 2026-12-11):** five files join the file list. `docs/TESTING.md` and `docs/canon/testing.md` (audit doc flags, phase 1). `docs/canon/conventions.md` (audit doc flag, phase 9). `addons/goshade_turbo/ui/gst_material_sync.gd` (comment only, audit item, phase 9; behavior unchanged, consistent with the Cross-cutting line that `GSTMaterialSync` does not change). `docs/dev/CURRENTNESS_AUDIT.md` (ticks).

**Goal:** Record the tap contracts in user docs, design history and canon.

**Files:**
- `docs/USAGE.md` (new `## Filters` one-line section; Bypass step 2; ramp preset Save As note).
- `docs/LIBRARY.md` (intro sentence on filter inputs).
- `docs/dev/DESIGN.md` (decision 21, Codegen rules filter bullet, Manifest entry `samples_source` comment, Expansions bullet: each marked superseded for non-source inputs by `FIELD_TAPS_reviewed.md`).
- `docs/canon/codegen.md` (Sources and filters: tap functions, `GST_UV` in taps, tap function name).
- `docs/canon/stack-model.md` (filter bullets: tap inputs, nesting cap, `fragment_only`).
- `docs/canon/glossary.md` (`filter`; new `tap`, `closure`).
- `docs/canon/editor-ui.md` (line 33 source-only picker rule).
- `docs/canon/library.md` (`taps`, `fragment_only`, texture `default`).
- `docs/canon/INDEX.md` (source ref `FIELD_TAPS s<n>`; recorded supersede of `DESIGN.md d21`).
- `docs/dev/IDEAS.md` (park "duplicate with dependencies").
- `README.md`, `addons/goshade_turbo/README.md` (per B4).

**Implementation:**
- Follow `docs/canon/conventions.md` docs rules: no AI tool attributions in design or log docs; technical register; README rules from the user profile.
- USAGE `## Filters`: one line, a filter re-runs every layer it reads once per tap (section 9).
- USAGE Bypass step 2: a filter emits its input unchanged, converted to its output kind.
- USAGE ramp note: Save As a copy under the project before editing a preset; a plugin update overwrites `addons/goshade_turbo/ramps/`.
- Header schema rule in `docs/canon/codegen.md:42` and `docs/canon/glossary.md:29` (`schema`): `3` when a tapping filter exists, else `2`; `SCHEMA_VERSION` is the highest written (phase 6 review).

**Verification:** `git grep -n "source only\|source-only\|texture or screen source\|Filter-of-filter is refused" docs/ addons/goshade_turbo/*.md README.md` returns no line describing current behavior; each file in the list changed. Reviewer reads each changed section against the design section it cites.

**Exit criteria:** No canon or user doc states the source-only filter rule as current.

**Blockers:** Phases `3` to `11` complete.

## Phase 13: Verify across supported versions

**Status:** committed (2026-12-12)

**Amendment (owner decision 2026-12-11):** `tests/gst_editor_ui_actions_smoke.gd` joins the file list. Its `illegal_filter_default` and `refusal_atomic` checks asserted the source-only filter rule replaced in phases `4` and `7`; they migrate to the field-taps rule (test-only). `unknown_slot_atomic` failed only through `refusal_atomic` and is unchanged.

**Goal:** Run the full unit, render, motion and editor smoke matrix on `4.4`, `4.6.2` and `4.7`.

**Files:**
- `docs/dev/EDITOR_SMOKE.md` (evidence).
- Production defects found here return to their owning phase and are reviewed against that phase's contract.

**Verification:**
- Unit wrapper on all `3` engines: `0` failures; method count recorded against the phase `1` baseline.
- Render checks on Compatibility and Forward+ on all `3` engines: every stack passes, count recorded.
- Recipe motion checks on Compatibility on all `3` engines.
- Tap probe render (`tests/run_tap_probe_render.gd`) on Compatibility and Forward+ on all `3` engines.
- Editor smoke on `4.6.2`: `4`, `5`, `6`, `7`, `8`, `ui_picker`, `ui_param_links`, `ui_layer_ops`, `ui_texture_param`, `ui_texture_property`, `ui_complete`, `ui_actions`, `ui_labels`. On `4.4`: `ui_picker`.
- After the `4.7` runs: `project.godot` `config/features` reset to `"4.4"`; `git status` shows no manifest or ramp churn.

**Exit criteria:** Every listed run passes or carries a recorded, owner-accepted exception; the two frame-time checks sit in `docs/dev/RUNTIME_VERIFICATION_QUEUE.md`.

**Blockers:** Phases `1` to `12` complete.

## Cross-cutting concerns

### Codegen byte identity for untapped stacks

- What changes: `gst_codegen.gd` (phases `5`, `6`), `gst_uniform_names.gd` (phase `5`).
- Affects: `GSTOverwriteCheck` on every existing export (decision 23 pattern), `GSTExport.reopen` hand-edit warning, every golden-text test.
- Ordering: phase `2` captures fixtures before phase `3`; phases `3` to `13` each rerun the golden test.
- `GSTUniformNames` existing names stay frozen (`docs/canon/codegen.md`); phase `5` only adds `tap_function`.
- Rollback: reverting phases `5` and `6` restores untapped output; tapped `.tres` stacks then hit the codegen unresolved-source error.

### Header schema (on-the-wire format)

- What changes: `GSTHeader.SCHEMA_VERSION` `2` -> `3`, `ACCEPTED_SCHEMAS` `[1, 2]` -> `[1, 2, 3]`, conditional write (phase `6`).
- Affects: every exported `.gdshader` with a tap, `GSTExport.reopen`, `GSTOverwriteCheck`, v0.2 installs (refuse schema `3` with `unknown stack header schema`).
- Untapped stacks keep schema `2`; their headers stay byte-identical.
- `.tres` stacks carry no schema (owner decision, section 7): a tapped `.tres` opened in v0.2 hits the codegen error or the unresolved-entry refusal.
- Rollback: a reverted build refuses schema-3 exports; re-export from the `.tres` after removing taps.

### Manifest schema and library data

- What changes: `GSTManifestEntry` exports `taps`, `fragment_only` (phase `3`); texture param `default` key (phase `9`); `kind_out` read for filters (phase `5`).
- Affects: every manifest load, `print_roster.gd`, `test_library_index.gd`, the picker's kind signature text.
- Manifests are load-only; edit as text, never re-save through an engine; check `git status` after `4.7` runs.
- New entries: `fieldops/step` (phase `8`), `color/ramp_texture` (phase `9`), `filter/slope_light` (phase `10`). `docs/LIBRARY.md` table regenerated in each.
- Rollback: absent fields read their defaults, so a reverted `gst_manifest_entry.gd` with new manifests still loads; the three new entries must be removed with it.

### Public API and contract changes

- `GSTStackOps.validate_slot_assignment`: accepts non-source filter targets that pass `tap_violation`; refuses operator-slot edits that break a closure (phase `4`).
- New `GSTStackOps`: `TAP_PRODUCT_CAP`, `tap_violation`, `validate_warp_assignment`, closure function (P1), add-below predictor (P2).
- `GSTStackOps.initialize_inputs_from_immediate_below` and `remove_layer`: source-only rules replaced by `tap_violation` (phase `4`).
- `GSTHeader.serialize` / `header_line`: optional `library` argument (phase `6`); existing callers compile unchanged.
- `GSTCodegen`: new error text for tap violations and the unresolved-input error (phase `5`); filter locals typed by `kind_out`.
- `gst_undo.gd`: `assign_warp`, `add_layer_below_and_wire`, `add_layer_below_and_wire_warp` refusal reasons change (phase `7`).
- `_choice_rows`: filter-input rows change from two source ids to every passing layer and entry (phase `7`); `tests/gst_editor_ui_picker_smoke.gd` migrates in the same phase.
- Existing tests asserting the old rules migrate in the phase that changes the rule: `test_filter_input_refusal.gd` (phases `4`, `5`), `test_stack_ops.gd` (phase `4`), `test_header_roundtrip.gd` and `test_overwrite_check.gd` (phase `6`).
- `DESIGN.md` decision 21 and the canon filter rules are superseded for non-source inputs (phase `12`).

### Shared editor state

- `GSTUndo` keeps mutation-first `commit_action(false)`; refused edits register no action and leave `next_id` unchanged (phase `7`).
- The add-below predictor works on a detached copy; it never mutates the document's live stack (P2).
- `GSTMaterialSync` does not change (B2 option a).

### Assets, generated files and release configuration

- New folder `addons/goshade_turbo/ramps/` ships in the addon archive (`5eef235`: archive holds only the addons folder). Bundled recipe count `13` -> `14`.
- `_recipe_rows` lists only `.tres` directly in `RECIPES_DIR`, so presets outside it never list as recipes (section 10).
- New test scripts get Godot-generated `.gd.uid` companions; commit them, never hand-edit.
- New `.tres` assets get a `uid` on first import; check for import churn after `4.4` and `4.7` imports.
- `project.godot` `config/features` stays `"4.4"`; minimum engine stays `4.4`, no API newer than `4.4`.
- No CI change: `.github/workflows/tests.yml` runs the unit wrapper on `4.4.1`, `4.6.2`, `4.7`, which picks up the new `tests/test_*.gd` files.
- No plugin version bump, release or deploy is planned.
