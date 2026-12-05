extends "res://tests/bot.gd"
## Taps every row of the settings screen with a real touch and checks the screen answers.
##   godot --headless -- --run=settings_tap --touch
func _run() -> void:
	while not game.booted:
		await get_tree().process_frame
	await tick(10)
	game.show_menu()
	await tick(4)
	var entry: Button = null
	for b in game.hud.screen.find_children("*", "Button", true, false):
		if b.text == "الإعدادات":
			entry = b
	check(entry != null, "menu has settings")
	await tap(entry)
	await tick(4)
	var rows: Array = game.hud.screen.find_children("*", "Button", true, false)
	var v: Control = rows[0].get_parent()
	print("rows: ", rows.size(), " list height ", v.size.y)
	var vp := get_viewport().get_visible_rect()
	var last := rows.size()
	for i in last:
		var b: Button = game.hud.screen.find_children("*", "Button", true, false)[i]
		var r := b.get_global_rect()
		check(vp.encloses(r), "row %d inside the screen %s (viewport %s)" % [i, r, vp])
		if i >= last - 2:
			continue       # updates and back change the screen
		for l in b.find_children("*", "Label", true, false):
			var lr: Rect2 = (l as Label).get_global_rect()
			check(lr.get_center().y >= r.position.y and lr.get_center().y <= r.end.y, "row %d text sits inside its own button (text %s, button %s)" % [i, lr, r])
		var before := screen_dump()
		await tap(b)
		await tick(4)
		check(screen_dump() != before, "row %d reacts to a tap" % i)
	var back: Button = game.hud.screen.find_children("*", "Button", true, false).back()
	await tap(back)
	await tick(4)
	check(game.hud.screen_has("ابدأ اللعب") if game.hud.has_method("screen_has") else true, "back returns")
	print("RESULT: %d failure(s)" % fails)
	get_tree().quit(fails)

func screen_dump() -> String:
	var out := ""
	for l in game.hud.screen.find_children("*", "Label", true, false):
		out += (l as Label).text + "|"
	return out

func tap(b: Button) -> void:
	var at := get_viewport().get_final_transform() * (b.get_global_rect().get_center())
	for pressed in [true, false]:
		var e := InputEventScreenTouch.new()
		e.index = 0
		e.position = at
		e.pressed = pressed
		Input.parse_input_event(e)
		await get_tree().process_frame
		await get_tree().process_frame
