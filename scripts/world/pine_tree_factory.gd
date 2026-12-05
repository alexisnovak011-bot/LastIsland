extends RefCounted
class_name PineTreeFactory
## Procedural low-poly Scots pine (Pinus sylvestris), authored in metres.
## One shared ArrayMesh per chunk + MultiMesh instances keeps Android draw calls low.

const BARK_SHADER := preload("res://shaders/pine_bark.gdshader")
const NEEDLES_SHADER := preload("res://shaders/pine_needles.gdshader")

const TREE_HEIGHT := 16.0
const TRUNK_COLLISION_RADIUS := 0.38
const TRUNK_COLLISION_HEIGHT := 3.2

# Reuse a tiny deterministic mesh pool across chunks. Rebuilding the detailed
# branch/needle geometry for every chunk stalls mobile startup before the camera exists.
static var _mesh_cache: Dictionary = {}

static func build_mesh(seed_value: int = 1, variant: String = "adult") -> ArrayMesh:
	var normalized_variant := "spruce" if variant == "spruce" else ("young" if variant == "young" else "adult")
	var seed_variant := posmod(seed_value, 4)
	var cache_key := normalized_variant + "_" + str(seed_variant)
	if _mesh_cache.has(cache_key):
		return _mesh_cache[cache_key] as ArrayMesh
	var rng := RandomNumberGenerator.new()
	# Four deterministic crown variants per tree form reduce repeated silhouettes;
	# per-instance scale and rotation add another layer of variation.
	rng.seed = 8262026 + seed_variant * 7919 + (1000 if normalized_variant == "young" else 0)
	var height_factor := 0.48 if normalized_variant == "young" else 1.0
	var width_factor := 0.62 if normalized_variant == "young" else (0.82 if normalized_variant == "spruce" else 1.0)
	var crown_factor := 0.72 if normalized_variant == "spruce" else 1.0
	var tree_height := TREE_HEIGHT * height_factor
	var result := ArrayMesh.new()

	var bark := SurfaceTool.new()
	bark.begin(Mesh.PRIMITIVE_TRIANGLES)
	var dark_bark := Color(0.24, 0.16, 0.11)
	var orange_bark := Color(0.48, 0.25, 0.12)
	var trunk_levels := 12
	for i in range(trunk_levels):
		var t0 := float(i) / float(trunk_levels)
		var t1 := float(i + 1) / float(trunk_levels)
		var y0 := t0 * tree_height
		var y1 := t1 * tree_height
		var r0 := lerpf(0.31, 0.055, t0) * width_factor
		var r1 := lerpf(0.31, 0.055, t1) * width_factor
		var c0 := dark_bark.lerp(orange_bark, clampf((t0 - 0.42) * 2.2, 0.0, 1.0))
		var c1 := dark_bark.lerp(orange_bark, clampf((t1 - 0.42) * 2.2, 0.0, 1.0))
		_add_tapered_segment(bark, Vector3(0.0, y0, 0.0), Vector3(0.0, y1, 0.0), r0, r1, 9, c0, c1)

	# Six shallow structural roots flare out from the base; they remain visual
	# geometry only. The dedicated trunk collider is the gameplay collision.
	for root_index in range(6):
		var angle := TAU * float(root_index) / 6.0 + rng.randf_range(-0.12, 0.12)
		var direction := Vector3(cos(angle), 0.0, sin(angle))
		var root_end := direction * rng.randf_range(0.72, 1.02) * width_factor + Vector3(0.0, -0.06, 0.0)
		_add_tapered_segment(bark, Vector3(0.0, 0.22 * height_factor, 0.0), root_end, 0.19 * width_factor, 0.035 * width_factor, 5, dark_bark, dark_bark.darkened(0.12))

	# Dense, irregular branch whorls create a real crown silhouette.
	# The previous version used only a few hair-thin needle rods per branch;
	# from a normal gameplay distance it read as bare sticks. Each bough now
	# carries layered, broad needle sprays with overlapping foliage volume.
	var whorl_heights: Array[float] = [3.8, 5.25, 6.7, 8.15, 9.6, 11.05, 12.5, 13.95]
	var whorl_lengths: Array[float] = [2.55, 2.95, 3.25, 3.35, 3.20, 2.75, 2.05, 1.10]
	var foliage := SurfaceTool.new()
	foliage.begin(Mesh.PRIMITIVE_TRIANGLES)
	var needle_colors: Array[Color] = [
		Color(0.045, 0.145, 0.075),
		Color(0.065, 0.205, 0.105),
		Color(0.085, 0.245, 0.125),
		Color(0.12, 0.285, 0.145),
		Color(0.16, 0.31, 0.16)
	]
	for level in range(whorl_heights.size()):
		var whorl_y: float = float(whorl_heights[level]) * height_factor
		var branch_count := 7 if normalized_variant == "spruce" and level < 4 else (6 if level < 4 else 5)
		for branch_index in range(branch_count):
			var angle := TAU * float(branch_index) / float(branch_count)
			angle += float(level) * 0.57 + rng.randf_range(-0.25, 0.25)
			var radial := Vector3(cos(angle), 0.0, sin(angle))
			var start := Vector3(0.0, whorl_y, 0.0)
			var length: float = whorl_lengths[level] * width_factor * crown_factor * rng.randf_range(0.86, 1.10)
			var rise := (-0.24 if normalized_variant == "spruce" else (-0.08 if level < 2 else 0.18)) * height_factor + rng.randf_range(-0.10, 0.16)
			var finish: Vector3 = radial * length + Vector3(0.0, whorl_y + rise, 0.0)
			var branch_radius := lerpf(0.11, 0.035, float(level) / 7.0) * width_factor
			_add_tapered_segment(bark, start, finish, branch_radius, 0.018 * width_factor, 6, orange_bark, dark_bark.lerp(orange_bark, 0.55))

			var branch_axis: Vector3 = (finish - start).normalized()
			var side: Vector3 = branch_axis.cross(Vector3.UP).normalized()
			if side.length_squared() < 0.01:
				side = Vector3.RIGHT
			var up_axis: Vector3 = side.cross(branch_axis).normalized()

			# Three overlapping foliage pads per bough, each built from a fan
			# of thick tapered sprays rather than isolated needle-like lines.
			for cluster in range(3):
				var along := 0.28 + float(cluster) * 0.25
				var center := start.lerp(finish, along)
				var pad_scale := (1.0 - float(level) * 0.045) * width_factor * crown_factor
				# Compact low-poly needle masses fill the gaps between sprays. These
				# overlapping clumps give the crown a dense, readable silhouette
				# instead of making every bough look like a bare stick.
				var tuft_color: Color = needle_colors[rng.randi_range(0, needle_colors.size() - 1)]
				_add_foliage_tuft(
					foliage,
					center + radial * 0.10 + Vector3(0.0, -0.035, 0.0),
					0.34 * pad_scale,
					0.17 * pad_scale,
					tuft_color
				)
				for spray in range(4):
					var fan_angle := TAU * float(spray) / 4.0 + rng.randf_range(-0.26, 0.26)
					var fan_dir := (radial * 0.55 + side * cos(fan_angle) * 0.72 + up_axis * (0.25 + sin(fan_angle) * 0.62)).normalized()
					var spray_length := rng.randf_range(0.62, 0.92) * pad_scale * (0.88 if normalized_variant == "spruce" else 1.0)
					var spray_tip := center + fan_dir * spray_length
					var color_index := rng.randi_range(0, needle_colors.size() - 1)
					var needle_color: Color = needle_colors[color_index]
					var spray_radius := rng.randf_range(0.18, 0.24) * pad_scale
					_add_tapered_segment(
						foliage,
						center,
						spray_tip,
						spray_radius,
						0.008 * width_factor,
						5,
						needle_color.darkened(0.12),
						needle_color.lightened(0.04)
					)
				# A second, slightly lower fan fills the gaps between boughs.
				var under_dir := (radial * 0.72 - up_axis * 0.48 + side * rng.randf_range(-0.3, 0.3)).normalized()
				var under_tip := center + under_dir * rng.randf_range(0.48, 0.72) * pad_scale
				var under_color: Color = needle_colors[rng.randi_range(0, needle_colors.size() - 1)]
				_add_tapered_segment(foliage, center, under_tip, 0.18 * pad_scale, 0.012 * width_factor, 5, under_color.darkened(0.16), under_color)

			# Fine needle tips remain visible around the outside of each bough.
			for tip_index in range(2):
				var tip_along := 0.76 + float(tip_index) * 0.08
				var tip_center := start.lerp(finish, tip_along)
				var tip_dir := (radial + side * rng.randf_range(-0.55, 0.55) + up_axis * rng.randf_range(-0.2, 0.65)).normalized()
				var tip_color: Color = needle_colors[rng.randi_range(1, needle_colors.size() - 1)]
				_add_tapered_segment(foliage, tip_center, tip_center + tip_dir * rng.randf_range(0.28, 0.46), 0.055 * width_factor, 0.003 * width_factor, 4, tip_color.darkened(0.08), tip_color)

	# A narrow central leader keeps the characteristic pointed young-to-middle-aged top.
	_add_tapered_segment(bark, Vector3(0.0, 13.0 * height_factor, 0.0), Vector3(0.0, tree_height, 0.0), 0.075 * width_factor, 0.012 * width_factor, 6, orange_bark, orange_bark)

	var bark_material := ShaderMaterial.new()
	bark_material.shader = BARK_SHADER
	bark_material.set_shader_parameter("bark_albedo", load("res://assets/textures/pbr/weathered_wood_albedo.png"))
	bark_material.set_shader_parameter("bark_normal", load("res://assets/textures/pbr/weathered_wood_normal.png"))
	bark_material.set_shader_parameter("bark_roughness", load("res://assets/textures/pbr/weathered_wood_roughness.png"))
	bark.set_material(bark_material)
	bark.generate_normals()
	bark.generate_tangents()
	bark.commit(result)
	# Assign explicitly after commit as well; this keeps the shader attached to
	# the generated surface when the ArrayMesh is reused by MultiMesh.
	if result.get_surface_count() > 0:
		result.surface_set_material(0, bark_material)

	var needle_material := ShaderMaterial.new()
	needle_material.shader = NEEDLES_SHADER
	needle_material.set_shader_parameter("foliage_albedo", load("res://assets/textures/pbr/foliage_albedo.png"))
	needle_material.set_shader_parameter("foliage_normal", load("res://assets/textures/pbr/foliage_normal.png"))
	needle_material.set_shader_parameter("foliage_roughness", load("res://assets/textures/pbr/foliage_roughness.png"))
	foliage.set_material(needle_material)
	foliage.generate_normals()
	foliage.generate_tangents()
	foliage.commit(result)
	if result.get_surface_count() > 1:
		result.surface_set_material(1, needle_material)
	_mesh_cache[cache_key] = result
	return result


static func _add_foliage_tuft(surface: SurfaceTool, center: Vector3, half_width: float, half_height: float, color: Color) -> void:
	# Eight triangular faces form a cheap, softly irregular needle cluster.
	var top := center + Vector3(0.0, half_height, 0.0)
	var bottom := center - Vector3(0.0, half_height * 0.82, 0.0)
	var ring: Array[Vector3] = [
		center + Vector3(half_width, 0.0, 0.0),
		center + Vector3(0.0, half_height * 0.10, half_width * 0.82),
		center + Vector3(-half_width * 0.92, 0.0, 0.0),
		center + Vector3(0.0, -half_height * 0.08, -half_width * 0.88)
	]
	for i in range(4):
		var next := (i + 1) % 4
		var shade := 0.88 + float(i) * 0.055
		surface.set_color(color.darkened(1.0 - shade))
		surface.add_vertex(top)
		surface.add_vertex(ring[i])
		surface.add_vertex(ring[next])
		surface.set_color(color.darkened(0.12))
		surface.add_vertex(bottom)
		surface.add_vertex(ring[next])
		surface.add_vertex(ring[i])


static func make_trunk_collision(variant: String = "adult") -> Shape3D:
	var factor := 0.48 if variant == "young" else 1.0
	var shape := CylinderShape3D.new()
	shape.radius = TRUNK_COLLISION_RADIUS * factor
	shape.height = TRUNK_COLLISION_HEIGHT * factor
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
		var u0 := float(side_index) / float(sides)
		var u1 := float(side_index + 1) / float(sides)
		surface.set_color(start_color)
		surface.set_uv(Vector2(u0, 0.0))
		surface.add_vertex(p00)
		surface.set_color(end_color)
		surface.set_uv(Vector2(u0, 1.0))
		surface.add_vertex(p10)
		surface.set_color(end_color)
		surface.set_uv(Vector2(u1, 1.0))
		surface.add_vertex(p11)
		surface.set_color(start_color)
		surface.set_uv(Vector2(u0, 0.0))
		surface.add_vertex(p00)
		surface.set_color(end_color)
		surface.set_uv(Vector2(u1, 1.0))
		surface.add_vertex(p11)
		surface.set_color(start_color)
		surface.set_uv(Vector2(u1, 0.0))
		surface.add_vertex(p01)
