class_name TrackEdge
extends Node3D
## Satu ruas rel antara dua TrackNode (kurva Bezier) beserta rel, bantalan, dan balast.

const GAUGE := 1.435
const SLEEPER_SPACING := 0.6
const RAIL_STEP := 1.0
const RAIL_Y := 0.285

static var _mats := {}

var a: TrackNode
var b: TrackNode
var out_a := Vector3.ZERO  # arah horizontal menjauhi node a sepanjang rel
var out_b := Vector3.ZERO  # arah horizontal menjauhi node b sepanjang rel
var curve := Curve3D.new()
var length := 0.0


func setup(na: TrackNode, nb: TrackNode, oa: Vector3, ob: Vector3) -> void:
	a = na
	b = nb
	out_a = oa
	out_b = ob
	var chord := Vector2(nb.pos.x - na.pos.x, nb.pos.z - na.pos.z).length()
	var h := chord / 3.0
	var dy := nb.pos.y - na.pos.y
	curve.bake_interval = 0.5
	curve.add_point(na.pos, Vector3.ZERO, Vector3(oa.x * h, dy / 3.0, oa.z * h))
	curve.add_point(nb.pos, Vector3(ob.x * h, -dy / 3.0, ob.z * h), Vector3.ZERO)
	length = curve.get_baked_length()
	build_meshes()


func other(n: TrackNode) -> TrackNode:
	return b if n == a else a


func out_at(n: TrackNode) -> Vector3:
	return out_a if n == a else out_b


func point_at(s: float) -> Vector3:
	return curve.sample_baked(clampf(s, 0.0, length))


## Arah rel (satuan, searah s bertambah dari node a ke b).
func tangent_at(s: float) -> Vector3:
	var p0 := curve.sample_baked(clampf(s - 0.25, 0.0, length))
	var p1 := curve.sample_baked(clampf(s + 0.25, 0.0, length))
	return (p1 - p0).normalized()


func closest_offset(p: Vector3) -> float:
	return curve.get_closest_offset(p)


func grade() -> float:
	var horiz := Vector2(b.pos.x - a.pos.x, b.pos.z - a.pos.z).length()
	return absf(b.pos.y - a.pos.y) / maxf(horiz, 0.001)


## Radius tikungan terkecil sepanjang ruas (m), dihitung dari tiga titik berurutan.
func min_radius() -> float:
	var best := INF
	var step := 2.0
	var s := step
	while s + step <= length:
		best = minf(best, _circumradius(point_at(s - step), point_at(s), point_at(s + step)))
		s += step
	return best


static func _circumradius(p0: Vector3, p1: Vector3, p2: Vector3) -> float:
	var u := Vector2(p1.x - p0.x, p1.z - p0.z)
	var v := Vector2(p2.x - p0.x, p2.z - p0.z)
	var cross := absf(u.cross(v))
	if cross < 0.0001:
		return INF
	var side_a := u.length()
	var side_b := (p2 - p1).length()
	var side_c := v.length()
	return side_a * side_b * side_c / (2.0 * cross)


func _basis_at(s: float) -> Basis:
	var z := tangent_at(s)
	var x := Vector3.UP.cross(z).normalized()
	var y := z.cross(x)
	return Basis(x, y, z)


func build_meshes() -> void:
	var rail_count := int(length / RAIL_STEP)
	var sleeper_count := int(length / SLEEPER_SPACING)
	var rails := _make_instance(Vector3(0.07, 0.17, 1.0), rail_count * 2, _mat(Color(0.6, 0.6, 0.63), 0.9, 0.3))
	var ballast := _make_instance(Vector3(3.4, 0.14, 1.0), rail_count, _mat(Color(0.35, 0.34, 0.33), 0.0, 1.0))
	var sleepers := _make_instance(Vector3(2.6, 0.2, 0.25), sleeper_count, _mat(Color(0.25, 0.17, 0.1), 0.0, 0.9))

	for i in rail_count:
		var s := (i + 0.5) * RAIL_STEP
		var bs := _basis_at(s)
		var scaled := Basis(bs.x, bs.y, bs.z * RAIL_STEP * 1.05)
		var p := point_at(s)
		ballast.multimesh.set_instance_transform(i, Transform3D(scaled, p + bs.y * 0.07))
		for k in 2:
			var side := -1.0 if k == 0 else 1.0
			var pos := p + bs.y * RAIL_Y + bs.x * side * GAUGE * 0.5
			rails.multimesh.set_instance_transform(i * 2 + k, Transform3D(scaled, pos))

	for i in sleeper_count:
		var s := (i + 0.5) * SLEEPER_SPACING
		var bs := _basis_at(s)
		sleepers.multimesh.set_instance_transform(i, Transform3D(bs, point_at(s) + bs.y * 0.1))


func _make_instance(size: Vector3, count: int, material: Material) -> MultiMeshInstance3D:
	var box := BoxMesh.new()
	box.size = size
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = box
	mm.instance_count = count
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = material
	add_child(mi)
	return mi


static func _mat(color: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	var key := "%s|%s|%s" % [color, metallic, roughness]
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.metallic = metallic
		m.roughness = roughness
		_mats[key] = m
	return _mats[key]
