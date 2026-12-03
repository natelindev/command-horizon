extends RefCounted

## Frontier 02: Cinder Ford (FourRiversMap)
## 3-way crossfire sandbar + Crack-Rig introduction + rescue 3 merchant convoys.
## Reacts to Choice 1 (cinder_ford_civilians):
##   A: Heavy Bastion shelling + extra wrecks + enemy garrison
##   B: Rescued civilian militia joins human player!
const SANDBAR := Vector3(112.0, 0.0, 112.0)
const SOUTH_HILL := Vector3(112.0, 0.0, 186.0)
const MERCHANT_SPOTS := [
	Vector3(78.0, 0.0, 122.0),
	Vector3(118.0, 0.0, 94.0),
	Vector3(144.0, 0.0, 126.0),
]

var _rescued: Array = [false, false, false]
var _crossfire_cd: float = 14.0
var _shell_rate: float = 14.0
var _convoys: Array = []


func setup(scenario, _game) -> void:
	var human = scenario._human_player()
	var enemy = scenario._enemy_player()
	var choice: String = str(scenario.applied_choices.get("cinder_ford_civilians", "A"))
	if human != null:
		scenario.spawn_unit_for(human, "CrackRig", Vector3(46.0, 0.0, 148.0), "CaravanCrackRig_1")
		for i in MERCHANT_SPOTS.size():
			var c = scenario.spawn_unit_for(human, "SupplyTruck", MERCHANT_SPOTS[i], "MerchantConvoy_%d" % i)
			if c != null:
				_convoys.append(c)
	if choice == "B":
		_shell_rate = 18.0
		if human != null:
			scenario.spawn_unit_for(human, "Infantry", Vector3(44.0, 0.0, 152.0), "CinderMilitia_1")
			scenario.spawn_unit_for(human, "Infantry", Vector3(47.0, 0.0, 152.0), "CinderMilitia_2")
			scenario.allied_squads.append({"id": "cinder_militia", "branch": "B"})
		scenario.announce("Cinder Ford: Civilian survivors from the ceasefire rally as Frontier militia!")
	else:
		_shell_rate = 9.0
		scenario.spawn_wreck_at(SANDBAR + Vector3(-8.0, 0.0, 4.0), "Tank", "bastion", 50)
		scenario.spawn_wreck_at(SANDBAR + Vector3(8.0, 0.0, -4.0), "AdvancedTank", "helix", 55)
		if enemy != null:
			scenario.spawn_unit_for(enemy, "Tank", Vector3(86.0, 0.0, 86.0), "CinderGarrison_1")
			scenario.spawn_unit_for(enemy, "Tank", Vector3(92.0, 0.0, 86.0), "CinderGarrison_2")
		scenario.allied_squads.append({"id": "cinder_crossfire_hell", "branch": "A"})
		scenario.announce("Cinder Ford: Bastion shelled the ford! Salvage the wrecks under doubled artillery!")
	scenario.spawn_black_box_pickup("frontier_cinder_ford", Vector3(94.0, 0.0, 148.0))
	scenario.add_zone_marker(SOUTH_HILL, 7.0, Color(0.92, 0.58, 0.30, 0.8), "South Retreat")


func step(scenario, game, delta: float) -> void:
	var human = scenario._human_player()
	var enemy = scenario._enemy_player()
	_crossfire_cd -= delta
	if _crossfire_cd <= 0.0:
		_crossfire_cd = _shell_rate
		var strike := SANDBAR + Vector3(sin(scenario.phase_timer * 1.3) * 14.0, 0.0, cos(scenario.phase_timer * 0.9) * 14.0)
		scenario.spawn_artillery_strike(strike, 6.0, 3.0, 55.0, enemy)
	if game.battlefield != null and human != null:
		for i in _convoys.size():
			if _rescued[i] or not is_instance_valid(_convoys[i]) or _convoys[i].hp <= 0.0:
				continue
			for u in game.battlefield.nearby_units(_convoys[i].global_position, 6.0):
				if is_instance_valid(u) and u.player == human and u != _convoys[i] and u.hp > 0.0:
					_rescued[i] = true
					scenario.issue_move(_convoys[i], SOUTH_HILL)
					scenario.stage = maxi(scenario.stage, 1)
					scenario.announce("Merchant convoy %d/3 retreating to the South Hill!" % (_rescued.count(true)))
					break
	var extracted := 0
	for c in _convoys:
		if is_instance_valid(c) and c.hp > 0.0 and Vector2(c.global_position.x - SOUTH_HILL.x, c.global_position.z - SOUTH_HILL.z).length() <= 10.0:
			extracted += 1
	if extracted >= 2 or (scenario.phase_timer >= 180.0 and _rescued.count(true) >= 2):
		scenario.stage = maxi(scenario.stage, 2)
		scenario.finish_victory("Merchant caravans rescued from the Cinder Ford crossfire!")


func capture_state(scenario = null, _game = null, ref: Callable = Callable()) -> Dictionary:
	return {
		"rescued": _rescued.duplicate(),
		"cd": _crossfire_cd,
		"rate": _shell_rate,
		"convoys": scenario.encode_units(_convoys, ref) if scenario != null else [],
	}


func restore_runtime(scenario, _game, entities: Dictionary = {}) -> void:
	var saved: Dictionary = scenario.saved_module_state
	var default_rate: float = 18.0 if str(scenario.applied_choices.get("cinder_ford_civilians", "A")) == "B" else 9.0
	_shell_rate = float(saved.get("rate", default_rate))
	restore_state(saved)
	_convoys = scenario.resolve_units(
		saved.get("convoys", []), entities, saved.has("convoys"), ["MerchantConvoy_"], scenario._human_player()
	)
	scenario.spawn_black_box_pickup("frontier_cinder_ford", Vector3(94.0, 0.0, 148.0))
	scenario.add_zone_marker(SOUTH_HILL, 7.0, Color(0.92, 0.58, 0.30, 0.8), "South Retreat")


func restore_state(saved: Dictionary) -> void:
	_rescued = saved.get("rescued", _rescued).duplicate()
	_crossfire_cd = float(saved.get("cd", _crossfire_cd))
	_shell_rate = float(saved.get("rate", _shell_rate))
