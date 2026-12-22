# Library

69 functions, one row per manifest under `addons/goshade_turbo/library/`.
The kind signature reads `(input kinds) -> output kind`. `field` is a
scalar, `color` is a `vec4`. `(generator)` entries take a coord block
instead of input slots. `(source)` entries read `TEXTURE`, the screen
texture, or a chosen image (`source/image`). `(filter)` entries read a
source layer or, through a tap, a generated layer, and sample it at
neighbor offsets.

New filter layers use texel offsets for `box_blur` `radius`
(`0` to `8`), `chromatic_split` `offset` (`0` to `8`), `outline` `thickness`
(`0.5` to `8`), `pixelate` `cell_size` (`1` to `64`), `slope_light`
`radius` (`0.5` to `16`) and `sprite_glow` `radius` (`1` to `5`). Layers
saved before v0.3 keep UV units and their old ranges. `dither` has no
offset. `disintegrate` uses UV displacement.
Details: `docs/USAGE.md` Filter units.

`source/texture` and `source/screen` carry a coord block, like `source/image`:
Scale, Position, Rotation, Movement speed and Distortion. A filter over one
samples at the moved coordinate. Details: `docs/USAGE.md` Source
coordinates.

The blend function `gst_blend_foil` uses the reserved `gst_` prefix to keep
`blend_foil` available as an exposed uniform. The functions `gst_diagonal_phase` and
`gst_blend_foil` use this prefix for every argument and local variable.

Regenerate this table after a library change and paste the output over it:

```bash
godot --headless --path . -s res://tests/print_roster.gd
```

| id | function | kind signature | source_math |
|---|---|---|---|
| `color/add` | `color_add` | (color, color) -> color | additive blend, clamped sum, standard construction. |
| `color/brightness_contrast` | `brightness_contrast` | (color) -> color | linear brightness/contrast adjustment, standard image-processing construction. |
| `color/fill` | `fill` | () -> color | identity function, no external formula. |
| `color/foil` | `gst_blend_foil` | (color, color, field) -> color | Own construction by GoShade Turbo (2026-12-21). Reflection formula from the owner-provided Capsule Castle sprite study. Two rising smoothsteps form a highlight at the midpoint of the fractional ramp. |
| `color/gradient_map` | `gradient_map` | (field) -> color | linear color ramp via GLSL mix, standard gradient-map construction. |
| `color/hue_shift` | `hue_shift` | (color) -> color | hue rotation via an RGB-to-YIQ rotation matrix, standard technique (e.g. https://beesbuzz.biz/code/hsv_color_transforms.php). |
| `color/mix` | `color_mix` | (color, color, field) -> color | linear interpolation, standard GLSL builtin construction. |
| `color/multiply` | `color_multiply` | (color, color) -> color | multiply blend mode, W3C Compositing and Blending Level 1. |
| `color/overlay` | `blend_overlay` | (color, color) -> color | overlay blend mode, W3C Compositing and Blending Level 1. |
| `color/palette` | `palette` | (field) -> color | Inigo Quilez, "Palettes" (https://iquilezles.org/articles/palettes/), cosine-based palette generator. |
| `color/posterize` | `posterize` | (color) -> color | uniform color quantization into N levels, standard posterize construction. |
| `color/ramp_texture` | `ramp_texture` | (field) -> color | Texture lookup along a 1D gradient, standard gradient-map construction over the Godot shading language texture() and textureSize() built-ins. The half-texel clamp of the lookup coordinate keeps the first and last band from reading across the repeat seam. |
| `color/saturation` | `saturation` | (color) -> color | luminance-preserving saturation adjustment via linear interpolation to grayscale, standard technique (Poynton luma coefficients). |
| `color/screen` | `blend_screen` | (color, color) -> color | screen blend mode, W3C Compositing and Blending Level 1. |
| `color/soft_light` | `blend_soft_light` | (color, color) -> color | soft-light blend mode, W3C Compositing and Blending Level 1, section "Soft Light". |
| `fieldops/abs` | `gst_abs` | (field) -> field | absolute value, standard GLSL builtin construction. |
| `fieldops/add` | `add` | (field, field) -> field | scalar addition, no external source. |
| `fieldops/alpha` | `alpha` | (color) -> field | trivial vec4 alpha-channel read, no external source. |
| `fieldops/ease` | `ease` | (field) -> field | in: pow(x, x + 1). out: 1 - pow(1 - x, 2 - x). blended by bias. Own construction, handwritten by kidsmeal. At 0.5 blend it mirrors smoothstep. |
| `fieldops/fract` | `gst_fract` | (field) -> field | fractional part, standard GLSL builtin construction. |
| `fieldops/invert` | `invert` | (field) -> field | trivial unit-range complement, no external source. |
| `fieldops/max` | `gst_max` | (field, field) -> field | scalar maximum, standard GLSL builtin construction. |
| `fieldops/min` | `gst_min` | (field, field) -> field | scalar minimum, standard GLSL builtin construction. |
| `fieldops/mix` | `gst_mix` | (field, field, field) -> field | linear interpolation, standard GLSL builtin construction. |
| `fieldops/multiply` | `multiply` | (field, field) -> field | scalar multiplication, no external source. |
| `fieldops/pow` | `gst_pow` | (field) -> field | power function, standard GLSL builtin construction. Input clamped to non-negative because GLSL pow() is undefined for a negative base. |
| `fieldops/ratchet` | `ratchet` | (field) -> field | Own construction, handwritten by kidsmeal. mod(x + 1, x * x) descending sawtooth over a pow(1 - x, x + steep) ease-in floor, blended by x. The reset at 0.99 finishes the last tooth, which mod would only wrap at exactly 1. |
| `fieldops/remap` | `remap` | (field) -> field | standard linear range remap, no external source. |
| `fieldops/smoothstep` | `gst_smoothstep` | (field) -> field | Hermite smoothstep interpolation, standard GLSL builtin construction. Khronos GLSL ES 3.0 spec, section 8.3. |
| `fieldops/step` | `gst_step` | (field, field) -> field | Edge-centered soft step over the GLSL smoothstep builtin, standard construction. Khronos GLSL ES 3.0 spec, section 8.3. |
| `filter/box_blur` | `box_blur` | (color) -> color (filter) | 3x3 box filter, unweighted mean, standard convolution kernel. |
| `filter/chromatic_split` | `chromatic_split` | (color) -> color (filter) | RGB channel split by opposing horizontal offsets, standard chromatic aberration construction. |
| `filter/disintegrate` | `disintegrate` | (color) -> color (filter) | Own construction by GoShade Turbo (2026-12-22), based on the approved Disintegrate study. Cubic value noise staggers 24 groups of displaced cells. Hash without Sine by David Hoskins, https://www.shadertoy.com/view/4djSRW |
| `filter/dither` | `dither` | (color) -> color (filter) | ordered dithering via a per-pixel hash threshold before quantization, standard shader dither construction (threshold from this library's hash() of the integer pixel coordinate FRAGCOORD.xy, so the pattern is per pixel and independent of UV scale). |
| `filter/outline` | `outline` | (color) -> color (filter) | alpha edge detection via 4-neighbor max difference, standard sprite outline technique. |
| `filter/pixelate` | `pixelate` | (color) -> color (filter) | grid snapping / spatial quantization, standard pixelation construction. |
| `filter/slope_light` | `slope_light` | (color) -> field (filter) | Central-difference gradient of the input luminance, lit by a dot product with a light direction, standard construction. Luminance weights 0.299, 0.587, 0.114 (ITU-R BT.601). |
| `filter/sprite_glow` | `sprite_glow` | (color) -> color (filter) | Own construction by GoShade Turbo (2026-12-22), based on the approved Sprite Glow study. Gaussian weighting of alpha and distance to covered cells form the glow and rim behind the source. |
| `generative/cell_borders` | `cell_borders` | () -> field (generator) | Two-pass exact Euclidean distance to Voronoi edges over a jittered grid, per Inigo Quilez, "Voronoi Edges" (improved/exact version), https://iquilezles.org/articles/voronoilines/: pass one finds the nearest feature point, pass two takes the minimum distance from p to the perpendicular bisector plane between that nearest point and every other feature point within a wider neighborhood. Ported to this project's own generative/hash() in place of the article's hash2(), and to this project's own coordinate and loop-variable naming; the bisector-distance math is unchanged. |
| `generative/cell_borders_edge_warp` | `cell_borders_edge_warp` | () -> field (generator) | Edge distance from generative/cell_borders (Inigo Quilez, "Voronoi Edges"), displaced by a two-channel simplex noise domain warp whose amplitude is 1 - smoothstep(0, edge_band, unwarped edge distance). Gating the warp by the field's own unwarped value, so the displacement is confined to a band around the cracks, is an own construction, handwritten by kidsmeal (GoShade Turbo, 2026-09-16). |
| `generative/cell_borders_round` | `cell_borders_round` | () -> field (generator) | Two-pass exact Euclidean distance to Voronoi edges over a jittered grid, per Inigo Quilez, "Voronoi Edges" (improved/exact version), https://iquilezles.org/articles/voronoilines/, with the second pass's min() replaced by the polynomial smooth minimum from Inigo Quilez, "Smooth minimum", https://iquilezles.org/articles/smin/. The smooth minimum can dip below the true minimum near corners, so the result is clamped at 0. Ported to this project's own generative/hash() in place of the article's hash2(), and to this project's own coordinate and loop-variable naming; the bisector-distance math is unchanged. The substitution of smin for min in pass two, the roundness parameter, and the clamp at 0 are this project's own combination. |
| `generative/cell_borders_round_varied` | `cell_borders_round_varied` | () -> field (generator) | Two-pass exact Euclidean distance to Voronoi edges over a jittered grid, per Inigo Quilez, "Voronoi Edges", https://iquilezles.org/articles/voronoilines/, with the second pass's min() replaced by the polynomial smooth minimum from Inigo Quilez, "Smooth minimum", https://iquilezles.org/articles/smin/. The per-cell radius, drawn from a hash of the owning cell's id so every plate rounds differently, is an own construction, handwritten by kidsmeal (GoShade Turbo, 2026-09-16). |
| `generative/cellular_edges` | `cellular_edges` | () -> field (generator) | F2 - F1 cellular edge construction over a jittered grid, per Inigo Quilez, "Voronoi Edges", https://iquilezles.org/articles/voronoilines/. |
| `generative/checker` | `checker` | () -> field (generator) | standard floor-parity checkerboard construction, common technique, no single canonical source. |
| `generative/clock` | `clock` | () -> field | t = fract(gst_anim_seconds() * speed); sine 0.5 - 0.5 * cos(TAU * t), triangle abs(2t - 1), sawtooth t. Standard constructions. Ignores position; feeds add or mix to animate a field value. Sawtooth added before a fract is the same as adding unbounded time, since fract drops the whole part. |
| `generative/diagonal_phase` | `gst_diagonal_phase` | () -> field (generator) | Own construction by GoShade Turbo (2026-12-21). Standard fractional ramp over the sum of the scaled coordinates and phase offset. |
| `generative/fbm` | `fbm` | () -> field (generator) | fractional Brownian motion: standard sum-of-octaves construction. See D. Ebert et al., "Texturing & Modeling: A Procedural Approach" (3rd ed., 2003), ch. 2. Octaves sum signed simplex noise (snoise remapped back to -1..1) and the sum is offset by 0.5 so the default settles around 0.5 instead of 0. |
| `generative/hash` | `hash` | () -> field (generator) | Hash without Sine, hash12: fract/dot mixing of the input, no trigonometry, so integer lattice inputs get no mirrored or striped output. David Hoskins, https://www.shadertoy.com/view/4djSRW |
| `generative/linear_gradient` | `linear_gradient` | () -> field (generator) | standard axis-aligned linear ramp, common technique, no single canonical source. Angle is driven by the layer's coord rotation rather than a dedicated param. |
| `generative/perlin` | `perlin` | () -> field (generator) | classic 2D gradient (Perlin) noise: Ken Perlin, "An Image Synthesizer", SIGGRAPH 1985. Gradients here come from an angle derived through this library's own hash(), not a permutation table; that substitution is an implementation choice, not copied from any specific source. Quintic fade 6t^5 - 15t^4 + 10t^3 per Perlin, "Improving Noise", SIGGRAPH 2002. Output scaled by sqrt(0.5) then offset 0.5 so the 0..1 range is filled; unit gradients bound the raw value to about +-0.707. |
| `generative/radial_gradient` | `radial_gradient` | () -> field (generator) | standard normalized radial distance field, common technique, no single canonical source. |
| `generative/snoise` | `snoise` | () -> field (generator) | 2D simplex noise construction: Ken Perlin (2001). Skew/unskew derivation per Stefan Gustavson, "Simplex noise demystified" (2005). Gradients here come from an angle derived through this library's own hash() rather than a permutation table; that substitution is an implementation choice, not copied from any specific source. |
| `generative/stripes` | `stripes` | () -> field (generator) | standard periodic sine stripe construction, common technique, no single canonical source. Frequency and angle are driven by the layer's coord scale and rotation rather than a dedicated param. |
| `generative/value_noise` | `value_noise` | () -> field (generator) | value noise via bilinear interpolation over a hashed grid. The Book of Shaders, ch. 11 "Value Noise", https://thebookofshaders.com/11/ |
| `generative/voronoi` | `voronoi` | () -> field (generator) | cellular (Worley) noise via nearest feature-point distance over a jittered grid. The Book of Shaders, ch. 12 "Cellular Noise", https://thebookofshaders.com/12/ |
| `sdf/box` | `sdf_box` | () -> field (generator) | sdBox(p, b) = length(max(abs(p) - b, 0.0)) + min(max(d.x, d.y), 0.0). Inigo Quilez, "2D distance functions", https://iquilezles.org/articles/distfunctions2d/, entry "Box". b split into half_width/half_height (no vec2 param type in the manifest schema). |
| `sdf/circle` | `sdf_circle` | () -> field (generator) | sdCircle(p, r) = length(p) - r. Inigo Quilez, "2D distance functions", https://iquilezles.org/articles/distfunctions2d/, entry "Circle". |
| `sdf/intersect` | `sdf_intersect` | (field, field) -> field | opIntersection(d1, d2) = max(d1, d2). Inigo Quilez, "2D distance functions", https://iquilezles.org/articles/distfunctions2d/, section "Combinations". |
| `sdf/line` | `sdf_line` | () -> field (generator) | sdSegment(p, a, b): pa = p - a, ba = b - a, h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0), length(pa - ba * h). Inigo Quilez, "2D distance functions", https://iquilezles.org/articles/distfunctions2d/, entry "Segment", with a = (-half_length, 0), b = (half_length, 0) and thickness subtracted (capsule combinator, same article). |
| `sdf/polygon` | `sdf_polygon` | () -> field (generator) | own construction: fold the angle around p into one sector of the regular polygon (mod against the sector angle), then compare the radial projection length(p) * cos(a) against the polygon's apothem (radius * cos(half sector angle)). In the spirit of the polar-coordinate constructions in Inigo Quilez's "2D distance functions", https://iquilezles.org/articles/distfunctions2d/, entry "Regular Polygon" (which this does not reproduce verbatim). |
| `sdf/ring` | `sdf_ring` | () -> field (generator) | annulus construction: abs(length(p) - radius) - thickness. Inigo Quilez, "2D distance functions", https://iquilezles.org/articles/distfunctions2d/, entry "Circle - unsigned/annulus" combinator. |
| `sdf/rounded_box` | `sdf_rounded_box` | () -> field (generator) | sdRoundBox(p, b, r): q = abs(p) - b + r; min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - r. Inigo Quilez, "2D distance functions", https://iquilezles.org/articles/distfunctions2d/, entry "Box - exact (rounded)". b split into half_width/half_height (no vec2 param type in the manifest schema). |
| `sdf/smooth_union` | `sdf_smooth_union` | (field, field) -> field | opSmoothUnion(d1, d2, k): h = clamp(0.5 + 0.5 * (d2 - d1) / k, 0.0, 1.0); mix(d2, d1, h) - k * h * (1.0 - h). Inigo Quilez, "2D distance functions", https://iquilezles.org/articles/distfunctions2d/, section "Combinations". |
| `sdf/star` | `sdf_star` | () -> field (generator) | own construction: fold the angle into one of 5 sectors, linearly interpolate the local radius between the outer radius and radius * inner_ratio across the sector, then subtract from length(p). In the spirit of the polar-coordinate constructions in Inigo Quilez's "2D distance functions", https://iquilezles.org/articles/distfunctions2d/, entry "Star 5" (which this does not reproduce verbatim). |
| `sdf/subtract` | `sdf_subtract` | (field, field) -> field | opSubtraction(d1, d2) = max(-d1, d2), applied here as subtract(a, b) = max(a, -b) so b is the shape removed from a. Inigo Quilez, "2D distance functions", https://iquilezles.org/articles/distfunctions2d/, section "Combinations". |
| `sdf/union` | `sdf_union` | (field, field) -> field | opUnion(d1, d2) = min(d1, d2). Inigo Quilez, "2D distance functions", https://iquilezles.org/articles/distfunctions2d/, section "Combinations". |
| `source/image` | `image` | () -> color (source) | Godot 4 shading language built-in: texture() on a uniform sampler2D (Godot shading language reference, uniforms and built-in functions). |
| `source/screen` | `gst_source_screen` | () -> color (source) | Godot 4 canvas_item shader built-in: hint_screen_texture sampler2D read at SCREEN_UV (Godot shading language reference, canvas_item built-ins). |
| `source/texture` | `gst_source_texture` | () -> color (source) | Godot 4 canvas_item shader built-in: TEXTURE sampler2D (Godot shading language reference, canvas_item built-ins). |

Every entry cites the source of its math. The code is written for this
library. `source_code_license` is set only where code itself was copied
from a permissive source (David Hoskins' Hash without Sine, MIT, in `generative/hash` and `filter/disintegrate`).
