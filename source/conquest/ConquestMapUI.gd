extends Control

## Star-map UI for Meridian Conquest (3 Acts, 12 Nodes, 6 Battalions, Ascension 1..10, Mutators & 3-Choice Decree Draft).
signal node_chosen(node_id: String)

const ArtTheme = preload("res://source/main-menu/ArtTheme.gd")
const MenuChrome = preload("res://source/main-menu/MenuChrome.gd")
const ConquestStateScript = preload("res://source/conquest/ConquestState.gd")
const ConquestMutators = preload("res://source/conquest/ConquestMutators.gd")

const NODE_KIND_LABELS: Dictionary = {
	"skirmish": "Skirmish",
	"relay": "Relay Domination",
	"elite": "Elite Encounter",
	"act_boss": "Act Boss",
	"final_boss": "Final Boss",
}

const STAT_LABELS: Dictionary = {
	"hp_mult": "Hull HP",
	"damage_mult": "Damage",
	"speed_mult": "Move Speed",
	"cooldown_mult": "Cooldown",
	"economy_mult": "Economy",
	"vision_mult": "Sensor Range",
	"train_speed_mult": "Training Speed",
	"range_bonus": "Weapon Range",
	"shields_bonus": "Shields",
	"starting_a": "Starting Materials",
	"starting_b": "Starting Refined Cores",
}

const DOCTRINE_LABELS: Dictionary = {
	"iron_blitz": "Iron Blitz",
	"fortress_doctrine": "Fortress Doctrine",
	"phase_overload": "Phase Overload",
	"continuous_coherence": "Continuous Coherence",
	"guerrilla_insurgency": "Guerrilla Insurgency",
	"salvage_war_machine": "Salvage War Machine",
}

const MAP_TITLES: Dictionary = {
	"DesertFrontierMap": "Desert Frontier",
	"RedrockDivideMap": "Redrock Divide",
	"AlpineRelayMap": "Alpine Relay",
	"SaltwindBasinMap": "Saltwind Basin",
	"EmberworksMap": "Emberworks",
	"CoastalFoundryMap": "Coastal Foundry",
	"GlacierNarrowsMap": "Glacier Narrows",
	"PinebreakValleyMap": "Pinebreak Valley",
	"CopperBadlandsMap": "Copper Badlands",
	"ShatteredOasisMap": "Shattered Oasis",
	"VerdantCommonsMap": "Verdant Commons",
	"FrostboundCrownMap": "Frostbound Crown",
}

var state = null
var _root_vbox: VBoxContainer = null
var _header_label: Label = null
var _battalion_option: OptionButton = null
var _ascension_option: OptionButton = null
var _new_run_button: Button = null
var _acts_wrapper: Control = null
var _edges_canvas: Control = null
var _acts_row: HBoxContainer = null
var _node_details_label: Label = null
var _mutators_box: VBoxContainer = null
var _decrees_box: VBoxContainer = null
var _draft_box: VBoxContainer = null
var _roll_draft_button: Button = null
var _draft_hint_label: Label = null
var _draft_choices_box: VBoxContainer = null
var _draft_choices: Array[String] = []
var _deploy_button: Button = null
var _main_menu_button: Button = null
var _footer_label: Label = null
var _node_buttons: Dictionary = {}
var _syncing_controls: bool = false
var _launching: bool = false


class StarMapEdges:
	extends Control
	var owner_ui = null

	func _draw() -> void:
		if owner_ui == null or owner_ui.state == null:
			return
		var nodes: Array = owner_ui.state.nodes
		var btns: Dictionary = owner_ui._node_buttons
		var base_xform: Transform2D = get_global_transform().affine_inverse()
		for n in nodes:
			var nid: String = str(n.get("id", ""))
			var src_btn: Control = btns.get(nid)
			if not is_instance_valid(src_btn):
				continue
			var src_rect: Rect2 = src_btn.get_global_rect()
			var p0: Vector2 = base_xform * Vector2(src_rect.end.x, src_rect.get_center().y)
			for target_id in n.get("next", []):
				var dst_btn: Control = btns.get(str(target_id))
				if not is_instance_valid(dst_btn):
					continue
				var dst_rect: Rect2 = dst_btn.get_global_rect()
				var p1: Vector2 = base_xform * Vector2(dst_rect.position.x, dst_rect.get_center().y)
				var active_edge: bool = bool(n.get("cleared", false)) or owner_ui.state.is_node_reachable(str(target_id))
				var col: Color = ArtTheme.accent() if active_edge else Color(0.45, 0.52, 0.58, 0.42)
				var width: float = 2.5 if active_edge else 1.5
				draw_line(p0, p1, col, width, true)
				draw_circle(p0, 3.0, col)
				draw_circle(p1, 3.0, col)


func _ready() -> void:
	name = "ConquestMapUI"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = ArtTheme.create()
	if state == null:
		var active = ConquestStateScript.get_active_run(get_tree())
		if active != null:
			state = active
		else:
			state = ConquestStateScript.new()
			state.read_meta()
			state.start_run(
				{
					"seed": (int(Time.get_unix_time_from_system()) & 0x7fffffff) | 1,
					"battalion": 0,
					"ascension": 1,
				}
			)
			ConquestStateScript.set_active_run(state, get_tree())
	_build_ui()
	refresh()


func _build_ui() -> void:
	var backdrop = load("res://source/main-menu/ArtBackdrop.gd").new()
	backdrop.name = "Backdrop"
	backdrop.dim = 0.56
	backdrop.left_focus = 0.35
	backdrop.set_accent(ArtTheme.accent())
	add_child(backdrop)

	var margin := MarginContainer.new()
	margin.name = "Margin"
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for edge in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + edge, 24)
	for edge in ["top", "bottom"]:
		margin.add_theme_constant_override("margin_" + edge, 16)
	add_child(margin)

	_root_vbox = VBoxContainer.new()
	_root_vbox.name = "Layout"
	_root_vbox.add_theme_constant_override("separation", 12)
	margin.add_child(_root_vbox)

	# Header bar with Battalion & Ascension selectors
	var top_bar := HBoxContainer.new()
	top_bar.name = "TopBar"
	top_bar.add_theme_constant_override("separation", 12)
	_root_vbox.add_child(top_bar)

	_header_label = Label.new()
	_header_label.name = "Header"
	_header_label.text = tr("Meridian Conquest")
	_header_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_header_label.add_theme_font_override("font", ArtTheme.heading_font())
	_header_label.add_theme_font_size_override("font_size", 22)
	_header_label.add_theme_color_override("font_color", ArtTheme.accent())
	top_bar.add_child(_header_label)

	var bat_lbl := Label.new()
	bat_lbl.text = tr("Battalion")
	bat_lbl.add_theme_font_size_override("font_size", 13)
	bat_lbl.add_theme_color_override("font_color", ArtTheme.MUTED)
	top_bar.add_child(bat_lbl)

	_battalion_option = OptionButton.new()
	_battalion_option.name = "BattalionSelector"
	_battalion_option.custom_minimum_size = Vector2(230, 34)
	for b in ConquestStateScript.BATTALIONS:
		_battalion_option.add_item(tr(str(b.name)))
	_battalion_option.item_selected.connect(_on_battalion_selected)
	top_bar.add_child(_battalion_option)

	var asc_lbl := Label.new()
	asc_lbl.text = tr("Ascension")
	asc_lbl.add_theme_font_size_override("font_size", 13)
	asc_lbl.add_theme_color_override("font_color", ArtTheme.MUTED)
	top_bar.add_child(asc_lbl)

	_ascension_option = OptionButton.new()
	_ascension_option.name = "AscensionSelector"
	_ascension_option.custom_minimum_size = Vector2(110, 34)
	_ascension_option.item_selected.connect(_on_ascension_selected)
	top_bar.add_child(_ascension_option)

	_new_run_button = Button.new()
	_new_run_button.name = "NewRunButton"
	_new_run_button.text = tr("New Run")
	_new_run_button.custom_minimum_size = Vector2(104, 34)
	_new_run_button.pressed.connect(_on_new_run_pressed)
	top_bar.add_child(_new_run_button)

	# Main workspace: Star-Map Graph (left) + Intel / Mutators / Decree Draft (right)
	var body := HBoxContainer.new()
	body.name = "Workspace"
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 16)
	_root_vbox.add_child(body)

	var map_panel := PanelContainer.new()
	map_panel.name = "StarMapPanel"
	map_panel.theme_type_variation = "HudHousing"
	map_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_panel.size_flags_stretch_ratio = 1.65
	body.add_child(map_panel)

	_acts_wrapper = Control.new()
	_acts_wrapper.name = "StarMapWrapper"
	_acts_wrapper.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_acts_wrapper.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_acts_wrapper.resized.connect(_queue_redraw_edges)
	map_panel.add_child(_acts_wrapper)

	_edges_canvas = StarMapEdges.new()
	_edges_canvas.name = "StarMapEdges"
	_edges_canvas.owner_ui = self
	_edges_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_edges_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_acts_wrapper.add_child(_edges_canvas)

	_acts_row = HBoxContainer.new()
	_acts_row.name = "ActsRow"
	_acts_row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_acts_row.add_theme_constant_override("separation", 28)
	_acts_wrapper.add_child(_acts_row)

	# Right intel column
	var side_panel := PanelContainer.new()
	side_panel.name = "IntelPanel"
	side_panel.theme_type_variation = "HudHousing"
	side_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side_panel.size_flags_stretch_ratio = 1.0
	side_panel.custom_minimum_size.x = 340
	body.add_child(side_panel)

	var side_col := VBoxContainer.new()
	side_col.add_theme_constant_override("separation", 10)
	side_panel.add_child(side_col)

	MenuChrome.nameplate_heading(side_col, tr("Theater Intel"))

	var node_socket := PanelContainer.new()
	node_socket.theme_type_variation = "HudSocket"
	side_col.add_child(node_socket)

	_node_details_label = Label.new()
	_node_details_label.name = "NodeDetails"
	_node_details_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_node_details_label.add_theme_font_size_override("font_size", 13)
	node_socket.add_child(_node_details_label)

	var mut_heading := Label.new()
	mut_heading.text = tr("Mutators")
	mut_heading.theme_type_variation = "HudHeading"
	mut_heading.add_theme_font_size_override("font_size", 14)
	side_col.add_child(mut_heading)

	_mutators_box = VBoxContainer.new()
	_mutators_box.name = "MutatorsBox"
	_mutators_box.add_theme_constant_override("separation", 4)
	side_col.add_child(_mutators_box)

	var dec_heading := Label.new()
	dec_heading.text = tr("Active Decrees")
	dec_heading.theme_type_variation = "HudHeading"
	dec_heading.add_theme_font_size_override("font_size", 14)
	side_col.add_child(dec_heading)

	_decrees_box = VBoxContainer.new()
	_decrees_box.name = "DecreesBox"
	_decrees_box.add_theme_constant_override("separation", 4)
	side_col.add_child(_decrees_box)

	_draft_box = VBoxContainer.new()
	_draft_box.name = "DraftPanel"
	_draft_box.add_theme_constant_override("separation", 6)
	_draft_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side_col.add_child(_draft_box)

	var draft_head := HBoxContainer.new()
	draft_head.add_theme_constant_override("separation", 8)
	_draft_box.add_child(draft_head)

	var draft_lbl := Label.new()
	draft_lbl.text = tr("Tactical Decree Draft")
	draft_lbl.theme_type_variation = "HudHeading"
	draft_lbl.add_theme_font_size_override("font_size", 14)
	draft_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	draft_head.add_child(draft_lbl)

	_roll_draft_button = Button.new()
	_roll_draft_button.name = "RollDraftButton"
	_roll_draft_button.text = tr("Roll 3")
	_roll_draft_button.custom_minimum_size = Vector2(76, 28)
	_roll_draft_button.pressed.connect(_on_roll_draft_pressed)
	draft_head.add_child(_roll_draft_button)

	_draft_hint_label = Label.new()
	_draft_hint_label.name = "DraftHintLabel"
	_draft_hint_label.add_theme_font_size_override("font_size", 11)
	_draft_hint_label.add_theme_color_override("font_color", ArtTheme.MUTED)
	_draft_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_draft_box.add_child(_draft_hint_label)

	_draft_choices_box = VBoxContainer.new()
	_draft_choices_box.name = "DraftChoices"
	_draft_choices_box.add_theme_constant_override("separation", 6)
	_draft_box.add_child(_draft_choices_box)

	# Footer bar with Return & Deploy Node buttons
	var footer := HBoxContainer.new()
	footer.name = "FooterBar"
	footer.add_theme_constant_override("separation", 12)
	_root_vbox.add_child(footer)

	_main_menu_button = Button.new()
	_main_menu_button.name = "MainMenuButton"
	_main_menu_button.text = tr("Main menu")
	_main_menu_button.custom_minimum_size = Vector2(140, 40)
	_main_menu_button.pressed.connect(_on_main_menu_pressed)
	footer.add_child(_main_menu_button)

	_footer_label = Label.new()
	_footer_label.name = "Footer"
	_footer_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_footer_label.add_theme_font_size_override("font_size", 13)
	_footer_label.add_theme_color_override("font_color", ArtTheme.MUTED)
	_footer_label.text = ""
	footer.add_child(_footer_label)

	_deploy_button = Button.new()
	_deploy_button.name = "DeployNodeButton"
	_deploy_button.text = tr("Deploy Node")
	_deploy_button.theme_type_variation = "BattlePrimaryButton"
	_deploy_button.custom_minimum_size = Vector2(220, 42)
	_deploy_button.pressed.connect(_on_deploy_pressed)
	footer.add_child(_deploy_button)


func _clear_children(node: Node) -> void:
	if node == null:
		return
	for c in node.get_children():
		node.remove_child(c)
		c.queue_free()


func refresh() -> void:
	if _acts_row == null:
		return
	_clear_children(_acts_row)
	_node_buttons.clear()
	if state == null:
		_header_label.text = tr("Meridian Conquest")
		return

	_sync_selectors()

	var bat_name: String = ""
	var bat_faction: String = ""
	if state.battalion_index >= 0 and state.battalion_index < state.BATTALIONS.size():
		var b: Dictionary = state.BATTALIONS[state.battalion_index]
		bat_name = str(b.name)
		bat_faction = tr(str(b.faction).capitalize())
	_header_label.text = (
		"%s · %s · %s %d · %s %d"
		% [tr("Meridian Conquest"), tr(bat_name), tr("Ascension"), int(state.ascension), tr("Seed"), int(state.seed_value)]
	)

	for act_num in range(1, 4):
		var col := VBoxContainer.new()
		col.name = "Act_%d" % act_num
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.alignment = BoxContainer.ALIGNMENT_CENTER
		col.add_theme_constant_override("separation", 14)
		_acts_row.add_child(col)

		var act_lbl := Label.new()
		act_lbl.text = "%s %d" % [tr("Act"), act_num]
		act_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		act_lbl.add_theme_font_override("font", ArtTheme.heading_font())
		act_lbl.add_theme_color_override("font_color", ArtTheme.accent())
		col.add_child(act_lbl)

		for n in state.nodes:
			if int(n.get("act", 0)) != act_num:
				continue
			var btn := Button.new()
			var nid: String = str(n.get("id", ""))
			btn.name = "Node_" + nid
			btn.custom_minimum_size = Vector2(0, 56)
			var is_cleared: bool = bool(n.get("cleared", false))
			var is_current: bool = nid == state.current_node_id
			var status := "✓" if is_cleared else ("●" if is_current else "○")
			var map_base: String = str(n.get("map_path", "")).get_file().get_basename()
			var map_label: String = tr(MAP_TITLES.get(map_base, map_base.replace("Map", "")))
			var raw_kind: String = str(n.get("kind", "skirmish"))
			var kind_label: String = tr(NODE_KIND_LABELS.get(raw_kind, raw_kind.replace("_", " ").capitalize()))
			btn.text = "%s %s · %s\n%s" % [status, nid.to_upper(), kind_label, map_label]
			var mut_id: String = str(n.get("mutator", ""))
			var mut_def: Dictionary = ConquestMutators.MUTATOR_DEFS.get(mut_id, {})
			btn.tooltip_text = "%s: %s" % [tr(str(mut_def.get("title", mut_id))), tr(str(mut_def.get("description", "")))]
			btn.disabled = not state.is_node_reachable(nid)
			if is_current and not btn.disabled:
				btn.theme_type_variation = "BattlePrimaryButton"
			btn.pressed.connect(_on_node_pressed.bind(nid))
			col.add_child(btn)
			_node_buttons[nid] = btn

	_refresh_intel_sidebar()
	var force_labels: Array[String] = []
	var fac_catalog = load("res://source/match/FactionCatalog.gd")
	var fac_id: String = str(state.BATTALIONS[clampi(state.battalion_index, 0, state.BATTALIONS.size() - 1)].faction)
	for role in state.starting_forces:
		force_labels.append(tr(fac_catalog.title(fac_id, str(role)) if fac_catalog != null else str(role)))
	_footer_label.text = (
		"%s · %s: %d | %s: %d | %s: %s"
		% [
			bat_faction,
			tr("Active Decrees"),
			state.active_decrees.size(),
			tr("Mutators"),
			state.active_mutators.size(),
			tr("Forces"),
			", ".join(force_labels),
		]
	)
	if _deploy_button != null:
		_deploy_button.disabled = (
			_launching
			or state.run_ended
			or state.current_node_id.is_empty()
			or not state.is_node_reachable(state.current_node_id)
		)
	_queue_redraw_edges()


func _sync_selectors() -> void:
	_syncing_controls = true
	if _battalion_option != null:
		_battalion_option.select(clampi(state.battalion_index, 0, _battalion_option.item_count - 1))
	if _ascension_option != null:
		_ascension_option.clear()
		var max_asc: int = clampi(int(state.max_ascension), 1, ConquestStateScript.MAX_ASCENSION)
		var target_max: int = maxi(max_asc, int(state.ascension))
		for a in range(1, target_max + 1):
			_ascension_option.add_item("%s %d" % [tr("Asc"), a], a)
		var sel_idx: int = clampi(int(state.ascension) - 1, 0, maxi(0, _ascension_option.item_count - 1))
		_ascension_option.select(sel_idx)
	_syncing_controls = false


func _refresh_intel_sidebar() -> void:
	if state == null:
		return
	var cur := {}
	for n in state.nodes:
		if str(n.get("id", "")) == state.current_node_id:
			cur = n
			break
	if cur.is_empty() and not state.nodes.is_empty():
		cur = state.nodes[0]
	var bat: Dictionary = state.BATTALIONS[clampi(state.battalion_index, 0, state.BATTALIONS.size() - 1)]
	if _node_details_label != null:
		var map_base: String = str(cur.get("map_path", "")).get_file().get_basename()
		var map_name: String = tr(MAP_TITLES.get(map_base, map_base.replace("Map", "")))
		var mut_id: String = str(cur.get("mutator", ""))
		var mut_title: String = tr(str(ConquestMutators.MUTATOR_DEFS.get(mut_id, {}).get("title", mut_id)))
		var status_str: String = (
			tr("Run Victory") if state.victory else (tr("Run Defeat") if state.run_ended else tr("Ready to Deploy"))
		)
		var raw_kind: String = str(cur.get("kind", "skirmish"))
		var kind_str: String = tr(NODE_KIND_LABELS.get(raw_kind, raw_kind.replace("_", " ").capitalize()))
		var doc_id: String = str(bat.doctrine)
		var doc_str: String = tr(DOCTRINE_LABELS.get(doc_id, doc_id.replace("_", " ").capitalize()))
		_node_details_label.text = (
			"%s: %s (%s)\n%s: %s · %s: %s\n%s: %s\n%s: %s (%s)"
			% [
				tr("Node"),
				str(cur.get("id", "")).to_upper(),
				kind_str,
				tr("Sector"),
				map_name,
				tr("Hostile"),
				tr(str(cur.get("enemy_faction", "helix")).capitalize()),
				tr("Zone Mutator"),
				mut_title,
				tr("Status"),
				status_str,
				doc_str,
			]
		)

	if _mutators_box != null:
		_clear_children(_mutators_box)
		var shown_muts: Array[String] = []
		for m in state.active_mutators:
			if str(m) not in shown_muts:
				shown_muts.append(str(m))
		var node_mut: String = str(cur.get("mutator", ""))
		if not node_mut.is_empty() and node_mut not in shown_muts:
			shown_muts.append(node_mut)
		if shown_muts.is_empty():
			var empty_m := Label.new()
			empty_m.text = tr("None active")
			empty_m.add_theme_font_size_override("font_size", 12)
			empty_m.add_theme_color_override("font_color", ArtTheme.MUTED)
			_mutators_box.add_child(empty_m)
		else:
			for m_id in shown_muts:
				var def: Dictionary = ConquestMutators.MUTATOR_DEFS.get(m_id, {})
				var pill := PanelContainer.new()
				pill.theme_type_variation = "HudCard"
				pill.tooltip_text = tr(str(def.get("description", "")))
				_mutators_box.add_child(pill)
				var lbl := Label.new()
				lbl.text = "%s — %s" % [tr(str(def.get("title", m_id))), tr(str(def.get("description", "")))]
				lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				lbl.add_theme_font_size_override("font_size", 11)
				pill.add_child(lbl)

	if _decrees_box != null:
		_clear_children(_decrees_box)
		if state.active_decrees.is_empty():
			var empty_d := Label.new()
			empty_d.text = tr("Clear a node to draft tactical decrees.")
			empty_d.add_theme_font_size_override("font_size", 12)
			empty_d.add_theme_color_override("font_color", ArtTheme.MUTED)
			_decrees_box.add_child(empty_d)
		else:
			var badges := FlowContainer.new()
			badges.add_theme_constant_override("h_separation", 6)
			badges.add_theme_constant_override("v_separation", 4)
			_decrees_box.add_child(badges)
			for d_id in state.active_decrees:
				var spec: Dictionary = ConquestMutators.DECREE_DEFS.get(d_id, {})
				var st_key: String = str(spec.get("stat", ""))
				var st_lbl: String = tr(STAT_LABELS.get(st_key, st_key))
				var badge := PanelContainer.new()
				badge.theme_type_variation = "HudCard"
				badge.tooltip_text = "%s (%s %+0.2f)" % [tr(str(spec.get("title", d_id))), st_lbl, float(spec.get("delta", 0.0))]
				badges.add_child(badge)
				var lbl := Label.new()
				lbl.text = tr(str(spec.get("title", d_id)))
				lbl.add_theme_font_size_override("font_size", 11)
				badge.add_child(lbl)

	_refresh_draft_choices()


func _refresh_draft_choices() -> void:
	if _draft_choices_box == null or state == null:
		return
	_clear_children(_draft_choices_box)
	var can_draft: bool = bool(state.get("pending_decree_draft")) and not state.run_ended
	if _roll_draft_button != null:
		_roll_draft_button.disabled = not can_draft
	if _draft_hint_label != null:
		_draft_hint_label.text = (
			tr("Victory! Choose 1 Tactical Decree before advancing.")
			if can_draft
			else tr("Win a node to unlock a 3-choice Tactical Decree draft.")
		)
	if _draft_choices.is_empty():
		_draft_choices = state.roll_decree_choices(3)
	for d_id in _draft_choices:
		var spec: Dictionary = ConquestMutators.DECREE_DEFS.get(d_id, {})
		var st_key: String = str(spec.get("stat", ""))
		var st_lbl: String = tr(STAT_LABELS.get(st_key, st_key))
		var btn := Button.new()
		btn.name = "Draft_" + d_id
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.custom_minimum_size.y = 32
		btn.text = "%s (%s %+0.2f)" % [tr(str(spec.get("title", d_id))), st_lbl, float(spec.get("delta", 0.0))]
		btn.disabled = not can_draft
		btn.pressed.connect(_on_pick_decree.bind(d_id))
		_draft_choices_box.add_child(btn)


func _queue_redraw_edges() -> void:
	if is_instance_valid(_edges_canvas):
		_edges_canvas.queue_redraw()
		_edges_canvas.call_deferred("queue_redraw")


func _on_node_pressed(node_id: String) -> void:
	if state != null and state.select_node(node_id):
		node_chosen.emit(node_id)
		refresh()


func _on_battalion_selected(index: int) -> void:
	if _syncing_controls or state == null:
		return
	state.start_run({"seed": state.seed_value, "battalion": index, "ascension": state.ascension})
	ConquestStateScript.set_active_run(state, get_tree())
	_draft_choices.clear()
	refresh()


func _on_ascension_selected(index: int) -> void:
	if _syncing_controls or state == null:
		return
	var asc: int = _ascension_option.get_item_id(index)
	state.start_run({"seed": state.seed_value, "battalion": state.battalion_index, "ascension": asc})
	ConquestStateScript.set_active_run(state, get_tree())
	_draft_choices.clear()
	refresh()


func _on_new_run_pressed() -> void:
	if state == null:
		return
	var next_seed: int = (int(state.seed_value) * 1664525 + 1013904223) & 0x7fffffff
	if next_seed <= 0:
		next_seed = 424242
	state.start_run({"seed": next_seed, "battalion": state.battalion_index, "ascension": state.ascension})
	ConquestStateScript.set_active_run(state, get_tree())
	_draft_choices.clear()
	refresh()


func _on_roll_draft_pressed() -> void:
	if state == null or not bool(state.get("pending_decree_draft")) or state.run_ended:
		return
	_draft_choices = state.roll_decree_choices(3)
	_refresh_draft_choices()


func _on_pick_decree(decree_id: String) -> void:
	if state != null and bool(state.get("pending_decree_draft")) and not state.run_ended and state.pick_decree(decree_id):
		state.pending_decree_draft = false
		_draft_choices.clear()
		refresh()


func _on_deploy_pressed() -> void:
	if _launching or state == null:
		return
	_launching = true
	if _deploy_button != null:
		_deploy_button.disabled = true
	var game: Node = await state.launch_current_node(get_tree())
	if game == null:
		_launching = false
		refresh()
		return
	if is_inside_tree() and get_parent() == get_tree().root and self != game:
		queue_free()


func _on_main_menu_pressed() -> void:
	ConquestStateScript.clear_active_run(get_tree())
	var transition = get_node_or_null("/root/ScreenTransition")
	if transition != null and transition.has_method("goto_scene"):
		transition.goto_scene("res://source/main-menu/Main.tscn")
	else:
		get_tree().change_scene_to_file("res://source/main-menu/Main.tscn")
