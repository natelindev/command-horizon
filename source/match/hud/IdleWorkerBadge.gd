extends Button

const Bindings = preload("res://source/input/KeyBindings.gd")

var hud = null
var _handler = null
var _last_count = -1


func _ready():
	name = "IdleWorkerBadge"
	focus_mode = Control.FOCUS_NONE
	theme = load("res://source/match/hud/BattleTheme.gd").create()
	theme_type_variation = "BattleQuietButton"
	custom_minimum_size = Vector2(80, 32)
	add_theme_font_size_override("font_size", 12)
	var globals = get_node_or_null("/root/Globals")
	if globals != null:
		globals.options.changed.connect(_on_options_changed)
	_update_tooltip()
	pressed.connect(_on_pressed)
	gui_input.connect(_on_gui_input)
	hide()


func _on_options_changed():
	_last_count = -1
	_update_tooltip()


func _update_tooltip():
	tooltip_text = (
		tr("Idle engineers")
		+ "\n"
		+ Bindings.hint(tr("Cycle idle harvester"), "cycle_idle_worker")
		+ "\n"
		+ Bindings.hint(tr("Select all idle harvesters"), "select_all_idle_workers")
	)


func _process(_delta):
	var game = hud.get_parent() if is_instance_valid(hud) else null
	if is_instance_valid(game) and game.get("finished") == true:
		_last_count = 0
		hide()
		return
	if _handler == null or not is_instance_valid(_handler):
		if is_instance_valid(game):
			_handler = game.find_child("IdleWorkerHandler", true, false)
		else:
			_handler = get_tree().root.find_child("IdleWorkerHandler", true, false)
	if _handler == null:
		return
	var count = _handler.get_idle_workers().size()
	if count != _last_count:
		_last_count = count
		if count > 0:
			text = tr("⚒ Idle: %d") % count
			add_theme_color_override("font_color", Color("f0b429"))
			_update_tooltip()
			show()
		else:
			hide()


func _on_gui_input(event):
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		if event.shift_pressed or event.ctrl_pressed:
			if _handler != null and is_instance_valid(_handler):
				_handler.select_all_idle_workers()
				accept_event()


func _on_pressed():
	if _handler != null and is_instance_valid(_handler):
		_handler.cycle_idle_worker()
