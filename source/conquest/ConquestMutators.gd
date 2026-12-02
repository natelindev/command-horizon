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


static func apply(state, mutator_id: String) -> bool:
	if state == null or not is_valid_mutator(mutator_id):
		return false
	if "active_mutators" in state and mutator_id not in state.active_mutators:
		state.active_mutators.append(mutator_id)
	if "modifiers" in state and state.modifiers is Dictionary:
		var def: Dictionary = MUTATOR_DEFS.get(mutator_id, {})
		var mods: Dictionary = def.get("modifiers", {})
		for k in mods:
			var cur: float = float(state.modifiers.get(k, 1.0))
			var nxt: float = clampf(cur * float(mods[k]), 0.25, 4.0)
			state.modifiers[k] = nxt
	return true


static func compute_decree_totals(decrees: Array, base_modifiers: Dictionary = {}) -> Dictionary:
	var out: Dictionary = {
		"hp_mult": clampf(float(base_modifiers.get("hp_mult", 1.0)), 0.5, 4.0),
		"damage_mult": clampf(float(base_modifiers.get("damage_mult", 1.0)), 0.5, 4.0),
		"speed_mult": clampf(float(base_modifiers.get("speed_mult", 1.0)), 0.5, 2.5),
		"cooldown_mult": clampf(float(base_modifiers.get("cooldown_mult", 1.0)), 0.25, 2.5),
		"economy_mult": clampf(float(base_modifiers.get("economy_mult", 1.0)), 0.5, 4.0),
		"vision_mult": clampf(float(base_modifiers.get("vision_mult", 1.0)), 0.5, 2.5),
		"range_bonus": 0.0,
		"shields_bonus": 0.0,
		"starting_a": 0.0,
		"starting_b": 0.0,
	}
	for d in decrees:
		if not is_valid_decree(d):
			continue
		var spec: Dictionary = DECREE_DEFS.get(d, {})
		var st: String = str(spec.get("stat", ""))
		var delta: float = float(spec.get("delta", 0.0))
		if not is_finite(delta):
			continue
		match st:
			"hp_mult":
				out[st] = clampf(float(out[st]) + delta, 0.5, 1.25)
			"damage_mult", "economy_mult":
				out[st] = clampf(float(out[st]) + delta, 0.5, 4.0)
			"speed_mult", "vision_mult":
				out[st] = clampf(float(out[st]) + delta, 0.5, 2.0)
			"cooldown_mult":
				out[st] = clampf(float(out[st]) + delta, 0.25, 2.5)
			"range_bonus":
				out[st] = clampf(float(out[st]) + delta, 0.0, 6.0)
			"shields_bonus":
				out[st] = clampf(float(out[st]) + delta, 0.0, 200.0)
			"starting_a", "starting_b":
				out[st] = clampf(float(out[st]) + delta, 0.0, 2000.0)
	return out


static func apply_to_match(game, decrees: Array, base_modifiers: Dictionary = {}, ascension: int = 1) -> void:
	if game == null or not game.has_method("_get_human_player"):
		return
	var totals: Dictionary = compute_decree_totals(decrees, base_modifiers)
	var human = game._get_human_player()
	if human != null:
		human.resource_a = maxi(0, int(human.resource_a) + int(totals.starting_a))
		human.resource_b = maxi(0, int(human.resource_b) + int(totals.starting_b))
		for unit in human.live_units():
			_apply_unit_totals(unit, totals)
	var enemy_scale: float = clampf(1.0 + float(maxi(0, ascension - 1)) * 0.05, 1.0, 1.5)
	for side in game.get_tree().get_nodes_in_group("players"):
		if side != human and side.has_method("live_units"):
			for unit in side.live_units():
				unit.set_meta("conquest_ascension_scale", enemy_scale)
				if "attack_damage" in unit and unit.attack_damage != null:
					unit.attack_damage = maxf(1.0, float(unit.attack_damage) * enemy_scale)


static func _apply_unit_totals(unit, totals: Dictionary) -> void:
	if not is_instance_valid(unit) or unit.has_meta("conquest_totals_applied"):
		return
	unit.set_meta("conquest_totals_applied", true)
	var hp_mult: float = clampf(float(totals.hp_mult), 0.5, 2.0)
	unit.set_meta("conquest_hp_mult", hp_mult)
	if unit.hp_max != null and float(unit.hp_max) > 0.0 and hp_mult < 1.0:
		unit.hp = clampf(float(unit.hp) * hp_mult, 1.0, float(unit.hp_max))
	if "attack_damage" in unit and unit.attack_damage != null:
		unit.attack_damage = maxf(1.0, float(unit.attack_damage) * float(totals.damage_mult))
	if "attack_range" in unit and unit.attack_range != null:
		unit.attack_range = maxf(1.0, float(unit.attack_range) + float(totals.range_bonus))
	var mv = unit.get_node_or_null("Movement")
	if mv != null and "speed" in mv and float(mv.speed) > 0.0:
		mv.speed = clampf(float(mv.speed) * float(totals.speed_mult), 0.5, 24.0)
	if "shield_component" in unit and unit.shield_component != null and float(totals.shields_bonus) > 0.0:
		if float(unit.shields_max) > 0.0:
			unit.shields = float(unit.shields_max)
