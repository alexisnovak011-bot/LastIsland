extends Node3D
## First geography blockout for LastIsland.
## World dimensions: 8,000 x 8,000 metres. This is a prototype generator,
## intentionally kept separate from future chunk streaming and player systems.

const WORLD_SIZE: float = 8000.0
const GRID_CELLS: int = 192
const HALF_WORLD: float = WORLD_SIZE * 0.5
const SEA_LEVEL: float = 0.0

var terrain_mesh: ArrayMesh
var terrain_material: StandardMaterial3D

func _ready() -> void:
	_build_environment()
	_build_ocean()
	_build_terrain()
	_build_lakes()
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
	for z in range(GRID_CELLS + 1):
		for x in range(GRID_CELLS + 1):
			var p := _grid_point(x, z)
			var h := _height_at(p.x, p.y)
			st.set_color(_terrain_color(p.x, p.y, h))
			st.add_vertex(Vector3(p.x, h, p.y))
	for z in range(GRID_CELLS):
		for x in range(GRID_CELLS):
			var a := z * (GRID_CELLS + 1) + x
			var b := a + 1
			var c := a + GRID_CELLS + 1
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

	var body := StaticBody3D.new()
	body.name = "TerrainCollision"
	body.collision_layer = 1
	body.collision_mask = 1
	var collision := CollisionShape3D.new()
	collision.name = "TerrainTrimeshShape"
	collision.shape = terrain_mesh.create_trimesh_shape()
	collision.disabled = false
	body.add_child(collision)
	add_child(body)

	# Emergency catch floor far below the island prevents an endless fall if a
	# device/driver fails to instantiate the generated terrain collision.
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

func _grid_point(x: int, z: int) -> Vector2:
	var step := WORLD_SIZE / float(GRID_CELLS)
	return Vector2(-HALF_WORLD + float(x) * step, -HALF_WORLD + float(z) * step)

func _island_edge(nx: float, nz: float) -> float:
	var angle := atan2(nz, nx)
	var distortion := 0.055 * sin(angle * 5.0 + 0.7) + 0.035 * sin(angle * 9.0 - 1.2) + 0.018 * sin(angle * 15.0)
	var x_scale := 0.94 + 0.035 * sin(angle * 3.0)
	var z_scale := 0.84 + 0.04 * cos(angle * 4.0)
	return sqrt(pow(nx / x_scale, 2.0) + pow(nz / z_scale, 2.0)) - distortion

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
	return lerp(coast_drop, interior, land_mask)

func _terrain_color(x: float, z: float, height: float) -> Color:
	var nx := x / HALF_WORLD
	var nz := z / HALF_WORLD
	var snow_zone := _smooth01((-nz - 0.22) * 2.5)
	var desert_zone := _smooth01((nx + nz * 0.35 - 0.52) * 2.0)
	var forest_zone := _smooth01((-nx + 0.18) * 2.0) * (1.0 - desert_zone) * (1.0 - snow_zone * 0.8)

	var forest := Color(0.105, 0.19, 0.105).lerp(Color(0.22, 0.29, 0.16), clamp(height / 260.0, 0.0, 1.0))
	var rock := Color(0.29, 0.30, 0.28)
	var snow := Color(0.79, 0.82, 0.82)
	var desert := Color(0.48, 0.36, 0.23)
	var base := Color(0.24, 0.29, 0.18).lerp(forest, forest_zone)
	base = base.lerp(rock, clamp((height - 260.0) / 300.0, 0.0, 0.78))
	base = base.lerp(snow, snow_zone * clamp((height - 220.0) / 260.0 + 0.35, 0.0, 1.0))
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

func _spawn_explorer() -> void:
	var explorer_script: Script = load("res://scripts/player/explorer_controller.gd")
	var player := CharacterBody3D.new()
	player.set_script(explorer_script)
	# Start on the western lowlands, away from the central mountain peaks.
	var spawn_x: float = -2300.0
	var spawn_z: float = 700.0
	# Spawn well above the sampled terrain; the CharacterBody settles onto the
	# trimesh on its first physics frames instead of starting intersecting it.
	player.position = Vector3(spawn_x, _height_at(spawn_x, spawn_z) + 18.0, spawn_z)
	add_child(player)

func _gaussian(x: float, z: float, cx: float, cz: float, sx: float, sz: float) -> float:
	return exp(-0.5 * (pow((x - cx) / sx, 2.0) + pow((z - cz) / sz, 2.0)))

func _smooth01(value: float) -> float:
	var t: float = clampf(value, 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)
