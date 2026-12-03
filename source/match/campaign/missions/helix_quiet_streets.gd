extends RefCounted

## Helix 01: Quiet Streets (CoastalFoundryMap)
## Restore 3 blackout city substations + medical convoy escort + zero-brownout bonus.
const SUBSTATIONS := [
	Vector3(58.0, 0.0, 56.0),
	Vector3(96.0, 0.0, 80.0),
	Vector3(134.0, 0.0, 56.0),
]

var _lit: Array = [false, false, false]
var _brownout_ever := false
var _medical_truck: Node = null
var _convoy_started := false


func setup(scenario, _game) -> void:
	var human = scenario._human_player()
	var enemy = scenario._enemy_player()
	if human != null:
		scenario.spawn_unit_for(human, "SniperInfantry", Vector3(34.0, 0.0, 38.0), "QuietRecon_1")
		scenario.spawn_unit_for(human, "Infantry", Vector3(36.0, 0.0, 40.0), "OrderPatrol_1")
		_medical_truck = scenario.spawn_unit_for(human, "SupplyTruck", Vector3(32.0, 0.0, 44.0), "MedicalConvoy_1")
		scenario.allied_squads.append({"id": "quiet_recon", "role": "SniperInfantry"})
	if enemy != null:
		for i in SUBSTATIONS.size():
			scenario.spawn_unit_for(enemy, "Infantry", SUBSTATIONS[i] + Vector3(3.0, 0.0, 2.0))
	scenario.spawn_black_box_pickup("helix_quiet_streets", Vector3(56.0, 0.0, 124.0))
	for i in SUBSTATIONS.size():
		scenario.add_zone_marker(SUBSTATIONS[i], 5.0, Color(0.25, 0.85, 0.96, 0.75), "Substation %d" % (i + 1))
	scenario.announce("Quiet Streets: Restore all 3 substations without brownout and escort the medical convoy.")


func step(scenario, game, _delta: float) -> void:
	var human = scenario._human_player()
	if human == null:
		return
	if human.is_brownout():
		_brownout_ever = true
	if game.battlefield != null:
		for i in SUBSTATIONS.size():
			if _lit[i]:
				continue
			var friendly := false
			var hostile := false
			for u in game.battlefield.nearby_units(SUBSTATIONS[i], 6.5):
				if is_instance_valid(u) and u.hp != null and u.hp > 0.0 and u.movement_speed > 0.0:
					if u.player == human:
						friendly = true
					elif u.player != null and not u.player.is_allied_with(human):
						hostile = true
			if friendly and not hostile:
				_lit[i] = true
				scenario.stage = maxi(scenario.stage, i + 1)
				scenario.announce("Substation %d/3 restored — district grid online!" % (i + 1))
	if _lit[0] and _lit[1] and not _convoy_started:
		_convoy_started = true
		if is_instance_valid(_medical_truck) and _medical_truck.hp > 0.0:
			scenario.issue_move(_medical_truck, SUBSTATIONS[2])
			scenario.announce("Medical convoy rolling toward the eastern clinic!")
	if _lit[0] and _lit[1] and _lit[2]:
		var truck_ok: bool = (not is_instance_valid(_medical_truck)) or (_medical_truck.hp > 0.0 and Vector2(_medical_truck.global_position.x - SUBSTATIONS[2].x, _medical_truck.global_position.z - SUBSTATIONS[2].z).length() <= 10.0)
		if truck_ok:
			if not _brownout_ever:
				scenario.allied_squads.append({"id": "zero_brownout_bonus", "bonus": true})
			scenario.finish_victory("District grid stabilized and medical clinic powered!")


func capture_state(_scenario = null, _game = null, ref: Callable = Callable()) -> Dictionary:
	var t_id: String = str(ref.call(_medical_truck)) if is_instance_valid(_medical_truck) and ref.is_valid() else ""
	return {
		"lit": _lit.duplicate(),
		"brownout": _brownout_ever,
		"convoy": _convoy_started,
		"truck": t_id,
	}


func restore_runtime(scenario, _game, entities: Dictionary = {}) -> void:
	var saved: Dictionary = scenario.saved_module_state
	restore_state(saved)
	_medical_truck = scenario.resolve_unit(
		str(saved.get("truck", "")), entities, saved.has("truck"), "MedicalConvoy_1", scenario._human_player()
	)
	scenario.spawn_black_box_pickup("helix_quiet_streets", Vector3(56.0, 0.0, 124.0))
	for i in SUBSTATIONS.size():
		scenario.add_zone_marker(SUBSTATIONS[i], 5.0, Color(0.25, 0.85, 0.96, 0.75), "Substation %d" % (i + 1))


func restore_state(saved: Dictionary) -> void:
	_lit = saved.get("lit", _lit).duplicate()
	_brownout_ever = bool(saved.get("brownout", _brownout_ever))
	_convoy_started = bool(saved.get("convoy", _convoy_started))
