extends Control

## 3-layer 2.5D parallax command deck for the Campaign Hub.
## Replaces legacy 3D interior rooms with layered faction decks and zero SubViewports.

signal hotspot_activated(tab_index: int)

const LAYER_PARALLAX = {
	"far": 0.012,
	"mid": 0.025,
	"near": 0.045,
}
const DECK_ART = {
	"bastion": "res://assets/ui/art/bastion-foundry-dawn.png",
	"helix": "res://assets/ui/art/helix-relay-night.png",
	"frontier": "res://assets/ui/art/frontier-convoy-sunset.png",
}
const DECK_LAYERS = {
	"bastion": {
		"far": "res://assets/ui/art/deck_bastion_far.png",
		"mid": "res://assets/ui/art/deck_bastion_mid.png",
		"near": "res://assets/ui/art/deck_bastion_near.png",
	},
	"helix": {
		"far": "res://assets/ui/art/deck_helix_far.png",
		"mid": "res://assets/ui/art/deck_helix_mid.png",
		"near": "res://assets/ui/art/deck_helix_near.png",
	},
	"frontier": {
		"far": "res://assets/ui/art/deck_frontier_far.png",
		"mid": "res://assets/ui/art/deck_frontier_mid.png",
		"near": "res://assets/ui/art/deck_frontier_near.png",
	},
}
const DECK_TINTS = {
	"bastion": Color("e0b868"),
	"helix": Color("65d6ec"),
	"frontier": Color("e38f52"),
}
const HOTSPOTS = [
	{"tab": 0, "label": "Operations", "rect": Rect2(0.36, 0.45, 0.28, 0.30)},
	{"tab": 1, "label": "Armory & Doctrines", "rect": Rect2(0.06, 0.28, 0.26, 0.48)},
	{"tab": 2, "label": "Comms & Archive", "rect": Rect2(0.68, 0.28, 0.26, 0.48)},
]

var faction: String = "bastion"
var active_tab: int = 0

var _far_layer: TextureRect
var _far_fx: Control
var _mid_layer: TextureRect
var _hotspot_overlay: Control
var _near_layer: TextureRect
var _vignette: ColorRect
var _scan_overlay: Control
var _clock: float = 0.0
var _pointer_norm: Vector2 = Vector2.ZERO
var _hovered_hotspot: int = -1


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_PASS

	_far_layer = _create_layer("FarLayer")
	_far_fx = Control.new()
	_far_fx.name = "FarHorizonFX"
	_far_fx.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_far_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_far_fx.draw.connect(_draw_far_fx)
	add_child(_far_fx)

	_mid_layer = _create_layer("MidLayer")
	_hotspot_overlay = Control.new()
	_hotspot_overlay.name = "HotspotOverlay"
	_hotspot_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hotspot_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hotspot_overlay.draw.connect(_draw_hotspots)
	add_child(_hotspot_overlay)

	_near_layer = _create_layer("NearLayer")

	_vignette = ColorRect.new()
	_vignette.name = "DeckVignette"
	_vignette.color = Color(0.03, 0.04, 0.06, 0.38)
	_vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_vignette)

	_scan_overlay = Control.new()
	_scan_overlay.name = "DeckGridOverlay"
	_scan_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_scan_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scan_overlay.draw.connect(_draw_deck_grid)
	add_child(_scan_overlay)

	set_faction(faction)


func _create_layer(node_name: String) -> TextureRect:
	var rect := TextureRect.new()
	rect.name = node_name
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(rect)
	return rect


func _load_tex(path: String) -> Texture2D:
	if not path.is_empty() and ResourceLoader.exists(path):
		var res := load(path)
		if res is Texture2D:
			return res
	return null


func set_faction(fac: String) -> void:
	faction = fac if DECK_LAYERS.has(fac) else "bastion"
	var spec: Dictionary = DECK_LAYERS[faction]
	if _far_layer != null:
		var far_tex := _load_tex(String(spec.get("far", "")))
		if far_tex == null:
			far_tex = _load_tex(String(DECK_ART.get(faction, "")))
		_far_layer.texture = far_tex
	if _mid_layer != null:
		_mid_layer.texture = _load_tex(String(spec.get("mid", "")))
	if _near_layer != null:
		_near_layer.texture = _load_tex(String(spec.get("near", "")))
	_update_layout()
	if _far_fx != null:
		_far_fx.queue_redraw()
	if _hotspot_overlay != null:
		_hotspot_overlay.queue_redraw()
	if _scan_overlay != null:
		_scan_overlay.queue_redraw()


func set_active_tab(tab_index: int) -> void:
	active_tab = clampi(tab_index, 0, HOTSPOTS.size() - 1)
	if _hotspot_overlay != null:
		_hotspot_overlay.queue_redraw()


func activate_hotspot(tab_index: int) -> void:
	set_active_tab(tab_index)
	hotspot_activated.emit(active_tab)


func _hotspot_rect(spec: Dictionary, layer_offset: Vector2) -> Rect2:
	var r: Rect2 = spec.rect
	return Rect2(
		Vector2(r.position.x * size.x, r.position.y * size.y) + layer_offset,
		Vector2(r.size.x * size.x, r.size.y * size.y)
	)


func _hotspot_at(pos: Vector2) -> int:
	var mid_off := _layer_offset("mid")
	for spec in HOTSPOTS:
		if _hotspot_rect(spec, mid_off).has_point(pos):
			return int(spec.tab)
	return -1


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var hit := _hotspot_at(event.position)
		if hit != _hovered_hotspot:
			_hovered_hotspot = hit
			if _hotspot_overlay != null:
				_hotspot_overlay.queue_redraw()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		var hit := _hotspot_at(event.position)
		if hit >= 0:
			activate_hotspot(hit)
			accept_event()


func _motion_enabled() -> bool:
	var globals := get_node_or_null("/root/Globals")
	return (
		globals != null
		and globals.options != null
		and bool(globals.options.menu_motion)
		and not bool(globals.options.reduced_flashes)
	)


func _layer_offset(layer_key: String) -> Vector2:
	if not _motion_enabled():
		return Vector2.ZERO
	var coef: float = float(LAYER_PARALLAX.get(layer_key, 0.025))
	var span := Vector2(maxf(640.0, size.x), maxf(360.0, size.y))
	var drift := Vector2(sin(_clock * 0.35), cos(_clock * 0.27)) * (span.x * coef * 0.35)
	return (-_pointer_norm * span * coef) + drift


func _process(delta: float) -> void:
	if _far_layer == null:
		return
	var motion := _motion_enabled()
	if not motion:
		_pointer_norm = Vector2.ZERO
		_update_layout()
		return
	_clock += delta
	var vp := get_viewport_rect().size
	var m := get_viewport().get_mouse_position()
	var target_norm := Vector2(
		clampf((m.x / maxf(1.0, vp.x)) - 0.5, -0.5, 0.5),
		clampf((m.y / maxf(1.0, vp.y)) - 0.5, -0.5, 0.5)
	)
	_pointer_norm = _pointer_norm.lerp(target_norm, clampf(delta * 4.5, 0.0, 1.0))
	var hit := _hotspot_at(m)
	if hit != _hovered_hotspot:
		_hovered_hotspot = hit
		if _hotspot_overlay != null:
			_hotspot_overlay.queue_redraw()
	_update_layout()
	if _far_fx != null:
		_far_fx.queue_redraw()
	if _scan_overlay != null:
		_scan_overlay.queue_redraw()


func _update_layout() -> void:
	if _far_layer == null:
		return
	var pad_far := Vector2(22.0, 14.0)
	var pad_mid := Vector2(36.0, 22.0)
	var pad_near := Vector2(56.0, 34.0)
	_far_layer.position = -pad_far + _layer_offset("far")
	_far_layer.size = size + pad_far * 2.0
	if _mid_layer != null:
		_mid_layer.position = -pad_mid + _layer_offset("mid")
		_mid_layer.size = size + pad_mid * 2.0
	if _near_layer != null:
		_near_layer.position = -pad_near + _layer_offset("near")
		_near_layer.size = size + pad_near * 2.0


func _draw_far_fx() -> void:
	if _far_fx == null:
		return
	var tint: Color = DECK_TINTS.get(faction, Color("e0b868"))
	var motion := _motion_enabled()
	var t := _clock if motion else 0.0
	var base_off := _layer_offset("far")
	# Animated tactical horizon scanline & drifting sparks/conduits
	var hy := size.y * 0.42 + base_off.y
	_far_fx.draw_line(
		Vector2(0.0, hy),
		Vector2(size.x, hy),
		Color(tint.r, tint.g, tint.b, 0.14),
		1.5
	)
	for i in 12:
		var seed_f := float(i)
		var sx := fposmod(seed_f * 97.0 + t * (16.0 + float(i % 4) * 6.0), maxf(1.0, size.x))
		var sy := size.y * (0.16 + 0.05 * float(i % 6)) + sin(t * 1.4 + seed_f) * 6.0 + base_off.y
		var rad := 2.0 + float(i % 3)
		_far_fx.draw_circle(Vector2(sx, sy), rad, Color(tint.r, tint.g, tint.b, 0.28))


func _draw_hotspots() -> void:
	if _hotspot_overlay == null:
		return
	var tint: Color = DECK_TINTS.get(faction, Color("e0b868"))
	var mid_off := _layer_offset("mid")
	var pulse := 0.5 + 0.5 * sin(_clock * 3.2) if _motion_enabled() else 0.7
	for spec in HOTSPOTS:
		var tab_idx: int = int(spec.tab)
		var is_hovered := tab_idx == _hovered_hotspot
		var is_active := tab_idx == active_tab
		if not is_hovered and not is_active:
			continue
		var r := _hotspot_rect(spec, mid_off)
		var alpha := (0.48 + 0.25 * pulse) if is_hovered else 0.24
		var col := Color(tint.r, tint.g, tint.b, alpha)
		_hotspot_overlay.draw_rect(r, Color(tint.r, tint.g, tint.b, alpha * 0.18), true)
		_hotspot_overlay.draw_rect(r, col, false, 2.0 if is_hovered else 1.2)


func _draw_deck_grid() -> void:
	var tint: Color = DECK_TINTS.get(faction, Color("e0b868"))
	var line_col := Color(tint.r, tint.g, tint.b, 0.06)
	var step := 64.0
	var x := 0.0
	while x < size.x:
		_scan_overlay.draw_line(Vector2(x, 0), Vector2(x, size.y), line_col, 1.0)
		x += step
	var y := 0.0
	while y < size.y:
		_scan_overlay.draw_line(Vector2(0, y), Vector2(size.x, y), line_col, 1.0)
		y += step
	if _motion_enabled():
		var near_off := _layer_offset("near")
		for i in 10:
			var px := fposmod(float(i) * 141.0 + _clock * 22.0, maxf(1.0, size.x))
			var py := fposmod(float(i) * 83.0 - _clock * 9.0, maxf(1.0, size.y)) + near_off.y * 0.25
			_scan_overlay.draw_circle(Vector2(px, py), 1.8, Color(tint.r, tint.g, tint.b, 0.18))
