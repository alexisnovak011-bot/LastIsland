extends Node
class_name GameSoundManager

var players: Array[AudioStreamPlayer] = []
var next_player: int = 0
var sound_paths: Dictionary = {
    "rifle": "res://assets/audio/sfx_rifle.wav",
    "pistol": "res://assets/audio/sfx_pistol.wav",
    "shotgun": "res://assets/audio/sfx_shotgun.wav",
    "reload": "res://assets/audio/sfx_reload.wav",
    "impact": "res://assets/audio/sfx_impact.wav",
    "pickup": "res://assets/audio/sfx_pickup.wav",
    "ui": "res://assets/audio/sfx_ui.wav",
    "build": "res://assets/audio/sfx_build.wav"
}

func _ready() -> void:
    _ensure_bus("SFX")
    _ensure_bus("Ambience")
    # Reduce natural ambience and weather loops to half their original level.
    set_bus_volume("Ambience", 0.5)
    _ensure_bus("Music")
    for i in range(10):
        var player := AudioStreamPlayer.new()
        player.name = "SFXPlayer%d" % i
        player.bus = "SFX"
        add_child(player)
        players.append(player)

func play_sfx(kind: String, volume_db: float = 0.0, pitch: float = 1.0) -> void:
    if players.is_empty():
        return
    var path: String = str(sound_paths.get(kind, ""))
    if path.is_empty():
        return
    var stream := load(path) as AudioStream
    if stream == null:
        return
    var player: AudioStreamPlayer = players[next_player]
    next_player = (next_player + 1) % players.size()
    player.stop()
    player.stream = stream
    player.volume_db = volume_db
    player.pitch_scale = pitch
    player.play()

func _ensure_bus(bus_name: String) -> void:
    if AudioServer.get_bus_index(bus_name) >= 0:
        return
    var index := AudioServer.bus_count
    AudioServer.add_bus(index)
    AudioServer.set_bus_name(index, bus_name)
    AudioServer.set_bus_send(index, "Master")

func set_bus_volume(bus_name: String, linear_value: float) -> void:
    var bus_index := AudioServer.get_bus_index(bus_name)
    if bus_index >= 0:
        AudioServer.set_bus_volume_db(bus_index, linear_to_db(maxf(0.001, linear_value)))

func set_master_volume(linear_value: float) -> void:
    set_bus_volume("Master", linear_value)
