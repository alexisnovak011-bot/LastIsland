extends RefCounted
class_name DeciduousTreeFactory

const FOLIAGE_SHADER := preload("res://shaders/deciduous_foliage.gdshader")
## Procedural birch and oak meshes built in metres for chunk-level MultiMesh instancing.

static func build_mesh(seed_value: int, kind: String, season: String = "summer") -> ArrayMesh:
    var rng := RandomNumberGenerator.new()
    rng.seed = seed_value
    var result := ArrayMesh.new()
    var trunk := SurfaceTool.new()
    trunk.begin(Mesh.PRIMITIVE_TRIANGLES)
    var foliage := SurfaceTool.new()
    foliage.begin(Mesh.PRIMITIVE_TRIANGLES)
    var height := 12.0 if kind == "birch" else 13.0
    var bark_dark := Color(0.055, 0.052, 0.045) if kind == "birch" else Color(0.20, 0.13, 0.085)
    var bark_light := Color(0.79, 0.77, 0.68) if kind == "birch" else Color(0.39, 0.25, 0.14)
    _add_tapered_segment(trunk, Vector3.ZERO, Vector3(0.0, height, 0.0), 0.34 if kind == "oak" else 0.22, 0.075, 9, bark_dark, bark_light)
    if kind == "birch":
        for band in range(16):
            var y := 0.75 + float(band) * 0.62 + rng.randf_range(-0.16, 0.16)
            var angle := rng.randf_range(0.0, TAU)
            var band_radius := lerpf(0.19, 0.075, y / height)
            var center := Vector3(cos(angle) * band_radius, y, sin(angle) * band_radius)
            var finish := center + Vector3(rng.randf_range(-0.045, 0.045), rng.randf_range(0.10, 0.30), rng.randf_range(-0.045, 0.045))
            _add_tapered_segment(trunk, center, finish, rng.randf_range(0.025, 0.048), 0.012, 5, bark_dark, bark_dark)
    # Buttress roots break the straight pole-like silhouette and anchor the tree.
    for root_index in range(6):
        var root_angle := TAU * float(root_index) / 6.0 + rng.randf_range(-0.18, 0.18)
        var root_direction := Vector3(cos(root_angle), 0.0, sin(root_angle))
        var root_length := rng.randf_range(0.55, 0.95) if kind == "oak" else rng.randf_range(0.34, 0.62)
        var root_tip := root_direction * root_length + Vector3(0.0, -0.035, 0.0)
        var root_radius := 0.17 if kind == "oak" else 0.105
        _add_tapered_segment(trunk, Vector3(0.0, 0.20, 0.0), root_tip, root_radius, 0.018, 5, bark_dark, bark_light.darkened(0.12))
    # Primary boughs and secondary branches create a connected woody structure.
    var primary_count := 9 if kind == "birch" else 11
    for branch in range(primary_count):
        var angle := TAU * float(branch) / float(primary_count) + rng.randf_range(-0.28, 0.28)
        var start_y := rng.randf_range(5.8, 9.3) if kind == "birch" else rng.randf_range(4.0, 8.6)
        var start := Vector3(rng.randf_range(-0.10, 0.10), start_y, rng.randf_range(-0.10, 0.10))
        var branch_length := rng.randf_range(1.8, 3.0) if kind == "birch" else rng.randf_range(2.3, 4.0)
        var branch_rise := rng.randf_range(1.2, 2.8) if kind == "birch" else rng.randf_range(0.35, 1.8)
        var finish := start + Vector3(cos(angle) * branch_length, branch_rise, sin(angle) * branch_length)
        var branch_radius := 0.085 if kind == "birch" else 0.16
        _add_tapered_segment(trunk, start, finish, branch_radius, 0.018, 6, bark_light, bark_dark.lerp(bark_light, 0.42))
        for twig in range(3):
            var twig_t := 0.38 + float(twig) * 0.20
            var twig_start := start.lerp(finish, twig_t)
            var twig_angle := angle + rng.randf_range(-0.78, 0.78)
            var twig_length := rng.randf_range(0.65, 1.25) if kind == "birch" else rng.randf_range(0.85, 1.55)
            var twig_finish := twig_start + Vector3(cos(twig_angle) * twig_length, rng.randf_range(0.35, 1.05), sin(twig_angle) * twig_length)
            _add_tapered_segment(trunk, twig_start, twig_finish, branch_radius * 0.40, 0.006, 5, bark_light, bark_dark)
    var leaf_color := Color(0.16, 0.34, 0.12)
    match season:
        "spring": leaf_color = Color(0.38, 0.56, 0.22)
        "summer": leaf_color = Color(0.16, 0.36, 0.13)
        "autumn": leaf_color = Color(0.62, 0.38, 0.12) if kind == "oak" else Color(0.76, 0.66, 0.28)
        "winter": leaf_color = Color(0.34, 0.31, 0.22)
    var lobe_count := 14 if kind == "birch" else 16
    if season != "winter":
        for lobe in range(lobe_count):
            var angle := TAU * float(lobe) / float(lobe_count)
            var spread := rng.randf_range(1.0, 1.8) if kind == "birch" else rng.randf_range(1.4, 2.4)
            var center := Vector3(cos(angle) * spread, rng.randf_range(8.2, 10.5), sin(angle) * spread)
            var radius := Vector3(rng.randf_range(0.75, 1.15), rng.randf_range(1.1, 1.65), rng.randf_range(0.75, 1.15)) if kind == "birch" else Vector3(rng.randf_range(1.35, 1.9), rng.randf_range(1.0, 1.55), rng.randf_range(1.3, 1.85))
            _add_ellipsoid(foliage, center, radius, leaf_color.lightened(rng.randf_range(-0.08, 0.10)))
            # Smaller overlapping leaf masses break the smooth ball silhouette into
            # irregular foliage clusters that catch light from several directions.
            var detail_count := 4 if kind == "birch" else 5
            for detail in range(detail_count):
                var detail_angle := angle + TAU * float(detail) / float(detail_count) + rng.randf_range(-0.24, 0.24)
                var detail_center := center + Vector3(cos(detail_angle) * radius.x * 0.48, rng.randf_range(-0.38, 0.38), sin(detail_angle) * radius.z * 0.48)
                var detail_radius := Vector3(radius.x * 0.48, radius.y * 0.42, radius.z * 0.48)
                _add_ellipsoid(foliage, detail_center, detail_radius, leaf_color.lightened(rng.randf_range(-0.12, 0.14)))
        _add_ellipsoid(foliage, Vector3(0.0, 10.6 if kind == "birch" else 10.1, 0.0), Vector3(1.0, 1.6, 1.0) if kind == "birch" else Vector3(1.8, 1.65, 1.8), leaf_color)

    else:
        # Winter deciduous trees keep their branching silhouette but lose the leaf canopy.
        for branch in range(14):
            var angle := TAU * float(branch) / 14.0 + rng.randf_range(-0.18, 0.18)
            var direction := Vector3(cos(angle), 0.0, sin(angle))
            var branch_height := rng.randf_range(5.2, 8.4)
            var branch_length := rng.randf_range(1.7, 2.8) if kind == "birch" else rng.randf_range(2.0, 3.2)
            var branch_tip := Vector3(direction.x * branch_length, branch_height + rng.randf_range(1.0, 2.4), direction.z * branch_length)
            for twig in range(3):
                var twig_start := Vector3.ZERO.lerp(branch_tip, 0.48 + float(twig) * 0.16)
                var twig_direction := Vector3(cos(angle + rng.randf_range(-0.72, 0.72)), rng.randf_range(0.35, 0.85), sin(angle + rng.randf_range(-0.72, 0.72))).normalized()
                var twig_finish := twig_start + twig_direction * rng.randf_range(0.55, 1.05)
                _add_tapered_segment(trunk, twig_start, twig_finish, 0.032, 0.006, 4, bark_light, bark_dark)
    trunk.generate_normals()
    foliage.generate_normals()
    var bark_material := StandardMaterial3D.new()
    bark_material.vertex_color_use_as_albedo = true
    bark_material.roughness = 0.96
    # Keep species-specific vertex bark colors while adding fine PBR surface relief.
    bark_material.normal_enabled = true
    bark_material.normal_texture = load("res://assets/textures/pbr/weathered_wood_normal.png") as Texture2D
    bark_material.normal_scale = 0.24
    bark_material.roughness_texture = load("res://assets/textures/pbr/weathered_wood_roughness.png") as Texture2D
    bark_material.uv1_scale = Vector3(1.0, 2.8, 1.0)
    var leaf_material := ShaderMaterial.new()
    leaf_material.shader = FOLIAGE_SHADER
    trunk.set_material(bark_material)
    foliage.set_material(leaf_material)
    trunk.commit(result)
    if season != "winter":
        foliage.commit(result)
    if result.get_surface_count() > 0:
        result.surface_set_material(0, bark_material)
    if result.get_surface_count() > 1:
        result.surface_set_material(1, leaf_material)
    return result

static func make_trunk_collision(kind: String) -> Shape3D:
    var shape := CylinderShape3D.new()
    shape.radius = 0.30 if kind == "oak" else 0.20
    shape.height = 3.0
    return shape

static func _add_ellipsoid(surface: SurfaceTool, center: Vector3, radii: Vector3, color: Color) -> void:
    var rings := 7
    var segments := 10
    for ring in range(rings):
        var lat0 := -PI * 0.5 + PI * float(ring) / float(rings)
        var lat1 := -PI * 0.5 + PI * float(ring + 1) / float(rings)
        for segment in range(segments):
            var lon0 := TAU * float(segment) / float(segments)
            var lon1 := TAU * float(segment + 1) / float(segments)
            var p00 := _ellipsoid_point(center, radii, lat0, lon0)
            var p01 := _ellipsoid_point(center, radii, lat0, lon1)
            var p10 := _ellipsoid_point(center, radii, lat1, lon0)
            var p11 := _ellipsoid_point(center, radii, lat1, lon1)
            surface.set_color(color)
            surface.add_vertex(p00)
            surface.set_color(color)
            surface.add_vertex(p10)
            surface.set_color(color)
            surface.add_vertex(p11)
            surface.set_color(color)
            surface.add_vertex(p00)
            surface.set_color(color)
            surface.add_vertex(p11)
            surface.set_color(color)
            surface.add_vertex(p01)

static func _ellipsoid_point(center: Vector3, radii: Vector3, latitude: float, longitude: float) -> Vector3:
    var horizontal := cos(latitude)
    # Slight multi-frequency deformation prevents the canopy from reading as perfect spheres.
    var irregularity := 1.0 + 0.055 * sin(longitude * 3.0 + latitude * 4.0) + 0.035 * cos(longitude * 5.0 - latitude * 3.0)
    return center + Vector3(cos(longitude) * horizontal * radii.x, sin(latitude) * radii.y, sin(longitude) * horizontal * radii.z) * irregularity

static func _add_tapered_segment(surface: SurfaceTool, start: Vector3, finish: Vector3, start_radius: float, end_radius: float, sides: int, start_color: Color, end_color: Color) -> void:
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
