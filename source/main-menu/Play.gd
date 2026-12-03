extends Control

const ArtTheme = preload("res://source/main-menu/ArtTheme.gd")
const Artwork = preload("res://source/main-menu/ArtworkCatalog.gd")
const MenuChrome = preload("res://source/main-menu/MenuChrome.gd")
const MatchSettings = preload("res://source/data-model/MatchSettings.gd")
const PlayerSettings = preload("res://source/data-model/PlayerSettings.gd")
const Factions = preload("res://source/match/FactionCatalog.gd")
const LoadingScene = preload("res://source/main-menu/Loading.tscn")
const Lore = preload("res://source/lore/WorldLore.gd")
const Difficulty = preload("res://source/match/players/skirmish-ai/SkirmishDifficulty.gd")
const ScenarioDocument = preload("res://source/scenario/ScenarioDocument.gd")

const HANDICAP_VALUES = [0.75, 1.0, 1.25, 1.5]
const HANDICAP_LABELS = ["75%", "100%", "125%", "150%"]
const PERSONALITY_LABELS = ["Bulwark", "Blitzkrieg", "Sky Marshal", "Spec-Ops"]
const CONTROLLER_LABELS = ["Human", "Easy AI", "Normal AI", "Hard AI", "Brutal AI"]
const TEAM_LABELS = ["FFA", "Team 1", "Team 2", "Team 3", "Team 4"]
const VICTORY_MODES = ["annihilation", "relay_domination"]
const LAST_STAND_RING_MAPS = [
	"res://source/match/maps/battlefields/HighlandCrownMap.tscn",
	"res://source/match/maps/battlefields/CinderRingMap.tscn",
	"res://source/match/maps/battlefields/FrostboundCrownMap.tscn",
]

# Skirmish roster; the first entry is the default for a fresh setup.
const MAPS = [
	[
		"res://source/match/maps/battlefields/DesertFrontierMap.tscn",
		"Desert Frontier",
		"A Mojave rail outpost · three routes past sandstone escarpments · 12 resource fields",
		"192 × 144"
	],
	[
		"res://source/match/maps/battlefields/AlpineRelayMap.tscn",
		"Alpine Relay",
		"Two cols cut a snowbound massif · capture relays for local vision · 12 resource fields",
		"192 × 160"
	],
	[
		"res://source/match/maps/battlefields/CoastalFoundryMap.tscn",
		"Coastal Foundry",
		(
			"A harbour town with a ship foundry · over the fort hill, the swing bridge"
			+ " or the mole · 12 resource fields"
		),
		"192 × 160"
	],
	[
		"res://source/match/maps/battlefields/RedrockDivideMap.tscn",
		"Redrock Divide",
		(
			"A sandstone mesa splits the canyon · cross by the wash or slot canyons"
			+ " · 14 resource fields"
		),
		"192 × 160"
	],
	[
		"res://source/match/maps/battlefields/SaltwindBasinMap.tscn",
		"Saltwind Basin",
		"Rim terraces above an exposed salt pan · potash ponds crossed by dikes · 12 resource fields",
		"192 × 160"
	],
	[
		"res://source/match/maps/battlefields/PinebreakValleyMap.tscn",
		"Pinebreak Valley",
		(
			"A logging valley split by a river · fir stands, a log bridge and gravel fords"
			+ " · 12 resource fields"
		),
		"192 × 160"
	],
	[
		"res://source/match/maps/battlefields/GlacierNarrowsMap.tscn",
		"Glacier Narrows",
		(
			"A fjord head below a glacier · cross by the moraine, the lakeshore, the dam"
			+ " or the outwash ford · 14 resource fields"
		),
		"192 × 160"
	],
	[
		"res://source/match/maps/battlefields/EmberworksMap.tscn",
		"Emberworks",
		"A steelworks split by its canal · two bridges under the slag heaps · 14 resource fields",
		"192 × 160"
	],
	[
		"res://source/match/maps/battlefields/CinderRingMap.tscn",
		"Cinder Ring",
		"A caldera around a lava lake · climb the crater rim or pass its breaches · 24 resource fields",
		"224 × 224"
	],
	[
		"res://source/match/maps/battlefields/FourRiversMap.tscn",
		"Four Rivers",
		"Farmland where four rivers meet · hedged fields, stone bridges and fords · 16 resource fields",
		"224 × 224"
	],
	[
		"res://source/match/maps/battlefields/SunkenExchangeMap.tscn",
		"Sunken Exchange",
		"A drowned port city · canals and bridges round the flooded exchange · 24 resource fields",
		"224 × 224"
	],
	[
		"res://source/match/maps/battlefields/FrostboundCrownMap.tscn",
		"Frostbound Crown",
		"A polar research plateau · crevasse fields ring a radar crown · 24 resource fields",
		"224 × 224"
	],
	[
		"res://source/match/maps/battlefields/CopperBadlandsMap.tscn",
		"Copper Badlands",
		"An open-pit copper mine · haul roads spiral down to a contested pit floor · 16 resource fields",
		"224 × 224"
	],
	[
		"res://source/match/maps/battlefields/VerdantCommonsMap.tscn",
		"Verdant Commons",
		"A village green ringed by groves · lanes, walled fields and chalk downs · 16 resource fields",
		"224 × 224"
	],
	[
		"res://source/match/maps/battlefields/RailspireJunctionMap.tscn",
		"Railspire Junction",
		"Four track fields meet at a signal box · overpasses over long sightlines · 24 resource fields",
		"224 × 224"
	],
	[
		"res://source/match/maps/battlefields/ShatteredOasisMap.tscn",
		"Shattered Oasis",
		"A palm-grove oasis split by dry wadis · caravanserai camps · 16 resource fields",
		"224 × 224"
	],
	[
		"res://source/match/maps/battlefields/TripointBasinMap.tscn",
		"Tripoint Basin",
		"A three-way canyon basin · elevated mesas over rolling dunes · 15 resource fields",
		"224 × 224"
	],
	[
		"res://source/match/maps/battlefields/HighlandCrownMap.tscn",
		"Highland Crown",
		"Three wooded ridges around a moated watchtower island · bridges and fords · 15 resource fields",
		"224 × 224"
	],
	[
		"res://source/match/maps/battlefields/IronTriadMap.tscn",
		"Iron Triad",
		"Three foundry terraces above a Y-shaped canal and rail spurs · 15 resource fields",
		"224 × 224"
	],
]

# Old numeric preferences used this order. Resolve them before selecting a new index.
const LEGACY_MAP_NAMES = [
	"DesertFrontier",
	"PlainAndSimple",
	"BigArena",
	"AlpineRelay",
	"IndustrialCrossroads",
	"CoastalFoundry",
	"ExpandedDesertFrontier",
	"ExpandedAlpineRelay",
	"ExpandedCoastalFoundry"
]

# Saved preferences may name maps that left the roster; open their successors.
const SUCCESSORS = {
	"BastionDesert": "res://source/match/maps/battlefields/DesertFrontierMap.tscn",
	"DesertFrontier": "res://source/match/maps/battlefields/DesertFrontierMap.tscn",
	"ExpandedDesertFrontier": "res://source/match/maps/battlefields/DesertFrontierMap.tscn",
	"RedrockDivide": "res://source/match/maps/battlefields/RedrockDivideMap.tscn",
	"SaltwindBasin": "res://source/match/maps/battlefields/SaltwindBasinMap.tscn",
	"CopperBadlands": "res://source/match/maps/battlefields/CopperBadlandsMap.tscn",
	"ShatteredOasis": "res://source/match/maps/battlefields/ShatteredOasisMap.tscn",
	"PinebreakValley": "res://source/match/maps/battlefields/PinebreakValleyMap.tscn",
	"FourRivers": "res://source/match/maps/battlefields/FourRiversMap.tscn",
	"VerdantCommons": "res://source/match/maps/battlefields/VerdantCommonsMap.tscn",
	"AlpineRelay": "res://source/match/maps/battlefields/AlpineRelayMap.tscn",
	"ExpandedAlpineRelay": "res://source/match/maps/battlefields/AlpineRelayMap.tscn",
	"GlacierNarrows": "res://source/match/maps/battlefields/GlacierNarrowsMap.tscn",
	"FrostboundCrown": "res://source/match/maps/battlefields/FrostboundCrownMap.tscn",
	"CoastalFoundry": "res://source/match/maps/battlefields/CoastalFoundryMap.tscn",
	"ExpandedCoastalFoundry": "res://source/match/maps/battlefields/CoastalFoundryMap.tscn",
	"Emberworks": "res://source/match/maps/battlefields/EmberworksMap.tscn",
	"CinderRing": "res://source/match/maps/battlefields/CinderRingMap.tscn",
	"SunkenExchange": "res://source/match/maps/battlefields/SunkenExchangeMap.tscn",
	"RailspireJunction": "res://source/match/maps/battlefields/RailspireJunctionMap.tscn",
}

const FACTION_DESCRIPTIONS = [
	Lore.FACTIONS.bastion.short,
	Lore.FACTIONS.helix.short,
	Lore.FACTIONS.frontier.short,
	"Bastion, Helix or Frontier, chosen when the battle starts.",
]

var preferences_path = "user://skirmish.cfg"
var _backdrop = null
var _header = {}
var _map_paths = []
var _workshop_docs: Dictionary = {}
var _map_list = null
var _preview = null
var _map_details = null
var _player_faction = null
var _enemy_faction = null
var _difficulty = null
var _start_mode = null
var _victory_mode = null
var _battle_mode = null
var _start_button = null
var _brief_label = null
var _cards = []
var _starting = false
var _body_grid: HBoxContainer
var _game_mode
var _mode_label
var _slots = []
var _slot_list: VBoxContainer = null
var _slot_widgets: Array = []
var _add_slot_btn: Button = null
var _remove_slot_btn: Button = null
var _faction_tiles = []
var _panel_boxes = []


func _ready():
	theme = ArtTheme.create()
	_build_ui()
	_load_preferences()
	_on_map_list_item_selected(_map_list.selected)
	if _game_mode.selected > 0:
		_apply_teams(_game_mode.selected)
	_update_faction(0, _player_faction.selected)
	_update_faction(1, _enemy_faction.selected)
	_update_summary()
	_start_button.grab_focus()


func _build_ui():
	_backdrop = load("res://source/main-menu/ArtBackdrop.gd").new()
	_backdrop.dim = .52
	_backdrop.left_focus = 0.35
	_backdrop.set_accent(ArtTheme.accent())
	add_child(_backdrop)

	var margin = MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for edge in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + edge, 20)
	for edge in ["top", "bottom"]:
		margin.add_theme_constant_override("margin_" + edge, 8)
	add_child(margin)

	var page = VBoxContainer.new()
	page.add_theme_constant_override("separation", 6)
	margin.add_child(page)

	_header = MenuChrome.screen_header(page, tr("SKIRMISH"), "")

	_body_grid = HBoxContainer.new()
	_body_grid.name = "SetupBody"
	_body_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body_grid.add_theme_constant_override("separation", 12)
	page.add_child(_body_grid)

	var map_column = _panel(_body_grid)
	map_column.get_parent().size_flags_stretch_ratio = 1.05
	map_column.get_parent().custom_minimum_size.x = 290
	MenuChrome.nameplate_heading(map_column, tr("Battlefield"))

	var map_row = HBoxContainer.new()
	map_row.add_theme_constant_override("separation", 6)
	map_column.add_child(map_row)

	var prev_map = _step_button(map_row, "‹", "Previous", func(): _step_map(-1))
	prev_map.tooltip_text = tr("Previous")
	_map_list = _option(map_row, "MapList", [])
	for entry in MAPS:
		_map_paths.append(entry[0])
		_map_list.add_item(
			tr(entry[1]) + " · " + (tr("%d players") % Constants.Match.MAPS[entry[0]].players)
		)
	_scan_workshop_maps()
	_map_list.item_selected.connect(_on_map_list_item_selected)
	var next_map = _step_button(map_row, "›", "Next", func(): _step_map(1))
	next_map.tooltip_text = tr("Next")

	var preview_frame = PanelContainer.new()
	preview_frame.theme_type_variation = "HudSocket"
	preview_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	map_column.add_child(preview_frame)
	_preview = load("res://source/main-menu/SkirmishMapPreview.gd").new()
	_preview.custom_minimum_size = Vector2(0, 96)
	_preview.start_selected.connect(_on_preview_start_selected)
	preview_frame.add_child(_preview)

	_map_details = _label(map_column, "", 11, ArtTheme.MUTED)
	_map_details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_map_details.max_lines_visible = 2
	_map_details.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_map_details.tooltip_text = (
		tr("Dots: resources · Small squares: relays")
		+ "\n"
		+ tr("Blocks: buildings · Lines: roads · Blue: water")
		+ "\n"
		+ tr("R: refinery · D: data relay · M: mercenary camp · S: repair shop")
	)

	var right = VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_stretch_ratio = 1.25
	right.add_theme_constant_override("separation", 5)
	_body_grid.add_child(right)

	var commanders = _panel(right)
	var cmd_head = HBoxContainer.new()
	cmd_head.add_theme_constant_override("separation", 6)
	commanders.add_child(cmd_head)
	var cmd_title = MenuChrome.nameplate_heading(cmd_head, tr("Commanders"))
	cmd_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_add_slot_btn = Button.new()
	_add_slot_btn.name = "AddSlotButton"
	_add_slot_btn.text = tr("+ Slot")
	_add_slot_btn.custom_minimum_size = Vector2(64, 24)
	_add_slot_btn.add_theme_font_size_override("font_size", 11)
	_add_slot_btn.pressed.connect(_on_add_slot_pressed)
	cmd_head.add_child(_add_slot_btn)
	_remove_slot_btn = Button.new()
	_remove_slot_btn.name = "RemoveSlotButton"
	_remove_slot_btn.text = tr("- Slot")
	_remove_slot_btn.custom_minimum_size = Vector2(64, 24)
	_remove_slot_btn.add_theme_font_size_override("font_size", 11)
	_remove_slot_btn.pressed.connect(_on_remove_slot_pressed)
	cmd_head.add_child(_remove_slot_btn)

	var strip_row = HBoxContainer.new()
	strip_row.add_theme_constant_override("separation", 4)
	commanders.add_child(strip_row)
	for i in range(4):
		var tile = _make_commander_tile(i)
		strip_row.add_child(tile)
		_faction_tiles.append(tile)

	var factions_row = HBoxContainer.new()
	factions_row.add_theme_constant_override("separation", 8)
	commanders.add_child(factions_row)
	_player_faction = _faction_card(factions_row, "Your faction", 0)
	_enemy_faction = _faction_card(factions_row, "AI factions", 1)

	_slot_list = VBoxContainer.new()
	_slot_list.name = "SlotList"
	_slot_list.add_theme_constant_override("separation", 3)
	commanders.add_child(_slot_list)

	var rules = _panel(right)
	var grid = GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 4)
	rules.add_child(grid)
	_label(grid, "AI difficulty", 11, ArtTheme.MUTED)
	_difficulty = _option(grid, "Difficulty", Difficulty.NAMES)
	_label(grid, "Starting forces", 11, ArtTheme.MUTED)
	_start_mode = _option(
		grid, "StartMode", ["Standard — base", "Advanced — armor"]
	)
	_difficulty.item_selected.connect(_on_global_difficulty_selected)
	_start_mode.item_selected.connect(func(_index): _update_summary())

	_label(grid, "Victory mode", 11, ArtTheme.MUTED)
	_victory_mode = _option(
		grid, "VictoryMode", ["Standard · Annihilation", "Relay Domination · 500 pts"]
	)
	_victory_mode.item_selected.connect(func(_index): _update_summary())

	_mode_label = _label(grid, "Teams preset", 11, ArtTheme.MUTED)
	_game_mode = _option(grid, "GameMode", ["Free-for-all", "Teams · 2 vs 2", "Teams · 1 vs 3"])
	_game_mode.item_selected.connect(_apply_teams)

	_label(grid, "Battle mode", 11, ArtTheme.MUTED)
	_battle_mode = _option(
		grid, "BattleMode", ["Skirmish", "Last Stand (Solo)", "Last Stand (2P Co-op)"]
	)
	_battle_mode.item_selected.connect(_on_battle_mode_selected)

	var brief_socket = PanelContainer.new()
	brief_socket.theme_type_variation = "HudSocket"
	brief_socket.add_theme_stylebox_override("panel", ArtTheme.socket(8, 3))
	rules.add_child(brief_socket)
	_brief_label = _label(brief_socket, "", 11, ArtTheme.MUTED)
	_brief_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_brief_label.max_lines_visible = 2
	_brief_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS

	var footer = HBoxContainer.new()
	footer.add_theme_constant_override("separation", 14)
	page.add_child(footer)
	var back = Button.new()
	back.text = tr("Back")
	back.custom_minimum_size = Vector2(110, 34)
	back.pressed.connect(_on_back_button_pressed)
	footer.add_child(back)
	var space = Control.new()
	space.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(space)
	_start_button = Button.new()
	_start_button.name = "StartButton"
	_start_button.text = tr("START BATTLE  →")
	_start_button.theme_type_variation = "BattlePrimaryButton"
	_start_button.custom_minimum_size = Vector2(210, 36)
	_start_button.pressed.connect(_on_start_button_pressed)
	footer.add_child(_start_button)
	MenuChrome.animate_entrance(_body_grid, 8.0, 0.2)


func _make_commander_tile(index: int) -> Button:
	var btn = Button.new()
	btn.toggle_mode = true
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.custom_minimum_size = Vector2(0, 32)
	btn.theme_type_variation = "BattleCardButton"
	var hbox = HBoxContainer.new()
	hbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hbox.offset_left = 4
	hbox.offset_right = -4
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_theme_constant_override("separation", 5)
	btn.add_child(hbox)
	var tex = TextureRect.new()
	tex.custom_minimum_size = Vector2(22, 22)
	tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tex.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if index < Factions.IDS.size():
		tex.texture = Artwork.commander(Factions.IDS[index])
	else:
		tex.texture = load(Factions.icon("helix", "Drone"))
	hbox.add_child(tex)
	var lbl = Label.new()
	lbl.text = tr(["Bastion", "Helix", "Frontier", "Random"][index])
	lbl.add_theme_font_override("font", ArtTheme.display_font())
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(lbl)
	btn.pressed.connect(
		func():
			_player_faction.select(index)
			_update_faction(0, index)
	)
	return btn


func _step_button(parent: Control, glyph: String, a11y_name: String, callback: Callable) -> Button:
	var btn = Button.new()
	btn.text = glyph
	btn.accessibility_name = tr(a11y_name)
	btn.custom_minimum_size = Vector2(30, 28)
	btn.add_theme_font_size_override("font_size", 15)
	btn.pressed.connect(callback)
	parent.add_child(btn)
	return btn


func _step_map(delta: int):
	var count = _map_list.item_count
	if count <= 0:
		return
	var next_idx = wrapi(_map_list.selected + delta, 0, count)
	_map_list.select(next_idx)
	_on_map_list_item_selected(next_idx)


func _panel(parent):
	var panel = PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.theme_type_variation = "HudPanel"
	panel.add_theme_stylebox_override("panel", ArtTheme.panel(8))
	parent.add_child(panel)
	_panel_boxes.append(panel)
	var box = VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	panel.add_child(box)
	return box


func _label(parent, value, font_size, color_value = Color("f1eee4")) -> Label:
	var label = Label.new()
	label.text = tr(value)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color_value)
	parent.add_child(label)
	return label


func _option(parent, node_name, items, min_width := 110, height := 26, font_size := 12) -> OptionButton:
	var choice = OptionButton.new()
	choice.name = node_name
	choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	choice.custom_minimum_size = Vector2(min_width, height)
	choice.fit_to_longest_item = false
	choice.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	choice.add_theme_font_size_override("font_size", font_size)
	for item in items:
		choice.add_item(tr(item))
	parent.add_child(choice)
	return choice


func _faction_card(parent, heading, index):
	var row = HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 6)
	parent.add_child(row)

	var portrait_frame = PanelContainer.new()
	portrait_frame.theme_type_variation = "HudSocket"
	portrait_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(portrait_frame)

	var portrait = TextureRect.new()
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.custom_minimum_size = Vector2(30, 30)
	portrait_frame.add_child(portrait)

	var details = VBoxContainer.new()
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	details.add_theme_constant_override("separation", 2)
	row.add_child(details)

	var top_line = HBoxContainer.new()
	top_line.add_theme_constant_override("separation", 5)
	details.add_child(top_line)
	var head = _label(top_line, tr(heading), 11, ArtTheme.MUTED)
	head.add_theme_font_override("font", ArtTheme.heading_font())
	head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var unit_badge = TextureRect.new()
	unit_badge.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	unit_badge.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	unit_badge.custom_minimum_size = Vector2(16, 16)
	top_line.add_child(unit_badge)

	var choice = _option(
		details,
		"PlayerFaction" if index == 0 else "EnemyFaction",
		["Bastion", "Helix", "Frontier", "Random"],
		100,
		24,
		12
	)
	var summary = _label(details, "", 10, ArtTheme.MUTED)
	summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	summary.max_lines_visible = 1
	summary.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS

	_cards.append({"portrait": portrait, "unit": unit_badge, "choice": choice, "summary": summary})
	choice.item_selected.connect(func(selected): _update_faction(index, selected))
	return choice


func _update_faction(index, selected):
	var faction_id = Factions.IDS[selected] if selected < Factions.IDS.size() else ""
	var slot_faction = faction_id if not faction_id.is_empty() else "random"
	if index == 0:
		if not _slots.is_empty():
			_slots[0].faction = slot_faction
			if _slot_widgets.size() > 0:
				_slot_widgets[0].faction.select(selected)
		ArtTheme.Console.use_faction(faction_id if not faction_id.is_empty() else "bastion")
		theme = ArtTheme.create()
		for p in _panel_boxes:
			if is_instance_valid(p):
				p.add_theme_stylebox_override("panel", ArtTheme.panel(8))
		if _backdrop != null:
			_backdrop.set_accent(ArtTheme.accent())
		MenuChrome.sync_header_accent(_header, ArtTheme.accent())
		for i in _faction_tiles.size():
			var tile: Button = _faction_tiles[i]
			tile.set_pressed_no_signal(i == selected)
			tile.theme_type_variation = (
				"BattlePrimaryButton" if i == selected else "BattleCardButton"
			)
	else:
		for si in range(1, _slots.size()):
			_slots[si].faction = slot_faction
			if si < _slot_widgets.size():
				_slot_widgets[si].faction.select(selected)
	_cards[index].choice.tooltip_text = (
		tr(FACTION_DESCRIPTIONS[selected])
		+ ("\n\n" + tr(Factions.TECH_SUMMARY[faction_id]) if not faction_id.is_empty() else "")
	)
	_cards[index].choice.accessibility_description = _cards[index].choice.tooltip_text
	_cards[index].summary.text = tr(FACTION_DESCRIPTIONS[selected])
	if not faction_id.is_empty():
		_cards[index].portrait.texture = Artwork.commander(faction_id)
		_cards[index].unit.texture = load(Factions.icon(faction_id, "Tank"))
		_cards[index].unit.visible = true
	else:
		_cards[index].portrait.texture = load(Factions.icon("helix", "Drone"))
		_cards[index].unit.visible = false


func _on_global_difficulty_selected(selected: int):
	for si in range(1, _slots.size()):
		if int(_slots[si].get("controller", 1)) > 0:
			_slots[si].controller = selected + 1
			if si < _slot_widgets.size():
				_slot_widgets[si].controller.select(selected + 1)
	_update_summary()


func _on_battle_mode_selected(index: int) -> void:
	if index in [1, 2] and _map_list != null and _map_list.selected >= 0 and _map_list.selected < _map_paths.size():
		if _map_paths[_map_list.selected] not in LAST_STAND_RING_MAPS:
			var ring_idx: int = _map_paths.find(LAST_STAND_RING_MAPS[0])
			if ring_idx >= 0:
				_map_list.select(ring_idx)
				_on_map_list_item_selected(ring_idx)
	_update_summary()


func _update_summary():
	var ls_mode: int = _battle_mode.selected if _battle_mode != null else 0
	if ls_mode in [1, 2]:
		var ls_desc: String = (
			"Last Stand (Solo): 90s Day/Night cycles, 10 siege waves, Wave 10 double-Behemoth, solo high-score."
			if ls_mode == 1
			else "Last Stand (2P Co-op): Defend the Central Signal Tower together (tactical pause disabled)."
		)
		_start_button.tooltip_text = tr(ls_desc)
		_start_button.disabled = not _can_start_match()
		if _brief_label != null:
			_brief_label.text = tr(ls_desc)
		return
	var opening = (
		"HQ, 4 engineers, 2 infantry · 60 M / 12 E"
		if _start_mode.selected == 0
		else "Established base, 2 tanks, repair support · 120 M / 60 E"
	)
	_start_mode.tooltip_text = tr(opening)
	_start_mode.accessibility_description = _start_mode.tooltip_text
	var is_relay: bool = _victory_mode != null and _victory_mode.selected == 1
	var win_desc: String = (
		"Relay Domination: 500 strategic points. Control majority of Relays & Refineries to drain enemy points."
		if is_relay
		else "Win by destroying the enemy HQ and preventing a rebuild for 60 seconds."
	)
	_start_button.tooltip_text = tr(win_desc)
	_start_button.disabled = not _can_start_match()
	_difficulty.tooltip_text = tr(Difficulty.DESCRIPTIONS[_difficulty.selected])
	_difficulty.accessibility_description = _difficulty.tooltip_text
	if _brief_label != null:
		_brief_label.text = (
			"%s · %s\n%s"
			% [
				tr(opening),
				tr("Relay Domination (500 pts)") if is_relay else tr("Standard Annihilation"),
				tr(Difficulty.DESCRIPTIONS[_difficulty.selected]),
			]
		)


func _scan_workshop_maps() -> Array:
	var found: Array = []
	var dir_path := "user://scenarios"
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return found
	var doc_codec = ScenarioDocument.new()
	dir.list_dir_begin()
	var file_name := dir.get_next()
	while not file_name.is_empty():
		if not dir.current_is_dir() and file_name.ends_with(".rtsmap"):
			var full := dir_path + "/" + file_name
			var text := FileAccess.get_file_as_string(full)
			var json := JSON.new()
			if json.parse(text) == OK and json.data is Dictionary and not json.data.is_empty():
				var parsed: Dictionary = json.data
				if doc_codec.validate(parsed):
					found.append({"path": full, "data": parsed})
					_workshop_docs[full] = parsed
					if _map_list != null and full not in _map_paths:
						var title := str(parsed.get("title", parsed.get("name", file_name.get_basename())))
						_map_paths.append(full)
						_map_list.add_item("%s · %s" % [title, tr("Workshop")])
		file_name = dir.get_next()
	dir.list_dir_end()
	return found


func _can_start_match() -> bool:
	if _slots.size() < 2:
		return false
	var distinct_teams := {}
	var ffa_count := 0
	for slot in _slots:
		var t: int = int(slot.get("team", -1))
		if t < 0:
			ffa_count += 1
		else:
			distinct_teams[t] = true
	return (distinct_teams.size() + ffa_count) >= 2


func _max_map_players() -> int:
	if _map_list == null or _map_list.selected < 0 or _map_list.selected >= _map_paths.size():
		return 2
	var path: String = _map_paths[_map_list.selected]
	if Constants.Match.MAPS.has(path):
		return int(Constants.Match.MAPS[path].players)
	if _workshop_docs.has(path):
		var spawns = _workshop_docs[path].get("spawns", [])
		if spawns is Array and spawns.size() >= 2:
			return mini(4, spawns.size())
	return 2


func _on_map_list_item_selected(index):
	if index < 0 or index >= _map_paths.size():
		return
	var path: String = _map_paths[index]
	if index < MAPS.size() and Constants.Match.MAPS.has(path):
		_preview.set_map(path)
		var players: int = Constants.Match.MAPS[path].players
		_rebuild_slots(players)
		var player_summary := tr("2 players · Head-to-head")
		if players == 3:
			player_summary = tr("3 players · Free-for-all or 1 vs 2")
		elif players == 4:
			player_summary = tr("4 players · Free-for-all or teams")
		_map_details.text = tr(MAPS[index][2]) + "\n" + MAPS[index][3] + " · " + player_summary
	else:
		var doc: Dictionary = _workshop_docs.get(path, {})
		var spawns = doc.get("spawns", [])
		var count: int = clampi(spawns.size(), 2, 4) if spawns is Array else 2
		_rebuild_slots(count)
		_map_details.text = tr("Workshop Scenario") + " · " + path.get_file()
	_sync_preview_slots()


func _on_add_slot_pressed():
	var max_p := _max_map_players()
	if _slots.size() >= mini(4, max_p):
		return
	_rebuild_slots(_slots.size() + 1)


func _on_remove_slot_pressed():
	if _slots.size() <= 2:
		return
	_rebuild_slots(_slots.size() - 1)


func _default_slot(index: int) -> Dictionary:
	var f_idx: int = 0 if index == 0 else (_enemy_faction.selected if _enemy_faction != null else 3)
	var f_id: String = Factions.IDS[f_idx] if f_idx < Factions.IDS.size() else "random"
	var diff_idx: int = _difficulty.selected if _difficulty != null else 1
	var p_idx: int = (index - 1) % Difficulty.PERSONALITIES.size() if index > 0 else 0
	return {
		"location": index,
		"controller": 0 if index == 0 else diff_idx + 1,
		"team": -1,
		"faction": f_id,
		"handicap": 1.0,
		"personality": Difficulty.PERSONALITIES[p_idx],
		"color": Constants.Player.COLORS[index % Constants.Player.COLORS.size()],
	}


func _rebuild_slots(count: int):
	count = clampi(count, 2, 4)
	if _slots.size() > count:
		_slots = _slots.slice(0, count)
	while _slots.size() < count:
		_slots.append(_default_slot(_slots.size()))
	# Normalize locations to 0..count-1 without duplicates
	var used := {}
	for i in _slots.size():
		var loc := int(_slots[i].get("location", i))
		if loc < 0 or loc >= count or used.has(loc):
			for cand in count:
				if not used.has(cand):
					loc = cand
					break
		_slots[i].location = loc
		used[loc] = true

	var modes := ["Free-for-all"]
	if count == 3:
		modes = ["Free-for-all", "Teams · 1 vs 2"]
	elif count == 4:
		modes = ["Free-for-all", "Teams · 2 vs 2", "Teams · 1 vs 3"]
	var previous = _game_mode.selected
	_game_mode.clear()
	for label in modes:
		_game_mode.add_item(tr(label))
	_game_mode.visible = count >= 3
	_mode_label.visible = count >= 3
	_game_mode.select(clampi(previous, 0, modes.size() - 1) if count >= 3 else 0)
	_rebuild_slot_rows()
	_update_slot_buttons()
	_sync_preview_slots()
	if _start_button != null:
		_start_button.disabled = not _can_start_match()


func _update_slot_buttons():
	var max_p := mini(4, _max_map_players())
	if _add_slot_btn != null:
		_add_slot_btn.disabled = _slots.size() >= max_p
		_add_slot_btn.tooltip_text = tr("Add player slot (map max: %d)") % max_p
	if _remove_slot_btn != null:
		_remove_slot_btn.disabled = _slots.size() <= 2


func _rebuild_slot_rows():
	if _slot_list == null:
		return
	for child in _slot_list.get_children():
		child.queue_free()
	_slot_widgets.clear()
	for idx in _slots.size():
		var slot: Dictionary = _slots[idx]
		var row := HBoxContainer.new()
		row.name = "SlotRow_%d" % idx
		row.add_theme_constant_override("separation", 4)
		_slot_list.add_child(row)

		var tag: Label = _label(row, "P%d" % (idx + 1), 11, ArtTheme.MUTED)
		tag.custom_minimum_size = Vector2(20, 0)

		var color_btn := Button.new()
		color_btn.name = "SlotColor_%d" % idx
		color_btn.custom_minimum_size = Vector2(22, 22)
		color_btn.tooltip_text = tr("Cycle player color")
		_apply_color_swatch(color_btn, slot.get("color", Constants.Player.COLORS[idx % 4]))
		color_btn.pressed.connect(func(): _cycle_slot_color(idx))
		row.add_child(color_btn)

		var ctrl_opt: OptionButton = _option(row, "SlotController_%d" % idx, CONTROLLER_LABELS, 82, 24, 11)
		ctrl_opt.select(clampi(int(slot.get("controller", 0 if idx == 0 else 2)), 0, 4))
		ctrl_opt.item_selected.connect(func(sel): _on_slot_controller_changed(idx, sel))

		var fac_opt: OptionButton = _option(
			row, "SlotFaction_%d" % idx, ["Bastion", "Helix", "Frontier", "Random"], 74, 24, 11
		)
		var f_id: String = str(slot.get("faction", "bastion"))
		var f_idx: int = (Factions.IDS + ["random"]).find(f_id)
		fac_opt.select(clampi(f_idx if f_idx >= 0 else 3, 0, 3))
		fac_opt.item_selected.connect(func(sel): _on_slot_faction_changed(idx, sel))

		var pers_opt: OptionButton = _option(row, "SlotPersonality_%d" % idx, PERSONALITY_LABELS, 84, 24, 11)
		var p_idx: int = Difficulty.PERSONALITIES.find(str(slot.get("personality", "bulwark")))
		pers_opt.select(clampi(p_idx if p_idx >= 0 else 0, 0, 3))
		pers_opt.disabled = int(slot.get("controller", 0)) == 0
		pers_opt.item_selected.connect(
			func(sel): _slots[idx].personality = Difficulty.PERSONALITIES[sel]
		)

		var team_opt: OptionButton = _option(row, "SlotTeam_%d" % idx, TEAM_LABELS, 62, 24, 11)
		var t_val: int = int(slot.get("team", -1))
		team_opt.select(0 if t_val < 0 else clampi(t_val + 1, 1, 4))
		team_opt.item_selected.connect(func(sel): _on_slot_team_changed(idx, sel))

		var hcap_opt: OptionButton = _option(row, "SlotHandicap_%d" % idx, HANDICAP_LABELS, 54, 24, 11)
		var h_val: float = float(slot.get("handicap", 1.0))
		var h_idx: int = 1
		for hi in HANDICAP_VALUES.size():
			if is_equal_approx(h_val, HANDICAP_VALUES[hi]):
				h_idx = hi
				break
		hcap_opt.select(h_idx)
		hcap_opt.item_selected.connect(func(sel): _slots[idx].handicap = HANDICAP_VALUES[sel])

		_slot_widgets.append(
			{
				"color": color_btn,
				"controller": ctrl_opt,
				"faction": fac_opt,
				"personality": pers_opt,
				"team": team_opt,
				"handicap": hcap_opt,
			}
		)


func _apply_color_swatch(btn: Button, c: Color):
	var sb := StyleBoxFlat.new()
	sb.bg_color = c
	sb.set_corner_radius_all(3)
	sb.set_border_width_all(1)
	sb.border_color = Color("f1eee488")
	btn.add_theme_stylebox_override("normal", sb)
	btn.add_theme_stylebox_override("hover", sb)
	btn.add_theme_stylebox_override("pressed", sb)


func _cycle_slot_color(idx: int):
	if idx < 0 or idx >= _slots.size():
		return
	var cur: Color = _slots[idx].get("color", Constants.Player.COLORS[0])
	var ci := Constants.Player.COLORS.find(cur)
	var next_c: Color = Constants.Player.COLORS[(ci + 1) % Constants.Player.COLORS.size()]
	_slots[idx].color = next_c
	if idx < _slot_widgets.size():
		_apply_color_swatch(_slot_widgets[idx].color, next_c)
	_sync_preview_slots()


func _on_slot_controller_changed(idx: int, sel: int):
	if idx < 0 or idx >= _slots.size():
		return
	# Match.gd permits at most 1 Human player; reassign prior Human slot if needed.
	if sel == 0:
		for other in _slots.size():
			if other != idx and int(_slots[other].get("controller", 1)) == 0:
				_slots[other].controller = 2
				if other < _slot_widgets.size():
					_slot_widgets[other].controller.select(2)
					_slot_widgets[other].personality.disabled = false
	_slots[idx].controller = sel
	if idx < _slot_widgets.size():
		_slot_widgets[idx].personality.disabled = sel == 0
	_sync_preview_slots()


func _on_slot_faction_changed(idx: int, sel: int):
	if idx < 0 or idx >= _slots.size():
		return
	_slots[idx].faction = Factions.IDS[sel] if sel < Factions.IDS.size() else "random"
	if idx == 0 and _player_faction != null:
		_player_faction.select(sel)
		_update_faction(0, sel)
	elif idx == 1 and _enemy_faction != null:
		_enemy_faction.select(sel)
		_update_faction(1, sel)


func _on_slot_team_changed(idx: int, sel: int):
	if idx < 0 or idx >= _slots.size():
		return
	_slots[idx].team = -1 if sel == 0 else sel - 1
	_sync_preview_slots()
	if _start_button != null:
		_start_button.disabled = not _can_start_match()


func _select_start(index, selected):
	var previous = _slots[index].location
	for other in _slots:
		if other != _slots[index] and other.location == selected:
			other.location = previous
	_slots[index].location = selected
	_sync_preview_slots()


func _on_preview_start_selected(start_index):
	if start_index < 0 or start_index >= _slots.size():
		return
	_select_start(0, start_index)


func _apply_teams(_mode):
	for idx in _slots.size():
		var t: int = _team_for_slot(idx)
		_slots[idx].team = t
		if idx < _slot_widgets.size():
			_slot_widgets[idx].team.select(0 if t < 0 else clampi(t + 1, 1, 4))
	_sync_preview_slots()
	if _start_button != null:
		_start_button.disabled = not _can_start_match()


func _sync_preview_slots():
	if _preview == null or not is_instance_valid(_preview):
		return
	var assignments = []
	for slot_index in _slots.size():
		var slot = _slots[slot_index]
		var is_human: bool = int(slot.get("controller", 0 if slot_index == 0 else 2)) == 0
		var caption = tr("You") if is_human else tr("AI %d") % slot_index
		var t: int = int(slot.get("team", -1))
		if t >= 0:
			caption += " · " + tr("Team %d") % (t + 1)
		assignments.append(
			{
				"slot": slot_index,
				"location": slot.location,
				"name": caption,
				"color": slot.get("color", Constants.Player.COLORS[slot_index % 4]),
			}
		)
	_preview.set_slot_assignments(assignments)


func _team_for_slot(index) -> int:
	if _game_mode.selected == 0:
		return -1
	if _slots.size() == 3:
		return 0 if index == 0 else 1
	return index / 2 if _game_mode.selected == 1 else mini(index, 1)


func _create_match_settings() -> MatchSettings:
	var selected_path: String = _get_selected_map_path()
	var is_workshop: bool = selected_path.ends_with(".rtsmap")
	var result = MatchSettings.new()
	result.skirmish = true
	result.advanced_start = _start_mode.selected == 1
	result.victory_mode = VICTORY_MODES[_victory_mode.selected if _victory_mode != null else 0]
	result.match_seed = randi() & 0x7fffffff
	if is_workshop:
		result.map_path = ScenarioDocument.MAP
		result.scenario = _workshop_docs.get(selected_path, {})
	else:
		result.map_path = selected_path
	var rng = RandomNumberGenerator.new()
	rng.seed = result.match_seed
	for index in _slots.size():
		var slot: Dictionary = _slots[index]
		var player = PlayerSettings.new()
		var ctrl: int = int(slot.get("controller", 0 if index == 0 else 2))
		player.controller = (
			Constants.PlayerType.HUMAN if ctrl == 0 else Constants.PlayerType.SIMPLE_CLAIRVOYANT_AI
		)
		var f_str: String = str(slot.get("faction", "bastion"))
		if f_str == "random" or f_str not in Factions.IDS:
			player.faction = Factions.IDS[rng.randi_range(0, Factions.IDS.size() - 1)]
		else:
			player.faction = f_str
		player.color = slot.get("color", Constants.Player.COLORS[index % Constants.Player.COLORS.size()])
		if ctrl > 0:
			player.difficulty = clampi(ctrl - 1, Difficulty.EASY, Difficulty.BRUTAL)
			player.personality = str(slot.get("personality", "bulwark"))
		player.handicap = clampf(float(slot.get("handicap", 1.0)), 0.75, 1.5)
		player.spawn_index_offset = 0
		player.spawn_index = int(slot.get("location", index))
		player.team = int(slot.get("team", -1))
		result.players.append(player)
	return result


func _get_selected_map_path():
	return _map_paths[_map_list.selected]


func _on_start_button_pressed():
	if _starting or not _can_start_match():
		return
	_starting = true
	_start_button.disabled = true
	_save_preferences()
	var ls_mode: int = _battle_mode.selected if _battle_mode != null else 0
	if ls_mode in [1, 2]:
		var selected_path: String = _get_selected_map_path()
		var ring_map: String = (
			selected_path if selected_path in LAST_STAND_RING_MAPS else LAST_STAND_RING_MAPS[0]
		)
		var p_fac: String = str(_slots[0].get("faction", "bastion")) if not _slots.is_empty() else "bastion"
		if p_fac == "random" or p_fac not in Factions.IDS:
			p_fac = "bastion"
		var e_fac: String = str(_slots[1].get("faction", "frontier")) if _slots.size() > 1 else "frontier"
		if e_fac == "random" or e_fac not in Factions.IDS:
			e_fac = "frontier"
		var ls_cls = load("res://source/match/modes/LastStand.gd")
		var opts: Dictionary = {
			"faction": p_fac,
			"coop_faction": "helix" if p_fac != "helix" else "bastion",
			"enemy_faction": e_fac,
		}
		var tree := get_tree()
		var game = (
			ls_cls.launch_solo(tree, ring_map, opts)
			if ls_mode == 1
			else ls_cls.launch_coop(tree, ring_map, opts)
		)
		if game != null:
			queue_free()
		else:
			_starting = false
			_start_button.disabled = false
		return
	var settings: MatchSettings = _create_match_settings()
	var loading = LoadingScene.instantiate()
	loading.match_settings = settings
	loading.map_path = settings.map_path
	get_parent().add_child(loading)
	get_tree().current_scene = loading
	queue_free()


func _save_preferences():
	var config = ConfigFile.new()
	for pair in [
		["map", _map_list],
		["player", _player_faction],
		["enemy", _enemy_faction],
		["difficulty", _difficulty],
		["start", _start_mode],
		["mode", _game_mode],
		["victory", _victory_mode],
	]:
		if pair[1] == null:
			continue
		var value = pair[1].selected
		if pair[0] == "map":
			value = _map_paths[value]
		if pair[0] in ["player", "enemy"]:
			value = (Factions.IDS + ["random"])[value]
		config.set_value("setup", pair[0], value)
	config.set_value("setup", "locations", _slots.map(func(slot): return slot.location))
	config.save(preferences_path)


func _load_preferences():
	var config = ConfigFile.new()
	config.load(preferences_path)
	for pair in [
		["map", _map_list, MAPS[0][0]],
		["player", _player_faction, "bastion"],
		["enemy", _enemy_faction, "random"],
		["difficulty", _difficulty, 1],
		["start", _start_mode, 0],
		["mode", _game_mode, 0],
		["victory", _victory_mode, 0],
	]:
		if pair[1] == null:
			continue
		var value = config.get_value("setup", pair[0], pair[2])
		if pair[0] == "map":
			if value is int:
				value = "res://source/match/maps/%s.tscn" % LEGACY_MAP_NAMES[clampi(value, 0, 8)]
			if str(value) not in _map_paths:
				value = SUCCESSORS.get(str(value).get_file().get_basename(), MAPS[0][0])
			value = _map_paths.find(str(value))
			if value < 0:
				value = 0
		if pair[0] in ["player", "enemy"]:
			# Old index 2 meant Random. Persist stable IDs before adding further factions.
			if value is int:
				value = ["bastion", "helix", "random"][clampi(value, 0, 2)]
			value = (Factions.IDS + ["random"]).find(value)
			if value < 0:
				value = 0 if pair[0] == "player" else Factions.IDS.size()
		if pair[0] == "mode" and int(value) not in [0, 1, 2]:
			value = 0
		if pair[0] == "victory" and int(value) not in [0, 1]:
			value = 0
		pair[1].select(clampi(int(value), 0, pair[1].item_count - 1))
	_on_map_list_item_selected(_map_list.selected)
	if _game_mode.selected > 0:
		_apply_teams(_game_mode.selected)
	var locations = config.get_value("setup", "locations", [])
	# Keep previously chosen map positions, but retire hidden per-player overrides.
	if not config.has_section_key("setup", "locations"):
		var old_slots = config.get_value("setup", "slots", [])
		if (
			old_slots is Array
			and old_slots.all(func(slot): return slot is Array and slot.size() == 4)
		):
			locations = old_slots.map(func(slot): return slot[2])
	_load_locations(locations)
	_sync_preview_slots()


func _load_locations(locations):
	if not locations is Array or locations.size() != _slots.size():
		return
	var seen = []
	for location in locations:
		if not location is int or location < 0 or location >= _slots.size() or location in seen:
			return
		seen.append(location)
	for index in _slots.size():
		_slots[index].location = locations[index]


func _on_back_button_pressed():
	get_tree().change_scene_to_file("res://source/main-menu/Main.tscn")
