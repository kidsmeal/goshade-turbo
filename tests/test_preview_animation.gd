extends GSTTestBase


## SceneTree._initialize runs before the preview target can enter the tree.
func test_preview_animation() -> void:
	var path: String = "user://gst_preview_runner.gd"
	var runner: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	runner.store_string("""extends SceneTree

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var suite: GSTTestBase = load("res://tests/test_preview_animation.gd").new()
	suite.check_classic_preview_inputs_and_independent_time()
	suite.check_movement_resets()
	for failure: String in suite.failures:
		print(failure)
	print("Preview checks complete")
	quit(0 if suite.failures.is_empty() else 1)
""")
	runner.close()
	var output: Array = []
	var status: int = OS.execute(OS.get_executable_path(), PackedStringArray([
		"--headless", "--quit-after", "5", "--path", ProjectSettings.globalize_path("res://"),
		"-s", ProjectSettings.globalize_path(path),
	]), output, true)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var log_text: String = "".join(output)
	assert_true(status == 0 and log_text.contains("Preview checks complete")
			and not log_text.contains("ERROR:"), log_text)


func check_classic_preview_inputs_and_independent_time() -> void:
	var library: GSTLibrary = GSTLibrary.new()
	library.scan()
	var stack: GSTStack = GSTStackIO.load("res://addons/goshade_turbo/recipes/sprite_classic_holographic.tres", library).stack
	var phase: GSTLayer = stack.layers[1]
	var foil: GSTLayer = stack.layers[3]
	phase.animation.phase_offset = GSTAnimation.defaults(phase, "phase_offset", "mouse_position")
	foil.animation["foil_intensity"] = GSTAnimation.defaults(foil, "foil_intensity", "mouse_position")
	foil.animation.foil_intensity.mapping = "proximity"
	foil.animation["band_width"] = GSTAnimation.defaults(foil, "band_width", "time")
	var doc: GSTDocument = GSTDocument.new()
	doc.setup(stack, library, Callable(), Callable())
	var target: Control = Control.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(target)
	target.size = Vector2(200, 100)
	var view: GSTPreviewAnimation = doc.preview_animation
	view.interacting = true
	var result: GSTCodegenResult = doc.preview_sync.sync_preview(stack, library, &"", target.size)
	assert_true(result.ok() and GSTShaderCompile.compiles(result.code), "animated Classic compiles " + result.error)
	view.configure(stack)
	view.update(target, doc.material, 0, Vector2(100, 50))
	assert_eq(view.animated_base(phase, "phase_offset"), 0.0, "center")
	assert_eq(view.animated_base(foil, "foil_intensity"), 1.0, "center intensity")
	view.update(target, doc.material, 1, Vector2(200, 50))
	assert_eq(doc.material.get_shader_parameter("gst_anim_input_l1_phase_offset"), 1.0, "X")
	assert_true(is_equal_approx(view.animated_base(foil, "foil_intensity"), 0.7), "edge intensity")
	assert_true(is_equal_approx(view.animated_base(foil, "band_width"), 1.0), "independent pulse")
	view.update(target, doc.material, 0, Vector2(100, 50))
	assert_eq(view.animated_base(phase, "phase_offset"), 0.0, "returns to starting reflection")
	assert_true(not doc.is_dirty() and not doc.undo_redo.has_undo(), "view only")
	assert_true(not view.engine_motion, "Classic has no engine-only motion")
	phase.coord.scroll = Vector2.RIGHT
	view.configure(stack)
	assert_true(view.engine_motion, "scroll continues during pause")
	phase.coord.scroll = Vector2.ZERO
	var clock: GSTLayer = GSTLayer.new()
	clock.entry = "generative/clock"
	stack.layers.append(clock)
	view.configure(stack)
	assert_true(view.engine_motion, "Clock continues during pause")
	doc.teardown()
	target.free()


func check_movement_resets() -> void:
	var library: GSTLibrary = GSTLibrary.new()
	library.scan()
	var stack: GSTStack = GSTStackIO.load("res://addons/goshade_turbo/recipes/sprite_classic_holographic.tres", library).stack
	var phase: GSTLayer = stack.layers[1]
	phase.animation.phase_offset = GSTAnimation.defaults(phase, "phase_offset", "object_movement")
	var view: GSTPreviewAnimation = GSTPreviewAnimation.new()
	view.configure(stack)
	view.interacting = true
	var target: Control = Control.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(target)
	target.size = Vector2(100, 100)
	var material: ShaderMaterial = ShaderMaterial.new()
	var result: GSTCodegenResult = GSTMaterialSync.sync(stack, library, material, &"", target.size)
	assert_true(result.ok() and GSTShaderCompile.compiles(result.code), "movement compiles")
	for action: String in ["pause", "resume", "reset"]:
		view.update(target, material, 0.1)
		target.position.x += 50
		view.update(target, material, 0.1)
		assert_true(view.animated_base(phase, "phase_offset") > 0, "movement")
		if action == "reset":
			view.reset_transform()
		else:
			view.paused = action == "pause"
		target.position.x += 50
		view.update(target, material, 0.1)
		assert_eq(view.animated_base(phase, "phase_offset"), 0.0, action)
	target.free()
