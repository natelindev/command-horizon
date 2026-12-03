extends Area3D

## Campaign-only Behemoth Boss (Bastion finale: command_horizon).
## Never registered in Skirmish build catalogs (INV-ROSTER-01).
signal boss_defeated

const Builder = preload("res://source/match/campaign/bosses/BehemothMeshBuilder.gd")
const GLB_PATH = "res://assets/models/bastion/behemoth/ApexPrismCitadel.glb"

var type: String = "ApexPrismCitadel"
var player = null
var color: Color:
	get:
		return player.color if player != null and "color" in player else Color(0.92, 0.25, 0.20)
var hp_max: float = 1800.0
var hp: float = 1800.0:
	set(value):
		hp = maxf(0.0, float(value))
		if hp <= 0.0 and not _dead:
			die()
var shields_max: float = 1200.0
var shields: float = 1200.0
var radius: float = 4.2
var sight_range = 24.0
var movement_speed: float = 0.0
var attack_damage = 38.0
var attack_range = 18.0
var attack_interval = 2.4
var movement_domain: int = Constants.Match.Navigation.Domain.TERRAIN
var attack_domains = [Constants.Match.Navigation.Domain.TERRAIN]
var cooling_stations: Array = []
var sweep_timer: float = 50.0
var sweep_phase: String = "idle"  # "idle" -> "telegraph" (4s) -> "firing" (5s)
var sweep_phase_left: float = 0.0
var sweep_angle: float = 0.0
var global_position_yless: Vector3:
	get:
		return global_position * Vector3(1, 0, 1)

var _dead := false
var _match = null
var _crown: Node3D = null
var _attack_cd: float = 1.2
var _beam_mesh: MeshInstance3D = null
var _beam_mat: StandardMaterial3D = null
var _sweep_tick_accum: float = 0.0


class CoolingStation:
	extends Area3D
	var type: String = "CoolingStation"
	var station_id: String = ""
	var player = null
	var color: Color:
		get:
			return player.color if player != null and "color" in player else Color(0.92, 0.25, 0.20)
	var hp_max: float = 250.0
	var hp: float = 250.0:
		set(value):
			hp = maxf(0.0, float(value))
			if hp <= 0.0:
				visible = false
				collision_layer = 0
	var radius: float = 1.3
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
		var cyl := CylinderShape3D.new()
		cyl.radius = radius
		cyl.height = 3.0
		cs.shape = cyl
		cs.position.y = 1.5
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
	name = "ApexPrismCitadel"
	add_to_group("units")
	add_to_group("campaign_bosses")
	add_to_group("adversary_units")
	collision_layer = 2
	_match = find_parent("Match")
	_build_collider()
	var pylon_tpl := _build_geometry()
	_spawn_cooling_stations(pylon_tpl)
	_build_sweep_beam()
	Builder.ensure_subtree_vertex_colors(self, Color(0.84, 0.76, 0.68, 1.0))


func _build_collider() -> void:
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = radius
	cyl.height = 6.5
	cs.shape = cyl
	cs.position.y = 3.25
	add_child(cs)
	var tgt: Node = Builder.make_targetability(radius)
	add_child(tgt)


func _build_geometry() -> Node3D:
	var geo := Builder.instantiate_glb(GLB_PATH, "bastion")
	geo.name = "Geometry"
	add_child(geo)
	_crown = geo.find_child("CitadelCrown", true, false)
	return Builder.extract_part(geo, "CoolingPylonTemplate")


func _spawn_cooling_stations(pylon_tpl: Node3D) -> void:
	cooling_stations.clear()
	var offsets := [Vector3(-7.0, 0, 0), Vector3(7.0, 0, 0), Vector3(0, 0, -7.0)]
	for i in offsets.size():
		var st := CoolingStation.new()
		st.name = "CoolingStation_%d" % i
		st.station_id = "cooling-%d" % i
		st.player = player
		st.position = offsets[i]
		add_child(st)
		if pylon_tpl != null:
			var mesh_node := Builder.duplicate_part(pylon_tpl, "PylonMesh")
			st.add_child(mesh_node)
		cooling_stations.append(st)
	if pylon_tpl != null:
		pylon_tpl.queue_free()


func _build_sweep_beam() -> void:
	_beam_mesh = MeshInstance3D.new()
	_beam_mesh.name = "PrismSweepBeam"
	var box := BoxMesh.new()
	box.size = Vector3(4.0, 0.25, 20.0)
	_beam_mesh.mesh = Builder.ensure_mesh_vertex_colors(box, Color(0.92, 0.56, 0.40, 1.0))
	_beam_mat = StandardMaterial3D.new()
	_beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_beam_mat.albedo_color = Color(1.0, 0.55, 0.15, 0.45)
	_beam_mat.emission_enabled = true
	_beam_mat.emission = Color(1.0, 0.55, 0.15)
	_beam_mesh.material_override = _beam_mat
	_beam_mesh.visible = false
	add_child(_beam_mesh)


func active_cooling_count() -> int:
	var count := 0
	for st in cooling_stations:
		if is_instance_valid(st) and not st.is_queued_for_deletion() and st.hp > 0.0:
			count += 1
	return count


func _physics_process(delta: float) -> void:
	if _dead or hp <= 0.0:
		return
	if is_instance_valid(_crown):
		_crown.rotation.y = fmod(_crown.rotation.y + delta * (1.8 if sweep_phase == "firing" else 0.5), TAU)
	var live_cooling := active_cooling_count()
	if live_cooling > 0 and shields < shields_max:
		shields = minf(shields_max, shields + 25.0 * float(live_cooling) * delta)
	_tick_sweep_laser(delta)
	_tick_turret_fire(delta)


func _tick_sweep_laser(delta: float) -> void:
	if sweep_phase == "idle":
		sweep_timer += delta
		if sweep_timer >= 75.0:
			sweep_timer = 0.0
			sweep_phase = "telegraph"
			sweep_phase_left = 4.0
			sweep_angle = _choose_sweep_start_angle()
			_update_beam_visual(false)
	elif sweep_phase == "telegraph":
		sweep_phase_left -= delta
		_update_beam_visual(false)
		if sweep_phase_left <= 0.0:
			sweep_phase = "firing"
			sweep_phase_left = 5.0
			_sweep_tick_accum = 0.0
			_update_beam_visual(true)
	elif sweep_phase == "firing":
		sweep_phase_left -= delta
		sweep_angle = fmod(sweep_angle + delta * 0.42, TAU)
		_update_beam_visual(true)
		_sweep_tick_accum += delta
		if _sweep_tick_accum >= 0.25:
			_sweep_tick_accum = 0.0
			_apply_beam_damage(0.25)
		if sweep_phase_left <= 0.0:
			sweep_phase = "idle"
			if is_instance_valid(_beam_mesh):
				_beam_mesh.visible = false


func _choose_sweep_start_angle() -> float:
	if _match != null and _match.battlefield != null:
		for u in _match.battlefield.nearby_units(global_position_yless, 22.0):
			if is_instance_valid(u) and u.player != null and player != null and not u.player.is_allied_with(player):
				var dir: Vector3 = u.global_position_yless - global_position_yless
				return atan2(dir.x, dir.z) - 0.35
	return 0.0


func _update_beam_visual(firing: bool) -> void:
	if not is_instance_valid(_beam_mesh) or DisplayServer.get_name() == "headless":
		return
	_beam_mesh.visible = true
	var dir := Vector3(sin(sweep_angle), 0.0, cos(sweep_angle))
	_beam_mesh.position = dir * 10.0 + Vector3.UP * 0.35
	_beam_mesh.rotation.y = sweep_angle
	if firing:
		_beam_mat.albedo_color = Color(0.45, 0.96, 1.0, 0.80)
		_beam_mat.emission = Color(0.55, 0.96, 1.0)
	else:
		_beam_mat.albedo_color = Color(1.0, 0.48, 0.14, 0.42)
		_beam_mat.emission = Color(1.0, 0.42, 0.10)


func _apply_beam_damage(dt: float) -> void:
	if _match == null or _match.battlefield == null or player == null:
		return
	var origin := global_position_yless
	var dir := Vector3(sin(sweep_angle), 0.0, cos(sweep_angle))
	var tip := origin + dir * 20.0
	for u in _match.battlefield.nearby_units(origin, 22.0):
		if not is_instance_valid(u) or u.is_queued_for_deletion() or u.hp <= 0.0:
			continue
		if u.player == null or u.player.is_allied_with(player):
			continue
		var p: Vector3 = Vector3(u.global_position.x, 0.0, u.global_position.z)
		var closest: Vector3 = Geometry3D.get_closest_point_to_segment(p, origin, tip)
		if closest.distance_to(p) <= 2.0 + float(u.radius if u.radius != null else 0.5):
			u.receive_damage(self, 56.0 * dt, u.global_position, {"kind": "energy", "id": "prism_beam"})


func _tick_turret_fire(delta: float) -> void:
	_attack_cd = maxf(0.0, _attack_cd - delta)
	if _attack_cd > 0.0 or _match == null or _match.battlefield == null or player == null:
		return
	for u in _match.battlefield.nearby_units(global_position_yless, attack_range):
		if (
			is_instance_valid(u)
			and not u.is_queued_for_deletion()
			and u.hp != null
			and u.hp > 0.0
			and u.player != null
			and not u.player.is_allied_with(player)
		):
			u.receive_damage(self, attack_damage, u.global_position, {"kind": "energy", "id": "prism_beam"})
			_attack_cd = attack_interval
			return


func receive_damage(_source, amount: float, _point = null, _weapon = {}) -> void:
	if _dead or amount <= 0.0:
		return
	if shields > 0.0:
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
	var out: Array = [
		{
			"id": "citadel_core",
			"hp": hp,
			"shields": shields,
			"sweep_timer": sweep_timer,
			"sweep_phase": sweep_phase,
		}
	]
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
			sweep_timer = float(p.get("sweep_timer", sweep_timer))
			sweep_phase = str(p.get("sweep_phase", sweep_phase))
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
