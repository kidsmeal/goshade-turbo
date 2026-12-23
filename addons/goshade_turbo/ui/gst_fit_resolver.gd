@tool
class_name GSTFitResolver
extends RefCounted


## Resolves a texture or sprite without modifying its resources.
## Returns frame and rect as shader Vector4 values and a fallback reason.
## The seam is test-only; production callers leave it out.
## Wired-by: phase 6 preview and phase 7 Apply.
static func resolve(input: Variant, mode: int, manual: Rect2 = Rect2(0, 0, 1, 1), snap: bool = false, seam: Dictionary = {}) -> Dictionary:
	seam["reads"] = 0
	seam["scans"] = 0
	var frames: Array[Dictionary] = []
	var offset: Vector2 = Vector2.ZERO
	var centered: bool = false
	if input is Sprite2D:
		var sprite: Sprite2D = input
		offset = sprite.offset
		centered = sprite.centered
		if sprite.texture == null:
			return _fallback("Missing texture")
		var size: Vector2 = sprite.texture.get_size()
		var source: Rect2 = sprite.region_rect if sprite.region_enabled else Rect2(Vector2.ZERO, size)
		var cell: Vector2 = source.size / Vector2(sprite.hframes, sprite.vframes)
		if not _integer_rect(source) or cell.x != floor(cell.x) or cell.y != floor(cell.y) or cell.x <= 0 or cell.y <= 0:
			return _fallback("Unsupported frame geometry")
		for y: int in range(sprite.vframes):
			for x: int in range(sprite.hframes):
				frames.append({"texture": sprite.texture, "source": Rect2(source.position + Vector2(x, y) * cell, cell)})
	elif input is AnimatedSprite2D:
		var sprite: AnimatedSprite2D = input
		offset = sprite.offset
		centered = sprite.centered
		if sprite.sprite_frames == null:
			return _fallback("Missing sprite frames")
		for animation: StringName in sprite.sprite_frames.get_animation_names():
			for index: int in range(sprite.sprite_frames.get_frame_count(animation)):
				var texture: Texture2D = sprite.sprite_frames.get_frame_texture(animation, index)
				if texture != null:
					frames.append({"texture": texture, "source": Rect2(Vector2.ZERO, texture.get_size())})
	elif input is Texture2D:
		frames.append({"texture": input, "source": Rect2(Vector2.ZERO, input.get_size())})
	else:
		return _fallback("Missing or unsupported input")
	if frames.is_empty():
		return _fallback("Missing texture")
	var logical_size: Vector2 = Vector2.ZERO
	var images: Dictionary = {}
	var scans: Dictionary = {}
	var bounds: Rect2i = Rect2i()
	var has_bounds: bool = false
	for frame: Dictionary in frames:
		var texture: Texture2D = frame.texture
		var source: Rect2 = frame.source
		if texture is AtlasTexture and (texture as AtlasTexture).atlas is AtlasTexture:
			return _fallback("Nested atlas is unsupported")
		if not _integer_rect(source) or source.size.x <= 0 or source.size.y <= 0:
			return _fallback("Unsupported frame geometry")
		if logical_size == Vector2.ZERO:
			logical_size = source.size
		elif logical_size != source.size:
			return _fallback("Incompatible frame sizes")
		var backing: Texture2D = texture
		var region: Rect2 = Rect2(Vector2.ZERO, texture.get_size())
		var margin: Vector2 = Vector2.ZERO
		if texture is AtlasTexture:
			var atlas: AtlasTexture = texture
			backing = atlas.atlas
			if backing == null:
				return _fallback("Missing atlas texture")
			region = atlas.region
			if region.size == Vector2.ZERO:
				region = Rect2(Vector2.ZERO, backing.get_size())
			margin = atlas.margin.position
			if not _integer_rect(region) or not _integer_rect(atlas.margin) or region.size.x <= 0 or region.size.y <= 0:
				return _fallback("Unsupported atlas geometry")
			# Margins that place the drawn quad outside its logical frame are unproven.
			var drawn: Rect2 = Rect2(margin, region.size)
			if not Rect2(Vector2.ZERO, texture.get_size()).encloses(drawn):
				return _fallback("Unsupported atlas geometry")
		if mode != GSTStack.FitMode.AUTO:
			continue
		var key: Array = [backing.get_instance_id(), source, region, margin]
		if not scans.has(key):
			if not images.has(backing):
				seam["reads"] = int(seam["reads"]) + 1
				var read_image: Image = seam["read"].call(backing) if seam.has("read") else backing.get_image()
				if read_image == null or read_image.is_empty():
					return _fallback("Unreadable texture")
				read_image = read_image.duplicate()
				if seam["compressed"].call(read_image) if seam.has("compressed") else read_image.is_compressed():
					var error: int = seam["decompress"].call(read_image) if seam.has("decompress") else read_image.decompress()
					if error != OK:
						return _fallback("Texture decompression failed")
				images[backing] = read_image
			var image: Image = images[backing]
			var clipped: Rect2 = Rect2(source.position - margin, source.size).intersection(Rect2(Vector2.ZERO, region.size))
			clipped.position += region.position
			clipped = clipped.intersection(Rect2(Vector2.ZERO, Vector2(image.get_size())))
			seam["scans"] = int(seam["scans"]) + 1
			var local_used: Rect2i = Rect2i()
			if clipped.has_area():
				local_used = image.get_region(Rect2i(clipped)).get_used_rect()
				if local_used.has_area():
					local_used.position += Vector2i(clipped.position - region.position + margin - source.position)
			scans[key] = local_used
		var used: Rect2i = scans[key]
		if used.has_area():
			bounds = bounds.merge(used) if has_bounds else used
			has_bounds = true
	if mode == GSTStack.FitMode.AUTO and not has_bounds:
		return _fallback("No visible pixels")
	var origin: Vector2 = offset - logical_size * 0.5 if centered else offset
	if snap:
		origin = (origin + Vector2(0.5, 0.5)).floor()
	var fit: Rect2 = Rect2(Vector2(bounds.position) / logical_size, Vector2(bounds.size) / logical_size) if mode == GSTStack.FitMode.AUTO else manual
	return {"frame": Vector4(origin.x, origin.y, logical_size.x, logical_size.y), "rect": Vector4(fit.position.x, fit.position.y, fit.size.x, fit.size.y), "reason": ""}


static func _integer_rect(rect: Rect2) -> bool:
	return rect.position == rect.position.floor() and rect.size == rect.size.floor()


static func _fallback(reason: String) -> Dictionary:
	return {"frame": Vector4.ZERO, "rect": Vector4(0, 0, 1, 1), "reason": reason}

