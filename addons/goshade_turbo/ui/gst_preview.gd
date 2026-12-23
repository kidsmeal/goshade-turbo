@tool
class_name GSTPreview
extends Control

## Live preview column. Built in script rather than .tscn so every
## enum-valued property (SubViewport.render_target_update_mode,
## TextureRect.stretch_mode / expand_mode, BackBufferCopy.copy_mode) is set
## through its named constant instead of a .tscn ordinal.
##
## Tree: opaque checkerboard (outside the SubViewport, UI only), then a
## transparent SubViewportContainer using premultiplied-alpha blending. Inside
## the SubViewport: preview image, BackBufferCopy, a blend-disabled transparent
## clear, then the active preset target. Screen-source shaders sample the
## preview image; target transparency reveals the checkerboard without putting
## it in pixel readback.

## Fires when the active target node's rect size changes (window resize,
## splitter drag, set_preset). Can fire every frame during a drag, so
## GSTMainPanel connects it to GSTMaterialSync.write_rect_size, never a
## codegen pass.
signal target_rect_changed(size: Vector2)

const DEFAULT_SIZE: Vector2i = Vector2i(256, 256)
const DEFAULT_IMAGE_PATH: String = "res://addons/goshade_turbo/assets/preview_default.png"
const CHECKER_SHADER_CODE: String = """shader_type canvas_item;
void fragment() {
	vec2 cell = floor(FRAGCOORD.xy / 16.0);
	float alternate = mod(cell.x + cell.y, 2.0);
	COLOR = vec4(vec3(mix(0.30, 0.42, alternate)), 1.0);
}
"""
const BACKGROUND_CAPTURE_SHADER_CODE: String = """shader_type canvas_item;
render_mode blend_disabled;
void fragment() {
	COLOR = texture(TEXTURE, UV);
}
"""
const TRANSPARENT_CLEAR_SHADER_CODE: String = """shader_type canvas_item;
render_mode blend_disabled;
void fragment() {
	COLOR = vec4(0.0);
}
"""

var _checkerboard: ColorRect = null
var _viewport_container: SubViewportContainer = null
var _viewport: SubViewport = null
var _background: TextureRect = null
var _back_buffer_copy: BackBufferCopy = null
var _transparent_clear: ColorRect = null
var _target_node: Control = null
var _material: ShaderMaterial = null
var _preset_name: String = GSTPreviewPresets.SPRITE
var _preview_image: Texture2D = null
var _wrapper: Control
var _view: GSTPreviewAnimation
var _toolbar: VBoxContainer
var _interact: Button
var _reset: Button
var _pause: Button
var _scrub: HSlider
var _time: Label
var _manual_row: HBoxContainer
var _choice: OptionButton
var _manual: HSlider
var _handle: Button
var _drag_start: Vector2 = Vector2.INF
var _rotating: bool = false
var _fit_rect: Vector4 = Vector4(0, 0, 1, 1)
var _fit_enabled: bool = false


func _ready() -> void:
	_checkerboard = ColorRect.new()
	_checkerboard.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_checkerboard.set_anchors_preset(Control.PRESET_FULL_RECT)
	var checker_material: ShaderMaterial = ShaderMaterial.new()
	checker_material.shader = Shader.new()
	checker_material.shader.code = CHECKER_SHADER_CODE
	_checkerboard.material = checker_material
	add_child(_checkerboard)

	_viewport_container = SubViewportContainer.new()
	_viewport_container.stretch = true
	_viewport_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var viewport_material: CanvasItemMaterial = CanvasItemMaterial.new()
	viewport_material.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA
	_viewport_container.material = viewport_material
	_viewport_container.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_viewport_container)

	_viewport = SubViewport.new()
	_viewport.size = DEFAULT_SIZE
	_viewport.transparent_bg = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_viewport_container.add_child(_viewport)

	_background = TextureRect.new()
	_background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_background.set_anchors_preset(Control.PRESET_FULL_RECT)
	var background_material: ShaderMaterial = ShaderMaterial.new()
	background_material.shader = Shader.new()
	background_material.shader.code = BACKGROUND_CAPTURE_SHADER_CODE
	_background.material = background_material
	_viewport.add_child(_background)

	_back_buffer_copy = BackBufferCopy.new()
	_back_buffer_copy.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	_viewport.add_child(_back_buffer_copy)

	_transparent_clear = ColorRect.new()
	_transparent_clear.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_transparent_clear.set_anchors_preset(Control.PRESET_FULL_RECT)
	var clear_material: ShaderMaterial = ShaderMaterial.new()
	clear_material.shader = Shader.new()
	clear_material.shader.code = TRANSPARENT_CLEAR_SHADER_CODE
	_transparent_clear.material = clear_material
	_viewport.add_child(_transparent_clear)

	_wrapper = Control.new()
	_wrapper.set_anchors_preset(Control.PRESET_FULL_RECT)
	_viewport.add_child(_wrapper)
	_wrapper.resized.connect(_resize_wrapper)
	_resize_wrapper()

	_preview_image = load(DEFAULT_IMAGE_PATH) as Texture2D
	_background.texture = _preview_image

	set_preset(_preset_name)


## Not named set_material: CanvasItem declares set_material(Material) for its
## own `material` property, and a ShaderMaterial-typed override fails to
## parse. Assigns the shared instance to the current preset's target node,
## not to GSTPreview's own `material`. The instance stays fixed across preset
## switches; set_preset reassigns it, never replaces it.
func set_shader_material(material: ShaderMaterial) -> void:
	_material = material
	if _target_node != null:
		_target_node.material = _material


func set_preset(preset_name: String) -> void:
	_preset_name = preset_name
	var new_node: Control = GSTPreviewPresets.build(preset_name, _preview_image)
	new_node.set_anchors_preset(Control.PRESET_FULL_RECT)
	new_node.material = _material
	if _target_node != null:
		_wrapper.remove_child(_target_node)
		_target_node.queue_free()
	_wrapper.add_child(new_node)
	if _view != null:
		_view.history.clear()
	_target_node = new_node
	_target_node.resized.connect(_on_target_resized)
	_apply_fit()
	target_rect_changed.emit(get_target_rect_size())


## Only the current target node is connected: freeing the old one in
## set_preset severs its `resized` connection.
func _on_target_resized() -> void:
	_apply_fit()
	target_rect_changed.emit(get_target_rect_size())


## Sets the preview image on the background and, when the active preset is a
## TextureRect (sprite), on the target node.
func set_image(texture: Texture2D) -> void:
	if _view != null:
		_view.history.clear()
	_preview_image = texture
	_background.texture = texture
	if _target_node is TextureRect:
		(_target_node as TextureRect).texture = texture
	_apply_fit()


## Pixel readback for tests. Returns null under --headless.
## Wired-by: none (editor smoke seam)
func get_viewport_image() -> Image:
	return _viewport.get_texture().get_image()


## The preview node's rect size, fed to material sync as gst_rect_size so
## `local` space matches `uv` at scale 1.0.
func get_target_rect_size() -> Vector2:
	return Vector2(_viewport.size)


## The active target node's material, for a test to confirm the same
## ShaderMaterial instance survives a preset switch.
## Wired-by: none (editor smoke seam)
func get_current_target_material() -> ShaderMaterial:
	return _target_node.material as ShaderMaterial if _target_node != null else null


## Reinstalls the default preview image. Document activation calls this for a
## document whose preview_image_path is "", so a previous document's picked
## image does not persist. Routes through set_image.
## Wired-by: gst_main_panel.gd (document activation).
func reset_image() -> void:
	set_image(load(DEFAULT_IMAGE_PATH) as Texture2D)


## Stops the shared SubViewport rendering while the GoShade tab is hidden and
## resumes it when shown. Document material/state is untouched.
## Wired-by: gst_main_panel.gd (_on_panel_visibility_changed).
func set_active(active: bool) -> void:
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if active else SubViewport.UPDATE_DISABLED


## The shared SubViewport's current update mode, for a test to confirm
## set_active's effect.
## Wired-by: none (editor smoke seam)
func get_update_mode() -> SubViewport.UpdateMode:
	return _viewport.render_target_update_mode


func _resize_wrapper() -> void:
	_wrapper.pivot_offset = _wrapper.size / 2
	if _view != null:
		_view.history.clear()


func install_controls(area: VBoxContainer) -> void:
	clip_contents = true
	_toolbar = VBoxContainer.new()
	area.add_child(_toolbar)
	area.move_child(_toolbar, get_index() + 1)
	_toolbar.hide()
	var row: HBoxContainer = HBoxContainer.new()
	_toolbar.add_child(row)
	_interact = _button(row, "Interact", true)
	_interact.tooltip_text = "Hover or drag the preview. Drag the round arrow to rotate."
	_interact.toggled.connect(_on_interact)
	_reset = _button(row, "Reset", false)
	_reset.tooltip_text = "Restore position and rotation."
	_reset.pressed.connect(_reset_transform)
	_pause = _button(row, "Pause", true)
	_pause.tooltip_text = "Pause time-based motion. Manual and interactive inputs stay live."
	_pause.toggled.connect(_on_pause)
	_time = Label.new()
	row.add_child(_time)
	_scrub = _slider(_toolbar, 10.0)
	_scrub.tooltip_text = "Drag to pause and scrub time in seconds."
	_scrub.value_changed.connect(_on_scrub)
	_manual_row = HBoxContainer.new()
	_toolbar.add_child(_manual_row)
	_choice = OptionButton.new()
	_choice.fit_to_longest_item = false
	_choice.clip_text = true
	_choice.size_flags_horizontal = SIZE_EXPAND_FILL
	_manual_row.add_child(_choice)
	_choice.item_selected.connect(_select_manual)
	_manual = _slider(_manual_row, 1.0)
	_manual.value_changed.connect(_on_manual)
	_handle = Button.new()
	_handle.icon = get_theme_icon(&"RotateRight", &"EditorIcons")
	_handle.mouse_filter = MOUSE_FILTER_IGNORE
	_handle.focus_mode = FOCUS_NONE
	_handle.hide()
	add_child(_handle)


func _button(row: Control, title: String, toggle: bool) -> Button:
	var button: Button = Button.new()
	button.text = title
	button.toggle_mode = toggle
	row.add_child(button)
	return button


func _slider(row: Control, maximum: float) -> HSlider:
	var slider: HSlider = HSlider.new()
	slider.max_value = maximum
	slider.step = 0.001
	slider.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(slider)
	return slider


func bind_animation(view: GSTPreviewAnimation, stack: GSTStack) -> void:
	if view != _view:
		_drag_start = Vector2.INF
		if view != null:
			view.history.clear()
	_view = view
	if view != null:
		view.configure(stack)
	_toolbar.visible = view != null and (view.uses_time or stack.layers.any(
			func(layer: GSTLayer) -> bool: return not layer.animation.is_empty()))
	if not _toolbar.visible:
		_wrapper.position = Vector2.ZERO
		_wrapper.rotation = 0
		_handle.hide()
		return
	var selected: int = _choice.selected
	_choice.clear()
	for key: String in view.manual_labels:
		_choice.add_item("Manual: " + view.manual_labels[key])
		_choice.set_item_metadata(_choice.item_count - 1, key)
	if _choice.item_count > 0:
		_choice.select(clampi(selected, 0, _choice.item_count - 1))
		_select_manual(_choice.selected)
	_interact.set_pressed_no_signal(view.interacting)
	_on_interact(view.interacting)
	advance(0.0)


func is_processing_animation() -> bool:
	return _toolbar.visible and _view != null


func _on_interact(enabled: bool) -> void:
	_drag_start = Vector2.INF
	_view.interacting = enabled
	_reset.visible = enabled
	_handle.visible = enabled
	_pause.visible = (enabled or _view.paused) and _view.uses_time
	_scrub.visible = _pause.visible
	_time.visible = _scrub.visible
	_manual_row.visible = enabled and not _view.manual.is_empty()
	_pause.set_pressed_no_signal(_view.paused)
	_pause.text = "Resume" if _view.paused else "Pause"


func _on_pause(enabled: bool) -> void:
	_view.paused = enabled
	_pause.text = "Resume" if enabled else "Pause"
	_pause.visible = (_view.interacting or enabled) and _view.uses_time
	_scrub.visible = _pause.visible
	_time.visible = _pause.visible


func _on_scrub(seconds: float) -> void:
	_pause.button_pressed = true
	_view.seconds = seconds


func _select_manual(index: int) -> void:
	_manual.set_value_no_signal(_view.manual[_choice.get_item_metadata(index)])
	_manual.tooltip_text = _choice.get_item_text(index)


func _on_manual(value: float) -> void:
	_view.manual[_choice.get_item_metadata(_choice.selected)] = value


func _reset_transform() -> void:
	_view.reset_transform()
	_drag_start = Vector2.INF


func advance(delta: float) -> void:
	_wrapper.position = _view.translation
	_wrapper.rotation = _view.angle
	_view.update(_wrapper, _material, delta, get_local_mouse_position())
	if _handle.visible:
		_handle.position = _handle_center() - _handle.size / 2
	if _scrub.visible:
		if _view.seconds > _scrub.max_value:
			_scrub.max_value = ceilf(_view.seconds / 10) * 10
		_scrub.set_value_no_signal(_view.seconds)
		_time.text = "%.2f s" % _view.seconds


func _handle_center() -> Vector2:
	var radius: float = minf(size.x, size.y) * 0.38
	return size / 2 + _view.translation + Vector2.UP.rotated(_view.angle) * radius


func _gui_input(event: InputEvent) -> void:
	if _view == null or not _view.interacting or not _toolbar.visible:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_drag_start = event.position if event.pressed else Vector2.INF
		_rotating = _handle.get_rect().has_point(event.position)
		accept_event()
	elif event is InputEventMouseMotion and _drag_start != Vector2.INF:
		if _rotating:
			var center: Vector2 = size / 2 + _view.translation
			_view.angle += (_drag_start - center).angle_to(event.position - center)
		else:
			_view.translation += event.position - _drag_start
		_drag_start = event.position
		accept_event()


func set_fit(rect: Vector4, enabled: bool) -> void:
	_fit_rect = rect
	_fit_enabled = enabled
	_apply_fit()


func _apply_fit() -> void:
	if _target_node == null:
		return
	var frame: Vector4 = Vector4.ZERO
	if _fit_enabled and _target_node is TextureRect and _preview_image != null:
		var image_size: Vector2 = _preview_image.get_size()
		var control_size: Vector2 = _target_node.size
		if image_size.x > 0 and image_size.y > 0 and control_size.x > 0 and control_size.y > 0:
			var drawn: Vector2 = image_size * minf(control_size.x / image_size.x, control_size.y / image_size.y)
			var origin: Vector2 = (control_size - drawn) / 2.0
			frame = Vector4(origin.x, origin.y, drawn.x, drawn.y)
	_target_node.set_instance_shader_parameter(GSTUniformNames.FIT_FRAME, frame)
	_target_node.set_instance_shader_parameter(GSTUniformNames.FIT_RECT, _fit_rect if frame != Vector4.ZERO else Vector4(0, 0, 1, 1))
