extends Node3D

## Campaign-only Behemoth Boss (Helix finale: helix_severance).
## Never registered in Skirmish build catalogs (INV-ROSTER-01).
signal boss_defeated

const Builder = preload("res://source/match/campaign/bosses/BehemothMeshBuilder.gd")

var type: String = "HexapodArbiter"
var player = null
var hp_max: float = 2200.0
var hp: float = 2200.0:
	set(value):
		hp = maxf(0.0, float(value))
		if hp <= 0.0 and not _dead:
			die()
var shields_max: float = 0.0
var shields: float = 0.0
var radius: float = 4.4
var sight_range = null
var movement_speed: float = 0.0
var attack_damage = 42.0
var attack_range = 16.0
var attack_interval = 2.2
var movement_domain: int = Constants.Match.Navigation.Domain.TERRAIN
var attack_domains = [Constants.Match.Navigation.Domain.TERRAIN]
var subsystems: Array = []
var global_position_yless: Vector3:
	get:
		return global_position * Vector3(1, 0, 1)

var _dead := false


class ArbiterSubsystem:
	extends Node3D
	var subsystem_id: String = ""
	var hp_max: float = 320.0
	var hp: float = 320.0:
		set(value):
			hp = maxf(0.0, float(value))
			if hp <= 0.0 and not is_queued_for_deletion():
				visible = false
				queue_free()


func _ready() -> void:
	name = "HexapodArbiter"
	add_to_group("units")
	add_to_group("campaign_bosses")
	_build_geometry()
	_spawn_subsystems()


func _build_geometry() -> void:
	var geo := Node3D.new()
	geo.name = "Geometry"
	add_child(geo)
	Builder.add_part(geo, "ArbiterHull", Vector3(5.6, 2.2, 6.2), Vector3(0, 2.4, 0), Color("5d5c50"), 0.40, 0.93)
	Builder.add_part(geo, "CommandTurret", Vector3(3.4, 1.4, 3.6), Vector3(0, 4.1, 0), Color("7d755b"), 0.45, 0.96)
	for i in 6:
		var ang := float(i) * TAU / 6.0
		var lp := Vector3(cos(ang) * 3.8, 1.1, sin(ang) * 3.8)
		Builder.add_part(geo, "Leg_%d" % i, Vector3(0.85, 2.2, 0.85), lp, Color("444842"), 0.38, 0.90)


func _spawn_subsystems() -> void:
	subsystems.clear()
	var specs := [
		["siege_mortar", Vector3(-2.4, 3.8, 1.8)],
		["flak_battery", Vector3(2.4, 3.8, 1.8)],
		["shield_generator", Vector3(-2.4, 3.8, -1.8)],
		["reactor_vent", Vector3(2.4, 3.8, -1.8)],
	]
	for spec in specs:
		var sub := ArbiterSubsystem.new()
		sub.name = "Subsystem_" + spec[0]
		sub.subsystem_id = spec[0]
		sub.position = spec[1]
		add_child(sub)
		Builder.add_part(sub, "Housing", Vector3(1.2, 1.0, 1.2), Vector3.ZERO, Color("b8924f"), 0.44, 0.95)
		subsystems.append(sub)


func _physics_process(_delta: float) -> void:
	if _dead or hp <= 0.0:
		return


func receive_damage(_source, amount: float, _point = null, _weapon = {}) -> void:
	if _dead or amount <= 0.0:
		return
	hp -= amount


func combat_domain():
	return Constants.Match.Navigation.Domain.TERRAIN


func capture_boss_parts() -> Array:
	var out: Array = [{"id": "arbiter_core", "hp": hp}]
	for sub in subsystems:
		if is_instance_valid(sub) and not sub.is_queued_for_deletion():
			out.append({"id": sub.subsystem_id, "hp": sub.hp})
	return out


func restore_boss_parts(parts: Array) -> void:
	for p in parts:
		if not (p is Dictionary):
			continue
		if p.get("id") == "arbiter_core":
			hp = float(p.get("hp", hp))
		else:
			for sub in subsystems:
				if is_instance_valid(sub) and sub.subsystem_id == str(p.get("id", "")):
					sub.hp = float(p.get("hp", sub.hp))


func die() -> void:
	if _dead:
		return
	_dead = true
	hp = 0.0
	boss_defeated.emit()
	queue_free()
