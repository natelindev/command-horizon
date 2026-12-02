# gdlint: disable=max-returns
extends Node

signal completed

## This verifier starts from the recording once, then runs actual gameplay
## commands against the fixed server tick. It never feeds recorded state back
## into the simulation. Floating navigation differences are reported explicitly.
const Archive = preload("res://source/match/network/ReplayFile.gd")
const Frame = preload("res://source/match/network/AuthoritativeFrame.gd")
const Values = preload("res://source/match/saves/SaveValue.gd")

var report = {}
var _session
var _commands = {}
var _post_commands = {}
var _frames = {}
var _post_frames = {}
var _post_rvo_end := false
var _tick = 0
var _end = 0
var _running = false
var _archive
var _expected_state = {}

var _tick_rate := 60
var _command_timing := "post_tick"
var _pre_tick_tree: SceneTree


func verify(tree: SceneTree, path: String) -> Dictionary:
	_commands.clear()
	_post_commands.clear()
	_frames.clear()
	_post_frames.clear()
	_post_rvo_end = false
	_expected_state.clear()
	_running = false
	_tick_rate = 60
	_command_timing = "post_tick"
	var archive = Archive.new()
	_archive = archive
	report = {
		"ok": false,
		"commands": 0,
		"frames": 0,
		"divergences": 0,
		"first_divergence": {},
		"error": ""
	}
	var rate = archive.header.get("tick_rate") if archive.open_read(path) else 0
	if (
		archive.header.is_empty()
		or archive.header.get("protocol") != 1
		or not (rate is int and rate in [30, 60])
	):
		report.error = (
			archive.error if archive.error != "" else "Unsupported replay simulation contract."
		)
		archive.close()
		return report
	_tick_rate = rate
	_command_timing = archive.header.get("command_timing", "post_tick")
	var initial = Values.new().decode(archive.header.get("initial"))
	if not initial is Dictionary or not Frame.new().validate(initial):
		report.error = "Invalid initial simulation state."
		archive.close()
		return report
	for index in archive.records.size():
		var entry = archive.records[index]
		if entry.kind == Archive.COMMAND:
			var command = archive.read_record(index)
			if (
				not command.get("slot") is int
				or not command.get("result") is bool
				or (command.has("paused") and not command.get("paused") is bool)
				or (command.has("post_tick") and not command.get("post_tick") is bool)
				or not load("res://source/match/network/NetworkProtocol.gd").new().valid_intent(
					command.get("intent")
				)
			):
				report.error = "Invalid recorded command."
				_commands.clear()
				_post_commands.clear()
				_frames.clear()
				_post_frames.clear()
				archive.close()
				return report
			var target_commands = _post_commands if command.get("post_tick", false) else _commands
			if not target_commands.has(entry.tick):
				target_commands[entry.tick] = []
			target_commands[entry.tick].append(command)
		elif entry.kind == Archive.FRAME:
			if _frames.has(entry.tick) or _post_commands.has(entry.tick):
				_post_frames[entry.tick] = index
			else:
				_frames[entry.tick] = index
	var footer_tick = archive.footer.get("tick")
	var footer_hash = archive.footer.get("hash")
	if (
		not footer_tick is int
		or footer_tick < 0
		or not footer_hash is String
		or footer_hash.length() != 64
		or (archive.footer.has("post_rvo") and not archive.footer.get("post_rvo") is bool)
	):
		report.error = "Invalid replay ending."
		_commands.clear()
		_post_commands.clear()
		_frames.clear()
		_post_frames.clear()
		archive.close()
		return report
	_end = footer_tick
	if not _frames.has(_end) and not _post_frames.has(_end):
		report.error = "Replay is missing its final authoritative frame."
		_commands.clear()
		_post_commands.clear()
		_frames.clear()
		_post_frames.clear()
		archive.close()
		return report
	_post_rvo_end = (
		_end > 0 and (_post_commands.has(_end) or archive.footer.get("post_rvo", false) == true)
	)
	if _post_rvo_end and not _post_frames.has(_end) and _frames.has(_end):
		_post_frames[_end] = _frames[_end]
		_frames.erase(_end)
	var terminal_index: int = _post_frames.get(_end, _frames.get(_end, -1))
	var terminal_packet = archive.read_record(terminal_index)
	if terminal_packet.get("hash", "") != footer_hash:
		report.error = "Replay footer hash does not match final recorded frame."
		_commands.clear()
		_post_commands.clear()
		_frames.clear()
		_post_frames.clear()
		archive.close()
		return report
	_expected_state = initial
	_session = load("res://source/match/network/NetworkSession.gd").create(tree)
	_session.use_fixed_clock()
	Engine.physics_ticks_per_second = _tick_rate
	_session.set_physics_process(false)
	var restore = load("res://source/match/saves/MatchRestore.gd").new()
	var loaded = await restore.restore(tree, initial)
	if not loaded.ok:
		report.error = loaded.error
		_commands.clear()
		_post_commands.clear()
		_frames.clear()
		_post_frames.clear()
		_session.shutdown()
		_session.queue_free()
		archive.close()
		return report
	_session.authority = true
	_session.local_slot = 0
	_session.game = loaded.game
	_session.set_physics_process(false)
	if loaded.game.has_meta("replay_recorder"):
		var recorder = loaded.game.get_meta("replay_recorder")
		loaded.game.remove_meta("replay_recorder")
		if is_instance_valid(recorder):
			recorder.free()
	loaded.game.set_meta("network_session", _session)
	_session.registry.seed_entities(restore.entities)
	for obs in loaded.game.find_children("*", "NavigationObstacle3D", true, false):
		NavigationServer3D.obstacle_set_paused(obs.get_rid(), true)
	for node in loaded.game.get_units():
		var mv = node.get_node_or_null("Movement") if is_instance_valid(node) else null
		if mv != null:
			NavigationServer3D.agent_set_paused(mv.get_rid(), true)
			mv.avoidance_priority = (
				0.8 if not mv._has_destination and is_instance_valid(node.aim_target) else 0.5
			)
			mv.max_speed = mv.speed
			NavigationServer3D.agent_set_position(mv.get_rid(), node.global_position)
			NavigationServer3D.agent_set_velocity_forced(mv.get_rid(), mv.velocity)
			NavigationServer3D.agent_set_velocity(mv.get_rid(), mv.velocity)
	if not MatchSignals.unit_spawned.is_connected(_on_unit_spawned):
		MatchSignals.unit_spawned.connect(_on_unit_spawned)
	for timer in loaded.game.find_children("*", "Timer", true, false):
		timer.process_callback = Timer.TIMER_PROCESS_PHYSICS
	var terrain = loaded.game.navigation.terrain if loaded.game.navigation != null else null
	var hover = loaded.game.navigation.hover if loaded.game.navigation != null else null
	if terrain != null or hover != null:
		var prev_terrain_mode = (
			terrain.process_mode if terrain != null else Node.PROCESS_MODE_INHERIT
		)
		var prev_hover_mode = hover.process_mode if hover != null else Node.PROCESS_MODE_INHERIT
		if terrain != null:
			terrain.process_mode = Node.PROCESS_MODE_ALWAYS
		if hover != null:
			hover.process_mode = Node.PROCESS_MODE_ALWAYS
		for _wait_frame in range(60):
			var terrain_ready = terrain == null or terrain.is_synchronized()
			var hover_ready = hover == null or hover.is_synchronized()
			if terrain_ready and hover_ready:
				break
			await tree.process_frame
			await tree.physics_frame
		if terrain != null:
			terrain.process_mode = prev_terrain_mode
		if hover != null:
			hover.process_mode = prev_hover_mode
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_physics_priority = 100001
	_tick = 0
	_compare()
	var initial_time = loaded.game.simulation_time
	if _end == 0:
		tree.paused = false
		if _command_timing == "pre_tick":
			_apply_commands(0)
		_apply_post_tick_commands(0)
		tree.paused = true
		if _post_frames.has(0):
			_compare_index(_post_frames[0])
	else:
		_running = true
		if _command_timing == "pre_tick":
			_pre_tick_tree = tree
			if not tree.physics_frame.is_connected(_on_pre_tick_physics_frame):
				tree.physics_frame.connect(_on_pre_tick_physics_frame)
		tree.paused = false
		for obs in loaded.game.find_children("*", "NavigationObstacle3D", true, false):
			NavigationServer3D.obstacle_set_paused(obs.get_rid(), false)
		for node in loaded.game.get_units():
			var mv = node.get_node_or_null("Movement") if is_instance_valid(node) else null
			if mv != null:
				NavigationServer3D.agent_set_paused(mv.get_rid(), false)
				NavigationServer3D.agent_set_position(mv.get_rid(), node.global_position)
				NavigationServer3D.agent_set_velocity_forced(mv.get_rid(), mv.velocity)
				NavigationServer3D.agent_set_velocity(mv.get_rid(), mv.velocity)
		if (
			loaded.game.navigation != null
			and loaded.game.navigation.has_method("sync_avoidance_order")
		):
			loaded.game.navigation.sync_avoidance_order(true)
		if _command_timing == "pre_tick":
			_apply_commands(0)
			_apply_commands(1)
		await completed
		if (
			_pre_tick_tree != null
			and _pre_tick_tree.physics_frame.is_connected(_on_pre_tick_physics_frame)
		):
			_pre_tick_tree.physics_frame.disconnect(_on_pre_tick_physics_frame)
		_pre_tick_tree = null
		if _post_rvo_end:
			await tree.physics_frame
			tree.paused = true
			_apply_post_tick_commands(_end)
			if _post_frames.has(_end):
				_compare_index(_post_frames[_end])
		else:
			tree.paused = true
	if (
		_pre_tick_tree != null
		and _pre_tick_tree.physics_frame.is_connected(_on_pre_tick_physics_frame)
	):
		_pre_tick_tree.physics_frame.disconnect(_on_pre_tick_physics_frame)
	_pre_tick_tree = null
	if MatchSignals.unit_spawned.is_connected(_on_unit_spawned):
		MatchSignals.unit_spawned.disconnect(_on_unit_spawned)
	report.physics_hz = Engine.physics_ticks_per_second
	report.authority_hz = _tick_rate
	report.clock_ticks = _tick
	report.simulation_seconds = loaded.game.simulation_time - initial_time
	if (
		report.physics_hz != report.authority_hz
		or absf(report.simulation_seconds - float(_tick) / float(_tick_rate)) > .001
	):
		report.error = "Input re-simulation world and authority clocks differ."
	report.final_hash = Frame.hash_state(_session.registry.capture(loaded.game))
	if report.final_hash != _archive.footer.hash:
		if report.divergences == 0 and report.error.is_empty():
			report.error = "Replay final state hash does not match footer hash."
		_divergence("final_hash", _archive.footer.hash, report.final_hash)
	report.ok = (
		report.divergences == 0
		and report.error.is_empty()
		and report.final_hash == _archive.footer.hash
	)
	archive.close()
	_session.shutdown()
	loaded.game.queue_free()
	_session.queue_free()
	await tree.process_frame
	return report


func _on_unit_spawned(unit) -> void:
	if (
		is_instance_valid(_session)
		and is_instance_valid(_session.game)
		and not _session.game.restoring
		and is_instance_valid(unit)
		and _session.game.is_ancestor_of(unit)
	):
		_session.registry.assign_id(unit)


func _on_pre_tick_physics_frame() -> void:
	if _running and _tick >= 1:
		_apply_commands(_tick + 1)


func _apply_commands(at_tick: int) -> void:
	_run_command_list(_commands.get(at_tick, []))


func _apply_post_tick_commands(at_tick: int) -> void:
	_run_command_list(_post_commands.get(at_tick, []))


func _run_command_list(list: Array) -> void:
	for command in list:
		var paused_command: bool = command.get("paused", false) == true
		if paused_command:
			_session.set_meta("applying_paused", true)
		var result = _session.router.apply(command.slot, command.intent)
		if paused_command:
			_session.remove_meta("applying_paused")
		report.commands += 1
		if result != command.result:
			_divergence("command", str(command.result), str(result))


func _physics_process(_delta):
	if not _running:
		return
	_tick += 1
	if _command_timing == "post_tick":
		_apply_commands(_tick)
		if _frames.has(_tick):
			_compare()
		if _tick >= _end:
			if not _post_rvo_end:
				_apply_post_tick_commands(_tick)
				if _post_frames.has(_tick):
					_compare_index(_post_frames[_tick])
			_running = false
			completed.emit()
		return
	if _frames.has(_tick):
		_compare()
	if _tick >= _end:
		if not _post_rvo_end:
			_apply_post_tick_commands(_tick)
			if _post_frames.has(_tick):
				_compare_index(_post_frames[_tick])
		_running = false
		completed.emit()
		return


func _compare():
	if not _frames.has(_tick):
		return
	_compare_index(_frames[_tick])


func _compare_index(frame_index: int):
	var packet = _archive.read_record(frame_index)
	var data = Values.new().decode(packet.state)
	_expected_state = data if packet.full else Frame.apply_delta(_expected_state, data)
	var snapshot = _session.registry.capture(_session.game)
	var actual = Frame.hash_state(snapshot)
	report.frames += 1
	if actual != packet.hash:
		_divergence("state", packet.hash, actual)
		if not report.first_divergence.has("field"):
			report.first_divergence.field = Frame.first_difference(_expected_state, snapshot, "")


func _divergence(kind: String, expected: String, actual: String):
	report.divergences += 1
	if report.first_divergence.is_empty():
		report.first_divergence = {
			"tick": _tick, "kind": kind, "expected": expected, "actual": actual
		}
