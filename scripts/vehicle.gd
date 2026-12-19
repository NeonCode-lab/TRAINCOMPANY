class_name Vehicle
extends Node3D
## Satu kendaraan rel (lokomotif/gerbong): badan, dua bogie, empat gandar dengan roda detail
## (tapak, flens, pelat, naf, tanda putaran), dan kopel knuckle di kedua ujung. Posisinya diatur Consist.

enum Kind { LOCO, BOXCAR, TANKER, PASSENGER }

const KIND_NAMES := ["Lokomotif CC206", "Gerbong barang", "Gerbong tangki", "Kereta penumpang eksekutif"]
const MASSES := [90000.0, 62000.0, 78000.0, 48000.0]   # kg, termasuk muatan
const BODY_HALF := 7.5
const COUPLER_TIP := 8.0
const BOGIE_HALF := 5.0
const BOGIE_SPACING := 10.0
const WHEEL_RADIUS := 0.46
const WC := 0.7475                  # sumbu tapak roda dari sumbu jalur (m)
const WHEEL_CENTER_Y := 0.37 + WHEEL_RADIUS
const JOINT_SPACING := 12.0
const PIVOT_Y := 1.1
const AX_FROM_LEAD := [0.0, 2.4, 10.0, 12.4]  # jarak 4 gandar dari gandar depan kendaraan (m)

var kind: int = Kind.LOCO
var mass := 80000.0
var flipped := false
var knuckle_open := [true, true]    # [ujung depan, ujung belakang]
var center := Vector3.ZERO
var forward := Vector3.FORWARD
var bogies: Array[Node3D] = []      # rangka bogie (untuk kamera)
var curv := 0.0                     # kelengkungan bertanda di bogie (1/m)

# keadaan fisika (dipakai Consist)
var vel := 0.0
var ext := 0.0                      # perpanjangan kopel depan (m), + = meregang
var brake := 0.0
var slip := 0.0
var coupler_force := 0.0
var odo := 0.0
var handbrake := true               # rem tangan (aktif di rangkaian tanpa lokomotif)
var lv := 0.0                       # rasio gaya samping/beban vertikal roda (L/V)
var unload := 0.0                   # pelepasan beban roda (0 = penuh, 1 = terangkat)
var climb_t := 0.0                  # lama L/V melebihi batas Nadal (s)
var lift_t := 0.0                   # lama roda hampir terangkat (s)
var derail_mode := 0                # 0 = normal, 1 = terguling, 2 = flens memanjat rel

var _body := Node3D.new()
var _flange_mat: StandardMaterial3D
var _base := Basis.IDENTITY
var _axles: Array[Node3D] = []
var _spins: Array[Node3D] = []
var _clack_players: Array[AudioStreamPlayer3D] = []
var _couplers: Array[Node3D] = []
var _shanks: Array[MeshInstance3D] = []
var _heads: Array[Node3D] = []
var _knuckles: Array[Node3D] = []
var _knuckle_angle := [0.0, 0.0]
var _derail_blend := 0.0
var _hoses: Array = []              # per ujung: [segmen1, segmen2]


func setup(k: int) -> void:
	kind = k
	mass = MASSES[k]
	add_child(_body)
	match kind:
		Kind.LOCO:
			_build_loco()
		Kind.BOXCAR:
			_build_boxcar()
		Kind.TANKER:
			_build_tanker()
		Kind.PASSENGER:
			_build_passenger()
	_build_sills()
	_flange_mat = _paint(Color(0.16, 0.14, 0.13), 0.6, 0.6)
	_flange_mat.emission = Color(1.0, 0.1, 0.05)
	for j in 2:
		_build_frame()
	for k2 in 4:
		_build_axle(k2)
	for e in 2:
		_build_coupler(e)


func front_tip() -> Vector3:
	return center + forward * COUPLER_TIP


func rear_tip() -> Vector3:
	return center - forward * COUPLER_TIP


## ap = pose 4 gandar (di jalur, termasuk cant). Rangka bogie dan badan mengikuti.
func apply(ap: Array[Transform3D]) -> void:
	var mids: Array[Vector3] = []
	var frame_basis: Array[Basis] = []
	for j in 2:
		var f := ap[j * 2]
		var r := ap[j * 2 + 1]
		var z := (f.origin - r.origin).normalized()
		var up := (f.basis.y + r.basis.y).normalized()
		var x := up.cross(z).normalized()
		var fb := Basis(x, z.cross(x), z)
		var mid := (f.origin + r.origin) * 0.5
		bogies[j].transform = Transform3D(fb, mid)
		mids.append(mid)
		frame_basis.append(fb)
	# Gandar kaku di rangka bogie: sejajar satu sama lain (bukan mengikuti garis singgung rel),
	# sehingga di tikungan terlihat sudut serang. Gandar depan menempel flens rel luar.
	var out_sign := -signf(curv)
	var press := clampf(absf(curv) * 40.0, 0.0, 1.0)
	for k in 4:
		var fb2 := frame_basis[k / 2]
		var lead := (k % 2) == 0
		var shift := out_sign * WheelRail.FLANGE_PLAY * press * (1.0 if lead else -0.5)
		_axles[k].transform = Transform3D(fb2, ap[k].origin + fb2.x * shift)
	center = (mids[0] + mids[1]) * 0.5
	var zb := ap[0].basis.z
	if mids[0].distance_to(mids[1]) > 0.5:
		zb = (mids[0] - mids[1]).normalized()
	var upb := (ap[0].basis.y + ap[3].basis.y).normalized()
	var xb := upb.cross(zb).normalized()
	_base = Basis(xb, zb.cross(xb), zb)
	forward = zb
	var body_basis := _base * Basis(Vector3.UP, PI) if flipped else _base
	var body_pos := center
	if _derail_blend > 0.001:
		# Tergelincir: badan terguling ke sisi luar (mode 1) atau terangkat dan menyerong (mode 2).
		var outward := -signf(curv) * _base.x
		if derail_mode == 1:
			body_basis = Basis(forward, -signf(curv) * -0.6 * _derail_blend) * body_basis
			body_pos += outward * 0.5 * _derail_blend
		else:
			body_basis = Basis(Vector3.UP, 0.2 * _derail_blend) * body_basis
			body_pos += _base.y * 0.25 * _derail_blend
	_body.transform = Transform3D(body_basis, body_pos)
	var zf := frame_basis[0].z
	var zr := frame_basis[1].z
	curv = atan2(zr.cross(zf).y, zr.dot(zf)) / BOGIE_SPACING


## Flens memerah sesuai beban samping (0..1 = L/V mendekati batas Nadal).
func set_flange_stress(r: float) -> void:
	_flange_mat.emission_enabled = r > 0.05
	_flange_mat.emission_energy_multiplier = clampf(r, 0.0, 1.0) * 3.0


func spin(distance: float, driven_slip: float) -> void:
	var ang := distance / WHEEL_RADIUS * (1.0 + driven_slip)
	for s in _spins:
		s.rotation.x = fposmod(s.rotation.x + ang, TAU)


## Ketukan sambungan rel: dist_lead = jarak gandar depan kendaraan ini di belakang gandar depan rangkaian.
func do_clacks(odometer: float, step: float, dist_lead: float, speed_factor: float) -> void:
	for k in 4:
		var d: float = dist_lead + AX_FROM_LEAD[k]
		var before := fposmod(odometer - d, JOINT_SPACING)
		var after := fposmod(odometer + step - d, JOINT_SPACING)
		if after < before:
			var p := _clack_players[k]
			p.stream = Sfx.get_sound("clack_a" if randi() % 2 == 0 else "clack_b")
			p.pitch_scale = randf_range(0.92, 1.08)
			p.volume_db = -14.0 + 12.0 * speed_factor
			p.play()


# ---------- Kopel ----------

func end_dir(e: int) -> Vector3:
	return _base.z if e == 0 else -_base.z


func end_pivot(e: int) -> Vector3:
	return center + _base.y * PIVOT_Y + end_dir(e) * BODY_HALF


func hose_point(e: int) -> Vector3:
	return end_pivot(e) + _base.x * 0.5 + _base.y * 0.25


## Tangkai kopel dari ambang ujung kendaraan menuju titik target (kepala kopel di target).
func set_coupler(e: int, target: Vector3) -> void:
	var pivot := end_pivot(e)
	var dir := target - pivot
	var l := maxf(dir.length(), 0.05)
	var z := dir / l
	var x := _base.y.cross(z).normalized()
	_couplers[e].transform = Transform3D(Basis(x, z.cross(x), z), pivot)
	_shanks[e].position = Vector3(0, 0, l * 0.5)
	_shanks[e].scale = Vector3(1, 1, l)
	_heads[e].position = Vector3(0, 0, l)


func free_coupler(e: int) -> void:
	set_coupler(e, end_pivot(e) + end_dir(e) * 0.55)
	var p0 := hose_point(e)
	_seg(_hoses[e][0], p0, p0 + Vector3(0, -0.45, 0) + end_dir(e) * 0.1)
	_hoses[e][1].visible = false


func set_hose(e: int, p0: Vector3, p1: Vector3) -> void:
	var mid := (p0 + p1) * 0.5 + Vector3(0, -0.22, 0)
	_seg(_hoses[e][0], p0, mid)
	_seg(_hoses[e][1], mid, p1)


func hide_hose(e: int) -> void:
	_hoses[e][0].visible = false
	_hoses[e][1].visible = false


func _seg(mi: MeshInstance3D, p0: Vector3, p1: Vector3) -> void:
	var d := p1 - p0
	var l := maxf(d.length(), 0.01)
	var z := d / l
	var ref := Vector3.UP if absf(z.y) < 0.95 else Vector3.RIGHT
	var x := ref.cross(z).normalized()
	mi.transform = Transform3D(Basis(x, z.cross(x), z * l), (p0 + p1) * 0.5)
	mi.visible = true


func _process(delta: float) -> void:
	_derail_blend = move_toward(_derail_blend, 1.0 if derail_mode > 0 else 0.0, delta * 2.0)
	for e in 2:
		_knuckle_angle[e] = move_toward(_knuckle_angle[e], 1.0 if knuckle_open[e] else 0.0, delta * 5.0)
		_knuckles[e].rotation.y = _knuckle_angle[e] * 1.1


# ---------- Model ----------

func _build_loco() -> void:
	# CC206-inspired GE CM20EMP exterior. The running gear remains connected to
	# the existing four-axle simulation; this is a visual pass, not a physics rewrite.
	var white := _paint(Color(0.82, 0.84, 0.83), 0.22, 0.42)
	var red := _paint(Color(0.68, 0.035, 0.045), 0.18, 0.4)
	var blue := _paint(Color(0.025, 0.16, 0.34), 0.24, 0.38)
	var dark := _paint(Color(0.035, 0.045, 0.055), 0.35, 0.58)
	var steel := _paint(Color(0.22, 0.24, 0.26), 0.72, 0.42)
	var glass := _paint(Color(0.025, 0.075, 0.105), 0.42, 0.16)
	var grille := _paint(Color(0.12, 0.14, 0.15), 0.48, 0.62)
	var yellow := _paint(Color(0.96, 0.72, 0.08), 0.12, 0.42)
	var lamp := StandardMaterial3D.new()
	lamp.albedo_color = Color(1.0, 0.88, 0.62)
	lamp.emission_enabled = true
	lamp.emission = Color(1.0, 0.72, 0.36)
	lamp.emission_energy_multiplier = 1.5
	# Underframe and central long hood.
	_box(_body, Vector3(2.65, 0.42, 14.7), Vector3(0, 1.28, 0), dark)
	_box(_body, Vector3(2.55, 1.95, 7.25), Vector3(0, 2.62, 0), white)
	_box(_body, Vector3(2.58, 0.34, 7.3), Vector3(0, 1.72, 0), red)
	_box(_body, Vector3(2.59, 0.12, 7.32), Vector3(0, 1.95, 0), blue)
	# Raised radiator / engine-room roof and exhaust stack.
	_box(_body, Vector3(2.35, 0.18, 6.2), Vector3(0, 3.64, 0), steel)
	_box(_body, Vector3(0.55, 0.24, 0.55), Vector3(0, 3.83, -0.3), dark)
	for side in [-1.0, 1.0]:
		# Recessed-looking radiator banks and ventilation louvers.
		for i in 8:
			var z := -2.55 + float(i) * 0.48
			_box(_body, Vector3(0.035, 1.12, 0.055), Vector3(side * 1.295, 2.73, z), grille)
		_box(_body, Vector3(0.045, 1.28, 2.55), Vector3(side * 1.31, 2.72, -2.0), dark)
		for i in 10:
			var z2 := -3.1 + float(i) * 0.24
			_box(_body, Vector3(0.06, 0.055, 0.18), Vector3(side * 1.345, 2.72, z2), steel)
	# Two end cabs with sloped-looking lower noses, windshields and side windows.
	for end_sign in [-1.0, 1.0]:
		var cab_z := end_sign * 5.05
		_box(_body, Vector3(2.72, 2.05, 3.45), Vector3(0, 2.66, cab_z), white)
		_box(_body, Vector3(2.76, 0.52, 3.48), Vector3(0, 1.98, cab_z), red)
		_box(_body, Vector3(2.78, 0.12, 3.5), Vector3(0, 2.25, cab_z), blue)
		# Front windshield and two side cab windows.
		_box(_body, Vector3(1.82, 0.78, 0.045), Vector3(0, 3.17, end_sign * 6.79), glass)
		_box(_body, Vector3(0.06, 0.82, 1.05), Vector3(-1.38, 3.15, cab_z - end_sign * 0.28), glass)
		_box(_body, Vector3(0.06, 0.82, 1.05), Vector3(1.38, 3.15, cab_z - end_sign * 0.28), glass)
		# Window frames / brow, pilot, steps and headlight cluster.
		_box(_body, Vector3(1.96, 0.09, 0.09), Vector3(0, 3.61, end_sign * 6.82), dark)
		_box(_body, Vector3(2.55, 0.24, 0.52), Vector3(0, 1.28, end_sign * 7.22), dark)
		_box(_body, Vector3(2.42, 0.1, 0.18), Vector3(0, 1.43, end_sign * 7.34), yellow)
		for sx in [-0.78, 0.78]:
			var light := MeshInstance3D.new()
			var sphere := SphereMesh.new()
			sphere.radius = 0.105
			sphere.height = 0.21
			light.mesh = sphere
			light.position = Vector3(sx, 2.55, end_sign * 6.84)
			light.material_override = lamp
			_body.add_child(light)
		_box(_body, Vector3(0.12, 0.42, 0.18), Vector3(-1.38, 1.75, end_sign * 5.95), yellow)
		_box(_body, Vector3(0.12, 0.42, 0.18), Vector3(1.38, 1.75, end_sign * 5.95), yellow)
	# Side handrails and walkway edge: slim bars keep the mobile mesh count modest.
	for side in [-1.0, 1.0]:
		_box(_body, Vector3(0.045, 0.72, 6.6), Vector3(side * 1.42, 2.0, 0), yellow)
		for i in 7:
			_box(_body, Vector3(0.055, 0.58, 0.055), Vector3(side * 1.42, 2.0, -3.0 + float(i)), yellow)


func _build_boxcar() -> void:
	var red := _paint(Color(0.45, 0.2, 0.12), 0.1, 0.7)
	var door := _paint(Color(0.3, 0.14, 0.09), 0.1, 0.8)
	var roof := _paint(Color(0.6, 0.6, 0.6), 0.2, 0.6)
	var steel := _paint(Color(0.12, 0.12, 0.13), 0.6, 0.5)
	_box(_body, Vector3(2.4, 0.3, 14.0), Vector3(0, 1.15, 0), steel)
	_box(_body, Vector3(2.9, 2.8, 15.0), Vector3(0, 2.5, 0), red)
	_box(_body, Vector3(3.0, 0.15, 15.1), Vector3(0, 3.98, 0), roof)
	for i in 7:
		var z := -6.0 + i * 2.0
		for sx in [-1.0, 1.0]:
			_box(_body, Vector3(0.05, 2.6, 0.14), Vector3(sx * 1.47, 2.5, z), steel)
	for sx in [-1.0, 1.0]:
		_box(_body, Vector3(0.06, 2.3, 3.0), Vector3(sx * 1.48, 2.45, 0), door)


func _build_passenger() -> void:
	# Stainless-steel executive coach inspired by KAI New Generation styling.
	# Length follows the current 15 m vehicle envelope to preserve coupler spacing.
	var stainless := _paint(Color(0.68, 0.72, 0.75), 0.78, 0.3)
	var roof := _paint(Color(0.48, 0.52, 0.55), 0.58, 0.48)
	var dark := _paint(Color(0.055, 0.075, 0.09), 0.32, 0.28)
	var glass := _paint(Color(0.025, 0.09, 0.13), 0.38, 0.14)
	var red := _paint(Color(0.68, 0.035, 0.045), 0.2, 0.38)
	var blue := _paint(Color(0.025, 0.16, 0.34), 0.25, 0.35)
	var under := _paint(Color(0.09, 0.105, 0.12), 0.52, 0.58)
	_box(_body, Vector3(2.65, 0.42, 14.65), Vector3(0, 1.25, 0), under)
	_box(_body, Vector3(2.92, 2.38, 14.65), Vector3(0, 2.82, 0), stainless)
	_box(_body, Vector3(2.94, 0.12, 14.55), Vector3(0, 4.04, 0), roof)
	# Continuous dark window band with individual window pillars.
	for side in [-1.0, 1.0]:
		_box(_body, Vector3(0.035, 0.82, 12.55), Vector3(side * 1.475, 3.28, 0), dark)
		for i in 10:
			var z := -5.65 + float(i) * 1.25
			_box(_body, Vector3(0.045, 0.72, 1.08), Vector3(side * 1.5, 3.3, z), glass)
			_box(_body, Vector3(0.06, 0.9, 0.075), Vector3(side * 1.51, 3.28, z + 0.58), stainless)
		# KAI red-blue waistline and lower stainless skirt.
		_box(_body, Vector3(0.055, 0.13, 14.2), Vector3(side * 1.49, 2.52, 0), red)
		_box(_body, Vector3(0.058, 0.09, 14.2), Vector3(side * 1.5, 2.38, 0), blue)
	# End doors, gangway bellows and roof HVAC modules.
	for end_sign in [-1.0, 1.0]:
		_box(_body, Vector3(0.92, 1.85, 0.06), Vector3(0, 2.88, end_sign * 7.34), roof)
		_box(_body, Vector3(0.76, 1.55, 0.07), Vector3(0, 2.9, end_sign * 7.39), dark)
		for x in [-0.42, -0.21, 0.0, 0.21, 0.42]:
			_box(_body, Vector3(0.035, 1.72, 0.08), Vector3(x, 2.88, end_sign * 7.44), under)
	for z in [-4.3, -1.45, 1.45, 4.3]:
		_box(_body, Vector3(1.35, 0.22, 1.15), Vector3(0, 4.19, z), roof)
		_box(_body, Vector3(1.08, 0.08, 0.88), Vector3(0, 4.33, z), under)
	# Underfloor equipment cabinets and battery boxes.
	for side in [-1.0, 1.0]:
		for z in [-4.4, -1.8, 1.8, 4.4]:
			_box(_body, Vector3(0.28, 0.62, 1.35), Vector3(side * 1.18, 1.55, z), under)


func _build_tanker() -> void:
	var tank := _paint(Color(0.72, 0.74, 0.77), 0.8, 0.35)
	var steel := _paint(Color(0.12, 0.12, 0.13), 0.6, 0.5)
	_box(_body, Vector3(2.4, 0.3, 14.0), Vector3(0, 1.15, 0), steel)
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
		_box(_body, Vector3(2.2, 0.5, 0.4), Vector3(0, 1.45, sz), steel)
	_box(_body, Vector3(0.6, 0.05, 13.0), Vector3(0, 4.22, 0), steel)
	_box(_body, Vector3(0.8, 0.4, 0.8), Vector3(0, 4.4, 0), steel)


func _build_sills() -> void:
	var iron := _paint(Color(0.1, 0.1, 0.11), 0.6, 0.5)
	var yellow := _paint(Color(0.95, 0.8, 0.1), 0.2, 0.5)
	for sz in [-1.0, 1.0]:
		_box(_body, Vector3(0.6, 0.4, 0.34), Vector3(0, 1.1, sz * 7.33), iron)
		# tuas pelepas kopel (cut lever) di sisi kiri ujung kendaraan
		_box(_body, Vector3(0.05, 0.05, 0.9), Vector3(1.35, 1.25, sz * 7.0), yellow)
		_box(_body, Vector3(0.9, 0.05, 0.05), Vector3(0.9, 1.25, sz * 7.45), yellow)


func _build_frame() -> void:
	var frame := Node3D.new()
	add_child(frame)
	bogies.append(frame)
	var steel := _paint(Color(0.12, 0.12, 0.13), 0.6, 0.5)
	var spring := _paint(Color(0.55, 0.45, 0.1), 0.5, 0.4)
	for sx in [-1.0, 1.0]:
		_box(frame, Vector3(0.16, 0.24, 3.2), Vector3(sx * 1.05, 0.98, 0), steel)
		for sz in [-1.2, 1.2]:
			_cyl_y(frame, 0.09, 0.16, Vector3(sx * 1.05, 1.17, sz), spring)
	_box(frame, Vector3(2.3, 0.2, 0.5), Vector3(0, 0.98, 0), steel)


func _build_axle(_k: int) -> void:
	var axle := Node3D.new()
	add_child(axle)
	_axles.append(axle)
	var spin := Node3D.new()
	spin.position = Vector3(0, WHEEL_CENTER_Y, 0)
	axle.add_child(spin)
	_spins.append(spin)
	var steel := _paint(Color(0.5, 0.51, 0.55), 0.9, 0.3)
	var dark := _paint(Color(0.16, 0.14, 0.13), 0.6, 0.6)
	var rust := _paint(Color(0.32, 0.2, 0.14), 0.5, 0.65)
	var white := _paint(Color(0.95, 0.95, 0.9), 0.0, 0.6)
	var orange := _paint(Color(1.0, 0.5, 0.1), 0.0, 0.6)
	_cyl_x(spin, 0.09, 1.9, Vector3.ZERO, dark)
	for sx in [-1.0, 1.0]:
		var x: float = sx * WC
		_cyl_x(spin, WHEEL_RADIUS, 0.135, Vector3(x, 0, 0), steel)
		_cyl_x(spin, WHEEL_RADIUS + 0.04, 0.03, Vector3(sx * (WC - 0.0525), 0, 0), _flange_mat)
		_cyl_x(spin, 0.36, 0.17, Vector3(x, 0, 0), rust)
		_cyl_x(spin, 0.13, 0.22, Vector3(x + sx * 0.01, 0, 0), steel)
		_box(spin, Vector3(0.012, 0.2, 0.05), Vector3(x + sx * 0.092, 0.24, 0), white if sx > 0.0 else orange)
		_box(axle, Vector3(0.26, 0.28, 0.3), Vector3(sx * 1.02, WHEEL_CENTER_Y, 0), dark)
		_box(axle, Vector3(0.14, 0.18, 0.07), Vector3(x, WHEEL_CENTER_Y - 0.04, 0.5), dark)
	var clack := AudioStreamPlayer3D.new()
	clack.unit_size = 10.0
	clack.max_distance = 200.0
	axle.add_child(clack)
	_clack_players.append(clack)


func _build_coupler(e: int) -> void:
	var iron := _paint(Color(0.1, 0.1, 0.11), 0.6, 0.5)
	var hose_mat := _paint(Color(0.02, 0.02, 0.02), 0.0, 0.9)
	var c := Node3D.new()
	add_child(c)
	_couplers.append(c)
	var shank := MeshInstance3D.new()
	var sb := BoxMesh.new()
	sb.size = Vector3(0.28, 0.28, 1.0)
	shank.mesh = sb
	shank.material_override = iron
	c.add_child(shank)
	_shanks.append(shank)
	var head := Node3D.new()
	c.add_child(head)
	_heads.append(head)
	_box(head, Vector3(0.5, 0.38, 0.42), Vector3(0, 0, 0), iron)
	var hinge := Node3D.new()
	hinge.position = Vector3(0.25, 0, 0.12)
	head.add_child(hinge)
	_knuckles.append(hinge)
	_box(hinge, Vector3(0.2, 0.34, 0.4), Vector3(-0.1, 0, 0.2), iron)
	var segs: Array[MeshInstance3D] = []
	for i in 2:
		var mi := MeshInstance3D.new()
		var hb := BoxMesh.new()
		hb.size = Vector3(0.05, 0.05, 1.0)
		mi.mesh = hb
		mi.material_override = hose_mat
		add_child(mi)
		segs.append(mi)
	_hoses.append(segs)


func _paint(color: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metallic
	m.roughness = roughness
	return m


func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mi.mesh = box
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)


func _cyl_x(parent: Node3D, radius: float, thickness: float, pos: Vector3, mat: Material) -> void:
	var mi := _cyl_mesh(radius, thickness, mat)
	mi.position = pos
	mi.rotation_degrees = Vector3(0, 0, 90)
	parent.add_child(mi)


func _cyl_y(parent: Node3D, radius: float, height: float, pos: Vector3, mat: Material) -> void:
	var mi := _cyl_mesh(radius, height, mat)
	mi.position = pos
	parent.add_child(mi)


func _cyl_mesh(radius: float, height: float, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius
	cyl.bottom_radius = radius
	cyl.height = height
	cyl.radial_segments = 32 if radius > 0.2 else 16
	mi.mesh = cyl
	mi.material_override = mat
	return mi
