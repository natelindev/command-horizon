# gdlint: disable=duplicated-load
extends "res://tests/headless/Skirmish.gd"

## M6 Save Fidelity & Post-Restore Stability Regression Suite:
## 1. Relay Domination (victory_mode, relay_scores, _relay_drain_accum),
##    tactical_doctrine, handicap, and personality v24 save/restore round-trip.
## 2. Conquest mid-match save/restore retains ConquestMatchRuntime & conquest_modifiers
##    without doubling unit HP or shields.
## 3. GrenadeSystem overpressure mid-fuse v24 save/restore.
## 4. CampaignProgress unlocking mission 02 after mission 01 Victory across
##    bastion, helix, and frontier; SkirmishHUD.continue_campaign_to() not freeing root;
##    DirectOrders keypress safety when _get_human_player() == null.
## 5. All 16 CampaignCatalog.ORDER missions mid-mission v24 save/load round-trip
##    with 45 physics frames executed AFTER MatchRestore, asserting zero false Victory/Defeat.

var _snap_cls
var _schema_cls
var _restore_cls
var _catalog_cls
var _hub_cls
var _progress_cls
var _conquest_cls


func _run():
	factions = load("res://source/match/FactionCatalog.gd")
	constants = root.get_node("Constants")
	_snap_cls = load("res://source/match/saves/MatchSnapshot.gd")
	_schema_cls = load("res://source/match/saves/SnapshotSchema.gd")
	_restore_cls = load("res://source/match/saves/MatchRestore.gd")
	_catalog_cls = load("res://source/match/campaign/CampaignCatalog.gd")
	_hub_cls = load("res://source/match/campaign/CampaignHubState.gd")
	_progress_cls = load("res://source/match/campaign/CampaignProgress.gd")
	_conquest_cls = load("res://source/conquest/ConquestState.gd")
	root.get_node("SaveManager").autosaves_enabled = false

	await _test_relay_doctrine_handicap_personality_roundtrip()
	await _test_conquest_restore_no_doubling()
	await _test_grenade_overpressure_roundtrip()
	await _test_campaign_progress_continue_and_direct_orders()
	await _test_all_16_campaign_missions_restore_45_frames()

	for message in _errors:
		push_error(message)
	print("M6 save fidelity regression: %d failures" % _errors.size())
	await root.get_node("Globals").quit_game(0 if _errors.is_empty() else 1)


func _check(condition, message):
	if not condition:
		_errors.append(message)
		print("M6_CHECK_FAIL: " + str(message))
	return bool(condition)


func _cleanup_game(game):
	paused = false
	if is_instance_valid(game):
		game.queue_free()
		if game.is_inside_tree():
			await game.tree_exited
	await _frames(2)


func _capture_and_restore(game, label: String):
	paused = true
	var snap_builder = _snap_cls.new()
	var snap = snap_builder.capture(game)
	if not _check(
		snap != null and snap_builder.error.is_empty(),
		"%s: MatchSnapshot capture failed: %s" % [label, str(snap_builder.error)]
	):
		return null
	var schema = _schema_cls.new()
	if not _check(
		schema.validate(snap),
		"%s: SnapshotSchema validation failed: %s" % [label, str(schema.error)]
	):
		return null
	var res: Dictionary = await _restore_cls.new().restore(self, snap)
	if not _check(
		bool(res.get("ok", false)),
		"%s: MatchRestore failed: %s" % [label, str(res.get("error", ""))]
	):
		if is_instance_valid(res.get("game")):
			await _cleanup_game(res.get("game"))
		return null
	var restored: Node = res.get("game")
	if is_instance_valid(restored) and restored.get_node_or_null("IsometricCamera3D") != null:
		restored.get_node("IsometricCamera3D").set_physics_process(false)
	return restored


func _test_relay_doctrine_handicap_personality_roundtrip():
	var settings = _settings("bastion", "helix", true)
	settings.map_path = "res://source/match/maps/battlefields/AlpineRelayMap.tscn"
	settings.victory_mode = "relay_domination"
	settings.tactical_doctrine = "fortress_doctrine"
	settings.players[0].handicap = 1.25
	settings.players[1].personality = "blitzkrieg"
	var game = await _start(settings)
	await _frames(5)
	game.relay_scores = {0: 412, 1: 387}
	game._relay_drain_accum = 0.45

	var restored = await _capture_and_restore(game, "relay_doctrine")
	if restored == null:
		await _cleanup_game(game)
		return
	_check(
		str(restored.settings.victory_mode) == "relay_domination",
		"victory_mode lost on restore"
	)
	_check(
		str(restored.settings.tactical_doctrine) == "fortress_doctrine",
		"tactical_doctrine lost on restore"
	)
	_check(
		int(restored.relay_scores.get(0, -1)) == 412 and int(restored.relay_scores.get(1, -1)) == 387,
		"relay_scores lost on restore: " + str(restored.relay_scores)
	)
	_check(
		is_equal_approx(float(restored._relay_drain_accum), 0.45),
		"_relay_drain_accum lost on restore"
	)
	_check(
		is_equal_approx(float(restored.settings.players[0].handicap), 1.25),
		"player handicap lost on restore"
	)
	_check(
		str(restored.settings.players[1].personality) == "blitzkrieg",
		"AI personality lost on restore"
	)
	paused = false
	await _frames(15)
	_check(not restored.finished, "Relay Domination restored match finished prematurely")
	await _cleanup_game(restored)


func _test_conquest_restore_no_doubling():
	var tmp_meta := "user://m6_reg_conquest_meta.json"
	if FileAccess.file_exists(tmp_meta):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_meta))
	var cs = _conquest_cls.new()
	cs.start_run({"seed": 77123, "battalion": 2, "ascension": 2, "save_path": tmp_meta})
	cs.nodes[0]["mutator"] = "iron_carapace"
	cs.pick_decree("field_rations")
	cs.pick_decree("reactive_plates")
	cs.pick_decree("emergency_shielding")
	var game: Node = await cs.launch_current_node(self)
	if not _check(game != null, "Conquest launch_current_node failed"):
		return
	if game.get_node_or_null("IsometricCamera3D") != null:
		game.get_node("IsometricCamera3D").set_physics_process(false)
	await _frames(10)
	var human = game._get_human_player()
	var sample = null
	for u in human.live_units() if human != null else []:
		if is_instance_valid(u) and str(u.type) == "Tank":
			sample = u
			break
	_check(sample != null, "Expected Helix Tank in Conquest run")
	if sample == null:
		await _cleanup_game(game)
		return
	var pre_hp: float = float(sample.hp)
	var pre_hp_max: float = float(sample.hp_max)
	var pre_sh: float = float(sample.shields)
	var pre_sh_max: float = float(sample.shields_max)
	var pre_mods: Dictionary = game.get_meta("conquest_modifiers", {}).duplicate(true)

	var restored = await _capture_and_restore(game, "conquest_restore")
	if restored == null:
		await _cleanup_game(game)
		return
	_check(restored.has_meta("conquest_modifiers"), "Restored Conquest match lost conquest_modifiers")
	var post_mods: Dictionary = restored.get_meta("conquest_modifiers", {})
	_check(
		is_equal_approx(float(post_mods.get("hp_mult", 0.0)), float(pre_mods.get("hp_mult", -1.0))),
		"Conquest hp_mult mismatch after restore"
	)
	_check(
		restored.get_node_or_null("ConquestRuntime") != null,
		"Restored Conquest match missing ConquestRuntime"
	)
	var r_human = restored._get_human_player()
	var r_sample = null
	for u in r_human.live_units() if r_human != null else []:
		if is_instance_valid(u) and str(u.type) == "Tank":
			r_sample = u
			break
	if _check(r_sample != null, "Restored Conquest Tank missing"):
		_check(
			is_equal_approx(float(r_sample.hp), pre_hp),
			"Conquest Tank hp altered on restore (before=%s after=%s)" % [str(pre_hp), str(r_sample.hp)]
		)
		_check(
			is_equal_approx(float(r_sample.hp_max), pre_hp_max),
			"Conquest Tank hp_max doubled/altered on restore (before=%s after=%s)" % [str(pre_hp_max), str(r_sample.hp_max)]
		)
		_check(
			is_equal_approx(float(r_sample.shields), pre_sh),
			"Conquest Tank shields altered on restore"
		)
		_check(
			is_equal_approx(float(r_sample.shields_max), pre_sh_max),
			"Conquest Tank shields_max doubled/altered on restore (before=%s after=%s)" % [str(pre_sh_max), str(r_sample.shields_max)]
		)
	paused = false
	await _frames(15)
	_check(not restored.finished, "Conquest restored match finished prematurely")
	await _cleanup_game(restored)
	if FileAccess.file_exists(tmp_meta):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_meta))


func _test_grenade_overpressure_roundtrip():
	var settings = _settings("bastion", "helix", true)
	settings.map_path = "res://source/match/maps/battlefields/DesertFrontierMap.tscn"
	var game = await _start(settings)
	await _frames(10)
	var human = game._get_human_player()
	var shooter = null
	for u in human.live_units() if human != null else []:
		if is_instance_valid(u) and str(u.type) == "Infantry":
			shooter = u
			break
	if not _check(shooter != null, "Expected Bastion Infantry for grenade overpressure test"):
		await _cleanup_game(game)
		return
	shooter.set_meta("hub_mutation_mechanic", "overpressure_stun_grenade")
	var shot_cls = load("res://source/match/combat/Shot.gd")
	var shot = shot_cls.from(shooter, shooter.global_position)
	shot.attack_damage = game.grenade_system.BREACH_DAMAGE
	shot.raw_damage = true
	shot.force_attack = false
	game.grenade_system.pending.append(
		{
			"serial": game.grenade_system.serial,
			"shot": shot,
			"point": shooter.global_position + Vector3(2.0, 0.0, 0.0),
			"radius": 3.5,
			"building": null,
			"overpressure": true,
			"left": 0.4,
		}
	)
	game.grenade_system.serial += 1

	var restored = await _capture_and_restore(game, "grenade_overpressure")
	if restored == null:
		await _cleanup_game(game)
		return
	if _check(restored.grenade_system.pending.size() == 1, "Pending overpressure grenade lost on restore"):
		var g_entry: Dictionary = restored.grenade_system.pending[0]
		_check(bool(g_entry.get("overpressure", false)) == true, "Grenade overpressure flag lost on restore")
		_check(float(g_entry.get("left", 0.0)) > 0.0, "Grenade fuse timer lost on restore")
	paused = false
	await _frames(45)
	_check(restored.grenade_system.pending.is_empty(), "Restored overpressure grenade did not detonate cleanly")
	await _cleanup_game(restored)


func _test_campaign_progress_continue_and_direct_orders():
	# 1. CampaignProgress unlocks mission 02 after mission 01 Victory across all 3 factions
	var ppath := "user://m6_reg_progress.json"
	if FileAccess.file_exists(ppath):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(ppath))
	for fac in ["bastion", "helix", "frontier"]:
		var order: Array = _catalog_cls.ORDER[fac]
		var prog = _progress_cls.new()
		prog.read_progress(ppath)
		_check(prog.is_operation_unlocked(order[0], fac), fac + " mission 01 must be unlocked initially")
		_check(not prog.is_operation_unlocked(order[1], fac), fac + " mission 02 must be locked before mission 01 Victory")
		_check(prog.record_operation(order[0], ppath), fac + " record_operation failed")
		var prog2 = _progress_cls.new()
		prog2.read_progress(ppath)
		_check(prog2.is_operation_unlocked(order[1], fac), fac + " mission 02 did not unlock after mission 01 Victory")
	if FileAccess.file_exists(ppath):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(ppath))

	# 2. SkirmishHUD.continue_campaign_to() transitions cleanly without freeing get_tree().root
	var launch_cls = load("res://source/main-menu/CampaignLaunch.gd")
	var hub_p := "user://m6_reg_continue_hub.json"
	var hst = _hub_cls.new()
	hst.save_state(hub_p)
	var cset = launch_cls.settings_for("supply_line", 1, "", hub_p)
	var cgame = await _start(cset)
	cgame.set("hub_state_path", hub_p)
	await _frames(10)
	var st_n = cgame.get("campaign_story")
	if is_instance_valid(st_n) and st_n.cinematic:
		st_n.skip_briefing()
		await _frames(2)
	cgame._finish("Victory")
	await _frames(2)
	cgame.hud.continue_campaign_to("first_orders")
	for _i in 120:
		await process_frame
		if is_instance_valid(current_scene) and current_scene != cgame and not (current_scene.get_script() != null and current_scene.get_script().resource_path.ends_with("Loading.gd")):
			break
	await _frames(10)
	_check(is_instance_valid(root), "SkirmishHUD.continue_campaign_to() freed or invalidated tree root")
	_check(
		is_instance_valid(current_scene) and current_scene != cgame,
		"SkirmishHUD.continue_campaign_to() did not transition current_scene"
	)
	if is_instance_valid(current_scene):
		await _cleanup_game(current_scene)
	if FileAccess.file_exists(hub_p):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(hub_p))

	# 3. DirectOrders keypress safety when _get_human_player() == null (AI-only match)
	var ai_set = _settings("bastion", "helix", true)
	ai_set.players[0].controller = constants.PlayerType.SIMPLE_CLAIRVOYANT_AI
	ai_set.map_path = "res://source/match/maps/PlainAndSimple.tscn"
	var ai_game = await _start(ai_set)
	await _frames(5)
	_check(ai_game._get_human_player() == null, "Expected null human player in AI-only match")
	var d_orders = ai_game.hud.direct_orders if ai_game.hud != null else null
	if _check(d_orders != null, "Missing hud.direct_orders in AI-only match"):
		for kc in [KEY_Q, KEY_G, KEY_A, KEY_M, KEY_ESCAPE]:
			var ev := InputEventKey.new()
			ev.keycode = kc
			ev.physical_keycode = kc
			ev.pressed = true
			d_orders.handle_input(ev)
	await _frames(3)
	await _cleanup_game(ai_game)


func _test_all_16_campaign_missions_restore_45_frames():
	var launch_cls = load("res://source/main-menu/CampaignLaunch.gd")
	var hub_p := "user://m6_reg_16_hub.json"
	var prog_p := "user://m6_reg_16_prog.json"
	var hst = _hub_cls.new()
	hst.tech_points = 2000
	hst.save_state(hub_p)
	for fac in ["bastion", "helix", "frontier"]:
		hst.unlock_mutation(fac, "Infantry", hub_p)
		hst.equip_mutation(fac, "Infantry", "A", hub_p)

	for fac in ["bastion", "helix", "frontier"]:
		for mid in _catalog_cls.ORDER[fac]:
			var mset = launch_cls.settings_for(mid, 1, "", hub_p)
			if not _check(mset != null, "CampaignLaunch.settings_for returned null for " + mid):
				continue
			var game = load("res://source/match/Skirmish.tscn").instantiate()
			game.settings = mset
			game.map = load(mset.map_path).instantiate()
			game.set("progress_path", prog_p)
			game.set("hub_state_path", hub_p)
			root.add_child(game)
			current_scene = game
			if game.get_node_or_null("IsometricCamera3D") != null:
				game.get_node("IsometricCamera3D").set_physics_process(false)
			await _frames(15)
			var st_n = game.get("campaign_story")
			if is_instance_valid(st_n) and st_n.cinematic:
				st_n.skip_briefing()
				await _frames(2)

			var restored = await _capture_and_restore(game, "campaign_16:" + mid)
			if restored == null:
				await _cleanup_game(game)
				continue
			paused = false
			await _frames(45)
			_check(
				is_instance_valid(restored) and not bool(restored.get("finished")),
				"%s: false immediate Victory/Defeat within 45 frames after MatchRestore (result=%s)"
				% [mid, str(restored.get("result"))]
			)
			await _cleanup_game(restored)

	for p in [hub_p, prog_p]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
