extends RefCounted

const InfantryRoster = preload("res://source/match/BastionCatalog.gd")
const Technologies = preload("res://source/match/research/TechnologyCatalog.gd")
const Players = preload("res://source/match/Players.gd")
const Unit = preload("res://source/match/units/Unit.gd")
const Counters = preload("res://source/match/combat/UnitCounters.gd")
const PowerGrid = preload("res://source/match/economy/PowerGrid.gd")
const Weapons = preload("res://source/match/combat/WeaponCatalog.gd")
const BASTION_BALLISTIC_FACTOR = 0.85

# Armor profiles; damage remains floating point all the way to HP.
const MULTIPLIERS = {
	"Infantry rocket": [.3, 1.0, 1.3, 1.0],
	"Sniper rifle": [1.5, .4, .1, .1],
	"Assault rifle": [1.2, .5, .12, .15],
	"Combat shotgun": [1.3, 0.7, 0.15, 0.15],
	"Rifle": [1.0, 0.6, 0.15, 0.15],
	"Autocannon": [1.25, 1.0, 0.45, 0.35],
	"Tank cannon": [0.75, 1.0, 1.0, 0.7],
	"Heavy cannon": [0.35, 0.9, 1.3, 0.8],
	"Precision rail": [0.6, 1.0, 1.4, 0.8],
	"Anti-armor lance": [0.3, 0.8, 2.0, 0.5],
	"Phase lance": [0.3, 0.8, 1.8, 0.5],
	"Strike missile": [0.75, 1.0, 1.0, 0.6],
	"Anti-air": [1.0, 1.0, 1.0, 1.0],
	"Infantry SAM": [0.0, 0.85, 0.0, 0.0],
	"Fighter missile": [1.0, 1.0, 1.0, 1.0],
	"Heavy bomb": [1.1, 1.0, 0.9, 2.0],
	"Loitering munition": [0.6, 1.3, 1.5, 1.2],
	"Flak": [1.0, 1.0, 1.0, 1.0],
	"Siege cannon": [1.6, 1.3, 1.2, 1.4],
	"Mortar shell": [1.3, 1.1, 1.0, 1.6],
	"Prism beam": [0.8, 1.0, 1.3, 1.0],
	"Demolition charge": [1.0, 1.0, 1.0, 1.5],
}
# Shoulder-launched missiles need a short lock before launching at aircraft.
const INFANTRY_SAM_RANGE = 9.0
const INFANTRY_SAM_LOCK = 0.8
const ARMOR_NAMES = ["Infantry", "Light machine", "Heavy armor", "Structure"]
const PROFILES = {
	"Worker": "Autocannon",
	"MercenaryLancer": "Infantry rocket",
	"MercenaryRanger": "Sniper rifle",
	"MercenaryWarden": "Combat shotgun",
	"RocketInfantry": "Infantry rocket",
	"SniperInfantry": "Sniper rifle",
	"AssaultInfantry": "Assault rifle",
	"Hero": "Autocannon",
	"Infantry": "Rifle",
	"CombatRobot": "Autocannon",
	"Tank": "Tank cannon",
	"AdvancedTank": "Precision rail",
	"Helicopter": "Strike missile",
	"Fighter": "Fighter missile",
	"Bomber": "Heavy bomb",
	"Drone": "Loitering munition",
	"AntiAirVehicle": "Flak",
	"AntiGroundTurret": "Tank cannon",
	"AntiAirTurret": "Anti-air",
}


class DamageFacts:
	extends RefCounted
	var role: String
	var faction: String
	var mode: String
	var profile: String
	var damage: float
	var technology_factor: float = 1.0
	var has_technology: bool = false
	var aa_ground_factor: float
	var aa_ground_ready: bool = false
	var player
	var source
	var origin: Vector3
	var has_origin: bool = false
	var airborne: bool
	var ballistic: bool


static func armor_for(role):
	if InfantryRoster.is_infantry(role):
		return 0
	if role in ["Tank", "AdvancedTank", "AntiAirVehicle"]:
		return 2
	if (
		InfantryRoster.is_aircraft(role)
		or role in ["SupplyTruck", "Worker", "RepairRobot", "CombatRobot"]
	):
		return 1
	return 3


static func can_target(source, target, forced = false):
	if not is_instance_valid(source) or not is_instance_valid(target):
		return false
	if PowerGrid.turret_disabled(source) or not _harvester_target(source, target):
		return false
	if _wasteland_smoke_blocks_sight(source, target):
		return false
	if source is Unit:
		return _unit_can_target(source, target, forced)
	return _generic_can_target(source, target, forced)


static func _wasteland_smoke_blocks_sight(source, target) -> bool:
	if (
		not source is Node3D
		or not target is Node3D
		or not source.is_inside_tree()
		or not "player" in source
		or not "player" in target
		or source.player == null
		or target.player == null
		or Players.allied(source.player, target.player)
		or _airborne(source)
		or _airborne(target)
	):
		return false
	var start: Vector3 = source.global_position * Vector3(1, 0, 1)
	var end: Vector3 = target.global_position * Vector3(1, 0, 1)
	if start.distance_squared_to(end) <= 6.25:
		return false
	for manager in source.get_tree().get_nodes_in_group("active_wasteland_smokes"):
		if not manager.is_active("wasteland_smoke"):
			continue
		if Players.allied(manager.unit.player, source.player):
			continue
		var smoke = manager.get_ability("wasteland_smoke")
		if smoke.active_left <= 0.0:
			continue
		var center: Vector3 = smoke.effect_position * Vector3(1, 0, 1)
		if (
			Geometry3D.get_closest_point_to_segment(center, start, end).distance_squared_to(center)
			<= smoke.radius * smoke.radius
		):
			return true
	return false


static func _unit_can_target(source: Unit, target, forced: bool) -> bool:
	if source._native_state != null:
		var native: int = source._native_state.can_target(target, forced)
		if native >= 0:
			return native != 0
	return (
		not source.is_queued_for_deletion()
		and source.hp != null
		and source.hp > 0
		and source.attack_range != null
		and not source.has_meta("breach_pending")
		and not _unit_commander_disabled(source)
		and (not source.has_method("is_constructed") or source.is_constructed())
		and (not source.has_method("armed") or source.armed())
		and can_receive(source, target, forced)
	)


static func _generic_can_target(source, target, forced = false):
	return (
		is_instance_valid(source)
		and not source.is_queued_for_deletion()
		and source.hp != null
		and source.hp > 0
		and source.attack_range != null
		and not source.has_meta("breach_pending")
		and not commander_disabled(source)
		and (not source.has_method("is_constructed") or source.is_constructed())
		and (not source.has_method("armed") or source.armed())
		and can_receive(source, target, forced)
	)


static func commander_disabled(source) -> bool:
	if not is_instance_valid(source):
		return false
	if PowerGrid.turret_disabled(source):
		return true
	if source is Unit:
		return _unit_commander_disabled(source)
	return (
		"_match" in source
		and source._match != null
		and source._match.commander_support != null
		and source._match.commander_support.disabled(source)
	)


static func _unit_commander_disabled(source: Unit) -> bool:
	if "_stun_left" in source and source._stun_left > 0.0:
		return true
	return (
		source._match != null
		and source._match.commander_support != null
		and source._match.commander_support.disabled(source)
	)


static func can_force_target(source, target):
	return can_target(source, target, true)


static func explicit_attack(source, target):
	if not is_instance_valid(source) or not is_instance_valid(target):
		return false
	if "force_attack" in source:
		return source.force_attack
	var action = source.get("action")
	return (
		is_instance_valid(action)
		and "force_attack" in action
		and action.force_attack
		and "_target_unit" in action
		and action._target_unit == target
	)


# Target-side legality shared by live shooters and in-flight rounds (Shot).
static func can_receive(source, target, forced = false):
	if not is_instance_valid(source) or not is_instance_valid(target):
		return false
	if not _harvester_target(source, target):
		return false
	if target is Unit:
		return _unit_can_receive(source, target, forced)
	return _generic_can_receive(source, target, forced)


static func _harvester_target(source, target) -> bool:
	if not "type" in source or source.type != "Worker":
		return true
	if source.player == null or source.player.faction != "frontier" or not "type" in target:
		return false
	if InfantryRoster.is_infantry(target.type):
		return true
	if target.type in ["Worker", "RepairRobot", "CombatRobot", "Drone", "SupplyTruck"]:
		return true
	return (
		target.type in ["Tank", "AntiAirVehicle"]
		and target.player != null
		and target.player.faction == "frontier"
	)


static func _unit_can_receive(source, target: Unit, forced: bool) -> bool:
	if target._native_state != null:
		var native: int = target._native_state.can_receive(source, forced)
		if native >= 0:
			return native != 0
	return (
		not target.is_queued_for_deletion()
		and not target.has_meta("garrison_host")
		and (not "interactive" in target or target.interactive)
		and target.hp != null
		and target.hp > 0
		and (not "invulnerable" in target or not target.invulnerable)
		and (not target.has_method("can_take_damage") or target.can_take_damage())
		and (
			forced
			or explicit_attack(source, target)
			or (
				not Players.allied(source.player, target.player)
				and (not target.has_method("force_attack_only") or not target.force_attack_only())
			)
		)
		and target.combat_domain() in source.attack_domains
	)


static func _generic_can_receive(source, target, forced = false):
	return (
		is_instance_valid(target)
		and not target.is_queued_for_deletion()
		and not target.has_meta("garrison_host")
		and target.has_method("combat_domain")
		and target.has_method("receive_shot")
		and (not "interactive" in target or target.interactive)
		and "hp" in target
		and target.hp != null
		and target.hp > 0
		and (not "invulnerable" in target or not target.invulnerable)
		and (not target.has_method("can_take_damage") or target.can_take_damage())
		and "player" in target
		and (
			forced
			or explicit_attack(source, target)
			or (
				not Players.allied(source.player, target.player)
				and (not target.has_method("force_attack_only") or not target.force_attack_only())
			)
		)
		and target.combat_domain() in source.attack_domains
	)


static func damage(source, target):
	if not can_target(source, target):
		return 0.0
	return _damage(source, target)


# A round keeps its frozen weapon facts after its shooter is destroyed.
static func damage_from(shot, target):
	if not can_receive(shot, target):
		return 0.0
	return _damage(shot, target)


static func _damage(source, target):
	if "raw_damage" in source and source.raw_damage:
		return (
			float(source.attack_damage)
			* smoke_damage_factor(target)
			* high_ground_damage_factor(source, target)
		)
	var facts = damage_facts(source)
	return damage_with_facts(facts, target) if facts != null else 0.0


# Valid for one synchronous acquisition only. Position, abilities, research and
# weapon mode are sampled afresh for every query; impact damage remains live.
static func damage_facts(source) -> DamageFacts:
	if not is_instance_valid(source):
		return null
	if "raw_damage" in source and source.raw_damage:
		return null
	var profile: String = profile_for(source)
	if not MULTIPLIERS.has(profile):
		return null
	var facts = DamageFacts.new()
	facts.source = source
	facts.player = source.player
	facts.role = source.type
	facts.faction = (
		source.player.faction
		if facts.role in ["CombatRobot", "AdvancedTank"] and "faction" in source.player
		else ""
	)
	facts.mode = (
		source.weapon_mode
		if (
			((facts.role == "CombatRobot" and facts.faction == "helix") or (facts.role == "AdvancedTank" and facts.faction == "frontier"))
			and "weapon_mode" in source
		)
		else ""
	)
	if (
		facts.role == "AdvancedTank"
		and facts.faction == "frontier"
		and facts.mode == ""
		and "abilities" in source
		and source.abilities != null
		and source.abilities.is_active("mortar_mode")
	):
		facts.mode = "mortar"
	facts.profile = profile
	facts.ballistic = _ballistic_weapon(source)
	facts.damage = float(source.attack_damage)
	facts.has_technology = source.player.technology != null
	if facts.has_technology:
		facts.technology_factor = source.player.technology.damage_factor(facts.role)
	facts.has_origin = "origin" in source or source is Node3D
	if facts.has_origin:
		facts.origin = source.origin if "origin" in source else source.global_position
	facts.airborne = (
		_airborne(source)
		if source.has_method("combat_domain")
		else InfantryRoster.is_aircraft(facts.role)
	)
	return facts


static func damage_with_facts(facts: DamageFacts, target) -> float:
	if not is_instance_valid(target):
		return 0.0
	var profile: String = facts.profile
	var airborne: bool = _airborne(target)
	if (
		facts.role == "CombatRobot"
		and (airborne or (facts.faction == "helix" and facts.mode == "interception"))
	):
		profile = "Anti-air"
	elif facts.role == "CombatRobot" and facts.faction == "helix":
		profile = "Anti-armor lance"
	elif facts.role == "AdvancedTank" and facts.faction == "frontier" and facts.mode == "mortar":
		profile = "Mortar shell"
	elif facts.role == "RocketInfantry" and airborne:
		profile = "Infantry SAM"
	if not MULTIPLIERS.has(profile):
		return 0.0
	var factor: float = target.signature.damage_factor() if ("signature" in target and target.signature != null) else 1.0
	if facts.has_origin:
		factor *= ruin_cover_factor(facts.origin, target, profile)
	factor *= smoke_damage_factor(target)
	factor *= target_flare_damage_factor(target)
	if target.has_meta("armor_debuff"):
		factor *= 1.0 + float(target.get_meta("armor_debuff", 0.0))

	if (
		"abilities" in target
		and target.abilities != null
		and target.abilities.is_active("shield_wall")
	):
		factor *= 0.6
	var elevation: float = 0.0
	if not facts.airborne and not airborne:
		var origin: Vector3 = facts.origin if facts.has_origin else facts.source.global_position
		elevation = origin.y - target.global_position.y
	factor *= 1.15 if elevation >= 1.5 else 1.0
	# AA weapons retain full air damage; research upgrades ground damage,
	# including parked aircraft whose armor class is still Light machine.
	if profile in ["Anti-air", "Flak"] and not airborne:
		if not facts.aa_ground_ready:
			facts.aa_ground_factor = aa_ground_damage_factor(facts.player)
			facts.aa_ground_ready = true
		factor *= facts.aa_ground_factor
	if facts.has_technology:
		factor *= facts.technology_factor
	var armor = armor_for(target.type)
	if (
		armor == 3
		and facts.ballistic
		and target is Unit
		and target.type in InfantryRoster.STRUCTURES
		and target.player != null
		and target.player.faction == "bastion"
	):
		factor *= BASTION_BALLISTIC_FACTOR
	if target.is_in_group("neutral_targets") and airborne:
		armor = 1
	if (
		facts.role == "Tank"
		and facts.has_technology
		and "tank_stabilizers" in facts.player.technology.completed
		and armor in [0, 3]
	):
		factor *= 1.25
	if (
		facts.role == "RocketInfantry"
		and facts.has_technology
		and "tandem_rockets" in facts.player.technology.completed
		and armor == 2
	):
		factor *= 1.35
	if (
		"player" in target
		and target.player != null
		and target.player.technology != null
		and "reactive_armor" in target.player.technology.completed
		and armor in [1, 2]
		and profile in ["Rifle", "Assault rifle", "Autocannon"]
	):
		factor *= 0.75
	var live_src = facts.source.shooter() if (is_instance_valid(facts.source) and facts.source.has_method("shooter")) else facts.source
	if is_instance_valid(live_src) and live_src is Object:
		var mech: String = str(live_src.get_meta("hub_mutation_mechanic", ""))
		if (
			mech == "walker_close_overdrive"
			and live_src is Node3D
			and target is Node3D
			and live_src.global_position_yless.distance_to(target.global_position_yless) <= 6.0
		):
			factor *= 1.3
		elif mech == "beam_damage_ramp" and "_ramp_seconds" in live_src:
			factor *= 1.0 + minf(0.45, float(live_src._ramp_seconds) * 0.15)
		elif mech == "prism_single_overheat":
			if "aim_target" in live_src and target == live_src.aim_target:
				factor *= 1.7
			else:
				factor *= 0.25
		elif mech == "bonus_vs_heavy_35" and armor == 2:
			factor *= 1.35
		if live_src.get_meta("ambush_opener_ready", false):
			factor *= 1.35
	return facts.damage * MULTIPLIERS[profile][armor] * factor


static func _ballistic_weapon(source) -> bool:
	# Several energy weapons share bullet/missile flight solvers. Classify their
	# authored weapon identity, rather than treating those trajectories as armor.
	if (
		"faction" in source.player
		and source.player.faction == "helix"
		and source.type in ["Hero", "CombatRobot"]
	):
		return false
	var weapon = Weapons.profile(source)
	return (
		weapon.get("kind", "") in ["bullet", "shell", "rocket", "missile"]
		and (
			weapon.get("id", "")
			not in [
				"pulse_laser",
				"prism_beam",
				"thermal_beam",
				"ion_disruptor",
				"interceptor",
				"emp_rocket"
			]
		)
	)


static func ruin_cover_factor(origin: Vector3, target, profile: String) -> float:
	if (
		profile not in ["Rifle", "Assault rifle", "Sniper rifle", "Autocannon"]
		or not InfantryRoster.is_infantry(target.type)
		or not target.is_inside_tree()
	):
		return 1.0
	var point = target.global_position_yless
	var start = origin * Vector3(1, 0, 1)
	for ruin in target.get_tree().get_nodes_in_group("structure_ruins"):
		if ruin.hp <= 0.0 or ruin.is_queued_for_deletion():
			continue
		var center = ruin.global_position_yless
		if center.distance_to(point) > ruin.radius + 1.5:
			continue
		var forward = point - start
		if forward.length_squared() < .01:
			continue
		var ratio = (center - start).dot(forward) / forward.length_squared()
		if ratio <= 0.0 or ratio >= 1.0:
			continue
		if (
			Geometry3D.get_closest_point_to_segment(center, start, point).distance_to(center)
			<= ruin.radius
		):
			return .8
	return 1.0


## Smoke protects allied ground targets at its fixed deployment point. Multiple
## screens do not stack, and in-flight rounds use the same rule as live weapons.
static func smoke_damage_factor(target) -> float:
	if (
		not is_instance_valid(target)
		or not target is Node3D
		or not target.is_inside_tree()
		or _airborne(target)
	):
		return 1.0
	for manager in target.get_tree().get_nodes_in_group("active_smoke_screens"):
		if not manager.is_active("smoke_screen"):
			continue
		if not Players.allied(manager.unit.player, target.player):
			continue
		var smoke = manager.get_ability("smoke_screen")
		var offset = (target.global_position - smoke.effect_position) * Vector3(1, 0, 1)
		if smoke.active_left > 0.0 and offset.length_squared() <= smoke.radius * smoke.radius:
			return 0.5
	return 1.0


## Target flare marks enemy targets in the area, increasing damage taken by 20%.
static func target_flare_damage_factor(target) -> float:
	if not is_instance_valid(target) or not target is Node3D or not target.is_inside_tree():
		return 1.0
	for manager in target.get_tree().get_nodes_in_group("active_target_flares"):
		if not manager.is_active("target_flare"):
			continue
		if Players.allied(manager.unit.player, target.player):
			continue
		var flare = manager.get_ability("target_flare")
		var offset = (target.global_position - flare.effect_position) * Vector3(1, 0, 1)
		if flare.active_left > 0.0 and offset.length_squared() <= flare.radius * flare.radius:
			return 1.2
	return 1.0


static func aa_ground_damage_factor(player):
	return (
		player.technology.aa_ground_damage_factor()
		if player.technology != null
		else Technologies.AA_GROUND_DAMAGE_FACTOR
	)


static func range_for(source, target):
	if not is_instance_valid(source) or not is_instance_valid(target):
		return 0.0
	if (
		source.type == "CombatRobot"
		and source.player.faction != "helix"
		and target.combat_domain() == Constants.Match.Navigation.Domain.AIR
	):
		return minf(6.5, source.attack_range)
	if source.type == "RocketInfantry" and _airborne(target):
		var sam_r: float = INFANTRY_SAM_RANGE + (2.0 if source.get_meta("hub_mutation_mechanic", "") == "tandem_range_booster" else 0.0)
		return minf(sam_r, source.attack_range)
	var tech_range = 0.0
	if (
		source.type == "Tank"
		and "player" in source
		and source.player != null
		and source.player.technology != null
		and "tank_stabilizers" in source.player.technology.completed
	):
		tech_range += 1.5
	var mech_range = 0.0
	var src_mech: String = str(source.get_meta("hub_mutation_mechanic", ""))
	if src_mech == "garrison_range_boost" and source.has_meta("garrison_host"):
		mech_range += 2.0
	elif src_mech == "shielded_range_boost" and "shields" in source and float(source.shields) > 0.0:
		mech_range += 1.5
	return (
		source.attack_range
		+ tech_range
		+ mech_range
		+ high_ground_range_bonus(source, target)
		+ (target.radius if target.is_in_group("neutral_buildings") else 0.0)
		+ (
			source.get_meta("garrison_host").radius + 2.0
			if source.has_meta("garrison_host")
			else 0.0
		)
	)


# Aircraft altitude never confers a terrain advantage. In-flight shots use
# their frozen launch position, even after their shooter moves or dies.
static func elevation_difference(source, target) -> float:
	if not is_instance_valid(source) or not is_instance_valid(target):
		return 0.0
	if _airborne(target):
		return 0.0
	if source.has_method("combat_domain") and _airborne(source):
		return 0.0
	if not source.has_method("combat_domain") and InfantryRoster.is_aircraft(source.type):
		return 0.0
	var origin = source.origin if "origin" in source else source.global_position
	return origin.y - target.global_position.y


static func high_ground_damage_factor(source, target) -> float:
	return 1.15 if elevation_difference(source, target) >= 1.5 else 1.0


static func high_ground_range_bonus(source, target = null) -> float:
	if not is_instance_valid(source) or source.attack_range == null:
		return 0.0
	if typeof(target) == TYPE_OBJECT and not is_instance_valid(target):
		return 0.0
	if is_instance_valid(target):
		var difference = elevation_difference(source, target)
		if difference <= -1.5:
			return -float(source.attack_range) * 0.2
		return float(source.attack_range) * 0.25 if difference >= 1.5 else 0.0
	# Broad-phase acquisition must cover every possible downhill target,
	# including when the shooter stands on a ramp rather than a plateau top.
	return 0.0 if _airborne(source) else float(source.attack_range) * 0.25


static func preparation_for(unit, target = null):
	if not is_instance_valid(unit):
		return 0.0
	if typeof(target) == TYPE_OBJECT and not is_instance_valid(target):
		return 0.0
	if unit.type == "RocketInfantry":
		var sam_lock = (
			0.4
			if (
				"player" in unit
				and unit.player != null
				and unit.player.technology != null
				and "tandem_rockets" in unit.player.technology.completed
			)
			else INFANTRY_SAM_LOCK
		)
		return sam_lock if is_instance_valid(target) and _airborne(target) else 0.0
	var prep = 0.75
	if (
		"player" in unit
		and unit.player != null
		and unit.player.technology != null
		and "flux_capacitors" in unit.player.technology.completed
	):
		prep = 0.45
	if unit.type == "AdvancedTank":
		return prep if unit.player != null and unit.player.faction == "helix" else 0.0
	if (
		unit.type == "CombatRobot"
		and unit.player.faction == "helix"
		and unit.weapon_mode == "precision"
	):
		return prep
	return 0.0


static func describe(unit):
	if not is_instance_valid(unit):
		return ""
	var text = ARMOR_NAMES[armor_for(unit.type)]
	if unit.type == "AdvancedTank" and unit.player.faction == "helix":
		return text + " · Precision rail · " + unit.deployment_status()
	if PROFILES.has(unit.type):
		text += " · " + profile_for(unit)
		if unit.type == "CombatRobot":
			if unit.player.faction == "helix":
				return ARMOR_NAMES[armor_for(unit.type)] + " · " + unit.weapon_status()
			text += " 8 m / AA 6.5 m · shared reload"
		elif unit.type == "RocketInfantry":
			text += " 10 m / AA missile 9 m · shared reload"
	return text


static func _airborne(target):
	return (
		is_instance_valid(target)
		and target.combat_domain() == Constants.Match.Navigation.Domain.AIR
	)


static func profile_for(unit):
	if not is_instance_valid(unit):
		return ""
	if unit.type == "Hero" and unit.player.faction == "helix":
		return "Phase lance"
	if unit.type == "AdvancedTank":
		if (
			unit.player.faction == "frontier"
			and (
				("weapon_mode" in unit and unit.weapon_mode == "mortar")
				or ("abilities" in unit and unit.abilities != null and unit.abilities.is_active("mortar_mode"))
			)
		):
			return "Mortar shell"
		return {"bastion": "Siege cannon", "helix": "Prism beam", "frontier": "Autocannon"}.get(
			unit.player.faction, "Precision rail"
		)
	if unit.type == "CombatRobot" and unit.player.faction == "frontier":
		return "Demolition charge"
	return PROFILES.get(unit.type, "")
