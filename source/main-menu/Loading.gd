extends Control

const ArtTheme = preload("res://source/main-menu/ArtTheme.gd")
const Artwork = preload("res://source/main-menu/ArtworkCatalog.gd")
const Lore = preload("res://source/lore/WorldLore.gd")
const MenuChrome = preload("res://source/main-menu/MenuChrome.gd")

const FACTION_TIPS = {
	"bastion":
	[
		"Place Industrial Smelters within 15 m of Raw fields for the +20% Field-Fed refining bonus.",
		"Siege Colossi gain 22 m range when anchored and auto-unpack smoothly on right-click move.",
		"Use Bulwark Walkers to screen ballistic fire with their frontal deflector shield."
	],
	"helix":
	[
		"Keep Phase Condensers 8 m apart—and within 14 m to beam-link Harmonic Lattice Tier 4.",
		"Trigger Generator Surge on Power Plants immediately if enemy raiders threaten a brownout.",
		"Retreat low-shield units for 5 seconds so plasma shields recharge before re-engaging."
	],
	"frontier":
	[
		"Deploy Crack-Rigs near contested expansions, Catalyst POIs, or wrecks for +40% Hot-Zone speed.",
		"Scrapper Rigs strip enemy tech wrecks directly into Refined Cores on the front line.",
		"Destroy charging enemy refiners mid-cycle to spill lootable Refined Core canisters."
	],
}

var match_settings = null
var map_path = null
var presentation_only = false
var _pending_match = null
var _pause_owned: bool = false
var _label: Label
var _progress_bar: ProgressBar
var _error_back_btn: Button
var _phase: int = 0
var _requested_paths: Array[String] = []
var _scene_path: String = ""
var _map_scene: PackedScene = null
var _match_scene: PackedScene = null
var _failed: bool = false
var _spinner_angle: float = 0.0
var _contour_canvas: Control


class ContourCanvas:
	extends Control
	var accent: Color = Color(0.85, 0.65, 0.28, 1.0)
	var sweep: float = 0.0

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, Color(0.05, 0.07, 0.09, 0.95), true)
		var step := 28.0
		var grid_col := Color(accent.r, accent.g, accent.b, 0.08)
		var x := step
		while x < size.x:
			draw_line(Vector2(x, 0.0), Vector2(x, size.y), grid_col, 1.0)
			x += step
		var y := step
		while y < size.y:
			draw_line(Vector2(0.0, y), Vector2(size.x, y), grid_col, 1.0)
			y += step
		var center := size * 0.5
		var rx := minf(size.x, size.y) * 0.38
		for ring in [0.35, 0.62, 0.88]:
			draw_arc(
				center,
				rx * ring,
				0.0,
				TAU,
				48,
				Color(accent.r, accent.g, accent.b, 0.24),
				1.4,
				true
			)
		# Tactical spawn and objective markers.
		var p1 := Vector2(size.x * 0.22, size.y * 0.26)
		var p2 := Vector2(size.x * 0.78, size.y * 0.74)
		draw_circle(p1, 7.0, accent)
		draw_circle(p2, 7.0, Color(0.90, 0.34, 0.28, 1.0))
		draw_dashed_line(p1, p2, Color(accent.r, accent.g, accent.b, 0.38), 1.5, 6.0)
		draw_circle(center, 5.0, Color(0.35, 0.88, 0.95, 0.9))
		# Radar sweep hand.
		var tip := center + Vector2(cos(sweep), sin(sweep)) * (rx * 0.88)
		draw_line(center, tip, Color(accent.r, accent.g, accent.b, 0.55), 1.8, true)


func _ready() -> void:
	var fac := _human_faction()
	ArtTheme.Console.use_faction(fac)
	theme = ArtTheme.create()
	_build_ui(fac)
	_progress_bar.value = 0.9 if presentation_only else 0.0
	if presentation_only:
		set_process(false)
		return
	if map_path == null or str(map_path).is_empty() or not ResourceLoader.exists(str(map_path)):
		_fail_load(tr("Battlefield map could not be found."))
		return
	if match_settings == null:
		_fail_load(tr("Battle settings missing."))
		return
	_begin_threaded_loads()


func _build_ui(fac: String) -> void:
	var backdrop = load("res://source/main-menu/ArtBackdrop.gd").new()
	backdrop.dim = 0.58
	backdrop.left_focus = 0.45
	backdrop.set_accent(ArtTheme.accent())
	add_child(backdrop)

	var margin = MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for edge in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + edge, 36)
	for edge in ["top", "bottom"]:
		margin.add_theme_constant_override("margin_" + edge, 24)
	add_child(margin)

	var page = VBoxContainer.new()
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_theme_constant_override("separation", 14)
	margin.add_child(page)

	MenuChrome.screen_header(
		page,
		tr("TACTICAL DEPLOYMENT"),
		_map_title_label(),
		null
	)

	var panes = HBoxContainer.new()
	panes.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panes.add_theme_constant_override("separation", 16)
	page.add_child(panes)

	# Pane 1 (Left 45%): Tactical Contour Map Schematic
	var map_panel = PanelContainer.new()
	map_panel.name = "MapContourPane"
	map_panel.theme_type_variation = "HudHousing"
	map_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_panel.size_flags_stretch_ratio = 0.9
	panes.add_child(map_panel)

	var map_col = VBoxContainer.new()
	map_col.add_theme_constant_override("separation", 8)
	map_panel.add_child(map_col)
	MenuChrome.nameplate_heading(map_col, tr("THEATER CONTOUR SCHEMATIC"))

	_contour_canvas = ContourCanvas.new()
	_contour_canvas.name = "ContourCanvas"
	_contour_canvas.accent = ArtTheme.accent()
	_contour_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_contour_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_contour_canvas.custom_minimum_size = Vector2(320, 240)
	map_col.add_child(_contour_canvas)

	# Pane 2 (Right 55%): Commander Matchup & Tactical Tip
	var brief_panel = PanelContainer.new()
	brief_panel.name = "CommanderBriefPane"
	brief_panel.theme_type_variation = "HudHousing"
	brief_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	brief_panel.size_flags_stretch_ratio = 1.1
	panes.add_child(brief_panel)

	var brief_col = VBoxContainer.new()
	brief_col.add_theme_constant_override("separation", 12)
	brief_panel.add_child(brief_col)
	MenuChrome.nameplate_heading(brief_col, tr("COMMANDER MATCHUP"))

	var matchup_row = HBoxContainer.new()
	matchup_row.name = "CommanderMatchupRow"
	matchup_row.add_theme_constant_override("separation", 12)
	brief_col.add_child(matchup_row)

	var portrait_sock = PanelContainer.new()
	portrait_sock.theme_type_variation = "HudSocket"
	matchup_row.add_child(portrait_sock)
	var portrait = TextureRect.new()
	portrait.texture = Artwork.commander(fac)
	portrait.custom_minimum_size = Vector2(84, 84)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait_sock.add_child(portrait)

	var f_data: Dictionary = Lore.FACTIONS.get(fac, {})
	var cmd_col = VBoxContainer.new()
	cmd_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cmd_col.alignment = BoxContainer.ALIGNMENT_CENTER
	cmd_col.add_theme_constant_override("separation", 4)
	matchup_row.add_child(cmd_col)

	var fac_lbl = Label.new()
	fac_lbl.text = tr(f_data.get("name", fac.capitalize()))
	fac_lbl.add_theme_font_override("font", ArtTheme.heading_font())
	fac_lbl.add_theme_font_size_override("font_size", 20)
	fac_lbl.add_theme_color_override("font_color", ArtTheme.accent())
	cmd_col.add_child(fac_lbl)

	var role_lbl = Label.new()
	role_lbl.text = tr(f_data.get("role", ""))
	role_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	role_lbl.add_theme_font_size_override("font_size", 13)
	role_lbl.add_theme_color_override("font_color", ArtTheme.IVORY)
	cmd_col.add_child(role_lbl)

	var tip_card = PanelContainer.new()
	tip_card.name = "TipCard"
	tip_card.theme_type_variation = "HudCard"
	tip_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	brief_col.add_child(tip_card)

	var tip_col = VBoxContainer.new()
	tip_col.add_theme_constant_override("separation", 6)
	tip_card.add_child(tip_col)

	var tip_head = Label.new()
	tip_head.text = tr("FIELD DOCTRINE TIP")
	tip_head.add_theme_font_override("font", ArtTheme.heading_font())
	tip_head.add_theme_font_size_override("font_size", 13)
	tip_head.add_theme_color_override("font_color", ArtTheme.accent())
	tip_col.add_child(tip_head)

	var tips: Array = FACTION_TIPS.get(fac, FACTION_TIPS["bastion"])
	var tip_lbl = Label.new()
	tip_lbl.name = "TipLabel"
	tip_lbl.text = tr(tips[Time.get_ticks_msec() % tips.size()])
	tip_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip_lbl.add_theme_font_size_override("font_size", 14)
	tip_lbl.add_theme_color_override("font_color", ArtTheme.IVORY)
	tip_col.add_child(tip_lbl)

	# Pane 3 (Bottom): Threaded Progress Strip
	var bottom_panel = PanelContainer.new()
	bottom_panel.name = "ProgressPane"
	bottom_panel.theme_type_variation = "HudStrip"
	page.add_child(bottom_panel)

	var bottom_col = VBoxContainer.new()
	bottom_col.add_theme_constant_override("separation", 6)
	bottom_panel.add_child(bottom_col)

	var status_row = HBoxContainer.new()
	status_row.add_theme_constant_override("separation", 10)
	bottom_col.add_child(status_row)

	_label = Label.new()
	_label.name = "Label"
	_label.text = tr("Loading battle…")
	_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label.add_theme_font_size_override("font_size", 15)
	_label.add_theme_color_override("font_color", ArtTheme.IVORY)
	status_row.add_child(_label)

	_error_back_btn = Button.new()
	_error_back_btn.name = "ErrorBackButton"
	_error_back_btn.text = tr("Back")
	_error_back_btn.visible = false
	_error_back_btn.custom_minimum_size = Vector2(110, 30)
	_error_back_btn.pressed.connect(_return_to_menu)
	status_row.add_child(_error_back_btn)

	_progress_bar = ProgressBar.new()
	_progress_bar.name = "ProgressBar"
	_progress_bar.max_value = 1.0
	_progress_bar.value = 0.0
	_progress_bar.show_percentage = false
	_progress_bar.custom_minimum_size = Vector2(0, 14)
	bottom_col.add_child(_progress_bar)


func _begin_threaded_loads() -> void:
	var campaigns = load("res://source/match/campaign/CampaignCatalog.gd").operations()
	_scene_path = (
		"res://source/match/Skirmish.tscn"
		if match_settings.skirmish
		else "res://source/match/Match.tscn"
	)
	if match_settings.mission_id in campaigns:
		_scene_path = campaigns[match_settings.mission_id].scene
	if not ResourceLoader.exists(_scene_path):
		_fail_load(tr("Match scene could not be found."))
		return
	_requested_paths = [str(map_path), _scene_path]
	for p in _requested_paths:
		var err := ResourceLoader.load_threaded_request(p)
		if err != OK:
			_fail_load(tr("Failed to start loading battlefield assets."))
			return
	_phase = 1
	set_process(true)


func _process(delta: float) -> void:
	if _failed or presentation_only:
		set_process(false)
		return
	_spinner_angle = fmod(_spinner_angle + delta * 1.8, TAU)
	if is_instance_valid(_contour_canvas):
		_contour_canvas.sweep = _spinner_angle
		_contour_canvas.queue_redraw()
	if _phase != 1:
		return
	var total_progress := 0.0
	var all_loaded := true
	for p in _requested_paths:
		var prog := []
		var st := ResourceLoader.load_threaded_get_status(p, prog)
		if st == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE or st == ResourceLoader.THREAD_LOAD_FAILED:
			_fail_load(tr("Battlefield load failed."))
			return
		if st == ResourceLoader.THREAD_LOAD_LOADED:
			total_progress += 1.0
		else:
			all_loaded = false
			total_progress += float(prog[0]) if not prog.is_empty() else 0.0
	_progress_bar.value = clampf((total_progress / float(max(_requested_paths.size(), 1))) * 0.75, 0.05, 0.75)
	if all_loaded:
		_phase = 2
		set_process(false)
		_finalize_match_load.call_deferred()


func _finalize_match_load() -> void:
	if _failed or not is_inside_tree():
		return
	_map_scene = ResourceLoader.load_threaded_get(str(map_path)) as PackedScene
	_match_scene = ResourceLoader.load_threaded_get(_scene_path) as PackedScene
	if _map_scene == null or _match_scene == null:
		_fail_load(tr("Loaded battlefield resource is invalid."))
		return
	_preload_scenes()
	_progress_bar.value = 0.85
	await get_tree().process_frame
	if _failed or not is_inside_tree():
		return
	var map = _map_scene.instantiate()
	if not match_settings.scenario.is_empty():
		map.scenario = match_settings.scenario.duplicate(true)
	var a_match = _match_scene.instantiate()
	a_match.settings = match_settings
	a_match.map = map
	_progress_bar.value = 0.92
	var tree = get_tree()
	_pending_match = a_match
	_pause_owned = not tree.paused
	tree.paused = true
	get_parent().add_child(a_match)
	if not await load("res://source/match/effects/CombatPrewarm.gd").prepare(a_match):
		if is_instance_valid(a_match):
			a_match.queue_free()
		_restore_pause()
		return
	_progress_bar.value = 1.0
	_restore_pause()
	_pending_match = null
	tree.current_scene = a_match
	queue_free()


func _fail_load(message: String) -> void:
	_failed = true
	set_process(false)
	set_physics_process(false)
	_restore_pause()
	if is_instance_valid(_label):
		_label.text = message
	if is_instance_valid(_error_back_btn):
		_error_back_btn.visible = true


func _return_to_menu() -> void:
	var transition = get_node_or_null("/root/ScreenTransition")
	if transition != null and transition.has_method("goto_scene"):
		transition.goto_scene("res://source/main-menu/Main.tscn")
	else:
		get_tree().change_scene_to_file("res://source/main-menu/Main.tscn")


func _human_faction() -> String:
	if match_settings != null and "players" in match_settings:
		for ps in match_settings.players:
			if ps != null and "controller" in ps and ps.controller == 0:
				return str(ps.faction)
	return "bastion"


func _map_title_label() -> String:
	if map_path == null or str(map_path).is_empty():
		return tr("MERIDIAN THEATER")
	var base := str(map_path).get_file().get_basename().replace("Map", "")
	var re := RegEx.create_from_string("([a-z])([A-Z])")
	var spaced := re.sub(base, "$1 $2", true) if re != null else base
	return tr(spaced)


func _restore_pause():
	if _pause_owned and get_tree() != null and get_tree().current_scene == self and not Globals._quitting:
		get_tree().paused = false
	_pause_owned = false


func _exit_tree():
	if is_instance_valid(_pending_match):
		_pending_match.queue_free()
	_restore_pause()


func _preload_scenes():
	var scene_paths = []
	scene_paths += Constants.Match.Units.CONSTRUCTION_COSTS.keys()
	for scene_path in scene_paths:
		if not Globals.cache.has(scene_path):
			Globals.cache[scene_path] = load(scene_path)
