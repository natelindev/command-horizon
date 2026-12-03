extends RefCounted

const BattleTheme = preload("res://source/match/hud/BattleTheme.gd")
const Difficulty = preload("res://source/match/players/skirmish-ai/SkirmishDifficulty.gd")


class TrendsChart:
	extends Control

	var series: Array = []
	var metric: String = "army_value"
	var title_text: String = ""

	func _init(p_series: Array, p_metric: String, p_title: String):
		series = p_series
		metric = p_metric
		title_text = p_title
		custom_minimum_size = Vector2(360, 190)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		size_flags_vertical = Control.SIZE_EXPAND_FILL

	func _draw() -> void:
		var rect := Rect2(Vector2.ZERO, size)
		draw_rect(rect, Color(0.05, 0.07, 0.09, 0.88), true)
		draw_rect(rect, Color(0.28, 0.36, 0.42, 0.75), false, 1.5)
		var font = BattleTheme.display_font()
		draw_string(font, Vector2(12, 20), title_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, BattleTheme.IVORY)
		var pad := Rect2(Vector2(44, 34), Vector2(maxf(20.0, size.x - 62.0), maxf(20.0, size.y - 60.0)))
		for i in 4:
			var y = pad.position.y + pad.size.y * float(i) / 3.0
			draw_line(
				Vector2(pad.position.x, y),
				Vector2(pad.end.x, y),
				Color(0.32, 0.40, 0.46, 0.30),
				1.0
			)
		if series.is_empty():
			draw_string(
				font,
				pad.get_center() + Vector2(-60, 4),
				tr("No timeline samples yet."),
				HORIZONTAL_ALIGNMENT_LEFT,
				-1,
				12,
				BattleTheme.MUTED
			)
			return
		var max_t := 1.0
		var max_v := 1.0
		var player_ids: Array = []
		for snap in series:
			max_t = maxf(max_t, float(snap.get("time", 0.0)))
			var pls: Dictionary = snap.get("players", {})
			for pid in pls:
				if pid not in player_ids:
					player_ids.append(pid)
				max_v = maxf(max_v, float(pls[pid].get(metric, 0.0)))
		draw_string(
			font,
			Vector2(6, pad.position.y + 10),
			str(roundi(max_v)),
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			10,
			BattleTheme.MUTED
		)
		draw_string(
			font,
			Vector2(6, pad.end.y),
			"0",
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			10,
			BattleTheme.MUTED
		)
		var max_sec := int(max_t)
		draw_string(
			font,
			Vector2(pad.position.x, pad.end.y + 15),
			"00:00",
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			10,
			BattleTheme.MUTED
		)
		draw_string(
			font,
			Vector2(pad.end.x - 36, pad.end.y + 15),
			"%02d:%02d" % [max_sec / 60, max_sec % 60],
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			10,
			BattleTheme.MUTED
		)
		var legend_x := size.x - 16.0 * float(player_ids.size()) - 12.0
		for p_idx in player_ids.size():
			var pid = player_ids[p_idx]
			var pts := PackedVector2Array()
			var col := BattleTheme.accent()
			for idx in series.size():
				var snap: Dictionary = series[idx]
				var pls: Dictionary = snap.get("players", {})
				if not pls.has(pid):
					continue
				col = pls[pid].get("color", col)
				var t_norm := (
					float(idx) / maxf(1.0, float(series.size() - 1))
					if series.size() > 1
					else 0.5
				)
				var v_norm := clampf(float(pls[pid].get(metric, 0.0)) / max_v, 0.0, 1.0)
				pts.append(
					Vector2(
						pad.position.x + t_norm * pad.size.x,
						pad.end.y - v_norm * pad.size.y
					)
				)
			if pts.size() >= 2:
				draw_polyline(pts, col, 2.4, true)
			elif pts.size() == 1:
				draw_circle(pts[0], 4.0, col)
			draw_rect(Rect2(legend_x + p_idx * 16.0, 10.0, 10.0, 10.0), col, true)


static func build(hud, result):
	var game = hud.get_parent()
	var human = game._get_human_player()
	var presentation = game.get_node_or_null("BattlePresentation")
	if presentation != null:
		presentation.end_collapse()
		if human == null:
			return
		presentation.play_result_stinger(str(result), human.faction)
	if human == null:
		return
	human.get_node("BattleVoice").finish(game.result)
	if game.battle_record != null and game.battle_record.has_method("record_sample"):
		game.battle_record.record_sample()
	if hud._overlay != null:
		hud._overlay.queue_free()
	hud.get_tree().paused = true
	BattleTheme.use_faction(game._get_human_player().faction)
	hud._overlay = Control.new()
	hud._overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud.add_child(hud._overlay)
	var canvas = CanvasLayer.new()
	canvas.layer = 9
	hud._overlay.add_child(canvas)
	var shade = ColorRect.new()
	shade.color = Color(.015, .025, .035, .85)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	canvas.add_child(shade)
	var center = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	canvas.add_child(center)
	var panel = PanelContainer.new()
	panel.name = "ResultsPanel"
	BattleTheme.apply(panel, 24, 20)
	center.add_child(panel)
	var content = VBoxContainer.new()
	content.add_theme_constant_override("separation", 12)
	panel.add_child(content)

	var victory = str(result).ends_with("Victory")
	var defeat = str(result).ends_with("Defeat")
	if hud.has_method("_is_conquest") and hud._is_conquest():
		hud._report_conquest_result("Victory" if victory else "Defeat")
	var accent = (
		BattleTheme.HEALTH_OK
		if victory
		else BattleTheme.SIGNAL_BAD if defeat else BattleTheme.COPPER
	)
	var header = HBoxContainer.new()
	header.add_theme_constant_override("separation", 18)
	content.add_child(header)
	_icon(header, "stance" if victory else "alerts", 40, accent)
	var headings = VBoxContainer.new()
	headings.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(headings)
	_label(headings, hud.tr("BATTLE REPORT"), 13, BattleTheme.accent())
	var title = _label(
		headings, hud.tr("Victory" if victory else "Defeat" if defeat else str(result)), 36, accent
	)
	title.theme_type_variation = "HudHeading"
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var context = _label(
		headings,
		hud.tr("MISSION DEBRIEF" if hud._is_campaign() else "COMBAT DEBRIEF"),
		13,
		BattleTheme.MUTED
	)
	if " · " in str(result):
		context.text = hud.tr(str(result).split(" · ")[0])
	context.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	var record = game.battle_record
	var data = record.data
	var kills := int(data.statistics.units_destroyed) + int(data.statistics.structures_destroyed)
	var losses := int(data.forces_lost) + int(data.engineers_lost) + int(data.structures_lost)
	var kd_ratio := float(kills) / maxf(1.0, float(losses))
	var grade := (
		"S"
		if victory and kd_ratio >= 2.0 and kills >= 3
		else ("A" if victory and kd_ratio >= 1.0 else ("B" if victory or kills > losses else "C"))
	)
	var grade_box = PanelContainer.new()
	grade_box.name = "CommanderGrade"
	grade_box.add_theme_stylebox_override("panel", BattleTheme.socket(14, 8))
	grade_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(grade_box)
	var grade_col = VBoxContainer.new()
	grade_col.alignment = BoxContainer.ALIGNMENT_CENTER
	grade_col.add_theme_constant_override("separation", 0)
	grade_box.add_child(grade_col)
	var grade_lbl = _label(grade_col, grade, 28, accent)
	grade_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	grade_lbl.add_theme_font_override("font", BattleTheme.numeral_font())
	var grade_cap = _label(grade_col, hud.tr("GRADE"), 10, BattleTheme.MUTED)
	grade_cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	var tabs = TabContainer.new()
	tabs.name = "ResultsTabs"
	tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(tabs)

	# --- TAB 0: OVERVIEW ---
	var overview_tab = ScrollContainer.new()
	overview_tab.name = hud.tr("Overview")
	overview_tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	overview_tab.size_flags_vertical = Control.SIZE_EXPAND_FILL
	overview_tab.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	overview_tab.get_v_scroll_bar().focus_mode = Control.FOCUS_ALL
	overview_tab.get_v_scroll_bar().custom_step = 36
	tabs.add_child(overview_tab)

	var body = VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 14)
	overview_tab.add_child(body)
	var owner = game._get_human_player()
	var roster = final_roster(game)
	var overview = GridContainer.new()
	overview.name = "ResultOverview"
	overview.columns = 4
	overview.add_theme_constant_override("h_separation", 12)
	overview.add_theme_constant_override("v_separation", 12)
	body.add_child(overview)
	for entry in [
		["Battle duration", record._clock(game.simulation_time), "pause"],
		["Enemy units destroyed", data.statistics.units_destroyed, "attack"],
		["Units produced", data.forces_trained + data.engineers_trained, "plan"],
		["Surviving units", roster.forces + roster.engineers, "stance"]
	]:
		var box = _card(overview)
		var row = HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		box.add_child(row)
		_icon(row, entry[2], 24, BattleTheme.accent())
		var value = _label(row, str(entry[1]), 30, BattleTheme.IVORY)
		value.add_theme_font_override("font", BattleTheme.numeral_font())
		var caption = _label(box, hud.tr(entry[0]), 13, BattleTheme.MUTED)
		caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	var statistics = GridContainer.new()
	statistics.name = "Statistics"
	statistics.columns = 2
	statistics.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	statistics.add_theme_constant_override("h_separation", 16)
	statistics.add_theme_constant_override("v_separation", 16)
	body.add_child(statistics)
	var difficulty = "—"
	var opponents = game.get_tree().get_nodes_in_group("players").filter(
		func(player): return player != owner
	)
	if not opponents.is_empty():
		difficulty = hud.tr(Difficulty.name_of(opponents[0].difficulty))
	var groups = [
		[
			"COMBAT",
			"attack",
			[
				["Enemy units destroyed", data.statistics.units_destroyed, "attack"],
				["Enemy buildings destroyed", data.statistics.structures_destroyed, "sites"],
				["Combat units lost", data.forces_lost, "alerts"],
				["Engineers lost", data.engineers_lost, "recover"],
				["Kill / Loss ratio", "%.2f" % kd_ratio, "stance"],
				["AI difficulty", difficulty, "stance"]
			]
		],
		[
			"FORCES",
			"stance",
			[
				["Combat units trained", data.forces_trained, "plan"],
				["Engineers trained", data.engineers_trained, "recover"],
				["Combat units surviving", roster.forces, "hold"],
				["Engineers surviving", roster.engineers, "recover"],
				["Army capacity used", owner.population(), "stance"]
			]
		],
		[
			"ECONOMY",
			"cargo",
			[
				["Materials mined", data.statistics.materials, "cargo"],
				["Electronics mined", data.statistics.electronics, "tech"],
				["Materials remaining", owner.resource_a, "cargo"],
				["Electronics remaining", owner.resource_b, "tech"],
				[
					"Resources mined / min",
					roundi(
						(
							(data.statistics.materials + data.statistics.electronics)
							* 60.0
							/ maxf(1.0, game.simulation_time)
						)
					),
					"return"
				]
			]
		],
		[
			"BASE & TECHNOLOGY",
			"sites",
			[
				["Buildings completed", data.statistics.structures_built, "sites"],
				["Buildings surviving", roster.structures, "hold"],
				["Completed buildings lost", data.structures_lost, "alerts"],
				["Unfinished buildings lost", data.foundations_lost, "plan"],
				[
					"Research completed",
					(
						(owner.technology.completed.size() if owner.technology != null else 0)
						+ int(owner.coordination_unlocked)
					),
					"tech"
				]
			]
		]
	]
	for group in groups:
		var box = _card(statistics)
		var heading = HBoxContainer.new()
		heading.add_theme_constant_override("separation", 10)
		box.add_child(heading)
		_icon(heading, group[1], 22, BattleTheme.accent())
		_label(heading, hud.tr(group[0]), 16, BattleTheme.accent())
		box.add_child(HSeparator.new())
		for entry in group[2]:
			_stat(box, hud.tr(entry[0]), entry[1], entry[2])
	_debrief(body, hud, game)

	# --- TAB 1: TRENDS ---
	var trends_tab = VBoxContainer.new()
	trends_tab.name = hud.tr("Trends")
	trends_tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	trends_tab.size_flags_vertical = Control.SIZE_EXPAND_FILL
	trends_tab.add_theme_constant_override("separation", 12)
	tabs.add_child(trends_tab)
	var series: Array = data.get("time_series", [])
	var charts_row = HBoxContainer.new()
	charts_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	charts_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	charts_row.add_theme_constant_override("separation", 12)
	trends_tab.add_child(charts_row)
	var army_chart = TrendsChart.new(series, "army_value", hud.tr("Army Strength Over Time"))
	army_chart.name = "ArmyTrendsChart"
	charts_row.add_child(army_chart)
	var econ_chart = TrendsChart.new(series, "resources", hud.tr("Economic Reserves Over Time"))
	econ_chart.name = "EconomyTrendsChart"
	charts_row.add_child(econ_chart)

	# --- TAB 2: ACTIONS ---
	var actions_tab = VBoxContainer.new()
	actions_tab.name = hud.tr("Actions")
	actions_tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions_tab.size_flags_vertical = Control.SIZE_EXPAND_FILL
	actions_tab.add_theme_constant_override("separation", 12)
	tabs.add_child(actions_tab)
	var archive_card = _card(actions_tab)
	_label(archive_card, hud.tr("POST-BATTLE ARCHIVE & REPLAY"), 16, BattleTheme.accent())
	var replay_status = _label(
		archive_card,
		hud.tr("Save this match replay permanently or inspect the final battlefield layout."),
		13,
		BattleTheme.MUTED
	)
	replay_status.name = "ReplayStatusLabel"
	replay_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	var next_op = ""
	var next_title = ""
	if hud._is_campaign() and victory:
		var catalog = load("res://source/match/campaign/CampaignCatalog.gd")
		next_op = catalog.next_operation(game.settings.mission_id)
		if not next_op.is_empty():
			next_title = catalog.operations()[next_op].title

	# Persistent action bar visible across all 3 tabs for zero-friction replay saving & rematch.
	var actions = GridContainer.new()
	actions.columns = 3
	actions.add_theme_constant_override("h_separation", 10)
	actions.add_theme_constant_override("v_separation", 10)
	content.add_child(actions)
	var next_btn = null
	if not next_op.is_empty():
		next_btn = _button(
			actions,
			"NextOperationButton",
			hud.tr("Next operation: %s") % hud.tr(next_title),
			"plan",
			func(): hud.continue_campaign_to(next_op)
		)
		next_btn.theme_type_variation = "BattlePrimaryButton"
	elif hud.has_method("_is_conquest") and hud._is_conquest():
		next_btn = _button(
			actions,
			"ConquestReturnButton",
			hud.tr("Return to Conquest Map"),
			"plan",
			hud._back_to_setup
		)
		next_btn.theme_type_variation = "BattlePrimaryButton"
	elif hud._is_campaign() and victory:
		var victory_btn = _button(
			actions,
			"CampaignVictoryButton",
			hud.tr("Campaign Completed! Return to Hub"),
			"stance",
			hud._back_to_setup
		)
		victory_btn.theme_type_variation = "BattlePrimaryButton"
	var rematch = _button(
		actions, "RematchButton", hud.tr("Rematch"), "reverse", func(): game.restart()
	)
	var observe = _button(
		actions,
		"ObserveBattlefieldButton",
		hud.tr("Observe battlefield"),
		"move",
		func(): presentation.inspect_battlefield()
	)
	observe.disabled = presentation == null or not game.finished
	var save_replay = _button(
		actions,
		"SaveReplayButton",
		hud.tr("Save Replay"),
		"cargo",
		Callable()
	)
	save_replay.pressed.connect(
		func():
			var ok_path := _promote_match_replay(game)
			if not ok_path.is_empty():
				save_replay.disabled = true
				save_replay.text = hud.tr("Replay Saved")
				replay_status.text = hud.tr("Replay saved to archive: %s") % ok_path.get_file()
			else:
				replay_status.text = hud.tr("No recorded replay available for this match.")
	)
	_button(
		actions,
		"LoadButton",
		hud.tr("Load saved battle"),
		"return",
		func(): hud.get_node("/root/SaveManager").open_dialog()
	)
	var setup_label = hud._setup_title()
	if hud._is_campaign() and victory:
		setup_label = hud.tr("Command hub (Workshop)")
	_button(actions, "SetupButton", hud.tr(setup_label), "plan", hud._back_to_setup)
	_button(actions, "MainMenuButton", hud.tr("Main menu"), "menu", hud._back_to_menu)
	if is_instance_valid(next_btn):
		next_btn.grab_focus()
	else:
		rematch.grab_focus()
	var viewport = hud.get_viewport()
	var fit = func():
		var available = viewport.get_visible_rect().size
		var target = Vector2(minf(1500, available.x - 40), minf(1000, available.y - 40))
		panel.custom_minimum_size = target
		panel.size = target
		overview.columns = 2 if target.x < 760 else 4
		statistics.columns = 1 if target.x < 650 else 2
		actions.columns = 2 if target.x < 700 else 3
		title.add_theme_font_size_override("font_size", 26 if target.y < 650 else 36)
	fit.call()
	viewport.size_changed.connect(fit)
	panel.tree_exiting.connect(func(): viewport.size_changed.disconnect(fit))


static func _promote_match_replay(game) -> String:
	var src_path := ""
	var recorder = (
		game.get_meta("replay_recorder", null)
		if is_instance_valid(game) and game.has_meta("replay_recorder")
		else (game.get_node_or_null("LocalReplayRecorder") if is_instance_valid(game) else null)
	)
	if is_instance_valid(recorder):
		if recorder.has_method("_finish_recording") and not recorder._finished:
			recorder._finish_recording()
		if "recording_path" in recorder and not String(recorder.recording_path).is_empty():
			src_path = String(recorder.recording_path)
	if src_path.is_empty() or not FileAccess.file_exists(src_path):
		var latest_dir := ProjectSettings.globalize_path("user://replays/latest")
		var d := DirAccess.open(latest_dir)
		if d != null:
			var files := Array(d.get_files()).filter(func(f): return String(f).ends_with(".rtsreplay"))
			files.sort()
			if not files.is_empty():
				src_path = "user://replays/latest/" + String(files[-1])
	if src_path.is_empty() or not FileAccess.file_exists(src_path):
		return ""
	var dest_dir := ProjectSettings.globalize_path("user://replays")
	DirAccess.make_dir_recursive_absolute(dest_dir)
	var dest_path := "user://replays/" + src_path.get_file()
	var err := DirAccess.copy_absolute(
		ProjectSettings.globalize_path(src_path), ProjectSettings.globalize_path(dest_path)
	)
	return dest_path if err == OK else ""


static func final_roster(game):
	var counts = {"forces": 0, "engineers": 0, "structures": 0}
	for unit in game.get_units():
		if (
			unit.player != game._get_human_player()
			or unit.hp == null
			or unit.hp <= 0
			or unit.is_queued_for_deletion()
		):
			continue
		if unit.has_method("is_constructed"):
			if unit.is_constructed():
				counts.structures += 1
		elif unit.movement_speed > 0:
			counts["engineers" if unit.type == "Worker" else "forces"] += 1
	return counts


static func _card(parent):
	var card = MarginContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(card)
	var backdrop = Panel.new()
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	backdrop.add_theme_stylebox_override("panel", BattleTheme.socket(0, 0))
	card.add_child(backdrop)
	var margin = MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 12)
	card.add_child(margin)
	var box = VBoxContainer.new()
	box.add_theme_constant_override("separation", 5)
	margin.add_child(box)
	return box


static func _label(parent, text, size, color):
	var label = Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label


static func _icon(parent, name, size, color):
	var icon = TextureRect.new()
	icon.texture = BattleTheme.icon(name)
	icon.custom_minimum_size = Vector2(size, size)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.modulate = color
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(icon)


static func _stat(parent, text, count, icon):
	var row = HBoxContainer.new()
	row.custom_minimum_size.y = 24
	row.add_theme_constant_override("separation", 10)
	parent.add_child(row)
	_icon(row, icon, 18, BattleTheme.MUTED)
	var label = _label(row, text, 14, BattleTheme.MUTED)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label(row, str(count), 18, BattleTheme.IVORY)


static func _button(parent, name, text, icon, callback):
	var button = Button.new()
	button.name = name
	button.text = text
	button.icon = BattleTheme.icon(icon)
	button.add_theme_constant_override("icon_max_width", 20)
	button.custom_minimum_size.y = 40
	button.add_theme_font_size_override("font_size", 16)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if callback.is_valid():
		button.pressed.connect(callback)
	parent.add_child(button)
	return button


static func _debrief(parent, hud, game):
	var next_step = preload("res://source/match/campaign/OpeningGuidance.gd").debrief(game)
	if not hud._is_campaign() and next_step.is_empty():
		return
	var box = _card(parent)
	box.name = "DebriefScroll"
	if hud._is_campaign():
		_label(box, hud.tr("MISSION DEBRIEF"), 16, BattleTheme.accent())
		var summary = game.result_summary()
		var narration = load("res://source/match/campaign/CampaignNarration.gd")
		var cue = (
			game.settings.mission_id + ".victory" if game.result == "Victory" else "common.defeat"
		)
		var ending = narration.scene(cue, Globals.options.language)
		for line in ending:
			summary += "\n\n" + line.speaker + ": " + line.text
		var hub_state = load("res://source/match/campaign/CampaignHubState.gd").new()
		hub_state.record_debrief(game)
		hub_state.read_state(hub_state.path_for(game))
		if game.settings.mission_id in hub_state.commendations:
			summary += "\n\n" + hud.tr("Preservation commendation earned")
		if game.result == "Victory":
			var progress = load("res://source/match/campaign/CampaignProgress.gd").new()
			var ppath: String = (
				str(game.progress_path)
				if "progress_path" in game and not str(game.progress_path).is_empty()
				else progress.PATH
			)
			var mid: String = str(game.settings.mission_id)
			if mid == "command_horizon":
				var ch: String = (
					str(game.settings.get("campaign_challenge"))
					if "campaign_challenge" in game.settings
					else ""
				)
				progress.record_horizon_victory(ch, ppath)
			elif not mid.is_empty():
				progress.record_operation(mid, ppath)
			progress.read_progress(ppath)
			var fac = game._get_human_player().faction
			var avail = hub_state.points_available(fac, progress)
			var pts_text = "\n\n" + (hud.tr("Campaign Upgrade Points earned: +%d") % 100)
			if game.settings.mission_id in hub_state.commendations:
				pts_text += " " + hud.tr("(+50 Preservation Bonus)")
			pts_text += "\n" + (hud.tr("Total Upgrade Points available: %d") % avail)
			summary += pts_text
		var details = _label(box, hud.tr(summary), 14, BattleTheme.MUTED)
		details.name = "StoryDebrief"
		details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if not next_step.is_empty():
		var advice = _label(
			box, hud.tr("Try next") + "\n" + hud.tr(next_step), 14, BattleTheme.IVORY
		)
		advice.name = "NextStep"
		advice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
