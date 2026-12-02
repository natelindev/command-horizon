extends RefCounted

const MODIFIER_MASK := KEY_MASK_SHIFT | KEY_MASK_CTRL | KEY_MASK_ALT | KEY_MASK_META
const MODIFIER_KEYS := [
	[KEY_MASK_SHIFT, KEY_SHIFT],
	[KEY_MASK_CTRL, KEY_CTRL],
	[KEY_MASK_ALT, KEY_ALT],
	[KEY_MASK_META, KEY_META],
]

var _tree: SceneTree = null
var _strict_missing := false
var _status := "PASS"
var _reason := ""
var _details: Array[String] = []
var _script_cache := {}
var _tracked_nodes: Array[Node] = []
var _temp_paths: Array[String] = []
var _serial := 0
var _baseline_root_ids := {}
var _baseline_options := {}
var _baseline_physics_hz := 30
var _baseline_orphans := 0.0
var _baseline_flags := {}
var _held_keys := {}
var _held_buttons := {}
var _error_logger = null


class RuntimeErrors:
	extends Logger
	var messages: Array[String] = []
	var _mutex := Mutex.new()

	func _log_error(
		_function: String,
		file: String,
		line: int,
		code: String,
		rationale: String,
		_notify: bool,
		type: int,
		_backtraces: Array
	) -> void:
		if type == ERROR_TYPE_WARNING:
			return
		_mutex.lock()
		messages.append("%s:%d: %s %s" % [file, line, code, rationale])
		_mutex.unlock()


func _init(tree: SceneTree, strict_missing: bool = false, baseline: Dictionary = {}) -> void:
	_tree = tree
	_strict_missing = strict_missing
	_capture_baseline(baseline)
	_error_logger = RuntimeErrors.new()
	OS.add_logger(_error_logger)


func require_script(res_path: String) -> Script:
	var loaded := load_script(res_path)
	if loaded is Script:
		return loaded
	skip_missing("Missing or invalid script: " + res_path)
	return null


func require_scene(res_path: String) -> PackedScene:
	var loaded := load_script(res_path)
	if loaded is PackedScene:
		return loaded
	skip_missing("Missing or invalid scene: " + res_path)
	return null


func load_script(res_path: String) -> Resource:
	if _script_cache.has(res_path):
		return _script_cache[res_path]
	if not ResourceLoader.exists(res_path):
		return null
	var loaded := ResourceLoader.load(res_path)
	if loaded != null:
		_script_cache[res_path] = loaded
	return loaded


func has_symbol(target: Variant, symbol: String) -> bool:
	var found := false
	if target != null and not symbol.is_empty():
		if target is Dictionary:
			found = target.has(symbol)
		elif target is Object and is_instance_valid(target):
			found = target.has_method(symbol) or (symbol in target)
			if not found and target is Script:
				found = _script_has_symbol(target, symbol)
	return found


func require_symbol(target: Variant, symbol: String, context: String = "") -> bool:
	if has_symbol(target, symbol):
		return true
	var label := context if not context.is_empty() else str(target)
	skip_missing("Missing symbol '%s' in %s" % [symbol, label])
	return false


func autoload(node_name: String) -> Node:
	if _tree == null or _tree.root == null:
		return null
	return _tree.root.get_node_or_null(node_name)


func boot_scene(scene_path: String) -> Node:
	var scene := require_scene(scene_path)
	if scene == null:
		return null
	var node := scene.instantiate()
	if node == null:
		fail("Failed to instantiate scene", scene_path)
		return null
	track_node(node)
	_tree.root.add_child(node)
	_tree.current_scene = node
	await advance_frames(2, false)
	var saves := autoload("SaveManager")
	if saves != null and "autosaves_enabled" in saves:
		saves.autosaves_enabled = false
	return node


func start_skirmish(options: Dictionary = {}) -> Node:
	var settings_script := require_script("res://source/data-model/MatchSettings.gd")
	var player_script := require_script("res://source/data-model/PlayerSettings.gd")
	var skirmish_path := String(options.get("scene_path", "res://source/match/Skirmish.tscn"))
	var map_path := String(options.get("map_path", "res://source/match/maps/BastionDesert.tscn"))
	var skirmish_scene := require_scene(skirmish_path)
	var map_scene := require_scene(map_path)
	if (
		settings_script == null
		or player_script == null
		or skirmish_scene == null
		or map_scene == null
	):
		return null
	var settings := _build_match_settings(settings_script, player_script, map_path, options)
	var game := skirmish_scene.instantiate()
	game.settings = settings
	game.map = map_scene.instantiate()
	track_node(game)
	_tree.root.add_child(game)
	_tree.current_scene = game
	var cam := game.get_node_or_null("IsometricCamera3D")
	if cam != null and not bool(options.get("enable_camera", false)):
		cam.set_physics_process(false)
	var saves := autoload("SaveManager")
	if saves != null and "autosaves_enabled" in saves:
		saves.autosaves_enabled = false
	var warmup := int(options.get("warmup_frames", 45))
	await advance_frames(warmup, true)
	return game


func advance_frames(count: int = 1, physics: bool = true) -> void:
	for _i in range(maxi(0, count)):
		if physics:
			await _tree.physics_frame
		else:
			await _tree.process_frame


func wait_until(predicate: Callable, max_frames: int = 180, physics: bool = true) -> bool:
	for _i in range(maxi(0, max_frames)):
		if predicate.call():
			return true
		await advance_frames(1, physics)
	return predicate.call()


func push_key(keycode: int, modifiers: int = 0) -> void:
	var mod_mask := modifiers | (keycode & MODIFIER_MASK)
	var base_key := keycode & ~MODIFIER_MASK
	var pressed_mods := _press_modifiers(mod_mask, base_key)
	for pressed in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = base_key as Key
		ev.physical_keycode = base_key as Key
		ev.unicode = base_key if pressed and base_key >= 32 and base_key < 127 else 0
		ev.pressed = pressed
		_apply_modifiers(ev, mod_mask)
		if pressed:
			_held_keys[base_key] = true
		else:
			_held_keys.erase(base_key)
		Input.parse_input_event(ev)
		Input.flush_buffered_events()
		await advance_frames(1, false)
	_release_modifiers(pressed_mods)
	if not pressed_mods.is_empty():
		await advance_frames(1, false)


func push_click(pos: Vector2, button: int = MOUSE_BUTTON_LEFT, modifiers: int = 0) -> void:
	var win_pos := _to_window_pos(pos)
	var pressed_mods := _press_modifiers(modifiers)
	var motion := InputEventMouseMotion.new()
	motion.position = win_pos
	motion.global_position = win_pos
	_apply_modifiers(motion, modifiers)
	Input.parse_input_event(motion)
	Input.flush_buffered_events()
	await advance_frames(1, false)
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = button as MouseButton
		ev.position = win_pos
		ev.global_position = win_pos
		ev.pressed = pressed
		_apply_modifiers(ev, modifiers)
		if pressed:
			_held_buttons[button] = true
		else:
			_held_buttons.erase(button)
		Input.parse_input_event(ev)
		Input.flush_buffered_events()
		await advance_frames(1, false)
	_release_modifiers(pressed_mods)
	if not pressed_mods.is_empty():
		await advance_frames(1, false)


func track_node(node: Node) -> Node:
	if is_instance_valid(node) and node not in _tracked_nodes:
		_tracked_nodes.append(node)
	return node


func temp_user_path(prefix: String, ext: String = "json") -> String:
	_serial += 1
	var clean_prefix := prefix.replace("/", "_").replace("\\", "_").replace(" ", "_")
	var clean_ext := ext.trim_prefix(".")
	var base := "user://e2e-%s-%d-%d" % [clean_prefix, OS.get_process_id(), _serial]
	var path := base if clean_ext.is_empty() else "%s.%s" % [base, clean_ext]
	_temp_paths.append(path)
	return path


func check(condition: bool, message: String) -> bool:
	if not condition:
		fail(message)
	return condition


func check_eq(actual: Variant, expected: Variant, message: String) -> bool:
	if actual != expected:
		fail("%s (expected=%s, actual=%s)" % [message, str(expected), str(actual)])
		return false
	return true


func fail(reason: String, detail: String = "") -> Dictionary:
	if _status != "FAIL":
		_status = "FAIL"
		_reason = reason
	elif not reason.is_empty() and reason != _reason:
		_details.append(reason)
	if not detail.is_empty():
		_details.append(detail)
	return result()


func skip_missing(what: String) -> Dictionary:
	if _strict_missing:
		return fail("STRICT_MISSING: " + what)
	if _status == "PASS":
		_status = "SKIP"
		_reason = what
	elif _status == "SKIP" and not what.is_empty() and what != _reason:
		_details.append(what)
	return result()


func result() -> Dictionary:
	return {
		"status": _status,
		"reason": _reason,
		"details": _details.duplicate(),
	}


func cleanup_tracked() -> void:
	_release_injected_inputs()
	_tree.paused = false
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = _baseline_physics_hz
	var cur := _tree.current_scene
	if is_instance_valid(cur) and not _baseline_root_ids.has(cur.get_instance_id()):
		_tree.current_scene = null
	_free_tracked_and_extra_root_nodes()
	_reset_autoload_state()
	await advance_frames(5, false)
	_tree.paused = false
	_reset_autoload_state()
	_remove_temp_files()
	_finalize_diagnostics()


func _capture_baseline(baseline: Dictionary) -> void:
	_baseline_physics_hz = int(baseline.get("physics_hz", Engine.physics_ticks_per_second))
	_baseline_orphans = float(
		baseline.get("orphans", Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	)
	if baseline.has("root_ids"):
		_baseline_root_ids = baseline["root_ids"].duplicate()
	else:
		for child in _tree.root.get_children():
			_baseline_root_ids[child.get_instance_id()] = true
	if baseline.has("options"):
		_baseline_options = baseline["options"].duplicate(true)
	else:
		var globals := autoload("Globals")
		if globals != null and "options" in globals and globals.options != null:
			_baseline_options = globals.options.capture()
	if baseline.has("flags"):
		_baseline_flags = baseline["flags"].duplicate()
	else:
		var flags := autoload("FeatureFlags")
		if flags != null:
			_baseline_flags = {
				"god_mode": flags.god_mode,
				"handle_match_end": flags.handle_match_end,
				"allow_navigation_rebaking": flags.allow_navigation_rebaking,
			}


func _script_has_symbol(script: Script, symbol: String) -> bool:
	if script.get_script_constant_map().has(symbol):
		return true
	for method_info in script.get_script_method_list():
		if String(method_info.get("name", "")) == symbol:
			return true
	for prop_info in script.get_script_property_list():
		if String(prop_info.get("name", "")) == symbol:
			return true
	return false


func _build_match_settings(
	settings_script: Script, player_script: Script, map_path: String, options: Dictionary
) -> Resource:
	var settings: Resource = settings_script.new()
	settings.skirmish = bool(options.get("skirmish", true))
	settings.advanced_start = bool(options.get("advanced_start", true))
	settings.map_path = map_path
	if options.has("match_seed"):
		settings.match_seed = int(options["match_seed"])
	if options.has("mission_id"):
		settings.mission_id = String(options["mission_id"])
	if options.has("tactical_doctrine"):
		settings.tactical_doctrine = String(options["tactical_doctrine"])
	if options.has("starting_resources_multiplier"):
		settings.starting_resources_multiplier = options["starting_resources_multiplier"]
	var constants := autoload("Constants")
	var human_type := 1
	var ai_type := 2
	var color0 := Color("e0ad46")
	var color1 := Color("d86965")
	if constants != null:
		human_type = constants.PlayerType.HUMAN
		ai_type = constants.PlayerType.SIMPLE_CLAIRVOYANT_AI
		color0 = constants.Player.COLORS[0]
		color1 = constants.Player.COLORS[1]
	var raw_players: Variant = options.get("players", [])
	if raw_players is Array and not raw_players.is_empty():
		for entry in raw_players:
			if entry is Resource:
				settings.players.append(entry)
			elif entry is Dictionary:
				settings.players.append(_make_player_settings(player_script, constants, entry))
	else:
		var p0 := _make_player_settings(
			player_script,
			constants,
			{
				"controller": human_type,
				"faction": String(options.get("faction", "bastion")),
				"color": color0,
			}
		)
		var p1 := _make_player_settings(
			player_script,
			constants,
			{
				"controller": ai_type,
				"faction": String(options.get("opponent", "helix")),
				"color": color1,
			}
		)
		settings.players.append(p0)
		settings.players.append(p1)
	return settings


func _make_player_settings(player_script: Script, constants: Node, cfg: Dictionary) -> Resource:
	var default_ai := 2
	var default_color := Color("e0ad46")
	if constants != null:
		default_ai = constants.PlayerType.SIMPLE_CLAIRVOYANT_AI
		default_color = constants.Player.COLORS[0]
	var player: Resource = player_script.new()
	player.controller = int(cfg.get("controller", default_ai))
	player.faction = String(cfg.get("faction", "bastion"))
	player.color = cfg.get("color", default_color)
	if cfg.has("team"):
		player.team = int(cfg["team"])
	if cfg.has("difficulty"):
		player.difficulty = int(cfg["difficulty"])
	if cfg.has("spawn_index"):
		player.spawn_index = int(cfg["spawn_index"])
	if cfg.has("spawn_index_offset"):
		player.spawn_index_offset = int(cfg["spawn_index_offset"])
	return player


func _to_window_pos(pos: Vector2) -> Vector2:
	if _tree != null and _tree.root != null:
		return _tree.root.get_final_transform() * pos
	return pos


func _press_modifiers(modifiers: int, exclude_key: int = 0) -> Array[int]:
	var pressed_mods: Array[int] = []
	for pair in MODIFIER_KEYS:
		var mask: int = pair[0]
		var key: int = pair[1]
		if (
			(modifiers & mask) != 0
			and key != exclude_key
			and not Input.is_physical_key_pressed(key)
		):
			var ev := InputEventKey.new()
			ev.keycode = key as Key
			ev.physical_keycode = key as Key
			ev.pressed = true
			_apply_modifiers(ev, mask)
			_held_keys[key] = true
			pressed_mods.append(key)
			Input.parse_input_event(ev)
	if not pressed_mods.is_empty():
		Input.flush_buffered_events()
	return pressed_mods


func _release_modifiers(pressed_mods: Array[int]) -> void:
	if pressed_mods.is_empty():
		return
	for i in range(pressed_mods.size() - 1, -1, -1):
		var key := pressed_mods[i]
		var ev := InputEventKey.new()
		ev.keycode = key as Key
		ev.physical_keycode = key as Key
		ev.pressed = false
		_held_keys.erase(key)
		Input.parse_input_event(ev)
	Input.flush_buffered_events()


func _release_injected_inputs() -> void:
	var changed := false
	for button in _held_buttons.keys():
		var ev := InputEventMouseButton.new()
		ev.button_index = int(button) as MouseButton
		ev.pressed = false
		Input.parse_input_event(ev)
		changed = true
	_held_buttons.clear()
	for keycode in _held_keys.keys():
		var ev := InputEventKey.new()
		ev.keycode = int(keycode) as Key
		ev.physical_keycode = int(keycode) as Key
		ev.pressed = false
		Input.parse_input_event(ev)
		changed = true
	_held_keys.clear()
	if changed:
		Input.flush_buffered_events()


func _apply_modifiers(ev: InputEventWithModifiers, modifiers: int) -> void:
	ev.shift_pressed = (modifiers & KEY_MASK_SHIFT) != 0
	ev.ctrl_pressed = (modifiers & KEY_MASK_CTRL) != 0
	ev.alt_pressed = (modifiers & KEY_MASK_ALT) != 0
	ev.meta_pressed = (modifiers & KEY_MASK_META) != 0


func _free_tracked_and_extra_root_nodes() -> void:
	for node in _tracked_nodes:
		if is_instance_valid(node):
			node.queue_free()
	_tracked_nodes.clear()
	for child in _tree.root.get_children():
		if not _baseline_root_ids.has(child.get_instance_id()):
			child.queue_free()


func _reset_autoload_state() -> void:
	var saves := autoload("SaveManager")
	if saves != null:
		saves.autosaves_enabled = false
		saves.busy = false
		if is_instance_valid(saves.dialog):
			saves.dialog.queue_free()
			saves.dialog = null
		if "_checkpoint" in saves and saves._checkpoint is Dictionary:
			saves._checkpoint.clear()
		if "_frozen" in saves and saves._frozen is Array:
			saves._frozen.clear()
		if "_frozen_scene" in saves:
			saves._frozen_scene = null
	var globals := autoload("Globals")
	if globals != null:
		globals.god_mode = false
		if is_instance_valid(globals.settings_dialog):
			globals.settings_dialog.queue_free()
			globals.settings_dialog = null
		if not _baseline_options.is_empty() and "options" in globals and globals.options != null:
			globals.options.restore(_baseline_options)
	var flags := autoload("FeatureFlags")
	if flags != null:
		for key in _baseline_flags:
			if key in flags:
				flags.set(key, _baseline_flags[key])


func _remove_temp_files() -> void:
	for path in _temp_paths:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	_temp_paths.clear()


func _finalize_diagnostics() -> void:
	if _error_logger != null:
		OS.remove_logger(_error_logger)
		var errors: Array[String] = _error_logger.messages.duplicate()
		_error_logger = null
		if not errors.is_empty():
			fail("Runtime error(s) during test", "; ".join(errors))
	var orphan_delta := (
		Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) - _baseline_orphans
	)
	if orphan_delta > 0.0:
		_details.append("Diagnostic: orphan_node_delta=%d" % int(orphan_delta))
