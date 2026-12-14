extends SceneTree

## Named verification command:
## `godot --path . --rendering-driver opengl3 -s res://tests/run_export_render_checks.gd`
##
## Not headless: the --headless dummy driver returns a null SubViewport
## image. Renders every export on a plain Sprite2D (no GSTPreview), the way a
## user's scene does, and compares it to the same stack rendered through
## GSTPreview with the sprite preset. Both are drawn in the same frames so
## TIME is equal. Per stack, GSTExport.write puts the .gdshader under
## user://gst_export_render/, it is loaded as a Shader resource, and texture
## params are bound on a plain ShaderMaterial from the layer's params through
## GSTUniformNames (the v0.2 manual inspector workflow, plan P3).
##
## Every .tres under addons/goshade_turbo/recipes/ and sandbox/stacks/ is one
## case (plan P1), plus the fixed cases:
##   fixed:modulate   Sprite2D.modulate = (1, 0, 0, 0.5); expected is the
##                    preview render tinted by the modulate color (decision 40).
##   fixed:non_square a generated 32x64 texture.
##   fixed:atlas      an AtlasTexture region of preview_default.png.
## Output: one "EXPORT_RENDER <case> PASS|FAIL max_delta=<v> <reasons>" line
## per case, then "run_export_render_checks: PASS|FAIL, <n> case(s)". Exits 1
## on any failure. Run Compatibility, Mobile and Forward+ to cover backends.

const RECIPE_DIR: String = "res://addons/goshade_turbo/recipes"
const SANDBOX_DIR: String = "res://sandbox/stacks"
const EXPORT_DIR: String = "user://gst_export_render"
const PREVIEW_IMAGE_PATH: String = "res://addons/goshade_turbo/assets/preview_default.png"
const VIEWPORT_SIZE: Vector2i = Vector2i(128, 128)
const SETTLE_FRAMES: int = 5

## Per-channel tolerance (plan P2); same value as the field taps probe edge checks.
const EXPORT_RENDER_TOLERANCE: float = 0.02

const MODULATE_STACK_PATH: String = "res://sandbox/stacks/ref_source_texture.tres"
const UV_FILTER_STACK_PATH: String = "res://sandbox/stacks/ref_filter_pixelate.tres"
const MODULATE_COLOR: Color = Color(1.0, 0.0, 0.0, 0.5)
const NON_SQUARE_SIZE: Vector2i = Vector2i(32, 64)
const ATLAS_REGION: Rect2 = Rect2(32.0, 32.0, 128.0, 128.0)


## On Godot 4.4/4.6 the docs/TESTING.md --import prerequisite leaves
## .recovery_mode_lock in the user data dir. This script never passes
## --editor or --import, so it only removes the stale lock, at start and
## before quit.
func _remove_stale_recovery_lock() -> void:
	var lock_path: String = OS.get_user_data_dir().path_join(".recovery_mode_lock")
	if FileAccess.file_exists(lock_path):
		DirAccess.remove_absolute(lock_path)
		print("removed stale %s (Godot's --import prerequisite leaves this on 4.4/4.6; see docs/TESTING.md)" % lock_path)


func _initialize() -> void:
	_remove_stale_recovery_lock()
	call_deferred("_run")


func _run() -> void:
	var library: GSTLibrary = GSTLibrary.new()
	library.scan()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(EXPORT_DIR))

	var all_passed: bool = true
	var case_count: int = 0
	var preview_image: Texture2D = load(PREVIEW_IMAGE_PATH) as Texture2D

	for path: String in _collect_stack_paths():
		case_count += 1
		if not await _run_case(path, path, library, preview_image, Color.WHITE, false):
			all_passed = false

	case_count += 1
	if not await _run_case("fixed:modulate", MODULATE_STACK_PATH, library, preview_image, MODULATE_COLOR, true):
		all_passed = false
	case_count += 1
	if not await _run_case("fixed:non_square", UV_FILTER_STACK_PATH, library, _non_square_texture(), Color.WHITE, false):
		all_passed = false
	case_count += 1
	if not await _run_case("fixed:atlas", UV_FILTER_STACK_PATH, library, _atlas_texture(preview_image), Color.WHITE, false):
		all_passed = false

	print("run_export_render_checks: %s, %d case(s)" % ["PASS" if all_passed else "FAIL", case_count])
	_remove_stale_recovery_lock()
	quit(0 if all_passed else 1)


## Renders `stack_path` both ways over `sprite_texture` and prints one
## EXPORT_RENDER line. `tint_expected` applies `modulate` to the preview
## render before comparing; every other case expects equal images.
func _run_case(case_name: String, stack_path: String, library: GSTLibrary, sprite_texture: Texture2D, modulate: Color, tint_expected: bool) -> bool:
	var load_result: Dictionary = GSTStackIO.load(stack_path, library)
	if not load_result["ok"]:
		_print_case(case_name, false, -1.0, ["load: %s" % load_result["reason"]])
		return false
	var stack: GSTStack = load_result["stack"]

	var export_path: String = "%s/%s.gdshader" % [EXPORT_DIR, _case_stem(case_name)]
	var write_result: Dictionary = GSTExport.write(stack, library, export_path, true)
	if not write_result["ok"]:
		_print_case(case_name, false, -1.0, ["export write: %s" % write_result["reason"]])
		return false
	var shader: Shader = ResourceLoader.load(export_path, "Shader", ResourceLoader.CACHE_MODE_IGNORE) as Shader
	if shader == null:
		_print_case(case_name, false, -1.0, ["export load: %s did not load as a Shader" % export_path])
		return false

	var export_material: ShaderMaterial = ShaderMaterial.new()
	export_material.shader = shader
	_bind_texture_params(stack, library, export_material)

	var preview_material: ShaderMaterial = ShaderMaterial.new()
	var sync_result: GSTCodegenResult = GSTMaterialSync.sync(stack, library, preview_material, &"", Vector2(VIEWPORT_SIZE))
	if not sync_result.ok():
		_print_case(case_name, false, -1.0, ["material sync: %s" % sync_result.error])
		return false

	var preview: GSTPreview = GSTPreview.new()
	preview.size = Vector2(VIEWPORT_SIZE)
	root.add_child(preview)
	preview.set_image(sprite_texture)
	preview.set_preset(GSTPreviewPresets.SPRITE)
	preview.set_shader_material(preview_material)

	var export_viewport: SubViewport = _build_export_viewport(sprite_texture, export_material, modulate)
	root.add_child(export_viewport)

	for frame: int in range(SETTLE_FRAMES):
		await process_frame

	var preview_image: Image = preview.get_viewport_image()
	var export_image: Image = export_viewport.get_texture().get_image()
	preview.queue_free()
	export_viewport.queue_free()
	await process_frame

	var reasons: Array[String] = []
	if preview_image == null or preview_image.is_empty() or export_image == null or export_image.is_empty():
		_print_case(case_name, false, -1.0, ["readback failed (null or empty image)"])
		return false
	reasons.append_array(GSTRenderAssert.check(export_image))

	var expected: Image = _tinted(preview_image, modulate) if tint_expected else preview_image
	var comparison: Dictionary = _compare(expected, export_image)
	if comparison["size_mismatch"]:
		reasons.append("image sizes differ: %s vs %s" % [expected.get_size(), export_image.get_size()])
	elif float(comparison["max_delta"]) > EXPORT_RENDER_TOLERANCE:
		reasons.append("%d pixel(s) over tolerance %.3f" % [comparison["count"], EXPORT_RENDER_TOLERANCE])

	_print_case(case_name, reasons.is_empty(), float(comparison["max_delta"]), reasons)
	return reasons.is_empty()


func _print_case(case_name: String, passed: bool, max_delta: float, reasons: Array[String]) -> void:
	print("EXPORT_RENDER %s %s max_delta=%.4f %s" % [case_name, "PASS" if passed else "FAIL", max_delta, reasons])


## A plain Sprite2D in a transparent SubViewport, sized and centered the way
## the sprite preset sizes its TextureRect (aspect-fit, centered). The
## backdrop (image, BackBufferCopy, transparent clear) is the preview's own
## scaffolding, present so source/screen stacks read the same SCREEN_UV
## content (plan P4); the Sprite2D carries no GSTPreview node.
func _build_export_viewport(sprite_texture: Texture2D, material: ShaderMaterial, modulate: Color) -> SubViewport:
	var viewport: SubViewport = SubViewport.new()
	viewport.size = VIEWPORT_SIZE
	viewport.transparent_bg = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS

	var background: TextureRect = TextureRect.new()
	background.texture = sprite_texture
	background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	var background_material: ShaderMaterial = ShaderMaterial.new()
	background_material.shader = Shader.new()
	background_material.shader.code = GSTPreview.BACKGROUND_CAPTURE_SHADER_CODE
	background.material = background_material
	viewport.add_child(background)

	var back_buffer_copy: BackBufferCopy = BackBufferCopy.new()
	back_buffer_copy.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	viewport.add_child(back_buffer_copy)

	var clear: ColorRect = ColorRect.new()
	clear.set_anchors_preset(Control.PRESET_FULL_RECT)
	var clear_material: ShaderMaterial = ShaderMaterial.new()
	clear_material.shader = Shader.new()
	clear_material.shader.code = GSTPreview.TRANSPARENT_CLEAR_SHADER_CODE
	clear.material = clear_material
	viewport.add_child(clear)

	var sprite: Sprite2D = Sprite2D.new()
	sprite.texture = sprite_texture
	var texture_size: Vector2 = sprite_texture.get_size()
	var fit: float = minf(float(VIEWPORT_SIZE.x) / texture_size.x, float(VIEWPORT_SIZE.y) / texture_size.y)
	sprite.scale = Vector2(fit, fit)
	sprite.position = Vector2(VIEWPORT_SIZE) * 0.5
	sprite.modulate = modulate
	sprite.material = material
	viewport.add_child(sprite)
	return viewport


## Binds every texture param a layer holds onto `material`, by its
## GSTUniformNames name, as the inspector workflow does by hand.
func _bind_texture_params(stack: GSTStack, library: GSTLibrary, material: ShaderMaterial) -> void:
	for layer: GSTLayer in stack.layers:
		var entry: GSTManifestEntry = library.get_entry(layer.entry)
		if entry == null:
			continue
		for param: Dictionary in entry.params:
			if not GSTManifestEntry.is_texture_param(param):
				continue
			var texture: Texture2D = layer.params.get(param["name"]) as Texture2D
			if texture == null:
				continue
			material.set_shader_parameter(GSTUniformNames.param_uniform(layer.id, entry.function, param["name"]), texture)


## `image` with its premultiplied pixels tinted by `modulate`: unpremultiply,
## multiply each channel by the modulate color, premultiply again.
func _tinted(image: Image, modulate: Color) -> Image:
	var tinted: Image = Image.create_empty(image.get_width(), image.get_height(), false, Image.FORMAT_RGBA8)
	for y: int in range(image.get_height()):
		for x: int in range(image.get_width()):
			var pixel: Color = image.get_pixel(x, y)
			var straight: Color = Color(pixel.r / pixel.a, pixel.g / pixel.a, pixel.b / pixel.a, pixel.a) if pixel.a > 0.0 else Color(0.0, 0.0, 0.0, 0.0)
			var alpha: float = straight.a * modulate.a
			tinted.set_pixel(x, y, Color(straight.r * modulate.r * alpha, straight.g * modulate.g * alpha, straight.b * modulate.b * alpha, alpha))
	return tinted


## `{size_mismatch, max_delta, count}`: the largest per-channel delta between
## `expected` and `actual`, and how many pixels exceed the tolerance.
func _compare(expected: Image, actual: Image) -> Dictionary:
	if expected.get_size() != actual.get_size():
		return {"size_mismatch": true, "max_delta": INF, "count": 0}
	var max_delta: float = 0.0
	var count: int = 0
	for y: int in range(expected.get_height()):
		for x: int in range(expected.get_width()):
			var a: Color = expected.get_pixel(x, y)
			var b: Color = actual.get_pixel(x, y)
			var delta: float = maxf(maxf(absf(a.r - b.r), absf(a.g - b.g)), maxf(absf(a.b - b.b), absf(a.a - b.a)))
			max_delta = maxf(max_delta, delta)
			if delta > EXPORT_RENDER_TOLERANCE:
				count += 1
	return {"size_mismatch": false, "max_delta": max_delta, "count": count}


## A 32x64 opaque gradient built in code, no asset file.
func _non_square_texture() -> ImageTexture:
	var image: Image = Image.create_empty(NON_SQUARE_SIZE.x, NON_SQUARE_SIZE.y, false, Image.FORMAT_RGBA8)
	for y: int in range(NON_SQUARE_SIZE.y):
		for x: int in range(NON_SQUARE_SIZE.x):
			image.set_pixel(x, y, Color(float(x) / float(NON_SQUARE_SIZE.x - 1), float(y) / float(NON_SQUARE_SIZE.y - 1), 0.5 if (x / 4 + y / 4) % 2 == 0 else 0.1, 1.0))
	return ImageTexture.create_from_image(image)


func _atlas_texture(source: Texture2D) -> AtlasTexture:
	var atlas: AtlasTexture = AtlasTexture.new()
	atlas.atlas = source
	atlas.region = ATLAS_REGION
	return atlas


func _case_stem(case_name: String) -> String:
	return case_name.get_file().get_basename() if case_name.begins_with("res://") else case_name.replace(":", "_")


func _collect_stack_paths() -> Array[String]:
	var paths: Array[String] = []
	paths.append_array(_tres_paths_in(RECIPE_DIR))
	paths.append_array(_tres_paths_in(SANDBOX_DIR))
	paths.sort()
	return paths


func _tres_paths_in(dir_path: String) -> Array[String]:
	var out: Array[String] = []
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return out
	for file_name: String in dir.get_files():
		if file_name.ends_with(".tres"):
			out.append(dir_path.path_join(file_name))
	return out
