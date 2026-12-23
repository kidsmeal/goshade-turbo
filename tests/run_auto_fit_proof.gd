extends SceneTree

const SIZE: Vector2i = Vector2i(64, 64)
const TOLERANCE: float = 0.02
const SHADER_PATH: String = "res://tests/fixtures/auto_fit/proof.gdshader"
var failures: int = 0
var matrix_name: String = ""


func _initialize() -> void:
	call_deferred("_run")


func _check(label: String, condition: bool, details: String = "") -> void:
	print("FIT_PROOF %s%s %s %s" % [matrix_name, label, "PASS" if condition else "FAIL", details])
	if not condition:
		failures += 1


func _close(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) <= TOLERANCE and absf(a.g - b.g) <= TOLERANCE and absf(a.b - b.b) <= TOLERANCE and absf(a.a - b.a) <= TOLERANCE


func _render(sprite: Node2D) -> Image:
	var viewport: SubViewport = SubViewport.new()
	viewport.size = SIZE
	viewport.transparent_bg = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	viewport.add_child(sprite)
	for frame: int in range(5):
		await process_frame
	var result: Image = viewport.get_texture().get_image()
	viewport.remove_child(sprite)
	viewport.queue_free()
	return result


func _run() -> void:
	print("FIT_ENV godot=%s method=%s driver=%s adapter=%s" % [Engine.get_version_info()["string"], RenderingServer.get_current_rendering_method(), RenderingServer.get_current_rendering_driver_name(), RenderingServer.get_video_adapter_name()])
	var shader: Shader = load(SHADER_PATH) as Shader
	_check("shader_load", shader != null)
	if shader == null:
		quit(1)
		return
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = shader
	matrix_name = "standalone_"
	await _geometry_matrix(material)
	matrix_name = "production_"
	var production: Shader = _production_matrix_shader()
	_check("matrix_shader", production != null)
	if production != null:
		var production_material: ShaderMaterial = ShaderMaterial.new()
		production_material.shader = production
		await _geometry_matrix(production_material)
	matrix_name = ""
	await _production_checks()
	print("FIT_PROOF SUMMARY fail=%d" % failures)
	quit(0 if failures == 0 else 1)


func _production_matrix_shader() -> Shader:
	var library: GSTLibrary = GSTLibrary.new()
	library.scan()
	var generator: GSTManifestEntry = GSTManifestEntry.new()
	generator.id = "generative/matrix_probe"
	generator.function = "matrix_probe"
	generator.coord = true
	generator.kind_out = GSTLayer.Kind.COLOR
	generator.code = "vec4 matrix_probe(vec2 p) { return vec4(p, 0.0, 1.0); }\n"
	library.add_entry(generator)
	for offset: int in range(2):
		var tap: GSTManifestEntry = GSTManifestEntry.new()
		tap.id = "filter/matrix_probe_%d" % offset
		tap.function = "matrix_probe_tap_%d" % offset
		tap.kind_out = GSTLayer.Kind.COLOR
		tap.inputs = [{"name": "source", "kind": GSTLayer.Kind.COLOR}]
		tap.samples_source = true
		tap.taps = 1
		tap.code = "GST_OUT = GST_SAMPLE(GST_UV + GST_TEXEL * %s);\n" % ("1.0" if offset == 0 else "0.0")
		library.add_entry(tap)
	var stack: GSTStack = GSTStack.new()
	stack.fit_mode = GSTStack.FitMode.AUTO
	var base: GSTLayer = GSTStackOps.add_layer(stack, generator.id, GSTLayer.Kind.COLOR, true)
	var inner: GSTLayer = GSTStackOps.add_layer(stack, "filter/matrix_probe_0", GSTLayer.Kind.COLOR, false)
	inner.slots["source"] = base.id
	inner.unit = &"texel"
	var outer: GSTLayer = GSTStackOps.add_layer(stack, "filter/matrix_probe_1", GSTLayer.Kind.COLOR, false)
	outer.slots["source"] = inner.id
	outer.unit = &"texel"
	stack.output_color = outer.id
	stack.output_alpha = &"none"
	var generated: GSTCodegenResult = GSTCodegen.generate_result(stack, library)
	_check("matrix_generate", generated.ok(), generated.error)
	if not generated.ok():
		return null
	var output: String = "COLOR = vec4(l%s.rgb, 1.0);" % outer.id
	_check("matrix_capture_anchor", generated.code.count(output) == 1)
	if generated.code.count(output) != 1:
		return null
	var capture: String = "COLOR = source_mode ? texture(TEXTURE, UV) : (tap_mode ? texture(TEXTURE, UV + TEXTURE_PIXEL_SIZE) : vec4(l%s.rg, l%s.r - l%s.r, texture(TEXTURE, UV).a));" % [base.id, outer.id, base.id]
	var code: String = generated.code.replace("shader_type canvas_item;", "shader_type canvas_item;\nrender_mode unshaded, blend_disabled;\nuniform bool source_mode = false;\nuniform bool tap_mode = false;")
	code = code.replace(output, capture)
	var shader: Shader = Shader.new()
	shader.code = code
	return shader


func _geometry_matrix(material: ShaderMaterial) -> void:
	var image: Image = Image.create(8, 8, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.3, 0.5, 0.7, 1.0))
	var texture: ImageTexture = ImageTexture.create_from_image(image)
	var sprite: Sprite2D = Sprite2D.new()
	sprite.texture = texture
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.centered = false
	sprite.position = Vector2(16, 16)
	sprite.material = material
	sprite.set_instance_shader_parameter("gst_fit_frame", Vector4(0, 0, 8, 8))
	sprite.set_instance_shader_parameter("gst_fit_rect", Vector4(0.25, 0.25, 0.5, 0.5))
	var render: Image = await _render(sprite)
	var value: Color = render.get_pixel(18, 18)
	_check("generator", _close(value, Color(0.125, 0.125, 0.25, 1)), "pixel=%s" % value)
	sprite.flip_h = true
	render = await _render(sprite)
	value = render.get_pixel(21, 18)
	_check("flip_h", _close(value, Color(0.125, 0.125, 0.25, 1)), "pixel=%s" % value)
	sprite.flip_h = false
	sprite.set_instance_shader_parameter("gst_fit_frame", Vector4.ZERO)
	render = await _render(sprite)
	value = render.get_pixel(18, 18)
	_check("identity", _close(value, Color(0.3125, 0.3125, 0.125, 1)), "pixel=%s" % value)
	await _equivalence_checks(material)
	await _reset_checks(material, texture)
	await _reset_control_checks(material, texture)
	await _tap_sample_checks(material)
	await _source_checks(material)
	await _offset_checks(material, texture)
	await _sheet_checks(material)
	await _animation_checks(material)
	await _atlas_checks(material)
	await _persistence_checks(material, texture)
	await _mapping_matrix(material)
	sprite.free()


func _production_checks() -> void:
	var library: GSTLibrary = GSTLibrary.new()
	library.scan()
	var entry: GSTManifestEntry = GSTManifestEntry.new()
	entry.id = "generative/fit_proof"
	entry.function = "fit_proof"
	entry.coord = true
	entry.kind_out = GSTLayer.Kind.COLOR
	entry.code = "vec4 fit_proof(vec2 p) { return vec4(p, 0.0, 1.0); }\n"
	library.add_entry(entry)
	var tap: GSTManifestEntry = GSTManifestEntry.new()
	tap.id = "filter/fit_proof"
	tap.function = "fit_proof_tap"
	tap.kind_out = GSTLayer.Kind.COLOR
	tap.inputs = [{"name": "source", "kind": GSTLayer.Kind.COLOR}]
	tap.samples_source = true
	tap.taps = 1
	tap.code = "GST_OUT = GST_SAMPLE(GST_UV + GST_TEXEL * 0.25);\n"
	library.add_entry(tap)
	for nested: bool in [false, true]:
		var stack: GSTStack = GSTStack.new()
		stack.fit_mode = GSTStack.FitMode.AUTO
		var base: GSTLayer = GSTStackOps.add_layer(stack, entry.id, GSTLayer.Kind.COLOR, true)
		stack.output_color = base.id
		if nested:
			var inner: GSTLayer = GSTStackOps.add_layer(stack, tap.id, GSTLayer.Kind.COLOR, false)
			inner.slots["source"] = base.id
			inner.unit = &"texel"
			var outer: GSTLayer = GSTStackOps.add_layer(stack, tap.id, GSTLayer.Kind.COLOR, false)
			outer.slots["source"] = inner.id
			outer.unit = &"texel"
			stack.output_color = outer.id
		var generated: GSTCodegenResult = GSTCodegen.generate_result(stack, library)
		_check("production_generate_%s" % nested, generated.ok(), generated.error)
		if not generated.ok():
			continue
		var shader: Shader = Shader.new()
		shader.code = generated.code
		var material: ShaderMaterial = ShaderMaterial.new()
		material.shader = shader
		var image: Image = Image.create(8, 8, false, Image.FORMAT_RGBA8)
		image.fill(Color.WHITE)
		var sprite: Sprite2D = Sprite2D.new()
		sprite.texture = ImageTexture.create_from_image(image)
		sprite.centered = false
		sprite.position = Vector2(16, 16)
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		sprite.material = material
		sprite.set_instance_shader_parameter("gst_fit_frame", Vector4(0, 0, 8, 8))
		sprite.set_instance_shader_parameter("gst_fit_rect", Vector4(0.25, 0.25, 0.5, 0.5))
		for h: bool in [false, true]:
			for v: bool in [false, true]:
				sprite.flip_h = h
				sprite.flip_v = v
				var result: Image = await _render(sprite)
				var valid: bool = true
				for y: int in range(2, 6):
					for x: int in range(2, 6):
						var expected: Vector2 = (Vector2(7 - x if h else x, 7 - y if v else y) + Vector2(0.5, 0.5)) / 8.0
						expected = (expected - Vector2(0.25, 0.25)) / 0.5
						if nested:
							expected += Vector2(0.125, 0.125)
						expected = expected.clamp(Vector2.ZERO, Vector2.ONE)
						valid = valid and _close(result.get_pixel(16 + x, 16 + y), Color(expected.x, expected.y, 0.0, 1.0))
				_check("production_pixels_nested_%s_h_%s_v_%s" % [nested, h, v], valid)
		sprite.flip_h = false
		sprite.flip_v = false
		sprite.set_instance_shader_parameter("gst_fit_frame", Vector4.ZERO)
		var identity: Image = await _render(sprite)
		var identity_coord: float = 0.3125 + (0.0625 if nested else 0.0)
		_check("production_identity_%s" % nested, _close(identity.get_pixel(18, 18), Color(identity_coord, identity_coord, 0, 1)))
		var backing: Image = Image.create(16, 16, false, Image.FORMAT_RGBA8)
		backing.fill(Color.WHITE)
		var atlas: AtlasTexture = AtlasTexture.new()
		atlas.atlas = ImageTexture.create_from_image(backing)
		atlas.region = Rect2(4, 6, 4, 4)
		atlas.margin = Rect2(1, 1, 4, 4)
		sprite.texture = atlas
		sprite.set_instance_shader_parameter("gst_fit_frame", Vector4(0, 0, 8, 8))
		var atlas_result: Image = await _render(sprite)
		var atlas_coord: float = 0.125 + (0.125 if nested else 0.0)
		_check("production_atlas_%s" % nested, _close(atlas_result.get_pixel(18, 18), Color(atlas_coord, atlas_coord, 0, 1)), "pixel=%s" % atlas_result.get_pixel(18, 18))
		sprite.free()


func _bounds(image: Image) -> Rect2i:
	return image.get_used_rect()


func _atlas_checks(material: ShaderMaterial) -> void:
	var backing: Image = Image.create(16, 16, false, Image.FORMAT_RGBA8)
	backing.fill(Color(0.4, 0.6, 0.8, 1.0))
	var atlas: AtlasTexture = AtlasTexture.new()
	atlas.atlas = ImageTexture.create_from_image(backing)
	atlas.region = Rect2(4, 8, 4, 4)
	atlas.margin = Rect2(1, 1, 4, 4)
	var sprite: Sprite2D = Sprite2D.new()
	sprite.texture = atlas
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.centered = false
	sprite.position = Vector2(16, 16)
	sprite.material = material
	sprite.set_instance_shader_parameter("gst_fit_frame", Vector4(0, 0, 8, 8))
	sprite.set_instance_shader_parameter("gst_fit_rect", Vector4(0, 0, 1, 1))
	for flip_h: bool in [false, true]:
		for flip_v: bool in [false, true]:
			sprite.flip_h = flip_h
			sprite.flip_v = flip_v
			var result: Image = await _render(sprite)
			var bounds: Rect2i = _bounds(result)
			var contained: bool = Rect2i(16, 16, 8, 8).encloses(bounds)
			print("FIT_PROOF atlas_bounds flip_h=%s flip_v=%s bounds=%s contained=%s" % [flip_h, flip_v, bounds, contained])
			if contained and bounds.size == Vector2i(4, 4):
				var coord: Vector2 = (Vector2(bounds.position) + Vector2(0.5, 0.5) - Vector2(16, 16)) / 8.0
				if flip_h:
					coord.x = 1.0 - coord.x
				if flip_v:
					coord.y = 1.0 - coord.y
				var pixel: Color = result.get_pixelv(bounds.position)
				_check("atlas_coord_%s_%s" % [flip_h, flip_v], _diagnostic_pixels(result, bounds, Vector2(16, 16), Vector2(8, 8), Vector4(0, 0, 1, 1), flip_h, flip_v, 0.125), "pixel=%s expected=%s" % [pixel, coord])
			if not flip_h and not flip_v:
				_check("atlas_unflipped_containment", contained and bounds.size == Vector2i(4, 4))
			elif not contained:
				sprite.set_instance_shader_parameter("gst_fit_frame", Vector4.ZERO)
				var identity: Image = await _render(sprite)
				_check("atlas_flipped_identity_%s_%s" % [flip_h, flip_v], identity.get_pixelv(bounds.position).a > 0.9)
				sprite.set_instance_shader_parameter("gst_fit_frame", Vector4(0, 0, 8, 8))
	sprite.free()


func _persistence_checks(material: ShaderMaterial, texture: Texture2D) -> void:
	var scene: Node2D = Node2D.new()
	var a: Sprite2D = Sprite2D.new()
	a.name = "A"
	a.texture = texture
	a.material = material
	scene.add_child(a)
	a.owner = scene
	var b: Sprite2D = Sprite2D.new()
	b.name = "B"
	var padded_b: Image = Image.create(8, 8, false, Image.FORMAT_RGBA8)
	padded_b.fill(Color.TRANSPARENT)
	padded_b.fill_rect(Rect2i(2, 2, 4, 4), Color.WHITE)
	b.texture = ImageTexture.create_from_image(padded_b)
	b.material = material
	scene.add_child(b)
	b.owner = scene
	a.set_instance_shader_parameter("gst_fit_frame", Vector4(0, 0, 8, 8))
	a.set_instance_shader_parameter("gst_fit_rect", Vector4(0.25, 0.25, 0.5, 0.5))
	b.set_instance_shader_parameter("gst_fit_frame", Vector4(1, 2, 8, 8))
	b.set_instance_shader_parameter("gst_fit_rect", Vector4(0, 0, 1, 1))
	var packed: PackedScene = PackedScene.new()
	_check("scene_pack", packed.pack(scene) == OK)
	var path: String = "user://auto_fit_proof.tscn"
	_check("scene_save", ResourceSaver.save(packed, path) == OK)
	var loaded: PackedScene = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	var restored: Node = loaded.instantiate()
	var restored_a: Sprite2D = restored.get_node("A") as Sprite2D
	var restored_b: Sprite2D = restored.get_node("B") as Sprite2D
	_check("shared_material_reload", restored_a.material == restored_b.material)
	_check("instance_a_reload", restored_a.get_instance_shader_parameter("gst_fit_frame") == Vector4(0, 0, 8, 8) and restored_a.get_instance_shader_parameter("gst_fit_rect") == Vector4(0.25, 0.25, 0.5, 0.5))
	_check("instance_b_reload", restored_b.get_instance_shader_parameter("gst_fit_frame") == Vector4(1, 2, 8, 8))
	restored.remove_child(restored_a)
	restored.remove_child(restored_b)
	restored_a.centered = false
	restored_b.centered = false
	restored_a.position = Vector2(16, 16)
	restored_b.position = Vector2(16, 16)
	restored_a.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	restored_b.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var image_a: Image = await _render(restored_a)
	var image_b: Image = await _render(restored_b)
	_check("shared_material_distinct_render_a", _close(image_a.get_pixel(18, 18), Color(0.125, 0.125, 0.25, 1)), "pixel=%s" % image_a.get_pixel(18, 18))
	_check("shared_material_distinct_render_b", _close(image_b.get_pixel(18, 18), Color(0.1875, 0.0625, 0.125, 1)), "pixel=%s" % image_b.get_pixel(18, 18))
	restored_a.free()
	restored_b.free()
	restored.free()
	scene.free()


func _sheet_checks(material: ShaderMaterial) -> void:
	var sheet: Image = Image.create(24, 16, false, Image.FORMAT_RGBA8)
	sheet.fill(Color.WHITE)
	var sprite: Sprite2D = Sprite2D.new()
	sprite.texture = ImageTexture.create_from_image(sheet)
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.centered = false
	sprite.position = Vector2(16, 16)
	sprite.region_enabled = true
	sprite.region_rect = Rect2(0, 0, 24, 16)
	sprite.hframes = 3
	sprite.vframes = 2
	sprite.material = material
	sprite.set_instance_shader_parameter("gst_fit_frame", Vector4(0, 0, 8, 8))
	sprite.set_instance_shader_parameter("gst_fit_rect", Vector4(0.25, 0.25, 0.5, 0.5))
	for frame_index: int in range(6):
		sprite.frame = frame_index
		var result: Image = await _render(sprite)
		var pixel: Color = result.get_pixel(18, 18)
		_check("sheet_frame_%d" % frame_index, _diagnostic_pixels(result, Rect2i(16, 16, 8, 8), Vector2(16, 16), Vector2(8, 8), Vector4(0.25, 0.25, 0.5, 0.5), false, false, 0.25), "pixel=%s" % pixel)
	sprite.free()


func _animation_checks(material: ShaderMaterial) -> void:
	var backing: Image = Image.create(24, 24, false, Image.FORMAT_RGBA8)
	backing.fill(Color.WHITE)
	var texture: ImageTexture = ImageTexture.create_from_image(backing)
	var frames: SpriteFrames = SpriteFrames.new()
	frames.add_animation("other")
	for index: int in range(2):
		var atlas: AtlasTexture = AtlasTexture.new()
		atlas.atlas = texture
		atlas.region = Rect2(4 + 8 * index, 8 * index, 4, 4)
		atlas.margin = Rect2(1 + index, 1, 4, 4)
		frames.add_frame("default", atlas)
		frames.add_frame("other", atlas)
	var sprite: AnimatedSprite2D = AnimatedSprite2D.new()
	sprite.sprite_frames = frames
	sprite.centered = false
	sprite.position = Vector2(16, 16)
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.material = material
	sprite.set_instance_shader_parameter("gst_fit_frame", Vector4(0, 0, 8, 8))
	sprite.set_instance_shader_parameter("gst_fit_rect", Vector4(0, 0, 1, 1))
	for animation: StringName in [&"default", &"other"]:
		sprite.animation = animation
		for index: int in range(2):
			sprite.frame = index
			var result: Image = await _render(sprite)
			var bounds: Rect2i = result.get_used_rect()
			var pixel: Color = result.get_pixelv(bounds.position)
			var expected: Vector2 = (Vector2(bounds.position) + Vector2(0.5, 0.5) - Vector2(16, 16)) / 8.0
			_check("animation_%s_%d" % [animation, index], bounds.size == Vector2i(4, 4) and _diagnostic_pixels(result, bounds, Vector2(16, 16), Vector2(8, 8), Vector4(0, 0, 1, 1), false, false, 0.125), "bounds=%s pixel=%s" % [bounds, pixel])
	sprite.free()


func _source_checks(material: ShaderMaterial) -> void:
	var image: Image = Image.create(8, 8, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.25, 0.5, 0.75, 0.5))
	var sprite: Sprite2D = Sprite2D.new()
	sprite.texture = ImageTexture.create_from_image(image)
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.centered = false
	sprite.position = Vector2(16, 16)
	sprite.material = material
	sprite.set_instance_shader_parameter("gst_fit_frame", Vector4(0, 0, 8, 8))
	sprite.set_instance_shader_parameter("gst_fit_rect", Vector4(0.25, 0.25, 0.5, 0.5))
	material.set_shader_parameter("source_mode", true)
	var result: Image = await _render(sprite)
	var pixel: Color = result.get_pixel(18, 18)
	var all_source: bool = true
	for y: int in range(16, 24):
		for x: int in range(16, 24):
			all_source = all_source and _close(result.get_pixel(x, y), Color(0.25, 0.5, 0.75, 0.5))
	_check("source_alpha_all", all_source, "pixel=%s" % pixel)
	material.set_shader_parameter("source_mode", false)
	sprite.free()


func _offset_checks(material: ShaderMaterial, texture: Texture2D) -> void:
	var sprite: Sprite2D = Sprite2D.new()
	sprite.texture = texture
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.centered = true
	sprite.offset = Vector2(0.25, 0.25)
	sprite.position = Vector2(20, 20)
	sprite.material = material
	var snap: bool = OS.get_cmdline_user_args().has("--snap")
	sprite.set_instance_shader_parameter("gst_fit_frame", Vector4(-4, -4, 8, 8) if snap else Vector4(-3.75, -3.75, 8, 8))
	sprite.set_instance_shader_parameter("gst_fit_rect", Vector4(0.25, 0.25, 0.5, 0.5))
	var result: Image = await _render(sprite)
	var pixel: Color = result.get_pixel(18, 18)
	_check("centered_fractional_offset", _close(pixel, Color(0.125, 0.125, 0.25, 1) if snap else Color(0.0625, 0.0625, 0.25, 1)), "snap=%s pixel=%s" % [snap, pixel])
	sprite.free()


func _equivalence_checks(material: ShaderMaterial) -> void:
	var padded: Image = Image.create(8, 8, false, Image.FORMAT_RGBA8)
	padded.fill(Color.TRANSPARENT)
	padded.fill_rect(Rect2i(2, 2, 4, 4), Color.WHITE)
	var cropped: Image = Image.create(4, 4, false, Image.FORMAT_RGBA8)
	cropped.fill(Color.WHITE)
	var sprite: Sprite2D = Sprite2D.new()
	sprite.centered = false
	sprite.position = Vector2(16, 16)
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.material = material
	sprite.texture = ImageTexture.create_from_image(padded)
	sprite.set_instance_shader_parameter("gst_fit_frame", Vector4(0, 0, 8, 8))
	sprite.set_instance_shader_parameter("gst_fit_rect", Vector4(0.25, 0.25, 0.5, 0.5))
	var padded_result: Image = await _render(sprite)
	sprite.texture = ImageTexture.create_from_image(cropped)
	sprite.set_instance_shader_parameter("gst_fit_frame", Vector4(0, 0, 4, 4))
	sprite.set_instance_shader_parameter("gst_fit_rect", Vector4(0, 0, 1, 1))
	var cropped_result: Image = await _render(sprite)
	var matches: bool = true
	for y: int in range(4):
		for x: int in range(4):
			matches = matches and _close(padded_result.get_pixel(18 + x, 18 + y), cropped_result.get_pixel(16 + x, 16 + y))
	_check("padded_cropped_all_pixels", matches)
	sprite.free()


func _reset_checks(material: ShaderMaterial, texture: Texture2D) -> void:
	var sprite: Sprite2D = Sprite2D.new()
	sprite.texture = texture
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.centered = false
	sprite.position = Vector2(16, 16)
	sprite.material = material
	var viewport: SubViewport = SubViewport.new()
	viewport.size = SIZE
	viewport.transparent_bg = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	viewport.add_child(sprite)
	for frame: int in range(5):
		await process_frame
	var initial: Image = viewport.get_texture().get_image()
	_check("no_overrides_identity", _diagnostic_pixels(initial, Rect2i(16, 16, 8, 8), Vector2(16, 16), Vector2(8, 8), Vector4(0, 0, 1, 1), false, false, 0.125) and _property_names(sprite).is_empty() and _default_state(sprite))
	sprite.set_instance_shader_parameter("gst_fit_frame", Vector4(0, 0, 8, 8))
	sprite.set_instance_shader_parameter("gst_fit_rect", Vector4(0.25, 0.25, 0.5, 0.5))
	for frame: int in range(5):
		await process_frame
	var active: Image = viewport.get_texture().get_image()
	_check("stale_override_active", _close(active.get_pixel(18, 18), Color(0.125, 0.125, 0.25, 1)))
	sprite.set_instance_shader_parameter("gst_fit_frame", Vector4.ZERO)
	sprite.set_instance_shader_parameter("gst_fit_rect", Vector4(0, 0, 1, 1))
	for frame: int in range(5):
		await process_frame
	var reset: Image = viewport.get_texture().get_image()
	_check("reset_effective_identity", _diagnostic_pixels(reset, Rect2i(16, 16, 8, 8), Vector2(16, 16), Vector2(8, 8), Vector4(0, 0, 1, 1), false, false, 0.125), "pixel=%s" % reset.get_pixel(18, 18))
	var packed: PackedScene = PackedScene.new()
	packed.pack(sprite)
	var state: SceneState = packed.get_state()
	for index: int in range(state.get_node_property_count(0)):
		print("FIT_PROOF reset_property %s=%s" % [state.get_node_property_name(0, index), state.get_node_property_value(0, index)])
	_check("reset_defaults", _default_state(sprite), "properties=%s" % [_property_names(sprite)])
	_check("reset_reload_defaults", await _reload_defaults(sprite))
	viewport.queue_free()


func _property_names(node: Node) -> Array[String]:
	var packed: PackedScene = PackedScene.new()
	packed.pack(node)
	var state: SceneState = packed.get_state()
	var result: Array[String] = []
	for index: int in range(state.get_node_property_count(0)):
		var name: String = state.get_node_property_name(0, index)
		if name.begins_with("instance_shader_parameters/"):
			result.append(name)
	return result


func _default_state(node: CanvasItem) -> bool:
	if node.get_instance_shader_parameter("gst_fit_frame") != Vector4.ZERO or node.get_instance_shader_parameter("gst_fit_rect") != Vector4(0, 0, 1, 1):
		return false
	var packed: PackedScene = PackedScene.new()
	packed.pack(node)
	var state: SceneState = packed.get_state()
	for index: int in range(state.get_node_property_count(0)):
		var name: String = state.get_node_property_name(0, index)
		var value: Variant = state.get_node_property_value(0, index)
		if name == "instance_shader_parameters/gst_fit_frame" and value != Vector4.ZERO:
			return false
		if name == "instance_shader_parameters/gst_fit_rect" and value != Vector4(0, 0, 1, 1):
			return false
	return true


func _reload_defaults(node: Sprite2D) -> bool:
	var packed: PackedScene = PackedScene.new()
	packed.pack(node)
	var path: String = "user://auto_fit_reset.tscn"
	if ResourceSaver.save(packed, path) != OK:
		return false
	var loaded: PackedScene = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	var restored: Sprite2D = loaded.instantiate() as Sprite2D
	root.add_child(restored)
	var result: bool = _default_state(restored)
	root.remove_child(restored)
	var rendered: Image = await _render(restored)
	result = result and _diagnostic_pixels(rendered, Rect2i(16, 16, 8, 8), Vector2(16, 16), Vector2(8, 8), Vector4(0, 0, 1, 1), false, false, 0.125)
	restored.free()
	return result


func _reset_control_checks(material: ShaderMaterial, texture: Texture2D) -> void:
	var unrelated: ShaderMaterial = ShaderMaterial.new()
	var shader: Shader = Shader.new()
	shader.code = "shader_type canvas_item; void fragment() { COLOR = texture(TEXTURE, UV); }"
	unrelated.shader = shader
	var off: ShaderMaterial = ShaderMaterial.new()
	off.shader = shader
	for prior_name: String in ["null", "unrelated", "off"]:
		var prior: Material = {"null": null, "unrelated": unrelated, "off": off}[prior_name]
		var sprite: Sprite2D = Sprite2D.new()
		sprite.texture = texture
		sprite.material = prior
		root.add_child(sprite)
		await process_frame
		var prior_frame: Variant = sprite.get_instance_shader_parameter("gst_fit_frame")
		var prior_rect: Variant = sprite.get_instance_shader_parameter("gst_fit_rect")
		_check("control_untouched_%s" % prior_name, _property_names(sprite).is_empty() and not prior_frame is Vector4 and not prior_rect is Vector4, "frame=%s rect=%s properties=%s" % [prior_frame, prior_rect, _property_names(sprite)])
		sprite.material = material
		sprite.set_instance_shader_parameter("gst_fit_frame", Vector4(0, 0, 8, 8))
		sprite.set_instance_shader_parameter("gst_fit_rect", Vector4(0.25, 0.25, 0.5, 0.5))
		sprite.set_instance_shader_parameter("gst_fit_frame", Vector4.ZERO)
		sprite.set_instance_shader_parameter("gst_fit_rect", Vector4(0, 0, 1, 1))
		sprite.material = prior
		await process_frame
		_check("control_restored_%s" % prior_name, sprite.material == prior and _property_names(sprite).is_empty() and sprite.get_instance_shader_parameter("gst_fit_frame") == Vector4.ZERO and sprite.get_instance_shader_parameter("gst_fit_rect") == Vector4(0, 0, 1, 1), "frame=%s rect=%s properties=%s" % [sprite.get_instance_shader_parameter("gst_fit_frame"), sprite.get_instance_shader_parameter("gst_fit_rect"), _property_names(sprite)])
		sprite.material = material
		await process_frame
		_check("control_refit_%s" % prior_name, _default_state(sprite), "properties=%s" % [_property_names(sprite)])
		sprite.set_instance_shader_parameter("gst_fit_frame", Vector4(1, 2, 8, 8))
		sprite.set_instance_shader_parameter("gst_fit_rect", Vector4(0.1, 0.2, 0.5, 0.5))
		sprite.material = prior
		await process_frame
		_check("hidden_nondefault_%s" % prior_name, _property_names(sprite).is_empty(), "properties=%s frame=%s rect=%s" % [_property_names(sprite), sprite.get_instance_shader_parameter("gst_fit_frame"), sprite.get_instance_shader_parameter("gst_fit_rect")])
		var hidden_packed: PackedScene = PackedScene.new()
		hidden_packed.pack(sprite)
		var hidden_path: String = "user://auto_fit_hidden.tscn"
		_check("hidden_save_%s" % prior_name, ResourceSaver.save(hidden_packed, hidden_path) == OK)
		var hidden_loaded: PackedScene = ResourceLoader.load(hidden_path, "", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
		var hidden: Sprite2D = hidden_loaded.instantiate() as Sprite2D
		root.add_child(hidden)
		await process_frame
		_check("hidden_reload_%s" % prior_name, _property_names(hidden).is_empty() and not hidden.get_instance_shader_parameter("gst_fit_frame") is Vector4 and not hidden.get_instance_shader_parameter("gst_fit_rect") is Vector4)
		hidden.material = material
		await process_frame
		_check("hidden_reload_refit_%s" % prior_name, _default_state(hidden))
		hidden.free()
		sprite.free()
	var explicit: Sprite2D = Sprite2D.new()
	explicit.texture = texture
	explicit.material = material
	root.add_child(explicit)
	explicit.set_instance_shader_parameter("gst_fit_frame", Vector4(1, 2, 8, 8))
	explicit.set_instance_shader_parameter("gst_fit_rect", Vector4(0.1, 0.2, 0.5, 0.5))
	var old_frame: Variant = explicit.get_instance_shader_parameter("gst_fit_frame")
	var old_rect: Variant = explicit.get_instance_shader_parameter("gst_fit_rect")
	explicit.set_instance_shader_parameter("gst_fit_frame", Vector4(0, 0, 8, 8))
	explicit.set_instance_shader_parameter("gst_fit_rect", Vector4(0.25, 0.25, 0.5, 0.5))
	explicit.set_instance_shader_parameter("gst_fit_frame", old_frame)
	explicit.set_instance_shader_parameter("gst_fit_rect", old_rect)
	var packed: PackedScene = PackedScene.new()
	packed.pack(explicit)
	var path: String = "user://auto_fit_explicit.tscn"
	_check("undo_nondefault_save", ResourceSaver.save(packed, path) == OK)
	var loaded: PackedScene = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	var restored: Sprite2D = loaded.instantiate() as Sprite2D
	root.add_child(restored)
	_check("undo_nondefault_reload", restored.get_instance_shader_parameter("gst_fit_frame") == old_frame and restored.get_instance_shader_parameter("gst_fit_rect") == old_rect)
	restored.free()
	explicit.free()


func _tap_sample_checks(material: ShaderMaterial) -> void:
	var image: Image = Image.create(8, 8, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.0, 0.0, 0.0, 1.0))
	image.set_pixel(3, 3, Color(0.25, 0.5, 0.75, 1.0))
	var sprite: Sprite2D = Sprite2D.new()
	sprite.texture = ImageTexture.create_from_image(image)
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.centered = false
	sprite.position = Vector2(16, 16)
	sprite.material = material
	sprite.set_instance_shader_parameter("gst_fit_frame", Vector4(0, 0, 8, 8))
	sprite.set_instance_shader_parameter("gst_fit_rect", Vector4(0.25, 0.25, 0.5, 0.5))
	material.set_shader_parameter("tap_mode", true)
	var result: Image = await _render(sprite)
	var pixel: Color = result.get_pixel(18, 18)
	_check("nested_texture_tap", _close(pixel, Color(0.25, 0.5, 0.75, 1)), "pixel=%s" % pixel)
	material.set_shader_parameter("tap_mode", false)
	sprite.free()


func _diagnostic_pixels(image: Image, bounds: Rect2i, origin: Vector2, size: Vector2, fit: Vector4, flip_h: bool, flip_v: bool, tap_delta: float) -> bool:
	for y: int in range(bounds.position.y, bounds.end.y):
		for x: int in range(bounds.position.x, bounds.end.x):
			var coord: Vector2 = (Vector2(x + 0.5, y + 0.5) - origin) / size
			if flip_h:
				coord.x = 1.0 - coord.x
			if flip_v:
				coord.y = 1.0 - coord.y
			coord = (coord - Vector2(fit.x, fit.y)) / Vector2(fit.z, fit.w)
			var expected: Color = Color(clampf(coord.x, 0.0, 1.0), clampf(coord.y, 0.0, 1.0), tap_delta, 1.0)
			if not _close(image.get_pixel(x, y), expected):
				print("FIT_DETAIL mismatch pos=%s actual=%s expected=%s" % [Vector2i(x, y), image.get_pixel(x, y), expected])
				return false
	return true


func _mapping_matrix(material: ShaderMaterial) -> void:
	var image: Image = Image.create(16, 16, false, Image.FORMAT_RGBA8)
	image.fill(Color.WHITE)
	var backing: ImageTexture = ImageTexture.create_from_image(image)
	var plain: Sprite2D = Sprite2D.new()
	plain.texture = backing
	plain.centered = false
	plain.position = Vector2(16, 16)
	plain.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	plain.material = material
	plain.set_instance_shader_parameter("gst_fit_frame", Vector4(0, 0, 16, 16))
	plain.set_instance_shader_parameter("gst_fit_rect", Vector4(0.25, 0.25, 0.5, 0.5))
	for h: bool in [false, true]:
		for v: bool in [false, true]:
			plain.flip_h = h
			plain.flip_v = v
			var result: Image = await _render(plain)
			_check("plain_all_%s_%s" % [h, v], _diagnostic_pixels(result, Rect2i(16, 16, 16, 16), Vector2(16, 16), Vector2(16, 16), Vector4(0.25, 0.25, 0.5, 0.5), h, v, 0.125))
	plain.free()
	var layouts: Array[Rect2] = [Rect2(1, 1, 4, 4), Rect2(0, 2, 3, 5), Rect2(3, 0, 5, 3)]
	var regions: Array[Rect2] = [Rect2(4, 6, 4, 4), Rect2(3, 5, 5, 3), Rect2(6, 4, 3, 5)]
	var frames: SpriteFrames = SpriteFrames.new()
	for layout_index: int in range(layouts.size()):
		var atlas: AtlasTexture = AtlasTexture.new()
		atlas.atlas = backing
		atlas.region = regions[layout_index]
		atlas.margin = layouts[layout_index]
		frames.add_frame("default", atlas)
	var anim: AnimatedSprite2D = AnimatedSprite2D.new()
	anim.sprite_frames = frames
	anim.centered = true
	anim.offset = Vector2(1, 2)
	anim.position = Vector2(24, 24)
	anim.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	anim.material = material
	anim.set_instance_shader_parameter("gst_fit_frame", Vector4(-3, -2, 8, 8))
	anim.set_instance_shader_parameter("gst_fit_rect", Vector4(0.25, 0.25, 0.5, 0.5))
	for index: int in range(layouts.size()):
		anim.frame = index
		for h: bool in [false, true]:
			for v: bool in [false, true]:
				anim.flip_h = h
				anim.flip_v = v
				var result: Image = await _render(anim)
				var bounds: Rect2i = result.get_used_rect()
				var contained: bool = Rect2i(21, 22, 8, 8).encloses(bounds)
				print("FIT_BOUNDS layout=%d h=%s v=%s bounds=%s contained=%s" % [index, h, v, bounds, contained])
				_check("animated_atlas_all_%d_%s_%s" % [index, h, v], contained and bounds.size == Vector2i(regions[index].size) and _diagnostic_pixels(result, bounds, Vector2(21, 22), Vector2(8, 8), Vector4(0.25, 0.25, 0.5, 0.5), h, v, 0.25))
	anim.free()
	var zero: AtlasTexture = AtlasTexture.new()
	zero.atlas = backing
	var sprite: Sprite2D = Sprite2D.new()
	sprite.texture = zero
	sprite.centered = false
	sprite.position = Vector2(16, 16)
	sprite.material = material
	sprite.set_instance_shader_parameter("gst_fit_frame", Vector4(0, 0, 16, 16))
	sprite.set_instance_shader_parameter("gst_fit_rect", Vector4(0, 0, 1, 1))
	var zero_result: Image = await _render(sprite)
	_check("atlas_zero_region_all", zero_result.get_used_rect() == Rect2i(16, 16, 16, 16) and _diagnostic_pixels(zero_result, Rect2i(16, 16, 16, 16), Vector2(16, 16), Vector2(16, 16), Vector4(0, 0, 1, 1), false, false, 0.0625))
	sprite.free()
	var transformed: Sprite2D = Sprite2D.new()
	transformed.texture = backing
	transformed.centered = false
	transformed.position = Vector2(32, 16)
	transformed.rotation = PI / 2.0
	transformed.scale = Vector2(2, 1)
	transformed.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	transformed.material = material
	transformed.set_instance_shader_parameter("gst_fit_frame", Vector4(0, 0, 16, 16))
	transformed.set_instance_shader_parameter("gst_fit_rect", Vector4(0.25, 0.25, 0.5, 0.5))
	var rotated: Image = await _render(transformed)
	var transform_ok: bool = true
	for y: int in range(16, 48):
		for x: int in range(16, 32):
			var local: Vector2 = transformed.transform.affine_inverse() * Vector2(x + 0.5, y + 0.5)
			var coord: Vector2 = (local / 16.0 - Vector2(0.25, 0.25)) / 0.5
			transform_ok = transform_ok and _close(rotated.get_pixel(x, y), Color(clampf(coord.x, 0.0, 1.0), clampf(coord.y, 0.0, 1.0), 0.125, 1))
	_check("rotated_uneven_scale_all", transform_ok)
	transformed.free()
	var tap_image: Image = Image.create(16, 16, false, Image.FORMAT_RGBA8)
	for y: int in range(16):
		for x: int in range(16):
			tap_image.set_pixel(x, y, Color(float(x) / 16.0, float(y) / 16.0, 0.5, 1))
	var tap_atlas: AtlasTexture = AtlasTexture.new()
	tap_atlas.atlas = ImageTexture.create_from_image(tap_image)
	tap_atlas.region = Rect2(4, 6, 4, 4)
	tap_atlas.margin = Rect2(1, 1, 4, 4)
	var tap_sprite: Sprite2D = Sprite2D.new()
	tap_sprite.texture = tap_atlas
	tap_sprite.centered = false
	tap_sprite.position = Vector2(16, 16)
	tap_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	tap_sprite.material = material
	tap_sprite.set_instance_shader_parameter("gst_fit_frame", Vector4(0, 0, 8, 8))
	tap_sprite.set_instance_shader_parameter("gst_fit_rect", Vector4(0.25, 0.25, 0.5, 0.5))
	material.set_shader_parameter("tap_mode", true)
	var tap_result: Image = await _render(tap_sprite)
	var tap_ok: bool = true
	for y: int in range(4):
		for x: int in range(4):
			tap_ok = tap_ok and _close(tap_result.get_pixel(17 + x, 17 + y), tap_image.get_pixel(5 + x, 7 + y))
	_check("atlas_nonidentity_tap_all", tap_ok)
	material.set_shader_parameter("tap_mode", false)
	tap_sprite.free()
	print("FIT_UNIFORMS instance_vec4=2 declared_limit=16")
