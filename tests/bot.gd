extends Node
## Automated play-through: walks the real level with real collisions and uses every objective.
##   godot --headless -- --run=bot
var game: Node
var fails := 0

func _ready() -> void:
	Engine.physics_ticks_per_second = 240
	Engine.time_scale = 4.0
	Engine.max_physics_steps_per_frame = 32
	_run.call_deferred()

func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1

func tick(n := 1) -> void:
	for i in n:
		await get_tree().physics_frame

func walk_to(goal: Vector3) -> bool:
	var p: Player = game.player
	var path: PackedVector3Array = game.level.find_path(p.global_position, goal)
	var i := 0
	var budget := 60 * 150
	var last := p.global_position
	var still := 0
	while i < path.size() and budget > 0:
		budget -= 1
		var to := path[i] - p.global_position
		to.y = 0
		if to.length() < 0.2:
			i += 1
			continue
		for d in game.level.doors:
			if not d.is_open and not d.locked and d.center().distance_to(p.global_position) < 1.25:
				p.auto_move = Vector2.ZERO
				p.face(d.leaf.global_position)
				await tick(4)
				if p.target == d.leaf:
					p.interact()
					await tick(75)
		p.yaw = atan2(-to.x, -to.z)
		p.pitch = 0.0
		p.auto_move = Vector2(0, -1)
		await tick()
		if budget % 60 == 0:
			still = still + 1 if p.global_position.distance_to(last) < 0.15 else 0
			last = p.global_position
			if still >= 4:
				break
	p.auto_move = Vector2.ZERO
	await tick(10)
	var flat := p.global_position - (path[path.size() - 1] if path.size() else goal)
	flat.y = 0
	return flat.length() < 0.45

func find_item(kind: String, near: Vector3) -> Interactable:
	var best: Interactable = null
	for c in game.level.get_children():
		if c is Interactable and c.get_meta("kind", "") == kind and not c.is_queued_for_deletion():
			if best == null or c.global_position.distance_to(near) < best.global_position.distance_to(near):
				best = c
	return best

## stand: where to walk. Then aim at the item and require the crosshair to really pick it.
func take(kind: String, item_pos: Vector3, stand: Vector3) -> void:
	var label := "%s at %s" % [kind, item_pos]
	check(await walk_to(stand), "reach " + label + "  (now %s)" % game.player.global_position)
	var it := find_item(kind, item_pos)
	game.player.face(it.global_position)
	await tick(6)
	check(game.player.target == it, "aim at " + label + "  (target %s)" % [game.player.target.get_prompt() if game.player.target else "none"])
	if game.player.target == it:
		game.player.interact()
	await tick(4)

func _run() -> void:
	while not game.booted:
		await get_tree().process_frame
	game.start()
	game.monster.set_physics_process(false)   # route test first, hunter tests afterwards
	await tick(20)
	await take("flashlight", Vector3(-2.45, 0.78, 4.3), Vector3(-1.55, 0, 4.1))
	check(game.player.has_torch, "flashlight collected")
	await take("note", Vector3(-2.47, 0.73, 4.7), Vector3(-1.55, 0, 4.7))
	check(game.state == "note", "note opens")
	game.hud.close_note()
	await take("battery", Vector3(-3.75, 0.66, 0.4), Vector3(-3.7, 0, -0.75))
	await take("battery", Vector3(2.35, 1.23, -6.4), Vector3(2.5, 0, -5.4))
	await take("note", Vector3(2.35, 1.19, -6.2), Vector3(2.9, 0, -5.6))
	if game.state == "note": game.hud.close_note()
	var spots: Array = game.level.loot.fuses
	await take("fuse", spots[0][0], spots[0][1])
	await take("note", Vector3(-5.9, 0.795, -10.55), Vector3(-4.75, 0, -10.4))
	if game.state == "note": game.hud.close_note()
	await take("battery", Vector3(7.7, 0.945, -10.1), Vector3(6.9, 0, -10.0))
	await take("battery", Vector3(-9.8, 0.91, -17.35), Vector3(-9.7, 0, -16.35))
	await take("fuse", spots[1][0], spots[1][1])
	await take("fuse", spots[2][0], spots[2][1])
	await take("battery", Vector3(4.2, 0.93, -24.5), Vector3(3.4, 0, -24.4))
	check(game.found == 3 and game.carried == 3, "three fuses carried")
	check(game.level.exit_door.locked, "exit locked before power")
	check(await walk_to(Vector3(-0.55, 0, -28.6)), "reach fuse panel")
	game.player.face(Vector3(-1.4, 1.35, -28.6))
	await tick(6)
	check(game.player.target != null and game.player.target.get_prompt() == "تركيب الفيوز", "panel prompt")
	game.player.interact()
	await tick(10)
	check(game.level.powered and not game.level.exit_door.locked, "power restored, exit unlocked")
	check(await walk_to(Vector3(0, 0, -29.2)), "reach exit door")
	if not game.level.exit_door.is_open:      # walk_to may have opened it already
		game.player.face(game.level.exit_door.leaf.global_position)
		await tick(6)
		check(game.player.target == game.level.exit_door.leaf, "aim at exit door")
		game.player.interact()
	await tick(90)
	check(game.level.exit_door.is_open, "exit door opens")
	game.player.yaw = 0.0
	game.player.auto_move = Vector2(0, -1)
	await tick(140)
	game.player.auto_move = Vector2.ZERO
	check(game.state == "won", "escape -> win screen (pos %s)" % game.player.global_position)

	# ---- hunter tests
	var m: Monster = game.monster
	game.hud.close_screen()
	game.state = "play"
	game.player.frozen = false
	m.set_physics_process(true)

	# locker: hidden player is neither seen nor caught
	game.player.global_position = Vector3(0.3, 0, -0.35)
	m.appear(Vector3(0, 0, -10))
	m.state = Monster.State.PATROL
	m.rotation.y = PI
	game.player.enter_locker(game.level.lockers[0])
	m.rotation.y = 0.0
	await tick(120)
	check(not m.can_see_player() and game.state == "play", "hidden in locker is invisible")
	game.player.interact()
	await tick(10)
	check(not game.player.hidden, "can leave locker")
	var q: Vector3 = game.player.global_position
	await tick(5)
	check(absf(q.x - game.player.global_position.x) < 0.1, "not pushed after leaving locker")

	# patrol never gets stuck
	m.vanish()
	game.player.global_position = Vector3(0, 0, 6.5)
	for d in game.level.doors:
		d.set_open(false)
	game.level.doors[0].locked = true      # keep the hunter out of room 13 for this test
	m.appear(Vector3(0, 0, -10))
	m.state = Monster.State.PATROL
	var travelled := 0.0
	var prev := m.global_position
	var bad := 0
	for i in 60 * 90:
		await tick()
		travelled += m.global_position.distance_to(prev)
		prev = m.global_position
		var c: Vector2i = game.level.to_cell(prev)
		if Rect2(6.3, -6.4, 1.8, 7.5).has_point(Vector2(prev.x, prev.z)):
			continue         # on the stairs, which the route grids treat as solid
		if game.level._grid(game.level.floor_of(prev)).is_point_solid(c):
			bad += 1
	check(travelled > 45.0, "patrol keeps moving (%.1f m in 90 s)" % travelled)
	check(bad < 60, "patrol stays out of walls and furniture (%d frames)" % bad)
	game.level.doors[0].locked = false

	# chase and catch
	game.player.global_position = Vector3(0, 0, -3.0)
	m.appear(Vector3(0, 0, -9.0))
	m.state = Monster.State.PATROL
	m.path = PackedVector3Array()
	m.timer = 0.0
	m.rotation.y = 0.0
	game.player.face(Vector3(0, 1.6, -9))
	var chased := false
	for i in 60 * 14:
		await tick()
		chased = chased or m.state == Monster.State.CHASE
		if game.state != "play":
			break
	check(chased, "sees the player and gives chase")
	check(game.state == "caught" or game.state == "over", "catches a player who stands still")
	for i in 600:
		await get_tree().process_frame
		if game.state == "over":
			break
	check(game.state == "over", "game over screen")
	print("RESULT: %d failure(s)" % fails)
	get_tree().quit(1 if fails else 0)
