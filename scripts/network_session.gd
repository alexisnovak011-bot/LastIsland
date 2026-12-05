extends Node

const RemotePlayerScript = preload("res://scripts/remote_player.gd")

var world: Node3D
var local_player: CharacterBody3D
var remote_players: Dictionary = {}
var status: String = "Одиночная игра"
var send_clock: float = 0.0
var send_interval: float = 0.08
var max_clients: int = 8
var listen_port: int = 2456
var _last_remote_positions: Dictionary = {}
var _last_remote_state_ms: Dictionary = {}

func setup(world_node: Node3D, player_node: CharacterBody3D) -> void:
    world = world_node
    local_player = player_node
    multiplayer.peer_connected.connect(_on_peer_connected)
    multiplayer.peer_disconnected.connect(_on_peer_disconnected)
    multiplayer.connected_to_server.connect(_on_connected_to_server)
    multiplayer.connection_failed.connect(_on_connection_failed)
    multiplayer.server_disconnected.connect(_on_server_disconnected)

func host_game(port: int = 2456) -> Error:
    var peer := ENetMultiplayerPeer.new()
    var result: Error = peer.create_server(port, max_clients)
    if result != OK:
        _set_status("Не удалось создать сервер: " + str(result))
        return result
    multiplayer.multiplayer_peer = peer
    listen_port = port
    _set_status("Сервер запущен · порт " + str(port))
    return OK

func join_game(address: String, port: int = 2456) -> Error:
    var clean_address := address.strip_edges()
    if clean_address.is_empty():
        _set_status("Укажите IP-адрес сервера")
        return ERR_INVALID_PARAMETER
    var peer := ENetMultiplayerPeer.new()
    var result: Error = peer.create_client(clean_address, port)
    if result != OK:
        _set_status("Не удалось подключиться: " + str(result))
        return result
    multiplayer.multiplayer_peer = peer
    _set_status("Подключение к " + clean_address + "...")
    return OK

func leave_game() -> void:
    multiplayer.multiplayer_peer = null
    for peer_id in remote_players.keys():
        _remove_remote_player(int(peer_id))
    _last_remote_positions.clear()
    _last_remote_state_ms.clear()
    _set_status("Одиночная игра")

func _process(delta: float) -> void:
    if multiplayer.multiplayer_peer == null:
        return
    send_clock += delta
    if send_clock < send_interval or not is_instance_valid(local_player):
        return
    send_clock = 0.0
    var pos: Vector3 = local_player.global_position
    var yaw: float = local_player.rotation.y
    if multiplayer.is_server():
        rpc("receive_player_state", 1, pos, yaw)
    else:
        rpc_id(1, "submit_player_state", pos, yaw)

func _on_peer_connected(peer_id: int) -> void:
    if not multiplayer.is_server():
        return
    _spawn_remote_player(peer_id)
    rpc("spawn_remote_player", peer_id)
    var existing: Array[int] = [1]
    for id in remote_players.keys():
        existing.append(int(id))
    rpc_id(peer_id, "receive_roster", existing)

func _on_peer_disconnected(peer_id: int) -> void:
    _remove_remote_player(peer_id)
    _last_remote_positions.erase(peer_id)
    _last_remote_state_ms.erase(peer_id)
    if multiplayer.is_server():
        rpc("remove_remote_player", peer_id)

func _on_connected_to_server() -> void:
    _set_status("Подключено к серверу")
    rpc_id(1, "request_roster")

func _on_connection_failed() -> void:
    _set_status("Не удалось подключиться к серверу")
    leave_game()

func _on_server_disconnected() -> void:
    _set_status("Соединение с сервером потеряно")
    leave_game()

func _set_status(message: String) -> void:
    status = message
    if is_instance_valid(world) and is_instance_valid(world.hud):
        world.hud.set_network_status(message)

@rpc("any_peer", "call_remote", "reliable")
func request_roster() -> void:
    if not multiplayer.is_server():
        return
    var sender: int = multiplayer.get_remote_sender_id()
    var ids: Array[int] = [1]
    for id in remote_players.keys():
        ids.append(int(id))
    rpc_id(sender, "receive_roster", ids)

@rpc("authority", "call_remote", "reliable")
func receive_roster(peer_ids: Array) -> void:
    for value in peer_ids:
        var peer_id: int = int(value)
        if peer_id != multiplayer.get_unique_id():
            _spawn_remote_player(peer_id)

@rpc("authority", "call_remote", "reliable")
func spawn_remote_player(peer_id: int) -> void:
    if peer_id == multiplayer.get_unique_id():
        return
    _spawn_remote_player(peer_id)

@rpc("authority", "call_remote", "reliable")
func remove_remote_player(peer_id: int) -> void:
    _remove_remote_player(peer_id)

@rpc("any_peer", "call_remote", "unreliable")
func submit_player_state(pos: Vector3, yaw: float) -> void:
    if not multiplayer.is_server():
        return
    var sender: int = multiplayer.get_remote_sender_id()
    # Only peers accepted by ENet's connection handshake may submit movement.
    # Do not let an arbitrary RPC create a remote avatar or claim another ID.
    if sender <= 0 or not multiplayer.get_peers().has(sender):
        return
    if not remote_players.has(sender) or not _validate_remote_state(sender, pos, yaw):
        return
    var remote: Node3D = remote_players[sender]
    var safe_yaw: float = wrapf(yaw, -PI, PI)
    if is_instance_valid(remote):
        remote.call("apply_state", pos, safe_yaw)
    rpc("receive_player_state", sender, pos, safe_yaw)

func _validate_remote_state(peer_id: int, pos: Vector3, yaw: float) -> bool:
    # Reject NaN/Inf and positions outside the playable island envelope.
    if not is_finite(pos.x) or not is_finite(pos.y) or not is_finite(pos.z) or not is_finite(yaw):
        return false
    if absf(pos.x) > 500.0 or absf(pos.z) > 500.0 or pos.y < -12.0 or pos.y > 120.0:
        return false
    if absf(yaw) > 1000.0:
        return false

    var now_ms: int = Time.get_ticks_msec()
    if _last_remote_positions.has(peer_id):
        var previous_position: Vector3 = _last_remote_positions[peer_id]
        var previous_ms: int = int(_last_remote_state_ms.get(peer_id, now_ms))
        var raw_elapsed: float = float(now_ms - previous_ms) / 1000.0
        if raw_elapsed < 0.025:
            return false
        var elapsed: float = clampf(raw_elapsed, 0.08, 0.75)
        # 8 m/s sprint allowance plus latency/dropout tolerance.
        var maximum_distance: float = 1.25 + 8.0 * elapsed
        if previous_position.distance_to(pos) > maximum_distance:
            return false

    _last_remote_positions[peer_id] = pos
    _last_remote_state_ms[peer_id] = now_ms
    return true

@rpc("authority", "call_remote", "unreliable")
func receive_player_state(peer_id: int, pos: Vector3, yaw: float) -> void:
    if peer_id == multiplayer.get_unique_id():
        return
    if not remote_players.has(peer_id):
        _spawn_remote_player(peer_id)
    var remote: Node3D = remote_players.get(peer_id)
    if is_instance_valid(remote):
        remote.call("apply_state", pos, yaw)

func _spawn_remote_player(peer_id: int) -> void:
    if remote_players.has(peer_id):
        return
    var remote := Node3D.new()
    remote.name = "RemotePlayer_%d" % peer_id
    remote.set_script(RemotePlayerScript)
    remote.set_meta("peer_id", peer_id)
    add_child(remote)
    remote_players[peer_id] = remote

func _remove_remote_player(peer_id: int) -> void:
    if not remote_players.has(peer_id):
        return
    var remote: Node = remote_players[peer_id]
    remote_players.erase(peer_id)
    if is_instance_valid(remote):
        remote.queue_free()
