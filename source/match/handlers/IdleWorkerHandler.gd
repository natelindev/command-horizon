extends Node

signal idle_workers_updated(count)

const Bindings = preload("res://source/input/KeyBindings.gd")

var _idle_index = 0


func _ready():
	process_mode = Node.PROCESS_MODE_ALWAYS


func _input(event):
	if _blocked():
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if Bindings.pressed(event, "select_all_idle_workers"):
			select_all_idle_workers()
			get_viewport().set_input_as_handled()
		elif Bindings.pressed(event, "cycle_idle_worker"):
			cycle_idle_worker()
			get_viewport().set_input_as_handled()


func _blocked() -> bool:
	var globals = get_node_or_null("/root/Globals")
	var manager = get_node_or_null("/root/SaveManager")
	var focus = get_viewport().gui_get_focus_owner()
	var game = find_parent("Match")
	return (
		(globals != null and is_instance_valid(globals.settings_dialog))
		or (manager != null and is_instance_valid(manager.dialog))
		or focus is LineEdit
		or focus is TextEdit
		or (
			is_instance_valid(game)
			and (
				("finished" in game and game.finished)
				or (
					"hud" in game
					and is_instance_valid(game.hud)
					and "_overlay" in game.hud
					and game.hud._overlay != null
				)
			)
		)
	)


func get_idle_workers() -> Array:
	var human_players = get_tree().get_nodes_in_group("players").filter(
		func(p): return p.is_in_group("human_players")
	)
	if human_players.is_empty():
		human_players = get_tree().get_nodes_in_group("human_players")
	if human_players.is_empty():
		return []
	var human = human_players[0]
	return get_tree().get_nodes_in_group("units").filter(
		func(u):
			return (
				is_instance_valid(u)
				and not u.is_queued_for_deletion()
				and not u.has_meta("garrison_host")
				and u.player == human
				and u.type == "Worker"
				and u.hp != null
				and u.hp > 0
				and (
					u.action == null
					or (u.action.has_method("is_idle") and u.action.is_idle())
					or (u.action.has_method("needs_assignment") and u.action.needs_assignment())
				)
			)
	)


func _select_worker_list(workers: Array):
	var game = find_parent("Match")
	if (
		is_instance_valid(game)
		and "hud" in game
		and is_instance_valid(game.hud)
		and game.hud.has_method("select_units")
	):
		game.hud.select_units(workers)
		return
	var match_signals = get_node_or_null("/root/MatchSignals")
	if match_signals != null:
		match_signals.deselect_all_units.emit()
	var utils = get_node_or_null("/root/Utils")
	if utils != null:
		utils.Match.select_units(utils.Set.from_array(workers))
	var camera = get_viewport().get_camera_3d()
	if camera != null and camera.has_method("set_position_safely"):
		camera.set_position_safely(workers[0].global_position)


func cycle_idle_worker():
	var idle = get_idle_workers()
	if idle.is_empty():
		return
	_idle_index = _idle_index % idle.size()
	var worker = idle[_idle_index]
	_idle_index = (_idle_index + 1) % idle.size()
	_select_worker_list([worker])


func select_all_idle_workers():
	var idle = get_idle_workers()
	if idle.is_empty():
		return
	_select_worker_list(idle)
