extends "res://source/match/units/actions/Action.gd"

const MovingToUnit = preload("res://source/match/units/actions/MovingToUnit.gd")

const REFRESH_INTERVAL = 1.0 / 60.0 * 20.0

var _target_unit = null
var _timer = null
var _last_known_target_unit_position = null
var _sub_action = null

@onready var _unit = Utils.NodeEx.find_parent_with_group(self, "units")


static func is_applicable(source_unit):
	return MovingToUnit.is_applicable(source_unit)


func _init(target_unit):
	_target_unit = target_unit


func _ready():
	if restoring:
		return
	if not is_instance_valid(_target_unit):
		queue_free()
		return
	_target_unit.tree_exited.connect(queue_free)
	_setup_refresh_timer()
	_refresh()


func _physics_process(_delta):
	if (
		is_instance_valid(_target_unit)
		and not _target_unit.is_queued_for_deletion()
		and (
			_last_known_target_unit_position == null
			or not _target_unit.global_position.is_equal_approx(_last_known_target_unit_position)
		)
	):
		_refresh()


func _to_string():
	return "{0}({1})".format([super(), str(_sub_action) if _sub_action != null else ""])


func _setup_refresh_timer():
	_timer = Timer.new()
	_timer.timeout.connect(_refresh)
	add_child(_timer)
	_timer.start(REFRESH_INTERVAL)


func _refresh():
	if not is_instance_valid(_target_unit) or _target_unit.is_queued_for_deletion():
		queue_free()
		return
	if "player" in _target_unit and _target_unit.player != _unit.player:
		if not _unit._match.battlefield.is_observed(_unit.player, _target_unit):
			queue_free()
			return
	# Avoidance and production clearance can displace a settled follower even
	# when its leader has not moved. Recheck contact before leaving it idle.
	if (
		_last_known_target_unit_position == null
		or not _target_unit.global_position.is_equal_approx(_last_known_target_unit_position)
		or (_sub_action == null and not Utils.Match.Unit.Movement.units_adhere(_unit, _target_unit))
	):
		if is_instance_valid(_sub_action) and not _sub_action.is_queued_for_deletion():
			_sub_action.retarget_unit()
		else:
			if is_instance_valid(_sub_action):
				for conn in _sub_action.tree_exited.get_connections():
					if (
						conn.callable.get_object() == self
						and conn.callable.get_method() == &"_on_sub_action_finished"
					):
						_sub_action.tree_exited.disconnect(conn.callable)
			var next = MovingToUnit.new(_target_unit)
			_sub_action = next
			next.tree_exited.connect(_on_sub_action_finished.bind(next))
			add_child(next)
		_last_known_target_unit_position = _target_unit.global_position
		_unit.action_updated.emit()


func _on_sub_action_finished(expected_node = null):
	if expected_node != null and _sub_action != expected_node:
		return
	_sub_action = null
	_unit.action_updated.emit()
