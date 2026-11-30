extends "res://tests/bot.gd"
## Difficulty, random loot, bottles, scares, chase music, vibration and the results screen.
##   godot --headless -- --run=extras --touch

func screen_text() -> String:
	var out := ""
	for l in game.hud.screen.find_children("*", "Label", true, false):
		out += (l as Label).text + "\n"
	return out

func buttons() -> Array:
	var out: Array = []
	for b in game.hud.screen.find_children("*", "Button", true, false):
		if not b.is_queued_for_deletion():
			out.append((b as Button).text)
	return out

## Puts an extra item at a spot and checks it can really be walked to and picked up.
func try_spot(kind: String, spot: Array) -> void:
	var id: int = game.level._next_pickup
	game.level._pickup(kind, spot[0], "اختبار")
	await tick(2)
	var it: Interactable = game.level.pickups[id].nodes[2]
	var label := "%s spot %s" % [kind, spot[0]]
	check(await walk_to(spot[1]), "reach " + label + "  (now %s)" % game.player.global_position)
	game.player.face(it.global_position)
	await tick(6)
	check(game.player.target == it, "aim at " + label + "  (target %s)" % [game.player.target.get_prompt() if game.player.target else "none"])
	game.level.remove_pickup(id)
	await tick(2)

func _run() -> void:
	while not game.booted:
		await get_tree().process_frame

	# ---- difficulty and the seeded layout
	check(game.difficulty == Rules.NORMAL and "الصعوبة: عادي" in buttons(), "menu offers the difficulty")
	game.cycle_difficulty()
	check(game.difficulty == Rules.NIGHTMARE and float(game.rules.sprint) > 3.4, "cycles to nightmare")
	game.cycle_difficulty()
	check(game.difficulty == Rules.EASY and float(game.rules.sprint) < 3.0, "then to easy")
	game.cycle_difficulty()
	var seen := {}
	for i in 60:
		var a := Rules.layout(i, Rules.NORMAL)
		check_quiet(a == Rules.layout(i, Rules.NORMAL), "same seed, same layout")
		for f in a.fuses:
			seen[f[0]] = true
	check(seen.size() == 9, "every fuse spot is used by some seed (%d of 9)" % seen.size())
	check(Rules.layout(3, Rules.EASY).bottles.size() == 7 and Rules.layout(3, Rules.NIGHTMARE).bottles.size() == 3, "fewer bottles when harder")

	game.start()
	game.monster.set_physics_process(false)
	await tick(20)
	var p: Player = game.player
	p.give_torch()
	var count := {"fuse": 0, "bottle": 0}
	for e in game.level.pickups.values():
		if count.has(e.kind):
			count[e.kind] += 1
	check(count.fuse == 3 and count.bottle == 5, "round has 3 fuses and 5 bottles %s" % count)
	for id in game.level.pickups.keys():
		if game.level.pickups[id].kind in ["fuse", "bottle"]:
			game.level.remove_pickup(id)
	await tick(3)
	for zone in Rules.FUSE_SPOTS:
		for spot in zone:
			p.global_position = Vector3(0, 0, -16.5)
			await try_spot("fuse", spot)
	for spot in Rules.BOTTLE_SPOTS:
		p.global_position = Vector3(0, 0, -16.5) if spot[1].z < 1.0 else Vector3(0, 0, 4.0)
		if spot[1].x > 1.7 and spot[1].z > 2.5:
			p.global_position = Vector3(0, 0, 4.5)
		await try_spot("bottle", spot)

	# ---- carrying and throwing bottles
	var ids: Array = []
	for i in 3:
		ids.append(game.level._next_pickup)
		game.level._pickup("bottle", Vector3(i, 0.0, 20), "اختبار")
	check(not game.hud.touch._buttons().has("bottle"), "no bottle on screen while empty handed")
	for i in 3:
		game.take_pickup(ids[i])
	check(p.bottles == 2 and game.level.pickups.has(ids[2]), "carries two at most, the third stays")
	check(game.hud.touch._buttons().has("bottle"), "bottle appears on screen when carried")
	p.global_position = Vector3(0, 0, -3.0)
	p.face(Vector3(0, 1.4, -12))
	await tick(10)
	var m: Monster = game.monster
	m.set_physics_process(true)
	m.appear(Vector3(9.5, 0, -16.5))
	m.state = Monster.State.PATROL
	m.rotation.y = PI * 0.5
	m.path = PackedVector3Array()
	m.timer = -100.0
	game.player.immune_time = 0.0
	var at: Vector2 = game.hud.touch._buttons()["bottle"][0]
	for pressed in [true, false]:
		var e := InputEventScreenTouch.new()
		e.index = 4
		e.position = get_viewport().get_final_transform() * at
		e.pressed = pressed
		Input.parse_input_event(e)
		for i in 3:
			await get_tree().process_frame
	await tick(4)
	check(p.bottles == 1 and game.stats.thrown == 1, "tapping the bottle throws it")
	for i in 600:
		await tick()
		if m.state == Monster.State.INVESTIGATE:
			break
	check(m.state == Monster.State.INVESTIGATE and m.target.z < -6.0, "the smash draws the hunter (state %d, target %s)" % [m.state, m.target])
	check(get_tree().get_nodes_in_group("litter").size() >= 1, "broken glass stays on the floor")

	# a bottle in the face makes it reel
	m.appear(Vector3(0, 0, -6.0))
	m.state = Monster.State.PATROL
	m.set_physics_process(false)
	p.global_position = Vector3(0, 0, -3.0)
	p.face(Vector3(0, 1.75, -6.0))
	await tick(200)
	p.throw_bottle()
	for i in 200:
		await tick()
		if m.stun > 0.0:
			break
	check(m.stun > 2.0, "a direct hit staggers it")
	m.set_physics_process(true)
	var held := m.global_position
	await tick(110)      # under two seconds of game time; it reels for 2.8
	check(m.global_position.distance_to(held) < 0.05 and game.state == "play", "staggered hunter stands still")
	m.vanish()

	# ---- scares
	var sc: Scares = game.scares
	check(sc != null, "solo game has a scare director")
	check(sc.trigger("blackout", p) and game.level.dark(), "blackout starts")
	await tick(10)
	var lit := 0.0
	for d in game.level.lights:
		lit += d.light.light_energy
	check(lit < 0.01, "all lamps are out during a blackout (%.2f)" % lit)
	await get_tree().create_timer(6.0).timeout
	check(not game.level.dark(), "lamps come back")
	check(sc.trigger("whisper", p), "whisper behind the player")
	p.global_position = Vector3(0, 0, -7.5)
	for d in game.level.doors:
		d.set_open(d == game.level.doors[3])     # only this one stands open
	await tick(80)
	check(sc.trigger("slam", p) and not game.level.doors[3].is_open, "a nearby open door slams")
	check(sc.trigger("knock", p), "knocking on a closed door")
	p.global_position = game.level.doors[3].center() + Vector3(0.5, 0, 0)
	game.level.doors[3].set_open(true)
	await tick(80)
	for d in game.level.doors:
		if d != game.level.doors[3]:
			d.set_open(false)
	await tick(80)
	check(not sc.trigger("slam", p), "never slams a door someone is standing at")

	# ---- chase music and vibration
	game.player.immune_time = 0.0
	p.global_position = Vector3(0, 0, -3.0)
	m.appear(Vector3(0, 0, -12.0))
	m.set_physics_process(false)
	m.state = Monster.State.CHASE
	game.last_buzz = 0
	for i in 40:
		await get_tree().process_frame
	await get_tree().create_timer(2.0).timeout
	check(game.chasing and game.audio.chase.playing, "chase music starts")
	check(game.last_buzz > 0 and game.stats.chases == 1, "phone buzzes and the chase is counted (%d ms, %d)" % [game.last_buzz, game.stats.chases])
	m.vanish()
	await get_tree().create_timer(12.0).timeout
	check(not game.audio.chase.playing, "music drains away")
	game.vibrate = false
	game.last_buzz = 0
	game.buzz(50)
	check(game.last_buzz == 0, "vibration can be turned off")

	# ---- results
	game.run_time = 125.0
	game.best.clear()
	game.win()
	var text := screen_text()
	check("02:05" in text and "رقم قياسي جديد" in text and "زجاجات رميتها: 2" in text, "win screen shows time, record and stats")
	check("القائمة الرئيسية" in buttons(), "results lead back to the menu")
	game.run_time = 300.0
	check(not game.record_time() and is_equal_approx(game.best[Rules.NORMAL], 125.0), "a slower run keeps the old record")
	print("RESULT: %d failure(s)" % fails)
	get_tree().quit(1 if fails else 0)

func check_quiet(ok: bool, what: String) -> void:
	if not ok:
		check(false, what)
