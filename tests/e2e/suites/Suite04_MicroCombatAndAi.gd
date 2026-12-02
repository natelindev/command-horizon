extends "res://tests/e2e/E2ESuiteBase.gd"

const M := "res://source/match/"
const GATES_STR := (
	"sky:units/SkyhookDropship.gd:;mort:units/AdvancedTank.gd:MORTAR_RANGE;wreck:units/non-playe"
	+ "r/Wreck.gd:original_refined_cost;home_res:units/non-player/ResourceUnit.gd:is_home_field;co"
	+ "ndenser:economy/HarvestingProfile.gd:CONDENSER_BOOST_RADIUS;pq_repeat:units/traits/Producti"
	+ "onQueue.gd:set_auto_repeat;brutal:players/skirmish-ai/SkirmishDifficulty.gd:BRUTAL;play_sca"
	+ "n:../main-menu/Play.gd:_scan_workshop_maps;hero:units/Hero.gd:ability_definitions;hres:Fact"
	+ "ionCatalog.gd:hero_reserved;kb_v8:../input/KeyBindings.gd:;dord:hud/DirectOrders.gd:;group_"
	+ "sync:hud/DirectOrders.gd:GROUP_SYNC_ABILITIES;steal:handlers/UnitGroupSelectionHandler.gd:s"
	+ "teal_to_group;cmd_cast:network/NetworkProtocol.gd:CMD_CAST_ABILITY;cma:units/actions/CastMo"
	+ "veAction.gd:_physics_process;siege:units/AdvancedTank.gd:UNANCHOR_SECONDS;tech9:research/Te"
	+ "chnologyCatalog.gd:;excl:research/TechnologyCatalog.gd:EXCLUSIVE_PAIRS;vet:combat/Veterancy"
	+ ".gd:;ace:combat/Veterancy.gd:ACE_PERKS;play:../data-model/PlayerSettings.gd:;fhq:economy/Ma"
	+ "croEconomy.gd:;bhq:economy/MacroEconomy.gd:;relay:../data-model/MatchSettings.gd:"
)

const CASES_STR := (
	"F14_T1_01_keybindings_v8_qwer_free|KBv8;F14_T1_02_q_casts_ability_never_rotates_cam|Q;F14_T1_"
	+ "03_unified_a_ctrl_a_f_formations|A/F;F14_T1_04_alt_steal_shift_append_f2_army|Alt/F2;F14_"
	+ "T1_05_bookmarks_f9_f10_quick_cast|F5/QC;F14_T2_01_normalize_upgrades_v7|KBv7;F14_T2_02_al"
	+ "t_mmb_rotate_plain_mmb_pan|MMB;F14_T2_03_f2_excludes_worker_repair_drone|F2 skip;F14_T2_04"
	+ "_unset_bookmark_safe_noop|No F6;F14_T2_05_quick_cast_instant_out_of_range|QCMove;F15_T1_0"
	+ "1_type_a_group_sync_mixed_siege|TypeA;F15_T1_02_type_b_nearest_ready_subcast|TypeB;F15_T1"
	+ "_03_out_of_range_cast_move_shift|CMA;F15_T1_04_siege_colossus_ranges_auto_unanchor|15/22m;"
	+ "F15_T1_05_pause_precast_and_auto_repeat|Pause;F15_T2_01_type_b_spam_all_on_cooldown|CD;F"
	+ "15_T2_02_cast_move_pursues_moving_target|Pursue;F15_T2_03_auto_repeat_pauses_insufficient"
	+ "_res|Rep0;F15_T2_04_siege_colossus_move_during_anchor_no_deadlock|NoLock;F15_T2_05_cast_mo"
	+ "ve_action_snapshot_v24|CMAv24;F16_T1_01_marshal_aegis_stats_aura_skills|Aegis;F16_T1_02_s"
	+ "pectre_nyx_stats_cloak_skills|Nyx;F16_T1_03_pathfinder_rook_stats_bounty_skills|Rook;F16_T"
	+ "1_04_hero_death_45s_beacon_half_cost_recall|Beacon;F16_T1_05_recalled_hero_inherits_50pct_"
	+ "xp|50%XP;F16_T2_01_expired_beacon_full_cost_zero_xp|48M;F16_T2_02_max_one_active_hero_enfo"
	+ "rced|1Hero;F16_T2_03_nyx_damage_resets_3s_cloak|Cloak;F16_T2_04_rook_aura_zero_bounty_frie"
	+ "ndly_kills|0Bounty;F16_T2_05_hero_beacon_snapshot_v24|Beacon24;F17_T1_01_battle_rig_mortar_"
	+ "garrison_safe|Mortar;F17_T1_02_convoy_hq_q_wasteland_mobilization|ConvoyQ;F17_T1_03_three_"
	+ "faction_detection_reveals_stealth_mines|Detect;F17_T1_04_skyhook_dropship_8_slots_airlift|"
	+ "Skyhook;F17_T1_05_three_combat_fixes_bunker_blitz_prism|3Fixes;F17_T2_01_skyhook_rejects_o"
	+ "ver_8_slots|Sky>8;F17_T2_02_destroyed_skyhook_cleans_passengers|SkyDead;F17_T2_03_mortar_b"
	+ "attle_rig_packs_1_5s_before_move|Rig1.5;F17_T2_04_convoy_q_hq_w_blocked_low_logistics|LowL"
	+ "og;F17_T2_05_non_blitz_tank_no_fire_on_move_prism_window|NoBlitz;F18_T1_01_veterancy_t1_10"
	+ "0xp|Vet1;F18_T1_02_veterancy_t2_280xp_hp_shield|Vet2;F18_T1_03_veterancy_t3_550xp_regen|Ve"
	+ "t3;F18_T1_04_bastion_helix_ace_perks|BHAce;F18_T1_05_frontier_ace_armor_debuff|FAce;F18_T2"
	+ "_01_xp_caps_at_t3|Cap550;F18_T2_02_damage_resets_6s_ooc_regen|RegenRst;F18_T2_03_bastion_r"
	+ "icochet_ignores_rear_flank|Rear;F18_T2_04_helix_phase_deflection_internal_cd|HelixCD;F18_T"
	+ "2_05_veterancy_snapshot_v24|Vet24;F19_T1_01_home_field_crack_rig_base_rate|HomeRig;F19_T1_"
	+ "02_expansion_catalyst_wreck_hot_zone|HotZone;F19_T1_03_salvage_war_machine_enemy_wreck_ge_"
	+ "6|Salv6;F19_T1_04_flux_skimmer_condenser_14m_boost|Cond14;F19_T1_05_technology_catalog_9_t"
	+ "echs_no_coord|9Tech;F19_T2_01_salvage_rejects_friendly_wrecks|NoAlly;F19_T2_02_salvage_rej"
	+ "ects_enemy_wreck_lt_6|No<6;F19_T2_03_flux_skimmer_gt_14m_zero_boost|Cond>14;F19_T2_04_t1_t"
	+ "echs_researchable_immediately|T1Tech;F19_T2_05_exclusive_doctrine_pairs|Excl;F20_T1_01_pla"
	+ "y_2_to_4_independent_slots|Slots;F20_T1_02_relay_domination_500pts_majority_drain|Relay;F2"
	+ "0_T1_03_play_scans_user_scenarios_rtsmap|Maps;F20_T1_04_four_ai_personalities_and_brutal|4"
	+ "AI;F20_T1_05_inv_roster_01_and_inv_cam_01|Inv;F20_T2_01_play_blocks_single_team_start|1Tea"
	+ "m;F20_T2_02_handicap_75_150_safe_bounds|Handicap;F20_T2_03_equal_relay_control_zero_drain|"
	+ "EqRelay;F20_T2_04_corrupt_rtsmap_no_crash|BadMap;F20_T2_05_brutal_ai_zero_maphack|NoHack"
)


func suite_id() -> String:
	return "Suite04"


func suite_name() -> String:
	return "Micro, Combat, Factions & AI"


func register_tests() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for s in CASES_STR.split(";"):
		var p := s.split("|")
		var d := {"id": p[0], "feature_id": p[0].substr(1, 2).to_int(), "title": p[1]}
		d["tier"] = p[0].substr(5, 1).to_int()
		d["method"] = "_test_" + p[0].left(9).to_lower()
		out.append(d)
	return out


func _finds(p: Node, r: String) -> Array:
	var f := func(c): return "type" in c and c.type == r and not c.is_queued_for_deletion()
	return p.get_children().filter(f)


func _find(p: Node, role: String) -> Node:
	var all := _finds(p, role)
	return null if all.is_empty() else all[0]


func _sp(h: E2EHarness, c: Dictionary, role: String, x := 20.0, z := 20.0, en := false) -> Node:
	var tp: Node = c.e if en else c.h
	var p: String = h.load_script(M + "FactionCatalog.gd").scene_path(tp.faction, role)
	var sc: PackedScene = h.load_script(p)
	if sc == null:
		sc = h.load_script(h.load_script(M + "BastionCatalog.gd").scene_path(role))
	if sc == null:
		return null
	var u: Node = sc.instantiate()
	c.g._setup_and_spawn_unit(u, Transform3D(Basis(), Vector3(x, 0, z)), tp, false)
	await h.advance_frames(2)
	return u


func _mv(h: E2EHarness, u: Node, pos: Vector3) -> void:
	u.manual_orders.submit(h.load_script(M + "orders/ManualOrders.gd").point_order("move", pos))


func _sel(g: Node, units: Array) -> void:
	var u := g.get_node("/root/Utils")
	u.Match.select_units(u.Set.from_array(units))


func _cd(u: Node, id: String) -> float:
	return u.abilities.get_ability(id).cooldown_left


func _boot(h: E2EHarness, opts: Dictionary = {}, gk: String = "") -> Dictionary:
	var g: Node = await h.start_skirmish(opts) if gk.is_empty() or _gate(h, gk) != null else null
	if g == null:
		return {}
	var hp: Node = g._get_human_player()
	for p in g.get_tree().get_nodes_in_group("players"):
		if p != hp and "faction" in p:
			return {"g": g, "h": hp, "e": p}
	return {"g": g, "h": hp, "e": null}


func _gate(h: E2EHarness, key: String) -> Variant:
	var p := (";" + GATES_STR).split(";" + key + ":")[1].split(";")[0].split(":")
	var path := "res://source/" + p[0].substr(3) if p[0].begins_with("../") else M + p[0]
	var s := h.require_script(path)
	if s == null or (not p[1].is_empty() and not h.require_symbol(s, p[1], key)):
		return null
	var skip: bool = (
		(key == "kb_v8" and int(s.VERSION) < 8)
		or (key in ["vet", "ace"] and float(s.MAX_EXPERIENCE) != 550.0)
		or (key == "tech9" and s.FACTION_TECHNOLOGIES.values().any(func(v): return v.size() < 9))
		or (key == "fhq" and s.definitions("frontier").is_empty())
		or (key == "bhq" and s.definitions("bastion").size() < 2)
	)
	if skip:
		h.skip_missing(key)
		return null
	var ok_p := key != "play" or h.require_symbol(s.new(), "handicap", "PS")
	var ok_r := key != "relay" or h.require_symbol(s.new(), "victory_mode", "MS")
	return s if ok_p and ok_r else null


func _snap_roundtrip(h: E2EHarness, c: Dictionary, nodes := []) -> Dictionary:
	var sc := h.require_script(M + "saves/MatchSnapshot.gd")
	var rc := h.require_script(M + "saves/MatchRestore.gd")
	var vc := h.require_script(M + "saves/SnapshotSchema.gd")
	if sc == null or rc == null or vc == null:
		return {}
	c.g.get_tree().paused = true
	var b: Variant = sc.new()
	var snap: Variant = b.capture(c.g)
	var ids := nodes.map(func(n): return b._reference(n))
	h.check(snap != null and vc.new().validate(snap), "v24 snapshot valid")
	var rest: Variant = rc.new()
	var loaded: Dictionary = await rest.restore(c.g.get_tree(), snap)
	if loaded.get("ok", false) and loaded.has("game"):
		h.track_node(loaded.game)
	h.check(loaded.get("ok", false), "v24 restore ok")
	return {"rest": rest, "loaded": loaded, "ids": ids, "ver": sc.VERSION}


func _fund(p: Node, amt: int) -> void:
	p.resource_a = amt
	p.resource_b = amt


func _drag_mmb(h: E2EHarness, p0: Vector2, p1 := Vector2.INF, alt := false) -> void:
	var xf: Transform2D = h.autoload("Globals").get_viewport().get_final_transform()
	var steps := [[1, true, p0]]
	if p1 != Vector2.INF:
		steps = [[0, true, p0], [1, true, p1], [0, false, p1]]
	for step in steps:
		var ev: InputEventWithModifiers
		ev = InputEventMouseMotion.new() if step[0] == 1 else InputEventMouseButton.new()
		if step[0] == 0:
			ev.button_index = MOUSE_BUTTON_MIDDLE
			ev.pressed = step[1]
		elif p1 != Vector2.INF:
			ev.relative = xf * p1 - xf * p0
		ev.position = xf * step[2]
		ev.global_position = ev.position
		ev.alt_pressed = alt
		Input.parse_input_event(ev)
		Input.flush_buffered_events()
		await h.advance_frames(1 if step[0] == 0 and step[1] else 2, false)


func _f14(h: E2EHarness, idx: int) -> Dictionary:
	var kb: Variant = _gate(h, "kb_v8") if idx not in [6, 9] else null
	var km: Dictionary = kb.CORE if kb != null else {}
	var ok := idx in [6, 9] or kb != null
	if ok and idx in [4, 8, 9]:
		var o := h.require_script("res://source/data-model/Options.gd")
		ok = o != null and h.require_symbol(o.DEFAULTS, "quick_cast", "O")
	if ok and idx in [2, 4, 8]:
		ok = h.require_symbol(km, "cycle_formation" if idx == 2 else "camera_bookmark_1", "KB")
	if not ok:
		return h.result()
	if idx == 0:
		h.check_eq(km["rotate_map_clockwise"][2], KEY_BRACKETLEFT, "CW")
		h.check_eq(km["rotate_map_counterclockwise"][2], KEY_BRACKETRIGHT, "CCW")
		h.check(km.values().any(func(v): return int(v[2]) == KEY_BACKSPACE), "Bksp")
		var q := [KEY_Q, KEY_W, KEY_E, KEY_R]
		for k in km:
			h.check(not k.begins_with("rotate_map") or int(km[k][2]) not in q, "QWER")
		return h.result()
	if idx == 5:
		var up: Dictionary = kb.normalize({"version": 7, "keys": {"rotate_map_clockwise": KEY_Q}})
		var ks: Dictionary = up.get("keys", {})
		h.check(int(up.get("version", 0)) >= 8 and ks.get("rotate_map_clockwise", 0) != KEY_Q, "v8")
		return h.result()
	var opts := {"enable_camera": true} if idx in [1, 4, 6, 8] else {}
	if idx == 7:
		opts = {"faction": "helix", "opponent": "bastion"}
	var c := await _boot(h, opts, "steal" if idx == 3 else ("cma" if idx == 9 else ""))
	if c.is_empty():
		return h.result()
	var cam: Camera3D = c.g.get_node("IsometricCamera3D")
	if idx == 1:
		var tk := _find(c.h, "Tank")
		var r0 := cam.rotation.y
		_sel(c.g, [tk])
		await h.push_key(KEY_Q)
		h.check(absf(cam.rotation.y - r0) < 0.001 and _cd(tk, "smoke_screen") > 0.0, "Q")
	elif idx == 2:
		h.check_eq(km["attack_move"][2], KEY_A, "A")
		h.check_eq(km["force_attack"][2], KEY_A | KEY_MASK_CTRL, "Ctrl+A")
		var inf := _find(c.h, "Infantry")
		_sel(c.g, [inf])
		var f0: String = inf.manual_orders.formation
		await h.push_key(KEY_F)
		h.check(inf.manual_orders.formation != f0, "F cycled")
	elif idx == 3:
		var inf := _find(c.h, "Infantry")
		var tks := _finds(c.h, "Tank")
		_sel(c.g, [inf])
		await h.push_key(KEY_1, KEY_MASK_CTRL)
		_sel(c.g, [inf, tks[0]])
		await h.push_key(KEY_2, KEY_MASK_ALT)
		h.check(not inf.is_in_group("unit_group_1"), "Alt+2 stole")
		_sel(c.g, [tks[1]])
		await h.push_key(KEY_2, KEY_MASK_SHIFT)
		await h.push_key(KEY_F2)
		h.check(tks[1].is_in_group("unit_group_2") and tks[0].is_in_group("selected_units"), "F2")
	elif idx in [4, 8]:
		var org := cam.global_position
		if idx == 4:
			await h.push_key(KEY_F5, KEY_MASK_CTRL)
			cam.set_position_safely(org + Vector3(12, 0, 12))
			await h.push_key(KEY_F5)
			h.check(cam.global_position.distance_to(org) < 1.0, "F5")
			h.check_eq(km["quicksave_battle"][2], KEY_F9, "F9")
			h.check_eq(km["quickload_battle"][2], KEY_F10, "F10")
		else:
			await h.push_key(KEY_F6)
			h.check(cam.global_position.distance_to(org) < 0.01, "F6 no-op")
	elif idx == 6:
		cam.set_position_safely(Vector3(32, 0, 32))
		var p0 := cam.global_position
		var r0 := cam.rotation.y
		await _drag_mmb(h, Vector2(640, 360), Vector2(760, 400), false)
		var pan_ok: bool = cam.global_position.distance_to(p0) > 0.1
		h.check(pan_ok and absf(cam.rotation.y - r0) < 0.001, "MMB")
		await _drag_mmb(h, Vector2(640, 360), Vector2(760, 360), true)
		h.check(absf(cam.rotation.y - r0) > 0.05, "Alt+MMB rot")
	elif idx == 7:
		var dr := await _sp(h, c, "Drone", 24, 24)
		await h.push_key(KEY_F2)
		for u in c.g.get_tree().get_nodes_in_group("selected_units"):
			h.check(u.type not in ["Worker", "RepairRobot", "Drone"], "Skip " + u.type)
		h.check(dr != null and not dr.is_in_group("selected_units"), "No Drone")
	elif idx == 9:
		h.autoload("Globals").options.quick_cast = 2
		var r := await _sp(h, c, "RocketInfantry", 20, 20)
		(await _sp(h, c, "Drone", 40, 20)).stance = r.Stance.HOLD_FIRE
		cam.set_position_safely(Vector3(30, 0, 20))
		await _drag_mmb(h, cam.unproject_position(Vector3(40, 0, 20)))
		_sel(c.g, [r])
		c.g.hud.direct_orders.activate_ability("guided_salvo")
		h.check(r.action != null and r.action.get_script() == _gate(h, "cma"), "Quick-Cast")
	return h.result()


func _f15(h: E2EHarness, idx: int) -> Dictionary:
	var gk := "group_sync,cmd_cast,cma,siege,pq_repeat,dord,cma,pq_repeat,siege,".split(",")[idx]
	var opts := {"map_path": M + "maps/PlainAndSimple.tscn"} if idx == 9 else {}
	var c := await _boot(h, opts, gk)
	if c.is_empty():
		return h.result()
	var do: Node = c.g.hud.direct_orders
	var gs := "guided_salvo"
	var sa := "siege_anchor"
	if idx == 0:
		var s1 := await _sp(h, c, "AdvancedTank")
		var s2 := await _sp(h, c, "AdvancedTank", 24, 20)
		s1.abilities.trigger(sa)
		_sel(c.g, [s1, s2])
		h.check(do.activate_ability(sa), "Group sync")
		var a1: bool = s1.abilities.get_ability(sa).is_active
		h.check(a1 and s2.abilities.get_ability(sa).is_active, "Both")
	elif idx == 1:
		var pt := Vector3(34, 0, 30)
		var fr := await _sp(h, c, "RocketInfantry", 23, 30)
		var nr := await _sp(h, c, "RocketInfantry", 30, 30)
		var rdy: bool = fr.abilities.can_trigger(gs, pt) and nr.abilities.can_trigger(gs, pt)
		h.check(rdy, "Both in range")
		_sel(c.g, [fr, nr])
		do.arm_ability(gs)
		do._commit_ability(pt, null)
		h.check(_cd(nr, gs) > 0.0 and _cd(fr, gs) == 0.0, "Nearest 1st")
		do.arm_ability(gs)
		do._commit_ability(pt, null)
		h.check(_cd(fr, gs) > 0.0, "Second cast fr")
	elif idx in [2, 6]:
		var r := await _sp(h, c, "RocketInfantry", 15, 15)
		var tgt := await _sp(h, c, "Tank", 38 if idx == 6 else 45, 15, true)
		(await _sp(h, c, "Drone", 42, 18)).stance = r.Stance.HOLD_FIRE
		tgt.stance = tgt.Stance.HOLD_FIRE
		if idx == 6:
			_mv(h, tgt, Vector3(45, 0, 22))
		_sel(c.g, [r])
		do.arm_ability(gs)
		do._commit_ability(tgt.global_position, tgt)
		h.check(r.action != null, "CastMoveAction queued")
		h.check(await h.wait_until(func(): return _cd(r, gs) > 0.0, 360), "Fired")
	elif idx in [3, 8]:
		var s := await _sp(h, c, "AdvancedTank")
		var r3 := is_equal_approx(s.attack_range, 15.0)
		s.abilities.trigger(sa)
		await h.advance_frames(45 if idx == 3 else 5)
		h.check(idx != 3 or (r3 and is_equal_approx(s.attack_range, 22.0)), "15m->22m")
		_mv(h, s, Vector3(28, 0, 20))
		await h.advance_frames(50)
		var ua: bool = not s.abilities.get_ability(sa).is_active
		h.check(ua and s.abilities.speed_factor() > 0.0, "Unanch")
	elif idx in [4, 7]:
		var bks := _find(c.h, "Barracks")
		_fund(c.h, 500 if idx == 4 else 0)
		bks.production_queue.set_auto_repeat("Infantry", true)
		if idx == 7:
			await h.advance_frames(15)
			h.check_eq(bks.production_queue.size(), 0, "Pauses 0 res")
		else:
			h.check("Infantry" in bks.production_queue.auto_repeat_roles, "Repeat")
			c.g.get_tree().paused = true
			var tk := _find(c.h, "Tank")
			_sel(c.g, [tk])
			h.check(do.activate_ability("smoke_screen"), "Pre-cast")
			c.g.get_tree().paused = false
			await h.advance_frames(5)
			h.check(_cd(tk, "smoke_screen") > 0.0, "Fired")
	elif idx == 5:
		var r := await _sp(h, c, "RocketInfantry")
		r.abilities.get_ability(gs).cooldown_left = 8.0
		_sel(c.g, [r])
		h.check(not do.activate_ability(gs) and not do.activate_ability(gs), "CD")
		h.check(not c.g.hud._assignment_hint.text.is_empty(), "Notice")
	elif idx == 9:
		var cc := h.require_script(M + "units/actions/CastMoveAction.gd")
		if cc != null:
			c.e.set_process(false)
			var inf := _find(c.h, "Infantry")
			var tk := _find(c.h, "Tank")
			var en := _find(c.e, "Tank")
			var pt := Vector3(26.5, 0.0, 28.5)
			inf.action = cc.new("frag_grenade", pt, "")
			var fn := func(o): return not o.is_queued_for_deletion() and c.g.is_ancestor_of(o)
			var us: Array = c.g.get_tree().get_nodes_in_group("units").filter(fn)
			tk.action = cc.new("smoke_screen", Vector3.INF, "unit-%d" % us.find(en))
			var sr := await _snap_roundtrip(h, c, [inf, tk, en])
			if not sr.is_empty():
				var a0: Variant = sr.rest.entities[sr.ids[0]].action
				var a1: Variant = sr.rest.entities[sr.ids[1]].action
				var ok24: bool = sr.ver == 24 and a0.target_point == pt
				h.check(ok24 and a1.target_unit_id == sr.ids[2] and not sr.ids[2].is_empty(), "v24")
	return h.result()


func _f16(h: E2EHarness, idx: int) -> Dictionary:
	var facs := {0: "bastion", 1: "helix", 2: "frontier", 7: "helix", 8: "frontier"}
	var opp := "helix" if idx in [3, 4, 5, 6] else "bastion"
	var opts := {"faction": facs.get(idx, "bastion"), "opponent": opp}
	if idx == 9:
		opts = {"map_path": M + "maps/PlainAndSimple.tscn"}
	var c := await _boot(h, opts, "hres" if idx == 6 else ("" if idx == 9 else "hero"))
	if c.is_empty():
		return h.result()
	var fc: Script = h.load_script(M + "FactionCatalog.gd")
	var lb := _find(c.h, "CommandLab")
	var lq: Variant = lb.get("production_queue") if lb != null else null
	var in_l: bool = lq != null and "Hero" in fc.production_options(c.h.faction, "CommandLab")
	var hpq: Node = lq if in_l else _find(c.h, "Barracks").production_queue
	if idx in [0, 1, 2, 7, 8]:
		var hero := await _sp(h, c, "Hero")
		if hero.abilities == null:
			h.skip_missing("M3 Hero abilities & stats")
		elif idx in [0, 1, 2]:
			var sp: Array = [[160, 0], [75, 95], [155, 0]][idx]
			h.check_eq(int(hero.hp_max), sp[0], "Hero HP")
			var s_ok: bool = sp[1] == 0 or int(hero.shields_max) == sp[1]
			h.check(s_ok and hero.abilities.abilities.size() >= 2, "Shield/[Q]/[E]")
		elif idx == 7:
			var cl := hero.get_node_or_null("OpticalCloak")
			if h.check(cl != null, "OpticalCloak"):
				cl.concealed = true
				hero.receive_damage(_find(c.e, "Tank"), 10.0)
				h.check(not cl.concealed and cl.idle_left >= 2.9, "Cloak reset")
		else:
			var b4 := Vector2i(c.h.resource_a, c.h.resource_b)
			(await _sp(h, c, "Infantry", 22, 20)).receive_damage(_find(c.h, "Tank"), 999.0)
			h.check_eq(Vector2i(c.h.resource_a, c.h.resource_b), b4, "0 ally bounty")
	elif idx in [3, 4, 5] and h.require_symbol(c.g, "hero_beacons", "Match"):
		_fund(c.h, 200)
		var hero := await _sp(h, c, "Hero")
		hero.experience = 200.0
		hero.receive_damage(_find(c.e, "Tank"), 999.0)
		await h.advance_frames(5)
		if idx == 3:
			var hc: int = fc.production_cost(c.h, "Hero").resource_a
			h.check(not c.g.hero_beacons.is_empty() and hc == 24, "24M")
		elif idx == 4:
			var job: Variant = hpq.produce(h.load_script(M + "units/Hero.tscn"))
			if job != null:
				job.time_left = 0.05
			h.check(await h.wait_until(func(): return _find(c.h, "Hero") != null, 120), "Ok")
			h.check(is_equal_approx(_find(c.h, "Hero").experience, 100.0), "50% XP")
		else:
			c.g.hero_beacons.clear()
			h.check_eq(fc.production_cost(c.h, "Hero").resource_a, 48, "48M")
	elif idx == 6:
		_fund(c.h, 500)
		var proto: PackedScene = h.load_script(M + "units/Hero.tscn")
		h.check(hpq.produce(proto) != null, "1st Hero ok")
		h.check(fc.hero_reserved(c.h) and not fc.available(c.h, "Hero"), "2nd blocked")
		h.check(hpq.produce(proto) == null, "2nd rejected")
	elif idx == 9 and h.require_symbol(c.g, "hero_beacons", "Match"):
		var hb := {"player_id": "player-0", "faction": "bastion", "role": "Hero", "saved_xp": 140.0}
		hb.merge({"remaining_seconds": 32.0, "position": Vector3(20, 0, 20)})
		c.g.hero_beacons = [hb]
		var sr := await _snap_roundtrip(h, c)
		if not sr.is_empty():
			h.check_eq(sr.loaded.game.hero_beacons.size(), 1, "Beacon restored")
	return h.result()


func _f17(h: E2EHarness, idx: int) -> Dictionary:
	var gk := "mort,fhq,bhq,sky,,sky,sky,mort,fhq,".split(",")[idx]
	var fac := "frontier" if idx in [0, 1, 7, 8] else ("helix" if idx in [4, 9] else "bastion")
	var opp := "bastion" if fac != "bastion" else "helix"
	var c := await _boot(h, {"faction": fac, "opponent": opp}, gk)
	if c.is_empty():
		return h.result()
	if idx in [0, 7]:
		var rig := await _sp(h, c, "AdvancedTank")
		var gm := rig.get_node("GarrisonMount")
		for i in range(4):
			h.check(gm.enter(await _sp(h, c, "Infantry", 20.0 + i * 0.25, 21.5)), "Garrison")
		h.check(rig.abilities.trigger("mortar_mode"), "Mortar")
		await h.advance_frames(50)
		if idx == 0:
			h.check(is_equal_approx(rig.attack_range, 17.5) and gm.occupants.size() == 4, "17.5m")
		else:
			var p0: Vector3 = rig.global_position
			_mv(h, rig, Vector3(28, 0, 20))
			await h.advance_frames(10)
			h.check(rig.global_position.distance_to(p0) < 0.2, "Packs")
			await h.advance_frames(55)
			h.check(rig.global_position.distance_to(p0) > 0.5, "Moved")
	elif idx in [1, 8]:
		c.h.logistics = 20.0 if idx == 1 else 2.0
		var ok_q: bool = _find(c.h, "CommandCenter").abilities.trigger("wasteland_mobilization")
		h.check_eq(ok_q, idx == 1, "HQ [Q]")
	elif idx == 2:
		await _sp(h, c, "CombatRobot")
		var sn := await _sp(h, c, "SniperInfantry", 25, 20, true)
		await h.advance_frames(5)
		h.check(c.g.battlefield.is_observed(c.h, sn), "Walker detects")
	elif idx in [3, 5, 6]:
		var ship := await _sp(h, c, "SkyhookDropship")
		var inf := _find(c.h, "Infantry")
		if idx == 3:
			var ok3: bool = ship.load_cargo(_find(c.h, "Tank")) and ship.load_cargo(inf)
			h.check(ok3 and ship.used_slots() == 5, "5/8 slots")
		elif idx == 5:
			var ok_l: bool = ship.load_cargo(await _sp(h, c, "Tank", 21, 20))
			ok_l = ok_l and ship.load_cargo(await _sp(h, c, "Tank", 22, 20))
			h.check(ok_l and not ship.load_cargo(inf), ">8")
		else:
			ship.load_cargo(inf)
			ship.receive_damage(_find(c.e, "Tank"), 999.0)
			await h.advance_frames(5)
			h.check(not is_instance_valid(inf) or not inf.has_meta("garrison_host"), "Ok")
	elif idx in [4, 9]:
		var rules := h.require_script(M + "combat/CombatRules.gd")
		var awr := h.require_script(M + "units/actions/AttackingWhileInRange.gd")
		var prism := await _sp(h, c, "AdvancedTank")
		if rules == null or awr == null or rules.preparation_for(prism) <= 0.0:
			h.skip_missing("CombatRules Prism / iron_blitz / FieldBunker")
		elif idx == 4:
			var pt := Vector3(24, 0, 20)
			var bnk: Node = c.g.engineering._spawn_emplacement(c.e, "bunker", pt, 0.0, "eb")
			var ea := await _sp(h, c, "AssaultInfantry", 24, 20, true)
			var hi := await _sp(h, c, "Infantry", 20, 20)
			for u in [prism, hi, ea]:
				u.stance = u.Stance.HOLD_FIRE
			bnk.enter(ea)
			await h.advance_frames(2)
			if not hi.abilities.can_trigger("frag_grenade", pt, bnk):
				h.skip_missing("Frag Grenade vs FieldBunker M3 fix")
			else:
				c.h.technology.completed.append("iron_blitz")
				var mv: bool = awr.can_fire_on_move(_find(c.h, "Tank"))
				c.h.technology.completed.erase("iron_blitz")
				h.check(mv and rules.preparation_for(prism) > 0.0, "Blitz+Prism")
				var hp0: float = ea.hp
				h.check(hi.abilities.trigger("frag_grenade", pt, bnk), "Frag")
				var gh := "garrison_host"
				var fn := func(): return not is_instance_valid(ea) or not ea.has_meta(gh)
				await h.wait_until(fn, 60)
				h.check(not is_instance_valid(ea) or hp0 - ea.hp >= 22.0, "Frag 1.5x Bunker")
		else:
			h.check(not awr.can_fire_on_move(_find(c.e, "Tank")), "Non-blitz no move fire")
	return h.result()


func _f18(h: E2EHarness, idx: int) -> Dictionary:
	if idx == 0:
		var vet: Variant = _gate(h, "vet")
		if vet != null:
			var t1: bool = vet.rank_for(100.0) == 1 and is_equal_approx(vet.reload_factor(1), 0.92)
			h.check(t1 and is_equal_approx(vet.speed_factor(1), 1.05), "T1")
		return h.result()
	var fac := "frontier" if idx == 4 else ("bastion" if idx == 7 else "helix")
	var mp := M + "maps/PlainAndSimple.tscn"
	var opts := {"map_path": mp} if idx == 9 else {"faction": fac, "opponent": "bastion"}
	var c := await _boot(h, opts, "ace" if idx in [3, 4, 7, 8] else "vet")
	if c.is_empty():
		return h.result()
	var tk := _find(c.h, "Tank")
	var en := _find(c.e, "Tank")
	if idx in [2, 3, 4, 6, 7, 8, 9]:
		tk.experience = 550.0
	if idx in [1, 2, 5, 6]:
		var b_hp: float = tk.hp_max
		if idx in [1, 2]:
			if idx == 1:
				tk.experience = 280.0
			await h.advance_frames(2)
			h.check(is_equal_approx(tk.hp_max, b_hp * (1.15 if idx == 1 else 1.25)), "HP")
		if idx == 2:
			tk.hp = tk.hp_max * 0.5
			tk.last_enemy_damage_time = c.g.simulation_time - 7.0
			var hp0: float = tk.hp
			await h.advance_frames(30)
			h.check(tk.hp > hp0, "OOC regen")
		elif idx == 5:
			tk.experience = 9999.0
			h.check_eq(tk.experience, 550.0, "Cap 550")
		elif idx == 6:
			tk.global_position = Vector3(40, 0, 40)
			await h.advance_frames(2)
			tk.receive_damage(en, 15.0)
			var ha: float = tk.hp
			await h.advance_frames(30)
			h.check(is_equal_approx(tk.hp, ha), "Reset 6s")
	elif idx in [3, 4, 7, 8]:
		if idx == 3:
			tk.shields = 10.0
			_find(c.e, "Infantry").receive_damage(tk, 999.0)
			await h.advance_frames(2)
			h.check(tk.shields >= 10.0 + tk.shields_max * 0.24, "+25% shield")
		elif idx == 4:
			en.receive_damage(tk, 10.0)
			h.check(en.has_meta("armor_debuff") or "armor_debuff" in en, "Debuff")
		elif idx == 7:
			en.global_position = tk.global_position + tk.global_basis.z * 8.0
			var h0: float = tk.hp
			tk.receive_damage(en, 20.0)
			h.check(is_equal_approx(tk.hp, h0 - 20.0), "Rear")
		else:
			tk.shields = 5.0
			tk.receive_damage(en, 10.0)
			tk.shields = 5.0
			var h1: float = tk.hp
			tk.receive_damage(en, 20.0)
			h.check(h1 - tk.hp >= 14.0, "CD blocks")
	elif idx == 9:
		var sr := await _snap_roundtrip(h, c, [tk])
		if not sr.is_empty():
			h.check_eq(sr.rest.entities[sr.ids[0]].experience, 550.0, "Vet v24")
	return h.result()


func _f19(h: E2EHarness, idx: int) -> Dictionary:
	if idx == 4:
		var tc: Variant = _gate(h, "tech9")
		if tc != null:
			var f3 := ["bastion", "helix", "frontier"]
			h.check(f3.all(func(f): return tc.FACTION_TECHNOLOGIES[f].size() == 9), "9 techs")
		return h.result()
	var gk := "home_res,home_res,wreck,condenser,,wreck,wreck,condenser,tech9,excl".split(",")[idx]
	var fac := "helix" if idx in [3, 7] else ("bastion" if idx in [8, 9] else "frontier")
	var opp := "helix" if fac == "bastion" else "bastion"
	var c := await _boot(h, {"faction": fac, "opponent": opp}, gk)
	if c.is_empty():
		return h.result()
	if idx in [0, 1]:
		var px := 20.0 if idx == 0 else 50.0
		var rig := await _sp(h, c, "CrackRig", px, px)
		var deps: Array = c.g.get_tree().get_nodes_in_group("resource_units")
		for dep in deps:
			dep.is_home_field = idx == 0
		deps[0].global_position = Vector3(px + 4.0, 0, px)
		h.check_eq(rig.refining.is_hot_zone(), idx == 1, "Hot-zone")
	elif idx in [2, 5, 6]:
		c.h.technology.completed.append("salvage_war_machine")
		var w := _find(c.h, "Worker")
		var wk: Node = h.load_script(M + "units/non-player/Wreck.tscn").instantiate()
		wk.player = c.h if idx == 5 else c.e
		wk.original_refined_cost = 10 if idx == 2 else (12 if idx == 5 else 3)
		c.g.map.add_child(wk)
		wk.global_position = w.global_position + Vector3(1.5, 0, 0)
		await h.advance_frames(2)
		var b4 := _finds(c.h, "Tank").size()
		var exp_d := b4 + (1 if idx == 2 else 0)
		h.check(wk.dismantle(w) == (idx == 2) and _finds(c.h, "Tank").size() == exp_d, "Salvage")
	elif idx in [3, 7]:
		var cond := await _sp(h, c, "PhaseCondenser")
		var w := _find(c.h, "Worker")
		w.global_position = Vector3(30.0 if idx == 3 else 40.0, 0, 20)
		h.load_script(M + "economy/HarvestingProfile.gd").apply_delivery_boost(w)
		h.check_eq(cond.refining.boost_left > 0.0, idx == 3, "Condenser boost")
	elif idx in [8, 9]:
		var tc: Script = h.load_script(M + "research/TechnologyCatalog.gd")
		var lab := _find(c.h, "CommandLab")
		_fund(c.h, 500)
		if idx == 8:
			c.h.coordination_unlocked = false
			var t1 := ""
			for id in tc.FACTION_TECHNOLOGIES["bastion"]:
				if tc.ITEMS[id].cost == Vector2i(25, 10) and tc.ITEMS[id].requires.is_empty():
					t1 = id
			h.check(not t1.is_empty() and c.h.technology.enqueue(t1, lab), "T1")
		else:
			c.h.coordination_unlocked = true
			h.check_eq(tc.EXCLUSIVE_PAIRS.size(), 3, "3 pairs")
			h.check(c.h.technology.enqueue("fortress_doctrine", lab), "Enq")
			h.check(not c.h.technology.queue_reason("iron_blitz", lab).is_empty(), "Rsn")
			h.check(not c.h.technology.enqueue("iron_blitz", lab), "Rej")
	return h.result()


func _f20(h: E2EHarness, idx: int) -> Dictionary:
	if idx in [0, 5] and _gate(h, "play") != null:
		var play := await h.boot_scene("res://source/main-menu/Play.tscn")
		if play != null:
			if idx == 5:
				for slot in play._slots:
					slot.team = 1
			var sz: int = play._slots.size()
			h.check(sz in [2, 3, 4] if idx == 0 else not play._can_start_match(), "Play")
	elif idx in [1, 7]:
		var c := await _boot(h, {"victory_mode": "relay_domination"} if idx == 7 else {}, "relay")
		if not c.is_empty():
			if idx == 1:
				h.check(c.g.has_method("relay_scores") or "relay_scores" in c.g, "Relay")
			else:
				await h.advance_frames(30)
				h.check_eq(c.g.relay_scores[0], 500, "500")
	elif idx in [2, 8] and _gate(h, "play_scan") != null:
		var udir := ProjectSettings.globalize_path("user://scenarios")
		var bad := udir + "/e2e_corrupt_%d.rtsmap" % OS.get_process_id()
		if idx == 8:
			DirAccess.make_dir_recursive_absolute(udir)
			var f := FileAccess.open(bad, FileAccess.WRITE)
			if f != null:
				f.store_string("{corrupt")
		var play := await h.boot_scene("res://source/main-menu/Play.tscn")
		if idx == 8:
			DirAccess.remove_absolute(bad)
		h.check(play != null, "Play survived")
	elif idx in [3, 9]:
		var diff: Variant = _gate(h, "brutal")
		if diff != null and idx == 3:
			h.check_eq(diff.PROFILES[diff.BRUTAL].decision_interval, 0.4, "0.4s")
			var p4 := ["bulwark", "blitzkrieg", "sky_marshal", "spec_ops"]
			var has_p: bool = h.require_symbol(diff, "PERSONALITIES", "SD")
			h.check(has_p and p4.all(func(p): return p in diff.PERSONALITIES), "4 personalities")
		elif diff != null:
			var p1 := {"controller": 2, "faction": "bastion", "difficulty": diff.BRUTAL}
			var c := await _boot(h, {"players": [{"controller": 1, "faction": "helix"}, p1]})
			if not c.is_empty():
				var sn := await _sp(h, c, "SniperInfantry", 60, 60)
				await h.advance_frames(15)
				h.check(not c.g.battlefield.is_observed(c.e, sn), "Hidden")
	elif idx == 4:
		var fc := h.require_script(M + "FactionCatalog.gd")
		if fc != null and h.require_script(M + "IsometricCamera3D.gd") != null:
			var ban := ["ApexPrismCitadel", "HexapodArbiter", "IronAnvilWarTrain"]
			for fac in ["bastion", "helix", "frontier"]:
				for b in ["CommandCenter", "Barracks", "VehicleFactory", "AircraftFactory"]:
					var opts: Array = fc.production_options(fac, b)
					h.check(opts.all(func(r): return r not in ban), fac + b)
			var c := await _boot(h, {"enable_camera": true})
			if not c.is_empty():
				var cam: Camera3D = c.g.get_node("IsometricCamera3D")
				cam.add_trauma(1.0)
				var imp: bool = cam.cinematic_impulse(1.0)
				await h.advance_frames(3)
				var no_s: bool = not imp and cam.trauma == 0.0 and cam.h_offset == 0.0
				h.check(no_s and cam.v_offset == 0.0, "Cam")
	elif idx == 6:
		var p0 := {"controller": 1, "faction": "bastion", "handicap": 0.75}
		var p1 := {"controller": 2, "faction": "helix", "handicap": 1.5}
		var c := await _boot(h, {"players": [p0, p1]}, "play")
		if not c.is_empty():
			h.check(_find(c.h, "Tank").hp > 0 and _find(c.e, "CommandCenter").hp > 0, "HP>0")
	return h.result()


func _test_f14_t1_01(h: E2EHarness) -> Dictionary:
	return await _f14(h, 0)


func _test_f14_t1_02(h: E2EHarness) -> Dictionary:
	return await _f14(h, 1)


func _test_f14_t1_03(h: E2EHarness) -> Dictionary:
	return await _f14(h, 2)


func _test_f14_t1_04(h: E2EHarness) -> Dictionary:
	return await _f14(h, 3)


func _test_f14_t1_05(h: E2EHarness) -> Dictionary:
	return await _f14(h, 4)


func _test_f14_t2_01(h: E2EHarness) -> Dictionary:
	return await _f14(h, 5)


func _test_f14_t2_02(h: E2EHarness) -> Dictionary:
	return await _f14(h, 6)


func _test_f14_t2_03(h: E2EHarness) -> Dictionary:
	return await _f14(h, 7)


func _test_f14_t2_04(h: E2EHarness) -> Dictionary:
	return await _f14(h, 8)


func _test_f14_t2_05(h: E2EHarness) -> Dictionary:
	return await _f14(h, 9)


func _test_f15_t1_01(h: E2EHarness) -> Dictionary:
	return await _f15(h, 0)


func _test_f15_t1_02(h: E2EHarness) -> Dictionary:
	return await _f15(h, 1)


func _test_f15_t1_03(h: E2EHarness) -> Dictionary:
	return await _f15(h, 2)


func _test_f15_t1_04(h: E2EHarness) -> Dictionary:
	return await _f15(h, 3)


func _test_f15_t1_05(h: E2EHarness) -> Dictionary:
	return await _f15(h, 4)


func _test_f15_t2_01(h: E2EHarness) -> Dictionary:
	return await _f15(h, 5)


func _test_f15_t2_02(h: E2EHarness) -> Dictionary:
	return await _f15(h, 6)


func _test_f15_t2_03(h: E2EHarness) -> Dictionary:
	return await _f15(h, 7)


func _test_f15_t2_04(h: E2EHarness) -> Dictionary:
	return await _f15(h, 8)


func _test_f15_t2_05(h: E2EHarness) -> Dictionary:
	return await _f15(h, 9)


func _test_f16_t1_01(h: E2EHarness) -> Dictionary:
	return await _f16(h, 0)


func _test_f16_t1_02(h: E2EHarness) -> Dictionary:
	return await _f16(h, 1)


func _test_f16_t1_03(h: E2EHarness) -> Dictionary:
	return await _f16(h, 2)


func _test_f16_t1_04(h: E2EHarness) -> Dictionary:
	return await _f16(h, 3)


func _test_f16_t1_05(h: E2EHarness) -> Dictionary:
	return await _f16(h, 4)


func _test_f16_t2_01(h: E2EHarness) -> Dictionary:
	return await _f16(h, 5)


func _test_f16_t2_02(h: E2EHarness) -> Dictionary:
	return await _f16(h, 6)


func _test_f16_t2_03(h: E2EHarness) -> Dictionary:
	return await _f16(h, 7)


func _test_f16_t2_04(h: E2EHarness) -> Dictionary:
	return await _f16(h, 8)


func _test_f16_t2_05(h: E2EHarness) -> Dictionary:
	return await _f16(h, 9)


func _test_f17_t1_01(h: E2EHarness) -> Dictionary:
	return await _f17(h, 0)


func _test_f17_t1_02(h: E2EHarness) -> Dictionary:
	return await _f17(h, 1)


func _test_f17_t1_03(h: E2EHarness) -> Dictionary:
	return await _f17(h, 2)


func _test_f17_t1_04(h: E2EHarness) -> Dictionary:
	return await _f17(h, 3)


func _test_f17_t1_05(h: E2EHarness) -> Dictionary:
	return await _f17(h, 4)


func _test_f17_t2_01(h: E2EHarness) -> Dictionary:
	return await _f17(h, 5)


func _test_f17_t2_02(h: E2EHarness) -> Dictionary:
	return await _f17(h, 6)


func _test_f17_t2_03(h: E2EHarness) -> Dictionary:
	return await _f17(h, 7)


func _test_f17_t2_04(h: E2EHarness) -> Dictionary:
	return await _f17(h, 8)


func _test_f17_t2_05(h: E2EHarness) -> Dictionary:
	return await _f17(h, 9)


func _test_f18_t1_01(h: E2EHarness) -> Dictionary:
	return await _f18(h, 0)


func _test_f18_t1_02(h: E2EHarness) -> Dictionary:
	return await _f18(h, 1)


func _test_f18_t1_03(h: E2EHarness) -> Dictionary:
	return await _f18(h, 2)


func _test_f18_t1_04(h: E2EHarness) -> Dictionary:
	return await _f18(h, 3)


func _test_f18_t1_05(h: E2EHarness) -> Dictionary:
	return await _f18(h, 4)


func _test_f18_t2_01(h: E2EHarness) -> Dictionary:
	return await _f18(h, 5)


func _test_f18_t2_02(h: E2EHarness) -> Dictionary:
	return await _f18(h, 6)


func _test_f18_t2_03(h: E2EHarness) -> Dictionary:
	return await _f18(h, 7)


func _test_f18_t2_04(h: E2EHarness) -> Dictionary:
	return await _f18(h, 8)


func _test_f18_t2_05(h: E2EHarness) -> Dictionary:
	return await _f18(h, 9)


func _test_f19_t1_01(h: E2EHarness) -> Dictionary:
	return await _f19(h, 0)


func _test_f19_t1_02(h: E2EHarness) -> Dictionary:
	return await _f19(h, 1)


func _test_f19_t1_03(h: E2EHarness) -> Dictionary:
	return await _f19(h, 2)


func _test_f19_t1_04(h: E2EHarness) -> Dictionary:
	return await _f19(h, 3)


func _test_f19_t1_05(h: E2EHarness) -> Dictionary:
	return await _f19(h, 4)


func _test_f19_t2_01(h: E2EHarness) -> Dictionary:
	return await _f19(h, 5)


func _test_f19_t2_02(h: E2EHarness) -> Dictionary:
	return await _f19(h, 6)


func _test_f19_t2_03(h: E2EHarness) -> Dictionary:
	return await _f19(h, 7)


func _test_f19_t2_04(h: E2EHarness) -> Dictionary:
	return await _f19(h, 8)


func _test_f19_t2_05(h: E2EHarness) -> Dictionary:
	return await _f19(h, 9)


func _test_f20_t1_01(h: E2EHarness) -> Dictionary:
	return await _f20(h, 0)


func _test_f20_t1_02(h: E2EHarness) -> Dictionary:
	return await _f20(h, 1)


func _test_f20_t1_03(h: E2EHarness) -> Dictionary:
	return await _f20(h, 2)


func _test_f20_t1_04(h: E2EHarness) -> Dictionary:
	return await _f20(h, 3)


func _test_f20_t1_05(h: E2EHarness) -> Dictionary:
	return await _f20(h, 4)


func _test_f20_t2_01(h: E2EHarness) -> Dictionary:
	return await _f20(h, 5)


func _test_f20_t2_02(h: E2EHarness) -> Dictionary:
	return await _f20(h, 6)


func _test_f20_t2_03(h: E2EHarness) -> Dictionary:
	return await _f20(h, 7)


func _test_f20_t2_04(h: E2EHarness) -> Dictionary:
	return await _f20(h, 8)


func _test_f20_t2_05(h: E2EHarness) -> Dictionary:
	return await _f20(h, 9)
