# gdlint: disable=max-file-lines,duplicated-load
extends SceneTree

var game = null
var errors: Array = []


func _initialize():
	create_timer(120.0, true, false, true).timeout.connect(
		func():
			push_error("CampaignProgressionUpgradesRegression timed out")
			quit(1)
	)
	_run.call_deferred()


func _check(cond: bool, message: String) -> void:
	if not cond:
		errors.append(message)


func _frames(count: int) -> void:
	for _i in count:
		await physics_frame


func _run():
	root.get_node("SaveManager").autosaves_enabled = false
	root.get_node("Globals").options.restore(
		{"screen": 1, "edge_scrolling": false, "language": "en"}
	)

	var catalog_cls = load("res://source/match/campaign/CampaignCatalog.gd")
	var progress_cls = load("res://source/match/campaign/CampaignProgress.gd")
	var hub_cls = load("res://source/match/campaign/CampaignHubState.gd")

	var pid := OS.get_process_id()
	var prog_path := "user://progression-upgrade-test-%d.json" % pid
	var hub_path := prog_path + ".hub"
	DirAccess.remove_absolute(prog_path)
	DirAccess.remove_absolute(hub_path)

	# 1. Sequential operation unlocking and catalog ordering
	var progress = progress_cls.new()
	progress.read_progress(prog_path)
	_check(
		progress.is_operation_unlocked("supply_line", "bastion"),
		"First Bastion mission should be unlocked by default"
	)
	_check(
		not progress.is_operation_unlocked("first_orders", "bastion"),
		"Second Bastion mission should be locked initially"
	)
	_check(
		progress.next_uncompleted_operation("bastion") == "supply_line",
		"Next uncompleted operation should be supply_line"
	)
	_check(progress.record_supply_victory(prog_path), "Failed to record supply_line victory")
	_check(
		progress.is_operation_unlocked("first_orders", "bastion"),
		"Second Bastion mission should unlock after completing supply_line"
	)
	_check(
		progress.next_uncompleted_operation("bastion") == "first_orders",
		"Next uncompleted operation should advance to first_orders"
	)
	_check(
		not progress.is_operation_unlocked("split_signal", "bastion"),
		"Third Bastion mission should remain locked"
	)
	_check(
		catalog_cls.next_operation("supply_line") == "first_orders",
		"next_operation from supply_line should be first_orders"
	)
	_check(
		catalog_cls.next_operation("first_orders") == "split_signal",
		"next_operation from first_orders should be split_signal"
	)
	_check(
		catalog_cls.next_operation("command_horizon") == "",
		"next_operation from final mission should be empty"
	)

	# 2. Schema v5 contract & legacy schema-4 reset safety
	_check(hub_cls.SCHEMA_VERSION == 5, "CampaignHubState.SCHEMA_VERSION must be 5")
	var legacy_file := FileAccess.open(hub_path, FileAccess.WRITE)
	_check(legacy_file != null, "Could not write legacy schema-4 fixture")
	if legacy_file != null:
		legacy_file.store_string(
			JSON.stringify(
				{
					"schema": 4,
					"faction": "bastion",
					"tech_points": 999,
					"doctrines": {"bastion": "fortress_doctrine"},
					"moral_choices": {"cinder_ford_civilians": "A"},
				}
			)
		)
		legacy_file.close()
	var state = hub_cls.new()
	_check(not state.read_state(hub_path), "Legacy schema-4 file must be rejected")
	_check(
		state.tech_points == 0 and state.doctrines.is_empty() and state.moral_choices.is_empty(),
		"Legacy schema-4 read failure must reset state cleanly to defaults"
	)
	_check("Legacy" in state.error, "Legacy schema-4 error message missing: " + state.error)
	DirAccess.remove_absolute(hub_path)
	_check(state.read_state(hub_path), "Missing hub file should initialize cleanly")

	# 3. Non-locking doctrine switching across all 3 factions + invalid rejection
	for fac in ["bastion", "helix", "frontier"]:
		var docs: Array = hub_cls.DOCTRINES.get(fac, [])
		_check(docs.size() == 2, "%s must define 2 exclusive doctrines" % fac)
		_check(
			state.choose_doctrine(fac, str(docs[0]), hub_path),
			"choose_doctrine[0] failed for %s" % fac
		)
		var r0 = hub_cls.new()
		_check(r0.read_state(hub_path), "Reload failed after choose_doctrine[0] for %s" % fac)
		_check(
			str(r0.doctrines.get(fac, "")) == str(docs[0]),
			"Doctrine[0] did not persist for %s" % fac
		)
		# Switch freely to second doctrine (non-locking) and back
		_check(
			state.choose_doctrine(fac, str(docs[1]), hub_path),
			"Non-locking doctrine switch[1] failed for %s" % fac
		)
		var r1 = hub_cls.new()
		_check(
			r1.read_state(hub_path) and str(r1.doctrines.get(fac, "")) == str(docs[1]),
			"Non-locking doctrine[1] did not persist for %s" % fac
		)
		_check(
			state.choose_doctrine(fac, str(docs[0]), hub_path),
			"Switching back to doctrine[0] failed for %s" % fac
		)
	_check(
		not state.choose_doctrine("bastion", "nonexistent_doctrine", hub_path),
		"Invalid doctrine id must be rejected"
	)
	_check(
		not state.choose_doctrine("unknown_faction", "fortress_doctrine", hub_path),
		"Unknown faction doctrine must be rejected"
	)

	# 4. record_mission_rewards() & record_black_box() idempotency (no duplicate TP)
	_check(
		not state.record_mission_rewards("supply_line", false, true, hub_path),
		"Defeat must not grant mission rewards"
	)
	_check(
		not state.record_mission_rewards("", true, true, hub_path),
		"Empty mission_id must be rejected by record_mission_rewards"
	)
	_check(state.points_available() == 0, "TP must remain 0 after rejected mission rewards")
	_check(
		state.record_mission_rewards("supply_line", true, true, hub_path),
		"First mission victory + bonus reward failed"
	)
	_check(
		state.tech_points == 150 and state.points_available() == 150,
		"Mission + bonus must award 150 TP, got %d" % state.tech_points
	)
	# Duplicate call must be idempotent with zero extra TP
	_check(
		state.record_mission_rewards("supply_line", true, true, hub_path),
		"Duplicate record_mission_rewards should return true (idempotent)"
	)
	_check(
		state.tech_points == 150 and state.rewarded_missions == ["supply_line"],
		"Duplicate mission reward must not grant duplicate TP"
	)
	_check(
		not state.record_black_box("", hub_path),
		"Empty mission_id must be rejected by record_black_box"
	)
	_check(
		state.record_black_box("supply_line", hub_path),
		"First black box collection should succeed"
	)
	_check(
		state.tech_points == 175 and "supply_line" in state.black_boxes,
		"Black box must award +25 TP (expected 175, got %d)" % state.tech_points
	)
	_check(
		state.record_black_box("supply_line", hub_path),
		"Duplicate record_black_box should return true (idempotent)"
	)
	_check(
		state.tech_points == 175 and state.black_boxes.size() == 1,
		"Duplicate black box must not grant duplicate TP"
	)

	# 5. 0-TP rejection & all 18 A/B FACTION_MUTATIONS unlock/equip persistence
	var zero_state = hub_cls.new()
	var zero_path := prog_path + ".zero.hub"
	DirAccess.remove_absolute(zero_path)
	_check(zero_state.read_state(zero_path), "Zero-TP state init failed")
	_check(
		not zero_state.unlock_mutation("bastion", "Infantry", zero_path),
		"unlock_mutation must fail at 0 TP"
	)
	_check(
		not zero_state.equip_mutation("bastion", "Infantry", "A", zero_path),
		"equip_mutation must fail when slot is not unlocked"
	)
	DirAccess.remove_absolute(zero_path)

	# Award sufficient TP via distinct mission rewards to test all 18 slots (total cost <= 1200)
	var all_ops: Array = catalog_cls.operations().keys()
	var slot_count := 0
	for fac in ["bastion", "helix", "frontier"]:
		slot_count += hub_cls.FACTION_MUTATIONS.get(fac, {}).size()
	_check(slot_count == 18, "Expected 18 FACTION_MUTATIONS slots (6 per faction), got %d" % slot_count)
	for op_id in all_ops:
		if op_id != "supply_line":
			state.record_mission_rewards(str(op_id), true, false, hub_path)
	_check(
		state.tech_points >= 1200,
		"Expected sufficient TP (>= 1200) across missions, got %d" % state.tech_points
	)

	for fac in ["bastion", "helix", "frontier"]:
		var slots: Dictionary = hub_cls.FACTION_MUTATIONS.get(fac, {})
		for slot in slots:
			var spec: Dictionary = slots[slot]
			_check(spec.has("A") and spec.has("B"), "%s:%s must define A and B branches" % [fac, slot])
			_check(
				not state.equip_mutation(fac, slot, "A", hub_path),
				"Equipping locked %s:%s must fail" % [fac, slot]
			)
			var tp_before: int = state.tech_points
			var cost: int = int(spec.get("cost", 50))
			_check(
				state.unlock_mutation(fac, slot, hub_path),
				"unlock_mutation failed for %s:%s" % [fac, slot]
			)
			_check(
				state.tech_points == tp_before - cost,
				"unlock_mutation(%s:%s) TP mismatch: expected %d got %d"
				% [fac, slot, tp_before - cost, state.tech_points]
			)
			# Re-unlocking is idempotent with 0 cost
			_check(
				state.unlock_mutation(fac, slot, hub_path) and state.tech_points == tp_before - cost,
				"Re-unlocking %s:%s charged duplicate TP" % [fac, slot]
			)
			_check(
				state.equip_mutation(fac, slot, "A", hub_path),
				"equip_mutation A failed for %s:%s" % [fac, slot]
			)
			var ra = hub_cls.new()
			_check(
				ra.read_state(hub_path) and str(ra.equipped_mutations.get(fac, {}).get(slot, "")) == "A",
				"Equipped branch A did not persist for %s:%s" % [fac, slot]
			)
			# Switch non-lockingly to B and verify persistence
			_check(
				state.equip_mutation(fac, slot, "B", hub_path),
				"equip_mutation B failed for %s:%s" % [fac, slot]
			)
			var rb = hub_cls.new()
			_check(
				rb.read_state(hub_path) and str(rb.equipped_mutations.get(fac, {}).get(slot, "")) == "B",
				"Equipped branch B did not persist for %s:%s" % [fac, slot]
			)
			_check(
				not state.equip_mutation(fac, slot, "C", hub_path),
				"Invalid branch 'C' must be rejected for %s:%s" % [fac, slot]
			)

	# 6. Moral choices persistence & invalid choice rejection
	_check(
		not state.record_moral_choice("", "A", hub_path),
		"Empty moral choice key must be rejected"
	)
	_check(
		not state.record_moral_choice("cinder_ford_civilians", "C", hub_path),
		"Invalid moral choice branch 'C' must be rejected"
	)
	_check(
		state.record_moral_choice("cinder_ford_civilians", "A", hub_path)
		and state.record_moral_choice("frontier_prisoners", "B", hub_path)
		and state.record_moral_choice("helix_arden_or_city", "A", hub_path),
		"Recording all 3 causal moral choices failed"
	)
	var rm = hub_cls.new()
	_check(rm.read_state(hub_path), "Reload failed after recording moral choices")
	_check(
		rm.moral_choices.get("cinder_ford_civilians") == "A"
		and rm.moral_choices.get("frontier_prisoners") == "B"
		and rm.moral_choices.get("helix_arden_or_city") == "A",
		"Moral choices did not persist cleanly: " + str(rm.moral_choices)
	)

	# 7. Live match apply_to_campaign() verification (doctrine + Infantry B mutation)
	var settings = load("res://source/data-model/MatchSettings.gd").new()
	settings.skirmish = true
	settings.advanced_start = true
	settings.map_path = "res://source/match/maps/battlefields/DesertFrontierMap.tscn"
	var constants = root.get_node("Constants")
	for idx in 2:
		var ps = load("res://source/data-model/PlayerSettings.gd").new()
		ps.controller = constants.PlayerType.HUMAN if idx == 0 else constants.PlayerType.SIMPLE_CLAIRVOYANT_AI
		ps.faction = "bastion" if idx == 0 else "helix"
		ps.difficulty = 1
		ps.color = constants.Player.COLORS[idx]
		settings.players.append(ps)
	game = load("res://source/match/Skirmish.tscn").instantiate()
	game.settings = settings
	game.map = load(settings.map_path).instantiate()
	game.progress_path = prog_path
	game.hub_state_path = hub_path
	root.add_child(game)
	current_scene = game
	game.get_node("IsometricCamera3D").set_physics_process(false)
	await _frames(10)
	var human = game._get_human_player()
	var inf_before: Node = null
	for u in human.live_units():
		if u.type == "Infantry":
			inf_before = u
			break
	_check(inf_before != null, "Expected starting Bastion Infantry in Skirmish")
	var base_dmg: float = float(inf_before.attack_damage) if inf_before != null else 0.0
	state.apply_to_campaign(game)
	_check(
		"fortress_doctrine" in human.technology.completed,
		"Equipped Bastion doctrine did not apply to match player"
	)
	if inf_before != null:
		_check(
			inf_before.get_meta("hub_mutation_applied", "") == "B"
			and is_equal_approx(float(inf_before.attack_damage), base_dmg * 1.25),
			"Equipped Bastion Infantry B mutation (+25% damage) did not apply"
		)

	game.queue_free()
	await _frames(5)
	DirAccess.remove_absolute(prog_path)
	DirAccess.remove_absolute(hub_path)

	for message in errors:
		push_error(message)
	print("Campaign progression and upgrades: %d failures" % errors.size())
	await root.get_node("Globals").quit_game(0 if errors.is_empty() else 1)
