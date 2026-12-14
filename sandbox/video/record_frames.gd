extends SceneTree

## Records one loop of a video scene as a PNG sequence at a fixed frame rate:
## `godot --path . --rendering-driver opengl3 -s res://sandbox/video/record_frames.gd -- <scene> <out dir>`
## Defaults: holo_card_loop.tscn into sandbox/screenshots/holo_frames/. Steps the
## scene's _time directly, so the sequence matches the loop timing exactly.

const DEFAULT_SCENE: String = "res://sandbox/video/holo_card/holo_card_loop.tscn"
const DEFAULT_OUT: String = "res://sandbox/screenshots/holo_frames"
const FPS: float = 30.0
## TikTok and Shorts upload size, 9:16.
const SIZE: Vector2i = Vector2i(1080, 1920)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var lock_path: String = OS.get_user_data_dir().path_join(".recovery_mode_lock")
	if FileAccess.file_exists(lock_path):
		DirAccess.remove_absolute(lock_path)
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var scene_path: String = args[0] if args.size() > 0 else DEFAULT_SCENE
	var out_dir: String = args[1] if args.size() > 1 else DEFAULT_OUT
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))
	var viewport: SubViewport = SubViewport.new()
	viewport.size = SIZE
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var scene: Node = (load(scene_path) as PackedScene).instantiate()
	viewport.add_child(scene)
	await process_frame
	scene.set_process(false)
	var cycle: float = 0.0
	for key: String in ["cycle_seconds", "rest_seconds", "rise_seconds", "tilt_seconds", "drop_seconds", "idle_seconds", "hold_seconds"]:
		var value: Variant = scene.get(key)
		if value != null:
			cycle += float(value)
	var count: int = int(round(cycle * FPS))
	for i: int in range(count):
		scene.set("_time", float(i) / FPS - 1.0 / FPS)
		scene.call("_process", 1.0 / FPS)
		await process_frame
		await process_frame
		viewport.get_texture().get_image().save_png(out_dir.path_join("f%04d.png" % i))
	print("RECORD %d frames at %d fps to %s" % [count, int(FPS), out_dir])
	quit(0)
