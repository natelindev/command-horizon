extends Node3D

const PathQuery = preload("res://source/match/orders/PathQuery.gd")

var path_query := PathQuery.new()
var hover = null
# Exact route estimates shared within one simulation tick, owned by this match.
var distance_frame = -1
var distance_cache = {}
var connectivity_cache = {}
var _static_obstacles = []
var _last_avoidance_rids := {}
var _avoidance_order_dirty := false

@onready var air = find_child("Air")
@onready var terrain = find_child("Terrain")

@onready var _match = find_parent("Match")


func _ready():
	process_physics_priority = -40000
	var sync_node = _AvoidanceSync.new()
	sync_node.name = "AvoidanceSync"
	add_child(sync_node)
	await _match.ready
	_setup_static_obstacles()


func _physics_process(_delta):
	if (
		terrain._map_geometry == null
		or terrain._navigation_region.navigation_mesh.get_polygon_count() == 0
	):
		return
	var index = load("res://source/match/orders/NavigationConnectivity.gd")
	index.warm(self, 1)
	if hover != null:
		index.warm(self, 1, true)


func _exit_tree():
	for obstacle in _static_obstacles:
		NavigationServer3D.free_rid(obstacle)


func get_navigation_map_rid_by_domain(domain):
	return {
		Constants.Match.Navigation.Domain.AIR: air.navigation_map_rid,
		Constants.Match.Navigation.Domain.TERRAIN: terrain.navigation_map_rid,
	}[domain]


func wait_until_synchronized(domain):
	var navigation_map = get_navigation_map_rid_by_domain(domain)
	# A baked mesh can still be waiting for the server's asynchronous synchronization.
	while (
		NavigationServer3D.map_get_iteration_id(navigation_map) == 0
		or not (
			NavigationServer3D.map_get_closest_point_owner(navigation_map, Vector3.ZERO).is_valid()
		)
	):
		await get_tree().physics_frame


func setup(map):
	hover = load("res://source/match/HoverNavigation.gd").new()
	hover.name = "Hover"
	add_child(hover)
	hover.bake(map)
	assert(_static_obstacles.is_empty())
	air.bake(map)
	terrain.bake(map)
	_setup_static_obstacles()


func _setup_static_obstacles():
	if not _static_obstacles.is_empty():
		return
	for domain in [
		Constants.Match.Navigation.Domain.AIR, Constants.Match.Navigation.Domain.TERRAIN
	]:
		var obstacle = NavigationServer3D.obstacle_create()
		NavigationServer3D.obstacle_set_map(obstacle, get_navigation_map_rid_by_domain(domain))
		var obstacle_y = {
			Constants.Match.Navigation.Domain.AIR: Constants.Match.Air.Y,
			Constants.Match.Navigation.Domain.TERRAIN: 0,
		}[domain]
		NavigationServer3D.obstacle_set_position(obstacle, Vector3(0, obstacle_y, 0))
		if domain == Constants.Match.Navigation.Domain.TERRAIN and _match.map.is_elevated():
			# 2D avoidance skips obstacles above or below an agent; span every tier.
			var floor_y = _match.map.min_height() - 5.0
			NavigationServer3D.obstacle_set_position(obstacle, Vector3(0, floor_y, 0))
			NavigationServer3D.obstacle_set_height(
				obstacle, _match.map.max_height() - floor_y + 5.0
			)
		var obstacle_vertices = [
			Vector3(0, 0, 0),
			Vector3(0, 0, _match.map.size.y),
			Vector3(_match.map.size.x, 0, _match.map.size.y),
			Vector3(_match.map.size.x, 0, 0),
		]
		NavigationServer3D.obstacle_set_vertices(obstacle, obstacle_vertices)
		NavigationServer3D.obstacle_set_avoidance_enabled(obstacle, true)
		NavigationServer3D.obstacle_set_avoidance_layers(
			obstacle,
			Constants.Match.Navigation.AVOIDANCE_UNITS | Constants.Match.Navigation.AVOIDANCE_STATIC
		)
		_static_obstacles.append(obstacle)


func mark_avoidance_order_dirty() -> void:
	_avoidance_order_dirty = true


func sync_avoidance_order(force: bool = false) -> void:
	if not is_instance_valid(_match) or terrain == null or not terrain._is_deterministic():
		return
	if get_tree() != null and get_tree().paused:
		return
	var units = _match.get_units()
	var current_rids := {}
	var changed := force or _avoidance_order_dirty
	for unit in units:
		if not is_instance_valid(unit) or unit.is_queued_for_deletion():
			continue
		var mv = unit.get_node_or_null("Movement")
		if mv == null or not mv.is_inside_tree() or not mv.avoidance_enabled:
			continue
		var rid: RID = mv.get_rid()
		if NavigationServer3D.agent_get_paused(rid):
			continue
		current_rids[rid] = true
		if not _last_avoidance_rids.has(rid):
			changed = true
	if not changed and current_rids.size() == _last_avoidance_rids.size():
		return
	_avoidance_order_dirty = false
	_last_avoidance_rids = current_rids
	var items: Array = []
	for unit in units:
		if not is_instance_valid(unit) or unit.is_queued_for_deletion():
			continue
		var mv = unit.get_node_or_null("Movement")
		if mv == null or not mv.is_inside_tree() or not mv.avoidance_enabled:
			continue
		var rid: RID = mv.get_rid()
		if NavigationServer3D.agent_get_paused(rid):
			continue
		var net_id := str(unit.get_meta("network_id", ""))
		if net_id.is_empty():
			net_id = str(unit.name)
		items.append([net_id, rid])
	items.sort_custom(func(a, b): return a[0].naturalnocasecmp_to(b[0]) < 0)
	for item in items:
		NavigationServer3D.agent_set_avoidance_enabled(item[1], false)
	for item in items:
		NavigationServer3D.agent_set_avoidance_enabled(item[1], true)


class _AvoidanceSync:
	extends Node

	func _ready():
		process_physics_priority = 99999

	func _physics_process(_delta):
		var nav = get_parent()
		if nav != null:
			nav.sync_avoidance_order()
