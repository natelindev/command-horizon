extends "res://tests/e2e/E2ESuiteBase.gd"

const M := "res://source/match/"
const MM := "res://source/main-menu/"
const DM := "res://source/data-model/"
const HUB_GD := "campaign/CampaignHubState.gd"
const SCEN_GD := "campaign/CampaignScenario.gd"
const ACAD_GD := "academy/TacticalAcademy.gd"
const BRIEF_JSON := "res://assets/audio/campaign/briefings.json"
const LATEST_DIR := "user://replays/latest"
const BAD_ZH_CSV := (
	"铁壁局|螺旋集团|赫利克斯|自由边境联盟|边疆契约|材料|原料|电子元件|电路|精炼晶核|后勤储备|补给值|支援能量|神盾元帅|阿吉斯|暗影妮克斯|幽影尼克丝|尼克丝|尼克斯|铁鸦|"
	+ "游侠洛克|探路者鲁克|鲁克|骡式运输车|通量掠行车|通量悬浮采集艇|先驱战车|先驱者|战斗运输平台|战斗平台|前线精炼厂|前线精炼站|工业冶炼厂|移动精炼车|英雄 · |英雄·"
)
const LOCKED_CSV := (
	"Bastion Directorate=堡垒统辖局|Helix Systems=螺旋系统|Free Frontier Coalition=自由边疆联盟|Materials=原矿|"
	+ "Electronics=精炼核心|Marshal Aegis=埃吉斯元帅|Spectre Nyx=幽影妮克斯|Pathfinder Rook=斥候洛克|"
	+ "Wren=雷恩|Mule Hauler=骡式重型采集车|Flux Skimmer=通量采集艇|Scrapper rig=拾荒工程车|Worker=采集车|"
	+ "Outrider=先驱突袭车|Battle Rig=战斗运输车|Crack-Rig=裂解蒸馏车|Industrial Smelter=工业冶炼炉|Phase Condenser=相位冷凝塔"
)
const SPECS_CSV := (
	"T4_01_first_launch_academy_to_bastion01|8|1,2,8,9,21,22,23,25|Onboarding->Academy->Bastion01;"
	+ "T4_02_bastion_skirmish_macro_micro_finale|20|3,4,5,10,11,12,13,14,15,16,17,20|Bastion v AI;"
	+ "T4_03_helix_micro_phase_economy|15|4,11,14,15,16,17,18,19|Helix micro & phase economy;"
	+ "T4_04_frontier_asymmetric_raid_salvage|19|4,16,17,18,19|Frontier raiding & salvage;"
	+ "T4_05_pause_precast_steal_snapshot_v24|6|3,6,11,14,15,16|Pause precast & Snapshot v24;"
	+ "T4_06_rashomon_causal_bastion04_to_frontier04|23|21,23|Rashomon cross-campaign chain;"
	+ "T4_07_helix_armory_pruning_cantor_archive|24|2,13,21,22,23,24|Helix 04->05 CANTOR climax;"
	+ "T4_08_frontier_briefing_coalition_wartrain|24|20,22,23,24|Frontier 05 War-Train finale;"
	+ "T4_09_tactical_academy_5_stage_gold_mastery|25|14,18,19,21,25|Academy 5-stage Gold;"
	+ "T4_10_3d_codex_damage_identity_firing_range|25|2,10,12,25|3D Codex & damage identity;"
	+ "T4_11_meridian_conquest_3_act_ascension_replay|26|5,19,26|Conquest 3-act & Ascension;"
	+ "T4_12_last_stand_10_wave_and_coop_readiness|27|13,20,24,27|Last Stand 10-wave & co-op;"
	+ "T4_13_workshop_rtsmap_to_skirmish_snapshot_v24|27|6,20,27|Workshop .rtsmap -> v24;"
	+ "T4_14_zh_cn_l10n_options_glossary_and_archives|7|6,7,10,22|zh_CN L10n, Options & v24"
)


func suite_id() -> String:
	return "Suite08"


func suite_name() -> String:
	return "Real-World End-to-End Scenarios"


func register_tests() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for raw in SPECS_CSV.split(";"):
		var p := raw.split("|")
		var fs: Array[int] = []
		fs.assign(Array(p[2].split(",")).map(func(f): return int(f)))
		out.append({"id": p[0], "feature_id": int(p[1]), "tier": 4, "title": p[3]})
		out[-1].merge({"method": "_test_" + p[0].left(5).to_lower(), "features": fs})
	return out


func _dir_files(dp: String, ext := "") -> Array[String]:
	var out: Array[String] = []
	var gp := ProjectSettings.globalize_path(dp)
	var d := DirAccess.open(gp) if DirAccess.dir_exists_absolute(gp) else null
	for fn in d.get_files() if d != null else PackedStringArray():
		if ext.is_empty() or fn.ends_with(ext):
			out.append(gp.path_join(fn))
	return out


func _rm_user(p: String) -> void:
	if FileAccess.file_exists(p):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


func _has_txt(p: String, a: String, b := "") -> bool:
	var s := FileAccess.get_file_as_string(p) if FileAccess.file_exists(p) else ""
	return a in s or (not b.is_empty() and b in s)


func _clean_replays(before_l: Array[String], before_p: Array[String] = []) -> void:
	for fp in _dir_files(LATEST_DIR):
		if fp not in before_l and (fp.ends_with(".rtsreplay") or fp.ends_with(".part")):
			_rm_user(fp)
	for fp in _dir_files("user://replays", ".rtsreplay"):
		if fp not in before_p:
			_rm_user(fp)


func _discard_rec(g: Node) -> Node:
	var rec := g.get_node_or_null("LocalReplayRecorder") if is_instance_valid(g) else null
	if rec != null:
		rec._wait_task()
		if rec._replay != null:
			rec._replay.discard_staged()
		rec._replay = null
		for k in ["_started", "_finished", "_disabled"]:
			rec.set(k, k != "_started")
		rec.set_physics_process(false)
		g.remove_meta("replay_recorder")
	return g


func _sk_clean(h: E2EHarness, opts := {}, keep_rec := false) -> Node:
	var before := _dir_files(LATEST_DIR)
	var g := await h.start_skirmish(opts)
	g = g if keep_rec else _discard_rec(g)
	if g != null:
		g.tree_exited.connect(_clean_replays.bind(before), CONNECT_ONE_SHOT)
	else:
		_clean_replays(before)
	return g


func _bak_hub(rd := {}, hp_p := "") -> Dictionary:
	var out := {"_before": _dir_files(LATEST_DIR)} if rd.is_empty() else {}
	for p in ["user://campaign-hub.json", "user://campaign-progress.json"]:
		if rd.is_empty():
			var ex := FileAccess.file_exists(p)
			out[p] = [ex, FileAccess.get_file_as_bytes(p) if ex else PackedByteArray()]
		elif rd[p][0]:
			FileAccess.open(p, FileAccess.WRITE).store_buffer(rd[p][1])
		else:
			_rm_user(p)
	if not hp_p.is_empty():
		_rm_user(hp_p + ".hub")
	if rd.has("_before"):
		_clean_replays(rd["_before"])
	return out


func _find(p: Node, role: String) -> Node:
	for c in p.get_children() if p != null else []:
		if "type" in c and c.type == role and not c.is_queued_for_deletion():
			return c
	return null


func _enemy(g: Node) -> Node:
	var hp: Node = g._get_human_player()
	for p in g.get_tree().get_nodes_in_group("players"):
		if p != hp and "faction" in p:
			return p
	return null


func _sp(h: E2EHarness, g: Node, ply: Node, role: String, pos := Vector3(20, 0, 20)) -> Node:
	var p: String = h.load_script(M + "FactionCatalog.gd").scene_path(ply.faction, role)
	var u: Node = (h.load_script(p) as PackedScene).instantiate()
	g._setup_and_spawn_unit(u, Transform3D(Basis(), pos), ply, false)
	await h.advance_frames(2, true)
	return u


func _sel(g: Node, units: Array) -> void:
	var u := g.get_node("/root/Utils")
	u.Match.select_units(u.Set.from_array(units))


func _free_node(h: E2EHarness, n: Variant, frames := 4) -> void:
	if is_instance_valid(n) and n is Node:
		var tree := h.autoload("Globals").get_tree()
		tree.current_scene = null if tree.current_scene == n else tree.current_scene
		n.queue_free()
		await h.advance_frames(frames, false)


func _no_shake(h: E2EHarness, cam: Node, ctx: String) -> void:
	if not h.check(cam != null, "Missing IsometricCamera3D in " + ctx):
		return
	for m in ["add_trauma", "cinematic_impulse"]:
		if cam.has_method(m):
			cam.call(m, 1.0)
	await h.advance_frames(3, false)
	for p in ["trauma", "h_offset", "v_offset"]:
		h.check(not (p in cam) or is_zero_approx(float(cam.get(p))), "%s: %s != 0" % [ctx, p])


func _verify_new_replays(h: E2EHarness, dp: String, before: Array[String]) -> void:
	var pb_s := h.require_script(M + "network/ReplayPlayback.gd")
	for fp in _dir_files(dp, ".rtsreplay") if pb_s != null else []:
		if fp not in before:
			var pb: Variant = pb_s.new()
			h.autoload("Globals").get_tree().root.add_child(h.track_node(pb))
			var ok: bool = await pb.open(fp)
			h.check(ok and pb.seek(pb.duration) and pb.last_hash == pb.archive.footer.hash, fp)
			pb.shutdown()


func _snap_v24(h: E2EHarness, g: Node) -> Dictionary:
	var sc := h.require_script(M + "saves/MatchSnapshot.gd")
	var vc := h.require_script(M + "saves/SnapshotSchema.gd")
	var rc := h.require_script(M + "saves/MatchRestore.gd")
	if sc == null or vc == null or rc == null or g == null:
		return {}
	g.get_tree().paused = true
	var snap: Variant = sc.new().capture(g)
	var ok_v: bool = snap != null and int(snap.snapshot_version) == 24
	h.check(ok_v and vc.new().validate(snap), "Valid v24 snapshot required")
	var ld: Dictionary = await rc.new().restore(g.get_tree(), snap)
	if ld.get("ok", false) and is_instance_valid(ld.get("game")):
		_discard_rec(h.track_node(ld["game"]))
	h.check(bool(ld.get("ok", false)), "MatchRestore failed")
	return {"snap": snap, "loaded": ld}


func _mount_game(h: E2EHarness, game: Node, frames: int) -> void:
	h.autoload("SaveManager").autosaves_enabled = false
	var tree := h.autoload("Globals").get_tree()
	tree.root.add_child(game)
	tree.current_scene = game
	if game.get_node_or_null("IsometricCamera3D") != null:
		game.get_node("IsometricCamera3D").set_physics_process(false)
	await h.advance_frames(frames, true)


func _mount_match(h: E2EHarness, sp: String, st: Resource, frames: int) -> Node:
	var s_scn := h.require_scene(sp)
	var m_scn := h.require_scene(st.map_path)
	if s_scn == null or m_scn == null:
		return null
	var g: Node = h.track_node(s_scn.instantiate())
	g.settings = st
	g.map = m_scn.instantiate()
	if st.get("scenario") is Dictionary and not st.scenario.is_empty():
		g.map.scenario = st.scenario.duplicate(true)
	for k in st.get_meta("p_hub", {}):
		if not String(st.get_meta("p_hub")[k]).is_empty():
			g.set(k, String(st.get_meta("p_hub")[k]))
	await _mount_game(h, g, frames)
	return g


func _start_mission(h: E2EHarness, mid: String, p := "", hub := "") -> Node:
	var cat := h.require_script(M + "campaign/CampaignCatalog.gd")
	var op: Dictionary = cat.operations().get(mid, {}) if cat != null else {}
	var mp := String(op.get("map", ""))
	if op.is_empty() or mp.is_empty():
		h.skip_missing("Missing campaign mission entry: " + mid)
		return null
	var c := h.autoload("Constants")
	var ep := {"controller": c.PlayerType.SIMPLE_CLAIRVOYANT_AI, "color": c.Player.COLORS[1]}
	ep["faction"] = op.get("enemy", "bastion")
	var hp := {"controller": c.PlayerType.HUMAN, "faction": op.get("faction", "bastion")}
	var ms := h.load_script(DM + "MatchSettings.gd")
	var ps := h.load_script(DM + "PlayerSettings.gd")
	var st := h._build_match_settings(ms, ps, mp, {"mission_id": mid, "players": [hp, ep]})
	st.set_meta("p_hub", {"progress_path": p, "hub_state_path": hub})
	var g := await _mount_match(h, String(op.get("scene", M + "Skirmish.tscn")), st, 15)
	var st_n: Node = g.get("campaign_story") if g != null else null
	if is_instance_valid(st_n) and st_n.cinematic:
		st_n.skip_briefing()
	return g


func _read_hub(h: E2EHarness, path: String) -> Variant:
	var st: Variant = h.load_script(M + HUB_GD).new()
	st.read_state(path)
	return st


func _gate(h: E2EHarness, spec_csv: String) -> bool:
	for item in spec_csv.split(";", false):
		var cut := item.find(":", 4 if item.begins_with("res://") else 0)
		var rp := item if cut < 0 else item.left(cut)
		var res := h.require_script(rp if rp.begins_with("res://") else M + rp)
		if res == null or (cut >= 0 and not h.require_symbol(res, item.substr(cut + 1), rp)):
			return false
	return true


func _test_t4_01(h: E2EHarness) -> Dictionary:
	var st := h.autoload("ScreenTransition")
	var gl := h.autoload("Globals")
	if st == null or gl == null or not h.require_symbol(gl.options, "onboarding_seen", "Options"):
		return h.skip_missing("M2 /root/ScreenTransition or onboarding_seen")
	var sp := "res://source/Logos.gd:_unhandled_input;" + ACAD_GD + ":launch_trial;"
	if not _gate(h, sp + MM + "ParallaxCommandDeck.gd;" + SCEN_GD):
		return h.result()
	var bak := _bak_hub()
	var fl := h.autoload("FeatureFlags")
	var prev_l: bool = fl.show_logos_on_startup
	fl.show_logos_on_startup = true
	var logos := await h.boot_scene("res://source/Logos.tscn")
	if logos != null:
		var logos_ref: WeakRef = weakref(logos)
		await h.push_key(KEY_SPACE)
		h.check(await h.wait_until(func(): return logos_ref.get_ref() == null, 30, false), "Logos")
	fl.show_logos_on_startup = prev_l
	gl.options.onboarding_seen = false
	var main := await h.boot_scene(MM + "Main.tscn")
	if main != null:
		var bn := main.find_child("*Onboarding*", true, false) as Control
		var dm := main.find_child("*Dismiss*", true, false) as BaseButton
		h.check(bn != null and bn.visible and dm != null, "Onboarding badge")
		if dm != null:
			await h.push_click(dm.get_global_rect().get_center())
			await h.advance_frames(2, false)
			h.check(gl.options.onboarding_seen, "onboarding_seen set true")
		st.goto_scene(MM + "CampaignHub.tscn")
		var t := gl.get_tree()
		h.check(await h.wait_until(func(): return t.current_scene != main, 90, false), "Hub")
		if is_instance_valid(t.current_scene):
			var hub := h.track_node(t.current_scene)
			h.check(hub.find_children("*", "SubViewport", true, false).is_empty(), "2.5D Deck")
	var acad := h.load_script(M + ACAD_GD)
	var trial: Node = acad.launch_trial(1)
	if h.check(trial != null, "Trial 01 launched"):
		await _mount_game(h, h.track_node(trial), 8)
		var th := h.temp_user_path("t4_01_hub", "json")
		acad.record_medal("01", "gold", th)
		var s0: Variant = _read_hub(h, th)
		h.check(s0.tech_points > 0 and s0.academy_medals.get("01") == "gold", "Gold TP")
		await _free_node(h, trial, 3)
	var p01 := h.temp_user_path("t4_01_prog", "json")
	var g := await _start_mission(h, "supply_line", p01, h.temp_user_path("t4_01_mhub", "hub"))
	if g != null:
		var ru := g.get_tree().get_nodes_in_group("resource_units")
		h.check(not ru.any(func(d): return "resource_b" in d), "Zero ResourceB")
		var story: Node = g.get("campaign_story")
		h.check(story != null and "supply_line.intro" in story.seen, ".intro preserved")
		h.check(g.get("subtitles") != null and g.subtitles.layer == 12, "Subtitles layer 12")
		await _free_node(h, g, 4)
	_bak_hub(bak, p01)
	return h.result()


func _test_t4_02(h: E2EHarness) -> Dictionary:
	var gs := "units/SkyhookDropship.gd;units/AdvancedTank.gd:UNANCHOR_SECONDS;units/Hero.gd:"
	gs += "ability_definitions;hud/DirectOrders.gd:GROUP_SYNC_ABILITIES;hud/OrderRoutes.gd:"
	gs += "MAX_ROUTES;units/traits/ProductionQueue.gd:set_auto_repeat;players/skirmish-ai/"
	gs += "SkirmishDifficulty.gd:BRUTAL;players/skirmish-ai/SkirmishDifficulty.gd:PERSONALITIES"
	var ps_s := h.require_script(DM + "PlayerSettings.gd")
	var ms_s := h.require_script(DM + "MatchSettings.gd")
	var bp_s := h.require_script(M + "effects/BattlePresentation.gd")
	var kb_s := h.require_script("res://source/input/KeyBindings.gd")
	if not _gate(h, gs) or ps_s == null or ms_s == null or bp_s == null or kb_s == null:
		return h.result()
	var ps_o: Resource = ps_s.new()
	var ok := int(kb_s.VERSION) >= 8 and is_equal_approx(float(bp_s.COLLAPSE_SCALE), 0.35)
	for p in [[ps_o, "handicap"], [ps_o, "personality"], [ms_s.new(), "victory_mode"]]:
		ok = ok and h.require_symbol(p[0], p[1], "Settings")
	var r_ok := _has_txt(M + "hud/SkirmishResults.gd", "SaveReplayButton")
	if not ok or not r_ok or not _has_txt(MM + "Loading.gd", "load_threaded_request"):
		return h.skip_missing("M2/M3 Skirmish macro-micro-finale requirements pending")
	var bl := _dir_files(LATEST_DIR)
	var bp := _dir_files("user://replays", ".rtsreplay")
	var play := await h.boot_scene(MM + "Play.tscn")
	h.check(play != null and play._slots.size() >= 2, "Play lobby 2+ slots")
	await _free_node(h, play, 2)
	var diff := h.load_script(M + "players/skirmish-ai/SkirmishDifficulty.gd")
	var pt: Variant = h.autoload("Constants").PlayerType
	var pls := [
		{"controller": pt.HUMAN, "faction": "bastion"},
		{"controller": pt.SIMPLE_CLAIRVOYANT_AI, "faction": "helix", "difficulty": diff.BRUTAL},
	]
	var mp := M + "maps/BastionDesert.tscn"
	var st: Resource = h._build_match_settings(ms_s, ps_s, mp, {"players": pls})
	st.advanced_start = true
	st.victory_mode = "relay_domination"
	st.players[1].personality = "blitzkrieg"
	var g := await _mount_match(h, M + "Skirmish.tscn", st, 45)
	if g == null:
		_clean_replays(bl, bp)
		return h.result()
	h.check_eq(g.relay_scores[0], 500, "Relay Domination starts at 500")
	var hp: Node = g._get_human_player()
	hp.resource_a = 800
	hp.resource_b = 800
	var bar := _find(hp, "Barracks")
	bar.production_queue.set_auto_repeat("Infantry", true)
	h.check("Infantry" in bar.production_queue.auto_repeat_roles, "Auto-Repeat enabled")
	var aegis := await _sp(h, g, hp, "Hero", Vector3(20, 0, 22))
	var col := await _sp(h, g, hp, "AdvancedTank", Vector3(22, 0, 22))
	var ship := await _sp(h, g, hp, "SkyhookDropship", Vector3(24, 0, 22))
	h.check_eq(int(aegis.hp_max), 160, "Marshal Aegis 160 HP")
	col.abilities.trigger("siege_anchor")
	await h.advance_frames(40, true)
	var mo := h.load_script(M + "orders/ManualOrders.gd")
	col.manual_orders.submit(mo.point_order("move", Vector3(28, 0, 22)))
	await h.advance_frames(45, true)
	h.check(col.abilities.speed_factor() > 0.0 and ship.load_cargo(_find(hp, "Tank")), "Col/Sky")
	var ecc := _find(_enemy(g), "CommandCenter")
	var epos: Vector3 = ecc.global_position if ecc != null else Vector3.ZERO
	if ecc != null:
		ecc.hp = 0.0
	await h.advance_frames(2, true)
	h.autoload("Globals").options.reduced_flashes = false
	h.autoload("Globals").options.hud_motion = true
	var pres := g.get_node_or_null("BattlePresentation")
	if DisplayServer.get_name() == "headless" and not g.finished and pres != null:
		pres.begin_collapse(epos)
	h.check(is_equal_approx(Engine.time_scale, 0.35), "0.35x finale")
	g.surrender(_enemy(g))
	await h.wait_until(func(): return g.finished, 180, true)
	var ov: Node = g.hud._overlay
	var tabs := ov.find_children("*", "TabContainer", true, false) if ov != null else []
	h.check(not tabs.is_empty() and tabs[0].get_tab_count() == 3, "3-tab SkirmishResults")
	var sb: BaseButton = ov.find_child("SaveReplayButton", true, false) if ov != null else null
	if h.check(sb != null, "SaveReplayButton present"):
		sb.pressed.emit()
		await h.advance_frames(4, false)
	await _free_node(h, g, 5)
	await _verify_new_replays(h, "user://replays", bp)
	_clean_replays(bl, bp)
	return h.result()


func _test_t4_03(h: E2EHarness) -> Dictionary:
	var sp := "economy/HarvestingProfile.gd:CONDENSER_BOOST_RADIUS;units/Hero.gd:"
	sp += "ability_definitions;hud/DirectOrders.gd:GROUP_SYNC_ABILITIES;combat/Veterancy.gd:"
	sp += "ACE_PERKS;combat/Veterancy.gd:MAX_EXPERIENCE;network/NetworkProtocol.gd:CMD_WEAPON_MODE"
	if not _gate(h, sp) or int(h.load_script(M + "combat/Veterancy.gd").MAX_EXPERIENCE) != 550:
		return h.skip_missing("M3 Helix micro & phase economy requirements pending")
	var g := await _sk_clean(h, {"faction": "helix", "opponent": "helix"}, true)
	if g == null:
		return h.result()
	var rec := g.get_node_or_null("LocalReplayRecorder")
	await h.wait_until(func(): return rec != null and rec._started, 60, true)
	var hp: Node = g._get_human_player()
	var ep := _enemy(g)
	hp.resource_a = 800
	hp.resource_b = 800
	var cond := await _sp(h, g, hp, "PhaseCondenser", Vector3(24, 0, 20))
	var w := _find(hp, "Worker")
	w.global_position = Vector3(32, 0, 20)
	h.load_script(M + "economy/HarvestingProfile.gd").apply_delivery_boost(w)
	h.check(cond.refining.boost_left > 0.0, "14m Flux Skimmer condenser boost active")
	var nyx := await _sp(h, g, hp, "Hero", Vector3(20, 0, 24))
	h.check(int(nyx.hp_max) == 75 and int(nyx.shields_max) == 95, "Spectre Nyx 75+95")
	var cl := nyx.get_node_or_null("OpticalCloak")
	var is_cl := func():
		return bool(nyx.call("is_cloaked")) if nyx.has_method("is_cloaked") else cl.concealed
	if cl != null:
		cl.idle_left = 0.05
	await h.advance_frames(4 if cl != null else 95, true)
	h.check(is_cl.call(), "Spectre Nyx cloaks")
	nyx.receive_damage(_find(ep, "Tank"), 10.0)
	h.check(not is_cl.call() and (cl == null or cl.idle_left >= 2.9), "Nyx 3.0s reset")
	var l0 := await _sp(h, g, hp, "CombatRobot", Vector3(16, 0, 48))
	var l1 := await _sp(h, g, hp, "CombatRobot", Vector3(20, 0, 48))
	var gate := h.load_script(M + "network/NetworkGate.gd")
	var kind: String = h.load_script(M + "network/NetworkProtocol.gd").CMD_WEAPON_MODE
	var wm := {"kind": kind, "player_id": 0, "mode": "interception", "unit_ids": [gate.id_for(l0)]}
	var wm_ok: bool = gate.intercept(l0, wm)
	h.check(wm_ok and "interception" in [l0.pending_weapon_mode, l0.weapon_mode], "WM")
	_sel(g, [l0, l1])
	g.hud.direct_orders.arm_ability("phase_shift")
	g.hud.direct_orders._commit_ability(l1.global_position + Vector3(4, 0, 0), null)
	var cd := func(u): return u.abilities.get_ability("phase_shift").cooldown_left > 0.0
	h.check(cd.call(l0) != cd.call(l1), "Smart subcast puts exactly 1 Lancer on CD")
	var kite := await _sp(h, g, hp, "Drone", Vector3(44, 0, 24))
	var sn := await _sp(h, g, ep, "SniperInfantry", Vector3(48, 0, 24))
	sn.optical_cloak.idle_left = 0.0
	await h.advance_frames(4, true)
	var obs: bool = sn.optical_cloak.concealed and g.battlefield.is_observed(hp, sn)
	h.check(kite != null and obs, "Kite Drone reveals stealth")
	var prism := await _sp(h, g, hp, "AdvancedTank", Vector3(20, 0, 32))
	h.check(h.load_script(M + "combat/CombatRules.gd").preparation_for(prism) > 0.0, "Prism")
	var tk := _find(hp, "Tank")
	tk.experience = 550.0
	tk.shields = 5.0
	tk.receive_damage(_find(ep, "Tank"), 10.0)
	var h_def: float = tk.hp
	tk.receive_damage(_find(ep, "Tank"), 20.0)
	h.check(h_def - tk.hp < 14.5, "Helix Gold Ace shield-break deflection")
	tk.shields = 10.0
	_find(ep, "Infantry").receive_damage(tk, 999.0)
	await h.advance_frames(2, true)
	h.check(tk.shields >= 10.0 + tk.shields_max * 0.24, "Helix Gold Ace restores 25% shield")
	await _free_node(h, g, 4)
	return h.result()


func _test_t4_04(h: E2EHarness) -> Dictionary:
	var sp := "economy/MacroEconomy.gd;units/non-player/ResourceUnit.gd:is_home_field;"
	sp += "units/AdvancedTank.gd:MORTAR_RANGE;units/non-player/Wreck.gd:original_refined_cost;"
	sp += "units/Hero.gd:ability_definitions;combat/Veterancy.gd:ACE_PERKS"
	var ok := _gate(h, sp)
	if not ok or h.load_script(M + "economy/MacroEconomy.gd").definitions("frontier").is_empty():
		return h.skip_missing("M3 Frontier raiding & salvage requirements pending")
	var g := await _sk_clean(h, {"faction": "frontier", "opponent": "bastion"})
	if g == null:
		return h.result()
	var hp: Node = g._get_human_player()
	hp.logistics = 20.0
	h.check(_find(hp, "CommandCenter").abilities.trigger("wasteland_mobilization"), "HQ [Q]")
	var rig := await _sp(h, g, hp, "CrackRig", Vector3(4, 0, 60))
	var dep: Node = g.get_tree().get_nodes_in_group("resource_units")[0]
	dep.is_home_field = false
	dep.global_position = Vector3(7, 0, 60)
	h.check(rig.refining.is_hot_zone(), "Crack-Rig hot-zone +40% active at expansion")
	dep.is_home_field = true
	h.check(not rig.refining.is_hot_zone(), "Crack-Rig base rate at home_field")
	var bt := await _sp(h, g, hp, "AdvancedTank", Vector3(20, 0, 28))
	var gm: Node = bt.get_node("GarrisonMount")
	for i in 4:
		var p := Vector3(20.0 + (i % 2) * 1.6 - 0.8, 0.0, 28.0 + (1.0 if i < 2 else -1.0))
		h.check(gm.enter(await _sp(h, g, hp, "Infantry", p)), "Rig enter %d" % i)
	h.check(bt.abilities.trigger("mortar_mode"), "Battle Rig [E] mortar")
	await h.advance_frames(50, true)
	h.check(is_equal_approx(bt.attack_range, 17.5) and gm.occupants.size() == 4, "Rig 17.5m+4")
	var rook := await _sp(h, g, hp, "Hero", Vector3(22, 0, 24))
	h.check_eq(int(rook.hp_max), 155, "Rook 155 HP")
	hp.technology.completed.append("salvage_war_machine")
	var w := _find(hp, "Worker")
	var wk_scn: PackedScene = h.load_script(M + "units/non-player/Wreck.tscn")
	var wks := [wk_scn.instantiate(), wk_scn.instantiate()]
	for idx in 2:
		wks[idx].player = _enemy(g)
		wks[idx].original_refined_cost = 10 if idx == 0 else 3
		g.map.add_child(wks[idx])
		wks[idx].global_position = w.global_position + Vector3(1.1 if idx == 0 else -1.1, 0, 0)
	await h.advance_frames(2, true)
	h.check(wks[0].dismantle(w) and not wks[1].dismantle(w), "Salvage >=6 ok, <6 rejected")
	await _free_node(h, g, 4)
	return h.result()


func _test_t4_05(h: E2EHarness) -> Dictionary:
	var sp := "handlers/UnitGroupSelectionHandler.gd:steal_to_group;Match.gd:hero_beacons;"
	sp += "units/actions/CastMoveAction.gd:_physics_process;hud/OrderRoutes.gd:drawn_route_count;"
	sp += "units/traits/ProductionQueue.gd:set_auto_repeat;res://source/input/KeyBindings.gd:VERSION"
	if not _gate(h, sp) or int(h.load_script("res://source/input/KeyBindings.gd").VERSION) < 8:
		return h.skip_missing("M2/M3 Pause pre-cast, steal & HeroBeacon v24 pending")
	var g := await _sk_clean(h, {"enable_camera": true})
	if g == null:
		return h.result()
	var hp: Node = g._get_human_player()
	var infs: Array = []
	for i in 14:
		infs.append(await _sp(h, g, hp, "Infantry", Vector3(16 + i % 4, 0, 18 + float(i) / 4.0)))
	_sel(g, infs)
	h.autoload("MatchSignals").terrain_targeted.emit(Vector3(32, 0, 28))
	await h.advance_frames(3, true)
	var ly := g.get_node_or_null("OwnershipLayer")
	var rs := h.load_script(M + "hud/OrderRoutes.gd")
	var rts := ly.get_children().filter(func(c): return c.get_script() == rs) if ly else []
	var rt: Node = rts[0] if not rts.is_empty() else null
	if not h.check(rt != null, "OrderRoutes missing"):
		return h.result()
	var rn: int = int(rt.call("drawn_route_count"))
	var pt_ok: bool = infs[0].manual_orders.current.has("point")
	h.check(rt != null and rn > 0 and rn <= 12 and pt_ok, "OrderRoutes renders <= 12 routes")
	await h.push_key(KEY_1, KEY_MASK_CTRL)
	_sel(g, [infs[0], _find(hp, "Tank")])
	await h.push_key(KEY_2, KEY_MASK_ALT)
	h.check(not infs[0].is_in_group("unit_group_1") and infs[0].is_in_group("unit_group_2"), "Stl")
	await h.push_key(KEY_F5, KEY_MASK_CTRL)
	var bm0: Vector3 = g.get_node("IsometricCamera3D").global_position
	hp.resource_a = 400
	_find(hp, "Barracks").production_queue.set_auto_repeat("Infantry", true)
	var hero := await _sp(h, g, hp, "Hero", Vector3(20, 0, 22))
	hero.experience = 120.0
	hero.receive_damage(_find(_enemy(g), "Tank"), 999.0)
	var rk := await _sp(h, g, hp, "RocketInfantry", Vector3(18, 0, 18))
	(await _sp(h, g, hp, "Drone", Vector3(36, 0, 18))).stance = rk.Stance.HOLD_FIRE
	await h.advance_frames(4, true)
	await h.push_key(KEY_SPACE)
	_sel(g, [rk])
	g.hud.direct_orders.arm_ability("guided_salvo")
	g.hud.direct_orders._commit_ability(Vector3(38, 0, 18), null)
	h.check(rk.action != null, "Pause precast CastMoveAction queued")
	var sr := await _snap_v24(h, g)
	if not sr.is_empty():
		var rg: Node = sr.loaded.game
		h.check(not rg.hero_beacons.is_empty(), "HeroBeacon restored in v24")
		var rrk := _find(rg._get_human_player(), "RocketInfantry")
		h.check(rrk != null and rrk.action != null, "CastMoveAction restored in v24")
		var b0 := float(rg.hero_beacons[0].get("remaining_seconds", 0.0))
		await h.push_key(KEY_SPACE)
		var fn := func(): return rrk.abilities.get_ability("guided_salvo").cooldown_left > 0.0
		h.check(await h.wait_until(fn, 240, true), "CastMoveAction fired on unpause")
		await h.advance_frames(15, true)
		h.check(float(rg.hero_beacons[0].get("remaining_seconds", 0.0)) < b0, "Beacon ticked")
		var rcam: Camera3D = rg.get_node("IsometricCamera3D")
		rcam.set_position_safely(bm0 + Vector3(10, 0, 10))
		await h.push_key(KEY_F5)
		h.check(rcam.global_position.distance_to(bm0) < 1.5, "F5 restored bookmark")
		await _free_node(h, rg, 4)
	return h.result()


func _probe_voss(h: E2EHarness, hp_p: String, hub_p: String) -> int:
	var g := await _start_mission(h, "frontier_wren", hp_p, hub_p)
	if g == null:
		return 0
	var ctrl: Variant = g.get("campaign_scenario")
	if ctrl != null and "phase_timer" in ctrl:
		ctrl.phase_timer = 365.0
		await h.advance_frames(15, true)
	var fn := func(u): return "voss" in String(u.name).to_lower()
	var cnt: int = g.get_tree().get_nodes_in_group("units").filter(fn).size()
	await _free_node(h, g, 4)
	return cnt


func _test_t4_06(h: E2EHarness) -> Dictionary:
	if not _gate(h, SCEN_GD + ";" + HUB_GD + ":unlocked_mutations"):
		return h.result()
	var bak := _bak_hub()
	var cls := h.load_script(M + HUB_GD)
	var st: Variant = cls.new()
	var hp_p := h.temp_user_path("t4_06_prog", "json")
	var hub_p := h.temp_user_path("t4_06_hub", "hub")
	st.moral_choices = {"cinder_ford_civilians": "B", "frontier_prisoners": "A"}
	st.save_state(hub_p)
	var rel: Variant = _read_hub(h, hub_p)
	h.check_eq(rel.moral_choices.get("frontier_prisoners"), "A", "Choice A persisted")
	var voss_a := await _probe_voss(h, hp_p, hub_p)
	rel.moral_choices["frontier_prisoners"] = "B"
	rel.save_state(hub_p)
	var voss_b := await _probe_voss(h, hp_p, hub_p)
	h.check(voss_a > 0 and voss_b == 0 and not h.has_symbol(cls, "INSIGNIA"), "Voss & clean")
	_bak_hub(bak, hp_p)
	return h.result()


func _test_t4_07(h: E2EHarness) -> Dictionary:
	var sp := MM + "ParallaxCommandDeck.gd;" + SCEN_GD + ";" + HUB_GD + ":unlocked_mutations;"
	sp += "effects/BattlePresentation.gd:COLLAPSE_SCALE"
	var bp_s := h.load_script(M + "effects/BattlePresentation.gd")
	if not _gate(h, sp) or not is_equal_approx(float(bp_s.COLLAPSE_SCALE), 0.35):
		return h.skip_missing("M2/M4 Helix Armory -> Pruning -> CANTOR boss pending")
	var bak := _bak_hub()
	var cls := h.load_script(M + HUB_GD)
	var st: Variant = cls.new()
	var hp_p := h.temp_user_path("t4_07_prog", "json")
	var hub_p := h.temp_user_path("t4_07_hub", "hub")
	st.tech_points = 500
	var slots: Array = cls.FACTION_MUTATIONS.get("helix", {}).keys()
	if not slots.is_empty():
		st.unlock_mutation("helix", String(slots[0]), hub_p)
		st.equip_mutation("helix", String(slots[0]), "A", hub_p)
	st.moral_choices["helix_arden_or_city"] = "A"
	st.save_state(hub_p)
	var g4 := await _start_mission(h, "helix_pruning", hp_p, hub_p)
	if g4 != null:
		await h.advance_frames(15, true)
		h.check(not g4.get_tree().get_nodes_in_group("units").is_empty(), "Helix 04 active")
		await _free_node(h, g4, 4)
	var g5 := await _start_mission(h, "helix_severance", hp_p, hub_p)
	if g5 != null:
		var boss: Node = null
		for u in g5.get_tree().get_nodes_in_group("units"):
			boss = u if String(u.get("type")) == "HexapodArbiter" else boss
		if h.require_symbol(boss, "subsystems", "HexapodArbiter"):
			h.check_eq(boss.subsystems.size(), 4, "Arbiter exposes 4 subsystems")
			for sub in boss.subsystems.filter(is_instance_valid):
				sub.hp = 0.0
			boss.hp = 0.0
			if boss.has_method("die"):
				boss.die()
			h.check(await h.wait_until(func(): return g5.finished, 120, true), "Victory")
			h.check(g5.hud._overlay.find_child("StoryDebrief", true, false) != null, "Debrief")
		var ctrl: Variant = g5.get("campaign_scenario")
		if ctrl != null and ctrl.has_method("collect_black_box"):
			ctrl.collect_black_box("helix_severance", "user://campaign-hub.json")
		await _free_node(h, g5, 4)
	var hub := await h.boot_scene(MM + "CampaignHub.tscn")
	if hub != null:
		h.check(hub.find_children("*", "BaseButton", true, false).size() >= 3, "Deck Archive ok")
		await _free_node(h, hub, 3)
	_bak_hub(bak, hp_p)
	return h.result()


func _test_t4_08(h: E2EHarness) -> Dictionary:
	var ok := _gate(h, SCEN_GD + ";FactionCatalog.gd;campaign/CampaignBriefing.gd")
	var b_cls := h.load_script(M + "campaign/CampaignBriefing.gd") if ok else null
	var mk := ok and (h.has_symbol(b_cls, "MISSION_MAPS") or h.has_symbol(b_cls, "CONTOUR_MAPS"))
	if not mk or not _has_txt(BRIEF_JSON, '"directives"', '"commands"'):
		return h.skip_missing("M4 Frontier briefing & War-Train requirements pending")
	var before := _dir_files(LATEST_DIR)
	var br := await h.boot_scene(M + "campaign/CampaignBriefing.tscn")
	if br != null:
		br.configure("frontier_the_coalition")
		br.seek(5.0)
		await h.advance_frames(2, false)
		h.check(br.backdrop.texture != null, "Contour map loaded for frontier_the_coalition")
		await _free_node(h, br, 3)
	var g := await _start_mission(h, "frontier_the_coalition")
	if g != null:
		var tr: Node = null
		for u in g.get_tree().get_nodes_in_group("units"):
			tr = u if "wartrain" in String(u.get("type")).to_lower() else tr
		if h.require_symbol(tr, "cars", "IronAnvilWarTrain"):
			var p0: Vector3 = tr.global_position
			await h.advance_frames(30, true)
			h.check(tr.global_position.distance_to(p0) > 0.1, "War-Train moves along rails")
			var sr := await _snap_v24(h, g)
			if not sr.is_empty():
				h.check(not sr.snap.campaign_scenario.boss_parts.is_empty(), "boss_parts v24")
				await _free_node(h, sr.loaded.game, 4)
		await _free_node(h, g, 4)
	var fc := h.load_script(M + "FactionCatalog.gd")
	var ban := ["ApexPrismCitadel", "HexapodArbiter", "IronAnvilWarTrain"]
	for fac in ["bastion", "helix", "frontier"]:
		for b in ["CommandCenter", "Barracks", "VehicleFactory", "AircraftFactory"]:
			h.check(fc.production_options(fac, b).all(func(r): return r not in ban), "INV-ROSTER")
	_clean_replays(before)
	return h.result()


func _test_t4_09(h: E2EHarness) -> Dictionary:
	var sp := ACAD_GD + ":launch_trial;" + ACAD_GD + ":evaluate_trial;" + ACAD_GD + ":record_medal;"
	if not _gate(h, sp + HUB_GD + ":unlocked_mutations;" + MM + "ParallaxCommandDeck.gd"):
		return h.result()
	var bak := _bak_hub()
	var acad := h.load_script(M + ACAD_GD)
	for idx in range(1, 6):
		var trl: Node = acad.launch_trial(idx)
		if h.check(trl != null, "Launch trial 0%d" % idx):
			await _mount_game(h, h.track_node(trl), 10)
			await _no_shake(h, trl.get_node_or_null("IsometricCamera3D"), "Academy0%d" % idx)
			await _free_node(h, trl, 3)
	var gm := {"cores": 30, "tanks": 2, "time": 130.0, "brownout": 1.0}
	var bm := {"cores": 2, "tanks": 0, "time": 400.0, "brownout": 20.0}
	h.check(acad.evaluate_trial(1, gm) == "gold" and acad.evaluate_trial(1, bm) != "gold", "Gold")
	var hub_p := h.temp_user_path("t4_09_hub", "json")
	acad.record_medal("01", "gold", hub_p)
	var s1: Variant = _read_hub(h, hub_p)
	acad.record_medal("01", "gold", hub_p)
	var s2: Variant = _read_hub(h, hub_p)
	var slots: Array = h.load_script(M + HUB_GD).FACTION_MUTATIONS.get("bastion", {}).keys()
	h.check(s1.tech_points > 0 and s2.tech_points == s1.tech_points, "Idempotent Gold TP")
	h.check(not slots.is_empty() and s2.unlock_mutation("bastion", String(slots[0]), hub_p), "TP")
	_bak_hub(bak)
	return h.result()


func _test_t4_10(h: E2EHarness) -> Dictionary:
	if not _gate(h, MM + "World.gd:toggle_damage_state;" + MM + "World.gd:enter_firing_range"):
		return h.result()
	var w := await h.boot_scene(MM + "World.tscn")
	if w == null:
		return h.result()
	var dm := "bastion:diesel,hull_fire;helix:plasma,repulsor_wobble;frontier:steam,backfire"
	for item in dm.split(";"):
		var p := item.split(":")
		var kws := Array(p[1].split(","))
		for btn in w.find_children("*", "BaseButton", true, false):
			if p[0] in String(btn.get("text")).to_lower() or p[0] in String(btn.name).to_lower():
				btn.pressed.emit()
				await h.advance_frames(2, false)
				break
		w.call("toggle_damage_state", true)
		await h.advance_frames(2, false)
		var hm := w.has_method("active_damage_profile")
		var pr := String(w.call("active_damage_profile")).to_lower() if hm else ""
		var hit: bool = kws.any(func(k): return k in pr)
		for n in w.find_children("*", "Node", true, false) if not hit else []:
			hit = hit or kws.any(func(k): return k in String(n.name).to_lower() or n.is_in_group(k))
		h.check(hit, "INV-DMG-01 missing for " + p[0])
		w.call("toggle_damage_state", false)
	w.call("enter_firing_range")
	await h.advance_frames(15, true)
	h.check(w.get_tree().get_nodes_in_group("units").size() >= 2, "Firing range shooter + target")
	var cams := w.get_tree().root.find_children("*", "Camera3D", true, false)
	await _no_shake(h, cams[0] if not cams.is_empty() else null, "Codex")
	h.check(w.find_children("*", "SubViewport", true, false).size() <= 1, "SubViewport count <= 1")
	return h.result()


func _test_t4_11(h: E2EHarness) -> Dictionary:
	var cq := "res://source/conquest/Conquest"
	if not _gate(h, cq + "State.gd;" + cq + "MapUI.gd;" + cq + "Mutators.gd"):
		return h.result()
	var before := _dir_files(LATEST_DIR)
	var st_cls := h.load_script(cq + "State.gd")
	var save_p := h.temp_user_path("t4_11_conq", "json")
	var state: Variant = st_cls.new()
	state.start_run({"seed": 7741, "battalion": 0, "ascension": 1, "save_path": save_p})
	var ch: Array = state.roll_decree_choices(3)
	h.check(state.nodes.size() == 12 and ch.size() == 3 and state.pick_decree(ch[0]), "Map+Decree")
	var game: Node = await state.launch_current_node(h.autoload("Globals").get_tree())
	if h.check(game != null, "Conquest node launched"):
		h.track_node(game)
		await h.advance_frames(20, true)
		await _no_shake(h, game.get_node_or_null("IsometricCamera3D"), "Conquest")
		game.surrender(_enemy(game))
		await h.advance_frames(5, true)
		await _free_node(h, game, 5)
	state.complete_act3_boss(save_p)
	var rel: Variant = st_cls.new()
	rel.read_meta(save_p)
	h.check_eq(int(rel.max_ascension), 2, "Ascension unlocked to 2")
	await _verify_new_replays(h, LATEST_DIR, before)
	_clean_replays(before)
	return h.result()


func _test_t4_12(h: E2EHarness) -> Dictionary:
	var ls_gd := M + "modes/LastStand.gd"
	if not _gate(h, ls_gd + ";network/RoomServer.gd"):
		return h.result()
	var before := _dir_files(LATEST_DIR)
	var ls_cls := h.load_script(ls_gd)
	for suf in ["HighlandCrown", "CinderRing", "FrostboundCrown"]:
		h.check(ResourceLoader.exists(M + "maps/battlefields/%sMap.tscn" % suf), "Map: " + suf)
	var map0 := M + "maps/battlefields/HighlandCrownMap.tscn"
	var sc_p := h.temp_user_path("t4_12_scores", "json")
	var tree := h.autoload("Globals").get_tree()
	var solo: Node = await ls_cls.launch_solo(tree, map0, {"score_path": sc_p})
	if h.check(solo != null, "LastStand solo launched"):
		h.track_node(solo)
		await h.advance_frames(15, true)
		h.check(is_equal_approx(solo.phase_duration, 90.0) and int(solo.max_waves) == 10, "90s")
		await _no_shake(h, solo.get_node_or_null("IsometricCamera3D"), "LastStand")
		solo.advance_to_night_for_test()
		await h.advance_frames(10, true)
		h.check(String(solo.phase_name) == "Night" and solo.active_wave_vectors.size() >= 2, "N")
		solo.start_wave(10)
		await h.advance_frames(15, true)
		h.check(int(solo.behemoth_count) >= 2 and String(solo.result) != "Victory", "Wave 10")
		solo.complete_victory()
		await h.advance_frames(4, false)
		h.check(String(solo.result) == "Victory" and FileAccess.file_exists(sc_p), "Score saved")
		await _free_node(h, solo, 4)
	var coop: Node = await ls_cls.launch_coop(tree, map0)
	if h.check(coop != null, "LastStand 2P co-op launched"):
		h.track_node(coop)
		await h.advance_frames(15, true)
		await h.push_key(KEY_SPACE)
		h.check(not coop.finished and not tree.paused, "2P co-op active & blocks pause")
		await _free_node(h, coop, 4)
	_clean_replays(before)
	return h.result()


func _test_t4_13(h: E2EHarness) -> Dictionary:
	var doc_cls := h.require_script("res://source/scenario/ScenarioDocument.gd")
	if doc_cls == null or h.require_script(MM + "Play.gd") == null:
		return h.result()
	if not _has_txt(MM + "Play.gd", "ScenarioDocument", "rtsmap"):
		return h.skip_missing("Play.gd Workshop .rtsmap scanning not implemented")
	var before := _dir_files(LATEST_DIR)
	var pid := OS.get_process_id()
	var map_name := "e2e-t4-workshop-%d" % pid
	var title := "E2E T4 Arena %d" % pid
	var raw: Dictionary = doc_cls.blank()
	raw.title = title
	for a in [["sandstone", 38, 52, 90], ["refinery", 40, 35, 0], ["data_relay", 56, 61, 0]]:
		raw.items.append({"kind": a[0], "x": a[1], "z": a[2], "yaw": a[3], "amount": 0})
	var doc: Dictionary = doc_cls.canonical(raw)
	h.check(doc_cls.new().write_document(map_name, doc), "Write .rtsmap ok")
	var play := await h.boot_scene(MM + "Play.tscn")
	var listed := false
	for opt in play.find_children("*", "OptionButton", true, false) if play != null else []:
		for i in opt.item_count:
			listed = listed or title in opt.get_item_text(i) or map_name in opt.get_item_text(i)
	h.check(listed, "Play.gd detected Workshop .rtsmap")
	_rm_user(doc_cls.DIRECTORY + map_name + ".rtsmap")
	var ms := h.load_script(DM + "MatchSettings.gd")
	var ps := h.load_script(DM + "PlayerSettings.gd")
	var st := h._build_match_settings(ms, ps, doc_cls.MAP, {})
	st.scenario = doc.duplicate(true)
	var game := await _mount_match(h, M + "Skirmish.tscn", st, 35)
	if game != null:
		var sr := await _snap_v24(h, game)
		if not sr.is_empty():
			var rg: Node = sr.loaded.game
			h.check_eq(rg.settings.scenario, doc, "Restored scenario preserved")
			rg.get_tree().paused = false
			rg.surrender(_enemy(rg))
			await h.advance_frames(4, true)
			h.check(rg.finished and String(rg.result) == "Victory", "Workshop match completed")
			await _free_node(h, rg, 4)
		await _free_node(h, game, 4)
	_clean_replays(before)
	return h.result()


func _has_bad_zh(txt: String) -> String:
	for term in BAD_ZH_CSV.split("|"):
		if txt.contains(term):
			return term
	return "自由边疆" if txt.replace("自由边疆联盟", "").contains("自由边疆") else ""


func _check_tree_zh(h: E2EHarness, root_n: Node, ctx: String) -> void:
	for cls_name in ["Label", "Button"]:
		for n in root_n.find_children("*", cls_name, true, false):
			if "text" in n and n.visible and not String(n.text).is_empty():
				h.check(_has_bad_zh(String(n.text)).is_empty(), ctx + ": " + String(n.text))


func _sample_archives(h: E2EHarness, root_dp: String, cap: int, sf: Variant, sc: Variant) -> int:
	var count := 0
	var stack := [root_dp]
	while not stack.is_empty() and count < cap:
		var dp: String = stack.pop_back()
		var d := DirAccess.open(dp)
		for s in d.get_directories() if d != null else PackedStringArray():
			stack.append(dp.path_join(s))
		var hashes := {}
		var sp := dp.path_join("SHA256SUMS")
		var sh := FileAccess.get_file_as_string(sp) if FileAccess.file_exists(sp) else ""
		for ln in sh.split("\n", false):
			var ps := ln.strip_edges().split(" ", false)
			if ps.size() == 2 and ps[0].length() == 64:
				hashes[ps[1].trim_prefix("*").get_file()] = ps[0]
		for fn in d.get_files() if d != null else PackedStringArray():
			var fp := dp.path_join(fn)
			var raw := FileAccess.get_file_as_string(fp) if fn.ends_with(".json") else ""
			var env: Variant = JSON.parse_string(raw) if count < cap and raw != "" else null
			if not (env is Dictionary and str(env.get("format", "")) == "open-rts-match"):
				continue
			var snap: Variant = sf.read_file(fp)
			var ok: bool = snap != null and int(snap.get("snapshot_version", 0)) == 24
			for kv in [["units", "unit-"], ["resources", "resource-"]] if ok else []:
				for i in snap[kv[0]].size():
					ok = ok and snap[kv[0]][i].id == kv[1] + str(i)
			h.check(ok and sc.validate(snap), "Archive v24 valid: " + fp)
			if hashes.has(fn):
				h.check_eq(FileAccess.get_sha256(fp), hashes[fn], "SHA256: " + fp)
			if count == 0 and snap is Dictionary:
				snap["snapshot_version"] = 23
				h.check_eq(sc.validate(snap), false, "INV-SAV-01 rejects v23")
			count += 1
	return count


func _test_t4_14(h: E2EHarness) -> Dictionary:
	var sp := DM + "Options.gd;saves/MatchSnapshot.gd;saves/SnapshotSchema.gd;saves/SaveFile.gd"
	if not _gate(h, sp):
		return h.result()
	var opt_s := h.load_script(DM + "Options.gd")
	var gl := h.autoload("Globals")
	var root := gl.get_tree().root
	var prev := [TranslationServer.get_locale(), gl.options.language, gl.options.interface_scale]
	var prev_w := [root.mode, root.size, root.content_scale_size]
	h.check(opt_s.new().health_bars == 2 and opt_s.DEFAULTS.health_bars == 2, "health_bars==2")
	var s_ok: bool = opt_s.default_subtitles("zh", "en") and opt_s.default_subtitles("en", "zh_CN")
	h.check(s_ok and not opt_s.default_subtitles("en", "en"), "subtitles default")
	var opt: Resource = opt_s.new()
	for kv in [["language", "zh_CN"], ["health_bars", 0], ["subtitles", false]]:
		opt.set(kv[0], kv[1])
	opt.reset_defaults()
	h.check(opt.language == "zh_CN" and opt.subtitles and opt.health_bars == 2, "Reset keeps lang")
	gl.options.language = "zh_CN"
	gl.options.interface_scale = 1.5
	gl.options.apply()
	h.check_eq(TranslationServer.get_locale(), "zh_CN", "Locale switched to zh_CN")
	for pair in LOCKED_CSV.split("|"):
		var kv := pair.split("=", false, 1)
		h.check_eq(TranslationServer.translate(kv[0]), kv[1], "Glossary: " + kv[0])
	h.check(TranslationServer.translate("Logistics · %d / 100").begins_with("后勤点"), "Logistics")
	var font := h.load_script("res://assets/fonts/NotoSansSC.ttf") as Font
	h.check(font != null and font.has_char("堡".unicode_at(0)), "NotoSansSC CJK glyph")
	h.check(FileAccess.file_exists("res://tools/localization/glossary_check.py"), "glossary_check")
	var f := FileAccess.open("res://assets/translations/ui.csv", FileAccess.READ)
	var cts := [0, 0, f != null and f.get_csv_line(",").size() == 3]
	while f != null and not f.eof_reached():
		var r := f.get_csv_line(",")
		cts[0] += int(r.size() == 3)
		cts[1] += int(r.size() == 3 and not _has_bad_zh(r[2]).is_empty())
	h.check(cts[2] and cts[0] > 3000 and cts[1] == 0, "ui.csv >3000 rows & 0 bad")
	var main := await h.boot_scene(MM + "Main.tscn")
	if main != null:
		_check_tree_zh(h, main, "Main zh_CN")
		await _free_node(h, main, 3)
	var win := [Window.MODE_WINDOWED, Vector2i(1280, 720), Vector2i(1280, 720)]
	for i in 3:
		root.set(["mode", "size", "content_scale_size"][i], win[i])
	var g := await _sk_clean(h, {"faction": "bastion", "warmup_frames": 12})
	if g != null:
		var bar := _find(g._get_human_player(), "Barracks")
		_sel(g, [bar] if bar != null else [])
		await h.advance_frames(2, false)
		var menus := g.find_child("UnitMenus", true, false)
		var no_sb := menus != null and menus.find_children("*", "ScrollBar", true, false).is_empty()
		h.check(no_sb, "NoSB")
		_check_tree_zh(h, g.hud, "HUD zh_CN")
		var rb := h.load_script(M + "hud/RosterButton.gd")
		for b in menus.find_children("*", "Button", true, false) if menus != null else []:
			if b.get_script() == rb and b.visible and b._title.max_lines_visible >= 2:
				h.check(g.get_viewport().get_visible_rect().encloses(b.get_global_rect()), "Wrap")
		await _free_node(h, g, 4)
	var br_p := M + "campaign/CampaignBriefing.tscn"
	if _has_txt(BRIEF_JSON, '"directives"', '"commands"') and ResourceLoader.exists(br_p):
		var br := await h.boot_scene(br_p)
		if br != null:
			br.configure("supply_line")
			br.seek(2.0)
			await h.advance_frames(2, false)
			h.check(_has_bad_zh(br.objectives.text).is_empty(), "Briefing zh_CN clean")
			await _free_node(h, br, 3)
	gl.options.language = prev[1]
	gl.options.interface_scale = prev[2]
	gl.options.apply()
	for i in 3:
		root.set(["mode", "size", "content_scale_size"][i], prev_w[i])
	TranslationServer.set_locale(prev[0])
	h.check_eq(int(h.load_script(M + "saves/MatchSnapshot.gd").VERSION), 24, "VERSION == 24")
	var sf: Variant = h.load_script(M + "saves/SaveFile.gd").new()
	var sc: Variant = h.load_script(M + "saves/SnapshotSchema.gd").new()
	var n_f := _sample_archives(h, "res://tests/fixtures", 12, sf, sc)
	var n_p := _sample_archives(h, "res://docs/playtests", 12, sf, sc)
	h.check(n_f >= 1 and n_p >= 5, "Sampled fixtures (%d) & playtests (%d)" % [n_f, n_p])
	return h.result()
