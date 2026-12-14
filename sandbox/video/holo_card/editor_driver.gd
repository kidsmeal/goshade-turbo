@tool
extends RefCounted

## Drives the GoShade Turbo panel in a real editor session and saves the
## editor's main screen as PNG frames for video 1. record_editor.py copies
## this file into a throwaway project copy as tests/gst_editor_smoke.gd,
## the script plugin.gd runs when GST_EDITOR_SMOKE is set. Frames go to
## $GST_VIDEO_OUT/chaos/ (recipes opened and randomized back to back) and
## $GST_VIDEO_OUT/build/ (the 6-layer holo build from
## docs/dev/VIDEO_01_HOLO_CARD.md, through the panel's own buttons, picker
## and slider rows). Every action is frame-stepped, so frame count is
## timeline length regardless of how long a capture takes. Each segment
## also writes focus.json: per frame, the rect (main screen coordinates) of
## the control being acted on and the action kind, for assemble.py's camera.

const CARD: String = "res://sandbox/video/holo_card/card_x5.png"
const CHAOS_RECIPES: Array[String] = [
	"flame", "sprite_holographic", "water", "hologram", "fire", "sprite_oil_slick",
	"metaball_portal", "glow", "sprite_opal", "dissolve", "outline", "sprite_foil",
]
const SPRITE_RECIPES: Array[String] = ["sprite_holographic", "sprite_oil_slick", "sprite_opal", "sprite_foil", "outline", "glow", "dissolve"]

var _plugin: EditorPlugin
var _panel: GSTMainPanel
var _out_dir: String = ""
var _frame: int = 0
var _focus: Dictionary = {}
var _focus_log: Array = []


func run(plugin: EditorPlugin) -> void:
	_plugin = plugin
	await _settle(10)
	var screen: Rect2i = DisplayServer.screen_get_usable_rect()
	var size: Vector2i = Vector2i(mini(1500, screen.size.x), mini(1250, screen.size.y))
	DisplayServer.window_set_size(size)
	DisplayServer.window_set_position(screen.position + (screen.size - size) / 2)
	EditorInterface.distraction_free_mode = true
	await _settle(10)
	EditorInterface.set_main_screen_editor("GoShade Turbo")
	await _settle(30)
	_panel = plugin.get_panel() as GSTMainPanel
	if _panel != null and not _panel.is_visible_in_tree():
		print("VIDEO FAIL GoShade Turbo main screen not visible")
		plugin.get_tree().quit(1)
		return
	var out: String = OS.get_environment("GST_VIDEO_OUT")
	if _panel == null or out.is_empty():
		print("VIDEO FAIL panel=%s out='%s'" % [_panel != null, out])
		plugin.get_tree().quit(1)
		return
	await _write_layout(out.path_join("layout.json"))
	await _chaos(out.path_join("chaos"))
	await _build(out.path_join("build"))
	print("VIDEO PASS")
	plugin.get_tree().quit(0)


func _chaos(dir: String) -> void:
	_begin(dir)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 7
	for name: String in CHAOS_RECIPES:
		await _panel.open_recipe(name)
		if name in SPRITE_RECIPES:
			await _set_preview_image(CARD)
		# The preview shader compiles a few frames after the stack loads.
		await _settle(8)
		_set_focus(_panel.get_preview(), "chaos")
		await _shoot(2)
		for i: int in range(rng.randi_range(1, 2)):
			_set_focus(_panel.get_randomize_button(), "chaos_click")
			_panel.get_randomize_button().pressed.emit()
			await _settle(4)
			await _shoot(2)
	_write_focus()


func _build(dir: String) -> void:
	_begin(dir)
	_panel.get_create_empty_button().pressed.emit()
	await _settle(2)
	_panel.get_picker().cancelled.emit()
	await _set_preview_image(CARD)
	await _settle(3)
	_set_focus(_panel.get_preview(), "result")
	await _shoot(8)
	var texture: GSTLayer = await _add("source/texture")
	var bands: GSTLayer = await _add("generative/stripes")
	await _drag_coord(&"scale", Vector2.ONE, Vector2(3.0, 3.0), 8)
	await _drag_coord(&"rotation", 0.0, -0.6, 8)
	var rainbow: GSTLayer = await _add("color/palette")
	var foil: GSTLayer = await _add("color/screen")
	await _pick_input(foil, "a", String(texture.id))
	await _drag_param(foil, &"t", 1.0, 0.6, 8)
	await _select(bands)
	await _drag_coord(&"rotation", -0.6, -1.2, 10)
	await _drag_coord(&"rotation", -1.2, -0.6, 10)
	await _drag_coord(&"offset", Vector2.ZERO, Vector2(0.6, 0.0), 12)
	await _drag_coord(&"offset", Vector2(0.6, 0.0), Vector2.ZERO, 8)
	var glare: GSTLayer = await _add("generative/stripes")
	await _drag_coord(&"scale", Vector2.ONE, Vector2(0.8, 0.8), 6)
	await _drag_coord(&"rotation", 0.0, -0.6, 6)
	var band: GSTLayer = await _add("fieldops/smoothstep")
	await _drag_param(band, &"edge0", 0.0, 0.7, 6)
	await _select(foil)
	for i: int in range(2):
		_set_focus(_panel.get_stack_list()._up_button, "click")
		await _shoot(2)
		_panel.get_stack_list()._on_up_pressed()
		await _settle(2)
		_set_focus(_panel.get_stack_list()._list, "list")
		await _shoot(3)
	_set_focus(_panel.get_output_block()._color_button, "click")
	await _shoot(2)
	_panel.get_output_block()._on_color_pressed()
	await _settle(2)
	_set_focus(_panel.get_picker(), "picker")
	await _shoot(4)
	_panel.get_picker().activate_value(String(foil.id))
	await _settle(2)
	_set_focus(_panel.get_preview(), "result")
	await _shoot(4)
	await _select(foil)
	_set_focus(_panel.get_inspector_column().get_link_button("t"), "click")
	await _shoot(2)
	_panel.get_inspector_column().get_link_button("t").pressed.emit()
	await _settle(2)
	_set_focus(_panel.get_picker(), "picker")
	await _shoot(4)
	_panel.get_picker().activate_value(String(band.id))
	await _settle(2)
	_set_focus(_panel.get_inspector_column().get_link_amount_property("t"), "click")
	await _shoot(4)
	await _drag_link_amount("t", 1.0, 0.73, 6)
	await _drag_param(foil, &"t", 0.6, 0.485, 6)
	await _select(glare)
	await _drag_coord(&"offset", Vector2.ZERO, Vector2(-0.8, 0.0), 12)
	await _drag_coord(&"offset", Vector2(-0.8, 0.0), Vector2(0.6, 0.0), 18)
	await _drag_coord(&"offset", Vector2(0.6, 0.0), Vector2(-0.35, 0.0), 12)
	_set_focus(_panel.get_preview(), "result")
	await _shoot(15)
	_write_focus()
	if rainbow == null or _panel.get_stack().layers.size() != 6:
		print("VIDEO FAIL build ended with %d layers" % _panel.get_stack().layers.size())


## Add button, picker shown, entry chosen: the panel's own add path.
func _add(entry_id: String) -> GSTLayer:
	_set_focus(_panel.get_stack_list()._add_button, "click")
	await _shoot(2)
	_panel.get_stack_list()._on_add_pressed()
	await _settle(2)
	_set_focus(_panel.get_picker(), "picker")
	await _shoot(4)
	_panel.get_picker().activate_value(entry_id)
	await _settle(2)
	_set_focus(_panel.get_stack_list()._list, "list")
	await _shoot(5)
	var layers: Array = _panel.get_stack().layers
	return layers[-1] if not layers.is_empty() else null


func _pick_input(layer: GSTLayer, slot: String, target_id: String) -> void:
	await _select(layer)
	var button: Button = _panel.get_inspector_column().get_input_button(slot)
	_set_focus(button, "click")
	await _shoot(2)
	button.pressed.emit()
	await _settle(2)
	_set_focus(_panel.get_picker(), "picker")
	await _shoot(4)
	_panel.get_picker().activate_value(target_id)
	await _settle(2)
	_set_focus(_panel.get_preview(), "result")
	await _shoot(4)


func _select(layer: GSTLayer) -> void:
	_panel.get_stack_list().select_layer(layer.id)
	await _settle(2)
	_set_focus(_panel.get_stack_list()._list, "list")
	await _shoot(2)


func _drag_coord(property: StringName, from: Variant, to: Variant, frames: int) -> void:
	var row: EditorProperty = _panel.get_inspector_column().find_coord_editor_property(property)
	if row == null:
		print("VIDEO WARN no coord row %s" % property)
		return
	_set_focus(row, "drag")
	for i: int in range(1, frames + 1):
		row.emit_changed(property, lerp(from, to, float(i) / frames), &"", i < frames)
		await _settle(1)
		await _shoot(1)


func _drag_param(layer: GSTLayer, param: StringName, from: float, to: float, frames: int) -> void:
	var row: EditorProperty = _panel.get_inspector_column().find_editor_property(param, layer)
	if row == null:
		print("VIDEO WARN no param row %s" % param)
		return
	_set_focus(row, "drag")
	for i: int in range(1, frames + 1):
		row.emit_changed(param, lerpf(from, to, float(i) / frames), &"", i < frames)
		await _settle(1)
		await _shoot(1)


func _drag_link_amount(param: String, from: float, to: float, frames: int) -> void:
	var row: EditorProperty = _panel.get_inspector_column().get_link_amount_property(param)
	if row == null:
		print("VIDEO WARN no link amount row %s" % param)
		return
	_set_focus(row, "drag")
	for i: int in range(1, frames + 1):
		row.emit_changed(&"amount", lerpf(from, to, float(i) / frames), &"", i < frames)
		await _settle(1)
		await _shoot(1)


func _set_preview_image(path: String) -> void:
	_panel._on_image_button_pressed()
	_panel._file_dialog.hide()
	_panel._on_preview_image_selected(path)
	await _settle(1)


## Rects of the Preview column and of the Layers plus Layer settings
## columns, in main screen coordinates, for assemble.py's stacked layout.
func _write_layout(path: String) -> void:
	_panel.get_create_empty_button().pressed.emit()
	await _settle(2)
	_panel.get_picker().cancelled.emit()
	await _settle(4)
	var origin: Vector2 = EditorInterface.get_editor_main_screen().get_global_rect().position
	var preview: Rect2 = _panel.get_preview().get_global_rect()
	var controls: Rect2 = Rect2(origin, Vector2(preview.position.x - origin.x, EditorInterface.get_editor_main_screen().size.y))
	var layout: Dictionary = {
		"screen": DisplayServer.screen_get_size(),
		"main": EditorInterface.get_editor_main_screen().get_global_rect().size,
		"preview": [preview.position.x - origin.x, preview.position.y - origin.y, preview.size.x, preview.size.y],
		"controls": [controls.position.x - origin.x, controls.position.y - origin.y, controls.size.x, controls.size.y],
	}
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(layout, "  "))
	file.close()
	print("VIDEO layout %s" % JSON.stringify(layout))


func _begin(dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	_out_dir = dir
	_frame = 0
	_focus_log = []
	_focus = {}


## Marks `control` as the target of the frames shot next.
func _set_focus(control: Control, kind: String) -> void:
	if control == null:
		return
	var origin: Vector2 = EditorInterface.get_editor_main_screen().get_global_rect().position
	var rect: Rect2 = control.get_global_rect()
	# A control inside an embedded popup reports coordinates in that
	# popup's own viewport.
	var window: Window = control.get_window()
	if window != _plugin.get_tree().root:
		rect.position += Vector2(window.position)
	_focus = {"rect": [rect.position.x - origin.x, rect.position.y - origin.y, rect.size.x, rect.size.y], "kind": kind}


func _write_focus() -> void:
	var file: FileAccess = FileAccess.open(_out_dir.path_join("focus.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(_focus_log))
	file.close()


func _settle(frames: int) -> void:
	for i: int in range(frames):
		await _plugin.get_tree().process_frame


## Saves `frames` consecutive frames of the editor main screen.
func _shoot(frames: int) -> void:
	for i: int in range(frames):
		await _plugin.get_tree().process_frame
		var rect: Rect2i = Rect2i(EditorInterface.get_editor_main_screen().get_global_rect())
		var image: Image = _plugin.get_tree().root.get_texture().get_image()
		image.get_region(rect).save_png(_out_dir.path_join("f%04d.png" % _frame))
		_focus_log.append(_focus)
		_frame += 1
