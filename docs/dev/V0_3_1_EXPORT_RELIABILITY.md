# v0.3.1 export reliability - Design
Status: draft
Intent: an export or a stack save never loses a texture reference or leaves a broken or mismatched shader and material pair on disk.

Scope set by the owner 2026-12-18: preserve unresolved texture references; stage and verify shader and material writes; recover the previous pair on failure; regression tests for failed writes and retries. Source findings: `docs/dev/CURRENTNESS_AUDIT.md` `## Post-release findings (v0.3.0)`. Decisions 45, 47 and 48 (`docs/dev/V0_3_DESIGN_reviewed.md` `## Deferred to v0.3.1`) are not in this doc.

## Problem

- `io/gst_stack_io.gd:142` `_erase_missing_params` erases a texture param whose file is missing on load. The path is reported once in the Open message, then the next `GSTStackIO.save` writes the stack without it. The same happens on Reopen Shader: `GSTHeader.parse` leaves the param unset, so the next export header drops the path.
- `io/gst_export.gd:37` opens the existing `.gdshader` with `FileAccess.WRITE`, which truncates it before `store_string`. A failed write leaves it empty or partial.
  - Unverified mitigation: the editor setting `filesystem/on_save/safe_save_on_backup_then_rename` routes editor `FileAccess` writes through a backup and rename. Its default and whether it covers plugin `FileAccess.open` calls on 4.4/4.6.2/4.7 are unverified. The fix below does not depend on it.
- `io/gst_export.gd:46` writes the shader, then calls `GSTExportMaterial.write`. A material failure leaves the new shader beside the old `_material.tres`; the panel reports `Material not written: <reason>` (`ui/gst_main_panel.gd:2022`) and keeps the half-written pair.

## Design

### Decision 49: unresolved texture references survive load, save, reopen and export
- `GSTLayer` gains a runtime field `missing_params: Dictionary` (param name -> missing path). Not an `@export`, not written by `ResourceSaver` directly.
- `GSTStackIO.load` and `GSTHeader.parse` fill it where they leave a texture param unset today. `missing_textures` reporting stays as is.
- `GSTStackIO.save` writes each `missing_params` entry back into the `.tres` text as an `[ext_resource type="Texture2D" path=...]` line and an `ExtResource` reference on the param, after `ResourceSaver.save`. Precedent: `GSTExportMaterial._keep_only_params` rewrites saved text.
- The export header writes the missing path as the param's value, the same JSON form a resolved texture uses.
- Setting the param through the inspector, a param link or undo clears its `missing_params` entry. Duplicate layer copies the dictionary. Undo snapshots include it.
- Codegen, preview and the exported material treat the param as unset (current behavior). When the file comes back, the next open resolves it.
- No new UI. The Open/Reopen/Recipes message already lists the missing paths.

### Decision 50: stage and verify before replacing anything
- `GSTExport.write` builds both outputs before touching the target paths:
  - Shader text to `<path>.gst_tmp`.
  - Material through `ResourceSaver.save` to a `user://` staging `.tres`, then its filtered text to `<material_path>.gst_tmp`.
- Verify each staged file before any rename: the shader file reads back byte-equal to the codegen output; the material file loads with `ResourceLoader.load(..., CACHE_MODE_IGNORE)` as a `ShaderMaterial`.
- Any staging or verify failure removes every `.gst_tmp` and refuses the export with a reason. Neither target file changes. This replaces today's "shader written, material not written" outcome.
- The overwrite check and `old_defaults` read happen before staging, as today.

### Decision 51: replace as a pair, roll back on failure
- Order after staging: rename each existing target to `<target>.gst_bak`, rename each `.gst_tmp` over its target, then remove the `.gst_bak` files.
- A failed rename restores every target from its `.gst_bak` and removes the `.gst_tmp` files. The reason names the step and the path.
- A failed restore leaves the `.gst_bak` files in place and the reason names them, so the user can recover by hand.
- `DirAccess.rename_absolute` overwrites an existing destination on Windows/Godot 4.4 (verified, `ui/gst_document_recovery.gd:301-303`). Cross-engine behavior is checked in the test phase.
- On the next export, a leftover `.gst_tmp` or `.gst_bak` beside the target is removed before staging.
- `GSTStackIO.save` uses the same stage, verify, rename path for the `.tres`.

### Decision 52: regression tests drive failures through a seam
- `GSTExport` and `GSTStackIO` route file operations through one static helper (`io/gst_safe_write.gd`) with a test-only fault hook (fail stage, fail verify, fail rename N, fail restore).
- Tests per fault: target bytes unchanged, no `.gst_tmp` left, reason names the step; a retry with the hook cleared succeeds and writes the new pair.
- Missing texture round trip: load a stack with a missing texture, save, reload, the reference is still there; same through export header and Reopen.
- The panel test covers the refusal message on a material staging failure.

## Contracts touched
- `GSTExport.write` result: `material_ok`/`material_reason` removed; any failure is `ok = false` with `reason`.
- `GSTLayer.missing_params` (runtime only, no `.tres` property).
- `.tres` and export header formats unchanged; a missing texture keeps the form it had before the file went missing.
- Panel Export/Apply status text for the refused case.

## Edge cases
- Export to a new path: no `.gst_bak` step; rollback removes the new files.
- Shader exists, material does not (or the reverse): only the existing one is backed up.
- Target read-only: staging into the same directory succeeds but the rename fails; rollback restores.
- A Godot editor filesystem scan seeing `.gst_tmp`/`.gst_bak`: unknown extensions are not imported. Unverified on 4.4/4.6.2/4.7.

## Out of scope
- `ui/gst_main_panel.gd` size (`2824` lines). Separate split.
- Decisions 45, 47, 48.
- Recovery autosave (`ui/gst_document_recovery.gd`) already writes through temp and rename.

## Open questions
- None.
