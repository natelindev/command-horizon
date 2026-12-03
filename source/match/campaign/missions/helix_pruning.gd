extends RefCounted

## Helix 04: Pruning (PinebreakValleyMap)
## West-to-east 0.4m/s orbital purge beam + Director Arden enforcers + evacuation beacon for Ilan.
const EVAC_BEACON := Vector3(154.0, 0.0, 118.0)

var _beam_x: float = 12.0
var _beam_tick: float = 0.0
var _evac_charge: float = 0.0
var _enforcer_cd: float = 35.0
var _ilan: Node = null


func setup(scenario, _game) -> void:
	var human = scenario._human_player()
	var enemy = scenario._enemy_player()
	if human != null:
		_ilan = scenario.spawn_unit_for(human, "SupplyTruck", Vector3(44.0, 0.0, 62.0), "IlanTransport")
		scenario.spawn_unit_for(human, "Helicopter", Vector3(36.0, 0.0, 58.0), "PruningWing_1")
		scenario.allied_squads.append({"id": "pruning_wing", "role": "Helicopter"})
	if enemy != null:
		for i in 3:
			scenario.spawn_unit_for(enemy, "CombatRobot", EVAC_BEACON + Vector3(-14.0, 0.0, -4.0 + i * 4.0), "ArdenEnforcer_%d" % i)
	scenario.spawn_black_box_pickup("helix_pruning", Vector3(114.0, 0.0, 44.0))
	scenario.add_zone_marker(EVAC_BEACON, 6.5, Color(0.25, 0.92, 0.85, 0.8), "Evac Beacon")
	scenario.announce("Pruning: Outrun CANTOR's 0.4 m/s orbital purge beam and charge the evacuation beacon for Ilan!")


func step(scenario, game, delta: float) -> void:
	var human = scenario._human_player()
	var enemy = scenario._enemy_player()
	var sz: Vector2 = game.map.size if game.map != null else Vector2(192, 160)
	_beam_x = minf(sz.x, _beam_x + 0.4 * delta)
	_beam_tick += delta
	if _beam_tick >= 1.5 and human != null:
		_beam_tick = 0.0
		for u in human.live_units():
			if is_instance_valid(u) and u.hp != null and u.hp > 0.0 and u.global_position.x < _beam_x - 2.0:
				u.receive_damage(scenario, 24.0, u.global_position, {"kind": "energy"})
	if is_instance_valid(_ilan) and _ilan.hp <= 0.0:
		scenario.finish_defeat("Ilan's evacuation transport was lost!")
		return
	if game.battlefield != null and human != null:
		var charging := false
		for u in game.battlefield.nearby_units(EVAC_BEACON, 7.5):
			if is_instance_valid(u) and u.player == human and u.hp != null and u.hp > 0.0:
				charging = true
				break
		if charging:
			_evac_charge += delta
			scenario.stage = maxi(scenario.stage, 1)
			if _evac_charge >= 35.0:
				scenario.stage = maxi(scenario.stage, 2)
				scenario.finish_victory("Evacuation portal charged — Ilan and civilians extracted!")
				return
	_enforcer_cd -= delta
	if _enforcer_cd <= 0.0 and enemy != null:
		_enforcer_cd = 40.0
		for i in 2:
			var u = scenario.spawn_unit_for(enemy, "Infantry", Vector3(sz.x - 16.0, 0.0, 76.0 + i * 4.0))
			scenario.issue_attack_move(u, EVAC_BEACON)
		scenario.announce("Director Arden's enforcement squad closing on the evacuation beacon!")


func capture_state(_scenario = null, _game = null, ref: Callable = Callable()) -> Dictionary:
	var ilan_id: String = str(ref.call(_ilan)) if is_instance_valid(_ilan) and ref.is_valid() else ""
	return {
		"beam_x": _beam_x,
		"beam_tick": _beam_tick,
		"evac": _evac_charge,
		"enf": _enforcer_cd,
		"ilan": ilan_id,
	}


func restore_runtime(scenario, _game, entities: Dictionary = {}) -> void:
	var saved: Dictionary = scenario.saved_module_state
	restore_state(saved)
	_ilan = scenario.resolve_unit(
		str(saved.get("ilan", "")), entities, saved.has("ilan"), "IlanTransport", scenario._human_player()
	)
	scenario.spawn_black_box_pickup("helix_pruning", Vector3(114.0, 0.0, 44.0))
	scenario.add_zone_marker(EVAC_BEACON, 6.5, Color(0.25, 0.92, 0.85, 0.8), "Evac Beacon")


func restore_state(saved: Dictionary) -> void:
	_beam_x = float(saved.get("beam_x", _beam_x))
	_beam_tick = float(saved.get("beam_tick", _beam_tick))
	_evac_charge = float(saved.get("evac", _evac_charge))
	_enforcer_cd = float(saved.get("enf", _enforcer_cd))
