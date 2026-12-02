extends Node3D

## Campaign-only Behemoth Boss (Bastion finale: command_horizon).
## Never registered in Skirmish build catalogs (INV-ROSTER-01).
signal boss_defeated

const Builder = preload("res://source/match/campaign/bosses/BehemothMeshBuilder.gd")

var type: String = "ApexPrismCitadel"
var player = null
var hp_max: float = 1800.0
var hp: float = 1800.0:
	set(value):
		hp = maxf(0.0, float(value))
		if hp <= 0.0 and not _dead:
			die()
var shields_max: float = 1200.0
var shields: float = 1200.0
var radius: float = 4.2
var sight_range = null
var movement_speed: float = 0.0
var attack_damage = 38.0
var attack_range = 18.0
var attack_interval = 2.4
var movement_domain: int = Constants.Match.Navigation.Domain.TERRAIN
var attack_domains = [Constants.Match.Navigation.Domain.TERRAIN]
var cooling_stations: Array = []
var global_position_yless: Vector3:
	get:
		return global_position * Vector3(1, 0, 1)

var _dead := false
var _match = null


class CoolingStation:
	extends Node3D
	var hp_max: float = 250.0
	var hp: float = 250.0:
		set(value):
			hp = maxf(0.0, float(value))
			if hp <= 0.0:
				visible = false
	var station_id: String = ""


func _ready() -> void:
	name = "ApexPrismCitadel"
	add_to_group("units")
	add_to_group("campaign_bosses")
	_match = find_parent("Match")
	_build_geometry()
	_spawn_cooling_stations()


func _build_geometry() -> void:
	var geo := Node3D.new()
	geo.name = "Geometry"
	add_child(geo)
	Builder.add_part(geo, "CitadelBase", Vector3(6.8, 1.4, 6.8), Vector3(0, 0.7, 0), Color("36586e"), 0.40, 0.92)
	Builder.add_part(geo, "PrismSpire", Vector3(3.0, 4.6, 3.0), Vector3(0, 3.4, 0), Color("5ec8dc"), 0.46, 0.96)
	Builder.add_part(geo, "CrownEmitter", Vector3(4.2, 0.9, 4.2), Vector3(0, 5.8, 0), Color("96ecff"), 0.50, 0.98)


func _spawn_cooling_stations() -> void:
	cooling_stations.clear()
	var offsets := [Vector3(-6.0, 0, 0), Vector3(6.0, 0, 0), Vector3(0, 0, -6.0)]
	for i in offsets.size():
		var st := CoolingStation.new()
		st.name = "CoolingStation_%d" % i
		st.station_id = "cooling-%d" % i
		st.position = offsets[i]
		add_child(st)
		Builder.add_part(st, "Tower", Vector3(1.6, 2.4, 1.6), Vector3(0, 1.2, 0), Color("4f899c"), 0.42, 0.94)
		cooling_stations.append(st)


func active_cooling_count() -> int:
	var count := 0
	for st in cooling_stations:
		if is_instance_valid(st) and not st.is_queued_for_deletion() and st.hp > 0.0:
			count += 1
	return count


func _physics_process(delta: float) -> void:
	if _dead or hp <= 0.0:
		return
	var live_cooling := active_cooling_count()
	if live_cooling > 0 and shields < shields_max:
		shields = minf(shields_max, shields + 32.0 * float(live_cooling) * delta)


func receive_damage(_source, amount: float, _point = null, _weapon = {}) -> void:
	if _dead or amount <= 0.0:
		return
	if shields > 0.0:
		var absorbed := minf(shields, amount)
		shields -= absorbed
		amount -= absorbed
	if amount > 0.0:
		hp -= amount


func combat_domain():
	return Constants.Match.Navigation.Domain.TERRAIN


func capture_boss_parts() -> Array:
	var out: Array = [{"id": "citadel_core", "hp": hp, "shields": shields}]
	for st in cooling_stations:
		if is_instance_valid(st):
			out.append({"id": st.station_id, "hp": st.hp})
	return out


func restore_boss_parts(parts: Array) -> void:
	for p in parts:
		if not (p is Dictionary):
			continue
		if p.get("id") == "citadel_core":
			hp = float(p.get("hp", hp))
			shields = float(p.get("shields", shields))
		else:
			for st in cooling_stations:
				if is_instance_valid(st) and st.station_id == str(p.get("id", "")):
					st.hp = float(p.get("hp", st.hp))


func die() -> void:
	if _dead:
		return
	_dead = true
	hp = 0.0
	boss_defeated.emit()
	queue_free()
