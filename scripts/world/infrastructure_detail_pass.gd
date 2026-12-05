extends RefCounted
class_name InfrastructureDetailPass

# Lightweight road-surface details for the existing streamed island road network.
# All markings are merged into one mesh; roadside reflectors use one MultiMesh.
# No extra physics bodies are created, so the existing road collision remains authoritative.

static func apply(world: Node3D, road_segments: Array[Dictionary], terrain: Node) -> void:
	if road_segments.is_empty() or not is_instance_valid(world) or not is_instance_valid(terrain):
		push_warning("[InfrastructureDetailPass] Road network or terrain is unavailable")
		return

	var detail_root := Node3D.new()
	detail_root.name = "RoadSurfaceDetails"
	world.add_child(detail_root)

	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var reflector_transforms: Array[Transform3D] = []

	for segment_variant in road_segments:
		var segment: Dictionary = segment_variant
		if not segment.has("start") or not segment.has("finish"):
			continue
		var start: Vector2 = segment["start"]
		var finish: Vector2 = segment["finish"]
		var direction := finish - start
		var distance := direction.length()
		if distance < 8.0:
			continue
		direction = direction.normalized()
		var side := Vector2(-direction.y, direction.x)

		# Thin, worn white edge lines follow the actual terrain height.
		var edge_step := 7.0
		var edge_count := maxi(1, ceili(distance / edge_step))
		for edge_index in range(edge_count):
			var t0 := float(edge_index) / float(edge_count)
			var t1 := float(edge_index + 1) / float(edge_count)
			var c0 := start.lerp(finish, t0)
			var c1 := start.lerp(finish, t1)
			_add_marking_strip(surface, terrain, c0, c1, side, -2.08, 0.045, Color(0.72, 0.70, 0.61, 0.72))
			_add_marking_strip(surface, terrain, c0, c1, side, 2.08, 0.045, Color(0.72, 0.70, 0.61, 0.72))

		# Broken yellow centre line: short segments with realistic gaps.
		var dash_length := 3.0
		var dash_period := 8.0
		var dash_count := int(distance / dash_period) + 1
		for dash_index in range(dash_count):
			var dash_start := float(dash_index) * dash_period
			var dash_end := minf(dash_start + dash_length, distance)
			if dash_end <= dash_start:
				continue
			var c0 := start + direction * dash_start
			var c1 := start + direction * dash_end
			_add_marking_strip(surface, terrain, c0, c1, side, 0.0, 0.055, Color(0.78, 0.63, 0.27, 0.88))

		# Small reflective roadside posts, instanced in a single draw call.
		var reflector_spacing := 38.0
		var reflector_count := int(distance / reflector_spacing)
		for reflector_index in range(1, reflector_count + 1):
			var along := float(reflector_index) * reflector_spacing
			var center := start + direction * along
			for road_side in [-1.0, 1.0]:
				var pos2 := center + side * road_side * 2.72
				var ground_y := float(terrain.call("height_at", pos2.x, pos2.y))
				var post_position := Vector3(pos2.x, ground_y + 0.34, pos2.y)
				reflector_transforms.append(Transform3D(Basis.IDENTITY, post_position))

	surface.generate_normals()
	var marking_mesh := surface.commit()
	if marking_mesh != null and marking_mesh.get_surface_count() > 0:
		var marking_material := StandardMaterial3D.new()
		marking_material.vertex_color_use_as_albedo = true
		marking_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		marking_material.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
		marking_material.roughness = 0.92
		marking_material.no_depth_test = false
		marking_material.cull_mode = BaseMaterial3D.CULL_DISABLED
		marking_mesh.surface_set_material(0, marking_material)
		var marking_instance := MeshInstance3D.new()
		marking_instance.name = "MergedLaneAndEdgeMarkings"
		marking_instance.mesh = marking_mesh
		marking_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		detail_root.add_child(marking_instance)

	if not reflector_transforms.is_empty():
		var reflector_multimesh := MultiMesh.new()
		reflector_multimesh.transform_format = MultiMesh.TRANSFORM_3D
		reflector_multimesh.mesh = BoxMesh.new()
		var post_mesh := BoxMesh.new()
		post_mesh.size = Vector3(0.12, 0.68, 0.12)
		reflector_multimesh.mesh = post_mesh
		reflector_multimesh.instance_count = reflector_transforms.size()
		for index in range(reflector_transforms.size()):
			reflector_multimesh.set_instance_transform(index, reflector_transforms[index])
		var reflectors := MultiMeshInstance3D.new()
		reflectors.name = "RoadsideReflectorPosts"
		reflectors.multimesh = reflector_multimesh
		var reflector_material := StandardMaterial3D.new()
		reflector_material.albedo_color = Color(0.72, 0.68, 0.50)
		reflector_material.roughness = 0.58
		reflector_material.metallic = 0.12
		reflectors.material_override = reflector_material
		reflectors.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		detail_root.add_child(reflectors)

	print("[InfrastructureDetailPass] Road markings and reflector instances: ", reflector_transforms.size())


static func _add_marking_strip(surface: SurfaceTool, terrain: Node, center0: Vector2, center1: Vector2, side: Vector2, side_offset: float, half_width: float, tint: Color) -> void:
	var p0 := center0 + side * side_offset
	var p1 := center1 + side * side_offset
	var lateral := side * half_width
	var a := Vector3(p0.x - lateral.x, float(terrain.call("height_at", p0.x - lateral.x, p0.y - lateral.y)) + 0.235, p0.y - lateral.y)
	var b := Vector3(p1.x - lateral.x, float(terrain.call("height_at", p1.x - lateral.x, p1.y - lateral.y)) + 0.235, p1.y - lateral.y)
	var c := Vector3(p0.x + lateral.x, float(terrain.call("height_at", p0.x + lateral.x, p0.y + lateral.y)) + 0.235, p0.y + lateral.y)
	var d := Vector3(p1.x + lateral.x, float(terrain.call("height_at", p1.x + lateral.x, p1.y + lateral.y)) + 0.235, p1.y + lateral.y)
	surface.set_color(tint)
	surface.add_vertex(a)
	surface.set_color(tint)
	surface.add_vertex(b)
	surface.set_color(tint)
	surface.add_vertex(c)
	surface.set_color(tint)
	surface.add_vertex(c)
	surface.set_color(tint)
	surface.add_vertex(b)
	surface.set_color(tint)
	surface.add_vertex(d)
