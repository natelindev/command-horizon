extends Node3D

enum BlueprintPositionValidity {
	VALID,
	COLLIDES_WITH_OBJECT,
	NOT_NAVIGABLE,
	NOT_ENOUGH_RESOURCES,
	OUT_OF_MAP,
	STRUCTURE_LIMIT,
	CONDENSER_SPACING,
}

const Bindings = preload("res://source/input/KeyBindings.gd")
const Factions = preload("res://source/match/FactionCatalog.gd")
const Footprint = preload("res://source/match/utils/Footprint.gd")
const ROTATION_BY_KEY_STEP = 45.0
const ROTATION_DEAD_ZONE_DISTANCE = 0.1
const GRID_SNAP = 1.0
const SMELTER_TETHER_RADIUS = 15.0
const SMELTER_SLAG_RADIUS = 8.0
const CONDENSER_EXCLUSION_RADIUS = 8.0
const CONDENSER_LATTICE_RADIUS = 14.0
const REPAIR_DEPOT_RADIUS = 5.0
const POWER_OVERDRIVE_RADIUS = 12.0
const CATALYST_RADIUS = 12.0

const MATERIALS_ROOT = "res://source/match/resources/materials/"
const BLUEPRINT_VALID_PATH = MATERIALS_ROOT + "blueprint_valid.material.tres"
const BLUEPRINT_INVALID_PATH = MATERIALS_ROOT + "blueprint_invalid.material.tres"

var _active_blueprint_node = null
var _pending_structure_radius = null
# Local outline of a polygon-footprint structure (runway airfield); empty otherwise.
var _pending_structure_outline = PackedVector2Array()
var _pending_structure_navmap_rid = null
var _pending_structure_prototype = null
var _blueprint_rotating = false
var _placement_range = null
var _preview_rings: Array = []
var _exclusion_rings: Array = []
var _static_rings: Array = []
var _tethers: Array = []
var _feedback
var _footprint
var _blueprint_materials = []
var _phase = 0.0

@onready var _player = get_parent()
@onready var _match = find_parent("Match")


func _ready():
	var feedback_layer = CanvasLayer.new()
	feedback_layer.layer = 4
	add_child(feedback_layer)
	_feedback = load("res://source/match/hud/PlacementFeedback.gd").new()
	feedback_layer.add_child(_feedback)
	MatchSignals.place_structure.connect(_on_structure_placement_request)
	_blueprint_materials = [
		preload(BLUEPRINT_INVALID_PATH).duplicate(), preload(BLUEPRINT_VALID_PATH).duplicate()
	]


func _process(delta):
	if not _structure_placement_started():
		return
	if not get_tree().paused:
		_phase += delta
	for material in _blueprint_materials:
		material.set_shader_parameter("phase", _phase)
		material.set_shader_parameter("steady", Globals.options.reduced_flashes)


func _input(event):
	if not event is InputEventKey or not _structure_placement_started():
		return
	var focus = get_viewport().gui_get_focus_owner()
	var manager = get_node_or_null("/root/SaveManager")
	if (
		focus is LineEdit
		or focus is TextEdit
		or is_instance_valid(Globals.settings_dialog)
		or (manager != null and is_instance_valid(manager.dialog))
		or (
			"hud" in _match
			and is_instance_valid(_match.hud)
			and "_overlay" in _match.hud
			and _match.hud._overlay != null
		)
	):
		return
	if Bindings.pressed(event, "rotate_structure"):
		_try_rotating_blueprint_by(ROTATION_BY_KEY_STEP)
		get_viewport().set_input_as_handled()


func _unhandled_input(event):
	if not _structure_placement_started():
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_handle_lmb_down_event(event)
	if (
		event is InputEventMouseButton
		and event.button_index == MOUSE_BUTTON_LEFT
		and not event.pressed
	):
		_handle_lmb_up_event(event)
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		_handle_rmb_event(event)
	if event is InputEventMouseMotion:
		_handle_mouse_motion_event(event)


func _handle_lmb_down_event(event):
	get_viewport().set_input_as_handled()
	_set_blueprint_position(event.position)
	_start_blueprint_rotation()


func _handle_lmb_up_event(_event):
	get_viewport().set_input_as_handled()
	var blueprint_position_validity = _calculate_blueprint_position_validity()
	if blueprint_position_validity == BlueprintPositionValidity.VALID:
		_finish_structure_placement()
	elif blueprint_position_validity == BlueprintPositionValidity.NOT_ENOUGH_RESOURCES:
		MatchSignals.not_enough_resources_for_construction.emit(_player)
	_finish_blueprint_rotation()


func _handle_rmb_event(event):
	get_viewport().set_input_as_handled()
	if event.pressed:
		_finish_blueprint_rotation()
		_cancel_structure_placement()


func _handle_mouse_motion_event(event):
	get_viewport().set_input_as_handled()
	if _blueprint_rotation_started():
		_rotate_blueprint_towards_mouse_pos()
	else:
		_set_blueprint_position(event.position)
	var blueprint_position_validity = _calculate_blueprint_position_validity()
	_update_feedback_label(blueprint_position_validity)
	_update_blueprint_color(blueprint_position_validity == BlueprintPositionValidity.VALID)


func _structure_placement_started():
	return _active_blueprint_node != null


func _blueprint_rotation_started():
	return _blueprint_rotating == true


func _calculate_blueprint_position_validity():
	if (
		_player.get_meta("skirmish", false)
		and _player.structure_count() >= Factions.Bastion.STRUCTURE_LIMIT
	):
		return BlueprintPositionValidity.STRUCTURE_LIMIT
	if _active_bluprint_out_of_map():
		return BlueprintPositionValidity.OUT_OF_MAP
	if not _player_has_enough_resources():
		return BlueprintPositionValidity.NOT_ENOUGH_RESOURCES
	if (
		_pending_structure_prototype != null
		and _pending_structure_prototype.resource_path.get_file().get_basename() == "PhaseCondenser"
		and _match != null
		and _match.refining_manager != null
		and not _match.refining_manager.condenser_spacing_ok(
			_player, _active_blueprint_node.global_position
		)
	):
		return BlueprintPositionValidity.CONDENSER_SPACING
	if not _pending_structure_outline.is_empty():
		return _footprint_validity()
	return _radius_validity()


func _radius_validity():
	var placement_validity = Utils.Match.Unit.Placement.validate_agent_placement_position(
		_active_blueprint_node.global_position,
		_pending_structure_radius,
		get_tree().get_nodes_in_group("units") + get_tree().get_nodes_in_group("resource_units"),
		_pending_structure_navmap_rid,
		_match.map
	)
	if placement_validity == Utils.Match.Unit.Placement.COLLIDES_WITH_AGENT:
		return BlueprintPositionValidity.COLLIDES_WITH_OBJECT
	if (
		placement_validity
		in [Utils.Match.Unit.Placement.NOT_NAVIGABLE, Utils.Match.Unit.Placement.NOT_LEVEL]
	):
		return BlueprintPositionValidity.NOT_NAVIGABLE
	return BlueprintPositionValidity.VALID


func _footprint_validity():
	var polygon = Footprint.outline_at(
		_pending_structure_outline, _active_blueprint_node.global_transform
	)
	var map_polygon = _match.map.get_topdown_polygon_2d()
	for point in polygon:
		if not Geometry2D.is_point_in_polygon(point, map_polygon):
			return BlueprintPositionValidity.OUT_OF_MAP
	var validity = Utils.Match.Unit.Placement.validate_footprint_placement(
		polygon,
		get_tree().get_nodes_in_group("units") + get_tree().get_nodes_in_group("resource_units"),
		_pending_structure_navmap_rid,
		_match.map
	)
	if validity == Utils.Match.Unit.Placement.COLLIDES_WITH_AGENT:
		return BlueprintPositionValidity.COLLIDES_WITH_OBJECT
	if validity in [Utils.Match.Unit.Placement.NOT_NAVIGABLE, Utils.Match.Unit.Placement.NOT_LEVEL]:
		return BlueprintPositionValidity.NOT_NAVIGABLE
	return BlueprintPositionValidity.VALID


func _player_has_enough_resources():
	var construction_cost = Factions.cost(
		_player, _pending_structure_prototype.resource_path.get_file().get_basename(), true
	)
	return (
		_player.has_resources(construction_cost)
		and Factions.available(
			_player, _pending_structure_prototype.resource_path.get_file().get_basename(), true
		)
	)


func _active_bluprint_out_of_map():
	return not Geometry2D.is_point_in_polygon(
		Vector2(
			_active_blueprint_node.global_transform.origin.x,
			_active_blueprint_node.global_transform.origin.z
		),
		_match.map.get_topdown_polygon_2d()
	)


func _update_feedback_label(blueprint_position_validity):
	var reason = ""
	match blueprint_position_validity:
		BlueprintPositionValidity.STRUCTURE_LIMIT:
			reason = tr("Structure limit reached (%d).") % 40
		BlueprintPositionValidity.COLLIDES_WITH_OBJECT:
			reason = tr("Something already occupies that spot.")
		BlueprintPositionValidity.NOT_NAVIGABLE:
			reason = tr("Choose clear, level ground.")
		BlueprintPositionValidity.NOT_ENOUGH_RESOURCES:
			reason = tr("Not enough resources.")
		BlueprintPositionValidity.OUT_OF_MAP:
			reason = tr("Outside the battlefield.")
		BlueprintPositionValidity.CONDENSER_SPACING:
			reason = tr("Phase Condensers require 8 m spacing.")
	if reason.is_empty():
		_feedback.clear()
	else:
		_feedback.show_reason(reason, _active_blueprint_node.global_position)


func _start_structure_placement(structure_prototype):
	if _structure_placement_started():
		return
	_pending_structure_prototype = structure_prototype
	_active_blueprint_node = (
		load(Constants.Match.Units.STRUCTURE_BLUEPRINTS[structure_prototype.resource_path])
		. instantiate()
	)
	if _player.faction in Factions.IDS:
		var reference = structure_prototype.instantiate()
		var faction_model = Factions.model_geometry(
			_player.faction, reference.type, reference.radius
		)
		reference.free()
		if faction_model != null:
			_active_blueprint_node.free()
			_active_blueprint_node = Node3D.new()
			_active_blueprint_node.add_child(faction_model)
	var blueprint_origin = Vector3(-999, 0, -999)
	var camera_direction_yless = (
		(get_viewport().get_camera_3d().project_ray_normal(Vector2(0, 0)) * Vector3(1, 0, 1))
		. normalized()
	)
	var rotate_towards = blueprint_origin + camera_direction_yless.rotated(Vector3.UP, PI * 0.75)
	_active_blueprint_node.global_transform = Transform3D(Basis(), blueprint_origin).looking_at(
		rotate_towards, Vector3.UP
	)
	add_child(_active_blueprint_node)
	var temporary_structure_instance = _pending_structure_prototype.instantiate()
	_pending_structure_radius = temporary_structure_instance.radius
	_pending_structure_outline = Footprint.local_outline(temporary_structure_instance)
	_footprint = load("res://source/match/effects/BlueprintFootprint.gd").new()
	_footprint.name = "BlueprintFootprint"
	_footprint.map = _match.map
	_footprint.radius = _pending_structure_radius
	_footprint.outline = _pending_structure_outline
	add_child(_footprint)
	var role = temporary_structure_instance.type
	_footprint.has_portal = (
		role in ["CommandCenter", "Barracks", "VehicleFactory", "AircraftFactory"]
	)
	var geometry = _active_blueprint_node
	var bounds = Factions._bounds(geometry, geometry.transform.affine_inverse())
	var portal = preload("res://source/match/effects/StructureActivity.gd").portal_layout(
		role, _player.faction, bounds
	)
	_footprint.portal = portal.position
	_footprint.portal_direction = portal.direction
	_pending_structure_navmap_rid = (
		find_parent("Match")
		. navigation
		. get_navigation_map_rid_by_domain(temporary_structure_instance.movement_domain)
	)
	var properties = Constants.Match.Units.DEFAULT_PROPERTIES.get(
		structure_prototype.resource_path, {}
	)
	_placement_range = preload("res://source/match/effects/TacticalRangeRing.gd").create(
		properties.get("attack_range")
	)
	if _placement_range != null:
		add_child(_placement_range)
		_placement_range.position = blueprint_origin
	_setup_structure_previews(role, blueprint_origin)
	temporary_structure_instance.free()
	_set_blueprint_position(get_viewport().get_mouse_position())
	var validity = _calculate_blueprint_position_validity()
	_update_feedback_label(validity)
	_update_blueprint_color(validity == BlueprintPositionValidity.VALID)


func _snap_to_grid(pos: Vector3) -> Vector3:
	if Input.is_key_pressed(KEY_ALT):
		return pos
	var sx := roundf(pos.x / GRID_SNAP) * GRID_SNAP
	var sz := roundf(pos.z / GRID_SNAP) * GRID_SNAP
	var sy := pos.y
	if _match != null and _match.map != null and _match.map.has_method("height_at"):
		sy = float(_match.map.height_at(Vector2(sx, sz)))
	return Vector3(sx, sy, sz)


func _make_preview_ring(radius: float, color: Color) -> MeshInstance3D:
	var ring = MeshInstance3D.new()
	var torus = TorusMesh.new()
	torus.inner_radius = maxf(0.1, radius - 0.09)
	torus.outer_radius = radius + 0.09
	torus.rings = 48
	torus.ring_segments = 6
	ring.mesh = torus
	var mat = StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 0.9
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring.material_override = mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return ring


func _make_tether_beam(origin: Vector3, target_pos: Vector3, color: Color) -> MeshInstance3D:
	var flat_a := Vector2(origin.x, origin.z)
	var flat_b := Vector2(target_pos.x, target_pos.z)
	var dist := flat_a.distance_to(flat_b)
	var beam = MeshInstance3D.new()
	var box = BoxMesh.new()
	box.size = Vector3(0.14, 0.05, maxf(0.1, dist))
	beam.mesh = box
	var mat = StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = Color(color.r, color.g, color.b, 1.0)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beam.material_override = mat
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(beam)
	var mid = (origin + target_pos) * 0.5 + Vector3.UP * 0.2
	var look_tgt = target_pos + Vector3.UP * 0.2
	beam.global_position = mid
	if not mid.is_equal_approx(look_tgt):
		beam.look_at(look_tgt, Vector3.UP)
	return beam


func _setup_catalyst_previews() -> void:
	if _match == null or _match.map == null or not "points_of_interest" in _match.map:
		return
	var players_mod = load("res://source/match/Players.gd")
	for site in _match.map.points_of_interest:
		if (
			not is_instance_valid(site)
			or site.is_queued_for_deletion()
			or not ("kind" in site)
			or site.kind != "refinery"
			or site.hp <= 0.0
		):
			continue
		if site.player != null and players_mod.allied(site.player, _player):
			var cat_ring = _make_preview_ring(CATALYST_RADIUS, Color(0.36, 0.90, 0.78, 0.45))
			add_child(cat_ring)
			cat_ring.global_position = site.global_position + Vector3.UP * 0.085
			_static_rings.append(cat_ring)


func _setup_structure_previews(role: String, origin: Vector3) -> void:
	_clear_structure_previews()
	if role == "RepairDepot":
		var r = _make_preview_ring(REPAIR_DEPOT_RADIUS, Color(0.42, 0.92, 0.65, 0.65))
		add_child(r)
		r.global_position = origin + Vector3.UP * 0.08
		_preview_rings.append(r)
	elif role == "PowerPlant" and _player.faction == "helix":
		var r = _make_preview_ring(POWER_OVERDRIVE_RADIUS, Color(0.38, 0.88, 0.98, 0.55))
		add_child(r)
		r.global_position = origin + Vector3.UP * 0.08
		_preview_rings.append(r)
	elif role == "ForwardRefinery":
		var r = _make_preview_ring(SMELTER_TETHER_RADIUS, Color(0.95, 0.78, 0.34, 0.55))
		add_child(r)
		r.global_position = origin + Vector3.UP * 0.08
		_preview_rings.append(r)
		var r_prof = load("res://source/match/economy/RefiningProfile.gd")
		if r_prof.has_tech(_player, "slag_recirculation"):
			var sr = _make_preview_ring(SMELTER_SLAG_RADIUS, Color(0.98, 0.56, 0.24, 0.55))
			add_child(sr)
			sr.global_position = origin + Vector3.UP * 0.085
			_preview_rings.append(sr)
		_setup_catalyst_previews()
	elif role == "PhaseCondenser":
		var lat = _make_preview_ring(CONDENSER_LATTICE_RADIUS, Color(0.38, 0.88, 0.98, 0.50))
		add_child(lat)
		lat.global_position = origin + Vector3.UP * 0.08
		_preview_rings.append(lat)
		for u in _player.get_children():
			if (
				is_instance_valid(u)
				and not u.is_queued_for_deletion()
				and "type" in u
				and u.type == "PhaseCondenser"
			):
				var ex = _make_preview_ring(CONDENSER_EXCLUSION_RADIUS, Color(0.95, 0.28, 0.25, 0.65))
				add_child(ex)
				ex.global_position = u.global_position + Vector3.UP * 0.09
				_exclusion_rings.append(ex)
		_setup_catalyst_previews()


func _refresh_structure_previews() -> void:
	if not is_instance_valid(_active_blueprint_node):
		return
	var origin: Vector3 = _active_blueprint_node.global_position
	for ring in _preview_rings:
		if is_instance_valid(ring):
			ring.global_position = origin + Vector3.UP * 0.08
	var role: String = (
		String(_pending_structure_prototype.resource_path).get_file().get_basename()
		if _pending_structure_prototype != null
		else ""
	)
	for t in _tethers:
		if is_instance_valid(t):
			t.queue_free()
	_tethers.clear()
	var flat_a := Vector2(origin.x, origin.z)
	if role == "ForwardRefinery":
		var max_sq := SMELTER_TETHER_RADIUS * SMELTER_TETHER_RADIUS
		var deposits := get_tree().get_nodes_in_group("resource_units")
		for dep in deposits:
			if not is_instance_valid(dep) or dep.is_queued_for_deletion():
				continue
			var d_pos: Vector3 = dep.global_position
			var dist_sq := flat_a.distance_squared_to(Vector2(d_pos.x, d_pos.z))
			if dist_sq <= max_sq and dist_sq > 0.01:
				_tethers.append(_make_tether_beam(origin, d_pos, Color(0.98, 0.80, 0.26, 0.82)))
		var r_prof = load("res://source/match/economy/RefiningProfile.gd")
		if r_prof.has_tech(_player, "slag_recirculation"):
			var slag_sq := SMELTER_SLAG_RADIUS * SMELTER_SLAG_RADIUS
			for u in _player.get_children():
				if (
					not is_instance_valid(u)
					or u.is_queued_for_deletion()
					or not ("type" in u)
					or u.type not in ["VehicleFactory", "AircraftFactory"]
				):
					continue
				if u.has_method("is_constructed") and not u.is_constructed():
					continue
				var u_pos: Vector3 = u.global_position
				var dist_sq := flat_a.distance_squared_to(Vector2(u_pos.x, u_pos.z))
				if dist_sq <= slag_sq and dist_sq > 0.01:
					_tethers.append(_make_tether_beam(origin, u_pos, Color(0.98, 0.56, 0.24, 0.82)))
	elif role == "PhaseCondenser":
		var min_sq := CONDENSER_EXCLUSION_RADIUS * CONDENSER_EXCLUSION_RADIUS
		var max_sq := CONDENSER_LATTICE_RADIUS * CONDENSER_LATTICE_RADIUS
		for u in _player.get_children():
			if (
				not is_instance_valid(u)
				or u.is_queued_for_deletion()
				or not ("type" in u)
				or u.type != "PhaseCondenser"
			):
				continue
			var u_pos: Vector3 = u.global_position
			var dist_sq := flat_a.distance_squared_to(Vector2(u_pos.x, u_pos.z))
			if dist_sq >= min_sq and dist_sq <= max_sq:
				_tethers.append(_make_tether_beam(origin, u_pos, Color(0.38, 0.88, 0.98, 0.82)))


func _clear_structure_previews() -> void:
	for arr in [_preview_rings, _exclusion_rings, _static_rings, _tethers]:
		for item in arr:
			if is_instance_valid(item):
				item.queue_free()
		arr.clear()


func _set_blueprint_position(mouse_pos_2d):
	var mouse_pos_3d = get_viewport().get_camera_3d().get_ray_intersection(mouse_pos_2d)
	if mouse_pos_3d == null:
		return
	var final_pos = _snap_to_grid(mouse_pos_3d)
	_active_blueprint_node.global_transform.origin = final_pos
	_feedback.world_position = final_pos
	if is_instance_valid(_placement_range):
		_placement_range.global_position = final_pos + Vector3.UP * .065
	_refresh_structure_previews()


func _update_blueprint_color(blueprint_position_is_valid):
	var material_to_set = _blueprint_materials[1 if blueprint_position_is_valid else 0]
	if "material_override" in _active_blueprint_node:
		_active_blueprint_node.material_override = material_to_set
	for child in _active_blueprint_node.find_children("*", "", true, false):
		if "material_override" in child:
			child.material_override = material_to_set
	if is_instance_valid(_footprint):
		_footprint.refresh(_active_blueprint_node.global_transform, blueprint_position_is_valid)
	_refresh_structure_previews()


func _cancel_structure_placement():
	if _structure_placement_started():
		_feedback.clear()
		_clear_structure_previews()
		_active_blueprint_node.queue_free()
		_active_blueprint_node = null
		if is_instance_valid(_placement_range):
			_placement_range.queue_free()
		_placement_range = null
		if is_instance_valid(_footprint):
			_footprint.queue_free()
		_footprint = null


func _finish_structure_placement():
	var gate = load("res://source/match/network/NetworkGate.gd")
	if gate.intercept(
		_player,
		{
			"kind": "build",
			"role": _pending_structure_prototype.resource_path.get_file().get_basename(),
			"point": gate.Protocol.quantize(_active_blueprint_node.global_position),
			"angle": roundi(rad_to_deg(_active_blueprint_node.global_rotation.y) * 1000.0)
		}
	):
		_cancel_structure_placement()
		return
	if _player_has_enough_resources():
		var structure_name = _pending_structure_prototype.resource_path.get_file().get_basename()
		var construction_cost = Factions.cost(_player, structure_name, true)
		_player.subtract_resources(construction_cost)
		MatchSignals.setup_and_spawn_unit.emit(
			_pending_structure_prototype.instantiate(),
			_active_blueprint_node.global_transform,
			_player
		)
		if Input.is_key_pressed(KEY_SHIFT) and _player_has_enough_resources():
			# Continuous shift-building keeps blueprint active for repeated placement
			return
	_cancel_structure_placement()


func _start_blueprint_rotation():
	_blueprint_rotating = true


func _try_rotating_blueprint_by(degrees):
	if not _structure_placement_started():
		return
	_active_blueprint_node.global_transform.basis = (
		_active_blueprint_node.global_transform.basis.rotated(Vector3.UP, deg_to_rad(degrees))
	)
	var validity = _calculate_blueprint_position_validity()
	_update_feedback_label(validity)
	_update_blueprint_color(validity == BlueprintPositionValidity.VALID)


func _rotate_blueprint_towards_mouse_pos():
	var mouse_pos_2d = get_viewport().get_mouse_position()
	var mouse_pos_3d = get_viewport().get_camera_3d().get_ray_intersection(mouse_pos_2d)
	if mouse_pos_3d == null:
		return
	var mouse_pos_yless = mouse_pos_3d * Vector3(1, 0, 1)
	var blueprint_pos_3d = _active_blueprint_node.global_transform.origin
	var blueprint_pos_yless = blueprint_pos_3d * Vector3(1, 0, 1)
	if mouse_pos_yless.distance_to(blueprint_pos_yless) < ROTATION_DEAD_ZONE_DISTANCE:
		return
	var rotation_target = Vector3(mouse_pos_yless.x, blueprint_pos_3d.y, mouse_pos_yless.z)
	if rotation_target.is_equal_approx(_active_blueprint_node.global_transform.origin):
		return
	_active_blueprint_node.global_transform = _active_blueprint_node.global_transform.looking_at(
		rotation_target, Vector3.UP
	)


func _finish_blueprint_rotation():
	_blueprint_rotating = false


func _on_structure_placement_request(structure_prototype):
	_start_structure_placement(structure_prototype)
