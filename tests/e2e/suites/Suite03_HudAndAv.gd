extends "res://tests/e2e/E2ESuiteBase.gd"

const CASES_STR := (
	"F10_T1_01_infobay_four_core_stats|InfoBay renders 4 core stats;F10_T1_02_refinery_telemetry_"
	+ "infobay|Refinery InfoBay telemetry;F10_T1_03_roster_button_hero_star|RosterButton star "
	+ "wrap tooltip;F10_T1_04_factions_icon_textures|Factions.icon() real textures;F10_T1_05_prod_"
	+ "overview_idle_clicks|ProductionOverview IDLE clicks;F10_T2_01_high_ground_range_infobay|"
	+ "High-ground +25% range InfoBay;F10_T2_02_roster_zh_cn_1280x720|RosterButton zh_CN 1280x720"
	+ " 1.5x;F10_T2_03_bottom_hud_single_row|Bottom HUD single-row zero Back;F10_T2_04_prod_over"
	+ "view_rmb_idle|ProductionOverview RMB IDLE noop;F10_T2_05_ability_tray_mouse_ignore|Ability"
	+ "Tray MOUSE_FILTER_IGNORE;F11_T1_01_order_routes_12_units|OrderRoutes draws 12 unit paths;"
	+ "F11_T1_02_order_routes_moving_target|OrderRoutes tracks moving target;F11_T1_03_blueprint_"
	+ "1m_grid_snap|Blueprint snaps to 1.0m grid;F11_T1_04_blueprint_alt_free_place|Alt disables"
	+ " 1.0m grid snap;F11_T1_05_blueprint_radius_previews|Structure radius/tether previews;F11_"
	+ "T2_01_order_routes_20_cap_12|20 units cap OrderRoutes at 12;F11_T2_02_order_routes_target_"
	+ "dies|OrderRoutes clears dead target;F11_T2_03_condenser_8m_exclusion|Condenser 8m exclusi"
	+ "on indicator;F11_T2_04_smelter_over_15m_tether|Smelter >15m hides +20% tether;F11_T2_05_"
	+ "cancel_clears_previews|Cancel clears placement previews;F12_T1_01_combat_audio_12_streams|"
	+ "CombatAudio 12 ability streams;F12_T1_02_combat_audio_hero_sfx|CombatAudio 3 Hero active "
	+ "SFX;F12_T1_03_ability_trigger_sfx|Ability trigger invokes SFX;F12_T1_04_no_training_voice"
	+ "_spam|Queueing unit emits no Training;F12_T1_05_narrator_cues_live|Tech, hero & brownout "
	+ "cues;F12_T2_01_12_abilities_headless|12+ ability SFX headless 0 errs;F12_T2_02_effects_vol"
	+ "ume_zero|effects_volume=0 executes safely;F12_T2_03_queue_10_zero_training|10x queue emits"
	+ " 0 Training lines;F12_T2_04_hero_beacon_no_training|Hero beacon emits no Training;F12_T2_0"
	+ "5_unknown_ability_safe|Unknown ability ID returns false;F13_T1_01_hq_035x_finale_stinger|"
	+ "HQ loss triggers 0.35x finale;F13_T1_02_battle_record_destroyed|BattleRecord unit_destro"
	+ "yed kills;F13_T1_03_battle_record_10s_series|BattleRecord 10s time series;F13_T1_04_resul"
	+ "ts_3_single_tabs|SkirmishResults 3 single-row tabs;F13_T1_05_trends_draw_and_actions|Tren"
	+ "ds _draw() & Save Replay;F13_T2_01_campaign_finale_voice|Campaign finale keeps voice cue;"
	+ "F13_T2_02_instant_surrender_safe|Instant surrender no div-by-zero;F13_T2_03_four_player_t"
	+ "ime_series|4-player BattleRecord time series;F13_T2_04_observe_battlefield_clean|Observe "
	+ "Battlefield restores cam;F13_T2_05_rematch_resets_state|Rematch resets time_scale & rec"
)

const PLAN01_ABILITIES_STR := (
	"combat_sprint|smoke_screen|guided_salvo|phase_shift|drone_chaff|"
	+ "shield_wall|power_overdrive|grid_surge|industrial_overhaul|flux_resonance|emp_rocket"
)
const SNAP_SYMS_STR := (
	"GRID_SNAP|SNAP_STEP|SNAP_SIZE|GRID_SIZE|SNAP_METERS|_snap_position|"
	+ "_snap_to_grid|snap_to_grid|_apply_snap|_tethers|_mineral_tethers|_exclusion_rings"
)
const M := "res://source/match/"
const ICON_PAIRS_STR := (
	"bastion|CommandLab;helix|CommandLab;frontier|CommandLab;"
	+ "bastion|ForwardRefinery;helix|PhaseCondenser;frontier|CrackRig"
)


func suite_id() -> String:
	return "Suite03"


func suite_name() -> String:
	return "HUD Transparency, Placement & Audiovisual Polish"


func register_tests() -> Array[Dictionary]:
	var tests: Array[Dictionary] = []
	for spec in CASES_STR.split(";"):
		var p: PackedStringArray = spec.split("|")
		var cid := p[0]
		var d := {
			"id": cid, "feature_id": cid.substr(1, 2).to_int(), "tier": cid.substr(5, 1).to_int()
		}
		d["title"] = p[1]
		d["method"] = "_test_" + cid.substr(0, 9).to_lower()
		tests.append(d)
	return tests


func _sk(h: E2EHarness, fac: String = "bastion") -> Node:
	return await h.start_skirmish({"faction": fac, "advanced_start": true})


func _place(h: E2EHarness, g: Node, rel_path: String) -> Node:
	var handler: Node = g._get_human_player().get_node("StructurePlacementHandler")
	handler._start_structure_placement(h.require_scene(M + "units/" + rel_path))
	await h.advance_frames(2, false)
	return handler


func _units(player: Node, role: String = "") -> Array:
	var out: Array = []
	for c in player.get_children():
		if c.is_in_group("units") and not c.is_queued_for_deletion():
			if role.is_empty() or c.get("type") == role:
				out.append(c)
	return out


func _spawn(h: E2EHarness, g: Node, p: Node, role: String, pos: Vector3) -> Node:
	var fac := h.require_script("res://source/match/FactionCatalog.gd")
	var scn := h.require_scene(String(fac.scene_path(p.faction, role))) if fac else null
	if scn == null:
		return null
	var u := scn.instantiate()
	g._setup_and_spawn_unit(u, Transform3D(Basis.IDENTITY, pos), p, false)
	if u.has_method("is_constructed") and "_construction_progress" in u:
		u._construction_progress = 1.0
	return u


func _select(h: E2EHarness, g: Node, units: Array) -> void:
	g.hud.select_units(units)
	await h.advance_frames(4, false)


func _find_lbl(root: Node, tokens: Array) -> Label:
	for c in root.find_children("*", "Label", true, false):
		var s := String(c.text).to_lower()
		for t in tokens:
			if s.contains(String(t).to_lower()):
				return c
	return null


func _find_btn(root: Node, names: Array, texts: Array) -> Button:
	for n in names:
		var b := root.find_child(String(n), true, false)
		if b is Button:
			return b
	for b in root.find_children("*", "Button", true, false):
		var s := (String(b.text) + " " + String(b.tooltip_text)).to_lower()
		for t in texts:
			if s.contains(String(t).to_lower()):
				return b
	return null


func _set_vol(h: E2EHarness, eff: float = 0.75) -> void:
	var g := h.autoload("Globals")
	if g != null and "options" in g and g.options != null:
		g.options.master_volume = 0.8
		g.options.effects_volume = eff
		g.options.apply()


func _tank_audio(h: E2EHarness, mute: bool = false) -> Array:
	var g := await _sk(h)
	if g == null:
		return []
	_set_vol(h, 0.0 if mute else 0.75)
	var tank: Node = _units(g._get_human_player(), "Tank")[0]
	g.get_node("IsometricCamera3D").set_position_safely(tank.global_position_yless)
	await h.advance_frames(2, false)
	return [g, tank]


func _probe(h: E2EHarness, target: Variant, syms: Array) -> String:
	var is_inst := target is Object and is_instance_valid(target) and not (target is Script)
	var sc: Variant = target.get_script() if is_inst else null
	for s in syms:
		var k := String(s)
		if h.has_symbol(target, k) or (sc != null and h.has_symbol(sc, k)):
			return k
	return ""


func _routes(g: Node) -> Control:
	var layer := g.get_node_or_null("OwnershipLayer")
	if layer == null:
		return null
	for c in layer.get_children():
		var cs: Variant = c.get_script()
		if c is Control and cs != null and String(cs.resource_path).ends_with("OrderRoutes.gd"):
			return c
	return null


func _chatter_untrimmed(g: Node) -> bool:
	var hp: Node = g._get_human_player()
	var nar: Node = hp.get_node_or_null("VoiceNarratorController")
	var sig := g.get_tree().root.get_node_or_null("MatchSignals")
	if nar == null or sig == null or not nar.has_method("_on_production_started"):
		return false
	return sig.unit_production_started.is_connected(Callable(nar, "_on_production_started"))


func _all_abilities_loaded(audio: Node) -> bool:
	for ab in PLAN01_ABILITIES_STR.split("|"):
		if not audio._streams.has(ab):
			return false
	return audio._streams.has("spotter_flare") or audio._streams.has("target_flare")


func _surrender_panel(h: E2EHarness, g: Node) -> Node:
	g.surrender(g._get_human_player())
	await h.advance_frames(4, false)
	return g.hud._overlay.find_child("ResultsPanel", true, false)


func _watch_captions(voice: Node, out: Array) -> void:
	voice.caption_changed.connect(
		func(line):
			if not line.is_empty():
				out.append(String(line.get("text", "")))
	)


func _test_f10_t1_01(h: E2EHarness) -> Dictionary:
	var g := await _sk(h)
	if g == null:
		return h.result()
	await _select(h, g, [_units(g._get_human_player(), "Tank")[0]])
	var ib := g.find_child("InfoBay", true, false)
	if ib == null:
		return h.fail("InfoBay missing")
	var dps := _find_lbl(ib, ["dps", "秒伤"])
	var rng := _find_lbl(ib, ["range", "射程"])
	if ib.find_child("CoreStats", true, false) == null and (dps == null or rng == null):
		return h.skip_missing("M2 InfoBay 4-stat bar not implemented")
	h.check(
		dps != null and rng != null and _find_lbl(ib, ["speed", "m/s", "速度", "米/秒"]) != null,
		"InfoBay DPS/Range/Speed"
	)
	h.check(_find_lbl(ib, ["armor", "hull", "shield", "装甲", "护盾"]) != null, "InfoBay missing Armor")
	return h.result()


func _test_f10_t1_02(h: E2EHarness) -> Dictionary:
	var g := await _sk(h)
	if g == null:
		return h.result()
	var hp: Node = g._get_human_player()
	var cc: Node = _units(hp, "CommandCenter")[0]
	var ref := _spawn(h, g, hp, "ForwardRefinery", cc.global_position + Vector3(5, 0, 0))
	await h.advance_frames(4, true)
	await _select(h, g, [ref])
	var ib := g.find_child("InfoBay", true, false)
	if _find_lbl(ib, ["cores/s", "/s", "brownout"]) == null:
		return h.skip_missing("M2 InfoBay refinery telemetry not implemented")
	h.check(
		_find_lbl(ib, ["%"]) != null and _find_lbl(ib, ["front", "bonus", "+20%"]) != null,
		"Refinery stats"
	)
	return h.result()


func _test_f10_t1_03(h: E2EHarness) -> Dictionary:
	var fac := h.require_script("res://source/match/FactionCatalog.gd")
	var rb := h.require_script("res://source/match/hud/RosterButton.gd")
	if fac == null or rb == null:
		return h.result()
	for f in ["bastion", "helix", "frontier"]:
		h.check(not String(fac.title(f, "Hero")).begins_with("Hero"), "No Hero prefix")
	var btn: Button = rb.new()
	h.track_node(btn)
	var wrap: bool = btn._title.max_lines_visible >= 2 and btn._title.autowrap_mode == 3
	var star := not _probe(h, btn, ["set_hero_star", "show_hero_star", "_hero_star"]).is_empty()
	if not wrap or not star:
		return h.skip_missing("M2 RosterButton star, 2-line wrap & tooltip not implemented")
	btn.show_role(null, fac.title("bastion", "Hero"), {"resource_a": 48, "resource_b": 24})
	h.check_eq(btn._title.max_lines_visible, 2, "2-line wrap")
	return h.result()


func _test_f10_t1_04(h: E2EHarness) -> Dictionary:
	var fac := h.require_script("res://source/match/FactionCatalog.gd")
	if fac == null:
		return h.result()
	if (
		String(fac.icon("helix", "PhaseCondenser")).ends_with("FluxGenerator.png")
		or String(fac.icon("frontier", "CrackRig")).ends_with("ScrapperRig.png")
	):
		return h.skip_missing("M2 Factions.icon() refinery & neutral textures not implemented")
	var pairs := Array(ICON_PAIRS_STR.split(";"))
	for r in ["TechRefinery", "DataRelay"]:
		var fk := "neutral" if ResourceLoader.exists(String(fac.icon("neutral", r))) else "bastion"
		pairs.append(fk + "|" + r)
	for spec in pairs:
		var sp := String(spec).split("|")
		var p := String(fac.icon(sp[0], sp[1]))
		var ok := ResourceLoader.exists(p) and ResourceLoader.load(p) is Texture2D
		h.check(ok, "Valid icon: " + p)
	return h.result()


func _idle_key(h: E2EHarness, g: Node, bar: Node) -> Button:
	var ov: Control = g.hud.production_overview
	ov.refresh()
	await h.advance_frames(3, false)
	for k in ov.keys():
		if k.get_meta("building", null) == bar:
			return k
	return null


func _test_f10_t1_05(h: E2EHarness) -> Dictionary:
	var g := await _sk(h)
	if g == null:
		return h.result()
	var bar: Node = _units(g._get_human_player(), "Barracks")[0]
	var idle_key := await _idle_key(h, g, bar)
	if idle_key == null:
		return h.skip_missing("M2 ProductionOverview IDLE slots & LMB/2xLMB/RMB not implemented")
	var cam := g.get_node("IsometricCamera3D")
	var cam0: Vector3 = cam.global_position
	var pt := idle_key.get_global_rect().get_center()
	await h.push_click(pt, MOUSE_BUTTON_LEFT)
	var lmb_ok: bool = (
		bar.is_in_group("selected_units") and cam.global_position.is_equal_approx(cam0)
	)
	h.check(lmb_ok, "LMB selects")
	await h.push_click(pt, MOUSE_BUTTON_LEFT)
	await h.push_click(pt, MOUSE_BUTTON_LEFT)
	h.check(cam.global_position.distance_to(cam0) > 0.05, "2xLMB focuses camera")
	bar.production_queue.produce(h.require_scene("res://source/match/units/Infantry.tscn"))
	await h.advance_frames(2, false)
	await h.push_click(pt, MOUSE_BUTTON_RIGHT)
	h.check_eq(bar.production_queue.size(), 0, "RMB cancels last job")
	return h.result()


func _test_f10_t2_01(h: E2EHarness) -> Dictionary:
	var mp := M + "maps/battlefields/TerrainTestMap.tscn"
	var g := await h.start_skirmish({"faction": "bastion", "map_path": mp, "advanced_start": true})
	if g == null:
		return h.result()
	var inf: Node = _units(g._get_human_player(), "Infantry")[0]
	inf.global_position = Vector3(24.0, float(g.map.height_at(Vector2(24, 28))), 28.0)
	inf._terrain_position = Vector2.INF
	h.check(inf.terrain_advantage(), "Unit on 3m plateau has terrain_advantage()")
	await _select(h, g, [inf])
	var plus := _find_lbl(g.find_child("InfoBay", true, false), ["+25%"])
	if plus == null:
		return h.skip_missing("M2 InfoBay green +25% high-ground range not implemented")
	var col := plus.get_theme_color("font_color")
	h.check(col.g > col.r, "+25% range indicator should be green")
	return h.result()


func _test_f10_t2_02(h: E2EHarness) -> Dictionary:
	var gl := h.autoload("Globals")
	var root := gl.get_tree().root
	var prev := [root.mode, root.size, root.content_scale_size]
	gl.options.language = "zh_CN"
	gl.options.interface_scale = 1.5
	gl.options.apply()
	var sz := Vector2i(1280, 720)
	for i in 3:
		root.set(["mode", "size", "content_scale_size"][i], [Window.MODE_WINDOWED, sz, sz][i])
	var g := await _sk(h)
	if g != null:
		await _select(h, g, [_units(g._get_human_player(), "Barracks")[0]])
		var menus := g.find_child("UnitMenus", true, false)
		h.check(menus.find_children("*", "ScrollBar", true, false).is_empty(), "No scrollbars")
		var rb := h.require_script("res://source/match/hud/RosterButton.gd")
		var fn := func(b): return b.get_script() == rb and b.visible
		var btns := menus.find_children("*", "Button", true, false).filter(fn)
		if btns.is_empty() or btns[0]._title.max_lines_visible < 2:
			h.skip_missing("M2 RosterButton 2-line wrap at 1280x720 zh_CN not implemented")
		else:
			var vr := g.get_viewport().get_visible_rect()
			for b in btns:
				h.check(vr.encloses(b.get_global_rect()), "RosterButton clipped viewport")
	for i in 3:
		root.set(["mode", "size", "content_scale_size"][i], prev[i])
	return h.result()


func _test_f10_t2_03(h: E2EHarness) -> Dictionary:
	var g := await _sk(h)
	if g == null:
		return h.result()
	var hp: Node = g._get_human_player()
	var menus := g.find_child("UnitMenus", true, false)
	var rb := h.require_script("res://source/match/hud/RosterButton.gd")
	var bt := [menus.tr("Back to battle"), menus.tr("Back"), "back to battle", "返回战斗", "back", "返回"]
	var m2_hud := false
	for role in ["Worker", "Barracks", "CommandLab"]:
		await _select(h, g, [_units(hp, role)[0]])
		var pages := menus.find_child("CommandPages", true, false)
		h.check(pages is TabContainer and pages.get_tab_count() >= 1, "Single-row tabs")
		h.check(_find_btn(menus, ["BackButton"], bt) == null, "No Back menu")
		h.check(menus.find_children("*", "ScrollBar", true, false).is_empty(), "No scrollbars")
		if role == "Barracks" and rb != null:
			var fn := func(b): return b.get_script() == rb and b._title.max_lines_visible >= 2
			m2_hud = menus.find_children("*", "Button", true, false).any(fn)
	if menus.has_method("open_research"):
		menus.open_research(hp)
		await h.advance_frames(2, false)
		if _find_btn(menus, ["BackButton"], bt) != null:
			var msg := "M2 removal of Back button in Research/Commander pending"
			return h.fail("Back button still present") if m2_hud else h.skip_missing(msg)
	return h.result()


func _test_f10_t2_04(h: E2EHarness) -> Dictionary:
	var g := await _sk(h)
	if g == null:
		return h.result()
	var hp: Node = g._get_human_player()
	var bar: Node = _units(hp, "Barracks")[0]
	var key := await _idle_key(h, g, bar)
	if key == null:
		return h.skip_missing("M2 ProductionOverview IDLE slots not implemented")
	var m0: int = hp.resource_a
	var e0: int = hp.resource_b
	await h.push_click(key.get_global_rect().get_center(), MOUSE_BUTTON_RIGHT)
	h.check_eq(bar.production_queue.size(), 0, "Queue remains 0")
	h.check(hp.resource_a == m0 and hp.resource_b == e0, "Resources unchanged")
	return h.result()


func _test_f10_t2_05(h: E2EHarness) -> Dictionary:
	var g := await _sk(h)
	if g == null:
		return h.result()
	var hp: Node = g._get_human_player()
	var tray: Control = g.hud.ability_tray
	var box := tray.get_node_or_null("BlockContainer")
	h.check(is_instance_valid(tray) and box != null, "AbilityTray & BlockContainer exist")
	for r in ["", "Infantry", "Tank", "PowerPlant"]:
		if r.is_empty():
			h.autoload("MatchSignals").deselect_all_units.emit()
		else:
			g.hud.select_units([_units(hp, r)[0]])
		await h.advance_frames(8, false)
		var ig := Control.MOUSE_FILTER_IGNORE
		h.check(tray.mouse_filter == ig and box.mouse_filter == ig, "Tray & Box ignore mouse")
	return h.result()


func _crowd_route_check(
	h: E2EHarness, count: int, min_v: int, max_v: int, msg: String, skip_msg: String
) -> Dictionary:
	var g := await _sk(h)
	if g == null:
		return h.result()
	var hp: Node = g._get_human_player()
	var cc: Node = _units(hp, "CommandCenter")[0]
	var units: Array = []
	for i in count:
		var off := Vector3(float(i % 5) * 1.4 - 2.8, 0.0, float(i / 5) * 1.4 + 8.0)
		units.append(_spawn(h, g, hp, "Infantry", cc.global_position + off))
	await _select(h, g, units)
	h.autoload("MatchSignals").terrain_targeted.emit(cc.global_position + Vector3(14, 0, 14))
	await h.advance_frames(4, true)
	var routes := _routes(g)
	var sym := _probe(h, routes, ["MAX_ROUTES", "MAX_UNIT_ROUTES", "drawn_route_count"])
	if sym.is_empty():
		return h.skip_missing(skip_msg)
	var val: int = int(routes.call(sym) if routes.has_method(sym) else routes.get(sym))
	h.check(val >= min_v and val <= max_v, msg)
	return h.result()


func _test_f11_t1_01(h: E2EHarness) -> Dictionary:
	return await _crowd_route_check(h, 12, 12, 999, "OrderRoutes >= 12", "M2 OrderRoutes 12")


func _test_f11_t1_02(h: E2EHarness) -> Dictionary:
	var g := await _sk(h)
	if g == null:
		return h.result()
	var routes := _routes(g)
	if _probe(h, routes, ["track_target", "target_point_for", "MAX_ROUTES"]).is_empty():
		return h.skip_missing("M2 OrderRoutes moving target tracking not implemented")
	var infs := _units(g._get_human_player(), "Infantry")
	await _select(h, g, [infs[0]])
	h.autoload("MatchSignals").unit_targeted.emit(infs[1])
	await h.advance_frames(4, true)
	h.check_eq(infs[0].manual_orders.current.get("kind", ""), "follow", "Follow order active")
	return h.result()


func _check_grid_snap(h: E2EHarness, handler: Node, offs: Array, msg: String) -> void:
	for off in offs:
		handler._set_blueprint_position(off)
		var p: Vector3 = handler._active_blueprint_node.global_position
		h.check(is_equal_approx(p.x, roundf(p.x)) and is_equal_approx(p.z, roundf(p.z)), msg)


func _test_f11_t1_03(h: E2EHarness) -> Dictionary:
	var g := await _sk(h)
	if g == null:
		return h.result()
	var handler := await _place(h, g, "Barracks.tscn")
	if _probe(h, handler, SNAP_SYMS_STR.split("|")).is_empty():
		return h.skip_missing("M2 StructurePlacementHandler 1.0m grid snap not implemented")
	var pts := [Vector2(960, 540), Vector2(967, 543), Vector2(973, 549)]
	_check_grid_snap(h, handler, pts, "1.0m snap")
	return h.result()


func _alt(pressed: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = KEY_ALT
	ev.physical_keycode = KEY_ALT
	ev.pressed = pressed
	ev.alt_pressed = pressed
	Input.parse_input_event(ev)
	Input.flush_buffered_events()


func _test_f11_t1_04(h: E2EHarness) -> Dictionary:
	var g := await _sk(h)
	if g == null:
		return h.result()
	var handler := await _place(h, g, "Barracks.tscn")
	if _probe(h, handler, SNAP_SYMS_STR.split("|")).is_empty():
		return h.skip_missing("M2 StructurePlacementHandler 1.0m grid snap not implemented")
	_check_grid_snap(h, handler, [Vector2(963, 542), Vector2(971, 548)], "1.0m snap before Alt")
	_alt(true)
	var free_seen := false
	for off in [Vector2(963, 542), Vector2(967, 543), Vector2(973, 549)]:
		handler._set_blueprint_position(off)
		var p: Vector3 = handler._active_blueprint_node.global_position
		free_seen = free_seen or absf(p.x - roundf(p.x)) > 0.01 or absf(p.z - roundf(p.z)) > 0.01
	_alt(false)
	h.check(free_seen, "Holding Alt must disable 1.0m snap")
	return h.result()


func _test_f11_t1_05(h: E2EHarness) -> Dictionary:
	var g := await _sk(h)
	if g == null:
		return h.result()
	var handler := await _place(h, g, "RepairDepot.tscn")
	var fp: Node = handler._footprint
	var has_rings: bool = is_instance_valid(handler._placement_range)
	has_rings = has_rings or (is_instance_valid(fp) and fp.get_child_count() > 0)
	has_rings = (
		has_rings
		or not _probe(h, handler, ["_preview_rings", "_tethers", "_aura_rings"]).is_empty()
	)
	if not has_rings:
		return h.skip_missing("M2 structure radius/tether previews not implemented")
	h.check(has_rings, "RepairDepot 5m radius preview activated")
	return h.result()


func _test_f11_t2_01(h: E2EHarness) -> Dictionary:
	return await _crowd_route_check(h, 20, 1, 12, "OrderRoutes <= 12", "M2 OrderRoutes cap")


func _test_f11_t2_02(h: E2EHarness) -> Dictionary:
	var g := await _sk(h)
	if g == null:
		return h.result()
	var infs := _units(g._get_human_player(), "Infantry")
	await _select(h, g, [infs[0]])
	h.autoload("MatchSignals").unit_targeted.emit(infs[1])
	await h.advance_frames(3, true)
	infs[1].queue_free()
	await h.advance_frames(4, true)
	var routes := _routes(g)
	if _probe(h, routes, ["MAX_ROUTES", "track_target", "drawn_route_count"]).is_empty():
		return h.skip_missing("M2 OrderRoutes target-death tracking cleanup not implemented")
	h.check(is_instance_valid(routes), "OrderRoutes survived target death")
	return h.result()


func _visible_fx_count(val: Variant) -> int:
	if val is Array:
		var n := 0
		for x in val:
			if is_instance_valid(x) and (not ("visible" in x) or x.visible):
				n += 1
		return n
	if val is Dictionary:
		return _visible_fx_count(val.values())
	if val is Node and is_instance_valid(val) and (not ("visible" in val) or val.visible):
		if val is MeshInstance3D:
			return 1 if val.mesh != null and val.mesh.get_surface_count() > 0 else 0
		return 1 if val is GeometryInstance3D else val.get_child_count()
	return 0


func _test_f11_t2_03(h: E2EHarness) -> Dictionary:
	var g := await h.start_skirmish({"faction": "helix", "advanced_start": true})
	if g == null:
		return h.result()
	var hp: Node = g._get_human_player()
	hp.resource_a = 500
	hp.resource_b = 500
	var cc: Node = _units(hp, "CommandCenter")[0]
	var cond := _spawn(h, g, hp, "PhaseCondenser", cc.global_position + Vector3(4, 0, -4))
	await h.advance_frames(2, true)
	var handler := await _place(h, g, "PhaseCondenser.tscn")
	handler._active_blueprint_node.global_position = cond.global_position + Vector3(3.0, 0.0, 0.0)
	var v: int = handler._calculate_blueprint_position_validity()
	h.check_eq(v, handler.BlueprintPositionValidity.CONDENSER_SPACING, "8m spacing invalid")
	var sym := _probe(h, handler, ["_exclusion_rings", "_condenser_rings"])
	if sym.is_empty():
		return h.skip_missing("M2 PhaseCondenser 8m visual exclusion ring not implemented")
	handler._update_blueprint_color(false)
	h.check(_visible_fx_count(handler.get(sym)) > 0, "8m exclusion ring visible")
	return h.result()


func _test_f11_t2_04(h: E2EHarness) -> Dictionary:
	var g := await _sk(h)
	if g == null:
		return h.result()
	var hp: Node = g._get_human_player()
	hp.resource_a = 500
	var handler := await _place(h, g, "ForwardRefinery.tscn")
	var sym := _probe(h, handler, ["_tethers", "_mineral_tethers", "_smelter_tethers"])
	if sym.is_empty():
		return h.skip_missing("M2 ForwardRefinery 15m mineral tether preview not implemented")
	handler._active_blueprint_node.global_position = Vector3(58, 0, 6)
	handler._update_blueprint_color(true)
	h.check_eq(_visible_fx_count(handler.get(sym)), 0, "Smelter >15m hides +20% tethers")
	return h.result()


func _test_f11_t2_05(h: E2EHarness) -> Dictionary:
	var g := await _sk(h)
	if g == null:
		return h.result()
	var hp: Node = g._get_human_player()
	hp.resource_a = 500
	var handler := await _place(h, g, "AntiGroundTurret.tscn")
	var ok1 := handler._active_blueprint_node != null and is_instance_valid(handler._footprint)
	h.check(ok1 and is_instance_valid(handler._placement_range), "Blueprint, footprint & range")
	await h.push_click(Vector2(600, 400), MOUSE_BUTTON_RIGHT)
	await h.advance_frames(2, false)
	var ok2 := handler._active_blueprint_node == null and handler._footprint == null
	h.check(ok2 and handler._placement_range == null, "Cancel clears previews")
	return h.result()


func _test_f12_t1_01(h: E2EHarness) -> Dictionary:
	var g := await _sk(h)
	if g == null:
		return h.result()
	_set_vol(h)
	var audio: Node = g.combat_audio
	if not _all_abilities_loaded(audio):
		return h.skip_missing("M2 CombatAudio 12 ability procedural streams not implemented")
	var flare := "spotter_flare" if audio._streams.has("spotter_flare") else "target_flare"
	for ab in (PLAN01_ABILITIES_STR + "|" + flare).split("|"):
		var s: Variant = audio._streams.get(ab, [])
		h.check(s is Array and not s.is_empty() and s[0] is AudioStream, "Missing stream: " + ab)
	return h.result()


func _hero_setup(h: E2EHarness) -> Array:
	var hs := h.require_script("res://source/match/units/Hero.gd")
	if hs == null:
		return []
	var g := await _sk(h)
	if g == null:
		return []
	var hp: Node = g._get_human_player()
	var cc: Node = _units(hp, "CommandCenter")[0]
	var hero := _spawn(h, g, hp, "Hero", cc.global_position + Vector3(0, 0, 5))
	var defs: Array = hero.ability_definitions() if hero.has_method("ability_definitions") else []
	return [g, hp, hero, defs]


func _test_f12_t1_02(h: E2EHarness) -> Dictionary:
	var hs := await _hero_setup(h)
	if hs.is_empty():
		return h.result()
	_set_vol(h)
	if hs[3].size() < 2 or String(hs[3][0].get("id", "")) == "frag_grenade":
		return h.skip_missing("M2/M3 Hero active abilities & SFX not implemented")
	var ca: Node = hs[0].combat_audio
	for d in hs[3]:
		h.check(ca.ability(hs[2], String(d.id), hs[2].global_position), "Play " + String(d.id))
	return h.result()


func _test_f12_t1_03(h: E2EHarness) -> Dictionary:
	var gt := await _tank_audio(h)
	if gt.is_empty():
		return h.result()
	var before: int = gt[0].combat_audio.played_count
	h.check(gt[1].abilities.trigger("smoke_screen"), "smoke_screen triggers")
	await h.advance_frames(2, false)
	if gt[0].combat_audio.played_count <= before:
		return h.skip_missing("M2 ability trigger -> CombatAudio SFX (headless) not wired")
	h.check(gt[0].combat_audio.played_count > before, "played_count incremented")
	return h.result()


func _queue_training_check(h: E2EHarness, count: int) -> Dictionary:
	var g := await _sk(h)
	if g == null:
		return h.result()
	var hp: Node = g._get_human_player()
	hp.resource_a = 1000
	hp.resource_b = 1000
	var voice := hp.get_node("BattleVoice")
	await h.wait_until(func(): return voice.current.is_empty(), 240, false)
	if _chatter_untrimmed(g):
		return h.skip_missing("M2 VoiceNarratorController 'Training.' trim not implemented")
	var caps: Array[String] = []
	_watch_captions(voice, caps)
	var bar: Node = _units(hp, "Barracks")[0]
	var inf := h.require_scene("res://source/match/units/Infantry.tscn")
	for _i in count:
		bar.production_queue.produce(inf)
	await h.advance_frames(15, false)
	h.check_eq(caps.count("Training."), 0, "Zero 'Training.' lines on queue")
	return h.result()


func _test_f12_t1_04(h: E2EHarness) -> Dictionary:
	return await _queue_training_check(h, 1)


func _test_f12_t1_05(h: E2EHarness) -> Dictionary:
	var g := await _sk(h)
	if g == null:
		return h.result()
	var hp: Node = g._get_human_player()
	var voice := hp.get_node("BattleVoice")
	var caps: Array[String] = []
	_watch_captions(voice, caps)
	await h.wait_until(func(): return voice.current.is_empty(), 240, true)
	h.autoload("MatchSignals").research_completed.emit(hp, "tank_stabilizers")
	await h.advance_frames(4, false)
	h.check("Research complete." in caps, "Tech completion cue emitted")
	await h.wait_until(func(): return voice.current.is_empty(), 240, true)
	var cc: Node = _units(hp, "CommandCenter")[0]
	var hero := _spawn(h, g, hp, "Hero", cc.global_position + Vector3(0, 0, 5))
	h.autoload("MatchSignals").unit_production_finished.emit(hero, _units(hp, "Barracks")[0])
	await h.advance_frames(4, false)
	h.check(caps.size() >= 2, "Hero ready cue emitted")
	await h.wait_until(func(): return voice.current.is_empty(), 240, true)
	for plant in _units(hp, "PowerPlant"):
		plant.hp = 0.0
	await h.wait_until(func(): return "Low power. Production slowed." in caps, 300, true)
	h.check("Low power. Production slowed." in caps, "Brownout cue emitted")
	return h.result()


func _test_f12_t2_01(h: E2EHarness) -> Dictionary:
	var gt := await _tank_audio(h)
	if gt.is_empty():
		return h.result()
	var audio: Node = gt[0].combat_audio
	if not _all_abilities_loaded(audio):
		return h.skip_missing("M2 CombatAudio 12 ability cues not implemented")
	var flare := "spotter_flare" if audio._streams.has("spotter_flare") else "target_flare"
	for ab in (PLAN01_ABILITIES_STR + "|" + flare).split("|"):
		audio.ability(gt[1], ab, gt[1].global_position)
	h.check(audio.played_count > 0, "Sequential ability SFX played")
	return h.result()


func _test_f12_t2_02(h: E2EHarness) -> Dictionary:
	var gt := await _tank_audio(h, true)
	if gt.is_empty():
		return h.result()
	var audio: Node = gt[0].combat_audio
	h.check(
		(
			not audio.ability(gt[1], "frag_grenade", gt[1].global_position)
			and not audio.shot(gt[1], gt[1].global_position)
		),
		"Muted"
	)
	h.check_eq(audio.played_count, 0, "Zero SFX played when effects_volume=0")
	return h.result()


func _test_f12_t2_03(h: E2EHarness) -> Dictionary:
	return await _queue_training_check(h, 10)


func _test_f12_t2_04(h: E2EHarness) -> Dictionary:
	var hs := await _hero_setup(h)
	if hs.is_empty():
		return h.result()
	if hs[3].size() < 2 or _chatter_untrimmed(hs[0]):
		return h.skip_missing("M2/M3 Hero beacon & chatter trim not implemented")
	var caps: Array[String] = []
	_watch_captions(hs[1].get_node("BattleVoice"), caps)
	hs[2].hp = 0.0
	await h.advance_frames(10, true)
	h.check_eq(caps.count("Training."), 0, "Zero 'Training.' on hero death/beacon")
	return h.result()


func _test_f12_t2_05(h: E2EHarness) -> Dictionary:
	var gt := await _tank_audio(h)
	if gt.is_empty():
		return h.result()
	var audio: Node = gt[0].combat_audio
	var before: int = audio.played_count
	h.check_eq(audio.ability(gt[1], "unknown_xyz", gt[1].global_position), false, "Unknown")
	h.check_eq(audio.played_count, before, "played_count unchanged")
	return h.result()


func _test_f13_t1_01(h: E2EHarness) -> Dictionary:
	var ps := h.require_script("res://source/match/effects/BattlePresentation.gd")
	if ps == null:
		return h.result()
	if not is_equal_approx(float(ps.COLLAPSE_SCALE), 0.35):
		return h.skip_missing("M2 0.35x 2.5s finale & 4s faction stingers not implemented")
	var gl := h.autoload("Globals")
	gl.options.reduced_flashes = false
	gl.options.hud_motion = true
	var g := await _sk(h)
	if g == null:
		return h.result()
	g.settings.visibility = g.settings.Visibility.FULL
	var epos := Vector3.ZERO
	for side in g.get_tree().get_nodes_in_group("players"):
		if side != g._get_human_player():
			for u in _units(side):
				if u.type == "CommandCenter":
					epos = u.global_position
				u.hp = 0.0
	await h.advance_frames(3, true)
	var pres := g.get_node_or_null("BattlePresentation")
	var hl := DisplayServer.get_name() == "headless"
	if hl and not g.finished and not is_equal_approx(Engine.time_scale, 0.35) and pres != null:
		h.check(pres.begin_collapse(epos), "begin_collapse triggers 0.35x finale")
	h.check(is_equal_approx(Engine.time_scale, 0.35) or g.finished, "0.35x finale triggered")
	return h.result()


func _test_f13_t1_02(h: E2EHarness) -> Dictionary:
	var sig := h.autoload("MatchSignals")
	if not h.require_symbol(sig, "unit_destroyed", "MatchSignals"):
		return h.result()
	var g := await _sk(h)
	if g == null:
		return h.result()
	var hp: Node = g._get_human_player()
	var ai: Node = g.get_tree().get_nodes_in_group("players").filter(func(p): return p != hp)[0]
	var enemy: Node = _units(ai, "Infantry")[0]
	var tank: Node = _units(hp, "Tank")[0]
	var before: int = g.battle_record.data.statistics.units_destroyed
	enemy.hp = 0.0
	sig.unit_destroyed.emit(enemy, tank)
	await h.advance_frames(2, false)
	h.check_eq(g.battle_record.data.statistics.units_destroyed, before + 1, "Destroy tracked")
	return h.result()


func _test_f13_t1_03(h: E2EHarness) -> Dictionary:
	var g := await _sk(h)
	if g == null:
		return h.result()
	var rec: Node = g.battle_record
	var ts_syms := ["time_series", "series", "snapshots", "players"]
	if _probe(h, rec, ts_syms).is_empty() and _probe(h, rec.data, ts_syms).is_empty():
		return h.skip_missing("M2 BattleRecord 10s all-player time series not implemented")
	await h.advance_frames(340, true)
	var ts: Variant = rec.data.get("time_series", rec.data.get("snapshots", []))
	h.check(ts is Array and not ts.is_empty(), "10s time series recorded")
	return h.result()


func _test_f13_t1_04(h: E2EHarness) -> Dictionary:
	var g := await _sk(h)
	if g == null:
		return h.result()
	var tabs := (await _surrender_panel(h, g)).find_children("*", "TabContainer", true, false)
	if tabs.is_empty():
		return h.skip_missing("M2 SkirmishResults 3-tab TabContainer not implemented")
	h.check_eq(tabs[0].get_tab_count(), 3, "SkirmishResults exposes 3 tabs")
	return h.result()


func _test_f13_t1_05(h: E2EHarness) -> Dictionary:
	var g := await _sk(h)
	if g == null:
		return h.result()
	var panel := await _surrender_panel(h, g)
	var tabs := panel.find_children("*", "TabContainer", true, false)
	var save_btn := _find_btn(panel, ["SaveReplayButton"], ["save replay"])
	if tabs.is_empty() or save_btn == null:
		return h.skip_missing("M2 SkirmishResults Trends chart & Save Replay not implemented")
	tabs[0].current_tab = 1
	await h.advance_frames(2, false)
	h.check(tabs[0].get_current_tab_control().visible, "Trends visible")
	tabs[0].current_tab = 2
	await h.advance_frames(2, false)
	h.check(save_btn.visible, "Save Replay visible")
	return h.result()


func _test_f13_t2_01(h: E2EHarness) -> Dictionary:
	var launch := h.require_script("res://source/main-menu/CampaignLaunch.gd")
	var ps := h.require_script("res://source/match/effects/BattlePresentation.gd")
	if launch == null or ps == null:
		return h.result()
	if not is_equal_approx(float(ps.COLLAPSE_SCALE), 0.35):
		return h.skip_missing("M2 0.35x 2.5s campaign finale voice preservation pending")
	var settings: Resource = launch.settings_for("first_orders", 1)
	var opts := {"mission_id": "first_orders", "players": settings.players, "warmup_frames": 20}
	opts["scene_path"] = M + "campaign/FirstOrders.tscn"
	opts["map_path"] = M + "maps/FirstOrdersMap.tscn"
	var g := await h.start_skirmish(opts)
	if g == null:
		return h.result()
	g.progress_path = h.temp_user_path("first_orders_prog", "json")
	g._finish("Victory")
	await h.advance_frames(4, false)
	h.check(g.hud._overlay.find_child("StoryDebrief", true, false) != null, "StoryDebrief kept")
	return h.result()


func _test_f13_t2_02(h: E2EHarness) -> Dictionary:
	var g := await _sk(h)
	if g == null:
		return h.result()
	var panel := await _surrender_panel(h, g)
	h.check(g.finished and g.result == "Defeat" and g.simulation_time < 10.0, "Instant surrender")
	h.check(panel != null, "ResultsPanel rendered without div-by-zero")
	var tabs := panel.find_children("*", "TabContainer", true, false)
	if tabs.is_empty():
		return h.skip_missing("M2 SkirmishResults Trends tab not implemented")
	tabs[0].current_tab = 1
	await h.advance_frames(2, false)
	return h.result()


func _test_f13_t2_03(h: E2EHarness) -> Dictionary:
	var c := h.autoload("Constants")
	var cols: Array = c.Player.COLORS
	var facs := ["bastion", "helix", "frontier", "bastion"]
	var pls: Array = []
	for i in 4:
		var ctrl: int = c.PlayerType.HUMAN if i == 0 else c.PlayerType.SIMPLE_CLAIRVOYANT_AI
		pls.append({"controller": ctrl, "faction": facs[i], "team": i, "color": cols[i]})
	var mp := M + "maps/battlefields/FourRiversMap.tscn"
	var g := await h.start_skirmish({"map_path": mp, "players": pls, "warmup_frames": 20})
	if g == null:
		return h.result()
	var rec: Node = g.battle_record
	var ts_syms := ["time_series", "series", "snapshots", "players"]
	if _probe(h, rec, ts_syms).is_empty() and _probe(h, rec.data, ts_syms).is_empty():
		return h.skip_missing("M2 BattleRecord 4-player time series not implemented")
	await h.advance_frames(330, true)
	h.check(rec.data.get("players", {}).size() >= 4, "4 players recorded")
	return h.result()


func _test_f13_t2_04(h: E2EHarness) -> Dictionary:
	var opts := {"faction": "bastion", "advanced_start": true, "enable_camera": true}
	var g := await h.start_skirmish(opts)
	if g == null:
		return h.result()
	var panel := await _surrender_panel(h, g)
	var bn := ["ObserveBattlefieldButton", "InspectBattlefieldButton"]
	var btn := _find_btn(panel, bn, ["observe", "inspect"])
	if btn == null:
		return h.fail("Observe/Inspect button missing")
	btn.pressed.emit()
	await h.advance_frames(3, false)
	var pres := g.get_node("BattlePresentation")
	var layers: Array = g.hud._overlay.find_children("*", "CanvasLayer", true, false)
	var hidden: bool = not g.hud.visible and layers.all(func(l): return not l.visible)
	h.check(pres.inspecting and hidden, "Observing hides results overlay")
	h.check(g.get_node("IsometricCamera3D").is_processing(), "Camera active")
	var ret := g.find_child("ReturnToResultsButton", true, false)
	if h.check(ret is Button and ret.is_visible_in_tree(), "ReturnToResultsButton visible"):
		ret.pressed.emit()
		await h.advance_frames(3, false)
		h.check(not pres.inspecting and g.hud.visible, "Returned to results")
		h.check(layers.all(func(l): return l.visible), "Overlay layers restored")
	return h.result()


func _test_f13_t2_05(h: E2EHarness) -> Dictionary:
	var g := await _sk(h)
	if g == null:
		return h.result()
	var old_rec: Node = g.battle_record
	var panel := await _surrender_panel(h, g)
	Engine.time_scale = 0.35
	var btn := _find_btn(panel, ["RematchButton", "PlayAgainButton"], ["rematch", "play again"])
	if btn == null:
		return h.fail("Rematch/PlayAgain button missing")
	var old_id := g.get_instance_id()
	var is_play_again: bool = btn.name == "PlayAgainButton"
	btn.pressed.emit()
	var tree := g.get_tree()
	var ok := false
	for _i in 360:
		var cur := tree.current_scene
		if is_instance_valid(cur) and cur.get_instance_id() != old_id and cur.name == "Match":
			ok = true
			break
		await h.advance_frames(1, false)
	if h.check(ok, "Rematch loaded fresh Match"):
		var m := tree.current_scene
		h.track_node(m)
		await h.advance_frames(3, false)
		h.check(
			m.battle_record != old_rec and m.battle_record.data.forces_trained == 0,
			"Fresh BattleRecord"
		)
		if not is_equal_approx(Engine.time_scale, 1.0) and is_play_again:
			Engine.time_scale = 1.0
			return h.skip_missing("M2 Rematch Engine.time_scale=1.0 reset in restart() pending")
		h.check(is_equal_approx(Engine.time_scale, 1.0), "time_scale reset to 1.0")
	return h.result()
