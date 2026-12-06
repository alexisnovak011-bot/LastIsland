extends CharacterBody3D
## Mobile third-person explorer for the LastIsland Android prototype.

const WALK_SPEED: float = 4.8
const RUN_SPEED: float = 7.8
const JUMP_VELOCITY: float = 5.0
const MOUSE_SENSITIVITY: float = 0.0025
const TOUCH_SENSITIVITY: float = 0.004
const JOYSTICK_DEAD_ZONE: float = 0.14
const JOYSTICK_LEFT_ZONE: float = 0.48
const JOYSTICK_TOP_ZONE: float = 0.48
const JOYSTICK_BOTTOM_ZONE: float = 0.94
const CAMERA_LOOK_LEFT_ZONE: float = 0.48
const CAMERA_LOOK_BOTTOM_ZONE: float = 0.78
const FLY_SPEED_MULTIPLIER: float = 2.0
const GROUND_ACCELERATION: float = 18.0
const GROUND_DECELERATION: float = 24.0
const AIR_ACCELERATION: float = 4.5
const JUMP_BUFFER_DURATION: float = 0.16
const COYOTE_DURATION: float = 0.12
const TURN_SPEED: float = 10.0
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
var jump_buffer_time: float = 0.0
var coyote_time: float = 0.0
var sprint_enabled: bool = false
var joystick_vector: Vector2 = Vector2.ZERO
var joystick_finger: int = -1
var camera_finger: int = -1
var camera_last_position: Vector2 = Vector2.ZERO
var joystick_origin: Vector2 = Vector2.ZERO
var joystick_home_center: Vector2 = Vector2.ZERO
var joystick_max_radius: float = 68.0
var dev_vertical: float = 0.0
var current_stance: int = STANCE_STAND
var player_collision: CollisionShape3D
var joystick_base: Panel
var joystick_knob: Panel
var joystick_center: Vector2 = Vector2.ZERO
var touch_root: Control
var figure: Node3D
var figure_pose_pivot: Node3D
var left_leg: MeshInstance3D
var right_leg: MeshInstance3D
var left_arm: MeshInstance3D
var right_arm: MeshInstance3D
var gravity_value: float = float(ProjectSettings.get_setting("physics/3d/default_gravity"))
var surface_grain: Texture2D
var material_cache: Dictionary = {}

func _ready() -> void:
	name = "Player_Blonde_Soldier"
	camera_yaw = rotation.y
	motion_mode = CharacterBody3D.MOTION_MODE_GROUNDED
	up_direction = Vector3.UP
	floor_snap_length = 1.2
	floor_max_angle = deg_to_rad(60.0)
	floor_stop_on_slope = true
	floor_constant_speed = true
	safe_margin = 0.02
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
	var material_key: String = "%s|%.3f|%.3f" % [color.to_html(true), roughness, metallic]
	if material_cache.has(material_key):
		return material_cache[material_key] as StandardMaterial3D
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = metallic
	# Shared subtle micro-grain texture breaks up the flat plastic look on skin,
	# hair and fabric without creating dozens of separate GPU textures.
	if surface_grain == null:
		var grain := Image.create(64, 64, false, Image.FORMAT_RGBA8)
		var rng := RandomNumberGenerator.new()
		rng.seed = 734921
		for py in range(64):
			for px in range(64):
				var shade: float = rng.randf_range(0.91, 1.0)
				grain.set_pixel(px, py, Color(shade, shade, shade, 1.0))
		surface_grain = ImageTexture.create_from_image(grain)
	material.albedo_texture = surface_grain
	material.uv1_scale = Vector3(2.5, 2.5, 2.5)
	material_cache[material_key] = material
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

func _add_ellipsoid(parent: Node3D, node_name: String, size: Vector3, pos: Vector3, color: Color, roughness: float = 0.82) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	item.name = node_name
	var mesh := SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 2.0
	mesh.radial_segments = 24
	mesh.rings = 16
	item.mesh = mesh
	item.scale = size * 0.5
	item.position = pos
	item.material_override = _material(color, roughness)
	parent.add_child(item)
	return item

func _add_detail_box(parent: Node3D, node_name: String, size: Vector3, pos: Vector3, color: Color, bevel: float = 0.0) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	item.name = node_name
	var mesh := BoxMesh.new()
	mesh.size = size
	item.mesh = mesh
	item.position = pos
	item.material_override = _material(color, 0.76)
	parent.add_child(item)
	return item

func _build_human_figure() -> void:
	# High-detail stylised-realistic heroine. Geometry is deliberately separated
	# into garment panels and facial features so it can later be replaced by a
	# skinned production GLB without changing the player controller.
	figure = Node3D.new()
	figure.name = "Heroine_Reference_Inspired_Model"
	add_child(figure)

	var jacket := Color(0.255, 0.275, 0.185)
	var jacket_light := Color(0.34, 0.35, 0.245)
	var jacket_shadow := Color(0.145, 0.17, 0.115)
	var shirt := Color(0.105, 0.145, 0.105)
	var pants := Color(0.235, 0.255, 0.17)
	var pants_light := Color(0.31, 0.32, 0.22)
	var webbing := Color(0.30, 0.285, 0.19)
	var black := Color(0.045, 0.052, 0.047)
	var skin := Color(0.88, 0.68, 0.56)
	var skin_light := Color(0.96, 0.77, 0.66)
	var skin_shadow := Color(0.62, 0.39, 0.31)
	var hair := Color(0.78, 0.61, 0.36)
	var hair_light := Color(0.96, 0.79, 0.53)
	var hair_shadow := Color(0.43, 0.30, 0.17)
	var eye_white := Color(0.91, 0.89, 0.82)
	var iris := Color(0.31, 0.49, 0.53)
	var lip := Color(0.56, 0.30, 0.31)
	var metal := Color(0.48, 0.47, 0.38)

	# Body silhouette and fitted base layers.
	_add_ellipsoid(figure, "Torso_Base", Vector3(0.54, 0.76, 0.31), Vector3(0.0, 1.28, 0.0), shirt)
	_add_ellipsoid(figure, "Ribcage", Vector3(0.49, 0.42, 0.30), Vector3(0.0, 1.39, 0.0), shirt)
	_add_ellipsoid(figure, "Waist", Vector3(0.39, 0.30, 0.27), Vector3(0.0, 0.99, 0.0), shirt)
	_add_ellipsoid(figure, "Pelvis", Vector3(0.58, 0.36, 0.34), Vector3(0.0, 0.82, 0.0), pants)
	_add_ellipsoid(figure, "Neck", Vector3(0.17, 0.24, 0.17), Vector3(0.0, 1.76, 0.0), skin)
	_add_ellipsoid(figure, "Neck_Shadow", Vector3(0.18, 0.075, 0.18), Vector3(0.0, 1.69, -0.005), skin_shadow)

	# Face: soft jaw, cheeks, chin, nose bridge, nose tip, lips and ears.
	_add_ellipsoid(figure, "Face_Skull", Vector3(0.355, 0.455, 0.315), Vector3(0.0, 1.99, -0.015), skin)
	_add_ellipsoid(figure, "Jawline", Vector3(0.285, 0.205, 0.275), Vector3(0.0, 1.835, -0.005), skin)
	_add_ellipsoid(figure, "Chin", Vector3(0.16, 0.075, 0.11), Vector3(0.0, 1.805, -0.115), skin_light)
	_add_ellipsoid(figure, "Cheek_Left", Vector3(0.105, 0.105, 0.065), Vector3(-0.135, 1.94, -0.125), skin_light)
	_add_ellipsoid(figure, "Cheek_Right", Vector3(0.105, 0.105, 0.065), Vector3(0.135, 1.94, -0.125), skin_light)
	_add_ellipsoid(figure, "Nose_Bridge", Vector3(0.052, 0.135, 0.07), Vector3(0.0, 1.965, -0.17), skin_light)
	_add_ellipsoid(figure, "Nose_Tip", Vector3(0.065, 0.052, 0.065), Vector3(0.0, 1.905, -0.215), skin)
	_add_ellipsoid(figure, "Nostril_Left", Vector3(0.022, 0.014, 0.012), Vector3(-0.035, 1.894, -0.245), skin_shadow)
	_add_ellipsoid(figure, "Nostril_Right", Vector3(0.022, 0.014, 0.012), Vector3(0.035, 1.894, -0.245), skin_shadow)
	_add_ellipsoid(figure, "Upper_Lip", Vector3(0.085, 0.025, 0.025), Vector3(0.0, 1.865, -0.222), lip)
	_add_ellipsoid(figure, "Lower_Lip", Vector3(0.075, 0.022, 0.024), Vector3(0.0, 1.844, -0.222), Color(0.69, 0.39, 0.39))
	_add_ellipsoid(figure, "Ear_Left", Vector3(0.055, 0.095, 0.045), Vector3(-0.181, 1.965, -0.005), skin)
	_add_ellipsoid(figure, "Ear_Right", Vector3(0.055, 0.095, 0.045), Vector3(0.181, 1.965, -0.005), skin)

	# Eyes are layered rather than represented by two blue dots.
	for side in [-1.0, 1.0]:
		var eye_x: float = side * 0.078
		_add_ellipsoid(figure, "EyeSocket_%s" % str(side), Vector3(0.105, 0.068, 0.035), Vector3(eye_x, 2.015, -0.158), skin_shadow)
		_add_ellipsoid(figure, "EyeWhite_%s" % str(side), Vector3(0.083, 0.047, 0.026), Vector3(eye_x, 2.016, -0.181), eye_white)
		_add_ellipsoid(figure, "Iris_%s" % str(side), Vector3(0.038, 0.041, 0.018), Vector3(eye_x, 2.016, -0.202), iris)
		_add_ellipsoid(figure, "Pupil_%s" % str(side), Vector3(0.018, 0.027, 0.012), Vector3(eye_x, 2.016, -0.214), Color(0.035, 0.045, 0.045))
		_add_ellipsoid(figure, "Eye_Glint_%s" % str(side), Vector3(0.012, 0.012, 0.008), Vector3(eye_x - 0.009, 2.03, -0.222), Color.WHITE)
		var brow := _add_ellipsoid(figure, "Eyebrow_%s" % str(side), Vector3(0.115, 0.025, 0.026), Vector3(eye_x, 2.075, -0.17), Color(0.36, 0.25, 0.17))
		brow.rotation.z = deg_to_rad(-side * 7.0)
		var lash := _add_ellipsoid(figure, "Upper_Lash_%s" % str(side), Vector3(0.09, 0.012, 0.012), Vector3(eye_x, 2.04, -0.198), black)
		lash.rotation.z = deg_to_rad(-side * 4.0)

	# Blonde hairstyle: swept crown, deep side part, rear volume and layered locks.
	_add_ellipsoid(figure, "Hair_Crown", Vector3(0.405, 0.245, 0.36), Vector3(0.0, 2.18, 0.035), hair)
	_add_ellipsoid(figure, "Hair_Back_Volume", Vector3(0.39, 0.52, 0.24), Vector3(0.0, 1.91, 0.145), hair_shadow)
	_add_ellipsoid(figure, "Hair_Back_Layer", Vector3(0.37, 0.49, 0.235), Vector3(0.0, 1.94, 0.155), hair)
	# Long locks framing the face and falling over the shoulders.
	for i in range(5):
		var t: float = float(i) / 4.0
		var x: float = lerpf(-0.27, -0.12, t)
		var y: float = lerpf(1.91, 1.63, t)
		var lock := _add_ellipsoid(figure, "Hair_Left_Layer_%02d" % i, Vector3(0.105, 0.47 - t * 0.07, 0.105), Vector3(x, y, -0.015 + t * 0.025), hair_light if i % 2 == 0 else hair)
		lock.rotation.z = deg_to_rad(-12.0 - t * 13.0)
	for i in range(5):
		var t: float = float(i) / 4.0
		var x: float = lerpf(0.24, 0.30, t)
		var y: float = lerpf(1.94, 1.72, t)
		var lock := _add_ellipsoid(figure, "Hair_Right_Layer_%02d" % i, Vector3(0.085, 0.40 - t * 0.04, 0.095), Vector3(x, y, 0.015), hair if i % 2 == 0 else hair_light)
		lock.rotation.z = deg_to_rad(9.0 + t * 8.0)
	# Swept fringe across forehead, with layered highlights.
	for i in range(6):
		var t: float = float(i) / 5.0
		var fringe := _add_ellipsoid(figure, "Swept_Fringe_%02d" % i, Vector3(0.22, 0.075, 0.095), Vector3(lerpf(-0.12, 0.12, t), 2.135 - 0.045 * sin(t * PI), -0.125), hair_light if i % 2 == 0 else hair)
		fringe.rotation.z = deg_to_rad(lerpf(24.0, -20.0, t))
	# Individual long highlight strands.
	for i in range(7):
		var t: float = float(i) / 6.0
		var strand := _add_ellipsoid(figure, "Hair_Highlight_%02d" % i, Vector3(0.025, 0.36, 0.025), Vector3(-0.25 + t * 0.18, 1.91 - t * 0.12, -0.09), hair_light, 0.48)
		strand.rotation.z = deg_to_rad(-18.0 + t * 12.0)

	# Open olive field jacket with distinct front panels, lapels and raised collar.
	_add_ellipsoid(figure, "Jacket_Back", Vector3(0.59, 0.69, 0.34), Vector3(0.0, 1.30, 0.015), jacket)
	_add_ellipsoid(figure, "Jacket_Left_Front", Vector3(0.255, 0.64, 0.12), Vector3(-0.145, 1.30, -0.155), jacket_light)
	_add_ellipsoid(figure, "Jacket_Right_Front", Vector3(0.255, 0.64, 0.12), Vector3(0.145, 1.30, -0.155), jacket)
	_add_ellipsoid(figure, "Inner_Tank_Top", Vector3(0.225, 0.47, 0.095), Vector3(0.0, 1.30, -0.19), shirt)
	_add_ellipsoid(figure, "Tank_Neckline", Vector3(0.19, 0.10, 0.025), Vector3(0.0, 1.55, -0.25), black)
	# Collar band and two folded collar points.
	_add_ellipsoid(figure, "Raised_Collar", Vector3(0.37, 0.13, 0.29), Vector3(0.0, 1.68, 0.0), jacket_shadow)
	var collar_l := _add_detail_box(figure, "Collar_Left_Flap", Vector3(0.15, 0.22, 0.055), Vector3(-0.16, 1.59, -0.19), jacket_light)
	collar_l.rotation.z = deg_to_rad(-18.0)
	var collar_r := _add_detail_box(figure, "Collar_Right_Flap", Vector3(0.15, 0.22, 0.055), Vector3(0.16, 1.59, -0.19), jacket)
	collar_r.rotation.z = deg_to_rad(18.0)
	# Jacket seams, zipper edge and buttons.
	_add_detail_box(figure, "Jacket_Center_Zipper", Vector3(0.018, 0.48, 0.018), Vector3(0.0, 1.28, -0.268), metal)
	for i in range(6):
		_add_ellipsoid(figure, "Jacket_Button_%02d" % i, Vector3(0.025, 0.025, 0.012), Vector3(0.035, 1.12 + i * 0.075, -0.27), black)
	# Chest pockets with flaps and button studs.
	for side in [-1.0, 1.0]:
		var px: float = side * 0.17
		_add_detail_box(figure, "Chest_Pocket_%s" % str(side), Vector3(0.19, 0.16, 0.035), Vector3(px, 1.39, -0.263), jacket_shadow)
		_add_detail_box(figure, "Chest_Pocket_Flap_%s" % str(side), Vector3(0.205, 0.052, 0.045), Vector3(px, 1.48, -0.283), jacket_light)
		_add_ellipsoid(figure, "Pocket_Button_%s" % str(side), Vector3(0.018, 0.018, 0.012), Vector3(px, 1.475, -0.311), metal)
	# Shoulder epaulettes and arm patches.
	for side in [-1.0, 1.0]:
		var ep := _add_detail_box(figure, "Shoulder_Epaulette_%s" % str(side), Vector3(0.17, 0.045, 0.20), Vector3(side * 0.30, 1.58, 0.0), jacket_shadow)
		ep.rotation.z = deg_to_rad(-side * 8.0)
		var patch := _add_detail_box(figure, "Sleeve_Patch_%s" % str(side), Vector3(0.12, 0.14, 0.025), Vector3(side * 0.405, 1.34, -0.075), webbing)
		patch.rotation.z = deg_to_rad(-side * 8.0)
		_add_detail_box(figure, "Patch_Insignia_%s" % str(side), Vector3(0.045, 0.075, 0.012), Vector3(side * 0.405, 1.34, -0.092), metal)
	# Rolled cuffs, sleeve folds and arms.
	left_arm = _add_capsule(figure, "Left_Jacket_Sleeve", 0.105, 0.64, Vector3(-0.36, 1.26, 0.005), jacket)
	left_arm.rotation.z = deg_to_rad(-13.0)
	right_arm = _add_capsule(figure, "Right_Jacket_Sleeve", 0.105, 0.64, Vector3(0.36, 1.26, 0.005), jacket)
	right_arm.rotation.z = deg_to_rad(13.0)
	for side in [-1.0, 1.0]:
		_add_ellipsoid(figure, "Rolled_Cuff_%s" % str(side), Vector3(0.205, 0.09, 0.19), Vector3(side * 0.405, 0.99, 0.0), jacket_light)
		_add_ellipsoid(figure, "Forearm_%s" % str(side), Vector3(0.12, 0.30, 0.115), Vector3(side * 0.405, 0.84, 0.0), skin)
		_add_ellipsoid(figure, "Glove_%s" % str(side), Vector3(0.16, 0.18, 0.15), Vector3(side * 0.41, 0.64, -0.015), black)
		_add_detail_box(figure, "Glove_Cuff_%s" % str(side), Vector3(0.16, 0.045, 0.15), Vector3(side * 0.41, 0.72, -0.01), jacket_shadow)

	# Belt, metal buckle, belt loops and compact utility pouches.
	_add_ellipsoid(figure, "Duty_Belt", Vector3(0.62, 0.105, 0.39), Vector3(0.0, 0.98, 0.0), black)
	_add_detail_box(figure, "Belt_Buckle", Vector3(0.13, 0.085, 0.035), Vector3(0.0, 0.98, -0.205), metal)
	for side in [-1.0, 1.0]:
		_add_detail_box(figure, "Belt_Pouch_%s" % str(side), Vector3(0.13, 0.16, 0.12), Vector3(side * 0.29, 0.91, -0.015), webbing)
		_add_detail_box(figure, "Belt_Loop_%s" % str(side), Vector3(0.035, 0.12, 0.04), Vector3(side * 0.19, 0.98, -0.20), jacket_light)

	# Cargo trousers with articulated thighs, knee panels, cargo pockets and boots.
	left_leg = _add_capsule(figure, "Left_Cargo_Trouser", 0.145, 0.78, Vector3(-0.16, 0.47, 0.0), pants)
	right_leg = _add_capsule(figure, "Right_Cargo_Trouser", 0.145, 0.78, Vector3(0.16, 0.47, 0.0), pants)
	for side in [-1.0, 1.0]:
		_add_ellipsoid(figure, "Cargo_Thigh_Panel_%s" % str(side), Vector3(0.20, 0.28, 0.055), Vector3(side * 0.19, 0.55, -0.105), pants_light)
		_add_detail_box(figure, "Cargo_Pocket_%s" % str(side), Vector3(0.17, 0.20, 0.09), Vector3(side * 0.20, 0.51, -0.13), pants)
		_add_detail_box(figure, "Cargo_Flap_%s" % str(side), Vector3(0.18, 0.045, 0.10), Vector3(side * 0.20, 0.62, -0.15), pants_light)
		_add_ellipsoid(figure, "Knee_Pad_%s" % str(side), Vector3(0.18, 0.15, 0.075), Vector3(side * 0.16, 0.34, -0.10), jacket_shadow)
		_add_ellipsoid(figure, "Boot_%s" % str(side), Vector3(0.23, 0.25, 0.34), Vector3(side * 0.16, 0.12, -0.075), black)
		_add_detail_box(figure, "Boot_Sole_%s" % str(side), Vector3(0.23, 0.035, 0.34), Vector3(side * 0.16, 0.025, -0.075), jacket_shadow)
		_add_detail_box(figure, "Boot_Tongue_%s" % str(side), Vector3(0.09, 0.12, 0.025), Vector3(side * 0.16, 0.16, -0.22), webbing)
	# Trouser seams and knee stitching.
	_add_detail_box(figure, "Trouser_Center_Seam", Vector3(0.012, 0.50, 0.012), Vector3(0.0, 0.55, -0.155), jacket_shadow)

	# Move the complete visual rig under a hip-height pivot. This lets the
	# prone pose rotate around the pelvis instead of burying the model in terrain.
	figure_pose_pivot = Node3D.new()
	figure_pose_pivot.name = "PosePivot"
	figure_pose_pivot.position.y = 0.9
	figure.add_child(figure_pose_pivot)
	for visual_child in figure.get_children():
		if visual_child == figure_pose_pivot:
			continue
		visual_child.reparent(figure_pose_pivot, true)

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
	camera_pivot.rotation = Vector3(camera_pitch, wrapf(camera_yaw - rotation.y, -PI, PI), 0.0)

func _style_hex_button(button: Button) -> void:
	# Transparent native button styles let the custom polygon form the visible
	# hex tile. Keeping the polygon tied to the Control size makes later HUD
	# resize/reposition editing straightforward.
	for state_name in ["normal", "hover", "pressed", "disabled", "focus"]:
		button.add_theme_stylebox_override(state_name, StyleBoxEmpty.new())
	button.add_theme_color_override("font_color", Color(0.96, 0.98, 0.96, 1.0))
	button.add_theme_color_override("font_hover_color", Color.WHITE)
	button.add_theme_color_override("font_pressed_color", Color.WHITE)
	button.add_theme_color_override("font_disabled_color", Color(0.72, 0.75, 0.72, 0.8))

	var tile := Polygon2D.new()
	tile.name = "HexTileFill"
	tile.color = Color(0.055, 0.085, 0.09, 0.78)
	tile.z_index = -1
	button.add_child(tile)

	var outline := Line2D.new()
	outline.name = "HexTileOutline"
	outline.width = 2.5
	outline.default_color = Color(0.78, 0.86, 0.82, 0.88)
	outline.z_index = -1
	outline.closed = true
	button.add_child(outline)

	_update_hex_button_shape(button, tile, outline)
	button.resized.connect(_update_hex_button_shape.bind(button, tile, outline))
	button.mouse_entered.connect(func() -> void:
		tile.color = Color(0.12, 0.22, 0.21, 0.9)
		outline.default_color = Color(0.94, 1.0, 0.96, 1.0)
	)
	button.mouse_exited.connect(func() -> void:
		tile.color = Color(0.055, 0.085, 0.09, 0.78)
		outline.default_color = Color(0.78, 0.86, 0.82, 0.88)
	)
	button.button_down.connect(func() -> void:
		tile.color = Color(0.20, 0.32, 0.28, 0.96)
	)
	button.button_up.connect(func() -> void:
		tile.color = Color(0.12, 0.22, 0.21, 0.9) if button.is_hovered() else Color(0.055, 0.085, 0.09, 0.78)
	)

func _update_hex_button_shape(button: Button, tile: Polygon2D, outline: Line2D) -> void:
	var half_size := button.size * 0.5
	var inset: float = maxf(3.0, minf(half_size.x, half_size.y) * 0.08)
	var radius_x: float = maxf(1.0, half_size.x - inset)
	var radius_y: float = maxf(1.0, half_size.y - inset)
	var points := PackedVector2Array()
	for i in range(6):
		var angle := deg_to_rad(60.0 * float(i))
		points.append(Vector2(cos(angle) * radius_x, sin(angle) * radius_y))
	tile.position = half_size
	tile.polygon = points
	outline.position = half_size
	outline.points = points

func _make_button(parent: Control, label_text: String, size: Vector2, position: Vector2) -> Button:
	var button := Button.new()
	button.text = label_text
	button.custom_minimum_size = size
	button.size = size
	button.position = position
	button.add_theme_font_size_override("font_size", 17)
	parent.add_child(button)
	_style_hex_button(button)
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
	var ui_scale: float = clampf(minf(screen.x / 1280.0, screen.y / 720.0), 0.78, 1.18)

	var top_panel := PanelContainer.new()
	top_panel.position = Vector2(18.0, 16.0) * ui_scale
	top_panel.custom_minimum_size = Vector2(230.0, 0.0) * ui_scale
	touch_root.add_child(top_panel)
	var top_col := VBoxContainer.new()
	top_panel.add_child(top_col)
	status_label = Label.new()
	status_label.add_theme_font_size_override("font_size", int(16.0 * ui_scale))
	top_col.add_child(status_label)
	fly_button = Button.new()
	fly_button.text = "DEV-ПОЛЁТ"
	fly_button.custom_minimum_size = Vector2(210.0, 46.0) * ui_scale
	fly_button.add_theme_font_size_override("font_size", int(16.0 * ui_scale))
	_style_hex_button(fly_button)
	fly_button.pressed.connect(_toggle_dev_flight)
	top_col.add_child(fly_button)

	var respawn_button := Button.new()
	respawn_button.text = "DEV: ПЕРЕРОДИТЬСЯ"
	respawn_button.custom_minimum_size = Vector2(210.0, 46.0) * ui_scale
	respawn_button.add_theme_font_size_override("font_size", int(15.0 * ui_scale))
	_style_hex_button(respawn_button)
	respawn_button.pressed.connect(_request_dev_respawn)
	top_col.add_child(respawn_button)

	# Circular floating joystick. Touch is read in _input so GUI buttons cannot
	# steal the movement/look finger after the gesture has started.
	var stick_size := Vector2(164.0, 164.0) * ui_scale
	joystick_base = Panel.new()
	joystick_base.name = "MovementJoystickBase"
	joystick_base.size = stick_size
	joystick_base.position = Vector2(screen.x * 0.14, screen.y * 0.78) - stick_size * 0.5
	var base_style := StyleBoxFlat.new()
	base_style.bg_color = Color(0.08, 0.11, 0.13, 0.42)
	base_style.border_color = Color(0.82, 0.88, 0.84, 0.55)
	base_style.set_border_width_all(2)
	base_style.set_corner_radius_all(int(stick_size.x * 0.5))
	joystick_base.add_theme_stylebox_override("panel", base_style)
	joystick_base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	touch_root.add_child(joystick_base)

	joystick_knob = Panel.new()
	joystick_knob.name = "MovementJoystickKnob"
	joystick_knob.size = Vector2(70.0, 70.0) * ui_scale
	var knob_style := StyleBoxFlat.new()
	knob_style.bg_color = Color(0.78, 0.84, 0.80, 0.78)
	knob_style.border_color = Color(1.0, 1.0, 1.0, 0.72)
	knob_style.set_border_width_all(2)
	knob_style.set_corner_radius_all(int(joystick_knob.size.x * 0.5))
	joystick_knob.add_theme_stylebox_override("panel", knob_style)
	joystick_knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
	touch_root.add_child(joystick_knob)
	joystick_center = joystick_base.position + joystick_base.size * 0.5
	joystick_home_center = joystick_center
	joystick_origin = joystick_center
	joystick_max_radius = (stick_size.x - joystick_knob.size.x) * 0.5
	_update_joystick_visual()

	# Run toggle sits above the joystick and outside its touch activation zone.
	var sprint_button := _make_button(touch_root, "БЕГ", Vector2(112.0, 50.0) * ui_scale, Vector2(screen.x * 0.055, screen.y * 0.43))
	sprint_button.add_theme_font_size_override("font_size", int(16.0 * ui_scale))
	sprint_button.pressed.connect(func() -> void:
		sprint_enabled = not sprint_enabled
		sprint_button.text = "БЕГ: ВКЛ" if sprint_enabled else "БЕГ"
	)

	# Right thumb action cluster.
	_add_action_button("ПРЫЖОК", Vector2(118.0, 68.0) * ui_scale, Vector2(screen.x - 142.0 * ui_scale, screen.y - 104.0 * ui_scale), _request_jump)
	_add_action_button("ПРИСЕСТЬ", Vector2(116.0, 58.0) * ui_scale, Vector2(screen.x - 276.0 * ui_scale, screen.y - 82.0 * ui_scale), _toggle_crouch)
	_add_action_button("ЛЁЖА", Vector2(96.0, 52.0) * ui_scale, Vector2(screen.x - 274.0 * ui_scale, screen.y - 148.0 * ui_scale), _toggle_prone)

	var up_button := _make_button(touch_root, "ВВЕРХ ▲", Vector2(112.0, 56.0) * ui_scale, Vector2(screen.x - 142.0 * ui_scale, screen.y - 246.0 * ui_scale))
	up_button.button_down.connect(func() -> void: dev_vertical = 1.0)
	up_button.button_up.connect(func() -> void: dev_vertical = 0.0)
	var down_button := _make_button(touch_root, "ВНИЗ ▼", Vector2(112.0, 56.0) * ui_scale, Vector2(screen.x - 142.0 * ui_scale, screen.y - 184.0 * ui_scale))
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

func _request_dev_respawn() -> void:
	var world := get_parent()
	if is_instance_valid(world) and world.has_method("respawn_explorer"):
		world.call("respawn_explorer")

func respawn_at(world_position: Vector3) -> void:
	global_position = world_position
	velocity = Vector3.ZERO
	current_stance = STANCE_STAND
	_apply_stance()
	camera_yaw = randf_range(-PI, PI)
	camera_pitch = 0.12
	rotation.y = camera_yaw
	if is_instance_valid(camera_pivot):
		camera_pivot.rotation = Vector3(camera_pitch, 0.0, 0.0)
	joystick_vector = Vector2.ZERO
	joystick_finger = -1
	camera_finger = -1
	_refresh_hud()

func _request_jump() -> void:
	jump_requested = true

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var key := event as InputEventKey
		if key.keycode == KEY_F6:
			_toggle_dev_flight()
		elif key.keycode == KEY_ESCAPE:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		elif key.keycode == KEY_SPACE:
			jump_requested = true
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var motion := event as InputEventMouseMotion
		_rotate_camera(motion.relative * MOUSE_SENSITIVITY)
	elif event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		var screen_size: Vector2 = get_viewport().get_visible_rect().size
		if touch.pressed:
			# Floating PUBG-style stick: the first left-thumb touch becomes the
			# stick origin. It is not necessary to hit a tiny fixed activation
			# circle, and the same finger owns the stick until it is released.
			if joystick_finger == -1 and touch.position.x < screen_size.x * JOYSTICK_LEFT_ZONE and touch.position.y > screen_size.y * JOYSTICK_TOP_ZONE and touch.position.y < screen_size.y * JOYSTICK_BOTTOM_ZONE:
				# Capture one finger only. Other fingers remain free for camera and action buttons.
				joystick_finger = touch.index
				joystick_origin = touch.position
				joystick_center = touch.position
				joystick_base.position = joystick_center - joystick_base.size * 0.5
				joystick_vector = Vector2.ZERO
				_update_joystick_visual()
			elif camera_finger == -1 and touch.position.x > screen_size.x * CAMERA_LOOK_LEFT_ZONE and touch.position.y < screen_size.y * CAMERA_LOOK_BOTTOM_ZONE:
				camera_finger = touch.index
				camera_last_position = touch.position
		else:
			if touch.index == joystick_finger:
				joystick_finger = -1
				joystick_vector = Vector2.ZERO
				joystick_center = joystick_home_center
				joystick_origin = joystick_home_center
				joystick_base.position = joystick_home_center - joystick_base.size * 0.5
				_update_joystick_visual()
			if touch.index == camera_finger:
				camera_finger = -1
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if drag.index == joystick_finger:
			_update_joystick_from_touch(drag.position)
		elif drag.index == camera_finger:
			var look_delta: Vector2 = drag.position - camera_last_position
			camera_last_position = drag.position
			_rotate_camera(look_delta * TOUCH_SENSITIVITY)

func _update_joystick_from_touch(touch_position: Vector2) -> void:
	# Screen-space axes are consistent with keyboard: right=+X, down=+Y.
	# Therefore up is negative Y and maps to forward movement in _process_walking.
	var offset: Vector2 = touch_position - joystick_origin
	var max_radius: float = maxf(joystick_max_radius, 1.0)
	if offset.length() > max_radius:
		offset = offset.normalized() * max_radius
	var raw: Vector2 = offset / max_radius
	var magnitude: float = raw.length()
	if magnitude <= JOYSTICK_DEAD_ZONE:
		joystick_vector = Vector2.ZERO
	else:
		# Preserve the full analog range after the dead zone, with no sudden speed jump.
		var scaled: float = clampf((magnitude - JOYSTICK_DEAD_ZONE) / (1.0 - JOYSTICK_DEAD_ZONE), 0.0, 1.0)
		joystick_vector = raw.normalized() * scaled
	_update_joystick_visual()

func _update_joystick_visual() -> void:
	if joystick_knob and joystick_base:
		var knob_offset: Vector2 = joystick_vector * joystick_max_radius
		joystick_knob.position = joystick_origin - joystick_knob.size * 0.5 + knob_offset

func _rotate_camera(pointer_delta: Vector2) -> void:
	camera_yaw -= pointer_delta.x
	camera_pitch = clampf(camera_pitch - pointer_delta.y, -0.75, 0.32)
	camera_pivot.rotation = Vector3(camera_pitch, wrapf(camera_yaw - rotation.y, -PI, PI), 0.0)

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
	# The virtual stick already uses screen-space axes:
	# drag right = +X, drag down = +Y. Keyboard uses D=+X and S=+Y.
	# Keep both inputs in the same convention; do not invert either axis.
	return (joystick_vector + keyboard).limit_length(1.0)

func _process_walking(delta: float) -> void:
	var grounded := is_on_floor()
	if grounded:
		coyote_time = COYOTE_DURATION
	else:
		coyote_time = maxf(coyote_time - delta, 0.0)

	if jump_requested:
		jump_buffer_time = JUMP_BUFFER_DURATION
		jump_requested = false
	elif jump_buffer_time > 0.0:
		jump_buffer_time = maxf(jump_buffer_time - delta, 0.0)


	# A buffered jump is accepted only while standing. Coyote time makes
	# ledge jumps forgiving without allowing jumps from crouched/prone poses.
	if jump_buffer_time > 0.0 and coyote_time > 0.0 and current_stance == STANCE_STAND:
		velocity.y = JUMP_VELOCITY
		jump_buffer_time = 0.0
		coyote_time = 0.0
	elif grounded:
		velocity.y = -0.35
	else:
		velocity.y -= gravity_value * delta

	# The camera pivot is a child of the player. Its local yaw must be the
	# difference between the desired world camera yaw and the body's yaw;
	# otherwise both rotations are added and the view drifts/doubles.
	# The body continuously follows the camera target, including while idle.
	rotation.y = rotate_toward(rotation.y, camera_yaw, TURN_SPEED * delta)
	camera_pivot.rotation.y = wrapf(camera_yaw - rotation.y, -PI, PI)

	# Movement follows the CAMERA'S WORLD direction, never the body's
	# temporarily lagging rotation. The camera pivot is a child of the player,
	# but its local yaw compensates for body turning, so its global basis always
	# represents camera_yaw. Flatten both axes to the ground to avoid pitch
	# affecting walking direction.
	var input_vector := _movement_input()
	var camera_basis: Basis = camera_pivot.global_transform.basis.orthonormalized()
	var move_forward := Vector3(-camera_basis.z.x, 0.0, -camera_basis.z.z).normalized()
	var move_right := Vector3(camera_basis.x.x, 0.0, camera_basis.x.z).normalized()
	var direction := move_right * input_vector.x + move_forward * -input_vector.y
	if direction.length_squared() > 1.0:
		direction = direction.normalized()

	var speed: float = RUN_SPEED if sprint_enabled or Input.is_key_pressed(KEY_SHIFT) else WALK_SPEED
	if current_stance == STANCE_CROUCH:
		speed *= 0.48
	elif current_stance == STANCE_PRONE:
		speed *= 0.22

	var target_horizontal := direction * speed
	var horizontal_velocity := Vector3(velocity.x, 0.0, velocity.z)
	var has_move_input := direction.length_squared() > 0.0064
	var acceleration: float
	if grounded:
		acceleration = GROUND_ACCELERATION if has_move_input else GROUND_DECELERATION
	else:
		# Preserve momentum in the air; allow only modest air steering.
		acceleration = AIR_ACCELERATION if has_move_input else 0.0
	horizontal_velocity = horizontal_velocity.move_toward(target_horizontal, acceleration * delta)
	velocity.x = horizontal_velocity.x
	velocity.z = horizontal_velocity.z

	move_and_slide()

func _process_flight(delta: float) -> void:
	var input_vector := _movement_input()
	var forward := -camera_pivot.global_transform.basis.z
	var right := camera_pivot.global_transform.basis.x
	var vertical: float = dev_vertical + (1.0 if Input.is_key_pressed(KEY_E) else 0.0) - (1.0 if Input.is_key_pressed(KEY_Q) else 0.0)
	var direction := (right * input_vector.x + forward * -input_vector.y + Vector3.UP * vertical).normalized()
	var normal_speed: float = RUN_SPEED if sprint_enabled or Input.is_key_pressed(KEY_SHIFT) else WALK_SPEED
	var speed: float = normal_speed * FLY_SPEED_MULTIPLIER
	velocity = direction * speed
	global_position += velocity * delta

func _animate_figure() -> void:
	if not is_instance_valid(figure):
		return
	var horizontal_speed := Vector2(velocity.x, velocity.z).length()
	var moving := horizontal_speed > 0.25 and not is_dev_flying
	var speed_factor: float = clampf(horizontal_speed / RUN_SPEED, 0.0, 1.0)
	var phase := float(Time.get_ticks_msec()) * (0.009 + speed_factor * 0.009)
	var swing := sin(phase) * 0.42 * speed_factor if moving else 0.0
	if current_stance == STANCE_STAND:
		left_leg.rotation.x = swing
		right_leg.rotation.x = -swing
		left_arm.rotation.x = -swing * 0.72
		right_arm.rotation.x = swing * 0.72
	elif current_stance == STANCE_CROUCH:
		left_leg.rotation.x = -0.55 + swing * 0.45
		right_leg.rotation.x = -0.55 - swing * 0.45
		left_arm.rotation.x = -0.25
		right_arm.rotation.x = -0.25
	else:
		left_leg.rotation.x = 0.0
		right_leg.rotation.x = 0.0
		left_arm.rotation.x = 0.0
		right_arm.rotation.x = 0.0


func _toggle_crouch() -> void:
	current_stance = STANCE_STAND if current_stance == STANCE_CROUCH else STANCE_CROUCH
	_apply_stance()

func _toggle_prone() -> void:
	current_stance = STANCE_STAND if current_stance == STANCE_PRONE else STANCE_PRONE
	_apply_stance()

func _apply_stance() -> void:
	var capsule := player_collision.shape as CapsuleShape3D
	player_collision.rotation = Vector3.ZERO
	figure.position = Vector3.ZERO
	figure.scale = Vector3.ONE
	figure_pose_pivot.rotation = Vector3.ZERO
	if current_stance == STANCE_STAND:
		capsule.height = 1.8
		player_collision.position.y = 0.9
	elif current_stance == STANCE_CROUCH:
		capsule.height = 1.5
		player_collision.position.y = 0.75
		# Keep the visual feet at ground level while reducing the silhouette.
		# A fully natural squat requires a rigged, joint-animated character model.
		figure.scale.y = 0.68
	else:
		# A horizontal capsule matches the lying body; its lower side stays
		# tangent to the ground. The visual rig rotates around hip height.
		capsule.height = 2.15
		player_collision.position.y = capsule.radius
		player_collision.rotation.x = deg_to_rad(90.0)
		figure_pose_pivot.rotation.x = deg_to_rad(-90.0)

func _toggle_dev_flight() -> void:
	is_dev_flying = not is_dev_flying
	dev_vertical = 0.0
	velocity = Vector3.ZERO
	set_collision_layer(0 if is_dev_flying else 2)
	set_collision_mask(0 if is_dev_flying else 1)
	_refresh_hud()
