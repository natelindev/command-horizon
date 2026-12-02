extends Control

var _skipped: bool = false

@onready var _animation_player = find_child("AnimationPlayer")


func _ready():
	if not FeatureFlags.show_logos_on_startup:
		_finish_once()
		return
	if _animation_player != null:
		_animation_player.animation_finished.connect(func(_animation_name): _finish_once())
		_animation_player.play("animate_logos")
	else:
		_finish_once()


func _input(event: InputEvent) -> void:
	if _skipped:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		get_viewport().set_input_as_handled()
		_skip()


func _unhandled_input(event: InputEvent) -> void:
	if _skipped:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode in [KEY_ESCAPE, KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]:
			get_viewport().set_input_as_handled()
			_skip()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		get_viewport().set_input_as_handled()
		_skip()


func _skip() -> void:
	if _skipped:
		return
	_skipped = true
	if _animation_player != null and _animation_player.is_playing():
		_animation_player.stop()
	var g := get_node_or_null("/root/Globals")
	var reduced: bool = (
		DisplayServer.get_name() == "headless"
		or (
			g != null
			and "options" in g
			and g.options != null
			and (g.options.reduced_flashes or not g.options.menu_motion)
		)
	)
	if reduced:
		queue_free()
		return
	var tw := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "modulate:a", 0.0, 0.15)
	tw.tween_callback(queue_free)


func _finish_once() -> void:
	if _skipped:
		return
	_skipped = true
	queue_free()
