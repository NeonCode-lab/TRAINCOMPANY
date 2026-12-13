class_name Track
extends Node3D
## Jalur rel berbasis Curve3D. Rel, bantalan, dan balast dibangun ulang saat titik berubah.

const GAUGE := 1.435             # lebar rel standar (m)
const SLEEPER_SPACING := 0.6     # jarak antar bantalan (m)
const RAIL_STEP := 1.0           # panjang satu segmen rel (m)
const MIN_POINT_DISTANCE := 4.0  # jarak minimum antar titik (m)
const RAIL_Y := 0.285            # tinggi pusat rel dari tanah (m)

var curve := Curve3D.new()

var _rails := MultiMeshInstance3D.new()
var _sleepers := MultiMeshInstance3D.new()
var _ballast := MultiMeshInstance3D.new()


func _ready() -> void:
	curve.bake_interval = 0.5
	_rails.multimesh = _new_multimesh(Vector3(0.07, 0.17, 1.0))
	_rails.material_override = _material(Color(0.6, 0.6, 0.63), 0.9, 0.3)
	_sleepers.multimesh = _new_multimesh(Vector3(2.6, 0.2, 0.25))
	_sleepers.material_override = _material(Color(0.25, 0.17, 0.1), 0.0, 0.9)
	_ballast.multimesh = _new_multimesh(Vector3(3.4, 0.14, 1.0))
	_ballast.material_override = _material(Color(0.35, 0.34, 0.33), 0.0, 1.0)
	add_child(_ballast)
	add_child(_sleepers)
	add_child(_rails)


func length() -> float:
	return curve.get_baked_length()


func add_track_point(pos: Vector3) -> bool:
	pos.y = 0.0
	var n := curve.point_count
	if n > 0 and curve.get_point_position(n - 1).distance_to(pos) < MIN_POINT_DISTANCE:
		return false
	curve.add_point(pos)
	_smooth()
	rebuild()
	return true


func undo_last() -> void:
	if curve.point_count > 0:
		curve.remove_point(curve.point_count - 1)
		_smooth()
		rebuild()


func clear_track() -> void:
	curve.clear_points()
	rebuild()


## Titik pada jarak t (meter) sepanjang rel.
func point_at(t: float) -> Vector3:
	return curve.sample_baked(clampf(t, 0.0, length()))


## Orientasi (z = arah rel, y = atas) pada jarak t.
func frame_at(t: float) -> Basis:
	var total := length()
	var a := curve.sample_baked(clampf(t - 0.25, 0.0, total))
	var b := curve.sample_baked(clampf(t + 0.25, 0.0, total))
	var z := (b - a).normalized()
	var x := Vector3.UP.cross(z).normalized()
	var y := z.cross(x)
	return Basis(x, y, z)


func rebuild() -> void:
	var total := length()
	var rail_count := int(total / RAIL_STEP)
	var sleeper_count := int(total / SLEEPER_SPACING)
	_rails.multimesh.instance_count = rail_count * 2
	_ballast.multimesh.instance_count = rail_count
	_sleepers.multimesh.instance_count = sleeper_count

	for i in rail_count:
		var t := (i + 0.5) * RAIL_STEP
		var b := frame_at(t)
		var scaled := Basis(b.x, b.y, b.z * RAIL_STEP * 1.05)
		var p := point_at(t)
		_ballast.multimesh.set_instance_transform(i, Transform3D(scaled, p + b.y * 0.07))
		for s in 2:
			var side := -1.0 if s == 0 else 1.0
			var pos := p + b.y * RAIL_Y + b.x * side * GAUGE * 0.5
			_rails.multimesh.set_instance_transform(i * 2 + s, Transform3D(scaled, pos))

	for i in sleeper_count:
		var t := (i + 0.5) * SLEEPER_SPACING
		var b := frame_at(t)
		_sleepers.multimesh.set_instance_transform(i, Transform3D(b, point_at(t) + b.y * 0.1))


# Handle Catmull-Rom supaya kurva halus melewati semua titik.
func _smooth() -> void:
	var n := curve.point_count
	for i in n:
		var prev := curve.get_point_position(maxi(i - 1, 0))
		var next := curve.get_point_position(mini(i + 1, n - 1))
		var tangent := (next - prev) / 6.0
		curve.set_point_in(i, -tangent)
		curve.set_point_out(i, tangent)


func _new_multimesh(size: Vector3) -> MultiMesh:
	var box := BoxMesh.new()
	box.size = size
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = box
	return mm


func _material(color: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metallic
	m.roughness = roughness
	return m
