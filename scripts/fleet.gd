class_name Fleet
extends Node3D
## Patch note: replace only the spawn() function in scripts/fleet.gd with this version.

func spawn(kinds: Array, edge: TrackEdge, front_u: float, dir := 1) -> Consist:
	var c := Consist.new()
	c.network = network
	_serial += 1
	c.serial = _serial
	for k in kinds:
		if int(k) < 0 or int(k) >= Vehicle.Kind.size():
			push_error("Fleet.spawn: jenis kendaraan tidak valid: %s" % str(k))
			continue
		var v := Vehicle.new()
		v.setup(int(k))
		v.visible = true
		v._body.visible = true
		c.add_vehicle(v)
	if c.vehicles.is_empty():
		c.queue_free()
		return null
	c.trail = [{"edge": edge, "dir": dir}]
	c.front_u = clampf(front_u, 0.0, edge.length)
	_extend_back(c)
	add_child(c)
	consists.append(c)
	c.visible = true
	c.refresh_poses()
	# Re-apply after the node has entered the scene tree; this avoids stale transforms
	# when spawn() is called during input or while the scene is being initialized.
	c.call_deferred("refresh_poses")
	if c.has_loco():
		selected = c
	selection_changed.emit()
	return c
