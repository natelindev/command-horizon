extends RefCounted

## Builds procedural weathered Behemoth geometry with baked vertex ambient occlusion
## in Mesh.ARRAY_COLOR strictly within [0.38, 0.98] (dark cavity AO < 0.9).


static func build_weathered_box(
	size: Vector3, base_color: Color, bottom_ao: float = 0.42, top_ao: float = 0.96
) -> ArrayMesh:
	var box := BoxMesh.new()
	box.size = size
	var st := SurfaceTool.new()
	st.create_from(box, 0)
	var src_mesh: ArrayMesh = st.commit()
	var arrays: Array = src_mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors := PackedColorArray()
	colors.resize(verts.size())
	var half_y := maxf(0.01, size.y * 0.5)
	for i in verts.size():
		var t := clampf((verts[i].y + half_y) / (2.0 * half_y), 0.0, 1.0)
		var ao := clampf(lerpf(bottom_ao, top_ao, t), 0.36, 0.98)
		colors[i] = Color(ao, ao, ao, 1.0)
	arrays[Mesh.ARRAY_COLOR] = colors
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = base_color
	mat.vertex_color_use_as_albedo = true
	mat.metallic = 0.45
	mat.roughness = 0.72
	out.surface_set_material(0, mat)
	return out


static func add_part(
	parent: Node3D,
	part_name: String,
	size: Vector3,
	pos: Vector3,
	color: Color,
	bottom_ao: float = 0.44,
	top_ao: float = 0.95
) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = part_name
	mi.mesh = build_weathered_box(size, color, bottom_ao, top_ao)
	mi.position = pos
	parent.add_child(mi)
	return mi
