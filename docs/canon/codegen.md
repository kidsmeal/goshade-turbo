# Codegen

## Locals
- Each layer is one local in `fragment()`, in stack order, named `l<id>`. (`DESIGN.md` Codegen rules, `GSTUniformNames.local_var`)
- A layer with a coord block has a coord local `coord<id>`: a generator, `source/image`, and `source/texture` or `source/screen` whose `coord` is not null. (`GSTUniformNames.coord_var`, `V0_3 d44`)
- Coord order: `transform(<input>, scale, rotation, offset)`, where `<input>` is `space_coord`, or `SCREEN_UV` for `source/screen`; then `+= scroll * gst_anim_seconds()`, then `+= vec2(l<wx>, l<wy>) * warp_strength`. A missing warp axis contributes `0.0`. (`GSTCodegen._coord_block_lines`)
- Space input: `uv` reads `UV`, `screen_uv` reads `SCREEN_UV`, `local` reads `local_pos`. (`DESIGN.md` Codegen rules)
- In `uv` space, Auto and Manual fit map generator input through `gst_fit_a + gst_fit_b * space_coord` before the coord block. Sources, texture alpha and tap steps retain their sampling coordinates. Off, screen and local retain their prior body. (`AUTO_FIT_V2_reviewed.md` Decisions)
- Fitted shaders declare the instance uniforms `gst_fit_frame` and `gst_fit_rect` and the varying `gst_fit_uv`. Vertex computes frame coordinates; fragment computes derivatives and the affine mapping before layers. A nonpositive frame extent selects exact identity. (`GSTCodegen._fit_fragment_lines`)

## Modulate and `vertex()`
- Every export declares `varying vec4 gst_modulate;` and a `vertex()` that sets `gst_modulate = COLOR;`. `local` space adds `local_pos = VERTEX / gst_rect_size;` to the same function. (`V0_3 d37`, `GSTCodegen._vertex_function`)
- The main output line is followed by `COLOR *= gst_modulate;`. The solo preview output is not multiplied. (`V0_3 d37`, plan P9, `GSTCodegen._fragment_function`)
- A node's `modulate` and a `ColorRect`'s `color` reach the shader through vertex `COLOR`. (`V0_3 d37`, `docs/dev/EDITOR_SMOKE.md` v0.3 phase 4 `observe:colorrect_color`)

## Shared seconds
- `GSTAnimationCodegen.uses_time` detects `generative/clock` at any speed, nonzero saved scroll, Time bindings or idle motion. Exactly `Vector2.ZERO` omits both the scroll uniform and its term. (`GSTAnimationCodegen.has_clock_or_scroll`, `GSTCodegen._coord_block_lines`)
- Timed stacks emit one `gst_anim_time` before uniform groups and one `gst_anim_seconds()` before library and tap functions. Clock, scroll, Time and idle read the same seconds, including in nested taps. (`GSTCodegen.generate_result`)
- Only `gst_anim_seconds()` reads engine `TIME`, when the uniform is negative (default `-1`). Nonnegative values supply fixed seconds. Engine rollover can jump on a partial cycle. (`GSTAnimationCodegen.seconds_function`)

## Animation expressions
- Main output, solo and tap closures use `GSTCodegen._param_arg`. Apply `base + (max - min) * displacement` in the layer's unit range. Wrap cyclic values into `[min, max)` or clamp to `[min, max]` before the existing link and clamp. Round integers once at the end. (`RECIPE_ANIMATION` Values)
- For signed speed and normalized phase offset, `p = seconds * signed_speed + phase`. Loop uses `p * amount` for cyclic params and `fract(p) * amount` otherwise. Pulse uses `(0.5 - 0.5 * cos(TAU * p)) * amount`. (`RECIPE_ANIMATION` Values)
- Manual uses `input * amount`. Interactive sources use `input * sensitivity` plus optional idle Loop on cyclic targets or idle Pulse elsewhere. Mapping, smoothing and full-scale speed belong to the sampler. (`RECIPE_ANIMATION` Values)
- After the base and any link amount, emit `gst_anim_input_l<id>_<param>` for Manual (`0..1`) and interactive sources (`-1..1`), default `0`. Numeric shader settings use `gst_anim_<setting>_l<id>_<param>` with saved defaults. Source, waveform, reverse and idle selection determine generated expressions. Bypass retains declarations. (`RECIPE_ANIMATION` Runtime and export)

## Uniforms
- One uniform per slider param, with `hint_range(min, max)` and the layer's value as default. (`DESIGN.md d7`, Codegen rules)
- Param uniform: `l<id>_<function>_<param>`, or the user's name when the layer exposes the param. (`DESIGN.md d7`, `V0_3 d43`, `GSTUniformNames.param_uniform`, `layer_param_uniform`)
- Link amount uniform: `<param uniform>_amount`; `<exposed>_amount` when the param is exposed. (`V0_2 d29`, `V0_3 d43`, `GSTUniformNames.layer_param_amount_uniform`)
- Coord uniforms carry no function segment: `l<id>_scale`, `l<id>_offset`, `l<id>_rotation`, `l<id>_scroll`, `l<id>_warp_strength`. (`PLAN.md B4`)
- Group line per layer: `group_uniforms L<pos>_<function>;`, `pos` two-digit zero-padded, `0` is bottom. A bare numeric group name does not compile. (`PLAN.md B3`, `GSTUniformNames.group_line`)
- `addons/goshade_turbo/codegen/gst_uniform_names.gd` is the single source of every uniform and group name. (`PLAN.md cross-cutting`)
- Unexposed uniform names are frozen: no migration path exists for shaders already exported. Exposed names are the one exception and rename only the uniforms the user exposed. (`PLAN.md cross-cutting`, `V0_3 d43`)

## Exposed names
- `GSTLayer.exposed` maps a param name to a uniform name. Only `float`, `int`, `color` and `vec3` params can be exposed. A layer rename, a reorder and a save never change it. (`V0_3 d43`, `GSTStackOps.EXPOSABLE_PARAM_TYPES`)
- `GSTStackOps.validate_exposed_name` refuses, in this order: a name that is not a GLSL identifier; `__`; a trailing `_`; the prefix `gst_`; a Godot keyword, type, hint, built-in variable or built-in function (exact match); `l<digits>` or `coord<digits>` as a prefix; `space_coord` or `local_pos`; a parameter or local declared in a library function body; `luma`, the prefix `luma_`, or a library function name; a local of a filter template; a name already exposed in the stack; another exposed name plus `_amount`; for a `float` or `int` param, a name whose `_amount` equals another exposed name. Matches are case-sensitive. (`GSTStackOps._exposed_refusal`, `GSTReservedNames`)
- Re-committing a param's own current name is accepted. (`GSTStackOps.validate_exposed_name`)
- Load refuses a `.tres` or header whose exposed name fails the same rules, with a reason naming the layer, the param and the rule. No partial parse. (`V0_3` plan B7, `GSTStackOps.validate_exposed_stack`, `GSTStackIO.load`, `GSTHeader.parse`)
- A duplicate layer drops its exposed entries. (`V0_3` edge cases, `GSTStackOps.duplicate_layer`)
- `GSTReservedNames` lists the Godot names; `tests/run_reserved_name_checks.gd` compiles each on the running engine. (`gst_reserved_names.gd`)

## Functions
- Include walk: depth first over `depends`, dedupe by id, every body before `fragment()`. (`DESIGN.md` Codegen rules)
- `function` is unique across the roster. (`DESIGN.md` Manifest entry, `GSTManifestEntry.function`)
- `luma` is emitted once, only when a conversion needs it. (`PLAN.md` phase 3 verification)

## Sources and filters
- Source entries have empty `code`; codegen emits the read expression. `source/texture` and `source/screen` with a null `coord` emit the plain sampling line; with a block they emit `_coord_block_lines` and sample at `coord<id>`. (`PLAN.md cross-cutting`, manifest `code` contracts, `V0_3 d44`, `GSTCodegen._source_body_lines`)
- Screen sampling uses `uniform sampler2D gst_screen_texture : hint_screen_texture`. (`gst_codegen.gd:65`, `PLAN.md B10`)
- A filter's `code` is an inline body template, expanded into a `{ }` block per filter layer, inside `fragment()` or inside the enclosing `gst_tap_l<id>` when the filter sits in a tap closure. A filter template is never a GLSL function. (`PLAN.md B10`, `gst_manifest_entry.gd:47-48`, `gst_codegen.gd:616`)
- A tap emits one file-scope function `vec4 gst_tap_l<id>(vec2 space_coord)` (`vec2 space_coord, vec2 gst_texel` when the stack needs `gst_texel`) holding its closure, after library code and before `fragment()`, in the stack order of the tapping filters. A bypassed tapping filter emits no tap function. (`FIELD_TAPS s1`, `gst_codegen.gd:428-437`)
- Template tokens: `GST_SAMPLE(p)`, `GST_UV`, `GST_OUT`, `GST_PARAM(name)`, `GST_TEXEL`. (`PLAN.md B10`, `V0_3 d38`, `GSTManifestEntry.samples_source`)
- For a source input `GST_UV` is `coord<src>` for `source/image` and for `source/texture` or `source/screen` with a block; else raw `UV` (`source/texture`) or `SCREEN_UV` (`source/screen`). For a tap input `GST_UV` is `space_coord` and `GST_SAMPLE(p)` is `gst_tap_l<id>(p)`. (`FIELD_TAPS s1`, `V0_3 d44`, `GSTCodegen._filter_sample_mapping`)
- `GST_TEXEL` is a `vec2`. A template uses it as `GST_PARAM(<param>) * GST_TEXEL` for each offset param. For a `uv` layer it expands to `vec2(1.0)`. For a `texel` layer it expands by input: `source/texture` `(TEXTURE_PIXEL_SIZE.x > 0.75 ? fwidth(UV) : TEXTURE_PIXEL_SIZE)`; `source/screen` `SCREEN_PIXEL_SIZE`; `source/image` `(1.0 / vec2(textureSize(<sampler>, 0)))`; a tap input by coord space: `uv` the `source/texture` expression, `screen_uv` `SCREEN_PIXEL_SIZE`, `local` `(1.0 / gst_rect_size)`. (`V0_3 d38`, `GSTCodegen._source_texel_size`, `_tap_texel_size`)
- Codegen reads `GSTLayer.unit` only for a filter whose template contains `GST_TEXEL`; `dither` ignores it. A `texel` layer whose offset param lacks `texel_min`, `texel_max` or `texel_default` is a codegen error naming the layer, entry and param. (`V0_3 d38`, plan P10, `GSTCodegen._effective_unit`, `_texel_range_error`)
- `TEXTURE_PIXEL_SIZE` and `SCREEN_PIXEL_SIZE` are fragment-only. A stack with a `texel` filter inside a tap closure whose input is not `source/image` declares `vec2 gst_texel` in `fragment()` and passes it as a trailing argument to every `gst_tap_l<id>` function; `GST_TEXEL` inside a tap function expands to it. (`V0_3 d38` addendum 2026-12-17, `GSTCodegen._stack_needs_gst_texel`)
- Fitted tap functions and calls pass `gst_fit_a` and `gst_fit_b` after the optional `gst_texel`, including nested taps. (`GSTCodegen._tap_function_lines`)
- A tap over a field input returns `vec4(vec3(f), f)`; a color input returns its `vec4` local. (`FIELD_TAPS s3`)
- A tap that fails `GSTStackOps.tap_violation` is a codegen error naming the filter. (`FIELD_TAPS s6`)
- A stack with no tap generates text byte-identical to pre-tap codegen. (`FIELD_TAPS` Contracts touched)
- No `gst_self_texture` uniform exists. (`PLAN.md B10`)
- An unknown `GST_` token left after expansion is a codegen error. (`GSTCodegen.generate_result` doc comment)

## Output line
- `COLOR = vec4(l<c>.rgb, <alpha>)`; alpha is `1.0`, `texture(TEXTURE, UV).a`, `l<c>.a` or `l<a>`. (`DESIGN.md` Codegen rules)
- Layer preview replaces the output with the selected layer, fields as `vec4(vec3(lN), 1.0)`. It never changes exported text. (`DESIGN.md` Codegen rules, `EDITOR_UI d14`)

## Header and export
- Header order: a `// Generated by GoShade Turbo.` line, one copyright line per included function ported from a third-party source, the MIT notice once, then `// stack: <json>` on one line. (`docs/USAGE.md` Export, `d466191`)
- The export claims no license for the user's stack. (`docs/USAGE.md` Export, `d466191`)
- `GSTHeader.SCHEMA_VERSION` is `6`. `ACCEPTED_SCHEMAS` is `[1, 2, 3, 4, 5, 6]`. A nondefault fit mode or retained rectangle selects `6` and writes one stack-level fit dictionary. Schemas `1` through `5` ignore fit and restore defaults. Any nonempty `animation` otherwise selects `5`. Otherwise select `4` for texel units, exposed names or a coordinate block on `source/texture` or `source/screen`, then `3` for tapping filters, else `2`. Schemas `1` through `4` read animation as empty. Preserve animated sources before reverting to an older reader. (`GSTHeader._schema_for`, `RECIPE_ANIMATION` Contracts touched)
- Layer json omits `label`, `enabled`, `param_links`, `unit`, `exposed` and `animation` at their defaults. Schemas `1` to `3` read `unit` as `uv` and `exposed` as empty. An unknown `unit` in a schema `4` or later header refuses the header. (`V0_3 d36`, `GSTHeader`, plan P12)
- `GSTCodegen.body_revision(stack)` returns `GSTCodegen.BODY_REVISION` (`3`) for Clock or nonzero saved scroll and `2` otherwise, including Time or idle alone. This leaves the schema unchanged. (`GSTAnimationCodegen.has_clock_or_scroll`)
- `GSTHeader.serialize` and `header_line` default to that revision and accept an explicit override. Revision `1` omits `gen`. Missing `gen` reads as `1`. (`GSTHeader`)
- `GSTOverwriteCheck.check` sets `older` when `gen` is below `GSTCodegen.body_revision(parsed.stack)`, and the reason then reports the older version. `differs` still reports the comparison, but reopen suppresses `body_differs` for an older export. Regenerate older Clock or scroll exports to use shared seconds. Existing files stay unchanged until re-export. (`GSTOverwriteCheck.check`, `GSTExport.reopen`, `GSTExport.write`)
- Reopen refuses a missing header, an unparsable header or an unknown schema with a message naming the file and reason. No partial parse, no empty stack offered. (`PLAN.md B8`, `PLAN.md cross-cutting`)
- Reopen from header warns when the body differs from a fresh codegen, except for an older export, which gets the older-version message. (`DESIGN.md d8`, `V0_3 d39`)
- Export compares the target body to a fresh codegen of its own header and asks before overwriting a differing body or an older export. The older prompt states that hand edits are not detected. (`DESIGN.md d9`, `V0_3 d39`)
- `GSTExport.write` defaults to `Helper.OFF`. `WRITE` requests `<name>_animation.gd` only for a nonempty interactive table. `GSTAnimationExport.prepare` appends validated sampler settings keyed by input uniform to the runtime template. Its revision and body hash detect edits. (`RECIPE_ANIMATION` Runtime and export)
- Shader confirmation precedes `needs_helper_confirmation` for an edited or unrecognized script. `OVERWRITE` confirms that script separately. `DECLINE` preserves it and proceeds with the shader and material. Stale helpers remain on disk. (`RECIPE_ANIMATION` Runtime and export)
- `GSTSafeWrite` preflights all selected targets. Stage, verify and replace the shader, build `<name>_material.tres` against it, then stage, verify and replace the material and selected helper. Failures trigger rollback and report the step and path. Keep backups on failed restore. (`RECIPE_ANIMATION` Runtime and export)
- Success includes `code`, `material_path` and `leftover_backups` plus `helper_path` when written or `helper_declined` on explicit decline. (`GSTExport.write`)
- The staged material keeps the `uid=` of the existing `_material.tres` header. A first export writes no `uid=`. (`V0_3_1 d50`, `GSTExportMaterial.build`, `docs/dev/SPIKE_NOTES.md` `## v0.3.1 file facts`)
- Export refuses before writing when a target is read-only, or when `<target>.gst_bak` exists beside a target (it can be the only copy of a previous file). Nothing deletes a `.gst_bak`; a stale `.gst_tmp` is removed. (`V0_3_1 d51`, `GSTSafeWrite.preflight`)
- The header writes a missing texture param's path as the param's value, the same JSON form a resolved texture uses. A param present in both `params` and `missing_params` writes the `params` value. (`V0_3_1 d49`, `GSTHeader._params_to_json`)
- The material holds texture params. A re-export keeps a non-texture value on disk only when it differs from that uniform's default in the shader being replaced, drops a value equal to it, and drops params whose uniform no longer exists. (`V0_3 d41`, `GSTExportMaterial`)
- `GSTExportMaterial` always strips `gst_anim_time` and animation input overrides, including Manual. Shader setting overrides follow the ordinary non-texture rule. (`RECIPE_ANIMATION` Runtime and export)

## Errors
- `GSTCodegen.generate_result` returns a `GSTCodegenResult` (`code`, `error`, `ok()`); `generate` returns `""` on error. (`PLAN.md cross-cutting`)
- Codegen state is invocation-local, never class-global mutable state. (`PLAN.md cross-cutting`)
