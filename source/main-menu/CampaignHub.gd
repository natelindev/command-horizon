# gdlint: disable=duplicated-load
extends Control

const Catalog = preload("res://source/match/campaign/CampaignCatalog.gd")
const Progress = preload("res://source/match/campaign/CampaignProgress.gd")
const HubState = preload("res://source/match/campaign/CampaignHubState.gd")
const ParallaxDeck = preload("res://source/main-menu/ParallaxCommandDeck.gd")
const ArtTheme = preload("res://source/main-menu/ArtTheme.gd")
const Artwork = preload("res://source/main-menu/ArtworkCatalog.gd")
const FACTIONS = ["bastion", "helix", "frontier"]
const HUB_TITLES = {
	"bastion": "The Iron Bastion",
	"helix": "Orbital Nexus Core",
	"frontier": "Dustfall Outpost",
}
const TAB_TITLES = ["Operations", "Armory & Doctrines", "Comms & Archive"]

var progress_path = Progress.PATH
var hub_state_path = HubState.PATH
var music_faction = "bastion"
var faction = "bastion"
var station = 0

var _progress
var _state
var _deck: Control
var _panel: PanelContainer
var _body: VBoxContainer
var _heading: Label
var _status: Label
var _faction_picker: OptionButton
var _mission_picker: OptionButton
var _difficulty: OptionButton
var _challenge: OptionButton
var _summary: Label
var _start_button: Button
var _station_buttons: Array[Button] = []
var _commander_art: TextureRect
var _starting := false


func _ready() -> void:
	_progress = Progress.new()
	_progress.read_progress(progress_path)
	_state = HubState.new()
	_state.read_state(hub_state_path)
	faction = _state.faction
	music_faction = faction
	ArtTheme.Console.use_faction(faction)
	theme = ArtTheme.create()

	_deck = ParallaxDeck.new()
	_deck.name = "ParallaxCommandDeck"
	_deck.faction = faction
	_deck.hotspot_activated.connect(_open_station)
	add_child(_deck)

	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for edge in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + edge, 20)
	for edge in ["top", "bottom"]:
		margin.add_theme_constant_override("margin_" + edge, 14)
	add_child(margin)

	var page := VBoxContainer.new()
	page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_theme_constant_override("separation", 10)
	margin.add_child(page)

	var header := PanelContainer.new()
	header.add_theme_stylebox_override("panel", ArtTheme.panel(10))
	page.add_child(header)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	header.add_child(row)
	_commander_art = _portrait(row, 48)
	_heading = _label(row, "", 22)
	_heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_faction_picker = OptionButton.new()
	_faction_picker.name = "FactionPicker"
	for title in ["Bastion Directorate", "Helix Systems", "Free Frontier Coalition"]:
		_faction_picker.add_item(tr(title))
	_faction_picker.fit_to_longest_item = false
	_faction_picker.custom_minimum_size.x = 180
	_faction_picker.item_selected.connect(_select_faction)
	row.add_child(_faction_picker)
	_faction_picker.select(FACTIONS.find(faction))
	_button(
		row,
		"Main menu",
		func():
			var trn := get_node_or_null("/root/ScreenTransition")
			if trn != null and trn.has_method("goto_scene"):
				trn.goto_scene("res://source/main-menu/Main.tscn")
			else:
				get_tree().change_scene_to_file("res://source/main-menu/Main.tscn")
	)

	_panel = PanelContainer.new()
	_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_panel.add_theme_stylebox_override("panel", ArtTheme.panel(12))
	page.add_child(_panel)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	_panel.add_child(column)

	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	column.add_child(tabs)
	var group := ButtonGroup.new()
	for idx in TAB_TITLES.size():
		var button := _button(tabs, TAB_TITLES[idx], _open_station.bind(idx))
		button.name = "Tab_%d" % idx
		button.toggle_mode = true
		button.button_group = group
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_station_buttons.append(button)

	_status = _label(column, "", 13)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	_body = VBoxContainer.new()
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 8)
	column.add_child(_body)

	_select_faction(FACTIONS.find(faction))


func _label(parent: Node, value: String, font_size: int = 15) -> Label:
	var label := Label.new()
	label.text = tr(value)
	label.add_theme_font_size_override("font_size", font_size)
	parent.add_child(label)
	return label


func _portrait(parent: Node, side: int) -> TextureRect:
	var portrait := TextureRect.new()
	portrait.custom_minimum_size = Vector2(side, side)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(portrait)
	return portrait


func _button(parent: Node, value: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = tr(value)
	button.custom_minimum_size.x = 96
	button.pressed.connect(callback)
	parent.add_child(button)
	return button


func _select_faction(index: int) -> void:
	faction = FACTIONS[clampi(index, 0, FACTIONS.size() - 1)]
	_commander_art.texture = Artwork.commander(faction)
	_faction_picker.select(FACTIONS.find(faction))
	music_faction = faction
	ArtTheme.Console.use_faction(faction)
	theme = ArtTheme.create()
	_panel.add_theme_stylebox_override("panel", ArtTheme.panel(12))
	_heading.text = tr(HUB_TITLES[faction])
	if is_instance_valid(_deck):
		_deck.set_faction(faction)
	if _state.error.is_empty():
		_state.faction = faction
		_state.save_state(hub_state_path)
	_open_station(station)


func _open_station(index: int) -> void:
	station = clampi(index, 0, TAB_TITLES.size() - 1)
	if is_instance_valid(_deck) and _deck.has_method("set_active_tab"):
		_deck.set_active_tab(station)
	for slot in _station_buttons.size():
		_station_buttons[slot].set_pressed_no_signal(slot == station)
	for child in _body.get_children():
		_body.remove_child(child)
		child.queue_free()
	_progress.read_progress(progress_path)
	_state.read_state(hub_state_path)
	_status.text = (
		"%s · %d / %d · %s"
		% [
			tr("Operations completed"),
			_progress.completed_count(faction),
			Catalog.ORDER[faction].size(),
			tr("%d Tech Points") % _state.tech_points,
		]
	)
	match station:
		0:
			_build_operations_tab()
		1:
			_build_armory_tab()
		2:
			_build_archive_tab()


func _build_operations_tab() -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_body.add_child(row)
	_mission_picker = OptionButton.new()
	_mission_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mission_picker.fit_to_longest_item = false
	for id in Catalog.ORDER[faction]:
		var entry = Catalog.operations()[id]
		var mark := " ✓" if _progress.completed(id) else (" ►" if _progress.is_operation_unlocked(id, faction) else " 🔒")
		_mission_picker.add_item("%s · %s%s" % [entry.number, tr(entry.title), mark])
	_mission_picker.item_selected.connect(_select_mission)
	row.add_child(_mission_picker)
	_difficulty = OptionButton.new()
	for title in ["Story", "Standard", "Veteran", "Brutal"]:
		_difficulty.add_item(tr(title))
	_difficulty.select(1)
	row.add_child(_difficulty)
	_start_button = _button(row, "Deploy", _deploy)
	_start_button.theme_type_variation = "BattlePrimaryButton"
	_summary = _label(_body, "", 15)
	_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_summary.max_lines_visible = 4
	_challenge = OptionButton.new()
	for title in ["Standard mission", "Lean deployment", "Reinforced garrison"]:
		_challenge.add_item(tr(title))
	_body.add_child(_challenge)
	var next_id = _progress.next_uncompleted_operation(faction)
	var default_idx = maxi(0, Catalog.ORDER[faction].find(next_id))
	_mission_picker.select(default_idx)
	_select_mission(default_idx)


func _select_mission(index: int) -> void:
	var id: String = Catalog.ORDER[faction][index]
	var entry = Catalog.operations()[id]
	var unlocked: bool = _progress.is_operation_unlocked(id, faction)
	_start_button.disabled = not unlocked
	_summary.text = entry.summary_zh if Globals.options.language == "zh_CN" else entry.summary
	_challenge.visible = id == "command_horizon"
	_challenge.disabled = not _progress.horizon_complete
	_challenge.select(0)


func _deploy() -> void:
	if _starting:
		return
	var launch = load("res://source/main-menu/CampaignLaunch.gd")
	var challenge_id: String = ["", "lean", "reinforced"][_challenge.selected] if _challenge != null else ""
	var settings = launch.settings_for(
		Catalog.ORDER[faction][_mission_picker.selected],
		_difficulty.selected,
		challenge_id,
		hub_state_path
	)
	if settings == null:
		return
	_starting = true
	launch.deploy(self, settings)


func _build_armory_tab() -> void:
	_label(_body, "Exclusive Faction Doctrine (free switch between operations)", 14)
	var doc_row := HBoxContainer.new()
	doc_row.add_theme_constant_override("separation", 8)
	_body.add_child(doc_row)
	var current_doc := str(_state.doctrines.get(faction, ""))
	for doc_id in HubState.DOCTRINES[faction]:
		var doc_title := tr(doc_id.capitalize().replace("_", " "))
		var btn := _button(
			doc_row,
			(tr("%s [ACTIVE]") % doc_title) if current_doc == doc_id else doc_title,
			func():
				_state.choose_doctrine(faction, doc_id, hub_state_path)
				_open_station(1)
		)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	_label(_body, "Unit A/B Mutations (6 per faction · 18 total)", 14)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 6)
	_body.add_child(grid)
	var slots: Dictionary = HubState.FACTION_MUTATIONS.get(faction, {})
	var unlocked: Array = _state.unlocked_mutations.get(faction, [])
	var equipped: Dictionary = _state.equipped_mutations.get(faction, {})
	var f_catalog = load("res://source/match/FactionCatalog.gd")
	for slot in slots:
		var slot_spec: Dictionary = slots[slot]
		var card := HBoxContainer.new()
		card.add_theme_constant_override("separation", 6)
		grid.add_child(card)
		var slot_name := tr(f_catalog.title(faction, slot)) if f_catalog != null else tr(slot)
		var lbl := _label(card, tr("%s (%d TP)") % [slot_name, int(slot_spec.cost)], 13)
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var tip := "A: %s — %s\nB: %s — %s" % [
			tr(str(slot_spec.A.get("title", ""))),
			tr(str(slot_spec.A.get("desc", ""))),
			tr(str(slot_spec.B.get("title", ""))),
			tr(str(slot_spec.B.get("desc", ""))),
		]
		lbl.tooltip_text = tip
		lbl.mouse_filter = Control.MOUSE_FILTER_PASS
		if slot not in unlocked:
			var ubtn := _button(
				card,
				"Unlock",
				func():
					if _state.unlock_mutation(faction, slot, hub_state_path):
						_open_station(1)
			)
			ubtn.tooltip_text = tip
			ubtn.disabled = _state.tech_points < int(slot_spec.cost)
		else:
			var eq := str(equipped.get(slot, ""))
			for branch in ["A", "B"]:
				var bspec: Dictionary = slot_spec[branch]
				var bbtn := _button(
					card,
					branch + (" *" if eq == branch else ""),
					func():
						if _state.equip_mutation(faction, slot, branch, hub_state_path):
							_open_station(1)
				)
				bbtn.tooltip_text = "%s: %s" % [
					tr(str(bspec.get("title", ""))),
					tr(str(bspec.get("desc", ""))),
				]
				bbtn.custom_minimum_size.x = 44


func _build_archive_tab() -> void:
	_label(_body, tr("Black Box Archive: %d/16") % _state.black_boxes.size(), 16)
	var choice_text := tr("Causal Choices Recorded: %d/3") % _state.moral_choices.size()
	_label(_body, choice_text, 14)
	var medal_text := tr("Tactical Academy Medals: %d/5") % _state.academy_medals.size()
	_label(_body, medal_text, 14)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_body.add_child(row)
	for i in range(1, 6):
		_button(
			row,
			tr("Trial 0%d") % i,
			func():
				var acad = load("res://source/match/academy/TacticalAcademy.gd")
				if acad != null:
					var trial = acad.launch_trial(i)
					if trial != null:
						get_tree().root.add_child(trial)
						get_tree().current_scene = trial
						queue_free()
		)
