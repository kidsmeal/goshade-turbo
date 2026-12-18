# GoShade Turbo v0.3: design

Status: draft, grilled 2026-12-14 through `/claudhd:design` (roadmap `r-1214-1`). Audited by the design-reviewer 2026-12-14 against `docs/canon/design-rules.md`; 9 owner decisions open. Extends `docs/dev/DESIGN.md`, `docs/dev/V0_2_DESIGN.md` and `docs/dev/FIELD_TAPS_reviewed.md`. Decision numbers continue from 35. Every earlier decision stays in force unless a decision here names the one it amends.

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
- A stack uses a v0.3 model field when any layer has `unit == &"texel"`, a non-empty `exposed`, or a non-null `coord` on `source/texture` or `source/screen`. The `gen` key (decision 39) is not a model field and does not raise the schema.
- Same rule as decision 23 and `FIELD_TAPS_reviewed.md` section 7.
- Model fields that ride on it: exposed param names (decision 43), the per-filter `unit` field (decision 38), a coord block on `source/texture` and `source/screen` (decision 44).
- Rejected: one schema bump per v0.3 feature (decision 23 beat the same alternative: one migration path per bump).

37. Modulate preserved, always on.
- Codegen emits `varying vec4 gst_modulate;`, sets it from `COLOR` in `vertex()`, and multiplies the output line by it.
- `local` space already emits `vertex()`; both assignments share one function.
- Covers `modulate`, `self_modulate`, per-vertex colors and `Label` font color, which all arrive through vertex `COLOR`.
- No Output option. An option is added only on a reported need.
- Every export body changes. Golden fixtures under `tests/fixtures/codegen_golden/` are re-frozen once, in the same phase as decisions 38 and 44.
- Behavior change: re-exporting a v0.2 shader makes a node with modulate set start tinting. The v0.3 release notes state it.
- Behavior change, unverified: a `ColorRect` passes its `color` through vertex `COLOR`, so a `ColorRect` running an exported effect multiplies the output by its `color`. The v0.3 release notes and `docs/USAGE.md` state it.

38. Filter offsets in texels, per-filter unit.
- `GSTLayer` gains `unit: StringName`, `&"uv"` or `&"texel"`, field default `&"uv"`, read by the five filters with an offset param: `box_blur`, `chromatic_split`, `outline`, `pixelate`, `slope_light`. No UI control.
- Layers loaded from a schema `1` to `3` header or `.tres` get `unit = &"uv"` and render byte-identical to v0.2.2. New layers of the five filters get `unit = &"texel"`. An absent `unit` key in a schema `4` header reads as `&"uv"`.
- With `unit == &"texel"`, the filter template multiplies its offset param by a new token `GST_TEXEL` (`vec2`), and the param range is stated in texels.
- Template mechanism: the five manifests' `code` is rewritten so every use of the offset param is `GST_PARAM(<param>) * GST_TEXEL` in a `vec2` position (e.g. `vec2(1.0, 0.0) * GST_PARAM(thickness) * GST_TEXEL`). Codegen reads `unit` only for a filter whose template contains `GST_TEXEL`; `dither` ignores it.
- With `unit == &"uv"`, `GST_TEXEL` expands to `vec2(1.0)`, so one template serves both units.
- Texel ranges: each of the five filter manifests gains `texel_min`, `texel_max`, `texel_default` per offset param. `uv` layers keep the existing `min`/`max`/`default`. Randomize (`DESIGN.md` d16) reads the range for the layer's `unit`. Values are set by the owner in build phase 3 during the recipe re-tune. Rejected: a codegen-side range table (owner 2026-12-14).
- `GST_TEXEL` expands by what the filter reads:
  - `source/texture`: `TEXTURE_PIXEL_SIZE`.
  - `source/screen`: `SCREEN_PIXEL_SIZE`.
  - `source/image`: `1.0 / vec2(textureSize(<sampler>, 0))`.
  - A tap input (any non-source layer, `FIELD_TAPS_reviewed.md` section 1), by stack coord space: `uv` reads `TEXTURE_PIXEL_SIZE`, `screen_uv` reads `SCREEN_PIXEL_SIZE`, `local` reads `1.0 / gst_rect_size`. One texel is one pixel of the node.
- Rejected: `fwidth(space_coord)`. Its value changes with camera zoom and node scale.
- Rejected: converting stored UV values on load. The result depends on the texture size at load time.
- Addendum 2026-12-17 (owner, after phase 4 C1). Both unverified expansions failed on 4.4 and 4.7, all renderers:
  - Inside a `gst_tap_l<id>` function, `TEXTURE_PIXEL_SIZE` and `SCREEN_PIXEL_SIZE` are `Unknown identifier` (fragment-only built-ins).
  - On a textureless `ColorRect`, `TEXTURE_PIXEL_SIZE` reads `(0.996, 0.996)`, one pixel of a 1x1 default texture.
- Resolution, tap functions: codegen computes `vec2 gst_texel` once in `fragment()` from the expansion rules above and passes it as a trailing `vec2 gst_texel` argument to every `gst_tap_l<id>` function, including nested calls. `GST_TEXEL` inside a tap function expands to that argument. Rejected: a varying set in `vertex()`; varying access from custom functions is unverified.
- Resolution, textureless nodes: where the expansion is `TEXTURE_PIXEL_SIZE`, codegen emits `(TEXTURE_PIXEL_SIZE.x > 0.75 ? fwidth(UV) : TEXTURE_PIXEL_SIZE)`. A node with no real texture gets one screen pixel in UV units, which equals one node pixel at scale `1`.
  - Amends the rejection of `fwidth` above for this case only: a textureless node has no texel grid.
  - Limit: a real texture 1 px wide also takes the `fwidth` branch.
  - Limit: on a scaled or zoomed textureless node, the size follows screen pixels.
- Bundled recipes are re-tuned to `texel` in build phase 3.

39. Codegen revision in the header.
- The `// stack:` JSON gains `gen: <int>`, the codegen body revision. Absent reads as `1`. v0.3 writes `2`.
- `GSTOverwriteCheck` compares the on-disk body to a fresh codegen of the header, so any body change reports every older export as differing.
- With `gen` below the current revision, the check reports "exported by an older version" and the panel offers re-export. It no longer reports a hand edit for that case.
- Re-export of an older export still asks before overwriting (`DESIGN.md d9`). The prompt states that hand edits in a file from an older version are not detected.
- Limit: an older export that was also hand-edited is indistinguishable without the old codegen. It is reported as older.
- Rejected: reporting every older export as hand-edited (v0.2.2 behavior after any body change).

40. Export render harness.
- New `tests/run_export_render_checks.gd`, GPU session, same rule as `run_render_checks.gd`.
- For every bundled recipe and `sandbox/stacks/` entry: export to a temp `.gdshader`, load it on a plain `Sprite2D` in a `SubViewport` with no `GSTPreview`, compare to the preview render of the same stack within a per-channel tolerance constant declared in the harness.
- Fixed cases on top: modulate `(1, 0, 0, 0.5)`, a non-square texture (32x64), an `AtlasTexture` region, a texture-param stack loaded through the exported material (decision 41), a `texel`-unit filter over a generated layer on a textureless `ColorRect` (decision 38), a `texel`-unit filter nested inside a tap closure (decision 38).
- The modulate case compares to the preview render multiplied per channel by the modulate color, not to the plain preview render.
- Built first. It fails on the modulate case until decision 37 lands; that failure is the red test.
- Rejected: rendering exports only through `GSTPreview` (`run_render_checks.gd` today), which never exercises a plain node.

### Workflow

41. Export material.
- Material file name: `<name>_material.tres` beside `<name>.gdshader`. Rejected: `<name>.tres`, which overwrites a stack saved under the same name in the same folder (owner 2026-12-14).
- The material stores texture params only. Slider values stay shader defaults, so a re-export changes every node that uses the shader without a stale override.
- Re-export loads an existing material, rewrites its texture params and keeps any other param the user set on it.
- "Set by the user" means a non-texture value on disk that differs from that uniform's default in the shader being replaced. `ResourceSaver` and an editor save write every uniform, so a value equal to the old default is dropped and the new default applies. Limit: a value the user set equal to the old default is dropped too (owner 2026-12-18, option 2).
- Re-export drops material params whose uniform no longer exists in the shader, e.g. after decision 43 renames a uniform. Coherence flag from the 2026-12-14 review, owner-accepted.
- A stack with no texture param still gets the material file: Apply (decision 42) needs one resource to assign.
- Rejected: storing slider values in the material, which leaves a stale override on every node after a re-export.

42. Apply to selected node.
- A panel button exports if needed, then assigns the material to every selected `CanvasItem` in the edited scene.
- Export target and trigger: the first Apply on a never-exported stack opens the export dialog; the chosen path is stored. Later Applys re-export to the stored path when the on-disk body differs from a fresh codegen. Rejected: a fixed `<stack_dir>/<stack_name>.gdshader` with no dialog (owner 2026-12-14).
- Selection through `EditorInterface.get_selection().get_selected_nodes()`; the assignment is registered on `EditorInterface.get_editor_undo_redo()` so the scene's own undo reverts it. Both signatures verified against the Godot API reference on 2026-12-13.
- Disabled with a stated reason when nothing selected is a `CanvasItem`, the stack is unsaved, or the stack's coord space is `local`.
- `local` reason: a shared material cannot hold a per-node `gst_rect_size`. A script-free `local` definition is out of v0.3.
- Owner 2026-12-18 (plan B8-B10): the stored export path lives on `GSTDocument`, session only; "unsaved" means never saved to a `.tres`; `Apply` sits after `Export...` with its reason as read-only text below the toolbar. Mockup in plan B10.
- "Selected node" preview source: cut from v0.3. The existing preview image picker already loads any texture file. Stays on `IDEAS.md` "live scene node preview preset" (owner 2026-12-14).
- Rejected: manual material assignment in the inspector (v0.2.2 behavior).

### Readability

43. Named params for game code.
- A float, int, color or vec3 param can be marked exposed with a user-given name. Its uniform is emitted under that name in place of `l<id>_<function>_<param>`.
- Stored on `GSTLayer` as `exposed: Dictionary`, param name to uniform name. Default empty, omitted from the header and `.tres` at default.
- Validation: GLSL identifier, no `__`, unique in the stack, no `gst_` prefix, no Godot shading keyword or built-in name, and not equal to or prefixed by any identifier codegen declares: `l<digits>` (with or without a `_` suffix), `coord<digits>`, `space_coord`, `local_pos`, every library function name (e.g. `luma`, `hash`), and the locals of every filter template.
- Linked exposed param: the param link amount uniform is named `<exposed>_amount`. Validation rejects an exposed name equal to another exposed name plus `_amount`. Rejected: refusing to expose a linked param (owner 2026-12-14).
- Inspector control: an ascii mockup of the `Parameters` row (expose toggle, name field, refusal message) is drawn and approved before build phase 4 is planned (owner 2026-12-14).
- Invalid exposed name in a header or `.tres` (hand edit, library-change collision): the load is refused with a reason naming the layer, the param and the rule, same as the unresolved-entry refusal. No partial parse (owner 2026-12-18, plan B7).
- Mockup approved 2026-12-18: `Expose` toggle on the slider line after `Link`, a `Name` field line below it, refusal text below the field. Full mockup and refusal strings in `V0_3_DESIGN_reviewed-plan.md` B6.
- `GSTUniformNames` stays the only place a uniform name is built.
- Amends decision 25 ("uniform names stay id-based"): unexposed params keep id-based names; a layer rename never changes an exposed name.
- Out: `instance uniform`.
- Rejected: id-based names for every param (decision 25), which game code reads as `l5_gst_smoothstep_edge0`.

44. Coord block on `source/texture` and `source/screen`.
- Both entries get `coord = true`. `_source_body_lines` emits `_coord_block_lines` and samples at `coord<id>`, the path `source/image` uses today (decision 28).
- Filters over them map `GST_UV` to `coord<id>`. A source layer with `coord == null` keeps today's filter mapping (`UV`, `SCREEN_UV`).
- Output alpha mode `texture` keeps reading `texture(TEXTURE, UV).a`, so a warped sprite keeps its silhouette.
- Existing layers load with `coord == null` and emit today's sampling line, so an old stack gains no uniforms.
- New `source/texture` and `source/screen` layers are created with an identity block.
- The inspector shows identity values for a `null` block and stores a real block on the first edit.
- Related: `IDEAS.md` "centered origin". `gst_transform` scales and rotates around `(0, 0)`, the sprite's top-left corner in `uv` space.
- Rejected: existing layers gain an identity coord block on load. It adds uniforms to every old stack and changes v0.2.2 export bodies beyond decision 37 (grill 2026-12-14).

## Contracts touched

- `GSTHeader` `// stack:` JSON: `schema: 4`, `gen`, `unit`, `exposed`, source `coord`. Readers of schema `1` to `3` unchanged.
- `GSTLayer` `.tres`: `unit`, `exposed`. Both omitted at default.
- `GSTOverwriteCheck.check()` result: the `{exists, has_header, differs, reason}` dictionary gains an older-version flag, set when the header `gen` is below the current revision.
- Filter template token set: `GST_TEXEL` added.
- Library manifests: `code` of `box_blur`, `chromatic_split`, `outline`, `pixelate`, `slope_light` rewritten with `GST_TEXEL` (decision 38). Hand-edited, never re-saved by the engine (`docs/canon/conventions.md` Files).
- Export output: a material `.tres` beside every `.gdshader` (file name per decision 41).
- Exported uniform names: exposed params change name; unexposed params unchanged.
- `docs/USAGE.md`: modulate, `ColorRect` color, texel units, Apply, exposed names, the `local` Apply refusal.

## Edge cases

- A v0.2.2 export reopened: reported "older version", re-exported without a hand-edit warning (decision 39).
- A v0.2.2 export hand-edited: reported "older version"; the overwrite prompt states hand edits are not detected; the hand edit is lost on re-export (decision 39 limit).
- A `texel` filter rewired from a texture source to a generated layer: `unit` stays `texel`, `GST_TEXEL` switches expansion per decision 38.
- Duplicate with exposed names: the duplicate drops its `exposed` entries. Game code cannot reference a layer that did not exist. Rejected: suffixing (`_2`) and refusing the duplicate (owner 2026-12-14).
- Apply with a mixed selection: assigns to the `CanvasItem` nodes, skips the rest, one undo action.
- Re-export with the material `.tres` deleted: a new material is written at the same path. Unverified: whether a scene that referenced the deleted file by uid re-resolves to the new file by path.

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
3. One codegen body change: modulate, `GST_TEXEL` with the `unit` field, source coord blocks (decisions 37, 38, 44). Golden fixtures re-frozen once, adding the missing `recipes__clouds.txt`. Bundled recipes re-tuned to `texel`; texel ranges set.
4. Exposed param names: model, codegen, material sync, inspector control (decision 43).
5. Export material and Apply (decisions 41, 42).

v0.3.1:
6. Display names, thumbnails (decisions 45, 47).
7. Recipes and re-rendered media (decision 48).

## Release checklist (v0.3)

- [ ] `run_export_render_checks` passes for every bundled recipe on opengl3, mobile and forward_plus.
- [ ] A sprite with modulate `(1, 0, 0, 0.5)` renders tinted at half alpha through an export.
- [ ] `outline` at thickness `1` with `unit = texel` covers 1 texel on both axes of a 32x64 sprite.
- [ ] A `texel`-unit filter nested inside a tap closure compiles and renders on all three renderers.
- [ ] A schema 3 stack with a UV-unit filter renders byte-identical to its v0.2.2 export after reopen.
- [ ] `clouds` exported and applied to a node renders its ramp with no manual assignment.
- [ ] Re-export keeps a non-texture param the user set on the material.
- [ ] Apply assigns to a selected `Sprite2D`, `TextureRect` and `Label`; one editor undo reverts each.
- [ ] Apply is disabled with its reason on a `local` stack.
- [ ] A v0.2.2 export reopens, reports "older version", and re-exports without a hand-edit warning.
- [ ] Schema 1, 2 and 3 headers and `.tres` files reopen with every v0.3 field at its default.
- [ ] An exposed param keeps its uniform name across a layer rename, a reorder and a save/reopen.
- [ ] An exposed name equal to `l5`, `coord5`, `luma` or a Godot built-in is refused with a reason.
- [ ] `tests/test_document_fingerprint.gd` passes with the v0.3 model fields.
- [ ] Every bundled recipe passes the rendered and motion checks.
- [ ] Runs on `4.4`, `4.6`, `4.7`.

## Deferred to v0.3.1

45. Display names.
- `GSTManifestEntry` gains `label: String`. All 65 library entries get one.
- Stack rows and picker rows show the user label, else the entry label. The function name moves to the row tooltip.
- Amends decision 25 (the stack list shows the function name when a layer has no label).
- `group_uniforms` names and uniform names do not change.
- Checklist: no stack row or picker row shows a `gst_` identifier.
- Rejected: the function name as the row fallback (decision 25), a shader term the target user cannot read.

46. Moved to the `/claudhd:quick` batch (grill 2026-12-14): rotation shown in degrees, empty `Inputs`/`Parameters` sections hidden, row labels clipping at minimum panel width.

47. Recipe thumbnails.
- Start-screen recipe buttons and Recipes picker rows show a rendered tile.
- Each tile renders at first open and is cached. No tiles ship in the addon. Bundled and user recipes share the one path.
- Tile cache: tiles are stored under `user://`, keyed by a content hash of the recipe file. A re-saved recipe gets a new tile. Rejected: modified-time keys and the project `.godot/` folder (owner 2026-12-14).
- `sandbox/gallery/render_gallery.gd` stays the source of the README and store tiles in `docs/media/recipes/`.
- Rejected: shipping pre-rendered tiles in the addon.

48. Game-effect recipes.
- The recipe list is written after the decision 40 harness runs, from what passes it.
- Candidates from `docs/dev/STORE_LAUNCH.md` that need no new entry: `hit_flash`, `damage_tint`, `freeze`, `petrify`, `burn_away`, `teleport_beam`, `shield_bubble`, `silhouette`.
- Newly buildable with decision 44: a sprite glitch tear, a screen heat haze, a screen shockwave.
- Still not buildable: `crt_screen` and `rarity_glow`. A tap closure cannot hold `source/texture` or `source/screen` (`FIELD_TAPS_reviewed.md` section 2), and `box_blur` over `outline` is a tap product of `45` against `TAP_PRODUCT_CAP = 16`.
- `hit_flash` and `burn_away` each expose one param by name (decision 43).

## Open questions

- v0.3.1, owner visual call: replace `assets/preview_default.png`, the base image of every tile and of the store media.
- v0.3.1, owner call: which recipes ship free in the addon and which go in a paid pack on itch, and the pack price (`$1` stated 2026-12-09, `STORE_LAUNCH.md` reads `$5`).

Ready for phase planning: yes
