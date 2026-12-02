extends "res://source/match/units/actions/Action.gd"

## Walks a unit into ability range of a ground point or moving target unit,
## then triggers the requested ability and completes cleanly.
var ability_id: String = ""
var target_point: Vector3 = Vector3.INF
var target_unit_id: String = ""
var _pursuit_target = null
var _repath_left: float = 0.0

@onready var _unit = Utils.NodeEx.find_parent_with_group(self, "units")
@onready var _movement = _unit.get_node_or_null("Movement")


func _init(
	p_ability_id: String = "",
	p_point: Vector3 = Vector3.INF,
	p_target_id: String = "",
	p_target_unit = null
):
	ability_id = p_ability_id
	target_point = p_point
	target_unit_id = p_target_id
	_pursuit_target = p_target_unit


func _ready() -> void:
	if restoring:
		return
	_resolve_target()
	_step_toward_target()


func _resolve_target() -> void:
	if is_instance_valid(_pursuit_target) and not _pursuit_target.is_queued_for_deletion():
		return
	_pursuit_target = null
	if target_unit_id.is_empty() or _unit == null or _unit._match == null:
		return
	var gate = load("res://source/match/network/NetworkGate.gd")
	var session = gate.session_for(_unit)
	if session != null and session.has_method("entities"):
		var ent = session.entities().get(target_unit_id)
		if is_instance_valid(ent):
			_pursuit_target = ent
			return
	var recorder = gate.recorder_for(_unit)
	if recorder != null and recorder.has_method("entities"):
		var ent = recorder.entities().get(target_unit_id)
		if is_instance_valid(ent):
			_pursuit_target = ent
			return
	if target_unit_id.begins_with("unit-"):
		var idx := target_unit_id.trim_prefix("unit-").to_int()
		var units: Array = _unit._match.get_tree().get_nodes_in_group("units").filter(
			func(o): return not o.is_queued_for_deletion() and _unit._match.is_ancestor_of(o)
		)
		if idx >= 0 and idx < units.size():
			_pursuit_target = units[idx]


func _current_goal() -> Vector3:
	_resolve_target()
	if is_instance_valid(_pursuit_target) and not _pursuit_target.is_queued_for_deletion():
		if "hp" in _pursuit_target and _pursuit_target.hp != null and _pursuit_target.hp <= 0:
			return Vector3.INF
		return _pursuit_target.global_position
	return target_point


func _step_toward_target() -> void:
	if _unit == null or _unit.abilities == null:
		queue_free()
		return
	var ab = _unit.abilities.get_ability(ability_id)
	if ab == null:
		queue_free()
		return
	var goal := _current_goal()
	if not goal.is_finite():
		queue_free()
		return
	var dist_sq: float = ((goal - _unit.global_position) * Vector3(1, 0, 1)).length_squared()
	var cast_range: float = maxf(0.5, ab.range)
	if dist_sq <= cast_range * cast_range:
		if _movement != null:
			_movement.stop()
		if _unit.abilities.trigger(ability_id, goal, _pursuit_target):
			queue_free()
		return
	if _movement != null:
		_movement.move(goal)


func _physics_process(delta: float) -> void:
	if _unit == null or _unit.hp == null or _unit.hp <= 0 or _unit.abilities == null:
		queue_free()
		return
	var ab = _unit.abilities.get_ability(ability_id)
	if ab == null or ab.cooldown_left > 0.0:
		queue_free()
		return
	var goal := _current_goal()
	if not goal.is_finite():
		queue_free()
		return
	var dist_sq: float = ((goal - _unit.global_position) * Vector3(1, 0, 1)).length_squared()
	var cast_range: float = maxf(0.5, ab.range)
	if dist_sq <= cast_range * cast_range:
		if _movement != null:
			_movement.stop()
		if _unit.abilities.trigger(ability_id, goal, _pursuit_target):
			queue_free()
		return
	_repath_left -= delta
	if _repath_left <= 0.0:
		_repath_left = 0.25
		if _movement != null:
			_movement.move(goal)
