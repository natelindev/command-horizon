extends RefCounted

## Meridian Conquest: 10 Battlefield Mutators & 30 Tactical Decrees.

const MUTATORS: Array[String] = [
	"ash_squall",
	"double_salvage",
	"hyper_refining",
	"volatile_munitions",
	"low_power_grid",
	"rapid_reinforcements",
	"iron_carapace",
	"orbital_interference",
	"frontier_bounty",
	"relay_surge",
]

const MUTATOR_DEFS: Dictionary = {
	"ash_squall": {
		"title": "Ash Squall",
		"description": "High-altitude ash reduces sensor range slightly while boosting flank speed.",
		"modifiers": {"vision_mult": 0.88, "speed_mult": 1.08},
	},
	"double_salvage": {
		"title": "Double Salvage",
		"description": "Destroyed vehicle wrecks yield double salvage materials.",
		"modifiers": {"salvage_mult": 2.0, "economy_mult": 1.10},
	},
	"hyper_refining": {
		"title": "Hyper Refining",
		"description": "Refineries smelt ore 35% faster across the theater.",
		"modifiers": {"refine_mult": 1.35, "economy_mult": 1.20},
	},
	"volatile_munitions": {
		"title": "Volatile Munitions",
		"description": "All combat ordnance deals +20% damage with -10% hull integrity.",
		"modifiers": {"damage_mult": 1.20, "hp_mult": 0.90},
	},
	"low_power_grid": {
		"title": "Low Power Grid",
		"description": "Power plants operate at reduced margin while capacitors recharge faster.",
		"modifiers": {"power_mult": 0.85, "cooldown_mult": 0.88},
	},
	"rapid_reinforcements": {
		"title": "Rapid Reinforcements",
		"description": "Production bays cycle 20% faster.",
		"modifiers": {"train_speed_mult": 1.20},
	},
	"iron_carapace": {
		"title": "Iron Carapace",
		"description": "All armored hulls gain +15% structural plating.",
		"modifiers": {"hp_mult": 1.15},
	},
	"orbital_interference": {
		"title": "Orbital Interference",
		"description": "Ionized skies lengthen tactical cooldowns by 25%.",
		"modifiers": {"cooldown_mult": 1.25},
	},
	"frontier_bounty": {
		"title": "Frontier Bounty",
		"description": "Eliminating hostile units awards +25% bonus salvage credits.",
		"modifiers": {"bounty_mult": 1.25, "economy_mult": 1.12},
	},
	"relay_surge": {
		"title": "Relay Surge",
		"description": "Capture relays lock in 30% faster and extend sensor pulse.",
		"modifiers": {"relay_speed_mult": 1.30, "vision_mult": 1.10},
	},
}

const DECREES: Array[String] = [
	"field_rations",
	"tungsten_sabots",
	"overclocked_capacitors",
	"salvage_drones",
	"reactive_plates",
	"rapid_conscription",
	"optic_calibrators",
	"forward_logistics",
	"emergency_shielding",
	"deep_vein_drills",
	"veteran_cadre",
	"scrap_armor",
	"precision_ballistics",
	"thermal_lances",
	"turbo_manifolds",
	"radar_uplink",
	"field_hospitals",
	"armored_convoys",
	"cryo_coolants",
	"high_explosive_shells",
	"automated_turrets",
	"auxiliary_reactors",
	"stealth_coating",
	"supply_caches",
	"siege_protocols",
	"flank_maneuvers",
	"emergency_repairs",
	"plasma_conduits",
	"air_superiority",
	"meridian_command",
]

const DECREE_DEFS: Dictionary = {
	"field_rations": {"title": "Field Rations", "stat": "hp_mult", "delta": 0.06},
	"tungsten_sabots": {"title": "Tungsten Sabots", "stat": "damage_mult", "delta": 0.08},
	"overclocked_capacitors": {"title": "Overclocked Capacitors", "stat": "cooldown_mult", "delta": -0.04},
	"salvage_drones": {"title": "Salvage Drones", "stat": "economy_mult", "delta": 0.08},
	"reactive_plates": {"title": "Reactive Plates", "stat": "hp_mult", "delta": 0.08},
	"rapid_conscription": {"title": "Rapid Conscription", "stat": "train_speed_mult", "delta": 0.08},
	"optic_calibrators": {"title": "Optic Calibrators", "stat": "range_bonus", "delta": 0.5},
	"forward_logistics": {"title": "Forward Logistics", "stat": "starting_a", "delta": 120.0},
	"emergency_shielding": {"title": "Emergency Shielding", "stat": "shields_bonus", "delta": 15.0},
	"deep_vein_drills": {"title": "Deep Vein Drills", "stat": "economy_mult", "delta": 0.10},
	"veteran_cadre": {"title": "Veteran Cadre", "stat": "damage_mult", "delta": 0.06},
	"scrap_armor": {"title": "Scrap Armor", "stat": "hp_mult", "delta": 0.07},
	"precision_ballistics": {"title": "Precision Ballistics", "stat": "damage_mult", "delta": 0.07},
	"thermal_lances": {"title": "Thermal Lances", "stat": "damage_mult", "delta": 0.09},
	"turbo_manifolds": {"title": "Turbo Manifolds", "stat": "speed_mult", "delta": 0.05},
	"radar_uplink": {"title": "Radar Uplink", "stat": "vision_mult", "delta": 0.08},
	"field_hospitals": {"title": "Field Hospitals", "stat": "hp_mult", "delta": 0.05},
	"armored_convoys": {"title": "Armored Convoys", "stat": "starting_a", "delta": 100.0},
	"cryo_coolants": {"title": "Cryo Coolants", "stat": "cooldown_mult", "delta": -0.05},
	"high_explosive_shells": {"title": "High Explosive Shells", "stat": "damage_mult", "delta": 0.08},
	"automated_turrets": {"title": "Automated Turrets", "stat": "hp_mult", "delta": 0.06},
	"auxiliary_reactors": {"title": "Auxiliary Reactors", "stat": "starting_b", "delta": 60.0},
	"stealth_coating": {"title": "Stealth Coating", "stat": "speed_mult", "delta": 0.04},
	"supply_caches": {"title": "Supply Caches", "stat": "starting_a", "delta": 150.0},
	"siege_protocols": {"title": "Siege Protocols", "stat": "range_bonus", "delta": 0.4},
	"flank_maneuvers": {"title": "Flank Maneuvers", "stat": "speed_mult", "delta": 0.06},
	"emergency_repairs": {"title": "Emergency Repairs", "stat": "hp_mult", "delta": 0.05},
	"plasma_conduits": {"title": "Plasma Conduits", "stat": "shields_bonus", "delta": 12.0},
	"air_superiority": {"title": "Air Superiority", "stat": "speed_mult", "delta": 0.05},
	"meridian_command": {"title": "Meridian Command", "stat": "damage_mult", "delta": 0.10},
}


static func is_valid_mutator(mutator_id: Variant) -> bool:
	return mutator_id is String and mutator_id in MUTATORS


static func is_valid_decree(decree_id: Variant) -> bool:
	return decree_id is String and decree_id in DECREES


const MODIFIER_CLAMPS: Dictionary = {
	"hp_mult": Vector2(0.5, 2.5),
	"damage_mult": Vector2(0.5, 4.0),
	"speed_mult": Vector2(0.5, 2.5),
	"cooldown_mult": Vector2(0.4, 2.0),
	"economy_mult": Vector2(0.5, 4.0),
	"vision_mult": Vector2(0.5, 2.5),
	"train_speed_mult": Vector2(0.5, 3.0),
	"salvage_mult": Vector2(0.5, 4.0),
	"refine_mult": Vector2(0.5, 4.0),
	"power_mult": Vector2(0.5, 2.0),
	"bounty_mult": Vector2(0.5, 4.0),
	"relay_speed_mult": Vector2(0.5, 3.0),
	"range_bonus": Vector2(0.0, 6.0),
	"shields_bonus": Vector2(0.0, 100.0),
	"starting_a": Vector2(0.0, 2000.0),
	"starting_b": Vector2(0.0, 2000.0),
}


static func clamp_modifier(key: String, val: float) -> float:
	var f: float = _safe_float(val, 0.0 if key in ["range_bonus", "shields_bonus", "starting_a", "starting_b"] else 1.0)
	var bounds: Vector2 = MODIFIER_CLAMPS.get(key, Vector2(0.25, 4.0))
	return clampf(f, bounds.x, bounds.y)


static func apply(state, mutator_id: String) -> bool:
	if state == null or not is_valid_mutator(mutator_id):
		return false
	if "active_mutators" in state and mutator_id not in state.active_mutators:
		state.active_mutators.append(mutator_id)
	if state.has_method("_recompute_modifiers"):
		state._recompute_modifiers()
	elif "modifiers" in state and state.modifiers is Dictionary:
		var def: Dictionary = MUTATOR_DEFS.get(mutator_id, {})
		var mods: Dictionary = def.get("modifiers", {})
		for k in mods:
			var cur: float = _safe_float(state.modifiers.get(k, 1.0), 1.0)
			var mult: float = _safe_float(mods[k], 1.0)
			state.modifiers[k] = clamp_modifier(str(k), cur * mult)
	return true


static func _safe_float(val: Variant, fallback: float) -> float:
	var f: float = float(val)
	return f if is_finite(f) else fallback


static func compute_decree_totals(decrees: Array, base_modifiers: Dictionary = {}) -> Dictionary:
	var out: Dictionary = {
		"hp_mult": clamp_modifier("hp_mult", _safe_float(base_modifiers.get("hp_mult", 1.0), 1.0)),
		"damage_mult": clamp_modifier("damage_mult", _safe_float(base_modifiers.get("damage_mult", 1.0), 1.0)),
		"speed_mult": clamp_modifier("speed_mult", _safe_float(base_modifiers.get("speed_mult", 1.0), 1.0)),
		"cooldown_mult": clamp_modifier("cooldown_mult", _safe_float(base_modifiers.get("cooldown_mult", 1.0), 1.0)),
		"economy_mult": clamp_modifier("economy_mult", _safe_float(base_modifiers.get("economy_mult", 1.0), 1.0)),
		"vision_mult": clamp_modifier("vision_mult", _safe_float(base_modifiers.get("vision_mult", 1.0), 1.0)),
		"train_speed_mult": clamp_modifier("train_speed_mult", _safe_float(base_modifiers.get("train_speed_mult", 1.0), 1.0)),
		"salvage_mult": clamp_modifier("salvage_mult", _safe_float(base_modifiers.get("salvage_mult", 1.0), 1.0)),
		"refine_mult": clamp_modifier("refine_mult", _safe_float(base_modifiers.get("refine_mult", 1.0), 1.0)),
		"power_mult": clamp_modifier("power_mult", _safe_float(base_modifiers.get("power_mult", 1.0), 1.0)),
		"bounty_mult": clamp_modifier("bounty_mult", _safe_float(base_modifiers.get("bounty_mult", 1.0), 1.0)),
		"relay_speed_mult": clamp_modifier("relay_speed_mult", _safe_float(base_modifiers.get("relay_speed_mult", 1.0), 1.0)),
		"range_bonus": clamp_modifier("range_bonus", _safe_float(base_modifiers.get("range_bonus", 0.0), 0.0)),
		"shields_bonus": clamp_modifier("shields_bonus", _safe_float(base_modifiers.get("shields_bonus", 0.0), 0.0)),
		"starting_a": clamp_modifier("starting_a", _safe_float(base_modifiers.get("starting_a", 0.0), 0.0)),
		"starting_b": clamp_modifier("starting_b", _safe_float(base_modifiers.get("starting_b", 0.0), 0.0)),
	}
	for d in decrees:
		if not is_valid_decree(d):
			continue
		var spec: Dictionary = DECREE_DEFS.get(d, {})
		var st: String = str(spec.get("stat", ""))
		var delta: float = float(spec.get("delta", 0.0))
		if not is_finite(delta) or not out.has(st):
			continue
		out[st] = clamp_modifier(st, float(out[st]) + delta)
	return out


class ConquestMatchRuntime:
	extends Node
	var game = null
	var human = null
	var totals: Dictionary = {}
	var decrees: Array = []
	var mutators: Array = []
	var enemy_scale: float = 1.0
	var _econ_accum: float = 0.0
	var _repair_accum: float = 0.0
	var _flare_timer: float = 0.0
	var _flare_active: bool = false
	var _detonating: bool = false
	var _turrets_spawned: int = 0

	func _ready() -> void:
		name = "ConquestRuntime"
		var signals = get_node_or_null("/root/MatchSignals")
		if signals != null:
			if not signals.unit_spawned.is_connected(_on_unit_spawned):
				signals.unit_spawned.connect(_on_unit_spawned)
			if not signals.unit_destroyed.is_connected(_on_unit_destroyed):
				signals.unit_destroyed.connect(_on_unit_destroyed)

	func _exit_tree() -> void:
		var signals = get_node_or_null("/root/MatchSignals")
		if signals != null:
			if signals.unit_spawned.is_connected(_on_unit_spawned):
				signals.unit_spawned.disconnect(_on_unit_spawned)
			if signals.unit_destroyed.is_connected(_on_unit_destroyed):
				signals.unit_destroyed.disconnect(_on_unit_destroyed)

	func _on_unit_spawned(unit) -> void:
		if not is_instance_valid(unit) or unit.is_queued_for_deletion() or game == null:
			return
		var mod = load("res://source/conquest/ConquestMutators.gd")
		if "player" in unit and unit.player == human:
			mod._apply_unit_totals(unit, totals, decrees)
			if _flare_active and "sight_range" in unit and unit.sight_range != null and float(unit.sight_range) > 0.0:
				unit.sight_range = maxf(2.0, float(unit.get_meta("conquest_base_sight", float(unit.sight_range))) * 0.85)
			if "type" in unit and unit.type in ["ForwardRefinery", "PhaseCondenser", "CrackRig"]:
				_maybe_spawn_auto_turret(unit)
		elif "player" in unit and unit.player != null and unit.player != human:
			mod._apply_enemy_scale(unit, enemy_scale)

	func _on_unit_destroyed(victim, killer) -> void:
		if not is_instance_valid(victim) or not is_instance_valid(human) or not is_instance_valid(game):
			return
		if game.get("restoring") or game.get("finished"):
			return
		var is_enemy_victim: bool = "player" in victim and victim.player != null and victim.player != human
		var is_human_victim: bool = "player" in victim and victim.player == human
		var is_human_kill: bool = (
			is_instance_valid(killer) and "player" in killer and killer.player == human
		)
		if is_enemy_victim and is_human_kill:
			var bounty_mult: float = clampf(float(totals.get("bounty_mult", 1.0)), 0.5, 4.0)
			if "frontier_bounty" in mutators or bounty_mult > 1.0:
				var bonus_a: int = maxi(0, roundi(6.0 * maxf(0.0, bounty_mult - 1.0) + 4.0))
				human.resource_a = maxi(0, int(human.resource_a) + bonus_a)
			var salvage_mult: float = clampf(float(totals.get("salvage_mult", 1.0)), 0.5, 4.0)
			if salvage_mult > 1.0 or "salvage_drones" in decrees or "double_salvage" in mutators:
				var salv_gain: int = maxi(0, roundi(5.0 * maxf(1.0, salvage_mult)))
				human.resource_a = maxi(0, int(human.resource_a) + salv_gain)
			# Kill cooldown reduction (overclocked_capacitors / cryo_coolants)
			if ("overclocked_capacitors" in decrees or "cryo_coolants" in decrees) and "abilities" in killer and killer.abilities != null and "abilities" in killer.abilities:
				for ab in killer.abilities.abilities:
					if ab != null and "cooldown_left" in ab and float(ab.cooldown_left) > 0.0:
						ab.cooldown_left = maxf(0.0, float(ab.cooldown_left) - 1.5)
		# Explosive wrecks on volatile_munitions / high_explosive_shells
		if (
			not _detonating
			and ("volatile_munitions" in mutators or "high_explosive_shells" in decrees)
			and "type" in victim
			and victim.type in ["Tank", "AdvancedTank", "CombatRobot", "AntiAirVehicle"]
			and victim.is_inside_tree()
			and game.get("battlefield") != null
		):
			_detonating = true
			var blast_pos: Vector3 = victim.global_position
			for other in game.battlefield.nearby_units(blast_pos, 4.5):
				if (
					is_instance_valid(other)
					and other != victim
					and other.is_inside_tree()
					and not other.is_queued_for_deletion()
					and "hp" in other
					and other.hp != null
					and float(other.hp) > 0.0
					and other.has_method("receive_damage")
				):
					other.receive_damage(victim, 18.0, other.global_position, {"kind": "explosive", "id": "volatile_wreck"})
			_detonating = false
		# Eject survivor infantry from destroyed human heavy armor (armored_convoys)
		if (
			is_human_victim
			and "armored_convoys" in decrees
			and not victim.has_meta("conquest_ejected")
			and "type" in victim
			and victim.type in ["Tank", "AdvancedTank"]
			and victim.is_inside_tree()
			and human.has_method("population")
			and int(human.population(true)) < 95
		):
			victim.set_meta("conquest_ejected", true)
			var cat = load("res://source/match/FactionCatalog.gd")
			if cat != null:
				var sp: String = cat.scene_path(human.faction, "Infantry")
				if not sp.is_empty() and ResourceLoader.exists(sp):
					var survivor = load(sp).instantiate()
					var pt: Vector3 = victim.global_position
					if game.get("map") != null and game.map.has_method("ground_point"):
						pt = game.map.ground_point(Vector2(pt.x, pt.z))
					game._setup_and_spawn_unit(survivor, Transform3D(Basis(), pt), human, false)

	func _maybe_spawn_auto_turret(refinery) -> void:
		if (
			"automated_turrets" not in decrees
			or _turrets_spawned >= 2
			or not is_instance_valid(refinery)
			or refinery.has_meta("conquest_auto_turret")
			or not refinery.is_inside_tree()
			or game.get("finished")
		):
			return
		refinery.set_meta("conquest_auto_turret", true)
		var cat = load("res://source/match/FactionCatalog.gd")
		if cat == null:
			return
		var sp: String = cat.scene_path(human.faction, "AntiGroundTurret")
		if sp.is_empty() or not ResourceLoader.exists(sp):
			return
		_turrets_spawned += 1
		var turret = load(sp).instantiate()
		var pt: Vector3 = refinery.global_position + Vector3(3.5, 0.0, 0.0)
		if game.get("map") != null and "size" in game.map:
			pt.x = clampf(pt.x, 6.0, float(game.map.size.x) - 6.0)
			pt.z = clampf(pt.z, 6.0, float(game.map.size.y) - 6.0)
			if game.map.has_method("ground_point"):
				pt = game.map.ground_point(Vector2(pt.x, pt.z))
		game._setup_and_spawn_unit(turret, Transform3D(Basis(), pt), human, false)

	func _physics_process(delta: float) -> void:
		if not is_instance_valid(game) or not is_instance_valid(human) or game.get("finished"):
			return
		var live_human: Array = human.live_units()
		# 1. train_speed_mult: safely scale active production jobs.
		var train_mult: float = clampf(float(totals.get("train_speed_mult", 1.0)), 0.5, 3.0)
		if not is_equal_approx(train_mult, 1.0):
			for u in live_human:
				var pq = u.get_node_or_null("ProductionQueue")
				if pq != null and "_queue" in pq:
					for elem in pq._queue:
						if elem != null and not elem.has_meta("conquest_train_scaled"):
							elem.set_meta("conquest_train_scaled", true)
							if "time_total" in elem and elem.time_total != null:
								elem.time_total = maxf(0.5, float(elem.time_total) / train_mult)
							if "time_left" in elem and elem.time_left != null:
								elem.time_left = maxf(0.1, float(elem.time_left) / train_mult)
		# 2. refine_mult: accelerate active batch smelting / phase charge safely.
		var refine_mult: float = clampf(float(totals.get("refine_mult", 1.0)), 0.5, 4.0)
		if refine_mult > 1.0:
			for u in live_human:
				var ref = u.get_node_or_null("Refining")
				if ref == null:
					continue
				if "active" in ref and ref.active and "elapsed" in ref and "duration" in ref and float(ref.duration) > 0.2:
					ref.elapsed = minf(float(ref.duration) - 0.05, float(ref.elapsed) + delta * (refine_mult - 1.0))
				elif "mode" in ref and ref.mode == "helix" and "charge_seconds" in ref:
					ref.charge_seconds = maxf(0.0, float(ref.charge_seconds) + delta * (refine_mult - 1.0) * 0.5)
		# 3. power_mult: scale logistics margin gently.
		var power_mult: float = clampf(float(totals.get("power_mult", 1.0)), 0.5, 2.0)
		if not is_equal_approx(power_mult, 1.0) and "logistics" in human:
			human.logistics = clampf(float(human.logistics) + delta * (power_mult - 1.0) * 1.5, 0.0, 100.0)
		# 4. relay_speed_mult: accelerate uncontested data relay / POI capture by human.
		var relay_mult: float = clampf(float(totals.get("relay_speed_mult", 1.0)), 0.5, 3.0)
		if relay_mult > 1.0 and game.get("map") != null:
			var relay_nodes: Array = []
			if "relays" in game.map:
				relay_nodes.append_array(game.map.relays)
			if "points_of_interest" in game.map:
				relay_nodes.append_array(game.map.points_of_interest)
			for site in relay_nodes:
				if (
					is_instance_valid(site)
					and "candidate" in site
					and site.candidate == human
					and "contested" in site
					and not site.contested
					and "progress" in site
					and float(site.progress) > 0.0
				):
					site.progress = minf(9.95, float(site.progress) + delta * (relay_mult - 1.0))
		# 5. economy_mult: dividend trickle & Black Market cadence.
		var econ_mult: float = clampf(float(totals.get("economy_mult", 1.0)), 0.5, 4.0)
		if econ_mult > 1.0:
			_econ_accum += delta * (econ_mult - 1.0) * 2.5
			if _econ_accum >= 1.0:
				var gain: int = floori(_econ_accum)
				_econ_accum -= float(gain)
				human.resource_a = maxi(0, int(human.resource_a) + gain)
		# 6. Solar Flare periodic sensor interference (orbital_interference / ash_squall).
		if "orbital_interference" in mutators or "ash_squall" in mutators:
			_flare_timer += delta
			var should_flare: bool = fmod(_flare_timer, 120.0) >= 105.0
			if should_flare != _flare_active:
				_flare_active = should_flare
				for u in live_human:
					if not is_instance_valid(u) or not ("sight_range" in u) or u.sight_range == null:
						continue
					var base_sight: float = float(u.get_meta("conquest_base_sight", float(u.sight_range)))
					if not u.has_meta("conquest_base_sight"):
						u.set_meta("conquest_base_sight", base_sight)
					u.sight_range = maxf(2.0, base_sight * (0.85 if _flare_active else 1.0))
			if _flare_active:
				for u in live_human:
					if is_instance_valid(u) and "shields" in u and float(u.shields) > 0.0:
						u.shields = maxf(0.0, float(u.shields) - 2.0 * delta)
		# 7. Furnace Heal / Emergency repairs / Field hospitals.
		if "emergency_repairs" in decrees or "field_hospitals" in decrees or "auxiliary_reactors" in decrees:
			_repair_accum += delta
			if _repair_accum >= 1.5:
				_repair_accum -= 1.5
				var refineries: Array = []
				for u in live_human:
					if "type" in u and u.type in ["ForwardRefinery", "PhaseCondenser", "CrackRig"] and u.hp != null and float(u.hp) > 0.0:
						refineries.append(u)
				for u in live_human:
					if "hp" in u and "hp_max" in u and u.hp != null and u.hp_max != null and float(u.hp) > 0.0 and float(u.hp) < float(u.hp_max):
						var near_furnace: bool = false
						for r in refineries:
							if u.global_position.distance_squared_to(r.global_position) <= 144.0:
								near_furnace = true
								break
						var heal: float = (float(u.hp_max) * 0.03) if near_furnace else 1.5
						u.hp = minf(float(u.hp_max), float(u.hp) + heal)


static func apply_to_match(
	game,
	decrees: Array,
	base_modifiers: Dictionary = {},
	ascension: int = 1,
	mutators: Array = []
) -> void:
	if game == null or not game.has_method("_get_human_player"):
		return
	var totals: Dictionary = compute_decree_totals(decrees, base_modifiers)
	var human = game._get_human_player()
	if human != null:
		var econ_scale: float = clampf(float(totals.economy_mult), 0.5, 4.0)
		var bonus_a: int = maxi(0, roundi(float(totals.starting_a) * maxf(1.0, econ_scale * 0.5 + 0.5)))
		var bonus_b: int = maxi(0, roundi(float(totals.starting_b)))
		human.resource_a = maxi(0, int(human.resource_a) + bonus_a)
		human.resource_b = maxi(0, int(human.resource_b) + bonus_b)
		for unit in human.live_units():
			_apply_unit_totals(unit, totals, decrees)
	var enemy_scale: float = clampf(1.0 + float(maxi(0, ascension - 1)) * 0.05, 1.0, 1.5)
	for side in game.get_tree().get_nodes_in_group("players"):
		if side != human and side.has_method("live_units"):
			for unit in side.live_units():
				_apply_enemy_scale(unit, enemy_scale)
	if game.get_node_or_null("ConquestRuntime") == null:
		var rt := ConquestMatchRuntime.new()
		rt.game = game
		rt.human = human
		rt.totals = totals
		rt.decrees = decrees.duplicate()
		rt.mutators = mutators.duplicate()
		rt.enemy_scale = enemy_scale
		game.add_child(rt)
		if human != null and "automated_turrets" in decrees:
			for unit in human.live_units():
				if "type" in unit and unit.type in ["ForwardRefinery", "PhaseCondenser", "CrackRig"]:
					rt._maybe_spawn_auto_turret(unit)


static func _apply_enemy_scale(unit, enemy_scale: float) -> void:
	if not is_instance_valid(unit) or unit.has_meta("conquest_enemy_scaled"):
		return
	unit.set_meta("conquest_enemy_scaled", true)
	unit.set_meta("conquest_ascension_scale", enemy_scale)
	if "attack_damage" in unit and unit.attack_damage != null:
		unit.attack_damage = maxf(1.0, float(unit.attack_damage) * enemy_scale)


static func _apply_unit_totals(unit, totals: Dictionary, decrees: Array = []) -> void:
	if not is_instance_valid(unit) or unit.has_meta("conquest_totals_applied"):
		return
	unit.set_meta("conquest_totals_applied", true)
	var hp_mult: float = clamp_modifier("hp_mult", float(totals.get("hp_mult", 1.0)))
	if "type" in unit and unit.type == "PowerPlant":
		hp_mult = clampf(hp_mult * clamp_modifier("power_mult", float(totals.get("power_mult", 1.0))), 0.5, 3.0)
	unit.set_meta("conquest_hp_mult", hp_mult)
	if "hp_max" in unit and unit.hp_max != null and float(unit.hp_max) > 0.0:
		var old_max: float = float(unit.hp_max)
		var new_max: float = maxf(1.0, old_max * hp_mult)
		unit.hp_max = new_max
		if "hp" in unit and unit.hp != null and float(unit.hp) > 0.0:
			unit.hp = clampf(float(unit.hp) * (new_max / old_max), 1.0, new_max)
	if "attack_damage" in unit and unit.attack_damage != null:
		unit.attack_damage = maxf(1.0, float(unit.attack_damage) * clamp_modifier("damage_mult", float(totals.get("damage_mult", 1.0))))
	if "attack_range" in unit and unit.attack_range != null:
		unit.attack_range = maxf(1.0, float(unit.attack_range) + clamp_modifier("range_bonus", float(totals.get("range_bonus", 0.0))))
	if "sight_range" in unit and unit.sight_range != null and float(unit.sight_range) > 0.0:
		var base_sight: float = maxf(2.0, float(unit.sight_range) * clamp_modifier("vision_mult", float(totals.get("vision_mult", 1.0))))
		unit.set_meta("conquest_base_sight", base_sight)
		unit.sight_range = base_sight
	var mv = unit.get_node_or_null("Movement")
	if mv != null and "speed" in mv and float(mv.speed) > 0.0:
		mv.speed = clampf(float(mv.speed) * clamp_modifier("speed_mult", float(totals.get("speed_mult", 1.0))), 0.5, 24.0)
	var shields_bonus: float = clamp_modifier("shields_bonus", float(totals.get("shields_bonus", 0.0)))
	if "shield_component" in unit and unit.shield_component != null and shields_bonus > 0.0:
		if float(unit.shields_max) > 0.0:
			var new_cap: float = clampf(float(unit.shields_max) + shields_bonus, 0.0, 1000.0)
			unit.shield_component.set_capacity(new_cap)
			unit.shields = clampf(float(unit.shields) + shields_bonus, 0.0, new_cap)
	var cd_mult: float = clamp_modifier("cooldown_mult", float(totals.get("cooldown_mult", 1.0)))
	if "abilities" in unit and unit.abilities != null and "abilities" in unit.abilities:
		for ab in unit.abilities.abilities:
			if ab != null and "cooldown" in ab:
				ab.cooldown = maxf(0.5, float(ab.cooldown) * cd_mult)
				ab.cooldown_left = clampf(float(ab.cooldown_left), 0.0, ab.cooldown)
	if "veteran_cadre" in decrees and "experience" in unit and "attack_damage" in unit and unit.attack_damage != null and float(unit.attack_damage) > 0.0:
		var vet = load("res://source/match/combat/Veterancy.gd")
		if vet != null and "THRESHOLDS" in vet and vet.THRESHOLDS.size() > 1:
			unit.experience = maxf(float(unit.experience), float(vet.THRESHOLDS[1]))
