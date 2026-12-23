extends SceneTree

## Named verification command:
## `godot --path . --rendering-driver opengl3 -s res://tests/run_export_render_checks.gd`
##
## Not headless: the --headless dummy driver returns a null SubViewport
## image. Renders every export on a plain Sprite2D (no GSTPreview), the way a
## user's scene does, and compares it to the same stack rendered through
## GSTPreview with the sprite preset. Both are drawn in the same frames so
## TIME is equal. Per stack, GSTExport.write puts the .gdshader under
## user://gst_export_render/ with its `<name>_material.tres`, and that material
## is loaded onto the plain node with no manual param binding (plan P3 after
## phase 10).
##
## Every .tres under addons/goshade_turbo/recipes/ and sandbox/stacks/ is one
## case (plan P1), plus the fixed cases:
##   fixed:clouds_material   the clouds recipe's exported `_material.tres` on a
##                    plain Sprite2D renders its ramp with no manual
##                    assignment and matches the preview.
##   fixed:modulate   Sprite2D.modulate = (1, 0, 0, 0.5); expected is the
##                    preview render tinted by the modulate color (decision 40).
##   fixed:non_square a generated 32x64 texture.
##   fixed:atlas      an AtlasTexture region of preview_default.png.
##   fixed:outline_texel_32x64   outline in texel units over a 32x64 texture:
##                    the band is one texel wide on both axes (decision 38).
##   fixed:texel_colorrect   a texel filter over a generated layer on a
##                    textureless ColorRect equals the same stack in uv units
##                    scaled by the node's pixel size (decision 38, unverified).
##   fixed:texel_in_tap   a texel filter nested in a tap closure equals the uv
##                    stack scaled by the texture's pixel size (decision 38,
##                    unverified).
##   fixed:schema3_uv_regression   the pre-v0.3 clouds export and its v0.3
##                    re-export render byte-identical with white modulate.
##   editor_save:<recipe>   per shipped recipe: export, fill every null
##                    non-texture uniform on the saved material from
##                    RenderingServer.shader_get_parameter_default, save it,
##                    re-export; no non-texture shader_parameter/ line remains.
##   observe:colorrect_color, observe:pixel_size   printed, never fail the
##                    run (plan P15, C1 measurements).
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

const CLOUDS_STACK_PATH: String = "res://addons/goshade_turbo/recipes/clouds.tres"
const MODULATE_STACK_PATH: String = "res://sandbox/stacks/ref_source_texture.tres"
const UV_FILTER_STACK_PATH: String = "res://sandbox/stacks/ref_filter_pixelate.tres"
const PRE_V0_3_CLOUDS_PATH: String = "res://tests/fixtures/pre_v0_3_exports/recipes__clouds.txt"
const MODULATE_COLOR: Color = Color(1.0, 0.0, 0.0, 0.5)
## The outline_texel case: an opaque block inside a transparent margin on a
## 32x64 texture. One texel is `NODE_PIXELS_PER_TEXEL` viewport pixels there.
const OUTLINE_BLOCK: Rect2i = Rect2i(8, 16, 16, 32)
const NODE_PIXELS_PER_TEXEL: int = 2
const OUTLINE_BAND_MIN_PX: int = 2
const OUTLINE_BAND_MAX_PX: int = 4
const COLORRECT_SIZE: float = 128.0
const COLORRECT_COLOR: Color = Color(0.0, 1.0, 0.0, 1.0)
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

	for source: String in ["clock", "scroll", "nested", "time", "idle", "combined"]:
		case_count += 1
		if not await _timer_case(source, library, preview_image):
			all_passed = false
	for source: String in ["clock", "scroll", "nested", "time", "idle"]:
		case_count += 1
		if not await _timer_case(source, library, preview_image, true):
			all_passed = false

	for mode: String in ["time", "manual", "interactive", "mixed"]:
		case_count += 1
		if not await _run_case("animation_" + mode, RECIPE_DIR + "/sprite_classic_holographic.tres", library, preview_image, Color.WHITE, false, mode):
			all_passed = false
		case_count += 1
		if not await _run_case("fit_animation_" + mode, RECIPE_DIR + "/sprite_classic_holographic.tres", library, preview_image, Color.WHITE, false, mode, true):
			all_passed = false
	for fit_case: String in ["auto", "manual", "empty"]:
		case_count += 1
		if not await _run_fitted_case(fit_case, library):
			all_passed = false
	case_count += 1
	if not await _run_fit_atlas_edge(library):
		all_passed = false
	case_count += 1
	if not await _run_fit_reload(library):
		all_passed = false
	case_count += 1
	if not await _run_fit_frames(library):
		all_passed = false
	for source: String in ["texture", "image", "screen"]:
		case_count += 1
		if not await _run_case("fit_source_" + source, SANDBOX_DIR + "/ref_source_" + source + ".tres", library, preview_image, Color.WHITE, false, "", true):
			all_passed = false
	case_count += 1
	if not await _run_texel_pair_case("fit_texel_in_tap", library, _tap_nested_stack(&"texel", 4.0, 2.0), _tap_nested_stack(&"uv", 4.0 / float(preview_image.get_width()), 2.0 / float(preview_image.get_width())), preview_image, true):
		all_passed = false
	case_count += 1
	if not await _runtime_cards(library, preview_image):
		all_passed = false
	case_count += 1
	if not await _runtime_cards(library, preview_image, true):
		all_passed = false

	for path: String in _collect_stack_paths():
		case_count += 1
		if not await _run_case(path, path, library, preview_image, Color.WHITE, false):
			all_passed = false

	case_count += 1
	if not await _run_case("fixed:clouds_material", CLOUDS_STACK_PATH, library, preview_image, Color.WHITE, false):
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

	case_count += 1
	if not await _run_outline_texel_case(library):
		all_passed = false
	case_count += 1
	if not await _run_texel_pair_case("fixed:texel_colorrect", library, _checker_outline_stack(&"texel", 2.0), _checker_outline_stack(&"uv", 2.0 / COLORRECT_SIZE), null):
		all_passed = false
	case_count += 1
	if not await _run_texel_pair_case("fixed:texel_in_tap", library, _tap_nested_stack(&"texel", 4.0, 2.0), _tap_nested_stack(&"uv", 4.0 / float(preview_image.get_width()), 2.0 / float(preview_image.get_width())), preview_image):
		all_passed = false
	case_count += 1
	if not await _run_schema3_regression_case(library, preview_image):
		all_passed = false
	for path: String in _tres_paths_in(RECIPE_DIR):
		case_count += 1
		if not _run_editor_save_case(path, library):
			all_passed = false
	await _observe_colorrect_color(library)
	await _observe_pixel_size()

	print("run_export_render_checks: %s, %d case(s)" % ["PASS" if all_passed else "FAIL", case_count])
	_remove_stale_recovery_lock()
	quit(0 if all_passed else 1)


func _run_fitted_case(case_name: String, library: GSTLibrary) -> bool:
	var reasons: Array[String] = []
	var loaded: Dictionary = GSTStackIO.load(RECIPE_DIR + "/sprite_foil.tres", library)
	if not loaded.ok:
		_print_case("fit_" + case_name, false, -1.0, [loaded.reason])
		return false
	var stack: GSTStack = loaded.stack
	stack.fit_mode = GSTStack.FitMode.MANUAL if case_name == "manual" else GSTStack.FitMode.AUTO
	stack.fit_rect = Rect2(0.25, 0.25, 0.5, 0.5)
	var image: Image = Image.create_empty(64, 64, false, Image.FORMAT_RGBA8)
	image.fill(Color.TRANSPARENT)
	if case_name != "empty":
		image.fill_rect(Rect2i(16, 16, 32, 32), Color.WHITE)
	var texture: Texture2D = ImageTexture.create_from_image(image)
	var material: ShaderMaterial = _export_material(stack, library, "fit_" + case_name, reasons)
	if material == null:
		_print_case("fit_" + case_name, false, -1.0, reasons)
		return false
	var preview_material: ShaderMaterial = ShaderMaterial.new()
	var result: GSTCodegenResult = GSTMaterialSync.sync(stack, library, preview_material, &"", Vector2(VIEWPORT_SIZE))
	if not result.ok():
		_print_case("fit_" + case_name, false, -1.0, [result.error])
		return false
	material.set_shader_parameter(GSTUniformNames.ANIMATION_TIME, 0.5)
	preview_material.set_shader_parameter(GSTUniformNames.ANIMATION_TIME, 0.5)
	var preview: GSTPreview = GSTPreview.new()
	preview.size = Vector2(VIEWPORT_SIZE)
	root.add_child(preview)
	preview.set_image(texture)
	preview.set_preset(GSTPreviewPresets.SPRITE)
	preview.set_shader_material(preview_material)
	var fit: Dictionary = GSTFitResolver.resolve(texture, stack.fit_mode, stack.fit_rect)
	preview.set_fit(fit.rect, fit.reason.is_empty())
	var viewport: SubViewport = _build_export_viewport(texture, material, Color.WHITE)
	var sprite: Sprite2D = viewport.get_child(viewport.get_child_count() - 1) as Sprite2D
	var scene_fit: Dictionary = GSTFitResolver.resolve(sprite, stack.fit_mode, stack.fit_rect)
	sprite.set_instance_shader_parameter(GSTUniformNames.FIT_FRAME, scene_fit.frame)
	sprite.set_instance_shader_parameter(GSTUniformNames.FIT_RECT, scene_fit.rect)
	root.add_child(viewport)
	var cropped_view: SubViewport = null
	if case_name == "auto":
		var cropped: Image = image.get_region(Rect2i(16, 16, 32, 32))
		var cropped_texture: Texture2D = ImageTexture.create_from_image(cropped)
		cropped_view = _build_export_viewport(cropped_texture, material, Color.WHITE)
		var cropped_sprite: Sprite2D = cropped_view.get_child(cropped_view.get_child_count() - 1) as Sprite2D
		cropped_sprite.scale = sprite.scale
		var cropped_fit: Dictionary = GSTFitResolver.resolve(cropped_sprite, stack.fit_mode, stack.fit_rect)
		cropped_sprite.set_instance_shader_parameter(GSTUniformNames.FIT_FRAME, cropped_fit.frame)
		cropped_sprite.set_instance_shader_parameter(GSTUniformNames.FIT_RECT, cropped_fit.rect)
		root.add_child(cropped_view)
	for frame: int in range(SETTLE_FRAMES):
		await process_frame
	var a: Image = preview.get_viewport_image()
	var b: Image = viewport.get_texture().get_image()
	var comparison: Dictionary = _compare(a, b)
	if comparison.max_delta > EXPORT_RENDER_TOLERANCE:
		reasons.append("preview mismatch: %d pixels" % comparison.count)
	if case_name == "empty":
		if fit.reason != "No visible pixels" or scene_fit.frame != Vector4.ZERO:
			reasons.append("missing empty fallback")
	elif fit.rect != Vector4(0.25, 0.25, 0.5, 0.5) or scene_fit.rect != fit.rect:
		reasons.append("unexpected fit rectangle")
	if cropped_view != null:
		var cropped_image: Image = cropped_view.get_texture().get_image()
		var max_delta: float = 0.0
		for y: int in range(2, 62):
			for x: int in range(2, 62):
				var padded_pixel: Color = b.get_pixel(x + 32, y + 32)
				var cropped_pixel: Color = cropped_image.get_pixel(x + 32, y + 32)
				max_delta = maxf(max_delta, maxf(maxf(absf(padded_pixel.r - cropped_pixel.r), absf(padded_pixel.g - cropped_pixel.g)), maxf(absf(padded_pixel.b - cropped_pixel.b), absf(padded_pixel.a - cropped_pixel.a))))
		if max_delta > EXPORT_RENDER_TOLERANCE:
			reasons.append("padded/cropped delta %.4f" % max_delta)
		comparison.max_delta = maxf(comparison.max_delta, max_delta)
		cropped_view.queue_free()
	preview.queue_free()
	viewport.queue_free()
	await process_frame
	_print_case("fit_" + case_name, reasons.is_empty(), comparison.max_delta, reasons)
	return reasons.is_empty()


func _run_fit_atlas_edge(library: GSTLibrary) -> bool:
	var reasons: Array[String] = []
	var image: Image = Image.create_empty(8, 8, false, Image.FORMAT_RGBA8)
	image.fill(Color.WHITE)
	var atlas: AtlasTexture = AtlasTexture.new()
	atlas.atlas = ImageTexture.create_from_image(image)
	atlas.region = Rect2(4, 0, 8, 8)
	var fit: Dictionary = GSTFitResolver.resolve(atlas, GSTStack.FitMode.AUTO)
	if fit.rect != Vector4(0, 0, 0.5, 1):
		reasons.append("unexpected clipped bounds %s" % fit.rect)
	var loaded: Dictionary = GSTStackIO.load(RECIPE_DIR + "/sprite_foil.tres", library)
	if not loaded.ok:
		_print_case("fit_atlas_edge", false, -1.0, [loaded.reason])
		return false
	var material: ShaderMaterial = _export_material(loaded.stack, library, "fit_atlas_edge", reasons)
	if material == null:
		_print_case("fit_atlas_edge", false, -1.0, reasons)
		return false
	material.set_shader_parameter(GSTUniformNames.ANIMATION_TIME, 0.5)
	var viewport: SubViewport = _build_export_viewport(atlas, material, Color.WHITE)
	var sprite: Sprite2D = viewport.get_child(viewport.get_child_count() - 1) as Sprite2D
	var scene_fit: Dictionary = GSTFitResolver.resolve(sprite, GSTStack.FitMode.AUTO)
	sprite.set_instance_shader_parameter(GSTUniformNames.FIT_FRAME, scene_fit.frame)
	sprite.set_instance_shader_parameter(GSTUniformNames.FIT_RECT, scene_fit.rect)
	root.add_child(viewport)
	for frame: int in range(SETTLE_FRAMES):
		await process_frame
	var rendered: Image = viewport.get_texture().get_image()
	var inside_alpha: float = rendered.get_pixel(32, 64).a
	var beyond_alpha: float = rendered.get_pixel(96, 64).a
	if inside_alpha <= 0.0:
		reasons.append("in-bounds atlas pixels absent")
	print("EXPORT_RENDER fit_atlas_edge observed inside_alpha=%.4f beyond_alpha=%.4f" % [inside_alpha, beyond_alpha])
	viewport.queue_free()
	await process_frame
	_print_case("fit_atlas_edge", reasons.is_empty(), 0.0, reasons)
	return reasons.is_empty()


func _run_fit_reload(library: GSTLibrary) -> bool:
	var reasons: Array[String] = []
	var loaded: Dictionary = GSTStackIO.load(RECIPE_DIR + "/sprite_foil.tres", library)
	if not loaded.ok:
		_print_case("fit_reload", false, -1.0, [loaded.reason])
		return false
	var material: ShaderMaterial = _export_material(loaded.stack, library, "fit_reload", reasons)
	if material == null:
		_print_case("fit_reload", false, -1.0, reasons)
		return false
	material.set_shader_parameter(GSTUniformNames.ANIMATION_TIME, 0.5)
	if ResourceSaver.save(material, GSTExportMaterial.material_path(EXPORT_DIR + "/fit_reload.gdshader")) != OK:
		_print_case("fit_reload", false, -1.0, ["material save failed"])
		return false
	var scene: Node2D = Node2D.new()
	for index: int in range(2):
		var image: Image = Image.create_empty(32, 32, false, Image.FORMAT_RGBA8)
		image.fill(Color.TRANSPARENT)
		image.fill_rect(Rect2i(index * 16, 0, 16, 32), Color.WHITE)
		var sprite: Sprite2D = Sprite2D.new()
		sprite.texture = ImageTexture.create_from_image(image)
		sprite.position = Vector2(32 + 64 * index, 64)
		sprite.material = material
		scene.add_child(sprite)
		sprite.owner = scene
		var fit: Dictionary = GSTFitResolver.resolve(sprite, GSTStack.FitMode.AUTO)
		sprite.set_instance_shader_parameter(GSTUniformNames.FIT_FRAME, fit.frame)
		sprite.set_instance_shader_parameter(GSTUniformNames.FIT_RECT, fit.rect)
	var packed: PackedScene = PackedScene.new()
	var path: String = EXPORT_DIR + "/fit_reload.tscn"
	if packed.pack(scene) != OK or ResourceSaver.save(packed, path) != OK:
		scene.free()
		_print_case("fit_reload", false, -1.0, ["save failed"])
		return false
	var saved: PackedScene = ResourceLoader.load(path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	if saved == null:
		scene.free()
		_print_case("fit_reload", false, -1.0, ["reload failed"])
		return false
	var restored: Node2D = saved.instantiate() as Node2D
	var first: Sprite2D = restored.get_child(0) as Sprite2D
	var second: Sprite2D = restored.get_child(1) as Sprite2D
	if first.material != second.material or first.get_instance_shader_parameter(GSTUniformNames.FIT_RECT) != Vector4(0, 0, 0.5, 1) or second.get_instance_shader_parameter(GSTUniformNames.FIT_RECT) != Vector4(0.5, 0, 0.5, 1):
		reasons.append("shared material or instance values changed")
	var original_view: SubViewport = _new_viewport()
	var restored_view: SubViewport = _new_viewport()
	original_view.add_child(scene)
	restored_view.add_child(restored)
	var images: Array[Image] = await _render_viewports([original_view, restored_view])
	var comparison: Dictionary = _compare(images[0], images[1])
	if comparison.max_delta > EXPORT_RENDER_TOLERANCE:
		reasons.append("scene reload pixels differ")
	_print_case("fit_reload", reasons.is_empty(), comparison.max_delta, reasons)
	return reasons.is_empty()


func _run_fit_frames(library: GSTLibrary) -> bool:
	var reasons: Array[String] = []
	var loaded: Dictionary = GSTStackIO.load(RECIPE_DIR + "/sprite_foil.tres", library)
	if not loaded.ok:
		_print_case("fit_frames", false, -1.0, [loaded.reason])
		return false
	var material: ShaderMaterial = _export_material(loaded.stack, library, "fit_frames", reasons)
	if material == null:
		_print_case("fit_frames", false, -1.0, reasons)
		return false
	material.set_shader_parameter(GSTUniformNames.ANIMATION_TIME, 0.5)
	var image: Image = Image.create_empty(48, 48, false, Image.FORMAT_RGBA8)
	image.fill(Color.TRANSPARENT)
	var areas: Array[Rect2i] = [Rect2i(2, 2, 8, 8), Rect2i(4, 3, 6, 6), Rect2i(1, 4, 7, 8), Rect2i(0, 0, 16, 16)]
	for index: int in range(3):
		var origin: Vector2i = Vector2i(8 + (index % 2) * 16, 8 + (index / 2) * 16)
		image.fill_rect(Rect2i(origin + areas[index].position, areas[index].size), Color.WHITE)
	var texture: Texture2D = ImageTexture.create_from_image(image)
	var sheet: Sprite2D = Sprite2D.new()
	sheet.texture = texture
	sheet.region_enabled = true
	sheet.region_rect = Rect2(8, 8, 32, 32)
	sheet.hframes = 2
	sheet.vframes = 2
	sheet.position = Vector2(64, 64)
	sheet.scale = Vector2(4, 4)
	sheet.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sheet.material = material
	var frames: SpriteFrames = SpriteFrames.new()
	frames.add_animation(&"other")
	for index: int in range(4):
		var area: Rect2i = areas[index]
		var origin: Vector2i = Vector2i(8 + (index % 2) * 16, 8 + (index / 2) * 16)
		var atlas: AtlasTexture = AtlasTexture.new()
		atlas.atlas = texture
		atlas.region = Rect2(origin + area.position, area.size)
		atlas.margin = Rect2(Vector2(area.position), Vector2(16, 16) - Vector2(area.size))
		frames.add_frame(&"default" if index < 2 else &"other", atlas)
	var animated: AnimatedSprite2D = AnimatedSprite2D.new()
	animated.sprite_frames = frames
	animated.position = sheet.position
	animated.scale = sheet.scale
	animated.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	animated.material = material
	var sheet_fit: Dictionary = GSTFitResolver.resolve(sheet, GSTStack.FitMode.AUTO)
	var animated_fit: Dictionary = GSTFitResolver.resolve(animated, GSTStack.FitMode.AUTO)
	if sheet_fit.rect != animated_fit.rect or sheet_fit.frame != animated_fit.frame or not sheet_fit.reason.is_empty() or not animated_fit.reason.is_empty():
		reasons.append("frame union differs")
	for node: CanvasItem in [sheet, animated]:
		node.set_instance_shader_parameter(GSTUniformNames.FIT_FRAME, sheet_fit.frame)
		node.set_instance_shader_parameter(GSTUniformNames.FIT_RECT, sheet_fit.rect)
	var sheet_view: SubViewport = _new_viewport()
	var animated_view: SubViewport = _new_viewport()
	sheet_view.add_child(sheet)
	animated_view.add_child(animated)
	root.add_child(sheet_view)
	root.add_child(animated_view)
	var maximum: float = 0.0
	for index: int in range(4):
		sheet.frame = index
		animated.animation = &"default" if index < 2 else &"other"
		animated.frame = index % 2
		for frame: int in range(SETTLE_FRAMES):
			await process_frame
		var sheet_image: Image = sheet_view.get_texture().get_image()
		var animated_image: Image = animated_view.get_texture().get_image()
		if index < 3 and not sheet_image.get_used_rect().has_area():
			reasons.append("frame %d has no visible pixels" % index)
		if index == 3 and (sheet_image.get_used_rect().has_area() or animated_image.get_used_rect().has_area()):
			reasons.append("transparent frame is visible")
		var comparison: Dictionary = _compare(sheet_image, animated_image)
		maximum = maxf(maximum, comparison.max_delta)
		if comparison.max_delta > EXPORT_RENDER_TOLERANCE:
			reasons.append("frame %d differs by %.4f" % [index, comparison.max_delta])
	if sheet.get_instance_shader_parameter(GSTUniformNames.FIT_RECT) != sheet_fit.rect or animated.get_instance_shader_parameter(GSTUniformNames.FIT_RECT) != sheet_fit.rect:
		reasons.append("frame switch changed fit")
	sheet.frame = 0
	animated.animation = &"default"
	animated.frame = 0
	sheet.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	animated.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	for frame: int in range(SETTLE_FRAMES):
		await process_frame
	var fitted_linear: Dictionary = _compare(sheet_view.get_texture().get_image(), animated_view.get_texture().get_image())
	var control: ShaderMaterial = ShaderMaterial.new()
	control.shader = Shader.new()
	control.shader.code = "shader_type canvas_item; void fragment() { COLOR = texture(TEXTURE, UV); }"
	sheet.material = control
	animated.material = control
	for frame: int in range(SETTLE_FRAMES):
		await process_frame
	var control_linear: Dictionary = _compare(sheet_view.get_texture().get_image(), animated_view.get_texture().get_image())
	print("EXPORT_RENDER fit_frames_linear observed fitted_delta=%.4f control_delta=%.4f" % [fitted_linear.max_delta, control_linear.max_delta])
	sheet_view.queue_free()
	animated_view.queue_free()
	await process_frame
	_print_case("fit_frames", reasons.is_empty(), maximum, reasons)
	return reasons.is_empty()


## Renders `stack_path` both ways over `sprite_texture` and prints one
## EXPORT_RENDER line. `tint_expected` applies `modulate` to the preview
## render before comparing; every other case expects equal images.
## `fit_enabled` enables Manual fit; `fit_source_*` also compares an Off control.
func _run_case(case_name: String, stack_path: String, library: GSTLibrary, sprite_texture: Texture2D, modulate: Color, tint_expected: bool, mode: String = "", fit_enabled: bool = false) -> bool:
	var load_result: Dictionary = GSTStackIO.load(stack_path, library)
	if not load_result["ok"]:
		_print_case(case_name, false, -1.0, ["load: %s" % load_result["reason"]])
		return false
	var stack: GSTStack = load_result["stack"]
	if fit_enabled:
		stack.fit_mode = GSTStack.FitMode.MANUAL
		stack.fit_rect = Rect2(0.2, 0.25, 0.6, 0.5)

	var fixed: Dictionary = {}
	if not mode.is_empty():
		var phase: GSTLayer = stack.layers[1]
		var foil: GSTLayer = stack.layers[3]
		if mode == "manual":
			phase.animation.phase_offset = GSTAnimation.defaults(phase, "phase_offset", "manual")
			fixed[GSTUniformNames.animation_uniform(phase.id, "phase_offset", "input")] = 0.35
		if mode in ["interactive", "mixed"]:
			phase.animation.phase_offset = GSTAnimation.defaults(phase, "phase_offset", "mouse_position")
			fixed[GSTUniformNames.animation_uniform(phase.id, "phase_offset", "input")] = -0.5
		if mode == "mixed":
			foil.animation["foil_intensity"] = GSTAnimation.defaults(foil, "foil_intensity", "mouse_position")
			foil.animation.foil_intensity.mapping = "proximity"
			foil.animation["band_width"] = GSTAnimation.defaults(foil, "band_width", "time")
			fixed[GSTUniformNames.animation_uniform(foil.id, "foil_intensity", "input")] = 0.25
		if mode in ["time", "mixed"]:
			fixed["gst_anim_time"] = 0.5

	var export_path: String = "%s/%s.gdshader" % [EXPORT_DIR, _case_stem(case_name)]
	var write_result: Dictionary = GSTExport.write(stack, library, export_path, true)
	if not write_result["ok"]:
		_print_case(case_name, false, -1.0, ["export write: %s" % write_result["reason"]])
		return false
	var load_reasons: Array[String] = []
	var export_material: ShaderMaterial = _material_from_path(export_path, load_reasons)
	if export_material == null:
		_print_case(case_name, false, -1.0, load_reasons)
		return false

	var preview_material: ShaderMaterial = ShaderMaterial.new()
	var sync_result: GSTCodegenResult = GSTMaterialSync.sync(stack, library, preview_material, &"", Vector2(VIEWPORT_SIZE))
	if not sync_result.ok():
		_print_case(case_name, false, -1.0, ["material sync: %s" % sync_result.error])
		return false

	if not mode.is_empty():
		if not GSTShaderCompile.compiles(sync_result.code) or not GSTShaderCompile.compiles(export_material.shader.code):
			_print_case(case_name, false, -1.0, ["compile failed"])
			return false
		for key: String in fixed:
			preview_material.set_shader_parameter(key, fixed[key])
			export_material.set_shader_parameter(key, fixed[key])

	var preview: GSTPreview = GSTPreview.new()
	preview.size = Vector2(VIEWPORT_SIZE)
	root.add_child(preview)
	preview.set_image(sprite_texture)
	preview.set_preset(GSTPreviewPresets.SPRITE)
	preview.set_shader_material(preview_material)
	if fit_enabled:
		preview.set_fit(Vector4(0.2, 0.25, 0.6, 0.5), true)

	var export_viewport: SubViewport = _build_export_viewport(sprite_texture, export_material, modulate)
	if fit_enabled:
		var sprite: Sprite2D = export_viewport.get_child(export_viewport.get_child_count() - 1) as Sprite2D
		var fit: Dictionary = GSTFitResolver.resolve(sprite, stack.fit_mode, stack.fit_rect)
		sprite.set_instance_shader_parameter(GSTUniformNames.FIT_FRAME, fit.frame)
		sprite.set_instance_shader_parameter(GSTUniformNames.FIT_RECT, fit.rect)
	root.add_child(export_viewport)
	var control_viewport: SubViewport = null
	var control_reasons: Array[String] = []
	if case_name.begins_with("fit_source_"):
		stack.fit_mode = GSTStack.FitMode.OFF
		var control: ShaderMaterial = _export_material(stack, library, _case_stem(case_name) + "_off", control_reasons)
		stack.fit_mode = GSTStack.FitMode.MANUAL
		if control != null:
			control_viewport = _build_export_viewport(sprite_texture, control, modulate)
			root.add_child(control_viewport)

	for frame: int in range(SETTLE_FRAMES):
		await process_frame

	var preview_image: Image = preview.get_viewport_image()
	var export_image: Image = export_viewport.get_texture().get_image()
	var control_image: Image = control_viewport.get_texture().get_image() if control_viewport != null else null
	preview.queue_free()
	export_viewport.queue_free()
	if control_viewport != null:
		control_viewport.queue_free()
	await process_frame

	var reasons: Array[String] = control_reasons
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
	if control_image != null:
		var raw_comparison: Dictionary = _compare(control_image, export_image)
		comparison.max_delta = maxf(comparison.max_delta, raw_comparison.max_delta)
		if raw_comparison.max_delta > EXPORT_RENDER_TOLERANCE:
			reasons.append("source sampling changed with fit")

	_print_case(case_name, reasons.is_empty(), float(comparison["max_delta"]), reasons)
	return reasons.is_empty()


## Simulates an editor save on a recipe's export (real input, plan phase 13):
## export, fill every null non-texture uniform on the saved material with the
## renderer's own default (`RenderingServer.shader_get_parameter_default`),
## `ResourceSaver.save`, re-export, and require no non-texture
## `shader_parameter/` line afterwards. The renderer default and the shader
## text default must agree for GSTExportMaterial to drop the value. Needs a
## renderer: the dummy driver returns null defaults.
func _run_editor_save_case(stack_path: String, library: GSTLibrary) -> bool:
	var case_name: String = "editor_save:%s" % _case_stem(stack_path)
	var load_result: Dictionary = GSTStackIO.load(stack_path, library)
	if not load_result["ok"]:
		print("EXPORT_RENDER %s FAIL load: %s" % [case_name, load_result["reason"]])
		return false
	var stack: GSTStack = load_result["stack"]
	var export_path: String = "%s/%s.gdshader" % [EXPORT_DIR, _case_stem(case_name)]
	var material_path: String = GSTExportMaterial.material_path(export_path)
	for stale: String in [export_path, material_path]:
		if FileAccess.file_exists(stale):
			DirAccess.remove_absolute(stale)
	var first: Dictionary = GSTExport.write(stack, library, export_path, true)
	if not first["ok"]:
		print("EXPORT_RENDER %s FAIL export write: %s" % [case_name, first["reason"]])
		return false
	var material: ShaderMaterial = ResourceLoader.load(material_path, "ShaderMaterial", ResourceLoader.CACHE_MODE_IGNORE) as ShaderMaterial
	if material == null or material.shader == null:
		print("EXPORT_RENDER %s FAIL material did not load" % case_name)
		return false
	var filled: int = 0
	var unfillable: Array[String] = []
	var texture_uniforms: Array[String] = []
	for uniform: Dictionary in material.shader.get_shader_uniform_list():
		var uniform_name: String = String(uniform["name"])
		if int(uniform["type"]) == TYPE_OBJECT:
			texture_uniforms.append(uniform_name)
			continue
		if material.get_shader_parameter(uniform_name) != null:
			continue
		var default: Variant = RenderingServer.shader_get_parameter_default(material.shader.get_rid(), uniform_name)
		if default == null:
			unfillable.append(uniform_name)
			continue
		material.set_shader_parameter(uniform_name, default)
		filled += 1
	var save_error: Error = ResourceSaver.save(material, material_path)
	var saved_lines: int = _non_texture_param_lines(material_path, texture_uniforms)
	var second: Dictionary = GSTExport.write(stack, library, export_path, true)
	var remaining: int = _non_texture_param_lines(material_path, texture_uniforms)
	var reasons: Array[String] = []
	if save_error != OK:
		reasons.append("editor-style save failed: %s" % error_string(save_error))
	if not second["ok"]:
		reasons.append("re-export: %s" % second["reason"])
	if not unfillable.is_empty():
		reasons.append("renderer returned no default for %s" % [unfillable])
	if saved_lines < filled:
		reasons.append("editor-style save wrote %d non-texture line(s) for %d filled uniform(s)" % [saved_lines, filled])
	if remaining != 0:
		reasons.append("%d non-texture shader_parameter/ line(s) remain after re-export" % remaining)
	print("EXPORT_RENDER %s %s filled=%d saved_lines=%d remaining=%d %s" % [case_name, "PASS" if reasons.is_empty() else "FAIL", filled, saved_lines, remaining, reasons])
	return reasons.is_empty()


func _timer_stack(source: String, library: GSTLibrary) -> GSTStack:
	var stack: GSTStack = GSTStack.new()
	if source == "nested":
		stack = _tap_nested_stack(&"uv", 0.03, 0.012)
		stack.layers[0].coord.scroll = Vector2(-0.17, 0.0)
		return stack
	if source in ["clock", "combined"]:
		var clock: GSTLayer = GSTStackOps.add_layer(stack, "generative/clock", GSTLayer.Kind.FIELD)
		clock.params["wave"] = 0
		if source == "clock":
			stack.output_color = clock.id
			return stack
		stack.output_alpha = clock.id
	var phase: GSTLayer = GSTStackOps.add_layer(stack, "generative/diagonal_phase", GSTLayer.Kind.FIELD, true)
	phase.manifest = library.get_entry(phase.entry)
	stack.output_color = phase.id
	if source in ["scroll", "combined"]:
		phase.coord.scroll = Vector2(-0.17, 0.0)
	if source in ["time", "combined"]:
		phase.animation["phase_offset"] = GSTAnimation.defaults(phase, "phase_offset", "time")
	if source == "idle":
		phase.animation["phase_offset"] = GSTAnimation.defaults(phase, "phase_offset", "mouse_position")
		phase.animation.phase_offset.idle = true
	return stack


func _timer_frame(view: SubViewport) -> Image:
	for frame: int in range(SETTLE_FRAMES):
		await process_frame
	return view.get_texture().get_image()


func _timer_case(source: String, library: GSTLibrary, texture: Texture2D, fitted: bool = false) -> bool:
	var stack: GSTStack = _timer_stack(source, library)
	if fitted:
		stack.fit_mode = GSTStack.FitMode.MANUAL
		stack.fit_rect = Rect2(0.2, 0.25, 0.6, 0.5)
	var stem: String = ("fit_timer_" if fitted else "timer_") + source
	var reasons: Array[String] = []
	var material: ShaderMaterial = _export_material(stack, library, stem, reasons)
	if material == null:
		_print_case(stem, false, -1, reasons)
		return false
	var key: StringName = GSTUniformNames.ANIMATION_TIME
	var view: SubViewport = _build_export_viewport(texture, material, Color.WHITE)
	if fitted:
		var sprite: Sprite2D = view.get_child(view.get_child_count() - 1) as Sprite2D
		var fit: Dictionary = GSTFitResolver.resolve(sprite, stack.fit_mode, stack.fit_rect)
		sprite.set_instance_shader_parameter(GSTUniformNames.FIT_FRAME, fit.frame)
		sprite.set_instance_shader_parameter(GSTUniformNames.FIT_RECT, fit.rect)
	root.add_child(view)
	var first: Image = await _timer_frame(view)
	await create_timer(0.12).timeout
	var running: Image = await _timer_frame(view)
	if first.get_data() == running.get_data():
		reasons.append("default export did not move")
	var early: float = 0.637
	material.set_shader_parameter(key, early)
	var paused: Image = await _timer_frame(view)
	await create_timer(0.12).timeout
	var held: Image = await _timer_frame(view)
	if paused.get_data() != held.get_data():
		reasons.append("paused pixels changed")
	material.set_shader_parameter(key, 1.393)
	var later: Image = await _timer_frame(view)
	if paused.get_data() == later.get_data():
		reasons.append("scrub did not move")
	if source == "combined":
		# Clock controls alpha. The diagonal phase advances by 0.5 - 2 * 0.17 cycles/s.
		for seconds: float in [early, 1.393]:
			var sample: Color = (paused if seconds == early else later).get_pixel(0, 0)
			var alpha: float = seconds * 0.5
			var band: float = 2.0 / VIEWPORT_SIZE.x + seconds * 0.16
			if absf(sample.a - alpha) > 0.01 or absf(sample.r - band * alpha) > 0.01:
				reasons.append("combined at %s expected band=%s alpha=%s got %s" % [seconds, band, alpha, sample])
	material.set_shader_parameter(key, early)
	var restored: Image = await _timer_frame(view)
	if paused.get_data() != restored.get_data():
		reasons.append("scrub back differed")
	view.queue_free()
	var path: String = GSTExportMaterial.material_path(EXPORT_DIR + "/" + stem + ".gdshader")
	if ResourceSaver.save(material, path) != OK or not FileAccess.get_file_as_string(path).contains("shader_parameter/gst_anim_time"):
		reasons.append("override not saved")
	var fresh: ShaderMaterial = _export_material(stack, library, stem, reasons)
	if fresh != null:
		if FileAccess.get_file_as_string(path).contains("shader_parameter/gst_anim_time"):
			reasons.append("override survived re-export")
		view = _build_export_viewport(texture, fresh, Color.WHITE)
		if fitted:
			var sprite: Sprite2D = view.get_child(view.get_child_count() - 1) as Sprite2D
			var fit: Dictionary = GSTFitResolver.resolve(sprite, stack.fit_mode, stack.fit_rect)
			sprite.set_instance_shader_parameter(GSTUniformNames.FIT_FRAME, fit.frame)
			sprite.set_instance_shader_parameter(GSTUniformNames.FIT_RECT, fit.rect)
		root.add_child(view)
		first = await _timer_frame(view)
		await create_timer(0.12).timeout
		running = await _timer_frame(view)
		if first.get_data() == running.get_data():
			reasons.append("re-export did not resume")
		view.queue_free()
	_print_case(stem, reasons.is_empty(), _compare(paused, held).max_delta, reasons)
	return reasons.is_empty()


func _non_texture_param_lines(material_path: String, texture_uniforms: Array[String]) -> int:
	var count: int = 0
	for line: String in FileAccess.get_file_as_string(material_path).split("\n"):
		if not line.begins_with(GSTExportMaterial.PARAM_PREFIX):
			continue
		var uniform_name: String = line.trim_prefix(GSTExportMaterial.PARAM_PREFIX).split(" = ")[0]
		if not texture_uniforms.has(uniform_name):
			count += 1
	return count


func _print_case(case_name: String, passed: bool, max_delta: float, reasons: Array[String]) -> void:
	print("EXPORT_RENDER %s %s max_delta=%.4f %s" % [case_name, "PASS" if passed else "FAIL", max_delta, reasons])


func _new_viewport() -> SubViewport:
	var viewport: SubViewport = SubViewport.new()
	viewport.size = VIEWPORT_SIZE
	viewport.transparent_bg = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	return viewport


## A transparent SubViewport holding one plain ColorRect that fills it: no
## texture, no GSTPreview. `color` is the node's own color.
func _build_color_rect_viewport(material: ShaderMaterial, color: Color) -> SubViewport:
	var viewport: SubViewport = _new_viewport()
	var rect: ColorRect = ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.color = color
	rect.material = material
	viewport.add_child(rect)
	return viewport


## A plain Sprite2D in a transparent SubViewport, sized and centered the way
## the sprite preset sizes its TextureRect (aspect-fit, centered). The
## backdrop (image, BackBufferCopy, transparent clear) is the preview's own
## scaffolding, present so source/screen stacks read the same SCREEN_UV
## content (plan P4); the Sprite2D carries no GSTPreview node.
func _build_export_viewport(sprite_texture: Texture2D, material: ShaderMaterial, modulate: Color) -> SubViewport:
	var viewport: SubViewport = _new_viewport()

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


## Writes the export for `stack` and returns a ShaderMaterial for it with the
## stack's texture params bound, or null after appending a reason.
func _export_material(stack: GSTStack, library: GSTLibrary, stem: String, reasons: Array[String]) -> ShaderMaterial:
	var export_path: String = "%s/%s.gdshader" % [EXPORT_DIR, stem]
	var write_result: Dictionary = GSTExport.write(stack, library, export_path, true)
	if not write_result["ok"]:
		reasons.append("export write: %s" % write_result["reason"])
		return null
	return _material_from_path(export_path, reasons)


## Loads the `_material.tres` GSTExportMaterial wrote beside `shader_path`
## (shader and texture params as exported, nothing bound by hand), or null
## after appending a reason.
func _material_from_path(shader_path: String, reasons: Array[String]) -> ShaderMaterial:
	var material_path: String = GSTExportMaterial.material_path(shader_path)
	var material: ShaderMaterial = ResourceLoader.load(material_path, "ShaderMaterial", ResourceLoader.CACHE_MODE_IGNORE) as ShaderMaterial
	if material == null:
		reasons.append("export load: %s did not load as a ShaderMaterial" % material_path)
		return null
	if material.shader == null or material.shader.resource_path != shader_path:
		reasons.append("export load: %s does not reference %s" % [material_path, shader_path])
		return null
	return material


## Adds `viewports`, renders them in the same frames, and returns their images
## in order (null for a failed readback). The viewports are freed.
func _render_viewports(viewports: Array[SubViewport]) -> Array[Image]:
	for viewport: SubViewport in viewports:
		root.add_child(viewport)
	for frame: int in range(SETTLE_FRAMES):
		await process_frame
	var images: Array[Image] = []
	for viewport: SubViewport in viewports:
		var image: Image = viewport.get_texture().get_image()
		images.append(null if image == null or image.is_empty() else image)
		viewport.queue_free()
	await process_frame
	return images


func _opaque_block_texture() -> ImageTexture:
	var image: Image = Image.create_empty(NON_SQUARE_SIZE.x, NON_SQUARE_SIZE.y, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.0, 0.0, 0.0, 0.0))
	image.fill_rect(OUTLINE_BLOCK, Color(1.0, 1.0, 1.0, 1.0))
	return ImageTexture.create_from_image(image)


## `outline` over source/texture in `unit`, opaque output so the band shows
## where the texture is transparent.
func _outline_over_texture_stack(unit: StringName, thickness: float) -> GSTStack:
	var stack: GSTStack = GSTStack.new()
	var tex: GSTLayer = GSTStackOps.add_layer(stack, "source/texture", GSTLayer.Kind.COLOR, false)
	var outline: GSTLayer = GSTStackOps.add_layer(stack, "filter/outline", GSTLayer.Kind.COLOR, false)
	outline.slots["source"] = tex.id
	outline.unit = unit
	outline.params["thickness"] = thickness
	stack.output_color = outline.id
	stack.output_alpha = &"none"
	return stack


## `outline` over a checker generator in `unit`, opaque output.
func _checker_outline_stack(unit: StringName, thickness: float) -> GSTStack:
	var stack: GSTStack = GSTStack.new()
	var checker: GSTLayer = GSTStackOps.add_layer(stack, "generative/checker", GSTLayer.Kind.FIELD, true)
	var outline: GSTLayer = GSTStackOps.add_layer(stack, "filter/outline", GSTLayer.Kind.COLOR, false)
	outline.slots["source"] = checker.id
	outline.unit = unit
	outline.params["thickness"] = thickness
	stack.output_color = outline.id
	stack.output_alpha = &"none"
	return stack


## checker -> pixelate -> box_blur: the pixelate expands inside the blur's tap
## function.
func _tap_nested_stack(unit: StringName, cell_size: float, radius: float) -> GSTStack:
	var stack: GSTStack = GSTStack.new()
	var checker: GSTLayer = GSTStackOps.add_layer(stack, "generative/checker", GSTLayer.Kind.FIELD, true)
	var pixel: GSTLayer = GSTStackOps.add_layer(stack, "filter/pixelate", GSTLayer.Kind.COLOR, false)
	pixel.slots["source"] = checker.id
	pixel.unit = unit
	pixel.params["cell_size"] = cell_size
	var blur: GSTLayer = GSTStackOps.add_layer(stack, "filter/box_blur", GSTLayer.Kind.COLOR, false)
	blur.slots["source"] = pixel.id
	blur.unit = unit
	blur.params["radius"] = radius
	stack.output_color = blur.id
	stack.output_alpha = &"none"
	return stack


## The outline band on the 32x64 block texture is one texel wide on both axes:
## wide in viewport pixels within [OUTLINE_BAND_MIN_PX, OUTLINE_BAND_MAX_PX]
## and equal on x and y within one pixel (a uv-unit band would differ 2:1).
func _run_outline_texel_case(library: GSTLibrary) -> bool:
	var case_name: String = "fixed:outline_texel_32x64"
	var reasons: Array[String] = []
	var material: ShaderMaterial = _export_material(_outline_over_texture_stack(&"texel", 1.0), library, _case_stem(case_name), reasons)
	if material == null:
		_print_case(case_name, false, -1.0, reasons)
		return false
	var images: Array[Image] = await _render_viewports([_build_export_viewport(_opaque_block_texture(), material, Color.WHITE)])
	if images[0] == null:
		_print_case(case_name, false, -1.0, ["readback failed (null or empty image)"])
		return false
	var fit: int = int(minf(float(VIEWPORT_SIZE.x) / float(NON_SQUARE_SIZE.x), float(VIEWPORT_SIZE.y) / float(NON_SQUARE_SIZE.y)))
	var origin: Vector2i = (VIEWPORT_SIZE - NON_SQUARE_SIZE * fit) / 2
	var row_y: int = origin.y + (OUTLINE_BLOCK.position.y + OUTLINE_BLOCK.size.y / 2) * fit
	var block_left: int = origin.x + OUTLINE_BLOCK.position.x * fit
	var column_x: int = origin.x + (OUTLINE_BLOCK.position.x + OUTLINE_BLOCK.size.x / 2) * fit
	var block_top: int = origin.y + OUTLINE_BLOCK.position.y * fit
	var band_x: int = 0
	for x: int in range(origin.x, block_left):
		if images[0].get_pixel(x, row_y).r > 0.5:
			band_x += 1
	var band_y: int = 0
	for y: int in range(origin.y, block_top):
		if images[0].get_pixel(column_x, y).r > 0.5:
			band_y += 1
	if fit != NODE_PIXELS_PER_TEXEL:
		reasons.append("harness assumes %d px per texel, got %d" % [NODE_PIXELS_PER_TEXEL, fit])
	if band_x < OUTLINE_BAND_MIN_PX or band_x > OUTLINE_BAND_MAX_PX:
		reasons.append("x band %d px outside [%d, %d]" % [band_x, OUTLINE_BAND_MIN_PX, OUTLINE_BAND_MAX_PX])
	if band_y < OUTLINE_BAND_MIN_PX or band_y > OUTLINE_BAND_MAX_PX:
		reasons.append("y band %d px outside [%d, %d]" % [band_y, OUTLINE_BAND_MIN_PX, OUTLINE_BAND_MAX_PX])
	if absi(band_x - band_y) > 1:
		reasons.append("x band %d px and y band %d px differ by more than 1" % [band_x, band_y])
	print("EXPORT_RENDER %s measured band_x=%d px band_y=%d px (%d px per texel)" % [case_name, band_x, band_y, fit])
	_print_case(case_name, reasons.is_empty(), float(maxi(absi(band_x - band_y), 0)), reasons)
	return reasons.is_empty()


## Renders `texel_stack` and `uv_stack` in the same frames on the same node and
## requires equal images within tolerance: the uv stack's parameters are the
## texel stack's scaled by the node's pixel size. A null `sprite_texture`
## renders on a textureless ColorRect (pixel size 1 / COLORRECT_SIZE); else on
## a Sprite2D over `sprite_texture`.
func _run_texel_pair_case(case_name: String, library: GSTLibrary, texel_stack: GSTStack, uv_stack: GSTStack, sprite_texture: Texture2D, fitted: bool = false) -> bool:
	var reasons: Array[String] = []
	if fitted:
		for stack: GSTStack in [texel_stack, uv_stack]:
			stack.fit_mode = GSTStack.FitMode.MANUAL
			stack.fit_rect = Rect2(0.2, 0.25, 0.6, 0.5)
	var texel_material: ShaderMaterial = _export_material(texel_stack, library, "%s_texel" % _case_stem(case_name), reasons)
	var uv_material: ShaderMaterial = _export_material(uv_stack, library, "%s_uv" % _case_stem(case_name), reasons)
	if texel_material == null or uv_material == null:
		_print_case(case_name, false, -1.0, reasons)
		return false
	var viewports: Array[SubViewport] = []
	for material: ShaderMaterial in [texel_material, uv_material]:
		if sprite_texture == null:
			viewports.append(_build_color_rect_viewport(material, Color.WHITE))
		else:
			var viewport: SubViewport = _build_export_viewport(sprite_texture, material, Color.WHITE)
			if fitted:
				var sprite: Sprite2D = viewport.get_child(viewport.get_child_count() - 1) as Sprite2D
				var fit: Dictionary = GSTFitResolver.resolve(sprite, GSTStack.FitMode.MANUAL, Rect2(0.2, 0.25, 0.6, 0.5))
				sprite.set_instance_shader_parameter(GSTUniformNames.FIT_FRAME, fit.frame)
				sprite.set_instance_shader_parameter(GSTUniformNames.FIT_RECT, fit.rect)
			viewports.append(viewport)
	var images: Array[Image] = await _render_viewports(viewports)
	if images[0] == null or images[1] == null:
		_print_case(case_name, false, -1.0, ["readback failed (null or empty image)"])
		return false
	reasons.append_array(GSTRenderAssert.check(images[0]))
	var comparison: Dictionary = _compare(images[1], images[0])
	if comparison["size_mismatch"]:
		reasons.append("image sizes differ")
	elif float(comparison["max_delta"]) > EXPORT_RENDER_TOLERANCE:
		reasons.append("%d pixel(s) differ from the uv-unit stack over tolerance %.3f" % [comparison["count"], EXPORT_RENDER_TOLERANCE])
	_print_case(case_name, reasons.is_empty(), float(comparison["max_delta"]), reasons)
	return reasons.is_empty()


## Reopens the pre-v0.3 clouds export, re-exports it, and renders both on
## plain Sprite2D nodes with white modulate: the images are byte-identical.
func _run_schema3_regression_case(library: GSTLibrary, sprite_texture: Texture2D) -> bool:
	var case_name: String = "fixed:schema3_uv_regression"
	var reasons: Array[String] = []
	var old_path: String = "%s/schema3_old.gdshader" % EXPORT_DIR
	var old_file: FileAccess = FileAccess.open(old_path, FileAccess.WRITE)
	old_file.store_string(FileAccess.get_file_as_string(PRE_V0_3_CLOUDS_PATH).replace("\r\n", "\n"))
	old_file.close()
	var reopened: Dictionary = GSTExport.reopen(old_path, library)
	if not reopened["ok"]:
		_print_case(case_name, false, -1.0, ["reopen: %s" % reopened["reason"]])
		return false
	if not reopened["older"] or reopened["body_differs"]:
		reasons.append("reopen reported older=%s body_differs=%s" % [reopened["older"], reopened["body_differs"]])
	var stack: GSTStack = reopened["stack"]
	var new_path: String = "%s/schema3_new.gdshader" % EXPORT_DIR
	var write_result: Dictionary = GSTExport.write(stack, library, new_path, true)
	if not write_result["ok"]:
		_print_case(case_name, false, -1.0, ["re-export: %s" % write_result["reason"]])
		return false
	var old_material_result: Dictionary = GSTExportMaterial.build(stack, library, old_path)
	if not old_material_result["ok"]:
		_print_case(case_name, false, -1.0, ["old export material: %s" % old_material_result["reason"]])
		return false
	var old_material_file: FileAccess = FileAccess.open(old_material_result["path"], FileAccess.WRITE)
	if old_material_file == null:
		_print_case(case_name, false, -1.0, ["old export material: cannot open %s for writing" % old_material_result["path"]])
		return false
	old_material_file.store_buffer(old_material_result["bytes"])
	old_material_file.close()
	var old_material: ShaderMaterial = _material_from_path(old_path, reasons)
	var new_material: ShaderMaterial = _material_from_path(new_path, reasons)
	if old_material == null or new_material == null:
		_print_case(case_name, false, -1.0, reasons)
		return false
	var images: Array[Image] = await _render_viewports([
		_build_export_viewport(sprite_texture, old_material, Color.WHITE),
		_build_export_viewport(sprite_texture, new_material, Color.WHITE),
	])
	if images[0] == null or images[1] == null:
		_print_case(case_name, false, -1.0, ["readback failed (null or empty image)"])
		return false
	reasons.append_array(GSTRenderAssert.check(images[1]))
	var comparison: Dictionary = _compare(images[0], images[1])
	if comparison["size_mismatch"] or float(comparison["max_delta"]) > 0.0:
		reasons.append("old and re-exported renders are not byte-identical: %d pixel(s) over tolerance, max delta %.5f" % [comparison["count"], float(comparison["max_delta"])])
	_print_case(case_name, reasons.is_empty(), float(comparison["max_delta"]), reasons)
	return reasons.is_empty()


## Plan P15: a ColorRect with color (0, 1, 0, 1) running an export. Printed
## as the mean premultiplied pixel of the render against the same stack on a
## white ColorRect; never fails the run.
func _observe_colorrect_color(library: GSTLibrary) -> void:
	var reasons: Array[String] = []
	var material: ShaderMaterial = _export_material(_checker_outline_stack(&"uv", 0.01), library, "observe_colorrect_color", reasons)
	if material == null:
		print("EXPORT_RENDER observe:colorrect_color OBSERVE unavailable %s" % [reasons])
		return
	var images: Array[Image] = await _render_viewports([
		_build_color_rect_viewport(material, COLORRECT_COLOR),
		_build_color_rect_viewport(material, Color.WHITE),
	])
	if images[0] == null or images[1] == null:
		print("EXPORT_RENDER observe:colorrect_color OBSERVE unavailable readback failed")
		return
	print("EXPORT_RENDER observe:colorrect_color OBSERVE green_rect_mean=%s white_rect_mean=%s" % [_mean_color(images[0]), _mean_color(images[1])])


## C1 measurement: TEXTURE_PIXEL_SIZE read in fragment() on a textureless
## ColorRect and on a Sprite2D over the 32x64 texture, decoded back from the
## render of `TEXTURE_PIXEL_SIZE * scale` (8-bit readback, saturates at
## 1 / scale). Printed only.
func _observe_pixel_size() -> void:
	var rect_scale: float = 0.5
	var sprite_scale: float = 16.0
	var rect_material: ShaderMaterial = _pixel_size_probe_material(rect_scale)
	var sprite_material: ShaderMaterial = _pixel_size_probe_material(sprite_scale)
	var images: Array[Image] = await _render_viewports([
		_build_color_rect_viewport(rect_material, Color.WHITE),
		_build_export_viewport(_non_square_texture(), sprite_material, Color.WHITE),
	])
	if images[0] == null or images[1] == null:
		print("EXPORT_RENDER observe:pixel_size OBSERVE unavailable readback failed")
		return
	var rect_pixel: Color = images[0].get_pixel(VIEWPORT_SIZE.x / 2, VIEWPORT_SIZE.y / 2)
	var sprite_pixel: Color = images[1].get_pixel(VIEWPORT_SIZE.x / 2, VIEWPORT_SIZE.y / 2)
	print("EXPORT_RENDER observe:pixel_size OBSERVE colorrect_%dpx=(%.5f, %.5f) sprite_32x64=(%.5f, %.5f) expected_colorrect=(%.5f, %.5f) expected_sprite=(%.5f, %.5f)" % [
		int(COLORRECT_SIZE),
		rect_pixel.r / rect_scale, rect_pixel.g / rect_scale,
		sprite_pixel.r / sprite_scale, sprite_pixel.g / sprite_scale,
		1.0 / COLORRECT_SIZE, 1.0 / COLORRECT_SIZE,
		1.0 / float(NON_SQUARE_SIZE.x), 1.0 / float(NON_SQUARE_SIZE.y),
	])


func _pixel_size_probe_material(scale: float) -> ShaderMaterial:
	var shader: Shader = Shader.new()
	shader.code = "shader_type canvas_item;\nvoid fragment() { COLOR = vec4(TEXTURE_PIXEL_SIZE * %.4f, 0.0, 1.0); }\n" % scale
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = shader
	return material


func _mean_color(image: Image) -> Color:
	var sum: Color = Color(0.0, 0.0, 0.0, 0.0)
	for y: int in range(image.get_height()):
		for x: int in range(image.get_width()):
			sum += image.get_pixel(x, y)
	var count: float = float(image.get_width() * image.get_height())
	return Color(sum.r / count, sum.g / count, sum.b / count, sum.a / count)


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


## A recipe and a sandbox stack can share a file name; the stem keeps their
## exports apart, since a material's shader loads from the resource cache.
func _case_stem(case_name: String) -> String:
	if not case_name.begins_with("res://"):
		return case_name.replace(":", "_")
	return "%s__%s" % [case_name.get_base_dir().get_file(), case_name.get_file().get_basename()]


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


class Card extends Sprite2D:
	var started: bool = false

	func _ready() -> void:
		started = true


func _runtime_cards(library: GSTLibrary, texture: Texture2D, fitted: bool = false) -> bool:
	var reasons: Array[String] = []
	var case_name: String = "fit_runtime_cards" if fitted else "runtime_cards"
	var loaded: Dictionary = GSTStackIO.load(RECIPE_DIR + "/sprite_classic_holographic.tres", library)
	if not loaded.ok:
		_print_case(case_name, false, -1, [loaded.reason])
		return false
	var stack: GSTStack = loaded.stack
	if fitted:
		stack.fit_mode = GSTStack.FitMode.MANUAL
		stack.fit_rect = Rect2(0.2, 0.25, 0.6, 0.5)
	var phase: GSTLayer = stack.layers[1]
	var key: String = GSTUniformNames.animation_uniform(phase.id, "phase_offset", "input")
	var views: Array[SubViewport] = []
	var cards: Array[Card] = []
	for source: String in ["object_position", "object_rotation"]:
		phase.animation.phase_offset = GSTAnimation.defaults(phase, "phase_offset", source)
		var path: String = EXPORT_DIR + "/" + ("fit_" if fitted else "") + source + ".gdshader"
		var result: Dictionary = GSTExport.write(stack, library, path, true, GSTExport.Helper.WRITE)
		if not result.has("helper_path") or not GSTShaderCompile.compiles(result.code):
			reasons.append("export " + source + ": " + result.reason)
			break
		var material: ShaderMaterial = _material_from_path(path, reasons)
		var script: Script = ResourceLoader.load(result.helper_path, "Script", ResourceLoader.CACHE_MODE_IGNORE)
		if material == null or script == null or not script.can_instantiate():
			reasons.append("load " + source)
			break
		for offset: int in ([-16, 16] if source == "object_position" else [0]):
			var view: SubViewport = _new_viewport()
			var card: Card = Card.new()
			card.position = Vector2(64 + offset, 64)
			card.rotation = PI / 2 if source == "object_rotation" else 0.0
			card.texture = texture
			card.scale = Vector2.ONE * 96.0 / texture.get_width()
			card.material = material
			if fitted:
				var fit_rect: Rect2 = Rect2(0.1 + 0.1 * cards.size(), 0.25, 0.6, 0.5)
				var fit: Dictionary = GSTFitResolver.resolve(card, GSTStack.FitMode.MANUAL, fit_rect)
				card.set_instance_shader_parameter(GSTUniformNames.FIT_FRAME, fit.frame)
				card.set_instance_shader_parameter(GSTUniformNames.FIT_RECT, fit.rect)
			var child: Node = script.new()
			card.add_child(child)
			view.add_child(card)
			root.add_child(view)
			views.append(view)
			cards.append(card)
			if not card.started or card.material == material or card.material.shader != material.shader:
				reasons.append("parent script or private material " + source)
	if cards.size() == 3:
		for frame: int in range(SETTLE_FRAMES):
			await process_frame
		var expected: Array[float] = [-0.25, 0.25, 0.5]
		var before: Array[Image] = []
		for i: int in range(3):
			var sample: Variant = cards[i].material.get_shader_parameter(key)
			if sample == null or not is_equal_approx(sample, expected[i]):
				reasons.append("card %d input %s" % [i, sample])
			if fitted:
				var expected_rect: Vector4 = Vector4(0.1 + 0.1 * i, 0.25, 0.6, 0.5)
				var expected_fit: Dictionary = GSTFitResolver.resolve(cards[i], GSTStack.FitMode.MANUAL, Rect2(expected_rect.x, expected_rect.y, expected_rect.z, expected_rect.w))
				if cards[i].get_instance_shader_parameter(GSTUniformNames.FIT_FRAME) != expected_fit.frame or not (cards[i].get_instance_shader_parameter(GSTUniformNames.FIT_RECT) as Vector4).is_equal_approx(expected_rect):
					reasons.append("card %d fit override" % i)
			before.append(views[i].get_texture().get_image())
			reasons.append_array(GSTRenderAssert.check(before[i]))
		cards[0].position.x += 32
		for frame: int in range(SETTLE_FRAMES):
			await process_frame
		expected[0] = 0.25
		for i: int in range(3):
			var sample: Variant = cards[i].material.get_shader_parameter(key)
			if sample == null or not is_equal_approx(sample, expected[i]):
				reasons.append("moved card %d input %s" % [i, sample])
			var after: Image = views[i].get_texture().get_image()
			if (before[i].get_data() == after.get_data()) != (i != 0):
				reasons.append("card %d pixels" % i)
		var copy: GSTLayer = GSTStackOps.duplicate_layer(stack, phase.id, library)
		if copy == null or copy.animation != phase.animation or copy.id == phase.id:
			reasons.append("duplicate binding")
		phase.animation.phase_offset = GSTAnimation.defaults(phase, "phase_offset", "object_position")
		var changed: Dictionary = GSTExport.write(stack, library, EXPORT_DIR + "/" + ("fit_" if fitted else "") + "object_rotation.gdshader", true, GSTExport.Helper.WRITE)
		if not changed.has("helper_path") or not GSTShaderCompile.compiles(changed.code):
			reasons.append("source switch " + changed.reason)
		else:
			var updated: Script = ResourceLoader.load(changed.helper_path, "Script", ResourceLoader.CACHE_MODE_IGNORE)
			var instance: Node = updated.new()
			var duplicate_key: String = GSTUniformNames.animation_uniform(copy.id, "phase_offset", "input")
			if instance.bindings[key].source != "object_position" or instance.bindings[duplicate_key].source != "object_rotation":
				reasons.append("changed helper table")
			instance.free()
	for view: SubViewport in views:
		view.queue_free()
	_print_case(case_name, reasons.is_empty(), 0, reasons)
	return reasons.is_empty()
