extends RefCounted

## Frontier 05 Finale: The Coalition (RailspireJunctionMap)
## Rail switchyard track points + mine canyon ambush + IronAnvilWarTrain Behemoth boss.
const BOSS_PATH = "res://source/match/campaign/bosses/IronAnvilWarTrain.gd"
const SWITCH_POINTS := [
	Vector3(85.0, 0.0, 40.0),
	Vector3(139.0, 0.0, 184.0),
]

var _boss_pos: Vector3 = Vector3(112.0, 0.0, 112.0)
var _switches_flipped: Array = [false, false]
var _mine_sprung := false


func setup(scenario, game) -> void:
	var sz: Vector2 = game.map.size if game.map != null else Vector2(224, 224)
	_boss_pos = Vector3(sz.x * 0.5, 0.0, sz.y * 0.5)
	scenario.spawn_boss(BOSS_PATH, _boss_pos)
	var human = scenario._human_player()
	if human != null:
		scenario.spawn_unit_for(human, "Tank", Vector3(36.0, 0.0, 36.0), "CoalitionRaider_1")
		scenario.spawn_unit_for(human, "CombatRobot", Vector3(40.0, 0.0, 36.0), "CoalitionDemo_1")
		scenario.allied_squads.append({"id": "coalition_raiders", "role": "Tank"})
	for i in SWITCH_POINTS.size():
		scenario.add_zone_marker(SWITCH_POINTS[i], 5.5, Color(0.95, 0.62, 0.25, 0.8), "Rail Switch %d" % (i + 1))
	scenario.spawn_black_box_pickup("frontier_the_coalition", Vector3(64.0, 0.0, 152.0))
	scenario.announce("The Coalition: Capture rail switches to divert the Iron Anvil War-Train into the mine canyon!")


func spawn_restored_boss(scenario, game) -> void:
	var sz: Vector2 = game.map.size if game.map != null else Vector2(224, 224)
	_boss_pos = Vector3(sz.x * 0.5, 0.0, sz.y * 0.5)
	scenario.spawn_boss(BOSS_PATH, _boss_pos)


func step(scenario, game, _delta: float) -> void:
	var human = scenario._human_player()
	if human != null and game.battlefield != null:
		for i in SWITCH_POINTS.size():
			if _switches_flipped[i]:
				continue
			for u in game.battlefield.nearby_units(SWITCH_POINTS[i], 6.0):
				if is_instance_valid(u) and u.player == human and u.hp != null and u.hp > 0.0:
					_switches_flipped[i] = true
					scenario.stage = maxi(scenario.stage, 1)
					scenario.announce("Rail Switch %d flipped!" % (i + 1))
					break
	if not _mine_sprung and _switches_flipped[0] and _switches_flipped[1]:
		_mine_sprung = true
		scenario.stage = maxi(scenario.stage, 2)
		if is_instance_valid(scenario.active_boss) and scenario.active_boss.has_method("divert_to_mine_canyon"):
			scenario.active_boss.divert_to_mine_canyon()
			scenario.announce("War-Train diverted into the mine canyon — massive hull breach!")


func capture_state(_scenario = null, _game = null, _ref: Callable = Callable()) -> Dictionary:
	return {"switches": _switches_flipped.duplicate(), "mine": _mine_sprung}


func restore_runtime(scenario, game, _entities: Dictionary = {}) -> void:
	var sz: Vector2 = game.map.size if game != null and game.map != null else Vector2(224, 224)
	_boss_pos = Vector3(sz.x * 0.5, 0.0, sz.y * 0.5)
	restore_state(scenario.saved_module_state)
	for i in SWITCH_POINTS.size():
		scenario.add_zone_marker(SWITCH_POINTS[i], 5.5, Color(0.95, 0.62, 0.25, 0.8), "Rail Switch %d" % (i + 1))
	scenario.spawn_black_box_pickup("frontier_the_coalition", Vector3(64.0, 0.0, 152.0))


func restore_state(saved: Dictionary) -> void:
	_switches_flipped = saved.get("switches", _switches_flipped).duplicate()
	_mine_sprung = bool(saved.get("mine", _mine_sprung))
