@tool
extends Node3D

const FACTION_STYLES = {"bastion": 0, "helix": 1, "frontier": 2}
const FACTION_SHADER = preload("res://source/shaders/3d/faction_selection.gdshader")
const RANGE_ANGLE_SAMPLES = 32
const RANGE_RIBBON_HALF_WIDTH = 0.045
const RANGE_RING_COLOR = Color(0.60, 0.66, 0.63, 0.26)
const HIGH_GROUND_ACCENT_DEFAULT = Color(0.95, 0.72, 0.25, 0.55)
const HIGH_GROUND_ACCENT_HELIX = Color(0.32, 0.88, 0.98, 0.55)

@export_range(0.001, 50.0) var radius = 1.0:
	set = _set_radius
# Rectangular structures (the runway airfield) outline their footprint instead.
@export var half_extents = Vector2.ZERO
@export_range(0.001, 50.0) var width = 3.0:
	set = _set_width

var _selected = false
var _range_ring: MeshInstance3D = null
var _group_range_ring: MeshInstance3D = null
var _show_range = false
var _show_group_range = false
var _animation_time = 0.0
var _faction_style = -1
var _ground_map = null
var _ground_terrain = null
var _ground_point = Vector2.INF
var _ground_elevated = false
var _last_indicator_pos := Vector3.INF
var _last_indicator_yaw := INF
var _last_reduced_flashes := false
var _last_single_range := -1.0
var _last_single_plateau := false
var _last_group_signature := PackedVector3Array()

@onready var _unit = get_parent()
@onready var _circle = find_child("FadedCircle3D")
# A parent's script properties are fixed; their values remain live below.
@onready var _ground_capable = "movement_domain" in _unit and "_match" in _unit


func _ready():
	_update_circle_params()
	if Engine.is_editor_hint():
		return
	set_process(false)
	_setup_faction_ring()
	var signals = get_node_or_null("/root/MatchSignals")
	if signals != null:
		signals.deselect_all_units.connect(deselect)
	if _unit != null and _unit.has_signal("input_event"):
		_unit.input_event.connect(_on_input_event)
	if _circle != null:
		_circle.hide()


func select():
	if _unit.has_meta("garrison_host"):
		var host = _unit.get_meta("garrison_host")
		if not is_instance_valid(host):
			deselect()
			return
		# Vehicle cargo retains its control groups, but commands select the carrier.
		# Shelters and field bunkers keep their existing occupant selection behavior.
		if host.is_in_group("units") and "garrison_mount" in host and host.garrison_mount != null:
			deselect()
			if (
				host != _unit
				and host.player == _unit.player
				and host.hp > 0
				and not host.is_queued_for_deletion()
			):
				var selection = host.get_node_or_null("Selection")
				if selection != null:
					selection.select()
			return
	if _selected:
		return
	_selected = true
	_show_range = false
	_show_group_range = false
	_animation_time = 0.0
	_last_indicator_pos = Vector3.INF
	_last_indicator_yaw = INF
	_last_reduced_flashes = false
	_last_single_range = -1.0
	_last_single_plateau = false
	_last_group_signature.clear()
	set_process(true)
	if not _unit.is_in_group("selected_units"):
		_unit.add_to_group("selected_units")
	_update_circle_color()
	_set_team_footprint_visible(false)
	if _circle != null:
		_circle.scale = Vector3.ONE * (1.0 if Globals.options.reduced_flashes else 1.15)
		_circle.show()
		_update_circle_terrain_pose()
	_refresh_selected_ranges()
	if "selected" in _unit:
		_unit.selected.emit()
	var signals = get_node_or_null("/root/MatchSignals")
	if signals != null:
		signals.unit_selected.emit(_unit)


func deselect():
	if not _selected:
		return
	_selected = false
	_show_range = false
	_show_group_range = false
	set_process(false)
	_last_single_range = -1.0
	_last_single_plateau = false
	_last_group_signature.clear()
	if _unit.is_in_group("selected_units"):
		_unit.remove_from_group("selected_units")
	if _circle != null:
		_circle.hide()
	_set_team_footprint_visible(true)
	if _range_ring != null:
		_range_ring.hide()
	if _group_range_ring != null:
		_group_range_ring.hide()
	_refresh_selected_ranges()
	if "deselected" in _unit:
		_unit.deselected.emit()
	var signals = get_node_or_null("/root/MatchSignals")
	if signals != null:
		signals.unit_deselected.emit(_unit)


func _exit_tree():
	if Engine.is_editor_hint():
		return
	if _range_ring != null:
		_range_ring.hide()
	if _group_range_ring != null:
		_group_range_ring.hide()
	if not _selected:
		return
	_selected = false
	_show_range = false
	_show_group_range = false
	_last_single_range = -1.0
	_last_single_plateau = false
	_last_group_signature.clear()
	if is_instance_valid(_unit) and _unit.is_in_group("selected_units"):
		_unit.remove_from_group("selected_units")
	_refresh_selected_ranges()


func _refresh_selected_ranges():
	var tree := get_tree()
	if tree == null:
		return
	var selected := tree.get_nodes_in_group("selected_units").filter(
		func(unit):
			return (
				is_instance_valid(unit)
				and not unit.is_queued_for_deletion()
				and unit.is_inside_tree()
			)
	)
	var armed := selected.filter(func(unit): return _has_attack_range(unit))
	var envelope_owner: Node = null
	if selected.size() >= 2:
		for unit in armed:
			var sel = unit.get_node_or_null("Selection")
			if sel != null:
				envelope_owner = sel
				break
		if envelope_owner == null:
			for unit in selected:
				var sel = unit.get_node_or_null("Selection")
				if sel != null:
					envelope_owner = sel
					break
	# Single selection keeps its range ring; multi-select uses one merged envelope.
	for unit in selected:
		var selection = unit.get_node_or_null("Selection")
		if selection == null:
			continue
		if selected.size() == 1 and selection._range_ring == null:
			selection._setup_range_ring()
		selection._show_range = selected.size() == 1
		selection._show_group_range = selection == envelope_owner
		if selection._range_ring != null:
			selection._range_ring.visible = selection._show_range
			if selection._range_ring.visible:
				selection._rebuild_range_ring()
			else:
				selection._last_single_range = -1.0
				selection._last_single_plateau = false
		if (
			(selection != envelope_owner or armed.is_empty())
			and selection._group_range_ring != null
		):
			selection._group_range_ring.mesh.clear_surfaces()
			selection._group_range_ring.hide()
			selection._last_group_signature.clear()
	if envelope_owner != null and not armed.is_empty():
		if envelope_owner._group_range_ring == null:
			envelope_owner._setup_group_range_ring()
		envelope_owner._group_range_ring.show()
		envelope_owner._rebuild_group_range_ring(armed)
		envelope_owner._last_group_signature = _group_signature(armed)


func _setup_range_ring():
	if not _has_attack_range(_unit):
		return
	_range_ring = _create_ring_mesh("TacticalRangeRing")
	add_child(_range_ring)


func _setup_group_range_ring():
	if _group_range_ring != null:
		return
	_group_range_ring = _create_ring_mesh("GroupTacticalRangeRing")
	_group_range_ring.hide()
	add_child(_group_range_ring)


func _set_radius(a_radius):
	radius = a_radius
	_update_circle_params()


func _setup_faction_ring():
	if _circle == null or _circle._plane == null:
		return
	# Resources retain their neutral circle. Faction units use distinct silhouettes
	# while preserving ownership color and rectangular building footprints.
	if not "player" in _unit or not is_instance_valid(_unit.player):
		return
	var material = _circle._plane.material_override
	material.shader = FACTION_SHADER
	_faction_style = FACTION_STYLES.get(_unit.player.faction, 0)
	material.set_shader_parameter("faction_style", _faction_style)
	_circle._plane.set_instance_shader_parameter("animation_time", 0.0)
	_circle._plane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_update_circle_params()


func _set_team_footprint_visible(value):
	var footprint = _unit.get_node_or_null("TeamFootprint")
	if footprint != null:
		footprint.visible = value
		footprint.set_process(value)
		if value and footprint.has_method("_process"):
			# Deselecting an aircraft must publish its current ground position
			# before the previously hidden ownership mark becomes visible.
			footprint._process(0.0)


func _on_elevated_ground() -> bool:
	if not _ground_capable:
		return false
	var game = _unit._match
	if not is_instance_valid(game):
		return false
	var map = game.map
	if not is_instance_valid(map) or not map.is_elevated():
		return false
	if _unit.movement_domain != Constants.Match.Navigation.Domain.TERRAIN:
		return false
	var point = Vector2(_unit.global_position.x, _unit.global_position.z)
	var terrain = map.get("terrain")
	# Authored terrain is immutable during a match. Editor/map rebuilds replace
	# its model; custom dynamic height providers remain uncached.
	if terrain != null:
		if _ground_map != map or _ground_terrain != terrain or _ground_point != point:
			_ground_map = map
			_ground_terrain = terrain
			_ground_point = point
			_ground_elevated = map.height_at(point) > 0.1
		return _ground_elevated
	return map.height_at(point) > 0.1


func _process(delta):
	var unit_pos: Vector3 = _unit.global_position
	var unit_yaw: float = _unit.global_rotation.y
	var pos_changed := (
		unit_pos != _last_indicator_pos or not is_equal_approx(unit_yaw, _last_indicator_yaw)
	)
	if pos_changed:
		_last_indicator_pos = unit_pos
		_last_indicator_yaw = unit_yaw
		_update_circle_terrain_pose()
	if _show_range:
		var single_range := _base_attack_range(_unit)
		var single_plateau: bool = (
			_unit.has_method("terrain_advantage") and _unit.terrain_advantage()
		)
		if single_range <= 0.0:
			if _range_ring != null and _range_ring.visible:
				_range_ring.mesh.clear_surfaces()
				_range_ring.hide()
			_last_single_range = 0.0
			_last_single_plateau = single_plateau
		else:
			if _range_ring == null:
				_setup_range_ring()
			if (
				_range_ring != null
				and (
					not _range_ring.visible
					or pos_changed
					or not is_equal_approx(single_range, _last_single_range)
					or single_plateau != _last_single_plateau
				)
			):
				_range_ring.show()
				_rebuild_range_ring()
	if _show_group_range:
		var armed := _selected_armed_units()
		if armed.is_empty():
			if _group_range_ring != null and _group_range_ring.visible:
				_group_range_ring.mesh.clear_surfaces()
				_group_range_ring.hide()
			_last_group_signature.clear()
		else:
			if _group_range_ring == null:
				_setup_group_range_ring()
			var was_visible := _group_range_ring.visible
			_group_range_ring.show()
			var sig := _group_signature(armed)
			if not was_visible or sig != _last_group_signature:
				_last_group_signature = sig
				_rebuild_group_range_ring(armed)
	if _circle == null or _circle._plane == null:
		return
	var reduced: bool = Globals.options.reduced_flashes
	if reduced:
		if _circle.scale != Vector3.ONE:
			_circle.scale = Vector3.ONE
		if not _last_reduced_flashes:
			_last_reduced_flashes = true
			_circle._plane.set_instance_shader_parameter("animation_time", 0.0)
		return
	_last_reduced_flashes = false
	_animation_time += delta
	var entrance = 1.0 + .15 * pow(1.0 - clampf(_animation_time / .18, 0.0, 1.0), 3)
	var entrance_scale: Vector3 = Vector3.ONE * entrance
	if _circle.scale != entrance_scale:
		_circle.scale = entrance_scale
	_circle._plane.set_instance_shader_parameter("animation_time", _animation_time)


func _is_air_unit() -> bool:
	return (
		"movement_domain" in _unit
		and _unit.movement_domain == Constants.Match.Navigation.Domain.AIR
	)


func _ground_map_ref(unit = _unit):
	if not is_instance_valid(unit) or not ("_match" in unit):
		return null
	var game = unit._match
	if not is_instance_valid(game):
		return null
	var map = game.get("map")
	if not is_instance_valid(map) or not map.has_method("height_at"):
		return null
	return map


func _terrain_normal_at(map, center_xz: Vector2) -> Vector3:
	var span: float = maxf(radius, maxf(half_extents.x, half_extents.y))
	var d: float = clampf(span * 0.5, 0.25, 1.5)
	var h_l: float = map.height_at(center_xz + Vector2(-d, 0.0))
	var h_r: float = map.height_at(center_xz + Vector2(d, 0.0))
	var h_f: float = map.height_at(center_xz + Vector2(0.0, -d))
	var h_b: float = map.height_at(center_xz + Vector2(0.0, d))
	if absf(h_r - h_l) > d * 1.5 or absf(h_b - h_f) > d * 1.5:
		return Vector3.UP
	var tx := Vector3(2.0 * d, h_r - h_l, 0.0)
	var tz := Vector3(0.0, h_b - h_f, 2.0 * d)
	var normal := tz.cross(tx).normalized()
	if normal.y < 0.7:
		return Vector3.UP
	return normal


func _update_circle_terrain_pose():
	if _circle == null or not is_instance_valid(_unit) or not _unit.is_inside_tree():
		return
	var circle_scale: Vector3 = _circle.scale
	if _is_air_unit():
		_circle.position = Vector3.ZERO
		_circle.transform.basis = Basis.IDENTITY.scaled(circle_scale)
		return
	var map = _ground_map_ref(_unit)
	if map == null:
		_circle.position = Vector3.ZERO
		_circle.transform.basis = Basis.IDENTITY.scaled(circle_scale)
		return
	var center_xz := Vector2(_unit.global_position.x, _unit.global_position.z)
	var center_y: float = map.height_at(center_xz)
	var normal := _terrain_normal_at(map, center_xz)
	var fwd: Vector3 = -_unit.global_basis.z
	fwd.y = 0.0
	if fwd.length_squared() < 1e-6:
		fwd = Vector3.FORWARD
	fwd = fwd.normalized()
	var right: Vector3 = fwd.cross(normal).normalized()
	var back: Vector3 = right.cross(normal).normalized()
	_circle.global_position = Vector3(
		_unit.global_position.x, center_y + 0.04, _unit.global_position.z
	)
	_circle.global_basis = Basis(right, normal, back)
	_circle.scale = circle_scale


func _create_ring_mesh(node_name: String) -> MeshInstance3D:
	var ring := MeshInstance3D.new()
	ring.name = node_name
	ring.top_level = true
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.mesh = ImmediateMesh.new()
	var material := StandardMaterial3D.new()
	material.albedo_color = Color.WHITE
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.vertex_color_use_as_albedo = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	material.render_priority = 10
	ring.material_override = material
	return ring


static func _has_attack_range(unit) -> bool:
	return (
		is_instance_valid(unit)
		and "attack_range" in unit
		and unit.attack_range != null
		and float(unit.attack_range) > 0.0
	)


func _base_attack_range(unit) -> float:
	if not _has_attack_range(unit):
		return 0.0
	var base: float = float(unit.attack_range)
	var player = unit.get("player")
	var tech = player.get("technology") if is_instance_valid(player) else null
	if (
		"type" in unit
		and unit.type == "Tank"
		and tech != null
		and "tank_stabilizers" in tech.completed
	):
		base += 1.5
	return base


func _high_ground_color(unit) -> Color:
	var player = unit.get("player")
	var faction: String = str(player.get("faction")) if is_instance_valid(player) else ""
	return HIGH_GROUND_ACCENT_HELIX if faction == "helix" else HIGH_GROUND_ACCENT_DEFAULT


func _sample_ring_height(map, xz: Vector2, fallback_y: float) -> float:
	return (map.height_at(xz) if map != null else fallback_y) + 0.08


func _segment_quad(
	map, center_xz: Vector2, fallback_y: float, a0: float, a1: float, r: float, color: Color
) -> Dictionary:
	var inner_r: float = maxf(0.01, r - RANGE_RIBBON_HALF_WIDTH)
	var outer_r: float = r + RANGE_RIBBON_HALF_WIDTH
	var d0 := Vector2(cos(a0), sin(a0))
	var d1 := Vector2(cos(a1), sin(a1))
	var p_i0 := center_xz + d0 * inner_r
	var p_o0 := center_xz + d0 * outer_r
	var p_o1 := center_xz + d1 * outer_r
	var p_i1 := center_xz + d1 * inner_r
	var v_i0 := Vector3(p_i0.x, _sample_ring_height(map, p_i0, fallback_y), p_i0.y)
	var v_o0 := Vector3(p_o0.x, _sample_ring_height(map, p_o0, fallback_y), p_o0.y)
	var v_o1 := Vector3(p_o1.x, _sample_ring_height(map, p_o1, fallback_y), p_o1.y)
	var v_i1 := Vector3(p_i1.x, _sample_ring_height(map, p_i1, fallback_y), p_i1.y)
	return {"color": color, "vertices": [v_i0, v_o0, v_o1, v_i0, v_o1, v_i1]}


func _commit_ring_quads(mesh_instance: MeshInstance3D, quads: Array):
	var imm: ImmediateMesh = mesh_instance.mesh
	imm.clear_surfaces()
	if quads.is_empty():
		mesh_instance.hide()
		return
	imm.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for quad in quads:
		var color: Color = quad.color
		for pt in quad.vertices:
			imm.surface_set_color(color)
			imm.surface_add_vertex(pt)
	imm.surface_end()


func _rebuild_range_ring():
	if _range_ring == null or not is_instance_valid(_unit):
		return
	var base_range := _base_attack_range(_unit)
	var plateau: bool = _unit.has_method("terrain_advantage") and _unit.terrain_advantage()
	_last_single_range = base_range
	_last_single_plateau = plateau
	if base_range <= 0.0:
		_range_ring.mesh.clear_surfaces()
		_range_ring.hide()
		return
	var map = _ground_map_ref(_unit)
	var center_xz := Vector2(_unit.global_position.x, _unit.global_position.z)
	var fallback_y: float = _unit.global_position.y
	var radii := PackedFloat32Array()
	radii.resize(RANGE_ANGLE_SAMPLES)
	var any_boosted := false
	for i in RANGE_ANGLE_SAMPLES:
		var a_mid: float = (float(i) + 0.5) * TAU / float(RANGE_ANGLE_SAMPLES)
		var ext_xz := center_xz + Vector2(cos(a_mid), sin(a_mid)) * (base_range * 1.25)
		if plateau and map != null and (_unit.global_position.y - map.height_at(ext_xz) >= 1.5):
			radii[i] = base_range * 1.25
			any_boosted = true
		else:
			radii[i] = base_range
	var color := _high_ground_color(_unit) if any_boosted else RANGE_RING_COLOR
	var span_frac: float = 0.70 if any_boosted else 1.0
	var quads := []
	for i in RANGE_ANGLE_SAMPLES:
		var a0: float = float(i) * TAU / float(RANGE_ANGLE_SAMPLES)
		var a1: float = (float(i) + span_frac) * TAU / float(RANGE_ANGLE_SAMPLES)
		quads.append(_segment_quad(map, center_xz, fallback_y, a0, a1, radii[i], color))
	_commit_ring_quads(_range_ring, quads)


func _selected_armed_units() -> Array:
	var tree := get_tree()
	if tree == null:
		return []
	return tree.get_nodes_in_group("selected_units").filter(
		func(unit):
			return (
				is_instance_valid(unit)
				and not unit.is_queued_for_deletion()
				and unit.is_inside_tree()
				and _has_attack_range(unit)
			)
	)


func _group_signature(armed: Array) -> PackedVector3Array:
	var sig := PackedVector3Array()
	sig.resize(armed.size() * 2)
	for i in armed.size():
		var unit = armed[i]
		var plateau: float = (
			1.0 if (unit.has_method("terrain_advantage") and unit.terrain_advantage()) else 0.0
		)
		sig[i * 2] = unit.global_position
		sig[i * 2 + 1] = Vector3(_base_attack_range(unit), plateau, 0.0)
	return sig


func _rebuild_group_range_ring(armed: Array):
	if _group_range_ring == null:
		return
	var map = _ground_map_ref(_unit)
	var entries := []
	for unit in armed:
		var base := _base_attack_range(unit)
		if base <= 0.0:
			continue
		(
			entries
			. append(
				{
					"unit": unit,
					"center": Vector2(unit.global_position.x, unit.global_position.z),
					"y": unit.global_position.y,
					"base": base,
					"plateau": unit.has_method("terrain_advantage") and unit.terrain_advantage(),
				}
			)
		)
	var quads := []
	for i in entries.size():
		var ei: Dictionary = entries[i]
		for seg in RANGE_ANGLE_SAMPLES:
			var a_mid: float = (float(seg) + 0.5) * TAU / float(RANGE_ANGLE_SAMPLES)
			var dir_mid := Vector2(cos(a_mid), sin(a_mid))
			var r_seg: float = ei.base
			var boosted := false
			if ei.plateau and map != null:
				var ext_xz: Vector2 = ei.center + dir_mid * (ei.base * 1.25)
				if ei.y - map.height_at(ext_xz) >= 1.5:
					r_seg = ei.base * 1.25
					boosted = true
			var p_mid: Vector2 = ei.center + dir_mid * r_seg
			if _point_inside_other_range(p_mid, i, ei.center, r_seg, entries, map):
				continue
			var a0: float = float(seg) * TAU / float(RANGE_ANGLE_SAMPLES)
			var a1: float = (
				(float(seg) + (0.70 if boosted else 1.0)) * TAU / float(RANGE_ANGLE_SAMPLES)
			)
			var seg_color := _high_ground_color(ei.unit) if boosted else RANGE_RING_COLOR
			quads.append(_segment_quad(map, ei.center, ei.y, a0, a1, r_seg, seg_color))
	_commit_ring_quads(_group_range_ring, quads)


func _point_inside_other_range(
	p_mid: Vector2, index: int, center_i: Vector2, r_seg: float, entries: Array, map
) -> bool:
	for j in entries.size():
		if j == index:
			continue
		var ej: Dictionary = entries[j]
		var r_j: float = ej.base
		if ej.plateau and map != null and ej.y - map.height_at(p_mid) >= 1.5:
			r_j = ej.base * 1.25
		if center_i.distance_squared_to(ej.center) < 0.0025 and is_equal_approx(r_seg, r_j):
			if j < index:
				return true
			continue
		var threshold: float = maxf(0.0, r_j - 0.04)
		if p_mid.distance_squared_to(ej.center) < threshold * threshold:
			return true
	return false


func _set_width(a_width):
	width = a_width
	_update_circle_params()


func _update_circle_color():
	if _circle == null:
		return
	if "player" in _unit and is_instance_valid(_unit.player):
		_circle.color = _unit.player.color
	elif _unit.is_in_group("resource_units"):
		_circle.color = Constants.Match.RESOURCE_CIRCLE_COLOR
	else:
		_circle.color = Constants.Match.DEFAULT_CIRCLE_COLOR


func _update_circle_params():
	if _circle == null:
		return
	# Collision radii fit dense formations; projected marks must clear the hull.
	_circle.radius = radius * (1.4 if _faction_style == 0 else (1.1 if _faction_style > 0 else 1.0))
	_circle.half_extents = half_extents
	_circle.width = width
	_circle.inner_edge_width = 1.5
	_circle.outer_edge_width = 1.0


func _on_input_event(camera, event, _click_position, _click_normal, _shape_idx):
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		if _unit != null and _unit.has_method("_is_movable") and not _unit._is_movable():
			var target = Utils.Match.find_unit_at_screen_point(
				get_tree(), camera, event.position, true
			)
			if (
				target != null
				and target != _unit
				and target.has_method("_is_movable")
				and target._is_movable()
			):
				var target_selection = target.get_node_or_null("Selection")
				if target_selection != null:
					if Globals.options.selection_modifier_pressed():
						if target_selection._selected:
							target_selection.deselect()
						else:
							target_selection.select()
					else:
						MatchSignals.deselect_all_units.emit()
						target_selection.select()
					if event.double_click and target.is_in_group("controlled_units"):
						var handler = get_tree().root.find_child(
							"DoubleClickUnitSelectionHandler", true, false
						)
						if handler != null and handler.has_method("handle_double_click"):
							handler.handle_double_click(target.type)
					return
		if _selected and Globals.options.selection_modifier_pressed():
			deselect()
			return
		select()
