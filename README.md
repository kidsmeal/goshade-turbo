<p align="center">
  <img src="sandbox/logo/goshade_turbo_logo.png" alt="GoShade Turbo">
</p>
<p align="center">
  <img src="https://img.shields.io/badge/Godot-4.4%2B-478cbf?logo=godotengine&logoColor=white" alt="Godot 4.4+">
  <img src="https://img.shields.io/github/v/release/kidsmeal/goshade-turbo" alt="Latest release">
  <img src="https://img.shields.io/badge/license-MIT-green" alt="License MIT">
</p>

Godot editor plugin for 2D shaders on sprites, UI and any other `CanvasItem`, built without a node graph or shader code. Stack layers in a list, tune sliders against a live preview, export a plain `.gdshader` with a material, or apply it to a node.

<table>
<tr>
<td align="center"><img src="docs/media/recipes/flame.png" width="170" alt="flame recipe: a single red-to-yellow flame tongue"><br><code>flame</code></td>
<td align="center"><img src="docs/media/recipes/glow.png" width="170" alt="glow recipe: soft yellow glow centered over the sprite"><br><code>glow</code></td>
<td align="center"><img src="docs/media/recipes/dissolve.png" width="170" alt="dissolve recipe: sprite shapes eaten away by noise"><br><code>dissolve</code></td>
<td align="center"><img src="docs/media/recipes/hologram.png" width="170" alt="hologram recipe: sprite tinted with horizontal scanlines"><br><code>hologram</code></td>
</tr>
<tr>
<td align="center"><img src="docs/media/recipes/outline.png" width="170" alt="outline recipe: sprite shapes with a dark outline"><br><code>outline</code></td>
<td align="center"><img src="docs/media/recipes/sprite_holographic.png" width="170" alt="sprite_holographic recipe: rainbow diagonal bands across the sprite"><br><code>sprite_holographic</code></td>
<td align="center"><img src="docs/media/recipes/sprite_oil_slick.png" width="170" alt="sprite_oil_slick recipe: dark iridescent oil film"><br><code>sprite_oil_slick</code></td>
<td align="center"><img src="docs/media/recipes/metaball_portal.png" width="170" alt="metaball_portal recipe: blue and red swirl with star specks"><br><code>metaball_portal</code></td>
</tr>
</table>

Some of the 16 bundled recipes, rendered by the plugin on its default preview sprite at `TIME = 2.0`. Each one opens as an editable stack.

## What it does
- Starts an effect from an empty stack or from one of 16 bundled recipes. Every layer stays editable.
- Builds an effect as an ordered list of layers. Each layer is one function: a noise, a shape, a gradient, a blend, a filter.
- Connects layers through dropdowns. An input lists the layers below it; field and color mismatches convert automatically.
- Updates a live preview on a sprite, a text label or a full rect while you drag sliders.
- Randomize rerolls every layer's sliders within their ranges, for exploring variations of a recipe.
- Exports a `.gdshader` and a `<name>_material.tres`. A one-line header comment carries the whole stack, so opening the file restores the layers.
- Applies the exported material to the selected nodes with Apply, as one scene undo action.
- Gives a param a name game code can read with Expose, in place of `l<id>_<function>_<param>`.
- Routes every edit through the editor's undo history.
- Duplicates, renames or bypasses any layer from the Layer menu beside Layer settings, or from a right-click on the layer's row.
- Takes a texture param on an entry like `source/image`, assigned through the native `Texture2D` field.
- Links a float or int param to a layer below it, with a base slider and an amount slider.
- Lists a user recipes folder beside the bundled one and saves the open stack into it.
- Marks a selected layer's dependencies and dependents in the stack list.

## Compared to VisualShader
| | VisualShader | GoShade Turbo |
|---|---|---|
| Layout | node graph, free placement | ordered list of layers |
| Connecting | drag wires between ports | pick an input from a dropdown |
| Starting point | empty graph | 16 recipes |
| Building blocks | engine nodes | 68 functions, one slider per parameter |
| Output | `VisualShader` resource | plain `.gdshader` text file and a material |
| Shader types | `canvas_item`, `spatial`, `particles`, `sky`, `fog` | `canvas_item` only |

## Requirements
- Godot `>= 4.4`. Tested on `4.4`, `4.6`, `4.7`, and the Godot Android editor `4.7.2` on a phone.

## Install
1. Download `goshade_turbo-<version>.zip` from https://github.com/kidsmeal/goshade-turbo/releases.
2. Unzip it into the project root. The zip root is `addons/goshade_turbo/`.
3. Project Settings > Plugins > GoShade Turbo > Enable.

From a clone:
```bash
cp -r addons/goshade_turbo <project>/addons/
```

## Usage
![Tuning the flame recipe: dragging the corner radius slider while the preview updates](docs/media/tune_flame.gif)

Every layer outputs one of two types:
- `field`: one number per pixel, usually `0` to `1`. Noise, gradients and shapes are fields. Fields drive masks, blends and transparency.
- `color`: an RGBA color per pixel. Fills, color ramps, blends and the sprite's own texture are colors.

Layers that draw a pattern (noise, gradients, shapes) and the source layers have a Position and movement group: scale, position, rotation, movement speed, and two distortion inputs that take another field.

Start from a recipe:
1. Open the GoShade Turbo tab next to 2D, 3D and Script.
2. Recipes > pick one, e.g. `sprite_holographic`.
3. Select a layer in Layers and drag its sliders in Layer settings. Press Randomize to reroll every slider.
4. Export, then assign `<name>_material.tres` to the node's Material. Or save the stack, select nodes in the scene and click Apply to write the material beside the shader and assign it.

Build from empty:
1. Pick Create Empty Stack.
2. Add `generative/fbm` (fractal noise). Set its scale to `4`.
3. Add `color/gradient_map`. In Inputs, set its field to the fbm layer. Pick two colors.
4. In Final output, set Output color to the gradient_map layer and Transparency to Opaque.
5. Export.

An exported shader works on any `CanvasItem`, including a `Sprite2D` that displays a `SubViewport`. Below, a `GPUParticles2D` vortex renders soft white particles into a `SubViewport` (left). A stack adapted from the `metaball_portal` recipe (last tile in the gallery above) merges them into one shape with a colored rim (right). Scene and stack: `sandbox/vortex/`.

![Left: soft white GPUParticles2D blobs orbiting. Right: the same particles through the portal shader, merged into a black shape with a red and blue rim and white specks](docs/media/vortex_portal.gif)

Panel, picker, coordinate spaces, export, Apply, exposed names: `docs/USAGE.md`. Writing a new library entry, step by step: `docs/TUTORIAL_CELL_BORDERS.md`.

## Configuration
| Key | Type | Default | Effect |
|---|---|---|---|
| `goshade_turbo/recipes_dir` | String | `res://goshade_recipes/` | folder listed as the second recipe category and target of Save as Recipe |

## Library
68 functions in six folders:
- `generative`: noise, gradients, stripes, checker, voronoi and cell patterns, clock.
- `sdf`: shapes as distance fields (circle, box, star, polygon, ring, line) and ways to combine them.
- `fieldops`: math on fields (remap, smoothstep, step, invert, ease, min, max, mix).
- `color`: fill, gradient map, ramp texture, palette, blend modes, hue, saturation, posterize.
- `source`: the node's own texture, the screen behind it, or a chosen image.
- `filter`: blur, pixelate, dither, disintegrate, outline, chromatic split, slope light of a source or a generated layer.

Kind signatures and math sources for each: `docs/LIBRARY.md`.

## Tests
Commands, setup, and GPU requirements: `docs/TESTING.md`.

## Attribution
- Logo: Zen Dots, SIL Open Font License 1.1, `sandbox/logo/fonts/`. Rendered through the plugin's export, `sandbox/logo/`.
- David Hoskins, Hash without Sine (MIT), used in `generative/hash` and `filter/disintegrate`. Every other function cites its source in `docs/LIBRARY.md`.
- `clouds` recipe: layer structure (1D noise mask, 2D noise, worley edge, threshold, slope shading) follows the cloud shader breakdown image by yolwoocle.
- AI use: the code, tests and docs were written by AI coding agents, Anthropic Claude and OpenAI Codex. Exceptions, written by hand: `fieldops/ease`, `fieldops/ratchet`, `generative/cell_borders_round_varied`, `generative/cell_borders_edge_warp`.

## License
MIT. See `LICENSE`. Design and build history: `docs/dev/`.
