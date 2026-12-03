extends "res://tests/headless/SaveRestoreEdges.gd"

## Rendered verification captures for all 16 Rashomon campaign operations:
##   <mission_id>-opening.png, <mission_id>-climax.png, <mission_id>-ending.png under res://art/campaign-missions/.
## Run without --headless: Godot --path . --script tests/rendered/CampaignMissionsPreview.gd
## Optional filter after `--`: mission IDs (e.g. `-- command_horizon`) or factions (`-- bastion`).
const OUTPUT = "res://art/campaign-missions/"


class RenderErrorLog:
	extends Logger

	var messages = []
	var mutex = Mutex.new()

	func _log_error(_function, file, _line, code, rationale, _notify, _type, _backtraces):
		mutex.lock()
		messages.append(file + ": " + code + " " + rationale)
		mutex.unlock()


func _run():
	if DisplayServer.get_name() == "headless":
		push_error("Campaign missions preview needs a renderer; omit --headless")
		quit(1)
		return
	var catalog = load("res://source/match/campaign/CampaignCatalog.gd")
	var all_missions: Array = []
	for fac in ["bastion", "helix", "frontier"]:
		all_missions.append_array(catalog.ORDER.get(fac, []))
	var args = Array(OS.get_cmdline_user_args())
	for flag in [
		"--enable-native-kernels",
		"--native-unit-state",
		"--native-crowd-runtime",
		"--native-visibility-runtime",
	]:
		args.erase(flag)
	var selected: Array = []
	for arg in args:
		if arg in catalog.ORDER:
			for mid in catalog.ORDER[arg]:
				if mid not in selected:
					selected.append(mid)
		elif arg in all_missions:
			if arg not in selected:
				selected.append(arg)
		else:
			_check(false, "Unknown mission or faction argument: " + arg)
	if selected.is_empty() and errors.is_empty():
		selected = all_missions.duplicate()
	if not errors.is_empty():
		for msg in errors:
			push_error(msg)
		quit(1)
		return

	Engine.max_fps = 60
	var preferences = root.get_node("Globals").options
	var original = preferences.capture()
	preferences.restore(
		{
			"screen": 1,
			"edge_scrolling": false,
			"day_cycle": false,
			"weather": 1,
			"living_world": false,
			"time_of_day": 0,
			"interface_scale": 1.0,
			"graphics_dof": false,
		}
	)
	root.get_node("SaveManager").autosaves_enabled = false
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT))
	await create_timer(1).timeout
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1440, 900)
	root.content_scale_size = Vector2i(1920, 1200)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS

	var logger = RenderErrorLog.new()
	OS.add_logger(logger)
	var prog_path = "user://campaign-preview-%d.json" % OS.get_process_id()
	var hub_path = prog_path + ".hub"
	var captures = 0
	for mission_id in selected:
		var ok = await _capture_mission(mission_id, prog_path, hub_path)
		if ok:
			captures += 3

	for f in [prog_path, hub_path]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(f))
	preferences.restore(original)
	OS.remove_logger(logger)
	for msg in logger.messages:
		_check(false, msg)
	_check(captures == selected.size() * 3, "Incomplete mission captures: %d / %d" % [captures, selected.size() * 3])
	for msg in errors:
		push_error(msg)
	print(
		"Campaign missions rendered preview: %d failures, %d missions, %d captures"
		% [errors.size(), selected.size(), captures]
	)
	await root.get_node("Globals").quit_game(0 if errors.is_empty() else 1)


func _capture_mission(mission_id: String, prog_path: String, hub_path: String) -> bool:
	var hub_cls = load("res://source/match/campaign/CampaignHubState.gd")
	var st_obj = hub_cls.new()
	st_obj.tech_points = 100
	st_obj.save_state(hub_path)

	var launch = load("res://source/main-menu/CampaignLaunch.gd")
	var settings = launch.settings_for(mission_id, 1, "", hub_path)
	_check(settings != null, "CampaignLaunch failed for " + mission_id)
	if settings == null:
		return false
	settings.visibility = settings.Visibility.FULL

	game = load("res://source/match/Skirmish.tscn").instantiate()
	game.settings = settings
	game.map = load(settings.map_path).instantiate()
	game.set("progress_path", prog_path)
	game.set("hub_state_path", hub_path)
	paused = false
	root.add_child(game)
	current_scene = game
	await _frames(20)
	for player in get_nodes_in_group("players"):
		if player != game._get_human_player():
			player.set_process(false)
	var briefing = game.find_child("CampaignBriefing", true, false)
	if briefing != null:
		briefing.hide()
	if game.fog_of_war != null:
		game.fog_of_war.reveal()
	var cam = game.get_node("IsometricCamera3D")
	cam.set_physics_process(false)
	cam.size_max = maxf(cam.size_max, 56.0)
	cam.set_size_safely(26.0)
	cam.set_position_safely(_opening_focus(game))
	await _frames(10)
	var img_open = await _capture_shot("%s-opening" % mission_id)

	await _advance_to_climax(mission_id, cam)
	await _frames(12)
	var img_climax = await _capture_shot("%s-climax" % mission_id)

	var scen = game.get("campaign_scenario")
	if is_instance_valid(scen) and scen.has_method("finish_victory"):
		scen.finish_victory("Operation %s completed." % mission_id)
	else:
		game._finish("Victory")
	await _frames(12)
	_check(game.finished and game.result == "Victory", "Victory banner failed for " + mission_id)
	var img_end = await _capture_shot("%s-ending" % mission_id)

	if img_open != null and img_climax != null and img_end != null:
		var sig_a = _image_sig(img_open)
		var sig_b = _image_sig(img_climax)
		var sig_c = _image_sig(img_end)
		_check(sig_a != sig_b or sig_b != sig_c, "Identical captures for " + mission_id)
		_check(sig_b != sig_c, "Ending capture identical to climax for " + mission_id)

	paused = false
	game.queue_free()
	game = null
	await _frames(6)
	return true


func _opening_focus(match_node) -> Vector3:
	var human = match_node._get_human_player()
	if human != null:
		for u in human.live_units():
			if is_instance_valid(u) and u.type == "Hero":
				return u.global_position
		for u in human.live_units():
			if is_instance_valid(u) and u.type == "CommandCenter":
				return u.global_position
		for u in human.live_units():
			if is_instance_valid(u):
				return u.global_position
	var sz = match_node.map.size if match_node.map != null and "size" in match_node.map else Vector2(192, 160)
	return match_node.map.ground_point(sz * 0.5) if match_node.map != null else Vector3.ZERO


func _advance_to_climax(mission_id: String, cam) -> void:
	paused = false
	var scen = game.get("campaign_scenario")
	if is_instance_valid(scen):
		match mission_id:
			"command_horizon", "helix_severance", "frontier_the_coalition":
				await _frames(20)
				if is_instance_valid(scen.active_boss):
					var boss_zoom = 44.0 if mission_id == "frontier_the_coalition" else 34.0
					cam.set_size_safely(boss_zoom)
					cam.set_position_safely(scen.active_boss.global_position)
			"split_signal":
				scen.set_blizzard_active(true)
				await _frames(25)
				cam.set_size_safely(30.0)
				cam.set_position_safely(load("res://source/match/campaign/CampaignObjectives.gd").point(game))
			"bastion_cinder_ford", "helix_cinder_ford", "frontier_cinder_ford":
				var ford = game.map.ground_point(Vector2(112.0, 112.0))
				scen.spawn_artillery_strike(ford, 8.0, 5.0, 10.0, null, Color(1.0, 0.30, 0.15, 0.75))
				await _frames(20)
				cam.set_size_safely(30.0)
				cam.set_position_safely(ford)
			"frontier_wren":
				scen.applied_choices["frontier_prisoners"] = "A"
				scen.phase_timer = maxf(scen.phase_timer, 360.5)
				await _frames(15)
				cam.set_size_safely(30.0)
				cam.set_position_safely(game.map.ground_point(Vector2(52.0, 130.0)))
			"helix_pruning":
				await _frames(25)
				cam.set_size_safely(30.0)
				cam.set_position_safely(game.map.ground_point(Vector2(154.0, 118.0)))
			_:
				await _frames(35)
				cam.set_size_safely(28.0)
				cam.set_position_safely(load("res://source/match/campaign/CampaignObjectives.gd").point(game))
	else:
		await _frames(30)
	if game.fog_of_war != null:
		game.fog_of_war.reveal()


func _capture_shot(label: String) -> Image:
	RenderingServer.force_draw(false)
	var pixels = root.get_texture().get_image()
	_check(pixels != null and not pixels.is_empty(), "Empty rendered capture: " + label)
	if pixels != null:
		_check(pixels.save_png(OUTPUT + label + ".png") == OK, "Failed to save " + label)
	print("Captured ", label)
	return pixels


func _image_sig(img: Image) -> PackedInt32Array:
	var out := PackedInt32Array()
	var w := img.get_width()
	var h := img.get_height()
	for iy in range(1, 5):
		for ix in range(1, 5):
			var c := img.get_pixel(int(w * ix / 5.0), int(h * iy / 5.0))
			out.append(c.to_rgba32())
	return out
