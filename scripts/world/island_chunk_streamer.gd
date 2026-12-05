extends Node3D
class_name IslandChunkStreamer

const BiomeCatalogScript = preload("res://scripts/world/biome_catalog.gd")
const PineTreeFactoryScript = preload("res://scripts/world/pine_tree_factory.gd")
const DeciduousTreeFactoryScript = preload("res://scripts/world/deciduous_tree_factory.gd")
const ModelScaleStandardsScript = preload("res://scripts/world/model_scale_standards.gd")
const FallenLogScene = preload("res://assets/models/3dvalley/world_log.glb")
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
const SEASON_TEXTURE_INDEX := {
    "winter": 0,
    "spring": 1,
    "summer": 2,
    "autumn": 3
}
var view_radius := 1
var quality_tier := 1
var _terrain_material: ShaderMaterial
var _weather_wetness: float = 0.0
var _terrain_debug_material: StandardMaterial3D
const ISLAND_RADIUS := 500.0
var target: Node3D
var chunks: Dictionary = {}
var _wanted_chunks: Dictionary = {}
var _pending_chunk_keys: Array[Vector2i] = []
var update_clock := 0.0
var chunk_build_clock := 0.0
var last_center := Vector2i(999999, 999999)
var seed_value: int = 8262026
var season_id: String = "spring"

func _ready() -> void:
    _build_terrain_material()
    _create_central_safety_floor()

func _create_central_safety_floor() -> void:
    # Deep emergency catch floor: it must never intersect the playable terrain.
    # Keeping it far below the lowest generated shoreline avoids a cylindrical
    # invisible wall where the island slopes down toward the water.
    var floor_body := StaticBody3D.new()
    floor_body.name = "CentralIslandSafetyFloor"
    floor_body.collision_layer = 1
    floor_body.collision_mask = 1
    var floor_collision := CollisionShape3D.new()
    var floor_shape := CylinderShape3D.new()
    floor_shape.radius = 370.0
    floor_shape.height = 2.0
    floor_collision.shape = floor_shape
    floor_collision.position.y = -20.0
    floor_body.add_child(floor_collision)
    add_child(floor_body)

    # Visible emergency ground under the central playable area. It sits just
    # below the procedural terrain (whose minimum inland height is 4.5 m), so
    # normal chunks fully cover it. If chunk rendering fails on a mobile GPU,
    # the camera still sees land instead of an empty blue sky.
    var fallback_body := StaticBody3D.new()
    fallback_body.name = "VisibleTerrainFallback"
    fallback_body.collision_layer = 1
    fallback_body.collision_mask = 1
    var fallback_shape := CollisionShape3D.new()
    var fallback_cylinder := CylinderShape3D.new()
    fallback_cylinder.radius = 350.0
    fallback_cylinder.height = 0.5
    fallback_shape.shape = fallback_cylinder
    fallback_shape.position.y = 4.10
    fallback_body.add_child(fallback_shape)

    var fallback_visual := MeshInstance3D.new()
    fallback_visual.name = "FallbackLandVisual"
    var fallback_mesh := CylinderMesh.new()
    fallback_mesh.top_radius = 350.0
    fallback_mesh.bottom_radius = 350.0
    fallback_mesh.height = 0.5
    fallback_mesh.radial_segments = 96
    fallback_visual.mesh = fallback_mesh
    fallback_visual.position.y = 4.10
    var fallback_material := StandardMaterial3D.new()
    fallback_material.albedo_color = Color(0.31, 0.29, 0.23, 1.0)
    fallback_material.roughness = 1.0
    fallback_material.cull_mode = BaseMaterial3D.CULL_DISABLED
    fallback_visual.material_override = fallback_material
    fallback_body.add_child(fallback_visual)
    add_child(fallback_body)
    print("[TerrainFallback] Visible central land platform ready; radius=350 m")

func _build_terrain_material() -> void:
    var terrain_shader := load("res://shaders/terrain_biome.gdshader") as Shader
    _terrain_material = ShaderMaterial.new()
    _terrain_material.shader = terrain_shader
    # Load every shared texture once, not once per streamed chunk.
    _terrain_material.set_shader_parameter("coast_texture", load("res://assets/textures/biomes/coast_color.webp"))
    _terrain_material.set_shader_parameter("forest_texture", load("res://assets/textures/biomes/forest_color.webp"))
    _terrain_material.set_shader_parameter("meadow_texture", load("res://assets/textures/biomes/meadow_color.webp"))
    _terrain_material.set_shader_parameter("highlands_texture", load("res://assets/textures/biomes/highlands_color.webp"))
    _terrain_material.set_shader_parameter("swamp_texture", load("res://assets/textures/biomes/swamp_color.webp"))
    _terrain_material.set_shader_parameter("industrial_texture", load("res://assets/textures/biomes/industrial_color.webp"))
    _terrain_material.set_shader_parameter("coast_normal", load("res://assets/textures/biomes/coast_normal.webp"))
    _terrain_material.set_shader_parameter("forest_normal", load("res://assets/textures/biomes/forest_normal.webp"))
    _terrain_material.set_shader_parameter("meadow_normal", load("res://assets/textures/biomes/meadow_normal.webp"))
    _terrain_material.set_shader_parameter("highlands_normal", load("res://assets/textures/biomes/highlands_normal.webp"))
    _terrain_material.set_shader_parameter("swamp_normal", load("res://assets/textures/biomes/swamp_normal.webp"))
    _terrain_material.set_shader_parameter("industrial_normal", load("res://assets/textures/biomes/industrial_normal.webp"))
    _terrain_material.set_shader_parameter("normal_strength", 0.48)
    _terrain_material.set_shader_parameter("weather_wetness", _weather_wetness)
    _terrain_material.set_shader_parameter("detail_strength", 0.8)
    # Temporary render diagnostic: bypass the custom biome shader while preserving a real ground texture.
    _terrain_debug_material = StandardMaterial3D.new()
    # Solid opaque diagnostic material: no texture alpha, no shader, and render both sides.
    _terrain_debug_material.albedo_color = Color(0.48, 0.34, 0.20, 1.0)
    _terrain_debug_material.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
    _terrain_debug_material.cull_mode = BaseMaterial3D.CULL_DISABLED
    _terrain_debug_material.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
    _terrain_debug_material.roughness = 1.0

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
    # Chunk construction is CPU-heavy on mobile. Spread it out instead of
    # generating multiple complete terrain/foliage chunks in the same frame.
    chunk_build_clock += delta
    if chunk_build_clock >= 0.22 and not _pending_chunk_keys.is_empty():
        chunk_build_clock = 0.0
        _process_pending_chunks(1)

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
    _wanted_chunks = wanted
    # Keep old terrain and colliders alive until every replacement chunk is ready.
    _pending_chunk_keys.clear()
    for key in wanted.keys():
        if not chunks.has(key):
            _pending_chunk_keys.append(key)
    if force:
        _process_pending_chunks(_pending_chunk_keys.size())
    elif _pending_chunk_keys.is_empty():
        _retire_unwanted_chunks()

func _process_pending_chunks(max_to_create: int) -> void:
    var created := 0
    while created < max_to_create and not _pending_chunk_keys.is_empty():
        var key: Vector2i = _pending_chunk_keys.pop_front()
        if _wanted_chunks.has(key) and not chunks.has(key):
            chunks[key] = _create_chunk(key)
            created += 1
    if _pending_chunk_keys.is_empty():
        _retire_unwanted_chunks()

func _retire_unwanted_chunks() -> void:
    for key in chunks.keys():
        if not _wanted_chunks.has(key):
            var node: Node3D = chunks[key]
            if is_instance_valid(node):
                node.queue_free()
            chunks.erase(key)

func set_quality_tier(tier: int) -> void:
    var next_tier := clampi(tier, 0, 2)
    # Keep a 3x3 streaming window on Android; a 5x5 window multiplies
    # vegetation, collision and terrain work with little benefit on a phone.
    var next_radius := 1
    var tier_changed := next_tier != quality_tier
    var radius_changed := next_radius != view_radius
    quality_tier = next_tier
    if is_instance_valid(_terrain_material):
        var terrain_detail := 0.48 if quality_tier == 0 else (0.82 if quality_tier == 1 else 1.0)
        _terrain_material.set_shader_parameter("detail_strength", terrain_detail)
    if tier_changed:
        _apply_quality_to_loaded_chunks()
    if not radius_changed:
        return
    view_radius = next_radius
    # Keep currently registered ground bodies alive. Refresh only adds missing
    # chunks and removes chunks outside the new radius; it never tears down the
    # collision directly beneath a stationary player.
    _refresh_chunks(false)

func _apply_quality_to_loaded_chunks() -> void:
    for chunk_variant in chunks.values():
        var chunk := chunk_variant as Node3D
        if is_instance_valid(chunk):
            _apply_quality_to_chunk(chunk)

func _apply_quality_to_chunk(chunk: Node3D) -> void:
    var grass_distance := 58.0
    var bush_distance := 95.0
    var rock_distance := 125.0
    var tree_distance := 180.0
    match quality_tier:
        0:
            grass_distance = 36.0
            bush_distance = 60.0
            rock_distance = 82.0
            tree_distance = 118.0
        2:
            grass_distance = 82.0
            bush_distance = 132.0
            rock_distance = 168.0
            tree_distance = 235.0
    for child in chunk.get_children():
        if not (child is GeometryInstance3D):
            continue
        var geometry := child as GeometryInstance3D
        match geometry.name:
            "Grass":
                geometry.visibility_range_end = grass_distance
            "Bushes":
                geometry.visibility_range_end = bush_distance
            "Ferns":
                geometry.visibility_range_end = 42.0 if quality_tier == 0 else (78.0 if quality_tier == 2 else 62.0)
            "Rocks":
                geometry.visibility_range_end = rock_distance
            "TreeTrunks", "ScotsPinesAdult", "ScotsPinesYoung", "BirchTrees", "OakTrees", "SpruceTrees":
                # Tree MultiMeshes cover whole chunks; distance culling based on the
                # chunk origin can hide nearby instances at chunk boundaries.
                geometry.visibility_range_end = 0.0
                if geometry.name == "BirchTrees" or geometry.name == "OakTrees" or geometry.name == "ScotsPinesAdult" or geometry.name == "ScotsPinesYoung" or geometry.name == "SpruceTrees":
                    geometry.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if quality_tier >= 1 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
            _:
                if String(geometry.name).begins_with("TreeCanopy"):
                    geometry.visibility_range_end = tree_distance

func set_weather_wetness(value: float) -> void:
    _weather_wetness = clampf(value, 0.0, 1.0)
    if is_instance_valid(_terrain_material):
        _terrain_material.set_shader_parameter("weather_wetness", _weather_wetness)

func set_season(value: String) -> void:
    if value == season_id:
        return
    # Existing terrain collision is season-independent. Keep loaded chunks in
    # place so a season transition cannot briefly remove the floor under players.
    season_id = value

func height_at(x: float, z: float) -> float:
    var distance := Vector2(x, z).length()
    # Large landforms define the island silhouette; medium and fine waves break
    # the overly smooth procedural surface without creating sharp collision steps.
    var broad := sin(x * 0.008 + z * 0.003) * 8.0 + cos(z * 0.009 - x * 0.004) * 6.0
    var ridge_field := sin(x * 0.0021) * cos(z * 0.0024)
    var ridge := ridge_field * 17.0
    var hill := exp(-((x + 190.0) * (x + 190.0) + (z + 150.0) * (z + 150.0)) / 80000.0) * 38.0
    var valley := exp(-((x - 115.0) * (x - 115.0) + (z + 65.0) * (z + 65.0)) / 52000.0) * 10.0
    var detail := sin(x * 0.025 + cos(z * 0.018) * 1.8) * 1.15
    detail += sin(z * 0.031 - x * 0.014) * 0.7
    # Low-amplitude erosion-like undulation gives slopes and valley floors
    # finer shape without creating sharp steps in the walkable collision.
    detail += sin(x * 0.052 + z * 0.037) * 0.24
    detail += cos(z * 0.061 - x * 0.043) * 0.16
    var inland_height := maxf(4.5, broad * 1.25 + ridge * 1.2 + hill * 1.15 - valley + detail - 4.5)
    var coast_blend := clampf((distance - 370.0) / 130.0, 0.0, 1.0)
    return lerpf(inland_height, -7.5, coast_blend)

func _create_chunk(key: Vector2i) -> Node3D:
    var root := Node3D.new()
    root.name = "Chunk_%d_%d" % [key.x, key.y]
    root.position = Vector3(float(key.x) * CHUNK_SIZE, 0.0, float(key.y) * CHUNK_SIZE)
    add_child(root)
    var surface := SurfaceTool.new()
    surface.begin(Mesh.PRIMITIVE_TRIANGLES)
    surface.set_smooth_group(1)
    # Build physics faces independently from the render mesh. This prevents a
    # failed/empty render-mesh trimesh conversion from silently leaving a chunk
    # without ground collision.
    var collision_faces := PackedVector3Array()
    # Adaptive terrain tessellation: keep the mobile baseline unchanged, add
    # smaller ground facets only on the high preset for smoother hills and banks.
    var grid_cells := 12 if quality_tier == 0 else GRID_CELLS
    for z in range(grid_cells):
        for x in range(grid_cells):
            var x0 := float(x) / float(grid_cells) * CHUNK_SIZE
            var x1 := float(x + 1) / float(grid_cells) * CHUNK_SIZE
            var z0 := float(z) / float(grid_cells) * CHUNK_SIZE
            var z1 := float(z + 1) / float(grid_cells) * CHUNK_SIZE
            var a := Vector3(x0, height_at(root.position.x + x0, root.position.z + z0), z0)
            var b := Vector3(x0, height_at(root.position.x + x0, root.position.z + z1), z1)
            var c := Vector3(x1, height_at(root.position.x + x1, root.position.z + z0), z0)
            var d := Vector3(x1, height_at(root.position.x + x1, root.position.z + z1), z1)
            # Keep render winding identical to the upward-facing collision faces.
            # In Godot's X/Y/Z basis, (b-a) cross (c-a) points upward here.
            _vertex(surface, a, root.position)
            _vertex(surface, b, root.position)
            _vertex(surface, c, root.position)
            _vertex(surface, c, root.position)
            _vertex(surface, b, root.position)
            _vertex(surface, d, root.position)
            collision_faces.append(a)
            collision_faces.append(b)
            collision_faces.append(c)
            collision_faces.append(c)
            collision_faces.append(b)
            collision_faces.append(d)
    surface.generate_normals()
    surface.generate_tangents()
    var mesh := surface.commit()
    # Use the shared biome shader: six regional albedo/normal sets,
    # seasonal tinting, soft biome transitions and procedural surface detail.
    # The opaque fallback material remains available for emergency diagnostics.
    mesh.surface_set_material(0, _terrain_material)
    if chunks.is_empty():
        print("[TerrainDiagnostic] First chunk mesh created; vertices=", mesh.get_faces().size())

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
    var terrain_shape := ConcavePolygonShape3D.new()
    terrain_shape.backface_collision = true
    terrain_shape.set_faces(collision_faces)
    collision.shape = terrain_shape
    body.add_child(collision)

    # Deep per-chunk catch support protects against a rare missed terrain face.
    # It is deliberately far below the lowest island surface, so chunk edges
    # cannot become raised invisible lips or walls during biome transitions.
    var chunk_center := Vector2(root.position.x + CHUNK_SIZE * 0.5, root.position.z + CHUNK_SIZE * 0.5)
    if chunk_center.length() <= 325.0:
        var support := CollisionShape3D.new()
        support.name = "InlandSafetySupport"
        var support_shape := BoxShape3D.new()
        support_shape.size = Vector3(CHUNK_SIZE, 2.0, CHUNK_SIZE)
        support.shape = support_shape
        support.position = Vector3(CHUNK_SIZE * 0.5, -20.0, CHUNK_SIZE * 0.5)
        body.add_child(support)
    root.add_child(body)
    _populate_chunk(root, key)
    _apply_quality_to_chunk(root)
    return root

func _vertex(surface: SurfaceTool, p: Vector3, chunk_origin: Vector3) -> void:
    var world_x := p.x + chunk_origin.x
    var world_z := p.z + chunk_origin.z
    var distance := Vector2(world_x, world_z).length()
    var biome := BiomeCatalogScript.biome_at(world_x, world_z, p.y, distance)
    var biome_index := float(BIOME_TEXTURE_INDEX.get(biome, 1)) / 5.0
    var local_season := BiomeCatalogScript.season_at(world_x, world_z)
    var season_index := float(SEASON_TEXTURE_INDEX.get(local_season, 1)) / 3.0
    # Red channel carries terrain ID; green carries the geographic season.
    surface.set_color(Color(biome_index, season_index, 0.0, 1.0))
    surface.set_uv(Vector2(world_x / CHUNK_SIZE, world_z / CHUNK_SIZE))
    surface.add_vertex(p)

func _populate_chunk(root: Node3D, key: Vector2i) -> void:
    var rng := RandomNumberGenerator.new()
    rng.seed = int(seed_value) ^ (key.x * 73856093) ^ (key.y * 19349663)
    var chunk_season := BiomeCatalogScript.season_at(root.position.x + CHUNK_SIZE * 0.5, root.position.z + CHUNK_SIZE * 0.5)
    var tree_positions: Array[Vector3] = []
    var birch_positions: Array[Vector3] = []
    var oak_positions: Array[Vector3] = []
    var spruce_positions: Array[Vector3] = []
    var accepted_tree_positions: Array[Vector2] = []
    # Forest density scales with the selected Android quality tier.
    # MultiMesh keeps foliage draw calls batched while trunk colliders remain per tree.
    var tree_sample_count := 52 if quality_tier == 0 else (76 if quality_tier == 1 else 100)
    for i in range(tree_sample_count):
        var lx := rng.randf_range(4.0, CHUNK_SIZE - 4.0)
        var lz := rng.randf_range(4.0, CHUNK_SIZE - 4.0)
        var wx := root.position.x + lx
        var wz := root.position.z + lz
        var h := height_at(wx, wz)
        var biome := BiomeCatalogScript.biome_at(wx, wz, h, Vector2(wx, wz).length())
        # Avoid placing trunks on very steep ground where the tree can visibly float or bury its roots.
        var slope_x := absf(height_at(wx + 1.5, wz) - height_at(wx - 1.5, wz)) / 3.0
        var slope_z := absf(height_at(wx, wz + 1.5) - height_at(wx, wz - 1.5)) / 3.0
        var slope_strength := Vector2(slope_x, slope_z).length()
        if slope_strength > 0.78:
            continue
        # A low-frequency patch field creates clearings and denser forest pockets instead of an even grid.
        var forest_patch := 0.5 + 0.25 * sin(wx * 0.045 + wz * 0.018) + 0.25 * cos(wz * 0.037 - wx * 0.021)
        if biome == "forest" and forest_patch < 0.18:
            continue
        if biome == "forest" or (biome == "swamp" and rng.randf() < 0.18) or (biome == "meadow" and rng.randf() < 0.045):
            var candidate_position := Vector2(lx, lz)
            var spacing_ok := true
            var minimum_tree_spacing := lerpf(5.4, 2.9, clampf(forest_patch, 0.0, 1.0)) if biome == "forest" else 4.2
            for accepted_position in accepted_tree_positions:
                if candidate_position.distance_to(accepted_position) < minimum_tree_spacing:
                    spacing_ok = false
                    break
            if not spacing_ok:
                continue
            accepted_tree_positions.append(candidate_position)
            var tree_pos := Vector3(lx, h, lz)
            if biome == "forest":
                var species_roll := rng.randf()
                if species_roll < 0.22:
                    birch_positions.append(tree_pos)
                elif species_roll < 0.42:
                    oak_positions.append(tree_pos)
                elif species_roll < 0.68:
                    spruce_positions.append(tree_pos)
                else:
                    tree_positions.append(tree_pos)
            else:
                tree_positions.append(tree_pos)

    # Real Scots pine geometry is generated once per chunk and instanced through
    # one MultiMesh. This replaces the old trunk + three sphere-canopy impostor.
    if not tree_positions.is_empty():
        var base_tree_seed := int(seed_value) ^ (key.x * 92837111) ^ (key.y * 689287499)
        var adult_mesh: ArrayMesh = PineTreeFactoryScript.build_mesh(base_tree_seed, "adult")
        var young_mesh: ArrayMesh = PineTreeFactoryScript.build_mesh(base_tree_seed ^ 0x51A7, "young")
        var adult_pines := MultiMesh.new()
        adult_pines.transform_format = MultiMesh.TRANSFORM_3D
        adult_pines.mesh = adult_mesh
        # Bounds must include every instance position across the entire 64 m chunk,
        # the sampled terrain elevation, and the full adult crown. Otherwise the
        # renderer culls the whole MultiMesh when the camera frustum rotates.
        adult_pines.custom_aabb = AABB(Vector3(-5.0, -12.0, -5.0), Vector3(CHUNK_SIZE + 10.0, 125.0, CHUNK_SIZE + 10.0))
        var young_pines := MultiMesh.new()
        young_pines.transform_format = MultiMesh.TRANSFORM_3D
        young_pines.mesh = young_mesh
        young_pines.custom_aabb = AABB(Vector3(-5.0, -12.0, -5.0), Vector3(CHUNK_SIZE + 10.0, 125.0, CHUNK_SIZE + 10.0))
        var tree_collision_body := StaticBody3D.new()
        tree_collision_body.name = "PineTrunkCollisions"
        tree_collision_body.collision_layer = 1
        tree_collision_body.collision_mask = 0
        for i in range(tree_positions.size()):
            var pos: Vector3 = tree_positions[i]
            var tree_yaw := rng.randf_range(0.0, TAU)
            var is_young := rng.randf() < 0.32
            var tree_scale := rng.randf_range(0.88, 1.12)
            var variant := "young" if is_young else "adult"
            var tree_height_factor := 0.48 if is_young else 1.0
            var tree_basis := Basis(Vector3.UP, tree_yaw).scaled(Vector3.ONE * tree_scale)
            var tree_transform := Transform3D(tree_basis, pos)
            if is_young:
                young_pines.instance_count += 1
                young_pines.set_instance_transform(young_pines.instance_count - 1, tree_transform)
            else:
                adult_pines.instance_count += 1
                adult_pines.set_instance_transform(adult_pines.instance_count - 1, tree_transform)
            var trunk_collision := CollisionShape3D.new()
            trunk_collision.shape = PineTreeFactoryScript.make_trunk_collision(variant)
            trunk_collision.position = pos + Vector3(0.0, PineTreeFactoryScript.TRUNK_COLLISION_HEIGHT * tree_height_factor * tree_scale * 0.5, 0.0)
            trunk_collision.scale = Vector3.ONE * tree_scale
            tree_collision_body.add_child(trunk_collision)
        if adult_pines.instance_count > 0:
            var adult_instance := MultiMeshInstance3D.new()
            adult_instance.name = "ScotsPinesAdult"
            adult_instance.multimesh = adult_pines
            adult_instance.visibility_range_end = 0.0
            adult_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
            root.add_child(adult_instance)
        if young_pines.instance_count > 0:
            var young_instance := MultiMeshInstance3D.new()
            young_instance.name = "ScotsPinesYoung"
            young_instance.multimesh = young_pines
            young_instance.visibility_range_end = 0.0
            young_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
            root.add_child(young_instance)
        root.add_child(tree_collision_body)
    # Spruce uses a narrower, denser and more downward-swept crown than Scots pine.
    if not spruce_positions.is_empty():
        var spruce_seed := int(seed_value) ^ (key.x * 1618033) ^ (key.y * 2718281) ^ 0x5A17
        var spruce_mesh: ArrayMesh = PineTreeFactoryScript.build_mesh(spruce_seed, "spruce")
        var spruces := MultiMesh.new()
        spruces.transform_format = MultiMesh.TRANSFORM_3D
        spruces.mesh = spruce_mesh
        spruces.custom_aabb = AABB(Vector3(-4.0, -3.0, -4.0), Vector3(CHUNK_SIZE + 8.0, 24.0, CHUNK_SIZE + 8.0))
        var spruce_collisions := StaticBody3D.new()
        spruce_collisions.name = "SpruceTrunkCollisions"
        spruce_collisions.collision_layer = 1
        spruce_collisions.collision_mask = 0
        spruces.instance_count = spruce_positions.size()
        for i in range(spruce_positions.size()):
            var spruce_pos: Vector3 = spruce_positions[i]
            var spruce_scale := rng.randf_range(0.88, 1.14)
            var spruce_basis := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3.ONE * spruce_scale)
            spruces.set_instance_transform(i, Transform3D(spruce_basis, spruce_pos))
            var spruce_collider := CollisionShape3D.new()
            spruce_collider.shape = PineTreeFactoryScript.make_trunk_collision("spruce")
            spruce_collider.position = spruce_pos + Vector3(0.0, PineTreeFactoryScript.TRUNK_COLLISION_HEIGHT * spruce_scale * 0.5, 0.0)
            spruce_collider.scale = Vector3.ONE * spruce_scale
            spruce_collisions.add_child(spruce_collider)
        var spruce_instance := MultiMeshInstance3D.new()
        spruce_instance.name = "SpruceTrees"
        spruce_instance.multimesh = spruces
        spruce_instance.visibility_range_end = 0.0
        spruce_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        root.add_child(spruce_instance)
        root.add_child(spruce_collisions)
    _add_deciduous_tree_group(root, birch_positions, "birch", int(seed_value) ^ (key.x * 31337) ^ (key.y * 7919), chunk_season)
    _add_deciduous_tree_group(root, oak_positions, "oak", int(seed_value) ^ (key.x * 65537) ^ (key.y * 104729), chunk_season)
    var grass_color := Color(0.28, 0.40, 0.17)
    match chunk_season:
        "summer": grass_color = Color(0.34, 0.48, 0.16)
        "autumn": grass_color = Color(0.48, 0.38, 0.17)
        "winter": grass_color = Color(0.48, 0.50, 0.43)
    var grass_mesh := _build_grass_tuft_mesh(grass_color)
    var grass := MultiMesh.new()
    grass.transform_format = MultiMesh.TRANSFORM_3D
    grass.use_custom_data = true
    grass.mesh = grass_mesh
    var grass_transforms: Array[Transform3D] = []
    var grass_sample_count := 760 if quality_tier == 0 else (1080 if quality_tier == 1 else 1420)
    for i in range(grass_sample_count):
        var gx := rng.randf_range(1.0, CHUNK_SIZE - 1.0)
        var gz := rng.randf_range(1.0, CHUNK_SIZE - 1.0)
        var wx := root.position.x + gx
        var wz := root.position.z + gz
        var gh := height_at(wx, wz)
        var gbiome := BiomeCatalogScript.biome_at(wx, wz, gh, Vector2(wx, wz).length())
        if gbiome == "forest" or gbiome == "meadow" or gbiome == "swamp" or gbiome == "highlands":
            # Different ground cover silhouettes by biome: short forest floor,
            # taller meadow blades, reed-like swamp tufts and compact highland grass.
            var height_min := 0.62
            var height_max := 1.42
            var width_min := 0.72
            var width_max := 1.28
            match gbiome:
                "forest":
                    height_min = 0.52
                    height_max = 1.12
                    width_min = 0.78
                    width_max = 1.34
                "meadow":
                    height_min = 0.92
                    height_max = 1.72
                    width_min = 0.68
                    width_max = 1.18
                "swamp":
                    height_min = 1.12
                    height_max = 1.85
                    width_min = 0.52
                    width_max = 0.92
                "highlands":
                    height_min = 0.42
                    height_max = 0.92
                    width_min = 0.76
                    width_max = 1.30
            var grass_scale := Vector3(rng.randf_range(width_min, width_max), rng.randf_range(height_min, height_max), rng.randf_range(width_min, width_max))
            var grass_basis := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(grass_scale)
            grass_transforms.append(Transform3D(grass_basis, Vector3(gx, gh, gz)))
    grass.instance_count = grass_transforms.size()
    for i in range(grass_transforms.size()):
        grass.set_instance_transform(i, grass_transforms[i])
        grass.set_instance_custom_data(i, Color(rng.randf_range(0.0, TAU), 0.0, 0.0, 1.0))
    # Biome-aware bush clusters; MultiMesh keeps the mobile draw-call cost low.
    var bush_mesh := _build_bush_cluster_mesh()
    var bush_material := StandardMaterial3D.new()
    bush_material.vertex_color_use_as_albedo = true
    bush_material.roughness = 0.94
    bush_material.albedo_texture = load("res://assets/textures/pbr/foliage_albedo.png") as Texture2D
    bush_material.normal_enabled = true
    bush_material.normal_texture = load("res://assets/textures/pbr/foliage_normal.png") as Texture2D
    bush_material.normal_scale = 0.28
    bush_material.roughness_texture = load("res://assets/textures/pbr/foliage_roughness.png") as Texture2D
    bush_material.uv1_scale = Vector3(1.8, 1.8, 1.8)
    match chunk_season:
        "autumn": bush_material.albedo_color = Color(0.72, 0.54, 0.31)
        "winter": bush_material.albedo_color = Color(0.62, 0.68, 0.58)
        _: bush_material.albedo_color = Color(0.62, 0.82, 0.58)
    bush_mesh.surface_set_material(0, bush_material)
    var bushes := MultiMesh.new()
    bushes.transform_format = MultiMesh.TRANSFORM_3D
    bushes.mesh = bush_mesh
    var bush_transforms: Array[Transform3D] = []
    var bush_attempts := 9 if quality_tier == 0 else (13 if quality_tier == 1 else 17)
    for i in range(bush_attempts):
        var bx := rng.randf_range(3.0, CHUNK_SIZE - 3.0)
        var bz := rng.randf_range(3.0, CHUNK_SIZE - 3.0)
        var bwx := root.position.x + bx
        var bwz := root.position.z + bz
        var bh := height_at(bwx, bwz)
        var bbiome := BiomeCatalogScript.biome_at(bwx, bwz, bh, Vector2(bwx, bwz).length())
        if bbiome == "forest" or bbiome == "meadow" or bbiome == "swamp":
            var bush_scale := Vector3(rng.randf_range(0.75, 1.35), rng.randf_range(0.65, 1.0), rng.randf_range(0.75, 1.35))
            var bush_basis := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(bush_scale)
            bush_transforms.append(Transform3D(bush_basis, Vector3(bx, bh, bz)))
    bushes.instance_count = bush_transforms.size()
    for i in range(bush_transforms.size()):
        bushes.set_instance_transform(i, bush_transforms[i])
    if bushes.instance_count > 0:
        var bush_instance := MultiMeshInstance3D.new()
        bush_instance.name = "Bushes"
        bush_instance.multimesh = bushes
        bush_instance.visibility_range_end = 95.0
        bush_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        root.add_child(bush_instance)

    # Ferns add a distinct forest-floor layer under tree canopies.
    var fern_mesh := _build_fern_mesh()
    var ferns := MultiMesh.new()
    ferns.transform_format = MultiMesh.TRANSFORM_3D
    ferns.mesh = fern_mesh
    var fern_transforms: Array[Transform3D] = []
    var fern_attempts := 12 if quality_tier == 0 else (17 if quality_tier == 1 else 22)
    for i in range(fern_attempts):
        var fx := rng.randf_range(3.0, CHUNK_SIZE - 3.0)
        var fz := rng.randf_range(3.0, CHUNK_SIZE - 3.0)
        var fwx := root.position.x + fx
        var fwz := root.position.z + fz
        var fh := height_at(fwx, fwz)
        var fbiome := BiomeCatalogScript.biome_at(fwx, fwz, fh, Vector2(fwx, fwz).length())
        if fbiome == "forest" or fbiome == "swamp":
            var fern_scale := rng.randf_range(0.72, 1.28)
            var fern_basis := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3.ONE * fern_scale)
            fern_transforms.append(Transform3D(fern_basis, Vector3(fx, fh, fz)))
    ferns.instance_count = fern_transforms.size()
    for i in range(fern_transforms.size()):
        ferns.set_instance_transform(i, fern_transforms[i])
    if ferns.instance_count > 0:
        var fern_instance := MultiMeshInstance3D.new()
        fern_instance.name = "Ferns"
        fern_instance.multimesh = ferns
        fern_instance.visibility_range_end = 62.0
        fern_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        root.add_child(fern_instance)

    # Wetland reed clumps create a distinct marsh-floor silhouette. Reuse the
    # low-poly frond mesh and one MultiMesh per chunk to keep draw calls bounded.
    var reed_multimesh := MultiMesh.new()
    reed_multimesh.transform_format = MultiMesh.TRANSFORM_3D
    reed_multimesh.mesh = _build_fern_mesh()
    var reed_transforms: Array[Transform3D] = []
    var reed_attempts := 7 if quality_tier == 0 else (11 if quality_tier == 1 else 15)
    for reed_index in range(reed_attempts):
        var rx := rng.randf_range(3.0, CHUNK_SIZE - 3.0)
        var rz := rng.randf_range(3.0, CHUNK_SIZE - 3.0)
        var rwx := root.position.x + rx
        var rwz := root.position.z + rz
        var rh := height_at(rwx, rwz)
        var reed_biome := BiomeCatalogScript.biome_at(rwx, rwz, rh, Vector2(rwx, rwz).length())
        if reed_biome == "swamp" and rh < 22.0:
            var reed_scale := Vector3(rng.randf_range(0.65, 0.95), rng.randf_range(1.05, 1.65), rng.randf_range(0.65, 0.95))
            reed_transforms.append(Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(reed_scale), Vector3(rx, rh, rz)))
    reed_multimesh.instance_count = reed_transforms.size()
    for reed_index in range(reed_transforms.size()):
        reed_multimesh.set_instance_transform(reed_index, reed_transforms[reed_index])
    if reed_multimesh.instance_count > 0:
        var reed_instance := MultiMeshInstance3D.new()
        reed_instance.name = "MarshReeds"
        reed_instance.multimesh = reed_multimesh
        reed_instance.visibility_range_end = 72.0 if quality_tier == 0 else 96.0
        reed_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        root.add_child(reed_instance)

    # Small wildflowers add scale and color to open meadows without filling the whole screen.
    if chunk_season != "winter":
        var flower_mesh := _build_wildflower_mesh(chunk_season)
        var flowers := MultiMesh.new()
        flowers.transform_format = MultiMesh.TRANSFORM_3D
        flowers.mesh = flower_mesh
        var flower_transforms: Array[Transform3D] = []
        var flower_attempts := 6 if quality_tier == 0 else (9 if quality_tier == 1 else 12)
        for i in range(flower_attempts):
            var flx := rng.randf_range(3.0, CHUNK_SIZE - 3.0)
            var flz := rng.randf_range(3.0, CHUNK_SIZE - 3.0)
            var flwx := root.position.x + flx
            var flwz := root.position.z + flz
            var flh := height_at(flwx, flwz)
            var flower_biome := BiomeCatalogScript.biome_at(flwx, flwz, flh, Vector2(flwx, flwz).length())
            if flower_biome == "meadow":
                var flower_scale := rng.randf_range(0.72, 1.28)
                var flower_basis := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3.ONE * flower_scale)
                flower_transforms.append(Transform3D(flower_basis, Vector3(flx, flh, flz)))
        flowers.instance_count = flower_transforms.size()
        for i in range(flower_transforms.size()):
            flowers.set_instance_transform(i, flower_transforms[i])
        if flowers.instance_count > 0:
            var flower_instance := MultiMeshInstance3D.new()
            flower_instance.name = "Wildflowers"
            flower_instance.multimesh = flowers
            flower_instance.visibility_range_end = 48.0
            flower_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
            root.add_child(flower_instance)

    _add_fallen_logs(root, rng)

    # Small biome-aware rock groups add ground-level detail with one draw call per chunk.
    # Faceted, asymmetrical stone silhouette replaces the generic sphere.
    var rock_mesh := _build_rock_mesh(rng.randi())
    var rock_material := StandardMaterial3D.new()
    rock_material.roughness = 0.96
    rock_material.vertex_color_use_as_albedo = true
    rock_material.albedo_color = Color(0.88, 0.90, 0.86, 1.0)
    rock_material.cull_mode = BaseMaterial3D.CULL_DISABLED
    rock_material.albedo_texture = load("res://assets/textures/pbr/concrete_albedo.png") as Texture2D
    rock_material.normal_enabled = true
    rock_material.normal_texture = load("res://assets/textures/pbr/concrete_normal.png") as Texture2D
    rock_material.normal_scale = 0.38
    rock_material.roughness_texture = load("res://assets/textures/pbr/concrete_roughness.png") as Texture2D
    if rock_mesh.get_surface_count() > 0:
        rock_mesh.surface_set_material(0, rock_material)
    var rocks := MultiMesh.new()
    rocks.transform_format = MultiMesh.TRANSFORM_3D
    rocks.mesh = rock_mesh
    var rock_transforms: Array[Transform3D] = []
    var rock_collision_body := StaticBody3D.new()
    rock_collision_body.name = "RockCollisions"
    rock_collision_body.collision_layer = 1
    rock_collision_body.collision_mask = 0
    for i in range(rng.randi_range(2, 4)):
        var rx := rng.randf_range(3.0, CHUNK_SIZE - 3.0)
        var rz := rng.randf_range(3.0, CHUNK_SIZE - 3.0)
        var rwx := root.position.x + rx
        var rwz := root.position.z + rz
        var rh := height_at(rwx, rwz)
        var rbiome := BiomeCatalogScript.biome_at(rwx, rwz, rh, Vector2(rwx, rwz).length())
        if rbiome == "highlands" or rbiome == "coast" or rbiome == "industrial" or (rbiome == "meadow" and i == 0):
            var rock_scale := Vector3(rng.randf_range(0.65, 1.35), rng.randf_range(0.45, 0.9), rng.randf_range(0.65, 1.3))
            var rock_yaw := rng.randf_range(0.0, TAU)
            var rock_basis := Basis(Vector3.UP, rock_yaw).scaled(rock_scale)
            var rock_position := Vector3(rx, rh + 0.38 * rock_scale.y, rz)
            rock_transforms.append(Transform3D(rock_basis, rock_position))
            var rock_shape := CollisionShape3D.new()
            var rock_box := BoxShape3D.new()
            rock_box.size = Vector3(1.65 * rock_scale.x, 0.92 * rock_scale.y, 1.65 * rock_scale.z)
            rock_shape.shape = rock_box
            rock_shape.position = rock_position + Vector3(0.0, 0.34 * rock_scale.y, 0.0)
            rock_shape.rotation.y = rock_yaw
            rock_collision_body.add_child(rock_shape)
    rocks.instance_count = rock_transforms.size()
    for i in range(rock_transforms.size()):
        rocks.set_instance_transform(i, rock_transforms[i])
    if rocks.instance_count > 0:
        root.add_child(rock_collision_body)
        var rock_instance := MultiMeshInstance3D.new()
        rock_instance.name = "Rocks"
        rock_instance.multimesh = rocks
        rock_instance.visibility_range_end = 125.0
        rock_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        root.add_child(rock_instance)

    if grass.instance_count > 0:
        var grass_instance := MultiMeshInstance3D.new()
        grass_instance.name = "Grass"
        grass_instance.multimesh = grass
        grass_instance.visibility_range_end = 58.0
        grass_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        root.add_child(grass_instance)


# Fallen timber uses the authored GLB asset, normalized to real-world length.
# Sparse placement avoids turning every forest tile into a repeated prop pattern.
func _add_fallen_logs(root: Node3D, rng: RandomNumberGenerator) -> void:
    var attempts := 2 if quality_tier == 0 else (3 if quality_tier == 1 else 4)
    for attempt in range(attempts):
        if rng.randf() > (0.62 if quality_tier >= 1 else 0.42):
            continue
        var lx := rng.randf_range(5.0, CHUNK_SIZE - 5.0)
        var lz := rng.randf_range(5.0, CHUNK_SIZE - 5.0)
        var wx := root.position.x + lx
        var wz := root.position.z + lz
        var ground_y := height_at(wx, wz)
        var biome := BiomeCatalogScript.biome_at(wx, wz, ground_y, Vector2(wx, wz).length())
        if biome != "forest" and biome != "swamp":
            continue
        var log_instance := FallenLogScene.instantiate() as Node3D
        if log_instance == null:
            continue
        log_instance.name = "FallenLog"
        log_instance.rotation = Vector3(rng.randf_range(-0.035, 0.035), rng.randf_range(0.0, TAU), rng.randf_range(-0.035, 0.035))
        log_instance.position = Vector3(lx, ground_y + 0.08, lz)
        ModelScaleStandardsScript.fit_longest_dimension(log_instance, rng.randf_range(3.8, 5.4))
        var log_bounds := ModelScaleStandardsScript.measure_bounds(log_instance)
        if log_bounds.size.length() > 0.1:
            var log_body := StaticBody3D.new()
            log_body.name = "FallenLogCollision"
            log_body.collision_layer = 1
            log_body.collision_mask = 0
            var log_shape := CollisionShape3D.new()
            var log_box := BoxShape3D.new()
            log_box.size = Vector3(
                maxf(log_bounds.size.x * 0.92, 0.30),
                maxf(log_bounds.size.y * 0.75, 0.28),
                maxf(log_bounds.size.z * 0.92, 0.30)
            )
            log_shape.shape = log_box
            log_shape.position = log_bounds.position + log_bounds.size * 0.5
            log_body.add_child(log_shape)
            log_instance.add_child(log_body)
        root.add_child(log_instance)

# Each deciduous species uses one shared mesh and one MultiMesh per chunk.
func _add_deciduous_tree_group(root: Node3D, positions: Array[Vector3], kind: String, mesh_seed: int, tree_season: String) -> void:
    if positions.is_empty():
        return
    var tree_mesh: ArrayMesh = DeciduousTreeFactoryScript.build_mesh(mesh_seed, kind, tree_season)
    var multimesh := MultiMesh.new()
    multimesh.transform_format = MultiMesh.TRANSFORM_3D
    multimesh.mesh = tree_mesh
    multimesh.custom_aabb = AABB(Vector3(-5.0, -2.0, -5.0), Vector3(CHUNK_SIZE + 10.0, 25.0, CHUNK_SIZE + 10.0))
    multimesh.instance_count = positions.size()
    var collision_body := StaticBody3D.new()
    collision_body.name = "BirchTrunkCollisions" if kind == "birch" else "OakTrunkCollisions"
    collision_body.collision_layer = 1
    collision_body.collision_mask = 0
    var rng := RandomNumberGenerator.new()
    rng.seed = mesh_seed
    for i in range(positions.size()):
        var pos: Vector3 = positions[i]
        var scale_factor := rng.randf_range(0.88, 1.12)
        var yaw := rng.randf_range(0.0, TAU)
        var tree_basis := Basis(Vector3.UP, yaw).scaled(Vector3.ONE * scale_factor)
        multimesh.set_instance_transform(i, Transform3D(tree_basis, pos))
        var collider := CollisionShape3D.new()
        collider.shape = DeciduousTreeFactoryScript.make_trunk_collision(kind)
        collider.position = pos + Vector3(0.0, 1.5 * scale_factor, 0.0)
        collider.scale = Vector3.ONE * scale_factor
        collision_body.add_child(collider)
    var instance := MultiMeshInstance3D.new()
    instance.name = "BirchTrees" if kind == "birch" else "OakTrees"
    instance.multimesh = multimesh
    instance.visibility_range_end = 0.0
    # Tree shadows are a major part of the target forest look. Low quality keeps
    # them disabled to protect weaker Android GPUs.
    instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if quality_tier >= 1 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    root.add_child(instance)
    root.add_child(collision_body)

# A radial fern mesh uses paired leaflets along seven curved fronds.
# It is instanced as one mesh per chunk to keep the forest floor inexpensive.
func _build_fern_mesh() -> ArrayMesh:
    var surface := SurfaceTool.new()
    surface.begin(Mesh.PRIMITIVE_TRIANGLES)
    for frond in range(7):
        var angle := TAU * float(frond) / 7.0
        var direction := Vector3(cos(angle), 0.0, sin(angle))
        var side := Vector3(-direction.z, 0.0, direction.x)
        var previous := Vector3.ZERO
        for segment in range(6):
            var t := float(segment) / 5.0
            var center := direction * (0.18 + t * 0.78) + Vector3.UP * (0.12 + sin(t * PI * 0.82) * 0.72)
            var width := 0.035 * (1.0 - t * 0.55)
            var stem_color := Color(0.13, 0.24, 0.075)
            if segment > 0:
                _add_fern_triangle(surface, previous - side * width, previous + side * width, center, stem_color)
            previous = center
            if segment < 5:
                var leaflet_length := 0.18 * (1.0 - t * 0.45)
                var leaf_color := Color(0.19, 0.37, 0.095).lightened(float((frond + segment) % 3) * 0.055)
                var left_tip := center - side * leaflet_length + direction * 0.045 + Vector3.UP * 0.07
                var right_tip := center + side * leaflet_length + direction * 0.045 + Vector3.UP * 0.07
                _add_fern_triangle(surface, center, left_tip, center + direction * 0.16 + Vector3.UP * 0.035, leaf_color)
                _add_fern_triangle(surface, center, center + direction * 0.16 + Vector3.UP * 0.035, right_tip, leaf_color)
    surface.generate_normals()
    var material := StandardMaterial3D.new()
    material.vertex_color_use_as_albedo = true
    material.roughness = 0.96
    material.cull_mode = BaseMaterial3D.CULL_DISABLED
    surface.set_material(material)
    var mesh := surface.commit()
    if mesh.get_surface_count() > 0:
        mesh.surface_set_material(0, material)
    return mesh

func _build_wildflower_mesh(tree_season: String) -> ArrayMesh:
    var surface := SurfaceTool.new()
    surface.begin(Mesh.PRIMITIVE_TRIANGLES)
    var petal_color := Color(0.92, 0.82, 0.68)
    match tree_season:
        "spring": petal_color = Color(0.92, 0.72, 0.72)
        "summer": petal_color = Color(0.88, 0.86, 0.66)
        "autumn": petal_color = Color(0.82, 0.58, 0.24)
    var stem_color := Color(0.16, 0.30, 0.10)
    _add_tapered_segment(surface, Vector3.ZERO, Vector3(0.0, 0.34, 0.0), 0.018, 0.009, 5, stem_color, stem_color.lightened(0.12))
    var flower_center := Vector3(0.0, 0.34, 0.0)
    for petal in range(5):
        var angle := TAU * float(petal) / 5.0
        var direction := Vector3(cos(angle), 0.0, sin(angle))
        var side := Vector3(-direction.z, 0.0, direction.x) * 0.075
        var base := flower_center + direction * 0.025
        var tip := flower_center + direction * 0.24 + Vector3(0.0, 0.035, 0.0)
        _add_fern_triangle(surface, base, tip + side, tip - side, petal_color.lightened(float(petal % 2) * 0.06))
        _add_fern_triangle(surface, base, tip - side, flower_center + direction * 0.11 + Vector3(0.0, 0.055, 0.0), petal_color.darkened(0.035))
        var leaf_start := Vector3(0.0, 0.13 + float(petal % 2) * 0.06, 0.0)
        if petal < 2:
            var leaf_tip := leaf_start + direction * 0.16 + Vector3(0.0, 0.045, 0.0)
            _add_fern_triangle(surface, leaf_start, leaf_tip, leaf_start + Vector3(-direction.z, 0.0, direction.x) * 0.045, stem_color.lightened(0.12))
    var center_color := Color(0.88, 0.62, 0.12)
    for petal in range(5):
        var angle := TAU * float(petal) / 5.0
        var p0 := flower_center + Vector3(cos(angle) * 0.055, 0.045, sin(angle) * 0.055)
        var p1 := flower_center + Vector3(cos(angle + TAU / 5.0) * 0.055, 0.045, sin(angle + TAU / 5.0) * 0.055)
        _add_fern_triangle(surface, flower_center + Vector3(0.0, 0.055, 0.0), p0, p1, center_color)
    surface.generate_normals()
    var material := StandardMaterial3D.new()
    material.vertex_color_use_as_albedo = true
    material.roughness = 0.92
    material.cull_mode = BaseMaterial3D.CULL_DISABLED
    surface.set_material(material)
    var mesh := surface.commit()
    if mesh.get_surface_count() > 0:
        mesh.surface_set_material(0, material)
    return mesh

func _add_fern_triangle(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
    surface.set_color(color)
    surface.add_vertex(a)
    surface.set_color(color.lightened(0.08))
    surface.add_vertex(b)
    surface.set_color(color.darkened(0.08))
    surface.add_vertex(c)

# A shrub is a compact cluster of overlapping irregular lobes, not a single sphere.
# The lobes share one mesh/material so the chunk still uses one foliage draw call.
func _build_bush_cluster_mesh() -> ArrayMesh:
    var surface := SurfaceTool.new()
    surface.begin(Mesh.PRIMITIVE_TRIANGLES)
    var centers: Array[Vector3] = [
        Vector3(0.0, 0.42, 0.0),
        Vector3(-0.34, 0.34, 0.02),
        Vector3(0.31, 0.37, 0.08),
        Vector3(0.02, 0.38, -0.34),
        Vector3(-0.08, 0.31, 0.32),
        Vector3(-0.18, 0.68, -0.12),
        Vector3(0.22, 0.65, 0.16)
    ]
    var radii: Array[Vector3] = [
        Vector3(0.48, 0.43, 0.46),
        Vector3(0.38, 0.34, 0.39),
        Vector3(0.39, 0.36, 0.37),
        Vector3(0.36, 0.33, 0.38),
        Vector3(0.37, 0.32, 0.36),
        Vector3(0.31, 0.34, 0.32),
        Vector3(0.30, 0.32, 0.31)
    ]
    var ring_count := 6
    var segment_count := 9
    for lobe in range(centers.size()):
        # Small hue/value shifts make the bush read as many leaf clusters,
        # not one uniformly colored plastic sphere.
        var lobe_tint := Color(
            0.82 + float((lobe * 3) % 5) * 0.025,
            0.86 + float((lobe * 2) % 4) * 0.025,
            0.76 + float((lobe * 4) % 5) * 0.025,
            1.0
        )
        for ring in range(ring_count):
            var lat0 := -PI * 0.5 + PI * float(ring) / float(ring_count)
            var lat1 := -PI * 0.5 + PI * float(ring + 1) / float(ring_count)
            for segment in range(segment_count):
                var lon0 := TAU * float(segment) / float(segment_count)
                var lon1 := TAU * float(segment + 1) / float(segment_count)
                var p00 := _bush_ellipsoid_point(centers[lobe], radii[lobe], lat0, lon0)
                var p01 := _bush_ellipsoid_point(centers[lobe], radii[lobe], lat0, lon1)
                var p10 := _bush_ellipsoid_point(centers[lobe], radii[lobe], lat1, lon0)
                var p11 := _bush_ellipsoid_point(centers[lobe], radii[lobe], lat1, lon1)
                surface.set_color(lobe_tint)
                surface.set_uv(Vector2(float(segment) / segment_count, float(ring) / ring_count))
                surface.add_vertex(p00)
                surface.set_color(lobe_tint.lightened(0.025))
                surface.set_uv(Vector2(float(segment) / segment_count, float(ring + 1) / ring_count))
                surface.add_vertex(p10)
                surface.set_color(lobe_tint.darkened(0.025))
                surface.set_uv(Vector2(float(segment + 1) / segment_count, float(ring + 1) / ring_count))
                surface.add_vertex(p11)
                surface.set_color(lobe_tint)
                surface.set_uv(Vector2(float(segment) / segment_count, float(ring) / ring_count))
                surface.add_vertex(p00)
                surface.set_color(lobe_tint.darkened(0.025))
                surface.set_uv(Vector2(float(segment + 1) / segment_count, float(ring + 1) / ring_count))
                surface.add_vertex(p11)
                surface.set_color(lobe_tint.lightened(0.015))
                surface.set_uv(Vector2(float(segment + 1) / segment_count, float(ring) / ring_count))
                surface.add_vertex(p01)
    surface.generate_normals()
    return surface.commit()

func _bush_ellipsoid_point(center: Vector3, radii: Vector3, latitude: float, longitude: float) -> Vector3:
    var horizontal := cos(latitude)
    var irregularity := 1.0 + 0.045 * sin(longitude * 3.0 + latitude * 4.0) + 0.03 * cos(longitude * 5.0 - latitude * 2.0)
    return center + Vector3(
        cos(longitude) * horizontal * radii.x,
        sin(latitude) * radii.y,
        sin(longitude) * horizontal * radii.z
    ) * irregularity

# Deterministic hand-built boulder mesh: uneven rings create a broken natural silhouette.
# One shared mesh is instanced by the chunk MultiMesh to keep draw calls low.
func _build_rock_mesh(mesh_seed: int) -> ArrayMesh:
    var rng := RandomNumberGenerator.new()
    rng.seed = mesh_seed
    var segments := 9
    var top := Vector3(0.0, rng.randf_range(0.66, 0.88), 0.0)
    var bottom := Vector3(0.0, rng.randf_range(-0.20, -0.08), 0.0)
    var upper: Array[Vector3] = []
    var lower: Array[Vector3] = []
    for i in range(segments):
        var angle := TAU * float(i) / float(segments)
        var radius := rng.randf_range(0.76, 1.12)
        upper.append(Vector3(cos(angle) * radius, rng.randf_range(0.18, 0.48), sin(angle) * radius))
        var lower_radius := radius * rng.randf_range(0.72, 1.02)
        lower.append(Vector3(cos(angle + 0.035) * lower_radius, rng.randf_range(-0.12, 0.12), sin(angle + 0.035) * lower_radius))
    var surface := SurfaceTool.new()
    surface.begin(Mesh.PRIMITIVE_TRIANGLES)
    for i in range(segments):
        var next := (i + 1) % segments
        # Subtle per-face mineral variation breaks the repeated concrete-grey look.
        var mineral_tone := rng.randf_range(0.76, 1.0)
        var mineral_color := Color(
            rng.randf_range(0.78, 0.94) * mineral_tone,
            rng.randf_range(0.80, 0.95) * mineral_tone,
            rng.randf_range(0.74, 0.90) * mineral_tone,
            1.0
        )
        _add_rock_triangle(surface, top, upper[i], upper[next], mineral_color)
        _add_rock_triangle(surface, upper[i], lower[i], upper[next], mineral_color.darkened(0.035))
        _add_rock_triangle(surface, upper[next], lower[i], lower[next], mineral_color.darkened(0.07))
        _add_rock_triangle(surface, lower[i], bottom, lower[next], mineral_color.darkened(0.12))
    surface.generate_normals()
    surface.generate_tangents()
    return surface.commit()

func _add_rock_triangle(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, face_color: Color) -> void:
    surface.set_color(face_color)
    surface.add_vertex(a)
    surface.set_color(face_color.lightened(0.025))
    surface.add_vertex(b)
    surface.set_color(face_color.darkened(0.025))
    surface.add_vertex(c)

# A single low-poly tuft contains five crossed, tapered blades. Each tuft is
# one mesh and the whole field remains one MultiMesh draw call per chunk.
func _build_grass_tuft_mesh(base_color: Color) -> ArrayMesh:
    var grass_shader := Shader.new()
    grass_shader.code = """
shader_type spatial;
render_mode cull_disabled, diffuse_burley;
uniform sampler2D grass_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D grass_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D grass_roughness : hint_default_white, filter_linear_mipmap, repeat_enable;
void vertex() {
    float phase = INSTANCE_CUSTOM.r;
    float height_factor = clamp(VERTEX.y / 0.8, 0.0, 1.0);
    float gust = sin(TIME * 1.35 + phase + VERTEX.x * 2.4) * 0.055;
    float cross_gust = cos(TIME * 1.05 + phase * 1.7 + VERTEX.z * 2.0) * 0.032;
    VERTEX.x += gust * height_factor * height_factor;
    VERTEX.z += cross_gust * height_factor * height_factor;
}
void fragment() {
    vec3 grass_texel = texture(grass_albedo, UV * vec2(1.0, 1.8)).rgb;
    ALBEDO = mix(grass_texel, COLOR.rgb, 0.38);
    NORMAL_MAP = texture(grass_normal, UV * vec2(1.0, 1.8)).rgb;
    NORMAL_MAP_DEPTH = 0.16;
    ROUGHNESS = texture(grass_roughness, UV * vec2(1.0, 1.8)).r;
}
"""
    var blade_material := ShaderMaterial.new()
    blade_material.shader = grass_shader
    blade_material.set_shader_parameter("grass_albedo", load("res://assets/textures/pbr/foliage_albedo.png"))
    blade_material.set_shader_parameter("grass_normal", load("res://assets/textures/pbr/foliage_normal.png"))
    blade_material.set_shader_parameter("grass_roughness", load("res://assets/textures/pbr/foliage_roughness.png"))
    var surface := SurfaceTool.new()
    surface.begin(Mesh.PRIMITIVE_TRIANGLES)
    surface.set_material(blade_material)
    var vertices := PackedVector3Array()
    var colors := PackedColorArray()
    for blade in range(5):
        var angle := float(blade) * PI / 5.0
        var side := Vector3(-sin(angle), 0.0, cos(angle))
        var forward := Vector3(cos(angle), 0.0, sin(angle))
        var height := 0.72 + float(blade) * 0.075
        var base_width := 0.068 + float(blade % 2) * 0.012
        var middle_width := 0.042 + float(blade % 3) * 0.004
        var base_left := -side * base_width
        var base_right := side * base_width
        var middle_center := forward * 0.055 + Vector3.UP * height * 0.58
        var middle_left := middle_center - side * middle_width
        var middle_right := middle_center + side * middle_width
        var tip := forward * 0.13 + Vector3.UP * height
        var blade_tint := base_color.lightened(float(blade % 3) * 0.035).darkened(float(blade % 2) * 0.025)
        var dark := blade_tint.darkened(0.22)
        var light := blade_tint.lightened(0.18)
        var blade_vertices := [
            Vector3(base_left.x, 0.0, base_left.z),
            Vector3(base_right.x, 0.0, base_right.z),
            middle_left,
            Vector3(base_right.x, 0.0, base_right.z),
            middle_right,
            middle_left,
            middle_left,
            middle_right,
            tip
        ]
        for vertex_index in range(blade_vertices.size()):
            vertices.append(blade_vertices[vertex_index])
            if vertex_index < 2:
                colors.append(dark)
            elif vertex_index == 8:
                colors.append(light)
            else:
                colors.append(blade_tint)
    for i in range(vertices.size()):
        var blade_vertex := i % 9
        var blade_uv := Vector2.ZERO
        match blade_vertex:
            1, 3:
                blade_uv = Vector2(1.0, 0.0)
            2, 5:
                blade_uv = Vector2(0.0, 0.58)
            4, 7:
                blade_uv = Vector2(1.0, 0.58)
            8:
                blade_uv = Vector2(0.5, 1.0)
            _:
                blade_uv = Vector2(0.0, 0.0)
        surface.set_color(colors[i])
        surface.set_uv(blade_uv)
        surface.add_vertex(vertices[i])
    surface.generate_normals()
    surface.generate_tangents()
    return surface.commit()
