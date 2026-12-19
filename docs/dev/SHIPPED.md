# SHIPPED

Finished work, newest first. Written automatically at the commit boundary; run `/claudhd:audit` to catch up any commit that bypassed the guard. This file records completed work so progress stays visible.

<!-- last-sha: 9b3b15d3efbd6ab1c2c391227b7f62f930f18eb9 -->

### 2026-12-18
- skip read-only tests where Godot lacks the attribute
- bump plugin version to 0.3.1
- record v0.3.1 version matrix on 4.4, 4.6.2 and 4.7
- document v0.3.1 staged export and missing texture paths
- carry missing texture paths through duplicate and undo
- write missing texture paths back on stack save and recovery
- keep missing texture paths on the layer through load and reopen
- export shader and material as a staged pair with rollback
- add staged GSTExportMaterial.build keeping the material uid
- add GSTSafeWrite staged replace with rollback
- add v0.3.1 editor file facts probe
- add v0.3.1 file fact probe
- bump plugin version to 0.3.0
- verify v0.3 on 4.4, 4.6.2 and 4.7
- document v0.3 export material, Apply and exposed names
- add Apply to assign the exported material to nodes
- drop material values equal to the replaced shader default
- keep shader defaults out of exported material files
- add an Expose control to the Parameters row
- emit exposed param names as uniform names
- switch outline and clouds recipe filters to texel units
- write a material file beside every shader export
- add editable coord blocks to texture and screen sources

### 2026-12-17
- create filter layers in texel units in the editor
- emit modulate, texel units and source coord blocks `291121a`
- add codegen revision header key and older-export check `e19f347`

### 2026-12-14
- add schema 4 with unit and exposed layer fields `c038bce`
- add export render harness for v0.3 decision 40 `fc9d82a`
- docs/dev: add the grilled v0.3 design, review and plan `c9673c4`
- v0.2.3
- docs/dev: add v0.3 to the roadmap `cec063d`

### 2026-12-13
- docs/dev: add the v0.3 design draft `4b7b154`
- docs/dev: move Studio KM export ideas into IDEAS.md `d2d3a17`
- docs/dev: mark v0.2 and field taps shipped `3e2159b`
- add 1080px dark and light social profile images `fd253c6`
- include label, enabled, param_links in document fingerprint `043248d`

### 2026-12-12
- migrate ui_actions smoke asserts to the field-taps rule

### 2026-12-10
- add fieldops/step field cut with softness `7a43182`
- route add-below, warp and filter picker through tap checks `9a0dfcb`
- write header schema 3 for stacks with a tapping filter `a3e1baf`

### 2026-12-09
- emit gst_tap_l<id> functions for filters over generated layers `645f847`
- stack ops: refuse reference edits that add a tap violation `45eb3e9`
- library: add taps and fragment_only to filter manifests `d047da9`
- tests: freeze untapped codegen output as golden fixtures `b0c60bb`
- tests: add tap function compile and render probes `1413200`

### 2026-12-08
- docs/dev: log the field taps design commits in SHIPPED.md
- docs/dev: add field taps plan with B1-B4 resolved `c68b8f7`
- docs/dev: add field taps design and reviewed doc `e999aea`
- docs/dev: log the right-click menu commits in SHIPPED.md
- docs: bring the plugin folder README to 0.2.0 `27084b7`
- docs/dev: record the v0.2.0 manual pass and 4.4 rename smoke `a84b800`
- docs/dev: merge the 0.2.0 SHIPPED.md lines into one entry
- GoShade Turbo 0.2.0: version bump `3d4bbfd`, 4.4 codegen test fix
  `4bdd1ca`, File menu smoke fix `266f177`, smoke rerun `cf0fbc0`

### 2026-10-11
- GoShade Turbo v0.2: decisions 23 through 35 shipped (schema bump; layer
  duplicate, rename, bypass; texture param type and `source/image`; param
  links with link UI; dependency marks in the stack list; user recipes
  folder and Save as Recipe). Decisions 31 and 32 (`custom` layer, save as
  library entry) moved to their own design round, `docs/dev/V0_2_DESIGN_reviewed.md`.

### 2026-10-07
- docs/dev: add the reviewed v0.2 design `262953b`

### 2026-09-24
- docs/dev: log 8a790e1 in SHIPPED.md
- sandbox: add the generative/cell_borders reference stack `8a790e1`
- fix ui_complete smoke fire layer count to match the recipe `2b16aec`
- GoShade Turbo 0.1.4
- sandbox: remove stale copies of the bundled recipes `47e936f`
- docs: note Android editor support `497ff59`
- sandbox/mobile: load the generated shader list at runtime `17f7e72`
- GoShade Turbo 0.1.3
- add an Android device check for exported shaders `ec51434`
- docs/dev: drop AI tool attributions from design and log docs `9b2fb0e`
- export third-party notices instead of an MIT stamp `d466191`
- drop design-doc ids from user-facing refusal messages `90d59dd`
- README: describe input dropdowns as they behave `3d8d792`
- move ClauDHD state files to docs/dev `a771428`
- README: put metaball_portal back in the gallery `db4cf09`
- README: show the portal shader on a GPUParticles2D vortex `fd45f13`
- add a vortex portal gif and its frame recorder `4b77f2b`
- add the stack expressiveness test as a design rule `ad739e6`
- GoShade Turbo 0.1.2
- README: cut the AI-use line to what was AI-written `8e4e6fd`
- credit the four handwritten library entries to kidsmeal `c1ee595`
- README: disclose AI authorship of code, tests and docs `0a0bf5b`
- ROADMAP: record v0.1.1 as the first published release `f180086`
- bump plugin version to 0.1.1 `3dc4f29`
- addon README: match the root README wording `3fd47e6`
- ci: remove the gitlab mirror workflow `4740dc0`

### 2026-09-23
- README: rewrite for users new to shaders `c94dd36`
- plugin.cfg: match the description to the README intro `be14990`
- add recipe gallery renders and their render script `a215fc5`
- ci: limit the gitlab mirror to this repo and a read-only token `5b13dea`
- ci: run codegen tests on Godot 4.4.1, 4.6.2, 4.7 `310cf4b`
- logo: remove the unused Bruno Ace SC font `ee980d0`
- plugin: skip the editor smoke hook when tests/ is absent `d200549`
- library: drop design-doc references from picker descriptions `a96f875`
- ROADMAP: remove ClauDHD template placeholder items `7740809`
- docs: move process docs to docs/dev `d553ac3`
- v0.2 design: add dependency marks in the stack list (decision 35) `f82a9d0`
- add LICENSE and README inside the addon folder `050705c`
- sandbox: stop tracking render-check screenshots `d01c967`
- logo: add Godot import file for the GT icon `49e5671`
- logo: add 256px GT icon for the asset library `edc4a60`

### 2026-09-22
- README: center the logo and badge header
- README: split usage, tests, library into docs, add tuning gif `74c1e7d`

### 2026-09-21
- add github action mirroring every push to gitlab `2a843aa`
- v0.2 design: lock stack shape, record VisualShader trial (decision 34) `95d8647`

### 2026-09-20
- ROADMAP: v0.1 moved to Shipped, Now pointer at r-0916-1
- Activate r-0916-1: v0.2 thread enters design mode, roadmap wording restated
- v0.2 design: param links amended to base plus amount (decisions 29, 30)
- NOW.md cursor: v0.1.0 tag and zip moved to 85c2762
- generative/clock: wave param, sine default; triangle and sawtooth kept `85c2762`
- README: library table regenerated from the manifests, 61 functions
- NOW.md cursor: v0.1.0 shipped, next is the README roster count and v0.2 start
- NOW.md cursor: tuning pass done, next action is the tag move and GitHub release gates
- Release checklist: tuning pass ticked, all 61 reference stacks swept in editor `0c0c606`
- Slider step in PROPERTY_HINT_RANGE hint strings; fieldops ease and ratchet ref stacks; fieldops and filter sweep signed off `4dcc506`

### 2026-09-19
- Tuning pass fixes: soft slider max, sine-free hash, perlin quintic fade and gain, snoise 0..1 and fbm centered on 0.5, dither hashes FRAGCOORD `e5e833e`

### 2026-09-18
- Picker text slicing resolved as upstream godotengine/godot#83975; cell_borders tutorial and screenshot import companions added; NOW.md thread set to the v0.1 tuning pass `ecb3796`

### 2026-09-16
- library: three cell border entries, rounded, per-plate, edge-warped `51e2504`
- v0.2 design board: layer ops, texture param and source/image, param links, custom layer with save-as-entry, user recipes; roadmap intent added, two ideas promoted `417f549`
- Comments trimmed to technical content: phase numbers, plan-doc references, decision and fix-pass ids, and version history removed across addons, tests, and sandbox; 5226 comment lines to 3087, code untouched `011de03`

### 2026-09-15
- Test wrappers remove the .recovery_mode_lock that a headless --import leaves on Godot 4.4 and 4.6, so the next editor launch does not offer Recovery Mode
- Tab row: size the TabBar synchronously after add and close so the scroll arrows appear only on real overflow
- Tab row: draw the new-tab button as the editor's flat Add icon, matching the scene tabs
- Tab strip as native TabBar: close x inside the tab, + after the newest tab, File menu drawn with the Button style
- Tab row: close control beside the title, New tab after the newest tab, File drawn as a button, Export in the left toolbar group
- Audit 2026-09-15: refresh CURRENTNESS_AUDIT.md and RUNTIME_VERIFICATION_QUEUE.md after the shader tabs plan

### 2026-09-11
- sandbox/vortex: save the particle process params and black fill in the scene (`cb39a72`)
- Recipes: metaball_portal is the vortex stack, drop dead hue_shift, ball size and spawn knobs (`f6bb0fa`)
- Export: reload the editor's cached Shader after writing, vortex of vortexes in the particle shader (`589f893`)
- sandbox/vortex: let the exported shader drive the scene, wire fill into the base mix (`583ea7e`)

### 2026-09-10
- Triage: quick-fix three ideas, re-capture inbox through vocab.js (`cc2e59f`)
- Add sandbox/vortex: GPUParticles2D metaball vortex scene on the portal export (`6f32f14`)
- Add fieldops/ratchet and generative/clock, file session ideas (content) (`00e8128`)
- Add fieldops/ratchet and generative/clock, file session ideas (`cc5c54e`)
- Add fieldops/ease and rewrite every input and param tooltip (`2662767`)

### 2026-09-09
- hook probe 3: minimal command (`1c12c10`)
- hook probe 2: pending and verify diagnostics (`1fa7a14`)
- NOW.md: enforcement opt-in and the auto-commit grant (`8b635fb`)
- NOW.md: Astra reviewer-only measurement protocol (`c1de73a`)
- NOW.md: clouds stack moved, push debt cleared (`4a24300`)
- Backfill SHIPPED.md, refresh NOW.md cursor, move clouds stack to sandbox (`017b936`)

### 2026-09-15
- DESIGN.md: re-verify prior art 2026-09-15, add Sprite Shader Mixer, CompositeMaterial, Godot 4.7 live preview, Material Maker
- Add Godot-generated .uid and .import companions for sandbox/logo, print_roster, and the regenerated cellular_edges reference
- DESIGN.md: re-verify prior art 2026-09-15, add Sprite Shader Mixer, CompositeMaterial, Material Maker 1.6, Godot 4.7 inline preview

### 2026-09-14
- NOW.md: mouse coord-center chore moved from quick fixes to IDEAS.md
- Quick fixes: trim the recovery module to one validated-index loader, cellular_edges returns raw F2 - F1, add generative/cell_borders (iq bisector, MIT); log phase 8 deferred notes
- Shader tabs phase 8: verify the full lifecycle on Godot 4.4, 4.6.2, and 4.7, fixing the native color popup undo boundary on 4.6.2 and 4.7

### 2026-09-12
- Shader tabs phase 7: save dirty documents on confirmed shutdown with validated project-local recovery records

### 2026-09-11
- Shader tabs phase 6: protect document close with a document-bound Save, Discard, or Cancel lifecycle
- Shader tabs phase 5: bind Save, Save As, Export, and dialog responses to their initiating document
- Shader tabs phase 4: add the shader tab row with stable-ID activation, state restoration, and active-only preview rendering
- Logo: render the README wordmark through the plugin's own export, README cleanup, roster generator
- NOW.md: phase 3 committed, next action phase 4
- Shader tabs phase 3: add GSTDocument runtime ownership with per-document history and baselines
- NOW.md: phase 2 committed, next action phase 3

### 2026-09-10
- Shader tabs phase 2: route stack edits through a panel-owned UndoRedo with native property rows
- Shader tabs phase 1: prove per-document UndoRedo, native gestures, and confirmed-quit recovery on Godot 4.4
- Add sandbox/vortex: GPUParticles2D metaball vortex scene on the portal export `6f32f14`
- Add fieldops/ratchet and generative/clock, file session ideas (content) `00e8128`
- Add fieldops/ratchet and generative/clock, file session ideas `cc5c54e`
- Add fieldops/ease and rewrite every input and param tooltip `2662767`

### 2026-09-09
- Ignore Codex adapter state files under .gantry
- Ignore Codex adapter state files under .gantry
- hook probe: reconcile and verify after trust
- Fix preview transparency, recipe motion, and inactive control guidance `9f765a9`
- Use native RGB picker for palette Color center `f488370`
- Fix simplex noise seams across renderers and save clouds stack `42a052f`
- Editor UI phase 5: entry flow, preview recovery, and complete verification `8d5c923`

### 2026-09-08
- Editor UI phase 4: embedded contextual choosers `a3469da`
- Editor UI phase 3: readable native property labels `68d0c6e`
- Editor UI phase 2: atomic additions and typed conversion fixes `161a27b`
- Editor UI phase 1: full-height layout and preview allocation `1c7ae37`
- Phase 8: roster completion, recipes, randomize, release checklist `a3ba9a8`
- Phase 7: three-recipe proof and rendered-check harness `8b28321`
- Phase 6: persistence and export `f4eae56`
- Phase 5: preview column `6dd38c2`
- Phase 4: editor main screen UI and undo `0d29792`
- Phase 3: codegen sources, filters, color ops, alpha `fd09382`
- Phase 2: codegen core, generators and field ops `eba28be`

### 2026-09-07
- Phase 1: scaffold, data model, layer identity, test runner `a1fe516`
- Add design doc, 8-phase plan, and ClauDHD scaffold `26ab753`
