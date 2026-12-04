extends Node3D
class_name IslandChunkStreamer

const BiomeCatalogScript = preload("res://scripts/world/biome_catalog.gd")
const CHUNK_SIZE := 64.0
const GRID_CELLS := 16
const BIOME_TEXTURE_INDEX := {
    "coast": 0,
    "forest": 1,
    "meadow": 2,
    "highlands": 3,
    "swamp": 4,
    "industrial": 5
}
var view_radius := 2
var _terrain_material: ShaderMaterial
const ISLAND_RADIUS := 980.0
var target: Node3D
var chunks: Dictionary = {}
var update_clock := 0.0
var last_center := Vector2i(999999, 999999)
var seed_value: int = 8262026
var season_id: String = "spring"

func _ready() -> void:
    _build_terrain_material()

func _build_terrain_material() -> void:
    var terrain_shader := load("res://shaders/terrain_biome.gdshader") as Shader
    _terrain_material = ShaderMaterial.new()
    _terrain_material.shader = terrain_shader
    # Load every shared texture once, not once per streamed chunk.
    _terrain_material.set_shader_parameter("coast_texture", load("res://assets/textures/biomes/coast_color.webp"))
    _terrain_material.set_shader_parameter("coast_normal", load("res://assets/textures/biomes/coast_normal.webp"))
    _terrain_material.set_shader_parameter("forest_texture", load("res://assets/textures/biomes/forest_color.webp"))
    _terrain_material.set_shader_parameter("forest_normal", load("res://assets/textures/biomes/forest_normal.webp"))
    _terrain_material.set_shader_parameter("meadow_texture", load("res://assets/textures/biomes/meadow_color.webp"))
    _terrain_material.set_shader_parameter("meadow_normal", load("res://assets/textures/biomes/meadow_normal.webp"))
    _terrain_material.set_shader_parameter("highlands_texture", load("res://assets/textures/biomes/highlands_color.webp"))
    _terrain_material.set_shader_parameter("highlands_normal", load("res://assets/textures/biomes/highlands_normal.webp"))
    _terrain_material.set_shader_parameter("swamp_texture", load("res://assets/textures/biomes/swamp_color.webp"))
    _terrain_material.set_shader_parameter("swamp_normal", load("res://assets/textures/biomes/swamp_normal.webp"))
    _terrain_material.set_shader_parameter("industrial_texture", load("res://assets/textures/biomes/industrial_color.webp"))
    _terrain_material.set_shader_parameter("industrial_normal", load("res://assets/textures/biomes/industrial_normal.webp"))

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
    print("[IslandChunkStreamer] Preloaded terrain chunks: ", chunks.size(), " at ", center)

func configure(follow_target: Node3D, world_seed: int) -> void:
    target = follow_target
    seed_value = world_seed
    _refresh_chunks(true)
    print("[IslandChunkStreamer] Configured around target; active chunks: ", chunks.size())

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

func height_at(x: float, z: float) -> float:
    var distance := Vector2(x, z).length()
    var broad := sin(x * 0.008 + z * 0.003) * 8.0 + cos(z * 0.009 - x * 0.004) * 6.0
    var ridge := sin(x * 0.0021) * cos(z * 0.0024) * 17.0
    var hill := exp(-((x - 250.0) * (x - 250.0) + (z + 210.0) * (z + 210.0)) / 90000.0) * 32.0
    var inland_height := maxf(0.5, broad + ridge + hill - 9.8)
    var coast_blend := clampf((distance - 850.0) / 130.0, 0.0, 1.0)
    return lerpf(inland_height, -1.5, coast_blend)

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
    # All streamed chunks share one ShaderMaterial and its already-loaded textures.
    var terrain_material := _terrain_material
    mesh.surface_set_material(0, terrain_material)

    var instance := MeshInstance3D.new()
    instance.name = "TerrainVisual"
    instance.mesh = mesh
    instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    root.add_child(instance)

    var body := StaticBody3D.new()
    body.name = "GroundCollision"
    body.collision_layer = 1
    body.collision_mask = 1
    var collision := CollisionShape3D.new()
    # Concave terrain may be approached from either side while the player is
    # being placed or falling. Enable back-face collision to prevent pass-through
    # when the mobile renderer/collision mesh winding differs.
    var terrain_shape := mesh.create_trimesh_shape() as ConcavePolygonShape3D
    if terrain_shape != null:
        terrain_shape.backface_collision = true
        collision.shape = terrain_shape
    body.add_child(collision)
    root.add_child(body)
    _populate_chunk(root, key)
    return root

func _vertex(surface: SurfaceTool, p: Vector3, chunk_origin: Vector3) -> void:
    var world_x := p.x + chunk_origin.x
    var world_z := p.z + chunk_origin.z
    var distance := Vector2(world_x, world_z).length()
    var biome := BiomeCatalogScript.biome_at(world_x, world_z, p.y, distance)
    var biome_index := float(BIOME_TEXTURE_INDEX.get(biome, 1)) / 5.0
    # Red channel carries a stable biome ID for the terrain shader.
    surface.set_color(Color(biome_index, 0.0, 0.0, 1.0))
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
    for i in range(5):
        var lx := rng.randf_range(4.0, CHUNK_SIZE - 4.0)
        var lz := rng.randf_range(4.0, CHUNK_SIZE - 4.0)
        var wx := root.position.x + lx
        var wz := root.position.z + lz
        var h := height_at(wx, wz)
        var biome := BiomeCatalogScript.biome_at(wx, wz, h, Vector2(wx, wz).length())
        var allowed := biome == "forest" or (biome == "swamp" and i < 2) or (biome == "meadow" and i < 1)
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
        trunk_instance.visibility_range_end = 300.0
        trunk_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        root.add_child(trunk_instance)
        var crown_instance := MultiMeshInstance3D.new()
        crown_instance.multimesh = crowns
        crown_instance.visibility_range_end = 300.0
        crown_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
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
    var grass_positions: Array[Vector3] = []
    for i in range(14):
        var gx := rng.randf_range(1.0, CHUNK_SIZE - 1.0)
        var gz := rng.randf_range(1.0, CHUNK_SIZE - 1.0)
        var wx := root.position.x + gx
        var wz := root.position.z + gz
        var gh := height_at(wx, wz)
        var gbiome := BiomeCatalogScript.biome_at(wx, wz, gh, Vector2(wx, wz).length())
        if gbiome == "forest" or gbiome == "meadow" or gbiome == "swamp":
            var gscale := rng.randf_range(0.6, 1.4)
            var gbasis := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(gscale, gscale, gscale))
            grass_positions.append(Vector3(gx, gh + 0.16 * gscale, gz))
            # Transform is assigned after the compact instance count is known.
    grass.instance_count = grass_positions.size()
    for i in range(grass_positions.size()):
        var pos: Vector3 = grass_positions[i]
        var gscale := 1.0
        var gbasis := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(gscale, gscale, gscale))
        grass.set_instance_transform(i, Transform3D(gbasis, pos))
    if grass.instance_count > 0:
        var grass_instance := MultiMeshInstance3D.new()
        grass_instance.multimesh = grass
        grass_instance.visibility_range_end = 80.0
        grass_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        root.add_child(grass_instance)
