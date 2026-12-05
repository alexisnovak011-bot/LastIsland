extends Control

# Mobile combat layout: left thumb moves, right thumb looks, right-side buttons act.
# Utility actions stay inside a compact menu instead of covering the play area.

var world
var player
var joystick_vector := Vector2.ZERO
var joystick_origin := Vector2.ZERO
var joystick_touch := -1
var look_touch := -1
var last_look := Vector2.ZERO
var sprint_pressed := false
var crouch_pressed := false
var jump_just_pressed := false
var attack_just_pressed := false
var weapon_just_pressed := false
var weapon_pressed := false
var interact_just_pressed := false
var reload_just_pressed := false
var switch_weapon_just_pressed := false
var camera_just_pressed := false
var aim_pressed := false
var health_bar: ProgressBar
var hunger_bar: ProgressBar
var thirst_bar: ProgressBar
var stamina_bar: ProgressBar
var stats_label: Label
var fps_label: Label
var _fps_sample_time: float = 0.0
var _fps_sample_frames: int = 0
var ammo_label: Label
var toast_label: Label
var utility_panel: PanelContainer
var settings_panel: PanelContainer
var normal_sensitivity_slider: HSlider
var aim_sensitivity_slider: HSlider
var invert_y_toggle: CheckButton
var normal_sensitivity_value: Label
var aim_sensitivity_value: Label
var craft_panel: PanelContainer
var game_over_panel: PanelContainer
var network_panel: PanelContainer
var network_status_label: Label
var network_address_input: LineEdit
var inventory_panel: PanelContainer
var inventory_cells: Dictionary = {}
var utility_open := false
var _buttons: Dictionary = {}
var _pending_normal_sensitivity: float = 0.004
var _pending_aim_sensitivity: float = 0.0024
var _pending_invert_y: bool = false
var environment_status_text: String = ""
var fps_option: OptionButton
var quality_option: OptionButton
var master_volume_slider: HSlider
var effects_volume_slider: HSlider
var ambience_volume_slider: HSlider
var gyro_toggle: CheckButton
var gyro_sensitivity_slider: HSlider
var hud_edit_mode: bool = false
var dragged_button: Button
var edit_done_button: Button
var drag_offset: Vector2 = Vector2.ZERO
var _pending_fps: int = 60
var _pending_quality: int = 2
var _pending_volume: float = 0.8
var _pending_effects: float = 0.9
var _pending_ambience: float = 0.65
var _pending_gyro: bool = false
var _pending_gyro_sensitivity: float = 1.0
var _minimap_refresh_clock: float = 0.0
var flight_up_pressed: bool = false
var flight_down_pressed: bool = false
var developer_flight_active: bool = false

func setup(world_node: Node, player_node: CharacterBody3D) -> void:
    world = world_node
    player = player_node
    mouse_filter = Control.MOUSE_FILTER_PASS
    _load_control_settings()
    _build_ui()
    set_camera_mode(false)
    _apply_control_settings()
    resized.connect(_layout_ui)
    call_deferred("_layout_ui")

func _build_ui() -> void:
    var top := VBoxContainer.new()
    top.name = "Vitals"
    top.position = Vector2(18, 16)
    top.add_theme_constant_override("separation", 4)
    top.mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_child(top)
    health_bar = _bar(Color(0.78, 0.18, 0.16), 176)
    hunger_bar = _bar(Color(0.85, 0.58, 0.16), 146)
    thirst_bar = _bar(Color(0.18, 0.52, 0.85), 146)
    stamina_bar = _bar(Color(0.38, 0.72, 0.42), 146)
    top.add_child(health_bar)
    top.add_child(hunger_bar)
    top.add_child(thirst_bar)
    top.add_child(stamina_bar)
    stats_label = Label.new()
    stats_label.add_theme_font_size_override("font_size", 13)
    stats_label.add_theme_color_override("font_color", Color(0.94, 0.96, 0.93))
    stats_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
    stats_label.add_theme_constant_override("shadow_offset_x", 1)
    stats_label.add_theme_constant_override("shadow_offset_y", 1)
    top.add_child(stats_label)
    fps_label = Label.new()
    fps_label.add_theme_font_size_override("font_size", 14)
    fps_label.add_theme_color_override("font_color", Color(0.55, 0.95, 0.62))
    fps_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
    fps_label.add_theme_constant_override("shadow_offset_x", 1)
    fps_label.add_theme_constant_override("shadow_offset_y", 1)
    fps_label.text = "FPS: --.-  |  --.- ms"
    top.add_child(fps_label)

    ammo_label = Label.new()
    ammo_label.name = "Ammo"
    ammo_label.set_anchors_preset(Control.PRESET_TOP_RIGHT)
    ammo_label.position = Vector2(-190, 18)
    ammo_label.size = Vector2(170, 34)
    ammo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
    ammo_label.add_theme_font_size_override("font_size", 21)
    ammo_label.add_theme_color_override("font_color", Color.WHITE)
    ammo_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.95))
    ammo_label.add_theme_constant_override("shadow_offset_x", 2)
    ammo_label.add_theme_constant_override("shadow_offset_y", 2)
    add_child(ammo_label)

    toast_label = Label.new()
    toast_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
    toast_label.position.y = 74
    toast_label.size = Vector2(420, 36)
    toast_label.position.x = -210
    toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    toast_label.add_theme_font_size_override("font_size", 18)
    toast_label.add_theme_color_override("font_color", Color.WHITE)
    add_child(toast_label)

    # Combat cluster. Anchored to the lower-right so it scales with aspect ratio.
    _button("ОГОНЬ", Vector2(1, 1), Vector2(-112, -148), Vector2(88, 88), "weapon", 18, Color(0.62, 0.16, 0.12, 0.88))
    _button("ПРИЦЕЛ", Vector2(1, 1), Vector2(-214, -151), Vector2(66, 66), "aim", 14)
    _button("ПРЫЖОК", Vector2(1, 1), Vector2(-112, -248), Vector2(68, 68), "jump", 13)
    _button("УДАР", Vector2(1, 1), Vector2(-205, -248), Vector2(68, 68), "attack", 12)
    _button("ВЗЯТЬ", Vector2(1, 1), Vector2(-300, -148), Vector2(68, 68), "interact", 13)
    _button("ПЕРЕЗАРЯДКА", Vector2(1, 1), Vector2(-405, -148), Vector2(96, 54), "reload", 10)
    _button("ОРУЖИЕ", Vector2(1, 1), Vector2(-405, -211), Vector2(96, 54), "switch_weapon", 11)
    _button("ПРИСЕСТЬ", Vector2(1, 1), Vector2(-300, -235), Vector2(68, 58), "crouch", 11)
    _button("БЕГ", Vector2(0, 1), Vector2(194, -88), Vector2(76, 52), "sprint", 11)
    _button("МЕНЮ", Vector2(1, 0), Vector2(-92, 62), Vector2(72, 42), "menu", 12)
    _button("КАМЕРА", Vector2(1, 0), Vector2(-174, 62), Vector2(72, 42), "camera", 12)
    _button("НАСТРОЙКИ", Vector2(1, 0), Vector2(-276, 62), Vector2(92, 42), "settings", 11)
    _button("ОНЛАЙН", Vector2(1, 0), Vector2(-365, 62), Vector2(82, 42), "network", 11)
    _button("РЮКЗАК", Vector2(0, 0), Vector2(18, 116), Vector2(92, 40), "inventory", 11)
    _button("КАРТА", Vector2(0, 0), Vector2(18, 162), Vector2(92, 40), "map", 11)
    _button("ПОЛЁТ DEV", Vector2(0, 0), Vector2(18, 208), Vector2(112, 40), "dev_flight", 11, Color(0.12, 0.22, 0.30, 0.92))
    _button("ВВЕРХ", Vector2(0, 0), Vector2(18, 254), Vector2(76, 40), "flight_up", 11)
    _button("ВНИЗ", Vector2(0, 0), Vector2(100, 254), Vector2(76, 40), "flight_down", 11)
    _buttons["flight_up"].hide()
    _buttons["flight_down"].hide()
    _button("ГОТОВО", Vector2(0.5, 0), Vector2(-54, 18), Vector2(108, 44), "hud_done", 13)
    edit_done_button = _buttons.get("hud_done")
    edit_done_button.hide()

    utility_panel = _make_panel("МЕНЮ ВЫЖИВАНИЯ", Vector2(300, 330))
    var utility_box := utility_panel.get_child(0) as VBoxContainer
    _panel_button(utility_box, "Крафт и строительство", _toggle_craft)
    _panel_button(utility_box, "Съесть ягоды", world.consume_berries)
    _panel_button(utility_box, "Выпить воду", world.drink_water)
    _panel_button(utility_box, "Использовать аптечку", world.use_medkit)
    _panel_button(utility_box, "Починить стену", world.repair_nearest)
    _panel_button(utility_box, "Сохранить игру", world.save_game)
    _panel_button(utility_box, "Загрузить игру", world.load_game)
    _panel_button(utility_box, "Закрыть", func(): utility_panel.hide(); utility_open = false)
    utility_panel.visible = false
    add_child(utility_panel)

    _build_settings_panel()
    normal_sensitivity_slider.value = clampf(_pending_normal_sensitivity, normal_sensitivity_slider.min_value, normal_sensitivity_slider.max_value)
    aim_sensitivity_slider.value = clampf(_pending_aim_sensitivity, aim_sensitivity_slider.min_value, aim_sensitivity_slider.max_value)
    invert_y_toggle.button_pressed = _pending_invert_y
    _select_option_by_id(fps_option, _pending_fps)
    _select_option_by_id(quality_option, _pending_quality)
    master_volume_slider.value = _pending_volume
    effects_volume_slider.value = _pending_effects
    ambience_volume_slider.value = _pending_ambience
    gyro_toggle.button_pressed = _pending_gyro
    gyro_sensitivity_slider.value = _pending_gyro_sensitivity
    Engine.max_fps = _pending_fps
    SoundManager.set_master_volume(_pending_volume)
    SoundManager.set_bus_volume("SFX", _pending_effects)
    SoundManager.set_bus_volume("Ambience", _pending_ambience)
    _on_graphics_changed(quality_option.selected)
    _on_gyro_changed()
    _load_hud_layout()
    _refresh_sensitivity_labels()

    craft_panel = _make_panel("СОЗДАНИЕ ПРЕДМЕТОВ", Vector2(390, 640))
    var craft_box := craft_panel.get_child(0) as VBoxContainer
    _panel_button(craft_box, "Топор — 2 дерева + 1 камень", func(): world.craft("axe"))
    _panel_button(craft_box, "Деревянная стена — 5 дерева + 1 камень", func(): world.craft("wall"))
    _panel_button(craft_box, "Фундамент — 4 дерева + 2 камня", func(): world.craft("foundation"))
    _panel_button(craft_box, "Дверь — 6 дерева", func(): world.craft("door"))
    _panel_button(craft_box, "Ящик — 8 дерева + 1 камень", func(): world.craft("storage"))
    _panel_button(craft_box, "Бинт — 2 ткани + трава", func(): world.craft("cloth_bandage"))
    _panel_button(craft_box, "Каменный топор — 3 дерева + 2 камня", func(): world.craft("stone_axe"))
    _panel_button(craft_box, "Костёр — 8 дерева + 4 камня", func(): world.craft("campfire"))
    _panel_button(craft_box, "Патроны — 2 металлолома", func(): world.craft("ammo_bundle"))
    _panel_button(craft_box, "Укреплённая стена — уровень 2", func(): world.craft("reinforced_wall"))
    _panel_button(craft_box, "Тёплая куртка — 3 шкуры + 5 ткани", func(): world.craft("warm_jacket"))
    _panel_button(craft_box, "Починить ближайшую стену", world.repair_nearest)
    _panel_button(craft_box, "Назад", func(): craft_panel.hide(); utility_panel.show())
    craft_panel.visible = false
    add_child(craft_panel)

    game_over_panel = _make_panel("ВЫ ПОГИБЛИ", Vector2(320, 180))
    var over_box := game_over_panel.get_child(0) as VBoxContainer
    _panel_button(over_box, "Начать заново", func(): world.restart())
    game_over_panel.visible = false
    add_child(game_over_panel)

    _build_network_panel()
    _build_inventory_panel()

func _build_network_panel() -> void:
    network_panel = _make_panel("СЕТЕВАЯ ИГРА · LAN / ENET", Vector2(390, 250))
    var box := network_panel.get_child(0) as VBoxContainer
    network_status_label = Label.new()
    network_status_label.text = "Одиночная игра"
    network_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    box.add_child(network_status_label)
    network_address_input = LineEdit.new()
    network_address_input.placeholder_text = "IP сервера, например 192.168.1.10"
    network_address_input.text = "127.0.0.1"
    box.add_child(network_address_input)
    _panel_button(box, "Создать сервер (порт 2456)", world.host_multiplayer)
    _panel_button(box, "Подключиться", func(): world.join_multiplayer(network_address_input.text))
    _panel_button(box, "Отключиться", world.leave_multiplayer)
    _panel_button(box, "Закрыть", func(): network_panel.hide())
    network_panel.hide()
    add_child(network_panel)

func _build_inventory_panel() -> void:
    inventory_panel = _make_panel("РЮКЗАК И РЕСУРСЫ", Vector2(380, 500))
    var box := inventory_panel.get_child(0) as VBoxContainer
    var grid := GridContainer.new()
    grid.columns = 3
    grid.add_theme_constant_override("h_separation", 8)
    grid.add_theme_constant_override("v_separation", 8)
    box.add_child(grid)
    var item_names: Array[String] = ["wood", "stone", "berries", "water", "medkit", "scrap", "rifle_ammo", "pistol_ammo", "shells", "meat", "hide", "cloth", "herbs", "bandage", "stone_axe", "campfire", "reinforced_wall", "warm_jacket"]
    var labels: Dictionary = {"wood": "Дерево", "stone": "Камень", "berries": "Ягоды", "water": "Вода", "medkit": "Аптечки", "scrap": "Металл", "rifle_ammo": "Патроны винт.", "pistol_ammo": "Патроны пист.", "shells": "Дробь", "meat": "Мясо", "hide": "Шкура", "cloth": "Ткань", "herbs": "Травы", "bandage": "Бинт", "stone_axe": "Топор", "campfire": "Костёр", "reinforced_wall": "Стена+", "warm_jacket": "Куртка"}
    for item in item_names:
        var cell := Button.new()
        cell.custom_minimum_size = Vector2(102, 54)
        cell.text = str(labels[item]) + "\n0"
        cell.add_theme_font_size_override("font_size", 12)
        if item == "water":
            cell.pressed.connect(world.drink_water)
        elif item == "medkit":
            cell.pressed.connect(world.use_medkit)
        elif item == "berries":
            cell.pressed.connect(world.consume_berries)
        elif item == "meat":
            cell.pressed.connect(world.consume_meat)
        elif item == "bandage":
            cell.pressed.connect(world.use_bandage)
        elif item == "stone_axe":
            cell.pressed.connect(world.equip_stone_axe)
        elif item == "campfire":
            cell.pressed.connect(world.place_campfire)
        elif item == "reinforced_wall":
            cell.pressed.connect(world.place_reinforced_wall)
        elif item == "warm_jacket":
            cell.pressed.connect(world.equip_warm_jacket)
        grid.add_child(cell)
        cell.set_meta("display_name", labels[item])
        inventory_cells[item] = cell
    _panel_button(box, "Закрыть", func(): inventory_panel.hide())
    inventory_panel.hide()
    add_child(inventory_panel)

func close_world_panels() -> void:
    utility_panel.hide()
    settings_panel.hide()
    craft_panel.hide()
    game_over_panel.hide()
    network_panel.hide()
    inventory_panel.hide()
    utility_open = false

func _layout_ui() -> void:
    if is_instance_valid(toast_label):
        toast_label.position = Vector2((size.x - toast_label.size.x) * 0.5, 74)
    queue_redraw()

func _make_panel(title_text: String, panel_size: Vector2) -> PanelContainer:
    var panel := PanelContainer.new()
    panel.set_anchors_preset(Control.PRESET_CENTER)
    panel.position = -panel_size * 0.5
    panel.custom_minimum_size = panel_size
    var style := StyleBoxFlat.new()
    style.bg_color = Color(0.035, 0.055, 0.06, 0.96)
    style.border_color = Color(0.52, 0.62, 0.55, 0.95)
    style.set_border_width_all(2)
    style.set_corner_radius_all(12)
    style.content_margin_left = 12
    style.content_margin_right = 12
    style.content_margin_top = 10
    style.content_margin_bottom = 10
    panel.add_theme_stylebox_override("panel", style)
    var box := VBoxContainer.new()
    box.add_theme_constant_override("separation", 7)
    panel.add_child(box)
    var heading := Label.new()
    heading.text = title_text
    heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    heading.add_theme_font_size_override("font_size", 17)
    heading.add_theme_color_override("font_color", Color(0.83, 0.88, 0.78))
    box.add_child(heading)
    return panel

func _bar(color: Color, width: float) -> ProgressBar:
    var b := ProgressBar.new()
    b.custom_minimum_size = Vector2(width, 13)
    b.max_value = 100
    b.show_percentage = false
    var fill := StyleBoxFlat.new()
    fill.bg_color = color
    fill.set_corner_radius_all(4)
    b.add_theme_stylebox_override("fill", fill)
    var bg := StyleBoxFlat.new()
    bg.bg_color = Color(0.025, 0.035, 0.04, 0.78)
    bg.set_corner_radius_all(4)
    b.add_theme_stylebox_override("background", bg)
    return b

func _button(caption: String, anchor: Vector2, offset: Vector2, button_size: Vector2, action: String, font_size: int = 13, tint: Color = Color(0.055, 0.085, 0.09, 0.82)) -> void:
    var b := Button.new()
    b.text = caption
    b.anchor_left = anchor.x
    b.anchor_right = anchor.x
    b.anchor_top = anchor.y
    b.anchor_bottom = anchor.y
    b.offset_left = offset.x
    b.offset_top = offset.y
    b.offset_right = offset.x + button_size.x
    b.offset_bottom = offset.y + button_size.y
    b.custom_minimum_size = button_size
    b.add_theme_font_size_override("font_size", font_size)
    b.add_theme_color_override("font_color", Color(0.96, 0.97, 0.94))
    b.add_theme_color_override("font_hover_color", Color.WHITE)
    var normal := StyleBoxFlat.new()
    normal.bg_color = tint
    normal.border_color = Color(0.72, 0.79, 0.70, 0.82)
    normal.set_border_width_all(1)
    normal.set_corner_radius_all(34 if button_size.x >= 68 and button_size.x == button_size.y else 11)
    normal.content_margin_left = 4
    normal.content_margin_right = 4
    normal.content_margin_top = 4
    normal.content_margin_bottom = 4
    var pressed := normal.duplicate() as StyleBoxFlat
    pressed.bg_color = tint.lightened(0.22)
    b.add_theme_stylebox_override("normal", normal)
    b.add_theme_stylebox_override("hover", pressed)
    b.add_theme_stylebox_override("pressed", pressed)
    b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
    add_child(b)
    _buttons[action] = b
    match action:
        "weapon":
            b.button_down.connect(func(): weapon_pressed = true; weapon_just_pressed = true)
            b.button_up.connect(func(): weapon_pressed = false)
        "attack": b.pressed.connect(func(): attack_just_pressed = true)
        "interact": b.pressed.connect(func(): interact_just_pressed = true)
        "jump": b.pressed.connect(func(): jump_just_pressed = true)
        "sprint":
            b.button_down.connect(func(): sprint_pressed = true)
            b.button_up.connect(func(): sprint_pressed = false)
        "camera": b.pressed.connect(func(): camera_just_pressed = true)
        "reload": b.pressed.connect(func(): reload_just_pressed = true)
        "switch_weapon": b.pressed.connect(func(): switch_weapon_just_pressed = true)
        "network": b.pressed.connect(func(): network_panel.visible = not network_panel.visible; inventory_panel.hide(); utility_panel.hide(); craft_panel.hide(); settings_panel.hide())
        "inventory": b.pressed.connect(func(): inventory_panel.visible = not inventory_panel.visible; network_panel.hide(); utility_panel.hide(); craft_panel.hide(); settings_panel.hide())
        "map": b.pressed.connect(world.toggle_world_map)
        "dev_flight": b.pressed.connect(world.toggle_developer_flight)
        "flight_up":
            b.button_down.connect(func(): flight_up_pressed = true)
            b.button_up.connect(func(): flight_up_pressed = false)
        "flight_down":
            b.button_down.connect(func(): flight_down_pressed = true)
            b.button_up.connect(func(): flight_down_pressed = false)
        "settings": b.pressed.connect(_toggle_settings)
        "hud_done": b.pressed.connect(_finish_hud_edit)
        "aim": b.pressed.connect(_toggle_aim)
        "menu": b.pressed.connect(_toggle_utility)
        "crouch": b.pressed.connect(func(): _toggle_crouch(b))

func _build_settings_panel() -> void:
    settings_panel = _make_panel("НАСТРОЙКИ ИГРЫ", Vector2(470, 590))
    var scroll := ScrollContainer.new()
    scroll.custom_minimum_size = Vector2(440, 500)
    var box := VBoxContainer.new()
    box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    box.add_theme_constant_override("separation", 8)
    scroll.add_child(box)
    settings_panel.get_child(0).add_child(scroll)

    _section_label(box, "ГРАФИКА")
    fps_option = OptionButton.new()
    for fps in [30, 45, 60, 90, 120]:
        fps_option.add_item("%d FPS" % fps, fps)
    box.add_child(_labeled_control("Ограничение кадров", fps_option))
    quality_option = OptionButton.new()
    quality_option.add_item("Низкое", 0)
    quality_option.add_item("Среднее", 1)
    quality_option.add_item("Высокое", 2)
    quality_option.add_item("Ультра", 3)
    box.add_child(_labeled_control("Качество графики", quality_option))

    _section_label(box, "ЗВУК")
    master_volume_slider = HSlider.new()
    master_volume_slider.min_value = 0.0
    master_volume_slider.max_value = 1.0
    master_volume_slider.step = 0.05
    box.add_child(_labeled_control("Общая громкость", master_volume_slider))
    effects_volume_slider = HSlider.new()
    effects_volume_slider.min_value = 0.0
    effects_volume_slider.max_value = 1.0
    effects_volume_slider.step = 0.05
    box.add_child(_labeled_control("Звуковые эффекты", effects_volume_slider))
    ambience_volume_slider = HSlider.new()
    ambience_volume_slider.min_value = 0.0
    ambience_volume_slider.max_value = 1.0
    ambience_volume_slider.step = 0.05
    box.add_child(_labeled_control("Окружение и погода", ambience_volume_slider))

    _section_label(box, "УПРАВЛЕНИЕ")
    normal_sensitivity_slider = HSlider.new()
    normal_sensitivity_slider.min_value = 0.001
    normal_sensitivity_slider.max_value = 0.012
    normal_sensitivity_slider.step = 0.0005
    box.add_child(_labeled_control("Чувствительность камеры", normal_sensitivity_slider))
    aim_sensitivity_slider = HSlider.new()
    aim_sensitivity_slider.min_value = 0.0008
    aim_sensitivity_slider.max_value = 0.008
    aim_sensitivity_slider.step = 0.0002
    box.add_child(_labeled_control("Чувствительность прицела", aim_sensitivity_slider))
    invert_y_toggle = CheckButton.new()
    invert_y_toggle.text = "Инвертировать вертикальную ось"
    box.add_child(invert_y_toggle)

    _section_label(box, "ГИРОСКОП")
    gyro_toggle = CheckButton.new()
    gyro_toggle.text = "Включить гироскоп (Android)"
    box.add_child(gyro_toggle)
    gyro_sensitivity_slider = HSlider.new()
    gyro_sensitivity_slider.min_value = 0.2
    gyro_sensitivity_slider.max_value = 3.0
    gyro_sensitivity_slider.step = 0.1
    box.add_child(_labeled_control("Чувствительность гироскопа", gyro_sensitivity_slider))

    _section_label(box, "РАСПОЛОЖЕНИЕ КНОПОК")
    _panel_button(box, "РЕДАКТИРОВАТЬ РАСКЛАДКУ HUD", _toggle_hud_edit)
    _panel_button(box, "СБРОСИТЬ РАСКЛАДКУ", _reset_hud_layout)
    _panel_button(box, "СБРОСИТЬ ВСЕ НАСТРОЙКИ", _reset_all_settings)
    _panel_button(box, "СОХРАНИТЬ И ЗАКРЫТЬ", _close_settings)

    fps_option.item_selected.connect(_on_graphics_changed)
    quality_option.item_selected.connect(_on_graphics_changed)
    master_volume_slider.value_changed.connect(_on_volume_changed)
    effects_volume_slider.value_changed.connect(_on_effects_volume_changed)
    ambience_volume_slider.value_changed.connect(_on_ambience_volume_changed)
    normal_sensitivity_slider.value_changed.connect(_on_look_settings_changed)
    aim_sensitivity_slider.value_changed.connect(_on_look_settings_changed)
    invert_y_toggle.toggled.connect(_on_invert_y_changed)
    gyro_toggle.toggled.connect(_on_gyro_changed)
    gyro_sensitivity_slider.value_changed.connect(_on_gyro_changed)
    settings_panel.visible = false
    add_child(settings_panel)
    _refresh_sensitivity_labels()

func _section_label(parent: VBoxContainer, caption: String) -> void:
    var label := Label.new()
    label.text = "— " + caption + " —"
    label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    label.add_theme_color_override("font_color", Color(0.55, 0.83, 0.67))
    parent.add_child(label)

func _labeled_control(caption: String, control: Control) -> Control:
    var wrap := VBoxContainer.new()
    var label := Label.new()
    label.text = caption
    wrap.add_child(label)
    wrap.add_child(control)
    return wrap

func _on_graphics_changed(_index: int) -> void:
    var fps := fps_option.get_item_id(fps_option.selected)
    Engine.max_fps = fps
    var quality := quality_option.get_item_id(quality_option.selected)
    # Apply the selected tier to streamed world detail as well as sun shadows.
    if is_instance_valid(world) and world.has_method("_on_quality_changed"):
        world.call("_on_quality_changed", mini(quality, 2))
    if is_instance_valid(world.sun_light):
        world.sun_light.shadow_enabled = quality >= 1
        world.sun_light.directional_shadow_max_distance = 42.0 if quality == 0 else (65.0 if quality == 1 else (88.0 if quality == 2 else 115.0))
    _save_control_settings()

func _on_volume_changed(value: float) -> void:
    SoundManager.set_master_volume(value)
    _save_control_settings()

func _on_effects_volume_changed(value: float) -> void:
    SoundManager.set_bus_volume("SFX", value)
    _save_control_settings()

func _on_ambience_volume_changed(value: float) -> void:
    SoundManager.set_bus_volume("Ambience", value)
    _save_control_settings()

func _on_gyro_changed(_value: Variant = false) -> void:
    if is_instance_valid(player) and player.has_method("configure_gyro"):
        player.configure_gyro(gyro_toggle.button_pressed, gyro_sensitivity_slider.value)
    _save_control_settings()

func _toggle_hud_edit() -> void:
    hud_edit_mode = true
    settings_panel.hide()
    if is_instance_valid(edit_done_button):
        edit_done_button.show()
    toast("Перетаскивайте кнопки и нажмите ГОТОВО")

func _finish_hud_edit() -> void:
    hud_edit_mode = false
    if is_instance_valid(edit_done_button):
        edit_done_button.hide()
    _save_hud_layout()
    toast("Раскладка сохранена")

func _reset_hud_layout() -> void:
    var config := ConfigFile.new()
    config.load("user://control_settings.cfg")
    config.erase_section("hud")
    config.save("user://control_settings.cfg")
    toast("Стандартная раскладка будет восстановлена после перезапуска")

func _reset_all_settings() -> void:
    Engine.max_fps = 60
    SoundManager.set_master_volume(0.8)
    effects_volume_slider.value = 0.9
    ambience_volume_slider.value = 0.65
    SoundManager.set_bus_volume("SFX", 0.9)
    SoundManager.set_bus_volume("Ambience", 0.65)
    normal_sensitivity_slider.value = 0.004
    aim_sensitivity_slider.value = 0.0024
    invert_y_toggle.button_pressed = false
    gyro_toggle.button_pressed = false
    gyro_sensitivity_slider.value = 1.0
    fps_option.select(2)
    quality_option.select(2)
    _apply_control_settings()
    _on_gyro_changed()
    _save_control_settings()
    _reset_hud_layout()

func _select_option_by_id(option: OptionButton, value: int) -> void:
    for i in range(option.item_count):
        if option.get_item_id(i) == value:
            option.select(i)
            return

func _load_hud_layout() -> void:
    var config := ConfigFile.new()
    if config.load("user://control_settings.cfg") != OK:
        return
    for action in _buttons.keys():
        var button: Button = _buttons[action]
        var stored: Vector2 = config.get_value("hud", str(action), Vector2(button.offset_left, button.offset_top))
        button.offset_left = stored.x
        button.offset_top = stored.y
        var button_width: float = button.custom_minimum_size.x
        var button_height: float = button.custom_minimum_size.y
        button.offset_right = stored.x + button_width
        button.offset_bottom = stored.y + button_height

func _save_hud_layout() -> void:
    var config := ConfigFile.new()
    config.load("user://control_settings.cfg")
    for action in _buttons.keys():
        var button: Button = _buttons[action]
        config.set_value("hud", str(action), Vector2(button.offset_left, button.offset_top))
    config.save("user://control_settings.cfg")

func _toggle_settings() -> void:
    settings_panel.visible = not settings_panel.visible
    if settings_panel.visible:
        utility_panel.hide()
        craft_panel.hide()
        network_panel.hide()
        inventory_panel.hide()
        utility_open = false

func _close_settings() -> void:
    _save_control_settings()
    settings_panel.hide()

func _on_look_settings_changed(_value: float) -> void:
    _refresh_sensitivity_labels()
    _apply_control_settings()

func _on_invert_y_changed(_enabled: bool) -> void:
    _apply_control_settings()

func _refresh_sensitivity_labels() -> void:
    if is_instance_valid(normal_sensitivity_value):
        normal_sensitivity_value.text = "%.1f" % (normal_sensitivity_slider.value * 1000.0)
    if is_instance_valid(aim_sensitivity_value):
        aim_sensitivity_value.text = "%.1f" % (aim_sensitivity_slider.value * 1000.0)

func _apply_control_settings() -> void:
    if is_instance_valid(player) and player.has_method("configure_look"):
        player.configure_look(normal_sensitivity_slider.value, aim_sensitivity_slider.value, invert_y_toggle.button_pressed)

func _load_control_settings() -> void:
    var config := ConfigFile.new()
    if config.load("user://control_settings.cfg") != OK:
        return
    _pending_normal_sensitivity = float(config.get_value("look", "normal", 0.004))
    _pending_aim_sensitivity = float(config.get_value("look", "aim", 0.0024))
    _pending_invert_y = bool(config.get_value("look", "invert_y", false))
    _pending_fps = int(config.get_value("graphics", "fps", 60))
    _pending_quality = int(config.get_value("graphics", "quality", 2))
    _pending_volume = float(config.get_value("audio", "master", 0.8))
    _pending_effects = float(config.get_value("audio", "effects", 0.9))
    _pending_ambience = float(config.get_value("audio", "ambience", 0.65))
    _pending_gyro = bool(config.get_value("gyro", "enabled", false))
    _pending_gyro_sensitivity = float(config.get_value("gyro", "sensitivity", 1.0))

func _save_control_settings() -> void:
    var config := ConfigFile.new()
    config.set_value("look", "normal", normal_sensitivity_slider.value)
    config.set_value("look", "aim", aim_sensitivity_slider.value)
    config.set_value("look", "invert_y", invert_y_toggle.button_pressed)
    config.set_value("graphics", "fps", fps_option.get_item_id(fps_option.selected))
    config.set_value("graphics", "quality", quality_option.get_item_id(quality_option.selected))
    config.set_value("audio", "master", master_volume_slider.value)
    config.set_value("audio", "effects", effects_volume_slider.value)
    config.set_value("audio", "ambience", ambience_volume_slider.value)
    config.set_value("gyro", "enabled", gyro_toggle.button_pressed)
    config.set_value("gyro", "sensitivity", gyro_sensitivity_slider.value)
    config.save("user://control_settings.cfg")

func _toggle_aim() -> void:
    aim_pressed = not aim_pressed
    if is_instance_valid(player) and player.has_method("set_aiming"):
        player.set_aiming(aim_pressed)
    _refresh_aim_button()

func reset_aim() -> void:
    aim_pressed = false
    _refresh_aim_button()

func _refresh_aim_button() -> void:
    var b: Button = _buttons.get("aim")
    if is_instance_valid(b):
        b.text = "ОБЗОР" if aim_pressed else "ПРИЦЕЛ"

func _toggle_crouch(button: Button) -> void:
    crouch_pressed = not crouch_pressed
    button.text = "ВСТАТЬ" if crouch_pressed else "ПРИСЕСТЬ"

func _toggle_utility() -> void:
    utility_open = not utility_open
    utility_panel.visible = utility_open
    if utility_open:
        settings_panel.hide()
        craft_panel.hide()
        network_panel.hide()
        inventory_panel.hide()

func _toggle_craft() -> void:
    utility_panel.hide()
    settings_panel.hide()
    craft_panel.show()
    inventory_panel.hide()
    network_panel.hide()

func _panel_button(parent: VBoxContainer, caption: String, callback: Callable) -> void:
    var b := Button.new()
    b.text = caption
    b.custom_minimum_size.y = 38
    b.pressed.connect(callback)
    parent.add_child(b)

func _input(event: InputEvent) -> void:
    if hud_edit_mode:
        if event is InputEventScreenTouch and event.pressed:
            for action in _buttons.keys():
                var candidate: Button = _buttons[action]
                if candidate.get_global_rect().has_point(event.position):
                    dragged_button = candidate
                    drag_offset = event.position - candidate.global_position
                    return
        elif event is InputEventScreenDrag and is_instance_valid(dragged_button):
            var new_pos: Vector2 = event.position - drag_offset
            dragged_button.position = Vector2(clampf(new_pos.x, 0.0, size.x - dragged_button.size.x), clampf(new_pos.y, 0.0, size.y - dragged_button.size.y))
            return
        elif event is InputEventScreenTouch and not event.pressed and is_instance_valid(dragged_button):
            dragged_button = null
            return
        return
    if event is InputEventScreenTouch:
        if event.pressed:
            if event.position.x < size.x * 0.42 and event.position.y > size.y * 0.48 and not _is_action_zone(event.position):
                joystick_touch = event.index
                joystick_origin = Vector2(112, size.y - 126)
                joystick_vector = _joystick_from_position(event.position)
                queue_redraw()
            elif event.position.x > size.x * 0.43 and not _is_action_zone(event.position):
                look_touch = event.index
                last_look = event.position
        else:
            if event.index == joystick_touch:
                joystick_touch = -1
                joystick_vector = Vector2.ZERO
                queue_redraw()
            if event.index == look_touch:
                look_touch = -1
    elif event is InputEventScreenDrag:
        if event.index == joystick_touch:
            joystick_vector = _joystick_from_position(event.position)
            queue_redraw()
        elif event.index == look_touch:
            player.look_drag(event.screen_relative)
    elif event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
        player.look_drag(event.relative)

func _joystick_from_position(point: Vector2) -> Vector2:
    var offset: Vector2 = point - joystick_origin
    var raw: Vector2 = (offset / 58.0).limit_length()
    var magnitude: float = raw.length()
    if magnitude <= 0.12:
        return Vector2.ZERO
    var adjusted: float = clampf((magnitude - 0.12) / 0.88, 0.0, 1.0)
    return raw.normalized() * adjusted

func set_camera_mode(first_person: bool) -> void:
    var camera_button: Button = _buttons.get("camera")
    if is_instance_valid(camera_button):
        camera_button.text = "1-Е ЛИЦО" if first_person else "3-Е ЛИЦО"

func set_developer_flight(enabled: bool) -> void:
    developer_flight_active = enabled
    var toggle_button: Button = _buttons.get("dev_flight")
    var up_button: Button = _buttons.get("flight_up")
    var down_button: Button = _buttons.get("flight_down")
    if is_instance_valid(toggle_button):
        toggle_button.text = "ВЫХОД DEV" if enabled else "ПОЛЁТ DEV"
    if is_instance_valid(up_button):
        up_button.visible = enabled
    if is_instance_valid(down_button):
        down_button.visible = enabled
    flight_up_pressed = false
    flight_down_pressed = false
    if is_instance_valid(toast_label):
        toast_label.text = "РЕЖИМ РАЗРАБОТЧИКА: СВОБОДНЫЙ ПОЛЁТ" if enabled else "ОБЫЧНЫЙ РЕЖИМ"

func _is_action_zone(point: Vector2) -> bool:
    # Do not let the global touch recognizer steal touches intended for HUD buttons or menus.
    for action in ["dev_flight", "flight_up", "flight_down"]:
        var control: Button = _buttons.get(action)
        if is_instance_valid(control) and control.visible and control.get_global_rect().has_point(point):
            return true
    if (is_instance_valid(settings_panel) and settings_panel.visible and settings_panel.get_global_rect().has_point(point)) or (is_instance_valid(utility_panel) and utility_panel.visible and utility_panel.get_global_rect().has_point(point)) or (is_instance_valid(craft_panel) and craft_panel.visible and craft_panel.get_global_rect().has_point(point)) or (is_instance_valid(network_panel) and network_panel.visible and network_panel.get_global_rect().has_point(point)) or (is_instance_valid(inventory_panel) and inventory_panel.visible and inventory_panel.get_global_rect().has_point(point)):
        return true
    var right_cluster := point.x > size.x - 520.0 and point.y > size.y - 330.0
    var top_controls := point.x > size.x - 470.0 and point.y < 116.0
    var sprint_control := point.x > 174.0 and point.x < 286.0 and point.y > size.y - 112.0
    return right_cluster or top_controls or sprint_control

func _process(delta: float) -> void:
    # Measure real frame pacing; the 30/45/60/90/120 setting is only a cap.
    _fps_sample_time += delta
    _fps_sample_frames += 1
    if _fps_sample_time >= 0.4:
        var measured_fps := float(_fps_sample_frames) / maxf(_fps_sample_time, 0.001)
        var frame_ms := _fps_sample_time * 1000.0 / float(maxi(_fps_sample_frames, 1))
        if is_instance_valid(fps_label):
            fps_label.text = "FPS: %.1f  |  %.1f ms" % [measured_fps, frame_ms]
            var fps_color := Color(0.45, 0.95, 0.58) if measured_fps >= 50.0 else (Color(1.0, 0.78, 0.28) if measured_fps >= 30.0 else Color(1.0, 0.32, 0.28))
            fps_label.add_theme_color_override("font_color", fps_color)
        _fps_sample_time = 0.0
        _fps_sample_frames = 0
    _minimap_refresh_clock += delta
    if _minimap_refresh_clock >= 0.12:
        _minimap_refresh_clock = 0.0
        queue_redraw()

func _draw_minimap() -> void:
    if not is_instance_valid(world) or not is_instance_valid(player):
        return
    var radius := 64.0
    var center := Vector2(size.x - radius - 18.0, 205.0)
    var world_radius := 250.0
    var map_scale := radius / world_radius
    draw_circle(center + Vector2(0, 3), radius + 3.0, Color(0.0, 0.0, 0.0, 0.48))
    draw_circle(center, radius, Color(0.10, 0.17, 0.13, 0.94))
    draw_arc(center, radius, 0.0, TAU, 64, Color(0.78, 0.84, 0.70, 0.92), 2.0)
    for ring in range(1, 4):
        draw_arc(center, radius * float(ring) / 4.0, 0.0, TAU, 48, Color(0.72, 0.80, 0.68, 0.20), 1.0)
    draw_line(center + Vector2(-radius, 0), center + Vector2(radius, 0), Color(0.72, 0.80, 0.68, 0.16), 1.0)
    draw_line(center + Vector2(0, -radius), center + Vector2(0, radius), Color(0.72, 0.80, 0.68, 0.16), 1.0)

    var player_position := Vector2(player.global_position.x, player.global_position.z)
    # The eight fixed landmarks use the same deterministic coordinates as the island generator.
    for i in range(8):
        var angle := TAU * float(i) / 8.0 + 0.22
        var landmark_radius := 135.0 + float((i * 73) % 195)
        var px := 260.0 if i == 7 else cos(angle) * landmark_radius
        var pz := 130.0 if i == 7 else sin(angle) * landmark_radius
        var relative := Vector2(px, pz) - player_position
        var map_offset := Vector2(relative.x, -relative.y) * map_scale
        if map_offset.length() <= radius - 7.0:
            draw_circle(center + map_offset, 3.5, Color(0.96, 0.70, 0.30, 0.96))

    # Player remains centered; the arrow shows facing direction while the map stays north-up.
    var heading := Vector2(sin(player.rotation.y), -cos(player.rotation.y))
    var tip := center + heading * 13.0
    var left := center + heading.rotated(2.45) * 9.0
    var right := center + heading.rotated(-2.45) * 9.0
    draw_colored_polygon(PackedVector2Array([tip, left, right]), Color(0.34, 1.0, 0.72))
    draw_circle(center, 4.0, Color(0.95, 1.0, 0.90))
    draw_string(ThemeDB.fallback_font, center + Vector2(-4, -radius + 14), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.92, 0.96, 0.84))
    draw_string(ThemeDB.fallback_font, center + Vector2(-23, radius + 15), "МИНИ-КАРТА", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.92, 0.96, 0.84))

func _draw() -> void:
    _draw_minimap()
    var base_center := Vector2(112.0, size.y - 126.0)
    draw_circle(base_center, 65.0, Color(0.015, 0.025, 0.03, 0.28))
    draw_arc(base_center, 65.0, 0.0, TAU, 48, Color(0.78, 0.84, 0.78, 0.48), 2.0)
    var knob_center: Vector2 = base_center + joystick_vector * 48.0
    draw_circle(knob_center, 27.0, Color(0.80, 0.86, 0.78, 0.24))
    draw_arc(knob_center, 27.0, 0.0, TAU, 32, Color(0.95, 0.97, 0.91, 0.62), 2.0)
    var center := size * 0.5
    draw_line(center + Vector2(-7, 0), center + Vector2(-2, 0), Color(1, 1, 1, 0.68), 2)
    draw_line(center + Vector2(2, 0), center + Vector2(7, 0), Color(1, 1, 1, 0.68), 2)
    draw_line(center + Vector2(0, -7), center + Vector2(0, -2), Color(1, 1, 1, 0.68), 2)
    draw_line(center + Vector2(0, 2), center + Vector2(0, 7), Color(1, 1, 1, 0.68), 2)

func set_stats(h: float, hu: float, th: float, res: Dictionary, day: int, ammo: int = 0, capacity: int = 30, weapon: String = "rifle", reserve: int = 0, stamina: float = 100.0) -> void:
    if not is_instance_valid(health_bar):
        return
    health_bar.value = h
    hunger_bar.value = hu
    thirst_bar.value = th
    stamina_bar.value = stamina
    stats_label.text = "ДЕНЬ %d | ДЕР %d КАМ %d ЯГ %d ВОД %d АПТ %d" % [day, int(res.get("wood", 0)), int(res.get("stone", 0)), int(res.get("berries", 0)), int(res.get("water", 0)), int(res.get("medkit", 0))]
    if not environment_status_text.is_empty():
        stats_label.text += "\n" + environment_status_text
    ammo_label.text = "%s  %02d/%02d  ·  %d" % [weapon.to_upper(), ammo, capacity, reserve]
    var inventory_items: Dictionary = world.inventory_system.get("items") if is_instance_valid(world.inventory_system) else res
    for item in inventory_cells.keys():
        var cell: Button = inventory_cells[item]
        if is_instance_valid(cell):
            cell.text = "%s\n%d" % [str(cell.get_meta("display_name", str(item))), int(inventory_items.get(item, res.get(item, 0)))]

func set_environment_status(season_id: String, biome_id: String, survival: Dictionary, inventory_weight: float = 0.0, player_level: int = 1) -> void:
    var season_names := {"spring":"Весна", "summer":"Лето", "autumn":"Осень", "winter":"Зима"}
    var condition_names := {"normal":"норма", "hypothermia":"переохлаждение", "overheating":"перегрев", "dehydration":"обезвоживание", "starvation":"голод"}
    var biome_names := {"coast":"Побережье", "forest":"Лес", "meadow":"Луга", "highlands":"Нагорье", "swamp":"Болото", "industrial":"Промзона"}
    environment_status_text = "%s · %s · %.1f°C · %s · ур.%d · %.1f/55 кг" % [str(season_names.get(season_id, season_id)), str(biome_names.get(biome_id, biome_id)), float(survival.get("temperature", 37.0)), str(condition_names.get(str(survival.get("condition", "normal")), survival.get("condition", "normal"))), player_level, inventory_weight]
    if is_instance_valid(stats_label):
        var base := stats_label.text.split("\n")[0]
        stats_label.text = base + "\n" + environment_status_text

func set_network_status(message: String) -> void:
    if is_instance_valid(network_status_label):
        network_status_label.text = message

func toast(message: String) -> void:
    toast_label.text = message
    toast_label.modulate.a = 1.0
    var tween := create_tween()
    tween.tween_interval(1.6)
    tween.tween_property(toast_label, "modulate:a", 0.0, 0.4)

func show_game_over(seconds: int) -> void:
    game_over_panel.show()
    var heading := game_over_panel.get_child(0).get_child(0) as Label
    heading.text = "ВЫ ПОГИБЛИ\nВремя: %d мин." % int(seconds / 60)
