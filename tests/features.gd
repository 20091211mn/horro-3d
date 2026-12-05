extends "res://tests/bot.gd"
## Version 1.8: sneaking, holding the breath, lockers being checked, the map, the phone's back
## button and fingers that lift while the controls are away.
##   godot --headless -- --run=features --touch

func finger(index: int, pos: Vector2, pressed: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.position = get_viewport().get_final_transform() * pos
	e.pressed = pressed
	Input.parse_input_event(e)

func settle(n := 4) -> void:
	for i in n:
		await get_tree().physics_frame
		await get_tree().process_frame

func has_button(text: String) -> bool:
	for b in game.hud.screen.find_children("*", "Button", true, false):
		if (b as Button).text == text and not b.is_queued_for_deletion():
			return true
	return false

## Puts the hunter somewhere, awake and searching on the spot.
func park(at: Vector3, face_to: Vector3) -> void:
	var m: Monster = game.monster
	m.vanish()
	m.appear(at)
	m.state = Monster.State.SEARCH
	m.timer = 999.0
	m.rotation.y = atan2(face_to.x - at.x, face_to.z - at.z)

## Holds the hunter still on its spot for a while and says whether it caught the player.
func listen_for(seconds: float, at: Vector3) -> bool:
	for i in int(seconds * 60.0):
		await get_tree().physics_frame
		if game.state != "play" or game.monster.state == Monster.State.CATCH:
			return true
		game.monster.global_position = at
		game.monster.path = PackedVector3Array()
	return false

func _run() -> void:
	while not game.booted:
		await get_tree().process_frame
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 60
	check(not ProjectSettings.get_setting("application/config/quit_on_go_back", true), "the back button no longer closes the game by itself")
	game.start()
	game.scares.set_process(false)
	var m: Monster = game.monster
	var p: Player = game.player
	m.set_physics_process(false)
	await settle(20)
	p.give_torch()

	# ---- the back button
	game.go_back()
	check(game.state == "pause", "back pauses the game")
	check(has_button("خريطة المستشفى"), "the pause menu offers the map")
	game.show_map()
	await settle()
	var maps: Array = game.hud.screen.find_children("*", "Control", true, false).filter(func(c: Node) -> bool: return c is MapView)
	check(maps.size() == 1, "the map opens")
	if maps.size() == 1:
		var view: MapView = maps[0]
		var inside := Rect2(Vector2.ZERO, view.size)
		var exit_at := view.to_screen(MapView.EXIT)
		var start_at := view.to_screen(Vector2(0, 6.6))
		check(inside.has_point(exit_at) and inside.has_point(start_at) and exit_at.x < start_at.x, "the plan fits the screen, exit on the left")
	check(game.level.plan.size() > 30, "the plan has the building's walls (%d)" % game.level.plan.size())
	game.go_back()
	check(game.state == "pause", "a stray Back right after pausing does not close the menu")
	game._paused_at = -10000
	game.go_back()
	check(game.state == "pause" and has_button("متابعة"), "back leaves the map")
	game.go_back()
	check(game.state == "play", "back again resumes")
	game.hud.show_note("ورقة", "نص")
	game.go_back()
	check(game.state == "play", "back closes a note")

	# ---- fingers lifted while the controls are away
	var s: Vector2 = game.hud.get_viewport().get_visible_rect().size
	finger(0, Vector2(200, s.y - 200), true)
	await settle()
	var drag := InputEventScreenDrag.new()
	drag.index = 0
	drag.position = get_viewport().get_final_transform() * Vector2(200, s.y - 300)
	Input.parse_input_event(drag)
	await settle()
	check(p.touch_move.y < -0.5, "the thumb is walking")
	game.hud.touch.visible = false
	finger(0, Vector2(200, s.y - 300), false)
	await settle()
	game.hud.touch.visible = true
	await settle()
	check(p.touch_move == Vector2.ZERO and game.hud.touch.stick_id < 0, "no stuck stick after the controls come back")

	# ---- crouching
	p.global_position = Vector3(0, 0.02, -6.5)
	await settle(30)
	var standing := p.cam.global_position.y
	var crouch: Vector2 = game.hud.touch._buttons()["crouch"][0]
	finger(1, crouch, true)
	await settle()
	finger(1, crouch, false)
	await settle(40)
	check(p.crouching and standing - p.cam.global_position.y > 0.5, "the button crouches (eyes %.2f)" % p.cam.global_position.y)
	var from := p.global_position
	p.face(Vector3(0, 1.0, -12.0))
	p.auto_move = Vector2(0, -1)
	await settle(60)
	var crept := from.distance_to(p.global_position)
	p.auto_move = Vector2.ZERO
	check(crept > 0.7 and crept < 1.4, "sneaking is slow (%.2f m in a second)" % crept)
	p.global_position = Vector3(0, 0.02, -12.0)
	p.torch_enabled = true
	await settle(20)
	# nine metres away, along a clear stretch of corridor
	park(Vector3(0, 0, -21.0), p.global_position)
	var sees_low := m.can_see(p)
	p.toggle_crouch()
	await settle(40)
	var sees_high := m.can_see(p)
	check(sees_high and not sees_low, "at 9 m it sees someone standing but not someone crouching")
	p.toggle_crouch()
	p.auto_move = Vector2(0, -1)
	p.touch_run = true
	await settle(20)
	p.auto_move = Vector2.ZERO
	p.touch_run = false
	check(not p.crouching, "running stands up")
	m.vanish()

	# ---- lockers, breathing and listening
	var locker: Node3D = game.level.lockers[0]
	var front := locker.global_position + locker.global_basis.z * 0.95
	front.y = 0.0
	p.global_position = front + locker.global_basis.z * 0.2
	await settle(10)
	p.enter_locker(locker)
	await settle(10)
	var buttons: Dictionary = game.hud.touch._buttons()
	check(buttons.has("breath") and not buttons.has("crouch"), "inside a locker the breath button replaces crouch")
	check(not buttons.has("torch") and not p.flashlight_on(), "the torch cannot be switched on inside")
	finger(2, buttons["breath"][0], true)
	await settle(30)
	check(p.holding_breath() and p.breath < 0.99, "holding the button holds the breath")
	finger(2, buttons["breath"][0], false)
	await settle(6)
	check(not p.holding_breath(), "lifting the finger breathes again")

	p.breath = 1.0
	p.touch_breath = true
	m.set_physics_process(true)
	park(front, locker.global_position)
	check(not await listen_for(Monster.LINGER + 0.5, front), "a held breath is not heard for as long as it listens")
	p.touch_breath = false
	p.breath = 1.0
	park(front, locker.global_position)
	var started := Time.get_ticks_msec()
	check(await listen_for(4.0, front), "breathing next to it gives you away")
	print("      (found after about %.1f s)" % ((Time.get_ticks_msec() - started) / 1000.0))
	m.set_physics_process(false)
	check(not p.hidden and game.state == "caught", "and it drags you out")
	for level in Rules.LEVELS:
		check(float(level.breath) > Monster.LINGER + 1.0, "lungs outlast a visit (%.1f s)" % level.breath)

	# ---- a fresh round for the rest
	game.state = "play"
	p.frozen = false
	game.hud.in_game.visible = true
	game.hud.touch.visible = true
	m.vanish()
	await settle(5)
	p.global_position = front + locker.global_basis.z * 0.2
	await settle(5)
	p.enter_locker(locker)
	p.breath = 0.05
	p.touch_breath = true
	await settle(60)
	check(p.gasping and not p.holding_breath(), "running out of air ends in a gasp")
	p.touch_breath = false
	await settle(60 * 4)
	check(not p.gasping and p.breath > 0.8, "and the lungs recover")

	var away := locker.global_position + Vector3(0, 0, -5.0)
	away.y = 0.0
	away.x = 0.0
	m.appear(away)
	m.state = Monster.State.SEARCH
	m.timer = 30.0
	p.touch_breath = true
	p.breath = 1.0
	m.set_physics_process(true)
	m.check_locker(locker)
	var nearest := INF
	var left := false
	for i in 60 * 9:
		await get_tree().physics_frame
		p.breath = 1.0
		nearest = minf(nearest, m.global_position.distance_to(locker.global_position))
		if m.checking == null:
			left = true
			break
	check(nearest < Monster.EARSHOT, "a search walks right up to the locker (%.2f m)" % nearest)
	check(left and game.state == "play", "listens, and moves on")
	m.set_physics_process(false)
	m.vanish()
	p.touch_breath = false
	p.leave_locker()

	# ---- how a friend looks over the network
	var friend := Survivor.new()
	game.level.get_parent().add_child(friend)
	friend.setup(game, 7, 2)
	friend.apply_state(Vector3(0, 0, -8), 0.0, 0.0, 16 | 32)
	check(friend.crouching and friend.holding_breath() and friend.eye_position().y < 1.2, "a friend's crouch and breath arrive")
	await settle(30)
	check(friend._body.position.y < -0.3, "and the body ducks")
	friend.queue_free()
	print("RESULT: %d failure(s)" % fails)
	get_tree().quit(1 if fails else 0)
