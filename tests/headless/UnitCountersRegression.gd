extends "res://tests/headless/SaveRestoreEdges.gd"

var UnitCounters
var Catalog
var RosterInfo


func _run():
	var original_locale = TranslationServer.get_locale()
	TranslationServer.set_locale("en")
	UnitCounters = load("res://source/match/combat/UnitCounters.gd")
	Catalog = load("res://source/match/BastionCatalog.gd")
	RosterInfo = load("res://source/match/hud/RosterInfo.gd")
	root.get_node("SaveManager").autosaves_enabled = false
	_test_definitions()
	_test_tooltip_formatting()
	_test_unit_facts()
	_test_localized_counters()
	await _test_roster_integration()
	for message in errors:
		push_error(message)
	print("Unit counters regression: %d failures" % errors.size())
	TranslationServer.set_locale(original_locale)
	await root.get_node("Globals").quit_game(0 if errors.is_empty() else 1)


func _test_definitions():
	var combat_roles = [
		"Infantry",
		"AssaultInfantry",
		"RocketInfantry",
		"SniperInfantry",
		"Tank",
		"AdvancedTank",
		"CombatRobot",
		"AntiAirVehicle",
		"Drone",
		"Helicopter",
		"Fighter",
		"Bomber",
		"MercenaryWarden",
		"MercenaryRanger",
		"MercenaryLancer",
	]
	for role in combat_roles:
		_check(UnitCounters.COUNTERS.has(role), "Missing counter definition for %s" % role)
		var entry = UnitCounters.COUNTERS.get(role, {})
		_check(not entry.get("role_label", "").is_empty(), "Empty role label for %s" % role)
		var counters = UnitCounters.counters_for(role)
		_check(
			counters.size() >= 3,
			"%s must have multiple counters (got %d)" % [role, counters.size()]
		)
		for counter in counters:
			_check(
				(
					Catalog.NAMES.has(counter)
					or UnitCounters.COUNTERS.has(counter)
					or counter in ["MercenaryWarden", "MercenaryRanger", "MercenaryLancer"]
				),
				"Unknown counter unit '%s' for role '%s'" % [counter, role]
			)
		var strong = UnitCounters.strong_against(role)
		for target in strong:
			_check(
				(
					Catalog.NAMES.has(target)
					or UnitCounters.COUNTERS.has(target)
					or target in ["Worker", "SupplyTruck"]
				),
				"Unknown target unit '%s' in strong_against for role '%s'" % [target, role]
			)


func _test_tooltip_formatting():
	for faction in ["bastion", "helix", "frontier"]:
		var tank_tooltip = UnitCounters.format_tooltip("Tank", faction)
		_check(tank_tooltip.contains("Strong vs:"), "%s: Tank tooltip missing Strong vs" % faction)
		_check(
			tank_tooltip.contains("Countered by:"),
			"%s: Tank tooltip missing Countered by" % faction
		)
		var rocket_tooltip = UnitCounters.format_tooltip("RocketInfantry", faction)
		_check(
			rocket_tooltip.contains("Strong vs:"), "%s: Rocket tooltip missing Strong vs" % faction
		)
		_check(
			rocket_tooltip.contains("Countered by:"),
			"%s: Rocket tooltip missing Countered by" % faction
		)
	var bastion_rocket = UnitCounters.format_tooltip("RocketInfantry", "bastion")
	var helix_rocket = UnitCounters.format_tooltip("RocketInfantry", "helix")
	var frontier_rocket = UnitCounters.format_tooltip("RocketInfantry", "frontier")
	_check(
		bastion_rocket == helix_rocket and bastion_rocket == frontier_rocket,
		"Counter tooltip should be faction-neutral across all factions"
	)
	_check(
		(
			helix_rocket.contains("Main Battle Armor")
			and helix_rocket.contains("Long-Range Precision Marksman")
			and helix_rocket.contains("Light Line Infantry")
		),
		"Counter tooltip should list tactical role labels"
	)
	for forbidden in [
		"Phase infiltrator",
		"Needle skimmer",
		"Outrider",
		"Operator",
		"Marshal Aegis",
		"Spectre Nyx",
		"Pathfinder Rook",
	]:
		_check(
			not helix_rocket.contains(forbidden),
			"Counter tooltip leaked faction-specific name: " + forbidden
		)


func _test_unit_facts():
	var facts = UnitCounters.format_facts("Tank", "bastion")
	_check(facts.size() >= 3, "Tank facts should include role and counter items")
	_check(facts[0].contains("Role:"), "First fact should be tactical role")
	_check(facts[1].contains("Strong vs:"), "Second fact should be strong against")
	_check(facts[2].contains("Countered by:"), "Third fact should be countered by")


func _test_localized_counters():
	TranslationServer.set_locale("zh_CN")
	var tooltip = UnitCounters.format_tooltip("RocketInfantry", "helix")
	_check(tooltip.begins_with("克制："), "Counter tooltip prefix was not translated")
	_check(tooltip.contains("主战装甲"), "Counter tooltip tactical role was not translated")
	_check(not tooltip.contains("针刺悬浮战车"), "Counter tooltip leaked faction-specific Chinese name")
	_check(tooltip.contains("\n被克制："), "Counter tooltip weakness prefix was not translated")
	var facts = UnitCounters.format_facts("Tank", "bastion")
	_check(facts[0] == "定位：主战装甲", "Unit role label or prefix was not translated")
	_check(facts[1].begins_with("克制："), "Unit strengths were not translated")
	_check(facts[2].begins_with("被克制："), "Unit weaknesses were not translated")
	var ascii_word = RegEx.new()
	ascii_word.compile("[A-Za-z]{3,}")
	for role in UnitCounters.COUNTERS.keys():
		var tip = UnitCounters.format_tooltip(role, "helix")
		_check(
			ascii_word.search(tip) == null,
			"Untranslated English token in zh_CN tooltip for %s: %s" % [role, tip]
		)
	TranslationServer.set_locale("en")
	_test_tooltip_formatting()
	_test_unit_facts()


func _test_roster_integration():
	await _skirmish("bastion", "res://source/match/maps/DesertFrontier.tscn", true)
	var player = game._get_human_player()
	var factory = _units(player, "VehicleFactory")[0]
	var info = RosterInfo.inspect(factory, "Tank", false)
	_check(info.text.contains("Strong vs:"), "Roster tooltip missing Strong vs line")
	_check(info.text.contains("Countered by:"), "Roster tooltip missing Countered by line")
	paused = false
	game.queue_free()
	await _frames(5)
