extends RefCounted

## Bastion 06 Finale: Command Horizon (FrostboundCrownMap)
## 3 geothermal cooling stations + ApexPrismCitadel Behemoth boss fight.
const BOSS_PATH = "res://source/match/campaign/bosses/ApexPrismCitadel.gd"

var _boss_pos: Vector3 = Vector3(156.0, 0.0, 156.0)
var _sortie_cd: float = 40.0


func setup(scenario, game) -> void:
	var sz: Vector2 = game.map.size if game.map != null else Vector2(224, 224)
	_boss_pos = Vector3(sz.x * 0.72, 0.0, sz.y * 0.72)
	scenario.spawn_boss(BOSS_PATH, _boss_pos)
	var human = scenario._human_player()
	if human != null:
		human.coordination_unlocked = true
		scenario.spawn_unit_for(human, "Tank", Vector3(42.0, 0.0, 42.0), "BastionVanguard_1")
		scenario.spawn_unit_for(human, "AdvancedTank", Vector3(46.0, 0.0, 44.0), "BastionSiege_1")
		scenario.allied_squads.append({"id": "bastion_vanguard", "role": "Tank"})
	scenario.spawn_black_box_pickup("command_horizon", Vector3(84.0, 0.0, 56.0))
	scenario.announce("Command Horizon: Destroy the 3 Cooling Stations, then shatter the Apex Prism Citadel!")


func spawn_restored_boss(scenario, game) -> void:
	var sz: Vector2 = game.map.size if game.map != null else Vector2(224, 224)
	_boss_pos = Vector3(sz.x * 0.72, 0.0, sz.y * 0.72)
	scenario.spawn_boss(BOSS_PATH, _boss_pos)


func step(scenario, _game, delta: float) -> void:
	if is_instance_valid(scenario.active_boss) and scenario.active_boss.active_cooling_count() == 0:
		if scenario.stage < 1:
			scenario.stage = 1
			scenario.announce("All 3 Cooling Stations down — Citadel shield regeneration halted!")
	_sortie_cd -= delta
	if _sortie_cd <= 0.0 and is_instance_valid(scenario.active_boss):
		_sortie_cd = 45.0
		var enemy = scenario._enemy_player()
		if enemy != null and enemy.live_units().size() < 24:
			var u = scenario.spawn_unit_for(enemy, "CombatRobot", _boss_pos + Vector3(-8.0, 0.0, -8.0))
			scenario.issue_attack_move(u, Vector3(44.0, 0.0, 44.0))


func capture_state(_scenario = null, _game = null, _ref: Callable = Callable()) -> Dictionary:
	return {"sortie": _sortie_cd}


func restore_runtime(scenario, game, _entities: Dictionary = {}) -> void:
	var sz: Vector2 = game.map.size if game != null and game.map != null else Vector2(224, 224)
	_boss_pos = Vector3(sz.x * 0.72, 0.0, sz.y * 0.72)
	restore_state(scenario.saved_module_state)
	scenario.spawn_black_box_pickup("command_horizon", Vector3(84.0, 0.0, 56.0))


func restore_state(saved: Dictionary) -> void:
	_sortie_cd = float(saved.get("sortie", _sortie_cd))
