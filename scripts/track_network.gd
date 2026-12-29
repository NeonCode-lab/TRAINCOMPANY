class_name TrackNetwork
extends Node3D
## Jaringan rel: node dan ruas (TrackEdge). Pemain bebas menyambung rel dan membuat wesel
## (percabangan, radius minimal 90 m seperti wesel standar). Kereta memilih jalur lewat state wesel.
## Wesel punya lidah yang bergerak, jantung (frog), rel penuntun (_refresh_turnouts), kunci saat
## ada kendaraan di atasnya, dan lidah terlindas bila dilewati dari ujung cabang yang salah posisi.

signal changed
signal edge_split(old_edge: TrackEdge, first: TrackEdge, second: TrackEdge)

const MIN_RADIUS := 20.0
const MAX_GRADE := 0.04  # rel standar adhesi; tanjakan lebih curam kelak memakai rel gerigi
const MIN_LENGTH := 6.0
const SNAP_NODE := 6.0
const SNAP_EDGE := 3.0
const MAX_NODE_EDGES := 3
const TURNOUT_MIN_RADIUS := 90.0   # radius minimum cabang wesel (setara wesel standar ~#9)

var terrain: Terrain
var nodes: Array[TrackNode] = []
var edges: Array[TrackEdge] = []
var active: TrackNode
var message := ""
var is_occupied := Callable()      # (node) -> bool, diisi Fleet: ada kendaraan di atas wesel?

var _history: Array[TrackEdge] = []
var _indicators: Array[MeshInstance3D] = []
var _marker := MeshInstance3D.new()


func _ready() -> void:
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.5
	cyl.bottom_radius = 0.5
	cyl.height = 4.0
	_marker.mesh = cyl
	_marker.material_override = _glow(Color(0.2, 0.9, 1.0))
	_marker.visible = false
	add_child(_marker)


# ---------- Membangun ----------

## Ketukan pemain di mode Bangun: pilih titik awal, lalu sambungkan ke titik berikutnya.
func tap_build(p: Vector3) -> void:
	var n := _resolve(p)
	if n == null:
		return
	if active == null:
		_register(n)
		active = n
		message = "Titik awal dipilih. Ketuk tujuan berikutnya."
	elif n == active:
		finish()
		message = "Jalur selesai."
	elif _connect(active, n):
		active = n
	_update_marker()


func finish() -> void:
	active = null
	_cleanup_nodes()
	_update_marker()


func undo() -> void:
	while not _history.is_empty():
		var e: TrackEdge = _history.pop_back()
		if edges.has(e):
			active = e.a
			_remove_edge(e)
			message = "Rel terakhir dibatalkan."
			break
	_update_marker()


func clear_all() -> void:
	for e in edges:
		e.queue_free()
	edges.clear()
	nodes.clear()
	_history.clear()
	active = null
	_refresh_indicators()
	_update_marker()
	changed.emit()


## Pastikan tanah di bawah rel tetap rata setelah tanah diubah pemain.
func reflatten() -> void:
	terrain.flatten_edges(edges, true)


func node_near(p: Vector3, radius: float) -> TrackNode:
	var best: TrackNode = null
	var best_d := radius
	for n in nodes:
		var d := Vector2(n.pos.x - p.x, n.pos.z - p.z).length()
		if d <= best_d:
			best_d = d
			best = n
	return best


func _resolve(p: Vector3) -> TrackNode:
	var node := node_near(p, SNAP_NODE)
	if node != null:
		return node
	for e in edges:
		var s := e.closest_offset(p)
		var q := e.point_at(s)
		if Vector2(q.x - p.x, q.z - p.z).length() <= SNAP_EDGE:
			var split := _split(e, s)
			if split == null:
				message = "Terlalu dekat ujung rel."
			return split
	var n := TrackNode.new()
	n.pos = Vector3(p.x, terrain.height_at(p.x, p.z), p.z)
	return n


func _register(n: TrackNode) -> void:
	if not nodes.has(n):
		nodes.append(n)


## Pecah ruas di jarak s dan kembalikan node baru (calon wesel).
func _split(edge: TrackEdge, s: float) -> TrackNode:
	if s < MIN_LENGTH or edge.length - s < MIN_LENGTH:
		return null
	var n := TrackNode.new()
	n.pos = edge.point_at(s)
	var d := edge.tangent_at(s)
	d.y = 0.0
	d = d.normalized()
	var na := edge.a
	var nb := edge.b
	var e1 := TrackEdge.new()
	e1.setup(na, n, edge.out_a, -d, terrain)
	var e2 := TrackEdge.new()
	e2.setup(n, nb, d, edge.out_b, terrain)
	na.edges.erase(edge)
	nb.edges.erase(edge)
	na.edges.append(e1)
	n.edges.append(e1)
	n.edges.append(e2)
	nb.edges.append(e2)
	edges.erase(edge)
	edge.queue_free()
	edges.append(e1)
	edges.append(e2)
	add_child(e1)
	add_child(e2)
	nodes.append(n)
	edge_split.emit(edge, e1, e2)
	_refresh_indicators()
	changed.emit()
	return n


func _connect(a: TrackNode, b: TrackNode) -> bool:
	for e in a.edges:
		if e.other(a) == b:
			message = "Kedua titik sudah terhubung."
			return false
	if a.edges.size() >= MAX_NODE_EDGES or b.edges.size() >= MAX_NODE_EDGES:
		message = "Persimpangan ini sudah penuh."
		return false
	var chord := Vector3(b.pos.x - a.pos.x, 0.0, b.pos.z - a.pos.z)
	var dist := chord.length()
	if dist < MIN_LENGTH:
		message = "Rel terlalu pendek (minimum %d m)." % int(MIN_LENGTH)
		return false
	var c := chord / dist
	var ta := _pick_tangent(a, c)
	var tb := _pick_tangent(b, -c)
	if ta.kind == "blocked" or tb.kind == "blocked":
		message = "Sudut terlalu tajam. Arahkan rel searah jalur yang ada."
		return false
	var out_a := c
	var out_b := -c
	if ta.kind == "set" and tb.kind == "set":
		out_a = ta.dir
		out_b = tb.dir
	elif ta.kind == "set":
		out_a = ta.dir
		out_b = -_reflect(out_a, c)
	elif tb.kind == "set":
		out_b = tb.dir
		out_a = _reflect(-out_b, c)

	var edge := TrackEdge.new()
	edge.setup(a, b, out_a, out_b, terrain)
	var radius := edge.min_radius()
	var grade := edge.grade()
	if radius < MIN_RADIUS:
		message = "Tikungan terlalu tajam (radius %d m, minimum %d m)." % [int(radius), int(MIN_RADIUS)]
		edge.free()
		return false
	if (a.edges.size() == 2 or b.edges.size() == 2) and radius < TURNOUT_MIN_RADIUS:
		message = "Cabang wesel butuh radius minimal %d m (wesel standar), ini %d m. Ketuk titik tujuan yang lebih jauh dan searah." % [int(TURNOUT_MIN_RADIUS), int(radius)]
		edge.free()
		return false
	if grade > MAX_GRADE:
		message = "Tanjakan %.1f%% terlalu curam untuk rel standar (maksimum %.0f%%). Ubah kontur tanah atau tunggu sistem rel gerigi." % [grade * 100.0, MAX_GRADE * 100.0]
		edge.free()
		return false

	_register(a)
	_register(b)
	a.edges.append(edge)
	b.edges.append(edge)
	edges.append(edge)
	_history.append(edge)
	add_child(edge)
	terrain.flatten_edges([edge])
	var jenis := "Wesel dibuat. " if a.edges.size() == 3 or b.edges.size() == 3 else ""
	message = "%sRel %d m, kelandaian %.1f%%." % [jenis, int(edge.length), grade * 100.0]
	_refresh_indicators()
	changed.emit()
	return true


## Pilih arah keluar rel baru di sebuah node. kind: free (node baru), set (arah dipilih), blocked.
func _pick_tangent(node: TrackNode, toward: Vector3) -> Dictionary:
	if node.edges.is_empty():
		return {"kind": "free"}
	var best := Vector3.ZERO
	var best_dot := 0.25
	for e in node.edges:
		var o := e.out_at(node)
		var options: Array[Vector3] = [-o]
		if node.edges.size() == 2:
			options.append(o)
		for cand in options:
			var d := cand.dot(toward)
			if d > best_dot:
				best_dot = d
				best = cand
	if best == Vector3.ZERO:
		return {"kind": "blocked"}
	return {"kind": "set", "dir": best}


func _reflect(d: Vector3, c: Vector3) -> Vector3:
	var r := 2.0 * d.dot(c) * c - d
	r.y = 0.0
	return r.normalized()


func _remove_edge(e: TrackEdge) -> void:
	e.a.edges.erase(e)
	e.b.edges.erase(e)
	edges.erase(e)
	e.queue_free()
	_cleanup_nodes()
	_refresh_indicators()
	changed.emit()


func _cleanup_nodes() -> void:
	for n in nodes.duplicate():
		if n.edges.is_empty() and n != active:
			nodes.erase(n)


# ---------- Wesel dan routing ----------

## Dua cabang sebuah wesel, diurutkan: indeks 0 = jalur lurus, 1 = jalur belok. Kosong kalau bukan wesel.
func switch_branches(n: TrackNode) -> Array:
	if n.edges.size() != 3:
		return []
	for toe in n.edges:
		var t := toe.out_at(n)
		var rest: Array = []
		for e in n.edges:
			if e != toe:
				rest.append(e)
		if rest[0].out_at(n).dot(t) < -0.5 and rest[1].out_at(n).dot(t) < -0.5:
			var travel := -t
			rest.sort_custom(func(x, y): return _lateral(x, n, travel) < _lateral(y, n, travel))
			return rest
	return []


func tap_switch(p: Vector3) -> bool:
	var best: TrackNode = null
	var best_d := 9.0
	for n in nodes:
		if switch_branches(n).is_empty():
			continue
		var d := Vector2(n.pos.x - p.x, n.pos.z - p.z).length()
		if d <= best_d:
			best_d = d
			best = n
	if best == null:
		message = "Tidak ada wesel di dekat sini."
		return false
	if is_occupied.is_valid() and is_occupied.call(best):
		message = "Wesel terkunci: ada kendaraan di atas wesel."
		return false
	best.switch_index = 1 - best.switch_index
	_refresh_indicators()
	message = "Wesel dialihkan ke " + ("jalur lurus." if best.switch_index == 0 else "jalur belok.")
	return true


## True kalau roda masuk dari ujung cabang yang sedang ditutup lidah (wesel salah posisi).
func trailing_against(node: TrackNode, arrival: TrackEdge) -> bool:
	var br := switch_branches(node)
	if br.is_empty() or not br.has(arrival):
		return false
	return br[node.switch_index % br.size()] != arrival


func force_switch(node: TrackNode, arrival: TrackEdge) -> void:
	var br := switch_branches(node)
	node.switch_index = br.find(arrival)
	_refresh_indicators()


## Ruas berikutnya bagi kereta yang tiba di node lewat ruas arrival.
## Hasil: {edge, dir} (dir 1 = a ke b, -1 = b ke a), atau null kalau ujung jalur.
func route(node: TrackNode, arrival: TrackEdge) -> Variant:
	var travel := -arrival.out_at(node)
	var ahead: Array = []
	for e in node.edges:
		if e != arrival and e.out_at(node).dot(travel) > 0.5:
			ahead.append(e)
	if ahead.is_empty():
		return null
	ahead.sort_custom(func(x, y): return _lateral(x, node, travel) < _lateral(y, node, travel))
	var chosen: TrackEdge = ahead[node.switch_index % ahead.size()]
	return {"edge": chosen, "dir": 1 if chosen.a == node else -1}


# Simpangan samping ruas e dari garis lurus searah travel (untuk menentukan lurus vs belok).
func _lateral(e: TrackEdge, n: TrackNode, travel: Vector3) -> float:
	var s := minf(12.0, e.length * 0.5) if e.a == n else maxf(e.length - 12.0, e.length * 0.5)
	var v := e.point_at(s) - n.pos
	v.y = 0.0
	return (v - travel * v.dot(travel)).length()


# ---------- Penanda visual dan bagian wesel ----------

func _refresh_indicators() -> void:
	_refresh_turnouts()
	for m in _indicators:
		m.queue_free()
	_indicators.clear()
	for n in nodes:
		var branches := switch_branches(n)
		if branches.is_empty():
			continue
		var e: TrackEdge = branches[n.switch_index % branches.size()]
		var dir := e.out_at(n)
		var x := Vector3.UP.cross(dir).normalized()
		var y := dir.cross(x)
		var box := BoxMesh.new()
		box.size = Vector3(0.3, 0.05, 5.0)
		var mi := MeshInstance3D.new()
		mi.mesh = box
		mi.material_override = _glow(Color(1.0, 0.75, 0.1))
		mi.transform = Transform3D(Basis(x, y, dir), n.pos + Vector3.UP * 0.47 + dir * 2.5)
		add_child(mi)
		_indicators.append(mi)


func _update_marker() -> void:
	_marker.visible = active != null
	if active != null:
		_marker.position = active.pos + Vector3.UP * 2.0


func _glow(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = 1.5
	return m


# Atur lidah, jantung (frog), dan rel penuntun di setiap wesel.
func _refresh_turnouts() -> void:
	var used := {}
	for n in nodes:
		var br := switch_branches(n)
		if br.is_empty():
			continue
		var selected: TrackEdge = br[n.switch_index % br.size()]
		var s_edge: TrackEdge = br[0]
		var d_edge: TrackEdge = br[1]
		if used.has(s_edge) or used.has(d_edge):
			continue
		var frog_t := _frog_distance(s_edge, d_edge, n)
		var blen := TrackEdge.BLADE_LEN
		if frog_t > 0.0:
			blen = clampf(frog_t - 1.5, 2.0, TrackEdge.BLADE_LEN)
		for e in br:
			var o: TrackEdge = d_edge if e == s_edge else s_edge
			var end := 0 if e.a == n else 1
			var fs := -1.0
			var od := Vector3.ZERO
			if frog_t > 0.0:
				fs = frog_t if end == 0 else e.length - frog_t
				var os := frog_t if o.a == n else o.length - frog_t
				od = o.tangent_at(os)
			e.set_turnout(end, _inner_side(e, o, n), fs, e == s_edge, od, blen, frog_t)
			e.blade_target = 0.0 if e == selected else 1.0
			used[e] = true
	for e in edges:
		if not used.has(e):
			e.clear_turnout()


# Sisi (kerangka ruas e) tempat ruas o berada: rel dalam e di sisi itu menjadi lidah wesel.
func _inner_side(e: TrackEdge, o: TrackEdge, n: TrackNode) -> int:
	var se := minf(12.0, e.length * 0.5) if e.a == n else maxf(e.length - 12.0, e.length * 0.5)
	var so := minf(12.0, o.length * 0.5) if o.a == n else maxf(o.length - 12.0, o.length * 0.5)
	var x := Vector3.UP.cross(e.tangent_at(se)).normalized()
	return 1 if (o.point_at(so) - e.point_at(se)).dot(x) > 0.0 else -1


# Jarak dari node wesel ke titik tempat rel dalam kedua cabang bersilangan (jantung), atau -1.
func _frog_distance(s_edge: TrackEdge, d_edge: TrackEdge, n: TrackNode) -> float:
	var limit := minf(s_edge.length, d_edge.length) - 1.0
	var t := 1.0
	while t < limit:
		var ps := s_edge.point_at(t if s_edge.a == n else s_edge.length - t)
		var pd := d_edge.point_at(t if d_edge.a == n else d_edge.length - t)
		if Vector2(ps.x - pd.x, ps.z - pd.z).length() >= 2.0 * TrackEdge.RC:
			return t
		t += 0.25
	return -1.0
