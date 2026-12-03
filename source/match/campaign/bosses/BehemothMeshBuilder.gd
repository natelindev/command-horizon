extends RefCounted

## Instantiates weathered procedural Behemoth `.glb` models with `Mesh.ARRAY_COLOR`
## preserved across every `MeshInstance3D` surface (dark cavity AO < 0.9, range [0.38, 0.98]).


static func instantiate_glb(glb_path: String, faction: String = "") -> Node3D:
	var model: Node3D = null
	if ResourceLoader.exists(glb_path):
		var res = load(glb_path)
		if res is PackedScene:
			model = res.instantiate()
	if model == null and FileAccess.file_exists(glb_path):
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		var abs_path := ProjectSettings.globalize_path(glb_path)
		if doc.append_from_file(abs_path, state) == OK:
			var generated := doc.generate_scene(state)
			if generated is Node3D:
				model = generated
	if model == null:
		return Node3D.new()
	apply_faction_finish(model, faction)
	return model


static func apply_faction_finish(model: Node, faction: String = "") -> void:
	if model == null:
		return
	if faction == "frontier":
		var frontier_mats = load("res://source/match/FrontierMaterials.gd")
		if frontier_mats != null:
			frontier_mats.apply(model)
	else:
		var surface_tex = load("res://source/match/SurfaceTextures.gd")
		if surface_tex != null:
			surface_tex.apply_armor(model)
	var obj_mats = load("res://source/match/ObjectMaterials.gd")
	if obj_mats != null:
		obj_mats.apply(model)


static func extract_part(model: Node, part_name: String) -> Node3D:
	if model == null:
		return null
	var found := model.find_child(part_name, true, false)
	if found == null:
		return null
	if found.get_parent() != null:
		found.get_parent().remove_child(found)
	if found is Node3D:
		found.position = Vector3.ZERO
	return found


static func duplicate_part(template: Node, part_name: String = "") -> Node3D:
	if template == null:
		return null
	var copy := template.duplicate()
	if not part_name.is_empty():
		copy.name = part_name
	if copy is Node3D:
		copy.position = Vector3.ZERO
	return copy


static func ensure_mesh_vertex_colors(mesh: Mesh, base_color: Color = Color(0.82, 0.82, 0.84, 1.0)) -> Mesh:
	if mesh == null:
		return null
	var sc := mesh.get_surface_count()
	if sc <= 0:
		return mesh
	var all_ok := true
	for s in sc:
		var arr := mesh.surface_get_arrays(s)
		var cols: Variant = arr[Mesh.ARRAY_COLOR] if arr.size() > Mesh.ARRAY_COLOR else null
		if not (cols is PackedColorArray) or (cols as PackedColorArray).is_empty():
			all_ok = false
			break
	if all_ok:
		return mesh
	var out := ArrayMesh.new()
	var cr := clampf(base_color.r, 0.38, 0.98)
	var cg := clampf(base_color.g, 0.38, 0.98)
	var cb := clampf(base_color.b, 0.38, 0.98)
	var safe_col := Color(cr, cg, cb, 1.0)
	for s in sc:
		var arr := mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var cols := PackedColorArray()
		cols.resize(verts.size())
		for i in verts.size():
			var shade := clampf(safe_col.r * (0.85 + 0.12 * clampf(verts[i].y, -1.0, 1.0)), 0.38, 0.98)
			cols[i] = Color(shade, clampf(safe_col.g, 0.38, 0.98), clampf(safe_col.b, 0.38, 0.98), 1.0)
		arr[Mesh.ARRAY_COLOR] = cols
		var prim: Mesh.PrimitiveType = mesh.surface_get_primitive_type(s) if mesh is ArrayMesh else Mesh.PRIMITIVE_TRIANGLES
		out.add_surface_from_arrays(prim, arr)
		var mat := mesh.surface_get_material(s)
		if mat != null:
			out.surface_set_material(s, mat)
	return out


static func ensure_subtree_vertex_colors(root: Node, base_color: Color = Color(0.82, 0.82, 0.84, 1.0)) -> void:
	if root == null:
		return
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		if mi is MeshInstance3D and mi.mesh != null:
			mi.mesh = ensure_mesh_vertex_colors(mi.mesh, base_color)


class BehemothTargetability:
	extends Node3D
	var radius: float = 1.0
	var half_extents: Vector2 = Vector2.ZERO
	var width: float = 5.0
	var ring_mesh: Mesh = null
	var _ring: MeshInstance3D = null
	var _tween: Tween = null
	var _unit: Node = null

	func _ready() -> void:
		_unit = get_parent()
		if _unit != null and _unit.has_signal("input_event"):
			_unit.input_event.connect(_on_input_event)
		_ring = MeshInstance3D.new()
		_ring.name = "TargetRing"
		_ring.mesh = ring_mesh
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(0.95, 0.25, 0.25, 0.85)
		_ring.material_override = mat
		_ring.scale = Vector3(1.0, 0.12, 1.0)
		_ring.visible = false
		add_child(_ring)

	func animate() -> void:
		if not is_instance_valid(_ring):
			return
		_ring.visible = true
		_ring.scale = Vector3(1.24, 0.12, 1.24)
		if _tween != null and _tween.is_valid():
			_tween.kill()
		_tween = get_tree().create_tween()
		_tween.tween_property(_ring, "scale", Vector3(0.72, 0.12, 0.72), 0.28).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
		_tween.tween_callback(_ring.hide)

	func _on_input_event(_camera, event, _click_position, _click_normal, _shape_idx) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			var ms := get_node_or_null("/root/MatchSignals")
			if ms != null and ms.has_signal("unit_targeted"):
				ms.unit_targeted.emit(_unit)


static func make_targetability(target_radius: float) -> Node3D:
	var tgt := BehemothTargetability.new()
	tgt.name = "Targetability"
	tgt.radius = target_radius
	var torus := TorusMesh.new()
	torus.inner_radius = maxf(0.2, target_radius - 0.18)
	torus.outer_radius = target_radius
	tgt.ring_mesh = ensure_mesh_vertex_colors(torus, Color(0.88, 0.42, 0.40, 1.0))
	return tgt
