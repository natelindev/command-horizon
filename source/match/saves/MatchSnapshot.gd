# gdlint: disable=max-file-lines,max-returns
extends RefCounted

const Campaigns = preload("res://source/match/campaign/CampaignCatalog.gd")
const Values = preload("res://source/match/saves/SaveValue.gd")
# Saves from any other version are rejected; there is no migration.
const VERSION = 24
const Benchmark = preload("res://source/match/saves/BenchmarkState.gd")
const ACTION_FIELDS = {
	"EngineeringAction":
	[
		"operation",
		"point",
		"angle",
		"reservation",
		"phase",
		"elapsed",
		"search_index",
		"unreachable",
		"search_path",
		"skipped_mines",
		"_blocked_elapsed",
		"_progress_position"
	],
	"CollectTacticalCargo": ["elapsed", "_target_position"],
	"Garrisoning": ["_elapsed", "_capture_elapsed"],
	"Moving": ["_target_position", "_arrival_elapsed", "_arrival_progress"],
	"MovingToUnit": ["_target_position"],
	"Scavenging": ["_target_position"],
	"AttackMoving": ["destination", "_elapsed", "_arrival_elapsed", "_arrival_progress"],
	"Patrolling":
	["destination", "_elapsed", "_arrival_elapsed", "_arrival_progress", "origin", "endpoint"],
	"AutoAttacking":
	[
		"force_attack",
		"_elapsed",
		"_last_known_position",
		"_lost_contact",
		"_blocked_elapsed",
		"_progress_position",
		"_defense_origin",
		"_defense_radius"
	],
	"AttackingWhileInRange":
	["_shot_limit", "_shots", "_charge_left", "_charge_total", "_charge_origin"],
	"WaitingForTargets": [],
	"Following": ["_last_known_target_unit_position"],
	"FollowingToReachDistance": ["_distance_to_reach", "_last_known_target_unit_position"],
	"CollectingResourcesSequentially":
	["_state", "_kind", "_field_origin", "_waiting_reason", "_retry_left", "_phase_left"],
	"CollectingResourcesWhileInRange": [],
	"Constructing": [],
	"ConstructingWhileInRange": [],
	"Repairing": ["_elapsed", "_finish_when_repaired"],
	"RecoveringAtService":
	["_elapsed", "_stalled", "_blocked", "_last_progress", "_retry_left", "_full_recovery"],
	"AirStation": ["_point", "sweep"],
	"AirStrike": ["force_attack"],
	"AirReturn": [],
	"AirIdle": ["_scan_left"],
	"DroneDive": ["diving", "_velocity", "_aim_point", "force_attack"],
	"CastMoveAction": ["ability_id", "target_point", "target_unit_id"],
}
const ACTION_REFERENCES = ["_target_unit", "_resource_unit", "_cc_unit", "_target", "_escort"]
const ACTION_CHILDREN = ["_shot", "_sub_action"]
const ACTION_TIMERS = ["_timer", "_one_shot_timer", "_range_check_timer"]
var error = ""
var _ids = {}
var _game


func capture(game, at_fixed_boundary = false):
	error = ""
	_ids.clear()
	_game = game
	var authority_boundary = at_fixed_boundary and game.get_meta("network_fixed_boundary", false)
	if (not game.get_tree().paused and not authority_boundary) or not game.is_node_ready():
		return _fail("Pause at a simulation boundary before capturing the match.")
	var presentation = game.get_node_or_null("BattlePresentation")
	if presentation != null:
		presentation.end_collapse()
	if not game.settings.skirmish or game.settings.players.size() not in [2, 3, 4] or game.finished:
		return _fail("Only active skirmishes and supported operations can be saved.")
	var maps = game.get_node("/root/Constants").Match.MAPS.keys()
	for operation in Campaigns.operations().values():
		maps.append(operation.map)
	if not game.settings.scenario.is_empty():
		var document = load("res://source/scenario/ScenarioDocument.gd").new()
		if game.settings.map_path != document.MAP or not document.validate(game.settings.scenario):
			return _fail("Invalid custom battlefield.")
		maps.append(document.MAP)
	if (
		game.settings.map_path not in maps
		or game.settings.mission_id not in [""] + Campaigns.operations().keys()
	):
		return _fail("This map or mission does not have a save contract yet.")
	game.wreck_salvage.flush()
	if game.battlefield_events != null:
		game.battlefield_events.flush()
	var players = game.get_node("Players").get_children().filter(func(p): return "faction" in p)
	var units = game.get_tree().get_nodes_in_group("units").filter(
		func(u): return _live(u) and not u.is_in_group("campaign_bosses")
	)
	var deposits = game.get_tree().get_nodes_in_group("resource_units").filter(_live)
	if units.size() > 140 * players.size() or deposits.size() > 512:
		return _fail("Match exceeds the supported save population or resource limit.")
	for index in range(players.size()):
		_ids[players[index]] = "player-%d" % index
	for index in range(units.size()):
		_ids[units[index]] = "unit-%d" % index
	for index in range(deposits.size()):
		_ids[deposits[index]] = "resource-%d" % index
	var obstacles = game.get_tree().get_nodes_in_group("destructible_obstacles").filter(
		func(obstacle): return _live(obstacle) and not obstacle.is_in_group("engineering_entities")
	)
	for index in obstacles.size():
		_ids[obstacles[index]] = "obstacle-%d" % index
	for target in game.get_tree().get_nodes_in_group("neutral_targets"):
		_ids[target] = target.neutral_id
	for site in load("res://source/match/world/PointOfInterestCatalog.gd").sites(game):
		_ids[site] = site.site_id
	for entity in game.get_tree().get_nodes_in_group("engineering_entities"):
		if _live(entity):
			_ids[entity] = entity.neutral_id
	var settings = _properties(
		game.settings,
		[
			"visibility",
			"visible_player",
			"skirmish",
			"advanced_start",
			"battlefield_events",
			"starting_resources_multiplier",
			"map_path",
			"match_seed",
			"mission_id"
		]
	)
	settings.players = []
	if "tactical_doctrine" in game.settings and str(game.settings.tactical_doctrine) != "balanced":
		settings.tactical_doctrine = str(game.settings.tactical_doctrine)
	if "victory_mode" in game.settings and str(game.settings.victory_mode) != "annihilation":
		settings.victory_mode = str(game.settings.victory_mode)
	if not game.settings.scenario.is_empty():
		settings.scenario = game.settings.scenario.duplicate(true)
	var conquest_modifiers = _capture_conquest_modifiers(game)
	if not conquest_modifiers.is_empty():
		settings.conquest_modifiers = conquest_modifiers
	for player in game.settings.players:
		var side_entry = _properties(
			player,
			[
				"color",
				"controller",
				"spawn_index_offset",
				"faction",
				"difficulty",
				"spawn_index",
				"team"
			]
		)
		if "handicap" in player and not is_equal_approx(float(player.handicap), 1.0):
			side_entry.handicap = clampf(float(player.handicap), 0.75, 1.5)
		if "personality" in player and str(player.personality) != "balanced":
			side_entry.personality = str(player.personality)
		settings.players.append(side_entry)
	var camera = game.get_node("IsometricCamera3D")
	var camera_data: Dictionary = {
		"position": camera.position,
		"rotation": camera.rotation,
		"size": camera.size
	}
	if "_bookmarks" in camera and camera._bookmarks is Dictionary and not camera._bookmarks.is_empty():
		var bookmarks := {}
		for bk in camera._bookmarks:
			var bk_key := str(bk)
			if bk_key in ["1", "2", "3", "4"] and camera._bookmarks[bk] is Vector3:
				bookmarks[bk_key] = camera._bookmarks[bk]
		if not bookmarks.is_empty():
			camera_data["bookmarks"] = bookmarks
	var result = {
		"snapshot_version": VERSION,
		"map_revision":
		load("res://source/match/maps/terrain/BattlefieldRegistry.gd").revision(
			game.settings.map_path
		),
		"settings": settings,
		"simulation_time": game.simulation_time,
		"visual_serial": game._visual_serial,
		"units_produced": game.units_produced,
		"battle_record": game.battle_record.capture(),
		"repair_elapsed": game.repair_service._elapsed,
		"camera": camera_data,
		"players": [],
		"units": [],
		"resources": [],
		"mission": {},
		"ambient":
		game.map.get_node("AmbientLife").capture() if game.map.has_node("AmbientLife") else [],
		"neutral_buildings": game.get_node("NeutralWorld").capture(_reference),
		"fog": _fog(),
		"structure_memory": _structure_memory(),
		"rounds": game.projectile_system.capture(_reference),
		"battlefield_wear": game.battlefield_wear.capture(),
		"grenades": game.grenade_system.capture(_reference),
		"engineering": game.engineering.capture_state(_reference),
		"commander":
		(
			game.commander_support.capture_state(_reference)
			if game.commander_support != null
			else load("res://source/match/saves/GameplayDepthSchema.gd").commander_defaults()
		),
		"events":
		(
			game.battlefield_events.capture_state(_reference)
			if "battlefield_events" in game and game.battlefield_events != null
			else {}
		),
		"refining":
		(
			game.refining_manager.capture_state(_reference)
			if "refining_manager" in game and game.refining_manager != null
			else {}
		),
		"hero_beacons": _capture_hero_beacons(game),
		"campaign_scenario": _capture_campaign_scenario(game),
	}
	if "victory_mode" in game.settings and str(game.settings.victory_mode) == "relay_domination":
		var scores = {}
		if "relay_scores" in game and game.relay_scores is Dictionary:
			for tk in game.relay_scores:
				scores[str(tk)] = int(game.relay_scores[tk])
		result.relay_scores = scores
		result._relay_drain_accum = (
			float(game._relay_drain_accum) if "_relay_drain_accum" in game else 0.0
		)
	if not obstacles.is_empty():
		result.obstacles = []
		for obstacle in obstacles:
			var saved = _properties(
				obstacle,
				[
					"position",
					"rotation",
					"hp",
					"hp_max",
					"radius",
					"obstacle_height",
					"light_barricade"
				]
			)
			saved.id = _reference(obstacle)
			saved.role = "DestructibleObstacle"
			if obstacle.is_in_group("structure_ruins"):
				saved.role = "StructureRuin"
				saved.ruin = obstacle.capture_state()
			result.obstacles.append(saved)
	for player in players:
		result.players.append(_player(player))
	for unit in units:
		result.units.append(_unit(unit))
	for deposit in deposits:
		var kind = "resource_a" if "resource_a" in deposit else "resource_b"
		result.resources.append(
			{
				"id": _reference(deposit),
				"kind": kind,
				"amount": deposit.get(kind),
				"position": deposit.position,
				"field_origin":
				deposit.harvest_origin if deposit.harvest_origin.is_finite() else null,
				"wreck":
				(
					_properties(
						deposit, ["wreck_role", "wreck_faction", "salvage_left", "refined_b"]
					)
					if deposit.is_in_group("salvage_wrecks")
					else {}
				)
			}
		)
	var has_scenario: bool = "campaign_scenario" in game and is_instance_valid(game.campaign_scenario)
	if has_scenario:
		if game.map.has_method("capture_state"):
			result.mission = game.map.capture_state(_reference)
	elif settings.mission_id == "command_horizon" and not has_scenario:
		result.mission = _properties(
			game,
			[
				"alternate_route",
				"deployed",
				"hold_seconds",
				"command_left",
				"command_destroyed",
				"defence_started",
				"defence_time",
				"waves_sent",
				"waves_warned"
			]
		)
		result.mission.challenge = game.settings.campaign_challenge
		result.mission.target_command = (
			_reference(game.target_command) if is_instance_valid(game.target_command) else ""
		)
		result.mission.relay = _properties(game.map.relay, ["progress", "contested"])
		result.mission.relay.owner = _reference(game.map.relay.captured_by)
		result.mission.relay.candidate = _reference(game.map.relay.candidate)
	elif settings.mission_id == "broken_foundry" and not has_scenario:
		result.mission = _properties(
			game, ["alarm", "hold_seconds", "command_left", "response_left", "response_done"]
		)
		result.mission.nodes = []
		for entry in game.nodes:
			var saved = _properties(entry, ["disabled", "batches", "left"])
			saved.unit = _reference(entry.unit) if is_instance_valid(entry.unit) else ""
			result.mission.nodes.append(saved)
		result.mission.relay = _properties(game.map.relay, ["progress", "contested"])
		result.mission.relay.owner = _reference(game.map.relay.captured_by)
		result.mission.relay.candidate = _reference(game.map.relay.candidate)
	elif settings.mission_id == "supply_line" and not has_scenario:
		result.mission = {
			"convoy": [],
			"responses": game.responses.duplicate(),
			"resolved": game.resolved.duplicate()
		}
		for entry in game.convoy:
			result.mission.convoy.append(
				{
					"unit": _reference(entry.unit) if is_instance_valid(entry.unit) else "",
					"leg": entry.leg,
					"clearance": entry.clearance,
					"delivered": entry.delivered
				}
			)
	elif settings.mission_id == "first_orders" and not has_scenario:
		result.mission = _properties(
			game,
			[
				"phase",
				"hold_seconds",
				"command_left",
				"defence_started",
				"defence_time",
				"waves_sent",
				"waves_warned",
				"reuse_badge"
			]
		)
		result.mission.relay = _properties(game.relay, ["progress", "contested"])
		result.mission.relay.owner = _reference(game.relay.captured_by)
		result.mission.relay.candidate = _reference(game.relay.candidate)
	elif settings.mission_id == "split_signal" and not has_scenario:
		result.mission = _properties(
			game,
			[
				"control_seconds",
				"network_seconds",
				"command_left",
				"defence_started",
				"defence_time",
				"waves_sent",
				"waves_warned",
				"network_badge"
			]
		)
		result.mission.relays = game.map.capture_state(_reference).relays
	elif game.map.has_method("capture_state"):
		result.mission = game.map.capture_state(_reference)
	if Campaigns.is_story(settings.mission_id) and not has_scenario and game.has_method("capture_operation"):
		result.mission = game.capture_operation(_reference)
	if "points_of_interest" in game.map:
		result.mission.points_of_interest = game.map.points_of_interest.map(
			func(site): return site.capture_state(_reference)
		)
	if settings.mission_id != "":
		if game.campaign_hero != null:
			result.mission.hero = game.campaign_hero.capture(_reference)
		game._attach_campaign_story()
		if is_instance_valid(game.campaign_story):
			result.mission.story = game.campaign_story.snapshot()
		if "opposition" in game and is_instance_valid(game.opposition):
			result.mission.opposition = game.opposition.capture_state(_reference)
	if not error.is_empty():
		return null
	# The authority detaches containers here, then validates and encodes the inert
	# copy on its worker. Ordinary saves keep the complete synchronous safeguard.
	if authority_boundary:
		return result.duplicate(true)
	# Detach every nested container, reject engine objects, NaN and unsupported types.
	var values = Values.new()
	var encoded = values.encode(result)
	if not values.error.is_empty():
		return _fail(values.error)
	return values.decode(encoded)


func _player(player):
	var result = _properties(
		player,
		["resource_a", "resource_b", "coordination_unlocked", "coordination_left", "_lab_research"]
	)
	result.technology = player.technology.capture()
	result.id = _reference(player)
	result.economy = Benchmark.player_state(player, _reference)
	result.signatures = player.signatures.capture(_reference)
	result.command_left = _game._defeat_timers.get(player, 60.0)
	result.ai = {}
	if "structures_built" in player:
		result.ai = _properties(
			player, ["structures_built", "attacks_launched", "_elapsed", "_production_index"]
		)
		result.ai.wave_age = _game.simulation_time - player._last_wave
		result.ai.enabled = player.is_processing()
		result.ai.cursor = player._army_cursor
		result.ai.groups = _army_groups(player)
	return result


func _unit(unit):
	var result = {
		"id": _reference(unit),
		"player": _reference(unit.player),
		"role": unit.type,
		"position": unit.position,
		"rotation": unit.rotation,
		"stance": int(unit.stance),
		"hp": unit.hp,
		"experience": unit.experience,
		"permanent_scrap_rank": unit.permanent_scrap_rank,
		"damage_visual_band": unit.damage_visual_band,
		"regarrison_lock_left": unit.regarrison_lock_left,
		"suppression": unit.suppression.capture() if unit.suppression != null else {},
		"abilities": unit.abilities.capture() if unit.abilities != null else {},
		"visual_seed": unit.get_meta("visual_seed", 0),
		"signature": unit.signature.capture() if unit.signature != null else {},
		"deployment":
		(
			_properties(unit, ["deployment_left", "deployment_position"])
			if unit.type == "AdvancedTank" and unit.player.faction == "bastion"
			else {}
		),
		"weapon_mode":
		(
			_properties(unit, ["weapon_mode", "pending_weapon_mode", "weapon_switch_left"])
			if unit.type == "CombatRobot" and unit.can_switch_weapon()
			else {}
		),
		"weapon_left":
		maxf(
			0.0, unit.get_meta("next_attack_availability_time", 0) / 1000.0 - _game.simulation_time
		),
		"damage_age":
		(
			_game.simulation_time - unit.last_enemy_damage_time
			if is_finite(unit.last_enemy_damage_time)
			else null
		),
		"construction": unit._construction_progress if unit.has_method("is_constructed") else null,
		"cargo": _properties(unit, ["resource_a", "resource_b"]) if unit.type == "Worker" else {},
		"action": _action(unit.action),
		"orders": {},
		"benchmark": Benchmark.unit_state(unit, _reference),
		"production": {},
		"rally": {},
		"movement": {},
		"air": unit.capture_air(_reference) if unit.has_method("capture_air") else {},
		"groups": [],
		"selected": unit.is_in_group("selected_units"),
	}
	if unit.scrap_hardened_tiers > 0:
		result.scrap_hardened = {
			"tiers": unit.scrap_hardened_tiers, "left": unit.scrap_hardened_left
		}
	if unit.garrison_mount != null:
		result.garrison_mount = unit.garrison_mount.capture(_reference)
	if unit.shields_max > 0:
		result.plasma_shield = {
			"charge": unit.shields,
			"damage_age":
			(
				_game.simulation_time - unit.last_shield_damage_time
				if is_finite(unit.last_shield_damage_time)
				else null
			),
		}
	for index in range(1, 10):
		if unit.is_in_group("unit_group_%d" % index):
			result.groups.append(index)
	if unit.manual_orders != null:
		var orders = unit.manual_orders
		result.orders = _properties(orders, ["status", "_engaged", "_still"])
		result.orders.progress = orders._progress if orders._progress.is_finite() else null
		result.orders.current = _order(orders.current)
		result.orders.pending = orders.pending.map(_order)
	var movement = unit.get_node_or_null("Movement")
	if movement != null:
		result.movement = _properties(
			movement,
			[
				"_has_destination",
				"target_position",
				"velocity",
				"_progress_elapsed",
				"_progress_position",
				"_recovery_left",
				"_recovery_direction"
			]
		)
	if "production_queue" in unit and unit.production_queue != null:
		var queue = unit.production_queue
		result.production = {
			"jobs": [],
			"assembly_state": queue.capture_assembly_state(),
			"auto_repeat_roles": queue.auto_repeat_roles.duplicate()
		}
		for job in queue.get_elements():
			var item = _properties(
				job,
				[
					"time_total",
					"time_left",
					"paid_cost",
					"departure_endpoint",
					"assembly_started",
					"assembly_bonus",
					"batch_count"
				]
			)
			item.role = load("res://source/match/BastionCatalog.gd").type_from_path(
				job.unit_prototype.resource_path
			)
			result.production.jobs.append(item)
	var rally = unit.get_node_or_null("RallyPoint")
	if rally != null:
		result.rally = {"position": rally.position, "target": _reference(rally.target_unit)}
	return result


func _order(order):
	if order.is_empty():
		return {}
	var result = {"kind": order.kind}
	for key in [
		"engineering_kind",
		"angle",
		"reservation",
		"formation",
		"group_center",
		"formation_width",
		"waypoints"
	]:
		if order.has(key):
			result[key] = order[key]
	if order.has("cohort") and order.cohort != null:
		result.cohesion_members = order.cohort.references(_reference)
	if order.has("point"):
		result.point = order.point
	if order.has("target"):
		result.target = _reference(order.target.get_ref())
	return result


func _action(action, depth = 0):
	if not _live(action):
		return {}
	if depth > 12:
		_fail("Action nesting exceeds the save contract.")
		return {}
	var path = action.get_script().resource_path
	var kind = path.get_file().get_basename()
	if kind not in ACTION_FIELDS or path != "res://source/match/units/actions/%s.gd" % kind:
		_fail("Unsupported active action: " + kind)
		return {}
	var state = _properties(action, ACTION_FIELDS[kind])
	if kind == "CastMoveAction":
		if (
			action._pursuit_target == null
			and not str(state.get("target_unit_id", "")).is_empty()
			and action.is_inside_tree()
		):
			action._resolve_target()
		if not str(state.get("target_unit_id", "")).is_empty() or is_instance_valid(
			action._pursuit_target
		):
			state["target_unit_id"] = _reference(action._pursuit_target)
	for key in state:
		if state[key] is Vector3 and not state[key].is_finite():
			state[key] = null  # Explicit not-yet-known position sentinel.
	var result = {"kind": kind, "state": state, "references": {}, "children": {}, "timers": {}}
	for field in ACTION_REFERENCES:
		if field in action:
			result.references[field] = _reference(action.get(field))
	for field in ACTION_CHILDREN:
		if field in action:
			result.children[field] = _action(action.get(field), depth + 1)
	for field in ACTION_TIMERS:
		if field in action and is_instance_valid(action.get(field)):
			var timer = action.get(field)
			# A running timer cannot restart at zero, so ActionRestore starts a due timer
			# at 1 us; record that as due so save/load/save keeps an identical archive.
			result.timers[field] = {
				"left": 0.0 if timer.time_left <= 0.000001 else timer.time_left,
				"wait": timer.wait_time,
				"stopped": timer.is_stopped(),
				"paused": timer.paused
			}
	return result


func _fog():
	if DisplayServer.get_name() == "headless":
		return {"available": false}  # Headless verification fixtures have no render history.
	var image = _game.fog_of_war.exploration_image()
	if image == null or image.is_empty():
		_fail("Exploration image is not ready; retry after the next rendered frame.")
		return {}
	return {
		"available": true,
		"width": image.get_width(),
		"height": image.get_height(),
		"png": Marshalls.raw_to_base64(image.save_png_to_buffer())
	}


func _structure_memory():
	var handler = _game.get_node("Handlers/UnitVisibilityHandler")
	var result = []
	var memories = handler._orphaned_dummies.duplicate()
	memories.append_array(handler._structure_to_dummy_mapping.values())
	for dummy in memories:
		if not _live(dummy):
			continue
		if not dummy.has_meta("memory_role"):
			_fail("A remembered structure has no save identity.")
			continue
		var live_unit = handler._structure_to_dummy_mapping.find_key(dummy)
		(
			result
			. append(
				{
					"entity": _reference(live_unit),
					"role": dummy.get_meta("memory_role"),
					"faction": dummy.get_meta("memory_faction"),
					"color": dummy.get_meta("memory_color"),
					"position": dummy.position,
					"rotation": dummy.rotation,
					"scale": dummy.scale,
				}
			)
		)
	return result


func _properties(object, names):
	var result = {}
	for key in names:
		result[key] = object.get(key)
	return result


func _army_groups(player):
	var result = []
	for group in player._army_groups:
		var members = group.members.map(_reference).filter(func(id): return id != "")
		if members.is_empty():
			continue
		result.append(
			{
				"kind": group.kind,
				"point": group.point,
				"members": members,
				"age": maxf(0, _game.simulation_time - group.started),
				"retiring": group.retiring,
				"workers": group.workers.map(_reference).filter(func(id): return id != "")
			}
		)
	return result


func _reference(object):
	return _ids.get(object, "") if _live(object) else ""


func _live(object):
	return (
		is_instance_valid(object)
		and not object.is_queued_for_deletion()
		and _game.is_ancestor_of(object)
	)


func _capture_hero_beacons(game) -> Array:
	if game.has_method("capture_hero_beacons"):
		return game.capture_hero_beacons(_reference)
	if "hero_beacons" in game:
		if game.hero_beacons is Object and game.hero_beacons.has_method("capture_state"):
			return game.hero_beacons.capture_state(_reference)
		if game.hero_beacons is Array:
			return game.hero_beacons.duplicate(true)
	return []


func _capture_campaign_scenario(game) -> Dictionary:
	if game.has_method("capture_campaign_scenario"):
		return game.capture_campaign_scenario(_reference)
	if "campaign_scenario" in game:
		if (
			game.campaign_scenario != null
			and game.campaign_scenario is Object
			and game.campaign_scenario.has_method("capture_state")
		):
			return game.campaign_scenario.capture_state(_reference)
		if game.campaign_scenario is Dictionary:
			return game.campaign_scenario.duplicate(true)
	return {}


func _capture_conquest_modifiers(game) -> Dictionary:
	var runtime = game.get_node_or_null("ConquestRuntime")
	var raw: Dictionary = (
		game.get_meta("conquest_modifiers")
		if game.has_meta("conquest_modifiers") and game.get_meta("conquest_modifiers") is Dictionary
		else {}
	)
	if raw.is_empty() and runtime == null and not game.has_meta("conquest_state"):
		return {}
	var totals_dict: Dictionary = {}
	if runtime != null and runtime.get("totals") is Dictionary:
		totals_dict = runtime.get("totals")
	elif not raw.is_empty():
		totals_dict = raw
	var enemy_scale_val = runtime.get("enemy_scale") if runtime != null else null
	var enemy_hp_default: float = maxf(1.0, float(enemy_scale_val)) if enemy_scale_val != null else 1.0
	var out: Dictionary = {
		"hp_mult": clampf(float(raw.get("hp_mult", totals_dict.get("hp_mult", 1.0))), 0.5, 2.5),
		"enemy_hp_mult": clampf(float(raw.get("enemy_hp_mult", enemy_hp_default)), 1.0, 2.5),
		"shields_bonus": clampf(
			float(raw.get("shields_bonus", totals_dict.get("shields_bonus", 0.0))), 0.0, 100.0
		),
	}
	var ascension_val = raw.get("ascension", null)
	if ascension_val == null and game.has_meta("conquest_state"):
		var cs = game.get_meta("conquest_state")
		if cs != null and "ascension" in cs:
			ascension_val = cs.ascension
	if ascension_val != null:
		out["ascension"] = clampi(int(ascension_val), 1, 10)
	var node_id_val: String = str(raw.get("node_id", game.get_meta("conquest_node_id", "")))
	if not node_id_val.is_empty():
		out["node_id"] = node_id_val
	var decrees_src = raw.get("active_decrees", null)
	if decrees_src == null and runtime != null:
		decrees_src = runtime.get("decrees")
	if decrees_src == null and game.has_meta("conquest_state"):
		var cs = game.get_meta("conquest_state")
		if cs != null and "active_decrees" in cs:
			decrees_src = cs.active_decrees
	if decrees_src is Array:
		var copied_decrees: Array = []
		for d in decrees_src:
			copied_decrees.append(str(d))
		out["active_decrees"] = copied_decrees
	var mutators_src = raw.get("active_mutators", null)
	if mutators_src == null and runtime != null:
		mutators_src = runtime.get("mutators")
	if mutators_src == null and game.has_meta("conquest_state"):
		var cs = game.get_meta("conquest_state")
		if cs != null and "active_mutators" in cs:
			mutators_src = cs.active_mutators
	if mutators_src is Array:
		var copied_mutators: Array = []
		for m in mutators_src:
			copied_mutators.append(str(m))
		out["active_mutators"] = copied_mutators
	var mod_keys := [
		"hp_mult",
		"damage_mult",
		"speed_mult",
		"cooldown_mult",
		"economy_mult",
		"vision_mult",
		"train_speed_mult",
		"salvage_mult",
		"refine_mult",
		"power_mult",
		"bounty_mult",
		"relay_speed_mult",
		"range_bonus",
		"shields_bonus",
		"starting_a",
		"starting_b",
	]
	var saved_mods := {}
	var mod_source: Dictionary = (
		raw.get("modifiers")
		if raw.get("modifiers") is Dictionary
		else totals_dict
	)
	for mk in mod_keys:
		if mod_source.has(mk):
			saved_mods[mk] = float(mod_source[mk])
	if not saved_mods.is_empty():
		out["modifiers"] = saved_mods
	return out


func _fail(message):
	error = message
	return null
