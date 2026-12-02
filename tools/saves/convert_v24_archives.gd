extends SceneTree

## Repository-only v22/v23 -> v24 conversion. Runtime loading remains version-strict.
## Default invocation checks without writing; --write commits validated snapshots.
var _store
var _schema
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
		if argument != "--write":
			print("error: " + JSON.stringify("Unknown argument: " + argument))
			print("help: Run the converter with --help")
			await root.get_node("Globals").quit_game(2)
			return
	_write = "--write" in arguments
	_store = load("res://source/match/saves/SaveFile.gd").new()
	_schema = load("res://source/match/saves/SnapshotSchema.gd").new()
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
		var manifest = path.get_base_dir().path_join("SHA256SUMS")
		if FileAccess.file_exists(manifest):
			manifests[manifest] = true
	for manifest in manifests:
		var lines = FileAccess.get_file_as_string(manifest).split("\n")
		for index in lines.size():
			var parts = lines[index].strip_edges().split(" ", false)
			if parts.size() != 2:
				continue
			var path = manifest.get_base_dir().path_join(parts[1].trim_prefix("*"))
			if path in _manifest_paths:
				lines[index] = FileAccess.get_sha256(path) + "  " + parts[1]
		var file = FileAccess.open(manifest, FileAccess.WRITE)
		file.store_string("\n".join(lines))
