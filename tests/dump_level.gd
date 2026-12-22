extends "res://tests/bot.gd"
## Dumps the real level (colliders, lights, doors, spots) for the PS4 port.  godot --headless -- --run=dump_level
func _run() -> void:
	while not game.booted:
		await get_tree().process_frame
	game.start()
	await tick(5)
	var lv: Level = game.level
	var boxes: Array = []
	var stack: Array = [lv]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if n is StaticBody3D and n.get_child_count() > 0 and n.get_child(0) is CollisionShape3D:
			var sh = n.get_child(0).shape
			if sh is BoxShape3D:
				var t: Transform3D = n.global_transform
				var bs: Basis = t.basis.orthonormalized()
				var sz: Vector3 = sh.size
				boxes.append([snappedf(t.origin.x, 0.001), snappedf(t.origin.y, 0.001), snappedf(t.origin.z, 0.001), snappedf(sz.x, 0.001), snappedf(sz.y, 0.001), snappedf(sz.z, 0.001), snappedf(bs.x.x,0.0001), snappedf(bs.x.y,0.0001), snappedf(bs.x.z,0.0001), snappedf(bs.y.x,0.0001), snappedf(bs.y.y,0.0001), snappedf(bs.y.z,0.0001), snappedf(bs.z.x,0.0001), snappedf(bs.z.y,0.0001), snappedf(bs.z.z,0.0001), n.collision_layer])
	var lights: Array = []
	stack = [lv]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if n is OmniLight3D or n is SpotLight3D:
			var p := (n as Light3D).global_position
			lights.append([snappedf(p.x, 0.01), snappedf(p.y, 0.01), snappedf(p.z, 0.01), snappedf((n as Light3D).light_energy, 0.01), snappedf((n as Light3D).get("omni_range") if n is OmniLight3D else (n as SpotLight3D).spot_range, 0.1), (n as Light3D).light_color.to_html(false), n is SpotLight3D])
	var doors: Array = []
	for d in lv.doors:
		doors.append([snappedf(d.global_position.x, 0.01), snappedf(d.global_position.y, 0.01), snappedf(d.global_position.z, 0.01), snappedf(rad_to_deg(d.global_rotation.y), 1.0), d.width])
	var out := {"boxes": boxes, "lights": lights, "doors": doors, "plan": lv.plan.size(), "stair_x": [Level.STAIR_X.x, Level.STAIR_X.y], "stair_z": [Level.STAIR_Z.x, Level.STAIR_Z.y], "up_y": Level.UP_Y, "patrol": Array(Level.PATROL).map(func(v): return [v.x, v.y, v.z])}
	var f := FileAccess.open("/tmp/level_dump.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(out))
	f.close()
	print("DUMP boxes=%d lights=%d doors=%d" % [boxes.size(), lights.size(), doors.size()])
	check(true, "dumped")
