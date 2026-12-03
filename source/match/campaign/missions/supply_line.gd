extends RefCounted

## Bastion 01: Supply Line (DesertFrontierMap)
## Dynamic 3-truck relief convoy + Lt. Voss armored escort + ridge ambush + Nyx intercept.
const CHECKPOINTS := [
	Vector3(46.0, 0.0, 64.0),
	Vector3(96.0, 0.0, 66.0),
	Vector3(152.0, 0.0, 108.0),
]

var _trucks: Array = []
var _leg: int = 0
var _ambush_1 := false
var _ambush_2 := false
var _nyx_intercept := false
var _last_order_time: float = -10.0


func setup(scenario, game) -> void:
	scenario.no_base_mission = true
	var human = scenario._human_player()
	var enemy = scenario._enemy_player()
	if human != null:
		for i in 3:
			var t = scenario.spawn_unit_for(human, "SupplyTruck", Vector3(22.0 + i * 2.5, 0.0, 34.0), "ReliefTruck_%d" % i)
			if t != null:
				_trucks.append(t)
		scenario.spawn_unit_for(human, "Tank", Vector3(28.0, 0.0, 38.0), "VossTank_1")
		scenario.spawn_unit_for(human, "RepairRobot", Vector3(25.0, 0.0, 39.0), "ConvoyMender_1")
		for j in 3:
			scenario.spawn_unit_for(human, "Infantry", Vector3(30.0 + j * 1.6, 0.0, 35.0), "EscortSquad_%d" % j)
		scenario.allied_squads.append({"id": "voss_convoy_escort", "role": "Tank", "commander": "Lt. Voss"})
		scenario.allied_squads.append({"id": "relief_convoy", "trucks": 3})
	if enemy != null:
		for j in 3:
			scenario.spawn_unit_for(enemy, "Infantry", Vector3(54.0 + j * 1.8, 0.0, 60.0), "RidgePicket_%d" % j)
	scenario.spawn_black_box_pickup("supply_line", Vector3(118.0, 0.0, 84.0))
	scenario.add_zone_marker(CHECKPOINTS[2], 6.0, Color(0.9, 0.78, 0.35, 0.7), "Extraction")
	scenario.announce("Supply Line: Escort Lt. Voss's 3 relief trucks along the highway!")
	_order_convoy(scenario)


func _order_convoy(scenario) -> void:
	var dest: Vector3 = CHECKPOINTS[mini(_leg, CHECKPOINTS.size() - 1)]
	for i in _trucks.size():
		var t = _trucks[i]
		if is_instance_valid(t) and not t.is_queued_for_deletion() and t.hp > 0.0:
			scenario.issue_move(t, dest + Vector3(0.0, 0.0, (i - 1) * 2.4))


func _live_trucks() -> Array:
	return _trucks.filter(func(t): return is_instance_valid(t) and not t.is_queued_for_deletion() and t.hp > 0.0)


func step(scenario, _game, _delta: float) -> void:
	var live := _live_trucks()
	if live.size() < 2 and scenario.phase_timer > 5.0:
		scenario.finish_defeat("Too many relief trucks lost!")
		return
	if scenario.phase_timer - _last_order_time >= 6.0:
		_last_order_time = scenario.phase_timer
		_order_convoy(scenario)
	var enemy = scenario._enemy_player()
	if not _ambush_1 and scenario.phase_timer >= 20.0:
		_ambush_1 = true
		scenario.stage = maxi(scenario.stage, 1)
		if enemy != null:
			for i in 3:
				var u = scenario.spawn_unit_for(enemy, "Infantry", Vector3(72.0 + i * 2.0, 0.0, 42.0))
				scenario.issue_attack_move(u, CHECKPOINTS[0])
			var tk = scenario.spawn_unit_for(enemy, "Tank", Vector3(76.0, 0.0, 46.0))
			scenario.issue_attack_move(tk, CHECKPOINTS[0])
		scenario.announce("Ridge ambush! Clear the sandstone escarpment ahead!")
	if not _nyx_intercept and scenario.phase_timer >= 55.0:
		_nyx_intercept = true
		scenario.stage = maxi(scenario.stage, 2)
		if enemy != null:
			var nyx = scenario.spawn_unit_for(enemy, "SniperInfantry", Vector3(114.0, 0.0, 56.0), "NyxScout")
			scenario.issue_attack_move(nyx, CHECKPOINTS[1])
			for i in 2:
				var fl = scenario.spawn_unit_for(enemy, "CombatRobot", Vector3(116.0 + i * 2.5, 0.0, 58.0))
				scenario.issue_attack_move(fl, CHECKPOINTS[1])
		scenario.announce("Intercepted Spectre Nyx transmission! Flankers incoming!")
	if not _ambush_2 and scenario.phase_timer >= 90.0:
		_ambush_2 = true
		if enemy != null:
			for i in 2:
				var tk = scenario.spawn_unit_for(enemy, "Tank", Vector3(148.0, 0.0, 92.0 + i * 3.0))
				scenario.issue_attack_move(tk, CHECKPOINTS[2])
	var target: Vector3 = CHECKPOINTS[mini(_leg, CHECKPOINTS.size() - 1)]
	for t in live:
		if Vector2(t.global_position.x - target.x, t.global_position.z - target.z).length() <= 7.5:
			if _leg < CHECKPOINTS.size() - 1:
				_leg += 1
				scenario.stage = maxi(scenario.stage, _leg)
				_order_convoy(scenario)
				scenario.announce("Convoy reached checkpoint %d — pressing forward!" % _leg)
			else:
				scenario.stage = maxi(scenario.stage, 3)
				scenario.finish_victory("Relief convoy reached Meridian outskirts!")
			break


func capture_state(scenario = null, _game = null, ref: Callable = Callable()) -> Dictionary:
	return {
		"leg": _leg,
		"a1": _ambush_1,
		"a2": _ambush_2,
		"nyx": _nyx_intercept,
		"last_order": _last_order_time,
		"trucks": scenario.encode_units(_trucks, ref) if scenario != null else [],
	}


func restore_runtime(scenario, _game, entities: Dictionary = {}) -> void:
	scenario.no_base_mission = true
	var saved: Dictionary = scenario.saved_module_state
	restore_state(saved)
	_trucks = scenario.resolve_units(
		saved.get("trucks", []), entities, saved.has("trucks"), ["ReliefTruck_"], scenario._human_player()
	)
	scenario.spawn_black_box_pickup("supply_line", Vector3(118.0, 0.0, 84.0))
	scenario.add_zone_marker(CHECKPOINTS[2], 6.0, Color(0.9, 0.78, 0.35, 0.7), "Extraction")


func restore_state(saved: Dictionary) -> void:
	_leg = int(saved.get("leg", _leg))
	_ambush_1 = bool(saved.get("a1", _ambush_1))
	_ambush_2 = bool(saved.get("a2", _ambush_2))
	_nyx_intercept = bool(saved.get("nyx", _nyx_intercept))
	_last_order_time = float(saved.get("last_order", _last_order_time))
