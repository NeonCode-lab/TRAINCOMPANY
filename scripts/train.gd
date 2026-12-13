class_name Train
extends Node3D
## Kereta satu rangkaian: badan + dua bogie yang masing-masing mengikuti rel.
## Roda berputar sesuai jarak tempuh, jadi terlihat dari kamera bogie.

const BOGIE_OFFSET := 5.0   # jarak tiap bogie dari titik tengah badan (m)
const WHEEL_RADIUS := 0.46
const AXLE_SPACING := 2.4   # jarak antar gandar dalam satu bogie (m)
const HALF_GAUGE := 0.7175
const WHEEL_CENTER_Y := 0.37 + WHEEL_RADIUS  # puncak rel + jari-jari roda
const MAX_SPEED := 22.0     # m/s

var track: Track
var distance := 0.0         # posisi titik tengah badan sepanjang rel (m)
var speed := 0.0
var running := false
var bogies: Array[Node3D] = []

var _body := Node3D.new()
var _wheelsets: Array[Node3D] = []


func _ready() -> void:
	_build_body()
	for i in 2:
		var bogie := _build_bogie()
		bogies.append(bogie)
		add_child(bogie)
	add_child(_body)
	visible = false


func toggle() -> void:
	if running:
		running = false
		return
	if track != null and distance >= track.length() - BOGIE_OFFSET - 0.6:
		distance = 0.0
	running = true


func reset() -> void:
	distance = 0.0
	speed = 0.0
	running = false


func _process(delta: float) -> void:
	if track == null:
		return
	var lo := BOGIE_OFFSET + 0.5
	var hi := track.length() - BOGIE_OFFSET - 0.5
	visible = hi > lo
	if not visible:
		return
	if running:
		speed = move_toward(speed, MAX_SPEED, 2.5 * delta)
	else:
		speed = move_toward(speed, 0.0, 5.0 * delta)
	var step := speed * delta
	distance += step
	if distance >= hi:
		speed = 0.0
		running = false
	distance = clampf(distance, lo, hi)
	for w in _wheelsets:
		w.rotation.x = fposmod(w.rotation.x + step / WHEEL_RADIUS, TAU)
	_place_all()


func _place_all() -> void:
	var front := distance + BOGIE_OFFSET
	var rear := distance - BOGIE_OFFSET
	_place(bogies[0], front)
	_place(bogies[1], rear)
	var pf := track.point_at(front)
	var pr := track.point_at(rear)
	var z := (pf - pr).normalized()
	var x := Vector3.UP.cross(z).normalized()
	var y := z.cross(x)
	_body.transform = Transform3D(Basis(x, y, z), (pf + pr) * 0.5)


func _place(node: Node3D, offset: float) -> void:
	node.transform = Transform3D(track.frame_at(offset), track.point_at(offset))


func _build_body() -> void:
	var white := _paint(Color(0.85, 0.86, 0.88), 0.3, 0.35)
	var red := _paint(Color(0.75, 0.1, 0.1), 0.2, 0.4)
	var dark := _paint(Color(0.05, 0.07, 0.1), 0.6, 0.1)
	var steel := _paint(Color(0.12, 0.12, 0.13), 0.6, 0.5)
	_add_box(_body, Vector3(2.9, 2.9, 15.0), Vector3(0, 2.5, 0), white)
	_add_box(_body, Vector3(2.93, 0.45, 15.02), Vector3(0, 2.1, 0), red)
	_add_box(_body, Vector3(2.4, 0.3, 13.0), Vector3(0, 1.15, 0), steel)
	_add_box(_body, Vector3(2.4, 1.0, 0.06), Vector3(0, 3.0, 7.5), dark)
	_add_box(_body, Vector3(2.4, 1.0, 0.06), Vector3(0, 3.0, -7.5), dark)


func _build_bogie() -> Node3D:
	var bogie := Node3D.new()
	var steel := _paint(Color(0.12, 0.12, 0.13), 0.6, 0.5)
	var wheel_mat := _paint(Color(0.5, 0.5, 0.52), 0.9, 0.35)
	_add_box(bogie, Vector3(2.0, 0.16, AXLE_SPACING + 0.4), Vector3(0, 0.95, 0), steel)
	for sx in [-0.95, 0.95]:
		_add_box(bogie, Vector3(0.12, 0.22, AXLE_SPACING + 0.7), Vector3(sx, 0.95, 0), steel)
	for sz in [-0.5, 0.5]:
		var axle := Node3D.new()
		axle.position = Vector3(0, WHEEL_CENTER_Y, sz * AXLE_SPACING)
		bogie.add_child(axle)
		_wheelsets.append(axle)
		_add_cylinder(axle, 0.07, 1.6, Vector3.ZERO, wheel_mat)
		for sx in [-1.0, 1.0]:
			_add_cylinder(axle, WHEEL_RADIUS, 0.13, Vector3(sx * HALF_GAUGE, 0, 0), wheel_mat)
			_add_cylinder(axle, WHEEL_RADIUS + 0.035, 0.03, Vector3(sx * (HALF_GAUGE - 0.08), 0, 0), wheel_mat)
	return bogie


func _paint(color: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metallic
	m.roughness = roughness
	return m


func _add_box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mi.mesh = box
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)


func _add_cylinder(parent: Node3D, radius: float, thickness: float, pos: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius
	cyl.bottom_radius = radius
	cyl.height = thickness
	cyl.radial_segments = 32
	mi.mesh = cyl
	mi.position = pos
	mi.rotation_degrees = Vector3(0, 0, 90)
	mi.material_override = mat
	parent.add_child(mi)
