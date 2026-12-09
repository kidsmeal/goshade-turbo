# Store launch (v0.2.0)

Distribution plan for GoShade Turbo 0.2.0. Owner decisions (2026-12-08): plugin stays free and MIT everywhere; itch page is pay-what-you-want; paid extras are recipe packs; short videos point to the free plugin.

## Status

- [x] v0.2.0 released, commit `6632419eabf39b82329a79a2299e4e397e85687b`, zip `goshade_turbo-0.2.0.zip`.
- [ ] Godot Asset Library listing (user, form below).
- [ ] Godot Asset Store upload (user, zip upload, free only during beta).
- [ ] itch.io plugin page (user, pay-what-you-want).
- [ ] itch.io recipe pack page (user builds the recipes in the editor first).
- [ ] 5 short videos (user records).

## Platform facts (fetched 2026-12-08)

- Asset Library: deprecated, going read-only; free open-source assets only; manual review "may take up to a few days". Source: docs.godotengine.org, Submitting to the Asset Library.
- Asset Store: beta, free assets only ("Not currently, however that is planned"); zip upload; donate-link field; icon must be 16:9; AI-generated content allowed if disclosed. Sources: store.godotengine.org `/help/`, `/guidelines/`, `/roadmap/`.
- Asset Library listings do not migrate to the Store; upload separately.

## Media

- Store icon, 16:9: `docs/media/store/thumbnail_16x9.png`, 1280x720. Logo plus 8 recipe tiles (`flame`, `sprite_holographic`, `hologram`, `metaball_portal`, `fire`, `sprite_oil_slick`, `dissolve`, `water`), each rendered by the plugin at `TIME = 2.0` (`docs/media/recipes/`).
- Library icon, square: `sandbox/logo/goshade_turbo_icon.png`, 256x256.
- Previews (raw URLs pinned to the release commit, each verified `200`):
  - `https://raw.githubusercontent.com/kidsmeal/goshade-turbo/6632419eabf39b82329a79a2299e4e397e85687b/docs/media/tune_flame.gif`
  - `https://raw.githubusercontent.com/kidsmeal/goshade-turbo/6632419eabf39b82329a79a2299e4e397e85687b/docs/media/preview_recipes.png`
  - `https://raw.githubusercontent.com/kidsmeal/goshade-turbo/6632419eabf39b82329a79a2299e4e397e85687b/docs/media/vortex_portal.gif`

## Asset Library form

| Field | Value |
|---|---|
| Asset name | `GoShade Turbo` |
| Category | `Shaders` if listed, else `Tools` (category list unverified) |
| Godot version | `4.4` |
| Version | `0.2.0` |
| Repository host | GitHub |
| Repository URL | `https://github.com/kidsmeal/goshade-turbo` |
| Issues URL | empty (same repo) |
| Download Commit | `6632419eabf39b82329a79a2299e4e397e85687b` |
| Icon URL | `https://raw.githubusercontent.com/kidsmeal/goshade-turbo/6632419eabf39b82329a79a2299e4e397e85687b/sandbox/logo/goshade_turbo_icon.png` |
| License | MIT |
| Previews | the three URLs under Media |

Description (plain text, the form takes no Markdown):

```
GoShade Turbo is a Godot editor plugin for 2D shaders on sprites, UI and any other CanvasItem. You build an effect as an ordered list of layers, tune sliders against a live preview, and export a plain .gdshader file.

It ships 13 recipes and 62 functions: noise, gradients, shapes, field math, color blends, texture, image and screen sources, and filters. Layers connect through dropdowns, and every edit goes through the editor's undo history. The exported file carries the whole stack in a header comment, so it reopens as editable layers.

Layers can be duplicated, renamed or bypassed from the Layer menu or a right-click. A float or int parameter can be linked to a layer below it, so noise can drive a slider. Your own recipes save to a folder that lists beside the bundled ones.

Requires Godot 4.4 or later. Tested on 4.4, 4.6 and 4.7.

The code, tests and docs were written by AI coding agents (Anthropic Claude, OpenAI Codex). The repository README lists the hand-written exceptions.
```

## Asset Store upload

- File: the release zip. Root is `addons/goshade_turbo/`; `LICENSE` and `README.md` sit inside it. The zip holds no `.gitignore`, `.gitattributes` or `.github` (built by `git archive` with `export-ignore`).
- Name: `GoShade Turbo`.
- Summary: `Build 2D canvas_item shaders as a list of layers with a live preview, and export a plain .gdshader.`
- Description: the Asset Library description above.
- Tags: `shader`, `2d`, `vfx`, `editor-plugin`, `canvas-item`. No tag repeats the asset name.
- Icon/thumbnail: `docs/media/store/thumbnail_16x9.png`.
- Donate link: the itch page URL, once it exists.
- AI disclosure: same sentence as the description's last paragraph.

## itch.io plugin page

- Kind: Tool. Price: pay what you want, minimum `$0`, suggested `$4` (owner decision pending).
- File: `goshade_turbo-0.2.0.zip`, same as GitHub.
- Short description: `Godot 4.4+ editor plugin: build 2D shaders as a layer list, export plain .gdshader files.`
- Body: the Asset Library description, plus links to the GitHub repo, the Asset Library listing and the Asset Store listing.
- Media: `docs/media/store/thumbnail_16x9.png` as cover, the three previews as screenshots.
- AI disclosure: fill itch's disclosure if the form asks (field existence unverified); code, tests and docs were written by AI agents.

## itch.io page theme

Every upload is in `docs/media/itch/`, numbered in page order. Rendered by `python sandbox/itch/make_itch_page.py`, which also copies in the cover and the two gifs. Layout follows the Capsule Font page: patterned background, banner, cards in the body, screenshots hidden.

- `00_cover_630x500.png`: cover image.
- `01_bg_tile.png`: background image, tiled, no stretch. Background color `#141418`.
- `02_header.png`: banner, 960x180, transparent, centered.
- Body container `#1c1c21` (the card color). Text `#e8e8ee`. Links and buttons `#3c9ca2`.
- Screenshots hidden. The body column is then 920 wide, the card width.
- Body: `03` to `11` in order, one paragraph, shift+enter between images so itch adds no gaps.
- `12_cards_stacked.png`: all seven cards as one image (920x3496), for a body without the gifs.
- `05_tune_flame.gif` is 3,067,765 bytes. A community guide lists a 3 MB image limit (unverified). Drop it if itch refuses it.

## Recipe pack

Paid extra on its own itch page, `$5` fixed (owner decision pending). Installs by copying the `.tres` files into `goshade_turbo/recipes_dir` (default `res://goshade_recipes/`); they then list under the user recipes heading.

Candidates, game effects the bundled 13 do not cover. Each lists the functions it needs; all exist in the library today. Buildability per candidate is unverified until built in the editor and passed through `tests/run_render_checks.gd`.

| Recipe | Effect | Functions |
|---|---|---|
| `hit_flash` | sprite flashes white, amount set from game code | `source/texture`, `color/fill`, `color/mix` |
| `damage_tint` | red multiply over the sprite | `source/texture`, `color/fill`, `color/multiply` |
| `freeze` | blue tint with ice cell edges and an outline | `source/texture`, `color/hue_shift`, `generative/cellular_edges`, `color/screen`, `filter/outline` |
| `petrify` | gray stone with cracks | `source/texture`, `color/saturation`, `generative/cell_borders`, `color/multiply` |
| `burn_away` | dissolve with a glowing orange edge band | `source/texture`, `generative/fbm`, `fieldops/smoothstep`, `color/gradient_map`, `fieldops/alpha` |
| `teleport_beam` | vertical scrolling stripes fading the sprite out | `generative/stripes`, `generative/linear_gradient`, `fieldops/multiply`, `color/mix` |
| `shield_bubble` | ring with noise shimmer over the sprite | `sdf/ring`, `generative/snoise`, `color/screen` |
| `crt_screen` | scanlines, color split and pixelation on the screen behind a UI node | `source/screen`, `filter/chromatic_split`, `filter/pixelate`, `generative/stripes`, `color/multiply` |
| `rarity_glow` | outline glow, color set per item tier | `source/texture`, `filter/outline`, `filter/box_blur`, `color/fill`, `color/add` |
| `silhouette` | flat single-color shape behind walls | `source/texture`, `color/fill`, `fieldops/alpha` |

## Short videos

Format: vertical 9:16, 30 to 45 s, no voice needed. Hook in the first 2 s is the finished effect on a game sprite; middle is the stack build in the panel, sped up; end is the `.gdshader` on a `Sprite2D` and the line `free, link in bio`. Post to TikTok, YouTube Shorts and Reels.

Vertical framing: narrow the Godot window until Layers and Layer settings switch to tabs (the panel measures its own breakpoint, `_measure_tab_breakpoint()` in `gst_main_panel.gd`), so the preview and one column fit a 9:16 crop.

| # | Recipe | Shot | Existing media |
|---|---|---|---|
| 1 | `flame` | torch flame from an empty stack, then drag the corner radius slider | `docs/media/tune_flame.gif` (reference for timing) |
| 2 | `dissolve` | enemy death: sprite eaten by noise, edge sharpened with `smoothstep` | none |
| 3 | `outline` | hover outline on a sprite, color picked live | none |
| 4 | `metaball_portal` | `GPUParticles2D` blobs merged into a portal | `docs/media/vortex_portal.gif`, scene `sandbox/vortex/` |
| 5 | `hologram` | sci-fi item card: scanlines plus a param link from noise driving flicker (0.2 feature) | none |

Measure after 6 weeks: followers, GitHub release downloads (`gh release view v0.2.0 --json assets`), itch downloads and tips, Asset Library and Store install counts if shown.
