# Output Animation - Implementation Plan
Source design: `docs/dev/OUTPUT_ANIMATION_reviewed.md`
Conventions read: supplied user instructions; `docs/TESTING.md`; `docs/dev/EDITOR_UI_DESIGN_reviewed.md` interaction contracts; `docs/dev/SHADER_TABS_reviewed.md` gesture contract. Naming and structure inferred from existing animation, document, inspector and undo scripts; no root convention file exists.
Verification commands: `godot --headless --path . --import`, then `godot --headless --path . -s res://tests/run_codegen_tests.gd`; real editor smoke through `GST_EDITOR_SMOKE` and `godot --editor --path .` using the selectors dispatched by `tests/gst_editor_smoke.gd`.

## Summary
Implement the native Animation section in six dependency-ordered phases. Preserve existing bindings and runtime behavior; all shared edits modify real bindings through document-owned undo.
Source files per phase: phase 1: 1; phase 2: 2; phase 3: 4; phase 4: 3; phase 5: 3; phase 6: up to 3. Tests and documentation are excluded from these counts; scenes are included.

## Blockers / Open Questions
- No unresolved design decisions block phase 1.
- Engine availability and baseline results remain unverified; establish both before implementation.
- Preserve paused changes in `tests/test_library_index.gd`, `tests/test_recipe_roundtrip.gd`, and `tests/test_free_sprite_disintegrate.gd` plus its UID. Preserve all unrelated working-tree edits.
- Run verification in an isolated copy with isolated editor user data. If paused recipe work causes failures, record the original baseline and exclude only those paused changes in the copy; never revert them in the workspace.

## Verified integration points
- `GSTUndo.set_animation` validates before mutation, registers mutation-first undo, and uses property notification for slider commits.
- `GSTAnimationProxy.settings()` supplies native descriptors; `_choices()` currently includes Off. Shared editing needs a separate source mapping without Off.
- `GSTDocument` owns session identity and private history; `setup()` and `teardown()` provide selection-reset boundaries.
- `GSTInspectorColumn._build_property_row`, `_commit_animation` and `finish_pending_edits` implement native property rows and gesture commits.
- `GSTMainPanel` owns picker dispatch, document activation, layout metadata and `_finish_pending_edits`; save, export and keyboard undo use that boundary.
- Existing animation smoke loads `sprite_classic_holographic`; unit tests use `GSTTestBase` and the headless runner.

## Phase 1: Atomic binding batches
**Status:** committed
**Goal:** Add all-or-nothing animation edits to document undo.
**Files:**
- `addons/goshade_turbo/ui/gst_undo.gd`
- `tests/test_animation_edits.gd`
**Verification:** Extend existing unit tests before implementation. Test accepted multi-target batches, missing layers, invalid bindings, Off, unchanged values, deep snapshots, one action and one notification per accepted commit/replay. Run the headless suite against the recorded baseline.
**Exit criteria:** `set_animations(changes: Array[Dictionary], slider: bool = false)` validates every target before any write; refusal returns the first reason and creates no history entry. Accepted changes undo and redo together as `GST: animate <n> parameters`; slider notification preserves native editors.
**Blockers:** None.
**Wired-by:** phase 5.

## Phase 2: Batch descriptors and document selection
**Status:** committed
**Goal:** Define batch editing state without changing serialized stack content.
**Files:**
- `addons/goshade_turbo/ui/gst_animation_batch_proxy.gd` (new)
- `addons/goshade_turbo/ui/gst_document.gd`
- `tests/test_animation_edits.gd`
- `tests/test_document_fingerprint.gd`
**Verification:** Unit-test descriptor intersections, all six sources, conditional idle fields, mixed values, mixed-source source-only display, absence of Off and per-row strength, read-only ineffective controls, and source-change strength carry/clamping. Test initial selection, explicit empty selection, pruning and stack replacement/teardown resets. Assert unchanged fingerprints and bindings while reading/selecting.
**Exit criteria:** Batch descriptors reuse `GSTAnimationProxy.settings()` and existing labels/help. Shared-key changes affect only that key; source changes leave matching rows untouched and default each changed target separately. Selection uses layer id and parameter key with a first-display sentinel; restored bindings never become selected automatically after initialization.
**Blockers:** None.
**Wired-by:** phases 3 and 5.

## Phase 3: Section and selection lifecycle
**Status:** committed
**Goal:** Display the binding inventory below Final output with document-local selection.
**Files:**
- `addons/goshade_turbo/ui/gst_animation_section.gd` (new)
- `addons/goshade_turbo/ui/gst_animation_section.tscn` (new)
- `addons/goshade_turbo/ui/gst_main_panel.gd`
- `addons/goshade_turbo/ui/gst_main_panel.tscn`
- `tests/gst_editor_animation_smoke.gd`
- `tests/gst_editor_ui_layout_smoke.gd`
**Verification:** Extend existing editor smoke to assert section position, active count, empty/no-selection messages, stack/parameter order, duplicate-name identity, clipped labels with tooltips and selection survival through refresh, reorder and tab switches. Assert pruning on deletion/replacement/Off/undo and clearing on stack replacement. Exercise collapse metadata without stack, file or history changes.
**Exit criteria:** Section hides without an active document; heading/count remain visible with zero bindings. Header stays fixed, body scrolls vertically only and is capped at 40% of preview column height. Editor metadata persists collapse. Property updates refresh in place; structural updates rebuild and prune selection. Existing transport visibility is unchanged.
**Blockers:** None.
**Wires:** main panel installs section for the active document and routes document notifications to it.

## Phase 4: Add, remove and inspector navigation
**Status:** committed
**Goal:** Connect binding inventory actions to existing picker and inspector flows.
**Files:**
- `addons/goshade_turbo/ui/gst_animation_section.gd`
- `addons/goshade_turbo/ui/gst_main_panel.gd`
- `addons/goshade_turbo/ui/gst_inspector_column.gd`
- `tests/gst_editor_animation_smoke.gd`
**Verification:** Editor smoke tests both disabled-Add reasons, grouped/searchable candidates, Time and shared-source additions, target-specific eligibility including texel ranges, inherited equal valid shared settings with default strength, cancellation/focus restoration, stale target refusal, Remove undo and Edit reveal in narrow layout. Check blocked/picker-open actions and preview rendering while picker is open.
**Exit criteria:** Picker shows proposed source and captures document session/layer/parameter identity; revalidation precedes one `set_animation` action. Add selects the new row without changing others. Remove affects one binding. `reveal_animation(param)` runs after layer edit completes, expands Animate and scrolls into view; Edit is disabled during picker use.
**Blockers:** None.
**Wires:** section actions enter existing picker dispatcher, `set_animation` and layer selection path; Edit calls the new reveal method.

## Phase 5: Native shared controls and gesture lifecycle
**Status:** committed
**Goal:** Wire native shared and per-row editors with atomic gestures and inspector overrides.
**Files:**
- `addons/goshade_turbo/ui/gst_animation_section.gd`
- `addons/goshade_turbo/ui/gst_inspector_column.gd`
- `addons/goshade_turbo/ui/gst_main_panel.gd`
- `tests/gst_editor_animation_smoke.gd`
- `tests/gst_editor_tabs_smoke.gd`
- `tests/gst_editor_animation_export_smoke.gd`
**Verification:** Exercise actual native multi-change drags, repeated separate gestures and text entry; assert one undo action per gesture with exact pre-gesture restore and redo. Test rejected live batches, mixed display without writes, first refusal beside initiating control, source replacement and per-row signed strength. Force finish before tab switch, save, export, undo, structural changes and close. Assert no wrong-document callbacks, drag-time row rebuilds or host-scene history changes. Test inspector non-strength overrides removing only their target from multi-selection; strength edits retain selection.
**Exit criteria:** Reuse the inspector row builder and public native gesture boundaries. Every live batch validates fully; release restores initial snapshots then commits one `set_animations(..., true)`. All source-specific labels/ranges/help and ineffective-field reasons match existing controls. Picker/mutation blocking covers every mutation control. Inspector, section and preview synchronize both ways without redraw writes.
**Blockers:** Stop for review if native gesture boundaries fail on a supported engine; do not substitute custom parameter widgets.
**Wires:** native shared editors call batch undo; per-row strength calls single-target undo; main-panel pending-edit boundary includes section; inspector committed non-strength edits update document selection.

## Phase 6: Compatibility and documented entry point
**Status:** committed
**Goal:** Prove the completed editor behavior across supported engines and viewport sizes.
**Files:**
- `tests/gst_editor_animation_smoke.gd`
- `tests/gst_editor_ui_layout_smoke.gd`
- `tests/gst_editor_animation_export_smoke.gd`
- `docs/USAGE.md`
- `docs/canon/naming.md` for the new section
- `addons/goshade_turbo/ui/gst_main_panel.gd`, `gst_animation_section.gd`, `gst_main_panel.tscn` as required by measured preview sizing, layout metrics and shutdown findings from phase reviews 3 and 5
**Verification:** Run existing animation/layout editor smoke and full headless suite on Godot `4.4`, `4.6` and `4.7`, recording exact versions and failures against baseline. Use synthetic stacks and shipped `addons/goshade_turbo/recipes/sprite_classic_holographic.tres`. Capture the actual editor at `1366x768`, `1000x560`, `720x600` and `1920x1080`; verify readable preview, reachable controls and no clipping/horizontal scroll. Exercise object motion with Interact, Manual preview, save/reopen and export recovery. Compare stack, saved bytes and export artifacts before/after viewing, selecting and collapsing.
**Exit criteria:** Required assertions pass or pre-existing failures are documented with isolated-copy evidence. Visual review passes all four sizes. Usage documents Add parameter, explicit shared selection, per-row strength and inspector override behavior. No recipe content or runtime artifacts change.
**Blockers:** Missing supported engine/GPU access blocks this phase's verification completion.

## Cross-cutting concerns
- Document ownership: phase 2 adds session-only selection; phases 3–5 bind UI and deferred callbacks to immutable session/target identity. No global animation state or singleton is introduced. Rollback removes the session fields and their UI consumers together.
- Public contracts: phase 1 adds atomic `GSTUndo.set_animations`; phase 2 adds `GSTAnimationBatchProxy`; phase 4 adds `GSTInspectorColumn.reveal_animation`. Phase 5 adapts native row-builder/commit integration and inspector override notification. Retain existing single-target APIs and document-owned history.
- Gesture ordering: phase 5 extends the shared pending-edit boundary before any rebind, save/export, undo, structural edit or close. Preserve native focus and shortcut ownership. Deferred work must refuse stale sessions and targets.
- Notifications: structural changes rebuild/prune; property changes refresh values in place. Phase 5 prevents inspector and section rebuilds during live gestures and emits one batch notification after all writes.
- Persistence: only editor project metadata gains collapse state in phase 3. Selection is outside stack serialization, dirty tracking and undo. No schema, runtime/helper, recipe or shader format migration; rollback may leave an ignored editor metadata key.
- Generated companions: import after new class scripts in phases 2 and 3; retain Godot-generated `.uid` companions. No other code generation or release/deploy configuration changes.
- Verification isolation: establish baseline before phase 1; retain paused Disintegrate changes untouched throughout. Use isolated project/editor data for multi-engine smoke and screenshots. No commits, pushes or deployment are authorized by this plan.
