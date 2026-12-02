extends Control

## Star-map UI for Meridian Conquest (3 Acts, 12 Nodes, Battalion & Decree Overview).
signal node_chosen(node_id: String)

var state = null
var _root_vbox: VBoxContainer = null
var _header_label: Label = null
var _acts_row: HBoxContainer = null
var _footer_label: Label = null


func _ready() -> void:
	name = "ConquestMapUI"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_ui()
	refresh()


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.name = "Backdrop"
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.05, 0.07, 0.10, 0.96)
	add_child(bg)

	var margin := MarginContainer.new()
	margin.name = "Margin"
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_top", 20)
	margin.add_theme_constant_override("margin_bottom", 20)
	add_child(margin)

	_root_vbox = VBoxContainer.new()
	_root_vbox.name = "Layout"
	_root_vbox.add_theme_constant_override("separation", 14)
	margin.add_child(_root_vbox)

	_header_label = Label.new()
	_header_label.name = "Header"
	_header_label.text = tr("Meridian Conquest")
	_root_vbox.add_child(_header_label)

	_acts_row = HBoxContainer.new()
	_acts_row.name = "ActsRow"
	_acts_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_acts_row.add_theme_constant_override("separation", 18)
	_root_vbox.add_child(_acts_row)

	_footer_label = Label.new()
	_footer_label.name = "Footer"
	_footer_label.text = ""
	_root_vbox.add_child(_footer_label)


func refresh() -> void:
	if _acts_row == null:
		return
	for child in _acts_row.get_children():
		child.queue_free()
	if state == null:
		_header_label.text = tr("Meridian Conquest")
		return
	var bat_name: String = ""
	if state.battalion_index >= 0 and state.battalion_index < state.BATTALIONS.size():
		bat_name = str(state.BATTALIONS[state.battalion_index].name)
	_header_label.text = (
		"%s · %s · %s %d · Seed %d"
		% [tr("Meridian Conquest"), tr(bat_name), tr("Ascension"), int(state.ascension), int(state.seed_value)]
	)
	for act_num in range(1, 4):
		var col := VBoxContainer.new()
		col.name = "Act_%d" % act_num
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_theme_constant_override("separation", 8)
		_acts_row.add_child(col)

		var act_lbl := Label.new()
		act_lbl.text = "%s %d" % [tr("Act"), act_num]
		col.add_child(act_lbl)

		for n in state.nodes:
			if int(n.get("act", 0)) != act_num:
				continue
			var btn := Button.new()
			var nid: String = str(n.get("id", ""))
			btn.name = "Node_" + nid
			var status := "✓" if bool(n.get("cleared", false)) else ("●" if nid == state.current_node_id else "○")
			btn.text = "%s %s · %s" % [status, nid.to_upper(), str(n.get("kind", "skirmish")).capitalize()]
			btn.disabled = not state.is_node_reachable(nid)
			btn.pressed.connect(_on_node_pressed.bind(nid))
			col.add_child(btn)
	_footer_label.text = (
		"%s: %d | %s: %d"
		% [tr("Active Decrees"), state.active_decrees.size(), tr("Mutators"), state.active_mutators.size()]
	)


func _on_node_pressed(node_id: String) -> void:
	if state != null and state.select_node(node_id):
		node_chosen.emit(node_id)
		refresh()
