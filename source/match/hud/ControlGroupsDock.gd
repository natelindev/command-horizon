extends HBoxContainer

var hud = null
var _buttons = {}
var _handler = null
var _last_counts = {}


func _ready():
	name = "ControlGroupsDock"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = load("res://source/match/hud/BattleTheme.gd").create()
	add_theme_constant_override("separation", 6)
	var game = hud.get_parent() if is_instance_valid(hud) else null
	_handler = (
		game.find_child("UnitGroupSelectionHandler", true, false)
		if is_instance_valid(game)
		else get_tree().root.find_child("UnitGroupSelectionHandler", true, false)
	)
	for i in range(1, 10):
		var btn = Button.new()
		btn.name = "Group%d" % i
		btn.text = "%d" % i
		btn.focus_mode = Control.FOCUS_NONE
		btn.custom_minimum_size = Vector2(36, 30)
		btn.theme_type_variation = "BattleQuietButton"
		btn.add_theme_font_size_override("font_size", 12)
		btn.pressed.connect(_on_group_pressed.bind(i))
		btn.gui_input.connect(_on_group_gui_input.bind(i))
		btn.hide()
		add_child(btn)
		_buttons[i] = btn
		_last_counts[i] = 0
	var globals = get_node_or_null("/root/Globals")
	if globals != null:
		globals.options.changed.connect(_refresh_tooltips)
	_refresh_tooltips()
	hide()


func _refresh_tooltips():
	for i in _buttons:
		_buttons[i].tooltip_text = (
			tr("Control Group %d\nClick to select, double-click to center camera.") % i
		)


func _process(_delta):
	var game = hud.get_parent() if is_instance_valid(hud) else null
	if is_instance_valid(game) and game.get("finished") == true:
		hide()
		return
	var any_visible = false
	for i in range(1, 10):
		var group_name = "unit_group_%d" % i
		var units = get_tree().get_nodes_in_group(group_name).filter(
			func(u):
				return (
					is_instance_valid(u)
					and not u.is_queued_for_deletion()
					and "hp" in u
					and u.hp != null
					and u.hp > 0
				)
		)
		var count = units.size()
		if count > 0:
			any_visible = true
		if count != _last_counts[i]:
			_last_counts[i] = count
			var btn = _buttons[i]
			if count > 0:
				btn.text = "%d [%d]" % [i, count]
				btn.show()
			else:
				btn.hide()
	visible = any_visible


func _on_group_gui_input(event, group_id: int):
	if (
		event is InputEventMouseButton
		and event.button_index == MOUSE_BUTTON_RIGHT
		and event.pressed
	):
		var group_name = "unit_group_%d" % group_id
		for unit in get_tree().get_nodes_in_group(group_name):
			unit.remove_from_group(group_name)
		if _handler != null and is_instance_valid(_handler):
			_handler.groups_changed.emit()
		accept_event()


func _on_group_pressed(group_id: int):
	if _handler != null and is_instance_valid(_handler):
		_handler.access_group(group_id)
	else:
		var game = hud.get_parent() if is_instance_valid(hud) else null
		_handler = (
			game.find_child("UnitGroupSelectionHandler", true, false)
			if is_instance_valid(game)
			else get_tree().root.find_child("UnitGroupSelectionHandler", true, false)
		)
		if _handler != null:
			_handler.access_group(group_id)
