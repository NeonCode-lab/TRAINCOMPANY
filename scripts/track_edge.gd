class_name TrackEdge
extends Node3D
## Satu ruas rel (kurva Bezier): rel berprofil (kepala, badan, kaki), sambungan rel dengan pelat penyambung,
## bantalan, balast, cant di tikungan, dan bagian wesel (lidah yang bergerak, jantung/frog, rel penuntun,
## bantalan panjang dan balast lebar di zona wesel) bila ruas ini ada di wesel.

const GAUGE := 1.435                       # jarak antar sisi dalam kepala rel (m)
const HEAD_W := 0.07
const RC := GAUGE / 2.0 + HEAD_W / 2.0     # sumbu kepala rel dari sumbu jalur (0,7525 m)
const SLEEPER_SPACING := 0.65
const RAIL_STEP := 0.4
const BLADE_LEN := 7.0                     # panjang lidah wesel (m)
const BLADE_GAP := 0.11                    # bukaan ujung lidah (m)
const FROG_HALF_GAP := 0.3                 # setengah celah rel di jantung wesel (m)
const CHECK_OFFSET := 0.6375               # rel penuntun dari sumbu jalur (m)
const JOINT_SPACING := 12.0                # jarak sambungan rel (m)

static var _mats := {}

var a: TrackNode
var b: TrackNode
var out_a := Vector3.ZERO
var out_b := Vector3.ZERO
var curve := Curve3D.new()
var length := 0.0

var blade_end := -1         # 0 = lidah di ujung a, 1 = di ujung b, -1 = bukan wesel
var blade_side := 0         # sisi (+1 kiri, -1 kanan, kerangka ruas) rel dalam yang menjadi lidah
var blade_len := BLADE_LEN
var blade_target := 0.0     # 0 = lidah menempel (rute aktif), 1 = terbuka
var frog_s := -1.0          # jarak jantung wesel dari ujung a (m), -1 = tidak ada
var draws_frog := false
var frog_other := Vector3.ZERO
var frog_t := 0.0           # jarak jantung dari node wesel (m)
var turnout_len := 0.0      # panjang zona wesel dari node (bantalan panjang dan balast lebar)

var _blade_open := 0.0
var _parts: Array[Node3D] = []
var _blade_mm: Array[MultiMeshInstance3D] = []


func setup(na: TrackNode, nb: TrackNode, oa: Vector3, ob: Vector3, terrain_ref: Terrain = null) -> void:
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
	if terrain_ref != null:
		_conform_to_terrain(terrain_ref)
	length = curve.get_baked_length()
	rebuild_meshes()


## Sample the terrain profile along the horizontal Bezier so rails climb and descend with the ground.
## The endpoints remain anchored to their track nodes; Curve3D smooths the intermediate samples.
func _conform_to_terrain(terrain_ref: Terrain) -> void:
	var plan := curve
	var plan_length := plan.get_baked_length()
	var samples := PackedVector3Array()
	# Sampling rapat mengurangi potongan profil tanah yang terlewat, terutama pada
	# punggung bukit dan lembah yang berubah cepat.
	var count := maxi(int(ceil(plan_length / 1.5)), 2)
	for i in count + 1:
		var u := plan_length * float(i) / float(count)
		var p := plan.sample_baked(u)
		# Node ujung tetap terkunci agar sambungan ke ruas berikutnya tidak menggantung.
		p.y = a.pos.y if i == 0 else (b.pos.y if i == count else terrain_ref.height_at(p.x, p.z))
		samples.append(p)
	curve = Curve3D.new()
	curve.bake_interval = 0.25
	for i in samples.size():
		var tangent: Vector3
		if i == 0:
			tangent = samples[1] - samples[0]
		elif i == samples.size() - 1:
			tangent = samples[i] - samples[i - 1]
		else:
			tangent = (samples[i + 1] - samples[i - 1]) * 0.5
		# Handle Catmull-Rom: satu pertiga jarak antar sampel, termasuk komponen vertikal.
		var offset := tangent / 3.0
		curve.add_point(samples[i], -offset, offset)



func other(n: TrackNode) -> TrackNode:
	return b if n == a else a


func out_at(n: TrackNode) -> Vector3:
	return out_a if n == a else out_b


func point_at(s: float) -> Vector3:
	return curve.sample_baked(clampf(s, 0.0, length))


func tangent_at(s: float) -> Vector3:
	var p0 := curve.sample_baked(clampf(s - 0.25, 0.0, length))
	var p1 := curve.sample_baked(clampf(s + 0.25, 0.0, length))
	return (p1 - p0).normalized()


func closest_offset(p: Vector3) -> float:
	return curve.get_closest_offset(p)


func grade() -> float:
	# Return the steepest local grade, not just the average between endpoints.
	var worst := 0.0
	var s := 0.0
	while s < length:
		var p0 := point_at(s)
		var p1 := point_at(minf(s + 2.0, length))
		var horizontal := Vector2(p1.x - p0.x, p1.z - p0.z).length()
		worst = maxf(worst, absf(p1.y - p0.y) / maxf(horizontal, 0.001))
		s += 2.0
	return worst


## Kelengkungan bertanda di jarak s (1/m): positif = belok kiri (searah a ke b).
func curvature_at(s: float) -> float:
	var s0 := clampf(s - 1.0, 0.0, length)
	var s1 := clampf(s + 1.0, 0.0, length)
	if s1 - s0 < 0.5:
		return 0.0
	var t0 := tangent_at(s0)
	var t1 := tangent_at(s1)
	return atan2(t0.cross(t1).y, t0.dot(t1)) / (s1 - s0)


## Tinggi cant (m): h = 11,8 * V^2 / R dengan kecepatan rancangan 40 km/j, maksimum 150 mm.
func cant_at(s: float) -> float:
	return minf(1.46 * absf(curvature_at(s)), 0.15)


## Orientasi permukaan jalur (z = arah gerak, x = kiri, y = atas) termasuk kemiringan cant.
## dir = -1 untuk kendaraan yang bergerak dari b ke a.
func surface_basis(s: float, dir: int = 1) -> Basis:
	var z := tangent_at(s) * float(dir)
	var x := Vector3.UP.cross(z).normalized()
	var y := z.cross(x)
	var theta := asin(minf(cant_at(s) / 1.5, 0.99))
	var phi := -signf(curvature_at(s)) * theta * float(dir)
	return Basis(z, phi) * Basis(x, y, z)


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


# ---------- Wesel ----------

func set_turnout(end: int, side: int, frog: float, owner: bool, other_dir: Vector3, blen: float, frog_dist: float) -> void:
	var same := end == blade_end and side == blade_side and is_equal_approx(frog, frog_s) and owner == draws_frog and is_equal_approx(blen, blade_len) and is_equal_approx(frog_dist, frog_t)
	blade_end = end
	blade_side = side
	frog_s = frog
	draws_frog = owner
	frog_other = other_dir
	blade_len = blen
	frog_t = frog_dist
	turnout_len = frog_dist + 3.0 if frog_dist > 0.0 else 0.0
	if not same:
		rebuild_meshes()


func clear_turnout() -> void:
	if blade_end < 0 and frog_s < 0.0 and not draws_frog:
		return
	blade_end = -1
	blade_side = 0
	frog_s = -1.0
	draws_frog = false
	frog_t = 0.0
	turnout_len = 0.0
	blade_target = 0.0
	_blade_open = 0.0
	rebuild_meshes()


func _process(delta: float) -> void:
	if blade_end >= 0 and not is_equal_approx(_blade_open, blade_target):
		_blade_open = move_toward(_blade_open, blade_target, delta / 0.6)
		_update_blades()


# ---------- Mesh ----------

func rebuild_meshes() -> void:
	for p in _parts:
		remove_child(p)
		p.queue_free()
	_parts.clear()
	_blade_mm.clear()
	var heads: Array[Transform3D] = []
	var webs: Array[Transform3D] = []
	var feet: Array[Transform3D] = []
	# Gunakan ceil agar sisa panjang di ujung ruas tidak dibuang.
	# Setiap potongan dipusatkan pada interval aktual dan sedikit overlap supaya tidak muncul celah.
	var n := int(ceil(length / RAIL_STEP))
	for i in n:
		var seg_start := float(i) * RAIL_STEP
		var seg_len := minf(RAIL_STEP, length - seg_start)
		if seg_len <= 0.001:
			continue
		var s := seg_start + seg_len * 0.5
		var bs := surface_basis(s)
		var sc := Basis(bs.x, bs.y, bs.z * seg_len * 1.12)
		var p := point_at(s)
		for k in 2:
			var side := -1 if k == 0 else 1
			if not _skip_rail(s, side):
				_rail_piece(heads, webs, feet, p, bs, sc, side * RC)
	if frog_s >= 0.0:
		_check_rail(heads, webs, feet)
		if draws_frog:
			_add_frog()
	var steel := _mat(Color(0.6, 0.6, 0.63), 0.9, 0.3)
	_make_mm(heads, Vector3(HEAD_W, 0.05, 1.0), steel)
	_make_mm(webs, Vector3(0.025, 0.10, 1.0), steel)
	_make_mm(feet, Vector3(0.15, 0.02, 1.0), steel)

	var ballast: Array[Transform3D] = []
	for i in int(length / 1.5):
		var s := (i + 0.5) * 1.5
		var zone := _zone_sep(s)
		if zone < 0.0:
			continue    # ruas cabang: balast di zona wesel digambar oleh ruas utama
		var bs := surface_basis(s)
		var wide := Basis(bs.x * ((3.4 + zone) / 3.4), bs.y, bs.z * 1.04)
		ballast.append(Transform3D(wide, point_at(s) + bs.x * float(blade_side) * zone * 0.5 + bs.y * 0.07))
	_make_mm(ballast, Vector3(3.4, 0.14, 1.0), _mat(Color(0.35, 0.34, 0.33), 0.0, 1.0))
	var sleepers: Array[Transform3D] = []
	var baseplates: Array[Transform3D] = []
	var clips: Array[Transform3D] = []
	for i in int(length / SLEEPER_SPACING):
		var s := (i + 0.5) * SLEEPER_SPACING
		var zone := _zone_sep(s)
		if zone < 0.0:
			continue
		var bs := surface_basis(s)
		var long_sleeper := Basis(bs.x * ((2.6 + zone) / 2.6), bs.y, bs.z)
		var center := point_at(s) + bs.x * float(blade_side) * zone * 0.5 + bs.y * 0.1
		sleepers.append(Transform3D(long_sleeper, center))
		for side in [-1.0, 1.0]:
			var rail_pos: Vector3 = center + bs.x * side * RC + bs.y * 0.115
			baseplates.append(Transform3D(bs, rail_pos))
			clips.append(Transform3D(bs, rail_pos + bs.x * 0.065 + bs.y * 0.055))
			clips.append(Transform3D(bs, rail_pos - bs.x * 0.065 + bs.y * 0.055))
	_make_mm(sleepers, Vector3(2.6, 0.2, 0.25), _mat(Color(0.20, 0.14, 0.085), 0.0, 0.92))
	_make_mm(baseplates, Vector3(0.22, 0.025, 0.32), _mat(Color(0.12, 0.13, 0.14), 0.82, 0.42))
	_make_mm(clips, Vector3(0.035, 0.035, 0.20), _mat(Color(0.10, 0.11, 0.12), 0.9, 0.35))

	# Sambungan rel: dua pelat penyambung (fishplate) di tiap sisi badan rel dan celah sempit di kepala rel.
	var plates: Array[Transform3D] = []
	var gaps: Array[Transform3D] = []
	var js := JOINT_SPACING
	while js < length - 1.0:
		if not _near_turnout_part(js):
			var jb := surface_basis(js)
			var jp := point_at(js)
			for side in [-1.0, 1.0]:
				var base: Vector3 = jp + jb.x * side * RC
				for off in [-0.0185, 0.0185]:
					plates.append(Transform3D(jb, base + jb.x * off + jb.y * 0.275))
				gaps.append(Transform3D(jb, base + jb.y * 0.345))
		js += JOINT_SPACING
	_make_mm(plates, Vector3(0.012, 0.075, 0.5), _mat(Color(0.5, 0.5, 0.54), 0.9, 0.35))
	_make_mm(gaps, Vector3(HEAD_W + 0.006, 0.052, 0.01), _mat(Color(0.03, 0.03, 0.03), 0.0, 1.0))

	if blade_end >= 0:
		var m := int(blade_len / RAIL_STEP)
		var blank: Array[Transform3D] = []
		blank.resize(m)
		_blade_mm.append(_make_mm(blank, Vector3(HEAD_W, 0.05, 1.0), steel))
		_blade_mm.append(_make_mm(blank, Vector3(0.025, 0.10, 1.0), steel))
		_blade_mm.append(_make_mm(blank, Vector3(0.15, 0.02, 1.0), steel))
		_update_blades()


# Pelebaran zona wesel (m) di jarak s: -1 = jangan gambar (cabang), 0 = bukan zona wesel.
func _zone_sep(s: float) -> float:
	if blade_end < 0 or turnout_len <= 0.0:
		return 0.0
	var t := s if blade_end == 0 else length - s
	if t >= turnout_len:
		return 0.0
	if not draws_frog:
		return -1.0
	return 1.505 * pow(t / maxf(frog_t, 1.0), 2.0)


func _near_turnout_part(s: float) -> bool:
	if blade_end >= 0:
		var t := s if blade_end == 0 else length - s
		if t < blade_len + 1.0:
			return true
	return frog_s >= 0.0 and absf(s - frog_s) < 2.0


func _skip_rail(s: float, side: int) -> bool:
	if blade_end >= 0 and side == blade_side:
		var t := s if blade_end == 0 else length - s
		if t < blade_len:
			return true
	if frog_s >= 0.0 and side == blade_side and absf(s - frog_s) < FROG_HALF_GAP:
		return true
	return false


func _rail_piece(heads: Array[Transform3D], webs: Array[Transform3D], feet: Array[Transform3D], p: Vector3, bs: Basis, sc: Basis, lat: float) -> void:
	var base := p + bs.x * lat
	heads.append(Transform3D(sc, base + bs.y * 0.345))
	webs.append(Transform3D(sc, base + bs.y * 0.27))
	feet.append(Transform3D(sc, base + bs.y * 0.21))


func _update_blades() -> void:
	if _blade_mm.is_empty():
		return
	var m := int(ceil(blade_len / RAIL_STEP))
	for j in m:
		var seg_start := float(j) * RAIL_STEP
		var seg_len := minf(RAIL_STEP, blade_len - seg_start)
		if seg_len <= 0.001:
			continue
		var t := seg_start + seg_len * 0.5
		var s := t if blade_end == 0 else length - t
		var bs := surface_basis(s)
		var sc := Basis(bs.x, bs.y, bs.z * seg_len * 1.12)
		var gap := -float(blade_side) * BLADE_GAP * _blade_open * (1.0 - t / blade_len)
		var base := point_at(s) + bs.x * (float(blade_side) * RC + gap)
		_blade_mm[0].multimesh.set_instance_transform(j, Transform3D(sc, base + bs.y * 0.345))
		_blade_mm[1].multimesh.set_instance_transform(j, Transform3D(sc, base + bs.y * 0.27))
		_blade_mm[2].multimesh.set_instance_transform(j, Transform3D(sc, base + bs.y * 0.21))


func _check_rail(heads: Array[Transform3D], webs: Array[Transform3D], feet: Array[Transform3D]) -> void:
	var s := frog_s - 1.25
	while s <= frog_s + 1.25:
		var bs := surface_basis(s)
		var sc := Basis(bs.x, bs.y, bs.z * RAIL_STEP * 1.04)
		_rail_piece(heads, webs, feet, point_at(s), bs, sc, -float(blade_side) * CHECK_OFFSET)
		s += RAIL_STEP


func _add_frog() -> void:
	var mat := _mat(Color(0.22, 0.22, 0.25), 0.7, 0.5)
	var bs := surface_basis(frog_s)
	var pos := point_at(frog_s) + bs.y * 0.325
	_frog_plate(Transform3D(bs, pos), mat)
	var z := frog_other
	z.y = 0.0
	if z.length() > 0.01:
		z = z.normalized()
		var x := Vector3.UP.cross(z).normalized()
		_frog_plate(Transform3D(Basis(x, z.cross(x), z), pos), mat)


func _frog_plate(xf: Transform3D, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.3, 0.09, 1.4)
	mi.mesh = box
	mi.material_override = mat
	mi.transform = xf
	add_child(mi)
	_parts.append(mi)


func _make_mm(xforms: Array[Transform3D], size: Vector3, mat: Material) -> MultiMeshInstance3D:
	var box := BoxMesh.new()
	box.size = size
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = box
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	add_child(mi)
	_parts.append(mi)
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
