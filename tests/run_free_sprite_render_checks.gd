extends SceneTree

## Wired-by: none (standalone GPU test, see docs/TESTING.md).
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
	if OS.get_cmdline_user_args().slice(0, 2) != PackedStringArray(["--recipe", "disintegrate"]) or DisplayServer.get_name() == "headless":
		printerr("Requires a GPU session and -- --recipe disintegrate")
		quit(1)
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


func _setup() -> bool:
	var library: GSTLibrary = GSTLibrary.new()
	library.scan()
	var loaded: Dictionary = GSTStackIO.load(RECIPE, library)
	if not loaded.ok:
		printerr(loaded.reason)
		return false
	var sync: GSTCodegenResult = GSTMaterialSync.sync(loaded.stack, library, _preview_material, &"", Vector2(SIZE))
	if not sync.ok():
		printerr(sync.error)
		return false
	var written: Dictionary = GSTExport.write(loaded.stack, library, "user://gst_disintegrate_test.gdshader", true)
	if not written.ok:
		printerr(written.reason)
		return false
	_export_material = ResourceLoader.load(written.material_path, "", ResourceLoader.CACHE_MODE_IGNORE) as ShaderMaterial
	_reference_material.shader = load(REFERENCE) as Shader
	for material: ShaderMaterial in [_preview_material, _export_material, _reference_material]:
		if material == null or material.shader == null:
			printerr("Missing capture material or shader")
			return false
		# Capture straight RGBA without changing any saved shader.
		var shader: Shader = Shader.new()
		shader.code = material.shader.code.replace("shader_type canvas_item;", "shader_type canvas_item;\nrender_mode blend_disabled;")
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
					if images[2].save_png("user://disintegrate_%02d.png" % k) != OK:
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
