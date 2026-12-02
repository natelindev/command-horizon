extends Control

## 2D layered parallax command deck for the Campaign Hub.
## Replaces legacy 3D interior rooms with painted faction decks and zero SubViewports.
const DECK_ART = {
	"bastion": "res://assets/ui/art/bastion-foundry-dawn.png",
	"helix": "res://assets/ui/art/helix-relay-night.png",
	"frontier": "res://assets/ui/art/frontier-convoy-sunset.png",
}
const DECK_TINTS = {
	"bastion": Color("e0b868"),
	"helix": Color("65d6ec"),
	"frontier": Color("e38f52"),
}

var faction: String = "bastion"
var _bg: TextureRect
var _vignette: ColorRect
var _scan_overlay: Control
var _clock: float = 0.0
var _parallax_offset: Vector2 = Vector2.ZERO


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bg = TextureRect.new()
	_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bg)
	_vignette = ColorRect.new()
	_vignette.color = Color(0.03, 0.04, 0.06, 0.56)
	_vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_vignette)
	_scan_overlay = Control.new()
	_scan_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_scan_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scan_overlay.draw.connect(_draw_deck_grid)
	add_child(_scan_overlay)
	set_faction(faction)


func set_faction(fac: String) -> void:
	faction = fac if DECK_ART.has(fac) else "bastion"
	if _bg != null and ResourceLoader.exists(DECK_ART[faction]):
		_bg.texture = load(DECK_ART[faction])
	_update_layout()
	if _scan_overlay != null:
		_scan_overlay.queue_redraw()


func _process(delta: float) -> void:
	if _bg == null:
		return
	var motion: bool = (
		Globals.options != null
		and bool(Globals.options.menu_motion)
		and not bool(Globals.options.reduced_flashes)
	)
	if not motion:
		_parallax_offset = Vector2.ZERO
		_update_layout()
		return
	_clock += delta
	var vp := get_viewport_rect().size
	var m := get_viewport().get_mouse_position()
	var norm := Vector2(
		clampf((m.x / maxf(1.0, vp.x)) - 0.5, -0.5, 0.5),
		clampf((m.y / maxf(1.0, vp.y)) - 0.5, -0.5, 0.5)
	)
	var drift := Vector2(sin(_clock * 0.35) * 6.0, cos(_clock * 0.27) * 4.0)
	_parallax_offset = _parallax_offset.lerp(-norm * 18.0 + drift, clampf(delta * 4.0, 0.0, 1.0))
	_update_layout()


func _update_layout() -> void:
	if _bg == null:
		return
	var pad := Vector2(28.0, 20.0)
	_bg.position = -pad + _parallax_offset
	_bg.size = size + pad * 2.0


func _draw_deck_grid() -> void:
	var tint: Color = DECK_TINTS.get(faction, Color("e0b868"))
	var line_col := Color(tint.r, tint.g, tint.b, 0.08)
	var step := 64.0
	var x := 0.0
	while x < size.x:
		_scan_overlay.draw_line(Vector2(x, 0), Vector2(x, size.y), line_col, 1.0)
		x += step
	var y := 0.0
	while y < size.y:
		_scan_overlay.draw_line(Vector2(0, y), Vector2(size.x, y), line_col, 1.0)
		y += step
