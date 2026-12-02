extends CanvasLayer

## Global armored-shutter scene transition singleton with overlap & double-click guards.
const ArtTheme = preload("res://source/main-menu/ArtTheme.gd")

var _transitioning: bool = false
var _queued_path: String = ""
var _top_shutter: ColorRect
var _bottom_shutter: ColorRect
var _top_trim: ColorRect
var _bottom_trim: ColorRect
var _fade_overlay: ColorRect


func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_shutters()
	_hide_instant()


func _build_shutters() -> void:
	_fade_overlay = ColorRect.new()
	_fade_overlay.name = "FadeOverlay"
	_fade_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade_overlay.color = Color(0.04, 0.05, 0.07, 0.0)
	_fade_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_overlay.visible = false
	add_child(_fade_overlay)

	_top_shutter = ColorRect.new()
	_top_shutter.name = "TopShutter"
	_top_shutter.anchor_left = 0.0
	_top_shutter.anchor_right = 1.0
	_top_shutter.anchor_top = 0.0
	_top_shutter.anchor_bottom = 0.5
	_top_shutter.color = Color(0.05, 0.07, 0.09, 1.0)
	_top_shutter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top_shutter.visible = false
	add_child(_top_shutter)

	_top_trim = ColorRect.new()
	_top_trim.anchor_left = 0.0
	_top_trim.anchor_right = 1.0
	_top_trim.anchor_top = 1.0
	_top_trim.anchor_bottom = 1.0
	_top_trim.offset_top = -3.0
	_top_trim.offset_bottom = 0.0
	_top_trim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top_shutter.add_child(_top_trim)

	_bottom_shutter = ColorRect.new()
	_bottom_shutter.name = "BottomShutter"
	_bottom_shutter.anchor_left = 0.0
	_bottom_shutter.anchor_right = 1.0
	_bottom_shutter.anchor_top = 0.5
	_bottom_shutter.anchor_bottom = 1.0
	_bottom_shutter.color = Color(0.05, 0.07, 0.09, 1.0)
	_bottom_shutter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bottom_shutter.visible = false
	add_child(_bottom_shutter)

	_bottom_trim = ColorRect.new()
	_bottom_trim.anchor_left = 0.0
	_bottom_trim.anchor_right = 1.0
	_bottom_trim.anchor_top = 0.0
	_bottom_trim.anchor_bottom = 0.0
	_bottom_trim.offset_top = 0.0
	_bottom_trim.offset_bottom = 3.0
	_bottom_trim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bottom_shutter.add_child(_bottom_trim)


func is_transitioning() -> bool:
	return _transitioning


func goto_scene(path: String) -> void:
	if path.is_empty():
		return
	var tree := get_tree()
	if tree == null:
		return
	if _transitioning:
		if path != _queued_path:
			_queued_path = path
		return
	var cur := tree.current_scene
	if is_instance_valid(cur) and cur.scene_file_path == path:
		return
	_transitioning = true
	_queued_path = ""
	_run_transition(path)


func _run_transition(path: String) -> void:
	var tree := get_tree()
	if tree == null:
		_transitioning = false
		return
	var instant := _should_skip_motion()
	if instant:
		if _reduced_fade_enabled():
			_fade_overlay.visible = true
			_fade_overlay.color = Color(0.04, 0.05, 0.07, 0.35)
			await tree.process_frame
		_swap_scene(tree, path)
		await tree.process_frame
		_hide_instant()
		_finish_or_continue()
		return

	var accent: Color = ArtTheme.accent()
	_top_trim.color = accent
	_bottom_trim.color = accent
	var vp_h := maxf(get_viewport().get_visible_rect().size.y, 1080.0)
	var half_h := vp_h * 0.5
	_top_shutter.visible = true
	_bottom_shutter.visible = true
	_top_shutter.offset_top = -half_h
	_top_shutter.offset_bottom = -half_h
	_bottom_shutter.offset_top = half_h
	_bottom_shutter.offset_bottom = half_h
	var ui_audio := get_node_or_null("/root/UIAudio")
	if ui_audio != null and ui_audio.has_method("play_click"):
		ui_audio.play_click()

	var close_tw := create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(
		Tween.EASE_IN
	)
	close_tw.tween_property(_top_shutter, "offset_top", 0.0, 0.14)
	close_tw.tween_property(_top_shutter, "offset_bottom", 0.0, 0.14)
	close_tw.tween_property(_bottom_shutter, "offset_top", 0.0, 0.14)
	close_tw.tween_property(_bottom_shutter, "offset_bottom", 0.0, 0.14)
	await close_tw.finished

	_swap_scene(tree, path)
	await tree.process_frame

	var open_tw := create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(
		Tween.EASE_OUT
	)
	open_tw.tween_property(_top_shutter, "offset_top", -half_h, 0.16)
	open_tw.tween_property(_top_shutter, "offset_bottom", -half_h, 0.16)
	open_tw.tween_property(_bottom_shutter, "offset_top", half_h, 0.16)
	open_tw.tween_property(_bottom_shutter, "offset_bottom", half_h, 0.16)
	await open_tw.finished

	_hide_instant()
	_finish_or_continue()


func _swap_scene(tree: SceneTree, path: String) -> void:
	if not ResourceLoader.exists(path):
		push_error("ScreenTransition: scene does not exist: %s" % path)
		return
	var err := tree.change_scene_to_file(path)
	if err != OK:
		push_error("ScreenTransition: failed to switch to %s (err=%d)" % [path, err])


func _finish_or_continue() -> void:
	var next_path := _queued_path
	_queued_path = ""
	if not next_path.is_empty():
		var tree := get_tree()
		var cur := tree.current_scene if tree != null else null
		if not is_instance_valid(cur) or cur.scene_file_path != next_path:
			_run_transition(next_path)
			return
	_transitioning = false


func _should_skip_motion() -> bool:
	if DisplayServer.get_name() == "headless":
		return true
	var g := get_node_or_null("/root/Globals")
	if g != null and "options" in g and g.options != null:
		return g.options.reduced_flashes or not g.options.menu_motion
	return false


func _reduced_fade_enabled() -> bool:
	if DisplayServer.get_name() == "headless":
		return false
	var g := get_node_or_null("/root/Globals")
	return g != null and "options" in g and g.options != null and g.options.reduced_flashes


func _hide_instant() -> void:
	if is_instance_valid(_fade_overlay):
		_fade_overlay.visible = false
		_fade_overlay.color.a = 0.0
	if is_instance_valid(_top_shutter):
		_top_shutter.visible = false
	if is_instance_valid(_bottom_shutter):
		_bottom_shutter.visible = false
