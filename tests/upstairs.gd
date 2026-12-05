extends "res://tests/bot.gd"
## The first floor: the stairs can be climbed on foot, the hunter follows between floors,
## and the floors hide each other.
##   godot --headless -- --run=upstairs

func _run() -> void:
	while not game.booted:
		await get_tree().process_frame
	game.start()
	game.monster.set_physics_process(false)
	await tick(20)
	var p: Player = game.player
	var m: Monster = game.monster
	p.give_torch()
	var lv: Level = game.level

	check(lv.doors.size() >= 17, "the first floor has its own doors (%d in all)" % lv.doors.size())
	check(lv.plan_up.size() > 30, "and its own walls (%d)" % lv.plan_up.size())
	check(UpperFloor.ROOMS.size() == 8, "eight numbered rooms")

	# up the stairs on foot
	var reached := await walk_to(Vector3(7.2, Level.UP_Y, 1.35))
	if not reached:
		var sp := p.get_world_3d().direct_space_state
		print("stopped at ", p.global_position, " on floor: ", p.is_on_floor())
		for h in [0.1, 0.4, 0.9, 1.5]:
			var hit := sp.intersect_ray(PhysicsRayQueryParameters3D.create(p.global_position + Vector3(0, h, 0), p.global_position + Vector3(0, h, 1.0), 1))
			print("  fwd at ", h, ": ", (hit.collider.get_parent().name + " " + str(hit.collider.get_child(0).shape.size) + " at " + str(hit.collider.global_position)) if not hit.is_empty() else "clear")
	check(reached, "walks to the top of the stairs")
	check(p.global_position.y > Level.UP_Y - 0.15, "and stands on the first floor (y %.2f)" % p.global_position.y)
	check(lv.floor_of(p.global_position) == 1, "the level knows it")
	# from there to a room at the far end of the corridor
	var corridor := await walk_to(Vector3(0.0, Level.UP_Y, -24.0))
	if not corridor:
		print("stopped at ", p.global_position, " path ", lv.find_path(p.global_position, Vector3(0.0, Level.UP_Y, -24.0)).slice(0, 10))
	check(corridor, "walks the first-floor corridor")
	check(await walk_to(Vector3(-5.3, Level.UP_Y, -20.5)), "into room 206")
	# and back down
	var down := await walk_to(Vector3(6.0, 0.0, -3.0))
	if not down:
		print("stopped at ", p.global_position)
	check(down, "walks back down to the storage room")
	check(p.global_position.y < 0.2, "and is on the ground again (y %.2f)" % p.global_position.y)

	# the floors hide each other
	p.global_position = Vector3(0.0, Level.UP_Y, -9.0)
	m.appear(Vector3(0.0, 0.0, -9.0))
	m.state = Monster.State.PATROL
	await tick(5)
	check(not m.can_see(p), "no seeing through the floor")
	check(not m.can_reach(p), "and no catching through it")

	# the hunter climbs after somebody upstairs
	game.monster.set_physics_process(true)
	p.global_position = Vector3(-6.0, 0.0, -24.0)       # far away behind closed doors, so the hunter keeps to its errand
	m.vanish()
	m.appear(Vector3(0.0, 0.0, -10.0))
	m.state = Monster.State.INVESTIGATE
	m._go(Vector3(0.0, Level.UP_Y, -14.0))
	var arrived := false
	for i in 60 * 60:
		await tick()
		if m.global_position.distance_to(Vector3(0.0, Level.UP_Y, -14.0)) < 1.0:
			arrived = true
			break
	check(arrived, "the hunter climbs to the first floor (at %s)" % m.global_position)
	m.state = Monster.State.INVESTIGATE
	m._go(Vector3(0.0, 0.0, -3.0))
	arrived = false
	for i in 60 * 60:
		await tick()
		if m.global_position.distance_to(Vector3(0.0, 0.0, -3.0)) < 1.0:
			arrived = true
			break
	check(arrived, "and comes back down (at %s)" % m.global_position)
	print("RESULT: %d failure(s)" % fails)
	get_tree().quit(1 if fails else 0)
