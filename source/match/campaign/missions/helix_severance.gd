extends RefCounted

## Helix 05 Finale: Severance — Hexapod Arbiter Behemoth boss + Choice 3 (helix_arden_or_city).
const BOSS_PATH = "res://source/match/campaign/bosses/HexapodArbiter.gd"


func setup(scenario, game) -> void:
	var sz: Vector2 = game.map.size if game.map != null else Vector2(224, 224)
	scenario.spawn_boss(BOSS_PATH, Vector3(sz.x * 0.72, 0.0, sz.y * 0.72))
	var human = scenario._human_player()
	if human == null:
		return
	var choice: String = str(scenario.applied_choices.get("helix_arden_or_city", "A"))
	if choice == "A":
		scenario.spawn_unit_for(human, "CombatRobot", Vector3(26.0, 0.0, 26.0), "ArdenEscort_1")
		scenario.allied_squads.append({"id": "arden_escort", "branch": "A"})
	else:
		scenario.spawn_unit_for(human, "Drone", Vector3(26.0, 0.0, 26.0), "CityDrone_1")
		scenario.spawn_unit_for(human, "Drone", Vector3(28.0, 0.0, 26.0), "CityDrone_2")
		scenario.allied_squads.append({"id": "city_defense", "branch": "B"})


func step(scenario, _game, _delta: float) -> void:
	if scenario.phase_timer >= 60.0:
		scenario.stage = maxi(scenario.stage, 1)
