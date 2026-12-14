extends SceneTree

## Replays the on-camera build steps of docs/dev/VIDEO_01_HOLO_CARD.md
## through GSTUndo, the same calls the panel makes, then renders the result
## and holo_card_stack.tres on card_x5.png and compares the pixels:
## `godot --path . --rendering-driver opengl3 -s res://sandbox/video/holo_card/check_walkthrough.gd`
## Prints WALKTHROUGH PASS when every step is accepted and the two renders
## match within 2/255 per channel.

const HOOK_STACK: String = "res://sandbox/video/holo_card/holo_card_stack.tres"
const CARD: String = "res://sandbox/video/holo_card/card_x5.png"
const SIZE: Vector2i = Vector2i(300, 420)

var _undo: GSTUndo
var _stack: GSTStack
var _failed: bool = false


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var lock_path: String = OS.get_user_data_dir().path_join(".recovery_mode_lock")
	if FileAccess.file_exists(lock_path):
		DirAccess.remove_absolute(lock_path)
	var library: GSTLibrary = GSTLibrary.new()
	library.scan()
	_stack = GSTStack.new()
	_undo = GSTUndo.new(UndoRedo.new(), _stack, library, func() -> void: pass, func() -> void: pass)

	# Part 1: the 4-layer holo.
	var texture: GSTLayer = _add("source/texture")
	var bands: GSTLayer = _add("generative/stripes")
	bands.coord.scale = Vector2(3.0, 3.0)
	bands.coord.rotation = -0.6
	var rainbow: GSTLayer = _add("color/palette")
	_expect(rainbow.slots.get("t") == bands.id, "palette auto-wired to stripes")
	var foil: GSTLayer = _add("color/screen")
	_expect(foil.slots.get("b") == rainbow.id, "screen color auto-wired to palette")
	_ok(_undo.assign_slot(foil.id, "a", texture.id), "base color -> texture")
	foil.params["t"] = 0.6

	# Part 2: the glare band and the link.
	var glare: GSTLayer = _add("generative/stripes")
	glare.coord.scale = Vector2(0.8, 0.8)
	glare.coord.rotation = -0.6
	var band: GSTLayer = _add("fieldops/smoothstep")
	_expect(band.slots.get("x") == glare.id, "smoothstep auto-wired to glare stripes")
	band.params["edge0"] = 0.7
	band.params["edge1"] = 1.0
	_ok(_undo.reorder_layer(foil.id, 4), "Up: screen above glare")
	_ok(_undo.reorder_layer(foil.id, 5), "Up: screen above smoothstep")
	_expect(_stack.layers[-1] == foil, "screen is the top layer")
	_ok(_undo.set_output_color(foil.id), "Output color -> screen")
	_ok(_undo.set_param_link(foil.id, "t", band.id), "Link Screen strength -> smoothstep")
	_ok(_undo.set_link_amount(foil.id, "t", 0.73), "link amount 0.73")
	foil.params["t"] = 0.485

	var built: String = GSTCodegen.generate(_stack, library)
	var hook: Dictionary = GSTStackIO.load(HOOK_STACK, library)
	_expect(hook["ok"], "hook stack loads")
	if _failed:
		quit(1)
		return
	var built_image: Image = await _render(built)
	var hook_image: Image = await _render(GSTCodegen.generate(hook["stack"], library))
	var plain: Image = (load(CARD) as Texture2D).get_image()
	plain.convert(Image.FORMAT_RGBA8)
	var foil_diff: int = 0
	for y: int in range(0, SIZE.y, 4):
		for x: int in range(0, SIZE.x, 4):
			if not built_image.get_pixel(x, y).is_equal_approx(plain.get_pixel(x, y)):
				foil_diff += 1
	_expect(foil_diff > SIZE.x * SIZE.y / 64, "render differs from the plain card (%d sampled pixels)" % foil_diff)
	var worst: int = 0
	for y: int in range(SIZE.y):
		for x: int in range(SIZE.x):
			var a: Color = built_image.get_pixel(x, y)
			var b: Color = hook_image.get_pixel(x, y)
			worst = maxi(worst, int(round(maxf(maxf(absf(a.r - b.r), absf(a.g - b.g)), maxf(absf(a.b - b.b), absf(a.a - b.a))) * 255.0)))
	_expect(worst <= 2, "render matches holo_card_stack.tres (worst channel diff %d)" % worst)
	print("WALKTHROUGH %s" % ("FAIL" if _failed else "PASS"))
	quit(1 if _failed else 0)


func _add(entry_id: String) -> GSTLayer:
	var result: Dictionary = _undo.add_layer_for_ui(entry_id)
	_ok(result, "Add %s" % entry_id)
	return result["layer"]


func _ok(result: Dictionary, step: String) -> void:
	_expect(result["ok"], "%s %s" % [step, result.get("reason", "")])


func _expect(condition: bool, step: String) -> void:
	print("%s %s" % ["ok  " if condition else "FAIL", step])
	if not condition:
		_failed = true


func _render(code: String) -> Image:
	var viewport: SubViewport = SubViewport.new()
	viewport.size = SIZE
	viewport.transparent_bg = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var sprite: Sprite2D = Sprite2D.new()
	sprite.texture = load(CARD)
	sprite.centered = false
	var shader: Shader = Shader.new()
	shader.code = code
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = shader
	sprite.material = material
	viewport.add_child(sprite)
	await process_frame
	await process_frame
	await process_frame
	var image: Image = viewport.get_texture().get_image()
	viewport.queue_free()
	return image
