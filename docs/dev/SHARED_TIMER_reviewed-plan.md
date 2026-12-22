# Shared timer - Implementation Plan
Source design: `docs/dev/SHARED_TIMER_reviewed.md`
Conventions read: `.claude/CLAUDE.md`, `docs/canon/conventions.md`, `docs/canon/INDEX.md`, `docs/canon/design-rules.md`, `docs/canon/testing.md`; timing contracts checked in `codegen.md`, `stack-model.md`, `editor-ui.md`.
Verification commands: `godot --headless --path . --import`; `godot --headless --path . -s res://tests/run_codegen_tests.gd`; GPU and editor commands below.

## Summary
Route Clock and coordinate scroll through the existing seconds helper, preserve conditional export revisions, then enable the existing preview controls. Four phases cover shader generation, preview integration, runtime verification and current documentation.
Source files per phase: phase 1: 4 scripts plus 1 manifest; phase 2: 2; phase 3: 0 (tests only); phase 4: 0 (documentation only).

## Blockers / Open Questions
- No design blockers.
- Engine binaries and GPU availability require verification before the runtime matrix; missing access blocks verification completion.
- Preserve paused Disintegrate changes in `tests/test_library_index.gd`, `tests/test_recipe_roundtrip.gd`, `tests/test_free_sprite_disintegrate.gd` and its UID.
- Run isolated verification with tracked paused tests taken from HEAD and the untracked Disintegrate test omitted. Include every shared-timer change; do not reset or stash the user's working tree.

## Phase 1: Shared seconds and export compatibility
**Status:** committed
**Goal:** Generate shared seconds for Clock and scroll while retaining earlier export classification and unchanged unrelated outputs.
**Files:**
- `addons/goshade_turbo/codegen/gst_animation_codegen.gd`
- `addons/goshade_turbo/codegen/gst_codegen.gd`
- `addons/goshade_turbo/io/gst_header.gd`
- `addons/goshade_turbo/io/gst_overwrite_check.gd`
- `addons/goshade_turbo/library/generative/clock.tres`
- `tests/test_codegen_color.gd` and `tests/test_codegen_generator.gd` (scroll expression expectations)
- `tests/test_modulate.gd` (conditional revision assertion)
- `tests/test_source_coord_codegen.gd` (source scroll expression)
- `tests/test_time_emission.gd`
- `tests/test_animation_codegen.gd`
- `tests/test_tap_codegen.gd`
- `tests/test_header_roundtrip.gd`
- `tests/test_overwrite_check.gd`
- `tests/test_animation_export.gd`
- `tests/test_untapped_codegen_golden.gd`
- Affected existing data files under `tests/fixtures/codegen_golden/` only.
**Implementation:**
- Extend `uses_time` to recognize Clock at every speed and exact nonzero saved scroll; retain Time and idle detection.
- Replace Clock code and source_math references and the shared `_coord_block_lines` scroll expression with `gst_anim_seconds()`.
- Keep helper placement before the library include loop and tap functions; preserve transform, scroll, warp ordering and exact zero omission.
- Set `BODY_REVISION` to `3`; add `body_revision(stack)` returning `3` only for Clock/nonzero scroll and `2` otherwise.
- `_header_lines` writes the per-stack revision. `GSTHeader.serialize` and `header_line` defaults must resolve it dynamically while preserving explicit revision arguments, including `1` omission semantics.
- Compare parsed `gen` with `body_revision(parsed.stack)` in `GSTOverwriteCheck`; preserve refusal and body comparison behavior.
- Update `PARITY_BODY` and affected exact strings. Recapture only goldens whose stacks contain Clock/nonzero scroll; presence of TIME alone is insufficient because animation-only goldens already contain the helper.
**Verification:**
- Run the isolated unit wrapper after importing the isolated project.
- Test Clock-only, multiple clocks with distinct speeds, positive/negative/zero scroll, nested taps and mixed Time/idle/Manual sources; assert one helper and bare TIME only inside it.
- Test default and explicit header revisions, old header recovery, unchanged schemas and parity between direct header serialization and generated headers.
- Test gen `2` Clock/scroll exports report older without body_differs; edited gen `2` no-time exports retain body_differs.
- Compare unrelated no-time and animation-only headers and bodies byte-for-byte against baseline fixtures.
- Test default exported sentinel and material re-export clearing a nonnegative override through existing export tests.
**Exit criteria:** Isolated unit suite passes; only eligible goldens change; old exports classify correctly.
**Blockers:** None.
**Wires:** `generate_result`, `_coord_block_lines`, `GSTHeader` and `GSTOverwriteCheck` call the shared detection/revision paths.

## Phase 2: Preview transport integration
**Status:** committed
**Goal:** Expose Pause, scrub and Resume for Clock-only and scroll-only previews without new animation bindings.
**Files:**
- `addons/goshade_turbo/ui/gst_preview_animation.gd`
- `addons/goshade_turbo/ui/gst_preview.gd`
- `tests/test_preview_animation.gd`
**Implementation:**
- Remove `engine_motion`, `_warning` construction and the warning visibility assignment in `_on_pause`.
- After configure in `bind_animation`, show the toolbar when the view uses time or any animation binding exists.
- Retain `configure` state transitions, `advance(0.0)` initialization and existing active-document processing; do not change animation parameter counts.
**Verification:**
- Run isolated unit suite, replacing engine_motion assertions with shared-time assertions.
- Assert Clock/scroll-only views retain paused seconds across regeneration and timed-source replacement; removing the final timed source resets time/pause.
- Assert fresh material parameters receive retained seconds before a draw, zero scroll alone has no time controls, and Manual/interactive sampling stays live during pause.
**Exit criteria:** Unit tests pass and processing is enabled for each timed-only stack without bindings.
**Blockers:** None; depends on phase 1.
**Wires:** `GSTPreview.bind_animation` exposes existing transport and initializes the material through `advance(0.0)`.

## Phase 3: Render and editor verification
**Status:** committed
**Goal:** Prove time control on real shader renders and actual editor controls.
**Files:**
- `tests/run_export_render_checks.gd`
- `tests/run_recipe_motion_checks.gd`
- `tests/gst_editor_animation_smoke.gd`
- `tests/gst_editor_animation_export_smoke.gd`
- `docs/dev/EDITOR_SMOKE.md` (append results)
**Verification:**
- Add fixed-input render cases for Clock, negative scroll, nested tap and combined sources, plus an existing moving shipped recipe; no recipe edits.
- Use discriminating nonperiodic timestamps, compare each source independently, verify identical paused frames after real elapsed time, changed later frames, restored earlier frames and resumed movement.
- Verify default exported engine-time motion and cleared override after material re-export.
- Extend existing `ui_animation` and `ui_animation_export` selectors; drive actual controls for pause/scrub/resume, zero crossings by edit/undo/redo, tab switching, reopen, diagnostic preview and full-effect return.
- Verify no warning, no new bindings/count changes, per-document retention and first-draw retained timestamps.
- Run isolated import and unit wrapper on `4.4`, `4.6.2`, `4.7`.
- Run `godot --path . --rendering-driver opengl3 -s res://tests/run_export_render_checks.gd` and the equivalent `run_recipe_motion_checks.gd` on each engine.
- Run representative Mobile and Forward+ checks using `--rendering-method mobile` and `--rendering-method forward_plus`.
- In PowerShell set `$env:GST_EDITOR_SMOKE = "ui_animation"`, then run `godot --editor --path .`; repeat for `ui_animation_export` and clear the variable afterward.
- Log binary version, renderer, command, assertions and exit code; require exit `0` without unexpected shader/script errors. Keep isolated APPDATA/LOCALAPPDATA to prevent recovery locks in the user's editor profile.
**Exit criteria:** Required matrix and runtime assertions pass with recorded results; unavailable GPU/engine checks remain explicit blockers.
**Blockers:** Engine/GPU availability; depends on phases 1 and 2.

## Phase 4: Current contracts and usage
**Status:** committed
**Goal:** Replace the former engine-time exception in current documentation with verified shared-time behavior.
**Files:**
- `docs/LIBRARY.md`
- `docs/canon/glossary.md`
- `docs/canon/testing.md`
- `docs/canon/codegen.md`
- `docs/canon/stack-model.md`
- `docs/canon/editor-ui.md`
- `docs/canon/design-rules.md`
- `docs/canon/INDEX.md`
- `docs/USAGE.md`
- `docs/TESTING.md`
**Verification:**
- Read changed documentation against implementation and logged matrix results.
- Search current docs for the old Clock/scroll exception; retain historical design text.
- State helper placement before library functions, per-stack body revision, export sentinel and regeneration requirement, shared pause/scrub and unchanged live interactive/Manual inputs.
**Exit criteria:** Current contracts agree with code and actual results; historical designs and recipe content remain unchanged.
**Blockers:** Depends on phase 3 verification results.

## Cross-cutting concerns
- Shared clock: reuse `gst_anim_time` and per-document `GSTPreviewAnimation`; no singleton, new timer, serialized elapsed state or runtime helper requirement. Phase 1 changes shader consumers; phase 2 enables preview writes.
- Public contracts: add `GSTCodegen.body_revision(stack)` in phase 1; direct `GSTHeader` callers receive conditional defaults while explicit revision overrides remain valid.
- Export format: only eligible stacks advance `gen` to `3`; schema and parameter/uniform names stay unchanged. Old exports need regeneration; no automatic file rewrite. Preserve old classification and hand-edit detection for unrelated stacks.
- Generated output: update eligible codegen fixtures during phase 1; leave animation-only/no-time output and `tests/test_tap_probe_compile.gd` unchanged. Do not regenerate historical export fixtures.
- Preview state: retained seconds must reach every regenerated material before rendering; pause does not suspend interactive/Manual sampling. Phase 3 checks document and diagnostic transitions.
- Build/release: minimum API remains Godot `4.4`; no version bump, deploy, commit or push is authorized by this plan. Prevent editor changes to manifests and `project.godot` features.
- Isolation/rollback: preserve all pre-existing work and paused recipe tests; discard only disposable verification copies. Implementation rollback reverts only shared-timer changes; already exported gen `3` files require explicit regeneration under the chosen generator version.
