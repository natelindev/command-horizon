extends RefCounted

## Frontier 02: Cinder Ford — Causal Choice 1 (cinder_ford_civilians).
func setup(scenario, _game) -> void:
	var human = scenario._human_player()
	var enemy = scenario._enemy_player()
	var choice: String = str(scenario.applied_choices.get("cinder_ford_civilians", "A"))
	if choice == "A":
		if human != null:
			scenario.spawn_unit_for(human, "Infantry", Vector3(26.0, 0.0, 22.0), "CinderMilitia_1")
			scenario.spawn_unit_for(human, "Infantry", Vector3(28.0, 0.0, 22.0), "CinderMilitia_2")
			scenario.allied_squads.append({"id": "cinder_militia", "branch": "A"})
	else:
		if enemy != null:
			scenario.spawn_unit_for(enemy, "Tank", Vector3(68.0, 0.0, 68.0), "CinderGarrison_1")


func step(scenario, _game, _delta: float) -> void:
	if scenario.phase_timer >= 90.0:
		scenario.stage = maxi(scenario.stage, 1)
