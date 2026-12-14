extends Node3D

## Video 1 hook shot: a holo trading card tilts left and right on a loop and
## the foil shine moves with the tilt. Run the scene (F6); it opens a 540x960
## window. Shader: holo_card.gdshader, exported from holo_card_stack.tres by
## export_holo.gd. The card Sprite2D renders with the shader into
## CardViewport at 10x the sprite size; Card3D shows that texture and tilts
## in front of a perspective camera. The script moves the rainbow bands
## (l1_offset) and the glare band (l3_offset) by the yaw, so the shine
## slides across the card as it turns.

const WINDOW_SIZE: Vector2i = Vector2i(540, 960)
## Max yaw and pitch in radians.
const MAX_YAW: float = 0.45
const MAX_PITCH: float = 0.1
## Band offset per radian of yaw, in the band layer's scaled space.
const BANDS_PER_YAW: float = 1.8
const GLARE_PER_YAW: float = 1.5
const GLARE_START: float = -0.35

@export var cycle_seconds: float = 4.0
@export var bob_height: float = 0.04

@onready var _viewport: SubViewport = $CardViewport
@onready var _card_2d: Sprite2D = $CardViewport/Card
@onready var _card_3d: Sprite3D = $Card3D
@onready var _material: ShaderMaterial = _card_2d.material as ShaderMaterial
var _time: float = 0.0


func _ready() -> void:
	if not Engine.is_editor_hint() and get_viewport() == get_tree().root:
		get_window().size = WINDOW_SIZE
		get_window().move_to_center()
	_card_3d.texture = _viewport.get_texture()
	_apply(0.0)


func _process(delta: float) -> void:
	_time = fmod(_time + delta, cycle_seconds)
	_apply(_time / cycle_seconds)


func _apply(k: float) -> void:
	var yaw: float = sin(k * TAU) * MAX_YAW
	var pitch: float = sin(k * TAU * 2.0 + 0.6) * MAX_PITCH
	_card_3d.rotation = Vector3(pitch, yaw, yaw * -0.05)
	_card_3d.position.y = sin(k * TAU * 2.0) * bob_height
	_material.set_shader_parameter("l1_offset", Vector2(yaw * BANDS_PER_YAW, pitch))
	_material.set_shader_parameter("l3_offset", Vector2(yaw * GLARE_PER_YAW + GLARE_START, pitch))
