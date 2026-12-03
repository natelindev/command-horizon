extends RefCounted

## Helix 03: Cinder Ford (FourRiversMap)
## Periodic 12s west-bank artillery red rings + shield-skimmer escort + raid post bonus.
const EAST_START := Vector3(166.0, 0.0, 112.0)
const FORD_TARGET := Vector3(68.0, 0.0, 112.0)
const OBS_POST := Vector3(52.0, 0.0, 82.0)

var _artillery_cd: float = 12.0
var _convoy: Array = []
var _obs_turret: Node = null
var _wave_cd: float = 35.0
var _convoy_ordered := false


func setup(scenario, _game) -> void:
	var human = scenario._human_player()
	var enemy = scenario._enemy_player()
	if human != null:
		for i in 3:
			var t = scenario.spawn_unit_for(human, "SupplyTruck", EAST_START + Vector3(-10.0, 0.0, (i - 1) * 3.5), "DataConvoy_%d" % i)
			if t != null:
				_convoy.append(t)
		scenario.spawn_unit_for(human, "Tank", EAST_START + Vector3(-16.0, 0.0, -4.0), "ShieldSkimmer_1")
		scenario.spawn_unit_for(human, "AdvancedTank", EAST_START + Vector3(-16.0, 0.0, 4.0), "PrismSkimmer_1")
		scenario.allied_squads.append({"id": "helix_crossing", "role": "Tank", "escorts": 2})
	if enemy != null:
		_obs_turret = scenario.spawn_unit_for(enemy, "AntiGroundTurret", OBS_POST, "BastionObsPost")
		for i in 3:
			scenario.spawn_unit_for(enemy, "Infantry", Vector3(84.0, 0.0, 106.0 + i * 3.5))
	scenario.spawn_black_box_pickup("helix_cinder_ford", Vector3(112.0, 0.0, 132.0))
	scenario.add_zone_marker(FORD_TARGET, 6.5, Color(0.25, 0.85, 0.96, 0.75), "West Ramp")
	scenario.announce("Helix 03: Dodge 12s Bastion artillery barrages and escort the data convoy across Cinder Ford!")


func step(scenario, _game, delta: float) -> void:
	var human = scenario._human_player()
	var enemy = scenario._enemy_player()
	if not _convoy_ordered and scenario.phase_timer >= 4.0:
		_convoy_ordered = true
		for i in _convoy.size():
			var t = _convoy[i]
			if is_instance_valid(t) and t.hp > 0.0:
				scenario.issue_move(t, FORD_TARGET + Vector3(0.0, 0.0, (i - 1) * 3.0))
	# Every 12s Bastion artillery ring along the river crossing
	_artillery_cd -= delta
	if _artillery_cd <= 0.0:
		_artillery_cd = 12.0
		var strike_x := lerpf(78.0, 140.0, fmod(scenario.phase_timer * 0.17, 1.0))
		var strike_z := 112.0 + sin(scenario.phase_timer) * 7.0
		scenario.spawn_artillery_strike(Vector3(strike_x, 0.0, strike_z), 6.0, 3.0, 62.0, enemy, Color(1.0, 0.22, 0.14, 0.68))
	if is_instance_valid(_obs_turret) and _obs_turret.hp <= 0.0:
		if scenario.stage < 1:
			scenario.stage = 1
			scenario.allied_squads.append({"id": "obs_post_raided", "bonus": true})
			scenario.announce("Bastion observation post destroyed — bonus tech awarded!")
	_wave_cd -= delta
	if _wave_cd <= 0.0 and enemy != null:
		_wave_cd = 45.0
		var u = scenario.spawn_unit_for(enemy, "Tank", Vector3(54.0, 0.0, 118.0))
		scenario.issue_attack_move(u, Vector3(112.0, 0.0, 112.0))
	var crossed := 0
	var alive := 0
	for t in _convoy:
		if is_instance_valid(t) and not t.is_queued_for_deletion() and t.hp > 0.0:
			alive += 1
			if t.global_position.x <= FORD_TARGET.x + 8.0:
				crossed += 1
	if alive == 0 and scenario.phase_timer > 6.0:
		scenario.finish_defeat("All Helix data trucks were lost at the ford!")
	elif crossed >= 2 or (human != null and scenario.phase_timer >= 220.0 and alive >= 1):
		scenario.stage = maxi(scenario.stage, 2)
		scenario.finish_victory("Helix core convoy breached the Bastion artillery screen!")


func capture_state(scenario = null, _game = null, ref: Callable = Callable()) -> Dictionary:
	var obs_id: String = str(ref.call(_obs_turret)) if is_instance_valid(_obs_turret) and ref.is_valid() else ""
	return {
		"art": _artillery_cd,
		"wave": _wave_cd,
		"ordered": _convoy_ordered,
		"convoy": scenario.encode_units(_convoy, ref) if scenario != null else [],
		"obs": obs_id,
	}


func restore_runtime(scenario, _game, entities: Dictionary = {}) -> void:
	var saved: Dictionary = scenario.saved_module_state
	restore_state(saved)
	_convoy = scenario.resolve_units(
		saved.get("convoy", []), entities, saved.has("convoy"), ["DataConvoy_"], scenario._human_player()
	)
	_obs_turret = scenario.resolve_unit(
		str(saved.get("obs", "")), entities, saved.has("obs"), "BastionObsPost", scenario._enemy_player()
	)
	scenario.spawn_black_box_pickup("helix_cinder_ford", Vector3(112.0, 0.0, 132.0))
	scenario.add_zone_marker(FORD_TARGET, 6.5, Color(0.25, 0.85, 0.96, 0.75), "West Ramp")


func restore_state(saved: Dictionary) -> void:
	_artillery_cd = float(saved.get("art", _artillery_cd))
	_wave_cd = float(saved.get("wave", _wave_cd))
	_convoy_ordered = bool(saved.get("ordered", _convoy_ordered))
