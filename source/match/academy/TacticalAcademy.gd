extends RefCounted

## Five interactive Tactical Academy micro/macro trials with Bronze/Silver/Gold
## evaluation and idempotent CampaignHubState Tech Point awards.
const HubState = preload("res://source/match/campaign/CampaignHubState.gd")

const STAGES = [
	{
		"id": "01",
		"title": "Refining & Economy Discipline",
		"faction": "bastion",
		"opponent": "helix",
		"map": "res://source/match/maps/battlefields/DesertFrontierMap.tscn",
		"time_limit": 180.0,
		"gold_criteria": "Refine 30 Cores, field 2 Tanks, <= 150s, <= 3s brownout",
	},
	{
		"id": "02",
		"title": "High-Ground & Armor Flanking",
		"faction": "bastion",
		"opponent": "frontier",
		"map": "res://source/match/maps/battlefields/RedrockDivideMap.tscn",
		"time_limit": 150.0,
		"gold_criteria": "Defeat enemy armored detachment with < 20% casualties in <= 120s",
	},
	{
		"id": "03",
		"title": "Optic Stealth & Sensor Sweep",
		"faction": "helix",
		"opponent": "bastion",
		"map": "res://source/match/maps/battlefields/AlpineRelayMap.tscn",
		"time_limit": 150.0,
		"gold_criteria": "Detect and neutralize ambushes using Optic Cloak & Kite Drones in <= 120s",
	},
	{
		"id": "04",
		"title": "Hot-Zone Salvage & Canisters",
		"faction": "frontier",
		"opponent": "bastion",
		"map": "res://source/match/maps/battlefields/CopperBadlandsMap.tscn",
		"time_limit": 150.0,
		"gold_criteria": "Recover >= 25 Refined Core canisters from hot zones in <= 130s",
	},
	{
		"id": "05",
		"title": "Control Group Steal & Tactical Pause",
		"faction": "bastion",
		"opponent": "helix",
		"map": "res://source/match/maps/battlefields/DesertFrontierMap.tscn",
		"time_limit": 120.0,
		"gold_criteria": "Hold both sectors with Space pause & Alt+2 group steal in <= 120s",
	},
]

const MEDAL_RANK = {"none": 0, "bronze": 1, "silver": 2, "gold": 3}
const MEDAL_TP = {"none": 0, "bronze": 15, "silver": 30, "gold": 50}


class AcademyTrialRunner:
	extends Node
	var trial_index: int = 1
	var stage_id: String = "01"
	var time_limit: float = 120.0
	var elapsed: float = 0.0
	var cores_refined: int = 0
	var tanks_built: int = 0
	var canisters_collected: int = 0
	var brownout_seconds: float = 0.0
	var player_losses: int = 0
	var enemy_kills: int = 0
	var control_group_steals: int = 0
	var pause_used: bool = false
	var _recorded: bool = false
	var _configured: bool = false
	var _initial_enemy_units: int = 0
	var _unit_group_cache: Dictionary = {}

	func _ready() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS
		if not MatchSignals.resources_mined.is_connected(_on_resources_mined):
			MatchSignals.resources_mined.connect(_on_resources_mined)
		if not MatchSignals.unit_destroyed.is_connected(_on_unit_destroyed):
			MatchSignals.unit_destroyed.connect(_on_unit_destroyed)
		if not MatchSignals.unit_production_finished.is_connected(_on_unit_production_finished):
			MatchSignals.unit_production_finished.connect(_on_unit_production_finished)
		var game := get_parent()
		if game != null and game.has_node("Handlers/UnitGroupSelectionHandler"):
			var ug = game.get_node("Handlers/UnitGroupSelectionHandler")
			if ug.has_signal("groups_changed") and not ug.groups_changed.is_connected(_on_groups_changed):
				ug.groups_changed.connect(_on_groups_changed)
		_setup_scenario.call_deferred()

	func _exit_tree() -> void:
		if MatchSignals.resources_mined.is_connected(_on_resources_mined):
			MatchSignals.resources_mined.disconnect(_on_resources_mined)
		if MatchSignals.unit_destroyed.is_connected(_on_unit_destroyed):
			MatchSignals.unit_destroyed.disconnect(_on_unit_destroyed)
		if MatchSignals.unit_production_finished.is_connected(_on_unit_production_finished):
			MatchSignals.unit_production_finished.disconnect(_on_unit_production_finished)
		var game := get_parent()
		if game != null and is_instance_valid(game) and game.has_node("Handlers/UnitGroupSelectionHandler"):
			var ug = game.get_node("Handlers/UnitGroupSelectionHandler")
			if ug.has_signal("groups_changed") and ug.groups_changed.is_connected(_on_groups_changed):
				ug.groups_changed.disconnect(_on_groups_changed)

	func _setup_scenario() -> void:
		if _configured:
			return
		_configured = true
		var game := get_parent()
		if game == null or not is_instance_valid(game) or not game.has_method("_get_human_player"):
			return
		var human = game._get_human_player()
		if human == null:
			return
		var hq: Node = null
		for u in human.live_units():
			if u.type == "CommandCenter":
				hq = u
				break
		var anchor: Vector3 = hq.global_position if hq != null else Vector3(game.map.size.x * 0.25, 0.0, game.map.size.y * 0.25)
		var cat = load("res://source/match/FactionCatalog.gd")
		match trial_index:
			1:
				human.resource_a = maxi(human.resource_a, 180)
				_spawn_role(game, cat, human, "ForwardRefinery", anchor + Vector3(7.0, 0.0, 2.0))
			2:
				_spawn_role(game, cat, human, "RocketInfantry", anchor + Vector3(4.0, 0.0, 6.0))
				_spawn_role(game, cat, human, "SniperInfantry", anchor + Vector3(5.0, 0.0, 6.0))
				_spawn_role(game, cat, human, "AdvancedTank", anchor + Vector3(6.0, 0.0, 8.0))
			3:
				_spawn_role(game, cat, human, "SniperInfantry", anchor + Vector3(4.0, 0.0, 5.0))
				_spawn_role(game, cat, human, "SniperInfantry", anchor + Vector3(5.5, 0.0, 5.0))
				_spawn_role(game, cat, human, "Drone", anchor + Vector3(3.0, 0.0, 4.0))
				_spawn_role(game, cat, human, "CombatRobot", anchor + Vector3(7.0, 0.0, 5.0))
			4:
				for k in 4:
					_spawn_role(game, cat, human, "Tank", anchor + Vector3(4.0 + float(k) * 2.0, 0.0, 7.0))
				_spawn_role(game, cat, human, "CombatRobot", anchor + Vector3(12.0, 0.0, 7.0))
				_spawn_role(game, cat, human, "CrackRig", anchor + Vector3(6.0, 0.0, 4.0))
				if "refining_manager" in game and game.refining_manager != null:
					game.refining_manager.spawn_canisters(anchor + Vector3(10.0, 0.0, 10.0), 15, human, true)
			5:
				_spawn_role(game, cat, human, "Tank", anchor + Vector3(-4.0, 0.0, 8.0))
				_spawn_role(game, cat, human, "Infantry", anchor + Vector3(-2.0, 0.0, 8.0))
				_spawn_role(game, cat, human, "RocketInfantry", anchor + Vector3(4.0, 0.0, 8.0))
		_initial_enemy_units = 0
		for u in get_tree().get_nodes_in_group("units"):
			if is_instance_valid(u) and "player" in u and u.player != human:
				_initial_enemy_units += 1

	func _spawn_role(game, cat, player, role: String, pos: Vector3) -> void:
		var path: String = cat.scene_path(player.faction, role)
		if path.is_empty() or not ResourceLoader.exists(path):
			return
		var sc = load(path)
		if sc == null:
			return
		var ms: Vector2 = game.map.size if game.map != null else Vector2(128, 128)
		var clamped := pos.clamp(Vector3(6.0, 0.0, 6.0), Vector3(ms.x - 6.0, 0.0, ms.y - 6.0))
		clamped.y = game.map.height_at(Vector2(clamped.x, clamped.z)) if game.map != null else 0.0
		var u = sc.instantiate()
		game._setup_and_spawn_unit(u, Transform3D(Basis(), clamped), player, false)

	func _on_resources_mined(unit, resource_kind: String, amount: int) -> void:
		var game := get_parent()
		if game == null or not is_instance_valid(unit) or unit.player != game._get_human_player():
			return
		if resource_kind == "electronics":
			cores_refined += amount
			canisters_collected += amount

	func _on_unit_production_finished(unit, producer) -> void:
		var game := get_parent()
		if game == null or not is_instance_valid(unit) or not is_instance_valid(producer):
			return
		if producer.player == game._get_human_player() and unit.type == "Tank":
			tanks_built += 1

	func _on_groups_changed() -> void:
		var next_map: Dictionary = {}
		var stole := false
		for u in get_tree().get_nodes_in_group("controlled_units"):
			if not is_instance_valid(u):
				continue
			var uid: int = u.get_instance_id()
			var groups: Array[int] = []
			for gid in range(1, 10):
				if u.is_in_group("unit_group_%d" % gid):
					groups.append(gid)
			var prev: Array = _unit_group_cache.get(uid, [])
			for old_gid in prev:
				if old_gid not in groups and not groups.is_empty():
					stole = true
			next_map[uid] = groups
		_unit_group_cache = next_map
		if stole:
			control_group_steals += 1

	func _on_unit_destroyed(victim, _killer) -> void:
		var game := get_parent()
		if game == null or not is_instance_valid(victim) or not "player" in victim:
			return
		if victim.player == game._get_human_player():
			player_losses += 1
		else:
			enemy_kills += 1

	func _build_metrics(human) -> Dictionary:
		var tanks := tanks_built
		var live_tanks := 0
		for u in human.live_units() if human != null else []:
			if u.type == "Tank":
				live_tanks += 1
		tanks = maxi(tanks, live_tanks)
		var bonus := 20 if (trial_index == 5 and control_group_steals >= 1 and pause_used) else 0
		var score := clampi(enemy_kills * 15 + bonus - player_losses * 12, 0, 100)
		return {
			"cores": cores_refined,
			"tanks": tanks,
			"tanks_built": tanks_built,
			"canisters": canisters_collected,
			"brownout": brownout_seconds,
			"enemy_kills": enemy_kills,
			"control_group_steals": control_group_steals,
			"pause_used": pause_used,
			"score": score,
			"time": elapsed,
		}

	func _objectives_met(human) -> bool:
		var m := _build_metrics(human)
		match trial_index:
			1:
				return cores_refined >= 30 and int(m.tanks) >= 2
			2, 3:
				return enemy_kills >= maxi(3, _initial_enemy_units)
			4:
				return canisters_collected >= 25
			5:
				return control_group_steals >= 1 and pause_used and enemy_kills >= 2
		return false

	func _finish_trial(game, outcome: String, medal: String) -> void:
		_recorded = true
		if outcome == "Victory" and medal != "none":
			var acad = load("res://source/match/academy/TacticalAcademy.gd")
			acad.record_medal(stage_id, medal)
		if game.has_method("_finish"):
			game._finish(outcome)
		else:
			game.finished = true
			game.result = outcome
			if "hud" in game and game.hud != null and game.hud.has_method("show_result"):
				game.hud.show_result(outcome)

	func _physics_process(delta: float) -> void:
		var game := get_parent()
		if game == null or not is_instance_valid(game):
			return
		if get_tree().paused:
			pause_used = true
			return
		if "finished" in game and game.finished:
			if not _recorded:
				var human = game._get_human_player()
				var metrics := _build_metrics(human)
				var acad = load("res://source/match/academy/TacticalAcademy.gd")
				var medal: String = acad.evaluate_trial(trial_index, metrics)
				if game.result == "Victory" and medal != "none":
					acad.record_medal(stage_id, medal)
				_recorded = true
			return
		elapsed += delta
		var human = game._get_human_player()
		if human != null and human.is_brownout():
			brownout_seconds += delta
		if elapsed >= 1.0 and _objectives_met(human):
			var metrics := _build_metrics(human)
			var acad = load("res://source/match/academy/TacticalAcademy.gd")
			var medal: String = acad.evaluate_trial(trial_index, metrics)
			if medal in ["gold", "silver"]:
				_finish_trial(game, "Victory", medal)
				return
		if elapsed >= time_limit:
			var metrics := _build_metrics(human)
			var acad = load("res://source/match/academy/TacticalAcademy.gd")
			var medal: String = acad.evaluate_trial(trial_index, metrics)
			_finish_trial(game, "Victory" if medal != "none" else "Defeat", medal)


static func launch_trial(idx: int) -> Node:
	if idx < 1 or idx > STAGES.size():
		return null
	var spec: Dictionary = STAGES[idx - 1]
	var ms_cls = load("res://source/data-model/MatchSettings.gd")
	var ps_cls = load("res://source/data-model/PlayerSettings.gd")
	var scn = load("res://source/match/Skirmish.tscn")
	var map_scn = load(spec.map)
	if ms_cls == null or ps_cls == null or scn == null or map_scn == null:
		return null
	var settings = ms_cls.new()
	settings.skirmish = true
	settings.advanced_start = true
	settings.map_path = spec.map
	settings.mission_id = ""
	for i in 2:
		var p = ps_cls.new()
		p.controller = 1 if i == 0 else 2
		p.faction = spec.faction if i == 0 else spec.opponent
		p.color = Constants.Player.COLORS[i]
		p.difficulty = 0
		settings.players.append(p)
	var game: Node = scn.instantiate()
	game.settings = settings
	game.map = map_scn.instantiate()
	game.set_meta("academy_trial", idx)
	game.set_meta("time_limit", float(spec.time_limit))
	var runner := AcademyTrialRunner.new()
	runner.name = "AcademyTrialRunner"
	runner.trial_index = idx
	runner.stage_id = str(spec.id)
	runner.time_limit = float(spec.time_limit)
	game.add_child(runner)
	return game


static func evaluate_trial(idx: int, metrics: Dictionary) -> String:
	var time_s: float = float(metrics.get("time", 999.0))
	match idx:
		1:
			var cores: int = int(metrics.get("cores", 0))
			var tanks: int = int(metrics.get("tanks", 0))
			var brownout: float = float(metrics.get("brownout", 99.0))
			if cores >= 30 and tanks >= 2 and time_s <= 150.0 and brownout <= 3.0:
				return "gold"
			if cores >= 20 and tanks >= 1 and time_s <= 200.0 and brownout <= 10.0:
				return "silver"
			if cores >= 10:
				return "bronze"
			return "none"
		4:
			var canisters: int = int(metrics.get("canisters", 0))
			if canisters >= 25 and time_s <= 130.0:
				return "gold"
			if canisters >= 15 and time_s <= 180.0:
				return "silver"
			if canisters >= 8:
				return "bronze"
			return "none"
		_:
			var score: int = int(metrics.get("score", 0))
			if score >= 90 and time_s <= 120.0:
				return "gold"
			if score >= 60 and time_s <= 150.0:
				return "silver"
			if score >= 30:
				return "bronze"
			return "none"


static func record_medal(stage_id: String, medal: String, hub_path: String = "") -> bool:
	if not MEDAL_RANK.has(medal) or stage_id.is_empty():
		return false
	var target_path := HubState.PATH if hub_path.is_empty() else hub_path
	var st := HubState.new()
	st.read_state(target_path)
	var prev: String = str(st.academy_medals.get(stage_id, "none"))
	var prev_rank: int = int(MEDAL_RANK.get(prev, 0))
	var new_rank: int = int(MEDAL_RANK.get(medal, 0))
	if new_rank <= prev_rank:
		return true
	var delta_tp: int = maxi(0, int(MEDAL_TP.get(medal, 0)) - int(MEDAL_TP.get(prev, 0)))
	st.academy_medals[stage_id] = medal
	st.tech_points += delta_tp
	return st.save_state(target_path)
