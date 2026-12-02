extends RefCounted

## Bastion 04: Saltwind Basin river crossing under Helix fire.
var _wave_sent := false


func setup(scenario, _game) -> void:
	var human = scenario._human_player()
	if human != null:
		scenario.allied_squads.append({"id": "ford_vanguard", "role": "Tank"})


func step(scenario, _game, _delta: float) -> void:
	if not _wave_sent and scenario.phase_timer >= 45.0:
		_wave_sent = true
		scenario.stage = maxi(scenario.stage, 1)
