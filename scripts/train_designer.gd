extends Control
## Bengkel desain kereta layar penuh dengan preview 3D, konfigurasi komponen, komposisi, dan preset lokal.

signal design_applied(design: Dictionary)
signal close_requested
signal add_vehicle_requested(kind: int)
signal remove_vehicle_requested

var _engine: OptionButton
var _suspension: OptionButton
var _wheel: OptionButton
var _brake: OptionButton
var _vehicle_kind: OptionButton
var _wheel_radius: HSlider
var _livery: ColorPickerButton
var _composition_label: Label
var _preview_viewport: SubViewport
var _preview_root: Node3D
var _preview_vehicle: Vehicle
var _preview_camera: Camera3D


func _ready() -> void:
	_build_screen()
	visible = false


func open_for(consist: Consist) -> void:
	visible = true
	_engine.select(0)
	_suspension.select(1)
	_wheel.select(0)
	_brake.select(1)
	_wheel_radius.value = 0.92
	_livery.color = Color(0.55, 0.08, 0.08)
	update_composition(consist.vehicles)
	_refresh_preview()


func update_composition(vehicles: Array[Vehicle]) -> void:
	if _composition_label == null:
		return
	var counts := [0, 0, 0]
	for vehicle in vehicles:
		counts[vehicle.kind] += 1
	var parts := PackedStringArray()
	for kind in Vehicle.Kind.size():
		if counts[kind] > 0:
			parts.append("%d %s" % [counts[kind], Vehicle.KIND_NAMES[kind].to_lower()])
	_composition_label.text = "  •  ".join(parts) if not parts.is_empty() else "Rangkaian kosong"
	_composition_label.tooltip_text = "%d kendaraan dalam rangkaian aktif" % vehicles.size()


func _build_screen() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.018, 0.035, 0.06, 0.98)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
	add_child(margin)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	margin.add_child(root)
	var header := HBoxContainer.new()
	root.add_child(header)
	var heading := Label.new()
	heading.text = "BENGKEL DESAIN KERETA"
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_theme_font_size_override("font_size", 24)
	heading.add_theme_color_override("font_color", Color(0.55, 0.88, 1.0))
	header.add_child(heading)
	var close := Button.new()
	close.text = "KEMBALI"
	close.custom_minimum_size = Vector2(112, 48)
	close.pressed.connect(func(): close_requested.emit())
	header.add_child(close)
	var preview_box := PanelContainer.new()
	preview_box.custom_minimum_size = Vector2(0, 280)
	root.add_child(preview_box)
	var preview_column := VBoxContainer.new()
	preview_box.add_child(preview_column)
	var preview_title := Label.new()
	preview_title.text = "PRATINJAU 3D — lokomotif"
	preview_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	preview_column.add_child(preview_title)
	_preview_viewport = SubViewport.new()
	_preview_viewport.size = Vector2i(800, 360)
	_preview_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_preview_viewport.world_3d = World3D.new()
	var view_container := SubViewportContainer.new()
	view_container.stretch = true
	view_container.custom_minimum_size = Vector2(0, 235)
	view_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	view_container.add_child(_preview_viewport)
	preview_column.add_child(view_container)
	_preview_root = Node3D.new()
	_preview_viewport.add_child(_preview_root)
	var world_env := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.025, 0.045, 0.07)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.48, 0.58, 0.72)
	environment.ambient_light_energy = 0.7
	world_env.environment = environment
	_preview_root.add_child(world_env)
	_preview_camera = Camera3D.new()
	_preview_camera.fov = 42.0
	_preview_camera.position = Vector3(12, 7.5, 13)
	_preview_root.add_child(_preview_camera)
	_preview_camera.look_at(Vector3(0, 2.0, 0), Vector3.UP)
	_preview_camera.current = true
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, -28, 0)
	sun.light_energy = 1.6
	_preview_root.add_child(sun)
	var fill := OmniLight3D.new()
	fill.position = Vector3(-5, 7, 3)
	fill.light_energy = 1.8
	fill.omni_range = 35.0
	_preview_root.add_child(fill)
	var floor := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(100, 100)
	floor.mesh = plane
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color(0.08, 0.12, 0.16)
	floor.material_override = floor_mat
	floor.position.y = -0.03
	_preview_root.add_child(floor)
	var rail_mat := StandardMaterial3D.new()
	rail_mat.albedo_color = Color(0.42, 0.47, 0.53)
	rail_mat.metallic = 0.78
	rail_mat.roughness = 0.28
	var sleeper_mat := StandardMaterial3D.new()
	sleeper_mat.albedo_color = Color(0.19, 0.14, 0.10)
	for side in [-1.0, 1.0]:
		var rail := MeshInstance3D.new()
		var rail_mesh := BoxMesh.new()
		rail_mesh.size = Vector3(0.13, 0.18, 24.0)
		rail.mesh = rail_mesh
		rail.material_override = rail_mat
		rail.position = Vector3(side * 0.75, 0.28, 0)
		_preview_root.add_child(rail)
	for i in 20:
		var sleeper := MeshInstance3D.new()
		var sleeper_mesh := BoxMesh.new()
		sleeper_mesh.size = Vector3(1.9, 0.14, 0.28)
		sleeper.mesh = sleeper_mesh
		sleeper.material_override = sleeper_mat
		sleeper.position = Vector3(0, 0.08, -11.0 + float(i) * 1.15)
		_preview_root.add_child(sleeper)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(scroll)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 9)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(content)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 8)
	content.add_child(grid)
	_engine = _option(grid, "MESIN", ["Diesel standar · 1,9 MW", "Diesel berat · 2,8 MW", "Listrik · 4,0 MW"])
	_suspension = _option(grid, "BOGIE / SUSPENSI", ["Freight coil", "Coil progresif", "Air suspension"])
	_wheel = _option(grid, "MATERIAL RODA", ["Tapak standar", "Komposit adhesi tinggi", "Tahan basah"])
	_brake = _option(grid, "SISTEM REM", ["Rem blok", "Rem cakram", "Elektropneumatik"])
	var radius_label := Label.new()
	radius_label.text = "DIAMETER RODA (m)"
	content.add_child(radius_label)
	_wheel_radius = HSlider.new()
	_wheel_radius.min_value = 0.76
	_wheel_radius.max_value = 1.10
	_wheel_radius.step = 0.02
	_wheel_radius.value = 0.92
	content.add_child(_wheel_radius)
	var radius_note := Label.new()
	radius_note.text = "Diameter aktual: 0,92 m"
	_wheel_radius.value_changed.connect(func(value: float): radius_note.text = "Diameter aktual: %.2f m" % value)
	content.add_child(radius_note)
	var color_row := HBoxContainer.new()
	content.add_child(color_row)
	var color_label := Label.new()
	color_label.text = "Warna badan / livery"
	color_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	color_row.add_child(color_label)
	_livery = ColorPickerButton.new()
	_livery.color = Color(0.55, 0.08, 0.08)
	_livery.custom_minimum_size = Vector2(100, 44)
	_livery.color_changed.connect(func(_color: Color): _refresh_preview())
	color_row.add_child(_livery)
	var section := Label.new()
	section.text = "KOMPOSISI RANGKAIAN"
	section.add_theme_color_override("font_color", Color(0.55, 0.88, 1.0))
	content.add_child(section)
	_composition_label = Label.new()
	_composition_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_composition_label.custom_minimum_size = Vector2(0, 34)
	_composition_label.add_theme_color_override("font_color", Color(0.78, 0.88, 0.94))
	content.add_child(_composition_label)
	var add_row := HBoxContainer.new()
	content.add_child(add_row)
	_vehicle_kind = OptionButton.new()
	_vehicle_kind.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_vehicle_kind.add_item("Lokomotif", Vehicle.Kind.LOCO)
	_vehicle_kind.add_item("Gerbong barang", Vehicle.Kind.BOXCAR)
	_vehicle_kind.add_item("Gerbong tangki", Vehicle.Kind.TANKER)
	add_row.add_child(_vehicle_kind)
	var add_button := Button.new()
	add_button.text = "+ TAMBAH"
	add_button.pressed.connect(func(): add_vehicle_requested.emit(_vehicle_kind.get_selected_id()))
	add_row.add_child(add_button)
	var remove_button := Button.new()
	remove_button.text = "HAPUS TERAKHIR"
	remove_button.pressed.connect(func(): remove_vehicle_requested.emit())
	content.add_child(remove_button)
	var preset_row := HBoxContainer.new()
	content.add_child(preset_row)
	var save_button := Button.new()
	save_button.text = "SIMPAN PRESET"
	save_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save_button.pressed.connect(_save_preset)
	preset_row.add_child(save_button)
	var load_button := Button.new()
	load_button.text = "MUAT PRESET"
	load_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	load_button.pressed.connect(_load_preset)
	preset_row.add_child(load_button)
	var footer := HBoxContainer.new()
	root.add_child(footer)
	var apply := Button.new()
	apply.text = "TERAPKAN KE KERETA"
	apply.custom_minimum_size = Vector2(0, 58)
	apply.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	apply.pressed.connect(func():
		design_applied.emit(_design_data())
		visible = false
	)
	footer.add_child(apply)
	for control in [_engine, _suspension, _wheel, _brake, _wheel_radius]:
		control.connect("item_selected" if control is OptionButton else "value_changed", _refresh_preview)


func _option(parent: GridContainer, caption: String, choices: Array) -> OptionButton:
	var column := VBoxContainer.new()
	parent.add_child(column)
	var label := Label.new()
	label.text = caption
	column.add_child(label)
	var option := OptionButton.new()
	option.custom_minimum_size = Vector2(0, 46)
	for choice in choices:
		option.add_item(choice)
	column.add_child(option)
	return option


func _design_data() -> Dictionary:
	return {
		"engine": _engine.selected,
		"suspension": _suspension.selected,
		"wheel": _wheel.selected,
		"brake": _brake.selected,
		"wheel_radius": _wheel_radius.value * 0.5,
		"livery": _livery.color
	}


func _refresh_preview(_value = null) -> void:
	if _preview_root == null:
		return
	if _preview_vehicle != null and is_instance_valid(_preview_vehicle):
		_preview_vehicle.queue_free()
	_preview_vehicle = Vehicle.new()
	_preview_vehicle.setup(Vehicle.Kind.LOCO)
	_preview_root.add_child(_preview_vehicle)
	var data := _design_data()
	_preview_vehicle.apply_component_design(int(data["suspension"]), int(data["wheel"]), int(data["brake"]))
	_preview_vehicle.set_wheel_radius(float(data["wheel_radius"]))
	_preview_vehicle.set_livery_color(data["livery"])


func _save_preset() -> void:
	var config := ConfigFile.new()
	config.set_value("design", "engine", _engine.selected)
	config.set_value("design", "suspension", _suspension.selected)
	config.set_value("design", "wheel", _wheel.selected)
	config.set_value("design", "brake", _brake.selected)
	config.set_value("design", "wheel_radius", _wheel_radius.value)
	config.set_value("design", "livery", _livery.color)
	var error := config.save("user://train_designer.cfg")
	if error == OK:
		_show_notice("Preset desain berhasil disimpan di perangkat.")
	else:
		_show_notice("Preset gagal disimpan.")


func _load_preset() -> void:
	var config := ConfigFile.new()
	var error := config.load("user://train_designer.cfg")
	if error != OK:
		_show_notice("Belum ada preset tersimpan.")
		return
	_engine.select(clampi(int(config.get_value("design", "engine", 0)), 0, 2))
	_suspension.select(clampi(int(config.get_value("design", "suspension", 1)), 0, 2))
	_wheel.select(clampi(int(config.get_value("design", "wheel", 0)), 0, 2))
	_brake.select(clampi(int(config.get_value("design", "brake", 1)), 0, 2))
	_wheel_radius.value = clampf(float(config.get_value("design", "wheel_radius", 0.92)), 0.76, 1.10)
	_livery.color = config.get_value("design", "livery", Color(0.55, 0.08, 0.08))
	_refresh_preview()
	_show_notice("Preset desain dimuat.")


func _show_notice(message: String) -> void:
	var dialog := AcceptDialog.new()
	dialog.dialog_text = message
	add_child(dialog)
	dialog.confirmed.connect(dialog.queue_free)
	dialog.popup_centered()
