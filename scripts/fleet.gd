class_name Fleet
extends Node3D
## Semua rangkaian kereta: menaruh kendaraan, mengopel otomatis saat bertemu, melepas kopel,
## memilih rangkaian yang dikendalikan, dan menyesuaikan diri saat rel berubah.

signal selection_changed

const CONTACT_DIST := 1.2        # jarak ujung kopel dianggap bersentuhan (m)
const COUPLE_MAX_SPEED := 4.0    # kecepatan maksimum agar kopel menyambung (m/s)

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


func _process(delta: float) -> void:
	for c in consists.duplicate():
		c.tick(delta)
	_check_contacts()
	var loco: Vehicle = null
	if selected != null:
		loco = selected.first_loco()
	_beacon.visible = loco != null
	if loco != null:
		_beacon.position = loco.center + Vector3.UP * 5.6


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
	if best_s < 6.0 or best_e.length - best_s < 6.0:
		message = "Terlalu dekat ujung ruas. Pilih titik di tengah ruas."
		return false
	var spot := best_e.point_at(best_s)
	for c in consists:
		for v in c.vehicles:
			if v.center.distance_to(spot) < Vehicle.COUPLER_TIP * 2.0 + 1.0:
				message = "Sudah ada kendaraan di sana."
				return false
	spawn([kind], best_e, best_s + Vehicle.BOGIE_HALF, 1)
	message = "%s ditaruh di rel." % Vehicle.KIND_NAMES[kind]
	return true


## Tambah kendaraan baru terkopel di belakang rangkaian c.
func add_rear(c: Consist, kind: int) -> bool:
	var v := Vehicle.new()
	v.setup(kind)
	c.add_vehicle(v)
	if not _extend_back(c):
		_discard_last(c)
		message = "Tidak ada rel di belakang untuk kendaraan baru."
		return false
	c.refresh_poses()
	for o in consists:
		if o == c:
			continue
		for ov in o.vehicles:
			if ov.center.distance_to(v.center) < Vehicle.COUPLER_TIP * 2.0 + 0.5:
				_discard_last(c)
				message = "Ada rangkaian lain di belakang. Pisahkan dulu."
				return false
	message = "%s ditambahkan di belakang rangkaian." % Vehicle.KIND_NAMES[kind]
	return true


func remove_last(c: Consist) -> void:
	if c == null or c.vehicles.is_empty():
		message = "Tidak ada kendaraan untuk dihapus."
		return
	_discard_last(c)
	if c.vehicles.is_empty():
		_remove_consist(c)
	message = "Kendaraan terakhir dihapus."


func _discard_last(c: Consist) -> void:
	var v: Vehicle = c.vehicles.pop_back()
	v.queue_free()


func reverse_selected() -> void:
	if selected == null:
		message = "Belum ada rangkaian yang dikendalikan."
		return
	if selected.speed > 0.5:
		message = "Hentikan kereta dulu sebelum balik arah."
		return
	selected.running = false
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

## Lepas kopel terdekat dari titik p (maksimum 9 m).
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
	_split(best, best_i)
	return true


# Pisahkan rangkaian c: kendaraan 0..i tetap, i+1..akhir menjadi rangkaian baru.
func _split(c: Consist, i: int) -> void:
	var loc := c.locate((i + 1) * Consist.PITCH)
	var nc := Consist.new()
	nc.network = network
	_serial += 1
	nc.serial = _serial
	var moved: Array[Vehicle] = []
	for j in range(i + 1, c.vehicles.size()):
		moved.append(c.vehicles[j])
	for v in moved:
		c.vehicles.erase(v)
		nc.vehicles.append(v)
	for k in range(int(loc.idx) + 1):
		var s: Dictionary = c.trail[k]
		nc.trail.append({"edge": s.edge, "dir": s.dir})
	nc.front_u = float(loc.u)
	add_child(nc)
	for v in moved:
		v.reparent(nc)
	consists.append(nc)
	c.ignore = nc
	nc.ignore = c
	c.ignore_time = 3.0
	nc.ignore_time = 3.0
	nc.speed = 0.0
	nc.running = false
	nc.refresh_poses()
	if selected == c and not c.has_loco() and nc.has_loco():
		selected = nc
	_sound_at("switch", c.vehicles[c.vehicles.size() - 1].rear_tip(), 2.0)
	message = "Kopel dilepas. Rangkaian terpisah: %d dan %d kendaraan." % [c.vehicles.size(), nc.vehicles.size()]
	selection_changed.emit()


# ---------- Kontak dan kopel otomatis ----------

func _check_contacts() -> void:
	for m in consists.duplicate():
		if not consists.has(m) or m.speed < 0.05 or m.vehicles.is_empty():
			continue
		var tip: Vector3 = m.front_tip()
		for o in consists.duplicate():
			if o == m or o.vehicles.is_empty():
				continue
			if m.ignore == o and m.ignore_time > 0.0:
				continue
			var d_rear: float = tip.distance_to(o.rear_tip())
			var d_front: float = tip.distance_to(o.front_tip())
			if minf(d_rear, d_front) > CONTACT_DIST:
				continue
			# Arah dibandingkan dengan kendaraan di ujung yang bersentuhan (rel bisa melengkung).
			var hit_rear: bool = d_rear <= d_front
			var o_end: Vehicle = o.vehicles[o.vehicles.size() - 1] if hit_rear else o.vehicles[0]
			var same: float = m.vehicles[0].forward.dot(o_end.forward)
			if absf(same) < 0.5 or (hit_rear and same < 0.0) or (not hit_rear and same > 0.0):
				continue
			if auto_couple and m.speed <= COUPLE_MAX_SPEED and o.speed < 0.5:
				if not hit_rear:
					o.reverse()
				_couple(m, o, tip)
			else:
				message = "Tabrakan! Kecepatan terlalu tinggi untuk mengopel." if auto_couple else "Menyentuh rangkaian lain (kopel otomatis mati)."
				m.speed = 0.0
				m.running = false
				_sound_at("bump", tip, 2.0)
			break


# back = rangkaian yang bergerak (di belakang), ahead = rangkaian di depannya (arah sama).
func _couple(back: Consist, ahead: Consist, at: Vector3) -> void:
	var last: Dictionary = back.trail.back()
	var k := -1
	for i in ahead.trail.size():
		var s: Dictionary = ahead.trail[i]
		if s.edge == last.edge and int(s.dir) == int(last.dir):
			k = i
			break
	if k >= 0:
		var merged: Array = []
		for i in back.trail.size() - 1:
			merged.append(back.trail[i])
		for i in range(k, ahead.trail.size()):
			merged.append(ahead.trail[i])
		ahead.trail = merged
	var na := ahead.vehicles.size()
	var nb := back.vehicles.size()
	ahead.speed = (ahead.speed * na + back.speed * nb) / float(na + nb)
	ahead.running = ahead.running or back.running
	for v in back.vehicles:
		ahead.vehicles.append(v)
		v.reparent(ahead)
	back.vehicles.clear()
	consists.erase(back)
	if selected == back:
		selected = ahead
	back.queue_free()
	ahead.ignore = null
	_extend_back(ahead)
	ahead.refresh_poses()
	_sound_at("couple", at, 3.0)
	message = "Terkopel! Rangkaian sekarang %d kendaraan." % ahead.vehicles.size()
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
