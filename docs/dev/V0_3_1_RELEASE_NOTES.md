# GoShade Turbo v0.3.1 release notes

Status: final for tag `v0.3.1`. Source: `docs/dev/V0_3_1_EXPORT_RELIABILITY_reviewed.md` decisions 49 to 52, `docs/dev/V0_3_1_EXPORT_RELIABILITY_reviewed-plan.md` phases 1 to 10. `release.yml` creates the GitHub release with empty notes; paste the text below `## Changes to existing exports` there.

## Changes to existing exports

- `GSTExport.write` returns no `material_ok` or `material_reason`. Any failure is `ok = false` with `reason`. Indexing either key is a runtime error; `.get()` returns `null`. Success adds `leftover_backups`, an array of `.gst_bak` paths that could not be removed. `material_path` is unchanged.
- A material failure no longer leaves the new shader beside the old material. Export replaces both files or neither. Before: `Wrote <name>.gdshader. Material not written: <reason>`.
- Export stages the shader to `<name>.gdshader.gst_tmp`, verifies and replaces it, then builds the material from the shader on disk, stages it to `<name>_material.tres.gst_tmp`, verifies and replaces it. A `.gst_tmp` is removed on success and on failure.
- The export header writes the path of a texture whose file is missing, in the same form as a resolved texture. A shader exported from a stack with a missing texture carries the path; Reopen Shader restores it.
- Re-export keeps the `uid=` in the header of an existing `<name>_material.tres`. A scene that holds the material by uid keeps resolving it.

## New

- A missing texture file keeps its path on the layer through Open, Reopen Shader, Save, Export and the recovery copy. Before: the next Save or export dropped it. The uniform stays unset until the file exists; opening the stack again resolves it.
- Assigning a texture to the field replaces the kept path. Undo of that assignment restores it. Duplicate layer copies it.
- Export refuses with a reason when a target file is read-only: `<path> is read-only`. Nothing is written.
- Export refuses while `<target>.gst_bak` exists beside the shader or the material, and names it: `preflight: backup left by an earlier write, restore or delete it: <path>.gst_bak`. Nothing is deleted.
- A stack Save with a missing texture path stages the `.tres` and replaces the file only when the write verified. A failure leaves the previous file unchanged and shows `stack not saved to <path>, missing texture paths <paths> not written: <reason>`.
- The success message appends the leftover `.gst_bak` name when a backup could not be removed after both files were replaced. The export stands.

## File formats

- A missing texture is written as an `[ext_resource type="Texture2D"]` line with no `uid=` and an `ExtResource` reference in the layer's `params`. `.tres` and header formats are otherwise unchanged.
- Sibling files `<target>.gst_tmp` and `<target>.gst_bak` exist during a write. `user://gst_export_material_staging.tres` and `user://gst_stack_io_staging.tres` are the staging saves for the material and for a stack save with a missing texture.

## Compatibility

- Code that calls `GSTExport.write` and reads `material_ok` or `material_reason` breaks. The bundled `sandbox/` export scripts read neither key.
- The editor scan ignores `.gst_tmp` and `.gst_bak`: no import, no `.uid` sidecar, no error on `4.4`, `4.6.2`, `4.7` (`docs/dev/SPIKE_NOTES.md`, `### v0.3.1 editor file facts (phase 2)`).
- `DirAccess.rename_absolute` overwrites an existing file on `4.4`, `4.6.2`, `4.7` on Windows (`docs/dev/SPIKE_NOTES.md`, `## v0.3.1 file facts`).
- Tested on Godot `4.4`, `4.6.2`, `4.7`: unit tests, file fact probe, export render checks on Compatibility, Mobile and Forward+; editor smokes on `4.4` and `4.7` (`docs/dev/EDITOR_SMOKE.md`, v0.3.1 phase 10). CI `tests` has not run on the v0.3.1 commits; it runs on push.

## Recovering a `.gst_bak`

A `.gst_bak` stays only when a restore failed or a removal failed. It can be the only copy of the previous file.

1. Read the export message: it names each `.gst_bak` path.
2. To keep the previous file, rename `<target>.gst_bak` over `<target>`. To keep the current file, delete `<target>.gst_bak`.
3. Export again. Export refuses until no `.gst_bak` exists beside either target.

## Limits

- A read-only target file refuses the export. Clear the attribute. The check runs on Windows and macOS; Godot implements the read-only attribute on Windows, macOS, iOS and BSD only, so Linux has no such refusal. A read-only directory fails at staging and refuses the same way.
- A stack Save with a missing texture refuses while `<path>.gst_bak` exists; the same holds for Save as Recipe, which calls `GSTStackIO.save`. A Save with no missing texture is one `ResourceSaver.save` and is not staged.
- A recovery record's `<id>.tres.gst_bak` is not removed when the record is removed; a later write for that id refuses and names it.
- A first stack Save with a missing texture writes no `uid=` into the `.tres` header. Measured on `4.4`: the header stays without `uid=` after `EditorFileSystem.update_file` and after a scan.
- Such a stack is referenced by path only; GoShade holds no `uid://` reference to a stack. A later Save while a texture is still missing keeps the file without `uid=`. Unverified: whether a later Save with every texture resolved writes `uid=`.
- Unverified: editor reaction to a file replaced and restored during a scan. The probe renames while the editor is idle.
