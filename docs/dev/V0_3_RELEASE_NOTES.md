# GoShade Turbo v0.3 release notes

Status: final for tag `v0.3.0`. Source: `docs/dev/V0_3_DESIGN_reviewed.md` decisions 36 to 44, `docs/dev/V0_3_DESIGN_reviewed-plan.md` phases 1 to 13. `release.yml` creates the GitHub release with empty notes; paste the text below `## Changes to existing exports` there.

## Changes to existing exports

Re-export every shader you ship to pick these up. An export from an earlier release keeps its old behavior until re-exported.

- Exports multiply the output by the node's `modulate`. A node with `modulate` set starts tinting after re-export. Before: a white sprite with `modulate` `(1, 0, 0, 0.5)` rendered `(1, 1, 1, 1)` through a one-layer `source/texture` export.
- A `ColorRect` running an export multiplies the output by its `color`. Verified on Godot `4.7`: `color` `(0, 1, 0, 1)` renders a mean of `(0, 0.117, 0, 1)`. Set `color` to white for the unchanged effect.
- A shader exported by an earlier release is reported as exported by an older version. Reopen Shader opens it with `<path> was exported by an older version of GoShade Turbo. Export to update it.` Export asks before overwriting it and states that hand edits in it are not detected.
- Hand edits in an older export are lost on re-export and are not detected. An older export that was also hand-edited is reported as older.
- Filter offsets on layers added in v0.3 are in texels (earlier releases used UV fractions): `box_blur` `radius`, `chromatic_split` `offset`, `outline` `thickness`, `pixelate` `cell_size`, `slope_light` `radius`. Layers from earlier stacks, recipes and exports keep UV units and render as before.
- Bundled `outline` and `clouds` recipes use texel units. Bundled recipes are tuned on the `256 x 256` preview sprite.

## New

- Export writes `<name>_material.tres` beside `<name>.gdshader`. The material holds texture params, so `clouds` renders its ramp with no manual assignment.
- A re-export keeps a non-texture value set on the material only when it differs from the replaced shader's default for that uniform. Limit: a value you set equal to the old default, within a relative `1e-5`, is dropped.
- A re-export drops material params whose uniform no longer exists.
- `Apply` in the toolbar exports when needed and sets the material on every selected `CanvasItem`, as one scene undo action. It is disabled with a stated reason when no `CanvasItem` is selected, the stack was never saved, the coord space is `local`, or a picker is open.
- `Expose` on a `float`, `int`, `color` or `vec3` param names its uniform. Game code reads `fbm_gain` instead of `l5_fbm_gain`. A linked exposed param names its amount uniform `<name>_amount`. Names that collide with Godot built-ins, `l<digits>`, `coord<digits>`, library function names or other exposed names are refused with a reason.
- `source/texture` and `source/screen` have a Position and movement group, like `source/image`. Filters over them sample at the moved coordinate.

## File formats

- Header `schema` is `4` when a layer uses `unit` `texel`, an exposed name, or a coord block on `source/texture` or `source/screen`. Schemas `1` to `3` open with every v0.3 field at its default.
- Header `gen` holds the codegen body revision. It is omitted at `1` and written as `2` in v0.3.
- Stack `.tres` files gain `unit` and `exposed`, omitted at default.
- A `.tres` or header whose exposed name breaks a rule is refused on open, with a reason naming the layer, the param and the rule.
- Unexposed uniform names are unchanged.

## Compatibility

- v0.2.x refuses a schema `4` header with `unknown stack header schema`.
- v0.2.3 opens a schema `2` or `3` header written by v0.3 and reports the body as hand-edited; v0.2.0 to v0.2.2 refuse schema `3`.
- v0.2.3 opens a v0.3 `.tres` without a message and drops `unit` and `exposed` on re-save (`docs/dev/EDITOR_SMOKE.md`, v0.3 phase 2).
- Tested on Godot `4.4`, `4.6.2`, `4.7`: unit tests, export, render and motion harnesses on Compatibility, Mobile and Forward+, editor smokes on `4.4` and `4.7` (`docs/dev/EDITOR_SMOKE.md`, v0.3 phase 13). CI `tests` passed on `f3fefa9` on `4.4.1`, `4.6.2`, `4.7`.

## Limits

- `texel` units on a node with no texture use one screen pixel in UV units. A texture 1 px wide takes the same path. On a scaled or zoomed textureless node the texel follows screen pixels.
- `outline` `thickness` `1` draws a 3 px band on a 32x64 texture at 2 px per texel with linear filtering, 2 px with nearest filtering.
- Apply is unavailable in `local` coord space: a shared material cannot hold a per-node `gst_rect_size`.
- The export path Apply re-exports to is kept for the editor session only.
- Re-exporting after deleting the material writes a new file at the same path. Whether a scene that referenced the deleted file by uid resolves to the new file is unverified.
