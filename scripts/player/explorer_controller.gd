extends CharacterBody3D
## Mobile third-person explorer for the LastIsland Android prototype.

const WALK_SPEED: float = 4.8
const RUN_SPEED: float = 7.8
const JUMP_VELOCITY: float = 5.0
const MOUSE_SENSITIVITY: float = 0.0025
const TOUCH_SENSITIVITY: float = 0.004
const FLY_SPEED: float = 20.0
const FLY_BOOST: float = 48.0
const JOYSTICK_RADIUS: float = 76.0
const STANCE_STAND: int = 0
const STANCE_CROUCH: int = 1
const STANCE_PRONE: int = 2

var is_dev_flying: bool = false
var camera_yaw: float = 0.0
var camera_pitch: float = 0.12
var camera_pivot: Node3D
var view_camera: Camera3D
var fly_button: Button
var status_label: Label
var jump_requested: bool = false
var sprint_enabled: bool = false
var joystick_vector: Vector2 = Vector2.ZERO
var joystick_finger: int = -1
var camera_finger: int = -1
var camera_last_position: Vector2 = Vector2.ZERO
var joystick_origin: Vector2 = Vector2.ZERO
var dev_vertical: float = 0.0
var current_stance: int = STANCE_STAND
var player_collision: CollisionShape3D
var joystick_base: ColorRect
var joystick_knob: ColorRect
var joystick_center: Vector2 = Vector2.ZERO
var touch_root: Control
var figure: Node3D
var left_leg: MeshInstance3D
var right_leg: MeshInstance3D
var left_arm: MeshInstance3D
var right_arm: MeshInstance3D
var gravity_value: float = float(ProjectSettings.get_setting("physics/3d/default_gravity"))

func _ready() -> void:
	name = "Player_Blonde_Soldier"
	_build_collision()
	_build_human_figure()
	_build_camera()
	_build_mobile_hud()
	_refresh_hud()
	if not OS.has_feature("mobile"):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _build_collision() -> void:
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.34
	capsule.height = 1.8
	player_collision = CollisionShape3D.new()
	player_collision.shape = capsule
	player_collision.position.y = 0.9
	add_child(player_collision)

func _material(color: Color, roughness: float = 0.84, metallic: float = 0.0) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = metallic
	return material

func _add_capsule(parent: Node3D, node_name: String, radius: float, height: float, pos: Vector3, color: Color) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	item.name = node_name
	var mesh := CapsuleMesh.new()
	mesh.radius = radius
	mesh.height = height
	mesh.radial_segments = 12
	mesh.rings = 6
	item.mesh = mesh
	item.position = pos
	item.material_override = _material(color)
	parent.add_child(item)
	return item

func _add_box(parent: Node3D, node_name: String, size: Vector3, pos: Vector3, color: Color) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	item.name = node_name
	var mesh := BoxMesh.new()
	mesh.size = size
	item.mesh = mesh
	item.position = pos
	item.material_override = _material(color)
	parent.add_child(item)
	return item

func _add_sphere(parent: Node3D, node_name: String, radius: float, pos: Vector3, color: Color) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	item.name = node_name
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 16
	mesh.rings = 8
	item.mesh = mesh
	item.position = pos
	item.material_override = _material(color)
	parent.add_child(item)
	return item

func _build_human_figure() -> void:
	figure = Node3D.new()
	figure.name = "Blonde_Female_Soldier_Model"
	add_child(figure)

	var uniform := Color(0.20, 0.25, 0.17)
	var uniform_light := Color(0.29, 0.33, 0.22)
	var vest_color := Color(0.12, 0.16, 0.12)
	var webbing := Color(0.36, 0.34, 0.23)
	var pants := Color(0.19, 0.23, 0.16)
	var boots := Color(0.075, 0.068, 0.052)
	var skin := Color(0.88, 0.68, 0.55)
	var blonde := Color(0.83, 0.62, 0.32)
	var blonde_light := Color(0.96, 0.78, 0.48)

	# Fitted uniform silhouette, waist and hips.
	_add_capsule(figure, "Combat_Shirt", 0.265, 0.72, Vector3(0.0, 1.22, 0.0), uniform)
	_add_sphere(figure, "Waist", 0.235, Vector3(0.0, 0.91, 0.0), uniform)
	_add_capsule(figure, "Tactical_Trousers_Hips", 0.285, 0.38, Vector3(0.0, 0.82, 0.0), pants)
	_add_capsule(figure, "Neck", 0.095, 0.18, Vector3(0.0, 1.68, 0.0), skin)
	_add_sphere(figure, "Face", 0.205, Vector3(0.0, 1.91, 0.0), skin)

	# Blonde hair cap, long side locks and rear hair.
	_add_sphere(figure, "Blonde_Hair_Cap", 0.218, Vector3(0.0, 2.035, 0.025), blonde)
	_add_capsule(figure, "Hair_Back", 0.145, 0.58, Vector3(0.0, 1.78, 0.105), blonde)
	var hair_left := _add_capsule(figure, "Hair_Left_Long_Lock", 0.075, 0.68, Vector3(-0.19, 1.78, -0.015), blonde_light)
	hair_left.rotation.z = deg_to_rad(-9.0)
	var hair_right := _add_capsule(figure, "Hair_Right_Long_Lock", 0.075, 0.68, Vector3(0.19, 1.78, -0.015), blonde_light)
	hair_right.rotation.z = deg_to_rad(9.0)
	_add_capsule(figure, "Hair_Front_Left", 0.055, 0.42, Vector3(-0.13, 1.91, -0.16), blonde)
	_add_capsule(figure, "Hair_Front_Right", 0.055, 0.42, Vector3(0.13, 1.91, -0.16), blonde)
	_add_sphere(figure, "Eye_Left", 0.025, Vector3(-0.075, 1.93, -0.188), Color(0.20, 0.48, 0.62))
	_add_sphere(figure, "Eye_Right", 0.025, Vector3(0.075, 1.93, -0.188), Color(0.20, 0.48, 0.62))
	_add_capsule(figure, "Eyebrow_Left", 0.018, 0.09, Vector3(-0.075, 1.98, -0.19), Color(0.40, 0.27, 0.14))
	_add_capsule(figure, "Eyebrow_Right", 0.018, 0.09, Vector3(0.075, 1.98, -0.19), Color(0.40, 0.27, 0.14))

	# Tactical vest, shoulder straps, belt and utility pouches.
	_add_capsule(figure, "Tactical_Vest", 0.285, 0.58, Vector3(0.0, 1.29, -0.025), vest_color)
	_add_box(figure, "Vest_Front_Panel", Vector3(0.34, 0.43, 0.055), Vector3(0.0, 1.31, -0.27), uniform_light)
	_add_box(figure, "Vest_Pouch_Left", Vector3(0.12, 0.15, 0.09), Vector3(-0.17, 1.19, -0.29), webbing)
	_add_box(figure, "Vest_Pouch_Right", Vector3(0.12, 0.15, 0.09), Vector3(0.17, 1.19, -0.29), webbing)
	_add_box(figure, "Utility_Belt", Vector3(0.53, 0.09, 0.38), Vector3(0.0, 0.98, 0.0), webbing)
	_add_box(figure, "Belt_Buckle", Vector3(0.09, 0.07, 0.035), Vector3(0.0, 0.98, -0.205), Color(0.55, 0.49, 0.31))
	_add_box(figure, "Left_Hip_Pouch", Vector3(0.13, 0.18, 0.12), Vector3(-0.30, 0.88, 0.0), vest_color)
	_add_box(figure, "Right_Hip_Pouch", Vector3(0.13, 0.18, 0.12), Vector3(0.30, 0.88, 0.0), vest_color)

	left_leg = _add_capsule(figure, "Left_Leg", 0.125, 0.78, Vector3(-0.155, 0.47, 0.0), pants)
	right_leg = _add_capsule(figure, "Right_Leg", 0.125, 0.78, Vector3(0.155, 0.47, 0.0), pants)
	_add_box(figure, "Left_Knee_Pad", Vector3(0.17, 0.16, 0.08), Vector3(-0.155, 0.43, -0.11), vest_color)
	_add_box(figure, "Right_Knee_Pad", Vector3(0.17, 0.16, 0.08), Vector3(0.155, 0.43, -0.11), vest_color)
	_add_capsule(figure, "Left_Combat_Boot", 0.12, 0.29, Vector3(-0.155, 0.13, -0.055), boots)
	_add_capsule(figure, "Right_Combat_Boot", 0.12, 0.29, Vector3(0.155, 0.13, -0.055), boots)

	left_arm = _add_capsule(figure, "Left_Sleeve", 0.095, 0.66, Vector3(-0.36, 1.25, 0.0), uniform)
	left_arm.rotation.z = deg_to_rad(-12.0)
	right_arm = _add_capsule(figure, "Right_Sleeve", 0.095, 0.66, Vector3(0.36, 1.25, 0.0), uniform)
	right_arm.rotation.z = deg_to_rad(12.0)
	_add_sphere(figure, "Left_Glove", 0.085, Vector3(-0.40, 0.88, -0.01), boots)
	_add_sphere(figure, "Right_Glove", 0.085, Vector3(0.40, 0.88, -0.01), boots)
	_add_box(figure, "Left_Arm_Patch", Vector3(0.10, 0.10, 0.025), Vector3(-0.45, 1.34, -0.07), webbing)
	_add_box(figure, "Right_Arm_Patch", Vector3(0.10, 0.10, 0.025), Vector3(0.45, 1.34, -0.07), webbing)

func _build_camera() -> void:
	camera_pivot = Node3D.new()
	camera_pivot.name = "ThirdPersonCameraPivot"
	camera_pivot.position = Vector3(0.0, 1.55, 0.0)
	add_child(camera_pivot)
	view_camera = Camera3D.new()
	view_camera.name = "ThirdPersonCamera"
	view_camera.position = Vector3(0.0, 0.72, 4.7)
	view_camera.current = true
	view_camera.fov = 70.0
	camera_pivot.add_child(view_camera)
	camera_pivot.rotation = Vector3(camera_pitch, camera_yaw, 0.0)

func _make_button(parent: Control, label_text: String, size: Vector2, position: Vector2) -> Button:
	var button := Button.new()
	button.text = label_text
	button.custom_minimum_size = size
	button.position = position
	button.add_theme_font_size_override("font_size", 17)
	button.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0))
	button.add_theme_color_override("font_hover_color", Color(1.0, 1.0, 1.0))
	parent.add_child(button)
	return button

func _build_mobile_hud() -> void:
	var layer := CanvasLayer.new()
	layer.name = "PUBG_Mobile_HUD"
	add_child(layer)
	touch_root = Control.new()
	touch_root.name = "TouchControls"
	touch_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	touch_root.mouse_filter = Control.MOUSE_FILTER_PASS
	layer.add_child(touch_root)
	var screen := get_viewport().get_visible_rect().size

	var top_panel := PanelContainer.new()
	top_panel.position = Vector2(14.0, 12.0)
	top_panel.custom_minimum_size = Vector2(190.0, 0.0)
	touch_root.add_child(top_panel)
	var top_col := VBoxContainer.new()
	top_panel.add_child(top_col)
	status_label = Label.new()
	top_col.add_child(status_label)
	fly_button = Button.new()
	fly_button.text = "DEV-ПОЛЁТ"
	fly_button.custom_minimum_size = Vector2(180.0, 42.0)
	fly_button.pressed.connect(_toggle_dev_flight)
	top_col.add_child(fly_button)

	# Large translucent virtual joystick in the lower-left corner.
	joystick_base = ColorRect.new()
	joystick_base.color = Color(0.08, 0.10, 0.12, 0.48)
	joystick_base.size = Vector2(150.0, 150.0)
	joystick_base.position = Vector2(34.0, screen.y - 184.0)
	joystick_base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	touch_root.add_child(joystick_base)
	joystick_knob = ColorRect.new()
	joystick_knob.color = Color(0.72, 0.78, 0.75, 0.78)
	joystick_knob.size = Vector2(66.0, 66.0)
	joystick_knob.position = joystick_base.position + Vector2(42.0, 42.0)
	joystick_knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
	touch_root.add_child(joystick_knob)
	joystick_center = joystick_base.position + joystick_base.size * 0.5

	# Right-side action cluster, similar to a mobile battle royale layout.
	_add_action_button("ПРЫЖОК", Vector2(104.0, 62.0), Vector2(screen.x - 132.0, screen.y - 92.0), _request_jump)
	_add_action_button("ПРИСЕСТЬ", Vector2(104.0, 54.0), Vector2(screen.x - 248.0, screen.y - 74.0), _toggle_crouch)
	_add_action_button("ЛЁЖА", Vector2(86.0, 48.0), Vector2(screen.x - 250.0, screen.y - 132.0), _toggle_prone)
	var sprint_button := _make_button(touch_root, "БЕГ", Vector2(88.0, 48.0), Vector2(48.0, screen.y - 238.0))
	sprint_button.pressed.connect(func() -> void:
		sprint_enabled = not sprint_enabled
		sprint_button.text = "БЕГ: ВКЛ" if sprint_enabled else "БЕГ"
	)

	# Dedicated vertical flight controls: visible only while DEV flight is active.
	var up_button := _make_button(touch_root, "ВВЕРХ ▲", Vector2(104.0, 54.0), Vector2(screen.x - 132.0, screen.y - 224.0))
	up_button.button_down.connect(func() -> void: dev_vertical = 1.0)
	up_button.button_up.connect(func() -> void: dev_vertical = 0.0)
	var down_button := _make_button(touch_root, "ВНИЗ ▼", Vector2(104.0, 54.0), Vector2(screen.x - 132.0, screen.y - 164.0))
	down_button.button_down.connect(func() -> void: dev_vertical = -1.0)
	down_button.button_up.connect(func() -> void: dev_vertical = 0.0)
	up_button.visible = false
	down_button.visible = false
	up_button.name = "DevUpButton"
	down_button.name = "DevDownButton"

func _add_action_button(label_text: String, size: Vector2, position: Vector2, callback: Callable) -> Button:
	var button := _make_button(touch_root, label_text, size, position)
	button.pressed.connect(callback)
	return button

func _refresh_hud() -> void:
	if status_label:
		status_label.text = "DEV-ПОЛЁТ" if is_dev_flying else "ИССЛЕДОВАНИЕ ОСТРОВА"
	if fly_button:
		fly_button.text = "ВЫЙТИ ИЗ DEV-ПОЛЁТА" if is_dev_flying else "DEV-ПОЛЁТ"
	if touch_root:
		var up := touch_root.get_node_or_null("DevUpButton") as Control
		var down := touch_root.get_node_or_null("DevDownButton") as Control
		if up:
			up.visible = is_dev_flying
		if down:
			down.visible = is_dev_flying

func _request_jump() -> void:
	jump_requested = true

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var key := event as InputEventKey
		if key.keycode == KEY_F6:
			_toggle_dev_flight()
		elif key.keycode == KEY_ESCAPE:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var motion := event as InputEventMouseMotion
		_rotate_camera(motion.relative * MOUSE_SENSITIVITY)

func _unhandled_input(event: InputEvent) -> void:
	# Touch UI buttons consume their own touches before they reach this handler.
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			var viewport_rect := get_viewport().get_visible_rect()
			if touch.position.x < viewport_rect.size.x * 0.46 and touch.position.y > viewport_rect.size.y * 0.42 and joystick_finger == -1:
				joystick_finger = touch.index
				joystick_origin = touch.position
				joystick_vector = Vector2.ZERO
				_update_joystick_visual()
			elif camera_finger == -1:
				camera_finger = touch.index
				camera_last_position = touch.position
		else:
			if touch.index == joystick_finger:
				joystick_finger = -1
				joystick_vector = Vector2.ZERO
				_update_joystick_visual()
			if touch.index == camera_finger:
				camera_finger = -1
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if drag.index == joystick_finger:
			var offset := drag.position - joystick_origin
			joystick_vector = (offset / JOYSTICK_RADIUS).limit_length(1.0)
			_update_joystick_visual()
		elif drag.index == camera_finger:
			var delta_touch := drag.position - camera_last_position
			camera_last_position = drag.position
			_rotate_camera(delta_touch * TOUCH_SENSITIVITY)

func _update_joystick_visual() -> void:
	if joystick_knob and joystick_base:
		var knob_offset := joystick_vector * JOYSTICK_RADIUS
		joystick_knob.position = joystick_center - joystick_knob.size * 0.5 + knob_offset

func _rotate_camera(pointer_delta: Vector2) -> void:
	camera_yaw -= pointer_delta.x
	camera_pitch = clampf(camera_pitch - pointer_delta.y, -0.75, 0.32)
	camera_pivot.rotation = Vector3(camera_pitch, camera_yaw, 0.0)

func _physics_process(delta: float) -> void:
	if is_dev_flying:
		_process_flight(delta)
	else:
		_process_walking(delta)
	_animate_figure()

func _movement_input() -> Vector2:
	var keyboard := Vector2(
		(1.0 if Input.is_key_pressed(KEY_D) else 0.0) - (1.0 if Input.is_key_pressed(KEY_A) else 0.0),
		(1.0 if Input.is_key_pressed(KEY_S) else 0.0) - (1.0 if Input.is_key_pressed(KEY_W) else 0.0)
	)
	var combined := joystick_vector + keyboard
	return combined.limit_length(1.0)

func _process_walking(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= gravity_value * delta
	elif jump_requested or Input.is_key_pressed(KEY_SPACE):
		velocity.y = JUMP_VELOCITY
	jump_requested = false

	var input_vector := _movement_input()
	var forward := Vector3(sin(camera_yaw), 0.0, -cos(camera_yaw))
	var right := Vector3(cos(camera_yaw), 0.0, sin(camera_yaw))
	var direction := (right * input_vector.x + forward * -input_vector.y).normalized()
	var speed: float = RUN_SPEED if sprint_enabled or Input.is_key_pressed(KEY_SHIFT) else WALK_SPEED
	if current_stance == STANCE_CROUCH:
		speed *= 0.55
	elif current_stance == STANCE_PRONE:
		speed *= 0.25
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
	var vertical: float = dev_vertical + (1.0 if Input.is_key_pressed(KEY_E) else 0.0) - (1.0 if Input.is_key_pressed(KEY_Q) else 0.0)
	var direction := (right * input_vector.x + forward * -input_vector.y + Vector3.UP * vertical).normalized()
	var speed: float = FLY_BOOST if sprint_enabled or Input.is_key_pressed(KEY_SHIFT) else FLY_SPEED
	velocity = direction * speed
	global_position += velocity * delta

func _animate_figure() -> void:
	if not is_instance_valid(figure):
		return
	var horizontal_speed := Vector2(velocity.x, velocity.z).length()
	var moving := horizontal_speed > 0.35 and not is_dev_flying
	var phase := float(Time.get_ticks_msec()) * 0.012
	var swing := sin(phase) * 0.34 if moving else 0.0
	left_leg.rotation.x = swing
	right_leg.rotation.x = -swing
	left_arm.rotation.x = -swing * 0.7
	right_arm.rotation.x = swing * 0.7


func _toggle_crouch() -> void:
	current_stance = STANCE_STAND if current_stance == STANCE_CROUCH else STANCE_CROUCH
	_apply_stance()

func _toggle_prone() -> void:
	current_stance = STANCE_STAND if current_stance == STANCE_PRONE else STANCE_PRONE
	_apply_stance()

func _apply_stance() -> void:
	var capsule := player_collision.shape as CapsuleShape3D
	if current_stance == STANCE_STAND:
		capsule.height = 1.8
		player_collision.position.y = 0.9
		figure.position.y = 0.0
		figure.rotation.z = 0.0
	elif current_stance == STANCE_CROUCH:
		capsule.height = 1.25
		player_collision.position.y = 0.625
		figure.position.y = -0.35
		figure.rotation.z = 0.0
	else:
		capsule.height = 0.65
		player_collision.position.y = 0.325
		figure.position.y = -0.85
		figure.rotation.z = deg_to_rad(82.0)

func _toggle_dev_flight() -> void:
	is_dev_flying = not is_dev_flying
	dev_vertical = 0.0
	velocity = Vector3.ZERO
	set_collision_layer(0 if is_dev_flying else 2)
	set_collision_mask(0 if is_dev_flying else 1)
	_refresh_hud()
