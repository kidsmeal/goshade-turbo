# GoShade Turbo

Godot editor plugin for 2D shaders on sprites, UI and any other `CanvasItem`, built without a node graph or shader code. Stack layers in a list, tune sliders against a live preview, export a plain `.gdshader` with a material, or apply it to a node.

## What it does
- Starts an effect from an empty stack or from one of 16 bundled recipes in `recipes/`. Every layer stays editable.
- Builds an effect as an ordered list of layers. Each layer is one function: a noise, a shape, a gradient, a blend, a filter.
- Connects layers through dropdowns. An input lists the layers below it; field and color mismatches convert automatically.
- Updates a live preview on a sprite, a text label or a full rect while you drag sliders.
- Randomize rerolls every layer's sliders within their ranges.
- Exports a `.gdshader` and a `<name>_material.tres`. A one-line header comment carries the whole stack, so opening the file restores the layers.
- Applies the exported material to the selected nodes with Apply, as one scene undo action.
- Gives a param a name game code can read with Expose, in place of `l<id>_<function>_<param>`.
- Routes every edit through the editor's undo history.
- Duplicates, renames or bypasses any layer from the Layer menu beside Layer settings, or from a right-click on the layer's row.
- Takes a texture param on an entry like `source/image`, assigned through the native `Texture2D` field.
- Links a float or int param to a layer below it, with a base slider and an amount slider.
- Lists a user recipes folder beside the bundled one and saves the open stack into it.
- Marks a selected layer's dependencies and dependents in the stack list.

## Requirements
- Godot `>= 4.4`. Tested on `4.4`, `4.6`, `4.7`.

## Install
Project Settings > Plugins > GoShade Turbo > Enable.

## Usage
Every layer outputs one of two types:
- `field`: one number per pixel, usually `0` to `1`. Noise, gradients and shapes are fields.
- `color`: an RGBA color per pixel. Fills, color ramps, blends and the sprite's own texture are colors.

1. Open the GoShade Turbo tab next to 2D, 3D and Script.
2. Recipes > pick one, or Create Empty Stack and Add layers.
3. Select a layer in Layers and drag its sliders in Layer settings.
4. In Final output, pick the Output color layer and the Transparency.
5. Export, then assign `<name>_material.tres` to the node's Material. Or save the stack, select nodes in the scene and click Apply to write the material beside the shader and assign it.

Panel, picker, coordinate spaces, export, Apply, exposed names: https://github.com/kidsmeal/goshade-turbo/blob/main/docs/USAGE.md

## Configuration
| Key | Type | Default | Effect |
|---|---|---|---|
| `goshade_turbo/recipes_dir` | String | `res://goshade_recipes/` | folder listed as the second recipe category and target of Save as Recipe |

## Library
68 functions: noise and patterns, shapes, math on fields, color and blends, texture, image and screen sources, filters. Kind signatures and math sources: https://github.com/kidsmeal/goshade-turbo/blob/main/docs/LIBRARY.md

## Attribution
- David Hoskins, Hash without Sine (MIT), used in `generative/hash` and `filter/disintegrate`. Every other function cites its source in `docs/LIBRARY.md` in the repository.
- `clouds` recipe: layer structure (1D noise mask, 2D noise, worley edge, threshold, slope shading) follows the cloud shader breakdown image by yolwoocle.
- AI use: the code, tests and docs were written by AI coding agents, Anthropic Claude and OpenAI Codex. Exceptions, written by hand: `fieldops/ease`, `fieldops/ratchet`, `generative/cell_borders_round_varied`, `generative/cell_borders_edge_warp`.

## License
MIT. See `LICENSE.txt` in this folder.
