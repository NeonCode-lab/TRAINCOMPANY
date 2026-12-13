extends Node3D
## Scene utama: dunia, jaringan rel, kereta, kamera, alat bangun, dan antarmuka sentuh.

enum Tool { LOOK, BUILD, TERRAIN, SWITCH }

const TOOL_NAMES := ["Lihat", "Bangun rel", "Ubah tanah", "Wesel"]
const BRUSH_NAMES := ["Naikkan", "Turunkan", "Ratakan", "Haluskan"]
const RADII := [6.0, 12.0, 20.0, 30.0]
const AMOUNTS := [0.5, 1.5, 3.0, 6.0]

var terrain := Terrain.new()
var network := TrackNetwork.new()
var train := Train.new()
var rig := CameraRig.new()
var current_tool: int = Tool.LOOK
var brush_index := 0
var radius_index := 1
var amount_index := 1
var bogie_index := 0

var _btn_mode: Button
var _btn_done: Button
var _btn_run: Button
var _btn_cam: Button
var _btn_bogie: Button
var _btn_brush: Button
var _btn_radius: Button
var _btn_amount: Button
var _hint: Label
var _msg: Label
var _msg_time := 0.0


func _ready() -> void:
	_setup_environment()
	add_child(terrain)
	network.terrain = terrain
	add_child(network)
	train.network = network
	add_child(train)
	add_child(rig)
	rig.position = Vector3(20.0, 22.0, 55.0)
	rig.yaw = 0.35
	rig.pitch = -0.36
	rig.set_mode(CameraRig.Mode.FREE)
	rig.tapped.connect(_on_tapped)
	network.changed.connect(train.validate)
	_build_ui()
	_refresh_ui()
	_build_demo()
	_start_ambient()


# Contoh awal: dua bukit, jalur utama, dan satu percabangan (wesel).
func _build_demo() -> void:
	terrain.brush(Terrain.Brush.RAISE, Vector3(62, 0, 52), 34.0, 9.0)
	terrain.brush(Terrain.Brush.RAISE, Vector3(-65, 0, -55), 28.0, 6.0)
	for p in [Vector3(-70, 0, 25), Vector3(-35, 0, 8), Vector3(0, 0, -4), Vector3(45, 0, -22)]:
		network.tap_build(p)
	network.finish()
	network.tap_build(Vector3(-35, 0, 8))
	network.tap_build(Vector3(8, 0, 20))
	network.finish()
	network.message = ""


func _process(delta: float) -> void:
	_btn_run.text = "Berhenti" if train.running else "Jalankan"
	if _msg_time > 0.0:
		_msg_time -= delta
		if _msg_time <= 0.0:
			_msg.text = ""
	if rig.mode == CameraRig.Mode.BOGIE and not train.visible:
		rig.set_mode(CameraRig.Mode.FREE)
		_refresh_ui()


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
	_say(network.message)


func _say(text: String) -> void:
	network.message = ""
	if text == "":
		return
	_msg.text = text
	_msg_time = 4.0


func _play(sound_name: String, db: float) -> void:
	var p := AudioStreamPlayer.new()
	p.stream = Sfx.get_sound(sound_name)
	p.volume_db = db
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
	current_tool = (current_tool + 1) % 4
	if rig.mode == CameraRig.Mode.BOGIE:
		rig.set_mode(CameraRig.Mode.FREE)
	_refresh_ui()


func _done() -> void:
	network.finish()
	_say("Jalur dilepas. Ketuk titik baru untuk memulai jalur lain.")


func _undo() -> void:
	network.undo()
	_say(network.message)


func _clear() -> void:
	network.clear_all()
	_say("Semua rel dihapus.")


func _toggle_run() -> void:
	train.toggle()


func _reverse() -> void:
	train.reverse()


func _honk() -> void:
	train.honk()


func _toggle_cam() -> void:
	if rig.mode == CameraRig.Mode.FREE:
		if not train.visible:
			_say("Buat rel dulu (minimal 13 m) supaya kereta muncul.")
			return
		current_tool = Tool.LOOK
		network.finish()
		rig.target = train.bogies[bogie_index]
		rig.set_mode(CameraRig.Mode.BOGIE)
	else:
		rig.set_mode(CameraRig.Mode.FREE)
	_refresh_ui()


func _switch_bogie() -> void:
	bogie_index = 1 - bogie_index
	rig.target = train.bogies[bogie_index]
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
	_btn_cam.text = "Kamera: " + ("Bebas" if rig.mode == CameraRig.Mode.FREE else "Bogie")
	_btn_bogie.visible = rig.mode == CameraRig.Mode.BOGIE
	_btn_bogie.text = "Bogie: " + ("depan" if bogie_index == 0 else "belakang")
	if rig.mode == CameraRig.Mode.BOGIE:
		_hint.text = "Geser = putar mengelilingi bogie (turun ke bawah kereta) | Cubit = zoom"
	else:
		match current_tool:
			Tool.BUILD:
				_hint.text = "Ketuk tanah = titik rel. Ketuk ujung/badan rel lain = sambung atau cabang (wesel). Ketuk titik aktif = selesai"
			Tool.TERRAIN:
				_hint.text = "Ketuk tanah untuk membentuk kontur. Tanah di bawah rel tetap rata"
			Tool.SWITCH:
				_hint.text = "Ketuk wesel (garis kuning = jalur aktif) untuk mengalihkan"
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
	_btn_run = _make_button(bar, "Jalankan", _toggle_run)
	_make_button(bar, "Balik arah", _reverse)
	_make_button(bar, "Klakson", _honk)
	_btn_cam = _make_button(bar, "Kamera", _toggle_cam)
	_btn_bogie = _make_button(bar, "Bogie", _switch_bogie)

	_msg = Label.new()
	_msg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_msg.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_msg.offset_top = -100
	_msg.offset_bottom = -52
	_msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_msg.add_theme_font_size_override("font_size", 24)
	_msg.add_theme_color_override("font_color", Color(1.0, 0.9, 0.4))
	_msg.add_theme_constant_override("outline_size", 8)
	_msg.add_theme_color_override("font_outline_color", Color.BLACK)
	layer.add_child(_msg)

	_hint = Label.new()
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_hint.offset_top = -48
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.add_theme_font_size_override("font_size", 18)
	_hint.add_theme_constant_override("outline_size", 6)
	_hint.add_theme_color_override("font_outline_color", Color.BLACK)
	layer.add_child(_hint)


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
	sun.rotation_degrees = Vector3(-50, -30, 0)
	sun.light_energy = 1.2
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 150.0
	add_child(sun)

	var sky := Sky.new()
	sky.sky_material = ProceduralSkyMaterial.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.7, 0.78, 0.88)
	env.fog_density = 0.002
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)

	# Dataran luas di bawah medan supaya tepi medan tidak menggantung.
	var outer := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(3000, 3000)
	outer.mesh = plane
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.2, 0.27, 0.15)
	mat.roughness = 1.0
	outer.material_override = mat
	outer.position = Vector3(0, -0.6, 0)
	add_child(outer)
