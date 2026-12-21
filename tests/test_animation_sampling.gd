extends GSTTestBase

const Template: Script = preload("res://addons/goshade_turbo/runtime/gst_animation_template.gd")


class Card extends Control:
	var existing_state: int = 17


## The unit runner executes during SceneTree._initialize, before nodes can
## enter the tree. Run the samples after initialization in a child process.
func test_live_sampling() -> void:
	var path: String = "user://gst_sampling_runner.gd"
	var runner: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	runner.store_string("""extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var suite: GSTTestBase = load("res://tests/test_animation_sampling.gd").new()
	suite.run_sampling_checks()
	for failure: String in suite.failures:
		print(failure)
	print("Sampling checks complete")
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
	assert_true(status == 0 and log_text.contains("Sampling checks complete")
			and not log_text.contains("ERROR:"), log_text)
	assert_eq(log_text.count("WARNING: Animation target or material changed"), 1, "warn once on replacement")


func run_sampling_checks() -> void:
	_check_transformed_pointer_and_visual_center()
	_check_sprite_offset_velocity_rotation_and_reset()
	_check_independent_smoothing_across_frame_rates()
	_check_classic_runtime_material_ownership_and_refusals()


func _near(actual: float, expected: float) -> void:
	assert_true(absf(actual - expected) < 0.00001, "expected %s, got %s" % [expected, actual])


func _viewport() -> SubViewport:
	var view: SubViewport = SubViewport.new()
	view.size = Vector2i(400, 200)
	(Engine.get_main_loop() as SceneTree).root.add_child(view)
	return view


func _check_transformed_pointer_and_visual_center() -> void:
	var view: SubViewport = _viewport()
	var card: Control = Control.new()
	view.add_child(card)
	card.size = Vector2(100, 40)
	card.position = Vector2(180, 50)
	card.scale = Vector2(2, 1)
	card.rotation = PI / 2
	view.canvas_transform = Transform2D(0, Vector2(20, 0))
	var table: Dictionary = {}
	for mapping: String in ["x", "y", "both", "proximity"]:
		table[mapping] = {"source": "mouse_position", "mapping": mapping, "smoothing": 0}
		table["center_" + mapping] = {"source": "object_position", "mapping": mapping, "smoothing": 0}
	table.erase("center_proximity")
	var s: Dictionary = Template.sample(card, table, {}, 0, Vector2(180, 150))
	_near(s.proximity, 1)
	_near(s.center_x, -0.1)
	_near(s.center_y, 0.5)
	_near(s.center_both, 0.2)
	s = Template.sample(card, table, {}, 0, Vector2(190, 200))
	_near(s.proximity, 0.5)
	_near(s.both, 0)
	s = Template.sample(card, table, {}, 0, Vector2(210, 400))
	_near(s.x, 1)
	_near(s.y, -1)
	_near(s.both, 0)
	_near(s.proximity, 0)
	view.free()


func _check_sprite_offset_velocity_rotation_and_reset() -> void:
	var view: SubViewport = _viewport()
	var card: Sprite2D = Sprite2D.new()
	view.add_child(card)
	card.texture = ImageTexture.create_from_image(Image.create(80, 20, false, Image.FORMAT_RGBA8))
	card.offset = Vector2(30, 0)
	card.position = Vector2(200, 100)
	var history: Dictionary = {}
	var table: Dictionary = {
		"x": {"source": "mouse_position", "mapping": "x", "smoothing": 0},
		"angle": {"source": "object_rotation", "smoothing": 0},
		"motion": {"source": "object_movement", "mapping": "both", "full_scale_speed": 100, "smoothing": 0},
	}
	var s: Dictionary = Template.sample(card, table, history, 1, Vector2(250, 100))
	_near(s.x, 0.5)
	_near(s.motion, 0)
	card.position += Vector2(25, -25)
	_near(Template.sample(card, table, history, 0.5).motion, 0)
	card.position.x += 25
	_near(Template.sample(card, table, history, 0.5).motion, 0.25)
	_near(Template.sample(card, table, history, 0.5).motion, 0)
	card.position.x += 100
	_near(Template.sample(card, table, history, 0).motion, 0)
	_near(Template.sample(card, table, history, 1).motion, 0)
	card.rotation = PI * 0.99
	_near(Template.sample(card, table, history, 1).angle, 0.99)
	card.rotation = PI * 1.01
	_near(Template.sample(card, table, history, 1).angle, -0.99)
	card.rotation = -PI
	_near(Template.sample(card, table, history, 1).angle, -1)
	history.clear()
	card.rotation = -PI * 1.01
	s = Template.sample(card, table, history, 1)
	_near(s.angle, 0.99)
	_near(s.motion, 0)
	view.free()


func _check_independent_smoothing_across_frame_rates() -> void:
	var view: SubViewport = _viewport()
	var card: Control = Control.new()
	view.add_child(card)
	card.size = Vector2(100, 40)
	var table: Dictionary = {
		"slow": {"source": "mouse_position", "mapping": "x", "smoothing": 0.5},
		"instant": {"source": "mouse_position", "mapping": "x", "smoothing": 0},
	}
	for fps: int in [30, 120]:
		var history: Dictionary = {}
		_near(Template.sample(card, table, history, 0, Vector2.ZERO).slow, -1)
		var s: Dictionary = {}
		for frame: int in fps:
			s = Template.sample(card, table, history, 1.0 / fps, Vector2(100, 0))
		_near(s.slow, 1 - 2 * exp(-2))
		_near(s.instant, 1)
		history.clear()
		_near(Template.sample(card, table, history, 0, Vector2(100, 0)).slow, 1)
	view.free()


func _check_classic_runtime_material_ownership_and_refusals() -> void:
	var lib: GSTLibrary = GSTLibrary.new()
	lib.scan()
	var loaded: Dictionary = GSTStackIO.load("res://addons/goshade_turbo/recipes/sprite_classic_holographic.tres", lib)
	assert_true(loaded.ok, loaded.reason)
	var stack: GSTStack = loaded.stack
	var phase: GSTLayer = stack.layers[1]
	var binding: Dictionary = GSTAnimation.defaults(phase, "phase_offset", "object_rotation")
	phase.animation.phase_offset = binding
	var input: String = GSTUniformNames.animation_uniform(phase.id, "phase_offset", "input")
	var original: ShaderMaterial = ShaderMaterial.new()
	original.shader = Shader.new()
	original.shader.code = GSTCodegen.generate(stack, lib)
	assert_true(original.shader.get_shader_uniform_list().size() > 0, "Classic compiles")
	original.set_shader_parameter(input, 0.25)
	var view: SubViewport = _viewport()
	var cards: Array[Card] = []
	var unsupported: Node = Template.new()
	view.add_child(unsupported)
	assert_false(unsupported.is_processing(), "unsupported parent stops sampling")
	for i: int in 5:
		var card: Card = Card.new()
		cards.append(card)
		if i != 3:
			card.size = Vector2(100, 40)
		if i != 4:
			card.material = original
		card.rotation = i * PI / 2
		var helper: Node = Template.new()
		helper.bindings = {input: binding}
		if i == 2:
			helper.bindings["missing"] = binding
		card.add_child(helper)
		view.add_child(card)
		assert_eq(card.existing_state, 17, "parent script retained")
		if i < 2:
			assert_true(card.material != original and card.material.shader == original.shader, "private copy shares shader")
			helper._process(0.1)
			_near(card.material.get_shader_parameter(input), i * 0.5)
		else:
			assert_false(helper.is_processing(), "invalid helper stopped")
			assert_eq(card.material, null if i == 4 else original, "refusal leaves material untouched")
	var first: ShaderMaterial = cards[0].material
	cards[0].rotation = -PI / 2
	var driver: Node = cards[0].get_child(0)
	driver.call("_process", 0.1)
	_near(first.get_shader_parameter(input), -0.5)
	_near(cards[1].material.get_shader_parameter(input), 0.5)
	cards[0].material = original
	cards[0].rotation = 0
	driver.call("_process", 0.1)
	assert_false(driver.is_processing(), "replacement stops writes")
	_near(original.get_shader_parameter(input), 0.25)
	_near(first.get_shader_parameter(input), -0.5)
	view.free()
