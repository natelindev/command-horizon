extends SceneTree

# Renders crisp 256x256 transparent icons for faction refineries and neutral POIs
# from the same 3D geometry used in battle.
const TARGETS = [
	{
		"scene": "res://source/match/units/ForwardRefinery.tscn",
		"out": "res://assets/ui/bastion/structures-v2/ForwardRefinery.png",
		"faction": "bastion",
		"role": "ForwardRefinery",
		"poi": false,
	},
	{
		"scene": "res://source/match/units/PhaseCondenser.tscn",
		"out": "res://assets/ui/helix/PhaseCondenser.png",
		"faction": "helix",
		"role": "PhaseCondenser",
		"poi": false,
	},
	{
		"scene": "res://source/match/units/CrackRig.tscn",
		"out": "res://assets/ui/frontier/CrackRig.png",
		"faction": "frontier",
		"role": "CrackRig",
		"poi": false,
	},
	{
		"scene": "res://assets/models/environment/neutral/OilRefinery.glb",
		"out": "res://assets/ui/neutral/TechRefinery.png",
		"faction": "neutral",
		"role": "TechRefinery",
		"poi": true,
	},
	{
		"scene": "res://source/match/world/DataRelay.tscn",
		"out": "res://assets/ui/neutral/DataRelay.png",
		"faction": "neutral",
		"role": "DataRelay",
		"poi": true,
	},
]


func _initialize():
	_run.call_deferred()


func _run():
	var factions = load("res://source/match/FactionCatalog.gd")
	var viewport = SubViewport.new()
	viewport.size = Vector2i(256, 256)
	viewport.transparent_bg = true
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)

	var world = WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_COLOR
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color = Color("cfd8e0")
	world.environment.ambient_light_energy = 0.72
	viewport.add_child(world)

	var light = DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-42, -35, 0)
	light.light_energy = 1.45
	viewport.add_child(light)

	var fill = DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-20, 140, 0)
	fill.light_energy = 0.45
	viewport.add_child(fill)

	var camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	viewport.add_child(camera)
	camera.current = true

	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://assets/ui/neutral"))
	DirAccess.make_dir_recursive_absolute(
		ProjectSettings.globalize_path("res://assets/ui/bastion/structures-v2")
	)

	for item in TARGETS:
		var holder = Node3D.new()
		if item.role == "DataRelay":
			var mesh = _build_data_relay_geometry()
			holder.add_child(mesh)
		elif item.poi:
			var model = load(item.scene).instantiate()
			holder.add_child(model)
		else:
			var unit = load(item.scene).instantiate()
			var geom = unit.get_node_or_null("Geometry")
			if geom != null:
				unit.remove_child(geom)
				holder.add_child(geom)
			unit.free()
		viewport.add_child(holder)
		var bounds = factions._bounds(holder, Transform3D.IDENTITY)
		if bounds.size == Vector3.ZERO:
			bounds = AABB(Vector3(-1, 0, -1), Vector3(2, 2, 2))
		var center = bounds.get_center()
		var span = maxf(maxf(bounds.size.x, bounds.size.z), bounds.size.y)
		camera.size = span * 1.32
		camera.position = center + Vector3(span * 1.9, span * 1.55, span * 1.9)
		camera.look_at(center, Vector3.UP)
		for _f in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		var img = viewport.get_texture().get_image()
		if img != null and not img.is_empty():
			img.save_png(ProjectSettings.globalize_path(item.out))
		holder.free()
	print("Rendered %d refinery & neutral POI icons" % TARGETS.size())
	quit()


func _build_data_relay_geometry() -> Node3D:
	var root_n = Node3D.new()
	var steel = StandardMaterial3D.new()
	steel.albedo_color = Color("526270")
	steel.metallic = 0.65
	steel.roughness = 0.4
	var accent = StandardMaterial3D.new()
	accent.albedo_color = Color("64dce8")
	accent.emission_enabled = true
	accent.emission = Color("46c8e0")
	accent.emission_energy_multiplier = 1.4
	var base = MeshInstance3D.new()
	var bmesh = CylinderMesh.new()
	bmesh.top_radius = 1.2
	bmesh.bottom_radius = 1.55
	bmesh.height = 0.55
	base.mesh = bmesh
	base.position = Vector3(0, 0.275, 0)
	base.material_override = steel
	root_n.add_child(base)
	var mast = MeshInstance3D.new()
	var mmesh = CylinderMesh.new()
	mmesh.top_radius = 0.24
	mmesh.bottom_radius = 0.36
	mmesh.height = 2.6
	mast.mesh = mmesh
	mast.position = Vector3(0, 1.55, 0)
	mast.material_override = steel
	root_n.add_child(mast)
	var dish = MeshInstance3D.new()
	var dmesh = CylinderMesh.new()
	dmesh.top_radius = 1.1
	dmesh.bottom_radius = 0.25
	dmesh.height = 0.38
	dish.mesh = dmesh
	dish.position = Vector3(0.2, 2.55, 0.15)
	dish.rotation_degrees = Vector3(38, 0, -24)
	dish.material_override = steel
	root_n.add_child(dish)
	var beacon = MeshInstance3D.new()
	var sp = SphereMesh.new()
	sp.radius = 0.24
	sp.height = 0.48
	beacon.mesh = sp
	beacon.position = Vector3(0, 3.0, 0)
	beacon.material_override = accent
	root_n.add_child(beacon)
	return root_n
