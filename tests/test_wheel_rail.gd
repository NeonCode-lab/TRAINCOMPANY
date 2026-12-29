extends SceneTree
## Regresi numerik roda-rel: tikungan normal aman, tikungan ekstrem menghasilkan unloading,
## dan arah tikungan kiri/kanan harus simetris.

func _initialize() -> void:
	WheelRail.wet = false
	var safe_left := WheelRail.evaluate(Vehicle.Kind.LOCO, 90000.0, 11.0, 1.0 / 90.0, 1.2, 1.0)
	var safe_right := WheelRail.evaluate(Vehicle.Kind.LOCO, 90000.0, 11.0, -1.0 / 90.0, 1.2, 1.0)
	var extreme := WheelRail.evaluate(Vehicle.Kind.LOCO, 90000.0, 14.0, 1.0 / 30.0, 1.2, 1.0)
	var safe_ok := float(safe_left["unload"]) < 0.5 and float(safe_left["lv"]) < float(safe_left["limit"])
	var symmetric := absf(float(safe_left["unload"]) - float(safe_right["unload"])) < 0.0001
	var lv_symmetric := absf(float(safe_left["lv"]) - float(safe_right["lv"])) < 0.0001
	var ratio_consistent := absf(float(safe_left["lv"]) - float(safe_left["flange_force"]) / maxf(float(safe_left["q_out"]), 1.0)) < 0.0001
	var extreme_ok := float(extreme["unload"]) > 0.98 and float(extreme["flange_force"]) > 0.0
	print("safe unload=", safe_left["unload"], " L/V=", safe_left["lv"], " Nadal=", safe_left["limit"])
	print("extreme unload=", extreme["unload"], " flange force=", extreme["flange_force"])
	print("safe=", safe_ok, " symmetric=", symmetric, " L/V symmetric=", lv_symmetric, " ratio=", ratio_consistent, " extreme=", extreme_ok)
	if safe_ok and symmetric and lv_symmetric and ratio_consistent and extreme_ok:
		print("PASS")
		quit(0)
	else:
		print("FAIL")
		quit(1)
