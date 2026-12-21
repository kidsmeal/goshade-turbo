extends Node

## Export appends an _init assigning validated interactive bindings by input uniform.
## Wired-by: phase 7.
var bindings: Dictionary = {}

var _target: CanvasItem
var _material: ShaderMaterial
var _shader: Shader
var _history: Dictionary = {}


func _ready() -> void:
	_target = get_parent() as CanvasItem
	if not (_target is Sprite2D or _target is Control):
		_stop("Attach the animation Node under a Sprite2D or Control.")
		return
	if not _local_rect(_target).has_area():
		_stop("Give the animation target a nonzero size or texture.")
		return
	var original: ShaderMaterial = _target.material as ShaderMaterial
	if original == null or original.shader == null or _target.use_parent_material:
		_stop("Assign the exported ShaderMaterial directly to the animation target.")
		return
	_shader = original.shader
	if not _validate_inputs():
		return
	_material = original.duplicate(false) as ShaderMaterial
	_material.shader = _shader
	_target.material = _material
	_shader.changed.connect(_validate_inputs)


func _validate_inputs() -> bool:
	var inputs: Dictionary = {}
	for item: Dictionary in _shader.get_shader_uniform_list():
		if item.type == TYPE_FLOAT:
			inputs[item.name] = true
	for key: String in bindings:
		if not inputs.has(key):
			_stop("Missing float input %s. Re-export the shader and animation helper together." % key)
			return false
	return true


func _stop(reason: String) -> void:
	set_process(false)
	push_warning(reason)


func _process(delta: float) -> void:
	if get_parent() != _target or _target.material != _material or _target.use_parent_material or _material.shader != _shader:
		_stop("Animation target or material changed. Attach the matching helper again.")
		return
	var values: Dictionary = sample(_target, bindings, _history, delta)
	if values.is_empty():
		_stop("Give the animation target a nonzero size, scale and viewport.")
		return
	for key: String in values:
		_material.set_shader_parameter(key, values[key])


static func _local_rect(target: CanvasItem) -> Rect2:
	if target is Sprite2D:
		return (target as Sprite2D).get_rect()
	if target is Control:
		return Rect2(Vector2.ZERO, (target as Control).size)
	return Rect2()


## Wired-by: phase 6. Pass viewport coordinates or omit pointer for live mouse.
## Each target owns its history. Clear it when changing targets or bindings,
## resetting, pausing or resuming. Empty output means invalid geometry.
static func sample(target: CanvasItem, table: Dictionary, history: Dictionary,
		delta: float, pointer: Vector2 = Vector2.INF) -> Dictionary:
	var rect: Rect2 = _local_rect(target)
	if not rect.has_area() or not target.is_inside_tree():
		return {}
	var canvas: Transform2D = target.get_global_transform_with_canvas()
	var viewport: Rect2 = target.get_viewport_rect()
	if canvas.determinant() == 0 or not viewport.has_area():
		return {}
	var mouse: Vector2 = target.get_local_mouse_position() if pointer == Vector2.INF else canvas.affine_inverse() * pointer
	var center: Vector2 = canvas * rect.get_center()
	var velocity: Vector2 = Vector2.ZERO
	if delta > 0 and history.has("center"):
		velocity = (center - history.center) / delta
	history.center = center
	var previous: Dictionary = history.get("values", {})
	var values: Dictionary = {}
	for key: String in table:
		var binding: Dictionary = table[key]
		var raw: float
		match binding.source:
			"mouse_position":
				raw = _project((mouse - rect.get_center()) * 2 / rect.size, binding.mapping)
			"object_position":
				raw = _project((center - viewport.get_center()) * 2 / viewport.size, binding.mapping)
			"object_movement":
				raw = _project(velocity / binding.full_scale_speed, binding.mapping)
			"object_rotation":
				var angle: float = (target as Control).rotation if target is Control else (target as Sprite2D).rotation
				raw = wrapf(angle, -PI, PI) / PI
			_:
				continue
		var seconds: float = binding.smoothing
		if seconds > 0 and previous.has(key):
			raw = lerpf(previous[key], raw, 1.0 - exp(-delta / seconds))
		values[key] = raw
	history.values = values
	return values


static func _project(point: Vector2, mapping: String) -> float:
	var x: float = clampf(point.x, -1, 1)
	var y: float = clampf(point.y, -1, 1)
	match mapping:
		"both":
			return (x + y) / 2
		"proximity":
			return 1 - maxf(absf(x), absf(y))
		"y":
			return y
	return x
