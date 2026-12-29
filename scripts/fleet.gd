class_name Fleet
extends Node3D
## Semua rangkaian kereta: menaruh kendaraan, mengopel lewat benturan (kecepatan dan rahang kopel),
## melepas kopel (hanya saat kopel kendor), kopel putus, tabrakan menyapu (tanpa tembus), dan pemilihan rangkaian.

signal selection_changed

const CONTACT_BASE := 0.12       # jarak ujung kopel dianggap bersentuhan (m)
const COUPLE_MAX_SPEED := 2.0    # kecepatan tutup maksimum agar kopel terkunci (m/s, sekitar 7 km/j)
const RESTITUTION := 0.25
const CUT_MAX_FORCE := 20000.0   # gaya kopel maksimum agar tuas pelepas bisa diangkat (N)

var network: TrackNetwork
var consists: Array[Consist] = []
var selected: Consist
var auto_couple := true
var message := ""

var _serial := 0
var _beacon := MeshInstance3D.new()


func _ready() -> void:
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.2
	cyl.bottom_radius = 0.2
	cyl.height = 1.6
	_beacon.mesh = cyl
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.2, 0.9, 1.0)
	m.emission_enabled = true
	m.emission = Color(0.2, 0.9, 1.0)
	_beacon.material_override = m
	_beacon.visible = false
	add_child(_beacon)


## Bersihkan semua rangkaian sebelum memuat skenario/rute baru.
func clear_all() -> void:
	for c in consists:
		c.queue_free()
	consists.clear()
	selected = null
	_beacon.visible = false
	selection_changed.emit()


func _process(delta: float) -> void:
	for c in consists.duplicate():
		c.tick(delta, _travel_limit(c))
		for ev in c.events:
			message = ev
		c.events.clear()
		if c.break_at > 0 and c.break_at < c.vehicles.size():
			var k: int = c.break_at
			c.break_at = -1
			_split(c, k - 1)
			message = "Kopel putus! Gaya tarik melebihi batas."
			_sound_at("bump", c.vehicles[c.vehicles.size() - 1].rear_tip(), 3.0)
		elif c.break_at >= c.vehicles.size():
			c.break_at = -1
	_check_contacts()
	var loco: Vehicle = null
	if selected != null:
		loco = selected.first_loco()
	_beacon.visible = loco != null
	if loco != null:
		_beacon.position = loco.center + Vector3.UP * 5.6


# Jarak maksimum yang boleh ditempuh rangkaian m pada frame ini supaya tidak menembus rangkaian
# di depannya (deteksi tabrakan menyapu, aman walau frame rate rendah).
func _travel_limit(m: Consist) -> float:
	if m.vehicles.is_empty() or m.speed < 0.02:
		return INF
	var tip: Vector3 = m.front_tip()
	var h: Vector3 = m.heading()
	var best := INF
	for o in consists:
		if o == m or o.vehicles.is_empty():
			continue
		for end_pt in [o.rear_tip(), o.front_tip()]:
			var d: Vector3 = end_pt - tip
			var along: float = d.dot(h)
			if along < -0.3 or (d - h * along).length() > 2.2:
				continue
			var share := 0.5 if (o.speed > 0.02 and o.heading().dot(h) < -0.3) else 1.0
			best = minf(best, maxf(along - 0.01, 0.0) * share)
	return best


## True kalau ada badan kendaraan di zona lidah wesel (6 m dari node): wesel dikunci seperti di lapangan.
func occupies(node: TrackNode) -> bool:
	var p := Vector2(node.pos.x, node.pos.z)
	for c in consists:
		for v in c.vehicles:
			var a := Vector2(v.rear_tip().x, v.rear_tip().z)
			var b := Vector2(v.front_tip().x, v.front_tip().z)
			var ab := b - a
			var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.001), 0.0, 1.0)
			if (a + ab * t).distance_to(p) < 6.0:
				return true
	return false


# ---------- Menaruh dan mengubah rangkaian ----------

func spawn(kinds: Array, edge: TrackEdge, front_u: float, dir := 1) -> Consist:
	var c := Consist.new()
	c.network = network
	_serial += 1
	c.serial = _serial
	for k in kinds:
		var v := Vehicle.new()
		v.setup(k)
		c.add_vehicle(v)
	c.trail = [{"edge": edge, "dir": dir}]
	c.front_u = front_u
	_extend_back(c)
	add_child(c)
	consists.append(c)
	c.refresh_poses()
	if selected == null and c.has_loco():
		selected = c
	selection_changed.emit()
	return c


## Taruh satu kendaraan di rel terdekat dari titik p.
func place_vehicle(kind: int, p: Vector3) -> bool:
	var best_e: TrackEdge = null
	var best_s := 0.0
	var best_d := 4.0
	for e in network.edges:
		var s := e.closest_offset(p)
		var q := e.point_at(s)
		var d := Vector2(q.x - p.x, q.z - p.z).length()
		if d < best_d:
			best_d = d
			best_e = e
			best_s = s
	if best_e == null:
		message = "Ketuk tepat di atas rel."
		return false
	if best_s < 7.0 or best_e.length - best_s < 8.0:
		message = "Terlalu dekat ujung ruas. Pilih titik di tengah ruas."
		return false
	var spot := best_e.point_at(best_s)
	for c in consists:
		for v in c.vehicles:
			if v.center.distance_to(spot) < Vehicle.COUPLER_TIP * 2.0 + 1.0:
				message = "Sudah ada kendaraan di sana."
				return false
	spawn([kind], best_e, best_s + 6.2, 1)
	message = "%s ditaruh di rel." % Vehicle.KIND_NAMES[kind]
	return true


## Tambah kendaraan baru terkopel di belakang rangkaian c.
func add_rear(c: Consist, kind: int) -> bool:
	var v := Vehicle.new()
	v.setup(kind)
	c.add_vehicle(v)
	if not _extend_back(c):
		c.pop_vehicle()
		message = "Tidak ada rel di belakang untuk kendaraan baru."
		return false
	c.refresh_poses()
	for o in consists:
		if o == c:
			continue
		for ov in o.vehicles:
			if ov.center.distance_to(v.center) < Vehicle.COUPLER_TIP * 2.0 + 0.5:
				c.pop_vehicle()
				message = "Ada rangkaian lain di belakang. Pisahkan dulu."
				return false
	var n := c.vehicles.size()
	c.vehicles[n - 2].knuckle_open[1] = false
	v.knuckle_open[0] = false
	message = "%s ditambahkan di belakang rangkaian." % Vehicle.KIND_NAMES[kind]
	return true


func remove_last(c: Consist) -> void:
	if c == null or c.vehicles.is_empty():
		message = "Tidak ada kendaraan untuk dihapus."
		return
	c.pop_vehicle()
	if c.vehicles.is_empty():
		_remove_consist(c)
	else:
		c.vehicles[c.vehicles.size() - 1].knuckle_open[1] = true
	message = "Kendaraan terakhir dihapus."


func reverse_selected() -> void:
	if selected == null:
		message = "Belum ada rangkaian yang dikendalikan."
		return
	if selected.speed > 0.3:
		message = "Hentikan kereta dulu sebelum balik arah."
		return
	selected.throttle = 0
	selected.reverse()
	message = "Arah dibalik."


func cycle_selected() -> void:
	var list: Array[Consist] = []
	for c in consists:
		if c.has_loco():
			list.append(c)
	if list.is_empty():
		selected = null
	else:
		selected = list[(list.find(selected) + 1) % list.size()]
	selection_changed.emit()


# ---------- Lepas kopel ----------

## Angkat tuas pelepas kopel terdekat dari titik p (maksimum 9 m). Hanya bisa saat kopel kendor.
func uncouple_near(p: Vector3) -> bool:
	var best: Consist = null
	var best_i := -1
	var best_d := 9.0
	for c in consists:
		for i in c.vehicles.size() - 1:
			var tip := (c.vehicles[i].rear_tip() + c.vehicles[i + 1].front_tip()) * 0.5
			var d := Vector2(tip.x - p.x, tip.z - p.z).length()
			if d < best_d:
				best_d = d
				best = c
				best_i = i
	if best == null:
		message = "Tidak ada kopel di dekat sini. Ketuk tepat di sambungan antar kendaraan."
		return false
	if best.speed > 0.5:
		message = "Hentikan kereta dulu sebelum melepas kopel."
		return false
	var force := absf(best.vehicles[best_i + 1].coupler_force)
	if force > CUT_MAX_FORCE:
		message = "Kopel masih tegang (%d kN), tuas tidak bisa diangkat. Lepas rem agar kopel kendor." % int(force / 1000.0)
		return false
	_split(best, best_i)
	return true


# Pisahkan rangkaian c: kendaraan 0..i tetap, i+1..akhir menjadi rangkaian baru. Rahang kopel terbuka.
func _split(c: Consist, i: int) -> void:
	var nc := c.split_at(i)
	_serial += 1
	nc.serial = _serial
	add_child(nc)
	for v in nc.vehicles:
		v.reparent(nc)
	consists.append(nc)
	c.vehicles[c.vehicles.size() - 1].knuckle_open[1] = true
	nc.vehicles[0].knuckle_open[0] = true
	nc.refresh_poses()
	if selected == c and not c.has_loco() and nc.has_loco():
		selected = nc
	_sound_at("switch", c.vehicles[c.vehicles.size() - 1].rear_tip(), 2.0)
	message = "Kopel dilepas. Rangkaian terpisah: %d dan %d kendaraan." % [c.vehicles.size(), nc.vehicles.size()]
	selection_changed.emit()


# ---------- Kontak: kopel atau tabrakan ----------

func _check_contacts() -> void:
	for m in consists.duplicate():
		if not consists.has(m) or m.vehicles.is_empty() or m.speed < 0.02:
			continue
		var tip: Vector3 = m.front_tip()
		var reach: float = CONTACT_BASE + m.speed * 0.04
		for o in consists.duplicate():
			if o == m or o.vehicles.is_empty():
				continue
			var d_rear: float = tip.distance_to(o.rear_tip())
			var d_front: float = tip.distance_to(o.front_tip())
			if minf(d_rear, d_front) > reach:
				continue
			var hit_rear: bool = d_rear <= d_front
			var o_end: Vehicle = o.vehicles[o.vehicles.size() - 1] if hit_rear else o.vehicles[0]
			var same: float = m.vehicles[0].forward.dot(o_end.forward)
			var aligned: bool = absf(same) >= 0.35 and ((hit_rear and same > 0.0) or (not hit_rear and same < 0.0))
			var o_v: float = o_end.vel if hit_rear else -o_end.vel
			var closing: float = m.vehicles[0].vel - o_v
			if closing <= 0.02:
				continue
			var knuckle_ok: bool = m.vehicles[0].knuckle_open[0] or o_end.knuckle_open[1 if hit_rear else 0]
			if aligned and auto_couple and knuckle_ok and closing <= COUPLE_MAX_SPEED and (hit_rear or o.speed < 0.3):
				if not hit_rear:
					o.reverse()
				_couple(m, o, tip)
			else:
				_impact(m, o_end, hit_rear, tip, closing, knuckle_ok)
			break


# Benturan elastis sebagian (restitusi) antara kendaraan ujung kedua rangkaian.
func _impact(m: Consist, o_end: Vehicle, hit_rear: bool, tip: Vector3, closing: float, knuckle_ok: bool) -> void:
	var vm := m.vehicles[0]
	var j := (1.0 + RESTITUTION) * closing / (1.0 / vm.mass + 1.0 / o_end.mass)
	vm.vel -= j / vm.mass
	if hit_rear:
		o_end.vel += j / o_end.mass
	else:
		o_end.vel -= j / o_end.mass
	if o_end.vel < 0.0:
		o_end.vel = 0.0
	var kmh := int(closing * 3.6)
	if not auto_couple:
		message = "Menyentuh rangkaian lain (kopel otomatis mati), %d km/j." % kmh
	elif not knuckle_ok:
		message = "Rahang kopel sama-sama tertutup, tidak mengunci. Lepas kopel dulu."
	else:
		message = "Benturan %d km/j! Terlalu cepat untuk mengopel (maksimum %d km/j)." % [kmh, int(COUPLE_MAX_SPEED * 3.6)]
	_sound_at("bump", tip, clampf(closing * 0.8, -2.0, 8.0))


# back = rangkaian yang bergerak (di belakang), ahead = rangkaian di depannya (arah sama).
# Kecepatan tiap kendaraan dipertahankan; kopel menyerap selisihnya lewat kelonggaran dan pegas.
func _couple(back: Consist, ahead: Consist, at: Vector3) -> void:
	var closing := back.vehicles[0].vel - ahead.vehicles[ahead.vehicles.size() - 1].vel
	var n_ahead := ahead.vehicles.size()
	ahead.absorb(back)
	ahead.vehicles[n_ahead - 1].knuckle_open[1] = false
	ahead.vehicles[n_ahead].knuckle_open[0] = false
	consists.erase(back)
	if selected == back:
		selected = ahead
	back.queue_free()
	_extend_back(ahead)
	ahead.refresh_poses()
	_sound_at("couple", at, 3.0)
	message = "Terkopel pada %.1f km/j. Rangkaian sekarang %d kendaraan." % [closing * 3.6, ahead.vehicles.size()]
	selection_changed.emit()


# ---------- Menyesuaikan dengan perubahan rel ----------

func on_edge_split(old: TrackEdge, e1: TrackEdge, e2: TrackEdge) -> void:
	for c in consists:
		c.remap_split(old, e1, e2)


## Hapus rangkaian yang trail-nya memakai rel yang sudah dibongkar.
func validate() -> void:
	for c in consists.duplicate():
		for seg in c.trail:
			if not network.edges.has(seg.edge):
				_remove_consist(c)
				message = "Rangkaian dihapus karena rel di bawahnya dibongkar."
				break


func _remove_consist(c: Consist) -> void:
	consists.erase(c)
	c.queue_free()
	if selected == c:
		selected = null
		for o in consists:
			if o.has_loco():
				selected = o
				break
	selection_changed.emit()


# Pastikan trail cukup panjang ke belakang untuk semua kendaraan (menelusuri rel di belakang).
func _extend_back(c: Consist) -> bool:
	var needed := c.rear_distance() + 6.0
	var covered := c.front_u
	for i in c.trail.size() - 1:
		var s: Dictionary = c.trail[i]
		var se: TrackEdge = s.edge
		covered += se.length
	var guard := 0
	while covered < needed and guard < 40:
		guard += 1
		var first: Dictionary = c.trail[0]
		var e: TrackEdge = first.edge
		var entry: TrackNode = e.a if int(first.dir) > 0 else e.b
		var prev = network.route(entry, e)
		if prev == null:
			break
		c.trail.push_front({"edge": prev.edge, "dir": -int(prev.dir)})
		var pe: TrackEdge = prev.edge
		covered += pe.length
	return covered >= c.rear_distance()


func _sound_at(sound_name: String, pos: Vector3, db: float) -> void:
	var p := AudioStreamPlayer3D.new()
	p.stream = SfxCoupling.get_sound(sound_name)
	p.unit_size = 12.0
	p.max_distance = 300.0
	p.volume_db = db
	add_child(p)
	p.position = pos
	p.finished.connect(p.queue_free)
	p.play()
