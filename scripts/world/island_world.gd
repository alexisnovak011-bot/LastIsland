extends Node3D
## First geography blockout for LastIsland.
## World dimensions: 8,000 x 8,000 metres. This is a prototype generator,
## intentionally kept separate from future chunk streaming and player systems.

const WORLD_SIZE: float = 8000.0
const GRID_CELLS: int = 256
const HALF_WORLD: float = WORLD_SIZE * 0.5
const SEA_LEVEL: float = 0.0

var terrain_mesh: ArrayMesh
var terrain_material: StandardMaterial3D
var terrain_heights: PackedFloat32Array

func _ready() -> void:
	print("[LastIsland] STREAMING: 512m chunks, 8km island")
	_build_environment()
	_build_ocean()
	_build_lakes()
	await _load_initial_chunks()
	_spawn_explorer()
	print("[LastIsland] PLAYER READY: spawn area collision loaded")
	await _update_streamed_chunks(last_player_chunk)
	print("[LastIsland] STREAM READY: nearby 7x7 terrain window loaded")
	# Roads remain a shared non-physical world mesh in this first streaming pass.
	await _build_roads()
	print("[LastIsland] WORLD READY: terrain streaming active")

func _build_environment() -> void:
	var world_env := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.12, 0.28, 0.43)
	sky_mat.sky_horizon_color = Color(0.62, 0.72, 0.78)
	sky_mat.ground_bottom_color = Color(0.035, 0.07, 0.09)
	sky_mat.ground_horizon_color = Color(0.42, 0.49, 0.48)
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	world_env.environment = env
	add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-48.0, -32.0, 0.0)
	sun.light_energy = 1.25
	sun.shadow_enabled = not OS.has_feature("mobile")
	add_child(sun)

func _build_ocean() -> void:
	var ocean := MeshInstance3D.new()
	ocean.name = "Ocean"
	var plane := PlaneMesh.new()
	plane.size = Vector2(WORLD_SIZE * 1.8, WORLD_SIZE * 1.8)
	ocean.mesh = plane
	ocean.position.y = SEA_LEVEL - 2.0
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.018, 0.13, 0.19)
	mat.roughness = 0.24
	mat.metallic = 0.08
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	ocean.material_override = mat
	add_child(ocean)

const CHUNK_SIZE: float = 512.0
const CHUNKS_PER_AXIS: int = 16
const STREAM_RADIUS: int = 3
const STREAM_UPDATE_INTERVAL: float = 0.45
const CHUNK_CELLS: int = 64
const COLLISION_STEP: int = 2

var loaded_chunks: Dictionary = {}
var player_node: CharacterBody3D
var stream_timer: float = 0.0
var streaming_busy: bool = false
var last_player_chunk: Vector2i = Vector2i(99999, 99999)

func _process(delta: float) -> void:
	if not is_instance_valid(player_node) or streaming_busy:
		return
	stream_timer += delta
	if stream_timer < STREAM_UPDATE_INTERVAL:
		return
	stream_timer = 0.0
	var current_chunk := _world_to_chunk(player_node.global_position)
	if current_chunk != last_player_chunk:
		last_player_chunk = current_chunk
		_update_streamed_chunks(current_chunk)

func _world_to_chunk(world_position: Vector3) -> Vector2i:
	return Vector2i(
		clampi(int(floor((world_position.x + HALF_WORLD) / CHUNK_SIZE)), 0, CHUNKS_PER_AXIS - 1),
		clampi(int(floor((world_position.z + HALF_WORLD) / CHUNK_SIZE)), 0, CHUNKS_PER_AXIS - 1)
	)

func _load_initial_chunks() -> void:
	streaming_busy = true
	var center := Vector2i(
		clampi(int(floor((-2300.0 + HALF_WORLD) / CHUNK_SIZE)), 0, CHUNKS_PER_AXIS - 1),
		clampi(int(floor((700.0 + HALF_WORLD) / CHUNK_SIZE)), 0, CHUNKS_PER_AXIS - 1)
	)
	last_player_chunk = center
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var coord := center + Vector2i(dx, dz)
			if _chunk_in_bounds(coord):
				await _create_terrain_chunk(coord)
	streaming_busy = false

func _chunk_in_bounds(coord: Vector2i) -> bool:
	return coord.x >= 0 and coord.y >= 0 and coord.x < CHUNKS_PER_AXIS and coord.y < CHUNKS_PER_AXIS

func _update_streamed_chunks(center: Vector2i) -> void:
	streaming_busy = true
	var wanted: Dictionary = {}
	for dz in range(-STREAM_RADIUS, STREAM_RADIUS + 1):
		for dx in range(-STREAM_RADIUS, STREAM_RADIUS + 1):
			var coord := center + Vector2i(dx, dz)
			if not _chunk_in_bounds(coord):
				continue
			wanted[coord] = true
			if not loaded_chunks.has(coord):
				await _create_terrain_chunk(coord)
	# Unload only after replacement chunks have been created, preventing holes.
	for key in loaded_chunks.keys():
		var coord: Vector2i = key
		var chunk_node: Node3D = loaded_chunks[coord]
		if not wanted.has(coord):
			if is_instance_valid(chunk_node):
				chunk_node.queue_free()
			loaded_chunks.erase(coord)
			continue
		if is_instance_valid(chunk_node):
			var needs_collision: bool = maxi(abs(coord.x - center.x), abs(coord.y - center.y)) <= 1
			var has_collision: bool = chunk_node.has_node("TerrainCollision")
			if needs_collision and not has_collision:
				_add_chunk_collision(chunk_node, coord)
			elif not needs_collision and has_collision:
				chunk_node.get_node("TerrainCollision").queue_free()
	streaming_busy = false

func _create_terrain_chunk(coord: Vector2i) -> void:
	if loaded_chunks.has(coord):
		return
	var chunk_origin_x: float = -HALF_WORLD + float(coord.x) * CHUNK_SIZE
	var chunk_origin_z: float = -HALF_WORLD + float(coord.y) * CHUNK_SIZE
	var cell_size: float = CHUNK_SIZE / float(CHUNK_CELLS)
	var chunk_root := Node3D.new()
	chunk_root.name = "TerrainChunk_%02d_%02d" % [coord.x, coord.y]
	chunk_root.position = Vector3(chunk_origin_x, 0.0, chunk_origin_z)

	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for z in range(CHUNK_CELLS + 1):
		for x in range(CHUNK_CELLS + 1):
			var wx: float = chunk_origin_x + float(x) * cell_size
			var wz: float = chunk_origin_z + float(z) * cell_size
			var height: float = _calculate_height_at(wx, wz)
			surface.set_color(_terrain_color(wx, wz, height))
			surface.add_vertex(Vector3(float(x) * cell_size, height, float(z) * cell_size))
		if z % 16 == 15:
			await get_tree().process_frame
	for z in range(CHUNK_CELLS):
		for x in range(CHUNK_CELLS):
			var a: int = z * (CHUNK_CELLS + 1) + x
			var b: int = a + 1
			var d: int = a + CHUNK_CELLS + 1
			var e: int = d + 1
			surface.add_index(a)
			surface.add_index(d)
			surface.add_index(b)
			surface.add_index(b)
			surface.add_index(d)
			surface.add_index(e)
		if z % 16 == 15:
			await get_tree().process_frame
	surface.generate_normals()
	var terrain_mesh_chunk: ArrayMesh = surface.commit()
	var terrain_instance := MeshInstance3D.new()
	terrain_instance.name = "TerrainSurface"
	terrain_instance.mesh = terrain_mesh_chunk
	terrain_instance.material_override = terrain_material if terrain_material else _make_terrain_material()
	chunk_root.add_child(terrain_instance)

	var center := _world_to_chunk(player_node.global_position) if is_instance_valid(player_node) else coord
	var collision_enabled: bool = maxi(abs(coord.x - center.x), abs(coord.y - center.y)) <= 1
	if collision_enabled:
		_add_chunk_collision(chunk_root, coord)

	add_child(chunk_root)
	loaded_chunks[coord] = chunk_root
	await get_tree().process_frame

func _make_terrain_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.96
	material.metallic = 0.0
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	terrain_material = material
	return material

func _add_chunk_collision(chunk_root: Node3D, coord: Vector2i) -> void:
	if chunk_root.has_node("TerrainCollision"):
		return
	var chunk_origin_x: float = -HALF_WORLD + float(coord.x) * CHUNK_SIZE
	var chunk_origin_z: float = -HALF_WORLD + float(coord.y) * CHUNK_SIZE
	var cell_size: float = CHUNK_SIZE / float(CHUNK_CELLS)
	var collision_cells: int = int(float(CHUNK_CELLS) / float(COLLISION_STEP))
	var collision_spacing: float = cell_size * float(COLLISION_STEP)
	var collision_surface := SurfaceTool.new()
	collision_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for z in range(collision_cells + 1):
		for x in range(collision_cells + 1):
			var wx: float = chunk_origin_x + float(x) * collision_spacing
			var wz: float = chunk_origin_z + float(z) * collision_spacing
			var height: float = _calculate_height_at(wx, wz)
			collision_surface.add_vertex(Vector3(float(x) * collision_spacing, height, float(z) * collision_spacing))
	for z in range(collision_cells):
		for x in range(collision_cells):
			var a: int = z * (collision_cells + 1) + x
			var b: int = a + 1
			var d: int = a + collision_cells + 1
			var e: int = d + 1
			collision_surface.add_index(a)
			collision_surface.add_index(d)
			collision_surface.add_index(b)
			collision_surface.add_index(b)
			collision_surface.add_index(d)
			collision_surface.add_index(e)
	var collision_mesh: ArrayMesh = collision_surface.commit()
	var body := StaticBody3D.new()
	body.name = "TerrainCollision"
	body.collision_layer = 1
	body.collision_mask = 1
	var shape := CollisionShape3D.new()
	var trimesh: ConcavePolygonShape3D = collision_mesh.create_trimesh_shape()
	trimesh.backface_collision = true
	shape.shape = trimesh
	body.add_child(shape)
	chunk_root.add_child(body)

func _grid_point(x: int, z: int) -> Vector2:
	var step := WORLD_SIZE / float(GRID_CELLS)
	return Vector2(-HALF_WORLD + float(x) * step, -HALF_WORLD + float(z) * step)

func _angle_distance(a: float, b: float) -> float:
	return abs(atan2(sin(a - b), cos(a - b)))

func _coast_lobe(angle: float, center: float, width: float) -> float:
	var d := _angle_distance(angle, center) / width
	return exp(-0.5 * d * d)

func _island_edge(nx: float, nz: float) -> float:
	# Hand-shaped radial coastline: broad west/south peninsulas, a broken
	# northern alpine rim, eastern coves and several deep natural bays.
	var angle := atan2(nz, nx)
	var radius := 0.865
	radius += 0.035 * sin(angle * 3.0 + 0.45)
	radius += 0.024 * sin(angle * 5.0 - 1.15)
	radius += 0.014 * sin(angle * 11.0 + 0.8)

	# Promontories and long fingers of land visible in the reference silhouette.
	radius += 0.105 * _coast_lobe(angle, 2.75, 0.22) # west-south cape
	radius += 0.095 * _coast_lobe(angle, -2.72, 0.20) # northwest headland
	radius += 0.085 * _coast_lobe(angle, 0.78, 0.24) # southeast peninsula
	radius += 0.065 * _coast_lobe(angle, 1.52, 0.20) # southern cape
	radius += 0.055 * _coast_lobe(angle, -1.72, 0.24) # northern shoulder

	# Deep bays carve the coastline into coves instead of a smooth oval.
	radius -= 0.105 * _coast_lobe(angle, 3.12, 0.16) # west inlet
	radius -= 0.090 * _coast_lobe(angle, -0.12, 0.18) # east inlet
	radius -= 0.085 * _coast_lobe(angle, 1.95, 0.15) # south-east inlet
	radius -= 0.075 * _coast_lobe(angle, -1.18, 0.16) # northeast inlet
	radius -= 0.055 * _coast_lobe(angle, 2.18, 0.12) # south-west inlet

	var x_scale := 1.0 + 0.025 * sin(angle * 2.0 - 0.4)
	var z_scale := 0.91 + 0.025 * cos(angle * 3.0 + 0.6)
	var radial_distance := sqrt(pow(nx / x_scale, 2.0) + pow(nz / z_scale, 2.0))
	return radial_distance - radius

func _calculate_height_at(x: float, z: float) -> float:
	var nx := x / HALF_WORLD
	var nz := z / HALF_WORLD
	var edge := _island_edge(nx, nz)
	var land_mask := _smooth01((1.0 - edge) / 0.16)
	var coast_drop: float = lerpf(-34.0, 0.0, land_mask)

	var broad_hills := 34.0 * sin(nx * 5.4 + 0.6) * cos(nz * 4.7 - 0.3)
	broad_hills += 22.0 * sin(nx * 9.1 + nz * 3.7) * cos(nz * 8.0)
	var fine_relief := 7.0 * sin(nx * 23.0 + nz * 17.0) * cos(nz * 19.0 - nx * 8.0)

	# North alpine belt and central highlands.
	var north := _gaussian(x, z, 250.0, -2650.0, 1900.0, 900.0)
	var north_west_peak := _gaussian(x, z, -1050.0, -2850.0, 850.0, 650.0)
	var north_east_peak := _gaussian(x, z, 1550.0, -2500.0, 950.0, 720.0)
	var central_ridge := _gaussian(x, z, 250.0, -450.0, 1750.0, 1250.0)
	var ridge_line := 95.0 * exp(-pow((z + 500.0 + 0.18 * x) / 520.0, 2.0)) * exp(-pow(x / 2600.0, 4.0))
	var mountains := north * 720.0 + north_west_peak * 430.0 + north_east_peak * 390.0 + central_ridge * 370.0 + ridge_line

	# Lower, rolling forested west and drier southeast plateau.
	var west_hills := 65.0 * _gaussian(x, z, -2450.0, 250.0, 1700.0, 2400.0)
	var southeast_uplift := 105.0 * _gaussian(x, z, 2050.0, 2150.0, 1850.0, 1450.0)
	var lake_basins := 145.0 * _gaussian(x, z, -2450.0, -300.0, 360.0, 250.0)
	lake_basins += 155.0 * _gaussian(x, z, -1650.0, 1450.0, 430.0, 270.0)
	lake_basins += 110.0 * _gaussian(x, z, -650.0, 2050.0, 210.0, 145.0)
	lake_basins += 410.0 * _gaussian(x, z, 550.0, 250.0, 390.0, 280.0)
	lake_basins += 170.0 * _gaussian(x, z, 1450.0, 1050.0, 260.0, 190.0)
	var interior := 58.0 + broad_hills + fine_relief + mountains + west_hills + southeast_uplift - lake_basins
	var terrain_height: float = lerp(coast_drop, interior, land_mask)
	return terrain_height

func _height_at(x: float, z: float) -> float:
	return _calculate_height_at(x, z)

func _terrain_color(x: float, z: float, height: float) -> Color:
	var nx := x / HALF_WORLD
	var nz := z / HALF_WORLD
	var snow_zone := _smooth01((-nz - 0.08) * 2.9)
	var alpine_core := _smooth01((0.58 - abs(nx * 0.72 + nz * 0.18)) * 1.1) * _smooth01((-nz + 0.02) * 2.2)
	var desert_zone := _smooth01((nx + nz * 0.35 - 0.52) * 2.0)
	var forest_zone := _smooth01((-nx + 0.18) * 2.0) * (1.0 - desert_zone) * (1.0 - snow_zone * 0.8)

	var forest := Color(0.105, 0.19, 0.105).lerp(Color(0.22, 0.29, 0.16), clamp(height / 260.0, 0.0, 1.0))
	var rock := Color(0.29, 0.30, 0.28)
	var snow := Color(0.79, 0.82, 0.82)
	var desert := Color(0.48, 0.36, 0.23)
	var base := Color(0.24, 0.29, 0.18).lerp(forest, forest_zone)
	base = base.lerp(rock, clamp((height - 260.0) / 300.0, 0.0, 0.78))
	base = base.lerp(rock, alpine_core * clamp((height - 130.0) / 260.0, 0.0, 0.82))
	base = base.lerp(snow, snow_zone * clamp((height - 170.0) / 240.0 + 0.42, 0.0, 1.0))
	base = base.lerp(desert, desert_zone)
	if height < 12.0:
		base = base.lerp(Color(0.56, 0.48, 0.34), _smooth01((12.0 - height) / 12.0))
	return base

func _build_lakes() -> void:
	# Organic oval water bodies, built as triangle fans instead of square planes.
	var lake_data: Array[Vector3] = [
		Vector3(-2450.0, 0.0, -300.0),
		Vector3(-1650.0, 0.0, 1450.0),
		Vector3(-650.0, 0.0, 2050.0),
		Vector3(550.0, 0.0, 250.0),
		Vector3(1450.0, 0.0, 1050.0)
	]
	var sizes: Array[Vector2] = [
		Vector2(470.0, 320.0), Vector2(560.0, 350.0), Vector2(260.0, 190.0),
		Vector2(520.0, 380.0), Vector2(340.0, 250.0)
	]
	var water := StandardMaterial3D.new()
	water.albedo_color = Color(0.025, 0.19, 0.23)
	water.roughness = 0.18
	water.metallic = 0.12
	water.cull_mode = BaseMaterial3D.CULL_DISABLED
	for i in range(lake_data.size()):
		var lake := MeshInstance3D.new()
		lake.name = "Lake_%02d" % (i + 1)
		var half_size: Vector2 = sizes[i] * 0.5
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		surface.add_vertex(Vector3.ZERO)
		const SEGMENTS: int = 64
		for segment in range(SEGMENTS + 1):
			var angle: float = TAU * float(segment) / float(SEGMENTS)
			var variation: float = 1.0 + 0.035 * sin(angle * 3.0 + float(i)) + 0.02 * sin(angle * 7.0 - float(i))
			var px: float = cos(angle) * half_size.x * variation
			var pz: float = sin(angle) * half_size.y * variation
			surface.add_vertex(Vector3(px, 0.0, pz))
		for segment in range(SEGMENTS):
			surface.add_index(0)
			surface.add_index(segment + 2)
			surface.add_index(segment + 1)
		lake.mesh = surface.commit()
		lake.position = Vector3(lake_data[i].x, _height_at(lake_data[i].x, lake_data[i].z) + 4.0, lake_data[i].z)
		lake.material_override = water
		add_child(lake)

func _build_forest_sample() -> void:
	# A compact MultiMesh forest gives the western lowlands scale and landmarks
	# while keeping draw calls low on Android.
	var rng := RandomNumberGenerator.new()
	rng.seed = 918273
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.42
	trunk_mesh.bottom_radius = 0.62
	trunk_mesh.height = 5.2
	trunk_mesh.radial_segments = 6
	# Godot 4.7 has no ConeMesh; use a tapered CylinderMesh as a tree crown.
	var leaf_mesh: CylinderMesh = CylinderMesh.new()
	leaf_mesh.top_radius = 0.02
	leaf_mesh.bottom_radius = 3.2
	leaf_mesh.height = 10.5
	leaf_mesh.radial_segments = 7
	var trunk_material := StandardMaterial3D.new()
	trunk_material.albedo_color = Color(0.19, 0.12, 0.075)
	trunk_material.roughness = 1.0
	var leaf_material := StandardMaterial3D.new()
	leaf_material.albedo_color = Color(0.075, 0.17, 0.085)
	leaf_material.roughness = 1.0
	trunk_mesh.material = trunk_material
	leaf_mesh.material = leaf_material

	var positions: Array[Vector3] = []
	var scales: Array[float] = []
	var attempts := 0
	while positions.size() < 1100 and attempts < 5200:
		attempts += 1
		var x := rng.randf_range(-3750.0, -650.0)
		var z := rng.randf_range(-1750.0, 2450.0)
		var h := _height_at(x, z)
		var edge := _island_edge(x / HALF_WORLD, z / HALF_WORLD)
		if edge > 0.82 or h < 12.0 or h > 390.0:
			continue
		var near_lake := false
		for lake_center in [Vector2(-2450.0, -300.0), Vector2(-1650.0, 1450.0), Vector2(-650.0, 2050.0)]:
			if Vector2(x, z).distance_to(lake_center) < 260.0:
				near_lake = true
				break
		if near_lake:
			continue
		positions.append(Vector3(x, h, z))
		scales.append(rng.randf_range(0.72, 1.35))

	var trunks := MultiMesh.new()
	trunks.transform_format = MultiMesh.TRANSFORM_3D
	trunks.mesh = trunk_mesh
	trunks.instance_count = positions.size()
	var crowns := MultiMesh.new()
	crowns.transform_format = MultiMesh.TRANSFORM_3D
	crowns.mesh = leaf_mesh
	crowns.instance_count = positions.size()
	for i in range(positions.size()):
		var pos: Vector3 = positions[i]
		var scale_value: float = scales[i]
		var yaw := rng.randf_range(0.0, TAU)
		var tree_basis := Basis(Vector3.UP, yaw).scaled(Vector3.ONE * scale_value)
		trunks.set_instance_transform(i, Transform3D(tree_basis, pos + Vector3(0.0, 2.6 * scale_value, 0.0)))
		crowns.set_instance_transform(i, Transform3D(tree_basis, pos + Vector3(0.0, 8.0 * scale_value, 0.0)))
	var trunk_instance := MultiMeshInstance3D.new()
	trunk_instance.name = "Western_Forest_Trunks"
	trunk_instance.multimesh = trunks
	add_child(trunk_instance)
	var crown_instance := MultiMeshInstance3D.new()
	crown_instance.name = "Western_Forest_Crowns"
	crown_instance.multimesh = crowns
	add_child(crown_instance)

func _spawn_explorer() -> void:
	var explorer_script: Script = load("res://scripts/player/explorer_controller.gd")
	var player := CharacterBody3D.new()
	player.name = "Explorer"
	player.set_script(explorer_script)
	var spawn_x: float = -2300.0
	var spawn_z: float = 700.0
	player.position = Vector3(spawn_x, _height_at(spawn_x, spawn_z) + 12.0, spawn_z)
	add_child(player)
	player_node = player

func _gaussian(x: float, z: float, cx: float, cz: float, sx: float, sz: float) -> float:
	return exp(-0.5 * (pow((x - cx) / sx, 2.0) + pow((z - cz) / sz, 2.0)))

func _smooth01(value: float) -> float:
	var t: float = clampf(value, 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


func _build_roads() -> void:
	# All corridors are rasterized into ONE shared surface. The union is
	# computed in world-space cells, so crossings cannot create stacked meshes.
	var roads: Array[Dictionary] = [
		{"points": [Vector2(-3000.0, -800.0), Vector2(-2700.0, -250.0), Vector2(-2450.0, 350.0), Vector2(-2500.0, 950.0), Vector2(-2200.0, 1450.0), Vector2(-1700.0, 1850.0), Vector2(-1100.0, 1850.0), Vector2(-550.0, 1250.0), Vector2(0.0, 900.0), Vector2(650.0, 760.0), Vector2(1050.0, 800.0), Vector2(1550.0, 760.0), Vector2(2100.0, 850.0), Vector2(2700.0, 650.0), Vector2(3000.0, -100.0)], "width": 18.0},
		{"points": [Vector2(-2700.0, -900.0), Vector2(-2500.0, -1500.0), Vector2(-2100.0, -2050.0), Vector2(-1450.0, -2350.0), Vector2(-700.0, -2550.0), Vector2(100.0, -2650.0), Vector2(900.0, -2500.0), Vector2(1650.0, -2200.0), Vector2(2300.0, -1800.0), Vector2(2750.0, -1250.0)], "width": 17.0},
		{"points": [Vector2(-2500.0, 900.0), Vector2(-2800.0, 1500.0), Vector2(-2300.0, 2100.0), Vector2(-1600.0, 2500.0), Vector2(-800.0, 2750.0), Vector2(0.0, 2850.0), Vector2(800.0, 2750.0), Vector2(1600.0, 2450.0), Vector2(2300.0, 2050.0), Vector2(2700.0, 1500.0), Vector2(2500.0, 900.0)], "width": 16.0},
		{"points": [Vector2(-1800.0, 1600.0), Vector2(-1450.0, 900.0), Vector2(-1050.0, 250.0), Vector2(-650.0, -350.0), Vector2(-100.0, -850.0), Vector2(500.0, -1200.0), Vector2(1100.0, -1300.0), Vector2(1700.0, -950.0), Vector2(2200.0, -400.0), Vector2(2600.0, 250.0)], "width": 15.0}
	]
	await _build_unified_road_surface(roads)

func _build_unified_road_surface(roads: Array[Dictionary]) -> void:
	# 3 m raster cells retain merged junctions with a smaller mobile workload.
	const CELL: float = 2.5
	var nearest: Dictionary = {}
	var sample_counter: int = 0
	for road in roads:
		var half_width: float = float(road["width"]) * 0.5
		var samples: PackedVector2Array = _sample_spline(road["points"], 3.5)
		for point in samples:
			sample_counter += 1
			if sample_counter % 512 == 0:
				await get_tree().process_frame
			if _road_point_over_lake(point, half_width + 5.0):
				continue
			var gx: int = int(floor((point.x + HALF_WORLD) / CELL))
			var gz: int = int(floor((point.y + HALF_WORLD) / CELL))
			var margin: int = int(ceil((half_width + 5.0) / CELL)) + 1
			for dz in range(-margin, margin + 1):
				for dx in range(-margin, margin + 1):
					var cx: int = gx + dx
					var cz: int = gz + dz
					var center := Vector2(-HALF_WORLD + (float(cx) + 0.5) * CELL, -HALF_WORLD + (float(cz) + 0.5) * CELL)
					var distance: float = center.distance_to(point)
					if distance > half_width + 8.0:
						continue
					if _road_point_over_lake(center, 0.0):
						continue
					var key := Vector2i(cx, cz)
					if not nearest.has(key) or distance < float(nearest[key].x):
						nearest[key] = Vector2(distance, half_width)

	if nearest.is_empty():
		push_warning("Road network produced no land cells.")
		return

	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cell_counter: int = 0
	var road_vertex_count: int = 0
	for key_variant in nearest.keys():
		cell_counter += 1
		if cell_counter % 4096 == 0:
			await get_tree().process_frame
		var key: Vector2i = key_variant
		var info: Vector2 = nearest[key]
		var distance: float = info.x
		var half_width: float = info.y
		var outer_width: float = half_width + 4.5
		if distance > outer_width + 1.5:
			continue
		var x0: float = -HALF_WORLD + float(key.x) * CELL
		var z0: float = -HALF_WORLD + float(key.y) * CELL
		var corners: Array[Vector2] = [
			Vector2(x0, z0), Vector2(x0 + CELL, z0),
			Vector2(x0, z0 + CELL), Vector2(x0 + CELL, z0 + CELL)
		]
		var touches_water := false
		for corner in corners:
			if _road_point_over_lake(corner, 0.0):
				touches_water = true
				break
		if touches_water:
			continue
		# SurfaceTool has no get_vertex_count() in Godot 4.7; track indices ourselves.
		var base_index: int = road_vertex_count
		road_vertex_count += 4
		for corner in corners:
			var corner_distance: float = corner.distance_to(Vector2(-HALF_WORLD + (float(key.x) + 0.5) * CELL, -HALF_WORLD + (float(key.y) + 0.5) * CELL))
			var color := _road_surface_color(distance + corner_distance, half_width)
			tool.set_color(color)
			tool.add_vertex(Vector3(corner.x, _terrain_surface_height(corner.x, corner.y) + 0.065, corner.y))
		tool.add_index(base_index)
		tool.add_index(base_index + 2)
		tool.add_index(base_index + 1)
		tool.add_index(base_index + 1)
		tool.add_index(base_index + 2)
		tool.add_index(base_index + 3)

	tool.generate_normals()
	var road := MeshInstance3D.new()
	road.name = "Unified_Road_Network"
	road.mesh = tool.commit()
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 1.0
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	road.material_override = material
	add_child(road)

const LAKE_CENTERS = [
	Vector2(-2450.0, -300.0), Vector2(-1650.0, 1450.0),
	Vector2(-650.0, 2050.0), Vector2(550.0, 250.0),
	Vector2(1450.0, 1050.0)
]
const LAKE_HALF_SIZES = [
	Vector2(235.0, 160.0), Vector2(280.0, 175.0),
	Vector2(130.0, 95.0), Vector2(260.0, 190.0),
	Vector2(170.0, 125.0)
]

func _road_point_over_lake(point: Vector2, clearance: float) -> bool:
	# Static lake bounds avoid allocating arrays for each rasterized road point.
	for i in range(LAKE_CENTERS.size()):
		var local_point: Vector2 = point - LAKE_CENTERS[i]
		if absf(local_point.x) <= LAKE_HALF_SIZES[i].x + clearance and absf(local_point.y) <= LAKE_HALF_SIZES[i].y + clearance:
			return true
	return false

func _road_surface_color(distance_from_center: float, half_road: float) -> Color:
	var asphalt := Color(0.095, 0.105, 0.11)
	var edge := Color(0.15, 0.155, 0.15)
	var gravel := Color(0.29, 0.27, 0.23)
	if distance_from_center <= half_road - 1.2:
		return asphalt
	if distance_from_center <= half_road + 0.4:
		var t: float = smoothstep(half_road - 1.2, half_road + 0.4, distance_from_center)
		return asphalt.lerp(edge, t)
	var shoulder_t: float = smoothstep(half_road + 0.4, half_road + 3.0, distance_from_center)
	return edge.lerp(gravel, shoulder_t)

func _sample_spline(points: Array, target_spacing: float) -> PackedVector2Array:
	var result := PackedVector2Array()
	if points.size() < 2:
		return result
	for segment in range(points.size() - 1):
		var p0: Vector2 = points[maxi(segment - 1, 0)]
		var p1: Vector2 = points[segment]
		var p2: Vector2 = points[segment + 1]
		var p3: Vector2 = points[mini(segment + 2, points.size() - 1)]
		var segment_length: float = p1.distance_to(p2)
		var steps: int = maxi(2, int(ceil(segment_length / target_spacing)))
		for step in range(steps):
			var t: float = float(step) / float(steps)
			result.append(_catmull_rom(p0, p1, p2, p3, t))
	result.append(points[points.size() - 1])
	return result

func _terrain_surface_height(x: float, z: float) -> float:
	return _calculate_height_at(x, z)

func _catmull_rom(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, t: float) -> Vector2:
	var t2: float = t * t
	var t3: float = t2 * t
	return 0.5 * (
		(2.0 * p1)
		+ (-p0 + p2) * t
		+ (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2
		+ (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3
	)
