class_name TouchControls
extends Control
## On-screen controls for phones: left thumb moves, right thumb looks.

var game: Node
var stick_id := -1
var stick_origin := Vector2.ZERO
var stick_pos := Vector2.ZERO
var look_id := -1
var run_on := false
const R := 90.0

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _buttons() -> Dictionary:
	var s := get_viewport_rect().size
	var d := {"torch": [Vector2(s.x - 95, s.y - 260), 54.0, "ضوء"], "run": [Vector2(s.x - 240, s.y - 105), 54.0, "جري"],
		"pause": [Vector2(s.x - 55, 55), 34.0, "II"]}
	if game.player.hidden or game.player.target:
		d["use"] = [Vector2(s.x - 110, s.y - 115), 70.0, "خروج" if game.player.hidden else "استخدام"]
	return d

func reset() -> void:
	stick_id = -1
	look_id = -1
	if game and game.player:
		game.player.touch_move = Vector2.ZERO

func _input(event: InputEvent) -> void:
	if not visible or game.state != "play":
		return
	if event is InputEventScreenTouch:
		var p: Vector2 = event.position
		if event.pressed:
			for key in _buttons():
				var b: Array = _buttons()[key]
				if p.distance_to(b[0]) < b[1] * 1.15:
					match key:
						"torch": game.player.toggle_torch()
						"use": game.player.interact()
						"pause": game.pause()
						"run":
							run_on = not run_on
							game.player.touch_run = run_on
					return
			if p.x < get_viewport_rect().size.x * 0.45 and stick_id < 0:
				stick_id = event.index
				stick_origin = p
				stick_pos = p
			elif look_id < 0:
				look_id = event.index
		else:
			if event.index == stick_id:
				stick_id = -1
				game.player.touch_move = Vector2.ZERO
			if event.index == look_id:
				look_id = -1
	elif event is InputEventScreenDrag:
		if event.index == stick_id:
			stick_pos = stick_origin + (event.position - stick_origin).limit_length(R)
			var v := (stick_pos - stick_origin) / R
			game.player.touch_move = v if v.length() > 0.15 else Vector2.ZERO
		elif event.index == look_id:
			game.player.look_delta += event.relative * 0.0052

func _process(_delta: float) -> void:
	if visible:
		queue_redraw()

func _draw() -> void:
	if not game or game.state != "play":
		return
	var s := get_viewport_rect().size
	var o := stick_origin if stick_id >= 0 else Vector2(180, s.y - 180)
	var k := stick_pos if stick_id >= 0 else o
	draw_arc(o, R, 0, TAU, 48, Color(1, 1, 1, 0.18), 3.0, true)
	draw_circle(k, 36, Color(1, 1, 1, 0.16))
	var font := get_theme_default_font()
	var buttons := _buttons()
	for key in buttons:
		var b: Array = buttons[key]
		var active: bool = key == "run" and run_on
		draw_circle(b[0], b[1], Color(0.8, 0.65, 0.4, 0.28) if active else Color(0, 0, 0, 0.32))
		draw_arc(b[0], b[1], 0, TAU, 40, Color(1, 1, 1, 0.3), 2.0, true)
		draw_string(font, b[0] + Vector2(-b[1], 8), b[2], HORIZONTAL_ALIGNMENT_CENTER, b[1] * 2.0, 22, Color(1, 1, 1, 0.8))
