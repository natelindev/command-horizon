extends NavigationObstacle3D

@export var domain = Constants.Match.Navigation.Domain.TERRAIN:
	set(value):
		domain = value
		var unit = get_parent()
		if unit != null and unit.get("_native_state") != null:
			unit._native_state.domain = value
@export var align_to_navigation = true
@export var path_height_offset = 0.0
@export var sight_height = 3.0
# Optional local XZ outline (any polygon); it turns with the body. Empty uses
# the circular footprint of `radius`.
@export var footprint = PackedVector2Array()

var _synchronized = false

@onready var _match = find_parent("Match")
@onready var _unit = get_parent()


func _ready():
	avoidance_layers |= Constants.Match.Navigation.AVOIDANCE_STATIC
	if affect_navigation_mesh and not _unit.is_in_group("resource_units"):
		add_to_group("sight_blockers")
		var collider = _unit.get_node_or_null("CollisionShape3D")
		if collider != null and "height" in collider.shape:
			sight_height = collider.shape.height

	# Use the same footprint for path planning and circular local avoidance.
	# This includes deposits: their old 0.2 m bake footprint admitted gaps that
	# their 0.6 m avoidance radius could not pass, stranding loaded engineers.
	if affect_navigation_mesh:
		var outline = PackedVector3Array()
		if footprint.is_empty():
			for index in range(16):
				var angle = index * TAU / 16.0
				outline.append(Vector3(cos(angle), 0, sin(angle)) * radius)
		else:
			# Local outline: navigation baking and avoidance both apply the
			# node's global rotation themselves.
			for point in footprint:
				outline.append(Vector3(point.x, 0, point.y))
		vertices = outline
	if _match == null:
		return
	if _match.navigation == null:
		await _match.ready
	await _match.navigation.wait_until_synchronized(domain)
	if footprint.is_empty():
		var origin := global_position
		top_level = true
		global_transform = Transform3D(Basis.IDENTITY, origin)
	set_navigation_map(_match.navigation.get_navigation_map_rid_by_domain(domain))
	if align_to_navigation:
		_align_unit_position_to_navigation()
	if footprint.is_empty():
		global_transform = Transform3D(Basis.IDENTITY, _unit.global_position)
	_affect_navigation_if_needed()
	if not footprint.is_empty():
		_setup_polygon_avoidance()
	_synchronized = true


func _setup_polygon_avoidance():
	# Keep this node's radius for gameplay and baking. Godot reapplies it to
	# avoidance every physics tick, so the outline needs a separate obstacle
	# with no circular proxy extending into otherwise walkable ground.
	var outline = NavigationObstacle3D.new()
	outline.name = "PolygonAvoidance"
	outline.radius = 0.0
	outline.vertices = vertices
	outline.height = height
	outline.avoidance_layers = avoidance_layers
	outline.avoidance_enabled = avoidance_enabled
	avoidance_enabled = false
	add_child(outline)
	outline.set_navigation_map(get_navigation_map())


func _exit_tree():
	if affect_navigation_mesh:
		remove_from_group(Constants.Match.Navigation.DOMAIN_TO_GROUP_MAPPING[domain])
		MatchSignals.schedule_navigation_rebake.emit(domain)


func _align_unit_position_to_navigation():
	var origin = _unit.global_position
	if _match.map.is_elevated():
		# Query from the unit's own tier; from y = 0 a plateau point snaps to the cliff base.
		origin = _match.map.ground_point(Vector2(origin.x, origin.z))
	var aligned = (
		NavigationServer3D.map_get_closest_point(get_navigation_map(), origin)
		- Vector3(0, path_height_offset, 0)
	)
	# Reload baking already contains these footprints. Snapping onto their edges
	# moves static objectives out of their own holes; only align elevation.
	if _match.restoring:
		aligned.x = _unit.global_position.x
		aligned.z = _unit.global_position.z
	_unit.global_position = aligned
	_unit.reset_physics_interpolation()


func _affect_navigation_if_needed():
	if affect_navigation_mesh:
		add_to_group(Constants.Match.Navigation.DOMAIN_TO_GROUP_MAPPING[domain])
		MatchSignals.schedule_navigation_rebake.emit(domain)
