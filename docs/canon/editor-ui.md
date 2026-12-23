# Editor UI

## Layout
- The panel is a main screen tab next to 2D, 3D and Script. (`DESIGN.md d13`)
- Editing area beside preview, default `60%` / `40%`, draggable divider. (`EDITOR_UI d8`)
- Editing area: Layers beside Layer settings. Inputs, parameters and Position and movement are separate sections. (`EDITOR_UI d9`)
- Final output sits beneath the preview and does not scroll with layers. (`EDITOR_UI d13`)
- Below measured minimum widths, Layers and Layer settings become tabs; the preview keeps its allocation. (`EDITOR_UI d22`)
- Layout state lives in editor-only project metadata, never in the stack, header, export or undo. (`EDITOR_UI d21`)
- One flat ordered layer list; long lists scroll on their own. Selection and scroll restore by stable id. (`EDITOR_UI d10`, `d23`)

## Labels
- Section names: Layers, Layer settings, Preview, Final output. (`EDITOR_UI d15`)
- Coord labels: `offset` is Position, `rotation` is Rotation, `scroll` is Movement speed, warp rows are horizontal and vertical distortion inputs. (`EDITOR_UI d30`)
- Alpha is Transparency: `none` is Opaque, `texture` is Texture transparency, `color_alpha` is Output layer transparency, a field is that layer's grayscale value. (`EDITOR_UI d28`)
- UI labels never rename serialized keys or exported uniforms. (`EDITOR_UI` Scope, `d30`)
- Library function names stay unchanged and visible. (`EDITOR_UI d15`, `DESIGN.md d19`)
- User-facing messages carry no design-doc ids. (`90d59dd`)
- Conversion labels stay visible without hover: `field -> color: grayscale`, `color -> field: luminance`. (`EDITOR_UI d5`)

## Property editors
- Parameters use native editors from `EditorInspector.instantiate_property_editor`. No custom slider widgets. (`EDITOR_UI d30`, `SHADER_TABS d7`)
- Native rows bind through `set_object_and_property`; no Godot editor internals are patched. (`SHADER_TABS d7`)
- Ineffective controls are read-only with the reason shown below them. (`EDITOR_UI d33`)
- Raw `id`, `entry`, `kind_out`, `slots`, `params`, `coord`, `unit`, `exposed`, `animation` stay off the editing surface. (`EDITOR_UI d30`, `V0_3 d38`)
- Fit offers Off, Auto and Manual beside Coord space. Manual exposes a normalized rectangle; non-`uv` spaces make the controls read-only and show the reason. (`GSTFitControls`)
- Preview can use the selected sprite's configured frames for Auto bounds. Missing, empty or unsupported inputs use identity and report the reason. (`GSTMainPanel._sync_preview_fit`)

## Exposed row
- A `float`, `int`, `color` or `vec3` param row has an `Expose` toggle on the slider line, after `Link`. `color` and `vec3` rows have no `Link`. Texture params have neither. (`V0_3 d43`, plan B6, `GSTInspectorColumn._add_expose_controls`)
- Toggle tooltip: ``Uniform: `<current uniform>`. Give it a name game code can read.`` (plan B6)
- Toggle on: a `Name` line opens under the slider, prefilled with `<function>_<param>` in snake case (a `gst_` function prefix dropped), then `_2`, `_3`, ... until a name is accepted; one undo action. Toggle off removes the `exposed` entry and the line; one undo action. (plan B6, `GSTStackOps.suggest_exposed_name`)
- The name commits on Enter or focus exit as one undo action. Esc restores the stored name. An empty or unchanged text commits nothing. (plan B6)
- A refused name stays typed, its reason shows below the field in the refusal label style, and the stored name and history do not change. (plan B6, `EDITOR_UI d6`)
- A linked exposed param's amount slider tooltip names `<exposed>_amount`. (plan B6)
- Refusal strings name the text and the rule; the rules are in `codegen.md` Exposed names. (plan B6, `GSTStackOps._exposed_refusal`)

## Animation
- `Animate` follows `Expose` on bounded float and int rows. Opening `Animate by` is viewing state. Choosing a source installs its defaults. Off clears only the binding. Each configuration gesture is one document undo action. (`GSTAnimationControls`)
- Display the animated base before per-pixel links. Explain zero-span targets and disabled Reverse under Pulse. Warn when limits flatten motion. (`RECIPE_ANIMATION` Editor)
- `Interact` enables hover, drag and the rotation handle. Reset restores the transform. Interactive inputs and Manual sliders remain live during pause. (`GSTPreviewAnimation.update`)
- Pause, scrub and Resume control Clock at any speed, nonzero Movement speed, Time and idle together. Clock and scroll need no binding and leave the animated parameter count unchanged. (`GSTPreview.bind_animation`)
- Turning Interact off while paused keeps Pause, scrub and time visible until playback resumes. (`GSTPreview._on_interact`)
- Each document retains playback, Manual values and transform as viewing state. Rebinding writes retained seconds with `advance(0.0)` before the first draw. Removing the final timed source clears pause and resets seconds to `0`. (`GSTPreview.bind_animation`, `GSTPreviewAnimation.configure`)
- Preview and helper share `gst_animation_template.gd`. Sample the pointer in local space and the transformed rect center in viewport space. Movement uses center velocity. Clear history on target changes, reset and pause transitions. (`RECIPE_ANIMATION` Preview)

## Apply
- Toolbar order: `File`, `Save`, `Recipes`, `Randomize`, `Export...`, `Apply`. (plan B10)
- `Apply` exports when needed, then sets the material on every selected `CanvasItem` of the edited scene. Selection comes from `EditorInterface.get_selection()`; other nodes are skipped without a message. (`V0_3 d42`, `GSTApply.assign`)
- The assignment is one action on `EditorInterface.get_editor_undo_redo()`. It never touches the document's `UndoRedo`. (`V0_3 d42`, `GSTApply.assign`)
- The first Apply on a document with no export path opens the Export dialog and stores the chosen path. Any successful `Export...` stores it too. The path lives on `GSTDocument`, for the session only, never in the stack, header or `.tres`. (`V0_3 d42`, plan B8, `GSTDocument.export_path`)
- A later Apply re-exports to the stored path when the file text differs from a fresh codegen, the material file is missing, or a texture param holds a texture with no file of its own (`GSTApply.has_unsaved_texture`). Otherwise it assigns the existing material. A differing body or older export asks before overwriting, as `Export...` does. (`V0_3 d42`, `GSTMainPanel._on_apply_pressed`)
- Disabled reasons, first match wins, shown as read-only text below the toolbar (`%ApplyStatus`) and as the button tooltip: `Apply: select a Sprite2D, Control or other CanvasItem in the scene.`; `Apply: save the stack first.` (never saved to a `.tres`; unsaved edits do not count, plan B9); `Apply: local coord space needs a per-node rect size, which a shared material cannot hold.`; `Apply: close the picker first.` (plan B10, `GSTApply.refusal_reason`)
- After an Apply the line reads `Applied <material file> to <n> nodes.`, with the file name and the count of assigned nodes. Any later selection, document, structural stack change (`stack_changed`), save or picker change clears it. A slider or native property edit leaves it. (plan B10, `GSTMainPanel._refresh_apply_state`)
- `%ApplyStatus` uses `clip_text` with an ellipsis. Below about `600 px` of panel width the `local` reason is cut off and the label tooltip carries the full text. (`gst_main_panel.tscn`)
- State refreshes on `EditorSelection.selection_changed`, document switch, structural stack change (`stack_changed`), coord space change, save and picker open or close. The selection connection is released when the panel leaves the tree. (`GSTMainPanel._refresh_apply_state`)

## Pickers
- An open picker fills the editing area; the preview stays visible and rendering. (`EDITOR_UI d1`, `d12`)
- Search covers function name and description, case-insensitive. (`EDITOR_UI d20`)
- Click or Enter applies and closes. No Apply step. Escape cancels and restores focus. (`EDITOR_UI d4`, `d25`)
- A picker captures an immutable destination and revalidates it before mutating. A stale destination mutates nothing and registers no undo. (`EDITOR_UI d11`)
- While a picker is open, mutating toolbar commands are disabled, `Apply` included. (`EDITOR_UI d11`, `GSTApply.refusal_reason`)
- Input pickers offer only legal choices: earlier layers, exact or convertible kinds, and for a filter input only passing choices. Existing-layer rows pass `GSTStackOps.validate_slot_assignment` (`gst_main_panel.gd:2547`). Library rows pass `validate_add_below` (`gst_main_panel.gd:2520`). Refused rows are hidden. (`EDITOR_UI d24`, `FIELD_TAPS s11`)

## Adding layers
- First layer: only entries with no inputs. Adding it assigns `output_color` in the same undo action. (`EDITOR_UI d17`, `d18`)
- Add Layer appends at the top, wires each input to the layer below where legal, assigns `output_color`, one undo action. (`EDITOR_UI d19`)
- Add new from an input picker inserts directly below the consumer, wires its inputs the same way, keeps the current output. (`EDITOR_UI d3`, `d19`)
- Warp inputs stay empty on add. (`EDITOR_UI d19`)

## Messages
- A refused edit shows its reason beside the initiating control and registers no undo action. (`EDITOR_UI d6`)
- Codegen errors show above the preview until a later codegen succeeds. (`EDITOR_UI d6`)
- After a failure, the last successful preview of the same stack stays, labelled Showing last successful preview. (`EDITOR_UI d29`)
- An empty stack shows No effect yet and is not a codegen failure. (`EDITOR_UI d29`)
- Export lists input uniforms and ranges. `Also write animation helper` defaults off per document session and appears only for interactive Export. Apply omits it. Confirmation stays with the initiating document. (`RECIPE_ANIMATION` Runtime and export)
- Success names the shader and material plus the helper if written. Report declined or stale scripts and retained backups. Read-only targets and existing backups block writes. (`GSTMainPanel._export_stack_to_path`, `GSTSafeWrite.preflight`)
- A stack Save with a missing texture path that fails shows `stack not saved to <path>, missing texture paths <paths> not written: <reason>` under `Save`. The previous file is byte-unchanged. (`V0_3_1 d49`, `V0_3_1 d51`, `GSTStackIO.save`)
- File-operation messages are kept per document and re-shown on tab activation. (`SHADER_TABS d8`, `EDITOR_UI d6` supersede note)

## Undo
- Each shader document owns one Godot `UndoRedo`. Every stack edit, native property edits included, registers there. (`DESIGN.md d20`, `SHADER_TABS d6`)
- Godot scene history stays separate and is never cleared or rewritten. Apply adds one action to it and nothing else does. (`SHADER_TABS d6`, `V0_3 d42`)
- Structural mutations go through `GSTUndo`, never direct `GSTStack` writes. (`PLAN.md cross-cutting`)
- Compound adds are one action. (`EDITOR_UI d7`)
- One native slider gesture is one undo action; repeated gestures stay separate. (`SHADER_TABS d7`)
- A pending native edit finishes before rebind, save or undo. (`SHADER_TABS d7`)
- Outside undo: selection, layer preview, preview image and preset, picker state, start surface, layout, tab open and close, the stored export path. (`EDITOR_UI d7`, `SHADER_TABS d9`, `V0_3 d42`)

## Documents and tabs
- A document is identified by a stable session id, never tab index or filename. Session ids are never exported. (`SHADER_TABS d3`)
- Save, Save As and Export act on the initiating document. (`SHADER_TABS d8`)
- Save As onto a path owned by another open document is refused. (`SHADER_TABS d8`)
- Closing a dirty document offers Save, Discard, Cancel. (`SHADER_TABS d9`)
- Switching tabs performs no undo action and cancels an open picker. (`SHADER_TABS d5`)

## Preview
- Preview targets: sprite, text, full rect. Switching swaps the preview node only. (`DESIGN.md d11`)
- The text preset suggests `screen_uv` while space is `uv`. (`DESIGN.md d11`)
- Preview this layer lives in the layer menu, is viewing state, and never changes output or export. (`EDITOR_UI d14`, `d26`)
- The preview draws a checkerboard behind transparent output. (`EDITOR_UI d32`)

## Randomize
- Enabled while a recipe is open. Sets slider params inside their ranges, leaves Position and movement unchanged, one undo reverts it. (`DESIGN.md d16`, `docs/USAGE.md` Recipes, `EDITOR_UI d27`)
