extends RefCounted

## Frontier 01: Drainage (SunkenExchangeMap)
## Stealth canyon pipe network + Wren repair truck + field-assemble Outriders from 5 wrecks + refugee escort.
const EXIT_POS := Vector3(182.0, 0.0, 182.0)
const WRECK_SPOTS := [
	Vector3(56.0, 0.0, 64.0),
	Vector3(82.0, 0.0, 92.0),
	Vector3(110.0, 0.0, 112.0),
	Vector3(138.0, 0.0, 136.0),
	Vector3(156.0, 0.0, 156.0),
]

var _wren: Node = null
var _refugees: Array = []
var _wrecks_assembled: Array = [false, false, false, false, false]
var _patrol_cd: float = 42.0


func setup(scenario, _game) -> void:
	scenario.no_base_mission = true
	var human = scenario._human_player()
	var enemy = scenario._enemy_player()
	if human != null:
		_wren = scenario.spawn_unit_for(human, "RepairRobot", Vector3(32.0, 0.0, 32.0), "Wren_RepairTruck")
		scenario.spawn_unit_for(human, "Tank", Vector3(36.0, 0.0, 34.0), "OutriderLead_1")
		for i in 2:
			var r = scenario.spawn_unit_for(human, "SupplyTruck", Vector3(28.0 + i * 3.0, 0.0, 36.0), "RefugeeWagon_%d" % i)
			if r != null:
				_refugees.append(r)
		scenario.allied_squads.append({"id": "drainage_raiders", "role": "Tank", "engineer": "Wren"})
	for i in WRECK_SPOTS.size():
		scenario.spawn_wreck_at(WRECK_SPOTS[i], "Tank", "helix", 40)
	if enemy != null:
		for i in 3:
			scenario.spawn_unit_for(enemy, "Drone", Vector3(76.0 + i * 28.0, 0.0, 88.0 + i * 24.0), "Searchlight_%d" % i)
			scenario.spawn_unit_for(enemy, "Infantry", Vector3(92.0 + i * 26.0, 0.0, 102.0 + i * 22.0))
	scenario.spawn_black_box_pickup("frontier_drainage", Vector3(124.0, 0.0, 62.0))
	scenario.add_zone_marker(EXIT_POS, 6.5, Color(0.92, 0.58, 0.30, 0.8), "Tunnel Exit")
	scenario.announce("Drainage: Scavenge 5 wrecks with Wren to assemble Outriders and escort refugees out!")


func step(scenario, game, delta: float) -> void:
	var human = scenario._human_player()
	var enemy = scenario._enemy_player()
	if human == null:
		return
	if is_instance_valid(_wren) and _wren.hp <= 0.0:
		scenario.finish_defeat("Wren's repair truck was destroyed!")
		return
	# Field-assemble an Outrider when human units / Wren reach each wreck spot
	if game.battlefield != null:
		for i in WRECK_SPOTS.size():
			if _wrecks_assembled[i]:
				continue
			for u in game.battlefield.nearby_units(WRECK_SPOTS[i], 5.0):
				if is_instance_valid(u) and u.player == human and u.hp != null and u.hp > 0.0:
					_wrecks_assembled[i] = true
					scenario.stage = maxi(scenario.stage, 1)
					scenario.spawn_unit_for(human, "Tank", WRECK_SPOTS[i] + Vector3(2.0, 0.0, 0.0), "FieldOutrider_%d" % i)
					scenario.announce("Wreck %d/5 field-assembled into an Outrider!" % (i + 1))
					break
	if _wrecks_assembled.all(func(x): return x) and scenario.stage < 2:
		scenario.stage = 2
		scenario.allied_squads.append({"id": "all_wrecks_assembled", "bonus": true})
	_patrol_cd -= delta
	if _patrol_cd <= 0.0 and enemy != null:
		_patrol_cd = 45.0
		var u = scenario.spawn_unit_for(enemy, "Infantry", Vector3(168.0, 0.0, 140.0))
		scenario.issue_attack_move(u, EXIT_POS)
	var arrived := 0
	for r in _refugees:
		if is_instance_valid(r) and r.hp > 0.0:
			if Vector2(r.global_position.x - EXIT_POS.x, r.global_position.z - EXIT_POS.z).length() <= 9.0:
				arrived += 1
	if arrived >= 1 and is_instance_valid(_wren) and Vector2(_wren.global_position.x - EXIT_POS.x, _wren.global_position.z - EXIT_POS.z).length() <= 12.0:
		scenario.finish_victory("Wren and the Meridian refugees escaped the drainage tunnels!")


func capture_state(scenario = null, _game = null, ref: Callable = Callable()) -> Dictionary:
	var wren_id: String = str(ref.call(_wren)) if is_instance_valid(_wren) and ref.is_valid() else ""
	return {
		"wrecks": _wrecks_assembled.duplicate(),
		"patrol": _patrol_cd,
		"wren": wren_id,
		"refugees": scenario.encode_units(_refugees, ref) if scenario != null else [],
	}


func restore_runtime(scenario, _game, entities: Dictionary = {}) -> void:
	scenario.no_base_mission = true
	var saved: Dictionary = scenario.saved_module_state
	restore_state(saved)
	var human = scenario._human_player()
	_wren = scenario.resolve_unit(
		str(saved.get("wren", "")), entities, saved.has("wren"), "Wren_RepairTruck", human
	)
	_refugees = scenario.resolve_units(
		saved.get("refugees", []), entities, saved.has("refugees"), ["RefugeeWagon_"], human
	)
	scenario.spawn_black_box_pickup("frontier_drainage", Vector3(124.0, 0.0, 62.0))
	scenario.add_zone_marker(EXIT_POS, 6.5, Color(0.92, 0.58, 0.30, 0.8), "Tunnel Exit")


func restore_state(saved: Dictionary) -> void:
	_wrecks_assembled = saved.get("wrecks", _wrecks_assembled).duplicate()
	_patrol_cd = float(saved.get("patrol", _patrol_cd))
