# Naming

## Project
- Product: `GoShade Turbo`. (`DESIGN.md` status line, locked 2026-09-07)
- Repo: `goshade-turbo`. Addon folder: `addons/goshade_turbo`. (`DESIGN.md` status line)
- Class prefix: `GST`. (`DESIGN.md` status line)

## Code
- Script file `gst_<name>.gd`, class `GST<Name>`, e.g. `gst_stack_ops.gd` / `GSTStackOps`. (verified by glob of `addons/goshade_turbo/**/*.gd`)
- Shader-side identifiers the plugin owns start with `gst_`: `gst_rect_size`, `gst_screen_texture`, `gst_modulate`, `gst_texel`, `gst_transform`, `gst_tap_l<id>`. (`gst_codegen.gd`, `GSTUniformNames`)
- `GSTUniformNames` owns `gst_anim_time`, `gst_anim_seconds` and `gst_anim_<setting>_l<id>_<param>`. The live sample uses `input` as its setting. Expose changes only the base name. (`GSTUniformNames`)
- Filter template tokens start with `GST_`: `GST_SAMPLE`, `GST_UV`, `GST_OUT`, `GST_PARAM`, `GST_TEXEL`. (`PLAN.md B10`, `V0_3 d38`)
- An exposed uniform name is the user's own; it never starts with `gst_` or `l<digits>`. (`V0_3 d43`)
- Uniform, local and group names: see `codegen.md`.

## Library
- Manifest id: `<folder>/<snake_name>`. (`GSTManifestEntry.id`, `docs/LIBRARY.md`)
- A `function` that would collide with a GLSL builtin takes the `gst_` prefix: `gst_abs`, `gst_fract`, `gst_max`, `gst_min`, `gst_mix`, `gst_pow`, `gst_smoothstep`. (`docs/LIBRARY.md`)
- A `function` shared across folders takes a folder prefix: `color_add`, `color_mix`, `color_multiply`. (`docs/LIBRARY.md`)
- Blend modes: `blend_<mode>`. Shapes: `sdf_<shape>`. Sources: `gst_source_<name>`. (`docs/LIBRARY.md`)
- `gst_blend_foil` is an exception to `blend_<mode>`. Like `gst_diagonal_phase` it uses the reserved prefix to preserve existing exposed names. (`RECIPE_ANIMATION` Contracts touched)
- Variants of one entry share its stem: `cell_borders`, `cell_borders_round`, `cell_borders_round_varied`, `cell_borders_edge_warp`. (`docs/LIBRARY.md`)

## Export files
- Shader: `<name>.gdshader`. Material beside it: `<name>_material.tres`. `<name>.tres` is not used because it would overwrite a stack saved under the same name. (`V0_3 d41`, `GSTExportMaterial.material_path`)
- Optional interactive helper beside the shader is `<name>_animation.gd`. (`RECIPE_ANIMATION` Runtime and export)
- Staging siblings: `<target>.gst_tmp` (the new bytes, removed on success or failure) and `<target>.gst_bak` (the previous file, removed after a successful replace; kept after a failed restore or a failed removal). Both apply to the shader, the material, the selected helper and a stack `.tres` saved with a missing texture path. (`V0_3_1 d50`, `V0_3_1 d51`, `GSTSafeWrite.TMP_SUFFIX`, `GSTSafeWrite.BAK_SUFFIX`)
- Staging files in `user://`: `gst_export_material_staging.tres` (material build) and `gst_stack_io_staging.tres` (stack save with a missing texture path). (`V0_3_1 d50`, `V0_3_1 d51`, `GSTExportMaterial`, `GSTStackIO.STAGING_PATH`)

## Recipes
- File stem is `snake_case`. Sprite finishes are `sprite_<finish>`. (verified by glob of `addons/goshade_turbo/recipes/`)

## UI terms (canonical spelling)
- Panels: `Layers`, `Layer settings`, `Preview`, `Final output`. (`EDITOR_UI d15`)
- Commands: `Add Layer`, `Create Empty Stack`, `Recipes`, `Randomize`, `Save`, `Export...`, `Apply`, `File` menu with `New`, `Open`, `Save As`, `Reopen Shader`. (`EDITOR_UI d2`, `d27`, `V0_3` plan B10)
- Param rows use `Link`, `Unlink`, `Expose`, `Name` and `Animate`. The animation source selector reads `Animate by`. (`GSTAnimationControls`)
- Picker tabs: `Existing layers`, `Add new`. (`EDITOR_UI d3`)
- Layer menu item: `Preview this layer`; back control: `Return to finished effect`. (`EDITOR_UI d14`, `d26`)
- States: `No effect yet`, `Showing last successful preview`. (`EDITOR_UI d6`, `d29`)
- Output: `Output color`, `Transparency`. (`docs/USAGE.md` Panel, `EDITOR_UI d28`)
- Animation: `Add parameter`, `Edit together`, `Edit`, `Remove`. Per-row strength is `Amount` or `Sensitivity`. (`GSTAnimationSection`)

## UI term to code term
| UI | Code | Source |
|---|---|---|
| Position | `offset` | `EDITOR_UI d30` |
| Movement speed | `scroll` | `EDITOR_UI d30` |
| Distortion inputs, Distortion strength | `warp_x`, `warp_y`, `warp_strength` | `EDITOR_UI d30`, `d33` |
| Transparency | `output_alpha` | `EDITOR_UI d28` |
| Final output | output block, `gst_output_block.gd` | `EDITOR_UI d13`, `DESIGN.md d12` |
| Animation | `GSTAnimationSection`, `gst_animation_section.gd` | `OUTPUT_ANIMATION_reviewed.md` |
| Preview this layer | solo, `solo_layer_id` | `EDITOR_UI d14`, `GSTCodegen.generate` |
| Input | slot, `GSTLayer.slots` | `EDITOR_UI d3`, `DESIGN.md` Data model |
| Color center | palette param `a` | `EDITOR_UI d31` |
