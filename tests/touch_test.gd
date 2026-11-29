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
	print("RESULT: %d failure(s)" % fails)
	get_tree().quit(1 if fails else 0)
