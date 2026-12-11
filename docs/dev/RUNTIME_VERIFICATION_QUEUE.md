# Runtime Verification Queue

Last updated: 2026-12-11

The live list of systems that are code-complete or mostly shipped but still need real-run
confidence. Keep code/test facts separate from the manual check still owed, so stale TODOs
are easy to retire. Curate with `/claudhd:audit`.

---

## Active checks

### 1. Shader tabs in a real editing session (multi-document, human input)

**Why:** every phase 2 to 8 proof is a scripted editor run with synthetic input in an isolated project. Real OS input, a real user project with existing scenes, and the user's own editor settings have not been exercised by a person.

**Code checks already done:**
- `tabs_native`, `tabs_documents`, `tabs_ui`, `tabs_files`, `tabs_close`, `tabs_host`, and two-stage `tabs_recovery` pass on 4.4, 4.6.2, 4.7 (`docs/dev/EDITOR_SMOKE.md` "Shader tabs phase 8" through "review round 5 fix-now").
- Real confirmed Save and Quit plus fresh reopen restoration proven per version by the two-stage protocol.

**Manual check:**
- In your own project on 4.6.2 or 4.7: open two recipes and one saved stack as tabs, edit a color via the native popup on tab A, switch to tab B, press Ctrl+Z on B. Pass: only B's history moves; A's color is unchanged when you return.
- With tab A dirty and untitled, quit the editor and choose Save and Quit. Pass: the quit completes; reopening shows A as a dirty Untitled tab with the edit intact, and `.godot/editor/goshade_turbo/recovery/` holds one record until you Save or Discard it.
- Close a dirty tab with its x, choose Cancel, then Discard. Pass: Cancel keeps the tab and its dirty star; Discard removes only that tab and Ctrl+Z cannot bring it back.

**Close when:** all three pass once on a human-driven session on 4.6.2 or 4.7 and the result is recorded in `docs/dev/EDITOR_SMOKE.md`. If the quit was done with a color popup open, the `_save_external_data` deferred note in `docs/dev/CURRENTNESS_AUDIT.md` closes too.

---

### 2. Slider tuning pass (v0.1 release checklist, `docs/dev/DESIGN.md:159`)

**Why:** the only open release checklist item; a perception check no test can make.

**Code checks already done:**
- Every library block's params have ranges and defaults exercised by `tests/run_codegen_tests.gd` (21 baseline failures on ROADMAP.md excepted) and rendered by `tests/run_render_checks.gd` (81 stacks) on both renderers.
- `generative/cell_borders` (quick fix `6980a5a`) has no sandbox reference stack yet; `cellular_edges` now returns raw F2 - F1 and expects a downstream `smoothstep` or `band`.

**Manual check:**
- For each block in the picker, drag every slider end to end on the default preview image. Pass: a visible change across the whole range, no dead zone longer than a quarter of the range.
- Re-check `cellular_edges` followed by `band`, and `cell_borders` alone. Pass: edges visible at default params without hand-typing values.

**Close when:** the user ticks `docs/dev/DESIGN.md:159` and files any dead-range blocks as quick fixes or ideas.

---

### 3. `generative/cell_borders` reference stack

**Why:** the block compiles and renders in the 81-stack run only through generic per-entry coverage; no `sandbox/stacks` reference exists, so a visual regression would go unnoticed.

**Code checks already done:**
- `addons/goshade_turbo/library/generative/cell_borders.tres` compiles alone (per-entry test in `tests/run_codegen_tests.gd`), MIT `source_code_license` set, iq bisector attribution in the description.

**Manual check:**
- Add a `sandbox/stacks/cell_borders.tres` stack (cell_borders into band or smoothstep), run `tests/run_render_checks.gd --write-screenshots` once, inspect the PNG. Pass: thin uniform-width borders around Voronoi cells, no seams at grid boundaries.

**Close when:** the reference PNG is committed and the render run reports 82 stacks.

---

### 4. Recovery Mode prompt after test runs

**Why:** `godot --headless --path . --import` (README.md Tests prerequisite) leaves `.recovery_mode_lock` in the user data dir on Godot 4.4/4.6 (`main/main.cpp` `create_lock_file`, removed only 1s after the editor's first filesystem scan via `EditorNode::_sources_changed`; an `--import` run quits before that timer fires, and 4.4/4.6 also skip the `Main::cleanup()` removal 4.7 added). The next Project Manager launch then offers Recovery Mode on a project that never crashed.

**Code checks already done:**
- `tests/run_codegen_tests.gd`, `tests/run_render_checks.gd`, `tests/run_recipe_motion_checks.gd` each remove a stale `.recovery_mode_lock` at wrapper start and again before quit, printing one line when removed (2026-09-15 fix).
- README.md Tests section documents the lock and the manual delete path per OS.

**Manual check:**
- Run the README import step, then the unit wrapper, on 4.4. Then open the project from the Project Manager. Pass: no Recovery Mode prompt.

**Close when:** the user confirms no prompt on their next session.

---

### 5. Clouds recipe frame time, GoShade preview and exported scene (field taps phase 11)

**Why:** `FIELD_TAPS_reviewed.md` section 9 build exit check. `addons/goshade_turbo/recipes/clouds.tres` has one tapping filter (`slope_light`, `taps` `4`, nested product `4`) over a 6-layer closure; the cost of its 4 re-runs is unmeasured in the preview.

**Code checks already done:**
- Exported scene `sandbox/field_taps/clouds_scene.tscn` (shader `sandbox/field_taps/clouds.gdshader` from `GSTExport.write`, ramp bound to `clouds_day.tres` by hand), measured with `sandbox/field_taps/frame_time_probe.gd` (vsync off, 120 warmup frames, 600 measured), GPU `NVIDIA GeForce RTX 5070 Ti Laptop GPU`, Godot `4.4`, windowed, window and rect `1280x720`:
  - Compatibility (`opengl3`): `0.980 ms`, `1020.4 fps` (re-measured 2026-12-11 after the `clouds` retune; second run `0.983 ms`).
  - Forward+ (`vulkan`): `0.953 ms`, `1049.4 fps` (second run `0.960 ms`).
- Pass threshold `>= 60 fps` (`<= 16.7 ms`): both exported-scene results pass.

**Manual check (pending owner run, GoShade preview):**
- The panel has no frame readout (`grep -i fps addons/goshade_turbo` finds none), so measure with an `EditorScript` run from the Script editor (`File > Run`, `Ctrl+Shift+X`) while the stack is open and the preview is on screen. Before measuring, set `Editor Settings > Interface > Editor > Update Continuously` on, so the editor redraws every frame, and `Editor Settings > Interface > Editor > V-Sync Mode` to `Disabled`, so the measurement is not capped at the display refresh. Restore both afterwards. The script below disconnects itself through a shared Dictionary (a GDScript lambda captures locals by value; verified on `4.4` by the phase 11 review probe); the full editor run is unverified:

```gdscript
@tool
extends EditorScript

func _run() -> void:
	var state: Dictionary = {"frames": 0, "start": 0}
	state["cb"] = func() -> void:
		state["frames"] += 1
		if state["frames"] == 60:
			state["start"] = Time.get_ticks_usec()
		elif state["frames"] == 660:
			var ms: float = float(Time.get_ticks_usec() - state["start"]) / 1000.0 / 600.0
			print("PREVIEW FRAMETIME gpu=\"%s\" window=%s ms=%.3f fps=%.1f" % [RenderingServer.get_video_adapter_name(), DisplayServer.window_get_size(), ms, 1000.0 / ms])
			RenderingServer.frame_post_draw.disconnect(state["cb"])
			state.erase("cb")
	RenderingServer.frame_post_draw.connect(state["cb"])
```

- Open `addons/goshade_turbo/recipes/clouds.tres` from Recipes in the GoShade Turbo panel, then run the script and wait for the `PREVIEW FRAMETIME` line in Output.
- Record: GPU model, the editor window size the script prints as `window=` (the panel exposes no preview size readout), and `ms` / `fps`. Pass: `>= 60` fps (`<= 16.7 ms`). Below that: the section 9 revisit trigger opens a cost-readout design round.
- The editor frame time includes every editor control that redraws, so it bounds the preview cost from above.

**Close when:** the preview result sits next to the exported-scene numbers above in `docs/dev/EDITOR_SMOKE.md` or this entry.

---

### 6. Product-16 fixture frame time, GoShade preview and exported scene (field taps phase 11)

**Why:** `FIELD_TAPS_reviewed.md` section 9 second fixture: the cap allows `slope_light` over `chromatic_split` (taps product `16`) over a 10-layer `fbm` chain; the `clouds` recipe at product `4` does not bound it.

**Code checks already done:**
- `sandbox/stacks/tap_product_16.tres`: 10 `generative/fbm` layers, each warped (`warp_x`, strength `0.3`) by the one below, then `filter/chromatic_split` over layer `9`, then `filter/slope_light` over the split. `GSTStackOps.tap_violation` returns `{ "ok": true, "reason": "" }`.
- Exported scene `sandbox/field_taps/tap_product_16_scene.tscn`, same probe, GPU `NVIDIA GeForce RTX 5070 Ti Laptop GPU`, Godot `4.4`, windowed, window and rect `1280x720`:
  - Compatibility (`opengl3`): `9.301 ms`, `107.5 fps`.
  - Forward+ (`vulkan`): `13.081 ms`, `76.4 fps`.
- Pass threshold `>= 60` fps (`<= 16.7 ms`): both exported-scene results pass.

**Manual check (pending owner run, GoShade preview):**
- Same `EditorScript` and `Update Continuously` setting as check 5. Open `sandbox/stacks/tap_product_16.tres` from the panel (Open), run the script, and wait for the `PREVIEW FRAMETIME` line.
- Record GPU model, preview viewport size, `ms` and `fps`. Pass: `>= 60` fps. Below that: section 9 revisit trigger.

**Close when:** the preview result sits next to the exported-scene numbers above and checks 5 and 6 are both recorded.

---

## Closed / stale items

- Sandbox `clouds.tres` picked up by render checks (NOW.md loose end): closed, phase 8 render runs report 79, then 81 stacks on all versions.
- Both `tabs_recovery` stage exit codes captured: closed, recorded per version in `docs/dev/EDITOR_SMOKE.md` phase 8 sections.
