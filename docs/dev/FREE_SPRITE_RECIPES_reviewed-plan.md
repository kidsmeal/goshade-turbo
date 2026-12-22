# Free sprite recipes - Implementation Plan

Source design: `docs/dev/FREE_SPRITE_RECIPES_reviewed.md`
Conventions read: supplied user instructions; `docs/canon/INDEX.md`, `conventions.md`, `library.md`, `codegen.md`, `testing.md`; `docs/TESTING.md`.

## Summary

Build and verify Disintegrate before starting Sprite Glow. Six phases separate each recipe's resources, pixel verification and editor integration.

Source files per phase, excluding tests, generated companions, data/assets and documentation: phase 1: `0`; phase 2: `0`; phase 3: `0`; phase 4: `1`; phase 5: `0`; phase 6: `0`. Manifest shader bodies are data files but each resource phase contains only one new filter implementation.

## Blockers / Open Questions

- No unresolved design decision prevents phase 1.
- Installed engine versions and GPU availability were not verified during planning. Missing engines or GPU sessions block their required acceptance checks; record gaps explicitly, never report an unrun check as passed.
- GPU acceptance requires the independent reference comparisons and Glow performance threshold below. Existing export tolerance `0.02` does not satisfy this design's `1/255` threshold.

## Confirmed integration points

- `GSTLibrary.scan()` indexes manifests; `tests/test_library_index.gd` maintains explicit expected ids.
- `gst_main_panel.gd::_refresh_recipe_buttons` derives titles from basenames; existing recipe button accessors support editor smoke without new production accessors.
- `GSTUndo._write_unit_default` selects `texel` when the template contains `GST_TEXEL`.
- `GSTAnimation.defaults` supplies Manual amount `1` and noncyclic Time pulse with speed `0.5`.
- `GSTStackOps.TAP_PRODUCT_CAP` is `16`; existing refusal reason is `product_cap`.
- `tests/test_recipe_roundtrip.gd` uses an explicit recipe list; golden scope automatically discovers all recipes and `ref_*` stacks.
- `tests/run_export_render_checks.gd` exercises exported plain sprites without preview helpers. Its existing comparison tolerance remains unchanged.
- `tests/gst_editor_smoke.gd` dispatches editor scenarios; extend it for each new recipe scenario.
- `library/generative/hash.tres` has the required Hoskins attribution but different hash constants from the approved study.

## Verification commands

- Import with isolated `APPDATA` and `LOCALAPPDATA`: `godot --headless --path . --import`.
- Full unit/codegen suite: `godot --headless --path . -s res://tests/run_codegen_tests.gd`.
- Golden capture: `godot --headless --path . -s res://tests/capture_codegen_golden.gd`; accept only the new fixtures, with existing fixtures byte-identical.
- Roster generation: `godot --headless --path . -s res://tests/print_roster.gd`; update the table and citations in `docs/LIBRARY.md`.
- Existing GPU regressions: `godot --path . --rendering-method gl_compatibility -s res://tests/run_render_checks.gd` and `godot --path . --rendering-method gl_compatibility -s res://tests/run_export_render_checks.gd`.
- New independent GPU checks: `godot --path . --rendering-method gl_compatibility -s res://tests/run_free_sprite_render_checks.gd -- --recipe disintegrate`.
- Glow pixels and benchmark together: `godot --path . --rendering-method gl_compatibility --disable-vsync --resolution 320x200 -s res://tests/run_free_sprite_render_checks.gd -- --recipe sprite_glow`.
- Editor: set `GST_EDITOR_SMOKE` to `free_sprite_disintegrate` or `free_sprite_glow`, then `godot --editor --path .`.
- Repeat full headless suite on `4.4`, `4.6.2`, `4.7`; repeat GPU checks with `gl_compatibility`, `mobile`, `forward_plus` on available hardware. Record engine build, driver, GPU and gaps.

## Phase 1: Disintegrate resources and contracts

**Status:** committed

**Goal:** Ship the Disintegrate manifest and Manual-bound recipe through existing GST contracts.

**Files:**
- `tests/test_codegen_color.gd`, `tests/test_combinations.gd`, `tests/test_filter_input_refusal.gd`
- Create `addons/goshade_turbo/library/filter/disintegrate.tres`.
- Create `addons/goshade_turbo/recipes/disintegrate.tres`.
- Create `sandbox/stacks/ref_filter_disintegrate.tres`.
- Create `tests/test_free_sprite_disintegrate.gd`.
- Modify `tests/test_library_index.gd`, `tests/test_recipe_roundtrip.gd`.
- Create `tests/fixtures/codegen_golden/recipes__disintegrate.txt`, `tests/fixtures/codegen_golden/stacks__ref_filter_disintegrate.txt`.
- Modify `docs/LIBRARY.md`, `README.md`, `addons/goshade_turbo/README.md`.

**Implementation:**
- Follow reviewed ranges, ids, direct source binding, identity UV and `color_alpha` output exactly.
- Preserve study constants, cubic noise, directional motion, group selection and coverage; inline scoped math with bounded loops, no hash dependency or clock.
- Branch before gathering: endpoint reads `1` and `0`; interior at most `24`; declare `taps = 24` and omit `GST_TEXEL`.
- Copy exact hash attribution fields and add the new id beside hash in both README credit lines.

**Verification:**
- Write new tests first for defaults, Manual identity mapping, token expansion, endpoint structure, no clock, attribution in export and generated shader compilation.
- Test generated filter-containing input refusal with `product_cap` and legal filter-free generated input.
- Run full headless suite, including updated roster, roundtrip and golden coverage; capture only new golden changes.

**Exit criteria:** New recipe loads, saves, exports and recovers from header byte-exactly; previous goldens remain unchanged.

**Blockers:** None.

**Wires:** Existing library scan and basename recipe picker discover the new resources.

## Phase 2: Disintegrate independent pixel proof

**Status:** committed

**Goal:** Prove Disintegrate preview and standalone export match the approved shader.

**Files:**
- `docs/dev/FREE_SPRITE_RECIPES_reviewed.md`
- Create `tests/fixtures/free_sprite/disintegrate_reference.gdshader`.
- Create `tests/run_free_sprite_render_checks.gd`.
- Modify `docs/TESTING.md`, `docs/dev/SHADER_PARAMETERS.md`.

**Implementation:**
- Copy the appendix shader as the independent fixture; do not derive it from GST code.
- Generate synthetic padded non-square textures containing dark, bright and fractional-alpha pixels in the runner.
- Render GST preview, exported plain Sprite2D material without helper, and fixture with nearest filtering, white modulate, equal color space and blend-disabled straight RGBA captures.
- Apply capture-only blend settings equally to all paths without modifying production shader semantics.

**Verification:**
- Run the new Disintegrate GPU command and existing render/export runners.
- Compare all `97` progress values `k/96` over a `4 s`, `24 fps` ramp and reverse with per-channel error at most `1/255`.
- Require exact equality between forward/reverse frames at equal progress, including endpoints.
- Repeat with spread and grain minimum/maximum combinations and empty source; prove exported Manual uniform overrides drive the same frames.

**Exit criteria:** Independent comparisons pass on available renderers; record exact results and unavailable combinations.

**Blockers:** GPU/display availability; failed comparisons block phase 3.

## Phase 3: Disintegrate editor and usage proof

**Status:** committed

**Goal:** Verify Disintegrate's complete editor workflow before beginning Glow.

**Files:**
- `docs/canon/testing.md`
- Create `tests/gst_editor_free_sprite_disintegrate_smoke.gd`.
- Modify `tests/gst_editor_smoke.gd`.
- Modify `docs/USAGE.md`, `docs/TESTING.md`, `docs/dev/EDITOR_SMOKE.md`.

**Verification:**
- Run new editor selector: one Disintegrate button, retained Dissolve button, independent editable recipe copy, spread/grain edits and Manual preview scrubbing.
- Save/reopen the edited stack, export, recover from header and verify values/binding persist.
- Verify uniform `gst_anim_input_l1_progress` drives standalone material endpoints and intermediate progress without helper.
- Run full headless suite on all three required versions; record exact builds and missing coverage.

**Exit criteria:** Editor smoke passes; usage explains input `0..1`, reverse playback and Manual slider. Append evidence to editor smoke log.

**Blockers:** Missing engine/editor sessions block the affected checks; unresolved Disintegrate failures block phase 4.

**Wires:** Editor smoke dispatcher invokes the new Disintegrate scenario.

## Phase 4: Sprite Glow resources and unit contracts

**Status:** committed

**Goal:** Ship Sprite Glow with the approved controls and existing texel/animation behavior.

**Files:**
- `tests/test_codegen_color.gd`, `tests/test_combinations.gd`, `tests/test_filter_input_refusal.gd`
- Create `addons/goshade_turbo/library/filter/sprite_glow.tres`.
- Create `addons/goshade_turbo/recipes/sprite_glow.tres`.
- Create `sandbox/stacks/ref_filter_sprite_glow.tres`.
- Modify `addons/goshade_turbo/model/gst_layer.gd` (unit comment only).
- Create `tests/test_free_sprite_glow.gd`.
- Modify `tests/test_library_index.gd`, `tests/test_recipe_roundtrip.gd`.
- Create `tests/fixtures/codegen_golden/recipes__sprite_glow.txt`, `tests/fixtures/codegen_golden/stacks__ref_filter_sprite_glow.txt`.
- Modify `docs/LIBRARY.md`.

**Implementation:**
- Use reviewed manifest values, ship B and Time pulse binding exactly; source layer `0`, filter layer `1`, direct source input, identity UV, `color_alpha`.
- Implement reviewed radius expression and fixed `128`-cell UV fallback exactly; preserve loaded UV values without conversion.
- Declare `122` taps; skip gather for opaque base and skip zero-contribution cells before sampling using both reviewed distance tests.
- Preserve partial coverage and behind-source composition; change five to six in unit comment.

**Verification:**
- Tests first: ranges/defaults including RGBA, Time defaults, frozen pulse expression, texel creation, loaded UV serialization/header recovery and shader compilation in both units.
- Test `product_cap` refusal for filter-containing generated inputs and acceptance of filter-free generated inputs.
- Run full headless suite; capture only new goldens; old Glow, Dissolve and all previous outputs remain byte-identical.

**Exit criteria:** Recipe compiles and roundtrips; unit/range/animation and tap policy tests pass.

**Blockers:** Phase 3 acceptance.

**Wires:** Existing library scan, recipe picker and Animate controls consume the resources.

## Phase 5: Sprite Glow independent render and performance proof

**Status:** committed

**Goal:** Verify Glow pixels and measured performance against the approved reference.

**Files:**
- `addons/goshade_turbo/library/filter/sprite_glow.tres`, `tests/fixtures/codegen_golden/recipes__sprite_glow.txt`, `tests/fixtures/codegen_golden/stacks__ref_filter_sprite_glow.txt`, `tests/test_free_sprite_glow.gd`
- Create `tests/fixtures/free_sprite/glow_reference.gdshader`.
- Modify `tests/run_free_sprite_render_checks.gd`.
- Modify `docs/TESTING.md`, `docs/dev/SHADER_PARAMETERS.md`.

**Verification:**
- Copy appendix reference unchanged except replacing `TIME` with a frozen-time uniform; freeze GST with `gst_anim_time`.
- Reuse phase 2 capture controls and independently compare preview and export against reference within `1/255` per channel.
- Cover A/B/C, times `0`, `0.5`, `1` (levels `0`, `0.5`, `1`), radius extremes, zero-depth static behavior, opaque interiors, fractional alpha, empty sources and clipped edges.
- Cover texel and loaded UV paths. For UV comparison adapt only reference sampling grid/radius to the specified `128` normalized cells; retain the unoptimized reference equations and log this adaptation separately.
- Benchmark optimized GST versus unoptimized reference under identical texture, viewport, renderer and animation load: `120` warmup frames then `600` measured frames, `3` runs each.
- Report frame times, aggregation, hardware and skipped-sample counts; distinguish counted samples from GPU measurements.
- Require GST median frame time no greater than reference median across the measured runs; investigate any regression before acceptance.

**Exit criteria:** Pixel checks and performance threshold pass; exact engine/renderer combinations and gaps recorded.

**Blockers:** GPU/display availability or failed pixel/performance threshold.

## Phase 6: Sprite Glow editor and final regression proof

**Status:** committed

**Goal:** Verify the Sprite Glow workflow and document both recipes' final acceptance matrix.

**Files:**
- `docs/canon/testing.md`
- Create `tests/gst_editor_free_sprite_glow_smoke.gd`.
- Modify `tests/gst_editor_smoke.gd`.
- Modify `docs/USAGE.md`, `docs/TESTING.md`, `docs/dev/EDITOR_SMOKE.md`, `docs/dev/SHADER_PARAMETERS.md`.

**Verification:**
- Run Glow editor selector: exactly one each of Glow, Dissolve, Disintegrate and Sprite Glow; verify all Glow controls, Animate frequency, save/reopen, export and header recovery.
- Run full headless suite on `4.4`, `4.6.2`, `4.7`; run both recipe pixel checks and existing GPU regression commands across available Compatibility, Mobile and Forward+ combinations.
- Inspect repository diff after engine runs: no manifest rewrite, no old golden changes, project feature remains `4.4`.
- Document A/B/C settings; transparent padding of `5` source pixels or UV radius per dimension; clipping at texture rectangle; non-square UV cells; `122`-read cost over generated inputs.

**Exit criteria:** Editor workflow passes; full required headless matrix passes; available GPU matrix and benchmark pass. Explicitly list missing hardware combinations rather than claiming full coverage.

**Blockers:** Phase 5 performance acceptance and any missing required headless engine.

**Wires:** Editor smoke dispatcher invokes the new Glow scenario.

## Cross-cutting concerns

- Public catalog: phases 1 and 4 add manifest ids and recipe basenames. Existing recipe paths and behavior remain unchanged. Rollback removes new resources and their tests/docs only; saved stacks using new ids require those resources.
- Public uniforms: phase 1 uses existing Manual naming `gst_anim_input_l1_progress`; phase 4 uses existing Time settings and `gst_anim_time`. No generator semantic or uniform naming change.
- Serialization: existing animated schema handles both recipes. No migration, schema increment or body revision change. Loaded UV values remain unconverted; rollback does not rewrite saved stacks.
- Tap policy: preserve cap `16` and existing `product_cap` behavior in both resource phases. High declared taps do not prohibit direct source or filter-free generated inputs.
- Global state/base classes: no singleton or shared runtime state additions. Only the documented `gst_layer.gd` comment changes; no model behavior changes.
- Generated companions: engine creates new `.gd.uid` files; never hand-edit them. Capture new golden fixtures during phases 1 and 4 without accepting existing-output churn.
- Attribution/catalog documentation: phase 1 carries Hoskins attribution into manifest/export and both README credit lines. Regenerate library table for each new manifest and retain math citations.
- Build/release: no dependency, deployment, release configuration or archive changes. Preserve `project.godot` feature `4.4`; use isolated test user directories. Commit, push and deploy remain owner-gated.
- Verification evidence: unavailable engines/hardware remain gaps; prototype or existing-recipe evidence cannot establish acceptance of the new recipes. Shared render runner additions in phase 5 must preserve phase 2 checks.
