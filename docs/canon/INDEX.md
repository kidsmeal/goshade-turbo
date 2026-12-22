# Canon

Stable rules a worker reads before a ticket. Rules and references only. Status, plans and open questions live in `docs/dev/`.

## Files

| File | Topic |
|---|---|
| `design-rules.md` | scope, the owner test, the locked stack shape, non-goals |
| `stack-model.md` | kinds, layer roles, references, identity, output, coord spaces |
| `codegen.md` | shader text: names, emission order, `TIME`, filters, header |
| `library.md` | manifest entries, citations, licensing, ranges, recipes |
| `editor-ui.md` | panel labels, pickers, messages, undo, documents |
| `conventions.md` | GDScript style, file rules, commits, docs layout |
| `testing.md` | runners, what each checks, version matrix |
| `naming.md` | product, class, file, shader and UI names |
| `glossary.md` | terms |

## Source refs

- `DESIGN.md d<n>`: decision `n` in `docs/dev/DESIGN.md`.
- `EDITOR_UI d<n>`: decision `n` in `docs/dev/EDITOR_UI_DESIGN_reviewed.md`.
- `SHADER_TABS d<n>`: decision `n` in `docs/dev/SHADER_TABS_reviewed.md`.
- `RECIPE_ANIMATION` refers to the named section of `docs/dev/RECIPE_ANIMATION_reviewed.md`.
- `V0_2 d<n>`: decision `n` in `docs/dev/V0_2_DESIGN_reviewed.md`.
- `FIELD_TAPS s<n>`: section `n` in `docs/dev/FIELD_TAPS_reviewed.md`.
- `V0_3 d<n>`: decision `n` in `docs/dev/V0_3_DESIGN_reviewed.md`.
- `V0_3 plan B<n>`, `V0_3 plan P<n>`: blocker resolution or planner decision in `docs/dev/V0_3_DESIGN_reviewed-plan.md`.
- `V0_3_1 d<n>`: decision `n` in `docs/dev/V0_3_1_EXPORT_RELIABILITY_reviewed.md`.
- `PLAN.md B<n>`: blocker resolution `B<n>` in `docs/dev/PLAN.md`.
- `PLAN.md cross-cutting`: the Cross-cutting concerns section of `docs/dev/PLAN.md`.
- A 7-char hex value is a commit hash.

## Recorded supersedes
- `EDITOR_UI` supersedes the output placement in `DESIGN.md d12` and the picker and solo presentation in `DESIGN.md d13`. (`docs/dev/EDITOR_UI_DESIGN_reviewed.md:17`)
- `DESIGN.md d20` (revised 2026-09-09) supersedes the shared-manager undo, embedded inspector routing and replacement undo in `EDITOR_UI d7` and `d30`. (`docs/dev/SHADER_TABS_reviewed.md:43`)
- `SHADER_TABS d8` supersedes the file-operation message lifetime in `EDITOR_UI d6`. (`docs/dev/EDITOR_UI_DESIGN_reviewed.md:35`)
- `FIELD_TAPS` supersedes the source-only filter input and the filter-of-filter refusal in `DESIGN.md d21`, and the "source-only restrictions" in `EDITOR_UI d24`, for non-source inputs. (`docs/dev/FIELD_TAPS_reviewed.md` Contracts touched, `docs/dev/EDITOR_UI_DESIGN_reviewed.md:75`)
- `V0_3 d43` supersedes the id-based uniform name rule of `V0_2 d25` and `docs/canon/codegen.md` "Uniform naming is frozen": an exposed param takes the user's name; unexposed names are unchanged. (`docs/dev/V0_3_DESIGN_reviewed.md` decision 43, plan Cross-cutting concerns)
- `V0_3_1 d49` amends `V0_2 d27`: a missing texture still leaves the uniform unset and is reported on load; the path is no longer dropped on save or export. (`docs/dev/V0_3_1_EXPORT_RELIABILITY_reviewed.md` decision 49)
- `V0_3_1 d50` amends `V0_3 plan P14`: a material failure is an export failure, and the shader and material are staged and replaced as a pair. (`docs/dev/V0_3_1_EXPORT_RELIABILITY_reviewed.md` decision 50)
- `SHARED_TIMER` amends `DESIGN.md d4`: `TIME` enters only through `gst_anim_seconds()`, shared by scroll, Clock, Time and idle. (`GSTAnimationCodegen.seconds_function`)
- `docs/dev/SHARED_TIMER_reviewed.md` supersedes the `RECIPE_ANIMATION` engine-time exception for Clock and scroll. Both share `gst_anim_seconds()` with Time and idle. Body revision now depends on the saved stack. (`GSTAnimationCodegen`, `GSTCodegen.body_revision`)
- `RECIPE_ANIMATION` extends `V0_3_1 d50` to include the optional interactive helper in the shader and material transaction. (`RECIPE_ANIMATION` Runtime and export)
- A `*_reviewed.md` design supersedes its draft. (`docs/dev/CURRENTNESS_AUDIT.md` Likely Shipped)
