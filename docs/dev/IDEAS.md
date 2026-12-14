# IDEAS (capture, do not chase)

When an idea comes up mid-task, it is recorded here in one line. Do NOT open a new chat for it; the current thread survives. Triage regularly: each idea is promoted to the roadmap (verbatim - no rewording), sent to the quick-fixes batch, kept parked, or dropped. The readiness gate lives at `/claudhd:start` activation, not at promotion, so vague wording is legal here.

Capture: `/claudhd:idea <your idea>` in any chat.
Harvest: `/claudhd:harvest` to backfill ideas from past sessions you never recorded.
Triage: `/claudhd:triage` to review this list, one tap-card at a time.

Legend: `[ ]` new, `[~]` promoted (to ROADMAP.md, or to the quick-fixes batch), `[x]` done or dropped.

## Inbox

- [ ] 2026-12-13 21:15 (while: (none) - v0.2 and field taps shipped) header parsers for third-party GLSL libraries, M (Studio KM export, open questions at fd253c6:docs/dev/STUDIO_KM_EXPORT.md)
- [ ] 2026-12-13 21:15 (while: (none) - v0.2 and field taps shipped) Godot 4.7 inline preview integration, S (Studio KM export, open questions at fd253c6:docs/dev/STUDIO_KM_EXPORT.md)
- [ ] 2026-12-13 21:15 (while: (none) - v0.2 and field taps shipped) preview pause toggle plus per-layer thumbnails in the stack list, S (Studio KM export, open questions at fd253c6:docs/dev/STUDIO_KM_EXPORT.md)
- [ ] 2026-12-13 21:15 (while: (none) - v0.2 and field taps shipped) picker display names and thumbnails, M (Studio KM export, open questions at fd253c6:docs/dev/STUDIO_KM_EXPORT.md)
- [ ] 2026-12-13 21:15 (while: (none) - v0.2 and field taps shipped) shader stage exposure: render_mode, light(), vertex effects, instance uniforms, L (Studio KM export, open questions at fd253c6:docs/dev/STUDIO_KM_EXPORT.md)
- [ ] 2026-12-13 21:15 (while: (none) - v0.2 and field taps shipped) particle process shader stack type, L (Studio KM export, open questions at fd253c6:docs/dev/STUDIO_KM_EXPORT.md)
- [ ] 2026-12-13 21:15 (while: (none) - v0.2 and field taps shipped) spatial, sky and fog shader types alongside canvas_item, L (Studio KM export, open questions at fd253c6:docs/dev/STUDIO_KM_EXPORT.md)
- [ ] 2026-12-13 21:15 (while: (none) - v0.2 and field taps shipped) per-slider bake to constant on export, M (Studio KM export, open questions at fd253c6:docs/dev/STUDIO_KM_EXPORT.md)
- [ ] 2026-12-13 21:15 (while: (none) - v0.2 and field taps shipped) viewport preview preset: bundled GPUParticles2D in a SubViewport, M (Studio KM export, open questions at fd253c6:docs/dev/STUDIO_KM_EXPORT.md)
- [ ] 2026-12-13 21:15 (while: (none) - v0.2 and field taps shipped) live scene node preview preset, M (Studio KM export, open questions at fd253c6:docs/dev/STUDIO_KM_EXPORT.md)
- [ ] 2026-12-13 21:15 (while: (none) - v0.2 and field taps shipped) SDF shape toolkit: ops beyond the four shipped combine ops, M (Studio KM export, open questions at fd253c6:docs/dev/STUDIO_KM_EXPORT.md)
- [ ] 2026-12-13 21:15 (while: (none) - v0.2 and field taps shipped) vec2 layer kind: coord fields driven by layers, L (Studio KM export, open questions at fd253c6:docs/dev/STUDIO_KM_EXPORT.md)
- [ ] 2026-12-13 21:15 (while: (none) - v0.2 and field taps shipped) structural randomize: random layers and wiring, gated on rendered checks, L (Studio KM export, open questions at fd253c6:docs/dev/STUDIO_KM_EXPORT.md)
- [ ] 2026-12-13 21:15 (while: (none) - v0.2 and field taps shipped) custom layer: GLSL code box layer type with up to 3 typed inputs, moved out of v0.2 (V0_2_DESIGN decisions 31, 32), L (Studio KM export, open questions at fd253c6:docs/dev/STUDIO_KM_EXPORT.md)
- [ ] 2026-12-13 21:15 (while: (none) - v0.2 and field taps shipped) Godot Asset Library publish: asset prep done (256px icon edc4a60, store preview 384438d), submission unverified (Studio KM export, open questions at fd253c6:docs/dev/STUDIO_KM_EXPORT.md)
- [ ] 2026-12-11 08:40 (while: Field taps) duplicate with dependencies: copy a layer and its closure in one action, with ids remapped and references rewired
- [ ] 2026-09-14 22:06 (while: Multiple shader tabs) mouse: coord center follows the mouse via a uniform written by a script on the exported node. Kicked back from the quick-fix batch 2026-09-14: needs a coord-block/codegen contract change plus a new runtime script plus a decision on where that script ships (library, sandbox, or docs snippet); more than two files and a design call
- [~] 2026-09-10 08:07 (while: Paused: multiple shader tabs) mouse: coord center follows the mouse via a uniform written by a script on the exported node
- [ ] 2026-09-10 08:07 (while: Paused: multiple shader tabs) filter/plot: draw a field as a curve against UV.y, book-of-shaders style, as a teaching view for the code panel
- [ ] 2026-09-10 08:07 (while: Paused: multiple shader tabs) exercise entries, all own construction: fieldops tent, band, quantize, pingpong, wave, threshold; generative rings, rays, spiral, dots, grain, scanlines; filter vignette, mirror, kaleidoscope, wave_distort; color tint, alpha_from_luma, two_tone
- [~] 2026-09-10 08:07 (while: Paused: multiple shader tabs) cellular_edges: drop the width param, return raw F2 - F1 and let smoothstep/band set width downstream
- [~] 2026-09-10 08:07 (while: Paused: multiple shader tabs) generative/cell_borders: exact distance to voronoi edge, iq two-pass bisector algorithm, MIT port with source_code_license set
- [ ] 2026-09-10 08:07 (while: Paused: multiple shader tabs) centered origin: uv space defaults offset to -0.5 or gains a centered coord space, so generators stop needing Position -0.5 by hand (recipes do it manually, sprite_opal.tres:38)
- [~] 2026-09-10 08:07 (while: Paused: multiple shader tabs) param driven by a field layer: wire any param to a layer output instead of a slider (clock -> tent -> ratchet.amount); subsumes time-animated params
- [~] 2026-09-10 08:07 (while: Paused: multiple shader tabs) fork-to-entry: from the code panel, write a new .tres from a selected function and swap the layer to it
- [ ] 2026-09-10 08:07 (while: Paused: multiple shader tabs) live read-only code panel beside the preview showing codegen output on every stack change (gst_material_sync already has the string)
