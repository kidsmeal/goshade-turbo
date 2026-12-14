# GoShade Turbo v0.3: design

Status: draft, grilled 2026-12-14 through `/claudhd:design` (roadmap `r-1214-1`). Not yet audited by the design-reviewer. Extends `docs/dev/DESIGN.md`, `docs/dev/V0_2_DESIGN.md` and `docs/dev/FIELD_TAPS_reviewed.md`. Decision numbers continue from 35. Every earlier decision stays in force unless a decision here names the one it amends.

Sources: the owner's v0.3 goals writeup (2026-12-13), the audit of `main` at `d047da9` (2026-12-09), re-checked against `d2d3a17`, and the grill of 2026-12-14.

Intent: a developer selects a sprite, picks an effect, adjusts it, and has it working in their game without opening a shader editor or inspecting the exported material.

## Release split (grill 2026-12-14)

- v0.2.3: field taps, released alone before any v0.3 code. Already tested on `4.4`, `4.6`, `4.7`.
- v0.3: decisions 36 to 44, build phases 1 to 5. Export correctness, material plus Apply, exposed param names, source coord blocks.
- v0.3.1: decisions 45, 47, 48, build phases 6 and 7. Display names, thumbnails, game-effect recipes. Independent of the export work.
- Former decision 46 (inspector fixes) leaves this doc. Its three items go to the `/claudhd:quick` batch.
- Store listings in `docs/dev/STORE_LAUNCH.md` are not a v0.3 gate. Owner posts to itch on their own schedule.

## Problem

Each line was checked against `main` at `d2d3a17`.

- Export writes a `.gdshader` only (`io/gst_export.gd`). The addon has no material file and no assign-to-node code.
- Texture params do not travel with the export. `_param_uniform_line` emits `uniform sampler2D` with no default, so `recipes/clouds.tres` loses its `ramps/clouds_day.tres` ramp until the user assigns it on the material.
- Exports drop `CanvasItem.modulate`. Probe 2026-12-09, Godot `4.7`, white sprite with modulate `(1, 0, 0, 0.5)`: no shader renders `(0.498, 0, 0)`, a one-layer `source/texture` export renders `(1, 1, 1, 1)`.
- Filter offsets are UV units: `box_blur.radius`, `chromatic_split.offset`, `outline.thickness`, `pixelate.cell_size`, `slope_light.radius`. `outline` default `0.003` is `0.19` texel on a 64 px sprite; its max `0.02` is `1.28` texel. Arithmetic, not rendered.
- `local` coord space needs `gst_rect_size` written by a script on the exported node (`docs/USAGE.md`, `codegen/gst_codegen.gd` `_vertex_function`).
- `tests/run_render_checks.gd` renders through `GSTPreview` only. No test renders an exported file on a plain node.
- Game code that drives a param addresses it as `l<id>_<function>_<param>`, e.g. `l5_gst_smoothstep_edge0`.
- Stack rows show the GLSL function name (`gst_stack_list.gd` `_row_text`). `GSTManifestEntry` has no display name field. (v0.3.1)
- Start-screen recipe buttons are text only (`gst_main_panel.gd` `_refresh_recipe_buttons`). (v0.3.1)

## Design: v0.3

### Export correctness

36. Schema bump, once.
- `GSTHeader` writes `schema: 4` when a stack uses any v0.3 model field, else the schema it writes today (`2` or `3`). `ACCEPTED_SCHEMAS` becomes `[1, 2, 3, 4]`.
- Same rule as decision 23 and `FIELD_TAPS_reviewed.md` section 7.
- Model fields that ride on it: exposed param names (decision 43), the per-filter `unit` field (decision 38), a coord block on `source/texture` and `source/screen` (decision 44).

37. Modulate preserved, always on.
- Codegen emits `varying vec4 gst_modulate;`, sets it from `COLOR` in `vertex()`, and multiplies the output line by it.
- `local` space already emits `vertex()`; both assignments share one function.
- Covers `modulate`, `self_modulate`, per-vertex colors and `Label` font color, which all arrive through vertex `COLOR`.
- No Output option. An option is added only on a reported need.
- Every export body changes. Golden fixtures under `tests/fixtures/codegen_golden/` are re-frozen once, in the same phase as decisions 38 and 44.
- Behavior change: re-exporting a v0.2 shader makes a node with modulate set start tinting. The v0.3 release notes state it.

38. Filter offsets in texels, per-filter unit.
- `GSTLayer` gains `unit: StringName`, `&"uv"` or `&"texel"`, read by the five filters with an offset param: `box_blur`, `chromatic_split`, `outline`, `pixelate`, `slope_light`. No UI control.
- Layers loaded from a schema `1` to `3` header or `.tres` get `unit = &"uv"` and render byte-identical to v0.2.2. New filter layers get `unit = &"texel"`.
- With `unit == &"texel"`, the filter template multiplies its offset param by a new token `GST_TEXEL` (`vec2`), and the param range is stated in texels.
- `GST_TEXEL` expands by what the filter reads:
  - `source/texture`: `TEXTURE_PIXEL_SIZE`.
  - `source/screen`: `SCREEN_PIXEL_SIZE`.
  - `source/image`: `1.0 / vec2(textureSize(<sampler>, 0))`.
  - A generated layer, by stack coord space: `uv` reads `TEXTURE_PIXEL_SIZE`, `screen_uv` reads `SCREEN_PIXEL_SIZE`, `local` reads `1.0 / gst_rect_size`. One texel is one pixel of the node.
- Rejected: `fwidth(space_coord)`. Its value changes with camera zoom and node scale.
- Rejected: converting stored UV values on load. The result depends on the texture size at load time.
- Unverified: `TEXTURE_PIXEL_SIZE` on a node with no texture (`ColorRect`). Decision 40 carries it as a fixed case.
- Bundled recipes are re-tuned to `texel` in build phase 3.

39. Codegen revision in the header.
- The `// stack:` JSON gains `gen: <int>`, the codegen body revision. Absent reads as `1`. v0.3 writes `2`.
- `GSTOverwriteCheck` compares the on-disk body to a fresh codegen of the header, so any body change reports every older export as differing.
- With `gen` below the current revision, the check reports "exported by an older version" and the panel offers re-export. It no longer reports a hand edit for that case.
- Limit: an older export that was also hand-edited is indistinguishable without the old codegen. It is reported as older.

40. Export render harness.
- New `tests/run_export_render_checks.gd`, GPU session, same rule as `run_render_checks.gd`.
- For every bundled recipe and `sandbox/stacks/` entry: export to a temp `.gdshader`, load it on a plain `Sprite2D` in a `SubViewport` with no `GSTPreview`, compare to the preview render of the same stack.
- Fixed cases on top: modulate `(1, 0, 0, 0.5)`, a non-square texture (32x64), an `AtlasTexture` region, a texture-param stack loaded through the exported material (decision 41), a `texel`-unit filter over a generated layer on a textureless `ColorRect` (decision 38).
- Built first. It fails on the modulate case until decision 37 lands; that failure is the red test.

### Workflow

41. Export material.
- Export writes `<name>.tres`, a `ShaderMaterial` referencing `<name>.gdshader`, beside the shader.
- The material stores texture params only. Slider values stay shader defaults, so a re-export changes every node that uses the shader without a stale override.
- Re-export loads an existing material, rewrites its texture params and keeps any other param the user set on it.
- A stack with no texture param still gets the material file: Apply (decision 42) needs one resource to assign.

42. Apply to selected node.
- A panel button exports if needed, then assigns the material to every selected `CanvasItem` in the edited scene.
- Selection through `EditorInterface.get_selection().get_selected_nodes()`; the assignment is registered on `EditorInterface.get_editor_undo_redo()` so the scene's own undo reverts it. Both signatures verified against the Godot API reference on 2026-12-13.
- Disabled with a stated reason when nothing selected is a `CanvasItem`, the stack is unsaved, or the stack's coord space is `local`.
- `local` reason: a shared material cannot hold a per-node `gst_rect_size`. A script-free `local` definition is out of v0.3.
- A second preview source, "Selected node", loads the selected node's texture into the preview. Related: `IDEAS.md` "live scene node preview preset".

### Readability

43. Named params for game code.
- A float, int, color or vec3 param can be marked exposed with a user-given name. Its uniform is emitted under that name in place of `l<id>_<function>_<param>`.
- Stored on `GSTLayer` as `exposed: Dictionary`, param name to uniform name. Default empty, omitted from the header and `.tres` at default.
- Validation: GLSL identifier, unique in the stack, no `gst_` prefix, no `l<digits>_` prefix, no built-in name.
- `GSTUniformNames` stays the only place a uniform name is built.
- Amends decision 25 ("uniform names stay id-based"): unexposed params keep id-based names; a layer rename never changes an exposed name.
- Out: `instance uniform`.

44. Coord block on `source/texture` and `source/screen`.
- Both entries get `coord = true`. `_source_body_lines` emits `_coord_block_lines` and samples at `coord<id>`, the path `source/image` uses today (decision 28).
- Filters over them map `GST_UV` to `coord<id>`.
- Output alpha mode `texture` keeps reading `texture(TEXTURE, UV).a`, so a warped sprite keeps its silhouette.
- Existing layers load with `coord == null` and emit today's sampling line, so an old stack gains no uniforms.
- New `source/texture` and `source/screen` layers are created with an identity block.
- The inspector shows identity values for a `null` block and stores a real block on the first edit.
- Related: `IDEAS.md` "centered origin". `gst_transform` scales and rotates around `(0, 0)`, the sprite's top-left corner in `uv` space.

## Contracts touched

- `GSTHeader` `// stack:` JSON: `schema: 4`, `gen`, `unit`, `exposed`, source `coord`. Readers of schema `1` to `3` unchanged.
- `GSTLayer` `.tres`: `unit`, `exposed`. Both omitted at default.
- `GSTOverwriteCheck` result: a new "older version" state beside "matches" and "hand-edited".
- Filter template token set: `GST_TEXEL` added.
- Export output: a `.tres` beside every `.gdshader`.
- Exported uniform names: exposed params change name; unexposed params unchanged.
- `docs/USAGE.md`: modulate, texel units, Apply, exposed names, the `local` Apply refusal.

## Edge cases

- A v0.2.2 export reopened: reported "older version", re-exported without a hand-edit warning (decision 39).
- A v0.2.2 export hand-edited: reported "older version"; the hand edit is lost on re-export (decision 39 limit).
- A `texel` filter rewired from a texture source to a generated layer: `unit` stays `texel`, `GST_TEXEL` switches expansion per decision 38.
- An exposed name collides after a layer duplicate: the duplicate drops its `exposed` entries.
- Apply with a mixed selection: assigns to the `CanvasItem` nodes, skips the rest, one undo action.
- Re-export with the `.tres` deleted: a new material is written; nodes holding the old resource path lose it.

## Out of v0.3

- Layer groups and duplicate with dependencies. Parked in `ROADMAP.md` Later.
- Uniform-only preview updates. Measured 2026-12-13, Godot `4.7`, RTX 5070 Ti laptop on AC, full codegen plus `shader.code` write on every frame: `flame` (11 layers, 149 lines) `2.0 ms` per frame, `clouds` (21 layers, 258 lines) `4.4 ms`, idle `0.4 ms`. Revisit trigger: a measurement above `16 ms` on the Android editor or on a shipped recipe.
- `custom` GLSL layer (decisions 31, 32), structural randomize, live code panel.
- `render_mode`, `light()`, vertex effects, `instance uniform`.
- `world` and screen-pixel coord spaces. A script-free `local` definition.
- Dead-layer pruning on export.
- New generators (`angular_gradient`, per-cell voronoi hash) unless a recipe in decision 48 needs one.
- Splitting `gst_main_panel.gd` and replacing the `EditorProperty` row scraping.
- Sprite and screen sources inside tap closures.

## Build order (architectural risks first)

v0.3:
1. Export render harness (decision 40). Red on the modulate case.
2. Schema 4, `gen` in the header, overwrite check wording (decisions 36, 39).
3. One codegen body change: modulate, `GST_TEXEL` with the `unit` field, source coord blocks (decisions 37, 38, 44). Golden fixtures re-frozen once. Bundled recipes re-tuned to `texel`.
4. Exposed param names: model, codegen, material sync, inspector control (decision 43).
5. Export material, Apply, selected-node preview source (decisions 41, 42).

v0.3.1:
6. Display names, thumbnails (decisions 45, 47).
7. Recipes and re-rendered media (decision 48).

## Release checklist (v0.3)

- [ ] `run_export_render_checks` passes for every bundled recipe on opengl3, mobile and forward_plus.
- [ ] A sprite with modulate `(1, 0, 0, 0.5)` renders tinted at half alpha through an export.
- [ ] `outline` at thickness `1` with `unit = texel` covers 1 texel on both axes of a 32x64 sprite.
- [ ] A schema 3 stack with a UV-unit filter renders byte-identical to its v0.2.2 export after reopen.
- [ ] `clouds` exported and applied to a node renders its ramp with no manual assignment.
- [ ] Apply assigns to a selected `Sprite2D`, `TextureRect` and `Label`; one editor undo reverts each.
- [ ] Apply is disabled with its reason on a `local` stack.
- [ ] A v0.2.2 export reopens, reports "older version", and re-exports without a hand-edit warning.
- [ ] Schema 1, 2 and 3 headers and `.tres` files reopen with every v0.3 field at its default.
- [ ] An exposed param keeps its uniform name across a layer rename, a reorder and a save/reopen.
- [ ] `tests/test_document_fingerprint.gd` passes with the v0.3 model fields.
- [ ] Every bundled recipe passes the rendered and motion checks.
- [ ] Runs on `4.4`, `4.6`, `4.7`.

## Deferred to v0.3.1

45. Display names.
- `GSTManifestEntry` gains `label: String`. All 65 library entries get one.
- Stack rows and picker rows show the user label, else the entry label. The function name moves to the row tooltip.
- Amends decision 25 ("the function name stays visible on every row").
- `group_uniforms` names and uniform names do not change.
- Checklist: no stack row or picker row shows a `gst_` identifier.

46. Moved to the `/claudhd:quick` batch (grill 2026-12-14): rotation shown in degrees, empty `Inputs`/`Parameters` sections hidden, row labels clipping at minimum panel width.

47. Recipe thumbnails.
- Start-screen recipe buttons and Recipes picker rows show a rendered tile.
- Each tile renders at first open and is cached. No tiles ship in the addon. Bundled and user recipes share the one path.
- `sandbox/gallery/render_gallery.gd` stays the source of the README and store tiles in `docs/media/recipes/`.

48. Game-effect recipes.
- The recipe list is written after the decision 40 harness runs, from what passes it.
- Candidates from `docs/dev/STORE_LAUNCH.md` that need no new entry: `hit_flash`, `damage_tint`, `freeze`, `petrify`, `burn_away`, `teleport_beam`, `shield_bubble`, `silhouette`.
- Newly buildable with decision 44: a sprite glitch tear, a screen heat haze, a screen shockwave.
- Still not buildable: `crt_screen` and `rarity_glow`. A tap closure cannot hold `source/texture` or `source/screen` (`FIELD_TAPS_reviewed.md` section 2), and `box_blur` over `outline` is a tap product of `45` against `TAP_PRODUCT_CAP = 16`.
- `hit_flash` and `burn_away` each expose one param by name (decision 43).

## Open questions

- v0.3.1, owner visual call: replace `assets/preview_default.png`, the base image of every tile and of the store media.
- v0.3.1, owner call: which recipes ship free in the addon and which go in a paid pack on itch, and the pack price (`$1` stated 2026-12-09, `STORE_LAUNCH.md` reads `$5`).
