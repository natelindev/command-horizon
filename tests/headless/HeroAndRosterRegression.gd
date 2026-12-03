# gdlint: disable=duplicated-load
extends SceneTree

var _errors: Array[String] = []


func _initialize():
	create_timer(240).timeout.connect(
		func():
			push_error("HeroAndRosterRegression timed out")
			quit(1)
	)
	_run.call_deferred()


func _check(cond: bool, msg: String) -> bool:
	if not cond:
		_errors.append(msg)
	return cond


func _frames(count: int):
	for _i in count:
		await physics_frame


func _find(player: Node, role: String) -> Node:
	for c in player.get_children():
		if "type" in c and c.type == role and not c.is_queued_for_deletion():
			return c
	return null


func _spawn(game: Node, player: Node, role: String, x: float, z: float) -> Node:
	var factions = load("res://source/match/FactionCatalog.gd")
	var sc: PackedScene = load(factions.scene_path(player.faction, role))
	var u: Node = sc.instantiate()
	game._setup_and_spawn_unit(u, Transform3D(Basis(), Vector3(x, 0, z)), player, false)
	await _frames(3)
	return u


func _boot_skirmish(faction := "bastion", opponent := "helix") -> Dictionary:
	var constants = root.get_node("Constants")
	var settings = load("res://source/data-model/MatchSettings.gd").new()
	settings.skirmish = true
	settings.advanced_start = true
	settings.map_path = "res://source/match/maps/PlainAndSimple.tscn"
	for i in 2:
		var ps = load("res://source/data-model/PlayerSettings.gd").new()
		ps.controller = constants.PlayerType.HUMAN if i == 0 else constants.PlayerType.SIMPLE_CLAIRVOYANT_AI
		ps.faction = faction if i == 0 else opponent
		ps.color = Color.GOLD if i == 0 else Color.RED
		settings.players.append(ps)
	var game = load("res://source/match/Skirmish.tscn").instantiate()
	game.settings = settings
	game.map = load(settings.map_path).instantiate()
	root.add_child(game)
	current_scene = game
	await _frames(30)
	var human = game._get_human_player()
	var enemy = get_nodes_in_group("players").filter(func(p): return p != human)[0]
	enemy.set_process(false)
	return {"game": game, "human": human, "enemy": enemy}


func _teardown(game: Node):
	paused = false
	if current_scene == game:
		current_scene = null
	if is_instance_valid(game):
		game.queue_free()
	for _i in 10:
		if not is_instance_valid(game):
			break
		await process_frame
	await _frames(2)


func _run():
	root.get_node("SaveManager").autosaves_enabled = false
	_test_veterancy_table()
	_test_skyhook_glb_weathering()
	await _test_heroes_and_beacon()
	await _test_battlerig_convoy_detection_skyhook()
	await _test_veterancy_live_and_ace_perks()

	for msg in _errors:
		push_error(msg)
	print("HeroAndRosterRegression: %d failures" % _errors.size())
	await root.get_node("Globals").quit_game(0 if _errors.is_empty() else 1)


func _test_veterancy_table():
	var vet = load("res://source/match/combat/Veterancy.gd")
	_check(is_equal_approx(float(vet.MAX_EXPERIENCE), 550.0), "MAX_EXPERIENCE must be 550.0")
	_check(vet.rank_for(100.0) == 1 and vet.rank_for(280.0) == 2 and vet.rank_for(550.0) == 3, "Rank thresholds 100/280/550")
	var expected_reload := [1.0, 0.92, 0.86, 0.80]
	var expected_speed := [1.0, 1.05, 1.08, 1.08]
	var expected_hp := [1.0, 1.0, 1.15, 1.25]
	for r in 4:
		_check(is_equal_approx(vet.reload_factor(r), expected_reload[r]), "Reload factor rank %d" % r)
		_check(is_equal_approx(vet.speed_factor(r), expected_speed[r]), "Speed factor rank %d" % r)
		_check(is_equal_approx(vet.hp_factor(r), expected_hp[r]), "HP factor rank %d" % r)
	_check(vet.ACE_PERKS.get("bastion") == "frontal_ricochet", "Bastion Ace perk")
	_check(vet.ACE_PERKS.get("helix") == "phase_deflection", "Helix Ace perk")
	_check(vet.ACE_PERKS.get("frontier") == "shredder_rounds", "Frontier Ace perk")


func _test_skyhook_glb_weathering():
	var glb_paths := [
		"res://assets/models/bastion/air-v1/SkyhookDropship.glb",
		"res://assets/models/helix/v1/SkyhookDropship.glb",
		"res://assets/models/frontier/v1/SkyhookDropship.glb",
	]
	for path in glb_paths:
		_check(ResourceLoader.exists(path), "Missing Skyhook GLB: " + path)
		if not ResourceLoader.exists(path):
			continue
		var inst = load(path).instantiate()
		var darkest := 1.0
		var mesh_count := 0
		for mesh in inst.find_children("*", "MeshInstance3D", true, false):
			if mesh.mesh == null:
				continue
			mesh_count += 1
			for s in mesh.mesh.get_surface_count():
				var colors = mesh.mesh.surface_get_arrays(s)[Mesh.ARRAY_COLOR]
				_check(colors is PackedColorArray and colors.size() > 0, path + " missing ARRAY_COLOR")
				if colors is PackedColorArray:
					for c in colors:
						darkest = minf(darkest, c.r)
						_check(c.r >= 0.34 and c.r <= 1.0, path + " COLOR_0 out of bounds")
		_check(mesh_count >= 1 and darkest < 0.9, path + " must bake cavity occlusion < 0.9")
		inst.free()


func _test_heroes_and_beacon():
	var factions = load("res://source/match/FactionCatalog.gd")

	# 1. Bastion Marshal Aegis
	var ctx_b = await _boot_skirmish("bastion", "helix")
	var aegis = await _spawn(ctx_b.game, ctx_b.human, "Hero", 20, 20)
	var aegis_ids: Array = aegis.ability_definitions().map(func(d): return d.id)
	_check(int(aegis.hp_max) == 160, "Marshal Aegis HP must be 160")
	_check("advance_order" in aegis_ids and "concussion_grenade" in aegis_ids, "Aegis [Q]/[E] IDs")
	var ally_inf = await _spawn(ctx_b.game, ctx_b.human, "Infantry", 22, 20)
	_check(aegis.get_script().aegis_aura_active(ally_inf), "Aegis passive aura must cover ally within 9m")
	_check(aegis.abilities.trigger("advance_order"), "Aegis [Q] advance_order must trigger")
	_check(aegis.get_script().has_advance_order(ally_inf), "advance_order must buff nearby ally")
	var en_tk = _find(ctx_b.enemy, "Tank")
	en_tk.global_position = Vector3(26, 0, 20)
	var en_total0: float = en_tk.hp + en_tk.shields
	_check(aegis.abilities.trigger("concussion_grenade", en_tk.global_position, en_tk), "Aegis [E] concussion_grenade")
	await _frames(3)
	_check((en_tk.hp + en_tk.shields) < en_total0, "concussion_grenade must deal AP damage")
	_check(en_tk._stun_left > 0.0, "concussion_grenade must stun enemy vehicle for 1.8s")

	# Hero beacon 45s half-cost 24M/12R & 50% XP inheritance + 1-hero limit
	ctx_b.human.resource_a = 500
	ctx_b.human.resource_b = 500
	var lab = _find(ctx_b.human, "CommandLab")
	_check(factions.hero_reserved(ctx_b.human), "hero_reserved true while Hero alive")
	_check(lab.production_queue.produce(load(factions.scene_path("bastion", "Hero"))) == null, "Second Hero blocked")
	aegis.experience = 200.0
	aegis.receive_damage(en_tk, 999.0)
	await _frames(5)
	_check(not ctx_b.game.hero_beacons.is_empty(), "Hero death must spawn 45s beacon")
	_check(factions.production_cost(ctx_b.human, "Hero").resource_a == 24, "Beacon recall must cost 24M")
	_check(factions.production_cost(ctx_b.human, "Hero").resource_b == 12, "Beacon recall must cost 12R")
	var job = lab.production_queue.produce(load(factions.scene_path("bastion", "Hero")))
	_check(job != null, "Recalling Hero from CommandLab failed")
	if job != null:
		job.time_left = 0.05
	await _frames(10)
	var recalled = _find(ctx_b.human, "Hero")
	_check(recalled != null and is_equal_approx(recalled.experience, 100.0), "Recalled Hero must inherit 50% XP")
	ctx_b.game.hero_beacons.clear()
	_check(factions.production_cost(ctx_b.human, "Hero").resource_a == 48, "Expired beacon restores 48M")
	await _teardown(ctx_b.game)

	# 2. Helix Spectre Nyx
	var ctx_h = await _boot_skirmish("helix", "bastion")
	var nyx = await _spawn(ctx_h.game, ctx_h.human, "Hero", 20, 20)
	var nyx_ids: Array = nyx.ability_definitions().map(func(d): return d.id)
	_check(int(nyx.hp_max) == 75 and int(nyx.shields_max) == 95, "Spectre Nyx 75 HP + 95 Shields")
	_check("harmonic_pylon" in nyx_ids and "phase_rift_strike" in nyx_ids, "Nyx [Q]/[E] IDs")
	var cloak = nyx.get_node_or_null("OpticalCloak")
	_check(cloak != null, "Nyx must have OpticalCloak")
	if cloak != null:
		cloak.concealed = true
		nyx.receive_damage(_find(ctx_h.enemy, "Tank"), 10.0)
		_check(not cloak.concealed and cloak.idle_left >= 2.9, "Damage resets Nyx 3s cloak")
	_check(nyx.abilities.trigger("harmonic_pylon", nyx.global_position), "Nyx [Q] harmonic_pylon")
	var sk = _find(ctx_h.human, "Tank")
	sk.global_position = Vector3(22, 0, 20)
	sk.shields = 10.0
	await _frames(30)
	_check(sk.shields > 10.0, "harmonic_pylon must heal shields in range")
	await _teardown(ctx_h.game)

	# 3. Frontier Pathfinder Rook
	var ctx_f = await _boot_skirmish("frontier", "bastion")
	var rook = await _spawn(ctx_f.game, ctx_f.human, "Hero", 20, 20)
	var rook_ids: Array = rook.ability_definitions().map(func(d): return d.id)
	_check(int(rook.hp_max) == 155, "Pathfinder Rook HP must be 155")
	_check("mag_breach_charge" in rook_ids and "wasteland_smoke" in rook_ids, "Rook [Q]/[E] IDs")
	var m0: int = ctx_f.human.resource_a
	var r0: int = ctx_f.human.resource_b
	var ally_tk = _find(ctx_f.human, "Tank")
	var enemy_tk = _find(ctx_f.enemy, "Tank")
	enemy_tk.global_position = Vector3(24, 0, 20)
	enemy_tk.receive_damage(rook, 9999.0)
	await _frames(3)
	_check(ctx_f.human.resource_a == m0 + 3 and ctx_f.human.resource_b == r0 + 2, "Rook bounty +3M/+2R on enemy vehicle")
	var m1: int = ctx_f.human.resource_a
	ally_tk.receive_damage(enemy_tk, 9999.0)
	await _frames(3)
	_check(ctx_f.human.resource_a == m1, "Rook bounty must ignore friendly kills")
	_check(rook.abilities.trigger("wasteland_smoke", rook.global_position), "Rook [E] wasteland_smoke")
	await _teardown(ctx_f.game)


func _test_battlerig_convoy_detection_skyhook():
	# Frontier BattleRig mortar mode + Convoy HQ [Q] + Frontier detection & Target Flare
	var ctx_f = await _boot_skirmish("frontier", "helix")
	var rig = await _spawn(ctx_f.game, ctx_f.human, "AdvancedTank", 20, 20)
	var gm = rig.get_node("GarrisonMount")
	for i in 4:
		_check(gm.enter(await _spawn(ctx_f.game, ctx_f.human, "Infantry", 20.0 + i * 0.25, 21.5)), "Rig garrison %d" % i)
	_check(rig.abilities.trigger("mortar_mode"), "BattleRig mortar_mode trigger")
	await _frames(45)
	_check(is_equal_approx(rig.attack_range, 17.5) and gm.occupants.size() == 4, "BattleRig mortar 17.5m + 4 garrisoned safe")
	var p0: Vector3 = rig.global_position
	rig.manual_orders.submit(load("res://source/match/orders/ManualOrders.gd").point_order("move", Vector3(28, 0, 20)))
	await _frames(10)
	_check(rig.global_position.distance_to(p0) < 0.2, "Mortar BattleRig packs before moving")
	await _frames(95)
	_check(rig.global_position.distance_to(p0) > 0.5, "BattleRig moves after 1.5s pack")

	# Convoy HQ [Q] wasteland_mobilization
	var hq = _find(ctx_f.human, "CommandCenter")
	ctx_f.human.logistics = 2.0
	_check(not hq.abilities.trigger("wasteland_mobilization"), "Convoy [Q] blocked at low logistics")
	ctx_f.human.logistics = 20.0
	_check(hq.abilities.trigger("wasteland_mobilization"), "Convoy [Q] triggers with >=15 logistics")
	_check(ctx_f.human.logistics <= 5.0, "Convoy [Q] spends 15 logistics")

	# Frontier Marksman target_flare + 3-faction stealth/mine detection + AirContracts
	var sn = await _spawn(ctx_f.game, ctx_f.human, "SniperInfantry", 25, 20)
	var nyx = await _spawn(ctx_f.game, ctx_f.enemy, "Hero", 34, 20)
	nyx.get_node("OpticalCloak").concealed = true
	var rules = load("res://source/match/combat/CombatRules.gd")
	_check(sn.abilities.trigger("target_flare", nyx.global_position, nyx), "Frontier Marksman [Q] target_flare")
	_check(nyx.get_node("OpticalCloak").detected_by_player(ctx_f.human, ctx_f.game.battlefield), "target_flare reveals cloaked unit")
	_check(ctx_f.game.battlefield.is_observed(ctx_f.human, nyx), "Battlefield.is_observed true under target_flare")
	_check(is_equal_approx(rules.target_flare_damage_factor(nyx), 1.2), "target_flare grants +20% damage taken")
	var contracts = load("res://source/match/economy/FrontierAirContracts.gd").get_for(ctx_f.human)
	_check("SkyhookDropship" in contracts.ROLES and "Helicopter" in contracts.ROLES, "FrontierAirContracts allows SkyhookDropship")
	ctx_f.human.resource_a = 200
	ctx_f.human.resource_b = 200
	var hired_ship = contracts.hire("SkyhookDropship")
	await _frames(5)
	_check(is_instance_valid(hired_ship) and hired_ship.hp > 0.0, "FrontierAirContracts hires live SkyhookDropship")
	_check(ResourceLoader.exists(load("res://source/match/FactionCatalog.gd").scene_path("frontier", "SkyhookDropship")), "Frontier SkyhookDropship scene resolves")
	await _teardown(ctx_f.game)

	# Bastion BulwarkWalker 8m + HQ [W] pulse_radar + Sniper [Q] + SkyhookDropship
	var ctx_b = await _boot_skirmish("bastion", "helix")
	var _walker = await _spawn(ctx_b.game, ctx_b.human, "CombatRobot", 20, 20)
	var e_nyx = await _spawn(ctx_b.game, ctx_b.enemy, "Hero", 25, 20)
	await _frames(3)
	var e_cloak: Node = e_nyx.get_node_or_null("OpticalCloak")
	_check(e_cloak != null, "Helix Hero must have OpticalCloak")
	if e_cloak != null:
		e_cloak.concealed = true
	_check(ctx_b.game.battlefield.is_observed(ctx_b.human, e_nyx), "Bastion BulwarkWalker detects stealth within 8m")
	var b_hq = _find(ctx_b.human, "CommandCenter")
	ctx_b.human.logistics = 15.0
	_check(b_hq.abilities.trigger("pulse_radar", Vector3(36, 0, 20)), "Bastion HQ [W] pulse_radar")
	e_nyx.global_position = Vector3(36, 0, 20)
	if e_cloak != null:
		e_cloak.concealed = true
		_check(e_cloak.detected_by_player(ctx_b.human, ctx_b.game.battlefield), "pulse_radar reveals cloaked enemy at 16m")
	var b_sn = await _spawn(ctx_b.game, ctx_b.human, "SniperInfantry", 20, 24)
	_check(b_sn.abilities.get_ability("piercing_slug") != null, "Bastion Sniper has [Q] piercing_slug")

	# SkyhookDropship 8-slot load / reject >8 / unload / death cleanup
	var ship = await _spawn(ctx_b.game, ctx_b.human, "SkyhookDropship", 20, 20)
	var t1 = _find(ctx_b.human, "Tank")
	var inf = _find(ctx_b.human, "Infantry")
	_check(ship.load_cargo(t1) and ship.load_cargo(inf) and ship.used_slots() == 5, "Skyhook 4+1 = 5/8 slots")
	ship.unload_all(Vector3(24, 0, 24))
	_check(ship.used_slots() == 0 and inf.visible, "Skyhook unload_all restores passengers")
	var t2 = await _spawn(ctx_b.game, ctx_b.human, "Tank", 21, 20)
	_check(ship.load_cargo(t1) and ship.load_cargo(t2) and not ship.load_cargo(inf), "Skyhook rejects >8 slots")
	ship.receive_damage(_find(ctx_b.enemy, "Tank"), 9999.0)
	await _frames(5)
	_check(not is_instance_valid(t1) or not t1.has_meta("garrison_host"), "Destroyed Skyhook cleans passengers")
	await _teardown(ctx_b.game)

	# Verify Bastion CombatRobot 8m mine observation on enemy Frontier mine
	var ctx_bf = await _boot_skirmish("bastion", "frontier")
	var _bf_walker = await _spawn(ctx_bf.game, ctx_bf.human, "CombatRobot", 20, 20)
	var mine = ctx_bf.game.engineering._spawn_mine(
		ctx_bf.enemy, Vector3(24, 0, 20), ctx_bf.game.engineering._allocate_id("mine")
	)
	mine.deploy_left = 0.0
	mine.arm_left = 0.0
	_check(ctx_bf.game.engineering.observed_by(ctx_bf.human, mine), "FieldEngineering.observed_by detects mine near CombatRobot")
	await _teardown(ctx_bf.game)

	# Verify Frontier ScrapperRig (Worker) 12m mine observation (enemy Frontier mine)
	var ctx_ff = await _boot_skirmish("frontier", "frontier")
	var f_worker = _find(ctx_ff.human, "Worker")
	f_worker.global_position = Vector3(22, 0, 32)
	var f_mine = ctx_ff.game.engineering._spawn_mine(
		ctx_ff.enemy, Vector3(31, 0, 32), ctx_ff.game.engineering._allocate_id("mine")
	)
	f_mine.deploy_left = 0.0
	f_mine.arm_left = 0.0
	_check(ctx_ff.game.engineering.observed_by(ctx_ff.human, f_mine), "Frontier Worker detects mine at 9m (<12m)")
	await _teardown(ctx_ff.game)


func _test_veterancy_live_and_ace_perks():
	for fac in ["bastion", "helix", "frontier"]:
		var opp: String = "helix" if fac != "helix" else "bastion"
		var ctx = await _boot_skirmish(fac, opp)
		var tk = _find(ctx.human, "Tank")
		var en = _find(ctx.enemy, "Tank")
		var base_hp: float = tk.hp_max
		tk.experience = 280.0
		await _frames(2)
		_check(is_equal_approx(tk.hp_max, base_hp * 1.15), fac + " T2 +15% HP")
		tk.experience = 9999.0
		await _frames(2)
		_check(is_equal_approx(tk.experience, 550.0), fac + " XP caps at 550")
		_check(is_equal_approx(tk.hp_max, base_hp * 1.25), fac + " T3 +25% HP")
		tk.hp = tk.hp_max * 0.5
		tk.last_enemy_damage_time = ctx.game.simulation_time - 7.0
		var hp0: float = tk.hp
		await _frames(30)
		_check(tk.hp > hp0, fac + " T3 OOC regen after 6s")
		if fac == "helix":
			tk.shields = 10.0
			_find(ctx.enemy, "Infantry").receive_damage(tk, 999.0)
			await _frames(2)
			_check(tk.shields >= 10.0 + tk.shields_max * 0.24, "Helix Ace +25% shield on kill")
		elif fac == "frontier":
			en.receive_damage(tk, 10.0)
			_check(en.has_meta("armor_debuff"), "Frontier Ace applies shredder armor_debuff")
		elif fac == "bastion":
			en.global_position = tk.global_position + tk.global_basis.z * 8.0
			var h0: float = tk.hp
			tk.receive_damage(en, 20.0)
			_check(is_equal_approx(tk.hp, h0 - 20.0), "Bastion Ace ricochet ignores rear shots")
		await _teardown(ctx.game)
