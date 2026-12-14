extends Node2D

## Video 1 end card, drawn at 1080x1920: a white flash carried over from
## the finale's push-in, the GT logo slamming in with the holo shader on it,
## then the three text lines popping in one after another. The glare keeps
## sweeping across the logo and the last line pulses, so no frame is still.

const LOGO_REST: Vector2 = Vector2(540, 720)
const LOGO_SCALE: float = 0.55
const SLAM_SECONDS: float = 0.22
## Seconds at which each label pops in.
const POP_AT: Array[float] = [0.34, 0.52, 0.7]
const POP_SECONDS: float = 0.2
const GLARE_PERIOD: float = 0.9

@export var cycle_seconds: float = 2.4

var _time: float = 0.0
var _shake_rng: RandomNumberGenerator = RandomNumberGenerator.new()
@onready var _logo: Sprite2D = $Logo
@onready var _material: ShaderMaterial = _logo.material as ShaderMaterial
@onready var _labels: Array[Label] = [$Title, $Free, $Link]
@onready var _flash: ColorRect = $Flash


func _ready() -> void:
	if not Engine.is_editor_hint() and get_viewport() == get_tree().root:
		get_window().size = Vector2i(540, 960)
	for label: Label in _labels:
		label.pivot_offset = label.size / 2.0
	_apply(0.0)


func _process(delta: float) -> void:
	_time = fmod(_time + delta, cycle_seconds)
	_apply(_time)


func _apply(t: float) -> void:
	_shake_rng.seed = int(t * 30.0)
	var slam: float = clampf(t / SLAM_SECONDS, 0.0, 1.0)
	var landed: float = t - SLAM_SECONDS
	var shake: Vector2 = Vector2.ZERO
	if landed >= 0.0 and landed < 0.25:
		var amount: float = 18.0 * (1.0 - landed / 0.25)
		shake = Vector2(_shake_rng.randf_range(-amount, amount), _shake_rng.randf_range(-amount, amount))
	_logo.scale = Vector2.ONE * LOGO_SCALE * lerpf(2.6, 1.0, 1.0 - pow(1.0 - slam, 3.0))
	_logo.modulate.a = slam
	_logo.position = LOGO_REST + shake + Vector2(0.0, sin(t * 3.0) * 6.0 * float(landed > 0.0))
	_logo.rotation = lerpf(-0.25, 0.0, slam)
	_flash.color.a = 0.85 * (1.0 - clampf(t / 0.18, 0.0, 1.0))
	var sweep: float = fmod(t, GLARE_PERIOD) / GLARE_PERIOD
	_material.set_shader_parameter("l3_offset", Vector2(lerpf(-1.6, 1.4, sweep), 0.0))
	_material.set_shader_parameter("l1_offset", Vector2(t * 0.8, 0.0))
	for i: int in range(_labels.size()):
		var label: Label = _labels[i]
		var k: float = clampf((t - POP_AT[i]) / POP_SECONDS, 0.0, 1.0)
		label.modulate.a = k
		var s: float = lerpf(1.6, 1.0, _ease_out_back(k)) if k < 1.0 else 1.0
		if i == _labels.size() - 1 and k >= 1.0:
			s = 1.0 + 0.05 * sin((t - POP_AT[i]) * 9.0)
		label.scale = Vector2.ONE * s


static func _ease_out_back(x: float) -> float:
	var c1: float = 1.70158
	var c3: float = c1 + 1.0
	return 1.0 + c3 * pow(x - 1.0, 3.0) + c1 * pow(x - 1.0, 2.0)
