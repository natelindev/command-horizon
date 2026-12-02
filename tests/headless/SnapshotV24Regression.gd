# gdlint: disable=duplicated-load
extends "res://tests/headless/Skirmish.gd"

## Regression tests for MatchSnapshot.VERSION = 24:
## - CastMoveAction capture, schema validation, Vector3.INF <-> null, and restore
## - ProductionQueue.auto_repeat_roles capture, schema validation, and restore
## - Root hero_beacons & campaign_scenario capture, schema validation, and restore
## - Strict rejection of v22/v23 and malformed v24 snapshots (zero runtime migration)


class MockHookTarget:
	extends RefCounted
	var restored_beacons = []
	var restored_scenario = {}

	func capture_hero_beacons(_ref) -> Array:
		return [
			{
				"player_id": "player-0",
				"faction": "bastion",
				"role": "Hero",
				"position": Vector3(20.0, 0.0, 20.0),
				"remaining_seconds": 30.0,
				"saved_xp": 150.0,
			}
		]

	func capture_campaign_scenario(_ref) -> Dictionary:
		return {
			"mission_id": "01_supply_line",
			"stage": 1,
			"collected_black_boxes": ["bb_01"],
			"allied_squads": ["squad_1"],
			"boss_parts": [],
			"phase_timer": 12.0,
		}

	func restore_hero_beacons(beacons: Array, _entities: Dictionary):
		restored_beacons = beacons.duplicate(true)

	func restore_campaign_scenario(scenario: Dictionary, _entities: Dictionary):
		restored_scenario = scenario.duplicate(true)


var _snapshot_cls
var _schema_cls
var _restore_cls
var _cast_move_cls
var _store_cls


func _run():
	factions = load("res://source/match/FactionCatalog.gd")
	constants = root.get_node("Constants")
	_snapshot_cls = load("res://source/match/saves/MatchSnapshot.gd")
	_schema_cls = load("res://source/match/saves/SnapshotSchema.gd")
	_restore_cls = load("res://source/match/saves/MatchRestore.gd")
	_cast_move_cls = load("res://source/match/units/actions/CastMoveAction.gd")
	_store_cls = load("res://source/match/saves/SaveFile.gd")
	root.get_node("SaveManager").autosaves_enabled = false

	_check(_snapshot_cls.VERSION == 24, "MatchSnapshot.VERSION must be 24")
	_test_duck_typed_hooks()
	await _test_v24_roundtrip()
	await _test_cast_move_fallback()
	await _test_negative_rejections()

	for message in _errors:
		push_error(message)
	print("Snapshot v24 regression: %d failures" % _errors.size())
	await root.get_node("Globals").quit_game(0 if _errors.is_empty() else 1)


func _test_duck_typed_hooks():
	var mock = MockHookTarget.new()
	var builder = _snapshot_cls.new()
	var captured_beacons = builder._capture_hero_beacons(mock)
	var captured_scenario = builder._capture_campaign_scenario(mock)
	_check(captured_beacons.size() == 1, "Duck-typed capture_hero_beacons failed")
	_check(
		captured_scenario.get("mission_id") == "01_supply_line",
		"Duck-typed capture_campaign_scenario failed"
	)
	var restorer = _restore_cls.new()
	restorer._data = {
		"hero_beacons": captured_beacons,
		"campaign_scenario": captured_scenario,
	}
	restorer._restore_hero_beacons(mock)
	restorer._restore_campaign_scenario(mock)
	_check(mock.restored_beacons == captured_beacons, "Duck-typed restore_hero_beacons failed")
	_check(
		mock.restored_scenario == captured_scenario, "Duck-typed restore_campaign_scenario failed"
	)


func _setup_match():
	var settings = _settings("bastion", "helix", true)
	settings.map_path = "res://source/match/maps/PlainAndSimple.tscn"
	var game = await _start(settings)
	for player in get_nodes_in_group("players"):
		player.set_process(false)
	await _frames(4)
	return game


func _test_v24_roundtrip():
	var game = await _setup_match()
	var human = game._get_human_player()
	var enemy = get_nodes_in_group("players").filter(func(p): return p != human)[0]
	var infantry = _unit(human, "Infantry")
	var tank = _unit(human, "Tank")
	var enemy_tank = _unit(enemy, "Tank")
	var factory = _unit(human, "VehicleFactory")
	if factory == null:
		factory = load(Catalog.scene_path("VehicleFactory")).instantiate()
		game._setup_and_spawn_unit(factory, Transform3D(Basis(), Vector3(24, 0, 24)), human, false)
	await _frames(2)

	var builder = _snapshot_cls.new()
	paused = true
	var clean_snap = builder.capture(game)
	_check(clean_snap != null, "Clean v24 capture failed: " + builder.error)
	if clean_snap != null:
		_check(clean_snap.snapshot_version == 24, "Snapshot did not record version 24")
		_check(clean_snap.hero_beacons == [], "Clean skirmish hero_beacons must default to []")
		_check(
			clean_snap.campaign_scenario == {},
			"Clean skirmish campaign_scenario must default to {}"
		)

	var cast_point = Vector3(26.5, 0.0, 28.5)
	infantry.action = _cast_move_cls.new("frag_grenade", cast_point, "")
	var enemy_ref_builder = _snapshot_cls.new()
	var saved_with_point = enemy_ref_builder.capture(game)
	_check(saved_with_point != null, "Capture with point CastMoveAction failed")
	var enemy_id = enemy_ref_builder._reference(enemy_tank)
	var infantry_id = enemy_ref_builder._reference(infantry)
	var tank_id = enemy_ref_builder._reference(tank)
	var factory_id = enemy_ref_builder._reference(factory)

	tank.action = _cast_move_cls.new("smoke_screen", Vector3.INF, enemy_id)
	factory.production_queue.auto_repeat_roles = ["Tank", "AntiAirVehicle"]

	var snap = _snapshot_cls.new().capture(game)
	_check(snap != null, "Capture with v24 fields failed")
	var schema = _schema_cls.new()
	_check(schema.validate(snap), "Schema rejected valid v24 snapshot: " + schema.error)

	var saved_tank = _find_unit(snap, tank_id)
	_check(
		saved_tank.action.kind == "CastMoveAction" and saved_tank.action.state.target_point == null,
		"Vector3.INF target_point did not serialize to null"
	)
	_check(
		saved_tank.action.state.target_unit_id == enemy_id,
		"CastMoveAction target_unit_id was not captured"
	)
	var saved_factory = _find_unit(snap, factory_id)
	_check(
		saved_factory.production.auto_repeat_roles == ["Tank", "AntiAirVehicle"],
		"auto_repeat_roles was not captured"
	)

	var save_path = "user://snapshot-v24-regression-%d.json" % OS.get_process_id()
	var store = _store_cls.new()
	_check(store.write_file(save_path, snap), "SaveFile write failed: " + store.error)
	var disk_snap = store.read_file(save_path)
	_check(disk_snap == snap, "SaveFile round-trip altered v24 snapshot")
	DirAccess.remove_absolute(save_path)
	DirAccess.remove_absolute(save_path + ".tmp")

	var restorer = _restore_cls.new()
	var loaded = await restorer.restore(self, disk_snap)
	_check(loaded.ok, "MatchRestore failed on valid v24 snapshot: " + loaded.get("error", ""))
	if loaded.ok:
		game = loaded.game
		var r_infantry = restorer.entities[infantry_id]
		var r_tank = restorer.entities[tank_id]
		var r_factory = restorer.entities[factory_id]
		_check(
			(
				r_infantry.action != null
				and r_infantry.action.get_script() == _cast_move_cls
				and r_infantry.action.ability_id == "frag_grenade"
				and r_infantry.action.target_point == cast_point
				and r_infantry.action.target_unit_id == ""
			),
			"Point CastMoveAction failed to restore"
		)
		_check(
			(
				r_tank.action != null
				and r_tank.action.get_script() == _cast_move_cls
				and r_tank.action.ability_id == "smoke_screen"
				and r_tank.action.target_point == Vector3.INF
				and r_tank.action.target_unit_id == enemy_id
			),
			"Unit CastMoveAction with Vector3.INF failed to restore"
		)
		_check(
			r_factory.production_queue.auto_repeat_roles == ["Tank", "AntiAirVehicle"],
			"auto_repeat_roles failed to restore"
		)

	paused = false
	game.queue_free()
	await _frames(5)


func _test_cast_move_fallback():
	var game = await _setup_match()
	var human = game._get_human_player()
	var infantry = _unit(human, "Infantry")
	paused = true
	var builder = _snapshot_cls.new()
	var snap = builder.capture(game)
	var infantry_id = builder._reference(infantry)
	_find_unit(snap, infantry_id).action = _cast_action("frag_grenade", null, "unit-99999")
	var restorer = _restore_cls.new()
	var loaded = await restorer.restore(self, snap)
	_check(loaded.ok, "Restore failed on unavailable CastMoveAction target")
	if loaded.ok:
		game = loaded.game
		var restored_unit = restorer.entities[infantry_id]
		var waiting_cls = load("res://source/match/units/actions/WaitingForTargets.gd")
		_check(
			(
				restored_unit.action != null
				and restored_unit.action.get_script() == waiting_cls
				and not loaded.warnings.is_empty()
			),
			"Unavailable CastMoveAction target did not fall back to Hold with warning"
		)
	paused = false
	game.queue_free()
	await _frames(5)


func _test_negative_rejections():
	var game = await _setup_match()
	var human = game._get_human_player()
	var factory = _unit(human, "VehicleFactory")
	if factory == null:
		factory = load(Catalog.scene_path("VehicleFactory")).instantiate()
		game._setup_and_spawn_unit(factory, Transform3D(Basis(), Vector3(24, 0, 24)), human, false)
	await _frames(2)
	paused = true
	var builder = _snapshot_cls.new()
	var base = builder.capture(game)
	var infantry_id = builder._reference(_unit(human, "Infantry"))
	var factory_id = builder._reference(factory)
	paused = false
	game.queue_free()
	await _frames(5)

	var with_beacons = base.duplicate(true)
	with_beacons.hero_beacons = [
		{
			"player_id": "player-0",
			"faction": "bastion",
			"role": "Hero",
			"position": Vector3(20.0, 0.0, 20.0),
			"remaining_seconds": 45.0,
			"saved_xp": 275.0,
		}
	]
	with_beacons.campaign_scenario = {
		"mission_id": "01_supply_line",
		"stage": 2,
		"collected_black_boxes": ["bb_01", "bb_02"],
		"allied_squads": [{"id": "squad_a", "alive": 3}],
		"boss_parts": [{"id": "turret_left", "hp": 120.0}],
		"phase_timer": 18.5,
	}
	var schema = _schema_cls.new()
	_check(
		schema.validate(with_beacons),
		"Schema rejected valid hero_beacons/campaign_scenario: " + schema.error
	)

	var checks = [
		"version 22 rejected",
		"version 23 rejected",
		"missing hero_beacons",
		"missing campaign_scenario",
		"missing auto_repeat_roles",
		"duplicate auto_repeat_roles",
		"invalid auto_repeat_roles option",
		"CastMoveAction empty ability_id",
		"CastMoveAction out-of-bounds target_point",
		"CastMoveAction non-unit target_unit_id",
		"CastMoveAction on structure",
		"hero_beacons duplicate player",
		"hero_beacons mismatched faction",
		"hero_beacons excess remaining_seconds",
		"hero_beacons excess saved_xp",
		"campaign_scenario empty mission_id",
		"campaign_scenario missing boss_parts",
		"campaign_scenario invalid black box entry",
	]
	for label in checks:
		var candidate = base.duplicate(true)
		_apply_invalid_mutation(candidate, label, with_beacons, infantry_id, factory_id)
		var check_schema = _schema_cls.new()
		_check(not check_schema.validate(candidate), "Invalid v24 case accepted: " + label)


func _apply_invalid_mutation(
	candidate: Dictionary,
	label: String,
	valid_extras: Dictionary,
	infantry_id: String,
	factory_id: String
):
	match label:
		"version 22 rejected":
			candidate.snapshot_version = 22
		"version 23 rejected":
			candidate.snapshot_version = 23
		"missing hero_beacons":
			candidate.erase("hero_beacons")
		"missing campaign_scenario":
			candidate.erase("campaign_scenario")
		"missing auto_repeat_roles":
			_find_unit(candidate, factory_id).production.erase("auto_repeat_roles")
		"duplicate auto_repeat_roles":
			_find_unit(candidate, factory_id).production.auto_repeat_roles = ["Tank", "Tank"]
		"invalid auto_repeat_roles option":
			_find_unit(candidate, factory_id).production.auto_repeat_roles = ["Infantry"]
		"CastMoveAction empty ability_id":
			_find_unit(candidate, infantry_id).action = _cast_action("", Vector3(10, 0, 10), "")
		"CastMoveAction out-of-bounds target_point":
			_find_unit(candidate, infantry_id).action = _cast_action(
				"frag_grenade", Vector3(-50, 0, 10), ""
			)
		"CastMoveAction non-unit target_unit_id":
			_find_unit(candidate, infantry_id).action = _cast_action(
				"frag_grenade", null, "player-0"
			)
		"CastMoveAction on structure":
			_find_unit(candidate, factory_id).action = _cast_action(
				"frag_grenade", Vector3(10, 0, 10), ""
			)
		"hero_beacons duplicate player":
			var b = valid_extras.hero_beacons[0].duplicate()
			candidate.hero_beacons = [b, b.duplicate()]
		"hero_beacons mismatched faction":
			var b = valid_extras.hero_beacons[0].duplicate()
			b.faction = "helix"
			candidate.hero_beacons = [b]
		"hero_beacons excess remaining_seconds":
			var b = valid_extras.hero_beacons[0].duplicate()
			b.remaining_seconds = 61.0
			candidate.hero_beacons = [b]
		"hero_beacons excess saved_xp":
			var b = valid_extras.hero_beacons[0].duplicate()
			b.saved_xp = 601.0
			candidate.hero_beacons = [b]
		"campaign_scenario empty mission_id":
			var c = valid_extras.campaign_scenario.duplicate(true)
			c.mission_id = ""
			candidate.campaign_scenario = c
		"campaign_scenario missing boss_parts":
			var c = valid_extras.campaign_scenario.duplicate(true)
			c.erase("boss_parts")
			candidate.campaign_scenario = c
		"campaign_scenario invalid black box entry":
			var c = valid_extras.campaign_scenario.duplicate(true)
			c.collected_black_boxes = [123]
			candidate.campaign_scenario = c


func _cast_action(ability_id: String, point, unit_id: String) -> Dictionary:
	return {
		"kind": "CastMoveAction",
		"state":
		{
			"ability_id": ability_id,
			"target_point": point,
			"target_unit_id": unit_id,
		},
		"references": {},
		"children": {},
		"timers": {},
	}


func _find_unit(snapshot: Dictionary, id: String) -> Dictionary:
	return snapshot.units.filter(func(u): return u.id == id)[0]
