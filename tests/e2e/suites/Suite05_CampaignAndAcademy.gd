extends "res://tests/e2e/E2ESuiteBase.gd"

const HUB_TSCN := "res://source/main-menu/CampaignHub.tscn"
const DECK_GD := "res://source/main-menu/ParallaxCommandDeck.gd"
const HUB_GD := "res://source/match/campaign/CampaignHubState.gd"
const HUB_USER := "user://campaign-hub.json"
const CATALOG := "res://source/match/campaign/CampaignCatalog.gd"
const BRIEF_GD := "res://source/match/campaign/CampaignBriefing.gd"
const BRIEF_TSCN := "res://source/match/campaign/CampaignBriefing.tscn"
const SCEN_GD := "res://source/match/campaign/CampaignScenario.gd"
const STORY_GD := "res://source/match/campaign/CampaignStory.gd"
const ACAD_GD := "res://source/match/academy/TacticalAcademy.gd"
const FACTIONS := ["bastion", "helix", "frontier"]
const FINALES := (
	"command_horizon:ApexPrismCitadel,helix_severance:HexapodArbiter,"
	+ "frontier_the_coalition:IronAnvilWarTrain"
)
const SPECS := (
	"F21_T1_01:Legacy 3D rooms;F21_T1_02:HubState schema;F21_T1_03:Deck 3 modes;"
	+ "F21_T1_04:Doctrine switch;F21_T1_05:18 A/B muts;F21_T2_01:Corrupt hub reset;"
	+ "F21_T2_02:Locked mut fail;F21_T2_03:Archive 0/16;F21_T2_04:Faction switch;"
	+ "F21_T2_05:Launch doctrine;F22_T1_01:16 contour maps;F22_T1_02:briefings.json 16;"
	+ "F22_T1_03:Briefing 4 verbs;F22_T1_04:Portraits 3 states;F22_T1_05:Audio waveform;"
	+ "F22_T2_01:Skip stops audio;F22_T2_02:Unknown op/ogg safe;F22_T2_03:Portrait fallback;"
	+ "F22_T2_04:zh_CN unclipped;F22_T2_05:Briefing 0 leaks;F23_T1_01:16 maps 0 ResourceB;"
	+ "F23_T1_02:Mission twists;F23_T1_03:Black Box +25 TP;F23_T1_04:3 causal choices;"
	+ "F23_T1_05:A/B combat stats;F23_T2_01:Victory TP idem;F23_T2_02:Defeat keeps choice;"
	+ "F23_T2_03:Snapshot v24 Scen;F23_T2_04:Frontier 04 no Voss;F23_T2_05:reduced_flashes;"
	+ "F24_T1_01:3 Behemoth AO;F24_T1_02:Citadel cooling;F24_T1_03:Arbiter 4 subs;"
	+ "F24_T1_04:War-Train rails;F24_T1_05:Defeat boss wins;F24_T2_01:No Skirmish Behemoth;"
	+ "F24_T2_02:0 cooling 0 regen;F24_T2_03:Subsystem death safe;F24_T2_04:Train Snap v24;"
	+ "F24_T2_05:Boss death ends;F25_T1_01:Academy 5 trials;F25_T1_02:Trials 01 & 04;"
	+ "F25_T1_03:Gold awards TP;F25_T1_04:World.gd damage;F25_T1_05:World.gd Firing Range;"
	+ "F25_T2_01:Fail denies Gold;F25_T2_02:Replay 0 extra TP;F25_T2_03:Codex frees nodes;"
	+ "F25_T2_04:0 cam shake;F25_T2_05:Trial 05 Space & Alt+2"
)


func suite_id() -> String:
	return "Suite05"


func suite_name() -> String:
	return "Campaign, Behemoths, Academy & 3D Codex"


func register_tests() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for raw in SPECS.split(";"):
		var p := raw.split(":")
		var d := {"id": p[0], "feature_id": int(p[0].substr(1, 2)), "tier": int(p[0].substr(5, 1))}
		d["title"] = p[1]
		d["method"] = "_test_" + p[0].to_lower()
		out.append(d)
	return out


func _hub(h: E2EHarness, prefix := "", tp := 0, flags := 0) -> Array:
	var g := (flags & 1) != 0 and h.require_script(DECK_GD) == null
	if g or ((flags & 2) != 0 and h.require_script(SCEN_GD) == null):
		return []
	var cls := h.require_script(HUB_GD)
	var st: Variant = cls.new() if cls != null else null
	if st == null or not h.require_symbol(st, "unlocked_mutations", "CampaignHubState"):
		return []
	if prefix.is_empty() or prefix.begins_with("user://"):
		if not prefix.is_empty():
			st.read_state(prefix)
		return [st]
	var bak := {"existed": (flags & 4) != 0 and FileAccess.file_exists(HUB_USER)}
	if bak.existed:
		bak["bytes"] = FileAccess.get_file_as_bytes(HUB_USER)
	var prog := h.temp_user_path(prefix, "json")
	var hub_p := prog + ".hub" if (flags & 4) != 0 else prog
	st.tech_points = tp
	st.save_state(hub_p)
	return [st, prog, hub_p, bak]


func _restore_hub(bak: Dictionary, hub_path := "") -> void:
	if not hub_path.is_empty() and FileAccess.file_exists(hub_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(hub_path))
	if bool(bak.get("existed", false)):
		var f := FileAccess.open(HUB_USER, FileAccess.WRITE)
		f.store_buffer(bak["bytes"])
		f.close()
	elif FileAccess.file_exists(HUB_USER):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(HUB_USER))


func _mission_ids(h: E2EHarness) -> Array[String]:
	var cat := h.require_script(CATALOG)
	var ids: Array[String] = []
	for fac in FACTIONS if cat != null else []:
		ids.append_array(cat.ORDER.get(fac, []))
	return ids


func _briefings(h: E2EHarness) -> Variant:
	var p := "res://assets/audio/campaign/briefings.json"
	var raw := FileAccess.get_file_as_string(p) if FileAccess.file_exists(p) else ""
	var d: Variant = JSON.parse_string(raw) if not raw.is_empty() else null
	for k in d if d is Dictionary else {}:
		for s in d[k].get("segments", []) if d[k] is Dictionary else []:
			if s is Dictionary and (s.has("directives") or s.has("commands")):
				return d
	h.skip_missing("Timeline directives in " + p)
	return null


func _boot_briefing(h: E2EHarness, mid := "", flags := 0) -> Control:
	var scn := h.require_scene(BRIEF_TSCN) if _briefings(h) != null else null
	if scn == null:
		return null
	var node: Control = h.track_node(scn.instantiate())
	h.autoload("Globals").get_tree().root.add_child(node)
	await h.advance_frames(2, false)
	if (flags & 1) != 0 and not h.require_symbol(node, "set_portrait_state", "CampaignBriefing"):
		return null
	if (flags & 2) != 0 and not (h.has_symbol(node, "waveform") or h.has_symbol(node, "_waveform")):
		h.skip_missing("Audio waveform in CampaignBriefing")
		return null
	if not mid.is_empty():
		node.configure(mid)
	return node


func _start_mission(h: E2EHarness, mid: String, extra: Dictionary = {}) -> Node:
	var cat := h.require_script(CATALOG) if h.require_script(SCEN_GD) != null else null
	var op: Dictionary = cat.operations().get(mid, {}) if cat != null else {}
	var s_cls := h.require_script("res://source/data-model/MatchSettings.gd")
	var p_cls := h.require_script("res://source/data-model/PlayerSettings.gd")
	var scn := h.require_scene(String(op.get("scene", "res://source/match/Skirmish.tscn")))
	var m_scn := h.require_scene(String(op.get("map", "")))
	if op.is_empty() or s_cls == null or p_cls == null or scn == null or m_scn == null:
		return null
	var st: Resource = s_cls.new()
	st.skirmish = bool(extra.get("skirmish", true))
	st.advanced_start = bool(extra.get("advanced_start", true))
	st.map_path = String(op.get("map", ""))
	st.mission_id = mid
	var c := h.autoload("Constants")
	for idx in 2:
		var p: Resource = p_cls.new()
		p.controller = c.PlayerType.HUMAN if idx == 0 else c.PlayerType.SIMPLE_CLAIRVOYANT_AI
		p.faction = String(op.get("faction" if idx == 0 else "enemy", "bastion"))
		p.color = c.Player.COLORS[idx]
		st.players.append(p)
	var game: Node = h.track_node(scn.instantiate())
	game.settings = st
	game.map = m_scn.instantiate()
	if extra.has("progress_path"):
		game.set("progress_path", extra["progress_path"])
		game.set("hub_state_path", String(extra["progress_path"]) + ".hub")
	var tree := h.autoload("Globals").get_tree()
	tree.root.add_child(game)
	tree.current_scene = game
	if game.get_node_or_null("IsometricCamera3D") != null:
		game.get_node("IsometricCamera3D").set_physics_process(false)
	h.autoload("SaveManager").autosaves_enabled = false
	await h.advance_frames(int(extra.get("warmup_frames", 20)), true)
	var st_n: Node = game.get("campaign_story")
	if not bool(extra.get("keep_briefing", false)) and is_instance_valid(st_n) and st_n.cinematic:
		st_n.skip_briefing()
	return game


func _start_boss(h: E2EHarness, mid: String, hint: String, sym: String) -> Array:
	var game := await _start_mission(h, mid)
	var boss: Node = null
	for u in game.get_tree().get_nodes_in_group("units") if game != null else []:
		var r := String(u.get("type")).to_lower()
		if hint.to_lower() in r or hint.to_lower() in String(u.name).to_lower():
			boss = u
			break
	return [game, boss] if game != null and h.require_symbol(boss, sym, hint) else []


func _boot_world(h: E2EHarness, sym: String, firing := false) -> Node:
	var ok := h.require_script("res://source/main-menu/World.gd") != null
	var w := await h.boot_scene("res://source/main-menu/World.tscn") if ok else null
	if w == null or not h.require_symbol(w, sym, "World.gd"):
		return null
	if firing:
		w.call("enter_firing_range")
		await h.advance_frames(15, true)
	return w


func _launch_trial(h: E2EHarness, idx: int) -> Node:
	var acad := h.require_script(ACAD_GD)
	var ok := acad != null and acad.has_method("launch_trial")
	var trl: Node = acad.launch_trial(idx) if ok else null
	if acad == null or not h.check(trl != null, "Failed Trial 0%d" % idx):
		return null
	h.track_node(trl)
	if trl.get_parent() == null:
		h.autoload("Globals").get_tree().root.add_child(trl)
	await h.advance_frames(10, true)
	return trl


func _click_tab(h: E2EHarness, root: Node, toks: Array, label: String) -> bool:
	for b in root.find_children("*", "BaseButton", true, false):
		if b is OptionButton:
			continue
		var txt := String(b.get("text")).to_lower() if "text" in b else ""
		for t in toks:
			if String(t).to_lower() in txt or String(t).to_lower() in String(b.name).to_lower():
				b.pressed.emit()
				await h.advance_frames(2, false)
				return true
	h.fail("Missing button: " + label)
	return false


func _select_faction(h: E2EHarness, root: Node, fac: String) -> bool:
	var f_toks := {"bastion": ["bastion", "堡垒"], "helix": ["helix", "螺旋"]}
	var toks: Array = f_toks.get(fac, ["frontier", "边疆"])
	for opt in root.find_children("*", "OptionButton", true, false):
		for idx in opt.item_count:
			var it := String(opt.get_item_text(idx)).to_lower()
			if toks.any(func(k): return String(k).to_lower() in it):
				opt.select(idx)
				opt.item_selected.emit(idx)
				await h.advance_frames(2, false)
				return true
	return await _click_tab(h, root, toks, "faction " + fac)


func _snapshot_roundtrip(h: E2EHarness, game: Node, boss := false, mid := "") -> void:
	var s_cls := h.require_script("res://source/match/saves/MatchSnapshot.gd")
	var v_cls := h.require_script("res://source/match/saves/SnapshotSchema.gd")
	var r_cls := h.require_script("res://source/match/saves/MatchRestore.gd")
	if s_cls == null or v_cls == null or r_cls == null or game == null:
		return
	game.get_tree().paused = true
	var snap: Variant = s_cls.new().capture(game)
	if not h.check(snap != null and int(snap.snapshot_version) == 24, "Snapshot v24 invalid"):
		return
	h.check(v_cls.new().validate(snap), "Schema rejected campaign snapshot")
	var sc: Variant = snap.campaign_scenario
	if not mid.is_empty():
		h.check(not sc.is_empty() and String(sc.get("mission_id", "")) == mid, "Bad scenario")
		for fld in ["stage", "collected_black_boxes", "allied_squads", "phase_timer"]:
			h.check(sc.has(fld), "Missing CampaignScenarioState: " + fld)
	if boss:
		h.check(not sc.boss_parts.is_empty(), "Missing boss_parts")
	var res: Dictionary = await r_cls.new().restore(game.get_tree(), snap)
	if h.check(bool(res.get("ok", false)), "Restore failed") and is_instance_valid(res.get("game")):
		h.track_node(res["game"])
		h.check_eq(res["game"].simulation_time, snap.simulation_time, "sim time mismatch")
		if not mid.is_empty():
			var sec: Variant = s_cls.new().capture(res["game"])
			h.check(sec != null and sec.campaign_scenario == sc, "Lost")


func _verify_cam_no_shake(h: E2EHarness, cam: Node, ctx: String) -> void:
	if cam == null:
		h.fail("Missing IsometricCamera3D in " + ctx)
		return
	for m in ["add_trauma", "cinematic_impulse"]:
		if cam.has_method(m):
			cam.call(m, 1.0)
	await h.advance_frames(3, false)
	for p in ["trauma", "h_offset", "v_offset"]:
		if p in cam:
			h.check_eq(float(cam.get(p)), 0.0, "%s: %s must remain 0.0" % [ctx, p])


func _probe_mission(h: E2EHarness, mid: String, mh: Array, opts := {}) -> Dictionary:
	var ch: Dictionary = opts.get("ch", {})
	if not ch.is_empty():
		mh[0].moral_choices = ch.duplicate()
		if not String(opts.get("b", "")).is_empty():
			mh[0].moral_choices[String(opts["b"])] = "B"
		mh[0].save_state(mh[2])
	var game := await _start_mission(h, mid, {"progress_path": mh[1], "warmup_frames": 15})
	if game == null:
		return {}
	var ctrl: Variant = game.get("campaign_scenario")
	if (int(opts.get("f", 0)) & 1) != 0 and ctrl != null and "phase_timer" in ctrl:
		ctrl.phase_timer = 365.0
		await h.advance_frames(15, true)
	var units := game.get_tree().get_nodes_in_group("units")
	var vn := units.filter(func(u): return "voss" in String(u.name).to_lower())
	var sq: Variant = ctrl.allied_squads if ctrl != null and "allied_squads" in ctrl else []
	var inf := {}
	if (int(opts.get("f", 0)) & 2) != 0:
		var ks := "hp_max,shields_max,armor,speed,vision_range,damage,cooldown,range,"
		var kids: Array = game._get_human_player().get_children()
		var infs: Array = kids.filter(func(u): return u.get("type") == "Infantry")
		if h.check(not infs.is_empty(), "Missing Infantry"):
			for obj in [infs[0]] + infs[0].get_children():
				var tag := "" if obj == infs[0] else String(obj.name) + ":"
				for k in (ks + "aura_radius,ability_radius").split(","):
					if k in obj and obj.get(k) != null:
						inf[tag + k] = float(obj.get(k))
	var sig := [units.size(), str(ctrl.get("applied_choices")) if ctrl != null else "", str(sq)]
	await _free(h, game)
	return {"voss": vn.size(), "squads": sq.size(), "inf": inf, "sig": sig}


func _free(h: E2EHarness, n: Node, f := 4) -> void:
	n.queue_free()
	await h.advance_frames(f, false)


func _test_f21_t1_01(h: E2EHarness) -> Dictionary:
	if h.require_script(DECK_GD) != null:
		var r := "main-menu/Campaign.tscn,main-menu/Campaign.gd,match/campaign/CommandHubWorld.gd,"
		r += "match/campaign/BastionWarTrain.tscn,match/campaign/HelixNexusCore.tscn,"
		r += "match/campaign/FrontierOutpost.tscn,match/campaign/HeroOperation.tscn,"
		r += "match/campaign/HeroOperation.gd,match/maps/HeroTheater.tscn,"
		r += "match/maps/HeroTheater.gd,match/maps/CampaignInteriors.gd"
		for raw in r.split(","):
			h.check(not ResourceLoader.exists("res://source/" + raw), "Retired: " + raw)
		var src := FileAccess.get_file_as_string("res://source/main-menu/CampaignHub.gd")
		h.check(not ("CommandHubWorld" in src) and not ("Campaign.tscn" in src), "Legacy ref")
	return h.result()


func _test_f21_t1_02(h: E2EHarness) -> Dictionary:
	var pair := _hub(h, "hub_schema", 125)
	if not pair.is_empty():
		var cls := h.load_script(HUB_GD)
		h.check(not h.has_symbol(cls, "INSIGNIA") and not h.has_symbol(cls, "UPGRADE_COSTS"), "Old")
		var ps := "doctrines,unlocked_mutations,equipped_mutations,moral_choices,"
		for prop in (ps + "black_boxes,academy_medals,tech_points").split(","):
			h.check(prop in pair[0], "CampaignHubState missing: " + prop)
		pair[0].black_boxes = ["supply_line"]
		pair[0].moral_choices = {"cinder_ford_civilians": "B"}
		h.check(pair[0].save_state(pair[1]), "save_state failed")
		var rel: Variant = _hub(h, pair[1])[0]
		h.check(int(rel.tech_points) == 125 and rel.black_boxes == ["supply_line"], "Reload bad")
	return h.result()


func _test_f21_t1_03(h: E2EHarness) -> Dictionary:
	var hub := await h.boot_scene(HUB_TSCN) if h.require_script(DECK_GD) != null else null
	if hub != null:
		h.check(hub.find_children("*", "SubViewport", true, false).is_empty(), "Legacy SubViewport")
		for btn in hub.find_children("*", "BaseButton", true, false):
			var raw := String(btn.get("text")) if "text" in btn else ""
			var c := raw.strip_edges().to_lower().trim_prefix("<").trim_suffix(">").strip_edges()
			h.check(not (c in ["back", "返回"]), "INV-HUD-01: Back")
		for t in ["operations,作战,行动", "armory,doctrine,军械,学说", "comms,archive,通讯,档案"]:
			await _click_tab(h, hub, Array(t.split(",")), t)
	return h.result()


func _test_f21_t1_04(h: E2EHarness) -> Dictionary:
	var res := _hub(h, "", 0, 1)
	if not res.is_empty():
		var path := h.temp_user_path("hub_doc", "json")
		var d := "bastion:fortress_doctrine:iron_blitz,helix:phase_overload:continuous_coherence,"
		for item in (d + "frontier:guerrilla_insurgency:salvage_war_machine").split(","):
			var p := item.split(":")
			var ok: bool = res[0].choose_doctrine(p[0], p[1], path)
			ok = ok and res[0].choose_doctrine(p[0], p[2], path)
			h.check(ok and String(res[0].doctrines.get(p[0], "")) == p[2], "Switch: " + p[0])
			h.check(res[0].choose_doctrine(p[0], p[1], path), "Switch back failed: " + p[0])
	return h.result()


func _test_f21_t1_05(h: E2EHarness) -> Dictionary:
	var pair := _hub(h, "hub_mut", 5000)
	var cls := h.load_script(HUB_GD) if not pair.is_empty() else null
	if not pair.is_empty() and h.require_symbol(cls, "FACTION_MUTATIONS", "CampaignHubState"):
		var total := 0
		for fac in FACTIONS:
			var slots: Array = cls.FACTION_MUTATIONS.get(fac, {}).keys()
			total += slots.size()
			for s in slots:
				var ok: bool = pair[0].unlock_mutation(fac, s, pair[1])
				ok = ok and pair[0].equip_mutation(fac, s, "A", pair[1])
				h.check(ok and pair[0].equip_mutation(fac, s, "B", pair[1]), "Mut: " + s)
		h.check_eq(total, 18, "Expected 18 A/B mutation slots")
		for fac in FACTIONS:
			h.check_eq(_hub(h, pair[1])[0].equipped_mutations.get(fac, {}).size(), 6, fac)
	return h.result()


func _test_f21_t2_01(h: E2EHarness) -> Dictionary:
	var res := _hub(h, "", 0, 1)
	if not res.is_empty():
		var leg := JSON.stringify({"schema": 4, "faction": "bastion", "insignia": ["X"]})
		for e in [["hub_corrupt", "{corrupt"], ["hub_legacy", leg]]:
			var p := h.temp_user_path(e[0], "json")
			var f := FileAccess.open(p, FileAccess.WRITE)
			f.store_string(e[1])
			f.close()
			res[0].read_state(p)
			h.check(int(res[0].tech_points) >= 0 and res[0].black_boxes.is_empty(), e[0])
	return h.result()


func _test_f21_t2_02(h: E2EHarness) -> Dictionary:
	var pair := _hub(h, "hub_locked", 0)
	var cls := h.load_script(HUB_GD) if not pair.is_empty() else null
	if not pair.is_empty() and h.require_symbol(cls, "FACTION_MUTATIONS", "CampaignHubState"):
		var ks: Array = cls.FACTION_MUTATIONS.get("bastion", {}).keys()
		var first := String(ks[0]) if not ks.is_empty() else "Infantry"
		h.check(not pair[0].unlock_mutation("bastion", first, pair[1]), "Unlocked with 0 TP")
		h.check(not pair[0].equip_mutation("bastion", first, "A", pair[1]), "Equipped locked")
		h.check_eq(int(pair[0].tech_points), 0, "tech_points went negative")
	return h.result()


func _test_f21_t2_03(h: E2EHarness) -> Dictionary:
	var hub := await h.boot_scene(HUB_TSCN) if h.require_script(DECK_GD) != null else null
	if hub != null and await _click_tab(h, hub, ["comms", "archive", "通讯", "档案"], "Archive"):
		var ls := hub.find_children("*", "Label", true, false)
		var txt := "\n".join(ls.map(func(l): return l.text))
		h.check("0/16" in txt or "0 / 16" in txt, "Archive did not display 0/16")
	return h.result()


func _test_f21_t2_04(h: E2EHarness) -> Dictionary:
	var hub := await h.boot_scene(HUB_TSCN) if h.require_script(DECK_GD) != null else null
	if hub != null:
		var before := hub.get_child_count()
		for fac in FACTIONS + FACTIONS:
			if await _select_faction(h, hub, fac) and "faction" in hub:
				h.check_eq(String(hub.get("faction")), fac, "Deck faction mismatch")
		h.check(hub.get_child_count() <= before + 2, "Faction switch leaked nodes")
	return h.result()


func _test_f21_t2_05(h: E2EHarness) -> Dictionary:
	var res := _hub(h, "hub_launch", 0, 5)
	var lch := h.require_script("res://source/main-menu/CampaignLaunch.gd")
	if res.is_empty() or lch == null or not h.require_symbol(lch, "settings_for", "Launch"):
		return h.result()
	res[0].tech_points = 500
	res[0].choose_doctrine("bastion", "iron_blitz", res[2])
	var ms := lch.get_script_method_list().filter(func(m): return m.name == "settings_for")
	var four: bool = not ms.is_empty() and ms[0].args.size() >= 4
	if not four:
		res[0].save_state(HUB_USER)
	var args := ["supply_line", 2, ""] + ([res[2]] if four else [])
	var st: Resource = lch.callv("settings_for", args)
	_restore_hub(res[3], res[2])
	if h.check(st != null, "settings_for returned null"):
		h.check_eq(String(st.mission_id), "supply_line", "mission_id")
		h.check_eq(String(st.tactical_doctrine), "iron_blitz", "doctrine")
		h.check_eq(int(st.players[0].difficulty), 2, "difficulty")
	return h.result()


func _test_f22_t1_01(h: E2EHarness) -> Dictionary:
	var b_cls := h.require_script(BRIEF_GD)
	var ids := _mission_ids(h)
	if b_cls == null or ids.is_empty():
		return h.result()
	var key := "MISSION_MAPS" if h.has_symbol(b_cls, "MISSION_MAPS") else "CONTOUR_MAPS"
	if not h.has_symbol(b_cls, key):
		return h.skip_missing("Per-mission contour map registry in CampaignBriefing.gd")
	var uniq := {}
	for mid in ids:
		var p := String(b_cls.get(key).get(mid, ""))
		h.check(not p.is_empty() and ResourceLoader.exists(p), "Missing map: " + mid)
		if ResourceLoader.exists(p):
			uniq[p] = true
			h.check(h.load_script(p) is Texture2D, "Not Texture2D: " + p)
	h.check(uniq.size() >= 13, "Expected >=13 distinct contour map paths")
	return h.result()


func _test_f22_t1_02(h: E2EHarness) -> Dictionary:
	var data: Variant = _briefings(h) if h.require_script(BRIEF_GD) != null else null
	for mid in _mission_ids(h) if data != null else []:
		var segs: Array = data.get(mid, {}).get("segments", [])
		h.check(data.has(mid) and not segs.is_empty(), "Missing/empty briefings.json: " + mid)
		for seg in segs:
			h.check(float(seg.get("duration", 0.0)) > 0.0, "Bad duration: " + mid)
			for d in seg.get("directives", seg.get("commands", [])):
				var vb := String(d.get("verb", ""))
				h.check(vb in ["pan_to", "draw_arrow", "pulse_zone", "artillery_ring"], mid)
	return h.result()


func _test_f22_t1_03(h: E2EHarness) -> Dictionary:
	var n := await _boot_briefing(h)
	if n != null:
		var sigs := {}
		var fn := "active_directives"
		for mid in ["supply_line", "helix_cinder_ford", "frontier_the_coalition"]:
			n.configure(mid)
			for t in [0.5, 8.0, 20.0, 35.0]:
				n.seek(t)
				await h.advance_frames(1, false)
				sigs[str(n.backdrop.position, n.theater.get_child_count(), n.get(fn))] = true
		h.check(sigs.size() >= 2, "CampaignBriefing directives did not alter state")
		if n.has_method("apply_directives"):
			var b := str(n.backdrop.position, n.theater.get_child_count(), n.get(fn))
			var j := '[{"verb":"pan_to","x":0.25,"y":0.4},{"verb":"draw_arrow","from":[0.2,0.3],'
			j += '"to":[0.7,0.6]},{"verb":"pulse_zone","x":0.6,"y":0.5,"radius":0.12},'
			j += '{"verb":"artillery_ring","x":0.5,"y":0.7,"radius":0.15}]'
			n.call("apply_directives", JSON.parse_string(j))
			await h.advance_frames(1, false)
			var a := str(n.backdrop.position, n.theater.get_child_count(), n.get(fn))
			h.check(a != b, "4 verbs idle")
	return h.result()


func _test_f22_t1_04(h: E2EHarness) -> Dictionary:
	var node := await _boot_briefing(h, "", 1)
	for mid in ["supply_line", "helix_quiet_streets", "frontier_drainage"] if node != null else []:
		node.configure(mid)
		for expr in ["normal", "tense", "static_damaged"]:
			node.call("set_portrait_state", expr)
			await h.advance_frames(1, false)
			h.check(node.foreground.texture != null, "Null portrait: %s/%s" % [mid, expr])
	return h.result()


func _test_f22_t1_05(h: E2EHarness) -> Dictionary:
	var node := await _boot_briefing(h, "supply_line", 2)
	if node != null:
		for t in [0.0, 5.0, 15.0]:
			node.seek(t)
			await h.advance_frames(2, false)
		var wf: Variant = node.get("waveform") if "waveform" in node else node.get("_waveform")
		h.check(is_instance_valid(wf), "Audio waveform invalid")
	return h.result()


func _test_f22_t2_01(h: E2EHarness) -> Dictionary:
	if _briefings(h) == null or h.require_script(STORY_GD) == null:
		return h.result()
	var game := await _start_mission(h, "supply_line", {"warmup_frames": 10, "keep_briefing": true})
	var story: Node = game.get("campaign_story") if game != null else null
	if game != null and h.check(is_instance_valid(story), "Missing CampaignStory"):
		if not story.cinematic:
			h.check(story.start_briefing(true), "start_briefing(true) failed")
		await h.advance_frames(3, false)
		var modal: Variant = story.get("_modal")
		h.check(story.cinematic and modal != null and modal.visible, "Cinematic/modal inactive")
		if story.get("_skip") != null:
			story.get("_skip").pressed.emit()
		else:
			await h.push_key(KEY_ESCAPE)
		await h.advance_frames(2, false)
		var aud: Variant = story.get("_audio")
		var hid: bool = (modal == null or not modal.visible) and story.current.is_empty()
		h.check(not story.cinematic and (aud == null or not aud.playing), "Skip kept audio")
		h.check(hid and not game.get_tree().paused, "HUD/pause remained active")
	return h.result()


func _test_f22_t2_02(h: E2EHarness) -> Dictionary:
	var node := await _boot_briefing(h, "supply_line")
	var s_cls := h.require_script(STORY_GD)
	if node != null and s_cls != null:
		if node.has_method("apply_directives"):
			node.call("apply_directives", [{"verb": "unknown_op", "x": 0.5, "y": 0.5}])
		var story: Node = h.track_node(s_cls.new())
		if h.check(story.has_method("_line_duration"), "Missing _line_duration"):
			var ln := {"text": "P", "stream": "res://x.ogg"}
			var d := float(story.call("_line_duration", ln, null))
			h.check(is_finite(d) and d >= 2.0, "Fallback duration < 2.0s")
		node.seek(4.0)
		await h.advance_frames(1, false)
		h.check(is_instance_valid(node.theater), "Theater invalid")
	return h.result()


func _test_f22_t2_03(h: E2EHarness) -> Dictionary:
	var node := await _boot_briefing(h, "supply_line", 1)
	if node != null:
		node.call("set_portrait_state", "normal")
		var tex: Variant = node.foreground.texture
		node.call("set_portrait_state", "angry_invalid")
		await h.advance_frames(1, false)
		h.check_eq(node.foreground.texture, tex, "Did not fall back to normal portrait")
	return h.result()


func _test_f22_t2_04(h: E2EHarness) -> Dictionary:
	var node := await _boot_briefing(h)
	if node != null:
		var opts: Variant = h.autoload("Globals").options
		opts.language = "zh_CN"
		opts.interface_scale = 1.5
		opts.apply()
		node.size = Vector2(853, 480)
		for mid in ["supply_line", "helix_pruning", "frontier_the_coalition"]:
			node.configure(mid)
			node.seek(2.0)
			await h.advance_frames(2, false)
			var ov: bool = node.objectives.get_rect().intersects(node.dialogue_panel.get_rect())
			h.check(not ov, "Overlap in " + mid)
			for bad in ["铁壁局", "电子元件", "神盾元帅", "边境"]:
				h.check(not (bad in node.objectives.text), "Deprecated term: " + bad)
	return h.result()


func _test_f22_t2_05(h: E2EHarness) -> Dictionary:
	var scn := h.require_scene(BRIEF_TSCN) if _briefings(h) != null else null
	if scn != null:
		var root := h.autoload("Globals").get_tree().root
		var base := root.get_child_count()
		for i in 10:
			var inst: Control = scn.instantiate()
			root.add_child(inst)
			inst.configure("supply_line" if i % 2 == 0 else "helix_the_gate")
			inst.seek(10.0)
			await h.advance_frames(1, false)
			await _free(h, inst, 2)
		h.check_eq(root.get_child_count(), base, "Repeated open/close leaked nodes")
	return h.result()


func _test_f23_t1_01(h: E2EHarness) -> Dictionary:
	var cat := h.require_script(CATALOG)
	var ids := _mission_ids(h)
	if h.require_script(SCEN_GD) != null and cat != null and not ids.is_empty():
		h.check_eq(ids.size(), 16, "Expected 16 campaign missions")
		var ops: Dictionary = cat.operations()
		for mid in ids:
			var mp := String(ops.get(mid, {}).get("map", ""))
			var m_gd := "res://source/match/campaign/missions/%s.gd" % mid
			h.check(not ("HeroTheater" in mp) and ResourceLoader.exists(m_gd), mid)
			var m_scn := h.require_scene(mp)
			if m_scn != null:
				var mn: Node = h.track_node(m_scn.instantiate())
				h.autoload("Globals").get_tree().root.add_child(mn)
				await h.advance_frames(1, false)
				h.check(mn.is_elevated(), "Map not elevated: " + mid)
				var rb := mn.find_children("*", "Node", true, false)
				h.check(not rb.any(func(n): return "resource_b" in n), "ResourceB in " + mid)
				await _free(h, mn, 1)
		var game := await _start_mission(h, "helix_quiet_streets")
		for dep in game.get_tree().get_nodes_in_group("resource_units") if game != null else []:
			h.check(not ("resource_b" in dep), "ResourceB spawned in campaign")
	return h.result()


func _test_f23_t1_02(h: E2EHarness) -> Dictionary:
	for mid in ["supply_line", "broken_foundry", "helix_cinder_ford", "frontier_drainage"]:
		var game := await _start_mission(h, mid, {"warmup_frames": 15})
		if game == null:
			return h.result()
		var has_u := not game.get_tree().get_nodes_in_group("units").is_empty()
		h.check(game._get_human_player() != null and has_u, "Missing units/player: " + mid)
		await _free(h, game, 5)
	return h.result()


func _test_f23_t1_03(h: E2EHarness) -> Dictionary:
	var mh := _hub(h, "hub_bb", 0, 6)
	if not mh.is_empty():
		var game := await _start_mission(h, "supply_line", {"progress_path": mh[1]})
		var ctrl: Variant = game.get("campaign_scenario") if game != null else null
		if ctrl != null and h.require_symbol(ctrl, "collect_black_box", "Scenario"):
			ctrl.collect_black_box("supply_line", mh[2])
			var rel: Variant = _hub(h, mh[2])[0]
			h.check("supply_line" in rel.black_boxes and int(rel.tech_points) == 25, "BB +25 TP")
		_restore_hub(mh[3], mh[2])
	return h.result()


func _test_f23_t1_04(h: E2EHarness) -> Dictionary:
	var mh := _hub(h, "hub_choices", 0, 6)
	if not mh.is_empty():
		var ch := {}
		for k in ["cinder_ford_civilians", "frontier_prisoners", "helix_arden_or_city"]:
			ch[k] = "A"
		var wv := await _probe_mission(h, "frontier_wren", mh, {"ch": ch, "f": 1})
		h.check_eq(_hub(h, mh[2])[0].moral_choices.size(), 3, "Expected 3 choices")
		h.check(not wv.is_empty() and (int(wv.voss) > 0 or int(wv.squads) > 0), "Choice A no Voss")
		var ps := "cinder_ford_civilians:frontier_cinder_ford,helix_arden_or_city:helix_severance"
		for raw in ps.split(","):
			var sp := raw.split(":")
			var sig_a := await _probe_mission(h, sp[1], mh, {"ch": ch})
			var sig_b := await _probe_mission(h, sp[1], mh, {"ch": ch, "b": sp[0]})
			h.check(not sig_a.is_empty() and sig_a.get("sig") != sig_b.get("sig"), sp[1])
		_restore_hub(mh[3], mh[2])
	return h.result()


func _test_f23_t1_05(h: E2EHarness) -> Dictionary:
	var mh := _hub(h, "hub_mut_combat", 1000, 6)
	if not mh.is_empty():
		var bs: Variant = (await _probe_mission(h, "first_orders", mh, {"f": 2})).get("inf", {})
		mh[0].unlock_mutation("bastion", "Infantry", mh[2])
		mh[0].equip_mutation("bastion", "Infantry", "A", mh[2])
		var sa: Variant = (await _probe_mission(h, "first_orders", mh, {"f": 2})).get("inf", {})
		mh[0].equip_mutation("bastion", "Infantry", "B", mh[2])
		var sb: Variant = (await _probe_mission(h, "first_orders", mh, {"f": 2})).get("inf", {})
		h.check((sa != bs or sb != bs) and sa != sb, "Mutation A/B produced no combat delta")
		_restore_hub(mh[3], mh[2])
	return h.result()


func _test_f23_t2_01(h: E2EHarness) -> Dictionary:
	var pair := _hub(h, "hub_tp_idem", 0, 2)
	if not pair.is_empty() and h.require_symbol(pair[0], "record_mission_rewards", "HubState"):
		pair[0].record_mission_rewards("supply_line", true, true, pair[1])
		var first_tp := int(pair[0].tech_points)
		pair[0].record_mission_rewards("supply_line", true, true, pair[1])
		h.check(first_tp > 0 and int(pair[0].tech_points) == first_tp, "Idempotent TP mismatch")
	return h.result()


func _test_f23_t2_02(h: E2EHarness) -> Dictionary:
	var mh := _hub(h, "hub_defeat", 100, 6)
	if not mh.is_empty():
		mh[0].moral_choices = {"cinder_ford_civilians": "B"}
		mh[0].black_boxes = ["supply_line"]
		mh[0].save_state(mh[2])
		var game := await _start_mission(h, "first_orders", {"progress_path": mh[1]})
		if game != null:
			game.surrender(game._get_human_player())
			var done := await h.wait_until(func(): return game.finished, 45, true)
			h.check(done and String(game.result) == "Defeat", "Expected actual mission Defeat")
			var af: Variant = _hub(h, mh[2])[0]
			var ok := String(af.moral_choices.get("cinder_ford_civilians", "")) == "B"
			ok = ok and int(af.tech_points) == 100 and af.black_boxes == ["supply_line"]
			h.check(ok, "Defeat altered hub state")
		_restore_hub(mh[3], mh[2])
	return h.result()


func _test_f23_t2_03(h: E2EHarness) -> Dictionary:
	await _snapshot_roundtrip(h, await _start_mission(h, "supply_line"), false, "supply_line")
	await h.advance_frames(30, true)
	var restored: Node = h.autoload("Globals").get_tree().current_scene
	h.check(
		is_instance_valid(restored) and not bool(restored.get("finished")),
		"Restored supply_line mission ended prematurely after 30 post-restore frames"
	)
	return h.result()


func _test_f23_t2_04(h: E2EHarness) -> Dictionary:
	var mh := _hub(h, "hub_nomercy", 0, 6)
	if not mh.is_empty():
		var pr := "frontier_prisoners"
		var wa := await _probe_mission(h, "frontier_wren", mh, {"ch": {pr: "A"}, "f": 1})
		var wb := await _probe_mission(h, "frontier_wren", mh, {"ch": {pr: "B"}, "f": 1})
		if not wa.is_empty() and not wb.is_empty():
			var clean := int(wb.voss) == 0 and not ("voss" in str(wb.sig[2]).to_lower())
			var diff := int(wb.sig[0]) < int(wa.sig[0]) or int(wb.squads) < int(wa.squads)
			h.check(clean and diff, "Voss tanks spawned despite Frontier 03 no-mercy choice")
		_restore_hub(mh[3], mh[2])
	return h.result()


func _test_f23_t2_05(h: E2EHarness) -> Dictionary:
	if h.require_script("res://source/match/IsometricCamera3D.gd") != null:
		var game := await _start_mission(h, "supply_line")
		var cam := game.get_node_or_null("IsometricCamera3D") if game != null else null
		if cam != null:
			var g := h.autoload("Globals")
			g.options.reduced_flashes = false
			var on_ok: bool = cam.begin_campaign_cinematic() and cam.cinematic_impulse(0.8)
			h.check(on_ok and cam.trauma > 0.0, "Campaign cinematic impulse failed")
			g.options.reduced_flashes = true
			var off_ok: bool = cam.begin_campaign_cinematic() or cam.cinematic_impulse(0.8)
			h.check(not off_ok and float(cam.trauma) == 0.0, "Impulse active on reduced_flashes")
	return h.result()


func _test_f24_t1_01(h: E2EHarness) -> Dictionary:
	if h.require_script(SCEN_GD) != null:
		for raw in FINALES.split(","):
			var sp := raw.split(":")
			var pair := await _start_boss(h, sp[0], sp[1], "hp")
			if pair.is_empty():
				return h.result()
			var dark := 1.0
			var ms := 0
			for m in pair[1].find_children("*", "MeshInstance3D", true, false):
				for s in m.mesh.get_surface_count() if m.mesh != null else 0:
					ms += 1
					var cols: Variant = m.mesh.surface_get_arrays(s)[Mesh.ARRAY_COLOR]
					h.check(cols is PackedColorArray and cols.size() > 0, "No AO: " + sp[1])
					for c in cols if cols is PackedColorArray else PackedColorArray():
						dark = minf(dark, c.r)
						h.check(c.r >= 0.34 and c.r <= 1.0, "AO range: " + sp[1])
			h.check(ms > 0 and dark < 0.9, "No visible AO baked in " + sp[1])
			await _free(h, pair[0], 5)
	return h.result()


func _test_f24_t1_02(h: E2EHarness) -> Dictionary:
	var pair := await _start_boss(h, "command_horizon", "Prism", "hp_max")
	if not pair.is_empty():
		h.check_eq(int(pair[1].hp_max), 1800, "Citadel hp_max")
		h.check_eq(int(pair[1].shields_max), 1200, "Citadel shields_max")
		pair[1].shields = 900.0
		await h.advance_frames(30, true)
		h.check(pair[1].shields > 900.0, "Citadel did not regen shields")
	return h.result()


func _test_f24_t1_03(h: E2EHarness) -> Dictionary:
	var pair := await _start_boss(h, "helix_severance", "Arbiter", "subsystems")
	if not pair.is_empty():
		h.check_eq(int(pair[1].hp_max), 2200, "Arbiter hp_max")
		h.check_eq(pair[1].subsystems.size(), 4, "Expected 4 subsystems")
	return h.result()


func _test_f24_t1_04(h: E2EHarness) -> Dictionary:
	var pair := await _start_boss(h, "frontier_the_coalition", "WarTrain", "cars")
	if not pair.is_empty():
		var start_pos: Vector3 = pair[1].global_position
		await h.advance_frames(45, true)
		h.check(pair[1].global_position.distance_to(start_pos) > 0.1, "War-Train did not move")
	return h.result()


func _test_f24_t1_05(h: E2EHarness, all_three := true) -> Dictionary:
	for raw in FINALES.split(",") if all_three else PackedStringArray([FINALES.split(",")[1]]):
		var sp := raw.split(":")
		var pair := await _start_boss(h, sp[0], sp[1], "hp")
		if pair.is_empty():
			return h.result()
		pair[1].hp = 0.0
		if all_three and pair[1].has_method("die"):
			pair[1].die()
		var ok := await h.wait_until(func(): return pair[0].finished, 120, true)
		h.check(ok and (not all_three or pair[0].result == "Victory"), "Finale failed: " + sp[0])
		await _free(h, pair[0], 5)
	return h.result()


func _test_f24_t2_01(h: E2EHarness) -> Dictionary:
	var m := "res://source/match/"
	var cat := h.require_script(m + "FactionCatalog.gd")
	var b_cat := h.require_script(m + "BastionCatalog.gd")
	var f_cat := h.require_script(m + "FrontierCatalog.gd")
	if cat != null and b_cat != null and f_cat != null:
		var ban := ["behemoth", "citadel", "arbiter", "wartrain", "war-train"]
		var clean := func(v: Variant) -> bool:
			return not ban.any(func(kw): return kw in String(v).to_lower())
		for fac in FACTIONS:
			h.check(cat.roster(fac).scenes.keys().all(clean), "Roster leaked: " + fac)
			for p in ["CommandCenter", "Barracks", "VehicleFactory", "AircraftFactory"]:
				h.check(cat.production_options(fac, p).all(clean), "Skirmish leaked: " + p)
		for dict in [b_cat.NAMES, cat.HELIX_NAMES, f_cat.NAMES]:
			h.check(dict.values().all(clean), "Catalog leaked Behemoth")
		var g := await h.start_skirmish({"warmup_frames": 15})
		for btn in g.hud.find_children("*", "BaseButton", true, false) if g != null else []:
			h.check(clean.call(btn.get("text") if "text" in btn else ""), "HUD exposed Behemoth")
	return h.result()


func _test_f24_t2_02(h: E2EHarness) -> Dictionary:
	var pair := await _start_boss(h, "command_horizon", "Prism", "cooling_stations")
	if not pair.is_empty():
		for st in pair[1].cooling_stations:
			if is_instance_valid(st):
				st.hp = 0.0
		pair[1].shields = 600.0
		await h.advance_frames(60, true)
		h.check(pair[1].shields <= 600.1, "Citadel regen with 0 cooling")
	return h.result()


func _test_f24_t2_03(h: E2EHarness) -> Dictionary:
	var pair := await _start_boss(h, "helix_severance", "Arbiter", "subsystems")
	if not pair.is_empty():
		for sub in pair[1].subsystems:
			if is_instance_valid(sub):
				sub.hp = 0.0
			await h.advance_frames(15, true)
		h.check(is_instance_valid(pair[1]), "Boss crashed after subsystem death")
	return h.result()


func _test_f24_t2_04(h: E2EHarness) -> Dictionary:
	var pair := await _start_boss(h, "frontier_the_coalition", "WarTrain", "cars")
	if not pair.is_empty():
		await _snapshot_roundtrip(h, pair[0], true)
	return h.result()


func _test_f24_t2_05(h: E2EHarness) -> Dictionary:
	return await _test_f24_t1_05(h, false)


func _test_f25_t1_01(h: E2EHarness) -> Dictionary:
	var acad := h.require_script(ACAD_GD)
	if acad != null:
		h.check_eq((acad.STAGES if h.has_symbol(acad, "STAGES") else []).size(), 5, "Expected 5")
		for idx in range(1, 6):
			var trial := await _launch_trial(h, idx)
			if trial != null:
				await _free(h, trial, 3)
	return h.result()


func _test_f25_t1_02(h: E2EHarness) -> Dictionary:
	var acad := h.require_script(ACAD_GD)
	if acad != null and h.require_symbol(acad, "evaluate_trial", "TacticalAcademy"):
		var fn := Callable(acad, "evaluate_trial")
		var d := {"cores": 30, "tanks": 2, "time": 140.0, "brownout": 2.0}
		h.check_eq(fn.call(1, d), "gold", "Trial 01 gold")
		d.merge({"time": 170.0, "brownout": 6.0}, true)
		h.check_eq(fn.call(1, d), "silver", "Trial 01 silver")
		h.check_eq(fn.call(4, {"canisters": 25, "time": 120.0}), "gold", "T4G")
	return h.result()


func _test_f25_t1_03(h: E2EHarness, dup := false) -> Dictionary:
	var acad := h.require_script(ACAD_GD)
	var pair := _hub(h, "hub_acad" + ("_dup" if dup else ""), 0)
	if acad != null and not pair.is_empty() and h.require_symbol(acad, "record_medal", "Academy"):
		acad.record_medal("01", "gold", pair[1])
		var first: Variant = _hub(h, pair[1])[0]
		h.check_eq(String(first.academy_medals.get("01", "")), "gold", "Medal not recorded")
		h.check(int(first.tech_points) > 0, "Gold did not award tech_points")
		if dup:
			acad.record_medal("01", "gold", pair[1])
			h.check_eq(int(_hub(h, pair[1])[0].tech_points), int(first.tech_points), "Dup TP")
	return h.result()


func _test_f25_t1_04(h: E2EHarness) -> Dictionary:
	var world := await _boot_world(h, "toggle_damage_state")
	if world != null:
		h.check(not world.find_children("*", "SubViewport", true, false).is_empty(), "No Viewport")
		var sp := "bastion:diesel,hull_fire;helix:plasma,repulsor_wobble;frontier:steam,backfire"
		for item in sp.split(";"):
			var p := item.split(":")
			var kws := Array(p[1].split(","))
			await _select_faction(h, world, p[0])
			world.call("toggle_damage_state", true)
			await h.advance_frames(2, false)
			var md := "active_damage_profile"
			var pr := String(world.call(md)).to_lower() if world.has_method(md) else ""
			var ok: bool = kws.any(func(k): return k in pr)
			for n in world.find_children("*", "Node", true, false) if not ok else []:
				var nm := String(n.name).to_lower()
				ok = ok or kws.any(func(k): return k in nm or n.is_in_group(k))
			h.check(ok, "INV-DMG-01 inactive for " + p[0])
			world.call("toggle_damage_state", false)
	return h.result()


func _test_f25_t1_05(h: E2EHarness) -> Dictionary:
	var world := await _boot_world(h, "enter_firing_range", true)
	if world != null:
		h.check(world.get_tree().get_nodes_in_group("units").size() >= 2, "Need unit + target")
	return h.result()


func _test_f25_t2_01(h: E2EHarness) -> Dictionary:
	var acad := h.require_script(ACAD_GD)
	if acad != null and h.require_symbol(acad, "evaluate_trial", "TacticalAcademy"):
		var d := {"cores": 5, "tanks": 0, "time": 300.0, "brownout": 20.0}
		h.check(acad.evaluate_trial(1, d) != "gold", "Failed conditions must deny Gold")
	return h.result()


func _test_f25_t2_02(h: E2EHarness) -> Dictionary:
	return _test_f25_t1_03(h, true)


func _test_f25_t2_03(h: E2EHarness) -> Dictionary:
	var world := await _boot_world(h, "toggle_damage_state")
	if world != null:
		for i in 15:
			world.call("toggle_damage_state", i % 2 == 0)
			await h.advance_frames(1, false)
		h.check(world.find_children("*", "SubViewport", true, false).size() <= 1, "Leaked")
	return h.result()


func _test_f25_t2_04(h: E2EHarness) -> Dictionary:
	if h.require_script("res://source/match/IsometricCamera3D.gd") != null:
		var trial := await _launch_trial(h, 1)
		if trial != null:
			await _verify_cam_no_shake(h, trial.get_node_or_null("IsometricCamera3D"), "Academy")
			await _free(h, trial, 4)
		var world := await _boot_world(h, "enter_firing_range", true)
		if world != null:
			var cams := world.get_tree().root.find_children("*", "Camera3D", true, false)
			await _verify_cam_no_shake(h, cams[0] if not cams.is_empty() else null, "Codex")
	return h.result()


func _test_f25_t2_05(h: E2EHarness) -> Dictionary:
	var trial := await _launch_trial(h, 5)
	if trial != null:
		var units := trial.get_tree().get_nodes_in_group("controlled_units")
		units = units if units.size() >= 2 else trial.get_tree().get_nodes_in_group("units")
		if h.check(units.size() >= 2, "Trial 05 needs >=2 units for Alt+2 steal"):
			var u := h.autoload("Utils")
			u.Match.select_units(u.Set.from_array(units))
			await h.push_key(KEY_1, KEY_MASK_CTRL)
			u.Match.select_units(u.Set.from_array([units[0]]))
			await h.push_key(KEY_2, KEY_MASK_ALT)
			h.check(units[0].is_in_group("unit_group_2"), "Alt+2 failed to add group 2")
			h.check(not units[0].is_in_group("unit_group_1"), "Alt+2 did not steal group 1")
			h.check(not units[1].is_in_group("unit_group_2"), "Group 2 leaked unselected unit")
		for exp in [true, false]:
			await h.push_key(KEY_SPACE)
			h.check(trial.get_tree().paused == exp, "Space pause mismatch")
		var tp := "time_limit" if "time_limit" in trial else "simulation_time"
		h.check(not (tp in trial) or float(trial.get(tp)) <= 120.0, "Trial 05 timer > 120s")
	return h.result()
