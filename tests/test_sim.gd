extends SceneTree
## Uji simulasi tanpa layar (headless). Jalankan dari folder proyek:
##   godot --headless --fixed-fps 60 --path . --script res://tests/test_sim.gd
## Skenario: alihkan wesel ke cabang, dekati gerbong dengan kecepatan langsir sampai terkopel,
## balik arah dan tarik gerbong keluar, lalu lepas kopel. Cetak PASS atau FAIL di akhir.
## Catatan: error "mesh_get_surface_count" / "Parameter m is null" berasal dari renderer dummy
## mode headless dan bisa diabaikan.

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
		f.selected.max_speed = 3.5
		f.selected.running = true
		phase = 1
	if phase == 1 and main._msg.text.begins_with("Terkopel"):
		coupled = f.consists.size() == 1 and f.selected.vehicles.size() == 3
		f.selected.running = false
		stop_frame = frame
		phase = 2
	if phase == 2 and frame > stop_frame + 60 and f.selected.speed < 0.05:
		f.reverse_selected()
		f.selected.max_speed = 10.0
		f.selected.running = true
		stop_frame = frame
		phase = 3
	if phase == 3 and frame - stop_frame > 900:
		f.selected.running = false
		stop_frame = frame
		phase = 4
	if phase == 4 and frame - stop_frame > 120:
		var s = f.selected
		var tip = (s.vehicles[0].rear_tip() + s.vehicles[1].front_tip()) * 0.5
		uncoupled = f.uncouple_near(tip) and f.consists.size() == 2
		print("coupled=", coupled, " uncoupled=", uncoupled)
		print("PASS" if coupled and uncoupled else "FAIL")
		quit()
	if frame > 6000:
		print("FAIL (timeout di fase ", phase, ")")
		quit()
	return false
