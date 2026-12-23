# Testing

Build the script class cache once per clone, and again after adding any
`class_name` script:

```bash
godot --headless --path . --import
```

On Godot 4.4 and 4.6, this import step leaves `.recovery_mode_lock` in the
project's user data folder, and the next editor launch asks to open in
Recovery Mode. The test wrappers below delete it before and after they run.
If you run only the import step, delete
`%APPDATA%\Godot\app_userdata\GoShade Turbo\.recovery_mode_lock` (Windows),
or the equivalent under `~/.local/share/godot/app_userdata/` (Linux) or
`~/Library/Application Support/Godot/app_userdata/` (macOS). Running the
import with an isolated `APPDATA`/`LOCALAPPDATA` avoids it entirely.

Codegen and unit tests, headless:

```bash
godot --headless --path . -s res://tests/run_codegen_tests.gd
```

Rendered checks. These need a GPU session: the `--headless` dummy driver
cannot read back viewport pixels.

```bash
godot --path . --rendering-driver opengl3 -s res://tests/run_render_checks.gd
```

Add `-- --write-screenshots` to save every checked stack's 128x128 render to
`sandbox/screenshots/<stack file stem>.png`. The folder is in `.gitignore`.

Recipe motion checks at fixed times (1, 30 and 120 seconds):

```bash
godot --path . --rendering-driver opengl3 -s res://tests/run_recipe_motion_checks.gd
```

Independent Disintegrate comparison in a GPU session

```bash
godot --path . --rendering-method gl_compatibility -s res://tests/run_free_sprite_render_checks.gd -- --recipe disintegrate
```

- Repeat with `mobile` and `forward_plus`. Add `--write-screenshots` after
  `disintegrate` for exported frames `user://disintegrate_00.png` through
  `user://disintegrate_96.png` at intervals of `24` frames.
- The runner compares `GSTPreview` and a plain `Sprite2D` using the exported
  material against `tests/fixtures/free_sprite/disintegrate_reference.gdshader`.
  It disables blending on capture copies and uses nearest filtering with
  white modulation in matching non-HDR viewports.
- Each path renders `k/96` forward and backward at all `97` positions.
  The reference tolerance is `1/255` per RGBA channel. Reverse frames must
  reproduce forward bytes exactly. A failed check exits with `1`.
  Path indices are `0` reference, `1` preview and `2` export.
- See the Disintegrate results in `docs/dev/SHADER_PARAMETERS.md` for
  the inputs and engine matrix.

Independent Sprite Glow comparison and benchmark in a GPU session

```bash
godot --path . --rendering-method gl_compatibility --disable-vsync --resolution 320x200 -s res://tests/run_free_sprite_render_checks.gd -- --recipe sprite_glow
```

- Run each renderer separately with no FPS cap. Repeat with `mobile` and
  `forward_plus`. Append `--write-screenshots` for exported frames under
  `user://glow_<unit>_<input>_r<radius>_<step>.png`.
- The Disintegrate capture controls and path indices apply. Preview and
  export must each match `tests/fixtures/free_sprite/glow_reference.gdshader`
  within `1/255` per channel. Only the UV comparison substitutes a normalized
  `128 × 128` grid and supplies the equivalent radius in cells.
- Require `FREE_SPRITE sprite_glow pixels PASS`, `GLOW_BENCH pooled` ending
  in `PASS` and exit `0`. The GST median across `1,800` frames must be at most
  the reference median. See `docs/dev/SHADER_PARAMETERS.md` for the workload
  and the separate quarter-area control.

Tap probe render (GPU probe runner; ramp edge texels and tap functions in
three coord spaces):

```bash
godot --path . --rendering-driver opengl3 -s res://tests/run_tap_probe_render.gd
```

Auto Fit proof (GPU readback, run once with and once without snapping):

```bash
godot --path . --rendering-method gl_compatibility -s res://tests/run_auto_fit_proof.gd
godot --path . --rendering-method gl_compatibility -s res://tests/run_auto_fit_proof.gd -- --snap
```

Repeat with `mobile` and `forward_plus`; require `FIT_PROOF SUMMARY fail=0`
and exit `0` for each run.

Export render harness (GPU runner). Renders every recipe and sandbox stack,
plus the fixed cases `fixed:modulate`, `fixed:non_square`, `fixed:atlas`,
`fixed:schema3_uv_regression`, `fixed:outline_texel_32x64`,
`fixed:texel_colorrect`, `fixed:texel_in_tap` and `fixed:clouds_material`,
`fit_auto`, `fit_manual`, `fit_empty`, `fit_atlas_edge`, `fit_reload`,
`fit_frames`, fitted source and tap cases, and fitted animation cases,
the `editor_save:<recipe>` cases (an editor-style material save followed by a
re-export must leave no non-texture `shader_parameter/` line),
and the `observe:pixel_size`
and `observe:colorrect_color` lines,
as an export loaded through its `_material.tres` on a plain `Sprite2D` and compares it to the `GSTPreview` render
(tolerance `0.02` per channel). Prints one `EXPORT_RENDER <case>
PASS|FAIL max_delta=<v>` line per case and exits `1` on any failure:

```bash
godot --path . --rendering-driver opengl3 -s res://tests/run_export_render_checks.gd
```

The fitted sheet/atlas comparison uses nearest filtering for its pixel
assertion. Linear filtering can produce different edge samples on trimmed
atlas quads; the runner also reports fitted and unshaded control deltas.

Reserved-name probe. Compiles `uniform float <name>;` for every Godot name
an exposed uniform may not take, on the running engine. It prints an engine
`ERROR: Shader compilation failed.` line by design, so it runs apart from the
unit wrapper:

```bash
godot --headless --path . -s res://tests/run_reserved_name_checks.gd
```

Editor smoke for the v0.3 panel controls. Each selector runs inside a real
editor, prints `SMOKE <item> PASS|FAIL` lines and quits:
`ui_source_coord` (Position and movement on `source/texture` and
`source/screen`), `ui_exposed_names` (the Expose toggle and Name field) and
`ui_apply` (the Apply button and its disabled reasons).

```bash
GST_EDITOR_SMOKE=ui_apply godot --editor --path .
```

Sprite Glow editor smoke in a GPU session

```bash
GST_EDITOR_SMOKE=free_sprite_glow godot --editor --path .
```

- Use fresh editor data. Require one enabled button each for Glow, Dissolve,
  Disintegrate and Sprite Glow. Check for `SMOKE Sprite Glow PASS` and
  `SMOKE frequency PASS` before accepting `fail=0` and exit `0`.
- The selector edits all six filter parameters and the Time pulse speed.
  It checks the saved stack, exported material and reopened shader header.

Disintegrate editor smoke in a GPU session

```bash
GST_EDITOR_SMOKE=free_sprite_disintegrate godot --editor --path .
```

- Use fresh editor data. Check for `SMOKE Disintegrate PASS` and
  `SMOKE Dissolve PASS` before accepting a summary with `fail=0` and exit `0`.
- The selector edits Spread and Grain, scrubs Manual in Preview and checks
  a second recipe copy. It reopens the saved stack and the exported header.
- A plain `Sprite2D` uses the exported material without a helper at
  `gst_anim_input_l1_progress` values `0`, `0.5` and `1`.

File fact probe. Measures the engine file facts the v0.3.1 export staging
depends on (uid on a `user://` save, rename over an existing file, read-only
files) and prints one `FILE_FACT <item> <value>` line per item. It starts a
child process to count engine `ERROR:` lines, so it runs apart from the unit
wrapper. Exits `1` when an item prints no value or a probe folder remains:

```bash
godot --headless --path . -s res://tests/run_file_fact_probe.gd
```

Editor file facts, in a real editor: the `file_facts` selector checks that
the editor scan ignores `.gst_tmp` and `.gst_bak`, and that a renamed-in
material keeps its uid:

```bash
GST_EDITOR_SMOKE=file_facts godot --editor --path .
```

The unit wrapper also runs `tests/test_safe_write.gd`,
`tests/test_export_staging.gd` and `tests/test_missing_params.gd`. They
fail stage, verify, rename, restore and `.gst_bak` removal through the
`GSTSafeWrite.fault` hook, so no test needs a real filesystem failure.

`godot` is whatever resolves to a Godot 4.4+ binary on your system.

Render and motion checks on the Mobile and Forward+ renderers (Vulkan):

```bash
godot --path . --rendering-method mobile -s res://tests/run_render_checks.gd
```

```bash
godot --path . --rendering-method forward_plus -s res://tests/run_render_checks.gd
```

The export render harness takes the same renderer flags:

```bash
godot --path . --rendering-method mobile -s res://tests/run_export_render_checks.gd
```

```bash
godot --path . --rendering-method forward_plus -s res://tests/run_export_render_checks.gd
```

`tests/capture_pre_v0_3_exports.gd` wrote the three files in
`tests/fixtures/pre_v0_3_exports/` (exports as of tag `v0.2.3`). Do not
re-run it after a v0.3 codegen change.

## Recipe animation verification (before shared time)

Run `tests/run_recipe_motion_checks.gd` and `tests/run_export_render_checks.gd`
in GPU sessions. For each script use `godot --path . -s res://tests/<script>`
with one renderer flag listed below. Run `tests/run_render_checks.gd` the
same way for general rendering.

| Godot | Compatibility (`--rendering-driver opengl3`) | Mobile (`--rendering-method mobile`) | Forward+ (`--rendering-method forward_plus`) |
|---|---|---|---|
| `4.4` | Pass | Pass | Pass |
| `4.6.2` | Pass | Pass | Pass |
| `4.7` | Pass | Pass | Pass |

- `run_render_checks.gd` passed `89` checks and `run_export_render_checks.gd`
  passed `117` per pair on the NVIDIA GeForce RTX 5070 Ti Laptop GPU.
- Classic motion matched the CPU formula within `1/255` for visible RGB
  and every alpha sample. At fixed inputs, Time, Manual, interactive and
  mixed cases gave `max_delta=0.0000`. So did `runtime_cards` with idle off.
  Export tolerance remains `0.02`.
- Each engine passed `588` unit tests. Forward+ editor runs with
  `GST_EDITOR_SMOKE=ui_animation` passed `93` checks and
  `GST_EDITOR_SMOKE=ui_animation_export` passed `17`.
- All `9` listed GPU pairs ran. Editor smoke on Compatibility and Mobile,
  other GPUs and Android devices are unverified for this feature.

## Shared timer verification

- Run the export and recipe motion scripts above. The export runner checks
  Clock, negative scroll, nested taps, Time, idle and combined motion.
  Holding `0.637` seconds must keep identical pixels. Scrub to `1.393` to
  change them and back to restore them. Re-export must clear a saved
  override and resume engine time.
- The motion runner sets `gst_anim_time` on `sprite_foil` and `sprite_opal`
  at `1`, `30` and `120` seconds. Scrubbing back restores the same pixels.
  Setting `-1` resumes motion.
- Godot `4.4`, `4.6.2` and `4.7` passed both scripts on Compatibility
  (`123` export cases per run). Mobile and Forward+ passed on `4.6.2`.
  Each version passed `596` unit tests.
- Forward+ editor selectors `ui_animation` and `ui_animation_export` passed
  `178` and `31` checks respectively on each version. One `4.7` export run
  exited `-1073741819` after passing. An isolated retry exited `0`.
  See `docs/dev/EDITOR_SMOKE.md` under Shared timer verification.

## Device check (Android)

Renders every exported recipe and reference shader on a phone and logs one
`MOBILE <name> PASS|FAIL` line each, then `MOBILE SUMMARY`.

1. Build the shaders:

```bash
godot --headless --path . -s res://sandbox/mobile/build_mobile_shaders.gd
```

2. For the export only, set in `project.godot` (revert after): `run/main_scene="res://sandbox/mobile/mobile_check.tscn"` under `[application]`, and `textures/vram_compression/import_etc2_astc=true` under `[rendering]`. Add `renderer/rendering_method.mobile="gl_compatibility"` to test the Compatibility renderer. The Android export ignores `override.cfg` for these, and release templates refuse a scene path on the command line.
3. Export an Android debug APK (needs Android export templates, `export/android/java_sdk_path` in Editor Settings, and an `export_presets.cfg` Android preset, gitignored), install it, and read the log:

```bash
adb logcat -s godot
```
