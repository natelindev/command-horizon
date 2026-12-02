extends SceneTree

const E2EHarness = preload("res://tests/e2e/E2EHarness.gd")
const E2ESuiteBase = preload("res://tests/e2e/E2ESuiteBase.gd")
const SUITES_DIR := "res://tests/e2e/suites"
const VALID_TIERS := [1, 2, 3, 4]
const WATCHDOG_SECONDS := 900.0

var _tiers: Array[int] = [1, 2, 3, 4]
var _suite_prefix := ""
var _feature_filter := 0
var _list_only := false
var _strict_missing := false
var _parse_error := ""
var _baseline := {}


func _initialize() -> void:
	var watchdog := create_timer(WATCHDOG_SECONDS)
	watchdog.timeout.connect(_on_watchdog_timeout)
	call_deferred("_run")


func _on_watchdog_timeout() -> void:
	push_error("E2E runner exceeded watchdog timeout (%ds)" % int(WATCHDOG_SECONDS))
	await _exit_cleanly(1)


func _run() -> void:
	var start_ms := Time.get_ticks_msec()
	_parse_args(OS.get_cmdline_user_args())
	if not _parse_error.is_empty():
		printerr("Argument error: " + _parse_error)
		_print_usage()
		await _exit_cleanly(1)
		return

	_prepare_baseline()
	var discovery := _discover_suites()
	if not discovery.errors.is_empty():
		for err in discovery.errors:
			printerr("[FAIL] Suite discovery error: " + err)
		await _exit_cleanly(1)
		return

	var suites: Array = discovery.suites
	if suites.is_empty():
		await _handle_zero_suites(start_ms)
		return

	var selected_cases := _collect_matching_cases(suites)
	if _list_only:
		_print_list(selected_cases, suites.size())
		await _exit_cleanly(0)
		return

	if selected_cases.is_empty():
		printerr("No E2E tests matched filters (--tier, --suite, --feature).")
		_print_summary(0, 0, 0, 0, suites.size(), Time.get_ticks_msec() - start_ms, {})
		await _exit_cleanly(1)
		return

	var exit_code := await _execute_cases(selected_cases, suites.size(), start_ms)
	await _exit_cleanly(exit_code)


func _parse_args(args: PackedStringArray) -> void:
	for raw in args:
		var arg := String(raw)
		if arg == "--list":
			_list_only = true
		elif arg == "--strict-missing":
			_strict_missing = true
		elif arg.begins_with("--tier="):
			_parse_tier_arg(arg.trim_prefix("--tier="))
		elif arg.begins_with("--suite="):
			_suite_prefix = arg.trim_prefix("--suite=").strip_edges()
			if _suite_prefix.is_empty():
				_parse_error = "--suite value cannot be empty"
		elif arg.begins_with("--feature="):
			_parse_feature_arg(arg.trim_prefix("--feature="))
		else:
			_parse_error = "Unknown argument: " + arg
		if not _parse_error.is_empty():
			return


func _parse_tier_arg(raw_value: String) -> void:
	var value := raw_value.strip_edges().to_lower()
	if value.is_empty():
		_parse_error = "--tier value cannot be empty"
		return
	if value == "all":
		_tiers = [1, 2, 3, 4]
		return
	var parsed: Array[int] = []
	for part in value.split(","):
		var token := part.strip_edges()
		if not token.is_valid_int():
			_parse_error = "Invalid --tier value: " + raw_value
			return
		var tier_num := token.to_int()
		if tier_num not in VALID_TIERS:
			_parse_error = "Out-of-range --tier value (expected 1..4 or all): " + raw_value
			return
		if tier_num not in parsed:
			parsed.append(tier_num)
	if parsed.is_empty():
		_parse_error = "Invalid --tier value: " + raw_value
		return
	parsed.sort()
	_tiers = parsed


func _parse_feature_arg(raw_value: String) -> void:
	var value := raw_value.strip_edges()
	if not value.is_valid_int():
		_parse_error = "Invalid --feature value: " + raw_value
		return
	var fid := value.to_int()
	if fid < 1 or fid > 27:
		_parse_error = "Out-of-range --feature value (expected 1..27): " + raw_value
		return
	_feature_filter = fid


func _prepare_baseline() -> void:
	var saves := root.get_node_or_null("SaveManager")
	if saves != null and "autosaves_enabled" in saves:
		saves.autosaves_enabled = false
	var globals := root.get_node_or_null("Globals")
	if globals != null and "options" in globals and globals.options != null:
		globals.options.master_volume = 0.0
		globals.options.apply()
	var root_ids := {}
	for child in root.get_children():
		root_ids[child.get_instance_id()] = true
	var options_snap := {}
	if globals != null and "options" in globals and globals.options != null:
		options_snap = globals.options.capture()
	var flags_snap := {}
	var flags := root.get_node_or_null("FeatureFlags")
	if flags != null:
		flags_snap = {
			"god_mode": flags.god_mode,
			"handle_match_end": flags.handle_match_end,
			"allow_navigation_rebaking": flags.allow_navigation_rebaking,
		}
	_baseline = {
		"root_ids": root_ids,
		"options": options_snap,
		"physics_hz": Engine.physics_ticks_per_second,
		"orphans": Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT),
		"flags": flags_snap,
	}


func _discover_suites() -> Dictionary:
	var result := {"suites": [], "errors": []}
	if not DirAccess.dir_exists_absolute(SUITES_DIR):
		return result
	var dir := DirAccess.open(SUITES_DIR)
	if dir == null:
		result.errors.append("Failed to open suites directory: " + SUITES_DIR)
		return result
	var files: Array[String] = []
	for fname in dir.get_files():
		if fname.begins_with("Suite") and fname.ends_with(".gd"):
			files.append(fname)
	files.sort()
	var seen_ids := {}
	var seen_suite_ids := {}
	for fname in files:
		var path := "%s/%s" % [SUITES_DIR, fname]
		var script_res := ResourceLoader.load(path)
		if not (script_res is Script):
			result.errors.append("Could not load suite script: " + path)
			continue
		var instance: Variant = script_res.new()
		if not (instance is E2ESuiteBase):
			result.errors.append("Suite does not extend E2ESuiteBase: " + path)
			continue
		var sid := String(instance.suite_id())
		if sid.is_empty():
			result.errors.append("Suite returned empty suite_id(): " + path)
			continue
		if seen_suite_ids.has(sid):
			result.errors.append(
				"Duplicate suite_id '%s' in %s (already in %s)" % [sid, path, seen_suite_ids[sid]]
			)
			continue
		seen_suite_ids[sid] = path
		var tests: Variant = instance.register_tests()
		if not (tests is Array):
			result.errors.append("register_tests() must return Array: " + path)
			continue
		var stem := fname.get_basename()
		var suite_errors := _validate_suite_tests(instance, sid, tests, seen_ids)
		if not suite_errors.is_empty():
			result.errors.append_array(suite_errors)
			continue
		(
			result
			. suites
			. append(
				{
					"suite": instance,
					"suite_id": sid,
					"suite_name": String(instance.suite_name()),
					"stem": stem,
					"tests": tests,
				}
			)
		)
	return result


func _validate_suite_tests(
	suite: E2ESuiteBase, sid: String, tests: Array, seen_ids: Dictionary
) -> Array[String]:
	var errs: Array[String] = []
	for entry in tests:
		if not (entry is Dictionary):
			errs.append("Suite %s has non-Dictionary test descriptor" % sid)
			continue
		var missing_key := false
		for key in ["id", "feature_id", "tier", "title", "method"]:
			if not entry.has(key):
				errs.append("Suite %s descriptor missing key '%s'" % [sid, key])
				missing_key = true
		if missing_key:
			continue
		var cid := String(entry["id"])
		var fid := int(entry["feature_id"])
		var tier := int(entry["tier"])
		var method_name := String(entry["method"])
		if cid.is_empty() or seen_ids.has(cid):
			errs.append("Suite %s duplicate or empty test id '%s'" % [sid, cid])
		seen_ids[cid] = true
		if fid < 1 or fid > 27:
			errs.append("Suite %s test %s invalid feature_id %d" % [sid, cid, fid])
		if tier not in VALID_TIERS:
			errs.append("Suite %s test %s invalid tier %d" % [sid, cid, tier])
		if not suite.has_method(method_name):
			errs.append("Suite %s test %s missing method '%s'" % [sid, cid, method_name])
		if entry.has("features"):
			var extra: Variant = entry["features"]
			if not (extra is Array):
				errs.append("Suite %s test %s 'features' must be an Array" % [sid, cid])
			else:
				for f_item in extra:
					if typeof(f_item) != TYPE_INT or int(f_item) < 1 or int(f_item) > 27:
						errs.append(
							"Suite %s test %s invalid 'features' entry %s" % [sid, cid, str(f_item)]
						)
	return errs


func _collect_matching_cases(suites: Array) -> Array[Dictionary]:
	var matched: Array[Dictionary] = []
	var prefix_lower := _suite_prefix.to_lower()
	for s_info in suites:
		var sid_lower := String(s_info.suite_id).to_lower()
		var stem_lower := String(s_info.stem).to_lower()
		if (
			not prefix_lower.is_empty()
			and not sid_lower.begins_with(prefix_lower)
			and not stem_lower.begins_with(prefix_lower)
		):
			continue
		for desc in s_info.tests:
			if int(desc["tier"]) not in _tiers:
				continue
			if _feature_filter > 0 and not _matches_feature(desc, _feature_filter):
				continue
			matched.append({"suite": s_info.suite, "suite_id": s_info.suite_id, "desc": desc})
	return matched


func _matches_feature(desc: Dictionary, fid: int) -> bool:
	if int(desc["feature_id"]) == fid:
		return true
	var extra: Variant = desc.get("features", [])
	return extra is Array and fid in extra


func _handle_zero_suites(start_ms: int) -> void:
	print("0 suites discovered in %s." % SUITES_DIR)
	_print_summary(0, 0, 0, 0, 0, Time.get_ticks_msec() - start_ms, {})
	if _strict_missing:
		printerr("Strict missing mode active: 0 E2E suites discovered.")
		await _exit_cleanly(1)
		return
	await _exit_cleanly(0)


func _print_list(cases: Array[Dictionary], suite_count: int) -> void:
	for item in cases:
		var desc: Dictionary = item.desc
		print(
			(
				"[LIST] %s | T%d | F%02d | %s | %s"
				% [item.suite_id, int(desc.tier), int(desc.feature_id), desc.id, desc.title]
			)
		)
	print("Listed %d matching E2E test(s) across %d suite(s)." % [cases.size(), suite_count])


func _execute_cases(cases: Array[Dictionary], suite_count: int, start_ms: int) -> int:
	var counts := {"PASS": 0, "FAIL": 0, "SKIP": 0}
	var tier_stats := {
		1: {"pass": 0, "total": 0},
		2: {"pass": 0, "total": 0},
		3: {"pass": 0, "total": 0},
		4: {"pass": 0, "total": 0},
	}
	for item in cases:
		var desc: Dictionary = item.desc
		var tier := int(desc.tier)
		tier_stats[tier].total += 1
		var case_start := Time.get_ticks_msec()
		var harness := E2EHarness.new(self, _strict_missing, _baseline)
		var raw_res: Variant = await item.suite.call(desc.method, harness)
		await harness.cleanup_tracked()
		var final_res := _merge_case_result(raw_res, harness.result())
		var status := String(final_res.get("status", "FAIL"))
		if status not in counts:
			status = "FAIL"
		counts[status] += 1
		if status == "PASS":
			tier_stats[tier].pass += 1
		var elapsed := Time.get_ticks_msec() - case_start
		_print_case_result(item.suite_id, desc, final_res, elapsed)
	_print_summary(
		cases.size(),
		counts["PASS"],
		counts["FAIL"],
		counts["SKIP"],
		suite_count,
		Time.get_ticks_msec() - start_ms,
		tier_stats
	)
	return 0 if counts["FAIL"] == 0 else 1


func _merge_case_result(raw_res: Variant, harness_res: Dictionary) -> Dictionary:
	var h_status := String(harness_res.get("status", "PASS"))
	var h_reason := String(harness_res.get("reason", ""))
	var merged_details := _copy_details(harness_res.get("details", []))
	var r_status := ""
	var r_reason := ""
	if raw_res is Dictionary and raw_res.has("status"):
		r_status = String(raw_res.get("status", ""))
		r_reason = String(raw_res.get("reason", ""))
		if r_status not in ["PASS", "FAIL", "SKIP"]:
			r_reason = "Invalid test result status: %s" % r_status
			r_status = "FAIL"
		elif _strict_missing and r_status == "SKIP":
			r_status = "FAIL"
			r_reason = (
				"STRICT_MISSING: " + r_reason
				if not r_reason.is_empty()
				else "STRICT_MISSING: skipped"
			)
		_append_unique_details(merged_details, raw_res.get("details", []))
	if _strict_missing and h_status == "SKIP":
		h_status = "FAIL"
		if not h_reason.begins_with("STRICT_MISSING:"):
			h_reason = "STRICT_MISSING: " + h_reason
	var final_status := "PASS"
	var final_reason := h_reason if not h_reason.is_empty() else r_reason
	if h_status == "FAIL" or r_status == "FAIL":
		final_status = "FAIL"
		final_reason = h_reason if h_status == "FAIL" and not h_reason.is_empty() else r_reason
		if (
			h_status == "FAIL"
			and r_status == "FAIL"
			and not r_reason.is_empty()
			and r_reason != final_reason
		):
			_append_unique_details(merged_details, [r_reason])
	elif h_status == "SKIP" or r_status == "SKIP":
		final_status = "SKIP"
		final_reason = h_reason if h_status == "SKIP" and not h_reason.is_empty() else r_reason
		if (
			h_status == "SKIP"
			and r_status == "SKIP"
			and not r_reason.is_empty()
			and r_reason != final_reason
		):
			_append_unique_details(merged_details, [r_reason])
	return {
		"status": final_status,
		"reason": final_reason,
		"details": merged_details,
	}


func _copy_details(raw_details: Variant) -> Array[String]:
	var out: Array[String] = []
	_append_unique_details(out, raw_details)
	return out


func _append_unique_details(target: Array[String], source: Variant) -> void:
	if not (source is Array):
		return
	for item in source:
		var text := String(item)
		if not text.is_empty() and text not in target:
			target.append(text)


func _print_case_result(sid: String, desc: Dictionary, res: Dictionary, elapsed_ms: int) -> void:
	var status := String(res.get("status", "FAIL"))
	var reason := String(res.get("reason", ""))
	var line := (
		"[%s] %s | T%d | F%02d | %s | %s"
		% [
			status,
			sid,
			int(desc.tier),
			int(desc.feature_id),
			desc.id,
			desc.title,
		]
	)
	if status == "PASS":
		print("%s (%dms)" % [line, elapsed_ms])
	else:
		print("%s — %s" % [line, reason if not reason.is_empty() else status])
	var details: Variant = res.get("details", [])
	if details is Array:
		for detail in details:
			print("  detail: %s" % String(detail))


func _print_summary(
	total: int,
	passed: int,
	failed: int,
	skipped: int,
	suite_count: int,
	elapsed_ms: int,
	tier_stats: Dictionary
) -> void:
	print("=== E2E SUMMARY ===")
	print(
		(
			"Total: %d | PASS: %d | FAIL: %d | SKIP: %d | Suites: %d | Elapsed: %dms"
			% [total, passed, failed, skipped, suite_count, elapsed_ms]
		)
	)
	var parts: Array[String] = []
	for t in VALID_TIERS:
		var stat: Dictionary = tier_stats.get(t, {"pass": 0, "total": 0})
		parts.append("T%d=%d/%d" % [t, int(stat.pass), int(stat.total)])
	print("By Tier: " + " ".join(parts))


func _print_usage() -> void:
	print(
		(
			"Usage: Godot --headless --path . --fixed-fps 60 --script res://tests/e2e/RunE2E.gd -- "
			+ "[--tier=1|2|3|4|all] [--suite=<prefix>] [--feature=<1..27>] [--list] [--strict-missing]"
		)
	)


func _exit_cleanly(exit_code: int) -> void:
	var globals := root.get_node_or_null("Globals")
	if globals != null and globals.has_method("quit_game"):
		await globals.quit_game(exit_code)
	else:
		quit(exit_code)
