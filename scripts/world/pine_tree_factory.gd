extends RefCounted
class_name PineTreeFactory
## Procedural low-poly Scots pine (Pinus sylvestris), authored in metres.
## One shared ArrayMesh per chunk + MultiMesh instances keeps Android draw calls low.

const BARK_SHADER := preload("res://shaders/pine_bark.gdshader")
const NEEDLES_SHADER := preload("res://shaders/pine_needles.gdshader")

const TREE_HEIGHT := 16.0
const TRUNK_COLLISION_RADIUS := 0.38
const TRUNK_COLLISION_HEIGHT := 3.2

static func build_mesh(seed_value: int = 1) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var result := ArrayMesh.new()

	var bark := SurfaceTool.new()
	bark.begin(Mesh.PRIMITIVE_TRIANGLES)
	var dark_bark := Color(0.24, 0.16, 0.11)
	var orange_bark := Color(0.48, 0.25, 0.12)
	var trunk_levels := 12
	for i in range(trunk_levels):
		var t0 := float(i) / float(trunk_levels)
		var t1 := float(i + 1) / float(trunk_levels)
		var y0 := t0 * TREE_HEIGHT
		var y1 := t1 * TREE_HEIGHT
		var r0 := lerpf(0.31, 0.055, t0)
		var r1 := lerpf(0.31, 0.055, t1)
		var c0 := dark_bark.lerp(orange_bark, clampf((t0 - 0.42) * 2.2, 0.0, 1.0))
		var c1 := dark_bark.lerp(orange_bark, clampf((t1 - 0.42) * 2.2, 0.0, 1.0))
		_add_tapered_segment(bark, Vector3(0.0, y0, 0.0), Vector3(0.0, y1, 0.0), r0, r1, 9, c0, c1)

	# Six shallow structural roots flare out from the base; they remain visual
	# geometry only. The dedicated trunk collider is the gameplay collision.
	for root_index in range(6):
		var angle := TAU * float(root_index) / 6.0 + rng.randf_range(-0.12, 0.12)
		var direction := Vector3(cos(angle), 0.0, sin(angle))
		var root_end := direction * rng.randf_range(0.72, 1.02) + Vector3(0.0, -0.06, 0.0)
		_add_tapered_segment(bark, Vector3(0.0, 0.22, 0.0), root_end, 0.19, 0.035, 5, dark_bark, dark_bark.darkened(0.12))

	# Branch whorls are irregular, not perfect stacked cones. The lower trunk
	# stays visible; the mature crown is broad and softly rounded.
	var whorl_heights := [5.2, 7.0, 8.8, 10.55, 12.2, 13.65]
	var whorl_lengths := [3.05, 3.35, 3.05, 2.65, 2.05, 1.35]
	var foliage := SurfaceTool.new()
	foliage.begin(Mesh.PRIMITIVE_TRIANGLES)
	var needle_colors := [
		Color(0.075, 0.205, 0.115),
		Color(0.105, 0.265, 0.145),
		Color(0.15, 0.31, 0.17),
		Color(0.19, 0.34, 0.19)
	]
	for level in range(whorl_heights.size()):
		var branch_count := 5 if level < 5 else 4
		for branch_index in range(branch_count):
			var angle := TAU * float(branch_index) / float(branch_count)
			angle += float(level) * 0.71 + rng.randf_range(-0.22, 0.22)
			var radial := Vector3(cos(angle), 0.0, sin(angle))
			var start := Vector3(0.0, whorl_heights[level], 0.0)
			var length: float = whorl_lengths[level] * rng.randf_range(0.82, 1.12)
			var rise := 0.35 if level < 2 else 0.12
			var finish: Vector3 = radial * length + Vector3(0.0, whorl_heights[level] + rise, 0.0)
			var branch_radius := lerpf(0.105, 0.045, float(level) / 6.0)
			_add_tapered_segment(bark, start, finish, branch_radius, 0.025, 5, orange_bark, dark_bark.lerp(orange_bark, 0.55))

			var branch_axis: Vector3 = (finish - start).normalized()
			var side: Vector3 = branch_axis.cross(Vector3.UP).normalized()
			if side.length_squared() < 0.01:
				side = Vector3.RIGHT
			var up_axis: Vector3 = side.cross(branch_axis).normalized()
			for cluster in range(3):
				var along := 0.42 + float(cluster) * 0.25
				var center := start.lerp(finish, along)
				for needle in range(3):
					var spread := float(needle) * TAU / 3.0 + rng.randf_range(-0.45, 0.45)
					var outward: Vector3 = (radial * 0.7 + side * cos(spread) * 0.45 + up_axis * (0.32 + sin(spread) * 0.25)).normalized()
					var needle_length := rng.randf_range(0.34, 0.58) * (1.0 - float(level) * 0.045)
					var needle_tip: Vector3 = center + outward * needle_length
					var color_index := rng.randi_range(0, needle_colors.size() - 1)
					var needle_color: Color = needle_colors[color_index]
					_add_tapered_segment(foliage, center, needle_tip, 0.036, 0.004, 3, needle_color.darkened(0.08), needle_color)

	# A narrow central leader keeps the characteristic pointed young-to-middle-aged top.
	_add_tapered_segment(bark, Vector3(0.0, 13.0, 0.0), Vector3(0.0, TREE_HEIGHT, 0.0), 0.075, 0.012, 6, orange_bark, orange_bark)

	var bark_material := ShaderMaterial.new()
	bark_material.shader = BARK_SHADER
	bark.set_material(bark_material)
	bark.generate_normals()
	bark.commit(result)
	# Assign explicitly after commit as well; this keeps the shader attached to
	# the generated surface when the ArrayMesh is reused by MultiMesh.
	if result.get_surface_count() > 0:
		result.surface_set_material(0, bark_material)

	var needle_material := ShaderMaterial.new()
	needle_material.shader = NEEDLES_SHADER
	foliage.set_material(needle_material)
	foliage.generate_normals()
	foliage.commit(result)
	if result.get_surface_count() > 1:
		result.surface_set_material(1, needle_material)
	return result


static func make_trunk_collision() -> Shape3D:
	var shape := CylinderShape3D.new()
	shape.radius = TRUNK_COLLISION_RADIUS
	shape.height = TRUNK_COLLISION_HEIGHT
	return shape


static func _add_tapered_segment(
	surface: SurfaceTool,
	start: Vector3,
	finish: Vector3,
	start_radius: float,
	end_radius: float,
	sides: int,
	start_color: Color,
	end_color: Color
) -> void:
	var axis := finish - start
	if axis.length_squared() < 0.00001:
		return
	var direction := axis.normalized()
	var tangent := direction.cross(Vector3.UP)
	if tangent.length_squared() < 0.0001:
		tangent = direction.cross(Vector3.RIGHT)
	tangent = tangent.normalized()
	var bitangent := direction.cross(tangent).normalized()
	for side_index in range(sides):
		var a0 := TAU * float(side_index) / float(sides)
		var a1 := TAU * float(side_index + 1) / float(sides)
		var radial0 := tangent * cos(a0) + bitangent * sin(a0)
		var radial1 := tangent * cos(a1) + bitangent * sin(a1)
		var p00 := start + radial0 * start_radius
		var p01 := start + radial1 * start_radius
		var p10 := finish + radial0 * end_radius
		var p11 := finish + radial1 * end_radius
		surface.set_color(start_color)
		surface.add_vertex(p00)
		surface.set_color(end_color)
		surface.add_vertex(p10)
		surface.set_color(end_color)
		surface.add_vertex(p11)
		surface.set_color(start_color)
		surface.add_vertex(p00)
		surface.set_color(end_color)
		surface.add_vertex(p11)
		surface.set_color(start_color)
		surface.add_vertex(p01)
