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

var abilities: Array = []
var _by_id: Dictionary = {}
var _siege_anchor: Ability
var _combat_sprint: Ability
@onready var unit = get_parent()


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
	if id in ["wasteland_mobilization", "fortify_grid"] and unit.player.logistics < 10.0:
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
			return unit.get_node("Movement").phase_shift(point)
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
			return game.grenade_system.launch(unit, point, ability.radius, target)
		"dismantle_barrier":
			return unit._match.engineering.request_dismantle(unit, target)
		"power_overdrive":
			return unit._match.helix_support.toggle_overdrive(ability, unit)
		"drone_chaff":
			return unit._match.helix_support.activate_chaff(ability, unit)

		"combat_sprint", "smoke_screen", "shield_wall", "target_flare":
			ability.is_active = true
			ability.active_left = ability.duration
			# Smoke stays at its deployment point when the tank drives away;
			# flare illuminates its designated target area.
			ability.effect_position = (
				point if ability.id == "target_flare" else unit.global_position
			)
		"siege_anchor", "mortar_mode":
			ability.is_active = not ability.is_active
			if ability.is_active:
				var movement = unit.get_node_or_null("Movement")
				if movement != null:
					movement.stop()
		"wasteland_mobilization", "fortify_grid":
			return Macro.execute(unit, ability, point, target)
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
	var flare = get_ability("target_flare")
	if flare != null and flare.is_active and flare.active_left > 0.0:
		add_to_group("active_target_flares")
	else:
		remove_from_group("active_target_flares")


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
