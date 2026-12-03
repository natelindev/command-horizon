extends Node

const SAMPLE_INTERVAL := 10.0
const STAT_COUNTERS = [
	"materials", "electronics", "structures_built", "units_destroyed", "structures_destroyed"
]
const COUNTERS = [
	"forces_trained",
	"engineers_trained",
	"forces_lost",
	"engineers_lost",
	"structures_lost",
	"foundations_lost"
]
var data = {
	"forces_trained": 0,
	"engineers_trained": 0,
	"forces_lost": 0,
	"engineers_lost": 0,
	"structures_lost": 0,
	"foundations_lost": 0,
	"statistics":
	{
		"materials": 0,
		"electronics": 0,
		"structures_built": 0,
		"units_destroyed": 0,
		"structures_destroyed": 0,
	},
	"time_series": [],
	"players": {},
}
var _next_sample_time: float = 0.0
var _counted_destroyed: Dictionary = {}
@onready var game = get_parent()


func _ready():
	MatchSignals.unit_production_finished.connect(_produced)
	MatchSignals.unit_destroying.connect(_lost)
	MatchSignals.unit_destroyed.connect(_unit_destroyed)
	MatchSignals.resources_mined.connect(_mined)
	MatchSignals.unit_construction_finished.connect(_built)
	MatchSignals.unit_weapon_hit.connect(_weapon_hit)


func _exit_tree():
	if not is_instance_valid(MatchSignals):
		return
	if MatchSignals.unit_production_finished.is_connected(_produced):
		MatchSignals.unit_production_finished.disconnect(_produced)
	if MatchSignals.unit_destroying.is_connected(_lost):
		MatchSignals.unit_destroying.disconnect(_lost)
	if MatchSignals.unit_destroyed.is_connected(_unit_destroyed):
		MatchSignals.unit_destroyed.disconnect(_unit_destroyed)
	if MatchSignals.resources_mined.is_connected(_mined):
		MatchSignals.resources_mined.disconnect(_mined)
	if MatchSignals.unit_construction_finished.is_connected(_built):
		MatchSignals.unit_construction_finished.disconnect(_built)
	if MatchSignals.unit_weapon_hit.is_connected(_weapon_hit):
		MatchSignals.unit_weapon_hit.disconnect(_weapon_hit)


func _physics_process(_delta: float) -> void:
	if game == null or game.restoring or game.finished:
		return
	if game.simulation_time >= _next_sample_time:
		record_sample()
		_next_sample_time = game.simulation_time + SAMPLE_INTERVAL


func record_sample() -> void:
	if game == null or not is_inside_tree():
		return
	var players_list: Array = game.get_tree().get_nodes_in_group("players")
	if players_list.is_empty():
		return
	var entry := {
		"time": game.simulation_time,
		"players": {},
	}
	for idx in players_list.size():
		var side = players_list[idx]
		if not is_instance_valid(side):
			continue
		var pid := "player-%d" % idx
		var army_val := _player_army_value(side)
		var res_total := int(side.resource_a) + int(side.resource_b) * 2
		var unit_count: int = int(side.population()) if side.has_method("population") else 0
		entry.players[pid] = {
			"faction": String(side.faction) if "faction" in side else "bastion",
			"color": side.color if "color" in side else Color.WHITE,
			"resources": res_total,
			"army_value": army_val,
			"units": unit_count,
		}
		if not data.players.has(pid):
			data.players[pid] = {
				"faction": String(side.faction) if "faction" in side else "bastion",
				"color": side.color if "color" in side else Color.WHITE,
				"series": [],
			}
		data.players[pid].series.append(
			{
				"time": game.simulation_time,
				"resources": res_total,
				"army_value": army_val,
				"units": unit_count,
			}
		)
	data.time_series.append(entry)


func _player_army_value(side: Node) -> int:
	var value := 0
	for child in side.get_children():
		if not is_instance_valid(child) or child.is_queued_for_deletion():
			continue
		if not child.is_in_group("units") or child.hp == null or child.hp <= 0:
			continue
		value += int(child.hp_max) if child.hp_max != null else 10
	return value


func _owned(unit):
	return (
		is_instance_valid(unit)
		and not game.restoring
		and not game.finished
		and "player" in unit
		and unit.player == game._get_human_player()
	)


func _produced(unit, _producer):
	if _owned(unit) and unit.movement_speed > 0:
		data["engineers_trained" if unit.type == "Worker" else "forces_trained"] += 1


func _lost(unit):
	if not _owned(unit):
		return
	if unit.has_method("is_constructed"):
		data["structures_lost" if unit.is_constructed() else "foundations_lost"] += 1
	elif unit.movement_speed > 0:
		data["engineers_lost" if unit.type == "Worker" else "forces_lost"] += 1


func _mined(worker, kind, amount):
	if _owned(worker) and kind in ["materials", "electronics"]:
		data.statistics[kind] += amount


func _built(unit):
	if _owned(unit):
		data.statistics.structures_built += 1


func _credit_destroy(victim, killer) -> void:
	if not is_instance_valid(victim) or not is_instance_valid(killer) or game.restoring or game.finished:
		return
	var killer_player = killer.player if "player" in killer else killer
	if killer_player != game._get_human_player():
		return
	if "player" in victim and load("res://source/match/Players.gd").allied(
		victim.player, killer_player
	):
		return
	var vid: int = victim.get_instance_id()
	if _counted_destroyed.has(vid):
		return
	_counted_destroyed[vid] = true
	var key = "structures_destroyed" if victim.has_method("is_constructed") else "units_destroyed"
	data.statistics[key] += 1


func _unit_destroyed(victim, killer):
	_credit_destroy(victim, killer)


func _weapon_hit(victim, attacker):
	if not is_instance_valid(victim) or victim.hp > 0:
		return
	# Weapon-hit is emitted once per accepted hit, after lethal damage is applied.
	_credit_destroy(victim, attacker)


func capture():
	var out := {}
	for key in COUNTERS:
		out[key] = data[key]
	out["statistics"] = data.statistics.duplicate(true)
	return out


func restore(saved):
	data = saved.duplicate(true)
	if not data.has("time_series"):
		data["time_series"] = []
	if not data.has("players"):
		data["players"] = {}
	_counted_destroyed.clear()
	_next_sample_time = game.simulation_time if game != null else 0.0


static func valid(saved):
	if not saved is Dictionary:
		return false
	var allowed := COUNTERS.size() + 1
	if saved.size() < allowed or saved.size() > allowed + 2:
		return false
	var stats = saved.get("statistics")
	if not stats is Dictionary or stats.size() != STAT_COUNTERS.size():
		return false
	for key in STAT_COUNTERS:
		if not stats.get(key) is int or stats[key] < 0 or stats[key] > 1000000000:
			return false
	for key in COUNTERS:
		if not saved.get(key) is int or saved[key] < 0 or saved[key] > 1000000:
			return false
	for key in saved:
		if key not in COUNTERS and key not in ["statistics", "time_series", "players"]:
			return false
	return true


func summary():
	var lines = [
		"Forces · %d trained / %d lost" % [data.forces_trained, data.forces_lost],
		"Engineers · %d trained / %d lost" % [data.engineers_trained, data.engineers_lost],
		"Structures lost · %d built / %d unfinished" % [data.structures_lost, data.foundations_lost]
	]
	return "\n".join(lines)


static func _clock(value):
	var seconds = int(value)
	return "%02d:%02d" % [seconds / 60, seconds % 60]


func statistics_rows():
	return [
		["Units produced", data.forces_trained + data.engineers_trained],
		["Materials mined", data.statistics.materials],
		["Electronics mined", data.statistics.electronics],
		["Buildings completed", data.statistics.structures_built],
		["Enemy units destroyed", data.statistics.units_destroyed],
		["Enemy buildings destroyed", data.statistics.structures_destroyed],
		["Units lost", data.forces_lost + data.engineers_lost],
		["Buildings lost", data.structures_lost + data.foundations_lost]
	]
