# GoShade Turbo v0.3: implementation plan

Source design: `docs/dev/V0_3_DESIGN_reviewed.md` (decisions 36 to 44, build order phases 1 to 5). Decisions 45, 47, 48 (v0.3.1) and 46 (quick batch) are out of scope.

Conventions read: `.claude/CLAUDE.md`, `docs/canon/INDEX.md`, `docs/canon/conventions.md`, `docs/canon/design-rules.md`, `docs/canon/codegen.md`, `docs/canon/stack-model.md`, `docs/canon/testing.md`, `docs/canon/editor-ui.md`, `docs/canon/naming.md`, `docs/TESTING.md`, `.github/workflows/tests.yml`. Format precedent: `docs/dev/FIELD_TAPS_reviewed-plan.md`, `docs/dev/SHADER_TABS_reviewed-plan.md`.

Verification commands: `tests/run_codegen_tests.gd` (headless unit), `tests/run_export_render_checks.gd` (new, GPU), `tests/run_render_checks.gd`, `tests/run_recipe_motion_checks.gd`, `tests/run_tap_probe_render.gd` (GPU), editor smoke via `GST_EDITOR_SMOKE`. Exact forms under "Verification commands and ownership".

## Summary

Add an export render harness that renders every export on a plain node, then land schema `4`, the codegen revision header key, one codegen body change (modulate, `GST_TEXEL`, source coord blocks), exposed param names, the export material and Apply. `13` phases; design build phase 1 is plan phase `1`, design phase 2 is `2`-`3`, design phase 3 is `4`-`7`, design phase 4 is `8`-`9`, design phase 5 is `10`-`11`; phases `12`-`13` are docs and the version matrix.

Source files per phase: `1: 0`, `2: 4`, `3: 5`, `4: 2`, `5: 3`, `6: 4`, `7: 0`, `8: 7`, `9: 3`, `10: 3`, `11: 4`, `12: 0`, `13: 0` (cap `10`). Tests, `.uid` companions, golden and export fixtures, library manifest `.tres`, recipe and sandbox stack `.tres`, and docs are excluded from the count.

Verified integration points (read at HEAD `cec063d`):
- `GSTHeader.SCHEMA_VERSION = 3`, `UNTAPPED_SCHEMA_VERSION = 2`, `ACCEPTED_SCHEMAS = [1, 2, 3]`; `label`, `enabled`, `param_links` are omitted at default and read only for `schema >= 2` (`gst_header.gd:26-34`, `_layer_from_json`).
- Golden fixtures hold the full codegen text, header line included (`tests/test_untapped_codegen_golden.gd:5-7`). Tapped stacks are skipped (`is_tapped`), so `recipes__clouds.txt` and `stacks__ref_filter_slope_light.txt` do not exist. `79` fixtures.
- `GSTOverwriteCheck.check` returns `{exists, has_header, differs, reason}`; `GSTExport.write` asks when `differs`; `GSTExport.reopen` returns `body_differs`; `gst_main_panel.gd:1982` and `:2070` hold the overwrite prompt and the reopen hand-edit message.
- `_vertex_function` is emitted only for `local` space (`gst_codegen.gd:100-103`, `:247`). The main output line has no modulate term (`_main_output_line`, `gst_codegen.gd:813`).
- `_coord_block_lines` always transforms `space_coord` (`gst_codegen.gd:567`). `source/screen` samples `SCREEN_UV`; `source/texture` samples `space_coord`; a filter over `source/texture` maps `GST_UV` to `UV` (`_source_body_lines`, `_filter_sample_mapping`).
- Param range readers: `_param_uniform_line` and `_param_arg` (`gst_codegen.gd:335`, `:393`), `GSTLayer._get_property_list` and `_get` (`gst_layer.gd:94`, `:127`), `GSTRandomize._random_value` (`gst_randomize.gd:56-58`), `GSTUndo._write_texture_defaults` (`gst_undo.gd:99-103`).
- Uniform name call sites: `gst_codegen.gd` (`9`), `gst_material_sync.gd` (`6`), tests (`23`).
- Layer creation passes `entry.coord` into `GSTStackOps.add_layer` (`gst_undo.gd:80`, `:613`, `:668`) and `validate_add_below` (`gst_stack_ops.gd:522`). `validate_warp_assignment` refuses `layer.coord == null` (`gst_stack_ops.gd:463`).
- `GSTDocument.compute_fingerprint` lists every stored layer field; `tests/test_document_fingerprint.gd` fails for any stored field missing from it.
- Bundled recipes with filters: `outline.tres`, `clouds.tres` only (grep of `filter/` in `addons/goshade_turbo/recipes/`). No shipped stack uses `local` or `screen_uv` space. Only `sandbox/stacks/ref_source_screen.tres` uses `source/screen`. Texture-param stacks: `recipes/clouds.tres`, `ref_color_ramp_texture.tres`, `ref_source_image.tres`, `tap_nested.tres`.
- `plugin.cfg` reads `version="0.2.2"`; latest tag `v0.2.2`; `docs/dev/ROADMAP.md:19` "Release v0.2.3 with field taps, before any v0.3 code" is open.
- Last recorded unit baseline: `30 file(s), 328 test method(s), 0 failure(s)`, `golden fixtures checked: 79` (`docs/dev/EDITOR_SMOKE.md:5351`). Phase `1` records the current count before any change.

## Blockers / Open Questions

Each item names the phase it blocks. Recommendations are the planner's; the owner decides.

- **G1, blocks the phase `1` commit and every later phase.** The design requires v0.2.3 released alone before any v0.3 code (Release split). Tag `v0.2.3` does not exist; `plugin.cfg` reads `0.2.2`.
  - Recommendation: release v0.2.3 first. Phase `1` touches only `tests/` and docs, so it can be built in the working tree while the release runs; it commits after the tag.
- **B1, resolved 2026-12-14 (owner): recommendation accepted.** `gen` write timing conflicts with "golden fixtures re-frozen once" (decision 37, build phase 3).
  - Golden fixtures contain the header line. Writing `gen` in phase `3` changes all `79` fixtures one phase before the body change re-freezes them again.
  - Recommendation: phase `3` adds `GSTCodegen.BODY_REVISION = 1`; the header omits `gen` when it equals `1` (same omit-at-default rule as `label`, matches "absent reads as `1`"). Phase `4` sets `BODY_REVISION = 2` in the same diff as the body change, so `gen: 2` and the new body land together and fixtures re-freeze once.
  - Alternative: write `gen: 2` in phase `3` and accept a header-only fixture re-freeze there.
- **B2, resolved 2026-12-14 (owner): recommendation accepted.** Decision 39: "the panel offers re-export". The design names no control.
  - Recommendation: no new control. The Reopen Shader message reads `<path> was exported by an older version of GoShade Turbo. Export to update it.`; the user re-exports through the existing Export command.
- **B3, resolved 2026-12-17 (owner): starting texel ranges (min / max / default): `box_blur.radius` `0`/`8`/`1`, `chromatic_split.offset` `0`/`8`/`1`, `outline.thickness` `0.5`/`8`/`1`, `pixelate.cell_size` `1`/`64`/`4`, `slope_light.radius` `0.5`/`16`/`2`. Phase 7 re-tunes.** Texel ranges (`texel_min`, `texel_max`, `texel_default`) for `box_blur.radius`, `chromatic_split.offset`, `outline.thickness`, `pixelate.cell_size`, `slope_light.radius`. Decision 38 assigns the values to the owner during the recipe re-tune.
  - Phase `4` needs initial values: codegen emits `hint_range` and the default from them, and the harness texel cases render with them.
  - Recommendation: owner supplies initial values before phase `4`; phase `7` (re-tune) adjusts them.
- **B4, resolved 2026-12-17 (owner): recommendation accepted.** Input coordinate of the `source/screen` coord block.
  - Decision 44: `_source_body_lines` emits `_coord_block_lines`, which transforms `space_coord`. Today `source/screen` samples `SCREEN_UV` in every coord space.
  - With `space_coord`, a new `source/screen` layer with an identity block samples the screen at `UV` in a `uv` stack, which differs from today's output.
  - Recommendation: the `source/screen` block transforms `SCREEN_UV`; `source/texture` transforms `space_coord` (its current input). An identity block then equals today's sampling for both.
- **B5, resolved 2026-12-17 (owner): remove the unit words from all five descriptions; the slider range carries the unit.** User-facing copy. The five offset params' manifest `description` strings say "UV units" (e.g. `outline.thickness`: "Search distance around each pixel, UV units."). One description serves `uv` and `texel` layers.
  - Recommendation: remove the unit words from all five descriptions; owner approves the text.
- **B6, blocks phases `8` and `9`. Resolved 2026-12-18.** Decision 43 requires an owner-approved ascii mockup of the `Parameters` row (expose toggle, name field, refusal message) before design build phase 4 is planned.
  - Phase `9` builds the control from the mockup. Phase `8` writes the refusal reason strings the mockup displays; approve the mockup before phase `8` starts so the strings match.
  - Resolved 2026-12-18 (owner approved). Mockup, matching the link row layout (`_add_link_controls`, controls on the slider line, messages below):
```
 Thickness   [====o--------] 0.77   [Link] [Expose]                 default
 Thickness   [====o--------] 0.77   [Link] [Expose]                 exposed
   Name      [thickness_________]
 Thickness   [====o--------] 0.77   [Link] [Expose]                 refused
   Name      [l5________________]
   "l5" is reserved: names starting with l<digits> are layer uniforms.
 Thickness   [====o--------] 0.77   [Link] [Expose]                 linked + exposed
   Name      [thickness_________]
   l3 noise  [==o----------] 0.40   [Unlink]
 Tint        [■ #ffcc66        ]    [Expose]                        color: no Link
   Name      [tint______________]
```
  - `Expose` is a toggle on `float`, `int`, `color`, `vec3` rows only. Tooltip: "Uniform: `<current uniform>`. Give it a name game code can read."
  - Toggle on: name field prefilled with `<function>_<param>` in snake case (e.g. `fbm_gain`; amended 2026-12-18, owner, from the bare param name); on refusal, `_2`, `_3`, ... One undo action.
  - Name commits on Enter or focus exit, one undo action. Esc restores the stored name.
  - Refused name: typed text stays, reason in the refusal label style below the field, stored name and history unchanged.
  - Toggle off: removes the name line and the `exposed` entry, one undo action.
  - Linked: amount slider tooltip names `<exposed>_amount`.
  - Refusal strings (phase `8`), each naming the text and the rule:
    - `"5a" is not a valid name: use letters, digits and _, not starting with a digit.`
    - `"a__b" cannot contain __.`
    - `"glow_" cannot end with _.` (added phase 8 review, 2026-12-18)
    - `"gain" is a parameter of the fbm function.` and `"luma_value" is a local in the saturation function.` (added 2026-12-18, owner, after phase 9 build: a uniform named like a library function parameter or local fails with `Redefinition`)
    - `"gst_x" cannot start with gst_.`
    - `"TIME" is a Godot shader keyword or built-in.`
    - `"l5" is reserved: names starting with l<digits> are layer uniforms.`
    - `"coord5" is reserved: coord<digits> names are coord blocks.`
    - `"space_coord" is reserved by GoShade Turbo codegen.` (also `local_pos`)
    - `"luma" is a library function name.` (also a `luma_` prefix)
    - `"center_a" is a local in the outline filter.`
    - `"glow" is already exposed on l4 Strength.`
    - `"glow_amount" is the link amount uniform of "glow".`
- **B7, blocks phase `8`. Resolved 2026-12-18 (owner): refuse the load, as recommended below.** An invalid exposed name read from a header or a `.tres` (hand edit, or a name that collides after a library change). The design states no load behavior.
  - Recommendation: refuse the load with a reason naming the layer, the param and the rule, same as the unresolved-entry refusal (`GSTStackIO.load`, `GSTExport.reopen`). No partial parse.
- **B8, blocks phase `11`. Resolved 2026-12-18 (owner): recommendation taken.** Decision 42: "the chosen path is stored". The design names no storage location. `GSTStack` (`.tres`) is not in the Contracts touched list.
  - Recommendation: store it on `GSTDocument` (session only, no contract change). A reopened editor session asks once per document.
  - Alternatives: a `GSTStack` field omitted at default (`.tres` contract change, joins the fingerprint); editor-only project metadata keyed by stack path (`EDITOR_UI d21` pattern).
- **B9, blocks phase `11`. Resolved 2026-12-18 (owner): recommendation taken.** Decision 42 disables Apply when "the stack is unsaved". Undefined: never saved to a `.tres`, or has unsaved edits.
  - Recommendation: never saved (`GSTDocument.current_path` empty). Unsaved edits do not disable Apply; Apply exports the in-memory stack.
- **B10, blocks phase `11`. Resolved 2026-12-18 (owner): recommendation taken.** Apply button placement and reason display. Decision 42 says "a panel button" only. Owner rule: ascii mockup before non-trivial UI.
  - Recommendation: next to `Export` in the toolbar; the disabled reason shows as read-only text below the control (`docs/canon/editor-ui.md` "Ineffective controls are read-only with the reason shown below them") and as the button tooltip.
  - Approved mockup 2026-12-18:
```
 File  Save  Recipes  Randomize  Export...  Apply
 File  Save  Recipes  Randomize  Export...  [Apply]                 disabled
 Apply: select a Sprite2D, Control or other CanvasItem in the scene.
```
  - Disabled reasons, first match wins, shown as read-only text below the toolbar and as the button tooltip:
    - `Apply: select a Sprite2D, Control or other CanvasItem in the scene.`
    - `Apply: save the stack first.` (B9)
    - `Apply: local coord space needs a per-node rect size, which a shared material cannot hold.`
    - `Apply: close the picker first.`
  - After an Apply the same line reads `Applied <material file> to <n> nodes.`; non-`CanvasItem` nodes in the selection are skipped silently.
- **C1, triggered at phase `4` (2026-12-17), resolved by owner addendum to decision 38 in `V0_3_DESIGN_reviewed.md` (tap functions take a `gst_texel` argument; textureless nodes fall back to `fwidth(UV)`). Applied as a phase `4` fix pass.** Decision 38 marks two expansions unverified: `TEXTURE_PIXEL_SIZE` on a textureless `ColorRect`, and `TEXTURE_PIXEL_SIZE` / `SCREEN_PIXEL_SIZE` inside a `gst_tap_l<id>` function.
  - On a compile failure or a failed render case: stop; design addendum required (owner).
- **C2, conditional on phase `1` harness outcome.** The design expects only the modulate case to fail before decision 37.
  - Any other failing case that no v0.3 phase fixes: stop after phase `1`; owner review.

Planner decisions (implementation structure, not design changes; the orchestrator can override each):
- P1: harness scope matches `run_render_checks.gd` `_collect_stack_paths`: every `.tres` in `addons/goshade_turbo/recipes/` and `sandbox/stacks/`.
- P2: harness comparison tolerance constant `EXPORT_RENDER_TOLERANCE = 0.02` per channel (same value as the field taps probe edge checks). The harness prints the measured max delta per case; phase `1` records them.
- P3: until phase `10`, the harness binds texture params on the plain node's `ShaderMaterial` from the layer's `params` through `GSTUniformNames` (the v0.2 manual inspector workflow). Phase `10` switches the loop to loading `<name>_material.tres`.
- P4: the harness renders `source/screen` stacks over the same backdrop image the preview uses, so `SCREEN_UV` reads equal content.
- P5: pre-v0.3 exports are preserved in phase `1` as `tests/fixtures/pre_v0_3_exports/<stem>.txt` (`.txt` so Godot never imports them): `recipes/clouds.tres` (schema `3`, tapped, uv filters), `recipes/outline.tres` (schema `2`), `sandbox/stacks/ref_source_texture.tres`. They serve the "older version" checks and the schema `3` byte-identical render check.
- P6: the design's "v0.2.2 export" reads as the pre-v0.3 codegen at tag `v0.2.3` (schema `3` does not exist in v0.2.2; untapped output is identical between the two per the golden fixtures).
- P7: the golden test drops the `is_tapped` skip in phase `4`, so the re-freeze adds `recipes__clouds.txt` (design) and `stacks__ref_filter_slope_light.txt`.
- P8: phase `7` re-captures only `recipes__outline.txt` and `recipes__clouds.txt`: their `.tres` data changes, the codegen does not. The one codegen re-freeze stays in phase `4`.
- P9: the solo preview output line (`_solo_output_line`) is not multiplied by `gst_modulate`; decision 37 names the output line, and solo never reaches an export.
- P10: `GSTManifestEntry.param_range(param: Dictionary, unit: StringName) -> Dictionary` returns `{min, max, default}` and is the only reader of `texel_*` keys. A `texel` layer whose manifest param lacks a `texel_*` key is a codegen error naming the entry and param.
- P11: a duplicated layer copies `unit` (its param values are in that unit). Exposed entries drop per the design edge case.
- P12: an unknown `unit` value in a schema `4` header refuses the header with a reason naming the layer.
- P13: new classes `GSTReservedNames` (`codegen/gst_reserved_names.gd`), `GSTExportMaterial` (`io/gst_export_material.gd`), `GSTApply` (`ui/gst_apply.gd`), per `docs/canon/naming.md`.
- P14: `GSTExport.write` writes the material after a successful shader write; it stays the only place that decides whether a write happens.
- P15: the phase `4` harness adds a `ColorRect` with `color = (0, 1, 0, 1)` running an export as a recorded observation (not a pass gate), so `docs/USAGE.md` states verified `ColorRect` behavior in phase `12`.
- P16: release-note lines (modulate, `ColorRect` color, older-version re-export) are drafted in phase `12` into `docs/dev/V0_3_RELEASE_NOTES.md`; `release.yml` creates the GitHub release with empty notes.

Every commit, push or deploy requires explicit user authorization. This plan grants none.

## Verification commands and ownership

- Engines:
  - `4.4`: `C:/Users/atk67/Downloads/Godot_v4.4-stable_win64.exe/Godot_v4.4-stable_win64_console.exe` (GUI variant without `_console` in the same folder).
  - `4.6.2`: `C:/Users/atk67/Desktop/Godot_v4.6.2-stable_win64.exe`.
  - `4.7`: `C:/Users/atk67/Documents/godot/Godot_v4.7-stable_win64_console.exe`.
- Isolation: `4.4` and `4.6` `--import` leave `.recovery_mode_lock`; the next editor launch prompts Recovery Mode. Every command runs with isolated user data:

```bash
ISO="C:/Users/atk67/AppData/Local/Temp/gst-v0-3"
mkdir -p "$ISO/appdata" "$ISO/localappdata"
APPDATA="$ISO/appdata" LOCALAPPDATA="$ISO/localappdata" "$GODOT" --headless --path "$PROJECT" --import
```

- `$PROJECT` is the repo when no editor has it open; otherwise an isolated copy of the repo without `.godot/`. Editor smoke always uses an isolated copy.
- Re-import after adding any `class_name` script (phases `8`, `10`, `11`) or new asset folder.
- Unit: `APPDATA=... LOCALAPPDATA=... "$GODOT" --headless --path "$PROJECT" -s res://tests/run_codegen_tests.gd`. Pass: `0 failure(s)` and no `SCRIPT ERROR`, `ERROR:` or `Parse error` line (`tests/run_codegen_tests.gd:9`).
- Export render harness: `APPDATA=... LOCALAPPDATA=... "$GODOT" --path "$PROJECT" --rendering-driver opengl3 -s res://tests/run_export_render_checks.gd`; Mobile: replace the driver flag with `--rendering-method mobile`; Forward+: `--rendering-method forward_plus`. Pass: exit `0`, summary `run_export_render_checks: PASS`.
- Render: `"$GODOT" --path "$PROJECT" --rendering-driver opengl3 -s res://tests/run_render_checks.gd` (and `--rendering-method mobile`, `--rendering-method forward_plus`). Add `-- --write-screenshots` for tuning screenshots.
- Motion: `"$GODOT" --path "$PROJECT" --rendering-driver opengl3 -s res://tests/run_recipe_motion_checks.gd`.
- Tap probe: `"$GODOT" --path "$PROJECT" --rendering-driver opengl3 -s res://tests/run_tap_probe_render.gd`.
- Golden capture: `"$GODOT" --headless --path "$PROJECT" -s res://tests/capture_codegen_golden.gd`; review `git diff tests/fixtures/codegen_golden/` after every run.
- Editor smoke: `GST_EDITOR_SMOKE=<selector> "$GODOT" --editor --path "$ISOLATED_PROJECT" --rendering-method gl_compatibility`. Pass: every `SMOKE <item>` line reads `PASS`.
- Per-phase engine set, unless the phase states otherwise: unit on `4.4` and `4.7`; GPU runners on `4.7` with Compatibility, Mobile and Forward+; editor smoke on `4.4`. Phase `13` runs the full matrix.
- After any `4.7` run: reset `project.godot` `config/features` to `"4.4"`; `git status` shows no churn under `addons/goshade_turbo/library/`.
- Evidence: append each phase's commands, engine, renderer, exit code, pass/fail counts and stderr notes to `docs/dev/EDITOR_SMOKE.md` (append-only).
- Preserve `sandbox/stacks/weird1.tres`, `weird2.tres`, the untracked `goshade_recipes/`, and the uncommitted `docs/dev/` edits (`NOW.md`, `ROADMAP.md`, `SHIPPED.md`, `V0_3_DESIGN.md`). Commit by explicit path.

## Phase 1: Export render harness

**Status:** committed (2026-12-14)

**Goal:** Render every export on a plain node with no `GSTPreview` and compare it to the preview render, red on the modulate case.

**Files:**
- `tests/run_export_render_checks.gd` (new `-s` GPU runner).
- `tests/capture_pre_v0_3_exports.gd` (new `-s` script; writes the P5 fixtures).
- `tests/fixtures/pre_v0_3_exports/recipes__clouds.txt`, `recipes__outline.txt`, `stacks__ref_source_texture.txt` (new, captured).
- `docs/TESTING.md` (harness command, renderer flags).
- `docs/dev/EDITOR_SMOKE.md` (evidence).

**Tests first / implementation:**
- Record the current unit baseline on `4.4` before adding files.
- Run `capture_pre_v0_3_exports.gd` once on `4.4`: `GSTExport.build` text for the three P5 stacks.
- Harness structure follows `run_render_checks.gd`: remove the stale recovery lock at start and before quit; `128x128` `SubViewport`; `SETTLE_FRAMES` frames before readback.
- Per stack (P1): `GSTExport.write` to `user://gst_export_render/<stem>.gdshader`; load it with `ResourceLoader.load(path, "Shader", ResourceLoader.CACHE_MODE_IGNORE)`; assign through a new `ShaderMaterial` to a plain `Sprite2D` sized to the preview target, texture `addons/goshade_turbo/assets/preview_default.png`; bind texture params per P3; screen stacks per P4.
- Comparison render: the same stack through `GSTPreview` with the sprite preset and the same image (the `_render_stack_image` path in `run_render_checks.gd`).
- Compare per pixel and channel within `EXPORT_RENDER_TOLERANCE` (P2); also run `GSTRenderAssert.check` on the export render.
- Fixed cases in this phase:
  - `fixed:modulate`: `Sprite2D.modulate = Color(1, 0, 0, 0.5)`; expected = preview render multiplied per channel by the modulate color (decision 40).
  - `fixed:non_square`: a generated `32x64` `ImageTexture` (built in code, no asset file).
  - `fixed:atlas`: an `AtlasTexture` region of `preview_default.png`.
- Output: one `EXPORT_RENDER <case> PASS|FAIL max_delta=<v> <reasons>` line per case, then `run_export_render_checks: PASS|FAIL, <n> case(s)`. Exit `1` on any failure.
- No addon file changes.

**Verification:**
- Unit wrapper on `4.4`: count equals the baseline (the harness is not a `test_*.gd` file).
- Harness on `4.7` Compatibility, Mobile, Forward+.

**Exit criteria:**
- On all three renderers: exactly one `FAIL` line, `fixed:modulate`; every other case `PASS`. Measured max deltas recorded.
- Any other failure triggers C2.
- Commit waits for G1.

**Blockers:** G1 (commit only). C2 is decided by this phase's outcome.

## Phase 2: Schema 4 and the v0.3 model fields

**Status:** committed (2026-12-14)

**Goal:** Add `GSTLayer.unit` and `GSTLayer.exposed`, persist them in the header and `.tres`, and write schema `4` only when a stack uses a v0.3 model field.

**Files:**
- `addons/goshade_turbo/model/gst_layer.gd` (`@export var unit: StringName = &"uv"`, `@export var exposed: Dictionary = {}`, both in `EDITOR_HIDDEN_PROPERTIES`; doc comments state the omit-at-default rule).
- `addons/goshade_turbo/io/gst_header.gd` (schema rule, `ACCEPTED_SCHEMAS = [1, 2, 3, 4]`, `SCHEMA_VERSION = 4`, a `TAPPED_SCHEMA_VERSION = 3` constant, `unit` / `exposed` serialize and parse).
- `addons/goshade_turbo/ui/gst_document.gd` (`compute_fingerprint` adds `unit` and `exposed`).
- `addons/goshade_turbo/model/gst_stack_ops.gd` (`duplicate_layer` copies `unit` per P11; `exposed` stays empty on the copy).
- `tests/test_header_roundtrip.gd`, `tests/test_stack_io.gd`, `tests/test_document_fingerprint.gd`, `tests/test_stack_ops.gd`, `tests/test_schema_4.gd` (new).

**Tests first:**
- Schema selection: `4` when any layer has `unit == &"texel"`, a non-empty `exposed`, or a non-null `coord` on `source/texture` / `source/screen`; else `3` when tapped; else `2`. Tapped plus a v0.3 field writes `4`.
- Header writes `unit` only when `texel` and `exposed` only when non-empty. A stack with neither writes the same header as today (byte compare against a golden header line).
- Parse: schema `4` reads `unit` (absent reads `uv`) and `exposed` (absent reads `{}`); schema `1` to `3` ignore both keys; unknown `unit` value refuses (P12); schema `5` refuses.
- `.tres` roundtrip: `unit = texel` and a non-empty `exposed` are written and read back. Default omission is not asserted: 4.4 writes default-valued script exports, 4.6.2 omits them (`tests/test_stack_io.gd:163-165`). Amended at phase 2 review.
- Checklist item "Schema 1, 2 and 3 headers and `.tres` files reopen with every v0.3 field at its default": one fixture per schema plus a v0.2 `.tres` from `sandbox/stacks/`.
- `test_document_fingerprint.gd` passes; changing `unit` or `exposed` changes the fingerprint.
- Duplicate copies `unit`, leaves `exposed` empty.

**Implementation:**
- Existing callers of `SCHEMA_VERSION` outside `gst_header.gd`: none (verified by grep; `gst_document_recovery.gd` has its own constant).
- No codegen reads `unit` or `exposed` in this phase.

**Verification:** unit wrapper on `4.4` and `4.7`; golden test unchanged (`golden fixtures checked: 79`).

**Exit criteria:** all new and migrated tests pass; no golden fixture changes; `git status` shows no fixture diff.

**Blockers:** G1.

**Wired-by:** phase `4` (`unit` read by codegen), phase `8` (`exposed` read by codegen and material sync).

## Phase 3: Codegen revision in the header and the older-version check

**Status:** committed (2026-12-17)

**Goal:** Parse `gen`, add `BODY_REVISION`, report an older export as older (not hand-edited), and ask before overwriting it with the older-version wording.

**Files:**
- `addons/goshade_turbo/codegen/gst_codegen.gd` (`const BODY_REVISION: int = 1` per B1).
- `addons/goshade_turbo/io/gst_header.gd` (`gen` written per B1; `parse` returns `gen`, absent reads `1`).
- `addons/goshade_turbo/io/gst_overwrite_check.gd` (result gains `older: bool`, true when header `gen < GSTCodegen.BODY_REVISION`; `reason` states the older version when `older`).
- `addons/goshade_turbo/io/gst_export.gd` (`write` asks when `differs or older`, result carries `older`; `reopen` returns `older` and `body_differs = differs and not older`).
- `addons/goshade_turbo/ui/gst_main_panel.gd` (overwrite prompt for an older file: `<path> was exported by an older version of GoShade Turbo. Hand edits in it are not detected. Overwrite it?`; reopen message per B2).
- `tests/test_overwrite_check.gd`, `tests/test_export_notices.gd`, `tests/test_header_roundtrip.gd`.

**Tests first:**
- `gen` absent parses as `1`; `gen: 1` is not older.
- A synthetic header with `gen: 0` reports `older = true`, `reason` names the older version, and `GSTExport.write` returns `needs_confirmation = true` with that reason.
- `GSTExport.reopen` on that file returns `older = true`, `body_differs = false`.
- `gen` never raises the schema (decision 36).
- Under B1's recommendation the header text is unchanged: golden test still passes.

**Verification:** unit wrapper on `4.4` and `4.7`; editor smoke selector `6` (persistence and export) on `4.4`.

**Exit criteria:** tests pass; no golden fixture changes (B1 recommendation) or header-only fixture changes reviewed line by line (B1 alternative).

**Blockers:** none (B1, B2 resolved 2026-12-14).

## Phase 4: One codegen body change

**Status:** committed (2026-12-17)

**Goal:** Emit modulate, the `GST_TEXEL` token with the `unit` field, and source coord blocks in one codegen change, bump `BODY_REVISION` to `2`, and re-freeze the golden fixtures once.

**Files:**
- `addons/goshade_turbo/codegen/gst_codegen.gd`.
- `addons/goshade_turbo/model/gst_manifest_entry.gd` (`GST_TEXEL` in the token doc comment; `param_range` per P10).
- `addons/goshade_turbo/library/filter/box_blur.tres`, `chromatic_split.tres`, `outline.tres`, `pixelate.tres`, `slope_light.tres` (`code` rewrite; `texel_min`, `texel_max`, `texel_default` on the offset param, values from B3). Edit as text; never re-save through an engine.
- `tests/test_untapped_codegen_golden.gd` (drop the `is_tapped` skip, P7; header comment states the v0.3 re-freeze), `tests/capture_codegen_golden.gd` (comment only).
- `tests/fixtures/codegen_golden/*.txt` (re-frozen, plus `recipes__clouds.txt`, `stacks__ref_filter_slope_light.txt`).
- `tests/test_modulate.gd` (new), `tests/test_texel_unit.gd` (new), `tests/test_source_coord_codegen.gd` (new), `tests/test_overwrite_check.gd`, `tests/test_coord_space.gd`, `tests/test_tap_codegen.gd`.
- `tests/run_export_render_checks.gd` (new fixed cases).

**Tests first:**
- Modulate: every generated shader declares `varying vec4 gst_modulate;`, emits `vertex()` setting `gst_modulate = COLOR;`, and the main output line multiplies by `gst_modulate`. A `local` stack has one `vertex()` with both assignments. The solo line is unchanged (P9).
- `GST_TEXEL` expansion with `unit == texel`: `source/texture` input `TEXTURE_PIXEL_SIZE`; `source/screen` `SCREEN_PIXEL_SIZE`; `source/image` `1.0 / vec2(textureSize(<image uniform>, 0))`; tap input in `uv`, `screen_uv`, `local` reads `TEXTURE_PIXEL_SIZE`, `SCREEN_PIXEL_SIZE`, `1.0 / gst_rect_size`.
- `unit == uv` expands `GST_TEXEL` to `vec2(1.0)`. `dither` (no `GST_TEXEL` in its template) ignores `unit`.
- A `texel` layer's `hint_range` and default come from `texel_*` (P10); the link clamp in `_param_arg` uses the same range; a missing `texel_*` key is a codegen error.
- Each offset param use in the five templates is `GST_PARAM(<param>) * GST_TEXEL` in a `vec2` position, including the `slope_light` divisor (assert by scanning each template).
- Source coord: `coord == null` emits today's sampling line and today's filter mapping; a non-null block emits `_coord_block_lines` and samples at `coord<id>`; a filter over it maps `GST_UV` to `coord<id>`; `source/screen` block input per B4; output alpha `texture` still reads `texture(TEXTURE, UV).a`.
- Older-version checks against the P5 fixtures: each reports `older = true`; `GSTExport.reopen` returns `body_differs = false`; re-export asks with the older wording (checklist item "A v0.2.2 export reopens, reports older version, and re-exports without a hand-edit warning").
- Every generated shader in these tests is compiled (`GSTShaderCompile.compiles`).

**Implementation:**
- One `vertex()` builder: modulate always, `local_pos` when `local`.
- `GST_TEXEL` replaced in `_expand_filter_template` from a per-input expansion chosen next to `_filter_sample_mapping`.
- `BODY_REVISION = 2`; every header now writes `gen: 2`.
- Golden re-freeze: run `capture_codegen_golden.gd` once on `4.4`. Review the diff: every changed line is one of the `gst_modulate` varying, the `vertex()` lines, the output-line multiply, a `* vec2(1.0)` texel term, the rewritten template lines, or the header `gen` key. The two new fixtures are reviewed whole.
- Harness fixed cases added:
  - `fixed:outline_texel_32x64`: `outline` with `unit = texel`, thickness `1`, over `source/texture` on the `32x64` texture; the outline band is 1 texel on both axes (checklist).
  - `fixed:texel_colorrect`: a `texel` filter over a generated layer on a textureless `ColorRect` (decision 38 unverified item).
  - `fixed:texel_in_tap`: a `texel` filter nested inside a tap closure (decision 38 unverified item; checklist).
  - `fixed:schema3_uv_regression`: reopen `pre_v0_3_exports/recipes__clouds.txt` through `GSTExport.reopen`, re-export, render both files on plain nodes with white modulate; images are byte-identical (checklist; P6).
  - `observe:colorrect_color` (P15): printed, never fails the run.

**Verification:**
- Unit wrapper on `4.4` and `4.7`.
- Harness on `4.7` Compatibility, Mobile, Forward+.
- `run_render_checks.gd`, `run_recipe_motion_checks.gd`, `run_tap_probe_render.gd` on `4.7` Compatibility and Forward+.

**Exit criteria:**
- Harness exits `0` on all three renderers; `fixed:modulate` passes.
- `golden fixtures checked: 81`; golden diff reviewed as above and recorded.
- Any failure of `fixed:texel_colorrect` or `fixed:texel_in_tap` triggers C1.

**Blockers:** none (B3, B4 resolved 2026-12-17).

**Wired-by:** phase `5` (`param_range` read by `GSTLayer` and `GSTRandomize`).

## Phase 5: Texel unit in the editor

**Status:** committed (2026-12-17)

**Goal:** New layers of the five filters are created with `unit = texel`, and every range reader uses the layer's unit.

**Files:**
- `addons/goshade_turbo/model/gst_layer.gd` (`_get_property_list` hint and `_get` default through `param_range`).
- `addons/goshade_turbo/ui/gst_randomize.gd` (range through `param_range`).
- `addons/goshade_turbo/ui/gst_material_sync.gd` (`:153` unset-param default through `param_range`; added at phase 4 review).
- `addons/goshade_turbo/ui/gst_undo.gd` (one helper beside `_write_texture_defaults` sets `unit = &"texel"` when the entry's `code` contains `GST_TEXEL`; called from every add path that calls `GSTStackOps.add_layer`).
- Five filter manifests (`description` text per B5).
- `tests/test_randomize_range.gd`, `tests/test_texel_editor.gd` (new).

**Tests first:**
- Each `GSTUndo` add path creates a `box_blur`, `chromatic_split`, `outline`, `pixelate`, `slope_light` layer with `unit = texel`; `dither` and non-filters keep `uv`.
- A new texel layer's absent param reads `texel_default`; its property hint string uses `texel_min` / `texel_max`.
- Randomize keeps texel layers inside the texel range and uv layers inside the uv range.
- Layers loaded from `sandbox/stacks/ref_filter_*.tres` keep `uv` and render unchanged (golden test still passes).
- Undo of an add removes the layer; `next_id` behavior unchanged.

**Verification:** unit wrapper on `4.4` and `4.7`; editor smoke selector `8` (randomize) on `4.4`.

**Exit criteria:** tests pass; golden fixtures unchanged.

**Blockers:** none (B5 resolved 2026-12-17).

## Phase 6: Source coord blocks in the editor

**Status:** committed (2026-12-18)

**Goal:** `source/texture` and `source/screen` carry a coord block: new layers get an identity block, and a `null` block shows identity values and becomes a real block on its first edit.

**Files:**
- `addons/goshade_turbo/library/source/texture.tres`, `screen.tres` (`coord = true`; edit as text).
- `addons/goshade_turbo/ui/gst_inspector_column.gd` (`_rebuild_coord_rows` binds a detached identity `GSTCoordBlock` for a source layer with `coord == null`; the first committed edit routes to the new undo action).
- `addons/goshade_turbo/ui/gst_undo.gd` (one action that assigns a new block with the edit applied; undo restores `null`; warp assignment on a `null`-block source uses the same action).
- `addons/goshade_turbo/model/gst_stack_ops.gd` (`validate_warp_assignment` treats a `null` block on `source/texture` / `source/screen` as identity).
- `addons/goshade_turbo/ui/gst_main_panel.gd` (warp row availability reason at `:2487` covers a `null`-block source).
- `tests/test_source_coord_editor.gd` (new), `tests/gst_editor_ui_source_coord_smoke.gd` (new), `tests/gst_editor_smoke.gd` (selector `ui_source_coord`).
- Added 2026-12-18 (owner, after build): `tests/test_codegen_color.gd`, `tests/test_slope_light.gd` (helpers pass `coord = false` for source entries so they keep testing the `null`-block line); `docs/dev/EDITOR_SMOKE.md` (evidence log).

**Tests first:**
- Every `GSTUndo` add path creates `source/texture` and `source/screen` layers with an identity block; the stack header becomes schema `4`.
- An old source layer (`coord == null`): one coord edit creates a block in one undo action; undo returns `coord` to `null` and the fingerprint to its prior value.
- Warp assignment on a `null`-block source creates the block and sets the warp in one action.
- `can_bypass` still refuses sources with the source reason.
- Smoke: an old `ref_source_texture.tres` shows coord rows with identity values; one edit is one undo action; the preview recompiles with the block.

**Verification:** unit wrapper on `4.4` and `4.7`; `GST_EDITOR_SMOKE=ui_source_coord` on `4.4`; harness on `4.7` Compatibility.

**Exit criteria:** tests and smoke pass; golden fixtures unchanged (stored stacks keep `null` blocks).

**Blockers:** none beyond phase `4`.

## Phase 7: Recipe re-tune to texel

**Status:** committed (2026-12-18)

**Goal:** Re-tune the bundled recipes that use the five filters to `unit = texel` and set the final texel ranges.

**Files:**
- `addons/goshade_turbo/recipes/outline.tres`, `addons/goshade_turbo/recipes/clouds.tres` (filter layers to `unit = texel`, values tuned).
- Five filter manifests (`texel_*` adjustments, owner).
- `tests/fixtures/codegen_golden/recipes__outline.txt`, `recipes__clouds.txt` (re-captured, P8).
- Added 2026-12-18 (after build, same rule as the phase 6 helper fix): `tests/test_randomize_range.gd`, `tests/test_recipe_roundtrip.gd` (range assertions read `GSTManifestEntry.param_range(param, layer.unit)`).

**Implementation:**
- Render both recipes with `run_render_checks.gd -- --write-screenshots`; the owner compares against the pre-tune screenshots and approves.
- Sandbox `ref_*` stacks stay `uv`; they are the uv regression set.

**Verification:** unit wrapper on `4.4` and `4.7`; harness, render and motion checks on `4.7` Compatibility, Mobile, Forward+.

**Exit criteria:** owner visual approval recorded in `docs/dev/EDITOR_SMOKE.md`; only the two recipe fixtures changed in `tests/fixtures/codegen_golden/`; all runners pass.

**Blockers:** owner tuning (decision 38).

## Phase 8: Exposed param names: model, validation, codegen, material sync

**Status:** committed (2026-12-18)

**Goal:** A layer's `exposed` entries rename its uniforms in codegen and in the preview material, with validation of every name.

**Files:**
- `addons/goshade_turbo/codegen/gst_uniform_names.gd` (layer-aware `layer_param_uniform(layer, function, param)` and `layer_param_amount_uniform(...)`: the exposed name and `<exposed>_amount`, else the id-based names; doc comment amended per decision 43).
- `addons/goshade_turbo/codegen/gst_reserved_names.gd` (new `GSTReservedNames`: Godot `canvas_item` shading keywords and built-ins for Godot `4.4`, sourced from the Godot docs via Context7 at implement time; codegen-declared identifiers).
- `addons/goshade_turbo/codegen/gst_codegen.gd` (all param and amount uniform names through the layer-aware functions).
- `addons/goshade_turbo/ui/gst_material_sync.gd` (same).
- `addons/goshade_turbo/model/gst_stack_ops.gd` (`validate_exposed_name(stack, layer_id, param_name, name, library) -> {ok, reason}`, `set_exposed`, `clear_exposed`; `duplicate_layer` leaves `exposed` empty, already true from phase `2`).
- `addons/goshade_turbo/io/gst_header.gd`, `addons/goshade_turbo/io/gst_stack_io.gd` (load-time validation per B7).
- `tests/test_exposed_names.gd` (new), `tests/test_uniform_names.gd`, `tests/test_material_sync.gd`, `tests/test_header_roundtrip.gd`, `tests/test_stack_io.gd`.
- Added 2026-12-18 (after build): `tests/run_reserved_name_checks.gd` (reserved-name compile probe as a child process; a failing compile prints `ERROR:`, which the unit wrapper would count as a failure, so it runs as a child process).

**Tests first:**
- Type gate: `float`, `int`, `color`, `vec3` accepted; `vec2` and `texture` refused.
- Refused names, each with its reason: `l5`, `l5_x`, `l5abc`, `coord5`, `space_coord`, `local_pos`, `luma`, `luma_x` (prefixed), `hash`, a filter template local (`center_a` from `outline`), `gst_x`, `a__b`, `5a`, `TIME`, `UV`, `uniform`, a duplicate of another exposed name, another exposed name plus `_amount`.
- Template locals come from a scan of every filter template's declarations; the test asserts `center_a`, `neighbor_a`, `sum`, `cell`, `snapped` are found.
- Codegen: an exposed param's uniform uses the name; a linked exposed param's amount uniform is `<exposed>_amount`; unexposed params keep id-based names; `group_uniforms` lines unchanged; every result compiles.
- An exposed name survives a layer rename, a reorder, a header roundtrip and a `.tres` roundtrip (checklist).
- Material sync binds values under the exposed name.
- B7 load refusal for an invalid name in a header and in a `.tres`.

**Verification:** unit wrapper on `4.4` and `4.7`; golden test unchanged; harness on `4.7` Compatibility.

**Exit criteria:** tests pass; golden fixtures unchanged; `GSTUniformNames` is the only file that builds a uniform name (grep for `"l%s_` outside it returns nothing).

**Blockers:** B6, B7.

**Wired-by:** phase `9` (`set_exposed`, `clear_exposed`, `validate_exposed_name` called by `GSTUndo` and the inspector).

## Phase 9: Exposed param names: inspector control and undo

**Status:** committed (2026-12-18)

**Goal:** The `Parameters` row exposes a param under a user-given name through the approved mockup, one undo action per change.

**Files:**
- `addons/goshade_turbo/ui/gst_undo.gd` (`set_exposed(layer_id, param_name, name) -> {ok, reason}`; a refused name registers no action).
- `addons/goshade_turbo/ui/gst_inspector_column.gd` (row control per the B6 mockup; refusal text below the control).
- `addons/goshade_turbo/ui/gst_main_panel.gd` (refusal routing, only if the mockup places the message outside the inspector).
- `tests/test_exposed_undo.gd` (new), `tests/gst_editor_ui_exposed_names_smoke.gd` (new), `tests/gst_editor_smoke.gd` (selector `ui_exposed_names`).
- Added 2026-12-18 (owner, after build): `addons/goshade_turbo/model/gst_stack_ops.gd`, `addons/goshade_turbo/codegen/gst_reserved_names.gd`, `tests/test_exposed_names.gd` (reserve library function parameter and local names); `tests/gst_editor_ui_param_links_smoke.gd` (color row line holds `Expose`).

**Tests first:**
- Expose, rename and un-expose are one undo action each; undo restores the prior `exposed` and the fingerprint.
- A refused name leaves the stack and the undo history unchanged.
- Smoke: expose a float param, type an exposed name, preview recompiles with the new uniform name; type `l5`, the refusal shows below the row; undo reverts the expose.

**Verification:** unit wrapper on `4.4` and `4.7`; `GST_EDITOR_SMOKE=ui_exposed_names` on `4.4` and `4.7`.

**Exit criteria:** tests and smoke pass; the row matches the approved mockup (owner check recorded).

**Blockers:** B6.

**Wires:** `GSTUndo.set_exposed` from the inspector row.

## Phase 10: Export material

**Status:** committed (2026-12-18)

**Goal:** Every export writes `<name>_material.tres` beside `<name>.gdshader`, holding texture params only, and re-export keeps the user's other params.

**Files:**
- `addons/goshade_turbo/io/gst_export_material.gd` (new `GSTExportMaterial`: `material_path(shader_path)`, `write(stack, library, shader_path, old_defaults = {}) -> {ok, reason, path}`; `shader_defaults(text)`, fix pass 2).
- `addons/goshade_turbo/io/gst_export.gd` (`write` calls the material writer after a successful shader write, P14; result carries `material_path`).
- `addons/goshade_turbo/ui/gst_main_panel.gd` (export message names both files; `EditorFileSystem.update_file` for the material).
- `tests/test_export_material.gd` (new), `tests/run_export_render_checks.gd` (P3 switch; new fixed case).
- Added 2026-12-18 (phase 10 review): `tests/gst_editor_smoke.gd` (`_cleanup_phase6_files` also removes the `_material.tres`), `docs/TESTING.md` (fixed-case list).

**Tests first:**
- File name `<name>_material.tres` in the shader's folder; a stack named like a saved stack in the same folder does not overwrite it.
- The material's shader is the exported `.gdshader` by path.
- Texture params only: set texture params are written; slider params are absent.
- Re-export loads the existing material, rewrites texture params, keeps a non-texture param the user set (checklist), drops a param whose uniform no longer exists in the shader (decision 41).
- A stack with no texture param still writes the material.
- A deleted material is re-created at the same path.
- Harness: `fixed:clouds_material` loads `clouds_material.tres` onto a plain `Sprite2D` with no manual param and matches the preview (checklist "clouds exported and applied to a node renders its ramp with no manual assignment"). The per-stack loop loads each `_material.tres` (P3 switch).

**Verification:** unit wrapper on `4.4` and `4.7`; harness on `4.7` Compatibility, Mobile, Forward+; editor smoke selector `6` on `4.4`.

**Exit criteria:** tests, harness and smoke pass. The decision 41 unverified item (a scene referencing a deleted material by uid) is checked by hand in the editor and recorded, not gated.

**Blockers:** none.

**Wired-by:** phase `11` (Apply assigns the written material).

## Phase 11: Apply to selected node

**Status:** committed (2026-12-18)

**Goal:** An Apply button exports when needed and assigns the material to every selected `CanvasItem` as one scene undo action.

**Files:**
- `addons/goshade_turbo/ui/gst_apply.gd` (new `GSTApply`: static `refusal_reason(nodes, doc, picker_open) -> String`; `assign(nodes, material, undo_redo: EditorUndoRedoManager)`).
- `addons/goshade_turbo/ui/gst_main_panel.gd` (button, state refresh on `EditorInterface.get_selection().selection_changed`, document switch, coord space change, save; Apply flow).
- `addons/goshade_turbo/ui/gst_main_panel.tscn` (button node, per B10).
- `addons/goshade_turbo/ui/gst_document.gd` (stored export path, per B8 recommendation).
- `tests/test_apply_refusal.gd` (new), `tests/gst_editor_apply_smoke.gd` (new), `tests/gst_editor_smoke.gd` (selector `ui_apply`).

**Tests first:**
- `refusal_reason`: nothing selected is a `CanvasItem`; stack unsaved (B9); coord space `local` (reason states a shared material cannot hold a per-node `gst_rect_size`); picker open (`docs/canon/editor-ui.md` mutating toolbar rule).
- Smoke: first Apply on a never-exported stack opens the export dialog; the chosen path is stored; the material is assigned.
- Smoke: second Apply with no stack change does not rewrite the shader file (modified time unchanged); after a param change it re-exports to the stored path.
- Smoke: Apply on a selected `Sprite2D`, `TextureRect` and `Label`; one `EditorInterface.get_editor_undo_redo()` undo reverts each (checklist).
- Smoke: mixed selection with a `Node3D` assigns to the `CanvasItem` nodes, skips the rest, one undo action (design edge case).
- Smoke: Apply disabled with its reason on a `local` stack (checklist).

**Verification:** unit wrapper on `4.4` and `4.7`; `GST_EDITOR_SMOKE=ui_apply` on `4.4` and `4.7`.

**Exit criteria:** tests and smoke pass; the stack's own `UndoRedo` history is unchanged by Apply.

**Blockers:** B8, B9, B10.

**Wires:** `GSTApply.assign` and `GSTExportMaterial.write` from the Apply button.

## Phase 12: User docs and canon

**Status:** committed (2026-12-18)

**Goal:** Record the v0.3 contracts in user docs, canon and the release-note draft.

**Files:**
- `docs/USAGE.md` (modulate, `ColorRect` color from P15's observation, texel units, export material, Apply and its `local` refusal, exposed names, older-version re-export, source coord blocks: Position and movement on `source/texture` and `source/screen`).
- `docs/LIBRARY.md` (five filter offset params in texels; `source/texture`, `source/screen` coord blocks).
- `README.md`, `addons/goshade_turbo/README.md` (export writes a shader and a material; Apply; matching wording per `docs/canon/conventions.md`).
- `docs/canon/codegen.md` (modulate varying and `vertex()`, `GST_TEXEL`, `gen` and `BODY_REVISION`, schema `4` rule, exposed uniform names, source coord blocks, golden scope).
- `docs/canon/stack-model.md` (`unit`, source coord blocks), `docs/canon/editor-ui.md` (Apply, exposed row), `docs/canon/testing.md` (export render harness, tapped stacks in golden scope), `docs/canon/naming.md` (`gst_modulate`, `<name>_material.tres`), `docs/canon/glossary.md` (`texel`, `exposed`, `gen`), `docs/canon/INDEX.md` (source ref `V0_3 d<n>`; recorded supersede: decision 43 amends `DESIGN.md d25`/`V0_2 d25` uniform naming).
- `docs/dev/V0_3_RELEASE_NOTES.md` (new, P16).
- `docs/dev/CURRENTNESS_AUDIT.md` (ticks, if the audit lists v0.3 items).
- Addendum 2026-12-18: `docs/canon/design-rules.md` (export material, older exports), `docs/TESTING.md` (reserved-name probe, v0.3 smoke selectors).

**Verification:** grep: no canon or user doc states "uniform names stay id-based", "`3` is the highest schema", or "offsets in UV units" as current. README rules from `~/.claude/CLAUDE.md` hold (no banned words, no em-dashes).

**Exit criteria:** grep checks return nothing; both READMEs match.

**Blockers:** none.

## Phase 13: Version matrix

**Status:** committed (2026-12-18)

**Goal:** Prove the v0.3 release checklist on `4.4`, `4.6.2`, `4.7`.

**Files:** `docs/dev/EDITOR_SMOKE.md` (evidence).
- Addendum 2026-12-18: `tests/gst_editor_apply_smoke.gd` (teardown clears selection), `tests/run_export_render_checks.gd` (`editor_save:<recipe>` cases), `addons/goshade_turbo/io/gst_export_material.gd` + `tests/test_export_material.gd` (`FLOAT_TOLERANCE` `1e-5` for 4.4 six-digit `.tres` floats), `docs/dev/CURRENTNESS_AUDIT.md`.

**Verification:**
- Unit wrapper on `4.4`, `4.6.2`, `4.7`.
- `run_export_render_checks.gd`, `run_render_checks.gd`, `run_recipe_motion_checks.gd` on each engine with Compatibility, Mobile, Forward+.
- `run_tap_probe_render.gd` on each engine with Compatibility and Forward+.
- Editor smoke selectors `6`, `8`, `ui_source_coord`, `ui_exposed_names`, `ui_apply` on `4.4` and `4.7`.
- Release checklist coverage:

| Checklist item | Covered by |
|---|---|
| harness passes on three renderers | phase `13` harness runs |
| modulate `(1, 0, 0, 0.5)` renders tinted at half alpha | `fixed:modulate` |
| `outline` thickness `1` texel on 32x64 | `fixed:outline_texel_32x64` |
| texel filter nested in a tap closure | `fixed:texel_in_tap` |
| schema 3 uv-filter stack byte-identical after reopen | `fixed:schema3_uv_regression` |
| `clouds` renders its ramp with no manual assignment | `fixed:clouds_material` |
| re-export keeps a user-set non-texture param | `tests/test_export_material.gd` |
| Apply on `Sprite2D`, `TextureRect`, `Label`; undo reverts each | `ui_apply` smoke |
| Apply disabled with its reason on `local` | `tests/test_apply_refusal.gd`, `ui_apply` smoke |
| v0.2.2 export reports older, re-exports without hand-edit warning | `tests/test_overwrite_check.gd` (phase `4`) |
| schema 1 to 3 headers and `.tres` reopen at v0.3 defaults | `tests/test_schema_4.gd` |
| exposed name survives rename, reorder, save/reopen | `tests/test_exposed_names.gd` |
| exposed `l5`, `coord5`, `luma`, a built-in refused | `tests/test_exposed_names.gd` |
| `test_document_fingerprint.gd` passes | unit wrapper |
| every recipe passes rendered and motion checks | render and motion runs |
| runs on `4.4`, `4.6`, `4.7` | this phase |

**Exit criteria:** every run exits `0` with no `ERROR:`, `SCRIPT ERROR` or `Parse error` line; evidence recorded per engine and renderer; `project.godot` `config/features` reads `"4.4"`; `git status` shows no manifest churn. Ticking the design doc's release checklist is the orchestrator's call.

**Blockers:** none.

## Cross-cutting concerns

### Header format (on-the-wire)

- What changes: `schema: 4` and `ACCEPTED_SCHEMAS = [1, 2, 3, 4]` (phase `2`); `unit`, `exposed` layer keys (phase `2`); `gen` key (phase `3` parse, phase `4` write per B1).
- Affects: every exported `.gdshader`, `GSTExport.reopen`, `GSTOverwriteCheck`, the golden fixtures, v0.2.x installs.
- A v0.2.x install refuses schema `4` headers with `unknown stack header schema`. Schema `2` / `3` headers with `gen: 2` open in v0.2.x, which ignores `gen` and reports the new body as hand-edited.
- Ordering: schema rule before any codegen reads `unit` or `exposed`.
- Rollback: a reverted build refuses schema `4` exports; re-export from the `.tres` after clearing `texel`, `exposed` and source blocks.

### Stack `.tres` format and fingerprint

- What changes: `GSTLayer.unit`, `GSTLayer.exposed`, omitted at default (phase `2`); source layers gain non-null coord blocks (phase `6`); B8 alternative adds a stack field.
- Affects: `GSTStackIO`, `GSTDocumentRecovery` records (`ResourceSaver` of `GSTStack`), `GSTDocument.compute_fingerprint`, `tests/test_document_fingerprint.gd`.
- Unverified: a v0.2.x install loading a `.tres` with `unit` or `exposed` keys. Phase `2` records the result on `v0.2.3`.
- Rollback: drop the two keys from the `.tres`; the layers read `uv` and no exposed names.

### Codegen body and golden fixtures

- What changes: every export body (phase `4`): `gst_modulate`, `vertex()`, `* vec2(1.0)` in five filters, header `gen: 2`.
- Affects: `GSTOverwriteCheck` on every older export (reported older, decision 39), every golden-text test, `test_overwrite_check_reports_no_difference_on_each_fixture`.
- Ordering: phase `1` captures pre-v0.3 exports; phase `4` re-freezes once; phase `7` re-captures two recipe fixtures (P8); every later phase reruns the golden test unchanged.
- Behavior change for users: a node with `modulate` set starts tinting after re-export; a `ColorRect` multiplies by its `color` (release notes, phase `12`).
- Rollback: revert phase `4` with its fixtures; `BODY_REVISION` returns to `1`.

### Uniform naming contract

- What changes: exposed params emit user names (phase `8`); amends `DESIGN.md d25` and `docs/canon/codegen.md` "Uniform naming is frozen".
- Affects: `GSTCodegen`, `GSTMaterialSync`, game code that reads uniforms, export material params (phase `10` drops stale names).
- `GSTUniformNames` stays the single source of every uniform name.
- Unexposed names are unchanged; no existing export changes uniform names.

### Library manifest data

- What changes: five filter `code` templates and `texel_*` keys (phase `4`), descriptions (phase `5`), ranges re-tuned (phase `7`); `source/texture`, `source/screen` `coord = true` (phase `6`).
- Affects: every manifest load, `print_roster.gd`, `test_library_index.gd`, the picker.
- Manifests are hand-edited text; never re-saved by any engine; check `git status` after `4.7` runs.
- Rollback: absent `texel_*` keys make a texel layer a codegen error (P10); revert manifests together with recipes.

### Filter template token set

- What changes: `GST_TEXEL` added (phase `4`).
- Affects: `_expand_filter_template` stray-token check, the manifest `code` doc comment, `docs/canon/codegen.md`.

### Shared editor state and undo

- `GSTUndo` gains the source-block materialize action (phase `6`) and `set_exposed` (phase `9`); both mutation-first, refused edits register no action.
- Apply registers on `EditorInterface.get_editor_undo_redo()` (scene history), never on the document's `UndoRedo` (phase `11`). `docs/canon/editor-ui.md` keeps scene history separate; Apply adds a scene edit there and never clears or rewrites it.
- Apply state listens to `EditorSelection.selection_changed`; the connection is released when the panel exits the tree.

### Export output files

- What changes: a `<name>_material.tres` beside every `.gdshader` (phase `10`).
- Affects: Export, Apply, user projects (new file per export), `EditorFileSystem` refresh.
- Material re-export never asks; the shader overwrite rules (`DESIGN.md d9`, decision 39) are unchanged.
- Unverified: uid re-resolution after a deleted material is re-created (phase `10` records it).

### Generated files, assets and release configuration

- New scripts get Godot-generated `.gd.uid` companions; commit them, never hand-edit. New `class_name` scripts (phases `8`, `10`, `11`) require a re-import before `-s` runs.
- `project.godot` `config/features` stays `"4.4"`; no API newer than `4.4` (`EditorInterface.get_selection`, `get_editor_undo_redo` exist in `4.4` per decision 42).
- CI: `.github/workflows/tests.yml` runs the unit wrapper on `4.4.1`, `4.6.2`, `4.7` and picks up new `tests/test_*.gd` files. The GPU harness is local only.
- Release gate G1 (v0.2.3) precedes the phase `1` commit. No v0.3 version bump, tag or release is planned here.
