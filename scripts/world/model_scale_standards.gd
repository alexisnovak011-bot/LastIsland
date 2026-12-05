extends RefCounted
class_name ModelScaleStandards

# Project-wide convention: 1 Godot unit = 1 metre.
static func measure_bounds(root: Node3D) -> AABB:
    return _collect_bounds(root, root)

static func _collect_bounds(root: Node3D, node: Node) -> AABB:
    var combined := AABB()
    var has_bounds := false
    if node is GeometryInstance3D:
        var geometry := node as GeometryInstance3D
        var local_bounds: AABB = root.global_transform.affine_inverse() * geometry.global_transform * geometry.get_aabb()
        if local_bounds.size.length() > 0.001:
            combined = local_bounds
            has_bounds = true
    for child in node.get_children():
        if child is Node3D:
            var child_bounds := _collect_bounds(root, child)
            if child_bounds.size.length() > 0.001:
                if has_bounds:
                    combined = combined.merge(child_bounds)
                else:
                    combined = child_bounds
                    has_bounds = true
    return combined if has_bounds else AABB(Vector3.ZERO, Vector3.ZERO)

static func fit_height(root: Node3D, target_height: float) -> float:
    var bounds := measure_bounds(root)
    if bounds.size.y <= 0.001 or target_height <= 0.0:
        return 1.0
    var factor := target_height / bounds.size.y
    root.scale *= Vector3.ONE * factor
    root.position -= bounds.position * factor
    return factor

static func fit_dimensions(root: Node3D, target_size: Vector3) -> Vector3:
    var bounds := measure_bounds(root)
    if bounds.size.x <= 0.001 or bounds.size.y <= 0.001 or bounds.size.z <= 0.001:
        return Vector3.ONE
    var factor := Vector3(target_size.x / bounds.size.x, target_size.y / bounds.size.y, target_size.z / bounds.size.z)
    root.scale *= factor
    root.position -= Vector3(bounds.position.x * factor.x, bounds.position.y * factor.y, bounds.position.z * factor.z)
    return factor

# Fits an asset inside a maximum bounding box without stretching its proportions.
# Returns the final measured dimensions after applying one uniform scale factor.
static func fit_within_dimensions(root: Node3D, target_size: Vector3) -> Vector3:
    var bounds := measure_bounds(root)
    if bounds.size.x <= 0.001 or bounds.size.y <= 0.001 or bounds.size.z <= 0.001:
        return Vector3.ZERO
    if target_size.x <= 0.0 or target_size.y <= 0.0 or target_size.z <= 0.0:
        return bounds.size
    var factor := minf(target_size.x / bounds.size.x, minf(target_size.y / bounds.size.y, target_size.z / bounds.size.z))
    root.scale *= Vector3.ONE * factor
    root.position -= bounds.position * factor
    return bounds.size * factor

static func fit_longest_dimension(root: Node3D, target_length: float) -> float:
    var bounds := measure_bounds(root)
    var longest := maxf(bounds.size.x, maxf(bounds.size.y, bounds.size.z))
    if longest <= 0.001 or target_length <= 0.0:
        return 1.0
    var factor := target_length / longest
    root.scale *= Vector3.ONE * factor
    root.position -= bounds.position * factor
    return factor
