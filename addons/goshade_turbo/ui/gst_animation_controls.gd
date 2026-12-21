@tool
class_name GSTAnimationControls
extends VBoxContainer

const PULSE_REASON: String = "A pulse is symmetric, so reversing it changes nothing."
const LABELS: Dictionary = {
	"source": "Animate by", "phase": "Phase offset", "idle": "Idle motion",
	"full_scale_speed": "Full-scale speed", "idle_phase": "Idle offset",
}
const HELP: Dictionary = {
	"source": "Choose what changes the base value before any layer link.",
	"mapping": "Both averages X and Y. Opposite directions cancel.",
	"speed": "Cycles per second. Zero holds the phase offset.",
	"idle_speed": "Idle cycles per second. Zero holds the idle offset.",
	"full_scale_speed": "Pixels per second for maximum movement input.",
	"smoothing": "Response time in seconds. Zero responds immediately.",
	"amount": "Fraction of the parameter range. Negative values move toward the minimum.",
	"sensitivity": "Fraction of the parameter range at full input. Negative values invert the input.",
}

var toggle: Button
var _proxy: GSTAnimationProxy
var _warning: Label
var _animated_base: Label
var _editors: Dictionary = {}
var _zero_span: bool


func setup(editor: EditorProperty, layer: GSTLayer, param: String, expanded: Dictionary, build: Callable) -> void:
	_proxy = GSTAnimationProxy.new(layer, param)
	var bounds: Dictionary = GSTManifestEntry.param_range(layer.get_param_schema(param), layer.unit)
	_zero_span = bounds.max <= bounds.min
	var line: HBoxContainer = editor.get_parent()
	line.get_parent().add_child(self)
	line.get_parent().move_child(self, line.get_index() + 1)
	toggle = Button.new()
	toggle.text = "Animate"
	toggle.toggle_mode = true
	toggle.tooltip_text = "Show animation settings for %s." % editor.get_label()
	line.add_child(toggle)
	if _zero_span:
		_note("Animation requires a maximum greater than the minimum.")
		return
	toggle.set_pressed_no_signal(expanded.get(param, layer.animation.has(param)))
	visible = toggle.button_pressed
	toggle.toggled.connect(func(open: bool) -> void:
		expanded[param] = open
		visible = open
	)
	var binding: Dictionary = layer.animation.get(param, {})
	for info: Dictionary in _proxy.settings():
		var key: String = info.name
		var label: String = LABELS.get(key, key.left(1).to_upper() + key.substr(1).replace("_", " "))
		var description: String = HELP.get(key, label)
		if key == "mapping" and binding.source == "mouse_position":
			description += " Proximity peaks at the center and reaches zero at the edge."
		var setting: EditorProperty = build.call(self, "animation", _proxy, info, label, description)
		_editors[key] = setting
		if _pulse_reverse(key):
			_note(PULSE_REASON)
	if not binding.is_empty():
		_warning = _note("Clamping at the parameter limits flattens part of this motion.")
		_animated_base = _note("Animated base (before links)")
		refresh_warning()


func _pulse_reverse(key: String) -> bool:
	if key == "reverse":
		return _proxy.layer.animation[_proxy.param_name].waveform == "pulse"
	return key == "idle_reverse" and not GSTManifestEntry.is_cyclic(_proxy.layer.get_param_schema(_proxy.param_name))


func set_blocked(blocked: bool) -> void:
	toggle.disabled = _zero_span or blocked
	for key: String in _editors:
		(_editors[key] as EditorProperty).set_read_only(blocked or _pulse_reverse(key))


func _note(message: String) -> Label:
	var label: Label = Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.text = message
	add_child(label)
	return label


func refresh_warning() -> void:
	if _warning != null:
		_warning.visible = _proxy.can_clamp()


func refresh_animated_base(view: GSTPreviewAnimation) -> void:
	if _animated_base != null and is_visible_in_tree() and _proxy.layer.animation.has(_proxy.param_name):
		var value: float = view.animated_base(_proxy.layer, _proxy.param_name)
		_animated_base.text = "Animated base (before links)  %s" % String.num(value, 4)
