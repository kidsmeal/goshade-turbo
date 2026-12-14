# Video 1: holo trading card

Short-form vertical video, 9:16, 13.8 s. Files in `sandbox/video/holo_card/`.

## Shots

| # | Length | Content | Source |
|---|--------|---------|--------|
| 1 | 1.0 s | Chaos: recipes opened and randomized in the panel; a new random zoom on the Preview every 2 frames, slight push-in, shake on the cut frame | `editor_driver.gd`, `chaos/` |
| 2 | 2.2 s | Card tilts, foil shine slides across it. Text: `Holo card shader in Godot` | `holo_card_loop.tscn` |
| 3 | 4.6 s | The 6-layer build at 2x. Split screen: Preview on top, a camera on the bottom half following the control in use (`focus.json`); result moments show the Preview full screen; punch-in and shake on every new action. Text on the seam: `6 layers`, `no shader code` | `editor_driver.gd`, `build/` |
| 4 | 3.6 s | Finale: three plain cards slam up into a fan, turn holo one by one (flash, punch, glare sweep), tilt, then the camera dives into the middle card and whites out. Text from `0.42 s`: `Works on` / `any sprite` | `card_finale.tscn` |
| 5 | 2.4 s | End card: flash, the GT logo slams in with the holo shader on it, `GoShade Turbo`, `free Godot plugin`, `link in bio` pop in; glare and pulse run to the last frame | `end_card.tscn` |

Total `13.8 s`. Output: 1080x1920, 30 fps, H.264, silent AAC track.

## Cut

```bash
python sandbox/video/holo_card/make_card.py
godot --path . --rendering-driver opengl3 -s res://sandbox/video/record_frames.gd -- res://sandbox/video/holo_card/holo_card_loop.tscn <frames>/hook
godot --path . --rendering-driver opengl3 -s res://sandbox/video/record_frames.gd -- res://sandbox/video/holo_card/card_finale.tscn <frames>/finale
godot --path . --rendering-driver opengl3 -s res://sandbox/video/record_frames.gd -- res://sandbox/video/holo_card/end_card.tscn <frames>/end
python sandbox/video/holo_card/record_editor.py <editor>
python sandbox/video/holo_card/assemble.py --frames <frames> --editor <editor> --out video_01.mp4
```

`record_editor.py` opens a real editor window on screen for about a minute. It runs a throwaway project copy with its own `APPDATA`, so the user's editor settings and layout are untouched.

## Files

- `make_card.py`: writes `card.png` (Fire Dancer), `card_left.png` (Ice Wizard), `card_right.png` (Nature's Final Sting), each 60x84, and `card_x5.png` (300x420, nearest-neighbor). Heroes are frame 0 of Time Elements characters by finalbossblues, read from `capsulecastle/art/characters/newheroes/`. The four PNGs are gitignored: the sprites may not be redistributed.
- `holo_card_stack.tres`: the 6-layer stack the steps below produce.
- `export_holo.gd`: exports the stack to `holo_card.gdshader`.
- `holo_card_loop.gd/.tscn`: shot 2. The shaded card renders into a 600x840 `SubViewport`, shown on a `Sprite3D` that tilts in front of a perspective `Camera3D`. The script drives `l1_offset` and `l3_offset` by the yaw.
- `card_finale.gd/.tscn`: shot 4, one `SubViewport` per card, built in `_ready`.
- `end_card.gd/.tscn`: shot 5, 2D at 1080x1920; `gt_logo.png` is the GT icon rendered at 2048 from `sandbox/logo/logo_icon.tscn`.
- `editor_driver.gd`: drives the panel in a real editor session through its own Add button, picker, input buttons, Up button, link button and slider rows; saves the main screen per frame.
- `record_editor.py`: builds the project copy, runs the editor with `editor_driver.gd`, writes `chaos/`, `build/` and `layout.json`.
- `assemble.py`: restacks the editor frames, draws the overlays and end card, cuts the five segments into one mp4.
- `check_walkthrough.gd`: replays the steps below through `GSTUndo` and compares the render to `holo_card_stack.tres`. Last run: `WALKTHROUGH PASS`, worst channel diff `0`.

## Build steps (shot 3)

`editor_driver.gd` performs these steps. Up moves the selected layer toward the top of the list (`GSTStackList._move_selected(1)`).

Setup, before recording:

1. Open the GoShade Turbo main screen tab.
2. Create Empty Stack.
3. Preview > Image... > `sandbox/video/holo_card/card_x5.png`.

Part 1, the 4-layer holo:

1. Add > source > `texture`.
2. Add > generative > `stripes`. Position and movement: Scale `3, 3`, Rotation `-0.6`.
3. Add > color > `palette`. Palette position wires to the stripes layer automatically.
4. Add > color > `screen`. Screen color wires to the palette automatically.
5. Base color > Existing layers > the `texture` layer.
6. Screen strength `0.6`. The card shows rainbow foil here.
7. Select the stripes layer and drag Rotation and Position X. The bands turn and slide.

Part 2, the glare band and the slider link:

1. Add > generative > `stripes`. Scale `0.8, 0.8`, Rotation `-0.6`.
2. Add > fieldops > `smoothstep`. Value to threshold wires to the new stripes automatically. Lower edge `0.7`, Upper edge `1.0`.
3. Select the `screen` layer and press Up twice. It becomes the top layer.
4. Final output > Output color > the `screen` layer.
5. Screen strength: Link > the `smoothstep` layer. Set the amount to `0.73`, then the base slider to `0.485`.
6. Select the glare `stripes` layer and drag Position X. The glare band slides across the card.

## Caption draft

`Holo card shader in Godot, built from 6 layers in a list. No shader code. GoShade Turbo is free, link in bio. Characters: Time Elements by finalbossblues.`

## Asset licenses

- Time Elements characters (finalbossblues): the FAQ allows any commercial project without redistributing the sprites. Videos only; keep them out of recipe pack tiles and itch images.
- Minifantasy (Krishna Palacio): allowed in an audio-visual digital project; credit Krishna Palacio and send the artist the link. Not used in video 1.
- unTied Games / superpixel (Will Tice): licensed only as part of a game or application product; game making tools are excluded without a waiver from `contact@untiedgames.com`. Not used in GoShade Turbo media.
