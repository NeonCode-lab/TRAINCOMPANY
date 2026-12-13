class_name Consist
extends Node3D
## Satu rangkaian: lokomotif dan/atau gerbong yang terkopel. Bogie depan kendaraan pertama
## menyusuri jaringan rel (memilih jalur di wesel); kendaraan lain mengikuti jejak (trail)
## dengan jarak tetap.

const PITCH := 16.0       # jarak antar bogie depan kendaraan berurutan (m)
const MAX_SPEED := 22.0   # m/s

var network: TrackNetwork
var vehicles: Array[Vehicle] = []
var trail: Array = []     # ruas yang dilewati: {edge, dir}; yang terakhir = ruas bogie depan
var front_u := 0.0        # jarak bogie depan dari titik masuk ruas terakhir (m)
var speed := 0.0
var max_speed := MAX_SPEED  # batas kecepatan pilihan pemain (langsir/sedang/cepat)
var running := false
var serial := 0
var ignore: Consist       # pasangan yang baru dipisah: abaikan kontak sebentar
var ignore_time := 0.0

var _odometer := 0.0
var _roll: AudioStreamPlayer3D
var _engine: AudioStreamPlayer3D
var _squeal: AudioStreamPlayer3D
var _horn: AudioStreamPlayer3D


func _ready() -> void:
	_roll = _make_audio("rumble", true)
	_engine = _make_audio("engine", true)
	_squeal = _make_audio("squeal", true)
	_horn = _make_audio("horn", false)
	_horn.max_distance = 600.0


func add_vehicle(v: Vehicle) -> void:
	vehicles.append(v)
	add_child(v)


## Jarak dari bogie depan kendaraan pertama sampai bogie belakang kendaraan terakhir.
func rear_distance() -> float:
	return (vehicles.size() - 1) * PITCH + Vehicle.BOGIE_SPACING


func heading() -> Vector3:
	return vehicles[0].forward


func front_tip() -> Vector3:
	return vehicles[0].front_tip()


func rear_tip() -> Vector3:
	return vehicles[vehicles.size() - 1].rear_tip()


func first_loco() -> Vehicle:
	for v in vehicles:
		if v.kind == Vehicle.Kind.LOCO:
			return v
	return null


func has_loco() -> bool:
	return first_loco() != null


func all_bogies() -> Array[Node3D]:
	var out: Array[Node3D] = []
	for v in vehicles:
		out.append(v.bogies[0])
		out.append(v.bogies[1])
	return out


func toggle() -> void:
	if running:
		running = false
	elif has_loco():
		running = true


func honk() -> void:
	var loco := first_loco()
	if loco == null or _horn.playing:
		return
	_horn.position = loco.center
	_horn.volume_db = 2.0
	_horn.play()


## Balik arah: kendaraan paling belakang menjadi paling depan.
func reverse() -> void:
	if trail.is_empty() or vehicles.is_empty():
		return
	var loc := _locate(rear_distance())
	var idx := int(loc.idx)
	var rev: Array = []
	for i in range(trail.size() - 1, idx - 1, -1):
		var seg: Dictionary = trail[i]
		rev.append({"edge": seg.edge, "dir": -int(seg.dir)})
	var rear_seg: Dictionary = trail[idx]
	var e: TrackEdge = rear_seg.edge
	trail = rev
	front_u = e.length - float(loc.u)
	vehicles.reverse()
	for v in vehicles:
		v.flipped = not v.flipped
	refresh_poses()


## Dipanggil saat sebuah ruas dipecah jadi dua: ganti ruas lama di trail dengan dua ruas baru.
func remap_split(old: TrackEdge, e1: TrackEdge, e2: TrackEdge) -> void:
	var out: Array = []
	var last_index := trail.size() - 1
	for i in trail.size():
		var seg: Dictionary = trail[i]
		if seg.edge != old:
			out.append(seg)
			continue
		var dir := int(seg.dir)
		var first: TrackEdge = e1 if dir > 0 else e2
		var second: TrackEdge = e2 if dir > 0 else e1
		out.append({"edge": first, "dir": dir})
		if i != last_index or front_u >= first.length:
			out.append({"edge": second, "dir": dir})
			if i == last_index:
				front_u = maxf(front_u - first.length, 0.0)
	trail = out


func tick(delta: float) -> void:
	if trail.is_empty() or vehicles.is_empty():
		return
	ignore_time = maxf(ignore_time - delta, 0.0)
	var loco := has_loco()
	if not loco:
		running = false
	if running:
		var accel := 2.5 / (1.0 + 0.12 * (vehicles.size() - 1))
		if speed > max_speed:
			speed = move_toward(speed, max_speed, 5.0 * delta)
		else:
			speed = move_toward(speed, max_speed, accel * delta)
	else:
		speed = move_toward(speed, 0.0, 5.0 * delta)
	var step := speed * delta
	_advance(step)
	for v in vehicles:
		v.spin(step)
	refresh_poses()
	_update_audio(step)


func refresh_poses() -> void:
	if trail.is_empty():
		return
	for i in vehicles.size():
		var d := i * PITCH
		vehicles[i].apply(_pose_behind(d), _pose_behind(d + Vehicle.BOGIE_SPACING))


func _advance(step: float) -> void:
	front_u += step
	var seg: Dictionary = trail.back()
	var edge: TrackEdge = seg.edge
	while front_u >= edge.length:
		var over := front_u - edge.length
		var node: TrackNode = edge.b if int(seg.dir) > 0 else edge.a
		var nxt = network.route(node, edge)
		if nxt == null:
			front_u = edge.length
			speed = 0.0
			running = false
			return
		trail.append(nxt)
		seg = nxt
		edge = nxt.edge
		front_u = over
		_prune()


# Buang ruas lama yang tidak lagi dibutuhkan untuk menempatkan kendaraan.
func _prune() -> void:
	var needed := rear_distance() + 6.0
	var covered := front_u
	var idx := trail.size() - 1
	while covered < needed and idx > 0:
		idx -= 1
		var s: Dictionary = trail[idx]
		var e: TrackEdge = s.edge
		covered += e.length
	if idx > 0:
		trail = trail.slice(idx)


# Titik sejauh dist di belakang bogie depan: {idx: indeks trail, u: jarak di ruas itu}.
func locate(dist: float) -> Dictionary:
	return _locate(dist)


func _locate(dist: float) -> Dictionary:
	var idx := trail.size() - 1
	var u := front_u
	var remaining := dist
	while remaining > u and idx > 0:
		remaining -= u
		idx -= 1
		var seg: Dictionary = trail[idx]
		var e: TrackEdge = seg.edge
		u = e.length
	return {"idx": idx, "u": maxf(u - remaining, 0.0)}


func _pose_behind(dist: float) -> Transform3D:
	var loc := _locate(dist)
	var seg: Dictionary = trail[int(loc.idx)]
	var edge: TrackEdge = seg.edge
	var dir := int(seg.dir)
	var u := float(loc.u)
	var s := u if dir > 0 else edge.length - u
	var z := edge.tangent_at(s) * float(dir)
	var x := Vector3.UP.cross(z).normalized()
	var y := z.cross(x)
	return Transform3D(Basis(x, y, z), edge.point_at(s))


# ---------- Suara ----------

func _update_audio(step: float) -> void:
	var f := clampf(speed / MAX_SPEED, 0.0, 1.0)
	var lead := vehicles[0]
	_roll.position = lead.center
	_squeal.position = lead.center
	if speed > 0.2:
		_roll.volume_db = linear_to_db(maxf(f, 0.0001)) * 0.5 - 4.0 + minf(float(vehicles.size()), 8.0) * 0.4
	else:
		_roll.volume_db = -80.0
	_roll.pitch_scale = 0.7 + f * 0.9

	var loco := first_loco()
	if loco != null:
		_engine.position = loco.center
		_engine.volume_db = -14.0 + 10.0 * f
		_engine.pitch_scale = 0.7 + f * 1.1 + (0.15 if running else 0.0)
	else:
		_engine.volume_db = -80.0

	var turn := acos(clampf(lead.bogies[0].basis.z.dot(lead.bogies[1].basis.z), -1.0, 1.0))
	var curvature := turn / Vehicle.BOGIE_SPACING
	var q := clampf((curvature - 0.012) / 0.03, 0.0, 1.0) * clampf(speed / 8.0, 0.0, 1.0)
	if q > 0.02:
		_squeal.volume_db = linear_to_db(q * 0.5) - 3.0
	else:
		_squeal.volume_db = -80.0

	if step > 0.0001:
		for i in vehicles.size():
			vehicles[i].do_clacks(_odometer, step, -float(i) * PITCH, f)
		_odometer += step


func _make_audio(sound_name: String, loop: bool) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.stream = Sfx.get_sound(sound_name)
	p.unit_size = 14.0
	p.max_distance = 300.0
	p.volume_db = -80.0
	add_child(p)
	if loop:
		p.play()
	return p
