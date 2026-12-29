class_name CameraRig
extends Node3D
## Kamera bebas (gestur sentuh) dan kamera bogie (orbit mengelilingi bogie,
## termasuk sudut rendah di antara rel untuk melihat roda dan rangka bogie).

signal tapped(screen_position: Vector2)

enum Mode { FREE, BOGIE }

const BOGIE_CENTER := Vector3(0.0, 1.25, 0.0)

var mode := Mode.FREE
var camera := Camera3D.new()
var target: Node3D

var yaw := 0.5
var pitch := -0.31
var orbit_yaw := 0.9
var orbit_pitch := -0.35
var orbit_dist := 7.0

var _touches := {}
var _tap_start := Vector2.ZERO
var _tap_time := 0
var _tap_valid := false


func _ready() -> void:
	process_priority = 10  # jalan setelah kereta bergerak
	camera.near = 0.05
	camera.far = 3000.0
	add_child(camera)
	camera.make_current()
	position = Vector3(12.0, 8.0, 22.0)
	_apply_free()


func set_mode(new_mode: Mode) -> void:
	mode = new_mode
	if mode == Mode.FREE:
		_apply_free()


func _apply_free() -> void:
	rotation = Vector3(pitch, yaw, 0.0)
	camera.transform = Transform3D.IDENTITY


func _process(_delta: float) -> void:
	if mode != Mode.BOGIE or target == null or not target.is_visible_in_tree():
		return
	var rot := Basis.from_euler(Vector3(orbit_pitch, orbit_yaw, 0.0))
	var offset := rot * Vector3(0.0, 0.0, orbit_dist)
	offset.y = maxf(offset.y, 0.55 - BOGIE_CENTER.y)  # jangan tembus tanah
	var local_pos := BOGIE_CENTER + offset
	var look := Basis.looking_at(BOGIE_CENTER - local_pos, Vector3.UP)
	camera.global_transform = target.global_transform * Transform3D(look, local_pos)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed:
			_touches[t.index] = t.position
			if _touches.size() == 1:
				_tap_start = t.position
				_tap_time = Time.get_ticks_msec()
				_tap_valid = true
			else:
				_tap_valid = false
		elif _touches.has(t.index):
			var quick := Time.get_ticks_msec() - _tap_time < 350
			if _touches.size() == 1 and _tap_valid and quick and t.position.distance_to(_tap_start) < 16.0:
				tapped.emit(t.position)
			_touches.erase(t.index)
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if not _touches.has(d.index):
			return
		var before := _touches.duplicate()
		_touches[d.index] = d.position
		if _touches.size() == 1:
			_one_finger(d.relative)
		elif _touches.size() == 2:
			_two_fingers(before)


func _one_finger(rel: Vector2) -> void:
	if mode == Mode.FREE:
		yaw -= rel.x * 0.004
		pitch = clampf(pitch - rel.y * 0.004, -1.5, 1.5)
		_apply_free()
	else:
		orbit_yaw -= rel.x * 0.006
		orbit_pitch = clampf(orbit_pitch - rel.y * 0.006, -1.2, 0.1)


func _two_fingers(before: Dictionary) -> void:
	var keys := _touches.keys()
	var a: int = keys[0]
	var b: int = keys[1]
	var old_a: Vector2 = before[a]
	var old_b: Vector2 = before[b]
	var new_a: Vector2 = _touches[a]
	var new_b: Vector2 = _touches[b]
	var pan := (new_a + new_b) * 0.5 - (old_a + old_b) * 0.5
	var zoom := new_a.distance_to(new_b) - old_a.distance_to(old_b)
	if mode == Mode.FREE:
		var k := maxf(position.y, 3.0) * 0.004
		var bs := global_transform.basis
		position += (-bs.x * pan.x + bs.y * pan.y - bs.z * zoom * 2.0) * k
		position.y = maxf(position.y, 0.5)
	else:
		orbit_dist = clampf(orbit_dist - zoom * 0.01, 3.5, 12.0)
