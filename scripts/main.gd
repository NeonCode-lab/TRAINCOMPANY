extends Node3D
## Scene utama: dunia, rel, kereta, kamera, dan antarmuka sentuh.

var track := Track.new()
var train := Train.new()
var rig := CameraRig.new()
var build_mode := false
var bogie_index := 0

var _btn_build: Button
var _btn_run: Button
var _btn_cam: Button
var _btn_bogie: Button
var _hint: Label


func _ready() -> void:
	_setup_environment()
	_build_ground()
	add_child(track)
	train.track = track
	add_child(train)
	add_child(rig)
	rig.tapped.connect(_on_tapped)
	_build_ui()
	_refresh_ui()
	# Jalur contoh supaya kereta langsung terlihat.
	for p in [Vector3(-35, 0, 15), Vector3(-15, 0, 0), Vector3(10, 0, -6), Vector3(35, 0, -22)]:
		track.add_track_point(p)


func _process(_delta: float) -> void:
	_btn_run.text = "Berhenti" if train.running else "Jalankan"
	if rig.mode == CameraRig.Mode.BOGIE and not train.visible:
		rig.set_mode(CameraRig.Mode.FREE)
		_refresh_ui()


func _on_tapped(pos: Vector2) -> void:
	if not build_mode or rig.mode != CameraRig.Mode.FREE:
		return
	var origin := rig.camera.project_ray_origin(pos)
	var dir := rig.camera.project_ray_normal(pos)
	var hit = Plane(Vector3.UP, 0.0).intersects_ray(origin, dir)
	if hit is Vector3 and absf(hit.x) < 95.0 and absf(hit.z) < 95.0:
		track.add_track_point(hit)


func _toggle_build() -> void:
	build_mode = not build_mode
	if build_mode and rig.mode == CameraRig.Mode.BOGIE:
		rig.set_mode(CameraRig.Mode.FREE)
	_refresh_ui()


func _undo() -> void:
	track.undo_last()


func _clear() -> void:
	track.clear_track()
	train.reset()
	if rig.mode == CameraRig.Mode.BOGIE:
		rig.set_mode(CameraRig.Mode.FREE)
	_refresh_ui()


func _toggle_run() -> void:
	train.toggle()


func _toggle_cam() -> void:
	if rig.mode == CameraRig.Mode.FREE:
		if not train.visible:
			_hint.text = "Buat rel dulu (minimal sekitar 12 m) supaya kereta muncul."
			return
		build_mode = false
		rig.target = train.bogies[bogie_index]
		rig.set_mode(CameraRig.Mode.BOGIE)
	else:
		rig.set_mode(CameraRig.Mode.FREE)
	_refresh_ui()


func _switch_bogie() -> void:
	bogie_index = 1 - bogie_index
	rig.target = train.bogies[bogie_index]
	_refresh_ui()


func _refresh_ui() -> void:
	_btn_build.text = "Bangun rel: " + ("ON" if build_mode else "OFF")
	_btn_cam.text = "Kamera: " + ("Bebas" if rig.mode == CameraRig.Mode.FREE else "Bogie")
	_btn_bogie.visible = rig.mode == CameraRig.Mode.BOGIE
	_btn_bogie.text = "Bogie: " + ("depan" if bogie_index == 0 else "belakang")
	if rig.mode == CameraRig.Mode.BOGIE:
		_hint.text = "Geser = putar mengelilingi bogie (turun ke bawah kereta)  •  Cubit = zoom"
	elif build_mode:
		_hint.text = "Ketuk tanah = taruh titik rel  •  Geser = lihat sekeliling  •  2 jari = geser kamera, cubit = maju/mundur"
	else:
		_hint.text = "Geser = lihat sekeliling  •  2 jari = geser kamera, cubit = maju/mundur"


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)

	var bar := HFlowContainer.new()
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	bar.offset_left = 12
	bar.offset_top = 12
	bar.offset_right = -12
	bar.add_theme_constant_override("h_separation", 10)
	bar.add_theme_constant_override("v_separation", 10)
	layer.add_child(bar)

	_btn_build = _make_button(bar, "Bangun rel", _toggle_build)
	_make_button(bar, "Undo", _undo)
	_make_button(bar, "Hapus semua", _clear)
	_btn_run = _make_button(bar, "Jalankan", _toggle_run)
	_btn_cam = _make_button(bar, "Kamera", _toggle_cam)
	_btn_bogie = _make_button(bar, "Bogie", _switch_bogie)

	_hint = Label.new()
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_hint.offset_top = -48
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.add_theme_font_size_override("font_size", 20)
	_hint.add_theme_constant_override("outline_size", 6)
	_hint.add_theme_color_override("font_outline_color", Color.BLACK)
	layer.add_child(_hint)


func _make_button(parent: Control, label: String, callback: Callable) -> Button:
	var b := Button.new()
	b.text = label
	b.custom_minimum_size = Vector2(0, 56)
	b.add_theme_font_size_override("font_size", 22)
	b.pressed.connect(callback)
	parent.add_child(b)
	return b


func _setup_environment() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -30, 0)
	sun.light_energy = 1.2
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 120.0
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


func _build_ground() -> void:
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(400, 400)
	ground.mesh = plane
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.25, 0.3, 0.2)
	mat.roughness = 1.0
	ground.material_override = mat
	add_child(ground)
