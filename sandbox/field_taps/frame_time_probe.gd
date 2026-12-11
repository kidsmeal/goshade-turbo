extends Control

## Frame-time probe for the field taps exit checks
## (docs/dev/RUNTIME_VERIFICATION_QUEUE.md). Disables vsync, sets the window
## to `resolution`, skips WARMUP_FRAMES, then prints one FRAMETIME line with
## the average frame time over MEASURE_FRAMES and quits:
## `godot --path . --rendering-driver opengl3 res://sandbox/field_taps/clouds_scene.tscn`
## Forward+: replace the driver flag with `--rendering-method forward_plus`.

const WARMUP_FRAMES: int = 120
const MEASURE_FRAMES: int = 600

@export var scene_label: String = ""
@export var resolution: Vector2i = Vector2i(1280, 720)

var _frame: int = 0
var _start_usec: int = 0


func _ready() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	get_window().size = resolution


func _process(_delta: float) -> void:
	_frame += 1
	if _frame == WARMUP_FRAMES:
		_start_usec = Time.get_ticks_usec()
	elif _frame == WARMUP_FRAMES + MEASURE_FRAMES:
		var average_ms: float = float(Time.get_ticks_usec() - _start_usec) / 1000.0 / float(MEASURE_FRAMES)
		print("FRAMETIME scene=%s gpu=\"%s\" renderer=%s driver=%s window=%s rect=%s frames=%d ms=%.3f fps=%.1f" % [
			scene_label,
			RenderingServer.get_video_adapter_name(),
			RenderingServer.get_current_rendering_method(),
			RenderingServer.get_current_rendering_driver_name(),
			get_window().size,
			size,
			MEASURE_FRAMES,
			average_ms,
			1000.0 / average_ms,
		])
		get_tree().quit()
