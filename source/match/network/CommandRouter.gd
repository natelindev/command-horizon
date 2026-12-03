# gdlint: disable=max-returns
extends RefCounted

const Cohesion = preload("res://source/match/orders/CohesionGroup.gd")
const Protocol = preload("res://source/match/network/NetworkProtocol.gd")
var session
var error = ""
var _factions


func apply(slot: int, intent: Dictionary) -> bool:
	error = ""
	if _factions == null:
		_factions = load("res://source/match/FactionCatalog.gd")
	if not Protocol.new().valid_intent(intent):
		return _fail("Invalid command.")
	if intent.has("player_id") and intent.player_id != slot:
		return _fail("Command player slot mismatch.")
	var player = session.entities().get("player-%d" % slot)
	if not is_instance_valid(player) or session.game._defeat_timers.get(player, 0) <= 0:
		return _fail("Commander is no longer active.")
	var intents = Protocol.unpack_batch(intent) if intent.kind == "batch" else [intent]
	var prepared = []
	var cohorts = {}
	# No entry mutates the match until every reference, owner and point in this
	# gesture has passed validation. Live affordability still applies per job.
	for entry in intents:
		if entry.has("player_id") and entry.player_id != slot:
			return _fail("Command player slot mismatch.")
		var context = _resolve(player, entry, cohorts)
		if context.is_empty():
			return false
		prepared.append(context)
	session.applying = true
	var accepted = false
	for index in intents.size():
		var context = prepared[index]
		accepted = (
			_execute(
				player,
				context.unit,
				context.units,
				context.point,
				context.target,
				intents[index],
				context.cohort
			)
			or accepted
		)
	session.applying = false
	if not accepted and error.is_empty():
		error = "Order is unavailable in the current battle state."
	return accepted


func _entity_lookup(ref):
	if ref is String:
		if ref.is_empty():
			return null
		var found = session.entities().get(ref)
		if found == null and is_instance_valid(session.game) and session.game.is_inside_tree():
			var tree = session.game.get_tree()
			for group in ["neutral_targets", "engineering_entities"]:
				for node in tree.get_nodes_in_group(group):
					if (
						is_instance_valid(node)
						and not node.is_queued_for_deletion()
						and "neutral_id" in node
						and node.neutral_id == ref
					):
						session.entities()[ref] = node
						return node
		return found
	if ref is int:
		return null if ref < 0 else session.entities().get("unit-%d" % ref)
	return null


func _resolve(player, intent, cohorts: Dictionary) -> Dictionary:
	var unit = null
	if intent.has("unit"):
		unit = _entity_lookup(intent.unit)
		if not _owned(unit, player):
			_fail("Command does not own this unit.")
			return {}
	elif intent.has("unit_id"):
		unit = _entity_lookup(intent.unit_id)
		if not _owned(unit, player):
			_fail("Command does not own this unit.")
			return {}
	elif intent.has("building_id"):
		unit = _entity_lookup(intent.building_id)
		if not _owned(unit, player):
			_fail("Command does not own this unit.")
			return {}
	var units = []
	for id in intent.get("unit_ids", intent.get("units", [])):
		var member = _entity_lookup(id)
		if not _owned(member, player):
			_fail("Command does not own every selected unit.")
			return {}
		units.append(member)
	var point = Protocol.vector(intent.point) if intent.has("point") else Vector3.INF
	if point.is_finite() and not _inside(point):
		_fail("Order is outside the battlefield.")
		return {}
	var target = null
	if intent.has("target"):
		target = _entity_lookup(intent.target)
		if not is_instance_valid(target):
			_fail("Target no longer exists.")
			return {}
	elif intent.has("target_id"):
		if intent.target_id is String or (intent.target_id is int and intent.target_id >= 0):
			target = _entity_lookup(intent.target_id)
			if not is_instance_valid(target):
				_fail("Target no longer exists.")
				return {}
	var cohort = null
	if intent.has("members"):
		var key = JSON.stringify(intent.members)
		if not cohorts.has(key):
			var members = intent.members.map(func(id): return _entity_lookup(id))
			if not members.all(func(node): return _owned(node, player)):
				_fail("Command does not own every formation member.")
				return {}
			cohorts[key] = Cohesion.new(members)
		cohort = cohorts[key]
	return {"unit": unit, "units": units, "point": point, "target": target, "cohort": cohort}


func _execute(player, unit, units, point, target, intent, cohort = null) -> bool:
	match intent.kind:
		"order":
			if (
				intent.order == "gather"
				and intent.get("append", false)
				and is_instance_valid(target)
				and "type" in target
				and target.type == "ForwardRefinery"
			):
				return _fail("Cannot queue drop-off to ForwardRefinery.")
			var accepted = false
			for member in units:
				if member.manual_orders == null:
					continue
				if intent.order in ["stop", "hold"]:
					member.manual_orders.cancel()
					if intent.order == "hold":
						member.stance = member.Stance.HOLD_POSITION
					member.action = null
					member.get_node("Movement").stop()
					accepted = true
					continue
				if intent.order == "unload":
					if member.has_meta("garrison_host"):
						member.manual_orders.cancel()
						member.action = null
						accepted = true
					elif member.garrison_mount != null:
						for occupant in member.garrison_mount.occupants.duplicate():
							member.garrison_mount.leave(occupant)
						if (
							is_instance_valid(session.game)
							and session.game.navigation != null
							and session.game.navigation.has_method("mark_avoidance_order_dirty")
						):
							session.game.navigation.mark_avoidance_order_dirty()
						accepted = true
					continue
				var order = {"kind": intent.order, "point": point}
				if intent.has("token"):
					order.token = intent.token
				if cohort != null:
					order.cohort = cohort
				if target != null:
					order.target = weakref(target)
				if intent.has("waypoints"):
					order.waypoints = intent.waypoints.map(Protocol.vector)
				if intent.order == "engineering":
					var angle = deg_to_rad(intent.get("angle", 0) / 1000.0)
					accepted = (
						session.game.engineering.request(
							member, intent.get("id", ""), point, angle, intent.get("append", false)
						)
						or accepted
					)
					continue
				elif (
					intent.order not in ["move", "attack_move", "patrol", "sweep"]
					and target == null
				):
					continue
				if (
					intent.order == "gather"
					and not intent.get("append", false)
					and is_instance_valid(target)
					and "type" in target
					and target.type == "ForwardRefinery"
				):
					var harvest_cls = load(
						"res://source/match/units/actions/CollectingResourcesSequentially.gd"
					)
					if harvest_cls.is_applicable(member, target):
						var audible = member.manual_orders._gate_audible_override == true
						var feedback_kind = member.manual_orders._gate_feedback_override
						member.manual_orders.cancel()
						member.action = member.manual_orders._take_gate_action(
							harvest_cls.new(target)
						)
						if audible:
							MatchSignals.unit_order_issued.emit(member, intent.order)
							member.manual_orders._feedback(
								order,
								true,
								false,
								true,
								"",
								"" if feedback_kind == null else str(feedback_kind)
							)
						accepted = true
					continue
				accepted = (
					member.manual_orders.submit(order, intent.get("append", false)) or accepted
				)
			return accepted
		"produce":
			if unit.production_queue == null:
				return false
			if intent.role not in _factions.production_options(player.faction, unit.type):
				return false
			return (
				unit.production_queue.produce(
					load(_factions.scene_path(player.faction, intent.role))
				)
				!= null
			)
		"cancel_production":
			if (
				unit.production_queue == null
				or intent.index < 0
				or intent.index >= unit.production_queue._queue.size()
			):
				return false
			unit.production_queue.cancel(unit.production_queue._queue[intent.index])
			return true
		"research":
			return player.technology.enqueue(intent.id, unit)
		"cancel_research":
			if intent.index < 0:
				if player.coordination_left > 0:
					player.cancel_coordination()
					return true
				return player.technology.cancel()
			return player.technology.cancel_queued(intent.index)
		"ability":
			return _execute_ability(unit, units, point, target, intent)
		"refiner_config":
			return _execute_refiner(units, intent)
		"black_market_fence":
			return player.fence_exchange()
		"weapon_mode":
			var accepted = false
			for member in units:
				if (
					member.has_method("request_weapon_mode")
					and member.request_weapon_mode(intent.mode)
				):
					accepted = true
			return accepted
		"production_repeat":
			return _execute_production_repeat(player, unit, intent)
		"exchange":
			return player.market_exchange(intent.direction)
		"hire_aircraft":
			return (
				load("res://source/match/economy/FrontierAirContracts.gd").get_for(player).hire(
					intent.role
				)
				!= null
			)
		"signature":
			return player.signatures.activate(units, point) > 0
		"commander":
			return session.game.commander_support.activate(player, point)
		"stance":
			for member in units:
				member.stance = intent.value
			return true
		"formation":
			for member in units:
				if member.manual_orders != null:
					member.manual_orders.formation = intent.value
			return true
		"cohesion":
			var group = Cohesion.new(units)
			for member in units:
				if member.manual_orders != null:
					member.manual_orders.configure_cohesion(intent.value, group)
			return true
		"build":
			return _build(player, point, intent)
		"rally":
			var rally = unit.get_node_or_null("RallyPoint")
			if (
				rally == null
				or (
					target != null
					and not target.is_in_group("resource_units")
					and (not "player" in target or target.player != player)
				)
			):
				return false
			rally.target_unit = target
			rally.global_position = point
			return true
		"revise_order":
			return (
				unit.manual_orders != null
				and unit.manual_orders.revise(
					intent.token, point, intent.get("waypoints", []).map(Protocol.vector)
				)
			)
		"cancel_build":
			return unit.has_method("cancel_construction") and unit.cancel_construction()
		"hire_mercenary":
			return target.is_in_group("points_of_interest") and target.hire(player, intent.role)
		"cancel_mercenary":
			return (
				target.is_in_group("points_of_interest")
				and target.cancel_hire(player, intent.index)
			)
		"surrender":
			session.game.surrender(player)
			return true
	return false


func _build(player, point, intent) -> bool:
	if (
		intent.role not in load("res://source/match/BastionCatalog.gd").STRUCTURES
		or not _factions.roster(player.faction).allows(intent.role, true)
		or not _factions.available(player, intent.role, true)
	):
		return false
	var price = _factions.cost(player, intent.role, true)
	if not player.has_resources(price):
		return false
	var prototype = load(_factions.scene_path(player.faction, intent.role)).instantiate()
	var radius = prototype.radius
	var site = Transform3D(Basis(Vector3.UP, deg_to_rad(intent.get("angle", 0) / 1000.0)), point)
	var placement = load("res://source/match/utils/UnitPlacementUtils.gd")
	var footprint = load("res://source/match/utils/Footprint.gd")
	var existing = (
		session.game.get_cached_group("units") + session.game.get_cached_group("resource_units")
	)
	var nav_rid = session.game.navigation.get_navigation_map_rid_by_domain(
		Constants.Match.Navigation.Domain.TERRAIN
	)
	var valid = placement.VALID
	if session.game.field_position_reserved(point, radius):
		valid = placement.COLLIDES_WITH_AGENT
	elif footprint.has_outline(prototype):
		var polygon = footprint.outline_at(footprint.local_outline(prototype), site)
		var map_polygon = session.game.map.get_topdown_polygon_2d()
		if not Array(polygon).all(func(p): return Geometry2D.is_point_in_polygon(p, map_polygon)):
			valid = placement.NOT_NAVIGABLE
		else:
			valid = placement.validate_footprint_placement(
				polygon, existing, nav_rid, session.game.map
			)
	else:
		valid = placement.validate_agent_placement_position(
			point, radius, existing, nav_rid, session.game.map
		)
	if valid != placement.VALID:
		prototype.free()
		return _fail("Building foundation is blocked or cannot be reached.")
	var workers = player.live_units().filter(func(worker): return worker.type == "Worker")
	if workers.is_empty():
		prototype.free()
		return false
	player.subtract_resources(price)
	session.game._setup_and_spawn_unit(prototype, site, player)
	workers.sort_custom(
		func(a, b):
			return (
				a.global_position.distance_squared_to(point)
				< b.global_position.distance_squared_to(point)
			)
	)
	workers[0].manual_orders.submit(
		{"kind": "construct", "point": point, "target": weakref(prototype)}
	)
	return true


func _execute_ability(unit, units, point: Vector3, target, intent: Dictionary) -> bool:
	var ability_id: String = intent.get("ability_id", intent.get("id", ""))
	if ability_id.is_empty():
		return false
	var casters = units if not units.is_empty() else ([unit] if unit != null else [])
	if casters.is_empty():
		return false
	var queue_append: bool = intent.get("queue_append", false)
	if intent.get("group_sync", false):
		var accepted = false
		for member in casters:
			if member.abilities == null:
				continue
			var ok = (
				member.abilities.queue_or_trigger(ability_id, point, target)
				if queue_append and member.abilities.has_method("queue_or_trigger")
				else member.abilities.trigger(ability_id, point, target)
			)
			accepted = ok or accepted
		return accepted
	var ordered = casters.duplicate()
	if intent.get("smart_subcast", false) and point.is_finite():
		ordered.sort_custom(
			func(a, b):
				var left = ((a.global_position - point) * Vector3(1, 0, 1)).length_squared()
				var right = ((b.global_position - point) * Vector3(1, 0, 1)).length_squared()
				if not is_equal_approx(left, right):
					return left < right
				return session.id_for(a).naturalnocasecmp_to(session.id_for(b)) < 0
		)
	for member in ordered:
		if member.abilities == null:
			continue
		var ok = (
			member.abilities.queue_or_trigger(ability_id, point, target)
			if queue_append and member.abilities.has_method("queue_or_trigger")
			else member.abilities.trigger(ability_id, point, target)
		)
		if ok:
			return true
	if (
		point.is_finite()
		and ability_id
		not in [
			"field_trench",
			"field_wire",
			"tank_mine",
			"field_barricade",
			"scrap_barricade",
			"field_bunker",
			"field_tank_trap",
			"scrap_mine",
			"dismantle_barrier",
			"sweep_mines"
		]
	):
		var mobile_casters = ordered.filter(
			func(u):
				if (
					not is_instance_valid(u)
					or not ("movement_speed" in u)
					or u.movement_speed <= 0.0
					or u.get_node_or_null("Movement") == null
					or u.abilities == null
				):
					return false
				var ab = u.abilities.get_ability(ability_id)
				if ab == null or ab.range <= 0.0 or not ab.is_ready():
					return false
				return u.abilities.availability_issue(ability_id).is_empty()
		)
		if not mobile_casters.is_empty():
			mobile_casters.sort_custom(
				func(a, b):
					var left = ((a.global_position - point) * Vector3(1, 0, 1)).length_squared()
					var right = ((b.global_position - point) * Vector3(1, 0, 1)).length_squared()
					if not is_equal_approx(left, right):
						return left < right
					return session.id_for(a).naturalnocasecmp_to(session.id_for(b)) < 0
			)
			var mover = mobile_casters[0]
			var target_id: String = session.id_for(target) if is_instance_valid(target) else ""
			var cma = load("res://source/match/units/actions/CastMoveAction.gd").new(
				ability_id, point, target_id, target
			)
			mover.issue_manual_order(cma)
			return true
	return false


func _execute_refiner(units: Array, intent: Dictionary) -> bool:
	var accepted = false
	for member in units:
		var refining = member.get_node_or_null("Refining")
		if refining == null:
			continue
		match intent.op:
			"set_batch_tier":
				accepted = refining.set_batch_tier(intent.value) or accepted
			"toggle_overpressure":
				accepted = refining.toggle_overpressure() or accepted
			"toggle_auto_cycle":
				if refining.mode in ["bastion", "frontier"] and refining._is_operational():
					refining.toggle_auto_cycle()
					accepted = true
			"abort_batch":
				accepted = refining.abort_batch() or accepted
			"set_target_tier":
				accepted = refining.set_target_tier(intent.value) or accepted
			"discharge_now":
				var profile = load("res://source/match/economy/RefiningProfile.gd")
				if (
					refining.mode == "helix"
					and refining._is_operational()
					and (
						profile.helix_yield_for_charge(
							refining.charge_seconds, refining.helix_max_tier()
						)
						> 0
					)
				):
					accepted = (refining.discharge_now() > 0) or accepted
			"deploy":
				accepted = refining.deploy() or accepted
			"pack_up":
				accepted = refining.pack_up() or accepted
			"inject_fuel":
				accepted = refining.inject_fuel() or accepted
			"assemble_raider":
				accepted = refining.assemble_raider() or accepted
	return accepted


func _execute_production_repeat(player, unit, intent: Dictionary) -> bool:
	if (
		unit == null
		or unit.production_queue == null
		or not unit.is_constructed()
		or intent.role not in _factions.production_options(player.faction, unit.type)
	):
		return false
	var enabled: bool = intent.get("enabled", true)
	if unit.production_queue.has_method("set_auto_repeat"):
		return unit.production_queue.set_auto_repeat(intent.role, enabled)
	var roles: Array = unit.production_queue.auto_repeat_roles
	if enabled:
		if intent.role not in roles:
			roles.append(intent.role)
	else:
		roles.erase(intent.role)
	return true


func _owned(unit, player) -> bool:
	return (
		is_instance_valid(unit)
		and "player" in unit
		and unit.player == player
		and unit.hp > 0
		and not unit.is_queued_for_deletion()
	)


func _inside(point: Vector3) -> bool:
	return (
		point.x >= 0
		and point.z >= 0
		and point.x <= session.game.map.size.x
		and point.z <= session.game.map.size.y
		and absf(point.y) <= 128
	)


func _fail(message: String) -> bool:
	error = message
	return false
