extends RefCounted

## Bastion 04: Cinder Ford (FourRiversMap)
## 3 super-heavy howitzers + Helix river convoy intercept + 5:00 Choice 1 (cinder_ford_civilians).
const FORD_CROSSING := Vector3(79.8, 0.0, 109.3)
const CENTER_POOL := Vector3(112.0, 0.0, 112.0)

var _howitzers: Array = []
var _shell_cd: float = 16.0
var _convoy_wave: int = 0
var _choice_triggered := false
var _convoys_stopped: int = 0


func setup(scenario, _game) -> void:
	var human = scenario._human_player()
	var enemy = scenario._enemy_player()
	if human != null:
		for i in 3:
			var h = scenario.spawn_unit_for(human, "AdvancedTank", Vector3(44.0, 0.0, 88.0 + i * 10.0), "HeavyHowitzer_%d" % i)
			if h != null:
				_howitzers.append(h)
		scenario.spawn_unit_for(human, "Tank", Vector3(52.0, 0.0, 104.0), "FordVanguard_1")
		scenario.allied_squads.append({"id": "ford_vanguard", "role": "Tank", "howitzers": 3})
	if enemy != null:
		for i in 3:
			scenario.spawn_unit_for(enemy, "AntiAirVehicle", Vector3(148.0, 0.0, 108.0 + i * 3.0), "HelixAAACmd_%d" % i)
	scenario.spawn_black_box_pickup("bastion_cinder_ford", Vector3(142.0, 0.0, 82.0))
	scenario.add_zone_marker(FORD_CROSSING, 7.0, Color(0.95, 0.55, 0.25, 0.75), "Cinder Ford")
	scenario.announce("Bastion 04: Use your 3 howitzers to halt the Helix convoy at Cinder Ford!")


func step(scenario, _game, delta: float) -> void:
	var human = scenario._human_player()
	var enemy = scenario._enemy_player()
	# Howitzer artillery support barrages onto crossing while at least 1 howitzer lives
	var live_how := _howitzers.filter(func(h): return is_instance_valid(h) and not h.is_queued_for_deletion() and h.hp > 0.0)
	_shell_cd -= delta
	if _shell_cd <= 0.0 and not live_how.is_empty():
		_shell_cd = 18.0
		var target := FORD_CROSSING + Vector3(randf_range(-6.0, 6.0), 0.0, randf_range(-6.0, 6.0))
		scenario.spawn_artillery_strike(target, 6.5, 3.0, 75.0, human, Color(1.0, 0.58, 0.18, 0.65))
	# Helix river convoy waves
	var wave_times := [25.0, 75.0, 130.0]
	if _convoy_wave < wave_times.size() and scenario.phase_timer >= wave_times[_convoy_wave]:
		_convoy_wave += 1
		scenario.stage = maxi(scenario.stage, 1)
		if enemy != null:
			var origin := Vector3(166.0, 0.0, 112.0)
			for i in 3:
				var role := "Tank" if i < 2 else "CombatRobot"
				var u = scenario.spawn_unit_for(enemy, role, origin + Vector3(0.0, 0.0, (i - 1) * 3.2))
				scenario.issue_attack_move(u, FORD_CROSSING)
			_convoys_stopped += 1
			scenario.announce("Helix river convoy wave %d/3 crossing Cinder Ford!" % _convoy_wave)
	# 5:00 (300s) Moral Choice 1: cinder_ford_civilians
	if not _choice_triggered and scenario.phase_timer >= 300.0:
		_choice_triggered = true
		scenario.stage = maxi(scenario.stage, 2)
		scenario.present_moral_choice(
			"cinder_ford_civilians",
			"Civilian Frontier wagons spotted in the Helix convoy smoke! Order:",
			"[A] Shell the crossing anyway",
			"[B] Hold fire & let civilians clear",
			func(branch):
				if branch == "B":
					scenario.announce("Ceasefire ordered — Conscience Medal path unlocked!")
					if enemy != null:
						for i in 2:
							var fl = scenario.spawn_unit_for(enemy, "CombatRobot", Vector3(132.0, 0.0, 96.0 + i * 4.0))
							scenario.issue_attack_move(fl, Vector3(54.0, 0.0, 104.0))
				else:
					scenario.announce("Full barrage on Cinder Ford — Helix crossing shattered!")
		)
	if scenario.phase_timer >= 340.0 and _convoy_wave >= 3:
		scenario.finish_victory("Helix Cinder Ford crossing denied!")


func capture_state(scenario = null, _game = null, ref: Callable = Callable()) -> Dictionary:
	return {
		"wave": _convoy_wave,
		"choice": _choice_triggered,
		"stopped": _convoys_stopped,
		"shell_cd": _shell_cd,
		"howitzers": scenario.encode_units(_howitzers, ref) if scenario != null else [],
	}


func restore_runtime(scenario, _game, entities: Dictionary = {}) -> void:
	var saved: Dictionary = scenario.saved_module_state
	restore_state(saved)
	_howitzers = scenario.resolve_units(
		saved.get("howitzers", []), entities, saved.has("howitzers"), ["HeavyHowitzer_"], scenario._human_player()
	)
	scenario.spawn_black_box_pickup("bastion_cinder_ford", Vector3(142.0, 0.0, 82.0))
	scenario.add_zone_marker(FORD_CROSSING, 7.0, Color(0.95, 0.55, 0.25, 0.75), "Cinder Ford")


func restore_state(saved: Dictionary) -> void:
	_convoy_wave = int(saved.get("wave", _convoy_wave))
	_choice_triggered = bool(saved.get("choice", _choice_triggered))
	_convoys_stopped = int(saved.get("stopped", _convoys_stopped))
	_shell_cd = float(saved.get("shell_cd", _shell_cd))
