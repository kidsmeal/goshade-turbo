# Currentness Audit

Last updated: 2026-09-15

Purpose: help a future session answer "what is actually current?" before touching an old
plan. This is an audit snapshot, not a reorganization. Prefer correcting this file over
rewriting or moving the older docs. Refresh it with `/claudhd:audit`.

## Trust First

The best current anchors. A session can rely on these.

| Area | Current anchor | Current read |
|---|---|---|
| Active implementation | `docs/dev/SHADER_TABS_reviewed-plan.md` | All 8 phases committed (phase 8 `ee12dcd`, 2026-09-14). Nothing in flight; the next thread is picked from ROADMAP.md. |
| Codebase lookup | `addons/goshade_turbo/` tree plus `docs/dev/EDITOR_SMOKE.md` evidence sections | No standing map file. `gst_main_panel.gd` owns documents, tabs, file ops, close, shutdown; `gst_document.gd`, `gst_document_recovery.gd`, `gst_inspector_column.gd`, `gst_undo.gd` are the phase 2 to 7 modules. |
| Conventions / rules | `docs/dev/DESIGN.md` (locked decisions, prior art re-verified 2026-09-15, release checklist) | Reference, not a task queue. One checklist item open: the user tuning pass (line 159). |
| Runtime verification | `docs/dev/RUNTIME_VERIFICATION_QUEUE.md` | Live list, refreshed 2026-09-15. |

## Needs Reconciliation

Docs or systems with mixed signals. Name the stale claim and what the code actually shows.

### docs/dev/SHADER_TABS_reviewed.md decision 10 (line 25), resolved 2026-09-15
Claims `_get_unsaved_status("")` lists dirty shader documents and `_save_external_data()` cannot veto shutdown. Code: `gst_main_panel.gd` lists documents where `GSTDocument.needs_shutdown_attention()` is true (dirty with no current recovery record), because Godot 4.4 `editor_node.cpp:3071` re-gates the quit with `p_confirmed = false` after `save_external_data()`, and a permanently dirty recovered document would loop the confirmation. Read as: the shipped behavior is the reviewed intent; amend the decision text, do not change code.

### docs/dev/EDITOR_UI_DESIGN_reviewed.md decisions 6 and 7 (lines 35 and 37)
Decision 7 says stack edits remain in `EditorUndoRedoManager`; shader tabs phase 2 moved every stack action onto a per-document `UndoRedo` (`gst_undo.gd`, `gst_document.gd`). Decision 6 says a control-local refusal clears only on a valid edit, destination removal, or stack replacement; phase 5 made file-operation messages per-document and re-shown on activation (`_refresh_operation_message_label`). Read as: superseded by `docs/dev/SHADER_TABS_reviewed.md` decisions 7 to 12; treat that doc as authoritative for undo and messages.

### tests/run_codegen_tests.gd baseline
Reports `145 methods, 21 failures` (20 pre-existing: `generative/clock` shader compile error plus stale library-index counts; 1 added by `generative/cell_borders`, a hardcoded roster size in `tests/test_combinations.gd`). Read as: a known plan-external baseline, on ROADMAP.md Next; not a signal about shader tabs.

## Likely Shipped / Historical

Should not pull attention unless a bug points back here.

| Area | Read |
|---|---|
| `docs/dev/PLAN.md` | GoShade Turbo v0.1 build plan, all phases shipped by 2026-09-07; history. |
| `docs/dev/EDITOR_UI_DESIGN_reviewed-plan.md` | Editor UI phases 1 to 5 committed 2026-09-08 and 09; history. |
| `docs/dev/EDITOR_UI_DESIGN.md`, `docs/dev/SHADER_TABS.md` | Pre-review drafts; the `_reviewed.md` files supersede them. |
| `docs/dev/SPIKE_NOTES.md` | Early spike notes; history. |
| `docs/dev/EDITOR_SMOKE.md` | 4469-line evidence log, append-only by convention; newest sections at the end are current, older ones are superseded by later correction sections. |

## Open doc flags

Written by the review relay when a phase diff made a standing doc stale. Cleared by `/claudhd:audit`.
Format: `- [ ] <doc path>: <one line, what the diff invalidated> (phase N, <feature or plan name>)`.

- [x] docs/dev/EDITOR_UI_DESIGN_reviewed.md:35 (superseded note appended 2026-09-15): decision 6 message-label lifetime no longer describes file-operation messages, which are per-document and re-shown on activation (phase 5, Multiple shader tabs)
- [x] docs/dev/EDITOR_UI_DESIGN_reviewed.md:37 (superseded note appended 2026-09-15): decision 7 says stack edits stay in `EditorUndoRedoManager`; phase 2 moved them to a per-document `UndoRedo` (phase 2, Multiple shader tabs; found at audit 2026-09-15)
- [x] docs/dev/SHADER_TABS_reviewed.md:25 (decision 10 rewritten 2026-09-15): decision 10 lists "dirty shader documents" and says shutdown cannot be vetoed; code lists `needs_shutdown_attention()` documents and the engine re-gates the quit (phase 7, Multiple shader tabs)
- [x] docs/TESTING.md: does not list the GPU probe runner `tests/run_tap_probe_render.gd`; open whether a phase-1 probe runner belongs in user docs (phase 1, Field taps) Cleared by phase 12.
- [x] docs/canon/testing.md: "Rendered checks" does not list `tests/run_tap_probe_render.gd`; same call as docs/TESTING.md (phase 1, Field taps) Cleared by phase 12.
- [x] docs/canon/testing.md:19-23: GPU runner list lacks `tests/run_export_render_checks.gd`; phase 12 line item covers it (phase 1, v0.3) -> fixed in phase 12
- [x] docs/canon/codegen.md:46, docs/canon/glossary.md:31: schema rule and `schema` entry omit schema `4`; phase 12 (phase 2, v0.3) -> fixed in phase 12
- [x] docs/canon/glossary.md:9,15, docs/canon/stack-model.md Layer roles: generator and coord block entries say only generators carry a coord block; sources do too (phase 6, v0.3) -> fixed in phase 12
- [x] docs/canon/codegen.md:32: says a source input reads raw `UV`/`SCREEN_UV`; block sources read `coord<src>` (phase 6, v0.3) -> fixed in phase 12
- [x] docs/USAGE.md:19: says only generators have Position and movement; sources do too (phase 6, v0.3) -> fixed in phase 12
- [x] README.md:10,35,79, docs/USAGE.md:119-128: say export writes one `.gdshader` assigned to a `ShaderMaterial` by hand; export also writes `<name>_material.tres` (phase 10, v0.3) -> fixed in phase 12
- [x] docs/canon/codegen.md:15,19: param uniform `l<id>_<function>_<param>` and "Uniform naming is frozen" stale; exposed params use the user name (phase 8, v0.3) -> fixed in phase 12
- [ ] docs/dev/V0_3_DESIGN_reviewed.md:115: decision 43 says "prefixed by any identifier codegen declares"; code refuses exact matches plus prefixes `l<digits>`, `coord<digits>`, `gst_`, `luma_`, and any trailing `_` (phase 8, v0.3)
- [ ] docs/dev/V0_3_DESIGN_reviewed.md:115: decision 43 validation omits library function parameter and local names (plan B6 amendment 2026-12-18) (phase 9, v0.3)
- [x] docs/canon/editor-ui.md, docs/canon/codegen.md: no entry for the exposed row or the reserved name set; plan docs phase (phase 9, v0.3) -> fixed in phase 12
- [ ] docs/canon/codegen.md:71, docs/USAGE.md:250-252, docs/dev/V0_3_DESIGN_reviewed.md decision 41: say a value "equal to" the old default is dropped; code drops values within relative `1e-5` (phase 13, v0.3)
- [ ] docs/dev/V0_3_1_EXPORT_RELIABILITY_reviewed.md:38: "whether a `user://` save writes a uid at all" is answered (no, all three engines); "a first export keeps the uid `ResourceSaver` wrote" means no `uid=` in the file (phase 1, v0.3.1 export reliability). Phase 10 measured the stack Save case on `4.4`: `GSTStackIO.save` with a missing texture writes no `uid=` into the `.tres` header, and `EditorFileSystem.update_file` and a scan add none
- [x] docs/canon/codegen.md:70: says a material failure leaves the shader written and cites `GSTExportMaterial.write`; export now refuses and rolls back (phase 5, v0.3.1 export reliability) -> fixed in phase 9, 2026-12-18
- [x] docs/USAGE.md:255: `Material not written` behavior removed; scheduled in plan phase 9 (phase 5, v0.3.1 export reliability) -> fixed in phase 9, 2026-12-18

## Deferred review notes

- [x] `gst_animation_template.gd:56` phase 7 must generate only nonempty interactive tables (phase 5, Recipe Animation). Verified in phase `9`.
- [x] `gst_animation_template.gd:13` child initializes before parent. Document required material and texture setup in phase 8 (phase 5, Recipe Animation). Verified in phase `9`.
- [x] `docs/canon/conventions.md:10,14` add runtime directory and non-tool template exception in phase 9 (phase 5, Recipe Animation). Verified in phase `9`.

- [x] `addons/goshade_turbo/model/gst_animation.gd:15` remove stale phase 4 wiring prefix in phase 9 (phase 4, Recipe Animation). Verified in phase `9`.

- [x] `docs/dev/SHADER_PARAMETERS.md:151` record Classic results for all nine combinations in phase 9 (phase 3, Recipe Animation). Verified in phase `9`.

- [ ] `addons/goshade_turbo/model/gst_animation.gd:62` refuses bindings on dropped parameters. Define a migration when a manifest removes or renames one (phase 1, Recipe Animation).
- [x] Update schema 5 in `docs/canon/codegen.md:63` and `docs/canon/glossary.md:31`, and document bindings in `docs/canon/stack-model.md:24` with phase 9 (phase 1, Recipe Animation). Verified in phase `9`.

Written by the review relay at the commit gate, one line per Deferred note the phase-reviewer
chose not to fix this phase (pending external API, plan-blessed placeholder, later-phase consumer).
A deferred note is not a dropped note - it lives here until someone clears it. Retire a line when
the work lands or the reason expires; `/claudhd:audit` prunes stale ones.
Format: `- [ ] <note, with file:line>: <why deferred> (phase N, <feature or plan name>)`.

- [ ] tests/run_render_checks.gd:38: the reviewer sandbox has no GPU; the orchestrator's GPU runs on 4.4, 4.6.2, 4.7 are the evidence. Clears when a GPU-capable reviewer environment exists (phase 8, GoShade Turbo v0.1)
- [ ] docs/dev/EDITOR_SMOKE.md: `Failed to read the root certificate store` appears on some reviewer machine profiles and not in the orchestrator's isolated `APPDATA` runs (0 occurrences across phase 8). Clears when a run in an affected profile reports 0 (phase 2, Multiple shader tabs; last reproduced phase 8 review round 1)
- [ ] addons/goshade_turbo/ui/gst_main_panel.gd `_save_external_data` path: `_finish_pending_edits()` cannot be awaited from the void virtual, so a color popup mid-edit could commit after the recovery write. The phase 8 probe on 4.4, 4.6.2, 4.7 (one untitled document, one popup) saw the pending value land in the record every time. Clears after a multi-document, mixed-pending-edit probe (phase 7, Multiple shader tabs)
- [ ] tests/gst_editor_document_close_smoke.gd `dirty_named_close_discard` on 4.4: one `pass=10 fail=3` first run in phase 8 (`dialog_shown=true closed=false`, `disk_unchanged=true`), never reproduced in about 10 later fresh runs on any version. Clears when it recurs with the failing check names captured before any retry (phase 8, Multiple shader tabs)
- [ ] docs/dev/EDITOR_SMOKE.md phase 8 matrix: selectors 4 to 8 last ran at review round 2 while `gst_inspector_column.gd` changed in rounds 3 to 5; the reviewer verified by reading that the changed color-row code is unreachable from them. Clears at the next full-matrix pass, the v0.1 release checklist (phase 8, Multiple shader tabs)
- [x] tests/test_untapped_codegen_golden.gd:73-129: read-only reviewer (antigravity `gemini-4-neon-high`, no shell) could not run the unit wrapper or list all 77 fixtures. Cleared 2026-12-09: orchestrator ran `run_codegen_tests.gd` on `4.4`, `GST tests: 24 file(s), 218 test method(s), 0 failure(s)`, `golden fixtures checked: 77`, 77 files listed (phase 2, Field taps)
- [x] docs/canon/library.md:10-18: `## Fields` does not list `taps` and `fragment_only` on `GSTManifestEntry`; waits for phase 12, which updates library.md with the phase 9 texture default (phase 3, Field taps) Cleared by phase 12.
- [ ] addons/goshade_turbo/model/gst_stack_ops.gd:577-614,647: `tap_violations` keys an over-cap filter as one `<filter>||product_cap` triple, so wiring a second over-cap branch into an already over-cap filter passes the delta check; codegen stays whole-stack. Revisit if a `taps` or `TAP_PRODUCT_CAP` change makes saved stacks over-cap (phase 4, Field taps)
- [x] docs/canon/stack-model.md:17-19 and docs/canon/glossary.md:12: filter rules still say source-only input and filter-of-filter refused; `tap` and `closure` not in the glossary. (phase 4, Field taps) Cleared by phase 12.
- [x] docs/canon/codegen.md:29,31: says filters are never GLSL functions and `GST_UV` never maps to the coord space; cites `gst_manifest_entry.gd:47-48`, now `:54-58`. docs/canon/editor-ui.md:33 says "source-only rules". (phase 5, Field taps) Cleared by phases 7 and 12.
- [ ] addons/goshade_turbo/codegen/gst_codegen.gd:52-55: a hand-edited filter whose input slot names itself or a later layer passes codegen and fails GLSL (`Recursion is not allowed`); before phase 5 it was a codegen error. UI paths refuse non-earlier targets; header load has no ordering check (phase 5, Field taps)
- [x] docs/canon/glossary.md:29 and docs/canon/codegen.md:42: say the header carries `GSTHeader.SCHEMA_VERSION`; untapped stacks write `UNTAPPED_SCHEMA_VERSION` (`2`). Added to phase 12 Implementation (phase 6, Field taps) Cleared by phase 12.
- [x] docs/canon/editor-ui.md:33: input pickers still described with "source-only rules"; `_choice_rows` uses `validate_slot_assignment` and `validate_add_below`. (phase 7, Field taps) Cleared by phase 12.
- [x] README.md:49,100 and addons/goshade_turbo/README.md:44: say `62 functions`, library has 63 after `fieldops/step`. Phase 12 (plan B4) sets the final `65` (phase 8, Field taps) Cleared by phase 12.
- [x] README.md Attribution: credit yolwoocle for the `clouds` recipe layer structure; the sampled `clouds_day` colors were replaced 2026-12-11 (phase 9, Field taps) Cleared by phase 12.
- [x] addons/goshade_turbo/ui/gst_material_sync.gd:136-138: comment says a texture param carries no default key; `color/ramp_texture` has one. Behavior correct (early return before the default lookup). Edited together with the `docs/canon/library.md` texture `default` entry (phase 9, Field taps) Cleared by phase 12.
- [x] docs/canon/conventions.md:14: addon layout list has no `ramps/` (phase 9, Field taps) Cleared by phase 12.
- [x] tests/run_export_render_checks.gd:221-229: `_tinted` modulate expectation checked only against a render that ignores modulate; phase 4 exit `fixed:modulate` passes clears it; a `1/255`..`0.02` edge miss there points at `_tinted` first (phase 1, v0.3) -> cleared: phase 4 harness `fixed:modulate` PASS at `0.0078`
- [x] docs/canon/testing.md:19-23: new GPU runner missing from canon; phase 12 line item (phase 1, v0.3) -> fixed in phase 12
- [x] docs/canon/codegen.md:46: schema rule omits the schema `4` condition; waits for phase 12 (plan `:463`) (phase 2, v0.3) -> fixed in phase 12
- [ ] addons/goshade_turbo/ui/gst_main_panel.gd:1982-1985,2073-2074: no smoke item asserts the older-export overwrite prompt or reopen message; add a selector-6 item on a P5 fixture once `BODY_REVISION = 2` (phase 3, v0.3) -> phase 4
- [ ] tests/test_overwrite_check.gd:528-529: fixture test branches on `GSTCodegen.BODY_REVISION`; replace with fixed `older = true` assertions when phase 4 sets it to `2` (phase 3, v0.3) -> phase 4
- [x] docs/canon/codegen.md:48, docs/canon/glossary.md:32, docs/canon/design-rules.md:23, docs/USAGE.md:128-131: lack `gen`, `BODY_REVISION`, `older` (phase 3, v0.3) -> fixed in phase 12
- [x] addons/goshade_turbo/ui/gst_material_sync.gd:153: unset param on a `texel` layer previews at the `uv` default; route through `GSTManifestEntry.param_range` (phase 4, v0.3) -> phase 5, added to its Files -> fixed in phase 5, reviewer verified
- [x] docs/canon/codegen.md:31-32: `GST_TEXEL` token and block-source `GST_UV` mapping (`coord<src>`) missing (phase 4, v0.3) -> fixed in phase 12
- [x] tests/run_export_render_checks.gd:121-122: `fixed:outline_texel_32x64` measures a 1.5-texel band (window `[2, 4]` px); cause unverified (linear filtering suspected); document in `docs/USAGE.md` (phase 12), re-tune in phase 7 (phase 4, v0.3) -> documented in docs/USAGE.md Filter units (phase 12)

Retired 2026-09-15 (work landed, see SHIPPED.md and git): README import prerequisite (v0.1 phase 8); cellular_edges description (v0.1 phase 2, then superseded by quick fix `6980a5a`, which dropped `width` and returns raw F2 - F1); 4.6.2 launcher exit codes (shader tabs phase 8); `hide_export_dialog` pending-export clear and closed-target Save As and Export feedback (shader tabs phase 6); both `tabs_recovery` stage exit codes (shader tabs phase 8); the two paragraph-length ledger lines, compacted above.
- [x] docs/canon/glossary.md:9,15, docs/canon/codegen.md:32, docs/canon/stack-model.md Layer roles: source coord blocks missing from canon: phase 12 owns canon (phase 6, v0.3) -> fixed in phase 12
- [x] docs/USAGE.md:19: generator-only Position and movement claim: added to phase 12 USAGE.md item (phase 6, v0.3) -> fixed in phase 12
- [x] addons/goshade_turbo/io/gst_export_material.gd:26,32: loads with `CACHE_MODE_IGNORE` and saves a fresh instance; an editor-cached material keeps old texture params after re-export, unverified: phase 11 Apply assigns the material, write through the cached instance or verify `update_file` reloads it (phase 10, v0.3) -> fixed in phase 10 fix pass: `CACHE_MODE_REPLACE` reload, test `test_re_export_updates_a_cached_material_instance`; editor-side check in phase 11 `ui_apply`
- [x] README.md:35,79, docs/USAGE.md:119: export writes two files: phase 12 owns user docs (phase 10, v0.3) -> fixed in phase 12
- [x] docs/USAGE.md texel section: say bundled recipes are tuned on the `256 x 256` preview sprite (clouds `slope_light.radius` `15.36` texel = `0.06` UV only at 256 px): phase 12 owns user docs (phase 7, v0.3) -> fixed in phase 12
- [x] addons/goshade_turbo/io/gst_export_material.gd:30-41: harness `_material.tres` files hold non-texture `shader_parameter/` values (`l1_outline_thickness`), kept on re-export and overriding new shader defaults; writer only sets texture params, source of the values unverified: fix before phase 11, owner call on decision 41 keep-user-params rule (phase 7, v0.3) -> source: `ResourceSaver` writes every uniform; fixed in phase 10 fix pass by filtering saved lines
- [x] docs/canon/codegen.md:15,19: stale uniform-naming canon: phase 12 rewrites it (phase 8, v0.3) -> fixed in phase 12
- [ ] docs/dev/V0_3_DESIGN_reviewed.md:115: decision 43 prefix wording vs exact-match rule, and the trailing `_` rule (`gst_stack_ops.gd:930-931`): owner amends the design text before phase 12 (phase 8, v0.3)
- [ ] addons/goshade_turbo/codegen/gst_reserved_names.gd:92: `_LOCAL_DECLARATION_PATTERN` misses a second declarator (`float a, b;`) and array locals (`vec2 o[4];`); none in the shipped library: extend the pattern when the first entry uses either (phase 9, v0.3)
- [x] addons/goshade_turbo/io/gst_export_material.gd:82: an editor-saved material lists every uniform, so after one inspector edit every slider default counts as user-set and later stack changes stop reaching it: owner call before phase 11 (record the limit, or keep only values differing from the previous shader default) (phase 10 fix pass, v0.3) -> owner 2026-12-18: option 2, keep only values differing from the previous shader default; decision 41 amended
- [ ] tests/gst_editor_smoke.gd SMOKE 4: `preview_nonuniform=false` failed once on the first 4.4 editor launch after syncing an isolated copy, passed on the next 2 runs; cause unverified, suspected first-launch import timing (phase 10 fix pass, v0.3)
- [x] tests/test_export_material.gd:328: `_save_editor_material` fills editor values from `shader_defaults()` itself, so unit tests cannot catch a renderer-vs-text default mismatch; reviewer's real-input run (14 recipes, 4.7 opengl3) was clean: port it into `tests/run_export_render_checks.gd` in phase 13 (phase 10 fix pass 2, v0.3) -> fixed in phase 13
- [x] addons/goshade_turbo/ui/gst_main_panel.tscn:75-82: `%ApplyStatus` uses `clip_text` with ellipsis; below about `600px` panel width the `local` reason truncates and only the tooltip carries it: record in `docs/canon/editor-ui.md` Apply entry, or revisit wrapping once the selector 6 check 4 flake is isolated (phase 11, v0.3) -> fixed in phase 12
- [x] tests/gst_editor_apply_smoke.gd:70-73: 4.7 prints `ERROR: Nonexistent signal: '_editor_region_rect_enabled'` at exit after teardown frees a selected Sprite2D; isolate in phase 13, whose exit criterion bans `ERROR:` lines (phase 11, v0.3) -> fixed in phase 13
- [x] docs/dev/EDITOR_SMOKE.md phase 13 section: "No run prints `ERROR:`" omits the 8 documented Godot 4.4.0 progress-dialog `ERROR:` lines in the `--import` setup log `p13_imp44.txt`; add one line at the next append (phase 13, v0.3) Closed 2026-12-18: progress-dialog lines recorded in the v0.3.1 phase 10 entry.
- [x] docs/dev/SPIKE_NOTES.md `## v0.3.1 file facts` `readonly_file` row: "attribute stays set" reads before the remove (`tests/run_file_fact_probe.gd:377`); reword to "backup keeps the read-only attribute": S3 wording, plan phase 10 (phase 1, v0.3.1 export reliability) -> reworded in plan phase 10; probe prints `backup_keeps_ro_attr=true remove_ro_backup=Failed` on `4.4`, `4.6.2`, `4.7`
- [ ] tests/run_file_fact_probe.gd:433: `failed_open_prints` opens a path in a missing folder, not an unwritable path; `readonly_file` and `denied_dir` also show `engine_errors=0` on failed opens: S4, revisit only if phase 10 differs (phase 1, v0.3.1 export reliability)
- [ ] docs/dev/EDITOR_SMOKE.md phase 1 evidence: isolation root `gst-v0-3`, plan names `gst-v0-3-1`; evidence records what ran: S4 (phase 1, v0.3.1 export reliability)
- [x] docs/TESTING.md and docs/canon/testing.md: `tests/run_file_fact_probe.gd` not listed: owned by plan phase 9 (phase 1, v0.3.1 export reliability) -> fixed in phase 9, 2026-12-18
- [x] addons/goshade_turbo/model/gst_layer.gd:51: doc says save and recovery write the path back; true only once plan phase 7 lands `write_missing_params`; re-check in the phase 7 review (phase 6, v0.3.1 export reliability) Closed 2026-12-18: true since `c0ae8ac` (phase 7).
- [ ] addons/goshade_turbo/ui/gst_document_recovery.gd `remove_record`: does not remove a leftover `<id>.tres.gst_bak`; a later `write_record` for that id refuses naming it; no v0.3.1 phase owns recovery cleanup: S4 (phase 7, v0.3.1 export reliability)
- [ ] tests/gst_editor_native_undo_smoke.gd:167-195 `tabs_native_repeated_gestures_separate_actions`: failed once on 4.4 (`two_actions=false`, replay correct), passed on 2 reruns; no flake record exists; not caused by phase 8 (float row, unchanged path): record or fix the flake (phase 8, v0.3.1 export reliability)

## Post-release findings (v0.3.0)

- [x] `io/gst_stack_io.gd:142`: `_erase_missing_params` drops a missing texture param from the loaded stack; the next save writes the stack without the reference. Reported 2026-12-18, verified by code read (no save path restores it). -> fixed in `489d68e` (path kept on `GSTLayer.missing_params` through load and reopen) and `c0ae8ac` (written back on stack save and recovery) (phase 9, v0.3.1 export reliability, 2026-12-18)
- [x] `io/gst_export.gd:37`: `FileAccess.open(path, WRITE)` truncates the existing `.gdshader` before writing; a failed write leaves it empty or partial. Reported 2026-12-18, verified by code read. -> fixed in `8053eff` (staged to `.gst_tmp`, verified, replaced with rollback) (phase 9, v0.3.1 export reliability, 2026-12-18)
- [x] `io/gst_export.gd:46`: shader is written before `GSTExportMaterial.write`; a material failure leaves the new shader beside the old `_material.tres`. Panel reports `Material not written` (`gst_main_panel.gd:2022`). Reported 2026-12-18, verified by code read. -> fixed in `8053eff` (shader and material replaced as a pair; any failure restores both) (phase 9, v0.3.1 export reliability, 2026-12-18)
- [ ] `ui/gst_main_panel.gd`: `2709` lines at `v0.2.3`, `2824` at `v0.3.0`. Reported 2026-12-18, verified with `wc -l`.

## Rule of thumb
- Roadmap says what to do next.
- Plans say how to do it.
- Design says why it exists and what constraints it obeys.
- Archive says what happened.
- Memory says what must not be forgotten.
