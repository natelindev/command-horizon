extends RefCounted

## Frontier 04: Wren — Causal Choice 2 (frontier_prisoners):
## Choice A (spared prisoners) sends Voss allied tank reinforcements at 6:00 (360s).
## Choice B (no mercy) sends zero Voss tanks.
var _reinforced := false


func setup(scenario, _game) -> void:
	scenario.stage = 0


func step(scenario, _game, _delta: float) -> void:
	if _reinforced or scenario.phase_timer < 360.0:
		return
	_reinforced = true
	var choice: String = str(scenario.applied_choices.get("frontier_prisoners", ""))
	if choice == "A":
		var human = scenario._human_player()
		if human != null:
			scenario.spawn_unit_for(human, "Tank", Vector3(28.0, 0.0, 24.0), "VossTank_1")
			scenario.spawn_unit_for(human, "Tank", Vector3(31.0, 0.0, 24.0), "VossTank_2")
			scenario.allied_squads.append({"id": "voss_reinforcements", "count": 2})
			scenario.stage = maxi(scenario.stage, 1)
