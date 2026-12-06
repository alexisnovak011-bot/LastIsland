extends Node3D
## First geography blockout for LastIsland.
## World dimensions: 4,000 x 4,000 metres. This is a prototype generator,
## intentionally kept separate from future chunk streaming and player systems.

const WORLD_SIZE: float = 4000.0
const GRID_CELLS: int = 256
const HALF_WORLD: float = WORLD_SIZE * 0.5
const SEA_LEVEL: float = 0.0

var terrain_mesh: ArrayMesh
var terrain_material: StandardMaterial3D
var terrain_heights: PackedFloat32Array

func _ready() -> void:
	print("[LastIsland] MOBILE OPTIMIZATION: staged world generation")
	_build_environment()
	_build_ocean()
	await _load_initial_chunks()
	_spawn_explorer()
	print("[LastIsland] PLAYER READY: spawn terrain and collision loaded")
	# Expensive reusable vegetation meshes are built after the player appears.
	_build_tree_assets()
	_build_grass_assets()
	# Stream the unchanged 5x5 chunk window gradually after the player appears.
	# Only the nearest 3x3 area receives collision.
	call_deferred("_update_streamed_chunks", last_player_chunk)
	print("[LastIsland] STREAMING: remaining terrain loads in background")
	print("[LastIsland] WORLD READY: player spawned; background streaming active")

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

const CHUNK_SIZE: float = 256.0
const CHUNKS_PER_AXIS: int = 16
const STREAM_RADIUS: int = 1
const FOLIAGE_RADIUS: int = 1
const GRASS_RADIUS: int = STREAM_RADIUS
const STREAM_UPDATE_INTERVAL: float = 0.45
const CHUNK_LOAD_PAUSE: float = 0.12
const CHUNK_UNLOAD_FADE: float = 0.65
const CHUNK_CELLS: int = 32
const COLLISION_STEP: int = 1

var loaded_chunks: Dictionary = {}
var player_node: CharacterBody3D
var stream_timer: float = 0.0
var streaming_busy: bool = false
var foliage_busy: bool = false
var last_player_chunk: Vector2i = Vector2i(99999, 99999)
var spawn_position: Vector3 = Vector3.ZERO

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
	# Build only the spawn chunk before showing the player.
	# Neighbouring terrain and foliage stream after the player appears.
	streaming_busy = true
	spawn_position = _choose_random_spawn_position()
	var center := _world_to_chunk(spawn_position)
	last_player_chunk = center
	await _create_terrain_chunk(center)
	_ensure_spawn_collision(center)
	streaming_busy = false

func _chunk_in_bounds(coord: Vector2i) -> bool:
	return coord.x >= 0 and coord.y >= 0 and coord.x < CHUNKS_PER_AXIS and coord.y < CHUNKS_PER_AXIS

func _update_streamed_chunks(center: Vector2i) -> void:
	if streaming_busy:
		return
	streaming_busy = true

	var target_center := center
	while true:
		# Load the nearest missing chunks first. The active radius stays 1 (3x3).
		var player_moved_during_load := false
		for distance in range(STREAM_RADIUS + 1):
			for dz in range(-distance, distance + 1):
				for dx in range(-distance, distance + 1):
					if maxi(abs(dx), abs(dz)) != distance:
						continue
					var coord := target_center + Vector2i(dx, dz)
					if not _chunk_in_bounds(coord) or loaded_chunks.has(coord):
						continue
					await _create_terrain_chunk(coord)
					# Small pause spreads chunk creation over time on mobile devices.
					await get_tree().create_timer(CHUNK_LOAD_PAUSE).timeout
					if is_instance_valid(player_node):
						var actual_center := _world_to_chunk(player_node.global_position)
						if actual_center != target_center:
							target_center = actual_center
							player_moved_during_load = true
							break
				if player_moved_during_load:
					break
			if player_moved_during_load:
				break
		if player_moved_during_load:
			continue

		# Retire chunks outside the new window one at a time, with a visual fade.
		# Re-check the player's position during each fade so a needed chunk is
		# restored instead of being removed if the player turns back.
		var unload_list: Array[Vector2i] = []
		for key in loaded_chunks.keys():
			var old_coord: Vector2i = key
			var old_distance := maxi(abs(old_coord.x - target_center.x), abs(old_coord.y - target_center.y))
			if old_distance > STREAM_RADIUS:
				unload_list.append(old_coord)

		for old_coord in unload_list:
			if not loaded_chunks.has(old_coord):
				continue
			if is_instance_valid(player_node):
				target_center = _world_to_chunk(player_node.global_position)
			var current_distance := maxi(abs(old_coord.x - target_center.x), abs(old_coord.y - target_center.y))
			if current_distance <= STREAM_RADIUS:
				continue
			var old_chunk: Node3D = loaded_chunks[old_coord]
			var was_unloaded: bool = await _fade_and_unload_chunk(old_coord, old_chunk)
			if was_unloaded:
				loaded_chunks.erase(old_coord)
			elif is_instance_valid(player_node):
				target_center = _world_to_chunk(player_node.global_position)
				player_moved_during_load = true
				break

		if player_moved_during_load:
			continue
		break

	# Keep collision only in the immediate 3x3 active area.
	for key in loaded_chunks.keys():
		var coord: Vector2i = key
		var chunk_node: Node3D = loaded_chunks[coord]
		if not is_instance_valid(chunk_node):
			continue
		var needs_collision: bool = maxi(abs(coord.x - target_center.x), abs(coord.y - target_center.y)) <= STREAM_RADIUS
		var has_collision: bool = chunk_node.has_node("TerrainCollision")
		if needs_collision and not has_collision:
			_add_chunk_collision(chunk_node, coord)
		elif not needs_collision and has_collision:
			chunk_node.get_node("TerrainCollision").queue_free()

	last_player_chunk = target_center
	streaming_busy = false
	call_deferred("_update_chunk_foliage", target_center)

func _fade_and_unload_chunk(coord: Vector2i, chunk_root: Node3D) -> bool:
	if not is_instance_valid(chunk_root):
		return true
	# Remove physics first; visual geometry remains during the short fade.
	var collision := chunk_root.get_node_or_null("TerrainCollision")
	if collision != null:
		collision.queue_free()

	var started_at := Time.get_ticks_msec()
	var duration_ms := int(CHUNK_UNLOAD_FADE * 1000.0)
	while true:
		if is_instance_valid(player_node):
			var current_center := _world_to_chunk(player_node.global_position)
			var distance := maxi(abs(coord.x - current_center.x), abs(coord.y - current_center.y))
			if distance <= STREAM_RADIUS:
				_set_chunk_transparency(chunk_root, 0.0)
				return false
		var elapsed_ms := Time.get_ticks_msec() - started_at
		var fade_amount := clampf(float(elapsed_ms) / float(duration_ms), 0.0, 1.0)
		_set_chunk_transparency(chunk_root, fade_amount)
		if elapsed_ms >= duration_ms:
			break
		await get_tree().process_frame

	chunk_root.queue_free()
	return true

func _set_chunk_transparency(node: Node, amount: float) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).transparency = amount
	for child in node.get_children():
		_set_chunk_transparency(child, amount)

func _update_chunk_foliage(center: Vector2i) -> void:
	if foliage_busy:
		return
	foliage_busy = true
	# Existing foliage is retained while it remains inside the active radius.
	# Rebuilding every tree whenever the player crosses a chunk boundary caused
	# repeated CPU spikes and visible pop-in.
	for key in loaded_chunks.keys():
		var coord: Vector2i = key
		var chunk_root: Node3D = loaded_chunks[coord]
		if not is_instance_valid(chunk_root):
			continue
		var chunk_distance := maxi(abs(coord.x - center.x), abs(coord.y - center.y))
		var should_have_trees := chunk_distance <= FOLIAGE_RADIUS
		var should_have_grass := chunk_distance <= GRASS_RADIUS
		var foliage_root := chunk_root.get_node_or_null("Foliage")
		if not should_have_trees and foliage_root != null:
			chunk_root.remove_child(foliage_root)
			foliage_root.queue_free()
			foliage_root = null
		if should_have_trees and foliage_root == null:
			foliage_root = Node3D.new()
			foliage_root.name = "Foliage"
			foliage_root.set_meta("lod_level", chunk_distance)
			chunk_root.add_child(foliage_root)
			_create_chunk_trees(foliage_root, coord, chunk_distance)
			await get_tree().process_frame
			if should_have_grass:
				await _create_chunk_grass(foliage_root, coord, chunk_distance)
		await get_tree().process_frame
	foliage_busy = false
	if is_instance_valid(player_node):
		var latest_center := _world_to_chunk(player_node.global_position)
		if latest_center != center:
			call_deferred("_update_chunk_foliage", latest_center)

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
		if z % 4 == 3:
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
	_create_chunk_lakes(chunk_root, coord)

	var center := _world_to_chunk(player_node.global_position) if is_instance_valid(player_node) else coord
	var collision_enabled: bool = maxi(abs(coord.x - center.x), abs(coord.y - center.y)) <= 1
	if collision_enabled:
		_add_chunk_collision(chunk_root, coord)

	add_child(chunk_root)
	loaded_chunks[coord] = chunk_root
	await get_tree().process_frame

var tree_trunk_mesh: CylinderMesh
var tree_snow_crown_mesh: ArrayMesh
var tree_green_crown_mesh: ArrayMesh
var tree_autumn_crown_mesh: ArrayMesh
var tree_snow_crown_medium_mesh: ArrayMesh
var tree_green_crown_medium_mesh: ArrayMesh
var tree_autumn_crown_medium_mesh: ArrayMesh
var tree_snow_crown_far_mesh: ArrayMesh
var tree_green_crown_far_mesh: ArrayMesh
var tree_autumn_crown_far_mesh: ArrayMesh
var tree_bare_branch_mesh: ArrayMesh
var tree_branch_mesh: ArrayMesh
var tree_trunk_material: StandardMaterial3D
var tree_snow_material: StandardMaterial3D
var tree_green_material: StandardMaterial3D
var tree_autumn_material: StandardMaterial3D
var tree_bare_material: StandardMaterial3D
var tree_branch_material: StandardMaterial3D
var grass_clump_mesh: ArrayMesh
var grass_medium_mesh: ArrayMesh
var grass_far_mesh: ArrayMesh
var low_grass_carpet_mesh: ArrayMesh
var grass_material: StandardMaterial3D

func _build_tree_assets() -> void:
	# Высокий ствол с плавным сужением и большим числом граней.
	tree_trunk_mesh = CylinderMesh.new()
	tree_trunk_mesh.top_radius = 0.13
	tree_trunk_mesh.bottom_radius = 0.43
	tree_trunk_mesh.height = 7.2
	tree_trunk_mesh.radial_segments = 14
	tree_trunk_mesh.rings = 5

	tree_trunk_material = StandardMaterial3D.new()
	tree_trunk_material.albedo_color = Color(0.19, 0.125, 0.082)
	tree_trunk_material.roughness = 1.0
	tree_branch_material = StandardMaterial3D.new()
	tree_branch_material.albedo_color = Color(0.15, 0.095, 0.06)
	tree_branch_material.roughness = 1.0
	tree_snow_material = StandardMaterial3D.new()
	tree_snow_material.albedo_color = Color(0.91, 0.94, 0.98)
	tree_snow_material.vertex_color_use_as_albedo = true
	tree_snow_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	tree_snow_material.roughness = 0.94
	tree_green_material = StandardMaterial3D.new()
	tree_green_material.albedo_color = Color(0.105, 0.285, 0.075)
	tree_green_material.vertex_color_use_as_albedo = true
	tree_green_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	tree_green_material.roughness = 0.88
	tree_autumn_material = StandardMaterial3D.new()
	tree_autumn_material.albedo_color = Color(0.72, 0.255, 0.045)
	tree_autumn_material.vertex_color_use_as_albedo = true
	tree_autumn_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	tree_autumn_material.roughness = 0.9
	tree_bare_material = StandardMaterial3D.new()
	tree_bare_material.albedo_color = Color(0.16, 0.12, 0.09)
	tree_bare_material.roughness = 1.0

	tree_snow_crown_mesh = _make_clustered_crown(31, 0.92, 0.78, 450)
	tree_green_crown_mesh = _make_clustered_crown(25, 1.0, 0.9, 450)
	tree_autumn_crown_mesh = _make_clustered_crown(27, 0.96, 0.88, 450)
	tree_snow_crown_medium_mesh = _make_clustered_crown(31, 0.92, 0.78, 140)
	tree_green_crown_medium_mesh = _make_clustered_crown(25, 1.0, 0.9, 140)
	tree_autumn_crown_medium_mesh = _make_clustered_crown(27, 0.96, 0.88, 140)
	tree_snow_crown_far_mesh = _make_clustered_crown(31, 0.92, 0.78, 45)
	tree_green_crown_far_mesh = _make_clustered_crown(25, 1.0, 0.9, 45)
	tree_autumn_crown_far_mesh = _make_clustered_crown(27, 0.96, 0.88, 45)
	tree_branch_mesh = _make_tree_branch_mesh(false)
	tree_bare_branch_mesh = _make_tree_branch_mesh(true)

func _build_grass_assets() -> void:
	grass_material = StandardMaterial3D.new()
	grass_material.vertex_color_use_as_albedo = true
	grass_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	grass_material.roughness = 1.0
	grass_material.metallic = 0.0
	grass_material.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	grass_clump_mesh = _make_grass_clump(12)
	grass_medium_mesh = _make_grass_clump(5)
	grass_far_mesh = _make_grass_clump(2)
	low_grass_carpet_mesh = _make_low_grass_carpet()

func _make_low_grass_carpet() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 882731
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Many broad, overlapping blades spread across a wide footprint.
	# This makes each shared MultiMesh instance a dense ground-cover patch,
	# rather than a tiny tuft with bare soil between neighboring instances.
	for blade_index in range(192):
		var angle := rng.randf_range(0.0, TAU)
		# Broad overlapping footprints create continuous ground cover between grid cells.
		var radius := sqrt(rng.randf()) * 6.8
		var base := Vector3(cos(angle) * radius, 0.0, sin(angle) * radius)
		var height := rng.randf_range(0.22, 0.38)
		var width := rng.randf_range(0.26, 0.40)
		var lean := rng.randf_range(0.10, 0.28)
		var side := Vector3(-sin(angle), 0.0, cos(angle)) * width
		var tip := base + Vector3(cos(angle), 0.0, sin(angle)) * lean + Vector3.UP * height
		var middle := base.lerp(tip, 0.58) + Vector3.UP * 0.025
		# Muted natural greens blend into the summer forest ground instead of glowing.
		surface.set_color(Color(0.055, 0.145, 0.045))
		surface.add_vertex(base - side)
		surface.set_color(Color(0.075, 0.19, 0.052))
		surface.add_vertex(middle - side * 0.48)
		surface.set_color(Color(0.12, 0.265, 0.07))
		surface.add_vertex(tip)
		surface.set_color(Color(0.055, 0.145, 0.045))
		surface.add_vertex(base + side)
		surface.set_color(Color(0.12, 0.265, 0.07))
		surface.add_vertex(tip)
		surface.set_color(Color(0.075, 0.19, 0.052))
		surface.add_vertex(middle + side * 0.48)
	surface.generate_normals()
	return surface.commit()

func _make_grass_clump(blade_count: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 734921 + blade_count * 97
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for blade_index in range(blade_count):
		var angle := rng.randf_range(0.0, TAU)
		var radius := sqrt(rng.randf()) * 1.65
		var base := Vector3(cos(angle) * radius, 0.0, sin(angle) * radius)
		var blade_height := rng.randf_range(0.48, 1.02)
		var blade_width := rng.randf_range(0.105, 0.18)
		var lean := rng.randf_range(0.10, 0.42)
		var shade := rng.randf_range(0.84, 1.08)
		var base_color := Color(0.045 * shade, 0.125 * shade, 0.035 * shade, 1.0)
		var middle_color := Color(0.072 * shade, 0.195 * shade, 0.048 * shade, 1.0)
		var tip_color := Color(0.12 * shade, 0.275 * shade, 0.068 * shade, 1.0)

		# Two crossed, curved broad leaf ribbons per blade: the tuft remains
		# visible from ground-level camera angles instead of disappearing edge-on.
		for plane_index in range(2):
			var plane_angle := angle + float(plane_index) * PI * 0.5
			var side := Vector3(-sin(plane_angle), 0.0, cos(plane_angle)) * blade_width
			var lean_dir := Vector3(cos(plane_angle), 0.0, sin(plane_angle))
			var tip := base + lean_dir * lean + Vector3.UP * blade_height
			var middle := base.lerp(tip, 0.52) + Vector3.UP * 0.10
			var left_base := base - side
			var right_base := base + side
			var left_mid := middle - side * 0.72
			var right_mid := middle + side * 0.72
			surface.set_color(base_color)
			surface.add_vertex(left_base)
			surface.set_color(middle_color)
			surface.add_vertex(left_mid)
			surface.set_color(tip_color)
			surface.add_vertex(tip)
			surface.set_color(base_color.darkened(0.06))
			surface.add_vertex(right_base)
			surface.set_color(tip_color)
			surface.add_vertex(tip)
			surface.set_color(middle_color.darkened(0.04))
			surface.add_vertex(right_mid)
	surface.generate_normals()
	return surface.commit()

func _terrain_surface_height(x: float, z: float) -> float:
	# Match the exact two-triangle topology used by _create_terrain_chunk().
	# Sampling the analytic height function directly makes grass float or sink
	# because the rendered terrain is a coarse, linearly interpolated mesh.
	var grid_spacing := CHUNK_SIZE / float(CHUNK_CELLS)
	var local_x := clampf((x + HALF_WORLD) / grid_spacing, 0.0, float(CHUNKS_PER_AXIS * CHUNK_CELLS) - 0.0001)
	var local_z := clampf((z + HALF_WORLD) / grid_spacing, 0.0, float(CHUNKS_PER_AXIS * CHUNK_CELLS) - 0.0001)
	var cell_x := int(floor(local_x))
	var cell_z := int(floor(local_z))
	var tx := local_x - float(cell_x)
	var tz := local_z - float(cell_z)
	var x0 := -HALF_WORLD + float(cell_x) * grid_spacing
	var z0 := -HALF_WORLD + float(cell_z) * grid_spacing
	var h_a := _calculate_height_at(x0, z0)
	var h_b := _calculate_height_at(x0 + grid_spacing, z0)
	var h_d := _calculate_height_at(x0, z0 + grid_spacing)
	var h_e := _calculate_height_at(x0 + grid_spacing, z0 + grid_spacing)
	if tx + tz <= 1.0:
		return h_a * (1.0 - tx - tz) + h_b * tx + h_d * tz
	return h_b * (1.0 - tz) + h_d * (1.0 - tx) + h_e * (tx + tz - 1.0)

func _terrain_surface_normal(x: float, z: float) -> Vector3:
	# Calculate the normal of the exact terrain triangle under this point.
	# Triangle winding matches the indices in _create_terrain_chunk().
	var grid_spacing := CHUNK_SIZE / float(CHUNK_CELLS)
	var local_x := clampf((x + HALF_WORLD) / grid_spacing, 0.0, float(CHUNKS_PER_AXIS * CHUNK_CELLS) - 0.0001)
	var local_z := clampf((z + HALF_WORLD) / grid_spacing, 0.0, float(CHUNKS_PER_AXIS * CHUNK_CELLS) - 0.0001)
	var cell_x := int(floor(local_x))
	var cell_z := int(floor(local_z))
	var tx := local_x - float(cell_x)
	var tz := local_z - float(cell_z)
	var x0 := -HALF_WORLD + float(cell_x) * grid_spacing
	var z0 := -HALF_WORLD + float(cell_z) * grid_spacing
	var a := Vector3(x0, _calculate_height_at(x0, z0), z0)
	var b := Vector3(x0 + grid_spacing, _calculate_height_at(x0 + grid_spacing, z0), z0)
	var d := Vector3(x0, _calculate_height_at(x0, z0 + grid_spacing), z0 + grid_spacing)
	var e := Vector3(x0 + grid_spacing, _calculate_height_at(x0 + grid_spacing, z0 + grid_spacing), z0 + grid_spacing)
	var normal: Vector3
	if tx + tz <= 1.0:
		normal = (d - a).cross(b - a).normalized()
	else:
		normal = (d - b).cross(e - b).normalized()
	return normal if normal.y >= 0.0 else -normal

func _grass_position_is_valid(x: float, z: float, height: float) -> bool:
	# Grass follows the actual painted terrain colour, not the tree-biome ID.
	# This includes green transition zones and green clearings around forests.
	var ground_color: Color = _terrain_color(x, z, height)
	var green_surface := (
		ground_color.g - ground_color.r > 0.025
		and ground_color.g - ground_color.b > 0.025
	)
	if not green_surface:
		return false

	# Reject only points outside the island itself. Do not remove green coastal
	# slopes with an arbitrary safety margin.
	if _island_edge(x / HALF_WORLD, z / HALF_WORLD) >= 0.0:
		return false

	# Match the real lake mesh footprint (half of each mesh size), with only
	# a small margin for its animated-looking outline variation. Nearby green
	# shoreline terrain remains eligible for grass.
	var lake_centers: Array[Vector2] = [
		Vector2(-1225.0, -150.0),
		Vector2(-825.0, 725.0),
		Vector2(-325.0, 1025.0),
		Vector2(275.0, 125.0),
		Vector2(725.0, 525.0)
	]
	var lake_radii: Array[Vector2] = [
		Vector2(117.5, 80.0), Vector2(140.0, 87.5), Vector2(65.0, 47.5),
		Vector2(130.0, 95.0), Vector2(85.0, 62.5)
	]
	for i in range(lake_centers.size()):
		var offset := Vector2(x, z) - lake_centers[i]
		var normalized_distance := pow(offset.x / (lake_radii[i].x * 1.045), 2.0) + pow(offset.y / (lake_radii[i].y * 1.045), 2.0)
		if normalized_distance < 1.0:
			return false
	return true

func _create_chunk_grass(chunk_root: Node3D, coord: Vector2i, lod_level: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(coord.x * 83492791 + coord.y * 297121507 + 451239)
	var positions := PackedVector3Array()
	var transforms := MultiMesh.new()
	var chunk_origin_x := -HALF_WORLD + float(coord.x) * CHUNK_SIZE
	var chunk_origin_z := -HALF_WORLD + float(coord.y) * CHUNK_SIZE

	# Full detail is restricted to the player's current chunk. The next rings
	# use progressively cheaper shared meshes to keep mobile GPU load bounded.
	var grass_target: int = 2400
	var lod_mesh: ArrayMesh = grass_clump_mesh
	if lod_level == 1:
		grass_target = 720
		lod_mesh = grass_medium_mesh
	elif lod_level >= 2:
		# Distant loaded chunks still receive grass, using a much cheaper mesh.
		grass_target = 240
		lod_mesh = grass_far_mesh

	# Jittered grid distribution avoids the large bare gaps caused by random
	# rejection sampling, while preserving a natural non-row appearance.
	var grid_side := int(ceil(sqrt(float(grass_target))))
	var cell_size := CHUNK_SIZE / float(grid_side)
	for i in range(grass_target):
		var grid_x := i % grid_side
		var grid_z := int(i / grid_side)
		var x := chunk_origin_x + (float(grid_x) + rng.randf_range(0.38, 0.62)) * cell_size
		var z := chunk_origin_z + (float(grid_z) + rng.randf_range(0.38, 0.62)) * cell_size
		var height := _terrain_surface_height(x, z)
		if _grass_position_is_valid(x, z, height):
			# Place each clump directly on the same triangle surface the player sees.
			positions.append(Vector3(x - chunk_origin_x, height + 0.035, z - chunk_origin_z))
		if i % 512 == 511:
			await get_tree().process_frame

	if positions.is_empty():
		return
	transforms.transform_format = MultiMesh.TRANSFORM_3D
	transforms.mesh = lod_mesh
	transforms.instance_count = positions.size()
	# Grass instances use world-height Y values inside the chunk-local node.
	# The previous 14m-high bound culled grass on hills and from low camera angles.
	transforms.custom_aabb = AABB(Vector3(-3.0, -100.0, -3.0), Vector3(CHUNK_SIZE + 6.0, 1200.0, CHUNK_SIZE + 6.0))
	for i in range(positions.size()):
		var scale_value := rng.randf_range(0.88, 1.18)
		var width_scale := rng.randf_range(0.88, 1.22)
		var height_scale := rng.randf_range(0.82, 1.28)
		var yaw := rng.randf_range(0.0, TAU)
		var basis := Basis(Vector3.UP, yaw).scaled(Vector3(
			scale_value * width_scale,
			scale_value * height_scale,
			scale_value * width_scale
		))
		transforms.set_instance_transform(i, Transform3D(basis, positions[i]))
		if i % 2048 == 2047:
			await get_tree().process_frame
	var grass_instance := MultiMeshInstance3D.new()
	grass_instance.name = "Summer_Biome_Grass_LOD%d" % lod_level
	grass_instance.multimesh = transforms
	grass_instance.material_override = grass_material
	chunk_root.add_child(grass_instance)

	# Dense short ground cover fills green gaps between taller tufts.
	var carpet_rng := RandomNumberGenerator.new()
	carpet_rng.seed = int(coord.x * 19349663 + coord.y * 73856093 + 99173)
	# Use a complete, evenly spaced grid: no partial final row and no random clusters.
	# The wider 4.95m carpet patches overlap, covering the gaps between grid centres.
	# Keep the distant ground cover lighter while ensuring every loaded
	# green-biome chunk receives visible grass.
	var carpet_side := 57 if lod_level <= 1 else 24
	var carpet_count := carpet_side * carpet_side
	var carpet_cell := CHUNK_SIZE / float(carpet_side)
	var carpet_positions := PackedVector3Array()
	for i in range(carpet_count):
		var gx := i % carpet_side
		var gz := int(i / carpet_side)
		var px := chunk_origin_x + (float(gx) + carpet_rng.randf_range(0.48, 0.52)) * carpet_cell
		var pz := chunk_origin_z + (float(gz) + carpet_rng.randf_range(0.48, 0.52)) * carpet_cell
		var ground_y := _terrain_surface_height(px, pz)
		if _grass_position_is_valid(px, pz, ground_y):
			carpet_positions.append(Vector3(px - chunk_origin_x, ground_y + 0.018, pz - chunk_origin_z))
		if i % 1024 == 1023:
			await get_tree().process_frame
	if not carpet_positions.is_empty():
		var carpet_multimesh := MultiMesh.new()
		carpet_multimesh.transform_format = MultiMesh.TRANSFORM_3D
		carpet_multimesh.mesh = low_grass_carpet_mesh
		carpet_multimesh.instance_count = carpet_positions.size()
		carpet_multimesh.custom_aabb = AABB(Vector3(-9.0, -100.0, -9.0), Vector3(CHUNK_SIZE + 18.0, 1200.0, CHUNK_SIZE + 18.0))
		for i in range(carpet_positions.size()):
			var yaw := carpet_rng.randf_range(0.0, TAU)
			var size := carpet_rng.randf_range(0.95, 1.32)
			var world_x := chunk_origin_x + carpet_positions[i].x
			var world_z := chunk_origin_z + carpet_positions[i].z
			var ground_normal := _terrain_surface_normal(world_x, world_z)
			var forward := Vector3.FORWARD - ground_normal * Vector3.FORWARD.dot(ground_normal)
			if forward.length_squared() < 0.0001:
				forward = Vector3.RIGHT - ground_normal * Vector3.RIGHT.dot(ground_normal)
			forward = forward.normalized()
			var right := forward.cross(ground_normal).normalized()
			var surface_basis := Basis(right, ground_normal, -forward)
			var basis := (Basis(ground_normal, yaw) * surface_basis).scaled(Vector3(size, size, size))
			carpet_multimesh.set_instance_transform(i, Transform3D(basis, carpet_positions[i]))
			if i % 2048 == 2047:
				await get_tree().process_frame
		var carpet_instance := MultiMeshInstance3D.new()
		carpet_instance.name = "Dense_Low_Grass_Carpet_LOD%d" % lod_level
		carpet_instance.multimesh = carpet_multimesh
		carpet_instance.material_override = grass_material
		chunk_root.add_child(carpet_instance)

func _make_clustered_crown(seed_value: int, width: float, height: float, leaf_count: int) -> ArrayMesh:
	# Низкополигональные отдельные листовые пластины с вариациями оттенка.
	# Геометрия общая для MultiMesh: высокая детализация без отдельного Node на каждый лист.
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for leaf_index in range(leaf_count):
		var y := rng.randf_range(-0.88, 0.88)
		var angle := rng.randf_range(0.0, TAU)
		var radial := sqrt(maxf(0.0, 1.0 - y * y)) * rng.randf_range(0.22, 1.0)
		var center := Vector3(cos(angle) * radial * width, y * height, sin(angle) * radial * width)
		var direction := Vector3(cos(angle + rng.randf_range(-0.95, 0.95)), rng.randf_range(-0.18, 0.78), sin(angle + rng.randf_range(-0.8, 0.8))).normalized()
		var side := direction.cross(Vector3.UP).normalized()
		if side.length_squared() < 0.01:
			side = Vector3.RIGHT
		var normal := direction.cross(side).normalized()
		var leaf_length := rng.randf_range(0.095, 0.19)
		var leaf_width := leaf_length * rng.randf_range(0.42, 0.72)
		var tip := center + direction * leaf_length
		var base := center - direction * leaf_length * 0.45
		var left := center - side * leaf_width
		var right := center + side * leaf_width
		var ridge := center + normal * leaf_width * 0.42
		var shade := rng.randf_range(0.72, 1.22)
		var leaf_color := Color(shade, shade, shade, 1.0)
		_add_colored_triangle(surface, base, left, ridge, leaf_color)
		_add_colored_triangle(surface, left, tip, ridge, leaf_color)
		_add_colored_triangle(surface, tip, right, ridge, leaf_color)
		_add_colored_triangle(surface, right, base, ridge, leaf_color)
		_add_colored_triangle(surface, left, base, tip, leaf_color.darkened(0.10))
		_add_colored_triangle(surface, right, tip, base, leaf_color.darkened(0.08))
	surface.generate_normals()
	return surface.commit()

func _add_colored_triangle(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color_value: Color) -> void:
	surface.set_color(color_value)
	surface.add_vertex(a)
	surface.set_color(color_value)
	surface.add_vertex(b)
	surface.set_color(color_value)
	surface.add_vertex(c)

func _make_tree_branch_mesh(is_bare: bool) -> ArrayMesh:
	# Ветви имеют толщину и сужаются к концам; вторичные развилки образуют крону.
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var branch_count := 12 if is_bare else 10
	for branch_index in range(branch_count):
		var angle := TAU * float(branch_index) / float(branch_count)
		var start_y := 1.0 + float(branch_index % 6) * 0.78
		var reach := (1.25 + float(branch_index % 5) * 0.32) * (1.18 if is_bare else 1.0)
		var start := Vector3(0.0, start_y, 0.0)
		var end := Vector3(cos(angle) * reach, start_y + 1.45 + float(branch_index % 3) * 0.42, sin(angle) * reach)
		_add_branch_tube(surface, start, end, 0.105 if is_bare else 0.095, 0.045)
		for fork_index in range(2):
			var fork_angle := angle + (-0.72 + float(fork_index) * 0.68)
			var fork_start := end.lerp(start, 0.16)
			var fork_end := end + Vector3(cos(fork_angle) * reach * 0.56, 0.62 + float(fork_index % 2) * 0.28, sin(fork_angle) * reach * 0.56)
			_add_branch_tube(surface, fork_start, fork_end, 0.052, 0.018)
			if is_bare:
				var twig_end := fork_end + Vector3(cos(fork_angle + 0.48) * 0.38, 0.48, sin(fork_angle + 0.48) * 0.38)
				_add_branch_tube(surface, fork_end, twig_end, 0.024, 0.008)
	surface.generate_normals()
	return surface.commit()

func _add_branch_tube(surface: SurfaceTool, start: Vector3, finish: Vector3, radius_start: float, radius_end: float) -> void:
	var axis := (finish - start).normalized()
	var side := axis.cross(Vector3.UP)
	if side.length_squared() < 0.01:
		side = axis.cross(Vector3.RIGHT)
	side = side.normalized()
	var up := axis.cross(side).normalized()
	var sides := 4
	for i in range(sides):
		var a0 := TAU * float(i) / float(sides)
		var a1 := TAU * float(i + 1) / float(sides)
		var offset0 := (side * cos(a0) + up * sin(a0))
		var offset1 := (side * cos(a1) + up * sin(a1))
		var p0 := start + offset0 * radius_start
		var p1 := start + offset1 * radius_start
		var p2 := finish + offset1 * radius_end
		var p3 := finish + offset0 * radius_end
		surface.add_vertex(p0)
		surface.add_vertex(p1)
		surface.add_vertex(p2)
		surface.add_vertex(p0)
		surface.add_vertex(p2)
		surface.add_vertex(p3)

func _tree_biome(x: float, z: float, height: float) -> int:
	# Classify trees from the same colour actually painted on the terrain.
	# This avoids hard biome borders that leave visibly green ground empty.
	var ground_color: Color = _terrain_color(x, z, height)
	var brightest: float = maxf(ground_color.r, maxf(ground_color.g, ground_color.b))
	var darkest: float = minf(ground_color.r, minf(ground_color.g, ground_color.b))

	# White, low-saturation terrain is snow.
	if darkest > 0.52 and brightest - darkest < 0.20:
		return 0

	# Brown/red-dominant soil is dry terrain; intermediate brown-green
	# transition surfaces receive autumn trees rather than being left empty.
	if ground_color.r - ground_color.g > 0.075 and ground_color.g - ground_color.b > 0.045:
		return 3
	if ground_color.r - ground_color.g > 0.018 and ground_color.g - ground_color.b > 0.015:
		return 2

	# Any clearly green surface can support normal green woodland.
	if ground_color.g - ground_color.r > 0.018 and ground_color.g - ground_color.b > 0.018:
		return 1

	# Grey exposed rock and shoreline/water-coloured surfaces stay clear.
	return -1

func _tree_position_is_clear(x: float, z: float) -> bool:
	# Keep trees inside the island, but do not erase broad green areas near coasts.
	if _island_edge(x / HALF_WORLD, z / HALF_WORLD) >= 0.0:
		return false

	# Exclude only the actual lake surface plus a narrow shoreline margin.
	# The former fixed 175m circle removed trees from large areas of valid land.
	var lake_centers: Array[Vector2] = [
		Vector2(-1225.0, -150.0),
		Vector2(-825.0, 725.0),
		Vector2(-325.0, 1025.0),
		Vector2(275.0, 125.0),
		Vector2(725.0, 525.0)
	]
	var lake_radii: Array[Vector2] = [
		Vector2(117.5, 80.0), Vector2(140.0, 87.5), Vector2(65.0, 47.5),
		Vector2(130.0, 95.0), Vector2(85.0, 62.5)
	]
	for i in range(lake_centers.size()):
		var offset := Vector2(x, z) - lake_centers[i]
		var normalized_distance := pow(offset.x / (lake_radii[i].x * 1.08), 2.0) + pow(offset.y / (lake_radii[i].y * 1.08), 2.0)
		if normalized_distance < 1.0:
			return false
	return true

func _tree_density_for_biome(x: float, z: float, biome: int) -> float:
	# Large density fields create recognizable forest regions instead of
	# independent random clumps in every terrain chunk.
	var variation := 0.5 + 0.25 * sin(x * 0.0048 + sin(z * 0.0031)) + 0.25 * cos(z * 0.0042 - x * 0.0027)
	match biome:
		0:
			# Sparse alpine woodland on lower snowy slopes; peaks stay open.
			var alpine_woods := maxf(
				_gaussian(x, z, -850.0, -1420.0, 760.0, 430.0),
				_gaussian(x, z, 520.0, -1370.0, 900.0, 420.0)
			)
			return clampf(0.16 + alpine_woods * 0.43 + variation * 0.08, 0.12, 0.70)
		1:
			# Three connected western woodland regions with softer edges.
			var western_forest := maxf(
				_gaussian(x, z, -1280.0, -360.0, 650.0, 520.0),
				maxf(
					_gaussian(x, z, -1190.0, 620.0, 720.0, 690.0),
					_gaussian(x, z, -610.0, 1190.0, 520.0, 470.0)
				)
			)
			return clampf(0.30 + western_forest * 0.58 + variation * 0.06, 0.26, 0.92)
		2:
			# Autumn transition groves between the green west and dry east.
			var autumn_groves := maxf(
				_gaussian(x, z, 620.0, 360.0, 650.0, 560.0),
				_gaussian(x, z, 420.0, 1160.0, 560.0, 470.0)
			)
			return clampf(0.08 + autumn_groves * 0.58 + variation * 0.08, 0.06, 0.78)
		3:
			# Widely spaced bare trees and small dry groves in the southeast.
			var dry_groves := maxf(
				_gaussian(x, z, 1220.0, 900.0, 720.0, 620.0),
				_gaussian(x, z, 1450.0, 250.0, 480.0, 650.0)
			)
			return clampf(0.07 + dry_groves * 0.34 + variation * 0.06, 0.05, 0.48)
	return 0.0

func _create_chunk_trees(chunk_root: Node3D, coord: Vector2i, lod_level: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(coord.x * 73856093 + coord.y * 19349663 + 918273)

	var trunk_positions: Array[Vector3] = []
	var trunk_scales: Array[float] = []
	var snow_positions: Array[Vector3] = []
	var snow_scales: Array[float] = []
	var green_positions: Array[Vector3] = []
	var green_scales: Array[float] = []
	var autumn_positions: Array[Vector3] = []
	var autumn_scales: Array[float] = []
	var bare_positions: Array[Vector3] = []
	var bare_scales: Array[float] = []
	var counts: Array[int] = [0, 0, 0, 0]
	# Per-chunk caps keep the mobile workload predictable while the density
	# fields determine where the actual forest regions grow.
	var limits: Array[int] = [16, 30, 22, 12]
	var origin_x := -HALF_WORLD + float(coord.x) * CHUNK_SIZE
	var origin_z := -HALF_WORLD + float(coord.y) * CHUNK_SIZE
	var snow_crown_mesh: ArrayMesh = tree_snow_crown_mesh
	var green_crown_mesh: ArrayMesh = tree_green_crown_mesh
	var autumn_crown_mesh: ArrayMesh = tree_autumn_crown_mesh
	if lod_level == 1:
		snow_crown_mesh = tree_snow_crown_medium_mesh
		green_crown_mesh = tree_green_crown_medium_mesh
		autumn_crown_mesh = tree_autumn_crown_medium_mesh
	elif lod_level >= 2:
		snow_crown_mesh = tree_snow_crown_far_mesh
		green_crown_mesh = tree_green_crown_far_mesh
		autumn_crown_mesh = tree_autumn_crown_far_mesh

	# Jittered 7x7 sampling gives even local spacing. A large-scale density
	# field then forms coherent woods, clearings and transition groves.
	const GRID_SIDE: int = 7
	var cell_size: float = CHUNK_SIZE / float(GRID_SIDE)
	for grid_z in range(GRID_SIDE):
		for grid_x in range(GRID_SIDE):
			var x := origin_x + (float(grid_x) + rng.randf_range(0.18, 0.82)) * cell_size
			var z := origin_z + (float(grid_z) + rng.randf_range(0.18, 0.82)) * cell_size
			var height := _height_at(x, z)
			var biome := _tree_biome(x, z, height)
			if biome < 0 or counts[biome] >= limits[biome]:
				continue
			if not _tree_position_is_clear(x, z):
				continue
			var density := _tree_density_for_biome(x, z, biome)
			if rng.randf() > density:
				continue

			var scale_value := rng.randf_range(0.78, 1.28)
			var local_position := Vector3(x - origin_x, height, z - origin_z)
			trunk_positions.append(local_position)
			trunk_scales.append(scale_value)
			match biome:
				0:
					snow_positions.append(local_position)
					snow_scales.append(scale_value)
				1:
					green_positions.append(local_position)
					green_scales.append(scale_value)
				2:
					autumn_positions.append(local_position)
					autumn_scales.append(scale_value)
				3:
					bare_positions.append(local_position)
					bare_scales.append(scale_value)
			counts[biome] += 1

	if not trunk_positions.is_empty():
		_add_tree_multimesh(chunk_root, "Tree_Trunks", tree_trunk_mesh, trunk_positions, trunk_scales, 3.6, tree_trunk_material, Vector3(1.0, 1.0, 1.0))
	if not snow_positions.is_empty():
		_add_tree_multimesh(chunk_root, "Snow_Tree_Branches", tree_branch_mesh, snow_positions, snow_scales, 0.0, tree_branch_material, Vector3(1.0, 1.0, 1.0))
		_add_tree_multimesh(chunk_root, "Snow_Tree_Crowns", snow_crown_mesh, snow_positions, snow_scales, 5.2, tree_snow_material, Vector3(3.2, 4.4, 3.2))
	if not green_positions.is_empty():
		_add_tree_multimesh(chunk_root, "Summer_Tree_Branches", tree_branch_mesh, green_positions, green_scales, 0.0, tree_branch_material, Vector3(1.0, 1.0, 1.0))
		_add_tree_multimesh(chunk_root, "Summer_Tree_Crowns", green_crown_mesh, green_positions, green_scales, 5.2, tree_green_material, Vector3(3.3, 4.5, 3.3))
	if not autumn_positions.is_empty():
		_add_tree_multimesh(chunk_root, "Autumn_Tree_Branches", tree_branch_mesh, autumn_positions, autumn_scales, 0.0, tree_branch_material, Vector3(1.0, 1.0, 1.0))
		_add_tree_multimesh(chunk_root, "Autumn_Tree_Crowns", autumn_crown_mesh, autumn_positions, autumn_scales, 5.2, tree_autumn_material, Vector3(3.2, 4.4, 3.2))
	if not bare_positions.is_empty():
		_add_tree_multimesh(chunk_root, "Bare_Tree_Branches", tree_bare_branch_mesh, bare_positions, bare_scales, 3.6, tree_bare_material, Vector3(1.0, 1.0, 1.0))

	print("[LastIsland] FOLIAGE chunk=", coord, " biome_tree_counts=", counts, " lod=", lod_level)

func _add_tree_multimesh(parent: Node3D, node_name: String, mesh: Mesh, positions: Array[Vector3], scales: Array[float], y_offset: float, material: Material, shape_scale: Vector3) -> void:
	if positions.is_empty():
		return
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = mesh
	multi.instance_count = positions.size()
	for i in range(positions.size()):
		var tree_scale := scales[i]
		var yaw := float(i) * 2.399963
		# Double the complete tree silhouette around its ground contact:
		# trunk, branches and crowns all grow together without sinking into terrain.
		var size_multiplier: float = 2.0
		var basis := Basis(Vector3.UP, yaw).scaled(Vector3(
			shape_scale.x * tree_scale * size_multiplier,
			shape_scale.y * tree_scale * size_multiplier,
			shape_scale.z * tree_scale * size_multiplier
		))
		multi.set_instance_transform(i, Transform3D(
			basis,
			positions[i] + Vector3(0.0, y_offset * tree_scale * size_multiplier, 0.0)
		))
	var instance := MultiMeshInstance3D.new()
	instance.name = node_name
	instance.multimesh = multi
	instance.material_override = material
	parent.add_child(instance)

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
	# Uniformly scale the authored 8 km terrain layout down to the new 4 km island.
	var source_x: float = x * 2.0
	var source_z: float = z * 2.0
	var nx := source_x / 4000.0
	var nz := source_z / 4000.0
	var edge := _island_edge(nx, nz)
	var land_mask := _smooth01((1.0 - edge) / 0.16)
	var coast_drop: float = lerpf(-34.0, 0.0, land_mask)

	var broad_hills := 34.0 * sin(nx * 5.4 + 0.6) * cos(nz * 4.7 - 0.3)
	broad_hills += 22.0 * sin(nx * 9.1 + nz * 3.7) * cos(nz * 8.0)
	var fine_relief := 7.0 * sin(nx * 23.0 + nz * 17.0) * cos(nz * 19.0 - nx * 8.0)

	# North alpine belt and central highlands.
	var north := _gaussian(source_x, source_z, 250.0, -2650.0, 1900.0, 900.0)
	var north_west_peak := _gaussian(source_x, source_z, -1050.0, -2850.0, 850.0, 650.0)
	var north_east_peak := _gaussian(source_x, source_z, 1550.0, -2500.0, 950.0, 720.0)
	var central_ridge := _gaussian(source_x, source_z, 250.0, -450.0, 1750.0, 1250.0)
	var ridge_line := 95.0 * exp(-pow((z + 500.0 + 0.18 * x) / 520.0, 2.0)) * exp(-pow(source_x / 2600.0, 4.0))
	var mountains := north * 720.0 + north_west_peak * 430.0 + north_east_peak * 390.0 + central_ridge * 370.0 + ridge_line

	# Lower, rolling forested west and drier southeast plateau.
	var west_hills := 65.0 * _gaussian(source_x, source_z, -2450.0, 250.0, 1700.0, 2400.0)
	var southeast_uplift := 105.0 * _gaussian(source_x, source_z, 2050.0, 2150.0, 1850.0, 1450.0)
	var lake_basins := 145.0 * _gaussian(source_x, source_z, -2450.0, -300.0, 360.0, 250.0)
	lake_basins += 155.0 * _gaussian(source_x, source_z, -1650.0, 1450.0, 430.0, 270.0)
	lake_basins += 110.0 * _gaussian(source_x, source_z, -650.0, 2050.0, 210.0, 145.0)
	lake_basins += 410.0 * _gaussian(source_x, source_z, 550.0, 250.0, 390.0, 280.0)
	lake_basins += 170.0 * _gaussian(source_x, source_z, 1450.0, 1050.0, 260.0, 190.0)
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

func _create_chunk_lakes(chunk_root: Node3D, coord: Vector2i) -> void:
	# Lakes are attached only to the terrain chunk containing their centre.
	# This prevents all five water meshes from being created globally at startup.
	var lake_data: Array[Vector3] = [
		Vector3(-1225.0, 0.0, -150.0),
		Vector3(-825.0, 0.0, 725.0),
		Vector3(-325.0, 0.0, 1025.0),
		Vector3(275.0, 0.0, 125.0),
		Vector3(725.0, 0.0, 525.0)
	]
	var sizes: Array[Vector2] = [
		Vector2(235.0, 160.0), Vector2(280.0, 175.0), Vector2(130.0, 95.0),
		Vector2(260.0, 190.0), Vector2(170.0, 125.0)
	]
	var chunk_origin_x := -HALF_WORLD + float(coord.x) * CHUNK_SIZE
	var chunk_origin_z := -HALF_WORLD + float(coord.y) * CHUNK_SIZE
	var water := StandardMaterial3D.new()
	water.albedo_color = Color(0.025, 0.19, 0.23)
	water.roughness = 0.18
	water.metallic = 0.12
	water.cull_mode = BaseMaterial3D.CULL_DISABLED
	for i in range(lake_data.size()):
		var lake_coord := _world_to_chunk(Vector3(lake_data[i].x, 0.0, lake_data[i].z))
		if lake_coord != coord:
			continue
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
		lake.position = Vector3(lake_data[i].x - chunk_origin_x, _height_at(lake_data[i].x, lake_data[i].z) + 4.0, lake_data[i].z - chunk_origin_z)
		lake.material_override = water
		chunk_root.add_child(lake)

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
	player.position = spawn_position
	add_child(player)
	player_node = player

func _choose_random_spawn_position() -> Vector3:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var previous := player_node.global_position if is_instance_valid(player_node) else Vector3(99999.0, 0.0, 99999.0)
	var candidates: Array[Vector3] = []
	var distant_candidates: Array[Vector3] = []
	var fallback := Vector3.ZERO

	# Sample the whole island, including foothills and lower mountain slopes.
	# The old 28..470m limit rejected most highland and northern terrain,
	# which caused repeated spawns in the same small region.
	for attempt in range(900):
		var x := rng.randf_range(-HALF_WORLD + 140.0, HALF_WORLD - 140.0)
		var z := rng.randf_range(-HALF_WORLD + 140.0, HALF_WORLD - 140.0)
		if _island_edge(x / HALF_WORLD, z / HALF_WORLD) > -0.035:
			continue
		var height := _height_at(x, z)
		if height < 12.0 or height > 900.0:
			continue
		if not _is_spawn_clear_of_lakes(x, z):
			continue

		# Reject cliffs and very steep slopes so the player does not spawn
		# halfway inside a slope or slide immediately after appearing.
		var step := 18.0
		var slope_x := absf(_height_at(x + step, z) - _height_at(x - step, z)) / (step * 2.0)
		var slope_z := absf(_height_at(x, z + step) - _height_at(x, z - step)) / (step * 2.0)
		if maxf(slope_x, slope_z) > 0.62:
			continue

		var candidate := Vector3(x, height + 2.5, z)
		fallback = candidate
		candidates.append(candidate)
		if Vector2(x - previous.x, z - previous.z).length() >= 1100.0:
			distant_candidates.append(candidate)
		# Stop once we have a broad choice pool. 12,000 samples made every
		# startup/respawn perform tens of thousands of expensive height queries.
		if distant_candidates.size() >= 48 and candidates.size() >= 80:
			break

	# Pick randomly from a broad candidate pool instead of returning the first
	# acceptable random point. This spreads successive respawns across the map.
	if not distant_candidates.is_empty():
		return distant_candidates[rng.randi_range(0, distant_candidates.size() - 1)]
	if not candidates.is_empty():
		return candidates[rng.randi_range(0, candidates.size() - 1)]
	if fallback != Vector3.ZERO:
		return fallback
	return Vector3(0.0, _height_at(0.0, 0.0) + 3.0, 0.0)

func _is_spawn_clear_of_lakes(x: float, z: float) -> bool:
	var lakes: Array[Vector4] = [
		Vector4(-1225.0, -150.0, 165.0, 112.0),
		Vector4(-825.0, 725.0, 196.0, 123.0),
		Vector4(-325.0, 1025.0, 91.0, 67.0),
		Vector4(275.0, 125.0, 182.0, 133.0),
		Vector4(725.0, 525.0, 119.0, 88.0)
	]
	for lake in lakes:
		var dx := (x - lake.x) / lake.z
		var dz := (z - lake.y) / lake.w
		if dx * dx + dz * dz < 2.0:
			return false
	return true

func _ensure_spawn_collision(center: Vector2i) -> void:
	for key in loaded_chunks.keys():
		var coord: Vector2i = key
		var chunk_root: Node3D = loaded_chunks[coord]
		if not is_instance_valid(chunk_root):
			continue
		var near_spawn := maxi(abs(coord.x - center.x), abs(coord.y - center.y)) <= 1
		var collision := chunk_root.get_node_or_null("TerrainCollision")
		if near_spawn and collision == null:
			_add_chunk_collision(chunk_root, coord)
		elif not near_spawn and collision != null:
			collision.queue_free()

func respawn_explorer() -> void:
	if streaming_busy or not is_instance_valid(player_node):
		return
	streaming_busy = true
	var target := _choose_random_spawn_position()
	var center := _world_to_chunk(target)
	# Only the destination chunk is required to respawn safely.
	if not loaded_chunks.has(center):
		await _create_terrain_chunk(center)
	_ensure_spawn_collision(center)
	if player_node.has_method("respawn_at"):
		player_node.call("respawn_at", target)
	else:
		player_node.global_position = target
		player_node.velocity = Vector3.ZERO
	last_player_chunk = center
	streaming_busy = false
	call_deferred("_update_streamed_chunks", center)

func _gaussian(x: float, z: float, cx: float, cz: float, sx: float, sz: float) -> float:
	return exp(-0.5 * (pow((x - cx) / sx, 2.0) + pow((z - cz) / sz, 2.0)))

func _smooth01(value: float) -> float:
	var t: float = clampf(value, 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


