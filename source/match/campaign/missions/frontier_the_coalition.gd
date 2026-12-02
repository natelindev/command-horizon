extends RefCounted

## Frontier 05 Finale: The Coalition — Iron Anvil War-Train Behemoth boss on rails.
const BOSS_PATH = "res://source/match/campaign/bosses/IronAnvilWarTrain.gd"


func setup(scenario, game) -> void:
	var sz: Vector2 = game.map.size if game.map != null else Vector2(224, 224)
	scenario.spawn_boss(BOSS_PATH, Vector3(sz.x * 0.5, 0.0, sz.y * 0.5))
	scenario.allied_squads.append({"id": "coalition_raiders", "role": "Tank"})


func step(scenario, _game, _delta: float) -> void:
	if scenario.phase_timer >= 60.0:
		scenario.stage = maxi(scenario.stage, 1)
