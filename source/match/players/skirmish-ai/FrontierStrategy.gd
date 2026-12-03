extends RefCounted

const Labor = preload("res://source/match/players/skirmish-ai/SkirmishLabor.gd")
const Orders = preload("res://source/match/orders/ManualOrders.gd")


static func profile(base: Dictionary, personality: String = "balanced") -> Dictionary:
	var result = base.duplicate(true)
	result.first_wave *= 0.91
	result.wave_interval *= 0.88
	result.task_groups += 1
	result.extra_factories = maxi(1, result.extra_factories)
	result.research = [
		"jury_rigged_plating",
		"turbo_injectors",
		"exhaust_scrubbers",
		"high_octane",
		"scrap_cannibalization",
		"battlefield_alchemy",
		"salvage_war_machine",
		"concealed_claymores",
	]
	match personality:
		"bulwark":
			result.first_wave *= 1.35
			result.wave_interval *= 1.2
			result.defense_responders = int(result.get("defense_responders", 6)) + 2
		"blitzkrieg":
			result.first_wave = minf(result.first_wave, 50.0)
			result.wave_interval *= 0.78
			result.task_groups += 1
			result.research = [
				"jury_rigged_plating",
				"turbo_injectors",
				"high_octane",
				"guerrilla_insurgency",
				"exhaust_scrubbers",
				"scrap_cannibalization",
			]
		"sky_marshal":
			result.research = [
				"jury_rigged_plating",
				"turbo_injectors",
				"exhaust_scrubbers",
				"salvage_war_machine",
				"battlefield_alchemy",
			]
		"spec_ops":
			result.task_groups += 1
			result.research = [
				"jury_rigged_plating",
				"concealed_claymores",
				"guerrilla_insurgency",
				"exhaust_scrubbers",
				"turbo_injectors",
			]
	return result


static func command(game, player, units: Array, observed: Array) -> Array:
	var claimed = []
	_air_contract(player, observed)
	_ambush_corridors(game, player, units, observed, claimed)
	# Four firing ports become a mixed mobile squad instead of empty transports.
	for rig in units:
		if rig.garrison_mount == null:
			continue
		var infantry = units.filter(
			func(unit):
				return (
					unit.type in ["RocketInfantry", "SniperInfantry", "Infantry"]
					and not unit.has_meta("garrison_host")
					and unit.global_position.distance_to(rig.global_position) < 12.0
				)
		)
		infantry.sort_custom(
			func(a, b):
				return (
					a.global_position.distance_squared_to(rig.global_position)
					< b.global_position.distance_squared_to(rig.global_position)
				)
		)
		for soldier in infantry:
			if not rig.garrison_mount.can_garrison(soldier):
				break
			if (
				soldier.manual_orders != null
				and soldier.manual_orders.submit(Orders.target_order("garrison", rig))
			):
				claimed.append(soldier)
	return claimed


static func _air_contract(player, observed: Array):
	var pers: String = str(player.personality) if "personality" in player else "balanced"
	var mat_floor: int = 135 if pers == "sky_marshal" else 160
	var ref_floor: int = 45 if pers == "sky_marshal" else 65
	if (
		not player.has_completed_structure("VehicleFactory")
		or not player.has_completed_structure("CommandLab")
		or player.population() < 12
		or player.resource_a < mat_floor
		or player.resource_b < ref_floor
	):
		return
	var contracts = load("res://source/match/economy/FrontierAirContracts.gd").get_for(player)
	if contracts.cooldown_left > 0.0:
		return
	var role = (
		"Bomber"
		if observed.any(func(unit): return unit.has_method("is_constructed"))
		else "Helicopter"
	)
	if observed.any(
		func(unit): return unit.movement_domain == Constants.Match.Navigation.Domain.AIR
	):
		role = "Fighter"
	contracts.hire(role)


static func _ambush_corridors(game, player, units: Array, observed: Array, claimed: Array):
	var pers: String = str(player.personality) if "personality" in player else "balanced"
	if (
		game.engineering == null
		or not player.has_completed_structure("CommandLab")
		or player.resource_a < (55 if pers == "spec_ops" else 70)
	):
		return
	var cap: int = 10 if "guerrilla_insurgency" in player.technology.completed else (8 if pers == "spec_ops" else 5)
	if game.engineering.count_for(player, "mine") >= cap:
		return
	var workers = units.filter(
		func(unit):
			return unit.type == "Worker" and (unit.action == null or Labor.handoff_ready(unit))
	)
	var centers = units.filter(func(unit): return unit.type == "CommandCenter")
	if workers.is_empty() or centers.is_empty():
		return
	var home: Vector3 = centers[0].global_position
	var middle = Vector3(game.map.size.x * 0.5, 0, game.map.size.y * 0.5)
	var deposits = game.get_tree().get_nodes_in_group("resource_units").filter(
		func(resource): return resource.global_position.distance_to(home) > 18.0
	)
	deposits.sort_custom(
		func(a, b):
			return (
				a.global_position.distance_squared_to(middle)
				< b.global_position.distance_squared_to(middle)
			)
	)
	var worker = workers[0]
	for deposit in deposits:
		var approach = (deposit.global_position - home).normalized()
		var point = deposit.global_position - approach * (deposit.radius + 3.0)
		point = game.map.ground_point(Vector2(point.x, point.z))
		if observed.any(
			func(enemy):
				return (
					enemy.attack_range != null
					and enemy.global_position.distance_to(point) < enemy.attack_range + 4.0
				)
		):
			continue
		if game.engineering.placement_error(worker, "mine", point, 0.0) != "":
			continue
		if game.engineering.request(worker, "mine", point, 0.0, Labor.handoff_ready(worker)):
			claimed.append(worker)
			return
