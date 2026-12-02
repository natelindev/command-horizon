extends RefCounted

## Meridian Conquest Roguelite Campaign State (3 Acts, 12 Nodes, 6 Battalions, Ascension 1..10).
const Mutators = preload("res://source/conquest/ConquestMutators.gd")

const MAX_ASCENSION: int = 10
const META_PATH: String = "user://conquest_meta.json"

const MAP_POOL: Array[String] = [
	"res://source/match/maps/battlefields/DesertFrontierMap.tscn",
	"res://source/match/maps/battlefields/RedrockDivideMap.tscn",
	"res://source/match/maps/battlefields/AlpineRelayMap.tscn",
	"res://source/match/maps/battlefields/SaltwindBasinMap.tscn",
	"res://source/match/maps/battlefields/EmberworksMap.tscn",
	"res://source/match/maps/battlefields/CoastalFoundryMap.tscn",
	"res://source/match/maps/battlefields/GlacierNarrowsMap.tscn",
	"res://source/match/maps/battlefields/PinebreakValleyMap.tscn",
	"res://source/match/maps/battlefields/CopperBadlandsMap.tscn",
	"res://source/match/maps/battlefields/ShatteredOasisMap.tscn",
	"res://source/match/maps/battlefields/VerdantCommonsMap.tscn",
	"res://source/match/maps/battlefields/FrostboundCrownMap.tscn",
]

const BATTALIONS: Array[Dictionary] = [
	{
		"id": "bastion_spearhead",
		"name": "Bastion Armored Spearhead",
		"faction": "bastion",
		"doctrine": "iron_blitz",
		"starting_forces": ["Infantry", "Infantry", "Tank", "Tank"],
	},
	{
		"id": "bastion_garrison",
		"name": "Bastion Siege Garrison",
		"faction": "bastion",
		"doctrine": "fortress_doctrine",
		"starting_forces": ["Infantry", "Infantry", "Infantry", "AdvancedTank"],
	},
	{
		"id": "helix_vanguard",
		"name": "Helix Phase Vanguard",
		"faction": "helix",
		"doctrine": "phase_overload",
		"starting_forces": ["Infantry", "Tank", "Tank", "Drone"],
	},
	{
		"id": "helix_chorus",
		"name": "Helix Prism Chorus",
		"faction": "helix",
		"doctrine": "continuous_coherence",
		"starting_forces": ["Infantry", "Infantry", "AdvancedTank", "Drone"],
	},
	{
		"id": "frontier_raiders",
		"name": "Frontier Raider Pack",
		"faction": "frontier",
		"doctrine": "guerrilla_insurgency",
		"starting_forces": ["Infantry", "Infantry", "Tank", "Tank"],
	},
	{
		"id": "frontier_salvage",
		"name": "Frontier Salvage Convoy",
		"faction": "frontier",
		"doctrine": "salvage_war_machine",
		"starting_forces": ["Infantry", "Tank", "AdvancedTank", "RepairRobot"],
	},
]

const FACTIONS: Array[String] = ["bastion", "helix", "frontier"]

var seed_value: int = 1
var battalion_index: int = 0
var ascension: int = 1
var max_ascension: int = 1
var nodes: Array = []
var current_node_id: String = ""
var cleared_nodes: Array[String] = []
var starting_forces: Array = []
var active_mutators: Array[String] = []
var modifiers: Dictionary = {}
var active_decrees: Array[String] = []
var run_ended: bool = false
var victory: bool = false
var save_path: String = META_PATH


func start_run(config: Dictionary = {}) -> void:
	seed_value = int(config.get("seed", 1))
	battalion_index = clampi(int(config.get("battalion", 0)), 0, BATTALIONS.size() - 1)
	ascension = clampi(int(config.get("ascension", 1)), 1, MAX_ASCENSION)
	save_path = str(config.get("save_path", META_PATH))
	if FileAccess.file_exists(save_path):
		read_meta(save_path)
	run_ended = false
	victory = false
	cleared_nodes.clear()
	active_decrees.clear()
	active_mutators.clear()
	modifiers = {
		"hp_mult": 1.0,
		"damage_mult": 1.0,
		"speed_mult": 1.0,
		"cooldown_mult": 1.0,
		"economy_mult": 1.0,
		"vision_mult": 1.0,
	}
	starting_forces = BATTALIONS[battalion_index].starting_forces.duplicate(true)
	_generate_star_map(seed_value)
	current_node_id = str(nodes[0].id) if not nodes.is_empty() else ""
	var req_muts = config.get("mutators", [])
	if req_muts is Array:
		for m in req_muts:
			apply_mutator(str(m))


func _generate_star_map(s: int) -> void:
	nodes.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = s
	# 12 nodes across 3 Acts (4 nodes per Act: entry -> 2 branches -> act boss).
	var edges := {
		0: ["n1", "n2"],
		1: ["n3"],
		2: ["n3"],
		3: ["n4", "n5"],
		4: ["n6", "n7"],
		5: ["n6", "n7"],
		6: ["n7"],
		7: ["n8", "n9"],
		8: ["n10"],
		9: ["n10"],
		10: ["n11"],
		11: [],
	}
	var kinds := [
		"skirmish", "relay", "elite", "act_boss",
		"skirmish", "elite", "relay", "act_boss",
		"elite", "relay", "elite", "final_boss",
	]
	var fac: String = str(BATTALIONS[battalion_index].faction)
	var rivals: Array[String] = []
	for f in FACTIONS:
		if f != fac:
			rivals.append(f)
	for i in 12:
		var act_num: int = int(i / 4) + 1
		var col_num: int = i % 4
		var map_idx: int = rng.randi() % MAP_POOL.size()
		var mut_idx: int = rng.randi() % Mutators.MUTATORS.size()
		var enemy_fac: String = rivals[rng.randi() % rivals.size()]
		var next_ids: Array = edges[i].duplicate()
		if i == 4 and rng.randi() % 2 == 0:
			next_ids = ["n6"]
		elif i == 5 and rng.randi() % 2 == 0:
			next_ids = ["n7"]
		nodes.append({
			"id": "n%d" % i,
			"index": i,
			"act": act_num,
			"column": col_num,
			"kind": kinds[i],
			"map_path": MAP_POOL[map_idx],
			"enemy_faction": enemy_fac,
			"mutator": Mutators.MUTATORS[mut_idx],
			"next": next_ids,
			"cleared": false,
			"reachable": i == 0,
		})


func apply_mutator(mutator_id: String) -> bool:
	return Mutators.apply(self, mutator_id)


func roll_decree_choices(count: int = 3) -> Array[String]:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value + cleared_nodes.size() * 97 + active_decrees.size() * 31
	var pool: Array[String] = []
	for d in Mutators.DECREES:
		if d not in active_decrees:
			pool.append(d)
	if pool.size() < count:
		for d in Mutators.DECREES:
			if d not in pool:
				pool.append(d)
	var picked: Array[String] = []
	while picked.size() < count and not pool.is_empty():
		var idx: int = rng.randi() % pool.size()
		picked.append(pool[idx])
		pool.remove_at(idx)
	return picked


func pick_decree(decree_id: String) -> bool:
	if not Mutators.is_valid_decree(decree_id):
		return false
	if decree_id not in active_decrees:
		active_decrees.append(decree_id)
	modifiers = Mutators.compute_decree_totals(active_decrees, modifiers)
	return true


func _find_node(node_id: String) -> Dictionary:
	for n in nodes:
		if str(n.get("id", "")) == node_id:
			return n
	return {}


func is_node_reachable(node_id: String) -> bool:
	if run_ended or node_id.is_empty():
		return false
	var target := _find_node(node_id)
	if target.is_empty() or bool(target.get("cleared", false)):
		return false
	if cleared_nodes.is_empty():
		return not nodes.is_empty() and str(nodes[0].id) == node_id
	for cid in cleared_nodes:
		var prev := _find_node(cid)
		if node_id in prev.get("next", []):
			return true
	return false


func select_node(node_id: String) -> bool:
	if not is_node_reachable(node_id):
		return false
	current_node_id = node_id
	return true


func report_node_result(node_id: String, outcome: String) -> void:
	if outcome != "Victory":
		run_ended = true
		victory = false
		for n in nodes:
			n["reachable"] = false
		return
	var node := _find_node(node_id)
	if node.is_empty():
		return
	node["cleared"] = true
	if node_id not in cleared_nodes:
		cleared_nodes.append(node_id)
	for n in nodes:
		n["reachable"] = is_node_reachable(str(n.id))
	if not nodes.is_empty() and node_id == str(nodes[-1].id):
		complete_act3_boss(save_path)


func complete_act3_boss(path: String = "") -> bool:
	var target_path: String = path if not path.is_empty() else save_path
	if FileAccess.file_exists(target_path):
		read_meta(target_path)
	run_ended = true
	victory = true
	max_ascension = mini(MAX_ASCENSION, maxi(max_ascension, ascension + 1))
	return save_meta(target_path)


func save_meta(path: String = META_PATH) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	var payload := {
		"version": 1,
		"max_ascension": clampi(max_ascension, 1, MAX_ASCENSION),
	}
	file.store_string(JSON.stringify(payload, "\t"))
	return true


func read_meta(path: String = META_PATH) -> bool:
	if not FileAccess.file_exists(path):
		return false
	var text := FileAccess.get_file_as_string(path)
	var json := JSON.new()
	if json.parse(text) != OK or not (json.data is Dictionary):
		return false
	var data: Dictionary = json.data
	max_ascension = clampi(int(data.get("max_ascension", 1)), 1, MAX_ASCENSION)
	return true


func launch_current_node(tree: SceneTree) -> Node:
	if tree == null:
		return null
	var node := _find_node(current_node_id)
	if node.is_empty() and not nodes.is_empty():
		node = nodes[0]
	var map_path: String = str(node.get("map_path", MAP_POOL[0]))
	var battalion: Dictionary = BATTALIONS[battalion_index]
	var settings = load("res://source/data-model/MatchSettings.gd").new()
	settings.skirmish = true
	settings.mission_id = ""
	settings.advanced_start = true
	settings.battlefield_events = false
	settings.map_path = map_path
	var player_cls = load("res://source/data-model/PlayerSettings.gd")
	var constants = tree.root.get_node_or_null("Constants")
	var human_side = player_cls.new()
	human_side.controller = constants.PlayerType.HUMAN if constants != null else 0
	human_side.spawn_index = 0
	human_side.faction = str(battalion.faction)
	human_side.team = 0
	human_side.color = constants.Player.COLORS[0] if constants != null else Color(0.2, 0.5, 0.9)
	settings.players.append(human_side)
	var ai_side = player_cls.new()
	ai_side.controller = constants.PlayerType.SIMPLE_CLAIRVOYANT_AI if constants != null else 1
	ai_side.spawn_index = 1
	ai_side.faction = str(node.get("enemy_faction", "helix"))
	ai_side.team = 1
	ai_side.difficulty = clampi(1 + int((ascension - 1) / 3), 0, 3)
	ai_side.color = constants.Player.COLORS[1] if constants != null else Color(0.85, 0.25, 0.25)
	settings.players.append(ai_side)
	var game: Node = load("res://source/match/Skirmish.tscn").instantiate()
	game.settings = settings
	game.map = load(map_path).instantiate()
	game.set_meta("conquest_state", self)
	var saves = tree.root.get_node_or_null("SaveManager")
	if saves != null and "autosaves_enabled" in saves:
		saves.autosaves_enabled = false
	tree.root.add_child(game)
	tree.current_scene = game
	var cam = game.get_node_or_null("IsometricCamera3D")
	if cam != null:
		if "trauma" in cam:
			cam.trauma = 0.0
		if "h_offset" in cam:
			cam.h_offset = 0.0
		if "v_offset" in cam:
			cam.v_offset = 0.0
	Mutators.apply_to_match(game, active_decrees, modifiers, ascension)
	return game
