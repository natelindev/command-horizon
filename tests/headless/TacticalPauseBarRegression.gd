extends "res://tests/headless/SaveRestoreEdges.gd"

## M1.1 Regression:
## 1. TacticalPauseBar extraction & SkirmishHUD inheritance (no legacy demo clutter)
## 2. Paused selection + terrain/unit order queuing on resume
## 3. BattleSubtitles layer 12, mouse_filter IGNORE, top-left radio bar placement
## 4. QoL mounting: human_players group, IdleWorkerHandler (. / Ctrl+., needs_assignment,
##    garrison exclusion, paused mode, blocked guards), IdleWorkerBadge & ControlGroupsDock
## 5. Manual test scene loads cleanly with expected Handlers children only

const MAP = "res://source/match/maps/DesertFrontier.tscn"
var _sections = 0


func _run():
	root.get_node("SaveManager").autosaves_enabled = false
	var options = root.get_node("Globals").options
	var original_options = options.capture()
	options.language = "en"
	options.subtitles = true
	options.apply()

	_test_script_loads()
	_test_manual_scene()

	await _skirmish("bastion", MAP)
	_hold_players()

	await _test_tactical_pause_bar()
	await _test_battle_subtitles()
	await _test_qol_mounting_and_handlers()

	paused = false
	game.queue_free()
	await _frames(5)
	options.restore(original_options)

	_check(_sections == 5, "Expected 5 sections, finished %d" % _sections)
	for message in errors:
		push_error(message)
	print(
		(
			"TacticalPauseBar M1.1 regression: %d failures over %d sections"
			% [errors.size(), _sections]
		)
	)
	await root.get_node("Globals").quit_game(0 if errors.is_empty() else 1)


func _hold_players():
	for side in get_nodes_in_group("players"):
		side.set_process(false)
	for unit in get_nodes_in_group("units"):
		unit.set_process(false)


func _test_script_loads():
	var pause_bar = load("res://source/match/hud/TacticalPauseBar.gd")
	var skirmish_hud = load("res://source/match/hud/SkirmishHUD.gd")
	var subtitles = load("res://source/match/hud/BattleSubtitles.gd")
	var idle_handler = load("res://source/match/handlers/IdleWorkerHandler.gd")
	var idle_badge = load("res://source/match/hud/IdleWorkerBadge.gd")
	var groups_dock = load("res://source/match/hud/ControlGroupsDock.gd")
	_check(pause_bar != null, "TacticalPauseBar.gd must compile via runtime load()")
	_check(skirmish_hud != null, "SkirmishHUD.gd must compile via runtime load()")
	_check(subtitles != null, "BattleSubtitles.gd must compile via runtime load()")
	_check(idle_handler != null, "IdleWorkerHandler.gd must compile via runtime load()")
	_check(idle_badge != null, "IdleWorkerBadge.gd must compile via runtime load()")
	_check(groups_dock != null, "ControlGroupsDock.gd must compile via runtime load()")
	var instance = pause_bar.new()
	_check(instance is CanvasLayer, "TacticalPauseBar must extend CanvasLayer")
	instance.free()
	_sections += 1


func _test_manual_scene():
	var scene = load("res://tests/manual/TestPlayerVsAI.tscn").instantiate()
	var handler_names := []
	for child in scene.get_node("Handlers").get_children():
		handler_names.append(child.name)
	_check(
		handler_names.size() == 5 and not handler_names.has("IdleWorkerHandler"),
		"Match.tscn must contain the 5 static handlers, got %s" % str(handler_names)
	)
	scene.free()
	_sections += 1


func _test_tactical_pause_bar():
	var hud = game.hud
	_check(hud != null, "SkirmishHUD must be mounted")
	_check(
		hud.get_child(0).name == "MissionBriefing",
		"SkirmishHUD.get_child(0) must remain MissionBriefing"
	)
	_check(not ("_help_label" in hud), "Legacy _help_label must not exist on SkirmishHUD")

	hud._toggle_pause()
	_check(paused and hud._pause_owned, "Tactical pause must pause and claim ownership")

	var human = game._get_human_player()
	var tank = _units(human, "Tank")[0]
	var camera = game.get_node("IsometricCamera3D")
	var tank_screen = camera.unproject_position(tank.global_position)
	hud._selection_start = tank_screen
	hud._select_while_paused(tank_screen)
	_check(tank.is_in_group("selected_units"), "Paused click must select controlled unit")

	var dest = tank.global_position + Vector3(6, 0, 0)
	var dest_screen = camera.unproject_position(dest)
	var rmb = InputEventMouseButton.new()
	rmb.button_index = MOUSE_BUTTON_RIGHT
	rmb.pressed = true
	rmb.position = dest_screen
	hud._unhandled_input(rmb)
	_check(not tank.manual_orders.pending.is_empty(), "Paused RMB must queue terrain order")

	hud._toggle_pause()
	_check(not paused and not hud._pause_owned, "Second _toggle_pause must resume")
	_sections += 1


func _test_battle_subtitles():
	var sub = game.subtitles
	_check(sub != null, "Match must create BattleSubtitles")
	_check(sub.layer == 12, "BattleSubtitles.layer must be 12, got %d" % sub.layer)
	_check(
		sub._card.mouse_filter == Control.MOUSE_FILTER_IGNORE,
		"SubtitleCard must ignore mouse input"
	)

	var human = game._get_human_player()
	var tank = _units(human, "Tank")[0]
	root.get_node("MatchSignals").deselect_all_units.emit()
	tank.get_node("Selection").select()
	await _frames(3)

	var voice = human.get_node("BattleVoice")
	var events = load("res://source/match/audio/VoiceLines.gd").EVENTS
	voice._clear()
	voice.say(events.UNIT_UNDER_ATTACK)
	await _frames(3)

	var card = sub._card
	_check(card.visible, "BattleSubtitles card must be visible on voice line")
	var card_rect = card.get_global_rect()
	var res_rect = game.get_node("HUD/MarginContainer2/Resources").get_global_rect()
	var brief_rect = game.hud._briefing.get_global_rect()
	_check(not card_rect.intersects(res_rect), "BattleSubtitles must not intersect Resources")
	_check(not card_rect.intersects(brief_rect), "BattleSubtitles must not intersect _briefing")
	if is_instance_valid(game.hud.ability_tray) and game.hud.ability_tray.is_visible_in_tree():
		_check(
			not card_rect.intersects(game.hud.ability_tray.get_global_rect()),
			"BattleSubtitles must not intersect AbilityTray"
		)
	_check(card_rect.position.x >= brief_rect.end.x, "BattleSubtitles must dock right of _briefing")
	_check(
		card_rect.position.y >= res_rect.end.y, "BattleSubtitles must dock below top Resources rail"
	)
	voice._clear()
	_sections += 1


func _test_qol_mounting_and_handlers():
	var human = game._get_human_player()
	_check(human.is_in_group("human_players"), "Human player must belong to human_players group")
	_check(
		human.child_order_changed.is_connected(human._invalidate_roster),
		"Human._init must preserve Player._init child_order_changed connection"
	)

	var idle_handler = game.get_node_or_null("Handlers/IdleWorkerHandler")
	_check(idle_handler != null, "IdleWorkerHandler must be mounted under Match/Handlers")
	_check(
		idle_handler.process_mode == Node.PROCESS_MODE_ALWAYS,
		"IdleWorkerHandler must have PROCESS_MODE_ALWAYS"
	)

	var workers = _units(human, "Worker")
	_check(workers.size() >= 2, "Expected at least 2 starting workers")
	for w in workers:
		w.issue_manual_order(null)
	workers[1].set_meta("garrison_host", game)
	var idle = idle_handler.get_idle_workers()
	_check(idle.has(workers[0]), "Idle worker must be returned by get_idle_workers()")
	_check(not idle.has(workers[1]), "Garrisoned worker must be excluded from get_idle_workers()")
	workers[1].remove_meta("garrison_host")

	# CollectingResourcesSequentially with depleted/missing resource -> needs_assignment()
	var collect_script = load("res://source/match/units/actions/CollectingResourcesSequentially.gd")
	var deposits = get_nodes_in_group("resource_units")
	_check(not deposits.is_empty(), "Expected at least 1 resource deposit in match")
	var action = collect_script.new(deposits[0] if not deposits.is_empty() else null)
	workers[0].issue_manual_order(action)
	if is_instance_valid(action):
		action._wait(action.Wait.DEPLETED)
	_check(
		idle_handler.get_idle_workers().has(workers[0]),
		"Worker with needs_assignment() must count as idle"
	)
	workers[0].issue_manual_order(null)

	# Pause + cycle/select all must not crash (verifies Utils.Set vs Array fix)
	game.hud._toggle_pause()
	idle_handler.cycle_idle_worker()
	_check(
		get_nodes_in_group("selected_units").size() == 1,
		"cycle_idle_worker must select 1 idle worker while paused"
	)
	idle_handler.select_all_idle_workers()
	_check(
		get_nodes_in_group("selected_units").size() == idle_handler.get_idle_workers().size(),
		"select_all_idle_workers must select all idle workers while paused"
	)
	game.hud._toggle_pause()

	# Blocked check during overlay / match finish
	game.hud._overlay = Control.new()
	_check(idle_handler._blocked(), "IdleWorkerHandler must block when HUD overlay is open")
	game.hud._overlay.free()
	game.hud._overlay = null

	# IdleWorkerBadge checks (en + zh_CN + Shift+Click)
	var badge = game.hud.idle_worker_badge
	_check(badge != null, "SkirmishHUD must mount IdleWorkerBadge")
	_check(badge.focus_mode == Control.FOCUS_NONE, "IdleWorkerBadge must have FOCUS_NONE")
	await _frames(3)
	_check(badge.visible, "IdleWorkerBadge must be visible when idle workers exist")
	_check(badge.text.begins_with("⚒ Idle:"), "English badge text unexpected: " + badge.text)

	var options = root.get_node("Globals").options
	options.language = "zh_CN"
	options.apply()
	await _frames(2)
	_check(badge.text.begins_with("⚒ 空闲："), "Chinese badge text unexpected: " + badge.text)
	options.language = "en"
	options.apply()
	await _frames(2)

	var tank = _units(human, "Tank")[0]
	root.get_node("MatchSignals").deselect_all_units.emit()
	tank.get_node("Selection").select()
	var shift_click = InputEventMouseButton.new()
	shift_click.button_index = MOUSE_BUTTON_LEFT
	shift_click.pressed = true
	shift_click.shift_pressed = true
	badge._on_gui_input(shift_click)
	_check(
		not tank.is_in_group("selected_units") and workers[0].is_in_group("selected_units"),
		"Badge Shift+Click must replace selection with all idle workers"
	)

	# ControlGroupsDock checks (mouse_filter, FOCUS_NONE, set, click, RMB disband, empty hide)
	var dock = game.hud.control_groups_dock
	_check(dock != null, "SkirmishHUD must mount ControlGroupsDock")
	_check(
		dock.mouse_filter == Control.MOUSE_FILTER_IGNORE,
		"ControlGroupsDock must have MOUSE_FILTER_IGNORE"
	)
	_check(
		dock._buttons[1].focus_mode == Control.FOCUS_NONE,
		"ControlGroupsDock buttons must have FOCUS_NONE"
	)
	await _frames(2)
	_check(not dock.visible, "ControlGroupsDock must hide when all groups are empty")

	var group_handler = game.get_node("Handlers/UnitGroupSelectionHandler")
	root.get_node("MatchSignals").deselect_all_units.emit()
	tank.get_node("Selection").select()
	group_handler.set_group(1)
	await _frames(2)
	_check(dock.visible and dock._buttons[1].visible, "ControlGroupsDock must show active Group1")

	root.get_node("MatchSignals").deselect_all_units.emit()
	dock._buttons[1].pressed.emit()
	_check(tank.is_in_group("selected_units"), "ControlGroupsDock click must select group 1")

	var rmb_disband = InputEventMouseButton.new()
	rmb_disband.button_index = MOUSE_BUTTON_RIGHT
	rmb_disband.pressed = true
	dock._on_group_gui_input(rmb_disband, 1)
	await _frames(2)
	_check(
		get_nodes_in_group("unit_group_1").is_empty(), "ControlGroupsDock RMB must disband group 1"
	)
	_check(not dock.visible, "ControlGroupsDock must hide again after disbanding last group")
	_sections += 1
