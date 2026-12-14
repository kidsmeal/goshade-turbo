extends SceneTree

## Exports holo_card_stack.tres as holo_card.gdshader for holo_card_loop.tscn:
## `godot --headless --path . -s res://sandbox/video/holo_card/export_holo.gd`

const STACK: String = "res://sandbox/video/holo_card/holo_card_stack.tres"
const SHADER_OUT: String = "res://sandbox/video/holo_card/holo_card.gdshader"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var library: GSTLibrary = GSTLibrary.new()
	library.scan()
	var loaded: Dictionary = GSTStackIO.load(STACK, library)
	if not loaded["ok"]:
		print("EXPORT FAIL load: %s" % loaded["reason"])
		quit(1)
		return
	var written: Dictionary = GSTExport.write(loaded["stack"], library, SHADER_OUT, true)
	if not written["ok"]:
		print("EXPORT FAIL write: %s" % written["reason"])
		quit(1)
		return
	print("EXPORT PASS %s" % SHADER_OUT)
	quit(0)
