# Stack model

## Kinds
- Two kinds: `field` (float) and `color` (vec4). (`DESIGN.md d2`)
- A layer's kind comes from its manifest function signature and never changes (`kind_out`). (`DESIGN.md d2`, Data model)
- Mask and warp inputs take fields. Blend inputs take the same kind. (`DESIGN.md d2`)
- Field into a color input converts to grayscale: `vec4(vec3(f), 1.0)`. (`DESIGN.md d2`, Codegen rules)
- Color into a field input converts to luminance: `luma(c)`. (`DESIGN.md d2`, Codegen rules)
- Conversion is inserted by codegen, shown as a label, never an error. (`DESIGN.md d2`, `EDITOR_UI d5`)
- Warp inputs accept color layers through luminance conversion. (`EDITOR_UI` closing paragraph)
- Alpha is reached only through `fieldops/alpha` or the output block; automatic conversion is luminance. (`DESIGN.md d12`, Codegen rules)

## Layer roles
- Generator: has a coord block, no input slots. (`DESIGN.md d4`, `d14`)
- A source carries a coord block when its entry declares `coord = true`: `source/image`, `source/texture` and `source/screen`. A layer of `source/texture` or `source/screen` created in v0.3 or later starts with an identity block; a layer loaded with `coord == null` keeps its plain sampling line and gains no uniforms. The inspector shows identity values for a null block and stores a block at the first edit. (`V0_3 d44`, `GSTUndo._write_coord_default`)
- Operator: typed input slots plus sliders, no coord block. (`DESIGN.md d4`, `d14`)
- Source: `source/texture` reads `TEXTURE`; `source/screen` reads the screen texture; `source/image` reads a chosen image. Kind `color`. (`DESIGN.md d10`, `V0_2 d28`, `GSTStackOps.SOURCE_ENTRIES`)
- Filter (`samples_source: true`): samples its input at neighbor offsets. (`DESIGN.md d21`, `FIELD_TAPS s1`)
- A filter input accepts a source layer, or any layer whose closure holds no `source/texture`, `source/screen` or `fragment_only` filter. A filter input over a non-source layer is a tap. (`FIELD_TAPS s1`, `s2`)
- Filter-of-filter is allowed. The product of `taps` along any nested path stays at or below `GSTStackOps.TAP_PRODUCT_CAP` (`16`). (`FIELD_TAPS s5`)
- `taps` is a manifest integer, default `1`: the samples a filter takes per pixel. `fragment_only: true` bars a filter from any tap closure. (`FIELD_TAPS s5`)
- A filter's output kind is its manifest `kind_out`. (`FIELD_TAPS s4`)
- `unit`: `GSTLayer.unit`, `uv` or `texel`, default `uv`, omitted at default. It applies to a filter whose template contains `GST_TEXEL`: `box_blur`, `chromatic_split`, `outline`, `pixelate`, `slope_light`. A new layer of those filters is `texel`; a loaded or duplicated layer keeps its own unit. The editor has no control for it. In `texel` the offset param range is `texel_min`, `texel_max`, `texel_default`, read through `GSTManifestEntry.param_range`; Randomize reads the same range. (`V0_3 d38`, plan P10, P11, `GSTUndo._write_unit_default`)
- `exposed`: `GSTLayer.exposed`, param name to uniform name, default empty, omitted at default. See `codegen.md` Exposed names. (`V0_3 d43`)
- `GSTLayer.animation` maps bounded numeric parameter keys to one binding each. Off removes the key. An empty map is omitted from header JSON. `GSTAnimation` checks source-specific keys, types, finite ranges and target eligibility. Unknown targets fail validation. (`GSTAnimation`, `RECIPE_ANIMATION` Contracts touched)
- Duplicate deep-copies bindings. Stack saves, recovery and document fingerprints include configuration. Randomize changes base values only. Preview samples and helper preference stay outside stack data. (`GSTStackOps`, `GSTDocument`)
- `missing_params`: `GSTLayer.missing_params`, param name to the path of a texture file that was missing on load. Runtime only, not an `@export`, never written by `ResourceSaver`. `GSTStackIO.load` and `GSTHeader.parse` fill it where they leave a texture param unset; the param stays unset for codegen, preview and the material. Save, recovery write and export header write the path back. Setting the texture param erases the entry, and the undo of that set restores it. `GSTStackOps.duplicate_layer` copies it. `GSTDocument.compute_fingerprint` covers it. (`V0_3_1 d49`, amends `V0_2 d27`, `GSTLayer`)
- A refused tap edit names the tapping filter and the offending layer as `<function> (l<id>)`. (`FIELD_TAPS s6`)
- A filter input left unwired produces a codegen error naming the filter layer. (`PLAN.md cross-cutting`, unwired filter rule)

## Coord block
- Fields: `scale`, `offset`, `rotation`, `scroll`, `warp_x`, `warp_y`, `warp_strength`. (`DESIGN.md d4`, Data model)
- Layers with a coord block: generators and the three sources. `gst_transform` scales and rotates around `(0, 0)` of its input coordinate. (`V0_3 d44`, `GSTCodegen._gst_transform_function`)
- Output alpha `texture` keeps reading `texture(TEXTURE, UV).a`, so a transformed source keeps the sprite's silhouette. (`V0_3 d44`)
- `warp_x` and `warp_y` are optional field inputs applied after the transform, with one strength. (`DESIGN.md d4`)
- Clock and nonzero scroll use the same `gst_anim_seconds()` as Time and idle. Neither adds an animation binding. Elapsed seconds and pause state belong to the preview document. (`GSTAnimationCodegen.uses_time`, `GSTPreviewAnimation`)

## References and identity
- An input picks any layer below it. The default is the layer directly below. No forward references, no cycles. (`DESIGN.md d3`)
- References use the stable layer id, never the index. (`DESIGN.md d3`, `d22`)
- Ids come from `GSTStack.next_id`, are monotonic and are never reused. (`DESIGN.md d22`, Data model)
- Ids key references, uniform names and undo records. (`DESIGN.md d22`)
- Moving a layer above a layer it references is refused with the reason. (`DESIGN.md d22`)
- Deleting a referenced layer resets each pointing input to the below default and reports which layers changed. (`DESIGN.md d22`)
- An unset operator input compiles with a typed constant: `GSTCodegen.FALLBACK_FIELD_CONSTANT` `0.5`, `FALLBACK_COLOR_CONSTANT` `vec4(0.5, 0.5, 0.5, 1.0)`. (`addons/goshade_turbo/codegen/gst_codegen.gd:12-14`, `EDITOR_UI d3`)

## Output
- `output_color` is any color layer; a field layer is accepted and shown as grayscale. (`DESIGN.md d12`)
- Unset `output_color` resolves to the top color layer. (`DESIGN.md d12`, `PLAN.md B7`)
- `output_alpha` is a field layer, `texture`, `color_alpha` or `none`. (`DESIGN.md d12`)
- Unset `output_alpha` resolves to `texture` when a texture source exists, else `none`. (`DESIGN.md d12`, `PLAN.md B7`)
- A field output applies the selected alpha mode; `field + color_alpha` uses `1.0`. (`EDITOR_UI d28`)
- Alpha is per pixel; combining alphas is a field operator layer. (`DESIGN.md d12`)

## Coord space
- Stack-level `coord_space`: `uv` (default), `screen_uv`, `local`. (`DESIGN.md d11`)
- Fit stores Off, Auto or Manual and a retained normalized rectangle. Auto unions visible pixels across configured frames; Manual uses the authored rectangle. Fit affects generator coordinates in `uv` space only. (`GSTFitResolver`, `GSTCodegen`)
- Missing, empty or unsupported inputs use identity fit and report a reason. Apply writes computed values per node; changing texture or frame geometry requires Apply again. (`GSTFitResolver`, `GSTApply`)
- `local` is `VERTEX / gst_rect_size`, computed in `vertex()` and passed through a varying, because `VERTEX` in `fragment()` is screen space. (`DESIGN.md d11`, `PLAN.md B5`)
- `gst_rect_size` defaults to `vec2(1.0)` in an export; the user sets it to the node's rect size. (`PLAN.md B5`, `docs/USAGE.md` `local` section)
- A shared material cannot hold a per-node `gst_rect_size`, so Apply is refused in `local` space. A script-free `local` definition is out of v0.3. (`V0_3 d42`)

## Persistence
- A stack `.tres` is the source of truth. (`DESIGN.md d8`)
- An exported shader carries the stack as json in its header and reopens without the `.tres`. (`DESIGN.md d8`)
- Layer resources are authoritative; the preview material is synced from them on every change. (`DESIGN.md d7`)
