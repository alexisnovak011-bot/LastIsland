extends Control
## Lightweight, touch-friendly world map with player position, POIs and user waypoints.

const POI_NAMES: Array[String] = [
    "Прибрежный — город, магазины и АЗС", "Старая лесопилка", "Форт Север-7 — военная база", "Биоцентр — лаборатории",
    "Охотничий пост", "Грейхейвен — порт и логистика", "Метеостанция", "Восточный НПЗ — нефтепереработка"
]

var world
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

    var map_diameter := minf(panel_size.y - 100.0, panel_size.x * 0.68)
    map_draw_radius = map_diameter * 0.5
    map_world_scale = map_draw_radius / 500.0 * zoom
    map_center = panel_position + Vector2(24.0 + map_diameter * 0.5, panel_size.y * 0.54)
    draw_circle(map_center, map_draw_radius, Color(0.22, 0.29, 0.24))
    draw_arc(map_center, map_draw_radius, 0.0, TAU, 96, Color(0.70, 0.75, 0.61), 2.0)
    if zoom <= 1.0:
        draw_arc(map_center + pan_offset, map_draw_radius * zoom, 0.0, TAU, 96, Color(0.84, 0.84, 0.69, 0.72), 1.0)
    for ring in range(1, 5):
        draw_arc(map_center, map_draw_radius * float(ring) / 5.0, 0.0, TAU, 64, Color(0.64, 0.70, 0.58, 0.22), 1.0)
    for axis in [-1.0, 1.0]:
        draw_line(map_center + Vector2(-map_draw_radius, axis * map_draw_radius * 0.5), map_center + Vector2(map_draw_radius, -axis * map_draw_radius * 0.5), Color(0.60, 0.67, 0.56, 0.13), 1.0)

    # Existing POI placement is reproduced here so every marker matches the world generator.
    var poi_positions: Array[Vector2] = []
    for i in range(8):
        var angle := TAU * float(i) / 8.0 + 0.22
        var radius := 410.0 if i == 5 else 135.0 + float((i * 73) % 195)
        var px := 260.0 if i == 7 else cos(angle) * radius
        var pz := 130.0 if i == 7 else sin(angle) * radius
        poi_positions.append(Vector2(px, pz))
        var point := _world_to_map(Vector2(px, pz))
        if point.distance_to(map_center) <= map_draw_radius:
            var poi_world := Vector2(px, pz)
            var radial_direction := poi_world.normalized()
            var road_end := poi_world - radial_direction * 48.0
            draw_line(map_center + pan_offset, _world_to_map(road_end), Color(0.68, 0.63, 0.43, 0.34), maxf(1.0, 2.0 * zoom))
            draw_circle(point, 5.5, Color(0.88, 0.72, 0.34))
            draw_arc(point, 8.0, 0.0, TAU, 32, Color(0.95, 0.84, 0.54, 0.55), 1.0)

    # Secondary roads form a bypass loop around the large sites.
    for road_index in range(7):
        var road_a := poi_positions[road_index]
        var road_b := poi_positions[(road_index + 1) % 7]
        var road_direction := (road_b - road_a).normalized()
        var road_start := road_a + road_direction * 48.0
        var road_finish := road_b - road_direction * 48.0
        draw_line(_world_to_map(road_start), _world_to_map(road_finish), Color(0.42, 0.48, 0.43, 0.72), maxf(1.0, 2.4 * zoom))
    var east_point := poi_positions[7]
    for connected_index in [0, 1]:
        var connected_point := poi_positions[connected_index]
        var connector_direction := (connected_point - east_point).normalized()
        draw_line(_world_to_map(east_point + connector_direction * 48.0), _world_to_map(connected_point - connector_direction * 48.0), Color(0.42, 0.48, 0.43, 0.72), maxf(1.0, 2.4 * zoom))

    for i in range(poi_positions.size()):
        var point := _world_to_map(poi_positions[i])
        if point.distance_to(map_center) <= map_draw_radius - 10.0:
            draw_string(font, point + Vector2(8, -6), "%d" % (i + 1), HORIZONTAL_ALIGNMENT_LEFT, 18, 12, Color(0.98, 0.96, 0.82))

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

    var legend_x := panel_position.x + panel_size.x * 0.70
    var legend_y := panel_position.y + 170.0
    draw_string(font, Vector2(legend_x, legend_y), "ВАЖНЫЕ МЕСТА", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.88, 0.92, 0.82))
    var short_names := ["Город / АЗС", "Лесопилка", "Форт Север-7", "Биоцентр", "Охот. пост", "Порт / логистика", "Метеостанция", "НПЗ / топливо"]
    for i in range(short_names.size()):
        draw_string(font, Vector2(legend_x, legend_y + 22.0 + float(i) * 17.0), "%d · %s" % [i + 1, short_names[i]], HORIZONTAL_ALIGNMENT_LEFT, 150, 10, Color(0.82, 0.87, 0.78))
    draw_string(font, Vector2(legend_x, legend_y + 170), "МЕТКИ И МАРШРУТ", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.88, 0.92, 0.82))
    draw_circle(Vector2(legend_x + 5, legend_y + 192), 4, Color(0.25, 0.86, 0.62))
    draw_string(font, Vector2(legend_x + 15, legend_y + 196), "Игрок", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.82, 0.87, 0.78))
    draw_circle(Vector2(legend_x + 5, legend_y + 212), 4, Color(0.95, 0.38, 0.22))
    draw_string(font, Vector2(legend_x + 15, legend_y + 216), "Твоя метка", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.82, 0.87, 0.78))
    draw_string(font, Vector2(legend_x, legend_y + 246), "Касание — метка", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.75, 0.81, 0.72))
    draw_string(font, Vector2(legend_x, legend_y + 263), "Перетаскивание — сдвиг", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.75, 0.81, 0.72))
    draw_string(font, Vector2(legend_x, legend_y + 280), "Правая кнопка — удалить", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.75, 0.81, 0.72))
    draw_string(font, Vector2(legend_x, legend_y + 300), "Размер острова: 1 км", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.86, 0.89, 0.79))

    close_rect = Rect2(panel_position + Vector2(panel_size.x - 48.0, 10.0), Vector2(36.0, 36.0))
    draw_rect(close_rect, Color(0.28, 0.12, 0.10, 0.95), true)
    draw_string(font, close_rect.position + Vector2(11, 25), "×", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color.WHITE)
    zoom_in_rect = Rect2(panel_position + Vector2(panel_size.x - 112.0, 58.0), Vector2(36.0, 30.0))
    zoom_out_rect = Rect2(panel_position + Vector2(panel_size.x - 70.0, 58.0), Vector2(36.0, 30.0))
    draw_rect(zoom_in_rect, Color(0.13, 0.20, 0.17, 0.96), true)
    draw_rect(zoom_out_rect, Color(0.13, 0.20, 0.17, 0.96), true)
    draw_string(font, zoom_in_rect.position + Vector2(12, 22), "+", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color.WHITE)
    draw_string(font, zoom_out_rect.position + Vector2(13, 21), "−", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color.WHITE)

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
    var path := "user://world_map_markers.json"
    if not FileAccess.file_exists(path):
        return
    var file := FileAccess.open(path, FileAccess.READ)
    if file == null:
        return
    var parsed: Variant = JSON.parse_string(file.get_as_text())
    if parsed is Array:
        for entry in parsed:
            if entry is Array and entry.size() >= 2:
                user_markers.append(Vector2(float(entry[0]), float(entry[1])))
    if not user_markers.is_empty():
        selected_marker = user_markers.back()
        has_selected_marker = true

func _save_markers() -> void:
    var payload: Array = []
    for marker in user_markers:
        payload.append([marker.x, marker.y])
    var file := FileAccess.open("user://world_map_markers.json", FileAccess.WRITE)
    if file != null:
        file.store_string(JSON.stringify(payload))
