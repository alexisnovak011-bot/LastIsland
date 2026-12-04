extends Node
class_name MobilePerformanceManager

signal quality_changed(tier: int)

var target_fps := 45
var frame_sample := 0.0
var sample_time := 0.0
var frame_count := 0
var low_fps_samples := 0
var high_fps_samples := 0
var quality_tier := 1

func _ready() -> void:
    Engine.max_fps = target_fps

func _process(delta: float) -> void:
    frame_sample += 1.0 / maxf(delta, 0.0001)
    frame_count += 1
    sample_time += delta
    if sample_time >= 4.0:
        var fps := frame_sample / float(maxi(1, frame_count))
        # Conservative tier telemetry only; renderer settings are not changed mid-frame.
        if fps < 27.0:
            low_fps_samples += 1
            high_fps_samples = 0
        elif fps > 40.0:
            high_fps_samples += 1
            low_fps_samples = 0
        else:
            low_fps_samples = 0
            high_fps_samples = 0
        if low_fps_samples >= 3:
            quality_tier = maxi(0, quality_tier - 1)
            low_fps_samples = 0
            _apply_fps_cap()
            quality_changed.emit(quality_tier)
            print("[MobilePerformance] FPS pressure; quality tier: ", quality_tier)
        if high_fps_samples >= 5:
            quality_tier = mini(2, quality_tier + 1)
            high_fps_samples = 0
            _apply_fps_cap()
            quality_changed.emit(quality_tier)
            print("[MobilePerformance] Performance headroom; quality tier: ", quality_tier)
        frame_sample = 0.0
        frame_count = 0
        sample_time = 0.0

func _apply_fps_cap() -> void:
    # Lower caps reduce heat and power draw on sustained low-performance devices.
    Engine.max_fps = 30 if quality_tier == 0 else (45 if quality_tier == 1 else 60)
