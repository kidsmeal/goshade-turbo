# Usage

Panel, recipes, export, Apply, and coordinate spaces. Short form in `README.md`.

## Panel

The plugin adds a main screen tab next to 2D, 3D and Script. Three columns:
Layers (the stack), Layer settings (the selected layer's inputs and
sliders), Preview.

The add button opens a picker grouped by folder: generative, sdf, fieldops,
color, source, filter. Each entry shows its function name, kind signature
and description. The picker lists only entries whose output kind fits the
slot it was opened from.

Stack rules:

- A slot picks any layer below it. No forward references.
- A generator layer (noise, gradient, shape), `source/image`, `source/texture`
  and `source/screen` have a Position and movement group: Scale, Position,
  Rotation, Movement speed, Distortion strength, and two optional distortion
  inputs, Horizontal and Vertical. See Source coordinates below.
- Final output picks the Output color layer and the Transparency: a field
  layer's grayscale value, Texture transparency, Output layer transparency,
  Opaque, or Automatic (Texture transparency when the stack reads the
  node's texture, otherwise Opaque).
- Every stack edit goes through the editor's undo history. Slider edits go
  through the inspector, so they do too.

## Layer ops

Duplicate, Rename and Bypass sit in the Layer menu beside the Layer
settings heading, enabled while a layer is selected. Right-clicking a row in
Layers selects it and opens the same menu at the cursor.

Rename a layer:

1. Select the layer in Layers.
2. Layer menu > Rename. An inline edit opens over the row, prefilled with
   the current label and the function name as a placeholder.
3. Type a label and press Enter, or click elsewhere to commit; Escape
   cancels. An empty label is legal and the row falls back to the function
   name.

Bypass a layer:

1. Select the layer in Layers.
2. Layer menu > Bypass. An operator emits its first same-kind input
   unchanged, converting it when no same-kind input exists; a filter
   emits its input unchanged, converted to its output kind.
3. A generator, a source, or any layer with no input refuses bypass; the
   stack list's refusal line gives the reason and the toggle stays
   unchecked.
4. Layer menu > Bypass again restores the layer.

## Filters

Each tap over a generated input evaluates its upstream layers again.
Sprite Glow can evaluate that chain up to `122` times per output pixel,
including the base read. Opaque pixels only need the base read.

Taps per filter: `box_blur` 9, `outline` 5, `chromatic_split` 4,
`slope_light` 4, `pixelate` 1, `dither` 1, `disintegrate` `24`, `sprite_glow` `122`.
Nested filters multiply their declared taps. A product above `16` is refused.
Disintegrate and Sprite Glow both accept a direct source or a generated
input without filters. Even a single upstream filter exceeds the cap.

### Filter units

The six filters below have an offset parameter. Each layer has a unit,
`uv` or `texel`. There is no control for it.

- New layers use `texel`. The slider range is in texels:

  | Param | Min | Max | Default |
  |---|---|---|---|
  | `box_blur` `radius` | `0` | `8` | `1` |
  | `chromatic_split` `offset` | `0` | `8` | `1` |
  | `outline` `thickness` | `0.5` | `8` | `1` |
  | `pixelate` `cell_size` | `1` | `64` | `4` |
  | `slope_light` `radius` | `0.5` | `16` | `2` |
  | `sprite_glow` `radius` | `1` | `5` | `3` |

- A layer from a stack, recipe or exported shader saved before v0.3 keeps `uv`
  and renders as before. The slider keeps its old range, in UV units.
- Duplicate copies the unit. Randomize draws inside the range of the layer's
  unit.
- One texel is one pixel of what the filter reads:
  - `source/texture`: one pixel of the node's texture.
  - `source/screen`: one screen pixel.
  - `source/image`: one pixel of that image.
  - A generated layer, in `uv` or `screen_uv` space: one pixel of the node
    texture or the screen. In `local` space: one pixel of `gst_rect_size`.
- A node with no texture, such as a `ColorRect`, gets one screen pixel in UV
  units. A texture 1 px wide takes the same path. On a scaled or zoomed
  textureless node the texel follows screen pixels.
- Bundled recipes are tuned on the `256 x 256` preview sprite. On a larger
  sprite a `texel` offset covers a smaller share of the image: `clouds`
  `slope_light` `radius` is `15.36` texels, `0.06` of the width at `256 px`.
- Measured on a 32x64 texture at 2 px per texel with linear texture
  filtering: `outline` `thickness` `1` draws a 3 px band, 2 px with nearest
  filtering. The shader offset is exactly one texel.

## Param links

A link button sits beside every `float` or `int` param's slider in Layer
settings. `color`, `vec3` and `texture` params do not link.

1. Select the layer whose param should follow another layer.
2. Click Link beside the param's slider. The picker opens listing only
   field and color layers below the current layer; a `color` target
   converts through luma.
3. Pick a target. The row keeps its base slider and adds a target line:
   the target's label or function name, and an amount slider from `-1`
   to `1`, default `1.0`.
4. Click Unlink to remove the target line; the base slider keeps its
   value.

## Exposed names

An exported shader names each slider uniform `l<id>_<function>_<param>`, for
example `l5_gst_smoothstep_edge0`. Expose gives a param a name game code can
read instead.

A `float`, `int`, `color` or `vec3` param has an Expose button on its slider
line, after Link. `texture` params cannot be exposed.

1. Select the layer and click Expose beside the param's slider.
2. A Name line opens under the slider, prefilled with `<function>_<param>` in
   snake case, for example `fbm_gain`. A `gst_` prefix on the function is
   dropped. When that name is refused, the prefill takes `_2`, `_3` and so
   on.
3. Edit the name and press Enter or click elsewhere to commit. Escape puts
   the stored name back.
4. A refused name stays in the field with the reason under it. The stored
   name and the undo history do not change.
5. Click Expose again to remove the name. The param returns to
   `l<id>_<function>_<param>`.

Each of these is one undo action. The button tooltip shows the current
uniform name.

- The name stays through a layer rename, a reorder and save and reopen. It is
  stored in the stack and in the exported header.
- A linked exposed param names its amount uniform `<name>_amount`. The amount
  slider tooltip shows it.
- Duplicate drops the copy's exposed names. Params that are not exposed keep
  their id-based names.
- Opening a `.tres` or an exported shader whose exposed name breaks a rule
  below is refused, with a reason naming the layer, the param and the rule.

A name is refused when it:

- is not letters, digits and `_`, or starts with a digit;
- contains `__` or ends with `_`;
- starts with `gst_`;
- equals a Godot shader keyword, type, hint, built-in variable or built-in
  function, for example `TIME`, `UV`, `mix`;
- starts with `l` and a digit (`l5`, `l5_x`) or with `coord` and a digit;
- equals `space_coord` or `local_pos`;
- equals a library function name, or is `luma` or starts with `luma_`;
- equals a parameter or local declared in a library function, for example
  `gain` in `fbm`;
- equals a local of a filter template, for example `center_a` in `outline`;
- is already exposed in the stack, equals another exposed name plus
  `_amount`, or, for a `float` or `int` param, plus `_amount` equals another
  exposed name.

Matches are case-sensitive.

## `source/image`

1. Add `source/image` from the picker's `source` group.
2. In Layer settings, assign a `Texture2D` to its `Image` field, the
   entry's one texture param, the same as any native texture property.
3. Scale, offset, rotation, scroll and distortion apply through the
   entry's own Position and movement group.
4. Reopening a stack whose image file is missing still opens the stack
   and reports the missing path in the document's message label. The
   layer keeps the path: Save, Export and the recovery copy write it back,
   and opening the stack again resolves it once the file exists. Assigning
   a texture to the field replaces the kept path.
5. A Save with a missing image path writes through a staged file and
   replaces the `.tres` only when the write verified. A failure leaves the
   previous file unchanged and the message names the missing paths that
   were not written.

## Ramp presets

`color/ramp_texture` reads a `GradientTexture1D`. Its presets live in
`addons/goshade_turbo/ramps/`. A plugin update overwrites that folder.

1. Select the layer and open its `Ramp` field.
2. Choose Save As on the texture and write a copy under your project.
3. Edit the copy.

## Source coordinates

`source/texture` and `source/screen` have the same Position and movement
group as `source/image`. The group moves, scales and rotates what the layer
samples, so a filter over the layer reads the moved image.

- `source/texture` transforms the stack's coord space. `source/screen`
  transforms the screen coordinate.
- A new layer starts with identity values. A layer from a stack saved before
  v0.3 has no block, shows identity values, samples as before, and stores a
  block at the first edit.
- A layer with no block adds no uniforms to the export.
- Transparency set to Texture transparency keeps reading the sprite's own
  alpha at its original position, so a moved texture keeps the sprite's
  silhouette.
- Scale and rotation pivot on `(0, 0)` of the input coordinate: the top-left
  corner of the sprite for `source/texture` in `uv` space, the top-left corner
  of the screen for `source/screen`.

## Recipes

`Recipes` in the toolbar lists the `.tres` files under
`addons/goshade_turbo/recipes/` and opens one as a starting stack.

`Randomize` is enabled while a recipe is open. It sets every layer's
sliders to random values inside their ranges and leaves Position and
movement untouched. One undo reverts it.

Save a recipe:

1. File > Save as Recipe.
2. The file name comes from the open file's name, the open recipe's
   name, or the tab name; it writes into the folder named by the
   `goshade_turbo/recipes_dir` project setting (default
   `res://goshade_recipes/`), creating the folder if missing.
3. An existing file of that name asks before overwriting. Save as Recipe
   leaves the open document unchanged and opens nothing.
4. The saved recipe lists in `Recipes` after the bundled ones; a user
   recipe can share a bundled recipe's name.

### Disintegrate

1. Open **Recipes > Disintegrate**. Select the filter. **Spread** sets
   how far the grains move right. **Grain** sets their size.
2. Keep **Progress** at its base value of `0` and Manual **Amount** at `1`.
   Enable **Interact** in Preview and drag the Manual slider from `0`
   (original sprite) to `1` (fully transparent). Drag back to reassemble
   the sprite. The slider position stays out of saves and exports.
3. Assign the exported material to a textured `Sprite2D`. Animate
   `gst_anim_input_l1_progress` from `0` to `1` over your chosen duration.
   Reverse playback by driving the same input from `1` to `0`.
   Manual needs no animation helper.

```gdscript
(sprite.material as ShaderMaterial).set_shader_parameter("gst_anim_input_l1_progress", 0.5)
```

### Sprite Glow

Open **Recipes > Sprite Glow** to draw a glow behind the sprite's alpha
silhouette. Select the filter and set **Glow color** to change tint and
opacity. The default RGBA is `(1, 0.85, 0.4, 1)`.

| Settings | Radius (source pixels) | Intensity | Rim | Pulse depth |
|---|---:|---:|---:|---:|
| A Soft halo | `4` | `0.83` | `0` | `0` |
| B Bright rim (default) | `3` | `0.55` | `0.94` | `0` |
| C Pulse | `5` | `0.88` | `0.52` | `0.68` |

- For motion, raise **Pulse depth** above `0`. Open **Animate** beside
  **Pulse level (animated)** and adjust **Speed**. The default Time pulse
  runs at `0.5` cycles per second with base and phase `0`, amount `1`.
- Glow clips at the texture rectangle. Leave transparent padding at least
  as wide as **Radius** on each side. Use `5` source pixels for all settings.
  An unpadded single-column texture cannot fit the glow. Scaling it can
  also change the sample spacing because Godot's UV derivatives set the grid.
- A loaded `uv` stack or shader header keeps its radius without conversion.
  Its `128 × 128` grid has non-square cells on a non-square texture.
  Allow the radius (`1/128` to `5/128`) times the texture width on each side
  and times the height above and below. Round padding up to whole pixels.

## Animation

Below Final output, open **Animation**. The count includes every animated
parameter in this tab. Choose **Add parameter** and search by layer or
parameter. The picker shows which source it will use. With no selection
or a mix of sources, it uses Time. Otherwise the new row uses the selected
source and copies matching settings that apply to it. It starts with its
own default strength and joins the selection.

- Check the rows you want to edit together. The first binding starts
  selected. Unchecked rows keep moving. Scroll down past the shared
  controls to see every row.
- Changing a shared setting updates all checked rows in one undo step.
  **Mixed** means their values differ. Pick a source under **Animate by**
  to give them the same source.
- Adjust **Amount** for Time or Manual, or **Sensitivity** for other
  sources, on each row. Strength changes keep the selection.
- **Edit** opens that parameter's Animate controls in Layer settings.
  Changing any other animation setting there takes that row out of a
  multi-selection. Check it again to include it in later edits.
- **Remove** stops animation for that parameter only. Collapse Animation
  to give the preview more room. Selection and collapse stay out of saves
  and exports.

## Animate a card

1. Open `sprite_classic_holographic`. On `gst_diagonal_phase`, open
   `Animate` beside `Phase Offset`. The recipe starts on Time with Loop
   at `0.5` cycles per second.
2. Set `Animate by` to `Object position` and leave the mapping on X.
   Enable `Interact` and drag the preview across the viewport.
   With idle off, the foil holds its position when you stop.
3. Switch to `Object rotation` and drag the round arrow. `Reset` restores
   position and rotation. For a response to drag speed, use `Object movement`.
   The game supplies the actual drag or rotation behavior.

Each bounded float or int can use one source. Changing source loads its
defaults. `Off` removes the binding and keeps the slider, link and exposed name.
The readout shows the animated base before the link varies it per pixel.

- `Time` starts with Loop for cyclic values. Other values start with Pulse
  toward the farther limit. Speed `0` holds the phase. Reverse has no
  effect on Pulse. Signed Amount scales motion by the parameter range.
  Cyclic values wrap. Clamping can flatten part of a noncyclic motion.
- `Mouse position` uses the local rectangle. Proximity goes from `1` at
  center to `0` at the edge and outside. `Object position` uses the
  visual center in the viewport. X and Y run from `-1` to `1`.
  Both averages them, so opposite directions cancel.
- `Object rotation` uses local rotation in half turns, wrapped to `[-1, 1)`.
  `Object movement` reaches full scale at `500` pixels per second by
  default, adjustable from `1` to `10000`.
- Interactive sources support signed Sensitivity and Smoothing in seconds.
  Add idle motion to keep moving when input stops.
- Turn on `Interact` to show playback controls. Clock and nonzero
  Movement speed need no animation binding. `Pause` freezes both along
  with Time and idle. Drag the slider to pause at a specific time.
  `Resume` continues from there. Pointer, transform and Manual inputs stay live.
  Each tab keeps its own preview time.
- If you turn `Interact` off while paused, the playback controls remain
  visible until you resume.
- `Manual` uses a preview slider from `0` to `1`. Preview values and
  transforms stay out of saves and undo.

### Run independent cards

1. With an interactive source selected, choose `Export` and check
   `Also write animation helper`. It starts off for each document and
   lasts for the session. Without the helper or game code, input stays `0`.
2. Assign `<name>_material.tres` directly to each `Sprite2D` or `Control`.
   Turn off `Use Parent Material`. Set the sprite texture or a nonzero
   Control size before the helper enters the tree. The parent's `_ready`
   runs too late because children run `_ready` first.
3. Add a plain `Node` child to each card and attach `<name>_animation.gd`
   to the child. Keep the card's existing script. Each helper duplicates
   the material once and shares the shader. Replacing the material stops
   the helper. Attach a matching helper again after replacement.
4. Re-export with the helper after changing interactive sources or sampler
   settings. Attach the updated script if the path changes. Detach it when
   no interactive source remains. Export leaves old scripts on disk.

Shader overwrite approval is separate from helper approval. Declining
replacement of an edited or unrecognized helper preserves the script and
continues with the shader and material.

### Drive inputs from game code

Clock, Movement speed and Time need no script. To hold all timed motion,
including idle, set `gst_anim_time` on the material to a time in seconds
from `0` up. Set it to `-1` to return to engine time. Engine `TIME`
rollover can cause a jump on a partial cycle.

Export lists input names and ranges. Manual needs no helper.
For Classic with `Phase Offset` set to Manual, write the input on the card.

```gdscript
(card.material as ShaderMaterial).set_shader_parameter("gst_anim_input_l1_phase_offset", 0.25)
```

Apply shares one material across the selection and never writes a helper.
A Manual change affects every node sharing that material. For independent
Manual-only cards, assign each a separate `ShaderMaterial` duplicate before
writing. Re-export clears stored input values, including Manual, and resets
`gst_anim_time` to its shader default of `-1` (engine time). Set live values
again in game code.

## Export

Export writes `<name>.gdshader` beside
`<name>_material.tres` and optionally `<name>_animation.gd`.

The shader is self-contained: a `// Generated by GoShade Turbo.` line, a
copyright line for each included function ported from a third-party source
(with the MIT permission notice once), one `// stack: <json>` line carrying
the whole stack, then the shader body. The export claims no license for your
stack. Opening that file in the panel rebuilds the stack from the header. No
`.tres` needed.

The material is a `ShaderMaterial` on that shader. Assign it to a node's
Material, or use Apply below.

- The material holds the stack's texture params, for example the ramp of
  `color/ramp_texture` and the image of `source/image`, so `clouds` renders
  its ramp with no manual assignment. A stack with no texture param still
  gets the material.
- Slider values stay shader defaults. A re-export changes every node that
  uses the shader.
- A re-export rewrites texture params and clears animation inputs and
  `gst_anim_time`. It keeps other overrides only when they differ from
  the replaced shader's default for that uniform. A value equal to the old
  default is dropped, including one you set on purpose.
- A re-export drops material params whose uniform no longer exists, for
  example after an exposed name changes.
- The shader is written to `<file>.gst_tmp`, read back and compared, then
  replaced. The material is then built from the shader on disk, staged,
  verified and replaced, followed by the selected helper. Failure triggers
  rollback for all selected files. The message under `Export`
  names the path, and the step for stage, verify, backup, replace and
  restore failures. A first export to a new path leaves no file
  behind on failure.
- Without a helper the success message reads `Wrote <name>.gdshader and
  <name>_material.tres.`
- Export refuses when a target file is read-only. The reason reads
  `<path> is read-only`; clear the attribute and export again. Windows and
  macOS only: Godot does not read the attribute on Linux.
- Export refuses while `<file>.gst_bak` exists beside any selected target. That
  file can be the only copy of a previous file, left after a failed
  restore. The reason reads `preflight: backup left by an earlier write,
  restore or delete it: <path>.gst_bak`. Rename it over the target to keep
  the previous file, or delete it, then export again.
- When all selected files were replaced and a `.gst_bak` could not be removed, the
  export stands and the message names the leftover `.gst_bak`. The next
  export refuses until it is removed.
- Deleting the material and exporting again writes a new file at the same
  path.

Export compares an existing file's body against a fresh codegen of its own
header and asks before overwriting a hand-edited body. Opening a file with
no `// stack:` header, an unparsable header, an unknown schema version, or an
exposed name that breaks a rule is refused with the reason.

A successful Export also sets the path that Apply re-exports to.

### Modulate

An exported shader multiplies its output by the node's `modulate`. Every
export has a `vertex()` function that copies `COLOR` into a varying, and the
last line of `fragment()` multiplies the output by it. A node with `modulate`
`(1, 0, 0, 0.5)` renders tinted at half alpha.

A `ColorRect` also multiplies by its `color`. Verified on `4.7`: a `ColorRect`
with `color` `(0, 1, 0, 1)` running an export renders a mean of
`(0, 0.117, 0, 1)` where a white one renders `(0.117, 0.117, 0.117, 1)`. A white
`color` leaves the effect unchanged.

Re-exporting a shader written before v0.3 starts tinting nodes that have
`modulate` set.

### Exports from an older version

The panel checks the shader body revision against the stack in the file.
Re-export older shaders that use Clock or nonzero Movement speed to let
`gst_anim_time` control them. Existing files stay unchanged until export.
Clock or nonzero Movement speed selects revision `3`. Other stacks
still use revision `2`.

- Reopen Shader opens it with the message `<path> was exported by an older
  version of GoShade Turbo. Export to update it.`
- Export over it asks before overwriting: `<path> was exported by an older
  version of GoShade Turbo. Hand edits in it are not detected. Overwrite it?`
- A hand edit made to an older export is lost on re-export and is not
  detected.
- An older export hand-edited is reported as older.

## Apply

`Apply` sits after `Export...` in the toolbar. It exports when needed and
sets the material on every selected node, as one undo action on the scene's
undo history. The stack's own undo history is not touched.

1. Save the stack to a `.tres` (File > Save).
2. Select one or more nodes in the scene tree.
3. Click Apply. The first Apply, with no export path set, opens the Export
   dialog. Pick the `.gdshader` path; the material is written beside it and
   assigned.
4. Later Applys on the same open document assign the material at once. They
   re-export first when the shader file differs from a fresh codegen of the
   stack, when the material file is missing, or when a texture param holds a
   texture with no file of its own.
5. The line under the toolbar reads `Applied <material file> to <n> nodes.`

Details:

- The export path belongs to the open document and is kept for the session
  only. A new session asks once per document. Any successful Export sets it too.
- Only `CanvasItem` nodes get the material. Other selected nodes, such as a
  `Node3D`, are skipped.
- Unsaved edits do not disable Apply; it exports the stack as shown.
- A re-export in Apply asks before overwriting a body that differs from its
  own header, as Export does.
- The line under the toolbar is clipped to the panel width with an ellipsis.
  Below about `600 px` of panel width the `local` reason is cut off; hover it
  for the full text.

Apply is disabled, with its reason in the toolbar line and the button
tooltip, in this order:

1. `Apply: select a Sprite2D, Control or other CanvasItem in the scene.`
2. `Apply: save the stack first.`
3. `Apply: local coord space needs a per-node rect size, which a shared material cannot hold.`
4. `Apply: close the picker first.`

## Fit

Fit adjusts generator coordinates in `uv` space. Choose `Off` for the full
frame, `Auto` for the union of visible pixels across configured frames, or
`Manual` to enter a normalized rectangle. The Manual rectangle remains saved
when another mode is selected.

Select one `Sprite2D` or `AnimatedSprite2D`, then choose `Use selected sprite`
in Preview to use its frames. Missing textures, empty Auto results and
unsupported geometry use identity fit and show a reason. Fit is inactive
outside `uv` space. Source sampling and texture transparency retain their
original coordinates.

Keep atlas regions inside the backing image. Regions extending beyond it can
draw clamped edge pixels outside the bounds used by Auto fit.

Apply writes fit values to each selected node, so nodes can share a material.
Apply again after changing the texture, frame layout or draw rectangle. Frame
and animation switches within the configured layout do not require reapply.

## `local` coordinate space

The Coord space dropdown above Layers offers `uv`, `screen_uv` and `local`.
`local` is `VERTEX / gst_rect_size`, computed in `vertex()`, because
`VERTEX` inside `fragment()` is screen space in a `canvas_item` shader.

The plugin and the preview set the `gst_rect_size` uniform from the node's
rect size. An exported shader defaults it to `vec2(1.0)`. Set
`gst_rect_size` to the node's rect size on any node that gets a `local`
space shader, or it renders as if the node were 1x1.

Apply is disabled while the coord space is `local`: one shared material
cannot hold a per-node `gst_rect_size`. Export the shader and set
`gst_rect_size` from a script on each node.

## Android editor

The plugin runs in the Godot Android editor (tested on 4.7.2, phone
landscape). The editor's distraction-free button gives the panel the full
screen width. Undo and redo come from the editor's touch actions panel.
The picker does not raise the on-screen keyboard until you tap its search
field.
