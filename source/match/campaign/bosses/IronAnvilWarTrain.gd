extends Node3D

## Campaign-only Behemoth Boss (Frontier finale: frontier_the_coalition).
## Moves continuously along rail track waypoints with coupled armored cars.
## Never registered in Skirmish build catalogs (INV-ROSTER-01).
signal boss_defeated

const Builder = preload("res://source/match/campaign/bosses/BehemothMeshBuilder.gd")

var type: String = "IronAnvilWarTrain"
var player = null
var hp_max: float = 2000.0
var hp: float = 2000.0:
	set(value):
		hp = maxf(0.0, float(value))
		if hp <= 0.0 and not _dead:
			die()
var shields_max: float = 0.0
var shields: float = 0.0
var radius: float = 3.8
var sight_range = null
var movement_speed: float = 3.2
var attack_damage = 34.0
var attack_range = 15.0
var attack_interval = 2.0
var movement_domain: int = Constants.Match.Navigation.Domain.TERRAIN
var attack_domains = [Constants.Match.Navigation.Domain.TERRAIN]
var cars: Array = []
var rail_angle: float = 0.0
var rail_center: Vector3 = Vector3(112.0, 0.0, 112.0)
var rail_radius: float = 28.0
var global_position_yless: Vector3:
	get:
		return global_position * Vector3(1, 0, 1)

var _dead := false
var _match = null


class TrainCar:
	extends Node3D
	var car_id: String = ""
	var hp_max: float = 500.0
	var hp: float = 500.0:
		set(value):
			hp = maxf(0.0, float(value))


func _ready() -> void:
	name = "IronAnvilWarTrain"
	add_to_group("units")
	add_to_group("campaign_bosses")
	_match = find_parent("Match")
	rail_center = global_position
	_build_geometry()
	_spawn_cars()


func _build_geometry() -> void:
	var geo := Node3D.new()
	geo.name = "Geometry"
	add_child(geo)
	Builder.add_part(geo, "LocomotiveBody", Vector3(3.2, 2.4, 7.6), Vector3(0, 1.3, 0), Color("684b36"), 0.40, 0.94)
	Builder.add_part(geo, "ArmoredPlow", Vector3(3.4, 1.2, 1.4), Vector3(0, 0.7, -4.2), Color("3c3936"), 0.38, 0.90)
	Builder.add_part(geo, "DreadnoughtTurret", Vector3(2.2, 1.1, 2.8), Vector3(0, 2.9, 0.6), Color("966c44"), 0.46, 0.96)


func _spawn_cars() -> void:
	cars.clear()
	for i in 3:
		var car := TrainCar.new()
		car.name = "ArmoredCar_%d" % i
		car.car_id = "car-%d" % i
		car.position = Vector3(0, 0, float(i + 1) * 7.8)
		add_child(car)
		Builder.add_part(car, "CarHull", Vector3(2.9, 1.9, 6.2), Vector3(0, 1.1, 0), Color("5a4435"), 0.41, 0.93)
		cars.append(car)


func _physics_process(delta: float) -> void:
	if _dead or hp <= 0.0:
		return
	rail_angle = fmod(rail_angle + delta * 0.22, TAU)
	var next_x := rail_center.x + cos(rail_angle) * rail_radius
	var next_z := rail_center.z + sin(rail_angle) * rail_radius
	var next_y := 0.0
	if _match != null and _match.map != null:
		next_y = _match.map.height_at(Vector2(next_x, next_z))
	global_position = Vector3(next_x, next_y, next_z)
	rotation.y = -rail_angle


func receive_damage(_source, amount: float, _point = null, _weapon = {}) -> void:
	if _dead or amount <= 0.0:
		return
	hp -= amount


func combat_domain():
	return Constants.Match.Navigation.Domain.TERRAIN


func capture_boss_parts() -> Array:
	var out: Array = [
		{
			"id": "locomotive",
			"hp": hp,
			"rail_angle": rail_angle,
			"position": global_position,
		}
	]
	for car in cars:
		if is_instance_valid(car):
			out.append({"id": car.car_id, "hp": car.hp})
	return out


func restore_boss_parts(parts: Array) -> void:
	for p in parts:
		if not (p is Dictionary):
			continue
		if p.get("id") == "locomotive":
			hp = float(p.get("hp", hp))
			rail_angle = float(p.get("rail_angle", rail_angle))
			if p.get("position") is Vector3:
				global_position = p.position
		else:
			for car in cars:
				if is_instance_valid(car) and car.car_id == str(p.get("id", "")):
					car.hp = float(p.get("hp", car.hp))


func die() -> void:
	if _dead:
		return
	_dead = true
	hp = 0.0
	boss_defeated.emit()
	queue_free()
