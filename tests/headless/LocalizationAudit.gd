# gdlint: disable=max-returns
extends SceneTree

const FORBIDDEN_UNCONDITIONAL = [
	"铁壁局",
	"螺旋集团",
	"赫利克斯",
	"自由边境联盟",
	"边疆契约",
	"材料",
	"原料",
	"电子元件",
	"电路",
	"精炼晶核",
	"后勤储备",
	"补给值",
	"支援能量",
	"神盾元帅",
	"阿吉斯",
	"暗影妮克斯",
	"幽影尼克丝",
	"尼克丝",
	"尼克斯",
	"铁鸦",
	"游侠洛克",
	"探路者鲁克",
	"鲁克",
	"骡式运输车",
	"通量掠行车",
	"通量悬浮采集艇",
	"先驱战车",
	"先驱者",
	"战斗运输平台",
	"战斗平台",
	"前线精炼厂",
	"前线精炼站",
	"工业冶炼厂",
	"移动精炼车",
	"英雄 · ",
	"英雄·",
]

const REN_NON_NAME_COMPOUNDS = [
	"自由放任",
	"班主任",
	"任务",
	"任何",
	"任意",
	"责任",
	"信任",
	"任命",
	"担任",
	"胜任",
	"任由",
	"任凭",
	"放任",
	"前任",
	"现任",
	"继任",
	"就任",
	"离任",
	"连任",
	"上任",
	"卸任",
	"主任",
]

var errors: Array = []
var _latin := RegEx.new()
var _allowed := RegEx.new()
var _ren := RegEx.new()
var _wren := RegEx.new()
var _checked_texts: Dictionary = {}
var _bastion = null
var _factions = null


func _initialize():
	_run.call_deferred()


func _ensure_regexes():
	if _latin.is_valid():
		return
	_latin.compile("[A-Za-z]{3,}|\\b[A-Za-z]{2,}\\s+[A-Za-z]{2,}\\b")
	_allowed.compile(
		(
			"\\b(?:COMMAND HORIZON|OPEN RTS|English|MSAA|HDR|SDR|FSR|Apache|EMP|SAM|"
			+ "VIPER|MBT|VTOL|III)\\b"
			+ "|\\bForward\\+"
			+ "|\\bSoftware / Headless\\b"
			+ "|支持 Windows 和 macOS|Windows 支持手动调整|macOS 请调整显示器亮度"
			+ "|\\[(?:(?:Ctrl|Shift|Alt|Cmd|Meta)\\+)*(?:Up|Down|Left|Right|Home|End|"
			+ "PageUp|PageDown|Insert|Delete|Period|QuoteLeft|Space|Tab|Enter|Esc|Escape|"
			+ "Backspace|F1[0-2]|F[1-9]|[A-Za-z0-9])\\]"
			+ "|(?:(?:Ctrl|Shift|Alt|Cmd|Meta)\\+)+(?:Up|Down|Left|Right|Home|End|"
			+ "PageUp|PageDown|Insert|Delete|Period|QuoteLeft|Space|Tab|Enter|Esc|Escape|"
			+ "Backspace|[A-Za-z0-9]+)?"
			+ "|(?:按住|按)\\s*(?:Shift|Esc|Escape|Tab|Ctrl|Alt|Space|Enter)"
			+ "|(?:Shift|Alt)\\s*\\+\\s*(?:右键|中键)"
			+ "|(?:Esc|Tab|Enter)\\s*(?:取消|保留|关闭|切换|确认)"
			+ "|(?:Up / Down / Left / Right|Space)(?=：)"
		)
	)
	_ren.compile("\\bRen\\b")
	_wren.compile("\\bWren\\b")


func _run():
	_bastion = load("res://source/match/BastionCatalog.gd")
	_factions = load("res://source/match/FactionCatalog.gd")
	_ensure_regexes()
	var globals = root.get_node("Globals")
	var preferences = globals.options
	var original = preferences.capture()
	root.get_node("SaveManager").autosaves_enabled = false
	preferences.restore({"language": "zh_CN", "screen": 1, "edge_scrolling": false})

	_audit_translation_catalog()
	_audit_faction_catalog()
	_audit_technology_catalog()
	_audit_world_lore()
	await _audit_hud_widgets()

	preferences.restore(original)
	for message in errors:
		push_error(message)
	print(
		"Localization audit: %d texts checked, %d failures" % [_checked_texts.size(), errors.size()]
	)
	await globals.quit_game(0 if errors.is_empty() else 1)


func _audit_translation_catalog():
	var catalog = ResourceLoader.load(
		"res://assets/translations/ui.zh_CN.translation", "", ResourceLoader.CACHE_MODE_IGNORE
	)
	_check(catalog != null, "Missing compiled res://assets/translations/ui.zh_CN.translation")
	if catalog == null:
		return
	var keys = catalog.get_message_list()
	_check(keys.size() > 3000, "Compiled translation catalog unexpectedly small: %d" % keys.size())
	for key in keys:
		var en = str(key)
		var zh = str(catalog.get_message(key))
		_check_glossary(zh, en, "ui.zh_CN.translation:" + en)


func _audit_faction_catalog():
	var roles = _bastion.NAMES.keys() + _bastion.MISSION_NAMES.keys()
	for faction in _factions.IDS:
		for role in roles:
			TranslationServer.set_locale("en")
			var title = _factions.title(faction, role)
			var base = _factions._description(faction, role)
			var full = _factions.description(faction, role)
			TranslationServer.set_locale("zh_CN")
			_audit_translated(title, "%s:%s title" % [faction, role])
			if not base.is_empty():
				_audit_translated(base, "%s:%s base_desc" % [faction, role])
				_audit_translated(full, "%s:%s full_desc" % [faction, role], base)


func _audit_technology_catalog():
	var tech = load("res://source/match/research/TechnologyCatalog.gd")
	var all_ids = (
		tech.BRANCHES
		+ [
			"coordination",
			"doctrine",
			"service",
			"weapons_1",
			"weapons_2",
			"weapons_3",
			"armor_1",
			"armor_2",
			"armor_3",
			"dual_purpose_aa",
		]
	)
	for faction in _factions.IDS:
		for id in all_ids:
			TranslationServer.set_locale("en")
			var title = tech.title(id, faction)
			var desc = tech.description(id, faction)
			TranslationServer.set_locale("zh_CN")
			_audit_translated(title, "tech:%s:%s title" % [faction, id])
			if not desc.is_empty():
				_audit_translated(desc, "tech:%s:%s desc" % [faction, id])


func _audit_world_lore():
	var lore = load("res://source/lore/WorldLore.gd")
	for key in [lore.TITLE, lore.TAGLINE, lore.OPENING, lore.TURN, lore.CONFLICT, lore.CAMPAIGN]:
		_audit_translated(key, "WorldLore:" + key.left(24))
	for faction in lore.FACTIONS:
		for field in lore.FACTIONS[faction]:
			_audit_translated(lore.FACTIONS[faction][field], "WorldLore:%s:%s" % [faction, field])


func _audit_hud_widgets():
	var refining_scene_roles = {
		"bastion": "ForwardRefinery",
		"helix": "PhaseCondenser",
		"frontier": "CrackRig",
	}
	for faction in ["bastion", "helix", "frontier"]:
		var settings = load("res://source/data-model/MatchSettings.gd").new()
		settings.skirmish = true
		settings.advanced_start = true
		settings.map_path = "res://source/match/maps/PlainAndSimple.tscn"
		for index in 2:
			var side = load("res://source/data-model/PlayerSettings.gd").new()
			side.controller = index + 1
			side.faction = (
				faction if index == 0 else ("helix" if faction == "bastion" else "bastion")
			)
			settings.players.append(side)
		var game = load("res://source/match/Skirmish.tscn").instantiate()
		game.settings = settings
		game.map = load(settings.map_path).instantiate()
		root.add_child(game)
		current_scene = game
		await _frames(6)
		for side in get_nodes_in_group("players"):
			side.set_process(false)

		var human = game._get_human_player()
		var role = refining_scene_roles[faction]
		var unit = load(_bastion.scene_path(role)).instantiate()
		var hq = _first_unit(human, "CommandCenter")
		game._setup_and_spawn_unit(
			unit, Transform3D(Basis(), hq.global_position + Vector3(8.0, 0.0, 0.0)), human, false
		)
		await _frames(4)

		var refining_panel = load("res://source/match/hud/RefiningPanel.gd").new()
		refining_panel.unit = unit
		game.hud.add_child(refining_panel)
		await _frames(2)
		_scan_node(refining_panel, "RefiningPanel:%s" % faction)
		# Verify RefiningComponent status_summary strings in alternate states too.
		var ref = unit.get_node("Refining")
		_audit_translated(ref.status_summary(), "RefiningComponent:%s:initial" % faction)
		if faction == "bastion":
			human.resource_a = 200
			ref.set_batch_tier("heavy")
			ref.toggle_overpressure()
			_audit_translated(ref.status_summary(), "RefiningComponent:bastion:active")
		elif faction == "helix":
			ref.charge_seconds = 12.0
			_audit_translated(ref.status_summary(), "RefiningComponent:helix:charged")
		elif faction == "frontier":
			ref.deploy()
			_audit_translated(ref.status_summary(), "RefiningComponent:frontier:deploying")
		refining_panel.queue_free()

		var resources_bar = game.find_child("ResourcesBar", true, false)
		_check(resources_bar != null, "ResourcesBar missing in HUD for " + faction)
		if resources_bar != null:
			resources_bar._refresh()
			_scan_node(resources_bar, "ResourcesBar:%s" % faction)

		var idle_badge = game.hud.find_child("IdleWorkerBadge", true, false)
		_check(idle_badge != null, "IdleWorkerBadge missing in HUD for " + faction)
		if idle_badge != null:
			idle_badge._update_tooltip()
			_scan_node(idle_badge, "IdleWorkerBadge:%s" % faction)
			_audit_translated("⚒ Idle: 3", "IdleWorkerBadge:text")

		if faction == "frontier":
			var market_panel = load("res://source/match/hud/MarketPanel.gd").new()
			market_panel.player = human
			game.hud.add_child(market_panel)
			await _frames(2)
			_scan_node(market_panel, "MarketPanel:frontier")
			market_panel.queue_free()

		game.queue_free()
		await _frames(5)


func _first_unit(player, role: String):
	for child in player.get_children():
		if "type" in child and child.type == role and not child.is_queued_for_deletion():
			return child
	return null


func _scan_node(node: Node, origin: String):
	if node is Label or node is Button or node is RichTextLabel:
		_check_runtime_text(node.text, origin + ":" + node.name)
	if node is Control and not node.tooltip_text.is_empty():
		_check_runtime_text(node.tooltip_text, origin + ":" + node.name + ":tooltip")
	for child in node.get_children():
		_scan_node(child, origin)


func _audit_translated(source_text: String, origin: String, raw_english := ""):
	_ensure_regexes()
	var translated = str(TranslationServer.translate(source_text))
	var en_check = source_text if raw_english.is_empty() else raw_english
	if _latin.search(en_check) != null:
		_check(
			translated != en_check, "Untranslated zh_CN string at %s: %s" % [origin, source_text]
		)
	_check_runtime_text(translated, origin, en_check)


func _check_runtime_text(text: String, origin: String, en_context := ""):
	_ensure_regexes()
	if text.is_empty():
		return
	var cache_key = origin + "|" + text
	if _checked_texts.has(cache_key):
		return
	_checked_texts[cache_key] = true
	var translated = str(TranslationServer.translate(text))
	var remaining = _allowed.sub(translated, "", true)
	_check(
		_latin.search(remaining) == null,
		"Untranslated English fragment in zh_CN (%s): %s => %s" % [origin, text, translated]
	)
	_check_glossary(translated, en_context, origin)


func _check_glossary(zh: String, en: String, origin: String):
	_ensure_regexes()
	if zh.strip_edges().is_empty():
		errors.append("Empty zh_CN translation in %s (en=%s)" % [origin, en])
		return
	for term in FORBIDDEN_UNCONDITIONAL:
		_check(not term in zh, "Deprecated glossary term '%s' in %s: %s" % [term, origin, zh])
	var without_coalition = zh.replace("自由边疆联盟", "")
	_check(
		not "自由边疆" in without_coalition,
		"Deprecated term '自由边疆' outside '自由边疆联盟' in %s: %s" % [origin, zh]
	)
	if "边境" in zh:
		var allowed_border = (
			(
				en.begins_with("Border settlements, deserters")
				and not "边境人" in zh
				and not "边境" in zh.replace("边境聚落", "")
			)
			or (en.begins_with("Border rebels who refuse") and not "边境" in zh.replace("边境反抗军", ""))
		)
		_check(allowed_border, "Deprecated term '边境' in %s: %s" % [origin, zh])
	if "物资" in zh:
		var allowed_supplies = false
		if en == "Deliver the medical stores to Hask":
			allowed_supplies = zh.count("医疗物资") == 1 and not "物资" in zh.replace("医疗物资", "")
		elif (
			en
			== (
				"Bastion held the cities that refused. Frontier crews cut the uplinks and ran "
				+ "supplies through the ruins. They agree that Helix must fall. They disagree on "
				+ "who gets to give orders when the shooting stops."
			)
		):
			allowed_supplies = zh.count("运送物资") == 1 and not "物资" in zh.replace("运送物资", "")
		elif (
			en
			== (
				"Do not charge past valuable wrecks while your armor burns. Recover what the "
				+ "route allows, repair between fights, and keep enough mobile force to leave "
				+ "safely."
			)
		):
			allowed_supplies = zh.count("可取的物资") == 1 and not "物资" in zh.replace("可取的物资", "")
		_check(allowed_supplies, "Deprecated term '物资' in %s: %s" % [origin, zh])
	if "工程师" in zh:
		var civil_en = (
			"City defenders, engineers and surviving civil authorities. Bastion believes freedom "
			+ "needs walls, supply lines and people willing to stand their ground. Its commanders "
			+ "must remember that protecting a city is not the same as owning it."
		)
		_check(
			en == civil_en and zh.count("工程师") == 1,
			"Deprecated term '工程师' in %s: %s" % [origin, zh]
		)
	var wren_count = _wren.search_all(en).size()
	if wren_count > 0:
		_check(
			zh.count("雷恩") >= wren_count, "'Wren' must translate to '雷恩' in %s: %s" % [origin, zh]
		)
	if _ren.search(en) != null:
		var zh_for_ren = zh
		for _i in wren_count:
			var idx = zh_for_ren.find("雷恩")
			if idx == -1:
				break
			zh_for_ren = zh_for_ren.substr(0, idx) + zh_for_ren.substr(idx + "雷恩".length())
		var zh_for_ren_stripped = zh_for_ren
		for compound in REN_NON_NAME_COMPOUNDS:
			zh_for_ren_stripped = zh_for_ren_stripped.replace(compound, "")
		_check(
			"任" in zh_for_ren_stripped and not "雷恩" in zh_for_ren,
			"'Ren' must translate to '任', not '雷恩', in %s: %s" % [origin, zh]
		)


func _frames(count: int):
	for _i in count:
		await physics_frame


func _check(condition: bool, message: String):
	if not condition:
		errors.append(message)
