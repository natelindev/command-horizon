extends "res://tests/headless/SaveRestoreEdges.gd"

var _seen = {}
var _latin = RegEx.new()
var _allowed = RegEx.new()
var _keycap = RegEx.new()
var _voice_count = 0


func _ensure_regexes():
	if _latin.is_valid():
		return
	_latin.compile("[A-Za-z]{3,}|\\b[A-Za-z]{2,}\\s+[A-Za-z]{2,}\\b")
	# Product/language names, explicit technical notices, and keybinding hints remain recognizable.
	_allowed.compile(
		(
			"\\b(?:COMMAND HORIZON|OPEN RTS|English|MSAA|HDR|SDR|FSR|Apache|EMP|SAM|"
			+ "VIPER|MBT|VTOL|III)\\b"
			+ "|\\bForward\\+"
			+ "|\\bSoftware / Headless\\b"
			+ "|支持 Windows 和 macOS|Windows 支持手动调整|macOS 请调整显示器亮度"
			+ "|\\[(?:(?:Ctrl|Shift|Alt|Cmd|Meta)\\+)*(?:Up|Down|Left|Right|Home|End|"
			+ "PageUp|PageDown|Insert|Delete|Period|QuoteLeft|Space|Tab|Enter|Esc|Escape|"
			+ "Backspace|F1[0-2]|F[1-9]|[A-Za-z0-9])\\]"
			+ "|(?:(?:Ctrl|Shift|Alt|Cmd|Meta)\\+)+(?:Up|Down|Left|Right|Home|End|"
			+ "PageUp|PageDown|Insert|Delete|Period|QuoteLeft|Space|Tab|Enter|Esc|Escape|"
			+ "Backspace|[A-Za-z0-9]+)?"
			+ "|(?:按住|按)\\s*(?:Shift|Esc|Escape|Tab|Ctrl|Alt|Space|Enter)"
			+ "|(?:Shift|Alt)\\s*\\+\\s*(?:右键|中键)"
			+ "|(?:Esc|Tab|Enter)\\s*(?:取消|保留|关闭|切换|确认)"
			+ "|(?:Up / Down / Left / Right|Space)(?=：)"
		)
	)
	_keycap.compile(
		(
			"^(?:(?:Ctrl|Shift|Alt|Cmd|Meta)\\+)*(?:Up|Down|Left|Right|Home|End|"
			+ "PageUp|PageDown|Insert|Delete|Period|QuoteLeft|Space|Tab|Enter|Esc|Escape|"
			+ "Backspace|Shift|Ctrl|Alt|Cmd|Meta|F1[0-2]|F[1-9]|[A-Za-z0-9])$"
		)
	)


func _run():
	var preferences = root.get_node("Globals").options
	var original = preferences.capture()
	preferences.restore({"language": "zh_CN", "edge_scrolling": false, "screen": 1})
	root.size = Vector2i(1600, 900)
	root.content_scale_size = root.size
	root.get_node("SaveManager").autosaves_enabled = false
	_ensure_regexes()
	for scene_name in ["Main", "World", "Play", "Campaign"]:
		var scene = load("res://source/main-menu/%s.tscn" % scene_name).instantiate()
		root.add_child(scene)
		await _frames(5)
		_scan(scene)
		if scene_name == "Main":
			var dialog = root.get_node("Globals").open_settings()
			await _frames(3)
			_scan(dialog)
			dialog._finish(false)
			await _frames(3)
		scene.queue_free()
		await _frames(3)
	var factions = ["bastion", "helix", "frontier"]
	var maps = ["AlpineRelay", "IndustrialCrossroads", "battlefields/AlpineRelayMap"]
	for index in factions.size():
		await _skirmish(factions[index], "res://source/match/maps/%s.tscn" % maps[index])
		for side in get_nodes_in_group("players"):
			side.set_process(false)
		paused = true
		for locale in ["en", "zh_CN"]:
			TranslationServer.set_locale(locale)
			await _frames(3)
			var markers = game.find_child("RelayMarkers", true, false)
			_check(markers != null, "Relay marker fixture missing")
			if markers != null:
				for marker in markers._markers:
					_check(
						(
							marker.label.text
							== "◆  " + str(TranslationServer.translate(marker.relay.label_title))
						),
						"Relay locator did not update after language switch: " + locale
					)
		paused = false
		_scan(game)
		for role in ["Worker", "Infantry", "Tank", "Barracks", "VehicleFactory", "CommandLab"]:
			root.get_node("MatchSignals").deselect_all_units.emit()
			_units(game._get_human_player(), role)[0].get_node("Selection").select()
			await _frames(3)
			_scan(game)
		_production_text(game._get_human_player())
		await _research_states()
		for panel in ["open_technology", "open_relays", "open_sites", "_open_menu"]:
			game.hud.call(panel)
			await _frames(3)
			_scan(game.hud)
			game.hud._close_menu()
		if index == 0 and DisplayServer.get_name() != "headless":
			root.get_node("MatchSignals").deselect_all_units.emit()
			var camera = game.get_node("IsometricCamera3D")
			camera.set_position_safely(game.map.relays[1].position)
			camera.set_size_safely(25)
			await _screenshot("relay-marker-zh")
			game.hud.open_relays()
			await _screenshot("relay-overview-zh")
			game.hud._close_menu()
		game.queue_free()
		await _frames(5)
	var operations = load("res://source/match/campaign/CampaignCatalog.gd").operations()
	for id in operations:
		await _campaign(id, operations[id])
		_scan(game)
		if game.campaign_story != null and game.campaign_story.cinematic:
			game.campaign_story.skip_briefing()
		game.queue_free()
		await _frames(5)
	_voice(
		JSON.parse_string(FileAccess.get_file_as_string("res://assets/audio/voices/catalog.json"))
	)
	preferences.restore(original)
	for message in errors:
		push_error(message)
	print(
		(
			"Chinese UI: %d unique strings, %d voice captions, %d failures"
			% [_seen.size(), _voice_count, errors.size()]
		)
	)
	await root.get_node("Globals").quit_game(0 if errors.is_empty() else 1)


func _research_states():
	var failures_before = errors.size()
	paused = true
	var human = game._get_human_player()
	var catalog = load("res://source/match/research/TechnologyCatalog.gd")
	var branches = catalog.FACTION_TECHNOLOGIES[human.faction]
	var pair = catalog.EXCLUSIVE_PAIRS[catalog.FACTION_TECHNOLOGIES.keys().find(human.faction)]
	human.resource_a = 1000
	human.resource_b = 1000
	game.hud.open_technology()
	await _frames(3)
	var panel = game.hud.technology_panel
	panel._start.pressed.emit()
	panel._branches[branches[0]].button.pressed.emit()
	panel._branches[pair[0]].button.pressed.emit()
	game.hud.research_status.refresh()
	_scan(panel)
	_scan(game.hud.research_status)
	for tile in panel._grid.get_children():
		_check_text(tile._marker.text, "research state badge")
	var lab = panel.lab
	lab.mark_as_under_construction()
	panel.refresh()
	game.hud.research_status.refresh()
	_scan(panel)
	_scan(game.hud.research_status)
	lab.construct(1.0)
	panel._cancel.pressed.emit()
	human.coordination_unlocked = true
	human.technology.completed.append(pair[0])
	game.hud.research_status.refresh()
	var available = branches.filter(func(b): return human.technology.reason(b, lab) == "").size()
	_check(
		game.hud.research_status._button.text == tr("Research available · %d choices") % available,
		"Chinese research count retained an English plural suffix"
	)
	_scan(game.hud.research_status)
	human.resource_a = 0
	panel.refresh()
	_scan(panel)
	human.technology.completed.clear()
	game.hud._close_menu()
	paused = false
	print(
		"Research localization ", human.faction, ": ", errors.size() - failures_before, " failures"
	)


func _production_text(human):
	var factory = _units(human, "VehicleFactory")[0]
	var queue = factory.production_queue
	var job = queue.ProductionQueueElement.new()
	job.unit_prototype = load("res://source/match/units/Tank.tscn")
	job.time_total = 1.0
	job.time_left = 1.0
	var button = load("res://source/match/hud/ProductionQueueElement.tscn").instantiate()
	button.queue = queue
	button.queue_element = job
	game.hud.add_child(button)
	_check_text(button.tooltip_text, "production queue tooltip")
	button.queue_free()
	var Factions = load("res://source/match/FactionCatalog.gd")
	for reason in [
		"Finish construction to resume this queue.",
		"Rebuild %s to resume this queue." % Factions.title(human.faction, "RepairDepot"),
		"Research Coordination to resume this queue.",
	]:
		_check_text(reason, "production blocked reason")


func _campaign(id, entry):
	var settings = load("res://source/data-model/MatchSettings.gd").new()
	settings.skirmish = true
	settings.mission_id = id
	settings.map_path = entry.map
	for index in 2:
		var side = load("res://source/data-model/PlayerSettings.gd").new()
		side.controller = index + 1
		side.faction = "bastion" if index == 0 else "helix"
		settings.players.append(side)
	game = load(entry.scene).instantiate()
	game.settings = settings
	game.map = load(entry.map).instantiate()
	game.progress_path = "user://chinese-ui-%d.json" % OS.get_process_id()
	root.add_child(game)
	current_scene = game
	await _frames(10)
	for side in get_nodes_in_group("players"):
		side.set_process(false)


func _scan(node, keycap_buttons := {}):
	if node.name == "Debug":
		return
	var next_keycaps = keycap_buttons
	if node.name == "Controls" and "buttons" in node and node.buttons is Dictionary:
		next_keycaps = {}
		for button in node.buttons.values():
			next_keycaps[button] = true
	if node is Label or node is Button or node is RichTextLabel:
		_check_text(node.text, str(node.get_path()), node is Button and next_keycaps.has(node))
	if node is Label3D and node.is_visible_in_tree():
		_check_text(node.text, str(node.get_path()))
	if node is OptionButton:
		for index in node.item_count:
			_check_text(node.get_item_text(index), str(node.get_path()))
	if node is Control:
		_check_text(node.tooltip_text, str(node.get_path()) + " tooltip")
	for child in node.get_children():
		_scan(child, next_keycaps)


func _check_text(value, origin, allow_keycap := false):
	_ensure_regexes()
	if value.is_empty():
		return
	if allow_keycap and _keycap.search(value) != null:
		return
	if _seen.has(value):
		return
	_seen[value] = true
	var translated = str(TranslationServer.translate(value))
	var remaining = _allowed.sub(translated, "", true)
	_check(
		_latin.search(remaining) == null,
		"Untranslated UI: %s => %s (%s)" % [value, translated, origin]
	)


func _voice(value):
	if value is Dictionary:
		if value.has("text"):
			_voice_count += 1
			_check_text(value.text, "voice catalog")
		for child in value.values():
			_voice(child)
	elif value is Array:
		for child in value:
			_voice(child)


func _screenshot(label):
	await _frames(8)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(
		"res://docs/playtests/2026-10-15/battle-polish/%s.png" % label
	)
