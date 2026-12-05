extends Node3D
## Standalone visual and collision preview for the original procedural Scots pine.

const PineTreeFactoryScript = preload("res://scripts/world/pine_tree_factory.gd")


func _ready() -> void:
	_build_environment()
	_build_floor()
	_build_tree()
	_build_camera_and_label()


func _build_environment() -> void:
	var world := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = Sky.new()
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color(0.10, 0.19, 0.30)
	sky_material.sky_horizon_color = Color(0.55, 0.63, 0.66)
	sky_material.ground_bottom_color = Color(0.12, 0.16, 0.13)
	sky_material.ground_horizon_color = Color(0.35, 0.40, 0.34)
	environment.sky.sky_material = sky_material
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_energy = 0.85
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	world.environment = environment
	add_child(world)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48.0, -32.0, 0.0)
	sun.light_energy = 1.35
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 35.0
	add_child(sun)


func _build_floor() -> void:
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(32.0, 32.0)
	var floor := MeshInstance3D.new()
	floor.name = "PreviewGround"
	floor.mesh = floor_mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.20, 0.25, 0.18)
	material.roughness = 1.0
	floor.material_override = material
	floor.position.y = -0.035
	add_child(floor)

	var ground_body := StaticBody3D.new()
	ground_body.name = "PreviewGroundCollision"
	var ground_shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(32.0, 0.1, 32.0)
	ground_shape.shape = box
	ground_shape.position.y = -0.05
	ground_body.add_child(ground_shape)
	add_child(ground_body)


func _build_tree() -> void:
	var tree_mesh := MeshInstance3D.new()
	tree_mesh.name = "OriginalScotsPine"
	tree_mesh.mesh = PineTreeFactoryScript.build_mesh(8262026)
	add_child(tree_mesh)

	var trunk_body := StaticBody3D.new()
	trunk_body.name = "PineTrunkCollision"
	trunk_body.collision_layer = 1
	trunk_body.collision_mask = 0
	var trunk_shape := CollisionShape3D.new()
	trunk_shape.shape = PineTreeFactoryScript.make_trunk_collision()
	trunk_shape.position.y = PineTreeFactoryScript.TRUNK_COLLISION_HEIGHT * 0.5
	trunk_body.add_child(trunk_shape)
	add_child(trunk_body)


func _build_camera_and_label() -> void:
	var camera := Camera3D.new()
	camera.current = true
	camera.fov = 42.0
	camera.position = Vector3(21.0, 13.0, 25.0)
	camera.look_at(Vector3(0.0, 7.5, 0.0), Vector3.UP)
	add_child(camera)

	var label := Label3D.new()
	label.text = "LAST ISLAND  |  SCOTS PINE  |  16 m"
	label.position = Vector3(0.0, 17.0, 0.0)
	label.font_size = 44
	label.pixel_size = 0.004
	label.modulate = Color(1.0, 0.94, 0.78)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	add_child(label)
