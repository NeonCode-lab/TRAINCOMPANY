class_name Vehicle
extends Node3D
## Satu kendaraan rel: lokomotif atau gerbong, lengkap dengan badan, dua bogie berroda,
## dan kopel di kedua ujung. Posisinya diatur oleh Consist.

enum Kind { LOCO, BOXCAR, TANKER }

const KIND_NAMES := ["Lokomotif", "Gerbong barang", "Gerbong tangki"]
const COUPLER_TIP := 8.0     # jarak ujung kopel dari titik tengah badan (m)
const BOGIE_HALF := 5.0      # bogie berada 5 m di depan/belakang titik tengah
const BOGIE_SPACING := 10.0
const WHEEL_RADIUS := 0.46
const AXLE_SPACING := 2.4
const HALF_GAUGE := 0.7175
const WHEEL_CENTER_Y := 0.37 + WHEEL_RADIUS  # puncak rel + jari-jari roda
const JOINT_SPACING := 12.0

var kind: int = Kind.LOCO
var flipped := false          # badan diputar 180 derajat (setelah rangkaian dibalik)
var bogies: Array[Node3D] = []
var center := Vector3.ZERO    # titik tengah badan di dunia
var forward := Vector3.FORWARD  # arah rel di titik tengah (searah gerak rangkaian)

var _body := Node3D.new()
var _wheelsets: Array[Node3D] = []
var _axle_offsets: Array[float] = []  # relatif terhadap bogie depan (m, negatif = di belakang)
var _clack_players: Array[AudioStreamPlayer3D] = []


func setup(k: int) -> void:
	kind = k
	add_child(_body)
	match kind:
		Kind.LOCO:
			_build_loco()
		Kind.BOXCAR:
			_build_boxcar()
		_:
			_build_tanker()
	_build_couplers()
	for i in 2:
		var bogie := _build_bogie(0.0 if i == 0 else -BOGIE_SPACING)
		bogies.append(bogie)
		add_child(bogie)


func front_tip() -> Vector3:
	return center + forward * COUPLER_TIP


func rear_tip() -> Vector3:
	return center - forward * COUPLER_TIP


## Pasang bogie di dua titik rel; badan mengikuti garis di antara keduanya.
func apply(front_pose: Transform3D, rear_pose: Transform3D) -> void:
	bogies[0].transform = front_pose
	bogies[1].transform = rear_pose
	var pf := front_pose.origin
	var pr := rear_pose.origin
	var bs := front_pose.basis
	if pf.distance_to(pr) > 0.5:
		var z := (pf - pr).normalized()
		var x := Vector3.UP.cross(z).normalized()
		var y := z.cross(x)
		bs = Basis(x, y, z)
	center = (pf + pr) * 0.5
	forward = bs.z
	var body_basis := bs * Basis(Vector3.UP, PI) if flipped else bs
	_body.transform = Transform3D(body_basis, center)


func spin(step: float) -> void:
	for w in _wheelsets:
		w.rotation.x = fposmod(w.rotation.x + step / WHEEL_RADIUS, TAU)


## Mainkan ketukan sambungan rel untuk tiap gandar yang melintasi sambungan.
## base = posisi bogie depan kendaraan ini relatif terhadap titik depan rangkaian (<= 0).
func do_clacks(odometer: float, step: float, base: float, speed_factor: float) -> void:
	for k in _wheelsets.size():
		var off := base + _axle_offsets[k]
		var before := fposmod(odometer + off, JOINT_SPACING)
		var after := fposmod(odometer + step + off, JOINT_SPACING)
		if after < before:
			var p := _clack_players[k]
			p.stream = Sfx.get_sound("clack_a" if randi() % 2 == 0 else "clack_b")
			p.pitch_scale = randf_range(0.92, 1.08)
			p.volume_db = -14.0 + 12.0 * speed_factor
			p.play()


# ---------- Model ----------

func _build_loco() -> void:
	var paint := _paint(Color(0.55, 0.08, 0.08), 0.3, 0.4)
	var yellow := _paint(Color(0.9, 0.75, 0.1), 0.2, 0.45)
	var dark := _paint(Color(0.05, 0.07, 0.1), 0.6, 0.1)
	var steel := _paint(Color(0.12, 0.12, 0.13), 0.6, 0.5)
	var lamp := StandardMaterial3D.new()
	lamp.albedo_color = Color(1.0, 0.95, 0.7)
	lamp.emission_enabled = true
	lamp.emission = Color(1.0, 0.95, 0.7)
	_add_box(_body, Vector3(2.4, 0.3, 14.0), Vector3(0, 1.15, 0), steel)      # rangka bawah
	_add_box(_body, Vector3(2.8, 2.2, 7.0), Vector3(0, 2.15, 4.0), paint)     # kap panjang (depan)
	_add_box(_body, Vector3(2.9, 3.4, 5.0), Vector3(0, 2.75, -2.0), paint)    # kabin
	_add_box(_body, Vector3(2.8, 2.2, 3.0), Vector3(0, 2.15, -6.0), paint)    # kap pendek (belakang)
	_add_box(_body, Vector3(2.83, 0.3, 7.02), Vector3(0, 1.75, 4.0), yellow)  # garis kuning
	_add_box(_body, Vector3(2.95, 0.9, 2.2), Vector3(0, 3.6, -2.0), dark)     # jendela samping kabin
	_add_box(_body, Vector3(2.4, 0.9, 0.06), Vector3(0, 3.6, 0.53), dark)     # kaca depan kabin
	_add_box(_body, Vector3(0.45, 0.6, 0.45), Vector3(0, 3.5, 3.5), steel)    # knalpot
	_add_box(_body, Vector3(0.5, 0.25, 0.06), Vector3(0, 2.4, 7.52), lamp)    # lampu depan


func _build_boxcar() -> void:
	var red := _paint(Color(0.45, 0.2, 0.12), 0.1, 0.7)
	var door := _paint(Color(0.3, 0.14, 0.09), 0.1, 0.8)
	var roof := _paint(Color(0.6, 0.6, 0.6), 0.2, 0.6)
	var steel := _paint(Color(0.12, 0.12, 0.13), 0.6, 0.5)
	_add_box(_body, Vector3(2.4, 0.3, 14.0), Vector3(0, 1.15, 0), steel)
	_add_box(_body, Vector3(2.9, 2.8, 15.0), Vector3(0, 2.5, 0), red)
	_add_box(_body, Vector3(3.0, 0.15, 15.1), Vector3(0, 3.98, 0), roof)
	for i in 7:
		var z := -6.0 + i * 2.0
		for sx in [-1.0, 1.0]:
			_add_box(_body, Vector3(0.05, 2.6, 0.14), Vector3(sx * 1.47, 2.5, z), steel)
	for sx in [-1.0, 1.0]:
		_add_box(_body, Vector3(0.06, 2.3, 3.0), Vector3(sx * 1.48, 2.45, 0), door)


func _build_tanker() -> void:
	var tank := _paint(Color(0.72, 0.74, 0.77), 0.8, 0.35)
	var steel := _paint(Color(0.12, 0.12, 0.13), 0.6, 0.5)
	_add_box(_body, Vector3(2.4, 0.3, 14.0), Vector3(0, 1.15, 0), steel)
	var mi := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.4
	cyl.bottom_radius = 1.4
	cyl.height = 14.0
	cyl.radial_segments = 32
	mi.mesh = cyl
	mi.rotation_degrees = Vector3(90, 0, 0)
	mi.position = Vector3(0, 2.8, 0)
	mi.material_override = tank
	_body.add_child(mi)
	for sz in [-5.0, 5.0]:
		_add_box(_body, Vector3(2.2, 0.5, 0.4), Vector3(0, 1.45, sz), steel)
	_add_box(_body, Vector3(0.6, 0.05, 13.0), Vector3(0, 4.22, 0), steel)
	_add_box(_body, Vector3(0.8, 0.4, 0.8), Vector3(0, 4.4, 0), steel)


# Kopel di kedua ujung: tangkai + kepala (ujung tepat di COUPLER_TIP), bumper, dan selang udara.
func _build_couplers() -> void:
	var iron := _paint(Color(0.1, 0.1, 0.11), 0.6, 0.5)
	var hose := _paint(Color(0.02, 0.02, 0.02), 0.0, 0.9)
	for sz in [-1.0, 1.0]:
		_add_box(_body, Vector3(0.22, 0.22, 0.9), Vector3(0, 1.1, sz * 7.55), iron)
		_add_box(_body, Vector3(0.42, 0.3, 0.2), Vector3(0, 1.1, sz * 7.9), iron)
		for sx in [-0.85, 0.85]:
			_add_box(_body, Vector3(0.32, 0.32, 0.2), Vector3(sx, 1.15, sz * 7.6), iron)
		_add_box(_body, Vector3(0.05, 0.5, 0.05), Vector3(0.55, 0.9, sz * 7.35), hose)


func _build_bogie(rel: float) -> Node3D:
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
		_axle_offsets.append(rel + sz * AXLE_SPACING)
		var clack := AudioStreamPlayer3D.new()
		clack.unit_size = 10.0
		clack.max_distance = 200.0
		axle.add_child(clack)
		_clack_players.append(clack)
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
