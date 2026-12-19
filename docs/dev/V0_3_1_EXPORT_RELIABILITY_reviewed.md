# v0.3.1 export reliability - Design
Status: reviewed
Audited by the design-reviewer 2026-12-18 against `docs/canon/design-rules.md` and the code at `04f06c5`; 3 owner decisions open.
Intent: an export or a stack save never loses a texture reference or leaves a broken or mismatched shader and material pair on disk.

Scope set by the owner 2026-12-18: preserve unresolved texture references; stage and verify shader and material writes; recover the previous pair on failure; regression tests for failed writes and retries. Source findings: `docs/dev/CURRENTNESS_AUDIT.md` `## Post-release findings (v0.3.0)`. Decisions 45, 47 and 48 (`docs/dev/V0_3_DESIGN_reviewed.md` `## Deferred to v0.3.1`) are not in this doc. Decision numbers continue from 48.

## Problem

- `io/gst_stack_io.gd:142` `_erase_missing_params` erases a texture param whose file is missing on load. The path is reported once in the Open message, then the next `GSTStackIO.save` writes the stack without it. The same happens on Reopen Shader: `GSTHeader.parse` leaves the param unset, so the next export header drops the path.
- `io/gst_export.gd:37` opens the existing `.gdshader` with `FileAccess.WRITE`, which truncates it before `store_string`. A failed write leaves it empty or partial.
  - Unverified mitigation: the editor setting `filesystem/on_save/safe_save_on_backup_then_rename` routes editor `FileAccess` writes through a backup and rename. Its default and whether it covers plugin `FileAccess.open` calls on 4.4/4.6.2/4.7 are unverified. The fix below does not depend on it.
- `io/gst_export.gd:46` writes the shader, then calls `GSTExportMaterial.write`. A material failure leaves the new shader beside the old `_material.tres`; the panel reports `Material not written: <reason>` (`ui/gst_main_panel.gd:2022`) and keeps the half-written pair.

## Design

### Decision 49: unresolved texture references survive load, save, reopen and export
- Amends decision 27 (`docs/dev/V0_2_DESIGN.md`): a missing texture still leaves the uniform unset and reports the path; the path is no longer dropped on the next save or export.
- `GSTLayer` gains a runtime field `missing_params: Dictionary` (param name -> missing path). Not an `@export`, not written by `ResourceSaver` directly.
- `GSTStackIO.load` (`_erase_missing_params`) and `GSTHeader.parse` (`_params_from_json`, which then takes the layer) fill it where they leave a texture param unset today. `missing_textures` reporting stays as is.
- `GSTStackIO.save` writes each `missing_params` entry back into the `.tres` text after `ResourceSaver.save`: one `[ext_resource type="Texture2D" path=...]` line and an `ExtResource` reference as that param's key in the layer's `params` dictionary. Precedent: `GSTExportMaterial._keep_only_params` rewrites saved text.
  - The injected ext_resource `id` must not collide with any id `ResourceSaver` wrote. No `uid=` attribute (the file is missing).
  - The `load_steps` count in the `[gd_resource]` line: whether 4.4/4.6.2/4.7 write it and whether a wrong count loads is unverified. The test phase checks the round trip on all three engines.
- `GSTDocumentRecovery.write_record` (`ui/gst_document_recovery.gd:61`) calls `ResourceSaver.save` directly. It applies the same `missing_params` injection, so a recovered document keeps the reference; recovery load already goes through `GSTStackIO.load` (`ui/gst_document_recovery.gd:169`).
- The export header writes the missing path as the param's value, the same JSON form a resolved texture uses. `GSTHeader._params_to_json` takes the layer, not only `layer.params`.
- `GSTLayer._set` on a texture param erases that param's `missing_params` entry. Texture params cannot be param-linked (`model/gst_stack_ops.gd:15`), so no link path touches it.
- Undo of that set restores the entry: `GSTUndo.commit_property_change` today binds `erase_param_value` as the undo for an absent param (`ui/gst_undo.gd:834`), which leaves `missing_params` cleared. When the target holds a `missing_params` entry for `property_name`, the undo method erases the `params` key and re-adds the entry.
- Duplicate layer: `GSTStackOps.duplicate_layer` (`model/gst_stack_ops.gd:80`) copies fields one by one; it gains `copy.missing_params = original.missing_params.duplicate()`. Remove-layer undo reinserts the same instance (`ui/gst_undo.gd:236`), so the entry survives without change.
- `GSTDocument.compute_fingerprint` (`ui/gst_document.gd:154`) covers every field of the on-disk schema; `missing_params` is now on disk, so it gains a `missing_params=` part. `tests/test_document_fingerprint.gd` reads stored properties only and does not catch this field; the decision 52 tests do.
- Codegen, preview and the exported material treat the param as unset (current behavior). When the file comes back, the next open resolves it.
- No new UI. The Open/Reopen/Recipes message already lists the missing paths.
- Rejected: today's erase on load (decision 27 as built), which drops the user's reference on the next save while the file is only temporarily missing.

### Decision 50: stage and verify before replacing anything
- Amends V0_3 plan P14 (`GSTExport.write` writes the material after a successful shader write): a material failure is now an export failure.
- Resolved (owner 2026-12-18): shader first. Stage, verify, back up and replace the shader; then build, stage, verify and replace the material from the shader on disk. A material failure restores the shader from its `.gst_bak`. Verify loads the `user://` staging `.tres` and byte-compares the `.gst_tmp` to it.
- Shader text goes to `<path>.gst_tmp` and is verified by reading it back byte-equal to the codegen output.
- The staged material text keeps the `uid=` of the existing `_material.tres` header. A material saved to a `user://` staging path is assigned a uid for that path, so without this a re-export changes the material's uid under every scene Apply assigned it to. A first export keeps the uid `ResourceSaver` wrote. Unverified on 4.4/4.6.2/4.7 whether a `user://` save writes a uid at all; the test phase records it.
- Any staging or verify failure removes every `.gst_tmp` and refuses the export with a reason. Neither target file changes. This replaces today's "shader written, material not written" outcome.
- The overwrite check and `old_defaults` read happen before staging, as today.
- `GSTExportMaterial.write` drops its writability probe (`io/gst_export_material.gd:57-65`); a failed staging save covers it. Its in-cache reload (`io/gst_export_material.gd:78-79`) moves to after the material rename.
- Rejected: relying on `filesystem/on_save/safe_save_on_backup_then_rename`, whose coverage of plugin `FileAccess.open` calls is unverified and which cannot make two files change together.

### Decision 51: replace as a pair, roll back on failure
- Order (per file, shader then material, decision 50): rename each existing target to `<target>.gst_bak`, rename each `.gst_tmp` over its target, then remove the `.gst_bak` files.
- A failed rename restores every target from its `.gst_bak` and removes the `.gst_tmp` files. The reason names the step and the path.
- A failed restore leaves the `.gst_bak` files in place and the reason names them, so the user can recover by hand.
- Restoring a target that was already replaced renames its `.gst_bak` over the new file. `DirAccess.rename_absolute` overwrites an existing destination on Windows/Godot 4.4 (verified, `ui/gst_document_recovery.gd:300-303`). 4.6.2, 4.7 and non-Windows behavior are checked in the test phase.
- Resolved (owner 2026-12-18): remove a leftover `.gst_tmp`; refuse the export while a `.gst_bak` exists beside a target, naming it. Nothing deletes the user's previous file.
- After a successful replace the panel calls `EditorFileSystem.update_file` on both targets and `_refresh_exported_shader` on the shader (`ui/gst_main_panel.gd:2111`), as today.
- Resolved (owner 2026-12-18): dropped from v0.3.1. `GSTStackIO.save` keeps its current write path; it still writes `missing_params` back (decision 49).
- Amended (owner 2026-12-18, phase 7 review): when any layer has a `missing_params` entry, `GSTStackIO.save` and `GSTDocumentRecovery.write_record` save to a `user://` staging `.tres`, inject the entries there, carry the existing target's header `uid=`, then replace the target through `GSTSafeWrite` (`preflight`, `stage_bytes`, `replace`, `finish`). A failure leaves the previous file byte-unchanged. A stack with no entry keeps the single `ResourceSaver.save`.
- Rejected: renaming each `.gst_tmp` straight over its target with no `.gst_bak`, which leaves no previous file to restore when the second rename fails.

### Decision 52: regression tests drive failures through a seam
- `GSTExport` and `GSTStackIO` route file operations through one static helper (`io/gst_safe_write.gd`) with a test-only fault hook (fail stage, fail verify, fail rename N, fail restore).
- An injected fault returns an error code and prints no `ERROR:` line: the unit wrapper fails on any (`tests/run_codegen_tests.gd:9`).
- Tests per fault:
  - Fail stage, fail verify, fail rename N: target bytes unchanged, no `.gst_tmp` and no `.gst_bak` left, reason names the step. A retry with the hook cleared succeeds and writes the new pair.
  - Fail restore: the `.gst_bak` files remain, the reason names each one. A retry follows the leftover-file decision in decision 51.
  - First export to a new path with a fault: no target file exists afterwards.
- Missing texture round trip: load a stack with a missing texture, save, reload, the reference is still there; same through export header and Reopen. Duplicate layer keeps the entry; setting the param clears it; undo restores it and the fingerprint returns to the saved baseline; a recovery record keeps it.
- Material uid: a re-export keeps the existing `_material.tres` `uid=`.
- The panel test covers the refusal message on a material staging failure.
- Rejected: forcing real filesystem failures only (the directory-at-path trick of `tests/test_export_material.gd:301`), which cannot fail rename N or the restore step.

## Contracts touched
- `GSTExport.write` result: `material_ok`/`material_reason` removed; any failure is `ok = false` with `reason`. `material_path` stays on success. Docstring at `io/gst_export.gd:16-23` rewritten.
- `ui/gst_main_panel.gd:2015-2022`: the `material_ok` branch and the `Material not written` text go; a refusal uses the existing `not result["ok"]` branch (`ui/gst_main_panel.gd:2010-2012`), which shows `reason` under `Export`. Apply rides the same path through `_export_stack_to_path`.
- Tests that assert current behavior:
  - `tests/test_export_material.gd` `test_write_reports_a_material_save_failure_without_failing_the_shader` (lines 298-307) asserts `ok == true` and `material_ok == false`; it is rewritten to assert `ok == false` and the shader unchanged.
  - `tests/test_export_material.gd` lines 201, 385, 431, 445 read `material_ok`/`material_reason`; they move to `ok`/`reason`.
  - `docs/dev/EDITOR_SMOKE.md` entry for that test (line 5544) is a results log; a new entry records the rewrite.
- `GSTExportMaterial.write` precondition and cache reload (decision 50).
- `GSTLayer.missing_params` (runtime only, no `.tres` property). Touches `GSTHeader._params_from_json`/`_params_to_json`, `GSTStackIO._erase_missing_params`, `GSTStackOps.duplicate_layer`, `GSTUndo.commit_property_change`, `GSTDocument.compute_fingerprint`, `GSTDocumentRecovery.write_record`.
- `.tres` and export header formats unchanged; a missing texture keeps the form it had before the file went missing.
- New sibling file names `<target>.gst_tmp` and `<target>.gst_bak` go into `docs/canon/naming.md`. `tests/gst_editor_smoke.gd` `_cleanup_phase6_files` and `tests/gst_editor_apply_smoke.gd` cleanup remove them.

## Edge cases
- Export to a new path: no `.gst_bak` step; rollback removes the new files.
- Shader exists, material does not (or the reverse): only the existing one is backed up.
- Target directory read-only: staging fails; the export refuses and nothing changes.
- Target file read-only, directory writable: outcome unverified. Windows can rename a read-only file, so the replace may succeed and the `.gst_bak` removal fail. The test phase records the outcome on Windows.
- A Godot editor filesystem scan seeing `.gst_tmp`/`.gst_bak`: unknown extensions are not imported. Unverified on 4.4/4.6.2/4.7.

## Out of scope
- `ui/gst_main_panel.gd` size (`2824` lines). Separate split.
- Decisions 45, 47, 48.
- Recovery autosave atomicity: `GSTDocumentRecovery._write_index` already writes `index.json` through temp and rename (`ui/gst_document_recovery.gd:304`). The record's stack file is written by `ResourceSaver.save` directly (`ui/gst_document_recovery.gd:61`) and stays that way; only the decision 49 injection is added there.

## Open questions
- None. Decisions 50 and 51 resolved by the owner 2026-12-18.

Ready for phase planning: yes
