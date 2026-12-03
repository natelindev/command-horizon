extends RefCounted

## Helix 02: The Gate (GlacierNarrowsMap)
## 8-minute (480s) two-front gate defense with Capt. Ren holding north gate + Elias signal.
const NORTH_GATE := Vector3(72.0, 0.0, 44.0)
const SOUTH_GATE := Vector3(116.0, 0.0, 114.0)
const HOLD_TARGET := 480.0

var _waves_sent: int = 0
var _ren_squad: Array = []
var _elias_cue_done := false


func setup(scenario, _game) -> void:
	var human = scenario._human_player()
	if human != null:
		var ren = scenario.spawn_unit_for(human, "CombatRobot", NORTH_GATE, "CaptRen_Lancer")
		if ren != null:
			_ren_squad.append(ren)
		for i in 2:
			var g = scenario.spawn_unit_for(human, "CombatRobot", NORTH_GATE + Vector3(-3.0 + i * 6.0, 0.0, 3.0), "RenGuard_%d" % i)
			if g != null:
				_ren_squad.append(g)
		scenario.spawn_unit_for(human, "AntiGroundTurret", SOUTH_GATE + Vector3(-4.0, 0.0, 0.0), "SouthGateSentry")
		scenario.allied_squads.append({"id": "gate_lancers", "role": "CombatRobot", "commander": "Capt. Ren"})
	scenario.spawn_black_box_pickup("helix_the_gate", Vector3(96.0, 0.0, 28.0))
	scenario.add_zone_marker(NORTH_GATE, 6.0, Color(0.25, 0.85, 0.96, 0.75), "North Gate")
	scenario.add_zone_marker(SOUTH_GATE, 6.0, Color(0.25, 0.85, 0.96, 0.75), "South Gate")
	scenario.announce("The Gate: Hold North & South Meridian Gates with Capt. Ren for 8 minutes!")


func step(scenario, _game, _delta: float) -> void:
	var enemy = scenario._enemy_player()
	var wave_num := int(scenario.phase_timer / 48.0)
	if wave_num > _waves_sent and scenario.phase_timer < HOLD_TARGET:
		_waves_sent = wave_num
		if enemy != null:
			var target := NORTH_GATE if _waves_sent % 2 == 1 else SOUTH_GATE
			var entry := Vector3(156.0, 0.0, 32.0 if _waves_sent % 2 == 1 else 128.0)
			for i in 3:
				var r := "Tank" if i == 2 else "Infantry"
				var u = scenario.spawn_unit_for(enemy, r, entry + Vector3(0.0, 0.0, i * 2.5))
				scenario.issue_attack_move(u, target)
			scenario.announce("Bastion vanguard assault #%d on the %s!" % [_waves_sent, "North Gate" if _waves_sent % 2 == 1 else "South Gate"])
	if not _elias_cue_done and scenario.phase_timer >= 240.0:
		_elias_cue_done = true
		scenario.stage = maxi(scenario.stage, 1)
		scenario.announce("Distress signal from outside the outer gate — Elias is calling through the static!")
	if scenario.phase_timer >= HOLD_TARGET:
		var ren_alive := _ren_squad.filter(func(u): return is_instance_valid(u) and u.hp > 0.0).size()
		if ren_alive >= 2:
			scenario.allied_squads.append({"id": "ren_escort_intact", "bonus": true})
		scenario.stage = maxi(scenario.stage, 2)
		scenario.finish_victory("Meridian Gates sealed — lockdown protocol complete!")


func capture_state(scenario = null, _game = null, ref: Callable = Callable()) -> Dictionary:
	return {
		"waves": _waves_sent,
		"elias": _elias_cue_done,
		"ren_squad": scenario.encode_units(_ren_squad, ref) if scenario != null else [],
	}


func restore_runtime(scenario, _game, entities: Dictionary = {}) -> void:
	var saved: Dictionary = scenario.saved_module_state
	restore_state(saved)
	_ren_squad = scenario.resolve_units(
		saved.get("ren_squad", []), entities, saved.has("ren_squad"), ["CaptRen_Lancer", "RenGuard_"], scenario._human_player()
	)
	scenario.spawn_black_box_pickup("helix_the_gate", Vector3(96.0, 0.0, 28.0))
	scenario.add_zone_marker(NORTH_GATE, 6.0, Color(0.25, 0.85, 0.96, 0.75), "North Gate")
	scenario.add_zone_marker(SOUTH_GATE, 6.0, Color(0.25, 0.85, 0.96, 0.75), "South Gate")


func restore_state(saved: Dictionary) -> void:
	_waves_sent = int(saved.get("waves", _waves_sent))
	_elias_cue_done = bool(saved.get("elias", _elias_cue_done))
