extends "res://tests/e2e/E2ESuiteBase.gd"

const M := "res://source/match/"
const LATEST := "user://replays/latest"
const HUB_USER := "user://campaign-hub.json"
const PLAIN_MAP := M + "maps/PlainAndSimple.tscn"
const BAD_ZH := "铁壁局|螺旋集团|电子元件|神盾元帅|暗影妮克斯|探路者鲁克|边境"
const SPECS_STR := (
	"T3_01_dead_code_and_sprint0_fixes|1,2;T3_02_qol_widgets_and_qwer_steal|3,14;"
	+ "T3_03_network_gate_and_replay_roundtrip|4,5;T3_04_cast_move_repeat_snapshot_v24|4,6;"
	+ "T3_05_hero_beacon_snapshot_v24_recall|6,16;T3_06_campaign_scenario_snapshot_v24|6,23;"
	+ "T3_07_zh_cn_glossary_and_hud_scale|7,10;T3_08_zh_cn_briefing_directives_portraits|7,22;"
	+ "T3_09_main_onboarding_transition_loading|8,9;T3_10_prod_overview_shift_x5_repeat|10,15;"
	+ "T3_11_blueprint_1m_snap_and_skyhook|11,17;T3_12_condenser_preview_and_skimmer_boost|11,19;"
	+ "T3_13_ability_sfx_and_direct_orders|12,15;T3_14_hero_kills_battle_record_results|13,16;"
	+ "T3_15_quick_cast_pause_precast_move|14,15;T3_16_colossus_unanchor_and_rig_mortar|15,17;"
	+ "T3_17_hero_veterancy_ace_and_recall_xp|16,18;T3_18_mortar_frag_bunker_and_ace_debuff|17,18;"
	+ "T3_19_convoy_hq_salvage_and_9_tech_t1|17,19;T3_20_campaign_mutations_and_gold_ace|18,23;"
	+ "T3_21_relay_domination_hot_zone_brutal|19,20;T3_22_four_slot_brutal_handicap_replay|20,5;"
	+ "T3_23_command_deck_doctrine_to_mission|21,23;T3_24_finale_briefing_behemoth_victory|22,24;"
	+ "T3_25_academy_gold_tp_to_armory_unlock|25,21;T3_26_conquest_decree_refining_9_tech|26,19;"
	+ "T3_27_last_stand_wave10_and_workshop_map|27,24"
)


func suite_id() -> String:
	return "Suite07"


func suite_name() -> String:
	return "Cross-Feature Pairwise Combinatorial (Tier 3)"


func register_tests() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for spec in SPECS_STR.split(";"):
		var ps := spec.split("|")
		var pr := ps[1].split(",")
		var d := {"id": ps[0], "feature_id": int(pr[0]), "tier": 3, "title": ps[0]}
		d["method"] = "_test_" + ps[0].left(5).to_lower()
		d["features"] = [int(pr[0]), int(pr[1])]
		out.append(d)
	return out


func _tree(h: E2EHarness) -> SceneTree:
	return h.autoload("Globals").get_tree()


func _req(h: E2EHarness, csv: String) -> Array:
	var out := []
	for r in csv.split("|", false):
		var res := h.require_script("res://source/" + r)
		if res == null:
			return []
		out.append(res)
	return out


func _syms(h: E2EHarness, pairs: Array) -> bool:
	return pairs.all(func(p): return h.require_symbol(p[0], String(p[1]), String(p[1])))


func _dir_files(dp: String, ext: String = "") -> Array:
	var gp := ProjectSettings.globalize_path(dp)
	var d := DirAccess.open(gp) if DirAccess.dir_exists_absolute(gp) else null
	var ok := func(f): return ext.is_empty() or String(f).ends_with(ext)
	var files := Array(d.get_files() if d != null else PackedStringArray()).filter(ok)
	return files.map(func(f): return gp.path_join(f))


func _cleanup_replays(before: Array) -> void:
	for p in _dir_files(LATEST):
		if p not in before:
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


func _sk(h: E2EHarness, o := {}, res := 0, frz := false, csv := "") -> Dictionary:
	var s := [] if csv.is_empty() else _req(h, csv)
	if not csv.is_empty() and s.is_empty():
		return {}
	var before := _dir_files(LATEST)
	var g := await h.start_skirmish(o)
	if g == null:
		_cleanup_replays(before)
		return {}
	g.tree_exited.connect(_cleanup_replays.bind(before), CONNECT_ONE_SHOT)
	var hp: Node = g._get_human_player()
	hp.resource_a = res if res > 0 else hp.resource_a
	hp.resource_b = res if res > 0 else hp.resource_b
	var en: Node = null
	for p in g.get_tree().get_nodes_in_group("players"):
		if frz:
			p.set_process(false)
		en = p if (p != hp and "faction" in p) else en
	return {"g": g, "h": hp, "e": en, "s": s}


func _find(p: Node, role: String) -> Node:
	for c in p.get_children():
		if "type" in c and c.type == role and not c.is_queued_for_deletion():
			return c
	return null


func _sp(h: E2EHarness, g: Node, ply: Node, role: String, off := Vector3.ZERO) -> Node:
	var fc := h.require_script(M + "FactionCatalog.gd")
	var sc := h.require_scene(String(fc.scene_path(ply.faction, role))) if fc != null else null
	if sc == null:
		return null
	var hq := _find(ply, "CommandCenter")
	var ms: Vector2 = g.map.size
	var ctr := Vector3(ms.x * 0.5, 0.0, ms.y * 0.5)
	var base: Vector3 = hq.global_position.move_toward(ctr, 8.0) if hq != null else ctr
	var pos := (base + off).clamp(Vector3(6, 0, 6), Vector3(ms.x - 6, 0, ms.y - 6))
	var u: Node = sc.instantiate()
	g._setup_and_spawn_unit(u, Transform3D(Basis(), pos), ply, false)
	if "_construction_progress" in u:
		u._construction_progress = 1.0
	return u


func _gate(h: E2EHarness, key: String) -> Script:
	if key == "kb":
		var kb := h.require_script("res://source/input/KeyBindings.gd")
		if kb != null and int(kb.VERSION) < 8:
			h.skip_missing("M3 KeyBindings VERSION >= 8")
		return kb if kb != null and h.require_symbol(kb.CORE, "camera_bookmark_1", "KB") else null
	if key == "vet":
		var v := h.require_script(M + "combat/Veterancy.gd")
		if v != null and not is_equal_approx(float(v.MAX_EXPERIENCE), 550.0):
			h.skip_missing("M3 Veterancy MAX_EXPERIENCE == 550.0")
		return v if v != null and h.require_symbol(v, "ACE_PERKS", "Vet") else null
	if key == "tech9":
		var tc := h.require_script(M + "research/TechnologyCatalog.gd")
		if tc != null and tc.FACTION_TECHNOLOGIES.values().any(func(a): return a.size() < 9):
			h.skip_missing("M3 TechnologyCatalog 9-tech parity")
			return null
		return tc
	var sc := h.require_script(M + ("units/Hero.gd" if key == "hero" else "units/AdvancedTank.gd"))
	var sym := "ability_definitions" if key == "hero" else "MORTAR_RANGE"
	return sc if sc != null and h.require_symbol(sc, sym, key) else null


func _snap_rt(h: E2EHarness, g: Node, nodes := []) -> Dictionary:
	var p := "match/saves/MatchSnapshot.gd|match/saves/SnapshotSchema.gd|"
	var s := _req(h, p + "match/saves/MatchRestore.gd")
	if s.is_empty():
		return {}
	var before := _dir_files(LATEST)
	_tree(h).paused = true
	var b: Variant = s[0].new()
	var snap: Variant = b.capture(g)
	var ids := nodes.map(func(n): return b._reference(n))
	h.check(snap != null and int(s[0].VERSION) == 24 and s[1].new().validate(snap), "v24 ok")
	var rest: Variant = s[2].new()
	var ld: Dictionary = await rest.restore(_tree(h), snap)
	if ld.get("game") != null:
		h.track_node(ld.game).tree_exited.connect(_cleanup_replays.bind(before), CONNECT_ONE_SHOT)
	h.check(ld.get("ok", false), "v24 restore ok: " + String(ld.get("error", "")))
	return {"rest": rest, "loaded": ld, "ids": ids, "snap": snap, "cls": s[0]}


func _mk_player(h: E2EHarness, ps: Script, cfg: Dictionary) -> Resource:
	var c := h.autoload("Constants")
	var pl: Resource = ps.new()
	pl.controller = int(cfg.get("ctrl", c.PlayerType.SIMPLE_CLAIRVOYANT_AI))
	pl.faction = String(cfg.get("fac", "bastion"))
	pl.color = c.Player.COLORS[int(cfg.get("idx", 0))]
	for k in ["team", "difficulty", "handicap", "personality"]:
		if cfg.has(k):
			pl.set(k, cfg[k])
	return pl


func _boot_g(h: E2EHarness, ms_s: Script, ps_s: Script, cfg: Dictionary) -> Node:
	var mp := String(cfg.get("map", M + "maps/BastionDesert.tscn"))
	var scn := h.require_scene(String(cfg.get("scene", M + "Skirmish.tscn")))
	var m_scn := h.require_scene(mp) if not mp.is_empty() else null
	if scn == null or m_scn == null:
		return null
	var st: Resource = ms_s.new()
	for k in ["skirmish", "advanced_start", "map_path", "mission_id", "victory_mode"]:
		if k in ["skirmish", "advanced_start", "map_path"] or cfg.has(k):
			st.set(k, cfg.get(k, mp if k == "map_path" else true))
	cfg.players.map(func(p): st.players.append(_mk_player(h, ps_s, p)))
	var before := _dir_files(LATEST)
	var g: Node = h.track_node(scn.instantiate())
	g.tree_exited.connect(_cleanup_replays.bind(before), CONNECT_ONE_SHOT)
	g.settings = st
	g.map = m_scn.instantiate()
	if not String(cfg.get("prog", "")).is_empty():
		g.set("progress_path", cfg.prog)
		g.set("hub_state_path", String(cfg.prog) + ".hub")
	_tree(h).root.add_child(g)
	_tree(h).current_scene = g
	if g.get_node_or_null("IsometricCamera3D") != null:
		g.get_node("IsometricCamera3D").set_physics_process(false)
	h.autoload("SaveManager").autosaves_enabled = false
	await h.advance_frames(int(cfg.get("fr", 15)), true)
	return g


func _start_mission(h: E2EHarness, mid: String, prog: String = "") -> Node:
	var p := "match/campaign/CampaignScenario.gd|match/campaign/CampaignCatalog.gd|"
	var cs := _req(h, p + "data-model/MatchSettings.gd|data-model/PlayerSettings.gd")
	var op: Dictionary = cs[1].operations().get(mid, {}) if not cs.is_empty() else {}
	if cs.is_empty() or op.is_empty():
		return null
	var pt: Variant = h.autoload("Constants").PlayerType
	var p0 := {"ctrl": pt.HUMAN, "fac": op.get("faction", "bastion")}
	var p1 := {"ctrl": pt.SIMPLE_CLAIRVOYANT_AI, "fac": op.get("enemy", "bastion"), "idx": 1}
	var cfg := {"map": op.get("map", ""), "mission_id": mid, "players": [p0, p1], "prog": prog}
	cfg["scene"] = String(op.get("scene", M + "Skirmish.tscn"))
	var g := await _boot_g(h, cs[2], cs[3], cfg)
	if g != null and is_instance_valid(g.get("campaign_story")) and g.campaign_story.cinematic:
		g.campaign_story.skip_briefing()
	return g


func _free_sc(h: E2EHarness, g: Node) -> void:
	if _tree(h).current_scene == g:
		_tree(h).current_scene = null
	if is_instance_valid(g):
		g.queue_free()
	await h.advance_frames(4, false)
	_tree(h).paused = false
	Engine.time_scale = 1.0


func _replay_end(h: E2EHarness, g: Node, before: Array, pb_s: Script) -> Array:
	var rec := g.get_node_or_null("LocalReplayRecorder")
	for p in _tree(h).get_nodes_in_group("players"):
		if p != g._get_human_player():
			g.surrender(p)
	await h.wait_until(func(): return rec == null or rec._finished, 30, true)
	await _free_sc(h, g)
	var cr := _dir_files(LATEST, ".rtsreplay").filter(func(f): return f not in before)
	var ok_p := _dir_files(LATEST, ".part").all(func(f): return f in before)
	h.check(ok_p and not cr.is_empty(), "Replay ok")
	if not cr.is_empty():
		var pb: Variant = pb_s.new()
		_tree(h).root.add_child(h.track_node(pb))
		var ok: bool = await pb.open(cr[0])
		h.track_node(pb.game)
		h.check(ok and pb.seek(pb.duration) and pb.last_hash == pb.archive.footer.hash, "PB")
		pb.shutdown()
	return cr


func _recall_hero(h: E2EHarness, hp: Node, exp_xp: float) -> void:
	var pq: Variant = _find(hp, "CommandLab").production_queue
	var job: Variant = pq.produce(h.require_scene(M + "units/Hero.tscn"))
	if job != null:
		job.time_left = 0.05
	h.check(await h.wait_until(func(): return _find(hp, "Hero") != null, 120), "Hero")
	var rec_h := _find(hp, "Hero")
	h.check(rec_h != null and is_equal_approx(rec_h.experience, exp_xp), "50% XP")


func _t1_tech(tc: Script, fac: String) -> String:
	for id in tc.FACTION_TECHNOLOGIES.get(fac, []):
		if tc.ITEMS[id].cost == Vector2i(25, 10) and tc.ITEMS[id].requires.is_empty():
			return id
	return ""


func _g_hub(h: E2EHarness, idx: int) -> Dictionary:
	if idx == 1 and _gate(h, "vet") == null:
		return h.result()
	var d_p := "main-menu/CampaignLaunch.gd" if idx == 2 else "match/academy/TacticalAcademy.gd"
	var req := _req(h, "main-menu/ParallaxCommandDeck.gd|" + d_p) if idx >= 2 else []
	var cls := h.require_script(M + "campaign/CampaignHubState.gd")
	var ok_s := cls != null and h.require_symbol(cls, "unlocked_mutations", "H")
	if not ok_s or (idx >= 2 and req.is_empty()):
		return h.result()
	var ex := FileAccess.file_exists(HUB_USER)
	var bytes := FileAccess.get_file_as_bytes(HUB_USER) if ex else PackedByteArray()
	var prog := h.temp_user_path("t3_h%d" % idx, "json")
	var hub_p := prog + ".hub"
	var st_h: Variant = cls.new()
	st_h.tech_points = 1000 if idx in [1, 2] else 0
	st_h.save_state(hub_p)
	if idx == 0:
		var g := await _start_mission(h, "supply_line", prog)
		var ctrl: Variant = g.get("campaign_scenario") if g != null else null
		if ctrl != null and h.require_symbol(ctrl, "collect_black_box", "CampaignScenario"):
			ctrl.collect_black_box("supply_line", hub_p)
			var sr := await _snap_rt(h, g)
			if not sr.is_empty() and sr.loaded.get("ok", false):
				var sc: Variant = sr.snap.campaign_scenario
				var ok_b: bool = "supply_line" in sc.get("collected_black_boxes", [])
				h.check(String(sc.get("mission_id", "")) == "supply_line" and ok_b, "Sc")
				h.check(sr.cls.new().capture(sr.loaded.game).campaign_scenario == sc, "Eq")
	elif idx == 1:
		st_h.unlock_mutation("bastion", "Infantry", hub_p)
		st_h.equip_mutation("bastion", "Infantry", "A", hub_p)
		var g := await _start_mission(h, "first_orders", prog)
		var inf := _find(g._get_human_player(), "Infantry") if g != null else null
		if h.check(inf != null, "Infantry"):
			var hp0: float = inf.hp_max
			inf.experience = 550.0
			await h.advance_frames(2, false)
			h.check(is_equal_approx(inf.hp_max, hp0 * 1.25), "Mut+T3")
			inf.hp = inf.hp_max * 0.5
			inf.last_enemy_damage_time = g.simulation_time - 7.0
			await h.advance_frames(30, true)
			h.check(inf.hp > inf.hp_max * 0.5, "T3 OOC regen")
	elif idx == 2:
		st_h.choose_doctrine("frontier", "guerrilla_insurgency", hub_p)
		st_h.moral_choices = {"frontier_prisoners": "A"}
		st_h.save_state(hub_p)
		var st: Resource = req[1].settings_for("frontier_wren", 1, "", hub_p)
		var g := await _start_mission(h, "frontier_wren", prog)
		h.check(st != null and String(st.tactical_doctrine) == "guerrilla_insurgency", "Doc")
		h.check(g != null and g.get("campaign_scenario") != null, "CampaignScenario active")
	elif h.require_symbol(req[1], "record_medal", "TacticalAcademy"):
		req[1].record_medal("01", "gold", hub_p)
		st_h.read_state(hub_p)
		var ks: Array = cls.FACTION_MUTATIONS.get("bastion", {}).keys()
		var tp0 := int(st_h.tech_points)
		var un: bool = not ks.is_empty() and st_h.unlock_mutation("bastion", String(ks[0]), hub_p)
		h.check(String(st_h.academy_medals.get("01", "")) == "gold" and tp0 > 0, "TP")
		h.check(un and int(st_h.tech_points) < tp0, "Armory")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(hub_p))
	if ex:
		FileAccess.open(HUB_USER, FileAccess.WRITE).store_buffer(bytes)
	elif FileAccess.file_exists(HUB_USER):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(HUB_USER))
	return h.result()


func _g_hero(h: E2EHarness, idx: int) -> Dictionary:
	var bp := h.require_script(M + "effects/BattlePresentation.gd") if idx == 1 else null
	var ok := _gate(h, "hero") != null and (idx != 2 or _gate(h, "vet") != null)
	if idx == 1:
		ok = ok and bp != null and _syms(h, [[h.autoload("MatchSignals"), "unit_destroyed"]])
		if ok and not is_equal_approx(float(bp.COLLAPSE_SCALE), 0.35):
			return h.skip_missing("M2 0.35x finale collapse")
	var opt := {"faction": "helix" if idx == 2 else "bastion", "map_path": PLAIN_MAP}
	var c := await _sk(h, opt, 200, true) if ok else {}
	if c.is_empty() or (idx != 1 and not h.require_symbol(c.g, "hero_beacons", "Match")):
		return h.result()
	var hero := await _sp(h, c.g, c.h, "Hero")
	if idx == 0:
		hero.experience = 200.0
		hero.receive_damage(_find(c.e, "Tank"), 999.0)
		await h.advance_frames(5, true)
		h.check(not c.g.hero_beacons.is_empty(), "HeroBeacon spawned")
		var sr := await _snap_rt(h, c.g)
		if not sr.is_empty() and sr.loaded.get("ok", false):
			_tree(h).paused = false
			var rhp: Node = sr.loaded.game._get_human_player()
			var fc := h.require_script(M + "FactionCatalog.gd")
			var ok_bc: bool = not sr.loaded.game.hero_beacons.is_empty()
			h.check(ok_bc and fc.production_cost(rhp, "Hero").resource_a == 24, "HeroBeacon 24M")
			await _recall_hero(h, rhp, 100.0)
	elif idx == 1:
		var b4: int = c.g.battle_record.data.statistics.units_destroyed
		_find(c.e, "Infantry").receive_damage(hero, 999.0)
		await h.advance_frames(3, true)
		h.check(c.g.battle_record.data.statistics.units_destroyed > b4, "Hero kill")
		c.g.surrender(c.e)
		await h.advance_frames(4, false)
		var tabs: Array = c.g.hud._overlay.find_children("*", "TabContainer", true, false)
		h.check(not tabs.is_empty() and tabs[0].get_tab_count() == 3, "3 tabs")
	else:
		hero.experience = 550.0
		hero.shields = 10.0
		_find(c.e, "Infantry").receive_damage(hero, 999.0)
		await h.advance_frames(3, false)
		h.check(hero.shields >= 10.0 + hero.shields_max * 0.24, "Helix Ace +25% shield")
		hero.receive_damage(_find(c.e, "Tank"), 999.0)
		if is_instance_valid(hero) and hero.hp > 0.0:
			hero.receive_damage(_find(c.e, "Tank"), 999.0)
		await h.advance_frames(5, true)
		await _recall_hero(h, c.h, 275.0)
	return h.result()


func _test_t3_01(h: E2EHarness) -> Dictionary:
	var ds := "main-menu/UnitTelemetryWidget.gd|match/handlers/MatchEndHandler.gd|"
	ds += "match/handlers/MatchEndHandler.tscn|match/BastionDemo.gd|match/BastionDemo.tscn|"
	for dp in (ds + "match/BastionDemoHUD.gd").split("|"):
		h.check_eq(ResourceLoader.exists("res://source/" + dp), false, "Absent: " + dp)
	var p := "match/hud/TacticalPauseBar.gd|match/combat/UnitCounters.gd|"
	p += "match/hud/BattleSubtitles.gd|match/audio/VoiceLines.gd"
	var mp := M + "maps/battlefields/DesertFrontierMap.tscn"
	var c := await _sk(h, {"map_path": mp, "warmup_frames": 10}, 0, true, p)
	if c.is_empty():
		return h.result()
	var ru := _tree(h).get_nodes_in_group("resource_units")
	var ra := ru.any(func(d): return "resource_a" in d)
	h.check(ra and not ru.any(func(d): return "resource_b" in d), "ResA")
	h.check(c.g.hud.get_script().get_base_script() == c.s[0] and c.g.hud.layer == 5, "Bar")
	await h.push_key(KEY_SPACE)
	var t0: float = c.g.simulation_time
	await h.advance_frames(8, false)
	h.check(_tree(h).paused and is_equal_approx(c.g.simulation_time, t0), "Paused")
	await h.push_key(KEY_SPACE)
	await h.advance_frames(5, true)
	h.check(not _tree(h).paused and c.g.simulation_time > t0, "Unpaused")
	var tank := _find(c.h, "Tank")
	c.g.hud.select_units([tank])
	await h.advance_frames(2, false)
	var sel := tank.get_node("Selection")
	h.check(tank.global_position.y > 0.1 and sel._circle.visible and sel._range_ring.visible, "E")
	h.autoload("Globals").options.subtitles = true
	var sub: Node = c.g.subtitles
	c.h.get_node("BattleVoice")._clear()
	c.h.get_node("BattleVoice").say(c.s[3].EVENTS.UNIT_UNDER_ATTACK)
	await h.advance_frames(3, false)
	var ok_sub: bool = sub != null and sub.layer == 12 and sub._card.mouse_filter == 2
	h.check(ok_sub and sub._card.visible, "Sub")
	var tb: String = c.s[1].format_tooltip("RocketInfantry", "bastion")
	var tb2: String = c.s[1].format_tooltip("RocketInfantry", "helix")
	h.check(tb == tb2 and tb.contains(tr("Main Battle Armor")), "Role")
	return h.result()


func _test_t3_02(h: E2EHarness) -> Dictionary:
	var ug := h.require_script(M + "handlers/UnitGroupSelectionHandler.gd")
	if _gate(h, "kb") == null or ug == null or not h.require_symbol(ug, "steal_to_group", "UG"):
		return h.result()
	var c := await _sk(h, {"warmup_frames": 10}, 0, true)
	if c.is_empty():
		return h.result()
	if not _syms(h, [[c.g.hud, "idle_worker_badge"], [c.g.hud, "control_groups_dock"]]):
		return h.result()
	var ws: Array = c.h.get_children().filter(func(u): return "type" in u and u.type == "Worker")
	ws.map(func(w): w.issue_manual_order(null))
	c.g.hud.select_units(ws)
	await h.push_key(KEY_1, KEY_MASK_CTRL)
	await h.advance_frames(2, false)
	h.check(c.g.hud.idle_worker_badge.visible, "IdleWorkerBadge")
	await h.push_key(KEY_PERIOD)
	h.check_eq(_tree(h).get_nodes_in_group("selected_units").size(), 1, ".")
	await h.push_key(KEY_PERIOD, KEY_MASK_CTRL)
	h.check_eq(_tree(h).get_nodes_in_group("selected_units").size(), ws.size(), "Ctrl+.")
	c.g.hud.select_units([ws[0], _find(c.h, "Tank")])
	await h.push_key(KEY_2, KEY_MASK_ALT)
	await h.advance_frames(3, false)
	var dk: Node = c.g.hud.control_groups_dock
	var ok_1: bool = not ws[0].is_in_group("unit_group_1")
	h.check(ok_1 and dk._buttons[1].text == "1 [%d]" % (ws.size() - 1), "Dock 1")
	h.check_eq(dk._buttons[2].text, "2 [2]", "Dock 2")
	return h.result()


func _test_t3_03(h: E2EHarness) -> Dictionary:
	var p := "match/network/NetworkProtocol.gd|match/network/NetworkGate.gd|"
	var s := _req(h, p + "match/network/ReplayFile.gd|match/network/ReplayPlayback.gd")
	var m_ok := "replays/latest" in FileAccess.get_file_as_string(M + "Match.gd")
	if s.is_empty() or not ("refiner_config" in s[0].KINDS and m_ok):
		return h.result() if s.is_empty() else h.skip_missing("M1 NetworkProtocol & replay")
	var before := _dir_files(LATEST)
	var g := await h.start_skirmish({"faction": "helix", "map_path": PLAIN_MAP, "warmup_frames": 4})
	if g != null:
		var rec := g.get_node_or_null("LocalReplayRecorder")
		var hp: Node = g._get_human_player()
		var cond := await _sp(h, g, hp, "PhaseCondenser", Vector3(4, 0, -4))
		var bot := await _sp(h, g, hp, "CombatRobot", Vector3(-4, 0, 4))
		var bar := _find(hp, "Barracks")
		await h.wait_until(func(): return rec != null and rec._started, 60, true)
		await h.advance_frames(2, true)
		var ri := {"kind": "refiner_config", "player_id": 0, "op": "set_target_tier", "value": 2}
		ri["unit_ids"] = [s[1].id_for(cond)]
		var wi := {"kind": "weapon_mode", "player_id": 0, "mode": "interception"}
		wi["unit_ids"] = [s[1].id_for(bot)]
		var pi := {"kind": "production_repeat", "player_id": 0, "role": "Infantry", "enabled": true}
		pi["building_id"] = s[1].id_for(bar)
		var ok3: bool = s[1].intercept(cond, ri) and s[1].intercept(bot, wi)
		h.check(ok3 and s[1].intercept(bar, pi), "3")
		await h.advance_frames(8, true)
		var cr := await _replay_end(h, g, before, s[3])
		if not cr.is_empty():
			var arc: Variant = s[2].new()
			h.check(arc.open_read(cr[0]), "Open: " + arc.error)
			var ks := []
			for k in arc.records.size():
				if arc.records[k].kind == s[2].COMMAND:
					ks.append(String(arc.read_record(k).get("intent", {}).get("kind", "")))
			var h3 := "refiner_config" in ks and "weapon_mode" in ks
			h.check(h3 and "production_repeat" in ks and not arc.footer.is_empty(), "3 cmds")
			arc.close()
	_cleanup_replays(before)
	return h.result()


func _test_t3_04(h: E2EHarness) -> Dictionary:
	var p := "match/network/NetworkProtocol.gd|match/network/NetworkGate.gd|"
	p += "match/units/traits/ProductionQueue.gd|match/units/actions/CastMoveAction.gd|"
	var s := _req(h, p + "match/network/NetworkSession.gd")
	if s.is_empty():
		return h.result()
	var sy := [[s[0], "CMD_CAST_ABILITY"], [s[2], "set_auto_repeat"], [s[3], "_physics_process"]]
	if not _syms(h, sy):
		return h.result()
	var c := await _sk(h, {"map_path": PLAIN_MAP, "warmup_frames": 8}, 0, true)
	if c.is_empty():
		return h.result()
	var sess: Variant = s[4].new()
	_tree(h).root.add_child(h.track_node(sess))
	for kv in [["authority", true], ["local_slot", 0], ["game", c.g]]:
		sess.set(kv[0], kv[1])
	c.g.set_meta("network_session", sess)
	var rkt := await _sp(h, c.g, c.h, "RocketInfantry", Vector3(0, 0, 2))
	var bar := _find(c.h, "Barracks")
	await h.advance_frames(2, true)
	sess._prime_definitions()
	sess.registry.capture(c.g)
	var rp := {"kind": "production_repeat", "player_id": 0, "role": "Infantry", "enabled": true}
	rp["building_id"] = sess.id_for(bar)
	var ab := {"kind": "ability", "player_id": 0, "ability_id": "guided_salvo", "target_id": -1}
	ab["unit_ids"] = [sess.id_for(rkt)]
	ab["point"] = s[0].quantize(rkt.global_position + Vector3(24, 0, 0))
	h.check(s[1].intercept(bar, rp) and s[1].intercept(rkt, ab), "Intercept")
	await h.advance_frames(6, true)
	var sr := await _snap_rt(h, c.g, [bar, rkt])
	if not sr.is_empty() and sr.loaded.get("ok", false):
		var q: Variant = sr.rest.entities[sr.ids[0]].production_queue.auto_repeat_roles
		h.check("Infantry" in q and sr.rest.entities[sr.ids[1]].action != null, "v24")
	sess.shutdown()
	return h.result()


func _test_t3_05(h: E2EHarness) -> Dictionary:
	return await _g_hero(h, 0)


func _test_t3_06(h: E2EHarness) -> Dictionary:
	return await _g_hub(h, 0)


func _test_t3_07(h: E2EHarness) -> Dictionary:
	var rb := h.require_script(M + "hud/RosterButton.gd")
	var btn: Button = h.track_node(rb.new()) if rb != null else null
	if btn == null:
		return h.result()
	var wrap: bool = btn._title.max_lines_visible >= 2 and btn._title.autowrap_mode == 3
	var star := ["set_hero_star", "show_hero_star", "_hero_star"].any(
		func(k): return h.has_symbol(btn, k) or h.has_symbol(rb, k)
	)
	if not wrap or not star:
		return h.skip_missing("M2 RosterButton 2-line wrap & star")
	var root := _tree(h).root
	var prev := [TranslationServer.get_locale(), root.mode, root.size, root.content_scale_size]
	h.autoload("Globals").options.language = "zh_CN"
	h.autoload("Globals").options.interface_scale = 1.5
	h.autoload("Globals").options.apply()
	var ks := ["mode", "size", "content_scale_size"]
	for i in 3:
		root.set(ks[i], [Window.MODE_WINDOWED, Vector2i(1280, 720), Vector2i(1280, 720)][i])
	var c := await _sk(h, {"warmup_frames": 10})
	if not c.is_empty():
		var ref := await _sp(h, c.g, c.h, "ForwardRefinery", Vector3(5, 0, 0))
		for u in [_find(c.h, "Tank"), _find(c.h, "Barracks"), ref]:
			c.g.hud.select_units([u])
			await h.advance_frames(3, false)
		var ib: Node = c.g.find_child("InfoBay", true, false)
		var menus: Node = c.g.find_child("UnitMenus", true, false)
		var vr: Rect2 = c.g.get_viewport().get_visible_rect()
		h.check(ib != null and menus.find_children("*", "ScrollBar", true, false).is_empty(), "HUD")
		for lbl in ib.find_children("*", "Label", true, false):
			for bad in BAD_ZH.split("|"):
				h.check(not String(lbl.text).contains(bad), "Bad zh_CN: " + bad)
		for b in menus.find_children("*", "Button", true, false):
			h.check(b.get_script() != rb or not b.visible or vr.encloses(b.get_global_rect()), "B")
	for i in 3:
		root.set(["mode", "size", "content_scale_size"][i], prev[i + 1])
	TranslationServer.set_locale(String(prev[0]))
	return h.result()


func _test_t3_08(h: E2EHarness) -> Dictionary:
	var raw := FileAccess.get_file_as_string("res://assets/audio/campaign/briefings.json")
	if not ('"directives"' in raw or '"commands"' in raw):
		return h.skip_missing("Timeline directives in briefings.json")
	var scn := h.require_scene(M + "campaign/CampaignBriefing.tscn")
	if scn == null:
		return h.result()
	var prev := TranslationServer.get_locale()
	h.autoload("Globals").options.language = "zh_CN"
	h.autoload("Globals").options.apply()
	var node: Control = h.track_node(scn.instantiate())
	_tree(h).root.add_child(node)
	await h.advance_frames(2, false)
	if h.require_symbol(node, "set_portrait_state", "CampaignBriefing"):
		for mid in ["supply_line", "helix_pruning", "frontier_the_coalition"]:
			node.configure(mid)
			node.seek(4.0)
			await h.advance_frames(2, false)
			h.check(not node.objectives.get_rect().intersects(node.dialogue_panel.get_rect()), mid)
			for bad in BAD_ZH.split("|"):
				h.check(not String(node.objectives.text).contains(bad), "Term: " + bad)
			for expr in ["normal", "tense", "static_damaged"]:
				node.call("set_portrait_state", expr)
				h.check(node.foreground.texture != null, expr)
	TranslationServer.set_locale(prev)
	return h.result()


func _test_t3_09(h: E2EHarness) -> Dictionary:
	var st := h.autoload("ScreenTransition")
	var gl := h.autoload("Globals")
	if st == null or gl == null or h.require_script(M + "academy/TacticalAcademy.gd") == null:
		return h.skip_missing("M2/M4 ScreenTransition & Academy") if st == null else h.result()
	if not h.require_symbol(gl.options, "onboarding_seen", "Options"):
		return h.result()
	var l_raw := FileAccess.get_file_as_string("res://source/main-menu/Loading.gd")
	if not "load_threaded_request" in l_raw:
		return h.skip_missing("M2 threaded Loading.gd")
	gl.options.onboarding_seen = false
	var main := await h.boot_scene("res://source/main-menu/Main.tscn")
	if main != null:
		var dis := main.find_child("*Dismiss*", true, false) as BaseButton
		if h.check(dis != null, "Dismiss"):
			await h.push_click(dis.get_global_rect().get_center())
			await h.advance_frames(2, false)
			h.check_eq(gl.options.onboarding_seen, true, "onboarding_seen")
		var main_id := main.get_instance_id()
		st.goto_scene("res://source/main-menu/CampaignHub.tscn")
		var sw := func():
			var cur := _tree(h).current_scene
			return is_instance_valid(cur) and cur.get_instance_id() != main_id
		h.check(await h.wait_until(sw, 90, false), "ScreenTransition")
		h.track_node(_tree(h).current_scene)
	return h.result()


func _test_t3_10(h: E2EHarness) -> Dictionary:
	var pq := h.require_script(M + "units/traits/ProductionQueue.gd")
	if pq == null or not h.require_symbol(pq, "set_auto_repeat", "PQ"):
		return h.result()
	var c := await _sk(h, {"warmup_frames": 10}, 500)
	if c.is_empty():
		return h.result()
	var bar := _find(c.h, "Barracks")
	var vf := _find(c.h, "VehicleFactory")
	var ov: Control = c.g.hud.production_overview
	ov.refresh()
	await h.advance_frames(3, false)
	var ks: Array = ov.keys().filter(func(k): return k.get_meta("building", null) == bar)
	var kf: Array = ov.keys().filter(func(k): return k.get_meta("building", null) == vf)
	if ks.is_empty() or kf.is_empty():
		return h.skip_missing("M2 ProductionOverview IDLE slots")
	c.g.hud.select_units([bar])
	await h.advance_frames(3, false)
	var um: Node = c.g.find_child("UnitMenus", true, false)
	var fn := func(b): return b.visible and "Infantry" in String(b.name)
	var card: Array = um.find_children("*", "Button", true, false).filter(fn)
	if h.check(not card.is_empty(), "Infantry card"):
		await h.push_click(
			card[0].get_global_rect().get_center(), MOUSE_BUTTON_LEFT, KEY_MASK_SHIFT
		)
	var q: Variant = bar.production_queue
	var sz0: int = q.size()
	q.set_auto_repeat("Infantry", true)
	await h.push_click(ks[0].get_global_rect().get_center(), MOUSE_BUTTON_RIGHT)
	h.check(sz0 >= 1 and sz0 <= 5 and q.size() == sz0 - 1, "Shift x5 & RMB")
	h.check("Infantry" in q.auto_repeat_roles and vf.production_queue.size() == 0, "IDLE")
	return h.result()


func _sph(h: E2EHarness, csv: String, nxt: String) -> Dictionary:
	var sc := h.require_script(M + "players/human/StructurePlacementHandler.gd")
	var ok_s := sc == null or Array(csv.split("|")).any(func(k): return h.has_symbol(sc, String(k)))
	if not ok_s:
		h.skip_missing("M2/M3 StructurePlacementHandler")
		return {}
	var ns := h.require_script(M + nxt) if sc != null else null
	var hlx := nxt.begins_with("economy")
	if ns == null or (hlx and not h.require_symbol(ns, "CONDENSER_BOOST_RADIUS", "HP")):
		return {}
	var c := await _sk(h, {"faction": "helix" if hlx else "bastion", "warmup_frames": 10}, 500)
	if not c.is_empty():
		c["nxt"] = ns
		c["hd"] = c.h.get_node("StructurePlacementHandler")
	return c


func _test_t3_11(h: E2EHarness) -> Dictionary:
	var sy := "GRID_SNAP|SNAP_STEP|SNAP_SIZE|GRID_SIZE|SNAP_METERS|_snap_position|_snap_to_grid|"
	sy += "snap_to_grid|_apply_snap|_tethers|_mineral_tethers|_exclusion_rings"
	var c := await _sph(h, sy, "units/SkyhookDropship.gd")
	if c.is_empty():
		return h.result()
	c.hd._start_structure_placement(h.require_scene(M + "units/ForwardRefinery.tscn"))
	await h.advance_frames(2, false)
	c.hd._set_blueprint_position(Vector2(967, 543))
	var bp: Vector3 = c.hd._active_blueprint_node.global_position
	h.check(is_equal_approx(bp.x, roundf(bp.x)) and is_equal_approx(bp.z, roundf(bp.z)), "1m")
	await h.push_click(Vector2(600, 400), MOUSE_BUTTON_RIGHT)
	var ref := await _sp(h, c.g, c.h, "ForwardRefinery", Vector3(6, 0, 0))
	var ship := await _sp(h, c.g, c.h, "SkyhookDropship", Vector3(0, 0, 6))
	var ld1: bool = ship.load_cargo(_find(c.h, "Tank")) and ship.load_cargo(_find(c.h, "Infantry"))
	h.check(ld1 and ship.used_slots() == 5, "5")
	ship.unload_all(ref.global_position + Vector3(2, 0, 0))
	await h.advance_frames(3, true)
	h.check_eq(ship.used_slots(), 0, "Skyhook unloaded")
	return h.result()


func _test_t3_12(h: E2EHarness) -> Dictionary:
	var c := await _sph(h, "_exclusion_rings|_condenser_rings", "economy/HarvestingProfile.gd")
	if c.is_empty():
		return h.result()
	var cond := await _sp(h, c.g, c.h, "PhaseCondenser", Vector3(4, 0, -4))
	c.hd._start_structure_placement(h.require_scene(M + "units/PhaseCondenser.tscn"))
	await h.advance_frames(2, true)
	c.hd._active_blueprint_node.global_position = cond.global_position + Vector3(4, 0, 0)
	var exp_v: int = c.hd.BlueprintPositionValidity.CONDENSER_SPACING
	h.check_eq(c.hd._calculate_blueprint_position_validity(), exp_v, "8m invalid")
	await h.push_click(Vector2(600, 400), MOUSE_BUTTON_RIGHT)
	var wk := _find(c.h, "Worker")
	wk.global_position = cond.global_position + Vector3(10.0, 0, 0)
	c.nxt.apply_delivery_boost(wk)
	h.check(cond.refining.boost_left > 0.0, "14m Skimmer boost")
	return h.result()


func _test_t3_13(h: E2EHarness) -> Dictionary:
	var do_s := h.require_script(M + "hud/DirectOrders.gd")
	if do_s == null or not h.require_symbol(do_s, "GROUP_SYNC_ABILITIES", "DO"):
		return h.result()
	var c := await _sk(h, {"warmup_frames": 10}, 500)
	if c.is_empty():
		return h.result()
	var opts: Variant = h.autoload("Globals").options
	opts.master_volume = maxf(0.75, float(opts.master_volume))
	opts.effects_volume = 0.75
	opts.apply()
	var nar: Node = c.h.get_node_or_null("VoiceNarratorController")
	var sig: Signal = h.autoload("MatchSignals").unit_production_started
	if nar != null and sig.is_connected(Callable(nar, "_on_production_started")):
		return h.skip_missing("M2 VoiceNarratorController Training trim")
	var voice: Node = c.h.get_node("BattleVoice")
	await h.wait_until(func(): return voice.current.is_empty(), 180, false)
	var caps: Array[String] = []
	voice.caption_changed.connect(func(ln): caps.append(String(ln.get("text", ""))))
	_find(c.h, "Barracks").production_queue.produce(h.require_scene(M + "units/Infantry.tscn"))
	var r1 := await _sp(h, c.g, c.h, "RocketInfantry", Vector3(0, 0, 4))
	var r2 := await _sp(h, c.g, c.h, "RocketInfantry", Vector3(2, 0, 4))
	var before: int = c.g.combat_audio.played_count
	var do: Variant = c.g.hud.direct_orders
	var tks: Array = c.h.get_children().filter(func(u): return "type" in u and u.type == "Tank")
	c.g.hud.select_units(tks)
	do.activate_ability("smoke_screen")
	c.g.hud.select_units([r1, r2])
	do.arm_ability("guided_salvo")
	do._commit_ability(r1.global_position + Vector3(8, 0, 0), null)
	await h.advance_frames(6, true)
	h.check(c.g.combat_audio.played_count > before and caps.count("Training.") == 0, "SFX")
	return h.result()


func _test_t3_14(h: E2EHarness) -> Dictionary:
	return await _g_hero(h, 1)


func _test_t3_15(h: E2EHarness) -> Dictionary:
	var p := "data-model/Options.gd|match/units/actions/CastMoveAction.gd|match/hud/DirectOrders.gd"
	var c := await _sk(h, {"enable_camera": true, "warmup_frames": 10}, 500, true, p)
	if c.is_empty() or _gate(h, "kb") == null:
		return h.result()
	if not _syms(h, [[c.s[0].DEFAULTS, "quick_cast"], [c.s[1], "_physics_process"]]):
		return h.result()
	h.autoload("Globals").options.quick_cast = 2
	var rkt := await _sp(h, c.g, c.h, "RocketInfantry", Vector3(-6, 0, 0))
	var dr := await _sp(h, c.g, c.h, "Drone", Vector3(14, 0, 0))
	dr.stance = dr.Stance.HOLD_FIRE
	await h.push_key(KEY_SPACE)
	var t0: float = c.g.simulation_time
	c.g.hud.select_units([rkt])
	c.g.hud.direct_orders.arm_ability("guided_salvo")
	c.g.hud.direct_orders._commit_ability(dr.global_position, null)
	h.check(_tree(h).paused and is_equal_approx(c.g.simulation_time, t0), "Precast")
	h.check(rkt.action != null and rkt.action.get_script() == c.s[1], "CastMoveAction")
	await h.push_key(KEY_SPACE)
	var fn := func(): return rkt.abilities.get_ability("guided_salvo").cooldown_left > 0.0
	h.check(await h.wait_until(fn, 240, true), "Fired on unpause")
	return h.result()


func _test_t3_16(h: E2EHarness) -> Dictionary:
	var at := _gate(h, "mort")
	if at == null or not h.require_symbol(at, "UNANCHOR_SECONDS", "AT"):
		return h.result()
	var c := await _sk(h, {"faction": "bastion", "opponent": "bastion", "warmup_frames": 10})
	if not c.is_empty():
		var col := await _sp(h, c.g, c.h, "AdvancedTank")
		col.abilities.trigger("siege_anchor")
		await h.advance_frames(45, true)
		h.check(is_equal_approx(col.attack_range, 22.0), "Colossus 22m")
		var mo := h.load_script(M + "orders/ManualOrders.gd")
		col.manual_orders.submit(mo.point_order("move", col.global_position + Vector3(8, 0, 0)))
		await h.advance_frames(50, true)
		h.check(not col.abilities.get_ability("siege_anchor").is_active, "Unanchored")
		await _free_sc(h, c.g)
	var cf := await _sk(h, {"faction": "frontier", "warmup_frames": 10})
	if not cf.is_empty():
		var rig := await _sp(h, cf.g, cf.h, "AdvancedTank")
		rig.abilities.trigger("mortar_mode")
		await h.advance_frames(50, true)
		h.check(is_equal_approx(rig.attack_range, 17.5), "BattleRig 17.5m")
	return h.result()


func _test_t3_17(h: E2EHarness) -> Dictionary:
	return await _g_hero(h, 2)


func _test_t3_18(h: E2EHarness) -> Dictionary:
	if _gate(h, "mort") == null or _gate(h, "vet") == null:
		return h.result()
	var cf := await _sk(h, {"faction": "frontier", "map_path": PLAIN_MAP}, 0, true)
	if cf.is_empty():
		return h.result()
	var rig := await _sp(h, cf.g, cf.h, "AdvancedTank")
	var hi := _find(cf.h, "Infantry")
	var ea := await _sp(h, cf.g, cf.e, "Infantry")
	var bp: Vector3 = hi.global_position + Vector3(4, 0, 0)
	ea.global_position = bp
	var bnk: Variant = cf.g.engineering._spawn_emplacement(cf.e, "bunker", bp, 0.0, "eb")
	bnk.enter(ea)
	for u in [rig, hi, ea]:
		u.stance = u.Stance.HOLD_FIRE
	rig.abilities.trigger("mortar_mode")
	await h.advance_frames(50, true)
	var rxp0: float = rig.experience
	(await _sp(h, cf.g, cf.e, "Infantry")).receive_damage(rig, 999.0)
	rig.experience = 550.0
	var et := _find(cf.e, "Tank")
	et.receive_damage(rig, 10.0)
	h.check(rig.experience > rxp0 and (et.has_meta("armor_debuff") or "armor_debuff" in et), "Ace")
	var b4 := [hi.experience, ea.hp]
	h.check(hi.abilities.trigger("frag_grenade", bnk.global_position, bnk), "Frag vs bunker")
	var gh := "garrison_host"
	var ea_ref: WeakRef = weakref(ea)
	await h.wait_until(
		func():
			var cur: Variant = ea_ref.get_ref()
			return cur == null or not is_instance_valid(cur) or not cur.has_meta(gh),
		90,
		true
	)
	var ea_after: Variant = ea_ref.get_ref()
	h.check((ea_after == null or not is_instance_valid(ea_after) or ea_after.hp < b4[1]) and hi.experience > b4[0], "Frag XP")
	return h.result()


func _test_t3_19(h: E2EHarness) -> Dictionary:
	var s := _req(h, "match/economy/MacroEconomy.gd|match/units/non-player/Wreck.gd")
	var tc := _gate(h, "tech9")
	if s.is_empty() or tc == null:
		return h.result()
	var ok_f: bool = not s[0].definitions("frontier").is_empty()
	if not (ok_f and h.require_symbol(s[1], "original_refined_cost", "W")):
		return h.skip_missing("M3 Frontier Convoy HQ & Wreck salvage >= 6")
	var c := await _sk(h, {"faction": "frontier", "opponent": "bastion", "warmup_frames": 10}, 500)
	if not c.is_empty():
		c.h.logistics = 20.0
		h.check(_find(c.h, "CommandCenter").abilities.trigger("wasteland_mobilization"), "Convoy")
		var t1 := _t1_tech(tc, "frontier")
		h.check(not t1.is_empty() and c.h.technology.enqueue(t1, _find(c.h, "CommandLab")), "T1")
		c.h.technology.completed.append("salvage_war_machine")
		var wk: Node = h.require_scene(M + "units/non-player/Wreck.tscn").instantiate()
		wk.player = c.e
		wk.original_refined_cost = 10
		c.g.map.add_child(wk)
		var w := _find(c.h, "Worker")
		wk.global_position = w.global_position + Vector3(1.1, 0, 0)
		await h.advance_frames(2, true)
		h.check(wk.dismantle(w), "Salvage >= 6 enemy wreck")
	return h.result()


func _test_t3_20(h: E2EHarness) -> Dictionary:
	return await _g_hub(h, 1)


func _test_t3_21(h: E2EHarness) -> Dictionary:
	var p := "data-model/PlayerSettings.gd|match/players/skirmish-ai/SkirmishDifficulty.gd|"
	var s := _req(h, p + "data-model/MatchSettings.gd|match/units/non-player/ResourceUnit.gd")
	if s.is_empty():
		return h.result()
	var syms := [[s[0].new(), "handicap"], [s[1], "BRUTAL"], [s[1], "PERSONALITIES"]]
	syms.append_array([[s[2].new(), "victory_mode"], [s[3], "is_home_field"]])
	if not _syms(h, syms):
		return h.result()
	var pt: Variant = h.autoload("Constants").PlayerType
	var p0 := {"ctrl": pt.HUMAN, "fac": "frontier", "idx": 0}
	var p1 := {"idx": 1, "difficulty": s[1].BRUTAL, "personality": "blitzkrieg"}
	var g := await _boot_g(h, s[2], s[0], {"victory_mode": "relay_domination", "players": [p0, p1]})
	if g != null:
		var rig := await _sp(h, g, g._get_human_player(), "CrackRig", Vector3(24, 0, 24))
		var deps := _tree(h).get_nodes_in_group("resource_units")
		deps.map(func(d): d.is_home_field = false)
		deps[0].global_position = rig.global_position + Vector3(3, 0, 0)
		h.check(rig.refining.is_hot_zone() and "relay_scores" in g, "Hot-zone + Relay")
	return h.result()


func _test_t3_22(h: E2EHarness) -> Dictionary:
	var p := "data-model/PlayerSettings.gd|match/players/skirmish-ai/SkirmishDifficulty.gd|"
	var s := _req(h, p + "match/network/ReplayFile.gd|match/network/ReplayPlayback.gd")
	if s.is_empty() or not _syms(h, [[s[0].new(), "handicap"], [s[1], "BRUTAL"]]):
		return h.result()
	var pt: Variant = h.autoload("Constants").PlayerType
	var before := _dir_files(LATEST)
	var pls := []
	for i in 4:
		var d := {"ctrl": pt.HUMAN if i == 0 else pt.SIMPLE_CLAIRVOYANT_AI, "idx": i, "team": i}
		var ex := {"fac": ["bastion", "helix", "frontier", "bastion"][i], "difficulty": s[1].BRUTAL}
		pls.append(_mk_player(h, s[0], d.merged(ex).merged({"handicap": 0.75 + 0.25 * float(i)})))
	var mp := M + "maps/battlefields/FourRiversMap.tscn"
	var g := await h.start_skirmish({"map_path": mp, "players": pls, "warmup_frames": 8})
	if g != null:
		h.check(_find(g._get_human_player(), "Tank").hp > 0, "Handicap HP > 0")
		var rec := g.get_node_or_null("LocalReplayRecorder")
		await h.wait_until(func(): return rec != null and rec._started, 60, true)
		await _replay_end(h, g, before, s[3])
	_cleanup_replays(before)
	return h.result()


func _test_t3_23(h: E2EHarness) -> Dictionary:
	return await _g_hub(h, 2)


func _test_t3_24(h: E2EHarness) -> Dictionary:
	var raw := FileAccess.get_file_as_string("res://assets/audio/campaign/briefings.json")
	if not ('"directives"' in raw or '"commands"' in raw):
		return h.skip_missing("Timeline directives in briefings.json")
	var bp := h.require_script(M + "effects/BattlePresentation.gd")
	var scn := h.require_scene(M + "campaign/CampaignBriefing.tscn")
	if scn == null or bp == null:
		return h.result()
	if not is_equal_approx(float(bp.COLLAPSE_SCALE), 0.35):
		return h.skip_missing("M2/M4 Finale briefing & Behemoth collapse")
	var node: Control = h.track_node(scn.instantiate())
	_tree(h).root.add_child(node)
	node.configure("command_horizon")
	node.seek(5.0)
	await h.advance_frames(2, false)
	var g := await _start_mission(h, "command_horizon")
	if g != null:
		var fn := func(u): return "prism" in String(u.get("type")).to_lower()
		var bs := _tree(h).get_nodes_in_group("units").filter(fn)
		if h.check(not bs.is_empty(), "ApexPrismCitadel"):
			bs[0].hp = 0.0
			if bs[0].has_method("die"):
				bs[0].die()
			h.check(await h.wait_until(func(): return g.finished, 120, true), "Victory")
			h.check(is_equal_approx(Engine.time_scale, 1.0), "time_scale")
	return h.result()


func _test_t3_25(h: E2EHarness) -> Dictionary:
	return await _g_hub(h, 3)


func _test_t3_26(h: E2EHarness) -> Dictionary:
	var s := _req(h, "conquest/ConquestState.gd|conquest/ConquestMutators.gd")
	var tc := _gate(h, "tech9")
	if not s.is_empty() and tc != null:
		var before := _dir_files(LATEST)
		var st: Variant = s[0].new()
		st.start_run({"seed": 777, "battalion": 0, "ascension": 1})
		var ch: Array = st.roll_decree_choices(3)
		h.check(not ch.is_empty() and st.pick_decree(ch[0]), "Decree")
		var g: Node = await st.launch_current_node(_tree(h))
		if h.check(g != null, "Conquest"):
			h.track_node(g).tree_exited.connect(_cleanup_replays.bind(before), CONNECT_ONE_SHOT)
			await h.advance_frames(15, true)
			var hp: Node = g._get_human_player()
			hp.resource_a = 200
			hp.resource_b = 200
			var lab := _find(hp, "CommandLab")
			var t1 := _t1_tech(tc, hp.faction)
			h.check(lab != null and not t1.is_empty() and hp.technology.enqueue(t1, lab), "Cq")
	return h.result()


func _test_t3_27(h: E2EHarness) -> Dictionary:
	var p := "match/modes/LastStand.gd|scenario/ScenarioDocument.gd|"
	var s := _req(h, p + "main-menu/Play.gd|match/FactionCatalog.gd")
	if s.is_empty():
		return h.result()
	if not ("rtsmap" in FileAccess.get_file_as_string("res://source/main-menu/Play.gd")):
		return h.skip_missing("M5 Play.gd .rtsmap scan")
	var before := _dir_files(LATEST)
	var g: Node = await s[0].launch_solo(_tree(h), M + "maps/battlefields/HighlandCrownMap.tscn")
	if h.check(g != null, "LastStand"):
		h.track_node(g).tree_exited.connect(_cleanup_replays.bind(before), CONNECT_ONE_SHOT)
		g.start_wave(10)
		await h.advance_frames(15, true)
		h.check(int(g.behemoth_count) >= 2, "Wave 10 double-Behemoth")
		await _free_sc(h, g)
	_cleanup_replays(before)
	var ban := ["ApexPrismCitadel", "HexapodArbiter", "IronAnvilWarTrain"]
	for fac in ["bastion", "helix", "frontier"]:
		var opts: Array = s[3].production_options(fac, "VehicleFactory")
		h.check(opts.all(func(r): return r not in ban), fac)
	var mn := "e2e-t3-27-%d" % OS.get_process_id()
	var data: Dictionary = s[1].blank().merged({"title": "E2E T3 27 Map"}, true)
	h.check(s[1].new().write_document(mn, s[1].canonical(data)), ".rtsmap")
	var play := await h.boot_scene("res://source/main-menu/Play.tscn")
	if play != null:
		var fn := func(o): return "T3 27" in "\n".join(range(o.item_count).map(o.get_item_text))
		h.check(play.find_children("*", "OptionButton", true, false).any(fn), "Play")
	DirAccess.remove_absolute(s[1].DIRECTORY + mn + ".rtsmap")
	return h.result()
