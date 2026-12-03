extends RefCounted

## Bastion 05: Broken Foundry (EmberworksMap)
## Sgt. Kerrigan allied north defense + 2 overclocked factories + Kerrigan bridge detonation shake.
const NORTH_BRIDGE := Vector3(96.0, 0.0, 30.0)
const FOUNDRY_HUB := Vector3(146.0, 0.0, 80.0)

var _factories: Array = []
var _prod_timer: float = 25.0
var _bridge_detonated := false
var _kerrigan: Node = null


func setup(scenario, _game) -> void:
	var human = scenario._human_player()
	var enemy = scenario._enemy_player()
	if human != null:
		_kerrigan = scenario.spawn_unit_for(human, "AssaultInfantry", NORTH_BRIDGE + Vector3(-12.0, 0.0, 0.0), "SgtKerrigan")
		for i in 2:
			scenario.spawn_unit_for(human, "AssaultInfantry", NORTH_BRIDGE + Vector3(-14.0, 0.0, -3.0 + i * 6.0), "KerriganGuard_%d" % i)
			scenario.spawn_unit_for(human, "AntiGroundTurret", NORTH_BRIDGE + Vector3(-16.0, 0.0, -5.0 + i * 10.0), "NorthBunker_%d" % i)
		scenario.allied_squads.append({"id": "kerrigan_escort", "role": "AssaultInfantry", "commander": "Sgt. Kerrigan"})
	if enemy != null:
		for idx in 2:
			var fpos := Vector3(144.0, 0.0, 48.0 if idx == 0 else 112.0)
			var fac = scenario.spawn_unit_for(enemy, "VehicleFactory", fpos, "OverclockedFoundry_%d" % idx)
			if fac != null:
				_factories.append(fac)
	scenario.spawn_black_box_pickup("broken_foundry", Vector3(68.0, 0.0, 140.0))
	scenario.add_zone_marker(FOUNDRY_HUB, 6.0, Color(0.95, 0.40, 0.25, 0.75), "Foundry Core")
	scenario.announce("Broken Foundry: Sgt. Kerrigan holds the north! Destroy both overclocked Helix factories.")


func step(scenario, game, delta: float) -> void:
	var human = scenario._human_player()
	var enemy = scenario._enemy_player()
	var live_facs := _factories.filter(func(f): return is_instance_valid(f) and not f.is_queued_for_deletion() and f.hp > 0.0)
	_prod_timer -= delta
	if _prod_timer <= 0.0 and not live_facs.is_empty() and enemy != null:
		_prod_timer = 42.0
		for f in live_facs:
			var u = scenario.spawn_unit_for(enemy, "Tank", f.global_position + Vector3(-5.0, 0.0, 0.0))
			scenario.issue_attack_move(u, NORTH_BRIDGE)
	if not _bridge_detonated and live_facs.is_empty():
		_bridge_detonated = true
		scenario.stage = maxi(scenario.stage, 2)
		var cam = game.get_node_or_null("IsometricCamera3D")
		if cam != null and cam.has_method("begin_campaign_cinematic"):
			if cam.begin_campaign_cinematic():
				cam.cinematic_impulse(0.75)
		scenario.announce("Both overclocked factories destroyed — Kerrigan detonates the smelter bridge!")
		if is_instance_valid(_kerrigan) and _kerrigan.hp > 0.0 and human != null:
			scenario.spawn_unit_for(human, "Tank", Vector3(44.0, 0.0, 74.0), "AirdropRewardTank")
			scenario.allied_squads.append({"id": "kerrigan_supply_drop", "bonus": true})
		scenario.finish_victory("Foundry broken — path to Command Horizon opened!")


func capture_state(scenario = null, _game = null, ref: Callable = Callable()) -> Dictionary:
	var k_id: String = str(ref.call(_kerrigan)) if is_instance_valid(_kerrigan) and ref.is_valid() else ""
	return {
		"prod": _prod_timer,
		"detonated": _bridge_detonated,
		"factories": scenario.encode_units(_factories, ref) if scenario != null else [],
		"kerrigan": k_id,
	}


func restore_runtime(scenario, _game, entities: Dictionary = {}) -> void:
	var saved: Dictionary = scenario.saved_module_state
	restore_state(saved)
	_factories = scenario.resolve_units(
		saved.get("factories", []), entities, saved.has("factories"), ["OverclockedFoundry_"], scenario._enemy_player()
	)
	_kerrigan = scenario.resolve_unit(
		str(saved.get("kerrigan", "")), entities, saved.has("kerrigan"), "SgtKerrigan", scenario._human_player()
	)
	scenario.spawn_black_box_pickup("broken_foundry", Vector3(68.0, 0.0, 140.0))
	scenario.add_zone_marker(FOUNDRY_HUB, 6.0, Color(0.95, 0.40, 0.25, 0.75), "Foundry Core")


func restore_state(saved: Dictionary) -> void:
	_prod_timer = float(saved.get("prod", _prod_timer))
	_bridge_detonated = bool(saved.get("detonated", _bridge_detonated))
