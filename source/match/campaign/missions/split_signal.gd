extends RefCounted

## Bastion 03: Split Signal (AlpineRelayMap)
## 90s cycle / 25s blizzard (-40% sight & air grounding) + 3 signal relays + Elias black box.
var _uplink_seconds: float = 0.0
var _waves_sent: int = 0
var _relay_points: Array = []


func setup(scenario, game) -> void:
	var human = scenario._human_player()
	var enemy = scenario._enemy_player()
	_relay_points.clear()
	if game.map != null and "relays" in game.map and not game.map.relays.is_empty():
		for r in game.map.relays:
			_relay_points.append(r.global_position)
	else:
		_relay_points = [Vector3(64.0, 0.0, 74.0), Vector3(126.4, 0.0, 49.6), Vector3(65.6, 0.0, 110.4)]
	if human != null:
		scenario.spawn_unit_for(human, "RocketInfantry", Vector3(26.0, 0.0, 48.0), "SignalTeam_1")
		scenario.spawn_unit_for(human, "CombatRobot", Vector3(28.0, 0.0, 50.0), "SignalWalker_1")
		scenario.allied_squads.append({"id": "signal_team", "role": "RocketInfantry"})
	if enemy != null and not _relay_points.is_empty():
		for pt in _relay_points:
			scenario.spawn_unit_for(enemy, "Infantry", pt + Vector3(3.0, 0.0, 2.0))
	scenario.spawn_black_box_pickup("split_signal", _relay_points[0] + Vector3(4.0, 0.0, -3.0))
	for i in _relay_points.size():
		scenario.add_zone_marker(_relay_points[i], 4.8, Color(0.45, 0.85, 0.95, 0.7), "Relay %d" % (i + 1))
	scenario.announce("Split Signal: Secure 2+ alpine relays amidst 90s/25s blizzards and recover Elias's Black Box.")


func _controlled_count(game, human) -> int:
	if game.map != null and "relays" in game.map and not game.map.relays.is_empty():
		var c := 0
		for r in game.map.relays:
			if is_instance_valid(r) and r.captured_by == human and not r.contested:
				c += 1
		if c > 0:
			return c
	var count := 0
	if game.battlefield != null:
		for pt in _relay_points:
			var friendly := false
			var hostile := false
			for u in game.battlefield.nearby_units(pt, 6.0):
				if is_instance_valid(u) and u.hp != null and u.hp > 0.0 and u.movement_speed > 0.0:
					if u.player == human:
						friendly = true
					elif u.player != null and not u.player.is_allied_with(human):
						hostile = true
			if friendly and not hostile:
				count += 1
	return count


func step(scenario, game, delta: float) -> void:
	var human = scenario._human_player()
	var enemy = scenario._enemy_player()
	if human == null:
		return
	var cycle_t: float = fmod(scenario.phase_timer, 90.0)
	var blizzard: bool = cycle_t >= 65.0
	scenario.set_blizzard_active(blizzard)
	var held: int = _controlled_count(game, human)
	if held >= 2:
		_uplink_seconds += delta
		scenario.stage = maxi(scenario.stage, 1)
	if held >= 3:
		scenario.stage = maxi(scenario.stage, 2)
	if _uplink_seconds >= 150.0:
		scenario.set_blizzard_active(false)
		scenario.finish_victory("Alpine relay uplink complete — Elias's final signal reconstructed!")
		return
	var wave_interval := 40.0
	var next_wave: int = int(scenario.phase_timer / wave_interval)
	if next_wave > _waves_sent and _waves_sent < 5:
		_waves_sent = next_wave
		if enemy != null and not _relay_points.is_empty():
			var target: Vector3 = _relay_points[_waves_sent % _relay_points.size()]
			var entry := Vector3(164.0, 0.0, 32.0 + (_waves_sent % 2) * 84.0)
			for i in 3:
				var r := "Tank" if i == 2 else "Infantry"
				var u = scenario.spawn_unit_for(enemy, r, entry + Vector3(0.0, 0.0, i * 2.2))
				scenario.issue_attack_move(u, target)
			scenario.announce("Helix alpine raid #%d targeting relay network!" % _waves_sent)


func capture_state(_scenario = null, _game = null, _ref: Callable = Callable()) -> Dictionary:
	return {"uplink": _uplink_seconds, "waves": _waves_sent}


func restore_runtime(scenario, game, _entities: Dictionary = {}) -> void:
	restore_state(scenario.saved_module_state)
	_relay_points.clear()
	if game != null and game.map != null and "relays" in game.map and not game.map.relays.is_empty():
		for r in game.map.relays:
			_relay_points.append(r.global_position)
	else:
		_relay_points = [Vector3(64.0, 0.0, 74.0), Vector3(126.4, 0.0, 49.6), Vector3(65.6, 0.0, 110.4)]
	scenario.set_blizzard_active(fmod(scenario.phase_timer, 90.0) >= 65.0)
	if not _relay_points.is_empty():
		scenario.spawn_black_box_pickup("split_signal", _relay_points[0] + Vector3(4.0, 0.0, -3.0))
	for i in _relay_points.size():
		scenario.add_zone_marker(_relay_points[i], 4.8, Color(0.45, 0.85, 0.95, 0.7), "Relay %d" % (i + 1))


func restore_state(saved: Dictionary) -> void:
	_uplink_seconds = float(saved.get("uplink", _uplink_seconds))
	_waves_sent = int(saved.get("waves", _waves_sent))
