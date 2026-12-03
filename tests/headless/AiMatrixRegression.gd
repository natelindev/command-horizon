# gdlint: disable=duplicated-load
extends SceneTree

const PERSONALITIES = ["bulwark", "blitzkrieg", "sky_marshal", "spec_ops"]
const FACTIONS = ["bastion", "helix", "frontier"]
const MATCH_SIM_SECONDS = 240.0

var _errors: Array[String] = []


func _initialize():
	create_timer(2400.0, true, false, true).timeout.connect(
		func():
			Engine.time_scale = 1.0
			Engine.max_physics_steps_per_frame = 8
			push_error("AiMatrixRegression timed out")
			quit(1)
	)
	_run.call_deferred()


func _check(cond: bool, msg: String) -> bool:
	if not cond:
		_errors.append(msg)
	return cond


func _run():
	root.get_node("SaveManager").autosaves_enabled = false
	root.get_node("Globals").options.restore({"screen": 1, "edge_scrolling": false})

	_test_doctrine_coverage_and_personality_profiles()
	await _test_brutal_zero_maphack()
	await _run_36_match_matrix()

	Engine.time_scale = 1.0
	for msg in _errors:
		push_error(msg)
	print("AiMatrixRegression: %d failures" % _errors.size())
	await root.get_node("Globals").quit_game(0 if _errors.is_empty() else 1)


func _test_doctrine_coverage_and_personality_profiles():
	var diff = load("res://source/match/players/skirmish-ai/SkirmishDifficulty.gd")
	var tech_cat = load("res://source/match/research/TechnologyCatalog.gd")
	var strategies: Dictionary = {
		"bastion": load("res://source/match/players/skirmish-ai/BastionStrategy.gd"),
		"helix": load("res://source/match/players/skirmish-ai/HelixStrategy.gd"),
		"frontier": load("res://source/match/players/skirmish-ai/FrontierStrategy.gd"),
	}
	_check(is_equal_approx(diff.PROFILES[diff.BRUTAL].decision_interval, 0.4), "Brutal 0.4s decision interval")
	_check(diff.PROFILES[diff.BRUTAL].task_groups == 4, "Brutal 4 task groups")
	for p in PERSONALITIES:
		_check(p in diff.PERSONALITIES, "Missing personality in SkirmishDifficulty: " + p)

	var seen_doctrines: Dictionary = {}
	for fac in FACTIONS:
		var bulwark_prof: Dictionary = strategies[fac].profile(diff.of(diff.NORMAL), "bulwark")
		var blitz_prof: Dictionary = strategies[fac].profile(diff.of(diff.NORMAL), "blitzkrieg")
		_check(
			blitz_prof.first_wave < bulwark_prof.first_wave,
			"%s blitzkrieg must attack earlier than bulwark" % fac
		)
		for p in PERSONALITIES:
			var prof: Dictionary = strategies[fac].profile(diff.of(diff.NORMAL), p)
			for r in prof.get("research", []):
				seen_doctrines[r] = true

	for pair in tech_cat.EXCLUSIVE_PAIRS:
		for doc_id in pair:
			_check(seen_doctrines.has(doc_id), "Dual-doctrine branch uncovered by AI matrix: " + doc_id)


func _test_brutal_zero_maphack():
	var constants = root.get_node("Constants")
	var diff = load("res://source/match/players/skirmish-ai/SkirmishDifficulty.gd")
	var settings = load("res://source/data-model/MatchSettings.gd").new()
	settings.skirmish = true
	settings.map_path = "res://source/match/maps/PlainAndSimple.tscn"
	for i in 2:
		var ps = load("res://source/data-model/PlayerSettings.gd").new()
		ps.controller = constants.PlayerType.HUMAN if i == 0 else constants.PlayerType.SIMPLE_CLAIRVOYANT_AI
		ps.faction = "helix" if i == 0 else "bastion"
		ps.difficulty = diff.BRUTAL
		ps.personality = "blitzkrieg"
		ps.team = i
		settings.players.append(ps)
	var game = load("res://source/match/Skirmish.tscn").instantiate()
	game.set_meta("deterministic_ai", true)
	game.settings = settings
	game.map = load(settings.map_path).instantiate()
	root.add_child(game)
	current_scene = game
	for _i in 20:
		await physics_frame
	var human = game._get_human_player()
	var ai = get_nodes_in_group("players").filter(func(p): return p != human)[0]
	var sn = load(load("res://source/match/FactionCatalog.gd").scene_path("helix", "SniperInfantry")).instantiate()
	game._setup_and_spawn_unit(sn, Transform3D(Basis(), Vector3(45, 0, 45)), human, false)
	for _i in 15:
		await physics_frame
	_check(not game.battlefield.is_observed(ai, sn), "Brutal AI must respect fog of war (zero map-hack)")
	game.queue_free()
	for _i in 5:
		await physics_frame


func _run_36_match_matrix():
	var wins: Dictionary = {"bastion": 0.0, "helix": 0.0, "frontier": 0.0}
	var games: Dictionary = {"bastion": 0, "helix": 0, "frontier": 0}
	var total_matches: int = 0
	var personality_first_attack: Dictionary = {"bulwark": [], "blitzkrieg": [], "sky_marshal": [], "spec_ops": []}

	Engine.max_physics_steps_per_frame = 32
	Engine.time_scale = 14.0
	var match_idx: int = 0
	for f0 in FACTIONS:
		for f1 in FACTIONS:
			for round_idx in 4:
				var p0_pers: String = PERSONALITIES[round_idx]
				var p1_pers: String = PERSONALITIES[(round_idx + 1) % 4]
				var diff_level: int = [1, 2, 3, 1][round_idx]
				var outcome: Dictionary = await _run_single_match(
					f0, f1, p0_pers, p1_pers, diff_level, 200 + match_idx * 37
				)
				match_idx += 1
				total_matches += 1
				print("AiMatrix %d/36 %s vs %s -> winner=%d" % [match_idx, f0, f1, outcome.winner])
				if outcome.get("p0_first_attack", -1.0) >= 0.0:
					personality_first_attack[p0_pers].append(outcome.p0_first_attack)
				if outcome.get("p1_first_attack", -1.0) >= 0.0:
					personality_first_attack[p1_pers].append(outcome.p1_first_attack)
				if f0 != f1:
					games[f0] += 1
					games[f1] += 1
					if outcome.winner == 0:
						wins[f0] += 1.0
					elif outcome.winner == 1:
						wins[f1] += 1.0
					else:
						wins[f0] += 0.5
						wins[f1] += 0.5

	Engine.time_scale = 1.0
	Engine.max_physics_steps_per_frame = 8
	_check(total_matches == 36, "Matrix must run exactly 36 matches (got %d)" % total_matches)
	for fac in FACTIONS:
		var wr: float = float(wins[fac]) / maxf(1.0, float(games[fac]))
		print("AiMatrix %s winrate: %.1f%% (%s / %d)" % [fac, wr * 100.0, str(wins[fac]), games[fac]])
		_check(
			wr >= 0.40 and wr <= 0.60,
			"Faction %s winrate %.2f outside 40%-60% balance band" % [fac, wr]
		)
	print("AiMatrix personality first attacks: ", personality_first_attack)


func _run_single_match(
	f0: String, f1: String, p0_pers: String, p1_pers: String, diff_level: int, seed_val: int
) -> Dictionary:
	var constants = root.get_node("Constants")
	var settings = load("res://source/data-model/MatchSettings.gd").new()
	settings.skirmish = true
	settings.advanced_start = false
	settings.map_path = "res://source/match/maps/DesertFrontier.tscn"
	settings.match_seed = seed_val

	for idx in 2:
		var ps = load("res://source/data-model/PlayerSettings.gd").new()
		ps.controller = constants.PlayerType.SIMPLE_CLAIRVOYANT_AI
		ps.faction = f0 if idx == 0 else f1
		ps.difficulty = diff_level
		ps.personality = p0_pers if idx == 0 else p1_pers
		ps.team = idx
		ps.spawn_index = idx
		ps.color = Color.GOLD if idx == 0 else Color.CYAN
		settings.players.append(ps)

	var game = load("res://source/match/Skirmish.tscn").instantiate()
	game.set_meta("deterministic_ai", true)
	game.settings = settings
	game.map = load(settings.map_path).instantiate()
	root.add_child(game)
	current_scene = game
	game.get_node("IsometricCamera3D").set_physics_process(false)

	var sides: Array = game.get_node("Players").get_children()
	var match_kills: Dictionary = {sides[0]: 0, sides[1]: 0}
	var match_hits: Dictionary = {sides[0]: 0, sides[1]: 0}
	var ms := root.get_node("MatchSignals")
	var on_destroy := func(victim, killer):
		if not is_instance_valid(killer) or not is_instance_valid(victim):
			return
		var kp = killer.player if "player" in killer else killer
		var vp = victim.player if "player" in victim else null
		if kp in match_kills and vp != kp:
			match_kills[kp] += 1
	var on_hit := func(victim, attacker):
		if not is_instance_valid(attacker) or not is_instance_valid(victim):
			return
		var ap = attacker.player if "player" in attacker else attacker
		var vp = victim.player if "player" in victim else null
		if ap in match_hits and vp != ap:
			match_hits[ap] += 1
	ms.unit_destroyed.connect(on_destroy)
	ms.unit_weapon_hit.connect(on_hit)

	var first_attacks: Array = [-1.0, -1.0]
	var max_frames: int = 8000
	var frame: int = 0
	while not game.finished and game.simulation_time < MATCH_SIM_SECONDS and frame < max_frames:
		await physics_frame
		frame += 1
		for idx in 2:
			if first_attacks[idx] < 0.0 and sides[idx].attacks_launched > 0:
				first_attacks[idx] = game.simulation_time

	if ms.unit_destroyed.is_connected(on_destroy):
		ms.unit_destroyed.disconnect(on_destroy)
	if ms.unit_weapon_hit.is_connected(on_hit):
		ms.unit_weapon_hit.disconnect(on_hit)

	for idx in 2:
		var side = sides[idx]
		_check(side.resource_a >= 0 and side.resource_b >= 0, "AI overspent resources in matrix match")

	var winner: int = -1
	var s0: float = _score_side(
		sides[0], game._defeat_timers.get(sides[0], 0.0), match_kills[sides[0]], match_hits[sides[0]]
	)
	var s1: float = _score_side(
		sides[1], game._defeat_timers.get(sides[1], 0.0), match_kills[sides[1]], match_hits[sides[1]]
	)
	if game.finished:
		var t0: float = game._defeat_timers.get(sides[0], 0.0)
		var t1: float = game._defeat_timers.get(sides[1], 0.0)
		if t0 > 0.0 and t1 <= 0.0:
			winner = 0
		elif t1 > 0.0 and t0 <= 0.0:
			winner = 1
		elif not is_equal_approx(s0, s1):
			winner = 0 if s0 > s1 else 1
	else:
		if not is_equal_approx(s0, s1):
			winner = 0 if s0 > s1 else 1

	paused = false
	if current_scene == game:
		current_scene = null
	game.queue_free()
	for _i in 10:
		if not is_instance_valid(game):
			break
		await process_frame
	for _i in 2:
		await physics_frame
	return {
		"winner": winner,
		"p0_first_attack": first_attacks[0],
		"p1_first_attack": first_attacks[1],
	}


func _score_side(side: Node, timer: float, kills: int = 0, hits: int = 0) -> float:
	if timer <= 0.0:
		return 0.0
	var score: float = float(side.resource_a + side.resource_b * 2)
	score += float(side.structures_built) * 100.0 + float(side.population()) * 45.0
	score += float(kills) * 180.0 + float(hits) * 6.0
	for u in side.live_units():
		if "hp" in u and u.hp != null and u.hp > 0:
			if "movement_speed" in u and float(u.movement_speed) > 0.0:
				score += float(u.hp)
				if "shields" in u and u.shields != null and u.shields > 0:
					score += float(u.shields)
			if u.type == "CommandCenter":
				score += 400.0
	return score
