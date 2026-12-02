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
			"A": {"title": "Composite Vest", "hp_mult": 1.25, "speed_mult": 1.0, "damage_mult": 1.0},
			"B": {"title": "Overpressure Rounds", "hp_mult": 1.0, "speed_mult": 1.12, "damage_mult": 1.25},
		},
		"AssaultInfantry": {
			"cost": 50,
			"A": {"title": "Breach Shielding", "hp_mult": 1.2, "damage_mult": 1.0},
			"B": {"title": "Flechette Magazine", "hp_mult": 1.0, "damage_mult": 1.25},
		},
		"RocketInfantry": {
			"cost": 50,
			"A": {"title": "Tandem Booster", "range_bonus": 1.5, "damage_mult": 1.15},
			"B": {"title": "Rapid Loader", "speed_mult": 1.15, "damage_mult": 1.1},
		},
		"Tank": {
			"cost": 75,
			"A": {"title": "Chobham Skirt", "hp_mult": 1.2, "speed_mult": 0.95},
			"B": {"title": "Autocannon Coax", "hp_mult": 1.0, "damage_mult": 1.2},
		},
		"CombatRobot": {
			"cost": 75,
			"A": {"title": "Aegis Bulwark Plate", "hp_mult": 1.25},
			"B": {"title": "Servo Overdrive", "speed_mult": 1.2, "damage_mult": 1.15},
		},
		"AdvancedTank": {
			"cost": 100,
			"A": {"title": "Heavy Stabilizers", "hp_mult": 1.2, "range_bonus": 1.5},
			"B": {"title": "Thermobaric Shells", "damage_mult": 1.25},
		},
	},
	"helix": {
		"Infantry": {
			"cost": 50,
			"A": {"title": "Phase Capacitor", "hp_mult": 1.2, "shields_bonus": 10.0},
			"B": {"title": "Pulse Accelerator", "damage_mult": 1.25, "speed_mult": 1.1},
		},
		"AssaultInfantry": {
			"cost": 50,
			"A": {"title": "Arc Siphon", "shields_bonus": 15.0},
			"B": {"title": "Overclocked Repeaters", "damage_mult": 1.25},
		},
		"RocketInfantry": {
			"cost": 50,
			"A": {"title": "Ion Lens", "range_bonus": 1.5},
			"B": {"title": "EMP Core", "damage_mult": 1.2},
		},
		"Tank": {
			"cost": 75,
			"A": {"title": "Harmonic Shell", "shields_bonus": 25.0},
			"B": {"title": "Twin Focusing Array", "damage_mult": 1.2},
		},
		"CombatRobot": {
			"cost": 75,
			"A": {"title": "Blink Matrix", "speed_mult": 1.2},
			"B": {"title": "Lance Supercapacitor", "damage_mult": 1.22},
		},
		"AdvancedTank": {
			"cost": 100,
			"A": {"title": "Mirror Lattice", "range_bonus": 2.0},
			"B": {"title": "Prism Overdrive", "damage_mult": 1.25},
		},
	},
	"frontier": {
		"Infantry": {
			"cost": 50,
			"A": {"title": "Scrap Flak Jacket", "hp_mult": 1.25, "speed_mult": 1.0},
			"B": {"title": "Hot-Loaded Carbines", "hp_mult": 1.0, "damage_mult": 1.25, "speed_mult": 1.12},
		},
		"AssaultInfantry": {
			"cost": 50,
			"A": {"title": "Welded Pauldrons", "hp_mult": 1.25},
			"B": {"title": "Dragonbreath Shells", "damage_mult": 1.25},
		},
		"RocketInfantry": {
			"cost": 50,
			"A": {"title": "Salvage Tube", "range_bonus": 1.5},
			"B": {"title": "Shrapnel Warhead", "damage_mult": 1.2},
		},
		"Tank": {
			"cost": 75,
			"A": {"title": "Rollcage Armor", "hp_mult": 1.2},
			"B": {"title": "Nitrous Injection", "speed_mult": 1.2},
		},
		"CombatRobot": {
			"cost": 75,
			"A": {"title": "Reinforced Chassis", "hp_mult": 1.25},
			"B": {"title": "High-Yield Payload", "damage_mult": 1.3},
		},
		"AdvancedTank": {
			"cost": 100,
			"A": {"title": "Reinforced Gunwale", "hp_mult": 1.25},
			"B": {"title": "Long-Tube Mortar", "range_bonus": 2.0, "damage_mult": 1.15},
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
	for unit in human.live_units():
		apply_mutations_to_unit(unit, fac)
	if not game.has_meta("hub_mutations_connected"):
		game.set_meta("hub_mutations_connected", true)
		var listener := _HubMutationListener.new()
		listener.name = "HubMutationListener"
		listener.human_ref = weakref(human)
		listener.faction = fac
		listener.equipped = equipped_mutations.get(fac, {}).duplicate(true)
		game.add_child(listener)


func apply_mutations_to_unit(unit, fac: String) -> void:
	_apply_equipped_dict(unit, fac, equipped_mutations.get(fac, {}))


static func _apply_equipped_dict(unit, fac: String, equipped: Dictionary) -> void:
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
	unit.set_meta("hub_mutation_applied", branch)
	if spec.has("hp_mult") and unit.hp_max != null:
		var mult: float = float(spec.hp_mult)
		unit.hp_max = float(unit.hp_max) * mult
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
		unit.shield_component.set_capacity(cap)
		unit.shields = cap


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
