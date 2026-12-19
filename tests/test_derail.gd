extends SceneTree
## Uji tergelincir: lokomotif masuk tikungan R sekitar 30 m pada 11 m/s harus terguling dengan
## penjelasan fisika (L/V, beban roda, percepatan samping). Pada kecepatan rendah tidak boleh tergelincir.
##   godot --headless --fixed-fps 60 --path . --script res://tests/test_derail.gd

var main
var frame := 0
var phase := 0
var loco
var derailed_fast := false
var derailed_slow := false
var text_fast := ""


func _initialize() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)


func _start(speed: float, limit: float, gas: int) -> void:
	var f = main.fleet
	var n = main.network
	var first = n.edges[n.edges.size() - 2]
	if loco != null and is_instance_valid(loco):
		f.consists.erase(loco)
		loco.queue_free()
	loco = f.spawn([Vehicle.Kind.LOCO], first, 28.0, 1)
	f.selected = loco
	loco.max_speed = limit
	loco.throttle = gas
	loco.speed = speed


func _process(_delta: float) -> bool:
	frame += 1
	var n = main.network
	if frame == 3:
		n.finish()
		for p in [Vector3(-60, 0, 40), Vector3(-30, 0, 40), Vector3(-2, 0, 60)]:
			n.tap_build(p)
		n.finish()
		_start(11.0, 22.0, 8)
		phase = 1
		frame = 3
	if phase == 1 and frame > 3:
		if main._msg.text.begins_with("TERGELINCIR"):
			derailed_fast = true
			text_fast = main._msg.text
			phase = 2
			frame = 100
		elif frame > 700:
			phase = 2
			frame = 100
	if phase == 2 and frame == 101:
		_start(4.0, 5.0, 2)
		main._msg.text = ""
		phase = 3
	if phase == 3 and frame > 101:
		if main._msg.text.begins_with("TERGELINCIR"):
			derailed_slow = true
		if frame > 700:
			print(text_fast)
			print("cepat tergelincir=", derailed_fast, " pelan tergelincir=", derailed_slow)
			print("PASS" if derailed_fast and not derailed_slow else "FAIL")
			quit()
	return false
