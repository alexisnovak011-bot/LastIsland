extends Node3D
## First geography blockout for LastIsland.
## World dimensions: 8,000 x 8,000 metres. This is a prototype generator,
## intentionally kept separate from future chunk streaming and player systems.

const WORLD_SIZE: float = 8000.0
const GRID_CELLS: int = 256
const HALF_WORLD: float = WORLD_SIZE * 0.5
const SEA_LEVEL: float = 0.0

# River corridors are cut into the same height field used by visible terrain
# and collision. Wide, shallow banks survive the 31.25 m terrain grid.
const RIVER_CUT_RADIUS: float = 34.0
const RIVER_CUT_DEPTH: float = 7.0
const WESTERN_RIVER_POINTS = [
	Vector2(-3200.0, -1900.0), Vector2(-2950.0, -1250.0),
	Vector2(-2700.0, -700.0), Vector2(-2450.0, -300.0),
	Vector2(-2200.0, 250.0), Vector2(-1900.0, 850.0),
	Vector2(-1650.0, 1450.0), Vector2(-1150.0, 1950.0),
	Vector2(-650.0, 2550.0), Vector2(-300.0, 3300.0)
]
const CENTRAL_RIVER_POINTS = [
	Vector2(350.0, -1900.0), Vector2(180.0, -1250.0),
	Vector2(80.0, -650.0), Vector2(220.0, 50.0),
	Vector2(500.0, 700.0), Vector2(850.0, 1350.0),
	Vector2(1150.0, 2050.0), Vector2(1450.0, 2850.0)
]

var terrain_mesh: ArrayMesh
var terrain_material: StandardMaterial3D

func _ready() -> void:
	_build_environment()
	_build_ocean()
	_build_terrain()
	_build_lakes()
	_build_rivers()
	_build_roads()
	_build_forest_sample()
	_spawn_explorer()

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
	sun.shadow_enabled = true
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

func _build_terrain() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var map_size: int = GRID_CELLS + 1
	for z in range(map_size):
		for x in range(map_size):
			var p := _grid_point(x, z)
			var h := _height_at(p.x, p.y)
			st.set_color(_terrain_color(p.x, p.y, h))
			st.add_vertex(Vector3(p.x, h, p.y))
	for z in range(GRID_CELLS):
		for x in range(GRID_CELLS):
			var a := z * map_size + x
			var b := a + 1
			var c := a + map_size
			var d := c + 1
			st.add_index(a)
			st.add_index(c)
			st.add_index(b)
			st.add_index(b)
			st.add_index(c)
			st.add_index(d)
	st.generate_normals()
	terrain_mesh = st.commit()

	terrain_material = StandardMaterial3D.new()
	terrain_material.vertex_color_use_as_albedo = true
	terrain_material.roughness = 0.96
	terrain_material.metallic = 0.0
	terrain_material.cull_mode = BaseMaterial3D.CULL_DISABLED

	var terrain := MeshInstance3D.new()
	terrain.name = "Terrain_Blockout_8km"
	terrain.mesh = terrain_mesh
	terrain.material_override = terrain_material
	add_child(terrain)

	# Chunked static triangle collision. Each small collider is built from
	# exactly the same height function as the visible terrain. This avoids
	# large-world heightmap scaling/precision edge cases on mobile physics.
	_build_terrain_collision_chunks()

	# Emergency catch floor far below the island; not used as walkable ground.
	var safety_body := StaticBody3D.new()
	safety_body.name = "WorldSafetyFloor"
	safety_body.collision_layer = 1
	safety_body.collision_mask = 1
	var safety_shape := CollisionShape3D.new()
	var safety_box := BoxShape3D.new()
	safety_box.size = Vector3(WORLD_SIZE * 2.0, 4.0, WORLD_SIZE * 2.0)
	safety_shape.shape = safety_box
	safety_shape.position.y = -62.0
	safety_body.add_child(safety_shape)
	add_child(safety_body)

func _build_terrain_collision_chunks() -> void:
	var chunks_per_axis: int = 8
	var cells_per_chunk: int = GRID_CELLS / chunks_per_axis
	var cell_size: float = WORLD_SIZE / float(GRID_CELLS)
	for chunk_z in range(chunks_per_axis):
		for chunk_x in range(chunks_per_axis):
			var origin_x: float = -HALF_WORLD + float(chunk_x * cells_per_chunk) * cell_size
			var origin_z: float = -HALF_WORLD + float(chunk_z * cells_per_chunk) * cell_size
			var tool := SurfaceTool.new()
			tool.begin(Mesh.PRIMITIVE_TRIANGLES)
			for local_z in range(cells_per_chunk + 1):
				for local_x in range(cells_per_chunk + 1):
					var world_x: float = origin_x + float(local_x) * cell_size
					var world_z: float = origin_z + float(local_z) * cell_size
					tool.add_vertex(Vector3(world_x - origin_x, _height_at(world_x, world_z), world_z - origin_z))
			for local_z in range(cells_per_chunk):
				for local_x in range(cells_per_chunk):
					var row: int = cells_per_chunk + 1
					var v0: int = local_z * row + local_x
					var v1: int = v0 + 1
					var v2: int = v0 + row
					var v3: int = v2 + 1
					tool.add_index(v0)
					tool.add_index(v2)
					tool.add_index(v1)
					tool.add_index(v1)
					tool.add_index(v2)
					tool.add_index(v3)
			tool.generate_normals()
			var chunk_mesh: ArrayMesh = tool.commit()
			var chunk_body := StaticBody3D.new()
			chunk_body.name = "TerrainCollision_%02d_%02d" % [chunk_x, chunk_z]
			chunk_body.position = Vector3(origin_x, 0.0, origin_z)
			chunk_body.collision_layer = 1
			chunk_body.collision_mask = 1
			var chunk_shape := CollisionShape3D.new()
			var terrain_collision: ConcavePolygonShape3D = chunk_mesh.create_trimesh_shape()
			# Accept contacts from either side so mobile physics cannot miss the
			# walkable surface because of triangle winding/back-face edge cases.
			terrain_collision.backface_collision = true
			chunk_shape.shape = terrain_collision
			chunk_body.add_child(chunk_shape)
			add_child(chunk_body)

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

func _height_at(x: float, z: float) -> float:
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
	return terrain_height - _river_cut_depth(x, z)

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
	# Simple water discs mark future lake basins. Detailed shore geometry comes later.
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
	for i in range(lake_data.size()):
		var lake := MeshInstance3D.new()
		lake.name = "Lake_%02d" % (i + 1)
		var plane := PlaneMesh.new()
		plane.size = sizes[i]
		lake.mesh = plane
		lake.position = Vector3(lake_data[i].x, _height_at(lake_data[i].x, lake_data[i].z) + 4.0, lake_data[i].z)
		var water := StandardMaterial3D.new()
		water.albedo_color = Color(0.025, 0.19, 0.23)
		water.roughness = 0.18
		water.metallic = 0.12
		water.cull_mode = BaseMaterial3D.CULL_DISABLED
		lake.material_override = water
		add_child(lake)

func _build_rivers() -> void:
	# Water ribbons follow the same smoothed centerlines as the carved channels.
	_build_river("Western_River", WESTERN_RIVER_POINTS, 17.0)
	_build_river("Central_River", CENTRAL_RIVER_POINTS, 14.0)

func _build_river(river_name: String, points: Array, water_width: float) -> void:
	var samples: PackedVector2Array = _sample_spline(points, 6.0)
	if samples.size() < 2:
		return

	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half_water: float = water_width * 0.5
	for i in range(samples.size()):
		var previous: Vector2 = samples[maxi(i - 1, 0)]
		var next_point: Vector2 = samples[mini(i + 1, samples.size() - 1)]
		var tangent: Vector2 = (next_point - previous).normalized()
		if tangent.length_squared() < 0.001:
			continue
		var side := Vector2(-tangent.y, tangent.x)
		var center: Vector2 = samples[i]
		var water_y: float = _terrain_surface_height(center.x, center.y) + 5.0
		var left: Vector2 = center + side * half_water
		var right: Vector2 = center - side * half_water
		tool.set_color(Color(0.035, 0.25, 0.32))
		tool.add_vertex(Vector3(left.x, water_y, left.y))
		tool.add_vertex(Vector3(right.x, water_y, right.y))

	for i in range(samples.size() - 1):
		var a: int = i * 2
		var b: int = (i + 1) * 2
		tool.add_index(a)
		tool.add_index(b)
		tool.add_index(a + 1)
		tool.add_index(a + 1)
		tool.add_index(b)
		tool.add_index(b + 1)

	tool.generate_normals()
	var river_mesh: ArrayMesh = tool.commit()
	var river := MeshInstance3D.new()
	river.name = river_name
	river.mesh = river_mesh
	var water := StandardMaterial3D.new()
	water.albedo_color = Color(0.035, 0.25, 0.32, 0.94)
	water.roughness = 0.16
	water.metallic = 0.06
	water.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	water.cull_mode = BaseMaterial3D.CULL_DISABLED
	river.material_override = water
	add_child(river)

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
		var basis := Basis(Vector3.UP, yaw).scaled(Vector3.ONE * scale_value)
		trunks.set_instance_transform(i, Transform3D(basis, pos + Vector3(0.0, 2.6 * scale_value, 0.0)))
		crowns.set_instance_transform(i, Transform3D(basis, pos + Vector3(0.0, 8.0 * scale_value, 0.0)))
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
	player.set_script(explorer_script)
	# Start on the western lowlands, safely above the generated terrain collider.
	var spawn_x: float = -2300.0
	var spawn_z: float = 700.0
	player.position = Vector3(spawn_x, _height_at(spawn_x, spawn_z) + 12.0, spawn_z)
	add_child(player)

func _gaussian(x: float, z: float, cx: float, cz: float, sx: float, sz: float) -> float:
	return exp(-0.5 * (pow((x - cx) / sx, 2.0) + pow((z - cz) / sz, 2.0)))

func _smooth01(value: float) -> float:
	var t: float = clampf(value, 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


func _build_roads() -> void:
	# Four connected road corridors reproduce the reference island layout:
	# a west-to-east trunk, a northern alpine pass, a southern loop and
	# a central mountain connector. Settlements are intentionally omitted.
	_build_road("Road_West_East", [
		Vector2(-3000.0, -800.0), Vector2(-2700.0, -250.0),
		Vector2(-2450.0, 350.0), Vector2(-2500.0, 950.0),
		Vector2(-2200.0, 1450.0), Vector2(-1700.0, 1850.0),
		Vector2(-1100.0, 1850.0), Vector2(-550.0, 1250.0),
		Vector2(0.0, 900.0), Vector2(650.0, 760.0),
		Vector2(1050.0, 800.0), Vector2(1550.0, 760.0),
		Vector2(2100.0, 850.0), Vector2(2700.0, 650.0),
		Vector2(3000.0, -100.0)
	], 13.0)

	_build_road("Road_Northern_Alpine_Pass", [
		Vector2(-2700.0, -900.0), Vector2(-2500.0, -1500.0),
		Vector2(-2100.0, -2050.0), Vector2(-1450.0, -2350.0),
		Vector2(-700.0, -2550.0), Vector2(100.0, -2650.0),
		Vector2(900.0, -2500.0), Vector2(1650.0, -2200.0),
		Vector2(2300.0, -1800.0), Vector2(2750.0, -1250.0)
	], 12.0)

	_build_road("Road_Southern_Coastal_Loop", [
		Vector2(-2500.0, 900.0), Vector2(-2800.0, 1500.0),
		Vector2(-2300.0, 2100.0), Vector2(-1600.0, 2500.0),
		Vector2(-800.0, 2750.0), Vector2(0.0, 2850.0),
		Vector2(800.0, 2750.0), Vector2(1600.0, 2450.0),
		Vector2(2300.0, 2050.0), Vector2(2700.0, 1500.0),
		Vector2(2500.0, 900.0)
	], 11.5)

	_build_road("Road_Central_Mountain_Connector", [
		Vector2(-1800.0, 1600.0), Vector2(-1450.0, 900.0),
		Vector2(-1050.0, 250.0), Vector2(-650.0, -350.0),
		Vector2(-100.0, -850.0), Vector2(500.0, -1200.0),
		Vector2(1100.0, -1300.0), Vector2(1700.0, -950.0),
		Vector2(2200.0, -400.0), Vector2(2600.0, 250.0)
	], 10.5)

func _build_road(road_name: String, control_points: Array[Vector2], road_width: float) -> void:
	var samples: PackedVector2Array = _sample_spline(control_points, 6.0)
	if samples.size() < 2:
		return

	var road_tool := SurfaceTool.new()
	road_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lateral_offsets: Array[float] = [
		-road_width * 0.5 - 3.2, -road_width * 0.5 - 2.0,
		-road_width * 0.5 - 1.0, -road_width * 0.5,
		-road_width * 0.30, 0.0, road_width * 0.30,
		road_width * 0.5, road_width * 0.5 + 1.0,
		road_width * 0.5 + 2.0, road_width * 0.5 + 3.2
	]
	var profile_lift: Array[float] = [
		0.16, 0.20, 0.24, 0.30, 0.38, 0.44, 0.38, 0.30, 0.24, 0.20, 0.16
	]
	var profile_colors: Array[Color] = [
		Color(0.29, 0.27, 0.23), Color(0.31, 0.29, 0.25),
		Color(0.25, 0.245, 0.22), Color(0.13, 0.14, 0.145),
		Color(0.105, 0.115, 0.12), Color(0.095, 0.105, 0.11),
		Color(0.105, 0.115, 0.12), Color(0.13, 0.14, 0.145),
		Color(0.25, 0.245, 0.22), Color(0.31, 0.29, 0.25),
		Color(0.29, 0.27, 0.23)
	]

	for i in range(samples.size()):
		var previous: Vector2 = samples[maxi(i - 1, 0)]
		var next_point: Vector2 = samples[mini(i + 1, samples.size() - 1)]
		var tangent: Vector2 = (next_point - previous).normalized()
		if tangent.length_squared() < 0.001:
			tangent = Vector2.RIGHT
		var side := Vector2(-tangent.y, tangent.x)
		var center: Vector2 = samples[i]
		for edge_index in range(lateral_offsets.size()):
			var point: Vector2 = center + side * lateral_offsets[edge_index]
			var ground_y: float = _terrain_surface_height(point.x, point.y)
			road_tool.set_color(profile_colors[edge_index])
			road_tool.add_vertex(Vector3(point.x, ground_y + profile_lift[edge_index], point.y))

	var ring_size: int = lateral_offsets.size()
	for i in range(samples.size() - 1):
		var a: int = i * ring_size
		var b: int = (i + 1) * ring_size
		for strip in range(ring_size - 1):
			var v0: int = a + strip
			var v1: int = v0 + 1
			var v2: int = b + strip
			var v3: int = v2 + 1
			road_tool.add_index(v0)
			road_tool.add_index(v2)
			road_tool.add_index(v1)
			road_tool.add_index(v1)
			road_tool.add_index(v2)
			road_tool.add_index(v3)

	road_tool.generate_normals()
	var road_mesh: ArrayMesh = road_tool.commit()
	var road_instance := MeshInstance3D.new()
	road_instance.name = road_name
	road_instance.mesh = road_mesh
	var road_material := StandardMaterial3D.new()
	road_material.vertex_color_use_as_albedo = true
	road_material.roughness = 0.94
	road_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	road_instance.material_override = road_material
	add_child(road_instance)

	var road_body := StaticBody3D.new()
	road_body.name = road_name + "_Collision"
	road_body.collision_layer = 1
	road_body.collision_mask = 1
	var road_shape := CollisionShape3D.new()
	var road_collision: ConcavePolygonShape3D = road_mesh.create_trimesh_shape()
	road_collision.backface_collision = true
	road_shape.shape = road_collision
	road_body.add_child(road_shape)
	add_child(road_body)
	_build_bridges_for_road(road_name, samples, road_width)

func _build_bridges_for_road(road_name: String, road_samples: PackedVector2Array, road_width: float) -> void:
	var streams: Array = [WESTERN_RIVER_POINTS, CENTRAL_RIVER_POINTS]
	for stream_index in range(streams.size()):
		var stream: Array = streams[stream_index]
		var first: int = -1
		var last: int = -1
		for i in range(road_samples.size()):
			if _distance_to_path(road_samples[i].x, road_samples[i].y, stream) < 38.0:
				if first < 0:
					first = i
				last = i
		if first < 0 or last - first < 1:
			continue
		var start_index: int = maxi(0, first - 5)
		var end_index: int = mini(road_samples.size() - 1, last + 5)
		_build_bridge_deck("%s_Bridge_%02d" % [road_name, stream_index + 1], road_samples, start_index, end_index, road_width)

func _build_bridge_deck(bridge_name: String, path: PackedVector2Array, start_index: int, end_index: int, road_width: float) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var deck_half: float = road_width * 0.5 + 2.4
	for i in range(start_index, end_index + 1):
		var previous: Vector2 = path[maxi(i - 1, start_index)]
		var next_point: Vector2 = path[mini(i + 1, end_index)]
		var tangent: Vector2 = (next_point - previous).normalized()
		if tangent.length_squared() < 0.001:
			continue
		var side := Vector2(-tangent.y, tangent.x)
		var center: Vector2 = path[i]
		var bank_left: float = _terrain_surface_height(center.x + side.x * 46.0, center.y + side.y * 46.0)
		var bank_right: float = _terrain_surface_height(center.x - side.x * 46.0, center.y - side.y * 46.0)
		var deck_y: float = maxf(bank_left, bank_right) + 1.35
		var left := Vector3(center.x + side.x * deck_half, deck_y, center.y + side.y * deck_half)
		var right := Vector3(center.x - side.x * deck_half, deck_y, center.y - side.y * deck_half)
		tool.add_vertex(left)
		tool.add_vertex(right)
	for i in range((end_index - start_index)):
		var a: int = i * 2
		var b: int = a + 2
		tool.add_index(a)
		tool.add_index(b)
		tool.add_index(a + 1)
		tool.add_index(a + 1)
		tool.add_index(b)
		tool.add_index(b + 1)
	tool.generate_normals()
	var deck_mesh: ArrayMesh = tool.commit()
	var deck := MeshInstance3D.new()
	deck.name = bridge_name
	deck.mesh = deck_mesh
	var deck_material := StandardMaterial3D.new()
	deck_material.albedo_color = Color(0.25, 0.27, 0.28)
	deck_material.roughness = 0.88
	deck_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	deck.material_override = deck_material
	add_child(deck)
	var bridge_body := StaticBody3D.new()
	bridge_body.name = bridge_name + "_Collision"
	var bridge_shape := CollisionShape3D.new()
	var bridge_collision: ConcavePolygonShape3D = deck_mesh.create_trimesh_shape()
	bridge_collision.backface_collision = true
	bridge_shape.shape = bridge_collision
	bridge_body.add_child(bridge_shape)
	add_child(bridge_body)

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
	# Return the exact triangle height used by the visible terrain and collider.
	var cell_size: float = WORLD_SIZE / float(GRID_CELLS)
	var grid_x: float = clampf((x + HALF_WORLD) / cell_size, 0.0, float(GRID_CELLS))
	var grid_z: float = clampf((z + HALF_WORLD) / cell_size, 0.0, float(GRID_CELLS))
	var ix: int = mini(int(floor(grid_x)), GRID_CELLS - 1)
	var iz: int = mini(int(floor(grid_z)), GRID_CELLS - 1)
	var u: float = grid_x - float(ix)
	var v: float = grid_z - float(iz)
	var x0: float = -HALF_WORLD + float(ix) * cell_size
	var z0: float = -HALF_WORLD + float(iz) * cell_size
	var h00: float = _height_at(x0, z0)
	var h10: float = _height_at(x0 + cell_size, z0)
	var h01: float = _height_at(x0, z0 + cell_size)
	var h11: float = _height_at(x0 + cell_size, z0 + cell_size)
	if u + v <= 1.0:
		return h00 * (1.0 - u - v) + h10 * u + h01 * v
	return h10 * (1.0 - v) + h01 * (1.0 - u) + h11 * (u + v - 1.0)

func _river_cut_depth(x: float, z: float) -> float:
	var west_distance: float = _distance_to_path(x, z, WESTERN_RIVER_POINTS)
	var central_distance: float = _distance_to_path(x, z, CENTRAL_RIVER_POINTS)
	var nearest: float = minf(west_distance, central_distance)
	var bank_factor: float = clampf(1.0 - nearest / RIVER_CUT_RADIUS, 0.0, 1.0)
	bank_factor = bank_factor * bank_factor * (3.0 - 2.0 * bank_factor)
	return RIVER_CUT_DEPTH * bank_factor

func _distance_to_path(x: float, z: float, points: Array) -> float:
	var position := Vector2(x, z)
	var nearest: float = INF
	for i in range(points.size() - 1):
		var a: Vector2 = points[i]
		var b: Vector2 = points[i + 1]
		var segment: Vector2 = b - a
		var denominator: float = maxf(segment.length_squared(), 0.001)
		var t: float = clampf((position - a).dot(segment) / denominator, 0.0, 1.0)
		nearest = minf(nearest, position.distance_to(a + segment * t))
	return nearest

func _catmull_rom(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, t: float) -> Vector2:
	var t2: float = t * t
	var t3: float = t2 * t
	return 0.5 * (
		(2.0 * p1)
		+ (-p0 + p2) * t
		+ (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2
		+ (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3
	)
