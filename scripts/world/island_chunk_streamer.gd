extends Node3D
class_name IslandChunkStreamer

const BiomeCatalogScript = preload("res://scripts/world/biome_catalog.gd")
const CHUNK_SIZE := 64.0
const GRID_CELLS := 16
var view_radius := 2
const ISLAND_RADIUS := 980.0
var target: Node3D
var chunks: Dictionary = {}
var update_clock := 0.0
var last_center := Vector2i(999999, 999999)
var seed_value: int = 8262026
var season_id: String = "spring"

func preload_area_at(world_position: Vector3) -> void:
    # Build nearby terrain meshes and StaticBody3D collision before the player is spawned.
    var center := Vector2i(floori(world_position.x / CHUNK_SIZE), floori(world_position.z / CHUNK_SIZE))
    for z in range(center.y - view_radius, center.y + view_radius + 1):
        for x in range(center.x - view_radius, center.x + view_radius + 1):
            var key := Vector2i(x, z)
            var world_center := Vector2((float(x) + 0.5) * CHUNK_SIZE, (float(z) + 0.5) * CHUNK_SIZE)
            if world_center.length() > ISLAND_RADIUS + 70.0:
                continue
            if not chunks.has(key):
                chunks[key] = _create_chunk(key)
    last_center = center

func configure(follow_target: Node3D, world_seed: int) -> void:
    target = follow_target
    seed_value = world_seed
    _refresh_chunks(true)

func _process(delta: float) -> void:
    update_clock += delta
    if update_clock >= 0.5 and is_instance_valid(target):
        update_clock = 0.0
        var center := Vector2i(floori(target.global_position.x / CHUNK_SIZE), floori(target.global_position.z / CHUNK_SIZE))
        if center != last_center:
            _refresh_chunks(false)

func _refresh_chunks(force: bool) -> void:
    if not is_instance_valid(target):
        return
    var center := Vector2i(floori(target.global_position.x / CHUNK_SIZE), floori(target.global_position.z / CHUNK_SIZE))
    last_center = center
    var wanted: Dictionary = {}
    for z in range(center.y - view_radius, center.y + view_radius + 1):
        for x in range(center.x - view_radius, center.x + view_radius + 1):
            var key := Vector2i(x, z)
            var world_center := Vector2((float(x) + 0.5) * CHUNK_SIZE, (float(z) + 0.5) * CHUNK_SIZE)
            if world_center.length() > ISLAND_RADIUS + 70.0:
                continue
            wanted[key] = true
            if not chunks.has(key):
                chunks[key] = _create_chunk(key)
    for key in chunks.keys():
        if not wanted.has(key):
            var node: Node3D = chunks[key]
            if is_instance_valid(node):
                node.queue_free()
            chunks.erase(key)

func set_quality_tier(tier: int) -> void:
    var next_radius := 1 if tier <= 0 else (3 if tier >= 2 else 2)
    if next_radius == view_radius:
        return
    view_radius = next_radius
    for key in chunks.keys():
        var node: Node3D = chunks[key]
        if is_instance_valid(node):
            node.queue_free()
    chunks.clear()
    _refresh_chunks(true)

func set_season(value: String) -> void:
    if value == season_id:
        return
    season_id = value
    for key in chunks.keys():
        var node: Node3D = chunks[key]
        if is_instance_valid(node):
            node.queue_free()
    chunks.clear()
    _refresh_chunks(true)

func _coastline_radius(angle: float) -> float:
    # Irregular island outline: broad peninsulas, recessed bays and coves.
    var radius: float = 855.0
    radius += 48.0 * sin(2.0 * angle + 0.55)
    radius += 32.0 * sin(3.0 * angle - 1.05)
    radius += 18.0 * cos(5.0 * angle + 0.35)
    var west_angle: float = absf(wrapf(angle - PI, -PI, PI))
    var south_angle: float = absf(wrapf(angle - PI * 0.5, -PI, PI))
    var north_angle: float = absf(wrapf(angle + PI * 0.5, -PI, PI))
    var east_angle: float = absf(wrapf(angle, -PI, PI))
    radius += 76.0 * exp(-pow(west_angle / 0.34, 2.0))
    radius += 55.0 * exp(-pow(south_angle / 0.30, 2.0))
    radius -= 66.0 * exp(-pow(north_angle / 0.32, 2.0))
    radius -= 32.0 * exp(-pow(east_angle / 0.28, 2.0))
    return clampf(radius, 735.0, 1000.0)


func height_at(x: float, z: float) -> float:
    var distance: float = Vector2(x, z).length()
    var angle: float = atan2(z, x)
    var coast_radius: float = _coastline_radius(angle)
    var rolling: float = sin(x * 0.0065 + z * 0.0042) * 5.2
    rolling += cos(z * 0.0085 - x * 0.0038) * 3.6
    rolling += sin(x * 0.017 + z * 0.013) * 1.35
    rolling += cos(z * 0.026 - x * 0.019) * 0.65

    # Broken north-central mountain chain with distinct peaks and valleys.
    var mountain_axis_x: float = -82.0 + 0.22 * (z + 390.0)
    var mountain_cross: float = (x - mountain_axis_x) / 94.0
    var mountain_length: float = (z + 390.0) / 300.0
    var mountain_spine: float = 67.0 * exp(-pow(mountain_cross, 2.0)) * exp(-pow(mountain_length, 4.0))
    var peak_northwest: float = 48.0 * exp(-pow((x + 175.0) / 72.0, 2.0) - pow((z + 525.0) / 66.0, 2.0))
    var peak_north: float = 42.0 * exp(-pow((x + 62.0) / 62.0, 2.0) - pow((z + 355.0) / 60.0, 2.0))
    var peak_northeast: float = 39.0 * exp(-pow((x - 55.0) / 68.0, 2.0) - pow((z + 205.0) / 75.0, 2.0))
    var peak_west: float = 24.0 * exp(-pow((x + 340.0) / 122.0, 2.0) - pow((z + 235.0) / 134.0, 2.0))
    var main_pass: float = 24.0 * exp(-pow((x - 105.0) / 105.0, 2.0) - pow((z + 405.0) / 185.0, 2.0))
    var west_valley: float = 13.0 * exp(-pow((x + 250.0) / 115.0, 2.0) - pow((z + 90.0) / 210.0, 2.0))
    var south_valley: float = 8.0 * exp(-pow((x + 35.0) / 180.0, 2.0) - pow((z - 390.0) / 150.0, 2.0))
    var detail: float = sin(x * 0.039 + cos(z * 0.027) * 1.3) * 0.85
    detail += cos(z * 0.051 - x * 0.032) * 0.55
    var inland_height: float = maxf(3.2, 8.5 + rolling + mountain_spine + peak_northwest + peak_north + peak_northeast + peak_west - main_pass - west_valley - south_valley + detail)

    # Smooth beach shelves follow the irregular coastline.
    var coast_t: float = clampf((distance - (coast_radius - 48.0)) / 88.0, 0.0, 1.0)
    coast_t = coast_t * coast_t * (3.0 - 2.0 * coast_t)
    var mainland_height: float = lerpf(inland_height, -1.5, coast_t)

    # Three small rocky islands off the northern coast.
    var island_west: float = -1.5 + 25.0 * exp(-pow((x + 205.0) / 34.0, 2.0) - pow((z + 965.0) / 24.0, 2.0))
    var island_center: float = -1.5 + 30.0 * exp(-pow((x + 25.0) / 42.0, 2.0) - pow((z + 1015.0) / 30.0, 2.0))
    var island_east: float = -1.5 + 23.0 * exp(-pow((x - 170.0) / 32.0, 2.0) - pow((z + 955.0) / 26.0, 2.0))
    return maxf(mainland_height, maxf(island_west, maxf(island_center, island_east)))


func _create_chunk(key: Vector2i) -> Node3D:
    var root := Node3D.new()
    root.name = "Chunk_%d_%d" % [key.x, key.y]
    root.position = Vector3(float(key.x) * CHUNK_SIZE, 0.0, float(key.y) * CHUNK_SIZE)
    add_child(root)
    var surface := SurfaceTool.new()
    surface.begin(Mesh.PRIMITIVE_TRIANGLES)
    surface.set_smooth_group(1)
    for z in range(GRID_CELLS):
        for x in range(GRID_CELLS):
            var x0 := float(x) / GRID_CELLS * CHUNK_SIZE
            var x1 := float(x + 1) / GRID_CELLS * CHUNK_SIZE
            var z0 := float(z) / GRID_CELLS * CHUNK_SIZE
            var z1 := float(z + 1) / GRID_CELLS * CHUNK_SIZE
            var a := Vector3(x0, height_at(root.position.x + x0, root.position.z + z0), z0)
            var b := Vector3(x0, height_at(root.position.x + x0, root.position.z + z1), z1)
            var c := Vector3(x1, height_at(root.position.x + x1, root.position.z + z0), z0)
            var d := Vector3(x1, height_at(root.position.x + x1, root.position.z + z1), z1)
            _vertex(surface, a, root.position)
            _vertex(surface, b, root.position)
            _vertex(surface, c, root.position)
            _vertex(surface, c, root.position)
            _vertex(surface, b, root.position)
            _vertex(surface, d, root.position)
    surface.generate_normals()
    surface.generate_tangents()
    var mesh := surface.commit()
    var terrain_shader := load("res://assets/shaders/island_terrain.gdshader") as Shader
    if terrain_shader != null:
        var terrain_material := ShaderMaterial.new()
        terrain_material.shader = terrain_shader
        terrain_material.set_shader_parameter("ground_albedo", load("res://assets/textures/pbr/forest_soil_albedo.png"))
        terrain_material.set_shader_parameter("ground_normal", load("res://assets/textures/pbr/forest_soil_normal.png"))
        terrain_material.set_shader_parameter("ground_roughness", load("res://assets/textures/pbr/forest_soil_roughness.png"))
        terrain_material.set_shader_parameter("sand_albedo", load("res://assets/textures/pbr/sand_albedo.png"))
        terrain_material.set_shader_parameter("sand_normal", load("res://assets/textures/pbr/sand_normal.png"))
        terrain_material.set_shader_parameter("sand_roughness", load("res://assets/textures/pbr/sand_roughness.png"))
        terrain_material.set_shader_parameter("texture_tiling", 15.0)
        terrain_material.set_shader_parameter("normal_strength", 0.58)
        mesh.surface_set_material(0, terrain_material)
    else:
        var fallback_material := StandardMaterial3D.new()
        fallback_material.vertex_color_use_as_albedo = true
        fallback_material.roughness = 1.0
        mesh.surface_set_material(0, fallback_material)
    var body := StaticBody3D.new()
    body.name = "GroundCollision"
    var instance := MeshInstance3D.new()
    instance.mesh = mesh
    body.add_child(instance)
    var collision := CollisionShape3D.new()
    collision.shape = mesh.create_trimesh_shape()
    body.add_child(collision)
    root.add_child(body)
    _populate_chunk(root, key)
    return root

func _vertex(surface: SurfaceTool, p: Vector3, chunk_origin: Vector3) -> void:
    var world_x := p.x + chunk_origin.x
    var world_z := p.z + chunk_origin.z
    var distance := Vector2(world_x, world_z).length()
    var biome := BiomeCatalogScript.biome_at(world_x, world_z, p.y, distance)
    var color: Color = BiomeCatalogScript.BIOMES[biome]["color"]
    var beach_mask := 1.0 if biome == "coast" else 0.0
    surface.set_color(Color(color.r, color.g, color.b, beach_mask))
    surface.set_uv(Vector2(world_x / CHUNK_SIZE, world_z / CHUNK_SIZE))
    surface.add_vertex(p)

func _populate_chunk(root: Node3D, key: Vector2i) -> void:
    var rng := RandomNumberGenerator.new()
    rng.seed = int(seed_value) ^ (key.x * 73856093) ^ (key.y * 19349663)
    var trunk_mesh := CylinderMesh.new()
    trunk_mesh.top_radius = 0.12
    trunk_mesh.bottom_radius = 0.22
    trunk_mesh.height = 2.5
    var trunk_material := StandardMaterial3D.new()
    trunk_material.albedo_color = Color(0.27, 0.17, 0.10)
    trunk_material.roughness = 1.0
    trunk_mesh.material = trunk_material
    var crown_mesh := SphereMesh.new()
    crown_mesh.radius = 1.25
    crown_mesh.height = 2.6
    var crown_material := StandardMaterial3D.new()
    match season_id:
        "summer": crown_material.albedo_color = Color(0.12, 0.34, 0.12)
        "autumn": crown_material.albedo_color = Color(0.48, 0.25, 0.10)
        "winter": crown_material.albedo_color = Color(0.48, 0.52, 0.48)
        _: crown_material.albedo_color = Color(0.14, 0.30, 0.13)
    crown_material.roughness = 1.0
    crown_mesh.material = crown_material
    var trunks := MultiMesh.new()
    trunks.transform_format = MultiMesh.TRANSFORM_3D
    trunks.mesh = trunk_mesh
    var crowns := MultiMesh.new()
    crowns.transform_format = MultiMesh.TRANSFORM_3D
    crowns.mesh = crown_mesh
    var tree_positions: Array[Vector3] = []
    for i in range(7):
        var lx := rng.randf_range(4.0, CHUNK_SIZE - 4.0)
        var lz := rng.randf_range(4.0, CHUNK_SIZE - 4.0)
        var wx := root.position.x + lx
        var wz := root.position.z + lz
        var h := height_at(wx, wz)
        var biome := BiomeCatalogScript.biome_at(wx, wz, h, Vector2(wx, wz).length())
        var allowed := biome == "forest" or (biome == "swamp" and i < 3) or (biome == "meadow" and i < 2)
        if allowed:
            tree_positions.append(Vector3(lx, h, lz))
    trunks.instance_count = tree_positions.size()
    crowns.instance_count = tree_positions.size()
    for i in range(tree_positions.size()):
        var pos: Vector3 = tree_positions[i]
        var scale := rng.randf_range(0.78, 1.28)
        var basis := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(scale, scale, scale))
        trunks.set_instance_transform(i, Transform3D(basis, pos + Vector3(0, 1.2 * scale, 0)))
        crowns.set_instance_transform(i, Transform3D(basis, pos + Vector3(0, 3.0 * scale, 0)))
    if tree_positions.size() > 0:
        var trunk_instance := MultiMeshInstance3D.new()
        trunk_instance.multimesh = trunks
        trunk_instance.visibility_range_end = 420.0
        root.add_child(trunk_instance)
        var crown_instance := MultiMeshInstance3D.new()
        crown_instance.multimesh = crowns
        crown_instance.visibility_range_end = 420.0
        root.add_child(crown_instance)
    var grass_mesh := CylinderMesh.new()
    grass_mesh.top_radius = 0.012
    grass_mesh.bottom_radius = 0.07
    grass_mesh.height = 0.32
    var grass_material := StandardMaterial3D.new()
    match season_id:
        "summer": grass_material.albedo_color = Color(0.34, 0.48, 0.16)
        "autumn": grass_material.albedo_color = Color(0.48, 0.38, 0.17)
        "winter": grass_material.albedo_color = Color(0.48, 0.50, 0.43)
        _: grass_material.albedo_color = Color(0.28, 0.40, 0.17)
    grass_material.roughness = 1.0
    grass_mesh.material = grass_material
    var grass := MultiMesh.new()
    grass.transform_format = MultiMesh.TRANSFORM_3D
    grass.mesh = grass_mesh
    grass.instance_count = 28
    for i in range(grass.instance_count):
        var gx := rng.randf_range(1.0, CHUNK_SIZE - 1.0)
        var gz := rng.randf_range(1.0, CHUNK_SIZE - 1.0)
        var wx := root.position.x + gx
        var wz := root.position.z + gz
        var gh := height_at(wx, wz)
        var gscale := rng.randf_range(0.6, 1.4)
        var gbasis := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(gscale, gscale, gscale))
        grass.set_instance_transform(i, Transform3D(gbasis, Vector3(gx, gh + 0.16 * gscale, gz)))
    var grass_instance := MultiMeshInstance3D.new()
    grass_instance.multimesh = grass
    grass_instance.visibility_range_end = 110.0
    root.add_child(grass_instance)
