extends SceneTree

## GPU motion checks and Classic Holographic formula comparison.
## Run with a real renderer: godot --path . -s res://tests/run_recipe_motion_checks.gd

const SIZE: Vector2i = Vector2i(128, 128)
const CLASSIC_SIZE: Vector2i = Vector2i(192, 64)
var _library: GSTLibrary
var _viewport: SubViewport
var _material: ShaderMaterial
var _failed: bool = false


## On Godot 4.4/4.6 the docs/TESTING.md --import prerequisite leaves
## .recovery_mode_lock in the user data dir (the editor removes it 1s after
## its first filesystem scan; --import quits before that; 4.7 removes it in
## Main::cleanup()). This script never passes --editor or --import, so it
## only removes the stale lock, at start and before quit.
func _remove_stale_recovery_lock() -> void:
	var lock_path: String = OS.get_user_data_dir().path_join(".recovery_mode_lock")
	if FileAccess.file_exists(lock_path):
		DirAccess.remove_absolute(lock_path)
		print("removed stale %s (Godot's --import prerequisite leaves this on 4.4/4.6; see docs/TESTING.md)" % lock_path)


func _initialize() -> void:
	_remove_stale_recovery_lock()
	_run.call_deferred()


func _run() -> void:
	_library = GSTLibrary.new()
	_library.scan()
	_viewport = SubViewport.new()
	_viewport.size = SIZE
	_viewport.transparent_bg = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_viewport)
	_material = ShaderMaterial.new()
	_material.shader = Shader.new()
	_material.shader.code = "shader_type canvas_item; void fragment() { COLOR = texture(TEXTURE, UV); }"
	var target: Control = GSTPreviewPresets.build(GSTPreviewPresets.SPRITE, load("res://addons/goshade_turbo/assets/preview_default.png"))
	target.set_anchors_preset(Control.PRESET_FULL_RECT)
	target.material = _material
	_viewport.add_child(target)
	for recipe: String in ["sprite_foil", "sprite_opal"]:
		var loaded: Dictionary = GSTStackIO.load("res://addons/goshade_turbo/recipes/%s.tres" % recipe, _library)
		if not loaded["ok"]:
			_check(false, recipe + " load", str(loaded))
			continue
		var stack: GSTStack = loaded["stack"]
		var gradient: GSTLayer = GSTStackOps.find_layer(stack, &"1")
		for time: float in [1.0, 30.0, 120.0]:
			var baseline: Image = await _render(stack, time)
			var render_errors: Array[String] = GSTRenderAssert.check(baseline)
			_check(render_errors.is_empty(), recipe + " rendered", "time=%s errors=%s" % [time, render_errors])
			await create_timer(0.12).timeout
			var repeat: Image = await _render(stack, time)
			_check(_difference(baseline, repeat) <= 0.00001, recipe + " deterministic", "time=%s" % time)
			var later: Image = await _render(stack, time + 0.613)
			var motion: float = _difference(baseline, later)
			_check(motion > 0.0005, recipe + " motion", "time=%s mean_rgb_delta=%f" % [time, motion])
			var restored: Image = await _render(stack, time)
			_check(restored.get_data() == baseline.get_data(), recipe + " scrub back", str(time))
			var running: Image = await _render(stack, -1.0)
			await create_timer(0.613).timeout
			var resumed: Image = await _render(stack, -1.0)
			var live_motion: float = _difference(running, resumed)
			_check(live_motion > 0.0005, recipe + " resumed", "time=%s mean_rgb_delta=%f" % [time, live_motion])
			var position: Vector2 = gradient.coord.offset
			gradient.coord.offset.x += 0.2
			var moved: Image = await _render(stack, time)
			gradient.coord.offset = position
			var response: float = _difference(baseline, moved)
			_check(response > 0.001, recipe + " gradient_position", "time=%s mean_rgb_delta=%f" % [time, response])
			if recipe == "sprite_opal":
				gradient.params["radius"] = 0.65
				var resized: Image = await _render(stack, time)
				gradient.params.erase("radius")
				var radius_response: float = _difference(baseline, resized)
				_check(radius_response > 0.001, recipe + " gradient_radius", "time=%s mean_rgb_delta=%f" % [time, radius_response])
			var capture_dir: String = OS.get_environment("GST_RECIPE_MOTION_CAPTURE")
			if not capture_dir.is_empty():
				_check(baseline.save_png(capture_dir.path_join("%s-%ds.png" % [recipe, int(time)])) == OK, recipe + " capture", str(time))
	target.free()
	await _classic_checks()
	print("RECIPE_MOTION SUMMARY %s" % ("FAIL" if _failed else "PASS"))
	_remove_stale_recovery_lock()
	quit(1 if _failed else 0)


func _render(stack: GSTStack, time: float) -> Image:
	var result: GSTCodegenResult = GSTMaterialSync.sync(stack, _library, _material, &"", Vector2(SIZE))
	if not result.ok():
		_check(false, "compile", result.error)
		return null
	_material.set_shader_parameter(GSTUniformNames.ANIMATION_TIME, time)
	for frame: int in range(4):
		await process_frame
	return _viewport.get_texture().get_image()


func _classic_input() -> Image:
	var image: Image = Image.create(CLASSIC_SIZE.x, CLASSIC_SIZE.y, false, Image.FORMAT_RGBA8)
	var colors: Array[Color] = [Color.BLACK, Color.WHITE, Color8(5, 10, 15), Color8(92, 115, 81, 128), Color8(135, 112, 186)]
	for y: int in range(1, CLASSIC_SIZE.y - 1):
		for x: int in range(1, CLASSIC_SIZE.x - 1):
			image.set_pixel(x, y, colors[y % colors.size()])
	return image


func _classic_checks() -> void:
	var input: Image = _classic_input()
	_viewport.size = CLASSIC_SIZE
	var sprite: Sprite2D = Sprite2D.new()
	sprite.centered = false
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.texture = ImageTexture.create_from_image(input)
	sprite.material = _material
	_viewport.add_child(sprite)
	for recipe: String in ["sprite_classic_holographic", "sprite_holographic"]:
		var loaded: Dictionary = GSTStackIO.load("res://addons/goshade_turbo/recipes/%s.tres" % recipe, _library)
		if not loaded["ok"]:
			_check(false, recipe + " load", loaded["reason"])
			continue
		var stack: GSTStack = loaded["stack"]
		var result: GSTCodegenResult = GSTMaterialSync.sync(stack, _library, _material, &"", Vector2(CLASSIC_SIZE))
		if not result.ok() or not GSTShaderCompile.compiles(result.code):
			_check(false, recipe + " compile", result.error)
			continue
		# Read straight RGB at partial alpha before the viewport multiplies it by coverage.
		_material.shader.code = result.code.replace("shader_type canvas_item;", "shader_type canvas_item; render_mode blend_disabled;")
		sprite.modulate = Color.WHITE
		if recipe == "sprite_holographic":
			var old: Image = await _classic_frame()
			_check(old.get_pixel(5, 5).v > 0.1, "old stack lifts black", str(old.get_pixel(5, 5)))
			continue
		for seconds: float in [0.0, 0.25, 0.5, 1.25]:
			_material.set_shader_parameter("gst_anim_time", seconds)
			await _compare_classic(input, seconds)
		var phase: GSTLayer = stack.layers[1]
		var saved: Dictionary = phase.animation.phase_offset
		for source: String in ["manual", "mouse_position"]:
			phase.animation.phase_offset = GSTAnimation.defaults(phase, "phase_offset", source)
			var driven: GSTCodegenResult = GSTMaterialSync.sync(stack, _library, _material, &"", Vector2(CLASSIC_SIZE))
			_check(driven.ok() and GSTShaderCompile.compiles(driven.code), source + " compile", driven.error)
			_material.shader.code = driven.code.replace("shader_type canvas_item;", "shader_type canvas_item; render_mode blend_disabled;")
			var key: String = GSTUniformNames.animation_uniform(phase.id, "phase_offset", "input")
			for value: float in [0.0, 0.5, 0.0]:
				_material.set_shader_parameter(key, value)
				await _compare_classic(input, value * (2.0 if source == "manual" else 1.0))
		phase.animation.phase_offset = saved
		_material.shader.code = result.code.replace("shader_type canvas_item;", "shader_type canvas_item; render_mode blend_disabled;")
		_material.set_shader_parameter("gst_anim_time", 1.25)
		for width: float in [0.01, 1.0]:
			_material.set_shader_parameter("l3_gst_blend_foil_band_width", width)
			await _compare_classic(input, 1.25, width)
		_material.set_shader_parameter("l3_gst_blend_foil_band_width", 0.1)
		_material.set_shader_parameter("l3_gst_blend_foil_foil_intensity", 0.0)
		await _compare_classic(input, 1.25, 0.1, 0.0)
		_material.set_shader_parameter("l3_gst_blend_foil_foil_intensity", 0.7)
		_material.set_shader_parameter("gst_anim_speed_l1_phase_offset", 0.0)
		await _compare_classic(input, 0.0)
		sprite.modulate = Color8(204, 153, 102, 204)
		await _compare_classic(input, 0.0, 0.1, 0.7, sprite.modulate)


func _classic_frame() -> Image:
	for frame: int in range(4):
		await process_frame
	return _viewport.get_texture().get_image()


func _compare_classic(input: Image, seconds: float, width: float = 0.1, intensity: float = 0.7, tint: Color = Color.WHITE) -> void:
	var actual: Image = await _classic_frame()
	var worst: int = 0
	var inside: int = 0
	var outside: int = 0
	var offsets: Array[float] = [0.0, 0.33, 0.67]
	for y: int in range(CLASSIC_SIZE.y):
		for x: int in range(CLASSIC_SIZE.x):
			var base: Color = input.get_pixel(x, y)
			var pixel: Color = actual.get_pixel(x, y)
			if not Vector4(pixel.r, pixel.g, pixel.b, pixel.a).is_finite():
				_check(false, "classic finite", str(Vector2i(x, y)))
				return
			var phase: float = fposmod((x + 0.5) * 2 / CLASSIC_SIZE.x + (y + 0.5) * 2 / CLASSIC_SIZE.y + seconds / 2, 1.0)
			var distance: float = absf(phase - 0.5)
			var highlight: float = 1.0 - smoothstep(0.0, width / 2, distance)
			if base.a > 0:
				if highlight > 0.5:
					inside += 1
				elif highlight < 0.001:
					outside += 1
				for channel: int in range(3):
					var palette: float = 0.5 + 0.5 * cos(TAU * (phase + offsets[channel]))
					var reflected: float = base[channel] * (1.0 + intensity * (palette + 0.8 * highlight))
					var expected: float = minf(reflected, 1.0) * tint[channel]
					worst = maxi(worst, absi(roundi(expected * 255) - roundi(pixel[channel] * 255)))
			worst = maxi(worst, absi(roundi(base.a * tint.a * 255) - pixel.a8))
	_check(worst <= 1 and inside > 0 and outside > 0, "classic",
			"time=%s width=%s intensity=%s tint=%s max_steps=%d inside=%d outside=%d" % [seconds, width, intensity, tint, worst, inside, outside])


func _difference(first: Image, second: Image) -> float:
	if first == null or second == null:
		return 0.0
	var total: float = 0.0
	for y: int in range(SIZE.y):
		for x: int in range(SIZE.x):
			var a: Color = first.get_pixel(x, y)
			var b: Color = second.get_pixel(x, y)
			total += (absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b)) / 3.0
	return total / float(SIZE.x * SIZE.y)


func _check(ok: bool, check_name: String, detail: String) -> void:
	print("RECIPE_MOTION %s %s %s" % [check_name, "PASS" if ok else "FAIL", detail])
	_failed = _failed or not ok
