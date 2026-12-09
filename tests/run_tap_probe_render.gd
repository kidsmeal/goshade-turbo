extends SceneTree

## Named verification command (field taps phase 1):
## `godot --path . --rendering-driver opengl3 -s res://tests/run_tap_probe_render.gd`
## Forward+: replace the driver flag with `--rendering-method forward_plus`.
##
## Not headless: the --headless dummy driver returns a null SubViewport image.
## Renders the probe shaders from tests/test_tap_probe_compile.gd at 128x128
## in a SubViewport with real GPU compilation, then asserts:
## - probe A1 and A2: column x = 0 reads the first ramp stop and x = 127 reads
##   the second within 0.02 per channel (tests the wrap clamp, design s10);
## - probe B (3 coord spaces, plain and nested): GSTRenderAssert.check passes.
## The renderer-side shader compiler prints a custom-function sampler error
## only on a real driver, so the run re-executes itself as a child process
## and fails on any "ERROR:" line, "SCRIPT ERROR" or "Parse error" in the
## child's combined output, same pattern as tests/run_codegen_tests.gd.
## Prints one "PROBE <name> PASS|FAIL <reasons>" line per probe.

const SELF_SCRIPT: String = "res://tests/run_tap_probe_render.gd"
const PROBES_SCRIPT: String = "res://tests/test_tap_probe_compile.gd"
const RAMP_FIXTURE_PATH: String = "res://tests/fixtures/tap_probe_ramp.tres"
const PREVIEW_IMAGE_PATH: String = "res://addons/goshade_turbo/assets/preview_default.png"
const VIEWPORT_SIZE: Vector2i = Vector2i(128, 128)
const SETTLE_FRAMES: int = 5
const RAMP_TOLERANCE: float = 0.02
const CHILD_ARG: String = "--tap-probe-child"

const RAMP_FIRST_STOP: Color = Color(1.0, 0.0, 0.0, 1.0)
const RAMP_SECOND_STOP: Color = Color(0.0, 0.0, 1.0, 1.0)


func _remove_stale_recovery_lock() -> void:
	var lock_path: String = OS.get_user_data_dir().path_join(".recovery_mode_lock")
	if FileAccess.file_exists(lock_path):
		DirAccess.remove_absolute(lock_path)
		print("removed stale %s (Godot's --import prerequisite leaves this on 4.4/4.6; see docs/TESTING.md)" % lock_path)


func _initialize() -> void:
	_remove_stale_recovery_lock()
	if OS.get_cmdline_user_args().has(CHILD_ARG):
		call_deferred("_run_probes")
	else:
		call_deferred("_run_parent")


func _run_parent() -> void:
	# The engine strips the flags it consumed (--path, --rendering-*) from
	# get_cmdline_args(), so the child's renderer comes from the parent's.
	var arguments: PackedStringArray = PackedStringArray([
		"--path", ProjectSettings.globalize_path("res://"),
		"--rendering-method", RenderingServer.get_current_rendering_method(),
		"--rendering-driver", RenderingServer.get_current_rendering_driver_name(),
		"-s", SELF_SCRIPT,
		"--", CHILD_ARG,
	])
	var output: Array = []
	var exit_code: int = OS.execute(OS.get_executable_path(), arguments, output, true)

	var combined_output: String = ""
	for chunk: Variant in output:
		combined_output += str(chunk)
	print(combined_output)

	var reasons: Array[String] = []
	if exit_code != 0:
		reasons.append("child process exit code %d" % exit_code)
	if combined_output.contains("SCRIPT ERROR"):
		reasons.append("output contains \"SCRIPT ERROR\"")
	if combined_output.contains("ERROR:"):
		reasons.append("output contains \"ERROR:\"")
	if combined_output.contains("Parse error"):
		reasons.append("output contains \"Parse error\"")

	_remove_stale_recovery_lock()
	if reasons.is_empty():
		print("run_tap_probe_render: PASS, child exit 0 and no error markers in output")
		quit(0)
	else:
		print("run_tap_probe_render: FAIL, %s" % ", ".join(reasons))
		quit(1)


func _run_probes() -> void:
	var probes: GDScript = load(PROBES_SCRIPT) as GDScript
	var ramp: Texture2D = load(RAMP_FIXTURE_PATH) as Texture2D
	var preview_image: Texture2D = load(PREVIEW_IMAGE_PATH) as Texture2D
	print("PROBE_ENV godot=%s method=%s driver=%s adapter=%s" % [
		Engine.get_version_info()["string"],
		RenderingServer.get_current_rendering_method(),
		RenderingServer.get_current_rendering_driver_name(),
		RenderingServer.get_video_adapter_name(),
	])

	var all_passed: bool = true
	if probes == null or ramp == null or preview_image == null:
		print("PROBE inputs FAIL [\"probe script, ramp fixture or preview image failed to load\"]")
		quit(1)
		return

	var ramp_probes: Dictionary = {
		"A1": probes.probe_a1_shader(),
		"A2": probes.probe_a2_shader(),
	}
	for probe_name: String in ramp_probes.keys():
		var image: Image = await _render(ramp_probes[probe_name], ramp, preview_image)
		var reasons: Array[String] = _ramp_reasons(image)
		all_passed = _report(probe_name, reasons) and all_passed

	for nested: bool in [false, true]:
		for space: String in [probes.SPACE_UV, probes.SPACE_SCREEN_UV, probes.SPACE_LOCAL]:
			var code: String = probes.probe_b_shader(space, nested)
			var image: Image = await _render(code, ramp, preview_image)
			var reasons: Array[String] = GSTRenderAssert.check(image)
			var probe_name: String = "B_%s%s" % [space, "_nested" if nested else ""]
			all_passed = _report(probe_name, reasons) and all_passed

	print("run_tap_probe_render child: %s" % ("PASS" if all_passed else "FAIL"))
	_remove_stale_recovery_lock()
	quit(0 if all_passed else 1)


func _report(probe_name: String, reasons: Array[String]) -> bool:
	print("PROBE %s %s %s" % [probe_name, "PASS" if reasons.is_empty() else "FAIL", reasons])
	return reasons.is_empty()


func _ramp_reasons(image: Image) -> Array[String]:
	var reasons: Array[String] = []
	if image == null or image.is_empty():
		reasons.append("image is null (readback failed)")
		return reasons
	var row: int = VIEWPORT_SIZE.y / 2
	var first: Color = image.get_pixel(0, row)
	var last: Color = image.get_pixel(VIEWPORT_SIZE.x - 1, row)
	if not _rgb_close(first, RAMP_FIRST_STOP, RAMP_TOLERANCE):
		reasons.append("x=0 read %s expected %s" % [first, RAMP_FIRST_STOP])
	if not _rgb_close(last, RAMP_SECOND_STOP, RAMP_TOLERANCE):
		reasons.append("x=%d read %s expected %s" % [VIEWPORT_SIZE.x - 1, last, RAMP_SECOND_STOP])
	return reasons


func _rgb_close(a: Color, b: Color, tolerance: float) -> bool:
	return absf(a.r - b.r) <= tolerance and absf(a.g - b.g) <= tolerance and absf(a.b - b.b) <= tolerance


func _render(shader_code: String, ramp: Texture2D, preview_image: Texture2D) -> Image:
	var viewport: SubViewport = SubViewport.new()
	viewport.size = VIEWPORT_SIZE
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)

	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = Shader.new()
	material.shader.code = shader_code
	material.set_shader_parameter("l1_ramp_texture_ramp", ramp)
	material.set_shader_parameter("l1_image_image", preview_image)
	material.set_shader_parameter("gst_rect_size", Vector2(VIEWPORT_SIZE))

	var target: ColorRect = ColorRect.new()
	target.set_anchors_preset(Control.PRESET_FULL_RECT)
	target.material = material
	viewport.add_child(target)

	for frame: int in range(SETTLE_FRAMES):
		await process_frame
	var image: Image = viewport.get_texture().get_image()
	viewport.queue_free()
	await process_frame
	return image
