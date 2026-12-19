# GoShade Turbo v0.3.1 export reliability: implementation plan

Source design: `docs/dev/V0_3_1_EXPORT_RELIABILITY_reviewed.md` (decisions 49 to 52). Decisions 45, 47, 48 and the `ui/gst_main_panel.gd` split are out of scope.

Conventions read: `.claude/CLAUDE.md`, `docs/canon/INDEX.md`, `docs/canon/design-rules.md`, `docs/canon/naming.md`, `docs/canon/conventions.md`, `docs/canon/testing.md`, `docs/TESTING.md`, `docs/dev/CURRENTNESS_AUDIT.md` `## Post-release findings (v0.3.0)`. Format precedent: `docs/dev/V0_3_DESIGN_reviewed-plan.md`.

Verification commands: `tests/run_codegen_tests.gd` (headless unit), `tests/run_export_render_checks.gd` (GPU), editor smoke via `GST_EDITOR_SMOKE`, two new probes (`tests/run_file_fact_probe.gd`, selector `file_facts`). Exact forms under "Verification commands and ownership".

## Summary

Prove the four unverified engine facts first, then build a staged pair write (`GSTSafeWrite`), a `user://` material builder that keeps the material `uid=`, the export transaction with its fault tests, and the `missing_params` round trip through load, header, save, recovery, duplicate and undo. `10` phases: `1`-`2` probes, `3`-`5` export staging, `6`-`8` missing texture references, `9` docs, `10` version matrix.

Source files per phase: `1: 0`, `2: 0`, `3: 1`, `4: 1`, `5: 3`, `6: 3`, `7: 2`, `8: 4` (B2 accepted), `9: 0`, `10: 0` (cap `10`). Tests, probes, `.uid` companions, fixtures and docs are excluded from the count.

Verified integration points (read at HEAD `04f06c5`):
- `GSTExport.write` (`io/gst_export.gd:24-51`): overwrite check and `old_defaults` read, then `FileAccess.open(path, WRITE)` on the target, then `GSTExportMaterial.write`; result keys `material_path`, `material_ok`, `material_reason`.
- `GSTExportMaterial.write` (`io/gst_export_material.gd:34-80`): loads the shader from `shader_path` with `CACHE_MODE_IGNORE`, probes writability (`:57-65`), `ResourceSaver.save` to the final path, `_keep_only_params` rewrites the file with `FileAccess.WRITE` (`:172-183`), cache reload (`:78-79`).
- Direct `GSTExportMaterial.write` callers outside `GSTExport`: `tests/run_export_render_checks.gd:560` (`fixed:schema3_uv_regression` builds a material for an existing old shader), `tests/test_export_material.gd:312`.
- `material_ok`/`material_reason` readers: `ui/gst_main_panel.gd:2015`, `:2022`; `tests/test_export_material.gd:201`, `:306-307`, `:385`, `:431`, `:445`. Sandbox export scripts (`sandbox/logo/export_logo.gd`, `sandbox/video/holo_card/export_holo.gd`, `sandbox/vortex/export_portal.gd`) call `GSTExport.write` and read neither key.
- `GSTHeader` lives at `io/gst_header.gd`. `_params_to_json(params)` (`:257`) is called only from `_layer_to_json`; `_params_from_json` (`:378`) drops a missing texture and appends its path.
- `GSTStackIO.load` substitutes a missing ext_resource with `MISSING_EXT_PREFIX` text, loads from `user://gst_stack_io_missing_ext.tres`, then `_erase_missing_params` (`io/gst_stack_io.gd:137-143`).
- `GSTDocumentRecovery.write_record` is static (`ui/gst_document_recovery.gd:41`), saves with `ResourceSaver.save` at `:61`; `load_all(dir, library)` (`:153`) loads through `GSTStackIO.load`. Both callable headless.
- Texture edits reach the layer through `gst_inspector_column.gd` `target.set(...)` (`:683`, `:702`, `:949`) before `GSTUndo.commit_property_change` runs (`:937-955`). See B2.
- `tests/test_stack_io.gd:232` fixture text carries `load_steps=6`; sandbox `.tres` files written by later engines carry no `load_steps` (`sandbox/stacks/ref_source_image.tres:1`). Phase `1` measured: `4.4` writes it (`load_steps=8`), `4.6.2` and `4.7` do not; injected text with a stale or absent count loads with no `ERROR:` (`docs/dev/SPIKE_NOTES.md` `## v0.3.1 file facts`).
- Editor smoke selector `6` runs export (`tests/gst_editor_smoke.gd:88`); `_cleanup_phase6_files` at `:1642`. `tests/gst_editor_apply_smoke.gd` cleanup at `:338`.
- Last recorded unit baseline: `40 file(s), 502 test method(s), 0 failure(s)`, `golden fixtures checked: 81` (`docs/dev/EDITOR_SMOKE.md`, 4.4 tolerance fix). Phase `1` records the current count.

## Blockers / Open Questions

Each item names the phase it blocks. All four resolved by the owner 2026-12-18. None blocks phase `1`.

- **B1, blocks phase `7`.** Decision 52 says `GSTStackIO` routes file operations through `GSTSafeWrite`; decision 51 (owner 2026-12-18) keeps `GSTStackIO.save` on its current write path. The design names no `GSTStackIO` operation for the helper and no `GSTStackIO` fault test.
  - The decision 49 write-back is a second write after `ResourceSaver.save`. A plain `FileAccess.WRITE` rewrite truncates the `.tres` first, the failure class decision 50 removes from export.
  - Resolved (owner 2026-12-18): the write-back runs only when some layer has a `missing_params` entry and writes the rewritten text through `GSTSafeWrite` (temp file, verify, rename), never a plain `FileAccess.WRITE`. A stack with no missing texture keeps today's single `ResourceSaver.save`. Phase `7` adds a `GSTSafeWrite` fault test for the write-back. Amended (owner 2026-12-18, phase 7 review): with entries present the whole save is staged in `user://` and replaces the target through `GSTSafeWrite`; a failure leaves the previous `.tres` byte-unchanged (design decision 51 amendment).
- **B2, blocks phase `8`.** Decision 49: "When the target holds a `missing_params` entry for `property_name`, the undo method ... re-adds the entry." At `commit_property_change` time the entry is already gone: the inspector column calls `target.set` during the gesture (`gst_inspector_column.gd:683`, `:702`, `:949`) and `GSTLayer._set` erases the entry.
  - A no-op gesture (`_gesture_values_equal`, `:937-945`) restores the old value or absence but would leave the entry erased.
  - Resolved (owner 2026-12-18), planner recommendation accepted: the inspector column records the entry at gesture begin (beside `original_present`) and passes it to `commit_property_change` as a new trailing argument `old_missing_path: String = ""`; the undo method and the no-op restore re-add it. Adds `ui/gst_inspector_column.gd` to phase `8`.
- **B3, blocks phase `5`; resolved by data from phase `1`.** Read-only target file, writable directory (design Edge cases). Windows renames a read-only file, so backup and replace may succeed and the `.gst_bak` removal fail; the design gives no outcome.
  - Resolved (owner 2026-12-18), planner recommendation accepted: if phase `1` records that removal of a read-only `.gst_bak` fails, preflight refuses a read-only target before staging (`FileAccess.get_read_only_attribute`), reason `<target> is read-only`, nothing changes.
- **B4, blocks phase `5`.** Decision 51 does not state the export result when both renames succeed and a `.gst_bak` removal fails. The new pair is in place and verified; the leftover makes the next export refuse (decision 51).
  - Resolved (owner 2026-12-18), planner recommendation accepted: `ok = true`; the result carries `leftover_backups: Array[String]` and the panel message appends `<bak> was not removed: <reason>`. Adds one key to the `GSTExport.write` contract.
- **G1, gate after phases `1` and `2`.** A probe result that contradicts a design assumption stops the plan for a design amendment before phase `3`:
  - A text-injected `[ext_resource]` without a matching `load_steps` fails to load or prints `ERROR:` on any engine (decision 49).
  - A rewritten `uid=` on the staged material does not resolve to the target path after `EditorFileSystem.update_file` (decision 50).
  - The editor scan imports or errors on `.gst_tmp` / `.gst_bak` (Edge cases).
  - `DirAccess.rename_absolute` does not overwrite an existing destination on `4.6.2` or `4.7` (decision 51 restore).

## Planner decisions

- **P1.** `GSTSafeWrite` API (`io/gst_safe_write.gd`, static only):
  - `TMP_SUFFIX = ".gst_tmp"`, `BAK_SUFFIX = ".gst_bak"`.
  - `preflight(targets: Array[String]) -> {ok, reason}`: removes each `<target>.gst_tmp`; refuses when any `<target>.gst_bak` exists, naming every one.
  - `stage_bytes(target: String, bytes: PackedByteArray) -> {ok, reason}`: writes `<target>.gst_tmp` with `store_buffer`, reads it back with `FileAccess.get_file_as_bytes`, fails verify on any difference and removes the tmp.
  - `replace(target: String) -> {ok, reason, target, backed_up}`: renames an existing target to `.gst_bak`, then the `.gst_tmp` over the target.
  - `rollback(replaced: Array[Dictionary], staged: Array[String]) -> {ok, reason, backups}`: reverse order; a backed-up target gets its `.gst_bak` renamed over it, a new target is removed; every `.gst_tmp` is removed. A failed restore keeps the `.gst_bak` files and names them.
  - `finish(replaced: Array[Dictionary]) -> {ok, reason, backups}`: removes the `.gst_bak` files.
  - Every reason names the step (`stage`, `verify`, `backup`, `replace`, `restore`, `remove backup`) and the path.
- **P2.** Fault seam: `static var fault: Dictionary = {}`, doc line `Wired-by: none (test fault seam)` (`docs/canon/conventions.md` code rules). Keys `step` (`stage`, `verify`, `rename`, `restore`) and `n` (1-based). `stage`/`verify` count `stage_bytes` calls (`1` shader, `2` material); `rename` counts backup and replace renames (`1` shader backup, `2` shader replace, `3` material backup, `4` material replace, fewer when a target is new); `restore` fails the `n`th restore rename. An injected fault returns `ERR_*` before any engine call, so no `ERROR:` line prints. `clear_fault()` resets the counters. An optional `then` key holds a second `{step, n}` fault checked alongside the first (added in the phase 3 fix pass to reach the `replace` self-undo failure).
- **P3.** `GSTExportMaterial.write` is replaced by `build(stack, library, shader_path, old_defaults = {}) -> {ok, reason, path, bytes}` and `reload_cached(path)`.
  - `build` saves to `user://gst_export_material_staging.tres`, runs `_keep_only_params` there, inserts `uid=` into the `[gd_resource ...]` header with the existing `_material.tres` uid when that file has one (the staged save writes none on any engine, phase `1` `uid_user_save`), loads the staging file with `CACHE_MODE_IGNORE` as the verify step, returns its bytes, removes the staging file.
  - An existing material with no `uid=` is treated as a first export.
  - Phase `4` adds `build` beside the old `write`; phase `5` removes `write` and moves `tests/run_export_render_checks.gd:560` and `tests/test_export_material.gd:312` to `build`.
- **P4.** `GSTExport.write` order: codegen, overwrite check, `old_defaults`, `preflight([shader, material])`, stage shader, replace shader, `GSTExportMaterial.build` from the shader on disk, stage material, replace material, `finish`, `reload_cached(material)`. Any failure after the first replace calls `rollback`.
- **P5.** The decision 49 write-back runs inside `GSTStackIO.save` (amended in the phase 7 fix pass; no separate `write_missing_params`). `GSTDocumentRecovery.write_record` calls `GSTStackIO.save`. With entries present the save is staged in `user://`, the entries are injected there, the existing header `uid=` is carried (`GSTExportMaterial.header_uid`/`set_header_uid`), and the target is replaced through `GSTSafeWrite`. Layer blocks in the saved text are found by the layer's `id = &"<id>"` line (format confirmed in phase `1`). The write-back inserts a `params = {...}` line when the layer block has none (`4.6.2`/`4.7` omit empty params) and replaces the dictionary when present (`4.4` writes `params = {}`; phase `1` `params_text_form`). Injected ids take the form `gst_missing_<n>`, checked against every `id="..."` in the file.
- **P6.** New unit test files: `tests/test_safe_write.gd`, `tests/test_export_staging.gd`, `tests/test_missing_params.gd`.

## Verification commands and ownership

- Engines:
  - `4.4`: `C:/Users/atk67/Downloads/Godot_v4.4-stable_win64.exe/Godot_v4.4-stable_win64.exe` (console variant `Godot_v4.4-stable_win64_console.exe` in the same folder for headless runs).
  - `4.6.2`: `C:/Users/atk67/Desktop/Godot_v4.6.2-stable_win64.exe`.
  - `4.7`: `C:/Users/atk67/Documents/godot/Godot_v4.7-stable_win64_console.exe`.
- Isolation: `4.4` and `4.6` `--import` leave `.recovery_mode_lock`. Every command runs with isolated user data:

```bash
ISO="C:/Users/atk67/AppData/Local/Temp/gst-v0-3-1"
mkdir -p "$ISO/appdata" "$ISO/localappdata"
APPDATA="$ISO/appdata" LOCALAPPDATA="$ISO/localappdata" "$GODOT" --headless --path "$PROJECT" --import
```

- `$PROJECT` is the repo when no editor has it open; otherwise an isolated copy without `.godot/`. Editor smoke and the `file_facts` probe always use an isolated copy.
- Re-import after adding `GSTSafeWrite` (phase `3`, new `class_name`).
- Unit: `APPDATA=... LOCALAPPDATA=... "$GODOT" --headless --path "$PROJECT" -s res://tests/run_codegen_tests.gd`. Pass: `0 failure(s)`, `golden fixtures checked: 81`, no `SCRIPT ERROR`, `ERROR:` or `Parse error` line.
- File fact probe: `APPDATA=... LOCALAPPDATA=... "$GODOT" --headless --path "$PROJECT" -s res://tests/run_file_fact_probe.gd`. Prints one `FILE_FACT <item> <value>` line per item; it may print engine `ERROR:` lines by design (load attempts), so it runs apart from the unit wrapper.
- Export render harness: `"$GODOT" --path "$PROJECT" --rendering-driver opengl3 -s res://tests/run_export_render_checks.gd`; Mobile `--rendering-method mobile`; Forward+ `--rendering-method forward_plus`. Pass: exit `0`, `run_export_render_checks: PASS`.
- Editor smoke: `GST_EDITOR_SMOKE=<selector> "$GODOT" --editor --path "$ISOLATED_PROJECT" --rendering-method gl_compatibility --screen 0`. Pass: every `SMOKE <item>` line reads `PASS`.
- Per-phase engine set unless the phase states otherwise: unit on `4.4` and `4.7`; editor smoke on `4.4`. Phase `10` runs the full matrix.
- After any `4.7` run: reset `project.godot` `config/features` to `"4.4"`; `git status` shows no churn under `addons/goshade_turbo/library/`.
- Evidence: append commands, engine, renderer, exit code, counts and stderr notes to `docs/dev/EDITOR_SMOKE.md` (append-only).
- Preserve the uncommitted `docs/dev/CURRENTNESS_AUDIT.md` and `docs/dev/NOW.md` edits, `sandbox/stacks/weird1.tres`, `weird2.tres` and the untracked `goshade_recipes/`. Commit by explicit path.

## Phase 1: Headless file fact probe

**Status:** committed (2026-12-18)

**Goal:** Record on `4.4`, `4.6.2`, `4.7` the headless engine facts decisions 49 to 51 depend on.

**Files:**
- `tests/run_file_fact_probe.gd` (new `-s` script, writes only under `user://gst_file_fact_probe/` and a temp folder under `res://.gst_probe/`, removes both before quit).
- `docs/dev/SPIKE_NOTES.md` (new section `## v0.3.1 file facts`).
- `docs/dev/EDITOR_SMOKE.md` (evidence).

**Probe items (one `FILE_FACT` line each):**
- `uid_user_save`: `ResourceSaver.save` of a `ShaderMaterial` to a `user://` path writes `uid=` in the `[gd_resource]` line (yes/no, value).
- `staged_shader_ref`: that staged material's shader `[ext_resource]` names the `res://` shader path; its `uid=` attribute when the shader has a `.uid` sidecar.
- `uid_rewrite_load`: the staged text with `uid=` replaced by a different valid uid, copied to `res://.gst_probe/x_material.tres`, loads as `ShaderMaterial` with the shader set, no `ERROR:` line in the probe's own output segment.
- `load_steps_written`: a `GSTStack` with two layers and a texture param saved by `ResourceSaver` has `load_steps=` (yes/no, value).
- `params_text_form`: the saved text of a layer's `params` dictionary (empty and non-empty), and that each layer block holds `id = &"<id>"`.
- `inject_load`: the saved text plus one injected `[ext_resource type="Texture2D" path="res://.gst_probe/missing.png" id="gst_missing_1"]` and its `ExtResource("gst_missing_1")` in `params`, `load_steps` left stale, loads through `GSTStackIO.load` with the path in `missing_textures`.
- `inject_exists_load`: same injection pointing at an existing texture loads the texture (stale `load_steps` with a resolvable resource).
- `rename_over_existing`: `DirAccess.rename_absolute` onto an existing file returns `OK` and the destination holds the source bytes.
- `readonly_file`: with `FileAccess.set_read_only_attribute(target, true)`: rename target away, rename a file over it, `DirAccess.remove_absolute` on the renamed read-only file. Error code for each.
- `readonly_dir_attr`: directory with the read-only attribute set: `FileAccess.open(<dir>/x.gst_tmp, WRITE)` result.
- `denied_dir`: directory with write denied through `icacls <dir> /deny %USERNAME%:(W)` (`OS.execute`, Windows only, removed with `icacls <dir> /remove:d %USERNAME%`): `FileAccess.open` result, and whether a failed open prints `ERROR:`.
- `failed_open_prints`: `FileAccess.open` on an unwritable path prints an `ERROR:` line (yes/no). Decides whether real staging failures in tests trip the unit wrapper.

**Verification:** run the probe on `4.4`, `4.6.2`, `4.7`. Pass: every item prints a value on every engine; the probe exits `0`; no file remains under `res://.gst_probe/`.

**Exit criteria:**
- A table per engine in `docs/dev/SPIKE_NOTES.md`; G1 items checked against it.
- B3 preflight refusal applies or not, from `readonly_file`.
- Unit baseline recorded on `4.4` before any addon change.

**Blockers:** none.

## Phase 2: Editor filesystem probe

**Status:** committed (2026-12-18)

**Goal:** Record on `4.4`, `4.6.2`, `4.7` how the editor scan and the uid cache treat `.gst_tmp`, `.gst_bak` and a renamed-in material.

**Files:**
- `tests/gst_editor_file_facts_probe.gd` (new).
- `tests/gst_editor_smoke.gd` (selector `file_facts` dispatches to the probe).
- `docs/dev/SPIKE_NOTES.md`, `docs/dev/EDITOR_SMOKE.md`.

**Probe items (`SMOKE file_facts_<item> PASS|FAIL <detail>`):**
- `scan_ignores`: `x.gdshader.gst_tmp`, `x.gdshader.gst_bak`, `x_material.tres.gst_tmp`, `x_material.tres.gst_bak` placed in the project, `EditorFileSystem.scan()` completes: no `.import`, no `.uid` sidecar for them, not listed by `EditorFileSystem.get_filesystem_path`, no `ERROR:` line.
- `first_export_uid`: a material staged in `user://`, renamed into `res://` beside a shader, then `update_file`: `ResourceLoader.get_resource_uid(material_path)` equals the file's header uid and `ResourceUID.get_id_path(uid) == material_path`.
- `reexport_uid`: a scene `.tscn` with a `Sprite2D` using the material by uid; the material replaced by a staged copy with the original `uid=` rewritten in, `update_file`; the scene reloads with the material resolved and the same uid.
- `shader_sidecar`: `x.gdshader` renamed to `.gst_bak` and a new file renamed in: `x.gdshader.uid` content unchanged; `ResourceLoader.get_resource_uid` unchanged after `update_file`.

**Verification:** `GST_EDITOR_SMOKE=file_facts` on `4.4`, `4.6.2`, `4.7`, isolated copy. Pass: every item prints a line on every engine.

**Exit criteria:** results recorded; G1 checked. A `FAIL` on any item is G1, not a phase failure.

**Blockers:** none.

## Phase 3: Staged pair write helper

**Status:** committed (2026-12-18)

**Goal:** Add `GSTSafeWrite` (P1, P2) with stage, verify, backup, replace, rollback and the test fault seam.

**Files:**
- `addons/goshade_turbo/io/gst_safe_write.gd` (new `GSTSafeWrite`).
- `tests/test_safe_write.gd` (new).

**Tests first:**
- `stage_bytes` writes `<target>.gst_tmp` with identical bytes; target untouched.
- `preflight` removes a leftover `.gst_tmp`; refuses on a `.gst_bak`, reason names its path; leaves the `.gst_bak`.
- `preflight` refuses a read-only target, reason `<target> is read-only`, nothing changes (B3).
- `replace` on an existing target: target holds the new bytes, `.gst_bak` holds the old; on a new target: no `.gst_bak`.
- `finish` removes the `.gst_bak` files.
- `rollback` after two replaces: both targets hold the old bytes, no `.gst_tmp`, no `.gst_bak`; a new target is removed.
- Faults `stage`, `verify`, `rename` `1`-`4`, `restore` `1`: return code non-`OK`, reason names the step and path, no `ERROR:` line (the wrapper enforces it).
- Fault `restore`: `.gst_bak` files remain and the reason names each.
- `clear_fault` resets counters; a second run succeeds.

**Verification:** re-import; unit wrapper on `4.4` and `4.7`.

**Exit criteria:** tests pass; baseline count plus the new file; golden `81`.

**Blockers:** G1.

**Wired-by:** phase `5`.

## Phase 4: Material builder through user:// staging

**Status:** committed (2026-12-18)

**Goal:** Add `GSTExportMaterial.build` (P3), which returns verified material bytes with the existing `uid=` kept, without touching the target.

**Files:**
- `addons/goshade_turbo/io/gst_export_material.gd` (`build`, `reload_cached`, uid rewrite helper; `write` unchanged in this phase).
- `tests/test_export_material.gd` (new `build` tests).

**Tests first:**
- `build` bytes equal the bytes `write` produces for the same stack, shader and `old_defaults`, apart from the `[gd_resource]` `uid=` value (clouds, a no-texture stack, a stack with a user-set non-texture param on disk).
- An existing `_material.tres` with `uid="uid://..."`: `build` bytes carry that uid (decision 52, material uid).
- First build (no material on disk): uid outcome matches phase `1` `uid_user_save`.
- `build` leaves the target `_material.tres` bytes and modified time unchanged.
- `user://gst_export_material_staging.tres` does not exist after `build`, success or failure.
- `build` refuses a missing shader (moved from `test_material_write_refuses_a_missing_shader` in phase `5`).

**Verification:** unit wrapper on `4.4` and `4.7`.

**Exit criteria:** tests pass; existing export tests unchanged and passing.

**Blockers:** G1.

**Wired-by:** phase `5`.

## Phase 5: Export as a staged pair

**Status:** committed (2026-12-18)

**Goal:** `GSTExport.write` stages, verifies and replaces the shader then the material through `GSTSafeWrite`, rolls back on any failure, and the panel reports a refusal through the existing `Export` branch.

**Files:**
- `addons/goshade_turbo/io/gst_export.gd` (P4 order; result drops `material_ok`/`material_reason`; docstring `:16-23` rewritten; `leftover_backups` key, B4).
- `addons/goshade_turbo/io/gst_export_material.gd` (remove `write` and its probe `:57-65`; cache reload only through `reload_cached`).
- `addons/goshade_turbo/ui/gst_main_panel.gd` (`:2015-2022`: remove the `material_ok` branch and `Material not written`; success path calls `update_file` on both targets and `_refresh_exported_shader`; B4 leftover-backup message).
- `tests/test_export_staging.gd` (new, decision 52 fault matrix).
- `tests/test_export_material.gd` (`:201`, `:385`, `:431`, `:445` to `ok`/`reason`; `:298-307` rewritten to `ok == false` and shader bytes unchanged; `:312` to `build`).
- `tests/run_export_render_checks.gd` (`:560` builds the old material through `build` and writes its bytes).
- `tests/gst_editor_smoke.gd` (selector `6`: refusal check; `_cleanup_phase6_files` removes `.gst_tmp`/`.gst_bak` of both targets).
- `tests/gst_editor_apply_smoke.gd` (cleanup removes `.gst_tmp`/`.gst_bak`).

**Tests first (`tests/test_export_staging.gd`):**
- For each of: both targets exist, shader only, material only, neither:
  - faults `stage` `1`/`2`, `verify` `1`/`2`, `rename` `1`-`4` (those that apply): `ok == false`, reason names the step, both targets byte-identical to before (absent stays absent), no `.gst_tmp`, no `.gst_bak`.
  - retry with `clear_fault()`: `ok == true`, new shader and material on disk.
- Fault `restore` after `rename 3`: `.gst_bak` files remain, reason names each; retry refuses naming them (decision 51); after removing them by hand, retry succeeds.
- First export to a new path with any fault: neither target exists afterwards.
- Leftover `.gst_tmp` beside a target: export succeeds and removes it.
- Re-export keeps the existing `_material.tres` `uid=`.
- Overwrite confirmation and `old_defaults` behavior unchanged (existing `test_export_material.gd`, `test_overwrite_check.gd`).
- B3: read-only target behaves per the accepted resolution.

**Tests first (editor smoke `6`):** fault `stage` `2` set through `GSTSafeWrite.fault`; Export shows `reason` under `Export`; the shader file bytes are unchanged; fault cleared afterwards.

**Verification:** unit wrapper on `4.4` and `4.7`; export harness on `4.7` Compatibility, Mobile, Forward+; editor smoke `6` and `ui_apply` on `4.4`.

**Exit criteria:** all pass; `grep -rn "material_ok\|material_reason\|Material not written" addons tests` returns nothing; `GSTExportMaterial.write` has no caller.

**Blockers:** none. G1 clear after phase `2`; B3 applies (phase `1`) and its refusal lives in `GSTSafeWrite.preflight` (phase `3`).

**Wires:** `GSTSafeWrite` and `GSTExportMaterial.build` from `GSTExport.write`.

**Fault seam use:** every test and smoke that sets `GSTSafeWrite.fault` calls `GSTSafeWrite.clear_fault()` first; the call counters span the process (phase 3 review).

## Phase 6: missing_params through load, header and reopen

**Status:** committed (2026-12-18)

**Goal:** A missing texture's path stays on the layer as `missing_params` through `GSTStackIO.load`, `GSTHeader.parse` and the export header, and setting the param clears it.

**Files:**
- `addons/goshade_turbo/model/gst_layer.gd` (`var missing_params: Dictionary = {}`, not `@export`; `_set` on a texture param erases its entry).
- `addons/goshade_turbo/io/gst_stack_io.gd` (`_erase_missing_params` fills `missing_params`; `missing_textures` unchanged).
- `addons/goshade_turbo/io/gst_header.gd` (`_params_from_json` takes the layer and fills `missing_params`; `_params_to_json(layer)` writes the missing path as the value).
- `tests/test_missing_params.gd` (new).

**Tests first:**
- Load the `tests/test_stack_io.gd` missing-texture `.tres`: param unset, `missing_params == {"image": <path>}`, `missing_textures` unchanged.
- Header with a missing texture path: parse fills `missing_params`; `GSTHeader.serialize` writes the same path back; header text byte-identical across parse and serialize.
- Export of a stack with a `missing_params` entry, then `GSTExport.reopen`: entry kept; `GSTOverwriteCheck.check` reports `differs == false`.
- Codegen treats the param as unset: generated body equals the body with the param erased.
- `layer.set(&"image", texture)` erases the entry; setting a non-texture param leaves it.
- `missing_params` is absent from `GSTLayer.get_property_list()` storage entries (`tests/test_document_fingerprint.gd` stays green).

**Verification:** unit wrapper on `4.4` and `4.7`; golden `81` unchanged.

**Exit criteria:** tests pass; no golden fixture diff.

**Blockers:** G1.

## Phase 7: missing_params write-back on save and recovery

**Status:** ready to commit

**Goal:** `GSTStackIO.save` and `GSTDocumentRecovery.write_record` write each `missing_params` entry back into the `.tres` as an `[ext_resource]` and a `params` reference.

**Files:**
- `addons/goshade_turbo/io/gst_stack_io.gd` (P5: `save` does the staged write-back through `GSTSafeWrite`, B1 as amended).
- `addons/goshade_turbo/ui/gst_document_recovery.gd` (`write_record` calls `GSTStackIO.save`).
- `addons/goshade_turbo/io/gst_export_material.gd` (`header_uid`/`set_header_uid` made public for the stack save).
- `tests/test_missing_params.gd`.
- `addons/goshade_turbo/ui/gst_main_panel.gd` (phase 7 review: show a save `reason` on `ok = true`).

**Amendment (phase 5 review):** also add a `remove` fault step to `GSTSafeWrite.fault` (fails the `n`th `.gst_bak` removal in `finish`; `addons/goshade_turbo/io/gst_safe_write.gd`) and a B4 test in `tests/test_export_staging.gd`: export succeeds, `leftover_backups` names the `.gst_bak`, `reason` holds `was not removed`, the next export refuses naming it.

**Tests first:**
- Load, save, reload: the path is in `missing_textures` again and in `missing_params`.
- Saved text: one `[ext_resource type="Texture2D" path=...]` per entry, no `uid=` attribute, id distinct from every `ResourceSaver` id; `load_steps` per phase `1` result.
- Two layers each with a missing texture, one layer with two: all entries survive.
- A stack with no entry: saved bytes equal `ResourceSaver.save` output alone (B1).
- Write-back fault (stage, verify, rename) through the `GSTSafeWrite` hook: the `.tres` holds the `ResourceSaver.save` output intact, no `.gst_tmp` left, `save` returns `ok = false` naming the step; a retry with the hook cleared writes the entries (B1).
- Recovery: `write_record` then `load_all` on a `user://` dir: the recovered stack holds the entry.
- The texture file restored on disk: reload resolves it, `missing_params` empty, `missing_textures` empty.

**Verification:** unit wrapper on `4.4`, `4.6.2`, `4.7` (injected text format is engine-dependent); editor smoke `tabs_recovery` on `4.4`.

**Exit criteria:** tests pass on all three engines.

**Blockers:** G1.

**Wires:** the staged write-back from `GSTStackIO.save`; `GSTDocumentRecovery.write_record` calls `GSTStackIO.save`.

## Phase 8: missing_params through duplicate, undo and fingerprint

**Status:** committed (2026-12-18)

**Goal:** Duplicate copies `missing_params`, undo of a texture set restores it, and the document fingerprint covers it.

**Files:**
- `addons/goshade_turbo/model/gst_stack_ops.gd` (`duplicate_layer`: `copy.missing_params = original.missing_params.duplicate()`).
- `addons/goshade_turbo/ui/gst_undo.gd` (`commit_property_change` undo re-adds the entry, per B2).
- `addons/goshade_turbo/ui/gst_document.gd` (`compute_fingerprint` gains `missing_params=` per layer; doc comment lists it).
- `addons/goshade_turbo/ui/gst_inspector_column.gd` (B2: record the entry at gesture begin, pass it to commit, re-add on no-op).
- `tests/test_missing_params.gd`.

**Tests first:**
- Duplicate a layer with an entry: copy holds an equal, separate dictionary.
- Remove-layer undo: reinserted layer keeps its entry.
- Set the texture through the `commit_property_change` path, undo: param key absent, entry back, fingerprint equals the saved baseline; redo clears it again.
- No-op gesture on a missing texture row leaves the entry (B2).
- Fingerprint changes when an entry is added or removed.

**Verification:** unit wrapper on `4.4` and `4.7`; editor smoke `ui_texture_param`, `ui_texture_property`, `tabs_native` on `4.4`.

**Exit criteria:** tests and smoke pass.

**Blockers:** none.

## Phase 9: Docs, canon and release notes

**Status:** ready to commit

**Goal:** Record the v0.3.1 contracts in user docs, canon and a release-note draft.

**Files:**
- `docs/canon/codegen.md:70` (material failure rule: export now refuses and restores the pair; phase 5 review).
- `docs/dev/V0_3_1_RELEASE_NOTES.md` (new: missing texture references survive save, reopen and export; export replaces shader and material together or not at all; `.gst_bak` recovery by hand; `GSTExport.write` result keys removed).
- `docs/USAGE.md` (`:174-175` missing image keeps its path; `:255-256` replace the `Material not written` text with the refusal and `.gst_bak` behavior).
- `docs/TESTING.md` (file fact probe command, `file_facts` selector, fault seam note, new unit files).
- `docs/canon/naming.md` (`<target>.gst_tmp`, `<target>.gst_bak`, `user://gst_export_material_staging.tres`).
- `docs/canon/stack-model.md` (`missing_params`, runtime only, written back on save).
- `docs/canon/codegen.md` (header writes a missing texture's path).
- `docs/canon/editor-ui.md` (export refusal message; no partial pair).
- `docs/canon/design-rules.md` (export changes both files or neither).
- `docs/canon/testing.md` (fault seam, probes).
- `docs/canon/INDEX.md` (source ref `V0_3_1 d<n>`; supersedes: `V0_3_1 d49` amends decision 27 `V0_2 d27`; `V0_3_1 d50` amends `V0_3 plan P14`).
- `docs/dev/CURRENTNESS_AUDIT.md` (tick the three findings at `:121-123`, with commits).
- `docs/dev/EDITOR_SMOKE.md` (entry recording the rewrite of `test_write_reports_a_material_save_failure_without_failing_the_shader`, design Contracts touched).

**Verification:** `grep -rn "Material not written\|material_ok" docs README.md addons/goshade_turbo/README.md` returns only release-note and history lines; no em-dash or banned README word in changed lines.

**Exit criteria:** greps clean; canon cites each new rule's source.

**Blockers:** none.

## Phase 10: Version matrix

**Status:** committed (2026-12-18)

**Goal:** Prove v0.3.1 on `4.4`, `4.6.2`, `4.7`.

**Files:** `docs/dev/EDITOR_SMOKE.md` (evidence).

**Verification:**
- Unit wrapper on `4.4`, `4.6.2`, `4.7`.
- `run_file_fact_probe.gd` on each engine; values match the phase `1` table.
- `run_export_render_checks.gd` on each engine with Compatibility, Mobile, Forward+.
- Editor smoke `6`, `ui_apply`, `tabs_recovery`, `ui_texture_param`, `file_facts` on `4.4` and `4.7`.
- Render, motion and tap probe runners are not re-run: codegen is unchanged, proven by golden `81` with no fixture diff.
- Coverage:

| Design item | Covered by |
|---|---|
| missing texture survives save and reload | `tests/test_missing_params.gd` (phase `7`) |
| missing texture survives export header and Reopen | `tests/test_missing_params.gd` (phase `6`) |
| duplicate, set, undo, fingerprint baseline | `tests/test_missing_params.gd` (phase `8`) |
| recovery record keeps the reference | `tests/test_missing_params.gd` (phase `7`) |
| fail stage, verify, rename N: targets unchanged, retry succeeds | `tests/test_export_staging.gd` |
| fail restore: `.gst_bak` named, retry refuses | `tests/test_export_staging.gd` |
| first export with a fault leaves no target | `tests/test_export_staging.gd` |
| re-export keeps material `uid=` | `tests/test_export_staging.gd`, `file_facts` |
| panel refusal on material staging failure | editor smoke `6` |
| editor scan ignores `.gst_tmp`/`.gst_bak` | `file_facts` |

**Added (phase 7 review):** an editor run saves a new stack with a missing texture, calls `update_file`, and records whether the `.tres` header gets a `uid=` (a `user://` staging save writes none).

**Added (phase 9 review):** reword the `docs/dev/SPIKE_NOTES.md` `## v0.3.1 file facts` `readonly_file` row to "backup keeps the read-only attribute" and tick its audit entry.

**Exit criteria:** every run exits `0` with no `ERROR:`, `SCRIPT ERROR` or `Parse error` line outside the probes; `project.godot` `config/features` reads `"4.4"`; no manifest churn. Version bump and tag are outside this plan.

**Blockers:** none.

## Cross-cutting concerns

### GSTExport.write result contract
- What changes: `material_ok`, `material_reason` removed; any failure is `ok = false` with `reason`; `material_path` on success; `leftover_backups` (B4) (phase `5`).
- Affects: `ui/gst_main_panel.gd` export and Apply (`_export_stack_to_path`), `tests/test_export_material.gd`, `tests/run_export_render_checks.gd`, sandbox export scripts (read neither removed key).
- Ordering: contract, panel and tests change in one phase (`5`); the panel reads `material_ok` and errors at runtime on a missing key.
- Rollback: revert phase `5` as one commit.

### GSTExportMaterial public surface
- What changes: `build` and `reload_cached` added (phase `4`); `write` removed (phase `5`, P3).
- Affects: `GSTExport.write`, `tests/run_export_render_checks.gd:560`, `tests/test_export_material.gd:312`.

### Export output files on disk
- What changes: `<target>.gst_tmp` exists during an export; `<target>.gst_bak` exists during replace and stays after a failed restore. Export refuses while a `.gst_bak` exists (decision 51).
- Affects: user project folders, the editor `FileSystem` dock (phase `2` checks the scan), `tests/gst_editor_smoke.gd` and `tests/gst_editor_apply_smoke.gd` cleanup, `docs/canon/naming.md`.
- Behavior change for users: a failed material write no longer leaves a new shader beside the old material; the export refuses and both files keep their previous bytes.
- Unverified until phase `2`: the editor reacting to the shader file being replaced then restored during a rolled-back export.

### Material uid
- What changes: re-export writes the existing `_material.tres` `uid=` into the staged text (phase `4`).
- Affects: every scene Apply assigned the material to; the editor uid cache (`update_file` after rename, phase `5`).
- Rollback: a reverted build writes a material at its final path as v0.3.0 did.

### Stack .tres format and fingerprint
- What changes: no new property. A missing texture keeps its `[ext_resource]` and `params` reference through save (phase `7`), the form it had before the file went missing. `compute_fingerprint` gains `missing_params=` (phase `8`).
- Affects: `GSTStackIO`, `GSTDocumentRecovery` records, document dirty state.
- Verified in phase `1`: `load_steps` written on `4.4` only; a stale or absent count loads with no `ERROR:` on all three engines.
- v0.3.0 loading a v0.3.1-saved stack with a missing texture reads it as v0.3.0 reads any missing texture (same text form).

### Header format (on-the-wire)
- What changes: a missing texture param writes its path instead of being absent (phase `6`). Same JSON form as a resolved texture; no schema change, `SCHEMA_VERSION` unchanged.
- Affects: `GSTOverwriteCheck` (re-codegen of a parsed header stays byte-identical, tested phase `6`), Apply's re-export check.
- Golden fixtures unaffected: no recipe or sandbox stack references a missing texture.

### Shared editor state and undo
- What changes: `commit_property_change` undo re-adds a `missing_params` entry (phase `8`); per B2 its signature gains a trailing optional argument and the inspector column records the entry at gesture begin.
- Affects: every native property gesture on a texture row.

### Test seam
- `GSTSafeWrite.fault` is a static var read on every export. Tests and smokes call `clear_fault()` in teardown; a leaked fault fails exports in later tests of the same process.

### Generated files and release configuration
- `io/gst_safe_write.gd.uid` is Godot-generated; commit it, never hand-edit. `GSTSafeWrite` is a new `class_name`: re-import before `-s` runs; CI already runs `--import` (`.github/workflows/tests.yml:32`).
- `project.godot` `config/features` stays `"4.4"`; no API newer than `4.4` (`FileAccess.set_read_only_attribute`, `get_read_only_attribute`, `static var` exist in `4.4`; phase `1` confirms by running on `4.4`).
- No version bump, tag or release here.
