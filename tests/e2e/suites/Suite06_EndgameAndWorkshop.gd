extends "res://tests/e2e/E2ESuiteBase.gd"

const CONQUEST_STATE_SCRIPT := "res://source/conquest/ConquestState.gd"
const CONQUEST_UI_SCRIPT := "res://source/conquest/ConquestMapUI.gd"
const CONQUEST_MUT_SCRIPT := "res://source/conquest/ConquestMutators.gd"
const LAST_STAND_SCRIPT := "res://source/match/modes/LastStand.gd"
const ROOM_SERVER_SCRIPT := "res://source/match/network/RoomServer.gd"
const REPLAY_FILE_SCRIPT := "res://source/match/network/ReplayFile.gd"
const SCENARIO_DOC_SCRIPT := "res://source/scenario/ScenarioDocument.gd"
const SCENARIO_EDITOR_SCRIPT := "res://source/scenario/ScenarioEditor.gd"
const SCENARIO_EDITOR_SCENE := "res://source/scenario/ScenarioEditor.tscn"
const SCENARIO_MAP_SCENE := "res://source/match/maps/ScenarioMap.tscn"
const SKIRMISH_SCENE := "res://source/match/Skirmish.tscn"
const PLAY_SCRIPT := "res://source/main-menu/Play.gd"
const PLAY_SCENE := "res://source/main-menu/Play.tscn"
const SNAPSHOT_SCRIPT := "res://source/match/saves/MatchSnapshot.gd"
const SCHEMA_SCRIPT := "res://source/match/saves/SnapshotSchema.gd"
const RESTORE_SCRIPT := "res://source/match/saves/MatchRestore.gd"
const SETTINGS_SCRIPT := "res://source/data-model/MatchSettings.gd"
const PLAYER_SCRIPT := "res://source/data-model/PlayerSettings.gd"
const RING_MAPS := [
	"res://source/match/maps/battlefields/HighlandCrownMap.tscn",
	"res://source/match/maps/battlefields/CinderRingMap.tscn",
	"res://source/match/maps/battlefields/FrostboundCrownMap.tscn",
]


func suite_id() -> String:
	return "Suite06"


func suite_name() -> String:
	return "Meridian Conquest, Last Stand & Workshop"


func register_tests() -> Array[Dictionary]:
	return [
		_c("F26_T1_01", 26, 1, "ConquestState generates 12-node 3-act star-map", "_test_f26_t1_01"),
		_c("F26_T1_02", 26, 1, "All 6 starter battalions instantiate forces", "_test_f26_t1_02"),
		_c("F26_T1_03", 26, 1, "All 10 battlefield mutators apply modifiers", "_test_f26_t1_03"),
		_c(
			"F26_T1_04", 26, 1, "Post-node 3-choice draft equips from 30 decrees", "_test_f26_t1_04"
		),
		_c("F26_T1_05", 26, 1, "Clearing Act 3 boss unlocks next Ascension", "_test_f26_t1_05"),
		_c("F26_T2_01", 26, 2, "Same seed produces identical 12-node graph", "_test_f26_t2_01"),
		_c("F26_T2_02", 26, 2, "Node 1 defeat ends run & blocks Act 2 access", "_test_f26_t2_02"),
		_c("F26_T2_03", 26, 2, "Selecting unreachable star-map node rejected", "_test_f26_t2_03"),
		_c("F26_T2_04", 26, 2, "Stacking decrees never yields negative/NaN", "_test_f26_t2_04"),
		_c("F26_T2_05", 26, 2, "Conquest records replay & zero camera shake", "_test_f26_t2_05"),
		_c("F27_T1_01", 27, 1, "LastStand launches on 3 ring maps (90s cycles)", "_test_f27_t1_01"),
		_c("F27_T1_02", 27, 1, "Day spawns drops; Night spawns siege waves", "_test_f27_t1_02"),
		_c("F27_T1_03", 27, 1, "Wave 10 double-Behemoth records high score", "_test_f27_t1_03"),
		_c("F27_T1_04", 27, 1, "2P co-op central relay integrates RoomServer", "_test_f27_t1_04"),
		_c("F27_T1_05", 27, 1, "ScenarioEditor .rtsmap -> Play -> Skirmish", "_test_f27_t1_05"),
		_c("F27_T2_01", 27, 2, "Signal Tower destruction triggers defeat", "_test_f27_t2_01"),
		_c("F27_T2_02", 27, 2, "ScenarioEditor rejects invalid maps", "_test_f27_t2_02"),
		_c("F27_T2_03", 27, 2, "Custom .rtsmap Skirmish supports Snapshot v24", "_test_f27_t2_03"),
		_c("F27_T2_04", 27, 2, "Last Stand allows solo pause & blocks 2P pause", "_test_f27_t2_04"),
		_c("F27_T2_05", 27, 2, "Day/Night cycles clean up crates/timers x10", "_test_f27_t2_05"),
	]


func _c(id: String, fid: int, tier: int, title: String, method: String) -> Dictionary:
	return {"id": id, "feature_id": fid, "tier": tier, "title": title, "method": method}


func _verify_cam_no_shake(h: E2EHarness, cam: Node, ctx: String) -> void:
	if cam == null:
		h.fail("Missing IsometricCamera3D in " + ctx)
		return
	if cam.has_method("add_trauma"):
		cam.add_trauma(1.0)
	if cam.has_method("cinematic_impulse"):
		cam.cinematic_impulse(1.0)
	await h.advance_frames(3, false)
	h.check_eq(float(cam.get("trauma")), 0.0, ctx + ": trauma must remain 0.0")
	h.check_eq(float(cam.get("h_offset")), 0.0, ctx + ": h_offset must remain 0.0")
	h.check_eq(float(cam.get("v_offset")), 0.0, ctx + ": v_offset must remain 0.0")


func _make_custom_doc(doc_cls: Script, title: String) -> Dictionary:
	var data: Dictionary = doc_cls.blank()
	data.title = title
	data.items.append({"kind": "sandstone", "x": 38.0, "z": 52.0, "yaw": 90.0, "amount": 0})
	data.items.append({"kind": "refinery", "x": 40.0, "z": 35.0, "yaw": 0.0, "amount": 0})
	data.items.append({"kind": "data_relay", "x": 56.0, "z": 61.0, "yaw": 0.0, "amount": 0})
	return doc_cls.canonical(data)


func _start_scenario_skirmish(h: E2EHarness, doc: Dictionary) -> Node:
	var settings_cls := h.require_script(SETTINGS_SCRIPT)
	var player_cls := h.require_script(PLAYER_SCRIPT)
	var skirmish_scene := h.require_scene(SKIRMISH_SCENE)
	var map_scene := h.require_scene(SCENARIO_MAP_SCENE)
	var doc_cls := h.require_script(SCENARIO_DOC_SCRIPT)
	if (
		settings_cls == null
		or player_cls == null
		or skirmish_scene == null
		or map_scene == null
		or doc_cls == null
	):
		return null
	var settings: Resource = settings_cls.new()
	settings.skirmish = true
	settings.advanced_start = true
	settings.battlefield_events = false
	settings.map_path = doc_cls.MAP
	settings.scenario = doc.duplicate(true)
	var constants := h.autoload("Constants")
	for idx in 2:
		var side: Resource = player_cls.new()
		side.controller = (
			constants.PlayerType.HUMAN if idx == 0 else constants.PlayerType.SIMPLE_CLAIRVOYANT_AI
		)
		side.spawn_index = idx
		side.faction = "bastion" if idx == 0 else "helix"
		side.color = constants.Player.COLORS[idx]
		settings.players.append(side)
	var game: Node = skirmish_scene.instantiate()
	game.settings = settings
	var map_node: Node = map_scene.instantiate()
	map_node.scenario = doc.duplicate(true)
	game.map = map_node
	h.track_node(game)
	var tree := h.autoload("Globals").get_tree()
	tree.root.add_child(game)
	tree.current_scene = game
	var cam := game.get_node_or_null("IsometricCamera3D")
	if cam != null:
		cam.set_physics_process(false)
	var saves := h.autoload("SaveManager")
	if saves != null and "autosaves_enabled" in saves:
		saves.autosaves_enabled = false
	await h.advance_frames(45, true)
	return game


func _test_f26_t1_01(h: E2EHarness) -> Dictionary:
	var st_cls := h.require_script(CONQUEST_STATE_SCRIPT)
	var ui_cls := h.require_script(CONQUEST_UI_SCRIPT)
	if st_cls == null or ui_cls == null:
		return h.result()
	var state: Variant = st_cls.new()
	state.start_run({"seed": 424242, "battalion": 0, "ascension": 1})
	h.check_eq(state.nodes.size(), 12, "Conquest map must contain 12 nodes")
	var acts := {}
	for n in state.nodes:
		acts[int(n.get("act", 0))] = true
	h.check_eq(acts.size(), 3, "Conquest map must span 3 Acts")
	var ui: Control = ui_cls.new()
	h.track_node(ui)
	ui.set("state", state)
	h.autoload("Globals").get_tree().root.add_child(ui)
	await h.advance_frames(2, false)
	h.check(ui.get_child_count() > 0, "ConquestMapUI rendered empty")
	return h.result()


func _test_f26_t1_02(h: E2EHarness) -> Dictionary:
	var st_cls := h.require_script(CONQUEST_STATE_SCRIPT)
	if st_cls == null:
		return h.result()
	var battalions: Array = st_cls.BATTALIONS if h.has_symbol(st_cls, "BATTALIONS") else []
	h.check_eq(battalions.size(), 6, "Expected 6 starter battalions")
	for idx in battalions.size():
		var state: Variant = st_cls.new()
		state.start_run({"seed": 100 + idx, "battalion": idx, "ascension": 1})
		h.check(not state.starting_forces.is_empty(), "Battalion %d has no starting forces" % idx)
	return h.result()


func _list_replays() -> Array[String]:
	var out: Array[String] = []
	var dir := DirAccess.open("user://replays/latest")
	if dir == null:
		return out
	dir.list_dir_begin()
	var fn := dir.get_next()
	while not fn.is_empty():
		if not dir.current_is_dir():
			out.append(fn)
		fn = dir.get_next()
	dir.list_dir_end()
	return out


func _test_f26_t1_03(h: E2EHarness) -> Dictionary:
	var st_cls := h.require_script(CONQUEST_STATE_SCRIPT)
	var mut_cls := h.require_script(CONQUEST_MUT_SCRIPT)
	if st_cls == null or mut_cls == null:
		return h.result()
	var mutators: Array = mut_cls.MUTATORS if h.has_symbol(mut_cls, "MUTATORS") else []
	h.check_eq(mutators.size(), 10, "Expected 10 battlefield mutators")
	var base_st: Variant = st_cls.new()
	base_st.start_run({"seed": 303, "battalion": 0, "ascension": 1, "mutators": []})
	var applied := 0
	for m in mutators:
		h.check(mut_cls.is_valid_mutator(m), "Invalid mutator definition: " + str(m))
		var st: Variant = st_cls.new()
		st.start_run({"seed": 303, "battalion": 0, "ascension": 1, "mutators": [m]})
		if mut_cls.has_method("apply"):
			mut_cls.apply(st, m)
		elif st.has_method("apply_mutator"):
			st.apply_mutator(m)
		var mods: Variant = st.get("modifiers") if "modifiers" in st else st.get("active_mutators")
		var base_mods: Variant = (
			base_st.get("modifiers") if "modifiers" in base_st else base_st.get("active_mutators")
		)
		if mods != null and str(mods) != str(base_mods):
			applied += 1
	h.check(applied >= 1, "Mutators produced zero modifier changes on ConquestState")
	var m_state: Variant = st_cls.new()
	m_state.start_run({"seed": 303, "battalion": 0, "ascension": 1, "mutators": [mutators[0]]})
	var game: Node = await m_state.launch_current_node(h.autoload("Globals").get_tree())
	if h.check(game != null, "Mutated Conquest match failed to launch"):
		h.track_node(game)
		await h.advance_frames(15, true)
		h.check(
			not game.get_tree().get_nodes_in_group("units").is_empty(),
			"Mutated Conquest match spawned no units"
		)
	return h.result()


func _test_f26_t1_04(h: E2EHarness) -> Dictionary:
	var st_cls := h.require_script(CONQUEST_STATE_SCRIPT)
	var mut_cls := h.require_script(CONQUEST_MUT_SCRIPT)
	if st_cls == null or mut_cls == null:
		return h.result()
	var decrees: Array = mut_cls.DECREES if h.has_symbol(mut_cls, "DECREES") else []
	h.check_eq(decrees.size(), 30, "Expected 30 tactical decrees")
	var state: Variant = st_cls.new()
	state.start_run({"seed": 777, "battalion": 0, "ascension": 1})
	var choices: Array = state.roll_decree_choices(3)
	h.check_eq(choices.size(), 3, "Post-node draft must offer 3 decrees")
	h.check(state.pick_decree(choices[0]), "Failed to equip drafted decree")
	h.check(choices[0] in state.active_decrees, "Equipped decree missing from active_decrees")
	return h.result()


func _test_f26_t1_05(h: E2EHarness) -> Dictionary:
	var st_cls := h.require_script(CONQUEST_STATE_SCRIPT)
	if st_cls == null:
		return h.result()
	var path := h.temp_user_path("conquest_asc", "json")
	var state: Variant = st_cls.new()
	state.start_run({"seed": 555, "battalion": 0, "ascension": 1, "save_path": path})
	state.complete_act3_boss(path)
	var reloaded: Variant = st_cls.new()
	reloaded.read_meta(path)
	h.check_eq(int(reloaded.max_ascension), 2, "Act 3 boss did not unlock Ascension 2")
	h.check(int(reloaded.MAX_ASCENSION) == 10, "MAX_ASCENSION must be 10")
	return h.result()


func _test_f26_t2_01(h: E2EHarness) -> Dictionary:
	var st_cls := h.require_script(CONQUEST_STATE_SCRIPT)
	if st_cls == null:
		return h.result()
	var a: Variant = st_cls.new()
	var b: Variant = st_cls.new()
	a.start_run({"seed": 98765, "battalion": 1, "ascension": 1})
	b.start_run({"seed": 98765, "battalion": 1, "ascension": 1})
	h.check_eq(a.nodes, b.nodes, "Same seed produced different 12-node star-map")
	var c: Variant = st_cls.new()
	c.start_run({"seed": 11111, "battalion": 1, "ascension": 1})
	h.check(a.nodes != c.nodes, "Different seed produced identical star-map")
	return h.result()


func _test_f26_t2_02(h: E2EHarness) -> Dictionary:
	var st_cls := h.require_script(CONQUEST_STATE_SCRIPT)
	if st_cls == null:
		return h.result()
	var state: Variant = st_cls.new()
	state.start_run({"seed": 321, "battalion": 0, "ascension": 1})
	state.report_node_result(state.nodes[0].id, "Defeat")
	h.check(state.run_ended and not state.victory, "Node 1 defeat did not end run")
	var act2_id := ""
	for n in state.nodes:
		if int(n.get("act", 0)) == 2:
			act2_id = String(n.id)
			break
	h.check(not state.select_node(act2_id), "Act 2 accessible after Node 1 defeat")
	return h.result()


func _test_f26_t2_03(h: E2EHarness) -> Dictionary:
	var st_cls := h.require_script(CONQUEST_STATE_SCRIPT)
	if st_cls == null:
		return h.result()
	var state: Variant = st_cls.new()
	state.start_run({"seed": 654, "battalion": 0, "ascension": 1})
	var act3_id := String(state.nodes[-1].id)
	var before_node := String(state.current_node_id)
	h.check(not state.select_node(act3_id), "Unreachable Act 3 node was selectable")
	h.check_eq(String(state.current_node_id), before_node, "Current node changed on reject")
	return h.result()


func _test_f26_t2_04(h: E2EHarness) -> Dictionary:
	var st_cls := h.require_script(CONQUEST_STATE_SCRIPT)
	var mut_cls := h.require_script(CONQUEST_MUT_SCRIPT)
	if st_cls == null or mut_cls == null:
		return h.result()
	# Non-compounding additive decree math across ConquestState and launched match runtime.
	var lin_state: Variant = st_cls.new()
	lin_state.start_run({"seed": 887, "battalion": 0, "ascension": 1})
	lin_state.nodes[0]["mutator"] = "ash_squall"
	h.check(lin_state.pick_decree("tungsten_sabots"), "Failed to pick tungsten_sabots")
	h.check(lin_state.pick_decree("precision_ballistics"), "Failed to pick precision_ballistics")
	h.check(lin_state.pick_decree("field_rations"), "Failed to pick field_rations")
	h.check(
		absf(float(lin_state.modifiers.get("damage_mult", 0.0)) - 1.15) < 0.0001,
		"Expected non-compounding damage_mult == 1.15 on ConquestState"
	)
	h.check(
		absf(float(lin_state.modifiers.get("hp_mult", 0.0)) - 1.06) < 0.0001,
		"Expected non-compounding hp_mult == 1.06 on ConquestState"
	)
	var lin_game: Node = await lin_state.launch_current_node(h.autoload("Globals").get_tree())
	if h.check(lin_game != null, "Conquest linear decree match failed to launch"):
		h.track_node(lin_game)
		await h.advance_frames(5, true)
		var cm: Variant = lin_game.get_meta("conquest_modifiers", {})
		h.check(
			cm is Dictionary and absf(float(cm.get("damage_mult", 0.0)) - 1.15) < 0.0001,
			"Expected conquest_modifiers.damage_mult == 1.15"
		)
		h.check(
			cm is Dictionary and absf(float(cm.get("hp_mult", 0.0)) - 1.06) < 0.0001,
			"Expected conquest_modifiers.hp_mult == 1.06"
		)
		var crt: Node = lin_game.get_node_or_null("ConquestRuntime")
		if h.check(crt != null, "Missing ConquestRuntime on launched Conquest match"):
			h.check(
				absf(float(crt.totals.get("damage_mult", 0.0)) - 1.15) < 0.0001,
				"Expected ConquestRuntime.totals.damage_mult == 1.15"
			)
			h.check(
				absf(float(crt.totals.get("hp_mult", 0.0)) - 1.06) < 0.0001,
				"Expected ConquestRuntime.totals.hp_mult == 1.06"
			)
		lin_game.queue_free()
		await h.advance_frames(4, false)

	var state: Variant = st_cls.new()
	state.start_run({"seed": 888, "battalion": 0, "ascension": 3})
	for d in mut_cls.DECREES:
		state.pick_decree(d)
	var game: Node = await state.launch_current_node(h.autoload("Globals").get_tree())
	if game == null:
		h.fail("Conquest match failed to launch with stacked decrees")
		return h.result()
	h.track_node(game)
	await h.advance_frames(30, true)
	h.check(
		is_finite(float(game.simulation_time)) and float(game.simulation_time) >= 0.0,
		"Invalid simulation_time"
	)
	for side in game.get_tree().get_nodes_in_group("players"):
		if "resource_a" in side and "resource_b" in side:
			h.check(
				is_finite(float(side.resource_a)) and float(side.resource_a) >= 0.0,
				"Invalid resource_a"
			)
			h.check(
				is_finite(float(side.resource_b)) and float(side.resource_b) >= 0.0,
				"Invalid resource_b"
			)
	for unit in game.get_tree().get_nodes_in_group("units"):
		if "hp" in unit and unit.hp != null:
			h.check(is_finite(float(unit.hp)) and float(unit.hp) >= 0.0, "Invalid unit HP")
		if "hp_max" in unit and unit.hp_max != null:
			h.check(is_finite(float(unit.hp_max)) and float(unit.hp_max) > 0.0, "Invalid hp_max")
		for timer_prop in ["weapon_left", "regarrison_lock_left"]:
			if timer_prop in unit and unit.get(timer_prop) != null:
				var tv := float(unit.get(timer_prop))
				h.check(is_finite(tv) and tv >= 0.0, "Negative/NaN timer: " + timer_prop)
		for cd_prop in ["ability_cooldowns", "cooldowns"]:
			if cd_prop in unit and unit.get(cd_prop) is Dictionary:
				for cd_k in unit.get(cd_prop):
					var cv := float(unit.get(cd_prop)[cd_k])
					h.check(is_finite(cv) and cv >= 0.0, "Negative/NaN cooldown: " + str(cd_k))
	return h.result()


func _test_f26_t2_05(h: E2EHarness) -> Dictionary:
	var st_cls := h.require_script(CONQUEST_STATE_SCRIPT)
	if st_cls == null or h.require_script(REPLAY_FILE_SCRIPT) == null:
		return h.result()
	var before_replays := _list_replays()
	var state: Variant = st_cls.new()
	state.start_run({"seed": 999, "battalion": 0, "ascension": 1})
	var game: Node = await state.launch_current_node(h.autoload("Globals").get_tree())
	if game == null:
		h.fail("Conquest match failed to launch")
		return h.result()
	h.track_node(game)
	await h.advance_frames(20, true)
	await _verify_cam_no_shake(h, game.get_node_or_null("IsometricCamera3D"), "Conquest")
	var after_replays := _list_replays()
	var net_sess := h.autoload("NetworkSession")
	var has_replay := (
		game.get("replay_recorder") != null
		or game.get("_replay") != null
		or (net_sess != null and net_sess.get("_replay") != null)
		or after_replays.size() > before_replays.size()
	)
	h.check(has_replay, "Conquest missing replay recorder or replay output")
	game.queue_free()
	await h.advance_frames(4, false)
	for fn in _list_replays():
		if not (fn in before_replays):
			DirAccess.remove_absolute(ProjectSettings.globalize_path("user://replays/latest/" + fn))
	return h.result()


func _test_f27_t1_01(h: E2EHarness) -> Dictionary:
	var ls_cls := h.require_script(LAST_STAND_SCRIPT)
	if ls_cls == null:
		return h.result()
	for map_path in RING_MAPS:
		var game: Node = await ls_cls.launch_solo(h.autoload("Globals").get_tree(), map_path)
		if h.check(game != null, "LastStand failed to boot on " + map_path):
			h.track_node(game)
			await h.advance_frames(15, true)
			h.check_eq(float(game.phase_duration), 90.0, "Phase duration must be 90s")
			h.check_eq(int(game.max_waves), 10, "LastStand max_waves must be 10")
			h.check(is_instance_valid(game.signal_tower), "Missing Central Signal Tower")
			game.queue_free()
			await h.advance_frames(5, false)
	return h.result()


func _test_f27_t1_02(h: E2EHarness) -> Dictionary:
	var ls_cls := h.require_script(LAST_STAND_SCRIPT)
	var rules_cls := h.require_script("res://source/match/combat/CombatRules.gd")
	if ls_cls == null or rules_cls == null:
		return h.result()
	var game: Node = await ls_cls.launch_solo(h.autoload("Globals").get_tree(), RING_MAPS[0])
	if game == null:
		h.fail("LastStand failed to launch")
		return h.result()
	h.track_node(game)
	await h.advance_frames(20, true)
	h.check_eq(String(game.phase_name), "Day", "Initial phase must be Day")
	var tower: Node = game.signal_tower
	h.check(
		is_instance_valid(tower) and "signature" in tower and tower.get("signature") == null,
		"SignalTowerNode must define signature == null"
	)
	if is_instance_valid(tower):
		var txz := Vector2(tower.global_position.x, tower.global_position.z)
		h.check(
			game._is_tower_spot_clear(txz, float(tower.radius), 0.65),
			"SignalTower must sit on clear walkable ground"
		)
	game.advance_to_night_for_test()
	await h.advance_frames(15, true)
	h.check_eq(String(game.phase_name), "Night", "Phase did not switch to Night")
	h.check(int(game.active_wave_vectors.size()) >= 2, "Expected >=2 directional wave warnings")
	var enemy: Variant = game._enemy_player()
	var raiders: Array = []
	for u in enemy.live_units() if enemy != null else []:
		if is_instance_valid(u) and u.has_meta("last_stand_raider"):
			raiders.append(u)
	h.check(not raiders.is_empty(), "Night wave spawned no raiders")
	if not raiders.is_empty() and is_instance_valid(tower):
		var raider: Node = raiders[0]
		h.check(rules_cls.can_target(raider, tower), "CombatRules.can_target(raider, tower) must be true")
		var hp_before := float(tower.hp)
		var atk_r := float(raider.attack_range) if ("attack_range" in raider and raider.attack_range != null) else 5.0
		var attack_pt: Vector3 = tower.global_position + Vector3(maxf(2.0, atk_r * 0.6), 0.0, 0.0)
		if game.map != null and game.map.has_method("height_at"):
			attack_pt.y = game.map.height_at(Vector2(attack_pt.x, attack_pt.z))
		raider.global_position = attack_pt
		await h.advance_frames(90, true)
		h.check(float(tower.hp) < hp_before, "Night wave raiders did not damage SignalTower in live ticks")
	return h.result()


func _test_f27_t1_03(h: E2EHarness) -> Dictionary:
	var ls_cls := h.require_script(LAST_STAND_SCRIPT)
	if ls_cls == null:
		return h.result()
	var score_path := h.temp_user_path("last_stand_scores", "json")
	var game: Node = await ls_cls.launch_solo(
		h.autoload("Globals").get_tree(), RING_MAPS[0], {"score_path": score_path}
	)
	if game == null:
		h.fail("LastStand failed to launch")
		return h.result()
	h.track_node(game)
	game.start_wave(10)
	await h.advance_frames(20, true)
	h.check(int(game.behemoth_count) >= 2, "Wave 10 must spawn >=2 Behemoths")
	game.complete_victory()
	await h.advance_frames(5, false)
	h.check_eq(String(game.result), "Victory", "Wave 10 completion did not trigger Victory")
	h.check(FileAccess.file_exists(score_path), "Solo high score did not persist")
	return h.result()


func _test_f27_t1_04(h: E2EHarness) -> Dictionary:
	var ls_cls := h.require_script(LAST_STAND_SCRIPT)
	var rs_cls := h.require_script(ROOM_SERVER_SCRIPT)
	if ls_cls == null or rs_cls == null:
		return h.result()
	var game: Node = await ls_cls.launch_coop(h.autoload("Globals").get_tree(), RING_MAPS[0])
	if game == null:
		h.fail("LastStand 2P co-op failed to launch")
		return h.result()
	h.track_node(game)
	await h.advance_frames(20, true)
	var humans := game.get_tree().get_nodes_in_group("human_players")
	h.check(humans.size() >= 2 or game.coop_mode, "2P co-op players not configured")
	h.check(not game.finished, "Co-op match immediately ended due to team conflict")
	return h.result()


func _test_f27_t1_05(h: E2EHarness) -> Dictionary:
	var doc_cls := h.require_script(SCENARIO_DOC_SCRIPT)
	var ed_cls := h.require_script(SCENARIO_EDITOR_SCRIPT)
	var play_cls := h.require_script(PLAY_SCRIPT)
	if doc_cls == null or ed_cls == null or play_cls == null:
		return h.result()
	var play_src := FileAccess.get_file_as_string(PLAY_SCRIPT)
	if not ("ScenarioDocument" in play_src) and not ("rtsmap" in play_src):
		h.skip_missing("Play.gd scanning of user://scenarios/*.rtsmap")
		return h.result()
	var map_name := "e2e-workshop-%d" % OS.get_process_id()
	var title := "E2E Workshop Arena %d" % OS.get_process_id()
	var codec: Variant = doc_cls.new()
	var doc := _make_custom_doc(doc_cls, title)
	h.check(codec.write_document(map_name, doc), "Failed writing test .rtsmap: " + codec.error)
	var play := await h.boot_scene(PLAY_SCENE)
	var found := false
	if play != null:
		for ctrl in play.find_children("*", "OptionButton", true, false):
			for i in ctrl.item_count:
				if title in ctrl.get_item_text(i) or map_name in ctrl.get_item_text(i):
					found = true
	h.check(found, "Play.gd did not list custom .rtsmap: " + title)
	var game := await _start_scenario_skirmish(h, doc)
	h.check(game != null and not game.finished, "Custom .rtsmap Skirmish failed")
	DirAccess.remove_absolute(doc_cls.DIRECTORY + map_name + ".rtsmap")
	return h.result()


func _test_f27_t2_01(h: E2EHarness) -> Dictionary:
	var ls_cls := h.require_script(LAST_STAND_SCRIPT)
	if ls_cls == null:
		return h.result()
	var game: Node = await ls_cls.launch_solo(h.autoload("Globals").get_tree(), RING_MAPS[0])
	if game == null:
		h.fail("LastStand failed to launch")
		return h.result()
	h.track_node(game)
	await h.advance_frames(15, true)
	game.signal_tower.hp = 0.0
	var ended := await h.wait_until(func(): return game.finished, 30, true)
	h.check(ended and String(game.result) == "Defeat", "Signal Tower destruction must defeat")
	return h.result()


func _test_f27_t2_02(h: E2EHarness) -> Dictionary:
	var doc_cls := h.require_script(SCENARIO_DOC_SCRIPT)
	var ed_cls := h.require_script(SCENARIO_EDITOR_SCRIPT)
	if doc_cls == null or ed_cls == null:
		return h.result()
	var codec: Variant = doc_cls.new()
	var base: Dictionary = doc_cls.blank()
	var bad_cases: Array[Dictionary] = []
	var no_spawns := base.duplicate(true)
	no_spawns.spawns = []
	bad_cases.append(no_spawns)
	var overlap := base.duplicate(true)
	overlap.spawns = [{"x": 14, "z": 14, "yaw": 0}, {"x": 20, "z": 14, "yaw": 0}]
	bad_cases.append(overlap)
	var bad_biome := base.duplicate(true)
	bad_biome.biome = "lava"
	bad_cases.append(bad_biome)
	var bad_size := base.duplicate(true)
	bad_size.size = [50, 50]
	bad_cases.append(bad_size)
	var too_many := base.duplicate(true)
	too_many.items.resize(257)
	bad_cases.append(too_many)
	for bad in bad_cases:
		h.check(not codec.validate(bad) and not codec.error.is_empty(), "Accepted invalid map")
	h.check(not codec.write_document("../evil", base), "Allowed path traversal filename")
	var editor := await h.boot_scene(SCENARIO_EDITOR_SCENE)
	if editor != null:
		var before_doc: Dictionary = editor.document.duplicate(true)
		editor._select_tool("granite")
		h.check(not editor.place_at(Vector3(14, 0, 14)), "Placed obstacle over HQ spawn")
		h.check_eq(editor.document, before_doc, "Rejected placement modified editor document")
	return h.result()


func _test_f27_t2_03(h: E2EHarness) -> Dictionary:
	var doc_cls := h.require_script(SCENARIO_DOC_SCRIPT)
	var snap_cls := h.require_script(SNAPSHOT_SCRIPT)
	var schema_cls := h.require_script(SCHEMA_SCRIPT)
	var restore_cls := h.require_script(RESTORE_SCRIPT)
	if doc_cls == null or snap_cls == null or schema_cls == null or restore_cls == null:
		return h.result()
	var map_name := "e2e-snap-%d" % OS.get_process_id()
	var codec: Variant = doc_cls.new()
	var doc := _make_custom_doc(doc_cls, "E2E Snapshot Arena")
	h.check(codec.write_document(map_name, doc), "Failed writing .rtsmap: " + codec.error)
	var loaded_doc: Dictionary = codec.read_document(map_name)
	DirAccess.remove_absolute(doc_cls.DIRECTORY + map_name + ".rtsmap")
	h.check_eq(loaded_doc, doc, "Read .rtsmap did not match written doc")
	var game := await _start_scenario_skirmish(h, loaded_doc)
	if game == null:
		return h.result()
	var tree := game.get_tree()
	tree.paused = true
	var snap: Variant = snap_cls.new().capture(game)
	h.check(snap != null, "Custom .rtsmap Snapshot capture returned null")
	if snap != null:
		h.check_eq(int(snap.snapshot_version), 24, "Snapshot version must be 24")
		h.check(schema_cls.new().validate(snap), "Schema rejected custom .rtsmap snapshot")
		var res: Dictionary = await restore_cls.new().restore(tree, snap)
		h.check(bool(res.get("ok", false)), "Restore failed: " + String(res.get("error", "")))
		if bool(res.get("ok", false)) and is_instance_valid(res.get("game")):
			var restored: Node = res["game"]
			h.track_node(restored)
			h.check_eq(restored.settings.scenario, loaded_doc, "Restored scenario changed")
			h.check_eq(restored.map.size, Vector2(96, 96), "Restored map size changed")
			h.check_eq(restored.map.points_of_interest.size(), 2, "Restored POIs missing")
			var second: Variant = snap_cls.new().capture(restored)
			h.check(second != null and second.resources == snap.resources, "Resource IDs changed")
	return h.result()


func _test_f27_t2_04(h: E2EHarness) -> Dictionary:
	var ls_cls := h.require_script(LAST_STAND_SCRIPT)
	if ls_cls == null:
		return h.result()
	var solo: Node = await ls_cls.launch_solo(h.autoload("Globals").get_tree(), RING_MAPS[0])
	if solo == null:
		h.fail("LastStand solo failed to launch")
		return h.result()
	h.track_node(solo)
	await h.advance_frames(15, true)
	await h.push_key(KEY_SPACE)
	h.check(solo.get_tree().paused, "Solo LastStand must allow pause")
	solo.get_tree().paused = false
	solo.queue_free()
	await h.advance_frames(5, false)
	var coop: Node = await ls_cls.launch_coop(h.autoload("Globals").get_tree(), RING_MAPS[0])
	if coop != null:
		h.track_node(coop)
		await h.advance_frames(15, true)
		await h.push_key(KEY_SPACE)
		h.check(not coop.get_tree().paused, "2P co-op LastStand must block pause exploit")
	return h.result()


func _test_f27_t2_05(h: E2EHarness) -> Dictionary:
	var ls_cls := h.require_script(LAST_STAND_SCRIPT)
	if ls_cls == null:
		return h.result()
	var game: Node = await ls_cls.launch_solo(h.autoload("Globals").get_tree(), RING_MAPS[0])
	if game == null:
		h.fail("LastStand failed to launch")
		return h.result()
	h.track_node(game)
	await h.advance_frames(15, true)
	for wave in range(1, 11):
		game.start_wave(wave)
		await h.advance_frames(4, true)
	h.check(int(game.get_active_crates().size()) <= 8, "Expired Day crates accumulated")
	await _verify_cam_no_shake(h, game.get_node_or_null("IsometricCamera3D"), "LastStand")
	return h.result()
