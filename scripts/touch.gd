class_name TouchControls
extends Control
## On-screen controls for phones: left thumb moves, right thumb looks.

var game: Node
var stick_id := -1
var stick_origin := Vector2.ZERO
var stick_pos := Vector2.ZERO
var look_id := -1
var run_on := false
const R := 100.0
const RIM := Color(1.0, 0.86, 0.58)
var _bold: Font
var _flash := {}          # button -> time it was last pressed

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bold = load("res://assets/fonts/DejaVuSans-Bold.ttf")

func _buttons() -> Dictionary:
	var s := get_viewport_rect().size
	var me: Player = game.player
	var d := {"pause": [Vector2(s.x - 65, 62), 44.0, ""]}
	if me.downed:
		return d
	d["torch"] = [Vector2(s.x - 110, s.y - 325), 68.0, "ضوء"]
	d["run"] = [Vector2(s.x - 325, s.y - 100), 68.0, "جري"]
	if me.hidden or me.target:
		var label := "استخدام"
		if me.hidden:
			label = "خروج"
		elif me.target.has_meta("kind") and me.target.get_meta("kind") == "revive":
			label = "إنقاذ"
		d["use"] = [Vector2(s.x - 130, s.y - 140), 86.0, label]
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
					_flash[key] = Time.get_ticks_msec()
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
	if not game.player.downed:
		_draw_stick(stick_origin if stick_id >= 0 else Vector2(190, s.y - 190))
	var buttons := _buttons()
	for key in buttons:
		_draw_button(key, buttons[key])

func _draw_stick(o: Vector2) -> void:
	var k := stick_pos if stick_id >= 0 else o
	draw_circle(o, R, Color(0.02, 0.02, 0.03, 0.42))
	draw_arc(o, R, 0, TAU, 64, Color(0, 0, 0, 0.7), 8.0, true)
	draw_arc(o, R, 0, TAU, 64, Color(RIM, 0.85), 4.0, true)
	for i in 4:      # four arrows show which way to push
		var dir := Vector2.UP.rotated(i * PI * 0.5)
		var side := dir.orthogonal()
		draw_colored_polygon(PackedVector2Array([o + dir * (R - 12), o + dir * (R - 32) + side * 15, o + dir * (R - 32) - side * 15]), Color(1, 1, 1, 0.8))
	draw_circle(k, 42, Color(0, 0, 0, 0.55))
	draw_circle(k, 37, Color(0.93, 0.9, 0.82, 0.85 if stick_id >= 0 else 0.62))

func _draw_button(key: String, b: Array) -> void:
	var c: Vector2 = b[0]
	var r: float = b[1]
	var lit: bool = (key == "run" and run_on) or (key == "torch" and game.player.torch_enabled and game.player.has_torch) \
		or Time.get_ticks_msec() - int(_flash.get(key, -1000)) < 140
	var fill := Color(0.07, 0.065, 0.07, 0.8)
	if key == "use":
		fill = Color(0.52, 0.09, 0.06, 0.92)
	if lit:
		fill = Color(0.98, 0.8, 0.44, 0.95)
	var ink := Color(0.07, 0.04, 0.02) if lit else Color(1, 0.98, 0.93)
	draw_circle(c, r + 5.0, Color(0, 0, 0, 0.5))
	draw_circle(c, r, fill)
	draw_arc(c, r, 0, TAU, 64, RIM, 4.5, true)
	if key == "pause":
		for x in [-13.0, 5.0]:
			draw_rect(Rect2(c + Vector2(x, -17), Vector2(9, 34)), ink)
		return
	_draw_icon(key, c + Vector2(0, -r * 0.22), r * 0.36, ink)
	var size := 28 if key == "use" else 24
	if not lit:
		draw_string_outline(_bold, c + Vector2(-r, r * 0.6), b[2], HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, size, 6, Color(0, 0, 0, 0.8))
	draw_string(_bold, c + Vector2(-r, r * 0.6), b[2], HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, size, ink)

func _draw_icon(key: String, c: Vector2, u: float, ink: Color) -> void:
	var at := func(points: Array) -> PackedVector2Array:
		var out := PackedVector2Array()
		for p in points:
			out.append(c + Vector2(p[0], p[1]) * u)
		return out
	match key:
		"torch":      # a flashlight shining to the right
			draw_colored_polygon(at.call([[-1.2, -0.3], [-0.2, -0.3], [0.15, -0.62], [0.35, -0.62], [0.35, 0.62], [0.15, 0.62], [-0.2, 0.3], [-1.2, 0.3]]), ink)
			for y in [-0.55, 0.0, 0.55]:
				draw_line(c + Vector2(0.65, y) * u, c + Vector2(1.25, y * 1.7) * u, ink, 4.0, true)
		"run":        # a running figure
			draw_circle(c + Vector2(0.35, -0.8) * u, u * 0.26, ink)
			for line in [[[0.15, -0.4], [-0.15, 0.2]], [[0.1, -0.35], [-0.5, -0.4], [-0.75, 0.0]], [[0.1, -0.3], [0.45, 0.05], [0.85, -0.1]],
					[[-0.15, 0.2], [0.4, 0.45], [0.25, 0.95]], [[-0.15, 0.2], [-0.45, 0.65], [-1.0, 0.65]]]:
				draw_polyline(at.call(line), ink, u * 0.2, true)
		"use":        # a finger pressing
			draw_arc(c + Vector2(-0.1, -0.35) * u, u * 0.52, 0, TAU, 32, ink, 4.0, true)
			draw_line(c + Vector2(-0.1, -0.35) * u, c + Vector2(-0.1, 0.45) * u, ink, u * 0.34, true)
			draw_circle(c + Vector2(-0.1, -0.35) * u, u * 0.17, ink)
			draw_colored_polygon(at.call([[-0.27, 0.25], [0.65, 0.4], [0.55, 0.9], [-0.15, 0.9], [-0.65, 0.4]]), ink)
