extends Node
## Drives the phone controls with synthetic multi-touch events.
##   godot --headless -- --run=touch_test --touch
var game: Node
var fails := 0

func _ready() -> void:
	_run.call_deferred()

func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1

func tick(n := 1) -> void:
	for i in n:
		await get_tree().physics_frame
		await get_tree().process_frame

func finger(index: int, pos: Vector2, pressed: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.position = get_viewport().get_final_transform() * pos
	e.pressed = pressed
	Input.parse_input_event(e)

func drag(index: int, pos: Vector2, rel: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = index
	e.position = get_viewport().get_final_transform() * pos
	e.relative = rel
	Input.parse_input_event(e)

func tap(pos: Vector2) -> void:
	finger(3, pos, true)
	await tick(3)
	finger(3, pos, false)
	await tick(3)

## Each control must be a real picture, on the screen and not see-through to nothing.
func check_pictures(names: Array) -> void:
	var touch: TouchControls = game.hud.touch
	var screen_rect := touch.get_viewport_rect()
	for key in names:
		var r: TextureRect = touch.pieces.get(key)
		check(r != null and r.is_visible_in_tree() and r.texture != null and r.modulate.a > 0.5
			and r.size.x > 20.0 and r.size.y > 20.0 and screen_rect.encloses(r.get_global_rect()),
			"the %s picture is on the screen" % key)

func button_with_text(node: Node, text: String) -> Button:
	if node is Button and node.text == text and not node.is_queued_for_deletion():
		return node
	for c in node.get_children():
		var found := button_with_text(c, text)
		if found:
			return found
	return null

func _run() -> void:
	while not game.booted:
		await get_tree().process_frame
	await tick(10)
	var start := button_with_text(game.hud.root, "ابدأ اللعب")
	check(start != null, "menu is shown")
	await tap(start.get_global_rect().get_center())
	check(game.state == "play", "tapping the menu starts the game")
	check(game.hud.touch.visible, "touch controls visible")
	await tick(3)
	check_pictures(["pause", "crouch"])
	var s: Vector2 = game.hud.get_viewport().get_visible_rect().size
	var p: Player = game.player
	var from := p.global_position
	var yaw := p.yaw
	# left thumb walks while right thumb looks
	finger(0, Vector2(200, s.y - 180), true)
	await tick(2)
	drag(0, Vector2(200, s.y - 270), Vector2(0, -90))
	finger(1, Vector2(s.x * 0.7, s.y * 0.4), true)
	await tick(2)
	drag(1, Vector2(s.x * 0.7 + 80, s.y * 0.4), Vector2(80, 0))
	await tick(40)
	check(p.global_position.distance_to(from) > 0.5, "left stick walks (%.2f m)" % p.global_position.distance_to(from))
	check(absf(p.yaw - yaw) > 0.15, "right thumb turns the view")
	finger(0, Vector2(200, s.y - 270), false)
	finger(1, Vector2(s.x * 0.7 + 80, s.y * 0.4), false)
	await tick(20)
	check(p.touch_move == Vector2.ZERO, "releasing the stick stops")
	# use button on the bedside note
	p.global_position = Vector3(-1.55, 0, 4.7)
	p.face(Vector3(-2.47, 0.73, 4.7))
	await tick(10)
	check(p.target != null, "aiming at the note")
	await tick(20)
	check_pictures(["pause", "crouch", "hand"])
	# dragging that starts on the hand looks around instead of using it
	var hand: Vector2 = game.hud.touch._buttons()["use"][0]
	var turned := p.yaw
	finger(2, hand, true)
	await tick(2)
	drag(2, hand + Vector2(60, 0), Vector2(60, 0))
	await tick(2)
	finger(2, hand + Vector2(60, 0), false)
	await tick(3)
	check(game.state == "play" and p.yaw != turned, "dragging from the hand does not use it")
	p.face(Vector3(-2.47, 0.73, 4.7))
	await tick(10)
	await tap(game.hud.touch._buttons()["use"][0])
	await tick(5)
	check(game.state == "note", "tapping the hand opens the note (state=%s)" % game.state)
	var close := button_with_text(game.hud.root, "إغلاق")
	if close:
		await tap(close.get_global_rect().get_center())
	check(game.state == "play", "close button works")
	p.give_torch()
	await tap(game.hud.touch._buttons()["torch"][0])
	check(not p.torch_enabled, "tapping the torch picture toggles the light")
	finger(0, Vector2(220, s.y - 180), true)
	await tick(2)
	drag(0, Vector2(220, s.y - 270), Vector2(0, -90))
	await tick(3)
	check(not p.touch_run, "a normal push only walks")
	drag(0, Vector2(220, s.y - 390), Vector2(0, -120))
	await tick(3)
	check(p.touch_run, "pushing far forward runs")
	finger(0, Vector2(220, s.y - 390), false)
	await tick(3)
	check(not p.touch_run and p.touch_move == Vector2.ZERO, "lifting the thumb stops running")
	check(not game.hud.touch._buttons().has("run"), "there is no run button")
	await tap(game.hud.touch._buttons()["pause"][0])
	check(game.state == "pause", "pause button pauses")
	var options := button_with_text(game.hud.root, "الإعدادات")
	check(options != null, "pause menu has settings")
	await tap(options.get_global_rect().get_center())
	var back := button_with_text(game.hud.root, "رجوع")
	check(back != null, "settings screen opens")
	await tap(back.get_global_rect().get_center())
	var go := button_with_text(game.hud.root, "متابعة")
	if go:
		await tap(go.get_global_rect().get_center())
	check(game.state == "play", "resume works")
	await doors(p)
	await phone_that_denies_its_screen()
	print("RESULT: %d failure(s)" % fails)
	get_tree().quit(1 if fails else 0)

## Every door must be easy to open and shut from the doorway, and must never trap anyone.
func doors(p: Player) -> void:
	game.monster.set_physics_process(false)
	game.scares.set_process(false)
	game.scares.set_physics_process(false)
	for d in game.level.doors:
		d.set_open(false, true)
	await tick(70)
	var door: Door = game.level.doors[0]
	p.global_position = Vector3(0.0, 0.02, 3.2)
	p.face(Vector3(0.0, 1.5, 2.0))
	await tick(6)
	check(p.target == door.leaf, "a closed door is picked from in front of it")
	await tap(game.hud.touch._buttons()["use"][0])
	await tick(110)
	check(door.is_open, "the hand opens it")
	check(p.target == door.leaf, "looking through the open doorway still offers the door")
	await tap(game.hud.touch._buttons()["use"][0])
	await tick(110)
	check(not door.is_open, "and the same hand shuts it")
	check(door.leaf.collision_layer == 5, "a shut door is solid again")
	p.face(Vector3(0.0, 1.5, 6.0))
	await tick(6)
	check(p.target != door.leaf, "turning your back on a door does not offer it")

	# closed on somebody standing against it: they are eased to their side and cannot pass
	for side in [-1.0, 1.0]:
		door.set_open(true, true)
		await tick(70)
		p.global_position = Vector3(0.0, 0.02, 2.0 + side * 0.12)
		door.set_open(false, true)
		await tick(110)
		check(door.leaf.collision_layer == 5, "a door closed on somebody turns solid (side %d)" % int(side))
		check((p.global_position.z - 2.0) * side > 0.28, "after easing them to their own side (z %.2f)" % p.global_position.z)
		p.face(Vector3(0.0, 1.5, 2.0 - side * 3.0))
		p.auto_move = Vector2(0, -1)
		await tick(90)
		p.auto_move = Vector2.ZERO
		check((p.global_position.z - 2.0) * side > 0.2, "and it cannot be walked through (z %.2f)" % p.global_position.z)

	var good := 0
	var total := 0
	var missed: Array[String] = []
	for i in game.level.doors.size():
		var d: Door = game.level.doors[i]
		if d.locked:
			continue
		for other in game.level.doors:
			other.set_open(other == d, true)
		await tick(70)
		var shut_basis := Basis(Vector3.UP, d.global_rotation.y)
		var middle: Vector3 = d.center()
		for side in [-1.0, 1.0]:
			var at: Vector3 = middle + shut_basis.z * side * 1.15
			at.y = d.global_position.y + 0.02
			p.global_position = at
			p.face(Vector3(middle.x, middle.y + 1.4, middle.z))
			await tick(6)
			total += 1
			if p.target == d.leaf:
				good += 1
			else:
				missed.append("door %d side %d -> %s" % [i, int(side), p.target.get_prompt() if p.target else "nothing"])
	check(good == total, "open doors can be shut from both sides (%d/%d) %s" % [good, total, ", ".join(missed)])
	for d in game.level.doors:
		d.set_open(false, true)
	await tick(70)

## Some phones may answer that they have no touch screen: the controls must appear anyway.
func phone_that_denies_its_screen() -> void:
	var nothing := PackedStringArray()
	check(game.wants_touch(false, true, nothing), "a phone gets touch controls whatever it reports")
	check(not game.wants_touch(false, false, nothing), "a computer without touch does not")
	game.use_touch = false
	game.hud.touch.visible = false
	await tap(Vector2(500, 300))
	check(game.use_touch and game.hud.touch.visible, "the first finger on the screen brings the controls back")
