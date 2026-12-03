# gdlint: disable=duplicated-load
extends SceneTree

## Tier 5 Adversarial Regression Tests:
## 1. CastMoveAction with target_unit_id must survive Snapshot v24 capture/restore
##    even when earlier units died (preventing recorder-vs-snapshot unit ID drift).
## 2. CampaignScenario.restore_state must preserve damaged boss_parts (boss HP,
##    shields, cooling stations, subsystems, and train cars) across Behemoth
##    boss scenarios (command_horizon, helix_severance, frontier_the_coalition).
## 3. SnapshotSchema.validate must cleanly reject non-int snapshot_version (e.g. "24")
##    without GDScript type-mismatch errors.

var _errors: Array[String] = []
var _snapshots
var _restorer
var _schema
var _factions
var _protocol
var _campaign_launch


func _check(cond: bool, msg: String) -> void:
	if not cond:
		_errors.append(msg)
		push_error("Tier5AdversarialRegression FAIL: " + msg)


func _initialize() -> void:
	_snapshots = load("res://source/match/saves/MatchSnapshot.gd")
	_restorer = load("res://source/match/saves/MatchRestore.gd")
	_schema = load("res://source/match/saves/SnapshotSchema.gd")
	_factions = load("res://source/match/FactionCatalog.gd")
	_protocol = load("res://source/match/network/NetworkProtocol.gd")
	_campaign_launch = load("res://source/main-menu/CampaignLaunch.gd")
	root.get_node("SaveManager").autosaves_enabled = false
	call_deferred("_run")


func _step_frames(n: int) -> void:
	for _i in n:
		await physics_frame
		await process_frame


func _cleanup_scene() -> void:
	paused = false
	if is_instance_valid(current_scene):
		var prev = current_scene
		current_scene = null
		prev.queue_free()
		await prev.tree_exited
		await _step_frames(2)


func _run() -> void:
	await _test_cast_move_target_unit_id_drift()
	await _test_campaign_behemoth_boss_parts_restore()
	_test_snapshot_schema_non_int_version()
	await _cleanup_scene()

	print("Tier 5 adversarial regression: %d failures" % _errors.size())
	await root.get_node("Globals").quit_game(0 if _errors.is_empty() else 1)


func _test_cast_move_target_unit_id_drift() -> void:
	await _cleanup_scene()
	var map_path := "res://source/match/maps/battlefields/DesertFrontierMap.tscn"
	var settings = load("res://source/data-model/MatchSettings.gd").new()
	settings.skirmish = true
	settings.advanced_start = true
	settings.battlefield_events = false
	settings.map_path = map_path
	var ps_cls = load("res://source/data-model/PlayerSettings.gd")
	var constants = root.get_node("Constants")
	for i in 2:
		var ps = ps_cls.new()
		ps.controller = constants.PlayerType.HUMAN if i == 0 else constants.PlayerType.SIMPLE_CLAIRVOYANT_AI
		ps.faction = "frontier" if i == 0 else "helix"
		ps.spawn_index = i
		ps.team = i
		ps.color = constants.Player.COLORS[i]
		settings.players.append(ps)
	var game = load("res://source/match/Skirmish.tscn").instantiate()
	game.settings = settings
	game.map = load(map_path).instantiate()
	root.add_child(game)
	current_scene = game
	await _step_frames(6)

	var rec = game.get_node_or_null("LocalReplayRecorder")
	for _i in 30:
		if rec != null and rec._started:
			break
		await _step_frames(1)
	_check(rec != null and rec._started, "LocalReplayRecorder failed to start")
	if rec == null or not rec._started:
		return

	var human = game._get_human_player()
	var enemy = game.get_cached_group("players")[1]
	var sacrificial = load(_factions.scene_path("frontier", "Infantry")).instantiate()
	game._setup_and_spawn_unit(sacrificial, Transform3D(Basis(), Vector3(22, 0, 22)), human, false)
	var f_hero = load(_factions.scene_path("frontier", "Hero")).instantiate()
	game._setup_and_spawn_unit(f_hero, Transform3D(Basis(), Vector3(24, 0, 24)), human, false)
	var h_tank = load(_factions.scene_path("helix", "Tank")).instantiate()
	game._setup_and_spawn_unit(h_tank, Transform3D(Basis(), Vector3(62, 0, 62)), enemy, false)
	await _step_frames(2)

	# Kill an earlier unit so recorder network_id diverges from MatchSnapshot sequential unit-N.
	sacrificial.hp = 0.0
	await _step_frames(4)

	var ok: bool = rec.router.apply(0, {
		"kind": "ability",
		"player_id": 0,
		"unit_ids": [rec.id_for(f_hero)],
		"ability_id": "mag_breach_charge",
		"point": _protocol.quantize(h_tank.global_position),
		"target_id": rec.id_for(h_tank),
	})
	_check(ok, "mag_breach_charge ability command failed")
	await _step_frames(2)

	paused = true
	await _step_frames(2)
	var snap = _snapshots.new().capture(game)
	_check(snap != null, "Snapshot capture failed")
	if snap == null:
		return

	var res: Dictionary = await _restorer.new().restore(self, snap)
	_check(res.get("ok", false), "MatchRestore failed: " + str(res.get("error", "")))
	if not res.get("ok", false):
		return

	var g2 = res.game
	var heroes = g2._get_human_player().live_units().filter(func(u): return u.type == "Hero")
	_check(heroes.size() == 1, "Restored Frontier Hero missing")
	if not heroes.is_empty():
		var rh = heroes[0]
		var has_cma: bool = rh.action != null and rh.action.get_script().resource_path.ends_with("CastMoveAction.gd")
		_check(has_cma, "CastMoveAction with target_unit_id dropped on restore due to unit ID drift")
		if has_cma:
			rh.action._resolve_target()
			_check(
				is_instance_valid(rh.action._pursuit_target) and rh.action._pursuit_target.type == "Tank",
				"Restored CastMoveAction _pursuit_target did not resolve to the enemy Tank"
			)


func _test_campaign_behemoth_boss_parts_restore() -> void:
	var tmp_hub := "user://tmp_t5_hub.json"
	var tmp_prog := "user://tmp_t5_prog.json"
	var cases := [
		["command_horizon", 77.0, 1200.0],
		["helix_severance", 111.0, 1800.0],
		["frontier_the_coalition", 123.0, 1650.0],
	]
	for spec in cases:
		var mid: String = spec[0]
		var part_hp: float = spec[1]
		var core_hp: float = spec[2]
		await _cleanup_scene()
		for p in [tmp_hub, tmp_prog]:
			if FileAccess.file_exists(p):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(p))

		var settings = _campaign_launch.settings_for(mid, 1, "", tmp_hub)
		settings.battlefield_events = false
		var game = load("res://source/match/Skirmish.tscn").instantiate()
		game.settings = settings
		game.map = load(settings.map_path).instantiate()
		game.hub_state_path = tmp_hub
		game.progress_path = tmp_prog
		root.add_child(game)
		current_scene = game
		await _step_frames(10)

		var sc = game.campaign_scenario
		_check(sc != null and is_instance_valid(sc.active_boss), "Boss missing for " + mid)
		if sc == null or not is_instance_valid(sc.active_boss):
			continue
		sc.active_boss.shields = 0.0
		sc.active_boss.hp = core_hp
		if mid == "command_horizon":
			sc.active_boss.cooling_stations[0].hp = part_hp
		elif mid == "helix_severance":
			sc.active_boss.subsystems[0].hp = part_hp
		elif mid == "frontier_the_coalition":
			sc.active_boss.cars[0].hp = part_hp
		await _step_frames(2)

		paused = true
		await _step_frames(2)
		var snap = _snapshots.new().capture(game)
		_check(snap != null, "Campaign boss snapshot failed for " + mid)
		if snap == null:
			continue
		var res: Dictionary = await _restorer.new().restore(self, snap)
		_check(res.get("ok", false), "Campaign boss restore failed for " + mid)
		if not res.get("ok", false):
			continue

		var sc2 = res.game.campaign_scenario
		_check(sc2 != null and is_instance_valid(sc2.active_boss), "Restored boss missing for " + mid)
		if sc2 != null and is_instance_valid(sc2.active_boss):
			_check(is_equal_approx(sc2.active_boss.hp, core_hp), "%s boss HP reset on restore: expected %.1f got %.1f" % [mid, core_hp, sc2.active_boss.hp])
			if mid == "command_horizon":
				_check(is_equal_approx(sc2.active_boss.cooling_stations[0].hp, part_hp), "command_horizon CoolingStation HP reset on restore: expected %.1f got %.1f" % [part_hp, sc2.active_boss.cooling_stations[0].hp])
			elif mid == "helix_severance":
				_check(is_equal_approx(sc2.active_boss.subsystems[0].hp, part_hp), "helix_severance ArbiterSubsystem HP reset on restore: expected %.1f got %.1f" % [part_hp, sc2.active_boss.subsystems[0].hp])
			elif mid == "frontier_the_coalition":
				_check(is_equal_approx(sc2.active_boss.cars[0].hp, part_hp), "frontier_the_coalition TrainCar HP reset on restore: expected %.1f got %.1f" % [part_hp, sc2.active_boss.cars[0].hp])

	for p in [tmp_hub, tmp_prog]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


func _test_snapshot_schema_non_int_version() -> void:
	var sch = _schema.new()
	var ok = sch.validate({"snapshot_version": "24"})
	_check(ok is bool and not ok and not sch.error.is_empty(), "String snapshot_version should fail cleanly with bool false and error")
