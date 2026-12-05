extends Control
## Topographic survival map generated from the same terrain and biome functions as the world.

const BiomeCatalogScript = preload("res://scripts/world/biome_catalog.gd")
const MAP_RESOLUTION := 220
const MAP_WORLD_RADIUS := 500.0

const POI_NAMES: Array[String] = [
    "Прибрежный — город", "Лесопилка", "Форт Север-7", "Биоцентр",
    "Охотничий пост", "Грейхейвен — порт", "Метеостанция", "Восточный НПЗ"
]
const MAJOR_POI_IDS := [0, 2, 3, 5, 7]

var world
var _terrain_map_texture: ImageTexture
var zoom := 1.0
var pan_offset := Vector2.ZERO
var user_markers: Array[Vector2] = []
var selected_marker := Vector2.ZERO
var has_selected_marker := false
var map_center := Vector2.ZERO
var map_draw_radius := 1.0
var map_world_scale := 1.0
var close_rect := Rect2()
var zoom_in_rect := Rect2()
var zoom_out_rect := Rect2()
var _is_pointer_down := false
var _did_drag := false
var _press_position := Vector2.ZERO
var _press_pan := Vector2.ZERO

func setup(world_node: Node) -> void:
    world = world_node
    mouse_filter = Control.MOUSE_FILTER_STOP
    set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    _load_markers()
    queue_redraw()

func _process(_delta: float) -> void:
    if visible:
        if _terrain_map_texture == null:
            _build_topographic_texture()
        queue_redraw()

func _draw() -> void:
    if not is_instance_valid(world):
        return
    draw_rect(Rect2(Vector2.ZERO, size), Color(0.008, 0.014, 0.016, 0.84))
    var panel_size := Vector2(minf(size.x * 0.94, 980.0), minf(size.y * 0.90, 760.0))
    var panel_position := (size - panel_size) * 0.5
    var panel := Rect2(panel_position, panel_size)
    draw_rect(panel, Color(0.035, 0.055, 0.052, 0.98), true)
    draw_rect(panel, Color(0.58, 0.67, 0.56, 0.95), false, 2.0)
    var font := ThemeDB.fallback_font
    draw_string(font, panel_position + Vector2(22, 32), "КАРТА ОСТРОВА", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(0.90, 0.94, 0.85))
    draw_string(font, panel_position + Vector2(22, 54), "Масштаб: %.1f×  ·  Нажми на карту, чтобы поставить метку" % zoom, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.68, 0.76, 0.67))

    var map_diameter := minf(panel_size.y - 100.0, panel_size.x * 0.62)
    map_draw_radius = map_diameter * 0.5
    map_world_scale = map_draw_radius / 500.0 * zoom
    map_center = panel_position + Vector2(16.0 + map_diameter * 0.5, panel_size.y * 0.54)
    var map_texture_size := Vector2.ONE * MAP_WORLD_RADIUS * 2.0 * map_world_scale
    var map_rect := Rect2(map_center + pan_offset - map_texture_size * 0.5, map_texture_size)
    if _terrain_map_texture != null:
        draw_texture_rect(_terrain_map_texture, map_rect, false)
    else:
        draw_rect(map_rect, Color(0.16, 0.25, 0.24), true)
    draw_rect(map_rect, Color(0.74, 0.79, 0.66, 0.9), false, 1.5)
    draw_string(font, map_center + Vector2(-9.0, -map_draw_radius + 18.0), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.96, 0.96, 0.84))

    # Exact same eight POI coordinates and bypass-road geometry as main.gd.
    var poi_positions: Array[Vector2] = []
    for i in range(8):
        var angle := TAU * float(i) / 8.0 + 0.22
        var radius := 410.0 if i == 5 else 135.0 + float((i * 73) % 195)
        var px := 260.0 if i == 7 else cos(angle) * radius
        var pz := 130.0 if i == 7 else sin(angle) * radius
        poi_positions.append(Vector2(px, pz))

    # Main radial access roads and the bypass loop.
    for poi_position in poi_positions:
        var radial := poi_position.normalized()
        _draw_map_road(Vector2.ZERO, poi_position - radial * 48.0, 5.0)
    for road_index in range(7):
        var road_a := poi_positions[road_index]
        var road_b := poi_positions[(road_index + 1) % 7]
        var road_direction := (road_b - road_a).normalized()
        var road_start := road_a + road_direction * 48.0
        var road_finish := road_b - road_direction * 48.0
        _draw_map_road(road_start, road_finish, 5.0)
        _draw_map_road(road_a - road_a.normalized() * 48.0, road_start, 4.0)
        _draw_map_road(road_b - road_b.normalized() * 48.0, road_finish, 4.0)
    var east_point := poi_positions[7]
    for connected_index in [0, 1]:
        var connected_point := poi_positions[connected_index]
        var connector_direction := (connected_point - east_point).normalized()
        var east_gate := east_point + connector_direction * 48.0
        var connected_gate := connected_point - connector_direction * 48.0
        _draw_map_road(east_gate, connected_gate, 5.0)
        _draw_map_road(east_point - east_point.normalized() * 48.0, east_gate, 4.0)
        _draw_map_road(connected_point - connected_point.normalized() * 48.0, connected_gate, 4.0)

    for i in range(poi_positions.size()):
        var point := _world_to_map(poi_positions[i])
        if point.distance_to(map_center) <= map_draw_radius - 10.0:
            var is_major := i in MAJOR_POI_IDS
            var pin_color := Color(0.95, 0.68, 0.25) if is_major else Color(0.78, 0.86, 0.72)
            draw_circle(point, 8.0 if is_major else 6.0, Color(0.08, 0.12, 0.10, 0.96))
            draw_circle(point, 5.5 if is_major else 4.0, pin_color)
            draw_string(font, point + Vector2(-3.0, 3.5), str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, 10, 8, Color(0.08, 0.12, 0.10))

    if is_instance_valid(world.player):
        var player_position := Vector2(world.player.global_position.x, world.player.global_position.z)
        var player_point := _world_to_map(player_position)
        if player_point.distance_to(map_center) <= map_draw_radius:
            draw_circle(player_point, 8.0, Color(0.25, 0.86, 0.62))
            draw_arc(player_point, 12.0, 0.0, TAU, 32, Color(0.25, 0.86, 0.62, 0.35), 2.0)
            draw_line(player_point, player_point + Vector2(sin(world.player.rotation.y), -cos(world.player.rotation.y)) * 20.0 * zoom, Color(0.35, 0.95, 0.72), 2.0)
            draw_string(font, player_point + Vector2(11, 16), "ВЫ", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.50, 1.0, 0.78))

    for i in range(user_markers.size()):
        var marker_point := _world_to_map(user_markers[i])
        if marker_point.distance_to(map_center) <= map_draw_radius:
            draw_circle(marker_point, 6.5, Color(0.95, 0.38, 0.22))
            draw_string(font, marker_point + Vector2(9, 4), "Метка %d" % (i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1.0, 0.74, 0.63))

    if has_selected_marker and is_instance_valid(world.player):
        var player_position := Vector2(world.player.global_position.x, world.player.global_position.z)
        var route_start := _world_to_map(player_position)
        var route_end := _world_to_map(selected_marker)
        if route_start.distance_to(map_center) <= map_draw_radius and route_end.distance_to(map_center) <= map_draw_radius:
            draw_line(route_start, route_end, Color(0.30, 0.86, 0.72, 0.95), 3.0)
        draw_string(font, panel_position + Vector2(panel_size.x * 0.70, 104), "МАРШРУТ", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.53, 0.92, 0.78))
        draw_string(font, panel_position + Vector2(panel_size.x * 0.70, 126), "До метки: %.0f м" % player_position.distance_to(selected_marker), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.82, 0.87, 0.78))

    var legend_x := panel_position.x + panel_size.x * 0.67
    var legend_y := panel_position.y + 170.0
    draw_string(font, Vector2(legend_x, legend_y), "ВАЖНЫЕ МЕСТА", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.88, 0.92, 0.82))
    var short_names := ["ГОРОД · МАГАЗИНЫ · АЗС", "ЛЕСОПИЛКА · СКЛАД", "ФОРТ · ВОЕННАЯ БАЗА", "БИОЦЕНТР · ЛАБОРАТОРИИ", "ОХОТНИЧИЙ ПОСТ", "ГРЕЙХЕЙВЕН · ПОРТ", "МЕТЕОСТАНЦИЯ", "ВОСТОЧНЫЙ НПЗ"]
    for i in range(short_names.size()):
        draw_string(font, Vector2(legend_x, legend_y + 22.0 + float(i) * 17.0), "%d · %s" % [i + 1, short_names[i]], HORIZONTAL_ALIGNMENT_LEFT, 150, 10, Color(0.82, 0.87, 0.78))
    draw_string(font, Vector2(legend_x, legend_y + 165), "ТИПЫ МЕСТНОСТИ", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.88, 0.92, 0.82))
    var biome_names := ["Побережье", "Лес", "Луга", "Нагорье", "Болото", "Промзона"]
    var biome_colors := [Color(0.72, 0.66, 0.48), Color(0.20, 0.36, 0.19), Color(0.42, 0.52, 0.25), Color(0.40, 0.42, 0.39), Color(0.25, 0.34, 0.25), Color(0.37, 0.37, 0.34)]
    for biome_index in range(biome_names.size()):
        var biome_y := legend_y + 185.0 + float(biome_index) * 15.0
        draw_rect(Rect2(Vector2(legend_x, biome_y - 8.0), Vector2(10.0, 10.0)), biome_colors[biome_index], true)
        draw_string(font, Vector2(legend_x + 15.0, biome_y), biome_names[biome_index], HORIZONTAL_ALIGNMENT_LEFT, 105, 9, Color(0.82, 0.87, 0.78))
    draw_string(font, Vector2(legend_x, legend_y + 285), "МЕТКИ И МАРШРУТ", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.88, 0.92, 0.82))
    draw_circle(Vector2(legend_x + 5, legend_y + 303), 4, Color(0.25, 0.86, 0.62))
    draw_string(font, Vector2(legend_x + 15, legend_y + 307), "Игрок", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.82, 0.87, 0.78))
    draw_circle(Vector2(legend_x + 5, legend_y + 321), 4, Color(0.95, 0.38, 0.22))
    draw_string(font, Vector2(legend_x + 15, legend_y + 325), "Твоя метка", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.82, 0.87, 0.78))
    draw_string(font, Vector2(legend_x, legend_y + 350), "Касание — метка", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.75, 0.81, 0.72))
    draw_string(font, Vector2(legend_x, legend_y + 366), "Перетаскивание — сдвиг", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(0.75, 0.81, 0.72))
    draw_string(font, Vector2(legend_x, legend_y + 382), "Размер острова: 1 км", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.86, 0.89, 0.79))

    close_rect = Rect2(panel_position + Vector2(panel_size.x - 48.0, 10.0), Vector2(36.0, 36.0))
    draw_rect(close_rect, Color(0.28, 0.12, 0.10, 0.95), true)
    draw_string(font, close_rect.position + Vector2(11, 25), "×", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color.WHITE)
    zoom_in_rect = Rect2(panel_position + Vector2(panel_size.x - 112.0, 58.0), Vector2(36.0, 30.0))
    zoom_out_rect = Rect2(panel_position + Vector2(panel_size.x - 70.0, 58.0), Vector2(36.0, 30.0))
    draw_rect(zoom_in_rect, Color(0.13, 0.20, 0.17, 0.96), true)
    draw_rect(zoom_out_rect, Color(0.13, 0.20, 0.17, 0.96), true)
    draw_string(font, zoom_in_rect.position + Vector2(12, 22), "+", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color.WHITE)
    draw_string(font, zoom_out_rect.position + Vector2(13, 21), "−", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color.WHITE)


func _build_topographic_texture() -> void:
    if not is_instance_valid(world) or not is_instance_valid(world.chunk_streamer):
        return
    var image := Image.create(MAP_RESOLUTION, MAP_RESOLUTION, false, Image.FORMAT_RGBA8)
    for py in range(MAP_RESOLUTION):
        var world_z := MAP_WORLD_RADIUS - float(py) / float(MAP_RESOLUTION - 1) * MAP_WORLD_RADIUS * 2.0
        for px in range(MAP_RESOLUTION):
            var world_x := -MAP_WORLD_RADIUS + float(px) / float(MAP_RESOLUTION - 1) * MAP_WORLD_RADIUS * 2.0
            var distance := Vector2(world_x, world_z).length()
            if distance > 468.0:
                var sea_depth := clampf((distance - 468.0) / 32.0, 0.0, 1.0)
                image.set_pixel(px, py, Color(0.055, 0.16, 0.19).lerp(Color(0.025, 0.085, 0.13), sea_depth))
                continue
            var height := float(world.chunk_streamer.call("height_at", world_x, world_z))
            var biome: String = BiomeCatalogScript.biome_at(world_x, world_z, height, distance)
            var base_color: Color = BiomeCatalogScript.BIOMES[biome]["color"]
            var height_tone := clampf((height - 4.0) / 55.0, 0.0, 1.0)
            var terrain_color := base_color.lerp(Color(0.48, 0.49, 0.43), height_tone * 0.48)
            var sample_x := float(world.chunk_streamer.call("height_at", world_x + 2.0, world_z))
            var sample_z := float(world.chunk_streamer.call("height_at", world_x, world_z + 2.0))
            var shade := clampf(0.94 + (height - sample_x) * 0.018 + (height - sample_z) * 0.014, 0.72, 1.18)
            terrain_color *= shade
            var contour := absf(fposmod(height + 100.0, 8.0) - 4.0)
            if contour < 0.30:
                terrain_color = terrain_color.darkened(0.17)
            if distance > 438.0:
                terrain_color = terrain_color.lerp(Color(0.72, 0.66, 0.48), clampf((distance - 438.0) / 30.0, 0.0, 0.75))
            image.set_pixel(px, py, Color(terrain_color.r, terrain_color.g, terrain_color.b, 1.0))
    _terrain_map_texture = ImageTexture.create_from_image(image)


func _draw_map_road(start_world: Vector2, end_world: Vector2, width: float) -> void:
    var start_point := _world_to_map(start_world)
    var end_point := _world_to_map(end_world)
    draw_line(start_point, end_point, Color(0.12, 0.14, 0.13, 0.94), width + 2.0, true)
    draw_line(start_point, end_point, Color(0.72, 0.66, 0.49, 0.96), width, true)
    draw_line(start_point, end_point, Color(0.88, 0.81, 0.63, 0.42), maxf(1.0, width * 0.25), true)

func _world_to_map(position: Vector2) -> Vector2:
    return map_center + pan_offset + Vector2(position.x, -position.y) * map_world_scale

func _map_to_world(position: Vector2) -> Vector2:
    var scale_value := maxf(map_world_scale, 0.0001)
    var relative := (position - map_center - pan_offset) / scale_value
    return Vector2(relative.x, -relative.y)

func _gui_input(event: InputEvent) -> void:
    if event is InputEventMouseButton:
        var mouse := event as InputEventMouseButton
        if mouse.button_index == MOUSE_BUTTON_RIGHT and mouse.pressed:
            if not user_markers.is_empty():
                user_markers.pop_back()
                has_selected_marker = not user_markers.is_empty()
                if has_selected_marker:
                    selected_marker = user_markers.back()
                _save_markers()
                queue_redraw()
            accept_event()
        elif mouse.button_index == MOUSE_BUTTON_WHEEL_UP and mouse.pressed:
            zoom = clampf(zoom * 1.12, 0.65, 2.2)
            queue_redraw()
            accept_event()
        elif mouse.button_index == MOUSE_BUTTON_WHEEL_DOWN and mouse.pressed:
            zoom = clampf(zoom / 1.12, 0.65, 2.2)
            queue_redraw()
            accept_event()
        elif mouse.button_index == MOUSE_BUTTON_LEFT:
            if mouse.pressed:
                _pointer_down(mouse.position)
            else:
                _pointer_up(mouse.position)
            accept_event()
    elif event is InputEventMouseMotion and _is_pointer_down:
        _pointer_move((event as InputEventMouseMotion).position)
        accept_event()
    elif event is InputEventScreenTouch:
        var touch := event as InputEventScreenTouch
        if touch.pressed:
            _pointer_down(touch.position)
        else:
            _pointer_up(touch.position)
        accept_event()
    elif event is InputEventScreenDrag and _pointer_down:
        _pointer_move((event as InputEventScreenDrag).position)
        accept_event()

func _pointer_down(position: Vector2) -> void:
    if close_rect.has_point(position):
        hide()
        return
    if zoom_in_rect.has_point(position):
        zoom = clampf(zoom * 1.18, 0.65, 2.2)
        queue_redraw()
        return
    if zoom_out_rect.has_point(position):
        zoom = clampf(zoom / 1.18, 0.65, 2.2)
        queue_redraw()
        return
    if position.distance_to(map_center) <= map_draw_radius:
        _is_pointer_down = true
        _did_drag = false
        _press_position = position
        _press_pan = pan_offset

func _pointer_move(position: Vector2) -> void:
    if not _is_pointer_down:
        return
    if position.distance_to(_press_position) > 7.0:
        _did_drag = true
    if _did_drag:
        pan_offset = _press_pan + position - _press_position
        queue_redraw()

func _pointer_up(position: Vector2) -> void:
    if not _pointer_down:
        return
    if not _did_drag and position.distance_to(map_center) <= map_draw_radius:
        var marker := _map_to_world(position)
        if marker.length() <= 500.0:
            user_markers.append(marker)
            if user_markers.size() > 20:
                user_markers.pop_front()
            selected_marker = marker
            has_selected_marker = true
            _save_markers()
            queue_redraw()
    _is_pointer_down = false

func _load_markers() -> void:
    for path in ["user://world_map_markers.json", "user://world_map_markers.json.bak"]:
        if not FileAccess.file_exists(path):
            continue
        var file := FileAccess.open(path, FileAccess.READ)
        if file == null:
            continue
        var parsed: Variant = JSON.parse_string(file.get_as_text())
        file.close()
        if not (parsed is Array):
            continue
        user_markers.clear()
        for entry in parsed:
            if user_markers.size() >= 20:
                break
            if not (entry is Array) or entry.size() < 2:
                continue
            var marker_x := float(entry[0])
            var marker_z := float(entry[1])
            if not is_finite(marker_x) or not is_finite(marker_z):
                continue
            var marker := Vector2(marker_x, marker_z)
            if marker.length() > MAP_WORLD_RADIUS:
                marker = marker.normalized() * MAP_WORLD_RADIUS
            user_markers.append(marker)
        if not user_markers.is_empty():
            break
    if not user_markers.is_empty():
        selected_marker = user_markers.back()
        has_selected_marker = true

func _save_markers() -> void:
    var payload: Array = []
    for marker in user_markers:
        if payload.size() >= 20:
            break
        if not is_finite(marker.x) or not is_finite(marker.y):
            continue
        payload.append([clampf(marker.x, -MAP_WORLD_RADIUS, MAP_WORLD_RADIUS), clampf(marker.y, -MAP_WORLD_RADIUS, MAP_WORLD_RADIUS)])
    var temporary_path := "user://world_map_markers.json.tmp"
    var file := FileAccess.open(temporary_path, FileAccess.WRITE)
    if file == null:
        return
    file.store_string(JSON.stringify(payload))
    file.flush()
    var write_error := file.get_error()
    file.close()
    if write_error != OK:
        DirAccess.remove_absolute(ProjectSettings.globalize_path(temporary_path))
        return
    var destination := ProjectSettings.globalize_path("user://world_map_markers.json")
    var temporary := ProjectSettings.globalize_path(temporary_path)
    var backup := destination + ".bak"
    var had_previous := FileAccess.file_exists("user://world_map_markers.json")
    if had_previous:
        if FileAccess.file_exists("user://world_map_markers.json.bak"):
            DirAccess.remove_absolute(backup)
        var backup_error := DirAccess.rename_absolute(destination, backup)
        if backup_error != OK:
            DirAccess.remove_absolute(temporary)
            return
    var replace_error := DirAccess.rename_absolute(temporary, destination)
    if replace_error != OK:
        if had_previous and FileAccess.file_exists("user://world_map_markers.json.bak"):
            DirAccess.rename_absolute(backup, destination)
        return
    if had_previous and FileAccess.file_exists("user://world_map_markers.json.bak"):
        DirAccess.remove_absolute(backup)
