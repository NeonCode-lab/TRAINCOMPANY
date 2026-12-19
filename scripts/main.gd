extends Node3D
## Scene utama: dunia, jaringan rel, armada kereta, kamera, alat bangun, kontrol masinis, dan UI sentuh.

enum Tool { LOOK, BUILD, TERRAIN, SWITCH, VEHICLE, COUPLER }

const TOOL_NAMES := ["Lihat", "Bangun rel", "Ubah tanah", "Wesel", "Taruh kendaraan", "Kopel"]
const BRUSH_NAMES := ["Naikkan", "Turunkan", "Ratakan", "Haluskan"]
const RADII := [6.0, 12.0, 20.0, 30.0]
const AMOUNTS := [0.5, 1.5, 3.0, 6.0]
const SPEED_NAMES := ["Merayap 5 km/j", "Langsir 14 km/j", "Sedang 36 km/j", "Cepat 79 km/j"]
const SPEED_LIMITS := [1.5, 4.0, 10.0, 22.0]
const BRAKE_STEPS := [0.0, 0.25, 0.5, 1.0]

var terrain := Terrain.new()
var network := TrackNetwork.new()
var fleet := Fleet.new()
var rig := CameraRig.new()
var current_tool: int = Tool.LOOK
var brush_index := 0
var radius_index := 1
var amount_index := 1
var kind_index := 1
var bogie_index := 0

var _btn_mode: Button
var _btn_done: Button
var _btn_brush: Button
var _btn_radius: Button
var _btn_amount: Button
var _btn_kind: Button
var _btn_add: Button
var _btn_remove: Button
var _btn_auto: Button
var _btn_select: Button
var _btn_brake: Button
var _btn_speed: Button
var _btn_wet: Button
var _btn_cam: Button
var _btn_bogie: Button
var _hint: Label
var _msg: Label
var _info: Label
var _msg_time := 0.0


func _ready() -> void:
	_setup_environment()
	add_child(terrain)
	network.terrain = terrain
	add_child(network)
	fleet.network = network
	network.is_occupied = fleet.occupies
	add_child(fleet)
	add_child(rig)
	rig.position = Vector3(20.0, 22.0, 55.0)
	rig.yaw = 0.35
	rig.pitch = -0.36
	rig.set_mode(CameraRig.Mode.FREE)
	rig.tapped.connect(_on_tapped)
	_build_ui()
	network.changed.connect(fleet.validate)
	network.edge_split.connect(fleet.on_edge_split)
	fleet.selection_changed.connect(_on_selection_changed)
	_refresh_ui()
	_build_demo()
	_start_ambient()


# Contoh awal: dua bukit, jalur utama, satu wesel dengan jalur cabang (radius standar), lokomotif di
# jalur utama, dan dua gerbong yang diparkir di ujung jalur cabang untuk dikopel.
func _build_demo() -> void:
	terrain.brush(Terrain.Brush.RAISE, Vector3(62, 0, 52), 34.0, 9.0)
	terrain.brush(Terrain.Brush.RAISE, Vector3(-65, 0, -55), 28.0, 6.0)
	for p in [Vector3(-70, 0, 25), Vector3(-35, 0, 8), Vector3(0, 0, -4), Vector3(45, 0, -22)]:
		network.tap_build(p)
	network.finish()
	network.tap_build(Vector3(-35, 0, 8))
	network.tap_build(Vector3(40, 0, 2))
	network.finish()
	network.message = ""
	if network.edges.size() >= 4:
		fleet.spawn([Vehicle.Kind.LOCO], network.edges[0], 30.0, 1)
		var siding: TrackEdge = network.edges[network.edges.size() - 1]
		fleet.spawn([Vehicle.Kind.BOXCAR, Vehicle.Kind.TANKER], siding, siding.length - 4.0, 1)


func _process(delta: float) -> void:
	var sel := fleet.selected
	if sel != null:
		var si := SPEED_LIMITS.find(sel.max_speed)
		_btn_speed.text = "Batas: " + (SPEED_NAMES[si] if si >= 0 else SPEED_NAMES[3])
		_btn_brake.text = "Rem: DARURAT" if sel.emergency else "Rem: %d%%" % int(sel.brake_cmd * 100.0)
	_btn_wet.text = "Cuaca: " + ("hujan" if WheelRail.wet else "cerah")
	_info.text = _describe(sel) if sel != null else "Belum ada lokomotif. Pakai mode Taruh kendaraan."
	_flush_messages()
	if _msg_time > 0.0:
		_msg_time -= delta
		if _msg_time <= 0.0:
			_msg.text = ""
	if rig.mode == CameraRig.Mode.BOGIE and (fleet.selected == null or not is_instance_valid(rig.target)):
		rig.set_mode(CameraRig.Mode.FREE)
		_refresh_ui()


func _describe(c: Consist) -> String:
	var locos := 0
	for v in c.vehicles:
		if v.kind == Vehicle.Kind.LOCO:
			locos += 1
	var wagons := c.vehicles.size() - locos
	var head := "#%d: %d lokomotif + %d gerbong, %.0f ton | %d km/j | Gas %d/8 | Rem %s" % [c.serial, locos, wagons, c.total_mass() / 1000.0, int(c.speed * 3.6), c.throttle, "DARURAT" if c.emergency else "%d%%" % int(c.brake_cmd * 100.0)]
	var radius := "lurus" if c.hud["radius"] <= 0.0 else "R=%d m" % int(c.hud["radius"])
	var line := "Traksi %.0f kN | Kopel maks %.0f kN | Tanjakan %.1f%% | Tikungan %s | a samping %.2f m/s2" % [c.hud["tractive"] / 1000.0, c.hud["coupler"] / 1000.0, c.hud["grade"], radius, c.hud["lat"]]
	if c.hud["slip"]:
		line += " | RODA SELIP!"
	if c.derail_time > 0.0:
		line += " | TERGELINCIR"
	var wheel := "Roda: L/V %.2f (batas Nadal %.2f) | beban roda dalam hilang %d%% | a tak seimbang %+.1f m/s2" % [c.hud["lv"], c.hud["limit"], int(c.hud["unload"] * 100.0), c.hud["a_u"]]
	if c.hud["unload"] > 0.6 or c.hud["lv"] > 0.8 * c.hud["limit"]:
		wheel += " | BAHAYA TERGELINCIR"
	return head + "\n" + line + "\n" + wheel


func _on_tapped(pos: Vector2) -> void:
	if rig.mode != CameraRig.Mode.FREE or current_tool == Tool.LOOK:
		return
	var hit = terrain.raycast(rig.camera.project_ray_origin(pos), rig.camera.project_ray_normal(pos))
	if hit == null:
		return
	match current_tool:
		Tool.BUILD:
			var before := network.edges.size()
			network.tap_build(hit)
			if network.edges.size() > before:
				_play("clank", -4.0)
		Tool.TERRAIN:
			terrain.brush(brush_index, hit, RADII[radius_index], AMOUNTS[amount_index])
			network.reflatten()
			_play("thud", -4.0)
			network.message = "%s: %.1f m, radius %d m" % [BRUSH_NAMES[brush_index], AMOUNTS[amount_index], int(RADII[radius_index])]
		Tool.SWITCH:
			if network.tap_switch(hit):
				_play("switch", 0.0)
		Tool.VEHICLE:
			if fleet.place_vehicle(kind_index, hit):
				_play("clank", -4.0)
		Tool.COUPLER:
			fleet.uncouple_near(hit)
	_flush_messages()


# Tampilkan pesan terbaru dari jaringan rel atau armada.
func _flush_messages() -> void:
	var text := network.message if network.message != "" else fleet.message
	network.message = ""
	fleet.message = ""
	if text != "":
		_msg.text = text
		_msg_time = 6.0 if text.begins_with("TERGELINCIR") else 4.0


func _say(text: String) -> void:
	_msg.text = text
	_msg_time = 4.0


func _play(sound_name: String, db: float) -> void:
	var p := AudioStreamPlayer.new()
	p.stream = Sfx.get_sound(sound_name)
	p.volume_db = db
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()


func _play_hiss() -> void:
	var p := AudioStreamPlayer.new()
	p.stream = SfxCoupling.get_sound("hiss")
	p.volume_db = -8.0
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()


func _start_ambient() -> void:
	var p := AudioStreamPlayer.new()
	p.stream = Sfx.get_sound("wind")
	p.volume_db = -22.0
	add_child(p)
	p.play()


# ---------- Tombol ----------

func _cycle_tool() -> void:
	if current_tool == Tool.BUILD:
		network.finish()
	current_tool = (current_tool + 1) % TOOL_NAMES.size()
	if rig.mode == CameraRig.Mode.BOGIE:
		rig.set_mode(CameraRig.Mode.FREE)
	_refresh_ui()


func _done() -> void:
	network.finish()
	_say("Jalur dilepas. Ketuk titik baru untuk memulai jalur lain.")


func _undo() -> void:
	network.undo()
	_flush_messages()


func _clear() -> void:
	network.clear_all()
	_say("Semua rel dan kendaraan dihapus.")


func _gas_up() -> void:
	if fleet.selected == null:
		_say("Belum ada lokomotif. Taruh lokomotif di mode Taruh kendaraan.")
		return
	fleet.selected.emergency = false
	fleet.selected.throttle = mini(fleet.selected.throttle + 1, 8)
	if fleet.selected.throttle > 0:
		fleet.selected.brake_cmd = 0.0


func _gas_down() -> void:
	if fleet.selected != null:
		fleet.selected.throttle = maxi(fleet.selected.throttle - 1, 0)


func _cycle_brake() -> void:
	var sel := fleet.selected
	if sel == null:
		return
	sel.emergency = false
	var i := BRAKE_STEPS.find(sel.brake_cmd)
	sel.brake_cmd = BRAKE_STEPS[(i + 1) % BRAKE_STEPS.size()]
	if sel.brake_cmd > 0.0:
		sel.throttle = 0
	_play_hiss()


func _emergency() -> void:
	var sel := fleet.selected
	if sel == null:
		return
	sel.emergency = true
	sel.throttle = 0
	_play_hiss()
	_say("REM DARURAT! Tekan Rem untuk melepas.")


func _toggle_wet() -> void:
	WheelRail.wet = not WheelRail.wet
	_say("Rel basah: adhesi roda turun, gesekan flens turun." if WheelRail.wet else "Rel kering.")


func _cycle_speed() -> void:
	var sel := fleet.selected
	if sel == null:
		return
	var i := SPEED_LIMITS.find(sel.max_speed)
	sel.max_speed = SPEED_LIMITS[(i + 1) % SPEED_LIMITS.size()]


func _reverse() -> void:
	fleet.reverse_selected()
	_flush_messages()


func _honk() -> void:
	if fleet.selected != null:
		fleet.selected.honk()


func _cycle_selected() -> void:
	fleet.cycle_selected()
	if fleet.selected == null:
		_say("Belum ada lokomotif.")


func _on_selection_changed() -> void:
	if rig.mode == CameraRig.Mode.BOGIE:
		_retarget()
	_refresh_ui()


func _retarget() -> void:
	if fleet.selected == null:
		rig.set_mode(CameraRig.Mode.FREE)
		return
	var bs := fleet.selected.all_bogies()
	bogie_index = bogie_index % bs.size()
	rig.target = bs[bogie_index]


func _toggle_cam() -> void:
	if rig.mode == CameraRig.Mode.FREE:
		if fleet.selected == null:
			_say("Belum ada rangkaian untuk dilihat bogie-nya.")
			return
		current_tool = Tool.LOOK
		network.finish()
		rig.set_mode(CameraRig.Mode.BOGIE)
		_retarget()
	else:
		rig.set_mode(CameraRig.Mode.FREE)
	_refresh_ui()


func _switch_bogie() -> void:
	if fleet.selected == null:
		return
	bogie_index = (bogie_index + 1) % fleet.selected.all_bogies().size()
	_retarget()
	_refresh_ui()


func _cycle_brush() -> void:
	brush_index = (brush_index + 1) % BRUSH_NAMES.size()
	_refresh_ui()


func _cycle_radius() -> void:
	radius_index = (radius_index + 1) % RADII.size()
	_refresh_ui()


func _cycle_amount() -> void:
	amount_index = (amount_index + 1) % AMOUNTS.size()
	_refresh_ui()


func _cycle_kind() -> void:
	kind_index = (kind_index + 1) % Vehicle.KIND_NAMES.size()
	_refresh_ui()


func _add_rear() -> void:
	if fleet.selected == null:
		_say("Taruh lokomotif dulu (mode Taruh kendaraan), lalu tambah gerbong.")
		return
	fleet.add_rear(fleet.selected, kind_index)
	_flush_messages()


func _remove_last() -> void:
	fleet.remove_last(fleet.selected)
	_flush_messages()


func _toggle_auto() -> void:
	fleet.auto_couple = not fleet.auto_couple
	_refresh_ui()


func _refresh_ui() -> void:
	_btn_mode.text = "Mode: " + TOOL_NAMES[current_tool]
	_btn_done.visible = current_tool == Tool.BUILD
	var terrain_ui := current_tool == Tool.TERRAIN
	_btn_brush.visible = terrain_ui
	_btn_radius.visible = terrain_ui
	_btn_amount.visible = terrain_ui
	_btn_brush.text = "Kuas: " + BRUSH_NAMES[brush_index]
	_btn_radius.text = "Radius: %d m" % int(RADII[radius_index])
	_btn_amount.text = "Tinggi: %.1f m" % AMOUNTS[amount_index]
	var vehicle_ui := current_tool == Tool.VEHICLE
	_btn_kind.visible = vehicle_ui
	_btn_add.visible = vehicle_ui
	_btn_remove.visible = vehicle_ui
	_btn_kind.text = "Jenis: " + Vehicle.KIND_NAMES[kind_index]
	_btn_auto.visible = vehicle_ui or current_tool == Tool.COUPLER
	_btn_auto.text = "Kopel otomatis: " + ("ON" if fleet.auto_couple else "OFF")
	_btn_cam.text = "Kamera: " + ("Bebas" if rig.mode == CameraRig.Mode.FREE else "Bogie")
	_btn_bogie.visible = rig.mode == CameraRig.Mode.BOGIE
	var bogie_total := 0
	if fleet.selected != null:
		bogie_total = fleet.selected.all_bogies().size()
	_btn_bogie.text = "Bogie: %d/%d" % [bogie_index + 1, bogie_total]
	if rig.mode == CameraRig.Mode.BOGIE:
		_hint.text = "Geser = putar mengelilingi bogie (turun ke bawah kereta) | Cubit = zoom | Tombol Bogie = ganti bogie"
	else:
		match current_tool:
			Tool.BUILD:
				_hint.text = "Ketuk tanah = titik rel. Ketuk ujung/badan rel lain = sambung atau cabang (wesel, radius min 90 m). Ketuk titik aktif = selesai"
			Tool.TERRAIN:
				_hint.text = "Ketuk tanah untuk membentuk kontur. Tanah di bawah rel tetap rata"
			Tool.SWITCH:
				_hint.text = "Ketuk wesel untuk mengalihkan lidah (garis kuning = jalur aktif). Wesel terkunci kalau ada kereta di atasnya"
			Tool.VEHICLE:
				_hint.text = "Ketuk rel untuk menaruh kendaraan. + Gerbong menambah di belakang rangkaian terpilih"
			Tool.COUPLER:
				_hint.text = "Ketuk sambungan untuk melepas kopel (harus berhenti dan kopel kendor). Mengopel: batas Merayap, dorong pelan (maks 7 km/j)"
			_:
				_hint.text = "Geser = lihat sekeliling | 2 jari = geser kamera | cubit = maju/mundur"


# ---------- UI dan lingkungan ----------

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)

	var bar := HFlowContainer.new()
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	bar.offset_left = 12
	bar.offset_top = 12
	bar.offset_right = -12
	bar.add_theme_constant_override("h_separation", 8)
	bar.add_theme_constant_override("v_separation", 8)
	layer.add_child(bar)

	_btn_mode = _make_button(bar, "Mode", _cycle_tool)
	_btn_done = _make_button(bar, "Selesai", _done)
	_make_button(bar, "Undo", _undo)
	_make_button(bar, "Hapus semua", _clear)
	_btn_brush = _make_button(bar, "Kuas", _cycle_brush)
	_btn_radius = _make_button(bar, "Radius", _cycle_radius)
	_btn_amount = _make_button(bar, "Tinggi", _cycle_amount)
	_btn_kind = _make_button(bar, "Jenis", _cycle_kind)
	_btn_add = _make_button(bar, "+ Gerbong", _add_rear)
	_btn_remove = _make_button(bar, "- Gerbong", _remove_last)
	_btn_auto = _make_button(bar, "Kopel otomatis", _toggle_auto)
	_btn_select = _make_button(bar, "Ganti rangkaian", _cycle_selected)
	_make_button(bar, "Gas -", _gas_down)
	_make_button(bar, "Gas +", _gas_up)
	_btn_brake = _make_button(bar, "Rem", _cycle_brake)
	_make_button(bar, "Rem darurat", _emergency)
	_btn_speed = _make_button(bar, "Batas", _cycle_speed)
	_btn_wet = _make_button(bar, "Cuaca", _toggle_wet)
	_make_button(bar, "Balik arah", _reverse)
	_make_button(bar, "Klakson", _honk)
	_btn_cam = _make_button(bar, "Kamera", _toggle_cam)
	_btn_bogie = _make_button(bar, "Bogie", _switch_bogie)

	_info = _make_label(layer, -218, -100, 19, Color(0.6, 0.95, 1.0))
	_msg = _make_label(layer, -100, -52, 24, Color(1.0, 0.9, 0.4))
	_hint = _make_label(layer, -48, 0, 18, Color.WHITE)


func _make_label(parent: Node, top: int, bottom: int, font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	l.offset_top = top
	l.offset_bottom = bottom
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_constant_override("outline_size", 6)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	parent.add_child(l)
	return l


func _make_button(parent: Control, label: String, callback: Callable) -> Button:
	var b := Button.new()
	b.text = label
	b.custom_minimum_size = Vector2(0, 52)
	b.add_theme_font_size_override("font_size", 20)
	b.pressed.connect(callback)
	parent.add_child(b)
	return b


func _setup_environment() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, -32, 0)
	sun.light_color = Color(1.0, 0.91, 0.78)
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 145.0
	sun.shadow_bias = 0.035
	sun.shadow_normal_bias = 1.5
	add_child(sun)

	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.16, 0.34, 0.55)
	sky_mat.sky_horizon_color = Color(0.66, 0.76, 0.84)
	sky_mat.ground_bottom_color = Color(0.13, 0.16, 0.12)
	sky_mat.ground_horizon_color = Color(0.39, 0.43, 0.36)
	sky_mat.sun_angle_max = 18.0
	sky_mat.sun_curve = 0.18
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.72
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.05
	env.fog_enabled = true
	env.fog_light_color = Color(0.66, 0.75, 0.83)
	env.fog_sun_scatter = 0.12
	env.fog_density = 0.0017
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)

	# Dataran luas di bawah medan supaya tepi medan tidak menggantung.
	var outer := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(3000, 3000)
	outer.mesh = plane
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.16, 0.23, 0.12)
	mat.roughness = 1.0
	outer.material_override = mat
	outer.position = Vector3(0, -0.6, 0)
	add_child(outer)
