extends Node3D
## Standalone visual audit scene. It reads only files listed in the local 3D Valley manifest.
## Downloaded GLBs remain outside the game until the user approves them.

const MANIFEST_PATH := "res://assets/models/3dvalley/ASSET_MANIFEST.json"
const MODEL_DIR := "res://assets/models/3dvalley"
const MAX_MODEL_EXTENT_M := 2.4
const GRID_COLUMNS := 4
const GRID_SPACING := 4.2

var _camera: Camera3D
var _status: Label3D


func _ready() -> void:
	_build_stage()
	_load_manifest_models()


func _build_stage() -> void:
	var world_environment := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.58, 0.62, 0.68)
	environment.ambient_light_energy = 0.8
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	world_environment.environment = environment
	add_child(world_environment)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48.0, -32.0, 0.0)
	sun.light_energy = 1.15
	sun.shadow_enabled = true
	add_child(sun)

	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(80.0, 80.0)
	var floor := MeshInstance3D.new()
	floor.mesh = floor_mesh
	var floor_material := StandardMaterial3D.new()
	floor_material.albedo_color = Color(0.105, 0.125, 0.15)
	floor_material.roughness = 0.92
	floor.material_override = floor_material
	floor.position.y = -0.06
	add_child(floor)

	_camera = Camera3D.new()
	_camera.current = true
	_camera.fov = 52.0
	add_child(_camera)

	_status = Label3D.new()
	_status.position = Vector3(0.0, 3.2, -2.0)
	_status.font_size = 48
	_status.pixel_size = 0.003
	_status.modulate = Color(0.9, 0.94, 1.0)
	_status.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	add_child(_status)


func _load_manifest_models() -> void:
	if not FileAccess.file_exists(MANIFEST_PATH):
		_show_status("Нет манифеста моделей\nСначала запусти импорт 3D Valley в Termux.")
		return

	var file := FileAccess.open(MANIFEST_PATH, FileAccess.READ)
	if file == null:
		_show_status("Не удалось открыть ASSET_MANIFEST.json")
		return

	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		_show_status("Ошибка формата ASSET_MANIFEST.json")
		return

	var entries: Variant = parsed.get("assets", [])
	if typeof(entries) != TYPE_ARRAY or entries.is_empty():
		_show_status("В манифесте пока нет моделей.\nИмпортируй бесплатные CC0-модели.")
		return

	var loaded := 0
	var skipped := 0
	var model_roots: Array[Node3D] = []
	var model_entries: Array[Dictionary] = []
	for entry in entries:
		if typeof(entry) != TYPE_DICTIONARY:
			skipped += 1
			continue
		var filename := str(entry.get("file", ""))
		if filename.is_empty() or filename.get_extension().to_lower() != "glb" or filename.contains("/") or filename.contains("\\\\"):
			skipped += 1
			continue
		var model_path := MODEL_DIR.path_join(filename)
		if not FileAccess.file_exists(model_path):
			skipped += 1
			continue
		var packed := ResourceLoader.load(model_path) as PackedScene
		if packed == null:
			skipped += 1
			continue
		var instance := packed.instantiate()
		if not (instance is Node3D):
			instance.free()
			skipped += 1
			continue

		var model := instance as Node3D
		var dimensions: Variant = entry.get("size_m", [])
		var extent := 1.0
		if typeof(dimensions) == TYPE_ARRAY and dimensions.size() >= 3:
			extent = maxf(float(dimensions[0]), maxf(float(dimensions[1]), float(dimensions[2])))
		if extent > 0.001:
			var fit_scale := minf(1.0, MAX_MODEL_EXTENT_M / extent)
			model.scale = Vector3.ONE * fit_scale
		model_roots.append(model)
		model_entries.append(entry)
		loaded += 1

	if loaded == 0:
		_show_status("Подходящие модели не найдены.\nПроверь, что GLB-файлы скачаны и импортированы Godot.")
		return

	var rows := int(ceil(float(loaded) / float(GRID_COLUMNS)))
	for index in range(model_roots.size()):
		var model := model_roots[index]
		var column := index % GRID_COLUMNS
		var row := int(index / GRID_COLUMNS)
		var x := (float(column) - float(mini(loaded, GRID_COLUMNS) - 1) * 0.5) * GRID_SPACING
		var z := float(row) * GRID_SPACING
		model.position = Vector3(x, 0.0, z)
		add_child(model)

		var entry: Dictionary = model_entries[index]
		var title := Label3D.new()
		title.text = str(entry.get("name", entry.get("file", "Модель")))
		title.position = Vector3(x, 2.8, z)
		title.font_size = 34
		title.pixel_size = 0.0025
		title.modulate = Color(1.0, 0.93, 0.72)
		title.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		add_child(title)

	var center_z := (float(rows - 1) * GRID_SPACING) * 0.5
	var half_width := float(mini(loaded, GRID_COLUMNS) - 1) * GRID_SPACING * 0.5
	_camera.position = Vector3(half_width + 3.0, 9.0, center_z + 15.0 + float(rows - 1) * 2.5)
	_camera.look_at(Vector3(0.0, 0.8, center_z), Vector3.UP)
	_status.position = Vector3(-half_width, 5.2, -3.0)
	_show_status("ПРЕДПРОСМОТР 3D VALLEY  |  Загружено: %d  |  Пропущено: %d" % [loaded, skipped])


func _show_status(message: String) -> void:
	_status.text = message
