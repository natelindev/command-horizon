extends Area3D

## Campaign-only Behemoth Boss (Helix finale: helix_severance).
## Never registered in Skirmish build catalogs (INV-ROSTER-01).
signal boss_defeated

const Builder = preload("res://source/match/campaign/bosses/BehemothMeshBuilder.gd")
const GLB_PATH = "res://assets/models/helix/behemoth/HexapodArbiter.glb"

var type: String = "HexapodArbiter"
var player = null
var color: Color:
	get:
		return player.color if player != null and "color" in player else Color(0.92, 0.25, 0.20)
var hp_max: float = 2200.0
var hp: float = 2200.0:
	set(value):
		hp = maxf(0.0, float(value))
		if hp <= 0.0 and not _dead:
			die()
var shields_max: float = 600.0
var shields: float = 600.0
var radius: float = 4.4
var sight_range = 24.0
var movement_speed: float = 1.6
var attack_damage = 42.0
var attack_range = 16.0
var attack_interval = 2.2
var movement_domain: int = Constants.Match.Navigation.Domain.TERRAIN
var attack_domains = [Constants.Match.Navigation.Domain.TERRAIN]
var subsystems: Array = []
var patrol_center: Vector3 = Vector3.ZERO
var patrol_angle: float = 0.0
var global_position_yless: Vector3:
	get:
		return global_position * Vector3(1, 0, 1)

var _dead := false
var _match = null
var _shield_ring: Node3D = null
var _cannon_cd: float = 1.5
var _drone_cd: float = 14.0
var _emp_cd: float = 18.0


class ArbiterSubsystem:
	extends Area3D
	var type: String = "ArbiterSubsystem"
	var subsystem_id: String = ""
	var player = null
	var color: Color:
		get:
			return player.color if player != null and "color" in player else Color(0.92, 0.25, 0.20)
	var hp_max: float = 320.0
	var hp: float = 320.0:
		set(value):
			hp = maxf(0.0, float(value))
			if hp <= 0.0:
				visible = false
				collision_layer = 0
				set_physics_process(false)
				set_process(false)
			else:
				visible = true
				collision_layer = 2
				set_physics_process(true)
				set_process(true)
	var radius: float = 1.1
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
		box.size = Vector3(1.6, 1.4, 1.6)
		cs.shape = box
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
	name = "HexapodArbiter"
	add_to_group("units")
	add_to_group("campaign_bosses")
	add_to_group("adversary_units")
	collision_layer = 2
	_match = find_parent("Match")
	patrol_center = global_position
	_build_collider()
	var sub_tpl := _build_geometry()
	_spawn_subsystems(sub_tpl)
	Builder.ensure_subtree_vertex_colors(self, Color(0.76, 0.84, 0.90, 1.0))


func _build_collider() -> void:
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = radius
	cyl.height = 4.6
	cs.shape = cyl
	cs.position.y = 2.3
	add_child(cs)
	var tgt: Node = Builder.make_targetability(radius)
	add_child(tgt)


func _build_geometry() -> Node3D:
	var geo := Builder.instantiate_glb(GLB_PATH, "helix")
	geo.name = "Geometry"
	add_child(geo)
	_shield_ring = geo.find_child("ArbiterShieldRing", true, false)
	return Builder.extract_part(geo, "SubsystemHousingTemplate")


func _spawn_subsystems(sub_tpl: Node3D) -> void:
	subsystems.clear()
	var specs := [
		["left_cannon", Vector3(-2.1, 3.6, -1.2)],
		["right_drone_bay", Vector3(2.1, 3.6, -1.2)],
		["shield_generator", Vector3(0.0, 4.1, 1.5)],
		["emp_oscillator", Vector3(0.0, 1.5, 0.0)],
	]
	for spec in specs:
		var sub := ArbiterSubsystem.new()
		sub.name = "Subsystem_" + spec[0]
		sub.subsystem_id = spec[0]
		sub.player = player
		sub.position = spec[1]
		add_child(sub)
		if sub_tpl != null:
			sub.add_child(Builder.duplicate_part(sub_tpl, "HousingMesh"))
		subsystems.append(sub)
	if sub_tpl != null:
		sub_tpl.queue_free()


func has_live_subsystem(sub_id: String) -> bool:
	for sub in subsystems:
		if is_instance_valid(sub) and not sub.is_queued_for_deletion() and sub.hp > 0.0 and sub.subsystem_id == sub_id:
			return true
	return false


func _physics_process(delta: float) -> void:
	if _dead or hp <= 0.0:
		return
	if is_instance_valid(_shield_ring):
		_shield_ring.rotation.y = fmod(_shield_ring.rotation.y + delta * (1.4 if has_live_subsystem("shield_generator") else 0.15), TAU)
	# Patrol gently along arena ring
	patrol_angle = fmod(patrol_angle + delta * 0.12, TAU)
	var nx := patrol_center.x + cos(patrol_angle) * 8.0
	var nz := patrol_center.z + sin(patrol_angle) * 8.0
	var ny := patrol_center.y
	if _match != null and _match.map != null:
		ny = _match.map.height_at(Vector2(nx, nz))
	global_position = Vector3(nx, ny, nz)
	rotation.y = -patrol_angle

	# Shield generator subsystem regen
	if has_live_subsystem("shield_generator") and shields < shields_max:
		shields = minf(shields_max, shields + 24.0 * delta)
	# Left cannon subsystem fire
	if has_live_subsystem("left_cannon"):
		_tick_cannon(delta)
	# Right drone bay subsystem escort spawns
	if has_live_subsystem("right_drone_bay"):
		_tick_drone_bay(delta)
	# EMP oscillator subsystem pulse
	if has_live_subsystem("emp_oscillator"):
		_tick_emp_pulse(delta)


func _tick_cannon(delta: float) -> void:
	_cannon_cd = maxf(0.0, _cannon_cd - delta)
	if _cannon_cd > 0.0 or _match == null or _match.battlefield == null or player == null:
		return
	for u in _match.battlefield.nearby_units(global_position_yless, attack_range):
		if is_instance_valid(u) and not u.is_queued_for_deletion() and u.hp != null and u.hp > 0.0 and u.player != null and not u.player.is_allied_with(player):
			u.receive_damage(self, attack_damage, u.global_position, {"kind": "energy", "id": "ion_disruptor"})
			_cannon_cd = attack_interval
			return


func _tick_drone_bay(delta: float) -> void:
	_drone_cd = maxf(0.0, _drone_cd - delta)
	if _drone_cd > 0.0 or _match == null or player == null:
		return
	_drone_cd = 18.0
	if player.live_units().size() >= 28:
		return
	var sc_path: String = load("res://source/match/FactionCatalog.gd").scene_path("helix", "CombatRobot")
	if ResourceLoader.exists(sc_path):
		var unit: Node = load(sc_path).instantiate()
		var offset := Vector3(cos(patrol_angle) * 5.0, 0.0, sin(patrol_angle) * 5.0)
		var gpos: Vector3 = _match.map.ground_point(Vector2(global_position.x + offset.x, global_position.z + offset.z)) if _match.map != null else global_position + offset
		_match._setup_and_spawn_unit(unit, Transform3D(Basis(), gpos), player, false)


func _tick_emp_pulse(delta: float) -> void:
	_emp_cd = maxf(0.0, _emp_cd - delta)
	if _emp_cd > 0.0 or _match == null or _match.battlefield == null or player == null:
		return
	_emp_cd = 20.0
	for u in _match.battlefield.nearby_units(global_position_yless, 10.0):
		if is_instance_valid(u) and not u.is_queued_for_deletion() and u.hp != null and u.hp > 0.0 and u.player != null and not u.player.is_allied_with(player):
			u.receive_damage(self, 18.0, u.global_position, {"kind": "energy", "id": "emp_rocket"})
			if u.has_method("apply_slow"):
				u.apply_slow(0.6, 2.5)


func receive_damage(_source, amount: float, _point = null, _weapon = {}) -> void:
	if _dead or amount <= 0.0:
		return
	if shields > 0.0 and has_live_subsystem("shield_generator"):
		var absorbed := minf(shields, amount)
		shields -= absorbed
		amount -= absorbed
	if amount > 0.0:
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
	var out: Array = [{"id": "arbiter_core", "hp": hp, "shields": shields, "patrol_angle": patrol_angle}]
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
			shields = float(p.get("shields", shields))
			patrol_angle = float(p.get("patrol_angle", patrol_angle))
		else:
			for sub in subsystems:
				if is_instance_valid(sub) and not sub.is_queued_for_deletion() and sub.subsystem_id == str(p.get("id", "")):
					sub.hp = float(p.get("hp", sub.hp))


func die() -> void:
	if _dead:
		return
	_dead = true
	hp = 0.0
	boss_defeated.emit()
	queue_free()
