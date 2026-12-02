extends RefCounted

## Helix 02: Glacier Narrows choke defense and phase flanking.
var _wave_sent := false


func setup(scenario, _game) -> void:
	var human = scenario._human_player()
	if human != null:
		scenario.allied_squads.append({"id": "gate_lancers", "role": "CombatRobot"})


func step(scenario, _game, _delta: float) -> void:
	if not _wave_sent and scenario.phase_timer >= 45.0:
		_wave_sent = true
		scenario.stage = maxi(scenario.stage, 1)
