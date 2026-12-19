extends SceneTree
## Uji tabrakan menyapu: loko gas penuh menuju gerbong yang diparkir di jalur utama. Tidak boleh ada
## kendaraan dari rangkaian berbeda yang saling menembus (jarak sepanjang rel >= 15,5 m) di frame rate
## berapa pun. Jalankan dengan --fixed-fps 60, 20, atau 10:
##   godot --headless --fixed-fps 10 --path . --script res://tests/test_collision.gd

var main
var frame := 0
var min_gap := 999.0
var placed := false


func _initialize() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)


func _process(_delta: float) -> bool:
	frame += 1
	var f = main.fleet
	var n = main.network
	if frame == 3:
		var e = n.edges[2]
		placed = f.place_vehicle(1, e.point_at(e.length * 0.8))
		f.selected.max_speed = 22.0
		f.selected.throttle = 8
	if frame > 3:
		for i in f.consists.size():
			for j in range(i + 1, f.consists.size()):
				for a in f.consists[i].vehicles:
					for b in f.consists[j].vehicles:
						var d: Vector3 = b.center - a.center
						var along: float = d.dot(a.forward)
						if (d - a.forward * along).length() < 2.5:
							min_gap = minf(min_gap, absf(along))
	if frame > 1500:
		print("jarak terkecil sepanjang rel: ", snapped(min_gap, 0.1), " m, gerbong ditaruh: ", placed)
		print("PASS" if placed and min_gap >= 15.5 else "FAIL")
		quit()
	return false
