class_name Consist
extends Node3D
## Satu rangkaian kendaraan terkopel. Gandar depan kendaraan pertama menyusuri jaringan rel
## (memilih jalur di wesel); kendaraan lain mengikuti jejak (trail). Tiap kendaraan punya
## kecepatan sendiri; gaya antar kendaraan lewat kopel (kelonggaran + pegas + peredam).

const PITCH := 16.0            # jarak nominal antar gandar depan kendaraan berurutan (m)
const SUBSTEPS := 4
const G := 9.81
const COUPLER_K := 3.0e6       # kekakuan kopel (N/m)
const SLACK := 0.06            # kelonggaran bebas ke tiap arah (m)
const BREAK_FORCE := 1.1e6     # gaya tarik yang memutus kopel (N)
const SERVICE_DECEL := 0.75    # perlambatan rem dinas penuh dasar (m/s^2)
const EMERGENCY_DECEL := 1.1
const MAX_SPEED := 22.0
const BUFFER_TRAVEL := 0.20    # langkah kopel sebelum penyangga (bumper) saling menekan keras (m)
const BUFFER_K := 3.0e7        # kekakuan penyangga (N/m)
const HAND_BRAKE := 0.02       # rem tangan menahan sampai 2% (x berat)
const CLIMB_TIME := 0.25       # lama L/V di atas batas Nadal sebelum flens memanjat (s)
const LIFT_TIME := 0.35         # lama roda terangkat sebelum kendaraan terguling (s)

var network: TrackNetwork
var vehicles: Array[Vehicle] = []
var trail: Array = []          # ruas yang dilewati: {edge, dir}; yang terakhir = ruas gandar depan
var front_u := 0.0             # jarak gandar depan dari titik masuk ruas terakhir (m)
var throttle := 0              # posisi tuas gas 0..8
var brake_cmd := 0.0           # tuas rem 0..1
var emergency := false
var max_speed := MAX_SPEED     # pembatas kecepatan (governor)
var serial := 0
var derail_time := 0.0
var break_at := -1
var events: Array[String] = []
var hud := {"tractive": 0.0, "coupler": 0.0, "grade": 0.0, "radius": 0.0, "lat": 0.0, "slip": false, "lv": 0.0, "limit": 1.2, "unload": 0.0, "a_u": 0.0, "risk_radius": 0.0, "risk_vehicle": "rangkaian"}

var speed: float:
	get:
		return vehicles[0].vel if not vehicles.is_empty() else 0.0
	set(value):
		for v in vehicles:
			v.vel = value

var _f := PackedFloat32Array()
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


func pop_vehicle() -> void:
	var v: Vehicle = vehicles.pop_back()
	v.queue_free()


func lead_offset(i: int) -> float:
	var d := i * PITCH
	for j in range(1, i + 1):
		d += vehicles[j].ext
	return d


func rear_distance() -> float:
	return lead_offset(vehicles.size() - 1) + Vehicle.AX_FROM_LEAD[3]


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


func total_mass() -> float:
	var m := 0.0
	for v in vehicles:
		m += v.mass
	return m


func all_bogies() -> Array[Node3D]:
	var out: Array[Node3D] = []
	for v in vehicles:
		out.append(v.bogies[0])
		out.append(v.bogies[1])
	return out


func honk() -> void:
	var loco := first_loco()
	if loco == null or _horn.playing:
		return
	_horn.position = loco.center
	_horn.volume_db = 2.0
	_horn.play()


# ---------- Penggabungan, pemisahan, balik arah ----------

## Pisahkan: kendaraan 0..i tetap, i+1.. dikembalikan sebagai rangkaian baru (belum masuk tree).
func split_at(i: int) -> Consist:
	var loc := _locate(lead_offset(i + 1))
	var nc := Consist.new()
	nc.network = network
	for j in range(i + 1, vehicles.size()):
		nc.vehicles.append(vehicles[j])
	vehicles.resize(i + 1)
	for k in range(int(loc.idx) + 1):
		var s: Dictionary = trail[k]
		nc.trail.append({"edge": s.edge, "dir": s.dir})
	nc.front_u = float(loc.u)
	nc.vehicles[0].ext = 0.0
	nc.max_speed = max_speed
	return nc


## Gabungkan rangkaian back (di belakang, searah) ke belakang rangkaian ini.
func absorb(back: Consist) -> void:
	var last: Dictionary = back.trail.back()
	var k := -1
	for i in trail.size():
		var s: Dictionary = trail[i]
		if s.edge == last.edge and int(s.dir) == int(last.dir):
			k = i
			break
	if k >= 0:
		var merged: Array = []
		for i in back.trail.size() - 1:
			merged.append(back.trail[i])
		for i in range(k, trail.size()):
			merged.append(trail[i])
		trail = merged
	if back.has_loco():
		throttle = back.throttle
		brake_cmd = back.brake_cmd
		emergency = back.emergency
		max_speed = back.max_speed
	back.vehicles[0].ext = 0.0
	for v in back.vehicles:
		vehicles.append(v)
		v.reparent(self)
	back.vehicles.clear()


## Balik arah (kereta harus berhenti): kendaraan paling belakang menjadi paling depan.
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
	var exts: Array[float] = []
	for v in vehicles:
		exts.append(v.ext)
	vehicles.reverse()
	var n := vehicles.size()
	for j in n:
		var v := vehicles[j]
		v.flipped = not v.flipped
		v.vel = 0.0
		var t: bool = v.knuckle_open[0]
		v.knuckle_open[0] = v.knuckle_open[1]
		v.knuckle_open[1] = t
		v.ext = exts[n - j] if j > 0 else 0.0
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


# ---------- Simulasi ----------

func tick(delta: float, max_travel := INF) -> void:
	if trail.is_empty() or vehicles.is_empty():
		return
	derail_time = maxf(derail_time - delta, 0.0)
	if derail_time <= 0.0:
		for v in vehicles:
			v.derail_mode = 0
	var loco_here := has_loco()
	if not loco_here:
		throttle = 0
	for v in vehicles:
		v.handbrake = not loco_here
	_update_brakes(delta)
	var h := delta / SUBSTEPS
	var moved := 0.0
	for _s in SUBSTEPS:
		moved += _substep(h)
	if moved > max_travel:
		moved = max_travel
		vehicles[0].vel = minf(vehicles[0].vel, max_travel / maxf(delta, 0.0001))
	_advance(moved)
	for v in vehicles:
		v.odo += v.vel * delta
		v.spin(v.vel * delta, v.slip if v.kind == Vehicle.Kind.LOCO else 0.0)
	refresh_poses()
	_check_derail(delta)
	_update_hud()
	_update_audio(delta)


func _update_brakes(delta: float) -> void:
	var target := 1.0 if emergency else brake_cmd
	if speed > max_speed + 0.6:
		target = maxf(target, 0.3)
	for i in vehicles.size():
		var v := vehicles[i]
		var tau := (0.6 + 0.02 * i) if emergency else ((1.2 + 0.04 * i) if target > v.brake else 3.5)
		v.brake = move_toward(v.brake, target, delta / tau)


func _substep(h: float) -> float:
	var n := vehicles.size()
	_f.resize(n)
	for i in n:
		_f[i] = 0.0
	for k in range(1, n):
		var cf := _coupler_force(k)
		vehicles[k].coupler_force = cf
		_f[k - 1] -= cf
		_f[k] += cf
		if cf > BREAK_FORCE and break_at < 0:
			break_at = k
	for i in n:
		var veh := vehicles[i]
		var m := veh.mass
		var v := veh.vel
		var trac := _traction(veh, maxf(v, 0.0))
		var grav := -m * G * veh.forward.y
		if throttle == 0 and absf(v) < 0.15:
			grav -= clampf(grav, -m * G * 0.02, m * G * 0.02)   # rem tangan menahan gaya berat sampai 2%
		var f_drive := _f[i] + trac + grav
		var f_stop := _resist(i, absf(v)) + veh.brake * (EMERGENCY_DECEL if emergency else SERVICE_DECEL * veh.brake_factor) * m
		if veh.handbrake:
			f_stop += HAND_BRAKE * m * G
		if absf(v) <= 0.001:
			# diam: gesekan statis menahan sampai gaya penggerak melebihinya (bisa ke dua arah)
			if absf(f_drive) > f_stop:
				v += signf(f_drive) * (absf(f_drive) - f_stop) / m * h
		else:
			var dirn := signf(v)
			v += (f_drive - dirn * f_stop) / m * h
			if signf(v) != dirn:
				v = 0.0
		if i == 0 and v < 0.0:
			v = 0.0    # gandar depan rangkaian tidak mundur (tidak ada rel lampau yang disimpan)
		veh.vel = v
	for k in range(1, n):
		vehicles[k].ext += (vehicles[k - 1].vel - vehicles[k].vel) * h
	return vehicles[0].vel * h


func _coupler_force(k: int) -> float:
	var a := vehicles[k - 1]
	var b := vehicles[k]
	var e := b.ext
	var rate := a.vel - b.vel
	var mred := a.mass * b.mass / (a.mass + b.mass)
	var c := 2.0 * 0.35 * sqrt(COUPLER_K * mred)
	# Gigi tarik gesek: peredaman 3x lebih besar saat melepas beban (histeresis, menyerap energi).
	if e > SLACK:
		var cc := c if rate > 0.0 else c * 3.0
		return maxf(COUPLER_K * (e - SLACK) + cc * rate, 0.0)
	if e < -SLACK:
		var cc := c if rate < 0.0 else c * 3.0
		var spring := COUPLER_K * (e + SLACK)
		if e < -(SLACK + BUFFER_TRAVEL):
			spring += BUFFER_K * (e + SLACK + BUFFER_TRAVEL)    # penyangga: tubuh kendaraan tidak saling menembus
		return minf(spring + cc * rate, 0.0)
	return 0.0


func _traction(veh: Vehicle, v: float) -> float:
	if veh.kind != Vehicle.Kind.LOCO or derail_time > 0.0:
		return 0.0
	var thr := float(throttle) / 8.0
	if v >= max_speed:
		thr = 0.0
	var demand := minf(veh.max_tractive_effort_n, veh.engine_power_w / maxf(v, 0.5)) * thr
	var limit := WheelRail.adhesion(veh.wheel_adhesion_factor) / (1.0 + 0.02 * v) * veh.mass * G    # adhesi turun terhadap kecepatan
	if demand > limit:
		veh.slip = minf((demand / limit - 1.0) * 0.6 + 0.1, 0.7)
		return limit * 0.75
	veh.slip = maxf(veh.slip - 0.02, 0.0)
	return demand


# Hambatan: gelinding + bantalan (Davis), aerodinamika, tikungan.
func _resist(i: int, v: float) -> float:
	var veh := vehicles[i]
	var cda := 9.0 if i == 0 else 1.5
	var f := veh.mass * G * (0.0015 + 0.00004 * v)
	f += 0.5 * 1.225 * cda * v * v
	f += veh.mass * G * 0.5 * absf(veh.curv)
	return f


# Tergelincir dihitung dari interaksi roda-rel (WheelRail): pemanjatan flens (L/V > batas Nadal)
# atau roda terangkat/terguling (beban roda dalam hilang). Penyebab dijelaskan ke pemain.
func _check_derail(delta: float) -> void:
	var worst_score := -1.0
	var worst_lv := 0.0
	var worst_limit := WheelRail.nadal_limit(WheelRail.flange_friction())
	var worst_unload := 0.0
	var worst_au := 0.0
	var worst_radius := 0.0
	var worst_vehicle := "rangkaian"
	for veh in vehicles:
		var ev := WheelRail.evaluate(veh.kind, veh.mass, absf(veh.vel), veh.curv, veh.bogie_suspension_factor, veh.wheel_adhesion_factor)
		veh.lv = ev["lv"]
		veh.unload = ev["unload"]
		var limit := float(ev["limit"])
		var stress := float(ev["lv"]) / maxf(limit, 0.001)
		var score := maxf(stress, float(ev["unload"]))
		if score > worst_score:
			worst_score = score
			worst_lv = float(ev["lv"])
			worst_limit = limit
			worst_unload = float(ev["unload"])
			worst_au = float(ev["a_u"])
			worst_radius = 1.0 / maxf(absf(veh.curv), 0.0001)
			worst_vehicle = Vehicle.KIND_NAMES[veh.kind]
		veh.set_flange_stress(clampf(stress, 0.0, 1.0) if veh.vel > 1.0 else 0.0)
		if derail_time > 0.0 or veh.vel < 3.0:
			veh.climb_t = 0.0
			veh.lift_t = 0.0
			continue
		veh.climb_t = veh.climb_t + delta if float(ev["lv"]) > limit else maxf(veh.climb_t - delta, 0.0)
		veh.lift_t = veh.lift_t + delta if float(ev["unload"]) > 0.98 else maxf(veh.lift_t - delta, 0.0)
		var radius := 1.0 / maxf(absf(veh.curv), 0.0001)
		if veh.climb_t > CLIMB_TIME:
			hud["lv"] = float(ev["lv"])
			hud["limit"] = limit
			hud["unload"] = float(ev["unload"])
			hud["a_u"] = float(ev["a_u"])
			hud["risk_radius"] = radius
			hud["risk_vehicle"] = Vehicle.KIND_NAMES[veh.kind]
			veh.derail_mode = 2
			_derail("%s: flens memanjat rel di tikungan R=%d m pada %d km/j. L/V = %.2f melebihi batas Nadal %.2f (percepatan samping tak seimbang %.1f m/s2)." % [Vehicle.KIND_NAMES[veh.kind], int(radius), int(veh.vel * 3.6), ev["lv"], limit, ev["a_u"]])
			return
		if veh.lift_t > LIFT_TIME:
			hud["lv"] = float(ev["lv"])
			hud["limit"] = limit
			hud["unload"] = float(ev["unload"])
			hud["a_u"] = float(ev["a_u"])
			hud["risk_radius"] = radius
			hud["risk_vehicle"] = Vehicle.KIND_NAMES[veh.kind]
			veh.derail_mode = 1
			_derail("%s terguling di tikungan R=%d m pada %d km/j. Beban roda dalam hilang (percepatan samping tak seimbang %.1f m/s2, pusat massa tinggi)." % [Vehicle.KIND_NAMES[veh.kind], int(radius), int(veh.vel * 3.6), ev["a_u"]])
			return
	hud["lv"] = worst_lv
	hud["limit"] = worst_limit
	hud["unload"] = worst_unload
	hud["a_u"] = worst_au
	hud["risk_radius"] = worst_radius
	hud["risk_vehicle"] = worst_vehicle

func _derail(reason: String) -> void:
	derail_time = 6.0
	throttle = 0
	speed = 0.0
	for v in vehicles:
		v.climb_t = 0.0
		v.lift_t = 0.0
	events.append("TERGELINCIR! " + reason + " Kereta dinaikkan kembali dalam beberapa detik.")


func _update_hud() -> void:
	var cmax := 0.0
	var trac := 0.0
	var slipping := false
	for i in vehicles.size():
		cmax = maxf(cmax, absf(vehicles[i].coupler_force))
		if vehicles[i].kind == Vehicle.Kind.LOCO:
			if vehicles[i].slip > 0.05:
				slipping = true
			trac += _traction_estimate(vehicles[i])
	var lead := vehicles[0]
	var k := absf(lead.curv)
	hud["tractive"] = trac
	hud["coupler"] = cmax
	hud["grade"] = lead.forward.y * 100.0
	hud["radius"] = 1.0 / k if k > 0.002 else 0.0
	hud["lat"] = lead.vel * lead.vel * k
	hud["slip"] = slipping


func _traction_estimate(veh: Vehicle) -> float:
	var v := veh.vel
	var thr := float(throttle) / 8.0
	if v >= max_speed:
		thr = 0.0
	var demand := minf(veh.max_tractive_effort_n, veh.engine_power_w / maxf(v, 0.5)) * thr
	var limit := WheelRail.adhesion(veh.wheel_adhesion_factor) / (1.0 + 0.02 * v) * veh.mass * G
	return minf(demand, limit * 0.75) if demand > limit else demand


func refresh_poses() -> void:
	if trail.is_empty():
		return
	var off := 0.0
	for i in vehicles.size():
		var veh := vehicles[i]
		if i > 0:
			off += PITCH + veh.ext
		var aps: Array[Transform3D] = []
		for k in 4:
			aps.append(_pose_behind(off + Vehicle.AX_FROM_LEAD[k]))
		veh.apply(aps)
	_update_couplers()


func _update_couplers() -> void:
	var n := vehicles.size()
	vehicles[0].free_coupler(0)
	for i in n:
		var veh := vehicles[i]
		if i < n - 1:
			var nx := vehicles[i + 1]
			var mid := (veh.end_pivot(1) + nx.end_pivot(0)) * 0.5
			veh.set_coupler(1, mid)
			nx.set_coupler(0, mid)
			veh.set_hose(1, veh.hose_point(1), nx.hose_point(0))
			nx.hide_hose(0)
		else:
			veh.free_coupler(1)


func _advance(step: float) -> void:
	front_u += step
	var seg: Dictionary = trail.back()
	var edge: TrackEdge = seg.edge
	while front_u >= edge.length:
		var over := front_u - edge.length
		var node: TrackNode = edge.b if int(seg.dir) > 0 else edge.a
		if network.trailing_against(node, edge):
			# Roda masuk dari ujung cabang saat lidah wesel menutup cabang lain: lidah terlindas dan dipaksa pindah.
			var spd := vehicles[0].vel
			network.force_switch(node, edge)
			if spd > 4.0:
				_derail("Roda menabrak lidah wesel yang terbuka dari arah ujung (wesel salah posisi) pada %d km/j." % int(spd * 3.6))
				return
			events.append("Wesel terlindas dari arah ujung (salah posisi); lidah dipaksa pindah. Atur wesel sebelum lewat.")
		var nxt = network.route(node, edge)
		if nxt == null:
			front_u = edge.length
			vehicles[0].vel = 0.0
			return
		trail.append(nxt)
		seg = nxt
		edge = nxt.edge
		front_u = over
		_prune()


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
	return Transform3D(edge.surface_basis(s, dir), edge.point_at(s))


# ---------- Suara ----------

func _update_audio(delta: float) -> void:
	var sp := speed
	var f := clampf(sp / MAX_SPEED, 0.0, 1.0)
	var lead := vehicles[0]
	_roll.position = lead.center
	_squeal.position = lead.center
	if sp > 0.2:
		_roll.volume_db = linear_to_db(maxf(f, 0.0001)) * 0.5 - 4.0 + minf(float(vehicles.size()), 8.0) * 0.4
	else:
		_roll.volume_db = -80.0
	_roll.pitch_scale = 0.7 + f * 0.9

	var loco := first_loco()
	if loco != null:
		_engine.position = loco.center
		var thr := float(throttle) / 8.0
		_engine.volume_db = -16.0 + 8.0 * thr + 4.0 * f
		_engine.pitch_scale = 0.65 + 0.35 * thr + 0.5 * f
	else:
		_engine.volume_db = -80.0

	var k := absf(lead.curv)
	var q := clampf((k - 0.012) / 0.03, 0.0, 1.0) * clampf(sp / 6.0, 0.0, 1.0)
	for v in vehicles:
		if v.slip > 0.05:
			q = maxf(q, 0.4)
	if q > 0.02:
		_squeal.volume_db = linear_to_db(q * 0.5) - 3.0
	else:
		_squeal.volume_db = -80.0

	for i in vehicles.size():
		var v := vehicles[i]
		if v.vel * delta > 0.0001:
			v.do_clacks(v.odo - v.vel * delta, v.vel * delta, lead_offset(i), f)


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
