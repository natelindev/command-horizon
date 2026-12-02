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


class SignalTowerNode:
	extends Node3D
	var hp_max: float = 1500.0
	var hp: float = 1500.0:
		set(value):
			hp = maxf(0.0, float(value))
	var radius: float = 3.2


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
	_register_coop_humans()
	_spawn_signal_tower()
	_spawn_day_crates()
	var cam = get_node_or_null("IsometricCamera3D")
	if cam != null:
		if "trauma" in cam:
			cam.trauma = 0.0
		if "h_offset" in cam:
			cam.h_offset = 0.0
		if "v_offset" in cam:
			cam.v_offset = 0.0


func _register_coop_humans() -> void:
	for p in get_cached_group("players"):
		if "team" in p and p.team == 0:
			p.add_to_group("human_players")


func _spawn_signal_tower() -> void:
	var center := Vector3(112.0, 0.0, 112.0)
	if map != null and "size" in map:
		var cx: float = float(map.size.x) * 0.5
		var cz: float = float(map.size.y) * 0.5
		var cy: float = map.height_at(Vector2(cx, cz)) if map.has_method("height_at") else 0.0
		center = Vector3(cx, cy, cz)
	signal_tower = SignalTowerNode.new()
	signal_tower.name = "CentralSignalTower"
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


func advance_to_night_for_test() -> void:
	phase_name = "Night"
	phase_elapsed = 0.0
	active_wave_vectors = _compute_wave_vectors(current_wave)
	_spawn_wave_raiders(current_wave)


func start_wave(wave_num: int) -> void:
	current_wave = clampi(wave_num, 1, max_waves)
	phase_name = "Day"
	phase_elapsed = 0.0
	_spawn_day_crates()
	active_wave_vectors = _compute_wave_vectors(current_wave)
	if current_wave >= max_waves:
		_spawn_wave10_behemoths()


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
	for i in spawn_count:
		var vec: Dictionary = active_wave_vectors[i % active_wave_vectors.size()]
		var pt: Vector3 = vec.origin
		if map != null and "size" in map:
			pt.x = clampf(pt.x, 12.0, float(map.size.x) - 12.0)
			pt.z = clampf(pt.z, 12.0, float(map.size.y) - 12.0)
			pt.y = map.height_at(Vector2(pt.x, pt.z)) if map.has_method("height_at") else 0.0
		var role: String = roles[i % roles.size()]
		var unit = load(Catalog.scene_path(role)).instantiate()
		_setup_and_spawn_unit(unit, Transform3D(Basis(), pt), enemy, false)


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
