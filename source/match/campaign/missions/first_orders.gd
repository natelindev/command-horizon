extends RefCounted

## Bastion 02: First Orders (RedrockDivideMap)
## Industrial Smelter (+20% Field-Fed) tutorial + central relay capture & wave defense.
const RELAY_POS := Vector3(96.0, 0.0, 80.0)

var _smelter_built := false
var _relay_secured := false
var _hold_seconds: float = 0.0
var _waves_sent: int = 0


func setup(scenario, game) -> void:
	var human = scenario._human_player()
	var enemy = scenario._enemy_player()
	if human != null:
		human.resource_a = maxi(human.resource_a, 140)
		human.resource_b = maxi(human.resource_b, 40)
		scenario.spawn_unit_for(human, "Tank", Vector3(32.0, 0.0, 32.0), "VossRecruitTank_1")
		scenario.spawn_unit_for(human, "Infantry", Vector3(34.0, 0.0, 34.0), "RecruitGuard_1")
		scenario.allied_squads.append({"id": "recruits_guard", "role": "Infantry"})
	if enemy != null:
		for i in 3:
			scenario.spawn_unit_for(enemy, "Infantry", RELAY_POS + Vector3(4.0 + i * 1.8, 0.0, -3.0))
	scenario.spawn_black_box_pickup("first_orders", Vector3(132.0, 0.0, 42.0))
	scenario.add_zone_marker(RELAY_POS, 5.5, Color(0.95, 0.80, 0.35, 0.75), "Central Relay")
	scenario.announce("First Orders: Build an Industrial Smelter near Raw ore and capture the central relay.")


func step(scenario, game, delta: float) -> void:
	var human = scenario._human_player()
	var enemy = scenario._enemy_player()
	if human == null:
		return
	if not _smelter_built and human.has_completed_structure("ForwardRefinery"):
		_smelter_built = true
		scenario.stage = maxi(scenario.stage, 1)
		scenario.allied_squads.append({"id": "smelter_online", "bonus": true})
		scenario.announce("Industrial Smelter online (+20% Field-Fed)! Now secure the central relay.")
	var allies_near := 0
	var enemies_near := 0
	if game.battlefield != null:
		for u in game.battlefield.nearby_units(RELAY_POS, 7.0):
			if is_instance_valid(u) and u.hp != null and u.hp > 0.0 and u.movement_speed > 0.0:
				if u.player == human:
					allies_near += 1
				elif enemy != null and u.player == enemy:
					enemies_near += 1
	if allies_near > 0 and enemies_near == 0:
		if not _relay_secured:
			_relay_secured = true
			scenario.stage = maxi(scenario.stage, 2)
			scenario.announce("Central relay secured! Hold against Helix probes for 45 seconds.")
		_hold_seconds += delta
		if _hold_seconds >= 45.0:
			scenario.finish_victory("Relay telemetry restored and Industrial Smelter proven!")
			return
	var wave_times := [35.0, 70.0, 105.0]
	if _waves_sent < wave_times.size() and scenario.phase_timer >= wave_times[_waves_sent]:
		_waves_sent += 1
		if enemy != null:
			var sz: Vector2 = game.map.size if game.map != null else Vector2(192, 160)
			var entry := Vector3(sz.x * 0.78, 0.0, sz.y * 0.35)
			for i in 3:
				var r := "Tank" if i == 2 else "Infantry"
				var u = scenario.spawn_unit_for(enemy, r, entry + Vector3(i * 2.0, 0.0, 0.0))
				scenario.issue_attack_move(u, RELAY_POS)
			scenario.announce("Helix counterattack wave %d/3 advancing on the central relay!" % _waves_sent)


func capture_state(_scenario = null, _game = null, _ref: Callable = Callable()) -> Dictionary:
	return {"smelter": _smelter_built, "relay": _relay_secured, "hold": _hold_seconds, "waves": _waves_sent}


func restore_runtime(scenario, _game, _entities: Dictionary = {}) -> void:
	restore_state(scenario.saved_module_state)
	scenario.spawn_black_box_pickup("first_orders", Vector3(132.0, 0.0, 42.0))
	scenario.add_zone_marker(RELAY_POS, 5.5, Color(0.95, 0.80, 0.35, 0.75), "Central Relay")


func restore_state(saved: Dictionary) -> void:
	_smelter_built = bool(saved.get("smelter", _smelter_built))
	_relay_secured = bool(saved.get("relay", _relay_secured))
	_hold_seconds = float(saved.get("hold", _hold_seconds))
	_waves_sent = int(saved.get("waves", _waves_sent))
