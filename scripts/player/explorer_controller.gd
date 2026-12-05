extends CharacterBody3D
## Temporary human-shaped exploration character for the map prototype.

const WALK_SPEED: float = 5.2
const RUN_SPEED: float = 9.0
const JUMP_VELOCITY: float = 5.2
const MOUSE_SENSITIVITY: float = 0.0025
const FLY_SPEED: float = 22.0
const FLY_BOOST: float = 65.0

var is_dev_flying: bool = false
var camera_yaw: float = 0.0
var camera_pitch: float = 0.18
var camera_pivot: Node3D
var view_camera: Camera3D
var fly_button: Button
var status_label: Label
var gravity_value: float = float(ProjectSettings.get_setting("physics/3d/default_gravity"))

func _ready() -> void:
	name = "Player_Explorer"
	_build_collision()
	_build_human_figure()
	_build_camera()
	_build_hud()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _build_collision() -> void:
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.38
	capsule.height = 1.8
	var collision := CollisionShape3D.new()
	collision.shape = capsule
	collision.position.y = 0.9
	add_child(collision)

func _material(color: Color, roughness: float = 0.82) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	return material

func _add_capsule(parent: Node3D, node_name: String, radius: float, height: float, pos: Vector3, color: Color) -> MeshInstance3D:
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = node_name
	var capsule_mesh := CapsuleMesh.new()
	capsule_mesh.radius = radius
	capsule_mesh.height = height
	mesh_instance.mesh = capsule_mesh
	mesh_instance.position = pos
	mesh_instance.material_override = _material(color)
	parent.add_child(mesh_instance)
	return mesh_instance

func _add_sphere(parent: Node3D, node_name: String, radius: float, pos: Vector3, color: Color) -> MeshInstance3D:
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = node_name
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 2.0
	mesh_instance.mesh = sphere
	mesh_instance.position = pos
	mesh_instance.material_override = _material(color)
	parent.add_child(mesh_instance)
	return mesh_instance

func _build_human_figure() -> void:
	var figure := Node3D.new()
	figure.name = "Human_Explorer_Model"
	add_child(figure)
	var jacket := Color(0.16, 0.22, 0.19)
	var pants := Color(0.12, 0.15, 0.17)
	var boots := Color(0.055, 0.06, 0.065)
	var skin := Color(0.68, 0.48, 0.35)
	var shirt := Color(0.24, 0.29, 0.25)

	_add_capsule(figure, "Torso_Jacket", 0.31, 0.78, Vector3(0.0, 1.22, 0.0), jacket)
	_add_capsule(figure, "Neck", 0.105, 0.19, Vector3(0.0, 1.69, 0.0), skin)
	_add_sphere(figure, "Head", 0.22, Vector3(0.0, 1.91, 0.0), skin)
	_add_sphere(figure, "Hair", 0.225, Vector3(0.0, 2.035, 0.015), Color(0.12, 0.085, 0.06))
	_add_capsule(figure, "Left_Leg", 0.145, 0.82, Vector3(-0.17, 0.48, 0.0), pants)
	_add_capsule(figure, "Right_Leg", 0.145, 0.82, Vector3(0.17, 0.48, 0.0), pants)
	_add_capsule(figure, "Left_Boot", 0.13, 0.30, Vector3(-0.17, 0.13, -0.055), boots)
	_add_capsule(figure, "Right_Boot", 0.13, 0.30, Vector3(0.17, 0.13, -0.055), boots)
	var left_arm := _add_capsule(figure, "Left_Arm", 0.105, 0.72, Vector3(-0.39, 1.23, 0.0), jacket)
	left_arm.rotation.z = deg_to_rad(-10.0)
	var right_arm := _add_capsule(figure, "Right_Arm", 0.105, 0.72, Vector3(0.39, 1.23, 0.0), jacket)
	right_arm.rotation.z = deg_to_rad(10.0)
	_add_sphere(figure, "Left_Hand", 0.105, Vector3(-0.43, 0.84, 0.0), skin)
	_add_sphere(figure, "Right_Hand", 0.105, Vector3(0.43, 0.84, 0.0), skin)
	_add_capsule(figure, "Shirt_Collar", 0.12, 0.16, Vector3(0.0, 1.61, -0.015), shirt)

func _build_camera() -> void:
	camera_pivot = Node3D.new()
	camera_pivot.name = "CameraPivot"
	camera_pivot.position = Vector3(0.0, 1.55, 0.0)
	add_child(camera_pivot)
	view_camera = Camera3D.new()
	view_camera.name = "ThirdPersonCamera"
	view_camera.position = Vector3(0.0, 0.85, 5.2)
	view_camera.rotation.x = camera_pitch
	view_camera.current = true
	view_camera.fov = 72.0
	camera_pivot.add_child(view_camera)

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	layer.name = "ExplorerHUD"
	add_child(layer)
	var panel := PanelContainer.new()
	panel.position = Vector2(18.0, 18.0)
	panel.custom_minimum_size = Vector2(230.0, 0.0)
	layer.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 7)
	panel.add_child(column)
	fly_button = Button.new()
	fly_button.text = "ПОЛЁТ DEV  [F6]"
	fly_button.custom_minimum_size = Vector2(210.0, 42.0)
	fly_button.pressed.connect(_toggle_dev_flight)
	column.add_child(fly_button)
	status_label = Label.new()
	status_label.text = "РЕЖИМ: ИССЛЕДОВАНИЕ"
	column.add_child(status_label)
	var help := Label.new()
	help.text = "WASD — движение | Shift — бег\nПробел — прыжок | Мышь — камера\nF6 — полёт DEV | Esc — курсор"
	column.add_child(help)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var motion := event as InputEventMouseMotion
		camera_yaw -= motion.relative.x * MOUSE_SENSITIVITY
		camera_pitch = clampf(camera_pitch - motion.relative.y * MOUSE_SENSITIVITY, -0.85, 0.35)
		camera_pivot.rotation = Vector3(camera_pitch, camera_yaw, 0.0)
	elif event is InputEventKey and event.pressed and not event.echo:
		var key_event := event as InputEventKey
		if key_event.keycode == KEY_F6:
			_toggle_dev_flight()
		elif key_event.keycode == KEY_ESCAPE:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _physics_process(delta: float) -> void:
	if is_dev_flying:
		_process_flight(delta)
	else:
		_process_walking(delta)

func _movement_input() -> Vector2:
	var x: float = (1.0 if Input.is_key_pressed(KEY_D) else 0.0) - (1.0 if Input.is_key_pressed(KEY_A) else 0.0)
	var y: float = (1.0 if Input.is_key_pressed(KEY_S) else 0.0) - (1.0 if Input.is_key_pressed(KEY_W) else 0.0)
	return Vector2(x, y).normalized()

func _process_walking(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= gravity_value * delta
	elif Input.is_key_pressed(KEY_SPACE):
		velocity.y = JUMP_VELOCITY

	var input_vector := _movement_input()
	var forward := Vector3(sin(camera_yaw), 0.0, -cos(camera_yaw))
	var right := Vector3(cos(camera_yaw), 0.0, sin(camera_yaw))
	var direction := (right * input_vector.x + forward * -input_vector.y).normalized()
	var speed: float = RUN_SPEED if Input.is_key_pressed(KEY_SHIFT) else WALK_SPEED
	if direction.length() > 0.01:
		velocity.x = direction.x * speed
		velocity.z = direction.z * speed
		rotation.y = camera_yaw
	else:
		velocity.x = move_toward(velocity.x, 0.0, WALK_SPEED * 5.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, WALK_SPEED * 5.0 * delta)
	move_and_slide()

func _process_flight(delta: float) -> void:
	var input_vector := _movement_input()
	var forward := -camera_pivot.global_transform.basis.z
	var right := camera_pivot.global_transform.basis.x
	var vertical: float = (1.0 if Input.is_key_pressed(KEY_E) else 0.0) - (1.0 if Input.is_key_pressed(KEY_Q) else 0.0)
	var direction := (right * input_vector.x + forward * -input_vector.y + Vector3.UP * vertical).normalized()
	var speed: float = FLY_BOOST if Input.is_key_pressed(KEY_SHIFT) else FLY_SPEED
	velocity = direction * speed
	global_position += velocity * delta

func _toggle_dev_flight() -> void:
	is_dev_flying = not is_dev_flying
	velocity = Vector3.ZERO
	set_collision_layer(0 if is_dev_flying else 2)
	set_collision_mask(0 if is_dev_flying else 1)
	fly_button.text = "ВЫХОД DEV  [F6]" if is_dev_flying else "ПОЛЁТ DEV  [F6]"
	status_label.text = "РЕЖИМ: СВОБОДНЫЙ ПОЛЁТ" if is_dev_flying else "РЕЖИМ: ИССЛЕДОВАНИЕ"
