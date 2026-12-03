extends "res://source/match/Match.gd"

signal player_eliminated(player)

const Catalog = preload("res://source/match/BastionCatalog.gd")
var finished = false
var result = ""
var hud = null
var alerts = null
var units_produced = 0
var battle_record
var campaign_story = null
var campaign_hero = null
var campaign_scenario = null
var progress_path: String = ""
var hub_state_path: String = ""
var relay_scores: Dictionary = {0: 500, 1: 500}
var _relay_drain_accum: float = 0.0
var _old_god_mode = false
var _defeat_timers = {}


func _enter_tree():
	_old_god_mode = FeatureFlags.god_mode
	FeatureFlags.god_mode = false
	super()


func _ready():
	super()
	get_node("Menu").queue_free()
	_camera.process_mode = Node.PROCESS_MODE_ALWAYS
	# Whole-army formations need an overview above the dense bottom console.
	_camera.size_max = Constants.Match.SKIRMISH_CAMERA_MAX_SIZE
	_camera.set_size_safely(24)
	var human = _get_human_player()
	if human != null:
		human.get_node("StructurePlacementHandler").process_mode = (Node.PROCESS_MODE_ALWAYS)
	get_node("Handlers/UnitGroupSelectionHandler").process_mode = Node.PROCESS_MODE_ALWAYS
	find_child("Minimap").process_mode = Node.PROCESS_MODE_ALWAYS
	alerts = load("res://source/match/alerts/BattleAlerts.gd").new()
	add_child(alerts)
	hud = _create_hud()
	add_child(hud)
	add_child(load("res://source/match/effects/BattlePresentation.gd").new())
	for player in get_tree().get_nodes_in_group("players"):
		_defeat_timers[player] = 60.0
	MatchSignals.unit_production_finished.connect(func(_unit, _producer): units_produced += 1)
	battle_record = load("res://source/match/BattleRecord.gd").new()
	add_child(battle_record)
	if not settings.mission_id.is_empty():
		campaign_hero = load("res://source/match/campaign/CampaignHero.gd").new()
		campaign_hero.name = "CampaignHero"
		add_child(campaign_hero)
		campaign_scenario = load("res://source/match/campaign/CampaignScenario.gd").new()
		campaign_scenario.name = "CampaignScenario"
		add_child(campaign_scenario)
	_attach_campaign_story.call_deferred()


func _attach_campaign_story():
	if campaign_story != null:
		return
	var story = load("res://source/match/campaign/CampaignStory.gd")
	if story.supports(self):
		campaign_story = story.new()
		campaign_story.name = "CampaignStory"
		add_child(campaign_story)
	elif not settings.mission_id.is_empty():
		load("res://source/match/campaign/CampaignHubState.gd").new().apply_to_campaign(self)


func _spawn_player_units(player, spawn_transform):
	var hcap: float = clampf(float(player.handicap), 0.75, 1.5) if "handicap" in player else 1.0
	player.resource_a = roundi((140 if settings.advanced_start else 80) * hcap)
	player.resource_b = roundi((60 if settings.advanced_start else 12) * hcap)
	player.resource_a *= settings.starting_resources_multiplier
	player.resource_b *= settings.starting_resources_multiplier
	var roster = [
		["CommandCenter", Vector3.ZERO],
		["Worker", Vector3(-3, 0, 4)],
		["Worker", Vector3(-1, 0, 4)],
		["Worker", Vector3(1, 0, 4)],
		["Worker", Vector3(3, 0, 4)],
		["Infantry", Vector3(-1, 0, 6)],
		["Infantry", Vector3(1, 0, 6)]
	]
	if settings.advanced_start:
		roster += [
			["PowerPlant", Vector3(-6, 0, 0)],
			["Barracks", Vector3(0, 0, -6)],
			["VehicleFactory", Vector3(6, 0, 0)],
			["CommandLab", Vector3(6, 0, 6)],
			["RepairDepot", Vector3(-6, 0, 6)],
			["Tank", Vector3(-2, 0, 9)],
			["Tank", Vector3(2, 0, 9)],
			["RepairRobot", Vector3(0, 0, 9)]
		]
	var origin = spawn_transform.origin
	var direction = -1.0 if origin.z > map.size.y / 2.0 else 1.0
	# Shift advanced bases inward to fit buildings on the smaller legacy maps.
	origin.x = clamp(origin.x, 10.0, map.size.x - 10.0)
	origin.z = clamp(origin.z, 10.0, map.size.y - 10.0)
	for entry in roster:
		var point = origin + entry[1] * direction
		var unit = load(Catalog.scene_path(entry[0])).instantiate()
		_setup_and_spawn_unit(unit, Transform3D(Basis(), point), player, false)


func _physics_process(delta):
	super(delta)
	if finished or hud == null:
		return
	if campaign_hero != null:
		campaign_hero.step(delta)
		if finished:
			return
	if "victory_mode" in settings and settings.victory_mode == "relay_domination":
		_tick_relay_domination(delta)
		if finished:
			return
	_check_outcome(delta)


func _relay_control_nodes() -> Array:
	var nodes: Array = []
	if map == null:
		return nodes
	if "relays" in map:
		for r in map.relays:
			if is_instance_valid(r) and r not in nodes:
				nodes.append(r)
	if "points_of_interest" in map:
		for s in map.points_of_interest:
			if is_instance_valid(s) and "kind" in s and s.kind in ["data_relay", "refinery"] and s not in nodes:
				nodes.append(s)
	return nodes


func _team_key_for_player(player_node, players_list: Array) -> int:
	if player_node == null:
		return -1
	if "team" in player_node and int(player_node.team) >= 0:
		return int(player_node.team)
	return players_list.find(player_node)


func _tick_relay_domination(delta: float):
	var nodes: Array = _relay_control_nodes()
	if nodes.is_empty():
		return
	var players_list: Array = get_cached_group("players")
	var team_counts: Dictionary = {}
	for p in players_list:
		if _defeat_timers.get(p, 1.0) <= 0.0:
			continue
		var tk: int = _team_key_for_player(p, players_list)
		if tk >= 0:
			if not team_counts.has(tk):
				team_counts[tk] = 0
			if not relay_scores.has(tk):
				relay_scores[tk] = 500
	if team_counts.size() < 2:
		return
	for node in nodes:
		if not is_instance_valid(node) or not "captured_by" in node or node.captured_by == null:
			continue
		var tk: int = _team_key_for_player(node.captured_by, players_list)
		if tk >= 0 and team_counts.has(tk):
			team_counts[tk] = int(team_counts[tk]) + 1
	var max_count: int = -1
	var leaders: Array = []
	for tk in team_counts:
		var c: int = int(team_counts[tk])
		if c > max_count:
			max_count = c
			leaders = [tk]
		elif c == max_count:
			leaders.append(tk)
	# Tie at the top (including 0 == 0) produces zero strategic point drain.
	if leaders.size() != 1:
		return
	var leader_team: int = leaders[0]
	_relay_drain_accum += delta
	while _relay_drain_accum >= 1.0:
		_relay_drain_accum -= 1.0
		var any_alive_opponent: bool = false
		for tk in team_counts:
			if tk == leader_team:
				continue
			relay_scores[tk] = maxi(0, int(relay_scores.get(tk, 500)) - 1)
			if int(relay_scores[tk]) > 0:
				any_alive_opponent = true
		if not any_alive_opponent:
			finished = true
			var human = _get_human_player()
			var human_team: int = _team_key_for_player(human, players_list)
			result = (
				"Finished"
				if human == null
				else ("Victory" if leader_team == human_team else "Defeat")
			)
			if hud != null and hud.has_method("show_result"):
				hud.show_result(result)
			return


func _create_hud():
	return load("res://source/match/hud/SkirmishHUD.gd").new()


func _check_outcome(delta):
	var survivors = []
	for player in _defeat_timers:
		# Zero is a persistent eliminated state, including after save restoration.
		if _defeat_timers[player] <= 0:
			continue
		# An existing, completed headquarters is itself a live unit. In the
		# indexed path no whole-army scan is needed to establish survival.
		if player.indexed_rosters and player.has_completed_structure("CommandCenter"):
			_defeat_timers[player] = 60.0
			survivors.append(player)
			continue
		var units = player.live_units()
		if player.has_completed_structure("CommandCenter"):
			_defeat_timers[player] = 60.0
		else:
			_defeat_timers[player] = maxf(0, _defeat_timers[player] - delta)
		if units.is_empty() or _defeat_timers[player] <= 0:
			_eliminate(player, units)
		else:
			survivors.append(player)
	var human = _get_human_player()
	if human != null:
		var allies = survivors.filter(func(side): return human.is_allied_with(side))
		var enemies = survivors.filter(func(side): return not human.is_allied_with(side))
		if enemies.is_empty() or allies.is_empty():
			finished = true
			result = (
				"Draw"
				if survivors.is_empty()
				else ("Victory" if not allies.is_empty() else "Defeat")
			)
			if hud != null and hud.has_method("show_result"):
				hud.show_result(result)
	else:
		var teams_alive = {}
		for survivor in survivors:
			teams_alive[survivor.team] = true
		if survivors.is_empty() or teams_alive.size() <= 1:
			finished = true
			result = "Draw" if survivors.is_empty() else "Finished"
			if hud != null and hud.has_method("show_result"):
				hud.show_result(result)


func _finish(outcome: String):
	if finished:
		return
	finished = true
	result = outcome
	if hud != null and hud.has_method("show_result"):
		hud.show_result(result)


func surrender(player):
	if finished or not _defeat_timers.has(player) or _defeat_timers[player] <= 0.0:
		return
	player.set_meta("surrendered", true)
	_eliminate(player, player.live_units())


func _eliminate(player, units):
	_defeat_timers[player] = 0.0
	player.set_process(false)
	player.set_physics_process(false)
	# A defeated commander's remaining army surrenders; it cannot keep fighting
	# or rebuild while the other free-for-all participants continue.
	for unit in units:
		if not is_instance_valid(unit):
			continue
		unit.process_mode = Node.PROCESS_MODE_DISABLED
		unit.set_process(false)
		unit.set_physics_process(false)
		var mv = unit.get_node_or_null("Movement")
		if mv != null:
			mv.set_physics_process(false)
			mv.avoidance_enabled = false
			NavigationServer3D.agent_set_paused(mv.get_rid(), true)
		var ob = unit.get_node_or_null("MovementObstacle")
		if ob != null:
			NavigationServer3D.obstacle_set_paused(ob.get_rid(), true)
			var poly = ob.get_node_or_null("PolygonAvoidance")
			if poly != null:
				NavigationServer3D.obstacle_set_paused(poly.get_rid(), true)
	for unit in units:
		if not is_instance_valid(unit):
			continue
		if unit.get_parent() != null:
			unit.get_parent().remove_child(unit)
		unit.queue_free()
	if navigation != null and navigation.has_method("mark_avoidance_order_dirty"):
		navigation.mark_avoidance_order_dirty()
	if "_army_groups" in player:
		player._army_groups.clear()
	for site in load("res://source/match/world/PointOfInterestCatalog.gd").sites(self):
		if site.captured_by == player:
			site.captured_by = null
			site._ownership_changed(null)
			site._update_presentation()
		if site.candidate == player:
			site.candidate = null
			site.progress = 0.0
	battlefield.invalidate()
	player_eliminated.emit(player)


func result_summary():
	var seconds = int(simulation_time)
	var human = _get_human_player()
	var pop_count = human.population() if human != null else 0
	return (
		(
			"Battle time %02d:%02d\nYour surviving units: %d / 100"
			% [seconds / 60, seconds % 60, pop_count]
		)
		+ "\n\n"
		+ battle_record.summary()
	)


func objective_text():
	var human = _get_human_player()
	if human == null:
		return "Eliminate rival commanders."
	var players = _defeat_timers.keys()
	players.erase(human)
	players.push_front(human)
	var recovery = []
	for player in players:
		if (
			not _defeat_timers.has(player)
			or _defeat_timers[player] <= 0
			or player.has_completed_structure("CommandCenter")
		):
			continue
		var seconds = maxi(0, ceili(_defeat_timers[player]))
		recovery.append(
			(
				"Your HQ · complete a rebuild within %ds." % seconds
				if player == human
				else (
					tr("Ally HQ · rebuild within %ds.") % seconds
					if human.is_allied_with(player)
					else "Enemy HQ · prevent a rebuild for %ds." % seconds
				)
			)
		)
	if not recovery.is_empty():
		return "\n".join(recovery)

	var text = "Destroy enemy HQ · prevent rebuilding for 60s."
	if "victory_mode" in settings and settings.victory_mode == "relay_domination":
		var players_list: Array = get_cached_group("players")
		var h_team: int = _team_key_for_player(human, players_list)
		var my_score: int = int(relay_scores.get(h_team, 500))
		var enemy_score: int = 0
		for tk in relay_scores:
			if tk != h_team:
				enemy_score = maxi(enemy_score, int(relay_scores[tk]))
		var nodes: Array = _relay_control_nodes()
		var owned_nodes: int = nodes.filter(
			func(n): return "captured_by" in n and n.captured_by != null and human.is_allied_with(n.captured_by)
		).size()
		text = (
			tr("Relay Domination · Yours %d vs Enemy %d · Sites %d/%d")
			% [my_score, enemy_score, owned_nodes, nodes.size()]
		)
	elif settings.players.size() > 2:
		text = (
			tr("Eliminate every rival HQ. Prevent rebuilding for 60 seconds. Rivals left: %d.")
			% (
				_defeat_timers
				. keys()
				. filter(
					func(side): return not human.is_allied_with(side) and _defeat_timers[side] > 0
				)
				. size()
			)
		)
	if "relays" in map and not map.relays.is_empty():
		var owned = (
			map.relays.filter(func(relay): return relay.captured_by == _get_human_player()).size()
		)
		text += (
			"\nRelays %d/%d · Infantry hold 10s for local vision." % [owned, map.relays.size()]
		)
	return text


func restart():
	Engine.time_scale = 1.0
	get_tree().paused = false
	var loading = load("res://source/main-menu/Loading.tscn").instantiate()
	loading.match_settings = settings.duplicate(true)
	loading.map_path = settings.map_path
	get_tree().root.add_child(loading)
	get_tree().current_scene = loading
	queue_free()


func _exit_tree():
	FeatureFlags.god_mode = _old_god_mode
