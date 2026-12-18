extends SceneTree

## Named verification command:
## `godot --headless --path . -s res://tests/run_reserved_name_checks.gd`
##
## Compiles `shader_type canvas_item; uniform float <name>;` for every name in
## GSTReservedNames on the running engine. Each LANGUAGE_TOKENS name must fail
## to compile; an ENTRY_POINTS, BUILTIN_VARIABLES or BUILTIN_FUNCTIONS name either
## fails or is a documented built-in, and the names that compile are printed on the
## `RESERVED_NAMES compile_ok=` line. The CONTROL_NAMES must compile.
##
## A failing compile prints an engine `ERROR: Shader compilation failed.` line
## by design, so this runs apart from the unit wrapper (which treats any ERROR
## line as a failure); tests/test_exposed_names.gd runs it as a child process.

const CONTROL_NAMES: Array[String] = ["glow", "tint_strength", "edge_width", "Thickness2", "_x", "l", "lx", "coord", "time", "uv"]


func _initialize() -> void:
	var failures: Array[String] = []
	var compile_ok: Array[String] = []

	for token: String in GSTReservedNames.LANGUAGE_TOKENS:
		var compiles: bool = _compiles(token)
		print("RESERVED_NAME language %s %s" % [token, "COMPILES" if compiles else "fails"])
		if compiles:
			failures.append("language token %s compiles as a uniform name" % token)
			compile_ok.append(token)
	for builtin_name: String in GSTReservedNames.ENTRY_POINTS + GSTReservedNames.BUILTIN_VARIABLES + GSTReservedNames.BUILTIN_FUNCTIONS:
		var compiles: bool = _compiles(builtin_name)
		print("RESERVED_NAME builtin %s %s" % [builtin_name, "COMPILES" if compiles else "fails"])
		if compiles:
			compile_ok.append(builtin_name)
	for control: String in CONTROL_NAMES:
		var compiles: bool = _compiles(control)
		print("CONTROL_NAME %s %s" % [control, "compiles" if compiles else "FAILS"])
		if not compiles:
			failures.append("control name %s does not compile" % control)

	var seen: Dictionary = {}
	for godot_name: String in GSTReservedNames.godot_names():
		if seen.has(godot_name):
			failures.append("%s is listed twice" % godot_name)
		seen[godot_name] = true

	var version: Dictionary = Engine.get_version_info()
	print("RESERVED_NAMES engine=%s total=%d compile_ok=%s" % [version["string"], GSTReservedNames.godot_names().size(), str(compile_ok)])
	if failures.is_empty():
		print("run_reserved_name_checks: PASS, %d name(s) probed" % seen.size())
		quit(0)
	else:
		for failure: String in failures:
			print("RESERVED_NAME_FAIL %s" % failure)
		print("run_reserved_name_checks: FAIL, %d failure(s)" % failures.size())
		quit(1)


func _compiles(uniform_name: String) -> bool:
	return GSTShaderCompile.compiles("shader_type canvas_item;\nuniform float %s;\nvoid fragment() {\n}\n" % uniform_name)
