extends SceneTree
## Uji rel standar mengikuti kontur tanah naik-turun tanpa undakan atau grade berlebih.

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var terrain := Terrain.new()
	root.add_child(terrain)
	# Profil bukit/lembah halus dengan kelandaian maksimum di bawah 4%.
	for iz in Terrain.RES:
		var z := float(iz) * Terrain.STEP - Terrain.HALF
		var height := 0.02 * z + 0.8 * sin(z / 60.0)
		for ix in Terrain.RES:
			terrain.heights[iz * Terrain.RES + ix] = height
	terrain._dirty = false

	var start := TrackNode.new()
	var finish := TrackNode.new()
	start.pos = Vector3(0.0, terrain.height_at(0.0, -80.0), -80.0)
	finish.pos = Vector3(0.0, terrain.height_at(0.0, 80.0), 80.0)
	var edge := TrackEdge.new()
	edge.setup(start, finish, Vector3.FORWARD, Vector3.BACK, terrain)

	var max_error := 0.0
	var has_uphill_tangent := false
	var has_downhill_tangent := false
	var s := 0.0
	while s <= edge.length:
		var p := edge.point_at(s)
		max_error = maxf(max_error, absf(p.y - terrain.height_at(p.x, p.z)))
		var tangent := edge.tangent_at(s)
		has_uphill_tangent = has_uphill_tangent or tangent.y > 0.005
		has_downhill_tangent = has_downhill_tangent or tangent.y < -0.005
		s += 0.5

	var endpoint_ok := edge.point_at(0.0).distance_to(start.pos) < 0.01 and edge.point_at(edge.length).distance_to(finish.pos) < 0.01
	var profile_ok := max_error < 0.08 and has_uphill_tangent and has_downhill_tangent
	var grade_ok := edge.grade() < 0.04
	print("track length=", edge.length, " max terrain error=", max_error, " grade=", edge.grade() * 100.0, "%")
	print("endpoints=", endpoint_ok, " follows hills=", profile_ok, " standard grade=", grade_ok)
	if endpoint_ok and profile_ok and grade_ok:
		print("PASS")
		quit(0)
	else:
		print("FAIL")
		quit(1)
