extends RefCounted

## Helix 05 Finale: Severance (CinderRingMap)
## HexapodArbiter Behemoth boss + Choice 3 (helix_arden_or_city):
## Choice A: City power spared first -> Capt. Ren defects to allied squad with Phase Lancers.
## Choice B: Direct push on Arden -> Harmonic orbital strikes assist player, Ren's guard opposes.
const BOSS_PATH = "res://source/match/campaign/bosses/HexapodArbiter.gd"

var _boss_pos: Vector3 = Vector3(156.0, 0.0, 156.0)
var _strike_cd: float = 28.0


func setup(scenario, game) -> void:
	var sz: Vector2 = game.map.size if game.map != null else Vector2(224, 224)
	_boss_pos = Vector3(sz.x * 0.70, 0.0, sz.y * 0.70)
	scenario.spawn_boss(BOSS_PATH, _boss_pos)
	var human = scenario._human_player()
	var enemy = scenario._enemy_player()
	if human == null:
		return
	var choice: String = str(scenario.applied_choices.get("helix_arden_or_city", "A"))
	if choice == "A":
		scenario.spawn_unit_for(human, "CombatRobot", Vector3(36.0, 0.0, 36.0), "Ren_Defector_1")
		scenario.spawn_unit_for(human, "CombatRobot", Vector3(39.0, 0.0, 36.0), "Ren_Defector_2")
		scenario.allied_squads.append({"id": "ren_defection", "branch": "A", "commander": "Capt. Ren"})
		scenario.announce("Severance: City power grid spared — Capt. Ren defects with his Phase Lancers!")
	else:
		scenario.spawn_unit_for(human, "Drone", Vector3(36.0, 0.0, 36.0), "OverclockSpotter_1")
		scenario.allied_squads.append({"id": "harmonic_overclock", "branch": "B"})
		if enemy != null:
			scenario.spawn_unit_for(enemy, "CombatRobot", _boss_pos + Vector3(-10.0, 0.0, -10.0), "RenElite_1")
			scenario.spawn_unit_for(enemy, "CombatRobot", _boss_pos + Vector3(-10.0, 0.0, -6.0), "RenElite_2")
		scenario.announce("Severance: Direct assault on Arden — Harmonic artillery online, Ren's elite guard engages!")
	scenario.spawn_black_box_pickup("helix_severance", Vector3(68.0, 0.0, 156.0))


func spawn_restored_boss(scenario, game) -> void:
	var sz: Vector2 = game.map.size if game.map != null else Vector2(224, 224)
	_boss_pos = Vector3(sz.x * 0.70, 0.0, sz.y * 0.70)
	scenario.spawn_boss(BOSS_PATH, _boss_pos)


func step(scenario, _game, delta: float) -> void:
	if scenario.phase_timer >= 60.0:
		scenario.stage = maxi(scenario.stage, 1)
	if str(scenario.applied_choices.get("helix_arden_or_city", "A")) == "B":
		_strike_cd -= delta
		if _strike_cd <= 0.0 and is_instance_valid(scenario.active_boss):
			_strike_cd = 30.0
			scenario.spawn_artillery_strike(
				scenario.active_boss.global_position,
				7.0,
				2.5,
				85.0,
				scenario._human_player(),
				Color(0.25, 0.90, 1.0, 0.7)
			)


func capture_state(_scenario = null, _game = null, _ref: Callable = Callable()) -> Dictionary:
	return {"strike": _strike_cd}


func restore_runtime(scenario, game, _entities: Dictionary = {}) -> void:
	var sz: Vector2 = game.map.size if game != null and game.map != null else Vector2(224, 224)
	_boss_pos = Vector3(sz.x * 0.70, 0.0, sz.y * 0.70)
	restore_state(scenario.saved_module_state)
	scenario.spawn_black_box_pickup("helix_severance", Vector3(68.0, 0.0, 156.0))


func restore_state(saved: Dictionary) -> void:
	_strike_cd = float(saved.get("strike", _strike_cd))
