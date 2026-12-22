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
	suite.check_shared_transport()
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
	foil.animation.band_width = GSTAnimation.defaults(foil, "band_width", "manual")
	phase.coord.scroll = Vector2.LEFT
	result = doc.preview_sync.sync_preview(stack, library, &"", target.size)
	assert_true(result.ok(), result.error)
	view.configure(stack)
	view.paused = true
	view.manual["gst_anim_input_l3_band_width"] = 0.75
	view.update(target, doc.material, 1, Vector2(200, 50))
	assert_eq(doc.material.get_shader_parameter("gst_anim_time"), 1.0, "scroll paused")
	assert_eq(doc.material.get_shader_parameter("gst_anim_input_l1_phase_offset"), 1.0, "pointer live")
	assert_eq(doc.material.get_shader_parameter("gst_anim_input_l3_band_width"), 0.75, "Manual live")
	doc.teardown()
	target.free()


func check_shared_transport() -> void:
	var library: GSTLibrary = GSTLibrary.new()
	library.scan()
	var stack: GSTStack = GSTStackIO.load("res://addons/goshade_turbo/recipes/sprite_classic_holographic.tres", library).stack
	var phase: GSTLayer = stack.layers[1]
	phase.coord.scroll = Vector2.LEFT
	var area: VBoxContainer = VBoxContainer.new()
	var preview: GSTPreview = GSTPreview.new()
	area.add_child(preview)
	(Engine.get_main_loop() as SceneTree).root.add_child(area)
	preview.install_controls(area)
	var view: GSTPreviewAnimation = GSTPreviewAnimation.new()
	_bind_fresh(preview, view, stack, library)
	preview._interact.button_pressed = true
	preview._scrub.value = 2.25
	phase.animation.clear()
	var clock_stack: GSTStack = GSTStack.new()
	var clock: GSTLayer = GSTStackOps.add_layer(clock_stack, "generative/clock", GSTLayer.Kind.FIELD, false)
	clock_stack.output_color = clock.id
	for timed: GSTStack in [stack, stack, clock_stack, clock_stack, stack]:
		_bind_fresh(preview, view, timed, library)
		assert_true(preview.is_processing_animation() and view.uses_time, "processing without bindings")
		assert_true(preview._pause.visible and preview._scrub.visible and view.paused, "retained pause")
		assert_eq(preview.get_current_target_material().get_shader_parameter("gst_anim_time"), 2.25, "before draw")
		preview.advance(1.0)
		assert_eq(view.seconds, 2.25, "paused after regeneration")
	phase.coord.scroll = Vector2.ZERO
	_bind_fresh(preview, view, stack, library)
	assert_true(not preview.is_processing_animation() and not view.uses_time, "zero scroll hides toolbar")
	assert_true(not view.paused and view.seconds == 0.0, "final timed source removed")
	area.free()


func _bind_fresh(preview: GSTPreview, view: GSTPreviewAnimation, stack: GSTStack, library: GSTLibrary) -> void:
	var material: ShaderMaterial = ShaderMaterial.new()
	var result: GSTCodegenResult = GSTMaterialSync.sync(stack, library, material, &"", preview.get_target_rect_size())
	assert_true(result.ok(), result.error)
	preview.set_shader_material(material)
	preview.bind_animation(view, stack)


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
