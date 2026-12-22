extends SceneTree

## Run with -- --recipe disintegrate or sprite_glow in a GPU session.
## FREE_SPRITE reports pixel checks. GLOW_BENCH reports frame times.

const GLOW: String = "res://addons/goshade_turbo/recipes/sprite_glow.tres"
const STUDY: String = "res://tests/fixtures/free_sprite/glow_reference.gdshader"
const PULSE: Vector4 = Vector4(5, 0.88, 0.52, 0.68)
const SIZE: Vector2i = Vector2i(96, 64)
const LAST: int = 96
const RECIPE: String = "res://addons/goshade_turbo/recipes/disintegrate.tres"
const REFERENCE: String = "res://tests/fixtures/free_sprite/disintegrate_reference.gdshader"
const MANUAL: StringName = &"gst_anim_input_l1_progress"

var _preview: GSTPreview
var _preview_material: ShaderMaterial = ShaderMaterial.new()
var _export_material: ShaderMaterial
var _reference_material: ShaderMaterial = ShaderMaterial.new()
var _export_sprite: Sprite2D
var _reference_sprite: Sprite2D
var _max_error: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if DisplayServer.get_name() == "headless" or args.size() < 2 or args[0] != "--recipe" or args[1] not in ["disintegrate", "sprite_glow"]:
		printerr("Requires a GPU session and -- --recipe disintegrate or sprite_glow")
		quit(1)
		return
	if args[1] == "sprite_glow":
		quit(0 if await _glow() else 1)
		return
	if not _setup():
		quit(1)
		return
	for settings: Vector2 in [Vector2.ONE, Vector2(0, 0.5), Vector2(0, 2), Vector2(2, 0.5), Vector2(2, 2)]:
		if not await _ramp(settings, false):
			quit(1)
			return
	if not await _ramp(Vector2.ONE, true):
		quit(1)
		return
	print("FREE_SPRITE disintegrate PASS max_error=%d/255" % _max_error)
	quit(0)


func _setup(glow: bool = false, uv: bool = false) -> bool:
	var library: GSTLibrary = GSTLibrary.new()
	library.scan()
	var loaded: Dictionary = GSTStackIO.load(GLOW if glow else RECIPE, library)
	if not loaded.ok:
		printerr(loaded.reason)
		return false
	var name: String = "disintegrate"
	if glow:
		name = "sprite_glow"
	if uv:
		name += "_uv"
		loaded.stack.layers[1].unit = &"uv"
		loaded.stack.layers[1].params.radius = 3.0 / 128.0
		var path: String = "user://gst_sprite_glow_uv.tres"
		var saved: Dictionary = GSTStackIO.save(loaded.stack, path)
		if not saved.ok:
			printerr(saved.reason)
			return false
		loaded = GSTStackIO.load(path, library)
		if not loaded.ok or loaded.stack.layers[1].unit != &"uv":
			printerr("UV reload failed ", loaded.reason)
			return false
	var sync: GSTCodegenResult = GSTMaterialSync.sync(loaded.stack, library, _preview_material, &"", Vector2(SIZE))
	if not sync.ok():
		printerr(sync.error)
		return false
	var written: Dictionary = GSTExport.write(loaded.stack, library, "user://gst_%s_test.gdshader" % name, true)
	if not written.ok:
		printerr(written.reason)
		return false
	_export_material = ResourceLoader.load(written.material_path, "", ResourceLoader.CACHE_MODE_IGNORE) as ShaderMaterial
	_reference_material.shader = load(STUDY if glow else REFERENCE) as Shader
	for material: ShaderMaterial in [_preview_material, _export_material, _reference_material]:
		if material == null or material.shader == null:
			printerr("Missing capture material or shader")
			return false
		# Capture straight RGBA without changing any saved shader.
		var shader: Shader = Shader.new()
		shader.code = material.shader.code.replace("shader_type canvas_item;", "shader_type canvas_item;\nrender_mode blend_disabled;")
		if uv and material == _reference_material:
			print("FREE_SPRITE reference UV grid=128 radius in cells")
			shader.code = shader.code.replace("TEXTURE_PIXEL_SIZE", "vec2(1.0/128.0)")
		if shader.code == material.shader.code or shader.get_shader_uniform_list().is_empty():
			printerr("Cannot compile capture shader")
			return false
		material.shader = shader
	_preview = GSTPreview.new()
	_preview.size = Vector2(SIZE)
	root.add_child(_preview)
	_preview.set_preset(GSTPreviewPresets.SPRITE)
	_preview.set_shader_material(_preview_material)
	for rect: TextureRect in _preview.find_children("*", "TextureRect", true, false):
		rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_export_sprite = _sprite(_export_material)
	_reference_sprite = _sprite(_reference_material)
	return true


func _sprite(material: ShaderMaterial) -> Sprite2D:
	var viewport: SubViewport = SubViewport.new()
	viewport.size = SIZE
	viewport.transparent_bg = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var sprite: Sprite2D = Sprite2D.new()
	sprite.centered = false
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.material = material
	viewport.add_child(sprite)
	return sprite


func _source(empty: bool) -> Image:
	var image: Image = Image.create(SIZE.x, SIZE.y, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	if not empty:
		image.fill_rect(Rect2i(16, 8, 48, 48), Color8(15, 24, 35))
		image.fill_rect(Rect2i(24, 16, 48, 32), Color8(255, 224, 153))
		image.fill_rect(Rect2i(32, 24, 48, 16), Color8(40, 187, 231, 117))
	return image


func _ramp(settings: Vector2, empty: bool) -> bool:
	var source: Image = _source(empty)
	var texture: ImageTexture = ImageTexture.create_from_image(source)
	_preview.set_image(texture)
	_export_sprite.texture = texture
	_reference_sprite.texture = texture
	for material: ShaderMaterial in [_preview_material, _export_material]:
		material.set_shader_parameter(&"l1_disintegrate_spread", settings.x)
		material.set_shader_parameter(&"l1_disintegrate_grain", settings.y)
	_reference_material.set_shader_parameter(&"spread", settings.x)
	_reference_material.set_shader_parameter(&"grain", settings.y)
	var label: String = "spread=%s grain=%s empty=%s" % [settings.x, settings.y, empty]
	var forward: Array[PackedByteArray] = []
	var clear: PackedByteArray = _source(true).get_data()
	for reverse: bool in [false, true]:
		for step: int in range(LAST + 1):
			var k: int = LAST - step if reverse else step
			var progress: float = float(k) / LAST
			_preview_material.set_shader_parameter(MANUAL, progress)
			_export_material.set_shader_parameter(MANUAL, progress)
			_reference_material.set_shader_parameter(&"progress", progress)
			await RenderingServer.frame_post_draw
			var images: Array[Image] = [
				_reference_sprite.get_viewport().get_texture().get_image(),
				_preview.get_viewport_image(),
				_export_sprite.get_viewport().get_texture().get_image(),
			]
			var context: String = "%s k=%d reverse=%s" % [label, k, reverse]
			var frame: PackedByteArray = PackedByteArray()
			for i: int in range(images.size()):
				var image: Image = images[i]
				if image == null or image.get_size() != SIZE or image.get_format() != Image.FORMAT_RGBA8:
					printerr("Invalid RGBA8 capture ", context, " path=", i)
					return false
				var pixels: PackedByteArray = image.get_data()
				if i > 0 and not _matches(pixels, images[0].get_data()):
					printerr("Reference mismatch ", context, " path=", i, " error=", _max_error)
					return false
				if (empty or k == LAST) and pixels != clear:
					printerr("Expected transparent output ", context)
					return false
				if not empty and k == 0 and pixels != source.get_data():
					printerr("Expected intact source ", context)
					return false
				if not empty and k == LAST / 2 and (pixels == clear or pixels == source.get_data()):
					printerr("Expected partial disintegration ", context)
					return false
				frame.append_array(pixels)
			if reverse:
				if forward[k] != frame:
					printerr("Reverse mismatch ", context)
					return false
			else:
				forward.append(frame)
				if not empty and settings == Vector2.ONE and k % 24 == 0 and OS.get_cmdline_user_args().has("--write-screenshots"):
					if not _save(images[2], "disintegrate_%02d" % k):
						return false
	print("FREE_SPRITE ", label, " PASS forward=97 reverse=97")
	return true


func _matches(actual: PackedByteArray, expected: PackedByteArray) -> bool:
	if actual == expected:
		return true
	for i: int in range(actual.size()):
		_max_error = maxi(_max_error, absi(actual[i] - expected[i]))
		if _max_error > 1:
			return false
	return true


func _save(image: Image, name: String) -> bool:
	var path: String = "user://%s.png" % name
	var error: Error = image.save_png(path)
	if error != OK:
		printerr("Screenshot failed ", path, " ", error_string(error))
	return error == OK


func _settings(values: Vector4, uv: bool) -> void:
	for material: ShaderMaterial in [_preview_material, _export_material]:
		material.set_shader_parameter(&"l1_sprite_glow_radius", values.x / 128.0 if uv else values.x)
		material.set_shader_parameter(&"l1_sprite_glow_intensity", values.y)
		material.set_shader_parameter(&"l1_sprite_glow_rim", values.z)
		material.set_shader_parameter(&"l1_sprite_glow_pulse_depth", values.w)
	_reference_material.set_shader_parameter(&"radius", values.x)
	_reference_material.set_shader_parameter(&"intensity", values.y)
	_reference_material.set_shader_parameter(&"rim", values.z)
	_reference_material.set_shader_parameter(&"pulse", values.w)


func _glow() -> bool:
	for uv: bool in [true, false]:
		if not _setup(true, uv):
			return false
		for values: Vector4 in [Vector4(4, 0.83, 0, 0), Vector4(3, 0.55, 0.94, 0), PULSE, Vector4(1, 0.88, 0.52, 0.68)]:
			if not await _compare_glow(values, uv, "padded"):
				return false
		for input: String in ["empty", "clipped"]:
			if not await _compare_glow(PULSE, uv, input):
				return false
		_preview.free()
		_export_sprite.get_viewport().free()
		_reference_sprite.get_viewport().free()
	print("FREE_SPRITE sprite_glow pixels PASS max_error=%d/255" % _max_error)
	return await _benchmark()


func _compare_glow(values: Vector4, uv: bool, input: String) -> bool:
	_settings(values, uv)
	var source: Image = _source(input == "empty")
	if input == "clipped":
		source.fill_rect(Rect2i(0, 0, 8, 16), Color.WHITE)
	var texture: ImageTexture = ImageTexture.create_from_image(source)
	_preview.set_image(texture)
	_export_sprite.texture = texture
	_reference_sprite.texture = texture
	var first: Array[PackedByteArray] = []
	var label: String = "%s_%s_r%d" % ["uv" if uv else "texel", input, values.x]
	for step: int in range(3):
		var seconds: float = step * 0.5
		_preview_material.set_shader_parameter(&"gst_anim_time", seconds)
		_export_material.set_shader_parameter(&"gst_anim_time", seconds)
		_reference_material.set_shader_parameter(&"frozen_time", seconds)
		await RenderingServer.frame_post_draw
		var images: Array[Image] = [
			_reference_sprite.get_viewport().get_texture().get_image(),
			_preview.get_viewport_image(),
			_export_sprite.get_viewport().get_texture().get_image(),
		]
		for i: int in range(images.size()):
			var image: Image = images[i]
			var context: String = "%s t=%s path=%d" % [label, seconds, i]
			if image == null or image.get_size() != SIZE or image.get_format() != Image.FORMAT_RGBA8:
				printerr("Invalid RGBA8 capture ", context)
				return false
			var pixels: PackedByteArray = image.get_data()
			if i > 0 and not _matches(pixels, images[0].get_data()):
				printerr("Reference mismatch ", context, " error=", _max_error)
				return false
			if input == "empty":
				if pixels != source.get_data():
					printerr("Expected transparent output ", context)
					return false
				continue
			if image.get_pixel(20, 20) != source.get_pixel(20, 20):
				printerr("Opaque interior changed ", context)
				return false
			if step == 0:
				first.append(pixels)
			elif (first[i] == pixels) != (values.w == 0.0):
				printerr("Unexpected pulse behavior ", context)
				return false
		if OS.get_cmdline_user_args().has("--write-screenshots") and not _save(images[2], "glow_%s_%d" % [label, step]):
			return false
	print("FREE_SPRITE ", label, " PASS")
	return true


func _benchmark() -> bool:
	if DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED or Engine.max_fps != 0:
		printerr("Requires --disable-vsync and uncapped FPS")
		return false
	var viewport: SubViewport = SubViewport.new()
	viewport.size = SIZE * Vector2i(20, 16)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var batch: Node2D = Node2D.new()
	viewport.add_child(batch)
	var texture: ImageTexture = ImageTexture.create_from_image(_source(false))
	for y: int in range(16):
		for x: int in range(20):
			var sprite: Sprite2D = Sprite2D.new()
			sprite.centered = false
			sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			sprite.texture = texture
			sprite.position = Vector2(SIZE * Vector2i(x, y))
			sprite.use_parent_material = true
			batch.add_child(sprite)
	print("GLOW_BENCH ", RenderingServer.get_video_adapter_name(), " ", RenderingServer.get_current_rendering_method(), " ", viewport.size)
	# Scale fill rate separately with the same draw list to detect CPU or display caps.
	batch.material = _reference_material
	batch.scale = Vector2(0.5, 0.5)
	var control: Array[int] = await _measure(batch.material, &"frozen_time", 120)
	batch.scale = Vector2.ONE
	print("GLOW_BENCH quarter-area reference median_us=", _median(control))
	var reference: Array[int] = []
	var gst: Array[int] = []
	for run: int in range(3):
		for optimized: bool in [run == 1, run != 1]:
			batch.material = _export_material if optimized else _reference_material
			var uniform: StringName = &"gst_anim_time" if optimized else &"frozen_time"
			var samples: Array[int] = await _measure(batch.material, uniform, 600)
			print("GLOW_BENCH run=", run + 1, " path=", "GST" if optimized else "reference", " median_us=", _median(samples))
			if optimized:
				gst.append_array(samples)
			else:
				reference.append_array(samples)
	if _median(control) >= minf(_median(reference), _median(gst)):
		printerr("GLOW_BENCH inconclusive fill-rate control")
		return false
	var passed: bool = _median(gst) <= _median(reference)
	print("GLOW_BENCH pooled median_us GST=", _median(gst), " reference=", _median(reference), " PASS" if passed else " FAIL")
	return passed


func _median(samples: Array[int]) -> float:
	samples.sort()
	var middle: int = samples.size() >> 1
	return (samples[middle - 1] + samples[middle]) * 0.5


func _measure(material: ShaderMaterial, uniform: StringName, count: int) -> Array[int]:
	var samples: Array[int] = []
	var previous: int = 0
	for frame: int in range(120 + count):
		material.set_shader_parameter(uniform, float(frame % 120) / 60.0)
		await RenderingServer.frame_post_draw
		var now: int = Time.get_ticks_usec()
		if frame >= 120:
			samples.append(now - previous)
		previous = now
	return samples
