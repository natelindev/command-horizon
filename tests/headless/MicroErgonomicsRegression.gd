# gdlint: disable=duplicated-load
extends SceneTree

var _errors: Array[String] = []


func _initialize():
	create_timer(180).timeout.connect(
		func():
			push_error("MicroErgonomicsRegression timed out")
			quit(1)
	)
	_run.call_deferred()


func _check(cond: bool, msg: String) -> bool:
	if not cond:
		_errors.append(msg)
	return cond


func _frames(count: int):
	for _i in count:
		await physics_frame


func _push_key(key: int, mods := 0):
	var ev := InputEventKey.new()
	ev.physical_keycode = key
	ev.keycode = key
	ev.ctrl_pressed = bool(mods & KEY_MASK_CTRL)
	ev.shift_pressed = bool(mods & KEY_MASK_SHIFT)
	ev.alt_pressed = bool(mods & KEY_MASK_ALT)
	ev.pressed = true
	Input.parse_input_event(ev)
	Input.flush_buffered_events()
	await process_frame
	ev.pressed = false
	Input.parse_input_event(ev)
	Input.flush_buffered_events()
	await process_frame


func _find(player: Node, role: String) -> Node:
	for c in player.get_children():
		if "type" in c and c.type == role and not c.is_queued_for_deletion():
			return c
	return null


func _finds(player: Node, role: String) -> Array:
	return player.get_children().filter(
		func(c): return "type" in c and c.type == role and not c.is_queued_for_deletion()
	)


func _spawn(game: Node, player: Node, role: String, x: float, z: float) -> Node:
	var factions = load("res://source/match/FactionCatalog.gd")
	var sc: PackedScene = load(factions.scene_path(player.faction, role))
	var u: Node = sc.instantiate()
	game._setup_and_spawn_unit(u, Transform3D(Basis(), Vector3(x, 0, z)), player, false)
	await _frames(3)
	return u


func _sel(units: Array):
	var u = root.get_node("Utils")
	u.Match.select_units(u.Set.from_array(units))


func _boot_skirmish(faction := "bastion", opponent := "helix") -> Dictionary:
	var constants = root.get_node("Constants")
	var settings = load("res://source/data-model/MatchSettings.gd").new()
	settings.skirmish = true
	settings.advanced_start = true
	settings.map_path = "res://source/match/maps/PlainAndSimple.tscn"
	for i in 2:
		var ps = load("res://source/data-model/PlayerSettings.gd").new()
		ps.controller = constants.PlayerType.HUMAN if i == 0 else constants.PlayerType.SIMPLE_CLAIRVOYANT_AI
		ps.faction = faction if i == 0 else opponent
		ps.color = Color.GOLD if i == 0 else Color.RED
		settings.players.append(ps)
	var game = load("res://source/match/Skirmish.tscn").instantiate()
	game.settings = settings
	game.map = load(settings.map_path).instantiate()
	root.add_child(game)
	current_scene = game
	await _frames(30)
	var human = game._get_human_player()
	var enemy = get_nodes_in_group("players").filter(func(p): return p != human)[0]
	enemy.set_process(false)
	return {"game": game, "human": human, "enemy": enemy}


func _teardown(game: Node):
	paused = false
	if current_scene == game:
		current_scene = null
	if is_instance_valid(game):
		game.queue_free()
	for _i in 10:
		if not is_instance_valid(game):
			break
		await process_frame
	await _frames(2)


func _run():
	root.get_node("SaveManager").autosaves_enabled = false
	_test_keybindings_v8()
	await _test_micro_and_groups()
	await _test_group_sync_subcast_castmove_siege_pause_repeat()

	for msg in _errors:
		push_error(msg)
	print("MicroErgonomicsRegression: %d failures" % _errors.size())
	await root.get_node("Globals").quit_game(0 if _errors.is_empty() else 1)


func _test_keybindings_v8():
	var kb = load("res://source/input/KeyBindings.gd")
	var opts = load("res://source/data-model/Options.gd")
	_check(int(kb.VERSION) >= 8, "KeyBindings VERSION must be >= 8")
	_check(kb.CORE["rotate_map_clockwise"][2] == KEY_BRACKETLEFT, "CW rotate must be [")
	_check(kb.CORE["rotate_map_counterclockwise"][2] == KEY_BRACKETRIGHT, "CCW rotate must be ]")
	_check(kb.CORE["reset_camera_rotation"][2] == KEY_BACKSPACE, "Reset cam must be Backspace")
	_check(kb.CORE["attack_move"][2] == KEY_A, "Attack move must be A")
	_check(kb.CORE["force_attack"][2] == (KEY_A | KEY_MASK_CTRL), "Force attack must be Ctrl+A")
	_check(kb.CORE["cycle_formation"][2] == KEY_F, "Cycle formation must be F")
	_check(kb.CORE["select_all_combat_units"][2] == KEY_F2, "Select army must be F2")
	_check(kb.CORE["quicksave_battle"][2] == KEY_F9, "Quicksave must be F9")
	_check(kb.CORE["quickload_battle"][2] == KEY_F10, "Quickload must be F10")
	_check("quick_cast" in opts.DEFAULTS, "Options.DEFAULTS must include quick_cast")
	for k in kb.CORE:
		if k.begins_with("rotate_map"):
			_check(int(kb.CORE[k][2]) not in [KEY_Q, KEY_W, KEY_E, KEY_R], "QWER must not rotate map")
	var migrated: Dictionary = kb.normalize({"version": 7, "keys": {"rotate_map_clockwise": KEY_Q}})
	_check(
		int(migrated.get("version", 0)) >= 8 and migrated.get("keys", {}).get("rotate_map_clockwise", 0) != KEY_Q,
		"v7->v8 normalization must liberate Q"
	)


func _test_micro_and_groups():
	var ctx = await _boot_skirmish("bastion", "helix")
	var game = ctx.game
	var human = ctx.human
	var cam: Camera3D = game.get_node("IsometricCamera3D")

	# Q casts ability without rotating camera
	var tk = _find(human, "Tank")
	var yaw0: float = cam.rotation.y
	_sel([tk])
	await _push_key(KEY_Q)
	_check(absf(cam.rotation.y - yaw0) < 0.001, "Q must never rotate camera")
	_check(tk.abilities.get_ability("smoke_screen").cooldown_left > 0.0, "Q must trigger Tank smoke_screen")

	# F cycles formation
	var inf = _find(human, "Infantry")
	_sel([inf])
	var form0: String = inf.manual_orders.formation
	await _push_key(KEY_F)
	_check(inf.manual_orders.formation != form0, "F must cycle unit formation")

	# Alt+2 steal removes from group 1; Shift+2 appends; F2 skips non-combatants
	var tks = _finds(human, "Tank")
	var dr = await _spawn(game, human, "Drone", 24, 24)
	_sel([inf])
	await _push_key(KEY_1, KEY_MASK_CTRL)
	_sel([inf, tks[0]])
	await _push_key(KEY_2, KEY_MASK_ALT)
	_check(not inf.is_in_group("unit_group_1") and inf.is_in_group("unit_group_2"), "Alt+2 must steal from group 1")
	_sel([tks[1]])
	await _push_key(KEY_2, KEY_MASK_SHIFT)
	_check(tks[1].is_in_group("unit_group_2"), "Shift+2 must append to group 2")
	await _push_key(KEY_F2)
	for u in get_nodes_in_group("selected_units"):
		_check(u.type not in ["Worker", "RepairRobot", "Drone"], "F2 must exclude " + u.type)
	_check(not dr.is_in_group("selected_units"), "F2 must exclude Drone")

	# F5..F8 camera bookmarks
	var org: Vector3 = cam.global_position
	await _push_key(KEY_F5, KEY_MASK_CTRL)
	cam.set_position_safely(org + Vector3(12, 0, 12))
	await _push_key(KEY_F5)
	_check(cam.global_position.distance_to(org) < 1.0, "F5 must restore saved bookmark")
	var cur: Vector3 = cam.global_position
	await _push_key(KEY_F6)
	_check(cam.global_position.distance_to(cur) < 0.05, "Unset F6 bookmark must be safe no-op")

	await _teardown(game)


func _test_group_sync_subcast_castmove_siege_pause_repeat():
	var ctx = await _boot_skirmish("bastion", "helix")
	var game = ctx.game
	var human = ctx.human
	var d_orders = game.hud.direct_orders
	var cma_script = load("res://source/match/units/actions/CastMoveAction.gd")
	var orders_script = load("res://source/match/orders/ManualOrders.gd")

	# Group Sync (Siege Anchor mixed state -> all active)
	var s1 = await _spawn(game, human, "AdvancedTank", 18, 20)
	var s2 = await _spawn(game, human, "AdvancedTank", 22, 20)
	s1.abilities.trigger("siege_anchor")
	_sel([s1, s2])
	_check(d_orders.activate_ability("siege_anchor"), "Group sync siege_anchor failed")
	await _frames(3)
	_check(
		s1.abilities.get_ability("siege_anchor").is_active and s2.abilities.get_ability("siege_anchor").is_active,
		"Group sync must anchor both SiegeColossus units"
	)

	# SiegeColossus 15m / 22m & 1.2s auto-unanchor on move
	_check(is_equal_approx(s1.attack_range, 22.0), "Anchored SiegeColossus must have 22m range")
	s1.manual_orders.submit(orders_script.point_order("move", Vector3(28, 0, 20)))
	await _frames(85)
	_check(not s1.abilities.get_ability("siege_anchor").is_active, "SiegeColossus must auto-unanchor on move")
	_check(is_equal_approx(s1.attack_range, 15.0), "Unanchored SiegeColossus must return to 15m range")

	# Smart Nearest-Ready Sub-Cast + CastMoveAction + Shift queueing
	var pt := Vector3(32, 0, 30)
	var r_far = await _spawn(game, human, "RocketInfantry", 21, 30)
	var r_near = await _spawn(game, human, "RocketInfantry", 29, 30)
	_sel([r_far, r_near])
	d_orders.arm_ability("guided_salvo")
	d_orders._commit_ability(pt, null)
	_check(
		r_near.abilities.get_ability("guided_salvo").cooldown_left > 0.0
		and r_far.abilities.get_ability("guided_salvo").cooldown_left == 0.0,
		"Smart sub-cast must fire nearest ready unit only"
	)
	var r_far2 = await _spawn(game, human, "RocketInfantry", 10, 10)
	_sel([r_far2])
	d_orders.arm_ability("guided_salvo")
	d_orders._commit_ability(Vector3(45, 0, 10), null)
	_check(r_far2.action != null and r_far2.action.get_script() == cma_script, "Out-of-range cast must queue CastMoveAction")
	# Shift-queue move after CastMoveAction
	r_far2.manual_orders.submit(orders_script.point_order("move", Vector3(12, 0, 12)), true)
	_check(r_far2.manual_orders.pending.size() >= 1, "Shift-queue after CastMoveAction must append order")

	# Tactical Pause pre-casting
	var tk = _find(human, "Tank")
	tk.abilities.get_ability("smoke_screen").cooldown_left = 0.0
	_sel([tk])
	paused = true
	_check(d_orders.activate_ability("smoke_screen"), "Pause pre-cast must accept ready ability")
	paused = false
	await _frames(6)
	_check(tk.abilities.get_ability("smoke_screen").cooldown_left > 0.0, "Pre-cast ability must trigger on unpause")

	# Auto-Repeat production & insufficient-resource pause
	var bks = _find(human, "Barracks")
	human.resource_a = 500
	human.resource_b = 500
	bks.production_queue.set_auto_repeat("Infantry", true)
	_check("Infantry" in bks.production_queue.auto_repeat_roles, "Auto-repeat role must register")
	await _frames(6)
	_check(bks.production_queue.size() >= 1, "Auto-repeat must queue Infantry when funded")
	while bks.production_queue.size() > 0:
		bks.production_queue.cancel(bks.production_queue.get_elements()[-1])
	human.resource_a = 0
	await _frames(6)
	_check(bks.production_queue.size() == 0, "Auto-repeat must pause without error at 0 resources")

	await _teardown(game)
