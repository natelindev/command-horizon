extends Control

const Lore = preload("res://source/lore/WorldLore.gd")
const Factions = preload("res://source/match/FactionCatalog.gd")
const ArtTheme = preload("res://source/main-menu/ArtTheme.gd")
const Artwork = preload("res://source/main-menu/ArtworkCatalog.gd")
const MenuChrome = preload("res://source/main-menu/MenuChrome.gd")

const TABS = [
	{"id": "split", "label": "The Split", "art": "res://assets/ui/art/river-city-menu.png"},
	{"id": "bastion", "label": "Bastion", "art": "res://assets/ui/art/bastion-foundry-dawn.png"},
	{"id": "helix", "label": "Helix", "art": "res://assets/ui/art/helix-relay-night.png"},
	{
		"id": "frontier",
		"label": "Frontier",
		"art": "res://assets/ui/art/frontier-convoy-sunset.png"
	},
]
const FACTION_PREVIEW_ROLES = {
	"bastion": ["Infantry", "Tank", "CombatRobot", "AdvancedTank", "Helicopter"],
	"helix": ["Infantry", "Tank", "CombatRobot", "AdvancedTank", "Helicopter"],
	"frontier": ["Infantry", "Tank", "CombatRobot", "AdvancedTank", "Drone"],
}

var _backdrop
var _header = {}
var _tab_buttons = []
var _art_rect: TextureRect
var _portrait_frame: PanelContainer
var _portrait_rect: TextureRect
var _unit_strip: HBoxContainer
var _left_caption: Label
var _left_motto: Label
var _dossier_heading: PanelContainer
var _dossier_title: Label
var _dossier_sub: Label
var _dossier_body: VBoxContainer
var _active_tab = 0
var _viewport_container: SubViewportContainer
var _viewport: SubViewport
var _turntable: Node3D
var _damage_fx_root: Node3D
var _damage_active: bool = false
var _firing_range_game: Node = null
var _damage_toggle_btn: Button
var _range_btn: Button


func _ready():
	ArtTheme.Console.use_faction("bastion")
	theme = ArtTheme.create()

	_backdrop = load("res://source/main-menu/ArtBackdrop.gd").new()
	_backdrop.dim = .54
	_backdrop.left_focus = 0.35
	_backdrop.set_accent(ArtTheme.accent())
	add_child(_backdrop)

	var margin = MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for edge in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + edge, 26)
	for edge in ["top", "bottom"]:
		margin.add_theme_constant_override("margin_" + edge, 16)
	add_child(margin)

	var page = VBoxContainer.new()
	page.add_theme_constant_override("separation", 12)
	margin.add_child(page)

	var tab_bar = HBoxContainer.new()
	tab_bar.add_theme_constant_override("separation", 6)
	var group = ButtonGroup.new()
	for idx in TABS.size():
		var btn = Button.new()
		btn.name = "FactionTab_" + TABS[idx].id
		btn.text = tr(TABS[idx].label)
		btn.toggle_mode = true
		btn.button_group = group
		btn.custom_minimum_size = Vector2(96, 34)
		btn.pressed.connect(_select_tab.bind(idx))
		tab_bar.add_child(btn)
		_tab_buttons.append(btn)

	_header = MenuChrome.screen_header(
		page,
		tr("WORLD & FACTIONS"),
		tr("THE ORIGIN OF THE SPLIT · THREE FORCES OF THE NEW FRONTIER"),
		tab_bar
	)

	var spread = HBoxContainer.new()
	spread.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spread.add_theme_constant_override("separation", 16)
	page.add_child(spread)

	# Left visual showcase column (key art, commander portrait, unit icons, motto).
	var left_panel = PanelContainer.new()
	left_panel.theme_type_variation = "HudHousing"
	left_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_panel.size_flags_stretch_ratio = 0.95
	spread.add_child(left_panel)

	var left_col = VBoxContainer.new()
	left_col.add_theme_constant_override("separation", 10)
	left_panel.add_child(left_col)

	var art_socket = PanelContainer.new()
	art_socket.theme_type_variation = "HudSocket"
	art_socket.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_col.add_child(art_socket)

	_art_rect = TextureRect.new()
	_art_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_art_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_art_rect.custom_minimum_size = Vector2(260, 120)
	art_socket.add_child(_art_rect)

	var turnt_socket = PanelContainer.new()
	turnt_socket.theme_type_variation = "HudSocket"
	turnt_socket.custom_minimum_size = Vector2(260, 150)
	left_col.add_child(turnt_socket)
	_build_turntable_viewport(turnt_socket)

	var sandbox_row = HBoxContainer.new()
	sandbox_row.add_theme_constant_override("separation", 8)
	left_col.add_child(sandbox_row)
	_damage_toggle_btn = Button.new()
	_damage_toggle_btn.text = tr("Toggle Damage State")
	_damage_toggle_btn.toggle_mode = true
	_damage_toggle_btn.toggled.connect(toggle_damage_state)
	sandbox_row.add_child(_damage_toggle_btn)
	_range_btn = Button.new()
	_range_btn.text = tr("Firing Range")
	_range_btn.pressed.connect(enter_firing_range)
	sandbox_row.add_child(_range_btn)

	var identity_row = HBoxContainer.new()
	identity_row.add_theme_constant_override("separation", 10)
	left_col.add_child(identity_row)

	_portrait_frame = PanelContainer.new()
	_portrait_frame.theme_type_variation = "HudSocket"
	_portrait_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	identity_row.add_child(_portrait_frame)

	_portrait_rect = TextureRect.new()
	_portrait_rect.custom_minimum_size = Vector2(64, 64)
	_portrait_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_portrait_frame.add_child(_portrait_rect)

	var motto_col = VBoxContainer.new()
	motto_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	motto_col.alignment = BoxContainer.ALIGNMENT_CENTER
	motto_col.add_theme_constant_override("separation", 4)
	identity_row.add_child(motto_col)

	_left_caption = _label(motto_col, "", 12, ArtTheme.MUTED)
	_left_caption.add_theme_font_override("font", ArtTheme.heading_font())
	_left_motto = _label(motto_col, "", 15, ArtTheme.IVORY)

	_unit_strip = HBoxContainer.new()
	_unit_strip.add_theme_constant_override("separation", 8)
	left_col.add_child(_unit_strip)

	# Right dossier column.
	var right_panel = PanelContainer.new()
	right_panel.theme_type_variation = "HudHousing"
	right_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_panel.size_flags_stretch_ratio = 1.25
	spread.add_child(right_panel)

	var right_col = VBoxContainer.new()
	right_col.add_theme_constant_override("separation", 10)
	right_panel.add_child(right_col)

	_dossier_heading = MenuChrome.nameplate_heading(right_col, tr("The Split"))
	_dossier_title = _label(right_col, "", 24, ArtTheme.IVORY)
	_dossier_title.add_theme_font_override("font", ArtTheme.heading_font())
	_dossier_sub = _label(right_col, "", 14, ArtTheme.accent())

	var scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_col.add_child(scroll)

	_dossier_body = VBoxContainer.new()
	_dossier_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dossier_body.add_theme_constant_override("separation", 10)
	scroll.add_child(_dossier_body)

	var footer = HBoxContainer.new()
	footer.add_theme_constant_override("separation", 10)
	page.add_child(footer)
	var back = Button.new()
	back.text = tr("Back")
	back.custom_minimum_size = Vector2(130, 40)
	back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	back.pressed.connect(_back)
	footer.add_child(back)

	var footer_spacer = Control.new()
	footer_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	footer.add_child(footer_spacer)

	var workshop_bar = HBoxContainer.new()
	workshop_bar.name = "WorkshopBar"
	workshop_bar.add_theme_constant_override("separation", 8)
	footer.add_child(workshop_bar)

	var editor_btn = Button.new()
	editor_btn.name = "ScenarioEditor"
	editor_btn.text = tr("SCENARIO EDITOR")
	editor_btn.theme_type_variation = "BattleQuietButton"
	editor_btn.custom_minimum_size = Vector2(150, 36)
	editor_btn.pressed.connect(func(): _open_scene("res://source/scenario/ScenarioEditor.tscn"))
	workshop_bar.add_child(editor_btn)

	var gallery_btn = Button.new()
	gallery_btn.name = "ModelGallery"
	gallery_btn.text = tr("MODEL GALLERY")
	gallery_btn.theme_type_variation = "BattleQuietButton"
	gallery_btn.custom_minimum_size = Vector2(150, 36)
	gallery_btn.pressed.connect(func(): _open_scene("res://source/showcase/ModelGalleryMatch.tscn"))
	workshop_bar.add_child(gallery_btn)

	_select_tab(0)
	back.grab_focus()
	MenuChrome.animate_entrance(spread, 8.0, 0.2)


func _select_tab(idx: int):
	_active_tab = idx
	var entry = TABS[idx]
	var theme_faction = "bastion" if entry.id == "split" else entry.id
	ArtTheme.Console.use_faction(theme_faction)
	theme = ArtTheme.create()
	_backdrop.set_accent(ArtTheme.accent())
	_backdrop.show_art(entry.art)
	MenuChrome.sync_header_accent(_header, ArtTheme.accent())

	for i in _tab_buttons.size():
		var btn: Button = _tab_buttons[i]
		btn.set_pressed_no_signal(i == idx)
		btn.theme_type_variation = "BattlePrimaryButton" if i == idx else "BattleQuietButton"

	_art_rect.texture = load(entry.art)
	_refresh_turntable_model(theme_faction)
	for child in _unit_strip.get_children():
		child.queue_free()
	for child in _dossier_body.get_children():
		child.queue_free()

	var heading_lbl: Label = _dossier_heading.get_child(0)
	heading_lbl.text = tr(entry.label)
	heading_lbl.add_theme_color_override("font_color", ArtTheme.accent())
	_dossier_sub.add_theme_color_override("font_color", ArtTheme.accent())

	if entry.id == "split":
		_portrait_frame.visible = false
		_unit_strip.visible = false
		_left_caption.text = tr("COMMAND HORIZON")
		_left_motto.text = tr(Lore.TAGLINE)
		_dossier_title.text = tr(Lore.TITLE)
		_dossier_sub.text = tr(Lore.TAGLINE)
		for block in [Lore.OPENING, Lore.TURN, Lore.CONFLICT]:
			var card = PanelContainer.new()
			card.theme_type_variation = "HudCard"
			_dossier_body.add_child(card)
			_label(card, block, 14, ArtTheme.IVORY)
	else:
		var f_data = Lore.FACTIONS[entry.id]
		_portrait_frame.visible = true
		_portrait_rect.texture = Artwork.commander(entry.id)
		_left_caption.text = tr(f_data.role)
		_left_motto.text = tr(f_data.motto)

		_unit_strip.visible = true
		var preview_roles: Array = FACTION_PREVIEW_ROLES.get(
			entry.id, ["Infantry", "Tank", "CombatRobot", "AdvancedTank"]
		)
		var roster = Factions.roster(entry.id)
		for unit_type in preview_roles:
			if not roster.allows(unit_type):
				continue
			if not _has_faction_icon_key(entry.id, unit_type):
				continue
			var icon_path = Factions.icon(entry.id, unit_type)
			if icon_path.is_empty() or not ResourceLoader.exists(icon_path):
				continue
			var sock = PanelContainer.new()
			sock.theme_type_variation = "HudSocket"
			sock.tooltip_text = tr(Factions.title(entry.id, unit_type))
			_unit_strip.add_child(sock)
			var tex = TextureRect.new()
			tex.texture = load(icon_path)
			tex.custom_minimum_size = Vector2(36, 36)
			tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			sock.add_child(tex)

		_dossier_title.text = tr(f_data.name)
		_dossier_sub.text = tr(f_data.role)

		var tech_card = PanelContainer.new()
		tech_card.theme_type_variation = "HudCard"
		_dossier_body.add_child(tech_card)
		_label(
			tech_card,
			Factions.TECH_SUMMARY[entry.id],
			14,
			ArtTheme.accent().lerp(ArtTheme.IVORY, 0.35)
		)

		var story_card = PanelContainer.new()
		story_card.theme_type_variation = "HudSocket"
		_dossier_body.add_child(story_card)
		_label(story_card, f_data.story, 14, ArtTheme.IVORY)


func _has_faction_icon_key(faction_id: String, role: String) -> bool:
	if role in Factions.Mercenaries.ROLES or role in Factions.Bastion.INFANTRY_ROLES:
		return true
	if faction_id == "frontier":
		return role == "CrackRig" or Factions.Frontier.MODELS.has(role)
	if faction_id == "helix":
		return role == "PhaseCondenser" or Factions.HELIX_MODELS.has(role)
	return true


func _label(parent, text_value, font_size, color = ArtTheme.IVORY):
	var label = Label.new()
	label.text = tr(text_value)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label


func _unhandled_input(event):
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_back()


func _open_scene(path: String) -> void:
	var transition = get_node_or_null("/root/ScreenTransition")
	if transition != null and transition.has_method("goto_scene"):
		transition.goto_scene(path)
	else:
		get_tree().change_scene_to_file(path)


func _back():
	_open_scene("res://source/main-menu/Main.tscn")


func _current_faction() -> String:
	var entry: Dictionary = TABS[clampi(_active_tab, 0, TABS.size() - 1)]
	return "bastion" if entry.id == "split" else str(entry.id)


func _build_turntable_viewport(parent: Control) -> void:
	_viewport_container = SubViewportContainer.new()
	_viewport_container.name = "CodexTurntableContainer"
	_viewport_container.stretch = true
	_viewport_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_viewport_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(_viewport_container)
	_viewport = SubViewport.new()
	_viewport.name = "CodexTurntableViewport"
	_viewport.own_world_3d = true
	_viewport.transparent_bg = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_viewport_container.add_child(_viewport)
	var cam := Camera3D.new()
	cam.name = "TurntableCamera"
	cam.look_at_from_position(Vector3(0.0, 2.2, 4.2), Vector3(0.0, 0.5, 0.0), Vector3.UP)
	_viewport.add_child(cam)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-42.0, 35.0, 0.0)
	_viewport.add_child(light)
	_turntable = Node3D.new()
	_turntable.name = "TurntableRoot"
	_viewport.add_child(_turntable)
	_damage_fx_root = Node3D.new()
	_damage_fx_root.name = "DamageEffects"
	_turntable.add_child(_damage_fx_root)


func _refresh_turntable_model(fac: String) -> void:
	if _turntable == null:
		return
	for child in _turntable.get_children():
		if child != _damage_fx_root:
			_turntable.remove_child(child)
			child.queue_free()
	var model = Factions.model_geometry(fac, "Tank", 0.9)
	if model != null:
		model.name = "ShowcaseTank"
		_turntable.add_child(model)
	toggle_damage_state(_damage_active)


func _process(delta: float) -> void:
	if _turntable != null:
		_turntable.rotation.y = fmod(_turntable.rotation.y + delta * 0.6, TAU)
		var showcase := _turntable.get_node_or_null("ShowcaseTank")
		if showcase != null:
			if _damage_active and _current_faction() == "helix":
				var t := Time.get_ticks_msec() * 0.006
				showcase.position.y = sin(t) * 0.09
				showcase.rotation.z = sin(t * 1.3) * 0.11
			elif _damage_active and _current_faction() == "frontier":
				var t := Time.get_ticks_msec() * 0.015
				showcase.position.y = absf(sin(t)) * 0.03
				showcase.rotation.x = sin(t * 2.1) * 0.04
			else:
				showcase.position = Vector3.ZERO
				showcase.rotation = Vector3.ZERO


func active_damage_profile() -> String:
	if not _damage_active:
		return ""
	match _current_faction():
		"bastion":
			return "bastion_diesel_smoke_hull_fire"
		"helix":
			return "helix_cyan_plasma_repulsor_wobble"
		"frontier":
			return "frontier_radiator_steam_rattling_plates_engine_backfire"
	return ""


func _fx_orb(parent: Node3D, node_name: String, pos: Vector3, rad: float, col: Color, emissive: bool) -> void:
	var m := MeshInstance3D.new()
	m.name = node_name
	var s := SphereMesh.new()
	s.radius = rad
	s.height = rad * 2.0
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if emissive:
		mat.emission_enabled = true
		mat.emission = col
		mat.emission_energy_multiplier = 2.0
	s.material = mat
	m.mesh = s
	m.position = pos
	parent.add_child(m)


func toggle_damage_state(damaged: bool) -> void:
	_damage_active = damaged
	if _damage_toggle_btn != null:
		_damage_toggle_btn.set_pressed_no_signal(damaged)
	if _damage_fx_root == null:
		return
	for child in _damage_fx_root.get_children():
		_damage_fx_root.remove_child(child)
		child.queue_free()
	if not damaged:
		return
	var fac := _current_faction()
	match fac:
		"bastion":
			var smoke := Node3D.new()
			smoke.name = "DieselSmoke"
			smoke.add_to_group("diesel")
			_damage_fx_root.add_child(smoke)
			_fx_orb(smoke, "SmokePlume1", Vector3(-0.2, 1.15, 0.35), 0.28, Color(0.16, 0.16, 0.18, 0.72), false)
			_fx_orb(smoke, "SmokePlume2", Vector3(-0.1, 1.55, 0.52), 0.36, Color(0.12, 0.12, 0.14, 0.55), false)
			var fire := Node3D.new()
			fire.name = "HullFire"
			fire.add_to_group("hull_fire")
			_damage_fx_root.add_child(fire)
			_fx_orb(fire, "FireCore", Vector3(0.15, 0.75, 0.25), 0.22, Color(1.0, 0.42, 0.1, 0.9), true)
		"helix":
			var leak := Node3D.new()
			leak.name = "CyanPlasmaLeak"
			leak.add_to_group("plasma")
			_damage_fx_root.add_child(leak)
			_fx_orb(leak, "PlasmaArc1", Vector3(0.32, 0.65, -0.1), 0.18, Color(0.25, 0.9, 1.0, 0.85), true)
			_fx_orb(leak, "PlasmaArc2", Vector3(-0.28, 0.85, 0.2), 0.14, Color(0.35, 0.95, 1.0, 0.8), true)
			var wobble := Node3D.new()
			wobble.name = "RepulsorWobble"
			wobble.add_to_group("repulsor_wobble")
			_damage_fx_root.add_child(wobble)
		"frontier":
			var steam := Node3D.new()
			steam.name = "RadiatorSteam"
			steam.add_to_group("steam")
			_damage_fx_root.add_child(steam)
			_fx_orb(steam, "SteamPuff1", Vector3(0.0, 1.05, -0.45), 0.24, Color(0.86, 0.88, 0.9, 0.65), false)
			var plates := Node3D.new()
			plates.name = "LooseRattlingPlates"
			plates.add_to_group("rattling_plates")
			_damage_fx_root.add_child(plates)
			var backfire := Node3D.new()
			backfire.name = "EngineBackfire"
			backfire.add_to_group("backfire")
			_damage_fx_root.add_child(backfire)
			_fx_orb(backfire, "BackfireSpark", Vector3(0.2, 0.55, 0.62), 0.19, Color(1.0, 0.52, 0.14, 0.9), true)


func enter_firing_range() -> Node:
	if is_instance_valid(_firing_range_game) and not _firing_range_game.is_queued_for_deletion():
		return _firing_range_game
	var ms_cls = load("res://source/data-model/MatchSettings.gd")
	var ps_cls = load("res://source/data-model/PlayerSettings.gd")
	var scn = load("res://source/match/Skirmish.tscn")
	var map_path := "res://source/match/maps/battlefields/DesertFrontierMap.tscn"
	var map_scn = load(map_path)
	if ms_cls == null or ps_cls == null or scn == null or map_scn == null:
		return null
	var settings = ms_cls.new()
	settings.skirmish = true
	settings.advanced_start = true
	settings.map_path = map_path
	settings.mission_id = ""
	var fac := _current_faction()
	var opp := "helix" if fac == "bastion" else "bastion"
	for i in 2:
		var p = ps_cls.new()
		p.controller = 1 if i == 0 else 2
		p.faction = fac if i == 0 else opp
		p.color = Constants.Player.COLORS[i]
		p.difficulty = 0
		settings.players.append(p)
	var game: Node = scn.instantiate()
	game.settings = settings
	game.map = map_scn.instantiate()
	_firing_range_game = game
	get_tree().root.add_child(game)
	return game


func _exit_tree() -> void:
	if is_instance_valid(_firing_range_game) and not _firing_range_game.is_queued_for_deletion():
		_firing_range_game.queue_free()
		_firing_range_game = null
