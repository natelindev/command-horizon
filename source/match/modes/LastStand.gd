extends "res://source/match/Skirmish.gd"

## Last Stand Holdout Mode (Solo & 2P Co-op) on 3 Ring Maps.
## 90s Day/Night cycles, 10 Waves + Wave 10 double-Behemoth, Central Signal Tower.
## Zero camera shake (INV-CAM-01); blocks pause exploit in 2P co-op.

const DEFAULT_SCORE_PATH: String = "user://last_stand_scores.json"
const BOSS_SCENES := [
	"res://source/match/campaign/bosses/ApexPrismCitadel.gd",
	"res://source/match/campaign/bosses/HexapodArbiter.gd",
]

var phase_duration: float = 90.0
var max_waves: int = 10
var phase_name: String = "Day"
var phase_elapsed: float = 0.0
var current_wave: int = 1
var coop_mode: bool = false
var score_path: String = DEFAULT_SCORE_PATH
var signal_tower: Node3D = null
var active_wave_vectors: Array = []
var behemoth_count: int = 0
var _active_crates: Array = []
var _active_behemoths: Array = []
var _wave_markers: Array = []
var _wave_raiders: Array = []
var _base_sun_energy: float = 1.15
var _base_sun_color: Color = Color.WHITE
var _base_ambient_energy: float = 0.75
var _base_ambient_color: Color = Color(0.75, 0.82, 0.90)


class SignalTowerNode:
	extends Area3D
	signal hp_changed
	var type: String = "SignalTower"
	var player = null
	var color: Color = Color(0.25, 0.75, 0.95)
	var hp_max: float = 1500.0
	var hp: float = 1500.0:
		set(value):
			hp = maxf(0.0, float(value))
			hp_changed.emit()
	var radius: float = 3.2
	var sight_range = 18.0
	var movement_speed: float = 0.0
	var attack_range = null
	var interactive: bool = true
	var invulnerable: bool = false
	var signature = null
	var air = null
	var plasma_shield = null
	var permanent_scrap_rank: int = 0
	var movement_domain: int = Constants.Match.Navigation.Domain.TERRAIN
	var attack_domains: Array = []
	var global_position_yless: Vector3:
		get:
			return global_position * Vector3(1, 0, 1)

	func _enter_tree() -> void:
		var game = find_parent("Match")
		if game != null:
			if game.has_method("invalidate_unit_registry"):
				game.invalidate_unit_registry()
			if game.has_method("invalidate_vision_registry"):
				game.invalidate_vision_registry()

	func _ready() -> void:
		add_to_group("units")
		add_to_group("vision_sources")
		add_to_group("campaign_bosses")
		collision_layer = 2
		var cs := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = radius
		cyl.height = 7.5
		cs.shape = cyl
		cs.position.y = 3.75
		add_child(cs)
		var tgt_scene = load("res://source/match/units/traits/Targetability.tscn")
		if tgt_scene != null:
			var tgt = tgt_scene.instantiate()
			tgt.radius = radius
			add_child(tgt)
		var game = find_parent("Match")
		if game != null:
			if game.has_method("invalidate_unit_registry"):
				game.invalidate_unit_registry()
			if game.has_method("invalidate_vision_registry"):
				game.invalidate_vision_registry()

	func combat_domain() -> int:
		return Constants.Match.Navigation.Domain.TERRAIN

	func is_dead() -> bool:
		return hp <= 0.0

	func can_take_damage() -> bool:
		return hp > 0.0

	func is_constructed() -> bool:
		return true

	func receive_damage(_source, amount: float, _point = null, _weapon = {}) -> void:
		if hp <= 0.0 or not is_finite(amount) or amount <= 0.0:
			return
		hp = maxf(0.0, hp - amount)

	func receive_weapon_hit(source) -> void:
		var rules = load("res://source/match/combat/CombatRules.gd")
		receive_damage(source, rules.damage(source, self))

	func receive_shot(shot, point = null, share: float = 1.0, presentation_weapon: Dictionary = {}) -> void:
		var rules = load("res://source/match/combat/CombatRules.gd")
		receive_damage(shot.feedback_source(), rules.damage_from(shot, self) * share, point, presentation_weapon)


class SupplyCrateNode:
	extends Node3D
	var crate_id: String = ""
	var resource_bonus: int = 120


static func launch_solo(tree: SceneTree, map_path: String, opts: Dictionary = {}) -> Node:
	return _launch_internal(tree, map_path, false, opts)


static func launch_coop(tree: SceneTree, map_path: String, opts: Dictionary = {}) -> Node:
	return _launch_internal(tree, map_path, true, opts)


static func _launch_internal(tree: SceneTree, map_path: String, is_coop: bool, opts: Dictionary) -> Node:
	if tree == null:
		return null
	tree.paused = false
	var settings = load("res://source/data-model/MatchSettings.gd").new()
	settings.skirmish = true
	settings.mission_id = ""
	settings.advanced_start = true
	settings.battlefield_events = false
	settings.map_path = map_path
	var player_cls = load("res://source/data-model/PlayerSettings.gd")
	var constants = tree.root.get_node_or_null("Constants")

	var p1 = player_cls.new()
	p1.controller = constants.PlayerType.HUMAN if constants != null else 0
	p1.spawn_index = 0
	p1.faction = str(opts.get("faction", "bastion"))
	p1.team = 0
	p1.color = constants.Player.COLORS[0] if constants != null else Color(0.2, 0.55, 0.95)
	settings.players.append(p1)

	if is_coop:
		var p2 = player_cls.new()
		p2.controller = constants.PlayerType.SIMPLE_CLAIRVOYANT_AI if constants != null else 1
		p2.spawn_index = 1
		p2.faction = str(opts.get("coop_faction", "helix"))
		p2.team = 0
		p2.color = constants.Player.COLORS[2] if constants != null else Color(0.2, 0.85, 0.55)
		settings.players.append(p2)

	var ai = player_cls.new()
	ai.controller = constants.PlayerType.SIMPLE_CLAIRVOYANT_AI if constants != null else 1
	ai.spawn_index = 2 if is_coop else 1
	ai.faction = str(opts.get("enemy_faction", "frontier"))
	ai.team = 1
	ai.difficulty = 2
	ai.color = constants.Player.COLORS[1] if constants != null else Color(0.9, 0.25, 0.25)
	settings.players.append(ai)

	var game: Node = load("res://source/match/modes/LastStand.tscn").instantiate()
	game.settings = settings
	game.map = load(map_path).instantiate()
	game.coop_mode = is_coop
	game.score_path = str(opts.get("score_path", DEFAULT_SCORE_PATH))
	var saves = tree.root.get_node_or_null("SaveManager")
	if saves != null and "autosaves_enabled" in saves:
		saves.autosaves_enabled = false
	tree.root.add_child(game)
	tree.current_scene = game
	return game


func _ready():
	super()
	if coop_mode and get_tree() != null:
		get_tree().paused = false
	_register_coop_humans()
	_capture_base_lighting()
	_spawn_signal_tower()
	_spawn_day_crates()
	active_wave_vectors = _compute_wave_vectors(current_wave)
	_apply_phase_lighting()
	if coop_mode and hud != null and "_pause_button" in hud and is_instance_valid(hud._pause_button):
		hud._pause_button.disabled = true
	var cam = get_node_or_null("IsometricCamera3D")
	if cam != null:
		if "trauma" in cam:
			cam.trauma = 0.0
		if "h_offset" in cam:
			cam.h_offset = 0.0
		if "v_offset" in cam:
			cam.v_offset = 0.0


func _capture_base_lighting() -> void:
	var sun = get_node_or_null("DirectionalLight3D")
	if sun != null:
		_base_sun_energy = maxf(0.1, float(sun.light_energy))
		_base_sun_color = sun.light_color
	var we = get_node_or_null("WorldEnvironment")
	if we != null and we.environment != null:
		_base_ambient_energy = maxf(0.1, float(we.environment.ambient_light_energy))
		_base_ambient_color = we.environment.ambient_light_color


func _apply_phase_lighting() -> void:
	var is_night: bool = phase_name == "Night"
	var sun = get_node_or_null("DirectionalLight3D")
	if sun != null:
		sun.light_energy = _base_sun_energy * (0.42 if is_night else 1.08)
		sun.light_color = Color(0.55, 0.68, 0.95) if is_night else _base_sun_color
	var we = get_node_or_null("WorldEnvironment")
	if we != null and we.environment != null:
		we.environment.ambient_light_energy = _base_ambient_energy * (0.50 if is_night else 1.1)
		we.environment.ambient_light_color = Color(0.28, 0.36, 0.58) if is_night else _base_ambient_color


func _register_coop_humans() -> void:
	for p in get_cached_group("players"):
		if "team" in p and p.team == 0:
			p.add_to_group("human_players")


func _is_tower_spot_clear(pt: Vector2, tower_radius: float, max_slope: float = 0.25) -> bool:
	if map != null and "size" in map:
		var margin: float = 16.0
		if pt.x < margin or pt.y < margin or pt.x > float(map.size.x) - margin or pt.y > float(map.size.y) - margin:
			return false
	var h: float = map.height_at(pt) if (map != null and map.has_method("height_at")) else 0.0
	if not is_finite(h) or h < 0.0:
		return false
	if map != null and map.has_method("height_at"):
		var probes: Array[Vector2] = [
			Vector2(3.5, 0.0), Vector2(-3.5, 0.0),
			Vector2(0.0, 3.5), Vector2(0.0, -3.5),
		]
		for off in probes:
			var nh: float = map.height_at(pt + off)
			if not is_finite(nh) or nh < 0.0 or absf(nh - h) > max_slope:
				return false
	var min_clear: float = tower_radius + 1.5
	if get_tree() != null:
		for grp in ["sight_blockers", "movement_obstacles"]:
			for node in get_tree().get_nodes_in_group(grp):
				if not is_instance_valid(node):
					continue
				var pos: Vector3 = node.global_position
				var r: float = float(node.get("radius")) if "radius" in node else 1.5
				if Vector2(pos.x, pos.z).distance_to(pt) < r + min_clear:
					return false
	if map != null and "interior_obstacles" in map:
		for obs in map.interior_obstacles:
			if obs is Dictionary:
				var c = obs.get("center", obs.get("position", null))
				if c is Vector2:
					var r: float = float(obs.get("radius", 2.0))
					if c.distance_to(pt) < r + min_clear:
						return false
				elif c is Vector3:
					var r: float = float(obs.get("radius", 2.0))
					if Vector2(c.x, c.z).distance_to(pt) < r + min_clear:
						return false
	return true


func _find_clear_tower_position(base_center: Vector2, tower_radius: float) -> Vector3:
	var radii: Array[float] = [6.0, 9.0, 12.0, 16.0, 20.0, 24.0, 28.0, 34.0]
	var dirs: Array[Vector2] = [
		Vector2(1.0, 0.0), Vector2(0.0, 1.0), Vector2(-1.0, 0.0), Vector2(0.0, -1.0),
		Vector2(0.7071, 0.7071), Vector2(-0.7071, 0.7071),
		Vector2(0.7071, -0.7071), Vector2(-0.7071, -0.7071),
	]
	for max_slope in [0.25, 0.65]:
		if _is_tower_spot_clear(base_center, tower_radius, max_slope):
			var cy: float = map.height_at(base_center) if (map != null and map.has_method("height_at")) else 0.0
			return Vector3(base_center.x, cy, base_center.y)
		for rad in radii:
			for d in dirs:
				var cand: Vector2 = base_center + d * rad
				if _is_tower_spot_clear(cand, tower_radius, max_slope):
					var hy: float = map.height_at(cand) if (map != null and map.has_method("height_at")) else 0.0
					return Vector3(cand.x, hy, cand.y)
	var fallback_y: float = map.height_at(base_center) if (map != null and map.has_method("height_at")) else 0.0
	return Vector3(base_center.x, maxf(0.0, fallback_y), base_center.y)


func _spawn_signal_tower() -> void:
	var base_center := Vector2(112.0, 112.0)
	if map != null and "size" in map:
		base_center = Vector2(float(map.size.x) * 0.5, float(map.size.y) * 0.5)
	signal_tower = SignalTowerNode.new()
	var center: Vector3 = _find_clear_tower_position(base_center, signal_tower.radius)
	signal_tower.name = "CentralSignalTower"
	var owner_player = _get_human_player()
	if owner_player == null:
		for p in get_cached_group("players"):
			if "team" in p and p.team == 0:
				owner_player = p
				break
	signal_tower.player = owner_player
	if owner_player != null and "color" in owner_player:
		signal_tower.color = owner_player.color
	signal_tower.position = center
	var mesh_inst := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.4
	cyl.bottom_radius = 2.4
	cyl.height = 7.5
	mesh_inst.mesh = cyl
	mesh_inst.position = Vector3(0.0, 3.75, 0.0)
	signal_tower.add_child(mesh_inst)
	if map != null:
		map.add_child(signal_tower)
	else:
		add_child(signal_tower)


func _clear_crates() -> void:
	for c in _active_crates:
		if is_instance_valid(c) and not c.is_queued_for_deletion():
			c.queue_free()
	_active_crates.clear()


func _spawn_day_crates() -> void:
	_clear_crates()
	var base_pos: Vector3 = signal_tower.global_position if is_instance_valid(signal_tower) else Vector3(112.0, 0.0, 112.0)
	var offsets: Array[Vector3] = [
		Vector3(-18.0, 0.0, -14.0),
		Vector3(18.0, 0.0, -14.0),
		Vector3(-18.0, 0.0, 14.0),
		Vector3(18.0, 0.0, 14.0),
	]
	for i in offsets.size():
		var crate := SupplyCrateNode.new()
		crate.name = "DayCrate_%d_%d" % [current_wave, i]
		crate.crate_id = crate.name
		var box_inst := MeshInstance3D.new()
		var box_mesh := BoxMesh.new()
		box_mesh.size = Vector3(1.2, 0.9, 1.2)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.92, 0.72, 0.25)
		mat.emission_enabled = true
		mat.emission = Color(0.85, 0.60, 0.15)
		mat.emission_energy_multiplier = 0.45
		box_mesh.material = mat
		box_inst.mesh = box_mesh
		box_inst.position.y = 0.45
		crate.add_child(box_inst)
		var p: Vector3 = base_pos + offsets[i]
		if map != null and map.has_method("height_at"):
			p.y = map.height_at(Vector2(p.x, p.z))
		crate.position = p
		if map != null:
			map.add_child(crate)
		else:
			add_child(crate)
		_active_crates.append(crate)


func get_active_crates() -> Array:
	var live: Array = []
	for c in _active_crates:
		if is_instance_valid(c) and not c.is_queued_for_deletion():
			live.append(c)
	_active_crates = live
	return live


func _physics_process(delta):
	super(delta)
	if finished:
		return
	if is_instance_valid(signal_tower) and signal_tower.hp <= 0.0:
		_finish("Defeat")
		return
	_check_crate_pickups()
	_maintain_wave_raider_orders()
	phase_elapsed += delta
	if phase_elapsed >= phase_duration:
		phase_elapsed = 0.0
		if phase_name == "Day":
			advance_to_night_for_test()
		else:
			if current_wave >= max_waves:
				complete_victory()
			else:
				start_wave(current_wave + 1)


func _check_outcome(_delta) -> void:
	if is_instance_valid(signal_tower) and signal_tower.hp <= 0.0:
		_finish("Defeat")
		return
	var allied_alive: bool = false
	for p in get_cached_group("players"):
		if "team" in p and p.team == 0 and p.has_method("live_units") and not p.live_units().is_empty():
			allied_alive = true
			break
	if not allied_alive and not get_cached_group("players").is_empty():
		_finish("Defeat")


func _check_crate_pickups() -> void:
	if _active_crates.is_empty():
		return
	var team_zero: Array = []
	for p in get_cached_group("players"):
		if "team" in p and p.team == 0:
			team_zero.append(p)
	if team_zero.is_empty():
		return
	for i in range(_active_crates.size() - 1, -1, -1):
		var crate = _active_crates[i]
		if not is_instance_valid(crate) or crate.is_queued_for_deletion():
			_active_crates.remove_at(i)
			continue
		var collected := false
		for p in team_zero:
			if not p.has_method("live_units"):
				continue
			for u in p.live_units():
				if is_instance_valid(u) and u.global_position.distance_squared_to(crate.global_position) <= 12.25:
					p.resource_a = maxi(0, int(p.resource_a) + int(crate.resource_bonus))
					p.resource_b = maxi(0, int(p.resource_b) + 25)
					collected = true
					break
			if collected:
				break
		if collected:
			crate.queue_free()
			_active_crates.remove_at(i)


func advance_to_night_for_test() -> void:
	phase_name = "Night"
	phase_elapsed = 0.0
	active_wave_vectors = _compute_wave_vectors(current_wave)
	_apply_phase_lighting()
	_refresh_wave_markers(true)
	_spawn_wave_raiders(current_wave)


func start_wave(wave_num: int) -> void:
	current_wave = clampi(wave_num, 1, max_waves)
	phase_name = "Day"
	phase_elapsed = 0.0
	_spawn_day_crates()
	active_wave_vectors = _compute_wave_vectors(current_wave)
	_apply_phase_lighting()
	_refresh_wave_markers(false)
	if current_wave >= max_waves:
		_spawn_wave10_behemoths()


func _refresh_wave_markers(ping_minimap: bool) -> void:
	for m in _wave_markers:
		if is_instance_valid(m) and not m.is_queued_for_deletion():
			m.queue_free()
	_wave_markers.clear()
	for vec in active_wave_vectors:
		var origin: Vector3 = vec.get("origin", Vector3.ZERO)
		if map != null and "size" in map:
			origin.x = clampf(origin.x, 8.0, float(map.size.x) - 8.0)
			origin.z = clampf(origin.z, 8.0, float(map.size.y) - 8.0)
			origin.y = map.height_at(Vector2(origin.x, origin.z)) if map.has_method("height_at") else 0.0
		if ping_minimap:
			MatchSignals.combat_danger_ping.emit(origin)
		var marker := MeshInstance3D.new()
		var cone := CylinderMesh.new()
		cone.top_radius = 0.1
		cone.bottom_radius = 1.1
		cone.height = 3.2
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(1.0, 0.28, 0.22, 0.85) if ping_minimap else Color(0.95, 0.65, 0.25, 0.55)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		cone.material = mat
		marker.mesh = cone
		marker.position = origin + Vector3(0.0, 1.6, 0.0)
		if map != null:
			map.add_child(marker)
		else:
			add_child(marker)
		_wave_markers.append(marker)


func objective_text():
	var tower_hp: int = int(signal_tower.hp) if is_instance_valid(signal_tower) else 0
	var tower_max: int = int(signal_tower.hp_max) if is_instance_valid(signal_tower) else 1500
	var time_left: int = maxi(0, ceili(phase_duration - phase_elapsed))
	return (
		"%s · %s %d/%d (%ds) · %s %d/%d"
		% [
			tr(phase_name),
			tr("Wave"),
			current_wave,
			max_waves,
			time_left,
			tr("Tower"),
			tower_hp,
			tower_max,
		]
	)


func _compute_wave_vectors(wave_num: int) -> Array:
	var center: Vector3 = signal_tower.global_position if is_instance_valid(signal_tower) else Vector3(112.0, 0.0, 112.0)
	var dirs: Array[Vector3] = [
		Vector3(1.0, 0.0, 0.0),
		Vector3(-1.0, 0.0, 0.0),
		Vector3(0.0, 0.0, 1.0),
		Vector3(0.0, 0.0, -1.0),
	]
	var count := mini(dirs.size(), 2 + int(wave_num / 4))
	var out: Array = []
	for i in count:
		var d: Vector3 = dirs[i]
		out.append({
			"direction": d,
			"origin": center + d * 70.0,
			"target": center,
		})
	return out


func _enemy_player():
	for p in get_cached_group("players"):
		if "team" in p and p.team == 1:
			return p
	var list := get_cached_group("players")
	return list[-1] if not list.is_empty() else null


func _spawn_wave_raiders(wave_num: int) -> void:
	var enemy = _enemy_player()
	if enemy == null:
		return
	var roles := ["Infantry", "Tank"]
	var spawn_count := mini(4, 1 + int(wave_num / 3))
	var tower_pos: Vector3 = signal_tower.global_position if is_instance_valid(signal_tower) else Vector3(112.0, 0.0, 112.0)
	var attack_move_cls = load("res://source/match/units/actions/AttackMoving.gd")
	for i in spawn_count:
		var vec: Dictionary = active_wave_vectors[i % active_wave_vectors.size()]
		var pt: Vector3 = vec.origin
		if map != null and "size" in map:
			pt.x = clampf(pt.x, 12.0, float(map.size.x) - 12.0)
			pt.z = clampf(pt.z, 12.0, float(map.size.y) - 12.0)
			pt.y = map.height_at(Vector2(pt.x, pt.z)) if map.has_method("height_at") else 0.0
			if map.has_method("height_at") and pt.y < 0.0:
				for step in 8:
					pt = pt.lerp(tower_pos, 0.15)
					pt.y = map.height_at(Vector2(pt.x, pt.z))
					if pt.y >= 0.0:
						break
		var role: String = roles[i % roles.size()]
		var unit = load(Catalog.scene_path(role)).instantiate()
		_setup_and_spawn_unit(unit, Transform3D(Basis(), pt), enemy, false)
		if is_instance_valid(unit):
			unit.set_meta("last_stand_raider", true)
			_wave_raiders.append(unit)
			if attack_move_cls != null and unit.get_node_or_null("Movement") != null:
				unit.action = attack_move_cls.new(tower_pos)


func _maintain_wave_raider_orders() -> void:
	if _wave_raiders.is_empty() or not is_instance_valid(signal_tower):
		return
	var tower_pos: Vector3 = signal_tower.global_position
	var attack_move_cls = load("res://source/match/units/actions/AttackMoving.gd")
	var shooting_cls = load("res://source/match/units/actions/AttackingWhileInRange.gd")
	for i in range(_wave_raiders.size() - 1, -1, -1):
		var u = _wave_raiders[i]
		if not is_instance_valid(u) or u.is_queued_for_deletion() or (u.has_method("is_dead") and u.is_dead()):
			_wave_raiders.remove_at(i)
			continue
		if u.get_node_or_null("Movement") == null:
			continue
		var act = u.action
		if act != null and is_instance_valid(act):
			var scr = act.get_script()
			if scr == shooting_cls:
				continue
			if scr == attack_move_cls and "destination" in act and act.destination.distance_to(tower_pos) <= 3.0:
				continue
		if attack_move_cls != null:
			u.action = attack_move_cls.new(tower_pos)


func _spawn_wave10_behemoths() -> void:
	for b in _active_behemoths:
		if is_instance_valid(b) and not b.is_queued_for_deletion():
			b.queue_free()
	_active_behemoths.clear()
	behemoth_count = 0
	var enemy = _enemy_player()
	var center: Vector3 = signal_tower.global_position if is_instance_valid(signal_tower) else Vector3(112.0, 0.0, 112.0)
	var offsets: Array[Vector3] = [Vector3(-48.0, 0.0, 0.0), Vector3(48.0, 0.0, 0.0)]
	for i in BOSS_SCENES.size():
		var boss_cls = load(BOSS_SCENES[i])
		if boss_cls == null:
			continue
		var boss = boss_cls.new()
		boss.player = enemy
		var p: Vector3 = center + offsets[i]
		if map != null and "size" in map:
			p.x = clampf(p.x, 16.0, float(map.size.x) - 16.0)
			p.z = clampf(p.z, 16.0, float(map.size.y) - 16.0)
			p.y = map.height_at(Vector2(p.x, p.z)) if map.has_method("height_at") else 0.0
		boss.position = p
		if map != null:
			map.add_child(boss)
		else:
			add_child(boss)
		_active_behemoths.append(boss)
		behemoth_count += 1


func complete_victory() -> void:
	_finish("Victory")
	if not coop_mode:
		_persist_solo_high_score()


func _persist_solo_high_score() -> void:
	var records: Dictionary = {"high_score": 0, "waves_cleared": 0, "runs": []}
	if FileAccess.file_exists(score_path):
		var json := JSON.new()
		if json.parse(FileAccess.get_file_as_string(score_path)) == OK and json.data is Dictionary:
			records = json.data
	var tower_hp: int = int(signal_tower.hp) if is_instance_valid(signal_tower) else 0
	var score: int = current_wave * 1000 + tower_hp
	records["high_score"] = maxi(int(records.get("high_score", 0)), score)
	records["waves_cleared"] = maxi(int(records.get("waves_cleared", 0)), current_wave)
	var runs: Array = records.get("runs", [])
	runs.append({"score": score, "wave": current_wave, "map": settings.map_path})
	records["runs"] = runs
	var file := FileAccess.open(score_path, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(records, "\t"))
