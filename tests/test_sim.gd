extends SceneTree
## Uji simulasi tanpa layar (headless). Jalankan dari folder proyek:
##   godot --headless --fixed-fps 60 --path . --script res://tests/test_sim.gd
## Skenario (memakai kontrol masinis dan fisika): alihkan wesel ke cabang, dekati gerbong dengan
## batas Merayap sampai terkopel lewat benturan, rem sampai berhenti, balik arah, tarik gerbong
## keluar lewat wesel, berhenti, lepas rem supaya kopel kendor, lalu lepas kopel. Cetak PASS atau FAIL.
## Error "mesh_get_surface_count" / "Parameter m is null" berasal dari renderer dummy mode headless.

var main
var frame := 0
var phase := 0
var stop_frame := 0
var coupled := false
var uncoupled := false


func _initialize() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)


func _process(_delta: float) -> bool:
	frame += 1
	var f = main.fleet
	if phase == 0 and frame == 5:
		main.network.tap_switch(main.network.nodes[1].pos)
		f.selected.max_speed = 1.5
		f.selected.throttle = 2
		phase = 1
	if phase == 1 and main._msg.text.begins_with("Terkopel"):
		coupled = f.consists.size() == 1 and f.selected.vehicles.size() == 3
		f.selected.throttle = 0
		f.selected.brake_cmd = 1.0
		stop_frame = frame
		phase = 2
		main._msg.text = ""
	if phase == 2 and frame > stop_frame + 60 and f.selected.speed < 0.02:
		f.reverse_selected()
		f.selected.brake_cmd = 0.0
		f.selected.max_speed = 10.0
		f.selected.throttle = 3
		stop_frame = frame
		phase = 3
	if phase == 3 and f.selected.vehicles[0].center.x < -52.0:
		f.selected.throttle = 0
		f.selected.brake_cmd = 1.0
		stop_frame = frame
		phase = 4
	if phase == 4 and frame - stop_frame == 400:
		f.selected.brake_cmd = 0.0
	if phase == 4 and frame - stop_frame > 700:
		var s = f.selected
		var tip = (s.vehicles[0].rear_tip() + s.vehicles[1].front_tip()) * 0.5
		uncoupled = f.uncouple_near(tip) and f.consists.size() == 2
		print("coupled=", coupled, " uncoupled=", uncoupled)
		print("PASS" if coupled and uncoupled else "FAIL")
		quit()
	if frame > 9000:
		print("FAIL (timeout di fase ", phase, ")")
		quit()
	return false
