@tool
extends RefCounted

## Apply to selected node (decision 42, plan B8 to B10), driven through the
## toolbar's Apply button on nodes added to a real edited scene. Covers the
## disabled reasons in order, the first Apply opening the export dialog and
## storing the path, a second Apply that leaves the shader untouched, a
## re-export after a param change with the already assigned (cached) material
## picking up the new texture param, one scene undo per Apply on Sprite2D,
## TextureRect and Label, a mixed selection with a Node3D, and an unchanged
## stack history. With a display, saves the toolbar in each state next to
## GST_UI_SCREENSHOT_PATH, or DEFAULT_SCREENSHOT_PATH when it is unset.

const HOST_SCENE_PATH: String = "res://tests/fixtures/shader_tabs_host.tscn"
const CLOUDS_PATH: String = "res://addons/goshade_turbo/recipes/clouds.tres"
const OTHER_RAMP_PATH: String = "res://addons/goshade_turbo/ramps/sunset.tres"
const CLOUDS_RAMP_PATH: String = "res://addons/goshade_turbo/ramps/clouds_day.tres"
const STACK_PATH: String = "res://sandbox/stacks/gst_editor_apply_smoke.tres"
const SHADER_PATH: String = "res://sandbox/exports/gst_editor_apply_smoke.gdshader"
const DEFAULT_SCREENSHOT_PATH: String = "res://.godot/apply-toolbar.png"
const NOTHING_SELECTED: String = "Apply: select a Sprite2D, Control or other CanvasItem in the scene."
const UNSAVED: String = "Apply: save the stack first."
const LOCAL_SPACE: String = "Apply: local coord space needs a per-node rect size, which a shared material cannot hold."
const PICKER_OPEN: String = "Apply: close the picker first."

var _pass_count: int = 0
var _fail_count: int = 0


func run(plugin: EditorPlugin) -> void:
	for i: int in range(5):
		await plugin.get_tree().process_frame
	var panel: GSTMainPanel = plugin.get_panel() as GSTMainPanel
	_check("panel", panel != null, "panel present=%s" % [panel != null])
	if panel == null:
		_finish(plugin)
		return

	EditorInterface.open_scene_from_path(HOST_SCENE_PATH)
	await _frames(plugin, 5)
	var host: Node = EditorInterface.get_edited_scene_root()
	_check("host_scene", host != null and host.scene_file_path == HOST_SCENE_PATH, "host=%s" % [host])
	if host == null:
		_finish(plugin)
		return
	EditorInterface.set_main_screen_editor("GoShade Turbo")
	await _frames(plugin, 3)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://sandbox/exports"))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://sandbox/stacks"))

	var nodes: Dictionary = {
		"sprite": Sprite2D.new(), "rect": TextureRect.new(), "label": Label.new(), "node3d": Node3D.new(),
	}
	for node: Node in nodes.values():
		host.add_child(node)
		node.owner = host
	await _frames(plugin, 2)

	await _run_disabled_reasons(plugin, panel, nodes)
	var layer: GSTLayer = await _run_enabled_after_save(plugin, panel, nodes)
	if layer != null:
		await _run_local_and_picker(plugin, panel, nodes)
		await _run_first_apply(plugin, panel, nodes)
		await _run_second_apply(plugin, panel, nodes)
		await _run_reexport_after_change(plugin, panel, nodes, layer)
		await _run_embedded_texture(plugin, panel, nodes, layer)
		await _run_undo_per_type(plugin, panel, nodes)
		await _run_mixed_selection(plugin, panel, nodes)
		await _run_document_switch(plugin, panel, nodes)
		await _run_fit_apply(plugin, panel, nodes)

	EditorInterface.get_selection().clear()
	await _frames(plugin, 3)
	for node: Node in nodes.values():
		host.remove_child(node)
		node.free()
	_cleanup()
	_finish(plugin)


## Nothing selected, then a Node3D only, then a Sprite2D on a stack never
## saved to a .tres.
func _run_disabled_reasons(plugin: EditorPlugin, panel: GSTMainPanel, nodes: Dictionary) -> void:
	await _select(plugin, [])
	var button: Button = panel.get_apply_button()
	var label: Label = panel.get_apply_status_label()
	_check("reason_nothing_selected", button.disabled and label.visible and label.text == NOTHING_SELECTED and button.tooltip_text == NOTHING_SELECTED, "disabled=%s label='%s' tooltip='%s'" % [button.disabled, label.text, button.tooltip_text])
	await _save_toolbar(plugin, "nothing_selected")
	await _select(plugin, [nodes["node3d"]])
	_check("reason_node3d_only", button.disabled and label.text == NOTHING_SELECTED, "disabled=%s label='%s'" % [button.disabled, label.text])
	await _select(plugin, [nodes["sprite"]])
	_check("reason_unsaved", button.disabled and label.text == UNSAVED and button.tooltip_text == UNSAVED, "disabled=%s label='%s' tooltip='%s'" % [button.disabled, label.text, button.tooltip_text])
	await _save_toolbar(plugin, "unsaved")


## A recipe is unsaved; saving it enables Apply (B9: never saved, not dirty).
func _run_enabled_after_save(plugin: EditorPlugin, panel: GSTMainPanel, nodes: Dictionary) -> GSTLayer:
	await panel.open_recipe_path(CLOUDS_PATH)
	await _frames(plugin, 3)
	var button: Button = panel.get_apply_button()
	var label: Label = panel.get_apply_status_label()
	_check("recipe_still_unsaved", button.disabled and label.text == UNSAVED, "disabled=%s label='%s'" % [button.disabled, label.text])
	await panel.save_to_path(STACK_PATH)
	await _frames(plugin, 3)
	_check("enabled_after_save", not button.disabled and not label.visible and label.text.is_empty(), "disabled=%s label='%s' path='%s'" % [button.disabled, label.text, panel.get_current_path()])
	await _save_toolbar(plugin, "enabled")
	var found: GSTLayer = null
	for candidate: GSTLayer in panel.get_stack().layers:
		if candidate.entry == "color/ramp_texture":
			found = candidate
	_check("ramp_layer", found != null, "ramp layer=%s" % [found])
	return found


func _run_local_and_picker(plugin: EditorPlugin, panel: GSTMainPanel, nodes: Dictionary) -> void:
	var button: Button = panel.get_apply_button()
	var label: Label = panel.get_apply_status_label()
	var history: UndoRedo = panel.get_watched_history()
	panel.get_undo().set_coord_space(GSTStack.CoordSpace.LOCAL)
	await _frames(plugin, 3)
	_check("reason_local", button.disabled and label.text == LOCAL_SPACE and button.tooltip_text == LOCAL_SPACE, "disabled=%s label='%s' tooltip='%s'" % [button.disabled, label.text, button.tooltip_text])
	await _save_toolbar(plugin, "local")
	history.undo()
	await _frames(plugin, 3)
	_check("local_undo_enables", not button.disabled and label.text.is_empty(), "disabled=%s label='%s' coord_space=%d" % [button.disabled, label.text, int(panel.get_stack().coord_space)])
	panel.get_recipes_button().pressed.emit()
	await _frames(plugin, 3)
	_check("reason_picker_open", panel.is_picker_open() and button.disabled and label.text == PICKER_OPEN, "picker=%s disabled=%s label='%s'" % [panel.is_picker_open(), button.disabled, label.text])
	await _save_toolbar(plugin, "picker")
	panel.get_picker().cancelled.emit()
	await _frames(plugin, 3)
	_check("picker_close_enables", not panel.is_picker_open() and not button.disabled, "picker=%s disabled=%s" % [panel.is_picker_open(), button.disabled])


## First Apply on a never-exported stack opens the export dialog without
## touching the node; choosing a path stores it, writes both files and assigns
## the material through one scene action.
func _run_first_apply(plugin: EditorPlugin, panel: GSTMainPanel, nodes: Dictionary) -> void:
	var sprite: Sprite2D = nodes["sprite"]
	var doc: GSTDocument = panel.get_active_document()
	var history: UndoRedo = panel.get_watched_history()
	var before_count: int = history.get_history_count()
	var before_action: int = history.get_current_action()
	await _select(plugin, [sprite])
	panel.get_apply_button().pressed.emit()
	await _frames(plugin, 3)
	_check("first_apply_opens_dialog", panel.is_export_dialog_visible() and doc.export_path.is_empty() and sprite.material == null, "dialog=%s stored='%s' material=%s" % [panel.is_export_dialog_visible(), doc.export_path, sprite.material])
	panel.hide_export_dialog(false)
	await panel._on_export_file_selected(SHADER_PATH)
	await _frames(plugin, 3)
	var material: ShaderMaterial = sprite.material as ShaderMaterial
	var material_path: String = GSTExportMaterial.material_path(SHADER_PATH)
	var shader_ok: bool = material != null and material.shader != null and material.shader.resource_path == SHADER_PATH
	_check("first_apply_stores_path", doc.export_path == SHADER_PATH and FileAccess.file_exists(SHADER_PATH) and FileAccess.file_exists(material_path), "stored='%s' shader=%s material=%s" % [doc.export_path, FileAccess.file_exists(SHADER_PATH), FileAccess.file_exists(material_path)])
	_check("first_apply_assigns", shader_ok and material.resource_path == material_path, "material=%s resource_path='%s' shader_path='%s'" % [material, material.resource_path if material != null else "", material.shader.resource_path if material != null and material.shader != null else ""])
	var texture: Variant = material.get_shader_parameter(_ramp_uniform(panel)) if material != null else null
	_check("first_apply_texture_param", texture is Texture2D and (texture as Texture2D).resource_path == CLOUDS_RAMP_PATH, "texture='%s'" % [(texture as Texture2D).resource_path if texture is Texture2D else texture])
	var label: Label = panel.get_apply_status_label()
	_check("applied_line", label.visible and label.text == "Applied gst_editor_apply_smoke_material.tres to 1 nodes.", "label='%s'" % label.text)
	await _save_toolbar(plugin, "applied")
	_check("stack_history_unchanged_first", history.get_history_count() == before_count and history.get_current_action() == before_action, "count=%d->%d action=%d->%d" % [before_count, history.get_history_count(), before_action, history.get_current_action()])
	var scene_history: UndoRedo = _scene_history(sprite)
	_check("scene_action_registered", scene_history != null and scene_history.has_undo(), "scene history=%s has_undo=%s" % [scene_history, scene_history.has_undo() if scene_history != null else false])


## With no stack change, a second Apply does not open the dialog and leaves the
## shader and material files byte for byte and in modified time. The wait
## passes the file system's one second timestamp resolution.
func _run_second_apply(plugin: EditorPlugin, panel: GSTMainPanel, nodes: Dictionary) -> void:
	var sprite: Sprite2D = nodes["sprite"]
	var history: UndoRedo = panel.get_watched_history()
	var before_count: int = history.get_history_count()
	var shader_text: String = FileAccess.get_file_as_string(SHADER_PATH)
	var shader_time: int = FileAccess.get_modified_time(SHADER_PATH)
	var material_time: int = FileAccess.get_modified_time(GSTExportMaterial.material_path(SHADER_PATH))
	await plugin.get_tree().create_timer(1.3).timeout
	await _select(plugin, [sprite])
	panel.get_apply_button().pressed.emit()
	await _frames(plugin, 4)
	var same: bool = FileAccess.get_modified_time(SHADER_PATH) == shader_time and FileAccess.get_file_as_string(SHADER_PATH) == shader_text
	_check("second_apply_no_rewrite", not panel.is_export_dialog_visible() and same and FileAccess.get_modified_time(GSTExportMaterial.material_path(SHADER_PATH)) == material_time, "dialog=%s shader_time=%d->%d same_text=%s" % [panel.is_export_dialog_visible(), shader_time, FileAccess.get_modified_time(SHADER_PATH), same])
	_check("second_apply_line", panel.get_apply_status_label().text == "Applied gst_editor_apply_smoke_material.tres to 1 nodes.", "label='%s'" % panel.get_apply_status_label().text)
	_check("stack_history_unchanged_second", history.get_history_count() == before_count, "count=%d->%d" % [before_count, history.get_history_count()])


## A texture param change re-exports to the stored path without the dialog.
## The material instance already on the node keeps its identity and shows the
## new texture (CACHE_MODE_REPLACE in GSTExportMaterial.reload_cached).
func _run_reexport_after_change(plugin: EditorPlugin, panel: GSTMainPanel, nodes: Dictionary, layer: GSTLayer) -> void:
	var sprite: Sprite2D = nodes["sprite"]
	var doc: GSTDocument = panel.get_active_document()
	var history: UndoRedo = panel.get_watched_history()
	var assigned: ShaderMaterial = sprite.material as ShaderMaterial
	var old_ramp: Variant = layer.get(&"ramp")
	var new_ramp: Texture2D = load(OTHER_RAMP_PATH) as Texture2D
	layer.set(&"ramp", new_ramp)
	panel.get_undo().commit_property_change(layer, &"ramp", old_ramp, new_ramp)
	await _frames(plugin, 3)
	var before_count: int = history.get_history_count()
	var before_action: int = history.get_current_action()
	var shader_time: int = FileAccess.get_modified_time(SHADER_PATH)
	var shader_text: String = FileAccess.get_file_as_string(SHADER_PATH)
	await plugin.get_tree().create_timer(1.3).timeout
	await _select(plugin, [sprite])
	panel.get_apply_button().pressed.emit()
	await _frames(plugin, 4)
	var rewritten: bool = FileAccess.get_modified_time(SHADER_PATH) > shader_time and FileAccess.get_file_as_string(SHADER_PATH) != shader_text
	_check("reexport_to_stored_path", not panel.is_export_dialog_visible() and not panel.is_overwrite_dialog_visible() and rewritten and doc.export_path == SHADER_PATH, "export_dialog=%s overwrite_dialog=%s rewritten=%s stored='%s'" % [panel.is_export_dialog_visible(), panel.is_overwrite_dialog_visible(), rewritten, doc.export_path])
	var now: ShaderMaterial = sprite.material as ShaderMaterial
	var texture: Variant = now.get_shader_parameter(_ramp_uniform(panel)) if now != null else null
	var shown: String = (texture as Texture2D).resource_path if texture is Texture2D else str(texture)
	_check("cached_material_shows_new_texture", now != null and is_same(now, assigned) and shown == OTHER_RAMP_PATH, "same_instance=%s texture='%s' (expect '%s')" % [is_same(now, assigned), shown, OTHER_RAMP_PATH])
	var on_disk: ShaderMaterial = ResourceLoader.load(GSTExportMaterial.material_path(SHADER_PATH), "ShaderMaterial", ResourceLoader.CACHE_MODE_IGNORE) as ShaderMaterial
	var disk_texture: Variant = on_disk.get_shader_parameter(_ramp_uniform(panel)) if on_disk != null else null
	_check("material_file_has_new_texture", disk_texture is Texture2D and (disk_texture as Texture2D).resource_path == OTHER_RAMP_PATH, "disk texture='%s'" % [(disk_texture as Texture2D).resource_path if disk_texture is Texture2D else disk_texture])
	_check("stack_history_unchanged_reexport", history.get_history_count() == before_count and history.get_current_action() == before_action, "count=%d->%d action=%d->%d" % [before_count, history.get_history_count(), before_action, history.get_current_action()])


## An embedded texture (no resource_path) leaves the header unchanged when it
## is edited in place, so Apply must still re-export instead of trusting the
## file text.
func _run_embedded_texture(plugin: EditorPlugin, panel: GSTMainPanel, nodes: Dictionary, layer: GSTLayer) -> void:
	var sprite: Sprite2D = nodes["sprite"]
	var embedded: GradientTexture1D = GradientTexture1D.new()
	embedded.width = 64
	var old_ramp: Variant = layer.get(&"ramp")
	layer.set(&"ramp", embedded)
	panel.get_undo().commit_property_change(layer, &"ramp", old_ramp, embedded)
	await _frames(plugin, 3)
	await _select(plugin, [sprite])
	panel.get_apply_button().pressed.emit()
	await _frames(plugin, 4)
	var header_text: String = FileAccess.get_file_as_string(SHADER_PATH)
	var shader_time: int = FileAccess.get_modified_time(SHADER_PATH)
	embedded.width = 128
	await plugin.get_tree().create_timer(1.3).timeout
	panel.get_apply_button().pressed.emit()
	await _frames(plugin, 4)
	var rewritten: bool = FileAccess.get_modified_time(SHADER_PATH) > shader_time
	_check("embedded_texture_reexports", rewritten and FileAccess.get_file_as_string(SHADER_PATH) == header_text and not panel.is_export_dialog_visible(), "rewritten=%s header_unchanged=%s dialog=%s" % [rewritten, FileAccess.get_file_as_string(SHADER_PATH) == header_text, panel.is_export_dialog_visible()])
	layer.set(&"ramp", old_ramp)
	panel.get_undo().commit_property_change(layer, &"ramp", embedded, old_ramp)
	await _frames(plugin, 3)


## One scene undo reverts one Apply on each CanvasItem type.
func _run_undo_per_type(plugin: EditorPlugin, panel: GSTMainPanel, nodes: Dictionary) -> void:
	for key: String in ["sprite_fresh", "rect", "label"]:
		var node: CanvasItem = null
		if key == "sprite_fresh":
			node = Sprite2D.new()
			EditorInterface.get_edited_scene_root().add_child(node)
			node.owner = EditorInterface.get_edited_scene_root()
			nodes[key] = node
		else:
			node = nodes[key]
		await _select(plugin, [node])
		panel.get_apply_button().pressed.emit()
		await _frames(plugin, 4)
		var assigned: bool = node.material is ShaderMaterial and (node.material as ShaderMaterial).resource_path == GSTExportMaterial.material_path(SHADER_PATH)
		var scene_history: UndoRedo = _scene_history(node)
		scene_history.undo()
		await _frames(plugin, 2)
		_check("undo_%s" % node.get_class(), assigned and node.material == null, "assigned=%s material_after_undo=%s" % [assigned, node.material])


## A Node3D in the selection is skipped without a message, the CanvasItems
## are assigned, and one scene undo reverts both.
func _run_mixed_selection(plugin: EditorPlugin, panel: GSTMainPanel, nodes: Dictionary) -> void:
	var rect: TextureRect = nodes["rect"]
	var label_node: Label = nodes["label"]
	var node3d: Node3D = nodes["node3d"]
	var scene_history: UndoRedo = _scene_history(rect)
	await _select(plugin, [node3d, rect, label_node])
	_check("mixed_enabled", not panel.get_apply_button().disabled, "disabled=%s label='%s'" % [panel.get_apply_button().disabled, panel.get_apply_status_label().text])
	panel.get_apply_button().pressed.emit()
	await _frames(plugin, 4)
	var both: bool = rect.material is ShaderMaterial and label_node.material is ShaderMaterial
	_check("mixed_assigns_canvas_items", both and panel.get_apply_status_label().text == "Applied gst_editor_apply_smoke_material.tres to 2 nodes.", "both=%s label='%s'" % [both, panel.get_apply_status_label().text])
	scene_history.undo()
	await _frames(plugin, 2)
	_check("mixed_one_undo", rect.material == null and label_node.material == null, "rect=%s label=%s" % [rect.material, label_node.material])


## A new tab is an unsaved document: the state follows the active document.
func _run_document_switch(plugin: EditorPlugin, panel: GSTMainPanel, nodes: Dictionary) -> void:
	var saved_doc: GSTDocument = panel.get_active_document()
	await _select(plugin, [nodes["sprite"]])
	panel.get_new_tab_button().pressed.emit()
	await _frames(plugin, 4)
	var button: Button = panel.get_apply_button()
	_check("switch_to_unsaved_document", panel.get_active_document() != saved_doc and button.disabled and panel.get_apply_status_label().text == UNSAVED, "disabled=%s label='%s'" % [button.disabled, panel.get_apply_status_label().text])
	await panel.activate_document(saved_doc)
	await _frames(plugin, 3)
	_check("switch_back_enables", not button.disabled and saved_doc.export_path == SHADER_PATH, "disabled=%s stored='%s'" % [button.disabled, saved_doc.export_path])


func _run_fit_apply(plugin: EditorPlugin, panel: GSTMainPanel, nodes: Dictionary) -> void:
	var host: Node = EditorInterface.get_edited_scene_root()
	var a: Sprite2D = Sprite2D.new()
	var b: Sprite2D = Sprite2D.new()
	a.name = "FitA"
	b.name = "FitB"
	for sprite: Sprite2D in [a, b]:
		host.add_child(sprite)
		sprite.owner = host
	var image: Image = Image.create(8, 8, false, Image.FORMAT_RGBA8)
	image.fill(Color.TRANSPARENT)
	image.fill_rect(Rect2i(2, 1, 4, 6), Color.WHITE)
	a.texture = ImageTexture.create_from_image(image)
	var other: Image = Image.create(8, 8, false, Image.FORMAT_RGBA8)
	other.fill(Color.WHITE)
	b.texture = ImageTexture.create_from_image(other)
	var prior: ShaderMaterial = ShaderMaterial.new()
	var prior_shader: Shader = Shader.new()
	prior_shader.code = "shader_type canvas_item; instance uniform vec4 gst_fit_frame = vec4(0.0); instance uniform vec4 gst_fit_rect = vec4(0.0, 0.0, 1.0, 1.0); void fragment() { COLOR = vec4(1.0); }"
	prior.shader = prior_shader
	b.material = prior
	var previous: Vector4 = Vector4(1, 2, 3, 4)
	b.set_instance_shader_parameter(GSTUniformNames.FIT_FRAME, previous)
	panel.get_undo().set_fit_mode(GSTStack.FitMode.AUTO)
	await _select(plugin, [a, b, nodes["rect"]])
	var untouched: Sprite2D = Sprite2D.new()
	untouched.name = "FitUntouched"
	host.add_child(untouched)
	untouched.owner = host
	var history: UndoRedo = _scene_history(a)
	var doc_history: UndoRedo = panel.get_watched_history()
	var count: int = doc_history.get_history_count()
	panel.get_apply_button().pressed.emit()
	await _frames(plugin, 5)
	var fitted: Material = a.material
	var fit_scene: PackedScene = PackedScene.new()
	var fit_saved: bool = fit_scene.pack(host) == OK and ResourceSaver.save(fit_scene, "user://fit_applied_scene.tscn") == OK
	var fit_loaded: PackedScene = ResourceLoader.load("user://fit_applied_scene.tscn", "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	var fit_copy: Node = fit_loaded.instantiate() if fit_loaded != null else null
	if fit_copy != null:
		plugin.get_tree().root.add_child(fit_copy)
		await _frames(plugin, 2)
	var copy_a: Sprite2D = fit_copy.get_node_or_null("FitA") if fit_copy != null else null
	var copy_b: Sprite2D = fit_copy.get_node_or_null("FitB") if fit_copy != null else null
	_check("fit_applied_reload", fit_saved and copy_a != null and copy_b != null and copy_a.material == copy_b.material and copy_a.get_instance_shader_parameter(GSTUniformNames.FIT_RECT) == Vector4(0.25, 0.125, 0.5, 0.75) and copy_b.get_instance_shader_parameter(GSTUniformNames.FIT_RECT) == Vector4(0, 0, 1, 1), "saved=%s copy_a=%s copy_b=%s shared=%s rect_a=%s rect_b=%s" % [fit_saved, copy_a, copy_b, copy_a != null and copy_b != null and copy_a.material == copy_b.material, copy_a.get_instance_shader_parameter(GSTUniformNames.FIT_RECT) if copy_a != null else null, copy_b.get_instance_shader_parameter(GSTUniformNames.FIT_RECT) if copy_b != null else null])
	if fit_copy != null:
		fit_copy.free()
	_check("fit_shared", fitted != null and fitted == b.material and fitted == nodes["rect"].material, "shared material")
	_check("fit_values", a.get_instance_shader_parameter(GSTUniformNames.FIT_RECT) == Vector4(0.25, 0.125, 0.5, 0.75) and b.get_instance_shader_parameter(GSTUniformNames.FIT_RECT) == Vector4(0, 0, 1, 1), "per-node bounds")
	_check("fit_fallback_status", panel.get_apply_status_label().text.contains("Fit off for") and panel.get_apply_status_label().tooltip_text == panel.get_apply_status_label().text, panel.get_apply_status_label().text)
	_check("fit_document_history", doc_history.get_history_count() == count, "document history unchanged")
	history.undo()
	await _frames(plugin, 2)
	_check("fit_undo", a.material == null and b.material == prior and b.get_instance_shader_parameter(GSTUniformNames.FIT_FRAME) == previous, "prior materials and value")
	var packed: PackedScene = PackedScene.new()
	var packed_ok: bool = packed.pack(host) == OK and ResourceSaver.save(packed, "user://fit_apply_scene.tscn") == OK
	var loaded: PackedScene = ResourceLoader.load("user://fit_apply_scene.tscn", "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	var restored: Node = loaded.instantiate() if loaded != null else null
	if restored != null:
		plugin.get_tree().root.add_child(restored)
		await _frames(plugin, 2)
	var restored_a: Sprite2D = restored.get_node_or_null("FitA") if restored != null else null
	var restored_b: Sprite2D = restored.get_node_or_null("FitB") if restored != null else null
	_check("fit_undo_reload", packed_ok and restored_a != null and restored_b != null and restored_a.material == null and restored_b.get_instance_shader_parameter(GSTUniformNames.FIT_FRAME) == previous, "undo survives scene save and reload")
	_check("fit_undo_defaults", restored_a != null and _fit_properties_default(restored_a), "unset target stores only declared defaults")
	if restored_a != null:
		restored_a.material = prior
		await _frames(plugin, 2)
	_check("fit_undo_reassigned_defaults", restored_a != null and restored_a.get_instance_shader_parameter(GSTUniformNames.FIT_FRAME) == Vector4.ZERO and restored_a.get_instance_shader_parameter(GSTUniformNames.FIT_RECT) == Vector4(0, 0, 1, 1), "unset target reads declared defaults after reassignment")
	if restored != null:
		restored.free()
	history.redo()
	await _frames(plugin, 2)
	_check("fit_redo", a.material == fitted and b.material == fitted and a.get_instance_shader_parameter(GSTUniformNames.FIT_RECT) == Vector4(0.25, 0.125, 0.5, 0.75), "fit restored")
	a.offset = Vector2(3, 4)
	a.texture = ImageTexture.create_from_image(other)
	await _select(plugin, [a])
	panel.get_apply_button().pressed.emit()
	await _frames(plugin, 5)
	_check("fit_reapply", a.get_instance_shader_parameter(GSTUniformNames.FIT_FRAME) == Vector4(-1, 0, 8, 8) and a.get_instance_shader_parameter(GSTUniformNames.FIT_RECT) == Vector4(0, 0, 1, 1), "updated offset and texture")
	panel.get_undo().set_fit_mode(GSTStack.FitMode.OFF)
	panel.get_apply_button().pressed.emit()
	await _frames(plugin, 5)
	_check("fit_clear", a.get_instance_shader_parameter(GSTUniformNames.FIT_FRAME) == Vector4.ZERO, "identity after off")
	await _select(plugin, [untouched])
	panel.get_apply_button().pressed.emit()
	await _frames(plugin, 5)
	_check("fit_off_untouched", not _has_fit_properties(untouched), "off writes no fit properties")
	panel.get_undo().set_fit_mode(GSTStack.FitMode.AUTO)
	panel.get_undo().set_coord_space(GSTStack.CoordSpace.SCREEN_UV)
	await _select(plugin, [b])
	panel.get_apply_button().pressed.emit()
	await _frames(plugin, 5)
	b.material = prior
	_check("fit_non_uv_clear", b.get_instance_shader_parameter(GSTUniformNames.FIT_FRAME) == Vector4.ZERO and b.get_instance_shader_parameter(GSTUniformNames.FIT_RECT) == Vector4(0, 0, 1, 1), "non-uv clears fit values")
	panel.get_undo().set_coord_space(GSTStack.CoordSpace.UV)
	panel.get_undo().set_fit_mode(GSTStack.FitMode.OFF)
	host.remove_child(untouched)
	untouched.free()
	for sprite: Sprite2D in [a, b]:
		host.remove_child(sprite)
		sprite.free()


func _has_fit_properties(item: CanvasItem) -> bool:
	for property: Dictionary in item.get_property_list():
		if String(property.name).begins_with("instance_shader_parameters/gst_fit_") and property.usage & PROPERTY_USAGE_STORAGE:
			return true
	return false


func _fit_properties_default(item: CanvasItem) -> bool:
	for property: Dictionary in item.get_property_list():
		var name: String = property.name
		if name == "instance_shader_parameters/gst_fit_frame" and property.usage & PROPERTY_USAGE_STORAGE and item.get(name) != Vector4.ZERO:
			return false
		if name == "instance_shader_parameters/gst_fit_rect" and property.usage & PROPERTY_USAGE_STORAGE and item.get(name) != Vector4(0, 0, 1, 1):
			return false
	return true


func _ramp_uniform(panel: GSTMainPanel) -> String:
	for layer: GSTLayer in panel.get_stack().layers:
		if layer.entry == "color/ramp_texture":
			return GSTUniformNames.param_uniform(layer.id, "ramp_texture", "ramp")
	return ""


func _scene_history(node: Node) -> UndoRedo:
	var manager: EditorUndoRedoManager = EditorInterface.get_editor_undo_redo()
	return manager.get_history_undo_redo(manager.get_object_history_id(node))


func _select(plugin: EditorPlugin, selected: Array) -> void:
	var selection: EditorSelection = EditorInterface.get_selection()
	selection.clear()
	for node: Variant in selected:
		selection.add_node(node as Node)
	await _frames(plugin, 3)


func _frames(plugin: EditorPlugin, count: int) -> void:
	for i: int in range(count):
		await plugin.get_tree().process_frame


func _save_toolbar(plugin: EditorPlugin, state: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var path: String = OS.get_environment("GST_UI_SCREENSHOT_PATH")
	if path.is_empty():
		path = ProjectSettings.globalize_path(DEFAULT_SCREENSHOT_PATH)
	EditorInterface.set_main_screen_editor("GoShade Turbo")
	await _frames(plugin, 4)
	var error: Error = plugin.get_tree().root.get_texture().get_image().save_png("%s-%s.png" % [path.get_basename(), state])
	_check("screenshot_%s" % state, error == OK, "path='%s-%s.png' error=%d" % [path.get_basename(), state, error])


func _cleanup() -> void:
	GSTSafeWrite.clear_fault()
	for path: String in [STACK_PATH, SHADER_PATH, GSTExportMaterial.material_path(SHADER_PATH)]:
		for target: String in [path, path + ".uid", path + GSTSafeWrite.TMP_SUFFIX, path + GSTSafeWrite.BAK_SUFFIX]:
			if FileAccess.file_exists(target):
				DirAccess.remove_absolute(target)


func _check(item: String, ok: bool, detail: String) -> void:
	if ok:
		_pass_count += 1
		print("SMOKE %s PASS %s" % [item, detail])
	else:
		_fail_count += 1
		print("SMOKE %s FAIL %s" % [item, detail])


func _finish(plugin: EditorPlugin) -> void:
	print("SMOKE SUMMARY pass=%d fail=%d" % [_pass_count, _fail_count])
	plugin.get_tree().quit(1 if _fail_count > 0 else 0)
