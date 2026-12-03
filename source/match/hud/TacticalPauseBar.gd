extends CanvasLayer

var _pause_button = null
var _pause_owned = false
var _selection_start = Vector2.ZERO


func _ready():
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 5
	var globals = get_node_or_null("/root/Globals")
	if globals != null:
		globals.options.changed.connect(_refresh_shortcuts)
	_refresh_shortcuts()


func _input(event):
	if not event is InputEventKey:
		return
	var globals = get_node_or_null("/root/Globals")
	if globals != null and is_instance_valid(globals.settings_dialog):
		return
	var manager = get_node_or_null("/root/SaveManager")
	if manager != null and is_instance_valid(manager.dialog):
		return
	# Battle shortcuts take priority over a focused HUD button's Space/arrow keys.
	# Tab/Enter remain available for activating controls; dialogs own their input.
	_unhandled_input(event)


func _is_coop_mode() -> bool:
	var match_node = get_parent()
	if match_node == null or not ("coop_mode" in match_node):
		match_node = find_parent("Match")
	return match_node != null and "coop_mode" in match_node and bool(match_node.get("coop_mode"))


func _unhandled_input(event):
	var focus = get_viewport().gui_get_focus_owner()
	if event is InputEventKey and (focus is LineEdit or focus is TextEdit):
		return
	if event.is_action_pressed("pause_battle", false, true):
		if _is_coop_mode():
			get_viewport().set_input_as_handled()
			return
		_toggle_pause()
		get_viewport().set_input_as_handled()
		return
	if not _pause_owned:
		return
	if event.is_action_pressed("toggle_match_menu", false, true):
		_toggle_pause()
		return
	var parent = get_parent()
	var human = (
		parent._get_human_player()
		if parent != null and parent.has_method("_get_human_player")
		else null
	)
	var placement = human.get_node_or_null("StructurePlacementHandler") if human != null else null
	if placement != null and placement._structure_placement_started():
		return
	var match_signals = get_node_or_null("/root/MatchSignals")
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_selection_start = event.position
			else:
				_select_while_paused(event.position)
			get_viewport().set_input_as_handled()
		elif event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			var target = _pick_unit(event.position)
			if target != null:
				if match_signals != null:
					match_signals.unit_targeted.emit(target)
			else:
				var camera = get_viewport().get_camera_3d()
				var point = camera.get_ray_intersection(event.position) if camera != null else null
				if point != null and match_signals != null:
					match_signals.terrain_targeted.emit(point)
			get_viewport().set_input_as_handled()


func _pick_unit(screen_position, include_facilities = false):
	var camera = get_viewport().get_camera_3d()
	if camera == null:
		return null
	var origin = camera.project_ray_origin(screen_position)
	var query = PhysicsRayQueryParameters3D.create(
		origin, origin + camera.project_ray_normal(screen_position) * 1000.0, 7
	)
	query.collide_with_areas = true
	query.collide_with_bodies = false
	var hit = camera.get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty() and hit.collider.visible:
		if hit.collider.name == "RecruitmentArea":
			return hit.collider.get_parent() if include_facilities else null
		return hit.collider
	return null


func _select_while_paused(screen_position):
	var globals = get_node_or_null("/root/Globals")
	var match_signals = get_node_or_null("/root/MatchSignals")
	if (
		match_signals != null
		and (globals == null or not globals.options.selection_modifier_pressed())
	):
		match_signals.deselect_all_units.emit()
	if _selection_start.distance_to(screen_position) < 8.0:
		var unit = _pick_unit(screen_position, true)
		if unit != null:
			if unit.has_method("open_recruitment"):
				unit.open_recruitment()
			elif unit.has_method("select_occupants"):
				unit.select_occupants()
			elif unit.has_node("Selection"):
				unit.get_node("Selection").select()
		return
	var rectangle = Rect2(_selection_start, screen_position - _selection_start).abs()
	var camera = get_viewport().get_camera_3d()
	if camera == null:
		return
	for unit in get_tree().get_nodes_in_group("controlled_units"):
		if rectangle.has_point(camera.unproject_position(unit.global_position)):
			unit.get_node("Selection").select()


func _toggle_pause():
	if _is_coop_mode():
		return
	# Never release a pause owned by the match menu or victory/defeat screen.
	if get_tree().paused and not _pause_owned:
		return
	_pause_owned = not _pause_owned
	get_tree().paused = _pause_owned
	_refresh_shortcuts()


func _refresh_shortcuts():
	var coop := _is_coop_mode()
	if is_instance_valid(_pause_button) and "disabled" in _pause_button:
		_pause_button.disabled = coop
	if (
		is_instance_valid(_pause_button)
		and "text" in _pause_button
		and not ("glyph" in _pause_button)
	):
		_pause_button.text = load("res://source/input/KeyBindings.gd").hint(
			"Resume battle" if _pause_owned else "Tactical pause", "pause_battle"
		)
