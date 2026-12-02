extends SceneTree

var errors: Array = []


func _initialize():
	_run.call_deferred()


func _run():
	var OptionsScript = load("res://source/data-model/Options.gd")
	var globals = root.get_node("Globals")
	var preferences = globals.options
	var original = preferences.capture()
	var archive = "user://options-regression-%d.tres" % OS.get_process_id()
	root.get_node("SaveManager").autosaves_enabled = false

	var fresh = OptionsScript.new()
	_check(fresh.health_bars == 2, "Fresh Options.health_bars must default to 2 (Damaged only)")
	_check(OptionsScript.DEFAULTS.get("health_bars") == 2, "DEFAULTS.health_bars must be 2")
	_check(not OptionsScript.default_subtitles("en"), "default_subtitles('en') must be false")
	_check(OptionsScript.default_subtitles("zh"), "default_subtitles('zh') must be true")
	_check(OptionsScript.default_subtitles("pl"), "default_subtitles('pl') must be true")
	_check(
		OptionsScript.default_subtitles("en", "zh_CN"),
		"default_subtitles('en', 'zh_CN') must be true"
	)
	_check(
		not OptionsScript.default_subtitles("", "en"), "default_subtitles('', 'en') must be false"
	)
	_check(
		fresh.subtitles == OptionsScript.default_subtitles(OS.get_locale_language()),
		"Fresh Options.subtitles must match default_subtitles(OS.get_locale_language())"
	)

	var menu = load("res://source/main-menu/Main.tscn").instantiate()
	root.add_child(menu)
	current_scene = menu
	await _frames(4)

	# Verify _defaults() preserves zh_CN language and sets subtitles=true, health_bars=2.
	(
		preferences
		. restore(
			{
				"language": "zh_CN",
				"health_bars": 0,
				"subtitles": false,
				"master_volume": 0.2,
				"interface_scale": 1.5,
				"screen": 1,
			}
		)
	)
	var dialog = globals.open_settings()
	dialog.save_path = archive
	await _frames(2)
	dialog._defaults()
	await _frames(1)
	_check(preferences.language == "zh_CN", "_defaults() must preserve zh_CN language")
	_check(preferences.health_bars == 2, "_defaults() must reset health_bars to 2")
	_check(preferences.subtitles == true, "_defaults() with zh_CN must enable subtitles")
	_check(is_equal_approx(preferences.master_volume, 0.8), "_defaults() must reset master_volume")
	_check(
		is_equal_approx(preferences.interface_scale, 1.0), "_defaults() must reset interface_scale"
	)
	_check(
		TranslationServer.get_locale() == "zh_CN",
		"_defaults() must keep TranslationServer locale zh_CN"
	)
	_check(
		dialog.controls.language.selected == 1,
		"Language selector must remain zh_CN after _defaults()"
	)
	_check(
		dialog.controls.health_bars.selected == 2,
		"Health bar selector must show Damaged only after _defaults()"
	)
	_check(
		dialog.controls.subtitles.button_pressed,
		"Subtitles checkbox must be checked after zh_CN _defaults()"
	)
	dialog._finish(true)
	await _frames(2)
	var saved = ResourceLoader.load(archive, "", ResourceLoader.CACHE_MODE_IGNORE)
	_check(
		saved != null and saved.language == "zh_CN" and saved.health_bars == 2 and saved.subtitles,
		"Persisted defaults lost zh_CN/health_bars/subtitles"
	)

	# Verify SettingsDialog._defaults() preserves en language with default_subtitles(OS, "en").
	(
		preferences
		. restore(
			{
				"language": "en",
				"health_bars": 1,
				"subtitles": true,
				"master_volume": 0.3,
				"screen": 1,
			}
		)
	)
	var en_dialog = globals.open_settings()
	en_dialog.save_path = archive
	await _frames(2)
	en_dialog._defaults()
	await _frames(1)
	var expected_en_subtitles = OptionsScript.default_subtitles(OS.get_locale_language(), "en")
	_check(preferences.language == "en", "_defaults() must preserve en language")
	_check(preferences.health_bars == 2, "_defaults() must reset health_bars to 2 for en")
	_check(
		preferences.subtitles == expected_en_subtitles,
		"_defaults() with en must set subtitles to default_subtitles(OS, 'en')"
	)
	_check(
		TranslationServer.get_locale() == "en", "_defaults() must keep TranslationServer locale en"
	)
	en_dialog._finish(false)
	await _frames(2)

	menu.queue_free()
	await _frames(4)
	if FileAccess.file_exists(archive):
		DirAccess.remove_absolute(archive)
	preferences.restore(original)

	for message in errors:
		push_error(message)
	print("Options regression: %d failures" % errors.size())
	await globals.quit_game(0 if errors.is_empty() else 1)


func _frames(count: int):
	for _i in count:
		await physics_frame


func _check(condition: bool, message: String):
	if not condition:
		errors.append(message)
