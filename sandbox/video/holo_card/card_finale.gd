extends Node3D

## Video 1 finale: three plain cards slam up into a fan, turn holo one after
## another (white flash, punch, glare sweep), then all tilt with the foil
## moving while the camera pushes into the middle card. Same shader and
## SubViewport setup as holo_card_loop.tscn, one viewport per card, built
## in _ready. Motion runs to the last frame so the cut to the end card has
## no still frames.

const SHADER: Shader = preload("res://sandbox/video/holo_card/holo_card.gdshader")
const CARDS: Array[String] = [
	"res://sandbox/video/holo_card/card_left.png",
	"res://sandbox/video/holo_card/card.png",
	"res://sandbox/video/holo_card/card_right.png",
]
## Fan rest: x, y, roll per card (left, middle, right).
const FAN: Array[Vector3] = [Vector3(-0.33, -0.16, 0.2), Vector3(0.0, -0.04, 0.0), Vector3(0.33, -0.16, -0.2)]
const CARD_SCALE: float = 0.72
## Seconds at which each card turns holo, in FAN order.
const ACTIVATE: Array[float] = [0.42, 0.72, 1.02]
const SLAM_SECONDS: float = 0.28
const RISE_AT: float = 1.3
const PUSH_AT: float = 3.0
const MAX_YAW: float = 0.5
const BANDS_PER_YAW: float = 1.8
const GLARE_PER_YAW: float = 1.3
const GLARE_START: float = -0.35

@export var cycle_seconds: float = 3.6

var _time: float = 0.0
var _cards: Array[Sprite3D] = []
var _plain: Array[Texture2D] = []
var _holo: Array[ViewportTexture] = []
var _materials: Array[ShaderMaterial] = []
var _flash: ColorRect
@onready var _camera: Camera3D = $Camera


func _ready() -> void:
	if not Engine.is_editor_hint() and get_viewport() == get_tree().root:
		get_window().size = Vector2i(540, 960)
	for path: String in CARDS:
		var plain: Texture2D = load(path)
		var viewport: SubViewport = SubViewport.new()
		viewport.transparent_bg = true
		viewport.size = Vector2i(600, 840)
		viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		add_child(viewport)
		var sprite: Sprite2D = Sprite2D.new()
		sprite.texture = plain
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		sprite.position = Vector2(300, 420)
		sprite.scale = Vector2(10, 10)
		var material: ShaderMaterial = ShaderMaterial.new()
		material.shader = SHADER
		sprite.material = material
		viewport.add_child(sprite)
		var card: Sprite3D = Sprite3D.new()
		card.shaded = false
		card.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
		add_child(card)
		_cards.append(card)
		_plain.append(plain)
		_holo.append(viewport.get_texture())
		_materials.append(material)
	var layer: CanvasLayer = CanvasLayer.new()
	add_child(layer)
	_flash = ColorRect.new()
	_flash.color = Color(1, 1, 1, 0)
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_flash)
	_apply(0.0)


func _process(delta: float) -> void:
	_time = fmod(_time + delta, cycle_seconds)
	_apply(_time)


func _apply(t: float) -> void:
	var flash: float = 0.0
	var slam: float = clampf(t / SLAM_SECONDS, 0.0, 1.0)
	var rise: float = _ease_out_back(clampf((t - RISE_AT) / 0.3, 0.0, 1.0))
	var push: float = clampf((t - PUSH_AT) / (cycle_seconds - PUSH_AT), 0.0, 1.0)
	for i: int in range(_cards.size()):
		var card: Sprite3D = _cards[i]
		var since: float = t - ACTIVATE[i]
		var holo: bool = since >= 0.0
		card.texture = _holo[i] if holo else _plain[i]
		card.pixel_size = 0.00155 if holo else 0.0155
		card.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR if holo else BaseMaterial3D.TEXTURE_FILTER_NEAREST
		if holo and since < 0.12:
			flash = maxf(flash, 0.55 * (1.0 - since / 0.12))
		# Slam: from below the frame, staggered by card, overshooting.
		var k: float = _ease_out_back(clampf(slam * 1.25 - i * 0.12, 0.0, 1.0))
		var fan: Vector3 = FAN[i]
		var pos: Vector3 = Vector3(fan.x, lerpf(-2.2, fan.y, k), 0.01 * i)
		# Middle card rises toward the camera; side cards spread.
		if i == 1:
			pos += Vector3(0.0, 0.1, 0.25) * rise
		else:
			pos.x += signf(fan.x) * 0.1 * rise
		var punch: float = 1.0
		if holo and since < 0.22:
			punch = 1.0 + 0.25 * (1.0 - since / 0.22)
		card.position = pos
		card.scale = Vector3.ONE * CARD_SCALE * punch * (1.0 + 0.15 * rise * float(i == 1))
		var yaw: float = 0.0
		var pitch: float = 0.0
		if t > ACTIVATE[2]:
			var phase: float = (t - ACTIVATE[2]) * TAU / 1.1 + i * 1.3
			yaw = sin(phase) * MAX_YAW
			pitch = sin(phase * 2.0 + 0.6) * 0.1
		card.rotation = Vector3(pitch, yaw, fan.z * (1.0 - rise * 0.5))
		var glare: float = yaw * GLARE_PER_YAW + GLARE_START
		if holo and since < 0.35:
			# Activation sweep: the glare band crosses the whole card.
			glare = lerpf(-1.6, 1.2, since / 0.35)
		_materials[i].set_shader_parameter("l1_offset", Vector2(yaw * BANDS_PER_YAW, pitch))
		_materials[i].set_shader_parameter("l3_offset", Vector2(glare, pitch))
	# Push: the camera dives at the middle card; the last frames go white
	# into the end card.
	var dive: float = push * push
	_camera.position = Vector3(0.0, lerpf(0.0, 0.06, dive), lerpf(3.2, 0.9, dive))
	flash = maxf(flash, smoothstep(0.75, 1.0, push))
	_flash.color.a = flash


static func _ease_out_back(x: float) -> float:
	var c1: float = 1.70158
	var c3: float = c1 + 1.0
	return 1.0 + c3 * pow(x - 1.0, 3.0) + c1 * pow(x - 1.0, 2.0)
