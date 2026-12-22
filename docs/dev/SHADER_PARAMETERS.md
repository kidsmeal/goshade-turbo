# GST recipe parameter tracker

The `31` remaining prototype selections need GST conversion. The `9` approved bundled recipes already render through GST. A prototype default describes the Godot study. Proposed controls still need wiring or a default decision. Keep this table current when approving a look or changing a control.

## Approved first release split

All `40` selections are approved visually. The owner approved the `20` free and `20` paid placements below. GST stays free. Keep every mode and control with its recipe. The free set covers every preview category. The paid pack focuses on sprite finishes with four holographic patterns and additional text and environment effects.

| Category | Free recipes | Paid pack | Selected | Default preview target |
|---|---|---|---:|---|
| Sprite | Outline, Sprite Glow, Hologram, Classic Holographic, Disintegrate | Aura Quartz, Iridescent, Prism Foil, Quantum Circuit, Void Glitch, Cotton Candy, Gold Foil, Metallic, Pearl, Galactic, Liquid Dissolve, Sparkle, Scales, Clover, Dot Matrix | 20 | Animated character |
| Text | Wave Text, Text Reveal, Neon | Bismuth, LCD | 5 | Editable label |
| UI | Liquid Fill, Skill Cooldown, UI Highlight Sweep | None | 3 | Orb, button or panel |
| Terrain | Water, Cloud Shadows, Grass Wind | Moss Growth, Day/night Cycle | 5 | Tiled ground |
| VFX | Clouds, Fire, Flame, Metaball Portal | Fireflies | 5 | Transparent canvas or background |
| Screen | Scene Wipe, Damage Indicator | None | 2 | Full game scene |
| Total | 20 | 20 | 40 | |

Count Neon, LCD and other multi-mode recipes once each. Sparkle, Scales, Clover and Dot Matrix are separate recipes. Keep existing free library files available even when omitted from the featured set.

## Bundled recipe review

Baseline at `a066671` on Godot `4.6.2`, RTX 5070 Ti Laptop GPU. The unit suite passed `562` methods and Compatibility passed `86` render checks. The export runner passed `108` cases per renderer on Compatibility, Mobile and Forward+. Clouds, Fire, Flame, Hologram, Metaball Portal and Outline each reported `max_delta=0.0000` across all three renderers. These results cover the existing stacks only. New conversions still need separate checks against the approved studies.

Rendered the `14` bundled stacks at their defaults through `GSTStackIO` and `GSTMaterialSync` on Godot `4.6.2` Compatibility. Compared `120` frames at `24` fps per recipe. With fixed inputs, only Outline, Glow and Dissolve stayed static. The portal uses the frozen `sandbox/vortex/vortex_particles.png` input. No terrain seam or export checks in this pass.

| Existing recipe | Decision | Visual finding |
|---|---|---|
| `clouds` | Keep | Layered sky stays legible during slow drift. Use a background preview. |
| `fire` | Keep | Broad animated fire works along the bottom of a scene. |
| `flame` | Keep | Isolated flame works for a torch. |
| `metaball_portal` | Keep | Moving rim and stars read clearly on the particle mask. Include an input example. |
| `outline` | Keep | Clear silhouette with padding. Blobby clips without transparent margins. |
| `hologram` | Keep | Scanlines preserve facial features and differ from foil. |
| `dissolve` | Two approved revisions | Keep B and C separate. Exclude the static original and A. |
| `glow` | Approved revision | B by default. Keep A, B and C adjustable in one recipe. |
| `water` | Approved revision | D Refracted swells. Check direction and tile seams on adjacent ground cells. |
| `sprite_foil` | Leave in library | Broad tint overlaps the selected foil finishes. |
| `sprite_holographic` | Leave in library | Diagonal stripes obscure the troll. Compare with Classic before changing the free default. |
| `sprite_oil_slick` | Leave in library | Low contrast on the troll. |
| `sprite_opal` | Leave in library | Most visible change is a blue tint on the troll. |
| `sprite_pearl` | Leave in library | Bright stripes flatten both faces. Use the selected Pearl for the showcase. |

### Two approved sprite transitions

Both use progress from `0` intact to `1` transparent, default `0`. Expose progress for game code. Preview over `4 s` with padded sprites. Spread defaults to `1`.

- B Liquid Dissolve (`LiquidDissolve.approved.gdshader`). Preserve the fluid distortion and diffusion. The standalone prototype matched all `120` comparison frames.
- C Disintegrate (`Disintegrate.approved.gdshader`). Directional dust with grain scale `1`. Splitting the study changed `27` pixels across `5` frames by one RGB level at most.

### Disintegrate GPU verification

`tests/run_free_sprite_render_checks.gd` compares the shipped `disintegrate`
recipe against the Disintegrate appendix of `FREE_SPRITE_RECIPES_reviewed.md`.
The fixture keeps the study's gather before both endpoint overrides.

- The padded `96 × 64` input has dark and bright areas and alpha `117/255`.
  The runner checks default spread and grain `(1, 1)`, every combination
  of spread `0` or `2` and grain `0.5` or `2`, and an empty input at defaults.
- Each case covers the `4 s` ramp at `24 fps` in both directions, endpoints
  included. Preview and standalone export receive `gst_anim_input_l1_progress`.
  The study receives the same `k/96` through `progress`.
- Hardware was an NVIDIA GeForce RTX 5070 Ti Laptop GPU with driver
  `621.14`. Compatibility used OpenGL `3.3.0`. Mobile and Forward+ used
  Vulkan `1.4.357`. Other GPUs and Android devices remain unverified.

Maximum error per RGBA channel across preview and export, with a limit
of `1/255`. All reverse captures matched the forward bytes exactly.

| Godot build | Compatibility | Mobile | Forward+ |
|---|---|---|---|
| `4.4.stable.official.4c311cbee` | `0/255` | `0/255` | `0/255` |
| `4.6.2.stable.official.71f334935` | `0/255` | `0/255` | `0/255` |
| `4.7.stable.official.5b4e0cb0f` | `0/255` | `0/255` | `0/255` |

Each pair also passed `91` general render checks and `126` export cases.
The general export comparison retains its `0.02` tolerance.

### Water D approved

Refracted swells. Use the middle column of `raytight.gd` as the reference. Surface speed `1`, highlights `1`, wave speed `0.84`, spatial multiplier `1.85`. Six directional waves project light into a separate `1008 × 1008` viewport for the `336 × 336` study. The isolated shader pair differs slightly from the capture. Keep the original as the reference.

Verify the extra rendering pass, performance and continuous map coordinates in GST. Separate the demo shoreline from the effect. Pixel water remains undecided.

### Cloud Shadows approved

One Terrain recipe. Default B soft shadows with `dither = false`. Enabling dithering selects A. Preserve independent coverage and softness settings for each mode. Both modes in `CloudShadows.approved.gdshader` matched all `120` reference frames in Godot. GST toggle support remains pending.

`cloud_shadows.gdshader` uses screen coordinates. A uses original ordered dithering with cover `0.48` and softness `0.10`. B uses smooth shading with cover `0.42` and softness `0.22`. Both use scale `56`, stretch `(1,1)`, drift `(8,3)` art pixels per second, shadow tint `(0.66,0.74,0.88)` and sun tint `(1.04,1.02,0.95)`. Check scrolling camera behavior before release.

### Moss Growth approved

One Terrain recipe with independent sliders. Approved defaults are growth `0.5` and joint bias `1` (B). Bias `0` selects A. Both bias endpoints matched all `120` reference frames in Godot. Verify GST controls after conversion.

The private Godot study uses two existing road textures from `hometowntileset.png`. A weights proximity to transparent path edges. B favors local dark seams and can also cover patches of stone. Growth runs from `0` to `1`, with reach `15` art pixels and separate shadow, midtone and tip colors. Test with a composed path mask across neighboring tiles. An opaque tile alone has no boundary information.

### Grass Wind approved

B Breeze is the default in `GrassWind.approved.gdshader`. Strength `1.25` (`0–2`), direction offset `0°` (`-180°–180°`), speed `1` (`0–3`) and flutter `1` (`0–2`). Matched all `98` Godot frames at B and C strengths.

The Godot study uses separate tuft sprites anchored at `(4,7)` on `8 × 8` art. A uses Capsule Castle's original `tuft_tilt.gdshader` at wind scale `1.25`. B and C use the same bend at scales `1.25` and `2`. Verify vertex displacement and pivot support in GST.

### Day/night cycle approved

One Terrain recipe. The standalone Godot study interpolates six Capsule Castle stages with separate color tints (white by default). Time of day `0–6` defaults to midday `2`. Automatic speed `0–6` cycles per minute defaults to `0` for manual control. Mist and cloud shadow multipliers default to `1` with range `0–2`. Verified a `12 s` cycle and manual night `5` on a fixed capture with estimated terrain masks. GST integration pending.

### Fireflies approved

Separate VFX recipe. Fireflies uses a grass mask, brightness `1`, density `1.5` and speed `1`. GST conversion pending.

### Skill Cooldown approved

One free UI recipe. Default B highlighted sweep. The mode selector also includes A original and C bottom up. Reverse direction defaults off. All three forward modes matched the `120` reference frames in Godot. GST mode selection, reversal and runtime updates still need testing.

The original UI shader restores color clockwise. B adds a highlighted edge. C fills from the bottom. Expose remaining fraction (`1` on activation, `0` ready), grey brightness `0.45`, edge width `0.65` art pixels and edge RGB `(1,0.90,0.55)`.

### UI Highlight Sweep approved

Default B at `75%` masking. Expose `highlight_mask` in `1%` steps. The saved shader matched all `72` Godot comparison frames across A, B and C.

One Godot shader on a button, inventory slot, item card and tooltip. Brightness masking ranges from A full surface (`0`) through B balanced (`0.75`) to C bright areas (`1`). Threshold `0.25`, strength `0.68`, relative width `0.16`, angle `24°`, sweep `1.4 s`, pause `1.6 s`, time offset `0 s`, tint RGBA `(1,0.96,0.78,1)`. The study composites each frame and icon into one texture and leaves text separate. Check GST on individual controls and nine-slice panels.

### Aura Ring dropped

A uses Capsule Castle active buff settings, pulse amount `0.03` and RGBA `(0,1,0.3,0.6)`. B keeps the radius fixed with a ripple every `2 s`. C shows duration with an inner arc that drains over `6 s`. B and C share progress, color, thickness `0.023` and fill strength `0.22`.

### Scene Wipe approved

One recipe with a style selector. B Diamonds is the default in `SceneWipe.approved.gdshader`. Keep A and C.

Screen overlay. A iris with adjustable focus, B diamonds, C staggered slats. Coverage `0–1`, opening direction, aspect ratio, row count `7`, ink and accent colors. Godot preview uses menu and battleground captures. Frames before and after both swaps matched at full coverage. GST integration untested.

### Damage Indicator approved

One recipe with B directional hit as default. Keep A full edge flash and C tapered threat arc. Shared strength. A and B share tint RGBA `(1,0.055,0.09,0.93)`. C uses HP red `#D11416` at full peak opacity and thickness `0.045`. Width `0.29` for A and B. B and C use a screen-space direction vector. Godot preview uses simulated hits over a static battleground capture. All three modes in `Damage.approved.gdshader` matched their `120` reference frames each. GST integration untested.

### Wave Text approved

B rolling wave only. `WaveText.approved.gdshader` matched all `96` B reference frames. Amplitude `7 px`, frequency `0.017 rad/px`, speed `π rad/s`. Shine width `0.15`, intensity `0.56`, speed `0.25 cycles/s`. Use actual label width in GST.

### Text Reveal approved

One recipe with B Pixels as default and A and C selectable. The saved `TextReveal.approved.gdshader` matched all `96` Godot comparison frames with B using the default.

A soft wipe, B pixels, C center out. Godot Label preview uses measured text width and left offset. Progress `0–1`, spread `0.26`, pixel cell size `5 px`, highlight RGBA `(1,0.97,0.8,1)`. GST integration untested.

### Glow approved

The shipped `sprite_glow` uses B with pulse depth `0`. A and C are settings on the same recipe. The original `glow` remains available.

The original stack adds a constant color to the sprite and replaces output alpha with a circle. The study composites behind the source using nearby alpha. Preserve opaque colors. Allow transparent padding at least as wide as the radius.

| Preset | Radius in source pixels | Intensity | Rim strength | Pulse depth |
|---|---:|---:|---:|---:|
| A Soft halo | 4 | 0.83 | 0 | 0 |
| B Bright rim | 3 | 0.55 | 0.94 | 0 |
| C Pulse | 5 | 0.88 | 0.52 | 0.68 |

Shared controls include RGBA `(1,0.85,0.4,1)` and pulse frequency `0.5 Hz`.

### Sprite Glow GPU verification

`tests/run_free_sprite_render_checks.gd` compared preview and standalone
export against the Glow appendix of `FREE_SPRITE_RECIPES_reviewed.md`.
Both paths had maximum RGBA error `0/255` on every pair below.

- Inputs used the Disintegrate image above plus an empty image and a
  version with an opaque rectangle touching the upper left corner.
- A, B, C and C with radius `1` ran at `0`, `0.5` and `1` seconds. A and B
  stayed byte-identical. C changed at both later times. Empty and clipped
  checks used C. Each case ran in texel and reloaded UV mode.
- The fixture replaces `TIME` with `frozen_time`. Only UV captures replace
  `TEXTURE_PIXEL_SIZE` with `vec2(1.0/128.0)` and use radius in grid cells.
- A separate `4.6.2` Compatibility probe enlarged an unpadded `1 × 16`
  texture to `96 × 64`. Its maximum error was `20/255` at C's peak.
  The `2 × 16` control matched exactly. For a single source column,
  `GST_TEXEL` uses `fwidth(UV)`, so scaling can change the texel grid.
  This input cannot fit the required padding.

Median frame time in microseconds, GST / reference. Hardware and engine
builds match the Disintegrate table. Other GPUs and Android are unverified.

| Godot | Compatibility | Mobile | Forward+ |
|---|---:|---:|---:|
| `4.4` | `719.5 / 798.5` | `688 / 773` | `683 / 766` |
| `4.6.2` | `676.5 / 767` | `678 / 757` | `683 / 760` |
| `4.7` | `669.5 / 747` | `680 / 758` | `684 / 763` |

- The benchmark renders `320` copies of the padded sprite at native size
  in one `1920 × 1024` viewport. Both paths run texel C with the same
  `120` animation times at `1/60 s` intervals. VSync and FPS caps are off.
- Each pair starts with the reference except the second pair. Each run
  discards `120` frames and measures `600` consecutive `frame_post_draw`
  intervals using `Time.get_ticks_usec()`. The comparison pools all
  `1,800` intervals per path. These are wall times including CPU work.
  The same reference draw list at quarter area took `457–574 µs`.
- On `4.6.2` Compatibility the initial fixed loop lost `784 / 749 µs`.
  The revised loop bounds each row to the glow disk and adjacent rim
  cells. It compares squared rim distances before taking one square root.
- Calculated at exact texel centers, C skips `72`, `52` and `52` of the
  reference's `121` loop reads per nonopaque pixel at the three frozen
  times. Count offsets with `x² + y² < width²` in the `11 × 11` grid.
  All rim candidates lie inside C's disk at these times. Both paths keep
  the base read and skip the loop on opaque pixels. These counts describe
  the equations. GPU texture transactions were not measured.

### Free sprite final regression

Both recipes matched their reference within `0/255` per channel on every
pair below. Each pair passed `93` general render checks and `129` export
cases. The table gives final Sprite Glow pooled medians in microseconds,
GST / reference, using the same workload and GPU as above.

| Godot | Compatibility | Mobile | Forward+ |
|---|---:|---:|---:|
| `4.4` | `711 / 788` | `683 / 766` | `685 / 770` |
| `4.6.2` | `665 / 751.5` | `677 / 754` | `676 / 752` |
| `4.7` | `660 / 748` | `681 / 757` | `673 / 747` |

## Sprite materials

| Effect | Prototype settings | Conversion notes |
|---|---|---|
| Aura Quartz | Irregular cut B, strength `0.65`, speed `0.8` | Add facet size. Keep dark-sprite lighting and Auto Fit. Use `amount`, ignore unused `blend_amount`. |
| Classic Holographic | Original, speed `0.5`, foil intensity `0.7` | Free. `sprite_classic_holographic` uses Time Loop and band width `0.10`. The original `sprite_holographic` remains available. |
| Iridescent | Speed `0.4`, intensity `1.26` | Preserve the original pattern. |
| Prism Foil | Speed `0.6`, intensity `0.60` | Preserve the approved brightness. |
| Quantum Circuit | Moving traces B, speed `2.0`, intensity `1.0` | Use the study override from `surge.gd`, mode `2`. |
| Void Glitch | Speed `5.0`, intensity `2.5` | Keep the original. |
| Cotton Candy | Seed `42` (`0–9999`), variation `0.75` (`0–1`), speed `0.5`, strength `0.6` | Expose both RGB colors, pink `(1,0.2,0.6)` and blue `(0.2,0.8,1)`. |
| Gold Foil | C, intensity `1.0`, speed `0.5` | Keep the full-strength reflection. |
| Metallic | B2, fixed time multiplier `0.8` | Expose speed. Preserve broad reflections without grain. |
| Pearl | Depth `0.5` (`0–1`, step `0.01`), speed `0.5` | Keep both depth endpoints. |
| Galactic | Pixel A, intensity `0.90` (`0–1.5`), speed `0.1` | Intensity affects nebula only. Keep stars unchanged. |

### Classic Holographic verification

Godot `4.4`, `4.6.2` and `4.7` each passed every row on the RTX 5070 Ti Laptop GPU. Results are per engine and renderer. `tests/run_recipe_motion_checks.gd` compared the shipped recipe with an independent CPU formula on a synthetic `192 × 64` RGBA sprite. The test disables blending to read straight RGB at partial alpha. It checks visible RGB and every alpha value at `0`, `0.25`, `0.5` and `1.25` seconds.

| Renderer | Maximum channel error | General render checks |
|---|---|---|
| Compatibility | `1/255` | `89` passed |
| Mobile | `1/255` | `89` passed |
| Forward+ | `1/255` | `89` passed |

Both width limits passed with samples inside and outside the highlight. Zero intensity reproduced the input exactly. Stopped motion and tint passed within `1/255`. White clipped and black stayed black. The older holographic stack brightened the black sample on each renderer.

## Holographic expansion

The card studies animate an offset. Expose speed, intensity and band width for each. Match each study before choosing numeric defaults. Keep card artwork and framing out of the effect.

| Effect | Reference | Pattern constraint |
|---|---|---|
| Sparkle | `joker.gd` | Approved sparkle pattern |
| Scales | `uniform_a2.gd`, variant `4` | Uniform A2 |
| Clover | `uniform_a2.gd`, variant `3` | Clover C |
| Dot Matrix | `narrow.gd` | Stagger alternate rows by half a cell. Width multiplier `0.88`. |

## Text

Preview across the whole word. The studies use a transparent SubViewport. Verify that GST can reproduce those coordinates and leave room for glow.

| Effect | Prototype settings | Conversion notes |
|---|---|---|
| Bismuth | Angled clusters B, spacing `40` px, tilt `0.53` radians, motion `1` | Keep crystal positions fixed while reflections move. |
| Neon | Outline off = A solid, on = B tube. RGB `(0,1,0.5)`, glow `1` (`0–2`), pulse speed `3`, pulse minimum `0.5`, flicker off, flicker speed `30` | One recipe. Solid is the provisional default. Both styles approved. Use independent Outline and Flicker checkboxes. Profile the halo before release. |
| LCD | Panel off = A backlit, on = B reflective. Pitch `6` px (`2–16`), gap `0.18` (`0–0.5`). RGB backlight `(0.1,0.8,0.2)`, ink `(0.11,0.20,0.12)`, panel `(0.65,0.74,0.43)`, cell `(0.59,0.69,0.38)`. | Both approved in one recipe. B is the provisional default. Both states matched the Godot preview. Replace fixed panel bounds with text bounds in GST. |

## UI

| Effect | Prototype settings | Conversion notes |
|---|---|---|
| Liquid Fill | Fill `0.5` (`0–1`), RGB `(0,0.604,1)`, wave amplitude `0.035`, wave speed `3.141593` | Free. Expose `fill_level` for runtime updates. Test empty and full. Keep the frame and glass separate. |

## GST acceptance

- [ ] Open each recipe with its category preview and use the same target for README captures.
- [ ] Register each user control in the layer parameter schema with type, range, label and default. Keep elapsed time and resolved Auto Fit bounds internal.
- [ ] Support boolean parameters through the inspector, serialization and generated shader. Check the LCD panel and both Neon switches independently, including after reopening and exporting.
- [ ] Compare recipe defaults against approved renders on the intended target. Keep text, sprites, UI and ground tiles in separate previews.
- [ ] Test live changes, undo, save/reopen and exported material values. Record verified rows with evidence here.

Glaze, Glitter, Confetti, Ink Cel, Watercolor, Palette Swap, Flagstone Path and Torchlight are off the shortlist. Keep Capsule Castle artwork private.


## Classic Holographic animation export

- Godot `4.4`, `4.6.2` and `4.7` on NVIDIA GeForce RTX 5070 Ti Laptop GPU passed Compatibility, Mobile and Forward+.
- Each renderer reported `run_export_render_checks: PASS, 117 case(s)`. Classic Time, Manual, Mouse position and mixed inputs matched preview with `max_delta=0.0000` at fixed inputs. The export tolerance remains `0.02`.
- `runtime_cards` ran position and rotation helpers together. Moving one Sprite2D left the other scripted cards' inputs and pixel bytes unchanged with idle disabled.
- Each renderer reported `RECIPE_MOTION SUMMARY PASS`. The Classic formula comparison allowed `1/255` per visible RGB channel and all alpha samples, including Manual and Mouse position returning to zero.
- Assign the exported material directly to the Sprite2D or Control before its helper child enters the tree. Set the sprite texture or a nonzero Control size first. A child's `_ready` runs before its parent's `_ready`.
