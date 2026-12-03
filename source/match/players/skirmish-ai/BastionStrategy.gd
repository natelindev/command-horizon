extends RefCounted


## Bastion commits slowly, covers expansions and protects its deployed guns.
static func profile(base: Dictionary, personality: String = "balanced") -> Dictionary:
	var result = base.duplicate(true)
	result.first_wave *= 1.2
	result.wave_interval *= 1.15
	result.research = [
		"field_rations",
		"pressurized_furnaces",
		"reactive_armor",
		"siege_logistics",
		"slag_recirculation",
		"fortress_doctrine",
		"tandem_rockets",
		"bunker_reinforcements",
	]
	match personality:
		"bulwark":
			result.first_wave *= 1.1
			result.defense_responders = int(result.get("defense_responders", 6)) + 2
			result.research_guards = int(result.get("research_guards", 6)) + 1
		"blitzkrieg":
			result.first_wave = minf(result.first_wave, 65.0)
			result.wave_interval *= 0.72
			result.task_groups = int(result.get("task_groups", 2)) + 1
			result.retreat_health *= 0.8
			result.research = [
				"field_rations",
				"iron_blitz",
				"reactive_armor",
				"tandem_rockets",
				"pressurized_furnaces",
				"siege_logistics",
			]
		"sky_marshal":
			result.task_groups = int(result.get("task_groups", 2)) + 1
			result.research = [
				"field_rations",
				"tandem_rockets",
				"reactive_armor",
				"fortress_doctrine",
				"pressurized_furnaces",
				"siege_logistics",
			]
		"spec_ops":
			result.first_wave *= 0.9
			result.wave_interval *= 0.88
			result.task_groups = int(result.get("task_groups", 2)) + 1
			result.research = [
				"field_rations",
				"reactive_armor",
				"bunker_reinforcements",
				"iron_blitz",
				"tandem_rockets",
			]
	return result


static func outpost(units: Array, personality: String = "balanced") -> Dictionary:
	var centers = units.filter(
		func(unit):
			return unit.type == "CommandCenter" and unit.is_constructed()
	)
	var min_turrets: int = 1
	var target_centers: Array = centers if personality == "bulwark" else centers.slice(1)
	for center in target_centers:
		var guards = units.filter(
			func(unit):
				return (
					unit.type == "AntiGroundTurret"
					and unit.global_position.distance_to(center.global_position) < 18.0
				)
		)
		if guards.size() < min_turrets:
			return {"role": "AntiGroundTurret", "origin": center.global_position}
		var service = units.filter(
			func(unit):
				return (
					unit.type == "RepairDepot"
					and unit.global_position.distance_to(center.global_position) < 20.0
				)
		)
		if service.is_empty():
			return {"role": "RepairDepot", "origin": center.global_position}
	return {}


static func command(_game, player, units: Array, observed: Array) -> Array:
	var claimed = []
	for siege in units:
		if siege.type != "AdvancedTank":
			continue
		var contacts = observed.filter(
			func(enemy):
				return (
					enemy.combat_domain() == 1
					and siege.global_position.distance_to(enemy.global_position) <= 15.5
				)
		)
		if contacts.is_empty():
			continue
		# A live firing opportunity holds the siege line in place through deployment.
		if siege.get_node("Movement")._has_destination:
			siege.issue_manual_order(null)
			siege.get_node("Movement").stop()
		claimed.append(siege)
		if player.coordination_unlocked and player.profile().signatures:
			player.signatures.activate([siege], siege.global_position)
	return claimed
