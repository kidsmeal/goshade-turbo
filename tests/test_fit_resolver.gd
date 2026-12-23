extends GSTTestBase

const RESOLVER = preload("res://addons/goshade_turbo/ui/gst_fit_resolver.gd")


func _texture(size: Vector2i, used: Rect2i) -> ImageTexture:
	var image: Image = Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	image.fill(Color.TRANSPARENT)
	image.fill_rect(used, Color.WHITE)
	return ImageTexture.create_from_image(image)


func test_texture_and_manual() -> void:
	var texture: ImageTexture = _texture(Vector2i(8, 8), Rect2i(2, 1, 4, 6))
	var seam: Dictionary = {}
	var result: Dictionary = RESOLVER.resolve(texture, GSTStack.FitMode.AUTO, Rect2(0, 0, 1, 1), false, seam)
	assert_eq(result.frame, Vector4(0, 0, 8, 8), "texture frame")
	assert_eq(result.rect, Vector4(0.25, 0.125, 0.5, 0.75), "texture bounds")
	assert_eq(seam.reads, 1, "one read")
	assert_eq(seam.scans, 1, "one scan")
	result = RESOLVER.resolve(texture, GSTStack.FitMode.MANUAL, Rect2(0.25, 0.25, 0.5, 0.5), false, seam)
	assert_eq(result.rect, Vector4(0.25, 0.25, 0.5, 0.5), "manual bounds")
	assert_eq(seam.reads, 0, "manual does not read")


func test_grid_region_and_snap() -> void:
	var sprite: Sprite2D = Sprite2D.new()
	sprite.texture = _texture(Vector2i(12, 10), Rect2i(5, 3, 2, 2))
	sprite.region_enabled = true
	sprite.region_rect = Rect2(3, 1, 8, 8)
	sprite.hframes = 2
	sprite.vframes = 2
	sprite.offset = Vector2(0.25, 0.75)
	var result: Dictionary = RESOLVER.resolve(sprite, GSTStack.FitMode.AUTO, Rect2(0, 0, 1, 1), true)
	assert_eq(result.frame, Vector4(-2, -1, 4, 4), "snapped frame")
	assert_eq(result.rect, Vector4(0.5, 0.5, 0.5, 0.5), "nonzero region origin")
	sprite.free()


func test_animation_atlas_and_deduplication() -> void:
	var backing: ImageTexture = _texture(Vector2i(16, 8), Rect2i(3, 2, 2, 3))
	var atlas: AtlasTexture = AtlasTexture.new()
	atlas.atlas = backing
	atlas.region = Rect2(2, 1, 4, 4)
	atlas.margin = Rect2(1, 2, 2, 3)
	var frames: SpriteFrames = SpriteFrames.new()
	frames.add_frame("default", atlas)
	frames.add_frame("default", atlas)
	frames.add_animation("other")
	frames.add_frame("other", atlas)
	var sprite: AnimatedSprite2D = AnimatedSprite2D.new()
	sprite.sprite_frames = frames
	var seam: Dictionary = {}
	var result: Dictionary = RESOLVER.resolve(sprite, GSTStack.FitMode.AUTO, Rect2(0, 0, 1, 1), false, seam)
	assert_eq(result.frame, Vector4(-3, -3.5, 6, 7), "atlas logical frame")
	assert_eq(result.rect, Vector4(2.0 / 6.0, 3.0 / 7.0, 2.0 / 6.0, 3.0 / 7.0), "atlas margin and region")
	assert_eq(seam.reads, 1, "backing deduplicated")
	assert_eq(seam.scans, 1, "frame deduplicated")
	sprite.free()


func test_fallbacks() -> void:
	var empty: ImageTexture = _texture(Vector2i(4, 4), Rect2i())
	var result: Dictionary = RESOLVER.resolve(empty, GSTStack.FitMode.AUTO)
	assert_eq(result.frame, Vector4.ZERO, "transparent identity")
	assert_false(String(result.reason).is_empty(), "fallback reason")
	var sprite: Sprite2D = Sprite2D.new()
	sprite.texture = empty
	sprite.hframes = 3
	result = RESOLVER.resolve(sprite, GSTStack.FitMode.MANUAL)
	assert_eq(result.frame, Vector4.ZERO, "fractional geometry identity")
	sprite.free()
	var atlas: AtlasTexture = AtlasTexture.new()
	atlas.atlas = empty
	var nested: AtlasTexture = AtlasTexture.new()
	nested.atlas = atlas
	result = RESOLVER.resolve(nested, GSTStack.FitMode.AUTO)
	assert_eq(result.frame, Vector4.ZERO, "nested atlas identity")
	result = RESOLVER.resolve(null, GSTStack.FitMode.AUTO)
	assert_eq(result.frame, Vector4.ZERO, "missing identity")


func test_atlas_clipping_zero_region_and_rejected_margin() -> void:
	var backing: ImageTexture = _texture(Vector2i(8, 8), Rect2i(0, 1, 3, 3))
	var atlas: AtlasTexture = AtlasTexture.new()
	atlas.atlas = backing
	atlas.region = Rect2(-2, 0, 6, 6)
	atlas.margin = Rect2(1, 1, 2, 2)
	var result: Dictionary = RESOLVER.resolve(atlas, GSTStack.FitMode.AUTO)
	assert_eq(result.rect, Vector4(0.375, 0.25, 0.375, 0.375), "clipped backing converted to logical frame")
	atlas.region = Rect2()
	atlas.margin = Rect2()
	result = RESOLVER.resolve(atlas, GSTStack.FitMode.AUTO)
	assert_eq(result.frame, Vector4(0, 0, 8, 8), "zero region uses backing size")
	assert_eq(result.rect, Vector4(0, 0.125, 0.375, 0.375), "zero region uses backing pixels")
	atlas.margin = Rect2(1, 1, 2, 2)
	result = RESOLVER.resolve(atlas, GSTStack.FitMode.AUTO)
	assert_eq(result.frame, Vector4.ZERO, "zero region and margin reject out of frame quad")
	assert_eq(result.reason, "Unsupported atlas geometry", "zero region and margin refusal reason")
	atlas.region = Rect2(0, 0, 4, 4)
	atlas.margin = Rect2(-1, 0, 0, 0)
	result = RESOLVER.resolve(atlas, GSTStack.FitMode.MANUAL)
	assert_eq(result.frame, Vector4.ZERO, "out of frame quad rejected")
	assert_false(String(result.reason).is_empty(), "geometry refusal reason")


func test_incompatible_and_unreadable_frames() -> void:
	var frames: SpriteFrames = SpriteFrames.new()
	frames.add_frame("default", _texture(Vector2i(4, 4), Rect2i(1, 1, 1, 1)))
	frames.add_animation("other")
	frames.add_frame("other", null)
	frames.add_frame("other", _texture(Vector2i(5, 4), Rect2i(1, 1, 1, 1)))
	var sprite: AnimatedSprite2D = AnimatedSprite2D.new()
	sprite.sprite_frames = frames
	var result: Dictionary = RESOLVER.resolve(sprite, GSTStack.FitMode.MANUAL)
	assert_eq(result.frame, Vector4.ZERO, "incompatible sizes refused without alpha reads")
	sprite.free()
	var texture: ImageTexture = _texture(Vector2i(4, 4), Rect2i(1, 1, 1, 1))
	var seam: Dictionary = {"read": func(_texture: Texture2D) -> Image: return null}
	result = RESOLVER.resolve(texture, GSTStack.FitMode.AUTO, Rect2(0, 0, 1, 1), false, seam)
	assert_eq(result.frame, Vector4.ZERO, "read failure identity")
	assert_false(String(result.reason).is_empty(), "read failure reason")
	seam = {"compressed": func(_image: Image) -> bool: return true, "decompress": func(_image: Image) -> int: return ERR_UNAVAILABLE}
	result = RESOLVER.resolve(texture, GSTStack.FitMode.AUTO, Rect2(0, 0, 1, 1), false, seam)
	assert_eq(result.frame, Vector4.ZERO, "decompression failure identity")
	assert_false(String(result.reason).is_empty(), "decompression failure reason")


func test_real_texture_and_input_unchanged() -> void:
	var texture: Texture2D = load("res://addons/goshade_turbo/assets/preview_default.png") as Texture2D
	assert_true(texture != null, "shipped texture loads")
	if texture == null:
		return
	var before: Image = texture.get_image()
	var bytes: PackedByteArray = before.get_data()
	var result: Dictionary = RESOLVER.resolve(texture, GSTStack.FitMode.AUTO)
	assert_false(result.frame == Vector4.ZERO, "shipped image resolved")
	assert_eq(texture.get_image().get_data(), bytes, "source image unchanged")



func test_union_distinct_frames_and_transparent_entries() -> void:
	var image: Image = Image.create(8, 4, false, Image.FORMAT_RGBA8)
	image.fill(Color.TRANSPARENT)
	image.set_pixel(1, 1, Color(1, 1, 1, 1.0 / 255.0))
	image.set_pixel(6, 2, Color.WHITE)
	var backing: ImageTexture = ImageTexture.create_from_image(image)
	var sprite: Sprite2D = Sprite2D.new()
	sprite.texture = backing
	sprite.hframes = 2
	var seam: Dictionary = {}
	var result: Dictionary = RESOLVER.resolve(sprite, GSTStack.FitMode.AUTO, Rect2(0, 0, 1, 1), false, seam)
	assert_eq(result.rect, Vector4(0.25, 0.25, 0.5, 0.5), "union includes nonzero alpha")
	assert_eq(seam.reads, 1, "one backing read for two cells")
	assert_eq(seam.scans, 2, "two distinct scans")
	sprite.free()
	var frames: SpriteFrames = SpriteFrames.new()
	frames.add_frame("default", _texture(Vector2i(4, 4), Rect2i()))
	frames.add_frame("default", _texture(Vector2i(4, 4), Rect2i(1, 2, 2, 1)))
	var animated: AnimatedSprite2D = AnimatedSprite2D.new()
	animated.sprite_frames = frames
	result = RESOLVER.resolve(animated, GSTStack.FitMode.AUTO)
	assert_eq(result.rect, Vector4(0.25, 0.5, 0.5, 0.25), "transparent frame skipped")
	animated.free()


func test_atlas_sprite_nonzero_source_origin() -> void:
	var backing: ImageTexture = _texture(Vector2i(16, 8), Rect2i(9, 3, 2, 2))
	var atlas: AtlasTexture = AtlasTexture.new()
	atlas.atlas = backing
	atlas.region = Rect2(2, 1, 8, 4)
	atlas.margin = Rect2(1, 1, 2, 2)
	var sprite: Sprite2D = Sprite2D.new()
	sprite.texture = atlas
	sprite.region_enabled = true
	sprite.region_rect = Rect2(5, 1, 4, 4)
	sprite.centered = false
	sprite.offset = Vector2(1.25, -0.75)
	var result: Dictionary = RESOLVER.resolve(sprite, GSTStack.FitMode.AUTO)
	assert_eq(result.frame, Vector4(1.25, -0.75, 4, 4), "uncentered frame")
	assert_eq(result.rect, Vector4(0.75, 0.5, 0.25, 0.5), "atlas source origin and backing clip")
	sprite.free()
