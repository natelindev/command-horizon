# gdlint: disable=max-returns,duplicated-load
extends RefCounted

## Campaign Hub persistent progression state (Schema v5).
## Stores exclusive faction doctrines, 18 A/B unit mutations (6 per faction),
## 3 causal moral choices, 16 Black Box logs, Tactical Academy medals and Tech Points.
const PATH = "user://campaign-hub.json"
const SCHEMA_VERSION = 5
const DOCTRINES = {
	"bastion": ["fortress_doctrine", "iron_blitz"],
	"helix": ["phase_overload", "continuous_coherence"],
	"frontier": ["guerrilla_insurgency", "salvage_war_machine"],
}
const FACTION_MUTATIONS = {
	"bastion": {
		"Infantry": {
			"cost": 50,
			"A": {
				"title": "Composite Vest",
				"mechanic": "garrison_range_boost",
				"desc": "+25% HP and +2.0 m weapon range while garrisoned.",
				"hp_mult": 1.25,
				"speed_mult": 1.0,
				"damage_mult": 1.0,
			},
			"B": {
				"title": "Overpressure Rounds",
				"mechanic": "overpressure_stun_grenade",
				"desc": "+25% damage, +12% speed, and overpressure AP stun grenade (+30% radius, 1.5 s stun).",
				"hp_mult": 1.0,
				"speed_mult": 1.12,
				"damage_mult": 1.25,
			},
		},
		"AssaultInfantry": {
			"cost": 50,
			"A": {
				"title": "Breach Shielding",
				"mechanic": "frontal_breach_dr",
				"desc": "+20% HP and -20% incoming damage from frontal attacks.",
				"hp_mult": 1.2,
				"damage_mult": 1.0,
			},
			"B": {
				"title": "Flechette Magazine",
				"mechanic": "flechette_bleed",
				"desc": "+25% damage and flechette bleed (2.5 dmg/s for 3 s against infantry/light).",
				"hp_mult": 1.0,
				"damage_mult": 1.25,
			},
		},
		"RocketInfantry": {
			"cost": 50,
			"A": {
				"title": "Tandem Booster",
				"mechanic": "tandem_range_booster",
				"desc": "+1.5 m range (+2.0 m vs air) and +15% damage.",
				"range_bonus": 1.5,
				"damage_mult": 1.15,
			},
			"B": {
				"title": "Rapid Loader",
				"mechanic": "rapid_salvo_cd",
				"desc": "+15% speed, +10% damage, and -15% Guided Salvo cooldown.",
				"speed_mult": 1.15,
				"damage_mult": 1.1,
			},
		},
		"Tank": {
			"cost": 75,
			"A": {
				"title": "Chobham Skirt",
				"mechanic": "frontal_armor_skirt",
				"desc": "+20% HP, -20% frontal damage taken, and slow immunity.",
				"hp_mult": 1.2,
				"speed_mult": 0.95,
			},
			"B": {
				"title": "Autocannon Coax",
				"mechanic": "phosphorus_coax_slow",
				"desc": "+20% damage and white phosphorus coax (35% slow + burn for 2.5 s).",
				"hp_mult": 1.0,
				"damage_mult": 1.2,
			},
		},
		"CombatRobot": {
			"cost": 75,
			"A": {
				"title": "Aegis Bulwark Plate",
				"mechanic": "walker_ooc_repair",
				"desc": "+25% HP and out-of-combat hull auto-repair (3.5% HP/s).",
				"hp_mult": 1.25,
			},
			"B": {
				"title": "Servo Overdrive",
				"mechanic": "walker_close_overdrive",
				"desc": "+20% speed, +15% base damage, and +30% overdrive damage within 6 m.",
				"speed_mult": 1.2,
				"damage_mult": 1.15,
			},
		},
		"AdvancedTank": {
			"cost": 100,
			"A": {
				"title": "Heavy Stabilizers",
				"mechanic": "fast_anchor_repair",
				"desc": "+20% HP, +1.5 m range, 0.6 s fast unanchor, and self-repair while anchored.",
				"hp_mult": 1.2,
				"range_bonus": 1.5,
			},
			"B": {
				"title": "Thermobaric Shells",
				"mechanic": "cluster_bomblets",
				"desc": "+25% damage and cluster bomblets dealing 35% secondary splash within 3.5 m.",
				"damage_mult": 1.25,
			},
		},
	},
	"helix": {
		"Infantry": {
			"cost": 50,
			"A": {
				"title": "Phase Capacitor",
				"mechanic": "shielded_range_boost",
				"desc": "+20% HP, +10 shields, and +1.5 m range while shields hold.",
				"hp_mult": 1.2,
				"shields_bonus": 10.0,
			},
			"B": {
				"title": "Pulse Accelerator",
				"mechanic": "sprint_shield_boost",
				"desc": "+25% damage, +10% speed, and abilities recharge shields immediately.",
				"damage_mult": 1.25,
				"speed_mult": 1.1,
			},
		},
		"AssaultInfantry": {
			"cost": 50,
			"A": {
				"title": "Arc Siphon",
				"mechanic": "shield_siphon_on_hit",
				"desc": "+15 shields and restores 3 shields on every weapon hit.",
				"shields_bonus": 15.0,
			},
			"B": {
				"title": "Overclocked Repeaters",
				"mechanic": "overclocked_sprint_fire",
				"desc": "+25% damage and +20% fire rate during Combat Sprint.",
				"damage_mult": 1.25,
			},
		},
		"RocketInfantry": {
			"cost": 50,
			"A": {
				"title": "Ion Lens",
				"mechanic": "ion_beam_focus",
				"desc": "+1.5 m range and 2.2 s ion stall slow on light/heavy vehicles.",
				"range_bonus": 1.5,
			},
			"B": {
				"title": "EMP Core",
				"mechanic": "shield_drain_emp",
				"desc": "+20% damage and drains 12 enemy shields per hit.",
				"damage_mult": 1.2,
			},
		},
		"Tank": {
			"cost": 75,
			"A": {
				"title": "Harmonic Shell",
				"mechanic": "fast_shield_regen",
				"desc": "+25 shields and reduces shield recharge delay to 2.0 s.",
				"shields_bonus": 25.0,
			},
			"B": {
				"title": "Twin Focusing Array",
				"mechanic": "beam_damage_ramp",
				"desc": "+20% damage and +15%/s focusing ramp (up to +45%) on locked targets.",
				"damage_mult": 1.2,
			},
		},
		"CombatRobot": {
			"cost": 75,
			"A": {
				"title": "Blink Matrix",
				"mechanic": "phase_shift_evasion",
				"desc": "+20% speed and 4 s phase evasion (-40% damage taken) after Phase Shift.",
				"speed_mult": 1.2,
			},
			"B": {
				"title": "Lance Supercapacitor",
				"mechanic": "kill_shield_blink_reset",
				"desc": "+22% damage; kills restore 40% shields and cut Phase Shift CD by 3 s.",
				"damage_mult": 1.22,
			},
		},
		"AdvancedTank": {
			"cost": 100,
			"A": {
				"title": "Mirror Lattice",
				"mechanic": "prism_chain_plus_two",
				"desc": "+2.0 m range and arcs prism energy to +2 extra nearby targets.",
				"range_bonus": 2.0,
			},
			"B": {
				"title": "Prism Overdrive",
				"mechanic": "prism_single_overheat",
				"desc": "+25% damage and 1.7x single-target overheat focus on primary target.",
				"damage_mult": 1.25,
			},
		},
	},
	"frontier": {
		"Infantry": {
			"cost": 50,
			"A": {
				"title": "Scrap Flak Jacket",
				"mechanic": "infantry_ooc_heal",
				"desc": "+25% HP and out-of-combat field healing (3% HP/s).",
				"hp_mult": 1.25,
				"speed_mult": 1.0,
			},
			"B": {
				"title": "Hot-Loaded Carbines",
				"mechanic": "incendiary_hit",
				"desc": "+25% damage, +12% speed, and incendiary burn (2.0 dmg/s for 3 s).",
				"hp_mult": 1.0,
				"damage_mult": 1.25,
				"speed_mult": 1.12,
			},
		},
		"AssaultInfantry": {
			"cost": 50,
			"A": {
				"title": "Welded Pauldrons",
				"mechanic": "assault_flak_dr",
				"desc": "+25% HP and -25% damage taken from splash and flak munitions.",
				"hp_mult": 1.25,
			},
			"B": {
				"title": "Dragonbreath Shells",
				"mechanic": "dragonbreath_burn",
				"desc": "+25% damage and dragonbreath burn (3.5 dmg/s for 4 s + 20% slow).",
				"damage_mult": 1.25,
			},
		},
		"RocketInfantry": {
			"cost": 50,
			"A": {
				"title": "Salvage Tube",
				"mechanic": "stationary_ambush_opener",
				"desc": "+1.5 m range and +35% opener damage after staying stationary 3 s.",
				"range_bonus": 1.5,
			},
			"B": {
				"title": "Shrapnel Warhead",
				"mechanic": "shrapnel_splash_25m",
				"desc": "+20% damage and 2.5 m shrapnel splash (40% AoE damage).",
				"damage_mult": 1.2,
			},
		},
		"Tank": {
			"cost": 75,
			"A": {
				"title": "Rollcage Armor",
				"mechanic": "driveby_wreck_scoop",
				"desc": "+20% HP and auto-scoops nearby wrecks on drive-by.",
				"hp_mult": 1.2,
			},
			"B": {
				"title": "Nitrous Injection",
				"mechanic": "bonus_vs_heavy_35",
				"desc": "+20% speed and +35% damage against heavy armor.",
				"speed_mult": 1.2,
			},
		},
		"CombatRobot": {
			"cost": 75,
			"A": {
				"title": "Reinforced Chassis",
				"mechanic": "detonation_emp_stun",
				"desc": "+25% HP and 4 s EMP stun within 6 m on detonation.",
				"hp_mult": 1.25,
			},
			"B": {
				"title": "High-Yield Payload",
				"mechanic": "eject_survivor_infantry",
				"desc": "+30% detonation damage and ejects a survivor infantry on blast.",
				"damage_mult": 1.3,
			},
		},
		"AdvancedTank": {
			"cost": 100,
			"A": {
				"title": "Reinforced Gunwale",
				"mechanic": "passenger_heal_4hps",
				"desc": "+25% HP and heals garrisoned infantry passengers by 4 HP/s.",
				"hp_mult": 1.25,
			},
			"B": {
				"title": "Long-Tube Mortar",
				"mechanic": "mortar_reload_minus_30",
				"desc": "+2.0 m range, +15% damage, and -30% mortar reload time.",
				"range_bonus": 2.0,
				"damage_mult": 1.15,
			},
		},
	},
}

var faction: String = "bastion"
var doctrines: Dictionary = {}
var unlocked_mutations: Dictionary = {"bastion": [], "helix": [], "frontier": []}
var equipped_mutations: Dictionary = {"bastion": {}, "helix": {}, "frontier": {}}
var moral_choices: Dictionary = {}
var black_boxes: Array = []
var academy_medals: Dictionary = {}
var tech_points: int = 0
var rewarded_missions: Array = []
var commendations: Array = []
var recoveries: Array = []
var error: String = ""


func _reset_defaults() -> void:
	faction = "bastion"
	doctrines = {}
	unlocked_mutations = {"bastion": [], "helix": [], "frontier": []}
	equipped_mutations = {"bastion": {}, "helix": {}, "frontier": {}}
	moral_choices = {}
	black_boxes = []
	academy_medals = {}
	tech_points = 0
	rewarded_missions = []
	commendations = []
	recoveries = []
	error = ""


func read_state(path: String = PATH) -> bool:
	_reset_defaults()
	if not FileAccess.file_exists(path):
		return true
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > 65536:
		error = "Campaign hub choices could not be read."
		return false
	var json := JSON.new()
	if json.parse(file.get_as_text()) != OK or not (json.data is Dictionary):
		error = "Campaign hub choices were reset."
		return false
	var value: Dictionary = json.data
	if int(value.get("schema", 0)) != SCHEMA_VERSION:
		error = "Legacy campaign hub data reset."
		return false
	if not _valid(value):
		error = "Campaign hub choices are invalid."
		return false
	faction = str(value.get("faction", "bastion"))
	doctrines = value.get("doctrines", {}).duplicate(true)
	var um: Dictionary = value.get("unlocked_mutations", {})
	var em: Dictionary = value.get("equipped_mutations", {})
	for fac in DOCTRINES:
		unlocked_mutations[fac] = um.get(fac, []).duplicate()
		equipped_mutations[fac] = em.get(fac, {}).duplicate()
	moral_choices = value.get("moral_choices", {}).duplicate(true)
	black_boxes = value.get("black_boxes", []).duplicate()
	academy_medals = value.get("academy_medals", {}).duplicate(true)
	tech_points = maxi(0, int(value.get("tech_points", 0)))
	rewarded_missions = value.get("rewarded_missions", []).duplicate()
	commendations = value.get("commendations", []).duplicate()
	recoveries = value.get("recoveries", []).duplicate()
	return true


func _valid(value: Dictionary) -> bool:
	if str(value.get("faction", "")) not in DOCTRINES:
		return false
	if not (value.get("doctrines") is Dictionary):
		return false
	for k in value.doctrines:
		if k not in DOCTRINES or str(value.doctrines[k]) not in DOCTRINES[k]:
			return false
	if not (value.get("unlocked_mutations") is Dictionary):
		return false
	if not (value.get("equipped_mutations") is Dictionary):
		return false
	if not (value.get("moral_choices") is Dictionary):
		return false
	if not (value.get("black_boxes") is Array):
		return false
	if not (value.get("academy_medals") is Dictionary):
		return false
	if int(value.get("tech_points", -1)) < 0:
		return false
	return true


func save_state(path: String = PATH) -> bool:
	var data := {
		"schema": SCHEMA_VERSION,
		"faction": faction,
		"doctrines": doctrines.duplicate(true),
		"unlocked_mutations": unlocked_mutations.duplicate(true),
		"equipped_mutations": equipped_mutations.duplicate(true),
		"moral_choices": moral_choices.duplicate(true),
		"black_boxes": black_boxes.duplicate(),
		"academy_medals": academy_medals.duplicate(true),
		"tech_points": maxi(0, tech_points),
		"rewarded_missions": rewarded_missions.duplicate(),
		"commendations": commendations.duplicate(),
		"recoveries": recoveries.duplicate(),
	}
	var tmp := path + ".tmp"
	var file := FileAccess.open(tmp, FileAccess.WRITE)
	if file == null:
		error = "Campaign hub choices could not be saved."
		return false
	file.store_string(JSON.stringify(data))
	file.flush()
	var write_err := file.get_error()
	file.close()
	if write_err != OK or DirAccess.rename_absolute(tmp, path) != OK:
		DirAccess.remove_absolute(tmp)
		error = "Campaign hub choices could not be replaced."
		return false
	error = ""
	return true


func choose_doctrine(for_faction: String, doctrine_id: String, path: String = PATH) -> bool:
	if for_faction not in DOCTRINES or doctrine_id not in DOCTRINES[for_faction]:
		return false
	if FileAccess.file_exists(path):
		read_state(path)
	faction = for_faction
	doctrines[for_faction] = doctrine_id
	return save_state(path)


func unlock_mutation(for_faction: String, slot: String, path: String = PATH) -> bool:
	if not FACTION_MUTATIONS.has(for_faction) or not FACTION_MUTATIONS[for_faction].has(slot):
		return false
	if FileAccess.file_exists(path):
		read_state(path)
	var unlocked: Array = unlocked_mutations.get(for_faction, [])
	if slot in unlocked:
		return true
	var cost: int = int(FACTION_MUTATIONS[for_faction][slot].get("cost", 50))
	if tech_points < cost:
		return false
	tech_points -= cost
	unlocked.append(slot)
	unlocked_mutations[for_faction] = unlocked
	return save_state(path)


func equip_mutation(for_faction: String, slot: String, branch: String, path: String = PATH) -> bool:
	if (
		not FACTION_MUTATIONS.has(for_faction)
		or not FACTION_MUTATIONS[for_faction].has(slot)
		or branch not in ["A", "B"]
	):
		return false
	if FileAccess.file_exists(path):
		read_state(path)
	if slot not in unlocked_mutations.get(for_faction, []):
		return false
	if not equipped_mutations.has(for_faction):
		equipped_mutations[for_faction] = {}
	equipped_mutations[for_faction][slot] = branch
	return save_state(path)


func record_black_box(mission_id: String, path: String = PATH) -> bool:
	if mission_id.is_empty():
		return false
	if FileAccess.file_exists(path):
		read_state(path)
	if mission_id in black_boxes:
		return true
	black_boxes.append(mission_id)
	tech_points += 25
	return save_state(path)


func record_mission_rewards(
	mission_id: String, victory: bool, bonus_objective: bool = false, path: String = PATH
) -> bool:
	if mission_id.is_empty() or not victory:
		return false
	if FileAccess.file_exists(path):
		read_state(path)
	if mission_id in rewarded_missions:
		return true
	rewarded_missions.append(mission_id)
	tech_points += 100 + (50 if bonus_objective else 0)
	if bonus_objective and mission_id not in commendations:
		commendations.append(mission_id)
	return save_state(path)


func record_moral_choice(choice_key: String, branch: String, path: String = PATH) -> bool:
	if choice_key.is_empty() or branch not in ["A", "B"]:
		return false
	if FileAccess.file_exists(path):
		read_state(path)
	moral_choices[choice_key] = branch
	return save_state(path)


func points_available(_for_faction: String = "", _progress = null) -> int:
	return maxi(0, tech_points)


class _HubMutationListener:
	extends Node
	var human_ref: WeakRef = null
	var faction: String = ""
	var equipped: Dictionary = {}

	func _ready() -> void:
		if not MatchSignals.unit_spawned.is_connected(_on_unit_spawned):
			MatchSignals.unit_spawned.connect(_on_unit_spawned)

	func _exit_tree() -> void:
		if MatchSignals.unit_spawned.is_connected(_on_unit_spawned):
			MatchSignals.unit_spawned.disconnect(_on_unit_spawned)

	func _on_unit_spawned(u) -> void:
		if human_ref == null:
			return
		var human = human_ref.get_ref()
		if is_instance_valid(u) and is_instance_valid(human) and u.player == human:
			var HubScript = load("res://source/match/campaign/CampaignHubState.gd")
			HubScript._apply_equipped_dict(u, faction, equipped)


func path_for(game = null) -> String:
	if game != null and "hub_state_path" in game and not str(game.get("hub_state_path")).is_empty():
		return str(game.get("hub_state_path"))
	return PATH


func apply_to_campaign(game) -> void:
	if game == null or not game.has_method("_get_human_player"):
		return
	var hub_p: String = path_for(game)
	read_state(hub_p)
	var human = game._get_human_player()
	if human == null:
		return
	var fac: String = human.faction
	var doc: String = str(doctrines.get(fac, ""))
	if not doc.is_empty() and human.technology != null and doc not in human.technology.completed:
		human.technology.completed.append(doc)
	var is_restoring: bool = bool(game.get("restoring"))
	for unit in human.live_units():
		apply_mutations_to_unit(unit, fac, is_restoring)
	if not game.has_meta("hub_mutations_connected"):
		game.set_meta("hub_mutations_connected", true)
		var listener := _HubMutationListener.new()
		listener.name = "HubMutationListener"
		listener.human_ref = weakref(human)
		listener.faction = fac
		listener.equipped = equipped_mutations.get(fac, {}).duplicate(true)
		game.add_child(listener)


func apply_mutations_to_unit(unit, fac: String, preserve_current: bool = false) -> void:
	_apply_equipped_dict(unit, fac, equipped_mutations.get(fac, {}), preserve_current)


static func _apply_equipped_dict(
	unit, fac: String, equipped: Dictionary, preserve_current: bool = false
) -> void:
	if not is_instance_valid(unit) or unit.has_meta("hub_mutation_applied"):
		return
	var role: String = str(unit.get("type"))
	if not equipped.has(role):
		return
	var branch: String = str(equipped[role])
	var slot_def: Dictionary = FACTION_MUTATIONS.get(fac, {}).get(role, {})
	if not slot_def.has(branch):
		return
	var spec: Dictionary = slot_def[branch]
	var mechanic: String = str(spec.get("mechanic", ""))
	var preserve: bool = (
		preserve_current
		or ("_match" in unit and unit._match != null and bool(unit._match.get("restoring")))
	)
	unit.set_meta("hub_mutation_applied", branch)
	unit.set_meta("hub_mutation_mechanic", mechanic)
	unit.set_meta("hub_mutation_faction", fac)
	unit.set_meta("hub_mutation_role", role)
	if spec.has("hp_mult") and unit.hp_max != null:
		var mult: float = float(spec.hp_mult)
		unit.hp_max = float(unit.hp_max) * mult
		if not preserve:
			unit.hp = float(unit.hp) * mult
		if unit.base_hp_max != null:
			unit.base_hp_max = float(unit.base_hp_max) * mult
	if spec.has("damage_mult") and unit.attack_damage != null:
		unit.attack_damage = float(unit.attack_damage) * float(spec.damage_mult)
	if spec.has("range_bonus") and unit.attack_range != null:
		unit.attack_range = float(unit.attack_range) + float(spec.range_bonus)
	if spec.has("speed_mult"):
		var mv = unit.get_node_or_null("Movement")
		if mv != null:
			mv.speed = float(mv.speed) * float(spec.speed_mult)
	if spec.has("shields_bonus") and "shield_component" in unit and unit.shield_component != null:
		var cap: float = float(unit.shields_max) + float(spec.shields_bonus)
		var old_shields: float = float(unit.shields)
		unit.shield_component.set_capacity(cap)
		unit.shields = old_shields if preserve else cap
	if mechanic == "fast_shield_regen" and "shield_component" in unit and unit.shield_component != null:
		unit.shield_component.recharge_delay = 2.0


func record_debrief(game) -> void:
	if game == null or game.result != "Victory":
		return
	var hub_p: String = str(game.get("hub_state_path")) if "hub_state_path" in game and not str(game.get("hub_state_path")).is_empty() else PATH
	var bonus: bool = (
		game.campaign_hero != null
		and game.campaign_hero.alive()
		and game.campaign_hero.unit.hp >= game.campaign_hero.unit.hp_max * 0.5
	)
	record_mission_rewards(game.settings.mission_id, true, bonus, hub_p)


func record_recovered_wreck(unit) -> void:
	if not is_instance_valid(unit) or unit.player == null:
		return
	var game = unit.find_parent("Match")
	if game == null or game.settings.mission_id.is_empty():
		return
	if game.settings.mission_id not in recoveries:
		recoveries.append(game.settings.mission_id)
		save_state(PATH)
