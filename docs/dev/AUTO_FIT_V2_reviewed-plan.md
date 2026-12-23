# Auto Fit v2 - Implementation Plan
Source design: `docs/dev/AUTO_FIT_V2_reviewed.md`
Conventions read: `.claude/CLAUDE.md`, `docs/canon/INDEX.md`, `docs/canon/conventions.md`, `docs/canon/codegen.md`, `docs/canon/editor-ui.md`, `docs/canon/testing.md`, `docs/TESTING.md`.
Prior plan: `docs/dev/AUTO_FIT_reviewed-plan.md`, reference only; its schema and preview instructions are superseded.

## Summary
Implement Auto Fit in nine dependency-ordered phases. Production work starts only after the minimum-engine renderer proof passes.

Source files per phase: phase 1: `0`, phase 2: `6`, phase 3: `1`, phase 4: `2`, phase 5: `4`, phase 6: `3`, phase 7: `2`, phase 8: `0`, phase 9: `0`. Tests, generated companions, recipe data, shader fixtures and documentation are excluded.

## Verification commands and evidence
- Import new classes with `godot --headless --path . --import` before script tests.
- Run units with `godot --headless --path . -s res://tests/run_codegen_tests.gd`; discovery includes new `test_*.gd` files automatically.
- Run GPU scripts with `godot --path . --rendering-method gl_compatibility -s res://tests/<runner>.gd`; repeat with `mobile` and `forward_plus` where specified.
- Run editor selectors by setting `GST_EDITOR_SMOKE` and launching `godot --editor --path .`; restore the environment afterward.
- For Windows Godot `4.7` Forward+ verification of `free_sprite_disintegrate` and `ui_animation_export`, add `--accessibility-driver dummy` to the isolated process only. Require three fresh runs per selector with `fail=0` and exit `0`. Record default-driver crashes separately against pre-Auto Fit `38f866c`; see `docs/dev/EDITOR_SMOKE.md`.
- Use isolated `APPDATA` and `LOCALAPPDATA` and disposable project copies for every engine/editor run. Preserve the user's project metadata, scenes, recovery state and running editor.
- Record actual engine version, renderer/backend, command, exit status and failed assertions. Missing engines or GPU support block the relevant exit criteria.
- Require unit exit `0` without `SCRIPT ERROR`, `ERROR:` or parse failures; require editor `fail=0` and exit `0`.
- Require GPU exit `0`, all asserted cases passing and no shader errors. Headless compilation does not satisfy pixel-readback checks.
- The current documented matrix is Godot `4.4`, `4.6.2` and `4.7`, each on Compatibility, Mobile and Forward+.
- Files lists include tests changed or explicitly used by the phase; existing shared unit-runner infrastructure is read-only unless listed for modification.

## Blockers / Open Questions
- No unresolved design decision prevents rerunning phase 1. Run r1 on Godot `4.4` failed only the old `null`-reset checks (`reset_no_stored_properties`, `reset_both_stored_null`, `reset_stored_null`). The reviewed design now forbids `null` fit writes and accepts stored declared defaults for nodes that started unset.
- Renderer feasibility and available engine/backend pairs are unverified at planning time.
- Phase 1 blocks all production phases. Failed addressing or persistence returns to design review without a new runtime fit helper.
- The design permits flipped atlas frames with margins to become unsupported if the quad-containment proof fails; record that result and test identity fallback explicitly.
- Any remaining required mapping failure blocks production even if the flipped-margin fallback is available.

## Phase 1: Minimum-engine renderer proof
**Status:** committed
**Goal:** Prove the specified affine mapping and node-owned persistence using Godot `4.4` vertex and UV inputs.

**Files:**
- `tests/run_auto_fit_proof.gd` (new)
- `tests/fixtures/auto_fit/proof.gdshader` (new)
- `docs/dev/AUTO_FIT_V2_PROOF.md` (new)

**Work:**
- Use synthetic padded/cropped images, a multirow region sheet, and equal-logical-size animated atlas frames at different backing locations with margins and trimming.
- Implement the design's exact `gst_fit_frame`, `gst_fit_rect`, varying, derivative sign correction and affine `gst_fit_a`/`gst_fit_b` formula in the proof shader.
- Evaluate derivatives once before fragment branches; pass affine values to a nested tapping helper after its optional texel argument.
- Exercise centered/un-centered nodes, fractional offsets, pixel snapping, both flips, frame changes and animation switches without rewriting fit values.
- Measure whether flipped atlas margin quads stay inside the unflipped logical rectangle; record the supported-geometry decision allowed by the design.
- Share one material across differently padded nodes; save/reload their scene and verify independent instance values and shared material identity.
- Test zero-extent identity and no overrides. Replace the `null`-reset checks: never write `null` to a fit value, and write only where the design's Apply rules require it. Check that an untouched node keeps no stored fit property. Check that a cleared or undone node that started unset shows identity, both getters return the declared defaults, and its stored fit properties are absent or exactly the declared defaults, for both values before and after save/reload. Check that a nondefault prior override comes back exactly after undo and reload.
- Turn the reset-control scenarios into assertions. Prior `null`, unrelated and `Off`-without-fit-uniform materials are restored by reference. Assert what the getters return and which properties are saved under each, including a hidden nondefault value that must not be saved, and the values seen after the fitted material is reassigned.
- Close the mapping gaps:
  - Check every visible pixel in the plain, padded, sheet, animation and atlas cases.
  - Test `flip_v` and both flips on a plain texture.
  - Test `AnimatedSprite2D` atlas frames with flips, centring and an offset.
  - Test atlas frames with a non-identity `gst_fit_rect` and a tapping filter.
  - Test at least three asymmetric margin and trimming layouts under every flip, plus a zero-size atlas region.
  - Test a rotated, unevenly scaled node.

**Verification:** Run `run_auto_fit_proof.gd` on Godot `4.4` with all three renderers. Compare diagnostic generator coordinates and tap sample output at corresponding visible pixels within `0.02` per channel. Assert that source colour and alpha are preserved, identity output, the stored-property, getter and rendered-value rules above before and after reload, and material identity after reload. Record instance-uniform slot usage and actual quad bounds for every flip and margin layout. Keep the r1 logs as superseded evidence; acceptance needs a fresh run.

**Exit criteria:** Required cases pass on all three renderers; the report states the proven mapping, the no-`null` reset results, what the getters return and which properties are saved under materials without fit uniforms, and any design-permitted flipped-margin exclusion. No additional addressing mechanism is needed.
**Blockers:** Engine/backend availability or an unsupported required mapping.

## Phase 2: Validated fit persistence
**Status:** committed
**Goal:** Persist authored fit settings without changing default headers or existing animation recovery.

**Files:**
- `addons/goshade_turbo/model/gst_stack.gd`
- `addons/goshade_turbo/model/gst_stack_ops.gd`
- `addons/goshade_turbo/io/gst_stack_io.gd`
- `addons/goshade_turbo/io/gst_header.gd`
- `addons/goshade_turbo/ui/gst_document.gd`
- `addons/goshade_turbo/ui/gst_undo.gd`
- `tests/test_auto_fit_state.gd` (new)
- `tests/test_document_fingerprint.gd`
- `tests/test_stack_io.gd`
- `tests/test_header_roundtrip.gd`
- `tests/test_schema_4.gd` (existing regression)
- `tests/test_animation_export.gd` (existing regression)
- `tests/test_overwrite_check.gd`
- `tests/gst_editor_document_recovery_smoke.gd`
- `docs/canon/codegen.md`

**Work:**
- Add `FitMode`, default Off and full-frame `Rect2`; centralize mode and finite normalized-rectangle validation in `GSTStackOps.fit_error`.
- Call validation from undo, `.tres` load/save and header parsing; invalid edits preserve the previous value and history.
- Add one-action mode/rectangle changes, retained rectangle behavior and fingerprint fields; mode changes emit `stack_changed`.
- Add `ANIMATION_SCHEMA_VERSION = 5`, `FIT_SCHEMA_VERSION = 6`, `SCHEMA_VERSION = 6` and accepted schema `6`.
- Serialize one stack-level `fit` dictionary only for nondefault mode or retained rectangle, including inactive settings.
- Validate schema `6` fit records before hydration; refuse wrong types, unknown modes, malformed/nonfinite arrays and invalid rectangles with reasons.
- Schemas `1` through `5` ignore any fit key and restore defaults; missing fit also restores defaults.
- Preserve schema `>= 4` and `>= 5` layer readers; default fit selects the exact prior schema and gen, including schema `5` animation.
- Update canon's header rule to the reviewed design; computed geometry remains absent from serialization and fingerprints.

**Verification:** Unit tests cover all modes, invalid enum values, NaN/infinity, zero/negative extents, negative origins, far-edge tolerance `1e-6`, no-op/invalid history, retained Off rectangles, fingerprints and `.tres` roundtrips. Schema `6` roundtrips include animation, units, taps and links together. Test schema `1` through `5` ignoring malformed newer fit keys, default header byte equality and explicit gen revision paths. Run `tabs_recovery` with nondefault fit plus animation.

**Exit criteria:** Saved/recovered authored state matches; old header and overwrite checks pass without fixture refresh.
**Blockers:** Phase 1.
**Wired-by:** Phase 5 fit controls; phase 6 preview; phase 7 Apply.

## Phase 3: Shared geometry and alpha resolver
**Status:** committed
**Goal:** Resolve deterministic frame geometry and normalized bounds for Preview and Apply.

**Files:**
- `addons/goshade_turbo/ui/gst_fit_resolver.gd` (new)
- `tests/test_fit_resolver.gd` (new)

**Work:**
- Return frame geometry, normalized fit and fallback reason without mutating nodes or stacks.
- Enumerate picked textures as one frame, Sprite2D grid/region cells and all animations of AnimatedSprite2D.
- Implement the source-rectangle/atlas-region/margin intersection and frame-local conversion specified in the design; zero-size atlas regions use the backing image.
- Reject nested atlases, fractional-pixel Sprite2D cells, incompatible positive logical sizes and geometry excluded by phase 1.
- Decompress a copy when needed; use alpha greater than zero through region `get_used_rect`; skip null/transparent entries and union before normalization.
- Missing/unreadable input, failed decompression, empty Auto union and unsupported geometry return the zero-extent identity sentinel with a reason.
- Deduplicate backing-image reads and distinct frame scans within a resolve; Manual resolves geometry without reading alpha.
- Produce the unflipped node rectangle from offset, centering and the configured pixel-snap rule.

**Verification:** Unit fixtures assert exact rectangles for padded/cropped images, grids, multirow regions, atlas clipping/margins, zero-size atlas regions, multiple animations, null and transparent entries. Test every fallback, including incompatible dimensions and failed reads/decompression. Instrument a private test seam for one read per backing image, one scan per distinct frame and zero Manual alpha reads.

**Exit criteria:** Resolver output matches the phase 1 contract; all caches are resolve-local and input resources remain unchanged.
**Blockers:** Phases 1 and 2.
**Wired-by:** Phase 6 preview input resolution; phase 7 Apply target resolution.

## Phase 4: Generator coordinate emission
**Status:** committed
**Goal:** Add fitted generator coordinates while preserving sampling, timer and body revision contracts.

**Files:**
- `addons/goshade_turbo/codegen/gst_codegen.gd`
- `addons/goshade_turbo/codegen/gst_uniform_names.gd`
- `tests/test_auto_fit_codegen.gd` (new)
- `tests/test_tap_codegen.gd`
- `tests/test_untapped_codegen_golden.gd` (existing regression)
- `tests/test_animation_codegen.gd` (existing regression)
- `tests/run_auto_fit_proof.gd`
- `docs/canon/codegen.md`

**Work:**
- Centralize every fit name; emit the proven shader contract only for non-Off fit in UV space.
- Preserve existing vertex modulation; calculate derivatives at the start of fragment, outside all branches.
- Select exactly affine identity when either frame extent is nonpositive.
- Pass `gst_fit_a + gst_fit_b * space_coord` only into generator coordinate blocks before existing scale/rotation/offset/scroll/warp.
- Add trailing affine arguments after optional `gst_texel` on every tap definition and call, including nested taps.
- Leave sources, source filters, texture alpha and raw tap steps unchanged; access instance uniforms only from vertex/fragment.
- Keep Off body text byte-identical, including Off with retained rectangles; screen/local bodies remain unchanged.
- Keep `body_revision(stack)` independent of fit: Clock/nonzero scroll select gen `3`; other cases retain gen `2`.

**Verification:** Compile every new test shader headlessly on each matrix engine, including Auto plus a tapping filter and nested texel taps. Assert emission order, affine forwarding, unchanged source sampling and fixed-time `gst_anim_time` use for Clock, scroll, Time and idle. Run the proof against production-generated shaders on the minimum-engine renderer matrix. Preserve old nonrecipe/default goldens unchanged.

**Exit criteria:** Generated shaders compile and reproduce phase 1 pixels; timer and byte-compatibility regressions pass.
**Blockers:** Phases 1 through 3.
**Wired-by:** Existing codegen callers emit fit; phase 6 and phase 7 supply node values.

## Phase 5: Native fit controls
**Status:** committed
**Goal:** Expose validated fit editing through document undo without disrupting editor layout.

**Files:**
- `addons/goshade_turbo/ui/gst_inspector_column.gd`, `addons/goshade_turbo/ui/gst_animation_section.gd`, `tests/gst_editor_native_undo_smoke.gd`
- `addons/goshade_turbo/ui/gst_main_panel.gd`
- `addons/goshade_turbo/ui/gst_main_panel.tscn`
- `addons/goshade_turbo/ui/gst_fit_controls.gd` (new)
- `addons/goshade_turbo/ui/gst_fit_proxy.gd` (new)
- `tests/gst_editor_smoke.gd`
- `tests/gst_editor_auto_fit_smoke.gd` (new)
- `tests/gst_editor_ui_layout_smoke.gd`
- `tests/gst_editor_animation_smoke.gd` (existing regression)

**Work:**
- Add Off/Auto/Manual beside `%CoordSpaceOption`; bind a native `Rect2` editor from `EditorInspector.instantiate_property_editor` through the proxy.
- Give the control component native gesture completion and document rebinding responsibilities; commit through `GSTUndo` once per completed edit.
- Reject invalid values with an adjacent reason and restore the last valid rectangle; finish pending gestures before save, undo, rebind or picker opening.
- Disable fit edits while a picker is open; outside UV show `Fit applies only in uv space.` and retain authored settings.
- Keep Animation below Final output and preserve existing responsive layout behavior.

**Verification:** Register `auto_fit`; test native typing/drag commit boundaries, no-op/invalid history, undo/redo, mode toggles, picker blocking and coordinate-space retention. Run layout smoke at its existing supported sizes with Manual fit visible and Animation expanded; assert control containment, reachable inputs and no clipping. Run `ui_animation` to preserve animation editing behavior.

**Exit criteria:** Every authored fit edit uses the active document's undo; tab/picker transitions cannot commit into another document.
**Blockers:** Phases 2 through 4.
**Wires:** Main-panel fit controls call GSTUndo; proxy supports the native Rect2 editor.

## Phase 6: Preview input and retained playback
**Status:** committed
**Goal:** Render resolved fit on the preview node without rescanning or resetting shared time during viewing changes.

**Files:**
- `addons/goshade_turbo/ui/gst_main_panel.gd`
- `addons/goshade_turbo/ui/gst_document.gd`
- `addons/goshade_turbo/ui/gst_preview.gd`
- `tests/gst_editor_auto_fit_smoke.gd`
- `tests/gst_editor_animation_smoke.gd`
- `tests/gst_editor_document_recovery_smoke.gd` (existing regression)

**Work:**
- Add `Use selected sprite` beside the preview image control, enabled only for exactly one Sprite2D or AnimatedSprite2D selection.
- Copy the current frame texture and resolve all configured frames; keep the result as viewing state without changing the selected scene node or adding playback scripts.
- Replace selected-sprite input on a new preview image or document switch as specified; do not serialize it or add document undo entries.
- Resolve bounds on explicit input changes; reuse them for playback, sliders and preview resize.
- Write both node instance parameters after image/preset changes; resize recomputes only the centered drawn TextureRect frame using `texture_size * min(control_size / texture_size)`.
- Reapply identity on unsupported presets/inputs; display resolver reasons through `%PreviewStatus` while preserving existing codegen error reporting.
- Preserve per-document paused seconds across fit edits, layer preview/full-effect changes and tab activation; keep interactive and Manual inputs live.

**Verification:** Extend `auto_fit` to assert selected-sprite enablement, current-frame copy, union results, document isolation, selected-node immutability and parameter restoration after preset rebuild. Count reads/scans through playback, resize and slider changes. Hold `gst_anim_time` fixed and assert retained seconds across mode, layer and tab changes; resume and scrub behavior remains valid. Run `ui_animation` and `tabs_recovery`.

**Exit criteria:** Preview controls reach the shared resolver and instance setters; bounds-only changes neither scan alpha again nor reset time.
**Blockers:** Phases 3 through 5.
**Wires:** Main-panel input actions call GSTFitResolver; GSTPreview applies resolved values to the current target.

## Phase 7: Atomic scene Apply
**Status:** committed
**Goal:** Assign shared materials and independent node fit values in one scene undo action.

**Files:**
- `addons/goshade_turbo/ui/gst_fit_resolver.gd`
- `addons/goshade_turbo/ui/gst_apply.gd`
- `addons/goshade_turbo/ui/gst_main_panel.gd`
- `tests/gst_editor_apply_smoke.gd`
- `tests/test_apply_refusal.gd` (existing regression)
- `tests/test_export_material.gd`
- `tests/gst_editor_animation_export_smoke.gd`

**Work:**
- Resolve each Apply target afresh; extend `GSTApply.assign` with per-node values while retaining its assignment count contract and existing refusal order.
- Snapshot each material and both prior values with `get_instance_shader_parameter` before changing anything.
- Register material and instance writes in the existing single scene action; undo restores prior overrides exactly.
- Never write `null` to a fit value. Write a value unless the prior read is a `Vector4` equal to the new value. Undo writes back only the values the action wrote: the prior `Vector4`, or the declared default for a read that is not a `Vector4`. Order the writes as the design specifies so they happen while the fitted material is assigned. Off/non-UV writes the declared default only over a nondefault read. Active-fit fallbacks write the identity sentinel.
- Keep unsupported CanvasItems in mixed assignments and append `Fit off for <node>: <reason>.` to `%ApplyStatus` and its full tooltip.
- Preserve interactive-control warnings, helper attachment and script ownership; never create a fit helper or store node fit in GSTExportMaterial.

**Verification:** Run `ui_apply` with differently padded targets sharing one material, distinct prior materials, explicit/unset overrides and a mixed unsupported target. Assert one-action undo/redo, exact restored values, repeated Apply after layout/texture changes, and Off/non-UV clearing. Also assert:
- An untouched target that receives Off gains no stored fit property.
- A target that started unset holds only declared defaults after undo and save/reload.
- A nondefault prior override comes back exactly after undo and save/reload.
- Prior `null` and unrelated materials are restored by reference. Save/reload the scene and verify node-owned persistence. Extend `ui_animation_export` for an already attached interactive helper: after material duplication, distinct fit overrides and independent animation inputs remain effective. Unit checks confirm no fit values enter exported material parameters and existing refusals remain unchanged.

**Exit criteria:** Scene history reproduces material and fit state; document history and helper ownership remain unchanged.
**Blockers:** Phases 3 through 6.
**Wires:** GSTMainPanel resolves targets, passes per-node values to GSTApply.assign and reports fallback reasons.

## Phase 8: Approved recipe defaults
**Status:** committed
**Goal:** Enable Auto for the five approved material templates while retaining all other recipe behavior.

**Files:**
- `addons/goshade_turbo/recipes/sprite_holographic.tres`
- `addons/goshade_turbo/recipes/sprite_pearl.tres`
- `addons/goshade_turbo/recipes/sprite_foil.tres`
- `addons/goshade_turbo/recipes/sprite_oil_slick.tres`
- `addons/goshade_turbo/recipes/sprite_opal.tres`
- `tests/test_auto_fit_recipe_defaults.gd` (new)
- `tests/test_untapped_codegen_golden.gd` (existing regression)
- `tests/test_free_sprite_disintegrate.gd` (existing regression)
- `tests/test_free_sprite_glow.gd` (existing regression)
- `tests/fixtures/codegen_golden/recipes__sprite_holographic.txt`
- `tests/fixtures/codegen_golden/recipes__sprite_pearl.txt`
- `tests/fixtures/codegen_golden/recipes__sprite_foil.txt`
- `tests/fixtures/codegen_golden/recipes__sprite_oil_slick.txt`
- `tests/fixtures/codegen_golden/recipes__sprite_opal.txt`

**Work:** Set Auto only in the five named resources and refresh only their five golden files. Assert Disintegrate, Sprite Glow and every other recipe remain Off. Keep saved stacks without fit settings Off; add no Aura Quartz recipe or paid shader code.

**Verification:** Unit suite checks template defaults, independent opened copies, schema `6` recovery and unchanged older saved stacks. Inspect the five fixture diffs for only intentional header/fit emission changes; the two newer free recipe fixtures and all nonrecipe fixtures stay byte-identical.

**Exit criteria:** Exactly five template resources and five goldens change; no library manifest or game asset changes.
**Blockers:** Phases 2 through 7.
**Wires:** Existing recipe loading starts the five named templates in Auto.

## Phase 9: Export and regression acceptance
**Status:** committed
**Goal:** Verify fitted preview and standalone export behavior across the current renderer matrix.

**Files:**
- `tests/gst_editor_animation_export_smoke.gd` (phase 7 shutdown investigation)
- `tests/gst_editor_smoke.gd` (editor shutdown verification)
- `docs/canon/stack-model.md`, `docs/canon/glossary.md`
- `tests/run_export_render_checks.gd`
- `tests/run_auto_fit_proof.gd` (existing regression)
- `tests/run_free_sprite_render_checks.gd` (existing regression)
- `tests/run_render_checks.gd` (existing regression)
- `tests/run_recipe_motion_checks.gd` (existing regression)
- `tests/run_tap_probe_render.gd` (existing regression)
- `tests/gst_editor_free_sprite_disintegrate_smoke.gd` (existing regression)
- `tests/gst_editor_free_sprite_glow_smoke.gd` (existing regression)
- `docs/dev/AUTO_FIT_V2_PROOF.md`
- `docs/dev/EDITOR_SMOKE.md` (append results)
- `docs/TESTING.md`
- `docs/USAGE.md`
- `docs/canon/editor-ui.md`

**Work:**
- Add synthetic fixed-time fitted cases to the export harness: padded/cropped equivalence, scene Sprite2D preview parity, multirow sheets and padded animated atlases with varying placement/margins.
- Cover transparent/empty entries, fallback output, source/image/texture/screen sampling, texture alpha and a tapping filter's texel distances.
- Switch configured frames/animations without reapply; compare after export and scene reload with independently fitted shared-material nodes.
- Use `gst_anim_time` for Clock, scroll, Time and idle; test Manual and interactive inputs separately, including material duplication by the existing helper.
- Document fit controls, identity reasons, retained settings and reapply requirements after texture/frame-layout/draw-rectangle changes.

**Verification:**
- Run the full unit suite on each matrix engine; phase 4's Auto/tap compile case must pass on each.
- Run `run_export_render_checks.gd` on all nine engine/backend pairs; require every `EXPORT_RENDER` case PASS within `0.02` per channel.
- Run `run_auto_fit_proof.gd` on all nine engine/backend pairs; `4.6.2` and `4.7` handle `null` the same way, so the no-`null` reset checks must pass on each.
- Run existing render, recipe-motion and tap-probe scripts on the same matrix; shared-time restoration and existing source outputs must pass.
- Run the free-sprite runner for Disintegrate and Sprite Glow on the same matrix, preserving their independent reference checks within `1/255`.
- For Sprite Glow use `--disable-vsync --resolution 320x200` without an FPS cap; require both pixel PASS and `GLOW_BENCH pooled` PASS.
- Run `free_sprite_disintegrate` and `free_sprite_glow` editor selectors on each engine with Forward+ and isolated data; preserve their existing recipe/button/parameter checks.
- Record engine/backend/exit status and measured deltas in the proof report; append editor evidence to the smoke log.

**Exit criteria:** Required GPU/editor/unit results pass; no engine configuration, manifest, unrelated fixture or user editor-state churn remains.
**Blockers:** Phases 1 through 8; missing engine/backend evidence blocks acceptance.

## Cross-cutting concerns
- **Schema migration:** Phase 2 adds schema `6` fit alongside schema `5` animation. Schemas `1` through `5` ignore fit. Default authored state retains prior schema/gen. Downgrade requires retaining the new reader or clearing fit and re-exporting before reverting it.
- **Shared state:** Phase 6 stores selected preview inputs/resolved bounds only as viewing state. No singleton or global cache is added. Playback state stays owned by each existing GSTDocument; computed values never enter dirty state, recovery or exported headers.
- **Shader/node contract:** Phase 1 proves names/defaults/geometry; phase 4 emits them; phases 6 and 7 supply them. GSTUniformNames owns every fit identifier. Scene instance properties remain independent of shared or helper-duplicated materials. Clear stale overrides by writing declared defaults, never `null`. Nodes that started unset may keep stored declared defaults.
- **Public interfaces:** Phase 2 introduces fit validation and undo setters; phase 3 introduces resolver results; phase 5 introduces controls/proxy; phase 6 adds preview fit binding. Phase 7 extends GSTApply.assign with per-node data while retaining count semantics and updating its live caller and tests together.
- **Sampling and time:** Phase 4 changes generator inputs only. Source sampling, output alpha and tap texel steps retain raw sampling coordinates. Fit does not affect gen selection or shared `gst_anim_time`. Phase 6 retains paused seconds; phase 9 verifies Clock, scroll, Time, idle and interactive behavior.
- **Undo:** Authored settings use document GSTUndo from phase 2 onward. Apply uses scene history only in phase 7 and records the prior material and both instance values, treating a read that is not a `Vector4` as unset and writing back the declared default for it. No history is cleared; invalid edits create no history entry.
- **Editor layout:** Phase 5 adds native controls beside coordinate space; phase 6 adds selected-sprite input. Animation stays below Final output. Existing size assertions remain required; no custom Rect2 slider implementation or editor-internal patches.
- **Exports and helpers:** Fit values are never material parameters. Phase 7 checks existing helper duplication without changing attachment or script ownership. Shader/material transaction and overwrite protections remain in force; no additional helper is generated.
- **Generated artifacts:** Import new class scripts and retain generated `.gd.uid` companions; never hand-edit UIDs. Phase 8 refreshes only five approved recipe goldens. Preserve old exports and all other fixture bytes.
- **Release/configuration:** No deploy, version bump, minimum-engine change or build configuration change. Preserve `project.godot` feature `4.4`; use isolated test copies to prevent engine rewrites and manifest churn. Commits, pushes and deployment remain user-gated.
- **Recipe scope:** Disintegrate and Sprite Glow are existing free recipes and regression targets, not new implementation work. Aura Quartz remains future work. Synthetic fixtures only; no game assets or paid shader code enter the addon.
