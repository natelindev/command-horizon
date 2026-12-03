extends RefCounted

## Frontier 04: Wren (SaltwindBasinMap)
## Rook infiltration + rescue Wren taking over vehicle bay + Choice 2 payoff (frontier_prisoners):
##   Choice A (spared prisoners): Lt. Voss arrives at 6:00 (phase_timer >= 360s) with 2 Heavy Tanks + Repair Truck!
##   Choice B (no mercy): 0 Voss units spawn, black-market strike instead.
## CRITICAL: Must pass Suite05 F23_T1_04 and F23_T2_04!
const CAMP_POS := Vector3(96.0, 0.0, 80.0)
const SOUTH_DIKE := Vector3(52.0, 0.0, 130.0)

var _wren_rescued := false
var _reinforced := false
var _warden_wave := false


func setup(scenario, _game) -> void:
	scenario.stage = 0
	var human = scenario._human_player()
	var enemy = scenario._enemy_player()
	if human != null:
		scenario.spawn_unit_for(human, "Tank", Vector3(32.0, 0.0, 32.0), "RookEscort_1")
		scenario.spawn_unit_for(human, "AdvancedTank", Vector3(36.0, 0.0, 34.0), "FrontierMortar_1")
	if enemy != null:
		for i in 3:
			scenario.spawn_unit_for(enemy, "CombatRobot", CAMP_POS + Vector3(-4.0 + i * 4.0, 0.0, 0.0), "CampWarden_%d" % i)
	scenario.spawn_black_box_pickup("frontier_wren", Vector3(72.0, 0.0, 112.0))
	scenario.add_zone_marker(CAMP_POS, 7.0, Color(0.92, 0.58, 0.30, 0.8), "Detention Camp")
	scenario.announce("Rescue Wren: Breach the salt-flat labor camp and free Wren's vehicle bay!")


func step(scenario, game, _delta: float) -> void:
	var human = scenario._human_player()
	var enemy = scenario._enemy_player()
	if not _wren_rescued and human != null and game.battlefield != null:
		var friendly := false
		var hostile := false
		for u in game.battlefield.nearby_units(CAMP_POS, 7.5):
			if is_instance_valid(u) and u.hp != null and u.hp > 0.0:
				if u.player == human:
					friendly = true
				elif enemy != null and u.player == enemy:
					hostile = true
		if friendly and not hostile:
			_wren_rescued = true
			scenario.stage = maxi(scenario.stage, 1)
			scenario.spawn_unit_for(human, "Worker", CAMP_POS, "Wren_Operator")
			scenario.spawn_unit_for(human, "Tank", CAMP_POS + Vector3(3.0, 0.0, 3.0), "LiberatedBayTank_1")
			scenario.allied_squads.append({"id": "wren_liberated", "count": 2})
			scenario.announce("Wren rescued! Captured vehicle bay now producing Frontier armor!")
	if not _warden_wave and scenario.phase_timer >= 180.0 and enemy != null:
		_warden_wave = true
		for i in 3:
			var r := "AdvancedTank" if i == 2 else "Tank"
			var u = scenario.spawn_unit_for(enemy, r, Vector3(158.0, 0.0, 128.0 + i * 3.0))
			scenario.issue_attack_move(u, CAMP_POS)
		scenario.announce("Helix Chief Warden counterattack advancing from the northeast!")
	if not _reinforced and scenario.phase_timer >= 360.0:
		_reinforced = true
		var choice: String = str(scenario.applied_choices.get("frontier_prisoners", ""))
		if choice == "A":
			if human != null:
				scenario.spawn_unit_for(human, "Tank", SOUTH_DIKE, "VossTank_1")
				scenario.spawn_unit_for(human, "Tank", SOUTH_DIKE + Vector3(3.5, 0.0, 0.0), "VossTank_2")
				scenario.spawn_unit_for(human, "RepairRobot", SOUTH_DIKE + Vector3(1.8, 0.0, 3.0), "VossRepair_1")
				scenario.allied_squads.append({"id": "voss_reinforcements", "count": 3})
				scenario.stage = maxi(scenario.stage, 2)
				scenario.announce("Lt. Voss breaches the south dike with Bastion Heavy Tanks to repay your mercy!")
		else:
			if enemy != null:
				var strike: Node = scenario.spawn_unit_for(enemy, "CombatRobot", Vector3(144.0, 0.0, 120.0), "WardenReinforce_1")
				scenario.issue_attack_move(strike, CAMP_POS)
			scenario.announce("No Bastion aid arrives — fight through the Warden encirclement alone!")
	if _wren_rescued and scenario.phase_timer >= 420.0:
		var enemies_near := 0
		if game.battlefield != null and enemy != null:
			for u in game.battlefield.nearby_units(CAMP_POS, 25.0):
				if is_instance_valid(u) and u.player == enemy and u.hp > 0.0:
					enemies_near += 1
		if enemies_near == 0:
			scenario.finish_victory("Wren liberated and the salt-basin wardens defeated!")


func capture_state(_scenario = null, _game = null, _ref: Callable = Callable()) -> Dictionary:
	return {"wren": _wren_rescued, "reinf": _reinforced, "warden": _warden_wave}


func restore_runtime(scenario, _game, _entities: Dictionary = {}) -> void:
	restore_state(scenario.saved_module_state)
	scenario.spawn_black_box_pickup("frontier_wren", Vector3(72.0, 0.0, 112.0))
	scenario.add_zone_marker(CAMP_POS, 7.0, Color(0.92, 0.58, 0.30, 0.8), "Detention Camp")


func restore_state(saved: Dictionary) -> void:
	_wren_rescued = bool(saved.get("wren", _wren_rescued))
	_reinforced = bool(saved.get("reinf", _reinforced))
	_warden_wave = bool(saved.get("warden", _warden_wave))
