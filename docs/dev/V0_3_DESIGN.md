# GoShade Turbo v0.3: design

Status: draft, 2026-12-13. Every decision below is a proposal. Not grilled through `/claudhd:design`, not reviewed, not on `docs/dev/ROADMAP.md`. Extends `docs/dev/DESIGN.md`, `docs/dev/V0_2_DESIGN.md` and `docs/dev/FIELD_TAPS_reviewed.md`. Decision numbers continue from 35. Every earlier decision stays in force unless a decision here names the one it amends.

Sources: the owner's v0.3 goals writeup (2026-12-13) and the audit of `main` at `d047da9` (2026-12-09), re-checked against `d2d3a17`.

## Goal

A developer selects a sprite, picks an effect, adjusts it, and has it working in their game without opening a shader editor or inspecting the exported material.

## What blocks the goal today

Each line was checked against `main` at `d2d3a17`.

- Export writes a `.gdshader` only (`io/gst_export.gd`). The addon has no material file and no assign-to-node code.
- Texture params do not travel with the export. `_param_uniform_line` emits `uniform sampler2D` with no default, so `recipes/clouds.tres` loses its `ramps/clouds_day.tres` ramp until the user assigns it on the material.
- Exports drop `CanvasItem.modulate`. Probe 2026-12-09, Godot `4.7`, white sprite with modulate `(1, 0, 0, 0.5)`: no shader renders `(0.498, 0, 0)`, a one-layer `source/texture` export renders `(1, 1, 1, 1)`.
- Filter offsets are UV units: `box_blur.radius`, `chromatic_split.offset`, `outline.thickness`, `pixelate.cell_size`, `slope_light.radius`. `outline` default `0.003` is `0.19` texel on a 64 px sprite; its max `0.02` is `1.28` texel. Arithmetic, not rendered.
- `local` coord space needs `gst_rect_size` written by a script on the exported node (`docs/USAGE.md`).
- `tests/run_render_checks.gd` renders through `GSTPreview` only. No test renders an exported file on a plain node.
- Stack rows show the GLSL function name (`gst_stack_list.gd` `_row_text`). `GSTManifestEntry` has no display name field.
- Start-screen recipe buttons are text only (`gst_main_panel.gd` `_refresh_recipe_buttons`).
- Game code that drives a param addresses it as `l<id>_<function>_<param>`, e.g. `l5_gst_smoothstep_edge0`.

## What v0.3 adds

- An export that matches the preview on a real node: modulate, texel-sized filters, a render harness that proves it.
- A one-step path from the panel to a node in the scene: material file plus Apply.
- Names and thumbnails a first-time user can read.
- Stable parameter names for game code.
- UV warp on `source/texture` and `source/screen`.
- A set of game-effect recipes built on the above.

One schema change and one codegen body change carry all of it.

## Proposed decisions

### Export correctness

36. Schema bump, once.
- `GSTHeader` writes `schema: 4` when a stack uses any v0.3 model field, else the schema it writes today (`2` or `3`). `ACCEPTED_SCHEMAS` becomes `[1, 2, 3, 4]`.
- Same rule as decision 23 and `FIELD_TAPS_reviewed.md` section 7.
- Model fields that ride on it: exposed param names (decision 43), texel-unit filter values if decision 38 converts them, a coord block on `source/texture` and `source/screen` (decision 44).

37. Modulate preserved.
- Codegen emits `varying vec4 gst_modulate;`, sets it from `COLOR` in `vertex()`, and multiplies the output line by it.
- `local` space already emits `vertex()`; both assignments share one function.
- Covers `modulate`, `self_modulate`, per-vertex colors and `Label` font color, which all arrive through vertex `COLOR`.
- Proposed: always on, no Output option. An option is added only on a reported need.
- Every export body changes. Golden fixtures under `tests/fixtures/codegen_golden/` are re-frozen once, in the same phase as decisions 38 and 44.

38. Filter offsets in texels.
- New filter template token `GST_TEXEL`, a `vec2`, expanded per source: `TEXTURE_PIXEL_SIZE` for `source/texture`, `SCREEN_PIXEL_SIZE` for `source/screen`, `1.0 / vec2(textureSize(<sampler>, 0))` for `source/image`.
- The five UV-unit params above are multiplied by `GST_TEXEL` in their templates and their ranges restated in texels.
- Open: the unit when a filter taps a generated layer, which has no texture. Options are the node's `TEXTURE_PIXEL_SIZE` or a screen-pixel unit from `fwidth(space_coord)`. Unverified: `TEXTURE_PIXEL_SIZE` on a node with no texture.
- Open: existing stacks. Either convert stored values on load or keep a per-filter UV mode. Bundled recipes are re-tuned either way.

39. Codegen revision in the header.
- The `// stack:` JSON gains `gen: <int>`, the codegen body revision. Absent reads as `1`. v0.3 writes `2`.
- `GSTOverwriteCheck` compares the on-disk body to a fresh codegen of the header, so any body change reports every older export as differing.
- With `gen` below the current revision, the check reports "exported by an older version" and the panel offers re-export. It no longer reports a hand edit for that case.
- Limit: an older export that was also hand-edited is indistinguishable without the old codegen. It is reported as older.

40. Export render harness.
- New `tests/run_export_render_checks.gd`, GPU session, same rule as `run_render_checks.gd`.
- For every bundled recipe and `sandbox/stacks/` entry: export to a temp `.gdshader`, load it on a plain `Sprite2D` in a `SubViewport` with no `GSTPreview`, compare to the preview render of the same stack.
- Fixed cases on top: modulate `(1, 0, 0, 0.5)`, a non-square texture (32x64), an `AtlasTexture` region, a texture-param stack loaded through the exported material (decision 41).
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
- Disabled with a stated reason when nothing selected is a `CanvasItem` or the stack is unsaved.
- A second preview source, "Selected node", loads the selected node's texture into the preview. Related: `IDEAS.md` "live scene node preview preset".
- Open: `local` space. A shared material cannot hold a per-node `gst_rect_size`. Either Apply is refused for `local` with a reason, or `local` gets a script-free definition. Not investigated.

### Readability

43. Named params for game code.
- A float, int, color or vec3 param can be marked exposed with a user-given name. Its uniform is emitted under that name in place of `l<id>_<function>_<param>`.
- Stored on `GSTLayer` as `exposed: Dictionary`, param name to uniform name. Default empty, omitted from the header and `.tres` at default.
- Validation: GLSL identifier, unique in the stack, no `gst_` prefix, no `l<digits>_` prefix, no built-in name.
- `GSTUniformNames` stays the only place a uniform name is built.
- Amends decision 25 ("uniform names stay id-based"): unexposed params keep id-based names; a layer rename never changes an exposed name.
- Out: `instance uniform`. Listed under Out of v0.3.

44. Coord block on `source/texture` and `source/screen`.
- Both entries get `coord = true`. `_source_body_lines` emits `_coord_block_lines` and samples at `coord<id>`, the path `source/image` uses today (decision 28).
- Filters over them map `GST_UV` to `coord<id>`.
- Output alpha mode `texture` keeps reading `texture(TEXTURE, UV).a`, so a warped sprite keeps its silhouette.
- Open: existing layers load with `coord == null`. Either they stay null and emit today's line, or they gain an identity block on load.
- Related: `IDEAS.md` "centered origin". `gst_transform` scales and rotates around `(0, 0)`, the sprite's top-left corner in `uv` space.

45. Display names.
- `GSTManifestEntry` gains `label: String`. All 65 library entries get one.
- Stack rows and picker rows show the user label, else the entry label. The function name moves to the row tooltip.
- Amends decision 25 ("the function name stays visible on every row").
- `group_uniforms` names and uniform names do not change.

46. Inspector fixes.
- Rotation shows degrees and stores radians. Mechanism unverified: the `radians_as_degrees` range hint on Godot `4.4`. Fallback is a display conversion in the row.
- `Inputs` and `Parameters` sections hide when the selected layer has none.
- No row label clips at the panel's minimum width ("Movement speed" clips to "Movement spe" in `docs/media/store/editor_sprite_holographic.png`).
- Randomize stays gated to an open recipe (decision 16).

47. Recipe thumbnails.
- Start-screen recipe buttons and Recipes picker rows show a rendered tile.
- Bundled tiles: `sandbox/gallery/render_gallery.gd` already writes 256 px tiles to `docs/media/recipes/` (13 files, `584K`; `clouds` has none yet).
- Open: ship tiles inside the addon, or render each at first open and cache it. User recipes have no pre-rendered tile, so they need the render path either way.
- Open, owner visual call: replace `assets/preview_default.png`. It is the base image of every tile and of the store media.

### Content

48. Game-effect recipes.
- Candidates from `docs/dev/STORE_LAUNCH.md` that need no new entry: `hit_flash`, `damage_tint`, `freeze`, `petrify`, `burn_away`, `teleport_beam`, `shield_bubble`, `silhouette`. Buildability is unverified until each passes decision 40's harness.
- Newly buildable with decision 44: a sprite glitch tear, a screen heat haze, a screen shockwave.
- Still not buildable: `crt_screen` and `rarity_glow`. A tap closure cannot hold `source/texture` or `source/screen` (`FIELD_TAPS_reviewed.md` section 2), and `box_blur` over `outline` is a tap product of `45` against `TAP_PRODUCT_CAP = 16`.
- `hit_flash` and `burn_away` each expose one param by name (decision 43).
- Open, owner call: which recipes ship free in the addon and which go in the paid pack. Pack price stated by the owner on 2026-12-09 as "probably" `$1`; `STORE_LAUNCH.md` still reads `$5`.

## Build order (architectural risks first)

1. Export render harness (decision 40). Red on the modulate case.
2. Schema 4, `gen` in the header, overwrite check wording (decisions 36, 39).
3. One codegen body change: modulate, `GST_TEXEL`, source coord blocks (decisions 37, 38, 44). Golden fixtures re-frozen once. Bundled recipes re-tuned for texel units.
4. Exposed param names: model, codegen, material sync, inspector control (decision 43).
5. Export material, Apply, selected-node preview source (decisions 41, 42).
6. Display names, inspector fixes, thumbnails (decisions 45, 46, 47).
7. Recipes and re-rendered media (decision 48). Release checklist.

## Release checklist (v0.3)

- [ ] `run_export_render_checks` passes for every bundled recipe on opengl3, mobile and forward_plus.
- [ ] A sprite with modulate `(1, 0, 0, 0.5)` renders tinted at half alpha through an export.
- [ ] `outline` at thickness `1` covers 1 texel on both axes of a 32x64 sprite.
- [ ] `clouds` exported and applied to a node renders its ramp with no manual assignment.
- [ ] Apply assigns to a selected `Sprite2D`, `TextureRect` and `Label`; one editor undo reverts each.
- [ ] A v0.2.2 export reopens, reports "older version", and re-exports without a hand-edit warning.
- [ ] Schema 1, 2 and 3 headers and `.tres` files reopen with every v0.3 field at its default.
- [ ] An exposed param keeps its uniform name across a layer rename, a reorder and a save/reopen.
- [ ] `tests/test_document_fingerprint.gd` passes with the v0.3 model fields.
- [ ] No stack row or picker row shows a `gst_` identifier.
- [ ] Every bundled recipe passes the rendered and motion checks.
- [ ] Runs on `4.4`, `4.6`, `4.7`.

## Out of v0.3 (named so they are not relitigated here)

- Uniform-only preview updates. Measured 2026-12-13, Godot `4.7`, RTX 5070 Ti laptop on AC, full codegen plus `shader.code` write on every frame: `flame` (11 layers, 149 lines) `2.0 ms` per frame, `clouds` (21 layers, 258 lines) `4.4 ms`, idle `0.4 ms`. Revisit trigger: a measurement above `16 ms` on the Android editor or on a shipped recipe.
- Layer groups and duplicate with dependencies (`IDEAS.md`, 2026-12-11).
- `custom` GLSL layer (decisions 31, 32), structural randomize, live code panel.
- `render_mode`, `light()`, vertex effects, `instance uniform`.
- `world` and screen-pixel coord spaces.
- Dead-layer pruning on export.
- New generators (`angular_gradient`, per-cell voronoi hash) unless a recipe in decision 48 needs one.
- Splitting `gst_main_panel.gd` and replacing the `EditorProperty` row scraping.
- Sprite and screen sources inside tap closures.

## Open

- Layer groups and duplicate with dependencies were item 7 of the owner's writeup. This draft places them out of v0.3. Owner call, not confirmed.
- Field taps is shipped in code and unreleased. Either it releases on its own before this work or it ships inside v0.3. Owner call, not confirmed.
- Whether the body-changing phase (build order 3) lands before the store listings in `STORE_LAUNCH.md` go up. Every listed item was unchecked on 2026-12-08.
- The open points inside decisions 38, 42, 44, 47 and 48.
- Grill pass through `/claudhd:design` in a `goshade-turbo` session, then `/claudhd:plan`.
