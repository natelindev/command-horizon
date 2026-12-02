# gdlint: disable=class-variable-name
extends RefCounted

const MISSION_MAPS = {
	"supply_line": "res://source/match/maps/battlefields/DesertFrontierMap.tscn",
	"first_orders": "res://source/match/maps/battlefields/RedrockDivideMap.tscn",
	"split_signal": "res://source/match/maps/battlefields/AlpineRelayMap.tscn",
	"bastion_cinder_ford": "res://source/match/maps/battlefields/SaltwindBasinMap.tscn",
	"broken_foundry": "res://source/match/maps/battlefields/EmberworksMap.tscn",
	"command_horizon": "res://source/match/maps/battlefields/FrostboundCrownMap.tscn",
	"helix_quiet_streets": "res://source/match/maps/battlefields/CoastalFoundryMap.tscn",
	"helix_the_gate": "res://source/match/maps/battlefields/GlacierNarrowsMap.tscn",
	"helix_cinder_ford": "res://source/match/maps/battlefields/SunkenExchangeMap.tscn",
	"helix_pruning": "res://source/match/maps/battlefields/PinebreakValleyMap.tscn",
	"helix_severance": "res://source/match/maps/battlefields/RailspireJunctionMap.tscn",
	"frontier_drainage": "res://source/match/maps/battlefields/CopperBadlandsMap.tscn",
	"frontier_cinder_ford": "res://source/match/maps/battlefields/ShatteredOasisMap.tscn",
	"frontier_salvage": "res://source/match/maps/battlefields/FourRiversMap.tscn",
	"frontier_wren": "res://source/match/maps/battlefields/VerdantCommonsMap.tscn",
	"frontier_the_coalition": "res://source/match/maps/battlefields/CinderRingMap.tscn",
}

const LEGACY = {
	"command_horizon":
	{
		"summary":
		(
			"At the Meridian Spire, Aegis finally reaches Nyx. Bringing her to account means "
			+ "keeping the controls intact long enough to free the people below."
		),
		"summary_zh": "在子午尖塔，埃吉斯终于找到尼克斯。要让她承担责任，就必须保护控制系统，先释放被困在下方的人。",
		"title": "Command Horizon",
		"number": "06",
		"scene": "res://source/match/Skirmish.tscn",
		"map": "res://source/match/maps/battlefields/FrostboundCrownMap.tscn",
		"size": Vector2(224, 224)
	},
	"broken_foundry":
	{
		"summary":
		(
			"Nyx’s engineering marks lead Aegis into the foundry. Kerrigan keeps his promise "
			+ "to watch Aegis’s back as the gates close."
		),
		"summary_zh": "尼克斯留下的工程标记把埃吉斯引入铸造厂。闸门合拢时，凯里根仍坚守着保护他后背的承诺。",
		"title": "Broken Foundry",
		"number": "05",
		"scene": "res://source/match/Skirmish.tscn",
		"map": "res://source/match/maps/battlefields/EmberworksMap.tscn",
		"size": Vector2(192, 160)
	},
	"supply_line":
	{
		"summary":
		(
			"Aegis leads a relief convoy out of Meridian. An intercepted voice brings back "
			+ "the night his brother disappeared."
		),
		"summary_zh": "埃吉斯带领救援车队离开子午城。一段截获的声音，让他再次想起弟弟失踪的那一夜。",
		"title": "Supply Line",
		"number": "01",
		"scene": "res://source/match/Skirmish.tscn",
		"map": "res://source/match/maps/battlefields/DesertFrontierMap.tscn",
		"size": Vector2(192, 144)
	},
	"first_orders":
	{
		"summary":
		(
			"Voss trains the new recruits while Aegis follows Nyx’s signal. The people beside "
			+ "him need a commander, not another name on a casualty list."
		),
		"summary_zh": "沃斯训练新兵，埃吉斯则追踪尼克斯的信号。他身边的人需要一位指挥官，而不是伤亡名单上的又一个名字。",
		"title": "First Orders",
		"number": "02",
		"scene": "res://source/match/Skirmish.tscn",
		"map": "res://source/match/maps/battlefields/RedrockDivideMap.tscn",
		"size": Vector2(192, 160)
	},
	"split_signal":
	{
		"summary":
		(
			"The mountain relays carry Elias’s last message. Aegis and Voss race to recover "
			+ "it before Helix erases the channel."
		),
		"summary_zh": "山地中继站保存着伊莱亚斯最后的留言。埃吉斯和沃斯必须赶在螺旋抹除频道前找回它。",
		"title": "Split Signal",
		"number": "03",
		"scene": "res://source/match/Skirmish.tscn",
		"map": "res://source/match/maps/battlefields/AlpineRelayMap.tscn",
		"size": Vector2(192, 160)
	}
}

const ORDER = {
	"bastion":
	[
		"supply_line",
		"first_orders",
		"split_signal",
		"bastion_cinder_ford",
		"broken_foundry",
		"command_horizon"
	],
	"helix":
	[
		"helix_quiet_streets",
		"helix_the_gate",
		"helix_cinder_ford",
		"helix_pruning",
		"helix_severance"
	],
	"frontier":
	[
		"frontier_drainage",
		"frontier_cinder_ford",
		"frontier_salvage",
		"frontier_wren",
		"frontier_the_coalition"
	]
}
const Cache = preload("res://source/utils/RuntimeCache.gd")


static func stories() -> Dictionary:
	var cache = Cache.bucket("campaign_catalog")
	if not cache.has("stories"):
		cache.stories = JSON.parse_string(
			FileAccess.get_file_as_string("res://source/match/campaign/hero-operations.json")
		)
	return cache.stories


static func operations() -> Dictionary:
	var cache = Cache.bucket("campaign_catalog")
	if not cache.has("operations"):
		cache.operations = _operations()
	return cache.operations


static func _map_size_for(map_path: String, fallback: Vector2 = Vector2(192, 160)) -> Vector2:
	var rules = load("res://source/match/MatchConstants.gd")
	if rules != null and rules.MAPS.has(map_path):
		return Vector2(rules.MAPS[map_path].size)
	var reg = load("res://source/match/maps/terrain/BattlefieldRegistry.gd")
	if reg != null:
		var layout: Dictionary = reg.layout(map_path)
		if layout.has("size"):
			var sz = layout.size
			if sz is Vector2:
				return sz
			if sz is Array and sz.size() >= 2:
				return Vector2(float(sz[0]), float(sz[1]))
	return fallback


static func _operations():
	var result = LEGACY.duplicate(true)
	for id in result:
		result[id].faction = "bastion"
		result[id].enemy = "helix"
		result[id].act = int(result[id].number)
		result[id].scene = "res://source/match/Skirmish.tscn"
		if MISSION_MAPS.has(id):
			result[id].map = MISSION_MAPS[id]
		result[id].size = _map_size_for(result[id].map, result[id].size)
	for id in stories():
		var entry = stories()[id].duplicate(true)
		entry.number = "%02d" % entry.act
		entry.scene = "res://source/match/Skirmish.tscn"
		entry.map = MISSION_MAPS.get(id, "res://source/match/maps/battlefields/DesertFrontierMap.tscn")
		entry.size = _map_size_for(entry.map, Vector2(192, 160))
		result[id] = entry
	return result


static func is_story(id):
	return stories().has(id)


static func faction_for(id: String) -> String:
	var ops = operations()
	if ops.has(id):
		return ops[id].get("faction", "bastion")
	for fac in ORDER:
		if id in ORDER[fac]:
			return fac
	return "bastion"


static func next_operation(current_id: String) -> String:
	var faction = faction_for(current_id)
	var order = ORDER.get(faction, [])
	var idx = order.find(current_id)
	if idx >= 0 and idx + 1 < order.size():
		return order[idx + 1]
	return ""


static func previous_operation(current_id: String) -> String:
	var faction = faction_for(current_id)
	var order = ORDER.get(faction, [])
	var idx = order.find(current_id)
	if idx > 0:
		return order[idx - 1]
	return ""


static func story_key(id):
	if id in LEGACY:
		return "bastion." + id
	return id.replace("bastion_", "bastion.").replace("helix_", "helix.").replace(
		"frontier_", "frontier."
	)
