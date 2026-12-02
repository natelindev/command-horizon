extends CanvasLayer

const HudLayout = preload("res://source/match/hud/HudLayout.gd")

var voice
# Campaign dialogue remains readable when routine unit captions are disabled.
var always_show_captions = false
var _card
var _line = {}
var _resources: Control
var _briefing_panel: Control
var _ability_tray: Control
var _system_plate: Control
var _production_overview: Control
var _objective_panel: Control
var _lesson_panel: Control


func _ready():
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 12
	_card = load("res://source/match/hud/SubtitleCard.gd").new()
	add_child(_card)
	_card.resized.connect(_position_card)
	_card.minimum_size_changed.connect(_fit_card)
	get_viewport().size_changed.connect(_refresh)
	var globals = get_node_or_null("/root/Globals")
	if globals != null:
		globals.options.changed.connect(_refresh)
	_resolve_hud_refs()
	_deferred_sync.call_deferred()
	if voice != null:
		voice.caption_changed.connect(_on_line)
		_on_line(voice.current)


func _deferred_sync():
	_resolve_hud_refs()
	_refresh()


func _bind_layout_control(control):
	if not is_instance_valid(control):
		return
	if not control.item_rect_changed.is_connected(_refresh):
		control.item_rect_changed.connect(_refresh)
	if not control.visibility_changed.is_connected(_refresh):
		control.visibility_changed.connect(_refresh)


func _resolve_hud_refs():
	var parent = get_parent()
	if not is_instance_valid(parent):
		return
	if not is_instance_valid(_resources):
		_resources = parent.get_node_or_null("HUD/MarginContainer2/Resources")
		_bind_layout_control(_resources)
	var hud = parent.get("hud")
	if not is_instance_valid(hud):
		return
	if not is_instance_valid(_briefing_panel):
		_briefing_panel = hud.get("_briefing")
		_bind_layout_control(_briefing_panel)
	if not is_instance_valid(_ability_tray):
		_ability_tray = hud.get("ability_tray")
		_bind_layout_control(_ability_tray)
	if not is_instance_valid(_system_plate):
		_system_plate = hud.get("system_plate")
		_bind_layout_control(_system_plate)
	if not is_instance_valid(_production_overview):
		_production_overview = hud.get("production_overview")
		_bind_layout_control(_production_overview)
	if not is_instance_valid(_objective_panel):
		_objective_panel = hud.get("objective_panel")
		_bind_layout_control(_objective_panel)
	if not is_instance_valid(_lesson_panel):
		_lesson_panel = hud.get("lesson_panel")
		_bind_layout_control(_lesson_panel)


func _on_line(line):
	_line = line.duplicate()
	_refresh()


func _refresh():
	_resolve_hud_refs()
	var globals = get_node_or_null("/root/Globals")
	var show_subtitles: bool = globals != null and globals.options.subtitles
	var subtitle_size: int = globals.options.subtitle_size if globals != null else 20
	# Story portraits identify the speaking character even with captions off.
	_card.visible = (
		not _line.is_empty()
		and (always_show_captions or show_subtitles or not _line.get("portrait", "").is_empty())
	)
	var rect := _compute_rect(_card.size.y)
	_card.custom_minimum_size.x = rect.size.x
	_card.size.x = rect.size.x
	if not _line.is_empty():
		_card.set_line(_line.speaker, _line.text, subtitle_size)
		_card.set_portrait(_line.get("portrait", ""))
		_card.set_caption_visible(always_show_captions or show_subtitles)
	_fit_card()


func _fit_card():
	_card.size = Vector2(_card.custom_minimum_size.x, _card.get_combined_minimum_size().y)
	_position_card()


func _position_card():
	_resolve_hud_refs()
	var rect := _compute_rect(_card.size.y)
	if not is_equal_approx(_card.custom_minimum_size.x, rect.size.x):
		_card.custom_minimum_size.x = rect.size.x
		_card.size.x = rect.size.x
	_card.position = rect.position


func _compute_rect(card_height: float) -> Rect2:
	var viewport := get_viewport().get_visible_rect().size
	var top: float = HudLayout.TOP_PLATE + HudLayout.GAP
	if is_instance_valid(_ability_tray) and _ability_tray.is_visible_in_tree():
		top = maxf(top, _ability_tray.get_global_rect().end.y + HudLayout.GAP)
	var left := 12.0
	if is_instance_valid(_briefing_panel) and _briefing_panel.is_visible_in_tree():
		left = maxf(left, _briefing_panel.get_global_rect().end.x + HudLayout.GAP)
	for panel in [_lesson_panel, _objective_panel]:
		if is_instance_valid(panel) and panel.is_visible_in_tree():
			var p_rect: Rect2 = panel.get_global_rect()
			if (
				p_rect.position.y < top + maxf(card_height, 64.0)
				and p_rect.end.y + HudLayout.GAP > top
			):
				left = maxf(left, p_rect.end.x + HudLayout.GAP)
	if is_instance_valid(_resources) and _resources.is_visible_in_tree():
		var res_rect: Rect2 = _resources.get_global_rect()
		if res_rect.end.y + HudLayout.GAP > top:
			left = maxf(left, res_rect.end.x + HudLayout.GAP)
	var right: float = viewport.x - 12.0
	if is_instance_valid(_system_plate) and _system_plate.is_visible_in_tree():
		var sys_rect: Rect2 = _system_plate.get_global_rect()
		if sys_rect.end.y + HudLayout.GAP > top:
			if sys_rect.position.x - HudLayout.GAP - left >= 340.0:
				right = minf(right, sys_rect.position.x - HudLayout.GAP)
			else:
				top = maxf(top, sys_rect.end.y + HudLayout.GAP)
	if is_instance_valid(_production_overview) and _production_overview.is_visible_in_tree():
		var po_rect: Rect2 = _production_overview.get_global_rect()
		if (
			po_rect.position.y < top + maxf(card_height, 64.0)
			and po_rect.end.y + HudLayout.GAP > top
		):
			if po_rect.position.x - HudLayout.GAP - left >= 260.0:
				right = minf(right, po_rect.position.x - HudLayout.GAP)
			else:
				top = maxf(top, po_rect.end.y + HudLayout.GAP)
	var width: float = minf(460.0, maxf(1.0, right - left))
	left = clampf(left, 12.0, maxf(12.0, viewport.x - width - 12.0))
	top = clampf(top, 12.0, maxf(12.0, viewport.y - card_height - 12.0))
	return Rect2(left, top, width, card_height)
