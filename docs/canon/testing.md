# Testing

Commands: `docs/TESTING.md`.

## Setup
- Run `godot --headless --path . --import` once per clone and after adding any `class_name` script. Without it `-s` runs fail with `Parse error`. (`docs/TESTING.md`, `PLAN.md` verified engine facts)
- Import on `4.4` and `4.6` leaves `.recovery_mode_lock`; run with an isolated `APPDATA` and `LOCALAPPDATA`. (`docs/TESTING.md`)

## Headless codegen and unit tests
- Runner: `tests/run_codegen_tests.gd`. (`docs/TESTING.md`)
- The wrapper fails on a nonzero child exit or output containing `SCRIPT ERROR`, `ERROR:` or `Parse error`. (`tests/run_codegen_tests.gd:9`)
- Test files are `tests/test_*.gd`; test methods are `test_*`. (`tests/gst_test_runner.gd:3`)
- Assertions come from `tests/gst_test_base.gd`. (`PLAN.md` phase 1)
- Every generated shader in a test is compiled, not only text-compared. (`PLAN.md` phase 2 verification)
- The headless dummy driver compiles shaders: `Shader.get_shader_uniform_list().size()` is `0` on a failed compile. (`PLAN.md` verified engine facts)
- Golden-text assertions depend on `GSTUniformNames`; a naming change breaks them. (`PLAN.md cross-cutting`)
- Golden scope: every stack under `addons/goshade_turbo/recipes/` and `sandbox/stacks/`, tapped stacks included (`recipes__clouds.txt`, `stacks__ref_filter_slope_light.txt`). Fixtures hold the full codegen text, header line included, with `gen` from `GSTCodegen.body_revision(stack)`. For shared seconds update only Clock or nonzero scroll fixtures. Capture with `tests/capture_codegen_golden.gd`. (`V0_3` plan P7, P8, `tests/test_untapped_codegen_golden.gd`)
- Reserved-name probe: `tests/run_reserved_name_checks.gd` compiles `uniform float <name>;` for each `GSTReservedNames` Godot name on the running engine. It runs apart from the unit wrapper because a failing compile prints an engine `ERROR:` line; `tests/test_exposed_names.gd` runs it as a child process. (`tests/run_reserved_name_checks.gd`)
- Fault seam: `GSTSafeWrite.fault` (`step` of `stage`, `verify`, `rename`, `restore`, `remove`, `n` the 1-based call, optional `then`) makes the nth call of that step fail before any engine call, with no `ERROR:` line; `GSTSafeWrite.clear_fault()` resets it. Tests drive stage, verify, rename N, restore and remove failures through it. Files: `tests/test_safe_write.gd`, `tests/test_export_staging.gd`, `tests/test_missing_params.gd`. (`V0_3_1 d52`, `GSTSafeWrite`)
- File fact probe: `tests/run_file_fact_probe.gd` prints one `FILE_FACT <item> <value>` line per item and exits `1` when an item prints no value or a probe folder remains. It runs apart from the unit wrapper because some items provoke engine `ERROR:` lines. Results: `docs/dev/SPIKE_NOTES.md` `## v0.3.1 file facts`. (`docs/TESTING.md`)
- Pre-v0.3 exports in `tests/fixtures/pre_v0_3_exports/*.txt` are the real input for the older-export and schema `3` byte-identical checks. (plan P5)

## Rendered checks
- Run `tests/run_free_sprite_render_checks.gd` in a GPU session. Require exit `0` and `FREE_SPRITE disintegrate PASS` for Disintegrate. For `-- --recipe sprite_glow`, pass `--disable-vsync --resolution 320x200` before `-s` with no FPS cap. Require `FREE_SPRITE sprite_glow pixels PASS` and `GLOW_BENCH pooled` ending in `PASS`. (`docs/TESTING.md`)
- Sprite Glow compares preview and standalone export against `tests/fixtures/free_sprite/glow_reference.gdshader` within `1/255` per RGBA channel. Its median over `3` pooled runs of `600` frames after `120` warmup frames each must be no higher than the reference median. (`docs/dev/SHADER_PARAMETERS.md`)
- `tests/run_free_sprite_render_checks.gd -- --recipe disintegrate` compares preview and standalone export to the independent shader in `tests/fixtures/free_sprite/disintegrate_reference.gdshader`. Each RGBA channel must match within `1/255` at all `97` positions in both directions. Equal progress must reproduce identical bytes on each path. (`docs/TESTING.md`)
- Runner: `tests/run_render_checks.gd`, needs a GPU and display session. `--headless` cannot read back pixels. (`docs/TESTING.md`, `PLAN.md` verified engine facts)
- Pass criteria per stack: no NaN or inf pixel, alpha within `[0, 1]`, output not uniformly one value. (`DESIGN.md` release checklist, `tests/gst_render_assert.gd`)
- Covers every reference stack and every recipe. (`DESIGN.md` release checklist)
- `-- --write-screenshots` writes `sandbox/screenshots/<stack>.png`, gitignored. (`docs/TESTING.md`)
- Export render harness: `tests/run_export_render_checks.gd`, GPU session, prints one `EXPORT_RENDER <case> PASS|FAIL max_delta=<v>` line per case and exits `1` on any failure. It exports every `.tres` under `addons/goshade_turbo/recipes/` and `sandbox/stacks/` through `GSTExport.write`, loads the `_material.tres` on a plain `Sprite2D` with no `GSTPreview`, and compares it to the `GSTPreview` render within `EXPORT_RENDER_TOLERANCE` (`0.02` per channel). Fixed cases: `fixed:modulate`, `fixed:non_square`, `fixed:atlas`, `fixed:schema3_uv_regression`, `fixed:outline_texel_32x64`, `fixed:texel_colorrect`, `fixed:texel_in_tap`, `fixed:clouds_material`. `observe:*` lines print without a verdict. (`docs/TESTING.md`, `V0_3 d40`, plan P1, P2)
- Fixed-input comparisons cover `animation_time`, `animation_manual`, `animation_interactive` and `animation_mixed`. `runtime_cards` checks independent card inputs and pixels with idle off. (`tests/run_export_render_checks.gd`, `RECIPE_ANIMATION` Edge cases)
- `timer_clock`, `timer_scroll` (negative), `timer_nested`, `timer_time`, `timer_idle` and `timer_combined` check default motion, identical paused pixels, changed scrubbed pixels and exact restoration. Re-export must clear a saved time override and restore movement. (`tests/run_export_render_checks.gd`)
- GPU probe runner: `tests/run_tap_probe_render.gd`, renders the tap probe shaders and checks ramp edge texels. Needs a GPU and display session. (`docs/TESTING.md`, `FIELD_TAPS s10`)
- `tests/run_recipe_motion_checks.gd` sets `gst_anim_time` on `sprite_foil` and `sprite_opal` at `1`, `30` and `120` seconds. Scrubbing back must restore identical pixels. Setting `-1` must resume engine-time motion. Classic Holographic uses a CPU reference at `0`, `0.25`, `0.5` and `1.25` seconds with tolerance `1/255` for visible RGB and all alpha samples. (`docs/TESTING.md`, `docs/dev/SHADER_PARAMETERS.md`)

## Coverage rules
- Combination tests: every field op with every generator input compiles; every color op with every color entry input compiles. (`DESIGN.md` release checklist, `tests/test_combinations.gd`)
- Every roster entry compiles alone. (`DESIGN.md` release checklist)
- Randomized values stay inside manifest ranges. (`PLAN.md` phase 8, `tests/test_randomize_range.gd`)
- Save, reopen, export and re-codegen of a stack is byte-exact. (`PLAN.md` phase 6 and 7 exit criteria)
- Undo coverage includes add, remove, reorder, slot change, output change. (`DESIGN.md` release checklist)

## Editor smoke
- `tests/gst_editor_smoke.gd` runs in a real editor when `GST_EDITOR_SMOKE` is set and prints `SMOKE <item> PASS|FAIL <detail>` lines. (`PLAN.md` phase 4 files)
- Results are appended to `docs/dev/EDITOR_SMOKE.md`. (`PLAN.md` phase 4 files)
- `GST_EDITOR_SMOKE=file_facts` runs `tests/gst_editor_file_facts_probe.gd`: editor scan of `.gst_tmp` and `.gst_bak`, uid resolve after a renamed-in material, sidecar after a shader swap. Results: `docs/dev/SPIKE_NOTES.md` `### v0.3.1 editor file facts (phase 2)`. (`docs/TESTING.md`)

## Version matrix
- Tests run on Godot `4.4`, `4.6` and `4.7`. (`DESIGN.md d17`, `DESIGN.md` release checklist)
- After a `4.7` run, `git status` shows no manifest churn. (`PLAN.md B2`)

## Device check
- Android device check renders exported recipes and reference shaders on a phone and logs `MOBILE <name> PASS|FAIL`. (`docs/TESTING.md` Device check)
