# gdlint: disable=max-returns
extends RefCounted

## Every local entry point passes this boundary before it changes live gameplay.
## Offline matches and authoritative command application follow their usual path.
const Protocol = preload("res://source/match/network/NetworkProtocol.gd")


static func session_for(subject):
	var node = subject
	while is_instance_valid(node):
		if node.has_meta("network_session"):
			var session = node.get_meta("network_session")
			return session if is_instance_valid(session) else null
		node = node.get_parent() if node is Node else null
	return null


static func recorder_for(subject):
	var node = subject
	while is_instance_valid(node):
		if node.has_meta("replay_recorder"):
			var recorder = node.get_meta("replay_recorder")
			return recorder if is_instance_valid(recorder) else null
		node = node.get_parent() if node is Node else null
	return null


static func id_for(subject) -> String:
	var session = session_for(subject)
	if session != null:
		return session.id_for(subject)
	var recorder = recorder_for(subject)
	return recorder.id_for(subject) if recorder != null else ""


static func _player_for(subject):
	var node = subject
	while is_instance_valid(node):
		if node.is_in_group("players"):
			return node
		if "player" in node and is_instance_valid(node.player):
			return node.player
		node = node.get_parent() if node is Node else null
	return null


static func _session_allows(session, subject) -> bool:
	if (
		session == null
		or session.applying
		or (
			session.authority
			and (not is_instance_valid(session.game) or not session.game.is_node_ready())
		)
	):
		return false
	if session.authority:
		var owner_player = _player_for(subject)
		if owner_player != null:
			var expected = (
				session.entities().get("player-%d" % session.local_slot)
				if session.local_slot >= 0
				else null
			)
			if expected == null and session.local_slot >= 0 and is_instance_valid(session.game):
				var players = session.game.get_cached_group("players")
				if session.local_slot < players.size():
					expected = players[session.local_slot]
			if owner_player != expected:
				return false
	return true


static func _recorder_allows(recorder, subject) -> bool:
	if (
		recorder == null
		or recorder.applying
		or not recorder._started
		or recorder._finished
		or not is_instance_valid(recorder.game)
		or not recorder.game.is_node_ready()
	):
		return false
	var owner_player = _player_for(subject)
	var expected = recorder.entities().get("player-%d" % recorder.local_slot)
	return owner_player != null and owner_player == expected


static func owns_orders(subject) -> bool:
	var session = session_for(subject)
	if session != null:
		if session.applying:
			return false
		if session.authority:
			var owner_player = _player_for(subject)
			if owner_player != null:
				var expected = (
					session.entities().get("player-%d" % session.local_slot)
					if session.local_slot >= 0
					else null
				)
				if expected == null and session.local_slot >= 0 and is_instance_valid(session.game):
					var players = session.game.get_cached_group("players")
					if session.local_slot < players.size():
						expected = players[session.local_slot]
				if owner_player != expected:
					return false
		return true
	var recorder = recorder_for(subject)
	if recorder == null or recorder.applying or (not recorder._started and not recorder._finished):
		return false
	var owner_player = _player_for(subject)
	if owner_player == null:
		return false
	var expected = recorder.entities().get("player-%d" % recorder.local_slot)
	if expected == null and recorder.local_slot >= 0 and is_instance_valid(recorder.game):
		var players = recorder.game.get_cached_group("players")
		if recorder.local_slot < players.size():
			expected = players[recorder.local_slot]
	return owner_player == expected


static func intercept(subject, intent: Dictionary) -> bool:
	var session = session_for(subject)
	if session != null:
		if not _session_allows(session, subject):
			return false
		session.submit_group_member(intent)
		return true
	var recorder = recorder_for(subject)
	if not _recorder_allows(recorder, subject):
		return false
	match intent.get("kind", ""):
		"pause":
			return false
		"produce":
			recorder.arm_produce(intent)
			return false
		"signature":
			recorder.arm_signature(_player_for(subject), intent)
			return false
		"hire_aircraft":
			recorder.arm_hire_aircraft(_player_for(subject), intent)
			return false
		"cancel_build":
			recorder.arm_cancel_build(subject, intent)
			return false
		"build":
			recorder.execute_and_record(recorder.local_slot, intent)
			return true
	var res = recorder.execute_and_record(recorder.local_slot, intent)
	return res.ok


static func intercept_order(unit, order: Dictionary, append: bool) -> bool:
	var session = session_for(unit)
	var recorder = recorder_for(unit) if session == null else null
	if session != null:
		if not _session_allows(session, unit):
			return false
	elif not _recorder_allows(recorder, unit):
		return false
	var controller = session if session != null else recorder
	var intent = {
		"kind": "order",
		"units": [controller.id_for(unit)],
		"order": order.kind,
		"point": Protocol.quantize(order.get("point", unit.global_position)),
		"append": append
	}
	if order.has("target"):
		var target = order.target.get_ref()
		var target_id = controller.id_for(target)
		if target_id.is_empty():
			if session != null:
				session.notice("This target is not available to the server.")
				return true
			return false
		intent.target = target_id
	if order.has("engineering_kind"):
		intent.id = order.engineering_kind
		intent.angle = roundi(rad_to_deg(order.get("angle", 0.0)) * 1000.0)
	if order.has("token"):
		intent.token = order.token
	if order.has("cohort") and order.cohort != null:
		intent.members = order.cohort.references(controller.id_for)
	if order.has("waypoints"):
		intent.waypoints = Array(order.waypoints).map(Protocol.quantize)
	if session != null:
		return session.submit_group_member(intent)
	var res = recorder.execute_and_record(recorder.local_slot, intent)
	return res.ok


static func intercept_action(unit, action) -> bool:
	var session = session_for(unit)
	var recorder = recorder_for(unit) if session == null else null
	if session != null:
		if not _session_allows(session, unit):
			return false
	elif not _recorder_allows(recorder, unit):
		return false
	var name = action.get_script().resource_path.get_file().get_basename() if action != null else ""
	if name == "CastMoveAction":
		return false
	var mapping = {
		"Moving": "move",
		"AttackMoving": "attack_move",
		"Patrolling": "patrol",
		"AutoAttacking": "attack",
		"DroneDive": "attack",
		"Following": "follow",
		"MovingToUnit": "approach",
		"Garrisoning": "garrison",
		"Repairing": "repair",
		"Constructing": "construct",
		"Scavenging": "scavenge",
		"CollectingResourcesSequentially": "gather",
		"RecoveringAtService": "recover",
		"CollectTacticalCargo": "collect_tactical",
		"WaitingForTargets": "hold",
		"AirIdle": "hold"
	}
	var kind = mapping.get(name, "stop")
	if (
		name in ["AutoAttacking", "DroneDive"]
		and action != null
		and "force_attack" in action
		and action.force_attack
	):
		kind = "force_attack"
	var point = unit.global_position
	var target = null
	if action != null:
		for field in ["_target_unit", "_resource_unit", "_cc_unit", "_target", "_escort"]:
			if field in action and is_instance_valid(action.get(field)):
				target = action.get(field)
				break
		for field in ["_target_position", "destination", "_point"]:
			if field in action and action.get(field) is Vector3:
				point = action.get(field)
	if target != null:
		point = target.global_position
	var order = {"kind": kind, "point": point}
	if target != null:
		order.target = weakref(target)
	if session == null:
		if action == null:
			var unit_id = recorder.id_for(unit)
			if unit_id.is_empty():
				return false
			var intent = {
				"kind": "order",
				"units": [unit_id],
				"order": kind,
				"point": Protocol.quantize(point),
				"append": false
			}
			recorder.execute_and_record(recorder.local_slot, intent)
			return true
		if mapping.has(name):
			var unit_id = recorder.id_for(unit)
			if unit_id.is_empty():
				return false
			var intent = {
				"kind": "order",
				"units": [unit_id],
				"order": kind,
				"point": Protocol.quantize(point),
				"append": false
			}
			if target != null:
				var target_id = recorder.id_for(target)
				if target_id.is_empty():
					return false
				intent.target = target_id
			var orders = unit.manual_orders
			if orders != null:
				orders._gate_action_override = action
				orders._gate_action_consumed = false
			var res = recorder.execute_and_record(recorder.local_slot, intent)
			var consumed = false
			if orders != null:
				consumed = orders._gate_action_consumed
				orders._gate_action_override = null
				orders._gate_action_consumed = false
			if (
				not consumed
				and is_instance_valid(action)
				and not action.is_queued_for_deletion()
				and action.get_parent() == null
			):
				action.free()
			return true
		if name == "AttackingWhileInRange":
			return false
		if action.get_parent() == null:
			action.free()
		return true
	if not intercept_order(unit, order, false):
		return false
	if action != null and action.get_parent() == null:
		action.free()
	return true
