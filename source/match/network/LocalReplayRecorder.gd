# gdlint: disable=max-returns
extends Node

## Lightweight deterministic replay recorder for offline matches. Mirrors
## NetworkSession's ReplayFile framing without attaching network_session meta.
const Frame = preload("res://source/match/network/AuthoritativeFrame.gd")
const Protocol = preload("res://source/match/network/NetworkProtocol.gd")
const Router = preload("res://source/match/network/CommandRouter.gd")
const Replay = preload("res://source/match/network/ReplayFile.gd")
const Builder = preload("res://source/match/network/PacketBuilder.gd")
const Values = preload("res://source/match/saves/SaveValue.gd")

const STATE_INTERVAL = 6
const FULL_INTERVAL = 120
const MAX_LATEST = 10
const SETTLE_FRAMES = 0
const LATEST_DIR = "user://replays/latest"

var authority = true
var local_slot = 0
var applying = false
var game
var latest_dir := LATEST_DIR
var registry = Frame.new()
var router
var tick: int = 0
var recording_path := ""
var last_hash := ""
var error := ""

var _replay: Replay
var _builder: Builder
var _task: int = -1
var _definitions := {}
var _last_state := {}
var _last_send_tick: int = 0
var _last_cmd_tick: int = 0
var _last_full_tick: int = 0
var _last_sim_time: float = 0.0
var _terminal_post_rvo := false
var _record_commands := []
var _started := false
var _finished := false
var _disabled := false
var _seq: int = 0
var _ready_frames: int = 0
var _saw_restore := false
var _pre_tick: PreTick
var _prev_positions := {}
var _froze_for_sync := false
var _nav_reset_done := false
var _saved_game_process_mode: Node.ProcessMode = Node.PROCESS_MODE_INHERIT
var _saved_nav_process_mode: Node.ProcessMode = Node.PROCESS_MODE_INHERIT
var _saved_wear_process_mode: Node.ProcessMode = Node.PROCESS_MODE_ALWAYS
var _saved_obstacle_modes := {}
var _armed_produce := {}
var _armed_signature := {}
var _armed_hire := {}
var _armed_cancel_build := {}


class PreTick:
	extends Node

	func _physics_process(_delta) -> void:
		var parent = get_parent()
		if is_instance_valid(parent):
			parent._pre_physics_process()


func _ready():
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_physics_priority = 100000
	router = Router.new()
	router.session = self
	_saw_restore = is_instance_valid(game) and game.restoring
	if is_instance_valid(game):
		local_slot = _resolve_local_slot()
		for timer in game.find_children("*", "Timer", true, false):
			timer.process_callback = Timer.TIMER_PROCESS_PHYSICS
	if get_tree() != null and not get_tree().node_added.is_connected(_on_node_added):
		get_tree().node_added.connect(_on_node_added)
	if not MatchSignals.unit_spawned.is_connected(_on_unit_spawned):
		MatchSignals.unit_spawned.connect(_on_unit_spawned)
	if not MatchSignals.unit_production_started.is_connected(_on_production_started):
		MatchSignals.unit_production_started.connect(_on_production_started)
	_pre_tick = PreTick.new()
	_pre_tick.name = "PreTick"
	_pre_tick.process_mode = Node.PROCESS_MODE_ALWAYS
	_pre_tick.process_physics_priority = -100000
	add_child(_pre_tick)
	_freeze_until_ready()


func _freeze_until_ready(allow_restore: bool = false) -> void:
	if (
		_froze_for_sync
		or (_saw_restore and not allow_restore)
		or not is_instance_valid(game)
		or game.restoring
		or game.has_meta("network_session")
		or game.has_meta("network_replica")
	):
		return
	_froze_for_sync = true
	if game.navigation != null:
		_saved_nav_process_mode = game.navigation.process_mode
		game.navigation.process_mode = Node.PROCESS_MODE_ALWAYS
	for node in game.find_children("*", "NavigationObstacle3D", true, false):
		_saved_obstacle_modes[node] = node.process_mode
		node.process_mode = Node.PROCESS_MODE_ALWAYS
	for node in game.get_units():
		var mv = node.get_node_or_null("Movement")
		if mv != null:
			NavigationServer3D.agent_set_paused(mv.get_rid(), true)
	if is_instance_valid(game.battlefield_wear):
		_saved_wear_process_mode = game.battlefield_wear.process_mode
		game.battlefield_wear.process_mode = Node.PROCESS_MODE_DISABLED
	_saved_game_process_mode = game.process_mode
	game.process_mode = Node.PROCESS_MODE_DISABLED


func _unfreeze_after_sync() -> void:
	if not _froze_for_sync:
		return
	_froze_for_sync = false
	if is_instance_valid(game):
		game.process_mode = _saved_game_process_mode
		if game.navigation != null:
			game.navigation.process_mode = _saved_nav_process_mode
		if is_instance_valid(game.battlefield_wear):
			game.battlefield_wear.process_mode = _saved_wear_process_mode
			game.battlefield_wear._elapsed = 0.0
			game.battlefield_wear._fade_elapsed = 0.0
			game.battlefield_wear._cursor = 0
			game.battlefield_wear._last.clear()
	for node in _saved_obstacle_modes:
		if is_instance_valid(node):
			node.process_mode = _saved_obstacle_modes[node]
	_saved_obstacle_modes.clear()


func _on_node_added(node: Node) -> void:
	if node is Timer and is_instance_valid(game) and game.is_ancestor_of(node):
		node.process_callback = Timer.TIMER_PROCESS_PHYSICS
	if (
		_froze_for_sync
		and node is NavigationObstacle3D
		and is_instance_valid(game)
		and game.is_ancestor_of(node)
	):
		if not _saved_obstacle_modes.has(node):
			_saved_obstacle_modes[node] = node.process_mode
		node.process_mode = Node.PROCESS_MODE_ALWAYS
	if (
		_froze_for_sync
		and node is NavigationAgent3D
		and is_instance_valid(game)
		and game.is_ancestor_of(node)
	):
		NavigationServer3D.agent_set_paused(node.get_rid(), true)


func _exit_tree():
	shutdown()


func entities() -> Dictionary:
	return registry.entities


func id_for(node) -> String:
	return registry.id_for(node)


func _resolve_local_slot() -> int:
	if not is_instance_valid(game) or not game.has_method("_get_human_player"):
		return 0
	var human = game._get_human_player()
	if human == null:
		return 0
	var players = game.get_cached_group("players")
	var slot = players.find(human)
	return slot if slot >= 0 else 0


func _next_seq() -> int:
	_seq += 1
	return _seq


func _on_unit_spawned(unit) -> void:
	if not _started or _finished or not is_instance_valid(game) or game.restoring:
		return
	if is_instance_valid(unit) and game.is_ancestor_of(unit):
		registry.assign_id(unit)


func _on_production_started(_prototype, _producer) -> void:
	if not _started or _finished or _armed_produce.is_empty():
		return
	var intent = _armed_produce.duplicate(true)
	_armed_produce.clear()
	var cmd_tick = tick + 1
	_last_cmd_tick = maxi(_last_cmd_tick, cmd_tick)
	_record_commands.append(
		{
			"tick": cmd_tick,
			"command":
			{
				"tick": cmd_tick,
				"slot": local_slot,
				"seq": _next_seq(),
				"intent": intent,
				"result": true
			}
		}
	)


func _flush_armed() -> void:
	if not _armed_signature.is_empty():
		var player = _armed_signature.player
		if (
			is_instance_valid(player)
			and player.signatures != null
			and player.signatures.next_id > _armed_signature.next_id
		):
			var cmd_tick = tick + 1
			_last_cmd_tick = maxi(_last_cmd_tick, cmd_tick)
			_record_commands.append(
				{
					"tick": cmd_tick,
					"command":
					{
						"tick": cmd_tick,
						"slot": local_slot,
						"seq": _next_seq(),
						"intent": _armed_signature.intent,
						"result": true
					}
				}
			)
		_armed_signature.clear()
	if not _armed_hire.is_empty():
		var contracts = _armed_hire.contracts
		if is_instance_valid(contracts) and contracts.cooldown_left > _armed_hire.cooldown_left:
			var cmd_tick = tick + 1
			_last_cmd_tick = maxi(_last_cmd_tick, cmd_tick)
			_record_commands.append(
				{
					"tick": cmd_tick,
					"command":
					{
						"tick": cmd_tick,
						"slot": local_slot,
						"seq": _next_seq(),
						"intent": _armed_hire.intent,
						"result": true
					}
				}
			)
		_armed_hire.clear()
	if not _armed_cancel_build.is_empty():
		var unit = _armed_cancel_build.unit
		if not is_instance_valid(unit) or unit.is_queued_for_deletion():
			var cmd_tick = tick + 1
			_last_cmd_tick = maxi(_last_cmd_tick, cmd_tick)
			_record_commands.append(
				{
					"tick": cmd_tick,
					"command":
					{
						"tick": cmd_tick,
						"slot": local_slot,
						"seq": _next_seq(),
						"intent": _armed_cancel_build.intent,
						"result": true
					}
				}
			)
		_armed_cancel_build.clear()
	_armed_produce.clear()


func arm_produce(intent: Dictionary) -> void:
	_flush_armed()
	if Protocol.new().valid_intent(intent):
		_armed_produce = intent.duplicate(true)


func arm_signature(player, intent: Dictionary) -> void:
	_flush_armed()
	if (
		is_instance_valid(player)
		and player.signatures != null
		and Protocol.new().valid_intent(intent)
	):
		_armed_signature = {
			"player": player, "next_id": player.signatures.next_id, "intent": intent.duplicate(true)
		}


func arm_hire_aircraft(player, intent: Dictionary) -> void:
	if not _armed_hire.is_empty() and _armed_hire.intent == intent:
		return
	_flush_armed()
	if is_instance_valid(player) and Protocol.new().valid_intent(intent):
		var contracts = load("res://source/match/economy/FrontierAirContracts.gd").get_for(player)
		if contracts != null:
			_armed_hire = {
				"contracts": contracts,
				"cooldown_left": contracts.cooldown_left,
				"intent": intent.duplicate(true)
			}


func arm_cancel_build(unit, intent: Dictionary) -> void:
	_flush_armed()
	if is_instance_valid(unit) and Protocol.new().valid_intent(intent):
		_armed_cancel_build = {"unit": unit, "intent": intent.duplicate(true)}


func execute_and_record(slot: int, intent: Dictionary) -> Dictionary:
	_flush_armed()
	if (
		not _started
		or _finished
		or not is_instance_valid(game)
		or not Protocol.new().valid_intent(intent)
	):
		return {"handled": false, "ok": false}
	var ok = router.apply(slot, intent)
	if ok:
		var cmd_tick = tick + 1
		_last_cmd_tick = maxi(_last_cmd_tick, cmd_tick)
		var command = {
			"tick": cmd_tick,
			"slot": slot,
			"seq": _next_seq(),
			"intent": intent.duplicate(true),
			"result": true
		}
		if is_inside_tree() and get_tree().paused:
			command["paused"] = true
		_record_commands.append({"tick": cmd_tick, "command": command})
	return {"handled": true, "ok": ok}


func record_intent(slot: int, intent: Dictionary) -> void:
	_flush_armed()
	if (
		not _started
		or _finished
		or not is_instance_valid(game)
		or not Protocol.new().valid_intent(intent)
	):
		return
	var cmd_tick = tick + 1
	_last_cmd_tick = maxi(_last_cmd_tick, cmd_tick)
	var command = {
		"tick": cmd_tick,
		"slot": slot,
		"seq": _next_seq(),
		"intent": intent.duplicate(true),
		"result": true
	}
	if is_inside_tree() and get_tree().paused:
		command["paused"] = true
	_record_commands.append({"tick": cmd_tick, "command": command})


func _pre_physics_process() -> void:
	if _disabled or _finished or _started:
		if is_instance_valid(_pre_tick):
			_pre_tick.set_physics_process(false)
		return
	if (
		not is_instance_valid(game)
		or game.has_meta("network_session")
		or game.has_meta("network_replica")
	):
		_disabled = true
		set_physics_process(false)
		_pre_tick.set_physics_process(false)
		if is_instance_valid(game) and game.get_meta("replay_recorder", null) == self:
			game.remove_meta("replay_recorder")
		shutdown()
		queue_free()
		return
	if game.restoring:
		_saw_restore = true
	if (
		(_saw_restore or game.restoring)
		and get_tree().paused
		and game.navigation != null
		and is_instance_valid(game.navigation.hover)
		and not game.navigation.hover.is_synchronized()
	):
		game.navigation.hover._physics_process(0.0)
	if not game.is_node_ready() or game.restoring:
		return
	var finished_now = "finished" in game and game.finished
	if not finished_now and (get_tree().paused or not _is_navigation_ready()):
		if not get_tree().paused and not _is_navigation_ready():
			_freeze_until_ready(true)
		return
	if _froze_for_sync and not _nav_reset_done:
		_nav_reset_done = true
		for node in game.get_units():
			var mv = node.get_node_or_null("Movement")
			if mv != null:
				mv.avoidance_priority = (
					0.8 if not mv._has_destination and is_instance_valid(node.aim_target) else 0.5
				)
				mv.max_speed = mv.speed
				NavigationServer3D.agent_set_paused(mv.get_rid(), false)
				NavigationServer3D.agent_set_position(mv.get_rid(), node.global_position)
				NavigationServer3D.agent_set_velocity_forced(mv.get_rid(), mv.velocity)
				NavigationServer3D.agent_set_velocity(mv.get_rid(), mv.velocity)
		_unfreeze_after_sync()
	if not finished_now and not _saw_restore and _ready_frames < SETTLE_FRAMES:
		_ready_frames += 1
		return
	if not _begin_recording():
		_disabled = true
		set_physics_process(false)
	elif not _saw_restore:
		var obstacles = game.find_children("*", "NavigationObstacle3D", true, false)
		var units = game.get_units()
		for obs in obstacles:
			NavigationServer3D.obstacle_set_paused(obs.get_rid(), true)
		for node in units:
			var mv = node.get_node_or_null("Movement")
			if mv != null:
				NavigationServer3D.agent_set_paused(mv.get_rid(), true)
		for obs in obstacles:
			NavigationServer3D.obstacle_set_paused(obs.get_rid(), false)
		for node in units:
			var mv = node.get_node_or_null("Movement")
			if mv != null:
				NavigationServer3D.agent_set_paused(mv.get_rid(), false)
				NavigationServer3D.agent_set_position(mv.get_rid(), node.global_position)
				NavigationServer3D.agent_set_velocity_forced(mv.get_rid(), mv.velocity)
				NavigationServer3D.agent_set_velocity(mv.get_rid(), mv.velocity)
	_unfreeze_after_sync()
	if (
		is_instance_valid(game)
		and game.navigation != null
		and game.navigation.has_method("sync_avoidance_order")
	):
		game.navigation.sync_avoidance_order(true)
	if is_instance_valid(_pre_tick):
		_pre_tick.set_physics_process(false)


func _physics_process(_delta) -> void:
	if _disabled or _finished:
		return
	if (
		not is_instance_valid(game)
		or game.has_meta("network_session")
		or game.has_meta("network_replica")
	):
		_disabled = true
		set_physics_process(false)
		if is_instance_valid(_pre_tick):
			_pre_tick.set_physics_process(false)
		if is_instance_valid(game) and game.get_meta("replay_recorder", null) == self:
			game.remove_meta("replay_recorder")
		shutdown()
		queue_free()
		return
	if not _started:
		return
	_collect_packet()
	if _disabled or _finished:
		return
	_flush_armed()
	var is_finished = "finished" in game and game.finished
	if is_finished and not _finished:
		_wait_task()
		if _disabled or _finished:
			return
		var tick_simulated := absf(game.simulation_time - _last_sim_time) > 0.001
		if tick_simulated:
			tick += 1
			_last_sim_time = game.simulation_time
			_terminal_post_rvo = false
		else:
			_clamp_trailing_commands()
			_terminal_post_rvo = tick > 0
		_commit_sync_frame(true, true)
		if _disabled or _finished:
			return
		_finish_recording()
		_finished = true
		return
	if get_tree().paused or game.restoring:
		return
	tick += 1
	_last_sim_time = game.simulation_time
	if tick % STATE_INTERVAL == 0 or (tick == _last_cmd_tick and tick > _last_send_tick):
		_wait_task()
		if _disabled or _finished:
			return
		_publish()


func _is_navigation_ready() -> bool:
	if (
		game.navigation == null
		or game.navigation.terrain == null
		or not game.navigation.terrain.is_synchronized()
		or (game.navigation.hover != null and not game.navigation.hover.is_synchronized())
	):
		return false
	for node in game.get_units() + game.get_cached_group("resource_units"):
		var obstacle = node.get_node_or_null("MovementObstacle")
		if obstacle != null and not obstacle._synchronized:
			return false
		var movement = node.get_node_or_null("Movement")
		if movement != null and not movement._synchronized:
			return false
	_prev_positions.clear()
	return true


func _begin_recording() -> bool:
	if is_instance_valid(game.battlefield_wear):
		if not _saw_restore:
			game.battlefield_wear.marks.clear()
		game.battlefield_wear._elapsed = 0.0
		game.battlefield_wear._fade_elapsed = 0.0
		game.battlefield_wear._fade_redraw_left = 3.0
		game.battlefield_wear._cursor = 0
		game.battlefield_wear._last.clear()
	if is_instance_valid(game.commander_support):
		game.commander_support._exploration_left = 0.0
	game.simulation_time = roundi(game.simulation_time * 1000.0) / 1000.0
	_last_sim_time = game.simulation_time
	local_slot = _resolve_local_slot()
	for node in game.get_units():
		var mv = node.get_node_or_null("Movement")
		if mv != null:
			mv.avoidance_priority = (
				0.8 if not mv._has_destination and is_instance_valid(node.aim_target) else 0.5
			)
			mv.max_speed = mv.speed
			NavigationServer3D.agent_set_paused(mv.get_rid(), false)
			NavigationServer3D.agent_set_position(mv.get_rid(), node.global_position)
			NavigationServer3D.agent_set_velocity_forced(mv.get_rid(), mv.velocity)
			NavigationServer3D.agent_set_velocity(mv.get_rid(), mv.velocity)
	var initial = registry.capture(game, true)
	if initial.is_empty():
		_abort_recording(
			(
				registry.error
				if not registry.error.is_empty()
				else "Initial replay snapshot capture failed."
			)
		)
		return false
	_last_state = initial
	last_hash = Frame.hash_state(initial)
	var tick_rate = Engine.physics_ticks_per_second
	if tick_rate not in [30, 60]:
		_abort_recording("Unsupported physics tick rate.")
		return false
	var metadata = {
		"protocol": Protocol.VERSION,
		"tick_rate": tick_rate,
		"authority": "server",
		"shared_vision": true,
		"command_timing": "pre_tick",
		"initial": Values.new().encode(initial)
	}
	_replay = Replay.new()
	recording_path = latest_dir.path_join(
		(
			"replay-%010d-%012d.rtsreplay"
			% [int(Time.get_unix_time_from_system()), Time.get_ticks_usec()]
		)
	)
	if not _replay.begin_staged(recording_path, metadata):
		_abort_recording(
			_replay.error if not _replay.error.is_empty() else "Failed to stage replay file."
		)
		return false
	_prime_definitions()
	_builder = Builder.new()
	var first = Builder.new()
	first.prepare(_packet_job(initial, true, 0, false))
	if first.result.is_empty() or first.result.has("error"):
		_abort_recording(str(first.result.get("error", "Initial replay packet build failed.")))
		return false
	_commit_packet(first.result)
	if _disabled or _finished:
		return false
	_started = true
	return true


func _prime_definitions() -> void:
	var depth = load("res://source/match/saves/GameplayDepthSchema.gd").new()
	var catalog = load("res://source/match/BastionCatalog.gd")
	_definitions._sites = {}
	_definitions._relays = {}
	var sites = load("res://source/match/world/PointOfInterestCatalog.gd")
	var layouts = load("res://source/match/maps/terrain/BattlefieldRegistry.gd")
	for map_path in load("res://source/match/MatchConstants.gd").MAPS:
		_definitions._sites[map_path] = sites.definitions(map_path).duplicate(true)
		_definitions._relays[map_path] = layouts.layout(map_path).get("relays", []).size()
	for faction in ["bastion", "helix", "frontier"]:
		for role in catalog.NAMES:
			_definitions[faction + ":" + role] = depth.definitions(role, faction).duplicate(true)
		for role in catalog.MISSION_NAMES:
			_definitions[faction + ":" + role] = depth.definitions(role, faction).duplicate(true)


func _packet_job(
	snapshot: Dictionary, full: bool, frame_tick: int, is_finished: bool
) -> Dictionary:
	return {
		"snapshot": snapshot,
		"previous": _last_state,
		"definitions": _definitions,
		"tick": frame_tick,
		"base": _last_send_tick,
		"full": full,
		"paused": get_tree().paused,
		"pause_epoch": 0,
		"finished": is_finished,
		"outcome": game.result if "result" in game else ""
	}


func _abort_recording(reason: String) -> void:
	if _disabled and _replay == null and recording_path.is_empty():
		return
	error = reason if not reason.is_empty() else "Replay recording aborted."
	push_error("LocalReplayRecorder aborted: %s" % error)
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	if _replay != null:
		_replay.discard_staged()
		_replay = null
	recording_path = ""
	last_hash = ""
	_finished = true
	_disabled = true
	set_physics_process(false)
	if is_instance_valid(_pre_tick):
		_pre_tick.set_physics_process(false)
	_unfreeze_after_sync()
	if (
		is_instance_valid(game)
		and game.has_meta("replay_recorder")
		and game.get_meta("replay_recorder") == self
	):
		game.remove_meta("replay_recorder")
	_builder = null
	_last_state.clear()
	_record_commands.clear()
	_armed_produce.clear()
	_armed_signature.clear()
	_armed_hire.clear()
	_armed_cancel_build.clear()


func _publish() -> void:
	if _task >= 0 or _disabled or _finished:
		return
	var captured = registry.capture(game, false)
	if captured.is_empty():
		_abort_recording(
			registry.error if not registry.error.is_empty() else "Replay snapshot capture failed."
		)
		return
	if _builder == null:
		_builder = Builder.new()
	var full = tick - _last_full_tick >= FULL_INTERVAL
	_task = WorkerThreadPool.add_task(
		_builder.prepare.bind(_packet_job(captured, full, tick, false))
	)


func _collect_packet() -> void:
	if _task < 0 or not WorkerThreadPool.is_task_completed(_task):
		return
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	if _builder == null or _builder.result.is_empty():
		_abort_recording("Replay packet builder returned empty result.")
		return
	var prepared = _builder.result
	if prepared.has("error"):
		_abort_recording(str(prepared.error))
		return
	_commit_packet(prepared)


func _wait_task() -> void:
	if _task < 0:
		return
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	if _builder == null or _builder.result.is_empty():
		_abort_recording("Replay packet builder returned empty result.")
		return
	if _builder.result.has("error"):
		_abort_recording(str(_builder.result.error))
		return
	_commit_packet(_builder.result)


func _commit_sync_frame(full: bool, is_finished: bool) -> void:
	if _disabled or _finished:
		return
	var captured = registry.capture(game, false)
	if captured.is_empty():
		_abort_recording(
			registry.error if not registry.error.is_empty() else "Replay snapshot capture failed."
		)
		return
	var sync_builder = Builder.new()
	sync_builder.prepare(_packet_job(captured, full, tick, is_finished))
	if sync_builder.result.is_empty():
		_abort_recording("Replay sync packet builder returned empty result.")
		return
	if sync_builder.result.has("error"):
		_abort_recording(str(sync_builder.result.error))
		return
	_commit_packet(sync_builder.result)


func _commit_packet(prepared: Dictionary) -> void:
	_flush_commands(prepared.tick)
	if _disabled or _finished or _replay == null:
		return
	if not _replay.append_prepared(Replay.FRAME, prepared.tick, prepared.record):
		_abort_recording(_replay.error)
		return
	_last_state = prepared.snapshot
	_last_send_tick = prepared.tick
	if prepared.full:
		_last_full_tick = prepared.tick
	last_hash = prepared.hash


func _clamp_trailing_commands() -> void:
	for entry in _record_commands:
		if entry.tick > tick:
			entry.tick = tick
			entry.command["tick"] = tick
			entry.command["post_tick"] = true


func _flush_commands(through_tick: int) -> void:
	while not _record_commands.is_empty() and _record_commands[0].tick <= through_tick:
		var entry = _record_commands.pop_front()
		if _replay != null and not _replay.append(Replay.COMMAND, entry.tick, entry.command):
			_abort_recording(_replay.error)
			return


func _finish_recording() -> void:
	if _replay == null or _disabled or _finished:
		return
	_flush_commands(tick)
	if _replay == null or _disabled or _finished:
		return
	var extra := {"post_rvo": true} if _terminal_post_rvo else {}
	if _replay.finish(tick, last_hash, extra):
		Replay.prune_latest(latest_dir, MAX_LATEST)
		_replay = null
	else:
		var err = _replay.error
		_replay = null
		_abort_recording(err)


func shutdown() -> void:
	_unfreeze_after_sync()
	if is_instance_valid(_pre_tick):
		_pre_tick.set_physics_process(false)
	if (
		is_inside_tree()
		and get_tree() != null
		and get_tree().node_added.is_connected(_on_node_added)
	):
		get_tree().node_added.disconnect(_on_node_added)
	if MatchSignals.unit_spawned.is_connected(_on_unit_spawned):
		MatchSignals.unit_spawned.disconnect(_on_unit_spawned)
	if MatchSignals.unit_production_started.is_connected(_on_production_started):
		MatchSignals.unit_production_started.disconnect(_on_production_started)
	_wait_task()
	if not _disabled and not _finished:
		_flush_armed()
	if _started and not _finished and not _disabled and _replay != null:
		_clamp_trailing_commands()
		var game_finished: bool = is_instance_valid(game) and "finished" in game and game.finished
		if (
			_record_commands.is_empty()
			and not game_finished
			and _last_send_tick >= 0
			and tick > _last_send_tick
		):
			tick = _last_send_tick
		else:
			var needs_terminal_frame: bool = (
				tick > _last_send_tick or not _record_commands.is_empty() or game_finished
			)
			if needs_terminal_frame:
				if is_instance_valid(game):
					_terminal_post_rvo = tick > 0
					_commit_sync_frame(true, true)
				else:
					_abort_recording("Game freed before terminal replay frame could be captured.")
		if not _disabled and not _finished and _replay != null:
			_finish_recording()
			_finished = true
	elif _replay != null:
		_replay.discard_staged()
		_replay = null
	if (
		is_instance_valid(game)
		and game.has_meta("replay_recorder")
		and game.get_meta("replay_recorder") == self
	):
		game.remove_meta("replay_recorder")
	_builder = null
	if router != null:
		router.session = null
		router = null
	_last_state.clear()
	_record_commands.clear()
	_armed_produce.clear()
	_armed_signature.clear()
	_armed_hire.clear()
	_armed_cancel_build.clear()
	if registry != null:
		registry.entities.clear()
	game = null
