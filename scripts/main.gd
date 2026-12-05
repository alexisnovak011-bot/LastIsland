extends Node3D

const PlayerScript = preload("res://scripts/player.gd")
const HUDScript = preload("res://scripts/mobile_hud.gd")
const BuildingScript = preload("res://scripts/building_piece.gd")
const AVDirectorScript = preload("res://scripts/av_director.gd")
const NetworkSessionScript = preload("res://scripts/network_session.gd")
const ChunkStreamerScript = preload("res://scripts/world/island_chunk_streamer.gd")
const InfrastructureDetailPassScript = preload("res://scripts/world/infrastructure_detail_pass.gd")
const SeasonManagerScript = preload("res://scripts/world/season_manager.gd")
const SurvivalSystemScript = preload("res://scripts/survival/survival_system.gd")
const InventorySystemScript = preload("res://scripts/inventory/inventory_system.gd")
const CraftingSystemScript = preload("res://scripts/crafting/crafting_system.gd")
const ProgressionSystemScript = preload("res://scripts/progression/progression_system.gd")
const PerformanceManagerScript = preload("res://scripts/performance/mobile_performance_manager.gd")
const BiomeCatalogScript = preload("res://scripts/world/biome_catalog.gd")
const ScaleStandards = preload("res://scripts/world/model_scale_standards.gd")
const PineTreeFactoryScript = preload("res://scripts/world/pine_tree_factory.gd")
const WorldMapScript = preload("res://scripts/world/world_map_overlay.gd")
const LifeDirectorScript = preload("res://scripts/world/life_director.gd")
const VehicleControllerScript = preload("res://scripts/world/vehicle_controller.gd")

var player: Variant
var hud: Variant
var resources: Dictionary = {"wood": 0, "stone": 0, "berries": 0, "water": 0, "medkit": 0, "scrap": 0, "cloth": 0, "herbs": 0, "bandage": 0, "stone_axe": 0, "campfire": 0, "reinforced_wall": 0, "warm_jacket": 0, "rifle_ammo": 120, "pistol_ammo": 48, "shells": 20}
var built_count: int = 0
var day_time: float = 0.0
var game_over: bool = false
var resource_nodes: Array[Node3D] = []
var loot_containers: Array[Node3D] = []
var vehicles: Array[Node3D] = []
var network_session: Node
var weapon_definitions: Dictionary = {
	"rifle": {"name": "Штурмовая винтовка", "damage": 30.0, "interval": 0.105, "magazine": 30, "reserve_key": "rifle_ammo", "reload": 2.15, "range": 75.0},
	"pistol": {"name": "Пистолет", "damage": 22.0, "interval": 0.28, "magazine": 12, "reserve_key": "pistol_ammo", "reload": 1.45, "range": 45.0},
	"shotgun": {"name": "Дробовик", "damage": 13.0, "interval": 0.78, "magazine": 5, "reserve_key": "shells", "reload": 2.8, "range": 24.0}
}
var current_weapon: String = "rifle"
var magazine_ammo: int = 30
var magazine_ammo_by_weapon: Dictionary = {"rifle": 30, "pistol": 12, "shotgun": 5}
var reload_timer: float = 0.0
var is_reloading: bool = false
var weapon_fire_cooldown: float = 0.0
var build_rotation: float = 0.0
var hud_update_clock: float = 0.0
var world_rng: RandomNumberGenerator = RandomNumberGenerator.new()
var status_label: Label
var sun_light: DirectionalLight3D
var moon_light: DirectionalLight3D
var built_pieces: Array[Node3D] = []
var environment_node: WorldEnvironment
var av_director: Node3D
var weather_tint: Color = Color.WHITE
var weather_energy_multiplier: float = 1.0
var weather_tint_target: Color = Color.WHITE
var weather_energy_target: float = 1.0
var world_map: Control
var _material_cache: Dictionary = {}
var _architecture_material_cache: Dictionary = {}
var sky_material: ProceduralSkyMaterial
var road_lights: Array[OmniLight3D] = []
var road_segments: Array[Dictionary] = []
const DAY_LENGTH_SECONDS := 3600.0
const MAX_ROAD_LIGHTS := 64
var _pine_tree_mesh: ArrayMesh
var chunk_streamer: Node3D
var season_manager: Node
var survival_system: Node
var inventory_system: Node
var crafting_system: Node
var progression_system: Node
var performance_manager: Node
var life_director: Node
var campfires: Array[Node3D] = []
var current_biome_id: String = "meadow"
var weather_is_raining: bool = false

func _ready() -> void:
	# Fixed world seed keeps POI/resource placement consistent across LAN clients in this prototype.
	world_rng.seed = 8262026
	GameState.begin_session(world_rng.seed, self)
	_make_world()
	_create_gameplay_systems()
	_make_av_director()
	await _make_player()
	_make_hud()
	network_session = Node.new()
	network_session.name = "NetworkSession"
	network_session.set_script(NetworkSessionScript)
	add_child(network_session)
	network_session.call("setup", self, player)
	_spawn_resources()
	_make_life_director()
	_update_hud()

func _process(delta: float) -> void:
	if game_over:
		return
	if is_instance_valid(season_manager):
		var region_season := BiomeCatalogScript.season_at(player.global_position.x, player.global_position.z) if is_instance_valid(player) else "spring"
		season_manager.call("update_region", day_time, region_season, _biome_temperature_at_player())
	if is_instance_valid(survival_system):
		if is_instance_valid(inventory_system):
			var equipment_bonus: Dictionary = inventory_system.call("get_equipment_bonus")
			survival_system.set("insulation", float(equipment_bonus.get("insulation", 0.0)))
		survival_system.call("update_survival", delta, day_time, str(season_manager.get("season_id")), current_biome_id, float(season_manager.get("ambient_temperature")), weather_is_raining, _is_player_sheltered(), player)
	if is_instance_valid(crafting_system) and is_instance_valid(inventory_system):
		crafting_system.call("tick", delta, inventory_system)
		_sync_legacy_resources_from_inventory()
	weapon_fire_cooldown = maxf(0.0, weapon_fire_cooldown - delta)
	if is_reloading:
		reload_timer = maxf(0.0, reload_timer - delta)
		if reload_timer <= 0.0:
			_finish_reload()
	day_time += delta
	GameState.set_world_time(day_time)
	var weather_blend := 1.0 - exp(-delta * 0.42)
	weather_tint = weather_tint.lerp(weather_tint_target, weather_blend)
	weather_energy_multiplier = lerpf(weather_energy_multiplier, weather_energy_target, weather_blend)
	_update_day_night()
	if is_instance_valid(av_director):
		av_director.global_position = player.global_position
	if player.hunger <= 0.0 or player.thirst <= 0.0:
		player.take_damage(delta * 1.5)
	if player.health <= 0.0:
		_show_game_over()
	hud_update_clock += delta
	if hud and hud_update_clock >= 0.12:
		hud_update_clock = 0.0
		hud.set_stats(player.health, player.hunger, player.thirst, resources, int(day_time / DAY_LENGTH_SECONDS) + 1, magazine_ammo, int(weapon_definitions[current_weapon]["magazine"]), current_weapon, int(resources.get(str(weapon_definitions[current_weapon]["reserve_key"]), 0)), player.stamina)
		if hud.has_method("set_environment_status") and is_instance_valid(survival_system):
			hud.call("set_environment_status", str(GameState.current_season_id), current_biome_id, survival_system.call("get_status"), float(inventory_system.call("get_weight")) if is_instance_valid(inventory_system) else 0.0, int(progression_system.get("level")) if is_instance_valid(progression_system) else 1)

func _make_world() -> void:
	var env: WorldEnvironment = WorldEnvironment.new()
	env.name = "WorldEnvironment"
	var environment: Environment = Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = Sky.new()
	sky_material = ProceduralSkyMaterial.new()
	# Desaturated natural sky palette: deeper zenith, pale atmospheric horizon.
	sky_material.sky_top_color = Color(0.055, 0.115, 0.205)
	sky_material.sky_horizon_color = Color(0.49, 0.58, 0.63)
	sky_material.ground_bottom_color = Color(0.075, 0.085, 0.075)
	sky_material.ground_horizon_color = Color(0.34, 0.39, 0.36)
	sky_material.sun_angle_max = 12.0
	sky_material.sun_curve = 0.16
	environment.sky.sky_material = sky_material
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_energy = 0.72
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	# Compatibility renderer is retained for broad Android support. Screen-space effects
	# are intentionally avoided; surface detail comes from PBR textures and normal maps.
	environment.glow_enabled = false
	environment.fog_enabled = true
	environment.fog_light_color = Color(0.43, 0.49, 0.48)
	environment.fog_density = 0.00135
	environment.fog_sky_affect = 0.28
	environment.adjustment_enabled = true
	environment.adjustment_brightness = 0.99
	environment.adjustment_contrast = 1.10
	environment.adjustment_saturation = 0.94
	env.environment = environment
	environment_node = env
	add_child(env)

	sun_light = DirectionalLight3D.new()
	sun_light.rotation_degrees = Vector3(-48, -32, 0)
	sun_light.light_energy = 1.22
	sun_light.light_color = Color(1.0, 0.91, 0.80)
	sun_light.shadow_enabled = true
	sun_light.directional_shadow_max_distance = 96.0
	sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun_light.directional_shadow_split_1 = 0.08
	sun_light.directional_shadow_split_2 = 0.22
	sun_light.directional_shadow_split_3 = 0.48
	sun_light.shadow_bias = 0.035
	sun_light.shadow_normal_bias = 1.0
	sun_light.light_angular_distance = 1.15
	add_child(sun_light)

	moon_light = DirectionalLight3D.new()
	moon_light.name = "Cold Moonlight"
	moon_light.rotation_degrees = Vector3(18.0, 148.0, 0.0)
	moon_light.light_color = Color(0.43, 0.55, 0.78)
	moon_light.light_energy = 0.0
	moon_light.light_angular_distance = 2.5
	moon_light.shadow_enabled = false
	moon_light.visible = false
	add_child(moon_light)

	var ocean := MeshInstance3D.new()
	ocean.name = "Island Ocean"
	var ocean_mesh := PlaneMesh.new()
	ocean_mesh.size = Vector2(1200.0, 1200.0)
	ocean_mesh.subdivide_width = 96
	ocean_mesh.subdivide_depth = 96
	ocean.mesh = ocean_mesh
	ocean.position.y = -8.0
	var ocean_shader := load("res://assets/shaders/island_water.gdshader") as Shader
	if ocean_shader != null:
		var water_material := ShaderMaterial.new()
		water_material.shader = ocean_shader
		ocean.material_override = water_material
	add_child(ocean)
	_make_terrain_surface()
	_make_island_boundary_ring()
	# Scattered low-poly hills and ruined structures
	for i in range(34):
		var x: float = world_rng.randf_range(-43, 43)
		var z: float = world_rng.randf_range(-43, 43)
		if Vector2(x, z).length() < 7:
			continue
		var h: float = world_rng.randf_range(1.0, 4.5)
		var rock_ground := float(chunk_streamer.call("height_at", x, z))
		var rock: Node3D = _box(self, Vector3(x, rock_ground + h * 0.5, z), Vector3(world_rng.randf_range(2, 5), h, world_rng.randf_range(2, 5)), Color(0.38, 0.39, 0.34), true, "Ruin")
		rock.rotation.y = world_rng.randf_range(0, TAU)
	# A rusty shelter / landmark
	var bunker_ground := float(chunk_streamer.call("height_at", 8.0, -9.0))
	_box(self, Vector3(8, bunker_ground + 1.5, -9), Vector3(8, 3, 5), Color(0.34, 0.22, 0.15), true, "Abandoned bunker")
	_box(self, Vector3(8, bunker_ground + 3.2, -9), Vector3(8.5, 0.35, 5.5), Color(0.20, 0.22, 0.20), false, "Roof")
	for x in [-2.0, 2.0, 6.0, 10.0, 14.0, 18.0]:
		var tree_z := -20.0 + sin(x) * 4.0
		var tree_y := float(chunk_streamer.call("height_at", x, tree_z))
		_make_tree(Vector3(x, tree_y, tree_z))
	_make_ruin_details()
	_make_island_roads_and_landmarks()
	_spawn_world_assets()
	_spawn_island_pois()
	_spawn_major_infrastructure()
	InfrastructureDetailPassScript.apply(self, road_segments, chunk_streamer)
	_create_road_lamps()
	_make_grass_cover()


func _make_island_boundary_ring() -> void:
	var segments := 48
	var radius := 465.0
	var segment_length := TAU * radius / float(segments)
	for i in range(segments):
		var angle := TAU * float(i) / float(segments)
		var position := Vector3(cos(angle) * radius, 2.0, sin(angle) * radius)
		var boundary := StaticBody3D.new()
		boundary.name = "Invisible Island Boundary"
		boundary.position = position
		boundary.rotation.y = -angle
		var collision := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(2.5, 9.0, segment_length + 1.0)
		collision.shape = shape
		boundary.add_child(collision)
		add_child(boundary)

func _terrain_height(x: float, z: float) -> float:
	# Low-amplitude rolling terrain: visually breaks the flat test-map silhouette
	# while keeping existing POI and collision placement compatible.
	var broad := sin(x * 0.075 + z * 0.028) * 0.16 + cos(z * 0.082 - x * 0.035) * 0.13
	var ridge_a := exp(-((x + 31.0) * (x + 31.0) + (z + 28.0) * (z + 28.0)) / 250.0) * 0.48
	var ridge_b := exp(-((x - 34.0) * (x - 34.0) + (z - 31.0) * (z - 31.0)) / 210.0) * 0.40
	return broad + ridge_a + ridge_b

func _make_terrain_surface() -> void:
	chunk_streamer = Node3D.new()
	chunk_streamer.name = "IslandChunkStreamer"
	chunk_streamer.set_script(ChunkStreamerScript)
	add_child(chunk_streamer)

func _make_life_director() -> void:
    life_director = Node.new()
    life_director.name = "WorldLifeDirector"
    life_director.set_script(LifeDirectorScript)
    add_child(life_director)
    life_director.call("setup", self, player, chunk_streamer)

func _create_gameplay_systems() -> void:
	season_manager = SeasonManagerScript.new()
	season_manager.name = "SeasonManager"
	add_child(season_manager)
	season_manager.connect("season_changed", _on_season_changed)
	survival_system = SurvivalSystemScript.new()
	survival_system.name = "SurvivalSystem"
	add_child(survival_system)
	survival_system.connect("status_changed", _on_survival_status_changed)
	inventory_system = InventorySystemScript.new()
	inventory_system.name = "InventorySystem"
	add_child(inventory_system)
	inventory_system.connect("inventory_changed", _on_inventory_changed)
	crafting_system = CraftingSystemScript.new()
	crafting_system.name = "CraftingSystem"
	add_child(crafting_system)
	crafting_system.connect("recipe_completed", _on_recipe_completed)
	progression_system = ProgressionSystemScript.new()
	progression_system.name = "ProgressionSystem"
	add_child(progression_system)
	performance_manager = PerformanceManagerScript.new()
	performance_manager.name = "MobilePerformanceManager"
	add_child(performance_manager)
	performance_manager.connect("quality_changed", _on_quality_changed)
	for item_id in resources.keys():
		inventory_system.call("add_item", str(item_id), int(resources[item_id]))

func _on_survival_status_changed(data: Dictionary) -> void:
	EventBus.player_stats_changed.emit(data)

func _on_inventory_changed(items: Dictionary, weight: float) -> void:
	EventBus.player_stats_changed.emit({"inventory":items, "inventory_weight":weight})

func _on_recipe_completed(recipe_id: String, output_id: String, amount: int) -> void:
	# Crafting writes to InventorySystem; keep the legacy HUD/resource view in sync
	# so crafted items are immediately usable by older interaction handlers.
	_sync_legacy_resources_from_inventory()
	EventBus.recipe_crafted.emit(recipe_id, output_id, amount)
	if is_instance_valid(hud):
		hud.toast("Готово: %s ×%d" % [output_id, amount])
		_update_hud()
	if is_instance_valid(progression_system):
		progression_system.call("award", 6, "crafting:" + recipe_id)

func _on_quality_changed(tier: int) -> void:
	if is_instance_valid(chunk_streamer):
		chunk_streamer.call("set_quality_tier", tier)
	if is_instance_valid(sun_light):
		sun_light.shadow_enabled = tier >= 1

func _on_season_changed(season_id: String, ambient_temperature: float) -> void:
	var season_was := str(GameState.current_season_id)
	GameState.current_season_id = StringName(season_id)
	if season_was != season_id and is_instance_valid(chunk_streamer):
		chunk_streamer.call("set_season", season_id)
	EventBus.season_changed.emit(StringName(season_was), StringName(season_id), 1.0)

func _biome_temperature_at_player() -> float:
	if not is_instance_valid(player):
		return 0.0
	var x: float = player.global_position.x
	var z: float = player.global_position.z
	var height := float(chunk_streamer.call("height_at", x, z)) if is_instance_valid(chunk_streamer) else 0.0
	current_biome_id = BiomeCatalogScript.biome_at(x, z, height, Vector2(x, z).length())
	return float(BiomeCatalogScript.BIOMES[current_biome_id]["temperature"]) - 12.0

func _spawn_island_pois() -> void:
	# Eight persistent landmarks spread across the compact 1 km island.
	var poi_positions: Array[Vector3] = []
	for i in range(8):
		var angle := TAU * float(i) / 8.0 + 0.22
		var radius := 410.0 if i == 5 else 135.0 + float((i * 73) % 195)
		var px := 260.0 if i == 7 else cos(angle) * radius
		var pz := 130.0 if i == 7 else sin(angle) * radius
		var ground_y := float(chunk_streamer.call("height_at", px, pz))
		var base := Vector3(px, ground_y, pz)
		poi_positions.append(base)
		var landmark_name: String = ["Северное поселение", "Старая лесопилка", "Радиовышка", "Заброшенный склад", "Охотничий пост", "Старая железнодорожная станция", "Метеостанция", "Промышленный двор"][i]
		var building := Node3D.new()
		building.name = landmark_name
		building.position = base
		building.set_meta("poi_id", "poi_%02d" % i)
		add_child(building)
		var landmark_style := "residential"
		match i:
			1, 3, 5:
				landmark_style = "port"
			2, 6:
				landmark_style = "military"
			7:
				landmark_style = "refinery"
		_make_custom_building(building, Vector3.ZERO, Vector3(11.0, 4.2, 9.0), landmark_style, landmark_name)
		_set_site_visibility(building, 145.0)
		if i == 2 or i == 6:
			for level in range(4):
				_box(self, base + Vector3(-7.0, 2.0 + float(level) * 2.1, -3.0), Vector3(0.35, 4.0, 0.35), Color(0.20, 0.21, 0.19), true, "Radio tower leg")
			_box(self, base + Vector3(-7.0, 9.0, -3.0), Vector3(5.0, 0.25, 0.25), Color(0.20, 0.21, 0.19), true, "Radio antenna")
		var crate := _make_supply_crate(base + Vector3(7.5, 0.65, 5.5))
		crate.set_meta("poi_id", "poi_%02d_cache" % i)
		for barrel_index in range(2):
			_cylinder(self, base + Vector3(-6.5 + float(barrel_index) * 2.0, 0.65, 5.0), 0.48, 1.3, Color(0.34, 0.20, 0.13), true, "POI supply barrel")
		if i == 0:
			# Original village homes: varied footprints, custom walls, roofs and collision.
			_make_custom_building(self, Vector3(base.x - 13.0, base.y, base.z + 10.0), Vector3(8.5, 4.8, 7.5), "residential", "ЖИЛОЙ ДОМ")
			_make_custom_building(self, Vector3(base.x + 13.0, base.y, base.z - 9.0), Vector3(9.5, 5.2, 8.0), "residential", "ДОМ")
		if i == 5:
			# A compact abandoned rail stop with sleepers, steel rails and a platform.
			var platform_y := float(chunk_streamer.call("height_at", base.x - 5.0, base.z)) + 0.18
			_box(self, Vector3(base.x - 5.0, platform_y, base.z), Vector3(3.2, 0.36, 12.0), Color(0.34, 0.34, 0.29), true, "Abandoned station platform")
			for sleeper_index in range(14):
				var track_z := base.z - 18.0 + float(sleeper_index) * 2.7
				var sleeper_y := float(chunk_streamer.call("height_at", base.x, track_z)) + 0.10
				_box(self, Vector3(base.x, sleeper_y, track_z), Vector3(3.0, 0.16, 0.24), Color(0.25, 0.18, 0.12), false, "Railway sleeper")
				for rail_side in [-1.0, 1.0]:
					var rail_x: float = base.x + float(rail_side) * 1.0
					var rail_y := float(chunk_streamer.call("height_at", rail_x, track_z)) + 0.23
					_box(self, Vector3(rail_x, rail_y, track_z), Vector3(0.12, 0.22, 2.7), Color(0.29, 0.31, 0.30), false, "Rail steel")
	var road_surface := SurfaceTool.new()
	road_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for poi_position in poi_positions:
		var poi_direction := Vector2(poi_position.x, poi_position.z).normalized()
		# Stop outside the large site footprints; the access yards remain clear.
		var road_end := poi_direction * maxf(0.0, Vector2(poi_position.x, poi_position.z).length() - 48.0)
		_add_road_strip(road_surface, Vector2.ZERO, road_end)
	# A bypass loop links settlements while staying outside their building footprints.
	for road_index in range(7):
		var road_a := Vector2(poi_positions[road_index].x, poi_positions[road_index].z)
		var road_b := Vector2(poi_positions[(road_index + 1) % 7].x, poi_positions[(road_index + 1) % 7].z)
		var road_direction := (road_b - road_a).normalized()
		var road_a_gate := road_a + road_direction * 48.0
		var road_b_gate := road_b - road_direction * 48.0
		_add_road_strip(road_surface, road_a_gate, road_b_gate)
		# Short access links join each settlement's radial road to the bypass loop.
		var a_radial := road_a.normalized()
		var b_radial := road_b.normalized()
		_add_road_strip(road_surface, road_a - a_radial * 48.0, road_a_gate)
		_add_road_strip(road_surface, road_b - b_radial * 48.0, road_b_gate)
	# The eastern industrial complex joins the loop through two bypass connectors.
	var east_point := Vector2(poi_positions[7].x, poi_positions[7].z)
	var east_radial := east_point.normalized()
	for connected_index in [0, 1]:
		var connected_point := Vector2(poi_positions[connected_index].x, poi_positions[connected_index].z)
		var connector_direction := (connected_point - east_point).normalized()
		var east_gate := east_point + connector_direction * 48.0
		var connected_gate := connected_point - connector_direction * 48.0
		_add_road_strip(road_surface, east_gate, connected_gate)
		_add_road_strip(road_surface, east_point - east_radial * 48.0, east_gate)
		_add_road_strip(road_surface, connected_point - connected_point.normalized() * 48.0, connected_gate)
	road_surface.generate_normals()
	road_surface.generate_tangents()
	var road_mesh := road_surface.commit()
	road_mesh.surface_set_material(0, _mat(Color(0.22, 0.23, 0.21), "asphalt"))
	var road_body := StaticBody3D.new()
	road_body.name = "Island POI Roads"
	var road_instance := MeshInstance3D.new()
	road_instance.mesh = road_mesh
	road_body.add_child(road_instance)
	var road_collision := CollisionShape3D.new()
	road_collision.shape = road_mesh.create_trimesh_shape()
	road_body.add_child(road_collision)
	add_child(road_body)

func _add_road_strip(surface: SurfaceTool, start: Vector2, finish: Vector2) -> void:
	var direction := (finish - start).normalized()
	var segment_distance := start.distance_to(finish)
	if segment_distance > 1.0:
		road_segments.append({"start": start, "finish": finish})
	var side := Vector2(-direction.y, direction.x) * 2.4
	var distance := start.distance_to(finish)
	var segments := maxi(2, ceili(distance / 12.0))
	for segment in range(segments):
		var t0 := float(segment) / float(segments)
		var t1 := float(segment + 1) / float(segments)
		var center0 := start.lerp(finish, t0)
		var center1 := start.lerp(finish, t1)
		var left0 := center0 + side
		var right0 := center0 - side
		var left1 := center1 + side
		var right1 := center1 - side
		var y_left0 := float(chunk_streamer.call("height_at", left0.x, left0.y)) + 0.13
		var y_right0 := float(chunk_streamer.call("height_at", right0.x, right0.y)) + 0.13
		var y_left1 := float(chunk_streamer.call("height_at", left1.x, left1.y)) + 0.13
		var y_right1 := float(chunk_streamer.call("height_at", right1.x, right1.y)) + 0.13
		var a := Vector3(left0.x, y_left0, left0.y)
		var b := Vector3(left1.x, y_left1, left1.y)
		var c := Vector3(right0.x, y_right0, right0.y)
		var d := Vector3(right1.x, y_right1, right1.y)
		var middle0 := left0.lerp(right0, 0.5)
		var middle1 := left1.lerp(right1, 0.5)
		var middle_y0 := (y_left0 + y_right0) * 0.5
		var middle_y1 := (y_left1 + y_right1) * 0.5
		var m0 := Vector3(middle0.x, middle_y0, middle0.y)
		var m1 := Vector3(middle1.x, middle_y1, middle1.y)
		# Dusty shoulders fade into darker, wheel-worn asphalt in the middle.
		var edge_tint := Color(0.94, 0.88, 0.74)
		var center_tint := Color(0.76, 0.79, 0.77)
		# Left shoulder to road center.
		surface.set_color(edge_tint)
		surface.set_uv(Vector2(t0 * distance / 8.0, 0.0))
		surface.add_vertex(a)
		surface.set_color(edge_tint)
		surface.set_uv(Vector2(t1 * distance / 8.0, 0.0))
		surface.add_vertex(b)
		surface.set_color(center_tint)
		surface.set_uv(Vector2(t0 * distance / 8.0, 0.5))
		surface.add_vertex(m0)
		surface.set_color(center_tint)
		surface.set_uv(Vector2(t0 * distance / 8.0, 0.5))
		surface.add_vertex(m0)
		surface.set_color(edge_tint)
		surface.set_uv(Vector2(t1 * distance / 8.0, 0.0))
		surface.add_vertex(b)
		surface.set_color(center_tint)
		surface.set_uv(Vector2(t1 * distance / 8.0, 0.5))
		surface.add_vertex(m1)
		# Road center to the opposite dusty shoulder.
		surface.set_color(center_tint)
		surface.set_uv(Vector2(t0 * distance / 8.0, 0.5))
		surface.add_vertex(m0)
		surface.set_color(center_tint)
		surface.set_uv(Vector2(t1 * distance / 8.0, 0.5))
		surface.add_vertex(m1)
		surface.set_color(edge_tint)
		surface.set_uv(Vector2(t0 * distance / 8.0, 1.0))
		surface.add_vertex(c)
		surface.set_color(edge_tint)
		surface.set_uv(Vector2(t0 * distance / 8.0, 1.0))
		surface.add_vertex(c)
		surface.set_color(center_tint)
		surface.set_uv(Vector2(t1 * distance / 8.0, 0.5))
		surface.add_vertex(m1)
		surface.set_color(edge_tint)
		surface.set_uv(Vector2(t1 * distance / 8.0, 1.0))
		surface.add_vertex(d)


func _spawn_major_infrastructure() -> void:
	# Five large survival locations inspired by the functional POI structure of LDRS.
	# Positions reuse the existing landmark ring so the new campuses sit inside the
	# current playable island instead of stretching terrain or breaking spawn logic.
	var locations: Array[Vector3] = []
	for poi_index in [0, 2, 3, 5, 7]:
		var angle := TAU * float(poi_index) / 8.0 + 0.22
		var radius := 410.0 if poi_index == 5 else 135.0 + float((poi_index * 73) % 195)
		var px := 260.0 if poi_index == 7 else cos(angle) * radius
		var pz := 130.0 if poi_index == 7 else sin(angle) * radius
		var py := float(chunk_streamer.call("height_at", px, pz))
		locations.append(Vector3(px, py, pz))

	_build_coastal_city(locations[0])
	_build_military_checkpoint(locations[1])
	_build_bio_research_campus(locations[2])
	_build_harbor_logistics_port(locations[3])
	_build_oil_refinery(locations[4])
	print("[WorldInfrastructure] Five major locations, road network, shops and service areas created")


func _make_site_sign(parent: Node, local_position: Vector3, sign_text: String, sign_color: Color = Color(0.86, 0.82, 0.68)) -> void:
	var sign := Label3D.new()
	sign.text = sign_text
	sign.font_size = 48
	sign.pixel_size = 0.012
	sign.modulate = sign_color
	sign.outline_size = 8
	sign.outline_modulate = Color(0.055, 0.065, 0.06, 1.0)
	sign.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	sign.position = local_position
	parent.add_child(sign)


func _architecture_material(style: String) -> StandardMaterial3D:
	if _architecture_material_cache.has(style):
		return _architecture_material_cache[style] as StandardMaterial3D
	var base := Color(0.52, 0.49, 0.42)
	var roughness := 0.88
	var metallic := 0.0
	match style:
		"residential":
			base = Color(0.56, 0.49, 0.39)
			roughness = 0.94
		"commercial":
			base = Color(0.48, 0.39, 0.31)
			roughness = 0.91
		"military":
			base = Color(0.34, 0.39, 0.32)
			roughness = 0.9
		"laboratory":
			base = Color(0.57, 0.61, 0.57)
			roughness = 0.72
		"port":
			base = Color(0.31, 0.38, 0.39)
			roughness = 0.76
			metallic = 0.28
		"refinery":
			base = Color(0.38, 0.37, 0.32)
			roughness = 0.72
			metallic = 0.34
		"concrete":
			base = Color(0.43, 0.44, 0.41)
			roughness = 0.96
	var image := Image.create(96, 96, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = abs(hash(style)) + 8262026
	for y in range(96):
		for x in range(96):
			var noise := rng.randf_range(-0.045, 0.045)
			var seam := false
			if style == "port" or style == "refinery":
				seam = (x % 12) <= 1 or (y % 24) <= 1
			elif style == "residential" or style == "commercial":
				seam = (y % 16) <= 1 or ((x + (8 if (y % 32) < 16 else 0)) % 24) <= 1
			else:
				seam = (y % 24) <= 1 or (x % 32) <= 1
			var shade := 0.72 if seam else 1.0
			var pixel := Color(
				clampf(base.r * shade + noise, 0.0, 1.0),
				clampf(base.g * shade + noise, 0.0, 1.0),
				clampf(base.b * shade + noise, 0.0, 1.0),
				1.0
			)
			image.set_pixel(x, y, pixel)
	var material := StandardMaterial3D.new()
	material.albedo_texture = ImageTexture.create_from_image(image)
	material.roughness = roughness
	material.metallic = metallic
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	material.uv1_scale = Vector3(1.5, 1.5, 1.5)
	_architecture_material_cache[style] = material
	return material


func _architecture_box(parent: Node, local_position: Vector3, size: Vector3, material: Material, solid: bool, label: String) -> Node3D:
	var body: Node3D = StaticBody3D.new() if solid else Node3D.new()
	body.name = label
	body.position = local_position
	parent.add_child(body)
	var mesh_instance := MeshInstance3D.new()
	var box_mesh := BoxMesh.new()
	box_mesh.size = size
	mesh_instance.mesh = box_mesh
	mesh_instance.material_override = material
	body.add_child(mesh_instance)
	if solid:
		var collision := CollisionShape3D.new()
		var box_shape := BoxShape3D.new()
		box_shape.size = size
		collision.shape = box_shape
		body.add_child(collision)
	return body


func _make_custom_building(parent: Node, center: Vector3, size: Vector3, style: String, sign_text: String) -> Node3D:
	var width := maxf(size.x, 6.0)
	var height := maxf(size.y, 3.8)
	var depth := maxf(size.z, 6.0)
	var wall_material := _architecture_material(style)
	var trim_material := _mat(Color(0.20, 0.22, 0.21), "rusted_metal" if style == "port" or style == "refinery" else "concrete")
	var roof_material := _mat(Color(0.16, 0.18, 0.17), "rusted_metal" if style == "port" or style == "refinery" else "concrete")
	var glass_material := StandardMaterial3D.new()
	glass_material.albedo_color = Color(0.045, 0.105, 0.12, 0.92)
	glass_material.roughness = 0.19
	glass_material.metallic = 0.28
	glass_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var root := Node3D.new()
	root.name = "Original_" + sign_text.replace(" ", "_")
	root.position = center
	parent.add_child(root)
	# Concrete plinth and floor; all walls are independent colliders so doorways stay passable.
	_architecture_box(root, Vector3(0.0, 0.14, 0.0), Vector3(width + 0.45, 0.28, depth + 0.45), trim_material, true, "Building foundation")
	var thickness := 0.30
	_architecture_box(root, Vector3(-width * 0.5 + thickness * 0.5, height * 0.5, 0.0), Vector3(thickness, height, depth), wall_material, true, "Left structural wall")
	_architecture_box(root, Vector3(width * 0.5 - thickness * 0.5, height * 0.5, 0.0), Vector3(thickness, height, depth), wall_material, true, "Right structural wall")
	_architecture_box(root, Vector3(0.0, height * 0.5, -depth * 0.5 + thickness * 0.5), Vector3(width, height, thickness), wall_material, true, "Rear structural wall")
	var front_z := depth * 0.5 - thickness * 0.5
	var door_width := minf(2.2, width * 0.24)
	var side_width := (width - door_width) * 0.5
	_architecture_box(root, Vector3(-width * 0.5 + side_width * 0.5, height * 0.5, front_z), Vector3(side_width, height, thickness), wall_material, true, "Front left structural wall")
	_architecture_box(root, Vector3(width * 0.5 - side_width * 0.5, height * 0.5, front_z), Vector3(side_width, height, thickness), wall_material, true, "Front right structural wall")
	_architecture_box(root, Vector3(0.0, height - 0.38, front_z), Vector3(door_width, 0.76, thickness), wall_material, true, "Door lintel")
	# Recessed entrance, frame, threshold and a visible door leaf.
	_architecture_box(root, Vector3(0.0, 1.15, depth * 0.5 + 0.015), Vector3(door_width * 0.72, 2.3, 0.08), trim_material, false, "Entrance door")
	_architecture_box(root, Vector3(-door_width * 0.5, 1.2, depth * 0.5 + 0.08), Vector3(0.12, 2.5, 0.16), trim_material, false, "Door frame left")
	_architecture_box(root, Vector3(door_width * 0.5, 1.2, depth * 0.5 + 0.08), Vector3(0.12, 2.5, 0.16), trim_material, false, "Door frame right")
	_architecture_box(root, Vector3(0.0, 0.08, depth * 0.5 + 0.18), Vector3(door_width + 0.5, 0.16, 0.55), trim_material, false, "Entrance step")
	# Window frames and dark reflective glazing on front and side elevations.
	var window_width := minf(2.0, width * 0.18)
	for window_x in [-width * 0.28, width * 0.28]:
		_architecture_box(root, Vector3(window_x, height * 0.62, depth * 0.5 + 0.035), Vector3(window_width + 0.28, 1.42, 0.12), trim_material, false, "Window frame")
		_architecture_box(root, Vector3(window_x, height * 0.62, depth * 0.5 + 0.105), Vector3(window_width, 1.16, 0.035), glass_material, false, "Window glass")
		_architecture_box(root, Vector3(window_x, height * 0.62, depth * 0.5 + 0.13), Vector3(0.07, 1.16, 0.045), trim_material, false, "Window mullion")
	# Facade bands, corner protection, roof silhouette and rooftop equipment.
	_architecture_box(root, Vector3(0.0, 0.34, depth * 0.5 + 0.02), Vector3(width, 0.18, 0.12), trim_material, false, "Facade base course")
	_architecture_box(root, Vector3(0.0, height - 0.24, depth * 0.5 + 0.02), Vector3(width, 0.16, 0.12), trim_material, false, "Facade upper band")
	for corner_x in [-width * 0.5 + 0.12, width * 0.5 - 0.12]:
		_architecture_box(root, Vector3(corner_x, height * 0.5, depth * 0.5 + 0.025), Vector3(0.20, height, 0.20), trim_material, false, "Facade corner trim")
	if style == "residential":
		var left_roof := _architecture_box(root, Vector3(-width * 0.25, height + 0.42, 0.0), Vector3(width * 0.58, 0.22, depth + 0.65), roof_material, false, "Pitched roof left")
		left_roof.rotation.z = -0.42
		var right_roof := _architecture_box(root, Vector3(width * 0.25, height + 0.42, 0.0), Vector3(width * 0.58, 0.22, depth + 0.65), roof_material, false, "Pitched roof right")
		right_roof.rotation.z = 0.42
		_architecture_box(root, Vector3(0.0, height + 0.78, 0.0), Vector3(0.22, 0.22, depth + 0.72), trim_material, false, "Roof ridge")
	else:
		_architecture_box(root, Vector3(0.0, height + 0.18, 0.0), Vector3(width + 0.7, 0.36, depth + 0.7), roof_material, false, "Flat industrial roof")
		for roof_x in [-width * 0.5, width * 0.5]:
			_architecture_box(root, Vector3(roof_x, height + 0.48, 0.0), Vector3(0.28, 0.6, depth + 0.55), trim_material, false, "Roof parapet")
	# Industrial structures receive visible ventilation housings and service panels.
	if style == "laboratory" or style == "refinery" or style == "port":
		for vent_x in [-width * 0.28, width * 0.28]:
			_architecture_box(root, Vector3(vent_x, height + 0.72, -depth * 0.18), Vector3(1.1, 0.72, 0.9), trim_material, false, "Roof ventilation unit")
		_architecture_box(root, Vector3(width * 0.5 + 0.10, height * 0.55, -depth * 0.2), Vector3(0.12, 1.3, 1.0), trim_material, false, "External service panel")
	var sign := Label3D.new()
	sign.text = sign_text
	sign.font_size = 30
	sign.pixel_size = 0.009
	sign.modulate = Color(0.88, 0.83, 0.68)
	sign.outline_size = 6
	sign.outline_modulate = Color(0.04, 0.05, 0.045)
	sign.position = Vector3(0.0, height + (1.05 if style == "residential" else 0.72), depth * 0.5 + 0.24)
	root.add_child(sign)
	return root



func _make_site_hall(parent: Node, center: Vector3, size: Vector3, wall_color: Color, trim_color: Color, sign_text: String) -> Node3D:
	# Purpose-built solid facility hall: separate wall colliders preserve a usable entrance.
	var width: float = maxf(size.x, 6.0)
	var height: float = maxf(size.y, 3.8)
	var depth: float = maxf(size.z, 6.0)
	var root := Node3D.new()
	root.name = "FacilityHall_" + sign_text.replace(" ", "_")
	root.position = center
	parent.add_child(root)

	var wall_material := StandardMaterial3D.new()
	wall_material.albedo_color = wall_color
	wall_material.roughness = 0.88
	var trim_material := StandardMaterial3D.new()
	trim_material.albedo_color = trim_color
	trim_material.roughness = 0.82
	var glass_material := StandardMaterial3D.new()
	glass_material.albedo_color = Color(0.055, 0.105, 0.12)
	glass_material.roughness = 0.22
	glass_material.metallic = 0.18

	var thickness: float = 0.30
	var door_width: float = minf(2.2, width * 0.24)
	var side_width: float = (width - door_width) * 0.5
	_architecture_box(root, Vector3(0.0, 0.14, 0.0), Vector3(width + 0.5, 0.28, depth + 0.5), trim_material, true, "Hall concrete foundation")
	_architecture_box(root, Vector3(-width * 0.5 + thickness * 0.5, height * 0.5, 0.0), Vector3(thickness, height, depth), wall_material, true, "Hall left wall")
	_architecture_box(root, Vector3(width * 0.5 - thickness * 0.5, height * 0.5, 0.0), Vector3(thickness, height, depth), wall_material, true, "Hall right wall")
	_architecture_box(root, Vector3(0.0, height * 0.5, -depth * 0.5 + thickness * 0.5), Vector3(width, height, thickness), wall_material, true, "Hall rear wall")

	var front_z: float = depth * 0.5 - thickness * 0.5
	_architecture_box(root, Vector3(-width * 0.5 + side_width * 0.5, height * 0.5, front_z), Vector3(side_width, height, thickness), wall_material, true, "Hall front left wall")
	_architecture_box(root, Vector3(width * 0.5 - side_width * 0.5, height * 0.5, front_z), Vector3(side_width, height, thickness), wall_material, true, "Hall front right wall")
	_architecture_box(root, Vector3(0.0, height - 0.38, front_z), Vector3(door_width, 0.76, thickness), wall_material, true, "Hall entrance lintel")

	_architecture_box(root, Vector3(0.0, 1.15, depth * 0.5 + 0.015), Vector3(door_width * 0.72, 2.3, 0.08), trim_material, false, "Hall entrance door")
	_architecture_box(root, Vector3(-door_width * 0.5, 1.2, depth * 0.5 + 0.08), Vector3(0.12, 2.5, 0.16), trim_material, false, "Hall door frame left")
	_architecture_box(root, Vector3(door_width * 0.5, 1.2, depth * 0.5 + 0.08), Vector3(0.12, 2.5, 0.16), trim_material, false, "Hall door frame right")
	_architecture_box(root, Vector3(0.0, 0.08, depth * 0.5 + 0.18), Vector3(door_width + 0.5, 0.16, 0.55), trim_material, false, "Hall entrance step")

	for window_x in [-width * 0.28, width * 0.28]:
		_architecture_box(root, Vector3(window_x, height * 0.62, depth * 0.5 + 0.035), Vector3(2.15, 1.35, 0.12), trim_material, false, "Hall window frame")
		_architecture_box(root, Vector3(window_x, height * 0.62, depth * 0.5 + 0.105), Vector3(1.88, 1.08, 0.035), glass_material, false, "Hall window glass")

	_architecture_box(root, Vector3(0.0, height + 0.18, 0.0), Vector3(width + 0.8, 0.42, depth + 0.8), trim_material, true, "Hall reinforced flat roof")
	for roof_x in [-width * 0.5, width * 0.5]:
		_architecture_box(root, Vector3(roof_x, height + 0.52, 0.0), Vector3(0.28, 0.55, depth + 0.65), wall_material, true, "Hall roof parapet")

	var sign := Label3D.new()
	sign.text = sign_text
	sign.font_size = 30
	sign.pixel_size = 0.009
	sign.modulate = Color(0.9, 0.86, 0.72)
	sign.outline_size = 6
	sign.outline_modulate = Color(0.04, 0.05, 0.045)
	sign.position = Vector3(0.0, height + 0.82, depth * 0.5 + 0.24)
	root.add_child(sign)
	return root


func _make_site_fence(parent: Node, center: Vector3, half_width: float, half_depth: float, fence_color: Color = Color(0.24, 0.27, 0.25)) -> void:
	# A compact fence uses a small number of long rails; the front has a real gate gap.
	for side in [-1.0, 1.0]:
		for post_index in range(5):
			var x := lerpf(-half_width, half_width, float(post_index) / 4.0)
			if side > 0.0 and post_index == 2:
				continue
			_box(parent, center + Vector3(x, 1.0, side * half_depth), Vector3(0.18, 2.0, 0.18), fence_color, true, "Perimeter fence post")
		if side < 0.0:
			for rail_y in [0.55, 1.45]:
				_box(parent, center + Vector3(0.0, rail_y, side * half_depth), Vector3(half_width * 2.0, 0.12, 0.12), fence_color, false, "Perimeter fence rail")
		else:
			for rail_y in [0.55, 1.45]:
				_box(parent, center + Vector3(-half_width * 0.55, rail_y, side * half_depth), Vector3(half_width * 0.9, 0.12, 0.12), fence_color, false, "Perimeter fence gate rail")
				_box(parent, center + Vector3(half_width * 0.55, rail_y, side * half_depth), Vector3(half_width * 0.9, 0.12, 0.12), fence_color, false, "Perimeter fence gate rail")
	for side in [-1.0, 1.0]:
		for post_index in range(5):
			var z := lerpf(-half_depth, half_depth, float(post_index) / 4.0)
			_box(parent, center + Vector3(side * half_width, 1.0, z), Vector3(0.18, 2.0, 0.18), fence_color, true, "Perimeter fence post")
		for rail_y in [0.55, 1.45]:
			_box(parent, center + Vector3(side * half_width, rail_y, 0.0), Vector3(0.12, 0.12, half_depth * 2.0), fence_color, false, "Perimeter fence rail")



func _set_site_visibility(site: Node, distance: float) -> void:
	# Recursively cull every generated facade mesh while leaving physics bodies alive.
	for child in site.get_children():
		_set_asset_visibility_range(child, distance)


func _spawn_facility_loot(site_position: Vector3, facility_id: String, offsets: Array[Vector3]) -> void:
	for index in range(offsets.size()):
		var offset: Vector3 = offsets[index]
		var crate := _make_supply_crate(site_position + offset + Vector3(0.0, 0.65, 0.0))
		crate.name = facility_id + " searchable supply cache " + str(index + 1)
		crate.set_meta("facility_id", facility_id)
		crate.set_meta("facility_service", "scavenge")


func _build_coastal_city(base: Vector3) -> void:
	var city := Node3D.new()
	city.name = "Pribrezhny City - Main Settlement"
	city.position = base
	add_child(city)
	_make_site_sign(city, Vector3(0.0, 8.0, -25.0), "ПРИБРЕЖНЫЙ  •  ЦЕНТР")
	var house_offsets: Array[Vector3] = [
		Vector3(-27.0, 0.0, -16.0), Vector3(-12.0, 0.0, -23.0),
		Vector3(13.0, 0.0, -21.0), Vector3(28.0, 0.0, -7.0),
		Vector3(-24.0, 0.0, 17.0), Vector3(19.0, 0.0, 20.0)
	]
	for house_index in range(house_offsets.size()):
		var offset: Vector3 = house_offsets[house_index]
		var house_size := Vector3(8.5 + float(house_index % 3), 4.8 + float(house_index % 2) * 0.5, 7.5 + float((house_index + 1) % 3) * 0.6)
		var house := _make_custom_building(city, offset, house_size, "residential", "ПРИБРЕЖНЫЙ • ДОМ")
		house.name = "Pribrezhny original residential house " + str(house_index + 1)
		_set_site_visibility(house, 220.0)
	_make_custom_building(city, Vector3(-3.0, 0.0, -39.0), Vector3(17.0, 9.0, 13.0), "concrete", "АДМИНИСТРАЦИЯ")
	_make_custom_building(city, Vector3(34.0, 0.0, -27.0), Vector3(12.0, 5.2, 9.0), "commercial", "АВТОМАСТЕРСКАЯ")
	_make_custom_building(city, Vector3(-35.0, 0.0, -1.0), Vector3(10.0, 5.0, 8.0), "port", "СКЛАДСКОЙ БЛОК")
	_make_site_hall(city, Vector3(0.0, 0.0, 8.0), Vector3(16.0, 5.2, 11.0), Color(0.43, 0.40, 0.34), Color(0.18, 0.20, 0.19), "ПРОДУКТЫ • МАГАЗИН")
	_make_site_hall(city, Vector3(-17.0, 0.0, 27.0), Vector3(14.0, 5.0, 10.0), Color(0.48, 0.46, 0.40), Color(0.22, 0.22, 0.20), "АПТЕКА • МЕДПУНКТ")
	_make_site_hall(city, Vector3(22.0, 0.0, 45.0), Vector3(12.0, 5.0, 9.0), Color(0.39, 0.43, 0.40), Color(0.16, 0.20, 0.19), "АЗС • МАГАЗИН")
	# A separate service station with a canopy, four collision-safe pumps and a forecourt.
	_box(city, Vector3(22.0, 0.18, 28.0), Vector3(22.0, 0.36, 16.0), Color(0.27, 0.28, 0.26), true, "Gas station forecourt")
	for column_x in [-8.0, 8.0]:
		for column_z in [-5.0, 5.0]:
			_box(city, Vector3(22.0 + column_x, 2.2, 28.0 + column_z), Vector3(0.42, 4.4, 0.42), Color(0.52, 0.53, 0.48), true, "Gas station canopy column")
	_box(city, Vector3(22.0, 4.55, 28.0), Vector3(19.0, 0.55, 13.0), Color(0.72, 0.70, 0.62), true, "Gas station canopy roof")
	_box(city, Vector3(22.0, 4.18, 21.55), Vector3(19.0, 0.18, 0.22), Color(0.70, 0.12, 0.07), false, "АЗС canopy red fascia")
	_box(city, Vector3(22.0, 4.18, 34.45), Vector3(19.0, 0.18, 0.22), Color(0.70, 0.12, 0.07), false, "АЗС canopy red fascia")
	for light_x in [-6.0, 0.0, 6.0]:
		var canopy_light := _box(city, Vector3(22.0 + light_x, 4.22, 28.0), Vector3(2.2, 0.05, 0.7), Color(0.92, 0.88, 0.70), false, "Gas canopy light")
	for pump_index in range(4):
		var pump_x := 16.0 + float(pump_index % 2) * 12.0
		var pump_z := 25.0 + float(pump_index / 2) * 6.0
		_box(city, Vector3(pump_x, 0.85, pump_z), Vector3(1.15, 1.7, 0.85), Color(0.72, 0.18, 0.10), true, "Fuel dispenser")
		_box(city, Vector3(pump_x, 1.55, pump_z), Vector3(0.72, 0.48, 0.12), Color(0.08, 0.10, 0.10), false, "Fuel dispenser display")
		_box(city, Vector3(pump_x + 0.62, 1.05, pump_z), Vector3(0.08, 0.85, 0.08), Color(0.08, 0.09, 0.08), false, "Fuel hose")
		_box(city, Vector3(pump_x + 0.68, 0.65, pump_z - 0.05), Vector3(0.12, 0.36, 0.12), Color(0.12, 0.13, 0.12), false, "Fuel nozzle")
	_make_site_sign(city, Vector3(22.0, 6.0, 36.0), "АЗС  •  24/7", Color(0.88, 0.72, 0.38))
	_cylinder(city, Vector3(-30.0, 2.4, 31.0), 2.2, 4.8, Color(0.35, 0.34, 0.29), true, "City water tank")
	_spawn_facility_loot(base, "city_store", [Vector3(4.0, 0.0, 13.0)])
	_spawn_facility_loot(base, "city_pharmacy", [Vector3(-15.0, 0.0, 31.0)])
	_spawn_facility_loot(base, "fuel_station", [Vector3(28.0, 0.0, 40.0)])
	_set_site_visibility(city, 260.0)


func _build_military_checkpoint(base: Vector3) -> void:
	var site := Node3D.new()
	site.name = "Fort Sever-7 Military Base"
	site.position = base
	add_child(site)
	_make_site_sign(site, Vector3(0.0, 10.0, -28.0), "СЕВЕР-7  •  ВОЕННЫЙ ОБЪЕКТ", Color(0.72, 0.76, 0.65))
	_make_site_fence(site, Vector3(0.0, 0.0, 0.0), 30.0, 24.0)
	_make_site_hall(site, Vector3(-10.0, 0.0, -8.0), Vector3(18.0, 5.0, 12.0), Color(0.31, 0.35, 0.29), Color(0.16, 0.19, 0.16), "ШТАБ • СЕВЕР-7")
	_make_site_hall(site, Vector3(12.0, 0.0, 9.0), Vector3(20.0, 4.5, 10.0), Color(0.34, 0.37, 0.31), Color(0.18, 0.20, 0.17), "КАЗАРМА")
	_make_custom_building(site, Vector3(-22.0, 0.0, 10.0), Vector3(9.0, 4.0, 7.0), "military", "ОРУЖЕЙНАЯ")
	_make_custom_building(site, Vector3(0.0, 0.0, -23.0), Vector3(8.0, 3.8, 6.0), "military", "КПП • СЕВЕР-7")
	for tower_x in [-27.0, 27.0]:
		for tower_z in [-21.0, 21.0]:
			_box(site, Vector3(tower_x, 4.0, tower_z), Vector3(0.55, 8.0, 0.55), Color(0.20, 0.23, 0.20), true, "Military watchtower")
			_box(site, Vector3(tower_x, 8.2, tower_z), Vector3(4.0, 0.35, 4.0), Color(0.24, 0.27, 0.23), true, "Watchtower platform")
			_box(site, Vector3(tower_x, 9.4, tower_z), Vector3(4.4, 0.25, 4.4), Color(0.17, 0.20, 0.17), false, "Watchtower roof")
	_box(site, Vector3(0.0, 1.2, 24.0), Vector3(9.0, 2.4, 0.4), Color(0.34, 0.35, 0.30), false, "Military entrance barrier")
	var military_vehicle := _spawn_world_asset("res://assets/models/world/car_suv.glb", Vector3(base.x + 19.0, 0.0, base.z - 13.0), 1.0, 0.8, Vector3.ONE)
	if is_instance_valid(military_vehicle):
		military_vehicle.name = "Abandoned military patrol SUV"
	_spawn_facility_loot(base, "fort_sever7", [Vector3(-17.0, 0.0, -10.0), Vector3(16.0, 0.0, 12.0), Vector3(2.0, 0.0, -19.0)])
	_set_site_visibility(site, 230.0)


func _build_bio_research_campus(base: Vector3) -> void:
	var site := Node3D.new()
	site.name = "Bio Research Center"
	site.position = base
	add_child(site)
	_make_site_sign(site, Vector3(0.0, 9.0, -25.0), "БИОЦЕНТР  •  ЗОНА КАРАНТИНА", Color(0.64, 0.82, 0.70))
	_make_site_fence(site, Vector3(0.0, 0.0, 0.0), 28.0, 22.0, Color(0.29, 0.34, 0.31))
	_make_site_hall(site, Vector3(-9.0, 0.0, -7.0), Vector3(19.0, 6.0, 13.0), Color(0.52, 0.53, 0.48), Color(0.18, 0.22, 0.21), "ЛАБОРАТОРИЯ")
	_make_site_hall(site, Vector3(13.0, 0.0, 9.0), Vector3(17.0, 4.8, 11.0), Color(0.40, 0.44, 0.41), Color(0.17, 0.20, 0.19), "ТЕХНИЧЕСКИЙ БЛОК")
	_make_custom_building(site, Vector3(22.0, 0.0, -17.0), Vector3(11.0, 5.0, 8.0), "laboratory", "ЧИСТАЯ ЗОНА • B")
	for tank_index in range(3):
		var tank_x := -22.0 + float(tank_index) * 8.0
		var tank := _cylinder(site, Vector3(tank_x, 3.1, 17.0), 2.2, 6.2, Color(0.56, 0.59, 0.52), true, "Bio facility chemical tank")
		tank.set_meta("facility_service", "chemical_storage")
		_cylinder(site, Vector3(tank_x, 6.25, 17.0), 2.25, 0.22, Color(0.31, 0.35, 0.31), false, "Chemical tank cap")
	_box(site, Vector3(24.0, 1.3, -15.0), Vector3(5.0, 2.6, 4.0), Color(0.22, 0.25, 0.23), true, "Research generator")
	_spawn_facility_loot(base, "bio_research", [Vector3(-15.0, 0.0, -8.0), Vector3(15.0, 0.0, 10.0), Vector3(-21.0, 0.0, 18.0)])
	_set_site_visibility(site, 230.0)


func _build_harbor_logistics_port(base: Vector3) -> void:
	var site := Node3D.new()
	site.name = "Greyhaven Harbor Logistics"
	site.position = base
	add_child(site)
	_make_site_sign(site, Vector3(0.0, 10.0, -28.0), "ГРЕЙХЕЙВЕН  •  ПОРТ")
	_make_site_hall(site, Vector3(-10.0, 0.0, -8.0), Vector3(24.0, 6.0, 16.0), Color(0.39, 0.40, 0.37), Color(0.17, 0.19, 0.18), "ПОРТОВЫЙ СКЛАД")
	_make_custom_building(site, Vector3(-24.0, 0.0, -9.0), Vector3(10.0, 8.0, 9.0), "port", "ДИСПЕТЧЕРСКАЯ")
	_make_custom_building(site, Vector3(25.0, 0.0, -9.0), Vector3(12.0, 4.8, 9.0), "port", "РЕМОНТНЫЙ АНГАР")
	# Stepped timber pier descends toward the southern shoreline, following terrain height.
	for pier_index in range(3):
		var pier_z := -15.0 - float(pier_index) * 10.0
		var pier_world_x := base.x
		var pier_world_z := base.z + pier_z
		var pier_ground := float(chunk_streamer.call("height_at", pier_world_x, pier_world_z))
		var pier_y := pier_ground - base.y + 0.28
		_box(site, Vector3(0.0, pier_y, pier_z), Vector3(30.0, 0.56, 10.5), Color(0.35, 0.31, 0.24), true, "Harbor loading pier section")
	for row in range(2):
		for column in range(3):
			var container_pos := Vector3(12.0 + float(column) * 8.0, 1.5, 17.0 + float(row) * 7.0)
			var container_color := Color(0.34, 0.22, 0.17) if (row + column) % 2 == 0 else Color(0.18, 0.30, 0.31)
			_box(site, container_pos, Vector3(7.4, 3.0, 6.4), container_color, true, "Cargo shipping container")
			for corner_x in [-3.35, 3.35]:
				_box(site, container_pos + Vector3(corner_x, 0.0, 3.24), Vector3(0.12, 2.8, 0.12), container_color.lightened(0.18), false, "Container corner reinforcement")
	# Simple low-poly gantry crane with a suspended loading beam.
	_box(site, Vector3(-25.0, 7.0, 24.0), Vector3(0.8, 14.0, 0.8), Color(0.65, 0.39, 0.12), true, "Harbor crane tower")
	_box(site, Vector3(-12.0, 7.0, 24.0), Vector3(0.8, 14.0, 0.8), Color(0.65, 0.39, 0.12), true, "Harbor crane tower")
	_box(site, Vector3(-18.5, 14.0, 24.0), Vector3(14.0, 0.7, 0.8), Color(0.70, 0.43, 0.13), true, "Harbor crane beam")
	_box(site, Vector3(-18.5, 8.0, 24.0), Vector3(0.35, 10.0, 0.35), Color(0.24, 0.25, 0.23), false, "Crane hoist cable")
	_spawn_facility_loot(base, "greyhaven_harbor", [Vector3(-12.0, 0.0, -10.0), Vector3(17.0, 0.0, 18.0), Vector3(25.0, 0.0, 29.0)])
	_set_site_visibility(site, 260.0)


func _build_oil_refinery(base: Vector3) -> void:
	var site := Node3D.new()
	site.name = "Eastpoint Oil Refinery"
	site.position = base
	add_child(site)
	_make_site_sign(site, Vector3(0.0, 11.0, -29.0), "ВОСТОЧНЫЙ НПЗ  •  ОПАСНО")
	_make_site_fence(site, Vector3(0.0, 0.0, 0.0), 32.0, 25.0, Color(0.31, 0.29, 0.23))
	_make_site_hall(site, Vector3(-13.0, 0.0, -9.0), Vector3(22.0, 6.0, 15.0), Color(0.38, 0.39, 0.36), Color(0.17, 0.18, 0.17), "ЦЕХ ПЕРЕРАБОТКИ")
	_make_custom_building(site, Vector3(22.0, 0.0, -12.0), Vector3(11.0, 5.0, 9.0), "refinery", "НАСОСНАЯ СТАНЦИЯ")
	_make_custom_building(site, Vector3(-26.0, 0.0, -11.0), Vector3(10.0, 4.5, 8.0), "refinery", "ЛАБОРАТОРИЯ КАЧЕСТВА")
	for tank_index in range(3):
		var tank_x := -18.0 + float(tank_index) * 15.0
		var tank := _cylinder(site, Vector3(tank_x, 4.7, 15.0), 4.4, 9.4, Color(0.43, 0.39, 0.31), true, "Oil storage tank")
		tank.set_meta("facility_service", "oil_storage")
		_cylinder(site, Vector3(tank_x, 9.45, 15.0), 4.45, 0.25, Color(0.25, 0.26, 0.24), false, "Oil tank roof")
	for pipe_index in range(3):
		var pipe := _cylinder(site, Vector3(-12.0 + float(pipe_index) * 12.0, 1.7, 23.0), 0.34, 12.0, Color(0.35, 0.38, 0.35), true, "Refinery pipeline")
		pipe.rotation.z = PI * 0.5
	# A second service island for fuel drums and vehicle maintenance.
	_box(site, Vector3(22.0, 0.16, 27.0), Vector3(18.0, 0.32, 12.0), Color(0.27, 0.28, 0.25), true, "Refinery fuel service pad")
	for pump_index in range(3):
		_box(site, Vector3(16.0 + float(pump_index) * 6.0, 1.0, 27.0), Vector3(1.0, 2.0, 0.9), Color(0.66, 0.18, 0.10), true, "Industrial fuel dispenser")
	_spawn_facility_loot(base, "eastpoint_refinery", [Vector3(-14.0, 0.0, -11.0), Vector3(19.0, 0.0, -12.0), Vector3(24.0, 0.0, 29.0), Vector3(-22.0, 0.0, 17.0)])
	_set_site_visibility(site, 230.0)

func _is_player_sheltered() -> bool:
	for piece in built_pieces:
		if is_instance_valid(piece) and player.global_position.distance_to(piece.global_position) < 4.5:
			return true
	for fire in campfires:
		if is_instance_valid(fire) and player.global_position.distance_to(fire.global_position) < 6.0:
			return true
	return false

func _terrain_add_vertex(surface: SurfaceTool, vertex: Vector3, uv: Vector2) -> void:
	var tint := Color(0.72, 0.82, 0.62)
	var edge := clampf((50.0 - maxf(absf(vertex.x), absf(vertex.z))) / 8.0, 0.0, 1.0)
	tint = tint.lerp(Color(0.82, 0.76, 0.59), 1.0 - edge)
	var slope_hint := absf(_terrain_height(vertex.x + 0.4, vertex.z) - _terrain_height(vertex.x, vertex.z + 0.4))
	if slope_hint > 0.035:
		tint = tint.lerp(Color(0.55, 0.56, 0.50), clampf(slope_hint * 3.0, 0.0, 0.30))
	surface.set_color(Color(tint.r, tint.g, tint.b, 1.0 - edge))
	surface.set_uv(uv)
	surface.add_vertex(vertex)

func _make_grass_cover() -> void:
	# One MultiMesh keeps hundreds of grass tufts inexpensive compared with
	# hundreds of independent MeshInstance3D nodes.
	var blade_surface := SurfaceTool.new()
	blade_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var blade_colors: Array[Color] = [Color(0.20, 0.34, 0.13), Color(0.34, 0.46, 0.18), Color(0.15, 0.27, 0.11)]
	for blade_index in range(3):
		var angle := float(blade_index) * TAU / 3.0
		var direction := Vector3(cos(angle), 0.0, sin(angle))
		var side := Vector3(-direction.z, 0.0, direction.x) * 0.075
		var tip := direction * 0.12 + Vector3(0.0, 0.42 + float(blade_index % 2) * 0.10, 0.0)
		blade_surface.set_color(blade_colors[blade_index])
		blade_surface.add_vertex(-side)
		blade_surface.set_color(blade_colors[blade_index].lightened(0.12))
		blade_surface.add_vertex(side)
		blade_surface.set_color(blade_colors[blade_index].darkened(0.08))
		blade_surface.add_vertex(tip)
	blade_surface.generate_normals()
	var blade_mesh := blade_surface.commit()
	var grass_material := ShaderMaterial.new()
	grass_material.shader = load("res://assets/shaders/island_grass.gdshader") as Shader
	blade_mesh.surface_set_material(0, grass_material)

	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_custom_data = true
	multi.mesh = blade_mesh
	multi.instance_count = 460
	var placed := 0
	var attempts := 0
	while placed < multi.instance_count and attempts < 1400:
		attempts += 1
		var x := world_rng.randf_range(-45.0, 45.0)
		var z := world_rng.randf_range(-45.0, 45.0)
		# Keep road lanes, settlement footprints, and the central combat approach clear.
		if absf(x) < 3.2 or absf(z - 11.0) < 2.7 or (absf(x - 24.0) < 2.2 and z > 7.0 and z < 28.0):
			continue
		if Vector2(x + 29.0, z + 13.0).length() < 7.5 or Vector2(x + 25.0, z - 28.0).length() < 7.0:
			continue
		if Vector2(x - 29.0, z - 19.0).length() < 9.0 or Vector2(x - 8.0, z + 9.0).length() < 6.0:
			continue
		var scale := world_rng.randf_range(0.72, 1.28)
		var rotation := world_rng.randf_range(0.0, TAU)
		var basis := Basis(Vector3.UP, rotation).scaled(Vector3(scale, scale, scale))
		var grass_ground := float(chunk_streamer.call("height_at", x, z)) if is_instance_valid(chunk_streamer) else _terrain_height(x, z)
		var transform := Transform3D(basis, Vector3(x, grass_ground + 0.015, z))
		multi.set_instance_transform(placed, transform)
		multi.set_instance_custom_data(placed, Color(world_rng.randf(), 0.0, 0.0, 1.0))
		placed += 1
	multi.visible_instance_count = placed
	var grass_instance := MultiMeshInstance3D.new()
	grass_instance.name = "Wind Swaying Grass Multimesh"
	grass_instance.multimesh = multi
	grass_instance.custom_aabb = AABB(Vector3(-50.0, -0.5, -50.0), Vector3(100.0, 2.0, 100.0))
	grass_instance.visibility_range_end = 48.0
	grass_instance.visibility_range_end_margin = 6.0
	add_child(grass_instance)

func _make_shoreline_details() -> void:
	# Four layered beach shelves soften the square playable boundary and visually
	# transition the grass island into the surrounding water.
	var sand := StandardMaterial3D.new()
	sand.albedo_color = Color(0.76, 0.69, 0.52)
	sand.albedo_texture = load("res://assets/textures/ground_albedo.png") as Texture2D
	sand.normal_enabled = true
	sand.normal_texture = load("res://assets/textures/ground_normal.png") as Texture2D
	sand.normal_scale = 0.32
	sand.roughness = 0.96
	sand.uv1_scale = Vector3(9.0, 9.0, 9.0)
	for side in range(4):
		var beach := MeshInstance3D.new()
		beach.name = "Sandy Shore Shelf"
		var beach_mesh := BoxMesh.new()
		beach_mesh.size = Vector3(100.0, 0.16, 3.2) if side < 2 else Vector3(3.2, 0.16, 100.0)
		beach.mesh = beach_mesh
		beach.material_override = sand
		match side:
			0:
				beach.position = Vector3(0, -0.035, -48.2)
			1:
				beach.position = Vector3(0, -0.035, 48.2)
			2:
				beach.position = Vector3(-48.2, -0.035, 0)
			3:
				beach.position = Vector3(48.2, -0.035, 0)
		add_child(beach)

func _make_island_boundary(boundary_position: Vector3, boundary_size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.name = "IslandBoundary"
	body.position = boundary_position
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = boundary_size
	collision.shape = shape
	body.add_child(collision)
	add_child(body)

func _make_island_roads_and_landmarks() -> void:
	# Build every road as a segmented strip sampled against the actual terrain.
	# This prevents flat road slabs from hovering over hills or clipping slopes.
	var road_surface := SurfaceTool.new()
	road_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_road_strip(road_surface, Vector2(0.0, -42.0), Vector2(0.0, 42.0))
	_add_road_strip(road_surface, Vector2(-42.0, 11.0), Vector2(42.0, 11.0))
	_add_road_strip(road_surface, Vector2(24.0, 7.0), Vector2(24.0, 31.0))
	road_surface.generate_normals()
	road_surface.generate_tangents()
	var road_mesh := road_surface.commit()
	var road_material := _mat(Color(0.19, 0.20, 0.19), "asphalt")
	road_material.vertex_color_use_as_albedo = true
	road_material.roughness = 0.94
	road_mesh.surface_set_material(0, road_material)

	var road_body := StaticBody3D.new()
	road_body.name = "Terrain Following Settlement Roads"
	var road_visual := MeshInstance3D.new()
	road_visual.name = "RoadSurface"
	road_visual.mesh = road_mesh
	road_body.add_child(road_visual)
	var road_collision := CollisionShape3D.new()
	road_collision.shape = road_mesh.create_trimesh_shape()
	road_body.add_child(road_collision)
	add_child(road_body)

	# Small roadside landmarks are placed from the same height function.
	for landmark: Vector3 in [
		Vector3(-29.0, 0.0, -13.0),
		Vector3(29.0, 0.0, 19.0)
	]:
		var ground_y := float(chunk_streamer.call("height_at", landmark.x, landmark.z))
		var marker_color := Color(0.12, 0.30, 0.22) if landmark.x < 0.0 else Color(0.35, 0.24, 0.12)
		_box(self, Vector3(landmark.x, ground_y + 0.5, landmark.z), Vector3(0.55, 1.0, 0.55), marker_color, false, "Roadside Landmark")

func _create_road_lamps() -> void:
	var lamp_emission := StandardMaterial3D.new()
	lamp_emission.albedo_color = Color(1.0, 0.72, 0.40)
	lamp_emission.emission_enabled = true
	lamp_emission.emission = Color(1.0, 0.48, 0.16)
	lamp_emission.emission_energy_multiplier = 1.7
	lamp_emission.roughness = 0.35
	var lamp_count := 0
	for road_segment in road_segments:
		if lamp_count >= MAX_ROAD_LIGHTS:
			break
		var start: Vector2 = road_segment["start"]
		var finish: Vector2 = road_segment["finish"]
		var direction := finish - start
		var distance := direction.length()
		if distance < 20.0:
			continue
		direction = direction.normalized()
		var side := Vector2(-direction.y, direction.x)
		var count := maxi(1, ceili(distance / 75.0))
		for index in range(count):
			if lamp_count >= MAX_ROAD_LIGHTS:
				break
			var t := (float(index) + 0.5) / float(count)
			var sign_side := 1.0 if (lamp_count % 2 == 0) else -1.0
			var lamp_xz := start.lerp(finish, t) + side * 4.1 * sign_side
			var ground_y := float(chunk_streamer.call("height_at", lamp_xz.x, lamp_xz.y))
			var lamp_root := Node3D.new()
			lamp_root.name = "Roadside Street Lamp %02d" % (lamp_count + 1)
			lamp_root.position = Vector3(lamp_xz.x, ground_y, lamp_xz.y)
			lamp_root.rotation.y = atan2(direction.x, direction.y)
			add_child(lamp_root)
			_box(lamp_root, Vector3(0.0, 2.85, 0.0), Vector3(0.16, 5.7, 0.16), Color(0.15, 0.17, 0.16), false, "Street lamp steel pole")
			_box(lamp_root, Vector3(-0.42, 5.45, 0.0), Vector3(0.95, 0.12, 0.12), Color(0.17, 0.18, 0.16), false, "Street lamp arm")
			_box(lamp_root, Vector3(-0.90, 5.30, 0.0), Vector3(0.72, 0.18, 0.46), Color(0.12, 0.13, 0.12), false, "Street lamp housing")
			var bulb := MeshInstance3D.new()
			var bulb_mesh := BoxMesh.new()
			bulb_mesh.size = Vector3(0.48, 0.045, 0.28)
			bulb.mesh = bulb_mesh
			bulb.material_override = lamp_emission
			bulb.position = Vector3(-0.90, 5.19, 0.0)
			lamp_root.add_child(bulb)
			var light := OmniLight3D.new()
			light.name = "Warm road light"
			light.position = Vector3(-0.90, 5.12, 0.0)
			light.light_color = Color(1.0, 0.72, 0.43)
			light.light_energy = 0.0
			light.omni_range = 40.0
			light.omni_attenuation = 1.45
			light.shadow_enabled = false
			light.visible = false
			lamp_root.add_child(light)
			road_lights.append(light)
			lamp_count += 1
	print("[WorldLighting] Created %d road lamps for automatic night lighting" % lamp_count)


func _update_day_night() -> void:
	if not is_instance_valid(sun_light):
		return
	# Full day/night cycle: 30 minutes of daylight and 30 minutes of night.
	var cycle: float = fposmod(day_time, DAY_LENGTH_SECONDS) / DAY_LENGTH_SECONDS
	var sun_height := sin(cycle * TAU)
	var daylight := clampf((sun_height + 0.08) / 0.32, 0.0, 1.0)
	daylight = daylight * daylight * (3.0 - 2.0 * daylight)
	var night_strength := 1.0 - daylight
	var twilight := 1.0 - clampf(absf(sun_height) * 4.0, 0.0, 1.0)
	var cloud_cover: float = 0.0
	if is_instance_valid(av_director):
		cloud_cover = float(av_director.get("weather_cloudiness"))
	sun_light.rotation_degrees = Vector3(-maxf(0.0, sun_height) * 78.0, -32.0 + cycle * 360.0, 0.0)
	sun_light.light_energy = (0.015 + daylight * 1.22) * weather_energy_multiplier * (1.0 - cloud_cover * 0.32)
	var seasonal_tint := Color(0.96, 1.0, 0.92)
	match str(GameState.current_season_id):
		"summer": seasonal_tint = Color(1.0, 1.02, 0.94)
		"autumn": seasonal_tint = Color(1.0, 0.82, 0.66)
		"winter": seasonal_tint = Color(0.82, 0.90, 1.08)
	var sun_day_color := Color(1.0, 0.86, 0.68).lerp(Color(1.0, 0.53, 0.34), twilight * 0.72)
	sun_light.light_color = Color(0.48, 0.56, 0.78).lerp(sun_day_color, daylight) * weather_tint * seasonal_tint
	moon_light.visible = night_strength > 0.015
	moon_light.rotation_degrees = Vector3(18.0, -32.0 + cycle * 360.0 + 180.0, 0.0)
	moon_light.light_energy = night_strength * (0.14 + (1.0 - cloud_cover) * 0.08) * weather_energy_multiplier
	if sky_material != null:
		var sky_day := Color(0.055, 0.115, 0.205).lerp(Color(0.34, 0.39, 0.43), cloud_cover * 0.72)
		var horizon_day := Color(0.49, 0.58, 0.63).lerp(Color(0.48, 0.49, 0.49), cloud_cover * 0.78)
		horizon_day = horizon_day.lerp(Color(0.88, 0.48, 0.32), twilight * (1.0 - cloud_cover * 0.65))
		sky_material.sky_top_color = Color(0.006, 0.012, 0.030).lerp(sky_day * weather_tint, daylight)
		sky_material.sky_horizon_color = Color(0.025, 0.040, 0.065).lerp(horizon_day * weather_tint, daylight)
		sky_material.ground_bottom_color = Color(0.004, 0.006, 0.010).lerp(Color(0.075, 0.085, 0.075), daylight)
		sky_material.ground_horizon_color = Color(0.015, 0.024, 0.026).lerp(Color(0.34, 0.39, 0.36), daylight)
	if environment_node and environment_node.environment:
		var environment := environment_node.environment
		environment.ambient_light_energy = (0.10 + daylight * 0.62) * weather_energy_multiplier * (1.0 - cloud_cover * 0.18)

	for road_light in road_lights:
		if is_instance_valid(road_light):
			road_light.visible = night_strength > 0.06
			road_light.light_energy = night_strength * 2.05 * weather_energy_multiplier


func _make_ruin_details() -> void:
	# Broken road slabs, abandoned crates and rusted drums give the island a stronger silhouette.
	var road_mat: Color = Color(0.22, 0.23, 0.21)
	for i in range(7):
		var road_x := -17.0 + float(i) * 5.2
		var road_y := float(chunk_streamer.call("height_at", road_x, 11.0)) + 0.08
		var road_piece: Node3D = _box(self, Vector3(road_x, road_y, 11.0), Vector3(4.6, 0.12, 2.8), road_mat, true, "Cracked asphalt")
		road_piece.rotation.y = world_rng.randf_range(-0.06, 0.06)
	for i in range(8):
		var crate_x := world_rng.randf_range(-34.0, 34.0)
		var crate_z := world_rng.randf_range(-34.0, 34.0)
		if Vector2(crate_x, crate_z).length() < 10.0:
			crate_x += 16.0
		var crate_pos := Vector3(crate_x, float(chunk_streamer.call("height_at", crate_x, crate_z)) + 0.65, crate_z)
		var crate: Node3D = _make_supply_crate(crate_pos)
		crate.rotation.y = world_rng.randf_range(0.0, TAU)
	for i in range(7):
		var drum_x := world_rng.randf_range(-38.0, 38.0)
		var drum_z := world_rng.randf_range(-38.0, 38.0)
		if Vector2(drum_x, drum_z).length() < 12.0:
			drum_z -= 17.0
		var drum_pos := Vector3(drum_x, float(chunk_streamer.call("height_at", drum_x, drum_z)) + 0.65, drum_z)
		_cylinder(self, drum_pos, 0.42, 1.3, Color(0.36, 0.19, 0.12), true, "Rusty barrel")
	_make_helicopter_wreck(Vector3(-25.0, float(chunk_streamer.call("height_at", -25.0, -23.0)), -23.0))
	# A collapsed fence line around the old military position.
	for i in range(6):
		var fence_x := 18.0 + float(i) * 1.7
		var fence: Node3D = _box(self, Vector3(fence_x, float(chunk_streamer.call("height_at", fence_x, -13.0)) + 0.55, -13.0), Vector3(1.45, 1.1, 0.14), Color(0.25, 0.20, 0.15), true, "Broken fence")
		fence.rotation.z = world_rng.randf_range(-0.16, 0.16)


func _make_supply_crate(pos: Vector3) -> Node3D:
	var crate: Node3D = Node3D.new()
	crate.name = "Detailed abandoned supply crate"
	crate.position = pos
	crate.set_meta("loot_container", true)
	crate.set_meta("looted", false)
	add_child(crate)
	loot_containers.append(crate)
	_box(crate, Vector3.ZERO, Vector3(1.18, 1.12, 1.18), Color(0.26, 0.19, 0.13), true, "Crate collision")
	for plank_index: int in range(5):
		var offset: float = -0.46 + float(plank_index) * 0.23
		_box(crate, Vector3(offset, 0.59, -0.60), Vector3(0.20, 0.10, 0.055), Color(0.38, 0.27, 0.16), false)
		_box(crate, Vector3(offset, 0.59, 0.60), Vector3(0.20, 0.10, 0.055), Color(0.34, 0.23, 0.14), false)
		_box(crate, Vector3(-0.60, offset + 0.55, 0), Vector3(0.055, 0.20, 1.16), Color(0.32, 0.23, 0.15), false)
		_box(crate, Vector3(0.60, offset + 0.55, 0), Vector3(0.055, 0.20, 1.16), Color(0.32, 0.23, 0.15), false)
	for brace_x: float in [-0.48, 0.48]:
		_box(crate, Vector3(brace_x, 0.0, -0.615), Vector3(0.07, 1.05, 0.045), Color(0.19, 0.18, 0.15), false)
		for nail_y: float in [-0.42, 0.0, 0.42]:
			_sphere(crate, Vector3(brace_x, nail_y, -0.645), Vector3(0.025, 0.025, 0.012), Color(0.25, 0.26, 0.23), false)
	_box(crate, Vector3(0, 1.16, 0), Vector3(1.24, 0.10, 1.24), Color(0.30, 0.21, 0.13), false)
	_box(crate, Vector3(0, 1.22, 0), Vector3(0.58, 0.025, 0.12), Color(0.16, 0.16, 0.13), false)
	return crate

func _make_helicopter_wreck(pos: Vector3) -> void:
	var fuselage: Node3D = _sphere(self, pos + Vector3(0, 1.0, 0), Vector3(2.4, 0.72, 0.9), Color(0.25, 0.22, 0.16), true)
	fuselage.name = "Crashed helicopter fuselage"
	fuselage.rotation.z = -0.12
	# Layered cockpit glazing, engine cowling, riveted panels and damaged landing skids.
	var cockpit: Node3D = _sphere(self, pos + Vector3(-1.35, 1.12, -0.02), Vector3(0.78, 0.48, 0.82), Color(0.10, 0.18, 0.19), false)
	cockpit.name = "Cracked cockpit glass"
	var cockpit_glass: MeshInstance3D = cockpit.get_child(0) as MeshInstance3D
	var glass_material: StandardMaterial3D = StandardMaterial3D.new()
	glass_material.albedo_color = Color(0.10, 0.20, 0.22, 0.72)
	glass_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass_material.metallic = 0.35
	glass_material.roughness = 0.24
	cockpit_glass.material_override = glass_material
	var engine_cowling: Node3D = _box(self, pos + Vector3(0.25, 1.65, 0), Vector3(1.25, 0.30, 0.72), Color(0.20, 0.19, 0.15), false, "Damaged engine cowling")
	engine_cowling.rotation.z = -0.08
	for panel_index: int in range(6):
		var panel_x: float = -0.8 + float(panel_index) * 0.34
		_cylinder(self, pos + Vector3(panel_x, 1.56, -0.57), 0.025, 0.025, Color(0.48, 0.38, 0.23), false)
	var tail: Node3D = _box(self, pos + Vector3(2.5, 1.35, 0), Vector3(3.2, 0.16, 0.2), Color(0.29, 0.22, 0.15), false, "Broken tail boom")
	tail.rotation.z = 0.18
	var rotor_mast: Node3D = _cylinder(self, pos + Vector3(-0.15, 1.92, 0), 0.12, 0.72, Color(0.20, 0.19, 0.16), false)
	var rotor: Node3D = _box(self, pos + Vector3(-0.15, 2.28, 0), Vector3(0.18, 0.08, 7.0), Color(0.19, 0.18, 0.15), false, "Bent rotor")
	rotor.rotation.y = 0.35
	_box(self, pos + Vector3(0.0, 2.22, 0.0), Vector3(0.12, 0.08, 3.8), Color(0.18, 0.17, 0.14), false, "Broken rotor blade")
	var tail_fin: Node3D = _box(self, pos + Vector3(3.75, 1.50, 0), Vector3(0.18, 0.85, 0.22), Color(0.22, 0.20, 0.16), false, "Bent tail fin")
	tail_fin.rotation.z = 0.22
	_box(self, pos + Vector3(3.82, 1.58, 0.0), Vector3(0.10, 1.25, 0.08), Color(0.18, 0.17, 0.14), false, "Tail rotor")
	_box(self, pos + Vector3(-1.5, 0.45, 0.0), Vector3(1.1, 0.55, 1.1), Color(0.22, 0.20, 0.16), false, "Detached landing gear")
	for skid_side: float in [-0.62, 0.62]:
		var skid: Node3D = _cylinder(self, pos + Vector3(-0.25, 0.32, skid_side), 0.055, 3.6, Color(0.17, 0.17, 0.15), false)
		skid.rotation.z = PI * 0.5

func _make_tree(pos: Vector3) -> void:
	var dead_tree: bool = world_rng.randf() < 0.34
	if not dead_tree:
		if _pine_tree_mesh == null:
			_pine_tree_mesh = PineTreeFactoryScript.build_mesh(world_rng.randi())
		var tree_root := Node3D.new()
		tree_root.name = "Original Scots Pine"
		tree_root.position = pos
		tree_root.rotation.y = world_rng.randf_range(0.0, TAU)
		var uniform_scale := world_rng.randf_range(0.9, 1.08)
		tree_root.scale = Vector3.ONE * uniform_scale
		add_child(tree_root)

		var pine_visual := MeshInstance3D.new()
		pine_visual.name = "PineGeometry"
		pine_visual.mesh = _pine_tree_mesh
		pine_visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tree_root.add_child(pine_visual)

		var trunk_body := StaticBody3D.new()
		trunk_body.name = "PineTrunkCollision"
		trunk_body.collision_layer = 1
		trunk_body.collision_mask = 0
		var trunk_shape := CollisionShape3D.new()
		trunk_shape.shape = PineTreeFactoryScript.make_trunk_collision()
		trunk_shape.position.y = PineTreeFactoryScript.TRUNK_COLLISION_HEIGHT * 0.5
		trunk_body.add_child(trunk_shape)
		tree_root.add_child(trunk_body)
		return

	var trunk_color: Color = Color(0.20, 0.16, 0.12)
	var leaf_color: Color = Color(0.12, 0.16, 0.13) if dead_tree else Color(0.15, 0.29, 0.14)
	var trunk: Node3D = _cylinder(self, pos + Vector3(0, 1.35, 0), 0.24, 2.7, trunk_color, true)
	trunk.name = "Dead tree trunk" if dead_tree else "Tree trunk"
	trunk.rotation.z = world_rng.randf_range(-0.08, 0.08)
	for branch_index: int in range(4):
		var side: float = -1.0 if branch_index % 2 == 0 else 1.0
		var branch_height: float = 1.25 + float(branch_index) * 0.34
		var branch: Node3D = _cylinder(self, pos + Vector3(side * 0.42, branch_height, 0), 0.085, 1.45, trunk_color, false)
		branch.rotation.z = side * -0.72
		branch.rotation.x = world_rng.randf_range(-0.18, 0.18)
		if not dead_tree:
			_sphere(self, pos + Vector3(side * 0.74, branch_height + 0.48, 0), Vector3(0.72, 0.85, 0.72), leaf_color, false)
	if not dead_tree:
		_sphere(self, pos + Vector3(0, 3.05, 0), Vector3(1.12, 1.35, 1.10), leaf_color, false)
		_sphere(self, pos + Vector3(-0.52, 2.72, 0.22), Vector3(0.72, 0.90, 0.76), leaf_color.darkened(0.12), false)
		_sphere(self, pos + Vector3(0.48, 3.20, -0.20), Vector3(0.78, 0.96, 0.80), leaf_color.lightened(0.06), false)
	else:
		for twig_index: int in range(3):
			var twig_side: float = -1.0 if twig_index % 2 == 0 else 1.0
			var twig: Node3D = _cylinder(self, pos + Vector3(twig_side * 0.7, 2.2 + float(twig_index) * 0.28, 0), 0.035, 1.2, trunk_color, false)
			twig.rotation.z = twig_side * -1.0

func _make_av_director() -> void:
	av_director = Node3D.new()
	av_director.name = "AVDirector"
	av_director.set_script(AVDirectorScript)
	add_child(av_director)
	av_director.call("setup", self)

func set_weather_tint(tint: Color, energy: float) -> void:
	weather_tint_target = tint
	weather_energy_target = clampf(energy, 0.35, 1.15)

func toggle_world_map() -> void:
	if not is_instance_valid(world_map):
		return
	world_map.visible = not world_map.visible
	if world_map.visible and is_instance_valid(hud):
		if hud.has_method("close_world_panels"):
			hud.call("close_world_panels")

func toggle_developer_flight() -> void:
	if not is_instance_valid(player) or not is_instance_valid(hud):
		return
	var enabled := not bool(player.get("developer_flight"))
	player.call("set_developer_flight", enabled)
	hud.call("set_developer_flight", enabled)

func set_weather_state(weather_index: int) -> void:
	weather_is_raining = weather_index == 1 or weather_index == 4

func _choose_safe_spawn_position() -> Vector3:
	var spawn_rng := RandomNumberGenerator.new()
	spawn_rng.randomize()
	var chosen := Vector3.ZERO
	var found := false
	for attempt in range(48):
		var angle: float = spawn_rng.randf_range(0.0, TAU)
		var radius: float = spawn_rng.randf_range(90.0, 330.0)
		var x: float = cos(angle) * radius
		var z: float = sin(angle) * radius
		var candidate := Vector3(x, 0.0, z)
		if GameState.has_last_death_position and candidate.distance_to(GameState.last_death_position) < 220.0:
			continue
		# Avoid the very edge of the island and the main fixed POI cluster.
		if Vector2(x, z).length() > 400.0 or Vector2(x, z).length() < 80.0:
			continue
		chosen = candidate
		found = true
		break
	if not found:
		chosen = Vector3(160.0, 0.0, -110.0)
	chosen.y = float(chunk_streamer.call("height_at", chosen.x, chosen.z)) if is_instance_valid(chunk_streamer) else 0.0
	return chosen

func _make_player() -> void:
	var spawn_position: Vector3 = _choose_safe_spawn_position()
	# Build nearby terrain and register its trimesh collision before player creation.
	if is_instance_valid(chunk_streamer):
		chunk_streamer.call("preload_area_at", spawn_position)
		await get_tree().physics_frame
		await get_tree().physics_frame

	# Prefer the actual physics surface over the height formula alone. This keeps
	# the player aligned with the collision mesh that CharacterBody3D will stand on.
	var ground_y: float = float(chunk_streamer.call("height_at", spawn_position.x, spawn_position.z)) if is_instance_valid(chunk_streamer) else 0.0
	var space_state := get_world_3d().direct_space_state
	var ray_query := PhysicsRayQueryParameters3D.create(
		Vector3(spawn_position.x, ground_y + 80.0, spawn_position.z),
		Vector3(spawn_position.x, ground_y - 120.0, spawn_position.z)
	)
	ray_query.collision_mask = 1
	ray_query.collide_with_areas = false
	var ground_hit: Dictionary = space_state.intersect_ray(ray_query)
	if not ground_hit.is_empty():
		var hit_position: Vector3 = ground_hit["position"]
		ground_y = hit_position.y

	player = CharacterBody3D.new()
	player.name = "Player"
	player.set_script(PlayerScript)
	player.position = Vector3(spawn_position.x, ground_y + 1.12, spawn_position.z)
	add_child(player)
	player.setup(self)
	if is_instance_valid(chunk_streamer):
		chunk_streamer.call("configure", player, world_rng.seed)
		await get_tree().physics_frame
		await get_tree().physics_frame
		# Re-check after the chunk streamer has completed its initial refresh.
		var final_ground: float = float(chunk_streamer.call("height_at", spawn_position.x, spawn_position.z))
		var final_query := PhysicsRayQueryParameters3D.create(
			Vector3(spawn_position.x, final_ground + 8.0, spawn_position.z),
			Vector3(spawn_position.x, final_ground - 12.0, spawn_position.z)
		)
		final_query.collision_mask = 1
		# The player has already been added to the scene. Exclude its own capsule,
		# otherwise this downward ray can mistake the player's body for the ground.
		final_query.exclude = [player.get_rid()]
		var final_hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(final_query)
		if not final_hit.is_empty():
			var final_hit_position: Vector3 = final_hit["position"]
			final_ground = final_hit_position.y
		player.global_position = Vector3(spawn_position.x, final_ground + 1.12, spawn_position.z)
		player.velocity = Vector3.ZERO

func _make_hud() -> void:
	hud = Control.new()
	hud.set_script(HUDScript)
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(hud)
	hud.setup(self, player)
	world_map = Control.new()
	world_map.name = "WorldMapOverlay"
	world_map.set_script(WorldMapScript)
	world_map.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud.add_child(world_map)
	world_map.call("setup", self)
	world_map.hide()

func _spawn_resources() -> void:
	for i in range(140):
		var angle := world_rng.randf_range(0.0, TAU)
		var radius := world_rng.randf_range(25.0, 420.0)
		var x := cos(angle) * radius
		var z := sin(angle) * radius
		var ground_y := float(chunk_streamer.call("height_at", x, z))
		var biome := BiomeCatalogScript.biome_at(x, z, ground_y, radius)
		var kind := str(BiomeCatalogScript.BIOMES[biome]["resource"])
		if i % 9 == 0:
			kind = ["wood", "stone", "berries", "scrap", "herbs"][i % 5]
		var node := Node3D.new()
		node.name = kind.capitalize() + "Node"
		node.position = Vector3(x, ground_y, z)
		node.set_meta("kind", kind)
		node.set_meta("hp", 3)
		node.set_meta("max_hp", 3)
		add_child(node)
		match kind:
			"wood":
				_cylinder(node, Vector3(0, 0.8, 0), 0.35, 1.6, Color(0.38, 0.22, 0.12), false)
				_sphere(node, Vector3(0, 2.0, 0), Vector3(1.0, 1.2, 1.0), Color(0.18, 0.39, 0.17), false)
			"stone":
				var rock := _sphere(node, Vector3(0, 0.65, 0), Vector3(0.9, 0.65, 0.8), Color(0.48, 0.49, 0.47), false)
				rock.rotation.y = world_rng.randf_range(0, TAU)
			"berries":
				_sphere(node, Vector3(0, 0.55, 0), Vector3(0.55, 0.55, 0.55), Color(0.55, 0.18, 0.16), false)
			"water":
				_sphere(node, Vector3(0, 0.28, 0), Vector3(0.45, 0.28, 0.45), Color(0.16, 0.42, 0.68), false)
			"herbs":
				_sphere(node, Vector3(0, 0.42, 0), Vector3(0.35, 0.55, 0.35), Color(0.26, 0.52, 0.20), false)
			_:
				_box(node, Vector3(0, 0.45, 0), Vector3(0.75, 0.9, 0.65), Color(0.40, 0.25, 0.15), false, "Scrap resource")
		_set_asset_visibility_range(node, 180.0)
		resource_nodes.append(node)

func _spawn_world_assets() -> void:
	# Original local architecture replaces the former generic imported houses/factory.
	_make_custom_building(self, Vector3(-29, float(chunk_streamer.call("height_at", -29.0, -13.0)), -13), Vector3(9.0, 5.2, 8.0), "residential", "ЗАБРОШЕННЫЙ ДОМ")
	_make_custom_building(self, Vector3(-25, float(chunk_streamer.call("height_at", -25.0, 28.0)), 28), Vector3(8.0, 4.6, 7.2), "residential", "ДОМ ЛЕСНИКА")
	_make_custom_building(self, Vector3(29, float(chunk_streamer.call("height_at", 29.0, 19.0)), 19), Vector3(13.0, 6.5, 10.5), "refinery", "ТЕХНИЧЕСКИЙ ЦЕХ")
	_spawn_world_asset("res://assets/models/world/car_suv.glb", Vector3(-14, 0, 17), 1.45, 0.8, Vector3(1.5, 1.4, 2.55), 0.40)
	_spawn_world_asset("res://assets/models/world/car_suv.glb", Vector3(33, 0, -9), 1.3, 2.1, Vector3(1.4, 1.3, 2.4), 0.38)
	_spawn_world_asset("res://assets/models/world/car_ambulance.glb", Vector3(19, 0, -24), 1.12, -0.35, Vector3(1.5, 1.9, 3.25), 0.65)

	var tree_positions: Array[Vector3] = [
		Vector3(-38, 0, -31), Vector3(-20, 0, -35), Vector3(2, 0, -36),
		Vector3(35, 0, -33), Vector3(39, 0, 2), Vector3(34, 0, 34),
		Vector3(-35, 0, 31), Vector3(-7, 0, 39),
		Vector3(-44, 0, -40), Vector3(-31, 0, -43), Vector3(-15, 0, -44),
		Vector3(4, 0, -44), Vector3(20, 0, -43), Vector3(43, 0, -34),
		Vector3(44, 0, -18), Vector3(44, 0, 17), Vector3(42, 0, 38),
		Vector3(24, 0, 44), Vector3(7, 0, 44), Vector3(-12, 0, 44),
		Vector3(-29, 0, 42), Vector3(-44, 0, 27), Vector3(-44, 0, 8),
		Vector3(-44, 0, -12), Vector3(-36, 0, 8), Vector3(36, 0, -2)
	]
	var valley_oak := "res://assets/models/3dvalley/tree_oak.glb"
	var valley_pine := "res://assets/models/3dvalley/tree_pine.glb"
	var tree_paths: Array[String] = [
		valley_oak if ResourceLoader.exists(valley_oak) else "res://assets/models/world/tree_default.glb",
		valley_oak if ResourceLoader.exists(valley_oak) else "res://assets/models/world/tree_oak.glb",
		valley_pine if ResourceLoader.exists(valley_pine) else "res://assets/models/world/tree_pine.glb"
	]
	for i in range(tree_positions.size()):
		_spawn_world_asset(tree_paths[i % tree_paths.size()], tree_positions[i], 3.2 if i % 2 == 0 else 3.7, float(i) * 0.71)

	var valley_shrub := "res://assets/models/3dvalley/shrub.glb"
	var valley_fern := "res://assets/models/3dvalley/fern.glb"
	var valley_grass := "res://assets/models/3dvalley/grass.glb"
	var valley_rock := "res://assets/models/3dvalley/mossy_rock.glb"
	var shrub_path := valley_shrub if ResourceLoader.exists(valley_shrub) else "res://assets/models/world/bush.glb"
	var fern_path := valley_fern if ResourceLoader.exists(valley_fern) else shrub_path
	var rock_path := valley_rock if ResourceLoader.exists(valley_rock) else "res://assets/models/world/rock_large.glb"

	_spawn_world_asset("res://assets/models/world/barrel.glb", Vector3(11, 0, -13), 4.0, 0.2)
	_spawn_world_asset("res://assets/models/world/barrel.glb", Vector3(12.5, 0, -12.4), 4.0, -0.3)
	_spawn_world_asset("res://assets/models/world/supply_box.glb", Vector3(-25, 0, -9), 4.0, 0.6)
	_spawn_world_asset("res://assets/models/world/chest.glb", Vector3(-27, 0, -10.5), 4.0, -0.2)
	_spawn_world_asset("res://assets/models/world/campfire_pit.glb", Vector3(-23, 0, -11), 4.0, 0.0)
	_spawn_world_asset(rock_path, Vector3(23, 0, 8), 3.2, 0.4)
	_spawn_world_asset(rock_path, Vector3(-31, 0, 22), 2.8, -0.8)
	_spawn_world_asset(shrub_path, Vector3(6, 0, 28), 4.0, 0.2)
	_spawn_world_asset(fern_path, Vector3(8, 0, 29), 3.5, -0.4)

	# Vegetation clusters are grouped around the perimeter and POI edges, leaving
	# the main road network and combat lanes readable on a mobile screen.
	var undergrowth: Array[Vector3] = [
		Vector3(-40, 0, -24), Vector3(-37, 0, -22), Vector3(-33, 0, -25),
		Vector3(-40, 0, 18), Vector3(-37, 0, 20), Vector3(-33, 0, 18),
		Vector3(38, 0, -27), Vector3(35, 0, -24), Vector3(40, 0, -21),
		Vector3(37, 0, 28), Vector3(40, 0, 31), Vector3(34, 0, 32),
		Vector3(-17, 0, 38), Vector3(-14, 0, 36), Vector3(-11, 0, 39),
		Vector3(16, 0, -39), Vector3(19, 0, -37), Vector3(22, 0, -40)
	]
	for i in range(undergrowth.size()):
		var vegetation_path := fern_path if i % 4 == 0 else shrub_path
		_spawn_world_asset(vegetation_path, undergrowth[i], 2.0 + float(i % 3) * 0.28, float(i) * 0.63)
		if ResourceLoader.exists(valley_grass) and i % 2 == 0:
			_spawn_world_asset(valley_grass, undergrowth[i] + Vector3(1.2, 0.0, 0.8), 1.0, float(i) * 0.27)

	# Small environmental landmarks make the settlement feel inhabited before the outbreak.
	_spawn_world_asset("res://assets/models/world/car_suv.glb", Vector3(-7, 0, -28), 1.18, -1.2, Vector3(1.35, 1.2, 2.25), 0.36)
	_spawn_world_asset(rock_path, Vector3(-40, 0, -5), 2.3, 0.7)
	_spawn_world_asset(rock_path, Vector3(39, 0, 12), 2.1, -0.35)
	_spawn_world_asset("res://assets/models/world/barrel.glb", Vector3(26, 0, 21), 3.2, 0.2)
	_spawn_world_asset("res://assets/models/world/barrel.glb", Vector3(27.1, 0, 20.7), 3.2, -0.4)

func _set_asset_visibility_range(root_node: Node, max_distance: float) -> void:
	# Apply distance culling to every rendered mesh inside imported GLB scenes.
	if root_node is GeometryInstance3D:
		var geometry: GeometryInstance3D = root_node as GeometryInstance3D
		geometry.visibility_range_end = max_distance
		geometry.visibility_range_end_margin = 5.0
	for child: Node in root_node.get_children():
		_set_asset_visibility_range(child, max_distance)


func _world_asset_target_size(path: String) -> Vector3:
	if path.contains("car_ambulance"):
		return Vector3(2.05, 2.6, 5.5)
	if path.contains("car_suv"):
		return Vector3(1.95, 1.8, 4.5)
	if path.contains("tree_pine"):
		return Vector3(3.8, 10.0, 3.8)
	if path.contains("tree_oak"):
		return Vector3(4.5, 8.0, 4.5)
	if path.contains("tree_default"):
		return Vector3(4.2, 7.5, 4.2)
	if path.contains("shrub"):
		return Vector3(1.8, 1.2, 1.8)
	if path.contains("fern"):
		return Vector3(1.6, 1.1, 1.6)
	if path.contains("grass"):
		return Vector3(0.65, 0.45, 0.65)
	if path.contains("mossy_rock"):
		return Vector3(2.0, 1.2, 1.8)
	if path.contains("barrel"):
		return Vector3(0.62, 0.90, 0.62)
	if path.contains("bush"):
		return Vector3(1.8, 1.2, 1.8)
	if path.contains("rock_large"):
		return Vector3(1.8, 1.3, 1.6)
	if path.contains("campfire"):
		return Vector3(1.1, 0.35, 1.1)
	if path.contains("supply_box"):
		return Vector3(0.85, 0.72, 0.85)
	if path.contains("chest"):
		return Vector3(1.1, 0.85, 0.75)
	return Vector3.ONE

func _apply_world_asset_pbr_textures(root: Node, asset_path: String) -> void:
	var normalized_path := asset_path.to_lower()
	for child in root.get_children():
		if child is MeshInstance3D:
			var mesh_instance := child as MeshInstance3D
			if mesh_instance.mesh != null:
				for surface_index in range(mesh_instance.mesh.get_surface_count()):
					var source_material := mesh_instance.get_active_material(surface_index) as BaseMaterial3D
					if source_material == null or source_material.albedo_texture != null:
						continue
					var material_name := source_material.resource_name.to_lower()
					var base_color := source_material.albedo_color
					var category := "concrete"
					if normalized_path.contains("tree") or normalized_path.contains("shrub") or normalized_path.contains("fern") or normalized_path.contains("grass"):
						if material_name.contains("leaf") or material_name.contains("foliage") or material_name.contains("orange") or base_color.g > base_color.r * 1.08:
							category = "foliage"
						else:
							category = "weathered_wood"
					elif normalized_path.contains("car") or normalized_path.contains("ambulance") or normalized_path.contains("barrel"):
						category = "rusted_metal"
					elif normalized_path.contains("crate") or normalized_path.contains("chest") or material_name.contains("wood"):
						category = "weathered_wood"
					elif normalized_path.contains("rock"):
						category = "concrete"
					var texture_root := "res://assets/textures/pbr/" + category + "_"
					var albedo_map := load(texture_root + "albedo.png") as Texture2D
					var normal_map := load(texture_root + "normal.png") as Texture2D
					var roughness_map := load(texture_root + "roughness.png") as Texture2D
					var metallic_map := load(texture_root + "metallic.png") as Texture2D
					if albedo_map == null:
						continue
					var textured_material := source_material.duplicate() as BaseMaterial3D
					if textured_material == null:
						continue
					# GLBs from several free asset packs contain vertex/material colors
					# but no image textures. Supply the project's PBR maps while keeping
					# each source material's authored tint.
					textured_material.albedo_color = base_color.lerp(Color.WHITE, 0.28)
					textured_material.albedo_texture = albedo_map
					textured_material.normal_enabled = normal_map != null
					textured_material.normal_texture = normal_map
					textured_material.normal_scale = 0.52
					textured_material.roughness_texture = roughness_map
					textured_material.roughness = 0.9
					textured_material.metallic_texture = metallic_map
					if category == "rusted_metal":
						textured_material.metallic = 0.12
					textured_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
					mesh_instance.set_surface_override_material(surface_index, textured_material)
		_apply_world_asset_pbr_textures(child, asset_path)


func _world_asset_collision_kind(path: String) -> String:
	var normalized_path := path.to_lower()
	if normalized_path.contains("tree_pine") or normalized_path.contains("tree_oak") or normalized_path.contains("tree_default"):
		return "tree"
	if normalized_path.contains("car_suv") or normalized_path.contains("car_ambulance"):
		return "vehicle"
	if normalized_path.contains("rock") or normalized_path.contains("barrel") or normalized_path.contains("supply_box") or normalized_path.contains("chest") or normalized_path.contains("campfire"):
		return "solid"
	# Shrubs, ferns and grass are intentionally non-solid: the player can move through undergrowth.
	return ""

func _spawn_world_asset(path: String, world_position: Vector3, _legacy_model_scale: float, rotation_y: float, collision_size: Vector3 = Vector3.ZERO, collision_center_y: float = -1.0) -> Node3D:
	var collision_kind := _world_asset_collision_kind(path)
	var packed_model: PackedScene = load(path) as PackedScene
	if packed_model == null:
		push_warning("World model could not be loaded: " + path)
		return null
	var asset_root: Node3D = CharacterBody3D.new() if collision_kind == "vehicle" else Node3D.new()
	asset_root.name = path.get_file().get_basename()
	if collision_kind == "vehicle":
		asset_root.set_script(VehicleControllerScript)
		asset_root.call("configure", self)
	var grounded_position := world_position
	if is_instance_valid(chunk_streamer):
		grounded_position.y = float(chunk_streamer.call("height_at", world_position.x, world_position.z)) + world_position.y
	asset_root.position = grounded_position
	asset_root.scale = Vector3.ONE
	asset_root.rotation.y = rotation_y
	add_child(asset_root)
	if collision_kind == "vehicle":
		vehicles.append(asset_root)
	var instance: Node3D = packed_model.instantiate() as Node3D
	if instance == null:
		asset_root.queue_free()
		return null
	asset_root.add_child(instance)
	_apply_world_asset_pbr_textures(instance, path)
	var target_size := _world_asset_target_size(path)
	ScaleStandards.fit_within_dimensions(instance, target_size)
	# Re-measure after fitting and remove any residual imported-scene pivot offset.
	# This keeps factory/industrial structures resting on the terrain, not above it.
	var fitted_bounds := ScaleStandards.measure_bounds(instance)
	if fitted_bounds.size.y > 0.001:
		instance.position.y -= fitted_bounds.position.y
	_set_asset_visibility_range(instance, 90.0)
	if collision_size != Vector3.ZERO or collision_kind != "":
		var collision := CollisionShape3D.new()
		match collision_kind:
			"tree":
				var trunk := CapsuleShape3D.new()
				trunk.radius = clampf(minf(target_size.x, target_size.z) * 0.075, 0.22, 0.38)
				trunk.height = maxf(target_size.y * 0.32, 2.4)
				collision.shape = trunk
				collision.position = Vector3(target_size.x * 0.5, trunk.height * 0.5, target_size.z * 0.5)
			"building":
				var building_box := BoxShape3D.new()
				building_box.size = target_size * Vector3(0.90, 0.90, 0.90)
				collision.shape = building_box
				# Imported models are shifted so their local bounds start at zero.
				# Their collision boxes must therefore be centered at half-size.
				collision.position = target_size * 0.5
			"vehicle":
				var vehicle_box := BoxShape3D.new()
				vehicle_box.size = target_size * Vector3(0.88, 0.72, 0.90)
				collision.shape = vehicle_box
				collision.position = target_size * 0.5
			"solid":
				var prop_box := BoxShape3D.new()
				prop_box.size = target_size * Vector3(0.82, 0.82, 0.82)
				collision.shape = prop_box
				collision.position = target_size * 0.5
			_:
				var fallback_box := BoxShape3D.new()
				fallback_box.size = target_size
				collision.shape = fallback_box
				collision.position = target_size * 0.5
		if collision_kind == "vehicle":
			asset_root.collision_layer = 1
			asset_root.collision_mask = 1
			asset_root.add_child(collision)
		else:
			var static_body := StaticBody3D.new()
			static_body.name = "AssetCollision"
			static_body.collision_layer = 1
			static_body.collision_mask = 0
			asset_root.add_child(static_body)
			static_body.add_child(collision)
	return asset_root

func _box(parent: Node, pos: Vector3, size: Vector3, color: Color, collision: bool, label: String = "") -> Node3D:
	var body: Node3D = StaticBody3D.new() if collision else Node3D.new()
	body.position = pos
	body.name = label
	parent.add_child(body)
	var mesh: MeshInstance3D = MeshInstance3D.new()
	var shape: BoxMesh = BoxMesh.new()
	shape.size = size
	mesh.mesh = shape
	mesh.material_override = _mat(color, _material_category(label, color))
	body.add_child(mesh)
	if collision:
		var col: CollisionShape3D = CollisionShape3D.new()
		var box: BoxShape3D = BoxShape3D.new()
		box.size = size
		col.shape = box
		body.add_child(col)
	return body

func _cylinder(parent: Node, pos: Vector3, radius: float, height: float, color: Color, collision: bool, label: String = "") -> Node3D:
	var body: Node3D = StaticBody3D.new() if collision else Node3D.new()
	body.position = pos
	body.name = label
	parent.add_child(body)
	var mesh: MeshInstance3D = MeshInstance3D.new()
	var shape: CylinderMesh = CylinderMesh.new()
	shape.top_radius = radius
	shape.bottom_radius = radius
	shape.height = height
	mesh.mesh = shape
	mesh.material_override = _mat(color, _material_category(label, color))
	body.add_child(mesh)
	if collision:
		var col: CollisionShape3D = CollisionShape3D.new()
		var c: CylinderShape3D = CylinderShape3D.new()
		c.radius = radius
		c.height = height
		col.shape = c
		body.add_child(col)
	return body

func _sphere(parent: Node, pos: Vector3, scale_value: Vector3, color: Color, collision: bool, label: String = "") -> Node3D:
	var body: Node3D = StaticBody3D.new() if collision else Node3D.new()
	body.position = pos
	body.scale = scale_value
	body.name = label
	parent.add_child(body)
	var mesh: MeshInstance3D = MeshInstance3D.new()
	mesh.mesh = SphereMesh.new()
	mesh.material_override = _mat(color, _material_category(label, color))
	body.add_child(mesh)
	if collision:
		var col: CollisionShape3D = CollisionShape3D.new()
		var s: SphereShape3D = SphereShape3D.new()
		s.radius = 1.0
		col.shape = s
		body.add_child(col)
	return body

func _material_category(label: String, color: Color) -> String:
	var key := label.to_lower()
	if key.contains("road") or key.contains("asphalt"):
		return "asphalt"
	if key.contains("shore") or key.contains("sand") or key.contains("beach"):
		return "sand"
	if key.contains("crate") or key.contains("wood") or key.contains("fence") or key.contains("trunk") or key.contains("branch"):
		return "weathered_wood"
	if key.contains("barrel") or key.contains("metal") or key.contains("rotor") or key.contains("panel") or key.contains("engine"):
		return "rusted_metal"
	if key.contains("ruin") or key.contains("bunker") or key.contains("concrete") or key.contains("factory"):
		return "concrete"
	if key.contains("ground") or key.contains("soil") or key.contains("grass"):
		return "forest_soil"
	if color.r > 0.25 and color.g < 0.32 and color.b < 0.22:
		return "weathered_wood"
	if color.r > color.g * 1.22 and color.r > 0.27:
		return "rusted_metal"
	if color.g > color.r * 1.08:
		return "foliage"
	return "concrete"

func _mat(color: Color, category: String = "concrete") -> StandardMaterial3D:
	var cache_key := category + "_" + color.to_html(false)
	if _material_cache.has(cache_key):
		return _material_cache[cache_key] as StandardMaterial3D
	var base_path := "res://assets/textures/pbr/" + category + "_"
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.albedo_texture = load(base_path + "albedo.png") as Texture2D
	m.normal_enabled = true
	m.normal_texture = load(base_path + "normal.png") as Texture2D
	m.normal_scale = 0.72
	m.roughness = 0.88
	m.roughness_texture = load(base_path + "roughness.png") as Texture2D
	m.metallic = 0.12 if category == "rusted_metal" else 0.0
	m.metallic_texture = load(base_path + "metallic.png") as Texture2D
	# Keep UV mapping on mobile: triplanar requires three texture samples per channel.
	m.uv1_scale = Vector3(1.6, 1.6, 1.6)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_material_cache[cache_key] = m
	return m

func gather_nearest() -> void:
	var best: Node3D = null
	var best_dist: float = 3.2
	for n in resource_nodes:
		if not is_instance_valid(n) or bool(n.get_meta("depleted", false)):
			continue
		var d: float = player.global_position.distance_to(n.global_position)
		if d < best_dist:
			best_dist = d
			best = n
	for container in loot_containers:
		if not is_instance_valid(container) or bool(container.get_meta("looted", false)):
			continue
		var container_distance: float = player.global_position.distance_to(container.global_position)
		if container_distance < best_dist:
			best_dist = container_distance
			best = container
	for vehicle in vehicles:
		if not is_instance_valid(vehicle):
			continue
		var vehicle_distance: float = player.global_position.distance_to(vehicle.global_position)
		if vehicle_distance < best_dist:
			best_dist = vehicle_distance
			best = vehicle
	if best != null and best.is_in_group("drivable_vehicles"):
		best.call("interact_with_player", player)
		return
	if best == null:
		hud.toast("Рядом нет ресурсов или контейнеров")
		return
	if bool(best.get_meta("loot_container", false)):
		loot_nearest_container(best)
		return
	var kind: String = str(best.get_meta("kind", "wood"))
	var hit_power: int = 2 if player.has_axe and kind != "berries" else 1
	var hp: int = int(best.get_meta("hp")) - hit_power
	best.set_meta("hp", hp)
	if hp <= 0:
		var yield_amount: int = 4 if kind == "wood" and player.has_axe else (3 if kind == "wood" else 2)
		var accepted_amount := yield_amount
		if is_instance_valid(inventory_system):
			accepted_amount = int(inventory_system.call("add_item", kind, yield_amount))
		resources[kind] = int(resources.get(kind, 0)) + accepted_amount
		yield_amount = accepted_amount
		if yield_amount <= 0:
			hud.toast("Рюкзак перегружен")
			return
		if is_instance_valid(progression_system):
			progression_system.call("award", 8, "gather:" + kind)
		EventBus.resource_gathered.emit(kind, yield_amount, best.global_position)
		best.set_meta("depleted", true)
		best.visible = false
		_update_hud()
		if is_instance_valid(av_director):
			av_director.call("play_world_sound", load("res://assets/audio/resource_pickup.wav"), player.global_position, -5.0)
		hud.toast("Получено: " + kind)
	else:
		hud.toast("Удар! Осталось прочности: " + str(hp))

func fire_weapon() -> void:
	if game_over or is_reloading or weapon_fire_cooldown > 0.0:
		return
	var weapon: Dictionary = weapon_definitions.get(current_weapon, weapon_definitions["rifle"])
	if magazine_ammo <= 0:
		hud.toast("Магазин пуст · нажмите ПЕРЕЗАРЯДКА")
		return
	weapon_fire_cooldown = float(weapon["interval"])
	SoundManager.play_sfx(current_weapon, -2.0 if current_weapon == "shotgun" else 0.0, randf_range(0.96, 1.04))
	magazine_ammo -= 1
	magazine_ammo_by_weapon[current_weapon] = magazine_ammo
	notify_noise(player.global_position, 32.0 if current_weapon == "shotgun" else 24.0)
	_spawn_muzzle_flash()
	if is_instance_valid(player) and player.has_method("play_weapon_action"):
		player.play_weapon_action()
		if player.has_method("apply_recoil"):
			player.apply_recoil()
	var ray_origin: Vector3 = player.camera.global_position
	var ray_direction: Vector3 = -player.camera.global_transform.basis.z
	var ray_end: Vector3 = ray_origin + ray_direction * float(weapon["range"])
	var hit_count: int = 1
	if current_weapon == "shotgun":
		hit_count = 5
	var hit_any: bool = false
	for pellet in range(hit_count):
		var spread: Vector3 = Vector3.ZERO
		if current_weapon == "shotgun":
			spread = Vector3(randf_range(-0.035, 0.035), randf_range(-0.035, 0.035), 0.0)
		var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(ray_origin, ray_end + player.camera.global_transform.basis * spread * 30.0)
		query.exclude = [player.get_rid()]
		var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
		if hit.is_empty():
			continue
		hit_any = true
		var collider: Object = hit.get("collider")
		if collider is Node and (collider as Node).has_method("take_damage"):
			var damage: float = float(weapon["damage"])
			if current_weapon == "shotgun":
				damage *= 0.42
			var health_before := float((collider as Node).get("health")) if (collider as Node).get("health") != null else 1.0
			(collider as Node).call("take_damage", damage)
			var health_after := float((collider as Node).get("health")) if (collider as Node).get("health") != null else health_before
			if health_before > 0.0 and health_after <= 0.0 and not (collider as Node).get_meta("xp_awarded", false):
				(collider as Node).set_meta("xp_awarded", true)
				if is_instance_valid(progression_system): progression_system.call("award", 25, "combat")
			if is_instance_valid(av_director):
				av_director.call("play_world_sound", load("res://assets/audio/impact_thud.wav"), hit.get("position", ray_origin), -3.0)
	if hit_any:
		hud.toast("Попадание · %s · %d/%d" % [weapon["name"], magazine_ammo, int(weapon["magazine"])])
	_update_hud()

func _spawn_muzzle_flash() -> void:
	if not is_instance_valid(player) or not is_instance_valid(player.camera):
		return
	var flash := OmniLight3D.new()
	flash.name = "WeaponMuzzleFlash"
	flash.light_color = Color(1.0, 0.66, 0.28)
	flash.light_energy = 1.8
	flash.omni_range = 3.2
	flash.shadow_enabled = false
	flash.global_position = player.camera.global_position + (-player.camera.global_transform.basis.z * 0.55)
	add_child(flash)
	var timer := Timer.new()
	timer.one_shot = true
	timer.wait_time = 0.055
	add_child(timer)
	timer.timeout.connect(func(): flash.queue_free(); timer.queue_free())
	timer.start()

func reload_weapon() -> void:
	if is_reloading:
		return
	var weapon: Dictionary = weapon_definitions.get(current_weapon, weapon_definitions["rifle"])
	var reserve_key: String = str(weapon["reserve_key"])
	var reserve: int = int(resources.get(reserve_key, 0))
	var capacity: int = int(weapon["magazine"])
	if magazine_ammo >= capacity or reserve <= 0:
		hud.toast("Перезарядка не требуется или нет патронов")
		return
	is_reloading = true
	reload_timer = float(weapon["reload"])
	SoundManager.play_sfx("reload", -3.0, randf_range(0.94, 1.06))
	if is_instance_valid(player) and player.has_method("play_reload_animation"):
		player.play_reload_animation()
	hud.toast("Перезарядка: " + weapon["name"])
	_update_hud()

func _finish_reload() -> void:
	var weapon: Dictionary = weapon_definitions.get(current_weapon, weapon_definitions["rifle"])
	var reserve_key: String = str(weapon["reserve_key"])
	var capacity: int = int(weapon["magazine"])
	var needed: int = capacity - magazine_ammo
	var available: int = int(resources.get(reserve_key, 0))
	var loaded: int = mini(needed, available)
	magazine_ammo += loaded
	magazine_ammo_by_weapon[current_weapon] = magazine_ammo
	resources[reserve_key] = available - loaded
	if is_instance_valid(inventory_system): inventory_system.call("remove_item", reserve_key, loaded)
	is_reloading = false
	reload_timer = 0.0
	hud.toast("Заряжено: %d патронов" % loaded)
	_update_hud()

func switch_weapon() -> void:
	var order: Array[String] = ["rifle", "pistol", "shotgun"]
	var index: int = order.find(current_weapon)
	magazine_ammo_by_weapon[current_weapon] = magazine_ammo
	current_weapon = order[(index + 1) % order.size()]
	magazine_ammo = int(magazine_ammo_by_weapon.get(current_weapon, 0))
	is_reloading = false
	reload_timer = 0.0
	if is_instance_valid(player) and player.has_method("set_weapon_model"):
		player.set_weapon_model(current_weapon)
	hud.toast("Оружие: " + str(weapon_definitions[current_weapon]["name"]))
	_update_hud()

func drink_water() -> void:
	if int(resources.get("water", 0)) <= 0:
		hud.toast("Нет чистой воды")
		return
	if player.thirst >= 98.0:
		hud.toast("Жажда уже утолена")
		return
	resources["water"] = int(resources["water"]) - 1
	if is_instance_valid(inventory_system): inventory_system.call("remove_item", "water", 1)
	player.thirst = minf(100.0, player.thirst + 42.0)
	_update_hud()
	hud.toast("Вы выпили воду")

func use_medkit() -> void:
	if int(resources.get("medkit", 0)) <= 0 or player.health >= 98.0:
		hud.toast("Аптечка недоступна")
		return
	resources["medkit"] = int(resources["medkit"]) - 1
	if is_instance_valid(inventory_system): inventory_system.call("remove_item", "medkit", 1)
	player.heal(45.0)
	_update_hud()
	hud.toast("Здоровье восстановлено")

func loot_nearest_container(container: Node3D) -> void:
	if not is_instance_valid(container) or bool(container.get_meta("looted", false)):
		return
	container.set_meta("looted", true)
	var drops: Dictionary = {"wood": randi_range(1, 4), "stone": randi_range(0, 3), "berries": randi_range(0, 2), "water": randi_range(0, 2), "medkit": 1 if randf() < 0.16 else 0, "scrap": randi_range(1, 3), "cloth": randi_range(0, 2), "herbs": randi_range(0, 3), "rifle_ammo": randi_range(4, 16), "pistol_ammo": randi_range(0, 10)}
	# Each major location now has its own useful scavenging profile.
	match str(container.get_meta("facility_id", "")):
		"city_store":
			drops = {"water": randi_range(2, 5), "berries": randi_range(2, 6), "cloth": randi_range(0, 2)}
		"city_pharmacy":
			drops = {"medkit": 1 if randf() < 0.65 else 0, "bandage": randi_range(1, 4), "herbs": randi_range(2, 5), "water": randi_range(0, 2)}
		"fuel_station":
			drops = {"scrap": randi_range(2, 5), "water": randi_range(1, 3), "cloth": randi_range(0, 2), "pistol_ammo": randi_range(0, 5)}
		"fort_sever7":
			drops = {"rifle_ammo": randi_range(12, 30), "pistol_ammo": randi_range(8, 20), "scrap": randi_range(2, 5), "medkit": 1 if randf() < 0.25 else 0, "cloth": randi_range(0, 2)}
		"bio_research":
			drops = {"medkit": 1 if randf() < 0.65 else 0, "herbs": randi_range(3, 7), "cloth": randi_range(2, 5), "water": randi_range(1, 3), "scrap": randi_range(0, 2)}
		"greyhaven_harbor":
			drops = {"scrap": randi_range(4, 8), "wood": randi_range(2, 6), "cloth": randi_range(1, 3), "water": randi_range(1, 3), "pistol_ammo": randi_range(0, 8)}
		"eastpoint_refinery":
			drops = {"scrap": randi_range(4, 9), "stone": randi_range(1, 4), "wood": randi_range(0, 2), "rifle_ammo": randi_range(4, 12), "water": randi_range(0, 2)}
	var summary: String = ""
	for item in drops.keys():
		var amount: int = int(drops[item])
		if amount > 0:
			var accepted_amount := amount
			if is_instance_valid(inventory_system):
				accepted_amount = int(inventory_system.call("add_item", str(item), amount))
			resources[item] = int(resources.get(item, 0)) + accepted_amount
			if accepted_amount <= 0:
				continue
			if not summary.is_empty():
				summary += ", "
			summary += "%s +%d" % [str(item), amount]
	if is_instance_valid(progression_system): progression_system.call("award", 5, "loot")
	hud.toast("Найдено: " + summary)
	_update_hud()

func notify_noise(noise_position: Vector3, radius: float) -> void:
	if radius <= 0.0:
		return
	for agent in get_tree().get_nodes_in_group("hostile_agents"):
		if is_instance_valid(agent) and agent.has_method("hear_noise"):
			agent.call("hear_noise", noise_position, radius)

func attack() -> void:
	# Melee combat will be reintroduced with the new enemy system later.
	SoundManager.play_sfx("impact", -5.0, randf_range(0.9, 1.12))
	if is_instance_valid(player) and player.has_method("play_melee_attack"):
		player.play_melee_attack()
	gather_nearest()

func _sync_legacy_resources_from_inventory() -> void:
	if not is_instance_valid(inventory_system):
		return
	var inventory_items: Dictionary = inventory_system.get("items")
	for item_id in ["wood", "stone", "berries", "water", "medkit", "scrap", "cloth", "herbs", "bandage", "stone_axe", "campfire", "reinforced_wall", "warm_jacket", "rifle_ammo", "pistol_ammo", "shells"]:
		resources[item_id] = int(inventory_items.get(item_id, 0))

func craft(item: String) -> void:
	if item in ["cloth_bandage", "stone_axe", "campfire", "reinforced_wall", "ammo_bundle", "warm_jacket"]:
		if is_instance_valid(crafting_system) and crafting_system.call("enqueue", item, inventory_system, int(progression_system.get("level")) - 1):
			_sync_legacy_resources_from_inventory()
			hud.toast("Рецепт добавлен в очередь")
		else:
			hud.toast("Не хватает материалов или уровня рецепта")
		return
	match item:
		"axe":
			if int(resources.wood) >= 2 and int(resources.stone) >= 1:
				resources.wood -= 2
				resources.stone -= 1
				if is_instance_valid(inventory_system):
					inventory_system.call("remove_item", "wood", 2)
					inventory_system.call("remove_item", "stone", 1)
				player.has_axe = true
				hud.toast("Топор создан · сбор быстрее")
			else:
				hud.toast("Нужно 2 дерева и 1 камень")
		"wall", "foundation", "door", "storage":
			var costs: Dictionary = {"wall": {"wood": 5, "stone": 1}, "foundation": {"wood": 4, "stone": 2}, "door": {"wood": 6, "stone": 0}, "storage": {"wood": 8, "stone": 1}}
			var recipe: Dictionary = costs[item]
			if int(resources.get("wood", 0)) < int(recipe.wood) or int(resources.get("stone", 0)) < int(recipe.stone):
				hud.toast("Недостаточно материалов для постройки")
			else:
				resources.wood -= int(recipe.wood)
				resources.stone -= int(recipe.stone)
				if is_instance_valid(inventory_system):
					inventory_system.call("remove_item", "wood", int(recipe.wood))
					inventory_system.call("remove_item", "stone", int(recipe.stone))
				_build_piece(item)
		_:
			hud.toast("Неизвестный рецепт")
	_update_hud()

func _build_piece(piece_type: String = "wall") -> void:
	var forward: Vector3 = -player.global_transform.basis.z
	var p: Vector3 = player.global_position + forward * 3.0
	var ground_y := float(chunk_streamer.call("height_at", p.x, p.z)) if is_instance_valid(chunk_streamer) else 0.0
	p.y = ground_y + (0.15 if piece_type == "foundation" else (0.75 if piece_type == "storage" else 1.0))
	var size: Vector3 = Vector3(3.0, 2.0, 0.35)
	var color: Color = Color(0.42, 0.29, 0.18)
	if piece_type == "foundation":
		size = Vector3(3.0, 0.3, 3.0)
		color = Color(0.34, 0.32, 0.27)
	elif piece_type == "door":
		size = Vector3(1.0, 2.1, 0.22)
		color = Color(0.30, 0.20, 0.12)
	elif piece_type == "storage":
		size = Vector3(1.2, 1.1, 1.2)
		color = Color(0.26, 0.19, 0.13)
	var piece: Node3D = _box(self, p, size, color, true, "Player " + piece_type.capitalize())
	piece.rotation.y = player.rotation.y
	piece.set_script(BuildingScript)
	piece.call("setup")
	piece.set_meta("piece_type", piece_type)
	built_pieces.append(piece)
	built_count += 1
	EventBus.building_placed.emit(piece_type, piece.global_position)
	SoundManager.play_sfx("build", -5.0, randf_range(0.94, 1.06))
	if is_instance_valid(progression_system):
		progression_system.call("award", 12, "building:" + piece_type)
	hud.toast("Постройка создана: " + piece_type)

func repair_nearest() -> void:
	if resources.wood < 2 or resources.stone < 1:
		hud.toast("Для ремонта нужно 2 дерева и 1 камень")
		return
	var closest: Node3D = null
	var closest_distance: float = 4.5
	for piece in built_pieces:
		if not is_instance_valid(piece):
			continue
		var distance_to_piece: float = player.global_position.distance_to(piece.global_position)
		if distance_to_piece < closest_distance:
			closest_distance = distance_to_piece
			closest = piece
	if closest == null:
		hud.toast("Рядом нет построек для ремонта")
		return
	resources["wood"] = int(resources["wood"]) - 2
	resources["stone"] = int(resources["stone"]) - 1
	if is_instance_valid(inventory_system):
		inventory_system.call("remove_item", "wood", 2)
		inventory_system.call("remove_item", "stone", 1)
	closest.call("repair", 45.0)
	_update_hud()
	hud.toast("Постройка отремонтирована")


func use_bandage() -> void:
	var is_bleeding: bool = is_instance_valid(survival_system) and float(survival_system.get("bleeding_seconds")) > 0.0
	if int(resources.get("bandage", 0)) <= 0 or (player.health >= 98.0 and not is_bleeding):
		hud.toast("Нет бинтов или лечение не требуется")
		return
	resources["bandage"] = int(resources.get("bandage", 0)) - 1
	inventory_system.call("remove_item", "bandage", 1)
	player.heal(22.0)
	if is_instance_valid(survival_system):
		survival_system.call("stop_bleeding")
	_update_hud()

func equip_warm_jacket() -> void:
	if not is_instance_valid(inventory_system) or not bool(inventory_system.call("equip_item", "warm_jacket", "body")):
		hud.toast("Тёплая куртка не найдена или нет места для смены экипировки")
		return
	_sync_legacy_resources_from_inventory()
	hud.toast("Тёплая куртка надета · утепление увеличено")
	_update_hud()

func equip_stone_axe() -> void:
	if not is_instance_valid(inventory_system) or not bool(inventory_system.call("equip_item", "stone_axe", "tool")):
		hud.toast("Каменный топор не найден или нет места для смены экипировки")
		return
	player.has_axe = true
	_sync_legacy_resources_from_inventory()
	hud.toast("Каменный топор экипирован")
	_update_hud()

func unequip_warm_jacket() -> void:
	if not is_instance_valid(inventory_system) or not bool(inventory_system.call("unequip_item", "body")):
		hud.toast("Не удалось снять куртку: проверьте свободное место")
		return
	_sync_legacy_resources_from_inventory()
	hud.toast("Тёплая куртка снята")
	_update_hud()

func unequip_stone_axe() -> void:
	if not is_instance_valid(inventory_system) or not bool(inventory_system.call("unequip_item", "tool")):
		hud.toast("Не удалось убрать топор: проверьте свободное место")
		return
	player.has_axe = false
	_sync_legacy_resources_from_inventory()
	hud.toast("Топор убран")
	_update_hud()

func place_campfire() -> void:
	if int(resources.get("campfire", 0)) <= 0:
		hud.toast("Нет готового костра")
		return
	resources["campfire"] = int(resources.get("campfire", 0)) - 1
	inventory_system.call("remove_item", "campfire", 1)
	var forward: Vector3 = -player.global_transform.basis.z
	var position: Vector3 = player.global_position + forward * 2.2
	position.y = float(chunk_streamer.call("height_at", position.x, position.z)) + 0.25
	_create_campfire(position)
	_update_hud()
	hud.toast("Костёр установлен")

func _create_campfire(world_position: Vector3) -> Node3D:
	var fire := Node3D.new()
	fire.name = "Placed Campfire"
	fire.position = world_position
	add_child(fire)
	_cylinder(fire, Vector3.ZERO, 0.55, 0.35, Color(0.22, 0.19, 0.15), true, "Campfire stones")
	_sphere(fire, Vector3(0, 0.48, 0), Vector3(0.28, 0.58, 0.28), Color(1.0, 0.34, 0.06), false, "Campfire flame")
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.48, 0.18)
	light.light_energy = 1.8
	light.omni_range = 9.0
	light.position.y = 1.0
	fire.add_child(light)
	campfires.append(fire)
	return fire

func _serialize_campfires() -> Array:
	var result: Array = []
	for fire in campfires:
		if is_instance_valid(fire):
			result.append([fire.position.x, fire.position.y, fire.position.z])
	return result

func _serialize_vehicles() -> Array:
	var result: Array = []
	for vehicle in vehicles:
		if is_instance_valid(vehicle) and vehicle.has_method("serialize_state"):
			result.append(vehicle.call("serialize_state"))
	return result

func _restore_vehicles(saved: Array) -> void:
	for index in range(mini(vehicles.size(), saved.size())):
		if is_instance_valid(vehicles[index]) and saved[index] is Dictionary and vehicles[index].has_method("restore_state"):
			vehicles[index].call("restore_state", saved[index])

func _restore_campfires(saved: Array) -> void:
	for fire in campfires:
		if is_instance_valid(fire): fire.queue_free()
	campfires.clear()
	for entry in saved:
		if entry is Array and entry.size() >= 3:
			_create_campfire(Vector3(float(entry[0]), float(entry[1]), float(entry[2])))

func place_reinforced_wall() -> void:
	if int(resources.get("reinforced_wall", 0)) <= 0:
		hud.toast("Нет укреплённой стены")
		return
	resources["reinforced_wall"] = int(resources.get("reinforced_wall", 0)) - 1
	inventory_system.call("remove_item", "reinforced_wall", 1)
	_build_piece("wall")
	if not built_pieces.is_empty():
		built_pieces.back().set("max_health", 420.0)
		built_pieces.back().call("set_health", 420.0)
	_update_hud()

func consume_berries() -> void:
	if int(resources.get("berries", 0)) <= 0:
		hud.toast("Нет ягод в инвентаре")
		return
	if player.hunger >= 98.0:
		hud.toast("Вы не голодны")
		return
	resources["berries"] = int(resources["berries"]) - 1
	if is_instance_valid(inventory_system): inventory_system.call("remove_item", "berries", 1)
	player.hunger = minf(100.0, player.hunger + 24.0)
	player.health = minf(100.0, player.health + 3.0)
	_update_hud()
	hud.toast("Съедены ягоды · голод восстановлен")


func _update_hud() -> void:
	if hud:
		hud.set_stats(player.health, player.hunger, player.thirst, resources, int(day_time / DAY_LENGTH_SECONDS) + 1, magazine_ammo, int(weapon_definitions[current_weapon]["magazine"]), current_weapon, int(resources.get(str(weapon_definitions[current_weapon]["reserve_key"]), 0)), player.stamina)
		if hud.has_method("set_environment_status") and is_instance_valid(survival_system):
			hud.call("set_environment_status", str(GameState.current_season_id), current_biome_id, survival_system.call("get_status"), float(inventory_system.call("get_weight")) if is_instance_valid(inventory_system) else 0.0, int(progression_system.get("level")) if is_instance_valid(progression_system) else 1)

func _show_game_over() -> void:
	if game_over:
		return
	game_over = true
	GameState.last_death_position = player.global_position
	GameState.has_last_death_position = true
	hud.show_game_over(int(day_time))

func host_multiplayer() -> void:
	if is_instance_valid(network_session):
		network_session.call("host_game", 2456)

func join_multiplayer(address: String) -> void:
	if is_instance_valid(network_session):
		network_session.call("join_game", address, 2456)

func leave_multiplayer() -> void:
	if is_instance_valid(network_session):
		network_session.call("leave_game")

func restart() -> void:
	get_tree().reload_current_scene()

func _serialize_built_pieces() -> Array:
	var result: Array = []
	for piece in built_pieces:
		if not is_instance_valid(piece):
			continue
		result.append({"type": str(piece.get_meta("piece_type", "wall")), "position": [piece.position.x, piece.position.y, piece.position.z], "rotation": piece.rotation.y, "health": float(piece.get("health"))})
	return result

func _restore_built_pieces(saved: Array) -> void:
	for piece in built_pieces:
		if is_instance_valid(piece):
			piece.queue_free()
	built_pieces.clear()
	for entry in saved:
		if not (entry is Dictionary):
			continue
		var position_data: Array = entry.get("position", [0.0, 1.0, 0.0])
		var piece_type: String = str(entry.get("type", "wall"))
		var size: Vector3 = Vector3(3.0, 2.0, 0.35)
		var color: Color = Color(0.42, 0.29, 0.18)
		if piece_type == "foundation":
			size = Vector3(3.0, 0.3, 3.0)
			color = Color(0.34, 0.32, 0.27)
		elif piece_type == "door":
			size = Vector3(1.0, 2.1, 0.22)
			color = Color(0.30, 0.20, 0.12)
		elif piece_type == "storage":
			size = Vector3(1.2, 1.1, 1.2)
			color = Color(0.26, 0.19, 0.13)
		var piece: Node3D = _box(self, Vector3(float(position_data[0]), float(position_data[1]), float(position_data[2])), size, color, true, "Player " + piece_type.capitalize())
		piece.rotation.y = float(entry.get("rotation", 0.0))
		piece.set_script(BuildingScript)
		piece.call("setup")
		piece.set_meta("piece_type", piece_type)
		if piece.has_method("set_health"):
			piece.call("set_health", float(entry.get("health", 250.0)))
		built_pieces.append(piece)

func _serialize_resource_nodes() -> Array:
	var result: Array = []
	for resource_node in resource_nodes:
		if not is_instance_valid(resource_node):
			result.append({"depleted": true})
			continue
		result.append({"kind": str(resource_node.get_meta("kind", "wood")), "hp": int(resource_node.get_meta("hp", 1)), "depleted": bool(resource_node.get_meta("depleted", false)), "position": [resource_node.position.x, resource_node.position.y, resource_node.position.z]})
	return result

func _restore_resource_nodes(saved: Array) -> void:
	for index in range(mini(saved.size(), resource_nodes.size())):
		var resource_node: Node3D = resource_nodes[index]
		if not is_instance_valid(resource_node) or not (saved[index] is Dictionary):
			continue
		var entry: Dictionary = saved[index]
		var pos: Array = entry.get("position", [resource_node.position.x, resource_node.position.y, resource_node.position.z])
		resource_node.position = Vector3(float(pos[0]), float(pos[1]), float(pos[2]))
		resource_node.set_meta("kind", str(entry.get("kind", "wood")))
		resource_node.set_meta("hp", int(entry.get("hp", 1)))
		var depleted: bool = bool(entry.get("depleted", false))
		resource_node.set_meta("depleted", depleted)
		resource_node.visible = not depleted

func _serialize_loot_containers() -> Array:
	var result: Array = []
	for container in loot_containers:
		if is_instance_valid(container):
			result.append({"looted": bool(container.get_meta("looted", false)), "position": [container.position.x, container.position.y, container.position.z], "rotation": container.rotation.y})
	return result

func _restore_loot_containers(saved: Array) -> void:
	for index in range(mini(saved.size(), loot_containers.size())):
		var container: Node3D = loot_containers[index]
		if not is_instance_valid(container) or not (saved[index] is Dictionary):
			continue
		var entry: Dictionary = saved[index]
		var pos: Array = entry.get("position", [container.position.x, container.position.y, container.position.z])
		container.position = Vector3(float(pos[0]), float(pos[1]), float(pos[2]))
		container.rotation.y = float(entry.get("rotation", container.rotation.y))
		container.set_meta("looted", bool(entry.get("looted", false)))

func _write_legacy_save(data: Dictionary) -> Error:
	var destination := "user://survival_save.json"
	var temporary := destination + ".tmp"
	var backup_new := destination + ".bak.new"
	var backup := destination + ".bak"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify(data))
	file.flush()
	var write_error := file.get_error()
	file.close()
	if write_error != OK:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(temporary))
		return write_error
	var absolute_destination := ProjectSettings.globalize_path(destination)
	var absolute_temporary := ProjectSettings.globalize_path(temporary)
	var absolute_backup_new := ProjectSettings.globalize_path(backup_new)
	var had_previous := FileAccess.file_exists(destination)
	if had_previous:
		if FileAccess.file_exists(backup_new):
			DirAccess.remove_absolute(absolute_backup_new)
		var backup_error := DirAccess.rename_absolute(absolute_destination, absolute_backup_new)
		if backup_error != OK:
			DirAccess.remove_absolute(absolute_temporary)
			return backup_error
	var replace_error := DirAccess.rename_absolute(absolute_temporary, absolute_destination)
	if replace_error != OK:
		if had_previous and FileAccess.file_exists(backup_new):
			DirAccess.rename_absolute(absolute_backup_new, absolute_destination)
		DirAccess.remove_absolute(absolute_temporary)
		return replace_error
	if had_previous and FileAccess.file_exists(backup_new):
		if FileAccess.file_exists(backup):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(backup))
		DirAccess.rename_absolute(absolute_backup_new, ProjectSettings.globalize_path(backup))
	return OK

func _read_legacy_save(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	return parsed if parsed is Dictionary else {}

func save_game() -> void:
	var data: Dictionary = {"version": 5, "pos": [player.global_position.x, player.global_position.y, player.global_position.z], "resources": resources, "health": player.health, "hunger": player.hunger, "thirst": player.thirst, "stamina": player.stamina, "has_axe": player.has_axe, "day_time": day_time, "ammo": magazine_ammo, "weapon": current_weapon, "magazines": magazine_ammo_by_weapon, "is_reloading": false, "built_count": built_count, "built_pieces": _serialize_built_pieces(), "looted_containers": _serialize_loot_containers(), "resource_nodes": _serialize_resource_nodes(), "inventory": inventory_system.call("serialize") if is_instance_valid(inventory_system) else {}, "survival": survival_system.call("get_status") if is_instance_valid(survival_system) else {}, "progression": progression_system.call("serialize") if is_instance_valid(progression_system) else {}, "crafting": crafting_system.call("serialize") if is_instance_valid(crafting_system) else {}, "campfires": _serialize_campfires(), "vehicles": _serialize_vehicles(), "world_seed": GameState.world_seed, "season": str(GameState.current_season_id)}
	# Versioned SaveManager slot is authoritative; legacy file remains a recoverable fallback.
	var slot_error: Error = SaveManager.save_slot("autosave", data)
	var legacy_error: Error = _write_legacy_save(data)
	if slot_error != OK and legacy_error != OK and is_instance_valid(hud):
		hud.toast("Ошибка сохранения · проверьте свободное место")

func load_game() -> void:
	var data: Variant = SaveManager.load_slot("autosave")
	if data == null or not (data is Dictionary) or data.is_empty():
		data = _read_legacy_save("user://survival_save.json")
	if data == null or not (data is Dictionary) or data.is_empty():
		data = _read_legacy_save("user://survival_save.json.bak")
	if data == null or not (data is Dictionary) or data.is_empty():
		hud.toast("Сохранение не найдено или повреждено")
		return
	if data is Dictionary:
		# Restore the saved world seed before regenerating streamed terrain around the save point.
		GameState.world_seed = int(data.get("world_seed", GameState.world_seed))
		var saved_pos: Array = data.get("pos", [0.0, 1.2, 0.0])
		var destination := Vector3(float(saved_pos[0]), float(saved_pos[1]), float(saved_pos[2]))
		# Preload destination chunks and collision before teleporting the player.
		# This avoids a brief fall through unloaded terrain when loading a distant save.
		if is_instance_valid(chunk_streamer):
			chunk_streamer.call("preload_area_at", destination)
			await get_tree().physics_frame
			await get_tree().physics_frame
			player.global_position = destination
			player.velocity = Vector3.ZERO
			chunk_streamer.call("configure", player, int(GameState.world_seed))
			await get_tree().physics_frame
			await get_tree().physics_frame
			var ground_y := float(chunk_streamer.call("height_at", destination.x, destination.z))
			var ground_query := PhysicsRayQueryParameters3D.create(
				Vector3(destination.x, ground_y + 12.0, destination.z),
				Vector3(destination.x, ground_y - 20.0, destination.z)
			)
			ground_query.collision_mask = 1
			ground_query.exclude = [player.get_rid()]
			var ground_hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(ground_query)
			if not ground_hit.is_empty():
				var hit_position: Vector3 = ground_hit["position"]
				ground_y = hit_position.y
			destination.y = ground_y + 1.12
		player.global_position = destination
		player.velocity = Vector3.ZERO
		var saved_resources: Dictionary = data.get("resources", resources)
		resources = saved_resources
		player.health = float(data.get("health", 100))
		player.hunger = float(data.get("hunger", 100))
		player.thirst = float(data.get("thirst", 100))
		player.stamina = float(data.get("stamina", 100))
		day_time = float(data.get("day_time", day_time))
		GameState.set_world_time(day_time)
		magazine_ammo = int(data.get("ammo", magazine_ammo))
		current_weapon = str(data.get("weapon", current_weapon))
		if not weapon_definitions.has(current_weapon):
			current_weapon = "rifle"
		magazine_ammo_by_weapon = data.get("magazines", magazine_ammo_by_weapon)
		magazine_ammo = int(magazine_ammo_by_weapon.get(current_weapon, magazine_ammo))
		if is_instance_valid(player) and player.has_method("set_weapon_model"):
			player.set_weapon_model(current_weapon)
		_restore_built_pieces(data.get("built_pieces", []))
		_restore_loot_containers(data.get("looted_containers", []))
		_restore_resource_nodes(data.get("resource_nodes", []))
		if is_instance_valid(inventory_system):
			if data.has("inventory"):
				inventory_system.call("restore", data.get("inventory", {}))
			else:
				inventory_system.set("items", {})
				for legacy_item in resources.keys():
					inventory_system.call("add_item", str(legacy_item), int(resources[legacy_item]))
			var restored_equipment: Dictionary = inventory_system.get("equipment")
			player.has_axe = bool(data.get("has_axe", str(restored_equipment.get("tool", "")) == "stone_axe"))
			if str(restored_equipment.get("tool", "")) == "stone_axe":
				player.has_axe = true
			_sync_legacy_resources_from_inventory()
		if is_instance_valid(survival_system):
			survival_system.call("restore", data.get("survival", {}))
		if is_instance_valid(progression_system):
			progression_system.call("restore", data.get("progression", {}))
		if is_instance_valid(crafting_system):
			crafting_system.call("restore", data.get("crafting", {}))
		_restore_campfires(data.get("campfires", []))
		_restore_vehicles(data.get("vehicles", []))
		if data.has("season"):
			var restored_season := str(data["season"])
			GameState.current_season_id = StringName(restored_season)
			if is_instance_valid(season_manager): season_manager.set("season_id", restored_season)
			if is_instance_valid(chunk_streamer): chunk_streamer.call("set_season", restored_season)
		built_count = int(data.get("built_count", built_count))
		_update_day_night()
		_update_hud()
		hud.toast("Игра загружена")
