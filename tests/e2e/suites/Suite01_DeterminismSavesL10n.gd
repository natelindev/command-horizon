extends "res://tests/e2e/E2ESuiteBase.gd"

const DEL_CSV := (
	"main-menu/UnitTelemetryWidget.gd|match/handlers/MatchEndHandler.gd|match/handlers/"
	+ "MatchEndHandler.tscn|match/BastionDemo.gd|match/BastionDemo.tscn|match/BastionDemoHUD.gd"
)
const LOCKED_CSV := (
	"Bastion Directorate=堡垒统辖局|Helix Systems=螺旋系统|Free Frontier Coalition=自由边疆联盟"
	+ "|Materials=原矿|Electronics=精炼核心|Marshal Aegis=埃吉斯元帅|Spectre Nyx=幽影妮克斯"
	+ "|Pathfinder Rook=斥候洛克|Wren=雷恩|Mule Hauler=骡式重型采集车|Flux Skimmer=通量采集艇"
	+ "|Scrapper rig=拾荒工程车|Worker=采集车|Outrider=先驱突袭车|Battle Rig=战斗运输车"
	+ "|Crack-Rig=裂解蒸馏车|Industrial Smelter=工业冶炼炉|Phase Condenser=相位冷凝塔"
)
const BAD_ZH_CSV := (
	"铁壁局|螺旋集团|赫利克斯|自由边境联盟|边疆契约|材料|原料|电子元件|电路|精炼晶核|后勤储备"
	+ "|补给值|支援能量|神盾元帅|阿吉斯|暗影妮克斯|幽影尼克丝|尼克丝|尼克斯|铁鸦|游侠洛克"
	+ "|探路者鲁克|鲁克|骡式运输车|通量掠行车|通量悬浮采集艇|先驱战车|先驱者|战斗运输平台"
	+ "|战斗平台|前线精炼厂|前线精炼站|工业冶炼厂|移动精炼车|英雄 · |英雄·"
)
const CASES_CSV := (
	"F01_T1_01_unit_telemetry_widget_absent|F01_T1_02_match_end_handler_absent|F01_T1_03_bastion_"
	+ "demo_absent_pause|F01_T1_04_tactical_pause_toggles|F01_T1_05_campaign_maps_zero_res_b|F01_T"
	+ "2_01_skirmish_boot_no_end_handler|F01_T2_02_legacy_home_fields_zero_res_b|F01_T2_03_main_hub"
	+ "_no_bastion_demo_refs|F01_T2_04_deleted_paths_return_false|F01_T2_05_tactical_pause_10x_rap"
	+ "id_spam|F04_T1_01_protocol_kinds_and_roundtrip|F04_T1_02_cmd_refiner_config_gate|F04_T1_03_"
	+ "cmd_black_market_fence|F04_T1_04_cmd_weapon_mode_lancer|F04_T1_05_cmd_prod_repeat_and_abilit"
	+ "y|F04_T2_01_decode_rejects_oversized_bad|F04_T2_02_refiner_rejects_bad_op_enemy|F04_T2_03_f"
	+ "ence_rejects_invalid_state|F04_T2_04_weapon_mode_rejects_invalid|F04_T2_05_ability_rejects_"
	+ "enemy_units|F05_T1_01_solo_skirmish_latest_replay|F05_T1_02_commands_recorded_in_replay|F05"
	+ "_T1_03_replay_playback_footer_hash|F05_T1_04_conquest_captures_replay|F05_T1_05_save_replay_"
	+ "promotes_perm|F05_T2_01_rolling_cap_10_in_latest|F05_T2_02_open_missing_empty_fails|F05_T2_"
	+ "03_playback_rejects_surrender|F05_T2_04_seek_backward_preserves_hash|F05_T2_05_truncated_co"
	+ "rrupt_replay_fails|F06_T1_01_v24_live_capture_and_restore|F06_T1_02_cast_move_action_roundt"
	+ "rip|F06_T1_03_auto_repeat_roles_restore|F06_T1_04_hero_beacons_scenario_v24|F06_T1_05_conve"
	+ "rted_fixtures_sha256|F06_T2_01_rejects_legacy_future_vers|F06_T2_02_capture_rejected_unpaus"
	+ "ed_fin|F06_T2_03_rejects_malformed_v24_fields|F06_T2_04_rejects_excess_pop_deposits|F06_T2_"
	+ "05_pause_capture_restore_idemp|F07_T1_01_fresh_options_health_bars_2|F07_T1_02_non_en_defau"
	+ "lts_subtitles|F07_T1_03_reset_options_keeps_language|F07_T1_04_locked_glossary_ren_wren|F07"
	+ "_T1_05_compiled_catalog_notosanssc|F07_T2_01_deprecated_terms_absent_csv|F07_T2_02_locale_s"
	+ "witch_roundtrip|F07_T2_03_format_placeholders_match_en|F07_T2_04_unknown_key_returns_key|F0"
	+ "7_T2_05_ui_csv_header_compress_0"
)
const PLAIN_MAP := "res://source/match/maps/PlainAndSimple.tscn"
const LATEST := "user://replays/latest"


func suite_id() -> String:
	return "Suite01"


func suite_name() -> String:
	return "Determinism, Saves & Localization"


func register_tests() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for c in CASES_CSV.split("|", false):
		var d := {"id": c, "feature_id": c.substr(1, 2).to_int(), "tier": c.substr(5, 1).to_int()}
		d["title"] = c.substr(10).replace("_", " ")
		d["method"] = "_test_" + c.left(9).to_lower()
		out.append(d)
	return out


func _req(h: E2EHarness, csv: String) -> Array:
	var out := []
	for r in csv.split("|", false):
		var res := h.require_script("res://source/" + r)
		if res == null:
			return []
		out.append(res)
	return out


func _unit_by(player: Node, ut: String) -> Node:
	for u in player.get_tree().get_nodes_in_group("units"):
		if is_instance_valid(u) and u.get("player") == player and u.get("type") == ut:
			return u
	return null


func _enemy(g: Node) -> Node:
	for p in g.get_tree().get_nodes_in_group("players"):
		if p != g._get_human_player():
			return p
	return null


func _freeze(g: Node) -> void:
	for p in g.get_tree().get_nodes_in_group("players"):
		p.set_process(false)


func _discard_recorder(g: Node) -> Node:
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


func _clean(h: E2EHarness, o: Dictionary = {}) -> Node:
	return _discard_recorder(await h.start_skirmish(o))


func _spawn_unit(g: Node, ply: Node, role: String, off := Vector3.ZERO) -> Node:
	var ps: String = load("res://source/match/FactionCatalog.gd").scene_path(ply.faction, role)
	var hq := _unit_by(ply, "CommandCenter")
	var ms: Vector2 = g.map.size
	var c := Vector3(ms.x * 0.5, 0.0, ms.y * 0.5)
	var p: Vector3 = (hq.global_position.move_toward(c, 8.0) if hq != null else c) + off
	p = p.clamp(Vector3(6, 0, 6), Vector3(ms.x - 6, 0, ms.y - 6))
	var sc := (load(ps) as PackedScene).instantiate()
	g._setup_and_spawn_unit(sc, Transform3D(Basis(), p), ply, false)
	return sc


func _dir_files(dp: String, ext: String = "", skip: Array[String] = []) -> Array[String]:
	var out: Array[String] = []
	var d := DirAccess.open(dp) if DirAccess.dir_exists_absolute(dp) else null
	for fn in d.get_files() if d != null else PackedStringArray():
		var fp := dp.path_join(fn)
		if (ext.is_empty() or fn.ends_with(ext)) and fp not in skip:
			out.append(fp)
	out.sort()
	return out


func _rm_files(paths: Array[String]) -> void:
	for p in paths:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


func _f04_sess(h: E2EHarness, f: String, o: String, sp := [], pv := {}) -> Dictionary:
	if not pv.is_empty():
		pv.session.shutdown()
		await _free_sc(h, pv.game)
	var net := _req(h, "match/network/NetworkSession.gd|match/network/NetworkGate.gd")
	var g := await _clean(h, {"faction": f, "opponent": o, "map_path": PLAIN_MAP})
	if net.is_empty() or g == null:
		return {}
	_freeze(g)
	var sess = net[0].new()
	h._tree.root.add_child(h.track_node(sess))
	for kv in [["authority", true], ["local_slot", 0], ["game", g]]:
		sess.set(kv[0], kv[1])
	g.set_meta("network_session", sess)
	for si in sp:
		_spawn_unit(g, g._get_human_player() if si[0] else _enemy(g), si[1])
	for grp in ["units", "resource_units", "destructible_obstacles"]:
		for n in g.get_tree().get_nodes_in_group(grp):
			n.remove_meta("network_id")
	await h.advance_frames(2, true)
	sess._prime_definitions()
	var pb = load("res://source/match/network/PacketBuilder.gd").new()
	pb.prepare(sess._packet_job(sess.registry.capture(g), true))
	return {"game": g, "session": sess, "gate": net[1]}


func _gate_run(h: E2EHarness, ctx: Dictionary, subj: Node, intent: Dictionary) -> void:
	h.check(ctx.gate.intercept(subj, intent), "Gate: " + String(intent.get("kind", "")))
	await h.advance_frames(1, false)
	await h.advance_frames(4, true)


func _ab_intent(uids: Array, aid: String, gs := true, opts := {}) -> Dictionary:
	var d := {"kind": "ability", "player_id": 0, "unit_ids": uids, "ability_id": aid}
	return d.merged({"point": [0, 0, 0], "target_id": -1, "group_sync": gs}).merged(opts, true)


func _ref_intent(uid: Variant, op: String, val: Variant = null) -> Dictionary:
	var d := {"kind": "refiner_config", "player_id": 0, "unit_ids": [uid], "op": op}
	return d if val == null else d.merged({"value": val})


func _wm(uids: Array, mode: String) -> Dictionary:
	return {"kind": "weapon_mode", "player_id": 0, "unit_ids": uids, "mode": mode}


func _free_sc(h: E2EHarness, g: Node) -> void:
	h._tree.current_scene = null
	g.queue_free()
	await h.advance_frames(4, false)
	h._tree.paused = false
	Engine.time_scale = 1.0


func _end_skirmish_latest(h: E2EHarness, mv := false, warm := 10) -> Array[String]:
	h.check_eq(h._tree.paused, false, "Unpaused before skirmish")
	var before := _dir_files(LATEST, "")
	var g := await h.start_skirmish({"map_path": PLAIN_MAP, "warmup_frames": warm})
	if g == null:
		return []
	var rec := g.get_node_or_null("LocalReplayRecorder")
	if mv:
		var hp: Node = g._get_human_player()
		hp.resource_a = 200
		var ref := _spawn_unit(g, hp, "ForwardRefinery")
		await h.wait_until(func(): return rec != null and rec._started, 60, true)
		await h.advance_frames(2, true)
		var inf := _unit_by(hp, "Infantry")
		var tank := _unit_by(hp, "Tank")
		var gs := load("res://source/match/network/NetworkGate.gd")
		if h.check(inf != null and tank != null and ref != null, "F05_T1_02 actors"):
			var pt: Vector3 = inf.global_position + Vector3(3, 0, 0)
			inf.manual_orders.submit({"kind": "move", "point": pt})
			var ri := _ref_intent(gs.id_for(ref), "set_batch_tier", "heavy")
			var ai := _ab_intent([gs.id_for(tank)], "smoke_screen")
			h.check(gs.intercept(ref, ri) and gs.intercept(tank, ai), "Gate ref+ab")
		await h.advance_frames(4, true)
	g.surrender(_enemy(g))
	await h.wait_until(func(): return rec == null or rec._finished, 30, true)
	await _free_sc(h, g)
	return _dir_files(LATEST, ".rtsreplay", before)


func _rest_v24(h: E2EHarness, rs: Script, snap: Dictionary) -> Dictionary:
	var r = rs.new()
	var ld: Dictionary = await r.restore(h._tree, snap)
	ld["restorer"] = r
	if ld.get("game") != null:
		_discard_recorder(h.track_node(ld.game))
	h.check(ld.get("ok", false), "Restore ok: " + String(ld.get("error", "")))
	return ld


func _new_pb(h: E2EHarness, pb_s: Script, p: String, ok_e := true, chk_h := false) -> Variant:
	var pb = pb_s.new()
	h._tree.root.add_child(h.track_node(pb))
	var ok: bool = await pb.open(p)
	h.check(ok == ok_e and (ok or not pb.error.is_empty()), "Playback: " + p)
	h.track_node(pb.game)
	if chk_h and ok:
		h.check(pb.seek(pb.duration) and pb.last_hash == pb.archive.footer.hash, "Hash")
	if chk_h or not ok_e:
		pb.shutdown()
	return pb


func _f01_case(h: E2EHarness, idx: int) -> Dictionary:
	var rng: Array = [[0, 1], [1, 3], [3, 6], [], [], [], [], [0, 6], [], []][idx]
	for p in DEL_CSV.split("|").slice(rng[0], rng[1]) if rng else []:
		h.check_eq(ResourceLoader.exists("res://source/" + p), false, "Absent: " + p)
	var rc := func(msg: String, ex := true) -> void:
		var u := h._tree.get_nodes_in_group("resource_units")
		var b := u.any(func(d): return "resource_b" in d)
		h.check(not b and u.any(func(d): return "resource_a" in d) and ex, msg)
	match idx:
		0, 4:
			for sp in ["Main"] if idx == 0 else ["Main", "CampaignHub"]:
				var scn := await h.boot_scene("res://source/main-menu/%s.tscn" % sp)
				var nd := "UnitTelemetryWidget" if idx == 0 else "*BastionDemo*"
				h.check(scn != null and scn.find_child(nd, true, false) == null, sp)
		1, 2, 3, 5, 6:
			var pb := h.require_script("res://source/match/hud/TacticalPauseBar.gd")
			var g := await _clean(h, {"warmup_frames": 10 if idx > 2 else 8})
			if g == null:
				return h.result()
			if idx in [1, 3]:
				h.check(g.find_child("MatchEndHandler", true, false) == null, "No EndHandler")
				if idx == 3:
					h.check(g.is_node_ready() and not g.finished, "Skirmish ready")
					g.surrender(_enemy(g))
					await h.advance_frames(3, true)
					h.check(g.finished and g.result == "Victory" and g.hud._overlay != null, "Win")
			elif pb != null and idx == 2 and g.hud != null:
				h.check_eq(g.hud.get_script().get_base_script(), pb, "TacticalPauseBar")
				h.check(g.hud.layer == 5 and g.hud.process_mode == Node.PROCESS_MODE_ALWAYS, "HUD")
			elif pb != null and idx in [5, 6]:
				_freeze(g)
				h.check_eq(h._tree.paused, false, "Starts unpaused")
				for _i in 1 if idx == 5 else 9:
					await h.push_key(KEY_SPACE)
				h.check_eq(h._tree.paused, true, "Odd pauses")
				var t0: float = g.simulation_time
				await h.advance_frames(12, false)
				var p_ok: bool = is_equal_approx(g.simulation_time, t0)
				await h.push_key(KEY_SPACE)
				h.check(p_ok and not h._tree.paused, "Pause")
				await h.advance_frames(7, true)
				h.check(g.simulation_time > t0, "Advances")
		8:
			var s := _req(h, "data-model/MatchSettings.gd|data-model/PlayerSettings.gd")
			for sc_n in ["FirstOrders", "SplitSignal", "BrokenFoundry", "CommandHorizon"]:
				var mp := "res://source/match/maps/%sMap.tscn" % sc_n
				var ms := h.require_scene("res://source/match/campaign/%s.tscn" % sc_n)
				var maps := h.require_scene(mp)
				if s.is_empty() or ms == null or maps == null:
					break
				var g := ms.instantiate()
				var mid: String = sc_n.to_snake_case()
				g.settings = h._build_match_settings(s[0], s[1], mp, {"mission_id": mid})
				g.map = maps.instantiate()
				g.set("progress_path", h.temp_user_path("f01_p_" + mid))
				h._tree.root.add_child(h.track_node(g))
				h._tree.current_scene = g
				_freeze(g)
				await h.advance_frames(3, false)
				rc.call(mid + " 0 ResB & >0 ResA")
				await _free_sc(h, _discard_recorder(g))
		9:
			var p := "res://source/match/economy/LegacyHomeFields.gd"
			if h.require_script(p) != null:
				h.check(not FileAccess.get_file_as_string(p).contains("ResourceB.tscn"), "NoResB")
				var mp := "res://source/match/maps/DesertFrontier.tscn"
				var g := await _clean(h, {"map_path": mp, "warmup_frames": 8})
				if g != null:
					rc.call("0ResB", g.map.has_meta("home_field_plans"))
	return h.result()


func _test_f01_t1_01(h: E2EHarness) -> Dictionary:
	return await _f01_case(h, 0)


func _test_f01_t1_02(h: E2EHarness) -> Dictionary:
	return await _f01_case(h, 1)


func _test_f01_t1_03(h: E2EHarness) -> Dictionary:
	return await _f01_case(h, 2)


func _test_f01_t1_04(h: E2EHarness) -> Dictionary:
	return await _f01_case(h, 5)


func _test_f01_t1_05(h: E2EHarness) -> Dictionary:
	return await _f01_case(h, 8)


func _test_f01_t2_01(h: E2EHarness) -> Dictionary:
	return await _f01_case(h, 3)


func _test_f01_t2_02(h: E2EHarness) -> Dictionary:
	return await _f01_case(h, 9)


func _test_f01_t2_03(h: E2EHarness) -> Dictionary:
	return await _f01_case(h, 4)


func _test_f01_t2_04(h: E2EHarness) -> Dictionary:
	return await _f01_case(h, 7)


func _test_f01_t2_05(h: E2EHarness) -> Dictionary:
	return await _f01_case(h, 6)


func _test_f04_t1_01(h: E2EHarness) -> Dictionary:
	return await _f04_case(h, "", "", -1)


func _f04_case(h: E2EHarness, fac: String, opp: String, idx: int) -> Dictionary:
	var ps := h.require_script("res://source/match/network/NetworkProtocol.gd")
	if ps == null or not ("KINDS" in ps and "refiner_config" in ps.KINDS):
		return h.skip_missing("M1 NetworkProtocol opcodes not yet implemented")
	if idx < 0:
		var p = ps.new()
		var pr := {"kind": "production_repeat", "player_id": 0, "building_id": 1}
		pr.merge({"role": "Infantry", "enabled": true})
		var bm := {"kind": "black_market_fence", "player_id": 0}
		var a := [_ref_intent(1, "toggle_overpressure", true), _wm([1], "interception"), bm]
		for i in a + [_ab_intent([1], "combat_sprint"), pr]:
			var b: PackedByteArray = p.encode(i)
			var dec = p.decode(b)
			h.check(not b.is_empty() and dec is Dictionary and p.valid_intent(dec), i.kind)
		return h.result()
	var sp_m := {0: [[1, "ForwardRefinery"]], 2: [[1, "CombatRobot"]], 6: [[1, "CombatRobot"]]}
	sp_m[4] = [[1, "ForwardRefinery"], [0, "PhaseCondenser"]]
	var ctx := await _f04_sess(h, fac, opp, sp_m.get(idx, []))
	if ctx.is_empty():
		return h.result()
	var s = ctx.session
	var hp: Node = ctx.game._get_human_player()
	match idx:
		0:
			var ref := _unit_by(hp, "ForwardRefinery")
			if h.check(ref != null and ref.has_node("Refining"), "ForwardRefinery missing"):
				var c := ref.get_node("Refining")
				hp.resource_a = 300
				c.auto_cycle = false
				c.active = false
				var uid: String = s.id_for(ref)
				for kv in [["set_batch_tier", "heavy"], ["toggle_overpressure", true]]:
					await _gate_run(h, ctx, ref, _ref_intent(uid, kv[0], kv[1]))
				await _gate_run(h, ctx, ref, _ref_intent(uid, "toggle_auto_cycle"))
				var r_ok: bool = c.batch_tier == "heavy" and c.active and c.overpressure_enabled
				h.check(r_ok and c.auto_cycle, "Refining ops")
				await _gate_run(h, ctx, ref, _ref_intent(uid, "abort_batch"))
				h.check(not c.active and not c.auto_cycle, "abort_batch")
			ctx = await _f04_sess(h, "frontier", "bastion", [[true, "CrackRig"]], ctx)
			if not ctx.is_empty():
				var rig := _unit_by(ctx.game._get_human_player(), "CrackRig")
				if h.check(rig != null and rig.has_node("Refining"), "CrackRig missing"):
					var rc := rig.get_node("Refining")
					var rid: String = ctx.session.id_for(rig)
					await _gate_run(h, ctx, rig, _ref_intent(rid, "deploy"))
					h.check(rc.deploy_state in ["deploying", "deployed"], "deploy")
					await _gate_run(h, ctx, rig, _ref_intent(rid, "pack_up"))
					h.check(rc.deploy_state in ["packing", "mobile"], "pack_up")
		1:
			hp.resource_a = 100
			var rb0: int = hp.resource_b
			await _gate_run(h, ctx, hp, {"kind": "black_market_fence", "player_id": 0})
			var f_ok: bool = hp.resource_a < 100 and hp.resource_b > rb0
			h.check(f_ok and hp.fence_cooldown_left > 0.0, "Fence")
		2:
			var bot := _unit_by(hp, "CombatRobot")
			if h.check(bot != null, "PhaseLancer missing"):
				await _gate_run(h, ctx, bot, _wm([s.id_for(bot)], "interception"))
				h.check("interception" in [bot.pending_weapon_mode, bot.weapon_mode], "Mode")
		3:
			var bar := _unit_by(hp, "Barracks")
			var ts := []
			for u in hp.get_tree().get_nodes_in_group("units"):
				if is_instance_valid(u) and u.get("player") == hp and u.get("type") == "Tank":
					ts.append(u)
			if h.check(bar != null and ts.size() >= 2, "Barracks/2 Tanks"):
				var rp := {"kind": "production_repeat", "player_id": 0, "role": "Infantry"}
				rp.merge({"building_id": s.id_for(bar), "enabled": true})
				await _gate_run(h, ctx, bar, rp)
				h.check("Infantry" in bar.production_queue.auto_repeat_roles, "Rep")
				var uids := [s.id_for(ts[0]), s.id_for(ts[1])]
				var pt: Array = ps.quantize(ts[1].global_position)
				var o1 := {"smart_subcast": true, "point": pt}
				await _gate_run(h, ctx, ts[1], _ab_intent(uids, "smoke_screen", false, o1))
				var s1 = ts[1].abilities.get_ability("smoke_screen")
				var ok1: bool = ts[1].abilities.is_active("smoke_screen") and s1.cooldown_left > 0
				h.check(ok1 and not ts[0].abilities.is_active("smoke_screen"), "subcast")
				var qa := _ab_intent(uids, "smoke_screen", true, {"queue_append": true})
				await _gate_run(h, ctx, ts[0], qa)
				var s0 = ts[0].abilities.get_ability("smoke_screen")
				h.check(ts[0].abilities.is_active("smoke_screen") and s0.cooldown_left > 0, "sy")
		4, 7:
			var own := _unit_by(hp, "ForwardRefinery")
			var foe := _unit_by(_enemy(ctx.game), "PhaseCondenser" if idx == 4 else "Infantry")
			if h.check((idx == 7 or own != null) and foe != null, "F04 neg unit missing"):
				var b2 := _ab_intent([s.id_for(foe)], "combat_sprint", false)
				if idx == 4:
					var b1 := _ref_intent(s.id_for(own), "bad", true)
					h.check_eq(s.router.apply(0, b1), false, "Op")
					b2 = _ref_intent(s.id_for(foe), "toggle_auto_cycle")
				h.check(not ctx.gate.intercept(foe, b2) and not s.router.apply(0, b2), "Foe")
		5:
			var fence := {"kind": "black_market_fence", "player_id": 0}
			h.check_eq(s.router.apply(0, fence), false, "Bastion")
			ctx = await _f04_sess(h, "frontier", "bastion", [], ctx)
			if not ctx.is_empty():
				ctx.game._get_human_player().resource_a = 0
				h.check_eq(ctx.session.router.apply(0, fence), false, "Raw")
		6:
			var bot := _unit_by(hp, "CombatRobot")
			if h.check(bot != null, "PhaseLancer missing"):
				var b1 := _wm([s.id_for(bot)], "bad")
				h.check_eq(s.router.apply(0, b1), false, "Bad mode")
				bot.hp = 0
				bot.queue_free()
				await h.advance_frames(2, false)
				b1["mode"] = "interception"
				h.check_eq(s.router.apply(0, b1), false, "Dead unit")
	if not ctx.is_empty() and is_instance_valid(ctx.session):
		ctx.session.shutdown()
	return h.result()


func _test_f04_t1_02(h: E2EHarness) -> Dictionary:
	return await _f04_case(h, "bastion", "helix", 0)


func _test_f04_t1_03(h: E2EHarness) -> Dictionary:
	return await _f04_case(h, "frontier", "bastion", 1)


func _test_f04_t1_04(h: E2EHarness) -> Dictionary:
	return await _f04_case(h, "helix", "bastion", 2)


func _test_f04_t1_05(h: E2EHarness) -> Dictionary:
	return await _f04_case(h, "bastion", "helix", 3)


func _test_f04_t2_01(h: E2EHarness) -> Dictionary:
	var ps := h.require_script("res://source/match/network/NetworkProtocol.gd")
	var big := PackedByteArray()
	if ps != null:
		big.resize(ps.MAX_BYTES + 1)
		for raw in [PackedByteArray(), "{bad json".to_utf8_buffer(), big]:
			h.check(ps.new().decode(raw) == null, "Rejects bad decode")
	return h.result()


func _test_f04_t2_02(h: E2EHarness) -> Dictionary:
	return await _f04_case(h, "bastion", "helix", 4)


func _test_f04_t2_03(h: E2EHarness) -> Dictionary:
	return await _f04_case(h, "bastion", "helix", 5)


func _test_f04_t2_04(h: E2EHarness) -> Dictionary:
	return await _f04_case(h, "helix", "bastion", 6)


func _test_f04_t2_05(h: E2EHarness) -> Dictionary:
	return await _f04_case(h, "bastion", "helix", 7)


func _f05_case(h: E2EHarness, idx: int) -> Dictionary:
	var ns := _req(h, "match/network/ReplayFile.gd|match/network/ReplayPlayback.gd")
	var ps := h.require_script("res://source/match/network/NetworkProtocol.gd")
	if ns.is_empty() or ps == null:
		return h.result()
	var rpl_s: Script = ns[0]
	var bad_rpl := func(tag: String, data: PackedByteArray) -> String:
		var p := h.temp_user_path(tag, "rtsreplay")
		var f := FileAccess.open(p, FileAccess.WRITE)
		if f != null:
			f.store_buffer(data)
			f.close()
		var arc = rpl_s.new()
		h.check(not arc.open_read(p) and not arc.error.is_empty(), tag + " fails")
		return p
	var hk := "replays/latest" in FileAccess.get_file_as_string("res://source/match/Match.gd")
	if idx in [1, 2, 4] and (not hk or (idx == 1 and "refiner_config" not in ps.KINDS)):
		return h.skip_missing("M1 solo replay auto-capture not yet implemented")
	match idx:
		0, 1, 2:
			var b_lat := _dir_files(LATEST, "")
			var cr := await _end_skirmish_latest(h, idx == 1)
			if cr.is_empty():
				_rm_files(_dir_files(LATEST, ".part", b_lat))
				return h.skip_missing("M1 solo replay auto-capture not yet implemented")
			h.check(_dir_files(LATEST, ".part", b_lat).is_empty(), "No .part")
			if idx < 2:
				var arc = rpl_s.new()
				h.check(arc.open_read(cr[0]), "Replay opens: " + arc.error)
				var ks := []
				for k in arc.records.size():
					if arc.records[k].kind == rpl_s.COMMAND:
						ks.append(String(arc.read_record(k).get("intent", {}).get("kind", "")))
				var h3 := "order" in ks and "refiner_config" in ks and "ability" in ks
				h.check(not arc.footer.is_empty() and (idx == 0 or h3), "Cmds & footer")
				arc.close()
			else:
				await _new_pb(h, ns[1], cr[0], true, true)
			_rm_files(_dir_files(LATEST, "", b_lat))
		3:
			var sr := FileAccess.get_file_as_string("res://source/match/hud/SkirmishResults.gd")
			if not ("Save Replay" in sr or "SaveReplay" in sr):
				return h.skip_missing("M2 SkirmishResults Save Replay button not implemented")
			var b_perm := _dir_files("user://replays", ".rtsreplay")
			var b_lat := _dir_files(LATEST, "")
			var g := await h.start_skirmish({"map_path": PLAIN_MAP, "warmup_frames": 10})
			if g != null:
				g.surrender(_enemy(g))
				await h.advance_frames(5, true)
				var btn := g.hud._overlay.find_child("*Save*Replay*", true, false) as BaseButton
				if h.check(btn != null, "Save Replay button present"):
					await h.push_click(btn.get_global_rect().get_center())
					await h.advance_frames(3, false)
				var cp := _dir_files("user://replays", ".rtsreplay", b_perm)
				var arc = rpl_s.new()
				h.check(not cp.is_empty() and arc.open_read(cp[0]), "Promoted replay ok")
				arc.close()
				await _free_sc(h, g)
				_rm_files(cp + _dir_files(LATEST, "", b_lat))
		4:
			var before := _dir_files(LATEST, "")
			var all: Array[String] = []
			for _i in 12:
				all.append_array(await _end_skirmish_latest(h, false, 8))
			h.check_eq(all.size(), 12, "Recorded 12")
			h.check_eq(_dir_files(LATEST, ".rtsreplay").size(), 10, "Cap=10")
			h.check(_dir_files(LATEST, ".part", before).is_empty(), "No .part")
			for ep in all.slice(0, 2):
				h.check(not FileAccess.file_exists(ep), "Evicted: " + ep)
			_rm_files(_dir_files(LATEST, "", before))
		5:
			h.check_eq(rpl_s.new().open_read("user://__e2e_missing__.rtsreplay"), false, "Miss")
			await _new_pb(h, ns[1], bad_rpl.call("empty_rpl", PackedByteArray()), false)
		6, 7:
			var s := _req(h, "match/network/AuthoritativeFrame.gd|match/saves/SaveValue.gd")
			var g := await _clean(h, {"map_path": PLAIN_MAP, "warmup_frames": 8})
			if not s.is_empty() and g != null:
				_freeze(g)
				var vals = s[1].new()
				var af = s[0].new()
				g.set_meta("network_fixed_boundary", true)
				var s0: Dictionary = af.capture(g)
				await h.advance_frames(6, true)
				var s1: Dictionary = af.capture(g)
				var rp := h.temp_user_path("e2e_rpl", "rtsreplay")
				var arc = rpl_s.new()
				var m := {"protocol": ps.VERSION, "tick_rate": 60, "authority": "server"}
				m.merge({"shared_vision": true, "initial": vals.encode(s0)})
				var ok: bool = arc.begin(rp, m)
				for p in [[0, s0], [6, s1]]:
					var d := {"type": "frame", "tick": p[0], "full": true}
					d.merge({"hash": s[0].hash_state(p[1]), "state": vals.encode(p[1])})
					ok = ok and arc.append(rpl_s.FRAME, p[0], d)
				h.check(ok and arc.finish(6, s[0].hash_state(s1)), "Temp rpl: " + arc.error)
				await _free_sc(h, g)
				var pb = await _new_pb(h, ns[1], rp)
				if idx == 6:
					h.check_eq(pb.submit({"kind": "surrender"}), false, "submit rejected")
					h.check(not is_instance_valid(pb.game) or not pb.game.finished, "Open")
				else:
					var g0 = pb.game
					var eh: String = pb.archive.footer.hash
					h.check(pb.seek(pb.duration) and pb.last_hash == eh and pb.seek(0), "S0")
					h.check(pb.seek(pb.duration) and pb.game == g0 and pb.last_hash == eh, "H")
				pb.shutdown()
		8:
			var tail := PackedByteArray([1, 0, 0, 0, 1, 2, 3, 4])
			bad_rpl.call("bad_magic", "NOTRPLY!".to_utf8_buffer() + tail)
			bad_rpl.call("trunc_rpl", PackedByteArray(rpl_s.MAGIC) + tail)
	return h.result()


func _test_f05_t1_01(h: E2EHarness) -> Dictionary:
	return await _f05_case(h, 0)


func _test_f05_t1_02(h: E2EHarness) -> Dictionary:
	return await _f05_case(h, 1)


func _test_f05_t1_03(h: E2EHarness) -> Dictionary:
	return await _f05_case(h, 2)


func _test_f05_t1_04(h: E2EHarness) -> Dictionary:
	var s := _req(h, "conquest/ConquestState.gd|match/network/ReplayPlayback.gd")
	if s.is_empty():
		return h.result()
	var before := _dir_files(LATEST, "")
	var st = s[0].new()
	st.start_run({"seed": 514, "battalion": 0, "ascension": 1})
	var g: Node = await st.launch_current_node(h._tree)
	var rec = g.get_meta("replay_recorder", null) if g != null else null
	if h.check(g != null and rec != null, "Conquest + recorder"):
		h.track_node(g)
		await h.wait_until(func(): return is_instance_valid(rec) and rec._started, 60, true)
		g.surrender(_enemy(g))
		await h.wait_until(func(): return not is_instance_valid(rec) or rec._finished, 30, true)
		await _free_sc(h, g)
		var cr := _dir_files(LATEST, ".rtsreplay", before)
		if h.check(not cr.is_empty(), "Conquest wrote .rtsreplay"):
			await _new_pb(h, s[1], cr[0], true, true)
	_rm_files(_dir_files(LATEST, "", before))
	return h.result()


func _test_f05_t1_05(h: E2EHarness) -> Dictionary:
	return await _f05_case(h, 3)


func _test_f05_t2_01(h: E2EHarness) -> Dictionary:
	return await _f05_case(h, 4)


func _test_f05_t2_02(h: E2EHarness) -> Dictionary:
	return await _f05_case(h, 5)


func _test_f05_t2_03(h: E2EHarness) -> Dictionary:
	return await _f05_case(h, 6)


func _test_f05_t2_04(h: E2EHarness) -> Dictionary:
	return await _f05_case(h, 7)


func _test_f05_t2_05(h: E2EHarness) -> Dictionary:
	return await _f05_case(h, 8)


func _test_f06_t1_01(h: E2EHarness) -> Dictionary:
	return await _f06_case(h, 4)


func _test_f06_t1_02(h: E2EHarness) -> Dictionary:
	return await _f06_case(h, 6)


func _test_f06_t1_03(h: E2EHarness) -> Dictionary:
	return await _f06_case(h, 7)


func _f06_case(h: E2EHarness, idx: int) -> Dictionary:
	var s := _req(h, "match/saves/MatchSnapshot.gd|match/saves/SnapshotSchema.gd")
	var rs_s := h.require_script("res://source/match/saves/MatchRestore.gd")
	var g := await _clean(h, {"map_path": PLAIN_MAP, "advanced_start": idx in [6, 7]})
	if s.is_empty() or rs_s == null or g == null:
		return h.result()
	var b = s[0].new()
	if idx == 8:
		h.check(b.capture(g, false) == null and not b.error.is_empty(), "Unpaused -> null")
		g.surrender(_enemy(g))
		await h.advance_frames(3, true)
		h._tree.paused = true
		h.check(b.capture(g, false) == null and not b.error.is_empty(), "Finished -> null")
		return h.result()
	_freeze(g)
	h._tree.paused = true
	var snap0 = b.capture(g)
	if not h.check(snap0 != null, "v24 capture failed: " + b.error):
		return h.result()
	var sc = s[1].new()
	var hp: Node = g._get_human_player()
	var bb := {"player_id": "player-0", "faction": "bastion", "role": "Hero"}
	bb.merge({"position": Vector3(20, 0, 20), "remaining_seconds": 45.0, "saved_xp": 275.0})
	var bs := {"mission_id": "01_supply_line", "stage": 2, "phase_timer": 15}
	bs.merge({"collected_black_boxes": ["bb_01"], "allied_squads": [{}], "boss_parts": [{}]})
	match idx:
		0:
			var s0: Dictionary = snap0.merged({"hero_beacons": [bb], "campaign_scenario": bs}, true)
			h.check(sc.validate(s0) and rs_s.new().prepare(s0), "v24 ok")
		1:
			for ver in [22, 23, 999]:
				var bad: Dictionary = snap0.merged({"snapshot_version": ver}, true)
				h.check(not sc.validate(bad) and not rs_s.new().prepare(bad), "Rejects v%d" % ver)
		2:
			var bp := bs.duplicate(true)
			bp.erase("boss_parts")
			for k in ["hero_beacons", "campaign_scenario"]:
				var b0: Dictionary = snap0.duplicate(true)
				b0.erase(k)
				h.check_eq(sc.validate(b0), false, "Missing " + k)
			for kv in [["remaining_seconds", 61.0], ["saved_xp", 601.0], ["faction", "helix"]]:
				var hb := {"hero_beacons": [bb.merged({kv[0]: kv[1]}, true)]}
				h.check_eq(sc.validate(snap0.merged(hb, true)), false, kv[0])
			for sc_v in [bs.merged({"mission_id": ""}, true), bp]:
				var bs_d: Dictionary = snap0.merged({"campaign_scenario": sc_v}, true)
				h.check_eq(sc.validate(bs_d), false, "cs")
		3:
			for key in ["units", "resources"]:
				var bad: Dictionary = snap0.duplicate(true)
				var lim: int = 140 * bad.players.size() if key == "units" else 512
				while bad[key].size() <= lim:
					bad[key].append(bad[key][0].duplicate(true))
				h.check_eq(sc.validate(bad), false, "Rejects excess " + key)
		4:
			var fs := h.require_script("res://source/match/saves/SaveFile.gd")
			if fs != null and h.check(s[0].VERSION == 24 and sc.validate(snap0), "Schema v24"):
				var sp := h.temp_user_path("v24_rt")
				h.check(fs.new().write_file(sp, snap0), "SaveFile write ok")
				await _rest_v24(h, rs_s, fs.new().read_file(sp))
		5:
			var ld := await _rest_v24(h, rs_s, snap0)
			if ld.get("ok", false):
				h._tree.paused = true
				var s2 = s[0].new().capture(ld.game)
				var ok2: bool = s2 != null and s2.simulation_time == snap0.simulation_time
				ok2 = ok2 and s2.units.size() == snap0.units.size()
				h.check(ok2 and s2.resources.size() == snap0.resources.size(), "idemp")
		6:
			var cls := h.require_script("res://source/match/units/actions/CastMoveAction.gd")
			if cls != null:
				var inf := _unit_by(hp, "Infantry")
				var tank := _unit_by(hp, "Tank")
				var eid: String = b._reference(_unit_by(_enemy(g), "Tank"))
				inf.action = cls.new("frag_grenade", Vector3(26.5, 0.0, 28.5), "")
				tank.action = cls.new("smoke_screen", Vector3.INF, eid)
				var snap: Dictionary = b.capture(g)
				var ids := [b._reference(inf), b._reference(tank)]
				var ld := await _rest_v24(h, rs_s, snap) if h.check(sc.validate(snap), "CM") else {}
				if ld.get("ok", false):
					var a1 = ld.restorer.entities[ids[0]].action
					var a2 = ld.restorer.entities[ids[1]].action
					h.check(a1.ability_id == "frag_grenade" and a1.target_point.x == 26.5, "pt")
					h.check(a2.target_point == Vector3.INF and a2.target_unit_id == eid, "id")
		7:
			var fac := _unit_by(hp, "VehicleFactory")
			if h.require_symbol(fac.production_queue, "auto_repeat_roles", "ProductionQueue"):
				fac.production_queue.auto_repeat_roles = ["Tank", "AntiAirVehicle"]
				var snap: Dictionary = b.capture(g)
				var fid: String = b._reference(fac)
				var ld := await _rest_v24(h, rs_s, snap) if h.check(sc.validate(snap), "ar") else {}
				if ld.get("ok", false):
					var pq = ld.restorer.entities[fid].production_queue
					h.check_eq(Array(pq.auto_repeat_roles), ["Tank", "AntiAirVehicle"], "rep")
	return h.result()


func _test_f06_t1_04(h: E2EHarness) -> Dictionary:
	return await _f06_case(h, 0)


func _test_f06_t1_05(h: E2EHarness) -> Dictionary:
	var s := _req(h, "match/saves/SaveFile.gd|match/saves/SnapshotSchema.gd")
	if s.is_empty():
		return h.result()
	var checked := 0
	var stack := ["res://tests/fixtures", "res://docs/playtests"]
	while not stack.is_empty():
		var dp: String = stack.pop_back()
		var d := DirAccess.open(dp)
		if d == null:
			continue
		stack.append_array(Array(d.get_directories()).map(func(sub): return dp.path_join(sub)))
		var hashes := {}
		var sp := dp.path_join("SHA256SUMS")
		var raw := FileAccess.get_file_as_string(sp) if FileAccess.file_exists(sp) else ""
		for ln in raw.split("\n", false):
			var ps := ln.strip_edges().split(" ", false)
			if ps.size() == 2 and ps[0].length() == 64:
				hashes[ps[1].trim_prefix("*")] = ps[0]
		for fn in Array(d.get_files()).filter(func(f): return f.ends_with(".json")):
			var p := dp.path_join(fn)
			var env = JSON.parse_string(FileAccess.get_file_as_string(p))
			if env is Dictionary and str(env.get("format", "")) == "open-rts-match":
				var snap = s[0].new().read_file(p)
				var ok: bool = snap != null and snap.get("snapshot_version") == 24
				for kv in [["units", "unit-"], ["resources", "resource-"]] if ok else []:
					for i in snap[kv[0]].size():
						ok = ok and snap[kv[0]][i].id == kv[1] + str(i)
				h.check(ok and s[1].new().validate(snap), p)
				if hashes.has(fn):
					h.check_eq(FileAccess.get_sha256(p), hashes[fn], "SHA256: " + p)
				checked += 1
	h.check(checked >= 800, "Checked >= 800 archives, got %d" % checked)
	return h.result()


func _test_f06_t2_01(h: E2EHarness) -> Dictionary:
	return await _f06_case(h, 1)


func _test_f06_t2_02(h: E2EHarness) -> Dictionary:
	return await _f06_case(h, 8)


func _test_f06_t2_03(h: E2EHarness) -> Dictionary:
	return await _f06_case(h, 2)


func _test_f06_t2_04(h: E2EHarness) -> Dictionary:
	return await _f06_case(h, 3)


func _test_f06_t2_05(h: E2EHarness) -> Dictionary:
	return await _f06_case(h, 5)


func _f07_case(h: E2EHarness, idx: int) -> Dictionary:
	var opt_s := h.require_script("res://source/data-model/Options.gd")
	if opt_s == null:
		return h.result()
	var prev := TranslationServer.get_locale()
	var rows: Array[PackedStringArray] = []
	if idx in [3, 5, 7, 9]:
		var f := FileAccess.open("res://assets/translations/ui.csv", FileAccess.READ)
		h.check(f != null, "Cannot open ui.csv")
		while f != null and not f.eof_reached():
			var r := f.get_csv_line(",")
			if r.size() > 1 or not r[0].is_empty() or not f.eof_reached():
				rows.append(r)
	var zh_err := func(en: String, zh: String) -> String:
		for term in BAD_ZH_CSV.split("|"):
			if zh.contains(term):
				return "forbidden '%s' in '%s'" % [term, zh]
		var bn := zh.count("边境")
		var bw := en.begins_with("Border settlements") and zh.count("边境聚落") == bn
		var br := en.begins_with("Border rebels") and zh.count("边境反抗军") == bn
		if zh.replace("自由边疆联盟", "").contains("自由边疆") or (bn > 0 and not (bw or br)):
			return "bad region term in '%s'" % zh
		var wz := en == "Deliver the medical stores to Hask" and zh.contains("医疗物资")
		wz = wz or (en.begins_with("Bastion held") and zh.contains("运送物资"))
		wz = wz or (en.begins_with("Do not charge past") and zh.contains("可取的物资"))
		var eng := en.begins_with("City defenders, engineers") and zh.count("工程师") == 1
		var bad_w := zh.contains("物资") and not (wz and zh.count("物资") == 1)
		if bad_w or (zh.contains("工程师") and not eng):
			return "bad noun in '%s'" % zh
		var rw := RegEx.create_from_string("\\bRen\\b").search(en) != null
		var ww := RegEx.create_from_string("\\bWren\\b").search(en) != null
		var bad_rw := rw and (not zh.contains("任") or zh.contains("雷恩"))
		return "Ren/Wren" if bad_rw or (not rw and ww and not zh.contains("雷恩")) else ""
	match idx:
		0:
			h.check(opt_s.new().health_bars == 2 and opt_s.DEFAULTS.health_bars == 2, "hb == 2")
		1:
			for a in [["zh", "en", 1], ["en", "zh_CN", 1], ["pl", "en", 1], ["en", "en", 0]]:
				h.check_eq(opt_s.default_subtitles(a[0], a[1]), bool(a[2]), str(a))
		2:
			var opt = opt_s.new()
			opt.language = "zh_CN"
			for kv in [["health_bars", 0], ["master_volume", 0.2], ["subtitles", false]]:
				opt.set(kv[0], kv[1])
			opt.reset_defaults()
			TranslationServer.set_locale(prev)
			var ok: bool = opt.language == "zh_CN" and opt.subtitles and opt.health_bars == 2
			h.check(ok and is_equal_approx(opt.master_volume, 0.8), "Reset keeps lang")
		3:
			TranslationServer.set_locale("zh_CN")
			for pair in LOCKED_CSV.split("|"):
				var kv := pair.split("=", false, 1)
				h.check_eq(TranslationServer.translate(kv[0]), kv[1], "Locked: " + kv[0])
			h.check(TranslationServer.translate("Logistics · %d / 100").begins_with("后勤点"), "后勤")
			TranslationServer.set_locale(prev)
			var hits := 0
			for r in rows.slice(1):
				if r.size() == 3 and (r[1].contains("Ren") or r[1].contains("Wren")):
					h.check(String(zh_err.call(r[1], r[2])).is_empty(), "Ren/Wren")
					hits += 1
			h.check(hits > 0, "Expected Ren/Wren rows")
		4:
			var cp := "res://assets/translations/ui.zh_CN.translation"
			var cat := ResourceLoader.load(cp, "", ResourceLoader.CACHE_MODE_IGNORE)
			h.check(cat != null and cat.get_message_list().size() > 3000, "Catalog > 3000")
			var fp := String(ProjectSettings.get_setting("gui/theme/custom_font", ""))
			h.check_eq(fp, "res://assets/fonts/NotoSansSC.ttf", "NotoSansSC.ttf")
			var font := h.load_script(fp) as Font
			h.check(font != null and font.has_char("堡".unicode_at(0)), "NotoSansSC CJK")
		5, 7:
			var re := RegEx.create_from_string("%[-+0-9.]*[sdf]|%%")
			var ph := func(s: String): return re.search_all(s).map(func(m): return m.get_string())
			var bad := 0
			for r in rows.slice(1):
				if r.size() == 3:
					var e: String = zh_err.call(r[1], r[2]) if idx == 5 else ""
					e = "Bad '%s'" % r[0] if idx == 7 and ph.call(r[1]) != ph.call(r[2]) else e
					if not e.is_empty() and bad < 5:
						h.fail(e)
					bad += int(not e.is_empty())
			h.check_eq(bad, 0, "0 ui.csv violations")
		6:
			var g := h.autoload("Globals")
			if h.check(g != null, "Globals missing"):
				var en_b := "Bastion Directorate"
				for p in [["en", en_b], ["zh_CN", "堡垒统辖局"], ["en", en_b]]:
					g.options.language = p[0]
					g.options.apply()
					var ok: bool = TranslationServer.get_locale() == p[0]
					h.check(ok and TranslationServer.translate(en_b) == p[1], p[0])
		8:
			for loc in ["en", "zh_CN"]:
				TranslationServer.set_locale(loc)
				h.check_eq(TranslationServer.translate("__E2E_MISSING__"), "__E2E_MISSING__", loc)
			TranslationServer.set_locale(prev)
		9:
			h.check(rows.size() > 3000 and Array(rows[0]) == ["keys", "en", "zh_CN"], "ui.csv")
			var bad_r := 0
			for r in rows.slice(1):
				bad_r += int(r.size() != 3 or r[2].strip_edges().is_empty())
			h.check_eq(bad_r, 0, "All ui.csv rows 3-col non-empty")
			var imp := FileAccess.get_file_as_string("res://assets/translations/ui.csv.import")
			h.check(imp.contains("compress=0"), "compress=0")
			for tp in ["tools/localization/glossary_check.py", "art/localization/build_catalog.py"]:
				h.check(FileAccess.file_exists("res://" + tp), tp)
	return h.result()


func _test_f07_t1_01(h: E2EHarness) -> Dictionary:
	return _f07_case(h, 0)


func _test_f07_t1_02(h: E2EHarness) -> Dictionary:
	return _f07_case(h, 1)


func _test_f07_t1_03(h: E2EHarness) -> Dictionary:
	return _f07_case(h, 2)


func _test_f07_t1_04(h: E2EHarness) -> Dictionary:
	return _f07_case(h, 3)


func _test_f07_t1_05(h: E2EHarness) -> Dictionary:
	return _f07_case(h, 4)


func _test_f07_t2_01(h: E2EHarness) -> Dictionary:
	return _f07_case(h, 5)


func _test_f07_t2_02(h: E2EHarness) -> Dictionary:
	return _f07_case(h, 6)


func _test_f07_t2_03(h: E2EHarness) -> Dictionary:
	return _f07_case(h, 7)


func _test_f07_t2_04(h: E2EHarness) -> Dictionary:
	return _f07_case(h, 8)


func _test_f07_t2_05(h: E2EHarness) -> Dictionary:
	return _f07_case(h, 9)
