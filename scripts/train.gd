class_name Train
extends Node3D
## Kereta: badan + dua bogie. Bogie depan menyusuri jaringan rel (memilih jalur di wesel),
## bogie belakang mengikuti jejak ruas yang sudah dilewati. Lengkap dengan suara.

const BOGIE_SPACING := 10.0
const WHEEL_RADIUS := 0.46
const AXLE_SPACING := 2.4
const HALF_GAUGE := 0.7175
const WHEEL_CENTER_Y := 0.37 + WHEEL_RADIUS  # puncak rel + jari-jari roda
const MAX_SPEED := 22.0                      # m/s
const JOINT_SPACING := 12.0                  # jarak sambungan rel (m)

var network: TrackNetwork
var trail: Array = []   # ruas yang dilewati: {edge, dir}, yang terakhir = ruas bogie depan
var front_u := 0.0      # jarak bogie depan dari titik masuk ruas terakhir (m)
var speed := 0.0
var running := false
var bogies: Array[Node3D] = []

var _body := Node3D.new()
var _wheelsets: Array[Node3D] = []
var _axle_offsets: Array[float] = []
var _clack_players: Array[AudioStreamPlayer3D] = []
var _odometer := 0.0
var _roll: AudioStreamPlayer3D
var _engine: AudioStreamPlayer3D
var _squeal: AudioStreamPlayer3D
var _horn: AudioStreamPlayer3D


func _ready() -> void:
	_build_body()
	for i in 2:
		var bogie := _build_bogie(0.0 if i == 0 else -BOGIE_SPACING)
		bogies.append(bogie)
		add_child(bogie)
	add_child(_body)
	_roll = _make_audio("rumble", true)
	_engine = _make_audio("engine", true)
	_squeal = _make_audio("squeal", true)
	_horn = _make_audio("horn", false)
	_horn.max_distance = 600.0
	visible = false


func toggle() -> void:
	if running:
		running = false
	else:
		running = not trail.is_empty()


func honk() -> void:
	if not _horn.playing:
		_horn.volume_db = 2.0
		_horn.play()


## Dipanggil saat jaringan berubah: kalau ruas yang ditempati hilang, kereta ditaruh ulang.
func validate() -> void:
	for seg in trail:
		if not network.edges.has(seg.edge):
			trail.clear()
			front_u = 0.0
			speed = 0.0
			running = false
			return


## Balik arah: bogie belakang menjadi depan.
func reverse() -> void:
	if trail.is_empty():
		return
	var rb := _behind(BOGIE_SPACING)
	var rev: Array = []
	for i in range(trail.size() - 1, int(rb.idx) - 1, -1):
		var seg: Dictionary = trail[i]
		rev.append({"edge": seg.edge, "dir": -int(seg.dir)})
	var rear_seg: Dictionary = trail[int(rb.idx)]
	var e: TrackEdge = rear_seg.edge
	trail = rev
	front_u = e.length - float(rb.u)


func _process(delta: float) -> void:
	if network == null:
		return
	if trail.is_empty():
		_try_place()
	visible = not trail.is_empty()
	if not visible:
		_update_audio(false, 0.0)
		return
	if running:
		speed = move_toward(speed, MAX_SPEED, 2.5 * delta)
	else:
		speed = move_toward(speed, 0.0, 5.0 * delta)
	var step := speed * delta
	_advance(step)
	for w in _wheelsets:
		w.rotation.x = fposmod(w.rotation.x + step / WHEEL_RADIUS, TAU)
	_place_all()
	_update_audio(true, step)


func _try_place() -> void:
	for e in network.edges:
		if e.length >= BOGIE_SPACING + 3.0:
			trail = [{"edge": e, "dir": 1}]
			front_u = BOGIE_SPACING + 2.0
			speed = 0.0
			running = false
			return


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
		if trail.size() > 6:
			trail.pop_front()
		seg = nxt
		edge = nxt.edge
		front_u = over


# Lokasi titik sejauh dist di belakang bogie depan: {idx: indeks trail, u: jarak di ruas itu}.
func _behind(dist: float) -> Dictionary:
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


func _pose(seg: Dictionary, u: float) -> Transform3D:
	var edge: TrackEdge = seg.edge
	var dir := int(seg.dir)
	var s := u if dir > 0 else edge.length - u
	var z := edge.tangent_at(s) * float(dir)
	var x := Vector3.UP.cross(z).normalized()
	var y := z.cross(x)
	return Transform3D(Basis(x, y, z), edge.point_at(s))


func _place_all() -> void:
	var front_pose := _pose(trail.back(), front_u)
	var rb := _behind(BOGIE_SPACING)
	var rear_pose := _pose(trail[int(rb.idx)], float(rb.u))
	bogies[0].transform = front_pose
	bogies[1].transform = rear_pose
	var pf := front_pose.origin
	var pr := rear_pose.origin
	if pf.distance_to(pr) < 0.5:
		_body.transform = front_pose
		return
	var z := (pf - pr).normalized()
	var x := Vector3.UP.cross(z).normalized()
	var y := z.cross(x)
	_body.transform = Transform3D(Basis(x, y, z), (pf + pr) * 0.5)


# ---------- Suara ----------

func _update_audio(on: bool, step: float) -> void:
	if not on:
		_roll.volume_db = -80.0
		_engine.volume_db = -80.0
		_squeal.volume_db = -80.0
		return
	var f := clampf(speed / MAX_SPEED, 0.0, 1.0)
	if speed > 0.2:
		_roll.volume_db = linear_to_db(maxf(f, 0.0001)) * 0.5 - 4.0
	else:
		_roll.volume_db = -80.0
	_roll.pitch_scale = 0.7 + f * 0.9
	_engine.volume_db = -14.0 + 10.0 * f
	_engine.pitch_scale = 0.7 + f * 1.1 + (0.15 if running else 0.0)

	var turn := acos(clampf(bogies[0].basis.z.dot(bogies[1].basis.z), -1.0, 1.0))
	var curvature := turn / BOGIE_SPACING
	var q := clampf((curvature - 0.012) / 0.03, 0.0, 1.0) * clampf(speed / 8.0, 0.0, 1.0)
	if q > 0.02:
		_squeal.volume_db = linear_to_db(q * 0.5) - 3.0
	else:
		_squeal.volume_db = -80.0

	if step > 0.0001:
		for k in _wheelsets.size():
			var off := _axle_offsets[k]
			var before := fposmod(_odometer + off, JOINT_SPACING)
			var after := fposmod(_odometer + step + off, JOINT_SPACING)
			if after < before:
				_play_clack(k)
		_odometer += step


func _play_clack(k: int) -> void:
	var p := _clack_players[k]
	p.stream = Sfx.get_sound("clack_a" if randi() % 2 == 0 else "clack_b")
	p.pitch_scale = randf_range(0.92, 1.08)
	p.volume_db = -14.0 + 12.0 * clampf(speed / MAX_SPEED, 0.0, 1.0)
	p.play()


func _make_audio(sound_name: String, loop: bool) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.stream = Sfx.get_sound(sound_name)
	p.unit_size = 14.0
	p.max_distance = 300.0
	p.volume_db = -80.0
	_body.add_child(p)
	if loop:
		p.play()
	return p


# ---------- Model ----------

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


func _build_bogie(offset: float) -> Node3D:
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
		_axle_offsets.append(offset + sz * AXLE_SPACING)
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
