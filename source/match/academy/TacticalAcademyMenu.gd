extends Control

const Academy = preload("res://source/match/academy/TacticalAcademy.gd")
const HubState = preload("res://source/match/campaign/CampaignHubState.gd")
const ArtTheme = preload("res://source/main-menu/ArtTheme.gd")
const MenuChrome = preload("res://source/main-menu/MenuChrome.gd")

var hub_state_path: String = HubState.PATH
var _state: RefCounted
var _selected_idx: int = 1
var _stage_buttons: Array[Button] = []
var _detail_title: Label
var _detail_meta: Label
var _detail_criteria: Label
var _detail_medal: Label
var _tp_label: Label
var _launching: bool = false


func _ready() -> void:
	ArtTheme.Console.use_faction("bastion")
	theme = ArtTheme.create()

	_state = HubState.new()
	_state.read_state(hub_state_path)

	var backdrop = load("res://source/main-menu/ArtBackdrop.gd").new()
	backdrop.dim = 0.58
	backdrop.left_focus = 0.35
	add_child(backdrop)
	backdrop.set_accent(ArtTheme.accent())
	backdrop.show_art("res://assets/ui/art/bastion-foundry-dawn.png")

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for edge in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + edge, 26)
	for edge in ["top", "bottom"]:
		margin.add_theme_constant_override("margin_" + edge, 16)
	add_child(margin)

	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 12)
	margin.add_child(page)

	_tp_label = Label.new()
	_tp_label.add_theme_font_size_override("font_size", 15)
	_tp_label.add_theme_color_override("font_color", ArtTheme.accent())
	_tp_label.text = tr("%d Tech Points") % int(_state.tech_points)

	MenuChrome.screen_header(
		page,
		tr("TACTICAL ACADEMY"),
		tr("FIVE GOLD-MEDAL MICRO & ECONOMY TRIALS"),
		_tp_label
	)

	var spread := HBoxContainer.new()
	spread.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spread.add_theme_constant_override("separation", 14)
	page.add_child(spread)

	var left_panel := PanelContainer.new()
	left_panel.theme_type_variation = "HudHousing"
	left_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spread.add_child(left_panel)

	var stage_list := VBoxContainer.new()
	stage_list.add_theme_constant_override("separation", 8)
	left_panel.add_child(stage_list)

	var group := ButtonGroup.new()
	for i in Academy.STAGES.size():
		var spec: Dictionary = Academy.STAGES[i]
		var idx := i + 1
		var medal: String = str(_state.academy_medals.get(spec.id, "none")).to_upper()
		var btn := Button.new()
		btn.name = "StageBtn_%s" % spec.id
		btn.toggle_mode = true
		btn.button_group = group
		btn.custom_minimum_size = Vector2(240, 48)
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.text = "%s · %s [%s]" % [spec.id, tr(spec.title), tr(medal)]
		btn.pressed.connect(_select_stage.bind(idx))
		stage_list.add_child(btn)
		_stage_buttons.append(btn)

	var right_panel := PanelContainer.new()
	right_panel.theme_type_variation = "HudHousing"
	right_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_panel.size_flags_stretch_ratio = 1.25
	spread.add_child(right_panel)

	var detail_col := VBoxContainer.new()
	detail_col.add_theme_constant_override("separation", 10)
	right_panel.add_child(detail_col)

	_detail_title = _label(detail_col, "", 22, ArtTheme.IVORY)
	_detail_meta = _label(detail_col, "", 14, ArtTheme.accent())
	_detail_medal = _label(detail_col, "", 15, ArtTheme.IVORY)
	_detail_criteria = _label(detail_col, "", 15, ArtTheme.MUTED)
	_detail_criteria.size_flags_vertical = Control.SIZE_EXPAND_FILL

	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 10)
	detail_col.add_child(actions)

	var launch_btn := Button.new()
	launch_btn.name = "LaunchTrialButton"
	launch_btn.text = tr("Launch Trial")
	launch_btn.theme_type_variation = "BattlePrimaryButton"
	launch_btn.custom_minimum_size = Vector2(180, 42)
	launch_btn.pressed.connect(_launch_selected)
	actions.add_child(launch_btn)

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 10)
	page.add_child(footer)

	var menu_btn := Button.new()
	menu_btn.name = "MainMenuButton"
	menu_btn.text = tr("Main menu")
	menu_btn.custom_minimum_size = Vector2(140, 40)
	menu_btn.pressed.connect(_return_main_menu)
	footer.add_child(menu_btn)

	_select_stage(1)


func _label(parent: Node, txt: String, size_px: int, col: Color) -> Label:
	var lbl := Label.new()
	lbl.text = txt
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.add_theme_font_size_override("font_size", size_px)
	lbl.add_theme_color_override("font_color", col)
	parent.add_child(lbl)
	return lbl


func _select_stage(idx: int) -> void:
	_selected_idx = clampi(idx, 1, Academy.STAGES.size())
	for i in _stage_buttons.size():
		_stage_buttons[i].set_pressed_no_signal(i == _selected_idx - 1)
	var spec: Dictionary = Academy.STAGES[_selected_idx - 1]
	var medal: String = str(_state.academy_medals.get(spec.id, "none"))
	_detail_title.text = "%s · %s" % [spec.id, tr(spec.title)]
	_detail_meta.text = tr("%s · %ds") % [tr(spec.faction.capitalize()), int(spec.time_limit)]
	_detail_medal.text = tr("Current Medal: %s (+%d TP on Gold)") % [tr(medal.capitalize()), int(Academy.MEDAL_TP.gold)]
	_detail_criteria.text = tr("Gold Medal Criteria:") + "\n" + tr(str(spec.get("gold_criteria", "")))


func _launch_selected() -> void:
	if _launching:
		return
	_launching = true
	var trial := Academy.launch_trial(_selected_idx)
	if trial == null:
		_launching = false
		return
	get_tree().root.add_child(trial)
	get_tree().current_scene = trial
	queue_free()


func _return_main_menu() -> void:
	var trn := get_node_or_null("/root/ScreenTransition")
	if trn != null and trn.has_method("goto_scene"):
		trn.goto_scene("res://source/main-menu/Main.tscn")
	else:
		get_tree().change_scene_to_file("res://source/main-menu/Main.tscn")


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_return_main_menu()
