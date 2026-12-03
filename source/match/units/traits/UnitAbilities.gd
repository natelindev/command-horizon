# gdlint: disable=max-returns
extends Node

## Per-unit tactical ability state. Presentation and input can subscribe without
## owning cooldowns or changing base unit stats. All timers use simulation time.
signal ability_triggered(ability, target_point, target_unit)
signal ability_changed(ability)

const Players = preload("res://source/match/Players.gd")
const Macro = preload("res://source/match/economy/MacroEconomy.gd")
const Terrain = preload("res://source/match/maps/terrain/TerrainModel.gd")
const Gate = preload("res://source/match/network/NetworkGate.gd")
const BastionCatalog = preload("res://source/match/BastionCatalog.gd")

var abilities: Array = []
var _by_id: Dictionary = {}
var _siege_anchor: Ability
var _combat_sprint: Ability
var _radar_revealer: Node3D = null
@onready var unit = get_parent()


class RadarRevealMarker:
	extends Node3D
	var sight_range: float = 16.0
	var active: bool = false

	func is_revealing() -> bool:
		return active

	func effective_sight_range(_point = null) -> float:
		return sight_range

	func combat_domain() -> int:
		return load("res://source/match/MatchConstants.gd").Navigation.Domain.AIR


class Ability:
	extends RefCounted
	var id: String
	var name: String
	var description: String
	var key: String
	var target_type: String
	var cooldown: float
	var cooldown_left: float = 0.0
	var range: float
	var radius: float
	var is_active: bool = false
	var duration: float
	var active_left: float = 0.0
	var effect_position: Vector3 = Vector3.ZERO
	var accepts_target_point: bool = false
	var _manager: WeakRef

	func _init(manager, definition: Dictionary):
		_manager = weakref(manager)
		id = definition.id
		name = definition.name
		description = definition.description
		key = definition.key
		target_type = definition.target_type
		cooldown = definition.cooldown
		range = definition.get("range", 0.0)
		radius = definition.get("radius", 0.0)
		duration = definition.get("duration", 0.0)
		accepts_target_point = definition.get("accepts_target_point", false)

	func is_ready() -> bool:
		var manager = _manager.get_ref()
		return manager != null and cooldown_left <= 0.0 and manager.unit_available()

	func trigger(target_point: Vector3 = Vector3.INF, target_unit: Node = null) -> bool:
		var manager = _manager.get_ref()
		return manager != null and manager.trigger(id, target_point, target_unit)


func setup(definitions: Array):
	abilities.clear()
	_by_id.clear()
	for definition in definitions:
		assert(not _by_id.has(definition.id), "Duplicate unit ability")
		assert(definition.key in ["Q", "W", "E", "R", "T", "Y"], "Invalid ability hotkey")
		assert(
			definition.target_type in ["instant", "target_point", "target_unit", "toggle"],
			"Invalid ability target type"
		)
		var ability = Ability.new(self, definition)
		abilities.append(ability)
		_by_id[ability.id] = ability
	_siege_anchor = _by_id.get("siege_anchor")
	_combat_sprint = _by_id.get("combat_sprint")
	set_physics_process(false)
	var game = unit.find_parent("Match")
	if game != null and game.combat_effects != null:
		game.combat_effects.watch_abilities(unit)


func get_ability(id: String):
	return _by_id.get(id)


func unit_available() -> bool:
	return (
		is_instance_valid(unit)
		and unit.is_inside_tree()
		and not unit.is_queued_for_deletion()
		and unit.hp != null
		and unit.hp > 0.0
		and (not unit.has_method("is_constructed") or unit.is_constructed())
		and not unit.has_meta("garrison_host")
	)


func availability_issue(id: String) -> String:
	var ability = get_ability(id)
	if ability == null or not unit_available():
		return "No selected unit has that ability ready."
	return available_ability_issue(ability)


## A synchronous HUD scan can validate the unit once for all its abilities.
## Execution still uses availability_issue/_target_for to revalidate live state.
func available_ability_issue(ability: Ability) -> String:
	var id = ability.id
	if ability.cooldown_left > 0.0:
		return "Ability is cooling down."
	if id == "flux_resonance" and unit.energy < 25.0:
		return "Requires 25 Energy."
	if id == "wasteland_mobilization" and unit.player.logistics < 15.0:
		return "Requires 15 Logistics."
	if id in ["fortify_grid", "pulse_radar"] and unit.player.logistics < 10.0:
		return "Requires 10 Logistics."
	if id in ["power_overdrive", "drone_chaff"]:
		return unit._match.helix_support.ability_issue(unit, id)
	if id == "scrap_mine" and not unit.player.has_completed_structure("CommandLab"):
		return "Complete a Relay workshop to deploy mines."
	if id == "field_barricade" and unit._match.engineering.cooldown_left(unit) > 0.0:
		return "Barricade deployment is cooling down."
	var kind = _engineering_kind(id)
	if kind != "" and kind != "sweep":
		if not unit.player.has_resources(
			unit._match.engineering.deployment_cost(unit.player, kind)
		):
			return "Not enough Materials."
	return ""


func can_trigger(id: String, target_point: Vector3 = Vector3.INF, target_unit: Node = null) -> bool:
	return not _target_for(id, target_point, target_unit).is_empty()


func _target_for(id: String, point: Vector3, target: Node) -> Dictionary:
	var ability = get_ability(id)
	if (
		ability == null
		or not ability.is_ready()
		or get_tree().paused
		or not availability_issue(id).is_empty()
	):
		return {}
	if id == "dismantle_barrier":
		if not unit._match.engineering.can_service(unit, target):
			return {}
		point = target.global_position
	elif id == "frag_grenade":
		if not _valid_breach(target):
			return {}
		var radial = (unit.global_position - target.global_position) * Vector3(1, 0, 1)
		point = target.global_position + radial.normalized() * target.radius
	elif ability.target_type == "target_unit":
		if target != null:
			var valid = (
				Macro.valid_facility(unit.player, target)
				if id == "flux_resonance"
				else _valid_enemy(target)
			)
			if not valid:
				return {}
			point = target.global_position
		elif not ability.accepts_target_point:
			return {}
	elif ability.target_type == "target_point" and not point.is_finite() and is_instance_valid(target):
		point = target.global_position
	if ability.target_type in ["target_unit", "target_point"]:
		if not point.is_finite() or not _in_range(ability, point):
			return {}
		if id == "frag_grenade" and not _throw_clear(point, target):
			return {}
		if id == "phase_shift":
			var movement = unit.get_node_or_null("Movement")
			if movement == null or not movement.phase_destination(point, 8.0).is_finite():
				return {}
	else:
		point = unit.global_position
	return {"point": point, "target": target}


func trigger(
	id: String,
	target_point: Vector3 = Vector3.INF,
	target_unit: Node = null,
	options: Dictionary = {}
) -> bool:
	var owns_orders = Gate.owns_orders(unit)
	var unit_id = Gate.id_for(unit)
	if not unit_id.is_empty():
		var intent = {"kind": "ability", "unit": unit_id, "id": id}
		if not options.is_empty():
			intent = {"kind": "ability", "unit_ids": [unit_id], "ability_id": id}
			for key in ["group_sync", "smart_subcast", "queue_append"]:
				if options.has(key):
					intent[key] = bool(options[key])
		if target_point.is_finite():
			intent.point = Gate.Protocol.quantize(target_point)
		var target_missing_id = false
		if is_instance_valid(target_unit):
			var target_id = Gate.id_for(target_unit)
			if not target_id.is_empty():
				intent.target = target_id
			else:
				target_missing_id = true
		if not target_missing_id:
			var accepted = Gate.intercept(unit, intent)
			if accepted or owns_orders:
				return accepted
		elif owns_orders:
			return false
	elif owns_orders:
		return false
	var resolved = _target_for(id, target_point, target_unit)
	if resolved.is_empty():
		return false
	var ability = get_ability(id)
	if not _execute(ability, resolved.point, resolved.target):
		return false
	ability.cooldown_left = ability.cooldown
	if unit.player.technology != null and "flux_capacitors" in unit.player.technology.completed:
		ability.cooldown_left *= 0.6
		if id == "grid_surge":
			ability.cooldown_left = ability.duration + (ability.cooldown - ability.duration) * 0.6
	if (
		id == "phase_shift"
		and unit.player.technology != null
		and "phase_overload" in unit.player.technology.completed
	):
		ability.cooldown_left *= 0.5
	if id == "guided_salvo" and unit.get_meta("hub_mutation_mechanic", "") == "rapid_salvo_cd":
		ability.cooldown_left *= 0.85
	if (
		unit.get_meta("hub_mutation_mechanic", "") == "sprint_shield_boost"
		and "shields_max" in unit
		and unit.shields_max > 0.0
	):
		unit.shields = unit.shields_max
	_sync_smoke_group()
	set_physics_process(true)
	if is_instance_valid(unit._match) and unit._match.combat_audio != null:
		unit._match.combat_audio.ability(unit, ability.id, resolved.point)
	ability_triggered.emit(ability, resolved.point, resolved.target)
	ability_changed.emit(ability)
	return true


static func trigger_group(
	units: Array,
	id: String,
	target_point: Vector3 = Vector3.INF,
	target_unit: Node = null,
	group_sync: bool = false,
	smart_subcast: bool = false,
	queue_append: bool = false
) -> bool:
	var casters = units.filter(
		func(member): return is_instance_valid(member) and member.abilities != null
	)
	if casters.is_empty():
		return false
	var owns_orders = casters.any(func(member): return Gate.owns_orders(member))
	var unit_ids = casters.map(Gate.id_for).filter(func(uid): return not uid.is_empty())
	var target_missing_id = is_instance_valid(target_unit) and Gate.id_for(target_unit).is_empty()
	if unit_ids.size() == casters.size() and not target_missing_id:
		var intent = {
			"kind": "ability",
			"unit_ids": unit_ids,
			"ability_id": id,
			"group_sync": group_sync,
			"smart_subcast": smart_subcast,
			"queue_append": queue_append
		}
		if target_point.is_finite():
			intent.point = Gate.Protocol.quantize(target_point)
		if is_instance_valid(target_unit):
			intent.target = Gate.id_for(target_unit)
		var accepted = Gate.intercept(casters[0], intent)
		if accepted or owns_orders:
			return accepted
	elif owns_orders:
		return false
	if group_sync:
		var accepted = false
		for member in casters:
			accepted = member.abilities.trigger(id, target_point, target_unit) or accepted
		return accepted
	for member in casters:
		if member.abilities.trigger(id, target_point, target_unit):
			return true
	return false


func _in_range(ability, point: Vector3) -> bool:
	return (
		((point - unit.global_position) * Vector3(1, 0, 1)).length_squared()
		<= ability.range * ability.range
	)


func _valid_enemy(target) -> bool:
	# Explicit friendly-fire orders must never make abilities hurt allies.
	return (
		is_instance_valid(target)
		and target is Node3D
		and "player" in target
		and not Players.allied(unit.player, target.player)
		and load("res://source/match/combat/CombatRules.gd").can_receive(
			unit, target, target.is_in_group("destructible_obstacles")
		)
	)


func _execute(ability, point: Vector3, target: Node) -> bool:
	var field_kind = _engineering_kind(ability.id)
	if field_kind != "":
		return unit._match.engineering.request(unit, field_kind, point)
	match ability.id:
		"phase_shift":
			var ok_shift: bool = unit.get_node("Movement").phase_shift(point)
			if ok_shift and unit.get_meta("hub_mutation_mechanic", "") == "phase_shift_evasion" and unit._match != null:
				unit.set_meta("phase_evasion_until", unit._match.simulation_time + 4.0)
			return ok_shift
		"industrial_overhaul", "flux_resonance":
			return Macro.execute(unit, ability, point, target)
		"grid_surge":
			ability.is_active = true
			ability.active_left = ability.duration
			unit.player.emit_changed()
			return true
		"frag_grenade":
			var game = unit.find_parent("Match")
			if game == null or game.grenade_system == null:
				return false
			var g_radius: float = ability.radius * (1.3 if unit.get_meta("hub_mutation_mechanic", "") == "overpressure_stun_grenade" else 1.0)
			return game.grenade_system.launch(unit, point, g_radius, target)
		"dismantle_barrier":
			return unit._match.engineering.request_dismantle(unit, target)
		"power_overdrive":
			return unit._match.helix_support.toggle_overdrive(ability, unit)
		"drone_chaff":
			return unit._match.helix_support.activate_chaff(ability, unit)

		"combat_sprint", "smoke_screen", "shield_wall", "target_flare", "harmonic_pylon", "wasteland_smoke":
			ability.is_active = true
			ability.active_left = ability.duration
			# Smoke stays at its deployment point when the tank drives away;
			# flare/pylon/wasteland smoke stay anchored at their designated ground point.
			ability.effect_position = (
				point
				if ability.id in ["target_flare", "harmonic_pylon", "wasteland_smoke"]
				else unit.global_position
			)
		"siege_anchor", "mortar_mode":
			ability.is_active = not ability.is_active
			if ability.is_active:
				var movement = unit.get_node_or_null("Movement")
				if movement != null:
					movement.stop()
		"wasteland_mobilization", "fortify_grid", "pulse_radar":
			return Macro.execute(unit, ability, point, target)
		"advance_order":
			ability.is_active = true
			ability.active_left = ability.duration
			ability.effect_position = unit.global_position
			var game = unit.find_parent("Match")
			if game != null and game.battlefield != null:
				var until: float = game.simulation_time + ability.duration
				var r2: float = ability.radius * ability.radius
				var origin: Vector3 = unit.global_position_yless
				for ally in game.get_cached_group("units"):
					if not is_instance_valid(ally) or ally.is_queued_for_deletion():
						continue
					if ally.hp == null or ally.hp <= 0.0 or not Players.allied(unit.player, ally.player):
						continue
					if (ally.global_position_yless - origin).length_squared() > r2:
						continue
					if "suppression" in ally and ally.suppression != null:
						ally.suppression.meter = 0.0
						ally.suppression.recovery_left = 0.0
						ally.suppression.near_misses.clear()
						ally.suppression._update_band()
						ally.suppression.changed.emit()
					ally.set_meta("advance_order_until", until)
		"concussion_grenade":
			var game = unit.find_parent("Match")
			if game != null and game.battlefield != null:
				var rules = load("res://source/match/combat/CombatRules.gd")
				var flat_point: Vector3 = point * Vector3(1, 0, 1)
				for enemy in game.battlefield.nearby_units(point, ability.radius + 1.5):
					if not _valid_enemy(enemy):
						continue
					var hit_r: float = ability.radius + (enemy.radius * 0.5 if "radius" in enemy else 0.0)
					if (enemy.global_position_yless - flat_point).length_squared() > hit_r * hit_r:
						continue
					enemy.receive_damage(unit, 42.0, enemy.global_position)
					if (
						is_instance_valid(enemy)
						and enemy.hp != null
						and enemy.hp > 0.0
						and rules.armor_for(enemy.type) in [1, 2]
						and not BastionCatalog.is_aircraft(enemy.type)
						and not BastionCatalog.is_infantry(enemy.type)
						and not enemy.type in BastionCatalog.STRUCTURES
						and enemy.has_method("apply_stun")
					):
						enemy.apply_stun(1.8)
		"phase_rift_strike":
			var game = unit.find_parent("Match")
			var blink_dest: Vector3 = point
			var strike_center: Vector3 = point
			if is_instance_valid(target) and _valid_enemy(target):
				strike_center = target.global_position
				var dir: Vector3 = (target.global_position - unit.global_position) * Vector3(1, 0, 1)
				if dir.length_squared() > 0.01:
					blink_dest = target.global_position + dir.normalized() * 1.5
			var mv = unit.get_node_or_null("Movement")
			if mv != null and mv.has_method("phase_shift"):
				if not mv.phase_shift(blink_dest):
					unit.global_position = Vector3(blink_dest.x, unit.global_position.y, blink_dest.z)
			else:
				unit.global_position = Vector3(blink_dest.x, unit.global_position.y, blink_dest.z)
			if game != null and game.battlefield != null:
				for enemy in game.battlefield.nearby_units(strike_center, maxf(2.5, ability.radius)):
					if not _valid_enemy(enemy):
						continue
					if "shields" in enemy and enemy.shields > 0.0:
						enemy.shield_component.drain(35.0, game.simulation_time)
					if enemy.has_method("apply_slow"):
						enemy.apply_slow(0.6, 3.0)
		"mag_breach_charge":
			var game = unit.find_parent("Match")
			if game == null or game.battlefield == null:
				return false
			var rules = load("res://source/match/combat/CombatRules.gd")
			var flat_point: Vector3 = point * Vector3(1, 0, 1)
			var candidates: Array = game.battlefield.nearby_units(point, 6.0).duplicate()
			if is_instance_valid(target) and not target in candidates:
				candidates.append(target)
			for enemy in candidates:
				if not _valid_enemy(enemy):
					continue
				var reach: float = ability.radius + (enemy.radius if "radius" in enemy else 0.0)
				if enemy != target and (enemy.global_position_yless - flat_point).length_squared() > reach * reach:
					continue
				var is_bunker: bool = enemy.is_in_group("field_bunkers")
				var is_neutral: bool = enemy.is_in_group("neutral_buildings")
				var is_heavy: bool = rules.armor_for(enemy.type) == 2
				var is_struct: bool = enemy.type in BastionCatalog.STRUCTURES
				if is_bunker or is_neutral or is_heavy or is_struct:
					enemy.receive_damage(unit, 95.0, enemy.global_position)
				if is_instance_valid(enemy) and enemy.has_method("evacuate_breached") and not enemy.occupants.is_empty():
					var survivors: Array = []
					for occupant in enemy.occupants.duplicate():
						if is_instance_valid(occupant) and occupant.hp > 0.0:
							survivors.append(occupant)
					if not survivors.is_empty():
						enemy.evacuate_breached(survivors)
						for occupant in survivors:
							if is_instance_valid(occupant) and "regarrison_lock_left" in occupant:
								occupant.regarrison_lock_left = maxf(occupant.regarrison_lock_left, 2.0)
		"piercing_slug":
			var game = unit.find_parent("Match")
			if game == null or game.projectile_system == null:
				return false
			var slug_target: Node = target
			if not is_instance_valid(slug_target) and game.battlefield != null:
				var best_d2: float = 4.0
				var flat_p: Vector3 = point * Vector3(1, 0, 1)
				for enemy in game.battlefield.nearby_units(point, 2.5):
					if not _valid_enemy(enemy):
						continue
					var d2: float = (enemy.global_position_yless - flat_p).length_squared()
					if d2 <= best_d2:
						best_d2 = d2
						slug_target = enemy
			if not is_instance_valid(slug_target) or not _valid_enemy(slug_target):
				return false
			var weapon_catalog = load("res://source/match/combat/WeaponCatalog.gd")
			var slug_weapon: Dictionary = weapon_catalog.SNIPER.duplicate()
			slug_weapon["ability_damage"] = 38.0
			if game.projectile_system.launch(unit, slug_target, slug_weapon, Vector3.ZERO, point) == null:
				return false
			if "suppression" in slug_target and slug_target.suppression != null:
				slug_target.suppression.add_pressure(60.0)
		"iron_bulwark", "salvage_surge":
			ability.is_active = true
			ability.active_left = ability.duration
			ability.effect_position = unit.global_position
		"phase_blink":
			var mv = unit.get_node_or_null("Movement")
			if mv != null and mv.has_method("phase_shift"):
				return mv.phase_shift(point)
			unit.global_position = Vector3(point.x, unit.global_position.y, point.z)
		"artillery_beacon":
			var game = unit.find_parent("Match")
			if game != null and game.battlefield != null:
				for enemy in game.battlefield.nearby_units(point, maxf(4.0, ability.radius)):
					if _valid_enemy(enemy):
						enemy.receive_damage(unit, 32.0, enemy.global_position)
		"emp_disruptor":
			var game = unit.find_parent("Match")
			if game != null and game.battlefield != null:
				for enemy in game.battlefield.nearby_units(point, maxf(4.0, ability.radius)):
					if _valid_enemy(enemy):
						if "shields" in enemy and enemy.shields > 0:
							enemy.shield_component.drain(60.0, game.simulation_time)
						enemy.receive_damage(unit, 18.0, enemy.global_position)
		"scrap_mine_drop":
			if unit._match != null and unit._match.engineering != null:
				return unit._match.engineering.request(unit, "mine", point)
			ability.effect_position = point
		"guided_salvo", "emp_rocket":
			var game = unit.find_parent("Match")
			if game == null or game.projectile_system == null:
				return false
			var weapon_catalog = load("res://source/match/combat/WeaponCatalog.gd")
			var weapon = (
				weapon_catalog.EMP_ROCKET
				if ability.id == "emp_rocket"
				else weapon_catalog.GUIDED_SALVO
			)
			if game.projectile_system.launch(unit, target, weapon, Vector3.ZERO, point) == null:
				return false
			if ability.id == "emp_rocket" and is_instance_valid(target):
				if "shields" in target and target.shields > 0:
					target.shield_component.drain(50.0, game.simulation_time)
		_:
			return false
	return true


func _engineering_kind(id: String) -> String:
	return (
		{
			"field_barricade": "barricade",
			"scrap_barricade": "barricade",
			"field_bunker": "bunker",
			"field_tank_trap": "tank_trap",
			"scrap_mine": "mine",
			"sweep_mines": "sweep"
		}
		. get(id, "")
	)


func _physics_process(delta: float):
	if not is_finite(delta) or delta <= 0.0:
		return
	var ticking = false
	for ability in abilities:
		var changed = ability.cooldown_left > 0.0 or ability.active_left > 0.0
		ability.cooldown_left = maxf(0.0, ability.cooldown_left - delta)
		if ability.active_left > 0.0:
			ability.active_left = maxf(0.0, ability.active_left - delta)
			if ability.active_left == 0.0:
				ability.is_active = false
		if changed:
			ability_changed.emit(ability)
		ticking = ticking or ability.cooldown_left > 0.0 or ability.active_left > 0.0
	set_physics_process(ticking)
	_sync_smoke_group()


func _sync_smoke_group():
	var smoke = get_ability("smoke_screen")
	if smoke != null and smoke.is_active and smoke.active_left > 0.0:
		add_to_group("active_smoke_screens")
	else:
		remove_from_group("active_smoke_screens")
	var wasteland_smoke = get_ability("wasteland_smoke")
	if wasteland_smoke != null and wasteland_smoke.is_active and wasteland_smoke.active_left > 0.0:
		add_to_group("active_wasteland_smokes")
	else:
		remove_from_group("active_wasteland_smokes")
	var flare = get_ability("target_flare")
	if flare != null and flare.is_active and flare.active_left > 0.0:
		add_to_group("active_target_flares")
	else:
		remove_from_group("active_target_flares")
	var pylon = get_ability("harmonic_pylon")
	if pylon != null and pylon.is_active and pylon.active_left > 0.0:
		add_to_group("active_harmonic_pylons")
	else:
		remove_from_group("active_harmonic_pylons")
	var radar = get_ability("pulse_radar")
	var radar_active: bool = radar != null and radar.is_active and radar.active_left > 0.0
	if radar_active:
		add_to_group("active_pulse_radars")
		_ensure_radar_revealer(radar)
	else:
		remove_from_group("active_pulse_radars")
		_clear_radar_revealer()


func _ensure_radar_revealer(radar: Ability):
	if not is_instance_valid(unit) or not unit.is_inside_tree() or unit._match == null:
		return
	if not Players.allied(unit.player, unit._match.visible_player):
		_clear_radar_revealer()
		return
	if not is_instance_valid(_radar_revealer):
		_radar_revealer = RadarRevealMarker.new()
		_radar_revealer.name = "PulseRadarRevealer"
		unit._match.add_child(_radar_revealer)
		_radar_revealer.add_to_group("revealed_units")
		unit._match.invalidate_group_registry("revealed_units")
	_radar_revealer.sight_range = radar.radius
	_radar_revealer.active = true
	_radar_revealer.global_position = radar.effect_position


func _clear_radar_revealer():
	if is_instance_valid(_radar_revealer):
		_radar_revealer.active = false
		if is_instance_valid(unit) and unit._match != null:
			unit._match.invalidate_group_registry("revealed_units")
		_radar_revealer.queue_free()
		_radar_revealer = null


func _exit_tree():
	_clear_radar_revealer()


func is_active(id: String) -> bool:
	var ability = get_ability(id)
	return ability != null and ability.is_active and unit_available()


func speed_factor() -> float:
	# Definitions stay fixed between setup calls. Retain the ability objects,
	# while reading their live state and availability on every modifier query.
	if _siege_anchor != null and _siege_anchor.is_active and unit_available():
		return 0.0
	var mortar = get_ability("mortar_mode")
	if mortar != null and mortar.is_active and unit_available():
		return 0.0
	var factor = 1.0
	if _combat_sprint != null and _combat_sprint.is_active and unit_available():
		factor *= 1.5
	var surge = get_ability("salvage_surge")
	if surge != null and surge.is_active and unit_available():
		factor *= 1.35
	var wall = get_ability("shield_wall")
	if wall != null and wall.is_active and unit_available():
		factor *= 0.7
	return factor


func range_factor() -> float:
	return 1.0


func damage_factor() -> float:
	return 1.3 if _siege_anchor != null and _siege_anchor.is_active and unit_available() else 1.0


## Snapshot-ready state, separate from definitions and scene references. The
## match save schema can opt into these records without serializing the trait.
func capture() -> Dictionary:
	var state = {}
	for ability in abilities:
		state[ability.id] = {
			"cooldown_left": ability.cooldown_left,
			"active_left": ability.active_left,
			"is_active": ability.is_active,
			"effect_position": ability.effect_position,
		}
	return state


func restore(state: Dictionary):
	var ticking = false
	for ability in abilities:
		var saved = state.get(ability.id, {})
		ability.cooldown_left = clampf(saved.get("cooldown_left", 0.0), 0.0, ability.cooldown)
		ability.active_left = clampf(saved.get("active_left", 0.0), 0.0, ability.duration)
		ability.is_active = (
			bool(saved.get("is_active", false))
			if ability.target_type == "toggle"
			else ability.active_left > 0.0
		)
		ability.effect_position = saved.get("effect_position", unit.global_position)
		ticking = ticking or ability.cooldown_left > 0.0 or ability.active_left > 0.0
		ability_changed.emit(ability)
	set_physics_process(ticking)
	_sync_smoke_group()


func _valid_breach(target) -> bool:
	var game = unit.find_parent("Match")
	var is_neutral = is_instance_valid(target) and target.is_in_group("neutral_buildings")
	var is_bunker = is_instance_valid(target) and target.is_in_group("field_bunkers")
	return (
		is_instance_valid(target)
		and (is_neutral or is_bunker)
		and target.has_method("evacuate_breached")
		and (not is_neutral or target.habitable)
		and target.hp > 0.0
		and not target.occupants.is_empty()
		and target.player != null
		and not Players.allied(unit.player, target.player)
		and game != null
		and game.battlefield.is_observed(unit.player, target)
	)


func _throw_clear(point: Vector3, target) -> bool:
	var game = unit.find_parent("Match")
	if game == null or game.battlefield == null:
		return false
	var start = unit.global_position + Vector3.UP * 0.8
	var end = point + Vector3.UP * 0.8
	if not game.battlefield.line_clear(start, end, unit, target):
		return false
	var terrain = game.map.terrain if "terrain" in game.map else null
	return terrain == null or _throw_terrain_clear(terrain, start, end)


func _throw_terrain_clear(terrain, start: Vector3, end: Vector3) -> bool:
	# Throw clearance is physical: the visibility endpoint allowance must not
	# permit short throws through an intervening wall or raised ground.
	var steps = maxi(1, ceili(start.distance_to(end) / 0.15))
	for index in range(steps + 1):
		var point = start.lerp(end, float(index) / steps)
		var flat = Vector2(point.x, point.z)
		var cell = terrain.cell_index(flat)
		if terrain.height_at(flat) > point.y:
			return false
		if terrain.flags[cell] & Terrain.SOLID and terrain.cover_tops[cell] > point.y:
			return false
	return true
