# gdlint: disable=max-file-lines,duplicated-load
extends SceneTree

var errors = []
var _gate
var _factions
var _replay_cls
var _protocol_cls
var _match_settings_cls
var _player_settings_cls
var _skirmish_scene
var _refining_panel_cls
var _market_panel_cls
var _orders_cls
var _verifier_cls


class RuntimeErrorLog:
	extends Logger
	var messages = []
	var mutex = Mutex.new()

	func _log_error(_function, file, _line, code, rationale, _notify, _type, _backtraces):
		mutex.lock()
		messages.append(file + ": " + code + " " + rationale)
		mutex.unlock()


func _initialize():
	call_deferred("_run")


func _run():
	var logger = RuntimeErrorLog.new()
	OS.add_logger(logger)
	root.get_node("SaveManager").autosaves_enabled = false
	_gate = load("res://source/match/network/NetworkGate.gd")
	_factions = load("res://source/match/FactionCatalog.gd")
	_replay_cls = load("res://source/match/network/ReplayFile.gd")
	_protocol_cls = load("res://source/match/network/NetworkProtocol.gd")
	_match_settings_cls = load("res://source/data-model/MatchSettings.gd")
	_player_settings_cls = load("res://source/data-model/PlayerSettings.gd")
	_skirmish_scene = load("res://source/match/Skirmish.tscn")
	_refining_panel_cls = load("res://source/match/hud/RefiningPanel.gd")
	_market_panel_cls = load("res://source/match/hud/MarketPanel.gd")
	_orders_cls = load("res://source/match/orders/ManualOrders.gd")
	_verifier_cls = load("res://source/match/network/ReplayVerifier.gd")
	var created_replays = []
	_verify_protocol_validation()
	_verify_static_muzzle_offsets()
	await _verify_ui_fallback_denial()
	var r1 = await _run_frontier_skirmish()
	if not r1.is_empty():
		created_replays.append(r1)
		await _verify_truncated_and_corrupt_footer_rejected(r1)
	paused = false
	var r2 = await _run_helix_skirmish()
	if not r2.is_empty():
		created_replays.append(r2)
	paused = false
	var r3 = await _verify_rejected_order_no_mutation()
	if not r3.is_empty():
		created_replays.append(r3)
	paused = false
	var r4 = await _verify_mixed_movement_parity()
	if not r4.is_empty():
		created_replays.append(r4)
	paused = false
	var r5 = await _verify_frontier_air_contracts_parity()
	if not r5.is_empty():
		created_replays.append(r5)
	paused = false
	for combat_faction in ["bastion", "helix", "frontier"]:
		var rc = await _verify_combat_muzzle_parity(combat_faction)
		if not rc.is_empty():
			created_replays.append(rc)
		paused = false
	var r6 = await _verify_rally_and_cancel_denial()
	if not r6.is_empty():
		created_replays.append(r6)
	paused = false
	for rr in await _verify_restore_replay_parity():
		if not rr.is_empty():
			created_replays.append(rr)
		paused = false
	for r7 in await _verify_ability_missing_id_and_rvo_t0():
		if not r7.is_empty():
			created_replays.append(r7)
	paused = false
	for rd in await _verify_repeated_seed_and_rebake_determinism():
		if not rd.is_empty():
			created_replays.append(rd)
		paused = false
	var r8 = await _verify_battlefield_wear_gt32_parity()
	if not r8.is_empty():
		created_replays.append(r8)
	paused = false
	for rrvo in await _verify_rvo_884099_parity():
		if not rrvo.is_empty():
			created_replays.append(rrvo)
		paused = false
	for rcmd in await _verify_commander_airdrop_ids_parity():
		if not rcmd.is_empty():
			created_replays.append(rcmd)
		paused = false
	for ria in await _verify_intercept_action_parity():
		if not ria.is_empty():
			created_replays.append(ria)
		paused = false
	for rmerc in await _verify_frontier_mercenary_ai_parity():
		if not rmerc.is_empty():
			created_replays.append(rmerc)
		paused = false
	for rmixed in await _verify_mixed_mercenary_ai_parity():
		if not rmixed.is_empty():
			created_replays.append(rmixed)
		paused = false
	for rpause in await _verify_tactical_pause_order_parity():
		if not rpause.is_empty():
			created_replays.append(rpause)
		paused = false
	for rcomb in await _verify_2v2_surrender_and_combined_actions_parity():
		if not rcomb.is_empty():
			created_replays.append(rcomb)
		paused = false
	for rpaused in await _verify_paused_end_and_2v2_paused_surrender_parity():
		if not rpaused.is_empty():
			created_replays.append(rpaused)
		paused = false
	await _verify_recorder_abort_on_builder_error(logger)
	paused = false
	await _verify_prune_and_replays_ui(created_replays)
	for path in created_replays:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	OS.remove_logger(logger)
	errors.append_array(logger.messages)
	for msg in errors:
		push_error(msg)
	print("Single-player replay hash: %d failures" % errors.size())
	await root.get_node("Globals").quit_game(0 if errors.is_empty() else 1)


func _start_skirmish(
	faction: String,
	opponent: String,
	match_seed: int,
	pre_start: Callable = Callable(),
	opponent_difficulty: int = 1
):
	var settings = _match_settings_cls.new()
	settings.skirmish = true
	settings.advanced_start = true
	settings.map_path = "res://source/match/maps/PlainAndSimple.tscn"
	settings.visibility = settings.Visibility.FULL
	settings.starting_resources_multiplier = 4
	settings.match_seed = match_seed
	var constants = root.get_node("Constants")
	for i in 2:
		var side = _player_settings_cls.new()
		side.controller = (
			constants.PlayerType.HUMAN if i == 0 else constants.PlayerType.SIMPLE_CLAIRVOYANT_AI
		)
		side.faction = faction if i == 0 else opponent
		side.difficulty = opponent_difficulty
		side.color = constants.Player.COLORS[i]
		settings.players.append(side)
	var game = _skirmish_scene.instantiate()
	game.settings = settings
	game.map = load(settings.map_path).instantiate()
	root.add_child(game)
	current_scene = game
	if pre_start.is_valid():
		pre_start.call(game)
	var cam = game.get_node_or_null("IsometricCamera3D")
	if cam != null:
		cam.set_physics_process(false)
	var recorder = game.get_meta("replay_recorder", null)
	_check(recorder != null, faction + ": Match did not attach LocalReplayRecorder")
	if recorder == null:
		return {"game": game, "recorder": null}
	for _i in 180:
		if recorder._started:
			break
		await physics_frame
	_check(recorder._started, faction + ": LocalReplayRecorder did not start")
	return {"game": game, "recorder": recorder}


func _unit_of(player, role: String):
	for u in player.live_units():
		if u.type == role:
			return u
	return null


func _run_frontier_skirmish() -> String:
	var started = await _start_skirmish("frontier", "bastion", 771001)
	var game = started.game
	var recorder = started.recorder
	if recorder == null:
		current_scene = null
		game.queue_free()
		await _frames(4)
		return ""
	var human = game._get_human_player()
	var hq = _unit_of(human, "CommandCenter")
	var tanks = human.live_units().filter(func(u): return u.type == "Tank")
	var tank = tanks[0] if not tanks.is_empty() else null
	_check(hq != null and tanks.size() >= 2, "frontier: Missing CommandCenter or 2 starting Tanks")
	if tanks.size() >= 2:
		var dir = -1.0 if hq.global_position.z > game.map.size.y / 2.0 else 1.0
		_check(
			tanks[0].manual_orders.submit(
				_orders_cls.point_order(
					"move", tanks[0].global_position + Vector3(6.0, 0.0, 6.0 * dir)
				)
			),
			"frontier: tank 0 simultaneous move failed"
		)
		_check(
			tanks[1].manual_orders.submit(
				_orders_cls.point_order(
					"move", tanks[1].global_position + Vector3(-6.0, 0.0, 6.0 * dir)
				)
			),
			"frontier: tank 1 simultaneous move failed"
		)
		await _frames(20)
		tanks[0].issue_manual_order(null)
		_check(
			(
				tanks[0].manual_orders.current.is_empty()
				and not tanks[0].get_node("Movement")._has_destination
			),
			"frontier: offline stop order did not halt Tank movement"
		)
	if hq != null:
		var job = hq.production_queue.produce(load(_factions.scene_path("frontier", "CrackRig")))
		_check(job != null and not job is Dictionary, "frontier: produce did not return element")
	for _i in 500:
		if _unit_of(human, "CrackRig") != null:
			break
		await physics_frame
	var rig = _unit_of(human, "CrackRig")
	_check(rig != null, "frontier: CrackRig did not spawn")
	if rig != null:
		var panel = _refining_panel_cls.new()
		panel.unit = rig
		var deployed = _gate.intercept(
			rig, {"kind": "refiner_config", "unit_ids": [_gate.id_for(rig)], "op": "deploy"}
		)
		_check(deployed, "frontier: refiner_config deploy failed")
		panel.free()
	var fence_ok = _gate.intercept(human, {"kind": "black_market_fence"})
	_check(fence_ok, "frontier: black_market_fence failed")
	if tank != null:
		_check(tank.abilities.trigger("smoke_screen"), "frontier: smoke_screen failed")
	await _frames(30)
	_check(_gate.intercept(human, {"kind": "surrender"}), "frontier: surrender failed")
	for _i in 30:
		if recorder._finished:
			break
		await physics_frame
	_check(recorder._finished, "frontier: recorder did not finish on surrender")
	var replay_path = recorder.recording_path
	var final_live_hash = recorder.last_hash
	current_scene = null
	game.queue_free()
	await _frames(5)
	paused = false
	_check(
		replay_path.begins_with("user://replays/latest/"),
		"frontier: replay not in user://replays/latest/"
	)
	await _verify_replay(
		replay_path,
		final_live_hash,
		["order", "produce", "refiner_config", "black_market_fence", "ability", "surrender"],
		"frontier"
	)
	return replay_path


func _run_helix_skirmish() -> String:
	var spawn_condenser = func(g):
		var h = g._get_human_player()
		var center = _unit_of(h, "CommandCenter")
		if center != null:
			var gen = load(_factions.scene_path("helix", "PowerPlant")).instantiate()
			var gen_pos = center.global_position + Vector3(-11.0, 0.0, 0.0)
			gen_pos.y = g.map.height_at(Vector2(gen_pos.x, gen_pos.z))
			g._setup_and_spawn_unit(gen, Transform3D(Basis(), gen_pos), h, false)
			var condenser = load(_factions.scene_path("helix", "PhaseCondenser")).instantiate()
			var pos = center.global_position + Vector3(11.0, 0.0, 0.0)
			pos.y = g.map.height_at(Vector2(pos.x, pos.z))
			g._setup_and_spawn_unit(condenser, Transform3D(Basis(), pos), h, false)
	var started = await _start_skirmish("helix", "bastion", 771002, spawn_condenser)
	var game = started.game
	var recorder = started.recorder
	if recorder == null:
		current_scene = null
		game.queue_free()
		await _frames(4)
		return ""
	var human = game._get_human_player()
	var vf = _unit_of(human, "VehicleFactory")
	var bar = _unit_of(human, "Barracks")
	var plant = _unit_of(human, "PowerPlant")
	var cond = _unit_of(human, "PhaseCondenser")
	_check(
		vf != null and bar != null and plant != null and cond != null and cond.is_constructed(),
		"helix: Missing structures"
	)
	if bar != null:
		var rep_ok = _gate.intercept(
			bar,
			{
				"kind": "production_repeat",
				"building_id": _gate.id_for(bar),
				"role": "Infantry",
				"enabled": true
			}
		)
		_check(rep_ok, "helix: production_repeat failed")
	if plant != null:
		_check(plant.abilities.trigger("power_overdrive"), "helix: power_overdrive failed")
	if vf != null:
		var job = vf.production_queue.produce(load(_factions.scene_path("helix", "CombatRobot")))
		_check(job != null and not job is Dictionary, "helix: CombatRobot produce failed")
	if cond != null and cond.is_constructed():
		var cond_ref = cond.get_node_or_null("Refining")
		_check(cond_ref != null, "helix: PhaseCondenser missing Refining node")
		if cond_ref != null:
			for _i in 60:
				if cond_ref.charge_seconds > 0.0:
					break
				await physics_frame
			var partial_charge = cond_ref.charge_seconds
			_check(
				partial_charge > 0.0 and partial_charge < 1.25,
				"helix: expected partial charge < 1.25s, got %s" % str(partial_charge)
			)
			var partial_ok = _gate.intercept(
				cond,
				{"kind": "refiner_config", "unit_ids": [_gate.id_for(cond)], "op": "discharge_now"}
			)
			_check(not partial_ok, "helix: partial-charge discharge_now should be rejected")
			_check(
				is_equal_approx(cond_ref.charge_seconds, partial_charge),
				"helix: rejected discharge_now mutated charge_seconds"
			)
			for _i in 120:
				if cond_ref.charge_seconds >= 1.3:
					break
				await physics_frame
			var before_b = human.resource_b
			var full_ok = _gate.intercept(
				cond,
				{"kind": "refiner_config", "unit_ids": [_gate.id_for(cond)], "op": "discharge_now"}
			)
			_check(full_ok, "helix: full-charge discharge_now failed")
			_check(
				cond_ref.charge_seconds == 0.0 and human.resource_b > before_b,
				"helix: full-charge discharge_now did not bank Refined Cores"
			)
	for _i in 650:
		if _unit_of(human, "CombatRobot") != null:
			break
		await physics_frame
	var bot = _unit_of(human, "CombatRobot")
	_check(bot != null, "helix: CombatRobot did not spawn")
	if bot != null:
		var mode_ok = _gate.intercept(
			bot, {"kind": "weapon_mode", "unit_ids": [_gate.id_for(bot)], "mode": "interception"}
		)
		_check(mode_ok, "helix: weapon_mode failed")
		var shifted = false
		for offset in [
			Vector3(0.0, 0.0, 5.0),
			Vector3(5.0, 0.0, 0.0),
			Vector3(-5.0, 0.0, 0.0),
			Vector3(0.0, 0.0, -5.0),
			Vector3(4.0, 0.0, 4.0)
		]:
			var candidate = bot.global_position + offset
			if bot.abilities.can_trigger("phase_shift", candidate):
				shifted = bot.abilities.trigger("phase_shift", candidate)
				break
		_check(shifted, "helix: phase_shift failed")
	await _frames(30)
	var replay_path = recorder.recording_path
	current_scene = null
	game.queue_free()
	await _frames(5)
	paused = false
	var archive = _replay_cls.new()
	_check(archive.open_read(replay_path), "helix: archive unreadable: " + archive.error)
	var final_live_hash = archive.footer.get("hash", "")
	archive.close()
	await _verify_replay(
		replay_path,
		final_live_hash,
		["refiner_config", "production_repeat", "ability", "produce", "weapon_mode"],
		"helix"
	)
	return replay_path


func _verify_replay(
	replay_path: String, final_live_hash: String, expected_kinds: Array, label: String
) -> void:
	var archive = _replay_cls.new()
	_check(archive.open_read(replay_path), label + ": open_read failed: " + archive.error)
	_check(
		archive.header.get("command_timing") == "pre_tick",
		label + ": header missing command_timing=pre_tick"
	)
	var seen_kinds = []
	for i in archive.records.size():
		if archive.records[i].kind == _replay_cls.COMMAND:
			var cmd = archive.read_record(i)
			var k = cmd.get("intent", {}).get("kind", "")
			if k not in seen_kinds:
				seen_kinds.append(k)
	archive.close()
	for k in expected_kinds:
		_check(k in seen_kinds, label + ": missing recorded command kind " + k)
	var playback = load("res://source/match/network/ReplayPlayback.gd").new()
	root.add_child(playback)
	var opened = await playback.open(replay_path)
	_check(opened, label + ": ReplayPlayback open failed: " + playback.error)
	if opened:
		playback.playing = false
		_check(playback.seek(playback.duration), label + ": ReplayPlayback seek failed")
		_check(playback.last_hash == final_live_hash, label + ": ReplayPlayback hash mismatch")
	playback.shutdown()
	if is_instance_valid(playback.game):
		playback.game.queue_free()
	playback.queue_free()
	await _frames(4)
	var verifier = _verifier_cls.new()
	root.add_child(verifier)
	var report = await verifier.verify(self, replay_path)
	paused = false
	_check(
		report.get("ok", false),
		(
			"%s: ReplayVerifier failed: error=%s divergences=%d first=%s"
			% [
				label,
				str(report.get("error", "")),
				int(report.get("divergences", -1)),
				str(report.get("first_divergence", {}))
			]
		)
	)
	_check(
		report.get("final_hash", "") == final_live_hash,
		(
			"%s: ReplayVerifier final_hash != live_hash (%s vs %s)"
			% [label, str(report.get("final_hash", "")), final_live_hash]
		)
	)
	verifier.queue_free()
	await _frames(4)


func _verify_prune_and_replays_ui(created_replays: Array) -> void:
	var prune_dir = "user://replays/test_prune_%d" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(prune_dir)
	var dummy_paths = []
	for i in 12:
		var p = prune_dir.path_join("replay-%010d-%012d.rtsreplay" % [1700000000 + i, i])
		var f = FileAccess.open(p, FileAccess.WRITE)
		if f != null:
			f.store_string("dummy")
			f.close()
			dummy_paths.append(p)
	_replay_cls.prune_latest(prune_dir, 10)
	var remaining = Array(DirAccess.open(prune_dir).get_files()).filter(
		func(fn): return fn.ends_with(".rtsreplay")
	)
	_check(remaining.size() == 10, "prune_latest did not cap at 10 files")
	_check(
		not FileAccess.file_exists(dummy_paths[0]) and not FileAccess.file_exists(dummy_paths[1]),
		"prune_latest did not remove oldest files"
	)
	for p in dummy_paths:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(prune_dir))

	var replays_ui = load("res://source/main-menu/Replays.tscn").instantiate()
	root.add_child(replays_ui)
	await _frames(2)
	for path in created_replays:
		if FileAccess.file_exists(path):
			_check(path in replays_ui._paths, "Replays UI did not list " + path)
	_check(
		replays_ui._paths.any(func(p): return p.begins_with("user://replays/latest/")),
		"Replays UI did not list any user://replays/latest/ replay"
	)
	_check(
		not replays_ui.status.text.contains("Host a multiplayer battle"),
		"Replays UI still shows multiplayer-only text"
	)
	replays_ui.queue_free()
	await _frames(3)


func _verify_protocol_validation() -> void:
	var protocol = _protocol_cls.new()
	for op in [
		"abort_batch",
		"discharge_now",
		"deploy",
		"pack_up",
		"inject_fuel",
		"assemble_raider",
		"toggle_auto_cycle"
	]:
		_check(
			protocol.valid_intent({"kind": "refiner_config", "unit_ids": [1], "op": op}),
			"protocol: no-arg op %s without value rejected" % op
		)
		_check(
			protocol.valid_intent(
				{"kind": "refiner_config", "unit_ids": [1], "op": op, "value": null}
			),
			"protocol: no-arg op %s with null value rejected" % op
		)
		_check(
			not protocol.valid_intent(
				{"kind": "refiner_config", "unit_ids": [1], "op": op, "value": true}
			),
			"protocol: no-arg op %s accepted bool true value" % op
		)
		_check(
			not protocol.valid_intent(
				{"kind": "refiner_config", "unit_ids": [1], "op": op, "value": false}
			),
			"protocol: no-arg op %s accepted bool false value" % op
		)
	_check(
		protocol.valid_intent(
			{"kind": "refiner_config", "unit_ids": [1], "op": "toggle_overpressure", "value": true}
		),
		"protocol: toggle_overpressure rejected bool value"
	)
	_check(
		not protocol.valid_intent(
			{"kind": "refiner_config", "unit_ids": [1], "op": "toggle_overpressure", "value": "bad"}
		),
		"protocol: toggle_overpressure accepted string value"
	)
	_check(
		protocol.valid_intent({"kind": "ability", "unit_id": 5, "ability_id": "smoke_screen"}),
		"protocol: singular int unit_id rejected for ability"
	)
	_check(
		protocol.valid_intent(
			{"kind": "ability", "unit_id": "unit-5", "ability_id": "smoke_screen"}
		),
		"protocol: singular String unit_id rejected for ability"
	)


func _verify_ui_fallback_denial() -> void:
	var settings = _match_settings_cls.new()
	settings.skirmish = true
	settings.advanced_start = true
	settings.map_path = "res://source/match/maps/PlainAndSimple.tscn"
	settings.visibility = settings.Visibility.FULL
	settings.starting_resources_multiplier = 4
	settings.match_seed = 771003
	var constants = root.get_node("Constants")
	for i in 2:
		var side = _player_settings_cls.new()
		side.controller = (
			constants.PlayerType.HUMAN if i == 0 else constants.PlayerType.SIMPLE_CLAIRVOYANT_AI
		)
		side.faction = "frontier" if i == 0 else "frontier"
		side.color = constants.Player.COLORS[i]
		settings.players.append(side)
	var session = load("res://source/match/network/NetworkSession.gd").new()
	session.set_physics_process(false)
	session.authority = true
	session.local_slot = 0
	session.router = load("res://source/match/network/CommandRouter.gd").new()
	session.router.session = session
	var game = _skirmish_scene.instantiate()
	game.settings = settings
	game.map = load(settings.map_path).instantiate()
	session.game = game
	game.set_meta("network_session", session)
	root.add_child(game)
	current_scene = game
	var cam = game.get_node_or_null("IsometricCamera3D")
	if cam != null:
		cam.set_physics_process(false)
	await _frames(3)
	session.registry.capture(game, true)
	var players = game.get_cached_group("players")
	var p0 = players[0]
	var p1 = players[1]
	var enemy_rig = load(_factions.scene_path("frontier", "CrackRig")).instantiate()
	game._setup_and_spawn_unit(
		enemy_rig, Transform3D(Basis(), p1.live_units()[0].global_position + Vector3(4, 0, 0)), p1
	)
	var bot = load(_factions.scene_path("helix", "CombatRobot")).instantiate()
	bot.add_to_group("controlled_units")
	game._setup_and_spawn_unit(
		bot, Transform3D(Basis(), p0.live_units()[0].global_position + Vector3(4, 0, 0)), p0
	)
	await _frames(2)
	session.registry.capture(game, true)

	# 1. RefiningPanel: denied subject (enemy CrackRig) must not fall back to local deploy().
	var refining_panel = _refining_panel_cls.new()
	refining_panel.unit = enemy_rig
	root.add_child(refining_panel)
	await _frames(1)
	refining_panel._buttons["deploy"].pressed.emit()
	_check(
		enemy_rig.get_node("Refining").deploy_state == "mobile",
		"ui_denial: RefiningPanel mutated enemy CrackRig deploy_state on gate denial"
	)

	# 2. MarketPanel: denied (session.applying = true) must not fall back to local exchange/fence/hire.
	var market_panel = _market_panel_cls.new()
	market_panel.player = p0
	root.add_child(market_panel)
	await _frames(1)
	var before_a = p0.resource_a
	var before_b = p0.resource_b
	var before_fence = p0.fence_cooldown_left
	var before_air = market_panel._contracts.cooldown_left
	session.applying = true
	market_panel._buttons["buy_electronics"].pressed.emit()
	market_panel._buttons["fence"].pressed.emit()
	if market_panel._aircraft.has("Helicopter"):
		market_panel._aircraft["Helicopter"].pressed.emit()
	_check(
		(
			p0.resource_a == before_a
			and p0.resource_b == before_b
			and is_equal_approx(p0.fence_cooldown_left, before_fence)
			and is_equal_approx(market_panel._contracts.cooldown_left, before_air)
		),
		"ui_denial: MarketPanel mutated player resources/cooldowns while session.applying=true"
	)

	# 3. WeaponModes: denied (session.applying = true) must not fall back to request_weapon_mode().
	var weapon_panel = load("res://source/match/hud/WeaponModes.gd").new()
	weapon_panel.selection = [bot]
	root.add_child(weapon_panel)
	await _frames(1)
	weapon_panel._interception.pressed.emit()
	_check(
		bot.pending_weapon_mode == "" and bot.weapon_mode == "precision",
		"ui_denial: WeaponModes mutated CombatRobot weapon mode while session.applying=true"
	)

	# 4. CommandRouter singular unit_id check (allowed for owned, rejected for enemy).
	var tank0 = _unit_of(p0, "Tank")
	var tank1 = _unit_of(p1, "Tank")
	if tank0 != null and tank1 != null:
		var id0 = session.id_for(tank0)
		var id1 = session.id_for(tank1)
		_check(
			session.router.apply(
				0, {"kind": "ability", "unit_id": id0, "ability_id": "smoke_screen"}
			),
			"router: singular unit_id failed on friendly unit"
		)
		_check(
			not session.router.apply(
				0, {"kind": "ability", "unit_id": id1, "ability_id": "smoke_screen"}
			),
			"router: singular unit_id allowed enemy unit"
		)

	session.applying = false
	refining_panel.queue_free()
	market_panel.queue_free()
	weapon_panel.queue_free()
	game.remove_meta("network_session")
	current_scene = null
	game.queue_free()
	await _frames(4)
	session.registry.entities.clear()
	if session.router != null:
		session.router.session = null
		session.router = null
	session.game = null
	session.free()
	paused = false


func _verify_static_muzzle_offsets() -> void:
	var proj_cls = load("res://source/match/combat/ProjectileSystem.gd")
	var expected_inf = Vector3(0.0, 0.63, -0.32)
	for role in ["Infantry", "RocketInfantry", "Hero"]:
		var inst = load(_factions.scene_path("bastion", role)).instantiate()
		var offset: Vector3 = proj_cls._static_muzzle_offset(inst)
		_check(
			offset.is_equal_approx(expected_inf),
			"muzzle_offset: %s expected %s, got %s" % [role, str(expected_inf), str(offset)]
		)
		inst.free()
	var tank = load(_factions.scene_path("bastion", "Tank")).instantiate()
	var tank_offset: Vector3 = proj_cls._static_muzzle_offset(tank)
	_check(
		tank_offset.is_equal_approx(Vector3(0.0, 0.84, -0.9)),
		"muzzle_offset: Tank expected (0, 0.84, -0.9), got %s" % str(tank_offset)
	)
	tank.free()


func _verify_rejected_order_no_mutation() -> String:
	var started = await _start_skirmish("bastion", "frontier", 883001)
	var game = started.game
	var recorder = started.recorder
	if recorder == null:
		current_scene = null
		game.queue_free()
		await _frames(4)
		return ""
	var human = game._get_human_player()
	var tanks = human.live_units().filter(func(u): return u.type == "Tank")
	_check(tanks.size() >= 2, "rejected_order: missing starting Tanks")
	if tanks.size() >= 2:
		await _frames(5)
		var tank0 = tanks[0]
		var tank1 = tanks[1]
		var before_pos = tank1.global_position
		var rejected_submit = tank1.manual_orders.submit(
			_orders_cls.point_order("move", Vector3(-0.3, 0.0, 33.7))
		)
		_check(not rejected_submit, "rejected_order: out-of-bounds submit returned true")
		_check(
			tank1.manual_orders.pending.is_empty() and tank1.manual_orders.current.is_empty(),
			"rejected_order: out-of-bounds submit mutated tank1 orders"
		)
		await _frames(12)
		_check(
			tank1.global_position.is_equal_approx(before_pos),
			"rejected_order: out-of-bounds submit moved tank1"
		)
		var valid_order = _orders_cls.point_order(
			"move", tank0.global_position + Vector3(4.0, 0.0, 0.0)
		)
		valid_order.token = 42
		_check(tank0.manual_orders.submit(valid_order), "rejected_order: valid submit failed")
		var before_point = tank0.manual_orders.current.get("point", Vector3.ZERO)
		var rejected_revise = tank0.manual_orders.revise(42, Vector3(-0.5, 0.0, 20.0))
		_check(not rejected_revise, "rejected_order: out-of-bounds revise returned true")
		_check(
			tank0.manual_orders.current.get("point", Vector3.ZERO).is_equal_approx(before_point),
			"rejected_order: out-of-bounds revise mutated current.point"
		)
		recorder._finished = true
		var before_post = tank1.manual_orders.current.duplicate(true)
		_check(
			not tank1.manual_orders.submit(
				_orders_cls.point_order("move", tank1.global_position + Vector3(2.0, 0.0, 0.0))
			),
			"rejected_order: post-finish submit succeeded"
		)
		_check(
			tank1.manual_orders.pending.is_empty() and tank1.manual_orders.current == before_post,
			"rejected_order: post-finish submit mutated orders"
		)
		_check(
			not tank0.manual_orders.revise(42, tank0.global_position + Vector3(1.0, 0.0, 0.0)),
			"rejected_order: post-finish revise succeeded"
		)
		recorder._finished = false
	await _frames(10)
	_check(_gate.intercept(human, {"kind": "surrender"}), "rejected_order: surrender failed")
	for _i in 30:
		if recorder._finished:
			break
		await physics_frame
	_check(recorder._finished, "rejected_order: recorder did not finish")
	var replay_path = recorder.recording_path
	var final_live_hash = recorder.last_hash
	current_scene = null
	game.queue_free()
	await _frames(5)
	paused = false
	await _verify_replay_hash_parity(replay_path, final_live_hash, "rejected_order")
	return replay_path


func _verify_mixed_movement_parity() -> String:
	var started = await _start_skirmish("bastion", "frontier", 883004)
	var game = started.game
	var recorder = started.recorder
	if recorder == null:
		current_scene = null
		game.queue_free()
		await _frames(4)
		return ""
	var human = game._get_human_player()
	var enemy = game.get_cached_group("players").filter(func(p): return p != human)[0]
	var enemy_hq = _unit_of(enemy, "CommandCenter")
	var movers = human.live_units().filter(func(u): return u.type in ["Tank", "Infantry"])
	_check(
		movers.size() >= 4 and enemy_hq != null,
		"mixed_movement: missing starting Tank+Infantry or enemy CommandCenter"
	)
	if enemy_hq != null:
		for unit in movers:
			_check(
				unit.manual_orders.submit(
					_orders_cls.point_order("move", enemy_hq.global_position)
				),
				"mixed_movement: move order failed on " + unit.type
			)
	await _frames(90)
	_check(_gate.intercept(human, {"kind": "surrender"}), "mixed_movement: surrender failed")
	for _i in 30:
		if recorder._finished:
			break
		await physics_frame
	_check(recorder._finished, "mixed_movement: recorder did not finish")
	var replay_path = recorder.recording_path
	var final_live_hash = recorder.last_hash
	current_scene = null
	game.queue_free()
	await _frames(5)
	paused = false
	await _verify_replay_hash_parity(replay_path, final_live_hash, "mixed_movement")
	return replay_path


func _verify_frontier_air_contracts_parity() -> String:
	var started = await _start_skirmish("frontier", "frontier", 883004)
	var game = started.game
	var recorder = started.recorder
	if recorder == null:
		current_scene = null
		game.queue_free()
		await _frames(4)
		return ""
	var human = game._get_human_player()
	var enemy = game.get_cached_group("players").filter(func(p): return p != human)[0]
	_check(
		human.has_node("AirContracts") and enemy.has_node("AirContracts"),
		"air_contracts: frontier players missing pre-attached AirContracts"
	)
	var market = _market_panel_cls.new()
	market.player = human
	game.add_child(market)
	await _frames(1)
	if market._aircraft.has("Helicopter"):
		market._aircraft["Helicopter"].pressed.emit()
	_check(
		human.get_node("AirContracts").cooldown_left > 0.0,
		"air_contracts: MarketPanel hire_aircraft did not start cooldown"
	)
	market.queue_free()
	await _frames(60)
	_check(_gate.intercept(human, {"kind": "surrender"}), "air_contracts: surrender failed")
	for _i in 30:
		if recorder._finished:
			break
		await physics_frame
	_check(recorder._finished, "air_contracts: recorder did not finish")
	var replay_path = recorder.recording_path
	var final_live_hash = recorder.last_hash
	current_scene = null
	game.queue_free()
	await _frames(5)
	paused = false
	await _verify_replay_hash_parity(replay_path, final_live_hash, "air_contracts")
	return replay_path


func _verify_combat_muzzle_parity(faction: String) -> String:
	var started = await _start_skirmish(faction, "bastion", 883005)
	var game = started.game
	var recorder = started.recorder
	if recorder == null:
		current_scene = null
		game.queue_free()
		await _frames(4)
		return ""
	var human = game._get_human_player()
	var enemy = game.get_cached_group("players").filter(func(p): return p != human)[0]
	var enemy_hq = _unit_of(enemy, "CommandCenter")
	var attackers = human.live_units().filter(func(u): return u.type in ["Tank", "Infantry"])
	_check(
		not attackers.is_empty() and enemy_hq != null,
		faction + "_combat_muzzle: missing attackers or enemy CommandCenter"
	)
	if enemy_hq != null:
		for unit in attackers:
			unit.manual_orders.submit(
				_orders_cls.point_order("attack_move", enemy_hq.global_position)
			)
	for _i in 500:
		if "finished" in game and game.finished:
			break
		await physics_frame
	_check(
		game.projectile_system != null and game.projectile_system.rounds_fired > 0,
		faction + "_combat_muzzle: expected projectiles fired during 500-tick combat"
	)
	if not ("finished" in game and game.finished):
		_gate.intercept(human, {"kind": "surrender"})
	for _i in 30:
		if recorder._finished:
			break
		await physics_frame
	_check(recorder._finished, faction + "_combat_muzzle: recorder did not finish")
	var replay_path = recorder.recording_path
	var final_live_hash = recorder.last_hash
	current_scene = null
	game.queue_free()
	await _frames(5)
	paused = false
	await _verify_replay_hash_parity(replay_path, final_live_hash, faction + "_combat_muzzle")
	return replay_path


func _verify_rally_and_cancel_denial() -> String:
	var started = await _start_skirmish("bastion", "frontier", 883006)
	var game = started.game
	var recorder = started.recorder
	if recorder == null:
		current_scene = null
		game.queue_free()
		await _frames(4)
		return ""
	var human = game._get_human_player()
	var enemy = game.get_cached_group("players").filter(func(p): return p != human)[0]
	var hq = _unit_of(human, "CommandCenter")
	var enemy_hq = _unit_of(enemy, "CommandCenter")
	var bar = _unit_of(human, "Barracks")
	var controller = human.get_node_or_null("UnitActionsController")
	_check(
		hq != null and enemy_hq != null and bar != null and controller != null,
		"rally_cancel_denial: missing starting structures or UnitActionsController"
	)
	if bar != null and controller != null:
		bar.get_node("Selection").select()
		var rally = bar.get_node("RallyPoint")
		var before_pos = rally.global_position
		var before_target = rally.target_unit
		controller._try_setting_rally_points(Vector3(-0.29, 0.0, 33.7))
		_check(
			(
				rally.global_position.is_equal_approx(before_pos)
				and rally.target_unit == before_target
			),
			"rally_cancel_denial: OOB rally point mutated RallyPoint locally"
		)
		if enemy_hq != null:
			_check(
				not controller._try_setting_rally_point_to_unit(bar, enemy_hq),
				"rally_cancel_denial: enemy rally unit returned true"
			)
			_check(
				rally.target_unit == before_target,
				"rally_cancel_denial: enemy rally unit mutated target_unit"
			)
		var job = bar.production_queue.produce(load(_factions.scene_path("bastion", "Infantry")))
		_check(job != null and not job is Dictionary, "rally_cancel_denial: produce failed")
		recorder._finished = true
		controller._try_setting_rally_points(bar.global_position + Vector3(4.0, 0.0, 0.0))
		_check(
			rally.global_position.is_equal_approx(before_pos),
			"rally_cancel_denial: post-finish rally mutated RallyPoint"
		)
		if hq != null:
			_check(
				not controller._try_setting_rally_point_to_unit(bar, hq),
				"rally_cancel_denial: post-finish rally_to_unit returned true"
			)
			_check(
				rally.target_unit == before_target,
				"rally_cancel_denial: post-finish rally_to_unit mutated target_unit"
			)
		rally.clear_assignment()
		_check(
			(
				rally.global_position.is_equal_approx(before_pos)
				and rally.target_unit == before_target
			),
			"rally_cancel_denial: post-finish clear_assignment mutated RallyPoint"
		)
		if job != null and not job is Dictionary:
			bar.production_queue.cancel(job)
			_check(
				bar.production_queue.size() == 1,
				"rally_cancel_denial: post-finish ProductionQueue.cancel mutated queue"
			)
		var q_size_before = bar.production_queue.size()
		var res_before = human.resource_a
		var post_produce = bar.production_queue.produce(
			load(_factions.scene_path("bastion", "Infantry"))
		)
		_check(
			post_produce == null,
			"rally_cancel_denial: post-finish ProductionQueue.produce did not return null"
		)
		_check(
			bar.production_queue.size() == q_size_before and human.resource_a == res_before,
			"rally_cancel_denial: post-finish ProductionQueue.produce mutated queue or resource_a"
		)
		recorder._finished = false
	await _frames(10)
	_check(_gate.intercept(human, {"kind": "surrender"}), "rally_cancel_denial: surrender failed")
	for _i in 30:
		if recorder._finished:
			break
		await physics_frame
	_check(recorder._finished, "rally_cancel_denial: recorder did not finish")
	var replay_path = recorder.recording_path
	var final_live_hash = recorder.last_hash
	current_scene = null
	game.queue_free()
	await _frames(5)
	paused = false
	await _verify_replay_hash_parity(replay_path, final_live_hash, "rally_cancel_denial")
	return replay_path


func _verify_restore_replay_parity() -> Array:
	var created = []
	var snap_cls = load("res://source/match/saves/MatchSnapshot.gd")
	var restore_cls = load("res://source/match/saves/MatchRestore.gd")

	# 1B_PRESTART_RESTORE: pre-start paused-restore order + replay
	var s1 = await _start_skirmish("bastion", "frontier", 883007)
	var g1 = s1.game
	paused = true
	var snap1 = snap_cls.new().capture(g1)
	_check(snap1 != null, "prestart_restore: snapshot capture failed")
	var loaded1 = await restore_cls.new().restore(self, snap1)
	_check(loaded1.get("ok", false), "prestart_restore: restore failed")
	if loaded1.get("ok", false):
		g1 = loaded1.game
		var cam1 = g1.get_node_or_null("IsometricCamera3D")
		if cam1 != null:
			cam1.set_physics_process(false)
		var rec1 = g1.get_meta("replay_recorder", null)
		_check(rec1 != null and not rec1._started, "prestart_restore: started before unpause")
		var h1 = g1._get_human_player()
		var t1 = _unit_of(h1, "Tank")
		_check(
			t1.manual_orders.submit(
				_orders_cls.point_order("move", t1.global_position + Vector3(5.0, 0.0, 5.0))
			),
			"prestart_restore: paused pre-start move submit failed"
		)
		paused = false
		for _i in 30:
			if rec1._started:
				break
			await physics_frame
		_check(rec1._started, "prestart_restore: recorder did not start after unpause")
		await _frames(24)
		_check(_gate.intercept(h1, {"kind": "surrender"}), "prestart_restore: surrender failed")
		for _i in 30:
			if rec1._finished:
				break
			await physics_frame
		_check(rec1._finished, "prestart_restore: recorder did not finish")
		var path1 = rec1.recording_path
		var hash1 = rec1.last_hash
		current_scene = null
		g1.queue_free()
		await _frames(5)
		paused = false
		await _verify_replay_hash_parity(path1, hash1, "prestart_restore")
		created.append(path1)

	# 4B_RESTORED_REPLAY: mid-match MatchSnapshot v24 restore while moving + continued replay
	var s2 = await _start_skirmish("helix", "bastion", 883008)
	var g2 = s2.game
	var h2 = g2._get_human_player()
	var bar2 = _unit_of(h2, "Barracks")
	_check(
		_gate.intercept(
			bar2,
			{
				"kind": "production_repeat",
				"building_id": _gate.id_for(bar2),
				"role": "Infantry",
				"enabled": true
			}
		),
		"midmatch_restore: initial production_repeat failed"
	)
	for u in h2.live_units():
		if u.type in ["Tank", "Infantry"]:
			u.manual_orders.submit(
				_orders_cls.point_order("move", u.global_position + Vector3(6.0, 0.0, 6.0))
			)
	await _frames(15)
	paused = true
	var snap2 = snap_cls.new().capture(g2)
	_check(snap2 != null, "midmatch_restore: snapshot capture failed")
	var loaded2 = await restore_cls.new().restore(self, snap2)
	_check(loaded2.get("ok", false), "midmatch_restore: restore failed")
	if loaded2.get("ok", false):
		g2 = loaded2.game
		var cam2 = g2.get_node_or_null("IsometricCamera3D")
		if cam2 != null:
			cam2.set_physics_process(false)
		var rec2 = g2.get_meta("replay_recorder", null)
		h2 = g2._get_human_player()
		bar2 = _unit_of(h2, "Barracks")
		_check(
			"Infantry" in bar2.production_queue.auto_repeat_roles,
			"midmatch_restore: auto_repeat_roles lost across restore"
		)
		paused = false
		for _i in 120:
			if rec2._started:
				break
			await physics_frame
		_check(rec2._started, "midmatch_restore: recorder did not start")
		_check(
			_gate.intercept(
				bar2,
				{
					"kind": "production_repeat",
					"building_id": _gate.id_for(bar2),
					"role": "Infantry",
					"enabled": false
				}
			),
			"midmatch_restore: toggle production_repeat off failed"
		)
		await _frames(45)
		_check(_gate.intercept(h2, {"kind": "surrender"}), "midmatch_restore: surrender failed")
		for _i in 30:
			if rec2._finished:
				break
			await physics_frame
		_check(rec2._finished, "midmatch_restore: recorder did not finish")
		var path2 = rec2.recording_path
		var hash2 = rec2.last_hash
		current_scene = null
		g2.queue_free()
		await _frames(5)
		paused = false
		await _verify_replay_hash_parity(path2, hash2, "midmatch_restore")
		created.append(path2)

	return created


func _verify_ability_missing_id_and_rvo_t0() -> Array:
	var created = []
	var abilities_cls = load("res://source/match/units/traits/UnitAbilities.gd")
	var pre = func(g):
		var h = g._get_human_player()
		var e = g.get_cached_group("players").filter(func(p): return p != h)[0]
		var hq = _unit_of(h, "CommandCenter")
		var rocket = load(_factions.scene_path("bastion", "RocketInfantry")).instantiate()
		g._setup_and_spawn_unit(
			rocket, Transform3D(Basis(), hq.global_position + Vector3(4.0, 0.0, 4.0)), h
		)
		var etank = load(_factions.scene_path("frontier", "Tank")).instantiate()
		g._setup_and_spawn_unit(
			etank, Transform3D(Basis(), hq.global_position + Vector3(8.0, 0.0, 4.0)), e
		)

	# 1. Verify target_missing_id is rejected with zero local mutation under LocalReplayRecorder.
	var s_miss = await _start_skirmish("bastion", "frontier", 883009, pre)
	var g_miss = s_miss.game
	var r_miss = s_miss.recorder
	var miss_path = r_miss.recording_path if r_miss != null else ""
	if r_miss != null:
		var h_miss = g_miss._get_human_player()
		var e_miss = g_miss.get_cached_group("players").filter(func(p): return p != h_miss)[0]
		var rocket = _unit_of(h_miss, "RocketInfantry")
		var etank = _unit_of(e_miss, "Tank")
		if rocket != null and etank != null:
			var old_id = _gate.id_for(etank)
			etank.remove_meta("network_id")
			r_miss.registry.entities.erase(old_id)
			var rounds_before = g_miss.projectile_system.rounds_fired
			_check(
				not rocket.abilities.trigger("guided_salvo", etank.global_position, etank),
				"target_missing_id: trigger mutated locally under LocalReplayRecorder"
			)
			_check(
				not abilities_cls.trigger_group(
					[rocket], "guided_salvo", etank.global_position, etank
				),
				"target_missing_id: trigger_group mutated locally under LocalReplayRecorder"
			)
			_check(
				(
					rocket.abilities.get_ability("guided_salvo").cooldown_left == 0.0
					and g_miss.projectile_system.rounds_fired == rounds_before
				),
				"target_missing_id: cooldown or projectile mutated on rejection"
			)
	current_scene = null
	g_miss.queue_free()
	await _frames(5)
	paused = false
	if not miss_path.is_empty():
		created.append(miss_path)

	# 2. Verify 1D_PRESTART spawned-unit RVO parity across Live and ReplayVerifier.
	var started = await _start_skirmish("bastion", "frontier", 883010, pre)
	var game = started.game
	var recorder = started.recorder
	if recorder == null:
		current_scene = null
		game.queue_free()
		await _frames(4)
		return created
	var human = game._get_human_player()
	await _frames(10)
	_check(_gate.intercept(human, {"kind": "surrender"}), "1d_prestart_rvo: surrender failed")
	for _i in 30:
		if recorder._finished:
			break
		await physics_frame
	_check(recorder._finished, "1d_prestart_rvo: recorder did not finish")
	var replay_path = recorder.recording_path
	var final_live_hash = recorder.last_hash
	current_scene = null
	game.queue_free()
	await _frames(5)
	paused = false
	await _verify_replay_hash_parity(replay_path, final_live_hash, "1d_prestart_rvo")
	if not replay_path.is_empty():
		created.append(replay_path)
	return created


func _verify_repeated_seed_and_rebake_determinism() -> Array:
	var created = []
	var rounds = []
	var hashes = []
	var init_hashes = []
	var sim_t0s = []
	var init_states = []
	var final_states = []
	var frame_cls = load("res://source/match/network/AuthoritativeFrame.gd")
	for run_idx in 2:
		var started = await _start_skirmish("frontier", "bastion", 884301)
		var game = started.game
		var recorder = started.recorder
		if recorder == null:
			current_scene = null
			game.queue_free()
			await _frames(4)
			continue
		var init_state = recorder._last_state.duplicate(true)
		var init_hash = recorder.last_hash
		var sim_t0 = init_state.get("simulation_time", game.simulation_time)
		var human = game._get_human_player()
		var enemy = game.get_cached_group("players").filter(func(p): return p != human)[0]
		var enemy_hq = _unit_of(enemy, "CommandCenter")
		for u in human.live_units():
			if u.type in ["Tank", "Infantry"]:
				u.manual_orders.submit(
					_orders_cls.point_order("attack_move", enemy_hq.global_position)
				)
		for _i in 500:
			if "finished" in game and game.finished:
				break
			await physics_frame
		rounds.append(game.projectile_system.rounds_fired)
		if not ("finished" in game and game.finished):
			_gate.intercept(human, {"kind": "surrender"})
		for _i in 30:
			if recorder._finished:
				break
			await physics_frame
		_check(recorder._finished, "repeated_seed: recorder did not finish")
		var replay_path = recorder.recording_path
		var final_live_hash = recorder.last_hash
		var final_state = recorder._last_state.duplicate(true)
		hashes.append(final_live_hash)
		init_hashes.append(init_hash)
		sim_t0s.append(sim_t0)
		init_states.append(init_state)
		final_states.append(final_state)
		current_scene = null
		game.queue_free()
		await _frames(5)
		paused = false
		await _verify_replay_hash_parity(
			replay_path, final_live_hash, "repeated_seed_r%d" % run_idx
		)
		created.append(replay_path)
	if rounds.size() == 2:
		var diag = ""
		if rounds[0] != rounds[1] or hashes[0] != hashes[1]:
			var init_diff = frame_cls.first_difference(init_states[0], init_states[1])
			var final_diff = frame_cls.first_difference(final_states[0], final_states[1])
			diag = (
				" (sim_t0=%s init_hashes=%s init_diff=%s final_diff=%s)"
				% [str(sim_t0s), str(init_hashes), init_diff, final_diff]
			)
		_check(
			rounds[0] == rounds[1],
			"repeated_seed: rounds_fired varied (%s)%s" % [str(rounds), diag]
		)
		_check(
			hashes[0] == hashes[1],
			"repeated_seed: final_hash varied across identical seeds%s" % diag
		)

	# Mid-match structure placement synchronous navmesh rebake parity
	var sb = await _start_skirmish("bastion", "frontier", 884302)
	var gb = sb.game
	var rb = sb.recorder
	if rb != null:
		var hb = gb._get_human_player()
		var hq_b = _unit_of(hb, "CommandCenter")
		var dir = -1.0 if hq_b.global_position.z > gb.map.size.y / 2.0 else 1.0
		var build_point = hq_b.global_position + Vector3(8.0, 0.0, 6.0 * dir)
		build_point.y = gb.map.height_at(Vector2(build_point.x, build_point.z))
		_check(
			_gate.intercept(
				hb,
				{
					"kind": "build",
					"role": "PowerPlant",
					"point": _protocol_cls.quantize(build_point),
					"angle": 0
				}
			),
			"midmatch_rebake: PowerPlant build command failed"
		)
		await _frames(90)
		var tanks = hb.live_units().filter(func(u): return u.type == "Tank")
		for tank in tanks:
			tank.manual_orders.submit(
				_orders_cls.point_order("move", build_point + Vector3(0.0, 0.0, 6.0 * dir))
			)
		await _frames(60)
		_check(_gate.intercept(hb, {"kind": "surrender"}), "midmatch_rebake: surrender failed")
		for _i in 30:
			if rb._finished:
				break
			await physics_frame
		_check(rb._finished, "midmatch_rebake: recorder did not finish")
		var path_b = rb.recording_path
		var hash_b = rb.last_hash
		current_scene = null
		gb.queue_free()
		await _frames(5)
		paused = false
		await _verify_replay_hash_parity(path_b, hash_b, "midmatch_rebake")
		created.append(path_b)
	return created


func _verify_battlefield_wear_gt32_parity() -> String:
	var pre = func(g):
		var h = g._get_human_player()
		var e = g.get_cached_group("players").filter(func(p): return p != h)[0]
		var hq = _unit_of(h, "CommandCenter")
		var ehq = _unit_of(e, "CommandCenter")
		var rocket = load(_factions.scene_path("bastion", "RocketInfantry")).instantiate()
		g._setup_and_spawn_unit(
			rocket, Transform3D(Basis(), hq.global_position + Vector3(4.0, 0.0, 4.0)), h
		)
		var htank = load(_factions.scene_path("bastion", "Tank")).instantiate()
		g._setup_and_spawn_unit(
			htank, Transform3D(Basis(), hq.global_position + Vector3(0.0, 0.0, 12.0)), h
		)
		var etank = load(_factions.scene_path("frontier", "Tank")).instantiate()
		g._setup_and_spawn_unit(
			etank, Transform3D(Basis(), ehq.global_position + Vector3(-4.0, 0.0, -4.0)), e
		)
	var started = await _start_skirmish("bastion", "frontier", 884020, pre)
	var game = started.game
	var recorder = started.recorder
	if recorder == null:
		current_scene = null
		game.queue_free()
		await _frames(4)
		return ""
	_check(
		game.get_units().size() > 32,
		"battlefield_wear_gt32: expected >32 units, got %d" % game.get_units().size()
	)
	var human = game._get_human_player()
	var tanks = human.live_units().filter(func(u): return u.type == "Tank")
	if not tanks.is_empty():
		var last_tank = tanks[tanks.size() - 1]
		last_tank.manual_orders.submit(
			_orders_cls.point_order("move", last_tank.global_position + Vector3(8.0, 0.0, 0.0))
		)
	await _frames(60)
	_check(
		game.battlefield_wear.marks.size() > 0,
		"battlefield_wear_gt32: expected non-empty battlefield_wear marks after 60 ticks"
	)
	_check(_gate.intercept(human, {"kind": "surrender"}), "battlefield_wear_gt32: surrender failed")
	for _i in 30:
		if recorder._finished:
			break
		await physics_frame
	_check(recorder._finished, "battlefield_wear_gt32: recorder did not finish")
	var replay_path = recorder.recording_path
	var final_live_hash = recorder.last_hash
	current_scene = null
	game.queue_free()
	await _frames(5)
	paused = false
	await _verify_replay_hash_parity(replay_path, final_live_hash, "battlefield_wear_gt32")
	return replay_path


func _verify_rvo_884099_parity() -> Array:
	var created = []
	for mode in ["tank_worker", "worker_only"]:
		var started = await _start_skirmish("bastion", "frontier", 884099)
		var game = started.game
		var recorder = started.recorder
		if recorder == null:
			current_scene = null
			game.queue_free()
			await _frames(4)
			continue
		var human = game._get_human_player()
		var roles = ["Tank", "Worker"] if mode == "tank_worker" else ["Worker"]
		var movers = human.live_units().filter(func(u): return u.type in roles)
		_check(not movers.is_empty(), "rvo_884099_%s: missing starting units" % mode)
		for unit in movers:
			_check(
				unit.manual_orders.submit(
					_orders_cls.point_order("move", Vector3(25.0, 0.0, 25.0))
				),
				"rvo_884099_%s: move order failed on %s" % [mode, unit.type]
			)
		await _frames(75)
		_check(
			_gate.intercept(human, {"kind": "surrender"}), "rvo_884099_%s: surrender failed" % mode
		)
		for _i in 30:
			if recorder._finished:
				break
			await physics_frame
		_check(recorder._finished, "rvo_884099_%s: recorder did not finish" % mode)
		var replay_path = recorder.recording_path
		var final_live_hash = recorder.last_hash
		current_scene = null
		game.queue_free()
		await _frames(5)
		paused = false
		await _verify_replay_hash_parity(replay_path, final_live_hash, "rvo_884099_" + mode)
		created.append(replay_path)
	return created


func _verify_commander_airdrop_ids_parity() -> Array:
	var created = []
	_check(
		_protocol_cls.identifier("commander:0:repair"),
		"commander_airdrop: NetworkProtocol.identifier rejected commander:0:repair"
	)
	_check(
		_protocol_cls.identifier("commander:0:carrier"),
		"commander_airdrop: NetworkProtocol.identifier rejected commander:0:carrier"
	)
	_check(
		_protocol_cls.identifier("commander:0"),
		"commander_airdrop: NetworkProtocol.identifier rejected commander:0"
	)
	_check(
		not _protocol_cls.identifier(":0"),
		"commander_airdrop: NetworkProtocol.identifier accepted leading colon"
	)
	_check(
		not _protocol_cls.identifier("commander:0:"),
		"commander_airdrop: NetworkProtocol.identifier accepted trailing colon"
	)
	_check(
		not _protocol_cls.identifier("commander::repair"),
		"commander_airdrop: NetworkProtocol.identifier accepted double colon"
	)
	_check(
		not _protocol_cls.identifier("-a"),
		"commander_airdrop: NetworkProtocol.identifier accepted leading hyphen"
	)
	_check(
		not _protocol_cls.identifier("a-"),
		"commander_airdrop: NetworkProtocol.identifier accepted trailing hyphen"
	)
	_check(
		not _protocol_cls.identifier("a--b"),
		"commander_airdrop: NetworkProtocol.identifier accepted double hyphen"
	)
	_check(
		not _protocol_cls.identifier("a:-b"),
		"commander_airdrop: NetworkProtocol.identifier accepted mixed :- delimiter"
	)
	_check(
		not _protocol_cls.identifier("a-:b"),
		"commander_airdrop: NetworkProtocol.identifier accepted mixed -: delimiter"
	)
	_check(
		_protocol_cls.identifier("a:1:b-2"),
		"commander_airdrop: NetworkProtocol.identifier rejected valid multi-delimiter id"
	)

	# Scenario A: Frontier collect_tactical on "commander:0:repair" healing a damaged Tank
	var pre_repair = func(g):
		var h = g._get_human_player()
		h.resource_a = 1000
		h.resource_b = 1000
		g.commander_support.state(h).started = true
		g.commander_support.state(h).left = 0.0
		var tank = _unit_of(h, "Tank")
		if tank != null:
			tank.hp = 40.0
	var s1 = await _start_skirmish("frontier", "bastion", 886010, pre_repair)
	var g1 = s1.game
	var r1 = s1.recorder
	if r1 != null:
		var h1 = g1._get_human_player()
		var tank1 = _unit_of(h1, "Tank")
		var hq1 = _unit_of(h1, "CommandCenter")
		var dir1 = -1.0 if hq1.global_position.z > g1.map.size.y / 2.0 else 1.0
		var drop_point = tank1.global_position + Vector3(0.0, 0.0, 6.0 * dir1)
		for candidate in [
			tank1.global_position + Vector3(0.0, 0.0, 6.0 * dir1),
			tank1.global_position + Vector3(6.0, 0.0, 0.0),
			hq1.global_position + Vector3(0.0, 0.0, 14.0 * dir1),
		]:
			candidate.y = g1.map.height_at(Vector2(candidate.x, candidate.z))
			if g1.commander_support.target_error(h1, candidate).is_empty():
				drop_point = candidate
				break
		_check(
			_gate.intercept(h1, {"kind": "commander", "point": _protocol_cls.quantize(drop_point)}),
			"commander_airdrop_repair: commander airdrop intercept failed"
		)
		for _i in 500:
			if not g1.commander_support.crates.is_empty():
				break
			await physics_frame
		_check(
			not g1.commander_support.crates.is_empty(),
			"commander_airdrop_repair: airdrop did not drop repair crate"
		)
		if not g1.commander_support.crates.is_empty() and tank1 != null:
			var crate = g1.commander_support.crates[0].node
			_check(
				crate.neutral_id == "commander:0:repair",
				"commander_airdrop_repair: unexpected crate neutral_id %s" % str(crate.neutral_id)
			)
			_check(
				tank1.manual_orders.submit(_orders_cls.target_order("collect_tactical", crate)),
				"commander_airdrop_repair: collect_tactical submit rejected for commander:0:repair"
			)
			for _i in 400:
				if tank1.hp > 40.0 and (not is_instance_valid(crate) or crate.consumed):
					break
				await physics_frame
			_check(
				tank1.hp > 40.0,
				"commander_airdrop_repair: damaged Tank was not healed by commander:0:repair"
			)
		_check(
			_gate.intercept(h1, {"kind": "surrender"}), "commander_airdrop_repair: surrender failed"
		)
		for _i in 30:
			if r1._finished:
				break
			await physics_frame
		_check(r1._finished, "commander_airdrop_repair: recorder did not finish")
		var path1 = r1.recording_path
		var hash1 = r1.last_hash
		current_scene = null
		g1.queue_free()
		await _frames(5)
		paused = false
		await _verify_replay_hash_parity(path1, hash1, "commander_airdrop_repair")
		created.append(path1)

	# Scenario B: Attack on enemy Frontier airdrop carrier ("commander:0:carrier")
	var pre_carrier = func(g):
		var h = g._get_human_player()
		var e = g.get_cached_group("players").filter(func(p): return p != h)[0]
		e.difficulty = 1
		var ehq = _unit_of(e, "CommandCenter")
		e.resource_a = 5000
		e.resource_b = 5000
		g.commander_support.state(e).started = true
		g.commander_support.state(e).left = 0.0
		var center = Vector3(g.map.size.x * 0.5, 0.0, g.map.size.y * 0.5)
		var toward_center = (center - ehq.global_position) * Vector3(1, 0, 1)
		var rpos = ehq.global_position + toward_center.normalized() * 19.0
		rpos.y = g.map.height_at(Vector2(rpos.x, rpos.z))
		var rocket = load(_factions.scene_path("bastion", "RocketInfantry")).instantiate()
		g._setup_and_spawn_unit(rocket, Transform3D(Basis(), rpos), h)
	var s2 = await _start_skirmish("bastion", "frontier", 886011, pre_carrier)
	var g2 = s2.game
	var r2 = s2.recorder
	if r2 != null:
		var h2 = g2._get_human_player()
		var rocket2 = _unit_of(h2, "RocketInfantry")
		var carrier = null
		for _i in 400:
			for rec in g2.commander_support.pending:
				if rec.kind == "airdrop" and is_instance_valid(rec.carrier):
					carrier = rec.carrier
					break
			if carrier != null:
				break
			await physics_frame
		_check(carrier != null, "commander_airdrop_carrier: enemy airdrop carrier did not spawn")
		if carrier != null and rocket2 != null:
			_check(
				carrier.neutral_id == "commander:0:carrier",
				(
					"commander_airdrop_carrier: unexpected carrier neutral_id %s"
					% str(carrier.neutral_id)
				)
			)
			_check(
				rocket2.manual_orders.submit(_orders_cls.target_order("attack", carrier)),
				"commander_airdrop_carrier: attack submit rejected for commander:0:carrier"
			)
			for _i in 120:
				if not is_instance_valid(carrier) or carrier.consumed or carrier.hp < 120.0:
					break
				await physics_frame
			_check(
				not is_instance_valid(carrier) or carrier.consumed or carrier.hp < 120.0,
				"commander_airdrop_carrier: RocketInfantry did not attack commander:0:carrier"
			)
		_check(
			_gate.intercept(h2, {"kind": "surrender"}),
			"commander_airdrop_carrier: surrender failed"
		)
		for _i in 30:
			if r2._finished:
				break
			await physics_frame
		_check(r2._finished, "commander_airdrop_carrier: recorder did not finish")
		var path2 = r2.recording_path
		var hash2 = r2.last_hash
		current_scene = null
		g2.queue_free()
		await _frames(5)
		paused = false
		await _verify_replay_hash_parity(path2, hash2, "commander_airdrop_carrier")
		created.append(path2)

	# Scenario C: Challenger r6 seed=886211 (2 RocketInfantry attack + force_attack on
	# "commander:0:carrier" with Frontier AI difficulty=1 near base -> zero Worker AI group error)
	var pre_carrier_r6 = func(g):
		var h = g._get_human_player()
		var e = g.get_cached_group("players").filter(func(p): return p != h)[0]
		e.difficulty = 1
		var ehq = _unit_of(e, "CommandCenter")
		e.resource_a = 5000
		e.resource_b = 5000
		g.commander_support.state(e).started = true
		g.commander_support.state(e).left = 0.0
		var center = Vector3(g.map.size.x * 0.5, 0.0, g.map.size.y * 0.5)
		var toward_center = (center - ehq.global_position) * Vector3(1, 0, 1)
		for idx in 2:
			var rpos = (
				ehq.global_position
				+ toward_center.normalized() * 19.0
				+ Vector3(float(idx) * 2.0, 0.0, 0.0)
			)
			rpos.y = g.map.height_at(Vector2(rpos.x, rpos.z))
			var rocket = load(_factions.scene_path("bastion", "RocketInfantry")).instantiate()
			g._setup_and_spawn_unit(rocket, Transform3D(Basis(), rpos), h)
	var s3 = await _start_skirmish("bastion", "frontier", 886211, pre_carrier_r6)
	var g3 = s3.game
	var r3 = s3.recorder
	if r3 != null:
		var h3 = g3._get_human_player()
		var rockets = g3.get_units().filter(
			func(u): return u.player == h3 and u.type == "RocketInfantry"
		)
		var carrier3 = null
		for _i in 400:
			for rec in g3.commander_support.pending:
				if rec.kind == "airdrop" and is_instance_valid(rec.carrier):
					carrier3 = rec.carrier
					break
			if carrier3 != null:
				break
			await physics_frame
		_check(carrier3 != null, "commander_airdrop_r6_886211: carrier did not spawn")
		if carrier3 != null and rockets.size() >= 2:
			_check(
				rockets[0].manual_orders.submit(_orders_cls.target_order("attack", carrier3)),
				"commander_airdrop_r6_886211: attack submit rejected"
			)
			_check(
				rockets[1].manual_orders.submit(_orders_cls.target_order("force_attack", carrier3)),
				"commander_airdrop_r6_886211: force_attack submit rejected"
			)
			for _i in 120:
				if not is_instance_valid(carrier3) or carrier3.consumed or carrier3.hp < 120.0:
					break
				await physics_frame
			_check(
				not is_instance_valid(carrier3) or carrier3.consumed or carrier3.hp < 120.0,
				"commander_airdrop_r6_886211: carrier was not damaged"
			)
		_check(
			_gate.intercept(h3, {"kind": "surrender"}),
			"commander_airdrop_r6_886211: surrender failed"
		)
		for _i in 30:
			if r3._finished:
				break
			await physics_frame
		_check(
			r3._finished and not r3._disabled and r3.error.is_empty(),
			"commander_airdrop_r6_886211: recorder aborted (%s)" % r3.error
		)
		var path3 = r3.recording_path
		var hash3 = r3.last_hash
		current_scene = null
		g3.queue_free()
		await _frames(5)
		paused = false
		await _verify_replay_hash_parity(path3, hash3, "commander_airdrop_r6_886211")
		if not path3.is_empty():
			created.append(path3)
	return created


func _verify_truncated_and_corrupt_footer_rejected(valid_replay_path: String) -> void:
	var archive = _replay_cls.new()
	_check(archive.open_read(valid_replay_path), "corrupt_replay: open_read failed")
	if archive.frames.size() < 2:
		archive.close()
		_check(false, "corrupt_replay: expected at least 2 frames in baseline replay")
		return
	var end_tick: int = archive.footer.tick
	var pid := OS.get_process_id()
	var trunc_path := "user://replays/test_truncated_%d.rtsreplay" % pid
	var bad_footer_path := "user://replays/test_bad_footer_%d.rtsreplay" % pid
	for p in [trunc_path, bad_footer_path]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))

	var trunc_copy = _replay_cls.new()
	_check(trunc_copy.begin(trunc_path, archive.header), "corrupt_replay: trunc begin failed")
	for idx in archive.records.size():
		var rec = archive.records[idx]
		if rec.kind == _replay_cls.HEADER or rec.kind == _replay_cls.FOOTER:
			continue
		if rec.kind == _replay_cls.FRAME and rec.tick == end_tick:
			continue
		trunc_copy.append(rec.kind, rec.tick, archive.read_record(idx))
	_check(
		trunc_copy.finish(archive.footer.tick, archive.footer.hash),
		"corrupt_replay: trunc finish failed"
	)

	var verifier = _verifier_cls.new()
	root.add_child(verifier)
	var trunc_report = await verifier.verify(self, trunc_path)
	paused = false
	_check(not trunc_report.get("ok", true), "truncated_end: verifier returned ok=true")
	_check(
		not str(trunc_report.get("error", "")).is_empty(),
		"truncated_end: verifier returned empty error"
	)
	_check(
		(
			verifier._commands.is_empty()
			and verifier._frames.is_empty()
			and verifier._archive._file == null
		),
		"truncated_end: verifier did not clear state/close archive on error"
	)

	var bad_copy = _replay_cls.new()
	_check(bad_copy.begin(bad_footer_path, archive.header), "corrupt_replay: bad begin failed")
	for idx in archive.records.size():
		var rec = archive.records[idx]
		if rec.kind == _replay_cls.HEADER or rec.kind == _replay_cls.FOOTER:
			continue
		bad_copy.append(rec.kind, rec.tick, archive.read_record(idx))
	var orig_hash: String = str(archive.footer.hash)
	var bad_char := "1" if orig_hash.begins_with("0") else "0"
	var bad_hash := bad_char + orig_hash.substr(1)
	_check(bad_copy.finish(archive.footer.tick, bad_hash), "corrupt_replay: bad finish failed")

	var bad_report = await verifier.verify(self, bad_footer_path)
	paused = false
	_check(not bad_report.get("ok", true), "bad_footer_hash: verifier returned ok=true")
	_check(
		not str(bad_report.get("error", "")).is_empty(),
		"bad_footer_hash: verifier returned empty error"
	)
	_check(
		(
			verifier._commands.is_empty()
			and verifier._frames.is_empty()
			and verifier._archive._file == null
		),
		"bad_footer_hash: verifier did not clear state/close archive on error"
	)
	verifier.queue_free()
	archive.close()
	for p in [trunc_path, bad_footer_path]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	await _frames(4)


func _drain_recorder_errors(logger) -> int:
	var count := 0
	logger.mutex.lock()
	var kept := []
	for msg in logger.messages:
		if str(msg).contains("LocalReplayRecorder aborted:"):
			count += 1
		else:
			kept.append(msg)
	logger.messages = kept
	logger.mutex.unlock()
	return count


func _verify_recorder_abort_on_builder_error(logger) -> void:
	# 1. Async _collect_packet failure path
	var s_async = await _start_skirmish("bastion", "frontier", 886099)
	var g_async = s_async.game
	var r_async = s_async.recorder
	_check(r_async != null, "abort_async: recorder missing")
	if r_async != null:
		var h_async = g_async._get_human_player()
		var staged_async: String = r_async.recording_path
		var part_async := staged_async + ".part"
		_check(
			not staged_async.is_empty() and FileAccess.file_exists(part_async),
			"abort_async: staged .part file missing"
		)
		h_async.resource_a = -1
		for _i in 25:
			if r_async._disabled and r_async._finished:
				break
			await physics_frame
		_check(
			r_async._disabled and r_async._finished,
			"abort_async: recorder did not abort after builder error"
		)
		_check(
			r_async.recording_path == "" and not r_async.error.is_empty(),
			"abort_async: recording_path not cleared or error empty"
		)
		_check(
			not g_async.has_meta("replay_recorder"),
			"abort_async: replay_recorder meta remained on game"
		)
		_check(
			not FileAccess.file_exists(staged_async) and not FileAccess.file_exists(part_async),
			"abort_async: .rtsreplay or .part file remained on disk"
		)
		_check(
			_drain_recorder_errors(logger) >= 1,
			"abort_async: expected LocalReplayRecorder push_error not logged"
		)
		h_async.resource_a = 100
		var tank = _unit_of(h_async, "Tank")
		_check(
			(
				tank != null
				and tank.manual_orders.submit(
					_orders_cls.point_order("move", tank.global_position + Vector3(4, 0, 0))
				)
			),
			"abort_async: offline manual_orders locked out after recorder abort"
		)
	current_scene = null
	g_async.queue_free()
	await _frames(5)
	paused = false

	# 2. Sync _commit_sync_frame failure path on surrender
	var s_sync = await _start_skirmish("bastion", "frontier", 886100)
	var g_sync = s_sync.game
	var r_sync = s_sync.recorder
	_check(r_sync != null, "abort_sync: recorder missing")
	if r_sync != null:
		var h_sync = g_sync._get_human_player()
		var e_sync = g_sync.get_cached_group("players").filter(func(p): return p != h_sync)[0]
		for _i in 20:
			if r_sync._task < 0:
				break
			await physics_frame
		var staged_sync: String = r_sync.recording_path
		var part_sync := staged_sync + ".part"
		_check(
			not staged_sync.is_empty() and FileAccess.file_exists(part_sync),
			"abort_sync: staged .part file missing"
		)
		h_sync.resource_a = -1
		g_sync.surrender(e_sync)
		for _i in 25:
			if r_sync._disabled and r_sync._finished:
				break
			await physics_frame
		_check(
			r_sync._disabled and r_sync._finished,
			"abort_sync: recorder did not abort on sync frame error"
		)
		_check(
			r_sync.recording_path == "" and not r_sync.error.is_empty(),
			"abort_sync: recording_path not cleared or error empty"
		)
		_check(
			not g_sync.has_meta("replay_recorder"),
			"abort_sync: replay_recorder meta remained on game"
		)
		_check(
			not FileAccess.file_exists(staged_sync) and not FileAccess.file_exists(part_sync),
			"abort_sync: .rtsreplay or .part file remained on disk"
		)
		_check(
			_drain_recorder_errors(logger) >= 1,
			"abort_sync: expected LocalReplayRecorder push_error not logged"
		)
	current_scene = null
	g_sync.queue_free()
	await _frames(5)
	paused = false


func _verify_replay_hash_parity(
	replay_path: String, final_live_hash: String, label: String
) -> void:
	var archive = _replay_cls.new()
	_check(archive.open_read(replay_path), label + ": open_read failed: " + archive.error)
	archive.close()
	var verifier = _verifier_cls.new()
	root.add_child(verifier)
	var report = await verifier.verify(self, replay_path)
	paused = false
	_check(
		report.get("ok", false),
		(
			"%s: ReplayVerifier failed: error=%s divergences=%d first=%s"
			% [
				label,
				str(report.get("error", "")),
				int(report.get("divergences", -1)),
				str(report.get("first_divergence", {}))
			]
		)
	)
	_check(
		report.get("final_hash", "") == final_live_hash,
		(
			"%s: ReplayVerifier final_hash != live_hash (%s vs %s)"
			% [label, str(report.get("final_hash", "")), final_live_hash]
		)
	)
	verifier.queue_free()
	await _frames(4)


func _verify_intercept_action_parity() -> Array:
	var created := []
	var pre_setup = func(g):
		var h = g._get_human_player()
		var e = g.get_cached_group("players").filter(func(p): return p != h)[0]
		var hq = _unit_of(h, "CommandCenter")
		if hq != null:
			var ref_pos = hq.global_position + Vector3(10.0, 0.0, 8.0)
			ref_pos.y = g.map.height_at(Vector2(ref_pos.x, ref_pos.z))
			var refinery = load("res://source/match/units/ForwardRefinery.tscn").instantiate()
			g._setup_and_spawn_unit(refinery, Transform3D(Basis(), ref_pos), h, false)
			var extra_worker = load(_factions.scene_path("bastion", "Worker")).instantiate()
			var wpos = hq.global_position + Vector3(6.0, 0.0, 6.0)
			wpos.y = g.map.height_at(Vector2(wpos.x, wpos.z))
			g._setup_and_spawn_unit(extra_worker, Transform3D(Basis(), wpos), h, false)
			var rbot = load(_factions.scene_path("bastion", "RepairRobot")).instantiate()
			var rpos = hq.global_position + Vector3(4.0, 0.0, 12.0)
			rpos.y = g.map.height_at(Vector2(rpos.x, rpos.z))
			g._setup_and_spawn_unit(rbot, Transform3D(Basis(), rpos), h, false)
			var damaged_tank = load(_factions.scene_path("bastion", "Tank")).instantiate()
			var dtpos = hq.global_position + Vector3(10.0, 0.0, 14.0)
			dtpos.y = g.map.height_at(Vector2(dtpos.x, dtpos.z))
			g._setup_and_spawn_unit(damaged_tank, Transform3D(Basis(), dtpos), h, false)
			damaged_tank.hp = maxf(1.0, damaged_tank.hp_max * 0.5)
			var center = Vector3(g.map.size.x * 0.5, 0.0, g.map.size.y * 0.5)
			var toward_center = ((center - hq.global_position) * Vector3(1, 0, 1)).normalized()
			var epos = hq.global_position + toward_center * 16.0
			epos.y = g.map.height_at(Vector2(epos.x, epos.z))
			var observed_enemy = load(_factions.scene_path("frontier", "PowerPlant")).instantiate()
			g._setup_and_spawn_unit(observed_enemy, Transform3D(Basis(), epos), e, false)
		var tanks = h.live_units().filter(func(u): return u.type == "Tank")
		if not tanks.is_empty():
			tanks[0].global_position += Vector3(0.37, 0.0, 0.29)
		var workers = h.live_units().filter(func(u): return u.type == "Worker")
		if workers.size() >= 2:
			workers[0].resource_a = 4
			workers[1].resource_a = 4
	var started = await _start_skirmish("bastion", "frontier", 886301, pre_setup)
	var game = started.game
	var recorder = started.recorder
	if recorder == null:
		current_scene = null
		game.queue_free()
		await _frames(4)
		return created
	var human = game._get_human_player()
	var enemy = game.get_cached_group("players").filter(func(p): return p != human)[0]
	var hq = _unit_of(human, "CommandCenter")
	var refinery = _unit_of(human, "ForwardRefinery")
	var tanks = human.live_units().filter(func(u): return u.type == "Tank")
	var workers = human.live_units().filter(func(u): return u.type == "Worker")
	var enemy_plants = enemy.live_units().filter(func(u): return u.type == "PowerPlant")
	var enemy_tank = enemy_plants[-1] if not enemy_plants.is_empty() else null
	_check(
		(
			hq != null
			and refinery != null
			and refinery.is_constructed()
			and tanks.size() >= 2
			and workers.size() >= 3
			and enemy_tank != null
		),
		"intercept_action: missing setup entities"
	)
	if tanks.size() >= 2 and workers.size() >= 3 and hq != null and refinery != null:
		var patrol_cls = load("res://source/match/units/actions/Patrolling.gd")
		var harvest_cls = load(
			"res://source/match/units/actions/CollectingResourcesSequentially.gd"
		)
		var moving_cls = load("res://source/match/units/actions/Moving.gd")
		var attack_cls = load("res://source/match/units/actions/AutoAttacking.gd")

		var patrol = patrol_cls.new(tanks[0].global_position + Vector3(5.1234, 0.0, 2.4567))
		tanks[0].issue_manual_order(patrol)
		_check(tanks[0].action == patrol, "intercept_action: Patrolling identity not preserved")
		_check(
			patrol.destination == patrol.endpoint,
			"intercept_action: Patrolling endpoint not synced to quantized destination"
		)

		workers[0].issue_manual_order(harvest_cls.new(hq))
		_check(
			workers[0].action != null and workers[0].action.get_script() == harvest_cls,
			"intercept_action: CollectingResourcesSequentially(hq) failed"
		)

		workers[1].issue_manual_order(harvest_cls.new(refinery))
		_check(
			(
				workers[1].action != null
				and workers[1].action.get_script() == harvest_cls
				and workers[1].manual_orders.current.is_empty()
			),
			"intercept_action: CollectingResourcesSequentially(ForwardRefinery) failed"
		)

		workers[2].issue_manual_order(moving_cls.new(Vector3(-50.0, 0.0, -50.0)))
		_check(
			workers[2].action == null and workers[2].manual_orders.current.is_empty(),
			"intercept_action: out-of-bounds Moving executed locally unrecorded"
		)

		if enemy_tank != null:
			var forced = attack_cls.new(enemy_tank, true)
			tanks[1].issue_manual_order(forced)
			_check(
				tanks[1].action == forced and forced.force_attack,
				"intercept_action: AutoAttacking(force_attack=true) not preserved"
			)

		_check(
			not workers[0].manual_orders.submit(_orders_cls.target_order("gather", refinery), true),
			"intercept_action: Shift-gather on ForwardRefinery (busy) was accepted"
		)
		_check(
			workers[0].manual_orders.pending.is_empty(),
			"intercept_action: rejected Shift-gather mutated busy worker pending queue"
		)
		_check(
			not workers[2].manual_orders.submit(_orders_cls.target_order("gather", refinery), true),
			"intercept_action: Shift-gather on ForwardRefinery (idle) was accepted"
		)
		_check(
			(
				workers[2].action == null
				and workers[2].manual_orders.current.is_empty()
				and workers[2].manual_orders.pending.is_empty()
			),
			"intercept_action: rejected Shift-gather mutated idle worker state"
		)

		var rbot = _unit_of(human, "RepairRobot")
		var damaged_tank = tanks[-1] if tanks.size() >= 3 else null
		_check(
			rbot != null and damaged_tank != null,
			"intercept_action: missing RepairRobot or damaged Tank"
		)
		if rbot != null and damaged_tank != null:
			var pre_move = moving_cls.new(rbot.global_position + Vector3(3.0, 0.0, 0.0))
			rbot.issue_manual_order(pre_move)
			await _frames(3)
			var repairing_cls = load("res://source/match/units/actions/Repairing.gd")
			var repair_action = repairing_cls.new(damaged_tank, false)
			rbot.issue_manual_order(repair_action)
			_check(
				rbot.action == repair_action,
				"intercept_action: Repairing(damaged_tank, false) identity not preserved"
			)

	await _frames(40)
	_check(_gate.intercept(human, {"kind": "surrender"}), "intercept_action: surrender failed")
	for _i in 30:
		if recorder._finished:
			break
		await physics_frame
	_check(
		recorder._finished and not recorder._disabled and recorder.error.is_empty(),
		"intercept_action: recorder aborted (%s)" % recorder.error
	)
	var replay_path: String = recorder.recording_path
	var final_hash: String = recorder.last_hash
	current_scene = null
	game.queue_free()
	await _frames(5)
	paused = false
	if not replay_path.is_empty():
		var archive = _replay_cls.new()
		_check(archive.open_read(replay_path), "intercept_action: open_read failed")
		var orders_seen := []
		for i in archive.records.size():
			if archive.records[i].kind == _replay_cls.COMMAND:
				var cmd = archive.read_record(i)
				var intent = cmd.get("intent", {})
				if intent.get("kind", "") == "order":
					orders_seen.append(intent.get("order", ""))
		archive.close()
		_check(
			"force_attack" in orders_seen,
			"intercept_action: force_attack order was not recorded (%s)" % str(orders_seen)
		)
		_check(
			"patrol" in orders_seen and "gather" in orders_seen,
			"intercept_action: patrol or gather order missing (%s)" % str(orders_seen)
		)
		await _verify_replay_hash_parity(replay_path, final_hash, "intercept_action_parity")
		created.append(replay_path)
	return created


func _verify_frontier_mercenary_ai_parity() -> Array:
	var created := []
	var pre_merc = func(g):
		var h = g._get_human_player()
		var e = g.get_cached_group("players").filter(func(p): return p != h)[0]
		e.difficulty = 1
		var ehq = _unit_of(e, "CommandCenter")
		if ehq != null:
			var roles = ["MercenaryWarden", "MercenaryRanger", "MercenaryLancer"]
			for idx in roles.size():
				var pos = ehq.global_position + Vector3(6.0 + float(idx) * 2.0, 0.0, 4.0)
				pos.y = g.map.height_at(Vector2(pos.x, pos.z))
				var merc = load(_factions.scene_path("bastion", roles[idx])).instantiate()
				g._setup_and_spawn_unit(merc, Transform3D(Basis(), pos), e)
	var started = await _start_skirmish("bastion", "frontier", 886302, pre_merc)
	var game = started.game
	var recorder = started.recorder
	if recorder == null:
		current_scene = null
		game.queue_free()
		await _frames(4)
		return created
	var human = game._get_human_player()
	await _frames(90)
	_check(
		_gate.intercept(human, {"kind": "surrender"}), "frontier_mercenary_ai_d1: surrender failed"
	)
	for _i in 30:
		if recorder._finished:
			break
		await physics_frame
	_check(
		recorder._finished and not recorder._disabled and recorder.error.is_empty(),
		"frontier_mercenary_ai_d1: recorder aborted (%s)" % recorder.error
	)
	var replay_path: String = recorder.recording_path
	var final_hash: String = recorder.last_hash
	current_scene = null
	game.queue_free()
	await _frames(5)
	paused = false
	if not replay_path.is_empty():
		await _verify_replay_hash_parity(replay_path, final_hash, "frontier_mercenary_ai_d1")
		created.append(replay_path)
	return created


func _verify_mixed_mercenary_ai_parity() -> Array:
	var created := []
	var factions := ["bastion", "frontier", "helix"]
	var roles := [
		"MercenaryWarden", "MercenaryRanger", "MercenaryLancer", "Infantry", "Tank", "Worker"
	]
	for f_idx in factions.size():
		var faction: String = factions[f_idx]
		for diff: int in [0, 1, 2]:
			var seed_val: int = 886500 + f_idx * 10 + diff
			var pre_merc = func(g):
				var h = g._get_human_player()
				var e = g.get_cached_group("players").filter(func(p): return p != h)[0]
				e.difficulty = diff
				var ehq = _unit_of(e, "CommandCenter")
				if ehq != null:
					var center = Vector3(g.map.size.x * 0.5, 0.0, g.map.size.y * 0.5)
					var toward = ((center - ehq.global_position) * Vector3(1, 0, 1)).normalized()
					var lat = Vector3(-toward.z, 0.0, toward.x)
					for idx in roles.size():
						var pos = (
							ehq.global_position + toward * 8.0 + lat * (float(idx) * 2.0 - 5.0)
						)
						pos.y = g.map.height_at(Vector2(pos.x, pos.z))
						var unit = load(_factions.scene_path(faction, roles[idx])).instantiate()
						g._setup_and_spawn_unit(unit, Transform3D(Basis(), pos), e)
			var label := "mixed_mercenary_ai_%s_d%d" % [faction, diff]
			var started = await _start_skirmish("bastion", faction, seed_val, pre_merc, diff)
			var game = started.game
			var recorder = started.recorder
			if recorder == null:
				current_scene = null
				game.queue_free()
				await _frames(4)
				continue
			var human = game._get_human_player()
			await _frames(120)
			_check(_gate.intercept(human, {"kind": "surrender"}), label + ": surrender failed")
			for _i in 30:
				if recorder._finished:
					break
				await physics_frame
			_check(
				recorder._finished and not recorder._disabled and recorder.error.is_empty(),
				"%s: recorder aborted (%s)" % [label, recorder.error]
			)
			var replay_path: String = recorder.recording_path
			var final_hash: String = recorder.last_hash
			current_scene = null
			game.queue_free()
			await _frames(5)
			paused = false
			if not replay_path.is_empty():
				await _verify_replay_hash_parity(replay_path, final_hash, label)
				created.append(replay_path)
	return created


func _verify_tactical_pause_order_parity() -> Array:
	var created := []
	var moving_cls = load("res://source/match/units/actions/Moving.gd")
	var repairing_cls = load("res://source/match/units/actions/Repairing.gd")

	# Case 1: Mid-match Tactical Pause -> move, gather, patrol, issue_manual_order,
	# DirectOrders.commit -> unpause parity.
	var pre_pause = func(g):
		var h = g._get_human_player()
		var hq = _unit_of(h, "CommandCenter")
		if hq != null:
			for idx in 2:
				var pos = hq.global_position + Vector3(-4.0 + float(idx) * 3.0, 0.0, 10.0)
				pos.y = g.map.height_at(Vector2(pos.x, pos.z))
				var extra_tank = load(_factions.scene_path("bastion", "Tank")).instantiate()
				g._setup_and_spawn_unit(extra_tank, Transform3D(Basis(), pos), h, false)
		var workers = h.live_units().filter(func(u): return u.type == "Worker")
		if not workers.is_empty():
			workers[0].resource_a = 4
	var started = await _start_skirmish("bastion", "frontier", 889011, pre_pause)
	var game = started.game
	var recorder = started.recorder
	if recorder != null:
		var human = game._get_human_player()
		var hq = _unit_of(human, "CommandCenter")
		var tanks = human.live_units().filter(func(u): return u.type == "Tank")
		var workers = human.live_units().filter(func(u): return u.type == "Worker")
		_check(
			hq != null and tanks.size() >= 4 and not workers.is_empty(),
			"tactical_pause: missing expected units"
		)
		await _frames(6)
		game.hud._toggle_pause()
		_check(paused and game.hud._pause_owned, "tactical_pause: _toggle_pause did not pause")
		await process_frame
		if tanks.size() >= 4 and not workers.is_empty() and hq != null:
			_check(
				tanks[0].manual_orders.submit(
					_orders_cls.point_order("move", tanks[0].global_position + Vector3(6, 0, 0))
				),
				"tactical_pause: move submit failed"
			)
			_check(
				(
					tanks[0].manual_orders.pending.size() == 1
					and tanks[0].manual_orders.current.is_empty()
				),
				"tactical_pause: paused move did not remain queued in pending"
			)
			_check(
				workers[0].manual_orders.submit(_orders_cls.target_order("gather", hq)),
				"tactical_pause: gather submit failed"
			)
			_check(
				tanks[1].manual_orders.submit(
					_orders_cls.point_order("patrol", tanks[1].global_position + Vector3(6, 0, 2))
				),
				"tactical_pause: patrol submit failed"
			)
			tanks[2].issue_manual_order(moving_cls.new(tanks[2].global_position + Vector3(5, 0, 2)))
			_check(
				tanks[2].manual_orders.pending.size() == 1,
				"tactical_pause: issue_manual_order(Moving) did not queue while paused"
			)
			root.get_node("MatchSignals").deselect_all_units.emit()
			tanks[3].get_node("Selection").select()
			await process_frame
			game.hud.direct_orders.arm("move")
			_check(
				game.hud.direct_orders.commit(
					tanks[3].global_position + Vector3(6, 0, 0), null, false
				),
				"tactical_pause: DirectOrders.commit failed"
			)
			_check(
				tanks[3].manual_orders.pending.size() == 1,
				"tactical_pause: DirectOrders.commit did not queue while paused"
			)
		await _frames(3)
		game.hud._toggle_pause()
		_check(not paused, "tactical_pause: _toggle_pause did not resume")
		await _frames(24)
		_check(_gate.intercept(human, {"kind": "surrender"}), "tactical_pause: surrender failed")
		for _i in 30:
			if recorder._finished:
				break
			await physics_frame
		_check(
			recorder._finished and not recorder._disabled and recorder.error.is_empty(),
			"tactical_pause: recorder aborted (%s)" % recorder.error
		)
		var replay_path: String = recorder.recording_path
		var final_hash: String = recorder.last_hash
		current_scene = null
		game.queue_free()
		await _frames(5)
		paused = false
		if not replay_path.is_empty():
			await _verify_replay(replay_path, final_hash, ["order", "surrender"], "tactical_pause")
			created.append(replay_path)
	else:
		current_scene = null
		game.queue_free()
		await _frames(4)
		paused = false

	# Case 2: Same-frame unpause + same-tick append + Repairing + ForwardRefinery gather.
	var pre_edge = func(g):
		var h = g._get_human_player()
		var hq = _unit_of(h, "CommandCenter")
		if hq != null:
			var ref_pos = hq.global_position + Vector3(10.0, 0.0, 8.0)
			ref_pos.y = g.map.height_at(Vector2(ref_pos.x, ref_pos.z))
			var ref = load("res://source/match/units/ForwardRefinery.tscn").instantiate()
			g._setup_and_spawn_unit(ref, Transform3D(Basis(), ref_pos), h, false)
		var dtank = _unit_of(h, "Tank")
		if dtank != null:
			dtank.hp = maxf(1.0, dtank.hp_max * 0.5)
		var w = _unit_of(h, "Worker")
		if w != null:
			w.resource_a = 4
	var started_edge = await _start_skirmish("bastion", "frontier", 889012, pre_edge)
	var g2 = started_edge.game
	var r2 = started_edge.recorder
	if r2 != null:
		var h2 = g2._get_human_player()
		var t2 = _unit_of(h2, "Tank")
		var w2 = _unit_of(h2, "Worker")
		var rbot2 = _unit_of(h2, "RepairRobot")
		var ref2 = _unit_of(h2, "ForwardRefinery")
		await _frames(6)
		g2.hud._toggle_pause()
		if t2 != null:
			t2.manual_orders.submit(
				_orders_cls.point_order("move", t2.global_position + Vector3(6, 0, 0)), false
			)
		if rbot2 != null and t2 != null:
			rbot2.issue_manual_order(repairing_cls.new(t2, false))
		if w2 != null and ref2 != null:
			w2.manual_orders.submit(_orders_cls.target_order("gather", ref2))
		g2.hud._toggle_pause()
		if t2 != null:
			t2.manual_orders.submit(
				_orders_cls.point_order("attack_move", t2.global_position + Vector3(6, 0, 6)), true
			)
		await _frames(24)
		_check(_gate.intercept(h2, {"kind": "surrender"}), "tactical_pause_edge: surrender failed")
		for _i in 30:
			if r2._finished:
				break
			await physics_frame
		_check(
			r2._finished and not r2._disabled and r2.error.is_empty(),
			"tactical_pause_edge: recorder aborted (%s)" % r2.error
		)
		var path2: String = r2.recording_path
		var hash2: String = r2.last_hash
		current_scene = null
		g2.queue_free()
		await _frames(5)
		paused = false
		if not path2.is_empty():
			await _verify_replay_hash_parity(path2, hash2, "tactical_pause_edge")
			created.append(path2)
	else:
		current_scene = null
		g2.queue_free()
		await _frames(4)
		paused = false

	return created


func _run_2v2_surrender_parity_case(
	match_seed: int, wait_ticks: int, await_idle: bool, with_prod_completion: bool, label: String
) -> String:
	var constants = root.get_node("Constants")
	var settings = _match_settings_cls.new()
	settings.skirmish = true
	settings.advanced_start = true
	settings.map_path = "res://source/match/maps/PlainAndSimple.tscn"
	settings.visibility = settings.Visibility.FULL
	settings.starting_resources_multiplier = 4
	settings.match_seed = match_seed
	var factions_2v2 := ["bastion", "helix", "frontier", "bastion"]
	for idx in 4:
		var side = _player_settings_cls.new()
		side.controller = (
			constants.PlayerType.HUMAN if idx == 0 else constants.PlayerType.SIMPLE_CLAIRVOYANT_AI
		)
		side.faction = factions_2v2[idx]
		side.difficulty = 1
		side.team = 0 if idx < 2 else 1
		side.spawn_index = idx
		side.color = constants.Player.COLORS[idx]
		settings.players.append(side)
	var g2v2 = _skirmish_scene.instantiate()
	g2v2.settings = settings
	g2v2.map = load(settings.map_path).instantiate()
	root.add_child(g2v2)
	current_scene = g2v2
	var cam = g2v2.get_node_or_null("IsometricCamera3D")
	if cam != null:
		cam.set_physics_process(false)
	var r2v2 = g2v2.get_meta("replay_recorder", null)
	_check(r2v2 != null, "%s: Match did not attach LocalReplayRecorder" % label)
	var path_2v2 := ""
	if r2v2 != null:
		for _i in 180:
			if r2v2._started:
				break
			await physics_frame
		_check(r2v2._started, "%s: LocalReplayRecorder did not start" % label)
		var h2v2 = g2v2._get_human_player()
		if with_prod_completion:
			var barracks = _unit_of(h2v2, "Barracks")
			_check(
				barracks != null and barracks.production_queue != null, "%s: no Barracks" % label
			)
			if barracks != null and barracks.production_queue != null:
				barracks.production_queue.produce(load(_factions.scene_path("bastion", "Infantry")))
				await physics_frame
				var q = barracks.production_queue._queue
				var steps := 0
				while not q.is_empty() and q[0].time_left > (1.0 / 60.0) * 1.1 and steps < 600:
					await physics_frame
					steps += 1
				_check(not q.is_empty(), "%s: production completed prematurely" % label)
		else:
			await _frames(wait_ticks)
		if await_idle:
			await process_frame
		_check(_gate.intercept(h2v2, {"kind": "surrender"}), "%s: surrender failed" % label)
		await _frames(65)
		_check(
			not r2v2._disabled and r2v2.error.is_empty(),
			"%s: recorder aborted (%s)" % [label, r2v2.error]
		)
		path_2v2 = r2v2.recording_path
		current_scene = null
		g2v2.queue_free()
		await _frames(5)
		paused = false
		if not path_2v2.is_empty():
			var arch = _replay_cls.new()
			_check(arch.open_read(path_2v2), "%s: open_read failed" % label)
			var hash_2v2: String = str(arch.footer.get("hash", ""))
			arch.close()
			_check(not hash_2v2.is_empty(), "%s: missing footer hash" % label)
			await _verify_replay_hash_parity(path_2v2, hash_2v2, label)
	else:
		current_scene = null
		g2v2.queue_free()
		await _frames(4)
		paused = false
	return path_2v2


func _verify_2v2_surrender_and_combined_actions_parity() -> Array:
	var created := []

	# Case 1: 4-player 2v2 mid-match human surrender (physics_frame, idle process_frame,
	# tick 120, and ProductionQueue completing on cmd_tick) while ally & enemies continue.
	for spec in [
		[994001, 80, false, false, "2v2_with_surrender"],
		[994001, 80, true, false, "2v2_with_surrender_idle_t80"],
		[994001, 120, true, false, "2v2_with_surrender_idle_t120"],
		[994001, 80, true, true, "2v2_with_surrender_idle_prod"]
	]:
		var replay_path = await _run_2v2_surrender_parity_case(
			spec[0], spec[1], spec[2], spec[3], spec[4]
		)
		if not replay_path.is_empty():
			created.append(replay_path)

	# Case 2: Combined Frontier/Bastion actions (Garrisoning + DroneDive + CrackRig + TacticalCargo).
	var pre_comb = func(g):
		var h = g._get_human_player()
		var hq = _unit_of(h, "CommandCenter")
		if hq != null:
			var center = Vector3(g.map.size.x * 0.5, 0.0, g.map.size.y * 0.5)
			var toward = ((center - hq.global_position) * Vector3(1, 0, 1)).normalized()
			var lat = Vector3(-toward.z, 0.0, toward.x)
			for spec in [
				["AdvancedTank", toward * 8.0 + lat * 4.0],
				["CrackRig", toward * 9.0 - lat * 4.0],
				["Drone", toward * 10.0]
			]:
				var pos = hq.global_position + spec[1]
				pos.y = g.map.height_at(Vector2(pos.x, pos.z))
				var u = load(_factions.scene_path("frontier", spec[0])).instantiate()
				g._setup_and_spawn_unit(u, Transform3D(Basis(), pos), h, false)
			var crate_pos = hq.global_position + toward * 6.0 + lat * 6.0
			crate_pos.y = g.map.height_at(Vector2(crate_pos.x, crate_pos.z))
			var crate = g.commander_support._cargo(
				"commander:0:repair", "commander:0", "repair", h, crate_pos, 30.0
			)
			g.commander_support.crates.append({"node": crate, "left": 60.0})
		var dtank = _unit_of(h, "Tank")
		if dtank != null:
			dtank.hp = maxf(1.0, dtank.hp_max * 0.5)
	var started_comb = await _start_skirmish("frontier", "bastion", 992002, pre_comb)
	var gc = started_comb.game
	var rc = started_comb.recorder
	if rc != null:
		var hc = gc._get_human_player()
		var ec = gc.get_cached_group("players").filter(func(p): return p != hc)[0]
		var infantry = _unit_of(hc, "Infantry")
		var rig = _unit_of(hc, "AdvancedTank")
		var crack = _unit_of(hc, "CrackRig")
		var drone = _unit_of(hc, "Drone")
		var tank = _unit_of(hc, "Tank")
		var ehq = _unit_of(ec, "CommandCenter")
		var crate = (
			gc.commander_support.crates[0].node
			if not gc.commander_support.crates.is_empty()
			else null
		)
		await _frames(6)
		if infantry != null and rig != null:
			_check(
				infantry.manual_orders.submit(_orders_cls.target_order("garrison", rig)),
				"c2b_subset_all: garrison submit failed"
			)
		if drone != null and ehq != null:
			var auto_attack_cls = load("res://source/match/units/actions/AutoAttacking.gd")
			drone.issue_manual_order(auto_attack_cls.new(ehq))
		if crack != null:
			_check(
				_gate.intercept(
					crack,
					{"kind": "refiner_config", "unit_ids": [_gate.id_for(crack)], "op": "deploy"}
				),
				"c2b_subset_all: CrackRig deploy failed"
			)
		if tank != null and is_instance_valid(crate):
			_check(
				tank.manual_orders.submit(_orders_cls.target_order("collect_tactical", crate)),
				"c2b_subset_all: collect_tactical submit failed"
			)
		await _frames(190)
		_check(_gate.intercept(hc, {"kind": "surrender"}), "c2b_subset_all: surrender failed")
		for _i in 30:
			if rc._finished:
				break
			await physics_frame
		_check(
			rc._finished and not rc._disabled and rc.error.is_empty(),
			"c2b_subset_all: recorder aborted (%s)" % rc.error
		)
		var path_c: String = rc.recording_path
		var hash_c: String = rc.last_hash
		current_scene = null
		gc.queue_free()
		await _frames(5)
		paused = false
		if not path_c.is_empty():
			await _verify_replay_hash_parity(path_c, hash_c, "c2b_subset_all")
			created.append(path_c)
	else:
		current_scene = null
		gc.queue_free()
		await _frames(4)
		paused = false

	return created


func _verify_paused_end_and_2v2_paused_surrender_parity() -> Array:
	var created := []
	var paused_end_specs := [
		["pause_no_orders_surrender_while_paused", 889201, 7, false, true, ["surrender"]],
		["pause_order_surrender_while_paused", 889202, 7, true, true, ["order", "surrender"]],
		["pause_order_shutdown_while_paused", 889203, 7, true, false, ["order"]],
		[
			"pause_interval_6_order_surrender_while_paused",
			889204,
			5,
			true,
			true,
			["order", "surrender"]
		]
	]
	for spec in paused_end_specs:
		var label: String = spec[0]
		var seed_val: int = spec[1]
		var wait_ticks: int = spec[2]
		var issue_order: bool = spec[3]
		var do_surrender: bool = spec[4]
		var expected_kinds: Array = spec[5]
		var started = await _start_skirmish("bastion", "frontier", seed_val)
		var g = started.game
		var r = started.recorder
		if r != null:
			var h = g._get_human_player()
			var tank = _unit_of(h, "Tank")
			await _frames(wait_ticks)
			g.hud._toggle_pause()
			_check(paused and g.hud._pause_owned, label + ": _toggle_pause did not pause")
			await physics_frame
			if issue_order and tank != null:
				_check(
					tank.manual_orders.submit(
						_orders_cls.point_order("move", tank.global_position + Vector3(6, 0, 0))
					),
					label + ": move submit failed"
				)
				await physics_frame
			if do_surrender:
				_check(_gate.intercept(h, {"kind": "surrender"}), label + ": surrender failed")
				await physics_frame
			r.shutdown()
			_check(
				r._finished and not r._disabled and r.error.is_empty(),
				"%s: recorder aborted (%s)" % [label, r.error]
			)
			var rpath: String = r.recording_path
			var rhash: String = r.last_hash
			current_scene = null
			g.queue_free()
			await _frames(5)
			paused = false
			if not rpath.is_empty():
				await _verify_replay(rpath, rhash, expected_kinds, label)
				created.append(rpath)
		else:
			current_scene = null
			g.queue_free()
			await _frames(4)
			paused = false

	# Early-exit ticks 1..5 no-orders shutdown (paused & unpaused) and non-interval paused finish.
	for early_spec in [
		["t1_paused_no_orders_shutdown", 889205, 0, true],
		["t3_paused_no_orders_shutdown", 889206, 2, true],
		["t1_unpaused_no_orders_shutdown", 889207, 0, false]
	]:
		var e_label: String = early_spec[0]
		var e_seed: int = early_spec[1]
		var e_wait: int = early_spec[2]
		var e_pause: bool = early_spec[3]
		var started_early = await _start_skirmish("bastion", "frontier", e_seed)
		var ge = started_early.game
		var re = started_early.recorder
		if re != null:
			if e_wait > 0:
				await _frames(e_wait)
			if e_pause:
				ge.hud._toggle_pause()
				_check(paused and ge.hud._pause_owned, e_label + ": _toggle_pause did not pause")
				await physics_frame
			_check(
				re.tick >= 1 and re.tick <= 5,
				"%s: expected tick in 1..5, got %d" % [e_label, re.tick]
			)
			re.shutdown()
			_check(
				re._finished and not re._disabled and re.error.is_empty(),
				"%s: recorder aborted (%s)" % [e_label, re.error]
			)
			_check(re.tick == 0, "%s: expected clamped tick 0, got %d" % [e_label, re.tick])
			var e_path: String = re.recording_path
			var e_hash: String = re.last_hash
			current_scene = null
			ge.queue_free()
			await _frames(5)
			paused = false
			if not e_path.is_empty():
				await _verify_replay(e_path, e_hash, [], e_label)
				created.append(e_path)
		else:
			current_scene = null
			ge.queue_free()
			await _frames(4)
			paused = false

	var started_fin = await _start_skirmish("bastion", "frontier", 889208)
	var gf = started_fin.game
	var rf = started_fin.recorder
	if rf != null:
		await _frames(6)
		gf.hud._toggle_pause()
		_check(
			paused and gf.hud._pause_owned,
			"t7_paused_finished_no_orders: _toggle_pause did not pause"
		)
		await physics_frame
		_check(rf.tick == 7, "t7_paused_finished_no_orders: expected tick 7, got %d" % rf.tick)
		gf.finished = true
		for _i in 30:
			if rf._finished:
				break
			await physics_frame
		_check(
			rf._finished and not rf._disabled and rf.error.is_empty(),
			"t7_paused_finished_no_orders: recorder aborted (%s)" % rf.error
		)
		_check(
			rf.tick == 7, "t7_paused_finished_no_orders: expected finished tick 7, got %d" % rf.tick
		)
		var f_path: String = rf.recording_path
		var f_hash: String = rf.last_hash
		current_scene = null
		gf.queue_free()
		await _frames(5)
		paused = false
		if not f_path.is_empty():
			var f_arch = _replay_cls.new()
			_check(
				f_arch.open_read(f_path),
				"t7_paused_finished_no_orders: open_read failed: " + f_arch.error
			)
			_check(
				f_arch.footer.get("post_rvo", false) == true,
				"t7_paused_finished_no_orders: expected footer post_rvo=true"
			)
			f_arch.close()
			await _verify_replay(f_path, f_hash, [], "t7_paused_finished_no_orders")
			created.append(f_path)
	else:
		current_scene = null
		gf.queue_free()
		await _frames(4)
		paused = false

	# 2v2 continuing match: pause -> order + surrender while paused -> wait -> unpause -> continue.
	var constants = root.get_node("Constants")
	var settings = _match_settings_cls.new()
	settings.skirmish = true
	settings.advanced_start = true
	settings.map_path = "res://source/match/maps/PlainAndSimple.tscn"
	settings.visibility = settings.Visibility.FULL
	settings.starting_resources_multiplier = 4
	settings.match_seed = 994101
	var factions_2v2 := ["bastion", "helix", "frontier", "bastion"]
	for idx in 4:
		var side = _player_settings_cls.new()
		side.controller = (
			constants.PlayerType.HUMAN if idx == 0 else constants.PlayerType.SIMPLE_CLAIRVOYANT_AI
		)
		side.faction = factions_2v2[idx]
		side.difficulty = 1
		side.team = 0 if idx < 2 else 1
		side.spawn_index = idx
		side.color = constants.Player.COLORS[idx]
		settings.players.append(side)
	var g2v2 = _skirmish_scene.instantiate()
	g2v2.settings = settings
	g2v2.map = load(settings.map_path).instantiate()
	root.add_child(g2v2)
	current_scene = g2v2
	var cam = g2v2.get_node_or_null("IsometricCamera3D")
	if cam != null:
		cam.set_physics_process(false)
	var r2v2 = g2v2.get_meta("replay_recorder", null)
	_check(
		r2v2 != null, "2v2_pause_surrender_then_unpause: Match did not attach LocalReplayRecorder"
	)
	if r2v2 != null:
		for _i in 180:
			if r2v2._started:
				break
			await physics_frame
		_check(r2v2._started, "2v2_pause_surrender_then_unpause: LocalReplayRecorder did not start")
		var h2v2 = g2v2._get_human_player()
		var t2v2 = _unit_of(h2v2, "Tank")
		await _frames(80)
		g2v2.hud._toggle_pause()
		await physics_frame
		if t2v2 != null:
			_check(
				t2v2.manual_orders.submit(
					_orders_cls.point_order("move", t2v2.global_position + Vector3(6, 0, 0))
				),
				"2v2_pause_surrender_then_unpause: move failed"
			)
			await physics_frame
		_check(
			_gate.intercept(h2v2, {"kind": "surrender"}),
			"2v2_pause_surrender_then_unpause: surrender failed"
		)
		await physics_frame
		g2v2.hud._toggle_pause()
		await _frames(65)
		_check(
			not r2v2._disabled and r2v2.error.is_empty(),
			"2v2_pause_surrender_then_unpause: recorder aborted (%s)" % r2v2.error
		)
		var p2v2: String = r2v2.recording_path
		current_scene = null
		g2v2.queue_free()
		await _frames(5)
		paused = false
		if not p2v2.is_empty():
			var arch = _replay_cls.new()
			_check(arch.open_read(p2v2), "2v2_pause_surrender_then_unpause: open_read failed")
			var h_end: String = str(arch.footer.get("hash", ""))
			arch.close()
			_check(not h_end.is_empty(), "2v2_pause_surrender_then_unpause: missing footer hash")
			await _verify_replay(
				p2v2, h_end, ["order", "surrender"], "2v2_pause_surrender_then_unpause"
			)
			created.append(p2v2)
	else:
		current_scene = null
		g2v2.queue_free()
		await _frames(4)
		paused = false

	return created


func _frames(count: int) -> void:
	for _i in count:
		await physics_frame


func _check(cond: bool, msg: String) -> void:
	if not cond:
		errors.append(msg)
