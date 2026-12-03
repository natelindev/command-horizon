# gdlint: disable=duplicated-load,max-returns
extends Node

## Runtime scenario controller for all 16 Rashomon campaign operations.
## Loads mission-specific logic from res://source/match/campaign/missions/<mission_id>.gd,
## evaluates causal moral choices, manages Black Box collection, Behemoth bosses,
## telegraphed hazards, tactical objectives, and Snapshot v24 serialization.
const HubState = preload("res://source/match/campaign/CampaignHubState.gd")
const Moving = preload("res://source/match/units/actions/Moving.gd")
const AttackMoving = preload("res://source/match/units/actions/AttackMoving.gd")

var mission_id: String = ""
var stage: int = 0
var collected_black_boxes: Array = []
var allied_squads: Array = []
var boss_parts: Array = []
var phase_timer: float = 0.0
var applied_choices: Dictionary = {}
var active_boss: Node = null
var no_base_mission: bool = false
var custom_objective_text: String = ""
var saved_module_state: Dictionary = {}

var _mission_module = null
var _game = null
var _black_boxes: Array = []
var _hazard_rings: Array = []
var _zone_markers: Array = []
var _choice_ui: CanvasLayer = null
var _pending_choice_key: String = ""
var _blizzard_active: bool = false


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
			if not _game.restoring and _mission_module.has_method("setup"):
				_mission_module.setup(self, _game)


func _resolve_hub_path() -> String:
	if _game != null and "hub_state_path" in _game and not str(_game.get("hub_state_path")).is_empty():
		return str(_game.get("hub_state_path"))
	return HubState.PATH


func _physics_process(delta: float) -> void:
	if _game == null or _game.finished or _game.restoring:
		return
	phase_timer += delta
	_maintain_outcome_guards()
	_tick_black_boxes()
	_tick_hazard_rings(delta)
	if _mission_module != null and _mission_module.has_method("step"):
		_mission_module.step(self, _game, delta)


func _maintain_outcome_guards() -> void:
	if _game == null or not ("_defeat_timers" in _game):
		return
	if no_base_mission:
		var human := _human_player()
		if human != null and not human.has_meta("surrendered"):
			if not human.live_units().is_empty():
				_game._defeat_timers[human] = 60.0
	if is_instance_valid(active_boss) and not active_boss.is_queued_for_deletion() and active_boss.hp > 0.0:
		var enemy := _enemy_player()
		if enemy != null and _game._defeat_timers.has(enemy):
			_game._defeat_timers[enemy] = 60.0


func collect_black_box(box_id: String, hub_path: String = "") -> bool:
	if box_id.is_empty():
		return false
	if box_id not in collected_black_boxes:
		collected_black_boxes.append(box_id)
		announce(tr("Black Box recovered: +25 Tech Points"))
	var target_path := hub_path if not hub_path.is_empty() else _resolve_hub_path()
	return HubState.new().record_black_box(box_id, target_path)


func spawn_black_box_pickup(box_id: String, pos: Vector3) -> void:
	if box_id in collected_black_boxes or _game == null or _game.map == null:
		return
	var gpos := clamp_ground_point(pos)
	var marker: Node3D = null
	if DisplayServer.get_name() != "headless":
		marker = _make_ring_node(2.0, Color(1.0, 0.85, 0.25, 0.85), "Black Box")
		marker.position = gpos + Vector3.UP * 0.12
		_game.map.add_child(marker)
	_black_boxes.append({"id": box_id, "pos": gpos, "marker": marker, "collected": false})


func _tick_black_boxes() -> void:
	if _black_boxes.is_empty():
		return
	var human := _human_player()
	if human == null:
		return
	for bb in _black_boxes:
		if bb.collected or bb.id in collected_black_boxes:
			if is_instance_valid(bb.marker):
				bb.marker.queue_free()
			bb.collected = true
			continue
		for u in human.live_units():
			if is_instance_valid(u) and u.hp != null and u.hp > 0.0 and u.movement_speed > 0.0:
				var d: float = Vector2(u.global_position.x - bb.pos.x, u.global_position.z - bb.pos.z).length()
				if d <= 4.2:
					bb.collected = true
					if is_instance_valid(bb.marker):
						bb.marker.queue_free()
					collect_black_box(bb.id)
					break


func clamp_ground_point(pos: Vector3, margin: float = 4.0) -> Vector3:
	if _game == null or _game.map == null:
		return pos
	var sz: Vector2 = _game.map.size if "size" in _game.map else Vector2(192, 160)
	var fx := clampf(pos.x, margin, maxf(margin, sz.x - margin))
	var fz := clampf(pos.z, margin, maxf(margin, sz.y - margin))
	return _game.map.ground_point(Vector2(fx, fz))


func spawn_unit_for(
	player: Node,
	role: String,
	pos: Vector3,
	custom_name: String = "",
	heading_deg: float = 0.0
) -> Node:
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
	var gpos := clamp_ground_point(pos)
	var basis := Basis(Vector3.UP, deg_to_rad(heading_deg))
	_game._setup_and_spawn_unit(unit, Transform3D(basis, gpos), player, false)
	return unit


func spawn_wreck_at(pos: Vector3, wreck_role: String = "Tank", wreck_faction: String = "helix", amount: int = 45) -> Node:
	if _game == null or _game.map == null:
		return null
	var wreck_scn = load("res://source/match/units/non-player/Wreck.tscn")
	if wreck_scn == null:
		return null
	var salvage_rules = load("res://source/match/economy/SalvageRules.gd")
	var safe_role: String = wreck_role if wreck_role in salvage_rules.ROLES else "Tank"
	var max_amt: int = int(salvage_rules.amount(wreck_faction, safe_role))
	var clamped_amt: int = maxi(1, mini(amount, max_amt) if max_amt > 0 else amount)
	var w: Node = wreck_scn.instantiate()
	w.wreck_role = safe_role
	w.wreck_faction = wreck_faction
	w.resource_a = clamped_amt
	w.position = clamp_ground_point(pos)
	var res_host: Node = _game.map.get_node_or_null("Resources")
	if res_host != null:
		res_host.add_child(w)
	else:
		_game.map.add_child(w)
	return w


func issue_move(unit: Node, dest: Vector3) -> void:
	if is_instance_valid(unit) and unit.has_method("issue_manual_order"):
		unit.issue_manual_order(Moving.new(clamp_ground_point(dest)))


func issue_attack_move(unit: Node, dest: Vector3) -> void:
	if is_instance_valid(unit) and unit.has_method("issue_manual_order"):
		unit.issue_manual_order(AttackMoving.new(clamp_ground_point(dest)))


func spawn_artillery_strike(
	pos: Vector3,
	radius: float,
	telegraph_sec: float,
	damage: float,
	source_player: Node,
	color: Color = Color(1.0, 0.25, 0.15, 0.65)
) -> void:
	if _game == null or _game.map == null:
		return
	var gpos := clamp_ground_point(pos)
	var ring: Node3D = null
	if DisplayServer.get_name() != "headless":
		ring = _make_ring_node(radius, color, "")
		ring.position = gpos + Vector3.UP * 0.14
		_game.map.add_child(ring)
	_hazard_rings.append({
		"pos": gpos,
		"radius": radius,
		"left": telegraph_sec,
		"damage": damage,
		"source_player": source_player,
		"ring": ring,
	})


func _tick_hazard_rings(delta: float) -> void:
	for i in range(_hazard_rings.size() - 1, -1, -1):
		var h: Dictionary = _hazard_rings[i]
		h.left = float(h.left) - delta
		if h.left <= 0.0:
			_detonate_hazard_ring(h)
			if is_instance_valid(h.ring):
				h.ring.queue_free()
			_hazard_rings.remove_at(i)


func _detonate_hazard_ring(h: Dictionary) -> void:
	if _game == null or _game.battlefield == null:
		return
	var src_p = h.source_player
	for u in _game.battlefield.nearby_units(h.pos, float(h.radius)):
		if not is_instance_valid(u) or u.is_queued_for_deletion() or u.hp == null or u.hp <= 0.0:
			continue
		if is_instance_valid(src_p) and u.player != null and u.player.is_allied_with(src_p):
			continue
		var dist: float = Vector2(u.global_position.x - h.pos.x, u.global_position.z - h.pos.z).length()
		var scale: float = lerpf(1.0, 0.4, clampf(dist / maxf(0.1, float(h.radius)), 0.0, 1.0))
		u.receive_damage(self, float(h.damage) * scale, u.global_position, {"kind": "warhead"})
	if _game.combat_effects != null:
		_game.combat_effects.grenade_impact(h.pos, float(h.radius), src_p)


func add_zone_marker(pos: Vector3, radius: float, color: Color, title: String = "") -> Node3D:
	if _game == null or _game.map == null or DisplayServer.get_name() == "headless":
		return null
	var marker := _make_ring_node(radius, color, title)
	marker.position = clamp_ground_point(pos) + Vector3.UP * 0.10
	_game.map.add_child(marker)
	_zone_markers.append(marker)
	return marker


func _make_ring_node(radius: float, color: Color, title: String) -> Node3D:
	var root := Node3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = maxf(0.2, radius - 0.18)
	torus.outer_radius = radius
	var mi := MeshInstance3D.new()
	mi.mesh = torus
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = Color(color.r, color.g, color.b)
	mi.material_override = mat
	mi.scale = Vector3(1.0, 0.15, 1.0)
	root.add_child(mi)
	if not title.is_empty():
		var lbl := Label3D.new()
		lbl.text = title
		lbl.position.y = 2.4
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.no_depth_test = true
		lbl.font_size = 28
		lbl.modulate = Color(color.r, color.g, color.b, 1.0)
		root.add_child(lbl)
	return root


func set_blizzard_active(active: bool) -> void:
	if _blizzard_active == active or _game == null:
		return
	_blizzard_active = active
	for u in _game.get_tree().get_nodes_in_group("units"):
		if not is_instance_valid(u) or u.is_queued_for_deletion() or u.sight_range == null:
			continue
		if not u.has_meta("base_campaign_sight"):
			u.set_meta("base_campaign_sight", float(u.sight_range))
		var base_sight := float(u.get_meta("base_campaign_sight", float(u.sight_range)))
		u.sight_range = base_sight * (0.60 if active else 1.0)
		if "movement_domain" in u and u.movement_domain == Constants.Match.Navigation.Domain.AIR:
			var mv = u.get_node_or_null("Movement")
			if mv != null:
				if not mv.has_meta("base_campaign_speed"):
					mv.set_meta("base_campaign_speed", float(mv.speed))
				mv.speed = float(mv.get_meta("base_campaign_speed")) * (0.25 if active else 1.0)
	announce(tr("Blizzard whiteout: -40% sight, aircraft grounded!") if active else tr("Blizzard clearing: visibility & air ops restored."))


func record_moral_choice(choice_key: String, branch: String) -> void:
	if choice_key.is_empty() or branch not in ["A", "B"]:
		return
	applied_choices[choice_key] = branch
	HubState.new().record_moral_choice(choice_key, branch, _resolve_hub_path())


func present_moral_choice(choice_key: String, prompt_text: String, label_a: String, label_b: String, on_chosen: Callable = Callable()) -> void:
	if applied_choices.has(choice_key):
		return
	if DisplayServer.get_name() == "headless":
		record_moral_choice(choice_key, "B")
		if on_chosen.is_valid():
			on_chosen.call("B")
		return
	if is_instance_valid(_choice_ui):
		_choice_ui.queue_free()
	_pending_choice_key = choice_key
	_choice_ui = CanvasLayer.new()
	_choice_ui.layer = 13
	_game.add_child(_choice_ui)
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	panel.position = Vector2(-240, 86)
	panel.custom_minimum_size = Vector2(480, 96)
	_choice_ui.add_child(panel)
	var box := VBoxContainer.new()
	panel.add_child(box)
	var lbl := Label.new()
	lbl.text = prompt_text
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(lbl)
	var row := HBoxContainer.new()
	box.add_child(row)
	var btn_a := Button.new()
	btn_a.text = label_a
	btn_a.pressed.connect(func():
		record_moral_choice(choice_key, "A")
		if is_instance_valid(_choice_ui):
			_choice_ui.queue_free()
		if on_chosen.is_valid():
			on_chosen.call("A")
	)
	var btn_b := Button.new()
	btn_b.text = label_b
	btn_b.pressed.connect(func():
		record_moral_choice(choice_key, "B")
		if is_instance_valid(_choice_ui):
			_choice_ui.queue_free()
		if on_chosen.is_valid():
			on_chosen.call("B")
	)
	row.add_child(btn_a)
	row.add_child(btn_b)


func spawn_boss(boss_script_path: String, pos: Vector3) -> Node:
	if is_instance_valid(active_boss) and not active_boss.is_queued_for_deletion():
		return active_boss
	if _game == null or not ResourceLoader.exists(boss_script_path):
		return null
	var enemy = _enemy_player()
	var boss: Node3D = load(boss_script_path).new()
	boss.player = enemy
	boss.position = clamp_ground_point(pos)
	_game.map.add_child(boss)
	active_boss = boss
	if boss.has_signal("boss_defeated") and not boss.boss_defeated.is_connected(_on_boss_defeated):
		boss.boss_defeated.connect(_on_boss_defeated)
	if not _game.restoring:
		boss_parts = _capture_boss_parts()
	return boss


func _record_campaign_victory() -> void:
	if _game == null or _game.settings == null or str(_game.settings.mission_id).is_empty():
		return
	var mid: String = str(_game.settings.mission_id)
	var ppath: String = (
		str(_game.get("progress_path"))
		if "progress_path" in _game and not str(_game.get("progress_path")).is_empty()
		else "user://campaign-progress.json"
	)
	var prog = load("res://source/match/campaign/CampaignProgress.gd").new()
	if mid == "command_horizon":
		var ch: String = (
			str(_game.settings.get("campaign_challenge"))
			if "campaign_challenge" in _game.settings
			else ""
		)
		prog.record_horizon_victory(ch, ppath)
	else:
		prog.record_operation(mid, ppath)


func _on_boss_defeated() -> void:
	if _game == null or _game.finished:
		return
	_record_campaign_victory()
	_game.finished = true
	_game.result = "Victory"
	if _game.hud != null and _game.hud.has_method("show_result"):
		_game.hud.show_result("Victory")


func finish_victory(note: String = "") -> void:
	if _game == null or _game.finished:
		return
	_record_campaign_victory()
	if not note.is_empty():
		announce(note)
	if _game.has_method("_finish"):
		_game._finish("Victory")
	else:
		_on_boss_defeated()


func finish_defeat(note: String = "") -> void:
	if _game == null or _game.finished:
		return
	if not note.is_empty():
		announce(note)
	if _game.has_method("_finish"):
		_game._finish("Defeat")
	else:
		_game.finished = true
		_game.result = "Defeat"
		if _game.hud != null and _game.hud.has_method("show_result"):
			_game.hud.show_result("Defeat")


func announce(text: String) -> void:
	if _game != null and "hud" in _game and is_instance_valid(_game.hud) and _game.hud.has_method("show_notice"):
		_game.hud.show_notice(text)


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


func encode_units(units: Array, ref: Callable) -> Array:
	var out: Array = []
	if not ref.is_valid():
		return out
	for u in units:
		if is_instance_valid(u) and not u.is_queued_for_deletion():
			var id: String = str(ref.call(u))
			if not id.is_empty():
				out.append(id)
	return out


func resolve_units(
	ids: Array,
	entities: Dictionary,
	has_saved_list: bool = false,
	name_prefixes: Array = [],
	owner_player: Node = null
) -> Array:
	var out: Array = []
	for id in ids:
		var u = entities.get(str(id))
		if is_instance_valid(u) and not u.is_queued_for_deletion():
			out.append(u)
	if not has_saved_list and out.is_empty() and not name_prefixes.is_empty() and _game != null:
		for u in _game.get_tree().get_nodes_in_group("units"):
			if not is_instance_valid(u) or u.is_queued_for_deletion():
				continue
			if owner_player != null and u.player != owner_player:
				continue
			for pref in name_prefixes:
				if str(u.name).begins_with(str(pref)):
					out.append(u)
					break
	return out


func resolve_unit(
	id: String,
	entities: Dictionary,
	has_saved_key: bool = false,
	exact_name: String = "",
	owner_player: Node = null
) -> Node:
	if not id.is_empty():
		var u = entities.get(id)
		if is_instance_valid(u) and not u.is_queued_for_deletion():
			return u
	if not has_saved_key and not exact_name.is_empty() and _game != null:
		for u in _game.get_tree().get_nodes_in_group("units"):
			if is_instance_valid(u) and not u.is_queued_for_deletion():
				if (owner_player == null or u.player == owner_player) and str(u.name) == exact_name:
					return u
	return null


func capture_state(reference: Callable) -> Dictionary:
	var out := {
		"mission_id": mission_id,
		"stage": stage,
		"collected_black_boxes": collected_black_boxes.duplicate(),
		"allied_squads": allied_squads.duplicate(true),
		"boss_parts": _capture_boss_parts(),
		"phase_timer": phase_timer,
	}
	if _mission_module != null and _mission_module.has_method("capture_state"):
		var mod_state: Variant = _mission_module.capture_state(self, _game, reference)
		if mod_state is Dictionary and not mod_state.is_empty():
			out["module"] = mod_state.duplicate(true)
	return out


func restore_state(saved: Dictionary, entities: Dictionary) -> void:
	mission_id = str(saved.get("mission_id", mission_id))
	stage = int(saved.get("stage", 0))
	collected_black_boxes = saved.get("collected_black_boxes", []).duplicate()
	allied_squads = saved.get("allied_squads", []).duplicate(true)
	var restored_parts: Array = saved.get("boss_parts", []).duplicate(true)
	boss_parts = restored_parts.duplicate(true)
	phase_timer = float(saved.get("phase_timer", 0.0))
	saved_module_state = saved.get("module", {}).duplicate(true) if saved.get("module") is Dictionary else {}
	if not restored_parts.is_empty() and not is_instance_valid(active_boss) and _mission_module != null:
		if _mission_module.has_method("spawn_restored_boss"):
			_mission_module.spawn_restored_boss(self, _game)
	if is_instance_valid(active_boss) and active_boss.has_method("restore_boss_parts"):
		active_boss.restore_boss_parts(restored_parts)
		boss_parts = _capture_boss_parts()
	if _mission_module != null:
		if _mission_module.has_method("restore_runtime"):
			_mission_module.restore_runtime(self, _game, entities)
		elif _mission_module.has_method("restore_state"):
			_mission_module.restore_state(saved_module_state if not saved_module_state.is_empty() else saved)
