# gdlint: disable=duplicated-load
extends Node

## Runtime scenario controller for all 16 Rashomon campaign operations.
## Loads mission-specific logic from res://source/match/campaign/missions/<mission_id>.gd,
## evaluates causal moral choices, manages Black Box collection, Behemoth bosses,
## and Snapshot v24 serialization.
const HubState = preload("res://source/match/campaign/CampaignHubState.gd")

var mission_id: String = ""
var stage: int = 0
var collected_black_boxes: Array = []
var allied_squads: Array = []
var boss_parts: Array = []
var phase_timer: float = 0.0
var applied_choices: Dictionary = {}
var active_boss: Node = null

var _mission_module = null
var _game = null
var _voss_triggered := false


func _ready() -> void:
	_game = get_parent()
	if _game == null or _game.settings == null:
		return
	mission_id = str(_game.settings.mission_id)
	if mission_id.is_empty():
		return
	var hub_p := _resolve_hub_path()
	var st := HubState.new()
	st.read_state(hub_p)
	applied_choices = st.moral_choices.duplicate(true)
	var m_path := "res://source/match/campaign/missions/%s.gd" % mission_id
	if ResourceLoader.exists(m_path):
		var cls = load(m_path)
		if cls != null:
			_mission_module = cls.new()
			if _mission_module.has_method("setup"):
				_mission_module.setup(self, _game)


func _resolve_hub_path() -> String:
	if _game != null and "hub_state_path" in _game and not str(_game.get("hub_state_path")).is_empty():
		return str(_game.get("hub_state_path"))
	return HubState.PATH


func _physics_process(delta: float) -> void:
	if _game == null or _game.finished or _game.restoring:
		return
	phase_timer += delta
	if _mission_module != null and _mission_module.has_method("step"):
		_mission_module.step(self, _game, delta)


func collect_black_box(box_id: String, hub_path: String = "") -> bool:
	if box_id.is_empty():
		return false
	if box_id not in collected_black_boxes:
		collected_black_boxes.append(box_id)
	var target_path := hub_path if not hub_path.is_empty() else _resolve_hub_path()
	return HubState.new().record_black_box(box_id, target_path)


func spawn_unit_for(player: Node, role: String, pos: Vector3, custom_name: String = "") -> Node:
	if _game == null or player == null:
		return null
	var fc = load("res://source/match/FactionCatalog.gd")
	var sc_path: String = fc.scene_path(player.faction, role)
	var scn = load(sc_path) if not sc_path.is_empty() and ResourceLoader.exists(sc_path) else null
	if scn == null:
		scn = load(load("res://source/match/BastionCatalog.gd").scene_path(role))
	if scn == null:
		return null
	var unit: Node = scn.instantiate()
	if not custom_name.is_empty():
		unit.name = custom_name
	var gpos: Vector3 = _game.map.ground_point(Vector2(pos.x, pos.z)) if _game.map != null else pos
	_game._setup_and_spawn_unit(unit, Transform3D(Basis(), gpos), player, false)
	return unit


func spawn_boss(boss_script_path: String, pos: Vector3) -> Node:
	if _game == null or not ResourceLoader.exists(boss_script_path):
		return null
	var enemy = _enemy_player()
	var boss: Node3D = load(boss_script_path).new()
	boss.player = enemy
	var gpos: Vector3 = _game.map.ground_point(Vector2(pos.x, pos.z)) if _game.map != null else pos
	boss.position = gpos
	_game.map.add_child(boss)
	active_boss = boss
	if boss.has_signal("boss_defeated"):
		boss.boss_defeated.connect(_on_boss_defeated)
	boss_parts = _capture_boss_parts()
	return boss


func _on_boss_defeated() -> void:
	if _game == null or _game.finished:
		return
	_game.finished = true
	_game.result = "Victory"
	if _game.hud != null and _game.hud.has_method("show_result"):
		_game.hud.show_result("Victory")


func _human_player() -> Node:
	return _game._get_human_player() if _game != null else null


func _enemy_player() -> Node:
	var human = _human_player()
	for p in _game.get_tree().get_nodes_in_group("players"):
		if p != human and "faction" in p:
			return p
	return null


func _capture_boss_parts() -> Array:
	if is_instance_valid(active_boss) and active_boss.has_method("capture_boss_parts"):
		return active_boss.capture_boss_parts()
	return boss_parts.duplicate(true)


func capture_state(_reference: Callable) -> Dictionary:
	return {
		"mission_id": mission_id,
		"stage": stage,
		"collected_black_boxes": collected_black_boxes.duplicate(),
		"allied_squads": allied_squads.duplicate(true),
		"boss_parts": _capture_boss_parts(),
		"phase_timer": phase_timer,
	}


func restore_state(saved: Dictionary, _entities: Dictionary) -> void:
	mission_id = str(saved.get("mission_id", mission_id))
	stage = int(saved.get("stage", 0))
	collected_black_boxes = saved.get("collected_black_boxes", []).duplicate()
	allied_squads = saved.get("allied_squads", []).duplicate(true)
	boss_parts = saved.get("boss_parts", []).duplicate(true)
	phase_timer = float(saved.get("phase_timer", 0.0))
	if is_instance_valid(active_boss) and active_boss.has_method("restore_boss_parts"):
		active_boss.restore_boss_parts(boss_parts)
