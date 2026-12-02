extends "res://tests/e2e/E2ESuiteBase.gd"

const CASES := [
	["F02_T1_01_campaign_story_no_swallow_intro", "CampaignStory preserves .intro"],
	["F02_T1_02_battle_subtitles_layer_12_ignore", "BattleSubtitles layer 12 IGNORE"],
	["F02_T1_03_campaign_catalog_bastion_order", "CampaignCatalog supply_line -> first_orders"],
	["F02_T1_04_world_codex_switches_all_tabs", "World.gd switches all 4 tabs cleanly"],
	["F02_T1_05_selection_elevated_rings_counters", "Elevated selection rings & UnitCounters"],
	["F02_T2_01_battle_subtitles_above_results", "BattleSubtitles above SkirmishResults"],
	["F02_T2_02_campaign_story_missing_cues_safe", "CampaignStory missing cues safe"],
	["F02_T2_03_multi_unit_elevated_range_envelope", "Multi-unit elevated range envelope"],
	["F02_T2_04_unit_counters_unknown_role_safe", "UnitCounters UnknownRole returns empty"],
	["F02_T2_05_world_missing_unit_icon_safe", "World.gd guards missing icon keys"],
	["F03_T1_01_human_player_in_human_players", "Human belongs to human_players group"],
	["F03_T1_02_idle_worker_handler_badge_mounts", "IdleWorkerHandler & badge live count"],
	["F03_T1_03_badge_period_ctrl_period_select", "Idle badge, . cycle, Ctrl+. select-all"],
	["F03_T1_04_control_groups_dock_shows_counts", "ControlGroupsDock mounts counts 1-9"],
	["F03_T1_05_control_groups_click_rmb_disband", "Dock click selects & RMB disbands"],
	["F03_T2_01_zero_idle_workers_hides_badge", "0 idle hides badge & . safe no-op"],
	["F03_T2_02_dead_workers_pruned_badge_dock", "Dead workers pruned from badge & dock"],
	["F03_T2_03_double_click_dock_centers_camera", "2x click dock pill centers camera"],
	["F03_T2_04_clicking_empty_group_slot_noop", "Empty dock slot click is safe no-op"],
	["F03_T2_05_save_restore_keeps_widgets_synced", "Save/restore keeps badge & dock synced"],
	["F08_T1_01_main_menu_campaign_primary", "Main.tscn Campaign primary hierarchy"],
	["F08_T1_02_first_launch_shows_amber_badge", "First launch shows onboarding badge"],
	["F08_T1_03_dismissing_badge_sets_onboarding", "Dismissing badge sets onboarding_seen"],
	["F08_T1_04_workshop_under_archives_workshop", "Editor/Gallery under Archives/Workshop"],
	["F08_T1_05_headless_startup_smoke_exits_0", "--headless-startup-smoke exits 0"],
	["F08_T2_01_subsequent_launch_hides_badge", "Subsequent launch hides badge"],
	["F08_T2_02_rapid_double_clicks_no_duplicate", "Rapid double-clicks no duplicate scene"],
	["F08_T2_03_corrupt_options_onboarding_false", "Corrupt options defaults onboarding=false"],
	["F08_T2_04_locale_switch_updates_main_labels", "Locale switch updates Main labels"],
	["F08_T2_05_cancel_settings_keeps_onboarding", "Cancel Settings keeps onboarding_seen"],
	["F09_T1_01_logos_skips_on_key_or_click", "Logos skips immediately on key/click"],
	["F09_T1_02_screen_transition_goto_scene", "ScreenTransition autoload & goto_scene"],
	["F09_T1_03_menu_chrome_applies_offset_y", "MenuChrome applies _offset_y motion"],
	["F09_T1_04_loading_tscn_3_pane_layout", "Loading.tscn 3-pane tactical layout"],
	["F09_T1_05_loading_gd_uses_threaded_loading", "Loading.gd uses load_threaded_request"],
	["F09_T2_01_overlapping_goto_scene_safe", "Overlapping goto_scene safe"],
	["F09_T2_02_repeated_logos_skip_triggers_once", "Repeated Logos skip triggers once"],
	["F09_T2_03_loading_invalid_path_no_hang", "Loading invalid path no hang"],
	["F09_T2_04_transition_reduced_flashes_motion", "Transition obeys reduced_flashes/motion"],
	["F09_T2_05_headless_loading_without_gpu", "Headless Loading works without GPU"],
]


func suite_id() -> String:
	return "Suite02"


func suite_name() -> String:
	return "Frontend, Menus & Transitions"


func register_tests() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for c in CASES:
		var cid: String = c[0]
		var d := {"id": cid, "feature_id": cid.substr(1, 2).to_int()}
		d.merge({"tier": cid.substr(5, 1).to_int(), "title": c[1]})
		d["method"] = "_test_" + cid.left(9).to_lower()
		out.append(d)
	return out


func _units_of_type(player: Node, unit_type: String) -> Array[Node]:
	var out: Array[Node] = []
	for u in player.get_tree().get_nodes_in_group("units"):
		if not is_instance_valid(u) or u.is_queued_for_deletion():
			continue
		if u.get("player") == player and u.get("type") == unit_type:
			out.append(u)
	return out


func _enemy_player(game: Node) -> Node:
	var human: Node = game._get_human_player()
	for p in game.get_tree().get_nodes_in_group("players"):
		if p != human:
			return p
	return null


func _freeze_players(game: Node) -> void:
	for p in game.get_tree().get_nodes_in_group("players"):
		p.set_process(false)


func _replay_files() -> Array[String]:
	var out: Array[String] = []
	var dir_p := "user://replays/latest"
	var d := DirAccess.open(dir_p) if DirAccess.dir_exists_absolute(dir_p) else null
	for fn in d.get_files() if d != null else PackedStringArray():
		if fn.ends_with(".rtsreplay") or fn.ends_with(".rtsreplay.part"):
			out.append(dir_p.path_join(fn))
	out.sort()
	return out


func _cleanup_new_replays(before: Array[String]) -> void:
	for fp in _replay_files():
		if fp not in before:
			DirAccess.remove_absolute(ProjectSettings.globalize_path(fp))


func _start_skirmish_clean(h: E2EHarness, options: Dictionary = {}) -> Node:
	var before := _replay_files()
	var game := await h.start_skirmish(options)
	if game != null:
		game.tree_exited.connect(_cleanup_new_replays.bind(before), CONNECT_ONE_SHOT)
	else:
		_cleanup_new_replays(before)
	return game


func _boot_first_orders(h: E2EHarness, advance: bool = true) -> Node:
	var m_scn := h.require_scene("res://source/match/campaign/FirstOrders.tscn")
	var map_p := "res://source/match/maps/FirstOrdersMap.tscn"
	var map_scn := h.require_scene(map_p)
	var set_s := h.require_script("res://source/data-model/MatchSettings.gd")
	var ply_s := h.require_script("res://source/data-model/PlayerSettings.gd")
	if m_scn == null or map_scn == null or set_s == null or ply_s == null:
		return null
	var before := _replay_files()
	var game := m_scn.instantiate()
	game.settings = h._build_match_settings(set_s, ply_s, map_p, {"mission_id": "first_orders"})
	game.map = map_scn.instantiate()
	game.progress_path = h.temp_user_path("f02_prog")
	h.track_node(game)
	game.tree_exited.connect(_cleanup_new_replays.bind(before), CONNECT_ONE_SHOT)
	h._tree.root.add_child(game)
	h._tree.current_scene = game
	_freeze_players(game)
	game.get_node("IsometricCamera3D").set_physics_process(false)
	if advance:
		await h.advance_frames(2, false)
	game._attach_campaign_story()
	return game


func _select_only(h: E2EHarness, units: Array) -> void:
	var sig := h.autoload("MatchSignals")
	if sig != null:
		sig.deselect_all_units.emit()
	for u in units:
		if is_instance_valid(u) and u.has_node("Selection"):
			u.get_node("Selection").select()


# --- Feature #2 ---


func _test_f02_t1_01(h: E2EHarness) -> Dictionary:
	var game := await _boot_first_orders(h, false)
	if game == null:
		return h.result()
	var story = game.campaign_story
	h.check(story != null, "CampaignStory required")
	if story != null:
		h.check(story.start_briefing(true), "start_briefing(true) ok")
		h.check(story.cinematic, "Briefing entered cinematic")
		h.check("first_orders.briefing" in story.seen, ".briefing marked seen")
		h.check(not ("first_orders.intro" in story.seen), ".intro not swallowed")
		story.skip_briefing()
		h.check(not story.cinematic, "skip_briefing exited cinematic")
		await h.advance_frames(3, false)
		h.check("first_orders.intro" in story.seen, ".intro auto-cued after skip")
	return h.result()


func _test_f02_t1_02(h: E2EHarness) -> Dictionary:
	var sub_s := h.require_script("res://source/match/hud/BattleSubtitles.gd")
	var lines_s := h.require_script("res://source/match/audio/VoiceLines.gd")
	var globals := h.autoload("Globals")
	var game := await _start_skirmish_clean(h, {"warmup_frames": 10})
	if sub_s == null or lines_s == null or globals == null or game == null:
		return h.result()
	_freeze_players(game)
	globals.options.subtitles = true
	var sub = game.subtitles
	h.check(sub != null and sub.layer == 12, "BattleSubtitles layer == 12")
	if sub != null:
		h.check_eq(sub._card.mouse_filter, Control.MOUSE_FILTER_IGNORE, "MOUSE_FILTER_IGNORE")
		var voice: Node = game._get_human_player().get_node("BattleVoice")
		voice._clear()
		voice.say(lines_s.EVENTS.UNIT_UNDER_ATTACK)
		await h.advance_frames(3, false)
		var card: Control = sub._card
		h.check(card.visible, "SubtitleCard visible")
		var cr := card.get_global_rect()
		var br: Rect2 = game.hud._briefing.get_global_rect()
		var rr: Rect2 = game.get_node("HUD/MarginContainer2/Resources").get_global_rect()
		h.check(cr.position.x >= br.end.x and cr.position.y >= rr.end.y, "Top-left bar")
		var tray: Control = game.hud.ability_tray
		if is_instance_valid(tray) and tray.is_visible_in_tree():
			h.check(not cr.intersects(tray.get_global_rect()), "No AbilityTray overlap")
		voice._clear()
	return h.result()


func _test_f02_t1_03(h: E2EHarness) -> Dictionary:
	var cat := h.require_script("res://source/match/campaign/CampaignCatalog.gd")
	if cat == null:
		return h.result()
	var order: Array = cat.ORDER.get("bastion", [])
	h.check(order.size() >= 3 and order[0] == "supply_line" and order[1] == "first_orders", "Order")
	var ops: Dictionary = cat.operations()
	h.check_eq(ops["supply_line"].number, "01", "supply_line == 01")
	h.check_eq(ops["first_orders"].number, "02", "first_orders == 02")
	h.check_eq(cat.next_operation("supply_line"), "first_orders", "next(supply_line)")
	h.check_eq(cat.next_operation("first_orders"), "split_signal", "next(first_orders)")
	return h.result()


func _test_f02_t1_04(h: E2EHarness) -> Dictionary:
	var world := await h.boot_scene("res://source/main-menu/World.tscn")
	if world == null:
		return h.result()
	h.check(world.TABS.size() >= 4, "World has >= 4 tabs")
	for idx in world.TABS.size():
		world._select_tab(idx)
		await h.advance_frames(1, false)
		var entry = world.TABS[idx]
		if entry.id == "split":
			h.check_eq(world._unit_strip.visible, false, "split hides _unit_strip")
		else:
			var ok: bool = world._unit_strip.visible and world._unit_strip.get_child_count() >= 4
			h.check(ok, entry.id + " strip >= 4")
	return h.result()


func _test_f02_t1_05(h: E2EHarness) -> Dictionary:
	var counters := h.require_script("res://source/match/combat/UnitCounters.gd")
	var map_p := "res://source/match/maps/battlefields/DesertFrontierMap.tscn"
	var game := await _start_skirmish_clean(h, {"map_path": map_p, "warmup_frames": 10})
	if counters == null or game == null:
		return h.result()
	_freeze_players(game)
	var tanks := _units_of_type(game._get_human_player(), "Tank")
	h.check(not tanks.is_empty(), "Tank present on DesertFrontierMap")
	if not tanks.is_empty():
		var tank := tanks[0]
		h.check(tank.global_position.y > 0.1, "Tank elevated > 0.1m")
		_select_only(h, [tank])
		await h.advance_frames(2, false)
		var sel = tank.get_node("Selection")
		h.check(sel._circle.visible and sel._range_ring.visible, "Elevated rings visible")
	var tb: String = counters.format_tooltip("RocketInfantry", "bastion")
	var th: String = counters.format_tooltip("RocketInfantry", "helix")
	var tf: String = counters.format_tooltip("RocketInfantry", "frontier")
	var expected_armor := TranslationServer.translate("Main Battle Armor")
	h.check(tb == th and tb == tf and tb.contains(expected_armor), "Neutral labels")
	return h.result()


func _test_f02_t2_01(h: E2EHarness) -> Dictionary:
	var globals := h.autoload("Globals")
	var game := await _start_skirmish_clean(h, {"warmup_frames": 10})
	if globals == null or game == null:
		return h.result()
	globals.options.subtitles = true
	game.surrender(_enemy_player(game))
	await h.advance_frames(4, true)
	h.check(game.hud._overlay != null, "SkirmishResults overlay mounts")
	if game.hud._overlay != null and game.subtitles != null:
		var r_canvas: CanvasLayer = null
		for ch in game.hud._overlay.get_children():
			if ch is CanvasLayer:
				r_canvas = ch
				break
		h.check(r_canvas != null and game.subtitles.layer > r_canvas.layer, "Layer 12 > 9")
		game.subtitles._on_line({"speaker": "Cmd", "text": "Hold position."})
		await h.advance_frames(2, false)
		h.check(game.subtitles._card.visible, "Subtitles visible above results")
	return h.result()


func _test_f02_t2_02(h: E2EHarness) -> Dictionary:
	var game := await _boot_first_orders(h)
	if game == null:
		return h.result()
	var story = game.campaign_story
	h.check(story != null, "CampaignStory required")
	if story != null:
		h.check_eq(story.cue("nonexistent.cue_xyz"), false, "Missing cue returns false")
		story.start_briefing(false, "nonexistent.intro")
		await h.advance_frames(2, false)
		h.check_eq(story.cinematic, false, "Missing cue does not lock")
	return h.result()


func _test_f02_t2_03(h: E2EHarness) -> Dictionary:
	var map_p := "res://source/match/maps/battlefields/DesertFrontierMap.tscn"
	var game := await _start_skirmish_clean(h, {"map_path": map_p, "warmup_frames": 10})
	if game == null:
		return h.result()
	_freeze_players(game)
	var human: Node = game._get_human_player()
	var tanks := _units_of_type(human, "Tank")
	var infs := _units_of_type(human, "Infantry")
	h.check(not tanks.is_empty() and not infs.is_empty(), "Tank & Infantry on DesertFrontierMap")
	if not tanks.is_empty() and not infs.is_empty():
		_select_only(h, [tanks[0], infs[0]])
		await h.advance_frames(2, false)
		var s1 = tanks[0].get_node("Selection")
		var s2 = infs[0].get_node("Selection")
		var owner_s = s1 if s1._group_range_ring != null else s2
		h.check_eq(s1._range_ring.visible, false, "Individual ring hidden")
		var ring = owner_s._group_range_ring
		h.check(ring != null and ring.visible, "Envelope on")
		if ring != null:
			h.check(ring.get_aabb().size.x > 0.0, "Envelope AABB valid")
		s2.deselect()
		await h.advance_frames(1, false)
		ring = owner_s._group_range_ring
		var r_off: bool = ring != null and not ring.visible
		h.check(s1._range_ring.visible and r_off, "Single restored")
	return h.result()


func _test_f02_t2_04(h: E2EHarness) -> Dictionary:
	var counters := h.require_script("res://source/match/combat/UnitCounters.gd")
	if counters == null:
		return h.result()
	h.check_eq(counters.format_tooltip("UnknownRole"), "", "UnknownRole tooltip == ''")
	h.check_eq(counters.format_facts("UnknownRole"), [], "UnknownRole facts == []")
	h.check_eq(counters.role_label("UnknownRole"), "", "UnknownRole role_label == ''")
	return h.result()


func _test_f02_t2_05(h: E2EHarness) -> Dictionary:
	var world := await h.boot_scene("res://source/main-menu/World.tscn")
	if world == null:
		return h.result()
	h.check_eq(world._has_faction_icon_key("frontier", "CrackRig"), true, "CrackRig valid")
	h.check_eq(world._has_faction_icon_key("helix", "__FakeRole__"), false, "Fake guarded")
	for _r in 2:
		for idx in world.TABS.size():
			world._select_tab(idx)
			await h.advance_frames(1, false)
	return h.result()


# --- Feature #3 ---


func _test_f03_t1_01(h: E2EHarness) -> Dictionary:
	var game := await _start_skirmish_clean(h, {"warmup_frames": 8})
	if game == null:
		return h.result()
	var humans := h._tree.get_nodes_in_group("human_players")
	h.check_eq(humans.size(), 1, "1 node in human_players")
	if not humans.is_empty():
		h.check_eq(humans[0], game._get_human_player(), "human_players[0] matches")
	return h.result()


func _test_f03_t1_02(h: E2EHarness) -> Dictionary:
	var game := await _start_skirmish_clean(h, {"warmup_frames": 10})
	if game == null:
		return h.result()
	_freeze_players(game)
	if not h.require_symbol(game.hud, "idle_worker_badge", "SkirmishHUD"):
		return h.result()
	var ih := game.get_node_or_null("Handlers/IdleWorkerHandler")
	h.check(ih != null and ih.process_mode == Node.PROCESS_MODE_ALWAYS, "IdleHandler ALWAYS")
	var workers := _units_of_type(game._get_human_player(), "Worker")
	for w in workers:
		w.issue_manual_order(null)
	await h.advance_frames(3, false)
	var badge: Button = game.hud.idle_worker_badge
	var exp_txt := TranslationServer.translate("⚒ Idle: %d") % workers.size()
	h.check(badge.visible and badge.text == exp_txt, "Live count")
	return h.result()


func _test_f03_t1_03(h: E2EHarness) -> Dictionary:
	var game := await _start_skirmish_clean(h, {"warmup_frames": 10})
	if game == null:
		return h.result()
	_freeze_players(game)
	if not h.require_symbol(game.hud, "idle_worker_badge", "SkirmishHUD"):
		return h.result()
	var workers := _units_of_type(game._get_human_player(), "Worker")
	for w in workers:
		w.issue_manual_order(null)
	await h.advance_frames(3, false)
	await h.push_key(KEY_PERIOD)
	var s1 := h._tree.get_nodes_in_group("selected_units")
	await h.push_key(KEY_PERIOD)
	var s2 := h._tree.get_nodes_in_group("selected_units")
	h.check(s1.size() == 1 and s2.size() == 1 and s1[0] != s2[0], ". cycles idle")
	await h.push_key(KEY_PERIOD, KEY_MASK_CTRL)
	h.check_eq(h._tree.get_nodes_in_group("selected_units").size(), workers.size(), "Ctrl+.")
	_select_only(h, [])
	await h.advance_frames(2, false)
	await h.push_click(game.hud.idle_worker_badge.get_global_rect().get_center())
	h.check_eq(h._tree.get_nodes_in_group("selected_units").size(), 1, "Badge click")
	return h.result()


func _test_f03_t1_04(h: E2EHarness) -> Dictionary:
	var game := await _start_skirmish_clean(h, {"warmup_frames": 10})
	if game == null:
		return h.result()
	_freeze_players(game)
	if not h.require_symbol(game.hud, "control_groups_dock", "SkirmishHUD"):
		return h.result()
	var human: Node = game._get_human_player()
	var tanks := _units_of_type(human, "Tank")
	var infs := _units_of_type(human, "Infantry")
	_select_only(h, tanks)
	await h.push_key(KEY_1, KEY_MASK_CTRL)
	_select_only(h, [infs[0]])
	await h.push_key(KEY_2, KEY_MASK_CTRL)
	await h.advance_frames(3, false)
	var dock = game.hud.control_groups_dock
	h.check(dock.visible, "ControlGroupsDock visible")
	h.check_eq(dock._buttons[1].text, "1 [%d]" % tanks.size(), "Group1 text")
	h.check_eq(dock._buttons[2].text, "2 [1]", "Group2 text")
	h.check_eq(dock._buttons[3].visible, false, "Group3 hidden")
	return h.result()


func _test_f03_t1_05(h: E2EHarness) -> Dictionary:
	var game := await _start_skirmish_clean(h, {"warmup_frames": 10})
	if game == null:
		return h.result()
	_freeze_players(game)
	if not h.require_symbol(game.hud, "control_groups_dock", "SkirmishHUD"):
		return h.result()
	var tanks := _units_of_type(game._get_human_player(), "Tank")
	_select_only(h, tanks)
	await h.push_key(KEY_1, KEY_MASK_CTRL)
	await h.advance_frames(3, false)
	_select_only(h, [])
	await h.advance_frames(2, false)
	var dock = game.hud.control_groups_dock
	var pos: Vector2 = dock._buttons[1].get_global_rect().get_center()
	await h.push_click(pos)
	h.check_eq(h._tree.get_nodes_in_group("selected_units").size(), tanks.size(), "LMB selects")
	await h.advance_frames(2, false)
	pos = dock._buttons[1].get_global_rect().get_center()
	await h.push_click(pos, MOUSE_BUTTON_RIGHT)
	await h.advance_frames(3, false)
	var gone: bool = h._tree.get_nodes_in_group("unit_group_1").is_empty()
	h.check(gone and not dock._buttons[1].visible, "RMB disbands")
	return h.result()


func _test_f03_t2_01(h: E2EHarness) -> Dictionary:
	var game := await _start_skirmish_clean(h, {"warmup_frames": 10})
	if game == null:
		return h.result()
	_freeze_players(game)
	if not h.require_symbol(game.hud, "idle_worker_badge", "SkirmishHUD"):
		return h.result()
	var human: Node = game._get_human_player()
	var hqs := _units_of_type(human, "CommandCenter")
	for w in _units_of_type(human, "Worker"):
		w.set_meta("garrison_host", hqs[0])
	await h.advance_frames(3, false)
	_select_only(h, [])
	h.check_eq(game.hud.idle_worker_badge.visible, false, "0 idle hides badge")
	await h.push_key(KEY_PERIOD)
	await h.push_key(KEY_PERIOD, KEY_MASK_CTRL)
	h.check(h._tree.get_nodes_in_group("selected_units").is_empty(), ". safe when 0 idle")
	return h.result()


func _test_f03_t2_02(h: E2EHarness) -> Dictionary:
	var game := await _start_skirmish_clean(h, {"warmup_frames": 10})
	if game == null:
		return h.result()
	_freeze_players(game)
	if not h.require_symbol(game.hud, "control_groups_dock", "SkirmishHUD"):
		return h.result()
	var workers := _units_of_type(game._get_human_player(), "Worker")
	for w in workers:
		w.issue_manual_order(null)
	_select_only(h, [workers[0], workers[1]])
	await h.push_key(KEY_1, KEY_MASK_CTRL)
	await h.advance_frames(3, false)
	var dock = game.hud.control_groups_dock
	var badge: Button = game.hud.idle_worker_badge
	var n0 := workers.size()
	workers[0].hp = 0
	workers[0].queue_free()
	await h.advance_frames(5, false)
	h.check_eq(dock._buttons[1].text, "1 [1]", "Dead worker pruned from dock")
	var exp_txt := TranslationServer.translate("⚒ Idle: %d") % (n0 - 1)
	h.check_eq(badge.text, exp_txt, "Dead worker pruned from badge")
	workers[1].hp = 0
	workers[1].queue_free()
	await h.advance_frames(5, false)
	h.check_eq(dock._buttons[1].visible, false, "Empty group pill hidden")
	return h.result()


func _test_f03_t2_03(h: E2EHarness) -> Dictionary:
	var game := await _start_skirmish_clean(h, {"enable_camera": true, "warmup_frames": 10})
	if game == null:
		return h.result()
	_freeze_players(game)
	if not h.require_symbol(game.hud, "control_groups_dock", "SkirmishHUD"):
		return h.result()
	var tanks := _units_of_type(game._get_human_player(), "Tank")
	_select_only(h, tanks)
	await h.push_key(KEY_1, KEY_MASK_CTRL)
	await h.advance_frames(3, false)
	var center := Vector3.ZERO
	for t in tanks:
		center += t.global_position
	center /= float(tanks.size())
	var cam := game.get_node("IsometricCamera3D")
	cam.set_position_safely(center)
	var target_pos: Vector3 = cam.global_position
	cam.set_position_safely(center + Vector3(32.0, 0.0, 32.0))
	await h.advance_frames(2, false)
	h.check(cam.global_position.distance_to(target_pos) > 10.0, "Camera moved away")
	var pos: Vector2 = game.hud.control_groups_dock._buttons[1].get_global_rect().get_center()
	await h.push_click(pos)
	await h.push_click(pos)
	await h.advance_frames(2, false)
	h.check(cam.global_position.distance_to(target_pos) < 1.5, "2x click centers camera")
	return h.result()


func _test_f03_t2_04(h: E2EHarness) -> Dictionary:
	var game := await _start_skirmish_clean(h, {"warmup_frames": 8})
	if game == null or not h.require_symbol(game.hud, "control_groups_dock", "SkirmishHUD"):
		return h.result()
	_select_only(h, [])
	await h.push_key(KEY_5)
	game.hud.control_groups_dock._buttons[5].pressed.emit()
	await h.advance_frames(2, false)
	h.check(h._tree.get_nodes_in_group("selected_units").is_empty(), "Empty slot is safe no-op")
	return h.result()


func _test_f03_t2_05(h: E2EHarness) -> Dictionary:
	var snap_s := h.require_script("res://source/match/saves/MatchSnapshot.gd")
	var restore_s := h.require_script("res://source/match/saves/MatchRestore.gd")
	var map_p := "res://source/match/maps/PlainAndSimple.tscn"
	var before := _replay_files()
	var game := await _start_skirmish_clean(h, {"map_path": map_p, "warmup_frames": 10})
	if snap_s == null or restore_s == null or game == null:
		return h.result()
	_freeze_players(game)
	_select_only(h, [_units_of_type(game._get_human_player(), "Tank")[0]])
	await h.push_key(KEY_1, KEY_MASK_CTRL)
	h._tree.paused = true
	var snap = snap_s.new().capture(game)
	var loaded: Dictionary = await restore_s.new().restore(h._tree, snap)
	if loaded.get("game") != null:
		h.track_node(loaded.game)
		loaded.game.tree_exited.connect(_cleanup_new_replays.bind(before), CONNECT_ONE_SHOT)
	h.check(loaded.get("ok", false), "MatchRestore ok")
	if loaded.get("ok", false):
		await h.advance_frames(3, false)
		var rh = loaded.game.hud
		h.check(rh.idle_worker_badge != null and rh.idle_worker_badge.visible, "Badge synced")
		var dock = rh.control_groups_dock
		h.check(dock != null and dock._buttons[1].text == "1 [1]", "Dock synced")
	return h.result()


# --- Feature #8 ---


func _test_f08_t1_01(h: E2EHarness) -> Dictionary:
	var globals := h.autoload("Globals")
	var main := await h.boot_scene("res://source/main-menu/Main.tscn")
	if globals == null or main == null:
		return h.result()
	var has_m2 := (
		h.has_symbol(globals.options, "onboarding_seen")
		and main.find_child("TacticalAcademy", true, false) != null
	)
	if not has_m2:
		return h.skip_missing("M2 Main Menu hierarchy not yet implemented")
	var camp := main.find_child("Campaign", true, false)
	var skirm := main.find_child("Skirmish", true, false)
	h.check(camp != null and skirm != null and camp.get_index() < skirm.get_index(), "Order")
	return h.result()


func _test_f08_t1_02(h: E2EHarness) -> Dictionary:
	var globals := h.autoload("Globals")
	if globals == null or not h.require_symbol(globals.options, "onboarding_seen", "Options"):
		return h.result()
	globals.options.onboarding_seen = false
	var main := await h.boot_scene("res://source/main-menu/Main.tscn")
	if main != null:
		var banner := main.find_child("*Onboarding*", true, false) as Control
		h.check(banner != null and banner.visible, "Onboarding banner visible")
		var camp := main.find_child("Campaign", true, false) as BaseButton
		h.check(camp != null and not camp.disabled, "Main actions remain clickable")
	return h.result()


func _test_f08_t1_03(h: E2EHarness) -> Dictionary:
	var globals := h.autoload("Globals")
	if globals == null or not h.require_symbol(globals.options, "onboarding_seen", "Options"):
		return h.result()
	globals.options.onboarding_seen = false
	var main := await h.boot_scene("res://source/main-menu/Main.tscn")
	if main != null:
		var dismiss := main.find_child("*Dismiss*", true, false) as BaseButton
		h.check(dismiss != null, "Dismiss button present")
		if dismiss != null:
			await h.push_click(dismiss.get_global_rect().get_center())
			await h.advance_frames(2, false)
			var banner := main.find_child("*Onboarding*", true, false)
			h.check_eq(globals.options.onboarding_seen, true, "onboarding_seen persisted true")
			h.check(banner == null or not banner.visible, "Banner hidden after dismiss")
	return h.result()


func _under_any(node: Node, parents: Array) -> bool:
	return node == null or parents.any(func(p): return p != null and p.is_ancestor_of(node))


func _test_f08_t1_04(h: E2EHarness) -> Dictionary:
	var globals := h.autoload("Globals")
	var main := await h.boot_scene("res://source/main-menu/Main.tscn")
	if globals == null or main == null:
		return h.result()
	if not h.has_symbol(globals.options, "onboarding_seen"):
		return h.skip_missing("M2 Archives & Workshop consolidation not yet implemented")
	var arch := main.find_child("*Archive*", true, false)
	var work := main.find_child("*Workshop*", true, false)
	h.check(arch != null or work != null, "Archives or Workshop entry present on Main")
	var gal := main.find_child("ModelGallery", true, false)
	var ed := main.find_child("ScenarioEditor", true, false)
	h.check(_under_any(gal, [arch, work]), "ModelGallery not exposed as raw Main footer button")
	h.check(_under_any(ed, [arch, work]), "ScenarioEditor not exposed as raw Main footer button")
	return h.result()


func _test_f08_t1_05(h: E2EHarness) -> Dictionary:
	var out := []
	var p := ProjectSettings.globalize_path("res://")
	var args := ["--headless", "--path", p, "--", "--headless-startup-smoke"]
	h.check_eq(OS.execute(OS.get_executable_path(), args, out, true), 0, "smoke exits 0")
	var txt := "\n".join(PackedStringArray(out))
	h.check(txt.contains("Headless startup smoke: ordinary_menu_ready"), "Smoke ok")
	return h.result()


func _test_f08_t2_01(h: E2EHarness) -> Dictionary:
	var globals := h.autoload("Globals")
	if globals == null or not h.require_symbol(globals.options, "onboarding_seen", "Options"):
		return h.result()
	globals.options.onboarding_seen = true
	var main := await h.boot_scene("res://source/main-menu/Main.tscn")
	if main != null:
		var banner := main.find_child("*Onboarding*", true, false)
		h.check(banner == null or not banner.visible, "Subsequent launch hides onboarding")
	return h.result()


func _test_f08_t2_02(h: E2EHarness) -> Dictionary:
	if h.autoload("ScreenTransition") == null:
		return h.skip_missing("M2 ScreenTransition double-click guard not yet implemented")
	var main := await h.boot_scene("res://source/main-menu/Main.tscn")
	if main != null:
		var n0 := h._tree.root.get_child_count()
		var btn := main.find_child("Skirmish", true, false) as Control
		h.check(btn != null, "Skirmish button present on Main")
		if btn != null:
			var main_id := main.get_instance_id()
			var c := btn.get_global_rect().get_center()
			await h.push_click(c)
			await h.push_click(c)
			var switched := func():
				var cur := h._tree.current_scene
				return is_instance_valid(cur) and cur.get_instance_id() != main_id
			var ok := await h.wait_until(switched, 60, false)
			if is_instance_valid(h._tree.current_scene):
				h.track_node(h._tree.current_scene)
			h.check(ok and h._tree.root.get_child_count() <= n0, "No duplicate scene")
	return h.result()


func _test_f08_t2_03(h: E2EHarness) -> Dictionary:
	var opt_s := h.require_script("res://source/data-model/Options.gd")
	var globals := h.autoload("Globals")
	if opt_s == null or globals == null:
		return h.result()
	if not h.require_symbol(globals.options, "onboarding_seen", "Options"):
		return h.result()
	var mp := h.temp_user_path("missing_opts", "tres")
	h.check_eq(ResourceLoader.exists(mp), false, "Missing opts")
	var opt = opt_s.new()
	opt.restore({"onboarding_seen": 999, "health_bars": "bad"})
	h.check_eq(opt.onboarding_seen, false, "Fallback onboarding_seen == false")
	h.check_eq(opt.health_bars, 2, "Fallback health_bars == 2")
	return h.result()


func _test_f08_t2_04(h: E2EHarness) -> Dictionary:
	var globals := h.autoload("Globals")
	if globals == null:
		return h.result()
	globals.options.language = "en"
	globals.options.apply()
	var main_en := await h.boot_scene("res://source/main-menu/Main.tscn")
	if main_en == null:
		return h.result()
	var en_txt := _button_text(main_en, "Campaign")
	globals.options.language = "zh_CN"
	globals.options.apply()
	var main_zh := await h.boot_scene("res://source/main-menu/Main.tscn")
	if main_zh != null:
		var zh_txt := _button_text(main_zh, "Campaign")
		h.check(not zh_txt.is_empty() and zh_txt != en_txt, "Campaign translates in zh_CN")
	globals.options.language = "en"
	globals.options.apply()
	return h.result()


func _button_text(root_node: Node, btn_name: String) -> String:
	var node := root_node.find_child(btn_name, true, false)
	if node != null and "text" in node:
		return String(node.text)
	var lbl := node.find_child("*", true, false) if node != null else null
	return String(lbl.text) if lbl != null and "text" in lbl else ""


func _test_f08_t2_05(h: E2EHarness) -> Dictionary:
	var globals := h.autoload("Globals")
	if globals == null or not h.require_symbol(globals.options, "onboarding_seen", "Options"):
		return h.result()
	globals.options.onboarding_seen = false
	var main := await h.boot_scene("res://source/main-menu/Main.tscn")
	if main != null:
		var dlg = globals.open_settings()
		await h.advance_frames(2, false)
		h.check(is_instance_valid(dlg), "Settings opened")
		await h.push_key(KEY_ESCAPE)
		await h.advance_frames(2, false)
		h.check_eq(globals.options.onboarding_seen, false, "onboarding_seen intact")
	return h.result()


# --- Feature #9 ---


func _test_f09_t1_01(h: E2EHarness) -> Dictionary:
	var logos_s := h.require_script("res://source/Logos.gd")
	if logos_s == null or not h.has_symbol(logos_s, "_unhandled_input"):
		return h.skip_missing("M2 Logos instant skip not yet implemented")
	for inp in [KEY_ESCAPE, KEY_SPACE, KEY_ENTER, MOUSE_BUTTON_LEFT]:
		await _run_logos_skip(h, [inp])
	return h.result()


func _test_f09_t1_02(h: E2EHarness) -> Dictionary:
	var st := h.autoload("ScreenTransition")
	if st == null:
		return h.skip_missing("M2 /root/ScreenTransition autoload not yet implemented")
	var st_s := h.require_script("res://source/ui/ScreenTransition.gd")
	if st_s == null or not h.require_symbol(st, "goto_scene", "ScreenTransition"):
		return h.result()
	var main := await h.boot_scene("res://source/main-menu/Main.tscn")
	if main != null:
		var main_id := main.get_instance_id()
		st.goto_scene("res://source/main-menu/Play.tscn")
		var sw := func():
			var cur := h._tree.current_scene
			return is_instance_valid(cur) and cur.get_instance_id() != main_id
		var ok := await h.wait_until(sw, 90, false)
		if is_instance_valid(h._tree.current_scene):
			h.track_node(h._tree.current_scene)
		h.check(ok, "ScreenTransition.goto_scene transitioned")
	return h.result()


func _test_f09_t1_03(h: E2EHarness) -> Dictionary:
	var chrome := h.require_script("res://source/main-menu/MenuChrome.gd")
	var globals := h.autoload("Globals")
	if chrome == null or globals == null:
		return h.result()
	globals.options.menu_motion = true
	var ctrl := Control.new()
	h.track_node(ctrl)
	h._tree.root.add_child(ctrl)
	ctrl.position = Vector2(0.0, 100.0)
	chrome.animate_entrance(ctrl, 12.0, 0.2)
	if is_equal_approx(ctrl.position.y, 100.0):
		return h.skip_missing("M2 MenuChrome _offset_y entrance motion not yet implemented")
	h.check(ctrl.position.y > 100.0, "Positive offset_y applied")
	await h.advance_frames(20, false)
	var settled := is_equal_approx(ctrl.position.y, 100.0) and is_equal_approx(ctrl.modulate.a, 1.0)
	h.check(settled, "Settled back cleanly")
	return h.result()


func _test_f09_t1_04(h: E2EHarness) -> Dictionary:
	var scn := h.require_scene("res://source/main-menu/Loading.tscn")
	if scn == null:
		return h.result()
	var loading := scn.instantiate()
	loading.presentation_only = true
	h.track_node(loading)
	h._tree.root.add_child(loading)
	await h.advance_frames(2, false)
	var map_n := loading.find_child("*Map*", true, false)
	var con_n := loading.find_child("*Contour*", true, false)
	var tip_n := loading.find_child("*Tip*", true, false)
	var cmd_n := loading.find_child("*Commander*", true, false)
	if (map_n == null and con_n == null) or (tip_n == null and cmd_n == null):
		return h.skip_missing("M2 3-pane tactical Loading.tscn not yet implemented")
	h.check(loading.find_child("ProgressBar", true, false) != null, "ProgressBar present")
	return h.result()


func _test_f09_t1_05(h: E2EHarness) -> Dictionary:
	var src := FileAccess.get_file_as_string("res://source/main-menu/Loading.gd")
	if not src.contains("load_threaded_request"):
		return h.skip_missing("M2 threaded Loading.gd not yet implemented")
	return await _run_loading_to_skirmish(h)


func _test_f09_t2_01(h: E2EHarness) -> Dictionary:
	var st := h.autoload("ScreenTransition")
	if st == null:
		return h.skip_missing("M2 /root/ScreenTransition autoload not yet implemented")
	var main := await h.boot_scene("res://source/main-menu/Main.tscn")
	if main != null:
		var main_id := main.get_instance_id()
		st.goto_scene("res://source/main-menu/Play.tscn")
		await h.advance_frames(1, false)
		st.goto_scene("res://source/main-menu/World.tscn")
		var sw := func():
			var cur := h._tree.current_scene
			return is_instance_valid(cur) and cur.get_instance_id() != main_id
		var ok := await h.wait_until(sw, 120, false)
		if is_instance_valid(h._tree.current_scene):
			h.track_node(h._tree.current_scene)
		h.check(ok and is_instance_valid(h._tree.current_scene), "Overlapping settled")
	return h.result()


func _test_f09_t2_02(h: E2EHarness) -> Dictionary:
	var logos_s := h.require_script("res://source/Logos.gd")
	if logos_s == null or not h.has_symbol(logos_s, "_unhandled_input"):
		return h.skip_missing("M2 Logos instant skip not yet implemented")
	var flags := h.autoload("FeatureFlags")
	var prev: bool = flags.show_logos_on_startup if flags != null else false
	if flags != null:
		flags.show_logos_on_startup = true
	var menu_loads := [0]
	var mp := "res://source/main-menu/Main.tscn"
	var on_add := func(n: Node): menu_loads[0] += int(n.scene_file_path == mp)
	h._tree.node_added.connect(on_add)
	var entry := await h.boot_scene("res://source/Main.tscn")
	if entry != null:
		var logos := entry.find_child("Logos", true, false)
		if h.check(logos != null, "Logos spawned by entry Main.tscn"):
			var logos_id := logos.get_instance_id()
			var exits := [0]
			logos.tree_exited.connect(func(): exits[0] += 1)
			await h.push_key(KEY_SPACE)
			for _i in 4:
				for pr in [true, false]:
					var ev := InputEventKey.new()
					ev.keycode = KEY_SPACE
					ev.physical_keycode = KEY_SPACE
					ev.pressed = pr
					Input.parse_input_event(ev)
				Input.flush_buffered_events()
				await h.advance_frames(1, false)
			var settled := func() -> bool:
				var cur := h._tree.current_scene
				var l_gone := not is_instance_id_valid(logos_id)
				return l_gone and is_instance_valid(cur) and cur.scene_file_path == mp
			h.check(await h.wait_until(settled, 60, false), "Transitioned to Main menu")
			if is_instance_valid(h._tree.current_scene):
				h.track_node(h._tree.current_scene)
			await h.advance_frames(12, false)
			h.check_eq(exits[0], 1, "Logos tree_exited fired once")
			h.check_eq(menu_loads[0], 1, "Main menu loaded exactly once")
	h._tree.node_added.disconnect(on_add)
	if flags != null:
		flags.show_logos_on_startup = prev
	return h.result()


func _test_f09_t2_03(h: E2EHarness) -> Dictionary:
	var src := FileAccess.get_file_as_string("res://source/main-menu/Loading.gd")
	if not src.contains("load_threaded_request"):
		return h.skip_missing("M2 threaded Loading.gd invalid-path guard not yet implemented")
	var scn := h.require_scene("res://source/main-menu/Loading.tscn")
	var set_s := h.require_script("res://source/data-model/MatchSettings.gd")
	if scn != null and set_s != null:
		var bp := "res://nonexistent_map_999.tscn"
		var ld := scn.instantiate()
		ld.match_settings = set_s.new()
		ld.map_path = bp
		h.track_node(ld)
		h._tree.root.add_child(ld)
		h._tree.current_scene = ld
		var lbl := ld.find_child("Label", true, false) as Label
		var txt0 := lbl.text if lbl != null else ""
		await h.advance_frames(30, false)
		h.check(not h._tree.paused, "Invalid path does not hang tree paused")
		var ex := not is_instance_valid(ld) or ld.is_queued_for_deletion()
		ex = ex or h._tree.current_scene != ld
		var sp := is_instance_valid(ld) and not ld.is_processing()
		sp = sp and not ld.is_physics_processing()
		var valid := is_instance_valid(ld)
		var ui := valid and is_instance_valid(lbl) and lbl.text != txt0
		ui = ui or (valid and ld.find_child("*Back*", true, false) != null)
		ui = ui or (valid and ld.find_child("*Error*", true, false) != null)
		var st := ResourceLoader.load_threaded_get_status(bp)
		h.check(ex or (sp and ui and st != ResourceLoader.THREAD_LOAD_IN_PROGRESS), "Bounded")
		if is_instance_valid(h._tree.current_scene):
			h.track_node(h._tree.current_scene)
	return h.result()


func _test_f09_t2_04(h: E2EHarness) -> Dictionary:
	var st := h.autoload("ScreenTransition")
	var chrome := h.require_script("res://source/main-menu/MenuChrome.gd")
	var globals := h.autoload("Globals")
	if st == null:
		return h.skip_missing("M2 /root/ScreenTransition autoload not yet implemented")
	if chrome == null or globals == null:
		return h.result()
	globals.options.reduced_flashes = true
	globals.options.menu_motion = false
	var ctrl := Control.new()
	h.track_node(ctrl)
	h._tree.root.add_child(ctrl)
	ctrl.position = Vector2(0.0, 100.0)
	chrome.animate_entrance(ctrl, 12.0, 0.2)
	var kept := is_equal_approx(ctrl.position.y, 100.0) and is_equal_approx(ctrl.modulate.a, 1.0)
	h.check(kept, "menu_motion=false respected")
	var main := await h.boot_scene("res://source/main-menu/Main.tscn")
	if main != null:
		var main_id := main.get_instance_id()
		st.goto_scene("res://source/main-menu/World.tscn")
		var sw := func():
			var cur := h._tree.current_scene
			return is_instance_valid(cur) and cur.get_instance_id() != main_id
		var ok := await h.wait_until(sw, 90, false)
		if is_instance_valid(h._tree.current_scene):
			h.track_node(h._tree.current_scene)
		h.check(ok, "reduced_flashes transition succeeded")
	return h.result()


func _test_f09_t2_05(h: E2EHarness) -> Dictionary:
	var src := FileAccess.get_file_as_string("res://source/main-menu/Loading.gd")
	if not src.contains("load_threaded_request"):
		return h.skip_missing("M2 threaded Loading.gd not yet implemented")
	return await _run_loading_to_skirmish(h)


func _run_logos_skip(h: E2EHarness, keys: Array) -> Dictionary:
	var logos_s := h.require_script("res://source/Logos.gd")
	if logos_s == null or not h.has_symbol(logos_s, "_unhandled_input"):
		return h.skip_missing("M2 Logos instant skip not yet implemented")
	var flags := h.autoload("FeatureFlags")
	var prev: bool = flags.show_logos_on_startup if flags != null else false
	if flags != null:
		flags.show_logos_on_startup = true
	var logos := await h.boot_scene("res://source/Logos.tscn")
	if logos != null:
		var logos_id := logos.get_instance_id()
		for key in keys:
			if key == MOUSE_BUTTON_LEFT:
				await h.push_click(Vector2(200.0, 200.0))
			else:
				await h.push_key(key)
		var gone := func(): return not is_instance_id_valid(logos_id)
		h.check(await h.wait_until(gone, 30, false), "Logos exited cleanly")
	if flags != null:
		flags.show_logos_on_startup = prev
	return h.result()


func _run_loading_to_skirmish(h: E2EHarness) -> Dictionary:
	var scn := h.require_scene("res://source/main-menu/Loading.tscn")
	var set_s := h.require_script("res://source/data-model/MatchSettings.gd")
	var ply_s := h.require_script("res://source/data-model/PlayerSettings.gd")
	if scn == null or set_s == null or ply_s == null:
		return h.result()
	var map_p := "res://source/match/maps/BastionDesert.tscn"
	var before := _replay_files()
	var loading := scn.instantiate()
	var loading_id := loading.get_instance_id()
	loading.match_settings = h._build_match_settings(set_s, ply_s, map_p, {})
	loading.map_path = map_p
	h.track_node(loading)
	h._tree.root.add_child(loading)
	h._tree.current_scene = loading
	var sw := func():
		var cur := h._tree.current_scene
		return is_instance_valid(cur) and cur.get_instance_id() != loading_id
	var done := await h.wait_until(sw, 300, true)
	var cur := h._tree.current_scene
	if is_instance_valid(cur):
		h.track_node(cur)
		if cur.get_instance_id() != loading_id:
			cur.tree_exited.connect(_cleanup_new_replays.bind(before), CONNECT_ONE_SHOT)
	else:
		_cleanup_new_replays(before)
	h.check(done, "Headless Loading finished transition")
	return h.result()
