extends Camera3D

const Bindings = preload("res://source/input/KeyBindings.gd")

const EXPECTED_X_ROTATION_DEGREES = -30.0
const EXPECTED_PROJECTION = PROJECTION_ORTHOGONAL
const TRAUMA_DECAY = 1.9
const MAX_H_OFFSET = 0.35
const MAX_V_OFFSET = 0.35
const RAY_MARCH_STEP = 0.25  # horizontal metres per terrain sample

@export_group("Size")
@export var size_min = 1
@export var size_max = 20
@export_group("Movement")
@export var screen_margin_for_movement = 2  # px
@export var movement_speed = 1.1
@export var pan_acceleration = 14.0
@export var pan_damping = 18.0
@export var bounding_planes: Array[Plane] = []
@export_group("Rotation")
@export var mouse_rotation_speed = 0.005  # [rad/px]
@export var arrowkey_rotation_speed = 2  # [rad/s]
@export var default_y_rotation_degrees = 0.0
@export var reference_plane_for_rotation = Plane(Vector3.UP, 0.0)
@export_group("View")
@export var visible_height_min = -10
@export var visible_height_max = 10

var trauma = 0.0
var _trauma_clock = 0.0
var _mouse_pos_when_rotation_started = null
var _camera_global_pos_when_rotation_started = null
var _zoom_target = NAN
var _zoom_anchor = Vector2.ZERO
var _map = null
var _pan_velocity = Vector3.ZERO
var _grab_anchor = null
var _cinematic_active := false
var _bookmarks: Dictionary = {}


func _ready():
	# Input follows the display, independently of the 30 Hz battle simulation.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	assert(projection == EXPECTED_PROJECTION, "unexpected projection")
	assert(
		is_equal_approx(rotation_degrees.x, EXPECTED_X_ROTATION_DEGREES), "unexptected X rotation"
	)
	_align_camera_properties_to_current_size()


func add_trauma(_amount: float):
	# Kept as a safe compatibility entry point. Combat has no camera authority.
	_clear_trauma()


func begin_campaign_cinematic() -> bool:
	_cinematic_active = _campaign_mode() and not Globals.options.reduced_flashes
	_clear_trauma()
	return _cinematic_active


func cinematic_impulse(amount: float) -> bool:
	if not _cinematic_allowed() or not is_finite(amount) or get_tree().paused:
		_clear_trauma()
		return false
	trauma = clampf(trauma + maxf(0.0, amount), 0.0, 1.0)
	return true


func end_campaign_cinematic():
	_cinematic_active = false
	_clear_trauma()


func _campaign_mode() -> bool:
	var game = get_parent()
	return game != null and "settings" in game and game.settings.mission_id != ""


func _cinematic_allowed() -> bool:
	return _cinematic_active and _campaign_mode() and not Globals.options.reduced_flashes


func _clear_trauma():
	trauma = 0.0
	h_offset = 0.0
	v_offset = 0.0
	_trauma_clock = 0.0


func _update_trauma(delta: float):
	if not _cinematic_allowed():
		end_campaign_cinematic()
		return
	if get_tree().paused:
		return
	if trauma > 0.0:
		_trauma_clock += delta * 35.0
		trauma = maxf(0.0, trauma - delta * TRAUMA_DECAY)
		var shake = trauma * trauma
		h_offset = sin(_trauma_clock * 1.6) * MAX_H_OFFSET * shake
		v_offset = cos(_trauma_clock * 2.1) * MAX_V_OFFSET * shake
	elif h_offset != 0.0 or v_offset != 0.0:
		h_offset = 0.0
		v_offset = 0.0


func _process(delta: float):
	# Mode switches and restored legacy offsets cannot bypass the guarded API.
	if not _cinematic_allowed():
		end_campaign_cinematic()
	# Preserve the existing camera-disable API used by previews and scripted scenes.
	if not is_physics_processing():
		_cancel_pan()
		_stop_rotation()
		return
	var realtime_delta = delta / maxf(Engine.time_scale, .001)
	_update_trauma(realtime_delta)
	var focus = get_viewport().gui_get_focus_owner()
	if focus is LineEdit or focus is TextEdit:
		_cancel_pan()
		return
	_advance_zoom(realtime_delta)
	if (
		(_grab_anchor != null or _is_rotating())
		and not Input.is_mouse_button_pressed(MOUSE_BUTTON_MIDDLE)
	):
		_cancel_pan()
		_stop_rotation()
	_try_handling_movement(realtime_delta)
	_try_handling_arrowkey_rotation(realtime_delta)


func _physics_process(_delta: float):
	pass


func _input(event: InputEvent):
	# A release over HUD controls must still end a drag started on the map.
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_MIDDLE:
		if not event.pressed:
			_stop_rotation()
			_grab_anchor = null

	elif event is InputEventMouseMotion and (_grab_anchor != null or _is_rotating()):
		# Keep a map gesture attached when the pointer crosses HUD controls.
		_try_handling_mouse_rotation(event)
		get_viewport().set_input_as_handled()


func _notification(what):
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_PAUSED]:
		_cancel_pan()
		_stop_rotation()


func _cancel_pan():
	_pan_velocity = Vector3.ZERO
	_grab_anchor = null


func _unhandled_input(event: InputEvent):
	if event is InputEventKey and event.pressed and not event.echo:
		if Bindings.pressed(event, "reset_camera_rotation"):
			_reset_rotation()
			get_viewport().set_input_as_handled()
			return
		for idx in range(1, 5):
			if Bindings.pressed(event, "camera_bookmark_set_%d" % idx):
				_bookmarks[idx] = global_position
				get_viewport().set_input_as_handled()
				return
			if Bindings.pressed(event, "camera_bookmark_%d" % idx):
				if _bookmarks.has(idx):
					_cancel_pan()
					_stop_rotation()
					_zoom_target = NAN
					global_position = _bookmarks[idx]
					reset_physics_interpolation()
				get_viewport().set_input_as_handled()
				return
	_try_handling_zoom(event)
	_try_handling_mouse_rotation(event)


func set_size_safely(a_size: float):
	_zoom_target = NAN
	if a_size == size:
		return
	size = clamp(a_size, size_min, size_max)
	_align_camera_properties_to_current_size()
	reset_physics_interpolation()


func set_position_safely(target_position: Vector3):
	_cancel_pan()
	_stop_rotation()
	_zoom_target = NAN
	global_transform.origin = _target_position_to_camera_position(target_position)
	reset_physics_interpolation()


func get_ray_intersection(mouse_pos: Vector2) -> Variant:
	var map = _battle_map()
	if map == null or not map.is_elevated():
		return get_ray_intersection_with_plane(mouse_pos, reference_plane_for_rotation)
	return _terrain_intersection(project_ray_origin(mouse_pos), project_ray_normal(mouse_pos), map)


func get_ray_intersection_with_plane(mouse_pos: Vector2, plane: Plane) -> Variant:
	return plane.intersects_ray(project_ray_origin(mouse_pos), project_ray_normal(mouse_pos))


func _battle_map():
	if not is_instance_valid(_map) or not _map.is_inside_tree():
		_map = get_tree().get_first_node_in_group("battle_map") if is_inside_tree() else null
	return _map


# March down the ray from the highest tier until it passes below the gameplay
# ground, then refine. Deterministic and independent of physics frames.
func _terrain_intersection(origin: Vector3, direction: Vector3, map) -> Variant:
	var top = Plane(Vector3.UP, map.max_height() + 0.01).intersects_ray(origin, direction)
	if top == null:
		return null
	var horizontal = Vector2(direction.x, direction.z).length()
	var step = RAY_MARCH_STEP / horizontal if horizontal > 0.001 else map.max_height() + 1.0
	var above: Vector3 = top
	var drop = map.max_height() - map.min_height() + 2.0
	for _index in range(int(drop / maxf(-direction.y * step, 0.001)) + 1):
		var below: Vector3 = above + direction * step
		if below.y <= map.height_at(Vector2(below.x, below.z)):
			for _refinement in range(10):
				var middle = (above + below) / 2.0
				if middle.y <= map.height_at(Vector2(middle.x, middle.z)):
					below = middle
				else:
					above = middle
			return map.ground_point(Vector2(below.x, below.z))
		above = below
	return Plane(Vector3.UP, 0.0).intersects_ray(origin, direction)


func _try_handling_movement(delta: float) -> bool:
	if _is_rotating() or _grab_anchor != null:
		_pan_velocity = Vector3.ZERO
		return false
	var screen = _calculate_screen_move_vector()
	var target = (
		Vector3(screen.normalized().x, 0, screen.normalized().y * 2.0).rotated(
			Vector3.UP, rotation.y
		)
		* movement_speed
		* Globals.options.camera_speed
		* size
	)
	_advance_pan(target, delta)
	return not _pan_velocity.is_zero_approx()


func _advance_pan(target: Vector3, delta: float):
	# Integrate the exponential response exactly so travel/coast match at 30–240 Hz.
	var rate = maxf(.01, pan_damping if target.is_zero_approx() else pan_acceleration)
	var decay = exp(-rate * delta)
	global_position += target * delta + (_pan_velocity - target) * (1.0 - decay) / rate
	_pan_velocity = target + (_pan_velocity - target) * decay
	if _pan_velocity.length_squared() < .000001:
		_pan_velocity = Vector3.ZERO
	_align_position_to_bounding_planes()


func _calculate_screen_move_vector() -> Vector2:
	var viewport_size = get_viewport().get_visible_rect().size
	var mouse_pos = get_viewport().get_mouse_position()

	var hud = get_parent().get("hud")
	var left_blocked = (
		is_instance_valid(hud)
		and hud.has_method("ability_owns_camera_binding")
		and hud.ability_owns_camera_binding("move_map_left")
	)
	var right_blocked = (
		is_instance_valid(hud)
		and hud.has_method("ability_owns_camera_binding")
		and hud.ability_owns_camera_binding("move_map_right")
	)
	var up_blocked = (
		is_instance_valid(hud)
		and hud.has_method("ability_owns_camera_binding")
		and hud.ability_owns_camera_binding("move_map_up")
	)
	var down_blocked = (
		is_instance_valid(hud)
		and hud.has_method("ability_owns_camera_binding")
		and hud.ability_owns_camera_binding("move_map_down")
	)

	var x_axis = (
		(0.0 if right_blocked else float(Bindings.held("move_map_right")))
		- (0.0 if left_blocked else float(Bindings.held("move_map_left")))
	)
	var y_axis = (
		(0.0 if down_blocked else float(Bindings.held("move_map_down")))
		- (0.0 if up_blocked else float(Bindings.held("move_map_up")))
	)
	var move_vector = Vector2(x_axis, y_axis)

	if not Globals.options.edge_scrolling:
		return move_vector

	if mouse_pos.x <= screen_margin_for_movement:
		move_vector.x = -1

	if mouse_pos.x >= viewport_size.x - screen_margin_for_movement:
		move_vector.x = 1

	if mouse_pos.y <= screen_margin_for_movement:
		move_vector.y = -1

	if mouse_pos.y >= viewport_size.y - screen_margin_for_movement:
		move_vector.y = 1

	return move_vector


func _try_handling_zoom(event: InputEvent):
	if not event is InputEventMouseButton or not event.is_pressed():
		return
	if event.button_index == MOUSE_BUTTON_WHEEL_UP:
		_zoom_in()
	elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		_zoom_out()


func _zoom_in():
	_request_zoom(-Globals.options.zoom_speed)


func _zoom_out():
	_request_zoom(Globals.options.zoom_speed)


func _request_zoom(step: float):
	_zoom_target = clampf(
		(size if is_nan(_zoom_target) else _zoom_target) + step, size_min, size_max
	)
	_zoom_anchor = get_viewport().get_mouse_position()


func _advance_zoom(delta: float):
	if is_nan(_zoom_target):
		return
	var before = get_ray_intersection(_zoom_anchor)
	size = lerpf(size, _zoom_target, 1.0 - exp(-18.0 * delta))
	if absf(size - _zoom_target) < .005:
		size = _zoom_target
		_zoom_target = NAN
	_align_camera_properties_to_current_size()
	var after = get_ray_intersection(_zoom_anchor)
	if before is Vector3 and after is Vector3:
		global_position += before - after
	_align_position_to_bounding_planes()


func _try_handling_arrowkey_rotation(delta: float):
	if _is_rotating() or _grab_anchor != null:
		return
	var hud = get_parent().get("hud")
	var clockwise = Bindings.held("rotate_map_clockwise")
	var counterclockwise = Bindings.held("rotate_map_counterclockwise")
	if is_instance_valid(hud) and hud.has_method("ability_owns_camera_binding"):
		clockwise = clockwise and not hud.ability_owns_camera_binding("rotate_map_clockwise")
		counterclockwise = (
			counterclockwise and not hud.ability_owns_camera_binding("rotate_map_counterclockwise")
		)
	var angle_radians = (
		delta * (float(clockwise) - float(counterclockwise)) * arrowkey_rotation_speed
	)
	if not is_zero_approx(angle_radians):
		_rotate_from_reference_position_by(global_position, angle_radians)


func _try_handling_mouse_rotation(event: InputEvent):
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_MIDDLE:
		if not event.pressed:
			_stop_rotation()
			_grab_anchor = null
		elif event.alt_pressed:
			_cancel_pan()
			if event.double_click:
				_reset_rotation()
			else:
				_start_rotation(event)
		else:
			_stop_rotation()
			_pan_velocity = Vector3.ZERO
			_grab_anchor = get_ray_intersection(event.position)
	elif event is InputEventMouseMotion:
		if _is_rotating():
			var angle = (
				(event.position.x - _mouse_pos_when_rotation_started.x) * mouse_rotation_speed
			)
			_rotate_from_reference_position_by(_camera_global_pos_when_rotation_started, angle)
		elif _grab_anchor != null:
			_grab_map(event.position)


func _grab_map(pointer: Vector2):
	# Intersect a plane at the grabbed ground height: no slipping on slopes or
	# jumping when the pointer crosses a cliff into another terrain tier.
	var point = get_ray_intersection_with_plane(pointer, Plane(Vector3.UP, _grab_anchor.y))
	if point is Vector3:
		global_position += (_grab_anchor - point) * Vector3(1, 0, 1)
		_align_position_to_bounding_planes()


func _reset_rotation():
	var pivot_point = _calculate_pivot_point()
	if pivot_point == null:
		return
	var camera_position = global_position
	var camera_position_yless = camera_position * Vector3(1, 0, 1)
	var pivot_point_yless = pivot_point * Vector3(1, 0, 1)
	var pivot_to_camera_distance_yless = camera_position_yless.distance_to(pivot_point_yless)
	var new_camera_position_yless = (
		pivot_point_yless
		- (
			Vector3(0, 0, -1).normalized().rotated(
				-Vector3.UP, deg_to_rad(-default_y_rotation_degrees)
			)
			* pivot_to_camera_distance_yless
		)
	)
	global_position = Vector3(
		new_camera_position_yless.x, camera_position.y, new_camera_position_yless.z
	)
	global_transform = global_transform.looking_at(pivot_point, Vector3(0, 1, 0))
	reset_physics_interpolation()


func _start_rotation(event: InputEvent):
	_mouse_pos_when_rotation_started = event.position
	_camera_global_pos_when_rotation_started = global_transform.origin


func _stop_rotation():
	_mouse_pos_when_rotation_started = null


func _rotate_from_reference_position_by(reference_position: Vector3, angle_radians: float):
	var pivot_point = _calculate_pivot_point()
	if pivot_point == null:
		return
	var diff_vec = reference_position - pivot_point
	var rotated_diff_vec = diff_vec.rotated(-Vector3.UP, angle_radians)
	var rotated_reference_position = pivot_point + rotated_diff_vec
	global_position = rotated_reference_position
	global_transform = global_transform.looking_at(pivot_point, Vector3.UP)
	if not Engine.is_in_physics_frame():
		reset_physics_interpolation()


func _is_rotating() -> bool:
	return _mouse_pos_when_rotation_started != null


func _calculate_pivot_point() -> Vector3:
	var screen_center_pos_2d = get_viewport().get_visible_rect().size / 2.0
	return get_ray_intersection_with_plane(screen_center_pos_2d, reference_plane_for_rotation)


func _align_camera_properties_to_current_size():
	_align_camera_properties_to_size(size)


func _align_camera_properties_to_size(a_size: float):
	_align_camera_position_to_size(a_size)
	_align_camera_far_to_size(a_size)


func _align_camera_position_to_size(a_size: float):
	var alpha_degrees = 60
	var beta_degrees = 90 - alpha_degrees
	var target_height = (
		a_size * sin(deg_to_rad(alpha_degrees)) / 2.0
		+ sin(deg_to_rad(beta_degrees))
		+ visible_height_max
	)
	var target_camera_plane = Plane(Vector3.UP, target_height)
	var camera_ray_normal = project_ray_normal(Vector2(0, 0))
	var target_camera_pos = target_camera_plane.intersects_ray(
		global_transform.origin, camera_ray_normal
	)
	if target_camera_pos == null:
		target_camera_pos = target_camera_plane.intersects_ray(
			global_transform.origin, -camera_ray_normal
		)
	global_transform.origin = target_camera_pos


func _align_camera_far_to_size(a_size: float):
	var up = (project_position(Vector2(0, 0), 0) - project_position(Vector2(0, 1), 0)).normalized()
	var camera_ray_begin = project_position(Vector2(0, 0), 0) + up * (a_size - size) / 2.0
	var camera_ray_normal = project_ray_normal(Vector2(0, 0))
	var min_visible_plane = Plane(Vector3.UP, visible_height_min)
	var ray_intersection = min_visible_plane.intersects_ray(camera_ray_begin, camera_ray_normal)
	far = ceil(ray_intersection.distance_to(camera_ray_begin))


func _align_position_to_bounding_planes():
	var pivot_point = _calculate_pivot_point()
	var aligned_pivot_point = _clamp_position_to_bounding_planes(pivot_point)
	var diff = aligned_pivot_point - pivot_point
	global_transform.origin += diff
	for plane in bounding_planes:
		if plane.distance_to(aligned_pivot_point) <= .0001 and _pan_velocity.dot(plane.normal) < 0:
			_pan_velocity -= plane.normal * _pan_velocity.dot(plane.normal)


func _clamp_position_to_bounding_planes(a_position: Vector3) -> Vector3:
	for bounding_plane in bounding_planes:
		if not bounding_plane.is_point_over(a_position):
			a_position = a_position - bounding_plane.normal * bounding_plane.distance_to(a_position)
	return a_position


func _target_position_to_camera_position(target_position: Vector3) -> Vector3:
	target_position = _clamp_position_to_bounding_planes(target_position)
	var screen_center_pos_2d = get_viewport().get_visible_rect().size / 2.0
	var camera_ray = project_ray_normal(screen_center_pos_2d)
	var target_plane = Plane(Vector3.UP, target_position.y)
	var intersection = target_plane.intersects_ray(global_transform.origin, camera_ray)
	var offset_yless = (target_position - intersection) * Vector3(1, 0, 1)
	return global_transform.origin + offset_yless
