# Studio KM export: goshade-turbo

Exported from `~/.studio-km/studio.db` on 2026-11-15 when Studio KM was retired.

- ideas: 22
- open bugs: 0
- unchecked visual checklist items: 0

## Ideas

### Godot Asset Library publish

- building

evidence: docs/dev/DESIGN.md:177; asset prep in commits edc4a60 (256px icon), 384438d (store preview); submission unverified
design: docs/dev/DESIGN.md

### `custom` layer: GLSL code box layer type

- enriched, L

evidence: moved out of v0.2 by owner 2026-09-29, docs/dev/V0_2_DESIGN_reviewed.md:44; draft at docs/dev/V0_2_DESIGN.md decision 31; no code
design: docs/dev/V0_2_DESIGN.md

Open questions:
- How does the inputs/kind editor work when a custom layer declares up to 3 typed inputs plus one output kind?
  - rec: fixed 3 rows with name + kind dropdown, blank name drops the row
- How does the addon read Godot shader compile errors for a custom layer, given decision 31 flags this unverified?
  - rec: wrapper-shader isolation first, fall back to the full-stack error label on wrapper success
- Can a custom layer declare a texture-kind (sampler2D) function input, or only float/int/color/vec3?
  - rec: exclude texture from input kinds for the first cut
- Does decision 32 (save-as-library-entry button on a custom layer) stay specced inside this round, or fold into the existing fork-to-entry idea?
  - rec: fold into #138
- Does raw custom_code get any validation beyond the compile-error surface, since it ships verbatim into exported .gdshader files and the header json?
  - rec: none beyond compile-fail surfacing

Related: `docs/dev/V0_2_DESIGN.md decision 31, 32`, `docs/dev/V0_2_DESIGN_reviewed.md:44-46`, `docs/dev/DESIGN.md decision 9, line 166, line 190`, `docs/dev/IDEAS.md:21 (fork-to-entry)`, `addons/goshade_turbo/model/gst_layer.gd`, `addons/goshade_turbo/model/gst_manifest_entry.gd`, `addons/goshade_turbo/codegen/gst_codegen.gd`, `addons/goshade_turbo/codegen/gst_codegen_result.gd`, `addons/goshade_turbo/codegen/gst_uniform_names.gd`, `addons/goshade_turbo/ui/gst_material_sync.gd`, `addons/goshade_turbo/ui/gst_main_panel.gd`, `docs/dev/PLAN.md:18-20 (headless compile-check evidence)`, `docs/dev/ROADMAP.md #138, #139`

### Custom layer: save as library entry (fork-to-entry)

- enriched, S

evidence: moved out with custom layer, docs/dev/V0_2_DESIGN_reviewed.md:46; docs/dev/V0_2_DESIGN.md:40; docs/dev/IDEAS.md:21; no code
design: docs/dev/V0_2_DESIGN.md

Open questions:
- Ship as its own ticket or fold into #137 (custom layer)?
  - rec: fold into #137
- How to handle a function-name collision on save?
  - rec: refuse with inline reason beside the button
- Does `source_math = "own construction"` get hardcoded or asked at save time?
  - rec: prompt for attribution at save
- What happens if `library/custom/<function>.tres` already exists on disk but isn't loaded in the current roster?
  - rec: confirm before overwrite
- Does the new entry need a live re-scan to be pickable in the same session?
  - rec: call GSTLibrary.scan() again after write

Related: `docs/dev/V0_2_DESIGN.md`, `docs/dev/V0_2_DESIGN_reviewed.md`, `docs/dev/IDEAS.md`, `docs/dev/ROADMAP.md`, `addons/goshade_turbo/library/gst_library.gd`, `addons/goshade_turbo/ui/gst_main_panel.gd`

### Live read-only code panel beside the preview

- enriched, S

evidence: docs/dev/IDEAS.md:22; no code panel in addons/goshade_turbo/ui

Open questions:
- Where does the panel live in the layout?
  - rec: Tab inside PreviewArea next to the preview viewport
- What text goes in the panel on a codegen error?
  - rec: Last successful code, unchanged
- Does the panel update live on every keystroke/slider drag, or only on commit?
  - rec: Live, on every GSTCodegenResult
- Is the text selectable/copyable, or display-only?
  - rec: Selectable read-only TextEdit

Related: `addons/goshade_turbo/ui/gst_main_panel.tscn:216`, `addons/goshade_turbo/ui/gst_main_panel.gd:27`, `addons/goshade_turbo/ui/gst_material_sync.gd:82`

### filter/plot: graph a field as a curve against UV.y

- enriched, M

evidence: docs/dev/IDEAS.md:15; no filter/plot.tres in addons/goshade_turbo/library/filter

Open questions:
- How does plot get the current fragment's UV.y when operators have no implicit position argument today?
  - rec: Add a position-aware operator class
- Taxonomy folder: filter/plot (as written in the idea) or color/plot?
  - rec: color/plot
- Is plot a general library entry usable in any stack, or a dedicated widget wired into the code-panel feature (#139)?
  - rec: Standalone library entry
- Line rendering: fixed line width/anti-alias, or exposed params?
  - rec: Exposed line_width param, smoothstep-anti-aliased
- Background behavior: transparent outside the line, or filled color below the curve (area chart)?
  - rec: Transparent outside the line for v1

Related: `docs/dev/IDEAS.md:15`, `docs/LIBRARY.md`, `addons/goshade_turbo/codegen/gst_codegen.gd`, `addons/goshade_turbo/model/gst_manifest_entry.gd`, `addons/goshade_turbo/library/filter/outline.tres`, `addons/goshade_turbo/library/color/gradient_map.tres`, `docs/dev/V0_2_DESIGN.md`

### Library exercise batch: 19 own-construction entries (fieldops, generative, filter, color)

- enriched, M

evidence: docs/dev/IDEAS.md:16; none of the listed ids exist under addons/goshade_turbo/library

Open questions:
- Ship all 19 entries in one batch, or split by taxonomy folder?
  - rec: Four commits, one per folder
- Confirm none of the 19 proposed function names collide with the 61 existing library entries before authoring.
  - rec: Grep gst_library function names first, rename on collision
- Does this batch depend on the v0.2 schema bump (layer ops, param links, user recipes) currently blocked on 4 open design markers?
  - rec: Proceed now on schema 1, independent of v0.2
- How is 'own construction' math for near-standard techniques (vignette, kaleidoscope, mirror) documented in source_math?
  - rec: Treat as standard/common technique, short description, no source_code_url or license
- Do filter/mirror and filter/kaleidoscope need `samples_source = true` like filter/outline, since they read neighboring or reflected UV coordinates rather than just transform the local pixel?
  - rec: samples_source = true for both

Related: `docs/dev/IDEAS.md:16`, `addons/goshade_turbo/library/gst_library.gd`, `addons/goshade_turbo/model/gst_manifest_entry.gd`, `addons/goshade_turbo/library/fieldops/`, `addons/goshade_turbo/library/generative/`, `addons/goshade_turbo/library/filter/`, `addons/goshade_turbo/library/color/`, `addons/goshade_turbo/library/fieldops/ratchet.tres`, `addons/goshade_turbo/library/filter/outline.tres`

### centered coord space: generators stop needing Position -0.5 by hand

- enriched, S

evidence: docs/dev/IDEAS.md:19; addons/goshade_turbo/model/gst_stack.gd:13 CoordSpace has uv, screen_uv, local only

Open questions:
- New 4th CoordSpace enum value (e.g. CENTERED) vs. redefining UV's default base offset?
  - rec: Add a 4th enum value
- Does centering apply to the generator coord base only, or also to source/filter UV sampling?
  - rec: Generator base only
- Does this need a schema bump, or is it schema-free?
  - rec: Schema-free
- Land this now, or defer past the locked v0.2 build order?
  - rec: Defer to v0.2.x
- Where does the new value sit in the CoordSpace enum order?
  - rec: Append after LOCAL

Related: `addons/goshade_turbo/model/gst_stack.gd:7-13`, `addons/goshade_turbo/codegen/gst_codegen.gd:346-355`, `addons/goshade_turbo/codegen/gst_codegen.gd:405-409`, `addons/goshade_turbo/io/gst_header.gd:70-90`, `addons/goshade_turbo/ui/gst_undo.gd:351-366`, `addons/goshade_turbo/ui/gst_main_panel.gd:39`, `addons/goshade_turbo/ui/gst_main_panel.gd:2015`, `addons/goshade_turbo/ui/gst_main_panel.tscn:111-115`, `addons/goshade_turbo/recipes/sprite_opal.tres:38`, `docs/dev/IDEAS.md:19`

### Mouse-driven coord center (uniform written by a runtime script on the exported node)

- enriched, M

evidence: docs/dev/IDEAS.md:13; listed out of v0.2 at docs/dev/V0_2_DESIGN_reviewed.md:105; no code

Open questions:
- Where does the runtime script that writes the mouse uniform ship?
  - rec: Documented snippet in docs/, not a bundled addon script
- What does the exported shader render when no script is attached to write the uniform?
  - rec: Default to center, vec2(0.5)
- Does this land as a new gst_coord_block.gd field, or wait on the vec2 kind idea (#146) to land first?
  - rec: Ship now as a dedicated coord_block field
- Does the schema need a bump, or does this fit inside the current GSTLayer/coord_block schema (2, per decision in #128)?
  - rec: Add the field inside schema 2, no bump

Related: `docs/dev/IDEAS.md:13`, `docs/dev/V0_2_DESIGN_reviewed.md:105`, `addons/goshade_turbo/model/gst_coord_block.gd`, `addons/goshade_turbo/codegen/gst_codegen.gd`, `addons/goshade_turbo/ui/gst_material_sync.gd`

### Filters accept any layer as input, not only sources

- enriched, L

evidence: docs/dev/DESIGN.md:165; docs/dev/V0_2_DESIGN_reviewed.md:105; filters refuse non-source inputs, tests/test_filter_input_refusal.gd
design: docs/dev/DESIGN.md

Open questions:
- Compile every layer as a function of coord, or only special-case filter inputs that happen to be function-backed?
  - rec: Compile every layer as a function of coord.
- How does TEXTURE/gst_screen_texture reach a filter once sampling happens inside a called function, given TEXTURE cannot cross a function-call boundary on 4.6.2 (test_filter_input_refusal.gd:123-126)?
  - rec: Pass sampler2D as an explicit parameter.
- Does this change also lift the filter-of-filter refusal (B6, PLAN.md:45), or leave it refused?
  - rec: Lift it in the same change.
- Does accepting any layer widen GSTLayer's schema, or only GSTStackOps.assign_slot's accept-list and codegen's filter template?
  - rec: No schema change.
- How much of test_filter_input_refusal.gd gets rewritten versus kept as-is?
  - rec: Rewrite in place, keep the unrelated refusal cases.
- Does the v0.2 combination test (every field entry linked into every linkable param) grow to cover every layer kind feeding every filter, or stay sampled?
  - rec: Sampled coverage.

Related: `docs/dev/DESIGN.md:95`, `docs/dev/DESIGN.md:125`, `docs/dev/DESIGN.md:165`, `docs/dev/DESIGN.md:183`, `docs/dev/V0_2_DESIGN.md:32`, `docs/dev/V0_2_DESIGN_reviewed.md:105`, `docs/dev/PLAN.md:45`, `addons/goshade_turbo/codegen/gst_codegen.gd`, `addons/goshade_turbo/model/gst_stack_ops.gd`, `addons/goshade_turbo/model/gst_manifest_entry.gd`, `addons/goshade_turbo/library/filter/pixelate.tres`, `addons/goshade_turbo/library/filter/box_blur.tres`, `addons/goshade_turbo/library/filter/outline.tres`, `addons/goshade_turbo/library/filter/chromatic_split.tres`, `addons/goshade_turbo/library/filter/dither.tres`, `tests/test_filter_input_refusal.gd`, `tests/test_combinations.gd`

### Structural randomize: random layers and wiring, gated on rendered checks

- enriched, L

evidence: docs/dev/DESIGN.md:167; addons/goshade_turbo/ui/gst_randomize.gd:17 changes param values only
design: docs/dev/DESIGN.md

Open questions:
- What does a structural randomize pass actually change in the stack?
  - rec: Layer count, types, and input wiring between layers
- How does a random stack respect the locked stack shape (linear, typed, downward-referencing only, CLAUDE.md design rule)?
  - rec: Build the stack bottom-up, every new layer's inputs drawn only from already-placed lower layers
- What happens when a generated stack fails the rendered checks (NaN/inf, alpha out of [0,1], uniform output)?
  - rec: Retry with a new random draw up to a cap, then fall back to the last valid stack
- Does structural randomize live behind the existing Randomize button or a separate action?
  - rec: A new separate button/action, current Randomize stays slider-only
- How does undo cover a structural randomize action?
  - rec: A new undo action type separate from the param-only randomize undo
- Is the random draw seedable for deterministic tests, matching the slider randomize seam?
  - rec: Yes, expose set_randomize_rng equivalent for structural randomize

Related: `docs/dev/DESIGN.md:167 (decision 16, named as v0.1 expansion)`, `docs/dev/V0_2_DESIGN_reviewed.md:105 (moved out of v0.2 to its own design round)`, `addons/goshade_turbo/ui/gst_randomize.gd (current slider-only randomize)`, `addons/goshade_turbo/ui/gst_main_panel.gd:2039 (_on_randomize_pressed, GSTUndo.apply_randomize)`, `addons/goshade_turbo/model/gst_stack_ops.gd (layer add/reorder/delete, id-reference rules)`, `addons/goshade_turbo/library/gst_library.gd (manifest entries structural randomize would draw layer types from)`, `tests/gst_render_assert.gd, tests/run_render_checks.gd (the rendered-check gate decision 16 requires)`

### vec2 layer kind, coord fields driven by layers

- enriched, L

evidence: docs/dev/DESIGN.md:168; addons/goshade_turbo/model/gst_layer.gd:7 enum Kind has field and color only
design: docs/dev/DESIGN.md

Open questions:
- Scope: new Kind.VEC2 only, or also generalize coord block fields (scale/offset/rotation/scroll) to accept layer-driven input like warp_x/warp_y already does?
  - rec: Kind.VEC2 plus generalized coord fields
- Does this land inside the current v0.2 schema bump (decisions 23-31, already locked in V0_2_DESIGN.md) or as its own version?
  - rec: Defer to v0.3
- How do existing field-kind entries (generative, fieldops, sdf) that currently return a scalar get a vec2-returning counterpart, or is this a new manifest category?
  - rec: Reuse existing folders with per-entry kind_out, same pattern as source/image joining color
- Does vec2 participate in filter slot conversion (decision 21, any layer as filter input) or is it generator-coord-only like the current warp_x/warp_y field inputs?
  - rec: Full slot kind

Related: `addons/goshade_turbo/model/gst_layer.gd`, `addons/goshade_turbo/model/gst_coord_block.gd`, `addons/goshade_turbo/model/gst_manifest_entry.gd`, `addons/goshade_turbo/model/gst_stack_ops.gd`, `addons/goshade_turbo/codegen/gst_codegen.gd`, `addons/goshade_turbo/ui/gst_main_panel.gd`, `addons/goshade_turbo/ui/gst_stack_list.gd`, `addons/goshade_turbo/ui/gst_inspector_column.gd`, `addons/goshade_turbo/ui/gst_output_block.gd`, `addons/goshade_turbo/ui/gst_undo.gd`, `addons/goshade_turbo/io/gst_header.gd`, `docs/dev/DESIGN.md`

### SDF shape toolkit: ops beyond the four shipped combine ops

- enriched, M

evidence: docs/dev/DESIGN.md:169; addons/goshade_turbo/library/sdf has 4 combine ops
design: docs/dev/DESIGN.md

Open questions:
- Split into two tickets (new shapes vs new combine ops vs toolkit UI) or ship as one?
  - rec: split: library additions separate from toolkit UI
- Which combine ops to add first beyond the shipped union/subtract/intersect/smooth_union?
  - rec: smooth_subtract and smooth_intersect first, xor next
- Which additional shapes to add to the roster (currently box, circle, line, polygon, ring, rounded_box, star)?
  - rec: hexagon, triangle, pentagon, cross first
- What does 'shape toolkit ui' mean: a dedicated sdf category in the existing picker, or a new visual composition surface?
  - rec: reuse the existing picker, no new canvas
- Do new combine ops need variadic (3+) inputs, or stay strictly binary a/b like the shipped four?
  - rec: binary only

Related: `docs/dev/DESIGN.md:169`, `docs/dev/DESIGN.md:163-178`, `addons/goshade_turbo/library/sdf/`, `addons/goshade_turbo/library/sdf/union.tres`, `addons/goshade_turbo/library/sdf/smooth_union.tres`, `tests/test_combinations.gd`, `tests/test_library_index.gd`, `docs/LIBRARY.md`

### Live scene node preview preset

- enriched, M

evidence: docs/dev/DESIGN.md:170; addons/goshade_turbo/ui/gst_preview_presets.gd:12 presets only
design: docs/dev/DESIGN.md

Open questions:
- How does the user pick the live node to preview against?
  - rec: Auto-follow the current Scene dock selection
- How does the preview apply the stack's material to the real node without corrupting the open scene?
  - rec: Assign directly, snapshot and restore the original material
- Which node types are eligible as a live-node target?
  - rec: Any `CanvasItem` with a settable `material` property
- How does `gst_rect_size` (used for `local` space, per PLAN.md:212) get sourced from an arbitrary live node?
  - rec: Read the real size per frame, with an advisory hint when unavailable
- What happens to the preview when the live node's scene is closed or switched?
  - rec: Revert to `sprite` automatically

Related: `docs/dev/DESIGN.md:170`, `docs/dev/PLAN.md:212`, `addons/goshade_turbo/ui/gst_preview_presets.gd`, `addons/goshade_turbo/ui/gst_preview.gd`, `addons/goshade_turbo/ui/gst_main_panel.gd`

### Viewport preview preset: bundled GPUParticles2D into a SubViewport

- enriched, M

evidence: docs/dev/DESIGN.md:174; addons/goshade_turbo/ui/gst_preview_presets.gd:12 has no viewport preset
design: docs/dev/DESIGN.md

Open questions:
- Where does the bundled particle scene live and who owns it?
  - rec: Promote vortex_portal.tscn into addons/goshade_turbo/assets/
- How does the inner SubViewport's output texture reach the shader under test?
  - rec: Reuse the existing BackBufferCopy/screen capture path in GSTPreview
- Does the inner particle SubViewport run at editor idle framerate even when the tab is hidden?
  - rec: Gate off set_active()
- Does `suggests_screen_uv`-style guidance extend to the viewport preset?
  - rec: Add a hint (not forced) for screen_uv, consistent with the text preset's existing pattern

Related: `docs/dev/DESIGN.md:174`, `addons/goshade_turbo/ui/gst_preview_presets.gd`, `addons/goshade_turbo/ui/gst_preview.gd`, `addons/goshade_turbo/ui/gst_main_panel.gd`, `addons/goshade_turbo/recipes/metaball_portal.tres`, `sandbox/vortex/vortex_portal.tscn`, `sandbox/vortex/metaball_portal.gdshader`, `sandbox/vortex/export_portal.gd`, `sandbox/vortex/run_vortex_check.gd`, `docs/dev/SPIKE_NOTES.md`

### Per-slider bake to constant on export

- enriched, M

evidence: docs/dev/DESIGN.md:171; docs/dev/V0_2_DESIGN_reviewed.md:105; no code
design: docs/dev/DESIGN.md

Open questions:
- What granularity does bake-to-constant operate at?
  - rec: Per-slider toggle
- Where does the bake flag live?
  - rec: Stored per-param in `GSTLayer`
- Can a param be both linked (param links, v0.2) and baked?
  - rec: Mutually exclusive, UI refuse
- What happens to `gst_material_sync.gd` (decision 7's uniform sync) against an export with baked params?
  - rec: No change needed
- Does this ride the v0.2 schema bump or get its own round?
  - rec: Its own schema bump after v0.2 ships

Related: `docs/dev/DESIGN.md:37`, `docs/dev/DESIGN.md:171`, `docs/dev/V0_2_DESIGN.md:99`, `docs/dev/V0_2_DESIGN_reviewed.md:105`, `addons/goshade_turbo/codegen/gst_codegen.gd`, `addons/goshade_turbo/codegen/gst_uniform_names.gd`, `addons/goshade_turbo/model/gst_layer.gd`

### Spatial/sky/fog shader types alongside canvas_item

- enriched, L

evidence: docs/dev/DESIGN.md:172; codegen emits canvas_item only, addons/goshade_turbo/codegen/gst_codegen.gd:55
design: docs/dev/DESIGN.md

Open questions:
- Ship all three shader types (spatial, sky, fog) together or spatial first?
  - rec: spatial only first
- How is per-entry shader-type validity declared, since source/screen.tres and texture.tres rely on hint_screen_texture (canvas_item-only)?
  - rec: explicit valid_shader_types: Array[String] on GSTManifestEntry, default all, overridden on screen/texture sources
- What does the live preview render for a spatial stack?
  - rec: unlit MeshInstance3D quad/sphere inside the existing SubViewport+Control preview column (#112)
- Does the spatial output block wire ALBEDO+ALPHA only, or also ROUGHNESS/NORMAL/EMISSION?
  - rec: ALBEDO+ALPHA only, matching the existing two-slot output block (#111)
- Is shader type fixed at stack creation like coord_space (#108), or changeable after layers exist?
  - rec: locked at creation
- Does the exported one-line JSON header (#117 reopen) need a shader_type field now?
  - rec: add it now as part of this feature's schema bump

Related: `docs/dev/DESIGN.md:172`, `addons/goshade_turbo/codegen/gst_codegen.gd`, `addons/goshade_turbo/model/gst_stack.gd`, `addons/goshade_turbo/model/gst_manifest_entry.gd`, `addons/goshade_turbo/ui/gst_preview.gd`, `addons/goshade_turbo/ui/gst_material_sync.gd`, `addons/goshade_turbo/io/gst_stack_io.gd`, `addons/goshade_turbo/library/source/screen.tres`, `addons/goshade_turbo/library/source/texture.tres`

### Particle process shader stack type

- enriched, L

evidence: docs/dev/DESIGN.md:173; no code
design: docs/dev/DESIGN.md

Open questions:
- How does the particle stack type share machinery with the existing canvas_item stack?
  - rec: stack_type enum on GSTStack with a new codegen target (gst_particle_codegen.gd)
- What is the v1 particle operator roster, enumerated by category and count?
  - rec: explicit roster list scoped before build
- Does v1 target GPUParticles2D only, or both 2D and 3D particle process shaders?
  - rec: 2D only
- Does this ship before or after the viewport preview preset (#149)?
  - rec: ship #149 first
- Where do particle-only roster entries live in the library taxonomy?
  - rec: new top-level folder, picker filtered by stack_type

Related: `docs/dev/DESIGN.md:173-174`, `addons/goshade_turbo/model/gst_stack.gd`, `addons/goshade_turbo/model/gst_layer.gd`, `addons/goshade_turbo/codegen/gst_codegen.gd`, `addons/goshade_turbo/library/gst_library.gd`, `addons/goshade_turbo/ui/gst_preview_presets.gd`, `addons/goshade_turbo/ui/gst_picker.gd`, `addons/goshade_turbo/io/gst_export.gd`

### Shader stage exposure: render_mode, light(), vertex effects, instance uniforms

- enriched, L

evidence: docs/dev/V0_2_DESIGN_reviewed.md:105; no code

Open questions:
- Is this one design round or four?
  - rec: Four separate rounds, one per feature
- Does any of these four fit the stack's locked shape (linear, typed, downward-referencing layers, V0_2_DESIGN.md decision 34)?
  - rec: Split along this line: render_mode and instance uniforms as flag/param additions to the existing fragment-only model, light() and vertex effects deferred until a stage concept exists
- Does light() need per-shader-type variants (canvas_item light() differs from spatial light())?
  - rec: Scope to canvas_item light() only
- Do vertex effects get their own layer kind, or a per-layer vertex() override field?
  - rec: New layer kind at a fixed stack position
- Should instance uniforms piggyback on the existing texture param type's `EditorPropertyResource` work, or need separate verification on 4.4?
  - rec: Verify independently

Related: `docs/dev/V0_2_DESIGN_reviewed.md:105`, `docs/dev/V0_2_DESIGN.md`, `docs/dev/DESIGN.md`, `docs/dev/PLAN.md:44`, `addons/goshade_turbo/model/gst_layer.gd`, `addons/goshade_turbo/model/gst_stack.gd`, `addons/goshade_turbo/codegen/gst_codegen.gd`, `addons/goshade_turbo/io/gst_header.gd`

### Picker display names and thumbnails

- enriched, M

evidence: docs/dev/DESIGN.md:175; docs/dev/V0_2_DESIGN_reviewed.md:105; DESIGN.md decision 19 forbids them in v0.1
design: docs/dev/DESIGN.md

Open questions:
- Decision 19 states no display names, no thumbnails as a user constraint, not a technical limit. Reopen it now?
  - rec: Reopen and supersede with a new decision
- Split into two tickets (display names, thumbnails) or ship as one?
  - rec: Two tickets
- Where do thumbnail images come from?
  - rec: Auto-rendered and cached
- What does a thumbnail render against: the user's current preview target, or a fixed neutral preview?
  - rec: Fixed neutral preview
- Does `display_name` default to the function name when unset, or is it required for every entry?
  - rec: Optional with fallback

Related: `docs/dev/DESIGN.md:49`, `docs/dev/DESIGN.md:175`, `docs/dev/V0_2_DESIGN_reviewed.md:105`, `addons/goshade_turbo/model/gst_manifest_entry.gd`, `addons/goshade_turbo/ui/gst_picker.gd`, `addons/goshade_turbo/library/gst_library.gd`, `tests/gst_editor_ui_picker_smoke.gd`

### Preview pause toggle + per-layer thumbnails in stack list

- enriched, S

evidence: docs/dev/V0_2_DESIGN_reviewed.md:105 names them quick fixes; not in docs/dev/NOW.md quick fixes; no code

Open questions:
- One ticket or two?
  - rec: Split into two
- Routing: full roadmap grill or straight into the NOW.md quick-fix batch?
  - rec: Quick-fix batch
- Pause state: reuse set_active's UPDATE_DISABLED flag, or add a second independent flag?
  - rec: Separate _paused flag
- Thumbnail render trigger: every frame, or on stack change only?
  - rec: Capture on stack edit

Related: `docs/dev/V0_2_DESIGN_reviewed.md:105`, `docs/dev/NOW.md`, `addons/goshade_turbo/ui/gst_preview.gd`, `addons/goshade_turbo/ui/gst_stack_list.gd`, `addons/goshade_turbo/ui/gst_main_panel.gd`

### Godot 4.7 inline preview integration

- enriched, S

evidence: docs/dev/DESIGN.md:176; no code
design: docs/dev/DESIGN.md

Open questions:
- What does 'integration' mean: embed Godot 4.7's native inline preview widget, or just confirm compatibility with it?
  - rec: Verify the free compatibility case first (near-zero cost), then decide on embedding only if DESIGN.md:21's differentiator gap (composition + library) still holds once seen side by side
- Is the Godot 4.7 inline-preview Control scriptable/embeddable from an EditorPlugin, or editor-internal only?
  - rec: Spike against the Godot 4.7 source/docs before specing further; do not assume embeddability
- If embedding is feasible, which GoShade surface gets it: the main stack preview, or only the planned `custom` GLSL code-box layer (#137)?
  - rec: Only the `custom` layer's code box, scoped after #137 ships
- Does this block v0.2's schema-bump release, or land after?
  - rec: Land after v0.2

Related: `docs/dev/DESIGN.md:21`, `docs/dev/DESIGN.md:176`, `addons/goshade_turbo`

### Header parsers for third-party GLSL libraries

- enriched, M

evidence: docs/dev/DESIGN.md:176; no code
design: docs/dev/DESIGN.md

Open questions:
- Which third-party source is in scope for v1?
  - rec: arbitrary user-supplied file, no named library
- What does the parser emit?
  - rec: staged scratch file only
- How does the parser handle the source file's license?
  - rec: require the user to type/confirm a license string before import proceeds
- What GLSL syntax does the parser need to understand?
  - rec: raw function signatures and bodies only
- Does parsed output feed the existing custom-layer save path, or get its own pipeline?
  - rec: route through #138's fork-to-entry save

Related: `docs/dev/DESIGN.md:35 (decision 5, hand-written manifest rule)`, `docs/dev/DESIGN.md:45 (decision 15, LYGIA license rejection)`, `docs/dev/DESIGN.md:176 (expansions list, source line)`, `docs/LIBRARY.md`, `addons/goshade_turbo/library/ (manifest .tres format and citation convention)`, `docs/dev/ROADMAP.md:24 (LYGIA listed as a non-UI competitor)`
