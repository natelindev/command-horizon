extends Control

## Layered tactical motion briefing with per-mission contour maps,
## timeline directives (pan_to, draw_arrow, pulse_zone, artillery_ring),
## commander portrait states (normal, tense, static_damaged), and live audio waveform.
const Catalog = preload("res://source/match/campaign/CampaignCatalog.gd")
const BattleTheme = preload("res://source/match/hud/BattleTheme.gd")
const COMMANDERS = {"bastion": "aegis", "helix": "nyx", "frontier": "rook"}
const BRIEFINGS_PATH = "res://assets/audio/campaign/briefings.json"
const MISSION_MAPS = {
	"supply_line": "res://assets/ui/campaign/contours/supply_line.png",
	"first_orders": "res://assets/ui/campaign/contours/first_orders.png",
	"split_signal": "res://assets/ui/campaign/contours/split_signal.png",
	"bastion_cinder_ford": "res://assets/ui/campaign/contours/bastion_cinder_ford.png",
	"broken_foundry": "res://assets/ui/campaign/contours/broken_foundry.png",
	"command_horizon": "res://assets/ui/campaign/contours/command_horizon.png",
	"helix_quiet_streets": "res://assets/ui/campaign/contours/helix_quiet_streets.png",
	"helix_the_gate": "res://assets/ui/campaign/contours/helix_the_gate.png",
	"helix_cinder_ford": "res://assets/ui/campaign/contours/helix_cinder_ford.png",
	"helix_pruning": "res://assets/ui/campaign/contours/helix_pruning.png",
	"helix_severance": "res://assets/ui/campaign/contours/helix_severance.png",
	"frontier_drainage": "res://assets/ui/campaign/contours/frontier_drainage.png",
	"frontier_cinder_ford": "res://assets/ui/campaign/contours/frontier_cinder_ford.png",
	"frontier_salvage": "res://assets/ui/campaign/contours/frontier_salvage.png",
	"frontier_wren": "res://assets/ui/campaign/contours/frontier_wren.png",
	"frontier_the_coalition": "res://assets/ui/campaign/contours/frontier_the_coalition.png",
}
const FACTION_SCHEMATIC = {
	"bastion": Color("e7c989"),
	"helix": Color("7fe0ec"),
	"frontier": Color("e39f59"),
}
const VALID_VERBS = ["pan_to", "draw_arrow", "pulse_zone", "artillery_ring"]
const PORTRAIT_STATES = ["normal", "tense", "static_damaged"]
const DURATION = 48.0

var mission_id = "supply_line"
var elapsed = 0.0
var duration = DURATION
var backdrop: TextureRect
var foreground: TextureRect
var dialogue_panel: PanelContainer
var title_label: Label
var caption
var skip_button: Button
var theater: Control
var objectives: Label
var progress: ProgressBar
var waveform: Control
var active_directives: Array = []
var portrait_state: String = "normal"

var _map_points = PackedVector2Array()
var _faction = "bastion"
var _objective_lines = []
var _theater_preview: Texture2D = null
var _normal_portrait: Texture2D = null
var _briefings_data: Dictionary = {}
var _pan_target: Vector2 = Vector2(0.5, 0.5)


func _ready():
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP
	_load_briefings_data()
	backdrop = _picture()
	foreground = _picture()
	var shade = ColorRect.new()
	shade.color = Color(0.01, 0.02, 0.03, .2)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	theater = Control.new()
	theater.mouse_filter = Control.MOUSE_FILTER_IGNORE
	theater.draw.connect(_draw_theater)
	add_child(theater)
	objectives = Label.new()
	objectives.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	objectives.clip_text = true
	objectives.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	objectives.add_theme_font_size_override("font_size", 17)
	objectives.add_theme_color_override("font_color", Color("f2e8cf"))
	objectives.add_theme_color_override("font_shadow_color", Color.BLACK)
	objectives.add_theme_constant_override("shadow_outline_size", 6)
	add_child(objectives)
	objectives.minimum_size_changed.connect(func(): _layout.call_deferred())
	dialogue_panel = PanelContainer.new()
	BattleTheme.apply(dialogue_panel, 18, 12)
	add_child(dialogue_panel)
	dialogue_panel.resized.connect(func(): _layout.call_deferred())
	dialogue_panel.minimum_size_changed.connect(func(): _layout.call_deferred())
	var column = VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	dialogue_panel.add_child(column)
	var title_row = HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 10)
	column.add_child(title_row)
	title_label = Label.new()
	title_label.add_theme_font_size_override("font_size", 18)
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_child(title_label)
	waveform = Control.new()
	waveform.name = "AudioWaveform"
	waveform.custom_minimum_size = Vector2(120, 20)
	waveform.mouse_filter = Control.MOUSE_FILTER_IGNORE
	waveform.draw.connect(_draw_waveform)
	title_row.add_child(waveform)
	caption = load("res://source/match/hud/SubtitleCard.gd").new()
	column.add_child(caption)
	var actions = HBoxContainer.new()
	column.add_child(actions)
	progress = ProgressBar.new()
	progress.show_percentage = false
	progress.max_value = DURATION
	progress.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	progress.custom_minimum_size.y = 4
	progress.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	actions.add_child(progress)
	skip_button = Button.new()
	skip_button.text = tr("Continue / skip briefing")
	actions.add_child(skip_button)
	resized.connect(_layout)
	configure(mission_id)


func _load_briefings_data() -> void:
	if not FileAccess.file_exists(BRIEFINGS_PATH):
		return
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(BRIEFINGS_PATH)) == OK and json.data is Dictionary:
		_briefings_data = json.data


func _picture() -> TextureRect:
	var picture = TextureRect.new()
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(picture)
	return picture


func configure(id: String):
	mission_id = id
	if not is_node_ready():
		return
	var ops := Catalog.operations()
	var operation: Dictionary = ops.get(id, ops.get("supply_line", {}))
	_faction = str(operation.get("faction", "bastion"))
	backdrop.texture = load("res://assets/ui/campaign/briefings/%s-environment.png" % _faction)
	_normal_portrait = load("res://assets/ui/campaign/briefings/%s.png" % COMMANDERS.get(_faction, "aegis"))
	foreground.texture = _normal_portrait
	foreground.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	set_portrait_state("normal")
	var contour_path: String = str(MISSION_MAPS.get(id, ""))
	_theater_preview = load(contour_path) if (not contour_path.is_empty() and ResourceLoader.exists(contour_path)) else null
	title_label.text = "%s · %s" % [str(operation.get("number", "01")), tr(str(operation.get("title", id)))]
	var points = operation.get("objectives", [])
	_map_points.clear()
	for objective in points:
		_map_points.append(Vector2(objective.point[0] / 168.0, objective.point[1] / 120.0))
	if _map_points.is_empty():
		_map_points = PackedVector2Array([Vector2(.1, .7), Vector2(.48, .32), Vector2(.85, .5)])
	_objective_lines.clear()
	for objective in points:
		_objective_lines.append(
			objective.zh_CN if Globals.options.language == "zh_CN" else objective.title
		)
	if points.is_empty():
		var summary = (
			operation.get("summary_zh", "") if Globals.options.language == "zh_CN" else operation.get("summary", "")
		)
		_objective_lines.append(
			summary.split("。" if Globals.options.language == "zh_CN" else ".")[0]
		)
	var bdata: Dictionary = _briefings_data.get(id, {})
	if bdata.has("duration") and float(bdata.duration) > 0.0:
		duration = float(bdata.duration)
	else:
		duration = DURATION
	seek(0.0)
	_layout()


func set_portrait_state(state: String) -> void:
	if state not in PORTRAIT_STATES:
		portrait_state = "normal"
		if foreground != null:
			foreground.texture = _normal_portrait
			foreground.modulate = Color.WHITE
		return
	portrait_state = state
	if foreground == null:
		return
	foreground.texture = _normal_portrait
	match state:
		"tense":
			foreground.modulate = Color(1.0, 0.88, 0.82, 1.0)
		"static_damaged":
			foreground.modulate = Color(0.84, 0.92, 0.96, 0.92)
		_:
			foreground.modulate = Color.WHITE


func apply_directives(directives: Array) -> void:
	var filtered: Array = []
	for d in directives:
		if not (d is Dictionary):
			continue
		var verb := str(d.get("verb", ""))
		if verb not in VALID_VERBS:
			continue
		filtered.append(d)
		if verb == "pan_to":
			_pan_target = Vector2(
				clampf(float(d.get("x", 0.5)), 0.0, 1.0),
				clampf(float(d.get("y", 0.5)), 0.0, 1.0)
			)
	active_directives = filtered
	_layout()
	if is_instance_valid(theater):
		theater.queue_redraw()


func seek(seconds: float):
	elapsed = clampf(seconds, 0.0, duration)
	if not is_node_ready():
		return
	progress.max_value = duration
	progress.value = elapsed
	var segs: Array = _briefings_data.get(mission_id, {}).get("segments", [])
	var acc := 0.0
	var seg_directives: Array = []
	for seg in segs:
		var sd := maxf(0.1, float(seg.get("duration", 10.0)))
		if elapsed <= acc + sd or seg == segs.back():
			seg_directives = seg.get("directives", seg.get("commands", []))
			break
		acc += sd
	apply_directives(seg_directives)
	var index = mini(
		_objective_lines.size() - 1, floori(elapsed / maxf(0.1, duration) * _objective_lines.size())
	)
	if index >= 0:
		objectives.text = (
			tr("Deployment plan")
			+ " · %d/%d\n" % [index + 1, _objective_lines.size()]
			+ _objective_lines[index]
			+ "\n"
			+ tr("Secondary objective: return your hero with at least half hull intact.")
		)
	_layout()
	if is_instance_valid(theater):
		theater.queue_redraw()
	if is_instance_valid(waveform):
		waveform.queue_redraw()


func _layout():
	if not is_instance_valid(backdrop):
		return
	var motion = Globals.options.menu_motion and not Globals.options.reduced_flashes
	var pan = elapsed / maxf(0.1, duration) if motion else .5
	var pan_dx := (_pan_target.x - 0.5) * size.x * 0.06
	var pan_dy := (_pan_target.y - 0.5) * size.y * 0.04
	backdrop.position = Vector2(-size.x * .05 + pan * size.x * .035 + pan_dx, -size.y * .035 + pan_dy)
	backdrop.size = size * 1.1
	foreground.position = Vector2(-size.x * .04 + pan * size.x * .02, size.y * .035)
	foreground.size = Vector2(size.x * .46, size.y * .9)
	var panel_width = minf(900, maxf(1, size.x - 48))
	var panel_style = dialogue_panel.get_theme_stylebox("panel")
	caption.custom_minimum_size.x = maxf(
		1,
		(
			panel_width
			- panel_style.get_content_margin(SIDE_LEFT)
			- panel_style.get_content_margin(SIDE_RIGHT)
		)
	)
	dialogue_panel.size.x = panel_width
	dialogue_panel.size.y = dialogue_panel.get_combined_minimum_size().y
	dialogue_panel.position = Vector2(
		(size.x - dialogue_panel.size.x) / 2, size.y - dialogue_panel.size.y - 16
	)
	theater.position = Vector2(size.x * .44, size.y * .10)
	theater.size = Vector2(size.x * .51, minf(size.y * .25, 190))
	var objective_font_size = 13 if size.y < 600 else 17
	objectives.add_theme_font_size_override("font_size", objective_font_size)
	if size.y < 600:
		objectives.size.x = maxf(1, size.x - 48)
		var avail_h: float = maxf(24.0, dialogue_panel.position.y - 24.0)
		var obj_h: float = clampf(objectives.get_combined_minimum_size().y, 20.0, avail_h * 0.45)
		objectives.position = Vector2(24, maxf(12, dialogue_panel.position.y - obj_h - 12))
		objectives.size.y = maxf(16.0, minf(obj_h, dialogue_panel.position.y - objectives.position.y - 8.0))
		theater.position.y = 10
		theater.size.y = maxf(1, minf(size.y * .24, objectives.position.y - 18))
	else:
		objectives.position = theater.position + Vector2(10, theater.size.y + 12)
		objectives.size = Vector2(
			theater.size.x - 20, maxf(20, dialogue_panel.position.y - objectives.position.y - 14)
		)


func _draw_waveform() -> void:
	if not is_instance_valid(waveform):
		return
	var accent: Color = FACTION_SCHEMATIC.get(_faction, Color("e7c989"))
	var bars := 18
	var w := waveform.size.x
	var h := waveform.size.y
	if w <= 4.0 or h <= 4.0:
		return
	var step := w / float(bars)
	for i in bars:
		var phase: float = float(elapsed) * 5.0 + float(i) * 0.55
		var amp: float = 0.25 + 0.75 * absf(sin(phase))
		var bh: float = maxf(2.0, (h - 2.0) * amp)
		var rect := Rect2(i * step + 1.0, (h - bh) * 0.5, maxf(2.0, step - 2.0), bh)
		waveform.draw_rect(rect, Color(accent.r, accent.g, accent.b, 0.85), true)


func _draw_theater():
	var rect = Rect2(Vector2.ZERO, theater.size)
	theater.draw_style_box(BattleTheme.socket(12, 10), rect)
	var inset = Vector2(18, minf(18, theater.size.y * .18))
	var span = theater.size - inset * 2
	if span.x <= 4.0 or span.y <= 4.0:
		return
	var map_rect = Rect2(inset, span)
	var accent = FACTION_SCHEMATIC.get(_faction, Color("e7c989"))
	var grid_tint = accent.lerp(Color("6fa3ad"), 0.55)
	if _theater_preview != null:
		theater.draw_texture_rect(_theater_preview, map_rect, false, Color(0.85, 0.90, 0.94, 0.65))
	theater.draw_rect(map_rect, Color(0.03, 0.06, 0.08, 0.24), true)
	theater.draw_rect(map_rect, Color(grid_tint.r, grid_tint.g, grid_tint.b, 0.28), false, 1.0)
	for index in 7:
		var x = inset.x + span.x * index / 6.0
		theater.draw_line(
			Vector2(x, inset.y),
			Vector2(x, inset.y + span.y),
			Color(grid_tint.r, grid_tint.g, grid_tint.b, 0.16)
		)
	for index in 5:
		var y = inset.y + span.y * index / 4.0
		theater.draw_line(
			Vector2(inset.x, y),
			Vector2(inset.x + span.x, y),
			Color(grid_tint.r, grid_tint.g, grid_tint.b, 0.16)
		)
	# Draw active timeline directives
	var motion = Globals.options.menu_motion and not Globals.options.reduced_flashes
	var pulse = 0.5 + 0.5 * sin(elapsed * 4.0) if motion else 0.7
	for d in active_directives:
		var verb := str(d.get("verb", ""))
		if verb == "draw_arrow":
			var f_arr: Array = d.get("from", [0.2, 0.5])
			var t_arr: Array = d.get("to", [0.8, 0.5])
			if f_arr.size() >= 2 and t_arr.size() >= 2:
				var p0: Vector2 = inset + Vector2(float(f_arr[0]), float(f_arr[1])) * span
				var p1: Vector2 = inset + Vector2(float(t_arr[0]), float(t_arr[1])) * span
				theater.draw_line(p0, p1, accent, 2.5, true)
				var dir: Vector2 = (p0 - p1).normalized()
				theater.draw_line(p1, p1 + dir.rotated(0.5) * 10.0, accent, 2.5, true)
				theater.draw_line(p1, p1 + dir.rotated(-0.5) * 10.0, accent, 2.5, true)
		elif verb == "pulse_zone":
			var pc: Vector2 = inset + Vector2(float(d.get("x", 0.5)), float(d.get("y", 0.5))) * span
			var r: float = maxf(8.0, float(d.get("radius", 0.12)) * minf(span.x, span.y)) * (0.85 + 0.25 * float(pulse))
			theater.draw_arc(pc, r, 0.0, TAU, 28, accent, 2.0, true)
		elif verb == "artillery_ring":
			var ac: Vector2 = inset + Vector2(float(d.get("x", 0.5)), float(d.get("y", 0.5))) * span
			var ar: float = maxf(10.0, float(d.get("radius", 0.14)) * minf(span.x, span.y))
			theater.draw_arc(ac, ar, 0.0, TAU, 28, Color("ee6b5e"), 2.2, true)
			theater.draw_line(ac - Vector2(6, 0), ac + Vector2(6, 0), Color("ee6b5e"), 1.5)
			theater.draw_line(ac - Vector2(0, 6), ac + Vector2(0, 6), Color("ee6b5e"), 1.5)
	for index in _map_points.size():
		var point = inset + _map_points[index] * span
		theater.draw_circle(point, 4.5, Color(0.05, 0.08, 0.10, 0.9))
		theater.draw_circle(point, 3.0, accent)
