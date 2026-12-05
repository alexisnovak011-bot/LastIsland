extends RefCounted
class_name InfrastructureDetailPass

# Second-pass road dressing. Geometry is merged into two meshes and one MultiMesh
# to keep draw calls low on mobile. Existing road collision remains unchanged.

const ROAD_HALF_WIDTH := 2.4
const SHOULDER_OUTER := 3.65
const SURFACE_LIFT := 0.245
const REFLECTOR_SPACING := 46.0


static func apply(world: Node3D, road_segments: Array[Dictionary], terrain: Node) -> void:
	if not is_instance_valid(world) or not is_instance_valid(terrain) or road_segments.is_empty():
		push_warning("[InfrastructureDetailPass] Road network or terrain is unavailable")
		return

	var detail_root := Node3D.new()
	detail_root.name = "RoadSurfaceDetails"
	world.add_child(detail_root)

	var markings := SurfaceTool.new()
	markings.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tire_wear := SurfaceTool.new()
	tire_wear.begin(Mesh.PRIMITIVE_TRIANGLES)
	var shoulders := SurfaceTool.new()
	shoulders.begin(Mesh.PRIMITIVE_TRIANGLES)
	var asphalt_seams := SurfaceTool.new()
	asphalt_seams.begin(Mesh.PRIMITIVE_TRIANGLES)
	var reflector_transforms: Array[Transform3D] = []
	var valid_segments := 0

	for segment_variant in road_segments:
		var segment: Dictionary = segment_variant
		if not segment.has("start") or not segment.has("finish"):
			continue
		var start: Vector2 = segment["start"]
		var finish: Vector2 = segment["finish"]
		var delta := finish - start
		var distance := delta.length()
		if distance < 18.0:
			continue

		valid_segments += 1
		var direction := delta / distance
		var side := Vector2(-direction.y, direction.x)

		# Gravel shoulders bridge the dark asphalt into the surrounding terrain.
		# Their vertex tint varies deterministically to avoid a flat painted strip.
		var shoulder_step := 8.0
		var shoulder_count := maxi(1, ceili(distance / shoulder_step))
		for i in range(shoulder_count):
			var t0 := float(i) / float(shoulder_count)
			var t1 := float(i + 1) / float(shoulder_count)
			var c0 := start.lerp(finish, t0)
			var c1 := start.lerp(finish, t1)
			# Subtle paired wheel-wear bands break up the perfectly uniform asphalt.
			_add_marking_strip(tire_wear, terrain, c0, c1, side, -0.92, 0.19, Color(0.61, 0.63, 0.61))
			_add_marking_strip(tire_wear, terrain, c0, c1, side, 0.92, 0.19, Color(0.61, 0.63, 0.61))
			var noise_value := sin(float(i) * 1.71 + start.x * 0.13 + finish.y * 0.07)
			var gravel := Color(0.35, 0.32, 0.26).lerp(Color(0.48, 0.43, 0.34), 0.5 + noise_value * 0.18)
			_add_surface_strip(shoulders, terrain, c0, c1, side, ROAD_HALF_WIDTH + 0.04, SHOULDER_OUTER, gravel, SURFACE_LIFT - 0.025)

		# Slightly worn, broken edge paint. Small gaps prevent a sterile highway look.
		var edge_period := 10.0
		var edge_dash := 7.2
		var edge_count := int(distance / edge_period) + 1
		for i in range(edge_count):
			var along0 := float(i) * edge_period
			var along1 := minf(along0 + edge_dash, distance)
			if along1 - along0 < 1.0:
				continue
			var c0 := start + direction * along0
			var c1 := start + direction * along1
			var edge_tint := Color(0.67, 0.65, 0.57, 0.72)
			_add_marking_strip(markings, terrain, c0, c1, side, -2.13, 0.035, edge_tint)
			_add_marking_strip(markings, terrain, c0, c1, side, 2.13, 0.035, edge_tint)

		# Broken centre line, with longer gaps than paint dashes.
		var dash_length := 2.8
		var dash_period := 9.0
		var dash_count := int(distance / dash_period) + 1
		for i in range(dash_count):
			var along0 := float(i) * dash_period
			var along1 := minf(along0 + dash_length, distance)
			if along1 - along0 < 0.8:
				continue
			var c0 := start + direction * along0
			var c1 := start + direction * along1
			_add_marking_strip(markings, terrain, c0, c1, side, 0.0, 0.045, Color(0.76, 0.61, 0.29, 0.82))

		# Sparse transverse repair seams break up the perfectly uniform road
		# surface. They are merged into one mesh and sit just above the asphalt.
		var seam_spacing := 34.0
		var seam_count := int(distance / seam_spacing)
		for seam_index in range(1, seam_count + 1):
			var seam_center := start + direction * (float(seam_index) * seam_spacing)
			_add_road_seam(asphalt_seams, terrain, seam_center, direction, side, 2.22, 0.035)

		# Roadside delineators stand beyond the shoulder, not on the asphalt edge.
		var reflector_count := int(distance / REFLECTOR_SPACING)
		for i in range(1, reflector_count + 1):
			var center := start + direction * (float(i) * REFLECTOR_SPACING)
			for road_side in [-1.0, 1.0]:
				var pos2 := center + side * road_side * (SHOULDER_OUTER + 0.30)
				var ground_y := float(terrain.call("height_at", pos2.x, pos2.y))
				var post_position := Vector3(pos2.x, ground_y + 0.38, pos2.y)
				reflector_transforms.append(Transform3D(Basis.IDENTITY, post_position))

	_add_merged_mesh(detail_root, shoulders, "GravelRoadShoulders", Color(0.40, 0.36, 0.29), 0.98, true)
	_add_merged_mesh(detail_root, tire_wear, "SubtleWheelWear", Color.WHITE, 0.99, true)
	_add_merged_mesh(detail_root, markings, "WornRoadMarkings", Color.WHITE, 0.94, true)
	_add_merged_mesh(detail_root, asphalt_seams, "AsphaltRepairSeams", Color(0.25, 0.26, 0.25), 0.98, false)
	_add_reflectors(detail_root, reflector_transforms)
	print("[InfrastructureDetailPass] Enhanced road segments: ", valid_segments, "; delineators: ", reflector_transforms.size())


static func _add_road_seam(surface: SurfaceTool, terrain: Node, center: Vector2, direction: Vector2, side: Vector2, half_width: float, half_depth: float) -> void:
	var p0 := center - direction * half_depth - side * half_width
	var p1 := center + direction * half_depth - side * half_width
	var p2 := center - direction * half_depth + side * half_width
	var p3 := center + direction * half_depth + side * half_width
	var a := _terrain_point(terrain, p0, SURFACE_LIFT + 0.006)
	var b := _terrain_point(terrain, p1, SURFACE_LIFT + 0.006)
	var c := _terrain_point(terrain, p2, SURFACE_LIFT + 0.006)
	var d := _terrain_point(terrain, p3, SURFACE_LIFT + 0.006)
	var seam_tint := Color(0.29, 0.30, 0.29, 0.82)
	_add_triangle(surface, a, b, c, seam_tint)
	_add_triangle(surface, c, b, d, seam_tint)


static func _add_surface_strip(surface: SurfaceTool, terrain: Node, center0: Vector2, center1: Vector2, side: Vector2, inner_offset: float, outer_offset: float, tint: Color, lift: float) -> void:
	for road_side in [-1.0, 1.0]:
		var inner0 := center0 + side * road_side * inner_offset
		var inner1 := center1 + side * road_side * inner_offset
		var outer0 := center0 + side * road_side * outer_offset
		var outer1 := center1 + side * road_side * outer_offset
		var a := _terrain_point(terrain, inner0, lift)
		var b := _terrain_point(terrain, inner1, lift)
		var c := _terrain_point(terrain, outer0, lift)
		var d := _terrain_point(terrain, outer1, lift)
		var outer_tint := tint.darkened(0.12)
		_add_triangle(surface, a, b, c, tint)
		_add_triangle(surface, c, b, d, outer_tint)


static func _add_marking_strip(surface: SurfaceTool, terrain: Node, center0: Vector2, center1: Vector2, side: Vector2, side_offset: float, half_width: float, tint: Color) -> void:
	var p0 := center0 + side * side_offset
	var p1 := center1 + side * side_offset
	var lateral := side * half_width
	var a := _terrain_point(terrain, p0 - lateral, SURFACE_LIFT)
	var b := _terrain_point(terrain, p1 - lateral, SURFACE_LIFT)
	var c := _terrain_point(terrain, p0 + lateral, SURFACE_LIFT)
	var d := _terrain_point(terrain, p1 + lateral, SURFACE_LIFT)
	_add_triangle(surface, a, b, c, tint)
	_add_triangle(surface, c, b, d, tint)


static func _terrain_point(terrain: Node, point: Vector2, lift: float) -> Vector3:
	return Vector3(point.x, float(terrain.call("height_at", point.x, point.y)) + lift, point.y)


static func _add_triangle(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, tint: Color) -> void:
	# Road strips can run in either direction and on either shoulder.
	# Correct the winding per triangle so every generated normal faces upward.
	if (b - a).cross(c - a).y < 0.0:
		var swap_point := b
		b = c
		c = swap_point
	surface.set_color(tint)
	surface.add_vertex(a)
	surface.set_color(tint)
	surface.add_vertex(b)
	surface.set_color(tint)
	surface.add_vertex(c)


static func _add_merged_mesh(parent: Node3D, surface: SurfaceTool, node_name: String, base_color: Color, roughness_value: float, use_vertex_color: bool) -> void:
	surface.generate_normals()
	var mesh := surface.commit()
	if mesh == null or mesh.get_surface_count() == 0:
		return
	var material := StandardMaterial3D.new()
	material.albedo_color = base_color
	material.vertex_color_use_as_albedo = use_vertex_color
	material.roughness = roughness_value
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)


static func _add_reflectors(parent: Node3D, transforms: Array[Transform3D]) -> void:
	if transforms.is_empty():
		return
	var post_mesh := BoxMesh.new()
	post_mesh.size = Vector3(0.11, 0.76, 0.11)
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = post_mesh
	multimesh.instance_count = transforms.size()
	for i in range(transforms.size()):
		multimesh.set_instance_transform(i, transforms[i])
	var instance := MultiMeshInstance3D.new()
	instance.name = "RoadsideReflectorPosts"
	instance.multimesh = multimesh
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.72, 0.69, 0.59)
	material.roughness = 0.38
	material.metallic = 0.04
	material.emission_enabled = true
	material.emission = Color(0.32, 0.29, 0.20)
	material.emission_energy_multiplier = 0.18
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)
