# Phase 1 API spike results

Run 2026-09-07 against `Godot_v4.6.2-stable_win64.exe`. Source: `docs/dev/PLAN.md`, Phase 1 spike.

## Fix-pass update (2026-09-07): items (a)-(c) driven programmatically

Required fix 2 on the phase 1 review asked for items (a)-(c) to actually run
rather than stay carried forward as blocker B9. `addons/goshade_turbo/plugin.gd`
was temporarily rewritten to run the spike from `_enter_tree` (main screen
override, `EditorUndoRedoManager` round trip, a dock holding a `SubViewport`
running a fixed-color `ShaderMaterial`), launched with `godot --editor --path .`
from PowerShell, and self-quit via `get_tree().quit()` after recording results
to a scratch file. `plugin.gd` was restored to the `_enter_tree`/`_exit_tree`
skeleton immediately after. Full method-by-method detail is below; this
section states the final outcome.

Result: (a), (b), (c) all PASS. No `ERROR` lines appeared in the editor's
stdout for this run. B9 is closed; no blocker remains.

| Item | Result |
|---|---|
| (a) main screen tab (`_make_visible(true)` fires after `EditorInterface.set_main_screen_editor`) | PASS |
| (b) `EditorUndoRedoManager` round trip (`get_history_undo_redo(...).has_undo()`) | PASS |
| (c) `SubViewport` dock renders a `ShaderMaterial` on a `TextureRect` (readback center pixel `(1.0, 0.0, 0.0, 1.0)`) | PASS |
| (d) `group_uniforms L03_fbm;` compiles | PASS (unchanged, see below) |

## Fix-pass 3 update (2026-09-07): item (c) re-run with `TextureRect`

Required fix 1 on the phase 1 review (round 3) found that the fix-pass 2 run
of item (c) used a `ColorRect`, not the `TextureRect` `docs/dev/PLAN.md:74`
requires. `plugin.gd` was again temporarily rewritten to run only item (c)
from `_enter_tree`, launched with `godot --editor --path .` from PowerShell,
and self-quit via `get_tree().quit()` after printing the result to stdout.
`plugin.gd` was restored to the `_enter_tree`/`_exit_tree` skeleton
immediately after, byte-identical to the prior committed-candidate version.

Result: PASS with `TextureRect`. B9 stays closed.

## (d) `group_uniforms L03_fbm;` compiles

Status: PASS. Verified headless.

Method: a throwaway `-s` script built a `Shader` with `shader_type canvas_item;`, a `group_uniforms L03_fbm;` line, two `uniform` declarations under it (`l3_fbm_octaves`, `l3_fbm_gain`), a minimal `fragment()`, then called `get_shader_uniform_list()`.

Result: `uniform_count=2`, exit 0. Confirms the B3-resolution token (`group_uniforms L<position>_<function>;`, e.g. `L03_fbm`) compiles on 4.6.2, consistent with the planner's earlier verification (`docs/dev/PLAN.md`, Verified engine facts).

Script used (not committed, throwaway):

```gdscript
extends SceneTree

func _initialize() -> void:
	var code := "shader_type canvas_item;\n\ngroup_uniforms L03_fbm;\nuniform int l3_fbm_octaves : hint_range(1, 8) = 4;\nuniform float l3_fbm_gain : hint_range(0.2, 0.8) = 0.5;\n\nvoid fragment() {\n\tCOLOR = vec4(vec3(float(l3_fbm_octaves) * l3_fbm_gain), 1.0);\n}\n"
	var shader := Shader.new()
	shader.code = code
	var uniforms := shader.get_shader_uniform_list()
	print("uniform_count=", uniforms.size())
	if uniforms.size() > 0:
		quit(0)
	else:
		quit(1)
```

## (a) `_has_main_screen()` puts a tab next to 2D/3D/Script

Status: PASS. Verified in a real editor session (see "Fix-pass update" above).

Method: `plugin.gd` overrode `_has_main_screen() -> bool: return true`,
`_get_plugin_name() -> String: return "GoShade Turbo"`, and
`_make_visible(visible: bool)` to record when it was called with `true`.
After the plugin entered the tree and the editor had run several frames,
the spike called `EditorInterface.set_main_screen_editor("GoShade Turbo")`
and then checked the recorded flag.

Result: `_make_visible(true) fired after set_main_screen_editor=true`. The
editor registered the main screen tab and switching to it invoked
`_make_visible(true)` as expected. No error in the Output dock.

## (b) `EditorUndoRedoManager` round trip via `get_undo_redo()`

Status: PASS. Verified in a real editor session (see "Fix-pass update" above).

Method: created a throwaway `Resource`, set `resource_name = "before"`, then
`get_undo_redo().create_action("GST spike b")`,
`add_do_property(dummy, "resource_name", "after")`,
`add_undo_property(dummy, "resource_name", "before")`, `commit_action()`.
Checked `get_undo_redo().get_history_undo_redo(get_undo_redo().get_object_history_id(dummy)).has_undo()`.

Result: `dummy.resource_name after commit=after,
get_history_undo_redo(...).has_undo()=true`. The commit applied the do
property immediately and the object's undo history recorded an undo step.

## (c) `SubViewport` in an editor dock renders a `ShaderMaterial` on a `TextureRect`

Status: PASS. Verified in a real editor session (see "Fix-pass 3 update" above).
Re-run for fix-pass 3; the fix-pass 2 run used a `ColorRect`, which did not
match `docs/dev/PLAN.md:74`'s requirement of a `TextureRect`.

Method: `Control` dock added via `add_control_to_dock(DOCK_SLOT_RIGHT_UL, ...)`
holding a `SubViewport` (`render_target_update_mode = UPDATE_ALWAYS`, size
`64x64`) containing a `TextureRect` (`position = (0, 0)`, `size = (64, 64)`,
`stretch_mode = STRETCH_SCALE`) whose `texture` is a 64x64 `ImageTexture`
built from a solid-black `Image` and whose `material` is a `ShaderMaterial`
running a trivial `canvas_item` fragment shader that outputs solid red
regardless of the texture's own pixels (`COLOR = vec4(1.0, 0.0, 0.0, 1.0);`).
Waited 3 `process_frame`s, then read `sub_viewport.get_texture().get_image()`
and its center pixel (`get_pixel(32, 32)`).

Result: `image_null=false center_pixel=(1.0, 0.0, 0.0, 1.0)
expected=(1.0, 0.0, 0.0, 1.0) matched=true`. The `TextureRect`'s
`ShaderMaterial` overrode the source texture's black pixels and the readback
matched exactly; this is a non-headless run (`godot --editor --path .`),
consistent with the plan's verified `--headless` readback limitation.

## Summary

| Item | Result |
|---|---|
| (a) main screen tab | PASS, verified in a real editor session |
| (b) `EditorUndoRedoManager` round trip | PASS, verified in a real editor session |
| (c) `SubViewport` dock preview on a `TextureRect` | PASS, verified in a real editor session |
| (d) `group_uniforms L03_fbm;` compiles | PASS, verified headless |

Per the plan: "A failure here changes the design, not the code." All four
spike items pass on 4.6.2. B9 is closed; no blocker remains from the phase 1
spike.

## v0.3.1 file facts

Run 2026-12-18, headless, isolated `APPDATA` and `LOCALAPPDATA`, by `tests/run_file_fact_probe.gd` (plan `V0_3_1_EXPORT_RELIABILITY_reviewed-plan.md`, phase 1). Engines: `4.4` console build, `4.6.2` (`Godot_v4.6.2-stable_win64.exe`), `4.7` console build. Each run exits `0`, prints `run_file_fact_probe: PASS`, and leaves no `res://.gst_probe/` or `user://gst_file_fact_probe/`. `engine_errors` counts `ERROR:` lines in the item's output segment of a child process; the control item `raw_load_missing_control` (a missing `Texture2D` loaded with plain `ResourceLoader.load`) prints `2` on every engine, so the capture works.

| Item | 4.4 | 4.6.2 | 4.7 |
|---|---|---|---|
| `uid_user_save`: `uid=` in saved `[gd_resource]` line | no | no | no |
| same, saved to a new `res://` path | no | no | no |
| `staged_shader_ref`: shader `[ext_resource]` | `type="Shader" path="res://..."`, no `uid=` | same | same |
| same, shader `.uid` sidecar registered with `ResourceUID.add_id` | still no `uid=` | same | same |
| `uid_rewrite_load`: `uid=` inserted into the header, copied to `res://`, loaded | `ShaderMaterial`, shader set, path kept, `0` errors | same | same |
| `load_steps_written` | yes, `load_steps=8` | no | no |
| layer with empty `params` in saved text | `params = {}` line | no `params` line | no `params` line |
| layer block holds `id = &"<id>"` | yes (`2` of `2`) | yes | yes |
| `inject_load`, stale `load_steps`: injected missing `Texture2D` in a non-empty `params` (a) and in an empty-params layer (b), `GSTStackIO.load` | ok, path in `missing_textures`, `0` errors, both forms | same | same |
| `inject_exists_load`: injected existing texture, same two forms, plus plain `ResourceLoader.load` of form (a) | `Texture2D` set, `0` errors, both forms | same | same |
| `rename_over_existing` (`res://` and `user://`) | `OK`, destination holds source, source gone | same | same |
| `readonly_file`: rename read-only target away / rename file into its place | `OK` / `OK` | same | same |
| `readonly_file`: `DirAccess.remove_absolute` on the renamed read-only file | `Failed`, file remains, backup keeps the read-only attribute | same | same |
| `readonly_file`: rename a file directly over a read-only target | `Failed`, destination unchanged | same | same |
| `readonly_file`: `FileAccess.open(WRITE)` on a read-only file | `Can't open file` | same | same |
| `readonly_dir_attr`: `open(<dir>/x.gst_tmp, WRITE)` in a directory with the read-only attribute | opened | opened | opened |
| `denied_dir`: `open` after `icacls <dir> /deny %USERNAME%:(W)` | `Can't open file`, `0` errors | same | same |
| `failed_open_prints`: failed `FileAccess.open` prints `ERROR:` | no | no | no |

Decisions from the table:

- G1, `inject_load` and `inject_exists_load`: no `ERROR:` line and no load failure with a stale or absent `load_steps`. Decision 49 holds on all three engines.
- G1, `rename_over_existing`: `DirAccess.rename_absolute` overwrites on `4.4`, `4.6.2` and `4.7`. Decision 51 restore holds.
- G1, editor scan of `.gst_tmp` / `.gst_bak` and the `uid=` resolve after `EditorFileSystem.update_file`: not measurable headless, phase 2.
- B3 applies. Removing a read-only `.gst_bak` fails, and a rename over a read-only target fails, so phase 5 preflight refuses a read-only target with `<target> is read-only`.
- The saved material carries no `uid=` on any engine for a path without a registered uid. Phase 4 `build` must insert `uid=` into the `[gd_resource ...]` line when the existing material has one, not only replace; insertion loads cleanly (`uid_rewrite_load`). Whether the editor then resolves it is phase 2.
- `4.6.2` and `4.7` omit default-valued layer properties (`slots`, `label`, `enabled`, `param_links`, `unit`, `exposed`, empty `params`). The decision 49 write-back must insert a `params = {...}` line when the layer block has none, and replace the dictionary when it has one (`4.4`, or a non-empty `params`).
- A failed `FileAccess.open` prints no `ERROR:` line, so staging failure tests that cause a real open failure do not trip the unit wrapper.

### v0.3.1 editor file facts (phase 2)

Run 2026-12-18 by `GST_EDITOR_SMOKE=file_facts` (`tests/gst_editor_file_facts_probe.gd`), windowed `--editor --screen 0 --rendering-method gl_compatibility`, isolated project copies (`p2proj44`, `p2proj46`, `p2proj47`) after one warm-up launch, isolated `APPDATA` and `LOCALAPPDATA`. Probe files live in `res://gst_file_facts_probe/` (a dot folder is hidden from the scan), removed before quit. Engine `ERROR:`, `WARNING:`, `SCRIPT ERROR` and `Parse error` lines counted in each captured run: `0` on every engine. `0` `WARNING:` lines means the scene resolved the material by uid, not by Godot's text-path fallback, which logs a `WARNING:`. Each run exits `0`, `SMOKE SUMMARY pass=5 fail=0`.

| Item | 4.4 | 4.6.2 | 4.7 |
|---|---|---|---|
| `scan_ignores`: `x.gdshader.gst_tmp`, `.gst_bak`, `x_material.tres.gst_tmp`, `.gst_bak` after `EditorFileSystem.scan()` | PASS: no `.import`, no `.uid`, not listed (`listed=["x.gdshader"]`), `0` errors | PASS, same | PASS, same |
| `first_export_uid`: material staged in `user://` with `uid=` inserted, renamed into `res://`, `update_file` | PASS: `get_resource_uid` equals header uid, `ResourceUID.get_id_path` equals the material path | PASS, same | PASS, same |
| `reexport_uid`: scene references the material by uid; staged copy with the original `uid=` and a changed param renamed over it (target to `.gst_bak` first, then removed), `update_file` | PASS: scene loads (`CACHE_MODE_IGNORE`), material resolves to the path with the new param value, uid unchanged | PASS, same | PASS, same |
| `shader_sidecar`: `x.gdshader` renamed to `.gst_bak`, new file renamed in, `update_file` | PASS: `x.gdshader.uid` content unchanged, `get_resource_uid` unchanged, new content on disk | PASS, same | PASS, same |

- G1 (rewritten `uid=` resolves to the target path after `update_file`): holds on `4.4`, `4.6.2`, `4.7`.
- G1 (editor scan imports or errors on `.gst_tmp` / `.gst_bak`): holds, no import, sidecar or error on any engine.
- The material `uid=` was inserted by text into the `[gd_resource ...]` line; the staged save itself carries none (phase 1).
- Scope: the probe renames while the editor is idle between awaited frames. Editor reaction to a file replaced and restored mid-scan is not measured.
