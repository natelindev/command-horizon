extends Area3D

## Campaign-only Behemoth Boss (Frontier finale: frontier_the_coalition).
## Moves continuously along rail track waypoints with coupled armored cars.
## Never registered in Skirmish build catalogs (INV-ROSTER-01).
signal boss_defeated

const Builder = preload("res://source/match/campaign/bosses/BehemothMeshBuilder.gd")
const GLB_PATH = "res://assets/models/frontier/behemoth/IronAnvilWarTrain.glb"

var type: String = "IronAnvilWarTrain"
var player = null
var color: Color:
	get:
		return player.color if player != null and "color" in player else Color(0.92, 0.25, 0.20)
var hp_max: float = 2000.0
var hp: float = 2000.0:
	set(value):
		hp = maxf(0.0, float(value))
		if hp <= 0.0 and not _dead:
			die()
var shields_max: float = 0.0
var shields: float = 0.0
var radius: float = 3.8
var sight_range = 24.0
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
var diverted: bool = false
var global_position_yless: Vector3:
	get:
		return global_position * Vector3(1, 0, 1)

var _dead := false
var _match = null
var _flak_turret: Node3D = null
var _howitzer_turret: Node3D = null
var _flak_cd: float = 0.8
var _howitzer_cd: float = 2.4


class TrainCar:
	extends Area3D
	var type: String = "TrainCar"
	var car_id: String = ""
	var car_role: String = "flak"
	var player = null
	var color: Color:
		get:
			return player.color if player != null and "color" in player else Color(0.92, 0.25, 0.20)
	var hp_max: float = 400.0
	var hp: float = 400.0:
		set(value):
			hp = maxf(0.0, float(value))
			if hp <= 0.0:
				visible = false
				collision_layer = 0
	var radius: float = 2.6
	var sight_range = null
	var movement_speed: float = 0.0
	var attack_range = null
	var movement_domain: int = Constants.Match.Navigation.Domain.TERRAIN
	var global_position_yless: Vector3:
		get:
			return global_position * Vector3(1, 0, 1)

	func _ready() -> void:
		add_to_group("units")
		add_to_group("campaign_bosses")
		add_to_group("adversary_units")
		collision_layer = 2
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(2.9, 2.4, 5.8)
		cs.shape = box
		cs.position.y = 1.2
		add_child(cs)

	func combat_domain():
		return Constants.Match.Navigation.Domain.TERRAIN

	func receive_damage(_source, amount: float, _point = null, _weapon = {}) -> void:
		if hp <= 0.0 or amount <= 0.0:
			return
		hp -= amount

	func receive_weapon_hit(source) -> void:
		var rules = load("res://source/match/combat/CombatRules.gd")
		receive_damage(source, rules.damage(source, self))

	func receive_shot(shot, point = null, share: float = 1.0, presentation_weapon: Dictionary = {}) -> void:
		var rules = load("res://source/match/combat/CombatRules.gd")
		receive_damage(shot.feedback_source(), rules.damage_from(shot, self) * share, point, presentation_weapon)


func _ready() -> void:
	name = "IronAnvilWarTrain"
	add_to_group("units")
	add_to_group("campaign_bosses")
	add_to_group("adversary_units")
	collision_layer = 2
	_match = find_parent("Match")
	rail_center = global_position
	_build_collider()
	var car_tpl := _build_geometry()
	_spawn_cars(car_tpl)
	Builder.ensure_subtree_vertex_colors(self, Color(0.84, 0.72, 0.62, 1.0))


func _build_collider() -> void:
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(3.4, 3.0, 8.2)
	cs.shape = box
	cs.position.y = 1.5
	add_child(cs)
	var tgt: Node = Builder.make_targetability(radius)
	add_child(tgt)


func _build_geometry() -> Node3D:
	var geo := Builder.instantiate_glb(GLB_PATH, "frontier")
	geo.name = "Geometry"
	add_child(geo)
	_flak_turret = geo.find_child("FlakTurret", true, false)
	_howitzer_turret = geo.find_child("HowitzerTurret", true, false)
	return Builder.extract_part(geo, "ArmoredCarTemplate")


func _spawn_cars(car_tpl: Node3D) -> void:
	cars.clear()
	var roles := ["flak", "howitzer", "drone", "reactor"]
	for i in roles.size():
		var car := TrainCar.new()
		car.name = "ArmoredCar_%d" % i
		car.car_id = "car-%d" % i
		car.car_role = roles[i]
		car.player = player
		car.position = Vector3(0, 0, float(i + 1) * 7.0)
		add_child(car)
		if car_tpl != null:
			car.add_child(Builder.duplicate_part(car_tpl, "CarMesh"))
		cars.append(car)
	if car_tpl != null:
		car_tpl.queue_free()


func divert_to_mine_canyon() -> void:
	if diverted:
		return
	diverted = true
	rail_radius = 18.0
	receive_damage(self, 350.0, global_position, {"kind": "explosive"})


func _physics_process(delta: float) -> void:
	if _dead or hp <= 0.0:
		return
	var speed_scale := 1.0 if _live_car_count() > 0 else 0.75
	rail_angle = fmod(rail_angle + delta * 0.22 * speed_scale, TAU)
	var next_x := rail_center.x + cos(rail_angle) * rail_radius
	var next_z := rail_center.z + sin(rail_angle) * rail_radius
	var next_y := 0.0
	if _match != null and _match.map != null:
		next_y = _match.map.height_at(Vector2(next_x, next_z))
	global_position = Vector3(next_x, next_y, next_z)
	rotation.y = -rail_angle
	_tick_turrets(delta)


func _live_car_count() -> int:
	var c := 0
	for car in cars:
		if is_instance_valid(car) and car.hp > 0.0:
			c += 1
	return c


func _tick_turrets(delta: float) -> void:
	if _match == null or _match.battlefield == null or player == null:
		return
	_flak_cd = maxf(0.0, _flak_cd - delta)
	_howitzer_cd = maxf(0.0, _howitzer_cd - delta)
	var target: Node = null
	for u in _match.battlefield.nearby_units(global_position_yless, attack_range):
		if is_instance_valid(u) and not u.is_queued_for_deletion() and u.hp != null and u.hp > 0.0 and u.player != null and not u.player.is_allied_with(player):
			target = u
			break
	if target == null:
		return
	var dir: Vector3 = (target.global_position_yless - global_position_yless)
	var aim := atan2(dir.x, dir.z) - rotation.y
	if is_instance_valid(_flak_turret):
		_flak_turret.rotation.y = aim
	if is_instance_valid(_howitzer_turret):
		_howitzer_turret.rotation.y = aim
	if _flak_cd <= 0.0:
		_flak_cd = 1.2
		target.receive_damage(self, 16.0, target.global_position, {"kind": "ballistic"})
	if _howitzer_cd <= 0.0:
		_howitzer_cd = 3.2
		target.receive_damage(self, attack_damage, target.global_position, {"kind": "explosive"})


func receive_damage(_source, amount: float, _point = null, _weapon = {}) -> void:
	if _dead or amount <= 0.0:
		return
	hp -= amount


func receive_weapon_hit(source) -> void:
	var rules = load("res://source/match/combat/CombatRules.gd")
	receive_damage(source, rules.damage(source, self))


func receive_shot(shot, point = null, share: float = 1.0, presentation_weapon: Dictionary = {}) -> void:
	var rules = load("res://source/match/combat/CombatRules.gd")
	receive_damage(shot.feedback_source(), rules.damage_from(shot, self) * share, point, presentation_weapon)


func combat_domain():
	return Constants.Match.Navigation.Domain.TERRAIN


func capture_boss_parts() -> Array:
	var out: Array = [
		{
			"id": "locomotive",
			"hp": hp,
			"rail_angle": rail_angle,
			"position": global_position,
			"diverted": diverted,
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
			diverted = bool(p.get("diverted", diverted))
			rail_radius = 18.0 if diverted else 28.0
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
