# Recipe animation - Implementation Plan
Source design: `docs/dev/RECIPE_ANIMATION_reviewed.md`
Conventions read: `.claude/CLAUDE.md`, `docs/canon/*.md`, `docs/TESTING.md`.

## Summary
Deliver the actual Classic Holographic recipe first through persisted Time bindings and generated shader expressions. Then add native editing, shared interactive sampling, preview interaction and optional transactional helper export.
Source files per phase: phase 1: 8; phase 2: 4; phase 3: 0; phase 4: 4; phase 5: 1; phase 6: 5; phase 7: 3; phase 8: 3; phase 9: 0. Tests, data, documentation and generated `.gd.uid` companions are excluded from these counts.

## Verification commands
- Import after adding `class_name`: `godot --headless --path . --import`, with isolated `APPDATA` and `LOCALAPPDATA` as documented.
- Unit suite: `godot --headless --path . -s res://tests/run_codegen_tests.gd`.
- Roster: `godot --headless --path . -s res://tests/print_roster.gd`.
- GPU runners: `godot --path . --rendering-driver opengl3 -s res://tests/run_recipe_motion_checks.gd` and `res://tests/run_export_render_checks.gd`.
- Repeat GPU runners with `--rendering-method mobile` and `--rendering-method forward_plus` replacing the OpenGL flag.
- General rendering: `godot --path . --rendering-driver opengl3 -s res://tests/run_render_checks.gd`.
- Editor smoke: set `GST_EDITOR_SMOKE` to each new selector below and run `godot --editor --path .`.
- Compile every generated shader tested. No headless pixel readbacks. Run applicable checks on available `4.4`, `4.6`, `4.7` binaries; record unavailable combinations explicitly.

## Blockers / Open Questions
None in the reviewed design. Engine and GPU availability remain execution prerequisites, not verified results.
Planner-selected Object movement full-scale speed range: `1` to `10000` pixels per second, default `500`; zero is excluded as required.
The reviewed amendments supersede conflicting older canon statements about time, export file count, raw animation fields and library prefixes.

## Phase 1: Binding persistence and document edits
**Status:** committed
**Results:** Opus PASS-WITH-NOTES, round 2. Verified the remaining test request on Godot 4.4 and 4.7. Both and 4.6.2 reported 569 test methods and 0 failures on the revised code.
**Dependencies:** none.
**Goal:** Validate and preserve animation configuration through existing stack and document lifecycles.
**Files:**
- `addons/goshade_turbo/model/gst_animation.gd` (new validation/defaults contract)
- `addons/goshade_turbo/model/gst_layer.gd`
- `addons/goshade_turbo/model/gst_manifest_entry.gd`
- `addons/goshade_turbo/model/gst_stack_ops.gd`
- `addons/goshade_turbo/io/gst_stack_io.gd`
- `addons/goshade_turbo/io/gst_header.gd`
- `addons/goshade_turbo/ui/gst_document.gd`
- `addons/goshade_turbo/ui/gst_undo.gd`
- `tests/test_schema_4.gd` (retain existing schema coverage and reject unknown schema 6)
- `tests/test_animation_model.gd` (new), `tests/test_header_roundtrip.gd`, `tests/test_stack_io.gd`, `tests/test_stack_ops.gd`, `tests/test_document_fingerprint.gd`
**Work:** Add empty exported bindings and optional manifest `cyclic`; centralize source keys, enums, numeric ranges and source defaults. Time amount uses the farther endpoint for non-cyclic params. Validate before load, header acceptance and save with layer/param errors and no partial import. Schema `5` only for nonempty bindings; old schemas read empty. Duplicate bindings deeply with fresh layer ids. Include bindings in fingerprint and undo snapshots; no explicit parameter-removal path exists, so removing a binding during parameter removal does not apply. Resetting a base override preserves the binding.
**Verification:** Unit suite covers every source's valid shape and invalid keys, types, enums, nonfinite numbers, bounds, unknown/unbounded/non-numeric/zero-span params and texel ranges. Exercise schema selection, save/reopen, duplicate isolation, undo/redo, recovery serialization and unchanged legacy header bytes.
**Exit criteria:** Valid bindings survive every persistence path; rejected input leaves previous state intact.
**Blockers:** none.
**Wires:** Stack IO/header validation and document edit paths call the shared contract; native editing follows in phase 4.

## Phase 2: Animation shader expressions
**Status:** committed
**Results:** Opus PASS-WITH-NOTES round 2. Godot 4.4, 4.6.2 and 4.7 passed 576 tests on the implementation. The strengthened tap assertion passed on 4.6.2. The read-only reviewer could not execute tests.
**Dependencies:** phase 1.
**Goal:** Generate all source expressions with stable names and identical preview/export semantics.
**Files:**
- `addons/goshade_turbo/codegen/gst_uniform_names.gd`
- `addons/goshade_turbo/codegen/gst_codegen.gd`
- `addons/goshade_turbo/codegen/gst_animation_codegen.gd` (new)
- `addons/goshade_turbo/ui/gst_material_sync.gd`
- `tests/test_animation_codegen.gd` (new), `tests/test_tap_codegen.gd`, `tests/test_untapped_codegen_golden.gd`
**Work:** Insert animated base before existing link calculation and round integers once at the end. Emit only applicable numeric settings, source literals and input uniforms, including bypassed layers. Emit time uniform before groups and helper before tap functions only when time is used. Preserve unbound expressions and `BODY_REVISION = 2`. Sync configuration separately from transient sample values.
**Verification:** Unit suite compiles main, solo and tap forms; covers cyclic fractional-amount Loop continuity, Pulse/reversal, idle, negative amount, limits, zero speed, phase hold, int/link order, exposed-name stability, unit ranges and no declarations for unbound stacks. Existing golden fixtures remain byte-identical.
**Exit criteria:** Time and Manual run without a helper; interactive inputs can be driven directly through the generated uniforms.
**Blockers:** none.
**Wires:** `GSTCodegen._param_arg` and uniform generation use the new expression module; `GSTMaterialSync` updates configuration.

## Phase 3: Classic Holographic recipe and reference proof
**Status:** committed
**Results:** Opus PASS-WITH-NOTES round 2. Godot 4.4, 4.6.2 and 4.7 each passed 577 tests. All nine engine/renderer pairs passed motion and 89 render checks. Classic max error 1/255 each. Constant moved afterward and 4.6.2 rerun.
**Dependencies:** phase 2.
**Goal:** Ship the reviewed free recipe with independently verified fixed-time rendering.
**Files:**
- `tests/test_codegen_generator.gd`, `tests/test_combinations.gd`
- `addons/goshade_turbo/library/generative/diagonal_phase.tres` (new)
- `addons/goshade_turbo/library/color/foil.tres` (new)
- `addons/goshade_turbo/recipes/sprite_classic_holographic.tres` (new)
- `sandbox/stacks/ref_generative_diagonal_phase.tres` (new)
- `sandbox/stacks/ref_color_foil.tres` (new)
- `tests/test_classic_holographic.gd` (new), `tests/test_library_index.gd`, `tests/test_untapped_codegen_golden.gd`, `tests/run_recipe_motion_checks.gd`, `tests/capture_codegen_golden.gd`
- `tests/fixtures/codegen_golden/recipes__sprite_classic_holographic.txt` (new), `tests/fixtures/codegen_golden/stacks__ref_generative_diagonal_phase.txt` (new), `tests/fixtures/codegen_golden/stacks__ref_color_foil.txt` (new)
- `docs/LIBRARY.md`, `docs/dev/SHADER_PARAMETERS.md`
**Work:** Implement the exact four-layer recipe and reviewed formulas/defaults, texture alpha, identity UV coordinates and Time Loop binding. Prefix every new GLSL identifier with `gst_` while avoiding codegen-owned prefixes. Add metadata, author/date and owner-study formula credit without private paths; retain palette attribution. Update roster expectations/table. Scope capture to these three new fixtures only.
**Verification:** Unit suite and general render runner cover roster/combination compilation and defaults. Motion runner creates an independent synthetic non-square RGBA input and formula reference; compare visible RGB and every alpha channel within `1/255` at `0`, `0.25`, `0.5`, `1.25` seconds. Cover highlight interior/exterior, width extremes, finite output, zero intensity, stopped time, tint, clipping, black preservation and old-stack negative control. Run all three renderers and record actual results.
**Exit criteria:** Classic renders correctly before interactive tooling; old holographic resource and every existing fixture remain unchanged.
**Blockers:** none.
**Wires:** Existing library discovery and recipe menu discover the new resources.

## Phase 4: Native Animate controls
**Status:** committed
**Results:** Opus PASS-WITH-NOTES round 2. All three engines passed 579 unit tests and 76 ui_animation smoke checks. Fixed and retested the test history leak.
**Dependencies:** phase 3.
**Goal:** Edit every binding through native parameter property rows with document undo.
**Files:**
- `addons/goshade_turbo/ui/gst_inspector_column.gd`
- `addons/goshade_turbo/ui/gst_animation_proxy.gd` (new)
- `addons/goshade_turbo/ui/gst_animation_controls.gd` (new)
- `addons/goshade_turbo/ui/gst_undo.gd`
- `tests/test_animation_edits.gd` (new), `tests/gst_editor_animation_smoke.gd` (new), `tests/gst_editor_smoke.gd`
**Work:** Place Animate after Link/Expose for bounded numeric params only. Opening the row is viewing state; source changes and Off are one action. Bind native editors via `set_object_and_property`. Preserve base, exposure and links on removal. Show applicable settings, clamp warning, zero-span refusal and exact Pulse reverse reason. Add read-only animated-base display with its live feed wired in phase 6.
**Verification:** Unit suite plus `GST_EDITOR_SMOKE=ui_animation` verifies all source defaults, one action per slider gesture, pending edit completion, independent gestures, Off undo, no raw dictionary surface and Randomize preserving bindings.
**Exit criteria:** Every binding setting is editable and reversible without scene history changes.
**Blockers:** none.
**Wired-by:** phase 6 supplies live animated-base values; inspector rows and undo edits are wired here.

## Phase 5: Shared sampling template
**Status:** committed
**Results:** Opus PASS-WITH-NOTES. All engines passed 580 tests on final sources. 4.6.2 static editor sample and OpenGL runtime checks passed.
**Dependencies:** phase 4.
**Goal:** Implement one deterministic sampling implementation for preview and exported helpers.
**Files:**
- `addons/goshade_turbo/runtime/gst_animation_template.gd` (new)
- `tests/test_animation_sampling.gd` (new)
**Work:** Supply reusable explicit sampling methods and runtime Node lifecycle without `@tool` or `class_name`. Support Sprite2D rects and transformed Controls, inverse local mouse coordinates, visual canvas center position, signed wrapped rotation and canvas velocity. Implement mapping/clamping, Proximity and exponential smoothing per binding. Runtime readiness duplicates material once and shares its shader; invalid targets/uniforms/material/rects warn and write nothing. Replacement material warns once and stops writes.
**Verification:** Unit suite covers non-square transformed rects, outside pointer, diagonal cancellation, Proximity, half-turn crossings, stationary movement, first/zero-delta samples, frame-rate smoothing equivalence and history reset. Runtime tests cover private materials, existing parent scripts, missing uniforms and replacement material.
**Exit criteria:** Sampler produces design-defined samples without serialized live state or addon runtime dependencies.
**Blockers:** none.
**Wired-by:** phase 6 calls sampling methods explicitly in editor; phase 7 copies the same template unchanged with a validated table.

## Phase 6: Preview interaction and time controls
**Status:** committed
**Results:** Opus passed round 2. All engines passed 581 unit tests and 93 ui_animation smoke checks. Incoming history resets on rebind. No observed false movement before or after the additional reset.
**Dependencies:** phase 5.
**Goal:** Drive live animation on existing preview targets using isolated viewing state.
**Files:**
- `addons/goshade_turbo/ui/gst_inspector_column.gd`
- `addons/goshade_turbo/ui/gst_preview.gd`
- `addons/goshade_turbo/ui/gst_preview_animation.gd` (new)
- `addons/goshade_turbo/ui/gst_document.gd`
- `addons/goshade_turbo/ui/gst_main_panel.gd`
- `addons/goshade_turbo/ui/gst_animation_controls.gd`
- `tests/test_preview_animation.gd` (new), `tests/gst_editor_animation_smoke.gd`
**Work:** Transform a preview wrapper, preserving target assets. Add explicit interaction mode, drag/rotation handle, hover, Reset, pause/scrub and Manual controls separate from navigation. Call the template sampler explicitly; write only preview material samples and time. Reset history on target changes, Reset and pause/resume. Report running Clock/scroll while paused. Feed animated pre-link value to inspector without dirtying the document.
**Verification:** Unit suite and `ui_animation` editor smoke exercise all targets, tab changes, source changes, pause/reset histories, Manual state, source assets unchanged and clean fingerprint/undo history during live use. Classic pointer X returns to starting reflection; separate cards prove position/rotation; a test copy combines proximity intensity with independent band-width Pulse.
**Exit criteria:** Preview interactions and independent settings work through the generated shader with no persisted viewing state.
**Blockers:** none.
**Wires:** Preview controller calls phase 5 template and updates phase 4 read-only value.

## Phase 7: Helper generation and export transaction
**Status:** committed
**Results:** Opus PASS-WITH-NOTES round 2. All three engines passed 588 tests. The final comment-only change was retested on 4.6.2. Manual input is transient and clears on re-export.
**Dependencies:** phase 6.
**Goal:** Export optional self-contained helpers with safe overwrite and rollback behavior.
**Files:**
- `addons/goshade_turbo/io/gst_animation_export.gd` (new)
- `addons/goshade_turbo/io/gst_export.gd`
- `addons/goshade_turbo/io/gst_export_material.gd`
- `tests/test_animation_export.gd` (new), `tests/test_export_staging.gd`, `tests/test_export_material.gd`, `tests/test_safe_write.gd`
**Work:** Generate tables only from validated enums, names and finite bounded numbers. Copy template unchanged with the binding table and first-line generator revision/body hash. Add backward-compatible optional export arguments and distinct helper confirmation/decline outcomes. Check edits/non-GST files before writes. Use existing `GSTSafeWrite` staging, verification, replacement and rollback for the selected two/three-file set. Preserve declined helpers exactly while exporting shader/material. Never serialize samples; retain established deliberate material override rules and prune removed uniforms. Report stale helper tables without deleting files.
**Verification:** Unit suite covers malicious free text exclusion, invalid binding refusal, generated script parsing, changed sources, two exports without class collision, manual/time-only output, old call compatibility and conflicting overrides. Fault injection covers helper stage, verify, rename, restore and leftover backup failures with all selected files restored or recoverable backup named. Declined and non-GST helper bytes remain unchanged without approval.
**Exit criteria:** No partial successful export; every refusal/failure identifies file and step.
**Blockers:** none.
**Wired-by:** phase 8 connects optional helper controls; existing callers retain two-file behavior.

## Phase 8: Export UI and runtime parity
**Status:** committed
**Results:** Opus PASS-WITH-NOTES. Orchestrator confirmed 588 unit tests, ui_animation 93 and ui_animation_export 17 on each engine. All nine GPU runs passed 117 export checks and motion. Four fixed inputs and runtime_cards returned max_delta=0.0000. Phase sources matched isolated copies.
**Dependencies:** phase 7.
**Goal:** Connect helper export to the editor and verify independent runtime cards.
**Files:**
- `addons/goshade_turbo/ui/gst_main_panel.gd`
- `addons/goshade_turbo/ui/gst_main_panel.tscn`
- `addons/goshade_turbo/ui/gst_document.gd`
- `tests/gst_editor_animation_export_smoke.gd` (new), `tests/gst_editor_smoke.gd`, `tests/run_export_render_checks.gd`, `tests/run_recipe_motion_checks.gd`
- `docs/dev/SHADER_PARAMETERS.md`, `docs/dev/EDITOR_SMOKE.md`
**Work:** Add interactive-only helper checkbox default off and session-only storage. Show actual input names/ranges, zero-input explanation, child-Node setup, Manual shared-material behavior and stale-helper re-export/reattachment instructions. Capture initiating document for confirmations. Apply always uses the existing helper-free path. Report exact two/three-file success or declined helper outcome.
**Verification:** `GST_EDITOR_SMOKE=ui_animation_export` checks checkbox visibility/default/session isolation, prompts, decline, Apply and document switching. GPU export harness compares preview/export at fixed inputs and `gst_anim_time` on all three renderers. Use the actual Classic recipe and test copies. Two cards sharing initial material with different transforms and existing scripts must have independent inputs/pixels with idle off. Run helpers from different exports together. Cover save/reopen/header recovery/undo, duplication and source-change re-export. Preserve existing export tolerance; Classic formula checks retain `1/255` tolerance.
**Exit criteria:** Users can export, attach and independently animate cards; actual renderer and engine results are recorded.
**Blockers:** none.
**Wires:** Export dialog calls phase 7 API; exported child Node lifecycle runs phase 5 sampler.

## Phase 9: Contract documentation and verification record
**Status:** committed
**Results:** Opus PASS-WITH-NOTES round 3. Documentation checked against source and recorded results. Godot 4.6.2 rerun after template comment edits passed 588 unit tests, 17 export editor checks and 117 export cases per renderer. Existing recipes and goldens unchanged.
**Dependencies:** phase 8.
**Goal:** Document delivered controls and amended compatibility contracts with measured verification status.
**Files:**
- `addons/goshade_turbo/runtime/gst_animation_template.gd`, `addons/goshade_turbo/io/gst_export.gd`, `docs/canon/testing.md`, `docs/canon/INDEX.md`
- `docs/canon/glossary.md`, `docs/dev/CURRENTNESS_AUDIT.md`, `addons/goshade_turbo/model/gst_animation.gd`
- `docs/USAGE.md`, `docs/TESTING.md`, `docs/dev/SHADER_PARAMETERS.md`, `docs/dev/EDITOR_SMOKE.md`
- `docs/canon/codegen.md`, `docs/canon/stack-model.md`, `docs/canon/editor-ui.md`, `docs/canon/naming.md`, `docs/canon/library.md`, `docs/canon/design-rules.md`, `docs/canon/conventions.md`
**Verification:** Audit recorded phase results against source requirements. Document TIME rollover, shared Manual behavior, engine/GPU matrix and untested combinations. Confirm `project.godot` stays at `4.4`, manifests were not engine-resaved, and old recipe/goldens stayed unchanged. No additional test reruns absent a changed implementation or unresolved failure.
**Exit criteria:** Documentation describes actual behavior and actual test evidence; no unsupported compatibility claims.
**Blockers:** none.

## Cross-cutting concerns
- Model/persistence owner, phase 1: schema `5`, animation dictionary and manifest cyclic metadata affect IO, undo, duplication and fingerprints. Empty bindings retain old schema selection and bytes; no migration rewrites. Rollback requires preserving animated source files because older versions cannot read schema `5`.
- Codegen owner, phase 2: `GSTUniformNames` owns every new name. Base/exposed uniforms remain unchanged; animation names follow stable ids. Shared `_param_arg` semantics cover main/solo/taps. No global mutable codegen state; body revision remains `2`.
- Library owner, phase 3: new namespace-safe functions must reserve no previously legal exposed name. Document `gst_blend_foil` exception. Only three new golden outputs are captured; generated library table is regenerated. Existing attribution and resources remain intact.
- Editor owner, phases 4 and 6: document UndoRedo owns configuration; live samples and interaction state stay outside serialization/fingerprints. Native property gestures finish before rebind/save/undo. No changes to scene undo or Apply behavior.
- Runtime owner, phases 5 through 8: one template is the sampling authority. Its lack of `@tool` and `class_name` is the reviewed exception to addon script conventions. Preview calls its sampling methods explicitly. Each runtime helper owns one duplicated material; shader stays shared. No global singleton or scene-script replacement.
- Export owner, phases 7 and 8: optional helper extends the file transaction and public result contract while keeping old callers valid. Helper overwrite consent is independent of shader consent; declined helper leaves a two-file transaction. Hashing identifies edits only. Preserve backups on failed restore; never delete stale helpers automatically.
- Build/test owner, all phases: import generated `.gd.uid` companions after new classes; never hand-edit them. No build/deploy configuration change. Use Godot `4.4` APIs, record `4.4`/`4.6`/`4.7` evidence, and preserve project feature version. Synthetic tests contain no private assets.
