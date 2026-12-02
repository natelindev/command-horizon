extends SceneTree

var _errors = []
var _progress_path = ""


func _initialize():
	create_timer(300).timeout.connect(
		func():
			push_error("M1_2Regression timed out")
			quit(1)
	)
	_run.call_deferred()


func _run():
	var save_manager = root.get_node("SaveManager")
	save_manager.autosaves_enabled = false
	var globals = root.get_node("Globals")
	var original_locale = TranslationServer.get_locale()
	TranslationServer.set_locale("en")
	globals.options.restore({"screen": 1, "edge_scrolling": false, "language": "en"})
	_progress_path = "user://m1-2-progress-%d.json" % OS.get_process_id()

	await _test_resource_b_removed()
	await _test_campaign_story_intro()
	_test_campaign_catalog_order()
	await _test_world_codex_tabs()
	await _test_selection_elevated_and_group()
	_test_unit_counters_tactical()

	if FileAccess.file_exists(_progress_path):
		DirAccess.remove_absolute(_progress_path)
	TranslationServer.set_locale(original_locale)
	for message in _errors:
		push_error(message)
	print("M1.2 regression: %d failures" % _errors.size())
	await globals.quit_game(0 if _errors.is_empty() else 1)


func _check(condition: bool, message: String):
	if not condition:
		_errors.append(message)


func _frames(count: int):
	for i in count:
		await process_frame


func _make_match_settings(mission_id: String, map_path: String):
	var settings = load("res://source/data-model/MatchSettings.gd").new()
	settings.skirmish = true
	settings.mission_id = mission_id
	settings.map_path = map_path
	var constants = root.get_node("Constants")
	for index in 2:
		var side = load("res://source/data-model/PlayerSettings.gd").new()
		side.controller = (
			constants.PlayerType.HUMAN if index == 0 else constants.PlayerType.SIMPLE_CLAIRVOYANT_AI
		)
		side.faction = "bastion" if index == 0 else "helix"
		side.difficulty = 1
		settings.players.append(side)
	return settings


func _test_resource_b_removed():
	var specs = [
		{
			"name": "FirstOrdersMap",
			"mission": "first_orders",
			"scene": "res://source/match/campaign/FirstOrders.tscn",
			"map": "res://source/match/maps/FirstOrdersMap.tscn",
			"expected_a": 18,
		},
		{
			"name": "SplitSignalMap",
			"mission": "split_signal",
			"scene": "res://source/match/campaign/SplitSignal.tscn",
			"map": "res://source/match/maps/SplitSignalMap.tscn",
			"expected_a": 18,
		},
		{
			"name": "BrokenFoundryMap",
			"mission": "broken_foundry",
			"scene": "res://source/match/campaign/BrokenFoundry.tscn",
			"map": "res://source/match/maps/BrokenFoundryMap.tscn",
			"expected_a": 12,
		},
		{
			"name": "CommandHorizonMap",
			"mission": "command_horizon",
			"scene": "res://source/match/campaign/CommandHorizon.tscn",
			"map": "res://source/match/maps/CommandHorizonMap.tscn",
			"expected_a": 18,
		},
	]
	for spec in specs:
		var settings = _make_match_settings(spec.mission, spec.map)
		var game = load(spec.scene).instantiate()
		game.settings = settings
		game.map = load(spec.map).instantiate()
		if "progress_path" in game:
			game.progress_path = _progress_path
		root.add_child(game)
		current_scene = game
		for side in get_nodes_in_group("players"):
			side.set_process(false)
		game.get_node("IsometricCamera3D").set_physics_process(false)
		await _frames(3)
		var deposits = get_nodes_in_group("resource_units")
		var count_a := 0
		var count_b := 0
		for deposit in deposits:
			if "resource_b" in deposit:
				count_b += 1
			elif "resource_a" in deposit:
				count_a += 1
		_check(count_b == 0, "%s spawned %d ResourceB deposits" % [spec.name, count_b])
		_check(
			count_a == spec.expected_a,
			"%s expected %d ResourceA deposits, got %d" % [spec.name, spec.expected_a, count_a]
		)
		paused = false
		game.queue_free()
		await _frames(5)

	# Verify AuthoredBattlefield with mission_id != "" spawns 6 ResourceA per field and 0 ResourceB.
	var authored_settings = _make_match_settings(
		"", "res://source/match/maps/battlefields/DesertFrontierMap.tscn"
	)
	var authored_game = load("res://source/match/Skirmish.tscn").instantiate()
	authored_game.settings = authored_settings
	authored_game.map = load(authored_settings.map_path).instantiate()
	root.add_child(authored_game)
	current_scene = authored_game
	for side in get_nodes_in_group("players"):
		side.set_process(false)
	authored_game.get_node("IsometricCamera3D").set_physics_process(false)
	await _frames(3)
	for child in authored_game.map.get_node("Resources").get_children():
		child.free()
	authored_game.hud.set_process(false)
	authored_game.settings.mission_id = "bastion_cinder_ford"
	authored_game.map._place_fields()
	await _frames(2)
	var authored_deposits := get_nodes_in_group("resource_units")
	var authored_a := 0
	var authored_b := 0
	var has_campaign_home := false
	for deposit in authored_deposits:
		if "resource_b" in deposit:
			authored_b += 1
		elif "resource_a" in deposit:
			authored_a += 1
			if deposit.resource_a == 400:
				has_campaign_home = true
	_check(authored_b == 0, "AuthoredBattlefield campaign spawned %d ResourceB" % authored_b)
	_check(
		authored_a == authored_game.map._fields().size() * 6,
		(
			"AuthoredBattlefield campaign expected %d ResourceA, got %d"
			% [authored_game.map._fields().size() * 6, authored_a]
		)
	)
	_check(has_campaign_home, "AuthoredBattlefield campaign did not use CAMPAIGN_STOCKS")
	_check(
		authored_game.map.field_points(Vector2.ZERO, Vector2(10, 0)).size() == 7,
		"AuthoredBattlefield.field_points() contract changed"
	)
	paused = false
	authored_game.queue_free()
	await _frames(5)


func _test_campaign_story_intro():
	var settings = _make_match_settings(
		"first_orders", "res://source/match/maps/FirstOrdersMap.tscn"
	)
	var game = load("res://source/match/campaign/FirstOrders.tscn").instantiate()
	game.settings = settings
	game.map = load(settings.map_path).instantiate()
	game.progress_path = _progress_path
	root.add_child(game)
	current_scene = game
	game.get_node("IsometricCamera3D").set_physics_process(false)
	game._attach_campaign_story()
	var story = game.campaign_story
	_check(story != null, "CampaignStory missing on FirstOrders")
	if story != null:
		_check(story.start_briefing(true), "start_briefing(true) returned false")
		_check(story.cinematic, "Briefing did not enter cinematic state")
		_check("first_orders.briefing" in story.seen, "Briefing cue was not marked seen")
		_check(
			not ("first_orders.intro" in story.seen),
			"CampaignStory.start_briefing prematurely swallowed .intro into seen"
		)
		story.skip_briefing()
		_check(not story.cinematic, "skip_briefing did not exit cinematic state")
		await _frames(3)
		_check(
			"first_orders.intro" in story.seen,
			"CampaignStory._observe() did not auto-cue .intro after briefing"
		)
		_check(
			(
				story._active_cue == "first_orders.intro"
				or story.current.get("id", "").begins_with("first_orders.intro")
			),
			"first_orders.intro did not start playing after briefing skip"
		)
	paused = false
	game.queue_free()
	await _frames(5)


func _test_campaign_catalog_order():
	var catalog = load("res://source/match/campaign/CampaignCatalog.gd")
	var bastion_order: Array = catalog.ORDER.get("bastion", [])
	_check(
		(
			bastion_order.size() >= 3
			and bastion_order[0] == "supply_line"
			and bastion_order[1] == "first_orders"
		),
		"CampaignCatalog.ORDER.bastion does not start with supply_line -> first_orders"
	)
	var ops: Dictionary = catalog.operations()
	_check(ops["supply_line"].number == "01", "supply_line number is not 01")
	_check(ops["supply_line"].act == 1, "supply_line act is not 1")
	_check(ops["first_orders"].number == "02", "first_orders number is not 02")
	_check(ops["first_orders"].act == 2, "first_orders act is not 2")
	_check(catalog.next_operation("supply_line") == "first_orders", "next(supply_line) wrong")
	_check(catalog.next_operation("first_orders") == "split_signal", "next(first_orders) wrong")


func _test_world_codex_tabs():
	var world = load("res://source/main-menu/World.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	await _frames(2)
	for idx in world.TABS.size():
		world._select_tab(idx)
		await _frames(1)
		var entry = world.TABS[idx]
		if entry.id == "split":
			_check(not world._unit_strip.visible, "Split tab showed unit strip")
		else:
			_check(world._unit_strip.visible, "%s tab hid unit strip" % entry.id)
			var count: int = world._unit_strip.get_child_count()
			_check(
				count >= 4, "%s codex unit strip expected >= 4 icons, got %d" % [entry.id, count]
			)
	world.queue_free()
	await _frames(4)


class SlopeAndPlateauMap:
	extends RefCounted

	func is_elevated() -> bool:
		return true

	func height_at(point: Vector2) -> float:
		# Flat high plateau for x <= 2, gentle walkable ramp 2..6, low basin for x >= 6.
		if point.x <= 2.0:
			return 3.0
		if point.x >= 6.0:
			return 0.0
		return 3.0 * (6.0 - point.x) / 4.0


class MockTerrainNav:
	extends RefCounted
	var plateau := true

	func has_plateau_advantage(_pos: Vector3) -> bool:
		return plateau


class MockNav:
	extends RefCounted
	var terrain := MockTerrainNav.new()


class MockStage:
	extends Node3D
	var map = SlopeAndPlateauMap.new()
	var navigation := MockNav.new()
	var restoring := false


class MockTech:
	extends RefCounted
	var completed := []


class MockSide:
	extends Node3D
	var faction := "bastion"
	var color := Color("78c8ee")
	var technology = null


class MockArmedUnit:
	extends Node3D
	signal selected
	signal deselected
	var hp := 100.0
	var hp_max := 100.0
	var attack_range := 6.0
	var radius := 0.9
	var type := "Tank"
	var movement_domain := 1
	var player:
		get:
			return get_parent()
	var _match = null

	func terrain_advantage() -> bool:
		return _match.navigation.terrain.has_plateau_advantage(global_position)


class MockUnarmedUnit:
	extends Node3D
	signal selected
	signal deselected
	var hp := 60.0
	var hp_max := 60.0
	var attack_range = null
	var radius := 0.6
	var type := "Worker"
	var movement_domain := 1
	var player:
		get:
			return get_parent()
	var _match = null


func _test_selection_elevated_and_group():
	var stage := MockStage.new()
	root.add_child(stage)
	var side := MockSide.new()
	stage.add_child(side)

	var sel_scene = load("res://source/match/units/traits/Selection.tscn")
	var u1 := MockArmedUnit.new()
	u1._match = stage
	u1.position = Vector3(0.0, 3.0, 0.0)
	side.add_child(u1)
	var s1 = sel_scene.instantiate()
	u1.add_child(s1)

	# 1. Single elevated plateau unit keeps circle and expands downhill ring by +25%
	s1.select()
	await _frames(1)
	_check(s1._circle.visible, "Elevated plateau unit hid _circle")
	_check(
		is_equal_approx(s1._circle.global_position.y, 3.04),
		"Elevated plateau _circle y=%f expected 3.04" % s1._circle.global_position.y
	)
	_check(s1._range_ring != null and s1._range_ring.visible, "Elevated unit hid _range_ring")
	var ring_aabb: AABB = s1._range_ring.get_aabb()
	_check(
		ring_aabb.position.y >= 0.07 and ring_aabb.end.y <= 3.10,
		"Range ring sampled outside terrain height bounds: %s" % str(ring_aabb)
	)
	_check(
		ring_aabb.end.x > u1.global_position.x + 7.0,
		"Downhill plateau direction did not expand range ring by +25%% (end.x=%f)" % ring_aabb.end.x
	)

	# 2. Unit on walkable slope tilts _circle normal away from Vector3.UP
	u1.position = Vector3(4.0, 1.5, 0.0)
	s1._process(0.016)
	_check(
		is_equal_approx(s1._circle.global_position.y, 1.54),
		"Slope _circle y=%f expected 1.54" % s1._circle.global_position.y
	)
	_check(
		s1._circle.global_basis.y.x > 0.3,
		(
			"Slope _circle normal did not tilt with terrain gradient: %s"
			% str(s1._circle.global_basis.y)
		)
	)

	# 3. Multi-select merged range envelope on _group_range_ring, individual rings hidden
	var u2 := MockArmedUnit.new()
	u2._match = stage
	u2.position = Vector3(8.0, 0.0, 0.0)
	side.add_child(u2)
	var s2 = sel_scene.instantiate()
	u2.add_child(s2)
	stage.navigation.terrain.plateau = false
	u1.position = Vector3(0.0, 3.0, 0.0)
	s2.select()
	await _frames(1)
	_check(not s1._range_ring.visible, "Multi-select kept individual _range_ring on unit 1")
	_check(
		s2._range_ring == null or not s2._range_ring.visible,
		"Multi-select kept individual _range_ring on unit 2"
	)
	_check(
		s1._group_range_ring != null and s1._group_range_ring.visible,
		"Multi-select did not display merged _group_range_ring"
	)
	var group_aabb_before: AABB = s1._group_range_ring.get_aabb()
	u2.position = Vector3(12.0, 0.0, 0.0)
	s1._process(0.016)
	var group_aabb_after: AABB = s1._group_range_ring.get_aabb()
	_check(
		group_aabb_after.end.x > group_aabb_before.end.x + 3.0,
		"Moving unit 2 did not update merged _group_range_ring"
	)

	s2.deselect()
	_check(
		not s1._group_range_ring.visible and s1._range_ring.visible,
		"Deselecting second unit did not hide group envelope and restore single ring"
	)

	# 4. Mixed 1 armed + 1 unarmed (Tank + Worker): individual _range_ring hidden,
	#    _group_range_ring visible, updates on movement, restores single ring on Worker deselect,
	#    and transfers cleanly when 2 armed + 1 unarmed drops to 1 armed + 1 unarmed.
	var worker := MockUnarmedUnit.new()
	worker._match = stage
	worker.position = Vector3(3.0, 2.25, 0.0)
	side.add_child(worker)
	var w_sel = sel_scene.instantiate()
	worker.add_child(w_sel)
	w_sel.select()
	await _frames(1)
	_check(
		s1._range_ring != null and not s1._range_ring.visible,
		"Mixed 1 armed + 1 unarmed retained individual _range_ring"
	)
	_check(
		w_sel._range_ring == null or not w_sel._range_ring.visible,
		"Unarmed worker displayed individual _range_ring"
	)
	_check(
		s1._group_range_ring != null and s1._group_range_ring.visible,
		"Mixed 1 armed + 1 unarmed hid _group_range_ring"
	)
	var mixed_aabb_before: AABB = s1._group_range_ring.get_aabb()
	u1.position = Vector3(1.0, 3.0, 4.0)
	s1._process(0.016)
	var mixed_aabb_after: AABB = s1._group_range_ring.get_aabb()
	_check(
		mixed_aabb_after.end.z > mixed_aabb_before.end.z + 3.0,
		"Moving armed unit in mixed selection did not update _group_range_ring"
	)
	w_sel.deselect()
	_check(
		not s1._group_range_ring.visible and s1._range_ring.visible,
		"Deselecting worker did not hide _group_range_ring and restore single _range_ring"
	)

	# 2 armed + 1 unarmed -> free armed[0] -> 1 armed + 1 unarmed transfers _group_range_ring cleanly
	s2.select()
	w_sel.select()
	await _frames(1)
	_check(
		s1._group_range_ring.visible and not s1._range_ring.visible,
		"2 armed + 1 unarmed did not show _group_range_ring on armed[0]"
	)
	u1.queue_free()
	await _frames(3)
	_check(
		s2._range_ring == null or not s2._range_ring.visible,
		"2 armed + 1 unarmed -> 1 armed + 1 unarmed retained individual _range_ring on survivor"
	)
	_check(
		s2._group_range_ring != null and s2._group_range_ring.visible,
		"2 armed + 1 unarmed -> 1 armed + 1 unarmed lost _group_range_ring on survivor"
	)

	# 5. Stationary dynamic attack_range / tank_stabilizers change rebuilds rings immediately
	var mixed_dyn_before: AABB = s2._group_range_ring.get_aabb()
	u2.attack_range = 10.0
	s2._process(0.016)
	var mixed_dyn_after: AABB = s2._group_range_ring.get_aabb()
	_check(
		mixed_dyn_after.size.x > mixed_dyn_before.size.x + 6.0,
		"Stationary attack_range change did not rebuild _group_range_ring"
	)

	w_sel.deselect()
	_check(
		not s2._group_range_ring.visible and s2._range_ring != null and s2._range_ring.visible,
		"Deselecting worker from survivor did not restore single _range_ring"
	)
	var single_dyn_before: AABB = s2._range_ring.get_aabb()
	u2.attack_range = 13.0
	s2._process(0.016)
	var single_dyn_after: AABB = s2._range_ring.get_aabb()
	_check(
		single_dyn_after.size.x > single_dyn_before.size.x + 5.0,
		"Stationary attack_range change did not rebuild single _range_ring"
	)
	var tech := MockTech.new()
	side.technology = tech
	tech.completed.append("tank_stabilizers")
	s2._process(0.016)
	var stab_after: AABB = s2._range_ring.get_aabb()
	_check(
		stab_after.size.x > single_dyn_after.size.x + 2.5,
		"Stationary tank_stabilizers completion did not rebuild single _range_ring"
	)

	s2.deselect()
	_check(not s2._range_ring.visible, "Deselecting last unit kept _range_ring visible")
	stage.queue_free()
	await _frames(4)
	await _test_selection_group_armed_recovery(sel_scene)


func _test_selection_group_armed_recovery(sel_scene):
	var stage := MockStage.new()
	root.add_child(stage)
	stage.navigation.terrain.plateau = false
	var side := MockSide.new()
	stage.add_child(side)

	var u1 := MockArmedUnit.new()
	u1._match = stage
	u1.position = Vector3(0.0, 3.0, 0.0)
	side.add_child(u1)
	var s1 = sel_scene.instantiate()
	u1.add_child(s1)

	var u2 := MockArmedUnit.new()
	u2._match = stage
	u2.position = Vector3(8.0, 0.0, 0.0)
	side.add_child(u2)
	var s2 = sel_scene.instantiate()
	u2.add_child(s2)

	var w1 := MockUnarmedUnit.new()
	w1._match = stage
	w1.position = Vector3(3.0, 2.25, 0.0)
	side.add_child(w1)
	var ws1 = sel_scene.instantiate()
	w1.add_child(ws1)

	var w2 := MockUnarmedUnit.new()
	w2._match = stage
	w2.position = Vector3(6.0, 0.0, 0.0)
	side.add_child(w2)
	var ws2 = sel_scene.instantiate()
	w2.add_child(ws2)

	var w3 := MockUnarmedUnit.new()
	w3._match = stage
	w3.position = Vector3(10.0, 0.0, 0.0)
	side.add_child(w3)
	var ws3 = sel_scene.instantiate()
	w3.add_child(ws3)

	# 1. Mixed 1 armed + 1 unarmed: attack_range 6.0 -> 0.0 -> 6.0 while stationary
	s1.select()
	ws1.select()
	await _frames(1)
	_check(
		s1._group_range_ring != null and s1._group_range_ring.visible,
		"Recovery 1: initial mixed selection hid _group_range_ring"
	)
	u1.attack_range = 0.0
	s1._process(0.016)
	_check(
		not s1._group_range_ring.visible and s1._show_group_range,
		"Recovery 1: dropping attack_range to 0.0 did not hide ring cleanly"
	)
	u1.attack_range = 6.0
	s1._process(0.016)
	_check(
		s1._group_range_ring.visible,
		"Recovery 1: restoring attack_range to 6.0 left _group_range_ring hidden"
	)
	_check(
		s1._range_ring == null or not s1._range_ring.visible,
		"Recovery 1: mixed selection leaked individual _range_ring"
	)
	s1.deselect()
	ws1.deselect()

	# 2. 2 armed + 1 unarmed: both armed drop to 0.0, then non-owner u2 recovers to 6.0
	s1.select()
	s2.select()
	ws1.select()
	await _frames(1)
	_check(
		s1._group_range_ring != null and s1._group_range_ring.visible,
		"Recovery 2: initial 2 armed + 1 unarmed hid _group_range_ring"
	)
	u1.attack_range = 0.0
	u2.attack_range = 0.0
	s1._process(0.016)
	_check(
		not s1._group_range_ring.visible and s1._show_group_range,
		"Recovery 2: dropping both armed units to 0.0 did not hide ring cleanly"
	)
	u2.attack_range = 6.0
	s1._process(0.016)
	_check(
		s1._group_range_ring.visible,
		"Recovery 2: non-owner u2 recovering to 6.0 left _group_range_ring hidden"
	)
	_check(
		s1._range_ring == null or not s1._range_ring.visible,
		"Recovery 2: leaked individual _range_ring after non-owner recovery"
	)
	s1.deselect()
	s2.deselect()
	ws1.deselect()

	# 3. 2 unarmed -> one gains attack_range=6.0 while stationary, plus owner transfer on deselect/free
	ws1.select()
	ws2.select()
	await _frames(1)
	_check(
		ws1._show_group_range and not ws2._show_group_range,
		"Recovery 3: 2 unarmed did not assign _show_group_range to selected[0]"
	)
	_check(
		ws1._group_range_ring == null or not ws1._group_range_ring.visible,
		"Recovery 3: 2 unarmed showed _group_range_ring prematurely"
	)
	w2.attack_range = 6.0
	ws1._process(0.016)
	_check(
		ws1._group_range_ring != null and ws1._group_range_ring.visible,
		"Recovery 3: 2 unarmed -> w2 gains attack_range=6.0 did not show _group_range_ring"
	)
	w2.attack_range = null
	ws1._process(0.016)
	_check(
		not ws1._group_range_ring.visible,
		"Recovery 3: resetting w2 attack_range=null did not hide _group_range_ring"
	)

	ws3.select()
	await _frames(1)
	ws1.deselect()
	_check(
		not ws1._show_group_range,
		"Recovery 3: deselecting selected[0] kept _show_group_range on w1"
	)
	_check(
		ws2._show_group_range and not ws3._show_group_range,
		"Recovery 3: deselecting selected[0] did not transfer _show_group_range to w2"
	)
	w2.queue_free()
	await _frames(3)
	_check(
		not ws3._show_group_range and ws3._show_range,
		"Recovery 3: freeing selected[0] in 2 unarmed left _show_group_range on single survivor"
	)

	var w4 := MockUnarmedUnit.new()
	w4._match = stage
	w4.position = Vector3(12.0, 0.0, 0.0)
	side.add_child(w4)
	var ws4 = sel_scene.instantiate()
	w4.add_child(ws4)
	ws1.select()
	ws4.select()
	await _frames(1)
	_check(
		ws1._show_group_range and not ws3._show_group_range and not ws4._show_group_range,
		"Recovery 3: w1 did not hold _show_group_range as selected[0] before queue_free()"
	)
	w1.queue_free()
	await _frames(3)
	_check(
		ws3._show_group_range and not ws4._show_group_range,
		"Recovery 3: freeing selected[0] owner did not transfer _show_group_range to w3"
	)
	w4.attack_range = 6.0
	ws3._process(0.016)
	_check(
		ws3._group_range_ring != null and ws3._group_range_ring.visible,
		"Recovery 3: transferred owner w3 did not show _group_range_ring when w4 gained range"
	)

	ws3.deselect()
	ws4.deselect()
	_check(
		not ws3._show_group_range and not ws3._group_range_ring.visible,
		"Recovery 3: deselecting transferred owner left _show_group_range or ring active"
	)
	stage.queue_free()
	await _frames(4)


func _test_unit_counters_tactical():
	var counters = load("res://source/match/combat/UnitCounters.gd")
	var bastion_tip: String = counters.format_tooltip("RocketInfantry", "bastion")
	var helix_tip: String = counters.format_tooltip("RocketInfantry", "helix")
	var frontier_tip: String = counters.format_tooltip("RocketInfantry", "frontier")
	_check(
		bastion_tip == helix_tip and bastion_tip == frontier_tip,
		"UnitCounters tooltips still depend on viewer faction"
	)
	_check(
		(
			bastion_tip.contains("Main Battle Armor")
			and bastion_tip.contains("Long-Range Precision Marksman")
		),
		"UnitCounters tooltip missing tactical role labels"
	)
	var bastion_facts: Array = counters.format_facts("Tank", "bastion")
	var helix_facts: Array = counters.format_facts("Tank", "helix")
	_check(bastion_facts == helix_facts, "UnitCounters facts still depend on viewer faction")
	TranslationServer.set_locale("zh_CN")
	var zh_tip: String = counters.format_tooltip("Bomber", "frontier")
	_check(
		zh_tip.contains("总部") and zh_tip.contains("兵营") and zh_tip.contains("车辆工厂"),
		"UnitCounters zh_CN structure tactical labels missing: %s" % zh_tip
	)
	TranslationServer.set_locale("en")
