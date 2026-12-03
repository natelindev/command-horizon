extends RefCounted

## Frontier 03: Salvage (CopperBadlandsMap)
## Rich canyon pit + Jori vs Hask + 180 Refined Cores or depot clear + Choice 2 (frontier_prisoners).
const PIT_CENTER := Vector3(112.0, 0.0, 112.0)
const DEPOT_POS := Vector3(168.0, 0.0, 152.0)

var _depot_turrets: Array = []
var _choice_triggered := false
var _wave_cd: float = 45.0


func setup(scenario, _game) -> void:
	var human = scenario._human_player()
	var enemy = scenario._enemy_player()
	if human != null:
		scenario.spawn_unit_for(human, "CombatRobot", Vector3(36.0, 0.0, 40.0), "Jori_Buggy")
		scenario.spawn_unit_for(human, "AdvancedTank", Vector3(34.0, 0.0, 44.0), "Hask_Rig")
		scenario.spawn_unit_for(human, "CrackRig", Vector3(40.0, 0.0, 40.0), "PitDistiller_1")
		scenario.allied_squads.append({"id": "salvage_crew", "role": "Worker", "factions": ["Jori", "Hask"]})
	if enemy != null:
		for i in 2:
			var t = scenario.spawn_unit_for(enemy, "AntiGroundTurret", DEPOT_POS + Vector3(-8.0, 0.0, -4.0 + i * 8.0), "DepotGuard_%d" % i)
			if t != null:
				_depot_turrets.append(t)
		scenario.spawn_unit_for(enemy, "Tank", Vector3(148.0, 0.0, 112.0), "PatrolArmor_1")
	scenario.spawn_wreck_at(Vector3(76.0, 0.0, 112.0), "Tank", "bastion", 52)
	scenario.spawn_wreck_at(Vector3(112.0, 0.0, 76.0), "Tank", "helix", 48)
	scenario.spawn_black_box_pickup("frontier_salvage", Vector3(112.0, 0.0, 148.0))
	scenario.add_zone_marker(DEPOT_POS, 7.0, Color(0.92, 0.58, 0.30, 0.8), "Bastion Depot")
	scenario.announce("Salvage: Distill 180 Refined Cores or break the Bastion supply depot in the copper pit!")


func step(scenario, _game, delta: float) -> void:
	var human = scenario._human_player()
	var enemy = scenario._enemy_player()
	if human == null:
		return
	var depot_broken := _depot_turrets.all(func(t): return not is_instance_valid(t) or t.hp <= 0.0)
	if not _choice_triggered and (depot_broken or human.resource_b >= 140):
		_choice_triggered = true
		scenario.stage = maxi(scenario.stage, 1)
		scenario.present_moral_choice(
			"frontier_prisoners",
			"Bastion garrison surrenders! Hask urges mercy; Jori wants to execute and loot:",
			"[A] Spare the wounded Bastion soldiers (Hask)",
			"[B] Execute & strip the depot (+150 TP, Jori)",
			func(branch):
				if branch == "B":
					load("res://source/match/campaign/CampaignHubState.gd").new().record_mission_rewards("frontier_salvage_loot", true, true, scenario._resolve_hub_path())
					scenario.announce("Jori raids the depot — immediate spoils, no Bastion quarter!")
				else:
					scenario.announce("Hask releases the wounded — Lt. Voss will remember this mercy!")
		)
	_wave_cd -= delta
	if _wave_cd <= 0.0 and enemy != null:
		_wave_cd = 50.0
		var u = scenario.spawn_unit_for(enemy, "Tank", DEPOT_POS + Vector3(-12.0, 0.0, 0.0))
		scenario.issue_attack_move(u, Vector3(76.0, 0.0, 112.0))
	if human.resource_b >= 180 or (depot_broken and _choice_triggered and scenario.phase_timer >= 120.0):
		scenario.stage = maxi(scenario.stage, 2)
		scenario.finish_victory("Copper pit refined quota secured!")


func capture_state(scenario = null, _game = null, ref: Callable = Callable()) -> Dictionary:
	return {
		"choice": _choice_triggered,
		"wave": _wave_cd,
		"turrets": scenario.encode_units(_depot_turrets, ref) if scenario != null else [],
	}


func restore_runtime(scenario, _game, entities: Dictionary = {}) -> void:
	var saved: Dictionary = scenario.saved_module_state
	restore_state(saved)
	_depot_turrets = scenario.resolve_units(
		saved.get("turrets", []), entities, saved.has("turrets"), ["DepotGuard_"], scenario._enemy_player()
	)
	scenario.spawn_black_box_pickup("frontier_salvage", Vector3(112.0, 0.0, 148.0))
	scenario.add_zone_marker(DEPOT_POS, 7.0, Color(0.92, 0.58, 0.30, 0.8), "Bastion Depot")


func restore_state(saved: Dictionary) -> void:
	_choice_triggered = bool(saved.get("choice", _choice_triggered))
	_wave_cd = float(saved.get("wave", _wave_cd))
