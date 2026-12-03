extends SceneTree

## Repository-only v22/v23 -> v24 conversion. Runtime loading remains version-strict.
## Default invocation checks without writing; --write commits validated snapshots.
var _store
var _schema
var _depth
var _converted = []
var _manifest_paths = []
var _checked = 0
var _current = 0
var _errors = []
var _write = false


func _initialize():
	call_deferred("_run")


func _run():
	print(
		"bin: " + JSON.stringify(OS.get_executable_path().replace(OS.get_environment("HOME"), "~"))
	)
	print("description: Validate or convert repository battle archives from v22/v23 to v24")
	var arguments = OS.get_cmdline_user_args()
	if "--help" in arguments:
		print("flags: --write commits validated files; --help shows this reference")
		print("default: check-only; v22/v23 archives are converted in memory before validation")
		print("examples[2]:")
		print(
			"  Godot --headless --no-header --path . --script tools/saves/convert_v24_archives.gd"
		)
		print(
			(
				"  Godot --headless --no-header --path . --script "
				+ "tools/saves/convert_v24_archives.gd -- --write"
			)
		)
		await root.get_node("Globals").quit_game(0)
		return
	for argument in arguments:
		if argument not in ["--write", "--check"]:
			print("error: " + JSON.stringify("Unknown argument: " + argument))
			print("help: Run the converter with --help")
			await root.get_node("Globals").quit_game(2)
			return
	_write = "--write" in arguments and "--check" not in arguments
	_store = load("res://source/match/saves/SaveFile.gd").new()
	_schema = load("res://source/match/saves/SnapshotSchema.gd").new()
	_depth = load("res://source/match/saves/GameplayDepthSchema.gd").new(_schema)
	for directory in ["res://docs/playtests", "res://tests/fixtures"]:
		for path in _json_files(directory):
			var envelope = JSON.parse_string(FileAccess.get_file_as_string(path))
			if (
				not envelope is Dictionary
				or not envelope.get("format") is String
				or envelope.format != "open-rts-match"
			):
				continue
			_checked += 1
			var data = _store.read_file(path)
			if data == null:
				_errors.append({"path": path, "reason": _store.error})
				continue
			if data.get("snapshot_version") not in [22, 23, 24]:
				_errors.append({"path": path, "reason": "Expected v22, v23 or current v24"})
				continue
			var units_before = data.units.map(func(unit): return unit.id)
			var resources_before = data.resources.map(func(resource): return resource.id)
			var fingerprint_before = _structural_fingerprint(data)
			var changed = _convert_to_v24(data)
			if (
				units_before != data.units.map(func(unit): return unit.id)
				or resources_before != data.resources.map(func(resource): return resource.id)
				or fingerprint_before != _structural_fingerprint(data)
			):
				_errors.append(
					{"path": path, "reason": "Unit, resource or balance identity changed"}
				)
				continue
			if not _schema.validate(data):
				_errors.append({"path": path, "reason": _schema.error})
				continue
			_manifest_paths.append(path)
			if changed:
				if _write and not _store.write_file(path, data):
					_errors.append({"path": path, "reason": _store.error})
					continue
				_converted.append(path)
			else:
				_current += 1
			if _checked % 25 == 0:
				await process_frame
	if _write:
		_update_manifests()
	print("mode: " + ("write" if _write else "check"))
	print("archives: %d" % _checked)
	print("current: %d" % _current)
	print("converted: %d" % _converted.size())
	print("errors[%d]{path,reason}:" % _errors.size())
	for entry in _errors:
		print("  " + JSON.stringify(entry.path) + "," + JSON.stringify(entry.reason))
	if not _write and _errors.is_empty() and not _converted.is_empty():
		print("help: Re-run with --write to commit these validated conversions")
	await root.get_node("Globals").quit_game(0 if _errors.is_empty() else 1)


func _convert_to_v24(data) -> bool:
	var changed = false
	if not data.has("refining"):
		data.refining = {}
		changed = true
	for side in data.players:
		if not side.economy.has("fence_cooldown_left"):
			side.economy.fence_cooldown_left = 0.0
			changed = true
	for unit in data.units:
		if not unit.benchmark.has("refining"):
			unit.benchmark.refining = {}
			changed = true
	for entry in data.resources:
		if not entry.wreck.is_empty() and not entry.wreck.has("refined_b"):
			entry.wreck.refined_b = 0
			changed = true
	for site in data.mission.get("points_of_interest", []):
		if not site.has("canister_left"):
			site.canister_left = 60.0
			changed = true
	if data.snapshot_version != 24:
		data.snapshot_version = 24
		changed = true
	if not data.has("hero_beacons"):
		data.hero_beacons = []
		changed = true
	if not data.has("campaign_scenario"):
		data.campaign_scenario = {}
		changed = true
	for unit in data.units:
		if not unit.production.is_empty() and not unit.production.has("auto_repeat_roles"):
			unit.production.auto_repeat_roles = []
			changed = true
	if _sync_unit_abilities(data):
		changed = true
	return changed


func _sync_unit_abilities(data) -> bool:
	var changed = false
	var player_factions = {}
	for index in mini(data.players.size(), data.settings.players.size()):
		player_factions[data.players[index].id] = data.settings.players[index].faction
	for unit in data.units:
		var faction = player_factions.get(unit.player, "")
		if faction == "":
			continue
		var expected = _depth.definitions(unit.role, faction)
		var current = unit.get("abilities", {})
		var updated = {}
		for definition in expected:
			var id = definition.id
			var state
			if current is Dictionary and current.get(id) is Dictionary:
				state = current[id].duplicate(true)
				state.cooldown_left = minf(float(state.get("cooldown_left", 0.0)), float(definition.cooldown))
				state.active_left = minf(
					float(state.get("active_left", 0.0)), float(definition.get("duration", 0.0))
				)
				if definition.target_type != "toggle":
					state.is_active = state.active_left > 0.0
				elif not state.has("is_active"):
					state.is_active = false
				if not state.has("effect_position"):
					state.effect_position = Vector3.ZERO
			else:
				state = {
					"cooldown_left": 0.0,
					"active_left": 0.0,
					"is_active": false,
					"effect_position": Vector3.ZERO
				}
			updated[id] = state
		if not (current is Dictionary) or current != updated:
			unit.abilities = updated
			changed = true
	return changed


func _structural_fingerprint(data) -> PackedByteArray:
	return var_to_bytes(
		[
			data.units.map(_unit_fingerprint),
			data.resources.map(_resource_fingerprint),
			data.players.map(_player_fingerprint)
		]
	)


func _unit_fingerprint(unit) -> Array:
	return [unit.id, unit.player, unit.role, unit.position, unit.rotation]


func _resource_fingerprint(entry) -> Array:
	return [
		entry.id,
		entry.kind,
		entry.amount,
		entry.position,
		entry.wreck.get("wreck_role", ""),
		entry.wreck.get("wreck_faction", ""),
		entry.wreck.get("salvage_left", 0.0)
	]


func _player_fingerprint(side) -> Array:
	return [side.id, side.resource_a, side.resource_b]


func _json_files(path):
	var result = []
	var directory = DirAccess.open(path)
	if directory == null:
		return result
	for file in directory.get_files():
		if file.ends_with(".json"):
			result.append(path.path_join(file))
	for child in directory.get_directories():
		result.append_array(_json_files(path.path_join(child)))
	return result


func _update_manifests():
	var manifests = {}
	for path in _manifest_paths:
		var dir = path.get_base_dir()
		while dir.begins_with("res://docs/playtests") or dir.begins_with("res://tests/fixtures"):
			var manifest = dir.path_join("SHA256SUMS")
			if FileAccess.file_exists(manifest):
				manifests[manifest] = true
			var parent = dir.get_base_dir()
			if parent == dir:
				break
			dir = parent
	for manifest in manifests:
		var lines = FileAccess.get_file_as_string(manifest).split("\n")
		for index in lines.size():
			var parts = lines[index].strip_edges().split(" ", false)
			if parts.size() != 2:
				continue
			var rel = parts[1].trim_prefix("*")
			var local_path = manifest.get_base_dir().path_join(rel)
			var root_path = "res://".path_join(rel)
			var path = (
				local_path
				if local_path in _manifest_paths
				else (root_path if root_path in _manifest_paths else "")
			)
			if path != "":
				lines[index] = FileAccess.get_sha256(path) + "  " + parts[1]
		var file = FileAccess.open(manifest, FileAccess.WRITE)
		file.store_string("\n".join(lines))
