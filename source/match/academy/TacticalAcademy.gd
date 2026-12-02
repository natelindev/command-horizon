extends RefCounted

## Five interactive Tactical Academy micro/macro trials with Bronze/Silver/Gold
## evaluation and idempotent CampaignHubState Tech Point awards.
const HubState = preload("res://source/match/campaign/CampaignHubState.gd")

const STAGES = [
	{
		"id": "01",
		"title": "Refining & Economy Discipline",
		"faction": "bastion",
		"opponent": "helix",
		"map": "res://source/match/maps/battlefields/DesertFrontierMap.tscn",
		"time_limit": 180.0,
	},
	{
		"id": "02",
		"title": "High-Ground & Armor Flanking",
		"faction": "bastion",
		"opponent": "frontier",
		"map": "res://source/match/maps/battlefields/RedrockDivideMap.tscn",
		"time_limit": 150.0,
	},
	{
		"id": "03",
		"title": "Optic Stealth & Sensor Sweep",
		"faction": "helix",
		"opponent": "bastion",
		"map": "res://source/match/maps/battlefields/AlpineRelayMap.tscn",
		"time_limit": 150.0,
	},
	{
		"id": "04",
		"title": "Hot-Zone Salvage & Canisters",
		"faction": "frontier",
		"opponent": "bastion",
		"map": "res://source/match/maps/battlefields/CopperBadlandsMap.tscn",
		"time_limit": 150.0,
	},
	{
		"id": "05",
		"title": "Control Group Steal & Tactical Pause",
		"faction": "bastion",
		"opponent": "helix",
		"map": "res://source/match/maps/battlefields/DesertFrontierMap.tscn",
		"time_limit": 120.0,
	},
]

const MEDAL_RANK = {"none": 0, "bronze": 1, "silver": 2, "gold": 3}
const MEDAL_TP = {"none": 0, "bronze": 15, "silver": 30, "gold": 50}


static func launch_trial(idx: int) -> Node:
	if idx < 1 or idx > STAGES.size():
		return null
	var spec: Dictionary = STAGES[idx - 1]
	var ms_cls = load("res://source/data-model/MatchSettings.gd")
	var ps_cls = load("res://source/data-model/PlayerSettings.gd")
	var scn = load("res://source/match/Skirmish.tscn")
	var map_scn = load(spec.map)
	if ms_cls == null or ps_cls == null or scn == null or map_scn == null:
		return null
	var settings = ms_cls.new()
	settings.skirmish = true
	settings.advanced_start = true
	settings.map_path = spec.map
	settings.mission_id = ""
	for i in 2:
		var p = ps_cls.new()
		p.controller = 1 if i == 0 else 2
		p.faction = spec.faction if i == 0 else spec.opponent
		p.color = Constants.Player.COLORS[i]
		p.difficulty = 0
		settings.players.append(p)
	var game: Node = scn.instantiate()
	game.settings = settings
	game.map = map_scn.instantiate()
	game.set_meta("academy_trial", idx)
	game.set_meta("time_limit", float(spec.time_limit))
	return game


static func evaluate_trial(idx: int, metrics: Dictionary) -> String:
	var time_s: float = float(metrics.get("time", 999.0))
	match idx:
		1:
			var cores: int = int(metrics.get("cores", 0))
			var tanks: int = int(metrics.get("tanks", 0))
			var brownout: float = float(metrics.get("brownout", 99.0))
			if cores >= 30 and tanks >= 2 and time_s <= 150.0 and brownout <= 3.0:
				return "gold"
			if cores >= 20 and tanks >= 1 and time_s <= 200.0 and brownout <= 10.0:
				return "silver"
			if cores >= 10:
				return "bronze"
			return "none"
		4:
			var canisters: int = int(metrics.get("canisters", 0))
			if canisters >= 25 and time_s <= 130.0:
				return "gold"
			if canisters >= 15 and time_s <= 180.0:
				return "silver"
			if canisters >= 8:
				return "bronze"
			return "none"
		_:
			var score: int = int(metrics.get("score", 0))
			if score >= 90 and time_s <= 120.0:
				return "gold"
			if score >= 60 and time_s <= 150.0:
				return "silver"
			if score >= 30:
				return "bronze"
			return "none"


static func record_medal(stage_id: String, medal: String, hub_path: String = "") -> bool:
	if not MEDAL_RANK.has(medal) or stage_id.is_empty():
		return false
	var target_path := HubState.PATH if hub_path.is_empty() else hub_path
	var st := HubState.new()
	st.read_state(target_path)
	var prev: String = str(st.academy_medals.get(stage_id, "none"))
	var prev_rank: int = int(MEDAL_RANK.get(prev, 0))
	var new_rank: int = int(MEDAL_RANK.get(medal, 0))
	if new_rank <= prev_rank:
		return true
	var delta_tp: int = maxi(0, int(MEDAL_TP.get(medal, 0)) - int(MEDAL_TP.get(prev, 0)))
	st.academy_medals[stage_id] = medal
	st.tech_points += delta_tp
	return st.save_state(target_path)
