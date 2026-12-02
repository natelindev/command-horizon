extends RefCounted

## Bastion 06 Finale: Command Horizon — Apex Prism Citadel Behemoth boss.
const BOSS_PATH = "res://source/match/campaign/bosses/ApexPrismCitadel.gd"


func setup(scenario, game) -> void:
	var sz: Vector2 = game.map.size if game.map != null else Vector2(224, 224)
	scenario.spawn_boss(BOSS_PATH, Vector3(sz.x * 0.72, 0.0, sz.y * 0.72))
	var human = scenario._human_player()
	if human != null:
		scenario.allied_squads.append({"id": "bastion_vanguard", "role": "Tank"})


func step(scenario, _game, _delta: float) -> void:
	if is_instance_valid(scenario.active_boss) and scenario.active_boss.active_cooling_count() == 0:
		scenario.stage = maxi(scenario.stage, 1)
